class_name AbodeScreen
extends GameWindow
## The abode screen (design/ux/abode-screen.md; cave-abode.md UI Requirements): the home's grade, slots, upkeep or rent,
## the next grade and Raise, each work's level, effective level, gain and state with Raise / Sleep / Wake, the clamp
## lines, the home-work catalogue with Build; with no home, residences to rent here and a claimable abode. Shown in a
## [FullScreenHost] (it replaces the map; Z1 stays). Built from [method GameQuery.abode]; commands through
## [signal GameWindow.action_requested] (raise_abode, build_work, formation_build, abode_sleep, take_residence,
## claim_abode).

const ELEMENTS := [["kim", "Kim 金"], ["moc", "Mộc 木"], ["thuy", "Thủy 水"], ["hoa", "Hỏa 火"], ["tho", "Thổ 土"]]
const JUMP_TAB_ICONS := {
	"home": "building:meditation_chamber",
	"field": "building:spirit_fields",
	"alchemy": "building:alchemy_hall",
	"works": "building:gathering_array",
	"clamps": "building:warding_wall",
	"build": "building:artifact_forge",
	"monument": "building:formation_hall",
}
const DISABLED_BTN_BG := Color("#CFC09A")
const DISABLED_BTN_BORDER := Color("#7A5C38")
const DISABLED_BTN_TEXT := Color("#4A3A2A")  # >= 5.9:1 muted sepia ink on recessed parchment (never faint tan-on-tan)
const COMPACT_LAYOUT_H := 760.0
const HERO_HEIGHT_FULL := 180.0
const HERO_HEIGHT_COMPACT := 92.0
const HERB_DISPLAY_NAMES := {
	"ngung_khi_thao": "Ngưng Khí Thảo",
	"thiet_tuyen_thao": "Thiết Tuyến Thảo",
	"thanh_tam_lien": "Thanh Tâm Liên",
	"hoa_linh_chi": "Hỏa Linh Chi",
	"hoa_linh_thao": "Hỏa Linh Thảo",
	"hoang_tinh_sam": "Hoàng Tinh Sâm",
	"xich_huyet_dang": "Xích Huyết Đằng",
	"bang_tam_thao": "Băng Tâm Thảo",
	"kim_tuy_qua": "Kim Tủy Quả",
	"van_nien_moc_linh": "Vạn Niên Mộc Linh",
	"anh_tam_lien": "Anh Tâm Liên",
	"hoa_than_qua": "Hóa Thần Quả",
	"bach_kim_hoa": "Bạch Kim Hoa",
	"thanh_lo_truc": "Thanh Lộ Trúc",
	"tu_loi_truc": "Tử Lôi Trúc",
	"thanh_phong_diep": "Thanh Phong Diệp",
	"u_minh_chi": "U Minh Chi",
	"dia_nhu_sam": "Địa Nhũ Sâm",
	"han_suong_lien": "Hàn Sương Liên",
	"huyet_ngoc_qua": "Huyết Ngọc Quả",
	"ngoc_tuy_chi": "Ngọc Tủy Chi",
	"hau_tho_linh_sam": "Hậu Thổ Linh Sâm",
	"thuy_nguyet_lan": "Thủy Nguyệt Lan",
	"thai_duong_qua": "Thái Dương Quả",
	"hu_khong_hoa": "Hư Không Hoa",
	"huyen_hoang_qua": "Huyền Hoàng Quả",
	"xich_tinh_linh_chi": "Xích Tinh Linh Chi",
	"hon_nguyen_dao_chi": "Hỗn Nguyên Đạo Chi",
	"thien_ha_ngoc_lien": "Thiên Hà Ngọc Liên",
}

static var _re_lt_unit: RegEx = null
static var _re_snake_id: RegEx = null

## Emitted when the user presses [Retry] on a `{ok: false}` Monument query error banner.
signal monument_retry_requested

## Optional layout height override (<= 0 reads the viewport height); used by tests and layout callers.
var layout_h: float = 0.0
## Reduced motion flag (also checks OS accessibility setting via [method is_reduced_motion]).
var reduced_motion: bool = false
var colourblind: bool = false
## Optional injectable OS reduced-motion probe returning tri-state int (-1, 0, 1).
var os_reduce_animation_probe: Callable = Callable()
## Optional pure-peek callback `(plot_index: int, herb_or_item_id: String) -> Dictionary` wired by MapScreen
## to `Advisor.evaluate_manual_sow()` (ADR-0006: zero session coupling inside AbodeScreen).
var manual_sow_evaluator: Callable = Callable()
## Optional pure-peek callback `(recipe_id_1: String, recipe_id_2: String, batch_count: int) -> Dictionary`
## wired by MapScreen to `GameQuery.quote_dual_furnace_alchemy()` (`T1-05`, `T2-06`, `Codex P2-07`).
var dual_furnace_quote_reader: Callable = Callable()
## Optional pure-peek callback `() -> Dictionary` wired by MapScreen to `GameQuery.cave_abode_extras_view()`
## (`T2-07`, `P2-3`: `array_scopes`, `tinh_tam_meditation`, `scavengeable_ruins`).
var abode_extras_reader: Callable = Callable()
## Optional retry callback invoked when pressing [Retry] on a failed Monument query.
var monument_retry_callback: Callable = Callable()
var _abode_extras: Dictionary = {}
var _array_scope_by_id: Dictionary = {}
var _armed: Dictionary = {}  # {action, args, text, key, return_key}
var _element_for: String = ""  # the share work whose element chooser is open ("" when none)
var _monument_picker_open: bool = true  # Inline chooser visibility for Unlocked Empty Monument slot
var _monument_pledge_open: bool = true  # Inline pledge stepper visibility for Active Funding Monument
var _monument_pledge_amount: int = 0
var _manual_sow_result: Dictionary = {}  # latest evaluate_manual_sow() result for interactive pre-sow check
var _manual_sow_plot: int = 0
var _manual_sow_target: String = ""
var _field_sow_selected: String = ""
var _plant_all_queue: Array[String] = []
var _plant_all_prev_free: int = -1
var _brew_batch_queue: Array = []  # Array of {rid: String, extra_arg: String} for FP-35 batch brewing
var _brew_batch_prev_total: int = -1
var _brew_batch_remaining: int = 0
var _brew_batch_attempts: int = 0
var _brew_batch_max_attempts: int = 0
var _alchemy_batch_qty: Dictionary = {}  # rid -> int (1, 3, 5, or 0 for Max)
var _active_jump_key: String = "home"
var _alchemy_filter: String = "all"  # "all" | "ready" | "breakthrough" | "cultivation" | "recovery"
var _alchemy_second_recipe: String = ""
var _jump_buttons: Dictionary = {}  # section key -> Button in A1b SectionJumpBar
var _jump_strip: Control = null
var _trigger_btns: Dictionary = {}  # return_key -> Control
var _hero_panel: PanelContainer = null
var _stat_tiles_grid: GridContainer = null
var _stat_tiles_min_w: float = 115.0
var _spirit_array_layer: Control = null
var _tracked_home_id: String = ""
var _tracked_formation_levels: Dictionary = {}
var _tracked_alchemy_brews: int = -1
var _tracked_field_occupied: int = -1
var _tracked_field_ripe: int = -1


func _exit_tree() -> void:
	_plant_all_queue.clear()
	_plant_all_prev_free = -1
	_clear_brew_batch()
	NonCombatVfxFx.cleanup_vfx_in(self)
	_spirit_array_layer = null
	_hero_panel = null
	_stat_tiles_grid = null
	_stat_tiles_min_w = 115.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		_plant_all_queue.clear()
		_plant_all_prev_free = -1
		_clear_brew_batch()
		NonCombatVfxFx.cleanup_vfx_in(self)


## True when Reduced Motion is active via settings or OS accessibility query.
func is_reduced_motion() -> bool:
	return _UI.is_reduced_motion(reduced_motion, os_reduce_animation_probe)


## Updates reduced-motion mode and refreshes any active spirit-array shader state in place.
func set_reduced_motion(on: bool) -> void:
	reduced_motion = on
	if not view.is_empty() and _hero_panel != null and is_instance_valid(_hero_panel):
		_sync_spirit_array_glow(view)


## Applies accessibility settings from [PlayerSettings].
func apply_player_settings(settings: PlayerSettings) -> void:
	if settings == null:
		return
	set_reduced_motion(bool(settings.value("reduced_motion")))


## Returns the currently mounted persistent spirit-array VFX layer (null when no formation is active).
func active_spirit_array_layer() -> Control:
	return _spirit_array_layer if (_spirit_array_layer != null and is_instance_valid(_spirit_array_layer)) else null


## Plays a non-blocking jade-amber array ignition celebration burst when a Cave Abode formation is built or upgraded.
func play_formation_upgrade_vfx() -> Control:
	return NonCombatVfxFx.play_radial_celebration(
		self,
		Vector2(0.5, 0.28),
		Color(0.42, 0.86, 0.62, 1.0),
		NonCombatVfxFx.TEX_JADE_RAIN,
		is_reduced_motion(),
		"NonCombatVfxFormationUpgrade"
	)


## Plays a non-blocking emerald-gold cauldron condensation flash when an Alchemy pill brew completes in the Abode.
func play_alchemy_brew_vfx(is_crit: bool = false) -> Control:
	var accent: Color = Color(0.95, 0.78, 0.28, 1.0) if is_crit else Color(0.34, 0.84, 0.56, 1.0)
	var flip_path: String = NonCombatVfxFx.TEX_GOLDEN_FURNACE if is_crit else NonCombatVfxFx.TEX_LOTUS_BLOOM
	return NonCombatVfxFx.play_radial_celebration(
		self,
		Vector2(0.5, 0.36),
		accent,
		flip_path,
		is_reduced_motion(),
		"NonCombatVfxAlchemyBrew"
	)


## True when compact mode is active or the viewport height is at or below [constant COMPACT_LAYOUT_H] (e.g. 1280x720).
func is_compact_height() -> bool:
	if compact:
		return true
	var vh: float = layout_h
	if vh <= 0.0 and is_inside_tree():
		vh = get_viewport_rect().size.y
	return vh > 0.0 and vh <= COMPACT_LAYOUT_H


## Window kind identifier for FullScreenHost routing (`"abode"`).
func kind() -> String:
	return "abode"


## Refreshes localized abode headers, works, and monument labels in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.refresh_locale()
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Localized title for the Cave Abode screen (appending the home place name when claimed).
func window_title(v: Dictionary) -> String:
	return _t("ui.abode.abode") + ((": " + str(v.home_place.name)) if bool(v.get("has_home", false)) else "")


## The armed confirm's action ("" when none), for tests.
func armed() -> String:
	return str(_armed.get("action", ""))


## Runs the AbodeScreen EscRouter unwind stack (UX R5):
## 1. Focused pledge SpinBox / active IME blur (InputGuards.is_text_input_active).
## 2. Top TooltipLayer level (when [param tooltip_layer] is supplied).
## 4a. Disarm armed Confirm in place (leaving open Inline chooser/stepper expanded).
## 4b. Collapse open Inline chooser (element chooser, Monument picker, or pledge stepper).
## 5. Return false so FullScreenHost emits back_requested.
func handle_escape(tooltip_layer: TooltipLayer = null) -> bool:
	var vp: Viewport = get_viewport()
	if InputGuards.is_text_input_active(vp):
		return InputGuards.cancel_text_input(vp)
	if tooltip_layer != null and tooltip_layer.is_open():
		tooltip_layer.close_top()
		return true
	return cancel_inline()


## Disarms any open confirmation in place without collapsing inline choosers or steppers.
func cancel_inline() -> bool:
	# 4a: Disarm armed Confirm in place WITHOUT collapsing an open Inline chooser / stepper.
	if not _armed.is_empty():
		var ret_key: String = str(_armed.get("return_key", ""))
		_armed = {}
		_rebuild()
		_focus_trigger(ret_key)
		return true
	# 4b: Collapse open Inline chooser (element chooser, pledge stepper, or eligible Monument picker).
	if _element_for != "":
		_element_for = ""
		_rebuild()
		return true
	if _monument_pledge_open and _has_funding_monument():
		_monument_pledge_open = false
		_rebuild()
		_focus_trigger("monument_pledge_toggle")
		return true
	if _monument_picker_open and _has_unlocked_empty_monument():
		_monument_picker_open = false
		_rebuild()
		_focus_trigger("monument_picker_toggle")
		return true
	return false


func _focus_trigger(ret_key: String) -> void:
	if ret_key == "" or not _trigger_btns.has(ret_key):
		return
	var c: Control = _trigger_btns[ret_key] as Control
	if is_instance_valid(c):
		focus_later(c)


func _has_funding_monument() -> bool:
	var gp: Dictionary = Dictionary(view.get("great_project", {}))
	var rec_v: Variant = gp.get("record", null)
	if not (rec_v is Dictionary):
		return false
	var rec: Dictionary = rec_v as Dictionary
	return str(rec.get("work_phase", "")) == "funding" and int(rec.get("rem_lt", 0)) > 0


func _has_unlocked_empty_monument() -> bool:
	var gp: Dictionary = Dictionary(view.get("great_project", {}))
	if not bool(gp.get("ok", false)) or not bool(gp.get("unlocked", false)):
		return false
	var rec_v: Variant = gp.get("record", null)
	var has_rec: bool = (
		(rec_v is Dictionary)
		and not (rec_v as Dictionary).is_empty()
		and (
			str((rec_v as Dictionary).get("kind", "")) != ""
			or str((rec_v as Dictionary).get("work_phase", "idle")) != "idle"
		)
	)
	return not has_rec and not Array(gp.get("candidate_kinds", [])).is_empty()


## Clears cross-session abode confirm, chooser, pledge, manual-sow, and VFX state on Load / New Game.
func reset_session() -> void:
	_armed.clear()
	_element_for = ""
	_monument_picker_open = true
	_monument_pledge_open = true
	_monument_pledge_amount = 0
	_manual_sow_result.clear()
	_manual_sow_plot = 0
	_manual_sow_target = ""
	_plant_all_queue.clear()
	_plant_all_prev_free = -1
	_clear_brew_batch()
	_alchemy_batch_qty.clear()
	_active_jump_key = "home"
	_jump_buttons.clear()
	_jump_strip = null
	_trigger_btns.clear()
	_g = null
	_into = null
	_col = null
	_hero_panel = null
	_stat_tiles_grid = null
	_stat_tiles_min_w = 115.0
	_spirit_array_layer = null
	_tracked_home_id = ""
	_tracked_formation_levels.clear()
	_tracked_alchemy_brews = -1
	_tracked_field_occupied = -1
	_tracked_field_ripe = -1
	NonCombatVfxFx.cleanup_vfx_in(self)
	super.reset_session()


## Number of remaining queued Spirit Field plots waiting for `[Plant All]` completion.
func pending_plant_all_count() -> int:
	return _plant_all_queue.size()


## Renders the Cave Abode view from [param v], syncing active spirit-array glow and firing ritual VFX on upgrades.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	if section != "":
		_active_jump_key = section
	super.show_view(v, section, is_locked)
	_detect_abode_ritual_transitions(v)
	_advance_plant_all_after_view(v)
	_advance_brew_batch_after_view(v)


## Highlights the matching section jump button and scrolls to [param key].
func jump_to(key: String) -> void:
	_active_jump_key = key
	if _jump_strip != null and is_instance_valid(_jump_strip):
		_UI.set_tab_strip_active(_jump_strip, key)
	else:
		var is_cmp: bool = is_compact_height()
		for k in _jump_buttons:
			var b: Button = _jump_buttons[k] as Button
			if is_instance_valid(b):
				var is_act: bool = str(k) == key
				b.button_pressed = is_act
				_UI.style_active_tab(b, is_act, is_cmp)
	super.jump_to(key)


var _g: VBoxContainer = null  # the wood ground of this build
var _into: Control = null  # the inset the builders write into


## Returns the first interactive focus control, skipping non-interactive section headings (no stray Label focus box).
func first_focus() -> Control:
	var base_f: Control = super.first_focus()
	if base_f != null and base_f.focus_mode != Control.FOCUS_NONE:
		return base_f
	if _jump_buttons.has(_active_jump_key):
		var active_jb: Control = _jump_buttons[_active_jump_key] as Control
		if active_jb != null and is_instance_valid(active_jb) and active_jb.focus_mode != Control.FOCUS_NONE:
			return active_jb
	for jk in _jump_buttons:
		var jb: Control = _jump_buttons[jk] as Control
		if jb != null and is_instance_valid(jb) and jb.focus_mode != Control.FOCUS_NONE:
			return jb
	for k in _heading_order:
		var h: Control = _headings.get(k) as Control
		if h != null and h.focus_mode != Control.FOCUS_NONE:
			return h
	return null


func _sec(key: String, title: String) -> void:
	_into = section_in(_col if _col != null else _g, key, title)
	var sec_h: Control = _headings.get(key) as Control
	if sec_h != null:
		# Prevent Godot's default unstyled pale blue-grey Label focus outline on section headers (e.g. SPIRIT FIELD · PLOTS).
		sec_h.focus_mode = Control.FOCUS_NONE
	if _into.get_parent() is Control:
		(_into.get_parent() as Control).name = "Section_" + key
	if is_compact_height():
		_into.add_theme_constant_override("separation", 3)
		if _into.get_parent() is PanelContainer:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 7.0, 2)
			sb.content_margin_top = 5.0
			sb.content_margin_bottom = 5.0
			(_into.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)


var _col: VBoxContainer = null  # the column the sections go into (two columns when wide)


## Two columns on a full screen (weak-point review 2026-11-24: "a narrow column hiding the whole map"): your home and
## clamps on the left; works on the right. When works are empty or few (<= 1, e.g. a starting room), Build a work moves
## under Works in the right column so both columns balance vertically and all Build cards stay unclipped at 1080p.
func column_width() -> int:
	return 900 if compact else 1440


func _sync_stat_tiles_columns() -> void:
	if _stat_tiles_grid == null or not is_instance_valid(_stat_tiles_grid):
		return
	var enc_ctrl: Control = scroll if scroll != null else self
	var w: float = (
		(enc_ctrl.size.x - 24.0) if (scroll != null and enc_ctrl.size.x > 120.0)
		else ((size.x - 48.0) if size.x > 140.0 else 0.0)
	)
	if w <= 10.0:
		return
	var h_sep: float = float(_stat_tiles_grid.get_theme_constant(&"h_separation"))
	var needed_4: float = maxf(480.0, _stat_tiles_min_w * 4.0 + h_sep * 3.0)
	var cap: int = int(floor((w + h_sep) / maxf(1.0, _stat_tiles_min_w + h_sep)))
	var target_cols: int = 4 if (w >= needed_4 and cap >= 4) else (2 if cap >= 2 else 1)
	if _stat_tiles_grid.columns != target_cols:
		_stat_tiles_grid.columns = target_cols


func _columns(build_in_right: bool = false) -> Array:
	if compact:
		return [_g, _g]
	var compact_h: bool = is_compact_height()
	var cols := _UI.hbox(_g, 10 if compact_h else 12, "Columns")
	var out: Array = []
	for i in 2:
		var c := _UI.vbox(cols, 6 if compact_h else 8, "LeftCol" if i == 0 else "RightCol", true)
		c.size_flags_stretch_ratio = (1.0 if i == 0 else 1.15) if build_in_right else (1.15 if i == 0 else 1.0)
		out.append(c)
	return out


func _ln(text: String) -> Label:
	return line(text, _into if _into != null else body)


func _rw(label: String, value: String, tip: Variant = null) -> HBoxContainer:
	return row(label, value, tip, _into)


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


func _away_reason() -> String:
	if locked:
		return _t("ui.window.locked_event_waits")
	if bool(view.get("has_home", false)) and not bool(view.get("here", false)):
		return _t("ui.abode.you_are_away_travel_home_to_change_it")
	return ""


func _build() -> void:
	_jump_buttons.clear()
	_jump_strip = null
	_trigger_btns.clear()
	_hero_panel = null
	_stat_tiles_grid = null
	_stat_tiles_min_w = 115.0
	_spirit_array_layer = null
	var v: Dictionary = view
	_abode_extras = _resolve_abode_extras(v)
	_array_scope_by_id.clear()
	for raw_sc in Array(_abode_extras.get("array_scopes", [])):
		if raw_sc is Dictionary:
			var scd: Dictionary = raw_sc as Dictionary
			var scid: String = str(scd.get("id", ""))
			if scid != "":
				_array_scope_by_id[scid] = scd
	var compact_h: bool = is_compact_height()
	add_theme_constant_override("separation", 3 if compact_h else 6)
	header.add_theme_constant_override("separation", 2 if compact_h else 4)
	header.visible = true
	if get_child_count() > 1 and get_child(1) is HSeparator:
		(get_child(1) as HSeparator).visible = true
	var head := _UI.wlbl(header, "", 0, null, &"HeadingLabel")
	_g = Illustrated.ground(body, 5 if compact_h else 8)
	if compact_h and _g.get_parent() is PanelContainer:
		var gsb := Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 6.0, 2)
		gsb.content_margin_top = 4.0
		gsb.content_margin_bottom = 4.0
		(_g.get_parent() as PanelContainer).add_theme_stylebox_override("panel", gsb)
	_into = _g
	_col = null
	if not bool(v.get("has_home", false)):
		head.text = _t("ui.abode.you_have_no_home_yet")
		_build_no_home(v)
		return
	var ab: bool = str(v.get("kind", "")) == "abode"
	head.text = (
		"%s · %s"
		% [
			str(v.home_place.name),
			(
				_t("ui.abode.cave_abode_ong_phu")
				if ab
				else (_t("ui.abode.starting_room") if bool(v.get("origin", false)) else _t("ui.abode.residence"))
			)
		]
	)
	head.visible = false  # the banner carries the name and kind
	var cost_txt: String = ""
	if ab:
		cost_txt = " · " + _t("ui.abode.upkeep_linh_thach_a_season", {"p0": HudReadouts.stones_text(float(v.upkeep))})
	elif int(v.get("rent_paid", 0)) > 0:
		cost_txt = " · " + _t("ui.abode.rent_linh_thach_a_season", {"p0": HudReadouts.stones_text(float(v.rent_paid))})
	var summary_meta_txt: String = (
		_t("ui.abode.grade_of_slots", {"p0": int(v.grade), "p1": int(v.used), "p2": int(v.slots)})
		+ cost_txt
		+ (
			(" · " + _t("ui.abode.raising_to_grade_next_season", {"p0": int(v.pending)}))
			if int(v.get("pending", 0)) > 0
			else ""
		)
	)
	var summary_meta := _UI.lbl(header, summary_meta_txt, 0, null, false, &"", "AbodeTopSummaryMeta")
	summary_meta.visible = false
	summary_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var has_header_banner: bool = false
	if int(v.get("pending", 0)) > 0:
		var pend_txt: String = _t("ui.abode.raising_to_grade_next_season", {"p0": int(v.pending)})
		var pend_row := _UI.hbox(header, 5, "PendingGradeRow")
		_add_sym_icon(pend_row, "sym_time", 15)
		_UI.wlbl(pend_row, pend_txt, 14, Illustrated.GILT, &"", "", true)
		has_header_banner = true
	if int(v.get("unpaid", 0)) > 0:
		var unpaid_n: int = int(v.unpaid)
		var u_msg: String = _fix_plural(
			(
				_t("ui.abode.upkeep_unpaid_for_season_s_upkept_works_may", {"p0": unpaid_n})
				if int(v.get("grade", 1)) <= 1
				else _t("ui.abode.upkeep_unpaid_for_season_s_the_abode_falls_a", {"p0": unpaid_n})
			),
			unpaid_n
		)
		header.add_child(_warning_row(u_msg))
		has_header_banner = true
	if not bool(v.get("here", false)):
		var away_msg: String = _t("ui.abode.you_are_away_at_changes_need_you_here", {"p0": str(v.get("at", ""))})
		var away_sb := _UI.sb(Color("#E9D7AC"), Illustrated.BRASS, 1, 3, 8.0, 4.0)
		away_sb.border_width_left = 3
		var away_banner := _UI.panel(header, away_sb, "AwayBanner", true)
		var away_row: HBoxContainer = _UI.header_meta_bar(away_banner, &"paper")
		away_row.name = "AwayStatusRow"
		away_row.add_theme_constant_override(&"separation", 8)
		away_row.add_child(lock_badge({"title": _t("ui.abode.away_from_home"), "summary": away_msg}, _loc()))
		_UI.wlbl(away_row, away_msg, 13, Illustrated.INK, &"", "AwayStatusLabel", true)
		has_header_banner = true
	header.visible = has_header_banner
	if get_child_count() > 1 and get_child(1) is HSeparator:
		(get_child(1) as HSeparator).visible = has_header_banner
	var has_gp_section: bool = v.has("great_project")
	var fp: Dictionary = Dictionary(v.get("field_plots", {}))
	var alch: Dictionary = Dictionary(v.get("alchemy", {}))
	var has_fp: bool = not fp.is_empty()
	var has_alch: bool = not alch.is_empty()
	_build_hero(v, ab, has_gp_section, has_fp, has_alch)
	var works: Array = Array(v.get("works", []))
	var pp: Dictionary = Dictionary(v.get("plant_plan", {}))
	var has_pp: bool = (
		not pp.is_empty()
		and (bool(pp.get("has_recipe", false)) or str(pp.get("recipe_id", "")) != "" or int(pp.get("n_plots", 0)) > 0)
	)
	var build_in_right: bool = has_gp_section or (works.size() <= 1 and not has_pp)
	var two: Array = _columns(build_in_right and not has_gp_section)
	_col = two[0]
	if has_fp:
		_build_spirit_field(v, fp)
	if has_pp:
		_build_plant_plan(v, pp)
	# Home
	_sec("home", _t("ui.outliner.home"))
	var nx: Dictionary = v.get("next", {})
	if not ab:
		_ln(_t("ui.abode.a_residence_s_grade_is_fixed_rent_or_buy_a_b"))
	elif nx.is_empty():
		_ln(_t("ui.abode.the_highest_grade"))
	else:
		var nx_txt: String = _t(
			"ui.abode.next_grade_d_s_linh_thach_d_slots_a_season_s",
			{
				"p0": int(nx.grade),
				"p1": HudReadouts.stones_text(float(nx.cost)),
				"p2": int(nx.slots),
				"p3": "" if bool(nx.realm_ok) else " (" + _t("ui.abode.needs_a_higher_realm") + ")"
			}
		)
		_UI.rtxt(_into, _replace_lt_with_icon(nx_txt, 14), 14, Illustrated.INK, true, "NextGradeLine", false, nx_txt)
		if str(_armed.get("action", "")) == "raise_abode":
			_confirm_rows()
		else:
			var why: String = _away_reason()
			if why == "" and not bool(nx.realm_ok):
				why = _t("ui.abode.needs_a_higher_realm")
			if why == "" and int(v.get("pending", 0)) > 0:
				why = _t("ui.abode.already_being_raised")
			_act(_t("ui.abode.raise_to_grade", {"p0": int(nx.grade)}), _into, why, {"action": "raise_abode", "args": [], "text": _t("ui.abode.raise_the_abode_to_grade_linh_thach_now_it_t", {"p0": int(nx.grade), "p1": HudReadouts.stones_text(float(nx.cost))})}).name = "RaiseGrade"
	var dens: Dictionary = v.get("density", {})
	var dl := _rw(
		_t("ui.abode.density_at_home"),
		(
			num(float(dens.get("total", 0.0)))
			+ (
				(" (" + _t("ui.abode.works_add", {"p0": num(float(dens.works))}) + ")")
				if float(dens.get("works", 0.0)) > 0.0
				else ""
			)
		),
		{
			"title": _t("ui.abode.density_at_home"),
			"fact": num(float(dens.get("total", 0.0))),
			"summary": _t("ui.abode.the_qi_density_you_cultivate_in_at_home_the"),
			"lines": Array(dens.get("lines", []))
		}
	)
	dl.name = "Density"
	var leave := _UI.btn(
		_into,
		_t("ui.abode.leave_this_home"),
		Callable(),
		"Leave",
		&"",
		Vector2.ZERO,
		{
			"title": _t("ui.abode.leave_this_home"),
			"summary": _t("ui.abode.not_in_the_game_yet_a_home_is_left_when_you")
		},
		true
	)
	_UI.ctl(leave, {"a11y": _t("ui.abode.leave_this_home_not_in_the_game_yet"), "sfh": Control.SIZE_SHRINK_BEGIN})
	_style_disabled_button(leave)
	# Solo Tĩnh Tâm Điều Tức meditation card & Nearby Ancient Ruins scavenge action (T2-07)
	_build_abode_extras_cards(_into)
	# Works: sits in LeftCol when an Own-Ground Monument occupies RightCol so both columns stay richly balanced;
	# otherwise sits in RightCol.
	_col = two[0] if has_gp_section else two[1]
	_sec("works", _t("ui.abode.works", {"p0": works.size()}))
	if works.any(func(w): return bool(w.dormant)):
		_into.add_child(_warning_row(_t("ui.abode.a_slot_is_short_so_a_work_sleeps_choose_whic")))
	if works.is_empty():
		_ln(_t("ui.abode.none_yet_build_one_below"))
	for w in works:
		_work_row(w)
	# Clamps
	_col = two[0]
	_sec("clamps", _clamps_display_label())
	var clamps: Array = Array(v.get("clamps", []))
	if clamps.is_empty():
		_ln(_t("ui.abode.none_no_cap_holds_a_gain_back"))
	for c in clamps:
		# the player reads the cap in plain language; the GDD formula it comes from goes to the tooltip
		var parsed: Dictionary = format_clamp_line(str(c))
		var cl := _ln("  " + str(parsed.text))
		if str(parsed.ref) != "":
			TooltipLayer.set_tip(
				cl,
				{
					"title": _t("ui.abode.a_cap_holds_this_gain_back"),
					"summary": _t("ui.abode.from_cave_abode_md", {"p0": str(parsed.ref)})
				}
			)
	# Phase-2 Own-Ground Monument (top of RightCol when present, paired with Works in LeftCol so LeftCol never voids)
	if has_gp_section:
		_col = two[1]
		var gp_raw: Variant = v.get("great_project", {})
		_build_monument(v, gp_raw as Dictionary if gp_raw is Dictionary else {"ok": false, "error": "invalid_payload"})
	# Build a work: sits below Monument in RightCol when Monument is present, or balances into RightCol when works <= 1
	_col = two[1] if build_in_right else two[0]
	_sec("build", _t("ui.abode.build_a_work"))
	var cat: Array = Array(v.get("catalogue", []))
	if cat.is_empty():
		_ln(_t("ui.abode.every_home_work_is_built"))
	for c in cat:
		_catalogue_row(c)
	if has_alch:
		_col = two[1]
		_build_alchemy_cauldron(v, alch)
	_col = two[0]
	if not Array(v.get("rent", [])).is_empty():
		_build_rent(v)
	if not (v.get("claim", {}) as Dictionary).is_empty():
		_build_claim(v)


# The banner: the home place's own painting (the place catalogue) with its name, then the grade, slots, upkeep and
# density as icon tiles (the illustrated windows, user 2026-11-24), plus the A1b Section Jump bar when Monument/Field/Alchemy is active.
func _build_hero(v: Dictionary, ab: bool, has_gp_section: bool = false, has_fp: bool = false, has_alch: bool = false) -> void:
	var compact_h: bool = is_compact_height()
	var hp: Dictionary = v.get("home_place", {})
	var hero_h: float = HERO_HEIGHT_COMPACT if compact_h else HERO_HEIGHT_FULL
	var hero: PanelContainer = Illustrated.framed(
		PortraitPicker.place_painting(int(hp.get("art", -1))),
		Vector2(0, hero_h),
		str(hp.get("name", "")),
		false,
		_loc(),
		true
	)
	hero.name = "Hero"
	_UI.ctl(hero, {"fm": Control.FOCUS_NONE, "a11y": ""})
	_g.add_child(hero)
	_hero_panel = hero
	_sync_spirit_array_glow(v)
	var plate := PanelContainer.new()
	var plate_sb: StyleBoxFlat = Illustrated.box(Color(0.06, 0.05, 0.04, 0.86), Illustrated.BRASS, 2, 10.0, 2)
	if compact_h:
		plate_sb.content_margin_left = 8.0
		plate_sb.content_margin_right = 8.0
		plate_sb.content_margin_top = 4.0
		plate_sb.content_margin_bottom = 4.0
	_UI.ctl(plate, {"sb": plate_sb, "sfh": Control.SIZE_SHRINK_BEGIN, "sfv": Control.SIZE_SHRINK_END})
	var nm := _UI.lbl(
		null,
		(
			str(hp.get("name", ""))
			+ "  ·  "
			+ (
				_t("ui.abode.cave_abode_ong_phu")
				if ab
				else (_t("ui.abode.starting_room") if bool(v.get("origin", false)) else _t("ui.abode.residence"))
			)
		),
		0,
		Illustrated.BONE,
		false,
		&"TitleLabel"
	)
	if compact_h:
		nm.add_theme_font_size_override("font_size", 18)
	plate.add_child(nm)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12 if compact_h else 18)
	pad.add_theme_constant_override("margin_bottom", 8 if compact_h else 14)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(plate)
	hero.add_child(pad)
	if bool(v.get("here", false)):
		var here_pad := MarginContainer.new()
		here_pad.name = "HeroHerePad"
		here_pad.add_theme_constant_override("margin_top", 8 if compact_h else 12)
		here_pad.add_theme_constant_override("margin_right", 12 if compact_h else 16)
		here_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var here_badge := PanelContainer.new()
		here_badge.name = "HeroHereBadge"
		var hb_sb: StyleBoxFlat = Illustrated.box(Color(0.07, 0.22, 0.15, 0.92), Illustrated.BRASS, 1, 8.0, 3)
		hb_sb.content_margin_top = 3.0 if compact_h else 4.0
		hb_sb.content_margin_bottom = 3.0 if compact_h else 4.0
		_UI.ctl(here_badge, {"sb": hb_sb, "sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_BEGIN, "mf": Control.MOUSE_FILTER_IGNORE})
		var hb_row := _UI.hbox(here_badge, 5)
		hb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_add_sym_icon(hb_row, "sym_check_ok", 14)
		var here_txt: String = _t("ui.abode.you_are_here").strip_edges().trim_suffix(".")
		var hb_lbl := _UI.lbl(hb_row, here_txt, 12 if compact_h else 13, Color("#F6EAD0"))
		hb_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		here_badge.accessibility_name = here_txt
		here_pad.add_child(here_badge)
		hero.add_child(here_pad)
	var cost: String = (
		HudReadouts.stones_text(float(v.get("upkeep", 0)))
		if ab
		else HudReadouts.stones_text(float(v.get("rent_paid", 0)))
	)
	var cost_label: String = _t("ui.abode.upkeep") if ab else _t("ui.abode.rent")
	var cost_val_s: String = "%s / %s" % [cost, _t("ui.abode.season_2")]
	var dens_val_s: String = num(float(v.get("density", {}).get("total", 0.0)), _loc())
	var dens_d: Dictionary = Dictionary(v.get("density", {}))
	var dens_tip: Dictionary = (
		structured_breakdown_tip(
			_t("ui.abode.density_at_home"),
			{
				"total": float(dens_d.get("total", 0.0)),
				"steps": Array(dens_d.get("breakdown_steps", dens_d.get("steps", [])))
			},
			_t("ui.abode.the_qi_density_you_cultivate_in_at_home_the"),
			_loc()
		)
		if (dens_d.has("breakdown_steps") or dens_d.has("steps"))
		else {
			"title": _t("ui.abode.density_at_home"),
			"fact": dens_val_s,
			"summary": _t("ui.abode.the_qi_density_you_cultivate_in_at_home_the"),
			"lines": Array(dens_d.get("lines", []))
		}
	)
	var kpi_items: Array = [
		{
			"name": "GradeTile",
			"icon": "res://assets/icons/hud/res_sect.png",
			"label": _t("ui.abode.grade"),
			"value": "%d" % int(v.get("grade", 1)),
			"a11y": "%s %d" % [_t("ui.abode.grade"), int(v.get("grade", 1))],
			"tip": {
				"title": _t("ui.abode.grade"),
				"fact": "%d" % int(v.get("grade", 1)),
				"summary": _t("ui.abode.each_work_takes_one_slot_the_grade_sets_the")
			},
		},
		{
			"name": "SlotsTile",
			"icon_id": "building:gathering_array",
			"label": _t("ui.abode.slots"),
			"value": "%d / %d" % [int(v.get("used", 0)), int(v.get("slots", 0))],
			"a11y": "%s %d / %d" % [_t("ui.abode.slots"), int(v.get("used", 0)), int(v.get("slots", 0))],
			"tip": {
				"title": _t("ui.abode.slots"),
				"fact": "%d / %d" % [int(v.get("used", 0)), int(v.get("slots", 0))],
				"summary": _t("ui.abode.each_work_takes_one_slot_the_grade_sets_the")
			},
		},
		{
			"name": "UpkeepTile",
			"icon": "res://assets/icons/hud/res_linh_thach.png",
			"label": cost_label,
			"value": cost_val_s,
			"a11y": "%s %s" % [cost_label, cost_val_s],
			"tip": {
				"title": cost_label,
				"fact": cost_val_s,
				"summary": _t("ui.abode.grade_and_slots")
			},
		},
		{
			"name": "DensityTile",
			"icon": "res://assets/icons/hud/res_cultivation.png",
			"label": _t("ui.abode.density"),
			"value": dens_val_s,
			"a11y": "%s %s" % [_t("ui.abode.density"), dens_val_s],
			"tip": dens_tip,
		},
	]
	# Compact 52 px 4-column brass KPI strip (R-6 / R-7): measures enclosing container width and obeys 115/140 tile floors.
	var enc_ctrl: Control = scroll if scroll != null else self
	var avail_kpi_w: float = (
		(scroll.size.x - 24.0) if (scroll != null and scroll.size.x > 120.0)
		else ((size.x - 48.0) if size.x > 140.0 else (float(column_width()) - 48.0))
	)
	var tile_min_w: float = 115.0 if (compact or compact_h) else 140.0
	var tiles: GridContainer = Illustrated.responsive_stat_grid(_g, kpi_items, avail_kpi_w, tile_min_w, 4)
	tiles.name = "StatTiles"
	tiles.add_theme_constant_override(&"h_separation", 6)
	tiles.add_theme_constant_override(&"v_separation", 4)
	for t in tiles.get_children():
		var tp := t as PanelContainer
		if tp == null:
			continue
		var tsb := Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 5.0, 3)
		tsb.border_width_bottom = 2
		tsb.content_margin_left = 7.0
		tsb.content_margin_right = 7.0
		tsb.content_margin_top = 4.0
		tsb.content_margin_bottom = 4.0
		tp.add_theme_stylebox_override(&"panel", tsb)
		tp.custom_minimum_size = Vector2(tile_min_w, 52.0)
		var sv: Label = tp.find_child("StatValue", true, false) as Label
		if sv != null:
			sv.name = "TileValue"
			sv.autowrap_mode = TextServer.AUTOWRAP_OFF
			sv.clip_text = true
			sv.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var sl: Label = tp.find_child("StatLabel", true, false) as Label
		if sl != null:
			sl.name = "TileLabel"
			sl.autowrap_mode = TextServer.AUTOWRAP_OFF
			sl.clip_text = true
			sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var sic: TextureRect = tp.find_child("StatIcon", true, false) as TextureRect
		if sic != null:
			sic.name = "TileIcon"
			sic.custom_minimum_size = Vector2(24.0, 24.0)
	_stat_tiles_grid = tiles
	_stat_tiles_min_w = tile_min_w
	if not enc_ctrl.resized.is_connected(_sync_stat_tiles_columns):
		enc_ctrl.resized.connect(_sync_stat_tiles_columns)
	# A1b Section Jump Bar via canonical R-3 WindowUiHelpers.tab_strip() with painted building art (R-3, R-4).
	if has_gp_section or has_fp or has_alch:
		var works_count: int = Array(v.get("works", [])).size()
		var jumps: Array = [["home", _t("ui.outliner.home")]]
		if has_fp:
			jumps.append(["field", _t("ui.abode.spirit_field_tab")])
		if has_alch:
			jumps.append(["alchemy", _t("ui.abode.alchemy_cauldron_tab")])
		jumps.append(["clamps", _clamps_display_label()])
		jumps.append(["build", _t("ui.abode.build_a_work")])
		jumps.append(["works", _t("ui.abode.works", {"p0": works_count})])
		if has_gp_section:
			jumps.append(["monument", _t("ui.abode.monument.tab_label")])
		var valid_keys: Array[String] = []
		var tab_specs: Array = []
		for pair_v in jumps:
			var pair: Array = pair_v as Array
			var jk: String = str(pair[0])
			var jlbl: String = str(pair[1])
			valid_keys.append(jk)
			tab_specs.append(
				{
					"id": jk,
					"name": "Jump_" + jk,
					"label": jlbl,
					"icon_id": str(JUMP_TAB_ICONS.get(jk, "")),
					"a11y": _t("ui.province.jump_to", {"p0": jlbl}),
				}
			)
		if not (_active_jump_key in valid_keys) and not valid_keys.is_empty():
			_active_jump_key = valid_keys[0]
		var jbar: Control = _UI.tab_strip(header, tab_specs, _active_jump_key, jump_to, compact_h)
		jbar.name = "SectionJumpBar"
		_jump_strip = jbar
		_jump_buttons = Dictionary(jbar.get_meta(&"tab_buttons", {}))
		header.visible = true
		if get_child_count() > 1 and get_child(1) is HSeparator:
			(get_child(1) as HSeparator).visible = true


static func _formation_array_tint(primary_id: String) -> Color:
	var clean: String = primary_id.to_lower()
	if clean.contains("dan") or clean.contains("khi_lo") or clean.contains("hoa"):
		return Color(0.92, 0.72, 0.34, 1.0)
	if clean.contains("ho_son") or clean.contains("tinh_tam") or clean.contains("phu"):
		return Color(0.40, 0.76, 0.92, 1.0)
	if clean.contains("huyet") or clean.contains("sat"):
		return Color(0.84, 0.36, 0.32, 1.0)
	return Color(0.36, 0.84, 0.64, 1.0)


func _sync_spirit_array_glow(v: Dictionary) -> void:
	if _hero_panel == null or not is_instance_valid(_hero_panel):
		_spirit_array_layer = null
		return
	var active_count: int = 0
	var max_tier: int = 0
	var primary_id: String = ""
	for raw_w in Array(v.get("works", [])):
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = raw_w as Dictionary
		if str(w.get("kind", "")) != "array":
			continue
		if bool(w.get("dormant", false)):
			continue
		var lv: int = int(w.get("eff", w.get("level", 0)))
		if lv <= 0:
			lv = int(w.get("level", 0))
		if lv <= 0:
			continue
		active_count += 1
		var wid: String = str(w.get("id", ""))
		if wid == "tu_linh" or lv > max_tier:
			if wid == "tu_linh" or primary_id != "tu_linh":
				primary_id = wid
		max_tier = maxi(max_tier, lv)
	if active_count <= 0:
		if _spirit_array_layer != null and is_instance_valid(_spirit_array_layer):
			NonCombatVfxFx.cleanup_vfx_in(_hero_panel)
		_spirit_array_layer = null
		return
	var tier_level: int = clampi(max_tier + (1 if active_count >= 3 else 0), 1, 5)
	var tint: Color = _formation_array_tint(primary_id)
	_spirit_array_layer = NonCombatVfxFx.attach_spirit_array_layer(_hero_panel, tint, tier_level, is_reduced_motion())


func _detect_abode_ritual_transitions(v: Dictionary) -> void:
	if not bool(v.get("has_home", false)):
		_tracked_home_id = ""
		_tracked_formation_levels.clear()
		_tracked_alchemy_brews = -1
		return
	var hp: Dictionary = v.get("home_place", {}) if v.get("home_place") is Dictionary else {}
	var home_id: String = str(hp.get("id", hp.get("name", "")))
	var cur_levels: Dictionary = {}
	for raw_w in Array(v.get("works", [])):
		if raw_w is Dictionary and str((raw_w as Dictionary).get("kind", "")) == "array":
			var w: Dictionary = raw_w as Dictionary
			cur_levels[str(w.get("id", ""))] = int(w.get("level", 0))
	var cur_brews: int = int(v.get("alchemy_brew_count", -1))
	var explicit_brew: bool = bool(v.get("alchemy_brew_completed", false))
	var brew_crit: bool = bool(v.get("alchemy_brew_crit", false))
	var fp_v: Variant = v.get("field_plots", null)
	var cur_field_occ: int = -1
	var cur_field_ripe: int = -1
	if fp_v is Dictionary and not (fp_v as Dictionary).is_empty():
		var fpd: Dictionary = fp_v as Dictionary
		if fpd.has("occupied_count"):
			cur_field_occ = int(fpd.get("occupied_count", 0))
		else:
			cur_field_occ = 0
			for raw_p in Array(fpd.get("plots", [])):
				if raw_p is Dictionary and bool((raw_p as Dictionary).get("occupied", false)):
					cur_field_occ += 1
		if fpd.has("ripe_count"):
			cur_field_ripe = int(fpd.get("ripe_count", 0))
		else:
			cur_field_ripe = 0
			for raw_p in Array(fpd.get("plots", [])):
				if raw_p is Dictionary and bool((raw_p as Dictionary).get("ripe", false)):
					cur_field_ripe += 1

	if home_id != "" and home_id == _tracked_home_id:
		var formation_upgraded: bool = false
		for fid in cur_levels:
			if int(cur_levels[fid]) > int(_tracked_formation_levels.get(fid, 0)):
				formation_upgraded = true
				break
		if formation_upgraded:
			play_formation_upgrade_vfx()
		var count_brew: bool = cur_brews >= 0 and _tracked_alchemy_brews >= 0 and cur_brews > _tracked_alchemy_brews
		var legacy_explicit: bool = cur_brews < 0 and explicit_brew
		if count_brew or legacy_explicit:
			play_alchemy_brew_vfx(brew_crit)
		var field_harvested: bool = (
			(cur_field_occ >= 0 and _tracked_field_occupied >= 0 and cur_field_occ < _tracked_field_occupied)
			or (cur_field_ripe >= 0 and _tracked_field_ripe >= 0 and cur_field_ripe < _tracked_field_ripe)
		)
		if field_harvested:
			NonCombatVfxFx.play_field_harvest_vfx(self, is_reduced_motion())
	elif cur_brews < 0 and explicit_brew:
		play_alchemy_brew_vfx(brew_crit)

	_tracked_home_id = home_id
	_tracked_formation_levels = cur_levels
	_tracked_alchemy_brews = cur_brews
	_tracked_field_occupied = cur_field_occ
	_tracked_field_ripe = cur_field_ripe


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 4) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _add_sym_icon(parent: Control, sym_id: String, px: int = 16, node_name: String = "") -> TextureRect:
	if sym_id == "":
		return null
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return null
	var tr: TextureRect = _UI.tex_rect(
		parent, t, Vector2(px, px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, node_name
	)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func _add_corner_flourishes(host: Control) -> void:
	var c_tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
	if c_tex == null:
		return
	var corners := Control.new()
	corners.name = "CornerFlourishes"
	corners.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	corners.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spec in [
		["CornerTL", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 20.0, 20.0, false, false],
		["CornerTR", 1.0, 0.0, 1.0, 0.0, -20.0, 0.0, 0.0, 20.0, true, false],
		["CornerBL", 0.0, 1.0, 0.0, 1.0, 0.0, -20.0, 20.0, 0.0, false, true],
		["CornerBR", 1.0, 1.0, 1.0, 1.0, -20.0, -20.0, 0.0, 0.0, true, true],
	]:
		var c := TextureRect.new()
		c.name = str(spec[0])
		c.texture = c_tex
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		c.anchor_left = float(spec[1])
		c.anchor_top = float(spec[2])
		c.anchor_right = float(spec[3])
		c.anchor_bottom = float(spec[4])
		c.offset_left = float(spec[5])
		c.offset_top = float(spec[6])
		c.offset_right = float(spec[7])
		c.offset_bottom = float(spec[8])
		c.flip_h = bool(spec[9])
		c.flip_v = bool(spec[10])
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corners.add_child(c)
	host.add_child(corners)


static func _decorate_abode_line(raw: String, fs: int, fallback_sym: String = "", add_time: bool = false) -> String:
	var bb: String = UiSymbols.auto_decorate_line(raw, fs, true, false)
	var px: int = UiSymbols.icon_px(fs)
	if fallback_sym != "" and not bb.contains("[img "):
		var ic: String = UiSymbols.bb(fallback_sym, px)
		if ic != "":
			bb = "%s %s" % [ic, bb]
	if add_time and not bb.contains("sym_time.png"):
		var t_ic: String = UiSymbols.bb("sym_time", px)
		if t_ic != "":
			var low: String = bb.to_lower()
			var at_s: int = low.find("season")
			if at_s < 0:
				at_s = low.find("mùa")
			if at_s > 0:
				bb = bb.substr(0, at_s) + t_ic + " " + bb.substr(at_s)
	return bb


static func _decorate_abode_summary(raw: String, fs: int) -> String:
	var px: int = UiSymbols.icon_px(fs)
	var parts: PackedStringArray = raw.split(" · ", false)
	var out: PackedStringArray = PackedStringArray()
	for i in parts.size():
		var seg: String = str(parts[i])
		if i == 0:
			var ic: String = UiSymbols.bb("win_abode", px)
			var esc: String = UiSymbols.escape_bbcode(seg)
			out.append(("%s %s" % [ic, esc]) if ic != "" else esc)
		else:
			out.append(_decorate_abode_line(seg, fs, "building:spirit_fields", true))
	return " · ".join(out)


func _clamps_display_label() -> String:
	return _t("ui.abode.clamps").replace("Clamps", "Caps")


static func _ensure_abode_regexes() -> void:
	if _re_lt_unit == null:
		_re_lt_unit = RegEx.new()
		_re_lt_unit.compile("(?i)(\\d[\\d,.]*)\\s*(?:Spirit\\s+Stones?|Linh\\s+Thạch|LT)\\b")
	if _re_snake_id == null:
		_re_snake_id = RegEx.new()
		_re_snake_id.compile("^[a-z][a-z0-9]*(?:_[a-z0-9]+)+$")


## Resolves raw snake_case herb IDs (e.g. "hoa_linh_chi" -> "Hỏa Linh Chi") with a general Title Case fallback.
static func _humanize_herb_id(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s == "":
		return ""
	var low: String = s.to_lower()
	if HERB_DISPLAY_NAMES.has(low):
		return str(HERB_DISPLAY_NAMES[low])
	_ensure_abode_regexes()
	if _re_snake_id.search(s) != null:
		var parts: PackedStringArray = s.split("_", false)
		var words: PackedStringArray = PackedStringArray()
		for p in parts:
			words.append(p.capitalize())
		return " ".join(words)
	return s


## Resolves herb IDs inside queue tokens such as "hoa_linh_chi (5y)" -> "Hỏa Linh Chi (5y)".
static func _humanize_herb_token(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s == "":
		return ""
	var paren: int = s.find(" (")
	if paren > 0:
		var head: String = s.substr(0, paren).strip_edges()
		var tail: String = s.substr(paren)
		return _humanize_herb_id(head) + tail
	return _humanize_herb_id(s)


static func _strip_formula_symbols(raw: String) -> String:
	return (
		raw.replace(" (B_remaining)", "")
		.replace("(B_remaining)", "")
		.replace(" (P_none)", "")
		.replace("(P_none)", "")
		.replace(" (h = 0)", "")
		.replace("(h = 0)", "")
		.replace("B_remaining = ", "Brews left: ")
		.replace("P_none = ", "Empty-plot risk: ")
		.strip_edges()
	)


static func _fix_plural(raw: String, n: int) -> String:
	var s: String = raw
	s = s.replace("step(s)", "step" if n == 1 else "steps")
	s = s.replace("brew(s)", "brew" if n == 1 else "brews")
	s = s.replace("PLOT(S)", "PLOT" if n == 1 else "PLOTS")
	s = s.replace("plot(s)", "plot" if n == 1 else "plots")
	s = s.replace("season(s)", "season" if n == 1 else "seasons")
	return s


static func _replace_lt_with_icon(raw: String, px: int = 14) -> String:
	_ensure_abode_regexes()
	var clean: String = raw.replace(" x2 ", " ×2 ").replace(" x2", " ×2")
	var escaped: String = UiSymbols.escape_bbcode(clean)
	var lt_bb: String = UiSymbols.bb("linh_thach", px)
	if lt_bb == "":
		return escaped
	var out: String = ""
	var cursor: int = 0
	for m in _re_lt_unit.search_all(escaped):
		out += escaped.substr(cursor, m.get_start() - cursor)
		out += "%s %s" % [lt_bb, m.get_string(1)]
		cursor = m.get_end()
	out += escaped.substr(cursor)
	return out


static func _work_icon_id(w: Dictionary) -> String:
	if bool(w.get("dormant", false)):
		return "badge_lock_brass"
	var wid: String = str(w.get("id", "")).to_lower()
	if wid.contains("furnace") or wid.contains("forge") or wid.contains("dan_lo"):
		return "building:artifact_forge"
	if wid.contains("talisman"):
		return "building:talisman_hall"
	if wid.contains("beast") or wid.contains("insect"):
		return "win_beasts"
	if wid.contains("alchemy") or wid.contains("pill") or wid.contains("cauldron"):
		return "building:alchemy_hall"
	if wid.contains("field") or wid.contains("garden") or wid.contains("herb"):
		return "building:spirit_fields"
	if str(w.get("kind", "")) == "array" or wid.contains("array") or wid.contains("tu_linh"):
		return "building:gathering_array"
	if wid.contains("spring") or wid.contains("tended"):
		return "building:vein_dressing"
	return "building:spirit_fields"


static func _herb_icon_texture(herb_id: String) -> Texture2D:
	var slug: String = herb_id.strip_edges().to_lower().replace("-", "_")
	if slug != "":
		var item_p: String = "res://assets/icons/items/herb_%s.png" % slug
		if ResourceLoader.exists(item_p):
			return Illustrated.tex(item_p)
		var tg_p: String = "res://assets/icons/trade_goods/%s.png" % slug
		if ResourceLoader.exists(tg_p):
			return Illustrated.tex(tg_p)
	var fallback_p: String = "res://assets/icons/trade_goods/class_herb1.png"
	if ResourceLoader.exists(fallback_p):
		return Illustrated.tex(fallback_p)
	return UiSymbols.tex("building:spirit_fields")


static func _pill_icon_texture(recipe_id: String) -> Texture2D:
	var slug: String = recipe_id.strip_edges().to_lower().replace("-", "_")
	if slug != "":
		var pill_p: String = "res://assets/icons/items/pill_%s.png" % slug
		if ResourceLoader.exists(pill_p):
			return Illustrated.tex(pill_p)
	return UiSymbols.tex("building:alchemy_hall")


static func _framed_icon_socket(
	parent: Control, tex: Texture2D, px: float = 36.0, border_col: Color = Illustrated.BRASS_DIM, node_name: String = "IconSocket"
) -> PanelContainer:
	var sock := _UI.panel(parent, Illustrated.box(Color("#22150E"), border_col, 1, 2.0, 3), node_name)
	sock.custom_minimum_size = Vector2(px + 4.0, px + 4.0)
	sock.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		var tr: TextureRect = _UI.tex_rect(sock, tex, Vector2(px, px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sock


## Themed brass-and-cinnabar warning banner with painted status_warn icon (replaces raw ASCII "[!]").
static func _warning_row(msg: String) -> PanelContainer:
	return _UI.warn_banner(null, msg, 13, "WarnBanner")


## Turns internal clamp strings ("Layer 1 upkept density +0.85 clamped at 0.75 (Formula B)") into readable player text
## plus an optional tooltip formula reference: {text, ref}.
static func format_clamp_line(raw: String) -> Dictionary:
	var txt: String = raw.strip_edges()
	var ref: String = ""
	var at: int = txt.rfind(" (Formula ")
	if at >= 0 and txt.ends_with(")"):
		ref = txt.substr(at + 2, txt.length() - at - 3)
		txt = txt.substr(0, at).strip_edges()
	var rx := RegEx.new()
	rx.compile("^Layer\\s+\\d+\\s+upkept\\s+density\\s+([+\\-]?[0-9.]+)\\s+clamped\\s+at\\s+([0-9.]+)$")
	var m := rx.search(txt)
	if m != null:
		return {
			"text": "Home array density: %s total (clamped at %s max)" % [m.get_string(1), m.get_string(2)], "ref": ref
		}
	txt = txt.replace("Layer 1 upkept density", "Home array density")
	txt = txt.replace("home_array_density", "home array density")
	return {"text": txt, "ref": ref}


func _array_display_fields(rec: Dictionary) -> Dictionary:
	var aid: String = str(rec.get("id", ""))
	var l: Loc = _loc()
	var loc_name: String = l.resolve_optional_data("crafting_formations", aid, "name") if l != null else ""
	var loc_desc: String = l.resolve_optional_data("crafting_formations", aid, "desc") if l != null else ""
	var loc_lore: String = l.resolve_optional_data("crafting_formations", aid, "lore") if l != null else ""
	return {
		"name": loc_name if loc_name != "" else str(rec.get("name", aid)),
		"desc": loc_desc if loc_desc != "" else str(rec.get("desc", "")),
		"lore": loc_lore,
	}


func _tf(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params) if not params.is_empty() else fallback
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


func _resolve_abode_extras(v: Dictionary) -> Dictionary:
	for k in ["cave_abode_extras_view", "cave_abode_extras", "extras"]:
		var raw_ex: Variant = v.get(k, null)
		if raw_ex is Dictionary and not (raw_ex as Dictionary).is_empty():
			return raw_ex as Dictionary
	if abode_extras_reader.is_valid():
		var res_v: Variant = abode_extras_reader.call()
		if res_v is Dictionary and not (res_v as Dictionary).is_empty():
			return res_v as Dictionary
	return {}


func _is_array_global(rec: Dictionary) -> bool:
	var aid: String = str(rec.get("id", ""))
	if aid != "" and _array_scope_by_id.has(aid):
		var sc: Dictionary = Dictionary(_array_scope_by_id[aid])
		if sc.has("is_global"):
			return bool(sc.get("is_global", false))
		return str(sc.get("applies", "home")) == "always"
	if rec.has("is_global"):
		return bool(rec.get("is_global", false))
	if str(rec.get("scope_tag", "")).strip_edges().to_lower() == "global":
		return true
	return str(rec.get("applies", "home")) == "always"


func _array_scope_tag(rec: Dictionary) -> String:
	if _is_array_global(rec):
		return _tf("ui.abode.scope_global", "Global")
	return _tf("ui.abode.scope_home_only", "Home Only")


func _make_array_scope_pill(parent: Control, rec: Dictionary, node_name: String) -> PanelContainer:
	var is_glob: bool = _is_array_global(rec)
	var lbl_txt: String = (
		_tf("ui.abode.scope_global", "Global")
		if is_glob
		else _tf("ui.abode.scope_home_only", "Home Only")
	)
	var bg_col: Color = Color("#143A2A") if is_glob else Color("#3B2616")
	var bd_col: Color = Color("#4EBA82") if is_glob else Illustrated.BRASS
	var fg_col: Color = Color("#E6FBF0") if is_glob else Color("#F6E4BE")
	if colourblind and is_glob:
		bg_col = Color("#122B42")
		bd_col = Color("#5AB4E8")
		fg_col = Color("#E2F4FF")
	var pill: PanelContainer = _UI.pill(lbl_txt, bg_col, bd_col, fg_col, 11, 6.0, 1.0)
	pill.name = node_name
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.accessibility_name = lbl_txt
	TooltipLayer.set_tip(
		pill,
		{
			"title": lbl_txt,
			"summary": (
				_tf("ui.abode.scope_global_tip", "Active everywhere on the map while this array is awake.")
				if is_glob
				else _tf("ui.abode.scope_home_only_tip", "Only applies while you are at your Cave Abode.")
			),
		}
	)
	parent.add_child(pill)
	return pill


func _build_abode_extras_cards(parent: Control) -> void:
	if _abode_extras.is_empty():
		return
	var tinh_tam: Dictionary = Dictionary(_abode_extras.get("tinh_tam_meditation", {}))
	if not tinh_tam.is_empty():
		_build_tinh_tam_card(parent, tinh_tam)
	var ruins: Array = Array(_abode_extras.get("scavengeable_ruins", []))
	if not ruins.is_empty():
		_build_scavenge_ruins_card(parent, ruins)


func _build_tinh_tam_card(parent: Control, tt: Dictionary) -> PanelContainer:
	var card := _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 3),
		"TinhTamMeditationCard"
	)
	var box := _UI.vbox(card, 3, "TinhTamBox", true)
	var top := _UI.hflow(box, 6, 2, "TinhTamHeaderRow")
	_add_sym_icon(top, "building:meditation_chamber", 16)
	_UI.lbl(
		top,
		_tf("ui.abode.tinh_tam_title", "Tĩnh Tâm Điều Tức — Heart-Demon Meditation"),
		13,
		Illustrated.INK,
		false,
		&"RowLabel",
		"TinhTamTitleLabel"
	)
	if bool(tt.get("recommended", false)):
		var rec_pill: PanelContainer = _UI.pill(
			_tf("ui.abode.tinh_tam_recommended", "Recommended"),
			RosewoodTheme.semantic_bad_paper(colourblind),
			Illustrated.BRASS,
			Illustrated.BONE,
			11,
			5.0,
			1.0
		)
		rec_pill.name = "TinhTamRecommendedPill"
		top.add_child(rec_pill)
	var sea_n: int = maxi(1, int(roundf(float(tt.get("season_cost", 1.0)))))
	var before_tm: float = float(tt.get("tam_ma_before", 0.0))
	var est_red: float = float(tt.get("estimated_reduction", 0.0))
	var after_tm: float = float(tt.get("tam_ma_after_estimated", maxf(0.0, before_tm - est_red)))
	var red_min_raw: float = float(tt.get("tam_ma_reduction_min", 6.0))
	var red_max_raw: float = float(tt.get("tam_ma_reduction_max", 10.0))
	var range_min_s: String = "%.0f" % (red_min_raw if red_min_raw >= 1.0 else 6.0)
	var range_max_s: String = "%.0f" % (red_max_raw if red_max_raw >= 1.0 else 10.0)
	var meta_txt: String = (
		_tf(
			"ui.abode.tinh_tam_meta",
			"{seasons} season · 0 Tu Vi · -{min}..-{max} Tâm Ma (est. -{est} · {before} → {after})",
			{
				"seasons": sea_n,
				"min": range_min_s,
				"max": range_max_s,
				"est": "%.1f" % est_red,
				"before": "%.1f" % before_tm,
				"after": "%.1f" % after_tm,
			}
		)
		if before_tm > 0.05
		else _tf(
			"ui.abode.tinh_tam_meta_clear",
			"{seasons} season · 0 Tu Vi · -{min}..-{max} Tâm Ma (Heart clear)",
			{"seasons": sea_n, "min": range_min_s, "max": range_max_s}
		)
	)
	_UI.wlbl(box, meta_txt, 12, Illustrated.GILT, &"", "TinhTamMetaLabel", true)
	var can_med: bool = (not locked) and bool(tt.get("can_meditate", false))
	var unavail: String = str(tt.get("unavailable_reason", ""))
	var why_m: String = ""
	if locked or unavail == "event_waiting":
		why_m = _t("ui.window.locked_event_waits")
	elif not can_med:
		why_m = _tf("ui.abode.tinh_tam_clear_tip", "Your Heart Demon is already clear.")
	var mbtn := _UI.btn(
		box,
		_tf("ui.abode.tinh_tam_btn", "Meditate (1 Season)"),
		func(): action_requested.emit("meditate_heart_demon", []),
		"MeditateHeartDemonBtn",
		&"CommitButton" if why_m == "" else &"",
		Vector2(0, 30),
		{
			"title": _tf("ui.abode.tinh_tam_title", "Tĩnh Tâm Điều Tức — Heart-Demon Meditation"),
			"summary": why_m if why_m != "" else meta_txt,
		},
		why_m != ""
	)
	mbtn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if why_m != "":
		_style_disabled_button(mbtn)
	return card


func _build_scavenge_ruins_card(parent: Control, ruins: Array) -> PanelContainer:
	var card := _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 3),
		"ScavengeRuinsCard"
	)
	var box := _UI.vbox(card, 4, "ScavengeRuinsBox", true)
	var top := _UI.hbox(box, 6)
	_add_sym_icon(top, "badge_star_dao", 16)
	_UI.lbl(
		top,
		_tf("ui.abode.scavenge_ruins_title", "Nearby Ancient Ruins"),
		13,
		Illustrated.GILT,
		false,
		&"RowLabel"
	)
	for raw_r in ruins:
		if not (raw_r is Dictionary):
			continue
		var rd: Dictionary = raw_r as Dictionary
		var pid: String = str(rd.get("id", ""))
		if pid == "":
			continue
		var rname: String = str(rd.get("name", pid))
		var rgrade: int = int(rd.get("grade", 1))
		var is_here: bool = bool(rd.get("is_here", false))
		var can_scav: bool = (not locked) and bool(rd.get("can_scavenge_here", is_here))
		var dist_txt: String = (
			_tf("ui.abode.scavenge_ruin_here", "Here")
			if is_here
			else _tf("ui.abode.scavenge_ruin_away", "~{seasons} seasons away", {"seasons": "%.1f" % float(rd.get("route_seasons", 1.0))})
		)
		var row := _UI.hbox(box, 8, "RuinRow_" + pid, true)
		var info_s: String = "%s (G%d) · %s" % [rname, rgrade, dist_txt]
		var info_lbl := _UI.wlbl(row, info_s, 12, Illustrated.INK, &"", "", true)
		info_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var rwhy: String = ""
		if locked:
			rwhy = _t("ui.window.locked_event_waits")
		elif not can_scav:
			rwhy = _tf("ui.abode.scavenge_ruin_travel_first", "Travel to {p0} first to scavenge this ancient ruin.", {"p0": rname})
		var sbtn := _UI.btn(
			row,
			_tf("ui.abode.scavenge_ruin_btn", "Scavenge Ancient Ruin"),
			func(): action_requested.emit("scavenge_ruin", [pid]),
			"ScavengeRuinBtn_" + pid,
			&"CommitButton" if rwhy == "" else &"",
			Vector2(0, 28),
			{
				"title": rname,
				"summary": rwhy if rwhy != "" else info_s,
			},
			rwhy != ""
		)
		sbtn.size_flags_horizontal = Control.SIZE_SHRINK_END
		sbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if rwhy != "":
			_style_disabled_button(sbtn)
	return card


func _upkeep_value(rec: Dictionary) -> Variant:
	var up: int = int(rec.get("upkeep", 0))
	if str(rec.get("upkeep_unit", "season")) == "year":
		return "%d/%s" % [up, _t("ui.refining.unit.year")]
	return up


func _work_row(w: Dictionary) -> void:
	var compact_h: bool = is_compact_height()
	var card := _UI.panel(
		_into, Illustrated.box(Color("#D9C9A3"), Illustrated.BRASS_DIM, 1, 5.0 if compact_h else 8.0, 2)
	)
	var is_array: bool = str(w.get("kind", "")) == "array"
	var disp_name: String = str(w.name)
	if is_array:
		var af: Dictionary = _array_display_fields(w)
		disp_name = str(af.name)
		var tip: Dictionary = {"title": disp_name, "summary": str(af.desc)}
		if str(af.lore) != "":
			tip["lore"] = str(af.lore)
		TooltipLayer.set_tip(card, tip)
	var box := _UI.vbox(card, 2 if compact_h else 4, "Work_" + str(w.id))
	var state: String = _t("ui.abode.dormant_gives_nothing") if bool(w.dormant) else ""
	var gain_str: String = str(w.gain)
	var parts: PackedStringArray = [
		disp_name,
		(
			_t("ui.abode.level", {"p0": int(w.level)})
			if int(w.max) == 0
			else _t("ui.abode.level_2", {"p0": int(w.level), "p1": int(w.max)})
		)
	]
	if is_array:
		parts.append(_array_scope_tag(w))
	if gain_str != "":
		parts.append(gain_str)
	elif state == "":
		parts.append(_t("ui.abode.nothing"))
	if state != "":
		parts.append(state)
	if int(w.get("upkeep", 0)) > 0:
		parts.append(_t("ui.abode.upkeep_2", {"p0": _upkeep_value(w)}))
	var title_row := _UI.hbox(box, 6)
	_add_sym_icon(title_row, _work_icon_id(w), 18)
	var l := _UI.wlbl(title_row, "  ·  ".join(parts), 0, null, &"", "", true)
	l.accessibility_name = l.text.strip_edges()
	if is_array:
		_make_array_scope_pill(title_row, w, "ArrayScopePill_" + str(w.id))
	var row2 := _UI.hbox(box, 6)
	var why: String = _away_reason()
	if int(w.max) == 0 or int(w.level) < int(w.max):  # max 0: no highest level (works scale without a cap, 2026-11-24)
		var nc: Dictionary = w.get("next_cost", {})
		var action: String = "build_work" if str(w.kind) == "work" else "formation_build"
		var args: Array = [str(w.id), str(w.get("element", ""))] if str(w.kind) == "work" else [str(w.id)]
		var cost_text: String = _cost_summary(nc) if not nc.is_empty() else _t("ui.abode.its_array_cost")
		if str(_armed.get("key", "")) == "raise:" + str(w.id):
			_confirm_rows(box)
		else:
			_act(_t("ui.abode.raise_to_level", {"p0": int(w.level) + 1}), row2, why, {"action": action, "args": args, "key": "raise:" + str(w.id), "text": _t("ui.abode.raise_to_level_2", {"p0": disp_name, "p1": int(w.level) + 1, "p2": cost_text})}).name = (
				"Raise_" + str(w.id)
			)
	var sleep := _UI.btn(null, "", Callable(), ("Wake_" if bool(w.dormant) else "Sleep_") + str(w.id))
	sleep.text = _t("ui.abode.wake") if bool(w.dormant) else _t("ui.abode.sleep")
	var any_dormant: bool = Array(view.get("works", [])).any(func(x): return bool(x.dormant))
	var swhy: String = why if why != "" else ("" if any_dormant else _t("ui.abode.only_while_a_slot_is_short_rule_9"))
	sleep.disabled = swhy != ""
	sleep.accessibility_name = sleep.text + " " + str(w.name) + ((": " + swhy) if swhy != "" else "")
	if swhy != "":
		TooltipLayer.set_tip(sleep, {"title": sleep.text, "summary": swhy})
	var key: String = str(w.key)
	if bool(w.dormant):
		# waking this one puts the latest built active one to sleep (CaveAbode.sleep: a swap)
		var active: Array = Array(view.get("works", [])).filter(func(x): return not bool(x.dormant))
		var to_sleep: String = str(active[-1].id) if not active.is_empty() else ""
		var wake_id: String = str(w.id)
		sleep.pressed.connect(func(): action_requested.emit("abode_sleep", [to_sleep, wake_id]))
	else:
		var sleep_id: String = str(w.id)
		sleep.pressed.connect(func(): action_requested.emit("abode_sleep", [sleep_id, ""]))
	_style_disabled_button(sleep)
	row2.add_child(sleep)
	if str(w.get("id", "")) == "earth_fire_furnace":
		var open_wb := _UI.btn(
			row2,
			_t("ui.abode.open_workbench"),
			func(): open_requested.emit("refining", "tab:0|return:abode", ""),
			"OpenWorkbench_earth_fire_furnace",
			&"TextButton",
			Vector2.ZERO,
			{
				"title": _t("ui.abode.artifact_refining_workbench"),
				"summary": _t("ui.abode.open_artifact_refining_tab_1_with_this_earth")
			}
		)
		open_wb.accessibility_name = _t("ui.abode.open_artifact_refining_workbench_from_earth")
		_set_btn_icon(open_wb, "building:artifact_forge", 15, 4)
	elif str(w.get("id", "")) == "beast_pen":
		var bp_status := _UI.lbl(
			row2,
			(
				_t("ui.abode.dormant_no_pen_bonus")
				if bool(w.get("dormant", false))
				else _t("ui.abode.active_1_colony_slot_dormancy_protection")
			),
			0,
			null,
			false,
			&"RowLabel",
			"BeastPenStatus"
		)
		_UI.ctl(
			bp_status,
			{
				"sfv": Control.SIZE_SHRINK_CENTER,
				"tip":
				{
					"title": _t("ui.abode.spirit_beast_pen_linh_thu_vien"),
					"summary": _t("ui.abode.active_beast_pen_grants_1_insect_colony_slot")
				}
			}
		)
		var open_beasts := _UI.btn(
			row2,
			"",
			func(): open_requested.emit("beasts", "", ""),
			"OpenBeasts_beast_pen",
			&"TextButton",
			Vector2.ZERO,
			{
				"title": _t("ui.abode.companions_linh_thu_linh_trung"),
				"summary": _t("ui.abode.open_the_companions_window_b_to_manage_spiri")
			}
		)
		open_beasts.text = _t("ui.abode.open_beasts")
		open_beasts.accessibility_name = _t("ui.abode.open_companions_window_from_spirit_beast_pen")
		_set_btn_icon(open_beasts, "win_beasts", 15, 4)
	elif str(w.get("id", "")) == "talisman_altar":
		var open_ts := _UI.btn(
			row2,
			_t("ui.abode.open_talisman_workshop"),
			func(): open_requested.emit("talismans", "tab:0|return:abode", ""),
			"OpenTalismanWorkshop_talisman_altar",
			&"TextButton",
			Vector2.ZERO,
			{
				"title": _t("ui.abode.talisman_workshop"),
				"summary": _t("ui.abode.open_the_talisman_workshop_tab_1_using_this")
			}
		)
		open_ts.accessibility_name = _t("ui.abode.open_talisman_workshop_from_spirit_brush_alt")
		_set_btn_icon(open_ts, "building:talisman_hall", 15, 4)
	# Layer-1 Tụ Linh Trận yearly upkeep reduction hook at a completed Tụ Linh Đại Trận (AC-AB-GP-05 / UX R7)
	var gp_cut_v: Variant = w.get("gp_upkeep_cut", null)
	if gp_cut_v is Dictionary and not (gp_cut_v as Dictionary).is_empty():
		_build_tu_linh_gp_cut(w, gp_cut_v as Dictionary, box)


## Formats a work cost dictionary with clean singular/plural counts.
static func _cost_summary(nc: Dictionary, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var mats: int = int(nc.get("materials", 0))
	var seas: int = int(nc.get("seasons", 0))
	var stones_s: String = l.fmt.decompose_lt(float(nc.get("lt", 0)), "plain")
	var mat_s: String = l.tn("ui.abode.material", "ui.abode.materials", mats, {"n": mats})
	var sea_s: String = l.tn("ui.abode.season", "ui.abode.seasons", seas, {"n": seas})
	return l.t("ui.abode.cost_summary", {"stones": stones_s, "materials": mat_s, "seasons": sea_s})


func _catalogue_row(c: Dictionary) -> void:
	var compact_h: bool = is_compact_height()
	var is_array: bool = str(c.get("kind", "")) == "array"
	var card := _UI.panel(
		_into,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 5.0 if compact_h else 7.0, 2),
		"CatCard_" + str(c.id)
	)
	var disp_name: String = str(c.name)
	if is_array:
		var af: Dictionary = _array_display_fields(c)
		disp_name = str(af.name)
		var tip: Dictionary = {"title": disp_name, "summary": str(af.desc)}
		if str(af.lore) != "":
			tip["lore"] = str(af.lore)
		TooltipLayer.set_tip(card, tip)
	var box := _UI.vbox(card, 2 if compact_h else 4, "Cat_" + str(c.id))
	var nc: Dictionary = c.get("next_cost", {})
	var scope_tag: String = ("  ·  " + _array_scope_tag(c)) if is_array else ""
	var up_suffix: String = ""
	if int(c.get("upkeep", 0)) > 0:
		up_suffix = " · " + _t("ui.abode.upkeep_2", {"p0": _upkeep_value(c)})
	var cat_row := _UI.hbox(box, 6)
	_add_sym_icon(cat_row, _work_icon_id(c), 18)
	var cat_plain: String = (
		(
			"%s%s  ·  %s %s  ·  %s  ·  %s"
			% [
				disp_name,
				scope_tag,
				str(c.gain),
				_t("ui.abode.per_level"),
				_cost_summary(nc, _loc()),
				(
					_t("ui.abode.max", {"p0": int(c.max)})
					if int(c.get("max", 0)) > 0
					else _t(
						"ui.abode.free_level_here_each_level_above_costs_x2_mo", {"p0": int(c.get("free_level", 0))}
					)
				)
			]
		)
		+ up_suffix
	).replace(" x2 ", " ×2 ")
	_UI.rtxt(cat_row, _replace_lt_with_icon(cat_plain, 14), 14, Illustrated.INK, true, "", false, cat_plain)
	if is_array:
		_make_array_scope_pill(cat_row, c, "ArrayScopePill_" + str(c.id))
	var a11y_lbl := Label.new()
	a11y_lbl.name = "CatSummaryMeta"
	a11y_lbl.text = cat_plain
	a11y_lbl.visible = false
	box.add_child(a11y_lbl)
	var why: String = _away_reason()
	if why == "" and not bool(c.get("ok", true)):
		why = str(c.reason)
	if _element_for == str(c.id):
		var ch := _UI.hflow(box, -1, -1, "ElementChooser")
		for e in ELEMENTS:
			var b := _UI.btn(ch, str(e[1]), Callable(), "Element_" + str(e[0]))
			b.pressed.connect(
				_arm.bind(
					{
						"action": "build_work",
						"args": [str(c.id), str(e[0])],
						"key": "build:" + str(c.id),
						"text":
						_t(
							"ui.abode.build_pushing_linh_thach",
							{"p0": disp_name, "p1": str(e[1]), "p2": HudReadouts.stones_text(float(nc.get("lt", 0)))}
						)
					}
				)
			)
		focus_later(ch.get_child(0))
	elif str(_armed.get("key", "")) == "build:" + str(c.id):
		_confirm_rows(box)
	else:
		var row2 := _UI.hbox(box)
		var mats: int = int(nc.get("materials", 0))
		var m_word: String = _t("ui.abode.material_2") if mats == 1 else _t("ui.abode.materials")
		var act_name: String = "formation_build" if is_array else "build_work"
		var act_args: Array = [str(c.id)] if is_array else [str(c.id), ""]
		var b := _act(
			_t("ui.abode.build"),
			row2,
			why,
			{
				"action": act_name,
				"args": act_args,
				"key": "build:" + str(c.id),
				"text":
				_t(
					"ui.abode.build_linh_thach",
					{"p0": disp_name, "p1": HudReadouts.stones_text(float(nc.get("lt", 0))), "p2": mats, "p3": m_word}
				)
			}
		)
		b.name = "Build_" + str(c.id)
		if bool(c.get("share", false)) and why == "":
			# a share work asks for its element first (cave-abode.md UI Requirements: the work picker)
			for cn in b.pressed.get_connections():
				b.pressed.disconnect(cn.callable)
			b.pressed.connect(_open_elements.bind(str(c.id)))


func _build_no_home(v: Dictionary) -> void:
	_build_rent(v)
	_sec("open", _t("ui.abode.open_a_cave_abode"))
	_ln(_t("ui.abode.a_cave_abode_is_opened_on_a_wilderness_tile"))
	_build_claim(v)
	_build_abode_extras_cards(_into)
	var alch: Dictionary = Dictionary(v.get("alchemy", {}))
	if not alch.is_empty():
		_build_alchemy_cauldron(v, alch)


func _build_rent(v: Dictionary) -> void:
	_sec("rent", _t("ui.abode.rent_here"))
	var rent: Array = Array(v.get("rent", []))
	if rent.is_empty():
		_ln(_t("ui.abode.no_residences_here_they_are_let_in_settlemen"))
	for r in rent:
		var box := _UI.hbox(_into)
		var l_txt: String = (
			"  "
			+ _t(
				"ui.abode.grade_slots_rent_a_season_buy",
				{
					"p0": int(r.grade),
					"p1": int(r.slots),
					"p2": HudReadouts.stones_text(float(r.rent)),
					"p3": HudReadouts.stones_text(float(r.price))
				}
			)
			+ ("" if bool(r.realm_ok) else "  (" + _t("ui.abode.needs", {"p0": Loc.en_realm(str(r.realm_need), _loc())}) + ")")
		)
		_UI.wlbl(box, l_txt, 0, null, &"", "", true)
		var why: String = "" if bool(r.realm_ok) else _t("ui.abode.needs", {"p0": Loc.en_realm(str(r.realm_need), _loc())})
		if locked:
			why = _t("ui.window.locked_event_waits")
		var key: String = "rent:%d" % int(r.grade)
		if str(_armed.get("key", "")).begins_with(key):
			_confirm_rows()
		else:
			var move_extra: String = (
				(" " + _t("ui.abode.monument.move_warning")) if _has_standing_own_monument(v) else ""
			)
			_act(
				_t("ui.abode.rent"),
				box,
				why,
				{
					"action": "take_residence",
					"args": [int(r.grade), false],
					"key": key + ":r",
					"text":
					(
						_t(
							"ui.abode.rent_a_grade_residence_here_for_linh_thach_a",
							{"p0": int(r.grade), "p1": HudReadouts.stones_text(float(r.rent))}
						)
						+ move_extra
					)
				}
			)
			_act(
				_t("ui.abode.buy"),
				box,
				why,
				{
					"action": "take_residence",
					"args": [int(r.grade), true],
					"key": key + ":b",
					"text":
					(
						_t(
							"ui.abode.buy_a_grade_residence_here_for_linh_thach_it",
							{"p0": int(r.grade), "p1": HudReadouts.stones_text(float(r.price))}
						)
						+ move_extra
					)
				}
			)


func _build_claim(v: Dictionary) -> void:
	var cl: Dictionary = v.get("claim", {})
	if not cl.is_empty():
		_sec("claim", _t("ui.abode.claim"))
		_ln(
			_t(
				"ui.abode.a_abode_here_grade_back_at_grade_fee_linh_th",
				{
					"p0": _t("ui.abode.ruined") if str(cl.state) == "ruin" else _t("ui.abode.left"),
					"p1": int(cl.grade),
					"p2": int(cl.after),
					"p3": HudReadouts.stones_text(float(cl.fee))
				}
			)
		)
		var kept: Array = Array(cl.get("works", []))
		_ln(
			_t(
				"ui.abode.works_kept",
				{
					"p0":
					(
						", ".join(
							kept.map(
								func(k):
									return (
										"%s %d%s"
										% [
											str(k.name),
											int(k.level),
											(" (" + _t("ui.abode.upkept_if_not_faded") + ")") if bool(k.upkept) else ""
										]
									))
						)
						if not kept.is_empty()
						else _t("ui.fight.none")
					)
				}
			)
		)
		if str(_armed.get("action", "")) == "claim_abode":
			_confirm_rows()
		else:
			var move_extra: String = (
				(" " + _t("ui.abode.monument.move_warning")) if _has_standing_own_monument(v) else ""
			)
			_act(_t("ui.abode.claim_2"), _into, _t("ui.window.locked_event_waits") if locked else "", {"action": "claim_abode", "args": [], "text": _t("ui.abode.claim_it_for_linh_thach_and_a_season_it_beco", {"p0": HudReadouts.stones_text(float(cl.fee))}) + move_extra}).name = "Claim"


## A button that arms [param confirm] ({action, args, text, key}); disabled with [param why].
## Under away/event lock (R-10), renders a compact disabled button with our carved brass padlock icon (`badge_lock_brass`)
## and keeps the full reason in accessibility_name + tooltip instead of repeating away prose on every row.
func _act(text: String, parent: Control, why: String, confirm: Dictionary) -> Button:
	var b := Button.new()
	var is_away_or_locked: bool = why != "" and (locked or why.begins_with(_t("ui.abode.you_are_away")))
	b.text = text if (why == "" or is_away_or_locked) else (text + " — " + why)
	b.disabled = why != ""
	b.accessibility_name = text + ((": " + why) if why != "" else "")
	var tip: Variant = {"title": text, "summary": why} if why != "" else null
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	b.pressed.connect(_arm.bind(confirm))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN  # buttons keep their own width in the column
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_disabled_button(b)
	if is_away_or_locked:
		_set_btn_icon(b, "badge_lock_brass", 15, 5)
	parent.add_child(b)
	return b


## Styles disabled buttons inside parchment cards with legible muted sepia ink (>= 5.9:1) on a recessed parchment box.
static func _style_disabled_button(b: Button) -> void:
	var sb := _UI.sb(DISABLED_BTN_BG, DISABLED_BTN_BORDER, 1, 3, 10.0, 5.0)
	b.add_theme_stylebox_override(&"disabled", sb)
	b.add_theme_color_override(&"font_disabled_color", DISABLED_BTN_TEXT)


func _arm(confirm: Dictionary) -> void:
	_armed = confirm
	if not bool(confirm.get("keep_chooser", false)):
		_element_for = ""
	_rebuild()


func _confirm_rows(parent: Control = null) -> void:
	var p: Control = parent if parent != null else _into
	var ask := line(("  " if parent == null else "") + str(_armed.text), p)
	ask.accessibility_name = str(_armed.text) + " " + _t("ui.abode.confirm_or_cancel")
	ask.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	var r := _UI.hflow(p, 8, 4)
	# Cancel-first safety (UX B1 / AC-AB-GP-03): Cancel on left receives strict initial focus.
	var cancel := _UI.btn(r, _t("ui.dao_do.cancel"), cancel_inline, "Cancel", &"", Vector2(80, 32))
	_UI.btn(
		r,
		str(_armed.get("confirm_label", _t("ui.dao_do.confirm"))),
		_confirm,
		"Confirm",
		&"CommitButton",
		Vector2(96, 32)
	)
	focus_later(cancel)


func _confirm() -> void:
	var a: Dictionary = _armed
	_armed = {}
	_rebuild()
	if str(a.get("action", "")) == "__brew_batch__":
		var bargs: Array = Array(a.get("args", []))
		_start_brew_batch(
			str(bargs[0]) if bargs.size() > 0 else "",
			str(bargs[1]) if bargs.size() > 1 else "",
			int(bargs[2]) if bargs.size() > 2 else 1
		)
		return
	action_requested.emit(str(a.action), Array(a.args))


func _open_elements(work_id: String) -> void:
	_element_for = work_id
	_rebuild()


## Renders the Spirit Field (Linh Điền) plot manager: per-plot herb age/fit/Harvest,
## [Harvest All Ripe], [Plant All (N)], and manual Seed Sow / Bag Transplant controls (MP-02, W2-16, ADR-0006).
func _build_spirit_field(_v: Dictionary, fp: Dictionary) -> void:
	var n_plots: int = int(fp.get("plot_count", 0))
	var occ: int = int(fp.get("occupied_count", 0))
	var free_n: int = int(fp.get("free_plots", 0))
	var ripe_n: int = int(fp.get("ripe_count", 0))
	var gmult: float = float(fp.get("growth_mult", 1.0))
	var can_work: bool = bool(fp.get("can_work_here", false))

	# Pre-build sow/transplant entries so [Plant All (N)] can mirror the selected or best available seed.
	var sow_entries: Array = []
	var loc_field: Loc = _loc()
	for raw_s in Array(fp.get("seed_catalog", [])):
		if raw_s is Dictionary:
			var sd: Dictionary = raw_s as Dictionary
			var s_plantable: bool = bool(sd.get("plantable", sd.get("can_plant", false)))
			var s_affordable: bool = bool(sd.get("affordable", sd.get("can_plant", false)))
			var seed_price_val: float = float(sd.get("seed_price", 0))
			var seed_price_txt: String = (
				loc_field.fmt.decompose_lt(seed_price_val, "plain")
				if loc_field != null
				else HudReadouts.format_stones(seed_price_val, "plain", false, false, "", true)
			)
			sow_entries.append(
				{
					"arg": str(sd.get("id", "")),
					"label": "%s · %s (%s)" % [
						_humanize_herb_id(str(sd.get("name", sd.get("id", "?")))),
						seed_price_txt,
						str(sd.get("fit_label", "")) if s_plantable else _t("ui.abode.unsuitable_short"),
					],
					"can": bool(sd.get("can_plant", false)),
					"plantable": s_plantable,
					"affordable": s_affordable,
					"seed_price": int(sd.get("seed_price", 0)),
					"fit": float(sd.get("fit", 0.0)),
					"reason": str(sd.get("reason", "")),
					"is_transplant": false,
				}
			)
	for raw_b in Array(fp.get("bag_herbs", [])):
		if raw_b is Dictionary:
			var bd: Dictionary = raw_b as Dictionary
			var b_can: bool = bool(bd.get("can_transplant", false))
			var b_plantable: bool = bool(bd.get("plantable", b_can))
			sow_entries.append(
				{
					"arg": str(bd.get("item_id", "")),
					"label": "[%s] %s (%.1fy)" % [
						_t("ui.abode.transplant_tag"),
						_humanize_herb_id(str(bd.get("name", bd.get("template", "?")))),
						float(bd.get("age", 0.0)),
					],
					"can": b_can,
					"plantable": b_plantable,
					"affordable": true,
					"seed_price": 0,
					"fit": float(bd.get("fit", 0.0)),
					"reason": "" if b_can else "cannot_transplant",
					"is_transplant": true,
				}
			)
	var sel_idx: int = 0
	var cur_se: Dictionary = {}
	if not sow_entries.is_empty():
		var matched_sel: bool = false
		for i in sow_entries.size():
			if str((sow_entries[i] as Dictionary).arg) == _field_sow_selected:
				sel_idx = i
				matched_sel = true
				break
		if not matched_sel:
			for i in sow_entries.size():
				if bool((sow_entries[i] as Dictionary).get("can", false)):
					sel_idx = i
					break
		cur_se = sow_entries[sel_idx] as Dictionary
		_field_sow_selected = str(cur_se.arg)

	var plant_all_plan: Dictionary = _build_plant_all_plan(fp, sow_entries, cur_se, free_n)
	var plant_all_targets: Array = Array(plant_all_plan.get("targets", []))
	var plant_all_summary: String = str(plant_all_plan.get("summary", ""))

	_sec("field", _t("ui.abode.spirit_field_plots_title"))
	var hdr_row := _UI.hflow(_into, 8, 4, "SpiritFieldHeaderRow")
	_UI.lbl(
		hdr_row,
		_t("ui.abode.spirit_field_stats", {"p0": occ, "p1": n_plots, "p2": "%.2f" % gmult, "p3": ripe_n}),
		13,
		Illustrated.GILT,
		false,
		&"RowLabel"
	)
	var harv_all_why: String = ""
	if locked:
		harv_all_why = _t("ui.window.locked_event_waits")
	elif not can_work:
		harv_all_why = _t("ui.abode.you_are_away_travel_home_to_change_it")
	elif ripe_n <= 0:
		harv_all_why = _t("ui.abode.no_ripe_herbs_to_harvest")
	var harv_all_btn := _UI.btn(
		hdr_row,
		_t("ui.abode.harvest_all_ripe", {"p0": ripe_n}),
		func(): action_requested.emit("harvest", [-1]),
		"HarvestAllRipeBtn",
		&"CommitButton" if harv_all_why == "" else &"",
		Vector2(0, 30),
		{
			"title": _t("ui.abode.harvest_all_ripe", {"p0": ripe_n}),
			"summary": harv_all_why if harv_all_why != "" else _t("ui.abode.harvest_all_ripe_tip")
		},
		harv_all_why != ""
	)
	if harv_all_why != "":
		_style_disabled_button(harv_all_btn)
		if locked or not can_work:
			_set_btn_icon(harv_all_btn, "badge_lock_brass", 15, 5)

	if free_n > 0 and not plant_all_targets.is_empty():
		var plant_all_why: String = ""
		if locked:
			plant_all_why = _t("ui.window.locked_event_waits")
		elif not can_work:
			plant_all_why = _t("ui.abode.you_are_away_travel_home_to_change_it")
		var plant_all_lbl: String = _t("ui.abode.plant_all", {"p0": plant_all_targets.size()})
		var plant_all_btn := _UI.btn(
			hdr_row,
			plant_all_lbl,
			func(): _start_plant_all(plant_all_targets, free_n),
			"PlantAllBtn",
			&"CommitButton" if plant_all_why == "" else &"",
			Vector2(0, 30),
			{
				"title": plant_all_lbl,
				"summary": plant_all_why if plant_all_why != "" else plant_all_summary
			},
			plant_all_why != ""
		)
		if plant_all_why != "":
			_style_disabled_button(plant_all_btn)
			if locked or not can_work:
				_set_btn_icon(plant_all_btn, "badge_lock_brass", 15, 5)

	var plots: Array = Array(fp.get("plots", []))
	if plots.is_empty():
		_ln(_t("ui.abode.no_active_plots_available"))
	else:
		for raw_p in plots:
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			var pidx: int = int(p.get("index", 0))
			var occupied: bool = bool(p.get("occupied", false))
			var frozen: bool = bool(p.get("frozen", false))
			var ripe: bool = occupied and bool(p.get("ripe", false))
			var card := _UI.panel(
				_into,
				Illustrated.recess(
					Illustrated.PAPER_TILE,
					Illustrated.BRASS if ripe else Color(Illustrated.SEPIA, 0.78),
					1,
					6.0,
					3
				),
				"FieldPlotCard_%d" % pidx
			)
			var prow := _UI.hbox(card, 8, "FieldPlotRow_%d" % pidx, true)
			if not occupied:
				var empty_sock: PanelContainer = _framed_icon_socket(
					prow, UiSymbols.tex("building:spirit_fields"), 32.0, Illustrated.BRASS_DIM, "PlotEmptyIcon_%d" % pidx
				)
				empty_sock.modulate = Color(1.0, 1.0, 1.0, 0.75)
				var empty_lbl := _UI.wlbl(
					prow,
					_t("ui.abode.plot_empty_label", {"p0": pidx + 1}),
					13,
					Color(Illustrated.INK, 0.72),
					&"",
					"",
					true
				)
				empty_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				continue
			var herb_slug: String = str(p.get("template", p.get("herb_id", p.get("id", ""))))
			var hname: String = _humanize_herb_id(str(p.get("name", herb_slug if herb_slug != "" else "?")))
			_framed_icon_socket(
				prow,
				_herb_icon_texture(herb_slug),
				36.0,
				Illustrated.BRASS if ripe else Illustrated.BRASS_DIM,
				"PlotHerbIcon_%d" % pidx
			)
			var age_y: float = float(p.get("age", 0.0))
			var mat_y: float = float(p.get("mature_years", 1.0))
			var gpy: float = float(p.get("growth_per_year", 0.0))
			var fit_lbl: String = str(p.get("fit_label", ""))
			var info_txt: String = _t(
				"ui.abode.plot_herb_line",
				{
					"p0": pidx + 1,
					"p1": hname,
					"p2": "%.1f" % age_y,
					"p3": "%.0f" % mat_y,
					"p4": "%.2f" % gpy,
				}
			)
			if fit_lbl != "":
				info_txt += " · " + fit_lbl
			var pcol := _UI.vbox(prow, 4, "PlotInfoCol_%d" % pidx, true)
			pcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var top_line := _UI.hbox(pcol, 6, "", true)
			_UI.wlbl(top_line, info_txt, 13, Illustrated.INK, &"", "", true)
			if frozen:
				_UI.icon_pill(
					top_line,
					"status_warn",
					_t("ui.abode.plot_frozen"),
					RosewoodTheme.semantic_bad_paper(colourblind),
					Illustrated.BRASS,
					Illustrated.BONE,
					12,
					12
				)
			elif ripe:
				var ripe_pill := _UI.panel(
					top_line,
					_UI.sb(RosewoodTheme.semantic_good_paper(colourblind), Illustrated.BRASS, 1, 3, 6.0, 1.0),
					"PlotRipeSeal_%d" % pidx
				)
				ripe_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var rprow := _UI.hbox(ripe_pill, 4)
				rprow.alignment = BoxContainer.ALIGNMENT_CENTER
				var seal_tex: Texture2D = UiSymbols.ornament_texture("seal_jade")
				if seal_tex != null:
					var sic: TextureRect = _UI.tex_rect(rprow, seal_tex, Vector2(15, 15))
					sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var rpl := _UI.lbl(rprow, _t("ui.abode.plot_ripe"), 12, Color("#F6EAD0"))
				rpl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				rpl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ripe_pill.accessibility_name = _t("ui.abode.plot_ripe")
			var growth_share: float = clampf(age_y / maxf(mat_y, 0.01), 0.0, 1.0)
			var bar_col: Color = (
				RosewoodTheme.semantic_bad_bar(colourblind)
				if frozen
				else (RosewoodTheme.semantic_good_bar(colourblind) if ripe else Illustrated.BRASS)
			)
			var gbar: ProgressBar = Illustrated.gauge(growth_share, bar_col, 7.0)
			gbar.name = "PlotGrowthBar_%d" % pidx
			gbar.accessibility_name = "%s %d%%" % [hname, int(roundf(growth_share * 100.0))]
			pcol.add_child(gbar)
			var h_why: String = ""
			if locked:
				h_why = _t("ui.window.locked_event_waits")
			elif not can_work:
				h_why = _t("ui.abode.you_are_away_travel_home_to_change_it")
			var h_key: String = "harvest:%d" % pidx
			if str(_armed.get("key", "")) == h_key:
				_confirm_rows(_into)
			elif ripe and h_why == "":
				var harv_actions := _UI.hbox(prow, 4, "PlotRipeActions_%d" % pidx)
				harv_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var hb := _UI.btn(
					harv_actions,
					_t("ui.abode.harvest_btn"),
					func(): action_requested.emit("harvest", [pidx]),
					"HarvestPlotBtn_%d" % pidx,
					&"CommitButton",
					Vector2(76, 28),
					{"title": _t("ui.abode.harvest_btn"), "summary": _t("ui.abode.harvest_ripe_plot_tip", {"p0": hname})}
				)
				hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				if _has_matching_owned_seed(fp, p, herb_slug):
					var hrb := _UI.btn(
						harv_actions,
						_tf("ui.abode.harvest_and_replant_btn", "Harvest & Replant"),
						func(): action_requested.emit("harvest_and_replant", [pidx]),
						"HarvestReplantPlotBtn_%d" % pidx,
						&"CommitButton",
						Vector2(0, 28),
						{
							"title": _tf("ui.abode.harvest_and_replant_btn", "Harvest & Replant"),
							"summary": _tf(
								"ui.abode.harvest_and_replant_tip",
								"Harvest ripe {p0} and immediately replant a matching seed from your bag.",
								{"p0": hname}
							),
						}
					)
					hrb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			else:
				var hb2: Button = _act(
					_t("ui.abode.harvest_btn"),
					prow,
					h_why,
					{
						"action": "harvest",
						"args": [pidx],
						"key": h_key,
						"text": _t("ui.abode.harvest_young_confirm", {"p0": hname, "p1": "%.1f" % age_y, "p2": "%.0f" % mat_y}),
					}
				)
				hb2.name = "HarvestPlotBtn_%d" % pidx

	# Manual Sow / Transplant bar
	if not sow_entries.is_empty():
		var sow_box := _UI.hflow(_into, 8, 4, "ManualSowActionRow")
		var opt := OptionButton.new()
		opt.name = "FieldSowSelect"
		opt.custom_minimum_size = Vector2(240, 30)
		for i in sow_entries.size():
			var se: Dictionary = sow_entries[i] as Dictionary
			opt.add_item(str(se.label), i)
		opt.select(sel_idx)
		opt.item_selected.connect(
			func(idx: int):
				if idx >= 0 and idx < sow_entries.size():
					_plant_all_queue.clear()
					_plant_all_prev_free = -1
					var picked: Dictionary = sow_entries[idx] as Dictionary
					_field_sow_selected = str(picked.arg)
					if manual_sow_evaluator.is_valid():
						_manual_sow_target = _field_sow_selected
						_manual_sow_result = Dictionary(manual_sow_evaluator.call(_manual_sow_plot, _field_sow_selected))
					_rebuild()
		)
		TooltipLayer.set_tip(
			opt,
			{"title": _t("ui.abode.sow_or_transplant_herb"), "summary": _t("ui.abode.sow_or_transplant_tip")}
		)
		sow_box.add_child(opt)
		var plant_why: String = ""
		if locked:
			plant_why = _t("ui.window.locked_event_waits")
		elif not can_work:
			plant_why = _t("ui.abode.you_are_away_travel_home_to_change_it")
		elif free_n <= 0:
			plant_why = _t("ui.abode.no_free_plot_available")
		elif not bool(cur_se.can):
			plant_why = _t("ui.abode.cannot_plant_selected_herb")
		var plant_lbl: String = _t("ui.abode.transplant_btn") if bool(cur_se.is_transplant) else _t("ui.abode.plant_seed_btn")
		var plant_btn := _UI.btn(
			sow_box,
			plant_lbl,
			func(): action_requested.emit("plant", [_field_sow_selected]),
			"FieldPlantBtn",
			&"CommitButton" if plant_why == "" else &"",
			Vector2(104, 30),
			{"title": plant_lbl, "summary": plant_why if plant_why != "" else str(cur_se.label)},
			plant_why != ""
		)
		if plant_why != "":
			_style_disabled_button(plant_btn)
			if locked or not can_work:
				_set_btn_icon(plant_btn, "badge_lock_brass", 15, 5)


func _build_plant_all_plan(fp: Dictionary, sow_entries: Array, cur_se: Dictionary, free_n: int) -> Dictionary:
	var targets: Array[String] = []
	if free_n <= 0 or sow_entries.is_empty():
		return {"targets": targets, "summary": ""}
	var stones_known: bool = fp.has("linh_thach")
	var stones: int = int(fp.get("linh_thach", 0)) if stones_known else -1
	var is_entry_eligible := func(se: Dictionary) -> bool:
		return not se.is_empty() and str(se.get("arg", "")) != "" and (
			bool(se.get("can", false))
			or (bool(se.get("plantable", false)) and bool(se.get("affordable", false)))
		)
	var chosen_seed: Dictionary = {}
	if is_entry_eligible.call(cur_se):
		if not bool(cur_se.get("is_transplant", false)):
			chosen_seed = cur_se
		else:
			var first_arg: String = str(cur_se.arg)
			targets.append(first_arg)
			for raw_e in sow_entries:
				if targets.size() >= free_n:
					break
				var se: Dictionary = raw_e as Dictionary
				if bool(se.get("is_transplant", false)) and str(se.arg) != first_arg and is_entry_eligible.call(se):
					targets.append(str(se.arg))
			return {"targets": targets, "summary": str(cur_se.get("label", ""))}
	if chosen_seed.is_empty():
		var best_fit: float = -INF
		var best_price: int = 1 << 30
		for raw_e in sow_entries:
			var se: Dictionary = raw_e as Dictionary
			if bool(se.get("is_transplant", false)) or not is_entry_eligible.call(se):
				continue
			var f: float = float(se.get("fit", 0.0))
			var pr: int = int(se.get("seed_price", 0))
			if f > best_fit or (is_equal_approx(f, best_fit) and pr < best_price):
				best_fit = f
				best_price = pr
				chosen_seed = se
	if not chosen_seed.is_empty():
		var price: int = int(chosen_seed.get("seed_price", 0))
		var max_count: int = free_n if (price <= 0 or not stones_known) else mini(free_n, int(floorf(float(stones) / float(price))))
		var seed_arg: String = str(chosen_seed.arg)
		for _i in max_count:
			targets.append(seed_arg)
		return {"targets": targets, "summary": str(chosen_seed.get("label", ""))}
	# Fallback to any plantable bag herbs if no seed is plantable/affordable.
	var first_lbl: String = ""
	for raw_e in sow_entries:
		if targets.size() >= free_n:
			break
		var se: Dictionary = raw_e as Dictionary
		if bool(se.get("is_transplant", false)) and is_entry_eligible.call(se):
			if first_lbl == "":
				first_lbl = str(se.get("label", ""))
			targets.append(str(se.arg))
	return {"targets": targets, "summary": first_lbl}


func _start_plant_all(targets: Array, cur_free: int) -> void:
	if locked or targets.is_empty():
		return
	_plant_all_queue.clear()
	for t in targets:
		var ts: String = str(t)
		if ts != "":
			_plant_all_queue.append(ts)
	if _plant_all_queue.is_empty():
		_plant_all_prev_free = -1
		return
	_plant_all_prev_free = cur_free
	_emit_next_plant_all()


func _emit_next_plant_all() -> void:
	if _plant_all_queue.is_empty() or locked:
		_plant_all_queue.clear()
		_plant_all_prev_free = -1
		return
	var next_arg: String = str(_plant_all_queue.pop_front())
	if next_arg != "":
		action_requested.emit("plant", [next_arg])


func _advance_plant_all_after_view(v: Dictionary) -> void:
	if _plant_all_queue.is_empty():
		return
	var fp: Dictionary = Dictionary(v.get("field_plots", {}))
	var cur_free: int = int(fp.get("free_plots", 0))
	var can_work_now: bool = bool(fp.get("can_work_here", false))
	if (
		locked
		or not can_work_now
		or cur_free <= 0
		or (_plant_all_prev_free >= 0 and cur_free >= _plant_all_prev_free)
	):
		_plant_all_queue.clear()
		_plant_all_prev_free = -1
		return
	_plant_all_prev_free = cur_free
	_emit_next_plant_all.call_deferred()


static func _brew_progress_count(v: Dictionary) -> int:
	var alch: Dictionary = Dictionary(v.get("alchemy", {}))
	if alch.has("alchemy_brew_count"):
		return int(alch.get("alchemy_brew_count", -1))
	if v.has("alchemy_brew_count"):
		return int(v.get("alchemy_brew_count", -1))
	if alch.has("total_brews"):
		return int(alch.get("total_brews", -1))
	if alch.has("brews_count"):
		return int(alch.get("brews_count", -1))
	return -1


func _has_matching_owned_seed(fp: Dictionary, plot: Dictionary, herb_slug: String) -> bool:
	if herb_slug == "":
		return false
	if (
		bool(plot.get("has_matching_seed", false))
		or bool(plot.get("can_harvest_and_replant", false))
		or int(plot.get("owned_seed_qty", 0)) > 0
	):
		return true
	for raw_owned in [fp.get("owned_seeds", null), view.get("owned_seeds", null)]:
		if raw_owned is Dictionary and int((raw_owned as Dictionary).get(herb_slug, 0)) > 0:
			return true
		if raw_owned is Array:
			for entry in raw_owned as Array:
				if entry is Dictionary:
					var ed: Dictionary = entry as Dictionary
					if str(ed.get("template", ed.get("id", ""))) == herb_slug and int(ed.get("qty", 1)) > 0:
						return true
				elif str(entry) == herb_slug:
					return true
	for raw_bs in Array(fp.get("bag_seeds", [])):
		if raw_bs is Dictionary:
			var bsd: Dictionary = raw_bs as Dictionary
			if str(bsd.get("template", bsd.get("id", ""))) == herb_slug and int(bsd.get("qty", 1)) > 0:
				return true
	for raw_sc in Array(fp.get("seed_catalog", [])):
		if raw_sc is Dictionary:
			var scd: Dictionary = raw_sc as Dictionary
			if str(scd.get("id", "")) == herb_slug and (
				int(scd.get("owned_qty", scd.get("owned", 0))) > 0 or bool(scd.get("owned_seed", false))
			):
				return true
	return false


## Cancels any active or queued multi-batch alchemy brew cleanly (e.g. when MapScreen preflight is cancelled).
func cancel_brew_batch() -> void:
	_clear_brew_batch()


## Returns true while a multi-batch alchemy brew still has queued or in-flight steps.
func is_brew_batch_active() -> bool:
	return (not _brew_batch_queue.is_empty()) or _brew_batch_remaining > 0


func _clear_brew_batch() -> void:
	_brew_batch_queue.clear()
	_brew_batch_prev_total = -1
	_brew_batch_remaining = 0
	_brew_batch_attempts = 0
	_brew_batch_max_attempts = 0


func _start_brew_batch(rid: String, extra_arg: String, count: int) -> void:
	if locked or rid == "" or count <= 0:
		return
	var batch_n: int = clampi(count, 1, 20)
	_clear_brew_batch()
	for _i in batch_n:
		_brew_batch_queue.append({"rid": rid, "extra_arg": extra_arg})
	_brew_batch_remaining = batch_n
	_brew_batch_max_attempts = batch_n
	_brew_batch_prev_total = _brew_progress_count(view)
	_emit_next_brew_batch()


func _emit_next_brew_batch() -> void:
	if (
		_brew_batch_queue.is_empty()
		or _brew_batch_remaining <= 0
		or _brew_batch_attempts >= _brew_batch_max_attempts
		or locked
		or (is_inside_tree() and not is_visible_in_tree())
	):
		_clear_brew_batch()
		return
	var step: Dictionary = Dictionary(_brew_batch_queue.pop_front())
	_brew_batch_remaining -= 1
	_brew_batch_attempts += 1
	var step_rid: String = str(step.get("rid", ""))
	var step_extra: String = str(step.get("extra_arg", ""))
	if _brew_batch_max_attempts > 1:
		var batch_meta: Dictionary = {
			"batch_total": _brew_batch_max_attempts,
			"batch_index": _brew_batch_attempts,
			"seasons": _brew_batch_max_attempts if _brew_batch_attempts == 1 else 1,
			"preflight_batch": true,
			"preflight_bypass": _brew_batch_attempts > 1,
		}
		action_requested.emit("craft", [step_rid, step_extra, batch_meta])
	else:
		action_requested.emit("craft", [step_rid, step_extra])


func _advance_brew_batch_after_view(v: Dictionary) -> void:
	if _brew_batch_queue.is_empty() or _brew_batch_remaining <= 0 or _brew_batch_attempts >= _brew_batch_max_attempts:
		_clear_brew_batch()
		return
	if locked or (is_inside_tree() and not is_visible_in_tree()):
		_clear_brew_batch()
		return
	var cur_brews: int = _brew_progress_count(v)
	var next_step: Dictionary = Dictionary(_brew_batch_queue[0])
	var target_rid: String = str(next_step.get("rid", ""))
	var extra_arg: String = str(next_step.get("extra_arg", ""))
	var alch: Dictionary = Dictionary(v.get("alchemy", {}))
	var dual_ok: bool = bool(alch.get("dual_furnace_unlocked", false))
	var target_rec: Dictionary = {}
	var extra_rec: Dictionary = {}
	for raw_r in Array(alch.get("recipes", [])):
		if not (raw_r is Dictionary):
			continue
		var rd: Dictionary = raw_r as Dictionary
		var rid_s: String = str(rd.get("id", ""))
		if rid_s == target_rid:
			target_rec = rd
		if extra_arg != "" and rid_s == extra_arg:
			extra_rec = rd
	var still_craftable: bool = bool(target_rec.get("can_craft", false))
	if still_craftable and extra_arg != "":
		var dq_next: Dictionary = _resolve_dual_furnace_quote(alch, target_rid, extra_arg, 1)
		if not dq_next.is_empty():
			still_craftable = bool(dq_next.get("ok", false)) and int(dq_next.get("max_joint_batches", 0)) >= 1
		elif not dual_ok or not bool(extra_rec.get("can_craft", false)):
			still_craftable = false
		elif extra_arg == target_rid and target_rec.has("max_craftable") and int(target_rec.get("max_craftable", 0)) < 2:
			still_craftable = false
		elif extra_arg != target_rid and alch.has("linh_thach"):
			var need_fuel: int = int(target_rec.get("fuel", 0)) + int(extra_rec.get("fuel", 0))
			if int(alch.get("linh_thach", 0)) < need_fuel:
				still_craftable = false
	if not still_craftable:
		_clear_brew_batch()
		return
	if cur_brews >= 0:
		_brew_batch_prev_total = cur_brews
	_emit_next_brew_batch.call_deferred()


func _resolve_dual_furnace_quote(alch: Dictionary, rid: String, extra_arg: String, batch_count: int) -> Dictionary:
	if rid == "" or extra_arg == "":
		return {}
	var req_n: int = maxi(1, batch_count)
	if dual_furnace_quote_reader.is_valid():
		var raw_q: Variant = dual_furnace_quote_reader.call(rid, extra_arg, req_n)
		if raw_q is Dictionary and not (raw_q as Dictionary).is_empty():
			return raw_q as Dictionary
	var qmap_v: Variant = alch.get("dual_furnace_quotes", view.get("dual_furnace_quotes", null))
	if qmap_v is Dictionary:
		var qmap: Dictionary = qmap_v as Dictionary
		var k_batch: String = "%s|%s|%d" % [rid, extra_arg, req_n]
		if qmap.get(k_batch, null) is Dictionary:
			return qmap[k_batch] as Dictionary
		var k_pair: String = "%s|%s" % [rid, extra_arg]
		if qmap.get(k_pair, null) is Dictionary:
			return qmap[k_pair] as Dictionary
	for raw_single in [alch.get("dual_furnace_quote", null), view.get("dual_furnace_quote", null)]:
		if raw_single is Dictionary and not (raw_single as Dictionary).is_empty():
			var qd: Dictionary = raw_single as Dictionary
			var f1_id: String = str(Dictionary(qd.get("furnace_1", {})).get("id", ""))
			var f2_id: String = str(Dictionary(qd.get("furnace_2", {})).get("id", ""))
			if (f1_id == "" or f1_id == rid) and (f2_id == "" or f2_id == extra_arg):
				return qd
	return {}


func _dual_quote_error_text(reason_code: String) -> String:
	match reason_code:
		"ingredient_competition":
			return _tf("ui.abode.dual_quote.err_competition", "Not enough shared herbs to brew both furnaces together.")
		"insufficient_stones":
			return _tf("ui.abode.dual_quote.err_stones", "Not enough spirit stones for combined fuel and kiln fees.")
		"dual_furnace_locked":
			return _tf("ui.abode.dual_quote.err_locked", "Dual-Furnace Alchemy is not unlocked.")
		_:
			return _t("ui.abode.cannot_brew_now")


## Renders the Alchemy Cauldron (Luyện Đan) recipe browser & dual-furnace controls (MP-02, ADR-0006).
func _build_alchemy_cauldron(_v: Dictionary, alch: Dictionary) -> void:
	var skill_lv: int = int(alch.get("skill_level", 0))
	var ready_n: int = int(alch.get("ready_count", 0))
	var total_n: int = int(alch.get("total_count", 0))
	var dual_ok: bool = bool(alch.get("dual_furnace_unlocked", false))
	var recipes: Array = Array(alch.get("recipes", []))
	_sec("alchemy", _t("ui.abode.alchemy_cauldron_title"))
	var stat_row := _UI.hflow(_into, 8, 4, "AlchemyHeaderRow")
	_UI.lbl(
		stat_row,
		_t("ui.abode.alchemy_header_stats", {"p0": skill_lv, "p1": ready_n, "p2": total_n}),
		13,
		Illustrated.GILT,
		false,
		&"RowLabel"
	)
	var filter_row := _UI.hflow(_into, 5, 3, "AlchemyFilterRow")
	for fspec in [
		["all", _t("ui.abode.alchemy_filter_all", {"p0": total_n})],
		["ready", _t("ui.abode.alchemy_filter_ready", {"p0": ready_n})],
		["breakthrough", _t("ui.abode.alchemy_filter_breakthrough")],
		["cultivation", _t("ui.abode.alchemy_filter_cultivation")],
		["recovery", _t("ui.abode.alchemy_filter_recovery")],
	]:
		var fk: String = str(fspec[0])
		var flbl: String = str(fspec[1])
		var fb := _UI.btn(
			filter_row,
			flbl,
			func():
				_alchemy_filter = fk
				_rebuild(),
			"AlchemyFilter_" + fk,
			&"",
			Vector2(0, 26),
			null,
			false,
			12
		)
		fb.toggle_mode = true
		fb.set_pressed_no_signal(_alchemy_filter == fk)
		_UI.style_active_tab(fb, _alchemy_filter == fk, true)

	if dual_ok:
		var dual_row := _UI.hbox(_into, 6, "AlchemyDualFurnaceRow", true)
		_UI.lbl(dual_row, _t("ui.abode.dual_furnace_second_pill"), 12, Illustrated.GILT, false, &"RowLabel")
		var dopt := OptionButton.new()
		dopt.name = "DualFurnaceSelect"
		dopt.add_item(_t("ui.fight.none"), 0)
		var dual_ids: Array[String] = [""]
		var d_sel: int = 0
		for raw_r in recipes:
			if raw_r is Dictionary and bool((raw_r as Dictionary).get("can_craft", false)):
				var rd: Dictionary = raw_r as Dictionary
				var rid: String = str(rd.get("id", ""))
				dual_ids.append(rid)
				dopt.add_item(str(rd.get("name", rid)), dual_ids.size() - 1)
				if rid == _alchemy_second_recipe:
					d_sel = dual_ids.size() - 1
		dopt.select(d_sel)
		_alchemy_second_recipe = dual_ids[d_sel]
		dopt.item_selected.connect(
			func(idx: int):
				if idx >= 0 and idx < dual_ids.size():
					_alchemy_second_recipe = dual_ids[idx]
					_rebuild()
		)
		TooltipLayer.set_tip(
			dopt,
			{"title": _t("ui.abode.dual_furnace_second_pill"), "summary": _t("ui.abode.dual_furnace_tip")}
		)
		dual_row.add_child(dopt)

	var filtered: Array = []
	for raw_r in recipes:
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		if _alchemy_filter == "ready" and not bool(r.get("can_craft", false)):
			continue
		elif _alchemy_filter == "breakthrough" and not bool(r.get("is_breakthrough", false)):
			continue
		elif _alchemy_filter == "cultivation" and str(r.get("category", "")) != "cultivation":
			continue
		elif _alchemy_filter == "recovery" and not (str(r.get("category", "")) in ["recovery", "utility"]):
			continue
		filtered.append(r)

	if filtered.is_empty():
		_ln(_t("ui.abode.no_matching_recipes"))
		return

	var list_box := _UI.vbox(_into, 5, "AlchemyRecipeList")
	for r in filtered:
		var rid: String = str(r.get("id", ""))
		var rname: String = str(r.get("name", rid))
		var can_c: bool = bool(r.get("can_craft", false))
		var is_bt: bool = bool(r.get("is_breakthrough", false))
		var succ_pct: float = float(r.get("success_pct", 0.0))
		var fuel_lt: int = int(r.get("fuel", 0))
		var min_lv: int = int(r.get("min_level", 1))
		var yld: int = int(r.get("yield", 1))
		var card := _UI.panel(
			list_box,
			Illustrated.recess(
				Illustrated.PAPER_TILE,
				Illustrated.BRASS if can_c else Color(Illustrated.SEPIA, 0.72),
				1,
				6.0,
				2
			),
			"AlchemyRecipeCard_" + rid
		)
		var cbox := _UI.vbox(card, 3)
		var top := _UI.hbox(cbox, 8, "", true)
		_framed_icon_socket(
			top,
			_pill_icon_texture(rid),
			28.0,
			Illustrated.BRASS if can_c else Illustrated.BRASS_DIM,
			"AlchemyPillIcon_" + rid
		)
		var rname_lbl := _UI.wlbl(top, rname, 14, Illustrated.INK if can_c else Color(Illustrated.INK, 0.74), &"RowLabel", "", true)
		rname_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if is_bt:
			_UI.icon_pill(top, "badge_star_dao", _t("ui.abode.breakthrough_tag"), Color("#3E1A16"), Illustrated.BRASS, Color("#F7E0A3"), 11, 12)
		var meta_txt: String = _t(
			"ui.abode.alchemy_recipe_meta",
			{
				"p0": min_lv,
				"p1": "%.0f" % succ_pct,
				"p2": yld,
				"p3": HudReadouts.stones_text(float(fuel_lt)),
			}
		)
		var meta_lbl := _UI.lbl(cbox, meta_txt, 12, Illustrated.GILT)
		var bd_d: Dictionary = Dictionary(r.get("success_breakdown", {}))
		if not bd_d.is_empty():
			TooltipLayer.set_tip(
				meta_lbl,
				structured_breakdown_tip(
					rname,
					bd_d,
					str(r.get("desc", "")),
					_loc()
				)
			)
		var ings: Array = Array(r.get("ingredients_summary", []))
		if not ings.is_empty():
			_UI.wlbl(
				cbox,
				_t("ui.abode.ingredients_line", {"p0": ", ".join(PackedStringArray(ings))}),
				12,
				Color(Illustrated.INK, 0.85)
			)
		var why: String = ""
		if locked:
			why = _t("ui.window.locked_event_waits")
		elif not can_c:
			why = str(r.get("reason", _t("ui.abode.cannot_brew_now")))
		var brew_key: String = "craft:" + rid
		var extra_arg: String = _alchemy_second_recipe if (dual_ok and _alchemy_second_recipe != "") else ""
		var dual_quote_1: Dictionary = _resolve_dual_furnace_quote(alch, rid, extra_arg, 1) if extra_arg != "" else {}
		var max_brews: int = clampi(int(r.get("max_craftable", r.get("max_brews", 1 if can_c else 0))), 1, 20)
		if not dual_quote_1.is_empty():
			var mj: int = int(dual_quote_1.get("max_joint_batches", 0))
			max_brews = clampi(mj, 0, 20)
		var sel_qty: int = int(_alchemy_batch_qty.get(rid, 1)) if not is_bt else 1
		if sel_qty > 1 and sel_qty > maxi(1, max_brews):
			sel_qty = 0 if max_brews > 1 else 1
		var eff_count: int = (
			maxi(1, max_brews)
			if sel_qty == 0
			else clampi(sel_qty, 1, maxi(1, max_brews))
		)
		var dual_quote: Dictionary = (
			_resolve_dual_furnace_quote(alch, rid, extra_arg, eff_count)
			if (extra_arg != "" and (eff_count != 1 or dual_quote_1.is_empty()))
			else dual_quote_1
		)
		if not dual_quote.is_empty():
			var dq_panel := _UI.panel(
				cbox,
				Illustrated.recess(Color("#D6C69F"), Illustrated.BRASS_DIM, 1, 5.0, 2),
				"DualFurnaceQuote_" + rid
			)
			var dq_box := _UI.vbox(dq_panel, 2, "DualFurnaceQuoteBox_" + rid)
			var f1d: Dictionary = Dictionary(dual_quote.get("furnace_1", {}))
			var f2d: Dictionary = Dictionary(dual_quote.get("furnace_2", {}))
			var f1_name: String = str(f1d.get("name", rname))
			var f2_name: String = str(f2d.get("name", extra_arg))
			var f1_pct: float = float(f1d.get("chance_pct", succ_pct))
			var f2_pct: float = float(f2d.get("chance_pct", 0.0))
			var dq_fuel: int = int(dual_quote.get("total_fuel_lt", fuel_lt))
			var dq_gp: int = int(dual_quote.get("total_gp_fee_lt", 0))
			var dq_total: int = int(dual_quote.get("total_lt", dq_fuel + dq_gp))
			var dq_max_joint: int = int(dual_quote.get("max_joint_batches", max_brews))
			var dq_use_kiln: bool = bool(dual_quote.get("use_gp_kiln", dq_gp > 0))
			_UI.wlbl(
				dq_box,
				_tf(
					"ui.abode.dual_quote.header",
					"Dual-Furnace Quote: {r1} ({p1}%) + {r2} ({p2}%)",
					{"r1": f1_name, "p1": "%.1f" % f1_pct, "r2": f2_name, "p2": "%.1f" % f2_pct}
				),
				12,
				Illustrated.INK,
				&"RowLabel",
				"DualQuoteHeader_" + rid,
				true
			)
			var cost_line: String = (
				_tf(
					"ui.abode.dual_quote.cost_line_gp",
					"Combined Fuel: {fuel} + Master Kiln Fee: {gp} = {total} · Max joint batches: ×{max}",
					{
						"fuel": HudReadouts.stones_text(float(dq_fuel)),
						"gp": HudReadouts.stones_text(float(dq_gp)),
						"total": HudReadouts.stones_text(float(dq_total)),
						"max": dq_max_joint,
					}
				)
				if (dq_gp > 0 or dq_use_kiln)
				else _tf(
					"ui.abode.dual_quote.cost_line",
					"Combined Fuel: {fuel} · Total: {total} · Max joint batches: ×{max}",
					{
						"fuel": HudReadouts.stones_text(float(dq_fuel)),
						"total": HudReadouts.stones_text(float(dq_total)),
						"max": dq_max_joint,
					}
				)
			)
			_UI.wlbl(dq_box, cost_line, 12, Illustrated.GILT, &"", "DualQuoteCost_" + rid, true)
			if bool(dual_quote.get("ingredient_competition", false)):
				_UI.wlbl(
					dq_box,
					_tf(
						"ui.abode.dual_quote.competition",
						"Shared herb competition: max ×{max} joint (solo ×{s1} / ×{s2})",
						{
							"max": dq_max_joint,
							"s1": int(dual_quote.get("max_solo_1", 0)),
							"s2": int(dual_quote.get("max_solo_2", 0)),
						}
					),
					12,
					RosewoodTheme.semantic_bad_paper(colourblind),
					&"RowLabel",
					"DualQuoteCompetition_" + rid,
					true
				)
			if why == "" and not bool(dual_quote.get("ok", true)):
				why = _dual_quote_error_text(str(dual_quote.get("reason", "")))
		if str(_armed.get("key", "")) == brew_key:
			_confirm_rows(cbox)
		else:
			var act_row := _UI.hflow(cbox, 6, 4)
			if not is_bt:
				var qty_row := _UI.hbox(act_row, 4, "BrewQtyRow_" + rid)
				for q_opt in [1, 3, 5, 0]:
					var q_dis: bool = (q_opt > 1 and max_brews < q_opt) or (q_opt == 0 and max_brews <= 0)
					var q_lbl: String = _t("ui.abode.brew_qty_max") if q_opt == 0 else ("×%d" % q_opt)
					var q_sel: bool = (not q_dis) and sel_qty == q_opt
					var qb := _UI.btn(
						qty_row,
						q_lbl,
						func():
							_alchemy_batch_qty[rid] = q_opt
							_rebuild(),
						"BrewQty_%s_%s" % [rid, "max" if q_opt == 0 else str(q_opt)],
						&"",
						Vector2(38, 28),
						null,
						q_dis,
						12
					)
					_UI.ctl(qb, {"toggle": true, "pressed": q_sel})
					if q_dis:
						_style_disabled_button(qb)
					else:
						_UI.style_active_tab(qb, q_sel, true)
			var is_batch: bool = (not is_bt) and eff_count > 1
			var btn_lbl: String = (
				_t("ui.abode.brew_batch_btn", {"p0": eff_count}) if is_batch else _t("ui.abode.brew_btn")
			)
			var confirm_txt: String = ""
			if not dual_quote.is_empty():
				var cf1: Dictionary = Dictionary(dual_quote.get("furnace_1", {}))
				var cf2: Dictionary = Dictionary(dual_quote.get("furnace_2", {}))
				var cfuel: int = int(dual_quote.get("total_fuel_lt", fuel_lt))
				var cgp: int = int(dual_quote.get("total_gp_fee_lt", 0))
				var ctot: int = int(dual_quote.get("total_lt", cfuel + cgp))
				var gp_part: String = (
					_tf("ui.abode.dual_quote.gp_part", ", Master Kiln Fee {gp}", {"gp": HudReadouts.stones_text(float(cgp))})
					if cgp > 0
					else ""
				)
				confirm_txt = _tf(
					"ui.abode.dual_quote.confirm",
					"Dual-Furnace ×{n}: {r1} ({p1}%) + {r2} ({p2}%) · Total {total} (Fuel {fuel}{gp_part}) · Max joint ×{max}.",
					{
						"n": eff_count,
						"r1": str(cf1.get("name", rname)),
						"p1": "%.1f" % float(cf1.get("chance_pct", succ_pct)),
						"r2": str(cf2.get("name", extra_arg)),
						"p2": "%.1f" % float(cf2.get("chance_pct", 0.0)),
						"total": HudReadouts.stones_text(float(ctot)),
						"fuel": HudReadouts.stones_text(float(cfuel)),
						"gp_part": gp_part,
						"max": int(dual_quote.get("max_joint_batches", max_brews)),
					}
				)
				if bool(dual_quote.get("ingredient_competition", false)):
					confirm_txt += " " + _tf(
						"ui.abode.dual_quote.competition",
						"Shared herb competition: max ×{max} joint (solo ×{s1} / ×{s2})",
						{
							"max": int(dual_quote.get("max_joint_batches", max_brews)),
							"s1": int(dual_quote.get("max_solo_1", 0)),
							"s2": int(dual_quote.get("max_solo_2", 0)),
						}
					)
			else:
				confirm_txt = (
					_t(
						"ui.abode.brew_batch_confirm",
						{
							"p0": rname,
							"p1": eff_count,
							"p2": "%.0f" % succ_pct,
							"p3": HudReadouts.stones_text(float(fuel_lt))
						}
					)
					if is_batch
					else _t(
						"ui.abode.brew_confirm_text",
						{"p0": rname, "p1": "%.0f" % succ_pct, "p2": HudReadouts.stones_text(float(fuel_lt))}
					)
				)
			var b_btn: Button = _act(
				btn_lbl,
				act_row,
				why,
				{
					"action": "__brew_batch__" if is_batch else "craft",
					"args": [rid, extra_arg, eff_count] if is_batch else [rid, extra_arg],
					"key": brew_key,
					"text": confirm_txt,
					"confirm_label": btn_lbl,
				}
			)
			b_btn.name = "BrewBtn_" + rid
			if why == "":
				b_btn.theme_type_variation = &"CommitButton"


## Renders the Realms (#8) Spirit Field Plant Plan & Manual-Sow Downgrade Warning panel
## (guidance-layer.md Rule 4, Formula F2, AC-GL-25). Strictly fed by deep-copied `GameQuery.plant_plan(s)` payloads.
func _build_plant_plan(v: Dictionary, pp: Dictionary) -> void:
	var rec_id: String = str(pp.get("recipe_id", ""))
	var rec_name: String = _humanize_herb_id(
		str(pp.get("recipe_name", rec_id if rec_id != "" else _t("ui.abode.breakthrough_pill")))
	)
	_sec("plant_plan", _t("ui.abode.spirit_field_plant_plan", {"p0": rec_name}))
	var pp_heading: Control = _headings.get("plant_plan") as Control
	if pp_heading != null:
		pp_heading.focus_mode = Control.FOCUS_NONE
	var b_rem: int = int(pp.get("b_remaining", 0))
	var p_none: float = float(pp.get("p_none", 1.0))
	var y_first: float = float(pp.get("years_first", INF))
	var n_plots: int = int(pp.get("n_plots", 0))
	var zero_g: bool = bool(pp.get("zero_growth", false))
	var plus_one: int = int(pp.get("plus_one_plot_b", b_rem))
	var plus_delta: int = maxi(0, plus_one - b_rem)
	var growth_step: Dictionary = Dictionary(pp.get("growth_step", {}))
	var growth_txt: String = str(growth_step.get("text", ""))
	if growth_txt == "":
		var g_pct: float = float(pp.get("next_growth_step_pct", INF))
		growth_txt = (
			_t("ui.abode.attempt_time_capped_refill_time_limits_brews")
			if is_inf(g_pct)
			else _t("ui.abode.next_brew_step_herb_growth", {"p0": int(roundf(g_pct))})
		)
	var eta_txt: String = (
		_t("ui.abode.ready_now")
		if (not is_inf(y_first) and y_first <= 0.0)
		else (_t("ui.abode.unreachable") if is_inf(y_first) else (_t("ui.abode.y", {"p0": "%.1f" % (y_first)})))
	)
	var summary_lbl_clean: String = _strip_formula_symbols(_t("ui.abode.brews_before_lifespan_b_remaining"))
	var risk_lbl_clean: String = _strip_formula_symbols(_t("ui.abode.no_pill_risk_p_none"))
	var fact_clean: String = _strip_formula_symbols(
		_t(
			"ui.abode.b_remaining_p_none_active_plots",
			{"p0": b_rem, "p1": "%.1f" % (p_none * 100.0), "p2": n_plots}
		)
	)
	var summary_row := _rw(
		summary_lbl_clean,
		"%d  ·  %s %.1f%%  ·  %s %s" % [b_rem, risk_lbl_clean, p_none * 100.0, _t("ui.abode.n_1st_ripe"), eta_txt],
		{
			"id": "abode_plant_plan_summary",
			"title": _t("ui.abode.spirit_field_plant_plan_2"),
			"fact": fact_clean,
			"summary": _t("ui.abode.optimal_staggered_multi_plot_schedule_maximi")
		}
	)
	summary_row.name = "PlantPlanSummaryRow"
	var formula_meta := Label.new()
	formula_meta.name = "PlantPlanFormulaMeta"
	formula_meta.text = "B_remaining = %d · P_none = %.1f%%" % [b_rem, p_none * 100.0]
	formula_meta.visible = false
	_into.add_child(formula_meta)
	var hints_txt: String = (
		_fix_plural(_t("ui.abode.n_1_plot_brew_s", {"p0": plus_delta}), plus_delta)
		if plus_delta > 0
		else _t("ui.abode.n_1_plot_0_brews_already_capped")
	)
	var delta_row := _rw(
		_t("ui.abode.scaling_hints"),
		"%s  ·  %s" % [hints_txt, growth_txt],
		{
			"id": "abode_plant_plan_scaling",
			"title": _t("ui.abode.plot_herb_growth_scaling"),
			"fact": hints_txt,
			"summary": growth_txt
		}
	)
	delta_row.name = "PlantPlanScalingRow"
	if zero_g:
		var zg_w: PanelContainer = _warning_row(
			_strip_formula_symbols(_t("ui.abode.no_herb_can_ripen_at_current_growth_h_0_held"))
		)
		zg_w.name = "PlantPlanZeroGrowthWarn"
		_into.add_child(zg_w)
	for raw_w in Array(pp.get("warnings", [])):
		var ws: String = str(raw_w).strip_edges()
		if ws != "":
			_into.add_child(_warning_row(ws))

	# Staggered plot queue preview (e.g. Plot 1: K -> K -> C | Plot 2: K -> C -> K | Plot 3: C -> K -> K)
	var queues: Array = Array(pp.get("plot_queues", []))
	var sched: Array = Array(pp.get("schedule", []))
	var q_box := _UI.vbox(_into, 3, "PlantPlanScheduleBox")
	var total_plots_shown: int = maxi(n_plots, queues.size())
	_UI.lbl(
		q_box,
		_fix_plural(_t("ui.abode.staggered_plot_queue_plot_s", {"p0": total_plots_shown}), total_plots_shown),
		12,
		Illustrated.GILT,
		false,
		&"RowLabel"
	)
	var plot_cnt: int = maxi(queues.size(), sched.size())
	if plot_cnt == 0:
		_UI.lbl(q_box, _t("ui.abode.no_active_plots_available"), 0, Illustrated.INK)
	else:
		for p_i in plot_cnt:
			var tokens: PackedStringArray = PackedStringArray()
			if p_i < sched.size() and sched[p_i] is Array and not (sched[p_i] as Array).is_empty():
				for raw_tk in Array(sched[p_i]):
					if raw_tk is Dictionary:
						var tk: Dictionary = raw_tk as Dictionary
						var hlabel: String = _humanize_herb_id(str(tk.get("name", tk.get("label", tk.get("herb", "?")))))
						var fy: float = float(tk.get("finish_years", 0.0))
						tokens.append("%s (%.0fy)" % [hlabel, fy] if fy > 0.0 else hlabel)
			elif p_i < queues.size() and queues[p_i] is Array:
				for raw_q in Array(queues[p_i]):
					tokens.append(_humanize_herb_token(str(raw_q)))
			var p_card := _UI.panel(
				q_box,
				Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 5.0, 2),
				"PlantPlanPlot_%d" % p_i
			)
			var p_txt: String = _t(
				"ui.abode.plot",
				{
					"p0": p_i + 1,
					"p1": " → ".join(tokens) if not tokens.is_empty() else _t("ui.abode.idle_holds_ripe_stock")
				}
			)
			_UI.rtxt(
				p_card,
				_decorate_abode_line(p_txt, 13, "building:spirit_fields", true),
				13,
				Illustrated.INK,
				true,
				"",
				false,
				p_txt
			)
			TooltipLayer.set_tip(
				p_card,
				{
					"id": "abode_plant_plot:%d" % p_i,
					"title": _t("ui.abode.spirit_field_plot", {"p0": p_i + 1}),
					"summary": p_txt
				}
			)

	# One-click [Apply Plan] button (Confirm in place; disabled with explicit reason tooltip when unavailable).
	var steps: Array = Array(pp.get("recommended_steps", []))
	var seed_cost: int = int(pp.get("seed_cost_lt", 0))
	var can_apply: bool = bool(pp.get("can_apply_now", bool(v.get("here", false))))
	var w2_blocked: bool = bool(pp.get("w2_blocked", false))
	var apply_why: String = ""
	if locked:
		apply_why = _t("ui.window.locked_event_waits")
	elif not can_apply:
		apply_why = _t("ui.abode.travel_home_or_unlock_portable_cave_abode_to")
	elif steps.is_empty():
		apply_why = (
			str(pp.get("w2_block_reason", _t("ui.abode.seed_purchases_blocked_w2_rarity_market_gate")))
			if w2_blocked
			else _t("ui.abode.all_free_plots_are_already_aligned_with_the")
		)
	var apply_wrap := _UI.vbox(_into, 4, "ApplyPlanBox")
	if str(_armed.get("action", "")) == "apply_plant_plan":
		_confirm_rows(apply_wrap)
	else:
		var apply_row := _UI.hflow(apply_wrap, 8, 4, "ApplyPlanRow")
		var step_word: String = "step" if steps.size() == 1 else "steps"
		var apply_label: String = (
			"%s (%d %s)" % [_t("ui.abode.apply_plan"), steps.size(), step_word]
			if not steps.is_empty()
			else _t("ui.abode.apply_plan")
		)
		var apply_btn: Button = _act(
			apply_label,
			apply_row,
			apply_why,
			{
				"action": "apply_plant_plan",
				"args": [rec_id],
				"key": "apply_plant_plan",
				"text": _fix_plural(
					_t(
						"ui.abode.apply_plant_plan_step_s_linh_thach_in_seeds",
						{"p0": steps.size(), "p1": HudReadouts.stones_text(float(seed_cost))}
					),
					steps.size()
				),
			}
		)
		apply_btn.name = "ApplyPlanBtn"
		if not steps.is_empty() and seed_cost > 0:
			var cost_pill := _UI.panel(
				apply_row,
				Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 5.0, 3),
				"ApplyPlanSeedCost"
			)
			cost_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var cost_num: String = HudReadouts.stones_text(float(seed_cost))
			var cost_bb: String = _replace_lt_with_icon("%s LT" % cost_num, 14)
			_UI.rtxt(cost_pill, cost_bb, 13, Illustrated.INK, false, "", false, "%s Spirit Stones" % cost_num)
		if apply_why == "":
			apply_btn.theme_type_variation = &"CommitButton"
			(
				TooltipLayer
				. set_tip(
					apply_btn,
					{
						"id": "abode_apply_plant_plan",
						"title": _t("ui.abode.apply_plant_plan"),
						"fact": _fix_plural(
							_t(
								"ui.abode.step_s_linh_thach",
								{"p0": steps.size(), "p1": HudReadouts.stones_text(float(seed_cost))}
							),
							steps.size()
						),
						"summary": _t("ui.abode.harvests_ripe_plan_herbs_and_plants_empty_pl"),
					}
				)
			)

	# Manual-Sow Downgrade Warning (non-colour-only [!] callout + optional interactive check).
	var ms_warn: Dictionary = (
		_manual_sow_result if not _manual_sow_result.is_empty() else Dictionary(v.get("manual_sow_warning", {}))
	)
	var sow_opts: Array = Array(v.get("manual_sow_options", []))
	if not sow_opts.is_empty() and manual_sow_evaluator.is_valid():
		var ms_row := _UI.hbox(_into, 6, "ManualSowTestRow")
		var ms_lbl := _UI.lbl(ms_row, _t("ui.abode.manual_sow_check"))
		ms_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var opt_btn := OptionButton.new()
		opt_btn.name = "ManualSowHerbSelect"
		for i in sow_opts.size():
			var so: Dictionary = sow_opts[i] as Dictionary
			opt_btn.add_item(_humanize_herb_id(str(so.get("name", so.get("id", "?")))), i)
			if str(so.get("id", "")) == _manual_sow_target:
				opt_btn.select(i)
		opt_btn.item_selected.connect(
			func(idx: int):
				if idx >= 0 and idx < sow_opts.size():
					_manual_sow_target = str((sow_opts[idx] as Dictionary).get("id", ""))
					_manual_sow_result = Dictionary(manual_sow_evaluator.call(_manual_sow_plot, _manual_sow_target))
					_rebuild()
		)
		TooltipLayer.set_tip(
			opt_btn,
			{
				"id": "abode_manual_sow_select",
				"title": _t("ui.abode.preview_manual_sow"),
				"summary": _t("ui.abode.check_whether_manually_sowing_a_herb_on_an_o")
			}
		)
		ms_row.add_child(opt_btn)
	if bool(ms_warn.get("downgrade", false)):
		var b_man: int = int(ms_warn.get("b_manual", 0))
		var b_pl: int = int(ms_warn.get("b_plan", b_rem))
		var w_txt: String = str(ms_warn.get("warning", ""))
		if w_txt == "":
			w_txt = _t(
				"ui.abode.this_layout_brews_the_plan_brews_pill_failur",
				{"p0": b_man, "p1": b_pl, "p2": "%.0f" % (p_none * 100.0)}
			)
		var warn_card := _UI.panel(null, null, "ManualSowWarningRow")
		var wsb := _UI.sb(Color("#F5E2BC"), Illustrated.CINNABAR, 2, 4, 10.0, 6.0)
		warn_card.add_theme_stylebox_override(&"panel", wsb)
		var wh := _UI.hbox(warn_card, 8)
		_UI.icon_pill(
			wh, "status_warn", _t("ui.abode.downgrade"), Illustrated.CINNABAR, Illustrated.BRASS, Illustrated.BONE, 12, 14
		)
		var wl := _UI.wlbl(wh, w_txt, 13, Illustrated.CINNABAR, &"", "ManualSowWarningLabel", true)
		wl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
		TooltipLayer.set_tip(
			warn_card,
			{
				"id": "abode_manual_sow_downgrade",
				"title": _t("ui.abode.manual_sow_downgrade_warning"),
				"fact": _t("ui.abode.manual_brew_s_vs_plan_brew_s", {"p0": b_man, "p1": b_pl}),
				"summary": w_txt
			}
		)
		_into.add_child(warn_card)


## A sample Foundation Establishment Plant Plan view for screenshot evidence and tests (AC-GL-25).
## Pure display data: matches the worked F2 Foundation Establishment fixture (`B_remaining = 2`,
## staggered `K-K-C / K-C-K / C-K-K`, `+1 plot: +1 brew`, `+15% herb growth`, manual-sow downgrade).
static func sample_plant_plan_view() -> Dictionary:
	var v: Dictionary = sample_view()
	v["plant_plan"] = {
		"has_recipe": true,
		"recipe_id": "ket_dan_dan",
		"recipe_name": "Kết Đan Đan (Core Formation Pill)",
		"b_remaining": 2,
		"p_none": 0.1296,
		"years_first": 42.0,
		"n_plots": 3,
		"zero_growth": false,
		"plus_one_plot_b": 3,
		"next_growth_step_pct": 15.0,
		"growth_step": {"ok": true, "next_growth_step_pct": 15.0, "text": "Next brew step: +15% herb growth"},
		"can_apply_now": true,
		"w2_blocked": false,
		"seed_cost_lt": 90,
		"plot_queues":
		[
			["Kim Tủy Quả (42y)", "Kim Tủy Quả (42y)", "Companion (18y)"],
			["Kim Tủy Quả (42y)", "Companion (18y)", "Kim Tủy Quả (42y)"],
			["Companion (18y)", "Kim Tủy Quả (42y)", "Kim Tủy Quả (42y)"]
		],
		"recommended_steps":
		[
			{"op": "plant_seed", "plot": 0, "target_id": "kim_tuy_qua", "cost_lt": 35},
			{"op": "plant_seed", "plot": 1, "target_id": "kim_tuy_qua", "cost_lt": 35},
			{"op": "plant_seed", "plot": 2, "target_id": "hoa_linh_thao", "cost_lt": 20}
		],
		"warnings": [],
	}
	v["manual_sow_warning"] = {
		"ok": true,
		"downgrade": true,
		"b_manual": 1,
		"b_plan": 2,
		"p_none_manual": 0.36,
		"p_none_plan": 0.1296,
		"warning":
		"Manual sow on Plot 1 (Huyết Long Thảo, 60y): This layout brews 1; the plan brews 2 (13% pill failure risk)."
	}
	return v


## A sample view for screenshot evidence and tests (AC-CA-21: a grade-3 abode with a dormant work and a clamped cap).
## It is display data only: nothing reads or changes the session.
static func sample_view() -> Dictionary:
	return {
		"has_home": true,
		"here": true,
		"home_place": {"id": "pl_fix", "name": "Thanh Phong Cốc", "art": 2},
		"at": "Thanh Phong Cốc",
		"event_waiting": false,
		"kind": "abode",
		"grade": 3,
		"slots": 3,
		"used": 3,
		"upkeep": 40,
		"rent_paid": 0,
		"origin": false,
		"pending": 0,
		"unpaid": 0,
		"next": {"grade": 4, "cost": 4800, "slots": 4, "realm_ok": false},
		"works":
		[
			{
				"key": "w:tended_abode",
				"id": "tended_abode",
				"kind": "work",
				"name": "Dưỡng động phủ",
				"level": 3,
				"max": 0,
				"eff": 3,
				"dormant": false,
				"stat": "density",
				"share": false,
				"gain": "+0.06 density",
				"upkeep": 0,
				"element": "",
				"next_cost": {}
			},
			{
				"key": "f:tu_linh",
				"id": "tu_linh",
				"kind": "array",
				"name": "Tụ Linh Trận",
				"level": 5,
				"max": 5,
				"eff": 5,
				"dormant": false,
				"stat": "home_array_density",
				"share": false,
				"gain": "+0.60 home array density",
				"upkeep": 0,
				"element": "",
				"next_cost": {}
			},
			{
				"key": "w:focus_array",
				"id": "focus_array",
				"kind": "work",
				"name": "Tụ nguyên trận",
				"level": 3,
				"max": 0,
				"eff": 3,
				"dormant": false,
				"stat": "share",
				"share": true,
				"gain": "+12 share",
				"upkeep": 3,
				"element": "hoa",
				"next_cost": {"lt": 1250, "materials": 1, "seasons": 0}
			},
			{
				"key": "w:private_spring",
				"id": "private_spring",
				"kind": "work",
				"name": "Linh tuyền",
				"level": 2,
				"max": 0,
				"eff": 0,
				"dormant": true,
				"stat": "share",
				"share": true,
				"gain": "",
				"upkeep": 0,
				"element": "thuy",
				"next_cost": {"lt": 1200, "materials": 1, "seasons": 1}
			}
		],
		"clamps": ["Layer 1 upkept density +0.85 clamped at 0.75 (Formula B)"],
		"density": {"total": 1.85, "lines": ["density = 1.85", "  base 1.10", "  layer 1 +0.75 (clamped at 0.75)"]},
		"catalogue": [],
		"rent": [],
		"claim": {}
	}


# --- Great Projects Phase-2 Own-Ground Monument & Tụ Linh Trận Upkeep Hook (System #49) -------------------------


func _fmt_int(n: int) -> String:
	var l: Loc = _loc()
	return l.fmt.format_int(n) if l != null else str(n)


func _gp_resolve(key_or_fallback: String, fallback: String = "") -> String:
	return _UI.gp_resolve(_loc(), key_or_fallback, fallback)


func _gp_display_title(rec: Dictionary) -> String:
	return _UI.gp_display_title(_loc(), rec)


static func _has_standing_own_monument(v: Dictionary) -> bool:
	var gp_v: Variant = v.get("great_project", null)
	if not (gp_v is Dictionary):
		return false
	var rec_v: Variant = (gp_v as Dictionary).get("record", null)
	if not (rec_v is Dictionary):
		return false
	var rec: Dictionary = rec_v as Dictionary
	return int(rec.get("stage", 0)) >= 1 or int(rec.get("pool_lt", 0)) > 0


static func _gp_pill(text: String, bg: Color, fg: Color = Illustrated.BONE) -> PanelContainer:
	return _UI.pill(text, bg, Illustrated.BRASS_DIM, fg, 12, 6.0, 1.0)


static func _gp_stage_pips(
	stage: int, max_stages: int, eff_stage: int, standing_state: String, damaged_stage: int
) -> String:
	return _UI.gp_stage_pips(stage, max_stages, eff_stage, standing_state, damaged_stage)


static func _gp_pool_bar(pool_lt: int, target_cost: int, a11y_name: String) -> Control:
	var trough := _UI.panel(null, null, "MonumentPoolBar", true)
	trough.custom_minimum_size = Vector2(0, 14)
	var tsb := _UI.sb(Color("#1B120C"), Illustrated.BRASS_DIM, 1, 2, 1.0)
	_UI.ctl(trough, {"sb": tsb, "fm": Control.FOCUS_ALL, "a11y": a11y_name})
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = float(maxi(1, target_cost))
	pb.value = float(clampi(pool_lt, 0, maxi(1, target_cost)))
	pb.show_percentage = false
	_UI.ctl(pb, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	var bg_sb := _UI.sb(Color("#1B120C"))
	var fg_sb := _UI.sb(Color("#C9A25A") if pool_lt < target_cost else RosewoodTheme.semantic_good_bar(), Color.TRANSPARENT, 0, 1)
	pb.add_theme_stylebox_override(&"background", bg_sb)
	pb.add_theme_stylebox_override(&"fill", fg_sb)
	pb.accessibility_name = a11y_name
	trough.add_child(pb)
	return trough


func _gp_access_label(status: String, fee: int) -> String:
	match status:
		"free_member":
			return _t("gp.access.free_member")
		"free_patron":
			return _t("gp.access.free_patron")
		"free_unheld":
			return _t("gp.access.free_unheld")
		"free_honored":
			return _t("gp.access.free_honored")
		"outsider_fee":
			return _t("gp.access.outsider_fee", {"fee": _fmt_int(fee)})
		"refused_closed":
			return _t("gp.access.refused_closed")
		"refused_hostile":
			return _t("gp.access.refused_hostile")
	return ""


## Renders Layer-1 Tụ Linh Trận yearly upkeep cut (× 1/(1 + 0.20(1+R))) & outsider yearly pass toggle (AC-AB-GP-05).
func _build_tu_linh_gp_cut(w: Dictionary, cut: Dictionary, parent: Control) -> void:
	var mult: float = float(cut.get("multiplier", 1.0))
	var mult_s: String = _loc().fmt.format_decimal(mult, 3)
	var access_kind: String = str(cut.get("access_kind", ""))
	var access_status: String = str(cut.get("access_status", ""))
	var access_fee: int = int(cut.get("access_fee", 0))
	var tog_elig: bool = bool(cut.get("toggle_eligible", false))
	var tog_on: bool = bool(cut.get("toggle_enabled", false))
	var auto_paused: bool = bool(cut.get("auto_paused", false))
	var ap_reason: String = str(cut.get("auto_paused_reason_key", ""))
	var bd_src: Dictionary = Dictionary(cut.get("breakdown", {}))
	if bd_src.is_empty() and cut.has("breakdown_steps"):
		bd_src = {"total": mult, "steps": Array(cut.get("breakdown_steps", []))}
	var cut_text: String = _t("ui.abode.monument.array_cut_note", {"mult": mult_s})
	var acc_s: String = _gp_access_label(access_status, access_fee)
	var cut_row := _UI.hbox(parent, 5)
	_add_sym_icon(cut_row, "sym_formation", 16)
	var cut_lbl := _UI.wlbl(
		cut_row,
		("%s · %s" % [cut_text, acc_s]) if acc_s != "" else cut_text,
		13,
		RosewoodTheme.semantic_good_paper(colourblind) if bool(cut.get("active", false)) else Color(Illustrated.INK, 0.85),
		&"",
		"TuLinhGpCutNote",
		true
	)
	_UI.ctl(
		cut_lbl,
		{
			"fm": Control.FOCUS_ALL,
			"tip": structured_breakdown_tip(str(w.get("name", "Tụ Linh Trận")), bd_src, cut_text, _loc())
		}
	)
	if access_kind == "outsider_pass" or tog_elig or tog_on:
		var home_pid: String = str(Dictionary(view.get("home_place", {})).get("id", ""))
		var akey: String = "tu_linh_access:" + home_pid
		if str(_armed.get("key", "")) == akey:
			_confirm_rows(parent)
		else:
			var trow := _UI.hbox(parent, 6)
			var why_t: String = _away_reason()
			var tbtn := _UI.btn(null, "", Callable(), "TuLinhYearlyPassToggle", &"", Vector2(0, 32), null, false, 13)
			if tog_on:
				tbtn.text = "✓ " + _t("ui.province.gp.access.disable_pass")
			elif access_fee > 0:
				tbtn.text = _t("ui.province.gp.access.enable_yearly_pass", {"fee": _fmt_int(access_fee)})
			else:
				tbtn.text = _t("ui.province.gp.access.enable_free_pass")
			var disabled_t: bool = why_t != "" or (not tog_on and not tog_elig)
			tbtn.disabled = disabled_t
			if why_t != "":
				TooltipLayer.set_tip(tbtn, {"title": tbtn.text, "summary": why_t})
			tbtn.pressed.connect(
				func():
					if tog_on:
						action_requested.emit("toggle_great_project_access", [home_pid, false])
					elif access_fee > 0:
						_arm(
							{
								"key": akey,
								"action": "toggle_great_project_access",
								"args": [home_pid, true],
								"text":
								_t(
									"ui.province.gp.access.confirm_pass",
									{
										"perk": _t("gp.kind.tu_linh_dai_tran.perk_name"),
										"fee": _fmt_int(access_fee),
										"holder": str(Dictionary(view.get("home_place", {})).get("name", ""))
									}
								),
								"confirm_label": _t("ui.dao_do.confirm"),
								"return_key": akey,
							}
						)
					else:
						action_requested.emit("toggle_great_project_access", [home_pid, true])
			)
			_style_disabled_button(tbtn)
			_trigger_btns[akey] = tbtn
			trow.add_child(tbtn)
			if why_t != "":
				var lb: PanelContainer = lock_badge({"title": tbtn.text, "summary": why_t}, _loc())
				trow.add_child(lb)
				tbtn.set_meta(&"lock_badge", lb)
		# Inline zero-debt auto-pause disclosure always printed beneath the toggle (UX R7 / AC-AB-GP-05)
		_UI.wlbl(
			parent,
			_t("ui.abode.monument.auto_pause_note"),
			12,
			Color(Illustrated.INK, 0.80),
			&"",
			"TuLinhAutoPauseNote",
			true
		)
		if auto_paused:
			var ap_ban: PanelContainer = _UI.warn_banner(
				parent,
				_t("ui.province.gp.access.auto_pause_banner", {"reason": _gp_resolve(ap_reason, ap_reason)}),
				13,
				"TuLinhAutoPauseBanner"
			)
			ap_ban.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE


func _build_monument(v: Dictionary, gp: Dictionary) -> void:
	_sec("monument", _t("ui.abode.monument.section_title"))
	# Query error recovery: inline [Retry] banner while rest of AbodeScreen stays interactive (AC-AB-GP-05)
	if not bool(gp.get("ok", true)):
		var ecol := _UI.panel_vbox(
			_into, Illustrated.recess(Color("#F5E2BC"), Illustrated.CINNABAR, 1, 8.0, 3), 6, "MonumentErrorBanner"
		)
		var elbl := Label.new()
		var err_detail: String = str(gp.get("error", ""))
		elbl.text = _t("ui.abode.monument.load_error") + ((" (%s)" % err_detail) if err_detail != "" else "")
		elbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		elbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		elbl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
		ecol.add_child(elbl)
		var rbtn := _UI.btn(ecol, _t("ui.common.retry"), Callable(), "MonumentRetryBtn", &"", Vector2(88, 32))
		rbtn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		rbtn.pressed.connect(
			func():
				monument_retry_requested.emit()
				if monument_retry_callback.is_valid():
					var fresh: Variant = monument_retry_callback.call()
					if fresh is Dictionary:
						view["great_project"] = fresh
						_rebuild()
		)
		return

	# Dedicated slot disclosure (always shown across States 1-3)
	var slot_note_fs: int = 12 if is_compact_height() else 13
	var slot_note_txt: String = _t("ui.abode.monument.slot_note")
	_UI.rtxt(
		_into,
		_decorate_abode_line(slot_note_txt, slot_note_fs, "status_star"),
		slot_note_fs,
		Color(Illustrated.INK, 0.85),
		true,
		"MonumentSlotNote",
		false,
		slot_note_txt
	)
	var here: bool = bool(gp.get("here", v.get("here", false)))
	var away_locked: bool = bool(gp.get("away_locked", not here))
	var look_locked: bool = locked or bool(gp.get("look_only_locked", false))
	var prov_busy: bool = bool(gp.get("province_project_busy", false))
	var unlocked: bool = bool(gp.get("unlocked", false))
	var grade_drop: bool = bool(gp.get("grade_drop_parity_active", false))

	# Persistent amber Grade-Drop Parity banner (AC-AB-GP-04(b))
	if grade_drop:
		var gd_card: PanelContainer = _UI.warn_banner(
			_into, _t("ui.abode.monument.grade_drop_banner"), 13, "MonumentGradeDropBanner"
		)
		gd_card.mouse_filter = Control.MOUSE_FILTER_STOP
		gd_card.focus_mode = Control.FOCUS_ALL
		TooltipLayer.set_tip(
			gd_card,
			{"title": _t("ui.abode.monument.section_title"), "summary": _t("ui.abode.monument.grade_drop_banner")}
		)
	var rec_v: Variant = gp.get("record", null)
	var has_rec: bool = (
		(rec_v is Dictionary)
		and not (rec_v as Dictionary).is_empty()
		and (
			str((rec_v as Dictionary).get("kind", "")) != ""
			or str((rec_v as Dictionary).get("work_phase", "idle")) != "idle"
		)
	)
	if has_rec:
		_build_monument_active(gp, rec_v as Dictionary, away_locked, look_locked, prov_busy)
	elif not unlocked:
		_build_monument_locked(v, gp)
	else:
		_build_monument_unlocked(gp, away_locked, look_locked, prov_busy)


func _build_monument_locked(v: Dictionary, gp: Dictionary) -> void:
	var home_kind: String = str(gp.get("home_kind", v.get("kind", "")))
	var is_sect_seat: bool = bool(gp.get("is_founded_sect_seat", false))
	# State 1A: Rented / Bought Residence or Starting Room
	if home_kind != "abode" and not is_sect_seat:
		var lock_res_txt: String = _t("ui.abode.monument.locked_residence")
		_UI.rtxt(
			_into,
			_decorate_abode_line(lock_res_txt, 14, "status_lock"),
			14,
			Illustrated.INK,
			true,
			"MonumentLockedResidence",
			false,
			lock_res_txt
		)
		return

	# State 1B: Pre-qualifying Cave Abode -> 2-row live checklist + [Raise Grade] jump
	var req: Dictionary = Dictionary(gp.get("req", {}))
	var g: int = int(req.get("grade", gp.get("abode_grade", v.get("grade", 1))))
	var g_min: int = int(req.get("grade_min", 4))
	var g_ok: bool = bool(req.get("grade_ok", g >= g_min))
	var dens: float = float(req.get("density", gp.get("active_density", 0.0)))
	var d_min: float = float(req.get("density_min", 1.5))
	var d_ok: bool = bool(req.get("density_ok", dens + 1e-9 >= d_min))
	var raise_ok: bool = bool(req.get("raise_grade_enabled", false))
	var raise_why_k: String = str(req.get("raise_grade_reason_key", ""))
	var ccol := _UI.panel_vbox(
		_into, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 7.0, 3), 5, "MonumentChecklist"
	)
	var row1 := _UI.hflow(ccol, 8, 4)
	var r1_wrap := _UI.hbox(row1, 5)
	_add_sym_icon(r1_wrap, "sym_check_ok" if g_ok else "status_lock", 16)
	var r1_lbl := _UI.lbl(
		r1_wrap,
		("✓ " if g_ok else "✗ ") + _t("ui.abode.monument.req_grade", {"grade": g, "min_grade": g_min}),
		0,
		RosewoodTheme.polarity_color(g_ok, "paper", colourblind),
		false,
		&"",
		"MonumentReqGrade"
	)
	r1_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rjump := _UI.btn(
		null,
		_t("ui.abode.monument.raise_grade_jump"),
		Callable(),
		"MonumentRaiseGradeJump",
		&"",
		Vector2(96, 32),
		null,
		(not raise_ok) and (raise_why_k != "")
	)
	if rjump.disabled and raise_why_k != "":
		TooltipLayer.set_tip(rjump, {"title": rjump.text, "summary": _gp_resolve(raise_why_k, raise_why_k)})
	rjump.pressed.connect(
		func():
			jump_to("home")
			var rg: Control = find_child("RaiseGrade", true, false) as Control
			if rg != null and is_instance_valid(rg):
				focus_later(rg)
	)
	_style_disabled_button(rjump)
	row1.add_child(rjump)
	var r2_wrap := _UI.hbox(ccol, 5)
	_add_sym_icon(r2_wrap, "cult" if d_ok else "status_lock", 16)
	var r2_lbl := _UI.wlbl(
		r2_wrap,
		(
			("✓ " if d_ok else "✗ ")
			+ _t(
				"ui.abode.monument.req_density",
				{"density": _loc().fmt.format_decimal(dens, 2), "min_density": _loc().fmt.format_decimal(d_min, 2)}
			)
		),
		0,
		RosewoodTheme.polarity_color(d_ok, "paper", colourblind),
		&"",
		"MonumentReqDensity",
		true
	)
	_UI.ctl(
		r2_lbl,
		{
			"fm": Control.FOCUS_ALL,
			"tip": {"title": _t("ui.abode.density_at_home"), "summary": _t("gp.refusal.grade_or_density_low")}
		}
	)
	_UI.wlbl(
		ccol,
		_t("ui.abode.monument.req_sect", {"status": _t("ui.common.yes") if is_sect_seat else _t("ui.common.no")}),
		0,
		Color(Illustrated.INK, 0.84),
		&"",
		"MonumentReqSect"
	)
	_UI.wlbl(ccol, _t("gp.refusal.grade_or_density_low"), 12, Color(Illustrated.INK, 0.78), &"", "MonumentLockRefusal")


func _build_monument_unlocked(gp: Dictionary, away_locked: bool, look_locked: bool, prov_busy: bool) -> void:
	var candidates: Array = Array(gp.get("candidate_kinds", []))
	if candidates.is_empty():
		_UI.wlbl(_into, _t("ui.abode.monument.empty_terrain"), 0, Illustrated.INK, &"", "MonumentEmptyTerrain", true)
		return
	var toggle_btn := _UI.btn(
		_into,
		_t("ui.abode.monument.btn_commission") + (" ▲" if _monument_picker_open else " ▾"),
		Callable(),
		"MonumentPickerToggle",
		&"",
		Vector2(0, 32)
	)
	toggle_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	toggle_btn.pressed.connect(
		func():
			_monument_picker_open = not _monument_picker_open
			if not _monument_picker_open:
				_armed = {}
			_rebuild()
	)
	_trigger_btns["monument_picker_toggle"] = toggle_btn
	if not _monument_picker_open:
		return
	var picker := _UI.vbox(_into, 6, "MonumentCandidatePicker")
	var lock_reason_k: String = ""
	if look_locked:
		lock_reason_k = "gp.refusal.look_only_lock"
	elif away_locked:
		lock_reason_k = "gp.refusal.away"
	elif prov_busy:
		lock_reason_k = "gp.refusal.province_project_busy"
	var earth_pct: int = int(roundf(float(gp.get("tho_cut", 0.0)) * 100.0))
	for raw_c in candidates:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		var ck: String = str(cd.get("kind", ""))
		var cname: String = _gp_display_title(cd)
		var maint: String = str(cd.get("maintenance", "permanent"))
		var s1_cost: int = int(cd.get("stage1_cost", 0))
		var s1_seas: int = int(cd.get("stage1_seasons", 1))
		var s1_up: int = int(cd.get("stage1_upkeep", 0))
		var perk_nm: String = _gp_resolve(str(cd.get("perk_name", "")), "")
		var perk_desc: String = _gp_resolve(str(cd.get("perk_desc", "")), "")
		var ccol := _UI.panel_vbox(
			picker,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 7.0, 3),
			4,
			"MonumentCand_" + ck
		)
		var head_flow := _UI.hflow(ccol, 6, 3)
		_UI.lbl(
			head_flow,
			(
				"%s · %s"
				% [cname, _t("ui.province.gp.stage_label", {"stage": 0, "max_stages": int(cd.get("max_stages", 2))})]
			),
			14,
			Illustrated.INK,
			false,
			&"HeadingLabel"
		)
		if maint == "upkept":
			head_flow.add_child(_gp_pill(_t("gp.maintenance.upkept"), Color("#5E4316")))
		else:
			head_flow.add_child(_gp_pill(_t("gp.maintenance.permanent"), RosewoodTheme.semantic_good_paper(colourblind)))
		var up_txt: String = (
			_t("ui.abode.monument.upkeep_earth_line", {"upkeep": _fmt_int(s1_up), "earth_pct": earth_pct})
			if maint == "upkept"
			else _t("ui.province.gp.upkeep_permanent")
		)
		var cost_txt: String = "%s LT (%d) · %s" % [_fmt_int(s1_cost), s1_seas, up_txt]
		var cost_rt: RichTextLabel = _UI.rtxt(
			ccol, _replace_lt_with_icon(cost_txt, 14), 13, Illustrated.INK, true, "", false, cost_txt
		)
		cost_rt.mouse_filter = Control.MOUSE_FILTER_STOP
		cost_rt.focus_mode = Control.FOCUS_ALL
		TooltipLayer.set_tip(cost_rt, structured_breakdown_tip(cname, cd.get("cost_breakdown", {}), up_txt, _loc()))
		if perk_nm != "":
			var pk_plain: String = "%s — %s" % [perk_nm, perk_desc]
			var pk_bb: String = "%s %s" % [UiSymbols.bb("status_star", UiSymbols.icon_px(12)), UiSymbols.escape_bbcode(pk_plain)]
			var pk_rt: RichTextLabel = _UI.rtxt(ccol, pk_bb, 12, Color(Illustrated.INK, 0.84), true, "", false, pk_plain)
			pk_rt.mouse_filter = Control.MOUSE_FILTER_STOP
			pk_rt.focus_mode = Control.FOCUS_ALL
			TooltipLayer.set_tip(pk_rt, structured_breakdown_tip(perk_nm, cd.get("perk_breakdown", {}), perk_desc, _loc()))
		var ckey: String = "mon_commission:" + ck
		if str(_armed.get("key", "")) == ckey:
			_confirm_rows(ccol)
		else:
			var brow := _UI.hbox(ccol, 6)
			var cbtn := _UI.btn(
				null,
				_t("ui.abode.monument.btn_commission"),
				Callable(),
				"MonumentCommission_" + ck,
				&"",
				Vector2(0, 32),
				null,
				lock_reason_k != ""
			)
			if lock_reason_k != "":
				var rtxt: String = _gp_resolve(lock_reason_k, lock_reason_k)
				cbtn.accessibility_name = "%s: %s" % [cbtn.text, rtxt]
				TooltipLayer.set_tip(cbtn, {"title": cbtn.text, "summary": rtxt})
			else:
				cbtn.theme_type_variation = &"CommitButton"
				TooltipLayer.set_tip(cbtn, structured_breakdown_tip(cname, cd.get("cost_breakdown", {}), "", _loc()))
			(
				cbtn
				. pressed
				. connect(
					(
						_arm
						. bind(
							{
								"key": ckey,
								"action": "commission_own_great_project",
								"args": [ck],
								"text":
								_t(
									"ui.province.gp.work_start.confirm_prompt",
									{"project": cname, "cost": _fmt_int(s1_cost), "seasons": s1_seas}
								),
								"confirm_label": _t("ui.dao_do.confirm"),
								"return_key": ckey,
								"keep_chooser": true,
							}
						)
					)
				)
			)
			_style_disabled_button(cbtn)
			_trigger_btns[ckey] = cbtn
			brow.add_child(cbtn)
			if lock_reason_k != "":
				_set_btn_icon(cbtn, "badge_lock_brass", 15, 5)
				if not away_locked:
					_UI.wlbl(ccol, _gp_resolve(lock_reason_k, lock_reason_k), 12, Illustrated.CINNABAR)


## Resolves the stage-reactive panoramic monument banner path (fallback <kind>.png) strictly via ResourceLoader.
static func monument_banner_path(kind: String, stage: int, standing_state: String = "intact") -> String:
	return ProvinceWindow.great_project_banner_path(kind, stage, standing_state)


func _build_monument_stage_medallions(rec: Dictionary, parent: Control) -> HBoxContainer:
	return _UI.gp_stage_medallions(
		rec,
		parent,
		is_compact_height(),
		_loc(),
		"MonumentStageMedallions",
		"MonumentStageMedallion_",
		"MonumentRefinementSeal"
	)


func _build_monument_active(
	gp: Dictionary, rec: Dictionary, away_locked: bool, look_locked: bool, prov_busy: bool
) -> void:
	var kind_s: String = str(rec.get("kind", ""))
	var maint: String = str(rec.get("maintenance", "permanent"))
	var stage: int = int(rec.get("stage", 0))
	var max_stages: int = int(rec.get("max_stages", 0))
	var refinement: int = int(rec.get("refinement", 0))
	var eff_stage: int = int(rec.get("effective_stage", 0))
	var ss: String = str(rec.get("standing_state", "unbuilt"))
	var unpaid_s: int = int(rec.get("unpaid_seasons", 0))
	var ruin_s: int = int(rec.get("ruin_seasons", 4))
	var damaged_s: int = int(rec.get("damaged_stage", 0))
	var wp: String = str(rec.get("work_phase", "idle"))
	var wm: String = str(rec.get("work_mode", ""))
	var seas_left: int = int(rec.get("seasons_left", 0))
	var title_s: String = _gp_display_title(rec)
	var is_sect_seat: bool = bool(gp.get("is_founded_sect_seat", false))
	var holder_lbl_txt: String = (
		_t("ui.abode.monument.holder_sect_seat", {"sect": str(rec.get("holder_name", ""))})
		if is_sect_seat
		else _t("ui.abode.monument.holder_own_ground")
	)
	var earth_pct: int = int(roundf(float(gp.get("tho_cut", 0.0)) * 100.0))
	var compact_h: bool = is_compact_height()
	var col := _UI.panel_vbox(
		_into, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 7.0, 3), 5, "MonumentActiveCard"
	)

	# Carved 3-band Monument Banner: Title & pills ABOVE art -> 100% unobstructed pure artwork -> Stage medallions BELOW art.
	var banner := _UI.panel(col, null, "MonumentBanner", true)
	var b_edge: Color = (
		RosewoodTheme.semantic_bad_paper(colourblind) if ss == "damaged" else (Illustrated.BRASS_DIM if ss == "unpaid" else Illustrated.BRASS)
	)
	banner.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#1A110B"), b_edge, 2, 0.0, 3))
	var banner_col := _UI.vbox(banner, 0, "", true)

	# Band 1 (Top Header Bar, ABOVE art): Monument Title + Maintenance Pill + Holder label.
	var top_bar := _UI.panel(banner_col, null, "MonumentBannerHeader", true)
	var tsb := _UI.sb(Color("#261710"), Color(b_edge, 0.85), 0, 0, 8.0, 4.0 if compact_h else 5.0)
	tsb.border_width_bottom = 1
	top_bar.add_theme_stylebox_override(&"panel", tsb)
	var hflow := _UI.hflow(top_bar, 6, 3)
	hflow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_UI.lbl(hflow, title_s, 14 if compact_h else 15, Color("#F6EAD0"), false, &"HeadingLabel", "MonumentTitle")
	if maint == "upkept":
		hflow.add_child(_gp_pill(_t("gp.maintenance.upkept"), Color("#5E4316")))
	else:
		hflow.add_child(_gp_pill(_t("gp.maintenance.permanent"), RosewoodTheme.semantic_good_paper(colourblind)))
	var hlbl := _UI.lbl(hflow, holder_lbl_txt, 12, Color(Illustrated.BONE, 0.85))
	hlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Band 2 (Middle Pure Artwork — 100% unobstructed panoramic painting, ZERO overlaid text/boxes/medallions!)
	var art_box := Control.new()
	art_box.name = "MonumentBannerArtBox"
	_UI.ctl(art_box, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(0, 136 if compact_h else 144)})
	art_box.clip_contents = true
	banner_col.add_child(art_box)
	var art_rect := TextureRect.new()
	art_rect.name = "MonumentBannerArt"
	art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_rect.texture = ProvinceWindow.great_project_banner_texture(kind_s, stage, ss)
	if ss == "unpaid":
		art_rect.modulate = Color(0.76, 0.68, 0.54, 1.0)
	elif ss == "damaged":
		art_rect.modulate = Color(0.76, 0.58, 0.56, 1.0)
	art_box.add_child(art_rect)
	if ss == "damaged":
		var dmg_tint := ColorRect.new()
		dmg_tint.name = "MonumentDamagedVignette"
		dmg_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dmg_tint.color = Color(0.38, 0.09, 0.08, 0.16)
		dmg_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_box.add_child(dmg_tint)
	_add_corner_flourishes(art_box)

	# Band 3 (Bottom Control Bar, DIRECTLY BELOW art): Circular stage medallions (1..N_k + +{R} golden seal).
	if max_stages > 0:
		var bot_bar := _UI.panel(banner_col, null, "MonumentBannerControls", true)
		var bsb := _UI.sb(Color("#24160F"), Color(b_edge, 0.85), 0, 0, 8.0, 4.0 if compact_h else 5.0)
		bsb.border_width_top = 1
		bot_bar.add_theme_stylebox_override(&"panel", bsb)
		_build_monument_stage_medallions(rec, bot_bar)

	# Stage Pips + +{R} + Orthogonal Pills
	var srow := _UI.hflow(col, 6, 3, "MonumentStateRow")
	srow.focus_mode = Control.FOCUS_ALL
	match ss:
		"unbuilt":
			srow.add_child(_gp_pill("○ " + _t("gp.state.unbuilt"), Color("#2A1A12")))
		"intact":
			srow.add_child(_gp_pill("✓ " + _t("gp.state.intact"), RosewoodTheme.semantic_good_paper(colourblind)))
		"unpaid":
			var ubg: Color = RosewoodTheme.semantic_bad_paper(colourblind) if unpaid_s >= maxi(1, ruin_s - 1) else Color("#5E4316")
			_UI.icon_pill(
				srow, "status_warn", "%s (%d/%d)" % [_t("gp.state.unpaid"), unpaid_s, ruin_s], ubg, Illustrated.BRASS_DIM, Illustrated.BONE, 12, 14
			)
		"damaged":
			srow.add_child(_gp_pill("✗ %s (%d)" % [_t("gp.state.damaged"), damaged_s], RosewoodTheme.semantic_bad_paper(colourblind)))
	if wp == "funding":
		var wtxt: String = "%s: %s" % [_t("gp.work.funding"), _t("gp.work." + (wm if wm != "" else "stage"))]
		srow.add_child(_gp_pill(wtxt, Color("#1F4580")))
	elif wp == "building":
		var paused_u: bool = bool(rec.get("work_paused_unpaid", false)) or ss == "unpaid"
		if paused_u:
			_UI.icon_pill(
				srow,
				"status_warn",
				"%s (%s, %d)" % [_t("gp.work.building"), _t("gp.state.unpaid"), seas_left],
				Color("#5E4316"),
				Illustrated.BRASS_DIM,
				Illustrated.BONE,
				12,
				14
			)
		else:
			srow.add_child(_gp_pill("%s (%d)" % [_t("gp.work.building"), seas_left], RosewoodTheme.semantic_good_paper(colourblind)))
	else:
		srow.add_child(_gp_pill("— " + _t("gp.work.idle"), Color("#2A1A12")))
	if max_stages > 0:
		_UI.lbl(
			srow,
			(
				"%s  %s"
				% [
					_t("ui.province.gp.stage_label", {"stage": stage, "max_stages": max_stages}),
					_gp_stage_pips(stage, max_stages, eff_stage, ss, damaged_s)
				]
			),
			13,
			Illustrated.GILT,
			false,
			&"",
			"MonumentStagePips"
		)
		if refinement >= 1:
			srow.add_child(_gp_pill("+%d" % refinement, Color("#2A1A12")))

	# Unpaid Upkept warning banner
	if ss == "unpaid":
		var ucard: PanelContainer = _UI.warn_banner(
			col,
			_t("ui.abode.monument.unpaid_banner", {"unpaid": unpaid_s, "ruin": ruin_s}),
			12,
			"MonumentUnpaidBanner"
		)
		ucard.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE

	# Levers & Signature Perk (Breakdown.to_dict().steps)
	var lever_fallback_sym: String = "sym_forge" if kind_s == "dan_lo" else "sym_qi"
	for raw_lv in Array(rec.get("lever_breakdowns", [])):
		if not (raw_lv is Dictionary):
			continue
		var lvd: Dictionary = raw_lv as Dictionary
		var lnm: String = _gp_resolve(str(lvd.get("label_key", "")), str(lvd.get("label", "")))
		var lval: String = str(lvd.get("value_text", ""))
		var lv_txt: String = ("%s: %s" % [lnm, lval]) if lval != "" else lnm
		var lv_rt: RichTextLabel = _UI.rtxt(
			col, _decorate_abode_line(lv_txt, 13, lever_fallback_sym), 13, Illustrated.INK, true, "", false, lv_txt
		)
		lv_rt.mouse_filter = Control.MOUSE_FILTER_STOP
		lv_rt.focus_mode = Control.FOCUS_ALL
		TooltipLayer.set_tip(lv_rt, structured_breakdown_tip(lnm, lvd.get("breakdown", lvd), "", _loc()))
	if kind_s != "":
		var pnm: String = _gp_resolve(str(rec.get("perk_name", "gp.kind.%s.perk_name" % kind_s)), kind_s)
		var pdesc: String = _gp_resolve(str(rec.get("perk_desc", "gp.kind.%s.perk_desc" % kind_s)), "")
		var pk_unlocked: bool = bool(rec.get("perk_unlocked", false))
		var pk_plain: String = ""
		var pk_bb: String = ""
		var pk_col: Color = Color(Illustrated.INK, 0.82)
		var pk_px: int = UiSymbols.icon_px(13)
		if pk_unlocked:
			pk_plain = "%s — %s" % [pnm, pdesc]
			pk_bb = "%s %s" % [UiSymbols.bb("status_star", pk_px), UiSymbols.escape_bbcode(pk_plain)]
			pk_col = RosewoodTheme.semantic_good_paper(colourblind)
		else:
			pk_plain = _t("ui.province.gp.perk_locked", {"max_stages": max_stages, "perk_name": pnm})
			pk_bb = "%s %s" % [UiSymbols.bb("status_lock", pk_px), UiSymbols.escape_bbcode(pk_plain)]
		var pl: RichTextLabel = _UI.rtxt(col, pk_bb, 13, pk_col, true, "MonumentPerkLine", false, pk_plain)
		pl.mouse_filter = Control.MOUSE_FILTER_STOP
		pl.focus_mode = Control.FOCUS_ALL
		TooltipLayer.set_tip(pl, structured_breakdown_tip(pnm, rec.get("perk_breakdown", {}), pdesc, _loc()))

		# Earth-discounted F2 seasonal upkeep line (keep MonumentUpkeepLine as Label for test parity)
		var up_row := _UI.hbox(col, 5)
		_add_sym_icon(up_row, "lt" if maint == "upkept" else "sym_check_ok", 15)
		var upl := _UI.wlbl(up_row, "", 13, Illustrated.INK, &"", "MonumentUpkeepLine", true)
		upl.focus_mode = Control.FOCUS_ALL
		if maint == "upkept":
			var up_tot: int = int(rec.get("upkeep_season", 0))
			upl.text = _t("ui.abode.monument.upkeep_earth_line", {"upkeep": _fmt_int(up_tot), "earth_pct": earth_pct})
			TooltipLayer.set_tip(
				upl,
				structured_breakdown_tip(_t("gp.maintenance.upkept"), rec.get("upkeep_breakdown", {}), upl.text, _loc())
			)
		else:
			upl.text = _t("ui.province.gp.upkeep_permanent")
			TooltipLayer.set_tip(
				upl, {"title": _t("gp.maintenance.permanent"), "summary": _t("ui.province.gp.upkeep_permanent")}
			)

	# Work Phase Body: Funding Pool Stepper / Building Countdown / Idle Next Work Order
	if wp == "funding":
		_build_monument_pledge_stepper(rec, col, away_locked, look_locked)
	elif wp == "building":
		var b_txt: String = "%s (%d) · %s" % [_t("gp.work.building"), seas_left, _t("ui.province.gp.lag_note")]
		_UI.rtxt(
			col,
			_decorate_abode_line(b_txt, 13, "sym_time", true),
			13,
			Color("#6E4600") if ss == "unpaid" else RosewoodTheme.semantic_good_paper(colourblind),
			true,
			"MonumentBuildCountdown",
			false,
			b_txt
		)
	else:
		_build_monument_next_work(rec, col, away_locked, look_locked, prov_busy)


func _build_monument_pledge_stepper(rec: Dictionary, parent: Control, away_locked: bool, look_locked: bool) -> void:
	var pid: String = str(rec.get("place_id", ""))
	var t_cost: int = int(rec.get("target_cost", 0))
	var p_lt: int = int(rec.get("pool_lt", 0))
	var rem_lt: int = int(rec.get("rem_lt", maxi(0, t_cost - p_lt)))
	var pct: int = int(floor(float(p_lt) * 100.0 / float(maxi(1, t_cost))))
	var pool_txt: String = _t(
		"ui.abode.monument.pool_label", {"pool": _fmt_int(p_lt), "target": _fmt_int(t_cost), "pct": pct}
	)
	parent.add_child(_gp_pool_bar(p_lt, t_cost, pool_txt))
	_UI.rtxt(parent, _decorate_abode_line(pool_txt, 13, "lt"), 13, Illustrated.INK, true, "MonumentPoolLabel", false, pool_txt)
	if rem_lt <= 0:
		return
	var base_min: int = maxi(1, int(rec.get("min_pledge", 100)))
	var min_allowed: int = mini(rem_lt, base_min)
	var player_lt: int = int(rec.get("player_linh_thach", 0))
	var max_allowed: int = mini(rem_lt, player_lt)
	var lock_reason_k: String = ""
	if look_locked:
		lock_reason_k = "gp.refusal.look_only_lock"
	elif away_locked:
		lock_reason_k = "gp.refusal.away"
	var can_pledge: bool = lock_reason_k == "" and bool(rec.get("can_pledge", true)) and max_allowed >= min_allowed
	var tog_btn := _UI.btn(
		parent,
		_t("ui.province.gp.pledge.btn") + (" ▲" if _monument_pledge_open else " ▾"),
		Callable(),
		"MonumentPledgeToggle",
		&"",
		Vector2(96, 32)
	)
	tog_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tog_btn.pressed.connect(
		func():
			_monument_pledge_open = not _monument_pledge_open
			if not _monument_pledge_open:
				_armed = {}
			_rebuild()
	)
	_trigger_btns["monument_pledge_toggle"] = tog_btn
	if not _monument_pledge_open:
		return
	var scol := _UI.panel_vbox(
		parent, Illustrated.recess(Color("#EDE1BE"), Illustrated.BRASS, 1, 7.0, 3), 5, "MonumentPledgeStepper"
	)
	var eff_max: int = maxi(min_allowed, max_allowed)
	var cur_amt: int = clampi(
		_monument_pledge_amount if _monument_pledge_amount > 0 else min_allowed, min_allowed, eff_max
	)
	_monument_pledge_amount = cur_amt
	var srow := _UI.hbox(scol, 4)
	var minus_b := _UI.btn(srow, "−", Callable(), "MonumentPledgeMinus", &"", Vector2(32, 32), null, not can_pledge)
	var spin := SpinBox.new()
	spin.name = "MonumentPledgeSpin"
	spin.min_value = float(min_allowed)
	spin.max_value = float(eff_max)
	spin.step = 1.0
	spin.rounded = true
	spin.value = float(cur_amt)
	spin.editable = can_pledge
	_UI.ctl(spin, {"min": Vector2(100, 32), "sfh": Control.SIZE_EXPAND_FILL})
	var sle: LineEdit = spin.get_line_edit()
	if sle != null:
		sle.context_menu_enabled = false
		sle.add_theme_color_override(&"font_color", Illustrated.INK)
		sle.add_theme_color_override(&"font_uneditable_color", DISABLED_BTN_TEXT)
	srow.add_child(spin)
	var plus_b := _UI.btn(srow, "+", Callable(), "MonumentPledgePlus", &"", Vector2(32, 32), null, not can_pledge)

	# Wrapping preset chips: [Min] [+1,000] [+10,000] [Fill Pool]
	var presets := _UI.hflow(scol, 4, 4, "MonumentPledgePresets")
	_UI.btn(
		presets,
		_t("ui.province.gp.pledge.preset_min"),
		func(): spin.value = float(min_allowed),
		"MonumentPresetMin",
		&"",
		Vector2(44, 32),
		null,
		not can_pledge
	)
	_UI.btn(
		presets,
		"+" + _fmt_int(1000),
		func(): spin.value = float(clampi(int(round(spin.value)) + 1000, min_allowed, max_allowed)),
		"MonumentPreset1k",
		&"",
		Vector2(60, 32),
		null,
		not can_pledge
	)
	_UI.btn(
		presets,
		"+" + _fmt_int(10000),
		func(): spin.value = float(clampi(int(round(spin.value)) + 10000, min_allowed, max_allowed)),
		"MonumentPreset10k",
		&"",
		Vector2(68, 32),
		null,
		not can_pledge
	)
	_UI.btn(
		presets,
		_t("ui.province.gp.pledge.preset_finish"),
		func(): spin.value = float(rem_lt),
		"MonumentPresetFill",
		&"",
		Vector2(72, 32),
		null,
		(not can_pledge) or (player_lt < rem_lt)
	)
	var preview_lbl := _UI.wlbl(scol, "", 13, Illustrated.INK, &"", "MonumentPledgePreview")
	preview_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	var pkey: String = "mon_pledge:" + pid
	var arm_btn: Button = null
	if str(_armed.get("key", "")) == pkey:
		_confirm_rows(scol)
	else:
		var prow := _UI.hbox(scol, 6)
		arm_btn = _UI.btn(null, "", Callable(), "MonumentPledgeArm", &"", Vector2(0, 32), null, not can_pledge)
		if can_pledge:
			arm_btn.theme_type_variation = &"CommitButton"
		var eff_ref: String = (
			lock_reason_k if lock_reason_k != "" else ("gp.refusal.insufficient_stones" if not can_pledge else "")
		)
		if eff_ref != "":
			var rtxt: String = _gp_resolve(eff_ref, eff_ref)
			_UI.ctl(
				arm_btn,
				{
					"a11y": "%s: %s" % [_t("ui.province.gp.pledge.btn"), rtxt],
					"tip": {"title": _t("ui.province.gp.pledge.btn"), "summary": rtxt}
				}
			)
		var title_s: String = _gp_display_title(rec)
		arm_btn.pressed.connect(
			func():
				var amt_now: int = clampi(int(round(spin.value)), min_allowed, max_allowed)
				_monument_pledge_amount = amt_now
				_arm(
					{
						"key": pkey,
						"action": "pledge_great_project",
						"args": [pid, amt_now],
						"text":
						_t("ui.province.gp.pledge.confirm_prompt", {"amount": _fmt_int(amt_now), "project": title_s}),
						"confirm_label": _t("ui.province.gp.pledge.confirm_btn"),
						"return_key": pkey,
						"keep_chooser": true,
					}
				)
		)
		_style_disabled_button(arm_btn)
		_trigger_btns[pkey] = arm_btn
		prow.add_child(arm_btn)
		if lock_reason_k != "":
			_set_btn_icon(arm_btn, "badge_lock_brass", 15, 5)
		if eff_ref != "" and not away_locked:
			_UI.wlbl(scol, _gp_resolve(eff_ref, eff_ref), 12, Illustrated.CINNABAR, &"", "MonumentPledgeRefusal")
	var update_preview := func(raw_val: float) -> void:
		var amt: int = clampi(int(round(raw_val)), min_allowed, eff_max)
		_monument_pledge_amount = amt
		preview_lbl.text = _t(
			"ui.abode.monument.pledge_burn_note",
			{"amount": _fmt_int(amt), "remaining": _fmt_int(maxi(0, rem_lt - amt))}
		)
		if arm_btn != null and is_instance_valid(arm_btn):
			arm_btn.text = _t("ui.abode.monument.btn_pledge", {"amount": _fmt_int(amt)})
	update_preview.call(float(cur_amt))
	spin.value_changed.connect(update_preview)
	minus_b.pressed.connect(
		func():
			var delta: int = 1000 if Input.is_key_pressed(KEY_SHIFT) else 100
			spin.value = float(clampi(int(round(spin.value)) - delta, min_allowed, max_allowed))
	)
	plus_b.pressed.connect(
		func():
			var delta: int = 1000 if Input.is_key_pressed(KEY_SHIFT) else 100
			spin.value = float(clampi(int(round(spin.value)) + delta, min_allowed, max_allowed))
	)


func _build_monument_next_work(
	rec: Dictionary, parent: Control, away_locked: bool, look_locked: bool, prov_busy: bool
) -> void:
	var nw_v: Variant = rec.get("next_work", null)
	if not (nw_v is Dictionary) or (nw_v as Dictionary).is_empty():
		var modes: Array = Array(rec.get("start_work_modes", []))
		if not modes.is_empty() and modes[0] is Dictionary:
			nw_v = modes[0]
		else:
			return
	var nw: Dictionary = nw_v as Dictionary
	var pid: String = str(rec.get("place_id", ""))
	var rec_kind: String = str(rec.get("kind", ""))
	var wmode: String = str(nw.get("work_mode", "stage"))
	var tcost: int = int(nw.get("target_cost", 0))
	var tseas: int = int(nw.get("seasons", 1))
	var tstep: int = int(nw.get("target_step", 1))
	var btn_txt: String = ""
	if wmode == "repair":
		btn_txt = _t("ui.abode.monument.btn_repair")
	elif wmode == "refinement":
		btn_txt = _t("ui.abode.monument.btn_refine", {"refinement": tstep})
	else:
		btn_txt = _t("ui.abode.monument.btn_next_stage")
	var lock_reason_k: String = ""
	if look_locked:
		lock_reason_k = "gp.refusal.look_only_lock"
	elif away_locked:
		lock_reason_k = "gp.refusal.away"
	elif prov_busy:
		lock_reason_k = "gp.refusal.province_project_busy"
	elif not bool(nw.get("ok", true)):
		lock_reason_k = str(nw.get("reason_key", ""))
	var wkey: String = "mon_work:%s:%s" % [pid, wmode]
	if str(_armed.get("key", "")) == wkey:
		_confirm_rows(parent)
		return
	var wrow := _UI.hbox(parent, 6)
	var wbtn := _UI.btn(
		null, btn_txt, Callable(), "MonumentNextWorkBtn", &"", Vector2(0, 32), null, lock_reason_k != ""
	)
	_set_btn_icon(wbtn, "bubble_work", 15, 5)
	if lock_reason_k == "":
		wbtn.theme_type_variation = &"CommitButton"
	var loc_mon: Loc = _loc()
	var tcost_txt: String = (
		loc_mon.fmt.decompose_lt(float(tcost), "plain")
		if loc_mon != null
		else HudReadouts.format_stones(float(tcost), "plain", false, false, "", true)
	)
	var tip_sum: String = (
		_gp_resolve(lock_reason_k, lock_reason_k) if lock_reason_k != "" else "%s (%d)" % [tcost_txt, tseas]
	)
	TooltipLayer.set_tip(wbtn, structured_breakdown_tip(btn_txt, nw.get("cost_breakdown", {}), tip_sum, _loc()))
	# Canonical 3-arg start_great_project_work(place_id, work_mode, record.kind) (UX B1)
	(
		wbtn
		. pressed
		. connect(
			(
				_arm
				. bind(
					{
						"key": wkey,
						"action": "start_great_project_work",
						"args": [pid, wmode, rec_kind],
						"text":
						_t(
							"ui.province.gp.work_start.confirm_prompt",
							{"project": _gp_display_title(rec), "cost": _fmt_int(tcost), "seasons": tseas}
						),
						"confirm_label": _t("ui.dao_do.confirm"),
						"return_key": wkey,
					}
				)
			)
		)
	)
	_style_disabled_button(wbtn)
	_trigger_btns[wkey] = wbtn
	wrow.add_child(wbtn)
	if lock_reason_k != "":
		_set_btn_icon(wbtn, "badge_lock_brass", 15, 5)
		var lb: PanelContainer = lock_badge(
			{"title": btn_txt, "summary": _gp_resolve(lock_reason_k, lock_reason_k)}, _loc()
		)
		wrow.add_child(lb)
		wbtn.set_meta(&"lock_badge", lb)
		if not away_locked:
			_UI.wlbl(
				parent, _gp_resolve(lock_reason_k, lock_reason_k), 12, Illustrated.CINNABAR, &"", "MonumentWorkRefusal"
			)
