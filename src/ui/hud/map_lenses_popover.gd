class_name MapLensesPopover
extends PanelContainer
## Carved Rosewood & Brass Z4 `[Lenses]` Popover Widget
## (`design/ux/observer-and-chronicle.md` Surface 7.3, Story S4.3).
##
## Displays all 10 strategic map lenses grouped cleanly into Grand-Sim Strategic Lenses
## and Regional & Economic Lenses, with verified `assets/icons/ui/` painted icons,
## localized EN / VI / `en_PSEUDO` labels, `Shift+1..0` hotkey tags, burnished-wood active
## highlight (`R-3`), Art Bible §7.12 double focus rings, and a compact active legend strip.
##
## Pure presentation widget — zero simulation state and zero direct session reads (`ADR-0006`).

## Emitted when the player picks a lens row (the popover closes immediately after emitting).
signal lens_selected(lens_id: String)
## Emitted whenever the popover closes (selection, Close button, or `Esc`).
signal closed()

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

const L10N_DOMAIN := "map_lenses_v2"
const ICON_POPOVER_BTN := "res://assets/icons/ui/badge_observer_eye.png"

const GROUP_GRAND_SIM := "grand_sim"
const GROUP_REGIONAL := "regional"

const ROSEWOOD_BG := Color("#2A1A12")
const ROSEWOOD_INACTIVE := Color("#24160F")
const ROSEWOOD_HOVER := Color("#3B2518")
const ROSEWOOD_PRESSED := Color("#1C110B")
const BURNISHED_ACTIVE := Color("#4D301C")
const BURNISHED_ACTIVE_HOV := Color("#5B3A23")
const GILT_HIGHLIGHT := Color("#E8C166")
const BONE_BRIGHT := Color("#FFF4D8")
const BONE_TEXT := Color("#E8D9B5")
const BONE_MUTED := Color("#C9B792")
const HOTKEY_PILL_BG := Color("#1A100A")
const LEGEND_INSET_BG := Color("#20130C")
const EDGE_MARGIN_PX := 16.0
const Z4_CLEARANCE_PX := 74.0

## Canonical 10 map lenses in `Shift+1` through `Shift+0` hotkey order (Surface 7.3).
const LENS_SPECS: Array[Dictionary] = [
	{
		"id": "sect_realms",
		"l10n_id": "lens_sect_realms",
		"hotkey": "Shift+1",
		"keycode": KEY_1,
		"kp_keycode": KEY_KP_1,
		"icon": "res://assets/icons/ui/badge_war_banner.png",
		"group": GROUP_GRAND_SIM,
		"fallback_name": "Sect Realms",
		"fallback_short": "Realms",
		"fallback_desc": "Political territory shading by controlling sect with Great Power medallions.",
	},
	{
		"id": "live_dramas",
		"l10n_id": "lens_live_dramas",
		"hotkey": "Shift+2",
		"keycode": KEY_2,
		"kp_keycode": KEY_KP_2,
		"icon": "res://assets/icons/ui/badge_cat_duel.png",
		"group": GROUP_GRAND_SIM,
		"fallback_name": "Live Dramas",
		"fallback_short": "Dramas",
		"fallback_desc": "Hotspot rings on active emergent dramas, war fronts, and personal ambitions.",
	},
	{
		"id": "titans_relics",
		"l10n_id": "lens_titans_relics",
		"hotkey": "Shift+3",
		"keycode": KEY_3,
		"kp_keycode": KEY_KP_3,
		"icon": "res://assets/icons/ui/medal_observer_elite.png",
		"group": GROUP_GRAND_SIM,
		"fallback_name": "Titans & Relics",
		"fallback_short": "Titans",
		"fallback_desc": "Beacons marking Deity Transformation and Nascent Soul titans plus legendary relics.",
	},
	{
		"id": "terrain",
		"l10n_id": "lens_terrain",
		"hotkey": "Shift+4",
		"keycode": KEY_4,
		"kp_keycode": KEY_KP_4,
		"icon": "res://assets/icons/ui/win_places.png",
		"group": GROUP_REGIONAL,
		"fallback_name": "Terrain",
		"fallback_short": "Terrain",
		"fallback_desc": "Default painted paper and relief continent view.",
	},
	{
		"id": "legacy_ruins",
		"l10n_id": "lens_legacy_ruins",
		"hotkey": "Shift+5",
		"keycode": KEY_5,
		"kp_keycode": KEY_KP_5,
		"icon": "res://assets/icons/ui/badge_memorial_tablet.png",
		"group": GROUP_GRAND_SIM,
		"fallback_name": "Legacy & Ruins",
		"fallback_short": "Ruins",
		"fallback_desc": "Highlights permanent ruins, scarred landmarks, and ancestral Dao Lineage seats.",
	},
	{
		"id": "development",
		"l10n_id": "lens_development",
		"hotkey": "Shift+6",
		"keycode": KEY_6,
		"kp_keycode": KEY_KP_6,
		"icon": "res://assets/icons/ui/prov_dev.png",
		"group": GROUP_REGIONAL,
		"fallback_name": "Development",
		"fallback_short": "Dev",
		"fallback_desc": "Province development tier choropleth across heartlands and frontier wilds.",
	},
	{
		"id": "goods",
		"l10n_id": "lens_goods",
		"hotkey": "Shift+7",
		"keycode": KEY_7,
		"kp_keycode": KEY_KP_7,
		"icon": "res://assets/icons/ui/bubble_market.png",
		"group": GROUP_REGIONAL,
		"fallback_name": "Trade Goods",
		"fallback_short": "Goods",
		"fallback_desc": "Regional trade goods, specialty harvests, and resource icons.",
	},
	{
		"id": "diplomatic_war",
		"l10n_id": "lens_diplomatic_war",
		"hotkey": "Shift+8",
		"keycode": KEY_8,
		"kp_keycode": KEY_KP_8,
		"icon": "res://assets/icons/ui/win_sect.png",
		"group": GROUP_REGIONAL,
		"fallback_name": "Diplomatic & War",
		"fallback_short": "War",
		"fallback_desc": "Active sect wars, alliances, feuds, truces, and contested fronts.",
	},
	{
		"id": "market_auctions",
		"l10n_id": "lens_market_auctions",
		"hotkey": "Shift+9",
		"keycode": KEY_9,
		"kp_keycode": KEY_KP_9,
		"icon": "res://assets/icons/ui/win_economy.png",
		"group": GROUP_REGIONAL,
		"fallback_name": "Market & Auctions",
		"fallback_short": "Auctions",
		"fallback_desc": "Regional market hubs, Grand Auctions, and severed trade routes.",
	},
	{
		"id": "qi_danger",
		"l10n_id": "lens_qi_danger",
		"hotkey": "Shift+0",
		"keycode": KEY_0,
		"kp_keycode": KEY_KP_0,
		"icon": "res://assets/icons/ui/badge_star_dao.png",
		"group": GROUP_REGIONAL,
		"fallback_name": "Spirit Qi & Danger",
		"fallback_short": "Qi & Danger",
		"fallback_desc": "Effective Land Spirit Qi density paired with frontier danger borders.",
	},
]

const OBSERVER_PINNED_LENSES: Array[String] = [
	"sect_realms",
	"live_dramas",
	"titans_relics",
	"terrain",
]

const MORTAL_PINNED_LENSES: Array[String] = [
	"terrain",
	"development",
	"goods",
	"diplomatic_war",
]

static var _icon_cache: Dictionary = {}  # res:// path -> Texture2D

var _loc_ref: Loc = null
var _active_lens: String = "sect_realms"
var _colourblind: bool = false
var _custom_legend: Array[Dictionary] = []

var _title_lbl: Label = null
var _subtitle_lbl: Label = null
var _close_btn: Button = null
var _group_grand_lbl: Label = null
var _group_regional_lbl: Label = null
var _grand_grid: GridContainer = null
var _regional_grid: GridContainer = null
var _legend_title_lbl: Label = null
var _legend_swatches: HFlowContainer = null
var _legend_desc_lbl: Label = null
var _footer_lbl: Label = null

var _lens_buttons: Dictionary = {}  # lens_id -> Button
var _lens_name_labels: Dictionary = {}  # lens_id -> Label
var _lens_hotkey_labels: Dictionary = {}  # lens_id -> Label
var _lens_icon_rects: Dictionary = {}  # lens_id -> TextureRect


func _init() -> void:
	name = "MapLensesPopover"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(560.0, 0.0)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	add_theme_stylebox_override(
		&"panel",
		_W.sb(ROSEWOOD_BG, Illustrated.BRASS, 2, 5, 10.0, 8.0, 10, Color(0.03, 0.01, 0.01, 0.65))
	)
	_build_ui()
	_refresh_texts()
	_refresh_active_styles()
	_rebuild_legend_strip()


## Returns the 4 Z4 pinned lens IDs for Observer Mode (`true`) or Mortal Mode (`false`),
## keeping Z4 `<= 480 px` at `1280x720` alongside the `64 px` `[Lenses]` popover trigger.
static func get_pinned_lenses(is_observer: bool) -> Array[String]:
	var src: Array[String] = OBSERVER_PINNED_LENSES if is_observer else MORTAL_PINNED_LENSES
	var out: Array[String] = []
	for lid in src:
		out.append(lid)
	return out


## Returns the 6 non-pinned lens IDs shown primarily via the `[Lenses]` popover for [param is_observer].
static func get_popover_only_lenses(is_observer: bool) -> Array[String]:
	var pinned: Array[String] = get_pinned_lenses(is_observer)
	var out: Array[String] = []
	for spec in LENS_SPECS:
		var lid: String = str(spec["id"])
		if not (lid in pinned):
			out.append(lid)
	return out


## Returns all 10 canonical strategic map lens IDs in `Shift+1..0` order.
static func get_all_lens_ids() -> Array[String]:
	var out: Array[String] = []
	for spec in LENS_SPECS:
		out.append(str(spec["id"]))
	return out


## Returns a deep-copied array of all 10 lens specification dictionaries.
static func get_all_lens_specs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec in LENS_SPECS:
		out.append(spec.duplicate(true))
	return out


## Returns a copy of the specification dictionary for [param lens_id] (normalizing `""` to `"terrain"`).
static func get_lens_spec(lens_id: String) -> Dictionary:
	var norm: String = normalize_lens_id(lens_id)
	for spec in LENS_SPECS:
		if str(spec["id"]) == norm:
			return spec.duplicate(true)
	return {}


## Normalizes raw map mode IDs (`""` -> `"terrain"`).
static func normalize_lens_id(lens_id: String) -> String:
	var clean: String = lens_id.strip_edges().to_lower()
	return "terrain" if clean == "" else clean


## Maps a `Shift+<digit>` keycode (`KEY_1..KEY_9`, `KEY_0`, or numpad equivalents) to its canonical `lens_id`,
## or `""` when [param keycode] is not a lens hotkey.
static func lens_for_shift_keycode(keycode: Key) -> String:
	for spec in LENS_SPECS:
		if int(spec["keycode"]) == keycode or int(spec["kp_keycode"]) == keycode:
			return str(spec["id"])
	return ""


## Injects [param loc] (connecting `locale_changed`) and immediately refreshes all strings and tooltips.
func setup(loc: Loc) -> void:
	set_loc(loc)


## Replaces the active dependency-injected [Loc] runtime and refreshes localized labels/tooltips.
func set_loc(loc: Loc) -> void:
	if _loc_ref != null and _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.disconnect(_on_locale_changed)
	_loc_ref = loc
	if _loc_ref != null and not _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.connect(_on_locale_changed)
	_refresh_texts()
	_rebuild_legend_strip()


## Sets colourblind palette mode for default legend swatches and refreshes the legend strip.
func set_colourblind(enabled: bool) -> void:
	if _colourblind == enabled:
		return
	_colourblind = enabled
	_rebuild_legend_strip()


## Updates the active lens highlight and optional runtime legend swatches (`[{label, color, pin_kind}]`).
func set_active_lens(lens_id: String, legend_entries: Array = []) -> void:
	_active_lens = normalize_lens_id(lens_id)
	_custom_legend.clear()
	for raw_entry in legend_entries:
		if raw_entry is Dictionary:
			_custom_legend.append((raw_entry as Dictionary).duplicate(true))
	_refresh_active_styles()
	_rebuild_legend_strip()


## Replaces the compact legend strip entries for the currently active lens.
func set_legend(legend_entries: Array) -> void:
	_custom_legend.clear()
	for raw_entry in legend_entries:
		if raw_entry is Dictionary:
			_custom_legend.append((raw_entry as Dictionary).duplicate(true))
	_rebuild_legend_strip()


## Returns the currently highlighted `lens_id` (always normalized; `"terrain"` for default map).
func get_active_lens() -> String:
	return _active_lens


## Returns the total number of lens buttons rendered inside the popover (always `10`).
func get_lens_count() -> int:
	return _lens_buttons.size()


## Returns the [Button] control for [param lens_id], or `null` when unknown.
func get_lens_button(lens_id: String) -> Button:
	var norm: String = normalize_lens_id(lens_id)
	return _lens_buttons.get(norm, null) as Button


## Returns the localized display label (or compact Z4 `short_name` when [param short] is true) for [param lens_id].
func get_lens_label(lens_id: String, short: bool = false) -> String:
	var spec: Dictionary = get_lens_spec(lens_id)
	if spec.is_empty():
		return lens_id
	var field: String = "short_name" if short else "name"
	var fb: String = str(spec["fallback_short" if short else "fallback_name"])
	return _ml(str(spec["l10n_id"]), field, {}, fb)


## Returns the localized description string for [param lens_id].
func get_lens_description(lens_id: String) -> String:
	var spec: Dictionary = get_lens_spec(lens_id)
	if spec.is_empty():
		return ""
	return _ml(str(spec["l10n_id"]), "desc", {}, str(spec["fallback_desc"]))


## Opens the popover positioned cleanly above [param anchor_rect] and clamped inside viewport margins (`R-9`).
func open_popover(anchor_rect: Rect2 = Rect2(), viewport_size: Vector2 = Vector2.ZERO) -> void:
	_refresh_texts()
	_refresh_active_styles()
	_rebuild_legend_strip()
	visible = true
	var vp: Vector2 = viewport_size
	if vp.x <= 0.0 or vp.y <= 0.0:
		if is_inside_tree():
			vp = get_viewport_rect().size
		else:
			vp = Vector2(1280.0, 720.0)
	var max_w: float = maxf(360.0, vp.x - EDGE_MARGIN_PX * 2.0)
	var max_h: float = maxf(240.0, vp.y - EDGE_MARGIN_PX * 2.0 - Z4_CLEARANCE_PX)
	var target_w: float = minf(572.0, max_w)
	# Set target width first so autowrapped labels and HFlowContainer measure at the real width.
	size = Vector2(target_w, 0.0)
	var min_sz: Vector2 = get_combined_minimum_size()
	var pop_w: float = clampf(maxf(target_w, min_sz.x), 360.0, max_w)
	var pop_h: float = clampf(min_sz.y, 240.0, max_h)
	size = Vector2(pop_w, pop_h)
	var eff_sz: Vector2 = size
	var px: float
	var py: float
	if anchor_rect.size.x > 0.0 or anchor_rect.size.y > 0.0:
		px = anchor_rect.position.x + anchor_rect.size.x * 0.5 - eff_sz.x * 0.5
		py = anchor_rect.position.y - eff_sz.y - 8.0
	else:
		px = (vp.x - eff_sz.x) * 0.5
		py = vp.y - Z4_CLEARANCE_PX - eff_sz.y
	position = Vector2(
		clampf(px, EDGE_MARGIN_PX, maxf(EDGE_MARGIN_PX, vp.x - eff_sz.x - EDGE_MARGIN_PX)),
		clampf(py, EDGE_MARGIN_PX, maxf(EDGE_MARGIN_PX, vp.y - eff_sz.y - EDGE_MARGIN_PX))
	)
	var active_btn: Button = get_lens_button(_active_lens)
	if active_btn != null and is_inside_tree():
		active_btn.grab_focus()


## Closes the popover cleanly and emits [signal closed].
func close_popover() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


## Handles a key event (`Esc` closes cleanly). Returns true when consumed.
func handle_key_event(event: InputEventKey) -> bool:
	if not visible or event == null or not event.pressed:
		return false
	var kc: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if kc == KEY_ESCAPE:
		close_popover()
		return true
	if event.shift_pressed and not event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed:
		var mapped: String = lens_for_shift_keycode(kc)
		if mapped != "":
			_on_lens_pressed(mapped)
			return true
	return false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and (event as InputEventKey).pressed:
		if handle_key_event(event as InputEventKey):
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and (event as InputEventKey).pressed:
		if handle_key_event(event as InputEventKey):
			accept_event()


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_texts()
	_rebuild_legend_strip()


func _loc() -> Loc:
	return _loc_ref if _loc_ref != null else HudReadouts.default_loc()


func _ml(record_id: String, field: String = "name", params: Dictionary = {}, fallback: String = "") -> String:
	var l: Loc = _loc()
	if l != null and record_id != "":
		var hit: String = l.resolve_optional_data(L10N_DOMAIN, record_id, field)
		if hit != "":
			return l.substitute_tokens(hit, params) if not params.is_empty() else hit
	var tpl: String = fallback if fallback != "" else record_id
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


static func _load_icon(res_path: String) -> Texture2D:
	if _icon_cache.has(res_path):
		return _icon_cache[res_path] as Texture2D
	var tex: Texture2D = null
	if res_path != "" and ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	if tex == null:
		tex = PlaceholderArt.texture()
	_icon_cache[res_path] = tex
	return tex


func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.name = "RootVBox"
	root.add_theme_constant_override(&"separation", 6)
	add_child(root)

	# Header bar (rosewood + brass icon + title + close chrome button)
	var hdr := HBoxContainer.new()
	hdr.name = "HeaderRow"
	hdr.add_theme_constant_override(&"separation", 8)
	root.add_child(hdr)

	var hdr_icon := TextureRect.new()
	hdr_icon.name = "HeaderIcon"
	hdr_icon.texture = _load_icon(ICON_POPOVER_BTN)
	hdr_icon.custom_minimum_size = Vector2(22.0, 22.0)
	hdr_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hdr_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hdr_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr.add_child(hdr_icon)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override(&"separation", 1)
	hdr.add_child(title_col)

	_title_lbl = Label.new()
	_title_lbl.name = "TitleLabel"
	_title_lbl.add_theme_font_size_override(&"font_size", 15)
	_title_lbl.add_theme_color_override(&"font_color", BONE_BRIGHT)
	title_col.add_child(_title_lbl)

	_subtitle_lbl = Label.new()
	_subtitle_lbl.name = "SubtitleLabel"
	_subtitle_lbl.clip_text = true
	_subtitle_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_subtitle_lbl.add_theme_font_size_override(&"font_size", 11)
	_subtitle_lbl.add_theme_color_override(&"font_color", BONE_MUTED)
	title_col.add_child(_subtitle_lbl)

	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "X"
	_close_btn.focus_mode = Control.FOCUS_ALL
	_W.style_chrome_btn(_close_btn, Vector2(32.0, 32.0), false)
	_close_btn.pressed.connect(close_popover)
	hdr.add_child(_close_btn)

	# Thin brass divider
	var div1 := ColorRect.new()
	div1.custom_minimum_size = Vector2(0.0, 1.0)
	div1.color = Color(Illustrated.BRASS, 0.55)
	div1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(div1)

	# Group 1: Grand-Sim Strategic Lenses
	_group_grand_lbl = Label.new()
	_group_grand_lbl.name = "GroupGrandSimLabel"
	_group_grand_lbl.add_theme_font_size_override(&"font_size", 11)
	_group_grand_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	root.add_child(_group_grand_lbl)

	_grand_grid = GridContainer.new()
	_grand_grid.name = "GrandSimLensGrid"
	_grand_grid.columns = 2
	_grand_grid.add_theme_constant_override(&"h_separation", 6)
	_grand_grid.add_theme_constant_override(&"v_separation", 5)
	root.add_child(_grand_grid)

	# Group 2: Regional & Economic Lenses
	_group_regional_lbl = Label.new()
	_group_regional_lbl.name = "GroupRegionalLabel"
	_group_regional_lbl.add_theme_font_size_override(&"font_size", 11)
	_group_regional_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	root.add_child(_group_regional_lbl)

	_regional_grid = GridContainer.new()
	_regional_grid.name = "RegionalLensGrid"
	_regional_grid.columns = 2
	_regional_grid.add_theme_constant_override(&"h_separation", 6)
	_regional_grid.add_theme_constant_override(&"v_separation", 5)
	root.add_child(_regional_grid)

	for spec in LENS_SPECS:
		var target_grid: GridContainer = _grand_grid if str(spec["group"]) == GROUP_GRAND_SIM else _regional_grid
		_add_lens_button(target_grid, spec)

	# Compact active lens legend strip
	var legend_box := PanelContainer.new()
	legend_box.name = "LegendStripPanel"
	legend_box.add_theme_stylebox_override(
		&"panel",
		_W.sb(LEGEND_INSET_BG, Color(Illustrated.BRASS, 0.48), 1, 3, 8.0, 6.0)
	)
	root.add_child(legend_box)

	var leg_v := VBoxContainer.new()
	leg_v.add_theme_constant_override(&"separation", 4)
	legend_box.add_child(leg_v)

	_legend_title_lbl = Label.new()
	_legend_title_lbl.name = "LegendTitleLabel"
	_legend_title_lbl.add_theme_font_size_override(&"font_size", 11)
	_legend_title_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	leg_v.add_child(_legend_title_lbl)

	_legend_swatches = HFlowContainer.new()
	_legend_swatches.name = "LegendSwatches"
	_legend_swatches.custom_minimum_size = Vector2(390.0, 0.0)
	_legend_swatches.add_theme_constant_override(&"h_separation", 10)
	_legend_swatches.add_theme_constant_override(&"v_separation", 4)
	leg_v.add_child(_legend_swatches)

	_legend_desc_lbl = Label.new()
	_legend_desc_lbl.name = "LegendDescLabel"
	_legend_desc_lbl.custom_minimum_size = Vector2(390.0, 0.0)
	_legend_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend_desc_lbl.add_theme_font_size_override(&"font_size", 12)
	_legend_desc_lbl.add_theme_color_override(&"font_color", BONE_TEXT)
	leg_v.add_child(_legend_desc_lbl)

	# Footer hint
	_footer_lbl = Label.new()
	_footer_lbl.name = "FooterHintLabel"
	_footer_lbl.clip_text = true
	_footer_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_footer_lbl.add_theme_font_size_override(&"font_size", 11)
	_footer_lbl.add_theme_color_override(&"font_color", BONE_MUTED)
	root.add_child(_footer_lbl)


func _add_lens_button(parent_grid: GridContainer, spec: Dictionary) -> void:
	var lid: String = str(spec["id"])
	var btn := Button.new()
	btn.name = "LensBtn_%s" % lid
	btn.text = ""
	btn.toggle_mode = true
	btn.focus_mode = Control.FOCUS_ALL
	btn.custom_minimum_size = Vector2(198.0, 36.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.set_meta(&"lens_id", lid)

	var row := HBoxContainer.new()
	row.name = "ContentRow"
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8.0
	row.offset_right = -8.0
	row.offset_top = 3.0
	row.offset_bottom = -3.0
	row.add_theme_constant_override(&"separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)

	var icon_rect := TextureRect.new()
	icon_rect.name = "LensIcon"
	icon_rect.texture = _load_icon(str(spec["icon"]))
	icon_rect.custom_minimum_size = Vector2(20.0, 20.0)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon_rect)

	var name_lbl := Label.new()
	name_lbl.name = "LensName"
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.add_theme_font_size_override(&"font_size", 13)
	name_lbl.add_theme_color_override(&"font_color", BONE_TEXT)
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_lbl)

	var hk_panel := PanelContainer.new()
	hk_panel.name = "HotkeyPill"
	hk_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hk_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hk_panel.add_theme_stylebox_override(
		&"panel",
		_W.sb(HOTKEY_PILL_BG, Color(Illustrated.BRASS, 0.60), 1, 3, 5.0, 1.0)
	)
	row.add_child(hk_panel)

	var hk_lbl := Label.new()
	hk_lbl.name = "HotkeyTag"
	hk_lbl.text = str(spec["hotkey"])
	hk_lbl.add_theme_font_size_override(&"font_size", 10)
	hk_lbl.add_theme_color_override(&"font_color", BONE_MUTED)
	hk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hk_panel.add_child(hk_lbl)

	btn.pressed.connect(_on_lens_pressed.bind(lid))
	parent_grid.add_child(btn)

	_lens_buttons[lid] = btn
	_lens_name_labels[lid] = name_lbl
	_lens_hotkey_labels[lid] = hk_lbl
	_lens_icon_rects[lid] = icon_rect


func _on_lens_pressed(lens_id: String) -> void:
	var norm: String = normalize_lens_id(lens_id)
	_active_lens = norm
	_refresh_active_styles()
	lens_selected.emit(norm)
	close_popover()


func _refresh_texts() -> void:
	if _title_lbl != null:
		_title_lbl.text = _ml("popover_title", "name", {}, "Strategic Map Lenses")
	if _subtitle_lbl != null:
		_subtitle_lbl.text = _ml("popover_subtitle", "name", {}, "Select a lens or press Shift+1 through Shift+0")
	if _close_btn != null:
		var close_s: String = _ml("btn_close", "name", {}, "Close")
		_close_btn.accessibility_name = close_s
		TooltipLayer.set_tip(_close_btn, close_s)
	if _group_grand_lbl != null:
		_group_grand_lbl.text = _ml("group_grand_sim", "name", {}, "GRAND-SIM STRATEGIC LENSES")
	if _group_regional_lbl != null:
		_group_regional_lbl.text = _ml("group_regional", "name", {}, "REGIONAL & ECONOMIC LENSES")
	if _legend_title_lbl != null:
		_legend_title_lbl.text = _ml("legend_header", "name", {}, "Active Lens Legend")
	if _footer_lbl != null:
		_footer_lbl.text = _ml("footer_hint", "name", {}, "Hotkeys: Shift+1 to Shift+0 · Esc to close")

	for spec in LENS_SPECS:
		var lid: String = str(spec["id"])
		var label_txt: String = _ml(str(spec["l10n_id"]), "name", {}, str(spec["fallback_name"]))
		var desc_txt: String = _ml(str(spec["l10n_id"]), "desc", {}, str(spec["fallback_desc"]))
		var hk: String = str(spec["hotkey"])
		var nl: Label = _lens_name_labels.get(lid, null) as Label
		if nl != null:
			nl.text = label_txt
		var btn: Button = _lens_buttons.get(lid, null) as Button
		if btn != null:
			btn.accessibility_name = "%s (%s)" % [label_txt, hk]
			TooltipLayer.set_tip(
				btn,
				{
					"id": "lens_popover:%s" % lid,
					"title": "%s (%s)" % [label_txt, hk],
					"lines": [desc_txt],
				}
			)


func _refresh_active_styles() -> void:
	var inactive_norm := _W.sb(ROSEWOOD_INACTIVE, Color(Illustrated.BRASS, 0.52), 1, 4, 4.0, 2.0)
	var inactive_hov := _W.sb(ROSEWOOD_HOVER, Illustrated.BRASS, 1, 4, 4.0, 2.0)
	var inactive_prs := _W.sb(ROSEWOOD_PRESSED, Illustrated.BRASS, 1, 4, 4.0, 2.0)

	var active_norm := _W.sb(BURNISHED_ACTIVE, GILT_HIGHLIGHT, 2, 4, 4.0, 2.0)
	var active_hov := _W.sb(BURNISHED_ACTIVE_HOV, GILT_HIGHLIGHT, 2, 4, 4.0, 2.0)
	var active_prs := _W.sb(BURNISHED_ACTIVE, GILT_HIGHLIGHT, 2, 4, 4.0, 2.0)

	for spec in LENS_SPECS:
		var lid: String = str(spec["id"])
		var is_act: bool = lid == _active_lens
		var btn: Button = _lens_buttons.get(lid, null) as Button
		if btn != null:
			btn.set_pressed_no_signal(is_act)
			if is_act:
				_W.apply_btn_styles(btn, active_norm, active_hov, active_prs, null, true, {"all": BONE_BRIGHT}, 0, active_hov)
			else:
				_W.apply_btn_styles(btn, inactive_norm, inactive_hov, inactive_prs, null, true, {"all": BONE_TEXT}, 0, active_norm)
		var nl: Label = _lens_name_labels.get(lid, null) as Label
		if nl != null:
			nl.add_theme_color_override(&"font_color", BONE_BRIGHT if is_act else BONE_TEXT)
		var hkl: Label = _lens_hotkey_labels.get(lid, null) as Label
		if hkl != null:
			hkl.add_theme_color_override(&"font_color", GILT_HIGHLIGHT if is_act else BONE_MUTED)


func _rebuild_legend_strip() -> void:
	if _legend_swatches == null:
		return
	_W.clear(_legend_swatches)
	var swatches: Array[Dictionary] = _custom_legend if not _custom_legend.is_empty() else _default_swatches_for(_active_lens)
	var shown: int = mini(swatches.size(), 6)
	for i in shown:
		var sw: Dictionary = swatches[i]
		var col: Color = sw.get("color", Illustrated.BRASS) as Color if sw.get("color") is Color else Illustrated.BRASS
		var lbl_s: String = str(sw.get("label", ""))
		if lbl_s == "":
			continue
		var item := HBoxContainer.new()
		item.add_theme_constant_override(&"separation", 5)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(11.0, 11.0)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override(&"panel", _W.sb(col, Color(Illustrated.BRASS, 0.80), 1, 2))
		item.add_child(chip)
		var txt := Label.new()
		txt.text = lbl_s
		txt.add_theme_font_size_override(&"font_size", 11)
		txt.add_theme_color_override(&"font_color", BONE_TEXT)
		txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(txt)
		_legend_swatches.add_child(item)

	if _legend_desc_lbl != null:
		var spec: Dictionary = get_lens_spec(_active_lens)
		if not spec.is_empty():
			var leg_txt: String = _ml(str(spec["l10n_id"]), "legend", {}, str(spec["fallback_desc"]))
			_legend_desc_lbl.text = leg_txt
		else:
			_legend_desc_lbl.text = ""


func _default_swatches_for(lens_id: String) -> Array[Dictionary]:
	match lens_id:
		"sect_realms":
			return [
				{"color": Color("#E8C166"), "label": _ml("ui.map_lens.legend.great_power", "name", {}, "Great Power (Top 6)")},
				{"color": Color("#247BA0"), "label": _ml("ui.map_lens.legend.sect_territory", "name", {}, "Sect Territory")},
			]
		"live_dramas":
			return [
				{"color": Color("#CC79A7") if _colourblind else Color("#7B3FA0"), "label": _ml("ui.map_lens.legend.active_arc", "name", {}, "Active Drama Arc")},
				{"color": Color("#E69F00") if _colourblind else Color("#D48A1E"), "label": _ml("ui.map_lens.legend.duel_hotspot", "name", {}, "Duel Hotspot")},
				{"color": Color("#D55E00") if _colourblind else Color("#C93B2B"), "label": _ml("pin_war", "name", {}, "Active Sect War Front")},
				{"color": Color("#0072B2") if _colourblind else Color("#1D6FA5"), "label": _ml("ui.map_lens.legend.active_milestone", "name", {}, "Active Ambition")},
			]
		"titans_relics":
			var tr_pal: Dictionary = MapView.titans_relics_palette(_colourblind)
			return [
				{"id": "ht_titan", "color": tr_pal["ht_titan"], "label": _ml("ui.map_lens.legend.soul_formation_titan", "name", {}, "Deity Transformation Titan")},
				{"id": "na_titan", "color": tr_pal["na_titan"], "label": _ml("ui.map_lens.legend.nascent_soul", "name", {}, "Nascent Soul")},
				{"id": "relic", "color": tr_pal["relic"], "label": _ml("ui.map_lens.legend.legendary_relic", "name", {}, "Legendary Relic")},
				{"id": "relic_lure", "color": tr_pal["relic_lure"], "label": _ml("ui.map_lens.legend.relic_lure", "name", {}, "Relic Lure")},
			]
		"legacy_ruins":
			return [
				{"color": Color("#D55E00") if _colourblind else Color("#84191B"), "label": _ml("ui.map_lens.legend.permanent_ruin", "name", {}, "Permanent Ruin")},
				{"color": Color("#F0E442") if _colourblind else Color("#8E6B3E"), "label": _ml("ui.map_lens.legend.scarred_landmark", "name", {}, "Scarred Landmark")},
				{"color": Color("#56B4E9") if _colourblind else Color("#247BA0"), "label": _ml("ui.map_lens.legend.lineage_seat", "name", {}, "Dao Lineage Seat")},
			]
		"development":
			return [
				{"color": Color("#D4AF5A"), "label": _ml("lens_development", "name", {}, "Development")},
			]
		"goods":
			var pal: Dictionary = MapView.goods_palette(_colourblind)
			return [
				{"color": pal.get("herb", Color("#36A864")), "label": _ml("lens_goods", "name", {}, "Trade Goods")},
			]
		"diplomatic_war":
			return [
				{"color": Color("#D55E00") if _colourblind else Color("#A62626"), "label": _ml("lens_diplomatic_war", "name", {}, "Diplomatic & War")},
			]
		"market_auctions":
			return [
				{"color": Color("#E69F00") if _colourblind else Color("#C9962B"), "label": _ml("lens_market_auctions", "name", {}, "Market & Auctions")},
			]
		"qi_danger":
			return [
				{"color": Color("#009E73") if _colourblind else Color("#2C8A6D"), "label": _ml("lens_qi_danger", "name", {}, "Spirit Qi & Danger")},
			]
		_:
			return [
				{"color": Color("#6B5A32"), "label": _ml("lens_terrain", "name", {}, "Terrain")},
			]
