class_name FocusComparison
extends PanelContainer
## Season focus comparison modal (design/ux/hud.md, element 29): presents every seasonal focus the player can take as
## recessed parchment comparison cards inside a Rosewood & Brass modal panel. One option is preselected and set only
## when the player confirms; unavailable focuses render muted with their reason.

## The player confirmed focus [param option_id] (an option's "id").
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _tf(key: String, fallback: String, params: Dictionary = {}) -> String:
	return _tf_loc(_loc(), key, fallback, params)


static func _tf_loc(l: Loc, key: String, fallback: String, params: Dictionary = {}) -> String:
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params)
	var out: String = fallback
	for k in params:
		out = out.replace("{%s}" % str(k), str(params[k]))
	return out


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal confirmed(option_id: String)
## The player closed the window without choosing.
signal cancelled
## Player toggled an opt-in Travel utility talisman (`suc_dia` or `an_than`) on a Travel focus card.
signal utility_talisman_toggled(template_id: String, on: bool)
## Player toggled an opt-in / default-ON retreat wake preference (`quest_deadline`, `watched_auction`,
## `upkeep_shortfall`, `heart_demon`, `open_secret_realm`, `ripe_herb`) on a Seclusion / Retreat card.
signal retreat_wake_pref_toggled(pref_key: String, enabled: bool)

const RETREAT_WAKE_PREF_SPECS := [
	["quest_deadline", "ui.focus.wake_pref.quest_deadline", "Quest deadlines"],
	["watched_auction", "ui.focus.wake_pref.watched_auction", "Watched auctions"],
	["upkeep_shortfall", "ui.focus.wake_pref.upkeep_shortfall", "Upkeep shortfall"],
	["heart_demon", "ui.focus.wake_pref.heart_demon", "Heart demon risk"],
	["open_secret_realm", "ui.focus.wake_pref.open_secret_realm", "Secret realm opens"],
	["ripe_herb", "ui.focus.wake_pref.ripe_herb", "Spirit herbs ripen"],
]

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
const CARD_BORDER := Illustrated.SEPIA  # #7A5C38 1px sepia hairline
const ACTIVE_BORDER := Illustrated.BRASS  # #C9A25A 2px antique-brass highlight
const CURRENT_BADGE_BG := Color("#2A1A12")
const CURRENT_BADGE_TEXT := Color("#F0D99E")

const TONE_INK := Illustrated.INK  # #2B2118
const TONE_GILT := Illustrated.GILT  # #5E4316
const TONE_JADE := Color("#1E5E3A")
const TONE_CINNABAR := Illustrated.CINNABAR  # #84191B

const SCROLL_TRACK_BG := Color(0.165, 0.102, 0.071, 0.22)
const SCROLL_TRACK_BORDER := Color(0.369, 0.263, 0.086, 0.35)
const SCROLL_THUMB_BG := Color("#9E7C40")
const SCROLL_THUMB_HI := Illustrated.BRASS
const SCROLL_THUMB_HI_BORDER := Color("#E6C882")
const SCROLL_THUMB_DOWN := Color("#7D602E")

var _root := VBoxContainer.new()
var _header_banner := PanelContainer.new()
var _header_emblem := TextureRect.new()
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
var _cards: Dictionary = {}  # option_id -> {card: PanelContainer, content: VBoxContainer, button: Button, enabled: bool, hovered: bool}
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
	# Carved dark-rosewood & antique-brass Header Banner (with 26x26 painted emblem and bone title).
	_header_banner.name = "HeaderBanner"
	_header_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_banner.add_theme_stylebox_override(&"panel", _make_header_banner_sb(false))
	_root.add_child(_header_banner)
	var header := _UI.hbox(_header_banner, 8, "HeaderRow", true)
	var emblem_frame := _UI.panel(
		header, _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 1, 3, 2.0, 2.0), "HeaderEmblemFrame"
	)
	emblem_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem_frame.focus_mode = Control.FOCUS_NONE
	var h_tex: Texture2D = UiSymbols.tex("sym_time")
	if h_tex == null:
		h_tex = UiSymbols.tex("cultivation")
	_header_emblem.name = "HeaderEmblem"
	_header_emblem.texture = h_tex
	_header_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_emblem.custom_minimum_size = Vector2(26, 26)
	_header_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem_frame.add_child(_header_emblem)
	emblem_frame.visible = h_tex != null
	_title.name = "HeaderTitle"
	_title.text = _t("ui.focus.season_focus")
	_title.theme_type_variation = &"HeadingLabel"
	_title.add_theme_color_override(&"font_color", Illustrated.BONE)
	_title.add_theme_color_override(&"font_outline_color", Color("#140B06"))
	_title.add_theme_constant_override(&"outline_size", 2)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(
		_title,
		{
			"min": Vector2(260.0, 0),
			"sfh": Control.SIZE_EXPAND_FILL,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"mf": Control.MOUSE_FILTER_IGNORE
		}
	)
	header.add_child(_title)
	_close.name = "CloseButton"
	_close.text = "×"
	_UI.style_chrome_btn(_close, Vector2(30, 30), false)
	_UI.ctl(
		_close,
		{
			"min": Vector2(30, 30),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"a11y": _t("ui.focus.close"),
			"tip": _t("ui.focus.close_esc")
		}
	)
	_close.pressed.connect(cancel)
	header.add_child(_close)
	_UI.rule(_root, Illustrated.BRASS_DIM, 1.0, "HeaderDivider")
	_check_focus_banner.name = "CheckFocusBanner"
	_check_focus_banner.visible = false
	var cf_sb := Illustrated.box(AMBER_WARN_BG, TONE_CINNABAR, 2, 7.0, 3)
	_UI.ctl(_check_focus_banner, {"sb": cf_sb, "sfh": Control.SIZE_EXPAND_FILL})
	var cf_row := _UI.hbox(_check_focus_banner, 6, "CheckFocusRow", true)
	cf_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cf_warn_tex: Texture2D = UiSymbols.tex("status_warn")
	if cf_warn_tex != null:
		var cf_ic := _UI.tex_rect(cf_row, cf_warn_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "CheckFocusIcon")
		cf_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cf_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_check_focus_label.name = "CheckFocusLabel"
	_check_focus_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(
		_check_focus_label,
		{"min": Vector2(LIST_WIDTH - 48.0, 0), "sfh": Control.SIZE_EXPAND_FILL, "fs": 13, "fc": TONE_CINNABAR}
	)
	_check_focus_label.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	cf_row.add_child(_check_focus_label)
	_root.add_child(_check_focus_banner)
	_hint.name = "HintLabel"
	_hint.text = _t("ui.focus.pick_what_this_season_is_for_end_turn_then_r")
	_UI.ctl(_hint, {"fc": Color(TONE_INK, 0.84), "fs": 14})
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(_hint, {"min": Vector2(LIST_WIDTH - 8.0, 0), "sfh": Control.SIZE_EXPAND_FILL})
	_root.add_child(_hint)
	_well.name = "OptionsWell"
	_UI.ctl(
		_well,
		{
			"sb": Illustrated.recess(Illustrated.PAPER_TILE, Color(CARD_BORDER, 0.72), 1, 8.0, 2),
			"sfh": Control.SIZE_EXPAND_FILL
		}
	)
	_root.add_child(_well)
	_scroll.name = "OptionsScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_UI.ctl(
		_scroll,
		{"min": Vector2(LIST_WIDTH, LIST_MIN_HEIGHT), "sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_BEGIN}
	)
	_style_scrollbar(_scroll.get_v_scroll_bar())
	_well.add_child(_scroll)
	_rows.name = "OptionRows"
	_rows.add_theme_constant_override(&"separation", 8)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	_UI.rule(_root, Color(Illustrated.BRASS_DIM, 0.6), 1.0, "FooterDivider")
	var buttons := _UI.hbox(_root, 8, "FooterButtons")
	buttons.alignment = BoxContainer.ALIGNMENT_END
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
	_UI.clear(_rows)
	_cards.clear()
	_group = ButtonGroup.new()
	_selected = ""
	_current_id = ""
	_check_focus_reason = _strip_warn_prefix(check_focus_reason)
	if _check_focus_reason != "":
		_check_focus_label.text = _strip_warn_prefix(
			_t("ui.focus.check_focus_confirm_a_focus_below_to_acknowl", {"p0": _check_focus_reason})
		)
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
	_UI.trap_focus(self)


## Refreshes modal chrome and open option cards in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_title.text = _t("ui.focus.season_focus")
	_UI.ctl(_close, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	_hint.text = _t("ui.focus.pick_what_this_season_is_for_end_turn_then_r")
	_cancel.text = _t("ui.dao_do.cancel")
	_confirm.text = _t("ui.dao_do.confirm")
	accessibility_name = _title.text
	if visible and not _last_options.is_empty():
		var keep_sel: String = _selected if _selected != "" else _last_preselect_id
		open(_last_options, keep_sel, _last_check_focus_reason)


## Updates a single option card's title, note, enabled state, and delta chips in place without closing or rebuilding
## the modal (e.g. FP-29 Closed-Door Retreat duration pills updating gain/upkeep/risk preview live).
func update_option_preview(option_id: String, updated_opt: Dictionary) -> bool:
	if not _cards.has(option_id):
		return false
	var entry: Dictionary = _cards[option_id]
	var card: PanelContainer = entry.card
	var content: VBoxContainer = entry.content
	var btn: Button = entry.button
	if card == null or not is_instance_valid(card) or content == null or not is_instance_valid(content):
		return false
	var merged: Dictionary = {}
	var opt_idx: int = -1
	for i in _last_options.size():
		if _last_options[i] is Dictionary and str((_last_options[i] as Dictionary).get("id", "")) == option_id:
			merged = (_last_options[i] as Dictionary).duplicate(true)
			opt_idx = i
			break
	merged.merge(updated_opt, true)
	if opt_idx >= 0:
		_last_options[opt_idx] = merged.duplicate(true)
	var enabled: bool = bool(merged.get("enabled", entry.enabled))
	entry.enabled = enabled
	if not enabled:
		entry.hovered = false
	_cards[option_id] = entry
	var label_text: String = str(merged.get("label", option_id))
	var note_text: String = str(merged.get("note", ""))
	var reason_text: String = str(merged.get("reason", ""))
	var is_current: bool = option_id != "" and option_id == _current_id
	var emblem_frame: PanelContainer = card.find_child("OptionEmblemFrame", true, false) as PanelContainer
	if emblem_frame != null:
		var ef_bg: Color = Color("#24150E") if enabled else Color("#3B2E22")
		var ef_bd: Color = Illustrated.BRASS if enabled else Illustrated.BRASS_DIM
		emblem_frame.add_theme_stylebox_override(&"panel", _UI.sb(ef_bg, ef_bd, 1, 3, 1.0, 1.0))
	var emblem_ic: TextureRect = card.find_child("OptionEmblem", true, false) as TextureRect
	if emblem_ic != null:
		emblem_ic.modulate = Color.WHITE if enabled else Color(1.0, 1.0, 1.0, 0.55)
	var title_lbl: Label = card.find_child("OptionTitle", true, false) as Label
	if title_lbl != null:
		if merged.has("label"):
			title_lbl.text = label_text
		title_lbl.add_theme_color_override(&"font_color", TONE_INK if enabled else RosewoodTheme.DISABLED_PAPER_INK)
	var note_lbl: Label = card.find_child("OptionNote", true, false) as Label
	if note_lbl != null:
		if merged.has("note"):
			note_lbl.text = note_text
		note_lbl.add_theme_color_override(
			&"font_color", Color(TONE_INK, 0.82) if enabled else RosewoodTheme.DISABLED_PAPER_INK
		)
	var insert_at: int = -1
	var old_flow: Node = content.get_node_or_null("OptionDeltas")
	if old_flow != null:
		insert_at = old_flow.get_index()
		content.remove_child(old_flow)
		old_flow.queue_free()
	else:
		var note_node: Node = content.get_node_or_null("OptionNote")
		var hdr_node: Node = content.get_node_or_null("CardHeader")
		if note_node != null:
			insert_at = note_node.get_index() + 1
		elif hdr_node != null:
			insert_at = hdr_node.get_index() + 1
	var deltas: Array = _option_deltas(merged, enabled, _loc())
	if not deltas.is_empty():
		var flow := _UI.hflow(null, 6, 4, "OptionDeltas")
		_UI.ctl(
			flow,
			{"min": Vector2(CARD_TEXT_WIDTH, 0), "sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE}
		)
		for i in deltas.size():
			var d: Dictionary = deltas[i]
			flow.add_child(
				_make_delta_chip(
					i, str(d.get("text", "")), str(d.get("tone", "ink")), enabled, str(d.get("icon", ""))
				)
			)
		content.add_child(flow)
		if insert_at >= 0 and insert_at < content.get_child_count():
			content.move_child(flow, insert_at)
	var old_secl: Node = content.get_node_or_null("SeclusionDetailsBox")
	var secl_insert_at: int = -1
	if old_secl != null:
		secl_insert_at = old_secl.get_index()
		content.remove_child(old_secl)
		old_secl.queue_free()
	if _should_show_seclusion_details(merged):
		var new_secl: Control = _build_seclusion_details_block(merged, content, enabled)
		if new_secl != null and secl_insert_at >= 0 and secl_insert_at < content.get_child_count():
			content.move_child(new_secl, secl_insert_at)
	var old_reason: Node = content.get_node_or_null("OptionReasonRow")
	if enabled:
		if old_reason != null:
			content.remove_child(old_reason)
			old_reason.queue_free()
		if card.has_meta(TooltipLayer.META):
			card.remove_meta(TooltipLayer.META)
		if btn != null and is_instance_valid(btn):
			btn.disabled = false
			btn.text = _t("ui.focus.selected") if _selected == option_id else _t("ui.focus.select")
			btn.accessibility_name = (
				label_text
				+ ((", " + _t("ui.focus.current")) if is_current else "")
				+ ((", " + note_text) if note_text != "" else "")
			)
			if btn.has_meta(TooltipLayer.META):
				btn.remove_meta(TooltipLayer.META)
	else:
		if reason_text != "":
			if old_reason != null:
				var r_lbl: Label = old_reason.find_child("OptionReason", true, false) as Label
				if r_lbl != null:
					r_lbl.text = reason_text
			else:
				var reason_row := _build_option_reason_row(reason_text)
				var reason_insert_at: int = -1
				var deltas_node: Node = content.get_node_or_null("OptionDeltas")
				var note_node2: Node = content.get_node_or_null("OptionNote")
				var hdr_node2: Node = content.get_node_or_null("CardHeader")
				if deltas_node != null:
					reason_insert_at = deltas_node.get_index() + 1
				elif note_node2 != null:
					reason_insert_at = note_node2.get_index() + 1
				elif hdr_node2 != null:
					reason_insert_at = hdr_node2.get_index() + 1
				content.add_child(reason_row)
				if reason_insert_at >= 0 and reason_insert_at < content.get_child_count():
					content.move_child(reason_row, reason_insert_at)
			TooltipLayer.set_tip(card, {"title": label_text, "summary": reason_text})
		else:
			if old_reason != null:
				content.remove_child(old_reason)
				old_reason.queue_free()
			if card.has_meta(TooltipLayer.META):
				card.remove_meta(TooltipLayer.META)
		if btn != null and is_instance_valid(btn):
			btn.disabled = true
			btn.text = _t("ui.centre.unavailable")
			btn.accessibility_name = "%s: %s" % [label_text, reason_text] if reason_text != "" else label_text
			if reason_text != "":
				TooltipLayer.set_tip(btn, {"title": label_text, "summary": reason_text})
			elif btn.has_meta(TooltipLayer.META):
				btn.remove_meta(TooltipLayer.META)
		if _selected == option_id:
			if btn != null and is_instance_valid(btn):
				btn.set_pressed_no_signal(false)
			_selected = ""
			var next_id: String = ""
			for raw_opt in _last_options:
				if raw_opt is Dictionary:
					var cand_id: String = str((raw_opt as Dictionary).get("id", ""))
					if cand_id != "" and _cards.has(cand_id) and bool(_cards[cand_id].enabled):
						next_id = cand_id
						break
			if next_id == "":
				for cand_k in _cards:
					var cand_s: String = str(cand_k)
					if bool(_cards[cand_s].enabled):
						next_id = cand_s
						break
			if next_id != "":
				_selected = next_id
				var next_btn: Button = _cards[next_id].button
				if next_btn != null and is_instance_valid(next_btn):
					next_btn.set_pressed_no_signal(true)
			_confirm.disabled = (_selected == "")
	_refresh_card_styles()
	fit_height(_layout_h)
	_refit_current.call_deferred()
	return true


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
	_header_banner.add_theme_stylebox_override(&"panel", _make_header_banner_sb(compact))
	_well.add_theme_stylebox_override(
		&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(CARD_BORDER, 0.72), 1, 6.0 if compact else 8.0, 2)
	)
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
	var card := _UI.panel(null, null, "OptionCard_" + safe_id, true)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.set_meta(&"option_id", id)
	var col := _UI.vbox(card, 4, "CardContent", true)
	var top := _UI.hbox(col, 8, "CardHeader", true)
	var emblem_tex: Texture2D = UiSymbols.tex(_focus_symbol_id(id))
	if emblem_tex == null:
		emblem_tex = UiSymbols.tex("status_star")
	if emblem_tex != null:
		var ef_bg: Color = Color("#24150E") if enabled else Color("#3B2E22")
		var ef_bd: Color = Illustrated.BRASS if enabled else Illustrated.BRASS_DIM
		var emblem_frame := _UI.panel(top, _UI.sb(ef_bg, ef_bd, 1, 3, 1.0, 1.0), "OptionEmblemFrame")
		emblem_frame.custom_minimum_size = Vector2(32, 32)
		emblem_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		emblem_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		emblem_frame.focus_mode = Control.FOCUS_NONE
		var emblem_ic := _UI.tex_rect(
			emblem_frame, emblem_tex, Vector2(28, 28), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "OptionEmblem"
		)
		emblem_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		emblem_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not enabled:
			emblem_ic.modulate = Color(1.0, 1.0, 1.0, 0.55)
	_UI.ctl(
		_UI.wlbl(
			top,
			label_text,
			18,
			TONE_INK if enabled else RosewoodTheme.DISABLED_PAPER_INK,
			&"HeadingLabel",
			"OptionTitle",
			true
		),
		{"min": Vector2(140.0, 0), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	var badge: PanelContainer = _make_current_badge(_loc())
	badge.visible = is_current
	top.add_child(badge)
	var btn := _UI.btn(
		null,
		_t("ui.focus.select") if enabled else _t("ui.centre.unavailable"),
		Callable(),
		"OptionSelect_" + safe_id,
		&"",
		Vector2(96, 30)
	)
	btn.toggle_mode = true
	btn.button_group = _group
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not enabled:
		btn.disabled = true
		btn.accessibility_name = "%s: %s" % [label_text, reason_text] if reason_text != "" else label_text
		if reason_text != "":
			TooltipLayer.set_tip(btn, {"title": label_text, "summary": reason_text})
			TooltipLayer.set_tip(card, {"title": label_text, "summary": reason_text})
	else:
		btn.accessibility_name = (
			label_text
			+ ((", " + _t("ui.focus.current")) if is_current else "")
			+ ((", " + note_text) if note_text != "" else "")
		)
	btn.toggled.connect(
		func(on: bool):
			if not bool(_cards.get(id, {}).get("enabled", false)):
				return
			if on:
				_select_option(id)
	)
	card.gui_input.connect(
		func(event: InputEvent):
			if not bool(_cards.get(id, {}).get("enabled", false)):
				return
			if event is InputEventMouseButton:
				var mb := event as InputEventMouseButton
				if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
					if not btn.button_pressed:
						btn.button_pressed = true
					else:
						_select_option(id)
					btn.grab_focus()
	)
	card.mouse_entered.connect(
		func():
			if not bool(_cards.get(id, {}).get("enabled", false)):
				return
			if _cards.has(id):
				_cards[id].hovered = true
				_apply_card_style(id)
	)
	card.mouse_exited.connect(
		func():
			if not bool(_cards.get(id, {}).get("enabled", false)):
				return
			if _cards.has(id):
				_cards[id].hovered = false
				_apply_card_style(id)
	)
	top.add_child(btn)
	if note_text != "":
		_UI.ctl(
			_UI.wlbl(
				col,
				note_text,
				14,
				Color(TONE_INK, 0.82) if enabled else RosewoodTheme.DISABLED_PAPER_INK,
				&"",
				"OptionNote",
				true
			),
			{"min": Vector2(CARD_TEXT_WIDTH, 0), "mf": Control.MOUSE_FILTER_IGNORE}
		)
	var deltas: Array = _option_deltas(o, enabled, _loc())
	if not deltas.is_empty():
		var flow := _UI.hflow(null, 6, 4, "OptionDeltas")
		_UI.ctl(
			flow,
			{"min": Vector2(CARD_TEXT_WIDTH, 0), "sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE}
		)
		for i in deltas.size():
			var d: Dictionary = deltas[i]
			flow.add_child(
				_make_delta_chip(
					i, str(d.get("text", "")), str(d.get("tone", "ink")), enabled, str(d.get("icon", ""))
				)
			)
		col.add_child(flow)
	if not enabled and reason_text != "":
		col.add_child(_build_option_reason_row(reason_text))
	if o.get("travel_talismans") is Dictionary and not (o.get("travel_talismans") as Dictionary).is_empty():
		_build_travel_talismans_block(o.get("travel_talismans") as Dictionary, col, enabled)
	if o.get("retreat_preview") is Dictionary and not (o.get("retreat_preview") as Dictionary).is_empty():
		_build_retreat_preview_block(o.get("retreat_preview") as Dictionary, col)
	if _should_show_seclusion_details(o):
		_build_seclusion_details_block(o, col, enabled)
	return {"card": card, "content": col, "button": btn}


func _build_option_reason_row(reason_text: String) -> HBoxContainer:
	var reason_row := _UI.hbox(null, 5, "OptionReasonRow", true)
	reason_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lock_tex: Texture2D = UiSymbols.tex("status_lock")
	if lock_tex != null:
		var lic := _UI.tex_rect(
			reason_row, lock_tex, Vector2(15, 15), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "OptionReasonIcon"
		)
		lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.ctl(
		_UI.wlbl(reason_row, reason_text, 13, TONE_CINNABAR, &"", "OptionReason", true),
		{"min": Vector2(CARD_TEXT_WIDTH - 24.0, 0), "mf": Control.MOUSE_FILTER_IGNORE}
	)
	return reason_row


## Renders the `retreat_until_ripe` confirm preview block (time-and-turn.md Rule 8, AC-TT-28, AC-GL-27):
## target recipe, seasons, lifespan spent, age at end / lifespan warning, and boundary stop conditions.
func _build_retreat_preview_block(rp: Dictionary, parent: Control) -> void:
	var panel := _UI.panel(null, null, "RetreatRipePreviewBox")
	var ok: bool = bool(rp.get("ok", false))
	panel.add_theme_stylebox_override(
		&"panel",
		Illustrated.box(
			AMBER_WARN_BG if not ok else Color("#EDE3C7"), TONE_CINNABAR if not ok else Illustrated.BRASS_DIM, 1, 6.0, 2
		)
	)
	var col := _UI.vbox(panel, 3)
	var hrow := _UI.hbox(col, 5, "RetreatPreviewHeaderRow", true)
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rp_tex: Texture2D = UiSymbols.tex("sym_time" if ok else "status_warn")
	if rp_tex != null:
		var rpic := _UI.tex_rect(hrow, rp_tex, Vector2(15, 15))
		rpic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rpic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(hrow, _t("ui.focus.retreat_until_ripe_preview"), 11, TONE_GILT, false, &"RowLabel", "RetreatPreviewHeader")
	var seasons_n: int = int(rp.get("seasons_spent", rp.get("seasons", 0)))
	var life_y: float = float(rp.get("lifespan_years", float(seasons_n) * 0.25))
	var end_age: float = float(rp.get("end_age", 0.0))
	var rec_name: String = str(rp.get("recipe_name", rp.get("recipe_id", _t("ui.focus.breakthrough_pill"))))
	var summary := _UI.wlbl(null, "", 12, TONE_INK if ok else TONE_CINNABAR, &"", "RetreatPreviewSummary")
	if ok:
		var age_txt: String = (_t("ui.focus.age_at_end_y", {"p0": "%.1f" % (end_age)})) if end_age > 0.0 else ""
		summary.text = _t(
			"ui.focus.season_s_y_lifespan_stops_on_blocking_event",
			{"p0": rec_name, "p1": seasons_n, "p2": "%.2f" % (life_y), "p3": age_txt}
		)
	else:
		var lines: Array = Array(rp.get("lines", []))
		summary.text = str(lines[0]) if not lines.is_empty() else str(rp.get("reason", _t("ui.centre.unavailable")))
	col.add_child(summary)
	TooltipLayer.set_tip(
		panel,
		{
			"id": "focus_retreat_preview",
			"title": _t("ui.map.retreat_until_ripe"),
			"fact": _t("ui.focus.season_s_y", {"p0": seasons_n, "p1": "%.2f" % (life_y)}),
			"summary": summary.text
		}
	)
	parent.add_child(panel)


static func _should_show_seclusion_details(o: Dictionary) -> bool:
	var oid: String = str(o.get("id", ""))
	if oid == TurnController.FOCUS_CLOSED_DOOR or oid == TurnController.FOCUS_RETREAT_UNTIL_RIPE:
		return (
			(o.get("expected_gain") is Dictionary and not (o.get("expected_gain") as Dictionary).is_empty())
			or (o.get("projected_upkeep") is Dictionary and not (o.get("projected_upkeep") as Dictionary).is_empty())
			or (o.get("cost") is Dictionary and not (o.get("cost") as Dictionary).is_empty())
			or (o.get("threatened_quests") is Array and not (o.get("threatened_quests") as Array).is_empty())
			or (o.get("retreat_wake_prefs") is Dictionary and not (o.get("retreat_wake_prefs") as Dictionary).is_empty())
		)
	var tq_v: Variant = o.get("threatened_quests", null)
	if tq_v is Array and not (tq_v as Array).is_empty():
		return true
	var eg_v: Variant = o.get("expected_gain", null)
	if eg_v is Dictionary and Array((eg_v as Dictionary).get("threatened_quests", [])).size() > 0:
		return true
	return false


## Renders live Seclusion details: gross vs retained Tu Vi through expected bottleneck stop,
## 6-stream Projected Upkeep breakdown, Threatened Quest Deadlines, and interactive wake preferences.
func _build_seclusion_details_block(o: Dictionary, parent: Control, card_enabled: bool) -> Control:
	var box := _UI.vbox(parent, 5, "SeclusionDetailsBox", true)
	var oid: String = str(o.get("id", ""))
	var eg: Dictionary = Dictionary(o.get("expected_gain", {})) if o.get("expected_gain") is Dictionary else {}
	var cost_d: Dictionary = Dictionary(o.get("cost", {})) if o.get("cost") is Dictionary else {}
	var upkeep: Dictionary = (
		Dictionary(o.get("projected_upkeep", {}))
		if (o.get("projected_upkeep") is Dictionary and not (o.get("projected_upkeep") as Dictionary).is_empty())
		else Dictionary(cost_d.get("upkeep_breakdown", {}))
	)
	var tq_raw: Array = []
	if o.get("threatened_quests") is Array and not (o.get("threatened_quests") as Array).is_empty():
		tq_raw = Array(o.get("threatened_quests", []))
	elif eg.get("threatened_quests") is Array:
		tq_raw = Array(eg.get("threatened_quests", []))

	# 1. Gross vs Retained Tu Vi progress line (ClosedDoor).
	if oid == TurnController.FOCUS_CLOSED_DOOR and not eg.is_empty():
		var gross_v: float = float(eg.get("gross_tu_vi", eg.get("min", 0.0)))
		var ret_v: float = float(eg.get("retained_tu_vi", eg.get("min", 0.0)))
		var disc_v: float = float(eg.get("discarded_tu_vi", maxf(0.0, gross_v - ret_v)))
		var stop_s: int = int(eg.get("expected_stop_seasons", eg.get("seasons", 0)))
		var plan_s: int = int(eg.get("planned_seasons", eg.get("seasons", 0)))
		var stops_bn: bool = bool(eg.get("stops_at_bottleneck", false))
		var prog_panel := _UI.panel(
			box, Illustrated.box(Color("#EDE3C7"), Color(Illustrated.BRASS_DIM, 0.78), 1, 5.0, 2), "SeclusionProgressBox"
		)
		var prog_row := _UI.hbox(prog_panel, 5, "SeclusionProgressRow", true)
		prog_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tv_tex: Texture2D = UiSymbols.tex("tu_vi")
		if tv_tex != null:
			var tv_ic := _UI.tex_rect(prog_row, tv_tex, Vector2(15, 15))
			tv_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tv_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ret_s: String = _fmt_qty(ret_v)
		var gross_s: String = _fmt_qty(gross_v)
		var prog_txt: String = ""
		if stops_bn and disc_v > 0.05:
			prog_txt = _tf(
				"ui.focus.seclusion_progress_bottleneck_overflow",
				"Retained +{retained} Tu Vi (Gross +{gross}, expected bottleneck stop at {stop}s, {overflow} overflow)",
				{"retained": ret_s, "gross": gross_s, "stop": stop_s, "overflow": _fmt_qty(disc_v)}
			)
		elif stops_bn:
			prog_txt = _tf(
				"ui.focus.seclusion_progress_bottleneck",
				"Retained +{retained} Tu Vi (Gross +{gross}, expected bottleneck stop at {stop}s)",
				{"retained": ret_s, "gross": gross_s, "stop": stop_s}
			)
		else:
			prog_txt = _tf(
				"ui.focus.seclusion_progress_full",
				"Retained +{retained} Tu Vi (Gross +{gross} across {seasons} seasons)",
				{"retained": ret_s, "gross": gross_s, "seasons": maxi(1, plan_s)}
			)
		var prog_lbl := _UI.wlbl(prog_row, prog_txt, 12, TONE_JADE if ret_v > 0.0 else TONE_INK, &"", "SeclusionProgressLabel", true)
		prog_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 2. 6-Stream Projected Upkeep projection (explicitly labeled Projected Upkeep, never Cost).
	var total_upkeep: int = int(upkeep.get("total", cost_d.get("linh_thach", 0)))
	var shortfall_lt: int = int(eg.get("upkeep_shortfall", 0))
	if oid in [TurnController.FOCUS_CLOSED_DOOR, TurnController.FOCUS_RETREAT_UNTIL_RIPE] and (not upkeep.is_empty() or total_upkeep > 0):
		var up_panel := _UI.panel(
			box,
			Illustrated.box(
				AMBER_WARN_BG if shortfall_lt > 0 else Color("#EDE3C7"),
				TONE_CINNABAR if shortfall_lt > 0 else Color(Illustrated.BRASS_DIM, 0.78),
				1,
				5.0,
				2
			),
			"SeclusionUpkeepBox"
		)
		var up_col := _UI.vbox(up_panel, 3, "SeclusionUpkeepCol", true)
		var up_hdr := _UI.hbox(up_col, 5, "SeclusionUpkeepHeader", true)
		up_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lt_tex: Texture2D = UiSymbols.tex("linh_thach")
		if lt_tex != null:
			var lt_ic := _UI.tex_rect(up_hdr, lt_tex, Vector2(15, 15))
			lt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lt_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var total_str: String = HudReadouts.stones_text(float(total_upkeep), _loc())
		var hdr_txt: String = _tf(
			"ui.focus.projected_upkeep_header",
			"Projected Upkeep: {total} LT",
			{"total": total_str}
		)
		if shortfall_lt > 0:
			hdr_txt += " · " + _tf(
				"ui.focus.upkeep_shortfall_inline",
				"Shortfall {shortfall} LT",
				{"shortfall": HudReadouts.stones_text(float(shortfall_lt), _loc())}
			)
		var up_title := _UI.wlbl(
			up_hdr, hdr_txt, 12, TONE_CINNABAR if shortfall_lt > 0 else TONE_GILT, &"RowLabel", "SeclusionUpkeepTitle", true
		)
		up_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Break out all 6 upkeep streams cleanly (Residence, Abode, Works/GP, Formations, Beasts, Colonies).
		var col_lt: int = int(upkeep.get("colonies", 0))
		var beasts_raw: int = int(upkeep.get("beasts", 0))
		var beasts_only: int = maxi(0, beasts_raw - col_lt) if upkeep.has("colonies") else beasts_raw
		var stream_specs: Array = [
			["ui.focus.upkeep_stream.residence", "Residence", int(upkeep.get("residence", 0))],
			["ui.focus.upkeep_stream.abode", "Abode", int(upkeep.get("abode", 0))],
			["ui.focus.upkeep_stream.works", "Works & GP", int(upkeep.get("works", 0))],
			["ui.focus.upkeep_stream.formations", "Formations", int(upkeep.get("formations", 0))],
			["ui.focus.upkeep_stream.beasts", "Beasts", beasts_only],
			["ui.focus.upkeep_stream.colonies", "Colonies", col_lt],
		]
		var stream_parts: PackedStringArray = PackedStringArray()
		for sp in stream_specs:
			var sv: int = int(sp[2])
			var slbl: String = _tf(str(sp[0]), str(sp[1]))
			stream_parts.append("%s %s" % [slbl, HudReadouts.stones_text(float(sv), _loc())])
		var streams_lbl := _UI.wlbl(
			up_col, " · ".join(stream_parts), 11, Color(TONE_INK, 0.86), &"", "SeclusionUpkeepStreams", true
		)
		streams_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 3. Threatened Quest Deadlines warning box.
	if not tq_raw.is_empty():
		var tq_panel := _UI.panel(
			box, Illustrated.box(AMBER_WARN_BG, AMBER_WARN_BORDER, 1, 5.0, 2), "SeclusionThreatenedQuestsBox"
		)
		var tq_col := _UI.vbox(tq_panel, 2, "ThreatenedQuestsCol", true)
		var tq_hdr := _UI.hbox(tq_col, 5, "ThreatenedQuestsHeader", true)
		tq_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var w_tex: Texture2D = UiSymbols.tex("status_warn")
		if w_tex != null:
			var w_ic := _UI.tex_rect(tq_hdr, w_tex, Vector2(15, 15))
			w_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			w_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(
			tq_hdr,
			_tf(
				"ui.focus.threatened_quests_heading",
				"Threatened Quest Deadlines ({n})",
				{"n": tq_raw.size()}
			),
			12,
			TONE_CINNABAR,
			&"RowLabel",
			"ThreatenedQuestsTitle",
			true
		)
		for raw_q in tq_raw:
			if not (raw_q is Dictionary):
				continue
			var qd: Dictionary = raw_q as Dictionary
			var qname: String = str(qd.get("name", qd.get("id", "")))
			var s_left: int = int(qd.get("seasons_left", 0))
			var exp_now: bool = bool(qd.get("expires_during_run", qd.get("expires_during_action", false)))
			var q_line: String = _tf(
				"ui.focus.threatened_quest_item_expires" if exp_now else "ui.focus.threatened_quest_item_slack",
				"{name} ({seasons}s left — expires during retreat)" if exp_now else "{name} ({seasons}s left — tight slack)",
				{"name": qname, "seasons": s_left}
			)
			_UI.wlbl(tq_col, "• " + q_line, 11, AMBER_WARN_INK, &"", "", true)

	# 4. Interactive Retreat Wake Preferences checkboxes.
	if o.get("retreat_wake_prefs") is Dictionary and not (o.get("retreat_wake_prefs") as Dictionary).is_empty():
		var wake_prefs: Dictionary = Dictionary(o.get("retreat_wake_prefs", {}))
		var wake_panel := _UI.panel(
			box, Illustrated.box(Color("#EDE3C7"), Color(Illustrated.BRASS_DIM, 0.72), 1, 5.0, 2), "SeclusionWakePrefsBox"
		)
		var wake_col := _UI.vbox(wake_panel, 3, "WakePrefsCol", true)
		_UI.lbl(
			wake_col,
			_tf("ui.focus.wake_prefs_heading", "Wake & Pause Conditions"),
			11,
			TONE_GILT,
			false,
			&"RowLabel",
			"WakePrefsHeader"
		)
		var wake_flow := _UI.hflow(wake_col, 8, 2, "WakePrefsFlow")
		wake_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for spec in RETREAT_WAKE_PREF_SPECS:
			var pkey: String = str(spec[0])
			var plbl: String = _tf(str(spec[1]), str(spec[2]))
			var cb := CheckBox.new()
			cb.name = "WakePref_" + pkey
			cb.text = plbl
			cb.button_pressed = bool(wake_prefs.get(pkey, false))
			cb.disabled = not card_enabled
			_UI.ctl(cb, {"fs": 11, "fc": TONE_INK})
			cb.add_theme_color_override(&"font_hover_color", TONE_INK)
			cb.add_theme_color_override(&"font_pressed_color", TONE_INK)
			cb.add_theme_color_override(&"font_hover_pressed_color", TONE_INK)
			cb.add_theme_color_override(&"font_focus_color", TONE_INK)
			cb.add_theme_color_override(&"font_disabled_color", RosewoodTheme.DISABLED_PAPER_INK)
			cb.accessibility_name = plbl
			cb.toggled.connect(func(on: bool): retreat_wake_pref_toggled.emit(pkey, on))
			wake_flow.add_child(cb)
		_UI.wlbl(
			wake_col,
			_tf(
				"ui.focus.wake_prefs_always_note",
				"Bottleneck stops and companion alerts always pause seclusion automatically."
			),
			11,
			Color(TONE_INK, 0.76),
			&"",
			"WakePrefsAlwaysNote",
			true
		)
	return box


## Renders opt-in (`OFF` default) `suc_dia` / `an_than` Travel utility talisman toggles, live route time/hazard
## preview (`suc_dia` applied first, then `an_than`), Teleport Array refusal, and amber `[!]` cap-truncation warnings.
func _build_travel_talismans_block(tt: Dictionary, parent: Control, card_enabled: bool) -> void:
	var box := _UI.vbox(parent, 4, "TravelTalismansBox", true)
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
		"an_than": bool(tt.get("an_than_on", false)) and held_at > 0
	}
	var hdr_row := _UI.hbox(box, 5, "TravelTalismansHeader", true)
	hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tal_sym: Texture2D = UiSymbols.tex("sym_talisman")
	if tal_sym != null:
		var tic := _UI.tex_rect(hdr_row, tal_sym, Vector2(14, 14))
		tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(hdr_row, _t("ui.focus.travel_utility_talismans_opt_in_default_off"), 11, null, false, &"RowLabel")
	var toggle_row := _UI.hflow(box, 8, 4, "TravelTalismanToggles")
	var pills_row := _UI.hflow(null, 6, 4, "TravelPreviewPills")
	pills_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pills_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var preview_row := _UI.hbox(null, 5, "TravelPreviewRow", true)
	preview_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var trv_sym: Texture2D = UiSymbols.tex("sym_travel")
	if trv_sym != null:
		var trvic := _UI.tex_rect(preview_row, trv_sym, Vector2(15, 15))
		trvic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		trvic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var preview_lbl := _UI.wlbl(preview_row, "", 12, TONE_INK, &"", "TravelTalismanPreview", true)
	var warn_tex: Texture2D = UiSymbols.tex("status_warn")
	var warn_sd := _UI.panel(
		null, Illustrated.box(AMBER_WARN_BG, AMBER_WARN_BORDER, 1, 5.0, 2), "TravelCapWarn_suc_dia"
	)
	var warn_sd_row := _UI.hbox(warn_sd, 5, "", true)
	warn_sd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if warn_tex != null:
		var wic1 := _UI.tex_rect(warn_sd_row, warn_tex, Vector2(15, 15))
		wic1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wic1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		warn_sd_row,
		_strip_warn_prefix(
			_t(
				"ui.focus.cap_truncation_route_seasons_exceeds_the_sea",
				{"p0": "%.1f" % (base_seasons), "p1": "%.1f" % (sd_cap_seasons)}
			)
		),
		11,
		AMBER_WARN_INK,
		&"",
		"",
		true
	)
	var warn_at := _UI.panel(
		null, Illustrated.box(AMBER_WARN_BG, AMBER_WARN_BORDER, 1, 5.0, 2), "TravelCapWarn_an_than"
	)
	var warn_at_row := _UI.hbox(warn_at, 5, "", true)
	warn_at_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if warn_tex != null:
		var wic2 := _UI.tex_rect(warn_at_row, warn_tex, Vector2(15, 15))
		wic2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wic2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var warn_at_lbl := _UI.wlbl(warn_at_row, "", 11, AMBER_WARN_INK, &"", "", true)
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
		var both_on: bool = bool(state.suc_dia) and bool(state.an_than)
		var order_note: String = (
			(" · " + _t("ui.focus.applied_in_order_suc_ia_phu_first_then_an_th"))
			if both_on
			else ""
		)
		preview_lbl.text = _t(
			"ui.focus.route_preview_seasons_stretches_hazard",
			{"p0": "%.2f" % (eff_seasons), "p1": eff_stretches, "p2": "%.0f" % (eff_hazard), "p3": order_note}
		)
		preview_row.visible = both_on
		_UI.clear(pills_row)
		var shortened: bool = bool(state.suc_dia) and eff_seasons < base_seasons - 1e-4
		var dur_txt: String = (
			("%.1f → %.2f seasons (%d stretches)" % [base_seasons, eff_seasons, eff_stretches])
			if shortened
			else ("%.2f seasons (%d stretches)" % [eff_seasons, eff_stretches])
		)
		_UI.icon_pill(
			pills_row,
			"sym_time",
			dur_txt,
			Color("#D3DFCE") if shortened else Color("#E4CE9C"),
			Color("#4E7D5E", 0.78) if shortened else Color(Illustrated.BRASS_DIM, 0.78),
			TONE_JADE if shortened else TONE_GILT,
			12,
			15,
			"TravelDurationPill"
		)
		var calmed: bool = bool(state.an_than) and eff_hazard < base_hazard - 1e-4
		var haz_txt: String = (
			("Hazard %.0f%% → %.0f%%" % [base_hazard, eff_hazard]) if calmed else ("Hazard %.0f%%" % eff_hazard)
		)
		var haz_bg: Color = Color("#D3DFCE")
		var haz_bd: Color = Color("#4E7D5E", 0.78)
		var haz_fg: Color = TONE_JADE
		var haz_sym: String = "status_shield"
		if eff_hazard >= 35.0:
			haz_bg = Color("#E6C5BC")
			haz_bd = Color(TONE_CINNABAR, 0.65)
			haz_fg = TONE_CINNABAR
			haz_sym = "status_warn"
		elif eff_hazard >= 15.0:
			haz_bg = AMBER_WARN_BG
			haz_bd = AMBER_WARN_BORDER
			haz_fg = AMBER_WARN_INK
			haz_sym = "status_warn"
		_UI.icon_pill(pills_row, haz_sym, haz_txt, haz_bg, haz_bd, haz_fg, 12, 15, "TravelHazardPill")
		warn_sd.visible = bool(state.suc_dia) and base_seasons > sd_cap_seasons + 1e-6
		warn_at.visible = bool(state.an_than) and eff_stretches > at_cap_stretches
		warn_at_lbl.text = _strip_warn_prefix(
			_t(
				"ui.focus.cap_truncation_stretches_exceed_the_stretch",
				{"p0": eff_stretches, "p1": at_cap_stretches, "p2": at_cap_stretches}
			)
		)
	var sd_btn := CheckButton.new()
	sd_btn.name = "TravelToggle_suc_dia"
	sd_btn.text = _t("ui.focus.suc_ia_phu", {"p0": held_sd})
	sd_btn.button_pressed = bool(state.suc_dia)
	sd_btn.disabled = (not card_enabled) or locked_ev or is_tp or held_sd <= 0
	_UI.ctl(sd_btn, {"fs": 12, "fc": Illustrated.BONE})
	sd_btn.add_theme_color_override(&"font_pressed_color", Color("#F4E5C0"))
	sd_btn.add_theme_color_override(&"font_hover_color", Color("#F4E5C0"))
	sd_btn.add_theme_color_override(&"font_hover_pressed_color", Color("#F4E5C0"))
	sd_btn.add_theme_color_override(&"font_disabled_color", Color(Illustrated.BONE, 0.50))
	var sd_reason: String = (
		_t("ui.char.locked_while_an_event_waits_look_only_lock")
		if locked_ev
		else (
			_t("ui.focus.disabled_on_teleport_arrays_instant_transit")
			if is_tp
			else (
				_t("ui.focus.none_held")
				if held_sd <= 0
				else _t("ui.focus.shortens_overland_travel_time_applied_before", {"p0": "%.1f" % (sd_cap_seasons)})
			)
		)
	)
	TooltipLayer.set_tip(
		sd_btn,
		{
			"title": _t("ui.focus.suc_ia_phu_earth_shrinking"),
			"fact": _t("ui.map.opt_in_default_off_owned", {"p0": held_sd}),
			"summary": sd_reason
		}
	)
	sd_btn.accessibility_name = "%s: %s" % [sd_btn.text, sd_reason]
	sd_btn.toggled.connect(
		func(on: bool):
			state.suc_dia = on
			refresh_preview.call()
			utility_talisman_toggled.emit("suc_dia", on)
	)
	toggle_row.add_child(
		_wrap_talisman_toggle(
			"suc_dia", "res://assets/icons/items/talisman_suc_dia.png", sd_btn, not sd_btn.disabled
		)
	)
	var at_btn := CheckButton.new()
	at_btn.name = "TravelToggle_an_than"
	at_btn.text = _t("ui.focus.an_than_phu", {"p0": held_at})
	at_btn.button_pressed = bool(state.an_than)
	at_btn.disabled = (not card_enabled) or locked_ev or held_at <= 0
	_UI.ctl(at_btn, {"fs": 12, "fc": Illustrated.BONE})
	at_btn.add_theme_color_override(&"font_pressed_color", Color("#F4E5C0"))
	at_btn.add_theme_color_override(&"font_hover_color", Color("#F4E5C0"))
	at_btn.add_theme_color_override(&"font_hover_pressed_color", Color("#F4E5C0"))
	at_btn.add_theme_color_override(&"font_disabled_color", Color(Illustrated.BONE, 0.50))
	var at_reason: String = (
		_t("ui.char.locked_while_an_event_waits_look_only_lock")
		if locked_ev
		else (
			_t("ui.focus.none_held")
			if held_at <= 0
			else _t("ui.focus.reduces_road_hazard_across_up_to_stretches_a", {"p0": at_cap_stretches})
		)
	)
	TooltipLayer.set_tip(
		at_btn,
		{
			"title": _t("ui.focus.an_than_phu_calming_road"),
			"fact": _t("ui.map.opt_in_default_off_owned", {"p0": held_at}),
			"summary": at_reason
		}
	)
	at_btn.accessibility_name = "%s: %s" % [at_btn.text, at_reason]
	at_btn.toggled.connect(
		func(on: bool):
			state.an_than = on
			refresh_preview.call()
			utility_talisman_toggled.emit("an_than", on)
	)
	toggle_row.add_child(
		_wrap_talisman_toggle(
			"an_than", "res://assets/icons/items/talisman_an_than.png", at_btn, not at_btn.disabled
		)
	)
	box.add_child(pills_row)
	box.add_child(preview_row)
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
		sb.border_color = ACTIVE_BORDER  # #C9A25A 2px antique-brass border
		sb.set_border_width_all(2)
		sb.content_margin_left = sel_pad_x
		sb.content_margin_right = sel_pad_x
		sb.content_margin_top = sel_pad_y
		sb.content_margin_bottom = sel_pad_y
	else:
		sb.bg_color = CARD_HOVER_BG if is_hovered else CARD_BG
		sb.border_color = CARD_BORDER  # #7A5C38 1px sepia hairline
		sb.set_border_width_all(1)
		sb.content_margin_left = pad_x
		sb.content_margin_right = pad_x
		sb.content_margin_top = pad_y
		sb.content_margin_bottom = pad_y
	card.add_theme_stylebox_override(&"panel", sb)
	if enabled:
		btn.text = _t("ui.focus.selected") if is_selected else _t("ui.focus.select")


func _focus_now(c: Control) -> void:
	_UI.focus_now(c)


func _on_viewport_resized() -> void:
	if visible:
		fit_height()


static func _make_current_badge(loc_override: Loc = null) -> PanelContainer:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var pill := _UI.panel(null, null, "CurrentBadge")
	_UI.ctl(pill, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var sb := _UI.sb(CURRENT_BADGE_BG, ACTIVE_BORDER, 1, 3, 8.0, 2.0)
	pill.add_theme_stylebox_override(&"panel", sb)
	var lbl := _UI.lbl(
		pill,
		l.t("ui.focus.current") if l != null else "Current",
		12,
		CURRENT_BADGE_TEXT,
		false,
		&"RowLabel",
		"CurrentBadgeLabel"
	)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pill


static func _make_delta_chip(
	index: int, text: String, tone: String, enabled: bool, icon_override: String = ""
) -> PanelContainer:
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
	var sym_id: String = icon_override if icon_override != "" else _delta_fallback_symbol(text, tone)
	if sym_id == "sym_tu_vi":
		sym_id = "tu_vi"
	var has_icon: bool = sym_id != "" and UiSymbols.tex(sym_id) != null
	var display_text: String = _strip_risk_glyph_prefix(text) if has_icon else text.strip_edges()
	var pill: PanelContainer = _UI.icon_pill(
		null,
		sym_id if has_icon else "",
		display_text,
		bg,
		edge,
		fg,
		12,
		14,
		"DeltaChip_%d" % index
	)
	if not enabled:
		for ch in pill.find_children("*", "TextureRect", true, false):
			(ch as TextureRect).modulate = Color(1.0, 1.0, 1.0, 0.55)
	for ch in pill.find_children("*", "Label", true, false):
		var lbl := ch as Label
		lbl.name = "DeltaLabel"
		lbl.theme_type_variation = &"RowLabel"
		break
	pill.accessibility_name = display_text
	return pill


static func _make_header_banner_sb(compact: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = _UI.sb(
		Color("#24150E"),
		Illustrated.BRASS,
		1,
		3,
		10.0,
		4.0 if compact else 6.0,
		2,
		Color(0.05, 0.03, 0.02, 0.35)
	)
	sb.border_width_bottom = 2
	return sb


static func _focus_symbol_id(option_id: String) -> String:
	var raw: String = option_id.strip_edges().to_lower()
	var head: String = raw.get_slice(":", 0)
	if head == "cultivate" or head == "closed_door" or head == "retreat_until_ripe" or raw.contains("cultivat") or raw.contains("retreat") or raw.contains("seclusion"):
		return "cultivation"
	if head == "explore" or raw.contains("explore") or raw.contains("delve"):
		return "bubble_explore"
	if head == "sect" or head.begins_with("sect_") or raw.contains("sect"):
		return "bubble_sect"
	if head == "travel" or raw.begins_with("travel"):
		return "sym_travel"
	if head == "rest" or raw.contains("rest") or raw.contains("recover") or raw.contains("heal"):
		return "lifespan"
	if head == "work" or raw.contains("work") or raw.contains("labor") or raw.contains("market"):
		return "bubble_work"
	if head == "alchemy" or head == "brew" or raw.contains("alchemy") or raw.contains("brew"):
		return "sym_alchemy"
	if head == "forge" or head == "refine" or raw.contains("forge") or raw.contains("refine"):
		return "sym_forge"
	if head == "talisman" or raw.contains("talisman") or raw.contains("seal"):
		return "sym_talisman"
	if head == "mission" or head == "quest" or raw.contains("mission") or raw.contains("quest") or raw.contains("bounty"):
		return "win_quests"
	return "status_star"


static func _wrap_talisman_toggle(
	slug: String, icon_path: String, toggle_btn: CheckButton, enabled: bool
) -> HBoxContainer:
	var row := _UI.hbox(null, 5, "TravelToggleWrap_" + slug)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tex: Texture2D = Illustrated.tex(icon_path)
	if tex == null:
		tex = UiSymbols.tex("sym_talisman")
	if tex != null:
		var frame := _UI.panel(
			row,
			_UI.sb(Color("#1A0F0A"), Illustrated.BRASS if enabled else Illustrated.BRASS_DIM, 1, 3, 1.0, 1.0),
			"TravelIconFrame_" + slug
		)
		frame.custom_minimum_size = Vector2(24, 24)
		frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.focus_mode = Control.FOCUS_NONE
		var ic := _UI.tex_rect(
			frame, tex, Vector2(22, 22), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "TravelIcon_" + slug
		)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not enabled:
			ic.modulate = Color(1.0, 1.0, 1.0, 0.50)
	row.add_child(toggle_btn)
	return row


static func _strip_risk_glyph_prefix(raw: String) -> String:
	var s: String = raw.strip_edges()
	var changed: bool = true
	while changed:
		changed = false
		for glyph in ["◇", "◆", "▲", "△", "○", "●", "✗", String.chr(0x2715), String.chr(0x26A0), "[!]"]:
			if s.begins_with(glyph):
				s = s.substr(glyph.length()).strip_edges()
				changed = true
	return s


static func _delta_fallback_symbol(text: String, tone: String) -> String:
	var low: String = _strip_risk_glyph_prefix(text).to_lower()
	if low.contains("tu vi") or low.contains("cultivat") or low.contains("breakthrough"):
		return "tu_vi"
	if low.contains("linh thạch") or low.contains("stone") or low.contains(" lt"):
		return "linh_thach"
	if low.contains("contribution") or low.contains("công hiến") or low.contains("sect"):
		return "sect_contrib"
	if low.contains("lifespan") or low.contains("thọ") or low.contains(" y ") or low.ends_with(" y") or low.ends_with("y life"):
		return "lifespan"
	if low.contains("journey") or low.contains("hành trình") or low.contains("road"):
		return "status_warn" if (low.contains("risk") or low.contains("hazard") or low.contains("nguy")) else "sym_travel"
	if low.contains("season") or low.contains("mùa") or low.contains("year") or low.contains("năm") or low.contains(" yr"):
		return "sym_time"
	if low.contains("safe") or low.contains("an toàn") or low.contains("low risk"):
		return "status_shield"
	if low.contains("risk") or low.contains("hazard") or low.contains("danger") or low.contains("nguy") or low.contains("hiểm") or low.contains("can kill"):
		return "status_warn"
	if low.contains("herb") or low.contains("discovery") or low.contains("khám phá") or low.contains("dược"):
		return "sym_herb"
	match tone:
		"cinnabar":
			return "status_warn"
		"gilt":
			return "sym_time"
		"jade":
			return "sym_positive_up"
	return ""


static func _strip_warn_prefix(raw: String) -> String:
	var s: String = raw.strip_edges()
	var warn_chr: String = String.chr(0x26A0)
	while s.begins_with("[!]") or s.begins_with(warn_chr):
		if s.begins_with("[!]"):
			s = s.trim_prefix("[!]").strip_edges()
		elif s.begins_with(warn_chr):
			s = s.trim_prefix(warn_chr).strip_edges()
	return s


static func _fmt_qty(v: float) -> String:
	if absf(v - roundf(v)) < 0.05:
		return "%d" % roundi(v)
	return "%.1f" % v


static func _collect_option_sources(o: Dictionary) -> Array:
	var srcs: Array = [o]
	for k in ["preview", "travel_talismans", "retreat_preview", "detail"]:
		var sub: Variant = o.get(k, null)
		if sub is Dictionary and not (sub as Dictionary).is_empty():
			srcs.append(sub as Dictionary)
	return srcs


static func _collect_option_text(o: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for k in ["label", "note", "summary", "detail", "yield", "gain", "duration", "risk"]:
		var v: Variant = o.get(k, null)
		if v is String and str(v).strip_edges() != "":
			parts.append(str(v))
	return " | ".join(parts)


static func _extract_years_from_option(o: Dictionary) -> int:
	for src in _collect_option_sources(o):
		var d: Dictionary = src as Dictionary
		for yk in ["years", "closed_door_years", "duration_years"]:
			if d.has(yk) and int(d.get(yk, 0)) > 0:
				return int(d.get(yk, 0))
	var re := RegEx.new()
	re.compile("(?i)(\\d+)\\s*(?:yr|yrs|year|years|năm)\\b")
	var m: RegExMatch = re.search(_collect_option_text(o))
	if m != null:
		return int(m.get_string(1))
	return 0


static func _extract_seasons_from_option(o: Dictionary) -> float:
	for src in _collect_option_sources(o):
		var d: Dictionary = src as Dictionary
		for sk in ["seasons_spent", "base_seasons", "travel_seasons", "seasons", "duration_seasons"]:
			var raw: Variant = d.get(sk, null)
			if raw is int or raw is float:
				if float(raw) > 0.0:
					return float(raw)
	var blob: String = _collect_option_text(o)
	var re := RegEx.new()
	re.compile("(?i)(\\d+(?:\\.\\d+)?)\\s*(?:season|seasons|mùa)\\b")
	var m: RegExMatch = re.search(blob)
	if m != null:
		var fv: float = float(m.get_string(1))
		if fv > 0.0:
			return fv
	var low: String = blob.to_lower()
	if low.contains("two seasons"):
		return 2.0
	if low.contains("one season") or low.contains("for a season"):
		return 1.0
	return 0.0


static func _extract_hazard_pct_from_option(o: Dictionary) -> float:
	for src in _collect_option_sources(o):
		var d: Dictionary = src as Dictionary
		for hk in ["base_hazard_pct", "travel_hazard_pct", "hazard_pct", "risk_pct"]:
			if d.has(hk) and float(d.get(hk, -1.0)) >= 0.0:
				return float(d.get(hk, -1.0))
	var re := RegEx.new()
	re.compile("(?i)(?:hazard\\s*(\\d+(?:\\.\\d+)?)%|(\\d+(?:\\.\\d+)?)%\\s*hazard)")
	var m: RegExMatch = re.search(_collect_option_text(o))
	if m != null:
		var s: String = m.get_string(1) if m.get_string(1) != "" else m.get_string(2)
		if s != "":
			return float(s)
	return -1.0


static func _extract_cultivate_gain_text(o: Dictionary) -> String:
	for src in _collect_option_sources(o):
		var d: Dictionary = src as Dictionary
		for pct_key in ["tu_vi_pct", "gain_pct", "cultivation_pct"]:
			if d.has(pct_key) and float(d.get(pct_key, 0.0)) > 0.0:
				return "+%.0f%% Tu vi" % float(d.get(pct_key, 0.0))
		for rate_key in ["tu_vi_gain", "cultivation_gain", "tu_vi_per_season", "cultivation_rate", "tu_vi_rate", "rate"]:
			if d.has(rate_key) and float(d.get(rate_key, 0.0)) > 0.0:
				var rv: float = float(d.get(rate_key, 0.0))
				return ("+%.1f Tu vi/season" % rv) if rv >= 10.0 else ("+%.2f Tu vi/season" % rv)
		for y_key in ["yield_pct", "focus_yield_pct"]:
			if d.has(y_key) and float(d.get(y_key, 0.0)) > 0.0:
				return "%.0f%% Tu vi yield" % float(d.get(y_key, 0.0))
	var blob: String = _collect_option_text(o)
	var re_tv := RegEx.new()
	re_tv.compile("(?i)([+]\\d+(?:\\.\\d+)?%?)\\s*tu\\s*vi")
	var mtv: RegExMatch = re_tv.search(blob)
	if mtv != null:
		return "%s Tu vi" % mtv.get_string(1)
	var re_y := RegEx.new()
	re_y.compile("(?i)(\\d+)%\\s*yield")
	var my: RegExMatch = re_y.search(blob)
	if my != null:
		return "%s%% Tu vi yield" % my.get_string(1)
	return ""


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
					out.append(
						{"text": txt, "tone": str(d.get("tone", _infer_tone(txt))), "icon": str(d.get("icon", ""))}
					)
			else:
				var s: String = str(raw).strip_edges()
				if s != "":
					out.append({"text": s, "tone": _infer_tone(s)})
		if not out.is_empty():
			return out
	var has_gain_chip: bool = false
	var has_time_chip: bool = false
	var has_risk_chip: bool = false
	var has_upkeep_chip: bool = false
	var eg_live: Dictionary = Dictionary(o.get("expected_gain", {})) if o.get("expected_gain") is Dictionary else {}
	var cost_live: Dictionary = Dictionary(o.get("cost", {})) if o.get("cost") is Dictionary else {}
	var tq_live: Array = (
		Array(o.get("threatened_quests", []))
		if (o.get("threatened_quests") is Array and not (o.get("threatened_quests") as Array).is_empty())
		else (Array(eg_live.get("threatened_quests", [])) if eg_live.get("threatened_quests") is Array else [])
	)
	var opt_id_live: String = str(o.get("id", ""))
	if enabled and not eg_live.is_empty():
		if opt_id_live == TurnController.FOCUS_CLOSED_DOOR:
			var ret_tv: float = float(eg_live.get("retained_tu_vi", eg_live.get("min", 0.0)))
			var gross_tv: float = float(eg_live.get("gross_tu_vi", ret_tv))
			if ret_tv > 0.0 or gross_tv > 0.0:
				var tv_txt: String = (
					_tf_loc(
						l,
						"ui.focus.tu_vi_retained_vs_gross",
						"Retained +{retained} / Gross +{gross} Tu Vi",
						{"retained": _fmt_qty(ret_tv), "gross": _fmt_qty(gross_tv)}
					)
					if (bool(eg_live.get("stops_at_bottleneck", false)) and gross_tv > ret_tv + 0.05)
					else _tf_loc(l, "ui.focus.tu_vi_gain_plain", "+{val} Tu Vi", {"val": _fmt_qty(ret_tv)})
				)
				out.append({"text": tv_txt, "tone": "jade", "icon": "tu_vi"})
				has_gain_chip = true
			if bool(eg_live.get("stops_at_bottleneck", false)) and int(eg_live.get("expected_stop_seasons", 0)) > 0:
				out.append(
					{
						"text": _tf_loc(
							l,
							"ui.focus.stops_bottleneck_seasons",
							"Stops ~{n}s (bottleneck)",
							{"n": int(eg_live.get("expected_stop_seasons", 0))}
						),
						"tone": "gilt",
						"icon": "sym_time",
					}
				)
		elif opt_id_live == TurnController.FOCUS_CULTIVATE and float(eg_live.get("min", 0.0)) > 0.0:
			out.append(
				{
					"text": _tf_loc(
						l,
						"ui.focus.tu_vi_per_season_plain",
						"+{val} Tu Vi/season",
						{"val": _fmt_qty(float(eg_live.get("min", 0.0)))}
					),
					"tone": "jade",
					"icon": "tu_vi",
				}
			)
			has_gain_chip = true
		elif opt_id_live in [TurnController.FOCUS_EXPLORE, TurnController.FOCUS_MISSION] and int(eg_live.get("linh_thach_max", 0)) > 0:
			var lt_lo: int = int(eg_live.get("linh_thach_min", 0))
			var lt_hi: int = int(eg_live.get("linh_thach_max", 0))
			var lt_txt: String = (
				("+%d–%d LT" % [lt_lo, lt_hi]) if lt_lo != lt_hi else ("+%d LT" % lt_hi)
			)
			out.append({"text": lt_txt, "tone": "jade", "icon": "linh_thach"})
			has_gain_chip = true
		elif opt_id_live.begins_with(TurnController.FOCUS_TRAVEL) and eg_live.has("journey_risk"):
			var jr_pct: float = clampf(float(eg_live.get("journey_risk", 0.0)) * 100.0, 0.0, 100.0)
			var jr_tone: String = "cinnabar" if jr_pct >= 35.0 else ("gilt" if jr_pct >= 15.0 else "jade")
			var jr_ic: String = "status_warn" if jr_pct >= 15.0 else "status_shield"
			out.append(
				{
					"text": _tf_loc(l, "ui.focus.ambush_risk_pct", "Ambush risk {pct}%", {"pct": roundi(jr_pct)}),
					"tone": jr_tone,
					"icon": jr_ic,
				}
			)
			has_risk_chip = true
	var proj_up_lt: int = int(
		Dictionary(o.get("projected_upkeep", {})).get("total", cost_live.get("linh_thach", 0))
	)
	if enabled and proj_up_lt > 0 and opt_id_live in [TurnController.FOCUS_CLOSED_DOOR, TurnController.FOCUS_RETREAT_UNTIL_RIPE]:
		var short_lt: int = int(eg_live.get("upkeep_shortfall", 0))
		out.append(
			{
				"text": _tf_loc(
					l,
					"ui.focus.projected_upkeep_lt",
					"Projected upkeep: {lt} LT",
					{"lt": HudReadouts.stones_text(float(proj_up_lt), l)}
				),
				"tone": "cinnabar" if short_lt > 0 else "gilt",
				"icon": "linh_thach",
			}
		)
		has_upkeep_chip = true
	if enabled and not tq_live.is_empty():
		out.append(
			{
				"text": _tf_loc(
					l,
					"ui.focus.threatened_quests_chip",
					"{n} threatened quest(s)",
					{"n": tq_live.size()}
				),
				"tone": "cinnabar",
				"icon": "status_warn",
			}
		)
	var _unused_up: bool = has_upkeep_chip
	for spec in [["gain", "jade"], ["yield", "jade"], ["seasons", "gilt"], ["duration", "gilt"], ["lifespan", "gilt"], ["risk", "cinnabar"]]:
		var k: String = spec[0]
		var raw_v: Variant = o.get(k, "")
		if raw_v is Dictionary or raw_v is Array:
			continue
		var val: String = str(raw_v).strip_edges()
		if val != "":
			if k == "seasons" and val.is_valid_float():
				var sv: float = float(val)
				val = "1 season" if absf(sv - 1.0) < 0.01 else ("%s seasons" % _fmt_qty(sv))
			var tone: String = _infer_tone(val, spec[1])
			out.append({"text": val, "tone": tone})
			if k in ["gain", "yield"]:
				has_gain_chip = true
			elif k in ["seasons", "duration"]:
				has_time_chip = true
			elif k == "risk":
				has_risk_chip = true
	var id: String = str(o.get("id", ""))
	var rb_key: String = str(o.get("risk_band", "")).strip_edges()
	var rb_chip: Dictionary = {}
	if rb_key != "":
		var rb: Dictionary = HudReadouts.format_risk_band(rb_key, l)
		var rb_clean: String = _strip_risk_glyph_prefix(str(rb.label))
		var rb_icon: String = "status_shield" if rb_key.to_lower() in ["none", "low"] else "status_warn"
		rb_chip = {"text": rb_clean, "tone": str(rb.tone), "icon": rb_icon}
		has_risk_chip = true
	var tr_key := func(key: String) -> String: return l.t(key) if l != null else key
	if enabled:
		if id == TurnController.FOCUS_CULTIVATE:
			if not has_gain_chip:
				var concrete_gain: String = _extract_cultivate_gain_text(o)
				if concrete_gain == "":
					concrete_gain = "100% Tu vi yield"
				out.push_front({"text": concrete_gain, "tone": "jade", "icon": "tu_vi"})
				has_gain_chip = true
			if not has_time_chip:
				var c_s: float = _extract_seasons_from_option(o)
				var c_dur: String = (
					tr_key.call("ui.focus.n_1_season")
					if (c_s <= 0.0 or absf(c_s - 1.0) < 0.01)
					else ("%s seasons" % _fmt_qty(c_s))
				)
				out.append({"text": c_dur, "tone": "gilt", "icon": "sym_time"})
				has_time_chip = true
			if not has_risk_chip:
				out.append({"text": tr_key.call("ui.focus.low_risk"), "tone": "ink", "icon": "status_shield"})
		elif id == TurnController.FOCUS_EXPLORE:
			if not has_gain_chip:
				out.append({"text": tr_key.call("ui.focus.discovery_herbs"), "tone": "jade", "icon": "sym_herb"})
			if not has_time_chip:
				out.append({"text": tr_key.call("ui.focus.n_1_season"), "tone": "gilt", "icon": "sym_time"})
			if not has_risk_chip:
				out.append({"text": tr_key.call("ui.focus.encounter_risk"), "tone": "cinnabar", "icon": "status_warn"})
		elif id == TurnController.FOCUS_MISSION:
			if not has_gain_chip:
				out.append({"text": tr_key.call("ui.focus.stones_contribution"), "tone": "jade", "icon": "linh_thach"})
			if not has_time_chip:
				out.append({"text": tr_key.call("ui.focus.n_1_season"), "tone": "gilt", "icon": "sym_time"})
			if not has_risk_chip:
				out.append({"text": tr_key.call("ui.focus.task_risk"), "tone": "cinnabar", "icon": "status_warn"})
		elif id.begins_with(TurnController.FOCUS_TRAVEL):
			var has_tt: bool = (
				o.get("travel_talismans") is Dictionary and not (o.get("travel_talismans") as Dictionary).is_empty()
			)
			if not has_time_chip and not has_tt:
				var tr_s: float = _extract_seasons_from_option(o)
				var tr_dur: String = (
					("1 season" if absf(tr_s - 1.0) < 0.01 else ("%s seasons" % _fmt_qty(tr_s)))
					if tr_s > 0.0
					else "1+ seasons"
				)
				out.append({"text": tr_dur, "tone": "gilt", "icon": "sym_time"})
				has_time_chip = true
			if not has_tt:
				var haz_p: float = _extract_hazard_pct_from_option(o)
				if haz_p >= 0.0:
					var haz_tone: String = "cinnabar" if haz_p >= 35.0 else ("gilt" if haz_p >= 15.0 else "jade")
					var haz_ic: String = "status_warn" if haz_p >= 15.0 else "status_shield"
					out.append({"text": "Hazard %.0f%%" % haz_p, "tone": haz_tone, "icon": haz_ic})
					has_risk_chip = true
					rb_chip = {}
			if out.is_empty():
				out.append({"text": tr_key.call("ui.focus.journey"), "tone": "gilt", "icon": "sym_travel"})
			if not has_risk_chip:
				out.append({"text": tr_key.call("ui.focus.road_risk"), "tone": "cinnabar", "icon": "status_warn"})
		elif id == TurnController.FOCUS_CLOSED_DOOR:
			var cd_yr: int = _extract_years_from_option(o)
			var cd_seasons: int = cd_yr * 4 if cd_yr > 0 else roundi(_extract_seasons_from_option(o))
			if not has_gain_chip:
				var cd_gain: String = _extract_cultivate_gain_text(o)
				if cd_gain == "":
					cd_gain = ("%d× Tu vi" % cd_seasons) if cd_seasons > 0 else "Seclusion Tu vi"
				out.append({"text": cd_gain, "tone": "jade", "icon": "tu_vi"})
			if not has_time_chip:
				var cd_dur: String = (
					("%d yr (%d seasons)" % [cd_yr, cd_seasons])
					if cd_yr > 0
					else (("%d seasons" % cd_seasons) if cd_seasons > 0 else "Multi-season")
				)
				out.append({"text": cd_dur, "tone": "gilt", "icon": "sym_time"})
			if cd_yr > 0:
				out.append({"text": "-%dy life" % cd_yr, "tone": "gilt", "icon": "lifespan"})
		elif id == TurnController.FOCUS_RETREAT_UNTIL_RIPE:
			var r_s: float = _extract_seasons_from_option(o)
			if not has_time_chip and r_s > 0.0:
				out.append({"text": "%s seasons" % _fmt_qty(r_s), "tone": "gilt", "icon": "sym_time"})
			if r_s > 0.0:
				out.append({"text": "-%.2fy life" % (r_s * 0.25), "tone": "gilt", "icon": "lifespan"})
		elif id in ["draw_talisman_open", "seal_phu_bao_open"]:
			if not has_time_chip:
				out.append({"text": tr_key.call("ui.focus.n_1_season"), "tone": "gilt", "icon": "sym_time"})
	if not rb_chip.is_empty() and (enabled or not out.is_empty()):
		out.append(rb_chip)
	return out


static func _infer_tone(text: String, fallback: String = "ink") -> String:
	var low: String = text.to_lower()
	if text.begins_with("+") or low.contains("gain") or low.contains("safe") or low.contains("low risk"):
		return "jade"
	if (
		text.begins_with("-")
		or text.begins_with("−")
		or low.contains("risk")
		or low.contains("danger")
		or low.contains("cost")
	):
		return "cinnabar"
	if low.contains("season") or low.contains("year") or low.contains("journey"):
		return "gilt"
	return fallback


static func _style_scrollbar(sb: VScrollBar) -> void:
	_UI.style_scrollbar(
		sb,
		SCROLL_TRACK_BG,
		SCROLL_TRACK_BORDER,
		SCROLL_THUMB_BG,
		SCROLL_THUMB_HI,
		SCROLL_THUMB_DOWN,
		ACTIVE_BORDER,
		SCROLL_THUMB_HI_BORDER
	)


static func _safe_node_name(raw: String) -> String:
	var out: String = ""
	for ch in raw:
		var c: int = ch.unicode_at(0)
		if (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or ch == "_":
			out += ch
		else:
			out += "_"
	return out if out != "" else "item"
