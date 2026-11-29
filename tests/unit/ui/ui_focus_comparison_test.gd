extends DaoTestSuite
## FocusComparison modal (design/ux/hud.md, element 29): Rosewood & Brass modal chrome, recessed parchment cards with
## sepia hairlines, 2px antique-brass highlight + "Current" badge pill, on-palette delta chips, selection & confirm
## signal emission, close/Cancel/Esc handling, darkened dim scrim, and safe 720p viewport containment.


func _sample_options() -> Array:
	return [
		{
			"id": TurnController.FOCUS_CULTIVATE,
			"label": "Cultivate",
			"note": "one season here",
			"enabled": true,
			"deltas": [
				{"text": "+14% Tu vi", "tone": "jade"},
				{"text": "1 season", "tone": "gilt"},
				{"text": "-0.25 y lifespan", "tone": "cinnabar"},
			],
		},
		{
			"id": TurnController.FOCUS_EXPLORE,
			"label": "Explore",
			"note": "search this place for a season",
			"enabled": true,
		},
		{
			"id": TurnController.FOCUS_MISSION,
			"label": "Mission",
			"note": "a mission or bounty here",
			"enabled": false,
			"reason": "No work here: go to your sect's headquarters or a town or city with bounties.",
		},
		{
			"id": TurnController.FOCUS_TRAVEL + ":l5",
			"label": "Travel to Qinghe",
			"note": "market, bounties",
			"enabled": true,
		},
	]


func _comparison() -> FocusComparison:
	var fc: FocusComparison = auto_free(FocusComparison.new())
	add_child(fc)
	return fc


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


func test_renders_rosewood_modal_chrome_parchment_cards_and_palette_deltas() -> void:
	var fc := _comparison()
	fc.open(_sample_options(), TurnController.FOCUS_CULTIVATE)

	assert_true(fc.visible, "modal opens visible")
	assert_eq(fc.theme_type_variation, &"WindowPanel", "uses WindowPanel rosewood/parchment frame variation")

	var divider: ColorRect = _find(fc, "HeaderDivider") as ColorRect
	assert_true(divider != null, "has 1px antique-brass header divider")
	assert_eq(divider.color, Illustrated.BRASS_DIM, "header divider uses antique-brass dim color")
	assert_near(divider.custom_minimum_size.y, 1.0, 0.01, "header divider is 1px tall")

	var close_btn: Button = _find(fc, "CloseButton") as Button
	assert_true(close_btn != null and close_btn.text == "×", "has crisp close button")

	var confirm_btn: Button = _find(fc, "ConfirmButton") as Button
	assert_true(confirm_btn != null, "has Confirm button")
	assert_eq(confirm_btn.text, "Confirm", "Confirm button keeps exact text expected by MapScreen")
	assert_eq(confirm_btn.theme_type_variation, &"CommitButton", "Confirm button uses CommitButton variation")

	# Unselected enabled card uses recessed parchment with 1px sepia hairline (#7A5C38)
	var explore_card: PanelContainer = _find(fc, "OptionCard_explore") as PanelContainer
	assert_true(explore_card != null, "Explore card is rendered")
	var explore_sb: StyleBoxFlat = explore_card.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(explore_sb != null, "Explore card has StyleBoxFlat")
	assert_eq(explore_sb.border_color, Illustrated.SEPIA, "unselected card uses #7A5C38 sepia hairline")
	assert_eq(explore_sb.border_width_left, 1, "unselected card border is 1px")
	assert_eq(explore_sb.border_width_top, 1, "unselected card top border is 1px")

	# Explicit deltas render with on-palette jade, gilt, and cinnabar ink colors
	var cult_card: PanelContainer = _find(fc, "OptionCard_cultivate") as PanelContainer
	var deltas_box: Control = _find(cult_card, "OptionDeltas") as Control
	assert_true(deltas_box != null and deltas_box.get_child_count() == 3, "Cultivate renders all 3 delta chips")
	var chip_colors: Array = []
	for chip in deltas_box.get_children():
		var lbl: Label = _find(chip, "DeltaLabel") as Label
		chip_colors.append(lbl.get_theme_color(&"font_color"))
	assert_eq(chip_colors, [FocusComparison.TONE_JADE, FocusComparison.TONE_GILT, FocusComparison.TONE_CINNABAR],
		"delta chips use on-palette jade, gilt, and cinnabar colors")

	# Disabled option is greyed out with refusal reason in cinnabar and disabled select button
	var mission_card: PanelContainer = _find(fc, "OptionCard_mission") as PanelContainer
	var mission_btn: Button = _find(mission_card, "OptionSelect_mission") as Button
	var mission_reason: Label = _find(mission_card, "OptionReason") as Label
	assert_true(mission_btn.disabled, "unavailable option button is disabled")
	assert_true(mission_reason != null and mission_reason.text.contains("No work here"), "unavailable reason is displayed")
	assert_eq(mission_reason.get_theme_color(&"font_color"), FocusComparison.TONE_CINNABAR, "refusal reason uses cinnabar")


func test_active_focus_brass_highlight_and_current_badge_pill() -> void:
	var fc := _comparison()
	fc.open(_sample_options(), TurnController.FOCUS_CULTIVATE)

	assert_eq(fc.selected_id(), TurnController.FOCUS_CULTIVATE, "preselected focus is active on open")

	var cult_card: PanelContainer = _find(fc, "OptionCard_cultivate") as PanelContainer
	var cult_sb: StyleBoxFlat = cult_card.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(cult_sb.border_color, Illustrated.BRASS, "active card uses antique-brass border (#C9A25A)")
	assert_eq(cult_sb.border_width_left, 2, "active card border is 2px")
	assert_eq(cult_sb.border_width_right, 2, "active card right border is 2px")

	var cult_badge: Control = _find(cult_card, "CurrentBadge") as Control
	var cult_badge_lbl: Label = _find(cult_badge, "CurrentBadgeLabel") as Label
	assert_true(cult_badge != null and cult_badge.visible, "active focus shows Current badge pill")
	assert_eq(cult_badge_lbl.text, "Current", "badge pill reads Current")

	var explore_card: PanelContainer = _find(fc, "OptionCard_explore") as PanelContainer
	var explore_badge: Control = _find(explore_card, "CurrentBadge") as Control
	assert_false(explore_badge.visible, "non-current option hides Current badge pill")

	# Switching selection moves the 2px antique-brass border to the newly selected option while preserving Current pill
	var explore_btn: Button = _find(explore_card, "OptionSelect_explore") as Button
	explore_btn.button_pressed = true
	assert_eq(fc.selected_id(), TurnController.FOCUS_EXPLORE, "toggling Explore updates selected_id")

	var explore_sb_after: StyleBoxFlat = explore_card.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(explore_sb_after.border_color, Illustrated.BRASS, "newly selected card gets antique-brass border")
	assert_eq(explore_sb_after.border_width_left, 2, "newly selected card gets 2px border")
	assert_eq(explore_btn.text, "Selected", "selected card button text reads Selected")

	var cult_sb_after: StyleBoxFlat = cult_card.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(cult_sb_after.border_color, Illustrated.SEPIA, "deselected card returns to 1px sepia hairline")
	assert_eq(cult_sb_after.border_width_left, 1, "deselected card border returns to 1px")
	assert_true(cult_badge.visible, "original focus retains its Current badge pill")


func test_selection_and_confirm_emit_confirmed_signal() -> void:
	var fc := _comparison()
	var got_confirmed: Array = []
	var got_cancelled: Array = []
	fc.confirmed.connect(func(oid: String): got_confirmed.append(oid))
	fc.cancelled.connect(func(): got_cancelled.append(true))

	fc.open(_sample_options(), TurnController.FOCUS_CULTIVATE)
	var travel_btn: Button = _find(fc, "OptionSelect_travel_l5") as Button
	assert_true(travel_btn != null, "Travel option button exists")
	travel_btn.button_pressed = true
	assert_eq(fc.selected_id(), TurnController.FOCUS_TRAVEL + ":l5")

	var confirm_btn: Button = _find(fc, "ConfirmButton") as Button
	confirm_btn.pressed.emit()
	assert_false(fc.visible, "confirming hides the modal")
	assert_eq(got_confirmed, [TurnController.FOCUS_TRAVEL + ":l5"], "confirmed emits the selected option id")
	assert_eq(got_cancelled.size(), 0, "confirming does not emit cancelled")

	# Re-open with all options disabled: confirm is disabled and confirm() cancels cleanly
	fc.open([{"id": "mission", "label": "Mission", "enabled": false, "reason": "Locked"}], "mission")
	assert_eq(fc.selected_id(), "", "no enabled option selected")
	assert_true(confirm_btn.disabled, "Confirm button disabled when nothing is selectable")
	fc.confirm()
	assert_false(fc.visible, "confirm with no selection closes modal")
	assert_eq(got_cancelled.size(), 1, "confirm with no selection emits cancelled")


func test_close_cancel_and_esc_emit_cancelled() -> void:
	var fc := _comparison()
	var got_confirmed: Array = []
	var got_cancelled: Array = []
	fc.confirmed.connect(func(oid: String): got_confirmed.append(oid))
	fc.cancelled.connect(func(): got_cancelled.append(true))

	# 1. Close (×) button
	fc.open(_sample_options(), TurnController.FOCUS_CULTIVATE)
	(_find(fc, "CloseButton") as Button).pressed.emit()
	assert_false(fc.visible, "Close button hides modal")
	assert_eq(got_cancelled.size(), 1, "Close button emits cancelled")

	# 2. Cancel button
	fc.open(_sample_options(), TurnController.FOCUS_CULTIVATE)
	(_find(fc, "CancelButton") as Button).pressed.emit()
	assert_false(fc.visible, "Cancel button hides modal")
	assert_eq(got_cancelled.size(), 2, "Cancel button emits cancelled")

	# 3. Esc key via _unhandled_input
	fc.open(_sample_options(), TurnController.FOCUS_CULTIVATE)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	fc._unhandled_input(esc)
	assert_false(fc.visible, "Esc hides modal")
	assert_eq(got_cancelled.size(), 3, "Esc emits cancelled")

	# 4. Calling cancel() again while hidden does not double-emit
	fc.cancel()
	assert_eq(got_cancelled.size(), 3, "hidden cancel does not re-emit")
	assert_eq(got_confirmed, [], "none of the close paths emitted confirmed")


func test_darkens_centre_dim_scrim_when_opened() -> void:
	var host: Control = auto_free(Control.new())
	add_child(host)
	var dim := ColorRect.new()
	dim.name = "CentreDim"
	dim.color = Color(0, 0, 0, 0.30)
	host.add_child(dim)
	var center := CenterContainer.new()
	host.add_child(center)
	var fc := FocusComparison.new()
	center.add_child(fc)

	fc.open(_sample_options(), TurnController.FOCUS_CULTIVATE)
	assert_eq(dim.color, FocusComparison.SCRIM_COLOR, "CentreDim adopts darkened warm umber scrim")
	assert_near(dim.color.a, 0.60, 0.01, "scrim alpha is ~0.60")


func test_720p_viewport_containment_and_antique_brass_scrollbar() -> void:
	var gd := GameData.load_from("res://assets/data")
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var fc := _comparison()
	fc.theme = built.theme
	fc.theme_type_variation = &"WindowPanel"

	# Standard 4 options fit inside 720p with comfortable margins
	fc.open(_sample_options(), TurnController.FOCUS_CULTIVATE)
	fc.fit_height(720.0)
	fc.size = fc.get_combined_minimum_size()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(fc.size.x <= 1280.0 - 32.0, "modal width (%.1f) fits 1280px" % fc.size.x)
	assert_true(fc.size.y <= 720.0 - 32.0, "standard modal height (%.1f) fits comfortably inside 720p" % fc.size.y)

	# Crowded 8-option list clamps cleanly inside 720p and activates the antique-brass vertical scrollbar
	var many: Array = _sample_options()
	for i in range(4):
		many.append({
			"id": "travel:extra_%d" % i,
			"label": "Travel to Distant Peak %d" % (i + 1),
			"note": "sect, market, bounties — two seasons over mountain roads",
			"enabled": true,
		})
	fc.open(many, TurnController.FOCUS_CULTIVATE)
	fc.fit_height(720.0)
	fc.size = fc.get_combined_minimum_size()
	await get_tree().process_frame
	await get_tree().process_frame

	var scroll: ScrollContainer = _find(fc, "OptionsScroll") as ScrollContainer
	var rows: VBoxContainer = _find(fc, "OptionRows") as VBoxContainer
	var vbar: VScrollBar = scroll.get_v_scroll_bar()
	assert_true(fc.size.y <= 720.0 - 32.0, "crowded 8-option modal height (%.1f) stays clamped inside 720p" % fc.size.y)
	assert_true(rows.get_combined_minimum_size().y > scroll.size.y,
		"crowded options (%.1f) overflow scroll viewport (%.1f) so scrolling engages" % [rows.get_combined_minimum_size().y, scroll.size.y])
	assert_true(vbar != null, "vertical scrollbar exists")
	var grabber: StyleBoxFlat = vbar.get_theme_stylebox(&"grabber") as StyleBoxFlat
	assert_true(grabber != null, "vertical scrollbar has explicit grabber stylebox")
	assert_eq(grabber.bg_color, FocusComparison.SCROLL_THUMB_BG, "scrollbar thumb uses antique-brass fill")
	assert_eq(grabber.border_color, Illustrated.BRASS, "scrollbar thumb uses antique-brass border")


func test_720p_centered_modal_rect_stays_strictly_within_z1_z4_corridor() -> void:
	var gd := GameData.load_from("res://assets/data")
	var built: Dictionary = RosewoodTheme.build(gd.file("ui_hud").get("theme", {}), {}, "paper")
	var stage: CenterContainer = auto_free(CenterContainer.new())
	stage.position = Vector2.ZERO
	stage.size = Vector2(1280, 720)
	add_child(stage)

	var fc := FocusComparison.new()
	fc.theme = built.theme
	fc.theme_type_variation = &"WindowPanel"
	stage.add_child(fc)

	fc.open(_sample_options(), TurnController.FOCUS_CULTIVATE)
	fc.fit_height(720.0)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	var modal_top: float = fc.position.y
	var modal_bottom: float = fc.position.y + fc.size.y
	assert_true(modal_top >= 74.0, "720p centered modal top (%.1f) clears Z1 top bar (>= 74)" % modal_top)
	assert_true(modal_bottom <= 656.0, "720p centered modal bottom (%.1f) clears Z4 bottom bar (<= 656)" % modal_bottom)
	assert_true(modal_top >= 76.0, "720p centered modal top (%.1f) sits comfortably >= 76" % modal_top)
	assert_true(modal_bottom <= 650.0, "720p centered modal bottom (%.1f) sits comfortably <= 650" % modal_bottom)

	var scroll: ScrollContainer = _find(fc, "OptionsScroll") as ScrollContainer
	var rows: VBoxContainer = _find(fc, "OptionRows") as VBoxContainer
	var vbar: VScrollBar = scroll.get_v_scroll_bar()
	assert_true(rows.get_combined_minimum_size().y > scroll.size.y,
		"4-option list (%.1f) engages scrolling inside compact 720p viewport (%.1f) for option 4" % [rows.get_combined_minimum_size().y, scroll.size.y])
	assert_true(vbar != null and vbar.visible, "antique-brass vertical scrollbar is visible for option 4")

	# Card 3 (Mission) and its wrapped unavailability reason fit completely above the initial 720p fold.
	var mission_card: Control = _find(fc, "OptionCard_mission") as Control
	var mission_reason: Control = _find(mission_card, "OptionReason") as Control
	assert_true(mission_card != null and mission_reason != null, "Card 3 Mission and OptionReason exist")
	var scroll_bottom: float = scroll.get_global_rect().end.y
	assert_true(mission_reason.get_global_rect().end.y <= scroll_bottom + 0.5,
		"Card 3 wrapped reason bottom (%.1f) sits above initial 720p scroll edge (%.1f)" % [mission_reason.get_global_rect().end.y, scroll_bottom])
	assert_true(mission_card.get_global_rect().end.y <= scroll_bottom + 0.5,
		"Card 3 Mission card bottom (%.1f) sits completely above initial 720p scroll edge (%.1f)" % [mission_card.get_global_rect().end.y, scroll_bottom])
