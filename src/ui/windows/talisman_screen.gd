class_name TalismanScreen
extends GameWindow
## Talisman Workshop Screen (design/ux/talisman-screen.md, GDD #18, Story m1-tl-007).
##
## Stateless 3-tab presentation view hosted inside [FullScreenHost] (column_width = 1440 layout px,
## stacking cleanly to a single vertical column below 1500 layout px with zero horizontal scroll).
## Reads strictly from pure-peek [method GameQuery.talismans], [method GameQuery.talisman_preview],
## and [method GameQuery.phu_bao_seal_preview] deep copies (ADR-0006); never mutates WorldDB or
## GameSession directly. Zero Godot built-in tooltip APIs (ADR-0005); all tooltips route through
## [TooltipLayer.set_tip]. AccessKit live announcements use Godot 4.7.1
## [enum AccessibilityServer.AccessibilityLiveMode] (ADR-0010).

## Requested return navigation ("map" | "abode" | "inventory").
signal back_requested(return_to: String)
## Selected season focus for Map Z5 without mutating GameSession ("draw_talisman", params).
signal focus_selected(focus_kind: String, params: Dictionary)
## Requested wiki navigation from a locked tooltip.
signal wiki_requested(term_key: String)

## Tab indices matching design/ux/talisman-screen.md.
const TAB_DRAW := 0
const TAB_PATTERNS := 1
const TAB_SEAL := 2

## Tab 1 category filter chip IDs.
const CATEGORY_CHIPS := ["all", "slotted_combat", "fight_prep", "world_utility"]

## Tab 2 pattern status filter chip IDs.
const PATTERN_CHIPS := ["all", "known", "in_bag", "codex_only"]

## Art Bible WCAG contrast tokens (design/ux/talisman-screen.md §12).
const INK_PAPER := Color("#2B2118")
const INK_PAPER_MUTED := Color("#4A3A2B")
const BONE_WOOD := Color("#E8D9B5")
const AMBER_PAPER := Color("#6E4600")
const AMBER_WOOD := Color("#E0A040")
const WARN_BG_PAPER := Color("#E8D2AA")
const WARN_BORDER_PAPER := Color("#8B5A1E")
const TILE_GROUND := Color("#1B120C")
const CARD_BG := Color("#DFCFA8")
const CARD_BORDER := Color("#7A5C38")
const CARD_SELECTED_BG := Color("#EAE0C2")
const CARD_SELECTED_BORDER := Color("#5E4316")
const MODAL_BACKDROP := Color(0.06, 0.04, 0.03, 0.74)

## Motion timings (seconds; collapsed to 0.0 under Reduced Motion).
const MOTION_ENTER_SEC := 0.12
const MOTION_EXIT_SEC := 0.08
const MOTION_MODAL_SEC := 0.10
const MOTION_DRAWER_SEC := 0.08
const MOTION_REFUSAL_SEC := 0.10

## Pure-peek preview callback: func(req: Dictionary) -> Dictionary (wired to GameQuery.talisman_preview).
var preview_reader: Callable = Callable()
## Pure-peek Phù Bảo sealing preview callback: func(req: Dictionary) -> Dictionary (wired to GameQuery.phu_bao_seal_preview).
var seal_preview_reader: Callable = Callable()
## Optional layout width override (<= 0 reads viewport width); used by tests and layout checks.
var layout_w: float = 0.0
## Reduced motion flag (also checks DisplayServer.accessibility_should_reduce_animation() == 1).
var reduced_motion: bool = false
## Red-green colourblind swap flag.
var colourblind: bool = false
## Optional injectable OS reduced-motion probe returning tri-state int (-1, 0, 1).
var os_reduce_animation_probe: Callable = Callable()
## Rolling motion telemetry log for automated verification.
var last_motion_log: Array = []

# Ephemeral UI-only state (zero gameplay state mutated here; ADR-0006).
var tab_idx: int = TAB_DRAW
var category_filter: String = "all"
var pattern_filter: String = "all"
var search_text: String = ""
var selected_template_id: String = ""
var selected_tier: int = 0
var selected_pattern_id: String = ""
var selected_seal_tier: int = 2
var selected_art_id: String = ""
var manual_picker_open: bool = false
var manual_materials: Dictionary = {}   # item_id -> qty: int
var manual_catalyst_id: String = ""
var sourcing_hints_open: bool = false
var excluded_arts_open: bool = false
var confirm_seal_open: bool = false
var cancel_sealing_armed: bool = false
var return_to: String = "map"
var inspect_mode: bool = false

var _preview: Dictionary = {}
var _seal_preview: Dictionary = {}
var _busy_job: bool = false
var _footer_reply_text: String = ""
var _refusal_text: String = ""
var _toast_text: String = ""
var _last_open_ms: float = 0.0
var _last_preview_ms: float = 0.0

# Persistent shell nodes.
var _workbench_root: Control = null
var _t1_header: PanelContainer = null
var _t2_strip: VBoxContainer = null
var _t3_col: VBoxContainer = null
var _t4_col: VBoxContainer = null
var _t5_footer: PanelContainer = null
var _modal_overlay: Control = null
var _search_edit: LineEdit = null
var _refusal_strip: PanelContainer = null
var _refusal_label: Label = null
var _toast_strip: PanelContainer = null
var _toast_label: Label = null
var _live_polite := Label.new()
var _live_assertive := Label.new()
var _refusal_timer: Timer = null
var _toast_timer: Timer = null
var _zone_stops: Array = []
var _active_tweens: Array = []


func _init() -> void:
	super._init()
	body_area().visible = false
	if body_area().get_parent() != null:
		body_area().get_parent().visible = false
	bar.visible = false
	for ch in get_children():
		if ch is HSeparator:
			(ch as Control).visible = false

	_workbench_root = Control.new()
	_workbench_root.name = "TalismanWorkbenchRoot"
	_workbench_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workbench_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_workbench_root)

	_live_polite.name = "AccessKitPolite"
	_live_polite.accessibility_live = AccessibilityServer.LIVE_POLITE
	_live_polite.custom_minimum_size = Vector2.ZERO
	_live_polite.size = Vector2.ZERO
	_live_polite.modulate.a = 0.0
	_live_polite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_workbench_root.add_child(_live_polite)

	_live_assertive.name = "AccessKitAssertive"
	_live_assertive.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_live_assertive.custom_minimum_size = Vector2.ZERO
	_live_assertive.size = Vector2.ZERO
	_live_assertive.modulate.a = 0.0
	_live_assertive.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_workbench_root.add_child(_live_assertive)

	_refusal_timer = Timer.new()
	_refusal_timer.one_shot = true
	_refusal_timer.wait_time = 2.0
	_refusal_timer.timeout.connect(_clear_refusal)
	add_child(_refusal_timer)

	_toast_timer = Timer.new()
	_toast_timer.one_shot = true
	_toast_timer.wait_time = 3.0
	_toast_timer.timeout.connect(_clear_toast)
	add_child(_toast_timer)


func _ready() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	_kill_tweens()


## Clears cross-session talisman workbench widgets, timers, tweens, modal overlay, and selection state on Load / New Game.
func reset_session() -> void:
	if _refusal_timer != null and is_instance_valid(_refusal_timer):
		_refusal_timer.stop()
	if _toast_timer != null and is_instance_valid(_toast_timer):
		_toast_timer.stop()
	_kill_tweens()
	if _modal_overlay != null and is_instance_valid(_modal_overlay):
		if _modal_overlay.get_parent() != null:
			_modal_overlay.get_parent().remove_child(_modal_overlay)
		_modal_overlay.queue_free()
	_modal_overlay = null
	if _workbench_root != null and is_instance_valid(_workbench_root):
		for ch in _workbench_root.get_children():
			if ch != _live_polite and ch != _live_assertive:
				_workbench_root.remove_child(ch)
				ch.queue_free()
		_workbench_root.modulate = Color.WHITE
	if is_instance_valid(_live_polite):
		_live_polite.text = ""
	if is_instance_valid(_live_assertive):
		_live_assertive.text = ""
	_t1_header = null
	_t2_strip = null
	_t3_col = null
	_t4_col = null
	_t5_footer = null
	_search_edit = null
	_refusal_strip = null
	_refusal_label = null
	_toast_strip = null
	_toast_label = null
	_zone_stops.clear()
	tab_idx = TAB_DRAW
	category_filter = "all"
	pattern_filter = "all"
	search_text = ""
	selected_template_id = ""
	selected_tier = 0
	selected_pattern_id = ""
	selected_seal_tier = 2
	selected_art_id = ""
	manual_picker_open = false
	manual_materials.clear()
	manual_catalyst_id = ""
	sourcing_hints_open = false
	excluded_arts_open = false
	confirm_seal_open = false
	cancel_sealing_armed = false
	return_to = "map"
	inspect_mode = false
	_preview.clear()
	_seal_preview.clear()
	_busy_job = false
	_footer_reply_text = ""
	_refusal_text = ""
	_toast_text = ""
	last_motion_log.clear()
	super.reset_session()


## Window kind identifier for FullScreenHost routing (`"talismans"`).
func kind() -> String:
	return "talismans"


## Localized title for the Talismans crafting and Phù Bảo sealing screen.
func window_title(_v: Dictionary) -> String:
	return _t("ui.talisman.screen_title")


func _category_chip_label(cid: String) -> String:
	match cid:
		"all": return _t("ui.talisman.chip.all")
		"slotted_combat": return _t("ui.talisman.chip.slotted_combat")
		"fight_prep": return _t("ui.talisman.chip.fight_prep")
		"world_utility": return _t("ui.talisman.chip.world_utility")
	return cid


func _pattern_chip_label(pid: String) -> String:
	match pid:
		"all": return _t("ui.talisman.chip.all")
		"known": return _t("ui.talisman.chip.known")
		"in_bag": return _t("ui.talisman.chip.in_bag")
		"codex_only": return _t("ui.talisman.chip.codex_only")
	return pid


## Preferred full-screen parchment column width in layout pixels (`1440`).
func column_width() -> int:
	return 1440


## Destination ("map" | "abode" | "inventory") requested when this screen was opened.
func return_to_target() -> String:
	return return_to


## True when Layout Width < 1500 px (1280x720 @ 100% or 1920x1080 @ 150%).
func is_compact_layout() -> bool:
	if compact:
		return true
	var vw: float = layout_w
	if vw <= 0.0 and is_inside_tree():
		vw = get_viewport_rect().size.x
	return vw > 0.0 and vw < 1500.0


## True when Reduced Motion is active via settings OR Godot 4.7.1 OS tri-state query (strict == 1).
func is_reduced_motion() -> bool:
	if reduced_motion:
		return true
	var os_state: int = int(os_reduce_animation_probe.call()) if os_reduce_animation_probe.is_valid() else DisplayServer.accessibility_should_reduce_animation()
	return os_state == 1


## Central motion duration resolver (returns 0.0 under Reduced Motion).
func motion_duration(normal_sec: float) -> float:
	return 0.0 if is_reduced_motion() else maxf(0.0, normal_sec)


## Applies accessibility settings from [PlayerSettings].
func apply_player_settings(settings: PlayerSettings) -> void:
	if settings == null:
		return
	reduced_motion = bool(settings.value("reduced_motion"))
	var cb: bool = str(settings.value("colourblind")) == "red_green"
	var changed: bool = (cb != colourblind)
	colourblind = cb
	if changed and not view.is_empty():
		_build()


## Sets accessibility flags directly (used by tests).
func set_accessibility(rm: bool, cb: bool) -> void:
	reduced_motion = rm
	var changed: bool = (cb != colourblind)
	colourblind = cb
	if changed and not view.is_empty():
		_build()


## Marks a background action busy or idle.
func set_busy(on: bool) -> void:
	_busy_job = on
	if not view.is_empty():
		_build()


## Displays a reply message in the T5 footer strip (matches GameWindow.show_reply(Array) signature).
func show_reply(lines: Array) -> void:
	var joined: String = " ".join(PackedStringArray(lines)).strip_edges()
	_footer_reply_text = joined
	if joined != "":
		_announce_polite(joined)
	if not view.is_empty():
		_build()


## Displays a transient 2.0 s refusal note in the T5 footer strip and announces assertively.
func show_refusal(msg: String) -> void:
	_refusal_text = msg
	_announce_assertive(msg)
	if _refusal_timer != null and is_inside_tree():
		_refusal_timer.start(2.0)
	if _refusal_strip != null and is_instance_valid(_refusal_strip) and _refusal_label != null and is_instance_valid(_refusal_label):
		_refusal_label.text = ("[!] " + _refusal_text) if _refusal_text != "" else ""
		_refusal_strip.visible = _refusal_text != ""
	elif not view.is_empty():
		_build()


## Displays a transient toast notification (e.g., gamepad disconnect).
func show_toast(msg: String) -> void:
	_toast_text = msg
	_announce_polite(msg)
	if _toast_timer != null and is_inside_tree():
		_toast_timer.start(3.0)
	if _toast_strip != null and is_instance_valid(_toast_strip) and _toast_label != null and is_instance_valid(_toast_label):
		_toast_label.text = _toast_text
		_toast_strip.visible = _toast_text != ""
	elif not view.is_empty():
		_build()


## Last measured open/show latency in milliseconds (budget < 200 ms).
func last_open_latency_ms() -> float:
	return _last_open_ms


## Last measured pure-peek preview refresh latency in milliseconds (budget <= 50 ms).
func last_preview_latency_ms() -> float:
	return _last_preview_ms


## Latest pure-peek draw preview snapshot.
func current_preview() -> Dictionary:
	return _preview.duplicate(true)


## Latest pure-peek Phù Bảo sealing preview snapshot.
func current_seal_preview() -> Dictionary:
	return _seal_preview.duplicate(true)


## Parses deep-link tokens such as "tab:0|return:abode|tpl:hoa_cau|tier:1|modal:confirm_seal".
func apply_deeplink(spec: String) -> void:
	if spec == "":
		return
	for raw_part in spec.split("|", false):
		var part: String = raw_part.strip_edges()
		if part.begins_with("tab:"):
			var tv: String = part.substr(4).to_lower()
			if tv in ["0", "draw", "slips"]:
				tab_idx = TAB_DRAW
			elif tv in ["1", "patterns"]:
				tab_idx = TAB_PATTERNS
			elif tv in ["2", "seal", "phu_bao"]:
				tab_idx = TAB_SEAL
		elif part.begins_with("return:"):
			var rv: String = part.substr(7).to_lower()
			if rv in ["map", "abode", "inventory"]:
				return_to = rv
		elif part.begins_with("tpl:") or part.begins_with("template:"):
			var idx_colon: int = part.find(":")
			selected_template_id = part.substr(idx_colon + 1)
		elif part.begins_with("tier:"):
			var tnum: int = int(part.substr(5))
			var has_view_cap: bool = view.has("max_realm") or view.has("realm_count")
			selected_tier = clampi(tnum, 0, _max_tier()) if has_view_cap else maxi(0, tnum)
			if tnum >= 2:
				selected_seal_tier = clampi(tnum, 2, maxi(2, _max_tier())) if has_view_cap else maxi(2, tnum)
		elif part.begins_with("art:"):
			selected_art_id = part.substr(4)
		elif part == "modal:confirm_seal":
			tab_idx = TAB_SEAL
			confirm_seal_open = true
		elif part == "drawer:manual":
			manual_picker_open = true
		elif part == "drawer:hints":
			sourcing_hints_open = true


## Renders the Talismans screen from [param v], applying any deep-link category or item selection.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var t0: int = Time.get_ticks_usec()
	confirm_seal_open = false
	cancel_sealing_armed = false
	if v.has("_deeplink"):
		apply_deeplink(str(v.get("_deeplink", "")))
	if section != "":
		apply_deeplink(section)
	view = v
	locked = is_locked
	_ensure_defaults()
	_refresh_previews()
	super.show_view(v, "", is_locked)
	_play_enter_motion()
	_last_open_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	var tab_names := [_t("ui.talisman.tab_draw"), _t("ui.talisman.tab_patterns"), _t("ui.talisman.tab_seal")]
	_announce_polite(_t("ui.talisman.announce.opened", {
		"title": _t("ui.talisman.screen_title"),
		"tab": tab_names[clampi(tab_idx, 0, 2)],
		"focus": int(v.get("focus_yield_pct", 100)),
	}))


## Refreshes localized talisman workbench tabs, filters, and previews in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		_refresh_previews()
		super.show_view(view, "", locked)
	else:
		super.refresh_locale()


## Returns the initial focus control (sealing confirm cancel button, T3 column primary, or default).
func first_focus() -> Control:
	if confirm_seal_open and _modal_overlay != null:
		var cbtn: Control = _modal_overlay.find_child("ConfirmSealCancelBtn", true, false) as Control
		if cbtn != null:
			return cbtn
	if _t3_col != null:
		for ch in _t3_col.find_children("*", "Button", true, false):
			var b := ch as Button
			if b.visible and not b.disabled:
				return b
	var tab_btn: Control = _workbench_root.find_child("TabBtn%d" % tab_idx, true, false) as Control
	if tab_btn != null:
		return tab_btn
	return null


## Selects a tab (0=Draw, 1=Patterns, 2=Seal — always selectable even when locked below Core Formation).
func select_tab(idx: int) -> void:
	var clamped: int = clampi(idx, TAB_DRAW, TAB_SEAL)
	tab_idx = clamped
	confirm_seal_open = false
	cancel_sealing_armed = false
	_refresh_previews()
	_build()
	var names := [_t("ui.talisman.tab_draw"), _t("ui.talisman.tab_patterns"), _t("ui.talisman.tab_seal")]
	_announce_polite(_t("ui.talisman.announce.tab_selected", {"tab": names[clamped]}))


## Selects a talisman template on Tab 1 and refreshes preview.
func select_template(template_id: String) -> void:
	selected_template_id = template_id
	var tpl: Dictionary = _find_template(template_id)
	if not tpl.is_empty():
		if str(tpl.get("tier_mode", "scaled")) == "fixed":
			selected_tier = int(tpl.get("fixed_tier", 0))
		else:
			selected_tier = clampi(selected_tier, 0, mini(_max_tier(), int(view.get("realm_index", 0))))
	manual_materials.clear()
	manual_catalyst_id = ""
	_refresh_previews()
	_build()


## Selects a crafting tier (Tab 1: 0..max_tier, Tab 3: 2..max_tier) and refreshes preview.
func select_tier(t: int) -> void:
	var max_t: int = _max_tier()
	if tab_idx == TAB_SEAL:
		selected_seal_tier = clampi(t, 2, maxi(2, max_t))
	else:
		selected_tier = clampi(t, 0, max_t)
	manual_materials.clear()
	manual_catalyst_id = ""
	_refresh_previews()
	_build()


## Switches between Smart Default and click-to-assign manual picker.
func toggle_manual_picker(open_state: Variant = null) -> void:
	var next_open: bool = (not manual_picker_open) if open_state == null else bool(open_state)
	manual_picker_open = next_open
	if not manual_picker_open:
		manual_materials.clear()
		manual_catalyst_id = ""
	_record_motion("manual_drawer", MOTION_DRAWER_SEC, motion_duration(MOTION_DRAWER_SEC))
	_refresh_previews()
	_build()


## Click-to-assign stepper for manual structural material selection (zero drag-only).
func step_manual_material(item_id: String, delta: int) -> void:
	var m: Dictionary = _find_material(item_id)
	if m.is_empty() or bool(m.get("is_forbidden", false)):
		show_refusal(_t("ui.talisman.refusal.forbidden_material"))
		return
	var owned: int = maxi(0, int(m.get("qty", 0)))
	var cur: int = int(manual_materials.get(item_id, 0))
	var next_q: int = clampi(cur + delta, 0, owned)
	if next_q <= 0:
		manual_materials.erase(item_id)
	else:
		manual_materials[item_id] = next_q
	manual_picker_open = true
	_refresh_previews()
	_build()


## Assigns or clears the manual elemental catalyst slot.
func set_manual_catalyst(item_id: String) -> void:
	if item_id == manual_catalyst_id:
		manual_catalyst_id = ""
	else:
		var m: Dictionary = _find_material(item_id)
		if m.is_empty() or bool(m.get("is_forbidden", false)):
			show_refusal(_t("ui.talisman.refusal.forbidden_catalyst"))
			return
		manual_catalyst_id = item_id
	manual_picker_open = true
	_refresh_previews()
	_build()


## Resets manual picker selections back to deterministic Smart Default.
func reset_to_smart_default() -> void:
	manual_materials.clear()
	manual_catalyst_id = ""
	_refresh_previews()
	_build()
	_announce_polite(_t("ui.talisman.announce.reset_smart_default"))


## Toggles the collapsible R2–R4 material sourcing hints drawer.
func toggle_sourcing_hints(open_state: Variant = null) -> void:
	sourcing_hints_open = (not sourcing_hints_open) if open_state == null else bool(open_state)
	_record_motion("sourcing_hints_drawer", MOTION_DRAWER_SEC, motion_duration(MOTION_DRAWER_SEC))
	_build()


## Opens the Z7 Confirm Seal modal (Tab 3) after checking preview validity.
func open_confirm_seal_modal() -> bool:
	if bool(view.get("look_only", false)) or locked:
		show_refusal(_look_only_reason())
		return false
	if view.get("sealing_job", null) is Dictionary:
		show_refusal(_t("ui.talisman.refusal.sealing_active"))
		return false
	if not bool(_seal_preview.get("unlocked", false)):
		show_refusal(_t("ui.talisman.refusal.core_formation_required"))
		return false
	if not bool(_seal_preview.get("ok", false)):
		show_refusal(str(_seal_preview.get("reason", _t("ui.talisman.refusal.seal_reqs_not_met"))))
		return false
	confirm_seal_open = true
	_record_motion("confirm_seal_open", MOTION_MODAL_SEC, motion_duration(MOTION_MODAL_SEC))
	_build()
	_announce_assertive(_t("ui.talisman.announce.confirm_seal_opened"))
	return true


## Closes the Z7 Confirm Seal modal without mutating state.
func close_confirm_seal_modal() -> void:
	if not confirm_seal_open:
		return
	confirm_seal_open = false
	_record_motion("confirm_seal_close", MOTION_EXIT_SEC, motion_duration(MOTION_EXIT_SEC))
	_build()
	_announce_polite(_t("ui.talisman.announce.cancelled_seal_modal"))


## Returns the draw-focus parameters dictionary for TurnController.choose_draw_talisman().
func current_draw_params() -> Dictionary:
	var params: Dictionary = {
		"template_id": selected_template_id,
		"tier": selected_tier,
	}
	var tpl: Dictionary = _find_template(selected_template_id)
	if not tpl.is_empty():
		params["label"] = "%s (T%d)" % [str(tpl.get("name", selected_template_id)), selected_tier]
	if manual_picker_open and (not manual_materials.is_empty() or manual_catalyst_id != ""):
		var mat_list: Array = []
		for iid in manual_materials:
			var q: int = int(manual_materials[iid])
			if q > 0:
				mat_list.append({"id": str(iid), "qty": q})
		params["materials"] = mat_list
		if manual_catalyst_id != "":
			params["catalyst_id"] = manual_catalyst_id
	return params


## Returns the sealing parameters dictionary for GameSession.multi_begin("seal_phu_bao", params).
func current_seal_params() -> Dictionary:
	var params: Dictionary = {
		"tier": selected_seal_tier,
		"art_id": selected_art_id,
	}
	if manual_picker_open and (not manual_materials.is_empty() or manual_catalyst_id != ""):
		var mat_list: Array = []
		for iid in manual_materials:
			var q: int = int(manual_materials[iid])
			if q > 0:
				mat_list.append({"id": str(iid), "qty": q})
		params["materials"] = mat_list
		if manual_catalyst_id != "":
			params["catalyst_id"] = manual_catalyst_id
	return params


## Executes the exact 6-step EscRouter unwind (design/ux/talisman-screen.md §9, AC-3).
## 1. Blur search/IME input -> 2. Pop top TooltipLayer -> 3. Close Z7 Confirm Seal modal ->
## 4. Disarm Confirm-in-place Cancel Sealing -> 5. Collapse inline drawer -> 6. Exit to caller.
func handle_escape(tooltips: TooltipLayer = null) -> bool:
	# 1. IME composition or focused search LineEdit
	if InputGuards.is_text_input_active(get_viewport()):
		InputGuards.cancel_text_input(get_viewport())
		return true
	if _search_edit != null and is_instance_valid(_search_edit) and _search_edit.has_focus():
		_search_edit.release_focus()
		return true
	# 2. Top tooltip / locked tooltip card
	if tooltips != null and tooltips.is_open():
		tooltips.close_top()
		return true
	# 3. Z7 Confirm Seal modal
	if confirm_seal_open:
		close_confirm_seal_modal()
		return true
	# 4. Armed Confirm-in-place Cancel Sealing
	if cancel_sealing_armed:
		cancel_sealing_armed = false
		_build()
		_announce_polite(_t("ui.talisman.announce.disarmed_cancel_sealing"))
		return true
	# 5. Open inline drawer (Material Chooser, R2–R4 Sourcing Hints, or Excluded Arts)
	if manual_picker_open:
		toggle_manual_picker(false)
		return true
	if sourcing_hints_open:
		toggle_sourcing_hints(false)
		return true
	if excluded_arts_open:
		excluded_arts_open = false
		_build()
		return true
	# 6. Exit TalismanScreen to return target
	_record_motion("screen_exit", MOTION_EXIT_SEC, motion_duration(MOTION_EXIT_SEC))
	back_requested.emit(return_to)
	return true


## Keyboard, Mouse (right-click no-op), and Gamepad Partial input handler.
func _input(event: InputEvent) -> void:
	if not visible or not is_inside_tree():
		return
	# Right-click is explicitly a no-op inside TalismanScreen (AC-3).
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.keycode == KEY_F:
			if _search_edit != null and is_instance_valid(_search_edit):
				_search_edit.grab_focus()
				get_viewport().set_input_as_handled()
				return
		if ke.ctrl_pressed and ke.keycode == KEY_TAB:
			var delta_t: int = -1 if ke.shift_pressed else 1
			select_tab((tab_idx + delta_t + 3) % 3)
			get_viewport().set_input_as_handled()
			return
		if ke.keycode == KEY_F6:
			_cycle_zone_focus(-1 if ke.shift_pressed else 1)
			get_viewport().set_input_as_handled()
			return
		if ke.keycode == KEY_F2:
			inspect_mode = not inspect_mode
			show_toast(_t("ui.talisman.inspect_mode_on") if inspect_mode else _t("ui.talisman.inspect_mode_off"))
			get_viewport().set_input_as_handled()
			return
		if ke.keycode == KEY_Q and (_search_edit == null or not is_instance_valid(_search_edit) or not _search_edit.has_focus()) and not confirm_seal_open:
			_cycle_tier()
			get_viewport().set_input_as_handled()
			return
		if ke.keycode == KEY_TAB and confirm_seal_open:
			_trap_modal_tab(ke.shift_pressed)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var jb := event as InputEventJoypadButton
		match jb.button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				select_tab((tab_idx + 2) % 3)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_RIGHT_SHOULDER:
				select_tab((tab_idx + 1) % 3)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_B:
				handle_escape(null)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_Y:
				if tab_idx in [TAB_DRAW, TAB_SEAL]:
					toggle_manual_picker()
					get_viewport().set_input_as_handled()
			JOY_BUTTON_RIGHT_STICK:
				inspect_mode = not inspect_mode
				show_toast(_t("ui.talisman.inspect_mode_on") if inspect_mode else _t("ui.talisman.inspect_mode_off"))
				get_viewport().set_input_as_handled()


# ─────────────────────────────────────────────────────────────────────────────
# Defaults & Pure-Peek Preview Refresh
# ─────────────────────────────────────────────────────────────────────────────

func _max_tier() -> int:
	var v_max: Variant = view.get("max_realm", null)
	if v_max != null:
		return maxi(0, int(v_max))
	var v_cnt: Variant = view.get("realm_count", null)
	if v_cnt != null and int(v_cnt) > 0:
		return int(v_cnt) - 1
	return maxi(4, int(view.get("realm_index", 0)))


func _ensure_defaults() -> void:
	var tpls: Array = Array(view.get("templates", []))
	if selected_template_id == "" or _find_template(selected_template_id).is_empty():
		if not tpls.is_empty():
			selected_template_id = str((tpls[0] as Dictionary).get("id", ""))
	var max_t: int = _max_tier()
	var cur_tpl: Dictionary = _find_template(selected_template_id)
	if not cur_tpl.is_empty():
		if str(cur_tpl.get("tier_mode", "scaled")) == "fixed":
			selected_tier = int(cur_tpl.get("fixed_tier", 0))
		else:
			selected_tier = clampi(selected_tier, 0, mini(max_t, int(view.get("realm_index", 0))))
	var pats: Array = Array(Dictionary(view.get("patterns", {})).get("entries", []))
	if selected_pattern_id == "" or _find_pattern(selected_pattern_id).is_empty():
		if not pats.is_empty():
			selected_pattern_id = str((pats[0] as Dictionary).get("id", ""))
	var max_seal: int = maxi(2, max_t)
	selected_seal_tier = clampi(selected_seal_tier, 2, max_seal)
	if int(view.get("realm_index", 0)) >= 2:
		selected_seal_tier = clampi(selected_seal_tier, 2, mini(max_seal, int(view.get("realm_index", 0))))


func _refresh_previews() -> void:
	var t0: int = Time.get_ticks_usec()
	if preview_reader.is_valid() and selected_template_id != "":
		var req: Dictionary = {
			"template_id": selected_template_id,
			"tier": selected_tier,
		}
		if manual_picker_open and (not manual_materials.is_empty() or manual_catalyst_id != ""):
			var ml: Array = []
			for iid in manual_materials:
				var q: int = int(manual_materials[iid])
				if q > 0:
					ml.append({"id": str(iid), "qty": q})
			req["materials"] = ml
			if manual_catalyst_id != "":
				req["catalyst_id"] = manual_catalyst_id
		var next_preview: Variant = preview_reader.call(req)
		if next_preview is Dictionary and (not (next_preview as Dictionary).is_empty() or _preview.is_empty()):
			_preview = next_preview as Dictionary
	elif view.has("_fixture_preview") and view["_fixture_preview"] is Dictionary:
		_preview = (view["_fixture_preview"] as Dictionary).duplicate(true)
	else:
		_preview = _fallback_draw_preview()

	if seal_preview_reader.is_valid():
		var sreq: Dictionary = {
			"tier": selected_seal_tier,
			"art_id": selected_art_id,
		}
		if manual_picker_open and (not manual_materials.is_empty() or manual_catalyst_id != ""):
			var sml: Array = []
			for iid in manual_materials:
				var q: int = int(manual_materials[iid])
				if q > 0:
					sml.append({"id": str(iid), "qty": q})
			sreq["materials"] = sml
			if manual_catalyst_id != "":
				sreq["catalyst_id"] = manual_catalyst_id
		var next_seal: Variant = seal_preview_reader.call(sreq)
		if next_seal is Dictionary and (not (next_seal as Dictionary).is_empty() or _seal_preview.is_empty()):
			_seal_preview = next_seal as Dictionary
	elif view.has("_fixture_seal_preview") and view["_fixture_seal_preview"] is Dictionary:
		_seal_preview = (view["_fixture_seal_preview"] as Dictionary).duplicate(true)
	else:
		_seal_preview = _fallback_seal_preview()

	if selected_art_id == "":
		var wl: Array = Array(_seal_preview.get("whitelisted_arts", []))
		if not wl.is_empty():
			selected_art_id = str((wl[0] as Dictionary).get("id", ""))
	_last_preview_ms = float(Time.get_ticks_usec() - t0) / 1000.0


# ─────────────────────────────────────────────────────────────────────────────
# Build Tree
# ─────────────────────────────────────────────────────────────────────────────

func _build() -> void:
	for ch in _workbench_root.get_children():
		if ch != _live_polite and ch != _live_assertive:
			_workbench_root.remove_child(ch)
			ch.queue_free()
	_zone_stops.clear()
	_modal_overlay = null
	_search_edit = null
	_refusal_strip = null
	_refusal_label = null
	_toast_strip = null
	_toast_label = null

	var shell := VBoxContainer.new()
	shell.name = "WorkshopShell"
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation", 8)
	_workbench_root.add_child(shell)

	_t1_header = _build_t1_header()
	shell.add_child(_t1_header)

	_t2_strip = _build_t2_tabs_and_filters()
	shell.add_child(_t2_strip)

	# Body: two-column wide (>= 1500) OR stacked single-column compact (< 1500)
	if is_compact_layout():
		var sc := ScrollContainer.new()
		sc.name = "CompactBodyScroll"
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		shell.add_child(sc)

		var stack := VBoxContainer.new()
		stack.name = "CompactStack"
		stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stack.add_theme_constant_override("separation", 10)
		sc.add_child(stack)

		_t3_col = VBoxContainer.new()
		_t3_col.name = "LeftColumn"
		_t3_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_t3_col.add_theme_constant_override("separation", 8)
		stack.add_child(_t3_col)

		_t4_col = VBoxContainer.new()
		_t4_col.name = "RightColumn"
		_t4_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_t4_col.add_theme_constant_override("separation", 8)
		stack.add_child(_t4_col)
	else:
		var split := HBoxContainer.new()
		split.name = "WideSplit"
		split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		split.size_flags_vertical = Control.SIZE_EXPAND_FILL
		split.add_theme_constant_override("separation", 12)
		shell.add_child(split)

		var left_sc := ScrollContainer.new()
		left_sc.name = "LeftScroll"
		left_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		left_sc.size_flags_stretch_ratio = 0.37
		left_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		split.add_child(left_sc)

		_t3_col = VBoxContainer.new()
		_t3_col.name = "LeftColumn"
		_t3_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_t3_col.add_theme_constant_override("separation", 8)
		left_sc.add_child(_t3_col)

		var right_sc := ScrollContainer.new()
		right_sc.name = "RightScroll"
		right_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right_sc.size_flags_stretch_ratio = 0.63
		right_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		split.add_child(right_sc)

		_t4_col = VBoxContainer.new()
		_t4_col.name = "RightColumn"
		_t4_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_t4_col.add_theme_constant_override("separation", 8)
		right_sc.add_child(_t4_col)

	match tab_idx:
		TAB_DRAW:
			_populate_tab1_left()
			_populate_tab1_right()
		TAB_PATTERNS:
			_populate_tab2_left()
			_populate_tab2_right()
		TAB_SEAL:
			_populate_tab3_left()
			_populate_tab3_right()

	_t5_footer = _build_t5_footer()
	shell.add_child(_t5_footer)

	if confirm_seal_open:
		_modal_overlay = _build_confirm_seal_modal()
		_workbench_root.add_child(_modal_overlay)


# ─────────────────────────────────────────────────────────────────────────────
# T1 Sticky Header
# ─────────────────────────────────────────────────────────────────────────────

func _build_t1_header() -> PanelContainer:
	var pnl := _make_wood_bar()
	pnl.name = "T1Header"

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pnl.add_child(vb)

	var top_row := HFlowContainer.new()
	top_row.add_theme_constant_override("h_separation", 8)
	top_row.add_theme_constant_override("v_separation", 6)
	vb.add_child(top_row)

	var back_btn := _make_button(_back_label(), func():
		back_requested.emit(return_to))
	back_btn.name = "BackBtn"
	back_btn.accessibility_name = _back_label()
	top_row.add_child(back_btn)
	_zone_stops.append(back_btn)

	var venue: Dictionary = Dictionary(view.get("venue", {}))
	var venue_chip := _make_wood_chip(str(venue.get("label", _t("ui.talisman.venue.portable_brush"))), BONE_WOOD)
	var v_tip: String = str(venue.get("label", ""))
	if str(venue.get("non_stacking_note", "")) != "":
		v_tip += "\n" + str(venue.get("non_stacking_note", ""))
	TooltipLayer.set_tip(venue_chip, v_tip)
	top_row.add_child(venue_chip)

	var sk: Dictionary = Dictionary(view.get("skill", {}))
	var lv: int = int(sk.get("level", 0))
	var max_lv: int = int(sk.get("max_level", 9))
	var xp: int = int(sk.get("xp", 0))
	var next_xp: int = maxi(1, int(sk.get("next_xp", 100)))
	var skill_chip := _make_wood_chip(_t("ui.talisman.skill_chip", {"lv": lv, "max": max_lv, "xp": xp, "next": next_xp}), BONE_WOOD)
	TooltipLayer.set_tip(skill_chip, _t("ui.talisman.skill_chip_tip"))
	top_row.add_child(skill_chip)

	var stats: Dictionary = Dictionary(view.get("stats", {}))
	var stats_chip := _make_wood_chip(
		_t("ui.talisman.stats_chip", {
			"soul": ("%.0f" % float(stats.get("than_hon", 50.0))),
			"water": ("%.0f" % float(stats.get("thuy_purity", 0.0))),
			"focus": int(view.get("focus_yield_pct", 100)),
			"stones": int(view.get("stones", 0)),
		}),
		BONE_WOOD
	)
	TooltipLayer.set_tip(stats_chip, _t("ui.talisman.stats_chip_tip"))
	top_row.add_child(stats_chip)

	if bool(stats.get("has_calligrapher", false)):
		var cal_chip := _make_wood_chip(_t("ui.talisman.calligrapher_chip"), Color("#B8E0C0"))
		TooltipLayer.set_tip(cal_chip, _t("ui.talisman.calligrapher_chip_tip"))
		top_row.add_child(cal_chip)

	# Status banners (Sealing Exhaustion, Active Sealing Job, Look-only lock)
	var ex_s: int = int(view.get("exhaustion_seasons", 0))
	if ex_s > 0:
		var ex_pen: int = int(view.get("exhaustion_penalty_pct", -30))
		var ex_lbl := _make_label(
			_t("ui.talisman.exhaustion_banner", {"seasons": ex_s, "penalty": ex_pen}),
			15, AMBER_WOOD, true
		)
		ex_lbl.name = "ExhaustionHeaderBanner"
		vb.add_child(ex_lbl)

	var sj_v: Variant = view.get("sealing_job", null)
	if sj_v is Dictionary:
		var sj: Dictionary = sj_v as Dictionary
		var sj_row := HFlowContainer.new()
		sj_row.add_theme_constant_override("h_separation", 8)
		vb.add_child(sj_row)
		var sj_lbl := _make_inline_label(
			_t("ui.talisman.active_sealing_banner", {
				"art": str(sj.get("sealed_art_name", sj.get("sealed_art_id", ""))),
				"tier": int(sj.get("tier", 2)),
				"cur": int(sj.get("current_season_num", 1)),
				"total": int(sj.get("total_seasons", 2)),
				"ink": int(sj.get("reserved_ink", 0)),
			}),
			15, AMBER_WOOD
		)
		sj_lbl.name = "ActiveSealingBanner"
		sj_row.add_child(sj_lbl)
		if tab_idx != TAB_SEAL:
			var jump_btn := _make_button(_t("ui.talisman.inspect_sealing_btn"), func(): select_tab(TAB_SEAL))
			sj_row.add_child(jump_btn)

	if bool(view.get("look_only", false)) or locked:
		var lk_lbl := _make_label(_t("ui.talisman.look_only_prefix") + _look_only_reason(), 15, AMBER_WOOD, true)
		lk_lbl.name = "LookOnlyBanner"
		vb.add_child(lk_lbl)

	return pnl


# ─────────────────────────────────────────────────────────────────────────────
# T2 Tab Bar & Filter Strip
# ─────────────────────────────────────────────────────────────────────────────

func _build_t2_tabs_and_filters() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "T2TabAndFilterStrip"
	box.add_theme_constant_override("separation", 6)

	var tab_row := HFlowContainer.new()
	tab_row.name = "TabBar"
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	box.add_child(tab_row)

	var pat_d: Dictionary = Dictionary(view.get("patterns", {}))
	var pat_label: String = "%s (%d/%d)" % [
		_t("ui.talisman.tab_patterns"),
		int(pat_d.get("known_count", 0)),
		int(pat_d.get("total_count", 0)),
	]
	var seal_unlocked: bool = int(view.get("realm_index", 0)) >= 2
	var seal_label: String = _t("ui.talisman.tab_seal") if seal_unlocked else (_t("ui.talisman.locked_prefix") + _t("ui.talisman.tab_seal"))

	var tab_defs := [
		[TAB_DRAW, _t("ui.talisman.tab_draw"), _t("ui.talisman.tab_draw_tip")],
		[TAB_PATTERNS, pat_label, _t("ui.talisman.tab_patterns_tip")],
		[TAB_SEAL, seal_label, _t("ui.talisman.tab_seal_tip") if seal_unlocked else _t("ui.talisman.tab_seal_locked_tip")],
	]
	for td in tab_defs:
		var idx: int = int(td[0])
		var lbl_t: String = str(td[1])
		var btn := _make_button(lbl_t, func(): select_tab(idx))
		btn.name = "TabBtn%d" % idx
		btn.toggle_mode = true
		btn.button_pressed = (tab_idx == idx)
		btn.accessibility_name = lbl_t
		TooltipLayer.set_tip(btn, str(td[2]))
		tab_row.add_child(btn)
		if idx == tab_idx:
			_zone_stops.append(btn)

	# Filter chips + IME-safe Search box
	var filter_row := HFlowContainer.new()
	filter_row.name = "FilterStrip"
	filter_row.add_theme_constant_override("h_separation", 6)
	filter_row.add_theme_constant_override("v_separation", 6)
	box.add_child(filter_row)

	if tab_idx == TAB_DRAW:
		for cid in CATEGORY_CHIPS:
			var clbl: String = _category_chip_label(cid)
			var cbtn := _make_button(clbl, func():
				category_filter = cid
				_build())
			cbtn.name = "CatChip_%s" % cid
			cbtn.toggle_mode = true
			cbtn.button_pressed = (category_filter == cid)
			filter_row.add_child(cbtn)
	elif tab_idx == TAB_PATTERNS:
		for pid in PATTERN_CHIPS:
			var plbl: String = _pattern_chip_label(pid)
			var pbtn := _make_button(plbl, func():
				pattern_filter = pid
				_build())
			pbtn.name = "PatChip_%s" % pid
			pbtn.toggle_mode = true
			pbtn.button_pressed = (pattern_filter == pid)
			filter_row.add_child(pbtn)

	_search_edit = LineEdit.new()
	_search_edit.name = "SearchEdit"
	_search_edit.placeholder_text = _t("ui.talisman.search_placeholder")
	_search_edit.text = search_text
	_search_edit.custom_minimum_size = Vector2(240, 36)
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.accessibility_name = _t("ui.talisman.search_a11y")
	_search_edit.add_theme_font_size_override("font_size", 16)
	_search_edit.text_changed.connect(func(new_t: String):
		search_text = new_t
		_rebuild_lists_only())
	TooltipLayer.set_tip(_search_edit, _t("ui.talisman.search_tip"))
	filter_row.add_child(_search_edit)

	_toast_strip = _make_paper_card(WARN_BG_PAPER, WARN_BORDER_PAPER)
	_toast_strip.name = "ToastStrip"
	_toast_label = _make_label(_toast_text, 15, AMBER_PAPER, true)
	_toast_strip.add_child(_toast_label)
	_toast_strip.visible = _toast_text != ""
	box.add_child(_toast_strip)

	return box


# ─────────────────────────────────────────────────────────────────────────────
# Tab 1: Draw Talismans (T3 Left + T4 Right)
# ─────────────────────────────────────────────────────────────────────────────

func _populate_tab1_left() -> void:
	var tpls: Array = Array(view.get("templates", []))
	var groups := [
		["slotted_combat", _t("ui.talisman.group.slotted_combat")],
		["fight_prep", _t("ui.talisman.group.fight_prep")],
		["world_utility", _t("ui.talisman.group.world_utility")],
	]
	var needle: String = TextNorm.fold(search_text)
	var shown_any: bool = false
	for grp in groups:
		var gkey: String = str(grp[0])
		if category_filter != "all" and category_filter != gkey:
			continue
		var rows: Array = []
		for raw_t in tpls:
			if not (raw_t is Dictionary):
				continue
			var td: Dictionary = raw_t as Dictionary
			var cat: String = str(td.get("category", ""))
			var in_grp: bool = (cat == gkey) or (gkey == "world_utility" and cat == "breakthrough")
			if not in_grp:
				continue
			if needle != "":
				var hay: String = TextNorm.fold("%s %s %s %s" % [
					str(td.get("name", "")),
					str(td.get("name_en", "")),
					str(td.get("id", "")),
					str(td.get("desc", "")),
				])
				if hay.find(needle) == -1:
					continue
			rows.append(td)
		if rows.is_empty():
			continue
		shown_any = true
		var h := _make_label(str(grp[1]), 17, INK_PAPER, true)
		h.theme_type_variation = &"HeadingLabel"
		_t3_col.add_child(h)
		for td in rows:
			_t3_col.add_child(_build_template_row(td))

	if not shown_any:
		var empty_card := _make_paper_card(CARD_BG, CARD_BORDER)
		empty_card.add_child(_make_label(_t("ui.talisman.empty_templates"), 16, INK_PAPER_MUTED))
		_t3_col.add_child(empty_card)

	_t3_col.add_child(_build_pouch_snapshot_card())


func _build_template_row(td: Dictionary) -> Control:
	var tid: String = str(td.get("id", ""))
	var is_sel: bool = (tid == selected_template_id)
	var unlocked: bool = bool(td.get("unlocked", true))
	var card := _make_paper_card(CARD_SELECTED_BG if is_sel else CARD_BG, CARD_SELECTED_BORDER if is_sel else CARD_BORDER)
	card.name = "TemplateCard_%s" % tid

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	# 56x56 item tile on #1B120C ground with LinkStyle wood rarity frame + PlaceholderArt on missing icon
	var tier_hint: int = int(td.get("fixed_tier", 0)) if str(td.get("tier_mode", "scaled")) == "fixed" else clampi(selected_tier, 0, _max_tier())
	var tile_rarity: int = clampi(tier_hint + 1, 1, 5)
	var tpl_icon: String = str(td.get("icon_path", ""))
	if tpl_icon == "" and tid != "":
		var canonical_icon: String = "res://assets/icons/items/talisman_%s.png" % tid
		if ResourceLoader.exists(canonical_icon):
			tpl_icon = canonical_icon
	hb.add_child(_build_item_tile(tpl_icon, str(td.get("name", tid)), tile_rarity))

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	hb.add_child(info)

	var top_hb := HFlowContainer.new()
	top_hb.add_theme_constant_override("h_separation", 8)
	info.add_child(top_hb)

	var name_btn := _make_button(str(td.get("name", tid)), func(): select_template(tid))
	name_btn.name = "SelectTemplate_%s" % tid
	name_btn.toggle_mode = true
	name_btn.button_pressed = is_sel
	name_btn.accessibility_name = _t("ui.talisman.select_name", {"name": str(td.get("name", tid))})
	TooltipLayer.set_tip(name_btn, str(td.get("desc", "")))
	top_hb.add_child(name_btn)
	if is_sel:
		_zone_stops.append(name_btn)

	var elem_s: String = str(td.get("element", ""))
	if elem_s != "":
		top_hb.add_child(_build_element_chip(elem_s))

	var meta_parts: Array[String] = []
	if str(td.get("tier_mode", "scaled")) == "fixed":
		meta_parts.append(_t("ui.talisman.fixed_t", {"tier": int(td.get("fixed_tier", 0))}))
	else:
		meta_parts.append(_t("ui.talisman.scaled_t", {"max": int(td.get("max_tier", 0))}))
	meta_parts.append(_t("ui.talisman.req_lv", {"lv": int(td.get("min_level", 0))}))
	meta_parts.append(_t("ui.talisman.owned_n", {"n": int(td.get("owned_total", 0))}))
	if not unlocked:
		meta_parts.append(_t("ui.talisman.locked_prefix") + str(td.get("lock_reason", _t("ui.common.locked"))))

	var meta_lbl := _make_label("  ·  ".join(PackedStringArray(meta_parts)), 14, INK_PAPER if unlocked else AMBER_PAPER)
	info.add_child(meta_lbl)

	return card


func _build_pouch_snapshot_card() -> PanelContainer:
	var pouch: Dictionary = Dictionary(view.get("pouch", {}))
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "CombatPouchSnapshotCard"

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var hdr := _make_label(_t("ui.talisman.pouch_heading"), 17, INK_PAPER, true)
	hdr.theme_type_variation = &"HeadingLabel"
	vb.add_child(hdr)

	var slotted: Array = Array(pouch.get("slotted_combat", []))
	var slot_cap: int = int(pouch.get("slot_cap", 2))
	var stock_cap: int = int(pouch.get("fight_stock_cap", 3))
	vb.add_child(_make_label(
		_t("ui.talisman.pouch_slotted_cap", {"count": slotted.size(), "slots": slot_cap, "stock": stock_cap}),
		15, INK_PAPER
	))
	for raw_st in slotted:
		if raw_st is Dictionary:
			var st: Dictionary = raw_st as Dictionary
			vb.add_child(_make_label(
				_t("ui.talisman.pouch_slotted_row", {
					"name": str(st.get("name", st.get("template", ""))),
					"tier": int(st.get("tier", 0)),
					"owned": int(st.get("owned_qty", 0)),
					"uses": int(st.get("uses_per_fight", 0)),
				}),
				14, INK_PAPER_MUTED
			))

	var pb: Dictionary = Dictionary(pouch.get("slotted_phu_bao", {}))
	if pb.is_empty():
		vb.add_child(_make_label(_t("ui.talisman.pouch_pb_none"), 15, INK_PAPER_MUTED))
	else:
		var latch_s: String = _t("ui.talisman.latch.armed") if bool(pb.get("safety_latch_armed", false)) else _t("ui.talisman.latch.safe")
		vb.add_child(_make_label(
			_t("ui.talisman.pouch_pb_row", {
				"name": str(pb.get("name", _t("ui.talisman.phu_bao_default_name"))),
				"tier": int(pb.get("tier", 2)),
				"charges": int(pb.get("charges", 0)),
				"max": int(pb.get("max_charges", 3)),
				"latch": latch_s,
			}),
			15, INK_PAPER
		))

	var prep_n: int = Array(pouch.get("held_prep", [])).size()
	var util_n: int = Array(pouch.get("held_utilities", [])).size()
	vb.add_child(_make_label(
		_t("ui.talisman.pouch_held_counts", {"prep": prep_n, "util": util_n}),
		14, INK_PAPER_MUTED
	))

	var btn_row := HFlowContainer.new()
	btn_row.add_theme_constant_override("h_separation", 8)
	vb.add_child(btn_row)

	var pouch_btn := _make_button(_t("ui.talisman.manage_pouch_btn"), func():
		open_requested.emit("character", "combat", "talismans"))
	pouch_btn.name = "ManageCombatPouchBtn"
	btn_row.add_child(pouch_btn)

	var inv_btn := _make_button(_t("ui.talisman.open_inventory_btn"), func():
		open_requested.emit("inventory", "talismans", "talismans"))
	inv_btn.name = "OpenInventoryBtn"
	btn_row.add_child(inv_btn)

	return card


func _populate_tab1_right() -> void:
	var tpl: Dictionary = _find_template(selected_template_id)
	if tpl.is_empty():
		var card := _make_paper_card(CARD_BG, CARD_BORDER)
		card.add_child(_make_label(_t("ui.talisman.select_template_prompt"), 16, INK_PAPER))
		_t4_col.add_child(card)
		return

	# 1. Selected Template Overview & Tier Selector
	var head_card := _make_paper_card(CARD_BG, CARD_BORDER)
	head_card.name = "SelectedTemplateCard"
	var hvb := VBoxContainer.new()
	hvb.add_theme_constant_override("separation", 6)
	head_card.add_child(hvb)

	var title_hb := HFlowContainer.new()
	title_hb.add_theme_constant_override("h_separation", 8)
	hvb.add_child(title_hb)
	var t_title := _make_inline_label(str(tpl.get("name", selected_template_id)), 19, INK_PAPER)
	t_title.theme_type_variation = &"HeadingLabel"
	title_hb.add_child(t_title)
	if str(tpl.get("element", "")) != "":
		title_hb.add_child(_build_element_chip(str(tpl.get("element", ""))))

	hvb.add_child(_make_label(str(tpl.get("desc", "")), 16, INK_PAPER))
	var pay_s: String = str(_preview.get("payload_summary", ""))
	if pay_s != "":
		hvb.add_child(_make_label(_t("ui.talisman.effect_prefix") + pay_s, 15, _good_ink(), true))

	# Tier selector (Q cycles)
	var tier_row := HFlowContainer.new()
	tier_row.name = "TierSelectorRow"
	tier_row.add_theme_constant_override("h_separation", 6)
	hvb.add_child(tier_row)
	if str(tpl.get("tier_mode", "scaled")) == "fixed":
		tier_row.add_child(_make_inline_label(_t("ui.talisman.fixed_tier_label", {"tier": int(tpl.get("fixed_tier", 0))}), 16, INK_PAPER))
	else:
		tier_row.add_child(_make_inline_label(_t("ui.talisman.tier_label"), 16, INK_PAPER))
		var realm_i: int = int(view.get("realm_index", 0))
		var tier_cnt: int = _max_tier() + 1
		for ti in range(tier_cnt):
			var tbtn := _make_button("T%d" % ti, func(): select_tier(ti))
			tbtn.name = "TierBtn_%d" % ti
			tbtn.toggle_mode = true
			tbtn.button_pressed = (selected_tier == ti)
			tbtn.disabled = (ti > realm_i)
			TooltipLayer.set_tip(tbtn, _t("ui.talisman.craft_tier_tip", {"tier": ti, "realm": ti}))
			tier_row.add_child(tbtn)
			if ti == selected_tier:
				_zone_stops.append(tbtn)
	_t4_col.add_child(head_card)

	# 2. Inline Warning Banners (NP-5 amber ⚠ on parchment)
	_append_warning_banners(_t4_col, _preview)

	# 3. Pure-Peek Live Preview & Breakdown Card
	_t4_col.add_child(_build_draw_preview_card())

	# 4. Material & Catalyst Slot Picker (Smart Default vs [Pick Manually…])
	_t4_col.add_child(_build_material_picker_card(_preview))

	# 5. Collapsible R2–R4 Sourcing Hints Drawer (8 materials)
	_t4_col.add_child(_build_sourcing_hints_drawer())


func _build_draw_preview_card() -> PanelContainer:
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "DrawPreviewCard"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var hdr := _make_label(_t("ui.talisman.draw_preview_title"), 17, INK_PAPER, true)
	hdr.theme_type_variation = &"HeadingLabel"
	vb.add_child(hdr)

	var succ_pct: float = float(_preview.get("success_pct", 0.0))
	var succ_lbl := _make_label(_t("ui.talisman.success_chance", {"pct": ("%.1f" % succ_pct)}), 17, _good_ink() if succ_pct >= 50.0 else AMBER_PAPER, true)
	succ_lbl.name = "SuccessChanceValue"
	succ_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	LinkStyle.apply(succ_lbl, "number", "", "paper")
	var succ_bd: Dictionary = Dictionary(_preview.get("success_breakdown", {}))
	TooltipLayer.set_tip(succ_lbl, format_breakdown_steps(succ_bd, _t("ui.talisman.success_breakdown_title"), _loc()))
	vb.add_child(succ_lbl)

	var ink_req: int = int(_preview.get("ink", 0))
	var fail_ref: int = int(_preview.get("ink_fail_refund", 0))
	var ink_text: String = _t("ui.talisman.ink_cost_line", {
		"ink": ink_req,
		"before": int(_preview.get("stones_before", view.get("stones", 0))),
		"after": int(_preview.get("stones_after", 0)),
	})
	if fail_ref > 0:
		ink_text += _t("ui.talisman.ink_fail_refund_suffix", {"refund": fail_ref})
	var ink_lbl := _make_label(ink_text, 16, INK_PAPER)
	ink_lbl.name = "InkCostValue"
	ink_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	LinkStyle.apply(ink_lbl, "number", "", "paper")
	var ink_bd: Dictionary = Dictionary(_preview.get("ink_breakdown", {}))
	TooltipLayer.set_tip(ink_lbl, format_breakdown_steps(ink_bd, _t("ui.talisman.ink_breakdown_title"), _loc()))
	vb.add_child(ink_lbl)

	var yb: int = int(_preview.get("yield_base", 1))
	var exp_y: float = float(_preview.get("expected_yield", float(yb)))
	var allow_b: bool = bool(_preview.get("allow_bonus_yield", true))
	var yield_line: String = (
		_t("ui.talisman.yield_expected", {"base": yb, "exp": ("%.2f" % exp_y)})
		if allow_b
		else _t("ui.talisman.yield_fixed", {"base": yb})
	)
	vb.add_child(_make_label(yield_line, 16, INK_PAPER))

	vb.add_child(_make_label(
		_t("ui.talisman.xp_line", {
			"succ": int(_preview.get("xp_success", 0)),
			"fail": int(_preview.get("xp_fail", 0)),
		}),
		15, INK_PAPER_MUTED
	))

	if not bool(_preview.get("ok", false)) and str(_preview.get("reason", "")) != "":
		vb.add_child(_make_label(_t("ui.talisman.blocked_prefix") + str(_preview.get("reason", "")), 15, _bad_ink(), true))

	return card


# ─────────────────────────────────────────────────────────────────────────────
# Tab 2: Patterns (T3 Left + T4 Right)
# ─────────────────────────────────────────────────────────────────────────────

func _populate_tab2_left() -> void:
	var pats: Array = Array(Dictionary(view.get("patterns", {})).get("entries", []))
	var needle: String = TextNorm.fold(search_text)
	var shown_any: bool = false
	for raw_p in pats:
		if not (raw_p is Dictionary):
			continue
		var pd: Dictionary = raw_p as Dictionary
		var st: String = str(pd.get("status", "codex_only"))
		if pattern_filter != "all" and pattern_filter != st:
			continue
		if needle != "":
			var hay: String = TextNorm.fold("%s %s %s" % [str(pd.get("name", "")), str(pd.get("id", "")), str(pd.get("desc", ""))])
			if hay.find(needle) == -1:
				continue
		shown_any = true
		var pid: String = str(pd.get("id", ""))
		var is_sel: bool = (pid == selected_pattern_id)
		var card := _make_paper_card(CARD_SELECTED_BG if is_sel else CARD_BG, CARD_SELECTED_BORDER if is_sel else CARD_BORDER)
		card.name = "PatternCard_%s" % pid

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var btn := _make_button(str(pd.get("name", pid)), func():
			selected_pattern_id = pid
			_build())
		btn.name = "SelectPattern_%s" % pid
		btn.toggle_mode = true
		btn.button_pressed = is_sel
		vb.add_child(btn)
		if is_sel:
			_zone_stops.append(btn)

		var status_text: String = _t("ui.talisman.chip.known") if st == "known" else (_t("ui.talisman.pat.in_bag_ready") if st == "in_bag" else _t("ui.talisman.pat.codex_only_not_owned"))
		var rar: int = int(pd.get("rarity", 3))
		var rcol: Color = _rarity_paper_color(rar)
		vb.add_child(_make_label("R%d  ·  %s" % [rar, status_text], 14, rcol, true))
		_t3_col.add_child(card)

	if not shown_any:
		var empty_c := _make_paper_card(CARD_BG, CARD_BORDER)
		empty_c.add_child(_make_label(_t("ui.talisman.empty_patterns"), 16, INK_PAPER_MUTED))
		_t3_col.add_child(empty_c)


func _populate_tab2_right() -> void:
	var pd: Dictionary = _find_pattern(selected_pattern_id)
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "PatternDetailCard"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	if pd.is_empty():
		vb.add_child(_make_label(_t("ui.talisman.select_pattern_prompt"), 16, INK_PAPER))
		_t4_col.add_child(card)
		return

	var hdr := _make_label(str(pd.get("name", "")), 19, INK_PAPER, true)
	hdr.theme_type_variation = &"HeadingLabel"
	vb.add_child(hdr)

	var st: String = str(pd.get("status", "codex_only"))
	var rar: int = int(pd.get("rarity", 3))
	var status_label: String = _t("ui.talisman.pat.known_full") if st == "known" else (_t("ui.talisman.pat.in_bag_full") if st == "in_bag" else _t("ui.talisman.pat.not_acquired"))
	vb.add_child(_make_label(_t("ui.talisman.pat.rarity_status", {"rarity": rar, "status": status_label}), 16, _rarity_paper_color(rar), true))
	vb.add_child(_make_label(str(pd.get("desc", "")), 16, INK_PAPER))
	vb.add_child(_make_label(_t("ui.talisman.pat.where_to_find") + str(pd.get("sourcing_hint", "")), 15, INK_PAPER_MUTED))
	_t4_col.add_child(card)


# ─────────────────────────────────────────────────────────────────────────────
# Tab 3: Seal Talisman Treasure (Phù Bảo) (T3 Left + T4 Right)
# ─────────────────────────────────────────────────────────────────────────────

func _populate_tab3_left() -> void:
	var sj_v: Variant = view.get("sealing_job", null)
	if sj_v is Dictionary:
		_t3_col.add_child(_build_active_sealing_left_card(sj_v as Dictionary))
		return

	var unlocked: bool = bool(_seal_preview.get("unlocked", false))
	var gates: Dictionary = Dictionary(_seal_preview.get("gates", {}))
	if not unlocked:
		var lk_card := _make_paper_card(WARN_BG_PAPER, WARN_BORDER_PAPER)
		lk_card.name = "LockedSealChecklistCard"
		var lvb := VBoxContainer.new()
		lvb.add_theme_constant_override("separation", 6)
		lk_card.add_child(lvb)
		lvb.add_child(_make_label(_t("ui.talisman.seal.locked_preview_title"), 18, AMBER_PAPER, true))
		lvb.add_child(_make_label(_t("ui.talisman.seal.locked_preview_desc"), 15, INK_PAPER))
		lvb.add_child(_make_label(
			_t("ui.talisman.seal.gate_realm", {"mark": ("✓" if bool(gates.get("realm_ok", false)) else "✗"), "realm": str(view.get("realm_name", ""))}),
			15, _good_ink() if bool(gates.get("realm_ok", false)) else AMBER_PAPER, true
		))
		lvb.add_child(_make_label(
			_t("ui.talisman.seal.gate_skill", {"mark": ("✓" if bool(gates.get("skill_ok", false)) else "✗"), "req": int(gates.get("skill_required", 5)), "cur": int(gates.get("skill_current", 0))}),
			15, _good_ink() if bool(gates.get("skill_ok", false)) else AMBER_PAPER, true
		))
		lvb.add_child(_make_label(
			_t("ui.talisman.seal.gate_pattern", {"mark": ("✓" if bool(gates.get("pattern_any_ok", false)) else "✗")}),
			15, _good_ink() if bool(gates.get("pattern_any_ok", false)) else AMBER_PAPER, true
		))
		_t3_col.add_child(lk_card)

	# Whitelisted direct-hit arts (from Talismans.is_sealable_art SSOT)
	var wl: Array = Array(_seal_preview.get("whitelisted_arts", []))
	var needle: String = TextNorm.fold(search_text)
	var h := _make_label(_t("ui.talisman.seal.sealable_arts", {"count": wl.size()}), 17, INK_PAPER, true)
	h.theme_type_variation = &"HeadingLabel"
	_t3_col.add_child(h)

	var any_wl: bool = false
	for raw_a in wl:
		if not (raw_a is Dictionary):
			continue
		var ad: Dictionary = raw_a as Dictionary
		if needle != "":
			var hay: String = TextNorm.fold("%s %s %s" % [str(ad.get("name", "")), str(ad.get("id", "")), str(ad.get("technique_name", ""))])
			if hay.find(needle) == -1:
				continue
		any_wl = true
		var aid: String = str(ad.get("id", ""))
		var is_sel: bool = (aid == selected_art_id)
		var card := _make_paper_card(CARD_SELECTED_BG if is_sel else CARD_BG, CARD_SELECTED_BORDER if is_sel else CARD_BORDER)
		card.name = "SealArtCard_%s" % aid
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)
		var abtn := _make_button(str(ad.get("name", aid)), func():
			selected_art_id = aid
			_refresh_previews()
			_build())
		abtn.name = "SelectSealArt_%s" % aid
		abtn.toggle_mode = true
		abtn.button_pressed = is_sel
		vb.add_child(abtn)
		if is_sel:
			_zone_stops.append(abtn)
		vb.add_child(_make_label(
			"%s  ·  c_art %.2f → c_pb %.2f  ·  %s" % [
				str(ad.get("element_name", _t("ui.talisman.elementless"))),
				float(ad.get("c_art", 0.0)),
				float(ad.get("c_pb", 3.0)),
				str(ad.get("technique_name", "")),
			],
			14, INK_PAPER_MUTED
		))
		_t3_col.add_child(card)

	if not any_wl:
		var ec := _make_paper_card(CARD_BG, CARD_BORDER)
		ec.add_child(_make_label(_t("ui.talisman.seal.no_eligible_arts"), 15, INK_PAPER_MUTED))
		_t3_col.add_child(ec)

	# Collapsible Excluded Arts disclosure
	var excl: Array = Array(_seal_preview.get("excluded_arts", []))
	var ex_toggle := _make_button(
		(_t("ui.talisman.seal.excluded_arts_open", {"count": excl.size()}) if excluded_arts_open else _t("ui.talisman.seal.excluded_arts_closed", {"count": excl.size()})),
		func():
			excluded_arts_open = not excluded_arts_open
			_build()
	)
	ex_toggle.name = "ExcludedArtsToggle"
	_t3_col.add_child(ex_toggle)
	if excluded_arts_open:
		var ex_card := _make_paper_card(CARD_BG, CARD_BORDER)
		var evb := VBoxContainer.new()
		evb.add_theme_constant_override("separation", 4)
		ex_card.add_child(evb)
		if excl.is_empty():
			evb.add_child(_make_label(_t("ui.talisman.seal.no_excluded_arts"), 14, INK_PAPER_MUTED))
		else:
			for raw_e in excl:
				if raw_e is Dictionary:
					var ed: Dictionary = raw_e as Dictionary
					evb.add_child(_make_label("• %s — %s" % [str(ed.get("name", "")), str(ed.get("reason", ""))], 14, INK_PAPER_MUTED))
		_t3_col.add_child(ex_card)


func _build_active_sealing_left_card(sj: Dictionary) -> PanelContainer:
	var card := _make_paper_card(CARD_SELECTED_BG, CARD_SELECTED_BORDER)
	card.name = "ActiveSealingLeftCard"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)
	vb.add_child(_make_label(_t("ui.talisman.seal.active_title"), 18, INK_PAPER, true))
	vb.add_child(_make_label(
		_t("ui.talisman.seal.active_progress", {
			"art": str(sj.get("sealed_art_name", sj.get("sealed_art_id", ""))),
			"tier": int(sj.get("tier", 2)),
			"cur": int(sj.get("current_season_num", 1)),
			"total": int(sj.get("total_seasons", 2)),
		}),
		16, INK_PAPER, true
	))
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = float(maxi(1, int(sj.get("total_seasons", 2))))
	pb.value = float(int(sj.get("elapsed_seasons", 0)))
	pb.custom_minimum_size = Vector2(0, 22)
	vb.add_child(pb)
	return card


func _populate_tab3_right() -> void:
	var sj_v: Variant = view.get("sealing_job", null)
	if sj_v is Dictionary:
		_t4_col.add_child(_build_active_sealing_right_card(sj_v as Dictionary))
		return

	# Tier selector (T2..T4) + Compiled Treasure stats
	var head := _make_paper_card(CARD_BG, CARD_BORDER)
	head.name = "SealPreviewCard"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	head.add_child(vb)

	vb.add_child(_make_label(_t("ui.talisman.seal.preview_title"), 18, INK_PAPER, true))

	var tier_row := HFlowContainer.new()
	tier_row.add_theme_constant_override("h_separation", 6)
	vb.add_child(tier_row)
	tier_row.add_child(_make_inline_label(_t("ui.talisman.seal.treasure_tier_label"), 16, INK_PAPER))
	var realm_i: int = int(view.get("realm_index", 0))
	var max_seal_t: int = maxi(2, _max_tier())
	for ti in range(2, max_seal_t + 1):
		var btn := _make_button("T%d" % ti, func(): select_tier(ti))
		btn.name = "SealTierBtn_%d" % ti
		btn.toggle_mode = true
		btn.button_pressed = (selected_seal_tier == ti)
		btn.disabled = (realm_i >= 2 and ti > realm_i)
		TooltipLayer.set_tip(btn, _t("ui.talisman.seal.tier_tip", {"tier": ti}))
		tier_row.add_child(btn)

	var succ_pct: float = float(_seal_preview.get("success_pct", 0.0))
	var succ_lbl := _make_label(_t("ui.talisman.seal.success", {"pct": ("%.1f" % succ_pct)}), 17, _good_ink() if succ_pct >= 50.0 else AMBER_PAPER, true)
	succ_lbl.name = "SealSuccessValue"
	succ_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	LinkStyle.apply(succ_lbl, "number", "", "paper")
	TooltipLayer.set_tip(succ_lbl, format_breakdown_steps(Dictionary(_seal_preview.get("success_breakdown", {})), _t("ui.talisman.seal.success_breakdown_title"), _loc()))
	vb.add_child(succ_lbl)

	vb.add_child(_make_label(
		_t("ui.talisman.seal.sealed_art_line", {
			"art": str(_seal_preview.get("sealed_art_name", _t("ui.fight.none"))),
			"elem": str(_seal_preview.get("sealed_element_name", _t("ui.talisman.elementless"))),
			"cpb": ("%.2f" % float(_seal_preview.get("c_pb", 3.0))),
			"mpb": ("%.1f" % float(_seal_preview.get("m_pb", 45.0))),
			"l4": int(_seal_preview.get("sealed_l4_pts", 0)),
			"charges": int(_seal_preview.get("charges", 3)),
			"uses": int(_seal_preview.get("uses_per_fight", 1)),
		}),
		15, INK_PAPER
	))
	vb.add_child(_make_label(
		_t("ui.talisman.seal.duration_line", {
			"seasons": int(_seal_preview.get("seasons", 2)),
			"year": int(_seal_preview.get("ends_year", int(view.get("year", 1)))),
			"ink": int(_seal_preview.get("ink", 0)),
			"before": int(_seal_preview.get("stones_before", 0)),
			"after": int(_seal_preview.get("stones_after", 0)),
			"xps": int(_seal_preview.get("xp_success", 0)),
			"xpf": int(_seal_preview.get("xp_fail", 0)),
		}),
		15, INK_PAPER
	))
	vb.add_child(_make_label(
		_t("ui.talisman.seal.exhaustion_line", {
			"pen": int(_seal_preview.get("exhaustion_penalty_pct", -30)),
			"succ": int(_seal_preview.get("exhaustion_success", 4)),
			"fail": int(_seal_preview.get("exhaustion_fail", 2)),
		}),
		15, AMBER_PAPER, true
	))
	_t4_col.add_child(head)

	_append_warning_banners(_t4_col, _seal_preview)

	# Cross-realm gap >= 1 risk table (level-1 disclosure)
	var gap_card := _make_paper_card(CARD_BG, CARD_BORDER)
	gap_card.name = "GapRiskCard"
	var gvb := VBoxContainer.new()
	gvb.add_theme_constant_override("separation", 4)
	gap_card.add_child(gvb)
	gvb.add_child(_make_label(_t("ui.talisman.seal.gap_risk_title"), 16, INK_PAPER, true))
	for raw_g in Array(_seal_preview.get("gap_risk_table", [])):
		if raw_g is Dictionary:
			var gd_row: Dictionary = raw_g as Dictionary
			var g_val: int = int(gd_row.get("gap", 0))
			if g_val == 0:
				gvb.add_child(_make_label(
					_t("ui.talisman.seal.gap_zero", {"realm": str(gd_row.get("wielder_realm_name", ""))}),
					14, _good_ink()
				))
			else:
				gvb.add_child(_make_label(
					_t("ui.talisman.seal.gap_nonzero", {
						"gap": g_val,
						"realm": str(gd_row.get("wielder_realm_name", "")),
						"windup": ("%.2f" % float(gd_row.get("windup_s", 0.0))),
						"qi": ("%.1f" % float(gd_row.get("qi_share_pct", 0.0))),
						"blood": ("%.0f" % float(gd_row.get("blood_ratio_pct", 50.0))),
					}),
					14, AMBER_PAPER, true
				))
	_t4_col.add_child(gap_card)

	_t4_col.add_child(_build_material_picker_card(_seal_preview))
	_t4_col.add_child(_build_sourcing_hints_drawer())


func _build_active_sealing_right_card(sj: Dictionary) -> PanelContainer:
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "ActiveSealingInspectorCard"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	vb.add_child(_make_label(_t("ui.talisman.seal.escrow_controls_title"), 18, INK_PAPER, true))

	var escrow_chip := _make_paper_card(WARN_BG_PAPER, WARN_BORDER_PAPER)
	escrow_chip.name = "ReservedInkEscrowChip"
	escrow_chip.add_child(_make_label(
		_t("ui.talisman.seal.escrowed_ink_line", {"ink": int(sj.get("reserved_ink", 0))}),
		15, AMBER_PAPER, true
	))
	vb.add_child(escrow_chip)

	var res_items: Array = Array(sj.get("reserved_item_details", []))
	vb.add_child(_make_label(_t("ui.talisman.seal.escrowed_mats", {"count": res_items.size()}), 15, INK_PAPER, true))
	for raw_ri in res_items:
		if raw_ri is Dictionary:
			var ri: Dictionary = raw_ri as Dictionary
			vb.add_child(_make_label("• %s ×%d" % [str(ri.get("name", "")), int(ri.get("qty", 1))], 14, INK_PAPER_MUTED))

	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	vb.add_child(row)

	var is_look_only: bool = bool(view.get("look_only", false)) or locked
	var cancel_lbl: String = _t("ui.talisman.cancel_sealing_armed") if cancel_sealing_armed else _t("ui.talisman.cancel_sealing_btn")
	var cancel_btn := _make_button(cancel_lbl, func():
		if is_look_only:
			show_refusal(_look_only_reason())
			return
		if not cancel_sealing_armed:
			cancel_sealing_armed = true
			_build()
			_announce_assertive(_t("ui.talisman.seal.cancel_armed_announce"))
		else:
			cancel_sealing_armed = false
			action_requested.emit("cancel_sealing_job", [{"enforce_look_only": true}]))
	cancel_btn.name = "CancelSealingBtn"
	cancel_btn.disabled = is_look_only or _busy_job
	TooltipLayer.set_tip(cancel_btn, _t("ui.talisman.seal.cancel_tip"))
	row.add_child(cancel_btn)

	return card


# ─────────────────────────────────────────────────────────────────────────────
# Shared Right-Column Modules: Warnings, Material Picker, Sourcing Hints
# ─────────────────────────────────────────────────────────────────────────────

func _append_warning_banners(parent: VBoxContainer, pv: Dictionary) -> void:
	var banners: Array[String] = []
	var surplus: int = int(pv.get("surplus_lt", 0))
	if surplus > 0:
		banners.append(_t("ui.talisman.warn.surplus", {"surplus": surplus}))
	if bool(pv.get("origin_split_warn", false)):
		banners.append(_t("ui.talisman.warn.origin_split"))
	if bool(pv.get("r4_shelf_cap_warn", false)):
		banners.append(_t("ui.talisman.warn.r4_shelf_cap", {"tier": int(pv.get("tier", 3))}))
	if bool(pv.get("focus_low_warn", false)):
		banners.append(_t("ui.talisman.warn.focus_low", {"focus": int(pv.get("focus_yield_pct", 0))}))

	for idx in range(banners.size()):
		var bcard := _make_paper_card(WARN_BG_PAPER, WARN_BORDER_PAPER)
		bcard.name = "WarnBanner_%d" % idx
		bcard.add_child(_make_label(banners[idx], 15, AMBER_PAPER, true))
		parent.add_child(bcard)


func _build_material_picker_card(pv: Dictionary) -> PanelContainer:
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "MaterialPickerCard"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 8)
	vb.add_child(top)

	var mode_tag: String = _t("ui.talisman.smart_default_btn") if bool(pv.get("smart_default_used", true)) else _t("ui.talisman.manual_pick_tag")
	top.add_child(_make_inline_label(_t("ui.talisman.mats_catalyst_header", {"mode": mode_tag}), 17, INK_PAPER))

	var toggle_btn := _make_button(
		_t("ui.talisman.hide_manual_btn") if manual_picker_open else _t("ui.talisman.pick_manually_btn"),
		func(): toggle_manual_picker()
	)
	toggle_btn.name = "ManualPickerToggle"
	TooltipLayer.set_tip(toggle_btn, _t("ui.talisman.manual_picker_tip"))
	top.add_child(toggle_btn)

	if manual_picker_open:
		var reset_btn := _make_button(_t("ui.talisman.smart_default_btn"), func(): reset_to_smart_default())
		reset_btn.name = "ResetSmartDefaultBtn"
		top.add_child(reset_btn)

	# Selected summary
	var v_struct: int = int(pv.get("v_struct", 0))
	var v_req: int = int(pv.get("v_req", 0))
	var min_r: int = int(pv.get("min_rarity", 1))
	vb.add_child(_make_label(
		_t("ui.talisman.structural_substrate_line", {"v_struct": v_struct, "v_req": v_req, "min_r": min_r}),
		15, _good_ink() if v_struct >= v_req and v_req > 0 else INK_PAPER
	))
	var picked_mats: Array = Array(pv.get("materials", []))
	if picked_mats.is_empty():
		vb.add_child(_make_label(_t("ui.talisman.no_mats_selected"), 14, AMBER_PAPER))
	else:
		for raw_pm in picked_mats:
			if raw_pm is Dictionary:
				var pm: Dictionary = raw_pm as Dictionary
				vb.add_child(_make_label(
					"• %s ×%d (%d LT)" % [str(pm.get("name", pm.get("id", ""))), int(pm.get("qty", 1)), int(pm.get("value", pm.get("total_value", 0)))],
					14, INK_PAPER_MUTED
				))

	if bool(pv.get("requires_catalyst", false)) or str(pv.get("sealed_element", "")) != "":
		var cat_d: Dictionary = Dictionary(pv.get("catalyst", {}))
		var v_cat: int = int(pv.get("v_cat", 0))
		var v_cat_req: int = int(pv.get("v_cat_req", 0))
		var cat_line: String = _t("ui.talisman.elemental_catalyst_line", {
			"elem": str(pv.get("element_name", pv.get("sealed_element_name", ""))),
			"v_cat": v_cat,
			"v_cat_req": v_cat_req,
		})
		if not cat_d.is_empty():
			cat_line += " — %s" % str(cat_d.get("name", cat_d.get("id", "")))
		vb.add_child(_make_label(cat_line, 15, _good_ink() if v_cat >= v_cat_req and not cat_d.is_empty() else AMBER_PAPER))

	# Manual click-to-assign drawer
	if manual_picker_open:
		var drawer := VBoxContainer.new()
		drawer.name = "ManualPickerDrawer"
		drawer.add_theme_constant_override("separation", 4)
		vb.add_child(drawer)
		var mats_pool: Array = Array(view.get("materials", []))
		if mats_pool.is_empty():
			drawer.add_child(_make_label(_t("ui.talisman.no_mats_in_bag"), 14, INK_PAPER_MUTED))
		else:
			var req_elem: String = str(pv.get("element", pv.get("sealed_element", "")))
			for raw_m in mats_pool:
				if not (raw_m is Dictionary):
					continue
				var m: Dictionary = raw_m as Dictionary
				var mid: String = str(m.get("id", ""))
				var is_forb: bool = bool(m.get("is_forbidden", false))
				var row := HFlowContainer.new()
				row.add_theme_constant_override("h_separation", 6)
				drawer.add_child(row)

				var cur_q: int = int(manual_materials.get(mid, 0))
				var owned_q: int = int(m.get("qty", 0))
				var rcol: Color = _rarity_paper_color(int(m.get("rarity", 1)))
				var m_lbl := _make_inline_label(
					_t("ui.talisman.mat_row_label", {
						"name": str(m.get("name", mid)),
						"rarity": int(m.get("rarity", 1)),
						"val": int(m.get("base_value", 1)),
						"owned": owned_q,
						"excl": _t("ui.talisman.mat_excluded_suffix") if is_forb else "",
					}),
					14, INK_PAPER_MUTED if is_forb else rcol
				)
				row.add_child(m_lbl)

				if not is_forb:
					var minus_b := _make_button("-", func(): step_manual_material(mid, -1))
					minus_b.name = "MatMinus_%s" % mid
					minus_b.disabled = (cur_q <= 0)
					row.add_child(minus_b)

					var qty_l := _make_inline_label("%d" % cur_q, 15, INK_PAPER)
					row.add_child(qty_l)

					var plus_b := _make_button("+", func(): step_manual_material(mid, 1))
					plus_b.name = "MatPlus_%s" % mid
					plus_b.disabled = (cur_q >= owned_q)
					row.add_child(plus_b)

					if req_elem != "":
						var cat_b := _make_button(
							_t("ui.talisman.catalyst_checked") if manual_catalyst_id == mid else _t("ui.talisman.use_as_catalyst"),
							func(): set_manual_catalyst(mid)
						)
						cat_b.name = "MatCat_%s" % mid
						cat_b.toggle_mode = true
						cat_b.button_pressed = (manual_catalyst_id == mid)
						row.add_child(cat_b)

	return card


func _build_sourcing_hints_drawer() -> PanelContainer:
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "SourcingHintsCard"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var toggle := _make_button(
		_t("ui.talisman.sourcing_hints_open") if sourcing_hints_open else _t("ui.talisman.sourcing_hints_closed"),
		func(): toggle_sourcing_hints()
	)
	toggle.name = "SourcingHintsToggle"
	vb.add_child(toggle)

	if sourcing_hints_open:
		var hints: Array = Array(view.get("material_hints", []))
		vb.add_child(_make_label(_t("ui.talisman.r4_exclusion_note"), 14, AMBER_PAPER, true))
		for raw_h in hints:
			if not (raw_h is Dictionary):
				continue
			var h: Dictionary = raw_h as Dictionary
			var rar: int = int(h.get("rarity", 2))
			var line := _t("ui.talisman.hint_row_line", {
				"name": str(h.get("name", h.get("id", ""))),
				"rarity": rar,
				"elem": str(h.get("element_name", _t("ui.talisman.elementless"))),
				"val": int(h.get("base_value", 0)),
				"owned": int(h.get("owned_qty", 0)),
				"hint": str(h.get("sourcing_hint", "")),
			})
			var hl := _make_label(line, 14, _rarity_paper_color(rar))
			hl.name = "HintRow_%s" % str(h.get("id", ""))
			vb.add_child(hl)

	return card


# ─────────────────────────────────────────────────────────────────────────────
# T5 Pinned Footer (Wood/Brass ONLY — ZERO CommitButton here!)
# ─────────────────────────────────────────────────────────────────────────────

func _build_t5_footer() -> PanelContainer:
	var pnl := _make_wood_bar()
	pnl.name = "T5Footer"

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	pnl.add_child(vb)

	_refusal_strip = _make_paper_card(WARN_BG_PAPER, WARN_BORDER_PAPER)
	_refusal_strip.name = "RefusalStrip"
	_refusal_label = _make_label(("[!] " + _refusal_text) if _refusal_text != "" else "", 15, AMBER_PAPER, true)
	_refusal_strip.add_child(_refusal_label)
	_refusal_strip.visible = _refusal_text != ""
	vb.add_child(_refusal_strip)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)

	var summary_text: String = _footer_summary_text()
	var sum_lbl := _make_label(summary_text, 15, BONE_WOOD)
	sum_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(sum_lbl)

	var primary_btn := _build_primary_footer_button()
	primary_btn.name = "PrimaryActionBtn"
	primary_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(primary_btn)
	_zone_stops.append(primary_btn)

	return pnl


func _footer_summary_text() -> String:
	if _footer_reply_text != "":
		return _footer_reply_text
	match tab_idx:
		TAB_DRAW:
			return _t("ui.talisman.footer.draw", {
				"ink": int(_preview.get("ink", 0)),
				"before": int(_preview.get("stones_before", view.get("stones", 0))),
				"after": int(_preview.get("stones_after", view.get("stones", 0))),
				"pct": ("%.1f" % float(_preview.get("success_pct", 0.0))),
			})
		TAB_PATTERNS:
			return _t("ui.talisman.footer.patterns")
		TAB_SEAL:
			if view.get("sealing_job", null) is Dictionary:
				var sj: Dictionary = view.get("sealing_job") as Dictionary
				return _t("ui.talisman.footer.active_sealing", {
					"cur": int(sj.get("current_season_num", 1)),
					"total": int(sj.get("total_seasons", 2)),
					"ink": int(sj.get("reserved_ink", 0)),
				})
			return _t("ui.talisman.footer.seal", {
				"seasons": int(_seal_preview.get("seasons", 2)),
				"ink": int(_seal_preview.get("ink", 0)),
				"before": int(_seal_preview.get("stones_before", view.get("stones", 0))),
				"after": int(_seal_preview.get("stones_after", view.get("stones", 0))),
				"pct": ("%.1f" % float(_seal_preview.get("success_pct", 0.0))),
			})
	return ""


func _build_primary_footer_button() -> Button:
	var is_look_only: bool = bool(view.get("look_only", false)) or locked
	match tab_idx:
		TAB_DRAW:
			var can_set: bool = (
				not is_look_only
				and not _busy_job
				and bool(_preview.get("ok", false))
				and not bool(_preview.get("focus_low_warn", false))
			)
			var btn := _make_button(_t("ui.talisman.set_focus_btn"), func():
				if is_look_only:
					show_refusal(_look_only_reason())
					return
				if bool(_preview.get("focus_low_warn", false)):
					show_refusal(_t("ui.talisman.refusal.focus_low"))
					return
				if not bool(_preview.get("ok", false)):
					show_refusal(str(_preview.get("reason", _t("ui.talisman.refusal.cannot_inscribe"))))
					return
				focus_selected.emit("draw_talisman", current_draw_params()))
			btn.disabled = not can_set
			TooltipLayer.set_tip(btn, _t("ui.talisman.set_focus_tip"))
			return btn

		TAB_PATTERNS:
			var pd: Dictionary = _find_pattern(selected_pattern_id)
			var st: String = str(pd.get("status", "codex_only"))
			if st == "in_bag":
				var iid: String = str(pd.get("item_id", ""))
				var btn := _make_button(_t("ui.talisman.learn_pattern_btn"), func():
					if is_look_only:
						show_refusal(_look_only_reason())
						return
					action_requested.emit("learn_talisman_pattern", [iid]))
				btn.disabled = is_look_only or _busy_job or iid == ""
				return btn
			if st == "known":
				var is_pb: bool = str(pd.get("kind", "")) == "phu_bao"
				var lbl: String = _t("ui.talisman.open_seal_btn") if is_pb else _t("ui.talisman.open_draw_btn")
				return _make_button(lbl, func():
					if is_pb:
						selected_seal_tier = clampi(int(pd.get("tier", 2)), 2, maxi(2, _max_tier()))
						select_tab(TAB_SEAL)
					else:
						selected_template_id = str(pd.get("target_id", ""))
						select_tab(TAB_DRAW))
			var dis := _make_button(_t("ui.talisman.pattern_not_owned_btn"), func():
				show_refusal(_t("ui.talisman.refusal.acquire_pattern_first")))
			dis.disabled = true
			return dis

		TAB_SEAL:
			var has_job: bool = view.get("sealing_job", null) is Dictionary
			var can_open: bool = (
				not is_look_only
				and not _busy_job
				and not has_job
				and bool(_seal_preview.get("unlocked", false))
				and bool(_seal_preview.get("ok", false))
			)
			var btn := _make_button(_t("ui.talisman.seal_modal_trigger"), func():
				open_confirm_seal_modal())
			btn.disabled = not can_open
			TooltipLayer.set_tip(btn, _t("ui.talisman.seal_modal_tip"))
			return btn

	return _make_button(_t("ui.talisman.set_focus_btn"), func(): pass)


# ─────────────────────────────────────────────────────────────────────────────
# Z7 Confirm Seal Modal (ONLY Cinnabar #84191B CommitButton in TalismanScreen)
# ─────────────────────────────────────────────────────────────────────────────

func _build_confirm_seal_modal() -> Control:
	var backdrop := ColorRect.new()
	backdrop.name = "ConfirmSealModal"
	backdrop.color = Color(0.06, 0.04, 0.03, 0.82)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	var card := PanelContainer.new()
	card.name = "ConfirmSealCard"
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color("#E3D4AE")
	card_sb.border_color = Color("#5E4316")
	card_sb.set_border_width_all(3)
	card_sb.set_corner_radius_all(6)
	card_sb.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", card_sb)
	card.custom_minimum_size = Vector2(minf(680.0, maxf(480.0, (layout_w if layout_w > 0.0 else 1280.0) - 80.0)), 0)
	center.add_child(card)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	card.add_child(outer)

	var hdr := _make_label(_t("ui.talisman.confirm_seal_title"), 20, INK_PAPER, true)
	hdr.theme_type_variation = &"HeadingLabel"
	outer.add_child(hdr)

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, 320 if is_compact_layout() else 420)
	outer.add_child(sc)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	sc.add_child(vb)

	# Requirements & before -> after table
	vb.add_child(_make_label(
		_t("ui.talisman.modal.treasure_line", {
			"tier": int(_seal_preview.get("tier", 2)),
			"art": str(_seal_preview.get("sealed_art_name", "")),
			"elem": str(_seal_preview.get("sealed_element_name", _t("ui.talisman.elementless"))),
		}),
		16, INK_PAPER, true
	))
	vb.add_child(_make_label(
		_t("ui.talisman.modal.before_after", {
			"seasons": int(_seal_preview.get("seasons", 2)),
			"age0": ("%.2f" % float(_seal_preview.get("age_before", 0.0))),
			"age1": ("%.2f" % float(_seal_preview.get("age_after", 0.0))),
			"life": ("%.1f" % float(_seal_preview.get("lifespan_after", 0.0))),
			"s0": int(_seal_preview.get("stones_before", 0)),
			"s1": int(_seal_preview.get("stones_after", 0)),
			"ink": int(_seal_preview.get("ink", 0)),
			"stacks": Array(_seal_preview.get("materials", [])).size(),
			"vs": int(_seal_preview.get("v_struct", 0)),
			"vr": int(_seal_preview.get("v_req", 0)),
		}),
		15, INK_PAPER
	))
	vb.add_child(_make_label(
		_t("ui.talisman.modal.expected_outcome", {
			"pct": ("%.1f" % float(_seal_preview.get("success_pct", 0.0))),
			"cpb": ("%.2f" % float(_seal_preview.get("c_pb", 3.0))),
			"mpb": ("%.1f" % float(_seal_preview.get("m_pb", 45.0))),
			"xps": int(_seal_preview.get("xp_success", 0)),
			"xpf": int(_seal_preview.get("xp_fail", 0)),
		}),
		15, _good_ink(), true
	))

	# Worst risk band
	var risk_box := _make_paper_card(WARN_BG_PAPER, WARN_BORDER_PAPER)
	risk_box.add_child(_make_label(
		_t("ui.talisman.modal.worst_risk", {
			"pen": int(_seal_preview.get("exhaustion_penalty_pct", -30)),
			"succ": int(_seal_preview.get("exhaustion_success", 4)),
			"fail": int(_seal_preview.get("exhaustion_fail", 2)),
		}),
		15, AMBER_PAPER, true
	))
	vb.add_child(risk_box)

	# All 7 Stop Triggers
	vb.add_child(_make_label(_t("ui.talisman.modal.stop_triggers_title"), 15, INK_PAPER, true))
	var triggers: Array = Array(_seal_preview.get("stop_triggers", []))
	for idx in range(triggers.size()):
		vb.add_child(_make_label("%d. %s" % [idx + 1, str(triggers[idx])], 14, INK_PAPER_MUTED))

	# Pinned Footer Buttons: Cancel (default focus) + SOLE Cinnabar CommitButton
	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	btn_row.add_theme_constant_override("separation", 12)
	outer.add_child(btn_row)

	var cancel_btn := _make_button(_t("ui.talisman.cancel_esc_btn"), func(): close_confirm_seal_modal())
	cancel_btn.name = "ConfirmSealCancelBtn"
	btn_row.add_child(cancel_btn)

	var commit_btn := _make_button(_t("ui.talisman.confirm_seal_btn"), func():
		confirm_seal_open = false
		action_requested.emit("multi_begin", ["seal_phu_bao", current_seal_params()]))
	commit_btn.name = "ConfirmSealCommitBtn"
	commit_btn.theme_type_variation = &"CommitButton"
	btn_row.add_child(commit_btn)

	if is_inside_tree():
		call_deferred("_focus_modal_cancel_btn")

	return backdrop


func _focus_modal_cancel_btn() -> void:
	if not confirm_seal_open or _modal_overlay == null or not is_instance_valid(_modal_overlay):
		return
	var cbtn: Control = _modal_overlay.find_child("ConfirmSealCancelBtn", true, false) as Control
	if cbtn != null and is_instance_valid(cbtn) and cbtn.is_inside_tree():
		cbtn.grab_focus()


# ─────────────────────────────────────────────────────────────────────────────
# UI Primitives, Breakdown Formatting, & Accessibility Helpers
# ─────────────────────────────────────────────────────────────────────────────

## Formats a pure-peek `Breakdown.to_dict()` dictionary into structured lockable tooltip content
## (`{"title", "fact", "summary", "lines"}`) routed through [GameWindow.structured_breakdown_tip]
## and [LocaleFormat] (ADR-0005, ADR-0006, ADR-0013 — never a joined String or Breakdown.lines()).
static func format_breakdown_steps(bd_dict: Dictionary, title: String = "", loc_override: Loc = null) -> Dictionary:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var hdr_title: String = title if title != "" else (loc.t("ui.talisman.breakdown") if loc != null else "Breakdown")
	if bd_dict.is_empty():
		return {"title": hdr_title, "fact": "", "summary": "", "lines": []}
	var tip: Dictionary = GameWindow.structured_breakdown_tip(hdr_title, bd_dict, "", loc)
	tip["breakdown"] = bd_dict
	return tip


func _build_item_tile(icon_path: String, item_name: String, rarity: int) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(56, 56)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.clip_contents = true

	var st: Dictionary = LinkStyle.style_of("item", str(clampi(rarity, 1, 6)), "wood")
	var border_col: Color = st.get("colour", Color("#C9A25A")) if st.get("colour", null) is Color else Color("#C9A25A")
	var sb := StyleBoxFlat.new()
	sb.bg_color = TILE_GROUND
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", sb)

	if icon_path != "" and ResourceLoader.exists(icon_path):
		var tr_node := TextureRect.new()
		tr_node.texture = load(icon_path) as Texture2D
		tr_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr_node.custom_minimum_size = Vector2(48, 48)
		frame.add_child(tr_node)
		TooltipLayer.set_tip(frame, item_name)
	else:
		var ph := Control.new()
		ph.custom_minimum_size = Vector2(48, 48)
		ph.clip_contents = true
		var stripes := TextureRect.new()
		stripes.texture = PlaceholderArt.texture()
		stripes.stretch_mode = TextureRect.STRETCH_TILE
		stripes.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stripes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stripes.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ph.add_child(stripes)
		var ph_lbl := Label.new()
		ph_lbl.name = "PlaceholderLabel"
		ph_lbl.text = "PLACEHOLDER"
		ph_lbl.clip_text = true
		ph_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ph_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ph_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ph_lbl.add_theme_font_size_override("font_size", 9)
		ph_lbl.add_theme_color_override("font_color", PlaceholderArt.MAGENTA)
		ph_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ph.add_child(ph_lbl)
		TooltipLayer.set_tip(ph, _t("ui.talisman.placeholder_missing_icon", {"name": item_name}))
		ph.set_meta("placeholder", true)
		frame.add_child(ph)
		frame.set_meta("placeholder", true)

	return frame


func _build_element_chip(elem: String) -> PanelContainer:
	var meta: Dictionary = Dictionary(RosewoodTheme.ELEMENT_HUES.get(elem, {}))
	var col: Color = Color("#FFFFFF")
	if colourblind and RosewoodTheme.ELEMENT_HUES_CB_RED_GREEN.has(elem):
		col = RosewoodTheme.ELEMENT_HUES_CB_RED_GREEN[elem] as Color
	elif meta.get("color", null) is Color:
		col = meta["color"] as Color
	var lbl_s: String = str(meta.get("label", elem.capitalize()))
	var glyph: String = str(meta.get("glyph", ""))

	var chip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = RosewoodTheme.ELEMENT_CHIP_BG
	sb.border_color = col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(4)
	chip.add_theme_stylebox_override("panel", sb)

	var l := Label.new()
	l.text = ("%s %s" % [glyph, lbl_s]).strip_edges()
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", col)
	chip.add_child(l)
	TooltipLayer.set_tip(chip, _t("ui.talisman.element_tip", {"elem": lbl_s}))
	return chip


func _make_wood_bar() -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#2A1A12")
	sb.border_color = Color("#7A5C38")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(8)
	pnl.add_theme_stylebox_override("panel", sb)
	return pnl


func _make_inline_label(text_val: String, font_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text_val
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.add_theme_font_size_override("font_size", maxi(14, font_px))
	l.add_theme_color_override("font_color", color)
	return l


func _make_paper_card(bg: Color, border: Color) -> PanelContainer:
	var pnl := PanelContainer.new()
	pnl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(10)
	pnl.add_theme_stylebox_override("panel", sb)
	return pnl


func _make_wood_chip(text_val: String, color: Color) -> PanelContainer:
	var pnl := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#1F130D")
	sb.border_color = Color("#7A5C38")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(6)
	pnl.add_theme_stylebox_override("panel", sb)
	var l := _make_label(text_val, 14, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	pnl.add_child(l)
	return pnl


func _make_label(text_val: String, font_px: int, color: Color, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text_val
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", maxi(14, font_px))
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 4)
	if bold:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	return l


func _make_button(label_text: String, on_click: Callable) -> Button:
	var b := Button.new()
	b.text = label_text
	b.custom_minimum_size = Vector2(36, 36)
	b.add_theme_font_size_override("font_size", 16)
	b.accessibility_name = label_text
	b.pressed.connect(on_click)
	return b


func _good_ink() -> Color:
	return RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER


func _bad_ink() -> Color:
	return RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_BAD_PAPER


func _rarity_paper_color(rarity: int) -> Color:
	var st: Dictionary = LinkStyle.style_of("item", str(clampi(rarity, 1, 6)), "paper")
	if st.get("colour", null) is Color and not colourblind:
		return st["colour"] as Color
	return RosewoodTheme.rarity_color_paper(clampi(rarity - 1, 0, 5), colourblind)


func _back_label() -> String:
	match return_to:
		"abode":
			return _t("ui.talisman.back_abode")
		"inventory":
			return _t("ui.talisman.back_inventory")
	return _t("ui.talisman.back_map")


func _look_only_reason() -> String:
	var blk: Dictionary = Dictionary(view.get("blocker", {}))
	var r: String = str(blk.get("reason", ""))
	return r if r != "" else _t("ui.talisman.pending_decision_first")


func _find_template(tid: String) -> Dictionary:
	for raw_t in Array(view.get("templates", [])):
		if raw_t is Dictionary and str((raw_t as Dictionary).get("id", "")) == tid:
			return raw_t as Dictionary
	return {}


func _find_pattern(pid: String) -> Dictionary:
	for raw_p in Array(Dictionary(view.get("patterns", {})).get("entries", [])):
		if raw_p is Dictionary and str((raw_p as Dictionary).get("id", "")) == pid:
			return raw_p as Dictionary
	return {}


func _find_material(iid: String) -> Dictionary:
	for raw_m in Array(view.get("materials", [])):
		if raw_m is Dictionary and str((raw_m as Dictionary).get("id", "")) == iid:
			return raw_m as Dictionary
	return {}


func _rebuild_lists_only() -> void:
	if _t3_col == null:
		return
	for ch in _t3_col.get_children():
		_t3_col.remove_child(ch)
		ch.queue_free()
	match tab_idx:
		TAB_DRAW:
			_populate_tab1_left()
		TAB_PATTERNS:
			_populate_tab2_left()
		TAB_SEAL:
			_populate_tab3_left()


func _cycle_tier() -> void:
	if tab_idx == TAB_SEAL:
		var max_s: int = clampi(int(view.get("realm_index", 2)), 2, maxi(2, _max_tier()))
		var next_s: int = selected_seal_tier + 1
		if next_s > max_s:
			next_s = 2
		select_tier(next_s)
	elif tab_idx == TAB_DRAW:
		var tpl: Dictionary = _find_template(selected_template_id)
		if str(tpl.get("tier_mode", "scaled")) != "fixed":
			var max_t: int = mini(_max_tier(), int(view.get("realm_index", 0)))
			var next_t: int = (selected_tier + 1) % (max_t + 1)
			select_tier(next_t)


func _cycle_zone_focus(delta: int) -> void:
	if _zone_stops.is_empty():
		return
	var cur: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var idx: int = _zone_stops.find(cur)
	var next_i: int = (idx + delta + _zone_stops.size()) % _zone_stops.size()
	var target: Control = _zone_stops[next_i] as Control
	if target != null and is_instance_valid(target):
		target.grab_focus()


func _trap_modal_tab(reverse: bool) -> void:
	if _modal_overlay == null:
		return
	var cbtn: Control = _modal_overlay.find_child("ConfirmSealCancelBtn", true, false) as Control
	var okbtn: Control = _modal_overlay.find_child("ConfirmSealCommitBtn", true, false) as Control
	var pair: Array[Control] = []
	if cbtn != null:
		pair.append(cbtn)
	if okbtn != null:
		pair.append(okbtn)
	if pair.is_empty():
		return
	var cur: Control = get_viewport().gui_get_focus_owner()
	var i: int = pair.find(cur)
	var next_i: int = (i + (-1 if reverse else 1) + pair.size()) % pair.size()
	pair[next_i].grab_focus()


func _announce_polite(msg: String) -> void:
	_live_polite.text = msg


func _announce_assertive(msg: String) -> void:
	_live_assertive.text = msg


func _clear_refusal() -> void:
	_refusal_text = ""
	if _refusal_strip != null and is_instance_valid(_refusal_strip):
		_refusal_strip.visible = false
	if _refusal_label != null and is_instance_valid(_refusal_label):
		_refusal_label.text = ""


func _clear_toast() -> void:
	_toast_text = ""
	if _toast_strip != null and is_instance_valid(_toast_strip):
		_toast_strip.visible = false
	if _toast_label != null and is_instance_valid(_toast_label):
		_toast_label.text = ""


func _on_joy_connection_changed(_device: int, connected: bool) -> void:
	if not connected and visible:
		show_toast(_t("ui.talisman.toast_gamepad_disconnected"))


func _play_enter_motion() -> void:
	var dur: float = motion_duration(MOTION_ENTER_SEC)
	_record_motion("screen_enter", MOTION_ENTER_SEC, dur)
	if dur <= 0.0 or not is_inside_tree():
		_workbench_root.modulate.a = 1.0
		return
	_workbench_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_workbench_root, "modulate:a", 1.0, dur)
	_active_tweens.append(tw)


func _record_motion(transition_name: String, requested_sec: float, applied_sec: float, flashes_per_sec: float = 0.0) -> void:
	last_motion_log.append({
		"name": transition_name,
		"reduced_motion": is_reduced_motion(),
		"requested_ms": requested_sec * 1000.0,
		"applied_ms": applied_sec * 1000.0,
		"flashes_per_sec": flashes_per_sec,
	})


func _kill_tweens() -> void:
	for tw in _active_tweens:
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
	_active_tweens.clear()


func _fallback_draw_preview() -> Dictionary:
	return {
		"ok": false,
		"code": "no_preview_reader",
		"reason": _t("ui.talisman.no_preview_reader"),
		"template_id": selected_template_id,
		"tier": selected_tier,
		"success_pct": 0.0,
		"ink": 0,
		"materials": [],
		"catalyst": {},
		"warnings": [],
	}


func _fallback_seal_preview() -> Dictionary:
	return {
		"ok": false,
		"code": "no_preview_reader",
		"reason": _t("ui.talisman.no_seal_preview_reader"),
		"unlocked": int(view.get("realm_index", 0)) >= 2,
		"gates": {},
		"whitelisted_arts": [],
		"excluded_arts": [],
		"gap_risk_table": [],
		"stop_triggers": [],
	}


# ─────────────────────────────────────────────────────────────────────────────
# Deterministic Fixture Snapshot for Dual-Resolution Screenshots (--shots)
# ─────────────────────────────────────────────────────────────────────────────

## Builds a realistic display-only snapshot for screenshot capture (`talisman_tab1`, `talisman_tab3`, `talisman_confirm_seal`).
static func sample_view(variant: String = "default") -> Dictionary:
	var templates := [
		{
			"id": "hoa_cau", "name": "Hỏa Cầu Phù", "name_en": "Fireball Talisman",
			"category": "slotted_combat", "use": "combat_art", "element": "hoa", "element_name": "Hỏa",
			"tier_mode": "scaled", "fixed_tier": -1, "min_level": 0, "requires_pattern": false,
			"pattern_known": true, "owned_total": 12, "default_tier": 1, "max_tier": 2,
			"unlocked": true, "lock_reason": "", "icon_path": "res://assets/icons/items/talisman_hoa_cau.png",
			"desc": "Slotted Fireball Talisman: launches a 0-spiritual-power Fire hit scaled on tier anchor.",
		},
		{
			"id": "kim_cuong", "name": "Kim Cương Phù", "name_en": "Diamond-Body Talisman",
			"category": "slotted_combat", "use": "combat_art", "element": "", "element_name": "Elementless",
			"tier_mode": "scaled", "fixed_tier": -1, "min_level": 0, "requires_pattern": false,
			"pattern_known": true, "owned_total": 6, "default_tier": 1, "max_tier": 2,
			"unlocked": true, "lock_reason": "", "icon_path": "res://assets/icons/items/talisman_kim_cuong.png",
			"desc": "Slotted Diamond-Body Talisman: casts a 0-spiritual-power tier-anchored shield ward.",
		},
		{
			"id": "liet_hoa_phu", "name": "Liệt Hỏa Chuẩn Bị Phù", "name_en": "Raging Flame Prep",
			"category": "fight_prep", "use": "prep_offense", "element": "hoa", "element_name": "Hỏa",
			"tier_mode": "scaled", "fixed_tier": -1, "min_level": 0, "requires_pattern": false,
			"pattern_known": true, "owned_total": 3, "default_tier": 1, "max_tier": 2,
			"unlocked": true, "lock_reason": "", "icon_path": "res://assets/icons/items/talisman_liet_hoa_phu.png",
			"desc": "Opt-in Fight-Start Offense Prep: grants L4 damage bonus to Fire attacks.",
		},
		{
			"id": "than_hanh", "name": "Thần Hành Phù", "name_en": "Swift-Step Talisman",
			"category": "world_utility", "use": "evade", "element": "", "element_name": "Elementless",
			"tier_mode": "fixed", "fixed_tier": 1, "min_level": 1, "requires_pattern": false,
			"pattern_known": true, "owned_total": 4, "default_tier": 1, "max_tier": 1,
			"unlocked": true, "lock_reason": "", "icon_path": "res://assets/icons/items/talisman_than_hanh.png",
			"desc": "Dual-use Swift-Step Talisman: +20 Flee on event checks or slotted 0-Qi combat escape.",
		},
		{
			"id": "pha_canh", "name": "Phá Cảnh Phù", "name_en": "Realm-Breaking Talisman",
			"category": "breakthrough", "use": "breakthrough", "element": "", "element_name": "Elementless",
			"tier_mode": "fixed", "fixed_tier": 2, "min_level": 4, "requires_pattern": false,
			"pattern_known": true, "owned_total": 1, "default_tier": 2, "max_tier": 2,
			"unlocked": true, "lock_reason": "", "icon_path": "res://assets/icons/items/talisman_pha_canh.png",
			"desc": "Realm-Breaking Talisman: +5 pp on a pill breakthrough attempt (1 per realm step).",
		},
	]
	var hints := [
		{"id": "yeu_dan", "name": "Yêu Đan", "rarity": 2, "element": "", "element_name": "Elementless", "base_value": 40, "owned_qty": 3, "sourcing_hint": "Demon-beast hunts and regional markets."},
		{"id": "han_ngoc", "name": "Hàn Ngọc", "rarity": 2, "element": "thuy", "element_name": "Thủy", "base_value": 35, "owned_qty": 2, "sourcing_hint": "Cold mountain veins and northern markets."},
		{"id": "xich_dong", "name": "Xích Đồng", "rarity": 2, "element": "hoa", "element_name": "Hỏa", "base_value": 30, "owned_qty": 4, "sourcing_hint": "Volcanic foothills and highland mines."},
		{"id": "linh_moc_tam", "name": "Linh Mộc Tâm", "rarity": 3, "element": "moc", "element_name": "Mộc", "base_value": 50, "owned_qty": 2, "sourcing_hint": "Ancient spirit forests and major cities."},
		{"id": "huyen_hoang_thach", "name": "Huyền Hoàng Thạch", "rarity": 3, "element": "tho", "element_name": "Thổ", "base_value": 60, "owned_qty": 1, "sourcing_hint": "Deep earth quarries and sect markets."},
		{"id": "dia_hoa_tinh", "name": "Địa Hỏa Tinh", "rarity": 3, "element": "hoa", "element_name": "Hỏa", "base_value": 80, "owned_qty": 2, "sourcing_hint": "Lava vents and specialty trade routes."},
		{"id": "loi_kich_moc", "name": "Lôi Kích Mộc", "rarity": 4, "element": "moc", "element_name": "Mộc", "base_value": 120, "owned_qty": 0, "sourcing_hint": "Storm peaks and auctions (excluded from 6,000 LT shelves)."},
		{"id": "tu_kim_sa", "name": "Tử Kim Sa", "rarity": 4, "element": "kim", "element_name": "Kim", "base_value": 180, "owned_qty": 0, "sourcing_hint": "Desert ore veins and auctions (excluded from 6,000 LT shelves)."},
	]
	var fx_preview := {
		"ok": true, "code": "", "reason": "", "template_id": "hoa_cau", "template_name": "Hỏa Cầu Phù",
		"tier": 1, "min_rarity": 2, "element": "hoa", "element_name": "Hỏa", "requires_catalyst": true,
		"smart_default_used": true, "success_pct": 78.4, "p_draw": 0.784,
		"success_breakdown": {
			"total": 78.4,
			"steps": [
				{"op": "base", "label": "Way of Talismans L5 + Soul + Water", "value": 66.4},
				{"op": "add", "label": "Home Spirit-Brush Altar L3", "value": 12.0},
			],
		},
		"ink": 34, "ink_fail_refund": 17,
		"ink_breakdown": {"total": 34.0, "steps": [{"op": "base", "label": "Base Ink", "value": 42.0}, {"op": "add", "label": "Altar + Water discount", "value": -8.0}]},
		"stones_before": 1480, "stones_after": 1446,
		"materials": [{"id": "m_yd", "name": "Yêu Đan", "qty": 2, "value": 80}],
		"catalyst": {"id": "m_xd", "name": "Xích Đồng", "qty": 1, "value": 30},
		"v_struct": 80, "v_req": 55, "v_cat": 30, "v_cat_req": 11, "surplus_lt": 25,
		"origin_split_warn": true, "r4_shelf_cap_warn": false, "focus_low_warn": false, "focus_yield_pct": 100,
		"yield_base": 6, "allow_bonus_yield": true, "expected_yield": 7.38,
		"xp_success": 50, "xp_fail": 25,
		"payload_summary": "0-Qi Fire Strike (c=2.6, T1 anchor, 3.0s CD)",
		"warnings": [],
	}
	var fx_seal := {
		"ok": true, "code": "", "reason": "", "unlocked": variant != "locked_tab3",
		"gates": {"realm_ok": variant != "locked_tab3", "skill_ok": true, "skill_required": 5, "skill_current": 5, "pattern_any_ok": true},
		"tier": 2, "min_rarity": 3, "sealed_art_id": "fire_bolt", "sealed_art_name": "Crimson Lotus Flame",
		"sealed_element": "hoa", "sealed_element_name": "Hỏa", "seasons": 2, "ink": 420,
		"v_req": 1200, "v_struct": 1200, "v_cat": 240, "v_cat_req": 240, "surplus_lt": 0,
		"materials": [{"id": "m_dht", "name": "Địa Hỏa Tinh", "qty": 15, "value": 1200}],
		"catalyst": {"id": "m_dht_c", "name": "Địa Hỏa Tinh", "qty": 3, "value": 240},
		"smart_default_used": true, "origin_split_warn": false, "r4_shelf_cap_warn": false,
		"focus_low_warn": false, "focus_yield_pct": 100,
		"success_pct": 64.5, "success_breakdown": {"total": 64.5, "steps": [{"op": "base", "label": "Phù Đạo L5 + Altar L3", "value": 64.5}]},
		"c_pb": 3.55, "m_pb": 51.8, "sealed_l4_pts": 15, "charges": 3, "uses_per_fight": 1,
		"xp_success": 150, "xp_fail": 75, "exhaustion_success": 4, "exhaustion_fail": 2, "exhaustion_penalty_pct": -30,
		"stones_before": 1480, "stones_after": 1060, "age_before": 42.0, "age_after": 42.5, "lifespan_after": 240.0, "ends_year": 43,
		"gap_risk_table": [
			{"gap": 0, "wielder_realm_name": "Core Formation", "windup_s": 0.0, "qi_share_pct": 0.0, "blood_ratio_pct": 50.0},
			{"gap": 1, "wielder_realm_name": "Foundation Establishment", "windup_s": 1.25, "qi_share_pct": 8.0, "blood_ratio_pct": 50.0},
			{"gap": 2, "wielder_realm_name": "Qi Refining", "windup_s": 2.00, "qi_share_pct": 16.0, "blood_ratio_pct": 50.0},
		],
		"stop_triggers": [
			"Player Stop latched on Map Z5 (Esc / B)",
			"Blocking world event or decision card requires attention",
			"Lifespan danger or aging threshold reached mid-sealing",
			"Hostile ambush, duel, or severe injury interrupts the workshop",
			"Workshop venue becomes unavailable or abandoned",
			"Escrow integrity or solvency broken before completion",
			"Character death ends the sealing job immediately",
		],
		"whitelisted_arts": [
			{"id": "fire_bolt", "name": "Crimson Lotus Flame", "element": "hoa", "element_name": "Hỏa", "c_art": 3.0, "c_pb": 3.55, "technique_name": "Blazing Lotus Scripture"},
		],
		"excluded_arts": [
			{"id": "spirit_ward", "name": "Jade Aegis Ward", "reason": "ward arts cannot be sealed into a Phù Bảo"},
		],
	}
	var deeplink: String = "tab:0|return:map"
	if variant == "tab2":
		deeplink = "tab:1|return:map"
	elif variant == "tab3" or variant == "locked_tab3":
		deeplink = "tab:2|return:map"
	elif variant == "confirm_seal":
		deeplink = "tab:2|return:map|modal:confirm_seal"
	return {
		"_deeplink": deeplink,
		"_fixture_preview": fx_preview,
		"_fixture_seal_preview": fx_seal,
		"venue": {
			"kind": "altar",
			"label": "Home Spirit-Brush Altar L3 (+12% success, -9% ink)",
			"non_stacking_note": "Home Altar and Sect Hall do not stack; using stronger Home Altar.",
		},
		"skill": {"id": "phu_luc", "level": 5, "max_level": 9, "xp": 45, "next_xp": 100},
		"stats": {"than_hon": 68.0, "thuy_purity": 62.0, "khi_van": 55.0, "talisman_power_pct": 12.0, "has_calligrapher": true},
		"exhaustion_seasons": 0,
		"exhaustion_penalty_pct": -30,
		"focus_yield_share": 1.0,
		"focus_yield_pct": 100,
		"focus_low": false,
		"stones": 1480,
		"realm_index": 1 if variant == "locked_tab3" else 2,
		"realm_name": "Foundation Establishment" if variant == "locked_tab3" else "Core Formation",
		"age": 42.0,
		"lifespan": 240.0,
		"year": 42,
		"blocker": {"kind": "none", "reason": ""},
		"look_only": false,
		"sealing_job": null,
		"templates": templates,
		"patterns": {
			"known_count": 2,
			"total_count": 4,
			"entries": [
				{"id": "suc_dia", "name": "Súc Địa Phù Pattern", "kind": "slip", "target_id": "suc_dia", "tier": 2, "rarity": 3, "status": "in_bag", "item_id": "pat_sd", "qty": 1, "desc": "Unlocks Earth-Shrinking Talisman.", "sourcing_hint": "Sect pavilions and ruin vaults."},
				{"id": "phu_bao_t2", "name": "Talisman Treasure Seal Pattern — Core Formation (T2)", "kind": "phu_bao", "target_id": "phu_bao_t2", "tier": 2, "rarity": 4, "status": "known", "item_id": "", "qty": 0, "desc": "Unlocks Tier 2 Talisman Treasure sealing.", "sourcing_hint": "Sect Talisman Hall vaults."},
				{"id": "phu_bao_t3", "name": "Talisman Treasure Seal Pattern — Nascent Soul (T3)", "kind": "phu_bao", "target_id": "phu_bao_t3", "tier": 3, "rarity": 5, "status": "known", "item_id": "", "qty": 0, "desc": "Unlocks Tier 3 Talisman Treasure sealing.", "sourcing_hint": "Grand auctions."},
				{"id": "phu_bao_t4", "name": "Talisman Treasure Seal Pattern — Deity Transformation (T4)", "kind": "phu_bao", "target_id": "phu_bao_t4", "tier": 4, "rarity": 6, "status": "codex_only", "item_id": "", "qty": 0, "desc": "Unlocks Tier 4 Talisman Treasure sealing.", "sourcing_hint": "Deity Transformation ruins."},
			],
		},
		"materials": [
			{"id": "m_yd", "template": "yeu_dan", "name": "Yêu Đan", "kind": "material", "element": "", "rarity": 2, "base_value": 40, "qty": 3, "is_forbidden": false},
			{"id": "m_xd", "template": "xich_dong", "name": "Xích Đồng", "kind": "material", "element": "hoa", "rarity": 2, "base_value": 30, "qty": 4, "is_forbidden": false},
			{"id": "m_ore", "template": "linh_thach_khoang", "name": "Linh Thạch Khoáng", "kind": "material", "element": "", "rarity": 1, "base_value": 8, "qty": 5, "is_forbidden": true},
		],
		"pouch": {
			"slotted_combat": [
				{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "tier": 1, "owned_qty": 12, "uses_per_fight": 3},
				{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 1, "owned_qty": 6, "uses_per_fight": 3},
			],
			"slot_cap": 3,
			"fight_stock_cap": 3,
			"slotted_phu_bao": {},
			"held_prep": [{"template": "liet_hoa_phu", "name": "Liệt Hỏa Chuẩn Bị Phù", "tier": 1, "qty": 3}],
			"held_utilities": [{"template": "than_hanh", "name": "Thần Hành Phù", "qty": 4}],
		},
		"material_hints": hints,
	}
