class_name ObserverWorldPulseDock
extends Control
## Sleek carved-rosewood & brass right-side collapsible Observer dashboard (`width = 340 px` when
## expanded, `52x122 px` vertical brass toggle tab when collapsed).
##
## Surfaces the live continent vitals (`Living`, `Wars`, `Dramas`, `Trade & Auctions`), curated
## `"Stories to Watch"` highlight cards with 1-click `[Map]` / `[Open]` actions, and a filterable
## scrolling `"Live World Feed"` ticker capped at 25 newest rows.
##
## Pure presentation widget — zero direct `GameSession` or `WorldDB` access (`ADR-0006`).
## All tooltips route strictly through [TooltipLayer.set_tip] (`ADR-0005`).

## Emitted when the dock collapses or expands.
signal collapsed_changed(collapsed: bool)
## Emitted when the user requests flying the map camera to [param place_id] / [param tile].
signal fly_to_place_requested(place_id: String, tile: Vector2i)
## Emitted when the user requests inspecting an entity (`"arc"`, `"person"`, `"place"`, `"sect"`, `"event"`).
signal entity_clicked(kind: String, entity_id: String)
## Emitted when the user clicks a Continent Vitals tile to switch to [param mode_id].
signal map_mode_requested(mode_id: String)
## Emitted when the user requests opening a top-level window such as `"world_legends"`.
signal open_window_requested(window_id: String)

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

const DOCK_WIDTH: float = 340.0
const TAB_WIDTH: float = 52.0
const TAB_HEIGHT: float = 122.0
const HEADER_HEIGHT: float = 62.0
const SAFE_TOP_MARGIN: float = 84.0
const SAFE_BOTTOM_MARGIN: float = 16.0
const MAX_FEED_ROWS: int = 25
const MAX_STORY_CARDS_TALL: int = 4
const MAX_STORY_CARDS_MEDIUM: int = 3
const MAX_STORY_CARDS_COMPACT: int = 2

const ARC_FAMILY_KEYS := {
	"blood_vendetta": "ui.arcs.family_blood_vendetta",
	"forbidden_bond": "ui.arcs.family_forbidden_bond",
	"relic_scramble": "ui.arcs.family_relic_scramble",
	"mentor_betrayal": "ui.arcs.family_mentor_betrayal",
	"prodigy_rivalry": "ui.arcs.family_prodigy_rivalry",
	"sect_schism": "ui.arcs.family_sect_schism",
	"fallen_sect_revival": "ui.arcs.family_fallen_sect_revival",
	"hermit_inheritance": "ui.arcs.family_hermit_inheritance",
}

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

const BG_PANEL := Color("#24150E", 0.97)
const BG_TILE := Color("#301D14", 0.96)
const BG_TILE_HOVER := Color("#452A1B", 0.98)
const BG_TILE_PRESS := Color("#1C100A", 0.98)
const BG_CARD := Color("#2D1B12", 0.96)
const BG_CARD_CLIMAX := Color("#3C1F16", 0.97)
const BG_FEED_ROW := Color("#281810", 0.94)
const BG_FEED_HOVER := Color("#3B2418", 0.98)
const BONE_MUTED := Color("#C2B190")
const GOLD_HI := Color("#F6DC8A")
const CRIMSON_HI := Color("#E25444")
const JADE_HI := Color("#5CD29D")

const FILTER_SPECS := [
	{"id": "all", "key": "ui.pulse.filter_all", "fb": "All"},
	{"id": "wars", "key": "ui.pulse.filter_wars", "fb": "Wars"},
	{"id": "dramas", "key": "ui.pulse.filter_dramas", "fb": "Dramas"},
	{"id": "economy", "key": "ui.pulse.filter_economy", "fb": "Economy"},
	{"id": "cast", "key": "ui.pulse.filter_cast", "fb": "Cast"},
	{"id": "divine", "key": "ui.pulse.filter_divine", "fb": "Divine"},
]

var _loc_ref: Loc = null
var _collapsed: bool = false
var _body_dirty: bool = false
var _syncing_geom: bool = false
var _last_story_cap: int = -1
var _connected_vp: Viewport = null
var _active_filter: String = "all"
var _last_dto: Dictionary = {}
var _prev_living_count: int = -1
var _last_living_delta: int = 0
var _last_season_sig: String = ""

var _expanded_panel: PanelContainer = null
var _collapsed_tab: PanelContainer = null
var _expand_btn: Button = null
var _expand_tab_lbl: Label = null
var _expand_alert_pip: PanelContainer = null
var _expand_alert_lbl: Label = null

var _hdr_title_lbl: Label = null
var _hdr_date_lbl: Label = null
var _collapse_btn: Button = null

var _vital_btns: Dictionary = {}  # id -> Button
var _vital_vals: Dictionary = {}  # id -> Label
var _vital_subs: Dictionary = {}  # id -> Label
var _vital_titles: Dictionary = {}  # id -> Label

var _stories_hdr_lbl: Label = null
var _stories_legends_btn: Button = null
var _stories_box: VBoxContainer = null

var _feed_hdr_lbl: Label = null
var _filter_btns: Dictionary = {}  # filter_id -> Button
var _feed_scroll: ScrollContainer = null
var _feed_list: VBoxContainer = null


func _init() -> void:
	name = "ObserverWorldPulseDock"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_build_ui()
	_apply_collapsed_visuals()


func _enter_tree() -> void:
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
		_connected_vp = vp
	_sync_child_geometries()


func _exit_tree() -> void:
	if _connected_vp != null and is_instance_valid(_connected_vp):
		if _connected_vp.size_changed.is_connected(_on_viewport_size_changed):
			_connected_vp.size_changed.disconnect(_on_viewport_size_changed)
	_connected_vp = null
	if _loc_ref != null and _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.disconnect(_on_locale_changed)


func _on_viewport_size_changed() -> void:
	_sync_child_geometries()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_child_geometries()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		if visible:
			_sync_child_geometries()
			if not _collapsed and _body_dirty:
				_body_dirty = false
				_rebuild_stories()
				_rebuild_feed()


## Injects the localization service [param loc] and refreshes all visible labels and tooltips.
func setup(loc: Loc) -> void:
	if _loc_ref != null and _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.disconnect(_on_locale_changed)
	_loc_ref = loc
	if _loc_ref != null and not _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.connect(_on_locale_changed)
	refresh_locale()


## Updates the dashboard from a [method GameQuery.observer_world_pulse] DTO snapshot.
func update_pulse(dto: Dictionary) -> void:
	if dto.is_empty():
		return
	var yr: int = int(dto.get("year", 0))
	var sea: int = int(dto.get("season", 0))
	var sig: String = "%d:%d" % [yr, sea]
	var cur_living: int = int(dto.get("living_count", 0))
	if _prev_living_count < 0:
		_prev_living_count = cur_living
		_last_living_delta = 0
		_last_season_sig = sig
	elif sig != _last_season_sig:
		_last_living_delta = cur_living - _prev_living_count
		_prev_living_count = cur_living
		_last_season_sig = sig
	_last_dto = dto.duplicate(true)
	_refresh_from_dto()


## Collapses or expands the dock. Emits [signal collapsed_changed] when [param emit_sig] is true
## and the collapsed state actually changed.
func set_collapsed(collapsed: bool, emit_sig: bool = true) -> void:
	if _collapsed == collapsed:
		_apply_collapsed_visuals()
		return
	_collapsed = collapsed
	_apply_collapsed_visuals()
	if emit_sig:
		collapsed_changed.emit(_collapsed)


## Returns true when the dock is currently collapsed to its right-edge brass toggle tab.
func is_collapsed() -> bool:
	return _collapsed


## Re-applies localized strings, tooltips, and dynamic content for the active locale.
func refresh_locale() -> void:
	_update_static_chrome()
	_update_filter_styles()
	_refresh_from_dto()
	_sync_child_geometries()


## Returns the active global screen rectangle of the expanded panel or collapsed toggle tab.
func active_panel_rect() -> Rect2:
	if not visible:
		return Rect2()
	var target: Control = _collapsed_tab if _collapsed else _expanded_panel
	if target != null and target.visible:
		return target.get_global_rect()
	return get_global_rect()


## Clears cached session pulse metrics and delta history when switching or resetting sessions.
func reset_session() -> void:
	_last_dto.clear()
	_prev_living_count = -1
	_last_living_delta = 0
	_last_season_sig = ""
	_active_filter = "all"
	_update_filter_styles()
	_refresh_from_dto()


## Selects the active feed category filter (`"all"`, `"wars"`, `"dramas"`, `"economy"`, `"cast"`, `"divine"`).
func set_feed_filter(filter_id: String) -> void:
	var norm: String = filter_id.strip_edges().to_lower()
	if not _filter_btns.has(norm):
		norm = "all"
	if _active_filter == norm:
		return
	_active_filter = norm
	_update_filter_styles()
	_rebuild_feed()


## Returns the currently active Live World Feed filter ID.
func active_feed_filter() -> String:
	return _active_filter


func _on_locale_changed(_new_locale: String) -> void:
	refresh_locale()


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


static func _make_banner_scrim_tex() -> Texture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([
		Color(0.08, 0.04, 0.02, 0.25),
		Color(0.09, 0.05, 0.03, 0.68),
		Color(0.11, 0.06, 0.04, 0.96),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 4
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	return tex


static func _icon(sym_id: String, fallback_id: String = "medallion_world_happenings") -> Texture2D:
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		return t
	if fallback_id != "":
		var fb: Texture2D = UiSymbols.tex(fallback_id)
		if fb != null:
			return fb
	return PlaceholderArt.texture()


static func _focus_ring() -> StyleBoxTexture:
	return RosewoodTheme.focus_ring(Illustrated.BONE, Illustrated.INK)


static func _format_lt_compact(val: float, loc: Loc = null) -> String:
	return preload("res://src/ui/widgets/world_feed_coalescer.gd").format_trade_compact(val, loc)


static func _coerce_tile(raw_tile: Variant) -> Vector2i:
	if raw_tile is Vector2i:
		return raw_tile as Vector2i
	if raw_tile is Vector2:
		var v2: Vector2 = raw_tile as Vector2
		return Vector2i(roundi(v2.x), roundi(v2.y))
	if raw_tile is Array and (raw_tile as Array).size() >= 2:
		var arr: Array = raw_tile as Array
		return Vector2i(int(arr[0]), int(arr[1]))
	return Vector2i.ZERO


static func _style_action_btn(btn: Button, accent: bool = false, pad_x: float = 7.0) -> void:
	var bg: Color = Color("#4A2C1B") if accent else Color("#2C1B12")
	var bd: Color = Illustrated.BRASS if accent else Illustrated.BRASS_DIM
	var bw: int = 1
	var norm: StyleBoxFlat = _W.sb(bg, bd, bw, 3, pad_x, 2.0)
	var hov: StyleBoxFlat = _W.sb_dup(norm, Color("#593722"), GOLD_HI, bw)
	var prs: StyleBoxFlat = _W.sb_dup(norm, Color("#1D110B"), Illustrated.BRASS, bw)
	var fg: Color = Color("#FFF4D4") if accent else Illustrated.BONE
	_W.apply_btn_styles(
		btn,
		norm,
		hov,
		prs,
		null,
		false,
		{"c": fg, "h": Color("#FFF8E4"), "f": fg, "p": GOLD_HI, "hp": GOLD_HI},
		11
	)
	btn.add_theme_stylebox_override(&"focus", _focus_ring())


func _build_ui() -> void:
	# 1. Collapsed right-edge vertical brass toggle tab (52x122 px)
	_collapsed_tab = PanelContainer.new()
	_collapsed_tab.name = "CollapsedPulseTab"
	_collapsed_tab.custom_minimum_size = Vector2(TAB_WIDTH, TAB_HEIGHT)
	_collapsed_tab.mouse_filter = Control.MOUSE_FILTER_STOP
	_collapsed_tab.add_theme_stylebox_override(
		&"panel",
		_W.sb(BG_PANEL, Illustrated.BRASS, 2, 5, 3.0, 6.0, 6, Color(0.03, 0.01, 0.01, 0.62))
	)
	add_child(_collapsed_tab)

	_expand_btn = Button.new()
	_expand_btn.name = "BtnExpandPulse"
	_expand_btn.flat = true
	_expand_btn.focus_mode = Control.FOCUS_ALL
	_expand_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_expand_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_expand_btn.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
	_expand_btn.add_theme_stylebox_override(&"hover", _W.sb(Color("#472C1C", 0.55), GOLD_HI, 1, 4, 0.0, 0.0))
	_expand_btn.add_theme_stylebox_override(&"pressed", _W.sb(Color("#1A0F0A", 0.72), Illustrated.BRASS, 1, 4, 0.0, 0.0))
	_expand_btn.add_theme_stylebox_override(&"focus", _focus_ring())
	_expand_btn.pressed.connect(func(): set_collapsed(false, true))
	_collapsed_tab.add_child(_expand_btn)

	var tab_col := VBoxContainer.new()
	tab_col.name = "CollapsedTabCol"
	tab_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_col.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tab_col.add_theme_constant_override(&"separation", 4)
	_expand_btn.add_child(tab_col)

	var tab_med := TextureRect.new()
	tab_med.name = "CollapsedPulseMedallion"
	tab_med.texture = _icon("medallion_world_happenings")
	tab_med.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tab_med.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tab_med.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tab_med.custom_minimum_size = Vector2(24.0, 24.0)
	tab_med.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tab_med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_col.add_child(tab_med)

	var chev_lbl := Label.new()
	chev_lbl.text = "‹"
	chev_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chev_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chev_lbl.add_theme_font_size_override(&"font_size", 15)
	chev_lbl.add_theme_color_override(&"font_color", GOLD_HI)
	tab_col.add_child(chev_lbl)

	_expand_tab_lbl = Label.new()
	_expand_tab_lbl.name = "CollapsedPulseLabel"
	_expand_tab_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_expand_tab_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_expand_tab_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_expand_tab_lbl.clip_text = true
	_expand_tab_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_expand_tab_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_expand_tab_lbl.add_theme_font_size_override(&"font_size", 10)
	_expand_tab_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	tab_col.add_child(_expand_tab_lbl)

	_expand_alert_pip = PanelContainer.new()
	_expand_alert_pip.name = "CollapsedAlertPip"
	_expand_alert_pip.custom_minimum_size = Vector2(20.0, 16.0)
	_expand_alert_pip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_expand_alert_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_expand_alert_pip.add_theme_stylebox_override(
		&"panel",
		_W.sb(Color("#8E2118", 0.96), Color("#E8C87A"), 1, 8, 5.0, 0.0)
	)
	_expand_alert_pip.visible = false
	tab_col.add_child(_expand_alert_pip)

	_expand_alert_lbl = Label.new()
	_expand_alert_lbl.name = "CollapsedAlertCount"
	_expand_alert_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_expand_alert_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_expand_alert_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_expand_alert_lbl.add_theme_font_size_override(&"font_size", 9)
	_expand_alert_lbl.add_theme_color_override(&"font_color", Color("#FFF7E4"))
	_expand_alert_pip.add_child(_expand_alert_lbl)

	# 2. Expanded carved-rosewood & brass panel (strict 340 px wide)
	_expanded_panel = PanelContainer.new()
	_expanded_panel.name = "ExpandedPulsePanel"
	_expanded_panel.custom_minimum_size = Vector2(DOCK_WIDTH, 240.0)
	_expanded_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_expanded_panel.clip_contents = true
	_expanded_panel.add_theme_stylebox_override(
		&"panel",
		_W.sb(BG_PANEL, Illustrated.BRASS, 2, 5, 2.0, 2.0, 8, Color(0.03, 0.01, 0.01, 0.65))
	)
	add_child(_expanded_panel)

	var main_col := VBoxContainer.new()
	main_col.name = "PulseRootVBox"
	main_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_col.add_theme_constant_override(&"separation", 0)
	_expanded_panel.add_child(main_col)

	# 2a. Framed Header Banner (h = 62 px)
	var hdr_host := PanelContainer.new()
	hdr_host.name = "PulseHeaderBanner"
	hdr_host.custom_minimum_size = Vector2(0.0, HEADER_HEIGHT)
	hdr_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_host.clip_contents = true
	var hdr_sb := StyleBoxFlat.new()
	hdr_sb.bg_color = Color("#1B100A")
	hdr_sb.border_color = Illustrated.BRASS
	hdr_sb.border_width_bottom = 2
	hdr_host.add_theme_stylebox_override(&"panel", hdr_sb)
	main_col.add_child(hdr_host)

	var hdr_art := TextureRect.new()
	hdr_art.name = "PulseBannerArt"
	hdr_art.texture = UiSymbols.banner_tex("observer_chronicle_header")
	hdr_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hdr_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	hdr_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hdr_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hdr_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_host.add_child(hdr_art)

	var hdr_scrim := TextureRect.new()
	hdr_scrim.name = "PulseBannerScrim"
	hdr_scrim.texture = _make_banner_scrim_tex()
	hdr_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hdr_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	hdr_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hdr_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_host.add_child(hdr_scrim)

	var hdr_pad := MarginContainer.new()
	hdr_pad.add_theme_constant_override(&"margin_left", 10)
	hdr_pad.add_theme_constant_override(&"margin_right", 8)
	hdr_pad.add_theme_constant_override(&"margin_top", 6)
	hdr_pad.add_theme_constant_override(&"margin_bottom", 6)
	hdr_host.add_child(hdr_pad)

	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override(&"separation", 8)
	hdr_pad.add_child(hdr_row)

	var hdr_med := TextureRect.new()
	hdr_med.name = "PulseHeaderMedallion"
	hdr_med.texture = _icon("medallion_world_happenings")
	hdr_med.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hdr_med.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hdr_med.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hdr_med.custom_minimum_size = Vector2(28.0, 28.0)
	hdr_med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_row.add_child(hdr_med)

	var hdr_titles := VBoxContainer.new()
	hdr_titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_titles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_titles.add_theme_constant_override(&"separation", 2)
	hdr_row.add_child(hdr_titles)

	_hdr_title_lbl = Label.new()
	_hdr_title_lbl.name = "PulseHeaderTitle"
	_hdr_title_lbl.add_theme_font_size_override(&"font_size", 15)
	_hdr_title_lbl.add_theme_color_override(&"font_color", Color("#FFF4D4"))
	_hdr_title_lbl.add_theme_color_override(&"font_outline_color", Color(0.06, 0.03, 0.01, 0.92))
	_hdr_title_lbl.add_theme_constant_override(&"outline_size", 3)
	_hdr_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_titles.add_child(_hdr_title_lbl)

	var date_chip := PanelContainer.new()
	date_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	date_chip.add_theme_stylebox_override(&"panel", _W.sb(Color("#1A0F09", 0.86), Illustrated.BRASS_DIM, 1, 3, 6.0, 1.0))
	date_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_titles.add_child(date_chip)

	_hdr_date_lbl = Label.new()
	_hdr_date_lbl.name = "PulseDateChip"
	_hdr_date_lbl.add_theme_font_size_override(&"font_size", 11)
	_hdr_date_lbl.add_theme_color_override(&"font_color", GOLD_HI)
	_hdr_date_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	date_chip.add_child(_hdr_date_lbl)

	_collapse_btn = Button.new()
	_collapse_btn.name = "BtnCollapsePulse"
	_collapse_btn.text = "›"
	_collapse_btn.custom_minimum_size = Vector2(28.0, 28.0)
	_collapse_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_collapse_btn.focus_mode = Control.FOCUS_ALL
	_style_action_btn(_collapse_btn, false, 4.0)
	_collapse_btn.add_theme_font_size_override(&"font_size", 16)
	_collapse_btn.pressed.connect(func(): set_collapsed(true, true))
	hdr_row.add_child(_collapse_btn)

	# 2b. Body margin container (Vitals + Stories + Feed)
	var body_pad := MarginContainer.new()
	body_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_pad.add_theme_constant_override(&"margin_left", 8)
	body_pad.add_theme_constant_override(&"margin_right", 8)
	body_pad.add_theme_constant_override(&"margin_top", 8)
	body_pad.add_theme_constant_override(&"margin_bottom", 8)
	main_col.add_child(body_pad)

	var body_col := VBoxContainer.new()
	body_col.name = "PulseBodyVBox"
	body_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_col.add_theme_constant_override(&"separation", 8)
	body_pad.add_child(body_col)

	# Continent Vitals Strip (2x2 clickable carved tiles)
	var vitals_grid := GridContainer.new()
	vitals_grid.name = "ContinentVitalsGrid"
	vitals_grid.columns = 2
	vitals_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vitals_grid.add_theme_constant_override(&"h_separation", 6)
	vitals_grid.add_theme_constant_override(&"v_separation", 6)
	body_col.add_child(vitals_grid)

	var vital_specs := [
		["living", "medallion_realm_power", MapView.MODE_REALM_POWER, "BtnVitalLiving"],
		["wars", "medallion_battle_clash", MapView.MODE_DIPLO_WAR, "BtnVitalWars"],
		["dramas", "medallion_drama_climax", MapView.MODE_HAPPENINGS, "BtnVitalDramas"],
		["trade", "medallion_trade_flow", MapView.MODE_ECONOMY_TRADE, "BtnVitalTrade"],
	]
	for vs in vital_specs:
		var vid: String = str(vs[0])
		var vicon: String = str(vs[1])
		var vmode: String = str(vs[2])
		var vbtn_name: String = str(vs[3])
		var tile_btn := Button.new()
		tile_btn.name = vbtn_name
		tile_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile_btn.custom_minimum_size = Vector2(0.0, 48.0)
		tile_btn.focus_mode = Control.FOCUS_ALL
		var norm_t := _W.sb(BG_TILE, Illustrated.BRASS_DIM, 1, 4, 6.0, 4.0)
		var hov_t := _W.sb_dup(norm_t, BG_TILE_HOVER, GOLD_HI, 1)
		var prs_t := _W.sb_dup(norm_t, BG_TILE_PRESS, Illustrated.BRASS, 1)
		tile_btn.add_theme_stylebox_override(&"normal", norm_t)
		tile_btn.add_theme_stylebox_override(&"hover", hov_t)
		tile_btn.add_theme_stylebox_override(&"pressed", prs_t)
		tile_btn.add_theme_stylebox_override(&"focus", _focus_ring())
		tile_btn.pressed.connect(func(): map_mode_requested.emit(vmode))
		vitals_grid.add_child(tile_btn)
		_vital_btns[vid] = tile_btn

		var t_row := HBoxContainer.new()
		t_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		t_row.offset_left = 7.0
		t_row.offset_right = -6.0
		t_row.offset_top = 4.0
		t_row.offset_bottom = -4.0
		t_row.add_theme_constant_override(&"separation", 6)
		tile_btn.add_child(t_row)

		var ic := TextureRect.new()
		ic.texture = _icon(vicon)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.custom_minimum_size = Vector2(24.0, 24.0)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_row.add_child(ic)

		var t_col := VBoxContainer.new()
		t_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t_col.add_theme_constant_override(&"separation", 0)
		t_row.add_child(t_col)

		var lbl_k := Label.new()
		lbl_k.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_k.clip_text = true
		lbl_k.add_theme_font_size_override(&"font_size", 10)
		lbl_k.add_theme_color_override(&"font_color", BONE_MUTED)
		t_col.add_child(lbl_k)
		_vital_titles[vid] = lbl_k

		var val_row := HBoxContainer.new()
		val_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val_row.add_theme_constant_override(&"separation", 4)
		t_col.add_child(val_row)

		var lbl_v := Label.new()
		lbl_v.name = "VitalVal_" + vid
		lbl_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_v.add_theme_font_size_override(&"font_size", 13)
		lbl_v.add_theme_color_override(&"font_color", Color("#FFF4D4"))
		val_row.add_child(lbl_v)
		_vital_vals[vid] = lbl_v

		var lbl_sub := Label.new()
		lbl_sub.name = "VitalSub_" + vid
		lbl_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_sub.size_flags_vertical = Control.SIZE_SHRINK_END
		lbl_sub.add_theme_font_size_override(&"font_size", 10)
		lbl_sub.add_theme_color_override(&"font_color", GOLD_HI)
		val_row.add_child(lbl_sub)
		_vital_subs[vid] = lbl_sub

	# Section: Stories to Watch
	var stories_hdr := HBoxContainer.new()
	stories_hdr.add_theme_constant_override(&"separation", 6)
	body_col.add_child(stories_hdr)

	_stories_hdr_lbl = Label.new()
	_stories_hdr_lbl.name = "StoriesHeaderLabel"
	_stories_hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stories_hdr_lbl.add_theme_font_size_override(&"font_size", 12)
	_stories_hdr_lbl.add_theme_color_override(&"font_color", GOLD_HI)
	stories_hdr.add_child(_stories_hdr_lbl)

	_stories_legends_btn = Button.new()
	_stories_legends_btn.name = "BtnPulseOpenLegends"
	_stories_legends_btn.focus_mode = Control.FOCUS_ALL
	_style_action_btn(_stories_legends_btn, false, 7.0)
	_stories_legends_btn.pressed.connect(func(): open_window_requested.emit("world_legends"))
	stories_hdr.add_child(_stories_legends_btn)

	_stories_box = VBoxContainer.new()
	_stories_box.name = "StoriesToWatchBox"
	_stories_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stories_box.add_theme_constant_override(&"separation", 5)
	body_col.add_child(_stories_box)

	# Brass rule separator
	var rule := ColorRect.new()
	rule.color = Color(Illustrated.BRASS, 0.42)
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_col.add_child(rule)

	# Section: Live World Feed
	_feed_hdr_lbl = Label.new()
	_feed_hdr_lbl.name = "FeedHeaderLabel"
	_feed_hdr_lbl.add_theme_font_size_override(&"font_size", 12)
	_feed_hdr_lbl.add_theme_color_override(&"font_color", GOLD_HI)
	body_col.add_child(_feed_hdr_lbl)

	var pills_row := HFlowContainer.new()
	pills_row.name = "FeedFilterPills"
	pills_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pills_row.add_theme_constant_override(&"h_separation", 3)
	pills_row.add_theme_constant_override(&"v_separation", 3)
	body_col.add_child(pills_row)

	for spec in FILTER_SPECS:
		var fid: String = str(spec["id"])
		var pb := Button.new()
		pb.name = "FeedFilter_" + fid
		pb.toggle_mode = true
		pb.button_pressed = (fid == _active_filter)
		pb.focus_mode = Control.FOCUS_ALL
		pb.pressed.connect(func(): set_feed_filter(fid))
		pills_row.add_child(pb)
		_filter_btns[fid] = pb

	_feed_scroll = ScrollContainer.new()
	_feed_scroll.name = "WorldFeedScroll"
	_feed_scroll.custom_minimum_size = Vector2(0.0, 0.0)
	_feed_scroll.clip_contents = true
	_feed_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_feed_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_feed_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_W.style_scrollbar(_feed_scroll.get_v_scroll_bar())
	body_col.add_child(_feed_scroll)

	var feed_pad := MarginContainer.new()
	feed_pad.name = "WorldFeedPad"
	feed_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_pad.add_theme_constant_override(&"margin_right", 2)
	feed_pad.add_theme_constant_override(&"margin_bottom", 4)
	_feed_scroll.add_child(feed_pad)

	_feed_list = VBoxContainer.new()
	_feed_list.name = "WorldFeedList"
	_feed_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feed_list.add_theme_constant_override(&"separation", 4)
	feed_pad.add_child(_feed_list)

	_update_static_chrome()
	_update_filter_styles()


func _story_cap_for_height(panel_h: float) -> int:
	if panel_h >= 780.0:
		return MAX_STORY_CARDS_TALL
	if panel_h >= 680.0:
		return MAX_STORY_CARDS_MEDIUM
	return MAX_STORY_CARDS_COMPACT


func _clamped_expanded_height() -> float:
	var target_h: float = maxf(240.0, size.y)
	if is_inside_tree():
		var vp_sz: Vector2 = get_viewport_rect().size
		if vp_sz.y > 0.0:
			var top_y: float = global_position.y
			if top_y <= 0.0:
				top_y = maxf(SAFE_TOP_MARGIN, position.y)
			var max_vp_h: float = maxf(240.0, floorf(vp_sz.y - top_y - SAFE_BOTTOM_MARGIN))
			target_h = minf(target_h, max_vp_h)
	return target_h


func _sync_child_geometries() -> void:
	if _syncing_geom:
		return
	_syncing_geom = true
	var clamped_h: float = _clamped_expanded_height()
	if _expanded_panel != null:
		_expanded_panel.position = Vector2.ZERO
		_expanded_panel.custom_minimum_size = Vector2(DOCK_WIDTH, minf(240.0, clamped_h))
		_expanded_panel.size = Vector2(DOCK_WIDTH, clamped_h)
	if not _collapsed and size.y > clamped_h + 0.5:
		size = Vector2(DOCK_WIDTH, clamped_h)
	if _collapsed_tab != null:
		_collapsed_tab.position = Vector2.ZERO
		_collapsed_tab.size = Vector2(TAB_WIDTH, TAB_HEIGHT)
	var desired_cap: int = _story_cap_for_height(clamped_h)
	_syncing_geom = false
	if not _collapsed and visible and not _last_dto.is_empty() and desired_cap != _last_story_cap:
		_rebuild_stories()


func _apply_collapsed_visuals() -> void:
	if _expanded_panel != null:
		_expanded_panel.visible = not _collapsed
	if _collapsed_tab != null:
		_collapsed_tab.visible = _collapsed
	clip_contents = not _collapsed
	custom_minimum_size = Vector2(TAB_WIDTH, TAB_HEIGHT) if _collapsed else Vector2(DOCK_WIDTH, 240.0)
	_sync_child_geometries()
	if not _collapsed and visible and _body_dirty:
		_body_dirty = false
		_rebuild_stories()
		_rebuild_feed()


func _resolve_collapsed_tab_label() -> String:
	var l: Loc = _loc()
	if l != null and l.has_key("ui.pulse.tab_label_short"):
		return l.t("ui.pulse.tab_label_short")
	var raw_lbl: String = _t("ui.pulse.tab_label", {}, "Pulse").strip_edges()
	if raw_lbl.length() > 6 and raw_lbl.contains(" "):
		var first_word: String = raw_lbl.split(" ", false)[0].strip_edges()
		if first_word != "":
			return first_word
	return raw_lbl


func _update_static_chrome() -> void:
	var title_txt: String = _t("ui.pulse.title", {}, "World Pulse")
	if _hdr_title_lbl != null:
		_hdr_title_lbl.text = title_txt
	if _collapse_btn != null:
		var ctip: String = _t("ui.pulse.collapse_tip", {}, "Collapse World Pulse")
		_collapse_btn.accessibility_name = ctip
		TooltipLayer.set_tip(_collapse_btn, ctip)
	if _expand_tab_lbl != null:
		_expand_tab_lbl.text = _resolve_collapsed_tab_label()
	if _expand_btn != null:
		var etip: String = _t("ui.pulse.expand_tip", {}, "Expand World Pulse")
		_expand_btn.accessibility_name = "%s — %s" % [title_txt, etip]
		TooltipLayer.set_tip(
			_expand_btn,
			{
				"id": "pulse_expand_tab",
				"title": title_txt,
				"summary": etip,
			}
		)
	if _vital_titles.has("living"):
		(_vital_titles["living"] as Label).text = _t("ui.pulse.vital_living", {}, "Living")
	if _vital_titles.has("wars"):
		(_vital_titles["wars"] as Label).text = _t("ui.pulse.vital_wars", {}, "Wars")
	if _vital_titles.has("dramas"):
		(_vital_titles["dramas"] as Label).text = _t("ui.pulse.vital_dramas", {}, "Dramas")
	if _vital_titles.has("trade"):
		(_vital_titles["trade"] as Label).text = _t("ui.pulse.vital_trade", {}, "Trade")
	if _stories_hdr_lbl != null:
		_stories_hdr_lbl.text = _t("ui.pulse.stories_title", {}, "Stories to Watch")
	if _stories_legends_btn != null:
		_stories_legends_btn.text = _t("ui.pulse.btn_legends", {}, "Legends")
		TooltipLayer.set_tip(_stories_legends_btn, _t("ui.pulse.btn_legends_tip", {}, "Open World Legends chronicle & live dramas."))
	if _feed_hdr_lbl != null:
		_feed_hdr_lbl.text = _t("ui.pulse.feed_title", {}, "Live World Feed")
	for spec in FILTER_SPECS:
		var fid: String = str(spec["id"])
		if _filter_btns.has(fid):
			(_filter_btns[fid] as Button).text = _t(str(spec["key"]), {}, str(spec["fb"]))


func _update_filter_styles() -> void:
	for fid in _filter_btns:
		var pb: Button = _filter_btns[fid] as Button
		var active: bool = (str(fid) == _active_filter)
		pb.set_pressed_no_signal(active)
		_style_action_btn(pb, active, 6.0)


func _format_date_short(yr: int, sea: int) -> String:
	if yr <= 0:
		return "—"
	var l: Loc = _loc()
	var sname: String = l.fmt.season_name(sea) if (l != null and l.fmt != null) else ("S%d" % (sea + 1))
	return _t("ui.pulse.date_chip", {"season": sname, "year": yr}, "{season} · Y{year}")


func _refresh_from_dto() -> void:
	var yr: int = int(_last_dto.get("year", 0))
	var sea: int = int(_last_dto.get("season", 0))
	if _hdr_date_lbl != null:
		_hdr_date_lbl.text = _format_date_short(yr, sea)

	var living_n: int = int(_last_dto.get("living_count", 0))
	var wars_n: int = int(_last_dto.get("active_wars_n", 0))
	var arcs_n: int = int(_last_dto.get("active_arcs_n", 0))
	var climax_n: int = int(_last_dto.get("climax_arcs_n", 0))
	var aucs_n: int = int(_last_dto.get("active_auctions_n", 0))
	var trade_lt: float = float(_last_dto.get("trade_volume_lt", 0.0))

	if _expand_alert_pip != null:
		var alert_n: int = maxi(0, wars_n) + maxi(0, climax_n)
		_expand_alert_pip.visible = alert_n > 0
		if _expand_alert_lbl != null:
			_expand_alert_lbl.text = "9+" if alert_n > 9 else (str(alert_n) if alert_n > 0 else "")

	# Tile 1: Living Cultivators + delta
	if _vital_vals.has("living"):
		(_vital_vals["living"] as Label).text = str(living_n)
	if _vital_subs.has("living"):
		var lsub: Label = _vital_subs["living"] as Label
		if _last_living_delta > 0:
			lsub.text = "+%d" % _last_living_delta
			lsub.add_theme_color_override(&"font_color", JADE_HI)
		elif _last_living_delta < 0:
			lsub.text = "%d" % _last_living_delta
			lsub.add_theme_color_override(&"font_color", CRIMSON_HI)
		else:
			lsub.text = ""
	if _vital_btns.has("living"):
		TooltipLayer.set_tip(
			_vital_btns["living"],
			_t("ui.pulse.vital_living_tip", {}, "Living cultivators across the continent. Click to open the Realm Power lens.")
		)

	# Tile 2: Wars & Battles
	if _vital_vals.has("wars"):
		var wv: Label = _vital_vals["wars"] as Label
		wv.text = str(wars_n)
		wv.add_theme_color_override(&"font_color", CRIMSON_HI if wars_n > 0 else Color("#FFF4D4"))
	if _vital_subs.has("wars"):
		(_vital_subs["wars"] as Label).text = ""
	if _vital_btns.has("wars"):
		TooltipLayer.set_tip(
			_vital_btns["wars"],
			_t("ui.pulse.vital_wars_tip", {}, "Active sect wars and recent battles. Click to open the War lens.")
		)

	# Tile 3: Live Dramas (red/gold highlight for climax_arcs_n)
	if _vital_vals.has("dramas"):
		var dv: Label = _vital_vals["dramas"] as Label
		dv.text = str(arcs_n)
		dv.add_theme_color_override(&"font_color", GOLD_HI if climax_n > 0 else Color("#FFF4D4"))
	if _vital_subs.has("dramas"):
		var dsub: Label = _vital_subs["dramas"] as Label
		if climax_n > 0:
			dsub.text = _t("ui.pulse.vital_climax_badge", {"n": climax_n}, "{n} climax")
			dsub.add_theme_color_override(&"font_color", CRIMSON_HI)
		else:
			dsub.text = ""
	if _vital_btns.has("dramas"):
		var dbtn: Button = _vital_btns["dramas"] as Button
		var d_bd: Color = Color("#D85A38") if climax_n > 0 else Illustrated.BRASS_DIM
		var d_norm := _W.sb(Color("#3C2115", 0.96) if climax_n > 0 else BG_TILE, d_bd, 1, 4, 6.0, 4.0)
		dbtn.add_theme_stylebox_override(&"normal", d_norm)
		TooltipLayer.set_tip(
			dbtn,
			_t(
				"ui.pulse.vital_dramas_tip",
				{"climax": climax_n},
				"Active emergent dramas ({climax} climax imminent). Click to open the World Happenings lens."
			)
		)

	# Tile 4: Trade & Auctions
	if _vital_vals.has("trade"):
		(_vital_vals["trade"] as Label).text = _format_lt_compact(trade_lt, _loc())
	if _vital_subs.has("trade"):
		var tsub: Label = _vital_subs["trade"] as Label
		tsub.text = _t("ui.pulse.vital_auctions_sub", {"n": aucs_n}, "{n} auc") if aucs_n > 0 else ""
		tsub.add_theme_color_override(&"font_color", GOLD_HI)
	if _vital_btns.has("trade"):
		TooltipLayer.set_tip(
			_vital_btns["trade"],
			_t(
				"ui.pulse.vital_trade_tip",
				{"n": aucs_n},
				"Continental trade flow and {n} open auctions. Click to open the Economy & Trade lens."
			)
		)

	if _collapsed or not visible:
		_body_dirty = true
		return
	_body_dirty = false
	_rebuild_stories()
	_rebuild_feed()


static func _resolve_story_visual(item: Dictionary) -> Dictionary:
	var kind: String = str(item.get("kind", "")).strip_edges().to_lower()
	var portraits_v: Variant = item.get("actor_portraits", [])
	if portraits_v is Array and not (portraits_v as Array).is_empty():
		var first_p: Variant = (portraits_v as Array)[0]
		if first_p is Dictionary and not (first_p as Dictionary).is_empty():
			var ptex: Texture2D = PortraitPicker.texture_for(first_p as Dictionary)
			if ptex != null and kind in ["arc_climax", "arc_active", "breakthrough", "legend_death"]:
				return {
					"tex": ptex,
					"is_portrait": true,
					"realm_index": UiSymbols.realm_index_of(first_p as Dictionary, 0),
				}
	var med_id: String = str(item.get("medallion", "")).strip_edges()
	if med_id == "":
		med_id = "medallion_world_happenings"
	return {"tex": _icon(med_id), "is_portrait": false, "realm_index": 0}


static func _strip_item_id_prefix(raw_id: String) -> String:
	var cid: String = raw_id.strip_edges()
	for pfx in ["ev:", "auc:", "arc:"]:
		if cid.begins_with(pfx):
			return cid.substr(pfx.length()).strip_edges()
	return cid


static func _resolve_entity_target(item: Dictionary) -> Array:
	var kind: String = str(item.get("kind", "")).strip_edges().to_lower()
	var arc_id: String = str(item.get("arc_id", "")).strip_edges()
	var actors_v: Variant = item.get("actor_ids", [])
	var first_actor: String = (
		str((actors_v as Array)[0]).strip_edges()
		if (actors_v is Array and not (actors_v as Array).is_empty())
		else ""
	)
	var place_id: String = str(item.get("place_id", "")).strip_edges()
	if arc_id != "" or kind in ["arc_climax", "arc_active", "arc", "drama"]:
		return ["arc", arc_id if arc_id != "" else str(item.get("title", ""))]
	if first_actor != "" and kind in ["breakthrough", "legend_death", "duel"]:
		return ["person", first_actor]
	if place_id != "":
		return ["place", place_id]
	if first_actor != "":
		return ["person", first_actor]
	var raw_ev_id: String = str(item.get("event_id", item.get("id", ""))).strip_edges()
	return ["event", _strip_item_id_prefix(raw_ev_id)]


func _arc_family_label(family_id: String) -> String:
	var fam: String = family_id.strip_edges().to_lower()
	if fam == "":
		return ""
	var fallback: String = str(ARC_FAMILY_FALLBACKS.get(fam, fam.replace("_", " ").capitalize()))
	var key: String = str(ARC_FAMILY_KEYS.get(fam, ""))
	if key == "":
		return fallback
	return _t(key, {}, fallback)


func _resolve_arc_display_title(item: Dictionary, fam_id: String, fam_lbl: String) -> String:
	var vid: String = str(item.get("variant_id", item.get("arc_variant_id", ""))).strip_edges()
	if vid != "":
		var l: Loc = _loc()
		if l != null and l.has_method(&"resolve_optional_data"):
			var vtitle: String = str(l.call(&"resolve_optional_data", "npc_emergent_arcs", vid, "title")).strip_edges()
			if vtitle != "" and not vtitle.begins_with("[MISSING:"):
				return vtitle
	var raw_title: String = str(item.get("title", "")).strip_edges()
	if raw_title == "":
		return fam_lbl
	var raw_low: String = raw_title.to_lower()
	var en_fb_low: String = str(ARC_FAMILY_FALLBACKS.get(fam_id, "")).to_lower()
	if fam_lbl != "" and (raw_low == fam_id or (en_fb_low != "" and raw_low == en_fb_low) or raw_low == fam_lbl.to_lower()):
		return fam_lbl
	return raw_title


func _story_kind_header(kind: String) -> String:
	const KIND_HEADERS := {
		"divine": ["ui.happenings.kind_divine", "Divine Decree"],
		"divine_decree": ["ui.happenings.kind_divine", "Divine Decree"],
		"intervention": ["ui.happenings.kind_divine", "Divine Decree"],
		"battle": ["ui.happenings.kind_battle", "Sect Clash"],
		"war": ["ui.happenings.kind_war", "Sect War"],
		"war_front": ["ui.happenings.kind_war", "Sect War"],
		"siege": ["ui.happenings.kind_battle", "Sect Siege"],
		"raid": ["ui.happenings.kind_battle", "Border Raid"],
		"auction": ["ui.happenings.grand_auction", "Grand Auction"],
		"breakthrough": ["ui.happenings.kind_breakthrough", "Realm Breakthrough"],
		"legend_death": ["ui.happenings.kind_legend_death", "Passing of a Legend"],
		"relic": ["ui.happenings.kind_relic", "Relic Uncovered"],
	}
	var spec: Array = Array(KIND_HEADERS.get(kind, []))
	if spec.size() >= 2:
		return _t(str(spec[0]), {}, str(spec[1]))
	if kind != "":
		return kind.replace("_", " ").capitalize()
	return _t("ui.pulse.stories_title", {}, "World Event")


func _format_story_lines(item: Dictionary) -> Array[String]:
	var kind: String = str(item.get("kind", "")).strip_edges().to_lower()
	var fam_id: String = str(item.get("arc_family", item.get("family", ""))).strip_edges().to_lower()
	var is_arc: bool = fam_id != "" or kind in ["arc_climax", "arc_active", "arc", "drama"]
	var place_s: String = str(item.get("place_name", "")).strip_edges()
	var sum_s: String = str(item.get("summary", "")).strip_edges()

	if is_arc:
		var fam_lbl: String = _arc_family_label(fam_id)
		var title_s: String = _resolve_arc_display_title(item, fam_id, fam_lbl)
		var stage_i: int = int(item.get("stage", 0))
		var stage_txt: String = (
			_t("ui.arcs.stage_badge", {"stage": clampi(stage_i, 1, 4)}, "Stage {stage}/4")
			if stage_i > 0
			else ""
		)
		var sub_parts: PackedStringArray = PackedStringArray()
		if place_s != "":
			sub_parts.append(place_s)
		if stage_txt != "":
			sub_parts.append(stage_txt)
		if sub_parts.is_empty() and fam_lbl != "" and TextNorm.fold(fam_lbl) != TextNorm.fold(title_s):
			sub_parts.append(fam_lbl)
		return [title_s, " · ".join(sub_parts)]

	var title_n: String = str(item.get("title", "")).strip_edges()
	var date_s: String = _format_date_short(int(item.get("year", 0)), int(item.get("season", 0)))
	if date_s == "—":
		date_s = ""
	var meta_sub: String = place_s
	if meta_sub == "" and date_s != "":
		meta_sub = date_s
	var kind_hdr: String = _story_kind_header(kind)

	var folded_t: String = TextNorm.fold(title_n)
	var folded_s: String = TextNorm.fold(sum_s)
	var is_prefix_dup: bool = (
		folded_t != ""
		and folded_s != ""
		and folded_s != folded_t
		and (folded_s.begins_with(folded_t) or folded_t.begins_with(folded_s))
	)
	var is_long_dup: bool = (
		folded_t != ""
		and folded_t == folded_s
		and title_n.length() > 40
	)

	var line1: String = title_n
	var line2: String = ""
	if line1 == "" or is_prefix_dup or is_long_dup:
		# Never show a truncated sentence on line 1 and the same sentence on line 2.
		line1 = kind_hdr
		var body_s: String = sum_s if sum_s != "" else title_n
		if body_s != "" and TextNorm.fold(body_s) != TextNorm.fold(line1):
			line2 = body_s
		else:
			line2 = ("%s · %s" % [place_s, date_s]) if (place_s != "" and date_s != "") else meta_sub
	elif sum_s != "" and folded_s != folded_t:
		if place_s != "" and not sum_s.begins_with(place_s) and not sum_s.contains(place_s):
			line2 = "%s · %s" % [place_s, sum_s]
		else:
			line2 = sum_s
	else:
		line2 = meta_sub

	# Final invariant: line 1 and line 2 must never repeat identical or prefix-overlapping text.
	var f1: String = TextNorm.fold(line1)
	var f2: String = TextNorm.fold(line2)
	if f1 != "" and f2 != "" and (f1 == f2 or f2.begins_with(f1) or f1.begins_with(f2)):
		var fallback_parts: PackedStringArray = PackedStringArray()
		if place_s != "" and TextNorm.fold(place_s) != f1:
			fallback_parts.append(place_s)
		if date_s != "" and TextNorm.fold(date_s) != f1:
			fallback_parts.append(date_s)
		line2 = " · ".join(fallback_parts)
	return [line1, line2]


func _rebuild_stories() -> void:
	if _stories_box == null:
		return
	_W.clear(_stories_box)
	var highlights: Array = Array(_last_dto.get("highlights", []))
	var cap: int = _story_cap_for_height(_clamped_expanded_height())
	_last_story_cap = cap
	if highlights.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.name = "StoriesEmptyLabel"
		empty_lbl.text = _t(
			"ui.pulse.stories_empty",
			{},
			"The continent rests in quiet balance — advance seasons to watch new dramas ignite."
		)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override(&"font_size", 11)
		empty_lbl.add_theme_color_override(&"font_color", BONE_MUTED)
		_stories_box.add_child(empty_lbl)
		return

	var shown: int = mini(cap, highlights.size())
	var btn_map_txt: String = _t("ui.pulse.btn_map", {}, "Map")
	var btn_open_txt: String = _t("ui.pulse.btn_open", {}, "Open")
	var map_tip: String = _t("ui.pulse.btn_map_tip", {}, "Fly camera to this location.")
	var open_tip: String = _t("ui.pulse.btn_open_tip", {}, "Inspect this story or figure.")

	for i in shown:
		if not (highlights[i] is Dictionary):
			continue
		var item: Dictionary = highlights[i] as Dictionary
		var kind: String = str(item.get("kind", "")).strip_edges().to_lower()
		var is_hot: bool = kind in ["arc_climax", "battle", "divine"]
		var card := PanelContainer.new()
		card.name = "StoryCard_%d" % i
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override(
			&"panel",
			_W.sb(
				BG_CARD_CLIMAX if is_hot else BG_CARD,
				Color("#D6773E") if is_hot else Illustrated.BRASS_DIM,
				1,
				4,
				6.0,
				5.0
			)
		)
		_stories_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 7)
		card.add_child(row)

		var vis: Dictionary = _resolve_story_visual(item)
		if bool(vis.get("is_portrait", false)):
			var p_med: Control = Illustrated.medallion(
				vis.get("tex") as Texture2D,
				40.0,
				kind == "legend_death",
				_loc(),
				int(vis.get("realm_index", -1))
			)
			p_med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			p_med.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(p_med)
		else:
			var frame_p := PanelContainer.new()
			frame_p.custom_minimum_size = Vector2(40.0, 40.0)
			frame_p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			frame_p.add_theme_stylebox_override(
				&"panel", _W.sb(Color("#1A100A"), GOLD_HI if is_hot else Illustrated.BRASS, 1, 4, 1.0, 1.0)
			)
			frame_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(frame_p)

			var tex_r := TextureRect.new()
			tex_r.texture = vis.get("tex") as Texture2D
			tex_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tex_r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			tex_r.custom_minimum_size = Vector2(36.0, 36.0)
			tex_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame_p.add_child(tex_r)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info_col.add_theme_constant_override(&"separation", 2)
		row.add_child(info_col)

		var lines_pair: Array[String] = _format_story_lines(item)
		var title_s: String = lines_pair[0]
		var sub_line: String = lines_pair[1]

		var t_lbl := Label.new()
		t_lbl.text = title_s
		t_lbl.clip_text = true
		t_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t_lbl.add_theme_font_size_override(&"font_size", 12)
		t_lbl.add_theme_color_override(&"font_color", Color("#FFF3D4"))
		info_col.add_child(t_lbl)

		var s_lbl := Label.new()
		s_lbl.text = sub_line
		s_lbl.clip_text = true
		s_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		s_lbl.add_theme_font_size_override(&"font_size", 10)
		s_lbl.add_theme_color_override(&"font_color", BONE_MUTED)
		info_col.add_child(s_lbl)

		var place_id: String = str(item.get("place_id", "")).strip_edges()
		var tile_v: Vector2i = _coerce_tile(item.get("tile", Vector2i.ZERO))
		var target_pair: Array = _resolve_entity_target(item)
		var ent_kind: String = str(target_pair[0])
		var ent_id: String = str(target_pair[1])

		var act_col := VBoxContainer.new()
		act_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		act_col.add_theme_constant_override(&"separation", 3)
		row.add_child(act_col)

		var map_btn := Button.new()
		map_btn.name = "StoryMapBtn_%d" % i
		map_btn.text = btn_map_txt
		map_btn.focus_mode = Control.FOCUS_ALL
		map_btn.disabled = (place_id == "" and tile_v == Vector2i.ZERO)
		_style_action_btn(map_btn, false, 6.0)
		TooltipLayer.set_tip(map_btn, map_tip)
		map_btn.pressed.connect(func(): fly_to_place_requested.emit(place_id, tile_v))
		act_col.add_child(map_btn)

		var open_btn := Button.new()
		open_btn.name = "StoryOpenBtn_%d" % i
		open_btn.text = btn_open_txt
		open_btn.focus_mode = Control.FOCUS_ALL
		_style_action_btn(open_btn, is_hot, 6.0)
		TooltipLayer.set_tip(open_btn, open_tip)
		open_btn.pressed.connect(func(): entity_clicked.emit(ent_kind, ent_id))
		act_col.add_child(open_btn)


static func _matches_filter(item: Dictionary, filter_id: String) -> bool:
	if filter_id == "all":
		return true
	var k: String = str(item.get("kind", "")).strip_edges().to_lower()
	match filter_id:
		"wars":
			return k in ["battle", "war", "war_front", "siege", "raid"]
		"dramas":
			return k in ["arc_climax", "arc_active", "arc", "drama"]
		"economy":
			return k in ["auction", "trade", "economy", "prosperity"]
		"cast":
			return k in ["breakthrough", "legend_death", "relic", "duel"]
		"divine":
			return k in ["divine", "divine_decree", "intervention"]
	return true


static func _coalesce_feed_rows(rows: Array) -> Array[Dictionary]:
	return preload("res://src/ui/widgets/world_feed_coalescer.gd").coalesce_rows(rows)


func _rebuild_feed() -> void:
	if _feed_list == null:
		return
	_W.clear(_feed_list)
	var raw_feed: Array = _coalesce_feed_rows(Array(_last_dto.get("feed", [])))
	var matched: Array[Dictionary] = []
	for d in raw_feed:
		if _matches_filter(d, _active_filter):
			matched.append(d)
			if matched.size() >= MAX_FEED_ROWS:
				break

	if matched.is_empty():
		var empty_f := Label.new()
		empty_f.name = "FeedEmptyLabel"
		empty_f.text = _t("ui.pulse.feed_empty", {}, "No recent happenings match this filter.")
		empty_f.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_f.add_theme_font_size_override(&"font_size", 11)
		empty_f.add_theme_color_override(&"font_color", BONE_MUTED)
		_feed_list.add_child(empty_f)
		return

	var open_lbl: String = _t("ui.pulse.btn_open", {}, "Open")
	var open_tip: String = _t("ui.pulse.btn_open_tip", {}, "Inspect this story or figure.")

	for idx in matched.size():
		var item: Dictionary = matched[idx]
		var place_id: String = str(item.get("place_id", "")).strip_edges()
		var place_name: String = str(item.get("place_name", "")).strip_edges()
		var tile_v: Vector2i = _coerce_tile(item.get("tile", Vector2i.ZERO))
		var target_pair: Array = _resolve_entity_target(item)
		var ent_kind: String = str(target_pair[0])
		var ent_id: String = str(target_pair[1])

		var row_panel := PanelContainer.new()
		row_panel.name = "FeedRow_%d" % idx
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_panel.add_theme_stylebox_override(
			&"panel", _W.sb(BG_FEED_ROW, Color(Illustrated.BRASS_DIM, 0.72), 1, 3, 5.0, 4.0)
		)
		_feed_list.add_child(row_panel)

		var row_hb := HBoxContainer.new()
		row_hb.add_theme_constant_override(&"separation", 6)
		row_panel.add_child(row_hb)

		var click_btn := Button.new()
		click_btn.name = "FeedClickBtn_%d" % idx
		click_btn.flat = true
		click_btn.focus_mode = Control.FOCUS_ALL
		click_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		click_btn.custom_minimum_size = Vector2(0.0, 46.0)
		click_btn.add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
		click_btn.add_theme_stylebox_override(&"hover", _W.sb(BG_FEED_HOVER, Illustrated.BRASS_DIM, 1, 3, 0.0, 0.0))
		click_btn.add_theme_stylebox_override(&"pressed", _W.sb(BG_TILE_PRESS, Illustrated.BRASS, 1, 3, 0.0, 0.0))
		click_btn.add_theme_stylebox_override(&"focus", _focus_ring())
		var row_tip: String = (
			_t("ui.pulse.feed_row_tip", {"place": place_name}, "Click to pan camera to {place}.")
			if place_name != ""
			else open_tip
		)
		TooltipLayer.set_tip(click_btn, row_tip)
		click_btn.pressed.connect(
			func():
				if place_id != "" or tile_v != Vector2i.ZERO:
					fly_to_place_requested.emit(place_id, tile_v)
				else:
					entity_clicked.emit(ent_kind, ent_id)
		)
		row_hb.add_child(click_btn)

		var inner := HBoxContainer.new()
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.add_theme_constant_override(&"separation", 6)
		click_btn.add_child(inner)

		var med_r := TextureRect.new()
		med_r.texture = _icon(str(item.get("medallion", "medallion_world_happenings")))
		med_r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		med_r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		med_r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		med_r.custom_minimum_size = Vector2(34.0, 34.0)
		med_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		med_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(med_r)

		var txt_col := VBoxContainer.new()
		txt_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		txt_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		txt_col.add_theme_constant_override(&"separation", 1)
		inner.add_child(txt_col)

		var meta_row := HBoxContainer.new()
		meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meta_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_row.add_theme_constant_override(&"separation", 4)
		txt_col.add_child(meta_row)

		var meta_lbl := Label.new()
		meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var d_txt: String = _format_date_short(int(item.get("year", 0)), int(item.get("season", 0)))
		meta_lbl.text = ("%s · %s" % [d_txt, place_name]) if (d_txt != "" and place_name != "") else (d_txt if d_txt != "" else place_name)
		meta_lbl.clip_text = true
		meta_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		meta_lbl.add_theme_font_size_override(&"font_size", 10)
		meta_lbl.add_theme_color_override(&"font_color", GOLD_HI)
		meta_row.add_child(meta_lbl)

		var ripple_n: int = int(item.get("ripple_count", 0))
		if ripple_n > 0:
			var rip_lbl := Label.new()
			rip_lbl.name = "FeedRippleBadge_%d" % idx
			rip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rip_lbl.size_flags_horizontal = Control.SIZE_SHRINK_END
			rip_lbl.text = _t("ui.pulse.feed_ripples_badge", {"n": ripple_n}, "+{n} ripples")
			rip_lbl.add_theme_font_size_override(&"font_size", 9)
			rip_lbl.add_theme_color_override(&"font_color", Color("#FFF3D0"))
			meta_row.add_child(rip_lbl)

		var headline_s: String = str(item.get("summary", "")).strip_edges()
		var f_kind: String = str(item.get("kind", "")).strip_edges().to_lower()
		var f_fam: String = str(item.get("arc_family", item.get("family", ""))).strip_edges().to_lower()
		if f_fam != "" or f_kind in ["arc_climax", "arc_active", "arc", "drama"]:
			var f_stage: int = int(item.get("stage", 0))
			if headline_s == "" or (f_stage > 0 and headline_s.contains("· Stage ")):
				var f_fam_lbl: String = _arc_family_label(f_fam)
				var f_title: String = _resolve_arc_display_title(item, f_fam, f_fam_lbl)
				if f_stage > 0:
					var f_stg_txt: String = _t(
						"ui.arcs.stage_badge", {"stage": clampi(f_stage, 1, 4)}, "Stage {stage}/4"
					)
					headline_s = "%s · %s" % [f_title, f_stg_txt]
				else:
					headline_s = f_title
		if headline_s == "":
			headline_s = str(item.get("title", "")).strip_edges()
		var hl_lbl := Label.new()
		hl_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hl_lbl.text = headline_s
		hl_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hl_lbl.max_lines_visible = 2
		hl_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		hl_lbl.add_theme_font_size_override(&"font_size", 11)
		hl_lbl.add_theme_color_override(&"font_color", Color("#EDE0C2"))
		txt_col.add_child(hl_lbl)

		var inspect_btn := Button.new()
		inspect_btn.name = "FeedOpenBtn_%d" % idx
		inspect_btn.text = open_lbl
		inspect_btn.focus_mode = Control.FOCUS_ALL
		inspect_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_style_action_btn(inspect_btn, false, 5.0)
		TooltipLayer.set_tip(inspect_btn, open_tip)
		inspect_btn.pressed.connect(func(): entity_clicked.emit(ent_kind, ent_id))
		row_hb.add_child(inspect_btn)
