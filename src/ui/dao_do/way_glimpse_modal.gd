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


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


## Emitted when the player confirms either a chosen Way (`way_id != ""`) or Decline (`way_id == ""`).
signal way_chosen(way_id: String)
## Emitted when the player opens the Game Menu while a Way Glimpse offer is waiting.
signal menu_requested
## Emitted when the player requests the 1x realm glimpse reroll (`session.way_reroll_glimpse()`).
signal reroll_requested
## Emitted alongside [signal reroll_requested] carrying the selected Dao category focus (`""` = Balanced).
signal reroll_with_focus_requested(focus_category: String)
## Emitted when the player requests a focused Dao Way glimpse with [param focus_category] (`""` = Balanced).
signal glimpse_requested(focus_category: String)
## Emitted when the player changes the Dao Category Focus / Sect-Stele Attunement selector.
signal focus_category_changed(focus_category: String)

const FOCUS_CATEGORIES: Array[String] = [
	"",
	"arms",
	"arts",
	"companion",
	"craft",
	"defense",
	"element",
	"heaven",
	"life",
	"rules",
	"soul",
]

const FOCUS_CATEGORY_FALLBACKS := {
	"": "Balanced (All Categories)",
	"arms": "Arms (Weapons & Blades)",
	"arts": "Arts (Combat Styles)",
	"companion": "Companion (Beasts & Swarms)",
	"craft": "Craft (Alchemy, Forge & Wards)",
	"defense": "Defense (Body & Wards)",
	"element": "Element (Five Elements & Variants)",
	"heaven": "Heaven (Fate, Time & Sky)",
	"life": "Life (Vitality & Longevity)",
	"rules": "Rules (Formations & Laws)",
	"soul": "Soul (Spirit & Mind)",
}

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const COMPACT_H := 760.0
const COMPACT_W := 1440.0
const SAFE_VERT_RESERVE := 112.0
const SAFE_HORIZ_MARGIN := 76.0
const MAX_WIDTH := 1120.0

const RESUME_BG := Color("#2C1E12")
const RESUME_BORDER := Color("#C9A25A")
const HEADER_PLAQUE_BG := Color("#24160F")
const EMBLEM_SOCKET_BG := Color("#22150E")
const CONTEXT_BG := Color("#241810")
const CARD_BG := Color("#E2D4B3")
const CARD_HOV_BG := Color("#EAE0C5")
const CARD_SEL_BG := Color("#F3E8CB")
const BADGE_BG := Color("#2A1A12")
const PILL_BG := Color("#D3C096")
const REQ_PILL_BG := Color("#2B1C12")
const WATERMARK_BAGUA_PATH := "res://assets/ui/ornaments/watermark_bagua.png"
const SCROLL_TRACK_BG := Color(0.165, 0.102, 0.071, 0.22)
const SCROLL_TRACK_BORDER := Color(0.369, 0.263, 0.086, 0.35)
const SCROLL_THUMB_BG := Color("#9E7C40")
const SCROLL_THUMB_HI := Color("#C9A25A")
const SCROLL_THUMB_HI_BORDER := Color("#E6C882")
const SCROLL_THUMB_DOWN := Color("#7D602E")

const SUMMARY_INSET_BG := Color("#D8C7A0")
const FACET_CHIP_BG := Color("#D4C298")

static var _bagua_tex_checked: bool = false
static var _bagua_tex: Texture2D = null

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
var colourblind: bool = false
var busy: bool = false
## Optional read-only Effect `not_run` lookup (`effect_name -> {not_run, out_of_fight_live}` or bool)
## injected from [method GameQuery.way_effect_not_run_map] so permanent Way offer cards warn before committing.
var effect_not_run: Dictionary = {}

var _view: Dictionary = {}
var _selected_id: String = ""
var _armed_action: String = ""  # "" | "choose" | "decline"
var _focus_category: String = ""  # "" = Balanced, or one of FOCUS_CATEGORIES (dao.json)
var _opener: Control = null
var _cards: Dictionary = {}  # way_id -> PanelContainer
var _card_order: Array[String] = []
var _card_data: Dictionary = {}  # way_id -> card Dictionary

var _root_box := VBoxContainer.new()
var _header_icon := TextureRect.new()
var _title_lbl := Label.new()
var _badge_plate := PanelContainer.new()
var _badge_icon := TextureRect.new()
var _badge_lbl := Label.new()
var _context_plate := PanelContainer.new()
var _context_lbl := Label.new()
var _focus_bar := PanelContainer.new()
var _focus_lbl := Label.new()
var _focus_picker := OptionButton.new()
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
var _reroll_btn := Button.new()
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


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_W.stop_entrance_fade(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		NonCombatVfxFx.cleanup_vfx_in(self)
		_W.stop_entrance_fade(self)


## Fires the celestial cyan-gold Dao Way unlock celebration burst over this modal.
func play_way_unlock_vfx(way_id: String = "") -> Control:
	var col := Color(0.44, 0.86, 0.94, 1.0)
	var cd: Dictionary = _card_data.get(way_id, {}) as Dictionary
	var acc_s: String = str(cd.get("accent", "")).strip_edges()
	if acc_s != "":
		var raw_c := Color.from_string(acc_s, col)
		col = col.lerp(raw_c, 0.35)
	return NonCombatVfxFx.play_way_unlock_burst(self, is_reduced_motion(), col)


## True when Reduced Motion is active via settings or OS tri-state query (`== 1`, never truthiness).
func is_reduced_motion() -> bool:
	return reduced_motion or (DisplayServer.accessibility_should_reduce_animation() == 1)


## Updates colourblind emblem variants live and refreshes header/card icons.
func set_colourblind(on: bool) -> void:
	if colourblind == on:
		return
	colourblind = on
	_sync_chrome_icons()
	if visible and not _view.is_empty():
		var sel: String = _selected_id
		var arm: String = _armed_action
		_rebuild()
		if sel != "" and _cards.has(sel):
			_selected_id = sel
		_armed_action = arm
		_sync_card_styles()
		_sync_controls()


## Number of glimpse rerolls already spent on this pending offer.
func rerolls_used() -> int:
	return maxi(0, int(_view.get("rerolls_used", 0)))


## Remaining glimpse rerolls on this pending offer (`1` before rerolling, `0` after).
func rerolls_remaining() -> int:
	var max_r: int = maxi(1, int(_view.get("max_rerolls", 1)))
	return maxi(0, max_r - rerolls_used())


## Returns the Reroll Glimpse footer button (for tests & focus wiring).
func reroll_button() -> Button:
	return _reroll_btn


## Returns the currently selected Dao Category Focus / Sect-Stele Attunement (`""` = Balanced).
func selected_focus_category() -> String:
	return _focus_category


## Returns the Dao Category Focus [OptionButton] control (for tests & focus wiring).
func focus_category_picker() -> OptionButton:
	return _focus_picker


## Sets the active Dao Category Focus (`""` for Balanced, or a valid `dao.json` category) and emits [signal focus_category_changed].
func set_focus_category(category: String) -> bool:
	var norm: String = category.strip_edges().to_lower()
	var idx: int = FOCUS_CATEGORIES.find(norm)
	if idx < 0:
		return false
	_focus_category = norm
	if _focus_picker.item_count > idx:
		_focus_picker.select(idx)
	_populate_focus_picker()
	_sync_controls()
	focus_category_changed.emit(_focus_category)
	return true


## Emits [signal glimpse_requested] with the active [method selected_focus_category].
func request_glimpse() -> void:
	if busy:
		return
	glimpse_requested.emit(_focus_category)


## Returns the argument list `[focus_category]` for `glimpse_dao_way` / `way_reroll_glimpse`.
func focus_action_args() -> Array:
	return [_focus_category]


static func _is_effect_genuinely_not_run(eff_name: String, not_run_map: Dictionary) -> bool:
	var eff: String = eff_name.strip_edges()
	if eff == "" or not_run_map.is_empty() or not not_run_map.has(eff):
		return false
	var raw_e: Variant = not_run_map[eff]
	if raw_e is Dictionary:
		var ed: Dictionary = raw_e as Dictionary
		return bool(ed.get("not_run", false)) and not bool(ed.get("out_of_fight_live", false))
	if raw_e is bool:
		return (raw_e as bool) and not WayGraphView.OUT_OF_FIGHT_LIVE_EFFECTS.has(eff)
	if raw_e is String:
		var s: String = (raw_e as String).strip_edges().to_lower()
		return s != "" and s != "false" and s != "0" and not WayGraphView.OUT_OF_FIGHT_LIVE_EFFECTS.has(eff)
	if raw_e is int:
		return int(raw_e) != 0 and not WayGraphView.OUT_OF_FIGHT_LIVE_EFFECTS.has(eff)
	return false


## Builds a pure-peek view Dictionary from `GameQuery.dao_ways(s)` output, optional read-only
## `effect_rules` map (`effect_name -> rule_text`), optional `player_info`, and optional
## `effect_not_run_map` (`GameQuery.way_effect_not_run_map(s)`).
static func build_view(
	ways_data: Dictionary,
	effect_rules: Dictionary = {},
	player_info: Dictionary = {},
	effect_not_run_map: Dictionary = {}
) -> Dictionary:
	var pending: Dictionary = Dictionary(ways_data.get("pending_way_glimpse", {}))
	var raw_cards: Array = Array(pending.get("offer_cards", []))
	var raw_sources: Array = Array(pending.get("slot_sources", []))
	var slot_k: String = str(pending.get("slot_key", "")).strip_edges()
	var is_av: bool = bool(pending.get("is_avatar", slot_k == DaoWay.AVATAR_GLIMPSE_KEY))
	var cap_effects_by_way: Dictionary = {}
	for raw_w in Array(ways_data.get("ways", [])):
		if raw_w is Dictionary:
			var wd: Dictionary = raw_w as Dictionary
			var wid_k: String = str(wd.get("id", ""))
			if wid_k == "":
				continue
			var eff_list: Array[String] = []
			for raw_n in Array(wd.get("nodes", [])):
				if raw_n is Dictionary and str((raw_n as Dictionary).get("kind", "")) == "capstone":
					var ef_s: String = str((raw_n as Dictionary).get("effect", "")).strip_edges()
					if ef_s != "" and not eff_list.has(ef_s):
						eff_list.append(ef_s)
			cap_effects_by_way[wid_k] = eff_list
	var cards_out: Array = []
	for ci in raw_cards.size():
		var raw_c: Variant = raw_cards[ci]
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = (raw_c as Dictionary).duplicate(true)
		var slot_src: String = str(cd.get("slot_source", cd.get("affinity_source", ""))).strip_edges().to_lower()
		if slot_src == "" and ci < raw_sources.size():
			slot_src = str(raw_sources[ci]).strip_edges().to_lower()
		if slot_src == "":
			if ci == 0:
				slot_src = "live_build"
			elif ci == 1:
				slot_src = "root_manual"
			elif ci == 2:
				slot_src = "sect_signature"
			else:
				slot_src = "wildcard"
		cd["slot_source"] = slot_src
		var cap_details: Array = []
		var not_run_caps: Array[String] = []
		var wid_c: String = str(cd.get("id", ""))
		for raw_ce in Array(cd.get("capstone_effects", cap_effects_by_way.get(wid_c, []))):
			var ce_s: String = str(raw_ce).strip_edges()
			if _is_effect_genuinely_not_run(ce_s, effect_not_run_map) and not not_run_caps.has(ce_s):
				not_run_caps.append(ce_s)
		for raw_cn in Array(cd.get("capstones", [])):
			var cn: String = str(raw_cn)
			var rule_txt: String = ""
			var paren: int = cn.find("(")
			var en_guess: String = (
				cn.substr(paren + 1, cn.length() - paren - 2).strip_edges()
				if (paren >= 0 and cn.ends_with(")"))
				else cn
			)
			if effect_rules.has(en_guess):
				rule_txt = str(effect_rules[en_guess])
			elif effect_rules.has(cn):
				rule_txt = str(effect_rules[cn])
			var cap_nr: bool = (
				_is_effect_genuinely_not_run(en_guess, effect_not_run_map)
				or _is_effect_genuinely_not_run(cn, effect_not_run_map)
			)
			if cap_nr and not not_run_caps.has(en_guess):
				not_run_caps.append(en_guess)
			cap_details.append({"name": cn, "rule": rule_txt, "not_run": cap_nr})
		cd["capstone_details"] = cap_details
		cd["has_not_run_capstone"] = bool(cd.get("has_not_run_capstone", false)) or not not_run_caps.is_empty()
		cd["not_run_capstones"] = not_run_caps
		cards_out.append(cd)
	return {
		"realm": int(pending.get("realm", ways_data.get("realm", 1))),
		"slot_key": slot_k,
		"is_avatar": is_av,
		"source_event": str(pending.get("source_event", "")),
		"rerolls_used": maxi(0, int(pending.get("rerolls_used", 0))),
		"max_rerolls": maxi(1, int(pending.get("max_rerolls", 1))),
		"focus_category": str(pending.get("focus_category", "")).strip_edges().to_lower(),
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
			for ek in ef_map as Dictionary:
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
			(
				cards
				. append(
					{
						"id": wid,
						"name": str(w.get("name", wid)),
						"title": str(w.get("title", "")),
						"gloss": str(w.get("gloss", "")),
						"dao_quote": str(w.get("dao_quote", "")),
						"summary": str(w.get("summary", "")),
						"category": str(w.get("category", "")),
						"accent": str(w.get("accent", "#C8D6E5")),
						"req": Dictionary(w.get("req", {})).duplicate(true),
						"facets": Array(w.get("facets", [])).duplicate(true),
						"capstones": cap_names,
					}
				)
			)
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
				"facets":
				[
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
		"pending_way_glimpse":
		{
			"realm": 1,
			"offer": offer_ids,
			"rerolls_used": 0,
			"source_event": "dao_glimpse_foundation",
			"offer_cards": cards,
		},
	}
	return build_view(
		ways_data,
		eff_rules,
		{
			"name": "Lâm Phong",
			"realm_label": "Trúc Cơ Sơ Kỳ",
			"resumed": false,
		}
	)


## Opens the modal with [param view_data] (deep-copied) and remembers [param opener] for focus return.
func open_modal(view_data: Dictionary, opener: Control = null) -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_refresh_chrome_locale()
	_view = view_data.duplicate(true)
	var init_cat: String = str(_view.get("focus_category", "")).strip_edges().to_lower()
	_focus_category = init_cat if FOCUS_CATEGORIES.has(init_cat) else ""
	_populate_focus_picker()
	_selected_id = ""
	_armed_action = ""
	_opener = opener
	busy = false
	_error_lbl.text = ""
	_error_lbl.visible = false
	_sync_chrome_icons()
	_rebuild()
	visible = true
	_W.play_entrance_fade(self, is_reduced_motion(), _W.ENTRANCE_FADE_DEFAULT_SEC, Vector2(0.0, 8.0))
	fit_viewport(layout_w, layout_h)
	_refit_deferred.call_deferred()
	if not _card_order.is_empty():
		var first_card: Control = _cards.get(_card_order[0]) as Control
		if first_card != null:
			_focus_now.bind(first_card).call_deferred()


## Replaces the displayed offer in place (e.g. after `session.way_reroll_glimpse()`) without closing or re-fading.
func refresh_view(view_data: Dictionary) -> void:
	_refresh_chrome_locale()
	_sync_chrome_icons()
	_view = view_data.duplicate(true)
	var next_cat: String = str(_view.get("focus_category", _focus_category)).strip_edges().to_lower()
	_focus_category = next_cat if FOCUS_CATEGORIES.has(next_cat) else ""
	_populate_focus_picker()
	_selected_id = ""
	_armed_action = ""
	busy = false
	_error_lbl.text = ""
	_error_lbl.visible = false
	_rebuild()
	fit_viewport(layout_w, layout_h)
	_refit_deferred.call_deferred()
	if not _card_order.is_empty():
		var first_card: Control = _cards.get(_card_order[0]) as Control
		if first_card != null:
			_focus_now.bind(first_card).call_deferred()


## Closes the modal cleanly and restores focus to [member _opener] when still valid.
func close_modal() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_W.stop_entrance_fade(self)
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


## Resolves localized 1-line poetic Đạo Ngôn (`dao_quote`) for [param way_id] via Tier-2 [code]dao[/code] overlay.
func _resolve_way_quote(way_id: String, cd: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null and way_id != "":
		var ov: String = l.resolve_optional_data("dao", way_id, "dao_quote")
		if ov != "":
			return ov
	return str(cd.get("dao_quote", "")).strip_edges()


## Builds the `TooltipLayer` content dictionary for an offered Way card [param way_id].
func card_tooltip_content(way_id: String) -> Dictionary:
	var cd: Dictionary = _card_data.get(way_id, {}) as Dictionary
	if cd.is_empty():
		return {}
	var wname: String = str(cd.get("name", way_id))
	var wtitle: String = str(cd.get("title", ""))
	var wgloss: String = str(cd.get("gloss", ""))
	var wquote: String = _resolve_way_quote(way_id, cd)
	var wsum: String = str(cd.get("summary", ""))
	var req_s: String = _format_requirement_met(Dictionary(cd.get("req", {})))
	var src_meta: Dictionary = _slot_source_meta(str(cd.get("slot_source", "")))
	var src_lbl: String = str(src_meta.get("label", ""))
	var lines: Array = []
	if src_lbl != "":
		lines.append(_tf("ui.way.glimpse.slot_source_line", "Offer source: {source}", {"source": src_lbl}))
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
	if _card_has_not_run_capstone(cd):
		lines.append(_tf("ui.way.not_run_badge", "Out-of-fight rule — not yet active"))
	var tip: Dictionary = {
		"id": "way_glimpse_card:" + way_id,
		"title": "%s  ·  %s" % [wname, wtitle] if wtitle != "" else wname,
		"fact": "%s · %s" % [wgloss, req_s],
		"summary": wsum,
		"lines": lines,
	}
	if wquote != "":
		tip["epigraph"] = wquote
	return tip


## True when the given or active viewport dimensions use the compact 720p layout budget.
func _is_compact_viewport(w: float = 0.0, h: float = 0.0) -> bool:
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
	return vh <= COMPACT_H or vw < COMPACT_W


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

	var max_modal_h: float = maxf(420.0, vh - (140.0 if is_compact else 220.0))
	var chrome_est: float = (232.0 if is_compact else 274.0) + (44.0 if _resume_banner.visible else 0.0)
	var max_scroll_h: float = maxf(260.0, max_modal_h - chrome_est)
	var target_scroll_h: float = minf(max_scroll_h, 356.0 if is_compact else 410.0)
	_scroll.custom_minimum_size = Vector2(target_w - 28.0, target_scroll_h)


func _focus_category_display(cat: String) -> String:
	var c: String = cat.strip_edges().to_lower()
	if c == "":
		return _tf("ui.way.glimpse.focus_balanced", "Balanced (All Categories)")
	var lbl: String = _category_label(c)
	var fb: String = str(FOCUS_CATEGORY_FALLBACKS.get(c, c.capitalize()))
	if lbl == "" or lbl.to_lower() == c:
		return fb
	return lbl


func _populate_focus_picker() -> void:
	_focus_picker.clear()
	for i in FOCUS_CATEGORIES.size():
		var cat: String = FOCUS_CATEGORIES[i]
		_focus_picker.add_item(_focus_category_display(cat), i)
		_focus_picker.set_item_metadata(i, cat)
	var sel_idx: int = maxi(0, FOCUS_CATEGORIES.find(_focus_category))
	_focus_picker.select(sel_idx)
	_focus_lbl.text = _tf("ui.way.glimpse.focus_attunement_label", "Sect-Stele Attunement (Dao Focus):")
	TooltipLayer.set_tip(
		_focus_picker,
		{
			"title": _tf("ui.way.glimpse.focus_attunement_title", "Dao Category Focus / Sect-Stele Attunement"),
			"fact": _focus_category_display(_focus_category),
			"summary": _tf(
				"ui.way.glimpse.focus_attunement_tip",
				"Biases glimpse and reroll offers toward the chosen Dao Way category from dao.json (Balanced applies no category bias)."
			),
		}
	)


func _on_focus_picker_selected(idx: int) -> void:
	if idx < 0 or idx >= FOCUS_CATEGORIES.size():
		return
	var next_cat: String = FOCUS_CATEGORIES[idx]
	if next_cat == _focus_category:
		return
	_focus_category = next_cat
	_populate_focus_picker()
	_sync_controls()
	focus_category_changed.emit(_focus_category)


func _refresh_chrome_locale() -> void:
	_confirm_cancel_btn.text = _t("ui.dao_do.cancel")
	_menu_btn.text = _t("ui.perk.game_menu_esc")
	(
		TooltipLayer
		. set_tip(
			_menu_btn,
			{
				"title": _t("ui.perk.game_menu"),
				"summary": _t("ui.way.glimpse.menu_tip"),
			}
		)
	)
	_decline_btn.text = _t("ui.way.glimpse.decline_btn")
	(
		TooltipLayer
		. set_tip(
			_decline_btn,
			{
				"title": _t("ui.way.glimpse.decline_btn"),
				"summary": _t("ui.way.glimpse.decline_tip"),
			}
		)
	)
	_populate_focus_picker()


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


static func _bagua_watermark_tex() -> Texture2D:
	if not _bagua_tex_checked:
		_bagua_tex_checked = true
		if ResourceLoader.exists(WATERMARK_BAGUA_PATH):
			_bagua_tex = load(WATERMARK_BAGUA_PATH) as Texture2D
	return _bagua_tex


static func _make_icon_rect(tex: Texture2D, px: float, node_name: String = "") -> TextureRect:
	var r := TextureRect.new()
	if node_name != "":
		r.name = node_name
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _add_filigree_rule(parent: Control, h: float = 10.0, ctl_name: String = "FiligreeRule") -> Control:
	var t: Texture2D = UiSymbols.ornament_tex("divider_brass_filigree", true)
	if t == null:
		var fallback := ColorRect.new()
		fallback.name = ctl_name
		fallback.color = Color(Illustrated.BRASS, 0.55)
		fallback.custom_minimum_size = Vector2(0.0, 1.0)
		fallback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(fallback)
		return fallback
	var tr := _make_icon_rect(t, maxf(h, 6.0), ctl_name)
	tr.custom_minimum_size = Vector2(0.0, maxf(h, 6.0))
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(tr)
	return tr


static func _add_card_ornaments(card: PanelContainer) -> void:
	var bg_tex: Texture2D = _bagua_watermark_tex()
	var c_tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
	if bg_tex == null and c_tex == null:
		return
	var deco := Control.new()
	deco.name = "CardOrnaments"
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.clip_contents = true
	if bg_tex != null:
		var wm := TextureRect.new()
		wm.name = "CardWatermark"
		wm.texture = bg_tex
		wm.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wm.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		wm.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		wm.modulate = Color(0.38, 0.27, 0.14, 0.08)
		wm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		deco.add_child(wm)
	if c_tex != null:
		for spec in [
			["CornerTL", 0.0, 0.0, 0.0, 0.0, 2.0, 2.0, 18.0, 18.0, false, false],
			["CornerTR", 1.0, 0.0, 1.0, 0.0, -18.0, 2.0, -2.0, 18.0, true, false],
			["CornerBL", 0.0, 1.0, 0.0, 1.0, 2.0, -18.0, 18.0, -2.0, false, true],
			["CornerBR", 1.0, 1.0, 1.0, 1.0, -18.0, -18.0, -2.0, -2.0, true, true],
		]:
			var cr := TextureRect.new()
			cr.name = str(spec[0])
			cr.texture = c_tex
			cr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			cr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			cr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			cr.modulate = Color(1.0, 1.0, 1.0, 0.72)
			cr.anchor_left = float(spec[1])
			cr.anchor_top = float(spec[2])
			cr.anchor_right = float(spec[3])
			cr.anchor_bottom = float(spec[4])
			cr.offset_left = float(spec[5])
			cr.offset_top = float(spec[6])
			cr.offset_right = float(spec[7])
			cr.offset_bottom = float(spec[8])
			cr.flip_h = bool(spec[9])
			cr.flip_v = bool(spec[10])
			cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			deco.add_child(cr)
	card.add_child(deco)


static func _way_affinity_elem_sym(cd: Dictionary) -> String:
	var req: Variant = cd.get("req", null)
	if req is Dictionary:
		for grp in ["elements", "variants"]:
			var gv: Variant = (req as Dictionary).get(grp, null)
			if gv is Dictionary and not (gv as Dictionary).is_empty():
				var first_k: String = str((gv as Dictionary).keys()[0]).strip_edges().to_lower()
				if UiSymbols.path("elem_" + first_k) != "":
					return "elem_" + first_k
	var wid: String = str(cd.get("id", "")).strip_edges().to_lower()
	if wid != "" and UiSymbols.path("elem_" + wid) != "":
		return "elem_" + wid
	return ""


func _category_label(cat: String) -> String:
	var c: String = cat.strip_edges().to_lower()
	if c == "":
		return ""
	var l: Loc = _loc()
	if l != null:
		var ck: String = "ui.way.category." + c
		if l.has_key(ck):
			return l.t(ck)
		var ov: String = l.resolve_optional_data("dao_categories", c, "name")
		if ov != "":
			return ov
	return _t_dyn(c.capitalize())


func _sync_chrome_icons() -> void:
	var hdr_t: Texture2D = UiSymbols.tex("win_dao_do", colourblind)
	_header_icon.texture = hdr_t
	_header_icon.visible = hdr_t != null
	var badge_t: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	_badge_icon.texture = badge_t
	_badge_icon.visible = badge_t != null
	var rr_t: Texture2D = UiSymbols.tex("seal_way_glimpsed", colourblind)
	_reroll_btn.icon = rr_t
	if rr_t != null:
		_reroll_btn.expand_icon = false
		_reroll_btn.add_theme_constant_override(&"icon_max_width", 16)
		_reroll_btn.add_theme_constant_override(&"h_separation", 6)
	var ok_t: Texture2D = UiSymbols.tex("seal_way_mastered", colourblind)
	_choose_btn.icon = ok_t
	if ok_t != null:
		_choose_btn.expand_icon = false
		_choose_btn.add_theme_constant_override(&"icon_max_width", 16)
		_choose_btn.add_theme_constant_override(&"h_separation", 6)


func _on_reroll_pressed() -> void:
	if busy or rerolls_remaining() <= 0:
		return
	_armed_action = ""
	_error_lbl.text = ""
	_error_lbl.visible = false
	reroll_with_focus_requested.emit(_focus_category)
	reroll_requested.emit()


func _build_shell() -> void:
	_root_box.name = "WayGlimpseRoot"
	_root_box.add_theme_constant_override("separation", 7)
	add_child(_root_box)

	var head_sb := Illustrated.box(HEADER_PLAQUE_BG, Illustrated.BRASS, 2, 8.0, 4)
	head_sb.content_margin_top = 6.0
	head_sb.content_margin_bottom = 6.0
	var head_plaque := _W.panel(
		_root_box,
		head_sb,
		"HeaderPlaque",
		true
	)
	var head_row := _W.hbox(head_plaque, 10, "HeaderRow")
	head_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_header_icon.name = "GlimpseHeaderEmblem"
	_header_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_icon.custom_minimum_size = Vector2(30, 30)
	_header_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_row.add_child(_header_icon)

	_title_lbl.name = "GlimpseTitle"
	_title_lbl.theme_type_variation = &"TitleLabel"
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	head_row.add_child(_title_lbl)

	_badge_plate.name = "GlimpseBadge"
	_W.ctl(
		_badge_plate, {"sfv": Control.SIZE_SHRINK_CENTER, "sb": Illustrated.box(BADGE_BG, Illustrated.BRASS, 1, 5.0, 3)}
	)
	var badge_row := _W.hbox(_badge_plate, 6, "GlimpseBadgeRow")
	badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_badge_icon.name = "GlimpseBadgeIcon"
	_badge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_badge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_badge_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_badge_icon.custom_minimum_size = Vector2(16, 16)
	_badge_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_badge_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge_row.add_child(_badge_icon)
	_badge_lbl.name = "GlimpseBadgeLabel"
	_W.ctl(_badge_lbl, {"fc": Illustrated.BONE, "fs": 14})
	badge_row.add_child(_badge_lbl)
	head_row.add_child(_badge_plate)

	_context_plate.name = "GlimpseContext"
	var ctx_sb := Illustrated.box(CONTEXT_BG, Color(Illustrated.BRASS, 0.85), 1, 7.0, 3)
	ctx_sb.content_margin_top = 5.0
	ctx_sb.content_margin_bottom = 5.0
	_context_plate.add_theme_stylebox_override(&"panel", ctx_sb)
	_context_lbl.name = "GlimpseContextLabel"
	_context_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_context_lbl, {"fc": Color("#F3E1BA"), "fs": 14})
	_context_plate.add_child(_context_lbl)
	_root_box.add_child(_context_plate)

	_focus_bar.name = "FocusCategoryBar"
	var focus_sb := Illustrated.box(CONTEXT_BG, Color(Illustrated.BRASS, 0.72), 1, 6.0, 3)
	focus_sb.content_margin_top = 4.0
	focus_sb.content_margin_bottom = 4.0
	_focus_bar.add_theme_stylebox_override(&"panel", focus_sb)
	var focus_row := _W.hbox(_focus_bar, 8, "FocusCategoryRow")
	focus_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_focus_lbl.name = "FocusCategoryLabel"
	_focus_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_W.ctl(_focus_lbl, {"fc": Color("#E8D3A4"), "fs": 13})
	focus_row.add_child(_focus_lbl)
	_focus_picker.name = "FocusCategoryPicker"
	_focus_picker.custom_minimum_size = Vector2(240.0, 30.0)
	_focus_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_focus_picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_focus_picker.item_selected.connect(_on_focus_picker_selected)
	focus_row.add_child(_focus_picker)
	_root_box.add_child(_focus_bar)
	_populate_focus_picker()

	_resume_banner.name = "GlimpseResumeBanner"
	_W.ctl(_resume_banner, {"sb": Illustrated.box(RESUME_BG, RESUME_BORDER, 2, 7.0, 3), "vis": false})
	_resume_lbl.name = "GlimpseResumeLabel"
	_resume_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_resume_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_W.ctl(_resume_lbl, {"sfh": Control.SIZE_EXPAND_FILL, "fc": Color("#F5E6C4"), "fs": 14})
	_resume_banner.add_child(_resume_lbl)
	_root_box.add_child(_resume_banner)

	_add_filigree_rule(_root_box, 7.0, "GlimpseTopFiligree")
	_scroll.name = "GlimpseCardScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_W.ctl(_scroll, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL})
	_style_scrollbar(_scroll.get_v_scroll_bar())
	_root_box.add_child(_scroll)

	var pad := _W.margin(_scroll, 2, 2, 4, 2)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.name = "WayOfferGrid"
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	pad.add_child(_grid)

	_add_filigree_rule(_root_box, 7.0, "GlimpseBottomFiligree")
	_status_lbl.name = "GlimpseStatus"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_root_box.add_child(_status_lbl)

	_error_lbl.name = "GlimpseError"
	_error_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_lbl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_W.ctl(_error_lbl, {"fc": Illustrated.CINNABAR, "fs": 14, "vis": false})
	_root_box.add_child(_error_lbl)

	_confirm_bar.name = "GlimpseConfirmBar"
	_W.ctl(_confirm_bar, {"sb": Illustrated.box(RESUME_BG, RESUME_BORDER, 2, 7.0, 3), "vis": false})
	var c_row := _W.hbox(_confirm_bar, 10)
	_confirm_lbl.name = "GlimpseConfirmLabel"
	_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_W.ctl(_confirm_lbl, {"sfh": Control.SIZE_EXPAND_FILL, "fc": Color("#F5E6C4"), "fs": 14})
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

	var foot := _W.hbox(_root_box, 8, "GlimpseFooter")
	_menu_btn.name = "GlimpseGameMenuBtn"
	_menu_btn.text = _t("ui.perk.game_menu_esc")
	_W.ctl(
		_menu_btn,
		{"min": Vector2(132, 36), "tip": {"title": _t("ui.perk.game_menu"), "summary": _t("ui.way.glimpse.menu_tip")}}
	)
	_menu_btn.pressed.connect(
		func():
			if not busy:
				menu_requested.emit()
	)
	foot.add_child(_menu_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)

	_reroll_btn.name = "GlimpseRerollBtn"
	_reroll_btn.custom_minimum_size = Vector2(168, 36)
	_reroll_btn.pressed.connect(_on_reroll_pressed)
	foot.add_child(_reroll_btn)

	_decline_btn.name = "GlimpseDeclineBtn"
	_decline_btn.text = _t("ui.way.glimpse.decline_btn")
	_W.ctl(
		_decline_btn,
		{
			"min": Vector2(204, 36),
			"tip": {"title": _t("ui.way.glimpse.decline_btn"), "summary": _t("ui.way.glimpse.decline_tip")}
		}
	)
	_decline_btn.pressed.connect(func(): arm_decline())
	foot.add_child(_decline_btn)

	_choose_btn.name = "GlimpseChooseBtn"
	_choose_btn.theme_type_variation = &"CommitButton"
	_choose_btn.custom_minimum_size = Vector2(196, 36)
	_choose_btn.disabled = true
	_choose_btn.pressed.connect(func(): arm_choose())
	foot.add_child(_choose_btn)
	_sync_chrome_icons()


func _rebuild() -> void:
	_W.clear(_grid)
	_cards.clear()
	_card_order.clear()
	_card_data.clear()
	var cards: Array = Array(_view.get("offer_cards", []))
	var cost: int = maxi(1, int(_view.get("node_cost", 2)))
	var rlabel: String = str(_view.get("realm_label", "")).strip_edges()
	var pname: String = str(_view.get("player_name", "")).strip_edges()
	var is_avatar: bool = bool(_view.get("is_avatar", false))
	_title_lbl.text = _t("ui.way.glimpse.avatar_title" if is_avatar else "ui.way.glimpse.title")
	_badge_lbl.text = (
		((_t("ui.way.avatar_badge") + " · ") if is_avatar else "")
		+ ("%s · " % rlabel if rlabel != "" else "")
		+ _t("ui.way.glimpse.offered_count", {"count": cards.size()})
	)
	var ctx_main: String = (
		("%s · " % pname if pname != "" else "")
		+ _t(
			"ui.way.glimpse.context_line",
			{"unspent": int(_view.get("unspent_points", 0)), "cost": cost, "cap_pts": 10 * cost}
		)
	)
	_context_lbl.text = ("%s  %s" % [_t("ui.way.glimpse.avatar_notice"), ctx_main]) if is_avatar else ctx_main
	var resumed: bool = bool(_view.get("resumed", false))
	_resume_banner.visible = resumed
	_resume_lbl.text = _t("ui.way.glimpse.resumed_banner") if resumed else ""
	_grid.columns = clampi(cards.size(), 1, 3)
	var unique_icons: Dictionary = DaoWayIcons.icon_textures_unique(cards)
	for raw_c in cards:
		if raw_c is Dictionary:
			var cd: Dictionary = raw_c as Dictionary
			var wid: String = str(cd.get("id", ""))
			if wid != "":
				_card_data[wid] = cd
				var card_tex: Texture2D = unique_icons.get(wid, null) as Texture2D
				var card: PanelContainer = _make_way_card(cd, card_tex)
				_grid.add_child(card)
				_cards[wid] = card
				_card_order.append(wid)
	_wire_card_focus()
	_sync_card_styles()
	_sync_controls()
	accessibility_name = "%s (%s)" % [_title_lbl.text, _badge_lbl.text]


static func _ign_wlbl(
	parent: Control,
	text: String,
	fs: int,
	col: Color,
	node_name: String = "",
	expand_h: bool = false,
	variation: StringName = &""
) -> Label:
	var l := _W.wlbl(parent, text, fs, col, variation, node_name, expand_h)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _slot_source_meta(raw_src: String) -> Dictionary:
	var s: String = raw_src.strip_edges().to_lower()
	match s:
		"live_build", "dynamic", "build_signal", "build":
			return {
				"id": "live_build",
				"label": _tf("ui.way.glimpse.slot_source.live_build", "Live Build Match"),
				"sym": "badge_combat_jian",
				"bg": Color("#162B3A") if colourblind else Color("#183324"),
				"border": Color("#56B4E9") if colourblind else Color("#62B886"),
				"fg": Color("#E2F4FF") if colourblind else Color("#DCF7E6"),
			}
		"root_manual", "root", "manual", "roots":
			return {
				"id": "root_manual",
				"label": _tf("ui.way.glimpse.slot_source.root_manual", "Root & Manual Affinity"),
				"sym": "sym_dao_mark",
				"bg": Color("#2E1E12"),
				"border": Illustrated.BRASS,
				"fg": Color("#F5E2B8"),
			}
		"sect_signature", "sect":
			return {
				"id": "sect_signature",
				"label": _tf("ui.way.glimpse.slot_source.sect_signature", "Sect Signature"),
				"sym": "sym_reputation",
				"bg": Color("#2A1B2E"),
				"border": Color("#C28FE0"),
				"fg": Color("#F2E0FF"),
			}
		"wildcard", "wild", "discovery":
			return {
				"id": "wildcard",
				"label": _tf("ui.way.glimpse.slot_source.wildcard", "Wildcard Discovery"),
				"sym": "status_star",
				"bg": Color("#262018"),
				"border": Color("#9E8D70"),
				"fg": Color("#E8DCC4"),
			}
	return {}


func _make_way_card(cd: Dictionary, unique_tex: Texture2D = null) -> PanelContainer:
	var wid: String = str(cd.get("id", ""))
	var wname: String = str(cd.get("name", wid))
	var wtitle: String = str(cd.get("title", ""))
	var wgloss: String = str(cd.get("gloss", ""))
	var wsum: String = str(cd.get("summary", ""))
	var req_s: String = _format_requirement_met(Dictionary(cd.get("req", {})))
	var capstones: Array = Array(cd.get("capstones", []))
	var cat_lbl: String = _category_label(str(cd.get("category", "")))
	var src_meta: Dictionary = _slot_source_meta(str(cd.get("slot_source", "")))
	var src_lbl: String = str(src_meta.get("label", ""))

	var card := PanelContainer.new()
	card.name = "WayOfferCard_" + wid
	_W.ctl(
		card,
		{
			"sfh": Control.SIZE_EXPAND_FILL,
			"sfv": Control.SIZE_EXPAND_FILL,
			"fm": Control.FOCUS_ALL,
			"mf": Control.MOUSE_FILTER_STOP,
			"tip": card_tooltip_content(wid),
			"a11y": "%s, %s. %s. %s. %s. %s" % [wname, wtitle, src_lbl, wgloss, req_s, wsum]
		}
	)
	card.set_meta(&"way_id", wid)
	card.set_meta(&"way_name", wname)
	card.set_meta(&"hovered", false)

	_add_card_ornaments(card)

	var is_compact: bool = _is_compact_viewport(layout_w, layout_h)
	var accent_col: Color = DaoWayIcons.accent_color(cd)
	var col := _W.vbox(card, 3 if is_compact else 5, "CardCol", true, true)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_W.rule(col, accent_col, 3.0 if is_compact else 4.0).mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Tier 1 — 56x56 (compact 720p) / 64x64 bespoke painted Way Crest medallion via DaoWayIcons
	var crest_row := _W.hbox(col, 4, "CardCrestRow", true)
	crest_row.alignment = BoxContainer.ALIGNMENT_CENTER
	crest_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left_bal := Control.new()
	left_bal.custom_minimum_size = Vector2(22.0, 1.0)
	left_bal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_bal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crest_row.add_child(left_bal)

	var badge: PanelContainer = Illustrated.dao_way_badge(cd, 56.0 if is_compact else 64.0, null, unique_tex)
	badge.name = "CardEmblemSocket"
	var badge_icon_node: TextureRect = badge.find_child("DaoWayIcon", true, false) as TextureRect
	if badge_icon_node != null:
		badge_icon_node.name = "CardEmblemIcon"
	crest_row.add_child(badge)

	var right_bal := HBoxContainer.new()
	right_bal.alignment = BoxContainer.ALIGNMENT_END
	right_bal.custom_minimum_size = Vector2(22.0, 1.0)
	right_bal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_bal.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	right_bal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crest_row.add_child(right_bal)
	var sel_mark := _make_icon_rect(UiSymbols.ornament_texture("seal_jade"), 18.0, "SelectedMark")
	sel_mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sel_mark.visible = false
	right_bal.add_child(sel_mark)

	# Tier 2 — Name + Title / Category pill + Gloss
	var id_col := _W.vbox(col, 1 if is_compact else 2, "CardIdentityCol", true)
	id_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_lbl := _ign_wlbl(id_col, wname, 18, Illustrated.INK, "CardName", true, &"HeadingLabel")
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	if wtitle != "" or cat_lbl != "":
		var sub_row := _W.hbox(id_col, 6, "CardTitleCategoryRow", true)
		sub_row.alignment = BoxContainer.ALIGNMENT_CENTER
		sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if wtitle != "":
			var hieu_lbl := _W.lbl(sub_row, wtitle, 13, Color("#5A3418"), false, &"", "CardHieu")
			hieu_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if cat_lbl != "":
			var cat_sb := Illustrated.recess(BADGE_BG, accent_col.lerp(Illustrated.BRASS, 0.45), 1, 0.0, 3)
			cat_sb.content_margin_left = 7.0
			cat_sb.content_margin_right = 7.0
			cat_sb.content_margin_top = 1.0
			cat_sb.content_margin_bottom = 1.0
			var cat_pill := _W.panel(sub_row, cat_sb, "CardCategoryPill")
			cat_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cat_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var cl := _W.lbl(cat_pill, cat_lbl, 11, Color("#F0DCB2"), false, &"", "CardCategoryLabel")
			cl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if not src_meta.is_empty():
		var src_row := _W.hbox(id_col, 4, "CardSlotSourceRow", true)
		src_row.alignment = BoxContainer.ALIGNMENT_CENTER
		src_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var src_pill: PanelContainer = _W.icon_pill(
			src_row,
			str(src_meta.get("sym", "status_star")),
			src_lbl,
			src_meta.get("bg", BADGE_BG) as Color,
			src_meta.get("border", Illustrated.BRASS) as Color,
			src_meta.get("fg", Color("#F5E2B8")) as Color,
			11,
			13,
			"CardSlotSourceBadge"
		)
		src_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		src_pill.set_meta(&"slot_source", str(src_meta.get("id", "")))

	if wgloss != "":
		var gloss_lbl := _ign_wlbl(id_col, wgloss, 13, Color(Illustrated.INK, 0.84), "CardGloss", true)
		gloss_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Tier 3 — Italic Đạo Ngôn + Framed Summary + Facet Chips + Affinity Indicator
	var wquote: String = _resolve_way_quote(wid, cd)
	if wquote != "":
		var q_bb: String = "[center][i][color=#5A3418]%s[/color][/i][/center]" % wquote.replace("[", "[lb]")
		var q_rtl := _W.rtl(col, q_bb, Color("#5A3418"), 13, "CardDaoQuote", true)
		q_rtl.selection_enabled = false
		q_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		q_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		q_rtl.add_theme_font_size_override(&"italics_font_size", 13)
		var qvsb: VScrollBar = q_rtl.get_v_scroll_bar()
		if qvsb != null:
			qvsb.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if wsum != "":
		var sum_sb := Illustrated.recess(SUMMARY_INSET_BG, Color(Illustrated.SEPIA, 0.72), 1, 6.0, 3)
		if is_compact:
			sum_sb.content_margin_top = 3.0
			sum_sb.content_margin_bottom = 3.0
		var sum_box := _W.panel(col, sum_sb, "CardSummaryInset", true)
		sum_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ign_wlbl(sum_box, wsum, 13, Illustrated.INK, "CardSummary", true)

	_add_filigree_rule(col, 6.0 if is_compact else 8.0, "CardFiligreeRule")

	var facet_hdr_row := _W.hbox(col, 5, "CardFacetsHeaderRow")
	facet_hdr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	if f_tex != null:
		facet_hdr_row.add_child(_make_icon_rect(f_tex, 14.0, "CardFacetsIcon"))
	_W.lbl(facet_hdr_row, _t("ui.way.glimpse.five_facets"), 12, Color("#5A3418")).mouse_filter = (
		Control.MOUSE_FILTER_IGNORE
	)

	var facet_flow := _W.hflow(col, 4, 3 if is_compact else 4, "CardFacetChips")
	facet_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facet_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for raw_f in Array(cd.get("facets", [])):
		if raw_f is Dictionary:
			var fd: Dictionary = raw_f as Dictionary
			var fn: String = str(fd.get("name", ""))
			var fg: String = str(fd.get("gloss", ""))
			var chip_txt: String = "%s · %s" % [fn, fg] if fg != "" else fn
			var chip_sb := Illustrated.recess(FACET_CHIP_BG, Color(Illustrated.SEPIA, 0.65), 1, 0.0, 3)
			chip_sb.content_margin_left = 6.0
			chip_sb.content_margin_right = 6.0
			chip_sb.content_margin_top = 2.0
			chip_sb.content_margin_bottom = 2.0
			var chip := _W.panel(facet_flow, chip_sb)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var fl := _W.lbl(chip, chip_txt, 11, Illustrated.INK)
			fl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var footer_spacer := Control.new()
	footer_spacer.name = "CardCapstonesSpacer"
	footer_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	footer_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(footer_spacer)

	var req_pill := _W.panel(col, Illustrated.box(REQ_PILL_BG, Illustrated.BRASS_DIM, 1, 4.0, 3), "CardReqBadge", true)
	req_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var req_row := _W.hbox(req_pill, 6, "CardReqRow", true)
	req_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var elem_sym: String = _way_affinity_elem_sym(cd)
	var req_tex: Texture2D = UiSymbols.tex(elem_sym if elem_sym != "" else "seal_way_glimpsed", colourblind)
	if req_tex != null:
		req_row.add_child(_make_icon_rect(req_tex, 15.0, "CardReqIcon"))
	_ign_wlbl(req_row, req_s, 12, Color("#E8D3A4"), "CardRequirement", true)

	if not capstones.is_empty():
		var cap_preview := PackedStringArray()
		for raw_c in capstones.slice(0, 3):
			cap_preview.append(str(raw_c))
		var cap_wrap := _W.margin(col, 4, 2, 4, 2)
		cap_wrap.name = "CardCapstonesWrap"
		cap_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cap_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cap_row := _W.hbox(cap_wrap, 6, "CardCapstonesRow", true)
		cap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cap_tex: Texture2D = UiSymbols.tex("seal_way_keystoned", colourblind)
		if cap_tex == null:
			cap_tex = UiSymbols.tex("badge_star_dao", colourblind)
		if cap_tex != null:
			var icon_pad := _W.margin(cap_row, 0, 1, 0, 0)
			icon_pad.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			icon_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ci := _make_icon_rect(cap_tex, 14.0, "CardCapstonesIcon")
			ci.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			icon_pad.add_child(ci)
		var cap_lbl := _ign_wlbl(
			cap_row,
			_t(
				"ui.way.glimpse.capstones_preview",
				{"count": capstones.size(), "names": ", ".join(cap_preview) + ("…" if capstones.size() > 3 else "")}
			),
			12,
			Color("#6B3B1A"),
			"CardCapstones",
			true
		)
		cap_lbl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	if _card_has_not_run_capstone(cd):
		var nr_txt: String = _tf("ui.way.not_run_badge", "Out-of-fight rule — not yet active")
		var nr_pill: PanelContainer = _W.icon_pill(
			col,
			"status_warn",
			nr_txt,
			Color("#3A2710"),
			Color("#E89B48") if not colourblind else Color("#E69F00"),
			Color("#FFF0CC"),
			11,
			14,
			"CardNotRunBadge"
		)
		nr_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	TooltipLayer.set_clickable(card, true)
	card.gui_input.connect(_on_card_gui_input.bind(wid))
	card.mouse_entered.connect(_on_card_state.bind(wid, &"hovered", true))
	card.mouse_exited.connect(_on_card_state.bind(wid, &"hovered", false))
	card.focus_entered.connect(_on_card_state.bind(wid, &"focused", true))
	card.focus_exited.connect(_on_card_state.bind(wid, &"focused", false))
	return card


func _card_has_not_run_capstone(cd: Dictionary) -> bool:
	if bool(cd.get("has_not_run_capstone", false)):
		return true
	if effect_not_run.is_empty():
		return false
	for raw_ce in Array(cd.get("capstone_effects", [])):
		if _is_effect_genuinely_not_run(str(raw_ce), effect_not_run):
			return true
	for raw_cn in Array(cd.get("capstones", [])):
		var cn: String = str(raw_cn)
		var paren: int = cn.find("(")
		var en_guess: String = (
			cn.substr(paren + 1, cn.length() - paren - 2).strip_edges()
			if (paren >= 0 and cn.ends_with(")"))
			else cn
		)
		if _is_effect_genuinely_not_run(en_guess, effect_not_run) or _is_effect_genuinely_not_run(cn, effect_not_run):
			return true
	return false


func _format_requirement_met(req: Dictionary) -> String:
	if req.is_empty():
		return _t("ui.way.req.open")
	var parts: PackedStringArray = []
	var l_fmt: Loc = _loc()
	for grp in ["elements", "variants"]:
		var gv: Variant = req.get(grp, null)
		if gv is Dictionary:
			for ek in gv as Dictionary:
				var eks: String = str(ek)
				var el_lbl: String = ""
				if l_fmt != null and l_fmt.fmt != null:
					var disp: String = l_fmt.fmt.element_display(eks, "rich_header")
					if disp != "" and disp != eks:
						el_lbl = disp
				if el_lbl == "":
					el_lbl = str(ELEMENT_LABELS.get(eks, eks.capitalize()))
				parts.append("%s ≥ %d" % [el_lbl, int((gv as Dictionary)[ek])])
	if req.has("min_base_elements"):
		parts.append(_t("ui.way.req.min_elements", {"count": int(req["min_base_elements"])}))
	var tk: Variant = req.get("tech_kinds", null)
	if tk is Array and not (tk as Array).is_empty():
		parts.append(
			_t(
				"ui.way.req.technique",
				{"kinds": ", ".join(PackedStringArray((tk as Array).map(func(x): return str(x))))}
			)
		)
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
		if (
			ke.pressed
			and not ke.echo
			and (
				ke.physical_keycode == KEY_ENTER
				or ke.physical_keycode == KEY_KP_ENTER
				or ke.physical_keycode == KEY_SPACE
			)
		):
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


func _on_card_state(wid: String, meta_key: StringName, on: bool) -> void:
	var card: PanelContainer = _cards.get(wid) as PanelContainer
	if card != null:
		card.set_meta(meta_key, on)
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
	var is_compact: bool = _is_compact_viewport(layout_w, layout_h)
	for wid in _card_order:
		var card: PanelContainer = _cards.get(wid) as PanelContainer
		if card == null:
			continue
		var is_sel: bool = wid == _selected_id
		var is_hov: bool = bool(card.get_meta(&"hovered", false))
		var is_foc: bool = bool(card.get_meta(&"focused", false))
		var bg: Color = CARD_SEL_BG if is_sel else (CARD_HOV_BG if is_hov else CARD_BG)
		var bd: Color = (
			Illustrated.CINNABAR if is_sel else (Illustrated.BRASS if (is_hov or is_foc) else Illustrated.SEPIA)
		)
		var bw: int = 3 if is_sel else (2 if (is_hov or is_foc) else 1)
		var sb := Illustrated.box(bg, bd, bw, 10.0, 4)
		if is_compact:
			sb.content_margin_top = 7.0
			sb.content_margin_bottom = 7.0
		card.add_theme_stylebox_override(&"panel", sb)
		var sm: Control = card.find_child("SelectedMark", true, false) as Control
		if sm != null:
			sm.visible = is_sel


func _sync_controls() -> void:
	var has_sel: bool = _selected_id != "" and _cards.has(_selected_id)
	var sel_name: String = (
		str((_card_data.get(_selected_id, {}) as Dictionary).get("name", _selected_id)) if has_sel else ""
	)

	_menu_btn.disabled = busy
	_focus_picker.disabled = busy
	var r_left: int = rerolls_remaining()
	_reroll_btn.visible = r_left > 0
	_reroll_btn.disabled = busy or r_left <= 0
	_reroll_btn.text = (
		_t("ui.way.glimpse.reroll_btn", {"left": r_left}) if r_left > 0 else _t("ui.way.glimpse.reroll_used_btn")
	)
	var rr_focus_note: String = (
		" (%s)" % _focus_category_display(_focus_category) if _focus_category != "" else ""
	)
	(
		TooltipLayer
		. set_tip(
			_reroll_btn,
			{
				"title": _reroll_btn.text + rr_focus_note,
				"summary": _t("ui.way.glimpse.reroll_tip" if r_left > 0 else "ui.way.glimpse.reroll_used_tip"),
			}
		)
	)
	_decline_btn.disabled = busy
	_choose_btn.disabled = busy or not has_sel
	_choose_btn.text = (
		_t("ui.way.glimpse.choose_named", {"name": sel_name}) if has_sel else _t("ui.way.glimpse.choose_placeholder")
	)
	(
		TooltipLayer
		. set_tip(
			_choose_btn,
			{
				"title": _choose_btn.text,
				"summary":
				(
					_t("ui.way.glimpse.choose_tip_ready", {"name": sel_name})
					if has_sel
					else _t("ui.way.glimpse.choose_tip_empty")
				),
			}
		)
	)

	var is_avatar: bool = bool(_view.get("is_avatar", false))
	if _armed_action == "choose" and has_sel:
		_confirm_bar.visible = true
		var choose_key: String = (
			"ui.way.glimpse.confirm_choose_avatar_prompt" if is_avatar else "ui.way.glimpse.confirm_choose_prompt"
		)
		_confirm_lbl.text = _t(choose_key, {"name": sel_name})
		_confirm_yes_btn.text = _t("ui.way.glimpse.confirm_choose_btn", {"name": sel_name})
		_confirm_yes_btn.disabled = busy
		_confirm_cancel_btn.disabled = busy
	elif _armed_action == "decline":
		_confirm_bar.visible = true
		var dec_key: String = (
			"ui.way.glimpse.confirm_decline_avatar_prompt" if is_avatar else "ui.way.glimpse.confirm_decline_prompt"
		)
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
	sb.add_theme_stylebox_override(&"scroll", _W.sb(SCROLL_TRACK_BG, SCROLL_TRACK_BORDER, 1, 3))
	var grab := _W.sb(SCROLL_THUMB_BG, SCROLL_THUMB_HI_BORDER, 1, 3)
	sb.add_theme_stylebox_override(&"grabber", grab)
	sb.add_theme_stylebox_override(&"grabber_highlight", _W.sb_dup(grab, SCROLL_THUMB_HI))
	sb.add_theme_stylebox_override(&"grabber_pressed", _W.sb_dup(grab, SCROLL_THUMB_DOWN))


func _on_viewport_resized() -> void:
	if visible:
		fit_viewport(layout_w, layout_h)


func _refit_deferred() -> void:
	if visible and is_inside_tree():
		fit_viewport(layout_w, layout_h)


func _focus_now(c: Control) -> void:
	_W.focus_now(c)
