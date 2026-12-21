class_name PerkPickerOverlay
extends PanelContainer
## Interactive Z7 Birth & Continue-Succession Destiny Perk (Thiên Mệnh) picker modal
## (design/ux/birth-creation.md, design/gdd/progression-edges.md Rules 4 & 8d, PE-B01..PE-B03, AC-PE-10b).
##
## Strictly stateless presentation control (ADR-0006): holds zero GameSession, WorldDB, or FileAccess
## references. Built strictly from a pure-peek view Dictionary constructed from GameQuery & frozen GameData;
## emits [signal perk_confirmed] for MapScreen to dispatch `session.commit_perk(perk_id)` off-thread via
## BackgroundCall, and [signal menu_requested] when the player opens Game Menu (Save/Settings/Quit) during
## a pending pick.
##
## Complies with ADR-0005 (`TooltipLayer.set_tip()` only, zero built-in tooltips), Godot 4.7.1 AccessKit
## (`AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`, `== 1` accessibility queries, `FEATURE_IME`-guarded
## text checks, container-safe `Control.offset_transform_*`), and dual-resolution safe-corridor bounds.

## Emitted when the player confirms their chosen Destiny Perk [param perk_id].
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal perk_confirmed(perk_id: String)
## Emitted when the player requests the Game Menu (e.g. Save/Settings/Quit) while a pick is pending.
signal menu_requested

const COMPACT_H := 760.0
const COMPACT_W := 1440.0
const SAFE_VERT_RESERVE := 144.0
const SAFE_HORIZ_MARGIN := 80.0
const MAX_WIDTH_3COL := 1080.0
const MAX_WIDTH_4COL := 1180.0

const SCROLL_TRACK_BG := Color(0.165, 0.102, 0.071, 0.22)
const SCROLL_TRACK_BORDER := Color(0.369, 0.263, 0.086, 0.35)
const SCROLL_THUMB_BG := Color("#9E7C40")
const SCROLL_THUMB_HI := Color("#C9A25A")
const SCROLL_THUMB_HI_BORDER := Color("#E6C882")
const SCROLL_THUMB_DOWN := Color("#7D602E")

const RESUME_BG := Color("#2C1E12")
const RESUME_BORDER := Color("#C9A25A")
const CARD_SEL_BG := Color("#F6ECD2")
const CARD_HOV_BG := Color("#EDE0BE")
const CREST_BG := Color("#24150E")
const CREST_SEL_BG := Color("#2E1910")
const GOLD_GLOW := Color("#E6C068")
const BADGE_BG := Color("#2A1A12")
const PILL_BG := Color("#D3C096")

## Concise mechanical notes shown in each Destiny Perk card's lockable TooltipLayer breakdown (Pillar 2).
const PERK_MECHANIC_NOTES := {
	"dao_cot":
	[
		"Applies +12 pp to pill breakthrough attempts only (never bare attempts).",
		"Applies outside the pill extras C¹ soft-knee (6.0 pp 1:1 → logarithmic above 6.0 pp; >10 pp overflow gives uncapped backlash mitigation); scaled by gate_factor at Gates 2–3."
	],
	"bat_diet_dao_tam":
	[
		"Rule-change Effect: failed breakthroughs lose 0 tu vi (cultivation base) and take ×0.5 heart demon.",
		"+10 Dao Heart also improves pill odds and lowers qi deviation risk."
	],
	"to_truyen_linh_dien":
	[
		"+1 uncapped spirit field plot stacks additively with Earth purity and Cave Abode works.",
		"+40% herb growth feeds the StatSheet diminishing-returns curve (+16.1% alone)."
	],
	"co_ngoc_tan_hon":
	[
		"+6 pp breakthrough chance applies outside the pill extras C¹ soft-knee (6.0 pp 1:1 → logarithmic above 6.0 pp; >10 pp overflow gives uncapped backlash mitigation; pill attempts only).",
		"+8 Comprehension boosts cultivation speed, alchemy success, and pill comprehension bonus."
	],
	"thien_do_ky_duyen":
	[
		"+100% Fortuitous Encounter Chance (Cơ duyên) activates all three Q1 channels:",
		"1) 2.0× bottleneck pulse bonus; 2) 2.0× weight on fortuitous pulse events; 3) 1.5× hidden secret & clue discovery."
	],
	"dan_tam":
	[
		"+15 Alchemy Success reduces brew failure chance via dampened divider (D = 1.15).",
		"+25% Pill Effect boosts consumable pills (tu vi, cleanse, stat, lifespan); excludes breakthrough pills."
	],
	"tho_nguyen":
	[
		"+20% exact-scale total lifespan multiplier across every realm.",
		"Stacks within the exact-scale lifespan perk & keystone bound."
	],
	"linh_can_thuan_tinh":
	[
		"One-time birth effect raises every owned base Spiritual Root element by +8 purity (capped at 100).",
		"Deterministically recomputes derived variant root purities; +10% additive cultivation speed."
	],
}

## Optional layout width override (<= 0 reads viewport width); used by tests and layout checks.
var layout_w: float = 0.0
## Optional layout height override (<= 0 reads viewport height); used by tests and layout checks.
var layout_h: float = 0.0
## Reduced motion override (also respects `DisplayServer.accessibility_should_reduce_animation() == 1`).
var reduced_motion: bool = false
## True while `BackgroundCall` is committing `commit_perk()` off the main thread.
var busy: bool = false

var _view: Dictionary = {}
var _selected_id: String = ""
var _opener: Control = null
var _cards: Dictionary = {}  # perk_id -> PanelContainer
var _card_order: Array[String] = []
var _grid_cols: int = 3

var _root_box := VBoxContainer.new()
var _ceremony_banner := PanelContainer.new()
var _title_lbl := Label.new()
var _mode_badge := PanelContainer.new()
var _mode_badge_lbl := Label.new()
var _subtitle_lbl := Label.new()
var _resume_banner := PanelContainer.new()
var _resume_lbl := Label.new()
var _roll_strip := PanelContainer.new()
var _roll_roots_row := HBoxContainer.new()
var _roll_roots_lbl := Label.new()
var _roll_talents_row := HBoxContainer.new()
var _roll_talents_lbl := Label.new()
var _held_lbl := Label.new()
var _scroll := ScrollContainer.new()
var _grid := GridContainer.new()
var _status_lbl := Label.new()
var _error_lbl := Label.new()
var _menu_btn := Button.new()
var _confirm_btn := Button.new()


func _init() -> void:
	visible = false
	name = "PerkPickerOverlay"
	theme_type_variation = &"WindowPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()


func _ready() -> void:
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_UI.stop_entrance_fade(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		NonCombatVfxFx.cleanup_vfx_in(self)
		_UI.stop_entrance_fade(self)


## Fires the golden spark & lotus celebration burst when confirming a Destiny Perk pick.
func play_destiny_perk_vfx(perk_id: String = "") -> Control:
	var center_norm := Vector2(0.50, 0.50)
	var card: Control = _cards.get(perk_id) as Control
	if card != null and is_instance_valid(card) and size.x > 48.0 and size.y > 48.0 and card.is_inside_tree():
		var local_c: Vector2 = (card.global_position - global_position) + card.size * 0.5
		center_norm = Vector2(clampf(local_c.x / size.x, 0.15, 0.85), clampf(local_c.y / size.y, 0.15, 0.85))
	return NonCombatVfxFx.play_destiny_perk_burst(self, is_reduced_motion(), center_norm)


## Godot 4.7.1 IME-guarded text-input check (delegates to InputGuards; `ADR-0010` / Probe #4).
static func is_text_input_active(owner_ctl: Control) -> bool:
	return InputGuards.is_control_text_input(owner_ctl)


## True when Reduced Motion is active via settings or OS tri-state query (`== 1`, never truthiness).
func is_reduced_motion() -> bool:
	return reduced_motion or DisplayServer.accessibility_should_reduce_animation() == 1


## True when OS high-contrast mode is requested (`== 1`, never truthiness).
func is_high_contrast() -> bool:
	return DisplayServer.accessibility_should_increase_contrast() == 1


static func _localized_perk_notes(pid: String, l: Loc) -> Array[String]:
	var notes_raw: Array = Array(PERK_MECHANIC_NOTES.get(pid, []))
	var notes_copy: Array[String] = []
	for ni in notes_raw.size():
		var is_soft_knee_note: bool = (pid == "dao_cot" and ni == 1) or (pid == "co_ngoc_tan_hon" and ni == 0)
		var nkey: String = (
			"ui.perk.note.%s.%d_soft_knee" % [pid, ni]
			if is_soft_knee_note
			else "ui.perk.note.%s.%d" % [pid, ni]
		)
		notes_copy.append(l.t(nkey) if (l != null and l.has_key(nkey)) else str(notes_raw[ni]))
	return notes_copy


## Pure helper: builds a deep-copied display view from frozen [param gd] and pure-peek offer IDs.
## Never touches WorldDB, FileAccess, or mutable GameSession state.
static func build_offer_view(
	gd: GameData,
	offer_ids: Array,
	context: String,
	birth_mode: String,
	resumed: bool = false,
	player_info: Dictionary = {},
	loc_override: Loc = null
) -> Dictionary:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var cfg: Dictionary = (
		gd.file("l10n_config") if (gd != null and gd.registry != null and gd.registry.has_file("l10n_config")) else {}
	)
	var fmt: LocaleFormat = l.fmt if (l != null and l.fmt != null) else LocaleFormat.new(cfg, l, gd)
	var perks_out: Array = []
	for raw_id in offer_ids:
		var pid: String = str(raw_id)
		if pid == "":
			continue
		var pdef: Dictionary = ProgressionEdges.perk(gd, pid) if gd != null else {}
		if pdef.is_empty():
			continue
		var fx_lines: Array[String] = []
		for raw_fx in Array(pdef.get("effects", [])):
			if not (raw_fx is Dictionary):
				continue
			var fx: Dictionary = raw_fx as Dictionary
			var stat_k: String = str(fx.get("stat", ""))
			var val_f: float = float(fx.get("value", 0.0))
			if gd != null or l != null:
				fx_lines.append(fmt.format_mod(stat_k, val_f))
			else:
				fx_lines.append("%s %+g" % [stat_k, val_f])
		var birth_d: Dictionary = Dictionary(pdef.get("birth", {}))
		if birth_d.has("purity_all"):
			var pur_n: int = int(birth_d.get("purity_all", 0))
			fx_lines.append(
				(
					l.t("ui.perk.purity_all_roots_at_birth", {"n": pur_n})
					if l != null
					else ("+%d purity to all owned Spiritual Roots (at birth)" % pur_n)
				)
			)
		var notes_copy: Array[String] = _localized_perk_notes(pid, l)
		perks_out.append(
			{
				"id": pid,
				"name": str(pdef.get("name", pid)),
				"desc": str(pdef.get("desc", "")),
				"effects": fx_lines,
				"notes": notes_copy
			}
		)
	var held_out: Array = []
	for raw_h in Array(player_info.get("held_perks", [])):
		if raw_h is Dictionary:
			held_out.append(
				{
					"id": str((raw_h as Dictionary).get("id", "")),
					"name": str((raw_h as Dictionary).get("name", (raw_h as Dictionary).get("id", "")))
				}
			)
		elif str(raw_h) != "":
			var hid: String = str(raw_h)
			var hdef: Dictionary = ProgressionEdges.perk(gd, hid) if gd != null else {}
			held_out.append({"id": hid, "name": str(hdef.get("name", hid))})
	return {
		"context": context if context != "" else "birth",
		"birth_mode": "tu_dinh" if birth_mode == "tu_dinh" else "thien_dinh",
		"resumed": resumed,
		"player_name": str(player_info.get("name", "")),
		"realm_label": str(player_info.get("realm_label", "")),
		"origin": str(player_info.get("origin", "")),
		"roots": (
			Dictionary(player_info.get("roots", {})).duplicate(true)
			if player_info.get("roots") is Dictionary
			else {}
		),
		"talents": (
			Array(player_info.get("talents", [])).duplicate(true)
			if player_info.get("talents") is Array
			else []
		),
		"held_perks": held_out,
		"perks": perks_out,
	}


## Deterministic sample view for standalone tests and visual fixtures (zero FileAccess).
static func sample_view(variant: String = "birth_fated", gd: GameData = null, loc_override: Loc = null) -> Dictionary:
	var ids: Array = []
	var ctx: String = "birth"
	var bm: String = "thien_dinh"
	var resumed: bool = false
	var info: Dictionary = {
		"name": "Lâm Phong",
		"realm_label": "Luyện Khí Tầng 1",
		"origin": "Tán tu",
		"held_perks": [],
		"roots":
		{
			"tier": "Song Linh Căn",
			"elements": [{"id": "kim", "name": "Kim", "purity": 74.0, "grade": "Thượng"}, {"id": "hoa", "name": "Hỏa", "purity": 62.0, "grade": "Trung"}],
			"variants": [],
		},
		"talents":
		[
			{"id": "can_cot", "name": "Căn cốt", "value": 64.0, "grade": "Trung"},
			{"id": "ngo_tinh", "name": "Ngộ tính", "value": 72.0, "grade": "Thượng"},
			{"id": "than_hon", "name": "Thần hồn", "value": 58.0, "grade": "Trung"},
			{"id": "dao_tam", "name": "Đạo tâm", "value": 61.0, "grade": "Trung"},
			{"id": "khi_van", "name": "Khí vận", "value": 55.0, "grade": "Trung"},
			{"id": "mi_luc", "name": "Mị lực", "value": 59.0, "grade": "Trung"},
		],
	}
	match variant:
		"birth_self_made":
			ids = [
				"dao_cot",
				"bat_diet_dao_tam",
				"to_truyen_linh_dien",
				"co_ngoc_tan_hon",
				"thien_do_ky_duyen",
				"dan_tam",
				"tho_nguyen",
				"linh_can_thuan_tinh"
			]
			bm = "tu_dinh"
		"succession_heir":
			ctx = "heir"
			ids = ["bat_diet_dao_tam", "to_truyen_linh_dien", "co_ngoc_tan_hon", "thien_do_ky_duyen", "dan_tam"]
			info = {
				"name": "Lý Thanh Huyền",
				"realm_label": "Kết Đan Sơ Kỳ",
				"origin": "Đệ tử tông môn",
				"held_perks": [{"id": "dao_cot", "name": "Đạo Cốt Thiên Sinh"}]
			}
		"resumed":
			ids = ["dao_cot", "thien_do_ky_duyen", "to_truyen_linh_dien"]
			resumed = true
		_:
			ids = ["dao_cot", "bat_diet_dao_tam", "thien_do_ky_duyen"]
	if gd != null:
		return build_offer_view(gd, ids, ctx, bm, resumed, info, loc_override)
	var fallback_defs := {
		"dao_cot":
		{
			"name": "Đạo Cốt Thiên Sinh",
			"desc": "Born with Dao bones: every breakthrough comes easier.",
			"effects": ["+12% Breakthrough Chance"]
		},
		"bat_diet_dao_tam":
		{
			"name": "Bất Diệt Đạo Tâm",
			"desc": "An unbreakable heart: a failed breakthrough costs no tu vi and half the tâm ma.",
			"effects": ["Safe Failure", "+10 Dao Heart"]
		},
		"to_truyen_linh_dien":
		{
			"name": "Tổ Truyền Linh Điền",
			"desc": "An ancestral spirit field: one more plot, herbs age faster.",
			"effects": ["+1 Spirit Field Plot", "+40% Herb Growth"]
		},
		"co_ngoc_tan_hon":
		{
			"name": "Cổ Ngọc Tàn Hồn",
			"desc": "An old jade pendant holds a remnant soul that guides you at each bình cảnh.",
			"effects": ["+8 Comprehension", "+6% Breakthrough Chance"]
		},
		"thien_do_ky_duyen":
		{
			"name": "Thiên Đố Kỳ Duyên",
			"desc":
			"Heaven's favour: more khí vận, and higher cơ duyên lifts bottleneck frequency, fortuitous event draw weight, and hidden secret discovery.",
			"effects": ["+15 Fortune (Khí vận)", "+100% Fortuitous Encounters (Cơ duyên)"]
		},
		"dan_tam":
		{
			"name": "Đan Tâm Thông Linh",
			"desc": "A heart attuned to the cauldron: better luyện đan, stronger pills.",
			"effects": ["+15 Alchemy Success", "+25% Pill Effect"]
		},
		"tho_nguyen":
		{
			"name": "Thọ Nguyên Dư Dả",
			"desc": "A long-lived bloodline: more years to reach the next realm.",
			"effects": ["+20% Lifespan"]
		},
		"linh_can_thuan_tinh":
		{
			"name": "Linh Căn Thuần Tịnh",
			"desc": "A pure root: every owned element is purer from birth, and you cultivate faster.",
			"effects": ["+10% Cultivation Speed", "+8 purity to all owned Spiritual Roots (at birth)"]
		},
	}
	var l_fb: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var perks_out: Array = []
	for pid in ids:
		var d: Dictionary = Dictionary(fallback_defs.get(pid, {}))
		var notes_copy: Array[String] = _localized_perk_notes(str(pid), l_fb)
		perks_out.append(
			{
				"id": pid,
				"name": str(d.get("name", pid)),
				"desc": str(d.get("desc", "")),
				"effects": Array(d.get("effects", [])).duplicate(),
				"notes": notes_copy
			}
		)
	return {
		"context": ctx,
		"birth_mode": bm,
		"resumed": resumed,
		"player_name": str(info.get("name", "")),
		"realm_label": str(info.get("realm_label", "")),
		"origin": str(info.get("origin", "")),
		"roots": Dictionary(info.get("roots", {})).duplicate(true),
		"talents": Array(info.get("talents", [])).duplicate(true),
		"held_perks": Array(info.get("held_perks", [])).duplicate(true),
		"perks": perks_out
	}


## Opens the picker with [param view_data] (deep-copied) and remembers [param opener] for focus return.
func open_picker(view_data: Dictionary, opener: Control = null) -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_refresh_chrome_locale()
	_view = view_data.duplicate(true)
	_selected_id = ""
	_opener = opener
	busy = false
	_error_lbl.text = ""
	_error_lbl.visible = false
	_rebuild()
	visible = true
	_UI.play_entrance_fade(self, is_reduced_motion(), _UI.ENTRANCE_FADE_DEFAULT_SEC, Vector2(0.0, 8.0))
	fit_viewport(layout_w, layout_h)
	_refit_deferred.call_deferred()
	if is_inside_tree():
		_refit_after_layout()
	if not _card_order.is_empty():
		var first_card: Control = _cards.get(_card_order[0]) as Control
		if first_card != null:
			_focus_now.bind(first_card).call_deferred()


func _refresh_chrome_locale() -> void:
	_menu_btn.text = _t("ui.perk.game_menu_esc")
	_UI.ctl(
		_menu_btn,
		{
			"a11y": _t("ui.perk.open_game_menu_to_save_load_or_adjust_settin"),
			"tip":
			{"title": _t("ui.perk.game_menu"), "summary": _t("ui.perk.save_load_or_adjust_settings_while_your_dest")}
		}
	)


## Refreshes localized chrome and perk cards in place on [signal Loc.locale_changed] while preserving selection.
func refresh_locale(fresh_view: Dictionary = {}) -> void:
	if not fresh_view.is_empty():
		_view = fresh_view.duplicate(true)
	_refresh_chrome_locale()
	if _view.is_empty():
		_confirm_btn.text = _t("ui.perk.select_a_destiny_perk")
		return
	var keep_id: String = _selected_id
	_rebuild()
	if keep_id != "" and _cards.has(keep_id):
		_selected_id = keep_id
		_sync_card_styles()
	_sync_controls()
	if visible:
		fit_viewport(layout_w, layout_h)
		_refit_deferred.call_deferred()


## Closes the picker cleanly and restores focus to [member _opener] when still valid.
func close_picker() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_UI.stop_entrance_fade(self)
	if not visible:
		return
	visible = false
	busy = false
	var back: Control = _opener
	_opener = null
	if back != null and is_instance_valid(back) and back.is_inside_tree() and back.is_visible_in_tree():
		_focus_now.bind(back).call_deferred()


## Marks off-thread `commit_perk()` execution in progress ([param on]) with optional status [param text].
func set_busy(on: bool, text: String = "") -> void:
	busy = on
	if text != "":
		_status_lbl.text = text
	_sync_controls()


## Displays a refusal or commit error line (announced via `AccessibilityServer.LIVE_ASSERTIVE`).
func show_error(text: String) -> void:
	_error_lbl.text = text
	_error_lbl.visible = text != ""


## Selects offered perk [param perk_id] (returns false if not in the current offer or busy).
func select_perk(perk_id: String) -> bool:
	if busy or not _cards.has(perk_id):
		return false
	_selected_id = perk_id
	_error_lbl.text = ""
	_error_lbl.visible = false
	_sync_card_styles()
	_sync_controls()
	var card: Control = _cards.get(perk_id) as Control
	if card != null and _scroll != null and is_inside_tree():
		_scroll.ensure_control_visible.bind(card).call_deferred()
	return true


## Returns the currently selected perk ID ("" when none selected).
func selected_perk_id() -> String:
	return _selected_id


## Emits [signal perk_confirmed] for the selected perk ID; returns false if none selected or busy.
func confirm_selection() -> bool:
	if busy or _selected_id == "" or not _cards.has(_selected_id):
		return false
	perk_confirmed.emit(_selected_id)
	return true


## Ordered perk IDs currently offered by the picker.
func offered_perk_ids() -> Array[String]:
	return _card_order.duplicate()


## Number of Destiny Perk cards rendered in the picker.
func card_count() -> int:
	return _card_order.size()


## True when the reload-safe resume banner is visible.
func is_resumed() -> bool:
	return bool(_view.get("resumed", false)) and _resume_banner.visible


## Refits modal width & scroll height strictly inside the Z1..Z4 safe corridor at both 720p and 1080p.
func fit_viewport(w: float = 0.0, h: float = 0.0) -> void:
	var vw: float = w
	var vh: float = h
	if vw <= 0.0 or vh <= 0.0:
		if is_inside_tree():
			var vr: Vector2 = get_viewport_rect().size
			if vw <= 0.0:
				vw = vr.x
			if vh <= 0.0:
				vh = vr.y
	if vw <= 0.0:
		vw = 1280.0
	if vh <= 0.0:
		vh = 720.0
	var compact: bool = vh <= COMPACT_H or vw < COMPACT_W
	var max_w: float = MAX_WIDTH_4COL if _grid_cols >= 4 else MAX_WIDTH_3COL
	var target_w: float = clampf(vw - SAFE_HORIZ_MARGIN, 560.0, max_w)
	custom_minimum_size.x = target_w
	var inner_w: float = target_w - 40.0
	var banner_inner_w: float = maxf(240.0, target_w - 72.0)
	_subtitle_lbl.custom_minimum_size.x = banner_inner_w
	_held_lbl.custom_minimum_size.x = banner_inner_w
	_roll_roots_lbl.custom_minimum_size.x = maxf(200.0, banner_inner_w - 24.0)
	_roll_talents_lbl.custom_minimum_size.x = maxf(200.0, banner_inner_w - 24.0)
	_resume_lbl.custom_minimum_size.x = maxf(220.0, target_w - 84.0)
	_status_lbl.custom_minimum_size.x = inner_w
	_error_lbl.custom_minimum_size.x = inner_w
	_ceremony_banner.add_theme_stylebox_override(
		&"panel",
		_UI.sb(Color("#24150E"), Illustrated.BRASS, 2, 4, 10.0 if compact else 14.0, 5.0 if compact else 8.0)
	)
	_roll_strip.add_theme_stylebox_override(
		&"panel",
		_UI.sb(Color("#1D120C"), Color("#8F6E38"), 1, 4, 8.0 if compact else 12.0, 3.0 if compact else 5.0)
	)
	_root_box.add_theme_constant_override("separation", 4 if compact else 8)
	_grid.add_theme_constant_override("h_separation", 8 if compact else 12)
	_grid.add_theme_constant_override("v_separation", 6 if compact else 12)
	_resume_banner.add_theme_stylebox_override(
		&"panel", Illustrated.box(RESUME_BG, RESUME_BORDER, 2, 4.0 if compact else 7.0, 3)
	)
	var max_modal_h: float = maxf(340.0, vh - SAFE_VERT_RESERVE)
	# Compute exact chrome height (panel margins, header, resume banner, held note, status, footer)
	# with scroll height zeroed; wrapped labels have explicit inner_w so AUTOWRAP_WORD_SMART never
	# inflates height to 1-char-wide column estimates.
	_scroll.custom_minimum_size = Vector2(target_w - 28.0, 0.0)
	var chrome_h: float = get_combined_minimum_size().y
	var max_scroll_h: float = maxf(160.0, max_modal_h - chrome_h)
	var rows: int = ceili(float(maxi(1, _card_order.size())) / float(maxi(1, _grid_cols)))
	var est_row_h: float = 265.0 if rows == 1 else (180.0 if compact else 225.0)
	var est_grid_h: float = float(rows) * est_row_h + float(maxi(0, rows - 1)) * (6.0 if compact else 12.0) + 12.0
	var measured_h: float = _grid.get_combined_minimum_size().y + 12.0
	# After layout settles (_grid.size.x >= target_w - 60), trust the true wrapped grid height so 3-card
	# modals hug their cards cleanly with zero scrollbar and zero clipped lines.
	var content_h: float = (
		measured_h if (_grid.size.x >= target_w - 64.0 and measured_h >= 120.0) else maxf(measured_h, est_grid_h)
	)
	var target_scroll_h: float = clampf(content_h, minf(content_h, max_scroll_h), max_scroll_h)
	_scroll.custom_minimum_size = Vector2(target_w - 28.0, target_scroll_h)


func _build_shell() -> void:
	_root_box.name = "RootBox"
	_root_box.add_theme_constant_override("separation", 8)
	add_child(_root_box)

	# Carved dark-rosewood & brass ceremony banner
	_ceremony_banner.name = "CeremonyBanner"
	_UI.ctl(
		_ceremony_banner,
		{"sfh": Control.SIZE_EXPAND_FILL, "sb": _UI.sb(Color("#24150E"), Illustrated.BRASS, 2, 4, 14.0, 8.0)}
	)
	_root_box.add_child(_ceremony_banner)
	var banner_col := _UI.vbox(_ceremony_banner, 3, "CeremonyBannerCol", true)

	# Header row: Karma emblem + Title + Mode/Count badge
	var head_row := _UI.hbox(banner_col, 10, "HeaderRow", true)
	var emblem_frame := _UI.panel(head_row, _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 1, 17, 3.0, 3.0), "HeaderKarmaEmblem")
	emblem_frame.custom_minimum_size = Vector2(34, 34)
	emblem_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var karma_tex: Texture2D = UiSymbols.tex("sym_karma")
	if karma_tex != null:
		var karma_ic: TextureRect = _UI.tex_rect(
			emblem_frame, karma_tex, Vector2(28, 28), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderKarmaIcon"
		)
		karma_ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		karma_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		karma_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.name = "PickerTitle"
	_title_lbl.theme_type_variation = &"TitleLabel"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	head_row.add_child(_title_lbl)
	_mode_badge.name = "ModeBadge"
	_UI.ctl(
		_mode_badge, {"sfv": Control.SIZE_SHRINK_CENTER, "sb": _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 1, 3, 7.0, 3.0)}
	)
	var badge_row := _UI.hbox(_mode_badge, 5)
	badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star_tex: Texture2D = UiSymbols.tex("status_star")
	if star_tex != null:
		var star_ic: TextureRect = _UI.tex_rect(
			badge_row, star_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		)
		star_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		star_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mode_badge_lbl.name = "ModeBadgeLabel"
	_UI.ctl(_mode_badge_lbl, {"fc": Illustrated.BONE, "fs": 13})
	_mode_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.add_child(_mode_badge_lbl)
	head_row.add_child(_mode_badge)
	_subtitle_lbl.name = "PickerSubtitle"
	_subtitle_lbl.theme_type_variation = &"RowLabel"
	_subtitle_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle_lbl.add_theme_color_override(&"font_color", Color("#DEC89A"))
	banner_col.add_child(_subtitle_lbl)
	_held_lbl.name = "HeldPerksNote"
	_held_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(_held_lbl, {"fs": 13, "fc": Illustrated.BRASS, "vis": false})
	banner_col.add_child(_held_lbl)

	# FP-17: Compact Rosewood summary strip showing rolled Spiritual Roots (Linh Căn) & Aptitude (Thiên Phú)
	_roll_strip.name = "BirthRollStrip"
	_UI.ctl(
		_roll_strip,
		{
			"sfh": Control.SIZE_EXPAND_FILL,
			"sb": _UI.sb(Color("#1D120C"), Color("#8F6E38"), 1, 4, 12.0, 5.0),
			"mf": Control.MOUSE_FILTER_PASS,
			"vis": false
		}
	)
	var roll_col := _UI.vbox(_roll_strip, 2, "BirthRollCol", true)
	roll_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll_roots_row.name = "BirthRollRootsRow"
	_roll_roots_row.add_theme_constant_override(&"separation", 6)
	_roll_roots_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roll_roots_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roll_col.add_child(_roll_roots_row)
	var root_ic_tex: Texture2D = UiSymbols.tex("sym_dao_mark")
	if root_ic_tex != null:
		var root_ic: TextureRect = _UI.tex_rect(
			_roll_roots_row, root_ic_tex, Vector2(15, 15), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "BirthRollRootsIcon"
		)
		root_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		root_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll_roots_lbl.name = "BirthRollRootsLabel"
	_roll_roots_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(
		_roll_roots_lbl,
		{"sfh": Control.SIZE_EXPAND_FILL, "fc": Color("#F5E6C4"), "fs": 13, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	_roll_roots_row.add_child(_roll_roots_lbl)
	_roll_talents_row.name = "BirthRollTalentsRow"
	_roll_talents_row.add_theme_constant_override(&"separation", 6)
	_roll_talents_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roll_talents_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roll_col.add_child(_roll_talents_row)
	var tal_ic_tex: Texture2D = UiSymbols.tex("tp_ngo_tinh")
	if tal_ic_tex == null:
		tal_ic_tex = UiSymbols.tex("status_star")
	if tal_ic_tex != null:
		var tal_ic: TextureRect = _UI.tex_rect(
			_roll_talents_row, tal_ic_tex, Vector2(15, 15), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "BirthRollTalentsIcon"
		)
		tal_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tal_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll_talents_lbl.name = "BirthRollTalentsLabel"
	_roll_talents_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(
		_roll_talents_lbl,
		{"sfh": Control.SIZE_EXPAND_FILL, "fc": Color("#DEC89A"), "fs": 12, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	_roll_talents_row.add_child(_roll_talents_lbl)
	_root_box.add_child(_roll_strip)

	# Reload-safe resume banner (visible strictly when reopened via MapScreen._on_load_done())
	_resume_banner.name = "ResumeBanner"
	_UI.ctl(_resume_banner, {"sb": Illustrated.box(RESUME_BG, RESUME_BORDER, 2, 7.0, 3), "vis": false})
	var res_row := _UI.hbox(_resume_banner, 6, "", true)
	res_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if karma_tex != null:
		var ric: TextureRect = _UI.tex_rect(res_row, karma_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resume_lbl.name = "ResumeBannerLabel"
	_resume_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(_resume_lbl, {"sfh": Control.SIZE_EXPAND_FILL, "fc": Color("#F5E6C4"), "fs": 13})
	_resume_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	res_row.add_child(_resume_lbl)
	_root_box.add_child(_resume_banner)
	_UI.filigree_rule(_root_box, 8.0, "HeaderFiligree")

	# Scrollable card grid (strictly never horizontal scrollbars)
	_scroll.name = "CardScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_UI.ctl(_scroll, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_style_scrollbar(_scroll.get_v_scroll_bar())
	_root_box.add_child(_scroll)
	var pad := _UI.margin(_scroll, 2, 6, 4, 4)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.name = "PerkCardGrid"
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	pad.add_child(_grid)
	_UI.filigree_rule(_root_box, 8.0, "FooterFiligree")

	# Status + Assertive Error lines
	_status_lbl.name = "PickerStatus"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_root_box.add_child(_status_lbl)
	_error_lbl.name = "PickerError"
	_error_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(_error_lbl, {"fc": Illustrated.CINNABAR, "fs": 14})
	_error_lbl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_error_lbl.visible = false
	_root_box.add_child(_error_lbl)

	# Pinned Footer Action Bar
	var foot := _UI.hbox(_root_box, 10, "FooterBar")
	_menu_btn.name = "OpenGameMenuButton"
	_menu_btn.text = _t("ui.perk.game_menu_esc")
	_UI.ctl(
		_menu_btn,
		{
			"min": Vector2(150, 36),
			"a11y": _t("ui.perk.open_game_menu_to_save_load_or_adjust_settin"),
			"tip":
			{"title": _t("ui.perk.game_menu"), "summary": _t("ui.perk.save_load_or_adjust_settings_while_your_dest")}
		}
	)
	_menu_btn.pressed.connect(
		func():
			if not busy:
				menu_requested.emit()
	)
	foot.add_child(_menu_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(spacer)
	_confirm_btn.name = "ConfirmPerkButton"
	_confirm_btn.theme_type_variation = &"CommitButton"
	_confirm_btn.custom_minimum_size = Vector2(240, 38)
	_confirm_btn.text = _t("ui.perk.select_a_destiny_perk")
	_confirm_btn.disabled = true
	const SEAL_PATH := "res://assets/ui/ornaments/seal_vermilion.png"
	if ResourceLoader.exists(SEAL_PATH):
		var seal_tex: Texture2D = Illustrated.tex(SEAL_PATH)
		if seal_tex == null:
			seal_tex = load(SEAL_PATH) as Texture2D
		if seal_tex != null:
			_confirm_btn.icon = seal_tex
			_confirm_btn.add_theme_constant_override(&"icon_max_width", 18)
			_confirm_btn.add_theme_constant_override(&"h_separation", 8)
	_confirm_btn.pressed.connect(func(): confirm_selection())
	foot.add_child(_confirm_btn)


func _rebuild() -> void:
	_UI.clear(_grid)
	_cards.clear()
	_card_order.clear()
	var ctx: String = str(_view.get("context", "birth"))
	var bm: String = str(_view.get("birth_mode", "thien_dinh"))
	var perks: Array = Array(_view.get("perks", []))
	var count: int = perks.size()
	match ctx:
		"heir":
			_title_lbl.text = _t("ui.perk.choose_heir_s_destiny_perk_thien_menh")
		"rebirth":
			_title_lbl.text = _t("ui.perk.choose_reborn_destiny_perk_thien_menh")
		_:
			_title_lbl.text = _t("ui.perk.choose_your_destiny_perk_thien_menh")
	var mode_lbl: String = _t("ui.perk.self_made_tu_inh") if bm == "tu_dinh" else _t("ui.perk.fated_thien_inh")
	_mode_badge_lbl.text = "%s · %d %s" % [mode_lbl, count, _t("ui.perk.offered")]
	var sub_parts: PackedStringArray = PackedStringArray()
	var pname: String = str(_view.get("player_name", "")).strip_edges()
	var rlabel: String = Loc.en_realm(str(_view.get("realm_label", "")).strip_edges(), _loc())
	var orig: String = str(_view.get("origin", "")).strip_edges()
	if pname != "":
		sub_parts.append(pname)
	if rlabel != "":
		sub_parts.append(rlabel)
	if orig != "":
		sub_parts.append(orig)
	var base_hint: String = _t("ui.perk.pick_one_blessing_before_your_first_season_b")
	_subtitle_lbl.text = ((" · ".join(sub_parts)) + " — " + base_hint) if not sub_parts.is_empty() else base_hint
	var held: Array = Array(_view.get("held_perks", []))
	if not held.is_empty():
		var hnames: PackedStringArray = PackedStringArray()
		for raw_h in held:
			if raw_h is Dictionary:
				hnames.append(str((raw_h as Dictionary).get("name", (raw_h as Dictionary).get("id", ""))))
			elif str(raw_h) != "":
				hnames.append(str(raw_h))
		_held_lbl.text = _t("ui.perk.already_held_by_this_successor_excluded_from", {"p0": ", ".join(hnames)})
		_held_lbl.visible = true
	else:
		_held_lbl.text = ""
		_held_lbl.visible = false
	var resumed: bool = bool(_view.get("resumed", false))
	_resume_banner.visible = resumed
	_resume_lbl.text = _t("ui.perk.resumed_saved_destiny_perk_offer_your_origin") if resumed else ""
	_populate_roll_strip()

	# Column count: 4 columns for 7-8 cards (Self-made), 3 columns for 3-6 cards (Fated / Continue), count if < 3.
	if count >= 7:
		_grid_cols = 4
	elif count >= 3:
		_grid_cols = 3
	else:
		_grid_cols = maxi(1, count)
	_grid.columns = _grid_cols
	var compact_cards: bool = count >= 4
	for raw_p in perks:
		if not (raw_p is Dictionary):
			continue
		var pd: Dictionary = raw_p as Dictionary
		var pid: String = str(pd.get("id", ""))
		if pid == "":
			continue
		var card: PanelContainer = _make_perk_card(pd, compact_cards)
		_grid.add_child(card)
		_cards[pid] = card
		_card_order.append(pid)
	_wire_grid_focus()
	_sync_card_styles()
	_sync_controls()
	accessibility_name = "%s (%s)" % [_title_lbl.text, _mode_badge_lbl.text]


func _populate_roll_strip() -> void:
	var roots_d: Dictionary = Dictionary(_view.get("roots", {})) if _view.get("roots") is Dictionary else {}
	var talents_arr: Array = Array(_view.get("talents", [])) if _view.get("talents") is Array else []
	var roots_lbl_k: String = _t("ui.perk.rolled_roots_label")
	var talents_lbl_k: String = _t("ui.perk.rolled_talents_label")
	var roots_txt: String = ""
	var tip_lines: Array[String] = []
	if not roots_d.is_empty():
		var tier_s: String = _t_dyn(str(roots_d.get("tier", ""))).strip_edges()
		var elem_parts: PackedStringArray = PackedStringArray()
		for raw_e in Array(roots_d.get("elements", [])):
			if not (raw_e is Dictionary):
				continue
			var ed: Dictionary = raw_e as Dictionary
			var pur: float = float(ed.get("purity", 0.0))
			if pur <= 0.0:
				continue
			var ename: String = _t_dyn(str(ed.get("name", ed.get("id", "")))).strip_edges()
			var egrade: String = _t_dyn(str(ed.get("grade", ""))).strip_edges()
			elem_parts.append("%s %d" % [ename, roundi(pur)])
			tip_lines.append(
				"%s: %d%s" % [ename, roundi(pur), (" (%s)" % egrade) if egrade != "" else ""]
			)
		for raw_v in Array(roots_d.get("variants", [])):
			if not (raw_v is Dictionary):
				continue
			var vd: Dictionary = raw_v as Dictionary
			var vname: String = _t_dyn(str(vd.get("name", vd.get("id", "")))).strip_edges()
			var vpur: float = float(vd.get("purity", 0.0))
			if vname != "":
				elem_parts.append("%s %d" % [vname, roundi(vpur)] if vpur > 0.0 else vname)
				tip_lines.append("%s: %d" % [vname, roundi(vpur)] if vpur > 0.0 else vname)
		var detail_s: String = " · ".join(elem_parts)
		if tier_s != "" and detail_s != "":
			roots_txt = "%s: %s — %s" % [roots_lbl_k, tier_s, detail_s]
		elif tier_s != "":
			roots_txt = "%s: %s" % [roots_lbl_k, tier_s]
		elif detail_s != "":
			roots_txt = "%s: %s" % [roots_lbl_k, detail_s]
	var talents_txt: String = ""
	if not talents_arr.is_empty():
		var t_parts: PackedStringArray = PackedStringArray()
		for raw_t in talents_arr:
			if not (raw_t is Dictionary):
				continue
			var td: Dictionary = raw_t as Dictionary
			var tname: String = _t_dyn(str(td.get("name", td.get("id", "")))).strip_edges()
			if tname == "":
				continue
			var tval: int = roundi(float(td.get("value", td.get("base", 0))))
			var tgrade: String = _t_dyn(str(td.get("grade", td.get("base_grade", "")))).strip_edges()
			t_parts.append("%s %d" % [tname, tval])
			tip_lines.append(
				"%s: %d%s" % [tname, tval, (" (%s)" % tgrade) if tgrade != "" else ""]
			)
		if not t_parts.is_empty():
			talents_txt = "%s: %s" % [talents_lbl_k, " · ".join(t_parts)]
	_roll_roots_lbl.text = roots_txt
	_roll_roots_row.visible = roots_txt != ""
	_roll_talents_lbl.text = talents_txt
	_roll_talents_row.visible = talents_txt != ""
	_roll_strip.visible = _roll_roots_row.visible or _roll_talents_row.visible
	if _roll_strip.visible:
		TooltipLayer.set_tip(
			_roll_strip,
			{
				"id": "perk_birth_roll_summary",
				"title": "%s & %s" % [roots_lbl_k, talents_lbl_k],
				"fact": roots_txt if roots_txt != "" else talents_txt,
				"summary": _t("ui.perk.rolled_summary_tip"),
				"lines": tip_lines,
			}
		)


func _make_perk_card(pd: Dictionary, compact_card: bool) -> PanelContainer:
	var pid: String = str(pd.get("id", ""))
	var pname: String = str(pd.get("name", pid))
	var pdesc: String = str(pd.get("desc", ""))
	var effects: Array = Array(pd.get("effects", []))
	var notes: Array = Array(pd.get("notes", []))
	var is_premier: bool = _is_premier_perk(pd)
	var card := _UI.panel(null, null, "PerkCard_" + pid, true, true)
	_UI.ctl(card, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	card.set_meta(&"perk_id", pid)
	card.set_meta(&"perk_name", pname)
	card.set_meta(&"hovered", false)
	if is_premier:
		_add_corner_flourishes(card)
	var col := _UI.vbox(card, 0, "CardCol", true, true)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Sculpted dark-rosewood top Crest Plaque with antique-brass bottom trim
	var plaque_sb := _make_crest_plaque_sb(false, compact_card)
	var plaque := _UI.panel(col, plaque_sb, "CardCrestPlaque", true)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sel_badge := _UI.panel(
		null, _UI.sb(Illustrated.CINNABAR, GOLD_GLOW, 1, 3, 7.0, 2.0), "SelectedBadge"
	)
	sel_badge.visible = false
	sel_badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sel_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sel_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sel_row := _UI.hbox(sel_badge, 4)
	sel_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sel_star: Texture2D = UiSymbols.tex("status_star")
	if sel_star != null:
		var sic: TextureRect = _UI.tex_rect(sel_row, sel_star, Vector2(12, 12))
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sel_mark := _UI.lbl(sel_row, _t("ui.perk.label"), 12, Color("#FFF4D6"), false, &"", "SelectedMark")
	sel_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if compact_card:
		var top_row := _UI.hbox(plaque, 8, "CrestRow", true)
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.add_child(_make_perk_emblem(_perk_emblem_icon_id(pd), is_premier, 36))
		var title := _UI.wlbl(null, pname, 15, Color("#F5E6C4"), &"HeadingLabel", "CardTitle", true)
		title.add_theme_color_override(&"font_outline_color", Color("#140B06"))
		title.add_theme_constant_override(&"outline_size", 2)
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_row.add_child(title)
		top_row.add_child(sel_badge)
	else:
		var top_col := _UI.vbox(plaque, 5, "CrestStack", true)
		top_col.alignment = BoxContainer.ALIGNMENT_CENTER
		top_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var emb: PanelContainer = _make_perk_emblem(_perk_emblem_icon_id(pd), is_premier, 48)
		emb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		top_col.add_child(emb)
		var title := _UI.wlbl(top_col, pname, 17, Color("#F5E6C4"), &"HeadingLabel", "CardTitle", true)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override(&"font_outline_color", Color("#140B06"))
		title.add_theme_constant_override(&"outline_size", 2)
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_col.add_child(sel_badge)

	var body_pad := _UI.margin(
		col,
		6 if compact_card else 10,
		4 if compact_card else 8,
		6 if compact_card else 10,
		6 if compact_card else 10
	)
	body_pad.name = "CardBodyPad"
	body_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var body_col := _UI.vbox(body_pad, 3 if compact_card else 6, "CardBodyCol", true, true)
	body_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.filigree_rule(body_col, 6.0 if compact_card else 8.0, "CardFiligree")
	var fx_box := _UI.vbox(body_col, 2 if compact_card else 3, "EffectsBox")
	fx_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fx_fs: int = 13 if compact_card else 14
	for raw_line in effects:
		var pill := _UI.panel(
			fx_box, Illustrated.recess(PILL_BG, Color(Illustrated.SEPIA, 0.7), 1, 2.0 if compact_card else 4.0, 2)
		)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fl: RichTextLabel = _UI.rtxt(
			pill, _decorate_perk_effect(str(raw_line), fx_fs), fx_fs, Illustrated.INK, true, "", true
		)
		fl.theme_type_variation = &"PaperRichText"
		fl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.ctl(
		_UI.wlbl(body_col, pdesc, 13 if compact_card else 14, Color(Illustrated.INK, 0.88), &"", "CardDesc", true),
		{"sfv": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	var fx_fact: String = " · ".join(effects.map(func(x): return str(x)))
	var tip_lines: Array[String] = []
	for raw_n in notes:
		tip_lines.append(str(raw_n))
	_UI.ctl(
		card,
		{
			"tip": {"id": "perk:" + pid, "title": pname, "fact": fx_fact, "summary": pdesc, "lines": tip_lines},
			"a11y": "%s. %s. %s" % [pname, fx_fact, pdesc]
		}
	)
	TooltipLayer.set_clickable(card, true)
	card.gui_input.connect(_on_card_gui_input.bind(pid))
	card.mouse_entered.connect(_on_card_hover.bind(pid, true))
	card.mouse_exited.connect(_on_card_hover.bind(pid, false))
	card.focus_entered.connect(_on_card_focus_changed.bind(pid, true))
	card.focus_exited.connect(_on_card_focus_changed.bind(pid, false))
	return card


static func _is_premier_perk(pd: Dictionary) -> bool:
	var rar: String = str(pd.get("rarity", pd.get("tier", ""))).strip_edges().to_lower()
	if rar in ["gold", "mythic", "rare", "legendary", "epic"]:
		return true
	if rar.is_valid_int() and int(rar) >= 2:
		return true
	var pid: String = str(pd.get("id", ""))
	return pid in ["dao_cot", "bat_diet_dao_tam", "thien_do_ky_duyen", "linh_can_thuan_tinh"]


static func _add_corner_flourishes(card: PanelContainer) -> void:
	var c_tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
	if c_tex == null:
		return
	var host := Control.new()
	host.name = "CardFlourishes"
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.custom_minimum_size = Vector2.ZERO
	host.modulate = Color(1.0, 1.0, 1.0, 0.55)
	for spec in [
		["CornerTL", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 16.0, 16.0, false, false],
		["CornerTR", 1.0, 0.0, 1.0, 0.0, -16.0, 0.0, 0.0, 16.0, true, false],
		["CornerBL", 0.0, 1.0, 0.0, 1.0, 0.0, -16.0, 16.0, 0.0, false, true],
		["CornerBR", 1.0, 1.0, 1.0, 1.0, -16.0, -16.0, 0.0, 0.0, true, true],
	]:
		var tr := TextureRect.new()
		tr.name = str(spec[0])
		tr.texture = c_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.anchor_left = float(spec[1])
		tr.anchor_top = float(spec[2])
		tr.anchor_right = float(spec[3])
		tr.anchor_bottom = float(spec[4])
		tr.offset_left = float(spec[5])
		tr.offset_top = float(spec[6])
		tr.offset_right = float(spec[7])
		tr.offset_bottom = float(spec[8])
		tr.flip_h = bool(spec[9])
		tr.flip_v = bool(spec[10])
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.add_child(tr)
	card.add_child(host)


static func _perk_emblem_icon_id(pd: Dictionary) -> String:
	var pid: String = str(pd.get("id", "")).strip_edges().to_lower()
	match pid:
		"dao_cot":
			return "sym_breakthrough"
		"bat_diet_dao_tam":
			return "tp_dao_tam"
		"to_truyen_linh_dien":
			return "sym_herb"
		"co_ngoc_tan_hon":
			return "tp_ngo_tinh"
		"thien_do_ky_duyen":
			return "tp_khi_van"
		"dan_tam":
			return "sym_alchemy"
		"tho_nguyen":
			return "lifespan"
		"linh_can_thuan_tinh":
			return "sym_dao_mark"
	var blob_parts: PackedStringArray = PackedStringArray([pid, str(pd.get("category", ""))])
	for raw_t in Array(pd.get("tags", [])):
		blob_parts.append(str(raw_t))
	for raw_fx in Array(pd.get("effects", [])):
		blob_parts.append(str(raw_fx))
	var blob: String = TextNorm.fold(" ".join(blob_parts))
	if blob.contains("can cot") or blob.contains("can_cot") or blob.contains("physique"):
		return "tp_can_cot"
	if blob.contains("ngo tinh") or blob.contains("ngo_tinh") or blob.contains("comprehension"):
		return "tp_ngo_tinh"
	if blob.contains("than hon") or blob.contains("than_hon") or blob.contains("soul"):
		return "tp_than_hon"
	if blob.contains("dao tam") or blob.contains("dao_tam") or blob.contains("dao heart"):
		return "tp_dao_tam"
	if blob.contains("khi van") or blob.contains("khi_van") or blob.contains("fortune") or blob.contains("co duyen"):
		return "tp_khi_van"
	if blob.contains("mi luc") or blob.contains("mi_luc") or blob.contains("presence") or blob.contains("charm"):
		return "tp_mi_luc"
	if blob.contains("tho nguyen") or blob.contains("tho_nguyen") or blob.contains("lifespan"):
		return "lifespan"
	if blob.contains("breakthrough") or blob.contains("dot pha"):
		return "sym_breakthrough"
	if blob.contains("cultivation") or blob.contains("tu vi"):
		return "cultivation"
	if blob.contains("dao mark") or blob.contains("dao_mark") or blob.contains("linh can") or blob.contains("root"):
		return "sym_dao_mark"
	if blob.contains("alchemy") or blob.contains("luyen dan") or blob.contains("pill"):
		return "sym_alchemy"
	if blob.contains("forge") or blob.contains("craft") or blob.contains("artifact"):
		return "sym_forge"
	if blob.contains("beast") or blob.contains("linh thu"):
		return "win_beasts"
	if blob.contains("linh thach") or blob.contains("spirit stone") or blob.contains("wealth"):
		return "linh_thach"
	if blob.contains("karma") or blob.contains("nghiep") or blob.contains("fate"):
		return "sym_karma"
	return "status_star"


static func _make_crest_plaque_sb(selected: bool, compact_card: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = CREST_SEL_BG if selected else CREST_BG
	sb.border_color = GOLD_GLOW if selected else Illustrated.BRASS
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.content_margin_left = 8.0 if compact_card else 12.0
	sb.content_margin_right = 8.0 if compact_card else 12.0
	sb.content_margin_top = 5.0 if compact_card else 9.0
	sb.content_margin_bottom = 5.0 if compact_card else 8.0
	return sb


static func _make_perk_emblem(sym_id: String, is_premier: bool = false, px: int = 48) -> PanelContainer:
	var bg: Color = Color("#2C190F") if is_premier else Color("#1D100A")
	var edge: Color = GOLD_GLOW if is_premier else Illustrated.BRASS
	var rad: int = int(px / 2)
	var med := _UI.panel(
		null, _UI.sb(bg, edge, 2, rad, 5.0, 5.0, 4, Color(0.90, 0.72, 0.28, 0.34)), "PerkEmblem"
	)
	med.custom_minimum_size = Vector2(px, px)
	med.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		t = UiSymbols.tex("status_star")
	if t != null:
		var ic_px: int = maxi(20, px - 16)
		var ic: TextureRect = _UI.tex_rect(
			med, t, Vector2(ic_px, ic_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "PerkEmblemIcon"
		)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return med


static func _decorate_perk_effect(raw_line: String, fs: int) -> String:
	var dec: String = UiSymbols.auto_decorate_line(raw_line, fs, true)
	if dec.begins_with("[img "):
		return dec
	var folded: String = TextNorm.fold(raw_line)
	var extra_sym: String = ""
	if folded.contains("breakthrough") or folded.contains("dot pha"):
		extra_sym = "sym_breakthrough"
	elif folded.contains("safe failure") or folded.contains("an toan") or folded.contains("shield"):
		extra_sym = "status_shield"
	elif folded.contains("herb") or folded.contains("field") or folded.contains("linh dien") or folded.contains("duoc"):
		extra_sym = "sym_herb"
	elif folded.contains("alchemy") or folded.contains("luyen dan"):
		extra_sym = "sym_alchemy"
	elif folded.contains("pill") or folded.contains("dan duoc"):
		extra_sym = "sym_pill"
	elif folded.contains("fortuitous") or folded.contains("co duyen"):
		extra_sym = "tp_khi_van"
	elif folded.contains("purity") or folded.contains("linh can") or folded.contains("root"):
		extra_sym = "sym_dao_mark"
	elif folded.contains("forge") or folded.contains("artifact"):
		extra_sym = "sym_forge"
	elif folded.contains("beast") or folded.contains("linh thu"):
		extra_sym = "win_beasts"
	else:
		extra_sym = "status_star"
	var bb_ic: String = UiSymbols.bb(extra_sym, UiSymbols.icon_px(fs))
	return ("%s %s" % [bb_ic, dec]) if bb_ic != "" else dec


func _on_card_gui_input(event: InputEvent, pid: String) -> void:
	if busy:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			select_perk(pid)
			var card: Control = _cards.get(pid) as Control
			if card != null:
				card.grab_focus()
			accept_event()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if (
			ke.pressed
			and not ke.echo
			and (
				ke.physical_keycode == KEY_ENTER
				or ke.physical_keycode == KEY_KP_ENTER
				or ke.physical_keycode == KEY_SPACE
			)
		):
			if _selected_id == pid:
				confirm_selection()
			else:
				select_perk(pid)
			accept_event()
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed and jb.button_index == JOY_BUTTON_A:
			if _selected_id == pid:
				confirm_selection()
			else:
				select_perk(pid)
			accept_event()


func _on_card_hover(pid: String, hovered: bool) -> void:
	var card: PanelContainer = _cards.get(pid) as PanelContainer
	if card == null or not is_instance_valid(card):
		return
	card.set_meta(&"hovered", hovered)
	_apply_card_visual(card, pid)


func _on_card_focus_changed(pid: String, focused: bool) -> void:
	var card: PanelContainer = _cards.get(pid) as PanelContainer
	if card == null or not is_instance_valid(card):
		return
	card.set_meta(&"focused", focused)
	_apply_card_visual(card, pid)
	if focused and _scroll != null:
		_scroll.ensure_control_visible(card)


func _sync_card_styles() -> void:
	for pid in _card_order:
		var card: PanelContainer = _cards.get(pid) as PanelContainer
		if card != null and is_instance_valid(card):
			_apply_card_visual(card, pid)


func _apply_card_visual(card: PanelContainer, pid: String) -> void:
	var sel: bool = _selected_id == pid
	var hov: bool = bool(card.get_meta(&"hovered", false))
	var foc: bool = bool(card.get_meta(&"focused", false))
	var hc: bool = is_high_contrast()
	var compact_card: bool = _card_order.size() >= 4
	var bg: Color = CARD_SEL_BG if sel else (CARD_HOV_BG if (hov or foc) else Illustrated.PAPER)
	var border: Color = GOLD_GLOW if sel else (Illustrated.BRASS if (hov or foc) else Illustrated.SEPIA)
	var bw: int = 2 if (sel or hov or foc or hc) else 1
	var card_sb := _UI.sb(
		bg,
		border,
		bw,
		4,
		0.0,
		0.0,
		6 if sel else (2 if (hov or foc) else 1),
		Color(0.86, 0.68, 0.28, 0.42) if sel else Color(0.08, 0.05, 0.03, 0.16)
	)
	card.add_theme_stylebox_override(&"panel", card_sb)
	var plaque: PanelContainer = card.find_child("CardCrestPlaque", true, false) as PanelContainer
	if plaque != null:
		plaque.add_theme_stylebox_override(&"panel", _make_crest_plaque_sb(sel, compact_card))
	var sel_badge: PanelContainer = card.find_child("SelectedBadge", true, false) as PanelContainer
	if sel_badge != null:
		sel_badge.visible = sel
	var mark: Label = card.find_child("SelectedMark", true, false) as Label
	if mark != null:
		mark.visible = sel
		mark.text = _t("ui.perk.selected") if sel else _t("ui.perk.label")

	# Godot 4.7 container-safe hover/focus lift (disabled under Reduced Motion).
	var lift: bool = (hov or foc) and not is_reduced_motion() and not busy
	card.offset_transform_enabled = lift
	card.offset_transform_position = Vector2(0.0, -2.0) if lift else Vector2.ZERO
	var pname: String = str(card.get_meta(&"perk_name", pid))
	var base_a11y: String = str(card.accessibility_name).replace(" [Selected]", "")
	card.accessibility_name = (base_a11y + " [Selected]") if sel else base_a11y
	# Keep card title bold/clear; no stale metadata mutation.
	if pname == "":
		pass


func _sync_controls() -> void:
	_menu_btn.disabled = busy
	if _selected_id != "" and _cards.has(_selected_id):
		var card: PanelContainer = _cards[_selected_id] as PanelContainer
		var pname: String = str(card.get_meta(&"perk_name", _selected_id)) if card != null else _selected_id
		_confirm_btn.disabled = busy
		_confirm_btn.text = _t("ui.perk.confirm_destiny_perk", {"p0": pname})
		_UI.ctl(
			_confirm_btn,
			{
				"a11y": _t("ui.perk.confirm_destiny_perk", {"p0": pname}),
				"tip":
				{
					"title": _t("ui.perk.confirm_destiny_perk_2"),
					"fact": pname,
					"summary": _t("ui.perk.lock_in_for_this_life_and_begin_play", {"p0": pname})
				}
			}
		)
		if not busy:
			_status_lbl.text = _t("ui.perk.selected_press_confirm_or_enter_again_on_thi", {"p0": pname})
	else:
		_confirm_btn.disabled = true
		_confirm_btn.text = _t("ui.perk.select_a_destiny_perk")
		_UI.ctl(
			_confirm_btn,
			{
				"a11y": _t("ui.perk.select_a_destiny_perk_card_before_confirming"),
				"tip":
				{
					"title": _t("ui.perk.confirm_destiny_perk_2"),
					"summary": _t("ui.perk.choose_one_of_the_destiny_perk_cards_above_f")
				}
			}
		)
		if not busy:
			_status_lbl.text = _t("ui.perk.choose_one_destiny_perk_card_above_tab_arrow")


func _wire_grid_focus() -> void:
	var n: int = _card_order.size()
	if n == 0:
		return
	var cols: int = maxi(1, _grid_cols)
	for i in n:
		var c: Control = _cards[_card_order[i]] as Control
		if c == null:
			continue
		var prev_c: Control = _confirm_btn if i == 0 else (_cards[_card_order[i - 1]] as Control)
		var next_c: Control = _menu_btn if i == n - 1 else (_cards[_card_order[i + 1]] as Control)
		c.focus_previous = c.get_path_to(prev_c)
		c.focus_next = c.get_path_to(next_c)
		c.focus_neighbor_left = (
			c.get_path_to(_cards[_card_order[i - 1]] as Control)
			if i > 0
			else c.get_path_to(_cards[_card_order[n - 1]] as Control)
		)
		c.focus_neighbor_right = (
			c.get_path_to(_cards[_card_order[i + 1]] as Control)
			if i + 1 < n
			else c.get_path_to(_cards[_card_order[0]] as Control)
		)
		if i - cols >= 0:
			c.focus_neighbor_top = c.get_path_to(_cards[_card_order[i - cols]] as Control)
		c.focus_neighbor_bottom = (
			c.get_path_to(_cards[_card_order[i + cols]] as Control) if i + cols < n else c.get_path_to(_confirm_btn)
		)
	var first_card: Control = _cards[_card_order[0]] as Control
	var last_card: Control = _cards[_card_order[n - 1]] as Control
	_menu_btn.focus_previous = _menu_btn.get_path_to(last_card)
	_menu_btn.focus_next = _menu_btn.get_path_to(_confirm_btn)
	_menu_btn.focus_neighbor_right = _menu_btn.get_path_to(_confirm_btn)
	_menu_btn.focus_neighbor_top = _menu_btn.get_path_to(last_card)
	_confirm_btn.focus_previous = _confirm_btn.get_path_to(_menu_btn)
	_confirm_btn.focus_next = _confirm_btn.get_path_to(first_card)
	_confirm_btn.focus_neighbor_left = _confirm_btn.get_path_to(_menu_btn)
	_confirm_btn.focus_neighbor_top = _confirm_btn.get_path_to(last_card)


func _refit_deferred() -> void:
	if visible:
		fit_viewport(layout_w, layout_h)


func _refit_after_layout() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(self) and visible:
		fit_viewport(layout_w, layout_h)
		if _selected_id != "" and _cards.has(_selected_id):
			var c: Control = _cards[_selected_id] as Control
			if c != null and _scroll != null:
				_scroll.ensure_control_visible(c)


func _on_viewport_resized() -> void:
	if visible:
		fit_viewport(layout_w, layout_h)


func _focus_now(c: Control) -> void:
	_UI.focus_now(c)


static func _style_scrollbar(sb: VScrollBar) -> void:
	_UI.style_scrollbar(
		sb,
		SCROLL_TRACK_BG,
		SCROLL_TRACK_BORDER,
		SCROLL_THUMB_BG,
		SCROLL_THUMB_HI,
		SCROLL_THUMB_DOWN,
		Illustrated.BRASS,
		SCROLL_THUMB_HI_BORDER
	)
