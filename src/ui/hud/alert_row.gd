class_name AlertRow
extends PanelContainer
## HUD Group 4 Z1a Alert Row (design/ux/hud.md element 1; design/gdd/guidance-layer.md Rules 2-3, Formula F1,
## AC-GL-27, AC-GL-29).
##
## Pure Presentation control fed solely by deep-copied `Advisor.alerts(s)` payloads, per-season snoozed IDs,
## and `GameMenu` muted kinds. Renders deterministic F1-ordered icons (`blocking -> warning -> opportunity`,
## `urgent -> warn -> goal -> tip`), folds overflow into separate `"+N !"` blocking and `"+N"` non-blocking
## chips within `alerts_shown_max` (`8` wide / `4` compact) and available Z1a width, routes clicks to
## `target_window`/`target_subject`, and allows per-season snooze of non-blocking alerts via right-click,
## `Delete` key, or Gamepad `X`. Registers 100% of tooltips through `TooltipLayer.set_tip()` (ADR-0005).

## Left-click or Enter/Space on an alert icon (routes to target_window / target_subject).
func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

signal alert_activated(alert: Dictionary)
## Right-click, Delete key, or Gamepad X on a snoozable non-blocking alert icon.
signal alert_snoozed(alert_id: String)

const DEFAULT_ICON_W: float = 40.0
const DEFAULT_ROW_H: float = 40.0
const DEFAULT_GAP: float = 6.0
const DEFAULT_MAX_WIDE: int = 8
const DEFAULT_MAX_COMPACT: int = 4

## Rosewood & Brass WCAG >= 4.5:1 alert palettes (paired with distinct semantic glyphs — never colour alone).
const GROUP_STYLE := {
	"blocking": {
		"bg": Color("#6B1214"),
		"hover_bg": Color("#8A1A1C"),
		"border": Color("#F0C86E"),
		"fg": Color("#FFF6E6"),
		"mark": "!",
	},
	"warning": {
		"bg": Color("#3D2510"),
		"hover_bg": Color("#543316"),
		"border": Color("#E0A040"),
		"fg": Color("#FFF1D0"),
		"mark": "▲",
	},
	"opportunity": {
		"bg": Color("#163526"),
		"hover_bg": Color("#1E4A35"),
		"border": Color("#7BC496"),
		"fg": Color("#ECF9F0"),
		"mark": "◆",
	},
}

const ICON_GLYPHS := {
	"event": "!",
	"alert_event": "!",
	"mercy": "武",
	"perk": "✦",
	"succession": "嗣",
	"lifespan": "壽",
	"hourglass": "壽",
	"health": "血",
	"toxicity": "毒",
	"heart_demon": "魔",
	"breakthrough": "▲",
	"field": "苗",
	"alchemy": "鼎",
	"cauldron": "鼎",
	"abode": "洞",
	"market_auction": "槌",
	"auction_gavel": "槌",
	"claim_box": "函",
	"companion": "獸",
	"beast_paw": "獸",
	"formation": "陣",
	"dao": "道",
	"dao_do": "圖",
	"tribulation": "雷",
	"sect": "宗",
	"quest": "卷",
	"gear": "器",
	"money": "◆",
}

## Maximum alert icons shown in wide layout (ui_hud.json alerts_shown_max).
var alerts_shown_max: int = DEFAULT_MAX_WIDE
## Maximum alert icons shown in compact (<1600x900) layout (ui_hud.json alerts_shown_max_compact).
var alerts_shown_max_compact: int = DEFAULT_MAX_COMPACT
## Nominal width of one alert icon button (px).
var alert_icon_w: float = DEFAULT_ICON_W
## Horizontal gap between icons (ui_hud.json alert_row_gap).
var alert_row_gap: float = DEFAULT_GAP
## Row height (ui_hud.json alert_row_height).
var alert_row_height: float = DEFAULT_ROW_H
## Player reduced-motion override (combined with DisplayServer.accessibility_should_reduce_animation() == 1).
var reduced_motion_override: bool = false
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

var _hbox := HBoxContainer.new()
var _live_assertive := Label.new()
var _live_polite := Label.new()
var _last_fold: Dictionary = {}
var _buttons_by_id: Dictionary = {}
var _visible_ids: Array[String] = []
var _last_blocking_ids: Dictionary = {}
var _last_raw_alerts: Array = []
var _last_compact: bool = false
var _last_available_width: float = 640.0
var _last_snoozed_ids: Dictionary = {}
var _last_muted_kinds: Dictionary = {}


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


## Re-renders the currently displayed Z1a alerts in the active locale on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not _last_raw_alerts.is_empty():
		show_alerts(_last_raw_alerts, _last_compact, _last_available_width, _last_snoozed_ids, _last_muted_kinds)


func _init() -> void:
	name = "Z1aAlertRow"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1F130C", 0.94)
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	sb.shadow_color = Color(0.04, 0.02, 0.01, 0.55)
	sb.shadow_size = 5
	add_theme_stylebox_override(&"panel", sb)

	_hbox.name = "AlertIcons"
	_hbox.add_theme_constant_override(&"separation", int(alert_row_gap))
	_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_hbox)

	# Off-layout AccessKit live announcement nodes (Godot 4.7.1 AccessibilityServer.AccessibilityLiveMode).
	var live_host := Control.new()
	live_host.name = "AlertLiveHost"
	live_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	live_host.custom_minimum_size = Vector2.ZERO
	live_host.clip_contents = true
	add_child(live_host)

	_live_assertive.name = "AlertLiveAssertive"
	_live_assertive.visible = true
	_live_assertive.modulate.a = 0.0
	_live_assertive.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_assertive.focus_mode = Control.FOCUS_NONE
	_live_assertive.custom_minimum_size = Vector2(1.0, 1.0)
	_live_assertive.size = Vector2(1.0, 1.0)
	_live_assertive.position = Vector2(-10000.0, -10000.0)
	_live_assertive.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	live_host.add_child(_live_assertive)

	_live_polite.name = "AlertLivePolite"
	_live_polite.visible = true
	_live_polite.modulate.a = 0.0
	_live_polite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_polite.focus_mode = Control.FOCUS_NONE
	_live_polite.custom_minimum_size = Vector2(1.0, 1.0)
	_live_polite.size = Vector2(1.0, 1.0)
	_live_polite.position = Vector2(-10000.0, -10000.0)
	_live_polite.accessibility_live = AccessibilityServer.LIVE_POLITE
	live_host.add_child(_live_polite)


## Applies `ui_hud.json` alert row knobs.
func configure(cfg: Dictionary) -> void:
	alerts_shown_max = maxi(1, int(cfg.get("alerts_shown_max", DEFAULT_MAX_WIDE)))
	alerts_shown_max_compact = maxi(1, int(cfg.get("alerts_shown_max_compact", DEFAULT_MAX_COMPACT)))
	alert_row_height = maxf(28.0, float(cfg.get("alert_row_height", DEFAULT_ROW_H)))
	alert_row_gap = maxf(2.0, float(cfg.get("alert_row_gap", DEFAULT_GAP)))
	_hbox.add_theme_constant_override(&"separation", int(roundf(alert_row_gap)))


## True when player setting or OS accessibility preference requests reduced animation (`== 1`, never truthiness).
func is_reduced_motion() -> bool:
	return reduced_motion_override or InputGuards.should_reduce_animation()


## Updates Z1a alerts from a deep-copied [method Advisor.alerts] list, filtering out non-blocking snoozed
## IDs and muted kinds, computing F1 `slot_cap` and overflow folding, and rebuilding icons cleanly.
func show_alerts(
	raw_alerts: Array,
	compact: bool = false,
	available_width: float = 640.0,
	snoozed_ids: Dictionary = {},
	muted_kinds: Dictionary = {}
) -> Dictionary:
	_last_raw_alerts = raw_alerts.duplicate(true)
	_last_compact = compact
	_last_available_width = available_width
	_last_snoozed_ids = snoozed_ids.duplicate(true)
	_last_muted_kinds = muted_kinds.duplicate(true)
	for child in _hbox.get_children():
		_hbox.remove_child(child)
		child.free()
	_buttons_by_id.clear()
	_visible_ids.clear()

	var filtered: Array = filter_visible_alerts(raw_alerts, snoozed_ids, muted_kinds)
	var eff_w: float = maxf(0.0, available_width - 12.0)
	var slot_cap: int = Advisor.z1a_slot_cap(eff_w, compact, {
		"alerts_shown_max": alerts_shown_max,
		"alerts_shown_max_compact": alerts_shown_max_compact,
		"alert_icon_w": alert_icon_w,
		"alert_row_gap": alert_row_gap,
	})
	var fold: Dictionary = Advisor.fold_z1a_alerts(filtered, slot_cap)
	_last_fold = fold.duplicate(true)

	var shown_b: Array = Array(fold.get("shown_blocking", []))
	var shown_n: Array = Array(fold.get("shown_non_blocking", []))
	var ov_b: Array = Array(fold.get("overflow_blocking", []))
	var ov_n: Array = Array(fold.get("overflow_non_blocking", []))

	var new_blocking_ids: Dictionary = {}
	var newest_blocking_text: String = ""
	for raw_a in shown_b:
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		new_blocking_ids[aid] = true
		if not _last_blocking_ids.has(aid) and newest_blocking_text == "":
			newest_blocking_text = str(a.get("text", a.get("action", aid)))
		var btn: Button = _make_alert_button(a)
		_hbox.add_child(btn)
		_buttons_by_id[aid] = btn
		_visible_ids.append(aid)

	var b_chip_txt: String = str(fold.get("blocking_chip", ""))
	if b_chip_txt != "":
		var b_chip: Button = _make_overflow_chip(b_chip_txt, true, ov_b)
		_hbox.add_child(b_chip)
		for raw_ob in ov_b:
			if raw_ob is Dictionary:
				var ob_id: String = str((raw_ob as Dictionary).get("id", ""))
				new_blocking_ids[ob_id] = true

	for raw_a in shown_n:
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		var btn: Button = _make_alert_button(a)
		_hbox.add_child(btn)
		_buttons_by_id[aid] = btn
		_visible_ids.append(aid)

	var n_chip_txt: String = str(fold.get("non_blocking_chip", ""))
	if n_chip_txt != "":
		var n_chip: Button = _make_overflow_chip(n_chip_txt, false, ov_n)
		_hbox.add_child(n_chip)

	_last_blocking_ids = new_blocking_ids
	visible = _hbox.get_child_count() > 0
	if newest_blocking_text != "":
		_live_assertive.text = newest_blocking_text
	elif not shown_n.is_empty():
		var first_n: Dictionary = shown_n[0] as Dictionary
		_live_polite.text = str(first_n.get("text", first_n.get("action", "")))
	reset_size()
	return _last_fold.duplicate(true)


## Filters [param raw_alerts] per Rule 3: blocking alerts can NEVER be snoozed or muted; non-blocking
## alerts are excluded when their `id` is in [param snoozed_ids] or their `kind` is muted.
static func filter_visible_alerts(raw_alerts: Array, snoozed_ids: Dictionary, muted_kinds: Dictionary) -> Array:
	var out: Array = []
	for raw_a in raw_alerts:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var grp: String = str(a.get("group", "opportunity"))
		if grp == "blocking":
			out.append(a)
			continue
		var aid: String = str(a.get("id", ""))
		var kind: String = str(a.get("kind", ""))
		if bool(snoozed_ids.get(aid, false)) and bool(a.get("snoozable", true)):
			continue
		if kind != "" and bool(muted_kinds.get(kind, false)):
			continue
		out.append(a)
	return out


## Last Formula F1 fold result `{slot_cap, shown_B, N_b, rem, shown_N, N_nb, blocking_chip, non_blocking_chip, ...}`.
func last_fold() -> Dictionary:
	return _last_fold.duplicate(true)


## Alert IDs currently rendered as individual buttons in Z1a order.
func visible_alert_ids() -> Array[String]:
	return _visible_ids.duplicate()


## Count of individual alert icon buttons currently shown.
func visible_alert_count() -> int:
	return _visible_ids.size()


## Count of overflowed blocking alerts folded into the `"+N !"` chip.
func overflow_blocking_count() -> int:
	return Array(_last_fold.get("overflow_blocking", [])).size()


## Count of overflowed non-blocking alerts folded into the `"+N"` chip.
func overflow_non_blocking_count() -> int:
	return Array(_last_fold.get("overflow_non_blocking", [])).size()


## The Button rendered for [param alert_id], or null if hidden/folded.
func alert_button(alert_id: String) -> Button:
	return _buttons_by_id.get(alert_id, null) as Button


## Blocking overflow chip text (`"+N !"` or `""`).
func blocking_overflow_text() -> String:
	return str(_last_fold.get("blocking_chip", ""))


## Non-blocking overflow chip text (`"+N"` or `""`).
func non_blocking_overflow_text() -> String:
	return str(_last_fold.get("non_blocking_chip", ""))


func _make_alert_button(a: Dictionary) -> Button:
	var aid: String = str(a.get("id", ""))
	var grp: String = str(a.get("group", "opportunity"))
	var sev: String = str(a.get("severity", "tip"))
	var kind: String = str(a.get("kind", ""))
	var icon_key: String = str(a.get("icon_key", kind))
	var snoozable: bool = bool(a.get("snoozable", grp != "blocking")) and grp != "blocking"
	var sty: Dictionary = Dictionary(GROUP_STYLE.get(grp, GROUP_STYLE["opportunity"]))
	var glyph: String = str(ICON_GLYPHS.get(icon_key, ICON_GLYPHS.get(kind, sty.mark)))
	var prefix: String = str(sty.mark)

	var btn := Button.new()
	btn.name = "AlertBtn_" + _safe_name(aid)
	var btn_h: float = maxf(30.0, alert_row_height - 6.0)
	btn.custom_minimum_size = Vector2(alert_icon_w, btn_h)
	btn.text = glyph if glyph == prefix else ("%s%s" % [prefix, glyph])
	btn.add_theme_font_size_override(&"font_size", 13)
	btn.focus_mode = Control.FOCUS_ALL
	btn.set_meta(&"alert_id", aid)
	btn.set_meta(&"alert_group", grp)
	btn.set_meta(&"alert_kind", kind)
	btn.set_meta(&"snoozable", snoozable)
	_apply_chip_style(btn, sty, grp == "blocking")

	var title_txt: String = _alert_title(a, _loc())
	var body_txt: String = _alert_body(a, _loc(), title_txt)
	var fact_parts: PackedStringArray = PackedStringArray([grp.capitalize(), sev.capitalize()])
	var target_win: String = str(a.get("target_window", ""))
	if target_win != "":
		fact_parts.append(_t("ui.alert_row.click_open", {"p0": target_win}))
	if snoozable:
		fact_parts.append(_t("ui.alert_row.right_click_del_x_snooze"))
	else:
		fact_parts.append(_t("ui.alert_row.blocking_cannot_snooze"))
	var tip := {
		"id": "z1a_alert:" + aid,
		"title": title_txt,
		"fact": " · ".join(fact_parts),
		"summary": body_txt,
	}
	TooltipLayer.set_tip(btn, tip)
	btn.accessibility_name = "%s (%s): %s" % [title_txt, grp, body_txt]

	var a_copy: Dictionary = a.duplicate(true)
	btn.pressed.connect(func(): alert_activated.emit(a_copy))
	btn.gui_input.connect(func(ev: InputEvent):
		if not snoozable:
			return
		if ev is InputEventMouseButton:
			var mb := ev as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
				alert_snoozed.emit(aid)
				btn.accept_event()
		elif ev is InputEventKey:
			var ke := ev as InputEventKey
			if ke.pressed and not ke.echo and (ke.keycode == KEY_DELETE or ke.physical_keycode == KEY_DELETE):
				alert_snoozed.emit(aid)
				btn.accept_event()
		elif ev is InputEventJoypadButton:
			var jb := ev as InputEventJoypadButton
			if jb.pressed and jb.button_index == JOY_BUTTON_X:
				alert_snoozed.emit(aid)
				btn.accept_event())
	return btn


func _make_overflow_chip(chip_text: String, is_blocking: bool, hidden_alerts: Array) -> Button:
	var sty: Dictionary = GROUP_STYLE["blocking"] if is_blocking else GROUP_STYLE["warning"]
	var btn := Button.new()
	btn.name = "AlertOverflowBlocking" if is_blocking else "AlertOverflowNonBlocking"
	var btn_h: float = maxf(30.0, alert_row_height - 6.0)
	btn.custom_minimum_size = Vector2(maxf(alert_icon_w, 46.0), btn_h)
	btn.text = chip_text
	btn.add_theme_font_size_override(&"font_size", 13)
	btn.focus_mode = Control.FOCUS_ALL
	_apply_chip_style(btn, sty, is_blocking)

	var lines: Array = []
	for raw_a in hidden_alerts:
		if raw_a is Dictionary:
			var a: Dictionary = raw_a as Dictionary
			lines.append("• [%s] %s" % [str(a.get("severity", "")).to_upper(), str(a.get("text", _alert_title(a)))])
	var title_txt: String = _t("ui.alert_row.more_blocking_alerts", {"p0": hidden_alerts.size()}) if is_blocking else _t("ui.alert_row.more_alerts", {"p0": hidden_alerts.size()})
	TooltipLayer.set_tip(btn, {
		"id": "z1a_overflow:" + ("blocking" if is_blocking else "non_blocking"),
		"title": title_txt,
		"fact": _t("ui.alert_row.click_to_open_the_first_folded_alert"),
		"summary": _t("ui.alert_row.blocking_alerts_are_never_hidden") if is_blocking else _t("ui.alert_row.folded_to_stay_within_the_hud_alert_budget"),
		"lines": lines,
	})
	btn.accessibility_name = "%s: %s" % [title_txt, "; ".join(lines)]
	if not hidden_alerts.is_empty() and hidden_alerts[0] is Dictionary:
		var first_copy: Dictionary = (hidden_alerts[0] as Dictionary).duplicate(true)
		btn.pressed.connect(func(): alert_activated.emit(first_copy))
	return btn


static func _apply_chip_style(btn: Button, sty: Dictionary, bold_border: bool) -> void:
	var bg: Color = sty.bg
	var hbg: Color = sty.hover_bg
	var border: Color = sty.border
	var fg: Color = sty.fg
	var bw: int = 2 if bold_border else 1
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	var sb_hov := sb.duplicate() as StyleBoxFlat
	sb_hov.bg_color = hbg
	sb_hov.border_color = Color("#FFF4D4")
	var sb_prs := sb.duplicate() as StyleBoxFlat
	sb_prs.bg_color = bg.darkened(0.15)
	btn.add_theme_stylebox_override(&"normal", sb)
	btn.add_theme_stylebox_override(&"hover", sb_hov)
	btn.add_theme_stylebox_override(&"focus", sb_hov)
	btn.add_theme_stylebox_override(&"pressed", sb_prs)
	for ck in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		btn.add_theme_color_override(ck, fg)


static func _alert_title(a: Dictionary, l: Loc = null) -> String:
	var loc_ref: Loc = l if l != null else HudReadouts.default_loc()
	var tk: String = str(a.get("title_key", ""))
	var params: Dictionary = Dictionary(a.get("params", {})) if a.get("params") is Dictionary else {}
	if tk != "" and loc_ref != null and loc_ref.has_key(tk):
		return loc_ref.t(tk, params)
	var act: String = str(a.get("action", "")).strip_edges()
	if act != "":
		return act
	if tk != "":
		return tk.replace("alert.", "").replace(".title", "").replace("_", " ").capitalize()
	return str(a.get("id", "Alert")).replace("_", " ").capitalize()


static func _alert_body(a: Dictionary, l: Loc, fallback: String) -> String:
	var loc_ref: Loc = l if l != null else HudReadouts.default_loc()
	var bk: String = str(a.get("body_key", ""))
	var params: Dictionary = Dictionary(a.get("params", {})) if a.get("params") is Dictionary else {}
	if bk != "" and loc_ref != null and loc_ref.has_key(bk):
		return loc_ref.t(bk, params)
	return str(a.get("text", a.get("summary", fallback)))


static func _safe_name(raw: String) -> String:
	var out: String = raw.strip_edges()
	for ch in [":", "/", "@", ".", "\"", "%", " "]:
		out = out.replace(ch, "_")
	return out if out != "" else "item"
