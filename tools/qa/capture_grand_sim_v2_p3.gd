extends SceneTree
## Phase 3 Live Vulkan Forward+ Visual Evidence Capture (`EPIC-GS-03` / God-Mode v2).
##
## Captures 100% REAL (unmocked, Vulkan Forward+ windowed) screenshots into
## `production/qa/evidence/grand-sim-v2/`:
##   1. `p3-01-rules-forge-en-1080p.png` — 1920x1080 EN GodModeDrawer Tab 6 (Rules & Forge)
##      showing Storyteller presets, 6 clamped dials & Forge accordions.
##   2. `p3-02-rules-forge-vi-720p.png` — 1280x720 VI GodModeDrawer Tab 6 (Quy Tắc & Tạo Thế)
##      verifying zero tab clipping/ellipsis & >= 300 px map corridor.
##   3. `p3-03-map-click-banner-en-720p.png` — 1280x720 EN active 36 px Z1a
##      `map_click_target_banner` (`tile_drop`) with zero overlap over HUD/map.
##   4. `p3-04-shatter-confirm-vi-1080p.png` — 1920x1080 VI `shatter_sect` Cancel-first
##      confirmation showing cinnabar `#84191B` final commit CTA inside the 10 Story Seeds list
##      (plus `p3-04b-forge-shatter-confirm-vi-1080p.png` for the Tab 6 Forge `shatter_sect` card).
##
## Usage:
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_grand_sim_v2_p3.gd -- --res=1080 --locale=en
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s res://tools/qa/capture_grand_sim_v2_p3.gd -- --res=720  --locale=vi
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1280x720  --path . -s res://tools/qa/capture_grand_sim_v2_p3.gd -- --res=720  --locale=en
##   "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --windowed --resolution 1920x1080 --path . -s res://tools/qa/capture_grand_sim_v2_p3.gd -- --res=1080 --locale=vi

const OUT_DIR := "res://production/qa/evidence/grand-sim-v2"
const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const TMP_JOURNAL_FILE := "user://qa_grand_sim_v2_p3_journal_tmp.json"


func _arg_value(prefix: String, fallback: String) -> String:
	for arr in [OS.get_cmdline_user_args(), OS.get_cmdline_args()]:
		for a in arr:
			if a.begins_with(prefix):
				return a.substr(prefix.length())
	return fallback


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _fmt_rect(r: Rect2) -> String:
	return "(x=%.1f, y=%.1f, w=%.1f, h=%.1f, end_x=%.1f, end_y=%.1f)" % [
		r.position.x, r.position.y, r.size.x, r.size.y, r.end.x, r.end.y
	]


func _save_shot(filename: String, settle_frames: int = 6) -> void:
	if settle_frames > 0:
		await _frames(settle_frames)
	await RenderingServer.frame_post_draw
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	DirAccess.make_dir_recursive_absolute(abs_out.get_base_dir())
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: Error = img.save_png(abs_out)
	print(
		"P3_QA_SHOT %s -> %s (%dx%d, err=%d)"
		% [filename, abs_out, img.get_width(), img.get_height(), int(err)]
	)


func _audit_tabs_and_corridor(ms: Control, drawer: _GodModeDrawer, tag: String, vp: Vector2) -> void:
	var dr: Rect2 = drawer.get_global_rect()
	var z2_rect: Rect2 = ms._z2_box.get_global_rect() if (ms._z2_box != null and is_instance_valid(ms._z2_box) and ms._z2_box.is_visible_in_tree()) else Rect2()
	var corridor_px: float = dr.position.x - 16.0
	var z2_drawer_gap: float = z2_rect.position.x - dr.end.x if z2_rect.size.x > 0.0 else 0.0
	var clipped_tabs: int = 0
	for i in drawer._tab_buttons.size():
		var tb: Button = drawer._tab_buttons[i]
		if tb == null:
			continue
		var tr: Rect2 = tb.get_global_rect()
		var font: Font = tb.get_theme_font(&"font")
		var fsize: int = tb.get_theme_font_size(&"font_size")
		var text_w: float = font.get_string_size(tb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x if font != null else 0.0
		var icon_w: float = 18.0 if tb.icon != null else 0.0
		var avail_w: float = tr.size.x - 10.0
		var clipped: bool = (text_w + icon_w) > (avail_w + 1.5) or tb.text.ends_with("...") or tb.text.ends_with("…")
		if clipped:
			clipped_tabs += 1
		print(
			"P3_QA_TAB [%s] idx=%d text='%s' rect=%s text_w=%.1f icon_w=%.1f avail_w=%.1f clipped=%s"
			% [tag, i, tb.text, _fmt_rect(tr), text_w, icon_w, avail_w, str(clipped)]
		)
	print(
		"P3_QA_CORRIDOR [%s] vp=%s drawer=%s z2=%s z2_gap=%.1f map_corridor_px=%.1f clipped_tabs=%d"
		% [tag, str(vp), _fmt_rect(dr), _fmt_rect(z2_rect), z2_drawer_gap, corridor_px, clipped_tabs]
	)
	_audit_legend_sync_and_bounds(ms, drawer, tag)


func _dump_sect_rgb_by_id(ms: Control, tag: String) -> void:
	if ms._map == null:
		return
	var sect_cols: Dictionary = ms._map.get_sect_realm_colours()
	var s1_9: Dictionary = {}
	var keys: Array = sect_cols.keys()
	keys.sort()
	for raw_k in keys:
		var sid: String = str(raw_k)
		if sid in ["s1", "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9"]:
			s1_9[sid] = "#" + (sect_cols[raw_k] as Color).to_html(false).to_upper()
	print("P3_QA_SECT_RGB [%s] s1_9=%s all_count=%d" % [tag, JSON.stringify(s1_9), sect_cols.size()])


func _audit_legend_sync_and_bounds(ms: Control, drawer: _GodModeDrawer, tag: String) -> void:
	var sect_cols: Dictionary = ms._map.get_sect_realm_colours() if ms._map != null else {}
	var swatches_checked: int = 0
	var swatch_mismatches: int = 0
	var vis_labels: int = 0
	var collapsed_labels: int = 0
	var truncated_labels: int = 0
	var min_lbl_w: float = 9999.0
	var legend_vis: bool = ms._mode_legend != null and is_instance_valid(ms._mode_legend) and ms._mode_legend.is_visible_in_tree()
	if ms._mode_legend != null and is_instance_valid(ms._mode_legend):
		for nd_sw in ms._mode_legend.find_children("LegendSwatch_*", "PanelContainer", true, false):
			var sw_p: PanelContainer = nd_sw as PanelContainer
			if sw_p == null:
				continue
			var eid: String = str(sw_p.get_meta(&"_legend_entry_id", "")).strip_edges()
			if eid != "" and sect_cols.has(eid):
				swatches_checked += 1
				var sw_col: Color = sw_p.get_meta(&"_legend_swatch_color", Color.TRANSPARENT) as Color
				var map_col: Color = sect_cols[eid] as Color
				if not sw_col.is_equal_approx(map_col):
					swatch_mismatches += 1
		if legend_vis:
			for nd_lbl in ms._mode_legend.find_children("LegendLabel_*", "Label", true, false):
				var cl: Label = nd_lbl as Label
				if cl == null or not cl.is_visible_in_tree():
					continue
				vis_labels += 1
				min_lbl_w = minf(min_lbl_w, cl.size.x)
				var lfont: Font = cl.get_theme_font(&"font")
				var lfsize: int = cl.get_theme_font_size(&"font_size")
				var nat_w: float = lfont.get_string_size(cl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lfsize).x if lfont != null else 0.0
				var is_trunc: bool = cl.clip_text or (nat_w > cl.size.x + 2.0) or cl.text.ends_with("...") or cl.text.ends_with("…")
				if cl.size.x < 20.0:
					collapsed_labels += 1
					printerr(
						"P3_QA_ERR [%s] Collapsed legend label %s ('%s') width=%.1f < 20.0"
						% [tag, cl.name, cl.text, cl.size.x]
					)
				if is_trunc:
					truncated_labels += 1
					printerr(
						"P3_QA_ERR [%s] Truncated legend label %s ('%s') natural_w=%.1f > size_x=%.1f (clip=%s)"
						% [tag, cl.name, cl.text, nat_w, cl.size.x, str(cl.clip_text)]
					)
	var legend_labels_ok: bool = (not legend_vis) or (vis_labels > 0 and collapsed_labels == 0 and truncated_labels == 0)
	if legend_vis and not legend_labels_ok:
		printerr("P3_QA_ERR [%s] legend_labels_ok=false (vis=%d collapsed=%d truncated=%d)" % [tag, vis_labels, collapsed_labels, truncated_labels])

	var gp_hex_set: Dictionary = {}
	var gp_count: int = 0
	var live_leg: Array = ms._map.get_strategic_lens_legend() if ms._map != null else []
	for raw_ge in live_leg:
		if gp_count >= 9:
			break
		if not (raw_ge is Dictionary):
			continue
		var gd_e: Dictionary = raw_ge as Dictionary
		var gpk: String = str(gd_e.get("pin_kind", "")).strip_edges()
		if gpk == "minor_sects" or str(gd_e.get("id", "")) == "minor_sects":
			continue
		if gpk == "great_power" or gpk == "sect_seat" or (ms._map != null and ms._map.province_mode() == "sect_realms" and gp_count < 9):
			var gcol: Color = gd_e.get("color", Color.TRANSPARENT) as Color
			gp_hex_set[gcol.to_html(false).to_upper()] = true
			gp_count += 1
	var gp_colors_unique: bool = gp_count > 0 and gp_hex_set.size() == gp_count
	if not gp_colors_unique:
		printerr("P3_QA_ERR [%s] named_realm_colors_unique=false (unique=%d/%d)" % [tag, gp_hex_set.size(), gp_count])

	var leg_r: Rect2 = ms._mode_legend.get_global_rect() if legend_vis else Rect2()
	var dr_r: Rect2 = drawer.get_global_rect() if (drawer != null and drawer.is_visible_in_tree()) else Rect2()
	var drawer_overlap_x: float = maxf(0.0, leg_r.intersection(dr_r).size.x) if (leg_r.size.x > 0.0 and dr_r.size.x > 0.0) else 0.0
	print(
		"P3_QA_LEGEND [%s] swatches_checked=%d mismatches=%d vis_labels=%d truncated=%d min_lbl_w=%.1f legend_labels_ok=%s gp_colors_unique=%s leg_rect=%s drawer_overlap_x=%.1f"
		% [
			tag,
			swatches_checked,
			swatch_mismatches,
			vis_labels,
			truncated_labels,
			min_lbl_w if vis_labels > 0 else 0.0,
			str(legend_labels_ok),
			str(gp_colors_unique),
			_fmt_rect(leg_r),
			drawer_overlap_x,
		]
	)


func _audit_banner_overlaps(ms: Control, tag: String, vp: Vector2) -> void:
	var banner: Control = ms.get_map_click_target_banner()
	if banner == null or not banner.is_visible_in_tree():
		printerr("P3_QA_ERR [%s] MapClickTargetBanner missing or hidden" % tag)
		return
	var br: Rect2 = banner.get_global_rect()
	print("P3_QA_BANNER [%s] rect=%s height=%.1f vp=%s" % [tag, _fmt_rect(br), br.size.y, str(vp)])
	var checks: Array = [
		["Z1", ms._z1],
		["Z2", ms._z2_box],
		["Z4", ms._z4],
		["GodModeDrawer", ms._god_drawer],
		["ObserverClockBar", ms._observer_clock_bar],
	]
	var overlaps: int = 0
	for pair in checks:
		var cname: String = str(pair[0])
		var ctrl: Control = pair[1] as Control
		if ctrl == null or not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
			continue
		var cr: Rect2 = ctrl.get_global_rect()
		var inter: Rect2 = br.intersection(cr)
		var ox: float = maxf(0.0, inter.size.x)
		var oy: float = maxf(0.0, inter.size.y)
		var hit: bool = ox > 0.5 and oy > 0.5
		if hit:
			overlaps += 1
		print(
			"P3_QA_BANNER_CHECK [%s] banner vs %s (%s) overlap=(%.1f x %.1f) hit=%s"
			% [tag, cname, _fmt_rect(cr), ox, oy, str(hit)]
		)
	print("P3_QA_BANNER_SUMMARY [%s] overlaps=%d" % [tag, overlaps])


const _EN_FORBIDDEN_VI_TOKENS: PackedStringArray = [
	"luyện khí",
	"trúc cơ",
	"kết đan",
	"nguyên anh",
	"hóa thần",
	"hoá thần",
	"nhất mạch",
	"đạo lữ",
]


func _audit_en_vi_tokens(drawer: _GodModeDrawer, tag: String) -> void:
	var hits: Array[String] = []
	for nd in drawer.find_children("*", "Control", true, false):
		var c: Control = nd as Control
		if c == null or not c.is_visible_in_tree():
			continue
		var txt: String = ""
		if c is Label:
			txt = (c as Label).text
		elif c is Button:
			txt = (c as Button).text
		elif c is OptionButton:
			var ob: OptionButton = c as OptionButton
			for oi in ob.item_count:
				var olow: String = ob.get_item_text(oi).to_lower()
				for tok in _EN_FORBIDDEN_VI_TOKENS:
					if olow.contains(tok):
						hits.append("%s[%d]=%s" % [ob.name, oi, tok])
		elif c is RichTextLabel:
			txt = (c as RichTextLabel).get_parsed_text()
		if txt != "":
			var low: String = txt.to_lower()
			for tok2 in _EN_FORBIDDEN_VI_TOKENS:
				if low.contains(tok2):
					hits.append("%s=%s" % [c.name, tok2])
	if not hits.is_empty():
		printerr("P3_QA_ERR [%s] vi_realm_lineage_leaks=%d %s" % [tag, hits.size(), str(hits)])
	print("P3_QA_INFO [%s] vi_realm_lineage_leaks=%d" % [tag, hits.size()])


func _audit_cinnabar_confirm(drawer: _GodModeDrawer, tag: String) -> void:
	var found_cinnabar: Array[String] = []
	for nd in drawer.find_children("*", "Button", true, false):
		var b: Button = nd as Button
		if b == null or not b.is_visible_in_tree():
			continue
		var sb: StyleBox = b.get_theme_stylebox(&"normal")
		if sb is StyleBoxFlat:
			var col: Color = (sb as StyleBoxFlat).bg_color
			if col.is_equal_approx(Color("#84191B")):
				found_cinnabar.append("%s('%s', hex=#%s)" % [b.name, b.text, col.to_html(false).to_upper()])
	print(
		"P3_QA_CINNABAR [%s] story_seeds=%d cinnabar_buttons=%d %s"
		% [tag, drawer._catalog_story_seeds.size(), found_cinnabar.size(), str(found_cinnabar)]
	)


func _run() -> void:
	var res_tag: String = _arg_value("--res=", "1080").strip_edges().to_lower()
	var locale_code: String = _arg_value("--locale=", "en").strip_edges().to_lower()
	var seed_v: int = int(_arg_value("--seed=", "23"))
	var vp_size: Vector2 = Vector2(1920, 1080) if res_tag == "1080" else Vector2(1280, 720)

	var abs_tmp_j: String = ProjectSettings.globalize_path(TMP_JOURNAL_FILE)
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)

	var gd: GameData = GameData.load_from("res://assets/data")
	if gd == null or gd.registry == null or not gd.registry.errors.is_empty():
		printerr("P3_QA_ERR GameData load errors")
		quit(1)
		return
	var rk: Dictionary = gd.file("combat_rankings")
	if rk.has("enabled"):
		rk["enabled"] = false
	gd.freeze()

	var session := GameSession.new(gd, null)
	session.ratings_background = false
	var boot_r: Dictionary = session.new_game(seed_v, {"start_mode": "observer"}, null, "observer")
	if not bool(boot_r.get("ok", false)) or not session.is_observer_mode():
		printerr("P3_QA_ERR failed to boot Observer session: %s" % str(boot_r))
		session.shutdown()
		quit(1)
		return
	session.enable_sandbox_mode()

	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var scene: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	var ms: Control = scene.instantiate() as Control
	ms._args = PackedStringArray([
		"--windowed-run",
		"--ratings-off",
		"--locale=" + locale_code,
		"--observer-journal-file=" + TMP_JOURNAL_FILE,
	])
	ms.gd = gd
	ms.session = session
	ms.open_title_on_boot = false
	ms.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = Vector2i(int(vp_size.x), int(vp_size.y))
	root.add_child(ms)
	await _frames(4)

	# Advance 4 real seasons so world telemetry, active era, and Great Power standings populate cleanly
	for _si in 4:
		session.observer_step("1x", {}, {})

	if grid != null and grid.errors.is_empty():
		ms._continent_grid = grid
		ms._update_map_safe_margins()
		ms._map.setup(grid, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
	CharacterWindow.configure_talent_tiers(GameQuery.talent_tier_map(session))
	ms._map.zoom_fit()
	ms._set_province_mode("sect_realms", true)
	ms._refresh()
	ms._sync_observer_chrome()
	ms._sync_observer_active_era()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	await _frames(6)

	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	if drawer == null:
		printerr("P3_QA_ERR GodModeDrawer is null")
		quit(1)
		return

	var ph_icons: int = 0
	for nd_ic in drawer.find_children("*", "Button", true, false):
		var btn_ic: Button = nd_ic as Button
		if btn_ic != null and btn_ic.icon != null and btn_ic.icon == PlaceholderArt.texture():
			ph_icons += 1
	print("P3_QA_ICONS res=%s locale=%s active_lens=%s placeholder_icons=%d" % [
		res_tag, locale_code, ms._map.get_active_strategic_lens(), ph_icons
	])

	# Shot 1: 1920x1080 EN — Tab 6 (Rules & Forge) expanded with Storyteller presets, dials & Forge accordions
	if res_tag == "1080" and locale_code == "en":
		ms.open_god_drawer_tab("rules_forge")
		await _frames(2)
		drawer._fold_states["rf_storyteller"] = false
		drawer._fold_states["rf_create_cultivator"] = true
		drawer._fold_states["rf_drop_relic"] = true
		drawer._fold_states["rf_found_sect"] = true
		drawer._fold_states["rf_bless_bloodline"] = true
		drawer._fold_states["rf_shatter_sect"] = true
		drawer.apply_storyteller_preset("turbulent_jianghu")
		drawer._rebuild_active_tab()
		await _frames(4)
		_audit_tabs_and_corridor(ms, drawer, "p3-01-en-1080p", vp_size)
		_audit_en_vi_tokens(drawer, "p3-01")
		_dump_sect_rgb_by_id(ms, "p3-01-seed%d" % seed_v)
		await _save_shot("p3-01-rules-forge-en-1080p.png")

		# Shot 5: 1920x1080 EN — God Mode World tab (p3-05)
		ms.open_god_drawer_tab("world")
		await _frames(4)
		_audit_tabs_and_corridor(ms, drawer, "p3-05-en-1080p-world", vp_size)
		_audit_en_vi_tokens(drawer, "p3-05")
		await _save_shot("p3-05-god-world-tab-en-1080p.png")

		# Shot 6: 1920x1080 EN — God Mode Incarnate tab (p3-06) with living NPC selected
		var titans_inc: Array = Array(GameQuery.find_characters(session, {"preset": "top_titans", "living_only": true, "page": 0, "page_size": 5}).get("rows", []))
		var inc_pid: String = str((titans_inc[0] as Dictionary).get("id", "")) if not titans_inc.is_empty() else ""
		ms._open_god_drawer(_GodModeDrawer.TAB_INCARNATE, "npc", inc_pid)
		await _frames(4)
		_audit_en_vi_tokens(drawer, "p3-06")
		print("P3_QA_INFO p3-06 incarnate_pid=%s" % inc_pid)
		await _save_shot("p3-06-god-incarnate-tab-en-1080p.png")

		# Shot 8: 1920x1080 EN — Create Cultivator flow (p3-08) expanded with real commit reply
		var kp_p3: Array = GameQuery.known_places(session)
		var spawn_pl_id: String = str((kp_p3[0] as Dictionary).get("id", "")) if not kp_p3.is_empty() else ""
		if spawn_pl_id != "":
			var cult_r: Dictionary = session.god_mode_op("create_cultivator", {
				"name": "Lâm Thanh Hư",
				"realm_index": 2,
				"element": "hoa",
				"place_id": spawn_pl_id,
				"purse_lt": 2500,
			})
			print("P3_QA_INFO p3-08 create_cultivator ok=%s" % str(cult_r.get("ok", false)))
		ms.open_god_drawer_tab("rules_forge")
		await _frames(2)
		for fk_c in ["rf_storyteller", "rf_drop_relic", "rf_found_sect", "rf_bless_bloodline", "rf_shatter_sect"]:
			drawer._fold_states[fk_c] = true
		drawer._fold_states["rf_create_cultivator"] = false
		drawer.refresh_from_session(session)
		drawer._rebuild_active_tab()
		await _frames(4)
		_audit_en_vi_tokens(drawer, "p3-08")
		await _save_shot("p3-08-forge-create-cultivator-en-1080p.png")

		# Shot 9: 1920x1080 EN — Bless Bloodline flow (p3-09) expanded with real commit reply
		if inc_pid != "":
			var bless_r: Dictionary = session.god_mode_op("bless_bloodline", {"person_id": inc_pid, "kind": "blood"})
			print("P3_QA_INFO p3-09 bless_bloodline ok=%s" % str(bless_r.get("ok", false)))
		for fk_b in ["rf_storyteller", "rf_create_cultivator", "rf_drop_relic", "rf_found_sect", "rf_shatter_sect"]:
			drawer._fold_states[fk_b] = true
		drawer._fold_states["rf_bless_bloodline"] = false
		drawer.refresh_from_session(session)
		drawer._rebuild_active_tab()
		await _frames(4)
		_audit_en_vi_tokens(drawer, "p3-09")
		await _save_shot("p3-09-forge-bless-bloodline-en-1080p.png")

	# Shot 2: 1280x720 VI — Tab 6 (Quy Tắc & Tạo Thế) verifying zero tab clipping/ellipsis & >= 300 px corridor
	elif res_tag == "720" and locale_code == "vi":
		ms.open_god_drawer_tab("rules_forge")
		await _frames(2)
		drawer._fold_states["rf_storyteller"] = false
		drawer._fold_states["rf_create_cultivator"] = true
		drawer._fold_states["rf_drop_relic"] = true
		drawer._fold_states["rf_found_sect"] = true
		drawer._fold_states["rf_bless_bloodline"] = true
		drawer._fold_states["rf_shatter_sect"] = true
		drawer._rebuild_active_tab()
		await _frames(4)
		_audit_tabs_and_corridor(ms, drawer, "p3-02-vi-720p", vp_size)
		await _save_shot("p3-02-rules-forge-vi-720p.png")

		# Shot 7: 1280x720 VI — God Mode Ripples tab (p3-07) populated by real decrees
		var kp_vi: Array = GameQuery.known_places(session)
		if not kp_vi.is_empty():
			session.god_mode_op("drop_relic_lure", {"place_id": str((kp_vi[0] as Dictionary).get("id", "")), "tier": 2, "element": "thuy"})
		var tit_vi: Array = Array(GameQuery.find_characters(session, {"preset": "top_titans", "living_only": true, "page": 0, "page_size": 3}).get("rows", []))
		if not tit_vi.is_empty():
			session.god_mode_op("bless_bloodline", {"person_id": str((tit_vi[0] as Dictionary).get("id", "")), "kind": "blood"})
		ms.open_god_drawer_tab("ripples")
		drawer.refresh_from_session(session)
		await _frames(4)
		_audit_tabs_and_corridor(ms, drawer, "p3-07-vi-720p-ripples", vp_size)
		print("P3_QA_INFO p3-07 ripples_count=%d" % Array(session.observer_state().get("intervention_log", [])).size())
		await _save_shot("p3-07-god-ripples-tab-vi-720p.png")

	# Shot 3: 1280x720 EN — Active 36 px Z1a map_click_target_banner (tile_drop) with live cap counter & zero HUD/map overlap
	elif res_tag == "720" and locale_code == "en":
		var places_q: Array = GameQuery.known_places(session)
		if not places_q.is_empty():
			var drop_pl_id: String = str((places_q[0] as Dictionary).get("id", ""))
			if drop_pl_id != "":
				session.god_mode_op("drop_relic_lure", {"place_id": drop_pl_id, "tier": 2, "element": "kim"})
				session.god_mode_op("drop_relic_lure", {"place_id": drop_pl_id, "tier": 1, "element": "hoa"})
		ms.open_god_drawer_tab("rules_forge")
		await _frames(2)
		drawer._fold_states["rf_storyteller"] = true
		drawer._fold_states["rf_drop_relic"] = false
		drawer.refresh_from_session(session)
		await _frames(2)
		ms.begin_map_click_target_mode("tile_drop")
		await _frames(4)
		_audit_tabs_and_corridor(ms, drawer, "p3-03-en-720p", vp_size)
		_audit_banner_overlaps(ms, "p3-03-en-720p", vp_size)
		await _save_shot("p3-03-map-click-banner-en-720p.png")
		ms.cancel_map_click_target_mode(false)

	# Shot 4: 1920x1080 VI — shatter_sect Cancel-first confirmation showing cinnabar #84191B CTA & 10 Story Seeds
	elif res_tag == "1080" and locale_code == "vi":
		# 4a: TAB_WEAVE -> Story Seeds (10 seeds) with shatter_the_hegemon (op: shatter_sect) Cancel-first cinnabar CTA armed
		ms.open_god_drawer_tab("weave")
		await _frames(2)
		for fk in ["weave_ties", "weave_duel", "weave_arc", "weave_event"]:
			drawer._fold_states[fk] = true
		drawer._fold_states["weave_seeds"] = false
		drawer._rebuild_active_tab()
		await _frames(3)
		var btn_shatter_seed: Button = drawer.find_child("BtnSeed_shatter_the_hegemon", true, false) as Button
		if btn_shatter_seed != null:
			btn_shatter_seed.pressed.emit()
		else:
			printerr("P3_QA_ERR BtnSeed_shatter_the_hegemon not found")
		await _frames(4)
		# Scroll so the armed shatter_the_hegemon Cancel-first cinnabar confirmation + neighbor seeds are framed clearly
		var seed_card: Control = drawer.find_child("Seed_shatter_the_hegemon", true, false) as Control
		if seed_card != null and drawer._body_scroll != null:
			var target_y: int = maxi(0, int(seed_card.position.y) - 220)
			drawer._body_scroll.scroll_vertical = target_y
			await _frames(3)
		_audit_cinnabar_confirm(drawer, "p3-04-vi-1080p-seeds")
		_audit_legend_sync_and_bounds(ms, drawer, "p3-04-vi-1080p-seeds")
		await _save_shot("p3-04-shatter-confirm-vi-1080p.png")

		# 4b: Also verify Tab 6 Forge rf_shatter_sect Cancel-first cinnabar CTA in VI 1080p
		ms.open_god_drawer_tab("rules_forge")
		await _frames(2)
		for fk2 in ["rf_storyteller", "rf_create_cultivator", "rf_drop_relic", "rf_found_sect", "rf_bless_bloodline"]:
			drawer._fold_states[fk2] = true
		drawer._fold_states["rf_shatter_sect"] = false
		drawer._rebuild_active_tab()
		await _frames(3)
		var btn_arm_shatter: Button = drawer.find_child("BtnArmShatterSect", true, false) as Button
		if btn_arm_shatter != null:
			btn_arm_shatter.pressed.emit()
		else:
			printerr("P3_QA_ERR BtnArmShatterSect not found")
		await _frames(4)
		_audit_cinnabar_confirm(drawer, "p3-04b-vi-1080p-forge")
		await _save_shot("p3-04b-forge-shatter-confirm-vi-1080p.png")

	# Clean shutdown
	if ms.turn != null:
		ms.turn.stop_observer()
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)
	if ms.get_parent() != null:
		ms.get_parent().remove_child(ms)
	ms.free()
	session.shutdown()
	if FileAccess.file_exists(abs_tmp_j):
		DirAccess.remove_absolute(abs_tmp_j)
	await _frames(2)
	print("P3_QA_DONE res=%s locale=%s" % [res_tag, locale_code])
	quit(0)
