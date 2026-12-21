class_name TextPanel
extends PanelContainer
## Z6 illustrated side panel over the left of the map (design/ux/hud.md, Layout Zones): renders Place Details, Market,
## People Here, and generic lore/text panels in the Rosewood & Brass parchment aesthetic matching ProvinceWindow,
## SectWindow, and PlacesPanel. Display only: never mutates game state; emits signals for all user actions.
## Preserves the legacy [method open_panel] / [method close_panel] / [signal closed] contract used by MapScreen while
## also providing rich structured entry points ([method open_place_details], [method open_market], [method open_people_here]).

## The panel was closed.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")
const _LandPlate := preload("res://src/ui/windows/place_land_plate.gd")

var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal closed
## The player requested travel to [param place_id] (Place Details primary action).
signal travel_requested(place_id: String)
## Generic command request matching GameWindow ([param action], [param args]).
signal action_requested(action: String, args: Array)
## The player clicked Buy or Sell on a market good ([param action] is "buy" or "sell").
signal trade_requested(action: String, item_id: String, qty: int)
## The player clicked a person's name link or Inspect button.
signal person_requested(person_id: String)
## The player clicked Practice fight on a person card.
signal practice_fight_requested(person_id: String)
## The player toggled Pin on a person card.
signal pin_toggled(person_id: String, pinned: bool)
## The player activated an inline high-contrast link ([param kind] e.g. "sect", "region", "place", "person").
signal link_activated(kind: String, target_id: String)

const KIND_LABELS := {
	"great_seat": "Great seat",
	"minor_seat": "Minor seat",
	"sect_hall": "Sect hall",
	"city": "City",
	"town": "Town",
	"village": "Village",
	"market": "Market",
	"mine": "Mine",
	"ruin": "Ruin",
	"peak": "Peak",
	"spirit_vein": "Spirit vein",
	"hot_spring": "Hot spring",
	"lake": "Lake",
	"forest": "Forest",
	"beast_lair": "Beast lair",
	"gorge": "Gorge",
	"volcano": "Volcano",
	"lava_vent": "Lava vent",
	"lightning_wood": "Lightning wood",
	"island": "Island",
	"wilderness_tile": "Wilderness tile",
	"water_tile": "Water tile",
}

const WELL_BG := Color("#D4C39B")
const CARD_BG := Color("#E5D7B4")
const ROSEWOOD_BG := Color("#2A1A12")
const ROSEWOOD_HOVER := Color("#3B251A")
const ROSEWOOD_PRESS := Color("#1C110B")
const JADE_BG := Color("#D3DFCE")
const JADE_INK := Color("#1E4D45")
const AMBER_BG := Color("#E4CE9C")
const AMBER_INK := Color("#6E4514")
const CINNABAR_BG := Color("#E6C5BC")
const LOCK_BG := Color("#DFC4B8")
const LOCK_RIM := Color("#84191B")
const SCROLL_THUMB := Color("#9E7C40")
const SCROLL_THUMB_HI := Color("#C9A25A")
const SCROLL_THUMB_DOWN := Color("#7D602E")

const ACTION_ICONS := {
	"travel": "sym_travel",
	"cultivate": "cult",
	"people": "bubble_people",
	"market": "bubble_market",
	"sect": "bubble_sect",
	"abode": "bubble_abode",
	"explore": "bubble_explore",
	"work": "bubble_work",
	"missions": "bubble_work",
	"province": "win_provinces",
	"provinces": "win_provinces",
	"refining": "sym_forge",
	"inspect": "win_character",
	"practice_fight": "status_combat",
	"pin": "status_star",
}

const POSITIVE_TIE_IDS := [
	"tie_kin", "tie_master", "tie_disciple", "tie_ket_nghia", "tie_dao_lu", "tie_companion", "tie_friend"
]
const NEGATIVE_TIE_IDS := ["tie_rival", "tie_enmity", "tie_feud"]

var _compact: bool = false
var _compact_explicit: bool = false
var _last_effective_compact: bool = false
var _colourblind: bool = false

## True when red-green colourblind palette is active (synced from MapScreen accessibility settings).
var colourblind: bool:
	get:
		return _colourblind
	set(value):
		set_colourblind(value)


## Updates red-green colourblind rendering in place and rebuilds active content when changed.
func set_colourblind(on: bool) -> void:
	if _colourblind == on:
		return
	_colourblind = on
	if _has_content:
		_rebuild_current()

## True in compact layouts (e.g. 1280×720): tightens spacing, banner height, medallions, and button padding so nothing
## overflows horizontally. When left unset, adapts automatically when anchored in a narrow (< 1500 px) viewport.
var compact: bool:
	get:
		return _compact
	set(value):
		_compact_explicit = true
		if _compact != value:
			_compact = value
			_apply_compact()
			if _has_content:
				_rebuild_current()

var _outer := VBoxContainer.new()
var _head_row := HBoxContainer.new()
var _title := Label.new()
var _header_badges := HBoxContainer.new()
var _close_button := Button.new()
var _head_rule := ColorRect.new()
var _scroll := ScrollContainer.new()
var _scroll_pad := MarginContainer.new()
var _body_host := VBoxContainer.new()
var _footer_rule := ColorRect.new()
var _footer := HFlowContainer.new()

var _opener: Control = null
var _has_content: bool = false
var _mode: String = "text"
var _title_text: String = ""
var _locked: bool = false
var _last_lines: Array = []
var _last_image: Texture2D = null
var _last_payload: Dictionary = {}
var _first_focus_target: Control = null
var _scroll_reset_token: int = 0
var _initial_focus_pending: bool = false
var _lightbox_layer: CanvasLayer = null
var _lightbox_return_focus: Control = null
var _banner_ref: Control = null


func _init() -> void:
	visible = false
	_outer.name = "TextPanelRoot"
	_UI.ctl(_outer, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_outer.add_theme_constant_override("separation", 6)
	add_child(_outer)
	_head_row.name = "HeaderRow"
	_head_row.add_theme_constant_override("separation", 6)
	_outer.add_child(_head_row)
	_title.name = "TitleLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.theme_type_variation = &"HeadingLabel"
	_title.clip_text = true
	_head_row.add_child(_title)
	_header_badges.name = "HeaderBadges"
	_header_badges.add_theme_constant_override("separation", 4)
	_header_badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_head_row.add_child(_header_badges)
	_close_button.name = "CloseButton"
	_close_button.text = "×"
	_UI.ctl(_close_button, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	_style_chrome_button(_close_button)
	_close_button.pressed.connect(close_panel)
	_head_row.add_child(_close_button)
	_head_rule.name = "HeaderRule"
	_head_rule.color = Color(Illustrated.BRASS_DIM, 0.58)
	_head_rule.custom_minimum_size = Vector2(0, 1)
	_outer.add_child(_head_rule)
	_scroll.name = "BodyScroll"
	_UI.ctl(_scroll, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.clip_contents = true
	_scroll.follow_focus = false
	_scroll.focus_mode = Control.FOCUS_ALL
	_style_scrollbar(_scroll.get_v_scroll_bar())
	_outer.add_child(_scroll)
	_scroll_pad.name = "BodyScrollPad"
	_scroll_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_pad.add_theme_constant_override("margin_bottom", 12)
	_scroll.add_child(_scroll_pad)
	_body_host.name = "BodyHost"
	_body_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_host.add_theme_constant_override("separation", 6)
	_scroll_pad.add_child(_body_host)
	_footer_rule.name = "FooterRule"
	_footer_rule.color = Color(Illustrated.SEPIA, 0.58)
	_UI.ctl(_footer_rule, {"min": Vector2(0, 1), "vis": false})
	_outer.add_child(_footer_rule)
	_footer.name = "FooterActions"
	_footer.add_theme_constant_override("h_separation", 8)
	_footer.add_theme_constant_override("v_separation", 4)
	_footer.visible = false
	_outer.add_child(_footer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and not _compact_explicit:
		var eff: bool = _effective_compact()
		if eff != _last_effective_compact:
			_apply_compact()
			if visible and _has_content:
				_rebuild_current()


# --- Public API ------------------------------------------------------------------------------------------------------


## Opens the panel with [param title] and [param lines]; [param opener] gets focus back on close.
## [param image] (optional) shows as a framed hero banner for Place Details. Automatically detects Place Details,
## Market, and People Here panels from [param title] / [param lines] and renders the Rosewood & Brass layout.
func open_panel(title: String, lines: Array, opener: Control = null, image: Texture2D = null) -> void:
	_opener = opener
	_title_text = sanitize_text(title)
	_last_lines = lines.duplicate(true)
	_last_image = image
	_has_content = true
	_mode = _detect_mode(_title_text, _last_lines, image)
	match _mode:
		"place":
			_last_payload = _parse_place_lines(_title_text, _last_lines, image)
		"market":
			_last_payload = _parse_market_lines(_title_text, _last_lines)
		"people":
			_last_payload = _parse_people_lines(_title_text, _last_lines)
		_:
			_last_payload = {"title": _title_text, "lines": _last_lines}
	_locked = bool(_last_payload.get("locked", false))
	_apply_compact()
	_rebuild_current()
	visible = true
	_focus_first()


## Opens the rich Place Details view from a structured [param place] dictionary.
## Expected optional keys: id, name, name_han, gloss, kind, region, region_id, holder, holder_id, overview, lore,
## look, history, stats (Array or Dictionary), links, density, land_match, danger, climate, biome, tile, route_seasons,
## route_hops, teleport_fee, site, layer3, shares, here, locked, lock_reason, primary_label, primary_action,
## secondary_actions, continent_id, image.
func open_place_details(place: Dictionary, opener: Control = null, image: Texture2D = null) -> void:
	_opener = opener
	_mode = "place"
	_last_payload = place.duplicate(true)
	_last_image = image if image != null else (place.get("image") as Texture2D)
	if _last_image == null and place.has("continent_id"):
		_last_image = PortraitPicker.place_painting(int(place.get("continent_id", -1)))
	_title_text = sanitize_text(str(place.get("title", place.get("name", _t("ui.map.place")))))
	_locked = bool(place.get("locked", false))
	if place.has("colourblind"):
		_colourblind = bool(place.get("colourblind", _colourblind))
	_has_content = true
	_apply_compact()
	_rebuild_current()
	visible = true
	_focus_first()


## Opens the rich Market view from a structured [param market] dictionary.
## Expected optional keys: title, place_name, trader, trader_context, spirit_stones, locked, lock_reason, notice,
## buy_goods (or goods / stock), sell_goods.
func open_market(market: Dictionary, opener: Control = null) -> void:
	_opener = opener
	_mode = "market"
	_last_payload = market.duplicate(true)
	_last_image = null
	_title_text = sanitize_text(str(market.get("title", _t("ui.map.market"))))
	_locked = bool(market.get("locked", false))
	_has_content = true
	_apply_compact()
	_rebuild_current()
	visible = true
	_focus_first()


## Opens the rich People Here view from either a structured Dictionary ({title, place_name, subtitle, locked, people})
## or an Array of person Dictionaries ([{id, name, realm_label, sect, stance, attitude, met, pinned, portrait, ...}]).
func open_people_here(data: Variant, opener: Control = null) -> void:
	_opener = opener
	_mode = "people"
	if data is Array:
		_last_payload = {"title": _t("ui.map.people_here"), "people": (data as Array).duplicate(true)}
	elif data is Dictionary:
		_last_payload = (data as Dictionary).duplicate(true)
	else:
		_last_payload = {"title": _t("ui.map.people_here"), "people": []}
	_last_image = null
	_title_text = sanitize_text(str(_last_payload.get("title", _t("ui.map.people_here"))))
	_locked = bool(_last_payload.get("locked", false))
	_has_content = true
	_apply_compact()
	_rebuild_current()
	visible = true
	_focus_first()


func _input(event: InputEvent) -> void:
	if is_lightbox_open() and event is InputEventKey and event.is_pressed() and not event.is_echo():
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			close_lightbox()
			if get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
	if visible and not _initial_focus_pending and event is InputEventKey and event.is_pressed():
		_scroll.follow_focus = true


## Returns true when the full-size place painting lightbox overlay is open.
func is_lightbox_open() -> bool:
	return _lightbox_layer != null and is_instance_valid(_lightbox_layer) and _lightbox_layer.visible


## Opens a centered full-size 16:9 lightbox overlay for the current place painting.
func open_lightbox() -> void:
	if _last_image == null:
		return
	if _lightbox_layer == null or not is_instance_valid(_lightbox_layer):
		_lightbox_layer = CanvasLayer.new()
		_lightbox_layer.name = "PlaceLightboxLayer"
		_lightbox_layer.layer = 900
		_lightbox_layer.follow_viewport_enabled = false
		add_child(_lightbox_layer)
	_clear_children(_lightbox_layer)
	_lightbox_return_focus = _banner_ref if (_banner_ref != null and is_instance_valid(_banner_ref)) else null

	var root := Control.new()
	root.name = "PlaceLightbox"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_lightbox_layer.add_child(root)

	var scrim := ColorRect.new()
	scrim.name = "LightboxScrim"
	scrim.color = Color(0.04, 0.03, 0.02, 0.84)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.gui_input.connect(
		func(ev: InputEvent):
			if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
				if (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
					scrim.accept_event()
					close_lightbox()
	)
	root.add_child(scrim)

	var center := CenterContainer.new()
	center.name = "LightboxCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var vp: Vector2 = get_viewport_rect().size if is_inside_tree() else Vector2(1280.0, 720.0)
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280.0, 720.0)
	var max_w: float = maxf(320.0, vp.x * 0.84 - 32.0)
	var max_h: float = maxf(180.0, vp.y * 0.78 - 96.0)
	var art_w: float = floorf(minf(max_w, max_h * (16.0 / 9.0)))
	var art_h: float = floorf(art_w * (9.0 / 16.0))

	var card := _UI.panel(
		center,
		Illustrated.box(Color("#1E120C"), Illustrated.BRASS, 2, 10.0, 4),
		"PlaceLightboxCard",
		false
	)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var col := _UI.vbox(card, 8, "LightboxContent", true)

	var hdr := _UI.hbox(col, 8, "LightboxHeader", true)
	var title_box := _UI.vbox(hdr, 1, "LightboxTitleBox", true)
	var place_name: String = sanitize_text(str(_last_payload.get("name", _title_text)))
	var name_han: String = sanitize_text(str(_last_payload.get("name_han", "")))
	var gloss: String = sanitize_text(str(_last_payload.get("gloss", "")))
	_UI.wlbl(title_box, place_name, 20, Illustrated.BONE, &"WoodHeading", "LightboxTitle", true)
	if name_han != "" or gloss != "":
		var sub_txt: String = name_han + ((" · " + gloss) if (name_han != "" and gloss != "") else gloss)
		_UI.wlbl(title_box, sub_txt, 13, Color(Illustrated.BONE, 0.80), &"WoodLabel", "LightboxSubtitle", true)
	var close_btn := Button.new()
	close_btn.name = "LightboxCloseButton"
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(30, 30)
	_UI.ctl(close_btn, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	_style_chrome_button(close_btn)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	close_btn.pressed.connect(close_lightbox)
	hdr.add_child(close_btn)

	var frame := _UI.panel(
		col,
		Illustrated.box(Color("#140D08"), Illustrated.BRASS, 2, 2.0, 2),
		"LightboxArtFrame",
		false
	)
	frame.custom_minimum_size = Vector2(art_w + 4.0, art_h + 4.0)
	frame.clip_contents = true
	var art := TextureRect.new()
	art.name = "LightboxArt"
	art.texture = _last_image
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.custom_minimum_size = Vector2(art_w, art_h)
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(art)

	var cap_row := _UI.hbox(col, 8, "LightboxCaptionRow", true)
	var bits: PackedStringArray = []
	var kind_s: String = _human_kind(str(_last_payload.get("kind", "")))
	if kind_s != "":
		bits.append(kind_s)
	var prov_s: String = sanitize_text(str(_last_payload.get("province_name", "")))
	if prov_s != "":
		bits.append(prov_s)
	var reg_s: String = sanitize_text(str(_last_payload.get("region", "")))
	if reg_s != "":
		bits.append(reg_s)
	var hold_s: String = sanitize_text(str(_last_payload.get("holder", "")))
	if hold_s != "":
		bits.append(_t("ui.places.held_by", {"p0": hold_s}))
	var cap_lbl := _UI.wlbl(
		cap_row,
		" · ".join(bits) if not bits.is_empty() else place_name,
		13,
		Color(Illustrated.BONE, 0.86),
		&"WoodLabel",
		"LightboxCaption",
		true
	)
	cap_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var hint_lbl := _UI.lbl(
		cap_row,
		_t_dyn("Click outside or press Esc to close"),
		12,
		Color(Illustrated.BONE, 0.65),
		false,
		&"WoodLabel",
		"LightboxHint"
	)
	hint_lbl.size_flags_horizontal = Control.SIZE_SHRINK_END
	hint_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_lightbox_layer.visible = true
	if close_btn.is_inside_tree() and close_btn.is_visible_in_tree():
		close_btn.grab_focus()


## Dismisses the full-size painting lightbox overlay and restores focus to the hero banner.
func close_lightbox() -> void:
	if _lightbox_layer == null or not is_instance_valid(_lightbox_layer):
		return
	var was_open: bool = _lightbox_layer.visible
	_lightbox_layer.visible = false
	if was_open and _lightbox_return_focus != null and is_instance_valid(_lightbox_return_focus):
		if _lightbox_return_focus.is_inside_tree() and _lightbox_return_focus.is_visible_in_tree():
			_lightbox_return_focus.grab_focus()
	_lightbox_return_focus = null


## Closes the panel and returns focus to its opener.
func close_panel() -> void:
	close_lightbox()
	if not visible:
		return
	_initial_focus_pending = false
	_scroll.follow_focus = false
	visible = false
	if _opener != null and is_instance_valid(_opener):
		_opener.grab_focus()
	closed.emit()


## Refreshes panel chrome and active content in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	_UI.ctl(_close_button, {"a11y": _t("ui.focus.close"), "tip": _t("ui.focus.close_esc")})
	if _has_content:
		_rebuild_current()


## Returns the active display mode ("place", "market", "people", or "text").
func mode() -> String:
	return _mode


## Returns the current sanitized header title.
func title_text() -> String:
	return _title.text


## Returns true when the currently displayed panel is marked locked (look-only).
func is_locked() -> bool:
	return _locked


## Collects visible plain text inside the scrolling body (useful for tests and screen-reader checks).
func body_text() -> String:
	var parts: PackedStringArray = []
	_collect_plain_text(_body_host, parts)
	return "\n".join(parts)


## Sanitizes raw OS lock, warning, and status emoji into crisp themed text tags (zero raw OS emoji).
static func sanitize_text(raw: String) -> String:
	var s: String = raw
	var vs16: String = String.chr(0xFE0F)
	s = s.replace(String.chr(0x1F512), "[Locked]")
	s = s.replace(String.chr(0x1F513), "[Unlocked]")
	s = s.replace(String.chr(0x26A0) + vs16, "[Warning]")
	s = s.replace(String.chr(0x26A0), "[Warning]")
	s = s.replace(String.chr(0x1F6AB), "[Blocked]")
	s = s.replace(String.chr(0x2757) + vs16, "[Alert]")
	s = s.replace(String.chr(0x2757), "[Alert]")
	s = s.replace(String.chr(0x1F4B0), "")
	s = s.replace(String.chr(0x2694) + vs16, "")
	s = s.replace(String.chr(0x2694), "")
	s = s.replace(String.chr(0x1F4CD), "")
	return s.strip_edges() if raw == raw.strip_edges() else s


# --- Compact / Layout Plumbing ---------------------------------------------------------------------------------------


func _effective_compact() -> bool:
	if _compact_explicit:
		return _compact
	return (
		is_inside_tree()
		and anchor_right > 0.0
		and get_viewport_rect().size.x > 0.0
		and get_viewport_rect().size.x < 1500.0
	)


func _apply_compact() -> void:
	var c: bool = _effective_compact()
	_last_effective_compact = c
	_outer.add_theme_constant_override("separation", 4 if c else 6)
	_head_row.add_theme_constant_override("separation", 4 if c else 6)
	_body_host.add_theme_constant_override("separation", 4 if c else 6)
	_footer.add_theme_constant_override("h_separation", 6 if c else 8)
	_footer.add_theme_constant_override("v_separation", 4)
	_close_button.custom_minimum_size = Vector2(30, 30)
	_title.add_theme_font_size_override("font_size", 18 if c else 22)


func _rebuild_current() -> void:
	close_lightbox()
	_banner_ref = null
	_clear_children(_header_badges)
	_clear_children(_body_host)
	_clear_children(_footer)
	_footer.visible = false
	_footer_rule.visible = false
	_first_focus_target = null
	_title.text = _title_text
	_scroll.follow_focus = false
	_scroll.scroll_vertical = 0
	match _mode:
		"place":
			_build_place_details(_last_payload, _last_image)
		"market":
			_build_market(_last_payload)
		"people":
			_build_people_here(_last_payload)
		_:
			_build_generic_text(_last_payload)


func _focus_first() -> void:
	_scroll_reset_token += 1
	_initial_focus_pending = true
	_scroll.follow_focus = false
	_scroll.scroll_vertical = 0
	var token: int = _scroll_reset_token
	if is_inside_tree():
		_focus_initial_deferred.call_deferred(token)
	else:
		_initial_focus_pending = false


func _focus_initial_deferred(token: int) -> void:
	if token != _scroll_reset_token or not is_inside_tree() or not visible:
		return
	_scroll.follow_focus = false
	var target: Control = (
		_first_focus_target if (_first_focus_target != null and is_instance_valid(_first_focus_target)) else _scroll
	)
	if target != null and is_instance_valid(target) and target.is_inside_tree() and target.is_visible_in_tree():
		target.grab_focus()
	_scroll.scroll_vertical = 0
	_finish_initial_scroll_reset.call_deferred(token)


func _finish_initial_scroll_reset(token: int) -> void:
	if token != _scroll_reset_token or not is_inside_tree():
		return
	_scroll.scroll_vertical = 0
	_initial_focus_pending = false


# --- Mode 1: Place Details -------------------------------------------------------------------------------------------


func _build_place_details(place: Dictionary, image: Texture2D) -> void:
	var c: bool = _effective_compact()
	var place_id: String = str(place.get("id", ""))
	var place_name: String = sanitize_text(str(place.get("name", _title_text)))
	var name_han: String = sanitize_text(str(place.get("name_han", "")))
	var gloss: String = sanitize_text(str(place.get("gloss", "")))
	var kind_s: String = _human_kind(str(place.get("kind", "")))
	var region_s: String = sanitize_text(str(place.get("region", "")))
	var region_id: String = str(place.get("region_id", ""))
	var holder_s: String = sanitize_text(str(place.get("holder", "")))
	var holder_id: String = str(place.get("holder_id", ""))
	var province_id: int = int(place.get("province_id", 0))
	var province_name: String = sanitize_text(str(place.get("province_name", "")))
	var is_here: bool = bool(place.get("here", false))
	var is_locked_flag: bool = bool(place.get("locked", false))
	var lock_reason: String = sanitize_text(
		str(place.get("lock_reason", _t("ui.text_panel.locked_while_an_event_waits_look_only")))
	)
	if place_name != "" and (_title_text == _t("ui.map.place") or _title_text == ""):
		_title.text = place_name
	if is_here:
		_header_badges.add_child(
			_make_pill(
				"HereHeaderPill", _t("ui.places.here"), Illustrated.CINNABAR, Illustrated.BRASS, Illustrated.BONE, c
			)
		)
	if is_locked_flag:
		_header_badges.add_child(_make_locked_badge("HeaderLockedBadge", lock_reason, c))
	var g: VBoxContainer = _make_ground(_body_host, c)

	# 1) Unobstructed 16:9 hero illustration banner ABOVE carved rosewood identity plate (or cartouche fallback).
	if image != null:
		var group := _UI.vbox(g, 0, "PlaceBannerGroup", true)
		var base_banner_h: float = 196.0 if c else 265.0
		var banner: PanelContainer = Illustrated.framed(image, Vector2(0, base_banner_h), "", false, _loc(), true, false)
		banner.name = "PlaceBanner"
		var bsb := _UI.sb(Color("#1A110B"), Illustrated.BRASS, 0, 0, 2.0)
		bsb.border_width_top = 2
		bsb.border_width_left = 2
		bsb.border_width_right = 2
		bsb.border_width_bottom = 1
		bsb.corner_radius_top_left = 3
		bsb.corner_radius_top_right = 3
		bsb.corner_radius_bottom_left = 0
		bsb.corner_radius_bottom_right = 0
		banner.add_theme_stylebox_override("panel", bsb)
		banner.custom_minimum_size = Vector2(0, base_banner_h)
		banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		banner.clip_contents = true
		banner.mouse_filter = Control.MOUSE_FILTER_STOP
		banner.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		banner.focus_mode = Control.FOCUS_ALL
		banner.accessibility_name = place_name + " — " + _t_dyn("Click to view full painting")
		TooltipLayer.set_tip(banner, _t_dyn("Click to view full painting"))
		TooltipLayer.set_clickable(banner, true)
		var art: TextureRect = banner.find_child("Art", false, false) as TextureRect
		if art != null:
			art.custom_minimum_size = Vector2.ZERO
			art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			art.size_flags_vertical = Control.SIZE_EXPAND_FILL
			art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.resized.connect(
			func():
				var inner_w: float = maxf(0.0, banner.size.x - 4.0)
				if inner_w > 40.0:
					var target_h: float = clampf(roundf(inner_w * 9.0 / 16.0) + 4.0, 176.0, 420.0)
					if absf(banner.custom_minimum_size.y - target_h) >= 1.5:
						banner.custom_minimum_size.y = target_h
		)
		banner.gui_input.connect(
			func(ev: InputEvent):
				if ev is InputEventMouseButton:
					var mb := ev as InputEventMouseButton
					if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
						banner.accept_event()
						open_lightbox()
				elif ev is InputEventKey:
					var ke := ev as InputEventKey
					if ke.pressed and not ke.echo and ke.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
						banner.accept_event()
						open_lightbox()
		)
		_banner_ref = banner
		group.add_child(banner)

		var plate := _UI.panel(null, null, "BannerPlate", true)
		var psb := _UI.sb(ROSEWOOD_BG, Illustrated.BRASS, 0, 0, 6.0 if c else 8.0, 5.0 if c else 7.0)
		psb.border_width_top = 1
		psb.border_width_left = 2
		psb.border_width_right = 2
		psb.border_width_bottom = 2
		psb.corner_radius_top_left = 0
		psb.corner_radius_top_right = 0
		psb.corner_radius_bottom_left = 3
		psb.corner_radius_bottom_right = 3
		plate.add_theme_stylebox_override("panel", psb)
		var pc := _UI.vbox(plate, 2 if c else 4)
		_fill_place_identity_block(
			pc,
			place_name,
			name_han,
			gloss,
			kind_s,
			region_s,
			region_id,
			holder_s,
			holder_id,
			is_here,
			is_locked_flag,
			lock_reason,
			true,
			c,
			province_name,
			province_id
		)
		group.add_child(plate)
	else:
		var cc := _UI.panel_vbox(
			g,
			Illustrated.box(ROSEWOOD_BG, Illustrated.BRASS, 2, 7.0 if c else 10.0, 3),
			3 if c else 5,
			"PlaceCartouche",
			true
		)
		_fill_place_identity_block(
			cc,
			place_name,
			name_han,
			gloss,
			kind_s,
			region_s,
			region_id,
			holder_s,
			holder_id,
			is_here,
			is_locked_flag,
			lock_reason,
			true,
			c,
			province_name,
			province_id
		)

	# 2) Recessed parchment Overview card (1px sepia hairline #7A5C38).
	var overview_paras: PackedStringArray = _extract_overview_paragraphs(place)
	if not overview_paras.is_empty():
		var ov_col: VBoxContainer = _make_section_card(g, "OverviewCard", _t("ui.text_panel.overview"), c, "sym_scroll")
		for para in overview_paras:
			ov_col.add_child(_make_body_rtxt(para, Illustrated.INK, c))

	# 3) Recessed parchment Stats & Land card — Imperial Cartographer's Geomantic Plate (1px sepia hairline #7A5C38).
	var land_norm: Dictionary = _LandPlate.normalize_place_land(place)
	var extra_rows: Array = Array(land_norm.get("extra_stats", []))
	var links: Array = Array(place.get("links", []))
	var has_land_content: bool = _LandPlate.has_any_content(land_norm)
	if has_land_content or not links.is_empty():
		var st_col: VBoxContainer = _make_section_card(g, "StatsCard", _t("ui.text_panel.land_stats"), c, "win_places")
		st_col.add_theme_constant_override("separation", 6 if c else 8)
		_LandPlate.build(st_col, land_norm, _loc(), _colourblind, c)
		for row in extra_rows:
			st_col.add_child(_make_stat_row(row, c))
		if not links.is_empty():
			if has_land_content:
				var lrule := ColorRect.new()
				lrule.color = Color(Illustrated.SEPIA, 0.45)
				lrule.custom_minimum_size = Vector2(0, 1)
				st_col.add_child(lrule)
			var link_flow := _UI.hflow(st_col, 8, 4, "PlaceLinks")
			for lk in links:
				if lk is Dictionary:
					var lk_lbl: String = sanitize_text(str(lk.get("label", "")))
					var lk_kind: String = str(lk.get("kind", "place"))
					var lk_id: String = str(lk.get("id", ""))
					if lk_lbl != "":
						link_flow.add_child(_make_link_button("PlaceLink_" + lk_id, lk_lbl, lk_kind, lk_id, false, c))

	# 4) Footer primary CommitButton (Travel here / Confirm) + optional secondary actions.
	var has_primary: bool = (
		place_id != "" or str(place.get("primary_label", "")) != "" or str(place.get("primary_action", "")) != ""
	)
	var secondary: Array = Array(place.get("secondary_actions", []))
	if has_primary or not secondary.is_empty():
		_footer_rule.visible = true
		_footer.visible = true
		if has_primary:
			var act_key: String = str(place.get("primary_action", "travel" if place_id != "" else "confirm"))
			var default_lbl: String = _t("ui.map.travel_here") if act_key == "travel" else _t("ui.dao_do.confirm")
			var base_lbl: String = sanitize_text(str(place.get("primary_label", default_lbl)))
			var btn := _UI.btn(
				null,
				(
					(base_lbl + " [" + _t("ui.common.locked") + "]")
					if is_locked_flag
					else (_t("ui.text_panel.you_are_here") if (is_here and act_key == "travel") else base_lbl)
				),
				Callable(),
				"PrimaryActionButton",
				&"CommitButton",
				Vector2.ZERO,
				null,
				is_locked_flag or (is_here and act_key == "travel"),
				13 if c else 15
			)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_set_btn_icon(btn, _action_icon_id(act_key), 16, 5)
			if is_locked_flag:
				TooltipLayer.set_tip(btn, lock_reason)
			elif is_here and act_key == "travel":
				TooltipLayer.set_tip(btn, _t("ui.text_panel.you_are_already_at_this_place"))
			btn.pressed.connect(
				func():
					if act_key == "travel" and place_id != "":
						travel_requested.emit(place_id)
					action_requested.emit(act_key, [place_id] if place_id != "" else [])
			)
			_footer.add_child(btn)
			if not btn.disabled and _first_focus_target == null:
				_first_focus_target = btn
		for sa in secondary:
			if sa is Dictionary:
				var s_locked: bool = is_locked_flag or bool(sa.get("locked", false))
				var s_lbl: String = sanitize_text(str(sa.get("label", _t("ui.text_panel.action"))))
				var s_act: String = str(sa.get("action", ""))
				var s_args: Array = Array(sa.get("args", []))
				var s_btn: Button = _UI.btn(
					_footer,
					(s_lbl + " [" + _t("ui.common.locked") + "]") if s_locked else s_lbl,
					func(): action_requested.emit(s_act, s_args),
					"SecondaryAction_" + s_act,
					&"",
					Vector2.ZERO,
					null,
					s_locked or bool(sa.get("disabled", false)),
					12 if c else 14
				)
				_set_btn_icon(s_btn, _action_icon_id(s_act), 16, 5)


func _fill_place_identity_block(
	parent: VBoxContainer,
	place_name: String,
	name_han: String,
	gloss: String,
	kind_s: String,
	region_s: String,
	region_id: String,
	holder_s: String,
	holder_id: String,
	is_here: bool,
	is_locked_flag: bool,
	lock_reason: String,
	on_dark: bool,
	c: bool,
	province_name: String = "",
	province_id: int = 0
) -> void:
	_UI.wlbl(
		parent,
		place_name,
		16 if c else 20,
		Illustrated.BONE if on_dark else Illustrated.INK,
		&"WoodHeading" if on_dark else &"HeadingLabel",
		"PlaceNameLabel"
	)
	if name_han != "" or gloss != "":
		_UI.wlbl(
			parent,
			name_han + ((" · " + gloss) if (name_han != "" and gloss != "") else gloss),
			12 if c else 14,
			Color(Illustrated.BONE, 0.86) if on_dark else Color(Illustrated.INK, 0.78),
			&"",
			"PlaceHanGloss"
		)
	var pills := _UI.hflow(parent, 4 if c else 6, 3, "PlaceIdentityPills")
	if kind_s != "":
		pills.add_child(_make_pill("KindPill", kind_s, Illustrated.PAPER_TILE, Illustrated.BRASS, Illustrated.INK, c))
	if province_name != "":
		if province_id > 0:
			var prov_pill := _make_link_pill(
				"ProvincePill", _t("ui.dyn.province") + ": " + province_name, "province", str(province_id), c
			)
			TooltipLayer.set_tip(prov_pill, _t_dyn("View Province") + ": " + province_name)
			pills.add_child(prov_pill)
		else:
			pills.add_child(
				_make_pill("ProvincePill", province_name, Illustrated.PAPER, Illustrated.SEPIA, Illustrated.INK, c)
			)
	if region_s != "":
		if region_id != "":
			pills.add_child(_make_link_pill("RegionPill", region_s, "region", region_id, c))
		else:
			pills.add_child(
				_make_pill("RegionPill", region_s, Illustrated.PAPER, Illustrated.SEPIA, Illustrated.INK, c)
			)
	if holder_s != "":
		if holder_id != "":
			pills.add_child(
				_make_link_pill("HolderPill", _t("ui.places.held_by", {"p0": holder_s}), "sect", holder_id, c)
			)
		else:
			pills.add_child(
				_make_pill(
					"HolderPill", _t("ui.places.held_by", {"p0": holder_s}), AMBER_BG, Illustrated.SEPIA, AMBER_INK, c
				)
			)
	if is_here:
		pills.add_child(
			_make_pill("HerePill", _t("ui.places.here"), Illustrated.CINNABAR, Illustrated.BRASS, Illustrated.BONE, c)
		)
	if is_locked_flag:
		pills.add_child(_make_locked_badge("PlaceLockedBadge", lock_reason, c))


# --- Mode 2: Market --------------------------------------------------------------------------------------------------


func _build_market(market: Dictionary) -> void:
	var c: bool = _effective_compact()
	var is_locked_flag: bool = bool(market.get("locked", false))
	var lock_reason: String = sanitize_text(
		str(market.get("lock_reason", _t("ui.text_panel.trading_is_locked_while_an_event_waits")))
	)
	var place_name: String = sanitize_text(str(market.get("place_name", "")))
	var trader: String = sanitize_text(str(market.get("trader", market.get("trader_context", ""))))
	var has_stones: bool = market.has("spirit_stones") and float(market.get("spirit_stones", -1.0)) >= 0.0
	var stones: float = float(market.get("spirit_stones", -1.0))
	var notice: String = sanitize_text(str(market.get("notice", "")))
	var buy_goods: Array = Array(market.get("buy_goods", market.get("goods", market.get("stock", []))))
	var sell_goods: Array = Array(market.get("sell_goods", []))
	if is_locked_flag:
		_header_badges.add_child(_make_locked_badge("HeaderLockedBadge", lock_reason, c))
	var total_goods: int = buy_goods.size() + sell_goods.size()
	if total_goods > 0:
		_header_badges.add_child(
			_make_pill(
				"MarketCountPill",
				_t("ui.text_panel.goods", {"p0": total_goods}),
				Illustrated.PAPER_TILE,
				Illustrated.SEPIA,
				Illustrated.INK,
				c
			)
		)
	var g: VBoxContainer = _make_ground(_body_host, c)

	# 1) Rosewood & Brass Header Summary (spirit stones purse + trader context).
	var header_card := _UI.panel(
		g, Illustrated.box(ROSEWOOD_BG, Illustrated.BRASS, 2, 7.0 if c else 10.0, 3), "MarketHeader", true
	)
	var hcol := _UI.vbox(header_card, 3 if c else 5)
	var top_flow := _UI.hflow(hcol, 8, 4)
	if has_stones:
		var purse := _UI.panel(
			top_flow,
			Illustrated.recess(Color("#1C120C"), Illustrated.BRASS, 1, 4.0 if c else 6.0, 3),
			"SpiritStonesBadge"
		)
		var purse_row := _UI.hbox(purse, 5, "SpiritStonesRow")
		var lt_tex: Texture2D = UiSymbols.tex("lt")
		if lt_tex != null:
			var lt_ic: TextureRect = _UI.tex_rect(
				purse_row, lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SpiritStonesIcon"
			)
			lt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lt_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.lbl(
			purse_row,
			_t("ui.text_panel.spirit_stones", {"p0": HudReadouts.stones_text(stones)}),
			13 if c else 15,
			Color("#F0D07A"),
			false,
			&"",
			"SpiritStonesLabel"
		)
	var context_bits: PackedStringArray = []
	if place_name != "":
		context_bits.append(place_name)
	if trader != "":
		context_bits.append(trader)
	_UI.wlbl(
		hcol,
		" · ".join(context_bits) if not context_bits.is_empty() else _t("ui.text_panel.local_exchange"),
		13 if c else 15,
		Illustrated.BONE,
		&"WoodLabel",
		"TraderContextLabel",
		true
	)
	var is_empty_market: bool = buy_goods.is_empty() and sell_goods.is_empty()
	if is_empty_market and notice != "":
		var kept_notes: PackedStringArray = []
		for nline in notice.split("\n"):
			if not nline.to_lower().contains("no stock seen yet"):
				kept_notes.append(nline)
		notice = "\n".join(kept_notes).strip_edges()
	if notice != "":
		var notice_box := _UI.panel(
			g,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.SEPIA, 1, 5.0 if c else 7.0, 2),
			"MarketNoticeCard",
			true
		)
		var nl := _make_body_label(notice, Color(Illustrated.INK, 0.88), c)
		nl.name = "MarketNoticeLabel"
		notice_box.add_child(nl)

	# 2) Scannable Buy / Stock goods in recessed parchment well.
	if not buy_goods.is_empty():
		var buy_title: String = (
			_t("ui.text_panel.for_sale") if bool(market.get("can_trade", true)) else _t("ui.text_panel.market_stock")
		)
		var buy_col: VBoxContainer = _make_section_card(g, "MarketBuyWell", buy_title, c, "bubble_market")
		for idx in buy_goods.size():
			var item: Dictionary = (
				buy_goods[idx] if buy_goods[idx] is Dictionary else {"id": "item_%d" % idx, "name": str(buy_goods[idx])}
			)
			buy_col.add_child(
				_build_market_good_card(
					item, "buy", stones, has_stones, is_locked_flag, lock_reason, bool(market.get("can_trade", true)), c
				)
			)

	# 3) Scannable Sell goods (player's bag) in recessed parchment well.
	if not sell_goods.is_empty():
		var sell_col: VBoxContainer = _make_section_card(
			g, "MarketSellWell", _t("ui.text_panel.sell_from_bag"), c, "win_inventory"
		)
		for idx in sell_goods.size():
			var item: Dictionary = (
				sell_goods[idx]
				if sell_goods[idx] is Dictionary
				else {"id": "sell_%d" % idx, "name": str(sell_goods[idx])}
			)
			sell_col.add_child(
				_build_market_good_card(
					item,
					"sell",
					stones,
					has_stones,
					is_locked_flag,
					lock_reason,
					bool(market.get("can_trade", true)),
					c
				)
			)
	if buy_goods.is_empty() and sell_goods.is_empty():
		var empty_col: VBoxContainer = _make_section_card(
			g, "MarketEmptyWell", _t("ui.text_panel.market_stock"), c, "bubble_market"
		)
		var empty_lbl := _make_body_label(
			_t("ui.text_panel.no_stock_seen_yet_goods_appear_when_you_trad"), Color(Illustrated.INK, 0.78), c
		)
		empty_lbl.name = "EmptyMarketLabel"
		empty_col.add_child(empty_lbl)


func _build_market_good_card(
	item: Dictionary,
	side: String,
	stones: float,
	has_stones: bool,
	panel_locked: bool,
	lock_reason: String,
	can_trade: bool,
	c: bool
) -> PanelContainer:
	var item_id: String = str(item.get("id", ""))
	var item_name: String = sanitize_text(str(item.get("name", _t("ui.text_panel.good"))))
	var qty: int = int(item.get("qty", 1))
	var has_price: bool = item.has("price") and float(item.get("price", -1.0)) >= 0.0
	var price: float = float(item.get("price", 0.0))
	var scarcity: String = sanitize_text(str(item.get("scarcity", "")))
	var price_tag: String = sanitize_text(str(item.get("price_tag", "")))
	var grade: String = sanitize_text(str(item.get("grade", item.get("tag", ""))))
	var detail: String = sanitize_text(str(item.get("detail", item.get("stats", ""))))
	var item_locked: bool = panel_locked or bool(item.get("locked", false))
	var affordable: bool = bool(item.get("affordable", true))
	if side == "buy" and has_stones and has_price:
		affordable = affordable and stones >= price
	var card := _UI.panel(
		null,
		Illustrated.recess(CARD_BG, Illustrated.SEPIA, 1, 5.0 if c else 7.0, 3),
		"GoodCard_" + (item_id if item_id != "" else item_name.to_lower().replace(" ", "_")),
		true
	)
	var col := _UI.vbox(card, 3 if c else 4, "", true)

	# Row 1: Optional trade_goods/* icon + Good name + scarcity/price/grade pills (HFlowContainer prevents 720p overflow).
	var item_rarity: int = int(item.get("rarity", 0))
	var top_host := _UI.hbox(col, 6, "GoodTopRow", true)
	var good_tex: Texture2D = _resolve_market_good_icon(item)
	if good_tex != null:
		var ic_px: int = 20 if c else 24
		var ic_frame := _UI.panel(
			top_host,
			_UI.sb(Color("#1A120C"), RosewoodTheme.rarity_bar_color(item_rarity, _colourblind), 1, 2, 1.0),
			"GoodIconFrame"
		)
		ic_frame.custom_minimum_size = Vector2(ic_px + 2, ic_px + 2)
		ic_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic_tr: TextureRect = _UI.tex_rect(
			ic_frame, good_tex, Vector2(ic_px, ic_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "GoodIcon"
		)
		ic_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := _UI.hflow(top_host, 4 if c else 6, 2)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_lbl := _UI.lbl(null, item_name, 0, null, false, &"RowLabel", "GoodName")
	var name_col: Color = Illustrated.INK
	if item_rarity > 0:
		var rst: Dictionary = LinkStyle.style_of("item", str(item_rarity), "paper")
		if rst.colour is Color:
			name_col = rst.colour
	_UI.ctl(name_lbl, {"fc": name_col, "fs": 13 if c else 15, "sfh": Control.SIZE_EXPAND_FILL})
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(name_lbl)
	if grade != "":
		top.add_child(_make_pill("GradeBadge", grade, Illustrated.PAPER_TILE, Illustrated.SEPIA, Illustrated.GILT, c))
	if scarcity != "":
		var sc_low: String = scarcity.to_lower()
		var sc_bg: Color = (
			JADE_BG
			if (sc_low.contains("abund") or sc_low.contains("plent") or sc_low.contains("surplus"))
			else (
				CINNABAR_BG
				if (sc_low.contains("rare") or sc_low.contains("scarce") or sc_low.contains("short"))
				else AMBER_BG
			)
		)
		var sc_ink: Color = (
			JADE_INK if sc_bg == JADE_BG else (Illustrated.CINNABAR if sc_bg == CINNABAR_BG else AMBER_INK)
		)
		top.add_child(_make_pill("ScarcityBadge", scarcity, sc_bg, Color(sc_ink, 0.50), sc_ink, c))
	if price_tag != "":
		var pt_low: String = price_tag.to_lower()
		var pt_bg: Color = (
			JADE_BG
			if (pt_low.contains("low") or pt_low.contains("cheap") or pt_low.contains("deal"))
			else (CINNABAR_BG if (pt_low.contains("high") or pt_low.contains("steep")) else Illustrated.PAPER_TILE)
		)
		var pt_ink: Color = (
			JADE_INK if pt_bg == JADE_BG else (Illustrated.CINNABAR if pt_bg == CINNABAR_BG else Illustrated.GILT)
		)
		top.add_child(_make_pill("PriceBadge", price_tag, pt_bg, Color(pt_ink, 0.50), pt_ink, c))
	if detail != "":
		var det: RichTextLabel = _make_body_rtxt(detail, Color(Illustrated.INK, 0.80), c, 12 if c else 13)
		det.name = "GoodDetail"
		col.add_child(det)

	# Row 2: Quantity & Price stats in ink / gilt / jade + aligned Buy/Sell button.
	var bottom := _UI.hbox(col, 6, "", true)
	var stats_flow := _UI.hflow(bottom, 8, 2)
	_UI.ctl(stats_flow, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER})
	if item.has("qty") or qty > 1:
		_UI.lbl(
			stats_flow, _t("ui.text_panel.qty", {"p0": qty}), 12 if c else 13, Illustrated.INK, false, &"", "GoodQty"
		)
	if has_price:
		var price_row := _UI.hbox(stats_flow, 4, "GoodPriceRow")
		price_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var lt_tex: Texture2D = UiSymbols.tex("lt")
		if lt_tex != null:
			var p_ic: TextureRect = _UI.tex_rect(
				price_row, lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "GoodPriceIcon"
			)
			p_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			p_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var p_lbl := _UI.lbl(
			null, _t("ui.province.linh_thach", {"p0": HudReadouts.stones_text(price)}), 0, null, false, &"", "GoodPrice"
		)
		var p_col: Color = JADE_INK if (side == "sell" or affordable) else Illustrated.CINNABAR
		if side == "buy" and affordable and not has_stones:
			p_col = Illustrated.GILT
		_UI.ctl(p_lbl, {"fc": p_col, "fs": 12 if c else 14, "sfv": Control.SIZE_SHRINK_CENTER})
		price_row.add_child(p_lbl)
	var show_action: bool = can_trade and (has_price or bool(item.get("actionable", false))) and item_id != ""
	if show_action:
		var verb: String = _t("ui.abode.buy") if side == "buy" else _t("ui.barter.sell")
		var act_btn := _UI.btn(null, "", Callable(), "TradeButton_%s_%s" % [side, item_id])
		if side == "buy":
			act_btn.theme_type_variation = &"CommitButton"
		act_btn.text = (verb + " [" + _t("ui.common.locked") + "]") if item_locked else verb
		var out_of_stock: bool = qty <= 0
		act_btn.disabled = item_locked or out_of_stock or (side == "buy" and not affordable)
		_UI.ctl(act_btn, {"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_CENTER, "fs": 12 if c else 13})
		if item_locked:
			TooltipLayer.set_tip(act_btn, lock_reason)
		elif out_of_stock:
			TooltipLayer.set_tip(act_btn, _t("ui.text_panel.out_of_stock"))
		elif side == "buy" and not affordable:
			TooltipLayer.set_tip(act_btn, _t("ui.text_panel.not_enough_spirit_stones"))
		act_btn.pressed.connect(
			func():
				trade_requested.emit(side, item_id, 1)
				action_requested.emit(side, [item_id, 1])
		)
		bottom.add_child(act_btn)
		if not act_btn.disabled and _first_focus_target == null:
			_first_focus_target = act_btn
	var item_card: Variant = item.get("card")
	if item_card is Dictionary and not (item_card as Dictionary).is_empty():
		TooltipLayer.set_tip(
			card, {"id": item_id if item_id != "" else item_name, "title": item_name, "item_card": item_card}
		)
	return card


# --- Mode 3: People Here ---------------------------------------------------------------------------------------------


func _build_people_here(data: Dictionary) -> void:
	var c: bool = _effective_compact()
	var is_locked_flag: bool = bool(data.get("locked", false))
	var lock_reason: String = sanitize_text(
		str(data.get("lock_reason", _t("ui.text_panel.actions_are_locked_while_an_event_waits")))
	)
	var place_name: String = sanitize_text(str(data.get("place_name", "")))
	var subtitle: String = sanitize_text(str(data.get("subtitle", "")))
	var people: Array = Array(data.get("people", []))
	if is_locked_flag:
		_header_badges.add_child(_make_locked_badge("HeaderLockedBadge", lock_reason, c))
	if not people.is_empty():
		var cnt_text: String = _t(
			"ui.places.d_person" if people.size() == 1 else "ui.places.d_people", {"p0": people.size()}
		)
		_header_badges.add_child(
			_make_pill("PeopleCountPill", cnt_text, Illustrated.PAPER_TILE, Illustrated.SEPIA, Illustrated.INK, c)
		)
	var g: VBoxContainer = _make_ground(_body_host, c)
	if place_name != "" or subtitle != "":
		var hdr := _UI.panel(
			null,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.SEPIA, 1, 5.0 if c else 7.0, 2),
			"PeopleHeader",
			true
		)
		var hc := _UI.vbox(hdr, 2)
		if place_name != "":
			_UI.lbl(
				hc,
				_t("ui.text_panel.present_at", {"p0": place_name}),
				12 if c else 14,
				Illustrated.GILT,
				false,
				&"RowLabel",
				"PeoplePlaceLabel"
			)
		if subtitle != "":
			var sl := _make_body_label(subtitle, Color(Illustrated.INK, 0.85), c)
			sl.name = "PeopleSubtitle"
			hc.add_child(sl)
		g.add_child(hdr)
	if people.is_empty():
		# Legacy MapScreen path overlays _people_list below a compact header when people array is not passed.
		if subtitle == "":
			var empty_col: VBoxContainer = _make_section_card(g, "PeopleWell", _t("ui.outliner.people"), c, "bubble_people")
			empty_col.add_child(
				_make_body_label(_t("ui.text_panel.no_one_else_is_here_right_now"), Color(Illustrated.INK, 0.78), c)
			)
		return
	var well: VBoxContainer = _make_section_card(
		g, "PeopleWell", _t("ui.text_panel.cultivators_present"), c, "bubble_people"
	)
	for idx in people.size():
		var p: Dictionary = people[idx] if people[idx] is Dictionary else {"id": "p_%d" % idx, "name": str(people[idx])}
		well.add_child(_build_person_card(p, is_locked_flag, lock_reason, c))


func _build_person_card(p: Dictionary, panel_locked: bool, lock_reason: String, c: bool) -> PanelContainer:
	var pid: String = str(p.get("id", ""))
	var pname: String = sanitize_text(str(p.get("name", _t("ui.text_panel.unknown"))))
	var realm: String = Loc.en_realm(sanitize_text(str(p.get("realm_label", p.get("realm", "")))), _loc())
	var sect: String = sanitize_text(str(p.get("sect", p.get("sect_name", ""))))
	var sect_id: String = str(p.get("sect_id", ""))
	var stance: String = sanitize_text(str(p.get("stance", "")))
	if stance == "" and p.has("attitude"):
		var att: int = int(p.attitude)
		stance = (
			_t("ui.text_panel.friendly", {"p0": att})
			if att >= 20
			else (_t("ui.text_panel.hostile", {"p0": att}) if att <= -20 else _t("ui.text_panel.neutral", {"p0": att}))
		)
	var met: bool = bool(p.get("met", true))
	var is_pinned: bool = bool(p.get("pinned", false))
	var can_fight: bool = bool(p.get("can_fight", true))
	var card_locked: bool = panel_locked or bool(p.get("locked", false))
	var tex: Texture2D = _resolve_person_portrait(p)
	var card := _UI.panel(
		null,
		Illustrated.recess(CARD_BG, Illustrated.SEPIA, 1, 5.0 if c else 7.0, 3),
		"PersonCard_" + (pid if pid != "" else pname.to_lower().replace(" ", "_")),
		true
	)
	var outer_row := _UI.hbox(card, 6 if c else 8, "", true)
	if tex != null:
		var med := Illustrated.medallion(tex, 36.0 if c else 44.0)
		med.name = "PersonPortrait_" + pid
		outer_row.add_child(med)
	var info := _UI.vbox(outer_row, 3 if c else 4, "", true)

	# Row 1: High-contrast name link + realm + unmet tag.
	var name_flow := _UI.hflow(info, 6, 2)
	name_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_link := _UI.link(null, pname, Callable(), "NameLink_" + pid)
	name_link.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	_UI.ctl(name_link, {"fm": Control.FOCUS_ALL, "fc": Illustrated.CINNABAR})
	name_link.add_theme_color_override("font_hover_color", Illustrated.INK)
	name_link.add_theme_color_override("font_focus_color", Illustrated.INK)
	name_link.add_theme_color_override("font_pressed_color", Illustrated.INK)
	name_link.add_theme_font_size_override("font_size", 14 if c else 15)
	name_link.pressed.connect(
		func():
			person_requested.emit(pid)
			link_activated.emit("person", pid)
	)
	name_flow.add_child(name_link)
	if _first_focus_target == null:
		_first_focus_target = name_link
	if realm != "":
		var realm_chip := _UI.hbox(name_flow, 4, "RealmChip")
		realm_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var realm_idx: int = _resolve_realm_index(p, realm)
		if realm_idx >= 0:
			var r_tex: Texture2D = UiSymbols.realm_tex(realm_idx)
			if r_tex != null:
				var r_ic: TextureRect = _UI.tex_rect(
					realm_chip, r_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "RealmCrestIcon"
				)
				r_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				r_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var r_lbl := _UI.lbl(realm_chip, realm, 12 if c else 13, Illustrated.GILT, false, &"", "RealmLabel")
		r_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not met:
		name_flow.add_child(
			_make_pill(
				"UnmetBadge",
				_t("ui.text_panel.not_met"),
				Illustrated.PAPER_TILE,
				Illustrated.SEPIA,
				Color(Illustrated.INK, 0.80),
				c
			)
		)

	# Row 2: Sect, relationship tie (16×16 tie_*.png), and jade/cinnabar attitude stance badges.
	var ties: Array = _extract_person_ties(p)
	if sect != "" or stance != "" or not ties.is_empty():
		var badges := _UI.hflow(info, 4 if c else 6, 2, "PersonBadges")
		if sect != "":
			if sect_id != "":
				badges.add_child(_make_link_pill("SectBadge", sect, "sect", sect_id, c))
			else:
				badges.add_child(
					_make_pill("SectBadge", sect, Illustrated.PAPER, Illustrated.SEPIA, Illustrated.INK, c)
				)
		for tie_idx in ties.size():
			var td: Dictionary = ties[tie_idx] as Dictionary
			var tie_sym: String = str(td.get("sym", "win_relationships"))
			var tie_lbl: String = str(td.get("label", ""))
			if tie_lbl == "":
				continue
			var tie_is_pos: bool = POSITIVE_TIE_IDS.has(tie_sym)
			var tie_is_neg: bool = NEGATIVE_TIE_IDS.has(tie_sym)
			var t_bg: Color = (
				(Color("#C9DCEB") if _colourblind else JADE_BG)
				if tie_is_pos
				else (
					(Color("#EBD4BE") if _colourblind else CINNABAR_BG)
					if tie_is_neg
					else AMBER_BG
				)
			)
			var t_ink: Color = (
				(RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if _colourblind else JADE_INK)
				if tie_is_pos
				else (
					(RosewoodTheme.SEMANTIC_BAD_PAPER_CB if _colourblind else Illustrated.CINNABAR)
					if tie_is_neg
					else AMBER_INK
				)
			)
			_UI.icon_pill(
				badges,
				tie_sym,
				tie_lbl,
				t_bg,
				Color(t_ink, 0.50),
				t_ink,
				11 if c else 12,
				16,
				"TieBadge" if tie_idx == 0 else ("TieBadge_%d" % tie_idx),
				_colourblind
			)
		if stance != "":
			var att_pol: int = _attitude_polarity(p, stance)
			var st_bg: Color = (
				(Color("#C9DCEB") if _colourblind else JADE_BG)
				if att_pol > 0
				else (
					(Color("#EBD4BE") if _colourblind else CINNABAR_BG)
					if att_pol < 0
					else AMBER_BG
				)
			)
			var st_ink: Color = (
				(RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if _colourblind else JADE_INK)
				if att_pol > 0
				else (
					(RosewoodTheme.SEMANTIC_BAD_PAPER_CB if _colourblind else Illustrated.CINNABAR)
					if att_pol < 0
					else AMBER_INK
				)
			)
			var st_sym: String = "tie_friend" if att_pol > 0 else ("tie_enmity" if att_pol < 0 else "win_relationships")
			_UI.icon_pill(
				badges, st_sym, stance, st_bg, Color(st_ink, 0.50), st_ink, 11 if c else 12, 16, "StanceBadge", _colourblind
			)

	# Row 3: Compact action buttons (Inspect / Practice fight / Pin) in HFlowContainer so they never overflow at 720p.
	if pid != "":
		var acts := _UI.hflow(info, 4 if c else 6, 3, "PersonActions")
		var inspect_btn := _make_compact_action_button("InspectButton_" + pid, _t("ui.char.inspect"), c)
		_set_btn_icon(inspect_btn, "win_character", 16, 4)
		inspect_btn.pressed.connect(
			func():
				person_requested.emit(pid)
				action_requested.emit("inspect", [pid])
		)
		acts.add_child(inspect_btn)
		var fight_btn := _make_compact_action_button(
			"FightButton_" + pid,
			(
				(_t("ui.map.practice_fight") + " [" + _t("ui.common.locked") + "]")
				if card_locked
				else (_t("ui.text_panel.spar") if c else _t("ui.map.practice_fight"))
			),
			c
		)
		_set_btn_icon(fight_btn, "status_combat", 16, 4)
		fight_btn.disabled = card_locked or not can_fight
		if card_locked:
			TooltipLayer.set_tip(fight_btn, lock_reason)
		else:
			TooltipLayer.set_tip(fight_btn, _t("ui.text_panel.practice_fight_preview_nothing_changes"))
		fight_btn.pressed.connect(
			func():
				practice_fight_requested.emit(pid)
				action_requested.emit("practice_fight", [pid])
		)
		acts.add_child(fight_btn)
		var pin_btn := _make_compact_action_button(
			"PinButton_" + pid, _t("ui.text_panel.pinned") if is_pinned else _t("ui.char.pin"), c
		)
		_set_btn_icon(pin_btn, "status_star", 16, 4)
		pin_btn.toggle_mode = true
		pin_btn.set_pressed_no_signal(is_pinned)
		_sync_pin_button_style(pin_btn, is_pinned, c)
		pin_btn.toggled.connect(
			func(on: bool):
				pin_btn.text = _t("ui.text_panel.pinned") if on else _t("ui.char.pin")
				_sync_pin_button_style(pin_btn, on, c)
				pin_toggled.emit(pid, on)
				action_requested.emit("pin", [pid, on])
		)
		acts.add_child(pin_btn)
	return card


# --- Mode 4: Generic Text Fallback -----------------------------------------------------------------------------------


func _build_generic_text(data: Dictionary) -> void:
	var c: bool = _effective_compact()
	var g: VBoxContainer = _make_ground(_body_host, c)
	var card_col: VBoxContainer = _make_section_card(g, "TextCard", "", c)
	var lines: Array = Array(data.get("lines", []))
	var paragraphs: PackedStringArray = _join_paragraphs(lines)
	if paragraphs.is_empty():
		card_col.add_child(_make_body_label(_t("ui.text_panel.no_details_available"), Color(Illustrated.INK, 0.78), c))
		return
	for p in paragraphs:
		card_col.add_child(_make_body_rtxt(sanitize_text(p), Illustrated.INK, c))


# --- Legacy open_panel Parsers ---------------------------------------------------------------------------------------


func _detect_mode(title: String, lines: Array, image: Texture2D) -> String:
	var low: String = title.to_lower().strip_edges()
	if image != null or low == _t("ui.map.place").to_lower() or low == "place" or low.begins_with("place"):
		return "place"
	if low == _t("ui.map.market").to_lower() or low == "market" or low.begins_with("market"):
		return "market"
	if low == _t("ui.map.people_here").to_lower() or low.begins_with("people"):
		return "people"
	# Heuristic fallback: Place Details lines begin with "<Name> — <kind>" or contain "Land:" / "Density for you:".
	for raw in lines:
		var s: String = str(raw).strip_edges()
		if s.begins_with("Land:") or s.begins_with("Density for you:"):
			return "place"
	return "text"


func _parse_place_lines(title: String, lines: Array, image: Texture2D) -> Dictionary:
	var out: Dictionary = {"title": title, "name": title, "overview": [], "stats": [], "image": image}
	var stat_prefixes := [
		"Land:", "Climate:", "Layer 3:", "Density for you:", "Site:", "Region:", "Holder:", "Route:", "Danger:"
	]
	var para_buf: PackedStringArray = []
	var started: bool = false
	for i in lines.size():
		var raw: String = sanitize_text(str(lines[i]))
		var trimmed: String = raw.strip_edges()
		if trimmed.contains("[Locked]"):
			out["locked"] = true
		if trimmed == "":
			if not para_buf.is_empty():
				(out.overview as Array).append(" ".join(para_buf))
				para_buf.clear()
			continue
		if not started and trimmed.contains(" — "):
			var parts: PackedStringArray = trimmed.split(" — ", true, 1)
			out["name"] = parts[0].strip_edges()
			out["kind"] = parts[1].strip_edges().to_lower().replace(" ", "_")
			started = true
			continue
		started = true
		var matched_stat: bool = false
		for pref in stat_prefixes:
			if trimmed.begins_with(pref):
				if not para_buf.is_empty():
					(out.overview as Array).append(" ".join(para_buf))
					para_buf.clear()
				var key_lbl: String = pref.trim_suffix(":")
				var val_str: String = trimmed.substr(pref.length()).strip_edges()
				if key_lbl == "Region":
					out["region"] = val_str
				elif key_lbl == "Holder":
					out["holder"] = val_str
				else:
					var tone: String = (
						"jade" if key_lbl == "Density for you" else ("gilt" if key_lbl == "Site" else "ink")
					)
					(out.stats as Array).append({"label": key_lbl, "value": val_str, "tone": tone})
				matched_stat = true
				break
		if not matched_stat:
			para_buf.append(trimmed)
	if not para_buf.is_empty():
		(out.overview as Array).append(" ".join(para_buf))
	return out


func _parse_market_lines(title: String, lines: Array) -> Dictionary:
	var out: Dictionary = {"title": title, "can_trade": false, "buy_goods": [], "notice": ""}
	var notes: PackedStringArray = []
	var idx: int = 0
	for raw in lines:
		var s: String = sanitize_text(str(raw)).strip_edges()
		if s == "":
			continue
		if s.contains("[Locked]"):
			out["locked"] = true
		var low: String = s.to_lower()
		if low.contains("no stock seen yet"):
			continue
		if low.contains("not in the greybox"):
			notes.append(s)
			continue
		# Parse ItemFactory.describe()-formatted lines into scannable good cards.
		var item := parse_market_item_line(s, idx)
		idx += 1
		(out.buy_goods as Array).append(item)
	out["notice"] = "\n".join(notes)
	return out


## Parses one ItemFactory.describe()-formatted market line into a structured good card dictionary.
static func parse_market_item_line(line: String, idx: int) -> Dictionary:
	var item: Dictionary = {"id": "stock_%d" % idx, "name": sanitize_text(line), "detail": "", "grade": ""}
	var work: String = sanitize_text(line)
	# Extract optional " — <desc>" suffix.
	var dash_pos: int = work.find(" — ")
	if dash_pos > 0:
		item["detail"] = work.substr(dash_pos + 3).strip_edges()
		work = work.substr(0, dash_pos).strip_edges()
	# Extract optional "[tag]" bracket.
	var lb: int = work.find("[")
	var rb: int = work.find("]", lb + 1) if lb >= 0 else -1
	if lb > 0 and rb > lb:
		item["name"] = work.substr(0, lb).strip_edges()
		item["grade"] = work.substr(lb + 1, rb - lb - 1).strip_edges()
		var rest: String = work.substr(rb + 1).strip_edges()
		if rest != "":
			item["detail"] = rest if str(item.detail) == "" else (rest + " · " + str(item.detail))
	else:
		# Check for "Name xN (phẩm Q)" pattern.
		var x_pos: int = work.find(" x")
		if x_pos > 0:
			item["name"] = work.substr(0, x_pos).strip_edges()
			var tail: String = work.substr(x_pos + 2).strip_edges()
			var sp: int = tail.find(" ")
			var num_str: String = tail.substr(0, sp) if sp > 0 else tail
			if num_str.is_valid_int():
				item["qty"] = int(num_str)
				if sp > 0:
					var extra: String = tail.substr(sp + 1).strip_edges().trim_prefix("(").trim_suffix(")")
					if extra != "":
						item["grade"] = extra
		else:
			item["name"] = work
	return item


func _parse_people_lines(title: String, lines: Array) -> Dictionary:
	var out: Dictionary = {"title": title, "people": [], "subtitle": ""}
	var notes: PackedStringArray = []
	var idx: int = 0
	for raw in lines:
		var s: String = sanitize_text(str(raw)).strip_edges()
		if s == "":
			continue
		if s.contains("[Locked]"):
			out["locked"] = true
		if s.contains(" · "):
			var parts: PackedStringArray = s.split(" · ")
			var pname: String = parts[0].strip_edges()
			var realm_raw: String = parts[1].strip_edges() if parts.size() > 1 else ""
			var unmet: bool = realm_raw.to_lower().contains("(not met)") or s.to_lower().contains("(not met)")
			realm_raw = realm_raw.replace("(not met)", "").strip_edges()
			var sect_str: String = parts[2].replace("(not met)", "").strip_edges() if parts.size() > 2 else ""
			(out.people as Array).append(
				{"id": "person_%d" % idx, "name": pname, "realm_label": realm_raw, "sect": sect_str, "met": not unmet}
			)
			idx += 1
		else:
			notes.append(s)
	out["subtitle"] = "\n".join(notes)
	return out


# --- Building Block Helpers ------------------------------------------------------------------------------------------


func _make_ground(parent: Control, c: bool) -> VBoxContainer:
	var p := _UI.panel(
		parent, Illustrated.recess(WELL_BG, Illustrated.SEPIA, 1, 4.0 if c else 6.0, 3), "ParchmentGround", true
	)
	var col := _UI.vbox(p, 5 if c else 8, "", true)
	return col


func _make_section_card(
	parent: Control, node_name: String, heading: String, c: bool, icon_id: String = ""
) -> VBoxContainer:
	var p := _UI.panel(
		parent, Illustrated.recess(Illustrated.PAPER, Illustrated.SEPIA, 1, 6.0 if c else 8.0, 2), node_name, true
	)
	var col := _UI.vbox(p, 4 if c else 5, "", true)
	if heading != "":
		var ic_tex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
		if ic_tex != null:
			var hrow := _UI.hbox(col, 5, node_name + "_HeadRow", true)
			var ic: TextureRect = _UI.tex_rect(
				hrow, ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, node_name + "_Icon"
			)
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var hlbl := _UI.lbl(
				hrow, heading.to_upper(), 12 if c else 13, Illustrated.GILT, false, &"RowLabel", node_name + "_Heading"
			)
			hlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		else:
			_UI.lbl(col, heading.to_upper(), 12 if c else 13, Illustrated.GILT, false, &"RowLabel", node_name + "_Heading")
		_UI.filigree_rule(col, 8.0, node_name + "_Rule")
	return col


func _make_body_label(text: String, col: Color, c: bool) -> Label:
	var l := _UI.wlbl(null, sanitize_text(text), 13 if c else 14, col, &"", "", true)
	return l


func _make_body_rtxt(
	text: String, col: Color, c: bool, fs_override: int = 0, decorate: bool = true
) -> RichTextLabel:
	var fs: int = fs_override if fs_override > 0 else (13 if c else 14)
	var clean: String = sanitize_text(text)
	var out_lines: PackedStringArray = []
	for ln in clean.split("\n"):
		if decorate:
			out_lines.append(UiSymbols.auto_decorate_line(ln, fs, true, _colourblind))
		else:
			out_lines.append(UiSymbols.escape_bbcode(ln))
	var r: RichTextLabel = _UI.rtxt(null, "\n".join(out_lines), fs, col, true)
	r.theme_type_variation = &"PaperRichText"
	return r


func _make_stat_row(row: Dictionary, c: bool) -> PanelContainer:
	var box := _UI.panel(
		null, Illustrated.recess(CARD_BG, Color(Illustrated.SEPIA, 0.72), 1, 4.0 if c else 5.0, 2), "", true
	)
	var col := _UI.vbox(box, 1, "", true)
	var lbl_str: String = sanitize_text(str(row.get("label", "")))
	var val_str: String = sanitize_text(str(row.get("value", "")))
	var tone: String = str(row.get("tone", "ink"))
	var val_col: Color = (
		JADE_INK
		if tone == "jade"
		else (Illustrated.GILT if tone == "gilt" else (Illustrated.CINNABAR if tone == "cinnabar" else Illustrated.INK))
	)
	if lbl_str != "":
		_UI.lbl(col, lbl_str, 11 if c else 12, Illustrated.GILT, false, &"RowLabel")
	var link_kind: String = str(row.get("link_kind", ""))
	var link_id: String = str(row.get("link_id", ""))
	if link_kind != "" and link_id != "":
		col.add_child(_make_link_button("StatLink_" + link_id, val_str, link_kind, link_id, false, c))
	else:
		col.add_child(_make_body_rtxt(val_str, val_col, c, 12 if c else 13))
	return box


static func _action_icon_id(act_key: String) -> String:
	var k: String = act_key.strip_edges().to_lower()
	if ACTION_ICONS.has(k):
		return str(ACTION_ICONS[k])
	return "win_places"


static func _set_btn_icon(b: Button, sym_id: String, px: int = 16, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _resolve_realm_index(p: Dictionary, realm_text: String) -> int:
	if p.has("realm_index"):
		return clampi(int(p.get("realm_index", 0)), 0, 4)
	var rid: String = UiSymbols.realm_id_from_text(realm_text)
	if rid != "":
		return UiSymbols.REALM_IDS.find(rid)
	return -1


static func _tie_icon_id(kind_raw: String, label_raw: String = "") -> String:
	var k: String = kind_raw.strip_edges().to_lower().replace("-", "_").replace(" ", "_")
	if k != "":
		if k.begins_with("tie_") and UiSymbols.path(k) != "":
			return k
		if UiSymbols.path("tie:" + k) != "":
			return "tie_" + k
	var probe: String = (kind_raw + " " + label_raw).to_lower()
	if probe.contains("feud") or probe.contains("huyết thù"):
		return "tie_feud"
	if probe.contains("enmit") or probe.contains("enemy") or probe.contains("thù"):
		return "tie_enmity"
	if probe.contains("rival") or probe.contains("đối thủ"):
		return "tie_rival"
	if probe.contains("debt") or probe.contains("ân tình") or probe.contains("nợ"):
		return "tie_debt"
	if probe.contains("dao_lu") or probe.contains("đạo lữ") or probe.contains("spouse"):
		return "tie_dao_lu"
	if probe.contains("ket_nghia") or probe.contains("kết nghĩa") or probe.contains("sworn"):
		return "tie_ket_nghia"
	if probe.contains("master") or probe.contains("sư phụ") or probe.contains("mentor"):
		return "tie_master"
	if probe.contains("disciple") or probe.contains("đệ tử"):
		return "tie_disciple"
	if probe.contains("kin") or probe.contains("clan") or probe.contains("thân tộc"):
		return "tie_kin"
	if probe.contains("companion") or probe.contains("đồng hành"):
		return "tie_companion"
	if probe.contains("friend") or probe.contains("bằng hữu"):
		return "tie_friend"
	return "win_relationships"


static func _extract_person_ties(p: Dictionary) -> Array:
	var out: Array = []
	var ties_v: Variant = p.get("ties", null)
	if ties_v is Array:
		for raw_t in (ties_v as Array):
			if raw_t is Dictionary:
				var td: Dictionary = raw_t as Dictionary
				var tk: String = str(td.get("kind", td.get("id", "")))
				var tl: String = sanitize_text(str(td.get("label", td.get("name", tk)))).strip_edges()
				if tl != "":
					out.append({"sym": _tie_icon_id(tk, tl), "label": tl})
			else:
				var ts: String = sanitize_text(str(raw_t)).strip_edges()
				if ts != "":
					out.append({"sym": _tie_icon_id(ts, ts), "label": ts})
	var single_kind: String = str(p.get("tie_kind", p.get("tie", ""))).strip_edges()
	var single_lbl: String = sanitize_text(str(p.get("tie_label", p.get("relationship", single_kind)))).strip_edges()
	if single_lbl != "" and out.is_empty():
		out.append({"sym": _tie_icon_id(single_kind, single_lbl), "label": single_lbl})
	return out


static func _attitude_polarity(p: Dictionary, stance: String) -> int:
	if p.has("attitude"):
		var att: int = int(p.get("attitude", 0))
		if att >= 20:
			return 1
		if att <= -20:
			return -1
	var st_low: String = stance.to_lower()
	if (
		st_low.contains("friend")
		or st_low.contains("allied")
		or st_low.contains("warm")
		or st_low.contains("trust")
		or st_low.contains("close")
		or st_low.contains("devot")
		or st_low.contains("thân")
		or st_low.contains("hữu")
		or st_low.contains("hòa")
		or st_low.contains("kính")
	):
		return 1
	if (
		st_low.contains("hostil")
		or st_low.contains("enemy")
		or st_low.contains("wary")
		or st_low.contains("cold")
		or st_low.contains("hat")
		or st_low.contains("feud")
		or st_low.contains("địch")
		or st_low.contains("lạnh")
		or st_low.contains("nghi")
		or st_low.contains("thù")
	):
		return -1
	return 0


static func _resolve_market_good_icon(item: Dictionary) -> Texture2D:
	var direct: String = str(item.get("icon", "")).strip_edges()
	if direct != "":
		var d_tex: Texture2D = Illustrated.tex(direct)
		if d_tex != null:
			return d_tex
	for key in ["good_id", "trade_good", "id", "class_id"]:
		var slug: String = str(item.get(key, "")).strip_edges()
		if slug != "":
			var g_tex: Texture2D = UiSymbols.tex("good:" + slug)
			if g_tex != null:
				return g_tex
	var iid: String = str(item.get("id", "")).strip_edges()
	if iid != "":
		var i_tex: Texture2D = UiSymbols.tex("item:" + iid)
		if i_tex != null:
			return i_tex
	return null


func _make_pill(node_name: String, text: String, bg: Color, edge: Color, fg: Color, c: bool) -> PanelContainer:
	return _UI.pill(sanitize_text(text), bg, edge, fg, 11 if c else 12, 5.0 if c else 7.0, 1.0, &"", node_name)


func _make_locked_badge(node_name: String, reason: String, c: bool) -> PanelContainer:
	var pill := _make_pill(node_name, "[" + _t("ui.common.locked") + "]", LOCK_BG, LOCK_RIM, Illustrated.CINNABAR, c)
	pill.mouse_filter = Control.MOUSE_FILTER_PASS
	if reason != "":
		TooltipLayer.set_tip(pill, reason)
	return pill


func _make_link_pill(node_name: String, text: String, kind: String, target_id: String, c: bool) -> PanelContainer:
	var pill := _UI.panel(null, null, node_name)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := _UI.sb(Illustrated.PAPER, Illustrated.SEPIA, 1, 3, 5.0 if c else 7.0, 1.0)
	pill.add_theme_stylebox_override("panel", sb)
	pill.add_child(_make_link_button(node_name + "_Link", text, kind, target_id, true, c))
	return pill


func _make_link_button(
	node_name: String, text: String, kind: String, target_id: String, compact_size: bool, c: bool
) -> LinkButton:
	var lb := _UI.link(null, sanitize_text(text), Callable(), node_name)
	lb.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	_UI.ctl(lb, {"fm": Control.FOCUS_ALL, "fc": Illustrated.CINNABAR})
	lb.add_theme_color_override("font_hover_color", Illustrated.INK)
	lb.add_theme_color_override("font_focus_color", Illustrated.INK)
	lb.add_theme_color_override("font_pressed_color", Illustrated.INK)
	lb.add_theme_font_size_override("font_size", (11 if c else 12) if compact_size else (13 if c else 14))
	lb.pressed.connect(
		func():
			link_activated.emit(kind, target_id)
			if kind == "person":
				person_requested.emit(target_id)
	)
	return lb


func _make_compact_action_button(node_name: String, text: String, c: bool) -> Button:
	var b := _UI.btn(null, sanitize_text(text), Callable(), node_name)
	var hpad: float = 6.0 if c else 8.0
	var vpad: float = 2.0 if c else 3.0
	var normal := _UI.sb(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.85), 1, 3, hpad, vpad)
	var hover := _UI.sb_dup(normal, Color("#EFE2BE"), Illustrated.BRASS)
	var pressed := _UI.sb_dup(normal, ROSEWOOD_BG, Illustrated.BRASS)
	var disabled := _UI.sb_dup(normal, RosewoodTheme.DISABLED_PAPER_BG, Color(Illustrated.SEPIA, 0.45))
	_UI.apply_btn_styles(
		b,
		normal,
		hover,
		pressed,
		disabled,
		true,
		{
			"c": Illustrated.INK,
			"h": Illustrated.INK,
			"f": Illustrated.INK,
			"p": Illustrated.BONE,
			"hp": Illustrated.BONE,
			"d": RosewoodTheme.DISABLED_PAPER_INK
		},
		12 if c else 13
	)
	return b


func _sync_pin_button_style(b: Button, pinned: bool, c: bool) -> void:
	if pinned:
		var on_sb := _UI.sb(ROSEWOOD_BG, Illustrated.BRASS, 1, 3, 6.0 if c else 8.0, 2.0 if c else 3.0)
		b.add_theme_stylebox_override(&"normal", on_sb)
		b.add_theme_color_override(&"font_color", Color("#F2E0B6"))
	else:
		var off_sb := _UI.sb(
			Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.85), 1, 3, 6.0 if c else 8.0, 2.0 if c else 3.0
		)
		b.add_theme_stylebox_override(&"normal", off_sb)
		b.add_theme_color_override(&"font_color", Illustrated.INK)


func _extract_overview_paragraphs(place: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	for key in ["overview", "look", "lore", "history"]:
		var val: Variant = place.get(key)
		if val is String:
			var s: String = sanitize_text(str(val)).strip_edges()
			if s != "":
				out.append(s)
		elif val is Array:
			for item in val:
				var s: String = sanitize_text(str(item)).strip_edges()
				if s != "":
					out.append(s)
	return out


func _extract_place_stat_rows(place: Dictionary) -> Array:
	var rows: Array = []
	var st: Variant = place.get("stats")
	if st is Array:
		for item in st:
			if item is Dictionary:
				rows.append(item)
			else:
				rows.append({"label": "", "value": str(item), "tone": "ink"})
	elif st is Dictionary:
		for k in (st as Dictionary).keys():
			rows.append({"label": str(k), "value": str(st[k]), "tone": "ink"})
	if str(place.get("biome", "")) != "":
		var b_val: String = str(place.biome).replace("_", " ")
		if place.has("tile") and place.tile is Array and (place.tile as Array).size() >= 2:
			b_val += " (tile %d,%d)" % [int(place.tile[0]), int(place.tile[1])]
		rows.append({"label": _t("ui.text_panel.land"), "value": b_val, "tone": "ink"})
	if str(place.get("shares", "")) != "":
		rows.append({"label": _t("ui.text_panel.element_shares"), "value": str(place.shares), "tone": "gilt"})
	if str(place.get("climate", "")) != "":
		rows.append({"label": _t("ui.text_panel.climate"), "value": str(place.climate), "tone": "ink"})
	if str(place.get("layer3", "")) != "":
		rows.append({"label": _t("ui.text_panel.layer_3"), "value": str(place.layer3), "tone": "jade"})
	if str(place.get("site", "")) != "":
		rows.append({"label": _t("ui.text_panel.resource_site"), "value": str(place.site), "tone": "gilt"})
	return rows


static func _resolve_person_portrait(p: Dictionary) -> Texture2D:
	if p.get("portrait") is Texture2D:
		return p.get("portrait") as Texture2D
	if p.get("portrait_spec") is Dictionary and not (p.get("portrait_spec") as Dictionary).is_empty():
		return PortraitPicker.texture_for(p.get("portrait_spec") as Dictionary)
	var path: String = str(p.get("portrait_path", ""))
	if path != "":
		return Illustrated.tex(path)
	return null


static func _join_paragraphs(lines: Array) -> PackedStringArray:
	var out: PackedStringArray = []
	var buf: PackedStringArray = []
	for raw in lines:
		var s: String = str(raw).strip_edges()
		if s == "":
			if not buf.is_empty():
				out.append("\n".join(buf))
				buf.clear()
		else:
			buf.append(s)
	if not buf.is_empty():
		out.append("\n".join(buf))
	return out


func _human_kind(kind: String) -> String:
	var k: String = kind.strip_edges().to_lower()
	if k == "":
		return ""
	if k == "wilderness_tile" or k == "water_tile":
		var key: String = "ui.text_panel.kind." + k
		var tr_s: String = _t(key)
		if tr_s != key:
			return tr_s
	if KIND_LABELS.has(k):
		return _t_dyn(str(KIND_LABELS[k]))
	var pretty: String = k.replace("_", " ")
	return pretty.substr(0, 1).to_upper() + pretty.substr(1)


static func _style_scrollbar(sb: VScrollBar) -> void:
	_UI.style_scrollbar(
		sb,
		Color(0.16, 0.10, 0.07, 0.22),
		Color(Illustrated.GILT, 0.38),
		SCROLL_THUMB,
		SCROLL_THUMB_HI,
		SCROLL_THUMB_DOWN
	)


static func _style_chrome_button(b: Button) -> void:
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	_UI.style_chrome_btn(b)


static func _clear_children(parent: Node) -> void:
	for c in parent.get_children():
		parent.remove_child(c)
		c.free()


static func _collect_plain_text(node: Node, out: PackedStringArray) -> void:
	for c in node.get_children():
		if c is Label:
			var t: String = (c as Label).text.strip_edges()
			if t != "":
				out.append(t)
		elif c is LinkButton:
			var t: String = (c as LinkButton).text.strip_edges()
			if t != "":
				out.append(t)
		elif c is Button:
			var t: String = (c as Button).text.strip_edges()
			if t != "":
				out.append(t)
		elif c is RichTextLabel:
			var t: String = (c as RichTextLabel).get_parsed_text().strip_edges()
			if t != "":
				out.append(t)
		else:
			_collect_plain_text(c, out)
