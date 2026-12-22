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

## Verified painted talisman & workshop art paths (R-2 / R-4 — zero flat sym_* stickers).
const _ICON_TALISMAN_DRAW := "res://assets/icons/items/talisman_hoa_cau.png"
const _ICON_TALISMAN_PREP := "res://assets/icons/items/talisman_liet_hoa_phu.png"
const _ICON_TALISMAN_UTILITY := "res://assets/icons/items/talisman_than_hanh.png"
const _ICON_TALISMAN_PATTERN := "res://assets/icons/items/talisman_pha_canh.png"
const _ICON_PHU_BAO := "res://assets/icons/items/talisman_phu_bao.png"
const _ICON_DIAGRAM_MANUAL := "res://assets/icons/items/diagram_manual.png"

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
var manual_materials: Dictionary = {}  # item_id -> qty: int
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
var _had_sealing_job: bool = false

# Persistent shell nodes.
var _workbench_root: Control = null
var _t1_header: PanelContainer = null
var _t2_strip: VBoxContainer = null
var _t3_col: VBoxContainer = null
var _t4_col: VBoxContainer = null
var _t5_footer: PanelContainer = null
var _compact_scroll: ScrollContainer = null
var _right_scroll: ScrollContainer = null
var _modal_overlay: Control = null
var _search_edit: LineEdit = null
var _refusal_strip: PanelContainer = null
var _refusal_label: Label = null
var _toast_strip: PanelContainer = null
var _toast_label: Label = null
var _live_polite: Label = null
var _live_assertive: Label = null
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
	_UI.ctl(_workbench_root, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	add_child(_workbench_root)
	_live_polite = _UI.make_live_label(_workbench_root, "AccessKitPolite", AccessibilityServer.LIVE_POLITE)
	_live_assertive = _UI.make_live_label(_workbench_root, "AccessKitAssertive", AccessibilityServer.LIVE_ASSERTIVE)
	_refusal_timer = _UI.make_timer(self, 2.0, _clear_refusal)
	_toast_timer = _UI.make_timer(self, 3.0, _clear_toast)


func _ready() -> void:
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)
	_kill_tweens()
	NonCombatVfxFx.cleanup_vfx_in(self)


## Clears cross-session talisman workbench widgets, timers, tweens, modal overlay, and selection state on Load / New Game.
func reset_session() -> void:
	if _refusal_timer != null and is_instance_valid(_refusal_timer):
		_refusal_timer.stop()
	if _toast_timer != null and is_instance_valid(_toast_timer):
		_toast_timer.stop()
	_kill_tweens()
	NonCombatVfxFx.cleanup_vfx_in(self)
	_had_sealing_job = false
	if _modal_overlay != null and is_instance_valid(_modal_overlay):
		if _modal_overlay.get_parent() != null:
			_modal_overlay.get_parent().remove_child(_modal_overlay)
		_modal_overlay.queue_free()
	_modal_overlay = null
	if _workbench_root != null and is_instance_valid(_workbench_root):
		_UI.clear(_workbench_root, [_live_polite, _live_assertive])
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
	_compact_scroll = null
	_right_scroll = null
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


## Painted crest icon ID for FullScreenHost title bar (painted talisman art, zero flat orange sym_talisman sticker).
func window_icon_id() -> String:
	return "item:talisman_hoa_cau"


## Localized title for the Talismans crafting and Phù Bảo sealing screen.
func window_title(_v: Dictionary) -> String:
	return _t("ui.talisman.screen_title")


func _t_or(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null and l.has_key(key):
		return l.t(key, params)
	var out: String = fallback
	for k in params:
		out = out.replace("{%s}" % str(k), str(params[k]))
	return out


func _category_chip_label(cid: String) -> String:
	match cid:
		"all":
			return _t("ui.talisman.chip.all")
		"slotted_combat":
			return _t("ui.talisman.chip.slotted_combat")
		"fight_prep":
			return _t("ui.talisman.chip.fight_prep")
		"world_utility":
			return _t("ui.talisman.chip.world_utility")
	return cid


func _pattern_chip_label(pid: String) -> String:
	match pid:
		"all":
			return _t("ui.talisman.chip.all")
		"known":
			return _t("ui.talisman.chip.known")
		"in_bag":
			return _t("ui.talisman.chip.in_bag")
		"codex_only":
			return _t("ui.talisman.chip.codex_only")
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
	return _UI.is_reduced_motion(reduced_motion, os_reduce_animation_probe)


## Central motion duration resolver (returns 0.0 under Reduced Motion).
func motion_duration(normal_sec: float) -> float:
	return 0.0 if is_reduced_motion() else maxf(0.0, normal_sec)


## Applies accessibility settings from [PlayerSettings].
func apply_player_settings(settings: PlayerSettings) -> void:
	if settings == null:
		return
	reduced_motion = bool(settings.value("reduced_motion"))
	var cb: bool = str(settings.value("colourblind")) == "red_green"
	var changed: bool = cb != colourblind
	colourblind = cb
	if changed and not view.is_empty():
		_build()


## Sets accessibility flags directly (used by tests).
func set_accessibility(rm: bool, cb: bool) -> void:
	reduced_motion = rm
	var changed: bool = cb != colourblind
	colourblind = cb
	if changed and not view.is_empty():
		_build()


## Marks a background action busy or idle.
func set_busy(on: bool) -> void:
	_busy_job = on
	if not view.is_empty():
		_build()


## Fires a non-blocking additive cinnabar-gold brush-seal flash burst over the Talisman Workshop
## on talisman inscription or Phù Bảo sealing completion.
func play_talisman_ritual_vfx(is_sealing: bool = false) -> Control:
	var rm: bool = is_reduced_motion()
	if is_sealing:
		return NonCombatVfxFx.play_radial_celebration(
			self,
			Vector2(0.5, 0.42),
			Color(0.94, 0.68, 0.24, 1.0),
			NonCombatVfxFx.TEX_TALISMAN_DETONATE,
			rm,
			"NonCombatVfxTalismanSeal",
			true
		)
	return NonCombatVfxFx.play_radial_celebration(
		self,
		Vector2(0.5, 0.44),
		Color(0.88, 0.30, 0.22, 1.0),
		NonCombatVfxFx.TEX_CINNABAR_SEAL,
		rm,
		"NonCombatVfxTalismanDraw"
	)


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
	if (
		_refusal_strip != null
		and is_instance_valid(_refusal_strip)
		and _refusal_label != null
		and is_instance_valid(_refusal_label)
	):
		_refusal_label.text = _strip_ascii_prefix(_refusal_text) if _refusal_text != "" else ""
		_refusal_strip.visible = _refusal_text != ""
	elif not view.is_empty():
		_build()


## Displays a transient toast notification (e.g., gamepad disconnect).
func show_toast(msg: String) -> void:
	_toast_text = msg
	_announce_polite(msg)
	if _toast_timer != null and is_inside_tree():
		_toast_timer.start(3.0)
	if (
		_toast_strip != null
		and is_instance_valid(_toast_strip)
		and _toast_label != null
		and is_instance_valid(_toast_label)
	):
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
	var has_sealing_now: bool = v.get("sealing_job", null) is Dictionary
	var sealing_completed: bool = (_had_sealing_job and not has_sealing_now and not bool(v.get("sealing_cancelled", false))) or bool(v.get("sealing_completed", false))
	var draw_completed: bool = bool(v.get("talisman_completed", false))
	_had_sealing_job = has_sealing_now
	super.show_view(v, "", is_locked)
	_play_enter_motion()
	if sealing_completed:
		play_talisman_ritual_vfx(true)
	elif draw_completed:
		play_talisman_ritual_vfx(false)
	_last_open_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	var tab_names := [_t("ui.talisman.tab_draw"), _t("ui.talisman.tab_patterns"), _t("ui.talisman.tab_seal")]
	_announce_polite(
		_t(
			"ui.talisman.announce.opened",
			{
				"title": _t("ui.talisman.screen_title"),
				"tab": tab_names[clampi(tab_idx, 0, 2)],
				"focus": int(v.get("focus_yield_pct", 100))
			}
		)
	)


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
## Re-selecting the already-active template is a no-op so manual material and catalyst picks stay intact.
func select_template(template_id: String) -> void:
	if template_id == selected_template_id:
		_relatch_button("SelectTemplate_%s" % template_id)
		return
	selected_template_id = template_id
	var tpl: Dictionary = _find_template(template_id)
	if not tpl.is_empty():
		selected_tier = (
			int(tpl.get("fixed_tier", 0))
			if str(tpl.get("tier_mode", "scaled")) == "fixed"
			else clampi(selected_tier, 0, mini(_max_tier(), int(view.get("realm_index", 0))))
		)
	manual_materials.clear()
	manual_catalyst_id = ""
	_refresh_previews()
	_build()


## Opens [param template_id] in the Draw tab and reveals the Draw preview without wiping manual
## material choices when [param template_id] is already the active template.
func _open_template_in_draw(template_id: String) -> void:
	var changed: bool = template_id != "" and template_id != selected_template_id
	if changed:
		selected_template_id = template_id
		var tpl: Dictionary = _find_template(template_id)
		if not tpl.is_empty():
			selected_tier = (
				int(tpl.get("fixed_tier", 0))
				if str(tpl.get("tier_mode", "scaled")) == "fixed"
				else clampi(selected_tier, 0, mini(_max_tier(), int(view.get("realm_index", 0))))
			)
		manual_materials.clear()
		manual_catalyst_id = ""
	if tab_idx != TAB_DRAW:
		select_tab(TAB_DRAW)
	elif changed:
		_refresh_previews()
		_build()
	_reveal_draw_preview()


func _reveal_draw_preview() -> void:
	if not is_inside_tree():
		return
	call_deferred("_scroll_to_draw_preview")


func _scroll_to_draw_preview() -> void:
	if not is_inside_tree() or tab_idx != TAB_DRAW:
		return
	if _compact_scroll != null and is_instance_valid(_compact_scroll) and _t4_col != null and is_instance_valid(_t4_col):
		var target_card: Control = _t4_col.find_child("SelectedTemplateCard", true, false) as Control
		if target_card == null:
			target_card = _t4_col
		if target_card != null and is_instance_valid(target_card):
			_compact_scroll.ensure_control_visible(target_card)
			var scroll_y: int = maxi(0, int(_t4_col.position.y))
			if scroll_y > 0:
				_compact_scroll.scroll_vertical = scroll_y
	elif _right_scroll != null and is_instance_valid(_right_scroll):
		_right_scroll.scroll_vertical = 0


## Selects a crafting tier (Tab 1: 0..max_tier, Tab 3: 2..max_tier) and refreshes preview.
## Re-clicking the already-active effective tier re-latches the toggle without clearing manual picks.
func select_tier(t: int) -> void:
	var max_t: int = _max_tier()
	if tab_idx == TAB_SEAL:
		var next_seal: int = clampi(t, 2, maxi(2, max_t))
		if next_seal == selected_seal_tier:
			_relatch_button("SealTierBtn_%d" % selected_seal_tier)
			return
		selected_seal_tier = next_seal
	else:
		var next_tier: int = clampi(t, 0, max_t)
		if next_tier == selected_tier:
			_relatch_button("TierBtn_%d" % selected_tier)
			return
		selected_tier = next_tier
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
	var params: Dictionary = {"template_id": selected_template_id, "tier": selected_tier}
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


## Returns the sealing parameters dictionary for GameSession.multi_begin("seal_phu_bao", params),
## including explicit `action_id` and `seasons` preflight metadata (`T1-05`) so MapScreen's
## preflight guard always catches multi-season sealing with the true season horizon.
func current_seal_params() -> Dictionary:
	var seal_seasons: int = maxi(1, int(_seal_preview.get("seasons", maxi(2, selected_seal_tier))))
	var params: Dictionary = {
		"tier": selected_seal_tier,
		"art_id": selected_art_id,
		"action_id": "seal_phu_bao",
		"seasons": seal_seasons,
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


func _is_confirm_seal_modal_active() -> bool:
	return (
		confirm_seal_open
		and (_modal_overlay == null or (is_instance_valid(_modal_overlay) and _modal_overlay.visible))
	)


func _handle_confirm_seal_modal_input(event: InputEvent) -> void:
	if event is InputEventAction and (event as InputEventAction).pressed:
		var act_name: StringName = (event as InputEventAction).action
		if act_name == &"ui_cancel":
			handle_escape(null)
			get_viewport().set_input_as_handled()
			return
		if act_name == &"ui_focus_next" or act_name == &"ui_focus_prev":
			_trap_modal_tab(act_name == &"ui_focus_prev")
			get_viewport().set_input_as_handled()
			return
		if act_name == &"ui_page_up" or act_name == &"ui_page_down":
			get_viewport().set_input_as_handled()
			return
	if (
		(InputMap.has_action(&"ui_page_up") and event.is_action_pressed(&"ui_page_up"))
		or (InputMap.has_action(&"ui_page_down") and event.is_action_pressed(&"ui_page_down"))
	):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and (event as InputEventKey).pressed:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE:
			if not ke.echo:
				handle_escape(null)
			get_viewport().set_input_as_handled()
			return
		if ke.keycode == KEY_TAB:
			if not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed:
				_trap_modal_tab(ke.shift_pressed)
			get_viewport().set_input_as_handled()
			return
		if (
			ke.keycode in [KEY_F6, KEY_F2, KEY_Q, KEY_PAGEUP, KEY_PAGEDOWN]
			or (ke.ctrl_pressed and ke.keycode == KEY_F)
		):
			get_viewport().set_input_as_handled()
			return
		if InputMap.has_action(&"ui_focus_prev") and event.is_action_pressed(&"ui_focus_prev"):
			_trap_modal_tab(true)
			get_viewport().set_input_as_handled()
			return
		if InputMap.has_action(&"ui_focus_next") and event.is_action_pressed(&"ui_focus_next"):
			_trap_modal_tab(false)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		var jb := event as InputEventJoypadButton
		match jb.button_index:
			JOY_BUTTON_B:
				handle_escape(null)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_Y, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_X, JOY_BUTTON_BACK, JOY_BUTTON_START:
				get_viewport().set_input_as_handled()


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
	# Confirm Seal modal owns shortcut dispatch while open (design/ux/talisman-screen.md:69):
	# traps Tab/Shift+Tab inside modal buttons, cancels on Esc/B, and blocks all background shortcuts.
	if _is_confirm_seal_modal_active():
		_handle_confirm_seal_modal_input(event)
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
		if (
			ke.keycode == KEY_Q
			and (_search_edit == null or not is_instance_valid(_search_edit) or not _search_edit.has_focus())
		):
			_cycle_tier()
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
		selected_tier = (
			int(cur_tpl.get("fixed_tier", 0))
			if str(cur_tpl.get("tier_mode", "scaled")) == "fixed"
			else clampi(selected_tier, 0, mini(max_t, int(view.get("realm_index", 0))))
		)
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
		var req: Dictionary = {"template_id": selected_template_id, "tier": selected_tier}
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
		var sreq: Dictionary = {"tier": selected_seal_tier, "art_id": selected_art_id}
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
	var keep_nodes: Array = [_live_polite, _live_assertive]
	for ch in _workbench_root.get_children():
		if bool(ch.get_meta(NonCombatVfxFx.META_VFX_TAG, false)) or String(ch.name).begins_with("NonCombatVfx"):
			keep_nodes.append(ch)
	_UI.clear(_workbench_root, keep_nodes)
	_zone_stops.clear()
	_compact_scroll = null
	_right_scroll = null
	_modal_overlay = null
	_search_edit = null
	_refusal_strip = null
	_refusal_label = null
	_toast_strip = null
	_toast_label = null
	var is_cmp: bool = is_compact_layout()
	var shell := _UI.vbox(_workbench_root, 5 if is_cmp else 8, "WorkshopShell")
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_t1_header = _build_t1_header()
	shell.add_child(_t1_header)
	_t2_strip = _build_t2_tabs_and_filters()
	shell.add_child(_t2_strip)

	# Body: two-column wide (>= 1500) OR stacked single-column compact (< 1500)
	if is_cmp:
		var sc := _UI.scroll(shell, "CompactBodyScroll", ScrollContainer.SCROLL_MODE_DISABLED)
		_UI.style_scrollbar(sc.get_v_scroll_bar())
		_UI.add_scroll_fade(sc)
		_compact_scroll = sc
		var stack := _UI.vbox(sc, 8, "CompactStack", true)
		_t3_col = _UI.vbox(stack, 8, "LeftColumn", true)
		_t4_col = _UI.vbox(stack, 8, "RightColumn", true)
	else:
		var split := _UI.hbox(shell, 12, "WideSplit", true)
		split.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var left_sc := _UI.scroll(split, "LeftScroll", ScrollContainer.SCROLL_MODE_DISABLED)
		_UI.style_scrollbar(left_sc.get_v_scroll_bar())
		_UI.add_scroll_fade(left_sc)
		left_sc.size_flags_stretch_ratio = 0.37
		_t3_col = _UI.vbox(left_sc, 8, "LeftColumn", true)
		var right_sc := _UI.scroll(split, "RightScroll", ScrollContainer.SCROLL_MODE_DISABLED)
		_UI.style_scrollbar(right_sc.get_v_scroll_bar())
		_UI.add_scroll_fade(right_sc)
		right_sc.size_flags_stretch_ratio = 0.63
		_right_scroll = right_sc
		_t4_col = _UI.vbox(right_sc, 8, "RightColumn", true)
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


func _is_hosted_in_fullscreen() -> bool:
	var p: Node = get_parent()
	while p != null:
		if p is FullScreenHost:
			return true
		p = p.get_parent()
	return false


static func _strip_ascii_prefix(raw: String) -> String:
	var s: String = raw.strip_edges()
	for pfx in ["[!] ", "[!]", "[i] ", "[i]"]:
		if s.begins_with(pfx):
			return s.substr(pfx.length()).strip_edges()
	return s


func _fmt_stones(amount: Variant) -> String:
	return HudReadouts.stones_text(float(amount), _loc())


func _stats_chip_spec(raw_stats: String) -> String:
	var parts: PackedStringArray = raw_stats.split(" · ", false)
	var syms: Array[String] = ["tp_than_hon", "elem_thuy", "cult", "lt"]
	if parts.size() == syms.size():
		var out: PackedStringArray = []
		for i in range(parts.size()):
			out.append("{sym:%s} %s" % [syms[i], parts[i].strip_edges()])
		return "  ·  ".join(out)
	return raw_stats


func _resolve_icon_tex(icon_ref: String) -> Texture2D:
	if icon_ref == "":
		return null
	if icon_ref.begins_with("res://"):
		return Illustrated.tex(icon_ref)
	if UiSymbols.has_ornament(icon_ref):
		return UiSymbols.ornament_tex(icon_ref)
	return UiSymbols.tex(icon_ref, colourblind)


func _template_icon_path(td: Dictionary) -> String:
	var tpl_icon: String = str(td.get("icon_path", ""))
	if tpl_icon != "" and ResourceLoader.exists(tpl_icon):
		return tpl_icon
	var tid: String = str(td.get("id", ""))
	if tid != "":
		var canonical_icon: String = "res://assets/icons/items/talisman_%s.png" % tid
		if ResourceLoader.exists(canonical_icon):
			return canonical_icon
	return ""


func _template_icon_tex(td: Dictionary) -> Texture2D:
	var p: String = _template_icon_path(td)
	if p != "":
		return Illustrated.tex(p)
	return UiSymbols.tex("item:talisman_hoa_cau", colourblind)


func _category_group_icon_tex(gkey: String) -> Texture2D:
	match gkey:
		"slotted_combat":
			return Illustrated.tex(_ICON_TALISMAN_DRAW)
		"fight_prep":
			return Illustrated.tex(_ICON_TALISMAN_PREP)
		"world_utility", "breakthrough":
			return Illustrated.tex(_ICON_TALISMAN_UTILITY)
	return UiSymbols.tex("building:talisman_hall", colourblind)


func _pattern_filter_icon_tex(pid: String) -> Texture2D:
	match pid:
		"known":
			return UiSymbols.ornament_tex("seal_jade")
		"in_bag":
			return UiSymbols.tex("win_inventory", colourblind)
		"codex_only":
			return UiSymbols.tex("badge_lock_brass", colourblind)
	return UiSymbols.tex("building:formation_hall", colourblind)


func _pattern_icon_path(pd: Dictionary) -> String:
	var explicit: String = str(pd.get("icon_path", ""))
	if explicit != "" and ResourceLoader.exists(explicit):
		return explicit
	if str(pd.get("kind", "")) == "phu_bao":
		return _ICON_PHU_BAO
	var target_id: String = str(pd.get("target_id", pd.get("id", "")))
	if target_id != "":
		var cand: String = "res://assets/icons/items/talisman_%s.png" % target_id
		if ResourceLoader.exists(cand):
			return cand
	return _ICON_DIAGRAM_MANUAL


func _pattern_icon_tex(pd: Dictionary) -> Texture2D:
	var p: String = _pattern_icon_path(pd)
	return Illustrated.tex(p) if p != "" else Illustrated.tex(_ICON_TALISMAN_PATTERN)


func _seal_art_icon_path(ad: Dictionary) -> String:
	var explicit: String = str(ad.get("icon_path", ad.get("icon", "")))
	if explicit != "" and ResourceLoader.exists(explicit):
		return explicit
	var aid: String = str(ad.get("id", ""))
	if aid != "":
		var art_p: String = UiSymbols.path("art:" + aid, colourblind)
		if art_p != "":
			return art_p
	return _ICON_PHU_BAO


func _footer_summary_bbcode(summary_text: String) -> String:
	if summary_text == "":
		return ""
	var px: int = UiSymbols.icon_px(15)
	if _footer_reply_text != "":
		var reply_bb: String = UiSymbols.bb("badge_star_dao", px, colourblind)
		var esc_reply: String = UiSymbols.escape_bbcode(summary_text)
		return ("%s %s" % [reply_bb, esc_reply]) if reply_bb != "" else esc_reply
	var parts: PackedStringArray = summary_text.split(" · ", false)
	if tab_idx == TAB_DRAW and parts.size() >= 2:
		var lt_bb: String = UiSymbols.bb("lt", px, colourblind)
		var odds_bb: String = UiSymbols.bb("badge_star_dao", px, colourblind)
		var p0: String = ("%s %s" % [lt_bb, UiSymbols.escape_bbcode(parts[0].strip_edges())]) if lt_bb != "" else UiSymbols.escape_bbcode(parts[0].strip_edges())
		var p1: String = ("%s %s" % [odds_bb, UiSymbols.escape_bbcode(parts[1].strip_edges())]) if odds_bb != "" else UiSymbols.escape_bbcode(parts[1].strip_edges())
		var out: PackedStringArray = [p0, p1]
		for i in range(2, parts.size()):
			out.append(UiSymbols.escape_bbcode(parts[i].strip_edges()))
		return "  ·  ".join(out)
	if tab_idx == TAB_SEAL and not (view.get("sealing_job", null) is Dictionary) and parts.size() >= 3:
		var time_bb: String = UiSymbols.bb("season_spring", px, colourblind)
		var lt_bb: String = UiSymbols.bb("lt", px, colourblind)
		var odds_bb: String = UiSymbols.bb("badge_star_dao", px, colourblind)
		var out_s: PackedStringArray = []
		for i in range(parts.size()):
			var seg: String = UiSymbols.escape_bbcode(parts[i].strip_edges())
			var ic_bb: String = time_bb if i == 0 else (lt_bb if i == 1 else (odds_bb if i == 2 else ""))
			out_s.append(("%s %s" % [ic_bb, seg]) if ic_bb != "" else seg)
		return "  ·  ".join(out_s)
	if tab_idx == TAB_SEAL and view.get("sealing_job", null) is Dictionary:
		var pb_bb: String = UiSymbols.bb("item:talisman_phu_bao", px, colourblind)
		var esc_sj: String = UiSymbols.escape_bbcode(summary_text)
		return ("%s %s" % [pb_bb, esc_sj]) if pb_bb != "" else esc_sj
	var pat_bb: String = UiSymbols.bb("building:formation_hall", px, colourblind)
	var esc_def: String = UiSymbols.escape_bbcode(summary_text)
	return ("%s %s" % [pat_bb, esc_def]) if pat_bb != "" else esc_def


func _make_card_heading_row(
	parent: VBoxContainer, icon_ref: String, title: String, trailing_ctrl: Control = null
) -> HBoxContainer:
	return Illustrated.brass_section_header(parent, title, _resolve_icon_tex(icon_ref), trailing_ctrl)


func _build_t1_header() -> PanelContainer:
	var is_cmp: bool = is_compact_layout()
	var pnl := _make_wood_bar(is_cmp)
	pnl.name = "T1Header"
	var vb := _UI.vbox(pnl, 4 if is_cmp else 6)
	var top_row := _UI.hflow(vb, 6 if is_cmp else 8, 4 if is_cmp else 6)
	var chip_fs: int = 13 if is_cmp else 14
	var chip_ic_px: int = 16 if is_cmp else 18
	var chip_pad_y: float = 2.0 if is_cmp else 4.0
	var hosted_in_fs: bool = _is_hosted_in_fullscreen()
	var back_btn := _make_button(_back_label(), func(): back_requested.emit(return_to))
	back_btn.name = "BackBtn"
	back_btn.accessibility_name = _back_label()
	if is_cmp:
		back_btn.custom_minimum_size = Vector2(32.0, 28.0)
	back_btn.visible = not hosted_in_fs
	top_row.add_child(back_btn)
	if back_btn.visible:
		_zone_stops.append(back_btn)
	var venue: Dictionary = Dictionary(view.get("venue", {}))
	var venue_sym: String = "building:talisman_hall" if UiSymbols.path("building:talisman_hall") != "" else "building:formation_hall"
	var venue_chip := _make_wood_icon_chip(
		venue_sym, str(venue.get("label", _t("ui.talisman.venue.portable_brush"))), BONE_WOOD, chip_ic_px, chip_fs, chip_pad_y
	)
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
	var skill_chip := PanelContainer.new()
	skill_chip.name = "SkillChip"
	skill_chip.add_theme_stylebox_override(&"panel", _UI.sb(Color("#1A0F0A"), Illustrated.BRASS_DIM, 1, 4, 7.0, chip_pad_y))
	var sk_row := _UI.hbox(skill_chip, 6)
	var sk_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	if sk_tex != null:
		var sk_ic: TextureRect = _UI.tex_rect(sk_row, sk_tex, Vector2(chip_ic_px, chip_ic_px))
		sk_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sk_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sk_lbl := _UI.lbl(
		sk_row, _t("ui.talisman.skill_chip", {"lv": lv, "max": max_lv, "xp": xp, "next": next_xp}), chip_fs, BONE_WOOD
	)
	_UI.apply_surface_ink(sk_lbl, &"wood")
	sk_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	sk_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var xp_share: float = clampf(float(xp) / float(next_xp), 0.0, 1.0)
	var xp_bar: ProgressBar = Illustrated.gauge(xp_share, Illustrated.BRASS, 8.0)
	xp_bar.name = "SkillXpMiniBar"
	xp_bar.custom_minimum_size = Vector2(56.0 if is_cmp else 64.0, 8.0)
	xp_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sk_row.add_child(xp_bar)
	TooltipLayer.set_tip(skill_chip, _t("ui.talisman.skill_chip_tip"))
	top_row.add_child(skill_chip)
	var stats: Dictionary = Dictionary(view.get("stats", {}))
	var stats_raw: String = _t(
		"ui.talisman.stats_chip",
		{
			"soul": "%.0f" % float(stats.get("than_hon", 50.0)),
			"water": "%.0f" % float(stats.get("thuy_purity", 0.0)),
			"focus": int(view.get("focus_yield_pct", 100)),
			"stones": _fmt_stones(view.get("stones", 0))
		}
	)
	var stats_chip := PanelContainer.new()
	stats_chip.name = "StatsChip"
	stats_chip.add_theme_stylebox_override(&"panel", _UI.sb(Color("#1A0F0A"), Illustrated.BRASS_DIM, 1, 4, 7.0, chip_pad_y))
	stats_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	var stats_rtxt: RichTextLabel = _UI.sym_rtxt(
		stats_chip, _stats_chip_spec(stats_raw), chip_fs, false, false, "StatsChipRich", false, colourblind, stats_raw
	)
	stats_rtxt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(stats_chip, _t("ui.talisman.stats_chip_tip"))
	top_row.add_child(stats_chip)
	if bool(stats.get("has_calligrapher", false)):
		var cal_chip := _make_wood_icon_chip("seal_jade", _t("ui.talisman.calligrapher_chip"), Color("#B8E0C0"), chip_ic_px, chip_fs, chip_pad_y)
		TooltipLayer.set_tip(cal_chip, _t("ui.talisman.calligrapher_chip_tip"))
		top_row.add_child(cal_chip)

	# Status banners (Sealing Exhaustion, Active Sealing Job, Look-only lock)
	var ex_s: int = int(view.get("exhaustion_seasons", 0))
	if ex_s > 0:
		var ex_pen: int = int(view.get("exhaustion_penalty_pct", -30))
		var ex_row := _UI.hbox(vb, 6, "", true)
		var ex_ic_tex: Texture2D = UiSymbols.tex("status_warn", colourblind)
		if ex_ic_tex != null:
			var ex_ic: TextureRect = _UI.tex_rect(ex_row, ex_ic_tex, Vector2(16, 16))
			ex_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ex_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(
			ex_row,
			_strip_ascii_prefix(_t("ui.talisman.exhaustion_banner", {"seasons": ex_s, "penalty": ex_pen})),
			14 if is_cmp else 15,
			AMBER_WOOD,
			&"",
			"ExhaustionHeaderBanner",
			true
		)
	var sj_v: Variant = view.get("sealing_job", null)
	if sj_v is Dictionary:
		var sj: Dictionary = sj_v as Dictionary
		var sj_row := _UI.hflow(vb, 8)
		var sj_ic_tex: Texture2D = Illustrated.tex(_ICON_PHU_BAO)
		if sj_ic_tex != null:
			var sj_ic: TextureRect = _UI.tex_rect(sj_row, sj_ic_tex, Vector2(16, 16))
			sj_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sj_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sj_lbl := _make_inline_label(
			_t(
				"ui.talisman.active_sealing_banner",
				{
					"art": str(sj.get("sealed_art_name", sj.get("sealed_art_id", ""))),
					"tier": int(sj.get("tier", 2)),
					"cur": int(sj.get("current_season_num", 1)),
					"total": int(sj.get("total_seasons", 2)),
					"ink": _fmt_stones(sj.get("reserved_ink", 0))
				}
			),
			14 if is_cmp else 15,
			AMBER_WOOD
		)
		sj_lbl.name = "ActiveSealingBanner"
		sj_row.add_child(sj_lbl)
		if tab_idx != TAB_SEAL:
			sj_row.add_child(_make_button(_t("ui.talisman.inspect_sealing_btn"), func(): select_tab(TAB_SEAL)))
	if bool(view.get("look_only", false)) or locked:
		var lo_row := _UI.hbox(vb, 6, "", true)
		var lo_ic_tex: Texture2D = UiSymbols.tex("badge_lock_brass", colourblind)
		if lo_ic_tex != null:
			var lo_ic: TextureRect = _UI.tex_rect(lo_row, lo_ic_tex, Vector2(16, 16))
			lo_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lo_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(
			lo_row,
			_t("ui.talisman.look_only_prefix") + _look_only_reason(),
			14 if is_cmp else 15,
			AMBER_WOOD,
			&"",
			"LookOnlyBanner",
			true
		)
	return pnl


# ─────────────────────────────────────────────────────────────────────────────
# T2 Tab Bar & Filter Strip
# ─────────────────────────────────────────────────────────────────────────────


func _build_t2_tabs_and_filters() -> VBoxContainer:
	var is_cmp: bool = is_compact_layout()
	var box := _UI.vbox(null, 4 if is_cmp else 6, "T2TabAndFilterStrip")
	var pat_d: Dictionary = Dictionary(view.get("patterns", {}))
	var pat_label: String = (
		"%s (%d/%d)"
		% [_t("ui.talisman.tab_patterns"), int(pat_d.get("known_count", 0)), int(pat_d.get("total_count", 0))]
	)
	var seal_unlocked: bool = int(view.get("realm_index", 0)) >= 2
	var seal_label: String = (
		_t("ui.talisman.tab_seal") if seal_unlocked else (_t("ui.talisman.locked_prefix") + _t("ui.talisman.tab_seal"))
	)
	var tab_defs: Array = [
		{
			"id": str(TAB_DRAW),
			"name": "TabBtn%d" % TAB_DRAW,
			"label": _t("ui.talisman.tab_draw"),
			"icon": _ICON_TALISMAN_DRAW,
			"tip": _t("ui.talisman.tab_draw_tip"),
			"a11y": _t("ui.talisman.tab_draw"),
		},
		{
			"id": str(TAB_PATTERNS),
			"name": "TabBtn%d" % TAB_PATTERNS,
			"label": pat_label,
			"icon": _ICON_TALISMAN_PATTERN,
			"tip": _t("ui.talisman.tab_patterns_tip"),
			"a11y": pat_label,
		},
		{
			"id": str(TAB_SEAL),
			"name": "TabBtn%d" % TAB_SEAL,
			"label": seal_label,
			"icon": _ICON_PHU_BAO if seal_unlocked else "badge_lock_brass",
			"tip": _t("ui.talisman.tab_seal_tip") if seal_unlocked else _t("ui.talisman.tab_seal_locked_tip"),
			"a11y": seal_label,
		},
	]
	var tab_row: Control = _UI.tab_strip(
		box,
		tab_defs,
		str(tab_idx),
		func(tid: String) -> void:
			select_tab(int(tid)),
		is_cmp
	)
	tab_row.name = "TabBar"
	var tab_btn_map: Dictionary = Dictionary(tab_row.get_meta(&"tab_buttons", {}))
	var active_tab_btn: Button = tab_btn_map.get(str(tab_idx), null) as Button
	if active_tab_btn != null:
		_zone_stops.append(active_tab_btn)

	# Filter chips (R-3 Single Tab-Bar SSOT via style_active_tab) + IME-safe Search box (R-6 min_w >= 148 px)
	var filter_row := _UI.hflow(box, 5 if is_cmp else 6, 4 if is_cmp else 6, "FilterStrip")
	var chip_icon_px: int = 14 if is_cmp else 16
	var chip_h: float = 28.0 if is_cmp else 32.0
	var chip_fs: int = 13 if is_cmp else 14
	if tab_idx == TAB_DRAW:
		for cid in CATEGORY_CHIPS:
			var clbl: String = _category_chip_label(cid)
			var cbtn := _make_button(
				clbl,
				func():
					category_filter = cid
					_build()
			)
			cbtn.name = "CatChip_%s" % cid
			cbtn.custom_minimum_size = Vector2(0.0, chip_h)
			var cic: Texture2D = _category_group_icon_tex(cid)
			if cic != null:
				cbtn.icon = cic
				cbtn.add_theme_constant_override(&"icon_max_width", chip_icon_px)
				cbtn.add_theme_constant_override(&"h_separation", 4)
			_UI.ctl(cbtn, {"toggle": true, "pressed": category_filter == cid, "fs": chip_fs})
			_UI.style_active_tab(cbtn, category_filter == cid, is_cmp)
			filter_row.add_child(cbtn)
	elif tab_idx == TAB_PATTERNS:
		for pid in PATTERN_CHIPS:
			var plbl: String = _pattern_chip_label(pid)
			var pbtn := _make_button(
				plbl,
				func():
					pattern_filter = pid
					_build()
			)
			pbtn.name = "PatChip_%s" % pid
			pbtn.custom_minimum_size = Vector2(0.0, chip_h)
			var pic: Texture2D = _pattern_filter_icon_tex(pid)
			if pic != null:
				pbtn.icon = pic
				pbtn.add_theme_constant_override(&"icon_max_width", chip_icon_px)
				pbtn.add_theme_constant_override(&"h_separation", 4)
			_UI.ctl(pbtn, {"toggle": true, "pressed": pattern_filter == pid, "fs": chip_fs})
			_UI.style_active_tab(pbtn, pattern_filter == pid, is_cmp)
			filter_row.add_child(pbtn)
	_search_edit = LineEdit.new()
	_search_edit.name = "SearchEdit"
	_search_edit.placeholder_text = _t("ui.talisman.search_placeholder")
	_search_edit.text = search_text
	_UI.ctl(
		_search_edit,
		{
			"min": Vector2(180.0 if is_cmp else 240.0, 28.0 if is_cmp else 34.0),
			"sfh": Control.SIZE_EXPAND_FILL,
			"a11y": _t("ui.talisman.search_a11y"),
			"fs": 14 if is_cmp else 15
		}
	)
	_search_edit.text_changed.connect(
		func(new_t: String):
			search_text = new_t
			_rebuild_lists_only()
	)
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
		["world_utility", _t("ui.talisman.group.world_utility")]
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
				var hay: String = TextNorm.fold(
					(
						"%s %s %s %s"
						% [
							str(td.get("name", "")),
							str(td.get("name_en", "")),
							str(td.get("id", "")),
							str(td.get("desc", ""))
						]
					)
				)
				if hay.find(needle) == -1:
					continue
			rows.append(td)
		if rows.is_empty():
			continue
		shown_any = true
		Illustrated.brass_section_header(_t3_col, str(grp[1]), _category_group_icon_tex(gkey))
		for td in rows:
			_t3_col.add_child(_build_template_row(td))
	if not shown_any:
		var empty_card := _make_paper_card(CARD_BG, CARD_BORDER)
		empty_card.add_child(_make_label(_t("ui.talisman.empty_templates"), 16, INK_PAPER_MUTED))
		_t3_col.add_child(empty_card)
	_t3_col.add_child(_build_pouch_snapshot_card())


func _effective_width() -> float:
	if layout_w > 0.0:
		return layout_w
	if is_inside_tree():
		var vr: Rect2 = get_viewport_rect()
		if vr.size.x > 0.0:
			return vr.size.x
	return size.x if size.x > 0.0 else 1280.0


func _is_wide_template_row() -> bool:
	var eff_w: float = _effective_width()
	if is_compact_layout():
		# Stacked single-column mode spans full panel width (~1,190 px at 1280x720) — use 2-zone horizontal rows!
		return eff_w >= 680.0
	# Two-column wide split allocates 37% width to _t3_col; use 2-zone horizontal when left column >= 580 px.
	return eff_w * 0.37 >= 580.0


static func _style_talisman_plaque_btn(btn: Button, active: bool) -> void:
	_UI.style_wood_btn(btn, active)
	var bg_col: Color = Color("#3A2416") if active else Color("#24150E")
	var rim_col: Color = Illustrated.BRASS if active else Illustrated.BRASS_DIM
	var rim_w: int = 2 if active else 1
	var norm := _UI.sb(bg_col, rim_col, rim_w, 3, 10.0, 4.0)
	var hov := _UI.sb_dup(norm, Color("#472C1B") if active else Color("#352116"), Illustrated.BRASS)
	var prs := _UI.sb_dup(norm, Color("#24160E"), Illustrated.BRASS)
	var dis := _UI.sb_dup(norm, bg_col if active else Color("#2B1F18"), Illustrated.BRASS if active else Illustrated.BRASS_DIM)
	_UI.apply_btn_styles(
		btn,
		norm,
		hov,
		prs,
		dis,
		true,
		{
			"c": Color("#FFF4D8") if active else Illustrated.BONE,
			"h": Color("#FFF9E8"),
			"f": Illustrated.BONE,
			"p": Illustrated.BRASS,
			"d": Color("#FFF4D8") if active else Color("#9E8E72"),
		}
	)


func _build_template_row(td: Dictionary) -> Control:
	var tid: String = str(td.get("id", ""))
	var tname: String = str(td.get("name", tid))
	var is_sel: bool = tid == selected_template_id
	var unlocked: bool = bool(td.get("unlocked", true))
	var wide_row: bool = _is_wide_template_row()
	var card := _make_paper_card(
		CARD_SELECTED_BG if is_sel else CARD_BG, CARD_SELECTED_BORDER if is_sel else CARD_BORDER
	)
	card.name = "TemplateCard_%s" % tid
	var hb := _UI.hbox(card, 10)

	# 56x56 painted item tile on #1B120C ground with LinkStyle wood rarity frame + PlaceholderArt on missing icon
	var tier_hint: int = (
		int(td.get("fixed_tier", 0))
		if str(td.get("tier_mode", "scaled")) == "fixed"
		else clampi(selected_tier, 0, _max_tier())
	)
	var tile_rarity: int = clampi(tier_hint + 1, 1, 5)
	var tpl_icon: String = _template_icon_path(td)
	hb.add_child(_build_item_tile(tpl_icon, tname, tile_rarity))

	# Zone 1 (Identity + Element + Effect / Lock Summary)
	var info := _UI.vbox(hb, 4, "TemplateIdentityCol", true)
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var top_hb := _UI.hflow(info, 8, 4)
	var name_btn: Button = _make_button(tname, func(): select_template(tid))
	name_btn.name = "SelectTemplate_%s" % tid
	_UI.ctl(
		name_btn,
		{
			"toggle": true,
			"pressed": is_sel,
			"a11y": _t("ui.talisman.select_name", {"name": tname}),
			"tip": str(td.get("desc", ""))
		}
	)
	_style_talisman_plaque_btn(name_btn, is_sel)
	top_hb.add_child(name_btn)
	if is_sel:
		_zone_stops.append(name_btn)
	var elem_s: String = str(td.get("element", ""))
	if elem_s != "":
		top_hb.add_child(_build_element_chip(elem_s))

	var is_fixed_tier: bool = str(td.get("tier_mode", "scaled")) == "fixed"
	var max_t_val: int = int(td.get("max_tier", 0))
	var tier_str: String = (
		_t_or("ui.talisman.tier_fixed_clean", "Tier {tier} (Fixed)", {"tier": int(td.get("fixed_tier", 0))})
		if is_fixed_tier
		else (
			_t_or("ui.talisman.tier_single", "Tier {tier}", {"tier": 0})
			if max_t_val <= 0
			else _t_or("ui.talisman.tier_range", "Tiers 0–{max}", {"max": max_t_val})
		)
	)
	var min_lv: int = int(td.get("min_level", 0))
	var lv_str: String = _t("ui.talisman.req_lv", {"lv": min_lv}) if min_lv > 0 else ""
	var owned_str: String = _t("ui.talisman.owned_n", {"n": int(td.get("owned_total", 0))})
	var lock_str: String = (
		(_t("ui.talisman.locked_prefix") + str(td.get("lock_reason", _t("ui.common.locked"))))
		if not unlocked
		else ""
	)

	if wide_row:
		# Fill left zone with concise effect or lock reason (eliminates R-3 75% blank cream void, ADR-0010 +40% safe)
		var sub_txt: String = lock_str if not unlocked else str(td.get("desc", "")).strip_edges()
		if sub_txt != "":
			var sub_lbl: Label = _UI.wlbl(
				info, sub_txt, 14, AMBER_PAPER if not unlocked else INK_PAPER_MUTED, &"", "TemplateEffectSummary", true
			)
			if unlocked:
				_UI.apply_surface_ink(sub_lbl, &"paper", true)

		# Zone 2 (Right-aligned Tier / Level / Stock / Status + Inline Selection Cue)
		var right_zone := _UI.hbox(hb, 10, "TemplateMetricsZone")
		right_zone.size_flags_horizontal = Control.SIZE_SHRINK_END
		right_zone.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var metrics_col := _UI.vbox(right_zone, 2, "TemplateMetricsCol")
		metrics_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		metrics_col.custom_minimum_size = Vector2(210.0, 0.0)
		var tier_lv_txt: String = ("%s  ·  %s" % [tier_str, lv_str]) if lv_str != "" else tier_str
		var tier_lv_lbl := _UI.lbl(
			metrics_col,
			tier_lv_txt,
			14,
			INK_PAPER if unlocked else AMBER_PAPER,
			false,
			&"",
			"TemplateTierLvLabel"
		)
		tier_lv_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if unlocked:
			_UI.apply_surface_ink(tier_lv_lbl, &"paper")
		var stock_row := _UI.hbox(metrics_col, 6, "TemplateStockRow")
		stock_row.alignment = BoxContainer.ALIGNMENT_END
		var owned_lbl := _UI.lbl(
			stock_row, owned_str, 14, INK_PAPER_MUTED if unlocked else AMBER_PAPER, false, &"", "TemplateOwnedLabel"
		)
		owned_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if unlocked:
			_UI.apply_surface_ink(owned_lbl, &"paper", true)
		var act_txt: String = (
			_t("ui.common.locked")
			if not unlocked
			else (_t("ui.focus.selected") if is_sel else _t_or("ui.talisman.select_in_draw", "Select"))
		)
		var act_btn := _make_button(act_txt, func(): _open_template_in_draw(tid))
		act_btn.name = "TemplateActionBtn_%s" % tid
		act_btn.custom_minimum_size = Vector2(96.0, 32.0)
		act_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		act_btn.disabled = (not unlocked) or is_sel
		if is_sel:
			act_btn.focus_mode = Control.FOCUS_NONE
		_style_talisman_plaque_btn(act_btn, is_sel)
		var act_ic: Texture2D = (
			UiSymbols.tex("badge_lock_brass", colourblind)
			if not unlocked
			else (UiSymbols.ornament_tex("seal_jade") if is_sel else _template_icon_tex(td))
		)
		if act_ic != null:
			act_btn.icon = act_ic
			act_btn.add_theme_constant_override(&"icon_max_width", 15)
		right_zone.add_child(act_btn)
	else:
		var meta_parts: Array[String] = [tier_str]
		if lv_str != "":
			meta_parts.append(lv_str)
		meta_parts.append(owned_str)
		if not unlocked:
			meta_parts.append(lock_str)
		var meta_lbl: Label = _UI.wlbl(
			info, "  ·  ".join(PackedStringArray(meta_parts)), 14, INK_PAPER if unlocked else AMBER_PAPER, &"", "", true
		)
		if unlocked:
			_UI.apply_surface_ink(meta_lbl, &"paper")
	return card


func _build_pouch_snapshot_card() -> PanelContainer:
	var pouch: Dictionary = Dictionary(view.get("pouch", {}))
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "CombatPouchSnapshotCard"
	var vb := _UI.vbox(card, 6)
	_make_card_heading_row(vb, "item:talisman_kim_cuong", _t("ui.talisman.pouch_heading"))
	var slotted: Array = Array(pouch.get("slotted_combat", []))
	var slot_cap: int = int(pouch.get("slot_cap", 2))
	var stock_cap: int = int(pouch.get("fight_stock_cap", 3))
	var pouch_meta: HBoxContainer = _UI.header_meta_bar(vb, &"paper")
	var cap_lbl := _make_label(
		_t("ui.talisman.pouch_slotted_cap", {"count": slotted.size(), "slots": slot_cap, "stock": stock_cap}),
		15,
		INK_PAPER
	)
	_UI.apply_surface_ink(cap_lbl, &"paper")
	pouch_meta.add_child(cap_lbl)
	for raw_st in slotted:
		if raw_st is Dictionary:
			var st: Dictionary = raw_st as Dictionary
			vb.add_child(
				_make_label(
					_t(
						"ui.talisman.pouch_slotted_row",
						{
							"name": str(st.get("name", st.get("template", ""))),
							"tier": int(st.get("tier", 0)),
							"owned": int(st.get("owned_qty", 0)),
							"uses": int(st.get("uses_per_fight", 0))
						}
					),
					14,
					INK_PAPER_MUTED
				)
			)
	var pb: Dictionary = Dictionary(pouch.get("slotted_phu_bao", {}))
	if pb.is_empty():
		vb.add_child(_make_label(_t("ui.talisman.pouch_pb_none"), 15, INK_PAPER_MUTED))
	else:
		var latch_s: String = (
			_t("ui.talisman.latch.armed") if bool(pb.get("safety_latch_armed", false)) else _t("ui.talisman.latch.safe")
		)
		vb.add_child(
			_make_label(
				_t(
					"ui.talisman.pouch_pb_row",
					{
						"name": str(pb.get("name", _t("ui.talisman.phu_bao_default_name"))),
						"tier": int(pb.get("tier", 2)),
						"charges": int(pb.get("charges", 0)),
						"max": int(pb.get("max_charges", 3)),
						"latch": latch_s
					}
				),
				15,
				INK_PAPER
			)
		)
	var prep_n: int = Array(pouch.get("held_prep", [])).size()
	var util_n: int = Array(pouch.get("held_utilities", [])).size()
	vb.add_child(
		_make_label(_t("ui.talisman.pouch_held_counts", {"prep": prep_n, "util": util_n}), 14, INK_PAPER_MUTED)
	)
	var btn_row := _UI.hflow(vb, 8)
	var pouch_btn := _make_button(
		_t("ui.talisman.manage_pouch_btn"), func(): open_requested.emit("character", "combat", "talismans")
	)
	pouch_btn.name = "ManageCombatPouchBtn"
	btn_row.add_child(pouch_btn)
	var inv_btn := _make_button(
		_t("ui.talisman.open_inventory_btn"), func(): open_requested.emit("inventory", "talismans", "talismans")
	)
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
	var is_cmp: bool = is_compact_layout()
	var head_card := _make_paper_card(CARD_BG, CARD_BORDER)
	head_card.name = "SelectedTemplateCard"
	var hvb := _UI.vbox(head_card, 6)
	var tpl_cat_raw: String = str(tpl.get("category", "all"))
	var tpl_cat_chip: String = "world_utility" if tpl_cat_raw == "breakthrough" else tpl_cat_raw
	var elem_trailing: Control = (
		_build_element_chip(str(tpl.get("element", ""))) if str(tpl.get("element", "")) != "" else null
	)
	Illustrated.brass_section_header(
		hvb, _category_chip_label(tpl_cat_chip), _category_group_icon_tex(tpl_cat_chip), elem_trailing
	)
	var title_bar: HBoxContainer = _UI.header_meta_bar(hvb, &"paper")
	var sel_rarity: int = clampi(selected_tier + 1, 1, 5)
	title_bar.add_child(_build_item_tile(_template_icon_path(tpl), str(tpl.get("name", selected_template_id)), sel_rarity, 44))
	var title_lbl: Label = _UI.wlbl(title_bar, str(tpl.get("name", selected_template_id)), 18, INK_PAPER, &"HeadingLabel", "", true)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hvb.add_child(_make_label(str(tpl.get("desc", "")), 16, INK_PAPER))
	var pay_s: String = str(_preview.get("payload_summary", ""))
	if pay_s != "":
		var pay_row := _UI.hbox(hvb, 6, "", true)
		var pay_ic_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
		if pay_ic_tex != null:
			var pic: TextureRect = _UI.tex_rect(pay_row, pay_ic_tex, Vector2(16, 16))
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pay_lbl := _make_label(_t("ui.talisman.effect_prefix") + pay_s, 15, _good_ink(), true)
		pay_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pay_row.add_child(pay_lbl)

	# Tier selector (Q cycles)
	var tier_row := _UI.hflow(hvb, 6, -1, "TierSelectorRow")
	if str(tpl.get("tier_mode", "scaled")) == "fixed":
		tier_row.add_child(
			_make_inline_label(
				_t("ui.talisman.fixed_tier_label", {"tier": int(tpl.get("fixed_tier", 0))}), 16, INK_PAPER
			)
		)
	else:
		tier_row.add_child(_make_inline_label(_t("ui.talisman.tier_label"), 16, INK_PAPER))
		var realm_i: int = int(view.get("realm_index", 0))
		var tier_cnt: int = _max_tier() + 1
		for ti in range(tier_cnt):
			var tbtn := _make_button("T%d" % ti, func(): select_tier(ti))
			tbtn.name = "TierBtn_%d" % ti
			tbtn.custom_minimum_size = Vector2(44.0, 28.0 if is_cmp else 32.0)
			_UI.ctl(tbtn, {"toggle": true, "pressed": selected_tier == ti})
			_UI.style_active_tab(tbtn, selected_tier == ti, is_cmp)
			tbtn.disabled = (ti > realm_i)
			TooltipLayer.set_tip(tbtn, _t("ui.talisman.craft_tier_tip", {"tier": ti, "realm": ti}))
			tier_row.add_child(tbtn)
			if ti == selected_tier:
				_zone_stops.append(tbtn)
	_t4_col.add_child(head_card)

	# 2. Inline Warning Banners (NP-5 amber [!] on parchment)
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
	var vb := _UI.vbox(card, 7)
	Illustrated.brass_section_header(
		vb, _t("ui.talisman.draw_preview_title"), _template_icon_tex(_find_template(selected_template_id))
	)
	var succ_pct: float = float(_preview.get("success_pct", 0.0))
	var succ_col: Color = _good_ink() if succ_pct >= 60.0 else (AMBER_PAPER if succ_pct >= 40.0 else _bad_ink())
	var succ_row: HBoxContainer = _UI.header_meta_bar(vb, &"paper")
	succ_row.name = "SuccessChanceRow"
	succ_row.add_theme_constant_override(&"separation", 8)
	var odds_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	if odds_tex != null:
		var oic: TextureRect = _UI.tex_rect(succ_row, odds_tex, Vector2(18, 18))
		oic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		oic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var succ_lbl := _make_inline_label(
		_t("ui.talisman.success_chance", {"pct": "%.1f" % succ_pct}), 17, succ_col
	)
	succ_lbl.name = "SuccessChanceValue"
	succ_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	succ_lbl.focus_mode = Control.FOCUS_ALL
	LinkStyle.apply(succ_lbl, "number", "", "paper")
	var succ_bd: Dictionary = Dictionary(_preview.get("success_breakdown", {}))
	TooltipLayer.set_tip(succ_lbl, format_breakdown_steps(succ_bd, _t("ui.talisman.success_breakdown_title"), _loc()))
	succ_row.add_child(succ_lbl)
	var succ_bar: ProgressBar = Illustrated.gauge(clampf(succ_pct / 100.0, 0.0, 1.0), succ_col, 12.0)
	succ_bar.name = "SuccessChanceGauge"
	succ_bar.custom_minimum_size = Vector2(120.0, 12.0)
	succ_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	succ_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	succ_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	succ_row.add_child(succ_bar)
	var ink_req: int = int(_preview.get("ink", 0))
	var fail_ref: int = int(_preview.get("ink_fail_refund", 0))
	var ink_text_raw: String = _t(
		"ui.talisman.ink_cost_line",
		{
			"ink": _fmt_stones(ink_req),
			"before": _fmt_stones(_preview.get("stones_before", view.get("stones", 0))),
			"after": _fmt_stones(_preview.get("stones_after", 0))
		}
	)
	if fail_ref > 0:
		ink_text_raw += _t("ui.talisman.ink_fail_refund_suffix", {"refund": _fmt_stones(fail_ref)})
	var ink_bb: String = UiSymbols.auto_decorate_line(ink_text_raw, 15, true, colourblind)
	if not ink_bb.contains("[img"):
		var lt_bb: String = UiSymbols.bb("lt", UiSymbols.icon_px(15), colourblind)
		if lt_bb != "":
			ink_bb = "%s %s" % [lt_bb, ink_bb]
	var ink_rtxt: RichTextLabel = _UI.rtxt(vb, ink_bb, 15, INK_PAPER, true, "InkCostValue", true, ink_text_raw)
	ink_rtxt.theme_type_variation = &"PaperRichText"
	ink_rtxt.mouse_filter = Control.MOUSE_FILTER_STOP
	ink_rtxt.focus_mode = Control.FOCUS_ALL
	var ink_bd: Dictionary = Dictionary(_preview.get("ink_breakdown", {}))
	TooltipLayer.set_tip(ink_rtxt, format_breakdown_steps(ink_bd, _t("ui.talisman.ink_breakdown_title"), _loc()))
	var yb: int = int(_preview.get("yield_base", 1))
	var exp_y: float = float(_preview.get("expected_yield", float(yb)))
	var allow_b: bool = bool(_preview.get("allow_bonus_yield", true))
	var yield_line: String = (
		_t("ui.talisman.yield_expected", {"base": yb, "exp": "%.2f" % exp_y})
		if allow_b
		else _t("ui.talisman.yield_fixed", {"base": yb})
	)
	var yield_sym_id: String = "item:talisman_" + selected_template_id
	if UiSymbols.path(yield_sym_id, colourblind) == "":
		yield_sym_id = "item:talisman_hoa_cau"
	var tal_bb: String = UiSymbols.bb(yield_sym_id, UiSymbols.icon_px(15), colourblind)
	var yield_bb: String = (
		("%s %s" % [tal_bb, UiSymbols.escape_bbcode(yield_line)]) if tal_bb != "" else UiSymbols.escape_bbcode(yield_line)
	)
	var yield_rtxt: RichTextLabel = _UI.rtxt(vb, yield_bb, 15, INK_PAPER, true, "YieldValue", true, yield_line)
	yield_rtxt.theme_type_variation = &"PaperRichText"
	var xp_line: String = _t(
		"ui.talisman.xp_line",
		{"succ": int(_preview.get("xp_success", 0)), "fail": int(_preview.get("xp_fail", 0))}
	)
	var mast_bb: String = UiSymbols.bb("badge_star_dao", UiSymbols.icon_px(15), colourblind)
	var xp_dec: String = UiSymbols.auto_decorate_line(xp_line, 15, true, colourblind)
	var xp_bb: String = ("%s %s" % [mast_bb, xp_dec]) if (mast_bb != "" and not xp_dec.contains("[img")) else xp_dec
	var xp_rtxt: RichTextLabel = _UI.rtxt(vb, xp_bb, 15, INK_PAPER_MUTED, true, "XpValue", true, xp_line)
	xp_rtxt.theme_type_variation = &"PaperRichText"
	if not bool(_preview.get("ok", false)) and str(_preview.get("reason", "")) != "":
		_UI.warn_banner(
			vb,
			_strip_ascii_prefix(_t("ui.talisman.blocked_prefix") + str(_preview.get("reason", ""))),
			14,
			"DrawBlockedBanner",
			false,
			colourblind
		)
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
			var hay: String = TextNorm.fold(
				"%s %s %s" % [str(pd.get("name", "")), str(pd.get("id", "")), str(pd.get("desc", ""))]
			)
			if hay.find(needle) == -1:
				continue
		shown_any = true
		var pid: String = str(pd.get("id", ""))
		var is_sel: bool = pid == selected_pattern_id
		var rar: int = int(pd.get("rarity", 3))
		var card := _make_paper_card(
			CARD_SELECTED_BG if is_sel else CARD_BG, CARD_SELECTED_BORDER if is_sel else CARD_BORDER
		)
		card.name = "PatternCard_%s" % pid
		var hb := _UI.hbox(card, 10)
		hb.add_child(_build_item_tile(_pattern_icon_path(pd), str(pd.get("name", pid)), rar, 48))
		var vb := _UI.vbox(hb, 4, "", true)
		var btn := _make_button(
			str(pd.get("name", pid)),
			func():
				selected_pattern_id = pid
				_build()
		)
		btn.name = "SelectPattern_%s" % pid
		_UI.ctl(btn, {"toggle": true, "pressed": is_sel})
		_style_talisman_plaque_btn(btn, is_sel)
		vb.add_child(btn)
		if is_sel:
			_zone_stops.append(btn)
		var status_text: String = (
			_t("ui.talisman.chip.known")
			if st == "known"
			else (_t("ui.talisman.pat.in_bag_ready") if st == "in_bag" else _t("ui.talisman.pat.codex_only_not_owned"))
		)
		var rcol: Color = _rarity_paper_color(rar)
		var st_row: HBoxContainer = _UI.header_meta_bar(vb, &"paper")
		st_row.add_theme_constant_override(&"separation", 5)
		var st_tex: Texture2D = _pattern_filter_icon_tex(st)
		if st_tex != null:
			var st_ic: TextureRect = _UI.tex_rect(st_row, st_tex, Vector2(15, 15))
			st_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			st_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st_lbl := _make_label("R%d  ·  %s" % [rar, status_text], 14, rcol, true)
		st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_row.add_child(st_lbl)
		_t3_col.add_child(card)
	if not shown_any:
		var empty_c := _make_paper_card(CARD_BG, CARD_BORDER)
		empty_c.add_child(_make_label(_t("ui.talisman.empty_patterns"), 16, INK_PAPER_MUTED))
		_t3_col.add_child(empty_c)


func _populate_tab2_right() -> void:
	var pd: Dictionary = _find_pattern(selected_pattern_id)
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "PatternDetailCard"
	var vb := _UI.vbox(card, 8)
	if pd.is_empty():
		vb.add_child(_make_label(_t("ui.talisman.select_pattern_prompt"), 16, INK_PAPER))
		_t4_col.add_child(card)
		return
	var st: String = str(pd.get("status", "codex_only"))
	var rar: int = int(pd.get("rarity", 3))
	var status_label: String = (
		_t("ui.talisman.pat.known_full")
		if st == "known"
		else (_t("ui.talisman.pat.in_bag_full") if st == "in_bag" else _t("ui.talisman.pat.not_acquired"))
	)
	Illustrated.brass_section_header(vb, _t("ui.talisman.tab_patterns"), _pattern_icon_tex(pd))
	var pat_head: HBoxContainer = _UI.header_meta_bar(vb, &"paper")
	pat_head.add_child(_build_item_tile(_pattern_icon_path(pd), str(pd.get("name", "")), rar, 48))
	var pat_head_col := _UI.vbox(pat_head, 3, "", true)
	var pat_title: Label = _UI.wlbl(pat_head_col, str(pd.get("name", "")), 18, INK_PAPER, &"HeadingLabel", "", true)
	pat_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pat_status_row := _UI.hbox(pat_head_col, 6, "", true)
	var pat_st_tex: Texture2D = _pattern_filter_icon_tex(st)
	if pat_st_tex != null:
		var pat_st_ic: TextureRect = _UI.tex_rect(pat_status_row, pat_st_tex, Vector2(16, 16))
		pat_st_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pat_st_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pat_st_lbl := _make_label(
		_t("ui.talisman.pat.rarity_status", {"rarity": rar, "status": status_label}),
		15,
		_rarity_paper_color(rar),
		true
	)
	pat_st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pat_status_row.add_child(pat_st_lbl)
	vb.add_child(_make_label(str(pd.get("desc", "")), 16, INK_PAPER))
	vb.add_child(
		_make_label(_t("ui.talisman.pat.where_to_find") + str(pd.get("sourcing_hint", "")), 15, INK_PAPER_MUTED)
	)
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
		var lvb := _UI.vbox(lk_card, 6)
		Illustrated.brass_section_header(
			lvb, _t("ui.talisman.seal.locked_preview_title"), UiSymbols.tex("badge_lock_brass", colourblind)
		)
		lvb.add_child(_make_label(_t("ui.talisman.seal.locked_preview_desc"), 15, INK_PAPER))
		var gate_specs: Array = [
			[
				bool(gates.get("realm_ok", false)),
				_t("ui.talisman.seal.gate_realm", {"mark": "", "realm": Loc.en_realm(str(view.get("realm_name", "")), _loc())}).strip_edges()
			],
			[
				bool(gates.get("skill_ok", false)),
				_t(
					"ui.talisman.seal.gate_skill",
					{
						"mark": "",
						"req": int(gates.get("skill_required", 5)),
						"cur": int(gates.get("skill_current", 0))
					}
				).strip_edges()
			],
			[
				bool(gates.get("pattern_any_ok", false)),
				_t("ui.talisman.seal.gate_pattern", {"mark": ""}).strip_edges()
			],
		]
		for gsp in gate_specs:
			var g_ok: bool = bool(gsp[0])
			var g_row := _UI.hbox(lvb, 6, "", true)
			var seal_tex: Texture2D = UiSymbols.ornament_tex("seal_jade" if g_ok else "seal_vermilion")
			if seal_tex != null:
				var gic: TextureRect = _UI.tex_rect(g_row, seal_tex, Vector2(16, 16))
				gic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				gic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var g_lbl := _make_label(str(gsp[1]), 15, _good_ink() if g_ok else AMBER_PAPER, true)
			g_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			g_row.add_child(g_lbl)
		_t3_col.add_child(lk_card)

	# Whitelisted direct-hit arts (from Talismans.is_sealable_art SSOT)
	var wl: Array = Array(_seal_preview.get("whitelisted_arts", []))
	var needle: String = TextNorm.fold(search_text)
	Illustrated.brass_section_header(
		_t3_col, _t("ui.talisman.seal.sealable_arts", {"count": wl.size()}), Illustrated.tex(_ICON_PHU_BAO)
	)
	var any_wl: bool = false
	for raw_a in wl:
		if not (raw_a is Dictionary):
			continue
		var ad: Dictionary = raw_a as Dictionary
		if needle != "":
			var hay: String = TextNorm.fold(
				"%s %s %s" % [str(ad.get("name", "")), str(ad.get("id", "")), str(ad.get("technique_name", ""))]
			)
			if hay.find(needle) == -1:
				continue
		any_wl = true
		var aid: String = str(ad.get("id", ""))
		var is_sel: bool = aid == selected_art_id
		var card := _make_paper_card(
			CARD_SELECTED_BG if is_sel else CARD_BG, CARD_SELECTED_BORDER if is_sel else CARD_BORDER
		)
		card.name = "SealArtCard_%s" % aid
		var hb := _UI.hbox(card, 10)
		hb.add_child(_build_item_tile(_seal_art_icon_path(ad), str(ad.get("name", aid)), clampi(selected_seal_tier + 1, 3, 6), 48))
		var vb := _UI.vbox(hb, 4, "", true)
		var abtn := _make_button(
			str(ad.get("name", aid)),
			func():
				selected_art_id = aid
				_refresh_previews()
				_build()
		)
		abtn.name = "SelectSealArt_%s" % aid
		_UI.ctl(abtn, {"toggle": true, "pressed": is_sel})
		_UI.style_wood_btn(abtn, is_sel)
		var seal_fact: String = _t_or(
			"ui.talisman.seal.art_power_fact",
			"{elem} · Base ×{base} → Sealed ×{sealed}",
			{
				"elem": str(ad.get("element_name", _t("ui.talisman.elementless"))),
				"base": "%.2f" % float(ad.get("c_art", 0.0)),
				"sealed": "%.2f" % float(ad.get("c_pb", 3.0)),
			}
		)
		var seal_tip: Dictionary = {
			"id": "seal_art_" + aid,
			"title": str(ad.get("name", aid)),
			"fact": seal_fact,
			"summary": str(ad.get("technique_name", "")),
		}
		var l_seal: Loc = _loc()
		var seal_lore: String = (
			l_seal.resolve_optional_data("combat_library", aid, "lore")
			if (l_seal != null and aid != "")
			else ""
		)
		if seal_lore != "":
			seal_tip["lore"] = seal_lore
		TooltipLayer.set_tip(abtn, seal_tip)
		var art_top := _UI.hflow(vb, 8)
		art_top.add_child(abtn)
		var a_elem: String = str(ad.get("element", ""))
		if a_elem != "":
			art_top.add_child(_build_element_chip(a_elem))
		if is_sel:
			_zone_stops.append(abtn)
		vb.add_child(
			_make_label(
				_t_or(
					"ui.talisman.seal.art_power_row",
					"{elem} · Base ×{base} → Sealed ×{sealed} · {tech}",
					{
						"elem": str(ad.get("element_name", _t("ui.talisman.elementless"))),
						"base": "%.2f" % float(ad.get("c_art", 0.0)),
						"sealed": "%.2f" % float(ad.get("c_pb", 3.0)),
						"tech": str(ad.get("technique_name", "")),
					}
				),
				14,
				INK_PAPER_MUTED
			)
		)
		_t3_col.add_child(card)
	if not any_wl:
		var ec := _make_paper_card(CARD_BG, CARD_BORDER)
		ec.add_child(_make_label(_t("ui.talisman.seal.no_eligible_arts"), 15, INK_PAPER_MUTED))
		_t3_col.add_child(ec)

	# Collapsible Excluded Arts disclosure
	var excl: Array = Array(_seal_preview.get("excluded_arts", []))
	var ex_toggle := _make_button(
		(
			_t("ui.talisman.seal.excluded_arts_open", {"count": excl.size()})
			if excluded_arts_open
			else _t("ui.talisman.seal.excluded_arts_closed", {"count": excl.size()})
		),
		func():
			excluded_arts_open = not excluded_arts_open
			_build()
	)
	ex_toggle.name = "ExcludedArtsToggle"
	_t3_col.add_child(ex_toggle)
	if excluded_arts_open:
		var ex_card := _make_paper_card(CARD_BG, CARD_BORDER)
		var evb := _UI.vbox(ex_card, 4)
		if excl.is_empty():
			evb.add_child(_make_label(_t("ui.talisman.seal.no_excluded_arts"), 14, INK_PAPER_MUTED))
		else:
			for raw_e in excl:
				if raw_e is Dictionary:
					var ed: Dictionary = raw_e as Dictionary
					evb.add_child(
						_make_label(
							"• %s — %s" % [str(ed.get("name", "")), str(ed.get("reason", ""))], 14, INK_PAPER_MUTED
						)
					)
		_t3_col.add_child(ex_card)


func _build_active_sealing_left_card(sj: Dictionary) -> PanelContainer:
	var card := _make_paper_card(CARD_SELECTED_BG, CARD_SELECTED_BORDER)
	card.name = "ActiveSealingLeftCard"
	var vb := _UI.vbox(card, 6)
	Illustrated.brass_section_header(vb, _t("ui.talisman.seal.active_title"), Illustrated.tex(_ICON_PHU_BAO))
	var prog_bar: HBoxContainer = _UI.header_meta_bar(vb, &"paper")
	var prog_lbl := _make_label(
		_t(
			"ui.talisman.seal.active_progress",
			{
				"art": str(sj.get("sealed_art_name", sj.get("sealed_art_id", ""))),
				"tier": int(sj.get("tier", 2)),
				"cur": int(sj.get("current_season_num", 1)),
				"total": int(sj.get("total_seasons", 2))
			}
		),
		16,
		INK_PAPER,
		true
	)
	_UI.apply_surface_ink(prog_lbl, &"paper")
	prog_bar.add_child(prog_lbl)
	var total_s: float = float(maxi(1, int(sj.get("total_seasons", 2))))
	var elapsed_s: float = float(int(sj.get("elapsed_seasons", 0)))
	var pb: ProgressBar = Illustrated.gauge(clampf(elapsed_s / total_s, 0.0, 1.0), Illustrated.BRASS, 18.0)
	vb.add_child(pb)
	return card


func _populate_tab3_right() -> void:
	var sj_v: Variant = view.get("sealing_job", null)
	if sj_v is Dictionary:
		_t4_col.add_child(_build_active_sealing_right_card(sj_v as Dictionary))
		return

	# Tier selector (T2..T4) + Compiled Treasure stats
	var is_cmp: bool = is_compact_layout()
	var head := _make_paper_card(CARD_BG, CARD_BORDER)
	head.name = "SealPreviewCard"
	var vb := _UI.vbox(head, 6)
	_make_card_heading_row(vb, _ICON_PHU_BAO, _t("ui.talisman.seal.preview_title"))
	var tier_row := _UI.hflow(vb, 6)
	tier_row.add_child(_make_inline_label(_t("ui.talisman.seal.treasure_tier_label"), 16, INK_PAPER))
	var realm_i: int = int(view.get("realm_index", 0))
	var max_seal_t: int = maxi(2, _max_tier())
	for ti in range(2, max_seal_t + 1):
		var btn := _make_button("T%d" % ti, func(): select_tier(ti))
		btn.name = "SealTierBtn_%d" % ti
		btn.custom_minimum_size = Vector2(44.0, 28.0 if is_cmp else 32.0)
		_UI.ctl(btn, {"toggle": true, "pressed": selected_seal_tier == ti})
		_UI.style_active_tab(btn, selected_seal_tier == ti, is_cmp)
		btn.disabled = (realm_i >= 2 and ti > realm_i)
		TooltipLayer.set_tip(btn, _t("ui.talisman.seal.tier_tip", {"tier": ti}))
		tier_row.add_child(btn)
	var succ_pct: float = float(_seal_preview.get("success_pct", 0.0))
	var seal_succ_col: Color = _good_ink() if succ_pct >= 60.0 else (AMBER_PAPER if succ_pct >= 40.0 else _bad_ink())
	var seal_succ_row: HBoxContainer = _UI.header_meta_bar(vb, &"paper")
	seal_succ_row.name = "SealSuccessRow"
	seal_succ_row.add_theme_constant_override(&"separation", 8)
	var seal_odds_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	if seal_odds_tex != null:
		var soic: TextureRect = _UI.tex_rect(seal_succ_row, seal_odds_tex, Vector2(18, 18))
		soic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		soic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var succ_lbl := _make_inline_label(
		_t("ui.talisman.seal.success", {"pct": "%.1f" % succ_pct}), 17, seal_succ_col
	)
	succ_lbl.name = "SealSuccessValue"
	succ_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	succ_lbl.focus_mode = Control.FOCUS_ALL
	LinkStyle.apply(succ_lbl, "number", "", "paper")
	TooltipLayer.set_tip(
		succ_lbl,
		format_breakdown_steps(
			Dictionary(_seal_preview.get("success_breakdown", {})),
			_t("ui.talisman.seal.success_breakdown_title"),
			_loc()
		)
	)
	seal_succ_row.add_child(succ_lbl)
	var seal_bar: ProgressBar = Illustrated.gauge(clampf(succ_pct / 100.0, 0.0, 1.0), seal_succ_col, 12.0)
	seal_bar.name = "SealSuccessGauge"
	seal_bar.custom_minimum_size = Vector2(120.0, 12.0)
	seal_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seal_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal_succ_row.add_child(seal_bar)
	(
		vb
		. add_child(
			_make_label(
				_t(
					"ui.talisman.seal.sealed_art_line",
					{
						"art": str(_seal_preview.get("sealed_art_name", _t("ui.fight.none"))),
						"elem": str(_seal_preview.get("sealed_element_name", _t("ui.talisman.elementless"))),
						"cpb": "%.2f" % float(_seal_preview.get("c_pb", 3.0)),
						"mpb": "%.1f" % float(_seal_preview.get("m_pb", 45.0)),
						"l4": int(_seal_preview.get("sealed_l4_pts", 0)),
						"charges": int(_seal_preview.get("charges", 3)),
						"uses": int(_seal_preview.get("uses_per_fight", 1)),
					}
				),
				15,
				INK_PAPER
			)
		)
	)
	(
		vb
		. add_child(
			_make_label(
				_t(
					"ui.talisman.seal.duration_line",
					{
						"seasons": int(_seal_preview.get("seasons", 2)),
						"year": int(_seal_preview.get("ends_year", int(view.get("year", 1)))),
						"ink": int(_seal_preview.get("ink", 0)),
						"before": int(_seal_preview.get("stones_before", 0)),
						"after": int(_seal_preview.get("stones_after", 0)),
						"xps": int(_seal_preview.get("xp_success", 0)),
						"xpf": int(_seal_preview.get("xp_fail", 0)),
					}
				),
				15,
				INK_PAPER
			)
		)
	)
	vb.add_child(
		_make_label(
			_t(
				"ui.talisman.seal.exhaustion_line",
				{
					"pen": int(_seal_preview.get("exhaustion_penalty_pct", -30)),
					"succ": int(_seal_preview.get("exhaustion_success", 4)),
					"fail": int(_seal_preview.get("exhaustion_fail", 2))
				}
			),
			15,
			AMBER_PAPER,
			true
		)
	)
	_t4_col.add_child(head)
	_append_warning_banners(_t4_col, _seal_preview)

	# Cross-realm gap >= 1 risk table (level-1 disclosure)
	var gap_card := _make_paper_card(CARD_BG, CARD_BORDER)
	gap_card.name = "GapRiskCard"
	var gvb := _UI.vbox(gap_card, 4)
	Illustrated.brass_section_header(
		gvb, _t("ui.talisman.seal.gap_risk_title"), UiSymbols.tex("status_warn", colourblind)
	)
	for raw_g in Array(_seal_preview.get("gap_risk_table", [])):
		if raw_g is Dictionary:
			var gd_row: Dictionary = raw_g as Dictionary
			var g_val: int = int(gd_row.get("gap", 0))
			if g_val == 0:
				gvb.add_child(
					_make_label(
						_t("ui.talisman.seal.gap_zero", {"realm": Loc.en_realm(str(gd_row.get("wielder_realm_name", "")), _loc())}),
						14,
						_good_ink()
					)
				)
			else:
				(
					gvb
					. add_child(
						_make_label(
							_t(
								"ui.talisman.seal.gap_nonzero",
								{
									"gap": g_val,
									"realm": Loc.en_realm(str(gd_row.get("wielder_realm_name", "")), _loc()),
									"windup": "%.2f" % float(gd_row.get("windup_s", 0.0)),
									"qi": "%.1f" % float(gd_row.get("qi_share_pct", 0.0)),
									"blood": "%.0f" % float(gd_row.get("blood_ratio_pct", 50.0)),
								}
							),
							14,
							AMBER_PAPER,
							true
						)
					)
				)
	_t4_col.add_child(gap_card)
	_t4_col.add_child(_build_material_picker_card(_seal_preview))
	_t4_col.add_child(_build_sourcing_hints_drawer())


func _build_active_sealing_right_card(sj: Dictionary) -> PanelContainer:
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "ActiveSealingInspectorCard"
	var vb := _UI.vbox(card, 8)
	Illustrated.brass_section_header(vb, _t("ui.talisman.seal.escrow_controls_title"), UiSymbols.tex("lt", colourblind))
	var escrow_chip := _make_paper_card(WARN_BG_PAPER, WARN_BORDER_PAPER)
	escrow_chip.name = "ReservedInkEscrowChip"
	var escrow_row := _UI.hbox(escrow_chip, 6)
	var esc_lt_tex: Texture2D = UiSymbols.tex("lt", colourblind)
	if esc_lt_tex != null:
		var esc_ic: TextureRect = _UI.tex_rect(escrow_row, esc_lt_tex, Vector2(16, 16))
		esc_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		esc_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	escrow_row.add_child(
		_make_label(
			_t("ui.talisman.seal.escrowed_ink_line", {"ink": _fmt_stones(sj.get("reserved_ink", 0))}),
			15,
			AMBER_PAPER,
			true
		)
	)
	vb.add_child(escrow_chip)
	var res_items: Array = Array(sj.get("reserved_item_details", []))
	vb.add_child(_make_label(_t("ui.talisman.seal.escrowed_mats", {"count": res_items.size()}), 15, INK_PAPER, true))
	for raw_ri in res_items:
		if raw_ri is Dictionary:
			var ri: Dictionary = raw_ri as Dictionary
			vb.add_child(
				_make_label("• %s ×%d" % [str(ri.get("name", "")), int(ri.get("qty", 1))], 14, INK_PAPER_MUTED)
			)
	var row := _UI.hflow(vb, 8)
	var is_look_only: bool = bool(view.get("look_only", false)) or locked
	var cancel_lbl: String = (
		_t("ui.talisman.cancel_sealing_armed") if cancel_sealing_armed else _t("ui.talisman.cancel_sealing_btn")
	)
	var cancel_btn := _make_button(
		cancel_lbl,
		func():
			if is_look_only:
				show_refusal(_look_only_reason())
				return
			if not cancel_sealing_armed:
				cancel_sealing_armed = true
				_build()
				_announce_assertive(_t("ui.talisman.seal.cancel_armed_announce"))
			else:
				cancel_sealing_armed = false
				action_requested.emit("cancel_sealing_job", [{"enforce_look_only": true}])
	)
	cancel_btn.name = "CancelSealingBtn"
	cancel_btn.disabled = is_look_only or _busy_job
	TooltipLayer.set_tip(cancel_btn, _t("ui.talisman.seal.cancel_tip"))
	row.add_child(cancel_btn)
	return card


# ─────────────────────────────────────────────────────────────────────────────
# Shared Right-Column Modules: Warnings, Material Picker, Sourcing Hints
# ─────────────────────────────────────────────────────────────────────────────


func _append_warning_banners(parent: VBoxContainer, pv: Dictionary) -> void:
	var entries: Array = []  # Array of [String, bool (is_info)]
	var surplus: int = int(pv.get("surplus_lt", 0))
	if surplus > 0:
		entries.append([_t("ui.talisman.warn.surplus", {"surplus": surplus}), false])
	if bool(pv.get("origin_split_warn", false)):
		entries.append([_t("ui.talisman.warn.origin_split"), true])
	if bool(pv.get("r4_shelf_cap_warn", false)):
		entries.append([_t("ui.talisman.warn.r4_shelf_cap", {"tier": int(pv.get("tier", 3))}), true])
	if bool(pv.get("focus_low_warn", false)):
		entries.append([_t("ui.talisman.warn.focus_low", {"focus": int(pv.get("focus_yield_pct", 0))}), false])
	for idx in range(entries.size()):
		var raw_msg: String = str(entries[idx][0])
		var is_info: bool = bool(entries[idx][1])
		_UI.warn_banner(parent, _strip_ascii_prefix(raw_msg), 14, "WarnBanner_%d" % idx, is_info, colourblind)


func _build_material_picker_card(pv: Dictionary) -> PanelContainer:
	var is_cmp: bool = is_compact_layout()
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "MaterialPickerCard"
	var vb := _UI.vbox(card, 6)
	var mode_tag: String = (
		_t("ui.talisman.smart_default_btn")
		if bool(pv.get("smart_default_used", true))
		else _t("ui.talisman.manual_pick_tag")
	)
	var action_row := _UI.hbox(null, 6)
	var toggle_btn := _make_button(
		_t("ui.talisman.hide_manual_btn") if manual_picker_open else _t("ui.talisman.pick_manually_btn"),
		func(): toggle_manual_picker()
	)
	toggle_btn.name = "ManualPickerToggle"
	if is_cmp:
		toggle_btn.custom_minimum_size = Vector2(32.0, 28.0)
	TooltipLayer.set_tip(toggle_btn, _t("ui.talisman.manual_picker_tip"))
	action_row.add_child(toggle_btn)
	if manual_picker_open:
		var reset_btn := _make_button(_t("ui.talisman.smart_default_btn"), func(): reset_to_smart_default())
		reset_btn.name = "ResetSmartDefaultBtn"
		if is_cmp:
			reset_btn.custom_minimum_size = Vector2(32.0, 28.0)
		action_row.add_child(reset_btn)
	Illustrated.brass_section_header(
		vb, _t("ui.talisman.mats_catalyst_header", {"mode": mode_tag}), UiSymbols.tex("win_inventory", colourblind), action_row
	)

	# Selected summary
	var v_struct: int = int(pv.get("v_struct", 0))
	var v_req: int = int(pv.get("v_req", 0))
	var min_r: int = int(pv.get("min_rarity", 1))
	var sub_meta: HBoxContainer = _UI.header_meta_bar(vb, &"paper")
	var sub_lbl := _make_label(
		_t("ui.talisman.structural_substrate_line", {"v_struct": v_struct, "v_req": v_req, "min_r": min_r}),
		15,
		_good_ink() if v_struct >= v_req and v_req > 0 else INK_PAPER
	)
	sub_meta.add_child(sub_lbl)
	var picked_mats: Array = Array(pv.get("materials", []))
	if picked_mats.is_empty():
		vb.add_child(_make_label(_t("ui.talisman.no_mats_selected"), 14, AMBER_PAPER))
	else:
		for raw_pm in picked_mats:
			if raw_pm is Dictionary:
				var pm: Dictionary = raw_pm as Dictionary
				var pm_line: String = _t_or(
					"ui.talisman.picked_mat_row",
					"• {name} ×{qty} ({val} stones)",
					{
						"name": str(pm.get("name", pm.get("id", ""))),
						"qty": int(pm.get("qty", 1)),
						"val": _fmt_stones(int(pm.get("value", pm.get("total_value", 0)))),
					}
				)
				var pm_rtxt: RichTextLabel = _UI.rtxt(
					vb, UiSymbols.auto_decorate_line(pm_line, 14, true, colourblind), 14, INK_PAPER_MUTED, true, "", true
				)
				pm_rtxt.theme_type_variation = &"PaperRichText"
	if bool(pv.get("requires_catalyst", false)) or str(pv.get("sealed_element", "")) != "":
		var cat_d: Dictionary = Dictionary(pv.get("catalyst", {}))
		var v_cat: int = int(pv.get("v_cat", 0))
		var v_cat_req: int = int(pv.get("v_cat_req", 0))
		var cat_line: String = _t(
			"ui.talisman.elemental_catalyst_line",
			{
				"elem": str(pv.get("element_name", pv.get("sealed_element_name", ""))),
				"v_cat": v_cat,
				"v_cat_req": v_cat_req
			}
		)
		if not cat_d.is_empty():
			cat_line += " — %s" % str(cat_d.get("name", cat_d.get("id", "")))
		vb.add_child(
			_make_label(cat_line, 15, _good_ink() if v_cat >= v_cat_req and not cat_d.is_empty() else AMBER_PAPER)
		)

	# Manual click-to-assign drawer
	if manual_picker_open:
		var drawer := _UI.vbox(vb, 4, "ManualPickerDrawer")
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
				var row := _UI.hflow(drawer, 6)
				var cur_q: int = int(manual_materials.get(mid, 0))
				var owned_q: int = int(m.get("qty", 0))
				var rcol: Color = _rarity_paper_color(int(m.get("rarity", 1)))
				var m_lbl := _make_inline_label(
					_t(
						"ui.talisman.mat_row_label",
						{
							"name": str(m.get("name", mid)),
							"rarity": int(m.get("rarity", 1)),
							"val": int(m.get("base_value", 1)),
							"owned": owned_q,
							"excl": _t("ui.talisman.mat_excluded_suffix") if is_forb else ""
						}
					),
					14,
					INK_PAPER_MUTED if is_forb else rcol
				)
				row.add_child(m_lbl)
				if not is_forb:
					var minus_b := _make_button("-", func(): step_manual_material(mid, -1))
					minus_b.name = "MatMinus_%s" % mid
					minus_b.disabled = (cur_q <= 0)
					row.add_child(minus_b)
					_UI.lbl(row, "%d" % cur_q, 15, INK_PAPER)
					var plus_b := _make_button("+", func(): step_manual_material(mid, 1))
					plus_b.name = "MatPlus_%s" % mid
					plus_b.disabled = (cur_q >= owned_q)
					row.add_child(plus_b)
					if req_elem != "":
						var is_cat: bool = manual_catalyst_id == mid
						var cat_b := _make_button(
							_t("ui.talisman.catalyst_checked") if is_cat else _t("ui.talisman.use_as_catalyst"),
							func(): set_manual_catalyst(mid)
						)
						cat_b.name = "MatCat_%s" % mid
						if is_cat:
							var cat_ic: Texture2D = UiSymbols.ornament_tex("seal_jade")
							if cat_ic != null:
								cat_b.icon = cat_ic
								cat_b.add_theme_constant_override(&"icon_max_width", 14)
						_UI.ctl(cat_b, {"toggle": true, "pressed": manual_catalyst_id == mid})
						_UI.style_active_tab(cat_b, manual_catalyst_id == mid, is_cmp)
						row.add_child(cat_b)
	return card


func _build_sourcing_hints_drawer() -> PanelContainer:
	var card := _make_paper_card(CARD_BG, CARD_BORDER)
	card.name = "SourcingHintsCard"
	var vb := _UI.vbox(card, 6)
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
			var line := _t(
				"ui.talisman.hint_row_line",
				{
					"name": str(h.get("name", h.get("id", ""))),
					"rarity": rar,
					"elem": str(h.get("element_name", _t("ui.talisman.elementless"))),
					"val": int(h.get("base_value", 0)),
					"owned": int(h.get("owned_qty", 0)),
					"hint": str(h.get("sourcing_hint", "")),
				}
			)
			_UI.lbl(vb, line, 14, _rarity_paper_color(rar), false, &"", "HintRow_%s" % str(h.get("id", "")))
	return card


# ─────────────────────────────────────────────────────────────────────────────
# T5 Pinned Footer (Wood/Brass ONLY — ZERO CommitButton here!)
# ─────────────────────────────────────────────────────────────────────────────


func _build_t5_footer() -> PanelContainer:
	var is_cmp: bool = is_compact_layout()
	var pnl := _make_wood_bar(is_cmp)
	pnl.name = "T5Footer"
	var vb := _UI.vbox(pnl, 4 if is_cmp else 6)
	_refusal_strip = _make_paper_card(WARN_BG_PAPER, WARN_BORDER_PAPER)
	_refusal_strip.name = "RefusalStrip"
	var ref_row := _UI.hbox(_refusal_strip, 6, "", true)
	var warn_tex: Texture2D = UiSymbols.tex("status_warn", colourblind)
	if warn_tex != null:
		var wic: TextureRect = _UI.tex_rect(ref_row, warn_tex, Vector2(18, 18))
		wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refusal_label = _make_label(_strip_ascii_prefix(_refusal_text) if _refusal_text != "" else "", 15, AMBER_PAPER, true)
	_refusal_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ref_row.add_child(_refusal_label)
	_refusal_strip.visible = _refusal_text != ""
	vb.add_child(_refusal_strip)
	var row := _UI.hbox(vb, 12)
	var summary_text: String = _footer_summary_text()
	var sum_rtxt: RichTextLabel = _UI.rtxt(
		row, _footer_summary_bbcode(summary_text), 14 if is_cmp else 15, BONE_WOOD, true, "FooterSummaryRich", true, summary_text
	)
	sum_rtxt.theme_type_variation = &"WoodRichText"
	sum_rtxt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var primary_btn := _build_primary_footer_button()
	primary_btn.name = "PrimaryActionBtn"
	primary_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var p_ic: Texture2D = (
		_template_icon_tex(_find_template(selected_template_id))
		if tab_idx == TAB_DRAW
		else (UiSymbols.ornament_tex("seal_jade") if tab_idx == TAB_PATTERNS else Illustrated.tex(_ICON_PHU_BAO))
	)
	if p_ic != null:
		primary_btn.icon = p_ic
		primary_btn.add_theme_constant_override(&"icon_max_width", 16)
	row.add_child(primary_btn)
	_zone_stops.append(primary_btn)
	return pnl


func _footer_summary_text() -> String:
	if _footer_reply_text != "":
		return _footer_reply_text
	match tab_idx:
		TAB_DRAW:
			return _t_or(
				"ui.talisman.footer.draw_summary",
				"Ink {ink} stones ({before} → {after}) · Success {pct}% · Sets season focus",
				{
					"ink": _fmt_stones(_preview.get("ink", 0)),
					"before": _fmt_stones(_preview.get("stones_before", view.get("stones", 0))),
					"after": _fmt_stones(_preview.get("stones_after", view.get("stones", 0))),
					"pct": "%.1f" % float(_preview.get("success_pct", 0.0))
				}
			)
		TAB_PATTERNS:
			return _t("ui.talisman.footer.patterns")
		TAB_SEAL:
			if view.get("sealing_job", null) is Dictionary:
				var sj: Dictionary = view.get("sealing_job") as Dictionary
				return _t(
					"ui.talisman.footer.active_sealing",
					{
						"cur": int(sj.get("current_season_num", 1)),
						"total": int(sj.get("total_seasons", 2)),
						"ink": _fmt_stones(sj.get("reserved_ink", 0))
					}
				)
			return _t(
				"ui.talisman.footer.seal",
				{
					"seasons": int(_seal_preview.get("seasons", 2)),
					"ink": _fmt_stones(_seal_preview.get("ink", 0)),
					"before": _fmt_stones(_seal_preview.get("stones_before", view.get("stones", 0))),
					"after": _fmt_stones(_seal_preview.get("stones_after", view.get("stones", 0))),
					"pct": "%.1f" % float(_seal_preview.get("success_pct", 0.0)),
				}
			)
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
			var btn := _make_button(
				_t("ui.talisman.set_focus_btn"),
				func():
					if is_look_only:
						show_refusal(_look_only_reason())
						return
					if bool(_preview.get("focus_low_warn", false)):
						show_refusal(_t("ui.talisman.refusal.focus_low"))
						return
					if not bool(_preview.get("ok", false)):
						show_refusal(str(_preview.get("reason", _t("ui.talisman.refusal.cannot_inscribe"))))
						return
					play_talisman_ritual_vfx(false)
					focus_selected.emit("draw_talisman", current_draw_params())
			)
			btn.disabled = not can_set
			TooltipLayer.set_tip(btn, _t("ui.talisman.set_focus_tip"))
			return btn
		TAB_PATTERNS:
			var pd: Dictionary = _find_pattern(selected_pattern_id)
			var st: String = str(pd.get("status", "codex_only"))
			if st == "in_bag":
				var iid: String = str(pd.get("item_id", ""))
				var btn := _make_button(
					_t("ui.talisman.learn_pattern_btn"),
					func():
						if is_look_only:
							show_refusal(_look_only_reason())
							return
						play_talisman_ritual_vfx(false)
						action_requested.emit("learn_talisman_pattern", [iid])
				)
				btn.disabled = is_look_only or _busy_job or iid == ""
				return btn
			if st == "known":
				var is_pb: bool = str(pd.get("kind", "")) == "phu_bao"
				var lbl: String = _t("ui.talisman.open_seal_btn") if is_pb else _t("ui.talisman.open_draw_btn")
				return _make_button(
					lbl,
					func():
						if is_pb:
							selected_seal_tier = clampi(int(pd.get("tier", 2)), 2, maxi(2, _max_tier()))
							select_tab(TAB_SEAL)
						else:
							_open_template_in_draw(str(pd.get("target_id", "")))
				)
			var dis := _make_button(
				_t("ui.talisman.pattern_not_owned_btn"),
				func(): show_refusal(_t("ui.talisman.refusal.acquire_pattern_first"))
			)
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
			var btn := _make_button(_t("ui.talisman.seal_modal_trigger"), func(): open_confirm_seal_modal())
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
	var card := _UI.panel(center, null, "ConfirmSealCard")
	var card_sb := _UI.sb(Color("#E3D4AE"), Color("#5E4316"), 3, 6, 16)
	_UI.ctl(
		card,
		{"sb": card_sb, "min": Vector2(minf(680.0, maxf(480.0, (layout_w if layout_w > 0.0 else 1280.0) - 80.0)), 0)}
	)
	var outer := _UI.vbox(card, 10)
	Illustrated.brass_section_header(
		outer, _t("ui.talisman.confirm_seal_title"), UiSymbols.ornament_tex("seal_vermilion")
	)
	var sc := _UI.scroll(
		outer, "", ScrollContainer.SCROLL_MODE_DISABLED, ScrollContainer.SCROLL_MODE_AUTO, false, false
	)
	_UI.style_scrollbar(sc.get_v_scroll_bar())
	sc.custom_minimum_size = Vector2(0, 320 if is_compact_layout() else 420)
	var vb := _UI.vbox(sc, 8, "", true)

	# Requirements & before -> after table
	vb.add_child(
		_make_label(
			_t(
				"ui.talisman.modal.treasure_line",
				{
					"tier": int(_seal_preview.get("tier", 2)),
					"art": str(_seal_preview.get("sealed_art_name", "")),
					"elem": str(_seal_preview.get("sealed_element_name", _t("ui.talisman.elementless")))
				}
			),
			16,
			INK_PAPER,
			true
		)
	)
	(
		vb
		. add_child(
			_make_label(
				_t(
					"ui.talisman.modal.before_after",
					{
						"seasons": int(_seal_preview.get("seasons", 2)),
						"age0": "%.2f" % float(_seal_preview.get("age_before", 0.0)),
						"age1": "%.2f" % float(_seal_preview.get("age_after", 0.0)),
						"life": "%.1f" % float(_seal_preview.get("lifespan_after", 0.0)),
						"s0": _fmt_stones(_seal_preview.get("stones_before", 0)),
						"s1": _fmt_stones(_seal_preview.get("stones_after", 0)),
						"ink": _fmt_stones(_seal_preview.get("ink", 0)),
						"stacks": Array(_seal_preview.get("materials", [])).size(),
						"vs": int(_seal_preview.get("v_struct", 0)),
						"vr": int(_seal_preview.get("v_req", 0)),
					}
				),
				15,
				INK_PAPER
			)
		)
	)
	(
		vb
		. add_child(
			_make_label(
				_t(
					"ui.talisman.modal.expected_outcome",
					{
						"pct": "%.1f" % float(_seal_preview.get("success_pct", 0.0)),
						"cpb": "%.2f" % float(_seal_preview.get("c_pb", 3.0)),
						"mpb": "%.1f" % float(_seal_preview.get("m_pb", 45.0)),
						"xps": int(_seal_preview.get("xp_success", 0)),
						"xpf": int(_seal_preview.get("xp_fail", 0)),
					}
				),
				15,
				_good_ink(),
				true
			)
		)
	)

	# Worst risk band
	var risk_box := _make_paper_card(WARN_BG_PAPER, WARN_BORDER_PAPER)
	risk_box.add_child(
		_make_label(
			_t(
				"ui.talisman.modal.worst_risk",
				{
					"pen": int(_seal_preview.get("exhaustion_penalty_pct", -30)),
					"succ": int(_seal_preview.get("exhaustion_success", 4)),
					"fail": int(_seal_preview.get("exhaustion_fail", 2))
				}
			),
			15,
			AMBER_PAPER,
			true
		)
	)
	vb.add_child(risk_box)

	# All 7 Stop Triggers
	vb.add_child(_make_label(_t("ui.talisman.modal.stop_triggers_title"), 15, INK_PAPER, true))
	var triggers: Array = Array(_seal_preview.get("stop_triggers", []))
	for idx in range(triggers.size()):
		vb.add_child(_make_label("%d. %s" % [idx + 1, str(triggers[idx])], 14, INK_PAPER_MUTED))

	# Pinned Footer Buttons: Cancel (default focus) + SOLE Cinnabar CommitButton
	var btn_row := _UI.hbox(outer, 12)
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	var cancel_btn := _make_button(_t("ui.talisman.cancel_esc_btn"), func(): close_confirm_seal_modal())
	cancel_btn.name = "ConfirmSealCancelBtn"
	btn_row.add_child(cancel_btn)
	var commit_btn := _make_button(
		_t("ui.talisman.confirm_seal_btn"),
		func():
			confirm_seal_open = false
			play_talisman_ritual_vfx(true)
			var seal_params: Dictionary = current_seal_params()
			var preflight_ctx: Dictionary = {
				"action_id": "seal_phu_bao",
				"seasons": int(seal_params.get("seasons", maxi(2, selected_seal_tier))),
				"tier": int(seal_params.get("tier", selected_seal_tier)),
				"art_id": str(seal_params.get("art_id", selected_art_id)),
			}
			action_requested.emit("multi_begin", ["seal_phu_bao", seal_params, preflight_ctx])
	)
	commit_btn.name = "ConfirmSealCommitBtn"
	commit_btn.theme_type_variation = &"CommitButton"
	var seal_btn_ic: Texture2D = UiSymbols.ornament_tex("seal_vermilion")
	if seal_btn_ic != null:
		commit_btn.icon = seal_btn_ic
		commit_btn.add_theme_constant_override(&"icon_max_width", 16)
	btn_row.add_child(commit_btn)
	cancel_btn.focus_next = NodePath("../ConfirmSealCommitBtn")
	cancel_btn.focus_previous = NodePath("../ConfirmSealCommitBtn")
	cancel_btn.focus_neighbor_left = NodePath("../ConfirmSealCommitBtn")
	cancel_btn.focus_neighbor_right = NodePath("../ConfirmSealCommitBtn")
	cancel_btn.focus_neighbor_top = NodePath(".")
	cancel_btn.focus_neighbor_bottom = NodePath(".")
	commit_btn.focus_next = NodePath("../ConfirmSealCancelBtn")
	commit_btn.focus_previous = NodePath("../ConfirmSealCancelBtn")
	commit_btn.focus_neighbor_left = NodePath("../ConfirmSealCancelBtn")
	commit_btn.focus_neighbor_right = NodePath("../ConfirmSealCancelBtn")
	commit_btn.focus_neighbor_top = NodePath(".")
	commit_btn.focus_neighbor_bottom = NodePath(".")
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


func _build_item_tile(icon_path: String, item_name: String, rarity: int, tile_px: int = 56) -> Control:
	var frame := PanelContainer.new()
	var outer_px: int = maxi(32, tile_px)
	var inner_px: int = maxi(24, outer_px - 8)
	_UI.ctl(frame, {"min": Vector2(outer_px, outer_px), "sfh": Control.SIZE_SHRINK_BEGIN, "sfv": Control.SIZE_SHRINK_CENTER})
	frame.clip_contents = true
	var st: Dictionary = LinkStyle.style_of("item", str(clampi(rarity, 1, 6)), "wood")
	var border_col: Color = st.get("colour", Color("#C9A25A")) if st.get("colour", null) is Color else Color("#C9A25A")
	var sb := _UI.sb(TILE_GROUND, border_col, 2, 4, 2)
	frame.add_theme_stylebox_override("panel", sb)
	if icon_path != "" and ResourceLoader.exists(icon_path):
		var tr_node := TextureRect.new()
		tr_node.texture = load(icon_path) as Texture2D
		tr_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr_node.custom_minimum_size = Vector2(inner_px, inner_px)
		frame.add_child(tr_node)
		TooltipLayer.set_tip(frame, item_name)
	else:
		var ph := Control.new()
		ph.custom_minimum_size = Vector2(inner_px, inner_px)
		ph.clip_contents = true
		var stripes := TextureRect.new()
		stripes.texture = PlaceholderArt.texture()
		stripes.stretch_mode = TextureRect.STRETCH_TILE
		stripes.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		stripes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stripes.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ph.add_child(stripes)
		var ph_lbl := _UI.lbl(ph, "PLACEHOLDER", 9, PlaceholderArt.MAGENTA, false, &"", "PlaceholderLabel")
		_UI.ctl(ph_lbl, {"clip": true, "halign": HORIZONTAL_ALIGNMENT_CENTER, "valign": VERTICAL_ALIGNMENT_CENTER})
		ph_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ph_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		TooltipLayer.set_tip(ph, _t("ui.talisman.placeholder_missing_icon", {"name": item_name}))
		ph.set_meta("placeholder", true)
		frame.add_child(ph)
		frame.set_meta("placeholder", true)
	return frame


func _build_element_chip(elem: String) -> Control:
	var chip: HBoxContainer = RosewoodTheme.make_element_chip(elem, true, "", colourblind, _loc())
	# Codex P2-06: keep inline element micro-pip <= 16 px while retaining the text label.
	var ic: TextureRect = chip.find_child("ElementIcon", true, false) as TextureRect
	if ic != null:
		ic.custom_minimum_size = Vector2(16, 16)
	var meta: Dictionary = RosewoodTheme.element_meta(elem, colourblind, _loc())
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	TooltipLayer.set_tip(chip, _t("ui.talisman.element_tip", {"elem": str(meta.label)}))
	return chip


func _make_wood_bar(is_cmp: bool = false) -> PanelContainer:
	var pnl := _UI.panel(null, null, "", true)
	var sb := _UI.sb(
		Color("#23140D"),
		Illustrated.BRASS,
		1,
		4,
		8.0 if is_cmp else 10.0,
		5.0 if is_cmp else 8.0,
		2,
		Color(0.05, 0.03, 0.02, 0.35)
	)
	sb.border_width_bottom = 2
	pnl.add_theme_stylebox_override("panel", sb)
	return pnl


func _make_inline_label(text_val: String, font_px: int, color: Color) -> Label:
	var l := _UI.lbl(null, text_val, maxi(14, font_px), color)
	if color == INK_PAPER or color == INK_PAPER_MUTED:
		_UI.apply_surface_ink(l, &"paper", color == INK_PAPER_MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _make_paper_card(bg: Color, border: Color) -> PanelContainer:
	var pnl := _UI.panel(null, null, "", true)
	var sb := _UI.sb(bg, border, 1, 4, 10)
	pnl.add_theme_stylebox_override("panel", sb)
	return pnl


func _make_wood_icon_chip(
	icon_ref: String, text_val: String, color: Color, icon_px: int = 18, font_px: int = 14, pad_y: float = 4.0
) -> PanelContainer:
	var pnl := PanelContainer.new()
	var sb := _UI.sb(Color("#1A0F0A"), Illustrated.BRASS_DIM, 1, 4, 7.0, pad_y)
	pnl.add_theme_stylebox_override("panel", sb)
	var row := _UI.hbox(pnl, 6)
	var ic_tex: Texture2D = _resolve_icon_tex(icon_ref)
	if ic_tex != null:
		var ic: TextureRect = _UI.tex_rect(row, ic_tex, Vector2(icon_px, icon_px))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.lbl(row, text_val, font_px, color)
	if color == BONE_WOOD:
		_UI.apply_surface_ink(l, &"wood")
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pnl.accessibility_name = text_val
	return pnl


func _make_label(text_val: String, font_px: int, color: Color, bold: bool = false) -> Label:
	var l := _UI.wlbl(null, text_val, maxi(14, font_px), color)
	if color == INK_PAPER or color == INK_PAPER_MUTED:
		_UI.apply_surface_ink(l, &"paper", color == INK_PAPER_MUTED)
	l.add_theme_constant_override("line_spacing", 4)
	if bold:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	return l


func _make_button(label_text: String, on_click: Callable) -> Button:
	var b := _UI.btn(null, label_text, on_click, "", &"", Vector2(36, 36), null, false, 16)
	b.accessibility_name = label_text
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
	_UI.clear(_t3_col)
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


func _relatch_button(node_name: String) -> void:
	if _workbench_root == null or not is_instance_valid(_workbench_root):
		return
	var btn: Button = _workbench_root.find_child(node_name, true, false) as Button
	if btn != null and is_instance_valid(btn) and btn.toggle_mode:
		btn.set_pressed_no_signal(true)


func _cycle_zone_focus(delta: int) -> void:
	if _is_confirm_seal_modal_active() or _zone_stops.is_empty():
		return
	var cur: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var idx: int = _zone_stops.find(cur)
	var next_i: int = (idx + delta + _zone_stops.size()) % _zone_stops.size()
	var target: Control = _zone_stops[next_i] as Control
	if target != null and is_instance_valid(target):
		target.grab_focus()


func _trap_modal_tab(reverse: bool) -> void:
	if _modal_overlay == null or not is_instance_valid(_modal_overlay):
		return
	var cbtn: Control = _modal_overlay.find_child("ConfirmSealCancelBtn", true, false) as Control
	var okbtn: Control = _modal_overlay.find_child("ConfirmSealCommitBtn", true, false) as Control
	var pair: Array[Control] = []
	if cbtn != null and is_instance_valid(cbtn) and cbtn.visible:
		pair.append(cbtn)
	if okbtn != null and is_instance_valid(okbtn) and okbtn.visible:
		pair.append(okbtn)
	if pair.is_empty():
		return
	var cur: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var i: int = pair.find(cur)
	var next_i: int = (pair.size() - 1 if reverse else 0) if i == -1 else (i + (-1 if reverse else 1) + pair.size()) % pair.size()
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
		_workbench_root.offset_transform_enabled = false
		_workbench_root.offset_transform_position = Vector2.ZERO
		return
	# Shared ease-out with a container-safe rise, like every other entrance (motion review F5/F6; was linear).
	_workbench_root.modulate.a = 0.0
	_workbench_root.offset_transform_enabled = true
	_workbench_root.offset_transform_position = Vector2(0.0, UiMotion.SETTLE_PX)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_workbench_root, "modulate:a", 1.0, dur).set_custom_interpolator(UiMotion.ease_out)
	tw.tween_property(_workbench_root, "offset_transform_position", Vector2.ZERO, dur).set_custom_interpolator(
		UiMotion.ease_out
	)
	tw.chain().tween_callback(
		func():
			if is_instance_valid(_workbench_root):
				_workbench_root.offset_transform_enabled = false
	)
	_active_tweens.append(tw)


func _record_motion(
	transition_name: String, requested_sec: float, applied_sec: float, flashes_per_sec: float = 0.0
) -> void:
	last_motion_log.append(
		{
			"name": transition_name,
			"reduced_motion": is_reduced_motion(),
			"requested_ms": requested_sec * 1000.0,
			"applied_ms": applied_sec * 1000.0,
			"flashes_per_sec": flashes_per_sec
		}
	)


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
		"warnings": []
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
		"stop_triggers": []
	}


# ─────────────────────────────────────────────────────────────────────────────
# Deterministic Fixture Snapshot for Dual-Resolution Screenshots (--shots)
# ─────────────────────────────────────────────────────────────────────────────


## Builds a realistic display-only snapshot for screenshot capture (`talisman_tab1`, `talisman_tab3`, `talisman_confirm_seal`).
static func sample_view(variant: String = "default") -> Dictionary:
	var templates := [
		{
			"id": "hoa_cau",
			"name": "Hỏa Cầu Phù",
			"name_en": "Fireball Talisman",
			"category": "slotted_combat",
			"use": "combat_art",
			"element": "hoa",
			"element_name": "Hỏa",
			"tier_mode": "scaled",
			"fixed_tier": -1,
			"min_level": 0,
			"requires_pattern": false,
			"pattern_known": true,
			"owned_total": 12,
			"default_tier": 1,
			"max_tier": 2,
			"unlocked": true,
			"lock_reason": "",
			"icon_path": "res://assets/icons/items/talisman_hoa_cau.png",
			"desc": "Slotted Fireball Talisman: hurls a Fire strike at no Spiritual Power cost; damage scales with talisman tier.",
		},
		{
			"id": "kim_cuong",
			"name": "Kim Cương Phù",
			"name_en": "Diamond-Body Talisman",
			"category": "slotted_combat",
			"use": "combat_art",
			"element": "",
			"element_name": "Elementless",
			"tier_mode": "scaled",
			"fixed_tier": -1,
			"min_level": 0,
			"requires_pattern": false,
			"pattern_known": true,
			"owned_total": 6,
			"default_tier": 1,
			"max_tier": 2,
			"unlocked": true,
			"lock_reason": "",
			"icon_path": "res://assets/icons/items/talisman_kim_cuong.png",
			"desc": "Slotted Diamond-Body Talisman: raises a protective shield ward at no Spiritual Power cost; barrier strength scales with talisman tier.",
		},
		{
			"id": "liet_hoa_phu",
			"name": "Liệt Hỏa Chuẩn Bị Phù",
			"name_en": "Raging Flame Prep",
			"category": "fight_prep",
			"use": "prep_offense",
			"element": "hoa",
			"element_name": "Hỏa",
			"tier_mode": "scaled",
			"fixed_tier": -1,
			"min_level": 0,
			"requires_pattern": false,
			"pattern_known": true,
			"owned_total": 3,
			"default_tier": 1,
			"max_tier": 2,
			"unlocked": true,
			"lock_reason": "",
			"icon_path": "res://assets/icons/items/talisman_liet_hoa_phu.png",
			"desc": "Optional fight-start offense prep: empowers your Fire attacks with bonus multiplicative damage for the battle.",
		},
		{
			"id": "than_hanh",
			"name": "Thần Hành Phù",
			"name_en": "Swift-Step Talisman",
			"category": "world_utility",
			"use": "evade",
			"element": "",
			"element_name": "Elementless",
			"tier_mode": "fixed",
			"fixed_tier": 1,
			"min_level": 1,
			"requires_pattern": false,
			"pattern_known": true,
			"owned_total": 4,
			"default_tier": 1,
			"max_tier": 1,
			"unlocked": true,
			"lock_reason": "",
			"icon_path": "res://assets/icons/items/talisman_than_hanh.png",
			"desc": "Dual-use Swift-Step Talisman: grants +20 escape rating on event flee checks, or slots as a combat escape art at no Spiritual Power cost.",
		},
		{
			"id": "pha_canh",
			"name": "Phá Cảnh Phù",
			"name_en": "Realm-Breaking Talisman",
			"category": "breakthrough",
			"use": "breakthrough",
			"element": "",
			"element_name": "Elementless",
			"tier_mode": "fixed",
			"fixed_tier": 2,
			"min_level": 4,
			"requires_pattern": false,
			"pattern_known": true,
			"owned_total": 1,
			"default_tier": 2,
			"max_tier": 2,
			"unlocked": true,
			"lock_reason": "",
			"icon_path": "res://assets/icons/items/talisman_pha_canh.png",
			"desc": "Realm-Breaking Talisman: adds +5 percentage points to a pill breakthrough attempt (1 per realm step).",
		},
	]
	var hints := [
		{
			"id": "yeu_dan",
			"name": "Yêu Đan",
			"rarity": 2,
			"element": "",
			"element_name": "Elementless",
			"base_value": 40,
			"owned_qty": 3,
			"sourcing_hint": "Demon-beast hunts and regional markets."
		},
		{
			"id": "han_ngoc",
			"name": "Hàn Ngọc",
			"rarity": 2,
			"element": "thuy",
			"element_name": "Thủy",
			"base_value": 35,
			"owned_qty": 2,
			"sourcing_hint": "Cold mountain veins and northern markets."
		},
		{
			"id": "xich_dong",
			"name": "Xích Đồng",
			"rarity": 2,
			"element": "hoa",
			"element_name": "Hỏa",
			"base_value": 30,
			"owned_qty": 4,
			"sourcing_hint": "Volcanic foothills and highland mines."
		},
		{
			"id": "linh_moc_tam",
			"name": "Linh Mộc Tâm",
			"rarity": 3,
			"element": "moc",
			"element_name": "Mộc",
			"base_value": 50,
			"owned_qty": 2,
			"sourcing_hint": "Ancient spirit forests and major cities."
		},
		{
			"id": "huyen_hoang_thach",
			"name": "Huyền Hoàng Thạch",
			"rarity": 3,
			"element": "tho",
			"element_name": "Thổ",
			"base_value": 60,
			"owned_qty": 1,
			"sourcing_hint": "Deep earth quarries and sect markets."
		},
		{
			"id": "dia_hoa_tinh",
			"name": "Địa Hỏa Tinh",
			"rarity": 3,
			"element": "hoa",
			"element_name": "Hỏa",
			"base_value": 80,
			"owned_qty": 2,
			"sourcing_hint": "Lava vents and specialty trade routes."
		},
		{
			"id": "loi_kich_moc",
			"name": "Lôi Kích Mộc",
			"rarity": 4,
			"element": "moc",
			"element_name": "Mộc",
			"base_value": 120,
			"owned_qty": 0,
			"sourcing_hint": "Storm peaks and auctions (excluded from 6,000 spirit-stone shelves)."
		},
		{
			"id": "tu_kim_sa",
			"name": "Tử Kim Sa",
			"rarity": 4,
			"element": "kim",
			"element_name": "Kim",
			"base_value": 180,
			"owned_qty": 0,
			"sourcing_hint": "Desert ore veins and auctions (excluded from 6,000 spirit-stone shelves)."
		},
	]
	var fx_preview := {
		"ok": true,
		"code": "",
		"reason": "",
		"template_id": "hoa_cau",
		"template_name": "Hỏa Cầu Phù",
		"tier": 1,
		"min_rarity": 2,
		"element": "hoa",
		"element_name": "Hỏa",
		"requires_catalyst": true,
		"smart_default_used": true,
		"success_pct": 78.4,
		"p_draw": 0.784,
		"success_breakdown":
		{
			"total": 78.4,
			"steps":
			[
				{"op": "base", "label": "Way of Talismans L5 + Soul + Water", "value": 66.4},
				{"op": "add", "label": "Home Spirit-Brush Altar L3", "value": 12.0}
			]
		},
		"ink": 34,
		"ink_fail_refund": 17,
		"ink_breakdown":
		{
			"total": 34.0,
			"steps":
			[
				{"op": "base", "label": "Base Ink", "value": 42.0},
				{"op": "add", "label": "Altar + Water discount", "value": -8.0}
			]
		},
		"stones_before": 1480,
		"stones_after": 1446,
		"materials": [{"id": "m_yd", "name": "Yêu Đan", "qty": 2, "value": 80}],
		"catalyst": {"id": "m_xd", "name": "Xích Đồng", "qty": 1, "value": 30},
		"v_struct": 80,
		"v_req": 55,
		"v_cat": 30,
		"v_cat_req": 11,
		"surplus_lt": 25,
		"origin_split_warn": true,
		"r4_shelf_cap_warn": false,
		"focus_low_warn": false,
		"focus_yield_pct": 100,
		"yield_base": 6,
		"allow_bonus_yield": true,
		"expected_yield": 7.38,
		"xp_success": 50,
		"xp_fail": 25,
		"payload_summary": "Fire Strike · Power ×2.6 · No Spiritual Power · 3.0s CD",
		"warnings": [],
	}
	var fx_seal := {
		"ok": true,
		"code": "",
		"reason": "",
		"unlocked": variant != "locked_tab3",
		"gates":
		{
			"realm_ok": variant != "locked_tab3",
			"skill_ok": true,
			"skill_required": 5,
			"skill_current": 5,
			"pattern_any_ok": true
		},
		"tier": 2,
		"min_rarity": 3,
		"sealed_art_id": "fire_bolt",
		"sealed_art_name": "Crimson Lotus Flame",
		"sealed_element": "hoa",
		"sealed_element_name": "Hỏa",
		"seasons": 2,
		"ink": 420,
		"v_req": 1200,
		"v_struct": 1200,
		"v_cat": 240,
		"v_cat_req": 240,
		"surplus_lt": 0,
		"materials": [{"id": "m_dht", "name": "Địa Hỏa Tinh", "qty": 15, "value": 1200}],
		"catalyst": {"id": "m_dht_c", "name": "Địa Hỏa Tinh", "qty": 3, "value": 240},
		"smart_default_used": true,
		"origin_split_warn": false,
		"r4_shelf_cap_warn": false,
		"focus_low_warn": false,
		"focus_yield_pct": 100,
		"success_pct": 64.5,
		"success_breakdown":
		{"total": 64.5, "steps": [{"op": "base", "label": "Phù Đạo L5 + Altar L3", "value": 64.5}]},
		"c_pb": 3.55,
		"m_pb": 51.8,
		"sealed_l4_pts": 15,
		"charges": 3,
		"uses_per_fight": 1,
		"xp_success": 150,
		"xp_fail": 75,
		"exhaustion_success": 4,
		"exhaustion_fail": 2,
		"exhaustion_penalty_pct": -30,
		"stones_before": 1480,
		"stones_after": 1060,
		"age_before": 42.0,
		"age_after": 42.5,
		"lifespan_after": 240.0,
		"ends_year": 43,
		"gap_risk_table":
		[
			{
				"gap": 0,
				"wielder_realm_name": "Kết Đan",
				"windup_s": 0.0,
				"qi_share_pct": 0.0,
				"blood_ratio_pct": 50.0
			},
			{
				"gap": 1,
				"wielder_realm_name": "Trúc Cơ",
				"windup_s": 1.25,
				"qi_share_pct": 8.0,
				"blood_ratio_pct": 50.0
			},
			{
				"gap": 2,
				"wielder_realm_name": "Luyện Khí",
				"windup_s": 2.00,
				"qi_share_pct": 16.0,
				"blood_ratio_pct": 50.0
			}
		],
		"stop_triggers":
		[
			"Player Stop latched on the World Map (Esc / B)",
			"Blocking world event or decision card requires attention",
			"Lifespan danger or aging threshold reached mid-sealing",
			"Hostile ambush, duel, or severe injury interrupts the workshop",
			"Workshop venue becomes unavailable or abandoned",
			"Escrow integrity or solvency broken before completion",
			"Character death ends the sealing job immediately"
		],
		"whitelisted_arts":
		[
			{
				"id": "fire_bolt",
				"name": "Crimson Lotus Flame",
				"element": "hoa",
				"element_name": "Hỏa",
				"c_art": 3.0,
				"c_pb": 3.55,
				"technique_name": "Blazing Lotus Scripture"
			}
		],
		"excluded_arts":
		[{"id": "spirit_ward", "name": "Jade Aegis Ward", "reason": "ward arts cannot be sealed into a Phù Bảo"}],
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
		"venue":
		{
			"kind": "altar",
			"label": "Home Spirit-Brush Altar L3 (+12% success, -9% ink)",
			"non_stacking_note": "Home Altar and Sect Hall do not stack; using stronger Home Altar."
		},
		"skill": {"id": "phu_luc", "level": 5, "max_level": 9, "xp": 45, "next_xp": 100},
		"stats":
		{"than_hon": 68.0, "thuy_purity": 62.0, "khi_van": 55.0, "talisman_power_pct": 12.0, "has_calligrapher": true},
		"exhaustion_seasons": 0,
		"exhaustion_penalty_pct": -30,
		"focus_yield_share": 1.0,
		"focus_yield_pct": 100,
		"focus_low": false,
		"stones": 1480,
		"realm_index": 1 if variant == "locked_tab3" else 2,
		"realm_name": "Trúc Cơ" if variant == "locked_tab3" else "Kết Đan",
		"age": 42.0,
		"lifespan": 240.0,
		"year": 42,
		"blocker": {"kind": "none", "reason": ""},
		"look_only": false,
		"sealing_job": null,
		"templates": templates,
		"patterns":
		{
			"known_count": 2,
			"total_count": 4,
			"entries":
			[
				{
					"id": "suc_dia",
					"name": "Súc Địa Phù Pattern",
					"kind": "slip",
					"target_id": "suc_dia",
					"tier": 2,
					"rarity": 3,
					"status": "in_bag",
					"item_id": "pat_sd",
					"qty": 1,
					"desc": "Unlocks Earth-Shrinking Talisman.",
					"sourcing_hint": "Sect pavilions and ruin vaults."
				},
				{
					"id": "phu_bao_t2",
					"name": "Phù Bảo Seal Pattern — Core Formation (T2)",
					"kind": "phu_bao",
					"target_id": "phu_bao_t2",
					"tier": 2,
					"rarity": 4,
					"status": "known",
					"item_id": "",
					"qty": 0,
					"desc": "Unlocks Tier 2 Phù Bảo sealing.",
					"sourcing_hint": "Sect Talisman Hall vaults."
				},
				{
					"id": "phu_bao_t3",
					"name": "Phù Bảo Seal Pattern — Nascent Soul (T3)",
					"kind": "phu_bao",
					"target_id": "phu_bao_t3",
					"tier": 3,
					"rarity": 5,
					"status": "known",
					"item_id": "",
					"qty": 0,
					"desc": "Unlocks Tier 3 Phù Bảo sealing.",
					"sourcing_hint": "Grand auctions."
				},
				{
					"id": "phu_bao_t4",
					"name": "Phù Bảo Seal Pattern — Deity Transformation (T4)",
					"kind": "phu_bao",
					"target_id": "phu_bao_t4",
					"tier": 4,
					"rarity": 6,
					"status": "codex_only",
					"item_id": "",
					"qty": 0,
					"desc": "Unlocks Tier 4 Phù Bảo sealing.",
					"sourcing_hint": "Deity Transformation ruins."
				},
			],
		},
		"materials":
		[
			{
				"id": "m_yd",
				"template": "yeu_dan",
				"name": "Yêu Đan",
				"kind": "material",
				"element": "",
				"rarity": 2,
				"base_value": 40,
				"qty": 3,
				"is_forbidden": false
			},
			{
				"id": "m_xd",
				"template": "xich_dong",
				"name": "Xích Đồng",
				"kind": "material",
				"element": "hoa",
				"rarity": 2,
				"base_value": 30,
				"qty": 4,
				"is_forbidden": false
			},
			{
				"id": "m_ore",
				"template": "linh_thach_khoang",
				"name": "Linh Thạch Khoáng",
				"kind": "material",
				"element": "",
				"rarity": 1,
				"base_value": 8,
				"qty": 5,
				"is_forbidden": true
			}
		],
		"pouch":
		{
			"slotted_combat":
			[
				{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "tier": 1, "owned_qty": 12, "uses_per_fight": 3},
				{"template": "kim_cuong", "name": "Kim Cương Phù", "tier": 1, "owned_qty": 6, "uses_per_fight": 3}
			],
			"slot_cap": 3,
			"fight_stock_cap": 3,
			"slotted_phu_bao": {},
			"held_prep": [{"template": "liet_hoa_phu", "name": "Liệt Hỏa Chuẩn Bị Phù", "tier": 1, "qty": 3}],
			"held_utilities": [{"template": "than_hanh", "name": "Thần Hành Phù", "qty": 4}]
		},
		"material_hints": hints,
	}
