class_name OnboardingHintBanner
extends PanelContainer
## Paradox/PoE contextual "teach where it is used" 1-line inline onboarding hint footer
## (design/gdd/guidance-layer.md Rule 10, Q3b, Formula F7, AC-GL-24, AC-GL-27).
##
## Pure Presentation control fed solely by deep-copied `Advisor.onboarding_hint_defs()` /
## `Advisor.active_onboarding_hints()` descriptors. Shows at most one contextual hint at a time
## with `[Wiki (F1)]` and `[Got it]` buttons, Godot 4.7.1 `AccessibilityServer.LIVE_POLITE` live
## region, `TooltipLayer.set_tip()` tooltips (zero built-in tooltips), and `0 ms` instant visibility
## under Reduced Motion (`PlayerSettings.reduced_motion` or `accessibility_should_reduce_animation() == 1`).


## Player clicked `[Wiki (F1)]` to open the hint's registered wiki article (`wiki:*` key).
func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal wiki_requested(wiki_target: String)
## Player clicked `[Got it]` to permanently dismiss [param hint_id].
signal hint_dismissed(hint_id: String)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const BG_COLOR := Color("#20140D", 0.96)
const BORDER_COLOR := Illustrated.BRASS
const BADGE_BG := Color("#3D2816")
const TEXT_COLOR := Color("#F4E9D2")
const ACCENT_COLOR := Color("#E8C87A")
const MSG_FONT_SIZE: int = 13
const COMPACT_MSG_FONT_SIZE: int = 12
const MAX_MSG_LINES: int = 3
const MIN_MSG_HEIGHT: float = 22.0
const MAX_MSG_HEIGHT: float = 78.0
const COMPACT_MIN_MSG_HEIGHT: float = 20.0
const COMPACT_MAX_MSG_HEIGHT: float = 68.0

## Player reduced-motion override (combined with OS accessibility_should_reduce_animation() == 1).
var reduced_motion_override: bool = false
## Player colourblind palette override (swaps UiSymbols CB icon & delta variants).
var colourblind: bool = false
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

var _compact_dock: bool = false
var _hint_id: String = ""
var _wiki_target: String = ""
var _last_hint: Dictionary = {}
var _last_plain_msg: String = ""
var _badge: PanelContainer = null
var _badge_lbl := Label.new()
var _msg_rtxt: RichTextLabel = null
var _wiki_btn := Button.new()
var _got_it_btn := Button.new()


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _badge_text() -> String:
	var raw: String = _t("ui.hint_banner.badge")
	var cleaned: String = raw.replace("[?] ", "").replace("[?]", "").strip_edges()
	return cleaned if cleaned != "" else "Hint"


## Refreshes banner chrome and active hint text on [signal Loc.locale_changed] without changing counters.
func refresh_locale() -> void:
	_badge_lbl.text = _badge_text()
	_wiki_btn.text = _t("ui.hint_banner.wiki_btn")
	_got_it_btn.text = _t("ui.hint_banner.got_it")
	(
		TooltipLayer
		. set_tip(
			_got_it_btn,
			{
				"id": "onboarding_hint_dismiss",
				"title": _t("ui.hint_banner.dismiss_title"),
				"summary": _t("ui.hint_banner.dismiss_summary"),
			}
		)
	)
	if visible and not _last_hint.is_empty():
		show_hint(_last_hint)


func _init() -> void:
	name = "OnboardingHintBanner"
	var sb := _W.sb(BG_COLOR, BORDER_COLOR, 1, 4, 10.0, 5.0, 5, Color(0.04, 0.02, 0.01, 0.55))
	sb.border_width_top = 2
	sb.content_margin_right = 8.0
	_W.ctl(self, {"vis": false, "mf": Control.MOUSE_FILTER_STOP, "sb": sb})
	var row := _W.hbox(self, 8, "HintRow", true)
	row.alignment = BoxContainer.ALIGNMENT_CENTER

	var badge_sb := _W.sb(BADGE_BG, BORDER_COLOR, 1, 4, 7.0, 2.0, 2, Color(0.04, 0.02, 0.01, 0.40))
	badge_sb.border_width_top = 2
	_badge = _W.panel(row, badge_sb, "HintBadge")
	_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_row := _W.hbox(_badge, 4, "HintBadgeRow")
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star_tex: Texture2D = UiSymbols.tex("status_star")
	if star_tex != null:
		var star_ic := _W.tex_rect(
			badge_row, star_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HintBadgeIcon"
		)
		star_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		star_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge_lbl.name = "HintBadgeLabel"
	_badge_lbl.text = _badge_text()
	_W.ctl(_badge_lbl, {"fs": 12, "fc": ACCENT_COLOR, "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	badge_row.add_child(_badge_lbl)

	_msg_rtxt = _W.rtxt(row, "", MSG_FONT_SIZE, TEXT_COLOR, true, "HintMessage", true)
	_msg_rtxt.fit_content = false
	_msg_rtxt.custom_minimum_size = Vector2(0.0, MIN_MSG_HEIGHT)
	_msg_rtxt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_msg_rtxt.mouse_filter = Control.MOUSE_FILTER_STOP
	_msg_rtxt.accessibility_live = AccessibilityServer.LIVE_POLITE
	_msg_rtxt.resized.connect(_sync_msg_height)

	_wiki_btn.name = "HintWikiButton"
	_wiki_btn.text = _t("ui.hint_banner.wiki_btn")
	var wiki_ic: Texture2D = UiSymbols.tex("win_wiki")
	if wiki_ic != null:
		_wiki_btn.icon = wiki_ic
		_wiki_btn.expand_icon = false
		_wiki_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_wiki_btn.add_theme_constant_override(&"icon_max_width", 14)
		_wiki_btn.add_theme_constant_override(&"h_separation", 4)
	_W.ctl(
		_wiki_btn,
		{
			"min": Vector2(86, 28),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"fs": 12,
			"tip":
			{
				"id": "onboarding_hint_wiki",
				"title": _t("ui.hint_banner.open_wiki_f1"),
				"summary": _t("ui.hint_banner.open_the_in_game_wiki_article_explaining_thi"),
				"icon": UiSymbols.path("win_wiki"),
			}
		}
	)
	_style_footer_btn(_wiki_btn, false)
	_wiki_btn.pressed.connect(
		func():
			if _wiki_target != "":
				wiki_requested.emit(_wiki_target)
	)
	row.add_child(_wiki_btn)

	_got_it_btn.name = "HintGotItButton"
	_got_it_btn.text = _t("ui.hint_banner.got_it")
	_W.ctl(
		_got_it_btn,
		{
			"min": Vector2(72, 28),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"fs": 12,
			"tip":
			{
				"id": "onboarding_hint_dismiss",
				"title": _t("ui.hint_banner.dismiss_title"),
				"summary": _t("ui.hint_banner.dismiss_summary")
			}
		}
	)
	_style_footer_btn(_got_it_btn, true)
	_got_it_btn.pressed.connect(
		func():
			var hid: String = _hint_id
			clear_hint()
			if hid != "":
				hint_dismissed.emit(hid)
	)
	row.add_child(_got_it_btn)


## Switches between standard and compact 720p footer docking (FP-18).
func set_compact(on: bool) -> void:
	if _compact_dock == on:
		return
	_compact_dock = on
	var sb := _W.sb(
		BG_COLOR, BORDER_COLOR, 1, 4, 8.0 if on else 10.0, 3.0 if on else 5.0, 5, Color(0.04, 0.02, 0.01, 0.55)
	)
	sb.border_width_top = 2
	sb.content_margin_right = 6.0 if on else 8.0
	add_theme_stylebox_override(&"panel", sb)
	if _badge != null:
		var badge_sb := _W.sb(
			BADGE_BG, BORDER_COLOR, 1, 4, 5.0 if on else 7.0, 1.0 if on else 2.0, 2, Color(0.04, 0.02, 0.01, 0.40)
		)
		badge_sb.border_width_top = 2
		_badge.add_theme_stylebox_override(&"panel", badge_sb)
	var fs: int = COMPACT_MSG_FONT_SIZE if on else MSG_FONT_SIZE
	if _msg_rtxt != null:
		_msg_rtxt.add_theme_font_size_override(&"normal_font_size", fs)
		_msg_rtxt.add_theme_font_size_override(&"bold_font_size", fs)
	_wiki_btn.custom_minimum_size = Vector2(76, 24) if on else Vector2(86, 28)
	_got_it_btn.custom_minimum_size = Vector2(64, 24) if on else Vector2(72, 28)
	if visible and _last_plain_msg != "":
		_msg_rtxt.text = _decorate_hint_message(_last_plain_msg, colourblind, fs)
		_sync_msg_height()
		_sync_msg_height.call_deferred()


## True when compact 720p footer docking is active.
func is_compact() -> bool:
	return _compact_dock


## True when player setting or OS accessibility preference requests reduced animation (`== 1`).
func is_reduced_motion() -> bool:
	return reduced_motion_override or InputGuards.should_reduce_animation()


## Shows a single contextual hint descriptor `{id, body_key, params, body_text|text|summary, wiki_target|wiki_key}` (clears when empty).
func show_hint(hint: Dictionary) -> void:
	var hid: String = str(hint.get("id", "")).strip_edges()
	var bkey: String = str(hint.get("body_key", "")).strip_edges()
	var params: Dictionary = Dictionary(hint.get("params", {})) if hint.get("params") is Dictionary else {}
	var msg: String = ""
	if bkey != "" and _loc().has_key(bkey):
		msg = _t(bkey, params)
	else:
		msg = str(hint.get("body_text", hint.get("text", hint.get("summary", bkey)))).strip_edges()
	if hid == "" or msg == "":
		clear_hint()
		return
	_last_hint = hint.duplicate(true)
	_last_plain_msg = msg
	_hint_id = hid
	_wiki_target = str(hint.get("wiki_target", hint.get("wiki_key", hint.get("wiki", "")))).strip_edges()
	var fs: int = COMPACT_MSG_FONT_SIZE if _compact_dock else MSG_FONT_SIZE
	var bbcode: String = _decorate_hint_message(msg, colourblind, fs)
	_msg_rtxt.text = bbcode
	(
		TooltipLayer
		. set_tip(
			_msg_rtxt,
			{
				"id": "onboarding_hint_body:" + hid,
				"title": _t("ui.hint_banner.contextual_hint"),
				"summary": msg,
				"icon": UiSymbols.path("status_star"),
			}
		)
	)
	_wiki_btn.visible = _wiki_target != ""
	_wiki_btn.accessibility_name = _t("ui.hint_banner.open_wiki_for_f1", {"p0": _wiki_target})
	_got_it_btn.accessibility_name = _t("ui.hint_banner.got_it_dismiss_hint", {"p0": hid})
	(
		TooltipLayer
		. set_tip(
			_wiki_btn,
			{
				"id": "onboarding_hint_wiki:" + hid,
				"title": _t("ui.hint_banner.wiki_btn"),
				"fact": _wiki_target,
				"summary": _t("ui.hint_banner.open_the_wiki_article_for_this_topic"),
				"icon": UiSymbols.path("win_wiki"),
			}
		)
	)
	accessibility_name = "%s: %s" % [_badge_lbl.text, msg]
	modulate.a = 1.0
	visible = true
	_sync_msg_height()
	_sync_msg_height.call_deferred()


## Hides the banner and clears active hint state.
func clear_hint() -> void:
	_hint_id = ""
	_wiki_target = ""
	_last_hint = {}
	_last_plain_msg = ""
	_msg_rtxt.text = ""
	_msg_rtxt.custom_minimum_size = Vector2(0.0, COMPACT_MIN_MSG_HEIGHT if _compact_dock else MIN_MSG_HEIGHT)
	visible = false


func _measured_line_height(fs: int) -> float:
	var base_h: float = 20.0 if _compact_dock else 22.0
	var font: Font = _msg_rtxt.get_theme_font(&"normal_font") if _msg_rtxt != null else null
	if font != null:
		base_h = maxf(base_h, ceilf(font.get_height(fs)) + 2.0)
	return base_h


func _max_msg_height(fs: int) -> float:
	var cap: float = COMPACT_MAX_MSG_HEIGHT if _compact_dock else MAX_MSG_HEIGHT
	return maxf(cap, _measured_line_height(fs) * float(MAX_MSG_LINES) + 6.0)


func _estimate_msg_height(plain_msg: String, bbcode: String) -> float:
	var min_h: float = COMPACT_MIN_MSG_HEIGHT if _compact_dock else MIN_MSG_HEIGHT
	var fs: int = COMPACT_MSG_FONT_SIZE if _compact_dock else MSG_FONT_SIZE
	var max_h: float = _max_msg_height(fs)
	if plain_msg == "":
		return min_h
	var avail_w: float = _msg_rtxt.size.x
	if avail_w < 160.0:
		var banner_w: float = 640.0
		if size.x >= 280.0:
			banner_w = size.x
		elif custom_minimum_size.x >= 280.0:
			banner_w = custom_minimum_size.x
		elif is_inside_tree():
			var vw: float = get_viewport_rect().size.x
			if vw > 0.0:
				banner_w = minf(640.0, maxf(280.0, vw - 520.0))
		var chrome_w: float = 20.0
		chrome_w += maxf(_badge.get_combined_minimum_size().x if _badge != null else 66.0, 66.0) + 8.0
		if _wiki_btn.visible:
			chrome_w += maxf(_wiki_btn.get_combined_minimum_size().x, 76.0 if _compact_dock else 86.0) + 8.0
		chrome_w += maxf(_got_it_btn.get_combined_minimum_size().x, 64.0 if _compact_dock else 72.0) + 8.0
		avail_w = maxf(180.0, banner_w - chrome_w)
	var font: Font = _msg_rtxt.get_theme_font(&"normal_font")
	var line_h: float = _measured_line_height(fs)
	var text_w: float = float(plain_msg.length()) * (6.6 if _compact_dock else 7.2)
	if font != null:
		text_w = font.get_string_size(plain_msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var img_count: int = bbcode.count("[img")
	text_w += float(img_count) * float(UiSymbols.icon_px(fs) + 5)
	var lines: int = clampi(int(ceil(text_w / maxf(150.0, avail_w - 16.0))), 1, MAX_MSG_LINES)
	return clampf(float(lines) * line_h + 6.0, min_h, max_h)


## Recomputes the message box's minimum height for the current width so 2-3 wrapped lines never clip.
func sync_layout_height() -> void:
	_sync_msg_height()


func _sync_msg_height() -> void:
	if not visible or _msg_rtxt == null:
		return
	var min_h: float = COMPACT_MIN_MSG_HEIGHT if _compact_dock else MIN_MSG_HEIGHT
	var fs: int = COMPACT_MSG_FONT_SIZE if _compact_dock else MSG_FONT_SIZE
	var max_h: float = _max_msg_height(fs)
	var target_h: float = _estimate_msg_height(_last_plain_msg, _msg_rtxt.text)
	if _msg_rtxt.is_inside_tree() and _msg_rtxt.size.x >= 160.0:
		var ch: float = float(_msg_rtxt.get_content_height())
		if ch > 0.0:
			var measured_h: float = ceilf(ch) + 6.0
			if _msg_rtxt.get_line_count() <= MAX_MSG_LINES:
				max_h = maxf(max_h, measured_h)
			target_h = clampf(measured_h, min_h, max_h)
	if absf(_msg_rtxt.custom_minimum_size.y - target_h) > 0.5:
		_msg_rtxt.custom_minimum_size.y = target_h


## Currently displayed hint ID (`""` when hidden).
func current_hint_id() -> String:
	return _hint_id


## Currently displayed wiki target (`"wiki:*"` or `""`).
func current_wiki_target() -> String:
	return _wiki_target


## Message text control (for layout/contrast tests).
func message_label() -> Control:
	return _msg_rtxt


static func _decorate_hint_message(msg: String, cb: bool, fs: int = MSG_FONT_SIZE) -> String:
	var decorated: String = UiSymbols.auto_decorate_line(msg, fs, false, cb)
	if decorated.contains("[img"):
		return decorated
	var low: String = msg.to_lower()
	var extra_sym: String = ""
	if low.contains("đạo đồ") or low.contains("dao do"):
		extra_sym = "win_dao_do"
	elif low.contains("breakthrough") or low.contains("đột phá"):
		extra_sym = "sym_breakthrough"
	elif low.contains("abode") or low.contains("động phủ"):
		extra_sym = "win_abode"
	elif low.contains("focus") or low.contains("trọng tâm") or low.contains("end turn"):
		extra_sym = "cultivation"
	elif low.contains("wiki"):
		extra_sym = "win_wiki"
	elif low.contains("tooltip"):
		extra_sym = "sym_scroll"
	if extra_sym != "":
		var ic: String = UiSymbols.bb(extra_sym, UiSymbols.icon_px(fs), cb)
		if ic != "":
			return "%s %s" % [ic, decorated]
	return decorated


## `[Wiki (F1)]` button.
func wiki_button() -> Button:
	return _wiki_btn


## `[Got it]` button.
func dismiss_button() -> Button:
	return _got_it_btn


static func _style_footer_btn(b: Button, accent: bool) -> void:
	var bg: Color = Color("#5A3A18") if accent else Color("#2F1E13")
	var sb := _W.sb(bg, Illustrated.BRASS, 1, 3, 8.0, 2.0)
	var hov := _W.sb_dup(sb, bg.lightened(0.14), Color("#FFF4D4"))
	var prs := _W.sb_dup(sb, bg.darkened(0.14))
	_W.apply_btn_styles(
		b,
		sb,
		hov,
		prs,
		null,
		false,
		{"c": Color("#FFF6E6"), "h": Color("#FFF6E6"), "f": Color("#FFF6E6"), "p": Color("#FFF6E6")}
	)
	b.add_theme_stylebox_override(&"focus", hov)
