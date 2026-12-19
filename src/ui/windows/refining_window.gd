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
	["utility", "Utility"]
]
## Painted workshop icon IDs for the 4 main workbench tabs (R-2 / R-4; zero flat sym_* stickers).
const TAB_ICONS := {
	TAB_FORGE: "building:artifact_forge",
	TAB_BLUEPRINTS: "item:diagram_manual",
	TAB_UPGRADE: "item:artifact_bua_ren",
	TAB_NATAL: "badge_star_dao",
}
## Painted artifact icon IDs for role filter chips and TARGET & MODE base rows (R-2 / R-4).
const ROLE_ICONS := {
	"all": "building:artifact_forge",
	"weapon": "item:artifact_phi_kiem",
	"body_gear": "item:artifact_giap",
	"ward_gear": "item:artifact_chuong",
	"jewellery": "item:artifact_nhan",
	"ring": "item:artifact_nhan",
	"necklace": "item:artifact_ngoc_boi",
	"utility": "item:artifact_ho_lo",
}
## Painted workshop icon IDs for Tab 3 Upgrade & Temper sub-mode tabs.
const SUB_MODE_ICONS := {
	SUB_TIER_RAISE: "building:artifact_forge",
	SUB_TEMPER_A: "item:artifact_bua_ren",
	SUB_TEMPER_B: "badge_star_dao",
}

## Fallback player-facing affix display words matching assets/data/l10n/en/items_artifacts.json
## when [Loc] is uninjected (e.g., isolated unit tests).
const _AFFIX_FALLBACK_NAMES := {
	"liet": "Fierce",
	"kien": "Stalwart",
	"linh": "Spirit",
	"tu_khi": "Qi-Gathering",
	"ho_than": "Body-Guarding",
	"duong_sinh": "Vital",
	"tinh_tam": "Calm-Heart",
	"phuc_duyen": "Fortunate",
	"nguyen_to": "Elemental",
	"thiet_bich": "Iron-Wall",
	"cuong_cong": "Furious",
	"chi_mang": "Keen",
	"pha_sat": "Rending",
	"tat_phat": "Swift",
	"xuyen_giap": "Piercing",
	"pha_khang": "Shattering",
	"hoi_linh": "Flowing",
	"hoi_huyet": "Mending",
	"ho_the": "Aegis",
	"kim_than": "Iron-Body",
	"tich_the": "Potent",
	"truong_ton": "Lingering",
	"ngu_thu": "Beast-Tamer",
	"an_hon": "Soul-Ward",
}

## Canonical Art Bible §7.5 element hues — ALWAYS rendered on near-black #0B0D10 backing with near-white emblem core.
## Centralized in [RosewoodTheme] so Water #2A50E0 (3.08:1) and Darkness #8A3AB8 (3.13:1) never regress onto wood/tile.
const ELEMENT_CHIP_BG := RosewoodTheme.ELEMENT_CHIP_BG
const ELEMENT_CHIP_BORDER := RosewoodTheme.ELEMENT_CHIP_BORDER
const ELEMENT_CORE_WHITE := RosewoodTheme.ELEMENT_CORE_WHITE
const ELEMENT_META := RosewoodTheme.ELEMENT_HUES

## Grade / Rarity names & Art Bible §4 paper-surface ink colours (>= 5.5:1 on #E3D4AE parchment).
const GRADE_WORDS := ["Phàm", "Hạ", "Trung", "Thượng", "Cực"]
const GRADE_COLORS_PAPER := [Color("#2B2118"), Color("#14523B"), Color("#1F4580"), Color("#5E2A84"), Color("#5E4316")]
const GRADE_BAR_COLORS := [Color("#6B5B4A"), Color("#1F7A54"), Color("#2A5DA8"), Color("#7A3CA6"), Color("#A67724")]

const DISABLED_BG := Color("#CFC09A")
const DISABLED_BORDER := Color("#7A5C38")
const DISABLED_TEXT := Color("#594A3C")  # >= 5.2:1 muted ink on #E3D4AE/#CFC09A
const SAFE_SHIELD_BG := RosewoodTheme.SEMANTIC_GOOD_BG
const SAFE_SHIELD_INK := RosewoodTheme.SEMANTIC_GOOD_PAPER
const WARN_BANNER_BG := Color("#E8D2AA")
const WARN_BANNER_BORDER := Color("#8B5A1E")
const CRIT_SEAL_BG := Color("#E3D4AE")
const CRIT_SEAL_INK := Color("#5E4316")  # gilt on parchment (5.8:1; never #C9A25A on parchment)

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
## Optional pure-peek build delta callback: func(req: Dictionary) -> Dictionary (wired to GameQuery.build_delta; T1-04).
var build_delta_reader: Callable = Callable()
## Optional pure-peek Mode-A Masterwork Art Re-Attunement quote callback: func(item_id: String, opts: Dictionary) -> Dictionary (T1-06).
var reattune_quote_reader: Callable = Callable()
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
var forge_bound_mode: bool = false  # false = Unbound Tradeable (default), true = Personal Soul-Imprint
var use_commission: bool = false
var selected_mats: Dictionary = {}  # item_id -> qty_take: int
var locked_affix_id: String = ""
var tie_break_elem: String = ""
var variant_elem: String = ""
var role_filter: String = "all"
var bp_grade_filter: int = 0  # 0 = all, 1..3 = blueprint grade
var show_unknown_codex: bool = false
var search_text: String = ""
var return_to: String = "map"
var inspect_mode: bool = false

var _preview: Dictionary = {}
var _armed_confirm: Dictionary = {}  # {action, args, text, focus_cancel}
var _result_card: Dictionary = {}  # R6 overlay payload (empty when hidden)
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
var _r1_tabs: Control = null
var _r2_header: PanelContainer = null
var _r3_scroll: ScrollContainer = null
var _r3_col: VBoxContainer = null
var _r4_scroll: ScrollContainer = null
var _r4_col: VBoxContainer = null
var _r5_bar: PanelContainer = null
var _r6_overlay: Control = null
var _search_edit: LineEdit = null
var _live_polite: Label = null
var _live_assertive: Label = null
var _refusal_strip: PanelContainer = null
var _refusal_label: Label = null
var _toast_strip: PanelContainer = null
var _toast_label: Label = null
var _busy_label: Label = null

# Fast preview-update caches (avoid rebuilding R3 on stepper clicks -> <= 16 ms budget).
var _mat_qty_labels: Dictionary = {}  # item_id -> Label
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
	_UI.ctl(_workbench_root, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	add_child(_workbench_root)
	_live_polite = _UI.make_live_label(_workbench_root, "AccessKitPolite", AccessibilityServer.LIVE_POLITE)
	_live_assertive = _UI.make_live_label(_workbench_root, "AccessKitAssertive", AccessibilityServer.LIVE_ASSERTIVE)
	_stepper_live_timer = _UI.make_timer(self, 0.2, _flush_polite_announcement)
	_refusal_timer = _UI.make_timer(self, 2.0, _fade_out_refusal)
	_toast_timer = _UI.make_timer(self, 3.0, _fade_out_toast)


func _ready() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	_kill_all_motion_tweens()
	NonCombatVfxFx.cleanup_vfx_in(self)


## Clears cross-session workbench widgets, timers, tweens, overlays, and selection state on Load / New Game.
func reset_session() -> void:
	if _stepper_live_timer != null and is_instance_valid(_stepper_live_timer):
		_stepper_live_timer.stop()
	if _refusal_timer != null and is_instance_valid(_refusal_timer):
		_refusal_timer.stop()
	if _toast_timer != null and is_instance_valid(_toast_timer):
		_toast_timer.stop()
	_kill_all_motion_tweens()
	NonCombatVfxFx.cleanup_vfx_in(self)
	if _r6_overlay != null and is_instance_valid(_r6_overlay):
		if _r6_overlay.get_parent() != null:
			_r6_overlay.get_parent().remove_child(_r6_overlay)
		_r6_overlay.queue_free()
	_r6_overlay = null
	if _workbench_root != null and is_instance_valid(_workbench_root):
		_UI.clear(_workbench_root, [_live_polite, _live_assertive])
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


## Painted crest icon ID for FullScreenHost title bar (`assets/icons/buildings/artifact_forge.png`, zero flat grey anvil).
func window_icon_id() -> String:
	return "building:artifact_forge"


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
		"all":
			return _t("ui.refining.role.all")
		"weapon":
			return _t("ui.refining.role.weapon")
		"body_gear":
			return _t("ui.refining.role.armour")
		"ward_gear":
			return _t("ui.refining.role.ward_gear")
		"jewellery":
			return _t("ui.refining.role.jewellery")
		"utility":
			return _t("ui.refining.role.utility")
	return rk.capitalize()


func _sub_mode_label(sk: String) -> String:
	match sk:
		SUB_TIER_RAISE:
			return _t("ui.refining.sub.tier_raise")
		SUB_TEMPER_A:
			return _t("ui.refining.sub.temper_a")
		SUB_TEMPER_B:
			return _t("ui.refining.sub.temper_b")
	return _t("ui.refining.sub.default")


func _grade_word(g_idx: int) -> String:
	match clampi(g_idx, 0, 4):
		0:
			return _t("ui.refining.grade.ha")
		1:
			return _t("ui.refining.grade.trung")
		2:
			return _t("ui.refining.grade.thuong")
		3:
			return _t("ui.refining.grade.cuc")
		4:
			return _t("ui.refining.grade.tuyet")
	return _t("ui.refining.grade.ha")


func _rarity_word(rar: int) -> String:
	match clampi(rar, 1, 6):
		1:
			return _t("ui.refining.rarity.r1")
		2:
			return _t("ui.refining.rarity.r2")
		3:
			return _t("ui.refining.rarity.r3")
		4:
			return _t("ui.refining.rarity.r4")
		5:
			return _t("ui.refining.rarity.r5")
		6:
			return _t("ui.refining.rarity.r6")
	return _t("ui.refining.rarity.r1")


func _elem_label(elem_id: String) -> String:
	match elem_id:
		"kim":
			return _t("ui.refining.elem.kim")
		"moc":
			return _t("ui.refining.elem.moc")
		"thuy":
			return _t("ui.refining.elem.thuy")
		"hoa":
			return _t("ui.refining.elem.hoa")
		"tho":
			return _t("ui.refining.elem.tho")
		"loi":
			return _t("ui.refining.elem.loi")
		"bang":
			return _t("ui.refining.elem.bang")
		"phong":
			return _t("ui.refining.elem.phong")
	return _t_dyn(elem_id)


func _slot_label(slot_id: String) -> String:
	match slot_id:
		"weapon":
			return _t("ui.item_card.slot.weapon")
		"body_gear":
			return _t("ui.item_card.slot.body_gear")
		"ward_gear":
			return _t("ui.item_card.slot.ward_gear")
		"accessory", "ring":
			return _t("ui.item_card.slot.accessory")
		"necklace":
			return _t("ui.item_card.slot.necklace")
		"extra", "extra_1", "extra_2":
			return _t("ui.item_card.slot.extra")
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
	return _UI.is_reduced_motion(reduced_motion, os_reduce_animation_probe)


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
	var cb_changed: bool = colourblind != cb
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


func _record_motion(
	transition_name: String, requested_sec: float, applied_sec: float, flashes_per_sec: float = 0.0
) -> void:
	last_motion_log.append(
		{
			"name": transition_name,
			"reduced_motion": is_reduced_motion(),
			"requested_ms": int(roundf(requested_sec * 1000.0)),
			"applied_ms": int(roundf(applied_sec * 1000.0)),
			"flashes_per_sec": flashes_per_sec
		}
	)
	if last_motion_log.size() > 32:
		last_motion_log.pop_front()


func _kill_tween(t: Tween) -> void:
	if t != null and t.is_valid():
		t.kill()


func _kill_all_motion_tweens() -> void:
	_crit_pulse_tween = _UI.kill_tween(_crit_pulse_tween)
	_enter_tween = _UI.kill_tween(_enter_tween)
	_exit_tween = _UI.kill_tween(_exit_tween)
	_bar_tween = _UI.kill_tween(_bar_tween)
	_confirm_tween = _UI.kill_tween(_confirm_tween)
	_r6_enter_tween = _UI.kill_tween(_r6_enter_tween)
	_refusal_tween = _UI.kill_tween(_refusal_tween)
	_toast_tween = _UI.kill_tween(_toast_tween)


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
	_enter_tween.tween_property(_workbench_root, "modulate:a", 1.0, dur).set_custom_interpolator(UiMotion.ease_out)
	(
		_enter_tween
		. tween_property(_workbench_root, "offset_transform_position", Vector2.ZERO, dur)
		. set_custom_interpolator(UiMotion.ease_out)
	)
	_enter_tween.chain().tween_callback(
		func():
			if is_instance_valid(_workbench_root):
				_workbench_root.offset_transform_enabled = false
	)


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
	_exit_tween.tween_property(_workbench_root, "modulate:a", 0.0, dur).set_custom_interpolator(UiMotion.ease_out)
	_exit_tween.tween_callback(
		func():
			if is_instance_valid(_workbench_root):
				_workbench_root.modulate.a = 1.0
	)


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
			"focus_cancel": false
		}
	var iid: String = str(item.get("id", item.get("item_id", "")))
	if natal_item_id != "" and iid == natal_item_id:
		var nm: String = str(item.get("name", iid))
		var tenure: String = format_natal_tenure(natal_seasons, loc)
		return {
			"blocked": false,
			"needs_confirm": true,
			"reason": "",
			"confirm_text":
			loc.t(
				"ui.refining.outbound_natal_confirm", {"name": nm, "tenure": tenure, "pct": "%.1f" % natal_bonus_pct}
			),
			"focus_cancel": true
		}
	return {"blocked": false, "needs_confirm": false, "reason": "", "confirm_text": "", "focus_cancel": false}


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


## Resolves a localized player-facing affix display name for [param affix_id] from the Tier-2
## [code]items_artifacts[/code] overlay ([code]affix.<id>.word[/code]), falling back to
## [method HudReadouts.t_dyn] or humanized title-case when [Loc] is uninjected or an unknown key is passed.
static func affix_display_name(affix_id: String, loc_override: Loc = null) -> String:
	var aid: String = affix_id.strip_edges()
	if aid.is_empty():
		return ""
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null:
		var doc: Dictionary = l.load_overlay_document("items_artifacts")
		var recs: Dictionary = Dictionary(doc.get("records", {}))
		var rec_key: String = "affix." + aid
		if recs.has(rec_key):
			var resolved: String = l.resolve_data("items_artifacts", rec_key, "word")
			if not resolved.is_empty() and not resolved.begins_with("[MISSING:"):
				return resolved
	var dyn: String = HudReadouts.t_dyn(aid, l)
	if dyn != aid and not dyn.is_empty():
		return dyn
	if _AFFIX_FALLBACK_NAMES.has(aid):
		return str(_AFFIX_FALLBACK_NAMES[aid])
	return aid.replace("_", " ").capitalize()


static func _fmt_int(v: int, loc_override: Loc = null) -> String:
	return HudReadouts.stones_text(float(v), loc_override)


static func _personal_savings_text(sav: int, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if loc == null:
		return ""
	if sav > 0:
		return loc.t("ui.refining.personal_savings_lt", {"lt": _fmt_int(sav, loc)})
	if loc.has_key("ui.refining.personal_savings_t2_note"):
		return loc.t("ui.refining.personal_savings_t2_note")
	return loc.t("ui.refining.personal_savings_no_diff")


## Builds an Art Bible §7.5 element chip strictly backed by near-black #0B0D10 with near-white emblem core + ink label.
static func make_element_chip(
	elem_id: String, show_word: bool = true, extra_text: String = "", cb: bool = false, loc_override: Loc = null
) -> HBoxContainer:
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


## Fires a non-blocking additive furnace ember / molten-gold burst over the refining workbench
## without disturbing motion telemetry logs or layout geometry.
func play_forge_result_vfx(is_crit: bool = false, is_failure: bool = false) -> Control:
	var rm: bool = is_reduced_motion()
	if is_crit:
		return NonCombatVfxFx.play_radial_celebration(
			self,
			Vector2(0.5, 0.44),
			Color(0.98, 0.78, 0.26, 1.0),
			NonCombatVfxFx.TEX_GOLDEN_FURNACE,
			rm,
			"NonCombatVfxRefiningCrit",
			true
		)
	if is_failure:
		return NonCombatVfxFx.play_radial_celebration(
			self,
			Vector2(0.5, 0.46),
			Color(0.66, 0.30, 0.20, 1.0),
			"",
			true,
			"NonCombatVfxRefiningEmber"
		)
	return NonCombatVfxFx.play_radial_celebration(
		self,
		Vector2(0.5, 0.44),
		Color(0.92, 0.44, 0.20, 1.0),
		NonCombatVfxFx.TEX_CINNABAR_SEAL,
		rm,
		"NonCombatVfxRefiningForge"
	)


## Shows the R6 Post-Attempt Result Card after a 1-season BackgroundCall resolves.
func show_attempt_result(result: Dictionary) -> void:
	_busy_job = false
	_armed_confirm = {}
	if result.is_empty() or (not bool(result.get("ok", false)) and str(result.get("outcome_kind", "")) == ""):
		var err_lines: Array = Array(result.get("lines", []))
		var msg: String = (
			str(err_lines[0]) if not err_lines.is_empty() else "Action failed to resolve — no state assumed."
		)
		_show_refusal(msg)
		_refresh_commit_bar()
		return
	_result_card = result.duplicate(true)
	var fallback_tab: int = _last_action_tab if _last_action_verb != "" else tab_idx
	_result_card["tab_idx"] = int(result.get("tab_idx", fallback_tab))
	_result_card["action_verb"] = str(result.get("action_verb", _last_action_verb))
	_build_r6_overlay()
	var outcome_k: String = str(_result_card.get("outcome_kind", _result_card.get("outcome", "success")))
	var is_crit_res: bool = (outcome_k == "crit") or bool(_result_card.get("crit", false))
	var is_fail_res: bool = outcome_k in ["safe_fail", "cracked_billet"]
	play_forge_result_vfx(is_crit_res, is_fail_res)
	_announce_r6_outcome(_result_card)


## Dismisses R6 Result Card back to the workbench on the same tab with refreshed preview.
func dismiss_result_card() -> void:
	if _result_card.is_empty():
		return
	_result_card = {}
	NonCombatVfxFx.cleanup_vfx_in(self)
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
		return true  # never exit mid-job
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	var act: String = EscRouter.pick(
		{
			"tooltip_first": true,
			"text_input_active": is_text_input_active(owner_ctl),
			"confirm_armed": is_confirm_armed(),
			"result_card_open": is_result_card_open()
		}
	)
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
	var pick: String = EscRouter.pick(
		{
			"tooltip_first": true,
			"focus": "tooltip" if tooltip_focused else "",
			"text_input_active": is_text_input_active(owner_ctl),
			"tooltip_open": tooltip_open,
			"confirm_armed": is_confirm_armed(),
			"result_card_open": is_result_card_open()
		}
	)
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
	var cfg := {"op": op, "tier": tier, "mats": mats_arr}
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
	_announce_polite(
		_t(
			"ui.refining.announce.opened",
			{
				"tab": _tab_label(clampi(tab_idx, 0, 3), false),
				"place": str(ctx.get("place_name", "")),
				"focus": focus_pct
			}
		)
	)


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
	var frame := _UI.panel(null, null, "IconFrame")
	var rc: int = clampi(rarity, 1, 6)
	var st: Dictionary = LinkStyle.style_of("item", str(rc), "wood")
	var edge: Color = (
		_grade_bar_color(rc - 1) if colourblind else (st.colour if st.colour is Color else Illustrated.BRASS_DIM)
	)
	var border_px: int = 3 if rc >= 4 else 2  # Godot 4.7 non-feathered rim width compensation
	_UI.ctl(
		frame,
		{
			"sb": Illustrated.box(Color("#1B120C"), edge, border_px, 2.0, 3),
			"min": Vector2(px, px),
			"sfh": Control.SIZE_SHRINK_BEGIN,
			"sfv": Control.SIZE_SHRINK_CENTER
		}
	)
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


func _on_r1_tab_selected(tid: String) -> void:
	select_tab(int(tid))


func _build_r1_and_r2() -> void:
	var comp: bool = is_compact_layout()
	add_theme_constant_override(&"separation", 1 if comp else 6)
	header.add_theme_constant_override(&"separation", 1 if comp else 6)

	# R1 Tab Bar (4 primary tabs via canonical R-3 WindowUiHelpers.tab_strip SSOT)
	var r1_panel := _UI.panel(
		header,
		_UI.sb(Color("#2A1A12"), Illustrated.BRASS_DIM, 1 if comp else 2, 3, 6.0 if comp else 5.0, 1.0 if comp else 5.0),
		"R1TabBar"
	)
	var tab_specs: Array = []
	for idx in [TAB_FORGE, TAB_BLUEPRINTS, TAB_UPGRADE, TAB_NATAL]:
		var lbl: String = _tab_label(idx, comp)
		tab_specs.append(
			{
				"id": str(idx),
				"name": "Tab_%d" % idx,
				"label": lbl,
				"icon_id": str(TAB_ICONS.get(idx, "")),
				"tip": {"title": lbl, "summary": _t("ui.refining.switch_tab_tip")},
				"a11y":
				_t(
					"ui.refining.tab_a11y",
					{
						"label": lbl,
						"num": idx + 1,
						"selected": (", " + _t("ui.dao_do.selected")) if tab_idx == idx else ""
					}
				),
			}
		)
	_r1_tabs = _UI.tab_strip(r1_panel, tab_specs, str(tab_idx), _on_r1_tab_selected, comp)
	_r1_tabs.name = "WorkbenchTabs"
	var tab_btns: Dictionary = Dictionary(_r1_tabs.get_meta(&"tab_buttons", {}))
	for tk in tab_btns:
		var tb: Button = tab_btns[tk] as Button
		if tb != null:
			_attach_brass_hover(tb)

	# R2 Sticky Workshop Context Header (NO duplicate spirit-stone counter — Z1 top bar already displays it!)
	_r2_header = _UI.panel(
		header,
		_UI.sb(
			Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1 if comp else 2, 2, 6.0 if comp else 7.0, 1.0 if comp else 7.0
		),
		"R2ContextHeader"
	)
	var ctx: Dictionary = Dictionary(view.get("context", {}))
	var seat: Dictionary = Dictionary(view.get("seat", {}))
	var crafter: Dictionary = Dictionary(view.get("crafter", {}))
	var locks_d: Dictionary = Dictionary(view.get("locks", {}))
	var r2_col := _UI.vbox(_r2_header, 0 if comp else 4)
	var row1: HBoxContainer = _UI.header_meta_bar(r2_col, &"paper")
	row1.name = "R2Line1"
	row1.add_theme_constant_override(&"separation", 6 if comp else 12)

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
		furn_short = _t("ui.refining.furnace.active_short", {"lv": f_eff, "rs": "%.0f" % float(f_bon.get("rs", 0.0))})
		furn_full = _t(
			"ui.refining.furnace.active_full",
			{
				"lv": f_eff,
				"rs": "%.0f" % float(f_bon.get("rs", 0.0)),
				"heat": "%.2f" % float(f_bon.get("heat", 0.0)),
				"cut": "%.0f" % (float(f_bon.get("cut_raw", 0.0)) * 100.0)
			}
		)
	elif f_state == "dormant":
		furn_short = _t("ui.refining.furnace.dormant_short")
		furn_full = _t("ui.refining.furnace.dormant_full")
	elif f_state == "away":
		furn_short = _t("ui.refining.furnace.away_short")
		furn_full = _t("ui.refining.furnace.away_full")
	else:
		furn_short = _t("ui.refining.furnace.none_short")
		furn_full = _t("ui.refining.furnace.none_full")
	var meta_fs: int = 13 if comp else 15
	var place_box := _UI.hbox(row1, 5, "PlaceContextBox")
	_add_sym_icon(place_box, "win_abode", 16, colourblind)
	var place_lbl := _UI.lbl(
		place_box,
		"%s%s" % [place_name, (" (%s)" % _t("ui.refining.home_tag")) if at_home else ""],
		meta_fs,
		Illustrated.INK,
		false,
		&"",
		"PlaceContextLabel"
	)
	_UI.apply_surface_ink(place_lbl, &"paper", false)
	_UI.ctl(
		place_lbl, {"fm": Control.FOCUS_ALL, "tip": {"title": place_name, "fact": furn_short, "summary": furn_full}}
	)
	var sep_dot := _UI.lbl(place_box, "·", meta_fs, Illustrated.GILT)
	_UI.apply_surface_ink(sep_dot, &"paper", true)
	_add_sym_icon(place_box, "building:artifact_forge", 16, colourblind)
	var furn_lbl := _UI.lbl(
		place_box, furn_short if comp else furn_full, meta_fs, Illustrated.INK, false, &"", "FurnaceContextLabel"
	)
	_UI.apply_surface_ink(furn_lbl, &"paper", false)
	TooltipLayer.set_tip(furn_lbl, {"title": place_name, "fact": furn_short, "summary": furn_full})

	# Seat Forge & W4 Closed/Embargoed/Hostile status badge plate
	var forge_lv: int = int(seat.get("forge_level", 0))
	var seat_max_t: int = int(seat.get("seat_max_tier", 0))
	var seat_box := _UI.hbox(null, 5, "SeatForgeContext")
	seat_box.focus_mode = Control.FOCUS_ALL
	_add_sym_icon(seat_box, "building:artifact_forge", 16, colourblind)
	var seat_lbl := Label.new()
	seat_lbl.text = (
		_t("ui.refining.seat_forge.active", {"lv": forge_lv, "tier": seat_max_t})
		if forge_lv > 0
		else _t("ui.refining.seat_forge.none")
	)
	_UI.apply_surface_ink(seat_lbl, &"paper", false)
	_UI.ctl(seat_lbl, {"fs": meta_fs})
	seat_box.add_child(seat_lbl)
	var w4_badge_text: String = _seat_w4_badge_text(seat, _loc())
	if w4_badge_text != "":
		var wb := _make_dark_badge(w4_badge_text, RosewoodTheme.semantic_bad_wood(colourblind), "status_warn", colourblind)
		wb.name = "W4SeatBadge"
		seat_box.add_child(wb)
	TooltipLayer.set_tip(seat_box, _seat_forge_tip(seat, _loc()))
	row1.add_child(seat_box)
	var row2: HBoxContainer = _UI.header_meta_bar(r2_col, &"paper")
	row2.name = "R2Line2"
	row2.add_theme_constant_override(&"separation", 8 if comp else 12)

	# Khí Đạo Mastery Level + XP Bar
	var lv: int = int(crafter.get("level", 0))
	var max_lv: int = int(crafter.get("max_level", 9))
	var xp: float = float(crafter.get("xp", 0.0))
	var xp_next: float = float(crafter.get("xp_next", 100.0))
	var kd_box := _UI.hbox(row2, 5, "KhiDaoMasteryBox")
	kd_box.focus_mode = Control.FOCUS_ALL
	_add_sym_icon(kd_box, "badge_star_dao", 16, colourblind)
	var kd_lbl := _UI.lbl(
		kd_box, _t("ui.refining.khidao.level_badge", {"lv": lv, "max": max_lv}), meta_fs, Illustrated.INK, false, &"RowLabel"
	)
	_UI.apply_surface_ink(kd_lbl, &"paper", false)
	var xp_bar: ProgressBar = Illustrated.gauge(1.0 if xp_next <= 0.0 else (xp / xp_next), Illustrated.GILT, 12.0)
	xp_bar.custom_minimum_size = Vector2(84 if comp else 110, 12)
	kd_box.add_child(xp_bar)
	var xp_txt := _UI.lbl(
		kd_box,
		(
			_t("ui.refining.khidao.xp_max")
			if lv >= max_lv
			else _t("ui.refining.khidao.xp_progress", {"xp": int(xp), "next": int(xp_next)})
		),
		13 if comp else 14,
		Illustrated.GILT
	)
	_UI.apply_surface_ink(xp_txt, &"paper", true)
	(
		TooltipLayer
		. set_tip(
			kd_box,
			{
				"title": _t("ui.refining.khidao.title"),
				"fact": _t("ui.refining.khidao.fact", {"lv": lv, "max": max_lv, "xp_text": xp_txt.text}),
				"summary":
				_t(
					"ui.refining.khidao.summary",
					{
						"rs": "%+.1f" % float(crafter.get("rs_total", 0.0)),
						"rgc": "%+.2f" % float(crafter.get("rgc", 0.0))
					}
				),
			}
		)
	)

	# Kim & Hỏa purity chips (#0B0D10-backed Art Bible §7.5; honours colourblind: "red_green")
	var kim_chip := _make_elem_chip("kim", true, "%d" % int(roundf(float(crafter.get("kim", 0.0)))))
	_UI.ctl(
		kim_chip,
		{
			"fm": Control.FOCUS_ALL,
			"tip": {"title": _t("ui.refining.purity.kim_title"), "summary": _t("ui.refining.purity.kim_summary")}
		}
	)
	row2.add_child(kim_chip)
	var hoa_chip := _make_elem_chip("hoa", true, "%d" % int(roundf(float(crafter.get("hoa", 0.0)))))
	_UI.ctl(
		hoa_chip,
		{
			"fm": Control.FOCUS_ALL,
			"tip": {"title": _t("ui.refining.purity.hoa_title"), "summary": _t("ui.refining.purity.hoa_summary")}
		}
	)
	row2.add_child(hoa_chip)

	# Season Focus Remaining readout
	var focus_share: float = float(locks_d.get("focus_yield_share", 1.0))
	var focus_pct: int = int(roundf(focus_share * 100.0))
	var focus_ok: bool = focus_share >= 0.50 - 1e-6
	var foc_box := _UI.hbox(row2, 4, "SeasonFocusBox")
	_add_sym_icon(foc_box, "cultivation", 16, colourblind)
	var foc_lbl := _UI.lbl(foc_box, "", 0, null, false, &"", "SeasonFocusLabel")
	foc_lbl.focus_mode = Control.FOCUS_ALL
	_UI.apply_surface_ink(foc_lbl, &"paper", false, &"good" if focus_ok else &"bad")
	if focus_ok:
		foc_lbl.text = _t("ui.refining.focus.ok", {"pct": focus_pct})
		foc_lbl.add_theme_color_override(&"font_color", _good_ink())
	else:
		foc_lbl.text = _t("ui.refining.focus.low", {"pct": focus_pct})
		foc_lbl.add_theme_color_override(&"font_color", _bad_ink())
	_add_sym_icon(foc_box, "seal_jade" if focus_ok else "seal_vermilion", 14, colourblind)
	_UI.ctl(
		foc_lbl,
		{
			"fs": meta_fs,
			"tip":
			{
				"title": _t("ui.refining.focus.title"),
				"fact": _t("ui.refining.focus.left", {"pct": focus_pct}),
				"summary": _t("ui.refining.focus.summary")
			}
		}
	)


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
	if _r1_tabs != null and is_instance_valid(_r1_tabs):
		_UI.set_tab_strip_active(_r1_tabs, str(tab_idx))
	for ch in _workbench_root.get_children():
		if ch != _r6_overlay and ch != _live_polite and ch != _live_assertive:
			_workbench_root.remove_child(ch)
			ch.queue_free()
	var comp: bool = is_compact_layout()
	var outer := _UI.vbox(_workbench_root, 2 if comp else 6, "WorkbenchLayout")
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _r6_overlay != null and is_instance_valid(_r6_overlay):
		_workbench_root.move_child(_r6_overlay, _workbench_root.get_child_count() - 1)

	# Toast banner (gamepad disconnect / clipboard copy)
	_toast_strip = _UI.panel(outer, Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 1, 6.0, 3), "ToastStrip")
	_toast_strip.visible = false
	_toast_label = _UI.lbl(_toast_strip, "", 14, Illustrated.BONE)

	# Compute initial live preview (pure peek) before rendering R3 & R4
	_preview = _compute_preview()
	if comp:
		# Compact single-column stacked layout (< 1500 layout px)
		var sc := _UI.scroll(outer, "CompactScroll")
		_r3_scroll = sc
		_r4_scroll = sc
		var sc_pad := MarginContainer.new()
		sc_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc_pad.add_theme_constant_override(&"margin_bottom", 6)
		sc.add_child(sc_pad)
		var stack := _UI.vbox(sc_pad, 4, "CompactStack", true)
		_r3_col = _UI.vbox(stack, 4, "R3ConfigColumn", true)
		_r4_col = _UI.vbox(stack, 6, "R4PreviewColumn", true)
		_r5_bar = _UI.panel(outer, null, "R5CommitBar", true)
	else:
		# Desktop two-column layout (1440 px centred column: R3 ~45% left, R4 ~55% right + pinned R5)
		var split := _UI.hbox(outer, 10, "DesktopSplit", true)
		split.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_r3_scroll = _UI.scroll(split, "R3Scroll")
		_r3_scroll.size_flags_stretch_ratio = 0.45
		var r3_pad := MarginContainer.new()
		r3_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r3_pad.add_theme_constant_override(&"margin_bottom", 8)
		_r3_scroll.add_child(r3_pad)
		_r3_col = _UI.vbox(r3_pad, 6, "R3ConfigColumn", true)
		var right_col := _UI.vbox(split, 6, "RightPane", true, true)
		right_col.size_flags_stretch_ratio = 0.55
		_r4_scroll = _UI.scroll(right_col, "R4Scroll")
		var r4_pad := MarginContainer.new()
		r4_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r4_pad.add_theme_constant_override(&"margin_bottom", 8)
		_r4_scroll.add_child(r4_pad)
		_r4_col = _UI.vbox(r4_pad, 6, "R4PreviewColumn", true)
		_r5_bar = _UI.panel(right_col, null, "R5CommitBar", true)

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
		_v_struct_summary.text = _t(
			"ui.refining.mat.v_struct_summary", {"v_struct": v_struct, "v_req": v_req, "rho": "%.2f" % rho}
		)
	if _v_cat_summary != null and is_instance_valid(_v_cat_summary):
		_v_cat_summary.text = _t("ui.refining.mat.v_cat_summary", {"v_cat": v_cat})
	var uf: int = int(_preview.get("unbound_fuel", 0))
	var pf: int = int(_preview.get("personal_fuel", 0))
	if _mode_unbound_btn != null and is_instance_valid(_mode_unbound_btn):
		_mode_unbound_btn.text = _t("ui.refining.forge_mode.unbound_btn", {"mark": "", "cost": _fmt_int(uf)}).strip_edges()
	if _mode_personal_btn != null and is_instance_valid(_mode_personal_btn):
		_mode_personal_btn.text = _t("ui.refining.forge_mode.personal_btn", {"mark": "", "cost": _fmt_int(pf)}).strip_edges()
	if _savings_lbl != null and is_instance_valid(_savings_lbl):
		var sav: int = uf - pf
		_savings_lbl.text = _personal_savings_text(sav, _loc())
	_rebuild_r4_preview()
	_refresh_commit_bar()


# --- R3 Tab 1: Custom Forging ---------------------------------------------------------------------------------


func _build_r3_forge() -> void:
	var comp: bool = is_compact_layout()
	var sec_target: VBoxContainer = _make_section(
		_r3_col, _t("ui.refining.target_mode_heading"), true, "building:artifact_forge"
	)
	sec_target.add_theme_constant_override(&"separation", 2 if comp else 4)

	# 5 Role filter chips + All (unified onto R-3 WindowUiHelpers.tab_strip SSOT)
	var role_specs: Array = []
	for rc in ROLE_CHIPS:
		var rk: String = str(rc[0])
		role_specs.append(
			{
				"id": rk,
				"name": "RoleChip_" + rk,
				"label": _role_chip_label(rk),
				"icon_id": str(ROLE_ICONS.get(rk, "")),
			}
		)
	var filter_parent: Control = _UI.hbox(sec_target, 6, "FilterRow", true) if comp else sec_target
	_add_search_box(filter_parent, _search_bases_placeholder(comp), not comp)
	var chips: Control = _UI.tab_strip(
		filter_parent,
		role_specs,
		role_filter,
		func(rk: String):
			role_filter = rk
			_rebuild_workbench(),
		true
	)
	chips.name = "RoleFilterChips"

	# Filtered bases list (bounded ScrollContainer so Structural Materials + V_struct + buttons stay visible above fold)
	var q_fold: String = TextNorm.fold(search_text.strip_edges())
	var bases: Array = Array(view.get("bases", []))
	var base_scroll := _UI.scroll(
		sec_target,
		"BaseListScroll",
		ScrollContainer.SCROLL_MODE_SHOW_NEVER,
		ScrollContainer.SCROLL_MODE_AUTO,
		true,
		false
	)
	var list_box := _UI.vbox(base_scroll, 2, "BaseList", true)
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
		var is_sel: bool = bid == selected_base_id
		var row_btn := _UI.btn(list_box, "", Callable(), "Base_" + bid, &"", Vector2(0, 32 if comp else 34))
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var role_txt: String = _pretty_role(bd, _loc())
		var is_zero: bool = bool(bd.get("is_zero_stat", false))
		var atk_i: int = int(bd.get("attack", 0))
		var def_i: int = int(bd.get("defense", 0))
		var bv_i: int = int(bd.get("base_value", 0))
		var stat_txt: String = (
			_no_combat_stats_label()
			if is_zero
			else _t("ui.refining.atk_def_short", {"atk": atk_i, "def": def_i})
		)
		row_btn.accessibility_name = "%s (%s · %s)" % [bname, role_txt, stat_txt]
		_style_list_row_button(row_btn, is_sel)
		var bpad := _UI.margin(row_btn, 6, 8, 1 if comp else 2, 1 if comp else 2, true)
		bpad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var brow := _UI.hbox(bpad, 6, "", true)
		brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_make_row_socket(brow, _resolve_artifact_tex(bd, "item:artifact_phi_kiem", colourblind), 20.0 if comp else 22.0, is_sel)
		if is_sel:
			_add_sym_icon(brow, "seal_jade", 14, colourblind)
		var nm_l := _UI.lbl(brow, bname, 14, Illustrated.INK, false, &"", "", true)
		_UI.apply_surface_ink(nm_l, &"paper", false)
		_UI.ctl(
			nm_l,
			{
				"sfv": Control.SIZE_SHRINK_CENTER,
				"clip": true,
				"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
		var stat_parts: PackedStringArray = PackedStringArray()
		if is_zero:
			stat_parts.append(UiSymbols.escape_bbcode(stat_txt))
		else:
			if atk_i > 0 or def_i <= 0:
				stat_parts.append(UiSymbols.stat_bb("badge_combat_jian", str(atk_i), 13, "", colourblind))
			if def_i > 0 or atk_i <= 0:
				stat_parts.append(UiSymbols.stat_bb("status_shield", str(def_i), 13, "", colourblind))
		if bv_i > 0 and not comp:
			stat_parts.append(UiSymbols.stat_bb("lt", str(bv_i), 13, UiSymbols.gilt_hex(true), colourblind))
		var stat_rt: RichTextLabel = _UI.rtxt(
			brow, " · ".join(stat_parts), 13, Color(Illustrated.INK, 0.86), false, "", false, stat_txt
		)
		_UI.ctl(stat_rt, {"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_CENTER})
		row_btn.pressed.connect(
			func():
				selected_base_id = bid
				_armed_confirm = {}
				_rebuild_workbench()
		)
		TooltipLayer.set_tip(
			row_btn,
			{
				"title": bname,
				"fact": _t("ui.refining.base_value_fact", {"role": role_txt, "val": bv_i}),
				"summary": stat_txt
			}
		)
	if shown_count == 0:
		var empty_b := _UI.lbl(list_box, _t("ui.refining.no_bases_match"), 14, Illustrated.INK)
		_UI.apply_surface_ink(empty_b, &"paper", true)
	var max_base_h: float = 138.0 if comp else 140.0
	var row_stride_h: float = 34.0 if comp else 36.0
	var nat_base_h: float = float(maxi(1, shown_count)) * row_stride_h + 2.0
	base_scroll.custom_minimum_size = Vector2(0.0, minf(max_base_h, nat_base_h))

	# Tier selector (T0..T4)
	_add_tier_selector(sec_target, 0, int(Dictionary(view.get("crafter", {})).get("realm_index", 0)))

	# Unbound Tradeable (Default) vs Personal Soul-Imprint toggle
	var uf: int = int(_preview.get("unbound_fuel", 0))
	var pf: int = int(_preview.get("personal_fuel", 0))
	var mode_col := _UI.vbox(sec_target, 2, "ForgeModeToggle")
	var mode_btns: BoxContainer = _UI.hbox(mode_col, 6, "ForgeModeButtons") if comp else mode_col
	var fm_head := _UI.lbl(
		mode_btns if comp else sec_target, _t("ui.refining.forge_mode.heading"), 14, Illustrated.GILT, false, &"RowLabel"
	)
	_UI.apply_surface_ink(fm_head, &"paper", true)
	if comp:
		fm_head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else:
		sec_target.move_child(fm_head, mode_col.get_index())
	var btn_u := _UI.btn(
		mode_btns,
		_t("ui.refining.forge_mode.unbound_btn", {"mark": "", "cost": _fmt_int(uf)}).strip_edges(),
		Callable(),
		"ModeUnbound",
		&"",
		Vector2(0, 30 if comp else 32)
	)
	_UI.ctl(btn_u, {"toggle": true, "pressed": not forge_bound_mode, "align": HORIZONTAL_ALIGNMENT_LEFT, "sfh": Control.SIZE_EXPAND_FILL})
	_UI.style_active_tab(btn_u, not forge_bound_mode, true)
	_set_btn_icon(btn_u, "lt", 15, colourblind, 5)
	btn_u.pressed.connect(
		func():
			forge_bound_mode = false
			_armed_confirm = {}
			_rebuild_workbench()
	)
	TooltipLayer.set_tip(
		btn_u,
		{
			"title": _t("ui.refining.forge_mode.unbound_tip_title"),
			"summary": _t("ui.refining.forge_mode.unbound_tip_summary")
		}
	)
	_mode_unbound_btn = btn_u
	var btn_p := _UI.btn(
		mode_btns,
		_t("ui.refining.forge_mode.personal_btn", {"mark": "", "cost": _fmt_int(pf)}).strip_edges(),
		Callable(),
		"ModePersonal",
		&"",
		Vector2(0, 30 if comp else 32)
	)
	_UI.ctl(btn_p, {"toggle": true, "pressed": forge_bound_mode, "align": HORIZONTAL_ALIGNMENT_LEFT, "sfh": Control.SIZE_EXPAND_FILL})
	_UI.style_active_tab(btn_p, forge_bound_mode, true)
	_set_btn_icon(btn_p, "lt", 15, colourblind, 5)
	btn_p.pressed.connect(
		func():
			forge_bound_mode = true
			_armed_confirm = {}
			_rebuild_workbench()
	)
	TooltipLayer.set_tip(
		btn_p,
		{
			"title": _t("ui.refining.forge_mode.personal_tip_title"),
			"summary": _t("ui.refining.forge_mode.personal_tip_summary")
		}
	)
	_mode_personal_btn = btn_p
	var sav_row := _UI.hbox(mode_col, 4)
	_add_sym_icon(sav_row, "lt", 15, colourblind)
	_savings_lbl = _UI.wlbl(
		sav_row, _personal_savings_text(uf - pf, _loc()), 14, Illustrated.GILT, &"", "PersonalSavingsLabel", true
	)
	_UI.apply_surface_ink(_savings_lbl, &"paper", true)

	# Structural-ONLY material allocation (V_cat = 0)
	_build_material_sections(false)


# --- R3 Tab 2: Named Blueprints -------------------------------------------------------------------------------


func _build_r3_blueprints() -> void:
	var sec_bp: VBoxContainer = _make_section(
		_r3_col, _t("ui.refining.blueprints.heading"), true, "item:diagram_manual"
	)
	_add_search_box(sec_bp, _t("ui.refining.blueprints.search"))

	# Filter chips + Show Unknown Codex toggle (R-3 WindowUiHelpers.style_active_tab SSOT)
	var chips := _UI.hflow(sec_bp, 4, 4, "BlueprintFilterChips")
	for g in [0, 1, 2, 3]:
		var gb := _UI.btn(
			chips,
			_t("ui.refining.blueprints.all_grades") if g == 0 else _t("ui.refining.blueprints.grade_n", {"grade": g}),
			Callable(),
			"BpGrade_%d" % g,
			&"",
			Vector2(0, 30)
		)
		_UI.ctl(gb, {"toggle": true, "pressed": bp_grade_filter == g})
		_UI.style_active_tab(gb, bp_grade_filter == g, true)
		gb.pressed.connect(
			func():
				bp_grade_filter = g
				_rebuild_workbench()
		)
	var unk_btn := _UI.btn(
		chips, _t("ui.refining.blueprints.show_unknown"), Callable(), "ToggleUnknownCodex", &"", Vector2(0, 30)
	)
	_UI.ctl(unk_btn, {"toggle": true, "pressed": show_unknown_codex})
	_UI.style_active_tab(unk_btn, show_unknown_codex, true)
	_set_btn_icon(unk_btn, "badge_lock_brass" if show_unknown_codex else "item:diagram_manual", 15, colourblind, 4)
	unk_btn.pressed.connect(
		func():
			show_unknown_codex = not show_unknown_codex
			_rebuild_workbench()
	)
	TooltipLayer.set_tip(
		unk_btn,
		{
			"title": _t("ui.refining.blueprints.unknown_tip_title"),
			"summary": _t("ui.refining.blueprints.unknown_tip_summary")
		}
	)

	# Blueprint list (painted artifact sockets, zero flat Unicode dots)
	var q_fold: String = TextNorm.fold(search_text.strip_edges())
	var bps: Array = Array(view.get("blueprints", []))
	var known_any: bool = false
	var shown_bp: int = 0
	var list_box := _UI.vbox(sec_bp, 4, "BlueprintList")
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
		var is_sel: bool = nid == selected_blueprint_id
		var b := _UI.btn(null, "", Callable(), "Blueprint_" + nid, &"", Vector2(0, 38))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var g_idx: int = int(bp.get("grade", 1))
		var min_t: int = int(bp.get("min_tier", 0))
		var raw_hint: String = str(bp.get("source_hint_key", ""))
		var l: Loc = _loc()
		var src_hint: String = (
			l.t(raw_hint)
			if (raw_hint != "" and l != null and l.has_key(raw_hint))
			else raw_hint.replace("sect.", _t("ui.refining.blueprints.sect_prefix")).replace("source.", "")
		)
		var elem_disp: String = _t_dyn(str(bp.get("element", "")))
		var bp_row_txt: String = (
			_t(
				"ui.refining.blueprints.row_known",
				{"mark": "", "name": bname, "grade": g_idx, "tier": min_t, "elem": elem_disp}
			).strip_edges()
			if is_known
			else _t(
				"ui.refining.blueprints.row_unknown",
				{"mark": "", "name": bname, "grade": g_idx, "src": src_hint}
			).strip_edges()
		)
		b.accessibility_name = bp_row_txt
		_style_list_row_button(b, is_sel)
		if not is_known:
			b.modulate.a = 0.78
		var bpad := _UI.margin(b, 6, 8, 2, 2, true)
		bpad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var brow := _UI.hbox(bpad, 6, "", true)
		brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_make_row_socket(
			brow, _resolve_artifact_tex(bp, "item:diagram_manual", colourblind), 24.0, is_sel, not is_known
		)
		if not is_known:
			_add_sym_icon(brow, "badge_lock_brass", 14, colourblind)
		elif is_sel:
			_add_sym_icon(brow, "seal_jade", 14, colourblind)
		var bp_lbl := _UI.lbl(brow, bp_row_txt, 14, Illustrated.INK, false, &"", "", true)
		_UI.apply_surface_ink(bp_lbl, &"paper", not is_known)
		_UI.ctl(
			bp_lbl,
			{
				"sfv": Control.SIZE_SHRINK_CENTER,
				"clip": true,
				"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
		b.pressed.connect(
			func():
				selected_blueprint_id = nid
				var mt: int = int(bp.get("min_tier", 0))
				if tier < mt:
					tier = mt
				_armed_confirm = {}
				_rebuild_workbench()
		)
		var bp_lore: String = l.resolve_optional_data("items_named", nid, "lore") if l != null else ""
		var bp_tip := {
			"title": bname,
			"fact":
			_t(
				"ui.refining.blueprints.tip_fact",
				{"grade": g_idx, "tier": min_t, "lv": int(bp.get("min_level", 0))}
			),
			"summary":
			(
				_t("ui.refining.blueprints.tip_known")
				if is_known
				else _t("ui.refining.blueprints.tip_unknown", {"src": src_hint})
			),
		}
		if bp_lore != "":
			bp_tip["lore"] = bp_lore
		TooltipLayer.set_tip(b, bp_tip)
		list_box.add_child(b)
	if not known_any and not show_unknown_codex:
		var emp_bp := _UI.wlbl(
			list_box, _t("ui.refining.blueprints.empty_learned"), 14, Illustrated.INK, &"", "EmptyBlueprintsLabel"
		)
		_UI.apply_surface_ink(emp_bp, &"paper", true)
	elif shown_bp == 0:
		var emp_f := _UI.lbl(list_box, _t("ui.refining.blueprints.empty_filter"), 14, Illustrated.INK)
		_UI.apply_surface_ink(emp_f, &"paper", true)
	var sel_bp: Dictionary = _find_blueprint(selected_blueprint_id)
	var bp_min_t: int = int(sel_bp.get("min_tier", 0))
	_add_tier_selector(sec_bp, bp_min_t, int(Dictionary(view.get("crafter", {})).get("realm_index", 0)))
	if not sel_bp.is_empty():
		_build_build_delta_ribbon(
			sec_bp,
			{
				"tab": TAB_BLUEPRINTS,
				"op": "named_forge",
				"named_id": selected_blueprint_id,
				"tier": tier,
				"blueprint": sel_bp,
			},
			sel_bp,
			selected_blueprint_id
		)

	# Structural + Catalyst split (Tab 2 allows Element Catalyst)
	_build_material_sections(true)


# --- R3 Tab 3: Upgrade & Temper -------------------------------------------------------------------------------


func _build_r3_upgrade() -> void:
	var comp: bool = is_compact_layout()
	var sec_up: VBoxContainer = _make_section(
		_r3_col, _t("ui.refining.upgrade.heading"), true, "item:artifact_bua_ren"
	)

	# 3-way Sub-Mode Bar (R-3 WindowUiHelpers.tab_strip SSOT)
	var sub_specs: Array = []
	for sk in [SUB_TIER_RAISE, SUB_TEMPER_A, SUB_TEMPER_B]:
		sub_specs.append(
			{
				"id": sk,
				"name": "SubMode_" + sk,
				"label": _sub_mode_label(sk),
				"icon_id": str(SUB_MODE_ICONS.get(sk, "")),
			}
		)
	var sub_row: Control = _UI.tab_strip(sec_up, sub_specs, sub_mode, select_sub_mode, comp)
	sub_row.name = "UpgradeSubModeBar"
	_add_search_box(sec_up, _t("ui.refining.upgrade.search"))

	# Owned artifacts list (painted dark-wood brass sockets; eligible first, ineligible visibly disabled/labelled)
	var q_fold: String = TextNorm.fold(search_text.strip_edges())
	var arts: Array = Array(view.get("artifacts", []))
	var list_box := _UI.vbox(sec_up, 4, "UpgradeArtifactList")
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
		var is_elig: bool = elig_reason == ""
		if is_elig:
			any_eligible = true
		var is_sel: bool = iid == selected_artifact_id
		var b := _UI.btn(null, "", Callable(), "Artifact_" + iid, &"", Vector2(0, 40))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var g_idx: int = clampi(int(a.get("grade", 0)), 0, GRADE_WORDS.size() - 1)
		var tag_s: String = "T%d %s" % [int(a.get("tier", 0)), _grade_word(g_idx)]
		if bool(a.get("is_natal", false)):
			tag_s += _t("ui.refining.upgrade.natal_suffix")
		var row_txt: String = (
			"%s  (%s)" % [aname, tag_s] if is_elig else "%s  (%s) — %s" % [aname, tag_s, elig_reason]
		)
		b.accessibility_name = row_txt
		if is_elig:
			_style_list_row_button(b, is_sel)
		else:
			b.disabled = true
			_style_disabled_button(b)
		var bpad := _UI.margin(b, 6, 8, 2, 2, true)
		bpad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var brow := _UI.hbox(bpad, 6, "", true)
		brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_make_row_socket(
			brow, _resolve_artifact_tex(a, "item:artifact_phi_kiem", colourblind), 24.0, is_sel and is_elig, not is_elig
		)
		if is_elig and is_sel:
			_add_sym_icon(brow, "seal_jade", 14, colourblind)
		elif not is_elig:
			_add_sym_icon(brow, "badge_lock_brass", 14, colourblind)
		var art_lbl := _UI.lbl(
			brow, row_txt, 14, Illustrated.INK if is_elig else DISABLED_TEXT, false, &"", "", true
		)
		if is_elig:
			_UI.apply_surface_ink(art_lbl, &"paper", false)
		_UI.ctl(
			art_lbl,
			{
				"sfv": Control.SIZE_SHRINK_CENTER,
				"clip": true,
				"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
		b.pressed.connect(
			func():
				selected_artifact_id = iid
				locked_affix_id = ""
				_armed_confirm = {}
				_rebuild_workbench()
		)
		var up_tip: Dictionary = {
			"title": aname,
			"fact": "%s · ATK %d · DEF %d" % [tag_s, int(a.get("attack", 0)), int(a.get("defense", 0))],
			"summary": _t("ui.refining.upgrade.eligible_for", {"mode": _sub_mode_title()}) if is_elig else elig_reason
		}
		var up_lore: String = ItemCardView.resolve_item_lore(a, _loc())
		if up_lore != "":
			up_tip["lore"] = up_lore
		TooltipLayer.set_tip(b, up_tip)
		list_box.add_child(b)
	if not any_shown or not any_eligible:
		var no_el := _UI.lbl(
			list_box,
			_t("ui.refining.upgrade.none_eligible", {"mode": _sub_mode_title()}),
			14,
			Illustrated.INK,
			false,
			&"",
			"NoEligibleArtifactsLabel"
		)
		_UI.apply_surface_ink(no_el, &"paper", true)

	var sel_art_bd: Dictionary = _find_artifact(selected_artifact_id)
	if not sel_art_bd.is_empty() and sub_mode != SUB_TEMPER_A:
		_build_build_delta_ribbon(
			sec_up,
			{
				"tab": TAB_UPGRADE,
				"op": sub_mode,
				"sub_mode": sub_mode,
				"item_id": selected_artifact_id,
				"equip": selected_artifact_id,
				"artifact": sel_art_bd,
			},
			sel_art_bd,
			selected_artifact_id
		)

	# Tier Raise ONLY: always-visible Self vs Master Refiner Commission toggle (W4 gates)
	if sub_mode == SUB_TIER_RAISE:
		_build_commission_toggle(sec_up)

	# Tier Raise splits Structural + Catalyst; Modes A & B are strictly Structural-only (V_cat = 0)
	_build_material_sections(sub_mode == SUB_TIER_RAISE)


func _build_commission_toggle(parent: Control) -> void:
	var seat: Dictionary = Dictionary(view.get("seat", {}))
	var art: Dictionary = _find_artifact(selected_artifact_id)
	var comm_reason: String = _commission_disable_reason(seat, art, _loc())
	var comm_disabled: bool = comm_reason != ""
	if comm_disabled:
		use_commission = false
	var ch_lbl := _UI.lbl(parent, _t("ui.refining.commission.heading"), 14, Illustrated.GILT, false, &"RowLabel")
	_UI.apply_surface_ink(ch_lbl, &"paper", true)
	var box := _UI.vbox(parent, 4, "SelfVsCommissionToggle")
	var self_btn := _UI.btn(
		box,
		_t("ui.refining.commission.personal_btn", {"mark": ""}).strip_edges(),
		Callable(),
		"TogglePersonalTierRaise",
		&"",
		Vector2(0, 34)
	)
	_UI.ctl(self_btn, {"toggle": true, "pressed": not use_commission, "align": HORIZONTAL_ALIGNMENT_LEFT})
	_UI.style_active_tab(self_btn, not use_commission, true)
	_set_btn_icon(self_btn, "seal_jade" if not use_commission else "item:artifact_bua_ren", 15, colourblind, 5)
	self_btn.pressed.connect(
		func():
			use_commission = false
			_armed_confirm = {}
			_rebuild_workbench()
	)
	TooltipLayer.set_tip(
		self_btn,
		{
			"title": _t("ui.refining.commission.personal_tip_title"),
			"summary": _t("ui.refining.commission.personal_tip_summary")
		}
	)
	var comm_btn := _UI.btn(null, "", Callable(), "ToggleMasterCommission", &"", Vector2(0, 34), null, comm_disabled)
	_UI.ctl(comm_btn, {"toggle": true, "pressed": use_commission, "align": HORIZONTAL_ALIGNMENT_LEFT})
	if comm_disabled:
		comm_btn.text = _t("ui.refining.commission.disabled_btn", {"reason": comm_reason}).replace("\u25cb", "").strip_edges()
		_style_disabled_button(comm_btn)
		_set_btn_icon(comm_btn, "badge_lock_brass", 15, colourblind, 5)
	else:
		comm_btn.text = _t(
			"ui.refining.commission.master_btn",
			{
				"mark": "",
				"lv": int(seat.get("forge_level", 0)),
				"tier": int(seat.get("seat_max_tier", 0))
			}
		).strip_edges()
		_UI.style_active_tab(comm_btn, use_commission, true)
		_set_btn_icon(comm_btn, "seal_jade" if use_commission else "building:artifact_forge", 15, colourblind, 5)
	comm_btn.accessibility_name = comm_btn.text
	comm_btn.pressed.connect(
		func():
			if not comm_disabled:
				use_commission = true
				_armed_confirm = {}
				_rebuild_workbench()
	)
	(
		TooltipLayer
		. set_tip(
			comm_btn,
			{
				"title": _t("ui.refining.commission.master_tip_title"),
				"fact":
				(
					_t("ui.refining.commission.available")
					if not comm_disabled
					else _t("ui.refining.commission.unavailable")
				),
				"summary": comm_reason if comm_disabled else _t("ui.refining.commission.master_tip_summary"),
			}
		)
	)
	box.add_child(comm_btn)


# --- R3 Tab 4: Natal Bond -------------------------------------------------------------------------------------


func _build_r3_natal() -> void:
	var sec_nat: VBoxContainer = _make_section(_r3_col, _t("ui.refining.natal.equipped_heading"), true, "badge_star_dao")
	var arts: Array = Array(view.get("artifacts", []))
	var equipped_arts: Array = []
	for raw_a in arts:
		if raw_a is Dictionary and bool((raw_a as Dictionary).get("equipped", false)):
			equipped_arts.append(raw_a)
	if equipped_arts.is_empty():
		var emp_n := _UI.wlbl(sec_nat, _t("ui.refining.natal.none_equipped"), 14, Illustrated.INK, &"", "NoEquippedForNatal")
		_UI.apply_surface_ink(emp_n, &"paper", true)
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
		var is_sel: bool = iid == selected_natal_id
		var b := _UI.btn(null, "", Callable(), "NatalCand_" + iid, &"", Vector2(0, 40))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var slot_lbl: String = _slot_label(active_sl) if active_sl != "" else _t("ui.refining.natal.unslotted_slot")
		var is_elig: bool = why == ""
		var nat_row_txt: String = (
			"%s  [%s · ATK %d · DEF %d]" % [aname, slot_lbl, int(a.get("attack", 0)), int(a.get("defense", 0))]
			if is_elig
			else "%s  [%s] — %s" % [aname, slot_lbl, why]
		)
		b.accessibility_name = nat_row_txt
		if is_elig:
			_style_list_row_button(b, is_sel)
		else:
			b.disabled = true
			_style_disabled_button(b)
		var bpad := _UI.margin(b, 6, 8, 2, 2, true)
		bpad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var brow := _UI.hbox(bpad, 6, "", true)
		brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_make_row_socket(
			brow, _resolve_artifact_tex(a, "badge_star_dao", colourblind), 24.0, is_sel and is_elig, not is_elig
		)
		if is_natal:
			_add_sym_icon(brow, "badge_star_dao", 14, colourblind)
		elif not is_elig:
			_add_sym_icon(brow, "badge_lock_brass", 14, colourblind)
		elif is_sel:
			_add_sym_icon(brow, "seal_jade", 14, colourblind)
		var nat_lbl := _UI.lbl(
			brow, nat_row_txt, 14, Illustrated.INK if is_elig else DISABLED_TEXT, false, &"", "", true
		)
		if is_elig:
			_UI.apply_surface_ink(nat_lbl, &"paper", false)
		_UI.ctl(
			nat_lbl,
			{
				"sfv": Control.SIZE_SHRINK_CENTER,
				"clip": true,
				"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
		b.pressed.connect(
			func():
				selected_natal_id = iid
				_armed_confirm = {}
				_rebuild_workbench()
		)
		var nat_tip: Dictionary = {
			"title": aname,
			"fact": _t("ui.refining.natal.slot_fact", {"slot": slot_lbl}),
			"summary": _t("ui.refining.natal.cand_tip") if is_elig else why
		}
		var nat_lore: String = ItemCardView.resolve_item_lore(a, _loc())
		if nat_lore != "":
			nat_tip["lore"] = nat_lore
		TooltipLayer.set_tip(b, nat_tip)
		sec_nat.add_child(b)


# --- Material Sections (Structural + optional Catalyst split) -------------------------------------------------


func _build_material_sections(allow_catalyst: bool) -> void:
	var min_r: int = int(_preview.get("min_rarity", 1))
	var v_struct: int = int(_preview.get("v_struct", 0))
	var v_req: int = int(_preview.get("v_req", 0))
	var rho: float = float(_preview.get("rho", 0.0))
	var sec_struct: VBoxContainer = _make_section(
		_r3_col, _t("ui.refining.mat.struct_heading", {"min_r": min_r}), true, "good:tinh_thiet"
	)
	sec_struct.name = "StructuralMaterialsSection"
	var top_row := _UI.hflow(sec_struct, 8, 4, "StructuralSummaryRow")
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_v_struct_summary = _UI.lbl(
		top_row,
		_t("ui.refining.mat.v_struct_summary", {"v_struct": v_struct, "v_req": v_req, "rho": "%.2f" % rho}),
		14,
		Illustrated.INK,
		false,
		&"RowLabel",
		"VStructSummary"
	)
	_UI.apply_surface_ink(_v_struct_summary, &"paper", false)
	_v_struct_summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
	var auto_btn := _UI.btn(
		null,
		_t("ui.refining.mat.autofill_btn"),
		Callable(),
		"AutoFillButton",
		&"",
		Vector2(0, 32),
		null,
		struct_mats.is_empty()
	)
	if auto_btn.disabled:
		_style_disabled_button(auto_btn)
	auto_btn.pressed.connect(run_autofill)
	TooltipLayer.set_tip(
		auto_btn,
		{"title": _t("ui.refining.mat.autofill_tip_title"), "summary": _t("ui.refining.mat.autofill_tip_summary")}
	)
	top_row.add_child(auto_btn)
	_UI.btn(top_row, _t("ui.refining.mat.clear_all"), clear_materials, "ClearMaterialsButton", &"", Vector2(0, 32))
	if struct_mats.is_empty():
		var emp := _UI.panel(
			sec_struct,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2),
			"EmptyMaterialsCard"
		)
		_UI.wlbl(emp, _t("ui.refining.mat.empty_struct", {"min_r": min_r}), 14, Illustrated.INK)
	else:
		for m in struct_mats:
			_add_material_stepper_row(sec_struct, m as Dictionary, false)

	# Catalyst sub-section strictly on Tab 2 (Blueprints) and Tab 3 Tier Raise ONLY
	if allow_catalyst:
		var sec_cat: VBoxContainer = _make_section(
			_r3_col, _t("ui.refining.mat.catalyst_heading"), true, "good:hoa_linh_chi"
		)
		sec_cat.name = "CatalystMaterialsSection"
		_v_cat_summary = _UI.wlbl(
			sec_cat,
			_t("ui.refining.mat.v_cat_summary", {"v_cat": int(_preview.get("v_cat", 0))}),
			14,
			Illustrated.INK,
			&"",
			"VCatSummary"
		)
		_UI.apply_surface_ink(_v_cat_summary, &"paper", false)
		if cat_mats.is_empty():
			_UI.wlbl(sec_cat, _t("ui.refining.mat.empty_catalyst"), 14, Illustrated.INK)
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
	var card := _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2),
		("CatMatRow_" if is_catalyst else "MatRow_") + iid
	)
	card.focus_mode = Control.FOCUS_ALL
	card.gui_input.connect(
		func(ev: InputEvent):
			if ev is InputEventKey and ev.is_pressed() and not ev.is_echo():
				var kc: Key = (ev as InputEventKey).physical_keycode
				if kc == KEY_LEFT:
					step_material(iid, -1)
					card.accept_event()
				elif kc == KEY_RIGHT:
					step_material(iid, 1)
					card.accept_event()
	)
	var vbox := _UI.vbox(card, 4)
	var top := _UI.hbox(vbox, 8)
	top.add_child(_make_icon_frame(str(m.get("icon_path", "")), 44.0, rar, true))
	var info := _UI.vbox(top, 2, "", true)
	var hline := _UI.hflow(info, 6, 2)
	var nl := Label.new()
	var rar_word: String = _rarity_word(rar)
	nl.text = "%s (R%d %s · V%d)" % [mname, rar, rar_word, bv]
	_UI.ctl(nl, {"fc": _grade_paper_color(rar - 1), "fs": 15})
	hline.add_child(nl)
	if elem != "":
		hline.add_child(_make_elem_chip(elem, true))
	var meta_lbl := _UI.lbl(info, "", 0, null, false, &"", "OriginLabel_" + iid)
	var kind_lbl: String = (
		_t("ui.refining.mat.catalyst_kind") if is_catalyst else _t_dyn(str(m.get("resource_kind", "ore")))
	)
	meta_lbl.text = _t(
		"ui.refining.mat.origin_line",
		{"origin": origin if origin != "" else _t("ui.refining.local_origin"), "kind": kind_lbl}
	)
	_UI.ctl(meta_lbl, {"fc": Color(Illustrated.INK, 0.82), "fs": 14})
	var qlbl := _UI.lbl(
		info,
		_t("ui.refining.mat.qty_line", {"owned": owned, "sel": sel, "val": sel * bv}),
		14,
		Illustrated.INK,
		false,
		&"",
		"QtyLabel_" + iid
	)
	_mat_qty_labels[iid] = qlbl

	# Bulk stepper buttons: -5 / -1 / +1 / +5 / +10 / Fill / Clear (>= 32x32 layout px)
	var srow := _UI.hflow(vbox, 4, 4, "Steppers_" + iid)
	var step_specs: Array = [
		["m5", "−5", -5, -1],
		["m1", "−1", -1, -1],
		["p1", "+1", 1, -1],
		["p5", "+5", 5, -1],
		["p10", "+10", 10, -1],
		["fill", _t("ui.refining.mat.fill"), 0, owned],
		["clr", _t("ui.refining.mat.clear"), 0, 0]
	]
	for sp in step_specs:
		var skey: String = str(sp[0])
		var stxt: String = str(sp[1])
		var dlt: int = int(sp[2])
		var ex: int = int(sp[3])
		var sb := _UI.btn(
			srow, stxt, Callable(), "Step_%s_%s" % [iid, skey], &"", Vector2(36 if skey.length() <= 3 else 48, 32)
		)
		sb.accessibility_name = "%s %s" % [mname, stxt]
		sb.pressed.connect(
			func():
				var eff_d: int = dlt
				if Input.is_key_pressed(KEY_SHIFT) and (skey == "p1" or skey == "m1"):
					eff_d = dlt * 5
				step_material(iid, eff_d, ex)
		)


# --- R4 Live Pillar 2 Preview Column --------------------------------------------------------------------------


func _rebuild_r4_preview() -> void:
	if _r4_col == null or not is_instance_valid(_r4_col):
		return
	_kill_tween(_bar_tween)
	_bar_tween = null
	_r4_headings.clear()
	_UI.clear(_r4_col)
	if tab_idx == TAB_NATAL:
		_build_r4_natal()
		return
	var sec_prev: VBoxContainer = _make_section(_r4_col, _t("ui.refining.preview.heading"), false, "badge_star_dao")
	sec_prev.name = "Pillar2PreviewSection"

	# 1. Target summary & Formula I origin_market (Tabs 1 & 2)
	var target_title: String = _preview_target_title()
	var target_lbl := _UI.wlbl(sec_prev, target_title, 0, Illustrated.INK, &"HeadingLabel", "PreviewTargetTitle")
	_UI.apply_surface_ink(target_lbl, &"paper", false)
	if tab_idx == TAB_FORGE or tab_idx == TAB_BLUEPRINTS:
		var om: String = str(_preview.get("origin_market", ""))
		var om_lbl := _UI.lbl(
			sec_prev,
			_t(
				"ui.refining.preview.origin_market",
				{"origin": om if om != "" else _t("ui.refining.preview.origin_local")}
			),
			14,
			Illustrated.GILT,
			false,
			&"",
			"OriginMarketPreview"
		)
		_UI.apply_surface_ink(om_lbl, &"paper", true)
		TooltipLayer.set_tip(
			om_lbl,
			{
				"title": _t("ui.refining.preview.origin_tip_title"),
				"summary": _t("ui.refining.preview.origin_tip_summary")
			}
		)

	# Tab 3 Safe-Failure Shield Banner
	if tab_idx == TAB_UPGRADE:
		var safe_box := _UI.panel(sec_prev, Illustrated.recess(_good_bg(), _good_ink(), 2, 6.0, 3), "SafeFailureBanner")
		var safe_row := _UI.hbox(safe_box, 6)
		_add_sym_icon(safe_row, "status_shield", 16, colourblind)
		_UI.wlbl(safe_row, _t("ui.refining.preview.safe_banner"), 14, _good_ink(), &"", "", true)
		var bind_lbl := _UI.lbl(sec_prev, "", 0, null, false, &"", "UpgradeBindingNotice")
		bind_lbl.text = (
			_t("ui.refining.preview.binding_temper_a")
			if sub_mode == SUB_TEMPER_A
			else _t("ui.refining.preview.binding_reforge")
		)
		bind_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_UI.apply_surface_ink(bind_lbl, &"paper", false)
		_UI.ctl(bind_lbl, {"fs": 14})

	# Element & Persistent Inline Tie-Break / Multi-Variant Convergence radios (Tab 1)
	var elem_id: String = str(_preview.get("element", ""))
	if elem_id != "":
		var erow := _UI.hbox(sec_prev, 8)
		_UI.lbl(erow, _t("ui.refining.preview.element_label"), 16, Illustrated.INK)
		erow.add_child(_make_elem_chip(elem_id, true))
	if tab_idx == TAB_FORGE:
		_build_inline_tiebreak_and_variant_radios(sec_prev)

	# 2. Success Chance + Breakdown TooltipLayer link
	var p_ref: float = float(_preview.get("p_refine", 0.0)) * 100.0
	var rho_pp: float = float(_preview.get("rho_bonus_pp", 0.0))
	var odds_row := _UI.hflow(sec_prev, 8, 3, "SuccessOddsRow")
	var odds_head := _UI.hbox(odds_row, 5)
	_add_sym_icon(odds_head, "badge_star_dao", 18, colourblind)
	var odds_lbl := _UI.lbl(
		odds_head,
		_t("ui.refining.preview.success_chance", {"pct": "%.1f" % p_ref}),
		0,
		Illustrated.INK,
		false,
		&"HeadingLabel",
		"SuccessOddsLabel"
	)
	odds_lbl.focus_mode = Control.FOCUS_ALL
	var bd_dict: Dictionary = Dictionary(_preview.get("p_breakdown", {}))
	var bd_lines: Array = format_breakdown_steps(bd_dict, _loc())
	var odds_tip := {
		"id": "refining_p_refine",
		"title": _t("ui.refining.preview.odds_tip_title"),
		"fact": "%.1f%%" % p_ref,
		"summary": _t("ui.refining.preview.odds_tip_summary", {"rho_pp": "%.1f" % rho_pp}),
		"lines": bd_lines
	}
	TooltipLayer.set_tip(odds_lbl, odds_tip)
	var rho_step: Dictionary = _loc().fmt.format_breakdown_step({"op": "=", "value": rho_pp, "after": rho_pp})
	_UI.ctl(
		_UI.lbl(
			odds_row,
			_t("ui.refining.preview.breakdown_hint", {"rho_pp": str(rho_step.get("value_text", "0"))}),
			14,
			Illustrated.GILT
		),
		{"fm": Control.FOCUS_ALL, "tip": odds_tip}
	)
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
			_bar_tween.tween_property(p_bar, "value", target_share, bdur).set_trans(Tween.TRANS_SINE).set_ease(
				Tween.EASE_OUT
			)
		else:
			p_bar.value = target_share
	if tab_idx == TAB_FORGE or tab_idx == TAB_BLUEPRINTS:
		_UI.lbl(sec_prev, _t("ui.refining.preview.failure_note"), 14, Color(Illustrated.INK, 0.8))

	# 3. Grade Odds Segmented Bar (Tab 1) OR Before/After Diff & Mode A Lock (Tab 3) OR Blueprint Note (Tab 2)
	if tab_idx == TAB_FORGE:
		_build_grade_odds_bar(sec_prev)
	elif tab_idx == TAB_BLUEPRINTS:
		_UI.wlbl(
			sec_prev,
			_t("ui.refining.preview.blueprint_crit_disabled"),
			14,
			Illustrated.INK,
			&"",
			"BlueprintCritDisabled"
		)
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
		var tb_col := _UI.panel_vbox(
			parent,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2),
			4,
			"TieBreakRadioPanel"
		)
		var tb_h := _UI.wlbl(tb_col, _t("ui.refining.preview.tie_break_heading"), 14, Illustrated.GILT, &"RowLabel")
		_UI.apply_surface_ink(tb_h, &"paper", true)
		var rflow := _UI.hflow(tb_col, 6, 4)
		var chosen_tb: String = tie_break_elem if tied.has(tie_break_elem) else str(tied[0])
		for el in tied:
			var es: String = str(el)
			var b := _UI.btn(rflow, "", Callable(), "TieBreak_" + es, &"", Vector2(0, 30))
			_UI.ctl(b, {"toggle": true, "pressed": chosen_tb == es})
			b.text = _elem_label(es)
			_UI.style_active_tab(b, chosen_tb == es, true)
			_set_btn_icon(b, "elem:" + es, 15, colourblind, 4)
			b.pressed.connect(
				func():
					tie_break_elem = es
					_update_preview_only()
			)
	var variants: Array = Array(_preview.get("eligible_variants", []))
	if not variants.is_empty():
		var vcol := _UI.panel_vbox(
			parent,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2),
			4,
			"VariantConvergencePanel"
		)
		var vh := _UI.lbl(vcol, _t("ui.refining.preview.variant_heading"), 14, Illustrated.GILT, false, &"RowLabel")
		_UI.apply_surface_ink(vh, &"paper", true)
		var vflow := _UI.hflow(vcol, 6, 4)
		var base_el: String = str(_preview.get("base_elem", ""))
		var base_lbl: String = (
			_elem_label(base_el) if base_el != "" else _t("ui.refining.preview.variant_base_fallback")
		)
		var cur_v: String = variant_elem if variants.has(variant_elem) else ""
		var base_btn := _UI.btn(
			vflow,
			_t("ui.refining.preview.variant_base_btn", {"mark": "", "base": base_lbl}).strip_edges(),
			Callable(),
			"Variant_base",
			&"",
			Vector2(0, 30)
		)
		_UI.ctl(base_btn, {"toggle": true, "pressed": cur_v == ""})
		_UI.style_active_tab(base_btn, cur_v == "", true)
		if base_el != "":
			_set_btn_icon(base_btn, "elem:" + base_el, 15, colourblind, 4)
		base_btn.pressed.connect(
			func():
				variant_elem = ""
				_update_preview_only()
		)
		for vel in variants:
			var vs: String = str(vel)
			var vb := _UI.btn(
				vflow,
				_elem_label(vs),
				Callable(),
				"Variant_" + vs,
				&"",
				Vector2(0, 30)
			)
			_UI.ctl(vb, {"toggle": true, "pressed": cur_v == vs})
			_UI.style_active_tab(vb, cur_v == vs, true)
			_set_btn_icon(vb, "elem:" + vs, 15, colourblind, 4)
			vb.pressed.connect(
				func():
					variant_elem = vs
					_update_preview_only()
			)
		if cur_v == "phong":
			_UI.lbl(vcol, _t("ui.refining.preview.phong_note"), 14, Illustrated.INK, false, &"", "PhongAffinityNote")


func _build_grade_odds_bar(parent: Control) -> void:
	var cap: int = clampi(int(_preview.get("grade_cap", 0)), 0, 4)
	var probs: Array = Array(_preview.get("grade_probs", [0.0, 0.0, 0.0, 0.0, 0.0]))
	var p_crit: float = float(_preview.get("p_crit", 0.0)) * 100.0
	var scarred: bool = bool(Dictionary(view.get("crafter", {})).get("has_forge_scarred", false))
	var gh_row := _UI.hbox(parent, 5)
	_add_sym_icon(gh_row, "badge_star_dao", 16, colourblind)
	_UI.wlbl(
		gh_row,
		_t(
			"ui.refining.grade_odds.heading",
			{"cap": _grade_word(cap), "scarred": _t("ui.refining.grade_odds.scarred_tag") if scarred else ""}
		),
		14,
		Illustrated.INK,
		&"RowLabel",
		"GradeOddsHeader",
		true
	)

	# Segmented odds bar (widened 2 px frame for Godot 4.7 non-feathered lines; 120 ms ease-out or 0 ms Reduced Motion)
	var bar_frame := _UI.panel(
		parent, Illustrated.recess(Color("#2B2118"), Illustrated.BRASS_DIM, 2, 2.0, 2), "GradeOddsBar"
	)
	bar_frame.custom_minimum_size = Vector2(0, 22)
	var seg_row := _UI.hbox(bar_frame, 1)
	var seg_targets: Array = []  # [{seg: ColorRect, from: float, to: float}]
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
			_UI.ctl(
				seg,
				{
					"min": Vector2(4, 16),
					"tip":
					{
						"title": _t("ui.refining.grade_odds.pham_label", {"grade": _grade_word(i)}),
						"fact": "%.1f%%" % (pv * 100.0)
					}
				}
			)
			seg_row.add_child(seg)
			seg_targets.append({"seg": seg, "to": pv})
		if i == cap and cap < 4:
			var cap_mark := ColorRect.new()
			cap_mark.name = "GradeCapMarker"
			cap_mark.color = Color("#F4F1E8")
			_UI.ctl(
				cap_mark,
				{
					"min": Vector2(3, 16),
					"tip":
					{
						"title": _t("ui.refining.grade_odds.cap_title"),
						"summary": _t("ui.refining.grade_odds.cap_summary", {"grade": _grade_word(cap)})
					}
				}
			)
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
				(
					gtween
					. tween_property(seg_c, "size_flags_stretch_ratio", float(st_d.to), gdur)
					. set_trans(Tween.TRANS_SINE)
					. set_ease(Tween.EASE_OUT)
				)
		else:
			for st_d in seg_targets:
				(st_d.seg as ColorRect).size_flags_stretch_ratio = float(st_d.to)

	# Printed colourblind-safe regular-weight rarity words + exact percentages + Cap marker + Khí Vận crit
	var leg := _UI.hflow(parent, 10, 2, "GradeOddsLegend")
	for i in 5:
		var pv: float = float(probs[i]) if i < probs.size() else 0.0
		var l := Label.new()
		var cap_s: String = (" " + _t("ui.refining.grade_odds.cap_badge")) if i == cap else ""
		var sc_s: String = (" " + _t("ui.refining.grade_odds.scarred_up")) if (i == 0 and scarred) else ""
		l.text = "%s %.1f%%%s%s" % [_grade_word(i), pv * 100.0, sc_s, cap_s]
		_UI.ctl(l, {"fc": _grade_paper_color(i), "fs": 14})
		leg.add_child(l)
	var crit_row := _UI.hbox(parent, 5)
	_add_sym_icon(crit_row, "tp_khi_van", 16, colourblind)
	var crit_lbl := _UI.lbl(
		crit_row,
		_t("ui.refining.grade_odds.crit_label", {"pct": "%.1f" % p_crit}),
		14,
		CRIT_SEAL_INK,
		false,
		&"",
		"KhiVanCritLabel"
	)
	TooltipLayer.set_tip(
		crit_lbl,
		{
			"title": _t("ui.refining.grade_odds.crit_tip_title"),
			"fact": "%.1f%%" % p_crit,
			"summary": _t("ui.refining.grade_odds.crit_tip_summary")
		}
	)


func _build_upgrade_diff_and_locks(parent: Control) -> void:
	var diff: Dictionary = Dictionary(_preview.get("diff", {}))
	if not diff.is_empty():
		var bef: Dictionary = Dictionary(diff.get("before", {}))
		var aft: Dictionary = Dictionary(diff.get("after", {}))
		var dc := _UI.panel_vbox(
			parent,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2),
			3,
			"BeforeAfterDiffCard"
		)
		_UI.lbl(dc, _t("ui.refining.diff.heading"), 14, Illustrated.INK, false, &"RowLabel")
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
			[
				_t("ui.refining.diff.tier_grade", {"bt": bt, "bg": _grade_word(bg), "at": at, "ag": _grade_word(ag)}),
				0.0
			],
			["ATK: %d  →  %d (%s)" % [int(batk), int(aatk), _delta_text(aatk - batk)], aatk - batk],
			["DEF: %d  →  %d (%s)" % [int(bdef), int(adef), _delta_text(adef - bdef)], adef - bdef],
			[
				_t(
					"ui.refining.diff.value",
					{"bval": _fmt_int(bval), "aval": _fmt_int(aval), "delta": _delta_text(float(aval - bval))}
				),
				float(aval - bval)
			],
		]
		for row_spec in lines_arr:
			var l := _UI.lbl(null, str(row_spec[0]))
			var dv: float = float(row_spec[1])
			var row_col: Color = Illustrated.INK
			if dv > 0.01:
				row_col = _good_ink()
			elif dv < -0.01:
				row_col = _bad_ink()
			_UI.ctl(l, {"fc": row_col, "fs": 14})
			dc.add_child(l)
	if sub_mode == SUB_TEMPER_B:
		var cap_b: int = clampi(int(_preview.get("grade_cap", 0)), 0, 4)
		_UI.wlbl(
			parent,
			_t("ui.refining.diff.mode_b_note", {"cap": _grade_word(cap_b)}),
			14,
			Illustrated.INK,
			&"",
			"ModeBNote"
		)

	# Mode A: 1-Affix Lock radio group (disabled when affixes.size() <= 1; 2.0x vs 1.0x Forge-Scarred free lock)
	if sub_mode == SUB_TEMPER_A:
		var art: Dictionary = _find_artifact(selected_artifact_id)
		var affixes: Array = Array(art.get("affixes", []))
		var scarred: bool = bool(Dictionary(view.get("crafter", {})).get("has_forge_scarred", false))
		var can_lock: bool = affixes.size() >= 2
		if not can_lock:
			locked_affix_id = ""
		var lcol := _UI.panel_vbox(
			parent, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2), 4, "ModeALockPanel"
		)
		var lhead := _UI.hflow(lcol, 6)
		var lh := _UI.lbl(
			lhead,
			_t(
				"ui.refining.lock.heading",
				{"mode": _t("ui.refining.lock.mode_free") if scarred else _t("ui.refining.lock.mode_double")}
			),
			14,
			Illustrated.GILT,
			false,
			&"RowLabel"
		)
		_UI.apply_surface_ink(lh, &"paper", true)
		if scarred:
			var fbadge := _make_dark_badge(
				_t("ui.refining.lock.free_badge"), Illustrated.BRASS, "badge_lock_brass", colourblind
			)
			fbadge.name = "ForgeScarredFreeLockBadge"
			lhead.add_child(fbadge)
		if not can_lock:
			_UI.lbl(lcol, _t("ui.refining.lock.disabled_note"), 14, DISABLED_TEXT, false, &"", "ModeALockDisabledNote")
		else:
			var none_btn := _UI.btn(lcol, "", Callable(), "LockAffix_none", &"", Vector2(0, 30))
			_UI.ctl(none_btn, {"toggle": true, "pressed": locked_affix_id == "", "align": HORIZONTAL_ALIGNMENT_LEFT})
			none_btn.text = _t("ui.refining.lock.none_btn", {"mark": ""}).strip_edges()
			_UI.style_active_tab(none_btn, locked_affix_id == "", true)
			if locked_affix_id == "":
				_set_btn_icon(none_btn, "seal_jade", 14, colourblind, 5)
			none_btn.pressed.connect(
				func():
					locked_affix_id = ""
					_update_preview_only()
			)
			for raw_af in affixes:
				if not (raw_af is Dictionary):
					continue
				var af: Dictionary = raw_af as Dictionary
				var aid: String = str(af.get("id", af.get("stat", "")))
				var albl: String = str(af.get("name", ""))
				if albl.is_empty():
					albl = affix_display_name(aid, _loc())
				var is_lk: bool = locked_affix_id == aid
				var ab := _UI.btn(
					lcol,
					_t(
						"ui.refining.lock.affix_btn",
						{
							"mark": "",
							"name": albl,
							"cost":
							_t("ui.refining.lock.free_short") if scarred else _t("ui.refining.lock.double_short")
						}
					).strip_edges(),
					Callable(),
					"LockAffix_" + aid,
					&"",
					Vector2(0, 30)
				)
				_UI.ctl(ab, {"toggle": true, "pressed": is_lk, "align": HORIZONTAL_ALIGNMENT_LEFT})
				_UI.style_active_tab(ab, is_lk, true)
				_set_btn_icon(ab, "seal_jade" if is_lk else "badge_lock_brass", 14, colourblind, 5)
				ab.pressed.connect(
					func():
						locked_affix_id = aid
						_update_preview_only()
				)

	# Mode-A Masterwork Art Re-Attunement card for Grade 3-4 bound items with a masterwork art (T1-06).
	var sel_art_re: Dictionary = _find_artifact(selected_artifact_id)
	if _can_show_reattune_art_card(sel_art_re):
		_build_reattune_masterwork_art_card(parent, sel_art_re)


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


func _selected_mats_payload() -> Array:
	var mats_arr: Array = []
	var keys: Array = selected_mats.keys()
	keys.sort()
	for iid in keys:
		var q: int = int(selected_mats[iid])
		if q > 0:
			mats_arr.append({"item_id": str(iid), "qty": q})
	return mats_arr


static func _build_delta_matched_arts(delta: Dictionary) -> int:
	if delta.has("matched_art_count"):
		return int(delta.get("matched_art_count", 0))
	var max_hits: int = 0
	for raw_m in Array(delta.get("matched_mods", [])):
		if raw_m is Dictionary:
			max_hits = maxi(max_hits, int((raw_m as Dictionary).get("matched_art_count", 0)))
	if max_hits > 0:
		return max_hits
	return int(delta.get("matched_mod_count", 0))


func _resolve_build_delta(req: Dictionary, fallback_src: Dictionary, entity_key: String) -> Dictionary:
	if build_delta_reader.is_valid():
		var raw_v: Variant = build_delta_reader.call(req)
		if raw_v is Dictionary and not (raw_v as Dictionary).is_empty():
			return raw_v as Dictionary
	if _preview.get("build_delta", null) is Dictionary and not (_preview["build_delta"] as Dictionary).is_empty():
		return _preview["build_delta"] as Dictionary
	if fallback_src.get("build_delta", null) is Dictionary and not (fallback_src["build_delta"] as Dictionary).is_empty():
		return fallback_src["build_delta"] as Dictionary
	var card_v: Variant = fallback_src.get("card", null)
	if card_v is Dictionary:
		var cd: Dictionary = card_v as Dictionary
		if cd.get("build_delta", null) is Dictionary and not (cd["build_delta"] as Dictionary).is_empty():
			return cd["build_delta"] as Dictionary
		if cd.get("compare", null) is Dictionary and not (cd["compare"] as Dictionary).is_empty():
			var cmp: Dictionary = cd["compare"] as Dictionary
			if cmp.has("delta_power") or cmp.has("matched_art_count"):
				return cmp
	var map_v: Variant = view.get("build_deltas", null)
	if map_v is Dictionary and entity_key != "" and (map_v as Dictionary).get(entity_key, null) is Dictionary:
		return (map_v as Dictionary)[entity_key] as Dictionary
	return {}


func _build_build_delta_ribbon(
	parent: Control, req: Dictionary, fallback_src: Dictionary, entity_key: String
) -> PanelContainer:
	var bd: Dictionary = _resolve_build_delta(req, fallback_src, entity_key)
	if bd.is_empty() or bool(bd.get("suppressed", false)) or not bool(bd.get("ok", true)):
		return null
	if not (bd.has("delta_power") or bd.has("matched_art_count") or bd.has("matched_mods") or bd.has("matched_mod_count")):
		return null
	var dp: float = float(bd.get("delta_power", 0.0))
	var bp: float = float(bd.get("before_power", 0.0))
	var ap: float = float(bd.get("after_power", 0.0))
	var sign_s: String = ("+%d" % roundi(dp)) if dp > 0.5 else (("%d" % roundi(dp)) if dp < -0.5 else "±0")
	var arts_n: int = _build_delta_matched_arts(bd)
	var inact_n: int = int(bd.get("inactive_mod_count", 0))
	var has_ba: bool = bp > 0.01 or ap > 0.01
	var txt: String = (
		_tf(
			"ui.refining.build_delta.ribbon",
			"Δ Power: {delta} ({before} → {after}) · {arts} matched arts",
			{"delta": sign_s, "before": "%d" % roundi(bp), "after": "%d" % roundi(ap), "arts": arts_n}
		)
		if has_ba
		else _tf(
			"ui.refining.build_delta.ribbon_short",
			"Δ Power: {delta} · {arts} matched arts",
			{"delta": sign_s, "arts": arts_n}
		)
	)
	if inact_n > 0:
		txt += " · " + _tf("ui.refining.build_delta.unmatched", "{n} unmatched", {"n": inact_n})
	var req_sub: String = str(req.get("sub_mode", req.get("op", ""))).strip_edges().to_lower()
	if bool(bd.get("base_stat_projection_only", false)) or req_sub in [SUB_TEMPER_B, "elevate"]:
		txt += " · " + _tf(
			"ui.refining.build_delta.base_projection_note",
			"Base-stat projection (+ random affix / masterwork art rolled separately)"
		)
	var ink_col: Color = _good_ink() if dp > 0.5 else (_bad_ink() if dp < -0.5 else Illustrated.INK)
	var bg_col: Color = _good_bg() if dp > 0.5 else Illustrated.PAPER_TILE
	var border_col: Color = _good_ink() if dp > 0.5 else (_bad_ink() if dp < -0.5 else Illustrated.BRASS_DIM)
	var ribbon := _UI.panel(parent, Illustrated.recess(bg_col, border_col, 1, 5.0, 2), "BuildDeltaRibbon")
	var hrow := _UI.hbox(ribbon, 6, "BuildDeltaRibbonRow", true)
	_add_sym_icon(hrow, "sym_check_ok" if dp >= 0.0 and arts_n > 0 else "rating", 15, colourblind)
	var rlbl := _UI.lbl(hrow, txt, 13, ink_col, false, &"RowLabel", "BuildDeltaRibbonLabel", true)
	_UI.ctl(rlbl, {"sfv": Control.SIZE_SHRINK_CENTER, "clip": true, "overrun": TextServer.OVERRUN_TRIM_ELLIPSIS})
	ribbon.accessibility_name = txt
	var tip_lines: Array = []
	if bd.has("delta_offense") or bd.has("delta_defense"):
		tip_lines.append("Δ ATK %+.1f · Δ DEF %+.1f" % [float(bd.get("delta_offense", 0.0)), float(bd.get("delta_defense", 0.0))])
	TooltipLayer.set_tip(
		ribbon,
		{
			"title": _tf("ui.refining.build_delta.tip_title", "Build Impact Preview"),
			"fact": txt,
			"summary": _tf(
				"ui.refining.build_delta.tip_summary",
				"Projected combat power and active art synergy before committing a season."
			),
			"lines": tip_lines,
		}
	)
	return ribbon


static func _artifact_masterwork_art(art: Dictionary) -> String:
	var direct: String = str(art.get("masterwork_art", "")).strip_edges()
	if direct != "":
		return direct
	var arts_arr: Array = Array(art.get("arts", []))
	if not arts_arr.is_empty():
		var first_v: Variant = arts_arr[0]
		if first_v is Dictionary:
			return str((first_v as Dictionary).get("name", (first_v as Dictionary).get("id", ""))).strip_edges()
		return str(first_v).strip_edges()
	var qd: Variant = art.get("reattune_quote", null)
	if qd is Dictionary:
		return str((qd as Dictionary).get("current_art", "")).strip_edges()
	return ""


func _can_show_reattune_art_card(art: Dictionary) -> bool:
	if art.is_empty():
		return false
	if bool(art.get("can_reattune_art", false)):
		return true
	var g: int = int(art.get("grade", 0))
	if g < 3 or g > 4:
		return false
	if str(art.get("named", "")) != "" or bool(art.get("unique", false)):
		return false
	if bool(art.get("is_zero_stat", false)):
		return false
	return (
		_artifact_masterwork_art(art) != ""
		or bool(art.get("has_masterwork_art", false))
	)


func _selected_mats_for_refinery() -> Array:
	var out: Array = []
	var keys: Array = selected_mats.keys()
	keys.sort()
	for iid in keys:
		var q: int = int(selected_mats[iid])
		if q > 0:
			out.append({"id": str(iid), "take": q})
	return out


func _resolve_reattune_quote(art: Dictionary) -> Dictionary:
	if reattune_quote_reader.is_valid():
		var mats_payload: Array = _selected_mats_payload()
		var q_opts: Dictionary = (
			{"mats": mats_payload, "materials": _selected_mats_for_refinery()}
			if not mats_payload.is_empty()
			else {}
		)
		var raw_q: Variant = reattune_quote_reader.call(selected_artifact_id, q_opts)
		if raw_q is Dictionary and not (raw_q as Dictionary).is_empty():
			return raw_q as Dictionary
	if art.get("reattune_quote", null) is Dictionary and not (art["reattune_quote"] as Dictionary).is_empty():
		return art["reattune_quote"] as Dictionary
	var base_chance: float = float(_preview.get("p_refine", 0.0)) * 100.0
	if art.has("reattune_fuel"):
		return {
			"ok": bool(art.get("can_reattune_art", true)),
			"fuel": int(art.get("reattune_fuel", 0)),
			"gp_fee": int(art.get("reattune_gp_fee", 0)),
			"chance": float(art.get("reattune_chance", base_chance)),
			"current_art": _artifact_masterwork_art(art),
			"reason": str(art.get("reattune_reason", "")),
		}
	return {
		"ok": true,
		"fuel": int(_preview.get("fuel_total", 0)),
		"gp_fee": 0,
		"chance": base_chance,
		"current_art": _artifact_masterwork_art(art),
		"reason": "",
	}


func _build_reattune_masterwork_art_card(parent: Control, art: Dictionary) -> PanelContainer:
	var quote: Dictionary = _resolve_reattune_quote(art)
	var cur_art: String = str(quote.get("current_art", _artifact_masterwork_art(art)))
	var cur_art_disp: String = _t_dyn(cur_art) if cur_art != "" else _t("ui.fight.none")
	var fuel_lt: int = maxi(0, int(quote.get("fuel", 0)))
	var gp_fee: int = maxi(0, int(quote.get("gp_fee", 0)))
	var total_cost: int = fuel_lt + gp_fee
	var odds_pct: float = float(quote.get("chance", float(_preview.get("p_refine", 0.0)) * 100.0))
	var card_col := _UI.panel_vbox(
		parent,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 3),
		4,
		"ReattuneMasterworkArtCard"
	)
	var hrow := _UI.hbox(card_col, 6)
	_add_sym_icon(hrow, "badge_star_dao", 16, colourblind)
	var head_lbl := _UI.lbl(
		hrow,
		_tf("ui.refining.reattune.heading", "Re-Attune Masterwork Art (Mode A)"),
		14,
		Illustrated.GILT,
		false,
		&"RowLabel"
	)
	_UI.apply_surface_ink(head_lbl, &"paper", true)
	var art_lbl := _UI.wlbl(
		card_col,
		_tf("ui.refining.reattune.current_art", "Current Masterwork Art: {art}", {"art": cur_art_disp}),
		13,
		Illustrated.INK,
		&"",
		"ReattuneCurrentArtLabel",
		true
	)
	_UI.apply_surface_ink(art_lbl, &"paper", false)
	var cost_txt: String = (
		_tf(
			"ui.refining.reattune.cost_line_gp",
			"Cost: {fuel} + {gp_fee} Kiln Fee · Odds: {pct}% · Safe-fail preserves affixes, grade & tier.",
			{
				"fuel": HudReadouts.stones_text(float(fuel_lt)),
				"gp_fee": HudReadouts.stones_text(float(gp_fee)),
				"pct": "%.0f" % odds_pct,
			}
		)
		if gp_fee > 0
		else _tf(
			"ui.refining.reattune.cost_line",
			"Cost: {fuel} · Odds: {pct}% · Safe-fail preserves affixes, grade & tier.",
			{"fuel": HudReadouts.stones_text(float(fuel_lt)), "pct": "%.0f" % odds_pct}
		)
	)
	var cost_lbl := _UI.wlbl(card_col, cost_txt, 13, Illustrated.INK, &"", "ReattuneCostLabel", true)
	_UI.apply_surface_ink(cost_lbl, &"paper", true)
	var locks_d: Dictionary = Dictionary(view.get("locks", {}))
	var is_locked: bool = locked or _busy_job or bool(locks_d.get("event_waiting", false))
	var q_ok: bool = bool(quote.get("ok", true))
	var why_dis: String = ""
	if is_locked:
		why_dis = _t("ui.window.locked_event_waits")
	elif not q_ok:
		why_dis = str(quote.get("reason", _t("ui.refining.commit.cannot_proceed")))
	var btn_lbl: String = (
		_tf(
			"ui.refining.reattune.btn",
			"Re-Attune Masterwork Art ({cost})",
			{"cost": HudReadouts.stones_text(float(total_cost))}
		)
		if total_cost > 0
		else _tf("ui.refining.reattune.btn_plain", "Re-Attune Masterwork Art")
	)
	var iid_to_emit: String = str(art.get("item_id", selected_artifact_id))
	var rbtn := _UI.btn(
		card_col,
		btn_lbl,
		func():
			var sel_ref_mats: Array = _selected_mats_for_refinery()
			if not sel_ref_mats.is_empty():
				_dispatch_commit("reattune_masterwork_art", [iid_to_emit, {"materials": sel_ref_mats}])
			else:
				_dispatch_commit("reattune_masterwork_art", [iid_to_emit]),
		"ReattuneMasterworkArtBtn",
		&"CommitButton" if why_dis == "" else &"",
		Vector2(0, 34),
		{
			"title": _tf("ui.refining.reattune.heading", "Re-Attune Masterwork Art (Mode A)"),
			"summary": why_dis if why_dis != "" else _tf(
				"ui.refining.reattune.tip_summary",
				"Re-rolls this Grade 3–4 bound artifact's masterwork art from its archetype pool (1 season, safe-fail)."
			),
		},
		why_dis != ""
	)
	rbtn.accessibility_name = btn_lbl if why_dis == "" else "%s — %s" % [btn_lbl, why_dis]
	if why_dis != "":
		_style_disabled_button(rbtn)
		_set_btn_icon(rbtn, "badge_lock_brass", 15, colourblind, 5)
	else:
		_set_btn_icon(rbtn, "badge_star_dao", 15, colourblind, 5)
	return card_col.get_parent() as PanelContainer


func _build_affix_bias_section() -> void:
	var sec_bias: VBoxContainer = _make_section(_r4_col, _t("ui.refining.bias.heading"), false, "badge_combat_jian")
	sec_bias.name = "AffixBiasSection"
	var weights: Dictionary = Dictionary(_preview.get("affix_weights", {}))
	if weights.is_empty():
		_UI.wlbl(sec_bias, _t("ui.refining.bias.empty"), 14, Illustrated.INK)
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
		var k_disp: String = affix_display_name(str(k), _loc())
		var brow := _UI.hbox(grid, 5)
		_add_sym_icon(brow, "seal_jade", 14, colourblind)
		var rl := _UI.lbl(brow, "%s: ×%.1f" % [k_disp, wv], 14, _good_ink(), false, &"", "Bias_" + str(k))
		_UI.ctl(
			rl,
			{
				"fm": Control.FOCUS_ALL,
				"tip":
				{
					"title": _t("ui.refining.bias.tip_title", {"stat": k_disp}),
					"fact": _t("ui.refining.bias.tip_fact", {"wt": "%.1f" % wv}),
					"summary": _t("ui.refining.bias.tip_summary")
				}
			}
		)
	if shown == 0:
		_UI.wlbl(sec_bias, _t("ui.refining.bias.baseline"), 14, Illustrated.INK)


func _build_fuel_section() -> void:
	var sec_fuel: VBoxContainer = _make_section(_r4_col, _t("ui.refining.fuel.heading"), false, "lt")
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
		_add_ink_line(
			sec_fuel,
			_t("ui.refining.fuel.commission_line", {"payee": payee_lbl, "fee": _fmt_int(fuel_fee)}),
			14
		)
	else:
		_add_ink_line(sec_fuel, _t("ui.refining.fuel.hoa_cut_line", {"cut": "%.1f" % fcut}), 14)
	var after_lt: int = lt_have - fuel_tot
	var tot_row := _UI.hbox(sec_fuel, 5)
	_add_sym_icon(tot_row, "lt", 16, colourblind)
	var tot_lbl := _UI.lbl(
		tot_row,
		_t(
			"ui.refining.fuel.total_line",
			{
				"total": _fmt_int(fuel_tot),
				"after": _fmt_int(after_lt),
				"status": "" if after_lt >= 0 else _t("ui.refining.fuel.short_tag")
			}
		).strip_edges(),
		16,
		Illustrated.INK if after_lt >= 0 else _bad_ink(),
		false,
		&"RowLabel",
		"TotalFuelLabel"
	)
	_UI.apply_surface_ink(tot_lbl, &"paper", false, &"" if after_lt >= 0 else &"bad")
	if after_lt < 0:
		tot_lbl.add_theme_color_override(&"font_color", _bad_ink())
	_add_sym_icon(tot_row, "seal_jade" if after_lt >= 0 else "seal_vermilion", 14, colourblind)
	tot_lbl.focus_mode = Control.FOCUS_ALL
	var fee_extra: String = _t("ui.refining.fuel.fee_extra", {"payee": payee_lbl}) if fuel_fee > 0 else ""
	TooltipLayer.set_tip(
		tot_lbl,
		{
			"title": _t("ui.refining.fuel.tip_title"),
			"fact": _t("ui.refining.fuel.tip_fact", {"amt": _fmt_int(fuel_tot)}),
			"summary": _t("ui.refining.fuel.tip_summary", {"extra": fee_extra, "have": _fmt_int(lt_have)})
		}
	)
	var xp_row := _UI.hbox(sec_fuel, 5)
	_add_sym_icon(xp_row, "badge_star_dao", 15, colourblind)
	var xp_lbl := _UI.lbl(xp_row, "", 0, null, false, &"", "XpPreviewLabel")
	xp_lbl.text = (
		_t("ui.refining.fuel.xp_commission")
		if _current_op() == "commission"
		else _t("ui.refining.fuel.xp_gain", {"succ": int(xp_s), "fail": int(xp_f)})
	)
	_UI.apply_surface_ink(xp_lbl, &"paper", false)
	_UI.ctl(xp_lbl, {"fs": 14})


func _build_advisories_section() -> void:
	var advs: Array = _collect_advisories()
	if advs.is_empty():
		return
	var col := _UI.panel_vbox(
		_r4_col, Illustrated.recess(WARN_BANNER_BG, WARN_BANNER_BORDER, 1, 6.0, 3), 3, "AdvisoriesBanner"
	)
	for a in advs:
		var arow := _UI.hbox(col, 6)
		_add_sym_icon(arow, "status_warn", 16, colourblind)
		_UI.wlbl(arow, str(a), 14, Illustrated.INK, &"", "", true)


# --- R4 Tab 4: Natal Bond Status & Cap #3 Card ----------------------------------------------------------------


func _build_r4_natal() -> void:
	var sec_cur: VBoxContainer = _make_section(_r4_col, _t("ui.refining.natal.current_heading"), false, "badge_star_dao")
	sec_cur.name = "CurrentNatalCard"
	var natal: Dictionary = Dictionary(view.get("natal", {}))
	var nid: String = str(natal.get("natal_item_id", ""))
	var n_seasons: int = int(natal.get("natal_seasons", 0))
	var n_paused: bool = bool(natal.get("natal_paused", false))
	var n_pct: float = float(natal.get("natal_bonus_pct", 0.0))
	var has_single: bool = bool(natal.get("has_single_artifact", false))
	var has_cap3: bool = bool(natal.get("has_cap_3", false))
	var cap3_active: bool = nid != ""  # W4: Cap #3 extra slot keyed STRICTLY on natal_item_id != ""
	if nid == "":
		var empty_slot := _UI.panel(
			sec_cur, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 10.0, 3), "EmptyNatalSlot"
		)
		_UI.wlbl(empty_slot, _t("ui.refining.natal.empty_desc"), 16, Illustrated.INK)
	else:
		var card_d: Dictionary = Dictionary(natal.get("natal_item_card", {}))
		var hdr_d: Dictionary = Dictionary(card_d.get("header", {}))
		var n_name: String = str(hdr_d.get("name", nid))
		var n_icon: String = str(hdr_d.get("icon", ""))
		var n_rar: int = int(hdr_d.get("rarity", 3))
		var top_row := _UI.hbox(sec_cur, 10)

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
		var info := _UI.vbox(top_row, 4, "", true)
		_UI.lbl(info, n_name, 0, Illustrated.INK, false, &"HeadingLabel", "CurrentNatalName")
		var status_row := _UI.hflow(info, 8)
		var state_lbl: String = (
			_t("ui.refining.natal.state_paused") if n_paused else _t("ui.refining.natal.state_active")
		)
		var st_badge := _make_dark_badge(
			state_lbl,
			RosewoodTheme.semantic_bad_wood(colourblind) if n_paused else Illustrated.BRASS,
			"seal_vermilion" if n_paused else "seal_jade",
			colourblind
		)
		st_badge.name = "NatalStateBadge"
		st_badge.focus_mode = Control.FOCUS_ALL
		var tenure_s: String = format_natal_tenure(n_seasons, _loc())
		_UI.ctl(
			st_badge,
			{
				"a11y":
				_t(
					"ui.refining.natal.badge_a11y",
					{"name": n_name, "state": state_lbl, "tenure": tenure_s, "pct": "%.1f" % n_pct}
				),
				"tip":
				{
					"title": _t("ui.refining.natal.state_tip_title"),
					"fact":
					state_lbl if n_paused else _t("ui.refining.natal.state_active_fact", {"pct": "%.1f" % n_pct}),
					"summary": _t("ui.refining.natal.state_tip_summary")
				}
			}
		)
		status_row.add_child(st_badge)
		_add_ink_line(info, _t("ui.refining.natal.nourishment_line", {"tenure": tenure_s, "seasons": n_seasons}), 16)
		var mult_txt: String = _t("ui.refining.natal.bonus_base", {"pct": "%.1f" % n_pct})
		if has_single:
			mult_txt += _t("ui.refining.natal.bonus_single", {"pct": "%.1f" % (n_pct * 2.5)})
		_UI.wlbl(
			info,
			_t("ui.refining.natal.live_bonus", {"val": mult_txt}),
			16,
			_good_ink() if not n_paused else Illustrated.INK,
			&"",
			"NatalBonusLabel"
		)
		if n_paused:
			var pbox := _UI.panel(
				sec_cur, Illustrated.recess(WARN_BANNER_BG, WARN_BANNER_BORDER, 2, 6.0, 2), "NatalPausedBanner"
			)
			_UI.wlbl(pbox, _t("ui.refining.natal.paused_banner", {"tenure": tenure_s}), 14, Illustrated.INK)

	# Đạo Đồ Capability #3 banner (strictly keyed on c.natal_item_id != "", never circularly on not natal_paused)
	var cap_box := _UI.panel(
		null,
		Illustrated.recess(
			_good_bg() if (has_cap3 and cap3_active) else Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 2, 6.0, 2
		),
		"Cap3NatalBanner"
	)
	var cap_lbl := Label.new()
	if has_cap3:
		if cap3_active:
			cap_lbl.text = _t(
				"ui.refining.natal.cap3_active",
				{"paused_note": _t("ui.refining.natal.cap3_paused_note") if n_paused else ""}
			)
		else:
			cap_lbl.text = _t("ui.refining.natal.cap3_unlocked")
	else:
		cap_lbl.text = _t("ui.refining.natal.cap3_locked")
	cap_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(cap_lbl, {"fc": Illustrated.INK, "fs": 14})
	cap_box.add_child(cap_lbl)
	sec_cur.add_child(cap_box)

	# Selected candidate preview
	var sec_cand: VBoxContainer = _make_section(
		_r4_col, _t("ui.refining.natal.candidate_heading"), false, "item:artifact_phi_kiem"
	)
	var cand: Dictionary = _find_artifact(selected_natal_id)
	if cand.is_empty():
		_add_ink_line(sec_cand, _t("ui.refining.natal.choose_candidate"), 14)
	else:
		var cand_slot: String = str(cand.get("active_slot", ""))
		_add_ink_line(
			sec_cand,
			_t(
				"ui.refining.natal.candidate_target",
				{
					"name": str(cand.get("name", selected_natal_id)),
					"slot": _slot_label(cand_slot) if cand_slot != "" else _t("ui.refining.natal.unslotted_slot"),
					"atk": int(cand.get("attack", 0)),
					"def": int(cand.get("defense", 0)),
				}
			),
			16
		)
		_add_ink_line(sec_cand, _t("ui.refining.natal.candidate_cost"), 14)
		_add_ink_line(sec_cand, _t("ui.refining.natal.candidate_step9b"), 14)
		if nid != "" and nid != selected_natal_id:
			var warn_sw := _UI.panel(
				sec_cand, Illustrated.recess(WARN_BANNER_BG, WARN_BANNER_BORDER, 1, 6.0, 2), "NatalSwitchWarning"
			)
			_UI.wlbl(
				warn_sw,
				_t(
					"ui.refining.natal.switch_warning",
					{"tenure": format_natal_tenure(n_seasons, _loc()), "pct": "%.1f" % n_pct}
				),
				14,
				Illustrated.INK
			)


# --- R5 Pinned Commit Bar + Confirm-in-Place + 7-Tier Precedence ----------------------------------------------


func _refresh_commit_bar() -> void:
	if _r5_bar == null or not is_instance_valid(_r5_bar):
		return
	_kill_tween(_confirm_tween)
	_confirm_tween = null
	_kill_tween(_refusal_tween)
	_refusal_tween = null
	_UI.clear(_r5_bar)
	var comp: bool = is_compact_layout()
	_r5_bar.add_theme_stylebox_override(
		&"panel", Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 8.0 if not comp else 6.0, 3)
	)
	var vbox := _UI.vbox(_r5_bar, 5)

	# Transient refusal strip (2 s hold; 2 px border for Godot 4.7 non-feathered clarity)
	_refusal_strip = _UI.panel(vbox, Illustrated.recess(WARN_BANNER_BG, _bad_ink(), 2, 5.0, 2), "RefusalStrip")
	_refusal_strip.visible = false
	_refusal_label = _UI.wlbl(_refusal_strip, "", 14, _bad_ink())

	# Inline Confirm in place (never times out, never a popup; 100 ms ease-out or 0 ms Reduced Motion)
	if is_confirm_armed():
		var cbox := _UI.panel(
			vbox, Illustrated.recess(WARN_BANNER_BG, WARN_BANNER_BORDER, 2, 6.0, 2), "ConfirmInPlaceBox"
		)
		var cc := _UI.vbox(cbox, 5)
		_UI.wlbl(
			cc,
			str(_armed_confirm.get("text", _t("ui.refining.confirm.default_prompt"))),
			14,
			Illustrated.INK,
			&"",
			"ConfirmPromptLabel"
		)
		var crow := _UI.hbox(cc, 8)
		var ok_btn := _UI.btn(
			crow, _t("ui.refining.confirm.btn"), Callable(), "ConfirmCommitBtn", &"CommitButton", Vector2(100, 36)
		)
		_attach_brass_hover(ok_btn)
		ok_btn.pressed.connect(_execute_confirmed_commit)
		var cancel_btn := _UI.btn(crow, _t("ui.common.cancel"), Callable(), "CancelCommitBtn", &"", Vector2(90, 36))
		_attach_brass_hover(cancel_btn)
		cancel_btn.pressed.connect(_disarm_confirm)
		_play_confirm_enter(cbox)
		if bool(_armed_confirm.get("focus_cancel", false)):
			focus_later(cancel_btn)
		else:
			focus_later(ok_btn)
		return
	var blocker: String = resolve_commit_blocker()
	var can_commit: bool = blocker == ""
	var bar_row := _UI.hflow(vbox, 10, 4)
	if comp and tab_idx != TAB_NATAL:
		var p_pct: float = float(_preview.get("p_refine", 0.0)) * 100.0
		var ft: int = int(_preview.get("fuel_total", 0))
		var cmp_box := _UI.hbox(bar_row, 4, "CompactSummaryRow")
		cmp_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_add_sym_icon(cmp_box, "lt", 15, colourblind)
		_UI.lbl(
			cmp_box,
			_t("ui.refining.commit.compact_summary", {"pct": "%.1f" % p_pct, "fuel": _fmt_int(ft)}),
			14,
			Illustrated.INK,
			false,
			&"",
			"CompactSummaryPill"
		)
	if _busy_job:
		_busy_label = _UI.lbl(
			bar_row,
			_t("ui.refining.commit.busy_attuning") if tab_idx == TAB_NATAL else _t("ui.refining.commit.busy_forging"),
			16,
			Illustrated.GILT,
			false,
			&"RowLabel",
			"BusyStatusLabel"
		)
	else:
		_busy_label = null
	var commit_btn := _UI.btn(null, "", Callable(), "CommitButton", &"", Vector2(220, 44))
	commit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label_txt: String = _commit_button_label()
	if can_commit:
		commit_btn.text = ""
		commit_btn.theme_type_variation = &"CommitButton"
		commit_btn.disabled = false
		commit_btn.accessibility_name = label_txt
		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		commit_btn.add_child(cc)
		_UI.rtxt(cc, _commit_button_bbcode(label_txt), 16, Illustrated.BONE, false, "CommitButtonRichLabel", false, label_txt)
		_attach_brass_hover(commit_btn)
		TooltipLayer.set_tip(commit_btn, {"title": label_txt, "summary": _t("ui.refining.commit.tip_summary")})
		commit_btn.pressed.connect(_on_commit_pressed)
	else:
		# R-10 single-source state signalling: keep disabled CTA concise and show the full wrapped blocker once below.
		var locked_verb: String = label_txt.split(" · ", false)[0].strip_edges() if label_txt != "" else _t("ui.refining.commit.btn_default")
		commit_btn.text = "%s (%s)" % [locked_verb, _t("ui.common.locked")]
		commit_btn.disabled = true
		_style_disabled_button(commit_btn)
		_set_btn_icon(commit_btn, "badge_lock_brass", 16, colourblind, 5)
		_UI.ctl(
			commit_btn,
			{
				"a11y": _t("ui.refining.commit.unavailable_a11y", {"reason": blocker}),
				"tip": {"title": _t("ui.refining.commit.cannot_proceed"), "summary": blocker}
			}
		)
	bar_row.add_child(commit_btn)
	if not can_commit and not _busy_job:
		_UI.wlbl(vbox, blocker, 14, DISABLED_TEXT, &"", "BlockerReasonLabel", true)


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
	if (
		not bool(_preview.get("ok", false))
		and (
			p_code
			in [
				"missing_catalyst",
				"catalyst_missing",
				"low_rarity_material",
				"forbidden_material",
				"insufficient_materials",
				"bad_quantity"
			]
		)
	):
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
			"focus_cancel": bool(confirm_info.focus_cancel)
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
			reasons.append(
				_t(
					"ui.refining.confirm.natal_switch",
					{"tenure": format_natal_tenure(n_s, _loc()), "pct": "%.1f" % n_pct}
				)
			)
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
	var cost_s: String = (
		_t("ui.refining.confirm.cost_lt", {"cost": _fmt_int(ft)})
		if tab_idx != TAB_NATAL
		else _t("ui.refining.confirm.cost_natal")
	)
	return {
		"required": true,
		"text": _t("ui.refining.confirm.line", {"reasons": " ".join(reasons), "cost": cost_s}),
		"focus_cancel": focus_cancel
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
	var card := _UI.panel(center, null, "R6ResultCard")
	var card_w: float = 520.0 if is_compact_layout() else 620.0
	card.custom_minimum_size = Vector2(card_w, 0)
	var border_col: Color = (
		CRIT_SEAL_INK
		if is_crit
		else (
			_good_ink()
			if outcome == "safe_fail"
			else (_bad_ink() if outcome == "cracked_billet" else Illustrated.BRASS)
		)
	)
	card.add_theme_stylebox_override(
		&"panel",
		Illustrated.box(
			Illustrated.PAPER, border_col, 3 if (is_crit or outcome in ["safe_fail", "cracked_billet"]) else 2, 12.0, 4
		)
	)
	var col := _UI.vbox(card, 8)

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
	var head_row := _UI.hbox(col, 8)
	var head_icon_id: String = (
		"badge_star_dao"
		if is_crit
		else (
			"status_shield"
			if outcome == "safe_fail"
			else ("seal_vermilion" if outcome == "cracked_billet" else "seal_jade")
		)
	)
	_add_sym_icon(head_row, head_icon_id, 20, colourblind)
	var hlbl := _UI.wlbl(head_row, head_txt, 0, head_col, &"TitleLabel", "R6OutcomeHeading", true)
	hlbl.focus_mode = Control.FOCUS_ALL
	var seal_ref: PanelContainer = null
	if is_crit:
		var seal := _UI.panel(head_row, Illustrated.recess(CRIT_SEAL_BG, CRIT_SEAL_INK, 2, 4.0, 3), "KhiVanCritSeal")
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var seal_row := _UI.hbox(seal, 4)
		_add_sym_icon(seal_row, "badge_star_dao", 14, colourblind)
		_UI.lbl(seal_row, _t("ui.refining.r6.pill_crit"), 14, CRIT_SEAL_INK, false, &"RowLabel")
		seal_ref = seal
	elif outcome == "safe_fail":
		var sf_pill := _make_dark_badge(_t("ui.refining.r6.pill_safe_fail"), _good_ink(), "status_shield", colourblind)
		sf_pill.name = "SafeFailureSeal"
		sf_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head_row.add_child(sf_pill)
	elif outcome == "cracked_billet":
		var cb_pill := _make_dark_badge(_t("ui.refining.r6.pill_cracked"), _bad_ink(), "seal_vermilion", colourblind)
		cb_pill.name = "CrackedBilletSeal"
		cb_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head_row.add_child(cb_pill)
	if outcome == "safe_fail":
		var sf_box := _UI.panel(col, Illustrated.recess(_good_bg(), _good_ink(), 2, 7.0, 3), "SafeFailureOutcomeBanner")
		var sf_row := _UI.hbox(sf_box, 6)
		_add_sym_icon(sf_row, "status_shield", 16, colourblind)
		_UI.wlbl(sf_row, _t("ui.refining.r6.banner_safe_fail"), 14, _good_ink(), &"", "", true)
	elif outcome == "cracked_billet":
		var cb_box := _UI.panel(col, Illustrated.recess(WARN_BANNER_BG, _bad_ink(), 2, 7.0, 3), "CrackedBilletBanner")
		var cb_row := _UI.hbox(cb_box, 6)
		_add_sym_icon(cb_row, "status_warn", 16, colourblind)
		_UI.wlbl(cb_row, _t("ui.refining.r6.banner_cracked"), 14, Illustrated.INK, &"", "", true)

	# Khí Đạo Level Up banner (Tabs 1–3 when leveled_up == true)
	if leveled_up and not is_natal_res:
		var lv_box := _UI.panel(col, Illustrated.recess(_good_bg(), _good_ink(), 2, 6.0, 3), "R6LevelUpBanner")
		_UI.lbl(
			lv_box,
			_t("ui.refining.r6.level_up", {"old": int(res.get("old_level", 0)), "new": int(res.get("new_level", 0))}),
			0,
			_good_ink(),
			false,
			&"HeadingLabel"
		)
	_play_r6_enter(dim, card)
	if is_crit:
		_play_crit_highlight(card, seal_ref)

	# Body (scrollable if long)
	var body_col := _UI.vbox(col, 5, "R6Body")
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
		_UI.lbl(
			body_col,
			_t("ui.refining.r6.odds", {"pct": "%.1f" % chance_pct}),
			14,
			Illustrated.INK,
			false,
			&"",
			"R6RollSummary"
		)
		var item_card: Variant = res.get("item_card", null)
		if item_card is Dictionary and not (item_card as Dictionary).is_empty():
			body_col.add_child(
				ItemCardView.build_header(item_card as Dictionary, card_w - 32.0, true, null, null, true)
			)
		elif str(res.get("item_id", "")) != "":
			var art_r: Dictionary = _find_artifact(str(res.get("item_id", "")))
			var nm_r: String = str(art_r.get("name", str(res.get("item_id", ""))))
			_add_ink_line(body_col, _t("ui.refining.r6.treasure_name", {"name": nm_r}), 16)
		var fuel_b: int = int(res.get("fuel_burned", res.get("fuel", 0)))
		var comm_f: int = int(res.get("commission_fee", 0))
		var fuel_l := _UI.lbl(body_col, "", 0, null, false, &"", "R6FuelSummary")
		fuel_l.text = (
			_t("ui.refining.r6.burned_with_fee", {"fuel": _fmt_int(fuel_b), "fee": _fmt_int(comm_f)})
			if comm_f > 0
			else _t("ui.refining.r6.burned_fuel", {"fuel": _fmt_int(fuel_b)})
		)
		_UI.ctl(fuel_l, {"fc": Illustrated.INK, "fs": 14})
		var xp_g: float = float(res.get("xp_gained", 0.0))
		_UI.lbl(
			body_col, _t("ui.refining.r6.xp_gained", {"xp": int(xp_g)}), 14, Illustrated.INK, false, &"", "R6XpSummary"
		)
		var lines: Array = Array(res.get("lines", []))
		if not lines.is_empty():
			_add_ink_line(body_col, str(lines[0]), 14)

	# Action buttons pinned at bottom of R6
	var btn_row := _UI.hflow(col, 8, 6, "R6Buttons")

	# Always-enabled [Back to Workbench] across ALL 4 tabs
	var back_wb := _UI.btn(
		btn_row, _t("ui.refining.r6.back_workbench"), dismiss_result_card, "R6BackBtn", &"", Vector2(150, 38)
	)
	var focus_ring: Array = [hlbl, back_wb]

	# [Forge Again] strictly on Tabs 1–3 only (omitted on Tab 4 Natal Bond Attuned)
	if not is_natal_res:
		var again_blocker: String = resolve_commit_blocker()
		var again_btn := _UI.btn(null, "", Callable(), "R6ForgeAgainBtn", &"", Vector2(140, 38))
		if again_blocker == "":
			again_btn.text = _t("ui.refining.r6.forge_again")
			again_btn.theme_type_variation = &"CommitButton"
			again_btn.disabled = false
			again_btn.pressed.connect(dismiss_result_card)
		else:
			again_btn.text = "%s — %s" % [_t("ui.refining.r6.forge_again"), again_blocker]
			again_btn.disabled = true
			_style_disabled_button(again_btn)
			TooltipLayer.set_tip(
				again_btn, {"title": _t("ui.refining.r6.cannot_forge_again"), "summary": again_blocker}
			)
		btn_row.add_child(again_btn)
		focus_ring.append(again_btn)
	var ret_btn := _UI.btn(
		btn_row,
		_t("ui.refining.r6.return_abode") if return_to == "abode" else _t("ui.refining.r6.return_map"),
		Callable(),
		"R6ReturnBtn",
		&"",
		Vector2(140, 38)
	)
	ret_btn.pressed.connect(
		func():
			dismiss_result_card()
			back_requested.emit(return_to)
	)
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
	_confirm_tween.tween_property(cbox, "modulate:a", 1.0, dur).set_custom_interpolator(UiMotion.ease_out)
	(
		_confirm_tween
		. tween_property(cbox, "offset_transform_position", Vector2.ZERO, dur)
		. set_custom_interpolator(UiMotion.ease_out)
	)
	_confirm_tween.chain().tween_callback(
		func():
			if is_instance_valid(cbox):
				cbox.offset_transform_enabled = false
	)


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
	_r6_enter_tween.tween_property(dim, "color:a", 0.35, dur).set_custom_interpolator(UiMotion.ease_out)
	_r6_enter_tween.tween_property(card, "modulate:a", 1.0, dur).set_custom_interpolator(UiMotion.ease_out)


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
			_crit_pulse_tween.tween_callback(
				func():
					if is_instance_valid(card):
						card.add_theme_stylebox_override(
							&"panel", Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 12.0, 4)
						)
			)
	else:
		# Normal Motion (Art Bible §7.7): single non-looping 120 ms white-core brighten + 180 ms ease-out pulse (<= 1 flash, <= 3/s)
		card.set_meta(&"crit_mode", "normal_pulse")
		var total_s: float = MOTION_CRIT_BRIGHTEN_SEC + MOTION_CRIT_PULSE_SEC
		_record_motion("khi_van_crit_pulse", total_s, total_s, 1.0)
		if is_inside_tree():
			_crit_pulse_tween = create_tween()
			(
				_crit_pulse_tween
				. tween_property(card, "modulate", Color(1.14, 1.11, 1.04, 1.0), MOTION_CRIT_BRIGHTEN_SEC)
				. set_trans(Tween.TRANS_SINE)
				. set_ease(Tween.EASE_OUT)
			)
			(
				_crit_pulse_tween
				. tween_property(card, "modulate", Color(1.0, 1.0, 1.0, 1.0), MOTION_CRIT_PULSE_SEC)
				. set_trans(Tween.TRANS_SINE)
				. set_ease(Tween.EASE_OUT)
			)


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
				var bk: Control = (
					_r6_overlay.find_child("R6BackBtn", true, false) as Control if _r6_overlay != null else null
				)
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
	_pending_polite_text = _t(
		"ui.refining.announce.stepper",
		{"pct": "%.1f" % p_pct, "fuel": _fmt_int(ft), "v_struct": vs, "v_req": vr, "rho": "%.2f" % rho}
	)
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
		var lv_s: String = (
			_t("ui.refining.announce.level_up", {"lv": int(res.get("new_level", 0))})
			if bool(res.get("leveled_up", false))
			else ""
		)
		_announce_assertive(
			_t(
				"ui.refining.announce.r6_outcome",
				{"outcome": _t_dyn(outcome), "fuel": _fmt_int(int(res.get("fuel_burned", 0))), "lv": lv_s}
			)
		)


func _show_refusal(msg: String) -> void:
	_announce_assertive(_t("ui.refining.announce.refusal", {"msg": msg}))
	if _refusal_strip != null and is_instance_valid(_refusal_strip) and _refusal_label != null:
		_kill_tween(_refusal_tween)
		_refusal_tween = null
		# A refusal while one is showing (or fading out) continues from its alpha: no blink (motion review F4).
		var from_a: float = _refusal_strip.modulate.a if _refusal_strip.visible else 0.0
		_refusal_label.text = msg
		_refusal_strip.visible = true
		var dur: float = motion_duration(MOTION_BANNER_IN_SEC)
		_record_motion("refusal_in", MOTION_BANNER_IN_SEC, dur, 0.0)
		if dur > 0.0 and is_inside_tree() and from_a < 0.999:
			_refusal_strip.modulate.a = from_a
			_refusal_tween = create_tween()
			_refusal_tween.tween_property(_refusal_strip, "modulate:a", 1.0, dur).set_custom_interpolator(UiMotion.ease_out)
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
		_refusal_tween.tween_property(_refusal_strip, "modulate:a", 0.0, dur).set_custom_interpolator(UiMotion.ease_out)
		_refusal_tween.tween_callback(
			func():
				if is_instance_valid(_refusal_strip):
					_refusal_strip.visible = false
					_refusal_strip.modulate.a = 1.0
		)
	else:
		_refusal_strip.visible = false
		_refusal_strip.modulate.a = 1.0


func _show_toast(msg: String) -> void:
	_announce_polite(msg)
	if _toast_strip != null and is_instance_valid(_toast_strip) and _toast_label != null:
		_kill_tween(_toast_tween)
		_toast_tween = null
		# A toast while one is showing (or fading out) continues from its alpha: no blink (motion review F4).
		var from_a: float = _toast_strip.modulate.a if _toast_strip.visible else 0.0
		_toast_label.text = msg
		_toast_strip.visible = true
		var dur: float = motion_duration(MOTION_BANNER_IN_SEC)
		_record_motion("toast_in", MOTION_BANNER_IN_SEC, dur, 0.0)
		if dur > 0.0 and is_inside_tree() and from_a < 0.999:
			_toast_strip.modulate.a = from_a
			_toast_tween = create_tween()
			_toast_tween.tween_property(_toast_strip, "modulate:a", 1.0, dur).set_custom_interpolator(UiMotion.ease_out)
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
		_toast_tween.tween_property(_toast_strip, "modulate:a", 0.0, dur).set_custom_interpolator(UiMotion.ease_out)
		_toast_tween.tween_callback(
			func():
				if is_instance_valid(_toast_strip):
					_toast_strip.visible = false
					_toast_strip.modulate.a = 1.0
		)
	else:
		_toast_strip.visible = false
		_toast_strip.modulate.a = 1.0


# --- Shared UI Helpers & Styling ------------------------------------------------------------------------------


static func _painted_icon_tex(icon_id: String, cb: bool = false) -> Texture2D:
	if icon_id == "":
		return null
	if icon_id.begins_with("res://"):
		return Illustrated.tex(icon_id)
	var t: Texture2D = UiSymbols.tex(icon_id, cb)
	if t != null:
		return t
	if UiSymbols.has_ornament(icon_id):
		return UiSymbols.ornament_texture(icon_id)
	return null


static func _set_btn_icon(b: Button, sym_id: String, px: int = 16, cb: bool = false, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = _painted_icon_tex(sym_id, cb)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _add_sym_icon(
	parent: Control, sym_id: String, px: int = 16, cb: bool = false, node_name: String = ""
) -> TextureRect:
	if sym_id == "":
		return null
	var t: Texture2D = _painted_icon_tex(sym_id, cb)
	if t == null:
		return null
	var tr: TextureRect = _UI.tex_rect(
		parent, t, Vector2(px, px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, node_name
	)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func _role_sym_id(bd: Dictionary) -> String:
	var r: String = str(bd.get("role", "")).to_lower()
	if ROLE_ICONS.has(r):
		return str(ROLE_ICONS[r])
	if bool(bd.get("is_zero_stat", false)):
		return "item:artifact_nhan"
	for raw_r in Array(bd.get("roles", [])):
		var rk: String = str(raw_r).to_lower()
		if ROLE_ICONS.has(rk):
			return str(ROLE_ICONS[rk])
	return "item:artifact_ho_lo"


static func _resolve_artifact_tex(
	d: Dictionary, fallback_id: String = "building:artifact_forge", cb: bool = false
) -> Texture2D:
	var ip: String = str(d.get("icon_path", ""))
	if ip != "":
		var t_ip: Texture2D = Illustrated.tex(ip)
		if t_ip != null:
			return t_ip
	var bid: String = str(d.get("base_id", d.get("id", ""))).strip_edges().to_lower()
	if bid != "":
		var t_b: Texture2D = UiSymbols.tex("item:artifact_" + bid, cb)
		if t_b != null:
			return t_b
	var role_id: String = _role_sym_id(d)
	var t_r: Texture2D = _painted_icon_tex(role_id, cb)
	if t_r != null:
		return t_r
	return _painted_icon_tex(fallback_id, cb)


static func _make_row_socket(
	parent: Control, tex: Texture2D, px: float = 24.0, active: bool = false, dimmed: bool = false
) -> PanelContainer:
	var sock := PanelContainer.new()
	sock.name = "RowIconSocket"
	var rim: Color = Illustrated.BRASS if active else Illustrated.BRASS_DIM
	sock.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#1B120C"), rim, 2 if active else 1, 2.0, 3))
	sock.custom_minimum_size = Vector2(px + 4.0, px + 4.0)
	sock.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		var tr: TextureRect = _UI.tex_rect(
			sock, tex, Vector2(px, px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "RowIcon"
		)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if dimmed:
			tr.modulate.a = 0.65
	if parent != null:
		parent.add_child(sock)
	return sock


func _commit_button_bbcode(label_txt: String) -> String:
	var parts: PackedStringArray = label_txt.split(" · ", false)
	var out: PackedStringArray = PackedStringArray()
	var lead_sym: String = "badge_star_dao" if tab_idx == TAB_NATAL else "building:artifact_forge"
	for i in parts.size():
		var seg: String = str(parts[i]).strip_edges()
		var low: String = seg.to_lower()
		var sym_id: String = ""
		var display_seg: String = seg
		if i == 0:
			sym_id = lead_sym
		elif (
			seg.contains("LT")
			or low.contains("linh thạch")
			or low.contains("spirit stone")
			or low.contains("stones")
			or (tab_idx != TAB_NATAL and i == parts.size() - 1)
		):
			sym_id = "lt"
		var esc: String = UiSymbols.escape_bbcode(display_seg)
		if sym_id != "":
			var ic: String = UiSymbols.bb(sym_id, 18 if i == 0 else 16, colourblind)
			out.append(("%s %s" % [ic, esc]) if ic != "" else esc)
		else:
			out.append(esc)
	return "  ·  ".join(out)


func _make_section(parent: Control, title: String, is_r3: bool, icon_id: String = "") -> VBoxContainer:
	var comp: bool = is_compact_layout()
	var col: VBoxContainer = Illustrated.inset(parent, "", true)
	if comp:
		col.add_theme_constant_override(&"separation", 3)
		var inset_panel: PanelContainer = col.get_parent() as PanelContainer
		if inset_panel != null:
			inset_panel.add_theme_stylebox_override(
				&"panel", _UI.sb(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 2, 8.0, 4.0)
			)
	var ic_tex: Texture2D = _painted_icon_tex(icon_id, colourblind) if icon_id != "" else null
	var hrow: HBoxContainer = Illustrated.brass_section_header(col, title, ic_tex)
	if comp:
		hrow.custom_minimum_size = Vector2(0.0, 22.0)
	var h: Label = hrow.find_child("HeaderTitle", false, false) as Label
	if h != null:
		_UI.apply_surface_ink(h, &"paper", true)
		_UI.ctl(h, {"fm": Control.FOCUS_ALL, "a11y": title, "mf": Control.MOUSE_FILTER_STOP})
		if is_r3:
			_r3_headings.append(h)
		else:
			_r4_headings.append(h)
	return col


func _search_bases_placeholder(comp: bool) -> String:
	if comp:
		var l: Loc = _loc()
		if l != null and l.has_key("ui.refining.search_placeholder_compact"):
			return l.t("ui.refining.search_placeholder_compact")
		if l != null and l.has_key("ui.talisman.search_placeholder"):
			return l.t("ui.talisman.search_placeholder")
		return "Search… (Ctrl+F)"
	return _t("ui.refining.search_bases")


func _no_combat_stats_label() -> String:
	var l: Loc = _loc()
	if l != null and l.has_key("ui.refining.no_combat_stats"):
		return l.t("ui.refining.no_combat_stats")
	return "No combat stats"


func _add_search_box(parent: Control, placeholder: String, expand_h: bool = true) -> void:
	var comp: bool = is_compact_layout()
	var le := LineEdit.new()
	le.name = "SearchInput"
	le.placeholder_text = placeholder
	le.text = search_text
	le.clear_button_enabled = true
	_UI.ctl(
		le,
		{
			"min": Vector2(200 if (comp and not expand_h) else 160, 28 if comp else 32),
			"sfh": Control.SIZE_EXPAND_FILL if expand_h else Control.SIZE_SHRINK_BEGIN,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"a11y": placeholder
		}
	)
	le.text_changed.connect(
		func(t: String):
			search_text = t
			_rebuild_workbench()
			if _search_edit != null and is_instance_valid(_search_edit):
				_search_edit.grab_focus()
				_search_edit.caret_column = t.length()
	)
	parent.add_child(le)
	_search_edit = le


func _add_tier_selector(parent: Control, min_tier: int, realm_index: int) -> void:
	var trow := _UI.hflow(parent, 6, 4, "TierSelector")
	var lbl := _UI.lbl(trow, _t("ui.refining.tier_label"), 14, Illustrated.GILT, false, &"RowLabel")
	_UI.apply_surface_ink(lbl, &"paper", true)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for t in _max_tier() + 1:
		var b := _UI.btn(null, "T%d" % t, Callable(), "Tier_%d" % t, &"", Vector2(54, 30))
		var locked_low: bool = t < min_tier
		var locked_high: bool = t > realm_index
		var is_sel: bool = tier == t
		_UI.ctl(b, {"toggle": true, "pressed": is_sel})
		if locked_low or locked_high:
			b.disabled = true
			_style_disabled_button(b)
			_set_btn_icon(b, "badge_lock_brass", 14, colourblind, 4)
			var why: String = (
				_t("ui.refining.blocker.blueprint_min_tier", {"tier": min_tier})
				if locked_low
				else _t("ui.refining.tier_locked_realm", {"tier": t})
			)
			TooltipLayer.set_tip(b, {"title": _t("ui.refining.tier_tip_title", {"tier": t}), "summary": why})
		else:
			_UI.style_active_tab(b, is_sel, true)
			b.pressed.connect(
				func():
					tier = t
					_armed_confirm = {}
					_rebuild_workbench()
			)
		trow.add_child(b)


static func _add_ink_line(parent: Control, text: String, fs: int = 14) -> Label:
	var l := _UI.wlbl(parent, text, fs, Illustrated.INK)
	_UI.apply_surface_ink(l, &"paper", false)
	return l


static func _make_dark_badge(
	text: String, border_col: Color, icon_id: String = "", cb: bool = false
) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _UI.sb(Color(0.043, 0.051, 0.063, 0.90), border_col, 1, 3, 6.0, 2.0)
	p.add_theme_stylebox_override(&"panel", sb)
	if icon_id != "":
		var h := _UI.hbox(p, 4)
		_add_sym_icon(h, icon_id, 13, cb)
		_UI.lbl(h, text, 12, ELEMENT_CORE_WHITE)
	else:
		_UI.lbl(p, text, 12, ELEMENT_CORE_WHITE)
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


static func _style_radio_button(b: Button, active: bool) -> void:
	var sb := _UI.sb(
		Color("#EFE2BE") if active else Illustrated.PAPER_TILE,
		Illustrated.GILT if active else Illustrated.BRASS_DIM,
		2 if active else 1,
		3,
		8.0,
		5.0
	)
	var sb_hover := _UI.sb_dup(sb, Color("#F3E7C8") if active else Color("#E5D5AE"), Illustrated.GILT)
	_UI.apply_btn_styles(b, sb, sb_hover, sb, null, true, {"all": Illustrated.INK}, 14, sb_hover)


static func _style_list_row_button(b: Button, selected: bool) -> void:
	_style_radio_button(b, selected)


static func _style_disabled_button(b: Button) -> void:
	var sb := _UI.sb(DISABLED_BG, DISABLED_BORDER, 1, 3, 8.0, 5.0)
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
		return (
			roles.has("ring")
			or roles.has("necklace")
			or primary in ["ring", "necklace"]
			or bool(bd.get("is_zero_stat", false))
		)
	if rk == "utility":
		return (
			roles.has("utility")
			or primary == "utility"
			or (
				not roles.has("weapon")
				and not roles.has("body_gear")
				and not roles.has("ward_gear")
				and not roles.has("ring")
				and not roles.has("necklace")
			)
		)
	return roles.has(rk) or primary == rk


static func _pretty_role(bd: Dictionary, loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var r: String = str(bd.get("role", ""))
	if loc == null:
		return r if r != "" else "utility"
	match r:
		"weapon":
			return loc.t("ui.refining.role.weapon")
		"body_gear":
			return loc.t("ui.refining.role.armour")
		"ward_gear":
			return loc.t("ui.refining.role.ward_gear")
		"ring", "necklace":
			return loc.t("ui.refining.role.jewellery")
		"utility":
			return loc.t("ui.refining.role.utility")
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
			"summary": loc.t("ui.refining.seat.tip_none_summary") if loc != null else ""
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
		return loc.t(
			"ui.refining.commission.refuse_other",
			{
				"reason":
				HudReadouts.t_dyn(reason, loc) if reason != "" else loc.t("ui.refining.commission.unavailable_reason")
			}
		)
	if not art.is_empty():
		var next_t: int = int(art.get("tier", 0)) + 1
		var max_t: int = int(seat.get("seat_max_tier", 0))
		if next_t > max_t:
			return (
				loc.t("ui.refining.commission.exceeds_cap", {"tier": max_t})
				if loc != null
				else ("Exceeds cap %d" % max_t)
			)
	return ""


func _preview_target_title() -> String:
	match tab_idx:
		TAB_FORGE:
			var b: Dictionary = _find_base(selected_base_id)
			return _t(
				"ui.refining.preview.target_forge",
				{
					"name": str(b.get("name", selected_base_id)),
					"tier": tier,
					"mode":
					(
						_t("ui.refining.forge_mode.personal_short")
						if forge_bound_mode
						else _t("ui.refining.forge_mode.unbound_short")
					)
				}
			)
		TAB_BLUEPRINTS:
			var bp: Dictionary = _find_blueprint(selected_blueprint_id)
			return _t(
				"ui.refining.preview.target_blueprint",
				{"name": str(bp.get("name", selected_blueprint_id)), "tier": tier}
			)
		TAB_UPGRADE:
			var a: Dictionary = _find_artifact(selected_artifact_id)
			var mode_s: String = (
				_t("ui.refining.sub.master_commission")
				if (sub_mode == SUB_TIER_RAISE and use_commission)
				else _sub_mode_title()
			)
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
				var key: String = (
					"ui.refining.commit.btn_commission" if use_commission else "ui.refining.commit.btn_raise_tier"
				)
				return _t(key, {"fuel": _fmt_int(ft)})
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
		return (
			"▼ −%s"
			% str(fmt.format_breakdown_step({"op": "=", "value": absf(d), "after": absf(d)}).get("value_text", "0"))
		)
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
		"p_breakdown":
		{
			"label": "Success Chance",
			"total": 87.3,
			"steps":
			[
				{"label": "Base difficulty (T2)", "op": "=", "value": 75.0, "after": 75.0},
				{"label": "Khí Đạo Lv.6 & Kim 60", "op": "+", "value": 8.0, "after": 83.0},
				{"label": "Địa Hỏa Lò Lv.2", "op": "+", "value": 4.3, "after": 87.3}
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
		"diff":
		(
			{
				"before": {"tier": 1, "grade": 2, "attack": 64.0, "defense": 0.0, "value": 920},
				"after": {"tier": 2, "grade": 2, "attack": 118.0, "defense": 0.0, "value": 2480}
			}
			if tab_idx == TAB_UPGRADE
			else {}
		),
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
		"context":
		{
			"place_id": "pl_home",
			"place_name": "Thanh Vân Cốc",
			"at_home": true,
			"furnace_level_eff": 2,
			"furnace_state": "active",
			"bonuses": {"rs": 8.0, "heat": 0.16, "cut_raw": 0.06}
		},
		"seat":
		{
			"forge_level": 2,
			"seat_max_tier": 3,
			"commission_allowed": true,
			"commission_refusal_reason": "",
			"embargo_state": "open",
			"is_member": true,
			"standing": 25.0
		},
		"crafter":
		{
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
			"has_forge_scarred": true
		},
		"locks":
		{
			"event_waiting": false,
			"focus_yield_share": 1.0,
			"season_time_used": 0.0,
			"can_timed_action": true,
			"can_free_action": true,
			"top_blocker_key": ""
		},
		"bases":
		[
			{
				"id": "phi_kiem",
				"name": "Phi Kiếm",
				"role": "weapon",
				"roles": ["weapon"],
				"icon_path": "res://assets/icons/items/artifact_phi_kiem.png",
				"base_value": 20,
				"attack": 22.0,
				"defense": 0.0,
				"is_zero_stat": false
			},
			{
				"id": "giap",
				"name": "Huyền Giáp",
				"role": "body_gear",
				"roles": ["body_gear"],
				"icon_path": "res://assets/icons/items/artifact_giap.png",
				"base_value": 22,
				"attack": 0.0,
				"defense": 24.0,
				"is_zero_stat": false
			},
			{
				"id": "chuong",
				"name": "Hộ Thân Chung",
				"role": "ward_gear",
				"roles": ["ward_gear"],
				"icon_path": "res://assets/icons/items/artifact_chuong.png",
				"base_value": 20,
				"attack": 0.0,
				"defense": 20.0,
				"is_zero_stat": false
			},
			{
				"id": "nhan",
				"name": "Linh Giới",
				"role": "ring",
				"roles": ["ring"],
				"icon_path": "res://assets/icons/items/artifact_nhan.png",
				"base_value": 15,
				"attack": 0.0,
				"defense": 0.0,
				"is_zero_stat": true
			},
			{
				"id": "ho_lo",
				"name": "Tử Kim Hồ Lô",
				"role": "utility",
				"roles": ["utility"],
				"icon_path": "res://assets/icons/items/artifact_ho_lo.png",
				"base_value": 18,
				"attack": 0.0,
				"defense": 12.0,
				"is_zero_stat": false
			},
		],
		"blueprints":
		[
			{
				"id": "bt-fisher-sword",
				"name": "Hàn Giang Ngư Kiếm",
				"base_id": "phi_kiem",
				"role": "weapon",
				"icon_path": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
				"base_value": 20,
				"attack": 30.0,
				"defense": 0.0,
				"grade": 2,
				"element": "thuy",
				"min_tier": 1,
				"min_level": 3,
				"known": true,
				"is_zero_stat": false,
				"source_hint_key": "sect.bang_tam"
			},
			{
				"id": "bt-crimson-bell",
				"name": "Xích Viêm Trấn Hồn Chung",
				"base_id": "chuong",
				"role": "ward_gear",
				"icon_path": "res://assets/icons/items/artifact_chuong.png",
				"base_value": 22,
				"attack": 0.0,
				"defense": 28.0,
				"grade": 3,
				"element": "hoa",
				"min_tier": 2,
				"min_level": 5,
				"known": false,
				"is_zero_stat": false,
				"source_hint_key": "sect.liet_hoa"
			},
		],
		"materials":
		[
			{
				"item_id": "m_han_thiet",
				"template_id": "han_thiet",
				"name": "Hàn Thiết",
				"kind": "material",
				"rarity": 3,
				"element": "kim",
				"resource_kind": "ore",
				"base_value": 65,
				"qty": 18,
				"origin_market": "Bắc Thành",
				"icon_path": "res://assets/icons/trade_goods/han_thiet.png",
				"eligible": true
			},
			{
				"item_id": "m_yeu_cot",
				"template_id": "yeu_vuong_cot",
				"name": "Yêu Vương Cốt",
				"kind": "material",
				"rarity": 3,
				"element": "hoa",
				"resource_kind": "beast_part",
				"base_value": 70,
				"qty": 6,
				"origin_market": "Nam Lĩnh",
				# Empty icon_path preserves PlaceholderArt fallback coverage in ui_refining_window_test.gd without a broken res:// path.
				"icon_path": "",
				"eligible": true
			},
			{
				"item_id": "m_thuy_ngoc",
				"template_id": "thuy_linh_ngoc",
				"name": "Thủy Linh Ngọc",
				"kind": "material",
				"rarity": 1,
				"element": "thuy",
				"resource_kind": "crystal",
				"base_value": 18,
				"qty": 12,
				"origin_market": "Đông Hải",
				"icon_path": "res://assets/icons/trade_goods/thien_thuy_ngoc.png",
				"eligible": true
			},
		],
		"artifacts":
		[
			{
				"item_id": "a_natal_sword",
				"template_id": "bt-fisher-sword",
				"base_id": "phi_kiem",
				"name": "Thanh Phong Phi Kiếm",
				"kind": "artifact",
				"rarity": 4,
				"element": "kim",
				"tier": 1,
				"grade": 2,
				"attack": 64.0,
				"defense": 0.0,
				"bound": true,
				"unique": false,
				"named": "",
				"affixes":
				[{"id": "liet", "name": "Liệt (+18% ATK)"}, {"id": "nguyen_to", "name": "Kim Affinity (+12%)"}],
				"equipped": true,
				"active_slot": "weapon",
				"is_natal": true,
				"icon_path": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
				"is_zero_stat": false,
				"can_tier_raise": true,
				"can_temper_a": true,
				"can_temper_b": true,
				"can_attune_natal": false,
				"can_discard": true
			},
			{
				"item_id": "a_ward_bell",
				"template_id": "chuong",
				"base_id": "chuong",
				"name": "Huyền Thiết Hộ Chung",
				"kind": "artifact",
				"rarity": 3,
				"element": "tho",
				"tier": 1,
				"grade": 1,
				"attack": 0.0,
				"defense": 52.0,
				"bound": false,
				"unique": false,
				"named": "",
				"affixes": [{"id": "thiet_bich", "name": "Thiết Bích (+16% DEF)"}],
				"equipped": true,
				"active_slot": "extra",
				"is_natal": false,
				"icon_path": "res://assets/icons/items/artifact_chuong.png",
				"is_zero_stat": false,
				"can_tier_raise": true,
				"can_temper_a": true,
				"can_temper_b": true,
				"can_attune_natal": true,
				"can_discard": false
			},
			{
				"item_id": "a_zero_ring",
				"template_id": "nhan",
				"base_id": "nhan",
				"name": "Ngọc Linh Giới",
				"kind": "artifact",
				"rarity": 3,
				"element": "thuy",
				"tier": 1,
				"grade": 2,
				"attack": 0.0,
				"defense": 0.0,
				"bound": false,
				"unique": false,
				"named": "",
				"affixes": [{"id": "tu_linh", "name": "Tụ Linh (+8% Regen)"}],
				"equipped": true,
				"active_slot": "ring",
				"is_natal": false,
				"icon_path": "res://assets/icons/items/named_blade-unbroken-edge-ring.png",
				"is_zero_stat": true,
				"can_tier_raise": false,
				"can_temper_a": true,
				"can_temper_b": true,
				"can_attune_natal": false,
				"can_discard": false
			},
		],
		"natal":
		{
			"natal_item_id": "a_natal_sword",
			"natal_item_card":
			{
				"header":
				{
					"name": "Thanh Phong Phi Kiếm",
					"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
					"rarity": 4
				}
			},
			"natal_seasons": 14,
			"natal_paused": false,
			"natal_bonus_pct": 14.5,
			"natal_mult": 1.145,
			"has_single_artifact": true,
			"has_cap_3": true,
			"cap_3_slot_active": true
		},
	}
