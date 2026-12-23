class_name GameWindow
extends VBoxContainer
## One window kind shown inside the [WindowHost] (design/ux/interaction-patterns.md: Side panel with history, Sticky
## header and pinned action bar, Section jumps, Reply strip). A window is built from a view Dictionary that the host
## reads for it (a GameQuery copy, ADR-0006): it never reads the session, and it changes nothing itself. Actions are
## requested with [signal action_requested]; other windows with [signal open_requested].
##
## Layout: a sticky header ([member header]), a scrolling body ([member body]) whose section headings are jump targets,
## a reply strip and a pinned action bar ([member bar]). Subclasses fill them in [method _build].

## Open another window (a link or an action-bar button). [param section] scrolls it to a section.
const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

signal open_requested(kind: String, subject: String, section: String)
## Run a session command ([param action] is its name; the map screen runs it through session.run as a job).
signal action_requested(action: String, args: Array)

## The sticky header (never scrolls).
var header := VBoxContainer.new()
## The scrolling body.
var scroll := ScrollContainer.new()
## The body's column of sections.
var body := VBoxContainer.new()
## The pinned action bar (at most 4 buttons).
var bar := HBoxContainer.new()
## The pinned side pane beside the body (weak-point review 2026-11-24: the inventory's Selected panel and the wiki's
## Contents scrolled away with the body): empty and hidden unless a window builds into it ([method use_side]); it
## scrolls on its own.
var side := VBoxContainer.new()
var _side_scroll := ScrollContainer.new()
var _split_row := HBoxContainer.new()
## The view this window was last built from.
var view: Dictionary = {}
## True while the window is look-only (an event waits): actions are disabled with a lock mark.
var locked: bool = false
## True in the compact layout (below ui_windows.json compact_width, e.g. 1280×720): windows drop or fold secondary
## columns and lines (the character sheet's standing line, the rankings' Sect column).
var compact: bool = false
## The illustrated windows' look (ui_windows.json illustrated: element colours, icons), set by the map screen.
var style: Dictionary = {}
## Dependency-injected localization runtime (set by WindowHost / FullScreenHost / MapScreen; falls back to default_loc).
var loc: Loc = null

var _reply := VBoxContainer.new()
var _reply_text := Label.new()
var _dismiss_btn: Button = null
var _bar_sep := HSeparator.new()
var _more := TextureRect.new()  # the scroll cue over the body's bottom edge
var _a11y_host := Control.new()  # 0x0 off-layout host for AccessKit live regions inside wrap
var _headings: Dictionary = {}  # section key -> its heading Label (focusable)
var _heading_order: Array = []


## Returns the injected [Loc] service or the active bound [Loc] (null when uninjected).
func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


## Resolves a Tier-1 UI catalog key via the injected [Loc] service.
func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


## Resolves a pluralized Tier-1 UI catalog key via the injected [Loc] service.
func _tn(key: String, plural_key: String, n: Variant, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.tn(key, plural_key, n, params, ctx) if l != null else key


## Resolves a dynamic table/data label via [method HudReadouts.t_dyn].
func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


## Refreshes localized chrome and rebuilds the active view in place on [signal Loc.locale_changed]
## without re-firing [method open] or incrementing Life-1 onboarding counters.
func refresh_locale() -> void:
	if _dismiss_btn != null and is_instance_valid(_dismiss_btn):
		_UI.ctl(_dismiss_btn, {"a11y": _t("ui.window.dismiss_reply"), "tip": _t("ui.common.dismiss")})
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		show_view(view, "", locked)
		scroll.scroll_vertical = y


func _init() -> void:
	add_theme_constant_override("separation", 6)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(header)
	add_child(HSeparator.new())
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# never shown, not disabled: a disabled horizontal scroll passes the body's minimum width up, and one unwrapped label
	# then grew the window past its share over the map's buttons (the --crowded evidence, 2026-11-24); now the window
	# keeps its share and such a line is cut at the window's edge instead
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	# the scroll cue (weak-point review 2026-11-24: "clips with no scroll cue"): a dark fade with a chevron over the
	# body's bottom edge while more lies below; it never takes the mouse
	var wrap := MarginContainer.new()
	_UI.ctl(wrap, {"sfv": Control.SIZE_EXPAND_FILL, "sfh": Control.SIZE_EXPAND_FILL})
	_split_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split_row.add_theme_constant_override("separation", 10)
	add_child(_split_row)
	_split_row.add_child(wrap)
	_side_scroll.name = "Side"
	_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_side_scroll.visible = false
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	_side_scroll.add_child(side)
	_split_row.add_child(_side_scroll)
	wrap.add_child(scroll)
	# ScrollCue overlay disabled: styled antique-brass scrollbars clearly indicate overflow without dimming bottom lines.
	_more.name = "ScrollCue"
	_UI.ctl(_more, {"mf": Control.MOUSE_FILTER_IGNORE, "min": Vector2.ZERO, "vis": false})
	wrap.add_child(_more)
	_a11y_host.name = "AccessKitLiveHost"
	_UI.ctl(_a11y_host, {"mf": Control.MOUSE_FILTER_IGNORE, "min": Vector2.ZERO})
	_a11y_host.clip_contents = true
	wrap.add_child(_a11y_host)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 3)
	scroll.add_child(body)
	_UI.add_scroll_fade(scroll)
	_UI.add_scroll_fade(_side_scroll)
	# Reply strip (pattern): recessed rosewood-rimmed parchment callout with status icon and non-stretching dismiss button.
	_reply.visible = false
	_reply.add_theme_constant_override(&"separation", 4)
	var reply_sb := _UI.sb(Color("#D8C7A0"), Color("#4A2B1B"), 1, 3, 8.0, 6.0)
	reply_sb.border_width_left = 3
	var reply_callout := _UI.panel(_reply, reply_sb, "ReplyCallout", true)
	var rrow := _UI.hbox(reply_callout, 8, "ReplyRow", true)
	var star_tex: Texture2D = UiSymbols.tex("status_star")
	if star_tex != null:
		var star_ic: TextureRect = _UI.tex_rect(
			rrow, star_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ReplyIcon"
		)
		star_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		star_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reply_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reply_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reply_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reply_text.max_lines_visible = 6
	_reply_text.accessibility_live = AccessibilityServer.LIVE_POLITE
	rrow.add_child(_reply_text)
	var dismiss := _UI.btn(rrow, "×", func(): _reply.visible = false, "ReplyDismiss", &"", Vector2(30, 30))
	_UI.style_chrome_btn(dismiss, Vector2(30, 30), false)
	dismiss.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dismiss.accessibility_name = _t("ui.window.dismiss_reply")
	TooltipLayer.set_tip(dismiss, _t("ui.common.dismiss"))
	_dismiss_btn = dismiss
	add_child(_reply)
	add_child(_bar_sep)
	add_child(bar)


## True for a window that fills the width of a full screen (the Đạo Đồ canvas) instead of the parchment column.
func full_width() -> bool:
	return false


## The parchment column's width on a full screen, in layout pixels (FullScreenHost); a two-column screen asks for more.
func column_width() -> int:
	return 900


## The window kind ("character", "inventory", ...).
func kind() -> String:
	return ""


## The frame title for [param v].
func window_title(_v: Dictionary) -> String:
	return ""


## True when this window hides the unused bottom HSeparator and empty action bar to reclaim vertical space (~16 px).
func hide_empty_bar() -> bool:
	return false


## Detaches persistent keeper controls created by subclasses before [method show_view] or
## [method reset_session] frees transient children of [member header], [member body], [member bar], and [member side].
func _detach_keepers() -> void:
	pass


## Builds the window from [param v]; scrolls to [param section] ("" = the top). [param is_locked] marks look-only.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	view = v
	locked = is_locked
	_headings.clear()
	_heading_order.clear()
	_detach_keepers()
	for box in [header, body, bar, side]:
		for c in (box as Control).get_children():
			box.remove_child(c)
			c.queue_free()
	_side_scroll.visible = false
	_bar_sep.visible = true
	bar.visible = true
	_build()
	if hide_empty_bar() and bar.get_child_count() == 0:
		_bar_sep.visible = false
		bar.visible = false
	if section != "":
		jump_to.call_deferred(section)
	else:
		scroll.scroll_vertical = 0
	_UI.sync_scroll_fade(scroll)
	if _side_scroll.visible:
		_UI.sync_scroll_fade(_side_scroll)


## Clears cached session view and transient widgets when swapping saves or starting a new game.
func reset_session() -> void:
	_detach_keepers()
	view = {}
	locked = false
	_headings.clear()
	_heading_order.clear()
	for box in [header, body, bar, side]:
		for c in (box as Control).get_children():
			box.remove_child(c)
			c.queue_free()
	_side_scroll.visible = false
	_reply.visible = false
	_reply_text.text = ""
	scroll.scroll_vertical = 0
	_UI.sync_scroll_fade(scroll)
	_UI.sync_scroll_fade(_side_scroll)


## The row holding the scrolling body and the side pane: a window that replaces the body with its own canvas (the
## Đạo Đồ) hides this and puts its canvas at this index.
func body_area() -> Control:
	return _split_row


## Shows the pinned side pane, [param width] layout pixels wide, on the right (or the left with [param on_left]);
## call it from _build, then build into [member side].
func use_side(width: int, on_left: bool = false) -> void:
	_UI.ctl(_side_scroll, {"vis": true, "min": Vector2(width, 0)})
	_split_row.move_child(_side_scroll, 0 if on_left else _split_row.get_child_count() - 1)


## The control focus goes to when the window opens.
func first_focus() -> Control:
	for c in bar.get_children():
		if c is Control and (c as Control).focus_mode != Control.FOCUS_NONE:
			return c
	return _headings.get(_heading_order[0]) if not _heading_order.is_empty() else null


## Shows [param lines] (the first 3) in the reply strip with polite AccessKit live announcement; an empty array hides it.
func show_reply(lines: Array) -> void:
	_reply_text.accessibility_live = AccessibilityServer.LIVE_POLITE
	_reply_text.text = "\n".join(lines.slice(0, 3).map(func(l): return str(l)))
	_reply.visible = not lines.is_empty()


## Shows [param lines] (the first 3) in the reply strip with assertive AccessKit live announcement; an empty array hides it.
func show_reply_assertive(lines: Array) -> void:
	_reply_text.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_reply_text.text = "\n".join(lines.slice(0, 3).map(func(l): return str(l)))
	_reply.visible = not lines.is_empty()


## The reply strip's text ("" when hidden).
func reply_text() -> String:
	return _reply_text.text if _reply.visible else ""


## Section keys in body order.
func section_keys() -> Array:
	return _heading_order.duplicate()


## Scrolls the body to section [param key] and focuses its heading.
func jump_to(key: String) -> void:
	var h: Control = _headings.get(key)
	if h == null:
		return
	scroll.scroll_vertical = int(_y_in_body(h))
	if h.focus_mode != Control.FOCUS_NONE and h.is_visible_in_tree():
		h.grab_focus()
	# headings inside insets get their place only once the containers are laid out: scroll again after two frames
	if is_inside_tree():
		await get_tree().process_frame
		await get_tree().process_frame
		if is_instance_valid(h) and h.is_inside_tree():
			scroll.scroll_vertical = int(_y_in_body(h))


# A control's top relative to the body (headings may sit inside insets and grids).
func _y_in_body(c: Control) -> float:
	return (
		c.global_position.y - body.global_position.y if c.is_inside_tree() and body.is_inside_tree() else c.position.y
	)


## Section jumps (pattern): Home / End and the gamepad triggers move between headings.
func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and _owns_focus():
		_jump_input(event)


func _jump_input(event: InputEvent) -> void:
	if _heading_order.is_empty() or not event.is_pressed() or event.is_echo():
		return
	var step: int = 0
	if event is InputEventKey:
		match (event as InputEventKey).physical_keycode:
			KEY_HOME:
				jump_to(str(_heading_order[0]))
				get_viewport().set_input_as_handled()
				return
			KEY_END:
				jump_to(str(_heading_order[-1]))
				get_viewport().set_input_as_handled()
				return
	elif event is InputEventJoypadMotion:  # LT / RT arrive as axes; the shoulders belong to the HUD's window buttons
		var m := event as InputEventJoypadMotion
		if m.axis_value > 0.6:
			step = -1 if m.axis == JOY_AXIS_TRIGGER_LEFT else (1 if m.axis == JOY_AXIS_TRIGGER_RIGHT else 0)
	if step != 0:
		var at: int = _current_heading_index()
		jump_to(str(_heading_order[clampi(at + step, 0, _heading_order.size() - 1)]))
		get_viewport().set_input_as_handled()


func _current_heading_index() -> int:
	var y: int = scroll.scroll_vertical
	var at: int = 0
	for i in _heading_order.size():
		if int(_y_in_body(_headings[_heading_order[i]] as Control)) <= y + 4:
			at = i
	return at


func _owns_focus() -> bool:
	var f: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	return f != null and (f == self or is_ancestor_of(f))


# --- Builders for subclasses ------------------------------------------------------------------------------------


## Subclasses build header, body and bar here from [member view].
func _build() -> void:
	pass


## A section heading (gilt caps, a focus stop and a jump target) under [param key], with optional 18×18 painted icon.
func section(key: String, title: String, icon_id: String = "") -> Label:
	var h := _UI.lbl(null, title.to_upper(), 0, null, false, &"RowLabel")
	_UI.ctl(h, {"fm": Control.FOCUS_ALL, "a11y": title})
	if not _heading_order.is_empty():
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 6)
		body.add_child(gap)
	var ic_tex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
	if ic_tex != null:
		var hrow := _UI.hbox(body, 6, "SectionHeader_" + key)
		var ic: TextureRect = _UI.tex_rect(
			hrow, ic_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SectionIcon"
		)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hrow.add_child(h)
	else:
		body.add_child(h)
	_headings[key] = h
	_heading_order.append(key)
	return h


## A section as an illustrated parchment inset (Illustrated.inset) in [param parent], its heading a focus stop and a
## jump target under [param key] like [method section], divided by a brass filigree rule. Returns the inset's column.
func section_in(
	parent: Control, key: String, title: String, expand: bool = true, icon_id: String = ""
) -> VBoxContainer:
	var col: VBoxContainer = Illustrated.inset(parent, "", expand)
	var h := _UI.lbl(null, title.to_upper(), 0, null, false, &"RowLabel")
	if expand:
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_UI.ctl(h, {"fm": Control.FOCUS_ALL, "a11y": title})
	var ic_tex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
	if ic_tex != null:
		var hrow := _UI.hbox(col, 6, "SectionHeader_" + key, expand)
		var ic: TextureRect = _UI.tex_rect(
			hrow, ic_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SectionIcon"
		)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hrow.add_child(h)
	else:
		col.add_child(h)
	_UI.filigree_rule(col, 10.0)
	_headings[key] = h
	_heading_order.append(key)
	return col


## A label / value row in the body; [param tip] (a tooltip content or String) goes on the whole row.
func row(label: String, value: String, tip: Variant = null, parent: Control = null) -> HBoxContainer:
	var r := HBoxContainer.new()
	var l := _UI.wlbl(r, label)
	l.custom_minimum_size = Vector2(170, 0)
	_UI.wlbl(r, value, 0, null, &"", "", true)
	if tip != null:
		_UI.ctl(
			r, {"tip": tip, "mf": Control.MOUSE_FILTER_STOP, "fm": Control.FOCUS_ALL, "a11y": "%s %s" % [label, value]}
		)
	(parent if parent != null else body).add_child(r)
	return r


## A rich label / value row with optional 16×16 painted label icon, inline `{sym:...}` / BBCode value rendering,
## and subtle warm parchment alternating/hover tinting.
func rich_row(
	label: String,
	value_spec: String,
	tip: Variant = null,
	parent: Control = null,
	label_icon_id: String = "",
	value_is_bbcode: bool = false,
	cb: bool = false
) -> HBoxContainer:
	var target: Control = parent if parent != null else body
	var is_alt: bool = (target.get_child_count() % 2) == 1
	var r := HBoxContainer.new()
	r.add_theme_constant_override(&"separation", 6)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.set_meta(&"_alt", is_alt)
	r.set_meta(&"_hov", false)
	r.draw.connect(
		func():
			if bool(r.get_meta(&"_hov", false)):
				r.draw_rect(Rect2(Vector2.ZERO, r.size), Color(0.79, 0.64, 0.35, 0.16))
			elif bool(r.get_meta(&"_alt", false)):
				r.draw_rect(Rect2(Vector2.ZERO, r.size), Color(0.55, 0.43, 0.25, 0.07))
	)
	r.mouse_entered.connect(
		func():
			r.set_meta(&"_hov", true)
			r.queue_redraw()
	)
	r.mouse_exited.connect(
		func():
			r.set_meta(&"_hov", false)
			r.queue_redraw()
	)
	var lbl_box := _UI.hbox(r, 5, "RowLabelGroup")
	lbl_box.custom_minimum_size = Vector2(170, 0)
	lbl_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if label_icon_id != "":
		var ic_tex: Texture2D = UiSymbols.tex(label_icon_id, cb)
		if ic_tex != null:
			var ic: TextureRect = _UI.tex_rect(
				lbl_box, ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "RowIcon"
			)
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.wlbl(lbl_box, label, 0, null, &"", "RowLabel", true)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var val_rtl: RichTextLabel = null
	if value_is_bbcode:
		val_rtl = _UI.rtxt(r, value_spec, 15, Illustrated.INK, true, "RowValue", true)
		val_rtl.theme_type_variation = &"PaperRichText"
	else:
		val_rtl = _UI.sym_rtxt(r, value_spec, 15, true, true, "RowValue", true, cb)
	val_rtl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var a11y_val: String = val_rtl.get_parsed_text()
	if tip != null:
		_UI.ctl(
			r,
			{
				"tip": tip,
				"mf": Control.MOUSE_FILTER_STOP,
				"fm": Control.FOCUS_ALL,
				"a11y": "%s %s" % [label, a11y_val],
			}
		)
	else:
		r.mouse_filter = Control.MOUSE_FILTER_PASS
		r.accessibility_name = "%s %s" % [label, a11y_val]
	target.add_child(r)
	return r


## A plain wrapped line in the body (or [param parent]).
func line(text: String, parent: Control = null) -> Label:
	var l := _UI.wlbl(null, text)
	l.custom_minimum_size = Vector2(200, 0)
	(parent if parent != null else body).add_child(l)
	return l


## A wrapped rich prose line with inline `{sym:...}` / semantic polarity expansion via [method _UI.sym_rtxt].
func rich_line(spec: String, parent: Control = null, fs: int = 15, cb: bool = false) -> RichTextLabel:
	var target: Control = parent if parent != null else body
	var r: RichTextLabel = _UI.sym_rtxt(target, spec, fs, true, true, "", true, cb)
	r.custom_minimum_size = Vector2(200, 0)
	return r


## An action-bar button that opens window [param target_kind].
func bar_open(text: String, target_kind: String, subject: String = "", sect: String = "") -> Button:
	var b := _UI.btn(bar, text + "  ›", func(): open_requested.emit(target_kind, subject, sect), "", &"TextButton")
	b.accessibility_name = _t("ui.window.open_target", {"target": text})
	return b


## The window's one primary call in the action bar (weak-point review 2026-11-24: "the call to action is below the
## fold"): a gold CommitButton that scrolls to section [param key], where the action and its confirm live.
func bar_jump(text: String, key: String, reason: String = "") -> Button:
	var b := _UI.btn(
		bar,
		text + "  ↓",
		func(): jump_to(key),
		"BarJump_" + key,
		&"CommitButton",
		Vector2.ZERO,
		{"title": text, "summary": reason if reason != "" else _t("ui.window.jump_confirm_hint")}
	)
	b.accessibility_name = text + ((": " + reason) if reason != "" else "")
	bar.move_child(b, 0)
	return b


## A compact dark rosewood & antique-brass badge pill marking an action locked (zero raw OS emoji).
## Renders a painted 16×16 [code]status_lock[/code] icon alongside the bone [code]ui.common.locked[/code] label (>= 4.5:1 contrast).
static func lock_badge(tip: Variant = null, loc_override: Loc = null) -> PanelContainer:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var pill := _UI.panel(null, null, "LockBadge")
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := _UI.sb(Color("#2A1A12"), Illustrated.BRASS, 1, 3, 6.0, 1.0)
	pill.add_theme_stylebox_override(&"panel", sb)
	var row_box := _UI.hbox(pill, 4)
	var lock_tex: Texture2D = UiSymbols.tex("status_lock")
	if lock_tex != null:
		var ic: TextureRect = _UI.tex_rect(
			row_box, lock_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "LockGlyph"
		)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(
		row_box, l.t("ui.common.locked") if l != null else "Locked", 16, Illustrated.BONE, false, &"", "LockLabel"
	)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.accessibility_name = lbl.text
	if tip != null:
		TooltipLayer.set_tip(pill, tip)
	return pill


## Formats a structured [code]Breakdown.to_dict()[/code] payload strictly from its [code]steps[/code] metadata
## through [member Loc.fmt] (ADR-0005, ADR-0013 — never touches [code]Breakdown.lines()[/code] or [code]Breakdown._fmt()[/code]).
## Pass [code]{"probability_pct": true}[/code] in [param opts] for 0..1 probability/percentage-point breakdowns.
static func structured_breakdown_tip(
	title: String, bd: Variant, summary: String = "", loc_override: Loc = null, opts: Dictionary = {}
) -> Dictionary:
	var d: Dictionary = bd if bd is Dictionary else {}
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var fmt: LocaleFormat = l.fmt if (l != null and l.fmt != null) else LocaleFormat.new()
	var is_prob: bool = bool(opts.get("probability_pct", false))
	var fact_s: String = ""
	if d.has("total"):
		if is_prob:
			fact_s = fmt.format_pct(float(d.get("total", 0.0)) * 100.0, 1, false)
		else:
			var step_fmt: Dictionary = fmt.format_breakdown_step(
				{"op": "=", "value": float(d.get("total", 0.0)), "after": float(d.get("total", 0.0))}
			)
			fact_s = str(step_fmt.get("value_text", ""))
	var formatted_lines: Array[String] = []
	var steps_v: Variant = d.get("steps", [])
	if steps_v is Array and not (steps_v as Array).is_empty():
		var rows: Array[Dictionary] = fmt.format_pct_breakdown_steps(d) if is_prob else fmt.format_breakdown_steps(d)
		for step_row in rows:
			var lt: String = Loc.en_inline_realms(str(step_row.get("text", "")).strip_edges(), l)
			if lt != "":
				formatted_lines.append(lt)
	elif d.has("lines") and d["lines"] is Array:
		# Fallback only for synthetic test fixtures carrying pre-built lines without structured steps.
		for raw_l in Array(d["lines"]):
			var s_line: String = Loc.en_inline_realms(str(raw_l).strip_edges(), l)
			if s_line != "":
				formatted_lines.append(s_line)
	return {"title": title, "fact": fact_s, "summary": summary, "lines": formatted_lines}


## A button that requests [param action]; disabled with a themed brass lock badge and reason while look-only.
func action_button(text: String, action: String, args: Array, parent: Control, reason: String = "") -> Button:
	var b := Button.new()
	var why: String = reason
	if why == "" and locked:
		why = _t("ui.window.locked_event_waits")
	var is_event_locked: bool = why != "" and locked
	b.text = text
	b.disabled = why != ""
	b.accessibility_name = text + ((": " + why) if why != "" else "")
	var tip: Variant = {"title": text, "summary": why} if why != "" else null
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	b.pressed.connect(func(): action_requested.emit(action, args))
	if is_event_locked:
		var wrap := _UI.hbox(parent, 6, "LockedActionRow")
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip, _loc())
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
	else:
		parent.add_child(b)
	return b


## A Breakdown tooltip content routed through [method structured_breakdown_tip] and [LocaleFormat] (never Breakdown._fmt).
static func breakdown_tip(title: String, bd: Variant, summary: String = "", loc_override: Loc = null) -> Dictionary:
	return structured_breakdown_tip(title, bd, summary, loc_override)


## A number as the HUD shows it: thousands grouped, following the language.
static func num(v: float, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var fmt: LocaleFormat = l.fmt if (l != null and l.fmt != null) else LocaleFormat.new()
	if absf(v) >= 10.0:
		return fmt.format_int(int(floor(v)))
	var step_fmt: Dictionary = fmt.format_breakdown_step({"op": "=", "value": v, "after": v})
	return str(step_fmt.get("value_text", ""))


## Focuses [param c] on the next frame if it is still in the tree and shown (a deferred grab_focus on a node a test or
## a rebuild has removed would error).
func focus_later(c: Control) -> void:
	_focus_now.bind(c).call_deferred()


func _focus_now(c: Control) -> void:
	_UI.focus_now(c)


## Scrolls [param sc] so [param c] sits strictly inside the visible viewport using relative layout
## coordinates (immune to stale global transforms right after [method ScrollContainer.ensure_control_visible]).
static func reveal_control_in_scroll(sc: ScrollContainer, c: Control) -> void:
	if sc == null or not (is_instance_valid(c) and c.is_inside_tree() and sc.is_ancestor_of(c) and not c.is_queued_for_deletion()):
		return
	var content: Control = sc.get_child(0) as Control if sc.get_child_count() > 0 else null
	if content == null:
		sc.ensure_control_visible(c)
		return
	var c_r: Rect2 = c.get_global_rect()
	var ct_r: Rect2 = content.get_global_rect()
	var sc_r: Rect2 = sc.get_global_rect()
	var vis_h: float = sc_r.size.y
	var hbar: HScrollBar = sc.get_h_scroll_bar()
	if hbar != null and hbar.visible:
		vis_h = maxf(0.0, vis_h - hbar.size.y)
	if vis_h <= 0.0 or c_r.size.y <= 0.0:
		return
	var rel_top: float = c_r.position.y - ct_r.position.y
	var rel_bot: float = rel_top + c_r.size.y
	var cur_y: float = float(sc.scroll_vertical)
	if rel_top < cur_y:
		sc.scroll_vertical = maxi(0, int(floorf(rel_top)))
	elif rel_bot > cur_y + vis_h:
		sc.scroll_vertical = maxi(0, int(ceilf(rel_bot - vis_h)))


## Scroll cue overlay is disabled: styled antique-brass scrollbars clearly indicate overflow without dimming content.
func _update_scroll_cue() -> void:
	_more.visible = false


## True while the scroll cue shows (always false; kept for subclass and test compatibility).
func shows_scroll_cue() -> bool:
	return _more.visible
