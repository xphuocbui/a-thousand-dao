extends DaoTestSuite
## ButtonPressFeedback (production/qa/reports/ui-motion-review-2026-12-19.md, missed opportunity A): a pointer press
## shrinks a button to 0.97 and the release brings it back; keyboard presses, reduced motion, disabled buttons and
## opted-out buttons never move; a hover lift sharing the offset transform survives the release.


func _feedback(pointer: bool = true, reduced: bool = false) -> ButtonPressFeedback:
	var fb := ButtonPressFeedback.new()
	fb.pointer_probe = func() -> bool: return pointer
	fb.reduced_motion_probe = func() -> bool: return reduced
	return fb


func _button() -> Button:
	var b := Button.new()
	b.size = Vector2(120, 40)
	add_child(b)
	return b


func _press_tween(b: BaseButton) -> Tween:
	if not b.has_meta(&"_press_motion_tween"):
		return null
	var tw: Variant = b.get_meta(&"_press_motion_tween")
	return tw as Tween if tw is Tween else null


func test_buttons_added_later_are_wired_and_opt_outs_are_not() -> void:
	var fb := _feedback()
	add_child(fb)
	var b := _button()
	assert_true(b.has_meta(&"_press_motion_wired"), "a button added after the feedback node is wired")
	var opt := Button.new()
	opt.set_meta(ButtonPressFeedback.META_OPT_OUT, true)
	add_child(opt)
	assert_false(opt.has_meta(&"_press_motion_wired"), "no_press_motion opts out")
	var lbl := Label.new()
	assert_false(fb.wire(lbl), "only buttons are wired")
	lbl.free()
	opt.free()
	b.free()
	fb.free()


func test_a_pointer_press_shrinks_and_the_release_restores() -> void:
	var fb := _feedback()
	var b := _button()
	fb.wire(b)
	b.button_down.emit()
	var tw: Tween = _press_tween(b)
	assert_true(tw != null and tw.is_valid(), "press starts a tween")
	assert_true(b.offset_transform_enabled, "the container-safe offset transform is on")
	assert_true(b.offset_transform_visual_only, "hit testing keeps the full rect")
	assert_eq(b.offset_transform_pivot_ratio, Vector2(0.5, 0.5), "it shrinks about its centre")
	tw.custom_step(1.0)
	assert_near(b.offset_transform_scale.x, UiMotion.PRESS_SCALE, 0.0001, "pressed scale is 0.97")
	b.button_up.emit()
	var tw2: Tween = _press_tween(b)
	assert_true(tw2 != null and tw2.is_valid(), "release starts a tween")
	tw2.custom_step(1.0)
	assert_eq(b.offset_transform_scale, Vector2.ONE, "released back to 1")
	assert_false(b.offset_transform_enabled, "and the offset transform is off again")
	b.free()
	fb.free()


func test_keyboard_reduced_motion_and_disabled_presses_never_move() -> void:
	for case in [["keyboard", false, false, false], ["reduced", true, true, false], ["disabled", true, false, true]]:
		var fb := _feedback(bool(case[1]), bool(case[2]))
		var b := _button()
		b.disabled = bool(case[3])
		fb.wire(b)
		b.button_down.emit()
		assert_true(_press_tween(b) == null, "%s: no tween" % case[0])
		assert_eq(b.offset_transform_scale, Vector2.ONE, "%s: no scale" % case[0])
		b.button_up.emit()
		assert_false(b.offset_transform_enabled, "%s: the offset transform stays off" % case[0])
		b.free()
		fb.free()


func test_a_hover_lift_sharing_the_offset_transform_survives_the_release() -> void:
	var fb := _feedback()
	var b := _button()
	fb.wire(b)
	b.offset_transform_enabled = true
	b.offset_transform_position = Vector2(0, -2)   # e.g. a perk card's hover lift
	b.button_down.emit()
	_press_tween(b).custom_step(1.0)
	b.button_up.emit()
	_press_tween(b).custom_step(1.0)
	assert_eq(b.offset_transform_scale, Vector2.ONE)
	assert_true(b.offset_transform_enabled, "the lift keeps its offset transform")
	assert_eq(b.offset_transform_position, Vector2(0, -2), "and its position")
	b.free()
	fb.free()
