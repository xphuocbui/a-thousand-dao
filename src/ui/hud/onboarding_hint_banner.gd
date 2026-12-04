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

const BG_COLOR := Color("#20140D", 0.96)
const BORDER_COLOR := Illustrated.BRASS
const BADGE_BG := Color("#3D2816")
const TEXT_COLOR := Color("#F4E9D2")
const ACCENT_COLOR := Color("#E8C87A")

## Player reduced-motion override (combined with OS accessibility_should_reduce_animation() == 1).
var reduced_motion_override: bool = false
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

var _hint_id: String = ""
var _wiki_target: String = ""
var _last_hint: Dictionary = {}
var _badge_lbl := Label.new()
var _msg_lbl := Label.new()
var _wiki_btn := Button.new()
var _got_it_btn := Button.new()


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


## Refreshes banner chrome and active hint text on [signal Loc.locale_changed] without changing counters.
func refresh_locale() -> void:
	_badge_lbl.text = _t("ui.hint_banner.badge")
	_wiki_btn.text = _t("ui.hint_banner.wiki_btn")
	_got_it_btn.text = _t("ui.hint_banner.got_it")
	TooltipLayer.set_tip(_got_it_btn, {
		"id": "onboarding_hint_dismiss",
		"title": _t("ui.hint_banner.dismiss_title"),
		"summary": _t("ui.hint_banner.dismiss_summary"),
	})
	if visible and not _last_hint.is_empty():
		show_hint(_last_hint)


func _init() -> void:
	name = "OnboardingHintBanner"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG_COLOR
	sb.border_color = BORDER_COLOR
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	sb.shadow_color = Color(0.04, 0.02, 0.01, 0.55)
	sb.shadow_size = 5
	add_theme_stylebox_override(&"panel", sb)

	var row := HBoxContainer.new()
	row.name = "HintRow"
	row.add_theme_constant_override(&"separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)

	var badge := PanelContainer.new()
	badge.name = "HintBadge"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = BADGE_BG
	bsb.border_color = BORDER_COLOR
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(3)
	bsb.content_margin_left = 6.0
	bsb.content_margin_right = 6.0
	bsb.content_margin_top = 1.0
	bsb.content_margin_bottom = 1.0
	badge.add_theme_stylebox_override(&"panel", bsb)
	_badge_lbl.name = "HintBadgeLabel"
	_badge_lbl.text = _t("ui.hint_banner.badge")
	_badge_lbl.add_theme_font_size_override(&"font_size", 12)
	_badge_lbl.add_theme_color_override(&"font_color", ACCENT_COLOR)
	badge.add_child(_badge_lbl)
	row.add_child(badge)

	_msg_lbl.name = "HintMessage"
	_msg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msg_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg_lbl.clip_text = false
	_msg_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_msg_lbl.max_lines_visible = 2
	_msg_lbl.add_theme_font_size_override(&"font_size", 13)
	_msg_lbl.add_theme_color_override(&"font_color", TEXT_COLOR)
	_msg_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	_msg_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	row.add_child(_msg_lbl)

	_wiki_btn.name = "HintWikiButton"
	_wiki_btn.text = _t("ui.hint_banner.wiki_btn")
	_wiki_btn.custom_minimum_size = Vector2(86, 28)
	_wiki_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wiki_btn.add_theme_font_size_override(&"font_size", 12)
	_style_footer_btn(_wiki_btn, false)
	TooltipLayer.set_tip(_wiki_btn, {
		"id": "onboarding_hint_wiki",
		"title": _t("ui.hint_banner.open_wiki_f1"),
		"summary": _t("ui.hint_banner.open_the_in_game_wiki_article_explaining_thi"),
	})
	_wiki_btn.pressed.connect(func():
		if _wiki_target != "":
			wiki_requested.emit(_wiki_target))
	row.add_child(_wiki_btn)

	_got_it_btn.name = "HintGotItButton"
	_got_it_btn.text = _t("ui.hint_banner.got_it")
	_got_it_btn.custom_minimum_size = Vector2(72, 28)
	_got_it_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_got_it_btn.add_theme_font_size_override(&"font_size", 12)
	_style_footer_btn(_got_it_btn, true)
	TooltipLayer.set_tip(_got_it_btn, {
		"id": "onboarding_hint_dismiss",
		"title": _t("ui.hint_banner.dismiss_title"),
		"summary": _t("ui.hint_banner.dismiss_summary"),
	})
	_got_it_btn.pressed.connect(func():
		var hid: String = _hint_id
		clear_hint()
		if hid != "":
			hint_dismissed.emit(hid))
	row.add_child(_got_it_btn)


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
	_hint_id = hid
	_wiki_target = str(hint.get("wiki_target", hint.get("wiki_key", hint.get("wiki", "")))).strip_edges()
	_msg_lbl.text = msg
	TooltipLayer.set_tip(_msg_lbl, {
		"id": "onboarding_hint_body:" + hid,
		"title": _t("ui.hint_banner.contextual_hint"),
		"summary": msg,
	})
	_wiki_btn.visible = _wiki_target != ""
	_wiki_btn.accessibility_name = _t("ui.hint_banner.open_wiki_for_f1", {"p0": _wiki_target})
	_got_it_btn.accessibility_name = _t("ui.hint_banner.got_it_dismiss_hint", {"p0": hid})
	TooltipLayer.set_tip(_wiki_btn, {
		"id": "onboarding_hint_wiki:" + hid,
		"title": _t("ui.hint_banner.wiki_btn"),
		"fact": _wiki_target,
		"summary": _t("ui.hint_banner.open_the_wiki_article_for_this_topic"),
	})
	accessibility_name = "%s: %s" % [_badge_lbl.text, msg]
	modulate.a = 1.0
	visible = true


## Hides the banner and clears active hint state.
func clear_hint() -> void:
	_hint_id = ""
	_wiki_target = ""
	_last_hint = {}
	_msg_lbl.text = ""
	visible = false


## Currently displayed hint ID (`""` when hidden).
func current_hint_id() -> String:
	return _hint_id


## Currently displayed wiki target (`"wiki:*"` or `""`).
func current_wiki_target() -> String:
	return _wiki_target


## Message label (for layout/contrast tests).
func message_label() -> Label:
	return _msg_lbl


## `[Wiki (F1)]` button.
func wiki_button() -> Button:
	return _wiki_btn


## `[Got it]` button.
func dismiss_button() -> Button:
	return _got_it_btn


static func _style_footer_btn(b: Button, accent: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#5A3A18") if accent else Color("#2F1E13")
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = sb.bg_color.lightened(0.14)
	hov.border_color = Color("#FFF4D4")
	var prs := sb.duplicate() as StyleBoxFlat
	prs.bg_color = sb.bg_color.darkened(0.14)
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"focus", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	for ck in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		b.add_theme_color_override(ck, Color("#FFF6E6"))
