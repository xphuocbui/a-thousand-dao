class_name RefiningWindow
extends GameWindow
## Artifact Refining Workbench (design/ux/refining-window.md, GDD #16, AC-AR-17).
##
## Stateless presentation view hosted inside [FullScreenHost] (column_width = 1440 layout px, collapsing cleanly to
## single-column stacked compact below 1500 layout px) under the persistent Z1 top bar.
## Reads exclusively from pure-peek [method GameQuery.refining_view], [method GameQuery.refining_preview], and
## [method GameQuery.refining_autofill] deep copies (ADR-0006); dispatches 1-season commits off-thread via
## [signal GameWindow.action_requested] -> MapScreen [BackgroundCall]. Zero built-in Godot tooltips (ADR-0005);
## AccessKit live regions use Godot 4.7.1 [enum AccessibilityServer.AccessibilityLiveMode] (ADR-0010).

## Requested navigation back to map or caller screen ("map" | "abode").
signal back_requested(return_to: String)
## Requested wiki navigation from a nested tooltip.
signal wiki_requested(term_key: String)

## Canonical shared refusal text for bound items across Inventory, NPC Give/Sell, and MarketWindow (AC-3e).
const BOUND_REFUSAL_TEXT := "Bound — cannot be sold, pawned, bartered, consigned, or gifted; use Discard in Inventory to remove"

## Tab indices matching design/ux/refining-window.md Section 5.
const TAB_FORGE := 0
const TAB_BLUEPRINTS := 1
const TAB_UPGRADE := 2
const TAB_NATAL := 3

## Tab 3 sub-modes.
const SUB_TIER_RAISE := "tier_raise"
const SUB_TEMPER_A := "temper_a"
const SUB_TEMPER_B := "temper_b"

## Tab 1 Role filter chips (all 5 artifact roles + All).
const ROLE_CHIPS := [
	["all", "All"],
	["weapon", "Weapon"],
	["body_gear", "Armour"],
	["ward_gear", "Ward Gear"],
	["jewellery", "Jewellery"],
	["utility", "Utility"],
]

## Canonical Art Bible §7.5 element hues — ALWAYS rendered on near-black #0B0D10 backing with near-white emblem core.
## Centralized in [RosewoodTheme] so Water #2A50E0 (3.08:1) and Darkness #8A3AB8 (3.13:1) never regress onto wood/tile.
const ELEMENT_CHIP_BG := RosewoodTheme.ELEMENT_CHIP_BG
const ELEMENT_CHIP_BORDER := RosewoodTheme.ELEMENT_CHIP_BORDER
const ELEMENT_CORE_WHITE := RosewoodTheme.ELEMENT_CORE_WHITE
const ELEMENT_META := RosewoodTheme.ELEMENT_HUES

## Grade / Rarity names & Art Bible §4 paper-surface ink colours (>= 5.5:1 on #E3D4AE parchment).
const GRADE_WORDS := ["Phàm", "Hạ", "Trung", "Thượng", "Cực"]
const GRADE_COLORS_PAPER := [
	Color("#2B2118"),
	Color("#14523B"),
	Color("#1F4580"),
	Color("#5E2A84"),
	Color("#5E4316"),
]
const GRADE_BAR_COLORS := [
	Color("#6B5B4A"),
	Color("#1F7A54"),
	Color("#2A5DA8"),
	Color("#7A3CA6"),
	Color("#A67724"),
]

const DISABLED_BG := Color("#CFC09A")
const DISABLED_BORDER := Color("#7A5C38")
const DISABLED_TEXT := Color("#594A3C")   # >= 5.2:1 muted ink on #E3D4AE/#CFC09A
const SAFE_SHIELD_BG := RosewoodTheme.SEMANTIC_GOOD_BG
const SAFE_SHIELD_INK := RosewoodTheme.SEMANTIC_GOOD_PAPER
const WARN_BANNER_BG := Color("#E8D2AA")
const WARN_BANNER_BORDER := Color("#8B5A1E")
const CRIT_SEAL_BG := Color("#E3D4AE")
const CRIT_SEAL_INK := Color("#5E4316")   # gilt on parchment (5.8:1; never #C9A25A on parchment)

## Section 10 canonical UI motion durations (seconds).
const MOTION_ENTER_SEC := 0.12
const MOTION_EXIT_SEC := 0.08
const MOTION_HOVER_SEC := 0.08
const MOTION_CONFIRM_SEC := 0.10
const MOTION_BAR_SEC := 0.12
const MOTION_R6_OPEN_SEC := 0.12
const MOTION_CRIT_BRIGHTEN_SEC := 0.12
const MOTION_CRIT_PULSE_SEC := 0.18
const MOTION_CRIT_REDUCED_HOLD_SEC := 1.0
const MOTION_BANNER_IN_SEC := 0.08
const MOTION_BANNER_OUT_SEC := 0.12

## Pure-peek preview callback: func(cfg: Dictionary) -> Dictionary (wired to GameQuery.refining_preview).
var preview_reader: Callable = Callable()
## Pure-peek auto-fill callback: func(cfg: Dictionary) -> Dictionary (wired to GameQuery.refining_autofill).
var autofill_reader: Callable = Callable()
## Optional layout width override (<= 0 reads viewport width); used by tests and layout checks.
var layout_w: float = 0.0
## Reduced motion flag (also checks DisplayServer.accessibility_should_reduce_animation() == 1).
var reduced_motion: bool = false
## Red-green colourblind mode flag (PlayerSettings.colourblind == "red_green").
var colourblind: bool = false
## Optional injectable OS reduced-motion probe returning tri-state int (-1 unsupported, 0 off, 1 on).
var os_reduce_animation_probe: Callable = Callable()
## Rolling transition telemetry log ({name, reduced_motion, requested_ms, applied_ms, flashes_per_sec}).
var last_motion_log: Array = []

# Ephemeral UI-only configuration state (zero gameplay state owned; ADR-0006).
var tab_idx: int = TAB_FORGE
var sub_mode: String = SUB_TIER_RAISE
var selected_base_id: String = ""
var selected_blueprint_id: String = ""
var selected_artifact_id: String = ""
var selected_natal_id: String = ""
var tier: int = 0
var forge_bound_mode: bool = false   # false = Unbound Tradeable (default), true = Personal Soul-Imprint
var use_commission: bool = false
var selected_mats: Dictionary = {}   # item_id -> qty_take: int
var locked_affix_id: String = ""
var tie_break_elem: String = ""
var variant_elem: String = ""
var role_filter: String = "all"
var bp_grade_filter: int = 0         # 0 = all, 1..3 = blueprint grade
var show_unknown_codex: bool = false
var search_text: String = ""
var return_to: String = "map"
var inspect_mode: bool = false

var _preview: Dictionary = {}
var _armed_confirm: Dictionary = {}  # {action, args, text, focus_cancel}
var _result_card: Dictionary = {}    # R6 overlay payload (empty when hidden)
var _busy_job: bool = false
var _busy_started_msec: int = 0
var _last_action_verb: String = ""
var _last_action_tab: int = TAB_FORGE
var _stepper_live_timer: Timer = null
var _pending_polite_text: String = ""
var _refusal_timer: Timer = null
var _toast_timer: Timer = null

# Persistent shell nodes built inside RefiningWindow.
var _workbench_root: Control = null
var _r1_tabs: HFlowContainer = null
var _r2_header: PanelContainer = null
var _r3_scroll: ScrollContainer = null
var _r3_col: VBoxContainer = null
var _r4_scroll: ScrollContainer = null
var _r4_col: VBoxContainer = null
var _r5_bar: PanelContainer = null
var _r6_overlay: Control = null
var _search_edit: LineEdit = null
var _live_polite := Label.new()
var _live_assertive := Label.new()
var _refusal_strip: PanelContainer = null
var _refusal_label: Label = null
var _toast_strip: PanelContainer = null
var _toast_label: Label = null
var _busy_label: Label = null

# Fast preview-update caches (avoid rebuilding R3 on stepper clicks -> <= 16 ms budget).
var _mat_qty_labels: Dictionary = {}   # item_id -> Label
var _v_struct_summary: Label = null
var _v_cat_summary: Label = null
var _mode_unbound_btn: Button = null
var _mode_personal_btn: Button = null
var _savings_lbl: Label = null
var _r3_headings: Array = []
var _r4_headings: Array = []
var _zone_stops: Array = []
var _crit_pulse_tween: Tween = null
var _enter_tween: Tween = null
var _exit_tween: Tween = null
var _bar_tween: Tween = null
var _confirm_tween: Tween = null
var _r6_enter_tween: Tween = null
var _refusal_tween: Tween = null
var _toast_tween: Tween = null
var _prev_p_refine: float = -1.0
var _prev_grade_probs: Array = []


func _init() -> void:
	super._init()
	# Replace default single-column body scroll & separators with RefiningWindow's R3/R4/R5/R6 workbench area.
	body_area().visible = false
	if body_area().get_parent() != null:
		body_area().get_parent().visible = false
	bar.visible = false
	for ch in get_children():
		if ch is HSeparator:
			(ch as Control).visible = false

	_workbench_root = Control.new()
	_workbench_root.name = "WorkbenchRoot"
	_workbench_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workbench_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_workbench_root)

	# Keep AccessKit live labels inside _workbench_root (plain Control, not VBoxContainer) so they occupy 0 layout height.
	_live_polite.name = "AccessKitPolite"
	_live_polite.accessibility_live = AccessibilityServer.LIVE_POLITE
	_live_polite.custom_minimum_size = Vector2.ZERO
	_live_polite.size = Vector2.ZERO
	_live_polite.modulate.a = 0.0
	_live_polite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_assertive.name = "AccessKitAssertive"
	_live_assertive.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_live_assertive.custom_minimum_size = Vector2.ZERO
	_live_assertive.size = Vector2.ZERO
	_live_assertive.modulate.a = 0.0
	_live_assertive.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_workbench_root.add_child(_live_polite)
	_workbench_root.add_child(_live_assertive)

	_stepper_live_timer = Timer.new()
	_stepper_live_timer.one_shot = true
	_stepper_live_timer.wait_time = 0.2
	_stepper_live_timer.timeout.connect(_flush_polite_announcement)
	add_child(_stepper_live_timer)

	_refusal_timer = Timer.new()
	_refusal_timer.one_shot = true
	_refusal_timer.wait_time = 2.0
	_refusal_timer.timeout.connect(_fade_out_refusal)
	add_child(_refusal_timer)

	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.wait_time = 3.0
	_toast_timer.timeout.connect(_fade_out_toast)
	add_child(_toast_timer)


func _ready() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	_kill_all_motion_tweens()


## Clears cross-session workbench widgets, timers, tweens, overlays, and selection state on Load / New Game.
func reset_session() -> void:
	if _stepper_live_timer != null and is_instance_valid(_stepper_live_timer):
		_stepper_live_timer.stop()
	if _refusal_timer != null and is_instance_valid(_refusal_timer):
		_refusal_timer.stop()
	if _toast_timer != null and is_instance_valid(_toast_timer):
		_toast_timer.stop()
	_kill_all_motion_tweens()
	if _r6_overlay != null and is_instance_valid(_r6_overlay):
		if _r6_overlay.get_parent() != null:
			_r6_overlay.get_parent().remove_child(_r6_overlay)
		_r6_overlay.queue_free()
	_r6_overlay = null
	if _workbench_root != null and is_instance_valid(_workbench_root):
		for ch in _workbench_root.get_children():
			if ch != _live_polite and ch != _live_assertive:
				_workbench_root.remove_child(ch)
				ch.queue_free()
		_workbench_root.modulate = Color.WHITE
		_workbench_root.offset_transform_enabled = false
		_workbench_root.offset_transform_position = Vector2.ZERO
	if is_instance_valid(_live_polite):
		_live_polite.text = ""
	if is_instance_valid(_live_assertive):
		_live_assertive.text = ""
	_r1_tabs = null
	_r2_header = null
	_r3_scroll = null
	_r3_col = null
	_r4_scroll = null
	_r4_col = null
	_r5_bar = null
	_search_edit = null
	_refusal_strip = null
	_refusal_label = null
	_toast_strip = null
	_toast_label = null
	_busy_label = null
	_mat_qty_labels.clear()
	_v_struct_summary = null
	_v_cat_summary = null
	_mode_unbound_btn = null
	_mode_personal_btn = null
	_savings_lbl = null
	_r3_headings.clear()
	_r4_headings.clear()
	_zone_stops.clear()
	tab_idx = TAB_FORGE
	sub_mode = SUB_TIER_RAISE
	selected_base_id = ""
	selected_blueprint_id = ""
	selected_artifact_id = ""
	selected_natal_id = ""
	tier = 0
	forge_bound_mode = false
	use_commission = false
	selected_mats.clear()
	locked_affix_id = ""
	tie_break_elem = ""
	variant_elem = ""
	role_filter = "all"
	bp_grade_filter = 0
	show_unknown_codex = false
	search_text = ""
	return_to = "map"
	inspect_mode = false
	_preview.clear()
	_armed_confirm.clear()
	_result_card.clear()
	_busy_job = false
	_busy_started_msec = 0
	_last_action_verb = ""
	_last_action_tab = TAB_FORGE
	_pending_polite_text = ""
	_prev_p_refine = -1.0
	_prev_grade_probs.clear()
	last_motion_log.clear()
	super.reset_session()


func _process(_delta: float) -> void:
	if _busy_job and _busy_label != null and is_instance_valid(_busy_label):
		if Time.get_ticks_msec() - _busy_started_msec >= 300:
			_busy_label.text = _t("ui.refining.resolving_season")


## Window kind identifier for FullScreenHost routing (`"refining"`).
func kind() -> String:
	return "refining"


## Localized title for the Artifact Refining workbench screen.
func window_title(_v: Dictionary) -> String:
	return _t("ui.refining.window_title")


func _tab_label(idx: int, comp: bool = false) -> String:
	match idx:
		TAB_FORGE:
			return _t("ui.refining.tab.forge_short") if comp else _t("ui.refining.tab.forge")
		TAB_BLUEPRINTS:
			return _t("ui.refining.tab.blueprints_short") if comp else _t("ui.refining.tab.blueprints")
		TAB_UPGRADE:
			return _t("ui.refining.tab.upgrade_short") if comp else _t("ui.refining.tab.upgrade")
		TAB_NATAL:
			return _t("ui.refining.tab.natal")
	return ""


func _role_chip_label(rk: String) -> String:
	match rk:
		"all": return _t("ui.refining.role.all")
		"weapon": return _t("ui.refining.role.weapon")
		"body_gear": return _t("ui.refining.role.armour")
		"ward_gear": return _t("ui.refining.role.ward_gear")
		"jewellery": return _t("ui.refining.role.jewellery")
		"utility": return _t("ui.refining.role.utility")
	return rk.capitalize()


func _sub_mode_label(sk: String) -> String:
	match sk:
		SUB_TIER_RAISE: return _t("ui.refining.sub.tier_raise")
		SUB_TEMPER_A: return _t("ui.refining.sub.temper_a")
		SUB_TEMPER_B: return _t("ui.refining.sub.temper_b")
	return _t("ui.refining.sub.default")


func _grade_word(g_idx: int) -> String:
	match clampi(g_idx, 0, 4):
		0: return _t("ui.refining.grade.ha")
		1: return _t("ui.refining.grade.trung")
		2: return _t("ui.refining.grade.thuong")
		3: return _t("ui.refining.grade.cuc")
		4: return _t("ui.refining.grade.tuyet")
	return _t("ui.refining.grade.ha")


func _rarity_word(rar: int) -> String:
	match clampi(rar, 1, 6):
		1: return _t("ui.refining.rarity.r1")
		2: return _t("ui.refining.rarity.r2")
		3: return _t("ui.refining.rarity.r3")
		4: return _t("ui.refining.rarity.r4")
		5: return _t("ui.refining.rarity.r5")
		6: return _t("ui.refining.rarity.r6")
	return _t("ui.refining.rarity.r1")


func _elem_label(elem_id: String) -> String:
	match elem_id:
		"kim": return _t("ui.refining.elem.kim")
		"moc": return _t("ui.refining.elem.moc")
		"thuy": return _t("ui.refining.elem.thuy")
		"hoa": return _t("ui.refining.elem.hoa")
		"tho": return _t("ui.refining.elem.tho")
		"loi": return _t("ui.refining.elem.loi")
		"bang": return _t("ui.refining.elem.bang")
		"phong": return _t("ui.refining.elem.phong")
	return _t_dyn(elem_id)


func _slot_label(slot_id: String) -> String:
	match slot_id:
		"weapon": return _t("ui.item_card.slot.weapon")
		"body_gear": return _t("ui.item_card.slot.body_gear")
		"ward_gear": return _t("ui.item_card.slot.ward_gear")
		"accessory", "ring": return _t("ui.item_card.slot.accessory")
		"necklace": return _t("ui.item_card.slot.necklace")
		"extra", "extra_1", "extra_2": return _t("ui.item_card.slot.extra")
	return _t_dyn(slot_id)


## Preferred full-screen parchment column width in layout pixels (`1440`).
func column_width() -> int:
	return 1440


## Returns the destination ("map" or "abode") requested when this screen was opened.
func return_to_target() -> String:
	return return_to


## True when Layout Width < 1500 px (1280x720 @ 100% or 1920x1080 @ 150% scale).
func is_compact_layout() -> bool:
	if compact:
		return true
	var vw: float = layout_w
	if vw <= 0.0 and is_inside_tree():
		vw = get_viewport_rect().size.x
	return vw > 0.0 and vw < 1500.0


## True when Reduced Motion is active via settings OR Godot 4.7.1 OS tri-state accessibility query (strict == 1).
func is_reduced_motion() -> bool:
	if reduced_motion:
		return true
	var os_state: int = int(os_reduce_animation_probe.call()) if os_reduce_animation_probe.is_valid() else DisplayServer.accessibility_should_reduce_animation()
	return os_state == 1


## Central motion duration resolver (Art Bible §7.15 & refining-window.md Section 10).
## Returns 0.0 when Reduced Motion is active; otherwise returns [param normal_sec].
func motion_duration(normal_sec: float) -> float:
	return 0.0 if is_reduced_motion() else maxf(0.0, normal_sec)


## Toggles red-green colourblind mode (PlayerSettings.colourblind == "red_green") and re-renders in place.
func set_colourblind(on: bool) -> void:
	if colourblind == on:
		return
	colourblind = on
	if not view.is_empty():
		_build()


## True when red-green colourblind swap palette is active.
func is_colourblind() -> bool:
	return colourblind


## Applies both reduced-motion and red-green colourblind accessibility flags atomically.
func set_accessibility(rm: bool, cb: bool) -> void:
	reduced_motion = rm
	var cb_changed: bool = (colourblind != cb)
	colourblind = cb
	if cb_changed and not view.is_empty():
		_build()


## Syncs accessibility flags from a [PlayerSettings] store (colourblind == "red_green", reduced_motion).
func apply_player_settings(settings: PlayerSettings) -> void:
	if settings == null:
		return
	set_accessibility(bool(settings.value("reduced_motion")), str(settings.value("colourblind")) == "red_green")


func _good_ink() -> Color:
	return RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER


func _bad_ink() -> Color:
	return RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_BAD_PAPER


func _good_bg() -> Color:
	return RosewoodTheme.SEMANTIC_GOOD_BG_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_BG


func _grade_paper_color(idx: int) -> Color:
	return RosewoodTheme.rarity_color_paper(idx, colourblind)


func _grade_bar_color(idx: int) -> Color:
	return RosewoodTheme.rarity_bar_color(idx, colourblind)


func _record_motion(transition_name: String, requested_sec: float, applied_sec: float, flashes_per_sec: float = 0.0) -> void:
	last_motion_log.append({
		"name": transition_name,
		"reduced_motion": is_reduced_motion(),
		"requested_ms": int(roundf(requested_sec * 1000.0)),
		"applied_ms": int(roundf(applied_sec * 1000.0)),
		"flashes_per_sec": flashes_per_sec,
	})
	if last_motion_log.size() > 32:
		last_motion_log.pop_front()


func _kill_tween(t: Tween) -> void:
	if t != null and t.is_valid():
		t.kill()


func _kill_all_motion_tweens() -> void:
	_kill_tween(_crit_pulse_tween)
	_crit_pulse_tween = null
	_kill_tween(_enter_tween)
	_enter_tween = null
	_kill_tween(_exit_tween)
	_exit_tween = null
	_kill_tween(_bar_tween)
	_bar_tween = null
	_kill_tween(_confirm_tween)
	_confirm_tween = null
	_kill_tween(_r6_enter_tween)
	_r6_enter_tween = null
	_kill_tween(_refusal_tween)
	_refusal_tween = null
	_kill_tween(_toast_tween)
	_toast_tween = null


## Plays Screen Enter transition (120 ms fade in + 2 px container-safe offset_transform settle; 0 ms in Reduced Motion).
func play_screen_enter() -> void:
	_kill_tween(_enter_tween)
	_enter_tween = null
	var dur: float = motion_duration(MOTION_ENTER_SEC)
	_record_motion("screen_enter", MOTION_ENTER_SEC, dur, 0.0)
	if _workbench_root == null or not is_instance_valid(_workbench_root):
		return
	if dur <= 0.0 or not is_inside_tree():
		_workbench_root.modulate.a = 1.0
		_workbench_root.offset_transform_enabled = false
		_workbench_root.offset_transform_position = Vector2.ZERO
		return
	_workbench_root.modulate.a = 0.0
	_workbench_root.offset_transform_enabled = true
	_workbench_root.offset_transform_position = Vector2(0.0, 2.0)
	_enter_tween = create_tween()
	_enter_tween.set_parallel(true)
	_enter_tween.tween_property(_workbench_root, "modulate:a", 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_enter_tween.tween_property(_workbench_root, "offset_transform_position", Vector2.ZERO, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_enter_tween.chain().tween_callback(func():
		if is_instance_valid(_workbench_root):
			_workbench_root.offset_transform_enabled = false)


## Plays Screen Exit transition (80 ms fade out; 0 ms instant hide in Reduced Motion).
func play_screen_exit() -> void:
	_kill_tween(_exit_tween)
	_exit_tween = null
	var dur: float = motion_duration(MOTION_EXIT_SEC)
	_record_motion("screen_exit", MOTION_EXIT_SEC, dur, 0.0)
	if _workbench_root == null or not is_instance_valid(_workbench_root):
		return
	if dur <= 0.0 or not is_inside_tree():
		_workbench_root.modulate.a = 1.0
		return
	_exit_tween = create_tween()
	_exit_tween.tween_property(_workbench_root, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_exit_tween.tween_callback(func():
		if is_instance_valid(_workbench_root):
			_workbench_root.modulate.a = 1.0)


## Godot 4.7.1 IME-safe text input check (delegates to InputGuards; ADR-0010 Probe #4).
static func is_text_input_active(owner_ctl: Control) -> bool:
	return InputGuards.is_control_text_input(owner_ctl)


## Shared outbound item guard for InventoryWindow, CharacterWindow (NPC Give/Sell), and future MarketWindow
## (Sell / Pawn / Barter / Consign) — AC-3(e) & design/ux/refining-window.md Section 5.5.
static func check_outbound_item_guard(
	item: Dictionary,
	natal_item_id: String,
	natal_seasons: int,
	natal_bonus_pct: float,
	channel: String,
	loc_override: Loc = null
) -> Dictionary:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var ch: String = channel.strip_edges().to_lower()
	var is_bound: bool = bool(item.get("bound", false))
	if is_bound and ch in ["sell", "pawn", "barter", "consign", "give"]:
		return {
			"blocked": true,
			"needs_confirm": false,
			"reason": BOUND_REFUSAL_TEXT,
			"confirm_text": "",
			"focus_cancel": false,
		}
	var iid: String = str(item.get("id", item.get("item_id", "")))
	if natal_item_id != "" and iid == natal_item_id:
		var nm: String = str(item.get("name", iid))
		var tenure: String = format_natal_tenure(natal_seasons, loc)
		return {
			"blocked": false,
			"needs_confirm": true,
			"reason": "",
			"confirm_text": loc.t("ui.refining.outbound_natal_confirm", {"name": nm, "tenure": tenure, "pct": ("%.1f" % natal_bonus_pct)}),
			"focus_cancel": true,
		}
	return {
		"blocked": false,
		"needs_confirm": false,
		"reason": "",
		"confirm_text": "",
		"focus_cancel": false,
	}


## Formats [param seasons] into "X years, Y seasons" (canonical Natal tenure display, pluralized via Loc.tn).
static func format_natal_tenure(seasons: int, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var s: int = maxi(0, seasons)
	var yrs: int = int(s / 4)
	var rem: int = s % 4
	var y_part: String = loc.tn("ui.refining.natal_years", "ui.refining.natal_years.plural", yrs, {"n": yrs})
	var s_part: String = loc.tn("ui.refining.natal_seasons", "ui.refining.natal_seasons.plural", rem, {"n": rem})
	return "%s, %s" % [y_part, s_part]


## Formats a structured [Breakdown.to_dict] steps array into clean display lines routed through
## [GameWindow.structured_breakdown_tip] and [LocaleFormat] (ADR-0013, ADR-0005).
static func format_breakdown_steps(bd_dict: Dictionary, loc_override: Loc = null) -> Array:
	var tip: Dictionary = GameWindow.structured_breakdown_tip("", bd_dict, "", loc_override)
	return Array(tip.get("lines", []))


static func _fmt_int(v: int, loc_override: Loc = null) -> String:
	return HudReadouts.stones_text(float(v), loc_override)


static func _personal_savings_text(sav: int, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if sav > 0:
		return loc.t("ui.refining.personal_savings_lt", {"lt": _fmt_int(sav)})
	return loc.t("ui.refining.personal_savings_no_diff")


## Builds an Art Bible §7.5 element chip strictly backed by near-black #0B0D10 with near-white emblem core + ink label.
static func make_element_chip(elem_id: String, show_word: bool = true, extra_text: String = "", cb: bool = false, loc_override: Loc = null) -> HBoxContainer:
	return RosewoodTheme.make_element_chip(elem_id, show_word, extra_text, cb, loc_override)


func _make_elem_chip(elem_id: String, show_word: bool = true, extra_text: String = "") -> HBoxContainer:
	return RosewoodTheme.make_element_chip(elem_id, show_word, extra_text, colourblind, _loc())


## Applies a deep-link directive string ("tab:2|item:it_1|return:abode").
func apply_deeplink(spec: String) -> void:
	if spec == "":
		return
	var target_item: String = ""
	for part in spec.split("|", false):
		var kv: PackedStringArray = part.split(":", false, 1)
		if kv.size() < 2:
			continue
		var k: String = kv[0].strip_edges().to_lower()
		var val: String = kv[1].strip_edges()
		match k:
			"tab":
				tab_idx = clampi(int(val), TAB_FORGE, TAB_NATAL)
			"item":
				target_item = val
			"return":
				return_to = val if val != "" else "map"
			"sub":
				if val in [SUB_TIER_RAISE, SUB_TEMPER_A, SUB_TEMPER_B]:
					sub_mode = val
	if target_item != "":
		if tab_idx == TAB_UPGRADE:
			selected_artifact_id = target_item
			_auto_select_upgrade_submode(target_item)
		elif tab_idx == TAB_NATAL:
			selected_natal_id = target_item


func _auto_select_upgrade_submode(item_id: String) -> void:
	var art: Dictionary = _find_artifact(item_id)
	if art.is_empty():
		return
	if bool(art.get("can_tier_raise", false)):
		sub_mode = SUB_TIER_RAISE
	elif bool(art.get("can_temper_a", false)):
		sub_mode = SUB_TEMPER_A
	elif bool(art.get("can_temper_b", false)):
		sub_mode = SUB_TEMPER_B
	else:
		sub_mode = SUB_TIER_RAISE


## True while an inline Confirm in place prompt is armed in R5.
func is_confirm_armed() -> bool:
	return not _armed_confirm.is_empty()


## True while the R6 Post-Attempt Result Card overlay is open.
func is_result_card_open() -> bool:
	return not _result_card.is_empty()


## True while an off-thread BackgroundCall refining job is running.
func is_busy() -> bool:
	return _busy_job


## Sets off-thread job busy state (called by MapScreen before/after BackgroundCall; never touches TooltipLayer.busy).
func set_busy(busy: bool) -> void:
	_busy_job = busy
	if busy:
		_busy_started_msec = Time.get_ticks_msec()
		_armed_confirm = {}
		_announce_polite("Refining in progress, 1 season.")
	_refresh_commit_bar()
	if _r3_col != null and is_instance_valid(_r3_col):
		_r3_col.modulate = Color(1, 1, 1, 0.6) if busy else Color(1, 1, 1, 1)
	if _r4_col != null and is_instance_valid(_r4_col):
		_r4_col.modulate = Color(1, 1, 1, 0.6) if busy else Color(1, 1, 1, 1)


## Shows the R6 Post-Attempt Result Card after a 1-season BackgroundCall resolves.
func show_attempt_result(result: Dictionary) -> void:
	_busy_job = false
	_armed_confirm = {}
	if result.is_empty() or (not bool(result.get("ok", false)) and str(result.get("outcome_kind", "")) == ""):
		var err_lines: Array = Array(result.get("lines", []))
		var msg: String = str(err_lines[0]) if not err_lines.is_empty() else "Action failed to resolve — no state assumed."
		_show_refusal(msg)
		_refresh_commit_bar()
		return
	_result_card = result.duplicate(true)
	var fallback_tab: int = _last_action_tab if _last_action_verb != "" else tab_idx
	_result_card["tab_idx"] = int(result.get("tab_idx", fallback_tab))
	_result_card["action_verb"] = str(result.get("action_verb", _last_action_verb))
	_build_r6_overlay()
	_announce_r6_outcome(_result_card)


## Dismisses R6 Result Card back to the workbench on the same tab with refreshed preview.
func dismiss_result_card() -> void:
	if _result_card.is_empty():
		return
	_result_card = {}
	if _crit_pulse_tween != null and _crit_pulse_tween.is_valid():
		_crit_pulse_tween.kill()
		_crit_pulse_tween = null
	_kill_tween(_r6_enter_tween)
	_r6_enter_tween = null
	if _r6_overlay != null and is_instance_valid(_r6_overlay):
		if _r6_overlay.get_parent() != null:
			_r6_overlay.get_parent().remove_child(_r6_overlay)
		_r6_overlay.queue_free()
		_r6_overlay = null
	_update_preview_only()
	var ff: Control = first_focus()
	if ff != null:
		focus_later(ff)


## Single-layer Esc / Gamepad B unwind (ADR-0005 / refining-window.md Section 3).
## Persistent inline Tie-Break and Variant radios are NOT on the Esc stack.
func cancel_inline() -> bool:
	if _busy_job:
		return true   # never exit mid-job
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var act: String = EscRouter.pick({
		"tooltip_first": true,
		"text_input_active": is_text_input_active(owner_ctl),
		"confirm_armed": is_confirm_armed(),
		"result_card_open": is_result_card_open(),
	})
	match act:
		"text_blur":
			if owner_ctl != null:
				owner_ctl.release_focus()
			return true
		"confirm":
			_disarm_confirm()
			return true
		"result_card":
			dismiss_result_card()
			return true
	return false


## Handles full Esc unwind when caller supplies tooltip state (used by MapScreen & unit tests).
func handle_escape_with_tooltips(tooltip_open: bool, tooltip_focused: bool) -> String:
	if _busy_job:
		return "busy"
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var pick: String = EscRouter.pick({
		"tooltip_first": true,
		"focus": "tooltip" if tooltip_focused else "",
		"text_input_active": is_text_input_active(owner_ctl),
		"tooltip_open": tooltip_open,
		"confirm_armed": is_confirm_armed(),
		"result_card_open": is_result_card_open(),
	})
	match pick:
		"text_blur":
			if owner_ctl != null:
				owner_ctl.release_focus()
		"confirm":
			_disarm_confirm()
		"result_card":
			dismiss_result_card()
		"exit":
			play_screen_exit()
			back_requested.emit(return_to)
	return pick


## Switches active workbench tab (0..3) and refreshes R3/R4/R5.
func select_tab(idx: int) -> void:
	if _busy_job:
		return
	var next_t: int = clampi(idx, TAB_FORGE, TAB_NATAL)
	if next_t == tab_idx and _r3_col != null:
		return
	tab_idx = next_t
	_armed_confirm = {}
	selected_mats.clear()
	locked_affix_id = ""
	tie_break_elem = ""
	variant_elem = ""
	_ensure_defaults()
	_rebuild_workbench()
	_announce_polite(_t("ui.refining.announce.tab_selected", {"tab": _tab_label(tab_idx, false)}))


## Switches Tab 3 sub-mode ("tier_raise" | "temper_a" | "temper_b").
func select_sub_mode(mode: String) -> void:
	if _busy_job or not (mode in [SUB_TIER_RAISE, SUB_TEMPER_A, SUB_TEMPER_B]):
		return
	sub_mode = mode
	_armed_confirm = {}
	selected_mats.clear()
	locked_affix_id = ""
	if sub_mode != SUB_TIER_RAISE:
		use_commission = false
	_ensure_defaults()
	_rebuild_workbench()
	_announce_polite(_t("ui.refining.announce.tab_selected", {"tab": _sub_mode_title()}))


## Returns the pure configuration dictionary passed to [member preview_reader] / [member autofill_reader].
func current_cfg() -> Dictionary:
	var op: String = _current_op()
	var mats_arr: Array = []
	var keys: Array = selected_mats.keys()
	keys.sort()
	for iid in keys:
		var q: int = int(selected_mats[iid])
		if q > 0:
			mats_arr.append({"item_id": str(iid), "qty": q})
	var cfg := {
		"op": op,
		"tier": tier,
		"mats": mats_arr,
	}
	match tab_idx:
		TAB_FORGE:
			cfg["base_id"] = selected_base_id
			cfg["bound"] = forge_bound_mode
			if tie_break_elem != "":
				cfg["tie_break_elem"] = tie_break_elem
			if variant_elem != "":
				cfg["variant_elem"] = variant_elem
		TAB_BLUEPRINTS:
			cfg["named_id"] = selected_blueprint_id
		TAB_UPGRADE:
			cfg["item_id"] = selected_artifact_id
			if sub_mode == SUB_TEMPER_A and locked_affix_id != "":
				cfg["lock_affix_id"] = locked_affix_id
		TAB_NATAL:
			cfg["item_id"] = selected_natal_id
	return cfg


## Returns the latest pure-peek preview dictionary (read-only snapshot for tests).
func current_preview() -> Dictionary:
	return _preview.duplicate(true)


## Runs deterministic minimal-overshoot Auto-Fill (Gamepad X / button) with zero state mutation.
func run_autofill() -> void:
	if _busy_job or tab_idx == TAB_NATAL:
		return
	if not autofill_reader.is_valid():
		_show_refusal(_t("ui.refining.refusal.autofill_fixture"))
		return
	var cfg: Dictionary = current_cfg()
	cfg.erase("mats")
	var res: Dictionary = autofill_reader.call(cfg)
	selected_mats.clear()
	for raw_m in Array(res.get("mats", [])):
		if raw_m is Dictionary:
			var md: Dictionary = raw_m as Dictionary
			var iid: String = str(md.get("item_id", md.get("id", "")))
			var q: int = int(md.get("qty", md.get("take", 0)))
			if iid != "" and q > 0:
				selected_mats[iid] = q
	_armed_confirm = {}
	_update_preview_only()
	if not bool(res.get("ok", false)) and str(res.get("missing", "")) != "":
		_show_refusal(str(res.get("missing", "")))


## Clears all selected materials and updates preview in place (<= 16 ms).
func clear_materials() -> void:
	if _busy_job:
		return
	selected_mats.clear()
	_armed_confirm = {}
	_update_preview_only()


## Steps material [param item_id] quantity by [param delta] (or sets exact qty when [param exact] >= 0), clamped to [0, owned].
func step_material(item_id: String, delta: int, exact: int = -1) -> void:
	if _busy_job:
		return
	var m: Dictionary = _find_material(item_id)
	if m.is_empty():
		return
	var owned: int = maxi(0, int(m.get("qty", 0)))
	var cur: int = int(selected_mats.get(item_id, 0))
	var next_q: int = clampi(exact if exact >= 0 else (cur + delta), 0, owned)
	if next_q <= 0:
		selected_mats.erase(item_id)
	else:
		selected_mats[item_id] = next_q
	_armed_confirm = {}
	_update_preview_only()
	_queue_stepper_announcement()


## Renders the Artifact Refining workbench from [param v], applying any requested deep-link tab or item.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	if v.has("_deeplink"):
		apply_deeplink(str(v.get("_deeplink", "")))
	if section != "":
		apply_deeplink(section)
	view = v
	locked = is_locked
	_armed_confirm = {}
	_prev_p_refine = -1.0
	_prev_grade_probs.clear()
	_ensure_defaults()
	super.show_view(v, "", is_locked)
	play_screen_enter()
	var ctx: Dictionary = Dictionary(v.get("context", {}))
	var locks_d: Dictionary = Dictionary(v.get("locks", {}))
	var focus_pct: int = int(roundf(float(locks_d.get("focus_yield_share", 1.0)) * 100.0))
	_announce_polite(_t("ui.refining.announce.opened", {
		"tab": _tab_label(clampi(tab_idx, 0, 3), false),
		"place": str(ctx.get("place_name", "")),
		"focus": focus_pct,
	}))


## Refreshes localized refining tabs, tooltips, and workbench panels in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		super.show_view(view, "", locked)
	else:
		super.refresh_locale()


## Returns the initial focus control (R6 result back button, R3 column primary, or default).
func first_focus() -> Control:
	if is_result_card_open() and _r6_overlay != null:
		var bk: Control = _r6_overlay.find_child("R6BackBtn", true, false) as Control
		if bk != null:
			return bk
	if _r3_col != null:
		for btn in _r3_col.find_children("*", "Button", true, false):
			var b := btn as Button
			if b.visible and not b.disabled:
				return b
	if _r1_tabs != null and _r1_tabs.get_child_count() > 0:
		return _r1_tabs.get_child(clampi(tab_idx, 0, _r1_tabs.get_child_count() - 1)) as Control
	return null


func _build() -> void:
	_ensure_defaults()
	_build_r1_and_r2()
	_rebuild_workbench()
	if is_result_card_open():
		_build_r6_overlay()


# --- Defaults & Lookups ---------------------------------------------------------------------------------------

func _current_op() -> String:
	match tab_idx:
		TAB_FORGE:
			return "custom"
		TAB_BLUEPRINTS:
			return "named"
		TAB_UPGRADE:
			if sub_mode == SUB_TIER_RAISE:
				return "commission" if use_commission else "tier_raise"
			return sub_mode
		TAB_NATAL:
			return "attune_natal"
	return "custom"


func _max_tier() -> int:
	var v_max: Variant = view.get("max_realm", null)
	if v_max != null:
		return maxi(0, int(v_max))
	var v_cnt: Variant = view.get("realm_count", null)
	if v_cnt != null and int(v_cnt) > 0:
		return int(v_cnt) - 1
	var crafter: Dictionary = Dictionary(view.get("crafter", {}))
	return maxi(4, int(crafter.get("realm_index", 0)))


func _ensure_defaults() -> void:
	var crafter: Dictionary = Dictionary(view.get("crafter", {}))
	var tier_cap: int = _max_tier()
	var max_realm: int = clampi(int(crafter.get("realm_index", 0)), 0, tier_cap)
	if selected_base_id == "" or _find_base(selected_base_id).is_empty():
		var bases: Array = Array(view.get("bases", []))
		if not bases.is_empty():
			selected_base_id = str((bases[0] as Dictionary).get("id", ""))
			tier = max_realm
	tier = clampi(tier, 0, tier_cap)
	if selected_blueprint_id == "" or _find_blueprint(selected_blueprint_id).is_empty():
		var bps: Array = Array(view.get("blueprints", []))
		var picked_bp: String = ""
		for raw_bp in bps:
			if raw_bp is Dictionary and bool((raw_bp as Dictionary).get("known", false)):
				picked_bp = str((raw_bp as Dictionary).get("id", ""))
				break
		if picked_bp == "" and not bps.is_empty():
			picked_bp = str((bps[0] as Dictionary).get("id", ""))
		selected_blueprint_id = picked_bp
	if selected_artifact_id == "" or _find_artifact(selected_artifact_id).is_empty():
		var arts: Array = Array(view.get("artifacts", []))
		var picked_a: String = ""
		for raw_a in arts:
			if raw_a is Dictionary and _is_artifact_eligible_for_submode(raw_a as Dictionary):
				picked_a = str((raw_a as Dictionary).get("item_id", ""))
				break
		if picked_a == "" and not arts.is_empty():
			picked_a = str((arts[0] as Dictionary).get("item_id", ""))
		selected_artifact_id = picked_a
	if selected_natal_id == "" or _find_artifact(selected_natal_id).is_empty():
		var arts2: Array = Array(view.get("artifacts", []))
		var picked_n: String = ""
		for raw_n in arts2:
			if raw_n is Dictionary and bool((raw_n as Dictionary).get("can_attune_natal", false)):
				picked_n = str((raw_n as Dictionary).get("item_id", ""))
				break
		if picked_n == "":
			for raw_n2 in arts2:
				if raw_n2 is Dictionary and bool((raw_n2 as Dictionary).get("equipped", false)):
					picked_n = str((raw_n2 as Dictionary).get("item_id", ""))
					break
		selected_natal_id = picked_n
	# Prune selected_mats for stacks no longer owned or shrunk
	var mat_ids: Dictionary = {}
	for raw_m in Array(view.get("materials", [])):
		if raw_m is Dictionary:
			mat_ids[str((raw_m as Dictionary).get("item_id", ""))] = int((raw_m as Dictionary).get("qty", 0))
	for k in selected_mats.keys():
		if not mat_ids.has(k) or int(mat_ids[k]) <= 0:
			selected_mats.erase(k)
		else:
			selected_mats[k] = mini(int(selected_mats[k]), int(mat_ids[k]))
	# Disable commission toggle if seat no longer allows commission
	var seat: Dictionary = Dictionary(view.get("seat", {}))
	if not bool(seat.get("commission_allowed", false)):
		use_commission = false


func _find_base(bid: String) -> Dictionary:
	for b in Array(view.get("bases", [])):
		if b is Dictionary and str((b as Dictionary).get("id", "")) == bid:
			return b as Dictionary
	return {}


func _find_blueprint(nid: String) -> Dictionary:
	for bp in Array(view.get("blueprints", [])):
		if bp is Dictionary and str((bp as Dictionary).get("id", "")) == nid:
			return bp as Dictionary
	return {}


func _find_artifact(iid: String) -> Dictionary:
	for a in Array(view.get("artifacts", [])):
		if a is Dictionary and str((a as Dictionary).get("item_id", "")) == iid:
			return a as Dictionary
	return {}


func _find_material(iid: String) -> Dictionary:
	for m in Array(view.get("materials", [])):
		if m is Dictionary and str((m as Dictionary).get("item_id", "")) == iid:
			return m as Dictionary
	return {}


func _is_artifact_eligible_for_submode(a: Dictionary) -> bool:
	match sub_mode:
		SUB_TIER_RAISE:
			return bool(a.get("can_tier_raise", false))
		SUB_TEMPER_A:
			return bool(a.get("can_temper_a", false))
		SUB_TEMPER_B:
			return bool(a.get("can_temper_b", false))
	return false


func _icon_tex(path: String) -> Texture2D:
	var t: Texture2D = Illustrated.tex(path)
	return t if t != null else PlaceholderArt.texture()


func _make_icon_frame(path: String, px: float, rarity: int = 1, missing_tip: bool = true) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.name = "IconFrame"
	var rc: int = clampi(rarity, 1, 6)
	var st: Dictionary = LinkStyle.style_of("item", str(rc), "wood")
	var edge: Color = _grade_bar_color(rc - 1) if colourblind else (st.colour if st.colour is Color else Illustrated.BRASS_DIM)
	var border_px: int = 3 if rc >= 4 else 2   # Godot 4.7 non-feathered rim width compensation
	frame.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#1B120C"), edge, border_px, 2.0, 3))
	frame.custom_minimum_size = Vector2(px, px)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tex: Texture2D = _icon_tex(path)
	var is_ph: bool = PlaceholderArt.is_placeholder(tex)
	var ic := TextureRect.new()
	ic.name = "ItemIcon"
	ic.texture = tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_TILE if is_ph else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(ic)
	if is_ph and missing_tip:
		frame.set_meta(&"placeholder", true)
		TooltipLayer.set_tip(frame, _t("ui.refining.placeholder_missing_icon"))
	return frame


# --- R1 Sticky Tab Bar & R2 Sticky Workshop Context Header ----------------------------------------------------

func _build_r1_and_r2() -> void:
	var comp: bool = is_compact_layout()
	add_theme_constant_override(&"separation", 4 if comp else 6)
	header.add_theme_constant_override(&"separation", 4 if comp else 6)

	# R1 Tab Bar (4 primary tabs)
	var r1_panel := PanelContainer.new()
	r1_panel.name = "R1TabBar"
	r1_panel.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#2A1A12"), Illustrated.BRASS_DIM, 2, 4.0 if comp else 6.0, 3))
	header.add_child(r1_panel)

	_r1_tabs = HFlowContainer.new()
	_r1_tabs.name = "WorkbenchTabs"
	_r1_tabs.add_theme_constant_override(&"h_separation", 6)
	_r1_tabs.add_theme_constant_override(&"v_separation", 4)
	r1_panel.add_child(_r1_tabs)

	for idx in [TAB_FORGE, TAB_BLUEPRINTS, TAB_UPGRADE, TAB_NATAL]:
		var lbl: String = _tab_label(idx, comp)
		var b := Button.new()
		b.name = "Tab_%d" % idx
		b.text = lbl
		b.toggle_mode = true
		b.button_pressed = (tab_idx == idx)
		b.custom_minimum_size = Vector2(0, 36 if comp else 40)
		b.accessibility_name = _t("ui.refining.tab_a11y", {
			"label": lbl,
			"num": idx + 1,
			"selected": (", " + _t("ui.dao_do.selected")) if tab_idx == idx else "",
		})
		_style_tab_button(b, tab_idx == idx)
		_attach_brass_hover(b)
		b.pressed.connect(select_tab.bind(idx))
		TooltipLayer.set_tip(b, {"title": lbl, "summary": _t("ui.refining.switch_tab_tip")})
		_r1_tabs.add_child(b)

	# R2 Sticky Workshop Context Header (NO duplicate spirit-stone counter — Z1 top bar already displays it!)
	_r2_header = PanelContainer.new()
	_r2_header.name = "R2ContextHeader"
	_r2_header.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 2, 6.0 if comp else 8.0, 2))
	header.add_child(_r2_header)

	var ctx: Dictionary = Dictionary(view.get("context", {}))
	var seat: Dictionary = Dictionary(view.get("seat", {}))
	var crafter: Dictionary = Dictionary(view.get("crafter", {}))
	var locks_d: Dictionary = Dictionary(view.get("locks", {}))

	var r2_col := VBoxContainer.new()
	r2_col.add_theme_constant_override(&"separation", 3 if comp else 4)
	_r2_header.add_child(r2_col)

	var row1 := HFlowContainer.new()
	row1.name = "R2Line1"
	row1.add_theme_constant_override(&"h_separation", 12 if not comp else 8)
	row1.add_theme_constant_override(&"v_separation", 3)
	r2_col.add_child(row1)

	# Place & Home Earth-Fire Furnace
	var place_name: String = str(ctx.get("place_name", ""))
	if place_name == "":
		place_name = _t("ui.refining.unknown_place")
	var at_home: bool = bool(ctx.get("at_home", false))
	var f_eff: int = int(ctx.get("furnace_level_eff", 0))
	var f_state: String = str(ctx.get("furnace_state", "none"))
	var f_bon: Dictionary = Dictionary(ctx.get("bonuses", {}))
	var furn_short: String = ""
	var furn_full: String = ""
	if f_state == "active" and f_eff > 0:
		furn_short = _t("ui.refining.furnace.active_short", {
			"lv": f_eff,
			"rs": "%.0f" % float(f_bon.get("rs", 0.0)),
		})
		furn_full = _t("ui.refining.furnace.active_full", {
			"lv": f_eff,
			"rs": "%.0f" % float(f_bon.get("rs", 0.0)),
			"heat": "%.2f" % float(f_bon.get("heat", 0.0)),
			"cut": "%.0f" % (float(f_bon.get("cut_raw", 0.0)) * 100.0),
		})
	elif f_state == "dormant":
		furn_short = _t("ui.refining.furnace.dormant_short")
		furn_full = _t("ui.refining.furnace.dormant_full")
	elif f_state == "away":
		furn_short = _t("ui.refining.furnace.away_short")
		furn_full = _t("ui.refining.furnace.away_full")
	else:
		furn_short = _t("ui.refining.furnace.none_short")
		furn_full = _t("ui.refining.furnace.none_full")

	var place_lbl := Label.new()
	place_lbl.name = "PlaceContextLabel"
	place_lbl.text = "%s%s  ·  %s" % [place_name, (" (%s)" % _t("ui.refining.home_tag")) if at_home else "", furn_short if comp else furn_full]
	place_lbl.focus_mode = Control.FOCUS_ALL
	place_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	place_lbl.add_theme_font_size_override(&"font_size", 16)
	TooltipLayer.set_tip(place_lbl, {"title": place_name, "fact": furn_short, "summary": furn_full})
	row1.add_child(place_lbl)

	# Seat Forge & W4 Closed/Embargoed/Hostile status badge plate
	var forge_lv: int = int(seat.get("forge_level", 0))
	var seat_max_t: int = int(seat.get("seat_max_tier", 0))
	var seat_box := HBoxContainer.new()
	seat_box.name = "SeatForgeContext"
	seat_box.add_theme_constant_override(&"separation", 6)
	seat_box.focus_mode = Control.FOCUS_ALL
	var seat_lbl := Label.new()
	if forge_lv > 0:
		seat_lbl.text = _t("ui.refining.seat_forge.active", {"lv": forge_lv, "tier": seat_max_t})
	else:
		seat_lbl.text = _t("ui.refining.seat_forge.none")
	seat_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	seat_lbl.add_theme_font_size_override(&"font_size", 14 if comp else 16)
	seat_box.add_child(seat_lbl)

	var w4_badge_text: String = _seat_w4_badge_text(seat, _loc())
	if w4_badge_text != "":
		var wb := _make_dark_badge(w4_badge_text, Color("#DB686A"))
		wb.name = "W4SeatBadge"
		seat_box.add_child(wb)
	TooltipLayer.set_tip(seat_box, _seat_forge_tip(seat, _loc()))
	row1.add_child(seat_box)

	var row2 := HFlowContainer.new()
	row2.name = "R2Line2"
	row2.add_theme_constant_override(&"h_separation", 12 if not comp else 8)
	row2.add_theme_constant_override(&"v_separation", 3)
	r2_col.add_child(row2)

	# Khí Đạo Mastery Level + XP Bar
	var lv: int = int(crafter.get("level", 0))
	var max_lv: int = int(crafter.get("max_level", 9))
	var xp: float = float(crafter.get("xp", 0.0))
	var xp_next: float = float(crafter.get("xp_next", 100.0))
	var kd_box := HBoxContainer.new()
	kd_box.name = "KhiDaoMasteryBox"
	kd_box.add_theme_constant_override(&"separation", 6)
	kd_box.focus_mode = Control.FOCUS_ALL
	var kd_lbl := Label.new()
	kd_lbl.text = _t("ui.refining.khidao.level_badge", {"lv": lv, "max": max_lv})
	kd_lbl.theme_type_variation = &"RowLabel"
	kd_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	kd_lbl.add_theme_font_size_override(&"font_size", 16)
	kd_box.add_child(kd_lbl)
	var xp_bar: ProgressBar = Illustrated.gauge(1.0 if xp_next <= 0.0 else (xp / xp_next), Illustrated.GILT, 12.0)
	xp_bar.custom_minimum_size = Vector2(84 if comp else 110, 12)
	kd_box.add_child(xp_bar)
	var xp_txt := Label.new()
	xp_txt.text = _t("ui.refining.khidao.xp_max") if lv >= max_lv else _t("ui.refining.khidao.xp_progress", {"xp": int(xp), "next": int(xp_next)})
	xp_txt.add_theme_color_override(&"font_color", Illustrated.INK)
	xp_txt.add_theme_font_size_override(&"font_size", 14)
	kd_box.add_child(xp_txt)
	TooltipLayer.set_tip(kd_box, {
		"title": _t("ui.refining.khidao.title"),
		"fact": _t("ui.refining.khidao.fact", {"lv": lv, "max": max_lv, "xp_text": xp_txt.text}),
		"summary": _t("ui.refining.khidao.summary", {
			"rs": "%+.1f" % float(crafter.get("rs_total", 0.0)),
			"rgc": "%+.2f" % float(crafter.get("rgc", 0.0)),
		}),
	})
	row2.add_child(kd_box)

	# Kim & Hỏa purity chips (#0B0D10-backed Art Bible §7.5; honours colourblind: "red_green")
	var kim_chip := _make_elem_chip("kim", true, "%d" % int(roundf(float(crafter.get("kim", 0.0)))))
	kim_chip.focus_mode = Control.FOCUS_ALL
	TooltipLayer.set_tip(kim_chip, {"title": _t("ui.refining.purity.kim_title"), "summary": _t("ui.refining.purity.kim_summary")})
	row2.add_child(kim_chip)

	var hoa_chip := _make_elem_chip("hoa", true, "%d" % int(roundf(float(crafter.get("hoa", 0.0)))))
	hoa_chip.focus_mode = Control.FOCUS_ALL
	TooltipLayer.set_tip(hoa_chip, {"title": _t("ui.refining.purity.hoa_title"), "summary": _t("ui.refining.purity.hoa_summary")})
	row2.add_child(hoa_chip)

	# Season Focus Remaining readout
	var focus_share: float = float(locks_d.get("focus_yield_share", 1.0))
	var focus_pct: int = int(roundf(focus_share * 100.0))
	var focus_ok: bool = focus_share >= 0.50 - 1e-6
	var foc_lbl := Label.new()
	foc_lbl.name = "SeasonFocusLabel"
	foc_lbl.focus_mode = Control.FOCUS_ALL
	if focus_ok:
		foc_lbl.text = _t("ui.refining.focus.ok", {"pct": focus_pct})
		foc_lbl.add_theme_color_override(&"font_color", _good_ink())
	else:
		foc_lbl.text = _t("ui.refining.focus.low", {"pct": focus_pct})
		foc_lbl.add_theme_color_override(&"font_color", _bad_ink())
	foc_lbl.add_theme_font_size_override(&"font_size", 14 if comp else 16)
	TooltipLayer.set_tip(foc_lbl, {
		"title": _t("ui.refining.focus.title"),
		"fact": _t("ui.refining.focus.left", {"pct": focus_pct}),
		"summary": _t("ui.refining.focus.summary"),
	})
	row2.add_child(foc_lbl)


# --- Workbench R3 / R4 / R5 Construction ----------------------------------------------------------------------

func _rebuild_workbench() -> void:
	_mat_qty_labels.clear()
	_v_struct_summary = null
	_v_cat_summary = null
	_mode_unbound_btn = null
	_mode_personal_btn = null
	_savings_lbl = null
	_r3_headings.clear()
	_r4_headings.clear()
	_zone_stops.clear()
	_search_edit = null

	# Sync R1 tab visuals if already built
	if _r1_tabs != null:
		for ch in _r1_tabs.get_children():
			if ch is Button and str(ch.name).begins_with("Tab_"):
				var idx: int = int(str(ch.name).trim_prefix("Tab_"))
				(ch as Button).set_pressed_no_signal(idx == tab_idx)
				_style_tab_button(ch as Button, idx == tab_idx)

	for ch in _workbench_root.get_children():
		if ch != _r6_overlay and ch != _live_polite and ch != _live_assertive:
			_workbench_root.remove_child(ch)
			ch.queue_free()

	var comp: bool = is_compact_layout()
	var outer := VBoxContainer.new()
	outer.name = "WorkbenchLayout"
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override(&"separation", 4 if comp else 6)
	_workbench_root.add_child(outer)
	if _r6_overlay != null and is_instance_valid(_r6_overlay):
		_workbench_root.move_child(_r6_overlay, _workbench_root.get_child_count() - 1)

	# Toast banner (gamepad disconnect / clipboard copy)
	_toast_strip = PanelContainer.new()
	_toast_strip.name = "ToastStrip"
	_toast_strip.visible = false
	_toast_strip.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 1, 6.0, 3))
	_toast_label = Label.new()
	_toast_label.add_theme_color_override(&"font_color", Illustrated.BONE)
	_toast_label.add_theme_font_size_override(&"font_size", 14)
	_toast_strip.add_child(_toast_label)
	outer.add_child(_toast_strip)

	# Compute initial live preview (pure peek) before rendering R3 & R4
	_preview = _compute_preview()

	if comp:
		# Compact single-column stacked layout (< 1500 layout px)
		var sc := ScrollContainer.new()
		sc.name = "CompactScroll"
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		outer.add_child(sc)
		_r3_scroll = sc
		_r4_scroll = sc

		var stack := VBoxContainer.new()
		stack.name = "CompactStack"
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.add_theme_constant_override(&"separation", 8)
		sc.add_child(stack)

		_r3_col = VBoxContainer.new()
		_r3_col.name = "R3ConfigColumn"
		_r3_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_r3_col.add_theme_constant_override(&"separation", 6)
		stack.add_child(_r3_col)

		_r4_col = VBoxContainer.new()
		_r4_col.name = "R4PreviewColumn"
		_r4_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_r4_col.add_theme_constant_override(&"separation", 6)
		stack.add_child(_r4_col)

		_r5_bar = PanelContainer.new()
		_r5_bar.name = "R5CommitBar"
		_r5_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		outer.add_child(_r5_bar)
	else:
		# Desktop two-column layout (1440 px centred column: R3 ~45% left, R4 ~55% right + pinned R5)
		var split := HBoxContainer.new()
		split.name = "DesktopSplit"
		split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.size_flags_vertical = Control.SIZE_EXPAND_FILL
		split.add_theme_constant_override(&"separation", 10)
		outer.add_child(split)

		_r3_scroll = ScrollContainer.new()
		_r3_scroll.name = "R3Scroll"
		_r3_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_r3_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_r3_scroll.size_flags_stretch_ratio = 0.45
		_r3_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_r3_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		split.add_child(_r3_scroll)

		_r3_col = VBoxContainer.new()
		_r3_col.name = "R3ConfigColumn"
		_r3_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_r3_col.add_theme_constant_override(&"separation", 8)
		_r3_scroll.add_child(_r3_col)

		var right_col := VBoxContainer.new()
		right_col.name = "RightPane"
		right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right_col.size_flags_stretch_ratio = 0.55
		right_col.add_theme_constant_override(&"separation", 6)
		split.add_child(right_col)

		_r4_scroll = ScrollContainer.new()
		_r4_scroll.name = "R4Scroll"
		_r4_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_r4_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_r4_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_r4_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		right_col.add_child(_r4_scroll)

		_r4_col = VBoxContainer.new()
		_r4_col.name = "R4PreviewColumn"
		_r4_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_r4_col.add_theme_constant_override(&"separation", 8)
		_r4_scroll.add_child(_r4_col)

		_r5_bar = PanelContainer.new()
		_r5_bar.name = "R5CommitBar"
		_r5_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right_col.add_child(_r5_bar)

	# Build R3 according to active tab
	match tab_idx:
		TAB_FORGE:
			_build_r3_forge()
		TAB_BLUEPRINTS:
			_build_r3_blueprints()
		TAB_UPGRADE:
			_build_r3_upgrade()
		TAB_NATAL:
			_build_r3_natal()

	# Build R4 Preview & R5 Commit Bar
	_rebuild_r4_preview()
	_refresh_commit_bar()

	# Register F6 zone stops
	if _r1_tabs != null and _r1_tabs.get_child_count() > 0:
		_zone_stops.append(_r1_tabs.get_child(0))
	if _r2_header != null:
		var r2_first: Control = _r2_header.find_child("PlaceContextLabel", true, false) as Control
		if r2_first != null:
			_zone_stops.append(r2_first)
	if not _r3_headings.is_empty():
		_zone_stops.append(_r3_headings[0])
	if not _r4_headings.is_empty():
		_zone_stops.append(_r4_headings[0])
	var cbtn: Control = _r5_bar.find_child("CommitButton", true, false) as Control
	if cbtn != null:
		_zone_stops.append(cbtn)


# --- Fast Live Preview Refresh (<= 16 ms stepper update path) -------------------------------------------------

func _compute_preview() -> Dictionary:
	if preview_reader.is_valid():
		var next: Variant = preview_reader.call(current_cfg())
		if next is Dictionary and (not (next as Dictionary).is_empty() or _preview.is_empty()):
			return next as Dictionary
		return _preview
	return _fallback_preview()


func _update_preview_only() -> void:
	_preview = _compute_preview()
	# Update R3 stepper labels in place (zero R3 widget teardown!)
	for iid in _mat_qty_labels:
		var lbl: Label = _mat_qty_labels[iid] as Label
		if lbl == null or not is_instance_valid(lbl):
			continue
		var m: Dictionary = _find_material(str(iid))
		var owned: int = int(m.get("qty", 0))
		var sel: int = int(selected_mats.get(str(iid), 0))
		var bv: int = int(m.get("base_value", 1))
		lbl.text = _t("ui.refining.mat.qty_line", {"owned": owned, "sel": sel, "val": sel * bv})
	var v_struct: int = int(_preview.get("v_struct", 0))
	var v_req: int = int(_preview.get("v_req", 0))
	var v_cat: int = int(_preview.get("v_cat", 0))
	var rho: float = float(_preview.get("rho", 0.0))
	if _v_struct_summary != null and is_instance_valid(_v_struct_summary):
		_v_struct_summary.text = _t("ui.refining.mat.v_struct_summary", {
			"v_struct": v_struct,
			"v_req": v_req,
			"rho": "%.2f" % rho,
		})
	if _v_cat_summary != null and is_instance_valid(_v_cat_summary):
		_v_cat_summary.text = _t("ui.refining.mat.v_cat_summary", {"v_cat": v_cat})
	var uf: int = int(_preview.get("unbound_fuel", 0))
	var pf: int = int(_preview.get("personal_fuel", 0))
	if _mode_unbound_btn != null and is_instance_valid(_mode_unbound_btn):
		_mode_unbound_btn.text = _t("ui.refining.forge_mode.unbound_btn", {
			"mark": "●" if not forge_bound_mode else "○",
			"cost": _fmt_int(uf),
		})
	if _mode_personal_btn != null and is_instance_valid(_mode_personal_btn):
		_mode_personal_btn.text = _t("ui.refining.forge_mode.personal_btn", {
			"mark": "●" if forge_bound_mode else "○",
			"cost": _fmt_int(pf),
		})
	if _savings_lbl != null and is_instance_valid(_savings_lbl):
		var sav: int = uf - pf
		_savings_lbl.text = _personal_savings_text(sav, _loc())
	_rebuild_r4_preview()
	_refresh_commit_bar()


# --- R3 Tab 1: Custom Forging ---------------------------------------------------------------------------------

func _build_r3_forge() -> void:
	var sec_target: VBoxContainer = _make_section(_r3_col, _t("ui.refining.target_mode_heading"), true)
	_add_search_box(sec_target, _t("ui.refining.search_bases"))

	# 5 Role filter chips + All
	var chips := HFlowContainer.new()
	chips.name = "RoleFilterChips"
	chips.add_theme_constant_override(&"h_separation", 4)
	chips.add_theme_constant_override(&"v_separation", 4)
	sec_target.add_child(chips)
	for rc in ROLE_CHIPS:
		var rk: String = str(rc[0])
		var rl: String = _role_chip_label(rk)
		var b := Button.new()
		b.name = "RoleChip_" + rk
		b.text = rl
		b.toggle_mode = true
		b.button_pressed = (role_filter == rk)
		b.custom_minimum_size = Vector2(0, 32)
		_style_chip_button(b, role_filter == rk)
		b.pressed.connect(func():
			role_filter = rk
			_rebuild_workbench())
		chips.add_child(b)

	# Filtered bases list
	var q_fold: String = TextNorm.fold(search_text.strip_edges())
	var bases: Array = Array(view.get("bases", []))
	var list_box := VBoxContainer.new()
	list_box.name = "BaseList"
	list_box.add_theme_constant_override(&"separation", 4)
	sec_target.add_child(list_box)
	var shown_count: int = 0
	for raw_b in bases:
		if not (raw_b is Dictionary):
			continue
		var bd: Dictionary = raw_b as Dictionary
		if not _base_matches_role(bd, role_filter):
			continue
		var bname: String = str(bd.get("name", bd.get("id", "")))
		var bid: String = str(bd.get("id", ""))
		if q_fold != "" and not TextNorm.fold(bname + " " + bid).contains(q_fold):
			continue
		shown_count += 1
		var is_sel: bool = (bid == selected_base_id)
		var row_btn := Button.new()
		row_btn.name = "Base_" + bid
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.custom_minimum_size = Vector2(0, 36)
		var role_txt: String = _pretty_role(bd, _loc())
		var stat_txt: String = _t("ui.refining.zero_jewellery_short") if bool(bd.get("is_zero_stat", false)) else _t("ui.refining.atk_def_short", {
			"atk": int(bd.get("attack", 0)),
			"def": int(bd.get("defense", 0)),
		})
		row_btn.text = "%s%s  (%s · %s)" % ["● " if is_sel else "  ", bname, role_txt, stat_txt]
		_style_list_row_button(row_btn, is_sel)
		row_btn.pressed.connect(func():
			selected_base_id = bid
			_armed_confirm = {}
			_rebuild_workbench())
		TooltipLayer.set_tip(row_btn, {
			"title": bname,
			"fact": _t("ui.refining.base_value_fact", {"role": role_txt, "val": int(bd.get("base_value", 0))}),
			"summary": stat_txt,
		})
		list_box.add_child(row_btn)
	if shown_count == 0:
		var emp := Label.new()
		emp.text = _t("ui.refining.no_bases_match")
		emp.add_theme_color_override(&"font_color", Illustrated.INK)
		emp.add_theme_font_size_override(&"font_size", 14)
		list_box.add_child(emp)

	# Tier selector (T0..T4)
	_add_tier_selector(sec_target, 0, int(Dictionary(view.get("crafter", {})).get("realm_index", 0)))

	# Side-by-side Unbound Tradeable (Default) vs Personal Soul-Imprint toggle
	var mode_head := Label.new()
	mode_head.text = _t("ui.refining.forge_mode.heading")
	mode_head.theme_type_variation = &"RowLabel"
	mode_head.add_theme_color_override(&"font_color", Illustrated.INK)
	mode_head.add_theme_font_size_override(&"font_size", 14)
	sec_target.add_child(mode_head)

	var uf: int = int(_preview.get("unbound_fuel", 0))
	var pf: int = int(_preview.get("personal_fuel", 0))

	var mode_col := VBoxContainer.new()
	mode_col.name = "ForgeModeToggle"
	mode_col.add_theme_constant_override(&"separation", 4)
	sec_target.add_child(mode_col)

	var btn_u := Button.new()
	btn_u.name = "ModeUnbound"
	btn_u.toggle_mode = true
	btn_u.button_pressed = not forge_bound_mode
	btn_u.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn_u.custom_minimum_size = Vector2(0, 36)
	btn_u.text = _t("ui.refining.forge_mode.unbound_btn", {
		"mark": "●" if not forge_bound_mode else "○",
		"cost": _fmt_int(uf),
	})
	_style_radio_button(btn_u, not forge_bound_mode)
	btn_u.pressed.connect(func():
		forge_bound_mode = false
		_armed_confirm = {}
		_rebuild_workbench())
	TooltipLayer.set_tip(btn_u, {
		"title": _t("ui.refining.forge_mode.unbound_tip_title"),
		"summary": _t("ui.refining.forge_mode.unbound_tip_summary"),
	})
	mode_col.add_child(btn_u)
	_mode_unbound_btn = btn_u

	var btn_p := Button.new()
	btn_p.name = "ModePersonal"
	btn_p.toggle_mode = true
	btn_p.button_pressed = forge_bound_mode
	btn_p.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn_p.custom_minimum_size = Vector2(0, 36)
	btn_p.text = _t("ui.refining.forge_mode.personal_btn", {
		"mark": "●" if forge_bound_mode else "○",
		"cost": _fmt_int(pf),
	})
	_style_radio_button(btn_p, forge_bound_mode)
	btn_p.pressed.connect(func():
		forge_bound_mode = true
		_armed_confirm = {}
		_rebuild_workbench())
	TooltipLayer.set_tip(btn_p, {
		"title": _t("ui.refining.forge_mode.personal_tip_title"),
		"summary": _t("ui.refining.forge_mode.personal_tip_summary"),
	})
	mode_col.add_child(btn_p)
	_mode_personal_btn = btn_p

	_savings_lbl = Label.new()
	_savings_lbl.name = "PersonalSavingsLabel"
	_savings_lbl.text = _personal_savings_text(uf - pf, _loc())
	_savings_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_savings_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
	_savings_lbl.add_theme_font_size_override(&"font_size", 14)
	mode_col.add_child(_savings_lbl)

	# Structural-ONLY material allocation (V_cat = 0)
	_build_material_sections(false)


# --- R3 Tab 2: Named Blueprints -------------------------------------------------------------------------------

func _build_r3_blueprints() -> void:
	var sec_bp: VBoxContainer = _make_section(_r3_col, _t("ui.refining.blueprints.heading"), true)
	_add_search_box(sec_bp, _t("ui.refining.blueprints.search"))

	# Filter chips + Show Unknown Codex toggle
	var chips := HFlowContainer.new()
	chips.name = "BlueprintFilterChips"
	chips.add_theme_constant_override(&"h_separation", 4)
	chips.add_theme_constant_override(&"v_separation", 4)
	sec_bp.add_child(chips)

	for g in [0, 1, 2, 3]:
		var gb := Button.new()
		gb.name = "BpGrade_%d" % g
		gb.text = _t("ui.refining.blueprints.all_grades") if g == 0 else _t("ui.refining.blueprints.grade_n", {"grade": g})
		gb.toggle_mode = true
		gb.button_pressed = (bp_grade_filter == g)
		gb.custom_minimum_size = Vector2(0, 32)
		_style_chip_button(gb, bp_grade_filter == g)
		gb.pressed.connect(func():
			bp_grade_filter = g
			_rebuild_workbench())
		chips.add_child(gb)

	var unk_btn := Button.new()
	unk_btn.name = "ToggleUnknownCodex"
	unk_btn.text = _t("ui.refining.blueprints.show_unknown")
	unk_btn.toggle_mode = true
	unk_btn.button_pressed = show_unknown_codex
	unk_btn.custom_minimum_size = Vector2(0, 32)
	_style_chip_button(unk_btn, show_unknown_codex)
	unk_btn.pressed.connect(func():
		show_unknown_codex = not show_unknown_codex
		_rebuild_workbench())
	TooltipLayer.set_tip(unk_btn, {
		"title": _t("ui.refining.blueprints.unknown_tip_title"),
		"summary": _t("ui.refining.blueprints.unknown_tip_summary"),
	})
	chips.add_child(unk_btn)

	# Blueprint list
	var q_fold: String = TextNorm.fold(search_text.strip_edges())
	var bps: Array = Array(view.get("blueprints", []))
	var known_any: bool = false
	var shown_bp: int = 0
	var list_box := VBoxContainer.new()
	list_box.name = "BlueprintList"
	list_box.add_theme_constant_override(&"separation", 4)
	sec_bp.add_child(list_box)

	for raw_bp in bps:
		if not (raw_bp is Dictionary):
			continue
		var bp: Dictionary = raw_bp as Dictionary
		var is_known: bool = bool(bp.get("known", false))
		if is_known:
			known_any = true
		if not is_known and not show_unknown_codex:
			continue
		if bp_grade_filter > 0 and int(bp.get("grade", 0)) != bp_grade_filter:
			continue
		var bname: String = str(bp.get("name", bp.get("id", "")))
		var nid: String = str(bp.get("id", ""))
		if q_fold != "" and not TextNorm.fold(bname + " " + nid).contains(q_fold):
			continue
		shown_bp += 1
		var is_sel: bool = (nid == selected_blueprint_id)
		var b := Button.new()
		b.name = "Blueprint_" + nid
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 36)
		var g_idx: int = int(bp.get("grade", 1))
		var min_t: int = int(bp.get("min_tier", 0))
		var raw_hint: String = str(bp.get("source_hint_key", ""))
		var l: Loc = _loc()
		var src_hint: String = l.t(raw_hint) if (raw_hint != "" and l != null and l.has_key(raw_hint)) else raw_hint.replace("sect.", _t("ui.refining.blueprints.sect_prefix")).replace("source.", "")
		var elem_disp: String = _t_dyn(str(bp.get("element", "")))
		if is_known:
			b.text = _t("ui.refining.blueprints.row_known", {
				"mark": "● " if is_sel else "  ",
				"name": bname,
				"grade": g_idx,
				"tier": min_t,
				"elem": elem_disp,
			})
			_style_list_row_button(b, is_sel)
		else:
			b.text = _t("ui.refining.blueprints.row_unknown", {
				"mark": "● " if is_sel else "  ",
				"name": bname,
				"grade": g_idx,
				"src": src_hint,
			})
			_style_list_row_button(b, is_sel)
			b.modulate.a = 0.72
		b.pressed.connect(func():
			selected_blueprint_id = nid
			var mt: int = int(bp.get("min_tier", 0))
			if tier < mt:
				tier = mt
			_armed_confirm = {}
			_rebuild_workbench())
		TooltipLayer.set_tip(b, {
			"title": bname,
			"fact": _t("ui.refining.blueprints.tip_fact", {"grade": g_idx, "tier": min_t, "lv": int(bp.get("min_level", 0))}),
			"summary": _t("ui.refining.blueprints.tip_known") if is_known else _t("ui.refining.blueprints.tip_unknown", {"src": src_hint}),
		})
		list_box.add_child(b)

	if not known_any and not show_unknown_codex:
		var emp := Label.new()
		emp.name = "EmptyBlueprintsLabel"
		emp.text = _t("ui.refining.blueprints.empty_learned")
		emp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		emp.add_theme_color_override(&"font_color", Illustrated.INK)
		emp.add_theme_font_size_override(&"font_size", 14)
		list_box.add_child(emp)
	elif shown_bp == 0:
		var emp2 := Label.new()
		emp2.text = _t("ui.refining.blueprints.empty_filter")
		emp2.add_theme_color_override(&"font_color", Illustrated.INK)
		emp2.add_theme_font_size_override(&"font_size", 14)
		list_box.add_child(emp2)

	var sel_bp: Dictionary = _find_blueprint(selected_blueprint_id)
	var bp_min_t: int = int(sel_bp.get("min_tier", 0))
	_add_tier_selector(sec_bp, bp_min_t, int(Dictionary(view.get("crafter", {})).get("realm_index", 0)))

	# Structural + Catalyst split (Tab 2 allows Element Catalyst)
	_build_material_sections(true)


# --- R3 Tab 3: Upgrade & Temper -------------------------------------------------------------------------------

func _build_r3_upgrade() -> void:
	var sec_up: VBoxContainer = _make_section(_r3_col, _t("ui.refining.upgrade.heading"), true)

	# 3-way Sub-Mode Bar
	var sub_row := HFlowContainer.new()
	sub_row.name = "UpgradeSubModeBar"
	sub_row.add_theme_constant_override(&"h_separation", 6)
	sub_row.add_theme_constant_override(&"v_separation", 4)
	sec_up.add_child(sub_row)
	for sk in [SUB_TIER_RAISE, SUB_TEMPER_A, SUB_TEMPER_B]:
		var sl: String = _sub_mode_label(sk)
		var b := Button.new()
		b.name = "SubMode_" + sk
		b.text = sl
		b.toggle_mode = true
		b.button_pressed = (sub_mode == sk)
		b.custom_minimum_size = Vector2(0, 34)
		_style_chip_button(b, sub_mode == sk)
		b.pressed.connect(select_sub_mode.bind(sk))
		sub_row.add_child(b)

	_add_search_box(sec_up, _t("ui.refining.upgrade.search"))

	# Owned artifacts list (eligible first, ineligible visibly disabled/labelled with exact reason)
	var q_fold: String = TextNorm.fold(search_text.strip_edges())
	var arts: Array = Array(view.get("artifacts", []))
	var list_box := VBoxContainer.new()
	list_box.name = "UpgradeArtifactList"
	list_box.add_theme_constant_override(&"separation", 4)
	sec_up.add_child(list_box)
	var any_eligible: bool = false
	var any_shown: bool = false
	for raw_a in arts:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aname: String = str(a.get("name", a.get("item_id", "")))
		var iid: String = str(a.get("item_id", ""))
		if q_fold != "" and not TextNorm.fold(aname).contains(q_fold):
			continue
		any_shown = true
		var elig_reason: String = _upgrade_ineligibility_reason(a)
		var is_elig: bool = (elig_reason == "")
		if is_elig:
			any_eligible = true
		var is_sel: bool = (iid == selected_artifact_id)
		var b := Button.new()
		b.name = "Artifact_" + iid
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 38)
		var g_idx: int = clampi(int(a.get("grade", 0)), 0, GRADE_WORDS.size() - 1)
		var tag_s: String = "T%d %s" % [int(a.get("tier", 0)), _grade_word(g_idx)]
		if bool(a.get("is_natal", false)):
			tag_s += _t("ui.refining.upgrade.natal_suffix")
		if is_elig:
			b.text = "%s%s  (%s)" % ["● " if is_sel else "  ", aname, tag_s]
			_style_list_row_button(b, is_sel)
		else:
			b.text = "  %s  (%s) — %s" % [aname, tag_s, elig_reason]
			b.disabled = true
			_style_disabled_button(b)
		b.pressed.connect(func():
			selected_artifact_id = iid
			locked_affix_id = ""
			_armed_confirm = {}
			_rebuild_workbench())
		TooltipLayer.set_tip(b, {
			"title": aname,
			"fact": "%s · ATK %d · DEF %d" % [tag_s, int(a.get("attack", 0)), int(a.get("defense", 0))],
			"summary": _t("ui.refining.upgrade.eligible_for", {"mode": _sub_mode_title()}) if is_elig else elig_reason,
		})
		list_box.add_child(b)

	if not any_shown or not any_eligible:
		var emp := Label.new()
		emp.name = "NoEligibleArtifactsLabel"
		emp.text = _t("ui.refining.upgrade.none_eligible", {"mode": _sub_mode_title()})
		emp.add_theme_color_override(&"font_color", Illustrated.INK)
		emp.add_theme_font_size_override(&"font_size", 14)
		list_box.add_child(emp)

	# Tier Raise ONLY: always-visible Self vs Master Refiner Commission toggle (W4 gates)
	if sub_mode == SUB_TIER_RAISE:
		_build_commission_toggle(sec_up)

	# Tier Raise splits Structural + Catalyst; Modes A & B are strictly Structural-only (V_cat = 0)
	_build_material_sections(sub_mode == SUB_TIER_RAISE)


func _build_commission_toggle(parent: Control) -> void:
	var seat: Dictionary = Dictionary(view.get("seat", {}))
	var art: Dictionary = _find_artifact(selected_artifact_id)
	var comm_reason: String = _commission_disable_reason(seat, art, _loc())
	var comm_disabled: bool = (comm_reason != "")
	if comm_disabled:
		use_commission = false

	var hdr := Label.new()
	hdr.text = _t("ui.refining.commission.heading")
	hdr.theme_type_variation = &"RowLabel"
	hdr.add_theme_color_override(&"font_color", Illustrated.INK)
	hdr.add_theme_font_size_override(&"font_size", 14)
	parent.add_child(hdr)

	var box := VBoxContainer.new()
	box.name = "SelfVsCommissionToggle"
	box.add_theme_constant_override(&"separation", 4)
	parent.add_child(box)

	var self_btn := Button.new()
	self_btn.name = "TogglePersonalTierRaise"
	self_btn.toggle_mode = true
	self_btn.button_pressed = not use_commission
	self_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	self_btn.custom_minimum_size = Vector2(0, 36)
	self_btn.text = _t("ui.refining.commission.personal_btn", {"mark": "●" if not use_commission else "○"})
	_style_radio_button(self_btn, not use_commission)
	self_btn.pressed.connect(func():
		use_commission = false
		_armed_confirm = {}
		_rebuild_workbench())
	TooltipLayer.set_tip(self_btn, {
		"title": _t("ui.refining.commission.personal_tip_title"),
		"summary": _t("ui.refining.commission.personal_tip_summary"),
	})
	box.add_child(self_btn)

	var comm_btn := Button.new()
	comm_btn.name = "ToggleMasterCommission"
	comm_btn.toggle_mode = true
	comm_btn.button_pressed = use_commission
	comm_btn.disabled = comm_disabled
	comm_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	comm_btn.custom_minimum_size = Vector2(0, 36)
	if comm_disabled:
		comm_btn.text = _t("ui.refining.commission.disabled_btn", {"reason": comm_reason})
		_style_disabled_button(comm_btn)
	else:
		comm_btn.text = _t("ui.refining.commission.master_btn", {
			"mark": "●" if use_commission else "○",
			"lv": int(seat.get("forge_level", 0)),
			"tier": int(seat.get("seat_max_tier", 0)),
		})
		_style_radio_button(comm_btn, use_commission)
	comm_btn.accessibility_name = comm_btn.text
	comm_btn.pressed.connect(func():
		if not comm_disabled:
			use_commission = true
			_armed_confirm = {}
			_rebuild_workbench())
	TooltipLayer.set_tip(comm_btn, {
		"title": _t("ui.refining.commission.master_tip_title"),
		"fact": _t("ui.refining.commission.available") if not comm_disabled else _t("ui.refining.commission.unavailable"),
		"summary": comm_reason if comm_disabled else _t("ui.refining.commission.master_tip_summary"),
	})
	box.add_child(comm_btn)


# --- R3 Tab 4: Natal Bond -------------------------------------------------------------------------------------

func _build_r3_natal() -> void:
	var sec_nat: VBoxContainer = _make_section(_r3_col, _t("ui.refining.natal.equipped_heading"), true)
	var arts: Array = Array(view.get("artifacts", []))
	var equipped_arts: Array = []
	for raw_a in arts:
		if raw_a is Dictionary and bool((raw_a as Dictionary).get("equipped", false)):
			equipped_arts.append(raw_a)
	if equipped_arts.is_empty():
		var emp := Label.new()
		emp.name = "NoEquippedForNatal"
		emp.text = _t("ui.refining.natal.none_equipped")
		emp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		emp.add_theme_color_override(&"font_color", Illustrated.INK)
		emp.add_theme_font_size_override(&"font_size", 14)
		sec_nat.add_child(emp)
		return

	for raw_a in equipped_arts:
		var a: Dictionary = raw_a as Dictionary
		var iid: String = str(a.get("item_id", ""))
		var aname: String = str(a.get("name", iid))
		var active_sl: String = str(a.get("active_slot", ""))
		var is_natal: bool = bool(a.get("is_natal", false))
		var is_zero: bool = bool(a.get("is_zero_stat", false))
		var can_nat: bool = bool(a.get("can_attune_natal", false))
		var why: String = ""
		if is_natal:
			why = _t("ui.refining.natal.already_attuned")
		elif is_zero:
			why = _t("ui.refining.natal.jewellery_blocked")
		elif active_sl == "":
			why = _t("ui.refining.natal.unslotted_blocked")
		elif not can_nat:
			why = _t("ui.refining.natal.ineligible")
		var is_sel: bool = (iid == selected_natal_id)
		var b := Button.new()
		b.name = "NatalCand_" + iid
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 38)
		var slot_lbl: String = _slot_label(active_sl) if active_sl != "" else _t("ui.refining.natal.unslotted_slot")
		if why == "":
			b.text = "%s%s  [%s · ATK %d · DEF %d]" % ["● " if is_sel else "  ", aname, slot_lbl, int(a.get("attack", 0)), int(a.get("defense", 0))]
			_style_list_row_button(b, is_sel)
		else:
			b.text = "  %s  [%s] — %s" % [aname, slot_lbl, why]
			b.disabled = true
			_style_disabled_button(b)
		b.pressed.connect(func():
			selected_natal_id = iid
			_armed_confirm = {}
			_rebuild_workbench())
		TooltipLayer.set_tip(b, {
			"title": aname,
			"fact": _t("ui.refining.natal.slot_fact", {"slot": slot_lbl}),
			"summary": _t("ui.refining.natal.cand_tip") if why == "" else why,
		})
		sec_nat.add_child(b)


# --- Material Sections (Structural + optional Catalyst split) -------------------------------------------------

func _build_material_sections(allow_catalyst: bool) -> void:
	var min_r: int = int(_preview.get("min_rarity", 1))
	var v_struct: int = int(_preview.get("v_struct", 0))
	var v_req: int = int(_preview.get("v_req", 0))
	var rho: float = float(_preview.get("rho", 0.0))

	var sec_struct: VBoxContainer = _make_section(_r3_col, _t("ui.refining.mat.struct_heading", {"min_r": min_r}), true)
	sec_struct.name = "StructuralMaterialsSection"

	var top_row := HFlowContainer.new()
	top_row.add_theme_constant_override(&"h_separation", 8)
	top_row.add_theme_constant_override(&"v_separation", 4)
	sec_struct.add_child(top_row)

	_v_struct_summary = Label.new()
	_v_struct_summary.name = "VStructSummary"
	_v_struct_summary.text = _t("ui.refining.mat.v_struct_summary", {
		"v_struct": v_struct,
		"v_req": v_req,
		"rho": "%.2f" % rho,
	})
	_v_struct_summary.theme_type_variation = &"RowLabel"
	_v_struct_summary.add_theme_color_override(&"font_color", Illustrated.INK)
	_v_struct_summary.add_theme_font_size_override(&"font_size", 16)
	top_row.add_child(_v_struct_summary)

	var all_mats: Array = Array(view.get("materials", []))
	var struct_mats: Array = []
	var cat_mats: Array = []
	for raw_m in all_mats:
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		if not bool(m.get("eligible", true)) or int(m.get("qty", 0)) <= 0:
			continue
		if int(m.get("rarity", 0)) >= min_r:
			struct_mats.append(m)
		elif allow_catalyst and int(m.get("rarity", 0)) >= 1:
			cat_mats.append(m)

	var auto_btn := Button.new()
	auto_btn.name = "AutoFillButton"
	auto_btn.text = _t("ui.refining.mat.autofill_btn")
	auto_btn.custom_minimum_size = Vector2(0, 34)
	auto_btn.disabled = struct_mats.is_empty()
	if auto_btn.disabled:
		_style_disabled_button(auto_btn)
	auto_btn.pressed.connect(run_autofill)
	TooltipLayer.set_tip(auto_btn, {
		"title": _t("ui.refining.mat.autofill_tip_title"),
		"summary": _t("ui.refining.mat.autofill_tip_summary"),
	})
	top_row.add_child(auto_btn)

	var clear_btn := Button.new()
	clear_btn.name = "ClearMaterialsButton"
	clear_btn.text = _t("ui.refining.mat.clear_all")
	clear_btn.custom_minimum_size = Vector2(0, 34)
	clear_btn.pressed.connect(clear_materials)
	top_row.add_child(clear_btn)

	if struct_mats.is_empty():
		var emp := PanelContainer.new()
		emp.name = "EmptyMaterialsCard"
		emp.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2))
		var el := Label.new()
		el.text = _t("ui.refining.mat.empty_struct", {"min_r": min_r})
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.add_theme_color_override(&"font_color", Illustrated.INK)
		el.add_theme_font_size_override(&"font_size", 14)
		emp.add_child(el)
		sec_struct.add_child(emp)
	else:
		for m in struct_mats:
			_add_material_stepper_row(sec_struct, m as Dictionary, false)

	# Catalyst sub-section strictly on Tab 2 (Blueprints) and Tab 3 Tier Raise ONLY
	if allow_catalyst:
		var sec_cat: VBoxContainer = _make_section(_r3_col, _t("ui.refining.mat.catalyst_heading"), true)
		sec_cat.name = "CatalystMaterialsSection"
		_v_cat_summary = Label.new()
		_v_cat_summary.name = "VCatSummary"
		_v_cat_summary.text = _t("ui.refining.mat.v_cat_summary", {"v_cat": int(_preview.get("v_cat", 0))})
		_v_cat_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_v_cat_summary.add_theme_color_override(&"font_color", Illustrated.INK)
		_v_cat_summary.add_theme_font_size_override(&"font_size", 14)
		sec_cat.add_child(_v_cat_summary)
		if cat_mats.is_empty():
			var ce := Label.new()
			ce.text = _t("ui.refining.mat.empty_catalyst")
			ce.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ce.add_theme_color_override(&"font_color", Illustrated.INK)
			ce.add_theme_font_size_override(&"font_size", 14)
			sec_cat.add_child(ce)
		else:
			for cm in cat_mats:
				_add_material_stepper_row(sec_cat, cm as Dictionary, true)


func _add_material_stepper_row(parent: Control, m: Dictionary, is_catalyst: bool) -> void:
	var iid: String = str(m.get("item_id", ""))
	var mname: String = str(m.get("name", iid))
	var rar: int = int(m.get("rarity", 1))
	var elem: String = str(m.get("element", ""))
	var bv: int = int(m.get("base_value", 1))
	var owned: int = int(m.get("qty", 0))
	var origin: String = str(m.get("origin_market", ""))
	var sel: int = int(selected_mats.get(iid, 0))

	var card := PanelContainer.new()
	card.name = ("CatMatRow_" if is_catalyst else "MatRow_") + iid
	card.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2))
	card.focus_mode = Control.FOCUS_ALL
	card.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.is_pressed() and not ev.is_echo():
			var kc: Key = (ev as InputEventKey).physical_keycode
			if kc == KEY_LEFT:
				step_material(iid, -1)
				card.accept_event()
			elif kc == KEY_RIGHT:
				step_material(iid, 1)
				card.accept_event())
	parent.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 4)
	card.add_child(vbox)

	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 8)
	vbox.add_child(top)
	top.add_child(_make_icon_frame(str(m.get("icon_path", "")), 44.0, rar, true))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override(&"separation", 2)
	top.add_child(info)

	var hline := HFlowContainer.new()
	hline.add_theme_constant_override(&"h_separation", 6)
	hline.add_theme_constant_override(&"v_separation", 2)
	info.add_child(hline)

	var nl := Label.new()
	var rar_word: String = _rarity_word(rar)
	nl.text = "%s (R%d %s · V%d)" % [mname, rar, rar_word, bv]
	nl.add_theme_color_override(&"font_color", _grade_paper_color(rar - 1))
	nl.add_theme_font_size_override(&"font_size", 15)
	hline.add_child(nl)
	if elem != "":
		hline.add_child(_make_elem_chip(elem, true))

	var meta_lbl := Label.new()
	meta_lbl.name = "OriginLabel_" + iid
	var kind_lbl: String = _t("ui.refining.mat.catalyst_kind") if is_catalyst else _t_dyn(str(m.get("resource_kind", "ore")))
	meta_lbl.text = _t("ui.refining.mat.origin_line", {
		"origin": origin if origin != "" else _t("ui.refining.local_origin"),
		"kind": kind_lbl,
	})
	meta_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.82))
	meta_lbl.add_theme_font_size_override(&"font_size", 14)
	info.add_child(meta_lbl)

	var qlbl := Label.new()
	qlbl.name = "QtyLabel_" + iid
	qlbl.text = _t("ui.refining.mat.qty_line", {"owned": owned, "sel": sel, "val": sel * bv})
	qlbl.add_theme_color_override(&"font_color", Illustrated.INK)
	qlbl.add_theme_font_size_override(&"font_size", 14)
	info.add_child(qlbl)
	_mat_qty_labels[iid] = qlbl

	# Bulk stepper buttons: -5 / -1 / +1 / +5 / +10 / Fill / Clear (>= 32x32 layout px)
	var srow := HFlowContainer.new()
	srow.name = "Steppers_" + iid
	srow.add_theme_constant_override(&"h_separation", 4)
	srow.add_theme_constant_override(&"v_separation", 4)
	vbox.add_child(srow)

	var step_specs: Array = [
		["m5", "−5", -5, -1],
		["m1", "−1", -1, -1],
		["p1", "+1", 1, -1],
		["p5", "+5", 5, -1],
		["p10", "+10", 10, -1],
		["fill", _t("ui.refining.mat.fill"), 0, owned],
		["clr", _t("ui.refining.mat.clear"), 0, 0],
	]
	for sp in step_specs:
		var skey: String = str(sp[0])
		var stxt: String = str(sp[1])
		var dlt: int = int(sp[2])
		var ex: int = int(sp[3])
		var sb := Button.new()
		sb.name = "Step_%s_%s" % [iid, skey]
		sb.text = stxt
		sb.custom_minimum_size = Vector2(36 if skey.length() <= 3 else 48, 32)
		sb.accessibility_name = "%s %s" % [mname, stxt]
		sb.pressed.connect(func():
			var eff_d: int = dlt
			if Input.is_key_pressed(KEY_SHIFT) and (skey == "p1" or skey == "m1"):
				eff_d = dlt * 5
			step_material(iid, eff_d, ex))
		srow.add_child(sb)


# --- R4 Live Pillar 2 Preview Column --------------------------------------------------------------------------

func _rebuild_r4_preview() -> void:
	if _r4_col == null or not is_instance_valid(_r4_col):
		return
	_kill_tween(_bar_tween)
	_bar_tween = null
	_r4_headings.clear()
	for ch in _r4_col.get_children():
		_r4_col.remove_child(ch)
		ch.queue_free()

	if tab_idx == TAB_NATAL:
		_build_r4_natal()
		return

	var sec_prev: VBoxContainer = _make_section(_r4_col, _t("ui.refining.preview.heading"), false)
	sec_prev.name = "Pillar2PreviewSection"

	# 1. Target summary & Formula I origin_market (Tabs 1 & 2)
	var target_title: String = _preview_target_title()
	var tl := Label.new()
	tl.name = "PreviewTargetTitle"
	tl.text = target_title
	tl.theme_type_variation = &"HeadingLabel"
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.add_theme_color_override(&"font_color", Illustrated.INK)
	sec_prev.add_child(tl)

	if tab_idx == TAB_FORGE or tab_idx == TAB_BLUEPRINTS:
		var om: String = str(_preview.get("origin_market", ""))
		var om_lbl := Label.new()
		om_lbl.name = "OriginMarketPreview"
		om_lbl.text = _t("ui.refining.preview.origin_market", {
			"origin": om if om != "" else _t("ui.refining.preview.origin_local"),
		})
		om_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		om_lbl.add_theme_font_size_override(&"font_size", 14)
		TooltipLayer.set_tip(om_lbl, {
			"title": _t("ui.refining.preview.origin_tip_title"),
			"summary": _t("ui.refining.preview.origin_tip_summary"),
		})
		sec_prev.add_child(om_lbl)

	# Tab 3 Safe-Failure Shield Banner
	if tab_idx == TAB_UPGRADE:
		var safe_box := PanelContainer.new()
		safe_box.name = "SafeFailureBanner"
		safe_box.add_theme_stylebox_override(&"panel", Illustrated.recess(_good_bg(), _good_ink(), 2, 6.0, 3))
		var safe_lbl := Label.new()
		safe_lbl.text = _t("ui.refining.preview.safe_banner")
		safe_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		safe_lbl.add_theme_color_override(&"font_color", _good_ink())
		safe_lbl.add_theme_font_size_override(&"font_size", 14)
		safe_box.add_child(safe_lbl)
		sec_prev.add_child(safe_box)

		var bind_lbl := Label.new()
		bind_lbl.name = "UpgradeBindingNotice"
		if sub_mode == SUB_TEMPER_A:
			bind_lbl.text = _t("ui.refining.preview.binding_temper_a")
		else:
			bind_lbl.text = _t("ui.refining.preview.binding_reforge")
		bind_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bind_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		bind_lbl.add_theme_font_size_override(&"font_size", 14)
		sec_prev.add_child(bind_lbl)

	# Element & Persistent Inline Tie-Break / Multi-Variant Convergence radios (Tab 1)
	var elem_id: String = str(_preview.get("element", ""))
	if elem_id != "":
		var erow := HBoxContainer.new()
		erow.add_theme_constant_override(&"separation", 8)
		var el_pre := Label.new()
		el_pre.text = _t("ui.refining.preview.element_label")
		el_pre.add_theme_color_override(&"font_color", Illustrated.INK)
		el_pre.add_theme_font_size_override(&"font_size", 16)
		erow.add_child(el_pre)
		erow.add_child(_make_elem_chip(elem_id, true))
		sec_prev.add_child(erow)

	if tab_idx == TAB_FORGE:
		_build_inline_tiebreak_and_variant_radios(sec_prev)

	# 2. Success Chance + Breakdown TooltipLayer link
	var p_ref: float = float(_preview.get("p_refine", 0.0)) * 100.0
	var rho_pp: float = float(_preview.get("rho_bonus_pp", 0.0))
	var odds_row := HFlowContainer.new()
	odds_row.name = "SuccessOddsRow"
	odds_row.add_theme_constant_override(&"h_separation", 8)
	odds_row.add_theme_constant_override(&"v_separation", 3)
	sec_prev.add_child(odds_row)

	var odds_lbl := Label.new()
	odds_lbl.name = "SuccessOddsLabel"
	odds_lbl.text = _t("ui.refining.preview.success_chance", {"pct": "%.1f" % p_ref})
	odds_lbl.theme_type_variation = &"HeadingLabel"
	odds_lbl.focus_mode = Control.FOCUS_ALL
	odds_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	var bd_dict: Dictionary = Dictionary(_preview.get("p_breakdown", {}))
	var bd_lines: Array = format_breakdown_steps(bd_dict, _loc())
	var odds_tip := {
		"id": "refining_p_refine",
		"title": _t("ui.refining.preview.odds_tip_title"),
		"fact": "%.1f%%" % p_ref,
		"summary": _t("ui.refining.preview.odds_tip_summary", {"rho_pp": "%.1f" % rho_pp}),
		"lines": bd_lines,
	}
	TooltipLayer.set_tip(odds_lbl, odds_tip)
	odds_row.add_child(odds_lbl)

	var rho_step: Dictionary = _loc().fmt.format_breakdown_step({"op": "=", "value": rho_pp, "after": rho_pp})
	var bd_hint := Label.new()
	bd_hint.text = _t("ui.refining.preview.breakdown_hint", {"rho_pp": str(rho_step.get("value_text", "0"))})
	bd_hint.focus_mode = Control.FOCUS_ALL
	bd_hint.add_theme_color_override(&"font_color", Illustrated.GILT)
	bd_hint.add_theme_font_size_override(&"font_size", 14)
	TooltipLayer.set_tip(bd_hint, odds_tip)
	odds_row.add_child(bd_hint)

	var target_share: float = clampf(p_ref / 100.0, 0.0, 1.0)
	var start_share: float = _prev_p_refine if _prev_p_refine >= 0.0 else target_share
	var p_bar: ProgressBar = Illustrated.gauge(start_share, _good_ink() if p_ref >= 60.0 else Illustrated.GILT, 12.0)
	p_bar.name = "SuccessOddsGauge"
	sec_prev.add_child(p_bar)
	_prev_p_refine = target_share
	if absf(target_share - start_share) > 0.0005:
		var bdur: float = motion_duration(MOTION_BAR_SEC)
		_record_motion("p_refine_bar", MOTION_BAR_SEC, bdur, 0.0)
		if bdur > 0.0 and is_inside_tree():
			_kill_tween(_bar_tween)
			_bar_tween = create_tween()
			_bar_tween.tween_property(p_bar, "value", target_share, bdur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		else:
			p_bar.value = target_share

	if tab_idx == TAB_FORGE or tab_idx == TAB_BLUEPRINTS:
		var fail_note := Label.new()
		fail_note.text = _t("ui.refining.preview.failure_note")
		fail_note.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.8))
		fail_note.add_theme_font_size_override(&"font_size", 14)
		sec_prev.add_child(fail_note)

	# 3. Grade Odds Segmented Bar (Tab 1) OR Before/After Diff & Mode A Lock (Tab 3) OR Blueprint Note (Tab 2)
	if tab_idx == TAB_FORGE:
		_build_grade_odds_bar(sec_prev)
	elif tab_idx == TAB_BLUEPRINTS:
		var crit_off := Label.new()
		crit_off.name = "BlueprintCritDisabled"
		crit_off.text = _t("ui.refining.preview.blueprint_crit_disabled")
		crit_off.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		crit_off.add_theme_color_override(&"font_color", Illustrated.INK)
		crit_off.add_theme_font_size_override(&"font_size", 14)
		sec_prev.add_child(crit_off)
	elif tab_idx == TAB_UPGRADE:
		_build_upgrade_diff_and_locks(sec_prev)

	# 4. F4 Affix Weight Bias (Tab 1 & Tab 3 Modes A/B)
	if tab_idx == TAB_FORGE or (tab_idx == TAB_UPGRADE and sub_mode in [SUB_TEMPER_A, SUB_TEMPER_B]):
		_build_affix_bias_section()

	# 5. Itemized Fuel & XP Ledger
	_build_fuel_section()

	# 6. Advisories strip (0/0 jewellery T3/T4, ρ >= 2.0, Personal Bind, etc.)
	_build_advisories_section()


func _build_inline_tiebreak_and_variant_radios(parent: Control) -> void:
	var tied: Array = Array(_preview.get("tied_elems", []))
	if tied.size() >= 2:
		var tb_panel := PanelContainer.new()
		tb_panel.name = "TieBreakRadioPanel"
		tb_panel.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2))
		parent.add_child(tb_panel)
		var tb_col := VBoxContainer.new()
		tb_col.add_theme_constant_override(&"separation", 4)
		tb_panel.add_child(tb_col)
		var h := Label.new()
		h.text = _t("ui.refining.preview.tie_break_heading")
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.theme_type_variation = &"RowLabel"
		h.add_theme_color_override(&"font_color", Illustrated.INK)
		h.add_theme_font_size_override(&"font_size", 14)
		tb_col.add_child(h)
		var rflow := HFlowContainer.new()
		rflow.add_theme_constant_override(&"h_separation", 6)
		rflow.add_theme_constant_override(&"v_separation", 4)
		tb_col.add_child(rflow)
		var chosen_tb: String = tie_break_elem if tied.has(tie_break_elem) else str(tied[0])
		for el in tied:
			var es: String = str(el)
			var b := Button.new()
			b.name = "TieBreak_" + es
			b.toggle_mode = true
			b.button_pressed = (chosen_tb == es)
			b.custom_minimum_size = Vector2(0, 32)
			var m_lbl: String = _elem_label(es)
			b.text = "%s %s" % ["●" if chosen_tb == es else "○", m_lbl]
			_style_radio_button(b, chosen_tb == es)
			b.pressed.connect(func():
				tie_break_elem = es
				_update_preview_only())
			rflow.add_child(b)

	var variants: Array = Array(_preview.get("eligible_variants", []))
	if not variants.is_empty():
		var vp := PanelContainer.new()
		vp.name = "VariantConvergencePanel"
		vp.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2))
		parent.add_child(vp)
		var vcol := VBoxContainer.new()
		vcol.add_theme_constant_override(&"separation", 4)
		vp.add_child(vcol)
		var vh := Label.new()
		vh.text = _t("ui.refining.preview.variant_heading")
		vh.theme_type_variation = &"RowLabel"
		vh.add_theme_color_override(&"font_color", Illustrated.INK)
		vh.add_theme_font_size_override(&"font_size", 14)
		vcol.add_child(vh)
		var vflow := HFlowContainer.new()
		vflow.add_theme_constant_override(&"h_separation", 6)
		vflow.add_theme_constant_override(&"v_separation", 4)
		vcol.add_child(vflow)

		var base_el: String = str(_preview.get("base_elem", ""))
		var base_lbl: String = _elem_label(base_el) if base_el != "" else _t("ui.refining.preview.variant_base_fallback")
		var cur_v: String = variant_elem if variants.has(variant_elem) else ""
		var base_btn := Button.new()
		base_btn.name = "Variant_base"
		base_btn.toggle_mode = true
		base_btn.button_pressed = (cur_v == "")
		base_btn.custom_minimum_size = Vector2(0, 32)
		base_btn.text = _t("ui.refining.preview.variant_base_btn", {
			"mark": "●" if cur_v == "" else "○",
			"base": base_lbl,
		})
		_style_radio_button(base_btn, cur_v == "")
		base_btn.pressed.connect(func():
			variant_elem = ""
			_update_preview_only())
		vflow.add_child(base_btn)

		for vel in variants:
			var vs: String = str(vel)
			var vb := Button.new()
			vb.name = "Variant_" + vs
			vb.toggle_mode = true
			vb.button_pressed = (cur_v == vs)
			vb.custom_minimum_size = Vector2(0, 32)
			vb.text = "%s %s" % ["●" if cur_v == vs else "○", _elem_label(vs)]
			_style_radio_button(vb, cur_v == vs)
			vb.pressed.connect(func():
				variant_elem = vs
				_update_preview_only())
			vflow.add_child(vb)
		if cur_v == "phong":
			var pnote := Label.new()
			pnote.name = "PhongAffinityNote"
			pnote.text = _t("ui.refining.preview.phong_note")
			pnote.add_theme_color_override(&"font_color", Illustrated.INK)
			pnote.add_theme_font_size_override(&"font_size", 14)
			vcol.add_child(pnote)


func _build_grade_odds_bar(parent: Control) -> void:
	var cap: int = clampi(int(_preview.get("grade_cap", 0)), 0, 4)
	var probs: Array = Array(_preview.get("grade_probs", [0.0, 0.0, 0.0, 0.0, 0.0]))
	var p_crit: float = float(_preview.get("p_crit", 0.0)) * 100.0
	var scarred: bool = bool(Dictionary(view.get("crafter", {})).get("has_forge_scarred", false))

	var ghead := Label.new()
	ghead.name = "GradeOddsHeader"
	ghead.text = _t("ui.refining.grade_odds.heading", {
		"cap": _grade_word(cap),
		"scarred": _t("ui.refining.grade_odds.scarred_tag") if scarred else "",
	})
	ghead.theme_type_variation = &"RowLabel"
	ghead.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ghead.add_theme_color_override(&"font_color", Illustrated.INK)
	ghead.add_theme_font_size_override(&"font_size", 14)
	parent.add_child(ghead)

	# Segmented odds bar (widened 2 px frame for Godot 4.7 non-feathered lines; 120 ms ease-out or 0 ms Reduced Motion)
	var bar_frame := PanelContainer.new()
	bar_frame.name = "GradeOddsBar"
	bar_frame.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#2B2118"), Illustrated.BRASS_DIM, 2, 2.0, 2))
	bar_frame.custom_minimum_size = Vector2(0, 22)
	parent.add_child(bar_frame)

	var seg_row := HBoxContainer.new()
	seg_row.add_theme_constant_override(&"separation", 1)
	bar_frame.add_child(seg_row)
	var seg_targets: Array = []   # [{seg: ColorRect, from: float, to: float}]
	var probs_changed: bool = false
	for i in 5:
		var pv: float = float(probs[i]) if i < probs.size() else 0.0
		var prev_v: float = float(_prev_grade_probs[i]) if i < _prev_grade_probs.size() else pv
		if absf(pv - prev_v) > 0.0005:
			probs_changed = true
		if pv > 0.0001:
			var seg := ColorRect.new()
			seg.name = "GradeSeg_%d" % i
			seg.color = _grade_bar_color(i)
			seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			seg.size_flags_stretch_ratio = maxf(0.001, prev_v if prev_v > 0.0001 else pv)
			seg.custom_minimum_size = Vector2(4, 16)
			TooltipLayer.set_tip(seg, {
				"title": _t("ui.refining.grade_odds.pham_label", {"grade": _grade_word(i)}),
				"fact": "%.1f%%" % (pv * 100.0),
			})
			seg_row.add_child(seg)
			seg_targets.append({"seg": seg, "to": pv})
		if i == cap and cap < 4:
			var cap_mark := ColorRect.new()
			cap_mark.name = "GradeCapMarker"
			cap_mark.color = Color("#F4F1E8")
			cap_mark.custom_minimum_size = Vector2(3, 16)
			TooltipLayer.set_tip(cap_mark, {
				"title": _t("ui.refining.grade_odds.cap_title"),
				"summary": _t("ui.refining.grade_odds.cap_summary", {"grade": _grade_word(cap)}),
			})
			seg_row.add_child(cap_mark)
	_prev_grade_probs = probs.duplicate()
	if probs_changed and not seg_targets.is_empty():
		var gdur: float = motion_duration(MOTION_BAR_SEC)
		_record_motion("grade_odds_bar", MOTION_BAR_SEC, gdur, 0.0)
		if gdur > 0.0 and is_inside_tree():
			var gtween: Tween = _bar_tween if (_bar_tween != null and _bar_tween.is_valid()) else create_tween()
			_bar_tween = gtween
			gtween.set_parallel(true)
			for st_d in seg_targets:
				var seg_c: ColorRect = st_d.seg as ColorRect
				gtween.tween_property(seg_c, "size_flags_stretch_ratio", float(st_d.to), gdur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		else:
			for st_d in seg_targets:
				(st_d.seg as ColorRect).size_flags_stretch_ratio = float(st_d.to)

	# Printed colourblind-safe regular-weight rarity words + exact percentages + Cap marker + Khí Vận crit
	var leg := HFlowContainer.new()
	leg.name = "GradeOddsLegend"
	leg.add_theme_constant_override(&"h_separation", 10)
	leg.add_theme_constant_override(&"v_separation", 2)
	parent.add_child(leg)
	for i in 5:
		var pv: float = float(probs[i]) if i < probs.size() else 0.0
		var l := Label.new()
		var cap_s: String = (" " + _t("ui.refining.grade_odds.cap_badge")) if i == cap else ""
		var sc_s: String = (" " + _t("ui.refining.grade_odds.scarred_up")) if (i == 0 and scarred) else ""
		l.text = "%s %.1f%%%s%s" % [_grade_word(i), pv * 100.0, sc_s, cap_s]
		l.add_theme_color_override(&"font_color", _grade_paper_color(i))
		l.add_theme_font_size_override(&"font_size", 14)
		leg.add_child(l)

	var crit_lbl := Label.new()
	crit_lbl.name = "KhiVanCritLabel"
	crit_lbl.text = _t("ui.refining.grade_odds.crit_label", {"pct": "%.1f" % p_crit})
	crit_lbl.add_theme_color_override(&"font_color", CRIT_SEAL_INK)
	crit_lbl.add_theme_font_size_override(&"font_size", 14)
	TooltipLayer.set_tip(crit_lbl, {
		"title": _t("ui.refining.grade_odds.crit_tip_title"),
		"fact": "%.1f%%" % p_crit,
		"summary": _t("ui.refining.grade_odds.crit_tip_summary"),
	})
	parent.add_child(crit_lbl)


func _build_upgrade_diff_and_locks(parent: Control) -> void:
	var diff: Dictionary = Dictionary(_preview.get("diff", {}))
	if not diff.is_empty():
		var bef: Dictionary = Dictionary(diff.get("before", {}))
		var aft: Dictionary = Dictionary(diff.get("after", {}))
		var card := PanelContainer.new()
		card.name = "BeforeAfterDiffCard"
		card.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2))
		parent.add_child(card)
		var dc := VBoxContainer.new()
		dc.add_theme_constant_override(&"separation", 3)
		card.add_child(dc)
		var dh := Label.new()
		dh.text = _t("ui.refining.diff.heading")
		dh.theme_type_variation = &"RowLabel"
		dh.add_theme_color_override(&"font_color", Illustrated.INK)
		dh.add_theme_font_size_override(&"font_size", 14)
		dc.add_child(dh)

		var bt: int = int(bef.get("tier", 0))
		var at: int = int(aft.get("tier", 0))
		var bg: int = clampi(int(bef.get("grade", 0)), 0, 4)
		var ag: int = clampi(int(aft.get("grade", 0)), 0, 4)
		var batk: float = float(bef.get("attack", 0.0))
		var aatk: float = float(aft.get("attack", 0.0))
		var bdef: float = float(bef.get("defense", 0.0))
		var adef: float = float(aft.get("defense", 0.0))
		var bval: int = int(bef.get("value", 0))
		var aval: int = int(aft.get("value", 0))

		var lines_arr: Array = [
			[_t("ui.refining.diff.tier_grade", {"bt": bt, "bg": _grade_word(bg), "at": at, "ag": _grade_word(ag)}), 0.0],
			["ATK: %d  →  %d (%s)" % [int(batk), int(aatk), _delta_text(aatk - batk)], aatk - batk],
			["DEF: %d  →  %d (%s)" % [int(bdef), int(adef), _delta_text(adef - bdef)], adef - bdef],
			[_t("ui.refining.diff.value", {"bval": _fmt_int(bval), "aval": _fmt_int(aval), "delta": _delta_text(float(aval - bval))}), float(aval - bval)],
		]
		for row_spec in lines_arr:
			var l := Label.new()
			l.text = str(row_spec[0])
			var dv: float = float(row_spec[1])
			var row_col: Color = Illustrated.INK
			if dv > 0.01:
				row_col = _good_ink()
			elif dv < -0.01:
				row_col = _bad_ink()
			l.add_theme_color_override(&"font_color", row_col)
			l.add_theme_font_size_override(&"font_size", 14)
			dc.add_child(l)

	if sub_mode == SUB_TEMPER_B:
		var cap_b: int = clampi(int(_preview.get("grade_cap", 0)), 0, 4)
		var bnote := Label.new()
		bnote.name = "ModeBNote"
		bnote.text = _t("ui.refining.diff.mode_b_note", {"cap": _grade_word(cap_b)})
		bnote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bnote.add_theme_color_override(&"font_color", Illustrated.INK)
		bnote.add_theme_font_size_override(&"font_size", 14)
		parent.add_child(bnote)

	# Mode A: 1-Affix Lock radio group (disabled when affixes.size() <= 1; 2.0x vs 1.0x Forge-Scarred free lock)
	if sub_mode == SUB_TEMPER_A:
		var art: Dictionary = _find_artifact(selected_artifact_id)
		var affixes: Array = Array(art.get("affixes", []))
		var scarred: bool = bool(Dictionary(view.get("crafter", {})).get("has_forge_scarred", false))
		var can_lock: bool = affixes.size() >= 2
		if not can_lock:
			locked_affix_id = ""
		var lp := PanelContainer.new()
		lp.name = "ModeALockPanel"
		lp.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2))
		parent.add_child(lp)
		var lcol := VBoxContainer.new()
		lcol.add_theme_constant_override(&"separation", 4)
		lp.add_child(lcol)
		var lhead := HFlowContainer.new()
		lhead.add_theme_constant_override(&"h_separation", 6)
		lcol.add_child(lhead)
		var lh := Label.new()
		lh.text = _t("ui.refining.lock.heading", {
			"mode": _t("ui.refining.lock.mode_free") if scarred else _t("ui.refining.lock.mode_double"),
		})
		lh.theme_type_variation = &"RowLabel"
		lh.add_theme_color_override(&"font_color", Illustrated.INK)
		lh.add_theme_font_size_override(&"font_size", 14)
		lhead.add_child(lh)
		if scarred:
			var fbadge := _make_dark_badge(_t("ui.refining.lock.free_badge"), Illustrated.BRASS)
			fbadge.name = "ForgeScarredFreeLockBadge"
			lhead.add_child(fbadge)
		if not can_lock:
			var dis_l := Label.new()
			dis_l.name = "ModeALockDisabledNote"
			dis_l.text = _t("ui.refining.lock.disabled_note")
			dis_l.add_theme_color_override(&"font_color", DISABLED_TEXT)
			dis_l.add_theme_font_size_override(&"font_size", 14)
			lcol.add_child(dis_l)
		else:
			var none_btn := Button.new()
			none_btn.name = "LockAffix_none"
			none_btn.toggle_mode = true
			none_btn.button_pressed = (locked_affix_id == "")
			none_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			none_btn.custom_minimum_size = Vector2(0, 32)
			none_btn.text = _t("ui.refining.lock.none_btn", {"mark": "●" if locked_affix_id == "" else "○"})
			_style_radio_button(none_btn, locked_affix_id == "")
			none_btn.pressed.connect(func():
				locked_affix_id = ""
				_update_preview_only())
			lcol.add_child(none_btn)
			for raw_af in affixes:
				if not (raw_af is Dictionary):
					continue
				var af: Dictionary = raw_af as Dictionary
				var aid: String = str(af.get("id", af.get("stat", "")))
				var albl: String = str(af.get("name", aid))
				var is_lk: bool = (locked_affix_id == aid)
				var ab := Button.new()
				ab.name = "LockAffix_" + aid
				ab.toggle_mode = true
				ab.button_pressed = is_lk
				ab.alignment = HORIZONTAL_ALIGNMENT_LEFT
				ab.custom_minimum_size = Vector2(0, 32)
				ab.text = _t("ui.refining.lock.affix_btn", {
					"mark": "●" if is_lk else "○",
					"name": albl,
					"cost": _t("ui.refining.lock.free_short") if scarred else _t("ui.refining.lock.double_short"),
				})
				_style_radio_button(ab, is_lk)
				ab.pressed.connect(func():
					locked_affix_id = aid
					_update_preview_only())
				lcol.add_child(ab)


func _build_affix_bias_section() -> void:
	var sec_bias: VBoxContainer = _make_section(_r4_col, _t("ui.refining.bias.heading"), false)
	sec_bias.name = "AffixBiasSection"
	var weights: Dictionary = Dictionary(_preview.get("affix_weights", {}))
	if weights.is_empty():
		var el := Label.new()
		el.text = _t("ui.refining.bias.empty")
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.add_theme_color_override(&"font_color", Illustrated.INK)
		el.add_theme_font_size_override(&"font_size", 14)
		sec_bias.add_child(el)
		return
	var comp: bool = is_compact_layout()
	var grid: GridContainer = Illustrated.grid(sec_bias, 1 if comp else 2, 6)
	var keys: Array = weights.keys()
	keys.sort()
	var shown: int = 0
	for k in keys:
		var wv: float = float(weights[k])
		if wv <= 1.001:
			continue
		shown += 1
		var k_disp: String = _t_dyn(str(k))
		var rl := Label.new()
		rl.name = "Bias_" + str(k)
		rl.text = "↑↑ %s: ×%.1f" % [k_disp, wv]
		rl.add_theme_color_override(&"font_color", _good_ink())
		rl.add_theme_font_size_override(&"font_size", 14)
		rl.focus_mode = Control.FOCUS_ALL
		TooltipLayer.set_tip(rl, {
			"title": _t("ui.refining.bias.tip_title", {"stat": k_disp}),
			"fact": _t("ui.refining.bias.tip_fact", {"wt": "%.1f" % wv}),
			"summary": _t("ui.refining.bias.tip_summary"),
		})
		grid.add_child(rl)
	if shown == 0:
		var nl := Label.new()
		nl.text = _t("ui.refining.bias.baseline")
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.add_theme_color_override(&"font_color", Illustrated.INK)
		nl.add_theme_font_size_override(&"font_size", 14)
		sec_bias.add_child(nl)


func _build_fuel_section() -> void:
	var sec_fuel: VBoxContainer = _make_section(_r4_col, _t("ui.refining.fuel.heading"), false)
	sec_fuel.name = "ItemizedFuelSection"
	var crafter: Dictionary = Dictionary(view.get("crafter", {}))
	var lt_have: int = int(crafter.get("linh_thach", 0))
	var fuel_tot: int = int(_preview.get("fuel_total", 0))
	var fuel_burn: int = int(_preview.get("fuel_burn_craft", fuel_tot))
	var fuel_fee: int = int(_preview.get("fuel_commission_fee", 0))
	var payee_lbl: String = str(_preview.get("fuel_payee_label", "burn_craft"))
	var fb: Dictionary = Dictionary(_preview.get("fuel_breakdown", {}))
	var fcut: float = float(fb.get("fuel_cut", 0.0)) * 100.0
	var xp_s: float = float(_preview.get("xp_success", 0.0))
	var xp_f: float = float(_preview.get("xp_fail", 0.0))

	if _current_op() == "commission":
		_add_ink_line(sec_fuel, _t("ui.refining.fuel.burn_line", {"cost": _fmt_int(fuel_burn)}), 14)
		_add_ink_line(sec_fuel, _t("ui.refining.fuel.commission_line", {"payee": payee_lbl, "fee": _fmt_int(fuel_fee)}), 14)
	else:
		_add_ink_line(sec_fuel, _t("ui.refining.fuel.hoa_cut_line", {"cut": "%.1f" % fcut}), 14)

	var after_lt: int = lt_have - fuel_tot
	var tot_lbl := Label.new()
	tot_lbl.name = "TotalFuelLabel"
	tot_lbl.focus_mode = Control.FOCUS_ALL
	tot_lbl.text = _t("ui.refining.fuel.total_line", {
		"total": _fmt_int(fuel_tot),
		"after": _fmt_int(after_lt),
		"status": "✓" if after_lt >= 0 else _t("ui.refining.fuel.short_tag"),
	})
	tot_lbl.theme_type_variation = &"RowLabel"
	tot_lbl.add_theme_color_override(&"font_color", Illustrated.INK if after_lt >= 0 else _bad_ink())
	tot_lbl.add_theme_font_size_override(&"font_size", 16)
	var fee_extra: String = _t("ui.refining.fuel.fee_extra", {"payee": payee_lbl}) if fuel_fee > 0 else ""
	TooltipLayer.set_tip(tot_lbl, {
		"title": _t("ui.refining.fuel.tip_title"),
		"fact": _t("ui.refining.fuel.tip_fact", {"amt": _fmt_int(fuel_tot)}),
		"summary": _t("ui.refining.fuel.tip_summary", {"extra": fee_extra, "have": _fmt_int(lt_have)}),
	})
	sec_fuel.add_child(tot_lbl)

	var xp_lbl := Label.new()
	xp_lbl.name = "XpPreviewLabel"
	if _current_op() == "commission":
		xp_lbl.text = _t("ui.refining.fuel.xp_commission")
	else:
		xp_lbl.text = _t("ui.refining.fuel.xp_gain", {"succ": int(xp_s), "fail": int(xp_f)})
	xp_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	xp_lbl.add_theme_font_size_override(&"font_size", 14)
	sec_fuel.add_child(xp_lbl)


func _build_advisories_section() -> void:
	var advs: Array = _collect_advisories()
	if advs.is_empty():
		return
	var adv_box := PanelContainer.new()
	adv_box.name = "AdvisoriesBanner"
	adv_box.add_theme_stylebox_override(&"panel", Illustrated.recess(WARN_BANNER_BG, WARN_BANNER_BORDER, 1, 6.0, 3))
	_r4_col.add_child(adv_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 3)
	adv_box.add_child(col)
	for a in advs:
		var l := Label.new()
		l.text = "[!] " + str(a)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override(&"font_color", Illustrated.INK)
		l.add_theme_font_size_override(&"font_size", 14)
		col.add_child(l)


# --- R4 Tab 4: Natal Bond Status & Cap #3 Card ----------------------------------------------------------------

func _build_r4_natal() -> void:
	var sec_cur: VBoxContainer = _make_section(_r4_col, _t("ui.refining.natal.current_heading"), false)
	sec_cur.name = "CurrentNatalCard"

	var natal: Dictionary = Dictionary(view.get("natal", {}))
	var nid: String = str(natal.get("natal_item_id", ""))
	var n_seasons: int = int(natal.get("natal_seasons", 0))
	var n_paused: bool = bool(natal.get("natal_paused", false))
	var n_pct: float = float(natal.get("natal_bonus_pct", 0.0))
	var has_single: bool = bool(natal.get("has_single_artifact", false))
	var has_cap3: bool = bool(natal.get("has_cap_3", false))
	var cap3_active: bool = nid != ""   # W4: Cap #3 extra slot keyed STRICTLY on natal_item_id != ""

	if nid == "":
		var empty_slot := PanelContainer.new()
		empty_slot.name = "EmptyNatalSlot"
		empty_slot.add_theme_stylebox_override(&"panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 10.0, 3))
		var el := Label.new()
		el.text = _t("ui.refining.natal.empty_desc")
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		el.add_theme_color_override(&"font_color", Illustrated.INK)
		el.add_theme_font_size_override(&"font_size", 16)
		empty_slot.add_child(el)
		sec_cur.add_child(empty_slot)
	else:
		var card_d: Dictionary = Dictionary(natal.get("natal_item_card", {}))
		var hdr_d: Dictionary = Dictionary(card_d.get("header", {}))
		var n_name: String = str(hdr_d.get("name", nid))
		var n_icon: String = str(hdr_d.get("icon", ""))
		var n_rar: int = int(hdr_d.get("rarity", 3))

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override(&"separation", 10)
		sec_cur.add_child(top_row)

		# 96 px icon with top-left Bản Mệnh Active / Paused badge plate
		var icon_holder := Control.new()
		icon_holder.custom_minimum_size = Vector2(96, 96)
		var ifr: PanelContainer = _make_icon_frame(n_icon, 96.0, n_rar, true)
		ifr.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon_holder.add_child(ifr)
		var plate: PanelContainer = ItemCardView.make_natal_tile_badge(n_paused, false)
		plate.set_anchors_preset(Control.PRESET_TOP_LEFT)
		plate.offset_left = 4
		plate.offset_top = 4
		icon_holder.add_child(plate)
		top_row.add_child(icon_holder)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override(&"separation", 4)
		top_row.add_child(info)

		var n_title := Label.new()
		n_title.name = "CurrentNatalName"
		n_title.text = n_name
		n_title.theme_type_variation = &"HeadingLabel"
		n_title.add_theme_color_override(&"font_color", Illustrated.INK)
		info.add_child(n_title)

		var status_row := HFlowContainer.new()
		status_row.add_theme_constant_override(&"h_separation", 8)
		info.add_child(status_row)
		var state_lbl: String = _t("ui.refining.natal.state_paused") if n_paused else _t("ui.refining.natal.state_active")
		var st_badge := _make_dark_badge(state_lbl, Color("#DB686A") if n_paused else Illustrated.BRASS)
		st_badge.name = "NatalStateBadge"
		st_badge.focus_mode = Control.FOCUS_ALL
		var tenure_s: String = format_natal_tenure(n_seasons, _loc())
		st_badge.accessibility_name = _t("ui.refining.natal.badge_a11y", {
			"name": n_name,
			"state": state_lbl,
			"tenure": tenure_s,
			"pct": "%.1f" % n_pct,
		})
		TooltipLayer.set_tip(st_badge, {
			"title": _t("ui.refining.natal.state_tip_title"),
			"fact": state_lbl if n_paused else _t("ui.refining.natal.state_active_fact", {"pct": "%.1f" % n_pct}),
			"summary": _t("ui.refining.natal.state_tip_summary"),
		})
		status_row.add_child(st_badge)

		_add_ink_line(info, _t("ui.refining.natal.nourishment_line", {"tenure": tenure_s, "seasons": n_seasons}), 16)
		var mult_txt: String = _t("ui.refining.natal.bonus_base", {"pct": "%.1f" % n_pct})
		if has_single:
			mult_txt += _t("ui.refining.natal.bonus_single", {"pct": "%.1f" % (n_pct * 2.5)})
		var mult_lbl := Label.new()
		mult_lbl.name = "NatalBonusLabel"
		mult_lbl.text = _t("ui.refining.natal.live_bonus", {"val": mult_txt})
		mult_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mult_lbl.add_theme_color_override(&"font_color", _good_ink() if not n_paused else Illustrated.INK)
		mult_lbl.add_theme_font_size_override(&"font_size", 16)
		info.add_child(mult_lbl)

		if n_paused:
			var pbox := PanelContainer.new()
			pbox.name = "NatalPausedBanner"
			pbox.add_theme_stylebox_override(&"panel", Illustrated.recess(WARN_BANNER_BG, WARN_BANNER_BORDER, 2, 6.0, 2))
			var pl := Label.new()
			pl.text = _t("ui.refining.natal.paused_banner", {"tenure": tenure_s})
			pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pl.add_theme_color_override(&"font_color", Illustrated.INK)
			pl.add_theme_font_size_override(&"font_size", 14)
			pbox.add_child(pl)
			sec_cur.add_child(pbox)

	# Đạo Đồ Capability #3 banner (strictly keyed on c.natal_item_id != "", never circularly on not natal_paused)
	var cap_box := PanelContainer.new()
	cap_box.name = "Cap3NatalBanner"
	cap_box.add_theme_stylebox_override(&"panel", Illustrated.recess(_good_bg() if (has_cap3 and cap3_active) else Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 2, 6.0, 2))
	var cap_lbl := Label.new()
	if has_cap3:
		if cap3_active:
			cap_lbl.text = _t("ui.refining.natal.cap3_active", {
				"paused_note": _t("ui.refining.natal.cap3_paused_note") if n_paused else "",
			})
		else:
			cap_lbl.text = _t("ui.refining.natal.cap3_unlocked")
	else:
		cap_lbl.text = _t("ui.refining.natal.cap3_locked")
	cap_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cap_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	cap_lbl.add_theme_font_size_override(&"font_size", 14)
	cap_box.add_child(cap_lbl)
	sec_cur.add_child(cap_box)

	# Selected candidate preview
	var sec_cand: VBoxContainer = _make_section(_r4_col, _t("ui.refining.natal.candidate_heading"), false)
	var cand: Dictionary = _find_artifact(selected_natal_id)
	if cand.is_empty():
		_add_ink_line(sec_cand, _t("ui.refining.natal.choose_candidate"), 14)
	else:
		var cand_slot: String = str(cand.get("active_slot", ""))
		_add_ink_line(sec_cand, _t("ui.refining.natal.candidate_target", {
			"name": str(cand.get("name", selected_natal_id)),
			"slot": _slot_label(cand_slot) if cand_slot != "" else _t("ui.refining.natal.unslotted_slot"),
			"atk": int(cand.get("attack", 0)),
			"def": int(cand.get("defense", 0)),
		}), 16)
		_add_ink_line(sec_cand, _t("ui.refining.natal.candidate_cost"), 14)
		_add_ink_line(sec_cand, _t("ui.refining.natal.candidate_step9b"), 14)
		if nid != "" and nid != selected_natal_id:
			var warn_sw := PanelContainer.new()
			warn_sw.name = "NatalSwitchWarning"
			warn_sw.add_theme_stylebox_override(&"panel", Illustrated.recess(WARN_BANNER_BG, WARN_BANNER_BORDER, 1, 6.0, 2))
			var wl := Label.new()
			wl.text = _t("ui.refining.natal.switch_warning", {
				"tenure": format_natal_tenure(n_seasons, _loc()),
				"pct": "%.1f" % n_pct,
			})
			wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			wl.add_theme_color_override(&"font_color", Illustrated.INK)
			wl.add_theme_font_size_override(&"font_size", 14)
			warn_sw.add_child(wl)
			sec_cand.add_child(warn_sw)


# --- R5 Pinned Commit Bar + Confirm-in-Place + 7-Tier Precedence ----------------------------------------------

func _refresh_commit_bar() -> void:
	if _r5_bar == null or not is_instance_valid(_r5_bar):
		return
	_kill_tween(_confirm_tween)
	_confirm_tween = null
	_kill_tween(_refusal_tween)
	_refusal_tween = null
	for ch in _r5_bar.get_children():
		_r5_bar.remove_child(ch)
		ch.queue_free()

	var comp: bool = is_compact_layout()
	_r5_bar.add_theme_stylebox_override(&"panel", Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 8.0 if not comp else 6.0, 3))

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 5)
	_r5_bar.add_child(vbox)

	# Transient refusal strip (2 s hold; 2 px border for Godot 4.7 non-feathered clarity)
	_refusal_strip = PanelContainer.new()
	_refusal_strip.name = "RefusalStrip"
	_refusal_strip.visible = false
	_refusal_strip.add_theme_stylebox_override(&"panel", Illustrated.recess(WARN_BANNER_BG, _bad_ink(), 2, 5.0, 2))
	_refusal_label = Label.new()
	_refusal_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_refusal_label.add_theme_color_override(&"font_color", _bad_ink())
	_refusal_label.add_theme_font_size_override(&"font_size", 14)
	_refusal_strip.add_child(_refusal_label)
	vbox.add_child(_refusal_strip)

	# Inline Confirm in place (never times out, never a popup; 100 ms ease-out or 0 ms Reduced Motion)
	if is_confirm_armed():
		var cbox := PanelContainer.new()
		cbox.name = "ConfirmInPlaceBox"
		cbox.add_theme_stylebox_override(&"panel", Illustrated.recess(WARN_BANNER_BG, WARN_BANNER_BORDER, 2, 6.0, 2))
		vbox.add_child(cbox)
		var cc := VBoxContainer.new()
		cc.add_theme_constant_override(&"separation", 5)
		cbox.add_child(cc)
		var cl := Label.new()
		cl.name = "ConfirmPromptLabel"
		cl.text = str(_armed_confirm.get("text", _t("ui.refining.confirm.default_prompt")))
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cl.add_theme_color_override(&"font_color", Illustrated.INK)
		cl.add_theme_font_size_override(&"font_size", 14)
		cc.add_child(cl)
		var crow := HBoxContainer.new()
		crow.add_theme_constant_override(&"separation", 8)
		cc.add_child(crow)
		var ok_btn := Button.new()
		ok_btn.name = "ConfirmCommitBtn"
		ok_btn.text = _t("ui.refining.confirm.btn")
		ok_btn.theme_type_variation = &"CommitButton"
		ok_btn.custom_minimum_size = Vector2(100, 36)
		_attach_brass_hover(ok_btn)
		ok_btn.pressed.connect(_execute_confirmed_commit)
		crow.add_child(ok_btn)
		var cancel_btn := Button.new()
		cancel_btn.name = "CancelCommitBtn"
		cancel_btn.text = _t("ui.common.cancel")
		cancel_btn.custom_minimum_size = Vector2(90, 36)
		_attach_brass_hover(cancel_btn)
		cancel_btn.pressed.connect(_disarm_confirm)
		crow.add_child(cancel_btn)
		_play_confirm_enter(cbox)
		if bool(_armed_confirm.get("focus_cancel", false)):
			focus_later(cancel_btn)
		else:
			focus_later(ok_btn)
		return

	var blocker: String = resolve_commit_blocker()
	var can_commit: bool = (blocker == "")

	var bar_row := HFlowContainer.new()
	bar_row.add_theme_constant_override(&"h_separation", 10)
	bar_row.add_theme_constant_override(&"v_separation", 4)
	vbox.add_child(bar_row)

	if comp and tab_idx != TAB_NATAL:
		var p_pct: float = float(_preview.get("p_refine", 0.0)) * 100.0
		var ft: int = int(_preview.get("fuel_total", 0))
		var sum_l := Label.new()
		sum_l.name = "CompactSummaryPill"
		sum_l.text = _t("ui.refining.commit.compact_summary", {
			"pct": "%.1f" % p_pct,
			"fuel": _fmt_int(ft),
		})
		sum_l.add_theme_color_override(&"font_color", Illustrated.INK)
		sum_l.add_theme_font_size_override(&"font_size", 14)
		bar_row.add_child(sum_l)

	if _busy_job:
		_busy_label = Label.new()
		_busy_label.name = "BusyStatusLabel"
		_busy_label.text = _t("ui.refining.commit.busy_attuning") if tab_idx == TAB_NATAL else _t("ui.refining.commit.busy_forging")
		_busy_label.theme_type_variation = &"RowLabel"
		_busy_label.add_theme_color_override(&"font_color", Illustrated.GILT)
		_busy_label.add_theme_font_size_override(&"font_size", 16)
		bar_row.add_child(_busy_label)
	else:
		_busy_label = null

	var commit_btn := Button.new()
	commit_btn.name = "CommitButton"
	commit_btn.custom_minimum_size = Vector2(220, 44)
	commit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label_txt: String = _commit_button_label()
	if can_commit:
		commit_btn.text = label_txt
		commit_btn.theme_type_variation = &"CommitButton"
		commit_btn.disabled = false
		commit_btn.accessibility_name = label_txt
		_attach_brass_hover(commit_btn)
		TooltipLayer.set_tip(commit_btn, {"title": label_txt, "summary": _t("ui.refining.commit.tip_summary")})
		commit_btn.pressed.connect(_on_commit_pressed)
	else:
		commit_btn.text = "%s — %s" % [label_txt, blocker]
		commit_btn.disabled = true
		_style_disabled_button(commit_btn)
		commit_btn.accessibility_name = _t("ui.refining.commit.unavailable_a11y", {"reason": blocker})
		TooltipLayer.set_tip(commit_btn, {"title": _t("ui.refining.commit.cannot_proceed"), "summary": blocker})
	bar_row.add_child(commit_btn)

	if not can_commit and not _busy_job:
		var reason_l := Label.new()
		reason_l.name = "BlockerReasonLabel"
		reason_l.text = blocker
		reason_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		reason_l.add_theme_color_override(&"font_color", DISABLED_TEXT)
		reason_l.add_theme_font_size_override(&"font_size", 14)
		vbox.add_child(reason_l)


## Resolves the exact top-precedence disabled reason following the 7-tier order (AC-2 / refining-window.md Section 6):
## (1) Busy -> (2) event_waiting -> (3) < 50% focus -> (4) Realm / Level / Forge / W4 / Seat Tier ->
## (5) Eligibility -> (6) Materials / Catalyst -> (7) linh thạch.
func resolve_commit_blocker() -> String:
	# Tier 1: Busy
	if _busy_job:
		return _t("ui.refining.blocker.busy")
	var locks_d: Dictionary = Dictionary(view.get("locks", {}))
	# Tier 2: event_waiting (Look-only)
	if locked or bool(locks_d.get("event_waiting", false)):
		return _t("ui.refining.blocker.event_waiting")
	# Tier 3: < 50% focus (Rule 9 Group 3)
	if not bool(locks_d.get("can_timed_action", true)) or float(locks_d.get("focus_yield_share", 1.0)) < 0.50 - 1e-6:
		return _t("ui.refining.blocker.low_focus")

	var crafter: Dictionary = Dictionary(view.get("crafter", {}))
	var seat: Dictionary = Dictionary(view.get("seat", {}))
	var realm_i: int = int(crafter.get("realm_index", 0))
	var kd_lv: int = int(crafter.get("level", 0))
	var lt_have: int = int(crafter.get("linh_thach", 0))

	# Tier 4: Realm / Khí Đạo Level / Forge / W4 / Seat Tier
	if tab_idx == TAB_FORGE:
		if tier > realm_i:
			return _t("ui.refining.blocker.realm_tier", {"tier": tier})
	elif tab_idx == TAB_BLUEPRINTS:
		var bp: Dictionary = _find_blueprint(selected_blueprint_id)
		if bp.is_empty():
			return _t("ui.refining.blocker.select_blueprint")
		if tier > realm_i:
			return _t("ui.refining.blocker.realm_tier", {"tier": tier})
		if kd_lv < int(bp.get("min_level", 0)):
			return _t("ui.refining.blocker.khidao_level", {"lv": int(bp.get("min_level", 0))})
	elif tab_idx == TAB_UPGRADE:
		var art: Dictionary = _find_artifact(selected_artifact_id)
		if art.is_empty():
			return _t("ui.refining.blocker.no_artifact")
		if sub_mode == SUB_TIER_RAISE:
			if use_commission:
				var cr: String = _commission_disable_reason(seat, art, _loc())
				if cr != "":
					return cr
			else:
				if int(art.get("tier", 0)) + 1 > realm_i:
					return _t("ui.refining.blocker.realm_raise_tier", {"tier": int(art.get("tier", 0)) + 1})
		else:
			if int(art.get("tier", 0)) > realm_i:
				return _t("ui.refining.blocker.realm_tier", {"tier": int(art.get("tier", 0))})

	# Tier 5: Eligibility
	if tab_idx == TAB_BLUEPRINTS:
		var bp2: Dictionary = _find_blueprint(selected_blueprint_id)
		if not bool(bp2.get("known", false)):
			return _t("ui.refining.blocker.blueprint_unknown")
		if tier < int(bp2.get("min_tier", 0)):
			return _t("ui.refining.blocker.blueprint_min_tier", {"tier": int(bp2.get("min_tier", 0))})
	elif tab_idx == TAB_UPGRADE:
		var art2: Dictionary = _find_artifact(selected_artifact_id)
		var u_why: String = _upgrade_ineligibility_reason(art2)
		if u_why != "":
			return u_why
	elif tab_idx == TAB_NATAL:
		var nat_c: Dictionary = _find_artifact(selected_natal_id)
		if nat_c.is_empty():
			return _t("ui.refining.blocker.natal_select")
		if bool(nat_c.get("is_natal", false)):
			return _t("ui.refining.natal.already_attuned")
		if bool(nat_c.get("is_zero_stat", false)):
			return _t("ui.refining.natal.jewellery_blocked")
		if str(nat_c.get("active_slot", "")) == "":
			return _t("ui.refining.natal.unslotted_blocked")
		if not bool(nat_c.get("can_attune_natal", false)):
			return _t("ui.refining.natal.ineligible")
		return ""

	# Tier 6: Materials / Catalyst
	var v_struct: int = int(_preview.get("v_struct", 0))
	var v_req: int = int(_preview.get("v_req", 0))
	var min_r: int = int(_preview.get("min_rarity", 1))
	if v_req > 0 and v_struct < v_req:
		return _t("ui.refining.blocker.need_v_struct", {"need": v_req - v_struct, "min_r": min_r})
	var p_code: String = str(_preview.get("code", ""))
	if not bool(_preview.get("ok", false)) and p_code in ["missing_catalyst", "catalyst_missing", "low_rarity_material", "forbidden_material", "insufficient_materials", "bad_quantity"]:
		var p_reason: String = str(_preview.get("reason", ""))
		return p_reason if p_reason != "" else _t("ui.refining.blocker.materials_not_met")

	# Tier 7: linh thạch
	var fuel_tot: int = int(_preview.get("fuel_total", 0))
	if lt_have < fuel_tot:
		return _t("ui.refining.blocker.need_lt", {"need": _fmt_int(fuel_tot - lt_have)})

	# Authoritative fallback if backend check refused for any other reason
	if not bool(_preview.get("ok", true)):
		var rsn: String = str(_preview.get("reason", ""))
		if rsn != "":
			return rsn
	return ""


func _on_commit_pressed() -> void:
	if _busy_job:
		return
	var blocker: String = resolve_commit_blocker()
	if blocker != "":
		_show_refusal(blocker)
		return
	var payload: Dictionary = _build_commit_action()
	var confirm_info: Dictionary = _check_confirm_reasons()
	if bool(confirm_info.get("required", false)):
		_armed_confirm = {
			"action": str(payload.action),
			"args": Array(payload.args),
			"text": str(confirm_info.text),
			"focus_cancel": bool(confirm_info.focus_cancel),
		}
		_announce_assertive(_t("ui.refining.confirm.announce", {"text": str(confirm_info.text)}))
		_refresh_commit_bar()
		return
	_dispatch_commit(str(payload.action), Array(payload.args))


func _execute_confirmed_commit() -> void:
	if _busy_job or _armed_confirm.is_empty():
		return
	var act: String = str(_armed_confirm.get("action", ""))
	var args: Array = Array(_armed_confirm.get("args", []))
	_armed_confirm = {}
	_dispatch_commit(act, args)


func _disarm_confirm() -> void:
	_armed_confirm = {}
	_refresh_commit_bar()
	var cbtn: Control = _r5_bar.find_child("CommitButton", true, false) as Control
	if cbtn != null:
		focus_later(cbtn)


func _dispatch_commit(action: String, args: Array) -> void:
	_last_action_verb = action
	_last_action_tab = tab_idx
	set_busy(true)
	action_requested.emit(action, args)


func _build_commit_action() -> Dictionary:
	var mats_arr: Array = []
	var keys: Array = selected_mats.keys()
	keys.sort()
	for iid in keys:
		var q: int = int(selected_mats[iid])
		if q > 0:
			mats_arr.append({"item_id": str(iid), "qty": q})
	match tab_idx:
		TAB_FORGE:
			var opts := {"bound": forge_bound_mode, "mats": mats_arr}
			if tie_break_elem != "":
				opts["tie_break_elem"] = tie_break_elem
			if variant_elem != "":
				opts["variant_elem"] = variant_elem
			return {"action": "custom_forge", "args": [selected_base_id, tier, opts]}
		TAB_BLUEPRINTS:
			return {"action": "named_forge", "args": [selected_blueprint_id, tier, {"mats": mats_arr}]}
		TAB_UPGRADE:
			if sub_mode == SUB_TIER_RAISE:
				var verb: String = "commission_tier_raise" if use_commission else "tier_raise"
				return {"action": verb, "args": [selected_artifact_id, {"mats": mats_arr}]}
			elif sub_mode == SUB_TEMPER_A:
				var opts_a := {"mats": mats_arr}
				if locked_affix_id != "":
					opts_a["lock_affix_id"] = locked_affix_id
				return {"action": "temper_affixes", "args": [selected_artifact_id, opts_a]}
			else:
				return {"action": "elevate_grade", "args": [selected_artifact_id, {"mats": mats_arr}]}
		TAB_NATAL:
			return {"action": "attune_natal", "args": [selected_natal_id]}
	return {"action": "", "args": []}


func _check_confirm_reasons() -> Dictionary:
	var reasons: PackedStringArray = []
	var focus_cancel: bool = false
	var natal: Dictionary = Dictionary(view.get("natal", {}))
	if tab_idx == TAB_NATAL:
		var cur_nid: String = str(natal.get("natal_item_id", ""))
		if cur_nid != "" and cur_nid != selected_natal_id:
			var n_s: int = int(natal.get("natal_seasons", 0))
			var n_pct: float = float(natal.get("natal_bonus_pct", 0.0))
			reasons.append(_t("ui.refining.confirm.natal_switch", {
				"tenure": format_natal_tenure(n_s, _loc()),
				"pct": "%.1f" % n_pct,
			}))
			focus_cancel = true
	else:
		var min_r: int = int(_preview.get("min_rarity", 1))
		var has_high_r: bool = false
		for iid in selected_mats:
			var m: Dictionary = _find_material(str(iid))
			if int(m.get("rarity", 0)) > min_r:
				has_high_r = true
				break
		if has_high_r:
			reasons.append(_t("ui.refining.confirm.high_rarity", {"min_r": min_r}))
		if float(_preview.get("rho", 0.0)) >= 2.0:
			reasons.append(_t("ui.refining.confirm.high_rho", {"rho": "%.2f" % float(_preview.get("rho", 0.0))}))
		if tab_idx == TAB_FORGE and forge_bound_mode:
			reasons.append(_t("ui.refining.confirm.personal_bind"))
		elif tab_idx == TAB_BLUEPRINTS:
			reasons.append(_t("ui.refining.confirm.blueprint_bind"))
		elif tab_idx == TAB_UPGRADE and (sub_mode == SUB_TIER_RAISE or sub_mode == SUB_TEMPER_B):
			reasons.append(_t("ui.refining.confirm.reforge_bind"))
	if reasons.is_empty():
		return {"required": false, "text": "", "focus_cancel": false}
	var ft: int = int(_preview.get("fuel_total", 0))
	var cost_s: String = _t("ui.refining.confirm.cost_lt", {"cost": _fmt_int(ft)}) if tab_idx != TAB_NATAL else _t("ui.refining.confirm.cost_natal")
	return {
		"required": true,
		"text": _t("ui.refining.confirm.line", {"reasons": " ".join(reasons), "cost": cost_s}),
		"focus_cancel": focus_cancel,
	}


# --- R6 Post-Attempt Result Card Overlay ----------------------------------------------------------------------

func _build_r6_overlay() -> void:
	if _r6_overlay != null and is_instance_valid(_r6_overlay):
		if _r6_overlay.get_parent() != null:
			_r6_overlay.get_parent().remove_child(_r6_overlay)
		_r6_overlay.queue_free()
	var res: Dictionary = _result_card
	var outcome: String = str(res.get("outcome_kind", res.get("outcome", "success")))
	var is_natal_res: bool = (outcome == "natal_attuned") or int(res.get("tab_idx", tab_idx)) == TAB_NATAL
	var is_crit: bool = (outcome == "crit") or bool(res.get("crit", false))
	var leveled_up: bool = bool(res.get("leveled_up", false))

	_r6_overlay = Control.new()
	_r6_overlay.name = "R6Overlay"
	_r6_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_r6_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_workbench_root.add_child(_r6_overlay)

	var dim := ColorRect.new()
	dim.name = "R6Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_r6_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_r6_overlay.add_child(center)

	var card := PanelContainer.new()
	card.name = "R6ResultCard"
	var card_w: float = 520.0 if is_compact_layout() else 620.0
	card.custom_minimum_size = Vector2(card_w, 0)
	var border_col: Color = CRIT_SEAL_INK if is_crit else (_good_ink() if outcome == "safe_fail" else (_bad_ink() if outcome == "cracked_billet" else Illustrated.BRASS))
	card.add_theme_stylebox_override(&"panel", Illustrated.box(Illustrated.PAPER, border_col, 3 if (is_crit or outcome in ["safe_fail", "cracked_billet"]) else 2, 12.0, 4))
	center.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 8)
	card.add_child(col)

	# Outcome heading
	var head_txt: String = _t("ui.refining.r6.head_success")
	var head_col: Color = _good_ink()
	match outcome:
		"crit":
			head_txt = _t("ui.refining.r6.head_crit")
			head_col = CRIT_SEAL_INK
		"safe_fail":
			head_txt = _t("ui.refining.r6.head_safe_fail")
			head_col = Illustrated.INK
		"cracked_billet":
			head_txt = _t("ui.refining.r6.head_cracked")
			head_col = Illustrated.INK
		"natal_attuned":
			head_txt = _t("ui.refining.r6.head_natal")
			head_col = _good_ink()

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override(&"separation", 8)
	col.add_child(head_row)

	var hlbl := Label.new()
	hlbl.name = "R6OutcomeHeading"
	hlbl.text = head_txt
	hlbl.theme_type_variation = &"TitleLabel"
	hlbl.focus_mode = Control.FOCUS_ALL
	hlbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hlbl.add_theme_color_override(&"font_color", head_col)
	head_row.add_child(hlbl)

	var seal_ref: PanelContainer = null
	if is_crit:
		var seal := PanelContainer.new()
		seal.name = "KhiVanCritSeal"
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal.add_theme_stylebox_override(&"panel", Illustrated.recess(CRIT_SEAL_BG, CRIT_SEAL_INK, 2, 4.0, 3))
		var sl := Label.new()
		sl.text = _t("ui.refining.r6.pill_crit")
		sl.theme_type_variation = &"RowLabel"
		sl.add_theme_color_override(&"font_color", CRIT_SEAL_INK)
		sl.add_theme_font_size_override(&"font_size", 14)
		seal.add_child(sl)
		head_row.add_child(seal)
		seal_ref = seal
	elif outcome == "safe_fail":
		var sf_pill := _make_dark_badge(_t("ui.refining.r6.pill_safe_fail"), _good_ink())
		sf_pill.name = "SafeFailureSeal"
		sf_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head_row.add_child(sf_pill)
	elif outcome == "cracked_billet":
		var cb_pill := _make_dark_badge(_t("ui.refining.r6.pill_cracked"), _bad_ink())
		cb_pill.name = "CrackedBilletSeal"
		cb_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head_row.add_child(cb_pill)

	if outcome == "safe_fail":
		var sf_box := PanelContainer.new()
		sf_box.name = "SafeFailureOutcomeBanner"
		sf_box.add_theme_stylebox_override(&"panel", Illustrated.recess(_good_bg(), _good_ink(), 2, 7.0, 3))
		var sf_l := Label.new()
		sf_l.text = _t("ui.refining.r6.banner_safe_fail")
		sf_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sf_l.add_theme_color_override(&"font_color", _good_ink())
		sf_l.add_theme_font_size_override(&"font_size", 14)
		sf_box.add_child(sf_l)
		col.add_child(sf_box)
	elif outcome == "cracked_billet":
		var cb_box := PanelContainer.new()
		cb_box.name = "CrackedBilletBanner"
		cb_box.add_theme_stylebox_override(&"panel", Illustrated.recess(WARN_BANNER_BG, _bad_ink(), 2, 7.0, 3))
		var cb_l := Label.new()
		cb_l.text = _t("ui.refining.r6.banner_cracked")
		cb_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cb_l.add_theme_color_override(&"font_color", Illustrated.INK)
		cb_l.add_theme_font_size_override(&"font_size", 14)
		cb_box.add_child(cb_l)
		col.add_child(cb_box)

	# Khí Đạo Level Up banner (Tabs 1–3 when leveled_up == true)
	if leveled_up and not is_natal_res:
		var lv_box := PanelContainer.new()
		lv_box.name = "R6LevelUpBanner"
		lv_box.add_theme_stylebox_override(&"panel", Illustrated.recess(_good_bg(), _good_ink(), 2, 6.0, 3))
		var lv_l := Label.new()
		lv_l.text = _t("ui.refining.r6.level_up", {
			"old": int(res.get("old_level", 0)),
			"new": int(res.get("new_level", 0)),
		})
		lv_l.theme_type_variation = &"HeadingLabel"
		lv_l.add_theme_color_override(&"font_color", _good_ink())
		lv_box.add_child(lv_l)
		col.add_child(lv_box)

	_play_r6_enter(dim, card)
	if is_crit:
		_play_crit_highlight(card, seal_ref)

	# Body (scrollable if long)
	var body_col := VBoxContainer.new()
	body_col.name = "R6Body"
	body_col.add_theme_constant_override(&"separation", 5)
	col.add_child(body_col)

	if is_natal_res:
		# Tab 4 Natal Bond Attuned variant: hides p_refine / fuel / XP / [Forge Again]
		var iid_n: String = str(res.get("item_id", selected_natal_id))
		var art_n: Dictionary = _find_artifact(iid_n)
		var nm_n: String = str(art_n.get("name", str(res.get("item_name", iid_n))))
		_add_ink_line(body_col, _t("ui.refining.r6.natal_treasure", {"name": nm_n}), 16)
		_add_ink_line(body_col, _t("ui.refining.r6.natal_state"), 14)
		if bool(Dictionary(view.get("natal", {})).get("has_cap_3", false)):
			_add_ink_line(body_col, _t("ui.refining.r6.natal_cap3"), 14)
		if bool(res.get("previous_natal_reset", false)) or bool(res.get("switching", false)):
			_add_ink_line(body_col, _t("ui.refining.r6.natal_prev_reset"), 14)
	else:
		# Tabs 1–3: roll summary, item card/diff, burned fuel, XP
		var chance_pct: float = float(res.get("chance", res.get("p_refine", 0.0))) * 100.0
		var roll_l := Label.new()
		roll_l.name = "R6RollSummary"
		roll_l.text = _t("ui.refining.r6.odds", {"pct": "%.1f" % chance_pct})
		roll_l.add_theme_color_override(&"font_color", Illustrated.INK)
		roll_l.add_theme_font_size_override(&"font_size", 14)
		body_col.add_child(roll_l)

		var item_card: Variant = res.get("item_card", null)
		if item_card is Dictionary and not (item_card as Dictionary).is_empty():
			body_col.add_child(ItemCardView.build_header(item_card as Dictionary, card_w - 32.0, true, null, null, true))
		elif str(res.get("item_id", "")) != "":
			var art_r: Dictionary = _find_artifact(str(res.get("item_id", "")))
			var nm_r: String = str(art_r.get("name", str(res.get("item_id", ""))))
			_add_ink_line(body_col, _t("ui.refining.r6.treasure_name", {"name": nm_r}), 16)

		var fuel_b: int = int(res.get("fuel_burned", res.get("fuel", 0)))
		var comm_f: int = int(res.get("commission_fee", 0))
		var fuel_l := Label.new()
		fuel_l.name = "R6FuelSummary"
		if comm_f > 0:
			fuel_l.text = _t("ui.refining.r6.burned_with_fee", {"fuel": _fmt_int(fuel_b), "fee": _fmt_int(comm_f)})
		else:
			fuel_l.text = _t("ui.refining.r6.burned_fuel", {"fuel": _fmt_int(fuel_b)})
		fuel_l.add_theme_color_override(&"font_color", Illustrated.INK)
		fuel_l.add_theme_font_size_override(&"font_size", 14)
		body_col.add_child(fuel_l)

		var xp_g: float = float(res.get("xp_gained", 0.0))
		var xp_l := Label.new()
		xp_l.name = "R6XpSummary"
		xp_l.text = _t("ui.refining.r6.xp_gained", {"xp": int(xp_g)})
		xp_l.add_theme_color_override(&"font_color", Illustrated.INK)
		xp_l.add_theme_font_size_override(&"font_size", 14)
		body_col.add_child(xp_l)

		var lines: Array = Array(res.get("lines", []))
		if not lines.is_empty():
			_add_ink_line(body_col, str(lines[0]), 14)

	# Action buttons pinned at bottom of R6
	var btn_row := HFlowContainer.new()
	btn_row.name = "R6Buttons"
	btn_row.add_theme_constant_override(&"h_separation", 8)
	btn_row.add_theme_constant_override(&"v_separation", 6)
	col.add_child(btn_row)

	# Always-enabled [Back to Workbench] across ALL 4 tabs
	var back_wb := Button.new()
	back_wb.name = "R6BackBtn"
	back_wb.text = _t("ui.refining.r6.back_workbench")
	back_wb.custom_minimum_size = Vector2(150, 38)
	back_wb.disabled = false
	back_wb.pressed.connect(dismiss_result_card)
	btn_row.add_child(back_wb)

	var focus_ring: Array = [hlbl, back_wb]

	# [Forge Again] strictly on Tabs 1–3 only (omitted on Tab 4 Natal Bond Attuned)
	if not is_natal_res:
		var again_blocker: String = resolve_commit_blocker()
		var again_btn := Button.new()
		again_btn.name = "R6ForgeAgainBtn"
		again_btn.custom_minimum_size = Vector2(140, 38)
		if again_blocker == "":
			again_btn.text = _t("ui.refining.r6.forge_again")
			again_btn.theme_type_variation = &"CommitButton"
			again_btn.disabled = false
			again_btn.pressed.connect(dismiss_result_card)
		else:
			again_btn.text = "%s — %s" % [_t("ui.refining.r6.forge_again"), again_blocker]
			again_btn.disabled = true
			_style_disabled_button(again_btn)
			TooltipLayer.set_tip(again_btn, {"title": _t("ui.refining.r6.cannot_forge_again"), "summary": again_blocker})
		btn_row.add_child(again_btn)
		focus_ring.append(again_btn)

	var ret_btn := Button.new()
	ret_btn.name = "R6ReturnBtn"
	ret_btn.text = _t("ui.refining.r6.return_abode") if return_to == "abode" else _t("ui.refining.r6.return_map")
	ret_btn.custom_minimum_size = Vector2(140, 38)
	ret_btn.pressed.connect(func():
		dismiss_result_card()
		back_requested.emit(return_to))
	btn_row.add_child(ret_btn)
	focus_ring.append(ret_btn)

	# Modal focus trap inside R6
	for i in focus_ring.size():
		var cur_c: Control = focus_ring[i] as Control
		var nxt_c: Control = focus_ring[(i + 1) % focus_ring.size()] as Control
		var prv_c: Control = focus_ring[(i - 1 + focus_ring.size()) % focus_ring.size()] as Control
		cur_c.focus_next = cur_c.get_path_to(nxt_c)
		cur_c.focus_previous = cur_c.get_path_to(prv_c)
	focus_later(back_wb)


func _play_confirm_enter(cbox: PanelContainer) -> void:
	_kill_tween(_confirm_tween)
	_confirm_tween = null
	var dur: float = motion_duration(MOTION_CONFIRM_SEC)
	_record_motion("confirm_in_place", MOTION_CONFIRM_SEC, dur, 0.0)
	if dur <= 0.0 or not is_inside_tree():
		cbox.modulate.a = 1.0
		return
	cbox.modulate.a = 0.0
	cbox.offset_transform_enabled = true
	cbox.offset_transform_position = Vector2(0.0, 2.0)
	_confirm_tween = create_tween()
	_confirm_tween.set_parallel(true)
	_confirm_tween.tween_property(cbox, "modulate:a", 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_confirm_tween.tween_property(cbox, "offset_transform_position", Vector2.ZERO, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_confirm_tween.chain().tween_callback(func():
		if is_instance_valid(cbox):
			cbox.offset_transform_enabled = false)


func _play_r6_enter(dim: ColorRect, card: PanelContainer) -> void:
	_kill_tween(_r6_enter_tween)
	_r6_enter_tween = null
	var dur: float = motion_duration(MOTION_R6_OPEN_SEC)
	_record_motion("r6_open", MOTION_R6_OPEN_SEC, dur, 0.0)
	if dur <= 0.0 or not is_inside_tree():
		dim.color.a = 0.35
		card.modulate.a = 1.0
		return
	dim.color.a = 0.0
	card.modulate.a = 0.0
	_r6_enter_tween = create_tween()
	_r6_enter_tween.set_parallel(true)
	_r6_enter_tween.tween_property(dim, "color:a", 0.35, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_r6_enter_tween.tween_property(card, "modulate:a", 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _play_crit_highlight(card: PanelContainer, seal: PanelContainer = null) -> void:
	_kill_tween(_crit_pulse_tween)
	_crit_pulse_tween = null
	if is_reduced_motion():
		# Reduced Motion (Art Bible §7.7 & Section 10): static 1,000 ms gilt #5E4316 rim colour shift + instant seal stamp, 0 flashes
		card.set_meta(&"crit_mode", "reduced_static_rim")
		card.modulate = Color(1.0, 1.0, 1.0, 1.0)
		var static_sb: StyleBoxFlat = Illustrated.box(Illustrated.PAPER, CRIT_SEAL_INK, 4, 12.0, 4)
		card.add_theme_stylebox_override(&"panel", static_sb)
		if seal != null and is_instance_valid(seal):
			seal.add_theme_stylebox_override(&"panel", Illustrated.recess(CRIT_SEAL_BG, CRIT_SEAL_INK, 3, 4.0, 3))
		_record_motion("khi_van_crit_reduced_rim", MOTION_CRIT_REDUCED_HOLD_SEC, MOTION_CRIT_REDUCED_HOLD_SEC, 0.0)
		if is_inside_tree():
			_crit_pulse_tween = create_tween()
			_crit_pulse_tween.tween_interval(MOTION_CRIT_REDUCED_HOLD_SEC)
			_crit_pulse_tween.tween_callback(func():
				if is_instance_valid(card):
					card.add_theme_stylebox_override(&"panel", Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 12.0, 4)))
	else:
		# Normal Motion (Art Bible §7.7): single non-looping 120 ms white-core brighten + 180 ms ease-out pulse (<= 1 flash, <= 3/s)
		card.set_meta(&"crit_mode", "normal_pulse")
		var total_s: float = MOTION_CRIT_BRIGHTEN_SEC + MOTION_CRIT_PULSE_SEC
		_record_motion("khi_van_crit_pulse", total_s, total_s, 1.0)
		if is_inside_tree():
			_crit_pulse_tween = create_tween()
			_crit_pulse_tween.tween_property(card, "modulate", Color(1.14, 1.11, 1.04, 1.0), MOTION_CRIT_BRIGHTEN_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			_crit_pulse_tween.tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), MOTION_CRIT_PULSE_SEC).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# --- Keyboard & Gamepad Input Handling (AC-2) -----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var text_active: bool = is_text_input_active(owner_ctl)

	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		var fk: Key = ke.physical_keycode
		if is_result_card_open():
			if fk == KEY_F6:
				var bk: Control = _r6_overlay.find_child("R6BackBtn", true, false) as Control if _r6_overlay != null else null
				if bk != null:
					bk.grab_focus()
				get_viewport().set_input_as_handled()
			return
		if ke.ctrl_pressed and fk == KEY_TAB:
			var step_t: int = -1 if ke.shift_pressed else 1
			select_tab(posmod(tab_idx + step_t, 4))
			get_viewport().set_input_as_handled()
			return
		if ke.ctrl_pressed and fk == KEY_F and _search_edit != null and is_instance_valid(_search_edit):
			_search_edit.grab_focus()
			get_viewport().set_input_as_handled()
			return
		if ke.ctrl_pressed and fk == KEY_C:
			DisplayServer.clipboard_set(_preview_target_title())
			_show_toast(_t("ui.refining.toast.copied"))
			get_viewport().set_input_as_handled()
			return
		if fk == KEY_F6:
			_jump_zone(-1 if ke.shift_pressed else 1)
			get_viewport().set_input_as_handled()
			return
		if not text_active and not ke.ctrl_pressed and not ke.alt_pressed:
			match fk:
				KEY_1:
					select_tab(TAB_FORGE)
					get_viewport().set_input_as_handled()
					return
				KEY_2:
					select_tab(TAB_BLUEPRINTS)
					get_viewport().set_input_as_handled()
					return
				KEY_3:
					select_tab(TAB_UPGRADE)
					get_viewport().set_input_as_handled()
					return
				KEY_4:
					select_tab(TAB_NATAL)
					get_viewport().set_input_as_handled()
					return
				KEY_HOME:
					_jump_section(0)
					get_viewport().set_input_as_handled()
					return
				KEY_END:
					_jump_section(-1)
					get_viewport().set_input_as_handled()
					return
	elif event is InputEventJoypadButton and event.is_pressed() and not event.is_echo():
		var jb := event as InputEventJoypadButton
		match jb.button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				if not is_result_card_open():
					select_tab(posmod(tab_idx - 1, 4))
					get_viewport().set_input_as_handled()
			JOY_BUTTON_RIGHT_SHOULDER:
				if not is_result_card_open():
					select_tab(posmod(tab_idx + 1, 4))
					get_viewport().set_input_as_handled()
			JOY_BUTTON_X:
				if not is_result_card_open() and tab_idx != TAB_NATAL:
					run_autofill()
					get_viewport().set_input_as_handled()
			JOY_BUTTON_B:
				if not cancel_inline():
					back_requested.emit(return_to)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_RIGHT_STICK:
				inspect_mode = not inspect_mode
				_show_toast(_t("ui.refining.toast.inspect_on") if inspect_mode else _t("ui.refining.toast.inspect_off"))
				get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if jm.axis_value > 0.6 and not is_result_card_open():
			if jm.axis == JOY_AXIS_TRIGGER_LEFT:
				_step_section(-1)
				get_viewport().set_input_as_handled()
			elif jm.axis == JOY_AXIS_TRIGGER_RIGHT:
				_step_section(1)
				get_viewport().set_input_as_handled()


func _on_joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected and is_visible_in_tree():
		_show_toast(_t("ui.refining.toast.controller_disconnected"))


func _jump_zone(dir: int) -> void:
	if _zone_stops.is_empty():
		return
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var idx: int = -1
	for i in _zone_stops.size():
		var zc: Control = _zone_stops[i] as Control
		if zc != null and is_instance_valid(zc) and (zc == owner_ctl or zc.is_ancestor_of(owner_ctl)):
			idx = i
			break
	var next_i: int = posmod(idx + dir, _zone_stops.size())
	var target: Control = _zone_stops[next_i] as Control
	if target != null and is_instance_valid(target):
		target.grab_focus()


func _all_section_headings() -> Array:
	var out: Array = []
	out.append_array(_r3_headings)
	out.append_array(_r4_headings)
	return out


func _jump_section(pos: int) -> void:
	var hs: Array = _all_section_headings()
	if hs.is_empty():
		return
	var h: Control = hs[0] if pos == 0 else hs[-1]
	if is_instance_valid(h):
		h.grab_focus()


func _step_section(dir: int) -> void:
	var hs: Array = _all_section_headings()
	if hs.is_empty():
		return
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var idx: int = 0
	for i in hs.size():
		if hs[i] == owner_ctl:
			idx = i
			break
	var next_h: Control = hs[clampi(idx + dir, 0, hs.size() - 1)] as Control
	if is_instance_valid(next_h):
		next_h.grab_focus()


# --- AccessKit Announcements & Feedback Strips ----------------------------------------------------------------

func _announce_polite(msg: String) -> void:
	_live_polite.text = msg


func _announce_assertive(msg: String) -> void:
	_live_assertive.text = msg


func _queue_stepper_announcement() -> void:
	var p_pct: float = float(_preview.get("p_refine", 0.0)) * 100.0
	var ft: int = int(_preview.get("fuel_total", 0))
	var vs: int = int(_preview.get("v_struct", 0))
	var vr: int = int(_preview.get("v_req", 0))
	var rho: float = float(_preview.get("rho", 0.0))
	_pending_polite_text = _t("ui.refining.announce.stepper", {
		"pct": "%.1f" % p_pct,
		"fuel": _fmt_int(ft),
		"v_struct": vs,
		"v_req": vr,
		"rho": "%.2f" % rho,
	})
	if _stepper_live_timer != null and is_inside_tree():
		_stepper_live_timer.start()
	else:
		_flush_polite_announcement()


func _flush_polite_announcement() -> void:
	if _pending_polite_text != "":
		_announce_polite(_pending_polite_text)
		_pending_polite_text = ""


func _announce_r6_outcome(res: Dictionary) -> void:
	var outcome: String = str(res.get("outcome_kind", "success"))
	if outcome == "natal_attuned":
		var iid_n: String = str(res.get("item_id", selected_natal_id))
		var nm: String = str(_find_artifact(iid_n).get("name", iid_n))
		_announce_assertive(_t("ui.refining.announce.natal_attuned", {"name": nm}))
	else:
		var lv_s: String = _t("ui.refining.announce.level_up", {"lv": int(res.get("new_level", 0))}) if bool(res.get("leveled_up", false)) else ""
		_announce_assertive(_t("ui.refining.announce.r6_outcome", {
			"outcome": _t_dyn(outcome),
			"fuel": _fmt_int(int(res.get("fuel_burned", 0))),
			"lv": lv_s,
		}))


func _show_refusal(msg: String) -> void:
	_announce_assertive(_t("ui.refining.announce.refusal", {"msg": msg}))
	if _refusal_strip != null and is_instance_valid(_refusal_strip) and _refusal_label != null:
		_kill_tween(_refusal_tween)
		_refusal_tween = null
		_refusal_label.text = msg
		_refusal_strip.visible = true
		var dur: float = motion_duration(MOTION_BANNER_IN_SEC)
		_record_motion("refusal_in", MOTION_BANNER_IN_SEC, dur, 0.0)
		if dur > 0.0 and is_inside_tree():
			_refusal_strip.modulate.a = 0.0
			_refusal_tween = create_tween()
			_refusal_tween.tween_property(_refusal_strip, "modulate:a", 1.0, dur)
		else:
			_refusal_strip.modulate.a = 1.0
		if _refusal_timer != null and is_inside_tree():
			_refusal_timer.start()


func _fade_out_refusal() -> void:
	if _refusal_strip == null or not is_instance_valid(_refusal_strip):
		return
	_kill_tween(_refusal_tween)
	_refusal_tween = null
	var dur: float = motion_duration(MOTION_BANNER_OUT_SEC)
	if dur > 0.0 and is_inside_tree():
		_refusal_tween = create_tween()
		_refusal_tween.tween_property(_refusal_strip, "modulate:a", 0.0, dur)
		_refusal_tween.tween_callback(func():
			if is_instance_valid(_refusal_strip):
				_refusal_strip.visible = false
				_refusal_strip.modulate.a = 1.0)
	else:
		_refusal_strip.visible = false
		_refusal_strip.modulate.a = 1.0


func _show_toast(msg: String) -> void:
	_announce_polite(msg)
	if _toast_strip != null and is_instance_valid(_toast_strip) and _toast_label != null:
		_kill_tween(_toast_tween)
		_toast_tween = null
		_toast_label.text = msg
		_toast_strip.visible = true
		var dur: float = motion_duration(MOTION_BANNER_IN_SEC)
		_record_motion("toast_in", MOTION_BANNER_IN_SEC, dur, 0.0)
		if dur > 0.0 and is_inside_tree():
			_toast_strip.modulate.a = 0.0
			_toast_tween = create_tween()
			_toast_tween.tween_property(_toast_strip, "modulate:a", 1.0, dur)
		else:
			_toast_strip.modulate.a = 1.0
		if _toast_timer != null and is_inside_tree():
			_toast_timer.start()


func _fade_out_toast() -> void:
	if _toast_strip == null or not is_instance_valid(_toast_strip):
		return
	_kill_tween(_toast_tween)
	_toast_tween = null
	var dur: float = motion_duration(MOTION_BANNER_OUT_SEC)
	if dur > 0.0 and is_inside_tree():
		_toast_tween = create_tween()
		_toast_tween.tween_property(_toast_strip, "modulate:a", 0.0, dur)
		_toast_tween.tween_callback(func():
			if is_instance_valid(_toast_strip):
				_toast_strip.visible = false
				_toast_strip.modulate.a = 1.0)
	else:
		_toast_strip.visible = false
		_toast_strip.modulate.a = 1.0


# --- Shared UI Helpers & Styling ------------------------------------------------------------------------------

func _make_section(parent: Control, title: String, is_r3: bool) -> VBoxContainer:
	var col: VBoxContainer = Illustrated.inset(parent, "", true)
	var h := Label.new()
	h.text = title
	h.theme_type_variation = &"RowLabel"
	h.focus_mode = Control.FOCUS_ALL
	h.accessibility_name = title
	h.add_theme_color_override(&"font_color", Illustrated.INK)
	h.add_theme_font_size_override(&"font_size", 14)
	col.add_child(h)
	var rule := ColorRect.new()
	rule.color = Color(Illustrated.SEPIA, 0.50)
	rule.custom_minimum_size = Vector2(0, 2)   # Godot 4.7 non-feathered divider compensation
	col.add_child(rule)
	if is_r3:
		_r3_headings.append(h)
	else:
		_r4_headings.append(h)
	return col


func _add_search_box(parent: Control, placeholder: String) -> void:
	var le := LineEdit.new()
	le.name = "SearchInput"
	le.placeholder_text = placeholder
	le.text = search_text
	le.clear_button_enabled = true
	le.custom_minimum_size = Vector2(0, 34)
	le.accessibility_name = placeholder
	le.text_changed.connect(func(t: String):
		search_text = t
		_rebuild_workbench()
		if _search_edit != null and is_instance_valid(_search_edit):
			_search_edit.grab_focus()
			_search_edit.caret_column = t.length())
	parent.add_child(le)
	_search_edit = le


func _add_tier_selector(parent: Control, min_tier: int, realm_index: int) -> void:
	var trow := HFlowContainer.new()
	trow.name = "TierSelector"
	trow.add_theme_constant_override(&"h_separation", 6)
	trow.add_theme_constant_override(&"v_separation", 4)
	parent.add_child(trow)
	var lbl := Label.new()
	lbl.text = _t("ui.refining.tier_label")
	lbl.theme_type_variation = &"RowLabel"
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	lbl.add_theme_font_size_override(&"font_size", 14)
	trow.add_child(lbl)
	for t in (_max_tier() + 1):
		var b := Button.new()
		b.name = "Tier_%d" % t
		b.custom_minimum_size = Vector2(54, 34)
		var locked_low: bool = t < min_tier
		var locked_high: bool = t > realm_index
		var is_sel: bool = (tier == t)
		b.toggle_mode = true
		b.button_pressed = is_sel
		if locked_low or locked_high:
			b.text = "T%d [L]" % t
			b.disabled = true
			_style_disabled_button(b)
			var why: String = _t("ui.refining.blocker.blueprint_min_tier", {"tier": min_tier}) if locked_low else _t("ui.refining.tier_locked_realm", {"tier": t})
			TooltipLayer.set_tip(b, {"title": _t("ui.refining.tier_tip_title", {"tier": t}), "summary": why})
		else:
			b.text = "● T%d" % t if is_sel else "T%d" % t
			_style_chip_button(b, is_sel)
			b.pressed.connect(func():
				tier = t
				_armed_confirm = {}
				_rebuild_workbench())
		trow.add_child(b)


static func _add_ink_line(parent: Control, text: String, fs: int = 14) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override(&"font_color", Illustrated.INK)
	l.add_theme_font_size_override(&"font_size", fs)
	parent.add_child(l)
	return l


static func _make_dark_badge(text: String, border_col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.043, 0.051, 0.063, 0.90)   # #0B0D10 Art Bible §7.6
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	p.add_theme_stylebox_override(&"panel", sb)
	var l := Label.new()
	l.text = text
	l.add_theme_color_override(&"font_color", ELEMENT_CORE_WHITE)
	l.add_theme_font_size_override(&"font_size", 12)
	p.add_child(l)
	return p


func _attach_brass_hover(b: Button) -> void:
	var wr: WeakRef = weakref(b)
	var on_enter := func():
		var btn: Button = wr.get_ref() as Button
		if btn == null or not is_instance_valid(btn) or btn.disabled:
			return
		var dur: float = motion_duration(MOTION_HOVER_SEC)
		_record_motion("brass_hover", MOTION_HOVER_SEC, dur, 0.0)
		if btn.has_meta(&"_hover_tween"):
			var prev: Variant = btn.get_meta(&"_hover_tween")
			if prev is Tween and (prev as Tween).is_valid():
				(prev as Tween).kill()
		if dur > 0.0 and btn.is_inside_tree():
			var tw: Tween = btn.create_tween()
			tw.tween_property(btn, "modulate", Color(1.08, 1.05, 1.0, 1.0), dur).set_trans(Tween.TRANS_LINEAR)
			btn.set_meta(&"_hover_tween", tw)
		else:
			btn.modulate = Color(1.08, 1.05, 1.0, 1.0)
	var on_exit := func():
		var btn: Button = wr.get_ref() as Button
		if btn == null or not is_instance_valid(btn):
			return
		var dur: float = motion_duration(MOTION_HOVER_SEC)
		if btn.has_meta(&"_hover_tween"):
			var prev: Variant = btn.get_meta(&"_hover_tween")
			if prev is Tween and (prev as Tween).is_valid():
				(prev as Tween).kill()
		if dur > 0.0 and btn.is_inside_tree():
			var tw: Tween = btn.create_tween()
			tw.tween_property(btn, "modulate", Color(1.0, 1.0, 1.0, 1.0), dur).set_trans(Tween.TRANS_LINEAR)
			btn.set_meta(&"_hover_tween", tw)
		else:
			btn.modulate = Color(1.0, 1.0, 1.0, 1.0)
	b.mouse_entered.connect(on_enter)
	b.focus_entered.connect(on_enter)
	b.mouse_exited.connect(on_exit)
	b.focus_exited.connect(on_exit)


static func _style_tab_button(b: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#40291B") if active else Color("#2A1A12")
	sb.border_color = Illustrated.BRASS if active else Illustrated.BRASS_DIM
	sb.set_border_width_all(2)   # 2 px rim compensates for Godot 4.7 non-feathered lines
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	var sb_hover := sb.duplicate() as StyleBoxFlat
	sb_hover.border_color = Illustrated.BRASS.lightened(0.18)
	sb_hover.bg_color = sb.bg_color.lightened(0.08)
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", sb_hover)
	b.add_theme_stylebox_override(&"pressed", sb)
	b.add_theme_stylebox_override(&"hover_pressed", sb_hover)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF0CC"))
	b.add_theme_color_override(&"font_pressed_color", Color("#F6E2B3"))
	b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF0CC"))
	b.add_theme_color_override(&"font_focus_color", Illustrated.BONE)
	b.add_theme_font_size_override(&"font_size", 15)


static func _style_chip_button(b: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#2A1A12") if active else Illustrated.PAPER_TILE
	sb.border_color = Illustrated.BRASS if active else Illustrated.BRASS_DIM
	sb.set_border_width_all(2 if active else 1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	var sb_hover := sb.duplicate() as StyleBoxFlat
	sb_hover.border_color = Illustrated.BRASS if active else Illustrated.GILT
	sb_hover.bg_color = sb.bg_color.lightened(0.06) if active else Color("#E9DBB8")
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", sb_hover)
	b.add_theme_stylebox_override(&"pressed", sb)
	b.add_theme_stylebox_override(&"hover_pressed", sb_hover)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	var fg: Color = Illustrated.BONE if active else Illustrated.INK
	b.add_theme_color_override(&"font_color", fg)
	b.add_theme_color_override(&"font_hover_color", fg)
	b.add_theme_color_override(&"font_pressed_color", fg)
	b.add_theme_color_override(&"font_hover_pressed_color", fg)
	b.add_theme_color_override(&"font_focus_color", fg)
	b.add_theme_font_size_override(&"font_size", 14)


static func _style_radio_button(b: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#EFE2BE") if active else Illustrated.PAPER_TILE
	sb.border_color = Illustrated.GILT if active else Illustrated.BRASS_DIM
	sb.set_border_width_all(2 if active else 1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	var sb_hover := sb.duplicate() as StyleBoxFlat
	sb_hover.border_color = Illustrated.GILT
	sb_hover.bg_color = Color("#F3E7C8") if active else Color("#E5D5AE")
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", sb_hover)
	b.add_theme_stylebox_override(&"pressed", sb)
	b.add_theme_stylebox_override(&"hover_pressed", sb_hover)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.INK)
	b.add_theme_color_override(&"font_hover_color", Illustrated.INK)
	b.add_theme_color_override(&"font_pressed_color", Illustrated.INK)
	b.add_theme_color_override(&"font_hover_pressed_color", Illustrated.INK)
	b.add_theme_color_override(&"font_focus_color", Illustrated.INK)
	b.add_theme_font_size_override(&"font_size", 14)


static func _style_list_row_button(b: Button, selected: bool) -> void:
	_style_radio_button(b, selected)


static func _style_disabled_button(b: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = DISABLED_BG
	sb.border_color = DISABLED_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	b.add_theme_stylebox_override(&"disabled", sb)
	b.add_theme_color_override(&"font_disabled_color", DISABLED_TEXT)
	b.add_theme_font_size_override(&"font_size", 14)


# --- Domain Formatting & Rule Helpers (UI Presentation Only) --------------------------------------------------

static func _base_matches_role(bd: Dictionary, rk: String) -> bool:
	if rk == "" or rk == "all":
		return true
	var roles: Array = Array(bd.get("roles", []))
	var primary: String = str(bd.get("role", ""))
	if rk == "jewellery":
		return roles.has("ring") or roles.has("necklace") or primary in ["ring", "necklace"] or bool(bd.get("is_zero_stat", false))
	if rk == "utility":
		return roles.has("utility") or primary == "utility" or (not roles.has("weapon") and not roles.has("body_gear") and not roles.has("ward_gear") and not roles.has("ring") and not roles.has("necklace"))
	return roles.has(rk) or primary == rk


static func _pretty_role(bd: Dictionary, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var r: String = str(bd.get("role", ""))
	if loc == null:
		return r if r != "" else "utility"
	match r:
		"weapon": return loc.t("ui.refining.role.weapon")
		"body_gear": return loc.t("ui.refining.role.armour")
		"ward_gear": return loc.t("ui.refining.role.ward_gear")
		"ring", "necklace": return loc.t("ui.refining.role.jewellery")
		"utility": return loc.t("ui.refining.role.utility")
	return HudReadouts.t_dyn(r, loc) if r != "" else loc.t("ui.refining.role.utility")


func _sub_mode_title() -> String:
	match sub_mode:
		SUB_TIER_RAISE, SUB_TEMPER_A, SUB_TEMPER_B:
			return _sub_mode_label(sub_mode)
	return _t("ui.refining.sub.default")


func _upgrade_ineligibility_reason(a: Dictionary) -> String:
	if a.is_empty():
		return _t("ui.refining.blocker.no_artifact")
	match sub_mode:
		SUB_TIER_RAISE:
			if bool(a.get("is_zero_stat", false)):
				return _t("ui.refining.inelig.zero_stat_jewellery")
			if int(a.get("tier", 0)) >= 4:
				return _t("ui.refining.inelig.max_tier")
			if str(a.get("base_id", "")) == "":
				return _t("ui.refining.inelig.no_base")
			if not bool(a.get("can_tier_raise", false)):
				return _t("ui.refining.inelig.higher_realm")
		SUB_TEMPER_A:
			if str(a.get("named", "")) != "" or bool(a.get("unique", false)):
				return _t("ui.refining.inelig.named_temper")
			if Array(a.get("affixes", [])).is_empty():
				return _t("ui.refining.inelig.no_affixes")
			if not bool(a.get("can_temper_a", false)):
				return _t("ui.refining.inelig.higher_realm")
		SUB_TEMPER_B:
			if str(a.get("named", "")) != "" or bool(a.get("unique", false)):
				return _t("ui.refining.inelig.named_elevate")
			var cap_b: int = mini(4, int(a.get("tier", 0)) + 2)
			if int(a.get("grade", 0)) >= cap_b:
				return _t("ui.refining.inelig.grade_cap", {"cap": _grade_word(cap_b)})
			if not bool(a.get("can_temper_b", false)):
				return _t("ui.refining.inelig.higher_realm")
	return ""


static func _seat_w4_badge_text(seat: Dictionary, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var reason: String = str(seat.get("commission_refusal_reason", "")).to_lower()
	var emb: String = str(seat.get("embargo_state", "open")).to_lower()
	if reason.contains("closed") or emb == "closed":
		return loc.t("ui.refining.seat.badge_closed") if loc != null else "Closed"
	if reason.contains("hostile") or float(seat.get("standing", 0.0)) <= -30.0:
		return loc.t("ui.refining.seat.badge_hostile") if loc != null else "Hostile"
	if reason.contains("embargo") or emb == "embargoed":
		return loc.t("ui.refining.seat.badge_embargoed") if loc != null else "Embargoed"
	return ""


static func _seat_forge_tip(seat: Dictionary, loc_override: Loc = null) -> Dictionary:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var flv: int = int(seat.get("forge_level", 0))
	var smt: int = int(seat.get("seat_max_tier", 0))
	var why: String = _commission_disable_reason(seat, {}, loc)
	if flv <= 0:
		return {
			"title": loc.t("ui.refining.seat.tip_none_title") if loc != null else "No Forge",
			"summary": loc.t("ui.refining.seat.tip_none_summary") if loc != null else "",
		}
	return {
		"title": loc.t("ui.refining.seat.tip_lv_title", {"lv": flv}) if loc != null else ("Lv %d Forge" % flv),
		"fact": loc.t("ui.refining.seat.tip_max_tier", {"tier": smt}) if loc != null else ("Max tier %d" % smt),
		"summary": (loc.t("ui.refining.seat.tip_avail_summary") if loc != null else "") if why == "" else why,
	}


static func _commission_disable_reason(seat: Dictionary, art: Dictionary, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var flv: int = int(seat.get("forge_level", 0))
	if flv <= 0:
		return loc.t("ui.refining.commission.need_forge") if loc != null else "Need forge"
	var reason: String = str(seat.get("commission_refusal_reason", "")).to_lower()
	var emb: String = str(seat.get("embargo_state", "open")).to_lower()
	var st: float = float(seat.get("standing", 0.0))
	var is_mem: bool = bool(seat.get("is_member", false))
	if reason.contains("closed") or emb == "closed":
		return loc.t("ui.refining.commission.refuse_closed") if loc != null else "Closed"
	if reason.contains("hostile") or st <= -30.0:
		return loc.t("ui.refining.commission.refuse_hostile") if loc != null else "Hostile"
	if (reason.contains("embargo") or emb == "embargoed") and not is_mem:
		return loc.t("ui.refining.commission.refuse_embargoed") if loc != null else "Embargoed"
	if not bool(seat.get("commission_allowed", false)):
		if loc == null:
			return reason if reason != "" else "Unavailable"
		return loc.t("ui.refining.commission.refuse_other", {
			"reason": HudReadouts.t_dyn(reason, loc) if reason != "" else loc.t("ui.refining.commission.unavailable_reason"),
		})
	if not art.is_empty():
		var next_t: int = int(art.get("tier", 0)) + 1
		var max_t: int = int(seat.get("seat_max_tier", 0))
		if next_t > max_t:
			return loc.t("ui.refining.commission.exceeds_cap", {"tier": max_t}) if loc != null else ("Exceeds cap %d" % max_t)
	return ""


func _preview_target_title() -> String:
	match tab_idx:
		TAB_FORGE:
			var b: Dictionary = _find_base(selected_base_id)
			return _t("ui.refining.preview.target_forge", {
				"name": str(b.get("name", selected_base_id)),
				"tier": tier,
				"mode": _t("ui.refining.forge_mode.personal_short") if forge_bound_mode else _t("ui.refining.forge_mode.unbound_short"),
			})
		TAB_BLUEPRINTS:
			var bp: Dictionary = _find_blueprint(selected_blueprint_id)
			return _t("ui.refining.preview.target_blueprint", {
				"name": str(bp.get("name", selected_blueprint_id)),
				"tier": tier,
			})
		TAB_UPGRADE:
			var a: Dictionary = _find_artifact(selected_artifact_id)
			var mode_s: String = _t("ui.refining.sub.master_commission") if (sub_mode == SUB_TIER_RAISE and use_commission) else _sub_mode_title()
			return "%s · %s" % [str(a.get("name", selected_artifact_id)), mode_s]
		TAB_NATAL:
			var n: Dictionary = _find_artifact(selected_natal_id)
			return _t("ui.refining.preview.target_natal", {"name": str(n.get("name", selected_natal_id))})
	return _t("ui.refining.window_title")


func _commit_button_label() -> String:
	match tab_idx:
		TAB_FORGE:
			return _t("ui.refining.commit.btn_forge", {"fuel": _fmt_int(int(_preview.get("fuel_total", 0)))})
		TAB_BLUEPRINTS:
			return _t("ui.refining.commit.btn_blueprint", {"fuel": _fmt_int(int(_preview.get("fuel_total", 0)))})
		TAB_UPGRADE:
			var ft: int = int(_preview.get("fuel_total", 0))
			if sub_mode == SUB_TIER_RAISE:
				var key: String = "ui.refining.commit.btn_commission" if use_commission else "ui.refining.commit.btn_raise_tier"
				return _t("ui.refining.commit.btn_commission" if use_commission else "ui.refining.commit.btn_raise_tier", {"fuel": _fmt_int(ft)})
			elif sub_mode == SUB_TEMPER_A:
				return _t("ui.refining.commit.btn_temper_a", {"fuel": _fmt_int(ft)})
			else:
				return _t("ui.refining.commit.btn_elevate_b", {"fuel": _fmt_int(ft)})
		TAB_NATAL:
			return _t("ui.refining.commit.btn_natal")
	return _t("ui.refining.commit.btn_default")


func _collect_advisories() -> Array:
	var out: Array = []
	for raw_a in Array(_preview.get("advisories", [])):
		var k: String = str(raw_a)
		match k:
			"advisory.refining.zero_stat_jewellery_high_tier":
				out.append(_t("ui.refining.advisory.zero_stat_jewellery"))
			"advisory.refining.personal_bound_no_deliver_gift":
				out.append(_t("ui.refining.advisory.personal_bound"))
			_:
				var l: Loc = _loc()
				if k != "":
					out.append(l.t(k) if (l != null and l.has_key(k)) else _t_dyn(k))
	if float(_preview.get("rho", 0.0)) >= 2.0:
		out.append(_t("ui.refining.advisory.high_rho", {"rho": "%.2f" % float(_preview.get("rho", 0.0))}))
	return out


static func _delta_text(d: float, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var fmt: LocaleFormat = loc.fmt if loc != null else LocaleFormat.new()
	if d > 0.01:
		return "▲ +%s" % str(fmt.format_breakdown_step({"op": "=", "value": d, "after": d}).get("value_text", "0"))
	if d < -0.01:
		return "▼ −%s" % str(fmt.format_breakdown_step({"op": "=", "value": absf(d), "after": absf(d)}).get("value_text", "0"))
	return "="


func _fallback_preview() -> Dictionary:
	# Pure display fallback when preview_reader is unset (fixture screenshots)
	var base: Dictionary = _find_base(selected_base_id)
	var is_zero: bool = bool(base.get("is_zero_stat", false))
	var v_struct: int = 0
	var v_cat: int = 0
	var min_r: int = clampi(tier + 1, 1, 4)
	for iid in selected_mats:
		var m: Dictionary = _find_material(str(iid))
		var q: int = int(selected_mats[iid])
		var bv: int = int(m.get("base_value", 50))
		if int(m.get("rarity", 1)) >= min_r:
			v_struct += q * bv
		else:
			v_cat += q * bv
	var v_reqs: Array = [100, 220, 450, 800, 1400]
	var v_req: int = int(v_reqs[clampi(tier, 0, v_reqs.size() - 1)])
	var rho: float = float(v_struct) / float(maxi(1, v_req))
	var advs: Array = []
	if tab_idx == TAB_FORGE and is_zero and tier > 2:
		advs.append("advisory.refining.zero_stat_jewellery_high_tier")
	if tab_idx == TAB_FORGE and forge_bound_mode:
		advs.append("advisory.refining.personal_bound_no_deliver_gift")
	return {
		"ok": v_struct >= v_req or tab_idx == TAB_NATAL,
		"code": "" if v_struct >= v_req else "insufficient_materials",
		"reason": "" if v_struct >= v_req else "Needs more structural value",
		"tier": tier,
		"p_refine": 0.873,
		"p_breakdown": {
			"label": "Success Chance",
			"total": 87.3,
			"steps": [
				{"label": "Base difficulty (T2)", "op": "=", "value": 75.0, "after": 75.0},
				{"label": "Khí Đạo Lv.6 & Kim 60", "op": "+", "value": 8.0, "after": 83.0},
				{"label": "Địa Hỏa Lò Lv.2", "op": "+", "value": 4.3, "after": 87.3},
			],
		},
		"v_struct": v_struct,
		"v_cat": v_cat,
		"v_req": v_req,
		"min_rarity": min_r,
		"rho": rho,
		"rho_bonus_pp": 4.2 if rho > 1.0 else 0.0,
		"base_elem": "kim",
		"element": variant_elem if variant_elem != "" else (tie_break_elem if tie_break_elem != "" else "kim"),
		"tied_elems": ["kim", "hoa"] if selected_mats.size() >= 2 else [],
		"eligible_variants": ["phong", "loi"] if tab_idx == TAB_FORGE else [],
		"origin_market": "Bắc Thành",
		"grade_cap": 4,
		"grade_probs": [0.0, 0.456, 0.242, 0.196, 0.106],
		"p_crit": 0.075,
		"affix_weights": {"liet": 3.0, "thiet_bich": 3.0, "nguyen_to": 3.0},
		"diff": {
			"before": {"tier": 1, "grade": 2, "attack": 64.0, "defense": 0.0, "value": 920},
			"after": {"tier": 2, "grade": 2, "attack": 118.0, "defense": 0.0, "value": 2480},
		} if tab_idx == TAB_UPGRADE else {},
		"fuel_total": 1730 if forge_bound_mode else 4832,
		"fuel_burn_craft": 1730 if forge_bound_mode else 4832,
		"fuel_commission_fee": 950 if _current_op() == "commission" else 0,
		"fuel_payee_label": "refining_commission",
		"fuel_breakdown": {"hoa_purity": 60.0, "furnace_level_eff": 2, "fuel_cut": 0.178},
		"unbound_fuel": 4832,
		"personal_fuel": 1730,
		"xp_success": 140.0,
		"xp_fail": 70.0,
		"advisories": advs,
	}


## Display-only sample view for run-and-observe screenshot fixtures (AC-4).
static func sample_view() -> Dictionary:
	return {
		"context": {
			"place_id": "pl_home",
			"place_name": "Thanh Vân Cốc",
			"at_home": true,
			"furnace_level_eff": 2,
			"furnace_state": "active",
			"bonuses": {"rs": 8.0, "heat": 0.16, "cut_raw": 0.06},
		},
		"seat": {
			"forge_level": 2,
			"seat_max_tier": 3,
			"commission_allowed": true,
			"commission_refusal_reason": "",
			"embargo_state": "open",
			"is_member": true,
			"standing": 25.0,
		},
		"crafter": {
			"realm_index": 2,
			"linh_thach": 42850,
			"level": 6,
			"max_level": 9,
			"xp": 420.0,
			"xp_next": 700.0,
			"kim": 60.0,
			"hoa": 60.0,
			"rs_total": 12.0,
			"rgc": 0.18,
			"has_forge_scarred": true,
		},
		"locks": {
			"event_waiting": false,
			"focus_yield_share": 1.0,
			"season_time_used": 0.0,
			"can_timed_action": true,
			"can_free_action": true,
			"top_blocker_key": "",
		},
		"bases": [
			{"id": "phi_kiem", "name": "Phi Kiếm", "role": "weapon", "roles": ["weapon"], "icon_path": "res://assets/icons/items/artifact_phi_kiem.png", "base_value": 20, "attack": 22.0, "defense": 0.0, "is_zero_stat": false},
			{"id": "giap", "name": "Huyền Giáp", "role": "body_gear", "roles": ["body_gear"], "icon_path": "res://assets/icons/items/artifact_giap.png", "base_value": 22, "attack": 0.0, "defense": 24.0, "is_zero_stat": false},
			{"id": "chuong", "name": "Hộ Thân Chung", "role": "ward_gear", "roles": ["ward_gear"], "icon_path": "res://assets/icons/items/artifact_chuong.png", "base_value": 20, "attack": 0.0, "defense": 20.0, "is_zero_stat": false},
			{"id": "nhan", "name": "Linh Giới", "role": "ring", "roles": ["ring"], "icon_path": "res://assets/icons/items/missing_icon_placeholder.png", "base_value": 15, "attack": 0.0, "defense": 0.0, "is_zero_stat": true},
			{"id": "ho_lo", "name": "Tử Kim Hồ Lô", "role": "utility", "roles": ["utility"], "icon_path": "res://assets/icons/items/artifact_ho_lo.png", "base_value": 18, "attack": 0.0, "defense": 12.0, "is_zero_stat": false},
		],
		"blueprints": [
			{"id": "bt-fisher-sword", "name": "Hàn Giang Ngư Kiếm", "base_id": "phi_kiem", "role": "weapon", "icon_path": "res://assets/icons/items/named_blade-mirror-trace-sword.png", "base_value": 20, "attack": 30.0, "defense": 0.0, "grade": 2, "element": "thuy", "min_tier": 1, "min_level": 3, "known": true, "is_zero_stat": false, "source_hint_key": "sect.bang_tam"},
			{"id": "bt-crimson-bell", "name": "Xích Viêm Trấn Hồn Chung", "base_id": "chuong", "role": "ward_gear", "icon_path": "res://assets/icons/items/artifact_chuong.png", "base_value": 22, "attack": 0.0, "defense": 28.0, "grade": 3, "element": "hoa", "min_tier": 2, "min_level": 5, "known": false, "is_zero_stat": false, "source_hint_key": "sect.liet_hoa"},
		],
		"materials": [
			{"item_id": "m_han_thiet", "template_id": "han_thiet", "name": "Hàn Thiết", "kind": "material", "rarity": 3, "element": "kim", "resource_kind": "ore", "base_value": 65, "qty": 18, "origin_market": "Bắc Thành", "icon_path": "res://assets/icons/items/material_tinh_thiet.png", "eligible": true},
			{"item_id": "m_yeu_cot", "template_id": "yeu_vuong_cot", "name": "Yêu Vương Cốt", "kind": "material", "rarity": 3, "element": "hoa", "resource_kind": "beast_part", "base_value": 70, "qty": 6, "origin_market": "Nam Lĩnh", "icon_path": "res://assets/icons/items/missing_icon_placeholder.png", "eligible": true},
			{"item_id": "m_thuy_ngoc", "template_id": "thuy_linh_ngoc", "name": "Thủy Linh Ngọc", "kind": "material", "rarity": 1, "element": "thuy", "resource_kind": "crystal", "base_value": 18, "qty": 12, "origin_market": "Đông Hải", "icon_path": "res://assets/icons/items/material_tinh_thiet.png", "eligible": true},
		],
		"artifacts": [
			{"item_id": "a_natal_sword", "template_id": "bt-fisher-sword", "base_id": "phi_kiem", "name": "Thanh Phong Phi Kiếm", "kind": "artifact", "rarity": 4, "element": "kim", "tier": 1, "grade": 2, "attack": 64.0, "defense": 0.0, "bound": true, "unique": false, "named": "", "affixes": [{"id": "liet", "name": "Liệt (+18% ATK)"}, {"id": "nguyen_to", "name": "Kim Affinity (+12%)"}], "equipped": true, "active_slot": "weapon", "is_natal": true, "icon_path": "res://assets/icons/items/named_blade-mirror-trace-sword.png", "is_zero_stat": false, "can_tier_raise": true, "can_temper_a": true, "can_temper_b": true, "can_attune_natal": false, "can_discard": true},
			{"item_id": "a_ward_bell", "template_id": "chuong", "base_id": "chuong", "name": "Huyền Thiết Hộ Chung", "kind": "artifact", "rarity": 3, "element": "tho", "tier": 1, "grade": 1, "attack": 0.0, "defense": 52.0, "bound": false, "unique": false, "named": "", "affixes": [{"id": "thiet_bich", "name": "Thiết Bích (+16% DEF)"}], "equipped": true, "active_slot": "extra", "is_natal": false, "icon_path": "res://assets/icons/items/artifact_chuong.png", "is_zero_stat": false, "can_tier_raise": true, "can_temper_a": true, "can_temper_b": true, "can_attune_natal": true, "can_discard": false},
			{"item_id": "a_zero_ring", "template_id": "nhan", "base_id": "nhan", "name": "Ngọc Linh Giới", "kind": "artifact", "rarity": 3, "element": "thuy", "tier": 1, "grade": 2, "attack": 0.0, "defense": 0.0, "bound": false, "unique": false, "named": "", "affixes": [{"id": "tu_linh", "name": "Tụ Linh (+8% Regen)"}], "equipped": true, "active_slot": "ring", "is_natal": false, "icon_path": "res://assets/icons/items/named_blade-unbroken-edge-ring.png", "is_zero_stat": true, "can_tier_raise": false, "can_temper_a": true, "can_temper_b": true, "can_attune_natal": false, "can_discard": false},
		],
		"natal": {
			"natal_item_id": "a_natal_sword",
			"natal_item_card": {"header": {"name": "Thanh Phong Phi Kiếm", "icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png", "rarity": 4}},
			"natal_seasons": 14,
			"natal_paused": false,
			"natal_bonus_pct": 14.5,
			"natal_mult": 1.145,
			"has_single_artifact": true,
			"has_cap_3": true,
			"cap_3_slot_active": true,
		},
	}
