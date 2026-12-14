class_name BeastsWindow
extends GameWindow
## Spirit Beasts & Spirit Insects management panel (Z6 Side Panel, width 0.62;
## design/ux/beasts-window.md, AC-BW-01..13, AC-SB-15).
##
## Strictly stateless presentation view (ADR-0006): holds zero simulation objects,
## never imports WorldDB or reads live state directly, receives a pure-peek
## GameQuery.beasts() deep copy in [method show_view], emits [signal GameWindow.action_requested],
## [signal material_picker_requested], [signal pin_requested], and [signal GameWindow.open_requested].
## All tooltips use [TooltipLayer.set_tip] exclusively (zero built-in tooltip_text, ADR-0005),
## all ScrollContainers enforce SCROLL_MODE_SHOW_NEVER (zero horizontal scrollbars),
## all unpainted portraits/icons use [PlaceholderArt], and all AccessKit live regions use
## Godot 4.7.1 [enum AccessibilityServer.AccessibilityLiveMode].

## Active tab switched ("beasts" | "insects").

signal tab_selected(tab_key: String)
## Player clicked [Advance Realm…] or [Devouring Evolution…]; host checks not resolving and opens Z7 picker.
signal material_picker_requested(target_kind: String, target_id: String)
## Player toggled Outliner pin (`beast_id` or `"colony:" + colony_id`).
signal pin_requested(pin_id: String, pin_on: bool)
## Player triggered a UI toast (e.g. Cap #17 auto-bench or Outliner full).
signal toast_requested(text: String)
## Player requested a Z7 Natal Decision Window (`kind`: "bind_natal" | "natal_unbind_release").
signal natal_decision_requested(spec: Dictionary)

const _RefiningWindow := preload("res://src/ui/windows/refining_window.gd")

const TAB_BEASTS := "beasts"
const TAB_INSECTS := "insects"
const COMPACT_WIDTH := 1500.0
const SIDE_WIDTH := 420
const RESOLVE_NOTICE_DELAY_MS := 300
const REFUSAL_NOTE_MS := 2000

## Art Bible §4 & beasts-window.md §12 dark-tinted State Pill plates (bone #E8D9B5 16 px text).
const PILL_CINNABAR := Color("#84191B")
const PILL_JADE := Color("#14523B")
const PILL_LAPIS := Color("#1F4580")
const PILL_GILT := Color("#5E4316")
const PILL_WOOD := Color("#2A1A12")
const DARK_TILE_BG := Color("#1E2227")
const WARM_INK_SHADOW := Color("#1A100B")
const LIFESPAN_AMBER := Color("#6E4600")
const DISABLED_PAPER_BG := Color("#D6C59E")
const DISABLED_PAPER_INK := Color("#4A3A2A")

## Window config from ui_windows.json.
var cfg: Dictionary = {}
## Optional layout width override (<= 0 reads viewport width); used by tests and layout checks.
var layout_w: float = 0.0
## Reduced motion flag (also checks DisplayServer.accessibility_should_reduce_animation() == 1).
var reduced_motion: bool = false
## Colourblind mode flag (PlayerSettings.colourblind == "red_green").
var colourblind: bool = false
## Optional injectable OS reduced-motion probe returning tri-state int (-1, 0, 1).
var os_reduce_animation_probe: Callable = Callable()
## Set of currently pinned companion IDs (`beast_id` or `"colony:" + colony_id`), injected by host.
var pinned_ids: Dictionary = {}
## Optional read-only Spirit Beast synergy & monster-core feed view reader:
## func() -> Dictionary (GameQuery.beast_synergy_and_feed_view).
var synergy_feed_reader: Callable = Callable()

var _tab: String = TAB_BEASTS
var _selected_beast_id: String = ""
var _selected_colony_id: String = ""
var _editing_nickname_for: String = ""
var _nickname_input: LineEdit = null
var _search_text: String = ""
var _search_input: LineEdit = null
var _armed_confirm: Dictionary = {}  # {key, action, args, title, text, commit_label, spends_season}
var _cull_chooser_for: String = ""  # colony_id with open Cull inline chooser
var _cull_keep_count: int = 1
var _busy: bool = false
var _busy_since_ms: int = -1
var _busy_notice_shown: bool = false
var _busy_banner: PanelContainer = null
var _refusal_text: String = ""
var _refusal_until_ms: int = 0
var _refusal_banner: PanelContainer = null
var _local_modal: PanelContainer = null  # fallback Z7 Natal Decision modal when no external Z7 host handles it
var _local_modal_spec: Dictionary = {}
var _local_modal_opener: Control = null
var _first_focus_ctl: Control = null
var _last_build_usec: int = 0
var _family_portrait_paths: Dictionary = {}
var _insect_icon_paths: Dictionary = {}
var _art_catalogues_loaded: bool = false
var _vfx_tracked: bool = false
var _tracked_beast_stages: Dictionary = {}
var _tracked_colony_tiers: Dictionary = {}
var _sf_cache: Dictionary = {}
var _selected_feed_item_by_beast: Dictionary = {}  # beast_id -> chosen item_id for Feed Monster Core


func _init() -> void:
	super._init()
	name = "BeastsWindow"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_reply_text.accessibility_live = AccessibilityServer.LIVE_POLITE


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)


## Window kind identifier for WindowHost routing (`"beasts"`).
func kind() -> String:
	return "beasts"


## Refreshes localized companion headers, tabs, and rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Localized title for the Companions (Spirit Beasts & Spirit Insects) window.
func window_title(_v: Dictionary) -> String:
	return _t("ui.fight.companions") if is_compact_layout() else _t("ui.beasts.companions_spirit_beasts_spirit_insects")


## True when compact single-column vertical fold (`<= 1500 px`, e.g. 1280×720) is active.
func is_compact_layout() -> bool:
	if compact:
		return true
	var vw: float = layout_w
	if vw <= 0.0 and is_inside_tree():
		vw = get_viewport_rect().size.x
	var thresh: float = float(cfg.get("compact_width", COMPACT_WIDTH))
	return vw > 0.0 and vw <= thresh


## True when Reduced Motion is active via setting OR Godot 4.7.1 tri-state OS query (`== 1`).
func is_reduced_motion() -> bool:
	return _UI.is_reduced_motion(reduced_motion, os_reduce_animation_probe)


## Central motion duration resolver: returns 0.0 under Reduced Motion.
func motion_duration(normal_sec: float) -> float:
	return 0.0 if is_reduced_motion() else maxf(0.0, normal_sec)


## Current active tab key ("beasts" | "insects").
func current_tab() -> String:
	return _tab


## Last `_build()` execution duration in milliseconds (for performance assertions).
func last_build_ms() -> float:
	return float(_last_build_usec) / 1000.0


## Switches active tab ("beasts" | "insects"), clearing inline confirm/chooser state.
func set_tab(tab_key: String) -> void:
	var norm: String = TAB_INSECTS if tab_key == TAB_INSECTS else TAB_BEASTS
	if _tab == norm:
		return
	_tab = norm
	_armed_confirm = {}
	_cull_chooser_for = ""
	_editing_nickname_for = ""
	_rebuild_in_place()
	tab_selected.emit(_tab)


## Selects a specific companion (`target_kind`: "beast" | "colony") and switches to its tab.
func select_companion(target_kind: String, target_id: String) -> void:
	if target_kind == "colony":
		_tab = TAB_INSECTS
		_selected_colony_id = target_id
	else:
		_tab = TAB_BEASTS
		_selected_beast_id = target_id
	_armed_confirm = {}
	_cull_chooser_for = ""
	_editing_nickname_for = ""
	_rebuild_in_place()


## Marks the window busy while an off-thread BackgroundCall runs. Shows `"The world turns…"` after 300 ms.
func set_busy(on: bool, elapsed_ms_override: int = -1) -> void:
	_busy = on
	if not on:
		_busy_since_ms = -1
		_busy_notice_shown = false
	else:
		if _busy_since_ms < 0:
			_busy_since_ms = Time.get_ticks_msec()
		_busy_notice_shown = (
			elapsed_ms_override >= RESOLVE_NOTICE_DELAY_MS
			if elapsed_ms_override >= 0
			else (Time.get_ticks_msec() - _busy_since_ms) >= RESOLVE_NOTICE_DELAY_MS
		)
	if not view.is_empty():
		_rebuild_in_place()


## True while the busy banner `"The world turns…"` is visible (>= 300 ms into a BackgroundCall).
func shows_busy_notice() -> bool:
	return (
		_busy
		and _busy_notice_shown
		and _busy_banner != null
		and is_instance_valid(_busy_banner)
		and _busy_banner.visible
	)


## Shows an action refusal in B4 Reply strip (LIVE_ASSERTIVE) and a 2000 ms Refusal note banner.
func show_refusal(msg: String) -> void:
	_refusal_text = msg
	_refusal_until_ms = Time.get_ticks_msec() + REFUSAL_NOTE_MS
	_reply_text.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	show_reply([msg])
	if _refusal_banner != null and is_instance_valid(_refusal_banner):
		var rl: Label = _refusal_banner.find_child("RefusalLabel", true, false) as Label
		if rl != null:
			rl.text = _strip_warn_prefix(msg)
		_refusal_banner.visible = msg != ""
	elif not view.is_empty():
		_rebuild_in_place()


## Returns the currently open fallback Z7 Natal Decision modal (or null).
func local_decision_modal() -> PanelContainer:
	return _local_modal if (_local_modal != null and is_instance_valid(_local_modal) and _local_modal.visible) else null


## True when any inline state (nickname edit, local Natal modal, inline confirm, inline chooser) is active.
func has_inline_state() -> bool:
	return (
		_editing_nickname_for != ""
		or local_decision_modal() != null
		or not _armed_confirm.is_empty()
		or _cull_chooser_for != ""
	)


## EscRouter unwind inside BeastsWindow (one step per press):
## 1. Active text/IME nickname edit -> blur & revert
## 2. Open local Z7 Natal modal -> cancel & restore focus
## 3. Open inline confirm / Cull chooser -> disarm & collapse
func cancel_inline() -> bool:
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if (
		_editing_nickname_for != ""
		or (owner_ctl != null and (owner_ctl is LineEdit or owner_ctl is TextEdit) and is_ancestor_of(owner_ctl))
	):
		_editing_nickname_for = ""
		if owner_ctl != null and owner_ctl is LineEdit:
			owner_ctl.release_focus()
		_rebuild_in_place()
		return true
	if local_decision_modal() != null:
		_close_local_modal()
		return true
	if not _armed_confirm.is_empty():
		_armed_confirm = {}
		_rebuild_in_place()
		return true
	if _cull_chooser_for != "":
		_cull_chooser_for = ""
		_rebuild_in_place()
		return true
	return false


## Clears cross-session companion tab, selection, local modal, inline confirm/cull, and busy state on Load / New Game.
func reset_session() -> void:
	if _local_modal != null and is_instance_valid(_local_modal):
		if _local_modal.get_parent() != null:
			_local_modal.get_parent().remove_child(_local_modal)
		_local_modal.queue_free()
	_local_modal = null
	_local_modal_spec.clear()
	_local_modal_opener = null
	pinned_ids.clear()
	_tab = TAB_BEASTS
	_selected_beast_id = ""
	_selected_colony_id = ""
	_editing_nickname_for = ""
	_nickname_input = null
	_search_text = ""
	_search_input = null
	_armed_confirm.clear()
	_cull_chooser_for = ""
	_cull_keep_count = 1
	_busy = false
	_busy_since_ms = -1
	_busy_notice_shown = false
	_busy_banner = null
	_refusal_text = ""
	_refusal_until_ms = 0
	_refusal_banner = null
	_first_focus_ctl = null
	_family_portrait_paths.clear()
	_insect_icon_paths.clear()
	_art_catalogues_loaded = false
	_vfx_tracked = false
	_tracked_beast_stages.clear()
	_tracked_colony_tiers.clear()
	_sf_cache.clear()
	_selected_feed_item_by_beast.clear()
	NonCombatVfxFx.cleanup_vfx_in(self)
	super.reset_session()


## Renders the companions view from [param v], switching to the requested Beasts or Insects tab.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	if section == TAB_INSECTS or section == "insects" or section == "colonies":
		_tab = TAB_INSECTS
	elif section == TAB_BEASTS or section == "beasts":
		_tab = TAB_BEASTS
	var sel_b: String = str(v.get("selected_beast_id", ""))
	if sel_b != "":
		_selected_beast_id = sel_b
		_tab = TAB_BEASTS
	var sel_c: String = str(v.get("selected_colony_id", ""))
	if sel_c != "":
		_selected_colony_id = sel_c
		_tab = TAB_INSECTS
	if v.has("pinned_ids") and v.pinned_ids is Dictionary:
		pinned_ids = (v.pinned_ids as Dictionary).duplicate()
	_armed_confirm = {}
	_cull_chooser_for = ""
	_editing_nickname_for = ""
	super.show_view(v, section if section != TAB_BEASTS and section != TAB_INSECTS else "", is_locked)
	_detect_companion_vfx_transitions(v)


func _detect_companion_vfx_transitions(v: Dictionary) -> void:
	if bool(v.get("dead", false)) or bool(v.get("gone", false)):
		return
	var cur_beasts: Dictionary = {}
	for raw_b in Array(v.get("beasts", [])):
		if raw_b is Dictionary:
			var bd: Dictionary = raw_b as Dictionary
			var bid: String = str(bd.get("id", ""))
			if bid != "":
				cur_beasts[bid] = int(bd.get("realm_index", 0)) * 100 + int(bd.get("stage", 0))
	var cur_colonies: Dictionary = {}
	for raw_c in Array(v.get("colonies", [])):
		if raw_c is Dictionary:
			var cd: Dictionary = raw_c as Dictionary
			var cid: String = str(cd.get("id", ""))
			if cid != "":
				cur_colonies[cid] = int(cd.get("tier", 0))
	if _vfx_tracked:
		var evolved: bool = false
		for bid in cur_beasts:
			if _tracked_beast_stages.has(bid) and int(cur_beasts[bid]) > int(_tracked_beast_stages[bid]):
				evolved = true
				break
		if not evolved:
			for cid in cur_colonies:
				if _tracked_colony_tiers.has(cid) and int(cur_colonies[cid]) > int(_tracked_colony_tiers[cid]):
					evolved = true
					break
		var hatched: bool = (
			cur_beasts.size() > _tracked_beast_stages.size()
			or cur_colonies.size() > _tracked_colony_tiers.size()
		)
		if evolved:
			NonCombatVfxFx.play_beast_hatch_vfx(self, is_reduced_motion(), true)
		elif hatched:
			NonCombatVfxFx.play_beast_hatch_vfx(self, is_reduced_motion(), false)
	_vfx_tracked = true
	_tracked_beast_stages = cur_beasts
	_tracked_colony_tiers = cur_colonies


## Returns the initial focus control (active tab button or base default).
func first_focus() -> Control:
	if _first_focus_ctl != null and is_instance_valid(_first_focus_ctl):
		return _first_focus_ctl
	return super.first_focus()


func _process(_delta: float) -> void:
	if _busy and not _busy_notice_shown and _busy_since_ms >= 0:
		if Time.get_ticks_msec() - _busy_since_ms >= RESOLVE_NOTICE_DELAY_MS:
			_busy_notice_shown = true
			if _busy_banner != null and is_instance_valid(_busy_banner):
				_busy_banner.visible = true
	if _refusal_text != "" and _refusal_until_ms > 0 and Time.get_ticks_msec() >= _refusal_until_ms:
		_refusal_text = ""
		_refusal_until_ms = 0
		if _refusal_banner != null and is_instance_valid(_refusal_banner):
			_refusal_banner.visible = false


func _gui_input(event: InputEvent) -> void:
	# Right-click inside BeastsWindow is an explicit safe no-op (prevents accidental toggles/dismissals).
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		super._unhandled_input(event)
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_F and local_decision_modal() == null:
			if _search_input != null and is_instance_valid(_search_input):
				_search_input.grab_focus()
				_search_input.select_all()
				get_viewport().set_input_as_handled()
				return
		if ke.ctrl_pressed and ke.physical_keycode == KEY_TAB and local_decision_modal() == null:
			set_tab(TAB_INSECTS if _tab == TAB_BEASTS else TAB_BEASTS)
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


func _rebuild_in_place() -> void:
	var y: int = scroll.scroll_vertical
	var sy: int = _side_scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred(&"scroll_vertical", y)
	_side_scroll.set_deferred(&"scroll_vertical", sy)


func _build() -> void:
	var t0: int = Time.get_ticks_usec()
	_first_focus_ctl = null
	_busy_banner = null
	_refusal_banner = null
	_search_input = null
	_sf_cache = _resolve_synergy_feed_view(view)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	var v: Dictionary = view
	var is_comp: bool = is_compact_layout()
	add_theme_constant_override(&"separation", 4)
	header.add_theme_constant_override(&"separation", 4)
	var guard: Dictionary = Dictionary(v.get("guard", {}))
	var pt_status: String = str(guard.get("playthrough_status", "active"))
	var life_over: bool = bool(guard.get("life_over", false))
	var read_only_life: bool = life_over or pt_status == "succession" or pt_status == "ended"
	var look_only: bool = locked or bool(guard.get("look_only", false)) or read_only_life
	var focus_low: bool = (
		bool(guard.get("focus_low", false)) or float(guard.get("focus_yield_share", 1.0)) + 1e-6 < 0.50
	)
	_build_b2_header(v, is_comp, pt_status, life_over, look_only, focus_low)

	# Stale dead-beast history view (beasts-window.md §6, Open Question 4)
	if bool(v.get("dead", false)) or bool(v.get("gone", false)):
		_build_dead_beast_notice(v)
		_build_b5_bar(v)
		_last_build_usec = Time.get_ticks_usec() - t0
		return

	# Responsive split: wide (> 1500) -> B3 in use_side(420, true) + B6 in body;
	# compact (<= 1500, 1280×720) -> deterministic single-column vertical fold inside body!
	var roster_parent: VBoxContainer
	var detail_parent: VBoxContainer
	if is_comp:
		_side_scroll.visible = false
		add_theme_constant_override(&"separation", 3)
		header.add_theme_constant_override(&"separation", 3)
		var unified_g: VBoxContainer = Illustrated.ground(body, 5)
		unified_g.name = "CompactColumn"
		if _tab == TAB_INSECTS:
			_build_b2b_swarm_budget(
				Dictionary(v.get("swarm_budget", {})), Dictionary(v.get("breakdowns", {})), unified_g
			)
		roster_parent = unified_g
		detail_parent = unified_g
	else:
		use_side(SIDE_WIDTH, true)
		_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		roster_parent = Illustrated.ground(side, 5)
		roster_parent.name = "WideRosterColumn"
		detail_parent = Illustrated.ground(body, 4)
		detail_parent.name = "WideDetailColumn"
	if _tab == TAB_BEASTS:
		_build_tab_beasts(v, roster_parent, detail_parent, is_comp, look_only, focus_low, read_only_life)
	else:
		_build_tab_insects(v, roster_parent, detail_parent, is_comp, look_only, focus_low, read_only_life)
	_build_b5_bar(v)
	_last_build_usec = Time.get_ticks_usec() - t0


# --- B2 Sticky Header ------------------------------------------------------------------------------------------------


func _build_b2_header(
	v: Dictionary, is_comp: bool, pt_status: String, life_over: bool, look_only: bool, focus_low: bool
) -> void:
	var cap: Dictionary = Dictionary(v.get("capacity", {}))
	var mastery: Dictionary = Dictionary(v.get("mastery", {}))
	var vit: Dictionary = Dictionary(v.get("vitality", {}))
	var pen: Dictionary = Dictionary(v.get("pen", {}))
	var mnt: Dictionary = Dictionary(v.get("mount", {}))
	var sb_d: Dictionary = Dictionary(v.get("swarm_budget", {}))
	var bds: Dictionary = Dictionary(v.get("breakdowns", {}))

	# Busy banner ("The world turns…" after 300 ms during BackgroundCall)
	_busy_banner = _UI.panel(header, _plate_style(PILL_WOOD, Illustrated.BRASS), "BusyBanner")
	var bl := _UI.lbl(_busy_banner, _t("ui.beasts.the_world_turns"), 0, Illustrated.BONE, false, &"", "BusyLabel")
	bl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_busy_banner.visible = _busy and _busy_notice_shown

	# Transient 2000 ms Refusal Note banner (LIVE_ASSERTIVE)
	_refusal_banner = _UI.panel(header, _plate_style(PILL_CINNABAR, Illustrated.BRASS), "RefusalNote")
	var ref_row := _UI.hbox(_refusal_banner, 6)
	var ref_warn_tex: Texture2D = UiSymbols.ornament_texture("seal_vermilion")
	if ref_warn_tex != null:
		var rwic: TextureRect = _UI.tex_rect(ref_row, ref_warn_tex, Vector2(16, 16))
		rwic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rwic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rl := _UI.wlbl(
		ref_row,
		_strip_warn_prefix(_refusal_text) if _refusal_text != "" else "",
		0,
		Illustrated.BONE,
		&"",
		"RefusalLabel",
		true
	)
	rl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_refusal_banner.visible = _refusal_text != ""

	# Read-only / Look-only / Low-focus banners
	if pt_status == "succession":
		header.add_child(
			_context_banner(
				"SuccessionBanner",
				_t("ui.beasts.companions_held_for_succession_read_only"),
				PILL_WOOD,
				AccessibilityServer.LIVE_OFF
			)
		)
	elif pt_status == "ended" or life_over:
		header.add_child(
			_context_banner(
				"EndedBanner", _t("ui.beasts.life_ended_read_only"), PILL_WOOD, AccessibilityServer.LIVE_OFF
			)
		)
	elif look_only:
		header.add_child(
			_context_banner(
				"LookOnlyBanner",
				_t("ui.beasts.locked_locked_while_an_event_waits_look_only"),
				PILL_WOOD,
				AccessibilityServer.LIVE_OFF
			)
		)
	elif focus_low:
		header.add_child(
			_context_banner(
				"FocusLowBanner",
				_t("ui.beasts.season_focus_50_1_season_actions_disabled"),
				PILL_GILT,
				AccessibilityServer.LIVE_OFF
			)
		)

	# Summary strip (HFlowContainer: Ngự Thú Lv, Beast Pen status + Fading warning, Mount + Breakdown #7)
	var sum_flow := _UI.hflow(header, 10, 4, "SummaryStrip")
	var lv_group := _UI.hbox(sum_flow, 4)
	var lv_tex: Texture2D = UiSymbols.tex("win_beasts")
	if lv_tex != null:
		var lvic: TextureRect = _UI.tex_rect(lv_group, lv_tex, Vector2(15, 15))
		lvic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lvic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lv_lbl := _UI.lbl(
		lv_group,
		_t(
			"ui.beasts.ngu_thu_lv",
			{
				"p0": int(mastery.get("level", 0)),
				"p1": "%.0f" % (float(mastery.get("xp", 0.0))),
				"p2": "%.0f" % (float(mastery.get("xp_req", 100.0)))
			}
		),
		0,
		null,
		false,
		&"",
		"MasterySummary"
	)
	lv_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	(
		TooltipLayer
		. set_tip(
			lv_lbl,
			{
				"id": "beasts_mastery",
				"title": _t("ui.beasts.beast_taming_mastery_ngu_thu"),
				"fact":
				_t("ui.beasts.level", {"p0": int(mastery.get("level", 0)), "p1": int(mastery.get("max_level", 9))}),
				"summary": _t("ui.beasts.raises_taming_odds_beast_growth_colony_slots"),
			}
		)
	)

	# Beast Pen status + Fading warning
	var pstate: String = str(pen.get("state", "none"))
	var plv: int = int(pen.get("level", 0))
	if pstate == "fading":
		var fpill: PanelContainer = make_state_pill(_t("ui.beasts.beast_pen_fading"), "cinnabar", "!")
		fpill.name = "PenFadingPill"
		_UI.ctl(
			fpill,
			{
				"fm": Control.FOCUS_ALL,
				"tip":
				{
					"id": "beasts_pen_fading",
					"title": _t("ui.beasts.beast_pen_fading_2"),
					"summary": _t("ui.beasts.renew_beast_pen_upkeep_in_abode_before_losin")
				}
			}
		)
		sum_flow.add_child(fpill)
		_UI.link(sum_flow, _t("ui.beasts.renew_in_abode"), func(): open_requested.emit("abode", "", ""), "PenAbodeLink")
	else:
		var pen_group := _UI.hbox(sum_flow, 4)
		var pen_tex: Texture2D = UiSymbols.tex("win_abode")
		if pen_tex != null:
			var pic: TextureRect = _UI.tex_rect(pen_group, pen_tex, Vector2(15, 15))
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pen_btn := _UI.link(null, "", Callable(), "PenAbodeLink")
		var ptext: String = _t("ui.beasts.beast_pen_none")
		match pstate:
			"home":
				ptext = _t("ui.beasts.beast_pen_at_home_lv_active", {"p0": plv})
			"away_active":
				ptext = _t("ui.beasts.beast_pen_away_lv_active", {"p0": plv})
			"dormant":
				ptext = _t("ui.beasts.beast_pen_dormant_lv", {"p0": plv})
		pen_btn.text = ptext
		_UI.ctl(
			pen_btn,
			{
				"sfv": Control.SIZE_SHRINK_CENTER,
				"tip":
				{
					"id": "beasts_pen_status",
					"title": _t("ui.beasts.spirit_beast_pen_insect_garden_linh_thu_vien"),
					"fact": ptext,
					"summary": _t("ui.beasts.active_beast_pen_grants_1_colony_slot_dorman")
				}
			}
		)
		pen_btn.pressed.connect(func(): open_requested.emit("abode", "", ""))
		pen_group.add_child(pen_btn)

	# Mount bonus (Breakdown #7)
	var m_pct: int = int(mnt.get("bonus_pct", 0))
	var m_name: String = str(mnt.get("active_name", ""))
	var m_fb_name: String = str(mnt.get("fallback_name", ""))
	var m_fb_pct: int = int(mnt.get("fallback_pct", 0))
	var mnt_group := _UI.hbox(sum_flow, 4)
	var mnt_tex: Texture2D = UiSymbols.tex("win_places")
	if mnt_tex != null:
		var mic: TextureRect = _UI.tex_rect(mnt_group, mnt_tex, Vector2(15, 15))
		mic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mnt_lbl := _UI.lbl(
		null,
		(_t("ui.beasts.mount", {"p0": m_pct, "p1": m_name})) if m_pct > 0 else _t("ui.beasts.mount_none_0"),
		0,
		null,
		false,
		&"",
		"MountSummary"
	)
	_UI.ctl(mnt_lbl, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP, "sfv": Control.SIZE_SHRINK_CENTER})
	var mnt_lines: Array = _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("mount", {})), _loc())
	if m_fb_name != "":
		mnt_lines.append(_t("ui.beasts.fallback_mount", {"p0": m_fb_name, "p1": m_fb_pct}))
	TooltipLayer.set_tip(
		mnt_lbl,
		{
			"id": "beasts_mount_bd",
			"title": _t("ui.beasts.mount_travel_bonus"),
			"fact": "+%d%%" % m_pct,
			"summary": _t("ui.beasts.best_active_loyal_uninjured_spirit_beast_wit"),
			"lines": mnt_lines
		}
	)
	mnt_group.add_child(mnt_lbl)

	# 4 Summary Icon Tiles (single crisp 4-col row in both wide & compact so 720p leaves generous room for roster/detail)
	var tiles: GridContainer = Illustrated.grid(header, 4, 4 if is_comp else 6)
	tiles.name = "SummaryTiles"
	var b_used: int = int(cap.get("beast_used", 0))
	var b_tot: int = int(cap.get("beast_total", 1))
	var b_note: String = (
		_t("ui.beasts.over_cap")
		if bool(cap.get("over_beast_cap", false))
		else (_t("ui.beasts.full") if b_used >= b_tot else "")
	)
	var t_beasts: PanelContainer = _summary_tile(
		_t("ui.beasts.beast_slots"), "%d / %d" % [b_used, b_tot], b_note, is_comp, "win_beasts"
	)
	t_beasts.name = "TileBeastSlots"
	var b_cap_lines: Array = _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("capacity", {})), _loc())
	if bool(cap.get("has_spirit_garden", false)):
		b_cap_lines.append(_t("ui.beasts.spirit_garden_active_ceiling_1_spirit_beast"))
	TooltipLayer.set_tip(
		t_beasts,
		{
			"id": "bd_capacity_beasts",
			"title": _t("ui.beasts.spirit_beast_capacity"),
			"fact": "%d / %d" % [b_used, b_tot],
			"lines": b_cap_lines
		}
	)
	tiles.add_child(t_beasts)
	var c_used: int = int(cap.get("colony_used", 0))
	var c_tot: int = int(cap.get("colony_total", 1))
	var c_note: String = (
		_t("ui.beasts.over_cap")
		if bool(cap.get("over_colony_cap", false))
		else (_t("ui.beasts.full") if c_used >= c_tot else "")
	)
	var t_cols: PanelContainer = _summary_tile(
		_t("ui.beasts.colony_slots"), "%d / %d" % [c_used, c_tot], c_note, is_comp, "insect:thiet_khai"
	)
	t_cols.name = "TileColonySlots"
	TooltipLayer.set_tip(
		t_cols,
		{
			"id": "bd_capacity_colonies",
			"title": _t("ui.beasts.spirit_insect_colony_capacity"),
			"fact": "%d / %d" % [c_used, c_tot],
			"lines": _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("colony_capacity", {})), _loc())
		}
	)
	tiles.add_child(t_cols)
	var s_load: int = int(sb_d.get("total_load", 0))
	var s_bud: int = maxi(1, int(sb_d.get("budget", 1)))
	var s_over: bool = bool(sb_d.get("overloaded", false))
	var t_swarm: PanelContainer = _summary_tile(
		_t("ui.beasts.swarm_load"),
		"%s / %s" % [HudReadouts.stones_text(float(s_load)), HudReadouts.stones_text(float(s_bud))],
		_t("ui.beasts.overload") if s_over else "",
		is_comp,
		"tp_than_hon"
	)
	t_swarm.name = "TileSwarmLoad"
	var sw_lines: Array = _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("swarm_budget", {})), _loc())
	sw_lines.append_array(_RefiningWindow.format_breakdown_steps(Dictionary(bds.get("swarm_load", {})), _loc()))
	TooltipLayer.set_tip(
		t_swarm,
		{
			"id": "bd_swarm_budget",
			"title": _t("ui.beasts.swarm_control_budget_b_swarm_load"),
			"fact": "%s / %s Load" % [HudReadouts.stones_text(float(s_load)), HudReadouts.stones_text(float(s_bud))],
			"lines": sw_lines
		}
	)
	tiles.add_child(t_swarm)
	var vit_pct: float = float(vit.get("pct", 0.0))
	var v_mit: float = float(vit.get("v_mit", 1.0))
	var vit_mit_lbl: String = _clean_beasts_text(_t("ui.beasts.v_mit", {"p0": "%.2f" % (v_mit)}))
	var t_vit: PanelContainer = _summary_tile(
		_t("ui.char.vital_short.khi_huyet"),
		"%+.0f%%" % vit_pct,
		vit_mit_lbl,
		is_comp,
		"tp_can_cot"
	)
	t_vit.name = "TileVitality"
	var vit_lines: Array = _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("vitality", {})), _loc())
	vit_lines.append(_t("ui.beasts.scales_post_fight_injury_attrition_unfed_loy"))
	TooltipLayer.set_tip(
		t_vit,
		{
			"id": "bd_vitality",
			"title": _t("ui.beasts.companion_vitality_endurance"),
			"fact": "%+.1f%% (%s)" % [vit_pct, vit_mit_lbl],
			"lines": vit_lines
		}
	)
	tiles.add_child(t_vit)

	# Mode Constraint Banner (Cap #16 / Cap #17 / Spirit Garden)
	var mode_msgs: PackedStringArray = []
	if bool(cap.get("has_cap17", false)):
		mode_msgs.append(_t("ui.beasts.beast_soul_union_1_combat_companion_max_2_sh"))
	if bool(cap.get("has_cap16", false)):
		mode_msgs.append(_t("ui.beasts.ten_thousand_beasts_one_heart_16_1_beast_col"))
	if bool(cap.get("has_spirit_garden", false)):
		mode_msgs.append(_t("ui.beasts.spirit_garden_active_spirit_beast_slot_ceili"))
	if not mode_msgs.is_empty():
		var mbox := _UI.panel(
			header, Illustrated.recess(Illustrated.PAPER, Illustrated.BRASS, 1, 6.0, 2), "ModeConstraintBanner"
		)
		var ml := _UI.wlbl(mbox, "  ·  ".join(mode_msgs), 14)
		TooltipLayer.set_tip(
			mbox, {"id": "beasts_mode_banner", "title": _t("ui.beasts.active_companion_keystones"), "summary": ml.text}
		)

	# Tab Bar (R-3 Single Tab-Bar SSOT via WindowUiHelpers.tab_strip)
	var tab_row := _UI.hbox(header, 8, "TabBar", true)
	var tab_defs: Array = [
		{
			"id": TAB_BEASTS,
			"name": "TabBeasts",
			"label": _t("ui.beasts.spirit_beasts", {"p0": b_used, "p1": b_tot}),
			"icon_id": "win_beasts",
			"a11y": _t(
				"ui.beasts.spirit_beasts_of",
				{"p0": b_used, "p1": b_tot, "p2": (", " + _t("ui.dao_do.selected")) if _tab == TAB_BEASTS else ""}
			),
		},
		{
			"id": TAB_INSECTS,
			"name": "TabInsects",
			"label": _t("ui.beasts.spirit_insects", {"p0": c_used, "p1": c_tot}),
			"icon": "res://assets/icons/insects/thiet_khai.png",
			"a11y": _t(
				"ui.beasts.spirit_insects_of",
				{"p0": c_used, "p1": c_tot, "p2": (", " + _t("ui.dao_do.selected")) if _tab == TAB_INSECTS else ""}
			),
		},
	]
	var strip: Control = WindowUiHelpers.tab_strip(tab_row, tab_defs, _tab, set_tab, is_comp)
	var btn_map: Dictionary = Dictionary(strip.get_meta(&"tab_buttons", {}))

	# Step 13b Total Seasonal Feed Summary pill with Breakdown #5 on right of tab bar
	var tot_feed: int = int(v.get("total_seasonal_feed_lt", 0))
	var has_lt_icon: bool = UiSymbols.tex("lt") != null
	var tot_feed_lbl: String = _t("ui.beasts.seasonal_upkeep_lt", {"p0": HudReadouts.stones_text(float(tot_feed))})
	if has_lt_icon:
		tot_feed_lbl = tot_feed_lbl.replace(" LT", "")
	var feed_btn := _UI.btn(
		tab_row,
		tot_feed_lbl,
		Callable(),
		"TotalFeedBreakdownBtn",
		&"TextButton"
	)
	feed_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	feed_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_set_btn_icon(feed_btn, "lt", 16)
	var feed_lines: Array = [_clean_beasts_text(_t("ui.beasts.step_13b_payment_order_1_natal_spirit_beast"))]
	feed_lines.append_array(_RefiningWindow.format_breakdown_steps(Dictionary(bds.get("feed", {})), _loc()))
	(
		TooltipLayer
		. set_tip(
			feed_btn,
			{
				"id": "bd_total_feed",
				"title": _clean_beasts_text(_t("ui.beasts.seasonal_companion_upkeep_f4_f5")),
				"fact":
				_t(
					"ui.beasts.linh_thach_season_feed_cut",
					{"p0": HudReadouts.stones_text(float(tot_feed)), "p1": "%.1f" % (float(v.get("feed_cut_pct", 0.0)))}
				),
				"lines": feed_lines,
			}
		)
	)
	_first_focus_ctl = btn_map.get(_tab, null) as Control

	# B2b Swarm Control Budget Bar (Tab 2: sticky header in wide mode; top of scrollable body in compact mode)
	if _tab == TAB_INSECTS and not is_comp:
		_build_b2b_swarm_budget(sb_d, bds, header)


static func _has_warn_prefix(raw: String) -> bool:
	var s: String = raw.strip_edges()
	return s.begins_with("[!]")


func _clean_beasts_text(raw: String) -> String:
	var out: String = raw
	var fuel_lbl: String = _t("ui.mat_pick.refining_fuel")
	out = out.replace("V_mit", _t("ui.beasts.vitality_shield"))
	out = out.replace("(craft_fuel)", "(%s)" % fuel_lbl)
	out = out.replace("craft_fuel", fuel_lbl)
	out = out.replace("V_evolve", _t("ui.mat_pick.evolution_value"))
	out = out.replace("V_core", _t("ui.mat_pick.advancement_value"))
	out = out.replace("N_deploy_min", _t("ui.beasts.min_deployment"))
	out = out.replace("(resource_kind == \"beast\")", "")
	out = out.replace("Step 13b payment order:", _t("ui.beasts.upkeep_priority"))
	out = out.replace("Step 13b order:", _t("ui.beasts.upkeep_priority"))
	out = out.replace(" (F4/F5)", "").replace(" (F4)", "").replace(" (F5)", "").replace(" (F3)", "")
	return out.strip_edges()


static func _strip_warn_prefix(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s.begins_with("[!] "):
		return s.substr(4)
	if s.begins_with("[!]"):
		return s.substr(3).strip_edges()
	return raw


static func _strip_unicode_chrome(raw: String) -> String:
	var out: String = raw
	for g in ["●", "○", "✦", "◇", "◈", "◆", "▲", String.chr(0x2605), "▸"]:
		out = out.replace(g, "")
	return out.strip_edges()


static func _set_btn_tex(b: Button, t: Texture2D, px: int = 15, sep: int = 5) -> void:
	if b == null or t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		t = UiSymbols.ornament_texture(sym_id)
	_set_btn_tex(b, t, px, sep)


static func _warn_notice(
	parent: Control, raw_text: String, text_col: Color, fs: int = 0, node_name: String = "", framed: bool = false
) -> Control:
	var clean_txt: String = _strip_warn_prefix(raw_text)
	var host: Control = parent
	var out: Control = null
	if framed:
		var box := _UI.panel(parent, _UI.sb(Color("#E8D2AA"), text_col, 1, 3, 8.0, 4.0), "", true)
		host = box
		out = box
	var row := _UI.hbox(host, 5, "" if framed else (node_name + "Row" if node_name != "" else ""), true)
	var wtex: Texture2D = UiSymbols.ornament_texture("seal_vermilion")
	if wtex != null:
		var ic: TextureRect = _UI.tex_rect(row, wtex, Vector2(15, 15))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.wlbl(row, clean_txt, fs, text_col, &"", node_name, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return out if out != null else row


static func _summary_tile(
	label_s: String, value_s: String, note_s: String, is_comp: bool, sym_id: String = ""
) -> PanelContainer:
	var has_warn: bool = _has_warn_prefix(note_s)
	var clean_note: String = _strip_warn_prefix(note_s) if has_warn else note_s
	var is_over: bool = clean_note.contains("OVERLOAD") or clean_note.contains("Over")
	var icon_tex: Texture2D = UiSymbols.tex(sym_id) if sym_id != "" else null
	if not is_comp:
		var t: PanelContainer = Illustrated.tile(icon_tex, label_s, value_s, clean_note, 0.0, sym_id)
		var tl: Label = t.find_child("TileLabel", true, false) as Label
		if tl != null:
			tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			tl.clip_text = false
		if has_warn and clean_note != "":
			var nl_w: Label = t.find_child("TileNote", true, false) as Label
			var pnode: Control = nl_w.get_parent() as Control if nl_w != null else null
			if nl_w != null and pnode != null:
				var idx: int = nl_w.get_index()
				pnode.remove_child(nl_w)
				var nrow := _UI.hbox(pnode, 4, "TileWarnNoteRow", true)
				var wtex: Texture2D = UiSymbols.tex("status_warn")
				if wtex != null:
					var wic: TextureRect = _UI.tex_rect(nrow, wtex, Vector2(14, 14))
					wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				nl_w.add_theme_color_override(&"font_color", Illustrated.CINNABAR if is_over else LIFESPAN_AMBER)
				nl_w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				nrow.add_child(nl_w)
				pnode.move_child(nrow, idx)
		return t
	var tile := PanelContainer.new()
	var sb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 5.0, 2)
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	_UI.ctl(tile, {"sb": sb, "sfh": Control.SIZE_EXPAND_FILL, "fm": Control.FOCUS_ALL})
	var col := _UI.vbox(tile, 1)
	var head := _UI.hbox(col, 4)
	if icon_tex != null:
		var hic: TextureRect = _UI.tex_rect(head, icon_tex, Vector2(15, 15), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "TileIcon")
		hic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cl := _UI.lbl(head, label_s, 12, null, false, &"RowLabel", "TileLabel", true)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	cl.clip_text = false
	var vr := _UI.hbox(col, 4)
	_UI.lbl(vr, value_s, 13, null, false, &"HeadingLabel")
	if clean_note != "":
		if has_warn:
			var wtex_c: Texture2D = UiSymbols.tex("status_warn")
			if wtex_c != null:
				var wic_c: TextureRect = _UI.tex_rect(vr, wtex_c, Vector2(13, 13))
				wic_c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				wic_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nl := _UI.lbl(
			vr,
			clean_note,
			12,
			(
				RosewoodTheme.semantic_bad_paper()
				if is_over
				else (LIFESPAN_AMBER if has_warn else Color(Illustrated.INK, 0.78))
			),
			false,
			&"",
			"",
			true
		)
		nl.clip_text = true
	tile.accessibility_name = "%s %s%s" % [label_s, value_s, (" " + clean_note) if clean_note != "" else ""]
	return tile


func _build_b2b_swarm_budget(sb_d: Dictionary, bds: Dictionary, target_parent: Control = null) -> void:
	var budget: int = maxi(1, int(sb_d.get("budget", 1)))
	var load_v: int = int(sb_d.get("total_load", 0))
	var over: bool = bool(sb_d.get("overloaded", false))
	var pct: float = (float(load_v) / float(budget)) * 100.0
	var strip := _UI.panel(
		null,
		Illustrated.recess(
			Illustrated.PAPER, RosewoodTheme.semantic_bad_paper(colourblind) if over else Illustrated.BRASS_DIM, 2 if over else 1, 6.0, 2
		),
		"SwarmBudgetStrip"
	)
	_UI.ctl(strip, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	(target_parent if target_parent != null else header).add_child(strip)
	var col := _UI.vbox(strip, 4)
	var top := _UI.hflow(col, 8)
	_UI.lbl(
		top,
		_t(
			"ui.beasts.swarm_control_budget_load",
			{
				"p0": HudReadouts.stones_text(float(load_v)),
				"p1": HudReadouts.stones_text(float(budget)),
				"p2": "%.0f" % (pct)
			}
		),
		0,
		null,
		false,
		&"RowLabel",
		"SwarmBudgetLabel"
	)
	var bar: ProgressBar = Illustrated.gauge(
		clampf(float(load_v) / float(budget), 0.0, 1.0),
		RosewoodTheme.polarity_color(not over, "bar", colourblind),
		12.0
	)
	bar.name = "SwarmBudgetBar"
	col.add_child(bar)
	var sw_lines: Array = _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("swarm_budget", {})), _loc())
	sw_lines.append_array(_RefiningWindow.format_breakdown_steps(Dictionary(bds.get("swarm_load", {})), _loc()))
	TooltipLayer.set_tip(
		strip,
		{
			"id": "b2b_swarm_budget_bd",
			"title": _t("ui.beasts.swarm_control_budget_b_swarm_load"),
			"fact": "%d / %d Load (%.0f%%)" % [load_v, budget, pct],
			"lines": sw_lines
		}
	)
	if over:
		var ob := _UI.panel(null, _plate_style(RosewoodTheme.semantic_bad_paper(colourblind), Illustrated.BRASS), "OverloadBanner")
		var trim_parts: PackedStringArray = []
		for raw_tr in Array(sb_d.get("trims", [])):
			if raw_tr is Dictionary:
				var trd: Dictionary = raw_tr as Dictionary
				var ztag: String = " [Zeroed (below Min)]" if bool(trd.get("zeroed_stump", false)) else ""
				trim_parts.append(
					(
						"%s %d → %d%s"
						% [
							str(trd.get("name", trd.get("colony_id", ""))),
							int(trd.get("n_deploy", 0)),
							int(trd.get("n_eff", 0)),
							ztag
						]
					)
				)
		var ob_row := _UI.hbox(ob, 6)
		var ob_wtex: Texture2D = UiSymbols.ornament_texture("seal_vermilion")
		if ob_wtex != null:
			var owic: TextureRect = _UI.tex_rect(ob_row, ob_wtex, Vector2(16, 16))
			owic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			owic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var raw_ov: String = _t(
			"ui.beasts.overload_d_d_load_d_excess_s",
			{
				"p0": load_v,
				"p1": budget,
				"p2": maxi(0, load_v - budget),
				"p3":
				(
					("; ".join(trim_parts))
					if not trim_parts.is_empty()
					else _t("ui.beasts.reverse_priority_colonies_trimmed_at_compile")
				)
			}
		)
		var ol := _UI.wlbl(
			ob_row,
			_strip_warn_prefix(raw_ov),
			0,
			Illustrated.BONE,
			&"",
			"OverloadLabel",
			true
		)
		ol.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
		col.add_child(ob)


# --- Tab 1: Spirit Beasts --------------------------------------------------------------------------------------------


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


func _resolve_synergy_feed_view(v: Dictionary) -> Dictionary:
	if synergy_feed_reader.is_valid():
		var raw_sf: Variant = synergy_feed_reader.call()
		if raw_sf is Dictionary and not (raw_sf as Dictionary).is_empty():
			return raw_sf as Dictionary
	if v.get("synergy_and_feed", null) is Dictionary and not (v["synergy_and_feed"] as Dictionary).is_empty():
		return v["synergy_and_feed"] as Dictionary
	if v.get("beast_synergy_and_feed", null) is Dictionary and not (v["beast_synergy_and_feed"] as Dictionary).is_empty():
		return v["beast_synergy_and_feed"] as Dictionary
	return {}


func _sf_beast_entry(bid: String) -> Dictionary:
	if _sf_cache.is_empty() or bid == "":
		return {}
	for raw_be in Array(_sf_cache.get("beasts", [])):
		if raw_be is Dictionary and str((raw_be as Dictionary).get("id", "")) == bid:
			return raw_be as Dictionary
	return {}


func _sf_excluded_beast_entry(bid: String) -> Dictionary:
	if _sf_cache.is_empty() or bid == "":
		return {}
	for raw_ex in Array(_sf_cache.get("excluded_beasts", [])):
		if raw_ex is Dictionary and str((raw_ex as Dictionary).get("id", "")) == bid:
			return raw_ex as Dictionary
	return {}


func _sf_exclusion_label(reason: String) -> String:
	match reason:
		"benched":
			return _tf("ui.beasts.excluded_benched", "Benched · 0%")
		"low_loyalty":
			return _tf("ui.beasts.excluded_low_loyalty", "Low Loyalty · 0%")
		"cross_realm_cap":
			return _tf("ui.beasts.excluded_cross_realm_cap", "+1 Realm Cap · 0%")
		_:
			return _tf("ui.beasts.excluded_inactive", "Excluded · 0%")


func _sf_feedable_items_for(bid: String) -> Array:
	var out: Array = []
	if _sf_cache.is_empty() or bid == "":
		return out
	for raw_it in Array(_sf_cache.get("feedable_items", [])):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var match_ids: Array = Array(it.get("matching_beast_ids", []))
		if bool(it.get("is_monster_core", false)) or match_ids.has(bid):
			out.append(it)
	return out


static func _format_share_ladder(mults: Array) -> String:
	var src: Array = mults if not mults.is_empty() else [1.0, 0.75, 0.55]
	var parts: PackedStringArray = []
	for m in src:
		parts.append("%d%%" % int(roundf(float(m) * 100.0)))
	return " / ".join(parts)


func _build_tab_beasts(
	v: Dictionary,
	roster_parent: VBoxContainer,
	detail_parent: VBoxContainer,
	is_comp: bool,
	look_only: bool,
	focus_low: bool,
	read_only_life: bool
) -> void:
	var beasts: Array = Array(v.get("beasts", []))
	if beasts.is_empty():
		var emp: VBoxContainer = section_in(detail_parent, "beasts_empty", _t("ui.beasts.spirit_beasts_linh_thu"))
		var msg: Label = line(_t("ui.beasts.you_have_no_spirit_beasts_yet_tame_a_defeate"), emp)
		msg.name = "EmptyBeastsNotice"
		var brow := _UI.hflow(emp, 8)
		var inv_b := _UI.btn(
			brow,
			_t("ui.beasts.open_inventory"),
			func(): open_requested.emit("inventory", "", ""),
			"EmptyOpenInventory",
			&"CommitButton"
		)
		_UI.btn(
			brow, _t("ui.beasts.codex_beasts"), func(): open_requested.emit("codex", "beasts", ""), "EmptyOpenCodex"
		)
		_first_focus_ctl = inv_b
		return

	# Resolve selected beast
	var picked: Dictionary = {}
	var has_any_natal: bool = false
	for raw_b in beasts:
		if raw_b is Dictionary:
			var bd: Dictionary = raw_b as Dictionary
			if bool(bd.get("is_natal", false)):
				has_any_natal = true
			if str(bd.get("id", "")) == _selected_beast_id:
				picked = bd
	if picked.is_empty():
		picked = beasts[0] as Dictionary
		_selected_beast_id = str(picked.get("id", ""))

	# B3 Roster List
	var roster_panel := _UI.panel(
		roster_parent, Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 2), "BeastsRosterPanel", true
	)
	var roster_inset := _UI.vbox(roster_panel, 6, "BeastsRoster", true)
	Illustrated.brass_section_header(
		roster_inset, _t("ui.beasts.spirit_beasts_roster", {"p0": beasts.size()}), UiSymbols.tex("win_beasts")
	)
	var show_multi_share: bool = (
		bool(_sf_cache.get("multi_beast_penalty_active", false))
		or (beasts.size() > 1 and not _sf_cache.is_empty())
	)
	if show_multi_share:
		var ladder_s: String = _format_share_ladder(Array(_sf_cache.get("share_mults", [1.0, 0.75, 0.55])))
		var floor_pct: int = int(roundf(float(_sf_cache.get("share_floor", 0.45)) * 100.0))
		var share_banner := _UI.panel(
			roster_inset,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 5.0, 3),
			"MultiBeastShareBanner",
			true
		)
		var share_txt: String = _tf(
			"ui.beasts.multi_beast_share_banner",
			"Multi-Beast Combat Share: {ladder} (floor {floor}%)",
			{"ladder": ladder_s, "floor": floor_pct}
		)
		_UI.wlbl(share_banner, share_txt, 12, Illustrated.INK, &"", "MultiBeastShareLabel", true)
		TooltipLayer.set_tip(
			share_banner,
			{
				"id": "beasts_multi_share_curve",
				"title": _tf("ui.beasts.multi_beast_share_title", "Multi-Beast Share Multipliers"),
				"fact": ladder_s,
				"summary": _tf(
					"ui.beasts.multi_beast_share_tip",
					"Active Spirit Beasts are ranked by Natal status and raw power. Slot #1 fights at 100%, Slot #2 at 75%, Slot #3 at 55%, with a {floor}% floor.",
					{"floor": floor_pct}
				),
			}
		)
	_add_roster_search_bar(roster_inset)
	for raw_b in beasts:
		if raw_b is Dictionary:
			var bd_f: Dictionary = raw_b as Dictionary
			var before_n: int = roster_inset.get_child_count()
			_add_beast_card(bd_f, roster_inset, look_only, focus_low, is_comp)
			if roster_inset.get_child_count() > before_n:
				var added: Node = roster_inset.get_child(roster_inset.get_child_count() - 1)
				added.set_meta(
					&"search_hay",
					TextNorm.fold(
						"%s %s %s"
						% [
							str(bd_f.get("display_name", bd_f.get("name", ""))),
							str(bd_f.get("species", "")),
							str(bd_f.get("stage_label", ""))
						]
					)
				)
	_apply_roster_search_filter(roster_inset)

	# B6 Selected Beast Detail (inside GameWindow.body -> native section jumps via section_in)
	_build_beast_detail(v, picked, detail_parent, is_comp, has_any_natal, look_only, focus_low, read_only_life)


static func _format_combat_telemetry(c_val: float, cd_ms: int) -> String:
	var syn_pct: int = roundi(c_val * 100.0)
	var cd_sec: float = float(cd_ms) / 1000.0
	return "%d%% Synergy · %.1fs CD" % [syn_pct, cd_sec]


static func _card_mini_tile(
	parent: Control, icon_tex: Texture2D, label_s: String, value_s: String, tip: Variant = null
) -> PanelContainer:
	var tile := _UI.panel(
		parent, Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.72), 1, 5.0, 3), "", true
	)
	var row := _UI.hbox(tile, 5, "", true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_tex != null:
		var ic := _UI.tex_rect(row, icon_tex, Vector2(16, 16))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := _UI.vbox(row, 0, "", true)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.wlbl(col, label_s, 11, Illustrated.GILT, &"RowLabel", "", true)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var val := _UI.wlbl(col, value_s, 13, Illustrated.INK, &"HeadingLabel", "", true)
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tip != null:
		_UI.ctl(tile, {"tip": tip, "mf": Control.MOUSE_FILTER_STOP, "fm": Control.FOCUS_ALL})
	return tile


static func _card_micro_bar(
	parent: Control, label_s: String, value_s: String, ratio: float, fill_col: Color
) -> VBoxContainer:
	var wrap := _UI.vbox(parent, 2, "", true)
	var hdr := _UI.hbox(wrap, 6, "", true)
	var l := _UI.lbl(hdr, label_s, 12, Illustrated.GILT, false, &"RowLabel", "", true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var v_lbl := _UI.lbl(hdr, value_s, 12, Illustrated.INK, false, &"RowLabel")
	v_lbl.size_flags_horizontal = Control.SIZE_SHRINK_END
	v_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrap.add_child(Illustrated.gauge(clampf(ratio, 0.0, 1.0), fill_col, 7.0))
	return wrap


func _add_beast_card(b: Dictionary, parent: Control, look_only: bool, focus_low: bool, is_comp: bool) -> void:
	var bid: String = str(b.get("id", ""))
	var is_sel: bool = bid == _selected_beast_id
	var disp: String = str(b.get("display_name", b.get("name", bid)))
	var is_natal: bool = bool(b.get("is_natal", false))
	var is_active: bool = bool(b.get("active_in_combat", true))
	var is_cross: bool = bool(b.get("is_cross_realm", false))
	var inj_s: int = int(b.get("injured_seasons", 0))
	var dis: bool = bool(b.get("disobedient", false))
	var life_w: bool = bool(b.get("lifespan_warn", false))
	var tags: Array = Array(b.get("tags", []))
	var is_mount: bool = tags.has("mount")
	var hatch_this: bool = bool(b.get("hatched_this_season", false))
	var is_pinned: bool = bool(pinned_ids.get(bid, false))
	var loy: int = int(b.get("loyalty", 0))
	var loy_min: int = int(b.get("loyalty_min", 30))
	var elem_s: String = str(b.get("element", ""))
	var cprev: Dictionary = Dictionary(b.get("combat_preview", {}))
	var c_val: float = float(cprev.get("c_comp", 0.0))
	var cd_ms: int = int(roundf(float(cprev.get("cd", 1.0)) * 1000.0))
	var feed_bill: int = int(b.get("feed_bill", 0))
	var bds: Dictionary = Dictionary(b.get("breakdowns", {}))

	var card := _UI.panel(parent, null, "BeastCard_" + bid)
	var content_root: VBoxContainer = null
	if is_natal:
		var natal_outer := _UI.sb(
			Color("#E8D6A7") if is_sel else Color("#DECAA0"),
			Illustrated.BRASS,
			2,
			4,
			3.0,
			-1.0,
			2,
			Color(0.50, 0.35, 0.10, 0.32)
		)
		_UI.ctl(card, {"sb": natal_outer, "sfh": Control.SIZE_EXPAND_FILL})
		var natal_inner := _UI.panel(
			card,
			Illustrated.recess(
				Color("#F3E6C4") if is_sel else Illustrated.PAPER_TILE,
				Illustrated.GILT if is_sel else Illustrated.BRASS_DIM,
				1,
				7.0,
				2
			),
			"NatalInnerFrame",
			true
		)
		content_root = _UI.vbox(natal_inner, 6)
	else:
		_UI.ctl(
			card,
			{
				"sb":
				Illustrated.box(
					Color("#EFE2BE") if is_sel else Illustrated.PAPER_TILE,
					Illustrated.CINNABAR if is_sel else Illustrated.BRASS_DIM,
					2 if is_sel else 1,
					7.0,
					3
				),
				"sfh": Control.SIZE_EXPAND_FILL
			}
		)
		content_root = _UI.vbox(card, 6)

	var layout_host: BoxContainer = (
		_UI.hbox(content_root, 10, "BeastCardColumns_" + bid, true)
		if is_comp
		else content_root
	)

	# Left column: 64x64 dark-wood brass socket portrait + Name + Stage/Realm + Element + State pills
	var left_row := _UI.hbox(layout_host, 10, "BeastCardLeft_" + bid, true)
	if is_comp:
		left_row.size_flags_stretch_ratio = 1.05
	var thumb: Control = _make_companion_art(
		resolve_beast_portrait_path(b), Vector2(64, 64), _t("ui.map.no_portrait_yet"), is_natal or is_sel
	)
	thumb.name = "BeastThumb_" + bid
	thumb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left_row.add_child(thumb)

	var info := _UI.vbox(left_row, 4, "", true)
	var sel_btn := _UI.btn(info, disp, Callable(), "SelectBeast_" + bid, &"TextButton")
	_UI.ctl(
		sel_btn,
		{
			"align": HORIZONTAL_ALIGNMENT_LEFT,
			"sfh": Control.SIZE_EXPAND_FILL,
			"clip": true,
			"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS
		}
	)
	sel_btn.add_theme_font_size_override(&"font_size", 16)
	sel_btn.add_theme_color_override(&"font_color", Illustrated.INK)
	if is_sel:
		_set_btn_tex(sel_btn, UiSymbols.ornament_texture("seal_jade"), 14, 5)
	sel_btn.accessibility_name = (
		"%s, %s%s, Loyalty %d, %s"
		% [
			disp,
			_t("ui.beasts.natal_spirit_beast") if is_natal else "",
			str(b.get("stage_label", "")),
			loy,
			_t("ui.beasts.active_in_combat") if is_active else _t("ui.map.benched")
		]
	)
	sel_btn.pressed.connect(
		func():
			_selected_beast_id = bid
			_armed_confirm = {}
			_editing_nickname_for = ""
			_rebuild_in_place()
	)

	var badge_row := _UI.hflow(info, 6, 3)
	var b_ridx: int = clampi(int(b.get("realm_index", 0)), 0, 4)
	var stage_chip := _UI.hbox(badge_row, 4)
	stage_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stage_chip.add_child(Illustrated.realm_crest(b_ridx, 18.0, true))
	var stage_lbl := _UI.lbl(stage_chip, str(b.get("stage_label", "")), 13, Illustrated.INK)
	stage_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if elem_s != "":
		badge_row.add_child(RosewoodTheme.make_element_chip(elem_s, true, "", colourblind, _loc()))

	var pills := _UI.hflow(info, 4, 3)
	if is_natal:
		pills.add_child(make_state_pill(_t("ui.barter.natal"), "lapis", "badge_star_dao"))
	if is_mount:
		pills.add_child(make_state_pill(_t("ui.beasts.mount_2"), "gilt", "win_places"))
	if is_cross:
		pills.add_child(make_state_pill(_t("ui.beasts.n_1_realm"), "cinnabar", "seal_vermilion"))
	if inj_s > 0:
		pills.add_child(make_state_pill(_t("ui.beasts.injured", {"p0": inj_s}), "cinnabar", "seal_vermilion"))
	if dis:
		pills.add_child(make_state_pill(_t("ui.beasts.disobedient"), "cinnabar", "seal_vermilion"))
	if life_w:
		pills.add_child(make_state_pill(_t("ui.beasts.near_end"), "gilt", "lifespan"))
	if hatch_this:
		pills.add_child(make_state_pill(_t("ui.beasts.waived"), "jade", "seal_jade"))
	if not Array(b.get("pack_resonance_with", [])).is_empty():
		pills.add_child(make_state_pill(_t("ui.beasts.pack_resonance"), "jade", "seal_jade"))
	var sf_b: Dictionary = _sf_beast_entry(bid)
	if not sf_b.is_empty():
		var rslot: int = maxi(1, int(sf_b.get("rank_slot", 1)))
		var smult_pct: int = int(roundf(float(sf_b.get("share_mult", 1.0)) * 100.0))
		var spen_pct: int = maxi(0, int(sf_b.get("penalty_pct", 0)))
		var sh_tone: String = "jade" if spen_pct == 0 else ("gilt" if spen_pct <= 25 else "cinnabar")
		var sh_txt: String = (
			_tf("ui.beasts.share_slot_full", "#{slot} · {pct}%", {"slot": rslot, "pct": smult_pct})
			if spen_pct == 0
			else _tf(
				"ui.beasts.share_slot_penalty",
				"#{slot} · {pct}% (−{pen}%)",
				{"slot": rslot, "pct": smult_pct, "pen": spen_pct}
			)
		)
		var sh_pill: PanelContainer = make_state_pill(sh_txt, sh_tone, "badge_combat_jian")
		sh_pill.name = "BeastSharePill_" + bid
		TooltipLayer.set_tip(
			sh_pill,
			{
				"id": "beast_share:" + bid,
				"title": _tf("ui.beasts.multi_beast_share_title", "Multi-Beast Share Multipliers"),
				"fact": sh_txt,
				"summary": _tf(
					"ui.beasts.beast_share_slot_tip",
					"Combat rank slot #{slot} applies a {pct}% multi-beast share multiplier.",
					{"slot": rslot, "pct": smult_pct}
				),
			}
		)
		pills.add_child(sh_pill)
		var syn_n: int = int(sf_b.get("synergy_count", 0))
		if syn_n > 0:
			var syn_names: Array = Array(sf_b.get("matched_art_names", []))
			var syn_pill: PanelContainer = make_state_pill(
				_tf("ui.beasts.art_synergy_badge", "Art Synergy ×{count}", {"count": syn_n}),
				"lapis",
				"badge_star_dao"
			)
			syn_pill.name = "BeastSynergyPill_" + bid
			TooltipLayer.set_tip(
				syn_pill,
				{
					"id": "beast_syn:" + bid,
					"title": _tf("ui.beasts.art_synergy_title", "Art-Stack Synergy Matches"),
					"fact": "%d" % syn_n,
					"summary": ", ".join(PackedStringArray(syn_names.map(func(x): return str(x)))),
				}
			)
			pills.add_child(syn_pill)
	else:
		var sf_ex: Dictionary = _sf_excluded_beast_entry(bid)
		if not sf_ex.is_empty():
			var ex_reason: String = str(sf_ex.get("exclusion_reason", ""))
			var ex_txt: String = _sf_exclusion_label(ex_reason)
			var ex_pill: PanelContainer = make_state_pill(ex_txt, "cinnabar", "seal_vermilion")
			ex_pill.name = "BeastExcludedPill_" + bid
			TooltipLayer.set_tip(
				ex_pill,
				{
					"id": "beast_excl:" + bid,
					"title": _tf("ui.beasts.excluded_slot_title", "Excluded from Combat Share Slots"),
					"fact": ex_txt,
					"summary": _tf(
						"ui.beasts.excluded_slot_tip",
						"This beast does not enter combat and does not occupy a 100%/75%/55% multi-beast share slot."
					),
				}
			)
			pills.add_child(ex_pill)

	if is_comp:
		var vdiv := ColorRect.new()
		vdiv.name = "BeastCardDivider_" + bid
		vdiv.color = Color(Illustrated.BRASS_DIM, 0.45)
		vdiv.custom_minimum_size = Vector2(1.0, 0.0)
		vdiv.size_flags_vertical = Control.SIZE_FILL
		vdiv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layout_host.add_child(vdiv)

	# Right column: Framed 2-col stat grid + Loyalty & Vitality micro-bars + actions
	var right_col := _UI.vbox(layout_host, 5, "BeastCardRight_" + bid, true)
	if is_comp:
		right_col.size_flags_stretch_ratio = 0.95
	var stat_grid: GridContainer = Illustrated.grid(right_col, 2, 6)
	stat_grid.name = "BeastCardStats_" + bid
	var combat_readout: String = _format_combat_telemetry(c_val, cd_ms)
	var power_tip := {
		"id": "card_combat:" + bid,
		"title": _clean_beasts_text(_t("ui.beasts.beast_combat_contribution_f3")),
		"fact": combat_readout,
		"lines": _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("combat", {})), _loc())
	}
	_card_mini_tile(
		stat_grid,
		UiSymbols.tex("badge_combat_jian"),
		_t("ui.beasts.combat_synergy"),
		combat_readout,
		power_tip
	)
	var raw_lt_sn: String = "%s / %s" % [HudReadouts.stones_text(float(feed_bill)), _t("ui.abode.season_2")]
	var upkeep_val: String = _t("ui.beasts.upkeep_waived") if hatch_this else raw_lt_sn
	var feed_tip_card := {
		"id": "card_feed:" + bid,
		"title": _clean_beasts_text(_t("ui.beasts.seasonal_beast_upkeep_f4")),
		"fact": _t("ui.beasts.linh_thach_season", {"p0": HudReadouts.stones_text(float(feed_bill))}),
		"lines": _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("feed", {})), _loc())
	}
	_card_mini_tile(
		stat_grid,
		UiSymbols.tex("lt"),
		_t("ui.beasts.seasonal_upkeep"),
		upkeep_val,
		feed_tip_card
	)

	var bars_row: GridContainer = Illustrated.grid(right_col, 2, 8)
	bars_row.name = "BeastCardBars_" + bid
	_card_micro_bar(
		bars_row,
		_t("ui.map.loyalty"),
		"%d / 100" % loy,
		float(loy) / 100.0,
		RosewoodTheme.polarity_color(loy >= loy_min, "bar", colourblind)
	)
	var vit_pct_card: int = 100 if inj_s <= 0 else clampi(100 - inj_s * 25, 15, 90)
	_card_micro_bar(
		bars_row,
		_t("ui.char.vital_short.khi_huyet"),
		"%d%%" % vit_pct_card,
		float(vit_pct_card) / 100.0,
		RosewoodTheme.polarity_color(inj_s <= 0, "bar", colourblind)
	)

	var actions := _UI.hflow(right_col, 6, 4)
	var tog := _UI.btn(
		null,
		_strip_unicode_chrome(_t("ui.beasts.active") if is_active else _t("ui.beasts.benched")),
		Callable(),
		"BeastActiveToggle_" + bid,
		&"",
		Vector2.ZERO,
		null,
		look_only or _busy
	)
	if is_active:
		_set_btn_tex(tog, UiSymbols.ornament_texture("seal_jade"), 14, 5)
	var tog_why: String = _lock_reason(look_only)
	if tog_why != "":
		TooltipLayer.set_tip(tog, {"title": tog.text, "summary": tog_why})
	elif dis:
		TooltipLayer.set_tip(
			tog,
			{
				"title": tog.text,
				"summary": _t("ui.beasts.compiled_as_0_until_loyalty", {"p0": loy_min})
			}
		)
	else:
		TooltipLayer.set_tip(
			tog,
			{
				"title": _t("ui.beasts.combat_deployment"),
				"summary": _t("ui.beasts.toggle_active_benched_in_combat_0_seasons")
			}
		)
	tog.pressed.connect(func(): action_requested.emit("toggle_beast_active", [bid, not is_active]))
	actions.add_child(tog)

	var pin := _UI.btn(
		actions,
		_strip_unicode_chrome(_t("ui.beasts.pin") if is_pinned else _t("ui.beasts.pin_2")),
		func(): pin_requested.emit(bid, not is_pinned),
		"BeastPin_" + bid,
		&"",
		Vector2.ZERO,
		_t("ui.beasts.pin_or_unpin_this_spirit_beast_in_the_hud_ou")
	)
	_set_btn_icon(pin, "badge_star_dao", 14, 5)
	pin.accessibility_name = _t(
		"ui.beasts.unpin_s_from_outliner" if is_pinned else "ui.beasts.pin_s_to_outliner", {"p0": disp}
	)

	var tend_cost: int = int(b.get("tend_cost", 0))
	var tend_en: bool = bool(b.get("tend_enabled", inj_s > 0 or loy < 70))
	var tend_why: String = _lock_reason(look_only)
	if tend_why == "" and focus_low:
		tend_why = _t("ui.beasts.requires_50_season_focus_remaining")
	elif tend_why == "" and not tend_en:
		tend_why = _t("ui.beasts.beast_is_already_healthy_and_loyal")
	var card_tend := _UI.btn(
		actions,
		_t("ui.beasts.tend_beast"),
		Callable(),
		"CardTend_" + bid,
		&"",
		Vector2.ZERO,
		{
			"id": "card_tend_tip:" + bid,
			"title": _t("ui.beasts.tend_spirit_beast"),
			"fact": _clean_beasts_text(_t("ui.beasts.spends_1_season_linh_thach_craft_fuel", {"p0": tend_cost})),
			"summary": tend_why if tend_why != "" else _t("ui.beasts.clears_injury_and_restores_15_loyalty"),
		},
		tend_why != ""
	)
	_set_btn_icon(card_tend, "lt", 14, 5)
	card_tend.pressed.connect(
		func():
			_selected_beast_id = bid
			_armed_confirm = {
				"key": "tend:" + bid,
				"action": "tend_beast",
				"args": [bid],
				"text": _clean_beasts_text(
					_t("ui.beasts.tend_spends_1_season_and_linh_thach_craft_fu", {"p0": disp, "p1": tend_cost})
				),
				"commit_label": _t("ui.beasts.tend_beast"),
				"spends_season": true
			}
			_rebuild_in_place()
	)

	var adv_why: String = _advance_disabled_reason(b, look_only, focus_low)
	if adv_why == "":
		var card_adv := _UI.btn(
			actions,
			_t("ui.beasts.advance_realm"),
			func(): material_picker_requested.emit("beast", bid),
			"CardAdvance_" + bid
		)
		_set_btn_icon(card_adv, "badge_star_dao", 14, 5)
		TooltipLayer.set_tip(
			card_adv,
			{
				"id": "card_adv_tip:" + bid,
				"title": _t("ui.beasts.advance_realm_thu_ot_pha"),
				"summary": _t("ui.beasts.ready_to_advance")
			}
		)


func _build_beast_detail(
	v: Dictionary,
	b: Dictionary,
	parent: VBoxContainer,
	is_comp: bool,
	has_any_natal: bool,
	look_only: bool,
	focus_low: bool,
	read_only_life: bool
) -> void:
	var bid: String = str(b.get("id", ""))
	var disp: String = str(b.get("display_name", b.get("name", bid)))
	var bname: String = str(b.get("name", bid))
	var is_authored: bool = bool(b.get("is_authored", false))
	var is_natal: bool = bool(b.get("is_natal", false))
	var is_cross: bool = bool(b.get("is_cross_realm", false))
	var inj_s: int = int(b.get("injured_seasons", 0))
	var inj_this: bool = bool(b.get("injured_this_season", false))
	var hatch_this: bool = bool(b.get("hatched_this_season", false))
	var loy: int = int(b.get("loyalty", 0))
	var loy_min: int = int(b.get("loyalty_min", 30))
	var loy_fl: int = int(b.get("loyalty_floor", 0))
	var bds: Dictionary = Dictionary(b.get("breakdowns", {}))

	# Section 1: Identity & Portrait
	var id_sec: VBoxContainer = section_in(parent, "beast_identity", _t("ui.beasts.selected_spirit_beast"), true, "win_beasts")
	id_sec.add_theme_constant_override(&"separation", 3)
	var top := _UI.hbox(id_sec, 10)
	var psize := Vector2(80, 100) if is_comp else Vector2(96, 118)
	var portrait: Control = _make_companion_art(resolve_beast_portrait_path(b), psize, _t("ui.map.no_portrait_yet"), is_natal)
	portrait.name = "BeastDetailPortrait"
	top.add_child(portrait)
	var id_col := _UI.vbox(top, 3, "", true)
	var name_row := _UI.hbox(id_col, 6)
	var beast_ridx: int = clampi(int(b.get("realm_index", 0)), 0, 4)
	name_row.add_child(Illustrated.realm_crest(beast_ridx, 20.0, true))
	_UI.wlbl(
		name_row, disp + ((" (%s)" % bname) if disp != bname else ""), 0, null, &"HeadingLabel", "BeastDetailName", true
	)
	var hrow := _UI.hflow(id_col, 6, 4)
	if is_natal:
		hrow.add_child(make_state_pill(_t("ui.barter.natal"), "lapis", "badge_star_dao"))
	if is_cross:
		hrow.add_child(make_state_pill(_t("ui.beasts.n_1_realm"), "cinnabar", "seal_vermilion"))
	if inj_s > 0:
		hrow.add_child(make_state_pill(_t("ui.beasts.injured_sn", {"p0": inj_s}), "cinnabar", "seal_vermilion"))

	# Non-authored custom nickname editor (24-char UTF-8 NFC, context_menu_enabled = false)
	if not is_authored and not read_only_life:
		if _editing_nickname_for == bid:
			var erow := _UI.hflow(id_col, 6, -1, "NicknameEditor")
			var le := LineEdit.new()
			le.name = "NicknameLineEdit"
			le.text = str(b.get("nickname", ""))
			le.placeholder_text = _t("ui.beasts.custom_nickname_empty_resets_to_species")
			le.max_length = 24
			le.context_menu_enabled = false
			_UI.ctl(le, {"min": Vector2(210, 32), "a11y": _t("ui.beasts.edit_spirit_beast_nickname_max_24_characters")})
			le.text_submitted.connect(func(txt: String): _submit_nickname(bid, txt))
			erow.add_child(le)
			_nickname_input = le
			_UI.btn(
				erow, _t("ui.beasts.save"), func(): _submit_nickname(bid, le.text), "SaveNicknameBtn", &"CommitButton"
			)
			var can_b := _UI.btn(erow, _t("ui.dao_do.cancel"), Callable(), "CancelNicknameBtn")
			can_b.pressed.connect(
				func():
					_editing_nickname_for = ""
					_rebuild_in_place()
			)
			focus_later(le)
		else:
			var edit_b := _UI.btn(
				id_col,
				_t("ui.beasts.edit_name"),
				Callable(),
				"EditNicknameBtn",
				&"",
				Vector2.ZERO,
				null,
				look_only or _busy
			)
			edit_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			edit_b.pressed.connect(
				func():
					_editing_nickname_for = bid
					_rebuild_in_place()
			)
	var meta_flow := _UI.hflow(id_col, 8, 4)
	var fam_l := _UI.lbl(meta_flow, "%s (%s)" % [str(b.get("family_name", "")), str(b.get("species", ""))])
	fam_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var elem_s: String = str(b.get("element", ""))
	if elem_s != "":
		meta_flow.add_child(RosewoodTheme.make_element_chip(elem_s, true, "", colourblind, _loc()))
	var tags: Array = Array(b.get("tags", []))
	if not tags.is_empty():
		var tag_flow := _UI.hflow(id_col, 5, 3, "BeastTagChips")
		for raw_tag in tags:
			var t_raw: String = str(raw_tag).strip_edges()
			if t_raw == "":
				continue
			var t_disp: String = t_raw.replace("_", " ").capitalize()
			var t_chip: PanelContainer = _UI.pill(
				t_disp,
				Illustrated.PAPER_TILE,
				Illustrated.BRASS_DIM,
				Color(Illustrated.INK, 0.88),
				12,
				7.0,
				2.0,
				&"",
				"BeastTagChip_" + t_raw
			)
			t_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag_flow.add_child(t_chip)

	# Section 2: Stage Cultivation & Lifespan & Loyalty
	var prog_sec: VBoxContainer = section_in(parent, "beast_growth", _t("ui.beasts.growth_lifespan_loyalty"), true, "cult")
	prog_sec.add_theme_constant_override(&"separation", 3)
	var st_i: int = int(b.get("stage", 0))
	var tv: float = float(b.get("tu_vi", 0.0))
	var tv_req: float = maxf(1.0, float(b.get("tu_vi_req", 100.0)))
	var tv_gain: float = float(b.get("tu_vi_gain", 0.0))
	var stage_row := _UI.hbox(prog_sec, 6, "BeastStageRow")
	_UI.ctl(stage_row, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	stage_row.add_child(Illustrated.realm_crest(beast_ridx, 20.0, true))
	var cult_bb: String = UiSymbols.bb("cult", 16, colourblind)
	var gain_str: String = _t("ui.beasts.ready_to_advance") if st_i >= 3 else ("+%.1f / sn" % tv_gain)
	var gain_hex: String = UiSymbols.gilt_hex(true) if st_i >= 3 else UiSymbols.good_hex(true, colourblind)
	var stage_bb: String = (
		"%s (Stage %d/3) · %sTu vi %.1f / %.0f ([color=%s]%s[/color])"
		% [
			UiSymbols.escape_bbcode(str(b.get("stage_label", ""))),
			st_i,
			(cult_bb + " ") if cult_bb != "" else "",
			tv,
			tv_req,
			gain_hex,
			UiSymbols.escape_bbcode(gain_str)
		]
	)
	var stage_rtl: RichTextLabel = _UI.rtxt(stage_row, stage_bb, 15, Illustrated.INK, true, "BeastStageLabel", true)
	stage_rtl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(
		stage_row,
		{
			"id": "bd_beast_growth:" + bid,
			"title": _t("ui.beasts.seasonal_beast_growth"),
			"fact": "+%.1f tu vi / season" % tv_gain,
			"lines": _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("growth", {})), _loc())
		}
	)
	prog_sec.add_child(Illustrated.gauge(1.0 if st_i >= 3 else clampf(tv / tv_req, 0.0, 1.0), Illustrated.BRASS, 12.0))

	# Lifespan with #6E4600 amber + hourglass at <= 10%
	var age_v: float = float(b.get("age", 0.0))
	var life_v: float = maxf(1.0, float(b.get("beast_lifespan", 150.0)))
	var left_y: float = maxf(0.0, life_v - age_v)
	var life_warn: bool = bool(b.get("lifespan_warn", false))
	var age_row := _UI.hbox(prog_sec, 6, "BeastLifespanRow")
	_UI.ctl(age_row, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	var time_tex: Texture2D = UiSymbols.tex("lifespan")
	if time_tex != null:
		var tic: TextureRect = _UI.tex_rect(age_row, time_tex, Vector2(16, 16))
		tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var age_lbl := _UI.lbl(
		null,
		_t("ui.beasts.age_y_y_left", {"p0": "%.0f" % (age_v), "p1": "%.0f" % (life_v), "p2": "%.0f" % (left_y)}),
		0,
		null,
		false,
		&"",
		"BeastLifespanLabel"
	)
	if life_warn:
		age_lbl.add_theme_color_override(&"font_color", LIFESPAN_AMBER)
	_UI.ctl(age_lbl, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER})
	age_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	age_row.add_child(age_lbl)
	if life_warn:
		age_row.add_child(make_state_pill(_t("ui.beasts.near_end_of_lifespan"), "gilt", "lifespan"))
	TooltipLayer.set_tip(
		age_row,
		{
			"id": "bd_beast_life:" + bid,
			"title": _t("ui.beasts.beast_lifespan_tho_nguyen"),
			"fact": "%.0f / %.0f y" % [age_v, life_v],
			"lines": _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("lifespan", {})), _loc())
		}
	)
	if life_warn and is_natal:
		_warn_notice(prog_sec, _t("ui.beasts.natal_lethal_severance_risk_on_death_15_hear"), Illustrated.CINNABAR, 13, "NatalLethalNotice", true)

	# Loyalty bar + ticks (30 / 60) + floors (50 Natal / 30 Cap #16) + non-Natal 0 wild-return warning
	_UI.wlbl(
		prog_sec,
		_t(
			"ui.beasts.loyalty_d_100_min_deploy_d_s_floor_d",
			{
				"p0": loy,
				"p1": loy_min,
				"p2": _t("ui.beasts.n_1_realm_2") if is_cross else _t("ui.beasts.same_realm"),
				"p3": loy_fl
			}
		),
		0,
		null,
		&"",
		"BeastLoyaltyLabel"
	)
	prog_sec.add_child(
		Illustrated.gauge(
			clampf(float(loy) / 100.0, 0.0, 1.0),
			RosewoodTheme.polarity_color(loy >= loy_min, "bar", colourblind),
			12.0
		)
	)
	if not is_natal and loy_fl == 0:
		_warn_notice(
			prog_sec,
			_t("ui.beasts.at_loyalty_0_a_non_natal_spirit_beast_breaks"),
			Illustrated.CINNABAR if loy <= 15 else LIFESPAN_AMBER,
			13,
			"NonNatalZeroWarning",
			false
		)
	if inj_s > 0:
		var inj_txt: String = _t("ui.beasts.injured_season_s_30_combat_share_hook_scale", {"p0": inj_s})
		if inj_this:
			inj_txt += "  " + _t("ui.beasts.recovery_starts_next_season")
		_warn_notice(prog_sec, inj_txt, Illustrated.CINNABAR, 0, "BeastInjuredNotice", false)

	# Section 3: Blood-Soul Contract, Combat & Seasonal Upkeep (Breakdowns #4 & #5)
	var comb_sec: VBoxContainer = section_in(parent, "beast_combat", _t("ui.beasts.contract_combat_upkeep"), true, "badge_combat_jian")
	if is_natal:
		rich_row(
			_t("ui.beasts.blood_soul_contract"),
			UiSymbols.auto_decorate_line(
				_t(
					"ui.beasts.bond_y_power_speed_5_years",
					{"p0": "%.1f" % (float(b.get("bond_years", 0.0))), "p1": "%.1f" % (float(b.get("natal_bond_pct", 0.0)))}
				),
				15,
				true,
				colourblind
			),
			null,
			comb_sec,
			"badge_star_dao",
			true,
			colourblind
		)
	var cprev: Dictionary = Dictionary(b.get("combat_preview", {}))
	var c_val: float = float(cprev.get("c_comp", 0.0))
	var cd_ms: int = int(roundf(float(cprev.get("cd", 1.0)) * 1000.0))
	var hscale: float = float(cprev.get("hook_scale", 1.0))
	var comb_tip := {
		"id": "bd_beast_combat:" + bid,
		"title": _t("ui.beasts.beast_combat_contribution_f3"),
		"fact": "%s · ×%.2f" % [_format_combat_telemetry(c_val, cd_ms), hscale],
		"lines": _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("combat", {})), _loc())
	}
	rich_row(
		_t("ui.beasts.combat_synergy"),
		UiSymbols.auto_decorate_line(
			_t("ui.beasts.share_cadence_ms_hook", {"p0": "%.2f" % (c_val), "p1": cd_ms, "p2": "%.2f" % (hscale)}),
			15,
			true,
			colourblind
		),
		comb_tip,
		comb_sec,
		"badge_combat_jian",
		true,
		colourblind
	)
	if bool(b.get("cross_realm_active_capped", false)):
		_warn_notice(comb_sec, _t("ui.beasts.cross_realm_active_cap_at_most_1_active_1_re"), Illustrated.CINNABAR, 0, "CrossRealmCapNotice", false)
	var pres: Array = Array(b.get("pack_resonance_with", []))
	if not pres.is_empty():
		var pr_row := _UI.hflow(comb_sec, 6)
		pr_row.add_child(make_state_pill(_t("ui.beasts.pack_resonance"), "jade", "seal_jade"))
		var pr_l := _UI.lbl(pr_row, _t("ui.beasts.resonating_with_colony_ies_10_load_10_payloa", {"p0": pres.size()}))
		pr_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sf_det: Dictionary = _sf_beast_entry(bid)
	if not sf_det.is_empty():
		var det_slot: int = maxi(1, int(sf_det.get("rank_slot", 1)))
		var det_pct: int = int(roundf(float(sf_det.get("share_mult", 1.0)) * 100.0))
		var det_pen: int = maxi(0, int(sf_det.get("penalty_pct", 0)))
		var ladder_det: String = _format_share_ladder(Array(_sf_cache.get("share_mults", [1.0, 0.75, 0.55])))
		var share_det_val: String = (
			_tf(
				"ui.beasts.detail_share_full",
				"Slot #{slot} · {pct}% (Ladder: {ladder})",
				{"slot": det_slot, "pct": det_pct, "ladder": ladder_det}
			)
			if det_pen == 0
			else _tf(
				"ui.beasts.detail_share_penalty",
				"Slot #{slot} · {pct}% (−{pen}% multi-beast penalty · {ladder})",
				{"slot": det_slot, "pct": det_pct, "pen": det_pen, "ladder": ladder_det}
			)
		)
		var share_det_row := rich_row(
			_tf("ui.beasts.multi_beast_share_row", "Multi-Beast Share"),
			UiSymbols.escape_bbcode(share_det_val),
			{
				"id": "detail_beast_share:" + bid,
				"title": _tf("ui.beasts.multi_beast_share_title", "Multi-Beast Share Multipliers"),
				"fact": share_det_val,
				"summary": _tf(
					"ui.beasts.beast_share_slot_tip",
					"Combat rank slot #{slot} applies a {pct}% multi-beast share multiplier.",
					{"slot": det_slot, "pct": det_pct}
				),
			},
			comb_sec,
			"badge_combat_jian",
			true,
			colourblind
		)
		share_det_row.name = "BeastDetailShareRow"
		var syn_cnt_d: int = int(sf_det.get("synergy_count", 0))
		var syn_names_d: Array = Array(sf_det.get("matched_art_names", []))
		var syn_reasons_d: Array = Array(sf_det.get("synergy_reasons", []))
		var syn_box := _UI.hflow(comb_sec, 6, 4, "BeastSynergyMatchesRow")
		if syn_cnt_d > 0:
			var sp_hdr: PanelContainer = make_state_pill(
				_tf("ui.beasts.art_synergy_badge", "Art Synergy ×{count}", {"count": syn_cnt_d}),
				"lapis",
				"badge_star_dao"
			)
			sp_hdr.name = "BeastDetailSynergyBadge"
			TooltipLayer.set_tip(
				sp_hdr,
				{
					"id": "detail_beast_syn:" + bid,
					"title": _tf("ui.beasts.art_synergy_title", "Art-Stack Synergy Matches"),
					"fact": "%d" % syn_cnt_d,
					"lines": syn_reasons_d.map(func(r): return str(r)),
				}
			)
			syn_box.add_child(sp_hdr)
			for aname in syn_names_d:
				var achip: PanelContainer = _UI.pill(
					str(aname),
					Illustrated.PAPER_TILE,
					Illustrated.BRASS,
					Illustrated.INK,
					12,
					7.0,
					2.0,
					&"",
					"BeastSynergyArtChip"
				)
				achip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				syn_box.add_child(achip)
		else:
			var none_syn := _UI.pill(
				_tf("ui.beasts.art_synergy_none", "Art Synergy: 0 active art matches"),
				Illustrated.PAPER_TILE,
				Illustrated.BRASS_DIM,
				Color(Illustrated.INK, 0.72),
				12,
				7.0,
				2.0,
				&"",
				"BeastSynergyNonePill"
			)
			none_syn.mouse_filter = Control.MOUSE_FILTER_IGNORE
			syn_box.add_child(none_syn)

	# Seasonal Upkeep (Breakdown #5) + Prepaid Feed Seasons
	var prepaid_sn: int = maxi(
		int(b.get("prepaid_feed_seasons", 0)),
		int(sf_det.get("prepaid_feed_seasons", 0))
	)
	var feed_lines: Array = _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("feed", {})), _loc())
	feed_lines.append(_clean_beasts_text(_t("ui.beasts.step_13b_order_1_natal_spirit_beast_2_remain")))
	if prepaid_sn > 0:
		feed_lines.append(
			_tf("ui.beasts.prepaid_feed_seasons_line", "Prepaid feed buffer: {seasons} season(s)", {"seasons": prepaid_sn})
		)
	var feed_tip := {
		"id": "bd_beast_feed:" + bid,
		"title": _clean_beasts_text(_t("ui.beasts.seasonal_beast_upkeep_f4")),
		"fact": _t("ui.beasts.linh_thach_season", {"p0": int(b.get("feed_bill", 0))}),
		"lines": feed_lines
	}
	if hatch_this:
		var wrow := _UI.hflow(comb_sec, 6, -1, "BeastUpkeepWaivedRow")
		var wp: PanelContainer = make_state_pill(_t("ui.beasts.upkeep_waived_this_season_newly_hatched"), "jade", "seal_jade")
		TooltipLayer.set_tip(wp, feed_tip)
		wrow.add_child(wp)
	else:
		rich_row(
			_t("ui.beasts.seasonal_upkeep"),
			UiSymbols.auto_decorate_line(
				_t("ui.beasts.linh_thach_season", {"p0": HudReadouts.stones_text(float(b.get("feed_bill", 0)))}),
				15,
				true,
				colourblind
			),
			feed_tip,
			comb_sec,
			"lt",
			true,
			colourblind
		)
	if prepaid_sn > 0:
		var prep_row := _UI.hflow(comb_sec, 6, 3, "BeastPrepaidFeedRow")
		var prep_pill: PanelContainer = make_state_pill(
			_tf("ui.beasts.prepaid_feed_pill", "Prepaid Feed: {seasons} season(s)", {"seasons": prepaid_sn}),
			"jade",
			"seal_jade"
		)
		prep_pill.name = "BeastPrepaidFeedPill"
		TooltipLayer.set_tip(
			prep_pill,
			{
				"id": "beast_prepaid:" + bid,
				"title": _tf("ui.beasts.prepaid_feed_title", "Prepaid Beast Feed"),
				"fact": "%d season(s)" % prepaid_sn,
				"summary": _tf(
					"ui.beasts.prepaid_feed_tip",
					"Covers seasonal Linh Thạch beast upkeep automatically while prepaid seasons remain."
				),
			}
		)
		prep_row.add_child(prep_pill)

	# Section 4: Beast Actions
	var act_sec: VBoxContainer = section_in(parent, "beast_actions", _t("ui.beasts.actions"), true, "badge_star_dao")
	var feedable_items: Array = _sf_feedable_items_for(bid)
	if not _sf_cache.is_empty():
		var feed_panel := _UI.panel(
			act_sec,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 3),
			"BeastFeedCorePanel",
			true
		)
		var frow := _UI.hflow(feed_panel, 8, 4, "FeedMonsterCoreRow")
		if feedable_items.is_empty():
			var no_core_btn := _UI.btn(
				frow,
				_tf("ui.beasts.feed_monster_core_btn", "Feed Monster Core (+5 Loyalty)"),
				Callable(),
				"FeedMonsterCoreBtn",
				&"",
				Vector2.ZERO,
				{
					"id": "feed_core_empty:" + bid,
					"title": _tf("ui.beasts.feed_monster_core_title", "Feed Monster Core / Elemental Herb"),
					"summary": _tf(
						"ui.beasts.feed_monster_core_empty_tip",
						"Carry a Monster Core (Yêu Đan / Yêu Hồn / Yêu Cốt) or matching elemental herb in your bag to prepay feed seasons and grant +5 Loyalty."
					),
				},
				true
			)
			_set_btn_icon(no_core_btn, "sym_herb", 14, 5)
		else:
			var chosen_id: String = str(_selected_feed_item_by_beast.get(bid, ""))
			var chosen_idx: int = 0
			for fi in feedable_items.size():
				if str((feedable_items[fi] as Dictionary).get("item_id", "")) == chosen_id:
					chosen_idx = fi
					break
			var chosen_it: Dictionary = feedable_items[chosen_idx] as Dictionary
			chosen_id = str(chosen_it.get("item_id", ""))
			_selected_feed_item_by_beast[bid] = chosen_id
			if feedable_items.size() > 1:
				var picker := OptionButton.new()
				picker.name = "FeedCoreItemPicker"
				picker.disabled = look_only or _busy
				for fi in feedable_items.size():
					var fit: Dictionary = feedable_items[fi] as Dictionary
					var est_m: Dictionary = Dictionary(fit.get("estimated_seasons_by_beast", {}))
					var est_s: int = maxi(1, int(est_m.get(bid, 1)))
					picker.add_item(
						"%s ×%d (+%d sn)" % [str(fit.get("name", fit.get("template", ""))), int(fit.get("qty", 1)), est_s],
						fi
					)
				picker.select(chosen_idx)
				picker.item_selected.connect(
					func(sel_i: int):
						if sel_i >= 0 and sel_i < feedable_items.size():
							_selected_feed_item_by_beast[bid] = str((feedable_items[sel_i] as Dictionary).get("item_id", ""))
							_rebuild_in_place()
				)
				TooltipLayer.set_tip(
					picker,
					{
						"id": "feed_core_picker:" + bid,
						"title": _tf("ui.beasts.feed_monster_core_title", "Feed Monster Core / Elemental Herb"),
						"summary": _tf("ui.beasts.feed_monster_core_picker_tip", "Select which Monster Core or matching herb to feed."),
					}
				)
				frow.add_child(picker)
			var est_map: Dictionary = Dictionary(chosen_it.get("estimated_seasons_by_beast", {}))
			var est_seasons: int = maxi(1, int(est_map.get(bid, 1)))
			var it_name: String = str(chosen_it.get("name", chosen_it.get("template", "")))
			var feed_core_why: String = _lock_reason(look_only)
			var feed_btn := _UI.btn(
				frow,
				_tf(
					"ui.beasts.feed_monster_core_action",
					"Feed {item} (+{seasons} sn · +5 Loyalty)",
					{"item": it_name, "seasons": est_seasons}
				),
				func(): action_requested.emit("feed_beast_core", [bid, chosen_id, 1]),
				"FeedMonsterCoreBtn",
				&"CommitButton",
				Vector2.ZERO,
				{
					"id": "feed_core_tip:" + bid,
					"title": _tf("ui.beasts.feed_monster_core_title", "Feed Monster Core / Elemental Herb"),
					"fact": _tf(
						"ui.beasts.feed_monster_core_fact",
						"+{seasons} prepaid season(s) · +5 Loyalty",
						{"seasons": est_seasons}
					),
					"summary": (
						feed_core_why
						if feed_core_why != ""
						else _tf(
							"ui.beasts.feed_monster_core_tip",
							"Consumes 1× {item} (0 seasons) to prepay {seasons} season(s) of upkeep (current prepaid: {prepaid}) and gain +5 Loyalty.",
							{"item": it_name, "seasons": est_seasons, "prepaid": prepaid_sn}
						)
					),
				},
				feed_core_why != ""
			)
			_set_btn_icon(feed_btn, "sym_herb", 14, 5)
	var act_flow := _UI.hflow(act_sec, 8, 6, "BeastActionsFlow")

	# [Advance Realm…]
	var adv_why: String = _advance_disabled_reason(b, look_only, focus_low)
	var adv_btn := _UI.btn(
		null, _t("ui.beasts.advance_realm"), Callable(), "AdvanceBeastBtn", &"", Vector2.ZERO, null, adv_why != ""
	)
	if adv_why != "":
		TooltipLayer.set_tip(adv_btn, {"id": "adv_dis:" + bid, "title": adv_btn.text, "summary": adv_why})
		adv_btn.accessibility_name = "%s, locked: %s" % [adv_btn.text, adv_why]
	else:
		var adv_bd: Dictionary = Dictionary(bds.get("advance_odds", {}))
		var adv_lines: Array = [
			_clean_beasts_text(
				_t(
					"ui.beasts.spends_1_season_fuel_linh_thach_craft_fuel",
					{"p0": HudReadouts.stones_text(float(b.get("advance_fuel", 0)))}
				)
			),
			_clean_beasts_text(_t("ui.beasts.requires_1_beast_material_resource_kind_beas"))
		]
		adv_lines.append_array(_RefiningWindow.format_breakdown_steps(adv_bd, _loc()))
		TooltipLayer.set_tip(
			adv_btn,
			{
				"id": "adv_pre:" + bid,
				"title": _t("ui.beasts.advance_realm_thu_ot_pha"),
				"fact":
				_t("ui.beasts.spends_1_season_odds", {"p0": "%.1f" % (float(adv_bd.get("total", 0.0)) * 100.0)}),
				"lines": adv_lines
			}
		)
		adv_btn.accessibility_name = adv_btn.text
	adv_btn.pressed.connect(func(): material_picker_requested.emit("beast", bid))
	act_flow.add_child(adv_btn)

	# [Bind Natal Beast…] OR [Peaceful Unbind / Release…]
	if is_natal:
		var nat_btn := _UI.btn(act_flow, _t("ui.beasts.peaceful_unbind_release"), Callable(), "NatalUnbindReleaseBtn")
		var nwhy: String = _lock_reason(look_only)
		nat_btn.disabled = nwhy != ""
		TooltipLayer.set_tip(
			nat_btn,
			{
				"id": "nat_unbind_tip:" + bid,
				"title": _t("ui.beasts.natal_contract_release_options"),
				"summary": nwhy if nwhy != "" else _t("ui.beasts.compare_1_season_peaceful_unbind_5_heart_dem")
			}
		)
		nat_btn.pressed.connect(
			func():
				_open_natal_decision(
					{
						"kind": "natal_unbind_release",
						"beast_id": bid,
						"beast_name": disp,
						"focus_low": focus_low,
						"locked": look_only,
					},
					nat_btn
				)
		)
	else:
		var bind_why: String = _bind_natal_disabled_reason(b, has_any_natal, look_only, focus_low)
		var bind_btn := _UI.btn(
			act_flow,
			_t("ui.beasts.bind_natal_beast"),
			Callable(),
			"BindNatalBtn",
			&"",
			Vector2.ZERO,
			null,
			bind_why != ""
		)
		(
			TooltipLayer
			. set_tip(
				bind_btn,
				{
					"id": "bind_nat_tip:" + bid,
					"title": _t("ui.beasts.bind_natal_spirit_beast_huyet_khe"),
					"fact": _t("ui.beasts.spends_1_season") if bind_why == "" else "",
					"summary":
					bind_why if bind_why != "" else _t("ui.beasts.lifelong_1_slot_bond_unlocks_1_realm_ceiling"),
				}
			)
		)
		bind_btn.pressed.connect(
			func():
				_open_natal_decision(
					{
						"kind": "bind_natal",
						"beast_id": bid,
						"beast_name": disp,
						"focus_low": focus_low,
						"locked": look_only,
					},
					bind_btn
				)
		)

	# [Tend (X LT)…] — enabled strictly on injured_seasons > 0 OR loyalty < 70
	var tend_cost: int = int(b.get("tend_cost", 0))
	var tend_en: bool = bool(b.get("tend_enabled", inj_s > 0 or loy < 70))
	var tend_why: String = _lock_reason(look_only)
	if tend_why == "" and focus_low:
		tend_why = _t("ui.beasts.requires_50_season_focus_remaining")
	elif tend_why == "" and not tend_en:
		tend_why = _t("ui.beasts.beast_is_already_healthy_and_loyal")
	var tend_lbl: String = _t("ui.beasts.tend_lt", {"p0": tend_cost})
	if UiSymbols.tex("lt") != null:
		tend_lbl = tend_lbl.replace(" LT", "")
	var tend_btn := _UI.btn(
		null,
		tend_lbl,
		Callable(),
		"TendBeastBtn",
		&"",
		Vector2.ZERO,
		null,
		tend_why != ""
	)
	_set_btn_icon(tend_btn, "lt", 15, 5)
	if tend_why != "":
		TooltipLayer.set_tip(tend_btn, {"id": "tend_dis:" + bid, "title": tend_btn.text, "summary": tend_why})
		tend_btn.accessibility_name = "%s, locked: %s" % [tend_btn.text, tend_why]
	else:
		TooltipLayer.set_tip(
			tend_btn,
			{
				"id": "tend_pre:" + bid,
				"title": _t("ui.beasts.tend_spirit_beast"),
				"fact": _clean_beasts_text(_t("ui.beasts.spends_1_season_linh_thach_craft_fuel", {"p0": tend_cost})),
				"summary": _t("ui.beasts.clears_injury_and_restores_15_loyalty")
			}
		)
	tend_btn.pressed.connect(
		func():
			_armed_confirm = {
				"key": "tend:" + bid,
				"action": "tend_beast",
				"args": [bid],
				"text": _clean_beasts_text(
					_t("ui.beasts.tend_spends_1_season_and_linh_thach_craft_fu", {"p0": disp, "p1": tend_cost})
				),
				"commit_label": _t("ui.beasts.tend_beast"),
				"spends_season": true
			}
			_rebuild_in_place()
	)
	act_flow.add_child(tend_btn)

	# [Release…] (non-Natal only; Confirm in place)
	if not is_natal:
		var rel_btn := _UI.btn(act_flow, _t("ui.beasts.release"), Callable(), "ReleaseBeastBtn")
		var rwhy: String = _lock_reason(look_only)
		rel_btn.disabled = rwhy != ""
		TooltipLayer.set_tip(
			rel_btn,
			{
				"id": "rel_tip:" + bid,
				"title": _t("ui.beasts.release_spirit_beast"),
				"summary": rwhy if rwhy != "" else _t("ui.beasts.irreversibly_releases_this_non_natal_spirit")
			}
		)
		rel_btn.pressed.connect(
			func():
				_armed_confirm = {
					"key": "release:" + bid,
					"action": "release_beast",
					"args": [bid, false],
					"text": _t("ui.beasts.release_to_the_wilds_irreversible_0_heart_de", {"p0": disp}),
					"commit_label": _t("ui.beasts.release_beast"),
					"spends_season": false
				}
				_rebuild_in_place()
		)
	if not _armed_confirm.is_empty() and (str(_armed_confirm.get("key", "")).ends_with(":" + bid)):
		_build_inline_confirm(act_sec)


# --- Tab 2: Spirit Insects -------------------------------------------------------------------------------------------


func _build_tab_insects(
	v: Dictionary,
	roster_parent: VBoxContainer,
	detail_parent: VBoxContainer,
	is_comp: bool,
	look_only: bool,
	focus_low: bool,
	_read_only_life: bool
) -> void:
	var colonies: Array = Array(v.get("colonies", []))
	if colonies.is_empty():
		var emp: VBoxContainer = section_in(detail_parent, "insects_empty", _t("ui.beasts.spirit_insects_linh_trung"))
		var msg: Label = line(_t("ui.beasts.you_tend_no_spirit_insect_colonies_yet_hatch"), emp)
		msg.name = "EmptyColoniesNotice"
		var brow := _UI.hflow(emp, 8)
		var inv_b := _UI.btn(
			brow,
			_t("ui.beasts.open_inventory"),
			func(): open_requested.emit("inventory", "", ""),
			"EmptyOpenInventory",
			&"CommitButton"
		)
		_UI.btn(
			brow, _t("ui.beasts.codex_beasts"), func(): open_requested.emit("codex", "beasts", ""), "EmptyOpenCodex"
		)
		_first_focus_ctl = inv_b
		return
	var picked: Dictionary = {}
	for raw_c in colonies:
		if raw_c is Dictionary and str((raw_c as Dictionary).get("id", "")) == _selected_colony_id:
			picked = raw_c as Dictionary
			break
	if picked.is_empty():
		picked = colonies[0] as Dictionary
		_selected_colony_id = str(picked.get("id", ""))

	# B3 Colony Priority Roster
	var roster_panel := _UI.panel(
		roster_parent, Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 2), "ColoniesRosterPanel", true
	)
	var roster_inset := _UI.vbox(roster_panel, 6, "ColoniesRoster", true)
	Illustrated.brass_section_header(
		roster_inset, _t("ui.beasts.colony_priority_roster", {"p0": colonies.size()}), UiSymbols.tex("insect:thiet_khai")
	)
	_add_roster_search_bar(roster_inset)
	for i in colonies.size():
		if colonies[i] is Dictionary:
			var cd_f: Dictionary = colonies[i] as Dictionary
			var before_c: int = roster_inset.get_child_count()
			_add_colony_row(cd_f, i, colonies.size(), roster_inset, look_only, is_comp)
			if roster_inset.get_child_count() > before_c:
				var added_c: Node = roster_inset.get_child(roster_inset.get_child_count() - 1)
				added_c.set_meta(
					&"search_hay",
					TextNorm.fold("%s %s" % [str(cd_f.get("name", "")), str(cd_f.get("species", ""))])
				)
	_apply_roster_search_filter(roster_inset)

	# B6 Selected Colony Detail
	_build_colony_detail(v, picked, detail_parent, look_only, focus_low)


func _add_colony_row(c: Dictionary, idx: int, total: int, parent: Control, look_only: bool, is_comp: bool) -> void:
	var cid: String = str(c.get("id", ""))
	var is_sel: bool = cid == _selected_colony_id
	var cname: String = str(c.get("name", cid))
	var tier: int = int(c.get("tier", 0))
	var cnt: int = int(c.get("count", 1))
	var mode: String = str(c.get("mode", "maintain"))
	var dep: int = int(c.get("deploy_count", 0))
	var ld: int = int(c.get("load", 0))
	var sov: bool = bool(c.get("sovereign", false))
	var pres: bool = bool(c.get("pack_resonance", false))
	var hlock: bool = bool(c.get("heirloom_locked", false))
	var elem_s: String = str(c.get("element", ""))
	var card := _UI.panel(parent, null, "ColonyRow_" + cid)
	_UI.ctl(
		card,
		{
			"sb":
			Illustrated.box(
				Color("#EFE2BE") if is_sel else Illustrated.PAPER_TILE,
				Illustrated.CINNABAR if is_sel else Illustrated.BRASS_DIM,
				2 if is_sel else 1,
				7.0,
				3
			),
			"sfh": Control.SIZE_EXPAND_FILL
		}
	)
	var content_root := _UI.vbox(card, 6)
	var layout_host: BoxContainer = (
		_UI.hbox(content_root, 10, "ColonyRowColumns_" + cid, true)
		if is_comp
		else content_root
	)

	var left_row := _UI.hbox(layout_host, 10, "ColonyRowLeft_" + cid, true)
	if is_comp:
		left_row.size_flags_stretch_ratio = 1.05
	var thumb_sz := Vector2(64, 64) if is_comp else Vector2(48, 48)
	var thumb: Control = _make_companion_art(
		resolve_insect_icon_path(c), thumb_sz, _t("ui.beasts.no_illustration_yet"), sov or is_sel
	)
	thumb.name = "ColonyThumb_" + cid
	thumb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left_row.add_child(thumb)

	var info := _UI.vbox(left_row, 4, "", true)
	var sel_btn := _UI.btn(
		info,
		"#%d %s · T%d" % [idx + 1, cname, tier],
		Callable(),
		"SelectColony_" + cid,
		&"TextButton",
		Vector2.ZERO,
		{"title": cname, "fact": _t("ui.beasts.priority_tier", {"p0": idx + 1, "p1": tier})}
	)
	_UI.ctl(
		sel_btn,
		{
			"align": HORIZONTAL_ALIGNMENT_LEFT,
			"sfh": Control.SIZE_EXPAND_FILL,
			"clip": true,
			"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
			"a11y":
			(
				"Priority %d, %s, Tier %d, %d insects, %s mode, deploying %d, load %d"
				% [idx + 1, cname, tier, cnt, mode, dep, ld]
			)
		}
	)
	sel_btn.add_theme_font_size_override(&"font_size", 15)
	sel_btn.add_theme_color_override(&"font_color", Illustrated.INK)
	if is_sel:
		_set_btn_tex(sel_btn, UiSymbols.ornament_texture("seal_jade"), 14, 5)
	sel_btn.pressed.connect(
		func():
			_selected_colony_id = cid
			_armed_confirm = {}
			_cull_chooser_for = ""
			_rebuild_in_place()
	)
	var pills := _UI.hflow(info, 4, 3)
	if elem_s != "":
		pills.add_child(RosewoodTheme.make_element_chip(elem_s, true, "", colourblind, _loc()))
	if sov:
		pills.add_child(make_state_pill(_t("ui.beasts.sovereign"), "lapis", "badge_star_dao"))
	if pres:
		pills.add_child(make_state_pill(_t("ui.beasts.pack_resonance"), "jade", "seal_jade"))
	if hlock:
		pills.add_child(make_state_pill(_t("ui.beasts.heirloom"), "wood", "badge_lock_brass"))
	pills.add_child(
		make_state_pill(
			mode.capitalize(), "gilt" if mode == "breed" else ("jade" if mode == "maintain" else "wood"), ""
		)
	)

	if is_comp:
		var vdiv := ColorRect.new()
		vdiv.name = "ColonyRowDivider_" + cid
		vdiv.color = Color(Illustrated.BRASS_DIM, 0.45)
		vdiv.custom_minimum_size = Vector2(1.0, 0.0)
		vdiv.size_flags_vertical = Control.SIZE_FILL
		vdiv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layout_host.add_child(vdiv)

	var right_col := _UI.vbox(layout_host, 5, "ColonyRowRight_" + cid, true)
	if is_comp:
		right_col.size_flags_stretch_ratio = 0.95
		var cstats: GridContainer = Illustrated.grid(right_col, 2, 6)
		_card_mini_tile(cstats, UiSymbols.tex("insect:thiet_khai"), _t("ui.beasts.colony_slots"), str(cnt))
		_card_mini_tile(cstats, UiSymbols.tex("tp_than_hon"), _t("ui.beasts.swarm_load"), str(ld))
		_card_micro_bar(
			right_col,
			_t("ui.beasts.swarm_deployment"),
			"%d / %d" % [dep, cnt],
			float(dep) / float(maxi(1, cnt)),
			Illustrated.BRASS
		)
	var bot := _UI.hbox(right_col, 6)
	if not is_comp:
		_UI.wlbl(bot, _t("ui.beasts.count_deploy_load", {"p0": cnt, "p1": dep, "p2": ld}), 13, null, &"", "", true)

	# Drag-free [↑] / [↓] priority reorder buttons
	var up_b := _UI.btn(
		bot,
		"↑",
		func(): action_requested.emit("reorder_colony", [cid, -1]),
		"ColonyUp_" + cid,
		&"",
		Vector2(32, 32),
		_t("ui.beasts.raise_priority_trimmed_later_on_swarm_overlo"),
		idx <= 0 or look_only or _busy
	)
	up_b.accessibility_name = _t("ui.beasts.move_higher_in_priority", {"p0": cname})
	var dn_b := _UI.btn(
		bot,
		"↓",
		func(): action_requested.emit("reorder_colony", [cid, 1]),
		"ColonyDown_" + cid,
		&"",
		Vector2(32, 32),
		_t("ui.beasts.lower_priority_trimmed_earlier_on_swarm_over"),
		idx >= total - 1 or look_only or _busy
	)
	dn_b.accessibility_name = _t("ui.beasts.move_lower_in_priority", {"p0": cname})


func _build_colony_detail(
	v: Dictionary, c: Dictionary, parent: VBoxContainer, look_only: bool, focus_low: bool
) -> void:
	var cid: String = str(c.get("id", ""))
	var cname: String = str(c.get("name", cid))
	var tier: int = int(c.get("tier", 0))
	var cnt: int = maxi(1, int(c.get("count", 1)))
	var mode: String = str(c.get("mode", "maintain"))
	var dep: int = clampi(int(c.get("deploy_count", 0)), 0, cnt)
	var n_dep_min: int = int(c.get("n_deploy_min", 5))
	var sov: bool = bool(c.get("sovereign", false))
	var pres: bool = bool(c.get("pack_resonance", false))
	var hlock: bool = bool(c.get("heirloom_locked", false))
	var hreq: String = str(c.get("heirloom_req_realm_name", ""))
	var prepaid: int = int(c.get("prepaid_feed_lt", 0))
	var hatch_this: bool = bool(c.get("hatched_this_season", false))
	var evo_this: bool = bool(c.get("evolved_this_season", false))
	var waived: bool = hatch_this or evo_this
	var m_feed: int = int(c.get("maintain_feed", 0))
	var f_bill: int = int(c.get("feed_bill", 0))
	var v_diet: int = int(c.get("v_diet_season", 0))
	var d_cred: float = float(c.get("diet_credit", 0.0))
	var d_cap: float = float(c.get("diet_credit_cap", 0.0))
	var s_sub: bool = bool(c.get("stone_substitute", false))
	var cov_state: String = str(c.get("coverage_state", "covered"))
	var rare_skip: int = int(c.get("rare_aged_skipped_count", 0))
	var bds: Dictionary = Dictionary(c.get("breakdowns", {}))
	var pin_key: String = OutlinerPins.colony_pin_id(cid)
	var is_pinned: bool = bool(pinned_ids.get(pin_key, false))

	# Section 1: Colony Header
	var id_sec: VBoxContainer = section_in(parent, "colony_identity", _t("ui.beasts.selected_colony"), true, "insect:thiet_khai")
	var top := _UI.hbox(id_sec, 10)
	var icon_ctl: Control = _make_companion_art(
		resolve_insect_icon_path(c), Vector2(56, 56), _t("ui.beasts.no_illustration_yet"), sov
	)
	icon_ctl.name = "ColonyDetailIcon"
	top.add_child(icon_ctl)
	var hcol := _UI.vbox(top, 3, "", true)
	_UI.wlbl(
		hcol,
		"%s · Tier %d (%s)" % [cname, tier, str(c.get("tier_realm_name", ""))],
		0,
		null,
		&"HeadingLabel",
		"ColonyDetailName",
		true
	)
	var title_flow := _UI.hflow(hcol, 6, 4)
	if sov:
		title_flow.add_child(make_state_pill(_t("ui.beasts.sovereign"), "lapis", "badge_star_dao"))
	if pres:
		title_flow.add_child(make_state_pill(_t("ui.beasts.pack_resonance"), "jade", "seal_jade"))
	if hlock:
		title_flow.add_child(make_state_pill(_t("ui.beasts.heirloom_locked"), "wood", "badge_lock_brass"))
	var sub_flow := _UI.hflow(hcol, 8, 4)
	var cel: String = str(c.get("element", ""))
	if cel != "":
		sub_flow.add_child(RosewoodTheme.make_element_chip(cel, true, "", colourblind, _loc()))
	var evo_min: int = int(c.get("evolve_min_count", 0))
	var cnt_l := _UI.lbl(
		sub_flow,
		_t(
			"ui.beasts.count",
			{
				"p0": cnt,
				"p1":
				_t("ui.beasts.max_tier_t4") if tier >= 4 else _t("ui.beasts.next_evolve", {"p0": cnt, "p1": evo_min})
			}
		)
	)
	cnt_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Section 2: Sub-row A — Care & Upkeep (HFlowContainer wrap, 0 horizontal scroll)
	var care_sec: VBoxContainer = section_in(parent, "colony_care", _t("ui.beasts.care_upkeep"), true, "lt")
	if hlock:
		_UI.wlbl(
			care_sec,
			_t(
				"ui.beasts.locked_heirloom_dormant_requires_or_higher_e",
				{"p0": hreq if hreq != "" else _t("ui.beasts.higher_realm")}
			),
			0,
			Illustrated.CINNABAR,
			&"",
			"HeirloomLockedNotice"
		)
	var mode_flow := _UI.hflow(care_sec, 6, 4, "CareModeRow")
	var mlbl := _UI.lbl(mode_flow, _t("ui.beasts.care_mode"))
	mlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for m_key in ["breed", "maintain", "dormant"]:
		var mb := _UI.btn(
			null,
			_t_dyn(m_key.capitalize()) + (" [Locked]" if (m_key == "dormant" and prepaid > 0) else ""),
			Callable(),
			"ModeBtn_" + m_key
		)
		_UI.ctl(mb, {"toggle": true, "pressed": mode == m_key})
		var mwhy: String = _lock_reason(look_only)
		if mwhy == "" and hlock and m_key != "dormant":
			mwhy = _t("ui.beasts.heirloom_dormant_requires_or_higher", {"p0": hreq})
		elif mwhy == "" and m_key == "dormant" and prepaid > 0:
			mwhy = _t("ui.beasts.re_hibernation_locked_until_next_season_prep", {"p0": prepaid})
		mb.disabled = mwhy != ""
		if mwhy != "":
			TooltipLayer.set_tip(mb, {"id": "mode_dis:" + cid + ":" + m_key, "title": mb.text, "summary": mwhy})
		elif mode == "dormant" and m_key != "dormant":
			(
				TooltipLayer
				. set_tip(
					mb,
					{
						"id": "wake_pre:" + cid + ":" + m_key,
						"title": _t("ui.beasts.wake_colony", {"p0": m_key.capitalize()}),
						"fact": _clean_beasts_text(_t("ui.beasts.upfront_fee_linh_thach_craft_fuel", {"p0": m_feed})),
						"summary": _t("ui.beasts.burns_maintain_feed_immediately_and_locks_re"),
					}
				)
			)
		else:
			TooltipLayer.set_tip(
				mb,
				{
					"id": "mode_tip:" + cid + ":" + m_key,
					"title": _t("ui.beasts.care_mode_2", {"p0": m_key.capitalize()}),
					"summary": _t("ui.beasts.switch_seasonal_colony_care_mode_0_seasons")
				}
			)
		var target_m: String = m_key
		mb.pressed.connect(
			func():
				if mode == target_m:
					return
				if mode == "dormant" and target_m != "dormant":
					_armed_confirm = {
						"key": "wake:" + cid,
						"action": "set_colony_mode",
						"args": [cid, target_m, true],
						"text":
						_t(
							"ui.beasts.wake_into_mode_burns_linh_thach_now_craft_fu",
							{"p0": cname, "p1": target_m.capitalize(), "p2": m_feed}
						),
						"commit_label": _t("ui.beasts.wake_colony_2"),
						"spends_season": false,
					}
					_rebuild_in_place()
				else:
					action_requested.emit("set_colony_mode", [cid, target_m, false])
		)
		mode_flow.add_child(mb)

	# Dormancy status
	if not hlock:
		var dorm_s: int = int(c.get("dormant_seasons", 0))
		var dorm_g: int = int(c.get("dormant_grace_seasons", 8))
		var prot: bool = bool(c.get("dormant_protected_by_pen", false))
		_UI.wlbl(
			care_sec,
			_t(
				"ui.beasts.dormant_seasons",
				{
					"p0": dorm_s,
					"p1": dorm_g,
					"p2": _t("ui.beasts.protected_by_beast_pen") if prot else _t("ui.beasts.decay_5_season_after_grace")
				}
			),
			14,
			null,
			&"",
			"DormantStatusLabel"
		)

	# Breed target + diet_credit + Stone Substitute (3.5x)
	var tune_flow := _UI.hflow(care_sec, 10, 6, "CareTuneFlow")
	var bt_lbl := _UI.lbl(tune_flow, _t("ui.beasts.breed_target_0_off"))
	bt_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bt_spin := SpinBox.new()
	bt_spin.name = "BreedTargetSpin_" + cid
	bt_spin.min_value = 0
	bt_spin.max_value = 99999
	bt_spin.step = 10
	bt_spin.value = int(c.get("breed_target", 0))
	bt_spin.editable = not (look_only or _busy)
	bt_spin.custom_minimum_size = Vector2(96, 32)
	if bt_spin.get_line_edit() != null:
		bt_spin.get_line_edit().context_menu_enabled = false
	bt_spin.value_changed.connect(
		func(val: float): action_requested.emit("set_colony_breed_target", [cid, int(roundf(val))])
	)
	tune_flow.add_child(bt_spin)
	var dc_lbl := _UI.lbl(
		tune_flow,
		_t("ui.beasts.diet_credit", {"p0": "%.0f" % (d_cred), "p1": "%.0f" % (d_cap)}),
		0,
		null,
		false,
		&"",
		"DietCreditLabel"
	)
	dc_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sub_cb := CheckBox.new()
	sub_cb.name = "StoneSubCheck_" + cid
	sub_cb.text = _t("ui.beasts.stone_substitute_3_5")
	sub_cb.button_pressed = s_sub
	sub_cb.disabled = look_only or _busy
	TooltipLayer.set_tip(
		sub_cb,
		{
			"id": "stone_sub:" + cid,
			"title": _t("ui.beasts.stone_substitute_3_5"),
			"summary": _t("ui.beasts.when_breed_mode_elemental_diet_materials_fal")
		}
	)
	sub_cb.toggled.connect(func(on: bool): action_requested.emit("set_colony_stone_substitute", [cid, on]))
	tune_flow.add_child(sub_cb)

	# Coverage / Waived pill + Breakdown #5
	var cov_flow := _UI.hflow(care_sec, 8, 4, "DietCoverageRow")
	_UI.ctl(cov_flow, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	var cfeed_lines: Array = _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("feed", {})), _loc())
	cfeed_lines.append_array(_RefiningWindow.format_breakdown_steps(Dictionary(bds.get("diet", {})), _loc()))
	var cfeed_tip := {
		"id": "bd_col_feed:" + cid,
		"title": _t("ui.beasts.colony_seasonal_upkeep_diet_f5"),
		"fact": _t("ui.beasts.lt_diet", {"p0": f_bill, "p1": v_diet}),
		"lines": cfeed_lines
	}
	if waived:
		var wp: PanelContainer = make_state_pill(
			_t("ui.beasts.upkeep_waived_this_season_newly_hatched_evol"), "jade", "seal_jade"
		)
		wp.name = "ColonyWaivedPill"
		TooltipLayer.set_tip(wp, cfeed_tip)
		cov_flow.add_child(wp)
	elif cov_state == "shortfall":
		var sp_txt: String = _t("ui.beasts.shortfall_hunger_shock_swarm_backlash_risk")
		var sp_pill: PanelContainer = make_state_pill(sp_txt, "cinnabar", "seal_vermilion")
		sp_pill.name = "ColonyShortfallPill"
		TooltipLayer.set_tip(sp_pill, cfeed_tip)
		cov_flow.add_child(sp_pill)
	elif cov_state == "stone_substitute":
		cov_flow.add_child(make_state_pill(_t("ui.beasts.n_3_5_stone_substitute"), "gilt", "seal_jade"))
	elif cov_state == "dormant":
		cov_flow.add_child(make_state_pill(_t("ui.beasts.dormant_0_upkeep"), "wood", ""))
	else:
		cov_flow.add_child(make_state_pill(_t("ui.beasts.covered_lt_diet", {"p0": f_bill, "p1": v_diet}), "jade", "seal_jade"))
	TooltipLayer.set_tip(cov_flow, cfeed_tip)
	if rare_skip > 0:
		_warn_notice(
			care_sec,
			_t("ui.beasts.skipped_rare_aged_item_s_auto_feed_guard_act", {"p0": rare_skip}),
			LIFESPAN_AMBER,
			0,
			"RareHerbSkipWarning",
			false
		)
	if not _armed_confirm.is_empty() and str(_armed_confirm.get("key", "")) == "wake:" + cid:
		_build_inline_confirm(care_sec)

	# Section 3: Sub-row B — Budget-Coupled Swarm Deployment
	var dep_sec: VBoxContainer = section_in(parent, "colony_deploy", _t("ui.beasts.swarm_deployment"), true, "tp_than_hon")
	var dep_disabled: bool = look_only or _busy or hlock or mode == "dormant"
	var line1 := _UI.hbox(dep_sec, 8)
	var slider := HSlider.new()
	slider.name = "DeploySlider_" + cid
	slider.min_value = 0
	slider.max_value = cnt
	slider.step = 1
	slider.value = dep
	slider.editable = not dep_disabled
	_UI.ctl(
		slider,
		{
			"sfh": Control.SIZE_EXPAND_FILL,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"a11y": _t("ui.beasts.deploy_count_for_of", {"p0": cname, "p1": dep, "p2": cnt})
		}
	)
	line1.add_child(slider)
	var dep_spin := SpinBox.new()
	dep_spin.name = "DeploySpin_" + cid
	dep_spin.min_value = 0
	dep_spin.max_value = cnt
	dep_spin.step = 1
	dep_spin.value = dep
	dep_spin.editable = not dep_disabled
	dep_spin.custom_minimum_size = Vector2(92, 32)
	if dep_spin.get_line_edit() != null:
		dep_spin.get_line_edit().context_menu_enabled = false
	line1.add_child(dep_spin)
	var syncing_dep := [false]
	slider.value_changed.connect(
		func(val: float):
			if syncing_dep[0]:
				return
			syncing_dep[0] = true
			var nv: int = int(roundf(val))
			dep_spin.set_value_no_signal(float(nv))
			syncing_dep[0] = false
			action_requested.emit("set_colony_deploy", [cid, nv])
	)
	dep_spin.value_changed.connect(
		func(val: float):
			if syncing_dep[0]:
				return
			syncing_dep[0] = true
			var nv: int = int(roundf(val))
			slider.set_value_no_signal(float(nv))
			syncing_dep[0] = false
			action_requested.emit("set_colony_deploy", [cid, nv])
	)

	# Line 2: 5 Preset Chips (0 / Min / 50% / Max Fit / All)
	var presets := _UI.hflow(dep_sec, 6, 4, "DeployPresets_" + cid)
	var max_fit_n: int = _compute_max_fit_deploy(v, c)
	var preset_specs := [
		["Zero", _t("ui.beasts.n_0"), 0],
		["Min", _t("ui.beasts.min", {"p0": n_dep_min}), mini(cnt, n_dep_min)],
		["Half", _t("ui.beasts.n_50"), int(floor(float(cnt) * 0.5))],
		["MaxFit", _t("ui.beasts.max_fit", {"p0": max_fit_n}), max_fit_n],
		["All", _t("ui.beasts.all", {"p0": cnt}), cnt],
	]
	for ps in preset_specs:
		var pb := _UI.btn(
			presets, str(ps[1]), Callable(), "Preset_%s_%s" % [str(ps[0]), cid], &"", Vector2.ZERO, null, dep_disabled
		)
		var pv: int = int(ps[2])
		pb.pressed.connect(func(): action_requested.emit("set_colony_deploy", [cid, pv]))

	# Swarm share & split readout + payload suppression warning + Breakdown #4
	var share_pct: float = float(c.get("swarm_share_pct", 0.0))
	var split_m: float = float(c.get("colony_split_mult", 1.0))
	var cprev: Dictionary = Dictionary(c.get("combat_preview", {}))
	var c_val: float = float(cprev.get("c_comp", 0.0))
	var cd_ms: int = int(roundf(float(cprev.get("cd", 1.0)) * 1000.0))
	var p_scale: float = float(c.get("payload_scale", 0.0))
	var comb_lines: Array = _RefiningWindow.format_breakdown_steps(Dictionary(bds.get("combat", {})), _loc())
	comb_lines.append_array(_RefiningWindow.format_breakdown_steps(Dictionary(bds.get("load", {})), _loc()))
	var col_comb_tip := {
		"id": "bd_col_combat:" + cid,
		"title": _t("ui.beasts.swarm_combat_load_breakdown_f5"),
		"fact":
		_t(
			"ui.beasts.swarm_share_split_load",
			{"p0": "%.0f" % (share_pct), "p1": "%.2f" % (split_m), "p2": int(c.get("load", 0))}
		),
		"lines": comb_lines
	}
	row(
		_t("ui.beasts.swarm_share_combat"),
		_t(
			"ui.beasts.swarm_share_split_c_ms_payload",
			{
				"p0": "%.0f" % (share_pct),
				"p1": "%.2f" % (split_m),
				"p2": "%.2f" % (c_val),
				"p3": cd_ms,
				"p4": "%.2f" % (p_scale)
			}
		),
		col_comb_tip,
		dep_sec
	)
	if dep > 0 and dep < n_dep_min:
		_warn_notice(
			dep_sec,
			_clean_beasts_text(_t("ui.beasts.deploy_is_below_n_deploy_min_status_effect_p", {"p0": dep, "p1": n_dep_min})),
			Illustrated.CINNABAR,
			0,
			"PayloadSuppressedWarning",
			false
		)

	# Section 4: Sub-row C — Colony Actions
	var act_sec: VBoxContainer = section_in(parent, "colony_actions", _t("ui.beasts.colony_actions"), true, "badge_star_dao")
	var act_flow := _UI.hflow(act_sec, 8, 6, "ColonyActionsFlow")

	# [Devouring Evolution…]
	var ev_why: String = _evolve_disabled_reason(c, look_only, focus_low)
	var ev_btn := _UI.btn(
		null, _t("ui.beasts.devouring_evolution"), Callable(), "EvolveSwarmBtn", &"", Vector2.ZERO, null, ev_why != ""
	)
	if ev_why != "":
		TooltipLayer.set_tip(ev_btn, {"id": "evo_dis:" + cid, "title": ev_btn.text, "summary": ev_why})
		ev_btn.accessibility_name = "%s, locked: %s" % [ev_btn.text, ev_why]
	else:
		var ev_bd: Dictionary = Dictionary(bds.get("evolve_odds", {}))
		var ev_lines: Array = [
			_clean_beasts_text(
				_t(
					"ui.beasts.spends_1_season_fuel_linh_thach_craft_fuel_v",
					{
						"p0": HudReadouts.stones_text(float(c.get("evolve_fuel", 0))),
						"p1": HudReadouts.stones_text(float(c.get("v_evolve", 0)))
					}
				)
			),
			_t("ui.beasts.survivors_0_20_on_success_0_60_on_failure")
		]
		ev_lines.append_array(_RefiningWindow.format_breakdown_steps(ev_bd, _loc()))
		TooltipLayer.set_tip(
			ev_btn,
			{
				"id": "evo_pre:" + cid,
				"title": _t("ui.beasts.devouring_evolution_thon_phe_tien_hoa"),
				"fact": _t("ui.beasts.spends_1_season_odds", {"p0": "%.1f" % (float(ev_bd.get("total", 0.0)) * 100.0)}),
				"lines": ev_lines
			}
		)
	ev_btn.pressed.connect(func(): material_picker_requested.emit("colony", cid))
	act_flow.add_child(ev_btn)

	# [Cull…] — disabled at count == 1; Inline chooser + Confirm in place
	var cull_why: String = _lock_reason(look_only)
	if cull_why == "" and cnt <= 1:
		cull_why = _t("ui.beasts.cannot_cull_a_colony_below_1_insect_use_disb")
	var cull_btn := _UI.btn(
		act_flow,
		_t("ui.beasts.cull"),
		Callable(),
		"CullColonyBtn",
		&"",
		Vector2.ZERO,
		{
			"id": "cull_tip:" + cid,
			"title": _t("ui.beasts.cull_surplus_insects"),
			"summary": cull_why if cull_why != "" else _t("ui.beasts.reduce_colony_count_to_lower_upkeep_0_stones")
		},
		cull_why != ""
	)
	cull_btn.pressed.connect(
		func():
			_cull_chooser_for = cid
			_cull_keep_count = maxi(1, int(floor(float(cnt) * 0.5)))
			_armed_confirm = {}
			_rebuild_in_place()
	)

	# [Disband…] — Confirm in place (0 refund)
	var dis_btn := _UI.btn(act_flow, _t("ui.beasts.disband"), Callable(), "DisbandColonyBtn")
	var dwhy: String = _lock_reason(look_only)
	dis_btn.disabled = dwhy != ""
	TooltipLayer.set_tip(
		dis_btn,
		{
			"id": "disband_tip:" + cid,
			"title": _t("ui.beasts.disband_colony"),
			"summary": dwhy if dwhy != "" else _t("ui.beasts.irreversibly_disbands_the_colony_0_stones_0")
		}
	)
	dis_btn.pressed.connect(
		func():
			_cull_chooser_for = ""
			_armed_confirm = {
				"key": "disband:" + cid,
				"action": "disband_colony",
				"args": [cid],
				"text": _t("ui.beasts.disband_insects_irreversible_0_stones_0_mate", {"p0": cname, "p1": cnt}),
				"commit_label": _t("ui.beasts.disband_colony"),
				"spends_season": false
			}
			_rebuild_in_place()
	)

	# [Pin to Outliner]
	var col_pin := _UI.btn(
		act_flow,
		_strip_unicode_chrome(_t("ui.beasts.pinned") if is_pinned else _t("ui.beasts.pin_to_outliner")),
		func(): pin_requested.emit(pin_key, not is_pinned),
		"ColonyPinBtn_" + cid,
		&"",
		Vector2.ZERO,
		_t("ui.beasts.pin_or_unpin_this_colony_in_the_hud_outliner")
	)
	_set_btn_icon(col_pin, "badge_star_dao", 14, 5)

	# Cull Inline Chooser
	if _cull_chooser_for == cid and cnt > 1:
		_build_cull_chooser(c, act_sec)
	if not _armed_confirm.is_empty() and (str(_armed_confirm.get("key", "")) in ["cull:" + cid, "disband:" + cid]):
		_build_inline_confirm(act_sec)


func _build_cull_chooser(c: Dictionary, parent: Control) -> void:
	var cid: String = str(c.get("id", ""))
	var cname: String = str(c.get("name", cid))
	var cnt: int = maxi(2, int(c.get("count", 2)))
	var n_min: int = clampi(int(c.get("n_deploy_min", 1)), 1, cnt - 1)
	_cull_keep_count = clampi(_cull_keep_count, 1, cnt - 1)
	var box := _UI.panel(parent, null, "CullInlineChooser")
	box.add_theme_stylebox_override(&"panel", Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 2))
	var col := _UI.vbox(box, 6)
	_UI.wlbl(col, _t("ui.beasts.keep_how_many_insects_in_1_0_refund", {"p0": cname, "p1": cnt - 1}))
	var row1 := _UI.hflow(col, 6, 4)
	var sp := SpinBox.new()
	sp.name = "CullKeepSpin"
	sp.min_value = 1
	sp.max_value = cnt - 1
	sp.step = 1
	sp.value = _cull_keep_count
	sp.custom_minimum_size = Vector2(92, 32)
	if sp.get_line_edit() != null:
		sp.get_line_edit().context_menu_enabled = false
	sp.value_changed.connect(func(v: float): _cull_keep_count = int(roundf(v)))
	row1.add_child(sp)
	for pr in [
		[_t("ui.beasts.n_25"), maxi(1, int(floor(float(cnt) * 0.25)))],
		[_t("ui.beasts.n_50"), maxi(1, int(floor(float(cnt) * 0.50)))],
		[_t("ui.beasts.keep_min"), n_min]
	]:
		var pb := _UI.btn(row1, str(pr[0]))
		var target_k: int = clampi(int(pr[1]), 1, cnt - 1)
		pb.pressed.connect(
			func():
				_cull_keep_count = target_k
				sp.value = float(target_k)
		)
	var row2 := _UI.hbox(col, 8)
	var nxt := _UI.btn(row2, _t("ui.beasts.next"), Callable(), "CullNextBtn", &"CommitButton")
	nxt.pressed.connect(
		func():
			var keep: int = clampi(_cull_keep_count, 1, cnt - 1)
			_cull_chooser_for = ""
			_armed_confirm = {
				"key": "cull:" + cid,
				"action": "cull_colony",
				"args": [cid, keep],
				"text":
				_t("ui.beasts.cull_from_to_0_stones_0_materials_refunded", {"p0": cname, "p1": cnt, "p2": keep}),
				"commit_label": _t("ui.beasts.cull_colony"),
				"spends_season": false
			}
			_rebuild_in_place()
	)
	var can := _UI.btn(row2, _t("ui.dao_do.cancel"), cancel_inline, "CullCancelBtn")
	focus_later(can)


# --- Inline Confirm & Local Fallback Z7 Natal Decision Modal ---------------------------------------------------------


func _build_inline_confirm(parent: Control) -> void:
	var box := _UI.panel(parent, null, "InlineConfirmBox")
	box.add_theme_stylebox_override(&"panel", Illustrated.box(Illustrated.PAPER_TILE, RosewoodTheme.semantic_bad_paper(colourblind), 2, 8.0, 3))
	var col := _UI.vbox(box, 6)
	if bool(_armed_confirm.get("spends_season", false)):
		_UI.lbl(col, _t("ui.beasts.spends_1_season"), 0, Illustrated.CINNABAR, false, &"RowLabel", "SpendsSeasonLine")
	_UI.wlbl(col, str(_armed_confirm.get("text", "")), 0, null, &"", "ConfirmPrompt")
	var brow := _UI.hbox(col, 8)
	var cancel := _UI.btn(brow, "", cancel_inline, "InlineConfirmCancel")
	cancel.text = _t("ui.dao_do.cancel")
	var ok := _UI.btn(
		brow,
		str(_armed_confirm.get("commit_label", _t("ui.dao_do.confirm"))),
		Callable(),
		"InlineConfirmCommit",
		&"CommitButton"
	)
	var act_name: String = str(_armed_confirm.get("action", ""))
	var act_args: Array = Array(_armed_confirm.get("args", [])).duplicate()
	ok.pressed.connect(
		func():
			_armed_confirm = {}
			action_requested.emit(act_name, act_args)
	)
	focus_later(cancel)


func _open_natal_decision(spec: Dictionary, opener: Control) -> void:
	if natal_decision_requested.get_connections().size() > 0:
		natal_decision_requested.emit(spec)
		return
	# Standalone fallback Z7 Decision Window (for unit tests without MapScreen host).
	_close_local_modal()
	_local_modal_spec = spec.duplicate(true)
	_local_modal_opener = opener
	_local_modal = build_natal_decision_modal(
		spec,
		func(action: String, args: Array):
			_close_local_modal()
			action_requested.emit(action, args),
		func(): _close_local_modal(),
		_loc()
	)
	add_child(_local_modal)
	var cancel_ctl: Control = _local_modal.find_child("NatalModalCancel", true, false) as Control
	if cancel_ctl != null:
		focus_later(cancel_ctl)


func _close_local_modal() -> void:
	if _local_modal != null and is_instance_valid(_local_modal):
		_local_modal.queue_free()
	_local_modal = null
	_local_modal_spec = {}
	if _local_modal_opener != null and is_instance_valid(_local_modal_opener):
		focus_later(_local_modal_opener)
	_local_modal_opener = null


## Builds a reusable Z7 Natal Decision Window (`bind_natal` or `natal_unbind_release`) with
## initial focus on `[Cancel]`, zero timeout, `"Spends 1 season"` banner, and cinnabar action-named commit button(s).
static func build_natal_decision_modal(
	spec: Dictionary, on_commit: Callable, on_cancel: Callable, loc_override: Loc = null
) -> PanelContainer:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var tr_k := func(key: String, params: Dictionary = {}) -> String: return l.t(key, params) if l != null else key
	var modal := _UI.panel(null, null, "NatalDecisionModal")
	modal.theme_type_variation = &"WindowPanel"
	_UI.ctl(modal, {"mf": Control.MOUSE_FILTER_STOP, "min": Vector2(520, 0)})
	var col := _UI.vbox(modal, 8)
	var kind_s: String = str(spec.get("kind", "bind_natal"))
	var bid: String = str(spec.get("beast_id", ""))
	var bname: String = str(spec.get("beast_name", bid))
	var focus_low: bool = bool(spec.get("focus_low", false))
	var title := _UI.wlbl(col, "", 0, null, &"HeadingLabel", "NatalModalTitle")
	var body_l := _UI.wlbl(col, "", 0, null, &"", "NatalModalBody")
	var foot := _UI.hflow(col, 8, 6, "NatalModalFooter")
	var cancel := _UI.btn(foot, "", on_cancel, "NatalModalCancel", &"", Vector2(110, 44))
	cancel.text = tr_k.call("ui.dao_do.cancel")
	if kind_s == "bind_natal":
		title.text = tr_k.call("ui.beasts.bind_natal_spirit_beast_huyet_khe_2", {"p0": bname})
		body_l.text = tr_k.call("ui.beasts.spends_1_season_lifelong_1_slot_natal_commit")
		var ok := _UI.btn(
			null,
			tr_k.call("ui.beasts.bind_natal_beast_2"),
			Callable(),
			"NatalModalBindCommit",
			&"CommitButton",
			Vector2(180, 44),
			null,
			focus_low
		)
		if focus_low:
			TooltipLayer.set_tip(
				ok, {"title": ok.text, "summary": tr_k.call("ui.beasts.requires_50_season_focus_remaining")}
			)
		ok.pressed.connect(func(): on_commit.call("bind_natal_beast", [bid]))
		foot.add_child(ok)
	else:
		title.text = tr_k.call("ui.beasts.natal_spirit_beast_release", {"p0": bname})
		body_l.text = tr_k.call("ui.beasts.choose_how_to_end_your_blood_soul_contract_w", {"p0": bname})
		var peaceful := _UI.btn(
			null,
			tr_k.call("ui.beasts.peaceful_unbind"),
			Callable(),
			"NatalModalPeacefulBtn",
			&"CommitButton",
			Vector2(170, 44),
			null,
			focus_low
		)
		if focus_low:
			TooltipLayer.set_tip(
				peaceful, {"title": peaceful.text, "summary": tr_k.call("ui.beasts.requires_50_season_focus_remaining")}
			)
		else:
			TooltipLayer.set_tip(
				peaceful,
				{
					"title": peaceful.text,
					"fact": tr_k.call("ui.beasts.spends_1_season_5_heart_demon_0_tu_vi_loss"),
					"summary": tr_k.call("ui.beasts.gently_dissolves_the_blood_soul_contract_whi")
				}
			)
		peaceful.pressed.connect(func(): on_commit.call("unbind_natal_beast", [bid]))
		foot.add_child(peaceful)
		var sever := _UI.btn(
			foot,
			tr_k.call("ui.beasts.sever_release"),
			func(): on_commit.call("release_beast", [bid, true]),
			"NatalModalSeverBtn",
			&"CommitButton",
			Vector2(170, 44)
		)
		TooltipLayer.set_tip(
			sever,
			{
				"title": sever.text,
				"fact": tr_k.call("ui.beasts.n_0_seasons_15_heart_demon_10_current_bar_tu"),
				"summary": tr_k.call("ui.beasts.violently_severs_the_contract_and_releases_t")
			}
		)
	return modal


# --- Dead Beast Notice & B5 Pinned Action Bar ------------------------------------------------------------------------


func _build_dead_beast_notice(v: Dictionary) -> void:
	var g: VBoxContainer = Illustrated.ground(body, 8)
	var box: VBoxContainer = section_in(g, "dead_beast", _t("ui.beasts.spirit_beast_passed_away"))
	var bname: String = str(v.get("name", v.get("id", _t("ui.beasts.this_spirit_beast"))))
	var l: Label = line(_t("ui.beasts.this_spirit_beast_has_passed_away_its_memory", {"p0": bname}), box)
	l.name = "DeadBeastNotice"
	var cod_b := _UI.btn(
		box,
		_t("ui.beasts.codex_beasts"),
		func(): open_requested.emit("codex", "beasts", ""),
		"DeadBeastCodexBtn",
		&"CommitButton"
	)
	_first_focus_ctl = cod_b


func _build_b5_bar(_v: Dictionary) -> void:
	_set_btn_icon(bar_open(_t("ui.map.character"), "character"), "win_character", 15)
	_set_btn_icon(bar_open(_t("ui.beasts.inventory"), "inventory"), "win_inventory", 15)
	_set_btn_icon(bar_open(_t("ui.abode.abode"), "abode"), "win_abode", 15)
	_set_btn_icon(bar_open(_t("ui.beasts.codex_beasts_2"), "codex", "beasts"), "win_codex", 15)


# --- Helpers ---------------------------------------------------------------------------------------------------------


func _add_roster_search_bar(parent: Control) -> void:
	var s_ed := LineEdit.new()
	s_ed.name = "BeastsSearch"
	s_ed.placeholder_text = _t("ui.beasts.search_beasts")
	s_ed.text = _search_text
	s_ed.clear_button_enabled = true
	s_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_ed.custom_minimum_size = Vector2(148, 28)
	s_ed.text_changed.connect(
		func(txt: String):
			_search_text = txt
			_apply_roster_search_filter(parent)
	)
	parent.add_child(s_ed)
	_search_input = s_ed


func _apply_roster_search_filter(roster_box: Control) -> void:
	if roster_box == null or not is_instance_valid(roster_box):
		return
	var q: String = TextNorm.fold(_search_text.strip_edges())
	for ch in roster_box.get_children():
		if ch is Control and ch.has_meta(&"search_hay"):
			var hay: String = str(ch.get_meta(&"search_hay", ""))
			(ch as Control).visible = q == "" or hay.contains(q)


## Builds a dark-tinted WCAG-compliant State Pill on parchment (bone #E8D9B5 16 px text) with painted UiSymbols icon.
static func make_state_pill(text: String, tone: String = "wood", glyph: String = "") -> PanelContainer:
	var bg: Color = PILL_WOOD
	match tone:
		"cinnabar":
			bg = RosewoodTheme.semantic_bad_paper()
		"jade":
			bg = RosewoodTheme.semantic_good_paper()
		"lapis":
			bg = PILL_LAPIS
		"gilt":
			bg = PILL_GILT
		_:
			bg = PILL_WOOD
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.set_meta(&"state_pill_tone", tone)
	pill.set_meta(&"state_pill_bg", bg)
	var sb := _UI.sb(bg, Illustrated.BRASS, 1, 3, 7.0, 2.0)
	pill.add_theme_stylebox_override(&"panel", sb)
	var ic_tex: Texture2D = null
	match glyph:
		"!", "seal_vermilion":
			ic_tex = UiSymbols.ornament_texture("seal_vermilion")
		"✦", "badge_star_dao":
			ic_tex = UiSymbols.tex("badge_star_dao")
		"✓", "◈", "seal_jade":
			ic_tex = UiSymbols.ornament_texture("seal_jade")
		"▲", "lifespan":
			ic_tex = UiSymbols.tex("lifespan")
		"sym_travel", "win_places":
			ic_tex = UiSymbols.tex("win_places")
		_:
			if glyph != "":
				ic_tex = UiSymbols.tex(glyph)
				if ic_tex == null:
					ic_tex = UiSymbols.ornament_texture(glyph)
	var clean_t: String = _strip_unicode_chrome(_strip_warn_prefix(text))
	if ic_tex != null:
		var prow := _UI.hbox(pill, 4)
		prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic: TextureRect = _UI.tex_rect(prow, ic_tex, Vector2(14, 14))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := _UI.lbl(prow, clean_t, 16, Illustrated.BONE, false, &"", "StatePillLabel")
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		_UI.lbl(
			pill,
			clean_t,
			16,
			Illustrated.BONE,
			false,
			&"",
			"StatePillLabel"
		)
	return pill


func _ensure_art_catalogues() -> void:
	if _art_catalogues_loaded:
		return
	_art_catalogues_loaded = true
	var fb: FileAccess = FileAccess.open("res://assets/data/creatures_linh_thu.json", FileAccess.READ)
	if fb != null:
		var parsed_b: Variant = JSON.parse_string(fb.get_as_text())
		if parsed_b is Dictionary:
			var fams: Variant = (parsed_b as Dictionary).get("beast_families", {})
			if fams is Dictionary:
				for fid in fams as Dictionary:
					var fdef: Variant = (fams as Dictionary)[fid]
					if fdef is Dictionary:
						var fp: String = str((fdef as Dictionary).get("portrait_path", ""))
						if fp != "":
							_family_portrait_paths[str(fid)] = fp
	var fi: FileAccess = FileAccess.open("res://assets/data/creatures_linh_trung.json", FileAccess.READ)
	if fi != null:
		var parsed_i: Variant = JSON.parse_string(fi.get_as_text())
		if parsed_i is Dictionary:
			var sps: Variant = (parsed_i as Dictionary).get("species", {})
			if sps is Dictionary:
				for sid in sps as Dictionary:
					var sdef: Variant = (sps as Dictionary)[sid]
					if sdef is Dictionary:
						var ip: String = str((sdef as Dictionary).get("icon_path", ""))
						if ip != "":
							_insect_icon_paths[str(sid)] = ip


## Resolves the best painted portrait path for Spirit Beast row [param b]:
## explicit `portrait_path` -> authored named-beast portrait (`res://assets/portraits/beasts/<key>.webp`) ->
## authored cast portrait (`res://assets/portraits/cast/<key>.webp`) ->
## explicit `family_portrait_path` -> canonical `beast_families[family_id].portrait_path`
## (`creatures_linh_thu.json`) -> `""` (triggering [PlaceholderArt]).
func resolve_beast_portrait_path(b: Dictionary) -> String:
	var explicit_p: String = str(b.get("portrait_path", ""))
	if explicit_p != "" and Illustrated.tex(explicit_p) != null:
		return explicit_p
	var beast_keys: Array[String] = []
	for raw_k in [
		str(b.get("cast_key", "")),
		str(b.get("key", "")),
		str(b.get("codex_key", "")),
		str(b.get("id", "")),
	]:
		var k: String = raw_k.strip_edges()
		if k != "" and not k.begins_with("family:") and not beast_keys.has(k):
			beast_keys.append(k)
	for bk in beast_keys:
		var beast_p: String = "res://assets/portraits/beasts/%s.webp" % bk
		if Illustrated.tex(beast_p) != null:
			return beast_p
	var ck: String = str(b.get("cast_key", ""))
	if ck == "":
		ck = str(b.get("key", ""))
	if ck != "":
		var cast_p: String = "res://assets/portraits/cast/%s.webp" % ck
		if Illustrated.tex(cast_p) != null:
			return cast_p
	var fam_explicit: String = str(b.get("family_portrait_path", ""))
	if fam_explicit != "" and Illustrated.tex(fam_explicit) != null:
		return fam_explicit
	var fid: String = str(b.get("family_id", ""))
	if fid != "":
		_ensure_art_catalogues()
		var fam_p: String = str(_family_portrait_paths.get(fid, ""))
		if fam_p != "" and Illustrated.tex(fam_p) != null:
			return fam_p
	return ""


## Resolves the painted species icon path for Spirit Insect colony row [param c]:
## explicit `icon_path` -> canonical `species[species_id].icon_path`
## (`creatures_linh_trung.json`) -> direct `res://assets/icons/insects/<species_id>.png`
## -> `""` (triggering [PlaceholderArt]).
func resolve_insect_icon_path(c: Dictionary) -> String:
	var explicit_p: String = str(c.get("icon_path", ""))
	if explicit_p != "" and Illustrated.tex(explicit_p) != null:
		return explicit_p
	var sid: String = str(c.get("species_id", ""))
	if sid == "":
		sid = str(c.get("species", ""))
	if sid != "":
		_ensure_art_catalogues()
		var sp_p: String = str(_insect_icon_paths.get(sid, ""))
		if sp_p != "" and Illustrated.tex(sp_p) != null:
			return sp_p
		var direct_p: String = "res://assets/icons/insects/%s.png" % sid
		if Illustrated.tex(direct_p) != null:
			return direct_p
	return ""


## Renders a dark #1E2227 tile (1 px warm-ink shadow, NO outer glow) with strictly locked
## [param size_px] dimensions; uses [PlaceholderArt.texture] if unpainted/missing so thumbnails
## never expand horizontally past their box. Tall portraits (h > w) are top-anchored aspect-filled
## via an [AtlasTexture] so faces/heads fill both square roster thumbnails and portrait detail frames
## without black pillarboxes or clipped heads.
static func _make_companion_art(path: String, size_px: Vector2, what: String, gilded: bool = false) -> Control:
	var tex: Texture2D = Illustrated.tex(path)
	var is_ph: bool = tex == null
	var frame := PanelContainer.new()
	_UI.ctl(frame, {"min": size_px, "sfh": Control.SIZE_SHRINK_BEGIN, "sfv": Control.SIZE_SHRINK_BEGIN})
	frame.clip_contents = true
	var sb := _UI.sb(
		Color("#22150E"),
		Color("#FF00FF") if is_ph else (Illustrated.BRASS if (gilded or size_px.x >= 56.0) else Illustrated.BRASS_DIM),
		2 if (not is_ph and (gilded or size_px.x >= 56.0)) else 1,
		3,
		2.0,
		-1.0,
		2 if gilded else 1,
		Color(0.50, 0.35, 0.10, 0.40) if gilded else Color(WARM_INK_SHADOW, 0.45)
	)
	frame.add_theme_stylebox_override(&"panel", sb)
	var inner := Vector2(maxf(16.0, size_px.x - 6.0), maxf(16.0, size_px.y - 6.0))
	var r := TextureRect.new()
	if is_ph:
		r.texture = PlaceholderArt.texture()
		r.stretch_mode = TextureRect.STRETCH_TILE
	elif tex.get_height() > tex.get_width():
		var tw: float = float(tex.get_width())
		var th: float = float(tex.get_height())
		var target_aspect: float = inner.x / inner.y
		var tex_aspect: float = tw / th
		if tex_aspect < target_aspect - 0.001:
			var crop_h: float = clampf(tw / target_aspect, 1.0, th)
			var at := AtlasTexture.new()
			if tex is AtlasTexture:
				var src := tex as AtlasTexture
				at.atlas = src.atlas
				at.region = Rect2(src.region.position.x, src.region.position.y, src.region.size.x, crop_h)
			else:
				at.atlas = tex
				at.region = Rect2(0.0, 0.0, tw, crop_h)
			r.texture = at
		else:
			r.texture = tex
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.clip_contents = true
	else:
		r.texture = tex
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_UI.ctl(r, {"min": inner, "mf": Control.MOUSE_FILTER_IGNORE})
	frame.add_child(r)
	if is_ph and size_px.x >= 80.0:
		var badge := PanelContainer.new()
		_UI.ctl(
			badge,
			{"mf": Control.MOUSE_FILTER_IGNORE, "sfh": Control.SIZE_SHRINK_CENTER, "sfv": Control.SIZE_SHRINK_END}
		)
		var bsb := _UI.sb(Color(0.06, 0.05, 0.04, 0.86), Color.TRANSPARENT, 0, 2, 4.0, 1.0)
		badge.add_theme_stylebox_override(&"panel", bsb)
		var bl := _UI.lbl(badge, what if what.length() <= 16 else "PLACEHOLDER", 10, Color("#FF99FF"))
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(badge)
	return frame


static func _plate_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := _UI.sb(bg, border, 1, 3, 10.0, 4.0)
	return sb


static func _context_banner(
	node_name: String, text: String, bg: Color, live_mode: AccessibilityServer.AccessibilityLiveMode
) -> PanelContainer:
	var p := _UI.panel(null, _plate_style(bg, Illustrated.BRASS), node_name)
	var has_w: bool = _has_warn_prefix(text)
	if has_w:
		var row := _UI.hbox(p, 6)
		var wtex: Texture2D = UiSymbols.ornament_texture("seal_vermilion")
		if wtex != null:
			var ic: TextureRect = _UI.tex_rect(row, wtex, Vector2(16, 16))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := _UI.wlbl(row, _strip_warn_prefix(text), 0, Illustrated.BONE, &"", "", true)
		l.accessibility_live = live_mode
		return p
	var l := _UI.wlbl(p, text, 0, Illustrated.BONE)
	l.accessibility_live = live_mode
	return p


func _submit_nickname(bid: String, raw: String) -> void:
	var trimmed: String = raw.strip_edges()
	var nfc: String = TextNorm.to_nfc(trimmed) if trimmed != "" else ""
	if nfc.length() > 24:
		nfc = nfc.left(24)
	_editing_nickname_for = ""
	action_requested.emit("rename_beast", [bid, nfc])


func _lock_reason(look_only: bool) -> String:
	if _busy:
		return _t("ui.beasts.the_world_turns")
	if look_only:
		var pt: String = str(Dictionary(view.get("guard", {})).get("playthrough_status", "active"))
		if pt == "succession":
			return _t("ui.beasts.companions_held_for_succession_read_only")
		if pt == "ended" or bool(Dictionary(view.get("guard", {})).get("life_over", false)):
			return _t("ui.beasts.life_ended_read_only")
		return _t("ui.beasts.locked_while_an_event_waits_look_only")
	return ""


func _advance_disabled_reason(b: Dictionary, look_only: bool, focus_low: bool) -> String:
	var why: String = _lock_reason(look_only)
	if why != "":
		return why
	if focus_low:
		return _t("ui.beasts.requires_50_season_focus_remaining")
	var code: String = str(b.get("advance_blocked_reason", ""))
	match code:
		"max_realm":
			return _t("ui.beasts.already_at_maximum_realm_deity_transformatio")
		"beast_injured":
			return _t("ui.beasts.treat_the_beast_s_injury_before_attempting_a")
		"stage_not_peak":
			return _t("ui.beasts.needs_stage_3_ai_vien_man_before_advancing_r")
		"realm_cap":
			return _t("ui.beasts.bind_as_natal_beast_or_unlock_beast_soul_uni")
		"cross_realm_beast_cap_reached":
			return _t("ui.beasts.you_already_own_a_1_realm_spirit_beast_max_1")
	return code


func _bind_natal_disabled_reason(b: Dictionary, has_any_natal: bool, look_only: bool, focus_low: bool) -> String:
	var why: String = _lock_reason(look_only)
	if why != "":
		return why
	if focus_low:
		return _t("ui.beasts.requires_50_season_focus_remaining")
	if has_any_natal:
		return _t("ui.beasts.you_already_have_a_natal_spirit_beast_unbind")
	if int(b.get("loyalty", 0)) < 70:
		return _t("ui.beasts.requires_loyalty_70_to_bind_as_natal_spirit")
	return ""


func _evolve_disabled_reason(c: Dictionary, look_only: bool, focus_low: bool) -> String:
	var why: String = _lock_reason(look_only)
	if why != "":
		return why
	if focus_low:
		return _t("ui.beasts.requires_50_season_focus_remaining")
	var code: String = str(c.get("evolve_blocked_reason", ""))
	match code:
		"heirloom_locked":
			return _t(
				"ui.beasts.heirloom_dormant_requires_or_higher",
				{"p0": str(c.get("heirloom_req_realm_name", _t("ui.beasts.higher_realm")))}
			)
		"colony_dormant":
			return _t("ui.beasts.wake_colony_before_attempting_devouring_evol")
		"tier_cap":
			if int(c.get("tier", 0)) >= 4:
				return _t("ui.beasts.already_at_maximum_tier_tier_4")
			return _t("ui.beasts.advance_your_own_realm_before_evolving_this")
		"count_too_low":
			return _t(
				"ui.beasts.requires_at_least_insects_to_attempt_devouri", {"p0": int(c.get("evolve_min_count", 100))}
			)
	return code


static func _compute_max_fit_deploy(v: Dictionary, c: Dictionary) -> int:
	var sb_d: Dictionary = Dictionary(v.get("swarm_budget", {}))
	var budget: int = maxi(1, int(sb_d.get("budget", 1)))
	var total_load: int = int(sb_d.get("total_load", 0))
	var cur_load: int = int(c.get("load", 0))
	var other_load: int = maxi(0, total_load - cur_load)
	var rem_budget: int = maxi(0, budget - other_load)
	var eul: float = maxf(0.01, float(c.get("eff_unit_load", 1.0)))
	var fit: int = int(floor(float(rem_budget) / eul + 1e-9))
	return clampi(fit, 0, maxi(1, int(c.get("count", 1))))


# --- Display-only Fixtures for Run-and-Observe Screenshots (AC-4, AC-BW-02/05/08) ------------------------------------


## Populated display-only view (4 Spirit Beasts + 4 Insect Colonies, incl. unpainted authored Natal Mount beast,
## Injured beast with injured_this_season, Peak Stage 3 beast, Overloaded deploy, Dormant & heirloom_locked colonies).
static func sample_view() -> Dictionary:
	return {
		"capacity":
		{
			"beast_used": 4,
			"beast_total": 4,
			"colony_used": 4,
			"colony_total": 4,
			"over_beast_cap": false,
			"over_colony_cap": false,
			"has_spirit_garden": false,
			"has_cap16": false,
			"has_cap17": false
		},
		"swarm_budget":
		{
			"budget": 459,
			"total_load": 520,
			"raw_total_load": 520,
			"post_trim_load": 459,
			"overloaded": true,
			"trims":
			[
				{
					"colony_id": "col_2",
					"species_id": "han_tam",
					"name": "Hàn Tằm (Frost-Silk Worm)",
					"n_deploy": 80,
					"n_eff": 0,
					"zeroed_stump": true,
					"load_before": 120,
					"load_after": 0
				}
			]
		},
		"mastery": {"skill_id": "ngu_thu", "level": 4, "xp": 65.0, "xp_req": 100.0, "max_level": 9},
		"vitality": {"pct": 20.0, "v_mit": 0.833},
		"pen": {"state": "home", "level": 3, "pen_eff_here": 3, "has_active_pen": true, "unpaid": 0},
		"mount":
		{
			"active_id": "b_hanvu",
			"active_name": "Hàn Vũ",
			"bonus_pct": 35,
			"fallback_id": "b_thanhvan",
			"fallback_name": "Thanh Vân Hạc",
			"fallback_pct": 25
		},
		"guard":
		{
			"look_only": false,
			"event_waiting": false,
			"focus_yield_share": 1.0,
			"focus_low": false,
			"playthrough_status": "active",
			"life_over": false
		},
		"total_seasonal_feed_lt": 214,
		"feed_cut_pct": 23.0,
		"beasts":
		[
			{
				"id": "b_hanvu",
				"key": "han_vu",
				"codex_key": "han_vu",
				"dead": false,
				"is_authored": true,
				"name": "Hàn Vũ",
				"nickname": "",
				"display_name": "Hàn Vũ",
				"family_id": "crane_raptor",
				"family_name": "Hạc Ưng (Crane & Raptor)",
				"species": "Hàn Vũ Hạc",
				"element": "phong",
				"dtype": "phys",
				"tags": ["crane", "bird", "mount"],
				"realm_index": 2,
				"realm_name": "Kết Đan",
				"stage": 1,
				"stage_label": "Kết Đan Trung kỳ",
				"tu_vi": 64.0,
				"tu_vi_req": 100.0,
				"tu_vi_gain": 14.8,
				"age": 598.0,
				"beast_lifespan": 650.0,
				"lifespan_warn": true,
				"loyalty": 82,
				"loyalty_min": 60,
				"loyalty_floor": 50,
				"disobedient": false,
				"is_natal": true,
				"bond_years": 16.0,
				"natal_bond_pct": 20.0,
				"injured_seasons": 0,
				"injured_this_season": false,
				"hatched_this_season": false,
				"active_in_combat": true,
				"is_cross_realm": true,
				"cross_realm_active_capped": false,
				"pack_resonance_with": ["col_1"],
				"feed_bill": 116,
				"tend_cost": 58,
				"tend_enabled": false,
				"advance_ready": false,
				"advance_blocked_reason": "stage_not_peak",
				"advance_insight_pp": 0.0,
				"advance_fuel": 0,
				"combat_preview": {"compiled": true, "c_comp": 1.09, "cd": 0.758, "dtype": "phys", "hook_scale": 1.58},
				"portrait_path": "",
				"breakdowns":
				{
					"combat":
					{
						"label": "Beast combat share",
						"total": 1.09,
						"steps":
						[
							{"label": "Base share", "op": "=", "value": 0.35, "after": 0.35},
							{"label": "Realm ratio", "op": "x", "value": 2.51, "after": 0.88},
							{"label": "Natal bond", "op": "x", "value": 1.20, "after": 1.09, "pct": 20.0}
						]
					},
					"feed":
					{
						"label": "Beast feed",
						"total": 116.0,
						"steps":
						[
							{"label": "Base Kết Đan", "op": "=", "value": 75.0, "after": 75.0},
							{"label": "+1 realm ×2", "op": "x", "value": 2.0, "after": 150.0},
							{"label": "Feed cut", "op": "x", "value": 0.77, "after": 116.0, "pct": -23.0}
						]
					},
					"growth":
					{
						"label": "Beast growth",
						"total": 14.8,
						"steps":
						[
							{"label": "Base", "op": "=", "value": 10.0, "after": 10.0},
							{"label": "Skill + Pen + Vitality", "op": "x", "value": 1.48, "after": 14.8, "pct": 48.0}
						]
					},
					"lifespan":
					{
						"label": "Lifespan",
						"total": 650.0,
						"steps": [{"label": "Kết Đan beast_lifespan", "op": "=", "value": 650.0, "after": 650.0}]
					},
					"advance_odds":
					{
						"label": "Advancement odds",
						"total": 0.55,
						"steps": [{"label": "Base", "op": "=", "value": 0.55, "after": 0.55}]
					},
				},
			},
			{
				"id": "b_batphe",
				"key": "",
				"codex_key": "family:wolf_hound",
				"dead": false,
				"is_authored": false,
				"name": "U Lang (Shadow Wolf)",
				"nickname": "Bất Phệ",
				"display_name": "Bất Phệ",
				"family_id": "wolf_hound",
				"family_name": "Lang Khuyển",
				"species": "U Lang",
				"element": "am",
				"dtype": "chaos",
				"tags": ["wolf", "predator"],
				"realm_index": 0,
				"realm_name": "Luyện Khí",
				"stage": 3,
				"stage_label": "Luyện Khí Đại viên mãn",
				"tu_vi": 100.0,
				"tu_vi_req": 100.0,
				"tu_vi_gain": 12.0,
				"age": 34.0,
				"beast_lifespan": 150.0,
				"lifespan_warn": false,
				"loyalty": 55,
				"loyalty_min": 30,
				"loyalty_floor": 0,
				"disobedient": false,
				"is_natal": false,
				"bond_years": 0.0,
				"natal_bond_pct": 0.0,
				"injured_seasons": 2,
				"injured_this_season": true,
				"hatched_this_season": false,
				"active_in_combat": false,
				"is_cross_realm": false,
				"cross_realm_active_capped": false,
				"pack_resonance_with": [],
				"feed_bill": 2,
				"tend_cost": 5,
				"tend_enabled": true,
				"advance_ready": false,
				"advance_blocked_reason": "beast_injured",
				"advance_insight_pp": 15.0,
				"advance_fuel": 80,
				"combat_preview": {"compiled": false, "c_comp": 0.25, "cd": 1.0, "dtype": "chaos", "hook_scale": 0.70},
				"portrait_path": "",
				"breakdowns":
				{
					"combat": {"total": 0.25, "steps": []},
					"feed": {"total": 2.0, "steps": []},
					"growth": {"total": 12.0, "steps": []},
					"lifespan": {"total": 150.0, "steps": []},
					"advance_odds": {"total": 0.65, "steps": []}
				},
			},
			{
				"id": "b_thanhvan",
				"key": "",
				"codex_key": "family:crane_raptor",
				"dead": false,
				"is_authored": false,
				"name": "Thanh Vân Hạc",
				"nickname": "",
				"display_name": "Thanh Vân Hạc",
				"family_id": "crane_raptor",
				"family_name": "Hạc Ưng",
				"species": "Thanh Vân Hạc",
				"element": "kim",
				"dtype": "phys",
				"tags": ["crane", "mount"],
				"realm_index": 0,
				"realm_name": "Luyện Khí",
				"stage": 3,
				"stage_label": "Luyện Khí Đại viên mãn",
				"tu_vi": 100.0,
				"tu_vi_req": 100.0,
				"tu_vi_gain": 13.5,
				"age": 18.0,
				"beast_lifespan": 150.0,
				"lifespan_warn": false,
				"loyalty": 88,
				"loyalty_min": 30,
				"loyalty_floor": 0,
				"disobedient": false,
				"is_natal": false,
				"bond_years": 0.0,
				"natal_bond_pct": 0.0,
				"injured_seasons": 0,
				"injured_this_season": false,
				"hatched_this_season": false,
				"active_in_combat": true,
				"is_cross_realm": false,
				"cross_realm_active_capped": false,
				"pack_resonance_with": [],
				"feed_bill": 2,
				"tend_cost": 4,
				"tend_enabled": false,
				"advance_ready": true,
				"advance_blocked_reason": "",
				"advance_insight_pp": 0.0,
				"advance_fuel": 80,
				"combat_preview": {"compiled": true, "c_comp": 0.42, "cd": 0.92, "dtype": "phys", "hook_scale": 1.0},
				"portrait_path": "",
				"breakdowns":
				{
					"combat": {"total": 0.42, "steps": []},
					"feed": {"total": 2.0, "steps": []},
					"growth": {"total": 13.5, "steps": []},
					"lifespan": {"total": 150.0, "steps": []},
					"advance_odds":
					{
						"total": 0.72,
						"steps":
						[
							{"label": "Base Trúc Cơ", "op": "=", "value": 0.55, "after": 0.55},
							{"label": "Ngự Thú Lv 4", "op": "+", "value": 0.16, "after": 0.71}
						]
					}
				},
			},
			{
				"id": "b_hatch",
				"key": "",
				"codex_key": "family:turtle_drake",
				"dead": false,
				"is_authored": false,
				"name": "Huyền Quy Ấu Thú",
				"nickname": "",
				"display_name": "Huyền Quy Ấu Thú",
				"family_id": "turtle_drake",
				"family_name": "Quy Giao",
				"species": "Huyền Quy",
				"element": "thuy",
				"dtype": "cold",
				"tags": ["turtle"],
				"realm_index": 0,
				"realm_name": "Luyện Khí",
				"stage": 0,
				"stage_label": "Luyện Khí Sơ kỳ",
				"tu_vi": 0.0,
				"tu_vi_req": 100.0,
				"tu_vi_gain": 13.0,
				"age": 1.0,
				"beast_lifespan": 150.0,
				"lifespan_warn": false,
				"loyalty": 85,
				"loyalty_min": 30,
				"loyalty_floor": 0,
				"disobedient": false,
				"is_natal": false,
				"bond_years": 0.0,
				"natal_bond_pct": 0.0,
				"injured_seasons": 0,
				"injured_this_season": false,
				"hatched_this_season": true,
				"active_in_combat": false,
				"is_cross_realm": false,
				"cross_realm_active_capped": false,
				"pack_resonance_with": [],
				"feed_bill": 2,
				"tend_cost": 4,
				"tend_enabled": false,
				"advance_ready": false,
				"advance_blocked_reason": "stage_not_peak",
				"advance_insight_pp": 0.0,
				"advance_fuel": 0,
				"combat_preview": {"compiled": false, "c_comp": 0.35, "cd": 1.0, "dtype": "cold", "hook_scale": 1.0},
				"portrait_path": "",
				"breakdowns":
				{
					"combat": {"total": 0.35, "steps": []},
					"feed": {"total": 2.0, "steps": []},
					"growth": {"total": 13.0, "steps": []},
					"lifespan": {"total": 150.0, "steps": []},
					"advance_odds": {"total": 0.55, "steps": []}
				},
			},
		],
		"colonies":
		[
			{
				"id": "col_1",
				"species_id": "thiet_khai",
				"codex_key": "insect:thiet_khai",
				"priority_index": 0,
				"name": "Thiết Khải Giáp Trùng (Iron-Shell Beetle)",
				"name_en": "Iron-Shell Beetle",
				"element": "kim",
				"dtype": "phys",
				"tier": 2,
				"tier_realm_name": "Kết Đan",
				"count": 620,
				"mode": "breed",
				"deploy_count": 160,
				"n_eff": 160,
				"load": 400,
				"eff_unit_load": 2.5,
				"n_ref": 300,
				"n_deploy_min": 30,
				"payload_active": true,
				"colony_split_mult": 1.0,
				"payload_split_mult": 1.0,
				"payload_scale": 1.97,
				"swarm_share_pct": 100.0,
				"combat_preview":
				{
					"compiled": true,
					"c_comp": 0.97,
					"cd": 0.77,
					"dtype": "phys",
					"payload_scale": 1.97,
					"payload_active": true
				},
				"effects_summary": ["metal_debuff", "qi_burn"],
				"breed_target": 750,
				"diet_credit": 14.0,
				"diet_credit_cap": 196.0,
				"stone_substitute": false,
				"sovereign": true,
				"pack_resonance": true,
				"pack_resonance_with": ["b_hanvu"],
				"evolve_insight_pp": 10.0,
				"dormant_seasons": 0,
				"dormant_grace_seasons": 8,
				"dormant_protected_by_pen": true,
				"prepaid_feed_lt": 0,
				"hatched_this_season": false,
				"evolved_this_season": false,
				"heirloom_locked": false,
				"heirloom_req_realm": 0,
				"heirloom_req_realm_name": "",
				"feed_bill": 57,
				"maintain_feed": 28,
				"v_diet_season": 98,
				"g_breed": 0.14,
				"coverage_state": "covered",
				"rare_aged_skipped_count": 2,
				"evolve_ready": true,
				"evolve_blocked_reason": "",
				"evolve_min_count": 600,
				"v_evolve": 1100,
				"evolve_fuel": 1540,
				"icon_path": "",
				"breakdowns":
				{
					"combat":
					{
						"label": "Swarm combat share",
						"total": 0.97,
						"steps":
						[
							{"label": "Base swarm share", "op": "=", "value": 0.45, "after": 0.45},
							{"label": "Swarm Sovereign", "op": "x", "value": 1.15, "after": 0.97}
						]
					},
					"feed":
					{
						"label": "Swarm feed",
						"total": 57.0,
						"steps": [{"label": "Base T2", "op": "=", "value": 57.0, "after": 57.0}]
					},
					"diet":
					{
						"label": "Seasonal diet",
						"total": 98.0,
						"steps": [{"label": "Base V_diet", "op": "=", "value": 98.0, "after": 98.0}]
					},
					"load":
					{
						"label": "Colony load",
						"total": 400.0,
						"steps": [{"label": "160 × 2.50 unit_load", "op": "=", "value": 400.0, "after": 400.0}]
					},
					"evolve_odds":
					{
						"label": "Devouring Evolution odds",
						"total": 0.684,
						"steps":
						[
							{"label": "Base T3", "op": "=", "value": 0.45, "after": 0.45},
							{"label": "Ngự Thú + Insight", "op": "+", "value": 0.234, "after": 0.684}
						]
					},
				},
			},
			{
				"id": "col_2",
				"species_id": "han_tam",
				"codex_key": "insect:han_tam",
				"priority_index": 1,
				"name": "Hàn Tằm (Frost-Silk Worm)",
				"name_en": "Frost-Silk Worm",
				"element": "thuy",
				"dtype": "cold",
				"tier": 1,
				"tier_realm_name": "Trúc Cơ",
				"count": 180,
				"mode": "maintain",
				"deploy_count": 80,
				"n_eff": 0,
				"load": 120,
				"eff_unit_load": 1.5,
				"n_ref": 120,
				"n_deploy_min": 12,
				"payload_active": false,
				"colony_split_mult": 0.85,
				"payload_split_mult": 0.85,
				"payload_scale": 0.0,
				"swarm_share_pct": 0.0,
				"combat_preview":
				{
					"compiled": false,
					"c_comp": 0.0,
					"cd": 1.0,
					"dtype": "cold",
					"payload_scale": 0.0,
					"payload_active": false
				},
				"effects_summary": ["chill"],
				"breed_target": 0,
				"diet_credit": 0.0,
				"diet_credit_cap": 80.0,
				"stone_substitute": false,
				"sovereign": false,
				"pack_resonance": false,
				"pack_resonance_with": [],
				"evolve_insight_pp": 0.0,
				"dormant_seasons": 0,
				"dormant_grace_seasons": 8,
				"dormant_protected_by_pen": true,
				"prepaid_feed_lt": 12,
				"hatched_this_season": false,
				"evolved_this_season": false,
				"heirloom_locked": false,
				"heirloom_req_realm": 0,
				"heirloom_req_realm_name": "",
				"feed_bill": 18,
				"maintain_feed": 12,
				"v_diet_season": 40,
				"g_breed": 0.14,
				"coverage_state": "covered",
				"rare_aged_skipped_count": 0,
				"evolve_ready": false,
				"evolve_blocked_reason": "count_too_low",
				"evolve_min_count": 250,
				"v_evolve": 320,
				"evolve_fuel": 420,
				"icon_path": "",
				"breakdowns":
				{
					"combat": {"total": 0.0, "steps": []},
					"feed": {"total": 12.0, "steps": []},
					"diet": {"total": 40.0, "steps": []},
					"load": {"total": 120.0, "steps": []},
					"evolve_odds": {"total": 0.55, "steps": []}
				},
			},
			{
				"id": "col_3",
				"species_id": "xich_diem",
				"codex_key": "insect:xich_diem",
				"priority_index": 2,
				"name": "Xích Diệm Nga (Ember-Wing Moth)",
				"name_en": "Ember-Wing Moth",
				"element": "hoa",
				"dtype": "fire",
				"tier": 0,
				"tier_realm_name": "Luyện Khí",
				"count": 40,
				"mode": "dormant",
				"deploy_count": 0,
				"n_eff": 0,
				"load": 0,
				"eff_unit_load": 1.0,
				"n_ref": 50,
				"n_deploy_min": 5,
				"payload_active": false,
				"colony_split_mult": 1.0,
				"payload_split_mult": 1.0,
				"payload_scale": 0.0,
				"swarm_share_pct": 0.0,
				"combat_preview":
				{
					"compiled": false,
					"c_comp": 0.0,
					"cd": 1.0,
					"dtype": "fire",
					"payload_scale": 0.0,
					"payload_active": false
				},
				"effects_summary": ["burn"],
				"breed_target": 0,
				"diet_credit": 0.0,
				"diet_credit_cap": 40.0,
				"stone_substitute": false,
				"sovereign": false,
				"pack_resonance": false,
				"pack_resonance_with": [],
				"evolve_insight_pp": 0.0,
				"dormant_seasons": 3,
				"dormant_grace_seasons": 8,
				"dormant_protected_by_pen": true,
				"prepaid_feed_lt": 0,
				"hatched_this_season": false,
				"evolved_this_season": false,
				"heirloom_locked": false,
				"heirloom_req_realm": 0,
				"heirloom_req_realm_name": "",
				"feed_bill": 6,
				"maintain_feed": 4,
				"v_diet_season": 20,
				"g_breed": 0.14,
				"coverage_state": "dormant",
				"rare_aged_skipped_count": 0,
				"evolve_ready": false,
				"evolve_blocked_reason": "colony_dormant",
				"evolve_min_count": 100,
				"v_evolve": 100,
				"evolve_fuel": 120,
				"icon_path": "",
				"breakdowns":
				{
					"combat": {"total": 0.0, "steps": []},
					"feed": {"total": 0.0, "steps": []},
					"diet": {"total": 20.0, "steps": []},
					"load": {"total": 0.0, "steps": []},
					"evolve_odds": {"total": 0.60, "steps": []}
				},
			},
			{
				"id": "col_4",
				"species_id": "loi_cham",
				"codex_key": "insect:loi_cham",
				"priority_index": 3,
				"name": "Lôi Châm Phong (Thunder-Needle Hornet)",
				"name_en": "Thunder-Needle Hornet",
				"element": "loi",
				"dtype": "lightning",
				"tier": 3,
				"tier_realm_name": "Nguyên Anh",
				"count": 210,
				"mode": "dormant",
				"deploy_count": 0,
				"n_eff": 0,
				"load": 0,
				"eff_unit_load": 4.0,
				"n_ref": 750,
				"n_deploy_min": 75,
				"payload_active": false,
				"colony_split_mult": 1.0,
				"payload_split_mult": 1.0,
				"payload_scale": 0.0,
				"swarm_share_pct": 0.0,
				"combat_preview":
				{
					"compiled": false,
					"c_comp": 0.0,
					"cd": 1.0,
					"dtype": "lightning",
					"payload_scale": 0.0,
					"payload_active": false
				},
				"effects_summary": ["thunder_debuff"],
				"breed_target": 0,
				"diet_credit": 0.0,
				"diet_credit_cap": 400.0,
				"stone_substitute": false,
				"sovereign": true,
				"pack_resonance": false,
				"pack_resonance_with": [],
				"evolve_insight_pp": 0.0,
				"dormant_seasons": 0,
				"dormant_grace_seasons": 8,
				"dormant_protected_by_pen": true,
				"prepaid_feed_lt": 0,
				"hatched_this_season": false,
				"evolved_this_season": false,
				"heirloom_locked": true,
				"heirloom_req_realm": 2,
				"heirloom_req_realm_name": "Kết Đan",
				"feed_bill": 180,
				"maintain_feed": 90,
				"v_diet_season": 220,
				"g_breed": 0.14,
				"coverage_state": "dormant",
				"rare_aged_skipped_count": 0,
				"evolve_ready": false,
				"evolve_blocked_reason": "heirloom_locked",
				"evolve_min_count": 1500,
				"v_evolve": 3800,
				"evolve_fuel": 4200,
				"icon_path": "",
				"breakdowns":
				{
					"combat": {"total": 0.0, "steps": []},
					"feed": {"total": 0.0, "steps": []},
					"diet": {"total": 220.0, "steps": []},
					"load": {"total": 0.0, "steps": []},
					"evolve_odds": {"total": 0.40, "steps": []}
				},
			},
		],
		"breakdowns":
		{
			"capacity":
			{
				"label": "Spirit Beast slots",
				"total": 4.0,
				"steps":
				[
					{"label": "Base", "op": "=", "value": 1.0, "after": 1.0},
					{"label": "Thần Hồn", "op": "+", "value": 2.0, "after": 3.0},
					{"label": "Đạo Đồ", "op": "+", "value": 1.0, "after": 4.0}
				]
			},
			"colony_capacity":
			{
				"label": "Colony slots",
				"total": 4.0,
				"steps":
				[
					{"label": "Base", "op": "=", "value": 1.0, "after": 1.0},
					{"label": "Ngự Thú Lv 4", "op": "+", "value": 1.0, "after": 2.0},
					{"label": "Active Beast Pen", "op": "+", "value": 1.0, "after": 3.0},
					{"label": "Đạo Đồ", "op": "+", "value": 1.0, "after": 4.0}
				]
			},
			"swarm_budget":
			{
				"label": "Swarm budget (B_swarm)",
				"total": 459.0,
				"steps":
				[
					{"label": "Thần Thức base", "op": "=", "value": 310.0, "after": 310.0},
					{"label": "Ngự Thú Lv 4 (+48%)", "op": "x", "value": 1.48, "after": 459.0, "pct": 48.0}
				]
			},
			"swarm_load":
			{
				"label": "Deployed load",
				"total": 520.0,
				"steps":
				[
					{"label": "Thiết Khải Giáp Trùng (×160)", "op": "+", "value": 400.0, "after": 400.0},
					{"label": "Hàn Tằm (×80)", "op": "+", "value": 120.0, "after": 520.0}
				]
			},
			"f2_odds":
			{
				"label": "Wild tame odds",
				"total": 0.42,
				"steps":
				[
					{"label": "Base", "op": "=", "value": 0.15, "after": 0.15},
					{"label": "Ngự Thú Lv 4", "op": "+", "value": 0.20, "after": 0.35},
					{"label": "Thần Hồn", "op": "+", "value": 0.07, "after": 0.42}
				]
			},
			"combat":
			{
				"label": "Active companion combat",
				"total": 2.48,
				"steps":
				[
					{"label": "Hàn Vũ", "op": "+", "value": 1.09, "after": 1.09},
					{"label": "Thanh Vân Hạc", "op": "+", "value": 0.42, "after": 1.51},
					{"label": "Thiết Khải Giáp Trùng", "op": "+", "value": 0.97, "after": 2.48}
				]
			},
			"feed":
			{
				"label": "Seasonal companion feed",
				"total": 214.0,
				"steps":
				[
					{"label": "Hàn Vũ (Natal)", "op": "+", "value": 116.0, "after": 116.0},
					{"label": "Bất Phệ (Beast)", "op": "+", "value": 2.0, "after": 118.0},
					{"label": "Thiết Khải Giáp Trùng (breed)", "op": "+", "value": 57.0, "after": 175.0},
					{"label": "Hàn Tằm (maintain)", "op": "+", "value": 12.0, "after": 187.0}
				]
			},
			"vitality":
			{
				"label": "Companion Vitality",
				"total": 20.0,
				"steps":
				[
					{"label": "Companion Vitality", "op": "=", "value": 20.0, "after": 20.0},
					{"label": "Vitality Shield", "op": "x", "value": 0.833, "after": 16.66}
				]
			},
			"mount":
			{
				"label": "Mount bonus",
				"total": 35.0,
				"steps": [{"label": "Hàn Vũ (Kết Đan)", "op": "=", "value": 35.0, "after": 35.0}]
			},
		},
	}


## Populated display-only Z7 Material Picker view for screenshot evidence (AC-4, AC-BW-08).
static func sample_material_picker_view(target_kind: String = "colony") -> Dictionary:
	if target_kind == "beast":
		return {
			"ok": true,
			"target_kind": "beast",
			"target_id": "b_thanhvan",
			"target_value": 240,
			"min_rarity": 3,
			"needs_beast_catalyst": true,
			"fuel_lt": 280,
			"odds_breakdown":
			{
				"label": "Beast Advancement Odds",
				"total": 0.72,
				"steps":
				[
					{"label": "Base Trúc Cơ", "op": "=", "value": 0.55, "after": 0.55},
					{"label": "Ngự Thú Lv 4", "op": "+", "value": 0.16, "after": 0.71}
				]
			},
			"preview_success_count": 1,
			"preview_fail_count": 1,
			"p_sovereign": 0.0,
			"already_sovereign": false,
			"items":
			[
				{
					"id": "m_yeudan",
					"template": "yeu_dan_r3",
					"name": "Tam Giai Yêu Đan",
					"kind": "material",
					"element": "kim",
					"resource_kind": "beast",
					"rarity": 3,
					"item_rarity": 3,
					"credit_value": 140,
					"herb_credit": 0,
					"held_value": 140,
					"qty": 2,
					"age": 0.0,
					"is_beast_catalyst": true,
					"eligible": true,
					"ineligible_reason": ""
				},
				{
					"id": "m_tukim",
					"template": "tu_kim_sa",
					"name": "Tử Kim Sa",
					"kind": "material",
					"element": "kim",
					"resource_kind": "ore",
					"rarity": 4,
					"item_rarity": 5,
					"credit_value": 180,
					"herb_credit": 0,
					"held_value": 180,
					"qty": 3,
					"age": 0.0,
					"is_beast_catalyst": false,
					"eligible": true,
					"ineligible_reason": ""
				},
				{
					"id": "m_tinhthiet",
					"template": "tinh_thiet",
					"name": "Tinh Thiết",
					"kind": "material",
					"element": "kim",
					"resource_kind": "ore",
					"rarity": 1,
					"item_rarity": 2,
					"credit_value": 20,
					"herb_credit": 0,
					"held_value": 20,
					"qty": 8,
					"age": 0.0,
					"is_beast_catalyst": false,
					"eligible": false,
					"ineligible_reason": "low_rarity"
				},
			],
		}
	return {
		"ok": true,
		"target_kind": "colony",
		"target_id": "col_1",
		"current_count": 620,
		"target_value": 320,
		"min_rarity": 3,
		"needs_beast_catalyst": false,
		"fuel_lt": 1540,
		"odds_breakdown":
		{
			"label": "Devouring Evolution Odds (F2)",
			"total": 0.684,
			"steps":
			[
				{"label": "Base T2→T3", "op": "=", "value": 0.45, "after": 0.45},
				{"label": "Ngự Thú Lv 4", "op": "+", "value": 0.16, "after": 0.61},
				{"label": "Pity Insight (+10 pp)", "op": "+", "value": 0.074, "after": 0.684}
			]
		},
		"preview_success_count": 124,
		"preview_fail_count": 372,
		"p_sovereign": 0.25,
		"already_sovereign": true,
		"items":
		[
			{
				"id": "m_tukim",
				"template": "tu_kim_sa",
				"name": "Tử Kim Sa",
				"kind": "material",
				"element": "kim",
				"resource_kind": "ore",
				"rarity": 4,
				"item_rarity": 5,
				"credit_value": 180,
				"herb_credit": 0,
				"held_value": 180,
				"qty": 3,
				"age": 0.0,
				"is_beast_catalyst": false,
				"eligible": true,
				"ineligible_reason": ""
			},
			{
				"id": "h_kimchi",
				"template": "kim_linh_chi",
				"name": "Kim Linh Chi",
				"kind": "herb",
				"element": "kim",
				"resource_kind": "",
				"rarity": 3,
				"item_rarity": 3,
				"credit_value": 45,
				"herb_credit": 45,
				"held_value": 90,
				"qty": 4,
				"age": 25.0,
				"is_beast_catalyst": false,
				"eligible": true,
				"ineligible_reason": ""
			},
			{
				"id": "m_tinhthiet",
				"template": "tinh_thiet",
				"name": "Tinh Thiết",
				"kind": "material",
				"element": "kim",
				"resource_kind": "ore",
				"rarity": 1,
				"item_rarity": 2,
				"credit_value": 20,
				"herb_credit": 0,
				"held_value": 20,
				"qty": 8,
				"age": 0.0,
				"is_beast_catalyst": false,
				"eligible": false,
				"ineligible_reason": "low_rarity"
			},
			{
				"id": "h_xichhuyet",
				"template": "xich_huyet_dang",
				"name": "Xích Huyết Đằng",
				"kind": "herb",
				"element": "hoa",
				"resource_kind": "",
				"rarity": 3,
				"item_rarity": 3,
				"credit_value": 22,
				"herb_credit": 22,
				"held_value": 22,
				"qty": 2,
				"age": 10.0,
				"is_beast_catalyst": false,
				"eligible": false,
				"ineligible_reason": "diet_mismatch"
			},
		],
	}
