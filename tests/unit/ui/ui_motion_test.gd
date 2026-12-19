extends DaoTestSuite
## UiMotion (production/qa/reports/ui-motion-review-2026-12-19.md): the shared curves are exact at the ends, rise
## monotonically, match their CSS cubic-bezier definitions at known points, and the durations stay in the motion
## budgets (press 100-160 ms, popover 125-200 ms, every UI move under 300 ms, exit faster than entrance).


func test_curves_are_exact_at_both_ends() -> void:
	assert_eq(UiMotion.ease_out(0.0), 0.0)
	assert_eq(UiMotion.ease_out(1.0), 1.0)
	assert_eq(UiMotion.ease_in_out(0.0), 0.0)
	assert_eq(UiMotion.ease_in_out(1.0), 1.0)
	assert_eq(UiMotion.ease_out(-0.5), 0.0, "clamped below")
	assert_eq(UiMotion.ease_out(1.5), 1.0, "clamped above")


func test_curves_rise_monotonically() -> void:
	var prev_o: float = 0.0
	var prev_io: float = 0.0
	for i in range(1, 101):
		var x: float = i / 100.0
		var o: float = UiMotion.ease_out(x)
		var io: float = UiMotion.ease_in_out(x)
		assert_true(o >= prev_o - 0.000001, "ease_out rises at x = %.2f" % x)
		assert_true(io >= prev_io - 0.000001, "ease_in_out rises at x = %.2f" % x)
		prev_o = o
		prev_io = io


func test_ease_out_is_front_loaded_and_ease_in_out_is_slow_fast_slow() -> void:
	# cubic-bezier(0.23, 1, 0.32, 1): most of the change happens in the first third.
	assert_true(UiMotion.ease_out(0.25) > 0.75, "strong ease-out: > 75 %% done at a quarter (%.3f)" % UiMotion.ease_out(0.25))
	assert_true(UiMotion.ease_out(0.1) > UiMotion.ease_out(0.05))
	# cubic-bezier(0.77, 0, 0.175, 1): slow start, fast middle (a bit past half at half time), soft landing.
	assert_near(UiMotion.ease_in_out(0.5), 0.6, 0.05, "ease-in-out is a little past half way at half time")
	assert_true(UiMotion.ease_in_out(0.2) < 0.1, "ease-in-out starts slow")


func test_bezier_matches_a_linear_definition() -> void:
	var linear := Vector4(1.0 / 3.0, 1.0 / 3.0, 2.0 / 3.0, 2.0 / 3.0)
	for x in [0.1, 0.37, 0.5, 0.83]:
		assert_near(UiMotion.cubic_bezier(linear, x), x, 0.0005, "a straight bezier is linear at %.2f" % x)


func test_durations_stay_in_the_motion_budgets() -> void:
	assert_true(UiMotion.PRESS_SEC >= 0.1 and UiMotion.PRESS_SEC <= 0.16, "press 100-160 ms")
	assert_true(UiMotion.RELEASE_SEC >= 0.1 and UiMotion.RELEASE_SEC <= 0.16, "release 100-160 ms")
	assert_true(UiMotion.POPOVER_SEC >= 0.125 and UiMotion.POPOVER_SEC <= 0.2, "popover 125-200 ms")
	assert_true(UiMotion.ENTER_SEC < 0.3 and UiMotion.EXIT_SEC < 0.3, "UI motion under 300 ms")
	assert_true(UiMotion.EXIT_SEC < UiMotion.ENTER_SEC, "the exit is faster than the entrance")
	assert_true(UiMotion.PRESS_SCALE >= 0.95 and UiMotion.PRESS_SCALE <= 0.98, "press scale stays subtle")
	assert_true(UiMotion.POPOVER_FROM_SCALE >= 0.9 and UiMotion.POPOVER_FROM_SCALE < 1.0, "never scale from 0")


func test_the_curves_drive_a_tween_as_custom_interpolators() -> void:
	var c := Control.new()
	add_child(c)
	var tw: Tween = c.create_tween()
	var pt: PropertyTweener = tw.tween_property(c, "modulate:a", 0.0, UiMotion.EXIT_SEC).set_custom_interpolator(
		UiMotion.ease_out
	)
	assert_true(pt != null, "UiMotion.ease_out is a valid custom interpolator")
	tw.kill()
	c.free()


func test_resume_entrance_fade_continues_from_the_current_alpha_instead_of_restarting() -> void:
	var panel := PanelContainer.new()
	add_child(panel)
	# Headless (the test runner) and reduced motion snap to opaque with no tween.
	assert_true(WindowUiHelpers.resume_entrance_fade(panel, 0.6) == null, "headless: no tween")
	assert_eq(panel.modulate.a, 1.0, "headless: opaque at once")
	assert_true(WindowUiHelpers.resume_entrance_fade(panel, 0.6, true, true) == null, "reduced motion: no tween")
	assert_eq(panel.modulate.a, 1.0, "reduced motion: opaque at once")
	# Live path: starts where the exit fade was stopped, no settle offset, tracked like an entrance.
	var tw: Tween = WindowUiHelpers.resume_entrance_fade(panel, 0.6, false, true)
	assert_true(tw != null and tw.is_valid(), "a live resume creates a tween")
	assert_near(panel.modulate.a, 0.6, 0.0001, "it starts from the stopped alpha, not from 0 (no blink)")
	assert_false(panel.offset_transform_enabled, "no -8 px restart: the window does not jump")
	assert_true(panel.has_meta(WindowUiHelpers.META_ENTRANCE_TWEEN), "stop_entrance_fade can still cancel it")
	WindowUiHelpers.stop_entrance_fade(panel)
	assert_false(tw.is_valid(), "stop_entrance_fade kills the resume")
	assert_eq(panel.modulate.a, 1.0)
	# Already opaque: nothing to resume.
	assert_true(WindowUiHelpers.resume_entrance_fade(panel, 1.0, false, true) == null, "opaque: no tween")
	remove_child(panel)
	panel.free()


func test_window_and_screen_exits_no_longer_ease_in() -> void:
	for path in [
		"res://src/ui/windows/window_host.gd",
		"res://src/ui/windows/full_screen_host.gd",
		"res://src/ui/windows/refining_window.gd",
	]:
		var src: String = FileAccess.get_file_as_string(path)
		assert_true(src.length() > 0, "%s loads" % path)
		var ease_in: bool = src.contains("Tween.EASE_IN\n") or src.contains("Tween.EASE_IN\r") or src.contains("Tween.EASE_IN)")
		assert_false(ease_in, "%s: no ease-in on UI" % path)


func test_watchlist_popover_frame_lives_on_the_shell_so_it_can_fade_and_grow() -> void:
	var pop: ObserverWatchlistPopover = auto_free(ObserverWatchlistPopover.new())
	assert_true(pop.transparent_bg, "the window itself is transparent")
	assert_true(pop.get_theme_stylebox(&"panel") is StyleBoxEmpty, "the window draws no frame")
	var shell: PanelContainer = pop._shell
	var sb: StyleBox = shell.get_theme_stylebox(&"panel")
	assert_true(sb is StyleBoxFlat, "the shell draws the rosewood frame")
	assert_eq((sb as StyleBoxFlat).content_margin_left, 10.0, "same inner padding as before")
	assert_eq((sb as StyleBoxFlat).content_margin_top, 8.0)
	# Headless: an armed open is instant and leaves the shell opaque and unscaled.
	pop.arm_open_motion(true)
	pop._on_about_to_popup()
	assert_false(pop.is_open_motion_playing(), "headless runs never animate")
	assert_eq(shell.modulate.a, 1.0)
	assert_eq(shell.offset_transform_scale, Vector2.ONE)
