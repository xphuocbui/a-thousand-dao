class_name ObserverClockBar
extends PanelContainer
## Z1 Observer Top-Bar clock and quick-action strip (`design/ux/observer-and-chronicle.md` Surface 2,
## Story 1.4). Pure presentation widget driven solely by deep-copied state DTOs — zero direct
## simulation/session access (`ADR-0006`).
##
## Features:
## - `Pause (Space)`, `Step (+1 / .)`, `1x`, `4x`, `10x`, and `Run Until...` smart stop-predicate menu
##   (`next_watched_event`, `next_arc_climax`, `year_n`, `npc_breakthrough_or_death`, `next_era`, with
##   40-season safety cap note).
## - Clickable calendar date + display-only rating freshness pill (`refresh_ratings_requested`).
## - Watchlist (`O`), World Legends (`L`), God-Mode Drawer (`G`), and Sandbox seal badge (`sandbox_mode`).
## - Compact layout strictly `< 794 px` at `1280x720`.
## - Busy-state locking (`busy == true`) disables step/run-until/refresh controls via `BaseButton.disabled`,
##   handler `if _busy: return`, static `String` tooltip (`ui.observer.busy_finishing`), and inline status
##   label — never setting `mouse_behavior_recursive` on the root container.
## - Zero raw Unicode dingbats/emojis in visible UI chrome; all tooltips route through `TooltipLayer.set_tip()`.

## Emitted when the player selects `"pause"`, `"1x"`, `"4x"`, or `"10x"`.
signal speed_selected(speed_id: String)
## Emitted when the player requests a single `+1` season step.
signal step_requested()
## Emitted when the player arms a `"Run Until..."` stop predicate (or `{}` to cancel).
signal run_until_requested(predicate: Dictionary)
## Emitted when the player toggles the Observer Watchlist popover (`O`).
signal watchlist_toggled()
## Emitted when the player toggles the World Legends chronicle window (`L`).
signal legends_toggled()
## Emitted when the player toggles the Thien Dao / God-Mode drawer (`G` / `OC6`).
signal god_drawer_toggled()
## Compatibility alias emitted alongside [signal god_drawer_toggled].
signal god_mode_toggled()
## Emitted when the player clicks the `OC7` Sandbox Seal badge to inspect Ripples / Sandbox status.
signal sandbox_seal_clicked()
## Emitted when the player clicks the calendar / rating freshness pill for a display-only rating refresh.
signal refresh_ratings_requested()

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

const RUN_UNTIL_CAP_SEASONS: int = 40
const ROSEWOOD_BAR_BG := Color("#2A1A12")
const ROSEWOOD_BTN_BG := Color("#352117")
const ROSEWOOD_BTN_HOV := Color("#462C1E")
const ROSEWOOD_BTN_PRS := Color("#1F130D")
const ROSEWOOD_BTN_ACTIVE := Color("#4B2F1D")
const ROSEWOOD_BTN_DIS := Color("#221610")
const BONE_MUTED := Color("#B8A684")
const BUSY_BANNER_BG := Color("#3B2514")

## Controls whether the Phase-2 Thiên Đạo God-Mode drawer button is enabled.
var phase2_god_mode_enabled: bool = true

var _loc_ref: Loc = null
var _state: Dictionary = {
	"speed": "pause",
	"running": false,
	"busy": false,
	"date_label": "",
	"rating_freshness": "",
	"sandbox_mode": false,
	"watch_count": 0,
	"watch_cap": 32,
	"run_until_active": false,
	"compact": false,
	"phase2_god_mode_enabled": true,
}
var _busy: bool = false
var _compact: bool = false
var _current_year: int = 1200
var _current_season: int = -1
var _selected_npc_id: String = ""
var _selected_npc_name: String = ""
var _run_until_armed: bool = false

var _root_hbox: HBoxContainer = null
var _btn_pause: Button = null
var _btn_step: Button = null
var _speed_buttons: Dictionary = {}  # "1x" | "4x" | "10x" -> Button
var _btn_run_until: Button = null
var _btn_run_until_cancel: Button = null
var _btn_watchlist: Button = null
var _btn_god_mode: Button = null
var _btn_sandbox_seal: Button = null
var _btn_freshness_chip: Button = null
var _busy_pill: PanelContainer = null
var _busy_lbl: Label = null
var _run_until_popup: PopupPanel = null
var _ru_year_spin: SpinBox = null
var _ru_btn_watched: Button = null
var _ru_btn_arc: Button = null
var _ru_btn_year: Button = null
var _ru_btn_npc: Button = null
var _ru_btn_era: Button = null
var _ru_cap_lbl: Label = null
var _ru_title_lbl: Label = null


func _init() -> void:
	name = "ObserverClockBar"
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_minimum_size = Vector2(0.0, 44.0)
	add_theme_stylebox_override(
		&"panel",
		_W.sb(ROSEWOOD_BAR_BG, Illustrated.BRASS, 1, 4, 6.0, 4.0, 4, Color(0.03, 0.01, 0.01, 0.45))
	)
	_build_ui()
	_build_run_until_popup()
	_apply_state_visuals()


## Injects the localization service [param loc] and refreshes all labels, tooltips, and AccessKit names.
func setup(loc: Loc) -> void:
	if _loc_ref != null and _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.disconnect(_on_locale_changed)
	_loc_ref = loc
	if _loc_ref != null and not _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.connect(_on_locale_changed)
	_apply_state_visuals()


## Applies a deep-copied HUD state DTO (`speed`, `running`, `busy`, `date_label`, `rating_freshness`,
## `sandbox_mode`, `watch_count`, `run_until_active`, `compact`) to the clock bar controls.
func set_state(state: Dictionary) -> void:
	if state.is_empty():
		return
	for k in state:
		_state[k] = state[k]
	# Accept defensive aliases emitted by MapScreen & unit harnesses alike.
	if state.has("speed_id") and not state.has("speed"):
		_state["speed"] = state["speed_id"]
	elif state.has("speed") and not state.has("speed_id"):
		_state["speed_id"] = state["speed"]
	if state.has("resolving") and not state.has("busy"):
		_state["busy"] = state["resolving"]
	elif state.has("busy") and not state.has("resolving"):
		_state["resolving"] = state["busy"]
	if state.has("watchlist_count") and not state.has("watch_count"):
		_state["watch_count"] = state["watchlist_count"]
	elif state.has("watch_count") and not state.has("watchlist_count"):
		_state["watchlist_count"] = state["watch_count"]
	if state.has("watchlist_cap") and not state.has("watch_cap"):
		_state["watch_cap"] = state["watchlist_cap"]
	elif state.has("watch_cap") and not state.has("watchlist_cap"):
		_state["watchlist_cap"] = state["watch_cap"]
	if state.has("drawer_open") and not state.has("god_drawer_open"):
		_state["god_drawer_open"] = state["drawer_open"]
	if state.has("run_until") and not state.has("run_until_active"):
		_state["run_until_active"] = state["run_until"]

	_busy = bool(_state.get("busy", _state.get("resolving", false)))
	_compact = bool(_state.get("compact", false))
	var clk_dict: Dictionary = {}
	if _state.get("clock") is Dictionary:
		clk_dict = _state["clock"] as Dictionary
	elif _state.get("date") is Dictionary:
		clk_dict = _state["date"] as Dictionary
	if _state.has("current_year"):
		_current_year = int(_state.get("current_year", _current_year))
	elif _state.has("year"):
		_current_year = int(_state.get("year", _current_year))
	elif clk_dict.has("year"):
		_current_year = int(clk_dict.get("year", _current_year))
	if _state.has("current_season"):
		_current_season = int(_state.get("current_season", _current_season))
	elif _state.has("season"):
		_current_season = int(_state.get("season", _current_season))
	elif clk_dict.has("season"):
		_current_season = int(clk_dict.get("season", _current_season))
	var parsed_date: Dictionary = _parse_calendar_date(str(_state.get("date_label", "")))
	if not parsed_date.is_empty():
		if not (_state.has("current_year") or _state.has("year") or clk_dict.has("year")):
			_current_year = int(parsed_date["year"])
		if not (_state.has("current_season") or _state.has("season") or clk_dict.has("season")):
			_current_season = int(parsed_date["season"])
	_selected_npc_id = str(_state.get("selected_npc_id", _selected_npc_id)).strip_edges()
	_selected_npc_name = str(_state.get("selected_npc_name", _selected_npc_name)).strip_edges()
	var raw_ru: Variant = _state.get("run_until_active", _state.get("run_until", false))
	if raw_ru is Dictionary:
		_run_until_armed = not (raw_ru as Dictionary).is_empty()
	else:
		_run_until_armed = bool(raw_ru)
	_apply_state_visuals()


## Returns the Step (`+1`) button so `MapScreen` can check `Enter` focus rules (`design/ux/observer-and-chronicle.md` §2.3).
func get_step_button() -> Button:
	return _btn_step


func _loc() -> Loc:
	return _loc_ref if _loc_ref != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, fallback: String = "") -> String:
	var l: Loc = _loc()
	if l != null and l.has_key(key):
		return l.t(key, params)
	var tpl: String = fallback if fallback != "" else key
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


static func _resolve_icon(sym_id: String) -> Texture2D:
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		return t
	var direct_path: String = "res://assets/icons/ui/%s.png" % sym_id
	if ResourceLoader.exists(direct_path):
		var loaded: Texture2D = load(direct_path) as Texture2D
		if loaded != null:
			return loaded
	return PlaceholderArt.texture()


static func _focus_ring() -> StyleBoxTexture:
	return RosewoodTheme.focus_ring(Illustrated.BONE, Illustrated.INK)


static func _style_clock_button(
	btn: Button, active: bool = false, pad_x: float = 7.0, icon_px: int = 20
) -> void:
	var bg: Color = ROSEWOOD_BTN_ACTIVE if active else ROSEWOOD_BTN_BG
	var border: Color = Illustrated.BRASS if active else Illustrated.BRASS_DIM
	var bw: int = 2 if active else 1
	var norm: StyleBoxFlat = _W.sb(bg, border, bw, 3, pad_x, 4.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, ROSEWOOD_BTN_HOV, Illustrated.BRASS, bw)
	var prs: StyleBoxFlat = _W.sb_dup(norm, ROSEWOOD_BTN_PRS, Illustrated.BRASS, bw)
	var dis: StyleBoxFlat = _W.sb(ROSEWOOD_BTN_DIS, Color(Illustrated.SEPIA, 0.55), 1, 3, pad_x, 4.0)
	var fg: Color = Color("#FFF4D4") if active else Illustrated.BONE
	_W.apply_btn_styles(
		btn,
		norm,
		hov,
		prs,
		dis,
		false,
		{"c": fg, "h": Color("#FFF7DF"), "f": fg, "p": Illustrated.BRASS, "hp": Illustrated.BRASS, "d": BONE_MUTED},
		13
	)
	btn.add_theme_stylebox_override(&"focus", _focus_ring())
	btn.add_theme_constant_override(&"icon_max_width", icon_px)
	btn.add_theme_constant_override(&"h_separation", 5)


func _make_divider(div_name: String) -> ColorRect:
	var sep := ColorRect.new()
	sep.name = div_name
	sep.color = Color(Illustrated.BRASS, 0.45)
	sep.custom_minimum_size = Vector2(1.0, 24.0)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sep


func _make_btn(ctl_name: String, icon_id: String, min_w: float) -> Button:
	var b := Button.new()
	b.name = ctl_name
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(min_w, 36.0)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.clip_text = false
	b.icon = _resolve_icon(icon_id)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_style_clock_button(b, false)
	return b


func _build_ui() -> void:
	_root_hbox = _W.hbox(self, 4, "ObserverClockRow")
	_root_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_hbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# OC1: Pause / Resume (Space)
	_btn_pause = _make_btn("BtnPause", "badge_clock_pause", 36.0)
	_btn_pause.pressed.connect(_on_pause_pressed)
	_root_hbox.add_child(_btn_pause)

	# OC2: Step (+1 Season / .)
	_btn_step = _make_btn("BtnStep", "badge_clock_step", 36.0)
	_btn_step.pressed.connect(_on_step_pressed)
	_root_hbox.add_child(_btn_step)

	_root_hbox.add_child(_make_divider("DivPlayback"))

	# OC3: Speed Radio Group (1x, 4x, 10x)
	for sp_id in ["1x", "4x", "10x"]:
		var b := Button.new()
		b.name = "BtnSpeed_" + sp_id
		b.text = sp_id
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(36.0, 36.0)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_style_clock_button(b, false, 6.0)
		var captured_sp: String = sp_id
		b.pressed.connect(func() -> void: _on_speed_pressed(captured_sp))
		_speed_buttons[sp_id] = b
		_root_hbox.add_child(b)

	# OC10: Run Until... smart target selector + cancel chip
	_btn_run_until = _make_btn("BtnRunUntil", "badge_clock_run_until", 36.0)
	_btn_run_until.pressed.connect(_on_run_until_pressed)
	_root_hbox.add_child(_btn_run_until)

	_btn_run_until_cancel = Button.new()
	_btn_run_until_cancel.name = "BtnRunUntilCancel"
	_btn_run_until_cancel.text = ""
	_btn_run_until_cancel.icon = _resolve_icon("badge_verdict_no")
	_btn_run_until_cancel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_btn_run_until_cancel.visible = false
	_btn_run_until_cancel.focus_mode = Control.FOCUS_ALL
	_btn_run_until_cancel.custom_minimum_size = Vector2(30.0, 36.0)
	_btn_run_until_cancel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_clock_button(_btn_run_until_cancel, true, 4.0, 16)
	_btn_run_until_cancel.pressed.connect(_on_run_until_cancel_pressed)
	_root_hbox.add_child(_btn_run_until_cancel)

	_root_hbox.add_child(_make_divider("DivTools"))

	# OC4: Watchlist & Auto-Pause (O)
	_btn_watchlist = _make_btn("BtnWatchlist", "badge_watch_star", 58.0)
	_btn_watchlist.pressed.connect(func() -> void: watchlist_toggled.emit())
	_root_hbox.add_child(_btn_watchlist)

	# OC6: God-Mode Drawer toggle (G) — enabled in Phase 2 (`phase2_god_mode_enabled = true`)
	_btn_god_mode = _make_btn("BtnGodMode", "seal_thien_dao", 38.0)
	_btn_god_mode.visible = phase2_god_mode_enabled
	_btn_god_mode.disabled = not phase2_god_mode_enabled
	_btn_god_mode.pressed.connect(
		func() -> void:
			if not bool(_state.get("phase2_god_mode_enabled", phase2_god_mode_enabled)):
				return
			god_drawer_toggled.emit()
			god_mode_toggled.emit()
	)
	_root_hbox.add_child(_btn_god_mode)

	# OC7: Sandbox Seal Badge (shown strictly when sandbox_mode == true)
	_btn_sandbox_seal = _make_btn("BtnSandboxSeal", "seal_sandbox", 36.0)
	_btn_sandbox_seal.visible = false
	_btn_sandbox_seal.pressed.connect(
		func() -> void:
			sandbox_seal_clicked.emit()
	)
	_root_hbox.add_child(_btn_sandbox_seal)

	_root_hbox.add_child(_make_divider("DivFreshness"))

	# OC8: Compact Rating Freshness Chip (top-right cartouche is the single canonical date)
	_btn_freshness_chip = _make_btn("BtnRatingFreshness", "rating", 96.0)
	_btn_freshness_chip.pressed.connect(_on_refresh_ratings_pressed)
	_root_hbox.add_child(_btn_freshness_chip)

	# Inline busy status banner ("Finishing current season...") — shown strictly while busy == true
	_busy_pill = _W.panel(
		_root_hbox,
		_W.sb(BUSY_BANNER_BG, Illustrated.BRASS, 1, 3, 6.0, 2.0),
		"BusyStatusBanner"
	)
	_busy_pill.visible = false
	_busy_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_busy_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy_lbl = Label.new()
	_busy_lbl.name = "BusyStatusLabel"
	_busy_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy_lbl.add_theme_font_size_override(&"font_size", 11)
	_busy_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	_busy_lbl.clip_text = true
	_busy_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_busy_lbl.custom_minimum_size = Vector2(96.0, 0.0)
	_busy_pill.add_child(_busy_lbl)


func _build_run_until_popup() -> void:
	_run_until_popup = PopupPanel.new()
	_run_until_popup.name = "RunUntilPopup"
	_run_until_popup.transparent_bg = false
	_run_until_popup.borderless = true
	_run_until_popup.add_theme_stylebox_override(
		&"panel",
		_W.sb(ROSEWOOD_BAR_BG, Illustrated.BRASS, 2, 4, 10.0, 8.0, 6, Color(0.03, 0.01, 0.01, 0.55))
	)
	add_child(_run_until_popup)

	var col := VBoxContainer.new()
	col.name = "RunUntilList"
	col.custom_minimum_size = Vector2(290.0, 0.0)
	col.add_theme_constant_override(&"separation", 6)
	_run_until_popup.add_child(col)

	_ru_title_lbl = Label.new()
	_ru_title_lbl.name = "RunUntilTitle"
	_ru_title_lbl.add_theme_font_size_override(&"font_size", 14)
	_ru_title_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	col.add_child(_ru_title_lbl)

	_ru_btn_watched = _make_popup_item_btn("RuNextWatched", "badge_watch_star_double")
	_ru_btn_watched.pressed.connect(func() -> void: _commit_run_until({"kind": "next_watched_event"}))
	col.add_child(_ru_btn_watched)

	_ru_btn_arc = _make_popup_item_btn("RuNextArc", "seal_thien_dao")
	_ru_btn_arc.pressed.connect(func() -> void: _commit_run_until({"kind": "next_arc_climax"}))
	col.add_child(_ru_btn_arc)

	var year_row := HBoxContainer.new()
	year_row.name = "RuYearRow"
	year_row.add_theme_constant_override(&"separation", 6)
	col.add_child(year_row)

	_ru_year_spin = SpinBox.new()
	_ru_year_spin.name = "RuYearSpin"
	_ru_year_spin.min_value = 1201
	_ru_year_spin.max_value = 9999
	_ru_year_spin.step = 1
	_ru_year_spin.value = 1205
	_ru_year_spin.custom_minimum_size = Vector2(96.0, 32.0)
	year_row.add_child(_ru_year_spin)

	_ru_btn_year = _make_popup_item_btn("RuTargetYear", "badge_clock_run_until")
	_ru_btn_year.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ru_btn_year.pressed.connect(
		func() -> void: _commit_run_until({"kind": "year_n", "target_year": int(_ru_year_spin.value)})
	)
	year_row.add_child(_ru_btn_year)

	_ru_btn_npc = _make_popup_item_btn("RuNpcMilestone", "badge_cat_realm")
	_ru_btn_npc.pressed.connect(
		func() -> void:
			if _selected_npc_id == "":
				return
			_commit_run_until({"kind": "npc_breakthrough_or_death", "person_id": _selected_npc_id})
	)
	col.add_child(_ru_btn_npc)

	_ru_btn_era = _make_popup_item_btn("RuNextEra", "badge_cat_era")
	_ru_btn_era.pressed.connect(func() -> void: _commit_run_until({"kind": "next_era"}))
	col.add_child(_ru_btn_era)

	_ru_cap_lbl = Label.new()
	_ru_cap_lbl.name = "RunUntilCapNote"
	_ru_cap_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ru_cap_lbl.add_theme_font_size_override(&"font_size", 11)
	_ru_cap_lbl.add_theme_color_override(&"font_color", BONE_MUTED)
	col.add_child(_ru_cap_lbl)


func _make_popup_item_btn(ctl_name: String, icon_id: String) -> Button:
	var b := Button.new()
	b.name = ctl_name
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0.0, 32.0)
	b.icon = _resolve_icon(icon_id)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_style_clock_button(b, false, 8.0)
	return b


func _commit_run_until(pred: Dictionary) -> void:
	if _busy:
		return
	var out: Dictionary = pred.duplicate(true)
	out["max_seasons"] = RUN_UNTIL_CAP_SEASONS
	if _run_until_popup != null:
		_run_until_popup.hide()
	run_until_requested.emit(out)


func _on_pause_pressed() -> void:
	var sp: String = str(_state.get("speed", "pause")).to_lower()
	var is_running: bool = bool(_state.get("running", false)) or (sp != "pause")
	speed_selected.emit("pause" if is_running else str(_state.get("last_run_speed", "1x")))


func _on_step_pressed() -> void:
	if _busy:
		return
	step_requested.emit()


func _on_speed_pressed(sp_id: String) -> void:
	speed_selected.emit(sp_id)


func _on_run_until_pressed() -> void:
	if _busy or _run_until_popup == null:
		return
	_refresh_run_until_popup_text()
	var r: Rect2 = _btn_run_until.get_global_rect()
	var pos := Vector2i(int(r.position.x), int(r.position.y + r.size.y + 4.0))
	_run_until_popup.position = pos
	_run_until_popup.popup()


func _on_run_until_cancel_pressed() -> void:
	run_until_requested.emit({})


func _on_refresh_ratings_pressed() -> void:
	if _busy:
		return
	refresh_ratings_requested.emit()


func _on_locale_changed(_new_locale: String) -> void:
	_apply_state_visuals()


func _localized_season_name(season_idx: int) -> String:
	var s: int = posmod(season_idx, 4)
	var l: Loc = _loc()
	if l != null and l.fmt != null:
		var fmt_s: String = l.fmt.season_name(s)
		if fmt_s != "":
			return fmt_s
	const KEYS := ["ui.season.spring", "ui.season.summer", "ui.season.autumn", "ui.season.winter"]
	const EN := ["Spring", "Summer", "Autumn", "Winter"]
	const VI := ["Xuân", "Hạ", "Thu", "Đông"]
	var is_vi: bool = l != null and l.active_locale().to_lower().begins_with("vi")
	return _t(KEYS[s], {}, VI[s] if is_vi else EN[s])


func _format_short_date(yr: int, season_idx: int) -> String:
	var l: Loc = _loc()
	var loc_code: String = l.active_locale().to_lower() if l != null else "en"
	if season_idx < 0:
		if loc_code.begins_with("vi"):
			return "Năm %d" % yr
		if loc_code.begins_with("zh"):
			return "%d年" % yr
		return "Y%d" % yr
	var s_name: String = _localized_season_name(season_idx)
	if loc_code.begins_with("vi"):
		return "Năm %d · %s" % [yr, s_name]
	if loc_code.begins_with("zh"):
		return "%d年 · %s" % [yr, s_name]
	return "Y%d · %s" % [yr, s_name]


static func _parse_calendar_date(raw_label: String) -> Dictionary:
	var txt: String = raw_label.strip_edges()
	if txt == "":
		return {}
	var folded: String = TextNorm.fold(txt)
	var season_idx: int = -1
	if txt.contains("春"):
		season_idx = 0
	elif txt.contains("夏"):
		season_idx = 1
	elif txt.contains("秋"):
		season_idx = 2
	elif txt.contains("冬"):
		season_idx = 3
	else:
		var cleaned: String = folded
		for sep in [",", ".", "·", "-", "/", ":", "(", ")"]:
			cleaned = cleaned.replace(sep, " ")
		for raw_tok in cleaned.split(" ", false):
			var tok: String = raw_tok.strip_edges()
			if tok == "xuan" or tok == "spring":
				season_idx = 0
				break
			if tok == "ha" or tok == "summer":
				season_idx = 1
				break
			if tok == "thu" or tok == "autumn" or tok == "fall":
				season_idx = 2
				break
			if tok == "dong" or tok == "winter":
				season_idx = 3
				break
	if season_idx < 0:
		return {}
	var num_buf: String = ""
	var found_year: int = -1
	for i in txt.length():
		var ch: String = txt.substr(i, 1)
		if ch >= "0" and ch <= "9":
			num_buf += ch
		elif num_buf != "":
			found_year = int(num_buf)
			break
	if found_year < 0 and num_buf != "":
		found_year = int(num_buf)
	if found_year < 0:
		return {}
	return {"year": found_year, "season": season_idx}


func _format_date_pill() -> String:
	var raw_lbl: String = str(_state.get("date_label", "")).strip_edges()
	var has_explicit_ys: bool = (
		(_state.has("year") or _state.has("current_year"))
		and (_state.has("season") or _state.has("current_season"))
	)
	if has_explicit_ys:
		return _format_short_date(_current_year, _current_season)
	if raw_lbl != "":
		var folded: String = TextNorm.fold(raw_lbl)
		var parsed: Dictionary = _parse_calendar_date(raw_lbl)
		if not parsed.is_empty() and (
			folded.contains("thien nguyen")
			or folded.contains("nam ")
			or _compact
		):
			return _format_short_date(int(parsed["year"]), int(parsed["season"]))
		return raw_lbl
	return _format_short_date(_current_year, _current_season)


func _format_freshness(raw_freshness: Variant) -> String:
	if raw_freshness is String:
		var s: String = (raw_freshness as String).strip_edges()
		if s != "" and TextNorm.fold(s).contains("thien nguyen"):
			var parsed_s: Dictionary = _parse_calendar_date(s)
			if not parsed_s.is_empty():
				return _t(
					"ui.observer.ratings_as_of",
					{"date": _format_short_date(int(parsed_s["year"]), int(parsed_s["season"]))},
					"Ratings · {date}"
				)
		return s
	if raw_freshness is Dictionary:
		var fd: Dictionary = raw_freshness as Dictionary
		var ay: int = int(fd.get("applied_year", -1))
		var asea: int = int(fd.get("applied_season_in_year", -1))
		if ay >= 0 and asea >= 0:
			return _t(
				"ui.observer.ratings_as_of",
				{"date": _format_short_date(ay, asea)},
				"Ratings · {date}"
			)
		var lbl: String = str(fd.get("applied_label", fd.get("label", fd.get("freshness_label", "")))).strip_edges()
		if lbl != "":
			var parsed_l: Dictionary = _parse_calendar_date(lbl)
			if not parsed_l.is_empty():
				lbl = _format_short_date(int(parsed_l["year"]), int(parsed_l["season"]))
			return _t("ui.observer.ratings_as_of", {"date": lbl}, "Ratings · {date}")
	return _t("ui.observer.ratings_preview", {}, "Rankings preview")


func _apply_state_visuals() -> void:
	var sp: String = str(_state.get("speed", _state.get("speed_id", "pause"))).strip_edges().to_lower()
	var is_running: bool = bool(_state.get("running", false)) and sp != "pause"
	var is_paused: bool = not is_running or sp == "pause"
	var sandbox_mode: bool = bool(_state.get("sandbox_mode", false))
	var watch_count: int = maxi(0, int(_state.get("watch_count", _state.get("watchlist_count", 0))))
	var watch_cap: int = maxi(1, int(_state.get("watch_cap", _state.get("watchlist_cap", 32))))
	var busy_tip: String = _t("ui.observer.busy_finishing", {}, "Finishing current season...")

	var icon_px: int = 20 if _compact else 22
	_root_hbox.add_theme_constant_override(&"separation", 4 if _compact else 5)

	# Pause / Resume button (stays enabled during busy so player can synchronously latch Pause <= 16 ms)
	_btn_pause.icon = _resolve_icon("badge_clock_play" if is_paused else "badge_clock_pause")
	var pause_txt: String = (
		_t("ui.observer.resume", {}, "Resume") if is_paused else _t("ui.observer.pause", {}, "Pause")
	)
	_btn_pause.text = "" if _compact else pause_txt
	_btn_pause.custom_minimum_size = Vector2(36.0 if _compact else 80.0, 36.0)
	_style_clock_button(_btn_pause, is_paused, 5.0 if _compact else 8.0, icon_px)
	_btn_pause.accessibility_name = "%s (Space)" % pause_txt
	TooltipLayer.set_tip(
		_btn_pause,
		{
			"id": "observer_clock_pause",
			"title": "%s (Space)" % pause_txt,
			"summary": _t(
				"ui.observer.pause_tip",
				{},
				"Toggle Observer playback between paused and your last selected speed."
			),
		}
	)

	# Step (+1) button
	_btn_step.text = "" if _compact else _t("ui.observer.step_short", {}, "+1")
	_btn_step.custom_minimum_size = Vector2(36.0 if _compact else 56.0, 36.0)
	_btn_step.disabled = _busy
	_style_clock_button(_btn_step, sp == "step", 5.0 if _compact else 7.0, icon_px)
	_btn_step.accessibility_name = _t("ui.observer.step_a11y", {}, "Step one season (Period)")
	if _busy:
		TooltipLayer.set_tip(_btn_step, busy_tip)
	else:
		TooltipLayer.set_tip(
			_btn_step,
			{
				"id": "observer_clock_step",
				"title": _t("ui.observer.step_title", {}, "Step +1 Season (.)"),
				"summary": _t(
					"ui.observer.step_tip",
					{},
					"Advance the living continent by exactly one season and pause."
				),
			}
		)

	# Speed buttons (1x, 4x, 10x)
	var speed_tips := {
		"1x": _t("ui.observer.speed_1x_tip", {}, "1x speed (1): calm seasonal cadence."),
		"4x": _t("ui.observer.speed_4x_tip", {}, "4x speed (2): brisk multi-year observation."),
		"10x": _t("ui.observer.speed_10x_tip", {}, "10x speed (3): maximum throughput fast-forward."),
	}
	for sp_id in ["1x", "4x", "10x"]:
		var sb_btn: Button = _speed_buttons[sp_id] as Button
		var active_sp: bool = is_running and sp == sp_id
		sb_btn.custom_minimum_size = Vector2(34.0 if _compact else 40.0, 36.0)
		_style_clock_button(sb_btn, active_sp, 4.0 if _compact else 6.0, icon_px)
		sb_btn.accessibility_name = _t("ui.observer.speed_a11y", {"speed": sp_id}, "Speed {speed}")
		TooltipLayer.set_tip(
			sb_btn,
			{
				"id": "observer_speed_" + sp_id,
				"title": sp_id,
				"summary": str(speed_tips.get(sp_id, sp_id)),
			}
		)

	# Run Until... button + cancel chip
	var ru_label: String = _t("ui.observer.run_until", {}, "Run Until...")
	if _run_until_armed:
		var raw_ru: Variant = _state.get("run_until_active", {})
		if raw_ru is Dictionary and str((raw_ru as Dictionary).get("kind", "")) == "year_n":
			var ty: int = int((raw_ru as Dictionary).get("target_year", _current_year))
			ru_label = _t("ui.observer.run_until_year_chip", {"year": ty}, "Y{year}")
		else:
			ru_label = _t("ui.observer.run_until_armed", {}, "Armed")
	_btn_run_until.text = "" if (_compact and not _run_until_armed) else ru_label
	_btn_run_until.custom_minimum_size = Vector2(36.0 if _compact else 96.0, 36.0)
	_btn_run_until.disabled = _busy
	_style_clock_button(_btn_run_until, _run_until_armed, 5.0 if _compact else 7.0, icon_px)
	_btn_run_until.accessibility_name = _t("ui.observer.run_until_a11y", {}, "Run Until target")
	if _busy:
		TooltipLayer.set_tip(_btn_run_until, busy_tip)
	else:
		TooltipLayer.set_tip(
			_btn_run_until,
			{
				"id": "observer_run_until",
				"title": _t("ui.observer.run_until", {}, "Run Until..."),
				"summary": _t(
					"ui.observer.run_until_tip",
					{"cap": RUN_UNTIL_CAP_SEASONS},
					"Fast-forward until a chosen milestone or {cap}-season safety cap."
				),
			}
		)
	_btn_run_until_cancel.visible = _run_until_armed
	_btn_run_until_cancel.disabled = false
	_btn_run_until_cancel.accessibility_name = _t("ui.observer.run_until_cancel", {}, "Cancel armed Run Until target")
	TooltipLayer.set_tip(
		_btn_run_until_cancel,
		_t("ui.observer.run_until_cancel", {}, "Cancel armed Run Until target")
	)

	# Watchlist (O) — compact "4/32" or full "Watch 4" with 20-22 px painted icon
	_btn_watchlist.text = (
		"%d/%d" % [watch_count, watch_cap]
		if _compact
		else _t("ui.observer.watch_short", {"n": watch_count}, "Watch {n}")
	)
	_btn_watchlist.custom_minimum_size = Vector2(68.0 if _compact else 98.0, 36.0)
	_style_clock_button(_btn_watchlist, bool(_state.get("watchlist_open", false)), 6.0 if _compact else 8.0, icon_px)
	_btn_watchlist.accessibility_name = _t(
		"ui.observer.watchlist_a11y",
		{"n": watch_count, "cap": watch_cap},
		"Observer Watchlist ({n} of {cap}), hotkey O"
	)
	TooltipLayer.set_tip(
		_btn_watchlist,
		{
			"id": "observer_watchlist_btn",
			"title": _t("ui.observer.watchlist_title", {}, "Observer Watchlist (O)"),
			"summary": _t(
				"ui.observer.watchlist_tip",
				{"n": watch_count, "cap": watch_cap},
				"Manage watched cultivators ({n}/{cap}), sects, dramas, memorials, and auto-pause rules."
			),
		}
	)

	# God-Mode Drawer toggle (G) — Phase 2 only; hidden & disabled while phase2_god_mode_enabled == false
	var god_enabled: bool = bool(_state.get("phase2_god_mode_enabled", phase2_god_mode_enabled))
	_btn_god_mode.visible = god_enabled
	_btn_god_mode.disabled = not god_enabled
	if god_enabled:
		_btn_god_mode.icon = _resolve_icon("seal_thien_dao")
		_btn_god_mode.text = "" if _compact else _t("ui.observer.thien_dao", {}, "Thiên Đạo")
		_btn_god_mode.custom_minimum_size = Vector2(38.0 if _compact else 98.0, 36.0)
		_style_clock_button(_btn_god_mode, bool(_state.get("god_drawer_open", false)), 5.0 if _compact else 8.0, icon_px)
		_btn_god_mode.accessibility_name = _t("ui.observer.god_mode_a11y", {}, "Thiên Đạo Sandbox Drawer (G)")
		TooltipLayer.set_tip(
			_btn_god_mode,
			{
				"id": "observer_god_mode_btn",
				"title": _t("ui.observer.god_mode_title", {}, "Thiên Đạo Drawer (G)"),
				"summary": _t(
					"ui.observer.god_mode_tip",
					{},
					"Open divine interventions and possession tools. First use asks to enable Sandbox Mode."
				),
			}
		)

	# Sandbox Seal Badge (strictly visible when sandbox_mode == true)
	_btn_sandbox_seal.visible = sandbox_mode
	_btn_sandbox_seal.icon = _resolve_icon("seal_sandbox")
	_btn_sandbox_seal.text = "" if _compact else _t("ui.observer.sandbox", {}, "Sandbox")
	_btn_sandbox_seal.custom_minimum_size = Vector2(36.0 if _compact else 84.0, 36.0)
	_style_clock_button(_btn_sandbox_seal, true, 5.0 if _compact else 7.0, icon_px)
	_btn_sandbox_seal.accessibility_name = _t("ui.observer.sandbox_a11y", {}, "Sandbox Mode Active")
	var iv_count: int = maxi(0, int(_state.get("intervention_count", 0)))
	TooltipLayer.set_tip(
		_btn_sandbox_seal,
		{
			"id": "observer_sandbox_seal",
			"title": _t("ui.observer.sandbox_seal_title", {}, "Thiên Đạo · Sandbox"),
			"summary": _t(
				"ui.observer.sandbox_seal_tip",
				{"n": iv_count},
				"Sandbox Mode is active for this save ({n} divine decrees recorded). Fated achievements and profile Codex writes are paused."
			),
		}
	)

	# Compact Rating Freshness Chip (no redundant calendar date; top-right cartouche owns date)
	var fresh_txt: String = _format_freshness(_state.get("rating_freshness", ""))
	_btn_freshness_chip.text = (
		_t("ui.observer.ratings_short", {}, "Ratings")
		if _compact
		else (fresh_txt if fresh_txt != "" else _t("ui.observer.ratings_preview", {}, "Rankings preview"))
	)
	_btn_freshness_chip.custom_minimum_size = Vector2(84.0 if _compact else 132.0, 36.0)
	_btn_freshness_chip.disabled = _busy
	_style_clock_button(_btn_freshness_chip, false, 6.0 if _compact else 8.0, icon_px)
	_btn_freshness_chip.accessibility_name = fresh_txt if fresh_txt != "" else _t("ui.observer.ratings_preview", {}, "Rankings preview")
	if _busy:
		TooltipLayer.set_tip(_btn_freshness_chip, busy_tip)
	else:
		TooltipLayer.set_tip(
			_btn_freshness_chip,
			{
				"id": "observer_date_freshness",
				"title": _t("ui.observer.ratings_preview", {}, "Rankings preview"),
				"fact": fresh_txt,
				"summary": _t(
					"ui.observer.freshness_tip",
					{},
					"Click to refresh the display-only power rankings preview without advancing time."
				),
			}
		)

	# Inline busy status banner
	_busy_pill.visible = _busy
	_busy_lbl.text = busy_tip
	_busy_lbl.custom_minimum_size = Vector2(88.0 if _compact else 150.0, 0.0)

	_refresh_run_until_popup_text()


func _refresh_run_until_popup_text() -> void:
	if _run_until_popup == null:
		return
	_ru_title_lbl.text = _t("ui.observer.run_until_header", {}, "RUN UNTIL...")
	_ru_btn_watched.text = _t("ui.observer.ru_next_watched", {}, "Next watched event")
	_ru_btn_arc.text = _t("ui.observer.ru_next_arc", {}, "Next drama climax")
	_ru_year_spin.min_value = _current_year + 1
	_ru_year_spin.max_value = _current_year + 10
	if int(_ru_year_spin.value) <= _current_year:
		_ru_year_spin.value = _current_year + 5
	_ru_btn_year.text = _t("ui.observer.ru_year_go", {}, "Stop at Year")
	if _selected_npc_id != "":
		var nm: String = _selected_npc_name if _selected_npc_name != "" else _selected_npc_id
		_ru_btn_npc.text = _t(
			"ui.observer.ru_npc_milestone", {"name": nm}, "{name}: breakthrough or death"
		)
		_ru_btn_npc.disabled = false
		TooltipLayer.set_tip(
			_ru_btn_npc,
			_t(
				"ui.observer.ru_npc_tip",
				{"name": nm},
				"Stop as soon as {name} breaks through a realm or falls."
			)
		)
	else:
		_ru_btn_npc.text = _t(
			"ui.observer.ru_npc_none", {}, "Selected cultivator: breakthrough or death"
		)
		_ru_btn_npc.disabled = true
		TooltipLayer.set_tip(
			_ru_btn_npc,
			_t(
				"ui.observer.ru_npc_none_tip",
				{},
				"Select or follow a cultivator first to arm this target."
			)
		)
	_ru_btn_era.text = _t("ui.observer.ru_next_era", {}, "Next living era")
	_ru_cap_lbl.text = _t(
		"ui.observer.ru_cap_note",
		{"cap": RUN_UNTIL_CAP_SEASONS},
		"Runs at 10x speed. Stops automatically after a {cap}-season safety cap."
	)
