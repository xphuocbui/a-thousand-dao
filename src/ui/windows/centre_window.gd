class_name CentreWindow
extends PanelContainer
## Z7, the centre window (design/ux/hud.md, Layout Zones): the season summary and the event card. One window at a
## time; it takes focus when it opens. Display only: an event option is a request the screen sends to the session.

## The player closed the summary.
signal closed
## The player picked event option [param index] (0-based).
signal option_chosen(index: int)

const MODAL_WIDTH := 540.0
const BODY_WIDTH := 492.0
const BODY_MIN_HEIGHT := 80.0
const BODY_MAX_HEIGHT_1080 := 420.0
const BODY_MAX_HEIGHT_720 := 320.0
const COMPACT_LAYOUT_H := 780.0
const CHROME_RESERVE_H := 250.0
const CHOICE_ROW_H := 42.0

## True while the window shows an event card (blocking), false for a summary (non-blocking).
var showing_event: bool = false
var _title := Label.new()
var _body_scroll := ScrollContainer.new()
var _body := RichTextLabel.new()
var _buttons := VBoxContainer.new()
var _choice_count: int = 1


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(MODAL_WIDTH, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 8)
	add_child(box)
	_title.name = "HeaderTitle"
	_title.theme_type_variation = &"HeadingLabel"
	_title.add_theme_color_override(&"font_color", Illustrated.INK)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_title)
	var header_rule := ColorRect.new()
	header_rule.name = "HeaderDivider"
	header_rule.color = Illustrated.BRASS_DIM   # #8A6D3B crisp 1px antique-brass hairline
	header_rule.custom_minimum_size = Vector2(0, 1)
	header_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(header_rule)
	var well := PanelContainer.new()
	well.name = "BodyWell"
	well.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 10.0, 2))
	well.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(well)
	_body_scroll.name = "BodyScroll"
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_body_scroll.custom_minimum_size = Vector2(BODY_WIDTH, BODY_MIN_HEIGHT)
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	well.add_child(_body_scroll)
	_body.name = "BodyText"
	_body.fit_content = true
	_body.scroll_active = false
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_color_override(&"default_color", Illustrated.INK)
	_body_scroll.add_child(_body)
	var footer_rule := ColorRect.new()
	footer_rule.name = "FooterDivider"
	footer_rule.color = Color(Illustrated.BRASS_DIM, 0.6)
	footer_rule.custom_minimum_size = Vector2(0, 1)
	footer_rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(footer_rule)
	_buttons.name = "ButtonsBox"
	_buttons.add_theme_constant_override(&"separation", 6)
	box.add_child(_buttons)


func _ready() -> void:
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)


## Shows the season summary [param lines] under [param title], with a primary CommitButton Continue control.
func show_summary(title: String, lines: Array) -> void:
	showing_event = false
	_choice_count = 1
	_title.text = title
	_body.text = "\n".join(lines.map(func(l): return format_summary_line(str(l))))
	_body_scroll.scroll_vertical = 0
	_clear_buttons()
	var b := Button.new()
	b.name = "ContinueButton"
	b.text = tr("Continue")
	b.theme_type_variation = &"CommitButton"
	b.custom_minimum_size = Vector2(160, 36)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.pressed.connect(func(): _close())
	_buttons.add_child(b)
	_open(b)


## Formats a summary line for the graphical UI, replacing CLI-only start-element hints (e.g. `'tree start <...>'`)
## with player-facing Rosewood guidance pointing to Đạo Đồ (D).
static func format_summary_line(raw: String) -> String:
	if not raw.to_lower().contains("tree start"):
		return raw
	var guidance: String = TranslationServer.translate(
		"Before opening your first Dao mark, you may switch starting element inside Đạo Đồ (D)."
	)
	var re := RegEx.new()
	re.compile("Before opening a Dao mark you may move it:\\s*'tree start\\s*<[^>]*>'\\.?")
	var formatted: String = re.sub(raw, guidance, true)
	if formatted.to_lower().contains("tree start"):
		var fallback := RegEx.new()
		fallback.compile("(?i)'?tree start(?:\\s*<[^>]*>)?'?")
		formatted = fallback.sub(formatted, TranslationServer.translate("Đạo Đồ (D)"), true)
	return formatted


## Shows the session's pending event as a card: [param ev] is GameSession.pending_event; [param odds] gives per
## option {ok, chance, text, reason} (Advisor.choice_odds).
func show_event(ev: Dictionary, odds: Array) -> void:
	showing_event = true
	_title.text = str(ev.get("title", ""))
	_body.text = str(ev.get("text", ""))
	_body_scroll.scroll_vertical = 0
	_clear_buttons()
	var first: Button = null
	var choices: Array = ev.get("choices", [])
	_choice_count = maxi(1, choices.size())
	for i in choices.size():
		var o: Dictionary = odds[i] if i < odds.size() else {}
		var row := HBoxContainer.new()
		row.name = "ChoiceRow_%d" % i
		row.add_theme_constant_override(&"separation", 8)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := Button.new()
		b.name = "ChoiceButton_%d" % i
		var raw_label: String = str(choices[i].get("label", ""))
		b.text = "%d) %s" % [i + 1, raw_label]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		var ok: bool = bool(o.get("ok", true))
		var chance: float = float(o.get("chance", -1.0))
		var has_chance: bool = chance >= 0.0
		var pct: int = int(round(chance * 100.0)) if has_chance else -1
		var note: String = str(o.get("text", ""))
		var reason: String = str(o.get("reason", ""))
		if not ok:
			b.disabled = true
			b.accessibility_name = "%s: %s" % [b.text, reason] if reason != "" else b.text
			TooltipLayer.set_tip(b, {"title": raw_label, "summary": reason} if reason != "" else "")
		else:
			b.accessibility_name = ("%s — %d%%" % [b.text, pct]) if has_chance else b.text
			if note != "" or has_chance:
				TooltipLayer.set_tip(b, {"title": raw_label, "fact": ("%d%%" % pct) if has_chance else "", "summary": note})
			b.pressed.connect(func(): option_chosen.emit(i))
			if first == null:
				first = b
		row.add_child(b)
		if not ok or has_chance:
			var badge: PanelContainer = _make_odds_badge(i, ok, pct, raw_label, note, reason)
			row.add_child(badge)
		_buttons.add_child(row)
	_open(first)


## Clamps the scrollable body height so the modal stays comfortably inside [param layout_h] (e.g. 720p or 1080p),
## keeping the antique-brass vertical scrollbar active whenever the text exceeds the clamped viewport.
func fit_height(layout_h: float = 0.0) -> void:
	var vh: float = layout_h
	if vh <= 0.0:
		vh = get_viewport_rect().size.y if is_inside_tree() else 1080.0
	if vh <= 0.0:
		vh = 1080.0
	var buttons_h: float = float(_choice_count) * CHOICE_ROW_H
	var cap: float = BODY_MAX_HEIGHT_720 if vh <= COMPACT_LAYOUT_H else BODY_MAX_HEIGHT_1080
	var max_h: float = clampf(vh - CHROME_RESERVE_H - buttons_h, 110.0, cap)
	var content_h: float = float(_body.get_content_height())
	if content_h <= 0.0:
		content_h = _estimate_body_height(_body.text)
	var target_h: float = clampf(content_h + 12.0, BODY_MIN_HEIGHT, max_h)
	_body_scroll.custom_minimum_size = Vector2(BODY_WIDTH, target_h)


## Hides the window.
func hide_window() -> void:
	visible = false


func _close() -> void:
	visible = false
	closed.emit()


func _open(focus_target: Control) -> void:
	visible = true
	fit_height()
	fit_height.call_deferred()
	_trap_focus()
	if focus_target != null:
		_focus_now.bind(focus_target).call_deferred()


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


func _focus_now(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
		c.grab_focus()


func _on_viewport_resized() -> void:
	if visible:
		fit_height()


func _clear_buttons() -> void:
	for c in _buttons.get_children():
		_buttons.remove_child(c)
		c.queue_free()


static func _estimate_body_height(txt: String) -> float:
	if txt == "":
		return BODY_MIN_HEIGHT
	var total_lines: int = 0
	for raw in txt.split("\n"):
		total_lines += maxi(1, int(ceil(float(maxi(1, raw.length())) / 56.0)))
	return float(total_lines) * 23.0 + 12.0


static func _make_odds_badge(index: int, ok: bool, pct: int, choice_label: String, note: String, reason: String) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "OddsBadge_%d" % index
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	var lbl := Label.new()
	lbl.name = "OddsLabel"
	lbl.theme_type_variation = &"RowLabel"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override(&"font_size", 13)
	if not ok:
		sb.bg_color = RosewoodTheme.DISABLED_PAPER_BG
		sb.border_color = Illustrated.SEPIA
		lbl.text = TranslationServer.translate("Unavailable")
		lbl.add_theme_color_override(&"font_color", RosewoodTheme.DISABLED_PAPER_INK)
		if reason != "":
			TooltipLayer.set_tip(pill, {"title": choice_label, "summary": reason})
	else:
		sb.bg_color = Color("#2A1A12")
		lbl.text = "%d%%" % pct
		lbl.custom_minimum_size = Vector2(44, 0)
		if pct >= 70:
			sb.border_color = Color("#6CA876")
			lbl.add_theme_color_override(&"font_color", Color("#CFECC8"))
		elif pct >= 40:
			sb.border_color = Illustrated.BRASS
			lbl.add_theme_color_override(&"font_color", Color("#F0D99E"))
		else:
			sb.border_color = Color("#B83B35")
			lbl.add_theme_color_override(&"font_color", Color("#F5C4BC"))
		TooltipLayer.set_tip(pill, {"title": choice_label, "fact": "%d%%" % pct, "summary": note})
	pill.add_theme_stylebox_override(&"panel", sb)
	pill.add_child(lbl)
	return pill
