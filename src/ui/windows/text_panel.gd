class_name TextPanel
extends PanelContainer
## Z6 illustrated side panel over the left of the map (design/ux/hud.md, Layout Zones): renders Place Details, Market,
## People Here, and generic lore/text panels in the Rosewood & Brass parchment aesthetic matching ProvinceWindow,
## SectWindow, and PlacesPanel. Display only: never mutates game state; emits signals for all user actions.
## Preserves the legacy [method open_panel] / [method close_panel] / [signal closed] contract used by MapScreen while
## also providing rich structured entry points ([method open_place_details], [method open_market], [method open_people_here]).

## The panel was closed.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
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

var _compact: bool = false
var _compact_explicit: bool = false
var _last_effective_compact: bool = false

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


func _init() -> void:
	visible = false
	_outer.name = "TextPanelRoot"
	_outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	_close_button.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_close_button, _t("ui.focus.close_esc"))
	_style_chrome_button(_close_button)
	_close_button.pressed.connect(close_panel)
	_head_row.add_child(_close_button)

	_head_rule.name = "HeaderRule"
	_head_rule.color = Color(Illustrated.BRASS_DIM, 0.58)
	_head_rule.custom_minimum_size = Vector2(0, 1)
	_outer.add_child(_head_rule)

	_scroll.name = "BodyScroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	_footer_rule.custom_minimum_size = Vector2(0, 1)
	_footer_rule.visible = false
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
	if visible and not _initial_focus_pending and event is InputEventKey and event.is_pressed():
		_scroll.follow_focus = true


## Closes the panel and returns focus to its opener.
func close_panel() -> void:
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
	_close_button.accessibility_name = _t("ui.focus.close")
	TooltipLayer.set_tip(_close_button, _t("ui.focus.close_esc"))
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
	return is_inside_tree() and anchor_right > 0.0 and get_viewport_rect().size.x > 0.0 and get_viewport_rect().size.x < 1500.0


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
	var target: Control = _first_focus_target if (_first_focus_target != null and is_instance_valid(_first_focus_target)) else _scroll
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
	var is_here: bool = bool(place.get("here", false))
	var is_locked_flag: bool = bool(place.get("locked", false))
	var lock_reason: String = sanitize_text(str(place.get("lock_reason", _t("ui.text_panel.locked_while_an_event_waits_look_only"))))

	if place_name != "" and (_title_text == _t("ui.map.place") or _title_text == ""):
		_title.text = place_name

	if is_here:
		_header_badges.add_child(_make_pill("HereHeaderPill", _t("ui.places.here"), Illustrated.CINNABAR, Illustrated.BRASS, Illustrated.BONE, c))
	if is_locked_flag:
		_header_badges.add_child(_make_locked_badge("HeaderLockedBadge", lock_reason, c))

	var g: VBoxContainer = _make_ground(_body_host, c)

	# 1) Hero illustration banner (when art image exists) OR brass-accented rosewood header cartouche.
	if image != null:
		var banner_h: float = 92.0 if c else 156.0
		var banner := Illustrated.framed(image, Vector2(0, banner_h), place_name)
		banner.name = "PlaceBanner"
		banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(banner)

		var plate := PanelContainer.new()
		plate.name = "BannerPlate"
		var psb := Illustrated.box(Color(0.11, 0.07, 0.05, 0.88), Illustrated.BRASS, 1, 5.0 if c else 8.0, 2)
		plate.add_theme_stylebox_override("panel", psb)
		plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		plate.size_flags_vertical = Control.SIZE_SHRINK_END
		var pc := VBoxContainer.new()
		pc.add_theme_constant_override("separation", 2 if c else 4)
		plate.add_child(pc)
		_fill_place_identity_block(pc, place_name, name_han, gloss, kind_s, region_s, region_id, holder_s, holder_id, is_here, is_locked_flag, lock_reason, true, c)
		var pad := MarginContainer.new()
		pad.add_theme_constant_override("margin_left", 6 if c else 10)
		pad.add_theme_constant_override("margin_right", 6 if c else 10)
		pad.add_theme_constant_override("margin_top", 4)
		pad.add_theme_constant_override("margin_bottom", 4 if c else 8)
		pad.add_child(plate)
		banner.add_child(pad)
	else:
		var cartouche := PanelContainer.new()
		cartouche.name = "PlaceCartouche"
		cartouche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cartouche.add_theme_stylebox_override("panel", Illustrated.box(ROSEWOOD_BG, Illustrated.BRASS, 2, 7.0 if c else 10.0, 3))
		g.add_child(cartouche)
		var cc := VBoxContainer.new()
		cc.add_theme_constant_override("separation", 3 if c else 5)
		cartouche.add_child(cc)
		_fill_place_identity_block(cc, place_name, name_han, gloss, kind_s, region_s, region_id, holder_s, holder_id, is_here, is_locked_flag, lock_reason, true, c)

	# 2) Recessed parchment Overview card (1px sepia hairline #7A5C38).
	var overview_paras: PackedStringArray = _extract_overview_paragraphs(place)
	if not overview_paras.is_empty():
		var ov_col: VBoxContainer = _make_section_card(g, "OverviewCard", _t("ui.text_panel.overview"), c)
		for para in overview_paras:
			var l := _make_body_label(para, Illustrated.INK, c)
			ov_col.add_child(l)

	# 3) Recessed parchment Stats & Land card (1px sepia hairline #7A5C38).
	var stat_rows: Array = _extract_place_stat_rows(place)
	var links: Array = Array(place.get("links", []))
	var has_quick_pills: bool = place.has("danger") or place.has("land_match") or place.has("density")
	if has_quick_pills or not stat_rows.is_empty() or not links.is_empty():
		var st_col: VBoxContainer = _make_section_card(g, "StatsCard", _t("ui.text_panel.land_stats"), c)
		if has_quick_pills:
			var pill_flow := HFlowContainer.new()
			pill_flow.name = "PlaceStatPills"
			pill_flow.add_theme_constant_override("h_separation", 4 if c else 6)
			pill_flow.add_theme_constant_override("v_separation", 4)
			st_col.add_child(pill_flow)
			if place.has("density"):
				pill_flow.add_child(_make_pill("DensityPill", _t("ui.text_panel.density", {"p0": ("%.2f" % (float(place.density)))}), Illustrated.PAPER_TILE, Illustrated.SEPIA, Illustrated.GILT, c))
			if place.has("land_match"):
				pill_flow.add_child(_make_pill("QiMatchPill", _t("ui.places.qi", {"p0": ("%.2f" % (float(place.land_match)))}), JADE_BG, Color(JADE_INK, 0.55), JADE_INK, c))
			if place.has("danger"):
				var danger: int = int(place.danger)
				var d_bg: Color = CINNABAR_BG if danger >= 4 else (AMBER_BG if danger >= 2 else Illustrated.PAPER_TILE)
				var d_ink: Color = Illustrated.CINNABAR if danger >= 4 else (AMBER_INK if danger >= 2 else Illustrated.INK)
				pill_flow.add_child(_make_pill("DangerPill", _t("ui.places.danger", {"p0": danger}), d_bg, Color(d_ink, 0.50), d_ink, c))
			if place.has("route_seasons") and float(place.route_seasons) >= 0.0:
				var route_txt: String = _t("ui.outliner.seasons", {"p0": ("%.1f" % (float(place.route_seasons)))})
				if int(place.get("route_hops", 0)) > 0:
					route_txt += " (%d %s)" % [int(place.route_hops), _t("ui.places.hops")]
				pill_flow.add_child(_make_pill("RoutePill", route_txt, Illustrated.PAPER_TILE, Illustrated.SEPIA, Illustrated.INK, c))
			if int(place.get("teleport_fee", -1)) >= 0:
				pill_flow.add_child(_make_pill("FeePill", _t("ui.text_panel.fee", {"p0": HudReadouts.stones_text(float(place.teleport_fee))}), AMBER_BG, Color(AMBER_INK, 0.50), AMBER_INK, c))

		for row in stat_rows:
			st_col.add_child(_make_stat_row(row, c))

		if not links.is_empty():
			var link_flow := HFlowContainer.new()
			link_flow.name = "PlaceLinks"
			link_flow.add_theme_constant_override("h_separation", 8)
			link_flow.add_theme_constant_override("v_separation", 4)
			st_col.add_child(link_flow)
			for lk in links:
				if lk is Dictionary:
					var lk_lbl: String = sanitize_text(str(lk.get("label", "")))
					var lk_kind: String = str(lk.get("kind", "place"))
					var lk_id: String = str(lk.get("id", ""))
					if lk_lbl != "":
						link_flow.add_child(_make_link_button("PlaceLink_" + lk_id, lk_lbl, lk_kind, lk_id, false, c))

	# 4) Footer primary CommitButton (Travel here / Confirm) + optional secondary actions.
	var has_primary: bool = place_id != "" or str(place.get("primary_label", "")) != "" or str(place.get("primary_action", "")) != ""
	var secondary: Array = Array(place.get("secondary_actions", []))
	if has_primary or not secondary.is_empty():
		_footer_rule.visible = true
		_footer.visible = true
		if has_primary:
			var act_key: String = str(place.get("primary_action", "travel" if place_id != "" else "confirm"))
			var default_lbl: String = _t("ui.map.travel_here") if act_key == "travel" else _t("ui.dao_do.confirm")
			var base_lbl: String = sanitize_text(str(place.get("primary_label", default_lbl)))
			var btn := Button.new()
			btn.name = "PrimaryActionButton"
			btn.theme_type_variation = &"CommitButton"
			btn.text = (base_lbl + " [" + _t("ui.common.locked") + "]") if is_locked_flag else (_t("ui.text_panel.you_are_here") if (is_here and act_key == "travel") else base_lbl)
			btn.disabled = is_locked_flag or (is_here and act_key == "travel")
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.add_theme_font_size_override("font_size", 13 if c else 15)
			if is_locked_flag:
				TooltipLayer.set_tip(btn, lock_reason)
			elif is_here and act_key == "travel":
				TooltipLayer.set_tip(btn, _t("ui.text_panel.you_are_already_at_this_place"))
			btn.pressed.connect(func():
				if act_key == "travel" and place_id != "":
					travel_requested.emit(place_id)
				action_requested.emit(act_key, [place_id] if place_id != "" else []))
			_footer.add_child(btn)
			if not btn.disabled and _first_focus_target == null:
				_first_focus_target = btn
		for sa in secondary:
			if sa is Dictionary:
				var s_locked: bool = is_locked_flag or bool(sa.get("locked", false))
				var s_lbl: String = sanitize_text(str(sa.get("label", _t("ui.text_panel.action"))))
				var s_act: String = str(sa.get("action", ""))
				var s_args: Array = Array(sa.get("args", []))
				var sb_btn := Button.new()
				sb_btn.name = "SecondaryAction_" + s_act
				sb_btn.text = (s_lbl + " [" + _t("ui.common.locked") + "]") if s_locked else s_lbl
				sb_btn.disabled = s_locked or bool(sa.get("disabled", false))
				sb_btn.add_theme_font_size_override("font_size", 12 if c else 14)
				sb_btn.pressed.connect(func(): action_requested.emit(s_act, s_args))
				_footer.add_child(sb_btn)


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
	c: bool
) -> void:
	var heading := Label.new()
	heading.name = "PlaceNameLabel"
	heading.text = place_name
	heading.theme_type_variation = &"WoodHeading" if on_dark else &"HeadingLabel"
	heading.add_theme_color_override("font_color", Illustrated.BONE if on_dark else Illustrated.INK)
	heading.add_theme_font_size_override("font_size", 16 if c else 20)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(heading)

	if name_han != "" or gloss != "":
		var sub := Label.new()
		sub.name = "PlaceHanGloss"
		sub.text = name_han + ((" · " + gloss) if (name_han != "" and gloss != "") else gloss)
		sub.add_theme_color_override("font_color", Color(Illustrated.BONE, 0.86) if on_dark else Color(Illustrated.INK, 0.78))
		sub.add_theme_font_size_override("font_size", 12 if c else 14)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		parent.add_child(sub)

	var pills := HFlowContainer.new()
	pills.name = "PlaceIdentityPills"
	pills.add_theme_constant_override("h_separation", 4 if c else 6)
	pills.add_theme_constant_override("v_separation", 3)
	parent.add_child(pills)

	if kind_s != "":
		pills.add_child(_make_pill("KindPill", kind_s, Illustrated.PAPER_TILE, Illustrated.BRASS, Illustrated.INK, c))
	if region_s != "":
		if region_id != "":
			var r_pill := _make_link_pill("RegionPill", region_s, "region", region_id, c)
			pills.add_child(r_pill)
		else:
			pills.add_child(_make_pill("RegionPill", region_s, Illustrated.PAPER, Illustrated.SEPIA, Illustrated.INK, c))
	if holder_s != "":
		if holder_id != "":
			var h_pill := _make_link_pill("HolderPill", _t("ui.places.held_by", {"p0": holder_s}), "sect", holder_id, c)
			pills.add_child(h_pill)
		else:
			pills.add_child(_make_pill("HolderPill", _t("ui.places.held_by", {"p0": holder_s}), AMBER_BG, Illustrated.SEPIA, AMBER_INK, c))
	if is_here:
		pills.add_child(_make_pill("HerePill", _t("ui.places.here"), Illustrated.CINNABAR, Illustrated.BRASS, Illustrated.BONE, c))
	if is_locked_flag:
		pills.add_child(_make_locked_badge("PlaceLockedBadge", lock_reason, c))


# --- Mode 2: Market --------------------------------------------------------------------------------------------------

func _build_market(market: Dictionary) -> void:
	var c: bool = _effective_compact()
	var is_locked_flag: bool = bool(market.get("locked", false))
	var lock_reason: String = sanitize_text(str(market.get("lock_reason", _t("ui.text_panel.trading_is_locked_while_an_event_waits"))))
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
		_header_badges.add_child(_make_pill("MarketCountPill", _t("ui.text_panel.goods", {"p0": total_goods}), Illustrated.PAPER_TILE, Illustrated.SEPIA, Illustrated.INK, c))

	var g: VBoxContainer = _make_ground(_body_host, c)

	# 1) Rosewood & Brass Header Summary (spirit stones purse + trader context).
	var header_card := PanelContainer.new()
	header_card.name = "MarketHeader"
	header_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_card.add_theme_stylebox_override("panel", Illustrated.box(ROSEWOOD_BG, Illustrated.BRASS, 2, 7.0 if c else 10.0, 3))
	g.add_child(header_card)

	var hcol := VBoxContainer.new()
	hcol.add_theme_constant_override("separation", 3 if c else 5)
	header_card.add_child(hcol)

	var top_flow := HFlowContainer.new()
	top_flow.add_theme_constant_override("h_separation", 8)
	top_flow.add_theme_constant_override("v_separation", 4)
	hcol.add_child(top_flow)

	if has_stones:
		var purse := PanelContainer.new()
		purse.name = "SpiritStonesBadge"
		purse.add_theme_stylebox_override("panel", Illustrated.recess(Color("#1C120C"), Illustrated.BRASS, 1, 4.0 if c else 6.0, 3))
		var pl := Label.new()
		pl.name = "SpiritStonesLabel"
		pl.text = _t("ui.text_panel.spirit_stones", {"p0": HudReadouts.stones_text(stones)})
		pl.add_theme_color_override("font_color", Color("#F0D07A"))
		pl.add_theme_font_size_override("font_size", 13 if c else 15)
		purse.add_child(pl)
		top_flow.add_child(purse)

	var context_bits: PackedStringArray = []
	if place_name != "":
		context_bits.append(place_name)
	if trader != "":
		context_bits.append(trader)
	var ctx_lbl := Label.new()
	ctx_lbl.name = "TraderContextLabel"
	ctx_lbl.text = " · ".join(context_bits) if not context_bits.is_empty() else _t("ui.text_panel.local_exchange")
	ctx_lbl.theme_type_variation = &"WoodLabel"
	ctx_lbl.add_theme_color_override("font_color", Illustrated.BONE)
	ctx_lbl.add_theme_font_size_override("font_size", 13 if c else 15)
	ctx_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ctx_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hcol.add_child(ctx_lbl)

	var is_empty_market: bool = buy_goods.is_empty() and sell_goods.is_empty()
	if is_empty_market and notice != "":
		var kept_notes: PackedStringArray = []
		for nline in notice.split("\n"):
			if not nline.to_lower().contains("no stock seen yet"):
				kept_notes.append(nline)
		notice = "\n".join(kept_notes).strip_edges()

	if notice != "":
		var notice_box := PanelContainer.new()
		notice_box.name = "MarketNoticeCard"
		notice_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		notice_box.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.SEPIA, 1, 5.0 if c else 7.0, 2))
		var nl := _make_body_label(notice, Color(Illustrated.INK, 0.88), c)
		nl.name = "MarketNoticeLabel"
		notice_box.add_child(nl)
		g.add_child(notice_box)

	# 2) Scannable Buy / Stock goods in recessed parchment well.
	if not buy_goods.is_empty():
		var buy_title: String = _t("ui.text_panel.for_sale") if bool(market.get("can_trade", true)) else _t("ui.text_panel.market_stock")
		var buy_col: VBoxContainer = _make_section_card(g, "MarketBuyWell", buy_title, c)
		for idx in buy_goods.size():
			var item: Dictionary = buy_goods[idx] if buy_goods[idx] is Dictionary else {"id": "item_%d" % idx, "name": str(buy_goods[idx])}
			buy_col.add_child(_build_market_good_card(item, "buy", stones, has_stones, is_locked_flag, lock_reason, bool(market.get("can_trade", true)), c))

	# 3) Scannable Sell goods (player's bag) in recessed parchment well.
	if not sell_goods.is_empty():
		var sell_col: VBoxContainer = _make_section_card(g, "MarketSellWell", _t("ui.text_panel.sell_from_bag"), c)
		for idx in sell_goods.size():
			var item: Dictionary = sell_goods[idx] if sell_goods[idx] is Dictionary else {"id": "sell_%d" % idx, "name": str(sell_goods[idx])}
			sell_col.add_child(_build_market_good_card(item, "sell", stones, has_stones, is_locked_flag, lock_reason, bool(market.get("can_trade", true)), c))

	if buy_goods.is_empty() and sell_goods.is_empty():
		var empty_col: VBoxContainer = _make_section_card(g, "MarketEmptyWell", _t("ui.text_panel.market_stock"), c)
		var empty_lbl := _make_body_label(_t("ui.text_panel.no_stock_seen_yet_goods_appear_when_you_trad"), Color(Illustrated.INK, 0.78), c)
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

	var card := PanelContainer.new()
	card.name = "GoodCard_" + (item_id if item_id != "" else item_name.to_lower().replace(" ", "_"))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Illustrated.recess(CARD_BG, Illustrated.SEPIA, 1, 5.0 if c else 7.0, 3))

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 3 if c else 4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(col)

	# Row 1: Good name + scarcity/price/grade pills (HFlowContainer prevents any 720p overflow).
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 4 if c else 6)
	top.add_theme_constant_override("v_separation", 2)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(top)

	var name_lbl := Label.new()
	name_lbl.name = "GoodName"
	name_lbl.text = item_name
	name_lbl.theme_type_variation = &"RowLabel"
	var item_rarity: int = int(item.get("rarity", 0))
	var name_col: Color = Illustrated.INK
	if item_rarity > 0:
		var rst: Dictionary = LinkStyle.style_of("item", str(item_rarity), "paper")
		if rst.colour is Color:
			name_col = rst.colour
	name_lbl.add_theme_color_override("font_color", name_col)
	name_lbl.add_theme_font_size_override("font_size", 13 if c else 15)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(name_lbl)

	if grade != "":
		top.add_child(_make_pill("GradeBadge", grade, Illustrated.PAPER_TILE, Illustrated.SEPIA, Illustrated.GILT, c))
	if scarcity != "":
		var sc_low: String = scarcity.to_lower()
		var sc_bg: Color = JADE_BG if (sc_low.contains("abund") or sc_low.contains("plent") or sc_low.contains("surplus")) else (CINNABAR_BG if (sc_low.contains("rare") or sc_low.contains("scarce") or sc_low.contains("short")) else AMBER_BG)
		var sc_ink: Color = JADE_INK if sc_bg == JADE_BG else (Illustrated.CINNABAR if sc_bg == CINNABAR_BG else AMBER_INK)
		top.add_child(_make_pill("ScarcityBadge", scarcity, sc_bg, Color(sc_ink, 0.50), sc_ink, c))
	if price_tag != "":
		var pt_low: String = price_tag.to_lower()
		var pt_bg: Color = JADE_BG if (pt_low.contains("low") or pt_low.contains("cheap") or pt_low.contains("deal")) else (CINNABAR_BG if (pt_low.contains("high") or pt_low.contains("steep")) else Illustrated.PAPER_TILE)
		var pt_ink: Color = JADE_INK if pt_bg == JADE_BG else (Illustrated.CINNABAR if pt_bg == CINNABAR_BG else Illustrated.GILT)
		top.add_child(_make_pill("PriceBadge", price_tag, pt_bg, Color(pt_ink, 0.50), pt_ink, c))

	if detail != "":
		var det := _make_body_label(detail, Color(Illustrated.INK, 0.80), c)
		det.name = "GoodDetail"
		det.add_theme_font_size_override("font_size", 12 if c else 13)
		col.add_child(det)

	# Row 2: Quantity & Price stats in ink / gilt / jade + aligned Buy/Sell button.
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 6)
	bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(bottom)

	var stats_flow := HFlowContainer.new()
	stats_flow.add_theme_constant_override("h_separation", 8)
	stats_flow.add_theme_constant_override("v_separation", 2)
	stats_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_flow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(stats_flow)

	if item.has("qty") or qty > 1:
		var q_lbl := Label.new()
		q_lbl.name = "GoodQty"
		q_lbl.text = _t("ui.text_panel.qty", {"p0": qty})
		q_lbl.add_theme_color_override("font_color", Illustrated.INK)
		q_lbl.add_theme_font_size_override("font_size", 12 if c else 13)
		stats_flow.add_child(q_lbl)

	if has_price:
		var p_lbl := Label.new()
		p_lbl.name = "GoodPrice"
		p_lbl.text = _t("ui.province.linh_thach", {"p0": HudReadouts.stones_text(price)})
		var p_col: Color = JADE_INK if (side == "sell" or affordable) else Illustrated.CINNABAR
		if side == "buy" and affordable and not has_stones:
			p_col = Illustrated.GILT
		p_lbl.add_theme_color_override("font_color", p_col)
		p_lbl.add_theme_font_size_override("font_size", 12 if c else 14)
		stats_flow.add_child(p_lbl)

	var show_action: bool = can_trade and (has_price or bool(item.get("actionable", false))) and item_id != ""
	if show_action:
		var verb: String = _t("ui.abode.buy") if side == "buy" else _t("ui.barter.sell")
		var act_btn := Button.new()
		act_btn.name = "TradeButton_%s_%s" % [side, item_id]
		if side == "buy":
			act_btn.theme_type_variation = &"CommitButton"
		act_btn.text = (verb + " [" + _t("ui.common.locked") + "]") if item_locked else verb
		var out_of_stock: bool = qty <= 0
		act_btn.disabled = item_locked or out_of_stock or (side == "buy" and not affordable)
		act_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		act_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		act_btn.add_theme_font_size_override("font_size", 12 if c else 13)
		if item_locked:
			TooltipLayer.set_tip(act_btn, lock_reason)
		elif out_of_stock:
			TooltipLayer.set_tip(act_btn, _t("ui.text_panel.out_of_stock"))
		elif side == "buy" and not affordable:
			TooltipLayer.set_tip(act_btn, _t("ui.text_panel.not_enough_spirit_stones"))
		act_btn.pressed.connect(func():
			trade_requested.emit(side, item_id, 1)
			action_requested.emit(side, [item_id, 1]))
		bottom.add_child(act_btn)
		if not act_btn.disabled and _first_focus_target == null:
			_first_focus_target = act_btn

	var item_card: Variant = item.get("card")
	if item_card is Dictionary and not (item_card as Dictionary).is_empty():
		TooltipLayer.set_tip(card, {
			"id": item_id if item_id != "" else item_name,
			"title": item_name,
			"item_card": item_card,
		})

	return card


# --- Mode 3: People Here ---------------------------------------------------------------------------------------------

func _build_people_here(data: Dictionary) -> void:
	var c: bool = _effective_compact()
	var is_locked_flag: bool = bool(data.get("locked", false))
	var lock_reason: String = sanitize_text(str(data.get("lock_reason", _t("ui.text_panel.actions_are_locked_while_an_event_waits"))))
	var place_name: String = sanitize_text(str(data.get("place_name", "")))
	var subtitle: String = sanitize_text(str(data.get("subtitle", "")))
	var people: Array = Array(data.get("people", []))

	if is_locked_flag:
		_header_badges.add_child(_make_locked_badge("HeaderLockedBadge", lock_reason, c))
	if not people.is_empty():
		var cnt_text: String = _t("ui.places.d_person" if people.size() == 1 else "ui.places.d_people", {"p0": people.size()})
		_header_badges.add_child(_make_pill("PeopleCountPill", cnt_text, Illustrated.PAPER_TILE, Illustrated.SEPIA, Illustrated.INK, c))

	var g: VBoxContainer = _make_ground(_body_host, c)

	if place_name != "" or subtitle != "":
		var hdr := PanelContainer.new()
		hdr.name = "PeopleHeader"
		hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.SEPIA, 1, 5.0 if c else 7.0, 2))
		var hc := VBoxContainer.new()
		hc.add_theme_constant_override("separation", 2)
		hdr.add_child(hc)
		if place_name != "":
			var pl := Label.new()
			pl.name = "PeoplePlaceLabel"
			pl.text = _t("ui.text_panel.present_at", {"p0": place_name})
			pl.theme_type_variation = &"RowLabel"
			pl.add_theme_color_override("font_color", Illustrated.GILT)
			pl.add_theme_font_size_override("font_size", 12 if c else 14)
			hc.add_child(pl)
		if subtitle != "":
			var sl := _make_body_label(subtitle, Color(Illustrated.INK, 0.85), c)
			sl.name = "PeopleSubtitle"
			hc.add_child(sl)
		g.add_child(hdr)

	if people.is_empty():
		# Legacy MapScreen path overlays _people_list below a compact header when people array is not passed.
		if subtitle == "":
			var empty_col: VBoxContainer = _make_section_card(g, "PeopleWell", _t("ui.outliner.people"), c)
			empty_col.add_child(_make_body_label(_t("ui.text_panel.no_one_else_is_here_right_now"), Color(Illustrated.INK, 0.78), c))
		return

	var well: VBoxContainer = _make_section_card(g, "PeopleWell", _t("ui.text_panel.cultivators_present"), c)
	for idx in people.size():
		var p: Dictionary = people[idx] if people[idx] is Dictionary else {"id": "p_%d" % idx, "name": str(people[idx])}
		well.add_child(_build_person_card(p, is_locked_flag, lock_reason, c))


func _build_person_card(p: Dictionary, panel_locked: bool, lock_reason: String, c: bool) -> PanelContainer:
	var pid: String = str(p.get("id", ""))
	var pname: String = sanitize_text(str(p.get("name", _t("ui.text_panel.unknown"))))
	var realm: String = sanitize_text(str(p.get("realm_label", p.get("realm", ""))))
	var sect: String = sanitize_text(str(p.get("sect", p.get("sect_name", ""))))
	var sect_id: String = str(p.get("sect_id", ""))
	var stance: String = sanitize_text(str(p.get("stance", "")))
	if stance == "" and p.has("attitude"):
		var att: int = int(p.attitude)
		stance = _t("ui.text_panel.friendly", {"p0": att}) if att >= 20 else (_t("ui.text_panel.hostile", {"p0": att}) if att <= -20 else _t("ui.text_panel.neutral", {"p0": att}))
	var met: bool = bool(p.get("met", true))
	var is_pinned: bool = bool(p.get("pinned", false))
	var can_fight: bool = bool(p.get("can_fight", true))
	var card_locked: bool = panel_locked or bool(p.get("locked", false))
	var tex: Texture2D = _resolve_person_portrait(p)

	var card := PanelContainer.new()
	card.name = "PersonCard_" + (pid if pid != "" else pname.to_lower().replace(" ", "_"))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", Illustrated.recess(CARD_BG, Illustrated.SEPIA, 1, 5.0 if c else 7.0, 3))

	var outer_row := HBoxContainer.new()
	outer_row.add_theme_constant_override("separation", 6 if c else 8)
	outer_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(outer_row)

	if tex != null:
		var med := Illustrated.medallion(tex, 36.0 if c else 44.0)
		med.name = "PersonPortrait_" + pid
		outer_row.add_child(med)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 3 if c else 4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_row.add_child(info)

	# Row 1: High-contrast name link + realm + unmet tag.
	var name_flow := HFlowContainer.new()
	name_flow.add_theme_constant_override("h_separation", 6)
	name_flow.add_theme_constant_override("v_separation", 2)
	name_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(name_flow)

	var name_link := LinkButton.new()
	name_link.name = "NameLink_" + pid
	name_link.text = pname
	name_link.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	name_link.focus_mode = Control.FOCUS_ALL
	name_link.add_theme_color_override("font_color", Illustrated.CINNABAR)
	name_link.add_theme_color_override("font_hover_color", Illustrated.INK)
	name_link.add_theme_color_override("font_focus_color", Illustrated.INK)
	name_link.add_theme_color_override("font_pressed_color", Illustrated.INK)
	name_link.add_theme_font_size_override("font_size", 14 if c else 15)
	name_link.pressed.connect(func():
		person_requested.emit(pid)
		link_activated.emit("person", pid))
	name_flow.add_child(name_link)
	if _first_focus_target == null:
		_first_focus_target = name_link

	if realm != "":
		var r_lbl := Label.new()
		r_lbl.name = "RealmLabel"
		r_lbl.text = realm
		r_lbl.add_theme_color_override("font_color", Illustrated.GILT)
		r_lbl.add_theme_font_size_override("font_size", 12 if c else 13)
		r_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_flow.add_child(r_lbl)

	if not met:
		name_flow.add_child(_make_pill("UnmetBadge", _t("ui.text_panel.not_met"), Illustrated.PAPER_TILE, Illustrated.SEPIA, Color(Illustrated.INK, 0.80), c))

	# Row 2: Sect & Stance badges.
	if sect != "" or stance != "":
		var badges := HFlowContainer.new()
		badges.name = "PersonBadges"
		badges.add_theme_constant_override("h_separation", 4 if c else 6)
		badges.add_theme_constant_override("v_separation", 2)
		info.add_child(badges)
		if sect != "":
			if sect_id != "":
				badges.add_child(_make_link_pill("SectBadge", sect, "sect", sect_id, c))
			else:
				badges.add_child(_make_pill("SectBadge", sect, Illustrated.PAPER, Illustrated.SEPIA, Illustrated.INK, c))
		if stance != "":
			var st_low: String = stance.to_lower()
			var st_bg: Color = JADE_BG if (st_low.contains("friend") or st_low.contains("allied") or st_low.contains("warm")) else (CINNABAR_BG if (st_low.contains("hostil") or st_low.contains("enemy") or st_low.contains("wary")) else AMBER_BG)
			var st_ink: Color = JADE_INK if st_bg == JADE_BG else (Illustrated.CINNABAR if st_bg == CINNABAR_BG else AMBER_INK)
			badges.add_child(_make_pill("StanceBadge", stance, st_bg, Color(st_ink, 0.50), st_ink, c))

	# Row 3: Compact action buttons (Inspect / Practice fight / Pin) in HFlowContainer so they never overflow at 720p.
	if pid != "":
		var acts := HFlowContainer.new()
		acts.name = "PersonActions"
		acts.add_theme_constant_override("h_separation", 4 if c else 6)
		acts.add_theme_constant_override("v_separation", 3)
		info.add_child(acts)

		var inspect_btn := _make_compact_action_button("InspectButton_" + pid, _t("ui.char.inspect"), c)
		inspect_btn.pressed.connect(func():
			person_requested.emit(pid)
			action_requested.emit("inspect", [pid]))
		acts.add_child(inspect_btn)

		var fight_btn := _make_compact_action_button(
			"FightButton_" + pid,
			(_t("ui.map.practice_fight") + " [" + _t("ui.common.locked") + "]") if card_locked else (_t("ui.text_panel.spar") if c else _t("ui.map.practice_fight")),
			c
		)
		fight_btn.disabled = card_locked or not can_fight
		if card_locked:
			TooltipLayer.set_tip(fight_btn, lock_reason)
		else:
			TooltipLayer.set_tip(fight_btn, _t("ui.text_panel.practice_fight_preview_nothing_changes"))
		fight_btn.pressed.connect(func():
			practice_fight_requested.emit(pid)
			action_requested.emit("practice_fight", [pid]))
		acts.add_child(fight_btn)

		var pin_btn := _make_compact_action_button("PinButton_" + pid, _t("ui.text_panel.pinned") if is_pinned else _t("ui.char.pin"), c)
		pin_btn.toggle_mode = true
		pin_btn.set_pressed_no_signal(is_pinned)
		_sync_pin_button_style(pin_btn, is_pinned, c)
		pin_btn.toggled.connect(func(on: bool):
			pin_btn.text = _t("ui.text_panel.pinned") if on else _t("ui.char.pin")
			_sync_pin_button_style(pin_btn, on, c)
			pin_toggled.emit(pid, on)
			action_requested.emit("pin", [pid, on]))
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
		card_col.add_child(_make_body_label(sanitize_text(p), Illustrated.INK, c))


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
	var stat_prefixes := ["Land:", "Climate:", "Layer 3:", "Density for you:", "Site:", "Region:", "Holder:", "Route:", "Danger:"]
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
					var tone: String = "jade" if key_lbl == "Density for you" else ("gilt" if key_lbl == "Site" else "ink")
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
			(out.people as Array).append({
				"id": "person_%d" % idx,
				"name": pname,
				"realm_label": realm_raw,
				"sect": sect_str,
				"met": not unmet,
			})
			idx += 1
		else:
			notes.append(s)
	out["subtitle"] = "\n".join(notes)
	return out


# --- Building Block Helpers ------------------------------------------------------------------------------------------

func _make_ground(parent: Control, c: bool) -> VBoxContainer:
	var p := PanelContainer.new()
	p.name = "ParchmentGround"
	p.add_theme_stylebox_override("panel", Illustrated.recess(WELL_BG, Illustrated.SEPIA, 1, 4.0 if c else 6.0, 3))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5 if c else 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(col)
	return col


func _make_section_card(parent: Control, node_name: String, heading: String, c: bool) -> VBoxContainer:
	var p := PanelContainer.new()
	p.name = node_name
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER, Illustrated.SEPIA, 1, 6.0 if c else 8.0, 2))
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4 if c else 5)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_child(col)
	if heading != "":
		var h := Label.new()
		h.name = node_name + "_Heading"
		h.text = heading.to_upper()
		h.theme_type_variation = &"RowLabel"
		h.add_theme_color_override("font_color", Illustrated.GILT)
		h.add_theme_font_size_override("font_size", 12 if c else 13)
		col.add_child(h)
		var rule := ColorRect.new()
		rule.color = Color(Illustrated.SEPIA, 0.55)
		rule.custom_minimum_size = Vector2(0, 1)
		col.add_child(rule)
	return col


func _make_body_label(text: String, col: Color, c: bool) -> Label:
	var l := Label.new()
	l.text = sanitize_text(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", 13 if c else 14)
	return l


func _make_stat_row(row: Dictionary, c: bool) -> PanelContainer:
	var box := PanelContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_stylebox_override("panel", Illustrated.recess(CARD_BG, Color(Illustrated.SEPIA, 0.72), 1, 4.0 if c else 5.0, 2))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(col)

	var lbl_str: String = sanitize_text(str(row.get("label", "")))
	var val_str: String = sanitize_text(str(row.get("value", "")))
	var tone: String = str(row.get("tone", "ink"))
	var val_col: Color = JADE_INK if tone == "jade" else (Illustrated.GILT if tone == "gilt" else (Illustrated.CINNABAR if tone == "cinnabar" else Illustrated.INK))

	if lbl_str != "":
		var k := Label.new()
		k.text = lbl_str
		k.theme_type_variation = &"RowLabel"
		k.add_theme_color_override("font_color", Illustrated.GILT)
		k.add_theme_font_size_override("font_size", 11 if c else 12)
		col.add_child(k)

	var link_kind: String = str(row.get("link_kind", ""))
	var link_id: String = str(row.get("link_id", ""))
	if link_kind != "" and link_id != "":
		col.add_child(_make_link_button("StatLink_" + link_id, val_str, link_kind, link_id, false, c))
	else:
		var v := _make_body_label(val_str, val_col, c)
		v.add_theme_font_size_override("font_size", 12 if c else 13)
		col.add_child(v)
	return box


func _make_pill(node_name: String, text: String, bg: Color, edge: Color, fg: Color, c: bool) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = node_name
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 5.0 if c else 7.0
	sb.content_margin_right = 5.0 if c else 7.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = sanitize_text(text)
	lbl.add_theme_color_override("font_color", fg)
	lbl.add_theme_font_size_override("font_size", 11 if c else 12)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lbl)
	return pill


func _make_locked_badge(node_name: String, reason: String, c: bool) -> PanelContainer:
	var pill := _make_pill(node_name, "[" + _t("ui.common.locked") + "]", LOCK_BG, LOCK_RIM, Illustrated.CINNABAR, c)
	pill.mouse_filter = Control.MOUSE_FILTER_PASS
	if reason != "":
		TooltipLayer.set_tip(pill, reason)
	return pill


func _make_link_pill(node_name: String, text: String, kind: String, target_id: String, c: bool) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = node_name
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Illustrated.PAPER
	sb.border_color = Illustrated.SEPIA
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 5.0 if c else 7.0
	sb.content_margin_right = 5.0 if c else 7.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override("panel", sb)
	pill.add_child(_make_link_button(node_name + "_Link", text, kind, target_id, true, c))
	return pill


func _make_link_button(node_name: String, text: String, kind: String, target_id: String, compact_size: bool, c: bool) -> LinkButton:
	var lb := LinkButton.new()
	lb.name = node_name
	lb.text = sanitize_text(text)
	lb.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	lb.focus_mode = Control.FOCUS_ALL
	lb.add_theme_color_override("font_color", Illustrated.CINNABAR)
	lb.add_theme_color_override("font_hover_color", Illustrated.INK)
	lb.add_theme_color_override("font_focus_color", Illustrated.INK)
	lb.add_theme_color_override("font_pressed_color", Illustrated.INK)
	lb.add_theme_font_size_override("font_size", (11 if c else 12) if compact_size else (13 if c else 14))
	lb.pressed.connect(func():
		link_activated.emit(kind, target_id)
		if kind == "person":
			person_requested.emit(target_id))
	return lb


func _make_compact_action_button(node_name: String, text: String, c: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = sanitize_text(text)
	var hpad: float = 6.0 if c else 8.0
	var vpad: float = 2.0 if c else 3.0
	var normal := StyleBoxFlat.new()
	normal.bg_color = Illustrated.PAPER_TILE
	normal.border_color = Color(Illustrated.SEPIA, 0.85)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = hpad
	normal.content_margin_right = hpad
	normal.content_margin_top = vpad
	normal.content_margin_bottom = vpad
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#EFE2BE")
	hover.border_color = Illustrated.BRASS
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = ROSEWOOD_BG
	pressed.border_color = Illustrated.BRASS
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = RosewoodTheme.DISABLED_PAPER_BG
	disabled.border_color = Color(Illustrated.SEPIA, 0.45)
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", pressed)
	b.add_theme_stylebox_override(&"hover_pressed", pressed)
	b.add_theme_stylebox_override(&"disabled", disabled)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.INK)
	b.add_theme_color_override(&"font_hover_color", Illustrated.INK)
	b.add_theme_color_override(&"font_focus_color", Illustrated.INK)
	b.add_theme_color_override(&"font_pressed_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_pressed_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_disabled_color", RosewoodTheme.DISABLED_PAPER_INK)
	b.add_theme_font_size_override(&"font_size", 12 if c else 13)
	return b


func _sync_pin_button_style(b: Button, pinned: bool, c: bool) -> void:
	if pinned:
		var on_sb := StyleBoxFlat.new()
		on_sb.bg_color = ROSEWOOD_BG
		on_sb.border_color = Illustrated.BRASS
		on_sb.set_border_width_all(1)
		on_sb.set_corner_radius_all(3)
		on_sb.content_margin_left = 6.0 if c else 8.0
		on_sb.content_margin_right = 6.0 if c else 8.0
		on_sb.content_margin_top = 2.0 if c else 3.0
		on_sb.content_margin_bottom = 2.0 if c else 3.0
		b.add_theme_stylebox_override(&"normal", on_sb)
		b.add_theme_color_override(&"font_color", Color("#F2E0B6"))
	else:
		var off_sb := StyleBoxFlat.new()
		off_sb.bg_color = Illustrated.PAPER_TILE
		off_sb.border_color = Color(Illustrated.SEPIA, 0.85)
		off_sb.set_border_width_all(1)
		off_sb.set_corner_radius_all(3)
		off_sb.content_margin_left = 6.0 if c else 8.0
		off_sb.content_margin_right = 6.0 if c else 8.0
		off_sb.content_margin_top = 2.0 if c else 3.0
		off_sb.content_margin_bottom = 2.0 if c else 3.0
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
	if KIND_LABELS.has(k):
		return _t_dyn(str(KIND_LABELS[k]))
	var pretty: String = k.replace("_", " ")
	return pretty.substr(0, 1).to_upper() + pretty.substr(1)


static func _style_scrollbar(sb: VScrollBar) -> void:
	if sb == null:
		return
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.16, 0.10, 0.07, 0.22)
	track.border_color = Color(Illustrated.GILT, 0.38)
	track.set_border_width_all(1)
	track.set_corner_radius_all(4)
	track.content_margin_left = 4.0
	track.content_margin_right = 4.0
	track.content_margin_top = 2.0
	track.content_margin_bottom = 2.0
	var grab := StyleBoxFlat.new()
	grab.bg_color = SCROLL_THUMB
	grab.border_color = Illustrated.BRASS
	grab.set_border_width_all(1)
	grab.set_corner_radius_all(3)
	grab.set_content_margin_all(4.0)
	var grab_hi := grab.duplicate() as StyleBoxFlat
	grab_hi.bg_color = SCROLL_THUMB_HI
	grab_hi.border_color = Color("#E6C882")
	var grab_down := grab.duplicate() as StyleBoxFlat
	grab_down.bg_color = SCROLL_THUMB_DOWN
	sb.add_theme_stylebox_override(&"scroll", track)
	sb.add_theme_stylebox_override(&"scroll_focus", track)
	sb.add_theme_stylebox_override(&"grabber", grab)
	sb.add_theme_stylebox_override(&"grabber_highlight", grab_hi)
	sb.add_theme_stylebox_override(&"grabber_pressed", grab_down)


static func _style_chrome_button(b: Button) -> void:
	b.custom_minimum_size = Vector2(30, 30)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var normal := StyleBoxFlat.new()
	normal.bg_color = ROSEWOOD_BG
	normal.border_color = Illustrated.BRASS
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 4.0
	normal.content_margin_right = 4.0
	normal.content_margin_top = 2.0
	normal.content_margin_bottom = 2.0
	normal.shadow_color = Color(0.06, 0.03, 0.02, 0.35)
	normal.shadow_size = 1
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ROSEWOOD_HOVER
	hover.border_color = Color("#E6C882")
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = ROSEWOOD_PRESS
	pressed.border_color = Illustrated.BRASS
	pressed.content_margin_top = 3.0
	pressed.content_margin_bottom = 1.0
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color("#241710")
	disabled.border_color = Illustrated.SEPIA
	disabled.shadow_size = 0
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", pressed)
	b.add_theme_stylebox_override(&"hover_pressed", pressed)
	b.add_theme_stylebox_override(&"disabled", disabled)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#F6ECD4"))
	b.add_theme_color_override(&"font_focus_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_pressed_color", Illustrated.BRASS)
	b.add_theme_color_override(&"font_hover_pressed_color", Illustrated.BRASS)
	b.add_theme_color_override(&"font_disabled_color", Color("#9E8E72"))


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
