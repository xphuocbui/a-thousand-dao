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
## Emitted when one or more new blocking or warning alerts appear (used to trigger `alert_warn` UI audio).
signal warning_alerts_appeared(alert_ids: Array[String])

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const DEFAULT_ICON_W: float = 38.0
const DEFAULT_ROW_H: float = 40.0
const COMPACT_ICON_W: float = 34.0
const COMPACT_ROW_H: float = 36.0
const DEFAULT_GAP: float = 6.0
const DEFAULT_MAX_WIDE: int = 8
const DEFAULT_MAX_COMPACT: int = 4

## Rosewood & antique-brass hanging pennant palettes (crimson-rimmed blocking left, golden/jade advisory right,
## paired with distinct painted domain icons & seal pips — never colour alone or raw sym_*/status_* stickers).
const GROUP_STYLE := {
	"blocking":
	{
		"bg": Color("#5E1419"),
		"hover_bg": Color("#7D1C22"),
		"border": Color("#E25D5D"),
		"rod": Color("#F6D78A"),
		"fg": Color("#FFF6E6"),
		"pip": "ornament:seal_vermilion",
		"pip_bg": Color("#2E080A", 0.94),
	},
	"warning":
	{
		"bg": Color("#4F3313"),
		"hover_bg": Color("#6B461B"),
		"border": Color("#E0B052"),
		"rod": Color("#F4D282"),
		"fg": Color("#FFF1D0"),
		"pip": "badge_star_dao",
		"pip_bg": Color("#2A1908", 0.94),
	},
	"opportunity":
	{
		"bg": Color("#163F30"),
		"hover_bg": Color("#205843"),
		"border": Color("#6CC496"),
		"rod": Color("#E6C87E"),
		"fg": Color("#ECF9F0"),
		"pip": "ornament:seal_jade",
		"pip_bg": Color("#0D241B", 0.94),
	},
}

## Maps alert icon_key / kind slugs to painted UiSymbols / ornament IDs (zero raw sym_* stickers or Unicode chrome).
const ALERT_SYMBOL_MAP := {
	"event": "win_news",
	"alert_event": "win_news",
	"modal": "win_news",
	"mercy": "badge_combat_jian",
	"combat": "badge_combat_jian",
	"combat_shield": "ward:golden_light_shield",
	"perk": "badge_star_dao",
	"succession": "seal_way_mastered",
	"lifespan": "lifespan",
	"hourglass": "lifespan",
	"bottleneck": "cultivation",
	"breakthrough": "seal_way_mastered",
	"harvest": "building:spirit_fields",
	"herbs": "building:spirit_fields",
	"herb_plot": "building:spirit_fields",
	"field": "building:spirit_fields",
	"alchemy": "building:alchemy_hall",
	"cauldron": "building:alchemy_hall",
	"dao_do": "win_dao_do",
	"dao": "win_dao_do",
	"auction": "bubble_market",
	"market": "bubble_market",
	"market_auction": "bubble_market",
	"auction_gavel": "bubble_market",
	"claim_box": "achievement_earned",
	"tribulation": "seal_way_keystoned",
	"sect": "win_sect",
	"quest": "win_quests",
	"mission": "win_quests",
	"injury": "tp_can_cot",
	"hp": "tp_can_cot",
	"health": "tp_can_cot",
	"heart": "tp_can_cot",
	"dan_doc": "building:alchemy_hall",
	"toxicity": "building:alchemy_hall",
	"pill_tox": "building:alchemy_hall",
	"heart_demon": "tp_dao_tam",
	"beast": "win_beasts",
	"companion": "win_beasts",
	"beast_paw": "win_beasts",
	"formation": "building:formation_hall",
	"abode": "win_abode",
	"gear": "building:artifact_forge",
	"artifact": "building:artifact_forge",
	"money": "linh_thach",
	"spirit_stone": "linh_thach",
	"technique": "building:scripture_pavilion",
	"great_project": "prov_dev",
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
## Player colourblind palette override (swaps UiSymbols CB icon variants).
var colourblind: bool = false
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

var _hbox: HBoxContainer = null
var _live_assertive: Label = null
var _live_polite: Label = null
var _last_fold: Dictionary = {}
var _buttons_by_id: Dictionary = {}
var _visible_ids: Array[String] = []
var _last_blocking_ids: Dictionary = {}
var _last_warning_ids: Dictionary = {}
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


## Updates the colourblind icon mode and re-renders active alerts when changed.
func set_colourblind(cb: bool) -> void:
	if colourblind == cb:
		return
	colourblind = cb
	if not _last_raw_alerts.is_empty():
		show_alerts(_last_raw_alerts, _last_compact, _last_available_width, _last_snoozed_ids, _last_muted_kinds)


## Clears remembered blocking/warning alert IDs (call on new life / session switch).
func reset_seen_alerts() -> void:
	_last_blocking_ids.clear()
	_last_warning_ids.clear()


## True when at least one alert pennant or overflow chip is currently populated (even if hidden behind a modal).
func has_alerts() -> bool:
	return _hbox != null and _hbox.get_child_count() > 0


func _init() -> void:
	name = "Z1aAlertRow"
	_W.ctl(
		self,
		{
			"vis": false,
			"mf": Control.MOUSE_FILTER_STOP,
			"sb": _W.sb(Color("#1F130C", 0.94), Illustrated.BRASS, 1, 4, 6.0, 3.0, 5, Color(0.04, 0.02, 0.01, 0.55))
		}
	)
	_hbox = _W.hbox(self, int(alert_row_gap), "AlertIcons")
	_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	var live_host := Control.new()
	live_host.name = "AlertLiveHost"
	live_host.clip_contents = true
	_W.ctl(live_host, {"mf": Control.MOUSE_FILTER_IGNORE, "min": Vector2.ZERO})
	add_child(live_host)
	_live_assertive = _W.make_live_label(live_host, "AlertLiveAssertive", AccessibilityServer.LIVE_ASSERTIVE)
	_live_polite = _W.make_live_label(live_host, "AlertLivePolite", AccessibilityServer.LIVE_POLITE)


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
	var slot_cap: int = (
		Advisor
		. z1a_slot_cap(
			eff_w,
			compact,
			{
				"alerts_shown_max": alerts_shown_max,
				"alerts_shown_max_compact": alerts_shown_max_compact,
				"alert_icon_w": alert_icon_w,
				"alert_row_gap": alert_row_gap,
			}
		)
	)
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

	var n_chip_txt: String = str(fold.get("non_blocking_chip", ""))
	var has_blocking_group: bool = (not shown_b.is_empty()) or (b_chip_txt != "")
	var has_advisory_group: bool = (not shown_n.is_empty()) or (n_chip_txt != "")
	if has_blocking_group and has_advisory_group:
		var div_wrap := MarginContainer.new()
		div_wrap.name = "BlockingDivider"
		div_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		div_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		div_wrap.add_theme_constant_override(&"margin_left", 2)
		div_wrap.add_theme_constant_override(&"margin_right", 2)
		var vline := ColorRect.new()
		vline.color = Color("#C9A25A", 0.58)
		vline.custom_minimum_size = Vector2(1.0, 24.0 if not _last_compact else 20.0)
		vline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		div_wrap.add_child(vline)
		_hbox.add_child(div_wrap)

	for raw_a in shown_n:
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		var btn: Button = _make_alert_button(a)
		_hbox.add_child(btn)
		_buttons_by_id[aid] = btn
		_visible_ids.append(aid)

	if n_chip_txt != "":
		var n_chip: Button = _make_overflow_chip(n_chip_txt, false, ov_n)
		_hbox.add_child(n_chip)

	var new_warning_ids: Dictionary = {}
	var appeared_warning_ids: Array[String] = []
	for raw_f in filtered:
		if not (raw_f is Dictionary):
			continue
		var fa: Dictionary = raw_f as Dictionary
		var fa_id: String = str(fa.get("id", ""))
		var fa_grp: String = str(fa.get("group", "opportunity"))
		var fa_sev: String = str(fa.get("severity", "tip"))
		if fa_id != "" and (fa_grp in ["blocking", "warning"] or fa_sev in ["urgent", "warn"]):
			new_warning_ids[fa_id] = true
			if not _last_warning_ids.has(fa_id):
				appeared_warning_ids.append(fa_id)

	_last_blocking_ids = new_blocking_ids
	_last_warning_ids = new_warning_ids
	visible = _hbox.get_child_count() > 0
	if newest_blocking_text != "":
		_live_assertive.text = newest_blocking_text
	elif not shown_n.is_empty():
		var first_n: Dictionary = shown_n[0] as Dictionary
		_live_polite.text = str(first_n.get("text", first_n.get("action", "")))
	reset_size()
	if not appeared_warning_ids.is_empty():
		warning_alerts_appeared.emit(appeared_warning_ids)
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
	var sym_id: String = _resolve_symbol_id(icon_key, kind, aid, grp, sev)

	var btn := Button.new()
	btn.name = "AlertBtn_" + _safe_name(aid)
	var btn_w: float = COMPACT_ICON_W if _last_compact else DEFAULT_ICON_W
	var btn_h: float = COMPACT_ROW_H if _last_compact else DEFAULT_ROW_H
	btn.custom_minimum_size = Vector2(btn_w, btn_h)
	btn.text = ""
	btn.focus_mode = Control.FOCUS_ALL
	btn.set_meta(&"alert_id", aid)
	btn.set_meta(&"alert_group", grp)
	btn.set_meta(&"alert_kind", kind)
	btn.set_meta(&"alert_symbol", sym_id)
	btn.set_meta(&"snoozable", snoozable)
	_apply_pennant_style(btn, sty, grp == "blocking")

	# Top antique-brass hanging rod accent bar
	var rod := ColorRect.new()
	rod.name = "PennantRod"
	rod.color = Color(sty.get("rod", Illustrated.BRASS))
	rod.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	rod.offset_left = 1.0
	rod.offset_right = -1.0
	rod.offset_top = 1.0
	rod.offset_bottom = 3.0
	rod.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(rod)

	# Centered painted icon (22x22 desktop, 20x20 compact)
	var icon_px: float = 20.0 if _last_compact else 22.0
	var icon_tex: Texture2D = _resolve_tex(sym_id, colourblind)
	if icon_tex == null:
		icon_tex = _resolve_tex(
			"ornament:seal_vermilion" if (grp != "opportunity" or sev in ["urgent", "warn"]) else "badge_star_dao",
			colourblind
		)
	if icon_tex != null:
		var center := CenterContainer.new()
		center.name = "AlertIconCenter"
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		center.offset_top = 2.0
		center.offset_bottom = -2.0
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(center)
		var icon_rect := _W.tex_rect(center, icon_tex, Vector2(icon_px, icon_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "AlertIcon")
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Bottom-right 10x10 painted severity seal pip (WCAG + colourblind shape cue)
	var pip_id: String = str(sty.get("pip", "badge_star_dao"))
	var pip_tex: Texture2D = _resolve_tex(pip_id, colourblind)
	if pip_tex != null:
		var pip_holder := _W.panel(
			btn,
			_W.sb(Color(sty.get("pip_bg", Color("#1A0F0A", 0.92))), Color(sty.get("border", Illustrated.BRASS)), 1, 6, 1.0, 1.0),
			"AlertSeverityPip"
		)
		pip_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip_holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		pip_holder.offset_right = -1.0
		pip_holder.offset_bottom = -1.0
		pip_holder.offset_left = -13.0
		pip_holder.offset_top = -13.0
		var pip_rect := _W.tex_rect(pip_holder, pip_tex, Vector2(10.0, 10.0), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "AlertSeverityPipIcon")
		pip_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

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
	var icon_path: String = _resolve_path(sym_id, colourblind)
	if icon_path != "":
		tip["icon"] = icon_path
	TooltipLayer.set_tip(btn, tip)
	btn.accessibility_name = "%s (%s): %s" % [title_txt, grp, body_txt]

	var a_copy: Dictionary = a.duplicate(true)
	btn.pressed.connect(func(): alert_activated.emit(a_copy))
	btn.gui_input.connect(
		func(ev: InputEvent):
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
					btn.accept_event()
	)
	return btn


func _make_overflow_chip(chip_text: String, is_blocking: bool, hidden_alerts: Array) -> Button:
	var sty: Dictionary = GROUP_STYLE["blocking"] if is_blocking else GROUP_STYLE["warning"]
	var btn := Button.new()
	btn.name = "AlertOverflowBlocking" if is_blocking else "AlertOverflowNonBlocking"
	var btn_h: float = COMPACT_ROW_H if _last_compact else DEFAULT_ROW_H
	btn.custom_minimum_size = Vector2(maxf(alert_icon_w, 48.0), btn_h)
	btn.text = chip_text
	btn.add_theme_font_size_override(&"font_size", 13)
	btn.focus_mode = Control.FOCUS_ALL
	_apply_pennant_style(btn, sty, is_blocking)

	var rod := ColorRect.new()
	rod.name = "OverflowRod"
	rod.color = Color(sty.get("rod", Illustrated.BRASS))
	rod.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	rod.offset_left = 1.0
	rod.offset_right = -1.0
	rod.offset_top = 1.0
	rod.offset_bottom = 3.0
	rod.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(rod)

	var lines: Array = []
	for raw_a in hidden_alerts:
		if raw_a is Dictionary:
			var a: Dictionary = raw_a as Dictionary
			lines.append("- [%s] %s" % [str(a.get("severity", "")).to_upper(), str(a.get("text", _alert_title(a)))])
	var title_txt: String = (
		_t("ui.alert_row.more_blocking_alerts", {"p0": hidden_alerts.size()})
		if is_blocking
		else _t("ui.alert_row.more_alerts", {"p0": hidden_alerts.size()})
	)
	var ov_tip := {
		"id": "z1a_overflow:" + ("blocking" if is_blocking else "non_blocking"),
		"title": title_txt,
		"fact": _t("ui.alert_row.click_to_open_the_first_folded_alert"),
		"summary":
		(
			_t("ui.alert_row.blocking_alerts_are_never_hidden")
			if is_blocking
			else _t("ui.alert_row.folded_to_stay_within_the_hud_alert_budget")
		),
		"lines": lines,
	}
	var ov_icon: String = _resolve_path("ornament:seal_vermilion" if is_blocking else "badge_star_dao", colourblind)
	if ov_icon != "":
		ov_tip["icon"] = ov_icon
	TooltipLayer.set_tip(btn, ov_tip)
	btn.accessibility_name = "%s: %s" % [title_txt, "; ".join(lines)]
	if not hidden_alerts.is_empty() and hidden_alerts[0] is Dictionary:
		var first_copy: Dictionary = (hidden_alerts[0] as Dictionary).duplicate(true)
		btn.pressed.connect(func(): alert_activated.emit(first_copy))
	return btn


static func _resolve_tex(sym_id: String, cb: bool) -> Texture2D:
	if sym_id.begins_with("ornament:"):
		return UiSymbols.ornament_tex(sym_id.substr(9))
	return UiSymbols.tex(sym_id, cb)


static func _resolve_path(sym_id: String, cb: bool) -> String:
	if sym_id.begins_with("ornament:"):
		return UiSymbols.ornament_path(sym_id.substr(9))
	return UiSymbols.path(sym_id, cb)


static func _resolve_symbol_id(icon_key: String, kind: String, aid: String, grp: String, sev: String) -> String:
	var ik: String = icon_key.strip_edges().to_lower()
	if ik != "" and ALERT_SYMBOL_MAP.has(ik):
		var mapped: String = str(ALERT_SYMBOL_MAP[ik])
		if mapped == "win_news" and sev == "urgent" and ik == "modal":
			return "ornament:seal_vermilion"
		return mapped
	var kk: String = kind.strip_edges().to_lower()
	if kk != "" and ALERT_SYMBOL_MAP.has(kk):
		var mapped_k: String = str(ALERT_SYMBOL_MAP[kk])
		if mapped_k == "win_news" and sev == "urgent" and kk == "modal":
			return "ornament:seal_vermilion"
		return mapped_k
	var low_id: String = aid.strip_edges().to_lower()
	if low_id.contains("bottleneck"):
		return "cultivation"
	if low_id.contains("breakthrough"):
		return "seal_way_mastered"
	if low_id.contains("lifespan"):
		return "lifespan"
	if low_id.contains("harvest") or low_id.contains("herb") or low_id.contains("field"):
		return "building:spirit_fields"
	if low_id.contains("dao_do"):
		return "win_dao_do"
	if low_id.contains("auction") or low_id.contains("market"):
		return "bubble_market"
	if low_id.contains("tribulation"):
		return "seal_way_keystoned"
	if low_id.contains("sect"):
		return "win_sect"
	if low_id.contains("quest") or low_id.contains("mission"):
		return "win_quests"
	if low_id.contains("injury") or low_id.contains("health") or low_id.contains("hp"):
		return "tp_can_cot"
	if low_id.contains("dan_doc") or low_id.contains("toxic"):
		return "building:alchemy_hall"
	if low_id.contains("heart_demon") or low_id.contains("tam_ma"):
		return "tp_dao_tam"
	if low_id.contains("beast") or low_id.contains("companion") or low_id.contains("colony"):
		return "win_beasts"
	if low_id.contains("formation"):
		return "building:formation_hall"
	if low_id.contains("abode"):
		return "win_abode"
	if low_id.contains("gp_") or low_id.contains("great_project"):
		return "prov_dev"
	if grp in ["blocking", "warning"] or sev in ["urgent", "warn"]:
		return "ornament:seal_vermilion"
	return "badge_star_dao"


static func _apply_pennant_style(btn: Button, sty: Dictionary, is_blocking: bool) -> void:
	var bg: Color = Color(sty.bg)
	var border_col: Color = Color(sty.border)
	var sb := _W.sb(bg, border_col, 2, 2, 4.0, 3.0, 3, Color(0.03, 0.01, 0.01, 0.55))
	sb.border_width_top = 4 if is_blocking else 3
	sb.corner_radius_top_left = 2
	sb.corner_radius_top_right = 2
	sb.corner_radius_bottom_left = 7
	sb.corner_radius_bottom_right = 7
	var sb_hov := _W.sb_dup(sb, Color(sty.hover_bg), Color("#FFF4D4"))
	sb_hov.border_width_top = sb.border_width_top
	var sb_prs := _W.sb_dup(sb, bg.darkened(0.18), Color(sty.get("rod", Illustrated.BRASS)))
	sb_prs.border_width_top = sb.border_width_top
	_W.apply_btn_styles(btn, sb, sb_hov, sb_prs, null, false, {"c": sty.fg, "h": sty.fg, "f": sty.fg, "p": sty.fg})
	btn.add_theme_stylebox_override(&"focus", sb_hov)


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
	for ch in [":", "/", "@", ".", '"', "%", " "]:
		out = out.replace(ch, "_")
	return out if out != "" else "item"
