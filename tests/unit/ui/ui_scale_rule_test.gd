extends DaoTestSuite
## UiScale (design/ux/hud.md, Platform Adaptation: Scaling rule): the automatic factor, the UI scale cap per window and
## the effective scale. The window sizes are the spec's acceptance values, so the exact numbers are the point.


func test_automatic_factor_never_shrinks_and_ignores_tall_or_narrow_windows() -> void:
	assert_eq(UiScale.auto_factor(1280, 720), 1.0, "a small window never shrinks the UI")
	assert_eq(UiScale.auto_factor(1920, 1080), 1.0, "the base size")
	assert_near(UiScale.auto_factor(2560, 1440), 4.0 / 3.0, 1e-9, "1440p is 1.33x")
	assert_eq(UiScale.auto_factor(3840, 2160), 2.0, "4K is 2x")
	assert_eq(UiScale.auto_factor(1280, 1600), 1.0, "a tall narrow window does not inflate it")
	assert_eq(UiScale.auto_factor(2560, 1080), 1.0, "21:9 at 1080 is the base")


func test_cap_keeps_the_layout_area_at_least_1280_by_720() -> void:
	for wh in [[1920, 1080], [2560, 1440], [3840, 2160], [1920, 1200], [2560, 1080]]:
		assert_eq(UiScale.max_scale_pct(wh[0], wh[1]), 150, "%dx%d caps at 150 %%" % wh)
	assert_eq(UiScale.max_scale_pct(1280, 720), 100, "1280x720 caps at 100 %")
	assert_eq(UiScale.max_scale_pct(1280, 1600), 100, "1280x1600 caps at 100 %")
	assert_eq(UiScale.max_scale_pct(1366, 768), 106, "1366x768 caps at 106 % (rounded down)")


func test_the_layout_area_at_the_cap_is_never_below_1280_by_720() -> void:
	for wh in [[1920, 1080], [2560, 1440], [3840, 2160], [1920, 1200], [2560, 1080], [1280, 720], [1280, 1600], [1366, 768], [2000, 1125]]:
		var f: float = UiScale.factor(UiScale.max_scale_pct(wh[0], wh[1]), wh[0], wh[1])
		assert_true(float(wh[0]) / f >= 1280.0 - 1e-6 and float(wh[1]) / f >= 720.0 - 1e-6, "%dx%d at its cap: layout %.1f x %.1f" % [wh[0], wh[1], float(wh[0]) / f, float(wh[1]) / f])


func test_effective_scale_is_the_setting_within_the_cap_and_keeps_the_setting() -> void:
	assert_eq(UiScale.effective_pct(150, 1366, 768), 106, "a 150 % setting at 1366x768 runs at its 106 % cap")
	assert_eq(UiScale.effective_pct(150, 2560, 1440), 150, "and at 150 % on a larger window")
	assert_eq(UiScale.effective_pct(75, 1920, 1080), 75, "75 % is the floor and allowed")
	assert_eq(UiScale.effective_pct(50, 1920, 1080), 75, "below the floor reads 75 %")


func test_factor_combines_the_setting_and_the_automatic_factor() -> void:
	assert_near(UiScale.factor(100, 2560, 1440), 4.0 / 3.0, 1e-9, "100 % at 1440p is 1.33x")
	assert_near(UiScale.factor(150, 1920, 1080), 1.5, 1e-9, "150 % at 1080p is 1.5x")


func test_ui_theme_assets_hidpi_threshold_and_window_scale_selection() -> void:
	assert_near(UiThemeAssets.HIDPI_SCALE_THRESHOLD, 1.5, 1e-6, "HiDPI threshold is 1.5x")
	assert_false(UiThemeAssets.use_hidpi(1.0), "1.0x uses 1x assets")
	assert_false(UiThemeAssets.use_hidpi(4.0 / 3.0), "1.33x (1440p @ 100%) stays on 1x assets")
	assert_false(UiThemeAssets.use_hidpi(1.49), "1.49x stays below 1.5x threshold")
	assert_true(UiThemeAssets.use_hidpi(1.49995), "1.5x epsilon boundary enables 2x assets")
	assert_true(UiThemeAssets.use_hidpi(1.5), "exact 1.5x threshold enables 2x assets")
	assert_true(UiThemeAssets.use_hidpi(2.0), "2.0x (4K @ 100%) enables 2x assets")

	assert_near(UiThemeAssets.scale_factor_for(150, 1920, 1080), 1.5, 1e-9, "scale_factor_for delegates to UiScale.factor")
	assert_false(UiThemeAssets.should_use_hidpi_for_window(100, 1920, 1080), "1080p @ 100% -> 1x")
	assert_false(UiThemeAssets.should_use_hidpi_for_window(100, 2560, 1440), "1440p @ 100% -> 1x")
	assert_false(UiThemeAssets.should_use_hidpi_for_window(150, 1280, 720), "720p capped at 100% -> 1x")
	assert_true(UiThemeAssets.should_use_hidpi_for_window(150, 1920, 1080), "1080p @ 150% -> 2x")
	assert_true(UiThemeAssets.should_use_hidpi_for_window(150, 2560, 1440), "1440p @ 150% -> 2x")
	assert_true(UiThemeAssets.should_use_hidpi_for_window(100, 3840, 2160), "4K @ 100% -> 2x")


func test_ui_theme_assets_path_helpers_and_2x_to_1x_fallback_resolution() -> void:
	assert_eq(UiThemeAssets.to_1x_path(""), "", "to_1x_path preserves empty string")
	assert_eq(UiThemeAssets.to_1x_path("res://assets/ui/frames/panel.png"), "res://assets/ui/frames/panel_1x.png", "2x path maps to _1x sibling")
	assert_eq(UiThemeAssets.to_1x_path("res://assets/ui/frames/panel_1x.png"), "res://assets/ui/frames/panel_1x.png", "already-_1x path is idempotent")
	assert_eq(UiThemeAssets.to_1x_path("res://assets/ui/frames/panel@2x.png"), "res://assets/ui/frames/panel_1x.png", "@2x path maps to _1x sibling")
	assert_eq(UiThemeAssets.to_1x_path("frames/noext"), "frames/noext_1x", "extensionless path appends _1x")

	assert_eq(UiThemeAssets.candidate_2x_paths(""), PackedStringArray(), "candidate_2x_paths empty on empty input")
	assert_eq(
		UiThemeAssets.candidate_2x_paths("res://assets/ui/frames/panel_1x.png"),
		PackedStringArray(["res://assets/ui/frames/panel.png", "res://assets/ui/frames/panel@2x.png"]),
		"_1x input probes unsuffixed 2x master then @2x"
	)
	assert_eq(
		UiThemeAssets.candidate_2x_paths("res://assets/ui/frames/panel.png"),
		PackedStringArray(["res://assets/ui/frames/panel@2x.png", "res://assets/ui/frames/panel.png"]),
		"unsuffixed input probes @2x then unsuffixed master"
	)
	assert_eq(
		UiThemeAssets.candidate_2x_paths("res://assets/ui/frames/panel@2x.png"),
		PackedStringArray(["res://assets/ui/frames/panel@2x.png", "res://assets/ui/frames/panel.png"]),
		"@2x input probes @2x then unsuffixed master"
	)

	var both_present := {
		"res://assets/ui/frames/a.png": true,
		"res://assets/ui/frames/a_1x.png": true,
		"res://assets/ui/frames/b@2x.png": true,
		"res://assets/ui/frames/b.png": true,
		"res://assets/ui/frames/b_1x.png": true,
		"res://assets/ui/frames/only1x_1x.png": true,
		"res://assets/ui/frames/only2x.png": true,
	}
	var exists_fn := func(p: String) -> bool: return both_present.has(p)

	# 1x scale selects _1x sibling
	var r_1x: Dictionary = UiThemeAssets.resolve_texture_path("frames/a.png", 1.0, exists_fn)
	assert_eq(str(r_1x.path), "res://assets/ui/frames/a_1x.png", "1.0x resolves relative path to _1x sibling")
	assert_false(bool(r_1x.is_2x), "1.0x marks is_2x = false")

	# 1.5x / 2.0x selects 2x master (@2x preferred when present, else unsuffixed)
	var r_2x: Dictionary = UiThemeAssets.resolve_texture_path("frames/a.png", 1.5, exists_fn)
	assert_eq(str(r_2x.path), "res://assets/ui/frames/a.png", "1.5x resolves to 2x master")
	assert_true(bool(r_2x.is_2x), "1.5x marks is_2x = true")

	var r_at2x: Dictionary = UiThemeAssets.resolve_texture_path("frames/b.png", 2.0, exists_fn)
	assert_eq(str(r_at2x.path), "res://assets/ui/frames/b@2x.png", "2.0x prefers @2x variant when present")
	assert_true(bool(r_at2x.is_2x), "2.0x @2x marks is_2x = true")

	# 2x -> 1x clean fallback when 2x file is absent
	var r_fb: Dictionary = UiThemeAssets.resolve_texture_path("frames/only1x.png", 2.0, exists_fn)
	assert_eq(str(r_fb.path), "res://assets/ui/frames/only1x_1x.png", "missing 2x master cleanly falls back to _1x at 2.0x")
	assert_false(bool(r_fb.is_2x), "2x->1x fallback marks is_2x = false")

	# 1x fallback to base when _1x is absent
	var r_only2x: Dictionary = UiThemeAssets.resolve_texture_path("frames/only2x.png", 1.0, exists_fn)
	assert_eq(str(r_only2x.path), "res://assets/ui/frames/only2x.png", "missing _1x falls back to base file")
	assert_true(bool(r_only2x.is_2x), "unsuffixed base fallback infers is_2x = true")

	# Empty and nonexistent paths
	assert_eq(str(UiThemeAssets.resolve_texture_path("", 2.0, exists_fn).path), "", "empty path resolves empty")
	var r_miss: Dictionary = UiThemeAssets.resolve_texture_path("frames/nope.png", 2.0, exists_fn)
	assert_eq(str(r_miss.path), "", "missing asset resolves empty path")
	assert_false(bool(r_miss.is_2x), "missing asset marks is_2x = false")

	# resolve_topbar_paths resolves all 4 chrome keys with 2x->1x fallback and ignores extraneous keys
	var tb_cfg := {
		"strip": "frames/a.png",
		"cartouche": "frames/only1x.png",
		"socket": "frames/b.png",
		"divider": "",
		"ignored_key": "frames/a.png",
	}
	var tb_2x: Dictionary = UiThemeAssets.resolve_topbar_paths(tb_cfg, 2.0, exists_fn)
	assert_eq(str(tb_2x.get("strip", "")), "res://assets/ui/frames/a.png", "topbar strip resolves 2x")
	assert_eq(str(tb_2x.get("cartouche", "")), "res://assets/ui/frames/only1x_1x.png", "topbar cartouche falls back to 1x")
	assert_eq(str(tb_2x.get("socket", "")), "res://assets/ui/frames/b@2x.png", "topbar socket resolves @2x")
	assert_false(tb_2x.has("divider"), "empty divider omitted from resolved topbar paths")
	assert_false(tb_2x.has("ignored_key"), "non-topbar keys ignored")


func test_ui_theme_assets_nine_slice_and_texture_loader_behavior() -> void:
	UiThemeAssets.clear_cache()
	var piece := {
		"file": "frames/frame_board.png",
		"margins": [188, 55, 189, 14],
	}

	# 1. At 1.0x, build_nine_slice returns standard StyleBoxTexture with halved logical margins
	var errs_1x: Array = []
	var sb_1x: StyleBox = UiThemeAssets.build_nine_slice(piece, Color("#332211"), 8.0, 1.0, errs_1x, true)
	assert_eq(errs_1x, [], "1x nine-slice on shipped frame_board produces 0 errors")
	assert_true(sb_1x is StyleBoxTexture, "1.0x builds StyleBoxTexture")
	var sbt := sb_1x as StyleBoxTexture
	assert_true(sbt.texture != null, "1.0x StyleBoxTexture has loaded texture")
	assert_near(sbt.texture_margin_left, 94.0, 0.01, "1x left texture margin = 188 / 2")
	assert_near(sbt.texture_margin_top, 27.5, 0.01, "1x top texture margin = 55 / 2")
	assert_near(sbt.texture_margin_right, 94.5, 0.01, "1x right texture margin = 189 / 2")
	assert_near(sbt.texture_margin_bottom, 7.0, 0.01, "1x bottom texture margin = 14 / 2")
	assert_near(sbt.content_margin_left, 47.0, 0.01, "1x left content margin = max(pad, 188/4)")
	assert_near(sbt.content_margin_top, 8.0, 0.01, "1x top content margin = pad")
	assert_true(sbt.draw_center, "1x draw_center respects true flag")

	# 2. At 2.0x, build_nine_slice returns HiDpiNineSliceStyleBox with source_scale=2.0 and identical logical margins
	var errs_2x: Array = []
	var sb_2x: StyleBox = UiThemeAssets.build_nine_slice(piece, Color("#332211"), 8.0, 2.0, errs_2x, false)
	assert_eq(errs_2x, [], "2x nine-slice on shipped frame_board produces 0 errors")
	assert_true(sb_2x is UiThemeAssets.HiDpiNineSliceStyleBox, "2.0x builds HiDpiNineSliceStyleBox")
	var hi := sb_2x as UiThemeAssets.HiDpiNineSliceStyleBox
	assert_true(hi.texture != null, "2.0x HiDpiNineSliceStyleBox has loaded 2x texture")
	assert_near(hi.source_scale, 2.0, 0.001, "HiDpiNineSliceStyleBox source_scale == 2.0")
	assert_near(hi.texture_margin_left, sbt.texture_margin_left, 0.01, "2x logical left margin matches 1x")
	assert_near(hi.texture_margin_top, sbt.texture_margin_top, 0.01, "2x logical top margin matches 1x")
	assert_near(hi.texture_margin_right, sbt.texture_margin_right, 0.01, "2x logical right margin matches 1x")
	assert_near(hi.texture_margin_bottom, sbt.texture_margin_bottom, 0.01, "2x logical bottom margin matches 1x")
	assert_near(hi.content_margin_left, sbt.content_margin_left, 0.01, "2x logical content margin matches 1x")
	assert_false(hi.draw_center, "2x draw_center respects false flag")

	# 3. Missing piece falls back cleanly to StyleBoxFlat with fallback bg_color, pad, and error report
	var errs_miss: Array = []
	var fb_col := Color("#442233")
	var sb_miss: StyleBox = UiThemeAssets.build_nine_slice(
		{"file": "frames/__nonexistent_piece__.png", "margins": [16, 16, 16, 16]},
		fb_col,
		12.0,
		2.0,
		errs_miss
	)
	assert_true(sb_miss is StyleBoxFlat, "missing piece falls back to StyleBoxFlat")
	var sbf := sb_miss as StyleBoxFlat
	assert_eq(sbf.bg_color, fb_col, "StyleBoxFlat uses fallback color")
	assert_near(sbf.content_margin_left, 12.0, 0.01, "StyleBoxFlat applies pad as content margin")
	assert_eq(errs_miss.size(), 1, "missing piece records 1 diagnostic error")
	assert_true(str(errs_miss[0]).contains("texture missing:"), "missing piece error uses texture missing prefix")

	# 4. load_texture caches real assets and reports missing textures cleanly
	var load_errs: Array = []
	var tex_1x: Texture2D = UiThemeAssets.load_texture("frames/frame_board.png", 1.0, load_errs)
	var tex_1x_again: Texture2D = UiThemeAssets.load_texture("frames/frame_board.png", 1.0, load_errs)
	var tex_2x: Texture2D = UiThemeAssets.load_texture("frames/frame_board.png", 2.0, load_errs)
	assert_eq(load_errs, [], "load_texture on shipped asset produces 0 errors")
	assert_true(tex_1x != null and tex_2x != null, "load_texture loads both 1x and 2x shipped textures")
	assert_eq(tex_1x, tex_1x_again, "load_texture returns cached Texture2D on repeat call")
	var tex_miss: Texture2D = UiThemeAssets.load_texture("frames/__missing_tex__.png", 1.0, load_errs)
	assert_eq(tex_miss, null, "load_texture returns null for missing texture")
	assert_eq(load_errs.size(), 1, "load_texture records diagnostic error for missing texture")
	UiThemeAssets.clear_cache()
