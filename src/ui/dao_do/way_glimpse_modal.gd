class_name WayGlimpseModal
extends PanelContainer
## Interactive Z7 modal for System #39 The Way (Đạo) glimpse selection (`m3-way-004`, `ADR-0016`
## Decision 6, `design/gdd/dao.md` UI Requirements & `AC-DAO-15`, `ADR-0005`, `ADR-0006`).
##
## Presented automatically by [MapScreen] whenever `session.pending_blocker().kind == "way_glimpse"`.
## Displays up to `dao_offer_size` (`3`) offered Ways as rich carved-hardwood/brass cards showing
## Hán-Việt name, poetic *hiệu* title, English gloss, requirement met, 5 facets preview, one-line
## description, and `TooltipLayer` detail tips, plus `Confirm in place` `Choose` and explicit
## `Decline (uses this realm's glimpse)` actions committing off-thread via `session.way_pick_glimpse()`.
##
## Strictly stateless presentation control (`ADR-0006`, `ADR-0012`): holds zero `GameSession`, `WorldDB`,
## or `FileAccess` references, and registers 100% of tooltips through `TooltipLayer.set_tip()`.

## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null

func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()

func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key

func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())

## Emitted when the player confirms either a chosen Way (`way_id != ""`) or Decline (`way_id == ""`).
signal way_chosen(way_id: String)
## Emitted when the player opens the Game Menu while a Way Glimpse offer is waiting.
signal menu_requested()

const COMPACT_H := 760.0
const COMPACT_W := 1440.0
const SAFE_VERT_RESERVE := 112.0
const SAFE_HORIZ_MARGIN := 76.0
const MAX_WIDTH := 1120.0

const RESUME_BG := Color("#2C1E12")
const RESUME_BORDER := Color("#C9A25A")
const CONTEXT_BG := Color("#241810")
const CARD_BG := Color("#E2D4B3")
const CARD_HOV_BG := Color("#EAE0C5")
const CARD_SEL_BG := Color("#F3E8CB")
const BADGE_BG := Color("#2A1A12")
const PILL_BG := Color("#D3C096")
const REQ_PILL_BG := Color("#2B1C12")
const SCROLL_TRACK_BG := Color(0.165, 0.102, 0.071, 0.22)
const SCROLL_TRACK_BORDER := Color(0.369, 0.263, 0.086, 0.35)
const SCROLL_THUMB_BG := Color("#9E7C40")
const SCROLL_THUMB_HI := Color("#C9A25A")
const SCROLL_THUMB_HI_BORDER := Color("#E6C882")
const SCROLL_THUMB_DOWN := Color("#7D602E")

const ELEMENT_LABELS := {
	"kim": "Metal (Kim)",
	"moc": "Wood (Mộc)",
	"thuy": "Water (Thủy)",
	"hoa": "Fire (Hỏa)",
	"tho": "Earth (Thổ)",
	"bang": "Ice (Băng)",
	"loi": "Thunder (Lôi)",
	"phong": "Wind (Phong)",
	"quang": "Light (Quang)",
	"am": "Darkness (Ám)",
}

var layout_w: float = 0.0
var layout_h: float = 0.0
var reduced_motion: bool = false
var busy: bool = false

var _view: Dictionary = {}
var _selected_id: String = ""
var _armed_action: String = ""       # "" | "choose" | "decline"
var _opener: Control = null
var _cards: Dictionary = {}          # way_id -> PanelContainer
var _card_order: Array[String] = []
var _card_data: Dictionary = {}      # way_id -> card Dictionary

var _root_box := VBoxContainer.new()
var _title_lbl := Label.new()
var _badge_plate := PanelContainer.new()
var _badge_lbl := Label.new()
var _context_plate := PanelContainer.new()
var _context_lbl := Label.new()
var _resume_banner := PanelContainer.new()
var _resume_lbl := Label.new()
var _scroll := ScrollContainer.new()
var _grid := GridContainer.new()
var _status_lbl := Label.new()
var _error_lbl := Label.new()
var _confirm_bar := PanelContainer.new()
var _confirm_lbl := Label.new()
var _confirm_yes_btn := Button.new()
var _confirm_cancel_btn := Button.new()
var _menu_btn := Button.new()
var _decline_btn := Button.new()
var _choose_btn := Button.new()


func _init() -> void:
	visible = false
	name = "WayGlimpseModal"
	theme_type_variation = &"WindowPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()


func _ready() -> void:
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)


## True when Reduced Motion is active via settings or OS tri-state query (`== 1`, never truthiness).
func is_reduced_motion() -> bool:
	return reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1)


## Builds a pure-peek view Dictionary from `GameQuery.dao_ways(s)` output, optional read-only
## `effect_rules` map (`effect_name -> rule_text`), and optional `player_info`.
static func build_view(ways_data: Dictionary, effect_rules: Dictionary = {}, player_info: Dictionary = {}) -> Dictionary:
	var pending: Dictionary = Dictionary(ways_data.get("pending_way_glimpse", {}))
	var raw_cards: Array = Array(pending.get("offer_cards", []))
	var cards_out: Array = []
	for raw_c in raw_cards:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = (raw_c as Dictionary).duplicate(true)
		var cap_details: Array = []
		for raw_cn in Array(cd.get("capstones", [])):
			var cn: String = str(raw_cn)
			var rule_txt: String = ""
			var paren: int = cn.find("(")
			var en_guess: String = cn.substr(paren + 1, cn.length() - paren - 2).strip_edges() if (paren >= 0 and cn.ends_with(")")) else cn
			if effect_rules.has(en_guess):
				rule_txt = str(effect_rules[en_guess])
			elif effect_rules.has(cn):
				rule_txt = str(effect_rules[cn])
			cap_details.append({"name": cn, "rule": rule_txt})
		cd["capstone_details"] = cap_details
		cards_out.append(cd)
	var slot_k: String = str(pending.get("slot_key", "")).strip_edges()
	var is_av: bool = bool(pending.get("is_avatar", slot_k == DaoWay.AVATAR_GLIMPSE_KEY))
	return {
		"realm": int(pending.get("realm", ways_data.get("realm", 1))),
		"slot_key": slot_k,
		"is_avatar": is_av,
		"source_event": str(pending.get("source_event", "")),
		"unspent_points": int(ways_data.get("points", player_info.get("unspent_points", 0))),
		"node_cost": maxi(1, int(ways_data.get("node_cost", 2))),
		"player_name": str(player_info.get("name", "")),
		"realm_label": str(player_info.get("realm_label", "")),
		"resumed": bool(player_info.get("resumed", false)),
		"offer_cards": cards_out,
	}


## Deterministic sample view built from frozen [param gd] (or self-contained fallback) for tests & screenshots.
static func sample_view(gd: GameData = null, offer_ids: Array = ["kiem", "hoa", "thoi"]) -> Dictionary:
	var eff_rules: Dictionary = {}
	if gd != null and gd.registry != null and gd.registry.has_file("combat_effects"):
		var ef_map: Variant = gd.file("combat_effects").get("effects", {})
		if ef_map is Dictionary:
			for ek in (ef_map as Dictionary):
				var ev: Variant = (ef_map as Dictionary)[ek]
				if ev is Dictionary and str((ev as Dictionary).get("rule", "")) != "":
					eff_rules[str(ek)] = str((ev as Dictionary)["rule"])
	var cards: Array = []
	if gd != null and gd.registry != null and gd.registry.has_file(DaoWay.DATA_FILE):
		for raw_id in offer_ids:
			var wid: String = str(raw_id)
			var w: Dictionary = DaoWay.way(gd, wid)
			if w.is_empty():
				continue
			var cap_names: Array = []
			for nv in DaoWay.way_nodes(gd, wid):
				var nd: Dictionary = nv as Dictionary
				if str(nd.get("kind", "")) == "capstone":
					cap_names.append(str(nd.get("name", "")))
			cards.append({
				"id": wid,
				"name": str(w.get("name", wid)),
				"title": str(w.get("title", "")),
				"gloss": str(w.get("gloss", "")),
				"summary": str(w.get("summary", "")),
				"category": str(w.get("category", "")),
				"accent": str(w.get("accent", "#C8D6E5")),
				"req": Dictionary(w.get("req", {})).duplicate(true),
				"facets": Array(w.get("facets", [])).duplicate(true),
				"capstones": cap_names,
			})
	if cards.is_empty():
		cards = [
			{
				"id": "kiem",
				"name": "Kiếm Đạo",
				"title": "Kiếm Tâm Thông Minh",
				"gloss": "The Sword — a Sword Heart, Clear and Bright",
				"summary": "Precision blades, flying swords, cold steel, edge body, and unmoving sword intent.",
				"category": "arms",
				"accent": "#C8D6E5",
				"req": {},
				"facets": [
					{"id": "heart", "name": "Kiếm Tâm", "gloss": "Sword Heart"},
					{"id": "cold", "name": "Hàn Phong", "gloss": "Cold Edge"},
					{"id": "intent", "name": "Kiếm Ý", "gloss": "Sword Intent"},
					{"id": "flying", "name": "Phi Kiếm", "gloss": "Flying Swords"},
					{"id": "body", "name": "Kiếm Thể", "gloss": "Edge Body"},
				],
				"capstones": ["Nhất Kiếm (One Sword)", "Vạn Kiếm Quy Tông (Ten Thousand Swords)"],
			},
		]
	var ways_data: Dictionary = {
		"points": 24,
		"node_cost": 2,
		"realm": 1,
		"pending_way_glimpse": {
			"realm": 1,
			"offer": offer_ids,
			"source_event": "dao_glimpse_foundation",
			"offer_cards": cards,
		},
	}
	return build_view(ways_data, eff_rules, {
		"name": "Lâm Phong",
		"realm_label": "Trúc Cơ Sơ Kỳ",
		"resumed": false,
	})


## Opens the modal with [param view_data] (deep-copied) and remembers [param opener] for focus return.
func open_modal(view_data: Dictionary, opener: Control = null) -> void:
	_refresh_chrome_locale()
	_view = view_data.duplicate(true)
	_selected_id = ""
	_armed_action = ""
	_opener = opener
	busy = false
	_error_lbl.text = ""
	_error_lbl.visible = false
	_rebuild()
	visible = true
	fit_viewport(layout_w, layout_h)
	_refit_deferred.call_deferred()
	if not _card_order.is_empty():
		var first_card: Control = _cards.get(_card_order[0]) as Control
		if first_card != null:
			_focus_now.bind(first_card).call_deferred()


## Closes the modal cleanly and restores focus to [member _opener] when still valid.
func close_modal() -> void:
	if not visible:
		return
	visible = false
	busy = false
	_armed_action = ""
	var back: Control = _opener
	_opener = null
	if back != null and is_instance_valid(back) and back.is_inside_tree() and back.is_visible_in_tree():
		_focus_now.bind(back).call_deferred()


## Disarms an armed `Confirm in place` (Choose or Decline) on `Esc`. Returns true if it consumed `Esc`.
func cancel_inline() -> bool:
	if _armed_action != "":
		_armed_action = ""
		_sync_controls()
		return true
	return false


## Marks off-thread `way_pick_glimpse()` execution in progress ([param on]) with optional status [param text].
func set_busy(on: bool, text: String = "") -> void:
	busy = on
	if text != "":
		_status_lbl.text = text
	_sync_controls()


## Displays a refusal or commit error line (announced via `AccessibilityServer.LIVE_ASSERTIVE`).
func show_error(text: String) -> void:
	_error_lbl.text = text
	_error_lbl.visible = text != ""


## Selects offered Way [param way_id] (clears any armed Decline confirm).
func select_way(way_id: String) -> bool:
	if busy or not _cards.has(way_id):
		return false
	_selected_id = way_id
	if _armed_action == "decline":
		_armed_action = ""
	_error_lbl.text = ""
	_error_lbl.visible = false
	_sync_card_styles()
	_sync_controls()
	return true


## Returns the currently selected Way ID (`""` when none selected).
func selected_way_id() -> String:
	return _selected_id


## Returns the currently armed Confirm-in-place action (`""`, `"choose"`, or `"decline"`).
func armed_action() -> String:
	return _armed_action


## Arms `Confirm in place` for Choose (requires a selected Way).
func arm_choose() -> bool:
	if busy or _selected_id == "" or not _cards.has(_selected_id):
		return false
	_armed_action = "choose"
	_sync_controls()
	if _confirm_yes_btn != null and is_inside_tree():
		_focus_now.bind(_confirm_yes_btn).call_deferred()
	return true


## Arms `Confirm in place` for Decline (explicitly consumes this realm's glimpse).
func arm_decline() -> bool:
	if busy:
		return false
	_armed_action = "decline"
	_sync_controls()
	if _confirm_yes_btn != null and is_inside_tree():
		_focus_now.bind(_confirm_yes_btn).call_deferred()
	return true


## Confirms the currently armed action (`"choose"` -> emits `way_chosen(selected_id)`; `"decline"` -> emits `way_chosen("")`).
func confirm_armed() -> bool:
	if busy or _armed_action == "":
		return false
	var act: String = _armed_action
	_armed_action = ""
	_sync_controls()
	if act == "decline":
		way_chosen.emit("")
		return true
	if act == "choose" and _selected_id != "" and _cards.has(_selected_id):
		way_chosen.emit(_selected_id)
		return true
	return false


## Ordered Way IDs currently offered by the modal.
func offered_way_ids() -> Array[String]:
	return _card_order.duplicate()


## Number of offered Way cards rendered.
func card_count() -> int:
	return _card_order.size()


## Returns the `PanelContainer` card control for [param way_id] (for tests & tooltip verification).
func card_control(way_id: String) -> Control:
	return _cards.get(way_id, null) as Control


## Builds the `TooltipLayer` content dictionary for an offered Way card [param way_id].
func card_tooltip_content(way_id: String) -> Dictionary:
	var cd: Dictionary = _card_data.get(way_id, {}) as Dictionary
	if cd.is_empty():
		return {}
	var wname: String = str(cd.get("name", way_id))
	var wtitle: String = str(cd.get("title", ""))
	var wgloss: String = str(cd.get("gloss", ""))
	var wsum: String = str(cd.get("summary", ""))
	var req_s: String = _format_requirement_met(Dictionary(cd.get("req", {})))
	var lines: Array = []
	var facet_parts: PackedStringArray = []
	for raw_f in Array(cd.get("facets", [])):
		if raw_f is Dictionary:
			var fd: Dictionary = raw_f as Dictionary
			facet_parts.append("%s (%s)" % [str(fd.get("name", "")), str(fd.get("gloss", ""))])
	if not facet_parts.is_empty():
		lines.append(_t("ui.way.facets_prefix", {"facets": " · ".join(facet_parts)}))
	var caps: Array = Array(cd.get("capstone_details", []))
	if not caps.is_empty():
		var cnames: PackedStringArray = []
		for raw_cap in caps.slice(0, 4):
			if raw_cap is Dictionary:
				cnames.append(str((raw_cap as Dictionary).get("name", "")))
		lines.append(_t("ui.way.glimpse.capstones_preview", {"count": caps.size(), "names": ", ".join(cnames)}))
		var first_rule: String = str((caps[0] as Dictionary).get("rule", "")) if caps[0] is Dictionary else ""
		if first_rule != "":
			lines.append("• %s: %s" % [str((caps[0] as Dictionary).get("name", "")), first_rule])
	return {
		"id": "way_glimpse_card:" + way_id,
		"title": "%s  ·  %s" % [wname, wtitle] if wtitle != "" else wname,
		"fact": "%s · %s" % [wgloss, req_s],
		"summary": wsum,
		"lines": lines,
	}


## Refits modal width & scroll height strictly inside the Z1..Z4 safe corridor at 720p and 1080p.
func fit_viewport(w: float = 0.0, h: float = 0.0) -> void:
	var vw: float = w
	var vh: float = h
	if vw <= 0.0 or vh <= 0.0:
		if is_inside_tree():
			var vr: Vector2 = get_viewport_rect().size
			if vw <= 0.0:
				vw = vr.x
			if vh <= 0.0:
				vh = vr.y
	if vw <= 0.0:
		vw = 1280.0
	if vh <= 0.0:
		vh = 720.0
	var is_compact: bool = vh <= COMPACT_H or vw < COMPACT_W
	var target_w: float = clampf(vw - SAFE_HORIZ_MARGIN, 620.0, MAX_WIDTH)
	custom_minimum_size.x = target_w
	var inner_w: float = target_w - 40.0
	for lbl in [_context_lbl, _resume_lbl, _status_lbl, _error_lbl]:
		(lbl as Control).custom_minimum_size.x = inner_w
	_root_box.add_theme_constant_override("separation", 4 if is_compact else 8)
	_grid.add_theme_constant_override("h_separation", 8 if is_compact else 12)
	_grid.add_theme_constant_override("v_separation", 6 if is_compact else 10)

	var max_modal_h: float = maxf(420.0, vh - (156.0 if is_compact else 260.0))
	var chrome_est: float = (218.0 if is_compact else 244.0) + (44.0 if _resume_banner.visible else 0.0)
	var max_scroll_h: float = maxf(280.0, max_modal_h - chrome_est)
	var target_scroll_h: float = minf(max_scroll_h, 315.0 if is_compact else 350.0)
	_scroll.custom_minimum_size = Vector2(target_w - 28.0, target_scroll_h)


func _refresh_chrome_locale() -> void:
	_confirm_cancel_btn.text = _t("ui.dao_do.cancel")
	_menu_btn.text = _t("ui.perk.game_menu_esc")
	TooltipLayer.set_tip(_menu_btn, {
		"title": _t("ui.perk.game_menu"),
		"summary": _t("ui.way.glimpse.menu_tip"),
	})
	_decline_btn.text = _t("ui.way.glimpse.decline_btn")
	TooltipLayer.set_tip(_decline_btn, {
		"title": _t("ui.way.glimpse.decline_btn"),
		"summary": _t("ui.way.glimpse.decline_tip"),
	})


## Refreshes localized chrome labels cleanly without mutating gameplay state.
func refresh_locale() -> void:
	_refresh_chrome_locale()
	if visible and not _view.is_empty():
		var sel: String = _selected_id
		var arm: String = _armed_action
		_rebuild()
		if sel != "" and _cards.has(sel):
			_selected_id = sel
		_armed_action = arm
		_sync_card_styles()
		_sync_controls()


# --- Layout Construction --------------------------------------------------------------------------

func _build_shell() -> void:
	_root_box.name = "WayGlimpseRoot"
	_root_box.add_theme_constant_override("separation", 7)
	add_child(_root_box)

	# Header row: Title + Realm/Count badge
	var head_row := HBoxContainer.new()
	head_row.name = "HeaderRow"
	head_row.add_theme_constant_override("separation", 10)
	_root_box.add_child(head_row)

	_title_lbl.name = "GlimpseTitle"
	_title_lbl.theme_type_variation = &"TitleLabel"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head_row.add_child(_title_lbl)

	_badge_plate.name = "GlimpseBadge"
	_badge_plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_badge_plate.add_theme_stylebox_override(&"panel", Illustrated.box(BADGE_BG, Illustrated.BRASS, 1, 5.0, 3))
	_badge_lbl.name = "GlimpseBadgeLabel"
	_badge_lbl.add_theme_color_override("font_color", Illustrated.BONE)
	_badge_lbl.add_theme_font_size_override("font_size", 14)
	_badge_plate.add_child(_badge_lbl)
	head_row.add_child(_badge_plate)

	# Advisor & shared-point context plate
	_context_plate.name = "GlimpseContext"
	_context_plate.add_theme_stylebox_override(&"panel", Illustrated.box(CONTEXT_BG, Color(Illustrated.BRASS, 0.85), 1, 7.0, 3))
	_context_lbl.name = "GlimpseContextLabel"
	_context_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_context_lbl.add_theme_color_override("font_color", Color("#F3E1BA"))
	_context_lbl.add_theme_font_size_override("font_size", 14)
	_context_plate.add_child(_context_lbl)
	_root_box.add_child(_context_plate)

	# Reload-safe resume banner
	_resume_banner.name = "GlimpseResumeBanner"
	_resume_banner.add_theme_stylebox_override(&"panel", Illustrated.box(RESUME_BG, RESUME_BORDER, 2, 7.0, 3))
	_resume_banner.visible = false
	_resume_lbl.name = "GlimpseResumeLabel"
	_resume_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_resume_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_resume_lbl.add_theme_color_override("font_color", Color("#F5E6C4"))
	_resume_lbl.add_theme_font_size_override("font_size", 14)
	_resume_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_resume_banner.add_child(_resume_lbl)
	_root_box.add_child(_resume_banner)

	_root_box.add_child(HSeparator.new())

	# Scrollable 3-card Way grid
	_scroll.name = "GlimpseCardScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_style_scrollbar(_scroll.get_v_scroll_bar())
	_root_box.add_child(_scroll)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 2)
	pad.add_theme_constant_override("margin_right", 6)
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 4)
	_scroll.add_child(pad)

	_grid.name = "WayOfferGrid"
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	pad.add_child(_grid)

	_root_box.add_child(HSeparator.new())

	# Status + Assertive Error lines
	_status_lbl.name = "GlimpseStatus"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_root_box.add_child(_status_lbl)

	_error_lbl.name = "GlimpseError"
	_error_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_lbl.add_theme_color_override("font_color", Illustrated.CINNABAR)
	_error_lbl.add_theme_font_size_override("font_size", 14)
	_error_lbl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_error_lbl.visible = false
	_root_box.add_child(_error_lbl)

	# Confirm-in-place inline bar (shown when Choose or Decline is armed)
	_confirm_bar.name = "GlimpseConfirmBar"
	_confirm_bar.add_theme_stylebox_override(&"panel", Illustrated.box(RESUME_BG, RESUME_BORDER, 2, 7.0, 3))
	_confirm_bar.visible = false
	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 10)
	_confirm_bar.add_child(c_row)
	_confirm_lbl.name = "GlimpseConfirmLabel"
	_confirm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_lbl.add_theme_color_override("font_color", Color("#F5E6C4"))
	_confirm_lbl.add_theme_font_size_override("font_size", 14)
	c_row.add_child(_confirm_lbl)
	_confirm_yes_btn.name = "GlimpseConfirmYes"
	_confirm_yes_btn.theme_type_variation = &"CommitButton"
	_confirm_yes_btn.custom_minimum_size = Vector2(150, 34)
	_confirm_yes_btn.pressed.connect(func(): confirm_armed())
	c_row.add_child(_confirm_yes_btn)
	_confirm_cancel_btn.name = "GlimpseConfirmCancel"
	_confirm_cancel_btn.text = _t("ui.dao_do.cancel")
	_confirm_cancel_btn.custom_minimum_size = Vector2(96, 34)
	_confirm_cancel_btn.pressed.connect(func(): cancel_inline())
	c_row.add_child(_confirm_cancel_btn)
	_root_box.add_child(_confirm_bar)

	# Footer action bar
	var foot := HBoxContainer.new()
	foot.name = "GlimpseFooter"
	foot.add_theme_constant_override("separation", 10)
	_root_box.add_child(foot)

	_menu_btn.name = "GlimpseGameMenuBtn"
	_menu_btn.text = _t("ui.perk.game_menu_esc")
	_menu_btn.custom_minimum_size = Vector2(144, 36)
	TooltipLayer.set_tip(_menu_btn, {
		"title": _t("ui.perk.game_menu"),
		"summary": _t("ui.way.glimpse.menu_tip"),
	})
	_menu_btn.pressed.connect(func():
		if not busy:
			menu_requested.emit())
	foot.add_child(_menu_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)

	_decline_btn.name = "GlimpseDeclineBtn"
	_decline_btn.text = _t("ui.way.glimpse.decline_btn")
	_decline_btn.custom_minimum_size = Vector2(230, 36)
	TooltipLayer.set_tip(_decline_btn, {
		"title": _t("ui.way.glimpse.decline_btn"),
		"summary": _t("ui.way.glimpse.decline_tip"),
	})
	_decline_btn.pressed.connect(func(): arm_decline())
	foot.add_child(_decline_btn)

	_choose_btn.name = "GlimpseChooseBtn"
	_choose_btn.theme_type_variation = &"CommitButton"
	_choose_btn.custom_minimum_size = Vector2(210, 36)
	_choose_btn.disabled = true
	_choose_btn.pressed.connect(func(): arm_choose())
	foot.add_child(_choose_btn)


func _rebuild() -> void:
	for ch in _grid.get_children():
		_grid.remove_child(ch)
		ch.queue_free()
	_cards.clear()
	_card_order.clear()
	_card_data.clear()

	var cards: Array = Array(_view.get("offer_cards", []))
	var count: int = cards.size()
	var unspent: int = int(_view.get("unspent_points", 0))
	var cost: int = maxi(1, int(_view.get("node_cost", 2)))
	var rlabel: String = str(_view.get("realm_label", "")).strip_edges()
	var pname: String = str(_view.get("player_name", "")).strip_edges()

	var is_avatar: bool = bool(_view.get("is_avatar", false))
	_title_lbl.text = _t("ui.way.glimpse.avatar_title") if is_avatar else _t("ui.way.glimpse.title")
	var av_badge_part: String = (_t("ui.way.avatar_badge") + " · ") if is_avatar else ""
	_badge_lbl.text = av_badge_part + ("%s · " % rlabel if rlabel != "" else "") + _t("ui.way.glimpse.offered_count", {"count": count})
	var who_prefix: String = ("%s · " % pname) if pname != "" else ""
	var ctx_main: String = who_prefix + _t("ui.way.glimpse.context_line", {
		"unspent": unspent,
		"cost": cost,
		"cap_pts": 10 * cost,
	})
	_context_lbl.text = ("%s  %s" % [_t("ui.way.glimpse.avatar_notice"), ctx_main]) if is_avatar else ctx_main

	var resumed: bool = bool(_view.get("resumed", false))
	_resume_banner.visible = resumed
	_resume_lbl.text = _t("ui.way.glimpse.resumed_banner") if resumed else ""

	_grid.columns = clampi(count, 1, 3)
	for raw_c in cards:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		var wid: String = str(cd.get("id", ""))
		if wid == "":
			continue
		_card_data[wid] = cd
		var card: PanelContainer = _make_way_card(cd)
		_grid.add_child(card)
		_cards[wid] = card
		_card_order.append(wid)

	_wire_card_focus()
	_sync_card_styles()
	_sync_controls()
	accessibility_name = "%s (%s)" % [_title_lbl.text, _badge_lbl.text]


func _make_way_card(cd: Dictionary) -> PanelContainer:
	var wid: String = str(cd.get("id", ""))
	var wname: String = str(cd.get("name", wid))
	var wtitle: String = str(cd.get("title", ""))
	var wgloss: String = str(cd.get("gloss", ""))
	var wsum: String = str(cd.get("summary", ""))
	var accent_c: Color = Color.from_string(str(cd.get("accent", "#C8D6E5")), Color("#C8D6E5"))
	var req_s: String = _format_requirement_met(Dictionary(cd.get("req", {})))
	var facets: Array = Array(cd.get("facets", []))
	var capstones: Array = Array(cd.get("capstones", []))

	var card := PanelContainer.new()
	card.name = "WayOfferCard_" + wid
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_ALL
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.set_meta(&"way_id", wid)
	card.set_meta(&"way_name", wname)
	card.set_meta(&"hovered", false)

	var col := VBoxContainer.new()
	col.name = "CardCol"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 3)
	card.add_child(col)

	# Top accent ribbon
	var accent_bar := ColorRect.new()
	accent_bar.color = accent_c
	accent_bar.custom_minimum_size = Vector2(0, 4)
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(accent_bar)

	# Hán-Việt Way name + selected mark
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 6)
	col.add_child(top_row)

	var name_lbl := Label.new()
	name_lbl.name = "CardName"
	name_lbl.text = wname
	name_lbl.theme_type_variation = &"HeadingLabel"
	name_lbl.add_theme_font_size_override("font_size", 18)
	name_lbl.add_theme_color_override("font_color", Illustrated.INK)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(name_lbl)

	var sel_mark := Label.new()
	sel_mark.name = "SelectedMark"
	sel_mark.text = "✓"
	sel_mark.add_theme_color_override("font_color", Illustrated.CINNABAR)
	sel_mark.add_theme_font_size_override("font_size", 18)
	sel_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sel_mark.visible = false
	top_row.add_child(sel_mark)

	# Poetic hiệu title & English gloss
	if wtitle != "":
		var hieu_lbl := Label.new()
		hieu_lbl.name = "CardHieu"
		hieu_lbl.text = wtitle
		hieu_lbl.add_theme_font_size_override("font_size", 15)
		hieu_lbl.add_theme_color_override("font_color", Color("#5A3418"))
		hieu_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hieu_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(hieu_lbl)

	if wgloss != "":
		var gloss_lbl := Label.new()
		gloss_lbl.name = "CardGloss"
		gloss_lbl.text = wgloss
		gloss_lbl.add_theme_font_size_override("font_size", 14)
		gloss_lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.85))
		gloss_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gloss_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(gloss_lbl)

	# Requirement met pill
	var req_pill := PanelContainer.new()
	req_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	req_pill.add_theme_stylebox_override(&"panel", Illustrated.box(REQ_PILL_BG, Illustrated.BRASS_DIM, 1, 4.0, 2))
	var req_lbl := Label.new()
	req_lbl.name = "CardRequirement"
	req_lbl.text = req_s
	req_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	req_lbl.add_theme_font_size_override("font_size", 13)
	req_lbl.add_theme_color_override("font_color", Color("#E8D3A4"))
	req_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	req_pill.add_child(req_lbl)
	col.add_child(req_pill)

	# One-line description
	var desc_lbl := Label.new()
	desc_lbl.name = "CardSummary"
	desc_lbl.text = wsum
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_lbl.add_theme_font_size_override("font_size", 14)
	desc_lbl.add_theme_color_override("font_color", Illustrated.INK)
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(desc_lbl)

	var sep := ColorRect.new()
	sep.color = Color(Illustrated.SEPIA, 0.45)
	sep.custom_minimum_size = Vector2(0, 1)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sep)

	# 5 Facets preview (compact wrapped block so all 5 facets + capstones fit cleanly at 720p with zero clipping)
	var facets_hdr := Label.new()
	facets_hdr.text = _t("ui.way.glimpse.five_facets")
	facets_hdr.add_theme_font_size_override("font_size", 13)
	facets_hdr.add_theme_color_override("font_color", Color("#5A3418"))
	facets_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(facets_hdr)

	var facet_parts := PackedStringArray()
	for raw_f in facets:
		if not (raw_f is Dictionary):
			continue
		var fd: Dictionary = raw_f as Dictionary
		var fn: String = str(fd.get("name", ""))
		var fg: String = str(fd.get("gloss", ""))
		facet_parts.append("%s (%s)" % [fn, fg] if fg != "" else fn)
	var facet_lbl := Label.new()
	facet_lbl.name = "CardFacets"
	facet_lbl.text = " · ".join(facet_parts)
	facet_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	facet_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facet_lbl.add_theme_font_size_override("font_size", 13)
	facet_lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.92))
	facet_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(facet_lbl)

	# Capstones preview footer inside card
	if not capstones.is_empty():
		var cap_preview := PackedStringArray()
		for raw_c in capstones.slice(0, 3):
			cap_preview.append(str(raw_c))
		var suffix: String = "…" if capstones.size() > 3 else ""
		var cap_lbl := Label.new()
		cap_lbl.name = "CardCapstones"
		cap_lbl.text = _t("ui.way.glimpse.capstones_preview", {"count": capstones.size(), "names": ", ".join(cap_preview) + suffix})
		cap_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cap_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		cap_lbl.add_theme_font_size_override("font_size", 13)
		cap_lbl.add_theme_color_override("font_color", Color("#6B3B1A"))
		cap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(cap_lbl)

	TooltipLayer.set_tip(card, card_tooltip_content(wid))
	card.accessibility_name = "%s, %s. %s. %s. %s" % [wname, wtitle, wgloss, req_s, wsum]

	card.gui_input.connect(_on_card_gui_input.bind(wid))
	card.mouse_entered.connect(_on_card_hover.bind(wid, true))
	card.mouse_exited.connect(_on_card_hover.bind(wid, false))
	card.focus_entered.connect(_on_card_focus_changed.bind(wid, true))
	card.focus_exited.connect(_on_card_focus_changed.bind(wid, false))
	return card


func _format_requirement_met(req: Dictionary) -> String:
	if req.is_empty():
		return _t("ui.way.req.open")
	var parts: PackedStringArray = []
	for grp in ["elements", "variants"]:
		var gv: Variant = req.get(grp, null)
		if gv is Dictionary:
			for ek in (gv as Dictionary):
				var el_lbl: String = str(ELEMENT_LABELS.get(str(ek), str(ek).capitalize()))
				parts.append("%s ≥ %d" % [el_lbl, int((gv as Dictionary)[ek])])
	if req.has("min_base_elements"):
		parts.append(_t("ui.way.req.min_elements", {"count": int(req["min_base_elements"])}))
	var tk: Variant = req.get("tech_kinds", null)
	if tk is Array and not (tk as Array).is_empty():
		parts.append(_t("ui.way.req.technique", {"kinds": ", ".join(PackedStringArray((tk as Array).map(func(x): return str(x))))}))
	if parts.is_empty():
		return _t("ui.way.req.open")
	return _t("ui.way.req.met_prefix", {"req": ", ".join(parts)})


func _on_card_gui_input(event: InputEvent, wid: String) -> void:
	if busy:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			select_way(wid)
			var card: Control = _cards.get(wid) as Control
			if card != null:
				card.grab_focus()
			accept_event()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and (ke.physical_keycode == KEY_ENTER or ke.physical_keycode == KEY_KP_ENTER or ke.physical_keycode == KEY_SPACE):
			if _selected_id == wid:
				arm_choose()
			else:
				select_way(wid)
			accept_event()
	elif event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed and jb.button_index == JOY_BUTTON_A:
			if _selected_id == wid:
				arm_choose()
			else:
				select_way(wid)
			accept_event()


func _on_card_hover(wid: String, on: bool) -> void:
	var card: PanelContainer = _cards.get(wid) as PanelContainer
	if card != null:
		card.set_meta(&"hovered", on)
		_sync_card_styles()


func _on_card_focus_changed(wid: String, focused: bool) -> void:
	var card: PanelContainer = _cards.get(wid) as PanelContainer
	if card != null:
		card.set_meta(&"focused", focused)
		_sync_card_styles()


func _wire_card_focus() -> void:
	var n: int = _card_order.size()
	for i in n:
		var c: Control = _cards[_card_order[i]] as Control
		var prev_c: Control = _cards[_card_order[(i - 1 + n) % n]] as Control
		var next_c: Control = _cards[_card_order[(i + 1) % n]] as Control
		c.focus_neighbor_left = c.get_path_to(prev_c)
		c.focus_neighbor_right = c.get_path_to(next_c)
		c.focus_neighbor_bottom = c.get_path_to(_choose_btn)


func _sync_card_styles() -> void:
	for wid in _card_order:
		var card: PanelContainer = _cards.get(wid) as PanelContainer
		if card == null:
			continue
		var is_sel: bool = (wid == _selected_id)
		var is_hov: bool = bool(card.get_meta(&"hovered", false))
		var is_foc: bool = bool(card.get_meta(&"focused", false))
		var bg: Color = CARD_SEL_BG if is_sel else (CARD_HOV_BG if is_hov else CARD_BG)
		var bd: Color = Illustrated.CINNABAR if is_sel else (Illustrated.BRASS if (is_hov or is_foc) else Illustrated.SEPIA)
		var bw: int = 3 if is_sel else (2 if (is_hov or is_foc) else 1)
		var sb := Illustrated.box(bg, bd, bw, 10.0, 4)
		card.add_theme_stylebox_override(&"panel", sb)
		var sm: Label = card.find_child("SelectedMark", true, false) as Label
		if sm != null:
			sm.visible = is_sel


func _sync_controls() -> void:
	var has_sel: bool = _selected_id != "" and _cards.has(_selected_id)
	var sel_name: String = str((_card_data.get(_selected_id, {}) as Dictionary).get("name", _selected_id)) if has_sel else ""

	_menu_btn.disabled = busy
	_decline_btn.disabled = busy
	_choose_btn.disabled = busy or not has_sel
	_choose_btn.text = _t("ui.way.glimpse.choose_named", {"name": sel_name}) if has_sel else _t("ui.way.glimpse.choose_placeholder")
	TooltipLayer.set_tip(_choose_btn, {
		"title": _choose_btn.text,
		"summary": _t("ui.way.glimpse.choose_tip_ready", {"name": sel_name}) if has_sel else _t("ui.way.glimpse.choose_tip_empty"),
	})

	var is_avatar: bool = bool(_view.get("is_avatar", false))
	if _armed_action == "choose" and has_sel:
		_confirm_bar.visible = true
		var choose_key: String = "ui.way.glimpse.confirm_choose_avatar_prompt" if is_avatar else "ui.way.glimpse.confirm_choose_prompt"
		_confirm_lbl.text = _t(choose_key, {"name": sel_name})
		_confirm_yes_btn.text = _t("ui.way.glimpse.confirm_choose_btn", {"name": sel_name})
		_confirm_yes_btn.disabled = busy
		_confirm_cancel_btn.disabled = busy
	elif _armed_action == "decline":
		_confirm_bar.visible = true
		var dec_key: String = "ui.way.glimpse.confirm_decline_avatar_prompt" if is_avatar else "ui.way.glimpse.confirm_decline_prompt"
		_confirm_lbl.text = _t(dec_key)
		_confirm_yes_btn.text = _t("ui.way.glimpse.confirm_decline_btn")
		_confirm_yes_btn.disabled = busy
		_confirm_cancel_btn.disabled = busy
	else:
		_confirm_bar.visible = false

	if not busy:
		if has_sel:
			_status_lbl.text = _t("ui.way.glimpse.status_selected", {"name": sel_name})
		else:
			_status_lbl.text = _t("ui.way.glimpse.status_prompt")


func _style_scrollbar(sb: ScrollBar) -> void:
	if sb == null:
		return
	var track := StyleBoxFlat.new()
	track.bg_color = SCROLL_TRACK_BG
	track.border_color = SCROLL_TRACK_BORDER
	track.set_border_width_all(1)
	track.set_corner_radius_all(3)
	sb.add_theme_stylebox_override(&"scroll", track)
	var grab := StyleBoxFlat.new()
	grab.bg_color = SCROLL_THUMB_BG
	grab.border_color = SCROLL_THUMB_HI_BORDER
	grab.set_border_width_all(1)
	grab.set_corner_radius_all(3)
	sb.add_theme_stylebox_override(&"grabber", grab)
	var grab_hi := grab.duplicate() as StyleBoxFlat
	grab_hi.bg_color = SCROLL_THUMB_HI
	sb.add_theme_stylebox_override(&"grabber_highlight", grab_hi)
	var grab_down := grab.duplicate() as StyleBoxFlat
	grab_down.bg_color = SCROLL_THUMB_DOWN
	sb.add_theme_stylebox_override(&"grabber_pressed", grab_down)


func _on_viewport_resized() -> void:
	if visible:
		fit_viewport(layout_w, layout_h)


func _refit_deferred() -> void:
	if visible and is_inside_tree():
		fit_viewport(layout_w, layout_h)


func _focus_now(c: Control) -> void:
	if c != null and is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
		c.grab_focus()
