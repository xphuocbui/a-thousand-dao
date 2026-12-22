class_name SeasonPauseBanner
extends PanelContainer
## Z1a Non-Blocking Coalesced Season Pause Banner and Fast-Forward Recap sheet
## (`design/ux/observer-and-chronicle.md` Surface 4, Story 1.4).
##
## Pure presentation widget — zero direct `GameSession` access (`ADR-0006`).
## Features:
## - Up to 8 priority-grouped pause rows with painted category icons (`badge_cat_*`) + localized category words.
## - `"+N more"` overflow disclosure button with tooltip and inline expandable overflow list.
## - Spoiler-safe duel toggle hiding winner and linked death/succession lines until replay or `[Reveal]`.
## - `[Spectate]` CTA when `replay_id != ""`, plus `[Resume]` and `[Step]` CTAs.
## - *"While you watched..."* top-10 ranked Fast-Forward Recap sheet (`show_recap`).
## - Corridor-centered docking (`dock_to_corridor`) strictly inside `[corridor_left, corridor_right]`,
##   compacting to `<= 240 px` when corridor `< 360 px` and `<= 180 px` when narrow for `0 px` overlap at `1280x720`.
## - Retains last payload after Resume/Dismiss via `get_last_payload()`.

## Emitted when the player clicks `[Resume]`.
signal resume_requested()
## Emitted when the player clicks `[Step]`.
signal step_requested()
## Emitted when the player clicks `[Spectate]` on a buffered duel row (`replay_id != ""`).
signal spectate_requested(replay_id: String)
## Emitted when the player clicks an entity ink-link (`kind` in `npc`, `sect`, `place`, `arc`).
signal entity_clicked(kind: String, entity_id: String)
## Emitted when the player toggles Spoiler-Safe Duel Headlines.
signal spoiler_safe_toggled(enabled: bool)
## Emitted when the player dismisses the banner (staying paused).
signal dismissed()

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

const MAX_BANNER_ROWS: int = 8
const MAX_RECAP_ROWS: int = 10
const EXPANDED_MIN_W: float = 480.0
const EXPANDED_MAX_W: float = 780.0
const EXPANDED_MAX_H: float = 460.0
const EXPANDED_SCROLL_MAX_H: float = 340.0
const ROW_ESTIMATE_H: float = 58.0
const PILL_HEIGHT: float = 36.0
const CORRIDOR_COMPACT_THRESHOLD: float = 360.0
const CORRIDOR_NARROW_THRESHOLD: float = 240.0
const CORRIDOR_CARTOUCHE_FALLBACK_THRESHOLD: float = 210.0

const DUEL_EVENT_TYPES := [
	"tick_duel",
	"tick_duel_kill",
	"duel",
	"forced_duel",
	"coloc_duel",
	"arc_duel",
]

const TRIGGER_CATEGORY_META := {
	"watched_npc_death": ["badge_cat_death", "ui.observer.cat_death", "Death"],
	"watched_npc_duel": ["badge_cat_duel", "ui.observer.cat_duel", "Duel"],
	"world_realm_ascension_hoa_than_plus": ["badge_cat_realm", "ui.observer.cat_ascension", "Ascension"],
	"watched_sect_war_or_treaty": ["badge_war_banner", "ui.observer.cat_sect_war", "Sect War"],
	"watched_sect_succession_or_rebellion": ["badge_cat_era", "ui.observer.cat_sect_fate", "Sect Fate"],
	"world_catastrophe_or_cycle": ["badge_cat_relic", "ui.observer.cat_world_cycle", "World Cycle"],
	"watched_npc_arc_climax": ["seal_thien_dao", "ui.observer.cat_arc_climax", "Drama Climax"],
	"watched_betrayal": ["badge_cat_bond", "grand_sim_ledger.ap_cat_betrayal", "Betrayal"],
	"watched_milestone": ["badge_cat_realm", "grand_sim_ledger.ap_cat_milestone", "Milestone"],
	"watched_npc_realm_breakthrough": ["badge_cat_realm", "ui.observer.cat_breakthrough", "Breakthrough"],
	"watched_npc_major_bond": ["badge_cat_bond", "ui.observer.cat_bond", "Bond"],
	"watched_arc_stage_advance": ["seal_thien_dao", "ui.observer.cat_arc_stage", "Drama Beat"],
	"world_artifact_forged_or_claimed": ["badge_cat_relic", "ui.observer.cat_relic", "Relic"],
	"world_era_change": ["badge_cat_era", "ui.observer.cat_era", "Era"],
	"era_shift": ["badge_cat_era", "grand_sim_ledger.ap_cat_era_shift", "Era Shift"],
	"great_power_shift": ["medal_rank_1_gold", "grand_sim_ledger.ap_cat_great_power", "Great Power"],
	"run_until_target_reached": ["badge_clock_run_until", "ui.observer.cat_target", "Target"],
}

const TRIGGER_MEDALLION_MAP := {
	"watched_npc_death": "medallion_legend_death",
	"watched_npc_duel": "medallion_battle_clash",
	"world_realm_ascension_hoa_than_plus": "medallion_breakthrough",
	"watched_sect_war_or_treaty": "medallion_battle_clash",
	"watched_sect_succession_or_rebellion": "medallion_sect_politics",
	"world_catastrophe_or_cycle": "medallion_world_happenings",
	"watched_npc_arc_climax": "medallion_drama_climax",
	"watched_npc_realm_breakthrough": "medallion_breakthrough",
	"watched_npc_major_bond": "medallion_realm_power",
	"watched_arc_stage_advance": "medallion_drama_climax",
	"world_artifact_forged_or_claimed": "medallion_relic_spark",
	"world_era_change": "medallion_world_happenings",
	"run_until_target_reached": "medallion_divine_decree",
}

static var _art_cache: Dictionary = {}

var _loc_ref: Loc = null
var _showing: bool = false
var _is_recap: bool = false
var _docked: bool = false
var _user_docked: bool = false
var _spoiler_safe: bool = false
var _overflow_expanded: bool = false
var _revealed_event_ids: Dictionary = {}
var _revealed_replay_ids: Dictionary = {}
var _last_payload: Dictionary = {}
var _attached_recap: Dictionary = {}
var _active_tab: String = "season"
var _last_corridor: Dictionary = {}
var _visible_row_count: int = 0

var _expanded_box: VBoxContainer = null
var _header_icon: TextureRect = null
var _header_title: Label = null
var _header_subtitle: Label = null
var _tab_bar: HBoxContainer = null
var _tab_season_btn: Button = null
var _tab_recap_btn: Button = null
var _spoiler_check: CheckBox = null
var _btn_dock: Button = null
var _btn_close: Button = null
var _rows_scroll: ScrollContainer = null
var _rows_vbox: VBoxContainer = null
var _overflow_box: VBoxContainer = null
var _btn_overflow: Button = null
var _btn_dismiss: Button = null
var _btn_step: Button = null
var _btn_resume: Button = null

var _pill_hbox: HBoxContainer = null
var _pill_expand_btn: Button = null
var _pill_resume_btn: Button = null

var _live_polite: Label = null


func _init() -> void:
	name = "SeasonPauseBanner"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override(
		&"panel",
		_W.sb(Illustrated.PAPER, Illustrated.BRASS, 2, 4, 10.0, 8.0, 8, Color(0.04, 0.02, 0.01, 0.55))
	)
	_build_ui()


## Injects the localization service [param loc] and refreshes the active banner or recap in place.
func setup(loc: Loc) -> void:
	if _loc_ref != null and _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.disconnect(_on_locale_changed)
	_loc_ref = loc
	if _loc_ref != null and not _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.connect(_on_locale_changed)
	if _showing and not _last_payload.is_empty():
		if _is_recap:
			_render_recap(_last_payload)
		else:
			_render_pause_banner(_last_payload)


## Displays the coalesced Season Pause Banner from [param payload] (up to 8 priority-grouped rows,
## `"+N more"` overflow disclosure, spoiler-safe duel option, `[Spectate]`, `[Resume]`, `[Step]`,
## and an optional 2-tab Fast-Forward Recap toggle when `payload["recap"]` is attached).
func show_pause_banner(payload: Dictionary, spoiler_safe: bool = false) -> void:
	_last_payload = payload.duplicate(true)
	_last_payload["_banner_mode"] = "pause"
	var raw_recap: Variant = _last_payload.get("recap", null)
	_attached_recap = (
		(raw_recap as Dictionary).duplicate(true)
		if (raw_recap is Dictionary and not (raw_recap as Dictionary).is_empty())
		else {}
	)
	_active_tab = "season"
	_is_recap = false
	_spoiler_safe = spoiler_safe
	_overflow_expanded = false
	_revealed_event_ids.clear()
	_revealed_replay_ids.clear()
	_user_docked = false
	_showing = true
	visible = true
	_render_pause_banner(_last_payload)
	if not _last_corridor.is_empty():
		dock_to_corridor(
			float(_last_corridor["left"]),
			float(_last_corridor["right"]),
			float(_last_corridor["top_y"]),
			float(_last_corridor["fallback_y"])
		)
	if _live_polite != null:
		_live_polite.text = _header_title.text


## Displays the *"While you watched..."* top-10 ranked Fast-Forward Recap sheet from [param recap].
func show_recap(recap: Dictionary) -> void:
	_last_payload = recap.duplicate(true)
	_last_payload["_banner_mode"] = "recap"
	_attached_recap = {}
	_active_tab = "recap"
	_is_recap = true
	_overflow_expanded = false
	_revealed_event_ids.clear()
	_revealed_replay_ids.clear()
	_user_docked = false
	_showing = true
	visible = true
	_render_recap(_last_payload)
	if not _last_corridor.is_empty():
		dock_to_corridor(
			float(_last_corridor["left"]),
			float(_last_corridor["right"]),
			float(_last_corridor["top_y"]),
			float(_last_corridor["fallback_y"])
		)
	if _live_polite != null:
		_live_polite.text = _header_title.text


## Reveals any spoiler-deferred duel rows and linked outcomes associated with [param replay_id]
## (invoked when [signal FightScreen.spectator_replay_closed] fires).
func reveal_replay_spoilers(replay_id: String) -> void:
	var clean_rid: String = replay_id.strip_edges()
	if clean_rid == "":
		return
	_revealed_replay_ids[clean_rid] = true
	var matched: bool = false
	var rows: Array = Array(_last_payload.get("rows", []))
	for i in rows.size():
		var raw_r: Variant = rows[i]
		if not (raw_r is Dictionary):
			continue
		var rd: Dictionary = raw_r as Dictionary
		if str(rd.get("replay_id", "")).strip_edges() == clean_rid:
			var ev_id: String = str(rd.get("event_id", "row_%d" % (i + 1)))
			_revealed_event_ids[ev_id] = true
			matched = true
	if matched and _showing and not _is_recap and _active_tab == "season":
		_render_pause_banner(_last_payload)


## Positions and sizes the banner strictly inside the open live-map corridor `[corridor_left, corridor_right]`,
## auto-docking into a `36 px` pill (`<= 240 px` when corridor `< 360 px`, `<= 180 px` when narrow, using
## [param fallback_y] when clamped left of the date cartouche) for strictly `0 px` overlap at `1280x720`.
func dock_to_corridor(
	corridor_left: float, corridor_right: float, top_y: float = 78.0, fallback_y: float = 90.0
) -> void:
	var c_left: float = minf(corridor_left, corridor_right)
	var c_right: float = maxf(corridor_left, corridor_right)
	var corridor_w: float = maxf(0.0, c_right - c_left)
	_last_corridor = {
		"left": c_left,
		"right": c_right,
		"top_y": top_y,
		"fallback_y": fallback_y,
	}
	var force_dock: bool = _user_docked or (corridor_w < EXPANDED_MIN_W)
	_docked = force_dock
	_expanded_box.visible = not _docked
	_pill_hbox.visible = _docked
	set_anchors_preset(Control.PRESET_TOP_LEFT)

	if _docked:
		var use_y: float = fallback_y if corridor_w < CORRIDOR_CARTOUCHE_FALLBACK_THRESHOLD else top_y
		var max_pill_w: float = 280.0
		if corridor_w < CORRIDOR_NARROW_THRESHOLD:
			max_pill_w = 180.0
		elif corridor_w < CORRIDOR_COMPACT_THRESHOLD:
			max_pill_w = 240.0
		var pill_w: float = minf(max_pill_w, corridor_w)
		var x_pos: float = c_left + floorf(maxf(0.0, corridor_w - pill_w) * 0.5)
		x_pos = clampf(x_pos, c_left, maxf(c_left, c_right - pill_w))
		_apply_pill_labels(pill_w <= 180.0)
		add_theme_stylebox_override(
			&"panel",
			_W.sb(Color("#2A1A12", 0.96), Illustrated.BRASS, 2, 4, 6.0, 2.0, 5, Color(0.03, 0.01, 0.01, 0.5))
		)
		custom_minimum_size = Vector2(pill_w, PILL_HEIGHT)
		position = Vector2(x_pos, use_y)
		size = Vector2(pill_w, PILL_HEIGHT)
	else:
		var target_w: float = clampf(corridor_w * 0.88, EXPANDED_MIN_W, minf(EXPANDED_MAX_W, corridor_w))
		var x_pos: float = c_left + floorf(maxf(0.0, corridor_w - target_w) * 0.5)
		x_pos = clampf(x_pos, c_left, maxf(c_left, c_right - target_w))
		add_theme_stylebox_override(
			&"panel",
			_W.sb(Illustrated.PAPER, Illustrated.BRASS, 2, 4, 10.0, 8.0, 8, Color(0.04, 0.02, 0.01, 0.55))
		)
		custom_minimum_size = Vector2(target_w, 0.0)
		position = Vector2(x_pos, top_y)
		_update_expanded_scroll_height(top_y)
		var max_h: float = _max_expanded_height(top_y)
		var min_h: float = minf(max_h, maxf(116.0, get_combined_minimum_size().y))
		size = Vector2(target_w, min_h)


## Returns true while the banner or recap sheet is currently displayed.
func is_showing() -> bool:
	return _showing and visible


## Hides the banner while preserving [method get_last_payload] so the digest stays accessible after Resume.
func hide_banner() -> void:
	_showing = false
	visible = false


## Returns a deep copy of the most recently shown Pause Banner or Fast-Forward Recap payload.
func get_last_payload() -> Dictionary:
	return _last_payload.duplicate(true)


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


static func _resolve_actor_portrait(row: Dictionary) -> Texture2D:
	var raw_p: Variant = row.get("portrait", null)
	if raw_p is Texture2D:
		return raw_p as Texture2D
	if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
		var t_dict: Texture2D = PortraitPicker.texture_for(raw_p as Dictionary)
		if t_dict != null:
			return t_dict
	var pid: String = str(row.get("person_id", "")).strip_edges()
	if pid == "":
		return null
	var r_idx: int = UiSymbols.realm_index_of(row, 0)
	var sex_raw: String = str(row.get("sex", row.get("gender", "m"))).strip_edges().to_lower()
	var sex_s: String = "f" if sex_raw in ["f", "female", "nu", "nữ", "woman"] else "m"
	return PortraitPicker.texture_for({
		"id": pid,
		"cast": str(row.get("cast", "")).strip_edges(),
		"sex": sex_s,
		"look": str(row.get("look", "prime")).strip_edges(),
		"dress": str(row.get("dress", "loose")).strip_edges(),
		"tier": "high" if r_idx >= 2 else "low",
		"realm": r_idx,
	})


static func _focus_ring() -> StyleBoxTexture:
	return RosewoodTheme.focus_ring(Illustrated.BONE, Illustrated.INK)


static func _style_wood_btn(btn: Button, accent: bool = false, pad_x: float = 8.0) -> void:
	var bg: Color = Color("#462B19") if accent else Color("#2B1B13")
	var bd: Color = Illustrated.BRASS if accent else Illustrated.BRASS_DIM
	var bw: int = 2 if accent else 1
	var norm: StyleBoxFlat = _W.sb(bg, bd, bw, 3, pad_x, 3.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#563621"), Illustrated.BRASS, bw)
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#1D120C"), Illustrated.BRASS, bw)
	var fg: Color = Color("#FFF4D4") if accent else Illustrated.BONE
	_W.apply_btn_styles(
		btn,
		norm,
		hov,
		prs,
		null,
		false,
		{"c": fg, "h": Color("#FFF8E1"), "f": fg, "p": Illustrated.BRASS, "hp": Illustrated.BRASS},
		12
	)
	btn.add_theme_stylebox_override(&"focus", _focus_ring())
	btn.add_theme_constant_override(&"icon_max_width", 14)
	btn.add_theme_constant_override(&"h_separation", 4)


func _build_ui() -> void:
	var root_stack := VBoxContainer.new()
	root_stack.name = "BannerStack"
	root_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_stack.add_theme_constant_override(&"separation", 0)
	add_child(root_stack)

	# Expanded parchment container
	_expanded_box = VBoxContainer.new()
	_expanded_box.name = "ExpandedBanner"
	_expanded_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_expanded_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_expanded_box.add_theme_constant_override(&"separation", 6)
	root_stack.add_child(_expanded_box)

	# Header bar
	var header := HBoxContainer.new()
	header.name = "BannerHeader"
	header.add_theme_constant_override(&"separation", 6)
	_expanded_box.add_child(header)

	_header_icon = _W.tex_rect(
		header, _resolve_icon("badge_clock_pause"), Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderIcon"
	)
	_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_header_title = Label.new()
	_header_title.name = "HeaderTitle"
	_header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_title.clip_text = true
	_header_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_header_title.add_theme_font_size_override(&"font_size", 14)
	_header_title.add_theme_color_override(&"font_color", Illustrated.INK)
	header.add_child(_header_title)

	_spoiler_check = CheckBox.new()
	_spoiler_check.name = "SpoilerSafeCheck"
	_spoiler_check.focus_mode = Control.FOCUS_ALL
	_spoiler_check.add_theme_font_size_override(&"font_size", 11)
	_spoiler_check.add_theme_color_override(&"font_color", Illustrated.BONE)
	_spoiler_check.add_theme_color_override(&"font_hover_color", Illustrated.BONE)
	_spoiler_check.add_theme_color_override(&"font_pressed_color", Color("#F5E7C4"))
	_spoiler_check.add_theme_color_override(&"font_hover_pressed_color", Color("#F5E7C4"))
	_spoiler_check.add_theme_color_override(&"font_focus_color", Illustrated.BONE)
	_spoiler_check.add_theme_stylebox_override(&"focus", _focus_ring())
	_spoiler_check.toggled.connect(_on_spoiler_safe_toggled)
	header.add_child(_spoiler_check)

	_btn_dock = Button.new()
	_btn_dock.name = "BtnDock"
	_btn_dock.focus_mode = Control.FOCUS_ALL
	_btn_dock.custom_minimum_size = Vector2(56.0, 28.0)
	_style_wood_btn(_btn_dock, false, 6.0)
	_btn_dock.pressed.connect(_on_dock_clicked)
	header.add_child(_btn_dock)

	_btn_close = Button.new()
	_btn_close.name = "BtnDismissX"
	_btn_close.text = ""
	_btn_close.icon = _resolve_icon("badge_verdict_no")
	_btn_close.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_btn_close.focus_mode = Control.FOCUS_ALL
	_btn_close.custom_minimum_size = Vector2(28.0, 28.0)
	_style_wood_btn(_btn_close, false, 4.0)
	_btn_close.add_theme_constant_override(&"icon_max_width", 14)
	_btn_close.pressed.connect(_on_dismiss_pressed)
	header.add_child(_btn_close)

	# Structured Run-Until stop reason subtitle (hidden when empty)
	_header_subtitle = Label.new()
	_header_subtitle.name = "HeaderSubtitle"
	_header_subtitle.visible = false
	_header_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_header_subtitle.add_theme_font_size_override(&"font_size", 12)
	_header_subtitle.add_theme_color_override(&"font_color", Illustrated.GILT)
	_expanded_box.add_child(_header_subtitle)

	# Compact 2-tab segment toggle ([This Season (N)] | [While You Watched (M)]) when recap is attached
	_tab_bar = HBoxContainer.new()
	_tab_bar.name = "BannerSegmentTabs"
	_tab_bar.visible = false
	_tab_bar.add_theme_constant_override(&"separation", 6)
	_expanded_box.add_child(_tab_bar)

	_tab_season_btn = Button.new()
	_tab_season_btn.name = "BtnTabSeason"
	_tab_season_btn.focus_mode = Control.FOCUS_ALL
	_tab_season_btn.custom_minimum_size = Vector2(120.0, 28.0)
	_style_wood_btn(_tab_season_btn, true, 8.0)
	_tab_season_btn.pressed.connect(_on_select_season_tab)
	_tab_bar.add_child(_tab_season_btn)

	_tab_recap_btn = Button.new()
	_tab_recap_btn.name = "BtnTabRecap"
	_tab_recap_btn.focus_mode = Control.FOCUS_ALL
	_tab_recap_btn.custom_minimum_size = Vector2(140.0, 28.0)
	_style_wood_btn(_tab_recap_btn, false, 8.0)
	_tab_recap_btn.pressed.connect(_on_select_recap_tab)
	_tab_bar.add_child(_tab_recap_btn)

	# Separator
	var rule_top := ColorRect.new()
	rule_top.color = Color(Illustrated.SEPIA, 0.55)
	rule_top.custom_minimum_size = Vector2(0.0, 1.0)
	rule_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_expanded_box.add_child(rule_top)

	# Scrollable rows list (max height bounded so banner stays <= 360 px)
	_rows_scroll = ScrollContainer.new()
	_rows_scroll.name = "RowsScroll"
	_rows_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows_scroll.custom_minimum_size = Vector2(0.0, 48.0)
	_rows_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_rows_scroll.follow_focus = true
	_W.style_scrollbar(_rows_scroll.get_v_scroll_bar())
	_expanded_box.add_child(_rows_scroll)

	var scroll_inner := VBoxContainer.new()
	scroll_inner.name = "ScrollInner"
	scroll_inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_inner.add_theme_constant_override(&"separation", 5)
	_rows_scroll.add_child(scroll_inner)

	_rows_vbox = VBoxContainer.new()
	_rows_vbox.name = "RowsList"
	_rows_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_vbox.add_theme_constant_override(&"separation", 5)
	scroll_inner.add_child(_rows_vbox)

	_overflow_box = VBoxContainer.new()
	_overflow_box.name = "OverflowList"
	_overflow_box.visible = false
	_overflow_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overflow_box.add_theme_constant_override(&"separation", 3)
	scroll_inner.add_child(_overflow_box)

	# Footer bar
	var footer := HBoxContainer.new()
	footer.name = "BannerFooter"
	footer.add_theme_constant_override(&"separation", 6)
	_expanded_box.add_child(footer)

	_btn_overflow = Button.new()
	_btn_overflow.name = "BtnOverflow"
	_btn_overflow.visible = false
	_btn_overflow.focus_mode = Control.FOCUS_ALL
	_btn_overflow.custom_minimum_size = Vector2(0.0, 30.0)
	_style_wood_btn(_btn_overflow, false, 8.0)
	_btn_overflow.pressed.connect(_on_overflow_toggled)
	footer.add_child(_btn_overflow)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_btn_dismiss = Button.new()
	_btn_dismiss.name = "BtnDismiss"
	_btn_dismiss.focus_mode = Control.FOCUS_ALL
	_btn_dismiss.custom_minimum_size = Vector2(78.0, 30.0)
	_style_wood_btn(_btn_dismiss, false, 8.0)
	_btn_dismiss.pressed.connect(_on_dismiss_pressed)
	footer.add_child(_btn_dismiss)

	_btn_step = Button.new()
	_btn_step.name = "BtnStep"
	_btn_step.focus_mode = Control.FOCUS_ALL
	_btn_step.custom_minimum_size = Vector2(72.0, 30.0)
	_btn_step.icon = _resolve_icon("badge_clock_step")
	_btn_step.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_style_wood_btn(_btn_step, false, 8.0)
	_btn_step.pressed.connect(func() -> void: step_requested.emit())
	footer.add_child(_btn_step)

	_btn_resume = Button.new()
	_btn_resume.name = "BtnResume"
	_btn_resume.focus_mode = Control.FOCUS_ALL
	_btn_resume.custom_minimum_size = Vector2(88.0, 30.0)
	_btn_resume.icon = _resolve_icon("badge_clock_play")
	_btn_resume.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_style_wood_btn(_btn_resume, true, 10.0)
	_btn_resume.pressed.connect(_on_resume_pressed)
	footer.add_child(_btn_resume)

	# Auto-docked compact 36 px resume pill
	_pill_hbox = HBoxContainer.new()
	_pill_hbox.name = "DockedPill"
	_pill_hbox.visible = false
	_pill_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pill_hbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pill_hbox.add_theme_constant_override(&"separation", 4)
	root_stack.add_child(_pill_hbox)

	_pill_expand_btn = Button.new()
	_pill_expand_btn.name = "BtnPillExpand"
	_pill_expand_btn.focus_mode = Control.FOCUS_ALL
	_pill_expand_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pill_expand_btn.custom_minimum_size = Vector2(76.0, 30.0)
	_pill_expand_btn.clip_text = true
	_pill_expand_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_pill_expand_btn.icon = _resolve_icon("badge_clock_pause")
	_pill_expand_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_style_wood_btn(_pill_expand_btn, false, 6.0)
	_pill_expand_btn.pressed.connect(_on_pill_expand_clicked)
	_pill_hbox.add_child(_pill_expand_btn)

	_pill_resume_btn = Button.new()
	_pill_resume_btn.name = "BtnPillResume"
	_pill_resume_btn.focus_mode = Control.FOCUS_ALL
	_pill_resume_btn.custom_minimum_size = Vector2(36.0, 30.0)
	_pill_resume_btn.icon = _resolve_icon("badge_clock_play")
	_pill_resume_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_style_wood_btn(_pill_resume_btn, true, 5.0)
	_pill_resume_btn.pressed.connect(_on_resume_pressed)
	_pill_hbox.add_child(_pill_resume_btn)

	# Polite AccessKit live region
	var live_host := Control.new()
	live_host.name = "BannerLiveHost"
	live_host.clip_contents = true
	live_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(live_host)
	_live_polite = _W.make_live_label(live_host, "BannerLivePolite", AccessibilityServer.LIVE_POLITE)


func _on_locale_changed(_new_locale: String) -> void:
	if not _showing or _last_payload.is_empty():
		return
	if _is_recap:
		_render_recap(_last_payload)
	else:
		_render_pause_banner(_last_payload)


func _on_select_season_tab() -> void:
	if _active_tab == "season":
		return
	_active_tab = "season"
	_render_pause_banner(_last_payload)


func _on_select_recap_tab() -> void:
	if _active_tab == "recap" or _attached_recap.is_empty():
		return
	_active_tab = "recap"
	_render_pause_banner(_last_payload)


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


func _format_year_season_date(yr: int, season_idx: int) -> String:
	if yr <= 0:
		return ""
	var l: Loc = _loc()
	var loc_code: String = l.active_locale().to_lower() if l != null else "en"
	if season_idx < 0:
		if loc_code.begins_with("vi"):
			return "Năm %d" % yr
		if loc_code.begins_with("zh"):
			return "%d年" % yr
		return _t("ui.observer.year_short", {"year": yr}, "Y{year}")
	var s_name: String = _localized_season_name(season_idx)
	if loc_code.begins_with("vi"):
		return "Năm %d · %s" % [yr, s_name]
	if loc_code.begins_with("zh"):
		return "%d年 · %s" % [yr, s_name]
	return "%s, Y%d" % [s_name, yr]


func _format_banner_date(payload: Dictionary) -> String:
	var date_d: Dictionary = Dictionary(payload.get("date", {})) if payload.get("date", null) is Dictionary else {}
	var yr: int = int(payload.get("year", date_d.get("year", 0)))
	var has_season: bool = payload.has("season") or date_d.has("season") or payload.has("abs_season")
	var sea: int = -1
	if payload.has("season"):
		sea = posmod(int(payload.get("season", 0)), 4)
	elif date_d.has("season"):
		sea = posmod(int(date_d.get("season", 0)), 4)
	elif payload.has("abs_season"):
		var abs_s: int = int(payload.get("abs_season", -1))
		if abs_s >= 0:
			if yr <= 0:
				yr = int(abs_s / 4)
			sea = posmod(abs_s, 4)
	if yr > 0:
		return _format_year_season_date(yr, sea if has_season else -1)
	var raw_lbl: String = str(payload.get("date_label", "")).strip_edges()
	if raw_lbl == "":
		return ""
	var folded: String = TextNorm.fold(raw_lbl)
	if folded.contains("thien nguyen") or folded.contains("nam "):
		var parsed: Dictionary = ObserverClockBar._parse_calendar_date(raw_lbl)
		if not parsed.is_empty():
			return _format_year_season_date(int(parsed["year"]), int(parsed["season"]))
	return raw_lbl


func _format_run_until_reason(payload: Dictionary) -> String:
	var rk: String = str(payload.get("run_until_reason_key", payload.get("reason_key", ""))).strip_edges()
	var raw_rp: Variant = payload.get("run_until_reason_params", payload.get("reason_params", {}))
	var rp: Dictionary = (raw_rp as Dictionary) if raw_rp is Dictionary else {}
	if rk == "" and str(payload.get("reason", "")) == "run_until_cap_reached":
		rk = "ui.observer.run_until_stopped_cap"
		rp = {"seasons": int(payload.get("seasons_elapsed", 40)), "cap": 40}
	if rk == "":
		return ""
	var fallback_map := {
		"ui.observer.run_until_stopped_cap": "Run Until stopped: {seasons}-season safety cap reached.",
		"ui.observer.run_until_stopped_year": "Run Until stopped: reached Year {year}.",
		"ui.observer.run_until_stopped_watched": "Run Until stopped: watched event occurred.",
		"ui.observer.run_until_stopped_arc": "Run Until stopped: drama climax reached.",
		"ui.observer.run_until_stopped_npc": "Run Until stopped: {name} reached a milestone.",
		"ui.observer.run_until_stopped_era": "Run Until stopped: new living era began.",
		"ui.observer.run_until_stopped_target": "Run Until stopped: target reached.",
	}
	var fb: String = str(fallback_map.get(rk, "Run Until stopped."))
	return _t(rk, rp, fb)


func _on_spoiler_safe_toggled(enabled: bool) -> void:
	_spoiler_safe = enabled
	spoiler_safe_toggled.emit(enabled)
	if not _is_recap and not _last_payload.is_empty():
		_render_pause_banner(_last_payload)


func _on_dock_clicked() -> void:
	_user_docked = true
	if not _last_corridor.is_empty():
		dock_to_corridor(
			float(_last_corridor["left"]),
			float(_last_corridor["right"]),
			float(_last_corridor["top_y"]),
			float(_last_corridor["fallback_y"])
		)
	else:
		_docked = true
		_expanded_box.visible = false
		_pill_hbox.visible = true
		_apply_pill_labels(false)


func _max_expanded_height(top_y: float = 78.0) -> float:
	var max_h: float = EXPANDED_MAX_H
	if is_inside_tree():
		var vh: float = get_viewport_rect().size.y
		if vh > 0.0:
			max_h = minf(EXPANDED_MAX_H, maxf(220.0, vh - top_y - 160.0))
	return max_h


func _update_expanded_scroll_height(top_y: float = 78.0) -> void:
	if _rows_scroll == null:
		return
	var max_banner_h: float = _max_expanded_height(top_y)
	var max_scroll_h: float = minf(EXPANDED_SCROLL_MAX_H, maxf(140.0, max_banner_h - 106.0))
	var extra_overflow_h: float = (
		float(_overflow_box.get_child_count() * 24 + 8)
		if (_overflow_expanded and _overflow_box != null and _overflow_box.get_child_count() > 0)
		else 0.0
	)
	var scroll_h: float = 36.0
	if _visible_row_count > 0:
		var actual_rows_h: float = _rows_vbox.get_combined_minimum_size().y if _rows_vbox != null else 0.0
		var desired_h: float
		if _visible_row_count <= 2:
			var fallback_h: float = 48.0 if _visible_row_count == 1 else 94.0
			desired_h = (maxf(actual_rows_h + 6.0, 40.0) if actual_rows_h > 0.0 else fallback_h) + extra_overflow_h
		else:
			desired_h = maxf(actual_rows_h + 6.0, float(_visible_row_count) * ROW_ESTIMATE_H + 8.0) + extra_overflow_h
		scroll_h = clampf(desired_h, 40.0, max_scroll_h)
	_rows_scroll.custom_minimum_size = Vector2(0.0, scroll_h)


func _refresh_expanded_layout_if_open() -> void:
	var top_y: float = float(_last_corridor.get("top_y", position.y if position.y > 0.0 else 78.0))
	_update_expanded_scroll_height(top_y)
	if not _docked and _showing:
		var target_w: float = maxf(EXPANDED_MIN_W, size.x)
		var min_h: float = minf(_max_expanded_height(top_y), maxf(116.0, get_combined_minimum_size().y))
		size = Vector2(target_w, min_h)


func _on_pill_expand_clicked() -> void:
	_user_docked = false
	if not _last_corridor.is_empty():
		var c_w: float = float(_last_corridor["right"]) - float(_last_corridor["left"])
		if c_w >= EXPANDED_MIN_W:
			dock_to_corridor(
				float(_last_corridor["left"]),
				float(_last_corridor["right"]),
				float(_last_corridor["top_y"]),
				float(_last_corridor["fallback_y"])
			)
			return
	_docked = false
	_expanded_box.visible = true
	_pill_hbox.visible = false
	add_theme_stylebox_override(
		&"panel",
		_W.sb(Illustrated.PAPER, Illustrated.BRASS, 2, 4, 10.0, 8.0, 8, Color(0.04, 0.02, 0.01, 0.55))
	)
	_refresh_expanded_layout_if_open()


func _on_overflow_toggled() -> void:
	_overflow_expanded = not _overflow_expanded
	_overflow_box.visible = _overflow_expanded
	_refresh_expanded_layout_if_open()


func _on_dismiss_pressed() -> void:
	hide_banner()
	dismissed.emit()


func _on_resume_pressed() -> void:
	hide_banner()
	resume_requested.emit()


func _category_meta_for(row: Dictionary) -> Array:
	var tkey: String = str(row.get("trigger_key", "")).strip_edges()
	if tkey != "" and TRIGGER_CATEGORY_META.has(tkey):
		return Array(TRIGGER_CATEGORY_META[tkey])
	var cat: String = str(row.get("category", row.get("type", ""))).strip_edges().to_lower()
	match cat:
		"death", "tick_death", "war_death":
			return ["badge_cat_death", "ui.observer.cat_death", "Death"]
		"duel", "combat", "tick_duel", "tick_duel_kill":
			return ["badge_cat_duel", "ui.observer.cat_duel", "Duel"]
		"realm", "ascension", "breakthrough":
			return ["badge_cat_realm", "ui.observer.cat_breakthrough", "Realm"]
		"sect", "war":
			return ["badge_war_banner", "ui.observer.cat_sect_war", "Sect"]
		"relic", "artifact":
			return ["badge_cat_relic", "ui.observer.cat_relic", "Relic"]
		"bond", "tie":
			return ["badge_cat_bond", "ui.observer.cat_bond", "Bond"]
		"travel":
			return ["badge_cat_travel", "ui.observer.cat_travel", "Travel"]
		"tribulation":
			return ["badge_cat_tribulation", "ui.observer.cat_tribulation", "Tribulation"]
		"arc":
			return ["seal_thien_dao", "ui.observer.cat_arc_climax", "Drama"]
		_:
			return ["badge_cat_era", "ui.observer.cat_era", "Chronicle"]


func _medallion_id_for(row: Dictionary) -> String:
	var tkey: String = str(row.get("trigger_key", "")).strip_edges()
	if tkey != "" and TRIGGER_MEDALLION_MAP.has(tkey):
		return str(TRIGGER_MEDALLION_MAP[tkey])
	var cat: String = str(row.get("category", row.get("type", ""))).strip_edges().to_lower()
	match cat:
		"death", "tick_death", "war_death":
			return "medallion_legend_death"
		"duel", "combat", "tick_duel", "tick_duel_kill", "war":
			return "medallion_battle_clash"
		"realm", "ascension", "breakthrough":
			return "medallion_breakthrough"
		"sect":
			return "medallion_sect_politics"
		"relic", "artifact":
			return "medallion_relic_spark"
		"bond", "tie":
			return "medallion_realm_power"
		"arc", "drama":
			return "medallion_drama_climax"
		"auction", "market":
			return "medallion_auction_bell"
		_:
			return "medallion_world_happenings"


static func _is_duel_row(row: Dictionary) -> bool:
	var tkey: String = str(row.get("trigger_key", "")).strip_edges()
	if tkey == "watched_npc_duel":
		return true
	var rtype: String = str(row.get("type", "")).strip_edges()
	return rtype in DUEL_EVENT_TYPES


func _spoiler_safe_headline(row: Dictionary) -> String:
	var explicit: String = str(row.get("spoiler_safe_title", "")).strip_edges()
	if explicit != "":
		return explicit
	var a_name: String = str(row.get("fighter_a_name", row.get("a_name", ""))).strip_edges()
	var b_name: String = str(row.get("fighter_b_name", row.get("b_name", ""))).strip_edges()
	var place: String = str(row.get("place_name", "")).strip_edges()
	if a_name != "" and b_name != "":
		if place != "":
			return _t(
				"ui.observer.duel_clashed_at",
				{"a": a_name, "b": b_name, "place": place},
				"{a} clashed with {b} at {place}"
			)
		return _t("ui.observer.duel_clashed", {"a": a_name, "b": b_name}, "{a} clashed with {b}")
	return _t("ui.observer.duel_outcome_hidden", {}, "Watched duel concluded (outcome hidden)")


func _apply_footer_and_chrome_labels() -> void:
	_spoiler_check.text = _t("ui.observer.spoiler_safe_short", {}, "Spoiler-safe duels")
	_spoiler_check.set_pressed_no_signal(_spoiler_safe)
	TooltipLayer.set_tip(
		_spoiler_check,
		_t(
			"ui.observer.spoiler_safe_tip",
			{},
			"Hide duel winners and linked deaths until you spectate or click Reveal."
		)
	)
	_btn_dock.text = _t("ui.observer.dock", {}, "Dock")
	TooltipLayer.set_tip(_btn_dock, _t("ui.observer.dock_tip", {}, "Compact into a corridor resume pill"))
	_btn_close.accessibility_name = _t("ui.common.dismiss", {}, "Dismiss")
	TooltipLayer.set_tip(_btn_close, _t("ui.observer.dismiss_tip", {}, "Dismiss banner and stay paused"))
	_btn_dismiss.text = _t("ui.observer.dismiss", {}, "Dismiss")
	TooltipLayer.set_tip(_btn_dismiss, _t("ui.observer.dismiss_tip", {}, "Dismiss banner and stay paused"))
	_btn_step.text = _t("ui.observer.step", {}, "Step")
	TooltipLayer.set_tip(_btn_step, _t("ui.observer.step_tip", {}, "Advance by one season and pause"))
	_btn_resume.text = _t("ui.observer.resume", {}, "Resume")
	TooltipLayer.set_tip(_btn_resume, _t("ui.observer.resume_tip", {}, "Resume Observer playback"))


func _apply_pill_labels(ultra_narrow: bool) -> void:
	if _is_recap:
		var count_i: int = Array(_last_payload.get("items", [])).size()
		_pill_expand_btn.text = (
			_t("ui.observer.pill_recap_narrow", {"n": count_i}, "Recap ({n})")
			if ultra_narrow
			else _t("ui.observer.pill_recap", {"n": count_i}, "While You Watched ({n})")
		)
	else:
		var total: int = int(_last_payload.get("total_matches", Array(_last_payload.get("rows", [])).size()))
		if not _attached_recap.is_empty():
			_pill_expand_btn.text = _t("ui.observer.pill_paused_recap", {"n": total}, "Paused ({n}) · Recap")
		else:
			_pill_expand_btn.text = (
				_t("ui.observer.pill_paused_narrow", {"n": total}, "Paused ({n})")
				if ultra_narrow
				else _t("ui.observer.pill_paused", {"n": total}, "Season Paused ({n})")
			)
	_pill_resume_btn.text = "" if ultra_narrow else _t("ui.observer.resume", {}, "Resume")
	TooltipLayer.set_tip(_pill_expand_btn, _t("ui.observer.expand_banner_tip", {}, "Expand full digest"))
	TooltipLayer.set_tip(_pill_resume_btn, _t("ui.observer.resume_tip", {}, "Resume Observer playback"))


func _render_pause_banner(payload: Dictionary) -> void:
	_apply_footer_and_chrome_labels()
	var rows: Array = Array(payload.get("rows", []))
	var total: int = maxi(rows.size(), int(payload.get("total_matches", rows.size())))
	var date_lbl: String = _format_banner_date(payload)
	var ru_subtitle: String = _format_run_until_reason(payload)
	_header_subtitle.text = ru_subtitle
	_header_subtitle.visible = ru_subtitle != ""

	var has_recap_tab: bool = not _attached_recap.is_empty()
	_tab_bar.visible = has_recap_tab
	if has_recap_tab:
		var recap_n: int = Array(_attached_recap.get("items", [])).size()
		_tab_season_btn.text = _t("ui.observer.tab_this_season", {"n": total}, "This Season ({n})")
		_tab_recap_btn.text = _t("ui.observer.tab_while_watched", {"n": recap_n}, "While You Watched ({n})")
		_style_wood_btn(_tab_season_btn, _active_tab == "season", 8.0)
		_style_wood_btn(_tab_recap_btn, _active_tab == "recap", 8.0)
		TooltipLayer.set_tip(_tab_season_btn, _t("ui.observer.tab_this_season_tip", {}, "Show triggers that paused this season."))
		TooltipLayer.set_tip(_tab_recap_btn, _t("ui.observer.tab_while_watched_tip", {}, "Show top events across the fast-forward span."))
	else:
		_active_tab = "season"

	if has_recap_tab and _active_tab == "recap":
		_spoiler_check.visible = false
		_header_icon.texture = _resolve_icon("badge_world_legends")
		var seasons_n: int = int(_attached_recap.get("seasons_elapsed", 0))
		_header_title.text = _t(
			"ui.observer.recap_header", {"n": seasons_n}, "WHILE YOU WATCHED — {n} seasons"
		)
		_render_recap_body(_attached_recap)
		return

	_spoiler_check.visible = true
	_header_icon.texture = _resolve_icon("badge_clock_pause")
	if total == 0 and ru_subtitle != "":
		_header_title.text = (
			_t("ui.observer.run_until_header_date", {"date": date_lbl}, "RUN UNTIL STOPPED — {date}")
			if date_lbl != ""
			else _t("ui.observer.run_until_header_plain", {}, "RUN UNTIL STOPPED")
		)
	else:
		var hdr_key: String = "ui.observer.paused_header_date" if date_lbl != "" else "ui.observer.paused_header"
		var hdr_params: Dictionary = {"date": date_lbl, "n": total} if date_lbl != "" else {"n": total}
		var hdr_fb: String = (
			"SEASON PAUSED — {date} ({n} triggers)" if date_lbl != "" else "SEASON PAUSED ({n} triggers)"
		)
		_header_title.text = _t(hdr_key, hdr_params, hdr_fb)

	_W.clear(_rows_vbox)
	_W.clear(_overflow_box)
	_overflow_box.visible = false

	# Collect duel-linked spoiled event IDs to defer while spoiler_safe is active and unrevealed
	var deferred_child_ids: Dictionary = {}
	if _spoiler_safe:
		for i in rows.size():
			var raw_r: Variant = rows[i]
			if not (raw_r is Dictionary):
				continue
			var rd: Dictionary = raw_r as Dictionary
			var ev_id: String = str(rd.get("event_id", "row_%d" % (i + 1)))
			var rid: String = str(rd.get("replay_id", "")).strip_edges()
			var revealed_now: bool = bool(_revealed_event_ids.get(ev_id, false)) or (
				rid != "" and bool(_revealed_replay_ids.get(rid, false))
			)
			if _is_duel_row(rd) and not revealed_now:
				for cid in Array(rd.get("linked_event_ids", [])):
					deferred_child_ids[str(cid)] = true

	var shown_count: int = 0
	for raw_r in rows:
		if shown_count >= MAX_BANNER_ROWS:
			break
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var ev_id: String = str(r.get("event_id", "row_%d" % (shown_count + 1)))
		if deferred_child_ids.has(ev_id):
			continue
		shown_count += 1
		_append_banner_row(r, ev_id, shown_count)

	if shown_count == 0:
		var empty := Label.new()
		empty.text = ru_subtitle if ru_subtitle != "" else _t("ui.observer.paused_no_rows", {}, "Simulation paused.")
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_size_override(&"font_size", 13)
		empty.add_theme_color_override(&"font_color", Illustrated.GILT)
		_rows_vbox.add_child(empty)
	_visible_row_count = shown_count

	# Overflow "+N more" disclosure
	var ov_titles: Array = Array(payload.get("overflow_titles", []))
	var ov_count: int = maxi(int(payload.get("overflow_count", 0)), ov_titles.size())
	if ov_count > 0:
		_btn_overflow.visible = true
		_btn_overflow.text = _t("ui.observer.plus_n_more", {"n": ov_count}, "+{n} more")
		var tip_lines: Array = []
		for t_item in ov_titles:
			tip_lines.append("- " + str(t_item))
			var ov_lbl := Label.new()
			ov_lbl.text = "- " + str(t_item)
			ov_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ov_lbl.add_theme_font_size_override(&"font_size", 11)
			ov_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
			_overflow_box.add_child(ov_lbl)
		TooltipLayer.set_tip(
			_btn_overflow,
			{
				"id": "pause_banner_overflow",
				"title": _t("ui.observer.overflow_title", {"n": ov_count}, "{n} additional triggers"),
				"summary": _t("ui.observer.overflow_tip", {}, "Click to toggle the remaining triggers from this season."),
				"lines": tip_lines,
			}
		)
	else:
		_btn_overflow.visible = false
	_apply_pill_labels(false)
	_refresh_expanded_layout_if_open()
	_refresh_expanded_layout_if_open.call_deferred()


func _append_banner_row(r: Dictionary, ev_id: String, row_num: int) -> void:
	var meta: Array = _category_meta_for(r)
	var icon_id: String = str(meta[0])
	var med_id: String = _medallion_id_for(r)
	var cat_word: String = _t(str(meta[1]), {}, str(meta[2]))
	var is_duel: bool = _is_duel_row(r)
	var is_death: bool = med_id == "medallion_legend_death"
	var rid_chk: String = str(r.get("replay_id", "")).strip_edges()
	var is_revealed: bool = bool(_revealed_event_ids.get(ev_id, false)) or (
		rid_chk != "" and bool(_revealed_replay_ids.get(rid_chk, false))
	)
	var is_masked: bool = _spoiler_safe and is_duel and not is_revealed

	var card := PanelContainer.new()
	card.name = "PauseRow_%d" % row_num
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		&"panel", _W.sb(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 3, 7.0, 5.0)
	)
	_rows_vbox.add_child(card)

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 3)
	card.add_child(col)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override(&"separation", 7)
	col.add_child(hbox)

	# 36x36 carved-brass category medallion in dark rosewood socket
	var med_socket := PanelContainer.new()
	med_socket.name = "CatMedallionSocket"
	med_socket.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med_socket.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med_socket.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#24150E"), Illustrated.BRASS_DIM, 1, 4, 2.0, 2.0)
	)
	var cat_ic := _W.tex_rect(
		med_socket, _resolve_icon(med_id, icon_id), Vector2(36, 36), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "CatIcon"
	)
	cat_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cat_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(med_socket)

	# Optional 36x36 actor portrait when actor ID is known and row is not spoiler-masked
	var person_id: String = str(r.get("person_id", "")).strip_edges()
	var place_id_row: String = str(r.get("place_id", "")).strip_edges()
	if not is_masked and person_id != "":
		var actor_tex: Texture2D = _resolve_actor_portrait(r)
		if actor_tex != null:
			var r_idx: int = UiSymbols.realm_index_of(r, -1)
			var actor_med: Control = Illustrated.medallion(actor_tex, 36.0, is_death, _loc(), r_idx)
			actor_med.name = "ActorPortrait_%d" % row_num
			actor_med.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hbox.add_child(actor_med)

	# Middle column: localized category chip + clickable headline
	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_col.add_theme_constant_override(&"separation", 1)
	hbox.add_child(text_col)

	var cat_lbl := Label.new()
	cat_lbl.text = cat_word.to_upper()
	cat_lbl.add_theme_font_size_override(&"font_size", 10)
	cat_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
	text_col.add_child(cat_lbl)

	# Headline text (clickable when linked to an entity)
	var headline: String = _spoiler_safe_headline(r) if is_masked else str(r.get("title", "")).strip_edges()
	if headline == "":
		headline = str(r.get("type", ev_id)).replace("_", " ").capitalize()
	var primary_kind: String = ""
	var primary_id: String = ""
	if person_id != "":
		primary_kind = "npc"
		primary_id = person_id
	elif str(r.get("sect_id", "")) != "":
		primary_kind = "sect"
		primary_id = str(r.get("sect_id", ""))
	elif str(r.get("arc_id", "")) != "":
		primary_kind = "arc"
		primary_id = str(r.get("arc_id", ""))
	elif place_id_row != "":
		primary_kind = "place"
		primary_id = place_id_row

	if primary_id != "":
		var link_btn := Button.new()
		link_btn.name = "EntityLink_%d" % row_num
		link_btn.text = headline
		link_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		link_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		link_btn.flat = true
		link_btn.focus_mode = Control.FOCUS_ALL
		link_btn.add_theme_font_size_override(&"font_size", 13)
		link_btn.add_theme_color_override(&"font_color", Illustrated.INK)
		link_btn.add_theme_color_override(&"font_hover_color", Illustrated.GILT)
		link_btn.add_theme_color_override(&"font_focus_color", Illustrated.GILT)
		link_btn.add_theme_stylebox_override(&"focus", _focus_ring())
		var cap_k: String = primary_kind
		var cap_id: String = primary_id
		link_btn.pressed.connect(func() -> void: entity_clicked.emit(cap_k, cap_id))
		TooltipLayer.set_tip(link_btn, headline)
		text_col.add_child(link_btn)
	else:
		var lbl := Label.new()
		lbl.text = headline
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override(&"font_size", 13)
		lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		text_col.add_child(lbl)

	# 1-click [Map] fly-to button when place or actor is known
	var map_kind: String = "place" if place_id_row != "" else ("npc" if (not is_masked and person_id != "") else "")
	var map_id: String = place_id_row if place_id_row != "" else (person_id if (not is_masked and person_id != "") else "")
	if map_kind != "" and map_id != "":
		var map_btn := Button.new()
		map_btn.name = "BtnMap_%d" % row_num
		map_btn.text = _t("ui.god.pick_map", {}, "Map")
		map_btn.focus_mode = Control.FOCUS_ALL
		map_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		map_btn.custom_minimum_size = Vector2(58.0, 28.0)
		map_btn.icon = _resolve_icon("win_places", "badge_observer_eye")
		map_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_style_wood_btn(map_btn, false, 6.0)
		var cap_mk: String = map_kind
		var cap_mid: String = map_id
		map_btn.pressed.connect(func() -> void: entity_clicked.emit(cap_mk, cap_mid))
		TooltipLayer.set_tip(map_btn, _t("ui.observer_pulse.map_fly_tip", {}, "Locate on map"))
		hbox.add_child(map_btn)

	# [Spectate] CTA when replay_id != ""
	var replay_id: String = str(r.get("replay_id", "")).strip_edges()
	if replay_id != "":
		var spec_btn := Button.new()
		spec_btn.name = "BtnSpectate_%d" % row_num
		spec_btn.text = _t("ui.observer.spectate", {}, "Spectate")
		spec_btn.focus_mode = Control.FOCUS_ALL
		spec_btn.custom_minimum_size = Vector2(78.0, 28.0)
		spec_btn.icon = _resolve_icon("badge_cat_duel")
		spec_btn.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_style_wood_btn(spec_btn, true, 6.0)
		var cap_rid: String = replay_id
		spec_btn.pressed.connect(func() -> void: spectate_requested.emit(cap_rid))
		TooltipLayer.set_tip(
			spec_btn, _t("ui.observer.spectate_tip", {}, "Watch deterministic spectator replay without mutating world state.")
		)
		hbox.add_child(spec_btn)

	# [Reveal] CTA when duel is masked by spoiler_safe
	if is_masked:
		var rev_btn := Button.new()
		rev_btn.name = "BtnReveal_%d" % row_num
		rev_btn.text = _t("ui.observer.reveal", {}, "Reveal")
		rev_btn.focus_mode = Control.FOCUS_ALL
		rev_btn.custom_minimum_size = Vector2(62.0, 28.0)
		_style_wood_btn(rev_btn, false, 6.0)
		var cap_eid: String = ev_id
		rev_btn.pressed.connect(
			func() -> void:
				_revealed_event_ids[cap_eid] = true
				_render_pause_banner(_last_payload)
		)
		TooltipLayer.set_tip(
			rev_btn, _t("ui.observer.reveal_tip", {}, "Reveal the winner and any linked death or succession outcomes.")
		)
		hbox.add_child(rev_btn)

		var linked_out: Array = Array(r.get("linked_outcomes", []))
		if not linked_out.is_empty() or not Array(r.get("linked_event_ids", [])).is_empty():
			var defer_lbl := Label.new()
			defer_lbl.text = _t(
				"ui.observer.linked_deferred",
				{"n": maxi(linked_out.size(), Array(r.get("linked_event_ids", [])).size())},
				"({n} linked outcome deferred until replay or Reveal)"
			)
			defer_lbl.add_theme_font_size_override(&"font_size", 11)
			defer_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
			col.add_child(defer_lbl)
	else:
		for raw_lo in Array(r.get("linked_outcomes", [])):
			var lo_lbl := Label.new()
			lo_lbl.text = "  - " + str(raw_lo)
			lo_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lo_lbl.add_theme_font_size_override(&"font_size", 11)
			lo_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
			col.add_child(lo_lbl)


func _render_recap(recap: Dictionary) -> void:
	_apply_footer_and_chrome_labels()
	_spoiler_check.visible = false
	_header_subtitle.visible = false
	_tab_bar.visible = false
	_header_icon.texture = _resolve_icon("badge_world_legends")

	var seasons_n: int = int(recap.get("seasons_elapsed", 0))
	var span_lbl: String = str(recap.get("date_span_label", "")).strip_edges()
	if span_lbl == "":
		var from_s: int = int(recap.get("from_season", -1))
		var to_s: int = int(recap.get("to_season", -1))
		if from_s >= 0 and to_s >= from_s:
			span_lbl = "%s – %s" % [
				_format_year_season_date(int(from_s / 4), posmod(from_s, 4)),
				_format_year_season_date(int(to_s / 4), posmod(to_s, 4)),
			]
	elif TextNorm.fold(span_lbl).contains("thien nguyen"):
		var from_s2: int = int(recap.get("from_season", -1))
		var to_s2: int = int(recap.get("to_season", -1))
		if from_s2 >= 0 and to_s2 >= from_s2:
			span_lbl = "%s – %s" % [
				_format_year_season_date(int(from_s2 / 4), posmod(from_s2, 4)),
				_format_year_season_date(int(to_s2 / 4), posmod(to_s2, 4)),
			]
	if span_lbl != "":
		_header_title.text = _t(
			"ui.observer.recap_header_span",
			{"span": span_lbl, "n": seasons_n},
			"WHILE YOU WATCHED — {span} ({n} seasons)"
		)
	else:
		_header_title.text = _t(
			"ui.observer.recap_header", {"n": seasons_n}, "WHILE YOU WATCHED — {n} seasons"
		)
	_render_recap_body(recap)


func _render_recap_body(recap: Dictionary) -> void:
	_W.clear(_rows_vbox)
	_W.clear(_overflow_box)
	_overflow_box.visible = false
	_btn_overflow.visible = false

	var items: Array = Array(recap.get("items", []))
	var shown: int = 0
	for raw_item in items:
		if shown >= MAX_RECAP_ROWS:
			break
		if not (raw_item is Dictionary):
			continue
		var it: Dictionary = raw_item as Dictionary
		shown += 1
		var row_dict: Dictionary = it.duplicate(true)
		if str(row_dict.get("person_id", "")) == "" and not Array(it.get("people", [])).is_empty():
			row_dict["person_id"] = str(Array(it.get("people", []))[0])
		if str(row_dict.get("sect_id", "")) == "" and not Array(it.get("sects", [])).is_empty():
			row_dict["sect_id"] = str(Array(it.get("sects", []))[0])
		if str(row_dict.get("place_id", "")) == "" and not Array(it.get("places", [])).is_empty():
			row_dict["place_id"] = str(Array(it.get("places", []))[0])
		_append_banner_row(row_dict, str(it.get("id", "recap_%d" % shown)), shown)

	if shown == 0:
		var empty := Label.new()
		empty.text = _t("ui.observer.recap_quiet", {}, "The continent passed quietly during this span.")
		empty.add_theme_font_size_override(&"font_size", 13)
		empty.add_theme_color_override(&"font_color", Illustrated.GILT)
		_rows_vbox.add_child(empty)
	_visible_row_count = shown

	var total_events: int = int(recap.get("total_events", shown))
	if total_events > shown:
		_btn_overflow.visible = true
		_btn_overflow.text = _t("ui.observer.plus_n_more", {"n": total_events - shown}, "+{n} more")
		TooltipLayer.set_tip(
			_btn_overflow,
			_t(
				"ui.observer.recap_more_tip",
				{"n": total_events - shown},
				"{n} additional lesser events occurred during this span."
			)
		)
	_apply_pill_labels(false)
	_refresh_expanded_layout_if_open()
	_refresh_expanded_layout_if_open.call_deferred()
