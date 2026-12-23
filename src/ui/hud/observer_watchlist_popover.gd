class_name ObserverWatchlistPopover
extends PopupPanel
## Floating Rosewood & Parchment Observer Watchlist and Auto-Pause Popover
## (`design/ux/observer-and-chronicle.md` Surface 3, Story 1.4).
##
## Pure presentation widget driven exclusively by deep-copied DTO dictionaries — zero direct
## `GameSession` access (`ADR-0006`).
##
## Tabs:
## - Cultivators (`32` cap) with `1`-star (Notify) / `2`-star (Auto-Pause) toggle, `[Follow]`, `[Inspect]`
## - Sects (`8` cap)
## - Arcs (`16` cap)
## - Memorials (`64` cap, `badge_memorial_tablet`)
## - Ones to Watch (read-only starter/breakout discovery with 1-click `[Watch]` — preview NEVER pins)
## - Auto-Pause (3 presets: Quiet / Story / Everything + all 13 canonical triggers + `spoiler_safe_duels`)
##
## Busy-state locking (`set_busy(true)`): sets `BaseButton.disabled = true` + handler `if _busy: return`
## + static `String` tooltip (`ui.observer.busy_finishing`) + inline header status banner
## `"Finishing current season..."`. NEVER sets `mouse_behavior_recursive` on the root container.

## Emitted when a cultivator, sect, arc, or memorial watch/star state is changed.
signal watch_changed(kind: String, entity_id: String, watched: bool, star_level: int)
## Emitted when any Auto-Pause preset, trigger checkbox, or `spoiler_safe_duels` preference changes.
signal auto_pause_changed(prefs: Dictionary)
## Emitted when the player clicks to inspect a cultivator, sect, place, or arc (`"npc"`, `"sect"`, `"place"`, `"arc"`).
signal entity_selected(kind: String, entity_id: String)
## Emitted when the player requests Follow Camera on a living cultivator.
signal follow_requested(pid: String)
## Emitted when the player clicks `[Watch All Leads]` on an active emergent drama.
signal watch_all_leads_requested(pids: Array)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

const TAB_NPCS := "npcs"
const TAB_SECTS := "sects"
const TAB_ARCS := "arcs"
const TAB_MEMORIALS := "memorials"
const TAB_ONES := "ones_to_watch"
const TAB_AUTO_PAUSE := "auto_pause"
const ARCS_PAGE_SIZE: int = 15

static var _art_cache: Dictionary = {}

const ARC_FAMILIES: Array[String] = [
	"blood_vendetta",
	"forbidden_bond",
	"relic_scramble",
	"mentor_betrayal",
	"prodigy_rivalry",
	"sect_schism",
	"fallen_sect_revival",
	"hermit_inheritance",
]

const ARC_FAMILY_FALLBACKS := {
	"blood_vendetta": "Blood Vendetta",
	"forbidden_bond": "Forbidden Bond",
	"relic_scramble": "Relic Scramble",
	"mentor_betrayal": "Mentor Betrayal",
	"prodigy_rivalry": "Prodigy Rivalry",
	"sect_schism": "Sect Schism",
	"fallen_sect_revival": "Fallen Sect Revival",
	"hermit_inheritance": "Hermit Inheritance",
}

const CANONICAL_TRIGGER_KEYS: Array[String] = [
	"watched_npc_death",
	"watched_npc_duel",
	"world_realm_ascension_hoa_than_plus",
	"watched_sect_war_or_treaty",
	"watched_sect_succession_or_rebellion",
	"world_catastrophe_or_cycle",
	"watched_betrayal",
	"watched_npc_arc_climax",
	"watched_milestone",
	"watched_npc_realm_breakthrough",
	"watched_npc_major_bond",
	"watched_arc_stage_advance",
	"world_artifact_forged_or_claimed",
	"world_era_change",
	"run_until_target_reached",
	"era_shift",
	"great_power_shift",
]

const DEFAULT_PRESETS := {
	"quiet": {
		"watched_npc_death": true,
		"watched_npc_duel": false,
		"world_realm_ascension_hoa_than_plus": true,
		"watched_sect_war_or_treaty": false,
		"watched_sect_succession_or_rebellion": false,
		"world_catastrophe_or_cycle": true,
		"watched_betrayal": false,
		"watched_npc_arc_climax": false,
		"watched_milestone": false,
		"watched_npc_realm_breakthrough": false,
		"watched_npc_major_bond": false,
		"watched_arc_stage_advance": false,
		"world_artifact_forged_or_claimed": false,
		"world_era_change": false,
		"run_until_target_reached": true,
		"era_shift": true,
		"great_power_shift": false,
	},
	"story": {
		"watched_npc_death": true,
		"watched_npc_duel": true,
		"world_realm_ascension_hoa_than_plus": true,
		"watched_sect_war_or_treaty": true,
		"watched_sect_succession_or_rebellion": true,
		"world_catastrophe_or_cycle": true,
		"watched_betrayal": true,
		"watched_npc_arc_climax": true,
		"watched_milestone": true,
		"watched_npc_realm_breakthrough": true,
		"watched_npc_major_bond": true,
		"watched_arc_stage_advance": false,
		"world_artifact_forged_or_claimed": false,
		"world_era_change": true,
		"run_until_target_reached": true,
		"era_shift": true,
		"great_power_shift": true,
	},
	"everything": {
		"watched_npc_death": true,
		"watched_npc_duel": true,
		"world_realm_ascension_hoa_than_plus": true,
		"watched_sect_war_or_treaty": true,
		"watched_sect_succession_or_rebellion": true,
		"world_catastrophe_or_cycle": true,
		"watched_betrayal": true,
		"watched_npc_arc_climax": true,
		"watched_milestone": true,
		"watched_npc_realm_breakthrough": true,
		"watched_npc_major_bond": true,
		"watched_arc_stage_advance": true,
		"world_artifact_forged_or_claimed": true,
		"world_era_change": true,
		"run_until_target_reached": true,
		"era_shift": true,
		"great_power_shift": true,
	},
}

const TRIGGER_GROUPS := [
	{
		"header_key": "ui.observer.ap_group_watched",
		"header_fallback": "WATCHED CULTIVATORS & DRAMAS",
		"keys": [
			"watched_npc_death",
			"watched_npc_duel",
			"watched_betrayal",
			"watched_npc_arc_climax",
			"watched_milestone",
			"watched_npc_realm_breakthrough",
			"watched_npc_major_bond",
			"watched_arc_stage_advance",
		],
	},
	{
		"header_key": "ui.observer.ap_group_sects",
		"header_fallback": "WATCHED SECTS",
		"keys": [
			"watched_sect_war_or_treaty",
			"watched_sect_succession_or_rebellion",
		],
	},
	{
		"header_key": "ui.observer.ap_group_world",
		"header_fallback": "CONTINENT-WIDE & CLOCK",
		"keys": [
			"world_realm_ascension_hoa_than_plus",
			"world_catastrophe_or_cycle",
			"world_artifact_forged_or_claimed",
			"world_era_change",
			"era_shift",
			"great_power_shift",
			"run_until_target_reached",
		],
	},
]

const TRIGGER_LABELS := {
	"watched_npc_death": ["ui.observer.trig_npc_death", "Death of watched cultivator"],
	"watched_npc_duel": ["ui.observer.trig_npc_duel", "Watched cultivator duel"],
	"world_realm_ascension_hoa_than_plus": ["ui.observer.trig_hoa_than", "Hóa Thần ascension"],
	"watched_sect_war_or_treaty": ["ui.observer.trig_sect_war", "Watched sect war or treaty"],
	"watched_sect_succession_or_rebellion": ["ui.observer.trig_sect_fate", "Sect succession, rebellion, or fall"],
	"world_catastrophe_or_cycle": ["ui.observer.trig_world_cycle", "Catastrophe or secret realm cycle"],
	"watched_betrayal": ["grand_sim_ledger.ap_trig_watched_betrayal", "Watched cultivator betrayal"],
	"watched_npc_arc_climax": ["ui.observer.trig_arc_climax", "Watched drama climax"],
	"watched_milestone": ["grand_sim_ledger.ap_trig_watched_milestone", "Watched personal milestone climax"],
	"watched_npc_realm_breakthrough": ["ui.observer.trig_breakthrough", "Watched realm breakthrough"],
	"watched_npc_major_bond": ["ui.observer.trig_major_bond", "Major bond or blood feud"],
	"watched_arc_stage_advance": ["ui.observer.trig_arc_stage", "Watched drama stage advance"],
	"world_artifact_forged_or_claimed": ["ui.observer.trig_artifact", "Legendary artifact event"],
	"world_era_change": ["ui.observer.trig_era_change", "Living era change"],
	"era_shift": ["grand_sim_ledger.ap_trig_era_shift", "Dynamic world era shift"],
	"great_power_shift": ["grand_sim_ledger.ap_trig_great_power_shift", "Major Great Power shift (Hegemon / Schism)"],
	"run_until_target_reached": ["ui.observer.trig_run_until", "Run-Until target reached (when armed)"],
}

var _loc_ref: Loc = null
var _busy: bool = false
var _active_tab: String = TAB_NPCS
var _search_query: String = ""
var _ones_filter: String = "all"
var _arc_scope_watched_only: bool = false
var _arc_family_filter: String = ""
var _arc_climax_only: bool = false
var _arcs_page: int = 1
var _active_arcs_dto: Dictionary = {}
var _data: Dictionary = {}
var _auto_pause: Dictionary = {}
var _mutating_controls: Array[BaseButton] = []

var _shell: PanelContainer = null
var _header_bar: HBoxContainer = null
var _title_lbl: Label = null
var _btn_close: Button = null
var _busy_banner: PanelContainer = null
var _busy_lbl: Label = null
var _tabs_flow: HFlowContainer = null
var _tab_buttons: Dictionary = {}  # tab_id -> Button
var _search_row: HBoxContainer = null
var _search_edit: LineEdit = null
var _btn_clear_search: Button = null
var _body_panel: PanelContainer = null
var _body_scroll: ScrollContainer = null
var _body_list: VBoxContainer = null
var _footer_lbl: Label = null
var _live_polite: Label = null
var _fitting_bounds: bool = false
var _fit_deferred_queued: bool = false
var _open_motion_armed: bool = false
var _open_tween: Tween = null


func _init() -> void:
	name = "ObserverWatchlistPopover"
	borderless = true
	# The frame lives on the shell (not the window) so the whole popover can fade and grow in from its trigger corner;
	# a Window has no modulate or scale (motion review, missed opportunity B).
	transparent_bg = true
	size = Vector2i(480, 420)
	min_size = Vector2i(420, 200)
	max_size = Vector2i(480, 620)
	add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	_auto_pause = _default_auto_pause()
	_build_ui()
	_rebuild_active_tab()
	about_to_popup.connect(_on_about_to_popup)
	size_changed.connect(_clamp_to_viewport_above_toolbar)
	visibility_changed.connect(_on_visibility_changed)


func _on_about_to_popup() -> void:
	_clamp_to_viewport_above_toolbar()
	_queue_deferred_fit()
	if _open_motion_armed:
		_open_motion_armed = false
		_play_open_motion()


## Arms the next popup to fade in from [constant UiMotion.POPOVER_FROM_SCALE] at its top-left (trigger) corner. The
## map screen arms it only for pointer opens with motion allowed; the O hotkey and reduced motion open it instantly.
func arm_open_motion(on: bool) -> void:
	_open_motion_armed = on


## True while the open motion is playing (tests and the map screen).
func is_open_motion_playing() -> bool:
	return _open_tween != null and _open_tween.is_valid()


func _play_open_motion() -> void:
	_stop_open_motion()
	if _shell == null or not is_inside_tree():
		return
	if _W.is_headless_runtime() or _W._is_screenshot_run():
		return
	_shell.modulate.a = 0.0
	_shell.offset_transform_enabled = true
	_shell.offset_transform_pivot_ratio = Vector2.ZERO
	_shell.offset_transform_scale = Vector2.ONE * UiMotion.POPOVER_FROM_SCALE
	_open_tween = _shell.create_tween()
	_open_tween.set_parallel(true)
	_open_tween.tween_property(_shell, "modulate:a", 1.0, UiMotion.POPOVER_SEC).set_custom_interpolator(UiMotion.ease_out)
	_open_tween.tween_property(_shell, "offset_transform_scale", Vector2.ONE, UiMotion.POPOVER_SEC).set_custom_interpolator(
		UiMotion.ease_out
	)
	_open_tween.chain().tween_callback(_stop_open_motion)


func _stop_open_motion() -> void:
	if _open_tween != null and _open_tween.is_valid():
		_open_tween.kill()
	_open_tween = null
	if _shell != null:
		_shell.modulate.a = 1.0
		_shell.offset_transform_scale = Vector2.ONE
		_shell.offset_transform_enabled = false


func _on_visibility_changed() -> void:
	if not visible:
		_open_motion_armed = false
		_stop_open_motion()
	if visible:
		_clamp_to_viewport_above_toolbar()
		_queue_deferred_fit()


func _queue_deferred_fit() -> void:
	if _fit_deferred_queued or not is_inside_tree():
		return
	_fit_deferred_queued = true
	call_deferred(&"_run_deferred_fit")


func _run_deferred_fit() -> void:
	_fit_deferred_queued = false
	if is_inside_tree() and visible:
		_clamp_to_viewport_above_toolbar()


func _measure_desired_height(max_h: int) -> int:
	var chrome_h: float = 20.0  # 4 px outer border + 16 px shell top/bottom margin
	if _header_bar != null:
		chrome_h += maxf(32.0, _header_bar.get_combined_minimum_size().y) + 6.0
	if _busy_banner != null and _busy_banner.visible:
		chrome_h += maxf(26.0, _busy_banner.get_combined_minimum_size().y) + 6.0
	if _tabs_flow != null:
		var tabs_min_h: float = _tabs_flow.get_combined_minimum_size().y
		var tabs_cur_h: float = _tabs_flow.size.y if _tabs_flow.size.x > 100.0 else 0.0
		chrome_h += maxf(68.0 if tabs_cur_h <= 1.0 else tabs_cur_h, tabs_min_h) + 6.0
	if _search_row != null and _search_row.visible:
		chrome_h += maxf(32.0, _search_row.get_combined_minimum_size().y) + 6.0
	if _footer_lbl != null:
		chrome_h += maxf(18.0, _footer_lbl.get_combined_minimum_size().y) + 6.0
	chrome_h += 18.0  # ParchmentBody 8 px top/bottom recess + 2 px border
	var list_h: float = _body_list.get_combined_minimum_size().y if _body_list != null else 0.0
	var content_h: float = maxf(64.0, list_h + 10.0)
	return clampi(int(ceilf(chrome_h + content_h)), mini(200, max_h), max_h)


func _clamp_to_viewport_above_toolbar() -> void:
	if _fitting_bounds:
		return
	var vp_sz: Vector2 = Vector2.ZERO
	var p: Node = get_parent()
	if p is Control and (p as Control).is_inside_tree():
		vp_sz = (p as Control).get_viewport_rect().size
	elif is_inside_tree() and get_tree() != null and get_tree().root != null:
		vp_sz = Vector2(get_tree().root.size)
	if vp_sz.x <= 0.0 or vp_sz.y <= 0.0:
		return
	_fitting_bounds = true
	var max_w: int = mini(480, maxi(320, int(floorf(vp_sz.x - 32.0))))
	var target_w: int = max_w
	var pos_x: int = clampi(position.x, 16, maxi(16, int(floorf(vp_sz.x - 16.0)) - target_w))
	var pos_y: int = maxi(16, position.y if position.y > 0 else 80)

	var bottom_ceiling: float = vp_sz.y - 16.0
	var found_z4: bool = false
	if p != null:
		for sib_name in ["Z4BottomToolbar", "ObserverSpotlightStrip"]:
			var sib: Node = p.find_child(sib_name, true, false)
			if sib is Control and (sib as Control).is_visible_in_tree():
				var sr: Rect2 = (sib as Control).get_global_rect()
				if sr.size.x > 0.5 and sr.size.y > 0.5 and sr.position.y > float(pos_y) + 120.0:
					if sib_name == "Z4BottomToolbar":
						found_z4 = true
					if float(pos_x) < sr.end.x + 2.0 and float(pos_x + target_w) > sr.position.x - 2.0:
						bottom_ceiling = minf(bottom_ceiling, sr.position.y - 8.0)
	if not found_z4:
		bottom_ceiling = minf(bottom_ceiling, vp_sz.y - 132.0)

	var max_h: int = clampi(int(floorf(bottom_ceiling - float(pos_y))), 180, mini(620, int(floorf(vp_sz.y - 96.0))))
	if float(pos_y) + float(max_h) > bottom_ceiling:
		pos_y = maxi(16, int(floorf(bottom_ceiling)) - max_h)
		max_h = maxi(180, int(floorf(bottom_ceiling - float(pos_y))))

	var desired_h: int = _measure_desired_height(max_h)
	var target_min := Vector2i(mini(420, target_w), mini(200, max_h))
	if min_size != target_min:
		min_size = target_min
	var target_max := Vector2i(target_w, max_h)
	if max_size != target_max:
		max_size = target_max
	var target_pos := Vector2i(pos_x, pos_y)
	if position != target_pos:
		position = target_pos
	var target_sz := Vector2i(target_w, desired_h)
	if size != target_sz:
		size = target_sz
	_fitting_bounds = false


## Injects the localization service [param loc] and refreshes all visible tabs, headers, and tooltips.
func setup(loc: Loc) -> void:
	if _loc_ref != null and _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.disconnect(_on_locale_changed)
	_loc_ref = loc
	if _loc_ref != null and not _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.connect(_on_locale_changed)
	_update_chrome_labels()
	_rebuild_active_tab()


## Locks or unlocks mutating watch/star/preset controls while a season tick is resolving.
## Never sets `mouse_behavior_recursive` so hover tooltips and keyboard focus stay active.
func set_busy(busy: bool) -> void:
	_busy = busy
	_apply_busy_state()


## Switches directly to [param tab_id] (`npcs`, `sects`, `arcs`, `memorials`, `ones_to_watch`, `auto_pause`).
func select_tab(tab_id: String) -> void:
	var norm: String = tab_id.strip_edges().to_lower()
	if not (norm in [TAB_NPCS, TAB_SECTS, TAB_ARCS, TAB_MEMORIALS, TAB_ONES, TAB_AUTO_PAUSE]):
		return
	_active_tab = norm
	_update_tab_styles()
	_rebuild_active_tab()


## Rebuilds the popover from deep-copied DTO [param data] (`watchlist_npcs`, `watchlist_sects`,
## `watchlist_arcs`, `active_arcs`, `memorials`, `ones_to_watch`, `auto_pause`, `observer_cfg`, `busy`).
func refresh(data: Dictionary) -> void:
	_data = data.duplicate(true)
	if _data.has("active_arcs") and _data["active_arcs"] is Dictionary:
		_active_arcs_dto = _data["active_arcs"] as Dictionary
	if _data.has("auto_pause") and _data["auto_pause"] is Dictionary:
		_auto_pause = _normalize_auto_pause(_data["auto_pause"] as Dictionary)
	if _data.has("busy"):
		_busy = bool(_data.get("busy", false))
	_update_chrome_labels()
	_rebuild_active_tab()
	_apply_busy_state()


## Updates the Live Dramas / Arc Board payload from a deep-copied [method GameQuery.active_arcs] DTO
## without touching [GameSession].
func set_active_arcs(dto: Dictionary) -> void:
	_active_arcs_dto = dto.duplicate(true)
	_arcs_page = 1
	_update_chrome_labels()
	if _active_tab == TAB_ARCS:
		_rebuild_active_tab()
		_apply_busy_state()


func _loc() -> Loc:
	return _loc_ref if _loc_ref != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, fallback: String = "") -> String:
	var l: Loc = _loc()
	if l != null and key.begins_with("grand_sim_ledger."):
		var rec_id: String = key.substr("grand_sim_ledger.".length())
		var hit: String = l.resolve_optional_data("grand_sim_ledger", rec_id, "name")
		if hit != "":
			return l.substitute_tokens(hit, params) if not params.is_empty() else hit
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


static func _resolve_icon(sym_id: String, fallback_id: String = "") -> Texture2D:
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		return t
	var direct_path: String = "res://assets/icons/ui/%s.png" % sym_id
	var cached: Texture2D = _load_png_cached(direct_path)
	if cached != null:
		return cached
	if fallback_id != "":
		var fb: Texture2D = UiSymbols.tex(fallback_id)
		if fb != null:
			return fb
		var fb_cached: Texture2D = _load_png_cached("res://assets/icons/ui/%s.png" % fallback_id)
		if fb_cached != null:
			return fb_cached
	return PlaceholderArt.texture()


static func _load_png_cached(res_path: String) -> Texture2D:
	if res_path == "":
		return null
	if _art_cache.has(res_path):
		return _art_cache[res_path] as Texture2D
	var loaded: Texture2D = null
	if ResourceLoader.exists(res_path, "Texture2D"):
		loaded = load(res_path) as Texture2D
	if loaded == null and FileAccess.file_exists(res_path):
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(res_path))
		if img != null and not img.is_empty():
			loaded = ImageTexture.create_from_image(img)
	if loaded != null:
		_art_cache[res_path] = loaded
	return loaded


static func _load_banner_tex(banner_name: String) -> Texture2D:
	if banner_name == "":
		return null
	return _load_png_cached("res://assets/art/ui_banners/%s.png" % banner_name)


static func _resolve_portrait_texture(rec: Dictionary) -> Texture2D:
	var raw_p: Variant = rec.get("portrait", null)
	if raw_p is Texture2D:
		return raw_p as Texture2D
	if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
		var t_dict: Texture2D = PortraitPicker.texture_for(raw_p as Dictionary)
		if t_dict != null:
			return t_dict
	var portrait_path: String = str(rec.get("portrait_path", "")).strip_edges()
	if portrait_path != "":
		var t_path: Texture2D = PortraitPicker.texture_for({"path": portrait_path})
		if t_path != null:
			return t_path
	var pid: String = str(rec.get("pid", rec.get("id", ""))).strip_edges()
	if pid == "":
		return _resolve_icon("badge_observer_eye")
	var r_idx: int = UiSymbols.realm_index_of(rec, 0)
	var age_v: float = float(rec.get("age", 28.0))
	var look_s: String = str(rec.get("look", "")).strip_edges()
	if look_s == "":
		look_s = "youth" if age_v < 24.0 else "prime"
	var sex_raw: String = str(rec.get("sex", rec.get("gender", "m"))).strip_edges().to_lower()
	var sex_s: String = "f" if sex_raw in ["f", "female", "nu", "nữ", "woman", "girl"] else "m"
	var t_q: Texture2D = PortraitPicker.texture_for({
		"id": pid,
		"cast": str(rec.get("cast", rec.get("cast_key", ""))).strip_edges(),
		"sex": sex_s,
		"look": look_s,
		"dress": str(rec.get("dress", "loose")).strip_edges(),
		"tier": str(rec.get("tier", "high" if r_idx >= 2 else "low")).strip_edges(),
		"realm": r_idx,
		"age": int(age_v),
	})
	return t_q if t_q != null else _resolve_icon("badge_observer_eye")


static func _make_stage_pips(stage_i: int, climax: bool) -> HBoxContainer:
	var pips := HBoxContainer.new()
	pips.name = "StagePips"
	pips.add_theme_constant_override(&"separation", 2)
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	const ROMANS := ["I", "II", "III", "IV"]
	for i in 4:
		var lit: bool = (i + 1) <= stage_i
		var is_climax_pip: bool = climax and (i + 1) == stage_i
		var bg: Color = (
			Illustrated.CINNABAR
			if is_climax_pip
			else (Color("#5E3D1E") if lit else Color("#CBB994"))
		)
		var bd: Color = (
			Color("#F0C86B")
			if is_climax_pip
			else (Illustrated.BRASS if lit else Color(Illustrated.SEPIA, 0.55))
		)
		var pip := PanelContainer.new()
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.custom_minimum_size = Vector2(18.0, 16.0)
		pip.add_theme_stylebox_override(&"panel", _W.sb(bg, bd, 1, 2, 3.0, 0.0))
		var pl := Label.new()
		pl.text = ROMANS[i]
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pl.add_theme_font_size_override(&"font_size", 9)
		pl.add_theme_color_override(&"font_color", Color("#FFF4D4") if lit else Color("#6C5840"))
		pip.add_child(pl)
		pips.add_child(pip)
	return pips


static func _focus_ring() -> StyleBoxTexture:
	return RosewoodTheme.focus_ring(Illustrated.BONE, Illustrated.INK)


func _cap_for(key: String, default_cap: int) -> int:
	var cfg_v: Variant = _data.get("observer_cfg", {})
	if cfg_v is Dictionary:
		var caps_v: Variant = (cfg_v as Dictionary).get("caps", {})
		if caps_v is Dictionary and (caps_v as Dictionary).has(key):
			return maxi(1, int((caps_v as Dictionary).get(key, default_cap)))
	return default_cap


func _presets_cfg() -> Dictionary:
	var cfg_v: Variant = _data.get("observer_cfg", {})
	if cfg_v is Dictionary:
		var pv: Variant = (cfg_v as Dictionary).get("presets", {})
		if pv is Dictionary and not (pv as Dictionary).is_empty():
			return pv as Dictionary
	return DEFAULT_PRESETS


func _default_auto_pause() -> Dictionary:
	var out: Dictionary = Dictionary(DEFAULT_PRESETS["story"]).duplicate(true)
	out["preset"] = "story"
	out["spoiler_safe_duels"] = true
	return out


func _normalize_auto_pause(raw: Dictionary) -> Dictionary:
	var out: Dictionary = _default_auto_pause()
	for k in CANONICAL_TRIGGER_KEYS:
		if raw.has(k):
			out[k] = bool(raw[k])
	if raw.has("spoiler_safe_duels"):
		out["spoiler_safe_duels"] = bool(raw["spoiler_safe_duels"])
	if raw.has("preset"):
		var pr: String = str(raw["preset"]).strip_edges().to_lower()
		if pr in ["quiet", "story", "everything", "custom"]:
			out["preset"] = pr
	else:
		out["preset"] = _detect_preset_name(out)
	return out


func _detect_preset_name(prefs: Dictionary) -> String:
	var presets: Dictionary = _presets_cfg()
	for pname in ["quiet", "story", "everything"]:
		if not presets.has(pname) or not (presets[pname] is Dictionary):
			continue
		var pdict: Dictionary = presets[pname] as Dictionary
		var all_match: bool = true
		for k in CANONICAL_TRIGGER_KEYS:
			if bool(prefs.get(k, false)) != bool(pdict.get(k, false)):
				all_match = false
				break
		if all_match:
			return pname
	return "custom"


func _build_ui() -> void:
	_shell = PanelContainer.new()
	_shell.name = "WatchlistShell"
	_shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shell_sb: StyleBoxFlat = _W.sb(Color("#2A1A12"), Illustrated.BRASS, 2, 4, 10.0, 8.0, 8, Color(0.03, 0.01, 0.01, 0.6))
	_shell.add_theme_stylebox_override(&"panel", shell_sb)
	add_child(_shell)

	var vbox := VBoxContainer.new()
	vbox.name = "WatchlistLayout"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override(&"separation", 6)
	_shell.add_child(vbox)

	# Header bar
	_header_bar = HBoxContainer.new()
	_header_bar.name = "HeaderBar"
	_header_bar.add_theme_constant_override(&"separation", 6)
	vbox.add_child(_header_bar)

	var header_ic := _W.tex_rect(
		_header_bar, _resolve_icon("badge_watch_star_double"), Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderIcon"
	)
	header_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_title_lbl = Label.new()
	_title_lbl.name = "WatchlistTitle"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.clip_text = true
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_lbl.add_theme_font_size_override(&"font_size", 15)
	_title_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	_header_bar.add_child(_title_lbl)

	_btn_close = Button.new()
	_btn_close.name = "BtnClose"
	_btn_close.text = "×"
	_btn_close.icon = null
	_btn_close.focus_mode = Control.FOCUS_ALL
	_W.style_chrome_btn(_btn_close, Vector2(30, 30))
	_btn_close.add_theme_font_size_override(&"font_size", 18)
	_btn_close.add_theme_color_override(&"font_color", Color("#F6E6BF"))
	_btn_close.add_theme_color_override(&"font_hover_color", Color("#FFF8E1"))
	_btn_close.add_theme_color_override(&"font_focus_color", Color("#FFF8E1"))
	_btn_close.add_theme_color_override(&"font_pressed_color", Illustrated.BRASS)
	_btn_close.add_theme_stylebox_override(&"focus", _focus_ring())
	_btn_close.pressed.connect(func() -> void: hide())
	_header_bar.add_child(_btn_close)

	# Inline header busy status banner (visible strictly when _busy == true)
	_busy_banner = _W.panel(
		vbox,
		_W.sb(Color("#462A16"), Illustrated.BRASS, 1, 3, 8.0, 4.0),
		"BusyHeaderBanner"
	)
	_busy_banner.visible = false
	_busy_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var busy_row := _W.hbox(_busy_banner, 6, "BusyHeaderRow")
	var busy_ic := _W.tex_rect(
		busy_row, _resolve_icon("badge_lock_brass"), Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "BusyIcon"
	)
	busy_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_busy_lbl = Label.new()
	_busy_lbl.name = "BusyHeaderLabel"
	_busy_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_busy_lbl.clip_text = true
	_busy_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_busy_lbl.add_theme_font_size_override(&"font_size", 12)
	_busy_lbl.add_theme_color_override(&"font_color", Color("#FFF0C8"))
	busy_row.add_child(_busy_lbl)

	# 6 HFlow brass tabs
	_tabs_flow = HFlowContainer.new()
	_tabs_flow.name = "TabStrip"
	_tabs_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs_flow.add_theme_constant_override(&"h_separation", 4)
	_tabs_flow.add_theme_constant_override(&"v_separation", 4)
	vbox.add_child(_tabs_flow)

	for tab_spec in [
		[TAB_NPCS, "badge_watch_star_double"],
		[TAB_SECTS, "badge_war_banner"],
		[TAB_ARCS, "seal_thien_dao"],
		[TAB_MEMORIALS, "badge_memorial_tablet"],
		[TAB_ONES, "badge_observer_eye"],
		[TAB_AUTO_PAUSE, "badge_auto_pause_gear"],
	]:
		var tid: String = str(tab_spec[0])
		var b := Button.new()
		b.name = "Tab_" + tid
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0.0, 32.0)
		b.icon = _resolve_icon(str(tab_spec[1]))
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.add_theme_constant_override(&"icon_max_width", 14)
		b.add_theme_constant_override(&"h_separation", 4)
		var captured_tab: String = tid
		b.pressed.connect(
			func() -> void:
				_active_tab = captured_tab
				_update_tab_styles()
				_rebuild_active_tab()
		)
		_tabs_flow.add_child(b)
		_tab_buttons[tid] = b

	# Search row (LineEdit + TextNorm.fold())
	_search_row = HBoxContainer.new()
	_search_row.name = "SearchRow"
	_search_row.add_theme_constant_override(&"separation", 6)
	vbox.add_child(_search_row)

	var search_ic := _W.tex_rect(
		_search_row, _resolve_icon("badge_search_lens"), Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SearchIcon"
	)
	search_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	search_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_search_edit = LineEdit.new()
	_search_edit.name = "SearchInput"
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.custom_minimum_size = Vector2(0.0, 32.0)
	_search_edit.add_theme_stylebox_override(&"focus", _focus_ring())
	_search_edit.text_changed.connect(
		func(new_text: String) -> void:
			_search_query = new_text
			_arcs_page = 1
			_rebuild_active_tab()
	)
	_search_row.add_child(_search_edit)

	_btn_clear_search = Button.new()
	_btn_clear_search.name = "BtnClearSearch"
	_btn_clear_search.focus_mode = Control.FOCUS_ALL
	_btn_clear_search.custom_minimum_size = Vector2(56.0, 32.0)
	_W.style_chrome_btn(_btn_clear_search, Vector2(56.0, 32.0))
	_btn_clear_search.add_theme_stylebox_override(&"focus", _focus_ring())
	_btn_clear_search.pressed.connect(
		func() -> void:
			_search_edit.text = ""
			_search_query = ""
			_arcs_page = 1
			_rebuild_active_tab()
	)
	_search_row.add_child(_btn_clear_search)

	# Parchment body scroll container
	_body_panel = PanelContainer.new()
	_body_panel.name = "ParchmentBody"
	_body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_panel.add_theme_stylebox_override(
		&"panel", Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 3)
	)
	vbox.add_child(_body_panel)

	_body_scroll = ScrollContainer.new()
	_body_scroll.name = "BodyScroll"
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_body_scroll.follow_focus = true
	_W.style_scrollbar(_body_scroll.get_v_scroll_bar())
	_body_panel.add_child(_body_scroll)

	_body_list = VBoxContainer.new()
	_body_list.name = "BodyList"
	_body_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_list.add_theme_constant_override(&"separation", 6)
	_body_scroll.add_child(_body_list)

	# Footer hygiene note
	_footer_lbl = Label.new()
	_footer_lbl.name = "FooterNote"
	_footer_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer_lbl.add_theme_font_size_override(&"font_size", 11)
	_footer_lbl.add_theme_color_override(&"font_color", Color("#C9B794"))
	vbox.add_child(_footer_lbl)

	# Polite AccessKit live region
	var live_host := Control.new()
	live_host.name = "WatchlistLiveHost"
	live_host.clip_contents = true
	live_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shell.add_child(live_host)
	_live_polite = _W.make_live_label(live_host, "WatchlistLivePolite", AccessibilityServer.LIVE_POLITE)

	_update_chrome_labels()


func _on_locale_changed(_new_locale: String) -> void:
	_update_chrome_labels()
	_rebuild_active_tab()


func _update_chrome_labels() -> void:
	_title_lbl.text = _t("ui.observer.watchlist_header", {}, "OBSERVER WATCHLIST & FATE THREADS")
	_btn_close.accessibility_name = _t("ui.common.close", {}, "Close")
	TooltipLayer.set_tip(_btn_close, _t("ui.common.close", {}, "Close"))
	_busy_lbl.text = _t("ui.observer.busy_finishing", {}, "Finishing current season...")
	_search_edit.placeholder_text = _t(
		"ui.observer.search_placeholder", {}, "Filter by name, sect, or place..."
	)
	_btn_clear_search.text = _t("ui.common.clear", {}, "Clear")
	TooltipLayer.set_tip(_btn_clear_search, _t("ui.observer.clear_filter_tip", {}, "Clear search filter"))
	_footer_lbl.text = _t(
		"ui.observer.watchlist_footer",
		{},
		"Watched lives keep their full chronicle without altering fate."
	)

	var npcs_n: int = Array(_data.get("watchlist_npcs", [])).size()
	var sects_n: int = Array(_data.get("watchlist_sects", [])).size()
	var arcs_n: int = Array(_data.get("watchlist_arcs", [])).size()
	var mem_n: int = Array(_data.get("memorials", [])).size()
	var tab_labels := {
		TAB_NPCS: _t(
			"ui.observer.tab_cultivators",
			{"n": npcs_n, "cap": _cap_for("watchlist_npcs", 32)},
			"Cultivators ({n}/{cap})"
		),
		TAB_SECTS: _t(
			"ui.observer.tab_sects",
			{"n": sects_n, "cap": _cap_for("watchlist_sects", 8)},
			"Sects ({n}/{cap})"
		),
		TAB_ARCS: _t(
			"ui.observer.tab_arcs",
			{"n": arcs_n, "cap": _cap_for("watchlist_arcs", 16)},
			"Arcs ({n}/{cap})"
		),
		TAB_MEMORIALS: _t(
			"ui.observer.tab_memorials",
			{"n": mem_n, "cap": _cap_for("memorials", 64)},
			"Memorials ({n}/{cap})"
		),
		TAB_ONES: _t("ui.observer.tab_ones_to_watch", {}, "Ones to Watch"),
		TAB_AUTO_PAUSE: _t("ui.observer.tab_auto_pause", {}, "Auto-Pause"),
	}
	for tid in _tab_buttons:
		var b: Button = _tab_buttons[tid] as Button
		b.text = str(tab_labels.get(tid, tid))
		b.accessibility_name = b.text
		TooltipLayer.set_tip(b, b.text)
	_update_tab_styles()


func _update_tab_styles() -> void:
	for tid in _tab_buttons:
		var b: Button = _tab_buttons[tid] as Button
		var active: bool = (str(tid) == _active_tab)
		_W.style_tab_active(b, active, 8.0, 4.0, false)
		b.add_theme_stylebox_override(&"focus", _focus_ring())
		b.add_theme_font_size_override(&"font_size", 12)


func _matches_search(fields: Array) -> bool:
	var q: String = TextNorm.fold(_search_query).strip_edges()
	if q == "":
		return true
	for f in fields:
		var folded: String = TextNorm.fold(str(f))
		if folded.contains(q):
			return true
	return false


func _register_mutating_button(
	btn: BaseButton, normal_tip: Variant, cap_disabled: bool = false, cap_tip: String = ""
) -> void:
	btn.set_meta(&"_obs_normal_tip", normal_tip)
	btn.set_meta(&"_obs_cap_disabled", cap_disabled)
	if cap_tip != "":
		btn.set_meta(&"_obs_cap_tip", cap_tip)
	_mutating_controls.append(btn)
	_apply_busy_to_button(btn)


func _apply_busy_to_button(btn: BaseButton) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var busy_tip: String = _t("ui.observer.busy_finishing", {}, "Finishing current season...")
	var cap_dis: bool = bool(btn.get_meta(&"_obs_cap_disabled", false))
	btn.disabled = _busy or cap_dis
	if _busy:
		TooltipLayer.set_tip(btn, busy_tip)
	elif cap_dis and btn.has_meta(&"_obs_cap_tip"):
		TooltipLayer.set_tip(btn, btn.get_meta(&"_obs_cap_tip"))
	elif btn.has_meta(&"_obs_normal_tip"):
		TooltipLayer.set_tip(btn, btn.get_meta(&"_obs_normal_tip"))


func _apply_busy_state() -> void:
	if _busy_banner != null:
		_busy_banner.visible = _busy
	if _busy_lbl != null:
		_busy_lbl.text = _t("ui.observer.busy_finishing", {}, "Finishing current season...")
	for btn in _mutating_controls:
		_apply_busy_to_button(btn)


func _make_paper_card(card_name: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = card_name
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override(
		&"panel", _W.sb(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 3, 8.0, 6.0)
	)
	return p


func _make_icon_btn(
	ctl_name: String, icon_id: String, active_rim: bool = false, icon_px: int = 18
) -> Button:
	var b := Button.new()
	b.name = ctl_name
	b.text = ""
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(30.0, 30.0)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if icon_id != "":
		b.icon = _resolve_icon(icon_id)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.add_theme_constant_override(&"icon_max_width", icon_px)
	var bg: Color = Color("#4B2F1D") if active_rim else Color("#2D1C14")
	var border: Color = Illustrated.BRASS if active_rim else Illustrated.BRASS_DIM
	var bw: int = 2 if active_rim else 1
	var norm: StyleBoxFlat = _W.sb(bg, border, bw, 3, 4.0, 3.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#583823") if active_rim else Color("#40281C"), Illustrated.BRASS, bw)
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#1D120C"), Illustrated.BRASS, bw)
	var dis: StyleBoxFlat = _W.sb(Color("#3B3126"), Color(Illustrated.SEPIA, 0.5), 1, 3, 4.0, 3.0)
	_W.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		false,
		{
			"c": Color("#FFF4D4") if active_rim else Illustrated.BONE,
			"h": Color("#FFF5D6"),
			"f": Illustrated.BONE,
			"p": Illustrated.BRASS,
			"hp": Illustrated.BRASS,
			"d": Color("#9E8E72"),
		},
		12
	)
	b.add_theme_stylebox_override(&"focus", _focus_ring())
	return b


func _make_action_btn(ctl_name: String, label: String, icon_id: String = "", min_w: float = 32.0) -> Button:
	var b := Button.new()
	b.name = ctl_name
	b.text = label
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(min_w, 30.0)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if icon_id != "":
		b.icon = _resolve_icon(icon_id)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.add_theme_constant_override(&"icon_max_width", 14)
		b.add_theme_constant_override(&"h_separation", 4)
	var norm: StyleBoxFlat = _W.sb(Color("#2D1C14"), Illustrated.BRASS_DIM, 1, 3, 6.0, 3.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#40281C"), Illustrated.BRASS)
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#1D120C"), Illustrated.BRASS)
	var dis: StyleBoxFlat = _W.sb(Color("#3B3126"), Color(Illustrated.SEPIA, 0.5), 1, 3, 6.0, 3.0)
	_W.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		false,
		{
			"c": Illustrated.BONE,
			"h": Color("#FFF5D6"),
			"f": Illustrated.BONE,
			"p": Illustrated.BRASS,
			"hp": Illustrated.BRASS,
			"d": Color("#9E8E72"),
		},
		12
	)
	b.add_theme_stylebox_override(&"focus", _focus_ring())
	return b


func _make_remove_glyph_btn(ctl_name: String, btn_h: float = 26.0) -> Button:
	var b := Button.new()
	b.name = ctl_name
	b.text = "×"
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(28.0, btn_h)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var norm: StyleBoxFlat = _W.sb(Color("#2D1C14"), Illustrated.BRASS_DIM, 1, 3, 4.0, 1.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#56211A"), Color("#E6C67A"), 1)
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#1D120C"), Illustrated.BRASS, 1)
	var dis: StyleBoxFlat = _W.sb(Color("#3B3126"), Color(Illustrated.SEPIA, 0.5), 1, 3, 4.0, 1.0)
	_W.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		false,
		{
			"c": Color("#F6E6BF"),
			"h": Color("#FFF8E1"),
			"f": Color("#F6E6BF"),
			"p": Illustrated.BRASS,
			"hp": Illustrated.BRASS,
			"d": Color("#9E8E72"),
		},
		15
	)
	b.add_theme_stylebox_override(&"focus", _focus_ring())
	return b


func _make_compact_strip_btn(
	ctl_name: String, label: String, icon_id: String = "", active_rim: bool = false
) -> Button:
	var b := Button.new()
	b.name = ctl_name
	b.text = label
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0.0, 26.0)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if icon_id != "":
		b.icon = _resolve_icon(icon_id)
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.add_theme_constant_override(&"icon_max_width", 13)
		b.add_theme_constant_override(&"h_separation", 4)
	var bg: Color = Color("#4B2F1D") if active_rim else Color("#2D1C14")
	var border: Color = Illustrated.BRASS if active_rim else Illustrated.BRASS_DIM
	var bw: int = 2 if active_rim else 1
	var norm: StyleBoxFlat = _W.sb(bg, border, bw, 3, 7.0, 2.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#583823") if active_rim else Color("#40281C"), Illustrated.BRASS, bw)
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#1D120C"), Illustrated.BRASS, bw)
	var dis: StyleBoxFlat = _W.sb(Color("#3B3126"), Color(Illustrated.SEPIA, 0.5), 1, 3, 7.0, 2.0)
	_W.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		false,
		{
			"c": Color("#FFF4D4") if active_rim else Illustrated.BONE,
			"h": Color("#FFF8E1"),
			"f": Color("#FFF4D4") if active_rim else Illustrated.BONE,
			"p": Illustrated.BRASS,
			"hp": Illustrated.BRASS,
			"d": Color("#9E8E72"),
		},
		11
	)
	b.add_theme_stylebox_override(&"focus", _focus_ring())
	return b


func _rebuild_active_tab() -> void:
	_mutating_controls.clear()
	_W.clear(_body_list)
	_search_row.visible = (_active_tab != TAB_AUTO_PAUSE)
	match _active_tab:
		TAB_NPCS:
			_build_npcs_tab()
		TAB_SECTS:
			_build_sects_tab()
		TAB_ARCS:
			_build_arcs_tab()
		TAB_MEMORIALS:
			_build_memorials_tab()
		TAB_ONES:
			_build_ones_to_watch_tab()
		TAB_AUTO_PAUSE:
			_build_auto_pause_tab()
	_apply_busy_state()
	if visible:
		_clamp_to_viewport_above_toolbar()
		_queue_deferred_fit()


func _add_empty_note(text: String) -> void:
	var lbl := Label.new()
	lbl.name = "EmptyNote"
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override(&"font_size", 13)
	lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
	_body_list.add_child(lbl)


func _build_npcs_tab() -> void:
	var rows: Array = Array(_data.get("watchlist_npcs", []))
	var shown: int = 0
	for raw in rows:
		var rec: Dictionary = raw as Dictionary if raw is Dictionary else {"pid": str(raw), "name": str(raw)}
		var pid: String = str(rec.get("pid", rec.get("id", ""))).strip_edges()
		if pid == "":
			continue
		var nm: String = str(rec.get("name", pid))
		var alive: bool = bool(rec.get("alive", true))
		var r_idx: int = UiSymbols.realm_index_of(rec, -1)
		var realm_txt: String = Loc.en_realm(str(rec.get("realm_label", rec.get("realm", ""))), _loc()).strip_edges()
		var sect_txt: String = str(rec.get("sect_name", rec.get("sect", ""))).strip_edges()
		var place_txt: String = str(rec.get("place_name", rec.get("location_name", ""))).strip_edges()
		var goal_txt: String = ""
		for gk in ["drama_status", "active_drama", "arc_title", "goal_label", "transit_label", "activity", "status"]:
			var gv: Variant = rec.get(gk, null)
			if gv == null:
				continue
			var gs: String = str(gv).strip_edges()
			var gs_low: String = gs.to_lower()
			if gs != "" and gs_low != "null" and gs != "<null>":
				goal_txt = Loc.en_inline_realms(gs, _loc()).strip_edges()
				break
		if not _matches_search([nm, realm_txt, sect_txt, place_txt, goal_txt]):
			continue
		shown += 1
		var star_lv: int = clampi(int(rec.get("star_level", rec.get("star", 2))), 1, 2)
		var card: PanelContainer = _make_paper_card("NpcRow_" + pid)
		_body_list.add_child(card)
		var card_col := VBoxContainer.new()
		card_col.name = "NpcCardCol"
		card_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_col.add_theme_constant_override(&"separation", 5)
		card.add_child(card_col)

		var hbox := _W.hbox(card_col, 8, "RowHBox")

		# 42x42 real realm-framed cultivator portrait
		var p_tex: Texture2D = _resolve_portrait_texture(rec)
		var med: Control = Illustrated.medallion(p_tex, 42.0, not alive, _loc(), r_idx)
		med.name = "NpcPortrait_" + pid
		med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(med)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override(&"separation", 2)
		hbox.add_child(info)

		var title_parts: PackedStringArray = PackedStringArray([nm])
		if bool(rec.get("prior_player", false)):
			title_parts.append(_t("ui.observer.prior_host_tag", {}, "(Prior Host)"))
		var name_lbl := Label.new()
		name_lbl.text = " ".join(title_parts)
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override(&"font_size", 13)
		name_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		info.add_child(name_lbl)

		var sub_parts: PackedStringArray = PackedStringArray()
		if realm_txt != "":
			sub_parts.append(realm_txt)
		if sect_txt != "":
			sub_parts.append(sect_txt)
		if place_txt != "" and TextNorm.fold(place_txt) != TextNorm.fold(sect_txt):
			sub_parts.append(place_txt)
		if not sub_parts.is_empty():
			var sub_lbl := Label.new()
			sub_lbl.text = " · ".join(sub_parts)
			sub_lbl.clip_text = true
			sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sub_lbl.add_theme_font_size_override(&"font_size", 11)
			sub_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
			info.add_child(sub_lbl)

		var clean_goal_txt: String = goal_txt.strip_edges()
		if clean_goal_txt != "":
			var goal_pill := PanelContainer.new()
			goal_pill.name = "GoalBadge_" + pid
			goal_pill.add_theme_stylebox_override(
				&"panel", _W.sb(Color("#352216"), Illustrated.BRASS_DIM, 1, 3, 6.0, 1.0)
			)
			var g_lbl := Label.new()
			g_lbl.text = clean_goal_txt
			g_lbl.custom_minimum_size = Vector2(0.0, 14.0)
			g_lbl.add_theme_font_size_override(&"font_size", 10)
			g_lbl.add_theme_color_override(&"font_color", Color("#F5DFB0"))
			var g_font: Font = g_lbl.get_theme_font(&"font")
			if g_font == null:
				g_font = get_theme_default_font()
			var g_text_w: float = (
				g_font.get_string_size(clean_goal_txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x
				if g_font != null
				else 0.0
			)
			# Never set clip_text=true inside SIZE_SHRINK_BEGIN: Godot collapses Label min-width to 0px (blank 12x16 pill).
			if g_text_w > 300.0:
				goal_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				g_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				g_lbl.clip_text = true
				g_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			else:
				goal_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				g_lbl.clip_text = false
			goal_pill.add_child(g_lbl)
			TooltipLayer.set_tip(goal_pill, clean_goal_txt)
			info.add_child(goal_pill)

		# Clean, legible 1-row action strip: Follow | Inspect | Priority Star | Remove (×)
		var act_row := HBoxContainer.new()
		act_row.name = "RowActions_" + pid
		act_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_row.add_theme_constant_override(&"separation", 5)
		card_col.add_child(act_row)

		var follow_btn: Button = _make_compact_strip_btn(
			"BtnFollow_" + pid,
			_t("ui.observer.follow", {}, "Follow"),
			"badge_observer_eye",
			false
		)
		follow_btn.accessibility_name = _t("ui.observer.follow_tip", {"name": nm}, "Follow {name} on the map")
		follow_btn.pressed.connect(func() -> void: follow_requested.emit(pid))
		TooltipLayer.set_tip(follow_btn, _t("ui.observer.follow_tip", {"name": nm}, "Follow {name} on the map"))
		act_row.add_child(follow_btn)

		var inspect_btn: Button = _make_compact_strip_btn(
			"BtnInspect_" + pid,
			_t("ui.observer.inspect", {}, "Inspect"),
			"badge_biography_scroll",
			false
		)
		inspect_btn.accessibility_name = _t("ui.observer.inspect_tip", {"name": nm}, "Open {name}'s biography")
		inspect_btn.pressed.connect(func() -> void: entity_selected.emit("npc", pid))
		TooltipLayer.set_tip(inspect_btn, _t("ui.observer.inspect_tip", {"name": nm}, "Open {name}'s biography"))
		act_row.add_child(inspect_btn)

		# Star priority toggle (2-star lit brass rim = Auto-Pause, 1-star dim rim = Notify only)
		var star_btn: Button = _make_compact_strip_btn(
			"BtnStar_" + pid,
			_t("ui.observer.star_2", {}, "Pause") if star_lv >= 2 else _t("ui.observer.star_1", {}, "Notify"),
			"badge_watch_star_double" if star_lv >= 2 else "badge_watch_star",
			star_lv >= 2
		)
		star_btn.accessibility_name = (
			_t("ui.observer.star_2_a11y", {"name": nm}, "{name}: Auto-Pause priority (2-star)")
			if star_lv >= 2
			else _t("ui.observer.star_1_a11y", {"name": nm}, "{name}: Notify only (1-star)")
		)
		var next_star: int = 1 if star_lv >= 2 else 2
		star_btn.pressed.connect(
			func() -> void:
				if _busy:
					return
				watch_changed.emit("npc", pid, true, next_star)
		)
		_register_mutating_button(
			star_btn,
			{
				"id": "watch_star_" + pid,
				"title": (
					_t("ui.observer.star_2_title", {}, "2-Star · Auto-Pause")
					if star_lv >= 2
					else _t("ui.observer.star_1_title", {}, "1-Star · Notify Only")
				),
				"summary": (
					_t("ui.observer.star_2_tip", {}, "High priority: pauses fast-forward on triggers. Click to switch to 1-star Notify only.")
					if star_lv >= 2
					else _t("ui.observer.star_1_tip", {}, "Notify only: logged in digest without pausing. Click to upgrade to 2-star Auto-Pause.")
				),
			}
		)
		act_row.add_child(star_btn)

		var act_spacer := Control.new()
		act_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		act_row.add_child(act_spacer)

		var rm_btn: Button = _make_remove_glyph_btn("BtnUnwatch_" + pid, 26.0)
		rm_btn.accessibility_name = _t("ui.observer.unwatch_a11y", {"name": nm}, "Remove {name} from Watchlist")
		rm_btn.pressed.connect(
			func() -> void:
				if _busy:
					return
				watch_changed.emit("npc", pid, false, 0)
		)
		_register_mutating_button(
			rm_btn, _t("ui.observer.unwatch_tip", {"name": nm}, "Stop watching {name}")
		)
		act_row.add_child(rm_btn)

	if shown == 0:
		if rows.is_empty():
			_add_empty_note(
				_t("ui.observer.no_watched_npcs", {}, "No cultivators watched yet. Pick a rising figure below:")
			)
			var starters: Array = Array(_data.get("ones_to_watch", []))
			var added: int = 0
			for sraw in starters:
				if added >= 3:
					break
				if sraw is Dictionary:
					_append_one_to_watch_card(sraw as Dictionary, "StarterCard")
					added += 1
		else:
			_add_empty_note(_t("ui.observer.no_filter_matches", {}, "No watched cultivators match your filter."))


func _build_sects_tab() -> void:
	var rows: Array = Array(_data.get("watchlist_sects", []))
	var shown: int = 0
	for raw in rows:
		var rec: Dictionary = raw as Dictionary if raw is Dictionary else {"id": str(raw), "name": str(raw)}
		var sid: String = str(rec.get("id", rec.get("sect_id", ""))).strip_edges()
		if sid == "":
			continue
		var nm: String = str(rec.get("name", sid))
		var leader: String = str(rec.get("leader_name", ""))
		var status_txt: String = str(rec.get("status", ""))
		if not _matches_search([nm, leader, status_txt]):
			continue
		shown += 1
		var card: PanelContainer = _make_paper_card("SectRow_" + sid)
		_body_list.add_child(card)
		var hbox := _W.hbox(card, 7, "SectRowHBox")

		var sect_socket := PanelContainer.new()
		sect_socket.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sect_socket.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sect_socket.add_theme_stylebox_override(
			&"panel", _W.sb(Color("#24150E"), Illustrated.BRASS_DIM, 1, 4, 2.0, 2.0)
		)
		var sect_med := _W.tex_rect(
			sect_socket,
			_resolve_icon("medallion_sect_politics", "badge_war_banner"),
			Vector2(38, 38),
			TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"SectMedallion"
		)
		sect_med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(sect_socket)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override(&"separation", 2)
		hbox.add_child(info)

		var name_lbl := Label.new()
		name_lbl.text = nm
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override(&"font_size", 13)
		name_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		info.add_child(name_lbl)

		var sub_parts: PackedStringArray = PackedStringArray()
		if leader != "":
			sub_parts.append(leader)
		if status_txt != "":
			sub_parts.append(status_txt)
		if not sub_parts.is_empty():
			var sub_lbl := Label.new()
			sub_lbl.text = " · ".join(sub_parts)
			sub_lbl.clip_text = true
			sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sub_lbl.add_theme_font_size_override(&"font_size", 11)
			sub_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
			info.add_child(sub_lbl)

		var inspect_btn: Button = _make_icon_btn("BtnInspectSect_" + sid, "badge_war_banner", false, 18)
		inspect_btn.accessibility_name = _t("ui.observer.inspect_sect_tip", {"name": nm}, "Open {name} sect window")
		inspect_btn.pressed.connect(func() -> void: entity_selected.emit("sect", sid))
		TooltipLayer.set_tip(inspect_btn, _t("ui.observer.inspect_sect_tip", {"name": nm}, "Open {name} sect window"))
		hbox.add_child(inspect_btn)

		var rm_btn: Button = _make_remove_glyph_btn("BtnUnwatchSect_" + sid, 30.0)
		rm_btn.accessibility_name = _t("ui.observer.unwatch_tip", {"name": nm}, "Stop watching {name}")
		rm_btn.pressed.connect(
			func() -> void:
				if _busy:
					return
				watch_changed.emit("sect", sid, false, 0)
		)
		_register_mutating_button(rm_btn, _t("ui.observer.unwatch_tip", {"name": nm}, "Stop watching {name}"))
		hbox.add_child(rm_btn)

	if shown == 0:
		_add_empty_note(_t("ui.observer.no_watched_sects", {}, "No sects watched yet."))


func _arc_family_label(family_id: String) -> String:
	var fam: String = family_id.strip_edges().to_lower()
	if fam == "":
		return ""
	const _ARC_FAMILY_KEYS := {
		"blood_vendetta": "ui.arcs.family_blood_vendetta",
		"forbidden_bond": "ui.arcs.family_forbidden_bond",
		"relic_scramble": "ui.arcs.family_relic_scramble",
		"mentor_betrayal": "ui.arcs.family_mentor_betrayal",
		"prodigy_rivalry": "ui.arcs.family_prodigy_rivalry",
		"sect_schism": "ui.arcs.family_sect_schism",
		"fallen_sect_revival": "ui.arcs.family_fallen_sect_revival",
		"hermit_inheritance": "ui.arcs.family_hermit_inheritance",
	}
	var fallback: String = str(ARC_FAMILY_FALLBACKS.get(fam, fam.replace("_", " ").capitalize()))
	var key: String = str(_ARC_FAMILY_KEYS.get(fam, ""))
	if key == "":
		return fallback
	return _t(key, {}, fallback)


func _make_paper_link(ctl_name: String, label_txt: String, kind: String, entity_id: String, tip: String) -> LinkButton:
	var lb := LinkButton.new()
	lb.name = ctl_name
	lb.text = label_txt
	lb.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	lb.focus_mode = Control.FOCUS_ALL
	lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lb.custom_minimum_size = Vector2(0.0, 24.0)
	lb.add_theme_font_size_override(&"font_size", 12)
	var col: Color = Color("#5E4316") if kind == "place" else Illustrated.INK
	for cn in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		lb.add_theme_color_override(cn, col)
	lb.add_theme_stylebox_override(&"focus", _focus_ring())
	lb.pressed.connect(func() -> void: entity_selected.emit(kind, entity_id))
	TooltipLayer.set_tip(lb, tip)
	return lb


func _build_arcs_tab() -> void:
	var watched_cap: int = maxi(1, int(_active_arcs_dto.get("watched_cap", _cap_for("watchlist_arcs", 16))))
	var watched_arc_set: Dictionary = {}
	for raw_wa in Array(_data.get("watchlist_arcs", [])):
		if raw_wa is String:
			var wa_id: String = (raw_wa as String).strip_edges()
			if wa_id != "":
				watched_arc_set[wa_id] = true
		elif raw_wa is Dictionary:
			var wa_d: Dictionary = raw_wa as Dictionary
			var wa_id2: String = str(wa_d.get("arc_id", wa_d.get("id", ""))).strip_edges()
			if wa_id2 != "" and bool(wa_d.get("watched", true)):
				watched_arc_set[wa_id2] = true

	var raw_rows: Array = []
	if _active_arcs_dto.has("rows") and _active_arcs_dto["rows"] is Array:
		raw_rows = Array(_active_arcs_dto.get("rows", []))
	else:
		# Backward-compatible fallback when caller only supplies `watchlist_arcs`.
		for raw_wa2 in Array(_data.get("watchlist_arcs", [])):
			if raw_wa2 is Dictionary:
				raw_rows.append(raw_wa2)
			elif raw_wa2 is String:
				var sid_a: String = (raw_wa2 as String).strip_edges()
				if sid_a != "":
					raw_rows.append({"arc_id": sid_a, "title": sid_a, "stage": 1, "max_stage": 4, "watched": true})

	var normalized_rows: Array[Dictionary] = []
	for raw in raw_rows:
		if not (raw is Dictionary):
			continue
		var rec: Dictionary = raw as Dictionary
		var aid: String = str(rec.get("arc_id", rec.get("id", ""))).strip_edges()
		if aid == "":
			continue
		var is_w: bool = bool(rec.get("watched", false)) or watched_arc_set.has(aid)
		if is_w:
			watched_arc_set[aid] = true
		var fam: String = str(rec.get("family", "")).strip_edges().to_lower()
		var fam_lbl: String = str(rec.get("family_label", "")).strip_edges()
		if fam_lbl == "" and fam != "":
			fam_lbl = _arc_family_label(fam)
		var stg: int = clampi(int(rec.get("stage", 1)), 1, 4)
		var max_stg: int = maxi(1, int(rec.get("max_stage", 4)))
		var title_s: String = str(rec.get("title", rec.get("name", ""))).strip_edges()
		if title_s == "":
			title_s = fam_lbl if fam_lbl != "" else aid
		var pl_id: String = str(rec.get("place_id", "")).strip_edges()
		var pl_name: String = str(rec.get("place_name", rec.get("location_name", ""))).strip_edges()
		var beat_s: String = str(rec.get("next_beat_label", "")).strip_edges()
		var headline_s: String = str(rec.get("latest_headline", "")).strip_edges()
		var parts_arr: Array = Array(rec.get("participants", []))
		normalized_rows.append({
			"arc_id": aid,
			"family": fam,
			"family_label": fam_lbl,
			"title": title_s,
			"stage": stg,
			"max_stage": max_stg,
			"climax_imminent": bool(rec.get("climax_imminent", stg == 3)),
			"place_id": pl_id,
			"place_name": pl_name,
			"next_beat_label": beat_s,
			"latest_headline": headline_s,
			"watched": is_w,
			"participants": parts_arr,
		})

	var watched_count: int = maxi(watched_arc_set.size(), int(_active_arcs_dto.get("watched_count", 0)))
	var total_active: int = maxi(normalized_rows.size(), int(_active_arcs_dto.get("total_all", 0)))

	# Compact 2-row filter bar sized safely for 480 px popover width (zero horizontal overflow).
	var scope_flow := HFlowContainer.new()
	scope_flow.name = "ArcScopeFilterRow"
	scope_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scope_flow.add_theme_constant_override(&"h_separation", 4)
	scope_flow.add_theme_constant_override(&"v_separation", 4)
	_body_list.add_child(scope_flow)

	var btn_all := Button.new()
	btn_all.name = "BtnArcScopeAll"
	btn_all.text = _t("ui.arcs.count_fmt", {"count": total_active}, "{count} Active Dramas")
	btn_all.focus_mode = Control.FOCUS_ALL
	btn_all.custom_minimum_size = Vector2(32.0, 32.0)
	_W.style_tab_active(btn_all, not _arc_scope_watched_only, 8.0, 3.0, false)
	btn_all.add_theme_stylebox_override(&"focus", _focus_ring())
	btn_all.add_theme_font_size_override(&"font_size", 11)
	btn_all.pressed.connect(
		func() -> void:
			_arc_scope_watched_only = false
			_arcs_page = 1
			_rebuild_active_tab()
	)
	TooltipLayer.set_tip(btn_all, btn_all.text)
	scope_flow.add_child(btn_all)

	var btn_watched := Button.new()
	btn_watched.name = "BtnArcScopeWatched"
	btn_watched.text = "%s (%d/%d)" % [_t("ui.arcs.unwatch_arc", {}, "Watching Arc"), watched_count, watched_cap]
	btn_watched.focus_mode = Control.FOCUS_ALL
	btn_watched.custom_minimum_size = Vector2(32.0, 32.0)
	_W.style_tab_active(btn_watched, _arc_scope_watched_only, 8.0, 3.0, false)
	btn_watched.add_theme_stylebox_override(&"focus", _focus_ring())
	btn_watched.add_theme_font_size_override(&"font_size", 11)
	btn_watched.pressed.connect(
		func() -> void:
			_arc_scope_watched_only = true
			_arcs_page = 1
			_rebuild_active_tab()
	)
	TooltipLayer.set_tip(btn_watched, btn_watched.text)
	scope_flow.add_child(btn_watched)

	var btn_climax := Button.new()
	btn_climax.name = "BtnArcClimaxOnly"
	btn_climax.text = _t("ui.arcs.filter_climax_only", {}, "Climax Imminent Only")
	btn_climax.focus_mode = Control.FOCUS_ALL
	btn_climax.custom_minimum_size = Vector2(32.0, 32.0)
	_W.style_tab_active(btn_climax, _arc_climax_only, 8.0, 3.0, false)
	btn_climax.add_theme_stylebox_override(&"focus", _focus_ring())
	btn_climax.add_theme_font_size_override(&"font_size", 11)
	btn_climax.pressed.connect(
		func() -> void:
			_arc_climax_only = not _arc_climax_only
			_arcs_page = 1
			_rebuild_active_tab()
	)
	TooltipLayer.set_tip(btn_climax, btn_climax.text)
	scope_flow.add_child(btn_climax)

	var fam_row := HBoxContainer.new()
	fam_row.name = "ArcFamilyFilterRow"
	fam_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fam_row.add_theme_constant_override(&"separation", 6)
	_body_list.add_child(fam_row)

	var fam_opt := OptionButton.new()
	fam_opt.name = "OptArcFamilyFilter"
	fam_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fam_opt.custom_minimum_size = Vector2(0.0, 32.0)
	fam_opt.clip_text = true
	fam_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	fam_opt.focus_mode = Control.FOCUS_ALL
	fam_opt.add_theme_font_size_override(&"font_size", 12)
	fam_opt.add_theme_stylebox_override(&"focus", _focus_ring())
	fam_opt.add_item(_t("ui.arcs.filter_all_families", {}, "All Families"), 0)
	var sel_fam_idx: int = 0
	for fi in ARC_FAMILIES.size():
		var fid: String = ARC_FAMILIES[fi]
		fam_opt.add_item(_arc_family_label(fid), fi + 1)
		if fid == _arc_family_filter:
			sel_fam_idx = fi + 1
	fam_opt.select(sel_fam_idx)
	fam_opt.item_selected.connect(
		func(idx: int) -> void:
			if idx <= 0:
				_arc_family_filter = ""
			elif idx - 1 < ARC_FAMILIES.size():
				_arc_family_filter = ARC_FAMILIES[idx - 1]
			_arcs_page = 1
			_rebuild_active_tab()
	)
	TooltipLayer.set_tip(fam_opt, _t("ui.arcs.filter_all_families", {}, "All Families"))
	fam_row.add_child(fam_opt)

	# Filter & pin Watched Arcs to the top (watched DESC, stage DESC, arc_id ASC).
	var filtered: Array[Dictionary] = []
	for rec in normalized_rows:
		if _arc_scope_watched_only and not bool(rec["watched"]):
			continue
		if _arc_family_filter != "" and str(rec["family"]) != _arc_family_filter:
			continue
		if _arc_climax_only and not bool(rec["climax_imminent"]):
			continue
		var search_fields: Array = [
			rec["title"],
			rec["family_label"],
			rec["family"],
			rec["place_name"],
			rec["next_beat_label"],
			rec["latest_headline"],
		]
		for raw_p in Array(rec["participants"]):
			if raw_p is Dictionary:
				search_fields.append(str((raw_p as Dictionary).get("name", "")))
		if not _matches_search(search_fields):
			continue
		filtered.append(rec)

	filtered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa: int = 1 if bool(a["watched"]) else 0
		var wb: int = 1 if bool(b["watched"]) else 0
		if wa != wb:
			return wa > wb
		var sta: int = int(a["stage"])
		var stb: int = int(b["stage"])
		if sta != stb:
			return sta > stb
		return str(a["arc_id"]) < str(b["arc_id"])
	)

	# Paginate AFTER filtering & sorting all rows so search/filters match the full set without node bloat.
	var total_filtered: int = filtered.size()
	var total_pages: int = maxi(1, int(ceili(float(total_filtered) / float(ARCS_PAGE_SIZE))))
	_arcs_page = clampi(_arcs_page, 1, total_pages)
	var slice_start: int = (_arcs_page - 1) * ARCS_PAGE_SIZE
	var slice_end: int = mini(total_filtered, slice_start + ARCS_PAGE_SIZE)
	var page_rows: Array[Dictionary] = (
		filtered.slice(slice_start, slice_end) if slice_start < total_filtered else []
	)

	var shown: int = 0
	for rec in page_rows:
		shown += 1
		var aid: String = str(rec["arc_id"])
		var fam_slug: String = str(rec["family"])
		var title_s: String = str(rec["title"])
		var fam_lbl: String = str(rec["family_label"])
		var stg_i: int = int(rec["stage"])
		var climax: bool = bool(rec["climax_imminent"])
		var pl_id: String = str(rec["place_id"])
		var pl_name: String = str(rec["place_name"])
		var beat_s: String = str(rec["next_beat_label"])
		var headline_s: String = str(rec["latest_headline"])
		var is_watched: bool = bool(rec["watched"])
		var parts: Array = Array(rec["participants"])

		var card: PanelContainer = _make_paper_card("ArcRow_" + aid)
		_body_list.add_child(card)
		var col := VBoxContainer.new()
		col.name = "ArcCardCol"
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override(&"separation", 4)
		card.add_child(col)

		# Top row: 44x44 painted arc-family thumbnail/medallion + Title + Stage pips & badge
		var head := HBoxContainer.new()
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_theme_constant_override(&"separation", 7)
		col.add_child(head)

		var thumb_frame := PanelContainer.new()
		thumb_frame.name = "ArcThumb_" + aid
		thumb_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		thumb_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb_frame.add_theme_stylebox_override(
			&"panel",
			_W.sb(
				Color("#1D120C"),
				Illustrated.CINNABAR if climax else Illustrated.BRASS,
				2 if climax else 1,
				4,
				2.0,
				2.0
			)
		)
		var fam_art: Texture2D = (
			_load_banner_tex("arc_" + fam_slug) if fam_slug != "" else null
		)
		var thumb_tex: Texture2D = (
			fam_art
			if fam_art != null
			else _resolve_icon("medallion_drama_climax", "seal_thien_dao")
		)
		var thumb_rect := _W.tex_rect(
			thumb_frame,
			thumb_tex,
			Vector2(44, 44),
			TextureRect.STRETCH_KEEP_ASPECT_COVERED if fam_art != null else TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"ArcThumbImg"
		)
		thumb_rect.clip_contents = true
		thumb_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(thumb_frame)

		var head_info := VBoxContainer.new()
		head_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head_info.add_theme_constant_override(&"separation", 3)
		head.add_child(head_info)

		var title_lbl := Label.new()
		title_lbl.text = title_s
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.clip_text = true
		title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_lbl.add_theme_font_size_override(&"font_size", 13)
		title_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		head_info.add_child(title_lbl)

		var stage_row := HFlowContainer.new()
		stage_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stage_row.add_theme_constant_override(&"h_separation", 5)
		stage_row.add_theme_constant_override(&"v_separation", 2)
		head_info.add_child(stage_row)

		stage_row.add_child(_make_stage_pips(stg_i, climax))

		var badge_bg: Color = Illustrated.CINNABAR if climax else Color("#2A1A12")
		var badge_bd: Color = Illustrated.BRASS if climax else Illustrated.BRASS_DIM
		var stg_pill := _W.panel(stage_row, _W.sb(badge_bg, badge_bd, 1, 3, 6.0, 1.0), "ArcStagePill_" + aid)
		stg_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var stg_lbl := Label.new()
		stg_lbl.text = (
			_t("ui.arcs.climax_imminent", {}, "Climax Imminent")
			if climax
			else _t("ui.arcs.stage_badge", {"stage": stg_i}, "Stage {stage}/4")
		)
		stg_lbl.add_theme_font_size_override(&"font_size", 10)
		stg_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
		stg_pill.add_child(stg_lbl)

		# Line 2: Family tag + clickable Place ink-link
		var meta_flow := HFlowContainer.new()
		meta_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_flow.add_theme_constant_override(&"h_separation", 8)
		meta_flow.add_theme_constant_override(&"v_separation", 2)
		col.add_child(meta_flow)

		if fam_lbl != "":
			var fam_lbl_ctl := Label.new()
			fam_lbl_ctl.text = fam_lbl
			fam_lbl_ctl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fam_lbl_ctl.add_theme_font_size_override(&"font_size", 11)
			fam_lbl_ctl.add_theme_color_override(&"font_color", Illustrated.GILT)
			meta_flow.add_child(fam_lbl_ctl)

		if pl_id != "" and pl_name != "":
			var pl_txt: String = _t("ui.arcs.place_fmt", {"place": pl_name}, "At {place}")
			var pl_link: LinkButton = _make_paper_link(
				"ArcPlaceLink_" + aid, pl_txt, "place", pl_id, pl_txt
			)
			meta_flow.add_child(pl_link)
		elif pl_name != "":
			var pl_static := Label.new()
			pl_static.text = _t("ui.arcs.place_fmt", {"place": pl_name}, "At {place}")
			pl_static.add_theme_font_size_override(&"font_size", 11)
			pl_static.add_theme_color_override(&"font_color", Illustrated.GILT)
			meta_flow.add_child(pl_static)

		# Line 3: Clickable Participant ink-links with mini 28x28 framed portraits
		var unwatched_leads: Array = []
		var living_leads_count: int = 0
		if not parts.is_empty():
			var p_flow := HFlowContainer.new()
			p_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			p_flow.add_theme_constant_override(&"h_separation", 8)
			p_flow.add_theme_constant_override(&"v_separation", 3)
			col.add_child(p_flow)
			for raw_p in parts:
				if not (raw_p is Dictionary):
					continue
				var pd: Dictionary = raw_p as Dictionary
				var ppid: String = str(pd.get("id", "")).strip_edges()
				var pnm: String = str(pd.get("name", ppid)).strip_edges()
				var palive: bool = bool(pd.get("alive", true))
				var pwatched: bool = bool(pd.get("watched", false))
				var pr_idx: int = UiSymbols.realm_index_of(pd, -1)
				if ppid != "":
					if palive:
						living_leads_count += 1
						if not pwatched:
							unwatched_leads.append(ppid)
					var lead_chip := HBoxContainer.new()
					lead_chip.add_theme_constant_override(&"separation", 4)
					lead_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					var ptex: Texture2D = _resolve_portrait_texture(pd)
					var pmed: Control = Illustrated.medallion(ptex, 28.0, not palive, _loc(), pr_idx)
					pmed.mouse_filter = Control.MOUSE_FILTER_IGNORE
					lead_chip.add_child(pmed)
					var plink: LinkButton = _make_paper_link(
						"ArcLeadLink_%s_%s" % [aid, ppid],
						pnm,
						"npc",
						ppid,
						_t("ui.observer.inspect_tip", {"name": pnm}, "Open {name}'s biography")
					)
					lead_chip.add_child(plink)
					p_flow.add_child(lead_chip)
				elif pnm != "":
					var red_lbl := Label.new()
					red_lbl.text = pnm
					red_lbl.add_theme_font_size_override(&"font_size", 11)
					red_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
					p_flow.add_child(red_lbl)

		# Line 3b: 1-line Latest Beat narrative headline (ellipsis-trimmed, crisp ink)
		if headline_s != "":
			var hl_lbl := Label.new()
			hl_lbl.name = "ArcHeadline_" + aid
			hl_lbl.text = headline_s
			hl_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hl_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
			hl_lbl.clip_text = true
			hl_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			hl_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
			hl_lbl.add_theme_font_size_override(&"font_size", 11)
			hl_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.84))
			TooltipLayer.set_tip(hl_lbl, headline_s)
			col.add_child(hl_lbl)

		# Line 4: Next beat readout
		if beat_s != "":
			var beat_lbl := Label.new()
			beat_lbl.text = _t("ui.arcs.next_beat_fmt", {"beat": beat_s}, "Next: {beat}")
			beat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			beat_lbl.add_theme_font_size_override(&"font_size", 11)
			beat_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
			col.add_child(beat_lbl)

		# Line 5: Watch Arc + Watch All Leads + Map + Details (>= 32x32 hit areas)
		var act_flow := HFlowContainer.new()
		act_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		act_flow.add_theme_constant_override(&"h_separation", 5)
		act_flow.add_theme_constant_override(&"v_separation", 4)
		col.add_child(act_flow)

		var arc_cap_locked: bool = (not is_watched) and (watched_count >= watched_cap)
		var toggle_btn: Button = _make_action_btn(
			"BtnToggleArc_" + aid,
			_t("ui.arcs.unwatch_arc", {}, "Watching Arc") if is_watched else _t("ui.arcs.watch_arc", {}, "Watch Arc"),
			"badge_watch_star_double" if is_watched else "badge_watch_star",
			92.0
		)
		toggle_btn.custom_minimum_size = Vector2(92.0, 32.0)
		if is_watched:
			_W.style_tab_active(toggle_btn, true, 8.0, 3.0, false)
			toggle_btn.add_theme_stylebox_override(&"focus", _focus_ring())
			toggle_btn.add_theme_font_size_override(&"font_size", 12)
		toggle_btn.accessibility_name = (
			_t("ui.observer.unwatch_tip", {"name": title_s}, "Stop watching {name}")
			if is_watched
			else _t("ui.observer.watch_tip", {"name": title_s}, "Watch {name}")
		)
		var cap_aid: String = aid
		var cap_watched: bool = is_watched
		toggle_btn.pressed.connect(
			func() -> void:
				if _busy or arc_cap_locked:
					return
				watch_changed.emit("arc", cap_aid, not cap_watched, 2 if not cap_watched else 0)
		)
		_register_mutating_button(
			toggle_btn,
			(
				_t("ui.observer.unwatch_tip", {"name": title_s}, "Stop watching {name}")
				if is_watched
				else _t("ui.observer.watch_tip", {"name": title_s}, "Watch {name}")
			),
			arc_cap_locked,
			_t("ui.observer.tab_arcs", {"n": watched_count, "cap": watched_cap}, "Dramas ({n}/{cap})")
		)
		act_flow.add_child(toggle_btn)

		var leads_all_watched: bool = living_leads_count == 0 or unwatched_leads.is_empty()
		var watch_leads_btn: Button = _make_action_btn(
			"BtnWatchLeads_" + aid,
			_t("ui.arcs.watch_all_leads", {}, "Watch All Leads"),
			"badge_observer_eye",
			108.0
		)
		watch_leads_btn.custom_minimum_size = Vector2(108.0, 32.0)
		var cap_leads: Array = unwatched_leads.duplicate()
		watch_leads_btn.pressed.connect(
			func() -> void:
				if _busy or cap_leads.is_empty():
					return
				watch_all_leads_requested.emit(cap_leads)
		)
		_register_mutating_button(
			watch_leads_btn,
			_t("ui.arcs.watch_all_leads", {}, "Watch All Leads"),
			leads_all_watched,
			_t("ui.observer.watching", {}, "Watched")
		)
		act_flow.add_child(watch_leads_btn)

		if pl_id != "":
			var cap_pl_id: String = pl_id
			var loc_tip: String = _t(
				"ui.arcs.locate_place_tip",
				{"place": pl_name if pl_name != "" else pl_id},
				"Locate on map: {place}"
			)
			var locate_btn: Button = _make_action_btn(
				"BtnLocateArc_" + aid,
				_t("ui.god.pick_map", {}, "Map"),
				"win_places",
				56.0
			)
			locate_btn.custom_minimum_size = Vector2(56.0, 32.0)
			locate_btn.accessibility_name = loc_tip
			locate_btn.pressed.connect(func() -> void: entity_selected.emit("place", cap_pl_id))
			TooltipLayer.set_tip(locate_btn, loc_tip)
			act_flow.add_child(locate_btn)

		var inspect_btn: Button = _make_action_btn(
			"BtnInspectArc_" + aid,
			_t("ui.arcs.details", {}, "Details"),
			"badge_biography_scroll",
			68.0
		)
		inspect_btn.custom_minimum_size = Vector2(68.0, 32.0)
		inspect_btn.accessibility_name = title_s
		inspect_btn.pressed.connect(func() -> void: entity_selected.emit("arc", cap_aid))
		TooltipLayer.set_tip(inspect_btn, title_s)
		act_flow.add_child(inspect_btn)

	if total_pages > 1:
		var pager_row := HBoxContainer.new()
		pager_row.name = "ArcsPagerBar"
		pager_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pager_row.add_theme_constant_override(&"separation", 6)
		_body_list.add_child(pager_row)

		var btn_prev: Button = _make_action_btn(
			"BtnArcsPrev", _t("ui.common.prev", {}, "Prev"), "", 64.0
		)
		btn_prev.disabled = _arcs_page <= 1
		btn_prev.pressed.connect(
			func() -> void:
				_arcs_page = maxi(1, _arcs_page - 1)
				_rebuild_active_tab()
				if _body_scroll != null:
					_body_scroll.scroll_vertical = 0
		)
		TooltipLayer.set_tip(btn_prev, _t("ui.common.prev_page", {}, "Previous page"))
		pager_row.add_child(btn_prev)

		var page_lbl := Label.new()
		page_lbl.name = "ArcsPageLabel"
		page_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		page_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		page_lbl.text = _t(
			"ui.arcs.page_short",
			{"page": _arcs_page, "pages": total_pages, "total": total_filtered},
			"Page {page}/{pages} ({total})"
		)
		page_lbl.add_theme_font_size_override(&"font_size", 11)
		page_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
		pager_row.add_child(page_lbl)

		var btn_next: Button = _make_action_btn(
			"BtnArcsNext", _t("ui.common.next", {}, "Next"), "", 64.0
		)
		btn_next.disabled = _arcs_page >= total_pages
		btn_next.pressed.connect(
			func() -> void:
				_arcs_page = mini(total_pages, _arcs_page + 1)
				_rebuild_active_tab()
				if _body_scroll != null:
					_body_scroll.scroll_vertical = 0
		)
		TooltipLayer.set_tip(btn_next, _t("ui.common.next_page", {}, "Next page"))
		pager_row.add_child(btn_next)

	if shown == 0:
		if normalized_rows.is_empty():
			_add_empty_note(
				_t("ui.arcs.empty_none", {}, "No emergent dramas are active across the continent right now.")
			)
		else:
			_add_empty_note(_t("ui.arcs.empty_filtered", {}, "No active dramas match the current filters."))


func _build_memorials_tab() -> void:
	var rows: Array = Array(_data.get("memorials", []))
	var shown: int = 0
	for raw in rows:
		var rec: Dictionary = raw as Dictionary if raw is Dictionary else {"pid": str(raw), "name": str(raw)}
		var pid: String = str(rec.get("pid", rec.get("id", ""))).strip_edges()
		if pid == "":
			continue
		var nm: String = str(rec.get("name", pid))
		var death_y: int = int(rec.get("death_year", 0))
		var cause: String = str(rec.get("death_cause", ""))
		var peak_realm: String = Loc.en_realm(str(rec.get("peak_realm", rec.get("realm_label", ""))), _loc())
		var killer_id: String = str(rec.get("killer_id", ""))
		var killer_name: String = str(rec.get("killer_name", ""))
		if not _matches_search([nm, cause, peak_realm, killer_name]):
			continue
		shown += 1
		var card: PanelContainer = _make_paper_card("MemorialRow_" + pid)
		_body_list.add_child(card)
		var hbox := _W.hbox(card, 7, "MemRowHBox")

		# 48x48 desaturated sepia memorial portrait with corner memorial tablet crest
		var mem_r_idx: int = UiSymbols.realm_index_of(rec, -1)
		var mem_holder := Control.new()
		mem_holder.custom_minimum_size = Vector2(48.0, 48.0)
		mem_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mem_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(mem_holder)

		var mem_med: Control = Illustrated.medallion(_resolve_portrait_texture(rec), 48.0, true, _loc(), mem_r_idx)
		mem_med.name = "MemorialPortrait_" + pid
		mem_med.modulate = Color(0.95, 0.87, 0.76, 0.92)
		mem_med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mem_med.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mem_holder.add_child(mem_med)

		var tablet_ic := TextureRect.new()
		tablet_ic.name = "MemorialTabletIcon"
		tablet_ic.texture = _resolve_icon("badge_memorial_tablet")
		tablet_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tablet_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tablet_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tablet_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tablet_ic.anchor_left = 1.0
		tablet_ic.anchor_top = 1.0
		tablet_ic.anchor_right = 1.0
		tablet_ic.anchor_bottom = 1.0
		tablet_ic.offset_left = -18.0
		tablet_ic.offset_top = -18.0
		tablet_ic.offset_right = 0.0
		tablet_ic.offset_bottom = 0.0
		mem_holder.add_child(tablet_ic)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override(&"separation", 2)
		hbox.add_child(info)

		var head_row := HBoxContainer.new()
		head_row.add_theme_constant_override(&"separation", 6)
		info.add_child(head_row)

		var fallen_lbl := Label.new()
		fallen_lbl.text = (
			_t("ui.observer.fallen_year", {"year": death_y}, "Fallen · Y{year}")
			if death_y > 0
			else _t("ui.observer.fallen", {}, "Fallen")
		)
		fallen_lbl.add_theme_font_size_override(&"font_size", 11)
		fallen_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
		head_row.add_child(fallen_lbl)

		var name_lbl := Label.new()
		name_lbl.text = nm
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override(&"font_size", 13)
		name_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		head_row.add_child(name_lbl)

		var sub_parts: PackedStringArray = PackedStringArray()
		if peak_realm != "":
			sub_parts.append(peak_realm)
		if cause != "":
			sub_parts.append(cause)
		if killer_name != "":
			sub_parts.append(_t("ui.observer.slain_by", {"name": killer_name}, "Slain by {name}"))
		if not sub_parts.is_empty():
			var sub_lbl := Label.new()
			sub_lbl.text = " · ".join(sub_parts)
			sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sub_lbl.add_theme_font_size_override(&"font_size", 11)
			sub_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
			info.add_child(sub_lbl)

		if killer_id != "" and killer_name != "":
			var killer_btn: Button = _make_action_btn(
				"BtnKiller_" + pid, _t("ui.observer.killer", {}, "Slayer"), "", 52.0
			)
			killer_btn.pressed.connect(func() -> void: entity_selected.emit("npc", killer_id))
			TooltipLayer.set_tip(
				killer_btn, _t("ui.observer.inspect_tip", {"name": killer_name}, "Open {name}'s biography")
			)
			hbox.add_child(killer_btn)

		var bio_btn: Button = _make_icon_btn("BtnBio_" + pid, "badge_biography_scroll", false, 18)
		bio_btn.accessibility_name = _t("ui.observer.inspect_tip", {"name": nm}, "Open {name}'s biography")
		bio_btn.pressed.connect(func() -> void: entity_selected.emit("npc", pid))
		TooltipLayer.set_tip(bio_btn, _t("ui.observer.inspect_tip", {"name": nm}, "Open {name}'s biography"))
		hbox.add_child(bio_btn)

		var rm_btn: Button = _make_remove_glyph_btn("BtnRemoveMem_" + pid, 30.0)
		rm_btn.accessibility_name = _t("ui.observer.remove_memorial_tip", {"name": nm}, "Remove {name} from Memorials")
		rm_btn.pressed.connect(
			func() -> void:
				if _busy:
					return
				watch_changed.emit("memorial", pid, false, 0)
		)
		_register_mutating_button(
			rm_btn, _t("ui.observer.remove_memorial_tip", {"name": nm}, "Remove {name} from Memorials")
		)
		hbox.add_child(rm_btn)

	if shown == 0:
		_add_empty_note(
			_t(
				"ui.observer.no_memorials",
				{},
				"No fallen watched cultivators yet. When a watched cultivator passes, their memorial moves here automatically."
			)
		)


func _build_ones_to_watch_tab() -> void:
	# Filter chip bar
	var chips_flow := HFlowContainer.new()
	chips_flow.name = "OnesFilterRow"
	chips_flow.add_theme_constant_override(&"h_separation", 4)
	chips_flow.add_theme_constant_override(&"v_separation", 4)
	_body_list.add_child(chips_flow)

	var rows: Array = Array(_data.get("ones_to_watch", []))
	var cat_counts: Dictionary = {}
	for raw_c in rows:
		if raw_c is Dictionary:
			var ck: String = str((raw_c as Dictionary).get("category", (raw_c as Dictionary).get("tag", "prodigies"))).strip_edges().to_lower()
			cat_counts[ck] = int(cat_counts.get(ck, 0)) + 1

	var chip_specs: Array = [
		["all", "ui.observer.cat_all", "All"],
		["prodigies", "ui.observer.cat_prodigies", "Prodigies"],
		["relics", "ui.observer.cat_relics", "Relics"],
		["successors", "ui.observer.cat_successors", "Successors"],
	]
	if int(cat_counts.get("upsets", 0)) > 0:
		chip_specs.insert(2, ["upsets", "ui.observer.cat_upsets", "Upset Winners"])
	if int(cat_counts.get("arc_leads", 0)) > 0:
		chip_specs.insert(2, ["arc_leads", "ui.observer.cat_arc_leads", "Arc Leads"])

	var valid_cids: Array[String] = []
	for cs in chip_specs:
		valid_cids.append(str(cs[0]))
	if not (_ones_filter in valid_cids):
		_ones_filter = "all"

	for chip_spec in chip_specs:
		var cid: String = str(chip_spec[0])
		var cb := Button.new()
		cb.name = "OnesChip_" + cid
		cb.text = _t(str(chip_spec[1]), {}, str(chip_spec[2]))
		cb.focus_mode = Control.FOCUS_ALL
		cb.custom_minimum_size = Vector2(0.0, 26.0)
		_W.style_tab_active(cb, _ones_filter == cid, 7.0, 2.0, false)
		cb.add_theme_stylebox_override(&"focus", _focus_ring())
		cb.add_theme_font_size_override(&"font_size", 11)
		var cap_cid: String = cid
		cb.pressed.connect(
			func() -> void:
				_ones_filter = cap_cid
				_rebuild_active_tab()
		)
		chips_flow.add_child(cb)

	var intro := Label.new()
	intro.text = _t(
		"ui.observer.ones_preview_note",
		{},
		"Curated notable lives across the continent. Browsing never pins or alters simulation."
	)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override(&"font_size", 11)
	intro.add_theme_color_override(&"font_color", Illustrated.GILT)
	_body_list.add_child(intro)

	var shown: int = 0
	for raw in rows:
		if not (raw is Dictionary):
			continue
		var rec: Dictionary = raw as Dictionary
		var cat: String = str(rec.get("category", rec.get("tag", "prodigies"))).strip_edges().to_lower()
		if _ones_filter != "all" and cat != _ones_filter:
			continue
		var nm: String = str(rec.get("name", rec.get("pid", "")))
		var reason: String = str(rec.get("reason", ""))
		var realm_txt: String = Loc.en_realm(str(rec.get("realm_label", rec.get("realm", ""))), _loc())
		if not _matches_search([nm, reason, realm_txt, cat]):
			continue
		_append_one_to_watch_card(rec, "OnesRow")
		shown += 1

	if shown == 0:
		_add_empty_note(_t("ui.observer.no_ones_to_watch", {}, "No notable cultivators match this filter."))


func _append_one_to_watch_card(rec: Dictionary, prefix: String) -> void:
	var pid: String = str(rec.get("pid", rec.get("id", ""))).strip_edges()
	if pid == "":
		return
	var nm: String = str(rec.get("name", pid))
	var realm_txt: String = Loc.en_realm(str(rec.get("realm_label", rec.get("realm", ""))), _loc())
	var reason: String = str(rec.get("reason", ""))
	var already_watched: bool = bool(rec.get("watched", false))

	var card: PanelContainer = _make_paper_card("%s_%s" % [prefix, pid])
	_body_list.add_child(card)
	var hbox := _W.hbox(card, 7, "OnesCardHBox")

	# 48x48 real realm-framed cultivator portrait
	var ones_r_idx: int = UiSymbols.realm_index_of(rec, -1)
	var ones_med: Control = Illustrated.medallion(_resolve_portrait_texture(rec), 48.0, false, _loc(), ones_r_idx)
	ones_med.name = "OnesPortrait_" + pid
	ones_med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(ones_med)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.add_theme_constant_override(&"separation", 2)
	hbox.add_child(info)

	var head_lbl := Label.new()
	head_lbl.text = ("%s · %s" % [nm, realm_txt]) if realm_txt != "" else nm
	head_lbl.clip_text = true
	head_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head_lbl.add_theme_font_size_override(&"font_size", 13)
	head_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	info.add_child(head_lbl)

	var ones_sect: String = str(rec.get("sect_name", rec.get("sect", ""))).strip_edges()
	var ones_place: String = str(rec.get("place_name", rec.get("location_name", ""))).strip_edges()
	if ones_sect != "" or ones_place != "":
		var loc_p: PackedStringArray = PackedStringArray()
		if ones_sect != "":
			loc_p.append(ones_sect)
		if ones_place != "" and TextNorm.fold(ones_place) != TextNorm.fold(ones_sect):
			loc_p.append(ones_place)
		var loc_lbl := Label.new()
		loc_lbl.text = " · ".join(loc_p)
		loc_lbl.clip_text = true
		loc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		loc_lbl.add_theme_font_size_override(&"font_size", 10)
		loc_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.72))
		info.add_child(loc_lbl)

	if reason != "":
		var reason_lbl := Label.new()
		reason_lbl.text = Loc.en_inline_realms(reason, _loc())
		reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		reason_lbl.add_theme_font_size_override(&"font_size", 11)
		reason_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
		info.add_child(reason_lbl)

	var inspect_btn: Button = _make_icon_btn("BtnOnesInspect_" + pid, "badge_biography_scroll", false, 18)
	inspect_btn.accessibility_name = _t("ui.observer.inspect_tip", {"name": nm}, "Open {name}'s biography")
	inspect_btn.pressed.connect(func() -> void: entity_selected.emit("npc", pid))
	TooltipLayer.set_tip(inspect_btn, _t("ui.observer.inspect_tip", {"name": nm}, "Open {name}'s biography"))
	hbox.add_child(inspect_btn)

	var watch_btn: Button = _make_action_btn(
		"BtnOnesWatch_" + pid,
		_t("ui.observer.watching", {}, "Watched") if already_watched else _t("ui.observer.watch", {}, "Watch"),
		"badge_watch_star_double" if already_watched else "badge_watch_star",
		74.0
	)
	watch_btn.pressed.connect(
		func() -> void:
			if _busy:
				return
			watch_changed.emit("npc", pid, not already_watched, 2 if not already_watched else 0)
	)
	_register_mutating_button(
		watch_btn,
		(
			_t("ui.observer.unwatch_tip", {"name": nm}, "Stop watching {name}")
			if already_watched
			else _t("ui.observer.watch_tip", {"name": nm}, "Add {name} to Watchlist")
		)
	)
	hbox.add_child(watch_btn)


func _build_auto_pause_tab() -> void:
	# Presets row
	var preset_row := HFlowContainer.new()
	preset_row.name = "PresetRow"
	preset_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_row.add_theme_constant_override(&"h_separation", 6)
	preset_row.add_theme_constant_override(&"v_separation", 4)
	_body_list.add_child(preset_row)

	var preset_lbl := Label.new()
	preset_lbl.text = _t("ui.observer.ap_presets", {}, "Presets:")
	preset_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preset_lbl.add_theme_font_size_override(&"font_size", 12)
	preset_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
	preset_row.add_child(preset_lbl)

	var cur_preset: String = str(_auto_pause.get("preset", _detect_preset_name(_auto_pause)))
	for pspec in [
		["quiet", "ui.observer.preset_quiet", "Quiet"],
		["story", "ui.observer.preset_story", "Story (Default)"],
		["everything", "ui.observer.preset_everything", "Everything"],
	]:
		var pid: String = str(pspec[0])
		var pb: Button = _make_action_btn(
			"BtnPreset_" + pid, _t(str(pspec[1]), {}, str(pspec[2])), "", 74.0
		)
		_W.style_tab_active(pb, cur_preset == pid, 8.0, 4.0, false)
		pb.add_theme_stylebox_override(&"focus", _focus_ring())
		var cap_pid: String = pid
		pb.pressed.connect(func() -> void: _apply_preset(cap_pid))
		_register_mutating_button(
			pb, _t("ui.observer.preset_tip", {"name": pb.text}, "Apply the {name} auto-pause preset")
		)
		preset_row.add_child(pb)

	# Spoiler-safe duels checkbox
	var spoiler_cb := CheckBox.new()
	spoiler_cb.name = "CheckSpoilerSafeDuels"
	spoiler_cb.text = _t(
		"ui.observer.spoiler_safe_duels",
		{},
		"Spoiler-Safe Duel Headlines (hide winner and linked deaths until replay or reveal)"
	)
	spoiler_cb.button_pressed = bool(_auto_pause.get("spoiler_safe_duels", true))
	spoiler_cb.focus_mode = Control.FOCUS_ALL
	spoiler_cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spoiler_cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spoiler_cb.add_theme_font_size_override(&"font_size", 12)
	spoiler_cb.add_theme_color_override(&"font_color", Illustrated.INK)
	spoiler_cb.add_theme_color_override(&"font_hover_color", Illustrated.INK)
	spoiler_cb.add_theme_color_override(&"font_pressed_color", Illustrated.INK)
	spoiler_cb.add_theme_color_override(&"font_focus_color", Illustrated.INK)
	spoiler_cb.add_theme_stylebox_override(&"focus", _focus_ring())
	spoiler_cb.toggled.connect(
		func(on: bool) -> void:
			if _busy:
				spoiler_cb.set_pressed_no_signal(bool(_auto_pause.get("spoiler_safe_duels", true)))
				return
			_auto_pause["spoiler_safe_duels"] = on
			auto_pause_changed.emit(_auto_pause.duplicate(true))
	)
	_register_mutating_button(
		spoiler_cb,
		_t(
			"ui.observer.spoiler_safe_tip",
			{},
			"Keep duel outcomes hidden in the Season Pause Banner until you spectate or click Reveal."
		)
	)
	_body_list.add_child(spoiler_cb)

	# 13 Canonical Triggers grouped by scope
	for grp in TRIGGER_GROUPS:
		var g_head := Label.new()
		g_head.text = _t(str(grp["header_key"]), {}, str(grp["header_fallback"]))
		g_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		g_head.add_theme_font_size_override(&"font_size", 11)
		g_head.add_theme_color_override(&"font_color", Illustrated.GILT)
		_body_list.add_child(g_head)

		for tkey in Array(grp["keys"]):
			var tk: String = str(tkey)
			var lpair: Array = Array(TRIGGER_LABELS.get(tk, [tk, tk]))
			var cb := CheckBox.new()
			cb.name = "Trig_" + tk
			cb.text = _t(str(lpair[0]), {}, str(lpair[1]))
			cb.button_pressed = bool(_auto_pause.get(tk, false))
			cb.focus_mode = Control.FOCUS_ALL
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cb.add_theme_font_size_override(&"font_size", 12)
			cb.add_theme_color_override(&"font_color", Illustrated.INK)
			cb.add_theme_color_override(&"font_hover_color", Illustrated.INK)
			cb.add_theme_color_override(&"font_pressed_color", Illustrated.INK)
			cb.add_theme_color_override(&"font_focus_color", Illustrated.INK)
			cb.add_theme_stylebox_override(&"focus", _focus_ring())
			var cap_tk: String = tk
			cb.toggled.connect(
				func(on: bool) -> void:
					if _busy:
						cb.set_pressed_no_signal(bool(_auto_pause.get(cap_tk, false)))
						return
					_auto_pause[cap_tk] = on
					_auto_pause["preset"] = _detect_preset_name(_auto_pause)
					auto_pause_changed.emit(_auto_pause.duplicate(true))
			)
			_register_mutating_button(cb, cb.text)
			_body_list.add_child(cb)

	# Footer quick buttons: Select All / Clear All / Reset Defaults
	var foot_row := HFlowContainer.new()
	foot_row.name = "AutoPauseFooter"
	foot_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot_row.add_theme_constant_override(&"h_separation", 6)
	foot_row.add_theme_constant_override(&"v_separation", 4)
	_body_list.add_child(foot_row)

	var btn_all: Button = _make_action_btn("BtnSelectAll", _t("ui.observer.select_all", {}, "Select All"), "", 82.0)
	btn_all.pressed.connect(func() -> void: _apply_preset("everything"))
	_register_mutating_button(btn_all, _t("ui.observer.select_all_tip", {}, "Enable all 13 auto-pause triggers"))
	foot_row.add_child(btn_all)

	var btn_none: Button = _make_action_btn("BtnClearAll", _t("ui.observer.clear_all", {}, "Clear All"), "", 78.0)
	btn_none.pressed.connect(
		func() -> void:
			if _busy:
				return
			for k in CANONICAL_TRIGGER_KEYS:
				_auto_pause[k] = false
			_auto_pause["preset"] = "custom"
			auto_pause_changed.emit(_auto_pause.duplicate(true))
			_rebuild_active_tab()
	)
	_register_mutating_button(btn_none, _t("ui.observer.clear_all_tip", {}, "Disable all auto-pause triggers"))
	foot_row.add_child(btn_none)

	var btn_reset: Button = _make_action_btn(
		"BtnResetDefaults", _t("ui.observer.reset_defaults", {}, "Reset Defaults"), "", 108.0
	)
	btn_reset.pressed.connect(
		func() -> void:
			if _busy:
				return
			_auto_pause = _default_auto_pause()
			auto_pause_changed.emit(_auto_pause.duplicate(true))
			_rebuild_active_tab()
	)
	_register_mutating_button(
		btn_reset, _t("ui.observer.reset_defaults_tip", {}, "Restore the Story default auto-pause settings")
	)
	foot_row.add_child(btn_reset)


func _apply_preset(preset_name: String) -> void:
	if _busy:
		return
	var presets: Dictionary = _presets_cfg()
	var pdict: Dictionary = Dictionary(presets.get(preset_name, DEFAULT_PRESETS.get(preset_name, {})))
	if pdict.is_empty():
		return
	for k in CANONICAL_TRIGGER_KEYS:
		_auto_pause[k] = bool(pdict.get(k, false))
	_auto_pause["preset"] = preset_name
	auto_pause_changed.emit(_auto_pause.duplicate(true))
	if _live_polite != null:
		_live_polite.text = _t("ui.observer.preset_applied", {"name": preset_name}, "Applied {name} preset.")
	_rebuild_active_tab()
