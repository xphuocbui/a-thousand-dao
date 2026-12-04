class_name FocusComparison
extends PanelContainer
## Season focus comparison modal (design/ux/hud.md, element 29): presents every seasonal focus the player can take as
## recessed parchment comparison cards inside a Rosewood & Brass modal panel. One option is preselected and set only
## when the player confirms; unavailable focuses render muted with their reason.

## The player confirmed focus [param option_id] (an option's "id").
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal confirmed(option_id: String)
## The player closed the window without choosing.
signal cancelled
## Player toggled an opt-in Travel utility talisman (`suc_dia` or `an_than`) on a Travel focus card.
signal utility_talisman_toggled(template_id: String, on: bool)

const SCRIM_COLOR := Color(0.04, 0.02, 0.01, 0.60)
const AMBER_WARN_BG := Color("#F2E4C4")
const AMBER_WARN_BORDER := Color("#C98A28")
const AMBER_WARN_INK := Color("#6E4600")
const MODAL_WIDTH := 540.0
const LIST_WIDTH := 488.0
const CARD_TEXT_WIDTH := 420.0
const LIST_MIN_HEIGHT := 120.0
const LIST_MAX_HEIGHT_1080 := 540.0
const LIST_MAX_HEIGHT_720 := 324.0
const COMPACT_LAYOUT_H := 760.0
const CHROME_RESERVE_H := 240.0
const CHROME_RESERVE_COMPACT_H := 340.0

const CARD_BG := Color("#E5D7B4")
const CARD_HOVER_BG := Color("#ECE0C2")
const CARD_SELECTED_BG := Color("#EFE2BE")
const CARD_DISABLED_BG := RosewoodTheme.DISABLED_PAPER_BG
const CARD_BORDER := Illustrated.SEPIA           # #7A5C38 1px sepia hairline
const ACTIVE_BORDER := Illustrated.BRASS         # #C9A25A 2px antique-brass highlight
const CURRENT_BADGE_BG := Color("#2A1A12")
const CURRENT_BADGE_TEXT := Color("#F0D99E")

const TONE_INK := Illustrated.INK                # #2B2118
const TONE_GILT := Illustrated.GILT              # #5E4316
const TONE_JADE := Color("#1E5E3A")
const TONE_CINNABAR := Illustrated.CINNABAR      # #84191B

const SCROLL_TRACK_BG := Color(0.165, 0.102, 0.071, 0.22)
const SCROLL_TRACK_BORDER := Color(0.369, 0.263, 0.086, 0.35)
const SCROLL_THUMB_BG := Color("#9E7C40")
const SCROLL_THUMB_HI := Illustrated.BRASS
const SCROLL_THUMB_HI_BORDER := Color("#E6C882")
const SCROLL_THUMB_DOWN := Color("#7D602E")

var _root := VBoxContainer.new()
var _title := Label.new()
var _close := Button.new()
var _check_focus_banner := PanelContainer.new()
var _check_focus_label := Label.new()
var _hint := Label.new()
var _well := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _rows := VBoxContainer.new()
var _cancel := Button.new()
var _confirm := Button.new()
var _group := ButtonGroup.new()

var _selected: String = ""
var _current_id: String = ""
var _check_focus_reason: String = ""
var _cards: Dictionary = {}   # option_id -> {card: PanelContainer, content: VBoxContainer, button: Button, enabled: bool, hovered: bool}
var _option_count: int = 0
var _layout_h: float = 1080.0
var _compact: bool = false
var _last_options: Array = []
var _last_preselect_id: String = ""
var _last_check_focus_reason: String = ""


func _init() -> void:
	visible = false
	theme_type_variation = &"WindowPanel"
	custom_minimum_size = Vector2(MODAL_WIDTH, 0)

	_root.name = "ModalRoot"
	_root.add_theme_constant_override(&"separation", 8)
	add_child(_root)

	var header := HBoxContainer.new()
	header.name = "HeaderRow"
	header.add_theme_constant_override(&"separation", 8)
	_root.add_child(header)

	_title.name = "HeaderTitle"
	_title.text = _t("ui.focus.season_focus")
	_title.theme_type_variation = &"HeadingLabel"
	_title.add_theme_color_override(&"font_color", TONE_INK)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size = Vector2(CARD_TEXT_WIDTH, 0)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)

	_close.name = "CloseButton"
	_close.text = "×"
	_close.custom_minimum_size = Vector2(30, 30)
	_close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_close.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_close, _t("ui.focus.close_esc"))
	_close.pressed.connect(cancel)
	header.add_child(_close)

	var header_rule := ColorRect.new()
	header_rule.name = "HeaderDivider"
	header_rule.color = Illustrated.BRASS_DIM   # #8A6D3B 1px antique-brass divider
	header_rule.custom_minimum_size = Vector2(0, 1)
	header_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(header_rule)

	_check_focus_banner.name = "CheckFocusBanner"
	_check_focus_banner.visible = false
	var cf_sb := Illustrated.box(AMBER_WARN_BG, TONE_CINNABAR, 2, 7.0, 3)
	_check_focus_banner.add_theme_stylebox_override(&"panel", cf_sb)
	_check_focus_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_check_focus_label.name = "CheckFocusLabel"
	_check_focus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_check_focus_label.custom_minimum_size = Vector2(LIST_WIDTH - 20.0, 0)
	_check_focus_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_check_focus_label.add_theme_font_size_override(&"font_size", 13)
	_check_focus_label.add_theme_color_override(&"font_color", TONE_CINNABAR)
	_check_focus_label.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_check_focus_banner.add_child(_check_focus_label)
	_root.add_child(_check_focus_banner)

	_hint.name = "HintLabel"
	_hint.text = _t("ui.focus.pick_what_this_season_is_for_end_turn_then_r")
	_hint.add_theme_color_override(&"font_color", Color(TONE_INK, 0.84))
	_hint.add_theme_font_size_override(&"font_size", 14)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(LIST_WIDTH - 8.0, 0)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.add_child(_hint)

	_well.name = "OptionsWell"
	_well.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(CARD_BORDER, 0.72), 1, 8.0, 2))
	_well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.add_child(_well)

	_scroll.name = "OptionsScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.custom_minimum_size = Vector2(LIST_WIDTH, LIST_MIN_HEIGHT)
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_style_scrollbar(_scroll.get_v_scroll_bar())
	_well.add_child(_scroll)

	_rows.name = "OptionRows"
	_rows.add_theme_constant_override(&"separation", 8)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)

	var footer_rule := ColorRect.new()
	footer_rule.name = "FooterDivider"
	footer_rule.color = Color(Illustrated.BRASS_DIM, 0.6)
	footer_rule.custom_minimum_size = Vector2(0, 1)
	footer_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(footer_rule)

	var buttons := HBoxContainer.new()
	buttons.name = "FooterButtons"
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override(&"separation", 8)
	_root.add_child(buttons)

	_cancel.name = "CancelButton"
	_cancel.text = _t("ui.dao_do.cancel")
	_cancel.custom_minimum_size = Vector2(108, 36)
	_cancel.pressed.connect(cancel)
	buttons.add_child(_cancel)

	_confirm.name = "ConfirmButton"
	_confirm.text = _t("ui.dao_do.confirm")
	_confirm.theme_type_variation = &"CommitButton"
	_confirm.custom_minimum_size = Vector2(150, 36)
	_confirm.pressed.connect(confirm)
	buttons.add_child(_confirm)


func _ready() -> void:
	_apply_scrim()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)


## Shows [param options] ([{id, label, note, enabled, reason, current?, deltas?, gain?, seasons?, lifespan?, risk?, risk_band?, retreat_preview?}])
## with [param preselect_id] selected and optional highlighted [param check_focus_reason] banner (hud.md:589).
func open(options: Array, preselect_id: String, check_focus_reason: String = "") -> void:
	_last_options = options.duplicate(true)
	_last_preselect_id = preselect_id
	_last_check_focus_reason = check_focus_reason
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_cards.clear()
	_group = ButtonGroup.new()
	_selected = ""
	_current_id = ""
	_check_focus_reason = check_focus_reason.strip_edges()
	if _check_focus_reason != "":
		_check_focus_label.text = _t("ui.focus.check_focus_confirm_a_focus_below_to_acknowl", {"p0": _check_focus_reason})
		_check_focus_banner.visible = true
	else:
		_check_focus_label.text = ""
		_check_focus_banner.visible = false
	_option_count = options.size()
	_scroll.scroll_vertical = 0

	var explicit_current: String = ""
	var has_preselect: bool = false
	for raw_opt in options:
		if not (raw_opt is Dictionary):
			continue
		var opt: Dictionary = raw_opt
		var oid: String = str(opt.get("id", ""))
		if bool(opt.get("current", false)) or bool(opt.get("active", false)):
			explicit_current = oid
		if oid == preselect_id and preselect_id != "":
			has_preselect = true
	_current_id = explicit_current if explicit_current != "" else (preselect_id if has_preselect else "")

	var focus_target: Button = null
	var target_id: String = ""
	for raw_opt in options:
		if not (raw_opt is Dictionary):
			continue
		var o: Dictionary = raw_opt
		var id: String = str(o.get("id", ""))
		var enabled: bool = bool(o.get("enabled", true))
		var built: Dictionary = _build_option_card(o, id, enabled, id != "" and id == _current_id)
		var card: PanelContainer = built.card
		var content: VBoxContainer = built.content
		var btn: Button = built.button
		_cards[id] = {"card": card, "content": content, "button": btn, "enabled": enabled, "hovered": false}
		if enabled:
			if id == preselect_id or focus_target == null:
				focus_target = btn
				target_id = id
		_rows.add_child(card)

	if _current_id == "" and target_id != "":
		_current_id = target_id
		if _cards.has(_current_id):
			var badge: Node = (_cards[_current_id].card as Node).find_child("CurrentBadge", true, false)
			if badge is Control:
				(badge as Control).visible = true

	if focus_target != null:
		focus_target.set_pressed_no_signal(true)
		_selected = target_id
	_confirm.disabled = _selected == ""
	_refresh_card_styles()
	_apply_scrim()
	visible = true
	fit_height()
	_refit_current.call_deferred()
	_trap_focus()
	accessibility_name = _title.text
	var initial_focus: Control = focus_target if focus_target != null else _close
	_focus_now.bind(initial_focus).call_deferred()


func _trap_focus() -> void:
	var focusables: Array[Control] = []
	_collect_focusables(self, focusables)
	if focusables.is_empty():
		return
	var first: Control = focusables[0]
	var last: Control = focusables[-1]
	first.focus_previous = first.get_path_to(last)
	last.focus_next = last.get_path_to(first)
	focus_next = get_path_to(first)
	focus_previous = get_path_to(last)


func _collect_focusables(node: Node, out: Array[Control]) -> void:
	for child in node.get_children():
		if child is Control:
			var ctl := child as Control
			ctl.focus_next = NodePath()
			ctl.focus_previous = NodePath()
			if not ctl.visible:
				continue
			if ctl.focus_mode == Control.FOCUS_ALL:
				out.append(ctl)
		_collect_focusables(child, out)


## Refreshes modal chrome and open option cards in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_title.text = _t("ui.focus.season_focus")
	_close.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_close, _t("ui.focus.close_esc"))
	_hint.text = _t("ui.focus.pick_what_this_season_is_for_end_turn_then_r")
	_cancel.text = _t("ui.dao_do.cancel")
	_confirm.text = _t("ui.dao_do.confirm")
	accessibility_name = _title.text
	if visible and not _last_options.is_empty():
		var keep_sel: String = _selected if _selected != "" else _last_preselect_id
		open(_last_options, keep_sel, _last_check_focus_reason)


## The option id currently selected ("" when none).
func selected_id() -> String:
	return _selected


## Confirms the current selection, as the Confirm button does.
func confirm() -> void:
	_finish(true)


## Closes without choosing, as Cancel, Close or Esc does.
func cancel() -> void:
	_finish(false)


## Clamps the scrollable option list so the modal fits cleanly inside [param layout_h] (e.g. 720p or 1080p) with its
## antique-brass vertical scrollbar active whenever options exceed the clamped viewport.
func fit_height(layout_h: float = 0.0) -> void:
	var vh: float = layout_h
	if vh <= 0.0:
		vh = get_viewport_rect().size.y if is_inside_tree() else _layout_h
	if vh <= 0.0:
		vh = 1080.0
	_layout_h = vh
	var compact: bool = vh <= COMPACT_LAYOUT_H
	_compact = compact
	_root.add_theme_constant_override(&"separation", 5 if compact else 8)
	_well.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(CARD_BORDER, 0.72), 1, 6.0 if compact else 8.0, 2))
	_rows.add_theme_constant_override(&"separation", 5 if compact else 8)
	_cancel.custom_minimum_size = Vector2(108, 32 if compact else 36)
	_confirm.custom_minimum_size = Vector2(150, 32 if compact else 36)
	_refresh_card_styles()
	var cap: float = LIST_MAX_HEIGHT_720 if compact else LIST_MAX_HEIGHT_1080
	var reserve: float = CHROME_RESERVE_COMPACT_H if compact else CHROME_RESERVE_H
	var max_h: float = clampf(vh - reserve, LIST_MIN_HEIGHT, cap)
	var content_h: float = _rows.get_combined_minimum_size().y
	if content_h <= 0.0:
		content_h = maxf(LIST_MIN_HEIGHT, float(maxi(1, _option_count)) * 88.0)
	var target_h: float = clampf(content_h + 6.0, LIST_MIN_HEIGHT, max_h)
	_scroll.custom_minimum_size = Vector2(LIST_WIDTH, target_h)


func _refit_current() -> void:
	if visible:
		fit_height(_layout_h)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var kev := event as InputEventKey
		if kev.keycode == KEY_ESCAPE or kev.physical_keycode == KEY_ESCAPE:
			cancel()
			get_viewport().set_input_as_handled()


func _finish(ok: bool) -> void:
	if not visible:
		return
	visible = false
	if ok and _selected != "":
		confirmed.emit(_selected)
	else:
		cancelled.emit()


func _apply_scrim() -> void:
	var p: Node = get_parent()
	while p != null:
		for dim_name in ["CentreDim", "FocusDim", "ModalDim"]:
			var dim: Node = p.get_node_or_null(dim_name)
			if dim is ColorRect:
				(dim as ColorRect).color = SCRIM_COLOR
				return
		p = p.get_parent()


func _build_option_card(o: Dictionary, id: String, enabled: bool, is_current: bool) -> Dictionary:
	var safe_id: String = _safe_node_name(id)
	var label_text: String = str(o.get("label", id))
	var note_text: String = str(o.get("note", ""))
	var reason_text: String = str(o.get("reason", ""))

	var card := PanelContainer.new()
	card.name = "OptionCard_" + safe_id
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.set_meta(&"option_id", id)

	var col := VBoxContainer.new()
	col.name = "CardContent"
	col.add_theme_constant_override(&"separation", 4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(col)

	var top := HBoxContainer.new()
	top.name = "CardHeader"
	top.add_theme_constant_override(&"separation", 8)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(top)

	var title_lbl := Label.new()
	title_lbl.name = "OptionTitle"
	title_lbl.text = label_text
	title_lbl.theme_type_variation = &"HeadingLabel"
	title_lbl.add_theme_font_size_override(&"font_size", 18)
	title_lbl.add_theme_color_override(&"font_color", TONE_INK if enabled else RosewoodTheme.DISABLED_PAPER_INK)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_lbl.custom_minimum_size = Vector2(180.0, 0)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(title_lbl)

	var badge: PanelContainer = _make_current_badge(_loc())
	badge.visible = is_current
	top.add_child(badge)

	var btn := Button.new()
	btn.name = "OptionSelect_" + safe_id
	btn.toggle_mode = true
	btn.button_group = _group
	btn.custom_minimum_size = Vector2(96, 30)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.text = _t("ui.focus.select") if enabled else _t("ui.centre.unavailable")
	if not enabled:
		btn.disabled = true
		btn.accessibility_name = "%s: %s" % [label_text, reason_text] if reason_text != "" else label_text
		if reason_text != "":
			TooltipLayer.set_tip(btn, {"title": label_text, "summary": reason_text})
			TooltipLayer.set_tip(card, {"title": label_text, "summary": reason_text})
	else:
		btn.accessibility_name = label_text + ((", " + _t("ui.focus.current")) if is_current else "") + ((", " + note_text) if note_text != "" else "")
		btn.toggled.connect(func(on: bool):
			if on:
				_select_option(id))
		card.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton:
				var mb := event as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					if not btn.button_pressed:
						btn.button_pressed = true
					else:
						_select_option(id)
					btn.grab_focus())
		card.mouse_entered.connect(func():
			if _cards.has(id):
				_cards[id].hovered = true
				_apply_card_style(id))
		card.mouse_exited.connect(func():
			if _cards.has(id):
				_cards[id].hovered = false
				_apply_card_style(id))
	top.add_child(btn)

	if note_text != "":
		var note_lbl := Label.new()
		note_lbl.name = "OptionNote"
		note_lbl.text = note_text
		note_lbl.add_theme_font_size_override(&"font_size", 14)
		note_lbl.add_theme_color_override(&"font_color", Color(TONE_INK, 0.82) if enabled else RosewoodTheme.DISABLED_PAPER_INK)
		note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_lbl.custom_minimum_size = Vector2(CARD_TEXT_WIDTH, 0)
		note_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		note_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(note_lbl)

	var deltas: Array = _option_deltas(o, enabled, _loc())
	if not deltas.is_empty():
		var flow := HFlowContainer.new()
		flow.name = "OptionDeltas"
		flow.add_theme_constant_override(&"h_separation", 6)
		flow.add_theme_constant_override(&"v_separation", 4)
		flow.custom_minimum_size = Vector2(CARD_TEXT_WIDTH, 0)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in deltas.size():
			var d: Dictionary = deltas[i]
			flow.add_child(_make_delta_chip(i, str(d.get("text", "")), str(d.get("tone", "ink")), enabled))
		col.add_child(flow)

	if not enabled and reason_text != "":
		var reason_lbl := Label.new()
		reason_lbl.name = "OptionReason"
		reason_lbl.text = reason_text
		reason_lbl.add_theme_font_size_override(&"font_size", 13)
		reason_lbl.add_theme_color_override(&"font_color", TONE_CINNABAR)
		reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		reason_lbl.custom_minimum_size = Vector2(CARD_TEXT_WIDTH, 0)
		reason_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reason_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(reason_lbl)

	if o.get("travel_talismans") is Dictionary and not (o.get("travel_talismans") as Dictionary).is_empty():
		_build_travel_talismans_block(o.get("travel_talismans") as Dictionary, col, enabled)

	if o.get("retreat_preview") is Dictionary and not (o.get("retreat_preview") as Dictionary).is_empty():
		_build_retreat_preview_block(o.get("retreat_preview") as Dictionary, col)

	return {"card": card, "content": col, "button": btn}


## Renders the `retreat_until_ripe` confirm preview block (time-and-turn.md Rule 8, AC-TT-28, AC-GL-27):
## target recipe, seasons, lifespan spent, age at end / lifespan warning, and boundary stop conditions.
func _build_retreat_preview_block(rp: Dictionary, parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "RetreatRipePreviewBox"
	var ok: bool = bool(rp.get("ok", false))
	panel.add_theme_stylebox_override(&"panel", Illustrated.box(
		AMBER_WARN_BG if not ok else Color("#EDE3C7"),
		TONE_CINNABAR if not ok else Illustrated.BRASS_DIM,
		1,
		6.0,
		2
	))
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 3)
	panel.add_child(col)
	var hdr := Label.new()
	hdr.name = "RetreatPreviewHeader"
	hdr.text = _t("ui.focus.retreat_until_ripe_preview")
	hdr.theme_type_variation = &"RowLabel"
	hdr.add_theme_font_size_override(&"font_size", 11)
	hdr.add_theme_color_override(&"font_color", TONE_GILT)
	col.add_child(hdr)
	var seasons_n: int = int(rp.get("seasons_spent", rp.get("seasons", 0)))
	var life_y: float = float(rp.get("lifespan_years", float(seasons_n) * 0.25))
	var end_age: float = float(rp.get("end_age", 0.0))
	var rec_name: String = str(rp.get("recipe_name", rp.get("recipe_id", _t("ui.focus.breakthrough_pill"))))
	var summary := Label.new()
	summary.name = "RetreatPreviewSummary"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_theme_font_size_override(&"font_size", 12)
	summary.add_theme_color_override(&"font_color", TONE_INK if ok else TONE_CINNABAR)
	if ok:
		var age_txt: String = (_t("ui.focus.age_at_end_y", {"p0": ("%.1f" % (end_age))})) if end_age > 0.0 else ""
		summary.text = _t("ui.focus.season_s_y_lifespan_stops_on_blocking_event", {"p0": rec_name, "p1": seasons_n, "p2": ("%.2f" % (life_y)), "p3": age_txt})
	else:
		var lines: Array = Array(rp.get("lines", []))
		summary.text = str(lines[0]) if not lines.is_empty() else str(rp.get("reason", _t("ui.centre.unavailable")))
	col.add_child(summary)
	TooltipLayer.set_tip(panel, {
		"id": "focus_retreat_preview",
		"title": _t("ui.map.retreat_until_ripe"),
		"fact": _t("ui.focus.season_s_y", {"p0": seasons_n, "p1": ("%.2f" % (life_y))}),
		"summary": summary.text,
	})
	parent.add_child(panel)


## Renders opt-in (`OFF` default) `suc_dia` / `an_than` Travel utility talisman toggles, live route time/hazard
## preview (`suc_dia` applied first, then `an_than`), Teleport Array refusal, and amber `⚠` cap-truncation warnings.
func _build_travel_talismans_block(tt: Dictionary, parent: Control, card_enabled: bool) -> void:
	var box := VBoxContainer.new()
	box.name = "TravelTalismansBox"
	box.add_theme_constant_override(&"separation", 4)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)

	var is_tp: bool = bool(tt.get("is_teleport_array", false))
	var locked_ev: bool = bool(tt.get("locked", false))
	var held_sd: int = int(tt.get("held_suc_dia", 0))
	var held_at: int = int(tt.get("held_an_than", 0))
	var base_seasons: float = float(tt.get("base_seasons", 1.0))
	var base_stretches: int = maxi(1, int(tt.get("base_stretches", roundi(base_seasons * 2.0))))
	var base_hazard: float = float(tt.get("base_hazard_pct", 25.0))
	var sd_cut: float = float(tt.get("suc_dia_reduction_seasons", 0.5))
	var at_cut: float = float(tt.get("an_than_hazard_reduction_pct", 12.0))
	var sd_cap_seasons: float = float(tt.get("suc_dia_cap_seasons", 2.0))
	var at_cap_stretches: int = int(tt.get("an_than_cap_stretches", 3))
	# Both travel talismans default strictly OFF unless explicitly pre-toggled.
	var state := {
		"suc_dia": bool(tt.get("suc_dia_on", false)) and (not is_tp) and held_sd > 0,
		"an_than": bool(tt.get("an_than_on", false)) and held_at > 0,
	}

	var hdr := Label.new()
	hdr.text = _t("ui.focus.travel_utility_talismans_opt_in_default_off")
	hdr.theme_type_variation = &"RowLabel"
	hdr.add_theme_font_size_override(&"font_size", 11)
	box.add_child(hdr)

	var toggle_row := HFlowContainer.new()
	toggle_row.name = "TravelTalismanToggles"
	toggle_row.add_theme_constant_override(&"h_separation", 8)
	toggle_row.add_theme_constant_override(&"v_separation", 4)
	box.add_child(toggle_row)

	var preview_lbl := Label.new()
	preview_lbl.name = "TravelTalismanPreview"
	preview_lbl.add_theme_font_size_override(&"font_size", 12)
	preview_lbl.add_theme_color_override(&"font_color", TONE_INK)
	preview_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var warn_sd := PanelContainer.new()
	warn_sd.name = "TravelCapWarn_suc_dia"
	warn_sd.add_theme_stylebox_override(&"panel", Illustrated.box(AMBER_WARN_BG, AMBER_WARN_BORDER, 1, 5.0, 2))
	var warn_sd_lbl := Label.new()
	warn_sd_lbl.text = _t("ui.focus.cap_truncation_route_seasons_exceeds_the_sea", {"p0": ("%.1f" % (base_seasons)), "p1": ("%.1f" % (sd_cap_seasons))})
	warn_sd_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn_sd_lbl.add_theme_font_size_override(&"font_size", 11)
	warn_sd_lbl.add_theme_color_override(&"font_color", AMBER_WARN_INK)
	warn_sd.add_child(warn_sd_lbl)

	var warn_at := PanelContainer.new()
	warn_at.name = "TravelCapWarn_an_than"
	warn_at.add_theme_stylebox_override(&"panel", Illustrated.box(AMBER_WARN_BG, AMBER_WARN_BORDER, 1, 5.0, 2))
	var warn_at_lbl := Label.new()
	warn_at_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn_at_lbl.add_theme_font_size_override(&"font_size", 11)
	warn_at_lbl.add_theme_color_override(&"font_color", AMBER_WARN_INK)
	warn_at.add_child(warn_at_lbl)

	var refresh_preview := func() -> void:
		# Combined application order: `suc_dia` shortens route first, then `an_than` calms remaining stretches.
		var eff_seasons: float = base_seasons
		var eff_stretches: int = base_stretches
		if bool(state.suc_dia):
			var capped_base: float = minf(base_seasons, sd_cap_seasons)
			eff_seasons = maxf(0.25, base_seasons - minf(sd_cut, capped_base * 0.5))
			eff_stretches = maxi(1, int(roundf(float(base_stretches) * (eff_seasons / maxf(0.25, base_seasons)))))
		var eff_hazard: float = base_hazard
		if bool(state.an_than):
			var cov: float = minf(1.0, float(at_cap_stretches) / float(maxi(1, eff_stretches)))
			eff_hazard = maxf(0.0, base_hazard - at_cut * cov)
		var order_note: String = (" · " + _t("ui.focus.applied_in_order_suc_ia_phu_first_then_an_th")) if (bool(state.suc_dia) and bool(state.an_than)) else ""
		preview_lbl.text = _t("ui.focus.route_preview_seasons_stretches_hazard", {"p0": ("%.2f" % (eff_seasons)), "p1": eff_stretches, "p2": ("%.0f" % (eff_hazard)), "p3": order_note})
		warn_sd.visible = bool(state.suc_dia) and base_seasons > sd_cap_seasons + 1e-6
		warn_at.visible = bool(state.an_than) and eff_stretches > at_cap_stretches
		warn_at_lbl.text = _t("ui.focus.cap_truncation_stretches_exceed_the_stretch", {"p0": eff_stretches, "p1": at_cap_stretches, "p2": at_cap_stretches})

	var sd_btn := CheckButton.new()
	sd_btn.name = "TravelToggle_suc_dia"
	sd_btn.text = _t("ui.focus.suc_ia_phu", {"p0": held_sd})
	sd_btn.button_pressed = bool(state.suc_dia)
	sd_btn.disabled = (not card_enabled) or locked_ev or is_tp or held_sd <= 0
	sd_btn.add_theme_font_size_override(&"font_size", 12)
	sd_btn.add_theme_color_override(&"font_color", Illustrated.BONE)
	sd_btn.add_theme_color_override(&"font_pressed_color", Color("#F4E5C0"))
	sd_btn.add_theme_color_override(&"font_hover_color", Color("#F4E5C0"))
	sd_btn.add_theme_color_override(&"font_hover_pressed_color", Color("#F4E5C0"))
	sd_btn.add_theme_color_override(&"font_disabled_color", Color(Illustrated.BONE, 0.50))
	var sd_reason: String = _t("ui.char.locked_while_an_event_waits_look_only_lock") if locked_ev else (_t("ui.focus.disabled_on_teleport_arrays_instant_transit") if is_tp else (_t("ui.focus.none_held") if held_sd <= 0 else _t("ui.focus.shortens_overland_travel_time_applied_before", {"p0": ("%.1f" % (sd_cap_seasons))})))
	TooltipLayer.set_tip(sd_btn, {"title": _t("ui.focus.suc_ia_phu_earth_shrinking"), "fact": _t("ui.map.opt_in_default_off_owned", {"p0": held_sd}), "summary": sd_reason})
	sd_btn.accessibility_name = "%s: %s" % [sd_btn.text, sd_reason]
	sd_btn.toggled.connect(func(on: bool):
		state.suc_dia = on
		refresh_preview.call()
		utility_talisman_toggled.emit("suc_dia", on))
	toggle_row.add_child(sd_btn)

	var at_btn := CheckButton.new()
	at_btn.name = "TravelToggle_an_than"
	at_btn.text = _t("ui.focus.an_than_phu", {"p0": held_at})
	at_btn.button_pressed = bool(state.an_than)
	at_btn.disabled = (not card_enabled) or locked_ev or held_at <= 0
	at_btn.add_theme_font_size_override(&"font_size", 12)
	at_btn.add_theme_color_override(&"font_color", Illustrated.BONE)
	at_btn.add_theme_color_override(&"font_pressed_color", Color("#F4E5C0"))
	at_btn.add_theme_color_override(&"font_hover_color", Color("#F4E5C0"))
	at_btn.add_theme_color_override(&"font_hover_pressed_color", Color("#F4E5C0"))
	at_btn.add_theme_color_override(&"font_disabled_color", Color(Illustrated.BONE, 0.50))
	var at_reason: String = _t("ui.char.locked_while_an_event_waits_look_only_lock") if locked_ev else (_t("ui.focus.none_held") if held_at <= 0 else _t("ui.focus.reduces_road_hazard_across_up_to_stretches_a", {"p0": at_cap_stretches}))
	TooltipLayer.set_tip(at_btn, {"title": _t("ui.focus.an_than_phu_calming_road"), "fact": _t("ui.map.opt_in_default_off_owned", {"p0": held_at}), "summary": at_reason})
	at_btn.accessibility_name = "%s: %s" % [at_btn.text, at_reason]
	at_btn.toggled.connect(func(on: bool):
		state.an_than = on
		refresh_preview.call()
		utility_talisman_toggled.emit("an_than", on))
	toggle_row.add_child(at_btn)

	box.add_child(preview_lbl)
	box.add_child(warn_sd)
	box.add_child(warn_at)
	refresh_preview.call()


func _select_option(id: String) -> void:
	if not _cards.has(id) or not bool(_cards[id].enabled):
		return
	_selected = id
	_confirm.disabled = false
	_refresh_card_styles()


func _refresh_card_styles() -> void:
	for id in _cards:
		_apply_card_style(str(id))


func _apply_card_style(id: String) -> void:
	if not _cards.has(id):
		return
	var entry: Dictionary = _cards[id]
	var card: PanelContainer = entry.card
	var content: VBoxContainer = entry.content
	var btn: Button = entry.button
	var enabled: bool = bool(entry.enabled)
	var is_selected: bool = enabled and id == _selected
	var is_hovered: bool = enabled and bool(entry.hovered)
	var pad_x: float = 8.0 if _compact else 9.0
	var pad_y: float = 5.0 if _compact else 9.0
	var sel_pad_x: float = 7.0 if _compact else 8.0
	var sel_pad_y: float = 4.0 if _compact else 8.0

	if content != null and is_instance_valid(content):
		content.add_theme_constant_override(&"separation", 2 if _compact else 4)

	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(3)
	if not enabled:
		sb.bg_color = CARD_DISABLED_BG
		sb.border_color = Color(CARD_BORDER, 0.55)
		sb.set_border_width_all(1)
		sb.content_margin_left = pad_x
		sb.content_margin_right = pad_x
		sb.content_margin_top = pad_y
		sb.content_margin_bottom = pad_y
	elif is_selected:
		sb.bg_color = CARD_SELECTED_BG
		sb.border_color = ACTIVE_BORDER   # #C9A25A 2px antique-brass border
		sb.set_border_width_all(2)
		sb.content_margin_left = sel_pad_x
		sb.content_margin_right = sel_pad_x
		sb.content_margin_top = sel_pad_y
		sb.content_margin_bottom = sel_pad_y
	else:
		sb.bg_color = CARD_HOVER_BG if is_hovered else CARD_BG
		sb.border_color = CARD_BORDER     # #7A5C38 1px sepia hairline
		sb.set_border_width_all(1)
		sb.content_margin_left = pad_x
		sb.content_margin_right = pad_x
		sb.content_margin_top = pad_y
		sb.content_margin_bottom = pad_y
	card.add_theme_stylebox_override(&"panel", sb)

	if enabled:
		btn.text = _t("ui.focus.selected") if is_selected else _t("ui.focus.select")


func _focus_now(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
		c.grab_focus()


func _on_viewport_resized() -> void:
	if visible:
		fit_height()


static func _make_current_badge(loc_override: Loc = null) -> PanelContainer:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var pill := PanelContainer.new()
	pill.name = "CurrentBadge"
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = CURRENT_BADGE_BG
	sb.border_color = ACTIVE_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	pill.add_theme_stylebox_override(&"panel", sb)
	var lbl := Label.new()
	lbl.name = "CurrentBadgeLabel"
	lbl.text = l.t("ui.focus.current") if l != null else "Current"
	lbl.theme_type_variation = &"RowLabel"
	lbl.add_theme_font_size_override(&"font_size", 12)
	lbl.add_theme_color_override(&"font_color", CURRENT_BADGE_TEXT)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lbl)
	return pill


static func _make_delta_chip(index: int, text: String, tone: String, enabled: bool) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "DeltaChip_%d" % index
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var fg: Color = TONE_INK
	var bg: Color = Illustrated.PAPER_TILE
	var edge: Color = Color(CARD_BORDER, 0.65)
	match tone:
		"jade":
			fg = TONE_JADE
			bg = Color("#D3DFCE")
			edge = Color("#4E7D5E", 0.72)
		"cinnabar":
			fg = TONE_CINNABAR
			bg = Color("#E6C5BC")
			edge = Color(TONE_CINNABAR, 0.55)
		"gilt":
			fg = TONE_GILT
			bg = Color("#E4CE9C")
			edge = Color(Illustrated.BRASS_DIM, 0.72)
		_:
			fg = TONE_INK
			bg = Illustrated.PAPER_TILE
			edge = Color(CARD_BORDER, 0.65)
	if not enabled:
		fg = RosewoodTheme.DISABLED_PAPER_INK
		bg = Color("#CFC09C")
		edge = Color(CARD_BORDER, 0.45)

	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	pill.add_theme_stylebox_override(&"panel", sb)

	var lbl := Label.new()
	lbl.name = "DeltaLabel"
	lbl.text = text
	lbl.theme_type_variation = &"RowLabel"
	lbl.add_theme_font_size_override(&"font_size", 12)
	lbl.add_theme_color_override(&"font_color", fg)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lbl)
	return pill


static func _option_deltas(o: Dictionary, enabled: bool, loc_override: Loc = null) -> Array:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var out: Array = []
	if o.has("deltas") and o.deltas is Array:
		for raw in Array(o.deltas):
			if raw is Dictionary:
				var d: Dictionary = raw
				var txt: String = str(d.get("text", "")).strip_edges()
				if txt == "":
					var lbl: String = str(d.get("label", "")).strip_edges()
					var val: String = str(d.get("value", "")).strip_edges()
					txt = ("%s %s" % [lbl, val]).strip_edges()
				if txt != "":
					out.append({"text": txt, "tone": str(d.get("tone", _infer_tone(txt)))})
			else:
				var s: String = str(raw).strip_edges()
				if s != "":
					out.append({"text": s, "tone": _infer_tone(s)})
		if not out.is_empty():
			return out

	for spec in [["gain", "jade"], ["yield", "jade"], ["seasons", "gilt"], ["lifespan", "gilt"], ["risk", "cinnabar"]]:
		var k: String = spec[0]
		var val: String = str(o.get(k, "")).strip_edges()
		if val != "":
			var tone: String = _infer_tone(val, spec[1])
			out.append({"text": val, "tone": tone})
	var rb_key: String = str(o.get("risk_band", "")).strip_edges()
	if rb_key != "":
		var rb: Dictionary = HudReadouts.format_risk_band(rb_key, l)
		out.append({"text": str(rb.label), "tone": str(rb.tone)})
	if not out.is_empty():
		return out

	if not enabled:
		return out

	var tr_key := func(key: String) -> String: return l.t(key) if l != null else key
	var id: String = str(o.get("id", ""))
	if id == TurnController.FOCUS_CULTIVATE:
		return [
			{"text": tr_key.call("ui.focus.cultivation_gain"), "tone": "jade"},
			{"text": tr_key.call("ui.focus.n_1_season"), "tone": "gilt"},
			{"text": tr_key.call("ui.focus.low_risk"), "tone": "ink"},
		]
	if id == TurnController.FOCUS_EXPLORE:
		return [
			{"text": tr_key.call("ui.focus.discovery_herbs"), "tone": "jade"},
			{"text": tr_key.call("ui.focus.n_1_season"), "tone": "gilt"},
			{"text": tr_key.call("ui.focus.encounter_risk"), "tone": "cinnabar"},
		]
	if id == TurnController.FOCUS_MISSION:
		return [
			{"text": tr_key.call("ui.focus.stones_contribution"), "tone": "jade"},
			{"text": tr_key.call("ui.focus.n_1_season"), "tone": "gilt"},
			{"text": tr_key.call("ui.focus.task_risk"), "tone": "cinnabar"},
		]
	if id.begins_with(TurnController.FOCUS_TRAVEL):
		return [
			{"text": tr_key.call("ui.focus.journey"), "tone": "gilt"},
			{"text": tr_key.call("ui.focus.road_risk"), "tone": "cinnabar"},
		]
	return out


static func _infer_tone(text: String, fallback: String = "ink") -> String:
	var low: String = text.to_lower()
	if text.begins_with("+") or low.contains("gain") or low.contains("safe") or low.contains("low risk"):
		return "jade"
	if text.begins_with("-") or text.begins_with("−") or low.contains("risk") or low.contains("danger") or low.contains("cost"):
		return "cinnabar"
	if low.contains("season") or low.contains("year") or low.contains("journey"):
		return "gilt"
	return fallback


static func _style_scrollbar(sb: VScrollBar) -> void:
	if sb == null:
		return
	var track := StyleBoxFlat.new()
	track.bg_color = SCROLL_TRACK_BG
	track.border_color = SCROLL_TRACK_BORDER
	track.set_border_width_all(1)
	track.set_corner_radius_all(4)
	track.content_margin_left = 4.0
	track.content_margin_right = 4.0
	track.content_margin_top = 2.0
	track.content_margin_bottom = 2.0

	var grab := StyleBoxFlat.new()
	grab.bg_color = SCROLL_THUMB_BG
	grab.border_color = ACTIVE_BORDER
	grab.set_border_width_all(1)
	grab.set_corner_radius_all(3)
	grab.set_content_margin_all(4.0)

	var grab_hi := grab.duplicate() as StyleBoxFlat
	grab_hi.bg_color = SCROLL_THUMB_HI
	grab_hi.border_color = SCROLL_THUMB_HI_BORDER

	var grab_down := grab.duplicate() as StyleBoxFlat
	grab_down.bg_color = SCROLL_THUMB_DOWN
	grab_down.border_color = ACTIVE_BORDER

	sb.add_theme_stylebox_override(&"scroll", track)
	sb.add_theme_stylebox_override(&"scroll_focus", track)
	sb.add_theme_stylebox_override(&"grabber", grab)
	sb.add_theme_stylebox_override(&"grabber_highlight", grab_hi)
	sb.add_theme_stylebox_override(&"grabber_pressed", grab_down)


static func _safe_node_name(raw: String) -> String:
	var out: String = ""
	for ch in raw:
		var c: int = ch.unicode_at(0)
		if (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or ch == "_":
			out += ch
		else:
			out += "_"
	return out if out != "" else "item"
