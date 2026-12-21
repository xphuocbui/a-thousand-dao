class_name MarketWindow
extends GameWindow
## Settlement Market, Treasure Pavilion (Vạn Bảo Lâu), Periodic Auctions (Đấu Giá Hội), and Place Claim Box
## (design/ux/market-window.md, design/gdd/market.md #20, story m1-mk-009).
##
## Architectural contracts:
## - ADR-0005: Every tooltip registers via TooltipLayer.set_tip() (zero Control.tooltip_text / PopupMenu.set_item_tooltip).
## - ADR-0006: Pure presentation view built strictly from GameQuery.market_view deep copies; zero WorldDB/session/RNG reads.
## - ADR-0010: AccessKit live regions use AccessibilityServer.AccessibilityLiveMode; IME-safe search/reserve inputs.
## - ADR-0013: Every price/pool/pawn/showcase Breakdown renders strictly from structured Breakdown.to_dict().steps via
##   HudReadouts.format_breakdown_steps() (never Breakdown._fmt(), Breakdown.lines(), or GameWindow.breakdown_tip()).
## - Art Bible §4: Strictly 1 primary Cinnabar CommitButton with bone text per active pane; zero Cinnabar on non-commit
##   wood buttons; #6E4600 amber on parchment (never #E0A040 or #C9A25A on parchment); >= 16 px panel text/badges; >= 32x32 hit targets.

## Emitted when the player switches between Buy / Sell / Pavilion / Auctions tabs (WindowHost syncs frame title).

signal tab_selected(tab_id: String)
## Emitted when the player toggles a presentation setting such as spirit_stone_format ("plain" | "graded").
signal setting_changed(key: String, value: Variant)

const TABS := ["buy", "sell", "pavilion", "auctions"]
const SORT_MODES := [
	["default", "ui.sort.default"],
	["bargain", "ui.sort.bargain"],
	["price_asc", "ui.sort.price_asc"],
	["price_desc", "ui.sort.price_desc"],
	["tier", "ui.sort.tier"],
]

## Verbatim category order (ui_windows.json:35 + market.md:694): Trận đồ 3rd; standalone beast_egg / insect_brood
## between Phù lục and Linh thảo; 3 folded sub-kinds (artifact_blueprint -> artifact, storage -> treasure,
## talisman_pattern -> talisman).
const CATEGORY_ORDER := [
	["artifact", "Pháp bảo"],
	["cong_phap", "Công pháp"],
	["diagram_manual", "Trận đồ"],
	["pill", "Đan dược"],
	["treasure", "Bảo vật"],
	["talisman", "Phù lục"],
	["beast_egg", "Trứng Linh Thú"],
	["insect_brood", "Trùng Noãn"],
	["herb", "Linh thảo"],
	["material", "Tài liệu"],
]

const SUB_KIND_LABELS := {"artifact_blueprint": "Đồ phổ", "storage": "Túi trữ vật", "talisman_pattern": "Phù mẫu"}
const _CAT_L10N_KEYS := {
	"artifact": "ui.inv.tab_artifact",
	"cong_phap": "ui.inv.tab_cong_phap",
	"diagram_manual": "ui.inv.tab_diagram_manual",
	"artifact_blueprint": "ui.inv.tab_artifact_blueprint",
	"pill": "ui.inv.tab_pill",
	"treasure": "ui.inv.tab_treasure",
	"talisman": "ui.inv.tab_talisman",
	"talisman_pattern": "ui.inv.tab_talisman_pattern",
	"beast_egg": "ui.inv.tab_beast_egg",
	"insect_brood": "ui.inv.tab_insect_brood",
	"herb": "ui.inv.tab_herb",
	"material": "ui.inv.tab_material",
}
const _SUB_KIND_L10N_KEYS := {
	"artifact_blueprint": "ui.inv.tab_artifact_blueprint",
	"storage": "ui.inv.tab_treasure",
	"talisman_pattern": "ui.inv.tab_talisman_pattern",
}

const PLACE_KIND_LABELS := {
	"great_seat": "Great Seat",
	"minor_seat": "Minor Seat",
	"sect_hall": "Sect Hall",
	"city": "Trade City",
	"town": "Town",
	"market": "Market Town",
	"village": "Village"
}

const AMBER_PAPER := Color("#6E4600")
const ACTIVE_TAB_GOLD := Color("#E8C166")
const ROSEWOOD_BG := Color("#2A1A12")
const ROSEWOOD_ACTIVE := Color("#3D2516")
const ROSEWOOD_DARK := Color("#1B120C")
const ROW_PAPER := Color("#E5D7B4")
const ROW_PAPER_SEL := Color("#EFE2BE")
const FIRST_USE_HINT := "Middle-click or rest to pin; hover highlighted terms"
const MANUAL_RESALE_WARN := "Market-bought manual (max 0.55× resale)"
const ELIXIR_CAP_NOTE := "0.79× private-elixir NPC cap"

var _first_use_hints_remaining: int = 3
static var _trade_tex_cache: Dictionary = {}  # res:// path -> Texture2D or null

## ui_windows.json config (rarity_words, inventory.kind_order).
var cfg: Dictionary = {}
## Reduced motion flag propagated from PlayerSettings.
var reduced_motion: bool = false
## Colourblind flag propagated from PlayerSettings.
var colourblind: bool = false
## Optional pure-peek bulk sell quote callable: func(item_id: String, qty: int) -> Dictionary.
var bulk_sell_quote_fn: Callable = Callable()

var _tab: String = "buy"
var _category: String = "all"
var _sort_mode: String = "default"
var _selected_id: String = ""
var _selected_bucket: String = ""  # "buy", "sell", "collector", "showcase", "pawn", "consign"
var _qty: int = 1
var _reserve_amt: int = 0
var _claim_open: bool = false
var _armed: Dictionary = {}  # {action, args, lines: Array[String], confirm_label, trigger_focus_name}
var _stone_fmt: String = "plain"
var _search := LineEdit.new()
var _count := Label.new()
var _cat_option := OptionButton.new()
var _sort_option := OptionButton.new()
var _announce := Label.new()
var _rows: Dictionary = {}  # row key -> Button
var _tab_buttons: Dictionary = {}  # tab_id -> Button
var _row_meta: Dictionary = {}  # row key -> Dictionary
var _reserve_spin: SpinBox = null
var _claim_pill_btn: Button = null
var _attend_btn: Button = null
var _first_collect_btn: Button = null
var _first_row_btn: Button = null
var _side_first_btn: Button = null
var _refusal_label: Label = null
var _refusal_inv_btn: Button = null
var _surplus_sell_queue: Array = []  # Array of {place_id, id, qty} for safe T1 bulk-sell batch
var _surplus_prev_sell_count: int = -1
var _scroll_reset_token: int = 0


func _init() -> void:
	super._init()
	_search.name = "MarketSearch"
	_search.placeholder_text = _t("ui.market.search_items_ctrl_f")
	_UI.ctl(
		_search, {"a11y": _t("ui.inv.search_items"), "min": Vector2(148, 32), "sfh": Control.SIZE_EXPAND_FILL, "fs": 16}
	)
	_search.text_changed.connect(_on_search_changed)
	_count.name = "MarketMatchCount"
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	_UI.ctl(_count, {"fs": 16, "sfv": Control.SIZE_SHRINK_CENTER})
	_UI.apply_surface_ink(_count, &"paper", false)
	_cat_option.name = "CategoryOption"
	_UI.ctl(_cat_option, {"min": Vector2(108, 32), "fs": 15})
	_cat_option.clip_text = true
	_cat_option.item_selected.connect(_on_cat_option_selected)
	_sort_option.name = "MarketSortOption"
	_UI.ctl(_sort_option, {"min": Vector2(108, 32), "fs": 15})
	_UI.style_sort_option(_sort_option, false, 14)
	_sort_option.item_selected.connect(_on_sort_option_selected)
	_announce.name = "MarketLiveRegion"
	_announce.visible = true
	_announce.modulate.a = 0.0
	_UI.ctl(_announce, {"mf": Control.MOUSE_FILTER_IGNORE, "fm": Control.FOCUS_NONE, "min": Vector2(1.0, 1.0)})
	_announce.size = Vector2(1.0, 1.0)
	_announce.position = Vector2(-10000.0, -10000.0)
	_announce.accessibility_live = AccessibilityServer.LIVE_POLITE
	_a11y_host.add_child(_announce)
	refresh_chrome_locale()


## Refreshes keeper search/filter chrome in place for the active [Loc].
func refresh_chrome_locale() -> void:
	_search.placeholder_text = _t("ui.market.search_items_ctrl_f")
	_search.accessibility_name = _t("ui.inv.search_items")
	_UI.ctl(
		_cat_option,
		{
			"a11y": _t("ui.market.category_filter"),
			"tip":
			{"title": _t("ui.market.category_filter"), "summary": _t("ui.market.filter_market_items_by_category")}
		}
	)
	var keys: Array = Array(_cat_option.get_meta(&"cat_keys", []))
	for i in mini(_cat_option.item_count, keys.size()):
		var ck: String = str(keys[i])
		if ck == "all":
			_cat_option.set_item_text(i, _t("ui.inv.all"))
		else:
			for pair in CATEGORY_ORDER:
				if str(pair[0]) == ck:
					_cat_option.set_item_text(i, _cat_label(ck, str(pair[1])))
					break
	_UI.ctl(
		_sort_option,
		{
			"a11y": _t("ui.sort.tooltip_title"),
			"tip": {"title": _t("ui.sort.tooltip_title"), "summary": _t("ui.sort.tooltip_summary")},
		}
	)
	_populate_sort_option()


## Enriches a [method GameQuery.market_view] snapshot with Wave B Continental Auctions
## ([method GameQuery.continental_auctions_view]), Realized Net Arbitrage ([method GameQuery.net_arbitrage_view]),
## and optional World Economy market disruption context ([method GameQuery.economy_view])
## without mutating the source dictionary.
static func enrich_from_wave_b(
	mkt_view: Dictionary,
	cont_auctions: Dictionary = {},
	net_arb: Dictionary = {},
	econ_view: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = mkt_view.duplicate(true)
	if not cont_auctions.is_empty():
		out["continental_auctions"] = cont_auctions.duplicate(true)
	if not net_arb.is_empty():
		out["net_arbitrage"] = net_arb.duplicate(true)
	if not econ_view.is_empty():
		var target_mid: String = str(out.get("market_id", ""))
		for raw_m in Array(econ_view.get("markets", [])):
			if not (raw_m is Dictionary):
				continue
			var md: Dictionary = raw_m as Dictionary
			var matches_mid: bool = target_mid != "" and str(md.get("market_id", "")) == target_mid
			if matches_mid or (target_mid == "" and bool(md.get("is_player_here", false))):
				out["chronic_shortages"] = Array(md.get("chronic_shortages", [])).duplicate(true)
				out["chronic_shortage"] = not Array(md.get("chronic_shortages", [])).is_empty()
				out["war_severed_links"] = Array(md.get("war_severed_links", [])).duplicate(true)
				out["class_details"] = Dictionary(md.get("class_details", {})).duplicate(true)
				break
	return out


func _t_or(key: String, en_fallback: String, vi_fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if key != "" and l.has_key(key):
			return l.t(key, params)
		var code: String = l.active_locale()
		var base: String = vi_fallback if code == "vi" else en_fallback
		if code == Loc.PSEUDO_LOCALE:
			base = l.pseudo_transform(base)
		return l.substitute_tokens(base, params)
	var out: String = en_fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


## Refreshes localized chrome and rebuilds the market view in place on locale change.
func refresh_locale() -> void:
	refresh_chrome_locale()
	if not view.is_empty():
		_refresh_view_black_market_locale(view)
		var y: int = scroll.scroll_vertical
		var keep_q: String = _search.text
		_detach_keepers()
		super.show_view(view, "", locked)
		_search.text = keep_q
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


func _resolve_black_market_fields(v: Dictionary) -> Dictionary:
	var bm_dict: Dictionary = Dictionary(v.get("black_market", {})) if v.get("black_market") is Dictionary else {}
	var bm_id: String = str(v.get("black_market_id", bm_dict.get("id", ""))).strip_edges()
	var bm_name: String = str(v.get("black_market_name", bm_dict.get("name", ""))).strip_edges()
	var bm_open: String = str(v.get("black_market_opening", bm_dict.get("opening_condition", ""))).strip_edges()
	var bm_lore: String = str(v.get("black_market_lore", bm_dict.get("lore", ""))).strip_edges()
	var l: Loc = _loc()
	if l != null and bm_id != "":
		var rec_key: String = "black_market." + bm_id
		var ov_nm: String = l.resolve_optional_data("economy", rec_key, "name")
		if ov_nm != "":
			bm_name = ov_nm
		var ov_op: String = l.resolve_optional_data("economy", rec_key, "opening")
		if ov_op != "":
			bm_open = ov_op
		var ov_lr: String = l.resolve_optional_data("economy", rec_key, "lore")
		if ov_lr != "":
			bm_lore = ov_lr
	return {"id": bm_id, "name": bm_name, "opening": bm_open, "lore": bm_lore}


func _refresh_view_black_market_locale(v: Dictionary) -> void:
	var resolved: Dictionary = _resolve_black_market_fields(v)
	var bm_id: String = str(resolved.get("id", ""))
	if bm_id == "":
		return
	var bm_name: String = str(resolved.get("name", ""))
	var bm_open: String = str(resolved.get("opening", ""))
	var bm_lore: String = str(resolved.get("lore", ""))
	v["black_market_id"] = bm_id
	if bm_name != "":
		v["black_market_name"] = bm_name
	if bm_open != "":
		v["black_market_opening"] = bm_open
	if bm_lore != "":
		v["black_market_lore"] = bm_lore
	if v.get("black_market") is Dictionary:
		var bm_d: Dictionary = v["black_market"] as Dictionary
		if bm_name != "":
			bm_d["name"] = bm_name
		if bm_open != "":
			bm_d["opening_condition"] = bm_open
		if bm_lore != "":
			bm_d["lore"] = bm_lore


func _exit_tree() -> void:
	_clear_surplus_sell_queue()


## Resets active market tab, category filter, selection, and hint counters on session reset.
func reset_session() -> void:
	_clear_surplus_sell_queue()
	_first_use_hints_remaining = 3
	_tab = "buy"
	_category = "all"
	_sort_mode = "default"
	_selected_id = ""
	_selected_bucket = ""
	_qty = 1
	_reserve_amt = 0
	_claim_open = false
	_armed = {}
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	_rows.clear()
	_row_meta.clear()
	_tab_buttons.clear()
	super.reset_session()


## Window kind identifier for WindowHost routing (`"market"`).
func kind() -> String:
	return "market"


## Requests hiding the bottom action bar when empty.
func hide_empty_bar() -> bool:
	return true


## Localized title showing place name and market tier label (or read-only state).
func window_title(v: Dictionary) -> String:
	if bool(v.get("gone", false)):
		return _t("ui.market.market_read_only")
	var pname: String = str(v.get("place_name", _t("ui.map.market")))
	var pkind: String = str(v.get("place_kind", ""))
	var klabel: String = str(PLACE_KIND_LABELS.get(pkind, pkind.replace("_", " ").capitalize()))
	var max_t: int = int(v.get("max_tier_consumable", 0))
	var tier_tag: String = " (T0–T%d)" % max_t if bool(v.get("has_market", false)) else ""
	var state_tag: String = ""
	if not bool(v.get("has_market", false)):
		state_tag = _t("ui.market.no_market")
	elif not bool(v.get("is_here", true)):
		state_tag = _t("ui.barter.read_only")
	else:
		var acc: Dictionary = Dictionary(v.get("access", {}))
		if bool(acc.get("ok", true)):
			state_tag = _t("ui.market.open")
		else:
			var r: String = str(acc.get("reason", ""))
			state_tag = _t("ui.market.closed") if r == "market_closed" else _t("ui.market.embargoed")
	if klabel != "":
		return "%s · %s%s · %s" % [pname, klabel, tier_tag, state_tag]
	return "%s%s · %s" % [pname, tier_tag, state_tag]


## Active tab id ("buy", "sell", "pavilion", "auctions").
func active_tab() -> String:
	return _tab


## Active category filter ("all" or canonical kind key).
func active_category() -> String:
	return _category


## Currently selected item id ("" when none).
func selected_item_id() -> String:
	return _selected_id


## Active bulk quantity in M6 Selected pane.
func selected_qty() -> int:
	return _qty


## True when the inline Claim Box inset is expanded.
func is_claim_box_open() -> bool:
	return _claim_open


## True when a Confirm in place prompt is currently armed.
func is_confirm_armed() -> bool:
	return not _armed.is_empty()


## Current Spirit Stone display format ("plain" or "graded").
func stone_format() -> String:
	return _stone_fmt


func _has_shadow_desk(v: Dictionary = view) -> bool:
	var sd: Dictionary = Dictionary(v.get("shadow_desk", {}))
	return bool(sd.get("has_shadow_desk", false))


func _available_tabs(v: Dictionary = view) -> Array[String]:
	var tabs: Array[String] = ["buy", "sell", "pavilion", "auctions"]
	if _has_shadow_desk(v):
		tabs.append("shadow")
	return tabs


## Switches to [param tab_id] and rebuilds cleanly.
func set_tab(tab_id: String) -> void:
	if not _available_tabs().has(tab_id) or _tab == tab_id:
		return
	_clear_surplus_sell_queue()
	_tab = tab_id
	_selected_id = ""
	_selected_bucket = ""
	_qty = 1
	_armed = {}
	if _tab == "buy" and not view.is_empty():
		var first_id: String = _first_visible_buy_id(view)
		if first_id != "":
			_selected_id = first_id
			_selected_bucket = "buy"
	elif _tab == "shadow" and not view.is_empty():
		_select_default_shadow_item(view)
	_rebuild(false)
	tab_selected.emit(_tab)


func _select_default_shadow_item(v: Dictionary) -> void:
	var sd: Dictionary = Dictionary(v.get("shadow_desk", {}))
	var lots: Array = Array(sd.get("showcase_lots", []))
	for raw_l in lots:
		if raw_l is Dictionary:
			var lid: String = str((raw_l as Dictionary).get("lot_id", (raw_l as Dictionary).get("id", "")))
			if lid != "":
				_selected_id = lid
				_selected_bucket = "shadow_buy"
				return
	var f_cands: Array = Array(sd.get("fence_candidates", []))
	for raw_f in f_cands:
		if raw_f is Dictionary:
			var fid: String = str((raw_f as Dictionary).get("id", ""))
			if fid != "":
				_selected_id = fid
				_selected_bucket = "shadow_fence"
				return


## Sets the active category filter and rebuilds.
func set_category(cat_id: String) -> void:
	_category = cat_id if cat_id != "" else "all"
	_rebuild(false)


## Returns the active market sort mode (`"default"`, `"bargain"`, `"price_asc"`, `"price_desc"`, `"tier"`).
func sort_mode() -> String:
	return _sort_mode


## Sets the active market sort mode and rebuilds cleanly.
func set_sort_mode(mode: String) -> void:
	var normalized: String = "default"
	for spec in SORT_MODES:
		if str(spec[0]) == mode:
			normalized = mode
			break
	if _sort_mode == normalized:
		return
	_sort_mode = normalized
	_populate_sort_option()
	if not view.is_empty():
		_rebuild()


## Toggles the inline Place Claim Box inset.
func set_claim_box_open(open: bool) -> void:
	var cb: Dictionary = Dictionary(view.get("claim_box", {}))
	var cnt: int = int(cb.get("count", Array(cb.get("items", [])).size()))
	_claim_open = open and cnt > 0
	_armed = {}
	_rebuild()
	if _claim_open and _first_collect_btn != null:
		focus_later(_first_collect_btn)


## Selects an item row in [param bucket] ("buy", "sell", "collector", "showcase", "pawn", "consign").
func select_item(item_id: String, bucket: String = "") -> void:
	_selected_id = item_id
	_selected_bucket = bucket if bucket != "" else _tab
	_qty = 1
	_armed = {}
	_reserve_amt = 0
	_rebuild()
	var row_key: String = "%s:%s" % [_selected_bucket, _selected_id]
	if _rows.has(row_key):
		_ensure_row_visible.call_deferred(row_key)
	if _side_first_btn != null and not _side_first_btn.disabled:
		focus_later(_side_first_btn)


func _ensure_row_visible(row_key: String) -> void:
	if not is_inside_tree() or not _rows.has(row_key):
		return
	var ctl: Control = _rows[row_key] as Control
	if ctl != null and is_instance_valid(ctl) and ctl.is_inside_tree() and scroll.is_ancestor_of(ctl):
		if ctl == _first_row_btn:
			scroll.scroll_vertical = 0
		else:
			scroll.ensure_control_visible(ctl)


func _reset_scroll_to_top(tok: int) -> void:
	if tok != _scroll_reset_token or not is_inside_tree():
		return
	scroll.scroll_vertical = 0
	await get_tree().process_frame
	if tok != _scroll_reset_token or not is_inside_tree():
		return
	scroll.scroll_vertical = 0


## Updates the display format ("plain" | "graded") from PlayerSettings without emitting setting_changed.
func apply_stone_format(mode: String) -> void:
	var norm: String = "graded" if mode == "graded" else "plain"
	if _stone_fmt == norm:
		return
	_stone_fmt = norm
	if not view.is_empty():
		view["spirit_stone_format"] = _stone_fmt
		_rebuild()


## Sticky header height in layout pixels (for AC-3 <= 110 px verification at 1280x720).
func sticky_chrome_height() -> float:
	return header.get_combined_minimum_size().y


## Maps an item's raw kind to its canonical MarketWindow category key (3 folded sub-kinds).
static func display_kind(it: Dictionary) -> String:
	var k: String = str(it.get("kind", ""))
	match k:
		"artifact_blueprint":
			return "artifact"
		"storage":
			return "treasure"
		"talisman_pattern":
			return "talisman"
		_:
			return k


## Effective maximum NPC bidding cap ratio for a consigned Tier-2 item (AC-UX-MK-10):
## 0.55 for shelf_origin / market_bought, 0.79 for permanent max_uses pills, 1.35 for standard Tier-2.
static func effective_npc_cap_ratio(item: Dictionary) -> float:
	if bool(item.get("shelf_origin", false)) or bool(item.get("market_bought", false)):
		return 0.55
	if str(item.get("kind", "")) == "pill" and int(item.get("max_uses", 0)) > 0:
		return 0.79
	return 1.35


## True when a player auction reserve exceeds floor(effective_npc_cap * V_appraised).
static func is_reserve_over_cap(item: Dictionary, v_appraised: int, reserve: int) -> bool:
	var cap_v: int = int(floor(effective_npc_cap_ratio(item) * float(maxi(1, v_appraised))))
	return reserve > cap_v


## True while a text or numeric field inside this window has focus or Vietnamese IME composition is active (ADR-0010).
static func is_text_input_active(owner_ctl: Control) -> bool:
	return InputGuards.is_control_text_input(owner_ctl)


## Renders the market view from [param v], switching to [param section] (`buy`, `sell`, `pavilion`, or `auctions`).
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	_armed = {}
	if v.has("spirit_stone_format"):
		_stone_fmt = "graded" if str(v.get("spirit_stone_format", "plain")) == "graded" else "plain"
	match section:
		"buy", "sell", "pavilion", "auctions":
			if section != _tab:
				_clear_surplus_sell_queue()
			_tab = section
			_claim_open = false
		"shadow":
			if _has_shadow_desk(v):
				if section != _tab:
					_clear_surplus_sell_queue()
				_tab = "shadow"
				_claim_open = false
		"claim_box":
			_clear_surplus_sell_queue()
			_claim_open = true
	if _tab == "shadow" and not _has_shadow_desk(v):
		_tab = "buy"
		_selected_id = ""
		_selected_bucket = ""
	var cb: Dictionary = Dictionary(v.get("claim_box", {}))
	if int(cb.get("count", Array(cb.get("items", [])).size())) <= 0:
		_claim_open = false
	if _tab == "shadow":
		var sd_s: Dictionary = Dictionary(v.get("shadow_desk", {}))
		var valid_sb: bool = false
		if _selected_id != "":
			if _selected_bucket == "shadow_buy":
				for raw_l in Array(sd_s.get("showcase_lots", [])):
					if raw_l is Dictionary and str((raw_l as Dictionary).get("lot_id", (raw_l as Dictionary).get("id", ""))) == _selected_id:
						valid_sb = true
						break
			elif _selected_bucket == "shadow_fence":
				for raw_f in Array(sd_s.get("fence_candidates", [])):
					if raw_f is Dictionary and str((raw_f as Dictionary).get("id", "")) == _selected_id:
						valid_sb = true
						break
		if not valid_sb:
			_select_default_shadow_item(v)
	elif _tab == "buy":
		var buy_ids: Dictionary = {}
		for raw_b in Array(v.get("buy", [])):
			if raw_b is Dictionary:
				buy_ids[str((raw_b as Dictionary).get("id", ""))] = true
		if _selected_id == "" or (_selected_bucket in ["", "buy"] and not buy_ids.has(_selected_id)):
			var def_id: String = str(v.get("default_selected_id", ""))
			if def_id != "" and buy_ids.has(def_id):
				_selected_id = def_id
				_selected_bucket = "buy"
			else:
				var first_id: String = _first_visible_buy_id(v)
				if first_id != "":
					_selected_id = first_id
					_selected_bucket = "buy"
	_detach_keepers()
	_scroll_reset_token += 1
	var tok: int = _scroll_reset_token
	super.show_view(v, "", is_locked)
	scroll.scroll_vertical = 0
	_reset_scroll_to_top.call_deferred(tok)
	_advance_surplus_sell_after_view(v)


func _first_visible_buy_id(v: Dictionary) -> String:
	var buy_items: Array = Array(v.get("buy", []))
	if buy_items.is_empty():
		return ""
	var by_cat: Dictionary = {}
	for raw_it in buy_items:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var dk: String = display_kind(it)
		if _category != "all" and dk != _category:
			continue
		if not by_cat.has(dk):
			by_cat[dk] = str(it.get("id", ""))
	for pair in CATEGORY_ORDER:
		var ck: String = str(pair[0])
		if by_cat.has(ck) and str(by_cat[ck]) != "":
			return str(by_cat[ck])
	for raw_it in buy_items:
		if raw_it is Dictionary:
			var iid: String = str((raw_it as Dictionary).get("id", ""))
			if iid != "":
				return iid
	return ""


## Returns the initial focus control (claim box collect button, search bar, auction enter button, or default).
func first_focus() -> Control:
	if _claim_open and _first_collect_btn != null:
		return _first_collect_btn
	if _tab in ["buy", "sell"] and _search.is_inside_tree() and _search.visible:
		return _search
	if _tab == "auctions" and _attend_btn != null and not _attend_btn.disabled:
		return _attend_btn
	if _first_row_btn != null:
		return _first_row_btn
	if _tab_buttons.has(_tab):
		return _tab_buttons[_tab] as Control
	return super.first_focus()


## 5-step internal Esc priority stack (market-window.md §3, AC-UX-MK-14):
## Step 1 (TooltipLayer) is handled first by EscRouter in MapScreen.
## Step 2: Disarm armed Confirm in place (focus back to triggering button).
## Step 3: Collapse inline Claim Box inset OR blur focused Search LineEdit / Reserve SpinBox (IME-safe).
## Step 4: Deselect selected item row (focus back to that row).
## Step 5: Return false so WindowHost closes MarketWindow.
func cancel_inline() -> bool:
	if not _armed.is_empty():
		var back_name: String = str(_armed.get("trigger_focus_name", ""))
		_armed = {}
		_rebuild()
		if back_name != "":
			var btn: Control = find_child(back_name, true, false) as Control
			if btn != null:
				focus_later(btn)
		return true
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if (
		owner_ctl != null
		and (
			owner_ctl == _search
			or (_reserve_spin != null and (owner_ctl == _reserve_spin or _reserve_spin.is_ancestor_of(owner_ctl)))
		)
	):
		if InputGuards.is_ime_composing():
			return true  # Let IME cancel active composition first.
		owner_ctl.release_focus()
		if _tab_buttons.has(_tab):
			focus_later(_tab_buttons[_tab] as Control)
		return true
	if _claim_open:
		_claim_open = false
		_rebuild()
		if _claim_pill_btn != null:
			focus_later(_claim_pill_btn)
		return true
	if _selected_id != "":
		var prev_key: String = "%s:%s" % [_selected_bucket, _selected_id]
		_selected_id = ""
		_selected_bucket = ""
		_qty = 1
		_rebuild()
		if _rows.has(prev_key):
			focus_later(_rows[prev_key] as Control)
		return true
	return false


func _detach_keepers() -> void:
	for c: Control in [_search, _count, _cat_option, _sort_option]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


func _rebuild(preserve_scroll: bool = true) -> void:
	var y: int = scroll.scroll_vertical
	var keep_q: String = _search.text
	_scroll_reset_token += 1
	var tok: int = _scroll_reset_token
	_detach_keepers()
	super.show_view(view, "", locked)
	_search.text = keep_q
	if preserve_scroll:
		scroll.set_deferred("scroll_vertical", y)
	else:
		scroll.scroll_vertical = 0
		_reset_scroll_to_top.call_deferred(tok)


func _build() -> void:
	var v: Dictionary = view
	refresh_chrome_locale()
	_rows.clear()
	_row_meta.clear()
	_tab_buttons.clear()
	_reserve_spin = null
	_claim_pill_btn = null
	_attend_btn = null
	_first_collect_btn = null
	_first_row_btn = null
	_side_first_btn = null
	_refusal_label = null
	_refusal_inv_btn = null
	add_theme_constant_override(&"separation", 2 if compact else 4)
	header.add_theme_constant_override(&"separation", 2 if compact else 4)
	body.add_theme_constant_override(&"separation", 3 if compact else 5)
	var gone: bool = bool(v.get("gone", false))
	var has_mkt: bool = bool(v.get("has_market", false))
	var is_here: bool = bool(v.get("is_here", true)) and not gone
	var acc: Dictionary = Dictionary(v.get("access", {"ok": true}))
	var access_ok: bool = bool(acc.get("ok", true))
	var stale_ro: bool = gone or not is_here

	# --- M2 Status Row (<= 32 px) ------------------------------------------------
	_build_status_row(v, stale_ro)

	# --- M3 Tab Bar (<= 32 px) ---------------------------------------------------
	_build_tab_bar(v)

	# --- M4 Search & Category Filter (Buy / Sell only) ---------------------------
	if _tab in ["buy", "sell"] and has_mkt and not gone:
		_build_search_and_filter(v)

	# --- M2c Inline Claim Box Inset (Desktop: header inset <= 168 px; Compact: swaps M5 body) ---
	var cb: Dictionary = Dictionary(v.get("claim_box", {}))
	var cb_items: Array = Array(cb.get("items", []))
	if _claim_open and not cb_items.is_empty() and not compact:
		_build_claim_box_panel(header, cb, stale_ro, 160)

	# --- Body Ground -------------------------------------------------------------
	var ground_col: VBoxContainer = Illustrated.ground(body, 6 if compact else 8)
	if ground_col.get_parent() is PanelContainer:
		var g_sb: StyleBoxFlat = Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 6.0, 2)
		g_sb.content_margin_top = 4.0 if compact else 6.0
		g_sb.content_margin_bottom = 4.0 if compact else 6.0
		(ground_col.get_parent() as PanelContainer).add_theme_stylebox_override(&"panel", g_sb)
	if gone:
		_add_notice_banner(
			ground_col, "StaleReadOnlyBanner", _t("ui.market.this_settlement_is_no_longer_available_read"), AMBER_PAPER
		)
		return
	if stale_ro:
		_add_notice_banner(
			ground_col,
			"StaleReadOnlyBanner",
			_t("ui.market.not_at_read_only_prices_and_breakdowns_stay", {"p0": str(v.get("place_name", ""))}),
			AMBER_PAPER
		)
	var bm_res: Dictionary = _resolve_black_market_fields(v)
	var bm_name: String = str(bm_res.get("name", "")).strip_edges()
	if bm_name != "":
		var bm_open: String = str(bm_res.get("opening", "")).strip_edges()
		var bm_lore: String = str(bm_res.get("lore", "")).strip_edges()
		var bm_line: String = (
			_t("ui.market.black_market_badge", {"p0": bm_name, "p1": bm_open})
			if bm_open != ""
			else _t("ui.places.black_market_tip", {"p0": bm_name})
		)
		var bm_panel := _UI.panel(
			ground_col, Illustrated.box(Color("#EFE2BE"), AMBER_PAPER, 1, 6.0, 3), "BlackMarketBanner"
		)
		_UI.ctl(
			bm_panel,
			{
				"fm": Control.FOCUS_ALL,
				"mf": Control.MOUSE_FILTER_STOP,
				"a11y": bm_line,
				"tip":
				{
					"id": "market_black_market",
					"title": _t("ui.market.black_market_tip_title", {"p0": bm_name}),
					"summary": bm_lore if bm_lore != "" else bm_open,
				},
			}
		)
		bm_panel.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
		var bm_lbl := _UI.wlbl(bm_panel, bm_line, 16, AMBER_PAPER, &"", "BlackMarketLabel")
		bm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not has_mkt and not _has_shadow_desk(v):
		var empty_in: VBoxContainer = Illustrated.inset(ground_col, _t("ui.market.no_local_market"))
		_UI.wlbl(
			empty_in,
			_t("ui.market.there_is_no_market_at_visit_a_settlement_wit", {"p0": str(v.get("place_name", ""))}),
			16,
			Illustrated.INK,
			&"",
			"NoMarketNotice"
		)
		if _claim_open and not cb_items.is_empty() and compact:
			_build_claim_box_panel(ground_col, cb, stale_ro, 0)
		return
	if not access_ok:
		var r_code: String = str(acc.get("reason", "market_embargoed"))
		var msg: String = str(acc.get("message", _t("ui.market.market_closed_to_outsiders")))
		var title_tag: String = (
			_t("ui.market.market_closed") if r_code == "market_closed" else _t("ui.market.market_embargoed")
		)
		_add_notice_banner(ground_col, "EmbargoBanner", "%s — %s" % [title_tag, msg], AMBER_PAPER)

	# T2-01: Chronic Shortage & War-Severed Trade Link warning banners (pure Wave 2 DTO read)
	_build_disruption_banners(ground_col, v)

	# Compact mode swaps M5 body cleanly when Claim Box is expanded so M5 is never squeezed!
	if _claim_open and not cb_items.is_empty() and compact:
		_build_claim_box_panel(ground_col, cb, stale_ro, 0)
		return

	# Pinned M6 Selected / Consign Pane (GameWindow.use_side(290) compact / 350 desktop)
	var side_w: int = 290 if compact else 350
	use_side(side_w)
	var side_ground: VBoxContainer = Illustrated.ground(side, 3 if compact else 6)
	if compact and side_ground.get_parent() is PanelContainer:
		var sg_sb: StyleBoxFlat = Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 4.0, 2)
		sg_sb.content_margin_top = 3.0
		sg_sb.content_margin_bottom = 3.0
		(side_ground.get_parent() as PanelContainer).add_theme_stylebox_override(&"panel", sg_sb)
	# Compact Net Arbitrage teaser strip when GameQuery.net_arbitrage_view() is present on Buy/Sell tabs
	if _tab in ["buy", "sell"] and v.get("net_arbitrage") is Dictionary and not (v.get("net_arbitrage") as Dictionary).is_empty():
		var arb_d: Dictionary = v.get("net_arbitrage") as Dictionary
		var exec_n: int = int(arb_d.get("profitable_count", Array(arb_d.get("routes", [])).size()))
		var hyp_n: int = int(arb_d.get("hypothetical_count", Array(arb_d.get("hypothetical_routes", [])).size()))
		var arb_strip := _UI.panel(
			ground_col, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 5.0, 2), "MarketArbitrageStrip"
		)
		var arow := _UI.hbox(arb_strip, 8)
		_UI.wlbl(
			arow,
			_t_or(
				"ui.market.net_arbitrage_strip",
				"Realized Net Arbitrage: {exec} executable route(s) · {hyp} blocked/hypothetical",
				"Chênh lệch thực: {exec} tuyến khả thi · {hyp} tuyến bị chặn",
				{"exec": exec_n, "hyp": hyp_n}
			),
			16,
			RosewoodTheme.semantic_good_paper() if exec_n > 0 else Illustrated.INK,
			&"RowLabel",
			"MarketArbitrageSummary",
			true
		)
		var open_arb := _UI.btn(
			arow,
			_t_or("ui.market.open_arbitrage_ledger", "Open Arbitrage Ledger", "Mở sổ chênh lệch"),
			func(): open_requested.emit("economy", "arbitrage", ""),
			"OpenArbitrageLedgerBtn",
			&"",
			Vector2(0, 32),
			null,
			false,
			14
		)
		_style_wood_button(open_arb, false)

	match _tab:
		"buy":
			_build_buy_tab(v, ground_col, side_ground, stale_ro, access_ok)
		"sell":
			_build_sell_tab(v, ground_col, side_ground, stale_ro, access_ok)
		"pavilion":
			_build_pavilion_tab(v, ground_col, side_ground, stale_ro, access_ok)
		"auctions":
			_build_auctions_tab(v, ground_col, side_ground, stale_ro, access_ok)
		"shadow":
			_build_shadow_desk_tab(v, ground_col, side_ground, stale_ro)


# --- M2 Status Row ---------------------------------------------------------------


func _build_status_row(v: Dictionary, stale_ro: bool) -> void:
	var row: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	row.name = "StatusRow"
	row.add_theme_constant_override(&"separation", 5 if compact else 8)
	row.custom_minimum_size = Vector2(0, 32)
	var on_cont: bool = bool(v.get("on_continent", true))
	var pool_bal: float = float(v.get("pool_balance", 0.0))
	var pool_start: float = float(v.get("pool_start_of_season", 0.0))
	var pav: Dictionary = Dictionary(v.get("pavilion", {}))
	var pawn_cap: int = int(pav.get("pawn_season_cap", 0))
	var pawn_rem: int = int(pav.get("pawn_cap_remaining", 0))

	# Commons Pool readout (underlined focusable tooltip stop with inline Spirit Stone symbol)
	var pool_txt: String = ""
	if not on_cont:
		pool_txt = _t("ui.market.pool_direct_purse")
	elif compact:
		pool_txt = _t("ui.market.pool", {"p0": HudReadouts.format_stones(pool_bal, _stone_fmt, false, true)})
	else:
		pool_txt = _t("ui.market.pool", {"p0": HudReadouts.format_stones(pool_bal, _stone_fmt, false, false)})
	var pool_lt_bb: String = UiSymbols.bb("lt", 16, colourblind)
	var pool_bb: String = (
		("%s %s" % [pool_lt_bb, UiSymbols.escape_bbcode(pool_txt)])
		if pool_lt_bb != ""
		else UiSymbols.escape_bbcode(pool_txt)
	)
	var pool_lbl: RichTextLabel = _UI.rtxt(null, pool_bb, 16, Illustrated.INK, false, "PoolReadout", false)
	_UI.ctl(pool_lbl, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP, "sfv": Control.SIZE_SHRINK_CENTER})
	pool_lbl.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	pool_lbl.accessibility_name = _t(
		"ui.market.commons_pool",
		{"p0": _t("ui.market.direct_purse") if not on_cont else HudReadouts.format_stones_tooltip(pool_bal)}
	)
	var pool_lines: Array[String] = []
	if on_cont:
		pool_lines.append(_t("ui.market.current_balance", {"p0": HudReadouts.format_stones_tooltip(pool_bal)}))
		pool_lines.append(_t("ui.market.season_start_pool", {"p0": HudReadouts.format_stones(pool_start, _stone_fmt)}))
		pool_lines.append(
			_t(
				"ui.market.seasonal_pawn_cap_remaining_s_s_25",
				{
					"p0": HudReadouts.format_stones(pawn_rem, _stone_fmt),
					"p1": HudReadouts.format_stones(pawn_cap, _stone_fmt)
				}
			)
		)
	else:
		pool_lines.append(_t("ui.market.off_continent_direct_purse_settlement_no_reg"))
	(
		TooltipLayer
		. set_tip(
			pool_lbl,
			_with_first_use_hint(
				{
					"id": "market_pool",
					"title": _t("ui.market.commons_pool_liquidity"),
					"fact": HudReadouts.format_stones_tooltip(pool_bal) if on_cont else _t("ui.market.direct_purse"),
					"summary": _t("ui.market.regional_liquidity_backing_local_market_and"),
					"lines": pool_lines,
				}
			)
		)
	)
	row.add_child(pool_lbl)

	# Clickable Cargo link -> open_requested("inventory", "", "")
	var cw: int = int(v.get("cargo_weight", 0))
	var ccap: int = maxi(1, int(v.get("cargo_capacity", 30)))
	var cargo_btn := _UI.btn(
		row,
		_t("ui.market.d_d_wt" if compact else "ui.market.cargo_d_d_wt", {"p0": cw, "p1": ccap}),
		func(): open_requested.emit("inventory", "", ""),
		"CargoLinkBtn",
		&"TextButton",
		Vector2(32, 32),
		null,
		false,
		16
	)
	_set_btn_icon(cargo_btn, "win_inventory", 16)
	_UI.ctl(
		cargo_btn,
		{
			"a11y": _t("ui.barter.cargo_of_weight_open_inventory", {"p0": cw, "p1": ccap}),
			"tip":
			{
				"id": "market_cargo",
				"title": _t("ui.barter.cargo_capacity"),
				"fact": _t("ui.barter.wt_wt_free", {"p0": cw, "p1": ccap, "p2": maxi(0, ccap - cw)}),
				"summary": _t("ui.market.click_to_open_inventory_to_equip_a_storage_r")
			}
		}
	)

	# Spacer pushes right-side controls cleanly
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	# Purse quick readout (desktop only — Z1 already carries purse at compact)
	if not compact:
		var purse_v: float = float(v.get("player_stones", 0))
		var purse_txt: String = _t("ui.market.purse", {"p0": HudReadouts.format_stones(purse_v, _stone_fmt)})
		var purse_bb: String = (
			("%s %s" % [pool_lt_bb, UiSymbols.escape_bbcode(purse_txt)])
			if pool_lt_bb != ""
			else UiSymbols.escape_bbcode(purse_txt)
		)
		var purse_lbl: RichTextLabel = _UI.rtxt(row, purse_bb, 16, Illustrated.INK, false, "PurseReadout", false)
		purse_lbl.add_theme_stylebox_override(
			&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)
		)
		_UI.ctl(
			purse_lbl,
			{
				"fm": Control.FOCUS_ALL,
				"mf": Control.MOUSE_FILTER_STOP,
				"sfv": Control.SIZE_SHRINK_CENTER,
				"a11y": _t("ui.market.your_purse", {"p0": HudReadouts.format_stones_tooltip(purse_v)}),
				"tip":
				{
					"id": "market_purse",
					"title": _t("ui.market.spirit_stones_linh_thach"),
					"fact": HudReadouts.format_stones_tooltip(purse_v),
					"summary": _t("ui.market.single_integer_currency_plain_graded_toggle")
				}
			}
		)

	# World Economy shortcut -> open_requested("economy", market_id, "")
	var econ_btn := _UI.btn(
		row,
		_t("ui.economy.title_world") + " ›",
		func(): open_requested.emit("economy", str(v.get("market_id", "")), ""),
		"MarketWorldEconomyBtn",
		&"",
		Vector2(32, 32),
		{
			"id": "market_world_economy",
			"title": _t("ui.economy.title_world"),
			"summary": _t("ui.market.world_economy_summary")
		},
		false,
		16
	)
	_set_btn_icon(econ_btn, "win_economy", 16)
	_style_wood_button(econ_btn, false)
	econ_btn.accessibility_name = _t("ui.economy.title_world")

	# Spirit Stone display format quick-toggle (self-evident localized 1,000 vs 10 Mid / 1.000 vs 10 Trung example, R-12)
	var plain_ex: String = HudReadouts.format_stones(1000.0, "plain", false, false, "", false, _loc())
	var graded_ex: String = HudReadouts.format_stones(1000.0, "graded", false, false, "", false, _loc())
	var fmt_btn_txt: String = graded_ex if _stone_fmt == "graded" else plain_ex
	var fmt_mode_desc: String = (
		_t("ui.barter.graded_100_tiers") if _stone_fmt == "graded" else _t("ui.barter.plain_grouped_integers")
	)
	var fmt_btn := _UI.btn(
		row,
		fmt_btn_txt,
		_on_toggle_stone_format,
		"StoneFormatToggle",
		&"",
		Vector2(78, 32),
		null,
		false,
		15 if compact else 16
	)
	_set_btn_icon(fmt_btn, "lt", 15)
	_style_wood_button(fmt_btn, _stone_fmt == "graded")
	fmt_btn.accessibility_name = _t("ui.market.spirit_stone_display_press_to_switch", {"p0": fmt_mode_desc})
	(
		TooltipLayer
		. set_tip(
			fmt_btn,
			{
				"id": "market_stone_format",
				"title": _t("ui.barter.spirit_stone_display_format"),
				"fact": fmt_mode_desc,
				"summary": _t("ui.market.lossless_display_switch_synced_with_game_men"),
				"lines": [
					"%s: %s" % [_t("ui.barter.plain_grouped_integers"), plain_ex],
					"%s: %s" % [_t("ui.barter.graded_100_tiers"), graded_ex],
				],
			}
		)
	)

	# Conditional Claim (N) pill — strictly hidden when N == 0!
	var cb: Dictionary = Dictionary(v.get("claim_box", {}))
	var cb_n: int = int(cb.get("count", Array(cb.get("items", [])).size()))
	if cb_n > 0:
		var cp := _UI.btn(
			row,
			_t("ui.market.claim", {"p0": cb_n, "p1": "−" if _claim_open else "+"}),
			func(): set_claim_box_open(not _claim_open),
			"ClaimPillBtn",
			&"",
			Vector2(96, 32),
			null,
			false,
			16
		)
		_set_btn_icon(cp, "badge_star_dao", 16)
		_style_wood_button(cp, _claim_open)
		cp.accessibility_name = _t(
			"ui.market.place_claim_box_unclaimed_lots_waiting",
			{"p0": cb_n, "p1": (", " + _t("ui.market.expanded")) if _claim_open else ""}
		)
		(
			TooltipLayer
			. set_tip(
				cp,
				{
					"id": "market_claim_pill",
					"title": _t("ui.market.place_claim_box"),
					"fact": _t("ui.market.lots_held_safely_here_never_decays", {"p0": cb_n}),
					"summary":
					(
						_t("ui.market.collect_won_or_returned_auction_items_anytim")
						if not stale_ro
						else _t("ui.market.travel_here_to_collect_held_lots")
					),
				}
			)
		)
		_claim_pill_btn = cp


func _on_toggle_stone_format() -> void:
	var next_mode: String = "plain" if _stone_fmt == "graded" else "graded"
	_stone_fmt = next_mode
	view["spirit_stone_format"] = next_mode
	_announce_polite(
		(
			_t("ui.barter.spirit_stone_display_set_to_graded_100")
			if next_mode == "graded"
			else _t("ui.barter.spirit_stone_display_set_to_plain_integers")
		)
	)
	setting_changed.emit("spirit_stone_format", next_mode)
	_rebuild()


# --- M3 Tab Bar ------------------------------------------------------------------


func _build_tab_bar(v: Dictionary) -> void:
	var buy_n: int = Array(v.get("buy", [])).size()
	var sell_n: int = Array(v.get("sell", [])).size()
	var pav: Dictionary = Dictionary(v.get("pavilion", {}))
	var sc_n: int = Array(pav.get("showcase", [])).size()
	var aucs: Array = Array(v.get("auctions", []))
	var auc_tag: String = ""
	for raw_a in aucs:
		if raw_a is Dictionary:
			var ad: Dictionary = raw_a as Dictionary
			if str(ad.get("status", "")) == "open":
				auc_tag = _t("ui.market.open_2")
				break
			var rem_s: int = int(ad.get("seasons_until_fire", 0))
			if auc_tag == "" and rem_s > 0:
				auc_tag = "T−%d" % rem_s
	var specs: Array = [
		[
			"buy",
			_t("ui.abode.buy") if compact else _t("ui.market.buy", {"p0": buy_n}),
			_t("ui.market.buy_items", {"p0": buy_n}),
			"bubble_market"
		],
		[
			"sell",
			_t("ui.barter.sell") if compact else _t("ui.market.sell", {"p0": sell_n}),
			_t("ui.market.sell_items", {"p0": sell_n}),
			"lt"
		],
		[
			"pavilion",
			_t("ui.market.pavilion") if compact else _t("ui.market.pavilion_2", {"p0": sc_n}),
			_t("ui.market.van_bao_lau_pavilion_showcase_items", {"p0": sc_n}),
			"win_sect"
		],
		[
			"auctions",
			(_t("ui.market.auctions", {"p0": auc_tag})) if auc_tag != "" else _t("ui.market.auctions_2"),
			_t("ui.market.periodic_auctions"),
			"badge_star_dao"
		],
	]
	if _has_shadow_desk(v):
		var sd: Dictionary = Dictionary(v.get("shadow_desk", {}))
		var sd_lots_n: int = Array(sd.get("showcase_lots", [])).size()
		var sd_lbl: String = (
			_t_or("ui.market.shadow_tab_compact", "Shadow", "Ám Quầy")
			if compact
			else _t_or("ui.market.shadow_tab", "Shadow Desk ({n})", "Ám Quầy ({n})", {"n": sd_lots_n})
		)
		var sd_title: String = _t_or("ui.market.shadow_tab_title", "Hắc Thị Shadow Desk ({n} illicit lots)", "Ám Quầy Hắc Thị ({n} vật phẩm cấm)", {"n": sd_lots_n})
		specs.append(["shadow", sd_lbl, sd_title, "elem_am"])
	if compact:
		# Single-row HBox keeps compact sticky_chrome_height() <= 110 px even before layout width settles.
		var row := _UI.hbox(header, 4, "TabBar")
		row.custom_minimum_size = Vector2(0, 32)
		for spec in specs:
			var tid: String = str(spec[0])
			var active: bool = _tab == tid
			var b := _UI.btn(
				row,
				str(spec[1]),
				set_tab.bind(tid),
				"Tab_" + tid,
				&"",
				Vector2(68, 32),
				{"id": "tab_" + tid, "title": str(spec[2]), "summary": _t("ui.barter.switch_tab_ctrl_tab_or_lt_rt")},
				false,
				14
			)
			_UI.ctl(b, {"toggle": true, "pressed": active, "sfh": Control.SIZE_EXPAND_FILL})
			_set_btn_icon(b, str(spec[3]), 16)
			_UI.style_active_tab(b, active, true)
			b.accessibility_name = "%s%s" % [str(spec[2]), (", " + _t("ui.dao_do.selected")) if active else ""]
			_tab_buttons[tid] = b
		return
	var tab_defs: Array = []
	for spec in specs:
		var tid: String = str(spec[0])
		var active: bool = _tab == tid
		tab_defs.append(
			{
				"id": tid,
				"name": "Tab_" + tid,
				"label": str(spec[1]),
				"icon_id": str(spec[3]),
				"tip": {"id": "tab_" + tid, "title": str(spec[2]), "summary": _t("ui.barter.switch_tab_ctrl_tab_or_lt_rt")},
				"a11y": "%s%s" % [str(spec[2]), (", " + _t("ui.dao_do.selected")) if active else ""],
			}
		)
	var strip: Control = _UI.tab_strip(header, tab_defs, _tab, set_tab, false)
	strip.name = "TabBar"
	var btn_map: Dictionary = Dictionary(strip.get_meta(&"tab_buttons", {}))
	for tid_k in btn_map:
		var b: Button = btn_map[tid_k] as Button
		if b != null:
			b.custom_minimum_size = Vector2(88.0, 32.0)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_tab_buttons[str(tid_k)] = b


# --- M4 Search & Category Filter -------------------------------------------------


func _build_search_and_filter(v: Dictionary) -> void:
	var src_rows: Array = Array(v.get("buy", [])) if _tab == "buy" else Array(v.get("sell", []))
	var present: Dictionary = {}
	for raw_r in src_rows:
		if raw_r is Dictionary:
			present[display_kind(raw_r as Dictionary)] = true
	if _category != "all" and not present.has(_category):
		_category = "all"
	if compact:
		# Single-row inline [Search...] [Category v] [Sort v] <= 32 px (keeps sticky chrome <= 110 px at 720p)
		var srow := _UI.hbox(header, 5, "CompactSearchRow")
		srow.custom_minimum_size = Vector2(0, 32)
		_search.custom_minimum_size = Vector2(148, 32)
		srow.add_child(_search)
		srow.add_child(_count)
		_populate_cat_option(present)
		_cat_option.custom_minimum_size = Vector2(96, 32)
		srow.add_child(_cat_option)
		_populate_sort_option()
		_UI.style_sort_option(_sort_option, true, 13)
		_sort_option.custom_minimum_size = Vector2(96, 32)
		srow.add_child(_sort_option)
	else:
		var srow := _UI.hbox(header, 8, "SearchRow")
		_search.custom_minimum_size = Vector2(148, 32)
		srow.add_child(_search)
		srow.add_child(_count)
		var sort_lbl := _UI.lbl(srow, _t("ui.sort.label"), 16, Illustrated.INK, false, &"", "SortLabel")
		sort_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_populate_sort_option()
		_UI.style_sort_option(_sort_option, false, 14)
		_sort_option.custom_minimum_size = Vector2(128, 32)
		srow.add_child(_sort_option)
		var chips := _UI.hflow(header, 6, 4, "CategoryChips")
		var all_b := _UI.btn(
			chips, _t("ui.inv.all"), set_category.bind("all"), "CatChip_all", &"", Vector2(44, 32), null, false, 16
		)
		_set_btn_icon(all_b, "win_inventory", 16)
		_style_wood_button(all_b, _category == "all")
		all_b.accessibility_name = (
			_t("ui.market.all_categories") + ((", " + _t("ui.dao_do.selected")) if _category == "all" else "")
		)
		for pair in CATEGORY_ORDER:
			var ck: String = str(pair[0])
			if not present.has(ck):
				continue  # Hide absent category chips at >= 1500 px!
			var clbl: String = _cat_label(ck, str(pair[1]))
			var active: bool = _category == ck
			var cb_btn := _UI.btn(
				chips, clbl, set_category.bind(ck), "CatChip_" + ck, &"", Vector2(44, 32), null, false, 16
			)
			_set_btn_icon(cb_btn, _category_icon_id(ck), 16)
			_style_wood_button(cb_btn, active)
			cb_btn.accessibility_name = "%s%s" % [clbl, (", " + _t("ui.dao_do.selected")) if active else ""]


func _populate_cat_option(present: Dictionary) -> void:
	_cat_option.clear()
	var keys: Array[String] = ["all"]
	_cat_option.add_item(_t("ui.inv.all"), 0)
	var sel_idx: int = 0
	for pair in CATEGORY_ORDER:
		var ck: String = str(pair[0])
		if not present.has(ck):
			continue
		var idx: int = keys.size()
		keys.append(ck)
		_cat_option.add_item(_cat_label(ck, str(pair[1])), idx)
		if _category == ck:
			sel_idx = idx
	_cat_option.set_meta(&"cat_keys", keys)
	_cat_option.select(sel_idx)


func _on_cat_option_selected(index: int) -> void:
	var keys: Array = Array(_cat_option.get_meta(&"cat_keys", ["all"]))
	if index >= 0 and index < keys.size():
		set_category(str(keys[index]))


func _populate_sort_option() -> void:
	if not is_instance_valid(_sort_option):
		return
	_sort_option.clear()
	var sel_idx: int = 0
	for i in SORT_MODES.size():
		var spec: Array = SORT_MODES[i]
		_sort_option.add_item(_t(str(spec[1])), i)
		if str(spec[0]) == _sort_mode:
			sel_idx = i
	_sort_option.select(sel_idx)


func _on_sort_option_selected(index: int) -> void:
	if index >= 0 and index < SORT_MODES.size():
		set_sort_mode(str(SORT_MODES[index][0]))


func _sort_market_group(group: Array, is_buy_channel: bool) -> void:
	if _sort_mode == "default" or group.size() <= 1:
		return
	var mode: String = _sort_mode
	group.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa: int = int(a.get("price", 0))
			var pb: int = int(b.get("price", 0))
			match mode:
				"bargain":
					var da: int = _item_price_delta_pct(a, pa)
					var db: int = _item_price_delta_pct(b, pb)
					if da != db:
						# Buy: lowest delta (biggest discount, e.g. -20%) first; Sell: highest delta (+20% premium) first.
						return (da < db) if is_buy_channel else (da > db)
				"price_asc":
					if pa != pb:
						return pa < pb
				"price_desc":
					if pa != pb:
						return pa > pb
				"tier":
					var ta: int = int(a.get("tier", 0))
					var tb: int = int(b.get("tier", 0))
					if ta != tb:
						return ta > tb
					var ra: int = int(a.get("rarity", 0))
					var rb: int = int(b.get("rarity", 0))
					if ra != rb:
						return ra > rb
			if pa != pb:
				return pa < pb
			var na: String = str(a.get("name", ""))
			var nb: String = str(b.get("name", ""))
			if na != nb:
				return na < nb
			return str(a.get("id", "")) < str(b.get("id", ""))
	)


func _on_search_changed(text: String) -> void:
	var q: String = TextNorm.fold(text.strip_edges())
	var total: int = 0
	var hit: int = 0
	for key in _rows:
		var b: Button = _rows[key] as Button
		if b == null or not is_instance_valid(b):
			continue
		total += 1
		var hay: String = str(b.get_meta(&"search", ""))
		var matched: bool = q == "" or hay.contains(q)
		if matched:
			hit += 1
		b.modulate.a = 1.0 if matched else 0.45
	if q == "":
		_count.text = ""
		_count.visible = false
	else:
		_count.text = ("%d/%d" % [hit, total]) if compact else _t("ui.market.d_of_d_match", {"p0": hit, "p1": total})
		_count.visible = true


# --- M2c Place Claim Box Inset ---------------------------------------------------


func _build_claim_box_panel(parent: Control, cb: Dictionary, stale_ro: bool, max_scroll_h: int) -> void:
	var inset_col: VBoxContainer = Illustrated.inset(
		parent, _t("ui.market.place_claim_box_safe_never_decays"), true, "badge_star_dao"
	)
	inset_col.get_parent().name = "ClaimBoxInset"
	var place_id: String = str(cb.get("place_id", view.get("place_id", "")))
	var cw: int = int(cb.get("cargo_weight", view.get("cargo_weight", 0)))
	var ccap: int = maxi(1, int(cb.get("cargo_capacity", view.get("cargo_capacity", 30))))
	var free_wt: int = maxi(0, ccap - cw)
	var items: Array = Array(cb.get("items", []))
	var top_bar := _UI.hbox(inset_col, 8)
	_UI.wlbl(
		top_bar,
		_t("ui.market.cargo_headroom_wt_free_wt", {"p0": free_wt, "p1": cw, "p2": ccap}),
		16,
		Illustrated.INK,
		&"",
		"",
		true
	)
	var fit_ids: Array = []
	var rem_wt: int = free_wt
	for raw_it in items:
		if raw_it is Dictionary:
			var wt_i: int = (
				int((raw_it as Dictionary).get("weight_unit", 1)) * maxi(1, int((raw_it as Dictionary).get("qty", 1)))
			)
			if wt_i <= rem_wt:
				fit_ids.append(str((raw_it as Dictionary).get("id", "")))
				rem_wt -= wt_i
	var collect_all_why: String = ""
	if stale_ro:
		collect_all_why = _t("ui.market.travel_to_to_collect", {"p0": str(cb.get("place_name", place_id))})
	elif locked:
		collect_all_why = _t("ui.window.locked_event_waits")
	elif fit_ids.is_empty():
		collect_all_why = _t("ui.market.cargo_full_free_space_in_inventory_first")
	var all_btn := _make_action_btn(
		_t("ui.market.collect_all_fitting"), "CollectAllClaimBtn", top_bar, collect_all_why, compact
	)
	all_btn.custom_minimum_size = Vector2(128, 32)
	all_btn.pressed.connect(func(): action_requested.emit("collect_claim_box", [place_id, fit_ids]))
	if compact:
		var back_btn := _UI.btn(
			top_bar,
			_t("ui.market.back_to_market"),
			func(): set_claim_box_open(false),
			"CloseClaimBoxBtn",
			&"",
			Vector2(96, 32),
			null,
			false,
			16
		)
		_style_wood_button(back_btn, false)
	var list_host: VBoxContainer = inset_col
	if max_scroll_h > 0:
		var sc := _UI.scroll(
			inset_col,
			"ClaimBoxScroll",
			ScrollContainer.SCROLL_MODE_DISABLED,
			ScrollContainer.SCROLL_MODE_AUTO,
			false,
			false
		)
		sc.custom_minimum_size = Vector2(0, mini(max_scroll_h, maxi(44, items.size() * 40)))
		list_host = _UI.vbox(sc, 3, "", true)
	for raw_it in items:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var iid: String = str(it.get("id", ""))
		var wt: int = int(it.get("weight_unit", 1)) * maxi(1, int(it.get("qty", 1)))
		var r := _UI.hbox(list_host, 8, "ClaimRow_" + iid)
		r.mouse_filter = Control.MOUSE_FILTER_PASS
		r.add_child(_make_item_icon(str(it.get("icon", "")), int(it.get("rarity", 1)), 36, it))
		var info := _UI.wlbl(
			r,
			"%s  ·  %d wt" % [str(it.get("name", iid)), wt],
			16,
			_rarity_colour(int(it.get("rarity", 1)), "paper"),
			&"",
			"",
			true
		)
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var claim_tip: Dictionary = {
			"id": "claim_item_" + iid,
			"title": "%s (%s)" % [str(it.get("name", iid)), _rarity_word(int(it.get("rarity", 1)))],
			"fact": "%d wt" % wt,
			"summary": Loc.en_inline_realms(str(it.get("text", "")), _loc()),
		}
		var claim_lore: String = ItemCardView.resolve_item_lore(it, _loc())
		if claim_lore != "":
			claim_tip["lore"] = claim_lore
		TooltipLayer.set_tip(r, _with_first_use_hint(claim_tip))
		var c_why: String = ""
		var cargo_short: int = maxi(0, wt - free_wt)
		if stale_ro:
			c_why = _t("ui.market.not_at_this_settlement")
		elif locked:
			c_why = _t("ui.window.locked_event_waits")
		elif cargo_short > 0:
			c_why = _t("ui.market.cargo_full_free_wt_first", {"p0": cargo_short})
		var cbtn := _make_action_btn(_t("ui.market.collect"), "CollectClaim_" + iid, r, c_why, false)
		cbtn.custom_minimum_size = Vector2(84, 32)
		cbtn.pressed.connect(func(): action_requested.emit("collect_claim_box", [place_id, [iid]]))
		if _first_collect_btn == null and not cbtn.disabled:
			_first_collect_btn = cbtn
		if cargo_short > 0 and not stale_ro and not locked:
			_UI.btn(
				r,
				_t("ui.barter.inventory"),
				func(): open_requested.emit("inventory", "", ""),
				"ClaimInventoryLink_" + iid,
				&"TextButton",
				Vector2(32, 32),
				null,
				false,
				16
			)


# --- Tab 1: Buy ------------------------------------------------------------------


func _build_buy_tab(
	v: Dictionary, body_col: VBoxContainer, side_col: VBoxContainer, stale_ro: bool, access_ok: bool
) -> void:
	var buy_items: Array = Array(v.get("buy", []))
	var by_cat: Dictionary = {}
	for raw_it in buy_items:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var dk: String = display_kind(it)
		if _category != "all" and dk != _category:
			continue
		if not by_cat.has(dk):
			by_cat[dk] = []
		(by_cat[dk] as Array).append(it)
	var picked: Dictionary = {}
	var any_shown: bool = false
	for pair in CATEGORY_ORDER:
		var ck: String = str(pair[0])
		if not by_cat.has(ck):
			continue
		var group: Array = (by_cat[ck] as Array).duplicate()
		if group.is_empty():
			continue
		_sort_market_group(group, true)
		any_shown = true
		var sec: VBoxContainer = section_in(
			body_col, "buy_" + ck, "%s (%d)" % [_cat_label(ck, str(pair[1])), group.size()], true, _category_icon_id(ck)
		)
		for raw_it in group:
			var it: Dictionary = raw_it as Dictionary
			var iid: String = str(it.get("id", ""))
			var badges: Array[String] = []
			if bool(it.get("already_learned", false)):
				badges.append(_t("ui.market.already_learned"))
			var owned_n: int = int(it.get("owned_qty", 0))
			if owned_n > 0:
				badges.append(_t("ui.market.owned_n", {"p0": owned_n}))
			if bool(it.get("shelf_protected", false)):
				badges.append(_t("ui.refining.rarity.r3"))
			if bool(it.get("is_raw", false)):
				badges.append(_t("ui.market.raw_pool"))
			var sub_k: String = _sub_kind_label(str(it.get("kind", "")))
			if sub_k != "":
				badges.append(sub_k)
			var orig_m: String = str(it.get("origin_market", ""))
			if orig_m != "":
				badges.append(_t("ui.market.origin", {"p0": orig_m}))
			if _is_item_chronic_shortage(v, it):
				badges.append(_t_or("ui.market.chronic_shortage_badge", "Chronic shortage", "Thiếu hụt kéo dài"))
			var btn: Button = _build_item_list_row(sec, it, "buy", int(it.get("price", 0)), badges, true)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == iid and (_selected_bucket == "buy" or _selected_bucket == ""):
				picked = it
	if not any_shown:
		var emp: VBoxContainer = Illustrated.inset(body_col, _t("ui.market.tier_1_stalls"))
		var msg: String = (
			_t("ui.market.no_items_match_this_filter")
			if _category != "all"
			else _t("ui.market.no_goods_on_stall_this_season")
		)
		emp.add_child(_paper_label(msg, 16, Illustrated.INK))
		if _category != "all":
			var reset_b := _UI.btn(
				emp,
				_t("ui.market.show_all"),
				set_category.bind("all"),
				"ShowAllCategoriesBtn",
				&"",
				Vector2(96, 32),
				null,
				false,
				16
			)
			_style_wood_button(reset_b, false)
	_on_search_changed(_search.text)
	_build_buy_selected_pane(v, side_col, picked, stale_ro, access_ok)


func _build_buy_selected_pane(
	v: Dictionary, side_col: VBoxContainer, it: Dictionary, stale_ro: bool, access_ok: bool
) -> void:
	var box: VBoxContainer = Illustrated.inset(side_col, _t("ui.focus.selected"), true, "badge_combat_jian")
	box.name = "SelectedPane"
	_tighten_selected_inset(box)
	if it.is_empty():
		box.add_child(_paper_label(_t("ui.market.select_an_item_to_inspect_price_breakdown_an"), 16, Illustrated.INK))
		return
	var iid: String = str(it.get("id", ""))
	var stock_qty: int = maxi(1, int(it.get("qty", 1)))
	_qty = clampi(_qty, 1, stock_qty)
	var unit_p: int = maxi(1, int(it.get("price", 1)))
	var total_p: int = unit_p * _qty
	var wt_unit: int = maxi(0, int(it.get("weight_unit", 0)))
	var total_wt: int = wt_unit * _qty
	var purse: int = int(v.get("player_stones", 0))
	var cw: int = int(v.get("cargo_weight", 0))
	var ccap: int = maxi(1, int(v.get("cargo_capacity", 30)))
	var place_id: String = str(v.get("place_id", ""))
	_add_selected_item_header(box, it, stock_qty, wt_unit)

	# Price Breakdown link (structured Breakdown.to_dict().steps ONLY)
	var bd: Dictionary = Dictionary(it.get("breakdown", {}))
	var extra_notes: Array[String] = _item_extra_tooltip_notes(it, true)
	_add_breakdown_row(
		box,
		_t("ui.market.unit") if compact else _t("ui.market.unit_price"),
		unit_p,
		bd,
		extra_notes,
		"BuyUnitPriceBreakdown"
	)
	if str(it.get("kind", "")) == "cong_phap":
		box.add_child(_paper_label(_t_dyn(MANUAL_RESALE_WARN), 16, AMBER_PAPER))

	# Bulk steppers: HFlowContainer (2 rows inside 290 px), HIDDEN when stack.qty == 1!
	if stock_qty > 1:
		_add_bulk_stepper_cluster(
			box,
			stock_qty,
			func(new_q: int):
				_qty = clampi(new_q, 1, stock_qty)
				_armed = {}
				_rebuild()
		)
	var total_col: Color = Illustrated.CINNABAR if total_p > purse else Illustrated.INK
	if compact:
		_add_lt_line(
			box,
			_t(
				"ui.market.total_s_d_wt_d_d_wt",
				{
					"p0": HudReadouts.format_stones(total_p, _stone_fmt),
					"p1": total_wt,
					"p2": cw + total_wt,
					"p3": ccap
				}
			),
			16,
			total_col
		)
	else:
		_add_lt_line(
			box,
			_t("ui.market.total_wt", {"p0": HudReadouts.format_stones(total_p, _stone_fmt), "p1": total_wt}),
			16,
			total_col
		)
		_add_lt_line(
			box,
			_t(
				"ui.market.after_s_d_d_wt",
				{"p0": HudReadouts.format_stones(purse - total_p, _stone_fmt), "p1": cw + total_wt, "p2": ccap}
			),
			16,
			Illustrated.GILT
		)
	var why: String = ""
	var cargo_short: int = maxi(0, (cw + total_wt) - ccap)
	if stale_ro:
		why = _t("ui.market.not_at_this_settlement_read_only")
	elif not access_ok:
		why = str(Dictionary(v.get("access", {})).get("message", _t("ui.market.market_access_restricted")))
	elif locked:
		why = _t("ui.window.locked_event_waits")
	elif total_p > purse:
		why = _t("ui.market.need_more", {"p0": HudReadouts.format_stones(total_p - purse, _stone_fmt)})
	elif cargo_short > 0:
		why = _t("ui.market.cargo_full_free_wt_first", {"p0": cargo_short})
	var lbl_buy: String = (
		_t("ui.market.buy_2", {"p0": _qty, "p1": HudReadouts.format_stones(total_p, _stone_fmt)})
		if _qty > 1
		else _t("ui.market.buy", {"p0": HudReadouts.format_stones(total_p, _stone_fmt)})
	)
	var b: Button = _make_action_btn(lbl_buy, "BuyCommitBtn", box, why, true)
	_set_btn_icon(b, "lt", 15)
	b.pressed.connect(func(): action_requested.emit("buy_bulk", [place_id, iid, _qty]))
	_side_first_btn = b
	_add_inline_refusal_note(box, why, cargo_short > 0 and not stale_ro and not locked and access_ok)
	_add_item_card_details(box, it)


# --- Tab 2: Sell -----------------------------------------------------------------


func _build_sell_tab(
	v: Dictionary, body_col: VBoxContainer, side_col: VBoxContainer, stale_ro: bool, access_ok: bool
) -> void:
	var sell_items: Array = Array(v.get("sell", []))
	var phu_baos: Array = []
	var regular: Dictionary = {}
	for raw_it in sell_items:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if bool(it.get("is_phu_bao", false)):
			phu_baos.append(it)
		var dk: String = display_kind(it)
		if _category != "all" and dk != _category:
			continue
		if not regular.has(dk):
			regular[dk] = []
		(regular[dk] as Array).append(it)
	var picked: Dictionary = {}
	var picked_is_collector: bool = false

	# FP-35: Safe Bulk-Sell Common T1 Surplus bar (excludes equipped, natal, bound, reserved, named/set, Phù Bảo, recipe/plan herbs)
	if not sell_items.is_empty():
		var surplus: Dictionary = collect_common_t1_surplus(v)
		var s_stacks: int = int(surplus.get("stack_count", 0))
		var s_units: int = int(surplus.get("unit_count", 0))
		var s_lt: int = int(surplus.get("est_lt", 0))
		var s_targets: Array = Array(surplus.get("items", []))
		var s_bar := _UI.panel_vbox(
			body_col,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2),
			4,
			"SurplusSellBar",
			true
		)
		var s_why: String = ""
		if stale_ro:
			s_why = _t("ui.market.not_at_this_settlement_read_only")
		elif not access_ok:
			s_why = str(Dictionary(v.get("access", {})).get("message", _t("ui.market.market_access_restricted")))
		elif locked:
			s_why = _t("ui.window.locked_event_waits")
		elif s_stacks <= 0:
			s_why = _t("ui.market.sell_t1_surplus_none")
		if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "SellT1SurplusBtn":
			_render_confirm_in_place(s_bar)
		else:
			var s_lbl: String = _t(
				"ui.market.sell_t1_surplus_btn",
				{"p0": s_units, "p1": HudReadouts.format_stones(s_lt, _stone_fmt)}
			)
			var s_btn: Button = _make_action_btn(s_lbl, "SellT1SurplusBtn", s_bar, s_why, false)
			_set_btn_icon(s_btn, "lt", 15)
			TooltipLayer.set_tip(
				s_btn,
				{
					"title": s_lbl,
					"summary": s_why if s_why != "" else _t("ui.market.sell_t1_surplus_tip")
				}
			)
			if s_why == "":
				var s_lines: Array[String] = [
					_t(
						"ui.market.sell_t1_surplus_confirm",
						{"p0": s_stacks, "p1": s_units, "p2": HudReadouts.format_stones(s_lt, _stone_fmt)}
					)
				]
				s_btn.pressed.connect(
					_arm_confirm.bind(
						"__sell_t1_surplus__",
						[s_targets],
						s_lines,
						_t("ui.market.sell_t1_surplus_confirm_btn"),
						"SellT1SurplusBtn"
					)
				)

	# Dedicated Phù Bảo Private Collector Offer card
	if not phu_baos.is_empty():
		var pb_sec: VBoxContainer = section_in(
			body_col, "sell_phu_bao_collector", _t("ui.market.phu_bao_private_collector_0_60"), true, "item:talisman_phu_bao"
		)
		pb_sec.get_parent().name = "PhuBaoCollectorCard"
		for raw_pb in phu_baos:
			var pb: Dictionary = raw_pb as Dictionary
			var pid: String = str(pb.get("id", ""))
			var inner_it: Dictionary = Dictionary(pb.get("item", {}))
			var chg: int = int(inner_it.get("charges", pb.get("charges", 0)))
			var max_c: int = maxi(1, int(inner_it.get("max_charges", pb.get("max_charges", 3))))
			var badges: Array[String] = ["%d/%d" % [chg, max_c]]
			if chg <= 0:
				badges.append(_t("ui.market.spent"))
			if bool(inner_it.get("bound", false)):
				badges.append(_t("ui.barter.bound"))
			if bool(inner_it.get("reserved", false)):
				badges.append(_t("ui.barter.reserved"))
			if bool(pb.get("is_natal", false)):
				badges.append(_t("ui.barter.natal"))
			var offer_est: int = int(pb.get("collector_offer", int(floor(float(pb.get("price", 0))))))
			var btn: Button = _build_item_list_row(pb_sec, pb, "collector", offer_est, badges, false)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == pid and _selected_bucket == "collector":
				picked = pb
				picked_is_collector = true
	var any_shown: bool = not phu_baos.is_empty()
	for pair in CATEGORY_ORDER:
		var ck: String = str(pair[0])
		if not regular.has(ck):
			continue
		var group: Array = (regular[ck] as Array).duplicate()
		if group.is_empty():
			continue
		_sort_market_group(group, false)
		any_shown = true
		var sec: VBoxContainer = section_in(
			body_col, "sell_" + ck, "%s (%d)" % [_cat_label(ck, str(pair[1])), group.size()], true, _category_icon_id(ck)
		)
		for raw_it in group:
			var it: Dictionary = raw_it as Dictionary
			var iid: String = str(it.get("id", ""))
			var badges: Array[String] = _sell_item_badges(it)
			var btn: Button = _build_item_list_row(sec, it, "sell", int(it.get("price", 0)), badges, false)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == iid and _selected_bucket == "sell":
				picked = it
				picked_is_collector = false
	if not any_shown:
		var emp: VBoxContainer = Illustrated.inset(body_col, _t("ui.market.your_inventory"))
		emp.add_child(_paper_label(_t("ui.market.no_items_to_sell"), 16, Illustrated.INK))
	_on_search_changed(_search.text)
	_build_sell_selected_pane(v, side_col, picked, picked_is_collector, stale_ro, access_ok)


func _sell_item_badges(it: Dictionary) -> Array[String]:
	var badges: Array[String] = []
	var inner: Dictionary = Dictionary(it.get("item", {}))
	var reason: String = str(it.get("outbound_reason", ""))
	if bool(it.get("is_non_fungible", false)) and not bool(it.get("is_phu_bao", false)):
		badges.append(_t("ui.market.tier_2"))
	if bool(it.get("is_natal", false)):
		badges.append(_t("ui.barter.natal"))
	if bool(inner.get("bound", false)) or reason == "bound":
		badges.append(_t("ui.barter.bound"))
	if bool(inner.get("reserved", false)) or reason == "reserved":
		badges.append(_t("ui.barter.reserved"))
	if bool(inner.get("consigned", false)) or reason == "consigned":
		badges.append(_t("ui.barter.consigned"))
	if reason == "equipped":
		badges.append(_t("ui.barter.equipped"))
	if reason == "planted":
		badges.append(_t("ui.barter.planted"))
	if reason == "forbidden_manual":
		badges.append(_t("ui.market.forbidden"))
	if bool(inner.get("is_phu_bao", false)) and int(inner.get("charges", 0)) <= 0:
		badges.append(_t("ui.market.spent"))
	if bool(inner.get("shelf_origin", false)) or bool(inner.get("market_bought", false)):
		badges.append("0.55×")
	if str(it.get("kind", "")) == "pill" and int(inner.get("max_uses", 0)) > 0:
		badges.append("0.79× Elixir")
	if _is_item_chronic_shortage(view, it):
		badges.append(_t_or("ui.market.chronic_shortage_badge", "Chronic shortage", "Thiếu hụt kéo dài"))
	return badges


func _build_sell_selected_pane(
	v: Dictionary, side_col: VBoxContainer, it: Dictionary, is_collector: bool, stale_ro: bool, access_ok: bool
) -> void:
	var box: VBoxContainer = Illustrated.inset(
		side_col,
		_t("ui.market.collector_offer") if is_collector else _t("ui.focus.selected"),
		true,
		"badge_star_dao" if is_collector else "badge_combat_jian"
	)
	box.name = "SelectedPane"
	_tighten_selected_inset(box)
	if it.is_empty():
		box.add_child(_paper_label(_t("ui.market.select_an_item_to_inspect_its_sell_price_and"), 16, Illustrated.INK))
		return
	var iid: String = str(it.get("id", ""))
	var stock_qty: int = maxi(1, int(it.get("qty", 1)))
	_qty = 1 if is_collector else clampi(_qty, 1, stock_qty)
	var wt_unit: int = maxi(0, int(it.get("weight_unit", 0)))
	var unit_p: int = (
		maxi(0, int(it.get("collector_offer", it.get("price", 0))))
		if is_collector
		else maxi(0, int(it.get("price", 0)))
	)
	var total_offer: int = unit_p * _qty
	if not is_collector and _qty > 1:
		var pre_map: Variant = it.get("bulk_totals", null)
		if pre_map is Dictionary and (pre_map as Dictionary).has(_qty):
			total_offer = int((pre_map as Dictionary)[_qty])
		elif bulk_sell_quote_fn.is_valid():
			var qres: Variant = bulk_sell_quote_fn.call(iid, _qty)
			if qres is Dictionary and qres.has("offer_raw"):
				total_offer = int((qres as Dictionary).get("offer_raw", total_offer))
	var on_cont: bool = bool(v.get("on_continent", true))
	var pool_floor: int = int(floor(float(v.get("pool_balance", 0.0))))
	var is_raw: bool = bool(it.get("is_raw", str(it.get("kind", "")) in ["herb", "material"]))
	var is_t2: bool = bool(it.get("is_non_fungible", false))
	var place_id: String = str(v.get("place_id", ""))
	_add_selected_item_header(box, it, stock_qty, wt_unit)
	var bd: Dictionary = (
		Dictionary(it.get("collector_breakdown", it.get("breakdown", {})))
		if is_collector
		else Dictionary(it.get("breakdown", {}))
	)
	_add_breakdown_row(
		box,
		_t("ui.market.collector_offer") if is_collector else _t("ui.market.unit_price"),
		unit_p,
		bd,
		_item_extra_tooltip_notes(it, false),
		"SellUnitPriceBreakdown"
	)
	if not is_collector and stock_qty > 1 and not is_t2:
		_add_bulk_stepper_cluster(
			box,
			stock_qty,
			func(new_q: int):
				_qty = clampi(new_q, 1, stock_qty)
				_armed = {}
				_rebuild()
		)
	var why: String = ""
	var shortfall: int = 0
	var payout: int = total_offer
	var triggers: Array[String] = []
	if stale_ro:
		why = _t("ui.market.not_at_this_settlement_read_only")
	elif not access_ok:
		why = str(Dictionary(v.get("access", {})).get("message", _t("ui.market.market_access_restricted")))
	elif locked:
		why = _t("ui.window.locked_event_waits")
	elif not bool(it.get("outbound_ok", true)):
		why = str(it.get("outbound_message", it.get("outbound_reason", _t("ui.market.cannot_sell_this_item"))))
	elif is_t2 and not is_collector:
		why = _t("ui.market.tier_2_treasure_use_the_pavilion_barter_or_a")
	elif on_cont:
		if is_collector or (_qty == 1 and not is_raw):
			if pool_floor < 1:
				why = _t("ui.market.pool_is_empty_0_spirit_stones_available")
			elif pool_floor < total_offer:
				payout = pool_floor
				shortfall = total_offer - pool_floor
				triggers.append(
					_t(
						"ui.market.pool_can_pay_s_of_s_forfeit_s",
						{
							"p0": HudReadouts.format_stones(payout, _stone_fmt),
							"p1": HudReadouts.format_stones(total_offer, _stone_fmt),
							"p2": HudReadouts.format_stones(shortfall, _stone_fmt)
						}
					)
				)
		elif pool_floor < total_offer:
			why = _t(
				"ui.market.pool_cannot_pay_lower_qty_or_visit_a_larger",
				{"p0": HudReadouts.format_stones(total_offer, _stone_fmt)}
			)
	if bool(it.get("is_natal", false)):
		var ns: int = int(it.get("natal_seasons", 0))
		var npct: float = float(it.get("natal_bonus_pct", float(ns) * 0.5))
		triggers.append(_t("ui.market.breaks_natal_bond_seasons_permanently_lost_0", {"p0": ns, "p1": "%.1f" % (npct)}))
	if shortfall > 0:
		_add_lt_line(
			box,
			_t(
				"ui.market.payout_today_s_shortfall_s",
				{
					"p0": HudReadouts.format_stones(payout, _stone_fmt),
					"p1": HudReadouts.format_stones(shortfall, _stone_fmt)
				}
			),
			16,
			AMBER_PAPER
		)
	else:
		_add_lt_line(
			box,
			_t("ui.market.payout_wt", {"p0": HudReadouts.format_stones(payout, _stone_fmt), "p1": wt_unit * _qty}),
			16,
			Illustrated.INK
		)
	var act_name: String = "sell_phu_bao_collector" if is_collector else "sell_bulk"
	var act_args: Array = (
		[place_id, iid, {"confirm_shortfall": true, "confirm_natal": true, "confirmed": true}]
		if is_collector
		else [place_id, iid, _qty, {"confirm_shortfall": true, "confirm_natal": true, "confirmed": true}]
	)
	var btn_name: String = "SellCollectorBtn" if is_collector else "SellCommitBtn"
	var btn_txt: String = (
		(_t("ui.market.sell_to_collector", {"p0": HudReadouts.format_stones(payout, _stone_fmt)}))
		if is_collector
		else (
			(_t("ui.market.sell_2", {"p0": _qty, "p1": HudReadouts.format_stones(payout, _stone_fmt)}))
			if _qty > 1
			else (_t("ui.market.sell", {"p0": HudReadouts.format_stones(payout, _stone_fmt)}))
		)
	)
	if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == btn_name:
		_render_confirm_in_place(box)
	else:
		var b: Button = _make_action_btn(btn_txt, btn_name, box, why, true)
		_set_btn_icon(b, "lt", 15)
		if triggers.is_empty():
			b.pressed.connect(func(): action_requested.emit(act_name, act_args))
		else:
			b.pressed.connect(_arm_confirm.bind(act_name, act_args, triggers, _t("ui.market.confirm_sell"), btn_name))
		_side_first_btn = b
		_add_inline_refusal_note(box, why, false)
	_add_item_card_details(box, it)


# --- Tab 3: Pavilion (Vạn Bảo Lâu) ----------------------------------------------


func _build_pavilion_tab(
	v: Dictionary, body_col: VBoxContainer, side_col: VBoxContainer, stale_ro: bool, access_ok: bool
) -> void:
	var pav: Dictionary = Dictionary(v.get("pavilion", {}))
	var on_cont: bool = bool(v.get("on_continent", true))
	var pawn_cap: int = int(pav.get("pawn_season_cap", 0))
	var pawn_rem: int = int(pav.get("pawn_cap_remaining", 0))
	var sc_max: int = int(pav.get("showcase_slot_max", 0))
	var sc_items: Array = Array(pav.get("showcase", []))
	var pawn_items: Array = Array(pav.get("pawn_candidates", []))
	var vault_dest: String = str(pav.get("vault_dest_place_name", pav.get("vault_dest_place_id", "")))
	body_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# M5a Sub-Header
	var sub := Illustrated.inset(body_col, "")
	sub.get_parent().name = "PavilionSubHeader"
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sub_txt: String = (
		_t(
			"ui.market.seasonal_pawn_cap_remaining_s_s_25_of_start",
			{
				"p0": HudReadouts.format_stones(pawn_rem, _stone_fmt),
				"p1": HudReadouts.format_stones(pawn_cap, _stone_fmt),
				"p2": sc_items.size(),
				"p3": sc_max
			}
		)
		if on_cont
		else _t("ui.market.off_continent_pavilion_direct_purse_no_seaso", {"p0": sc_items.size(), "p1": sc_max})
	)
	_UI.wlbl(sub, sub_txt, 16, Illustrated.INK, &"", "", true)
	var picked: Dictionary = {}
	var picked_mode: String = ""

	# Showcase Section
	var sc_sec: VBoxContainer = section_in(
		body_col, "pavilion_showcase", _t("ui.market.van_bao_lau_appraised_showcase_1_80_appraisa"), true, "badge_star_dao"
	)
	sc_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if sc_max <= 0:
		var dest_nm: String = vault_dest if vault_dest != "" else _t("ui.market.regional_hub")
		_UI.wlbl(
			sc_sec,
			_t("ui.market.n_0_showcase_slots_here_pawned_treasures_for", {"p0": dest_nm}),
			16,
			Illustrated.INK,
			&"",
			"VaultForwardNotice",
			true
		)
	elif sc_items.is_empty():
		_UI.wlbl(
			sc_sec, _t("ui.market.no_showcase_curiosities_on_display_this_year"), 16, Illustrated.INK, &"", "", true
		)
	else:
		for raw_s in sc_items:
			if not (raw_s is Dictionary):
				continue
			var s_it: Dictionary = raw_s as Dictionary
			var sid: String = str(s_it.get("id", ""))
			var src_tag: String = (
				_t("ui.market.pawned")
				if str(s_it.get("pavilion_source", "auto")) == "pawned"
				else _t("ui.market.curated")
			)
			var badges: Array[String] = [src_tag]
			if bool(s_it.get("already_learned", false)):
				badges.append(_t("ui.market.already_learned"))
			var sc_owned: int = int(s_it.get("owned_qty", 0))
			if sc_owned > 0:
				badges.append(_t("ui.market.owned_n", {"p0": sc_owned}))
			if str(s_it.get("kind", "")) == "cong_phap":
				badges.append("0.55× Resale")
			var btn: Button = _build_item_list_row(sc_sec, s_it, "showcase", int(s_it.get("price", 0)), badges, true)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == sid and _selected_bucket == "showcase":
				picked = s_it
				picked_mode = "showcase"

	# Instant Pawn Desk Section
	var pw_sec: VBoxContainer = section_in(
		body_col, "pavilion_pawn", _t("ui.market.instant_pawn_desk_your_tier_2_items_0_55_qty"), true, "lt"
	)
	pw_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if pawn_items.is_empty():
		_UI.wlbl(
			pw_sec, _t("ui.market.you_carry_no_tier_2_treasures_eligible_for_t"), 16, Illustrated.INK, &"", "", true
		)
	else:
		for raw_p in pawn_items:
			if not (raw_p is Dictionary):
				continue
			var p_it: Dictionary = raw_p as Dictionary
			var pid: String = str(p_it.get("id", ""))
			var inner: Dictionary = Dictionary(p_it.get("item", {}))
			var badges: Array[String] = []
			if bool(inner.get("unique", false)) or str(inner.get("named", "")) != "":
				badges.append(_t("ui.barter.unique"))
			if bool(p_it.get("is_natal", false)) or Array(p_it.get("warnings", [])).has("natal"):
				badges.append(_t("ui.barter.natal"))
			if bool(p_it.get("will_split", false)) or int(p_it.get("qty", 1)) > 1:
				badges.append(_t("ui.market.qty_1_split"))
			if bool(p_it.get("is_forbidden_outside", false)):
				badges.append(_t("ui.market.sect_forbidden_40"))
			if bool(p_it.get("is_capped", false)):
				badges.append(_t("ui.market.capped"))
			if bool(inner.get("bound", false)):
				badges.append(_t("ui.barter.bound"))
			if bool(inner.get("reserved", false)):
				badges.append(_t("ui.barter.reserved"))
			var offer_shown: int = int(p_it.get("capped_offer", p_it.get("offer_raw", 0)))
			var btn: Button = _build_item_list_row(pw_sec, p_it, "pawn", offer_shown, badges, false)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == pid and _selected_bucket == "pawn":
				picked = p_it
				picked_mode = "pawn"
	_build_pavilion_selected_pane(v, side_col, picked, picked_mode, stale_ro, access_ok)


func _build_pavilion_selected_pane(
	v: Dictionary, side_col: VBoxContainer, it: Dictionary, mode: String, stale_ro: bool, access_ok: bool
) -> void:
	var title: String = (
		_t("ui.market.selected_showcase")
		if mode == "showcase"
		else (_t("ui.market.selected_pawn_offer") if mode == "pawn" else _t("ui.focus.selected"))
	)
	var box: VBoxContainer = Illustrated.inset(
		side_col, title, true, "badge_star_dao" if mode == "showcase" else "badge_combat_jian"
	)
	box.name = "SelectedPane"
	_tighten_selected_inset(box)
	if it.is_empty():
		box.add_child(_paper_label(_t("ui.market.select_a_showcase_curiosity_or_tier_2_treasu"), 16, Illustrated.INK))
		return
	var iid: String = str(it.get("id", ""))
	var place_id: String = str(v.get("place_id", ""))
	var v_app: int = int(it.get("v_appraised", 0))
	var bd: Dictionary = Dictionary(it.get("breakdown", {}))
	_add_selected_item_header(box, it, int(it.get("qty", 1)), int(it.get("weight_unit", 0)))
	_add_lt_line(box, _t("ui.market.appraisal_v", {"p0": HudReadouts.format_stones(v_app, _stone_fmt)}), 16, Illustrated.INK)
	if mode == "showcase":
		var price: int = int(it.get("price", 0))
		var pawn_est: int = maxi(1, int(floor(float(v_app) * 0.55)))
		_add_breakdown_row(
			box, _t("ui.market.showcase_1_80"), price, bd, _item_extra_tooltip_notes(it, true), "ShowcasePriceBreakdown"
		)
		if str(it.get("kind", "")) == "cong_phap":
			box.add_child(_paper_label(_t_dyn(MANUAL_RESALE_WARN), 16, AMBER_PAPER))
		var purse: int = int(v.get("player_stones", 0))
		var cw: int = int(v.get("cargo_weight", 0))
		var ccap: int = maxi(1, int(v.get("cargo_capacity", 30)))
		var wt_u: int = int(it.get("weight_unit", 0))
		var cargo_short: int = maxi(0, (cw + wt_u) - ccap)
		var why: String = ""
		if stale_ro:
			why = _t("ui.market.not_at_this_settlement_read_only")
		elif not access_ok:
			why = str(Dictionary(v.get("access", {})).get("message", _t("ui.market.market_access_restricted")))
		elif locked:
			why = _t("ui.window.locked_event_waits")
		elif price > purse:
			why = _t("ui.market.need_more", {"p0": HudReadouts.format_stones(price - purse, _stone_fmt)})
		elif cargo_short > 0:
			why = _t("ui.market.cargo_full_free_wt_first", {"p0": cargo_short})

		# Trigger #7: Buying from Vạn Bảo Lâu Showcase prints 1.80x vs 0.55x Pawn spread!
		var triggers: Array[String] = [
			_t(
				"ui.market.showcase_buy_costs_1_80_s_vs_0_55_instant_pa",
				{
					"p0": HudReadouts.format_stones(price, _stone_fmt),
					"p1": HudReadouts.format_stones(pawn_est, _stone_fmt)
				}
			)
		]
		if str(it.get("kind", "")) == "cong_phap":
			triggers.append("• " + _t_dyn(MANUAL_RESALE_WARN))
		if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "BuyShowcaseBtn":
			_render_confirm_in_place(box)
		else:
			var b: Button = _make_action_btn(
				_t("ui.market.buy_showcase", {"p0": HudReadouts.format_stones(price, _stone_fmt)}),
				"BuyShowcaseBtn",
				box,
				why,
				true
			)
			_set_btn_icon(b, "lt", 15)
			b.pressed.connect(
				_arm_confirm.bind(
					"buy_showcase", [place_id, iid, true], triggers, _t("ui.market.confirm_buy"), "BuyShowcaseBtn"
				)
			)
			_side_first_btn = b
			_add_inline_refusal_note(box, why, cargo_short > 0 and not stale_ro and not locked and access_ok)
		_add_item_card_details(box, it)
		return

	# Pawn mode
	var offer_raw: int = int(it.get("offer_raw", 0))
	var capped_offer: int = int(it.get("capped_offer", offer_raw))
	var is_capped: bool = bool(it.get("is_capped", false))
	var shortfall: int = int(it.get("shortfall", maxi(0, offer_raw - capped_offer)))
	var inner: Dictionary = Dictionary(it.get("item", {}))
	var is_forb_out: bool = bool(it.get("is_forbidden_outside", false))
	var has_bm_bonus: bool = (
		is_forb_out and not bool(inner.get("shelf_origin", false)) and not bool(inner.get("market_bought", false))
	)
	var rate_lbl: String = _t("ui.market.black_market_pawn_0_825") if has_bm_bonus else _t("ui.market.pawn_0_55")
	_add_breakdown_row(box, rate_lbl, offer_raw, bd, _item_extra_tooltip_notes(it, false), "PawnPriceBreakdown")
	if bool(it.get("will_split", false)) or int(it.get("qty", 1)) > 1:
		box.add_child(_paper_label(_t("ui.market.stack_split_pawns_exactly_qty_1_unit"), 16, Illustrated.INK))
	if is_capped and shortfall > 0:
		_add_lt_line(
			box,
			_t(
				"ui.market.payout_s_shortfall_s",
				{
					"p0": HudReadouts.format_stones(capped_offer, _stone_fmt),
					"p1": HudReadouts.format_stones(shortfall, _stone_fmt)
				}
			),
			16,
			AMBER_PAPER
		)
	else:
		_add_lt_line(
			box,
			_t("ui.market.payout_today", {"p0": HudReadouts.format_stones(capped_offer, _stone_fmt)}),
			16,
			Illustrated.INK
		)
	if is_forb_out:
		box.add_child(_paper_label(_t("ui.market.dest_black_market_absorbed_no_showcase"), 16, AMBER_PAPER))
	else:
		var sc_max: int = int(Dictionary(v.get("pavilion", {})).get("showcase_slot_max", 0))
		box.add_child(
			_paper_label(
				(
					_t("ui.market.dest_showcase_held_2y")
					if sc_max > 0
					else _t("ui.market.dest_regional_hub_vault_held_2y")
				),
				16,
				Illustrated.GILT
			)
		)
	var why: String = ""
	if stale_ro:
		why = _t("ui.market.not_at_this_settlement_read_only")
	elif not access_ok:
		why = str(Dictionary(v.get("access", {})).get("message", _t("ui.market.market_access_restricted")))
	elif locked:
		why = _t("ui.window.locked_event_waits")
	elif not bool(it.get("ok", true)):
		why = str(it.get("message", it.get("reason", _t("ui.market.cannot_pawn_this_item"))))

	# Merge ALL applicable triggers (#1 Natal, #2 Pool Shortfall, #3 Unique/Signature, #6 Outside Forbidden Chân Truyền)
	var triggers: Array[String] = []
	var warns: Array = Array(it.get("warnings", []))
	var is_nat: bool = bool(it.get("is_natal", false)) or warns.has("natal")
	if is_nat:
		var ns: int = int(it.get("natal_seasons", 0))
		var npct: float = float(it.get("natal_bonus_pct", float(ns) * 0.5))
		triggers.append(_t("ui.market.breaks_natal_bond_seasons_lost", {"p0": ns, "p1": "%.1f" % (npct)}))
	var is_unq: bool = bool(inner.get("unique", false)) or str(inner.get("named", "")) != "" or warns.has("unique")
	if is_unq:
		triggers.append(_t("ui.market.unique_heirloom_pawned_re_buy_costs_1_80"))
	if is_capped and shortfall > 0:
		triggers.append(
			_t(
				"ui.market.pool_cap_pay_s_of_s_forfeit_s",
				{
					"p0": HudReadouts.format_stones(capped_offer, _stone_fmt),
					"p1": HudReadouts.format_stones(offer_raw, _stone_fmt),
					"p2": HudReadouts.format_stones(shortfall, _stone_fmt)
				}
			)
		)
	if is_forb_out:
		var rate_s: String = "0.825×" if has_bm_bonus else "0.55×"
		triggers.append(_t("ui.market.sect_forbidden_legacy_arms_40_standing", {"p0": rate_s}))
	var cflags := {
		"confirm_natal": true,
		"confirm_unique": true,
		"confirm_shortfall": true,
		"confirm_forbidden": true,
		"confirmed": true
	}
	if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "PawnCommitBtn":
		_render_confirm_in_place(box)
	else:
		var b: Button = _make_action_btn(
			_t("ui.market.pawn", {"p0": HudReadouts.format_stones(capped_offer, _stone_fmt)}),
			"PawnCommitBtn",
			box,
			why,
			true
		)
		_set_btn_icon(b, "lt", 15)
		if triggers.is_empty():
			b.pressed.connect(func(): action_requested.emit("pawn_item", [place_id, iid, cflags]))
		else:
			b.pressed.connect(
				_arm_confirm.bind(
					"pawn_item", [place_id, iid, cflags], triggers, _t("ui.market.confirm_pawn"), "PawnCommitBtn"
				)
			)
		_side_first_btn = b
		_add_inline_refusal_note(box, why, false)
	_add_item_card_details(box, it)


## Collects safe common Tier-1 surplus items eligible for bulk sell (FP-35), strictly excluding
## equipped, planted, natal, bound, reserved, armed Combat Belt pills, consigned, locked, favorited,
## named/set, Tier-2+, Phù Bảo, manuals/blueprints/diagrams/eggs/talismans, combat pills, refining
## materials, breakthrough pills, aged rare herbs, and active Plant Plan / recipe-needed herbs.
static func collect_common_t1_surplus(v: Dictionary) -> Dictionary:
	var place_id: String = str(v.get("place_id", ""))
	var on_cont: bool = bool(v.get("on_continent", true))
	var pool_left: int = int(floor(float(v.get("pool_balance", 0.0)))) if on_cont else 1_000_000_000
	var needed_ids: Dictionary = {}
	for nk in ["needed_herbs", "recipe_herbs", "plant_plan_herbs"]:
		for h in Array(v.get(nk, [])):
			needed_ids[str(h)] = true
	var pp: Variant = v.get("plant_plan", null)
	if pp is Dictionary:
		for h in Array((pp as Dictionary).get("needed_herbs", [])):
			needed_ids[str(h)] = true
		for raw_s in Array((pp as Dictionary).get("seed_targets", [])):
			needed_ids[str(raw_s)] = true
	const EXCLUDED_KINDS := [
		"cong_phap", "blueprint", "artifact_blueprint", "diagram", "diagram_manual",
		"recipe", "recipe_manual", "alchemy_recipe",
		"talisman", "talisman_pattern", "phu_bao", "beast_egg", "insect_egg", "insect_brood", "storage",
		"pill", "material"
	]
	const EXCLUDED_REASONS := ["equipped", "planted", "bound", "reserved", "consigned", "forbidden_manual"]
	var items: Array = []
	var unit_count: int = 0
	var est_lt: int = 0
	for raw_it in Array(v.get("sell", [])):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if not bool(it.get("outbound_ok", true)):
			continue
		if bool(it.get("is_non_fungible", false)) or bool(it.get("is_phu_bao", false)) or bool(it.get("is_natal", false)):
			continue
		var reason: String = str(it.get("outbound_reason", ""))
		if reason in EXCLUDED_REASONS:
			continue
		var kind_s: String = str(it.get("kind", ""))
		if kind_s in EXCLUDED_KINDS:
			continue
		if int(it.get("rarity", 1)) >= 3 or int(it.get("tier", 1)) >= 2:
			continue
		var inner: Dictionary = Dictionary(it.get("item", {}))
		if (
			bool(inner.get("bound", false))
			or bool(inner.get("reserved", false))
			or bool(it.get("reserved", false))
			or bool(it.get("armed_combat_belt", false))
			or bool(inner.get("armed_combat_belt", false))
			or bool(inner.get("consigned", false))
			or bool(inner.get("locked", false))
			or bool(inner.get("favorite", false))
			or bool(inner.get("favorited", false))
			or bool(inner.get("unique", false))
			or bool(inner.get("is_phu_bao", false))
			or bool(inner.get("is_breakthrough", false))
			or bool(it.get("is_breakthrough", false))
			or bool(it.get("recipe_needed", false))
			or bool(inner.get("recipe_needed", false))
			or str(inner.get("named", "")) != ""
			or str(inner.get("set_id", "")) != ""
			or str(it.get("set_id", "")) != ""
		):
			continue
		if kind_s == "pill" and (int(inner.get("max_uses", 0)) > 0 or int(it.get("max_uses", 0)) > 0):
			continue
		var iid: String = str(it.get("id", ""))
		var def_id: String = str(
			inner.get("herb_id", inner.get("template", inner.get("template_id", inner.get("def_id", iid))))
		)
		if needed_ids.has(iid) or needed_ids.has(def_id):
			continue
		if kind_s == "herb" and float(inner.get("age", it.get("age", 0.0))) >= 10.0:
			continue
		var unit_p: int = int(it.get("price", 0))
		var qty: int = maxi(1, int(it.get("qty", 1)))
		if unit_p <= 0:
			continue
		if on_cont:
			var max_by_pool: int = int(floor(float(pool_left) / float(unit_p)))
			if max_by_pool <= 0:
				continue
			qty = mini(qty, max_by_pool)
		var offer: int = unit_p * qty
		pool_left -= offer
		items.append({"place_id": place_id, "id": iid, "qty": qty})
		unit_count += qty
		est_lt += offer
	return {"items": items, "stack_count": items.size(), "unit_count": unit_count, "est_lt": est_lt}


func _clear_surplus_sell_queue() -> void:
	_surplus_sell_queue.clear()
	_surplus_prev_sell_count = -1


static func _total_sell_units(v: Dictionary) -> int:
	var total: int = 0
	for raw_it in Array(v.get("sell", [])):
		if raw_it is Dictionary:
			total += maxi(1, int((raw_it as Dictionary).get("qty", 1)))
	return total


func _start_surplus_sell_batch(targets: Array) -> void:
	if locked or targets.is_empty():
		return
	_surplus_sell_queue = targets.duplicate(true)
	_surplus_prev_sell_count = _total_sell_units(view)
	_emit_next_surplus_sell()


func _emit_next_surplus_sell() -> void:
	if _surplus_sell_queue.is_empty() or locked or (is_inside_tree() and not is_visible_in_tree()):
		_clear_surplus_sell_queue()
		return
	var entry: Dictionary = Dictionary(_surplus_sell_queue.pop_front())
	var pid: String = str(entry.get("place_id", ""))
	var iid: String = str(entry.get("id", ""))
	var qty: int = maxi(1, int(entry.get("qty", 1)))
	if iid == "":
		_emit_next_surplus_sell()
		return
	action_requested.emit(
		"sell_bulk",
		[pid, iid, qty, {"confirm_shortfall": false, "confirm_natal": false, "confirmed": true}]
	)


func _advance_surplus_sell_after_view(v: Dictionary) -> void:
	if _surplus_sell_queue.is_empty():
		return
	var cur_units: int = _total_sell_units(v)
	var not_here: bool = not bool(v.get("is_here", true))
	var stale_ro: bool = bool(v.get("stale_read_only", false))
	var look_only: bool = bool(v.get("look_only", false))
	var access_ok: bool = bool(Dictionary(v.get("access", {})).get("ok", true))
	if (
		locked
		or not_here
		or stale_ro
		or look_only
		or not access_ok
		or (is_inside_tree() and not is_visible_in_tree())
		or (_surplus_prev_sell_count >= 0 and cur_units >= _surplus_prev_sell_count)
	):
		_clear_surplus_sell_queue()
		return
	_surplus_prev_sell_count = cur_units
	_emit_next_surplus_sell.call_deferred()


## Embeds a compact scrollable [ItemCardView] dossier inside the Market Buy, Sell, or Pavilion detail pane (FP-22).
func _add_item_card_details(box: Control, it: Dictionary) -> void:
	var card_v: Variant = it.get("card", null)
	var body_col := _UI.vbox(null, 4, "MarketItemCardBody", true)
	var has_content: bool = false
	if card_v is Dictionary and not (card_v as Dictionary).is_empty():
		var cd: Dictionary = card_v as Dictionary
		var cmp: Dictionary = cd.get("compare", {}) if cd.get("compare") is Dictionary else {}
		if not cmp.is_empty():
			body_col.add_child(ItemCardView.build_compare(cmp, 0.0, compact, colourblind, _loc()))
			has_content = true
		ItemCardView.populate_body(body_col, cd, 0.0, compact, false, colourblind, _loc())
		if body_col.get_child_count() > 0:
			has_content = true
		var footer: Control = ItemCardView.build_footer(cd, 0.0, compact, colourblind, _loc())
		if footer != null:
			body_col.add_child(footer)
			has_content = true
	if not has_content:
		var summary_s: String = Loc.en_inline_realms(str(it.get("text", "")).strip_edges(), _loc())
		if summary_s != "":
			_UI.rtxt(
				body_col,
				UiSymbols.auto_decorate_line(summary_s, 14, true, colourblind),
				14,
				Illustrated.INK,
				true,
				"MarketItemSummary",
				true
			)
			has_content = true
		var lore_s: String = ItemCardView.resolve_item_lore(it, _loc())
		if lore_s != "":
			_UI.wlbl(body_col, lore_s, 13, Color("#5B432A"), &"", "MarketItemLore", true)
			has_content = true
	if not has_content:
		body_col.free()
		return
	_UI.rule(box, Color(Illustrated.BRASS_DIM, 0.65), 1.0, "ItemCardDivider")
	var sc := ScrollContainer.new()
	sc.name = "MarketItemCardScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.follow_focus = true
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size = Vector2(0.0, 96.0 if compact else 180.0)
	sc.add_child(body_col)
	box.add_child(sc)
	_UI.add_scroll_fade(sc)
	_UI.sync_scroll_fade(sc)


# --- Tab 5: Hắc Thị Shadow Desk (Ám Quầy) & Disruption Banners (T2-01, T2-07) ----


func _resolve_market_disruptions(v: Dictionary) -> Dictionary:
	var chronic_set: Dictionary = {}
	var chronic_list: Array[String] = []
	var has_chronic: bool = bool(v.get("chronic_shortage", false))
	var sources: Array = [v]
	for sk in ["market_economy", "economy_market"]:
		if v.get(sk) is Dictionary:
			sources.append(v[sk])
	for raw_src in sources:
		var src: Dictionary = raw_src as Dictionary
		if bool(src.get("chronic_shortage", false)):
			has_chronic = true
		for raw_c in Array(src.get("chronic_shortages", [])):
			var cs: String = str(raw_c).strip_edges()
			if cs != "" and not chronic_set.has(cs):
				chronic_set[cs] = true
				chronic_list.append(cs)
				has_chronic = true
		var cdet: Dictionary = Dictionary(src.get("class_details", {}))
		for cid_k in cdet:
			if cdet[cid_k] is Dictionary and bool((cdet[cid_k] as Dictionary).get("chronic_shortage", false)):
				var cs2: String = str(cid_k).strip_edges()
				if cs2 != "" and not chronic_set.has(cs2):
					chronic_set[cs2] = true
					chronic_list.append(cs2)
					has_chronic = true
	for list_k in ["buy", "sell"]:
		for raw_it in Array(v.get(list_k, [])):
			if raw_it is Dictionary and bool((raw_it as Dictionary).get("chronic_shortage", false)):
				has_chronic = true
				var gc: String = str((raw_it as Dictionary).get("good_class", (raw_it as Dictionary).get("class_id", ""))).strip_edges()
				if gc != "" and not chronic_set.has(gc):
					chronic_set[gc] = true
					chronic_list.append(gc)

	var war_links: Array = []
	var war_count: int = 0
	for raw_src in sources:
		var src: Dictionary = raw_src as Dictionary
		var wv: Variant = src.get("war_severed_links", null)
		if wv is Array:
			for raw_w in wv as Array:
				war_links.append(raw_w)
			war_count = maxi(war_count, (wv as Array).size())
		elif wv is int or wv is float:
			war_count = maxi(war_count, int(wv))
		if src.has("war_severed_count"):
			war_count = maxi(war_count, int(src.get("war_severed_count", 0)))
	return {
		"has_chronic": has_chronic,
		"chronic_set": chronic_set,
		"chronic_list": chronic_list,
		"war_severed_links": war_links,
		"war_severed_count": war_count,
	}


func _is_item_chronic_shortage(v: Dictionary, it: Dictionary) -> bool:
	if bool(it.get("chronic_shortage", false)):
		return true
	var gc: String = str(it.get("good_class", it.get("class_id", ""))).strip_edges()
	if gc == "":
		return false
	var dis: Dictionary = _resolve_market_disruptions(v)
	return Dictionary(dis.get("chronic_set", {})).has(gc)


func _build_disruption_banners(ground_col: VBoxContainer, v: Dictionary) -> void:
	var dis: Dictionary = _resolve_market_disruptions(v)
	var has_chronic: bool = bool(dis.get("has_chronic", false))
	var chronic_list: Array = Array(dis.get("chronic_list", []))
	var war_links: Array = Array(dis.get("war_severed_links", []))
	var war_count: int = int(dis.get("war_severed_count", 0))
	if has_chronic:
		var cls_names: PackedStringArray = PackedStringArray()
		for cid in chronic_list:
			cls_names.append(ProvinceWindow.good_name(str(cid), _loc()))
		var ch_txt: String = (
			_t_or(
				"ui.market.chronic_shortage_banner_list",
				"Chronic shortage: {classes} — persistent multi-season deficit elevating local prices.",
				"Thiếu hụt kéo dài: {classes} — nguồn cung hụt liên tiếp nhiều mùa khiến giá địa phương tăng cao.",
				{"classes": ", ".join(cls_names)}
			)
			if not cls_names.is_empty()
			else _t_or(
				"ui.market.chronic_shortage_banner",
				"Chronic shortage active in this market — persistent multi-season deficit elevating prices.",
				"Thiếu hụt kéo dài đang diễn ra tại chợ này — giá vật phẩm chịu áp lực tăng cao."
			)
		)
		var ch_panel := _UI.panel(
			ground_col, Illustrated.box(Color("#EFE2BE"), AMBER_PAPER, 1, 6.0, 3), "ChronicShortageBanner"
		)
		_UI.ctl(
			ch_panel,
			{
				"fm": Control.FOCUS_ALL,
				"mf": Control.MOUSE_FILTER_STOP,
				"a11y": ch_txt,
				"tip": {
					"id": "market_chronic_shortage",
					"title": _t_or("ui.market.chronic_shortage_badge", "Chronic shortage", "Thiếu hụt kéo dài"),
					"summary": ch_txt,
				},
			}
		)
		var ch_lbl := _UI.wlbl(ch_panel, ch_txt, 16, AMBER_PAPER, &"", "ChronicShortageLabel")
		ch_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if war_count > 0:
		var partners: PackedStringArray = PackedStringArray()
		for raw_w in war_links:
			if raw_w is Dictionary:
				var wd: Dictionary = raw_w as Dictionary
				var pn: String = str(wd.get("other_region_name", wd.get("other_market_id", ""))).strip_edges()
				if pn != "" and not partners.has(pn):
					partners.append(pn)
			elif raw_w is String and str(raw_w).strip_edges() != "":
				var ps: String = str(raw_w).strip_edges()
				if not partners.has(ps):
					partners.append(ps)
		var w_txt: String = (
			_t_or(
				"ui.market.war_severed_banner_list",
				"War-severed trade links ({n}): {partners} — cross-border caravans halted by active war.",
				"Tuyến thương mại bị cắt do chiến tranh ({n}): {partners} — thương đoàn xuyên vùng bị đình trệ.",
				{"n": war_count, "partners": ", ".join(partners)}
			)
			if not partners.is_empty()
			else _t_or(
				"ui.market.war_severed_banner",
				"War-severed trade links ({n}) — cross-border supply routes cut by active war.",
				"Tuyến thương mại bị cắt do chiến tranh ({n}) — đường tiếp tế xuyên vùng bị gián đoạn.",
				{"n": war_count}
			)
		)
		var w_panel := _UI.panel(
			ground_col, Illustrated.box(Color("#F0DED6"), Illustrated.CINNABAR, 1, 6.0, 3), "WarSeveredLinksBanner"
		)
		_UI.ctl(
			w_panel,
			{
				"fm": Control.FOCUS_ALL,
				"mf": Control.MOUSE_FILTER_STOP,
				"a11y": w_txt,
				"tip": {
					"id": "market_war_severed",
					"title": _t_or("ui.market.war_severed_title", "War-Severed Trade Links", "Tuyến thương mại bị cắt"),
					"summary": w_txt,
				},
			}
		)
		var w_lbl := _UI.wlbl(w_panel, w_txt, 16, Illustrated.CINNABAR, &"", "WarSeveredLinksLabel")
		w_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _humanize_contraband_tag(tag: String) -> String:
	var clean: String = tag.strip_edges()
	if clean == "":
		return ""
	return _t_or(
		"ui.market.shadow_tag." + clean,
		clean.replace("_", " ").capitalize(),
		clean.replace("_", " ").capitalize()
	)


func _build_shadow_desk_tab(
	v: Dictionary, body_col: VBoxContainer, side_col: VBoxContainer, stale_ro: bool
) -> void:
	var sd: Dictionary = Dictionary(v.get("shadow_desk", {}))
	var sd_access_ok: bool = bool(sd.get("access_ok", sd.get("ok", true)))
	var hub_name: String = str(sd.get("hub_name", _t_or("ui.market.shadow_desk_default_hub", "Hắc Thị Shadow Desk", "Ám Quầy Hắc Thị")))
	var hub_lore: String = str(sd.get("hub_lore", "")).strip_edges()
	var open_cond: String = str(sd.get("opening_condition", "")).strip_edges()
	var markup_m: float = float(sd.get("markup_mult", 1.35))
	var fence_m: float = float(sd.get("fence_buyback_mult", 0.72))
	var scandal_pct: int = roundi(float(sd.get("scandal_risk", 0.15)) * 100.0)
	var heat_i: int = int(sd.get("player_thien_xu_heat", 0))
	var emb_bypass: bool = bool(sd.get("embargo_bypassed", false))
	var c_tags: Array = Array(sd.get("contraband_tags", []))
	var lots: Array = Array(sd.get("showcase_lots", []))
	var fences: Array = Array(sd.get("fence_candidates", []))
	body_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Shadow Desk Header & Lore Inset
	var hdr_in: VBoxContainer = Illustrated.inset(body_col, hub_name, true, "elem_am")
	hdr_in.get_parent().name = "ShadowDeskHeader"
	hdr_in.add_theme_constant_override(&"separation", 4)
	if hub_lore != "":
		var lore_l := _UI.wlbl(hdr_in, hub_lore, 16, Illustrated.INK, &"", "ShadowDeskLore", true)
		lore_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if open_cond != "":
		_UI.wlbl(hdr_in, open_cond, 16, AMBER_PAPER, &"", "ShadowDeskOpeningCond", true)
	var pill_flow := _UI.hflow(hdr_in, 6, 4, "ShadowDeskTelemetryPills")
	pill_flow.add_child(
		_UI.pill(
			_t_or("ui.market.shadow_markup_pill", "Markup ×{mult}", "Giá chợ đen ×{mult}", {"mult": "%.2f" % markup_m}),
			ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 16, 6.0, 1.0, &"", "ShadowMarkupPill"
		)
	)
	pill_flow.add_child(
		_UI.pill(
			_t_or("ui.market.shadow_fence_pill", "Fence ×{mult}", "Tẩy đồ ×{mult}", {"mult": "%.2f" % fence_m}),
			ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 16, 6.0, 1.0, &"", "ShadowFenceRatePill"
		)
	)
	pill_flow.add_child(
		_UI.pill(
			_t_or("ui.market.shadow_scandal_pill", "Scandal Risk {pct}%", "Nguy cơ tai tiếng {pct}%", {"pct": scandal_pct}),
			Color("#4A1215"), Color("#E56B6F"), Color("#FFF0E5"), 16, 6.0, 1.0, &"", "ShadowScandalPill"
		)
	)
	pill_flow.add_child(
		_UI.pill(
			_t_or("ui.market.shadow_heat_pill", "Thiên Xu Heat: {heat}", "Truy nã Thiên Xu: {heat}", {"heat": heat_i}),
			Color("#3A240E") if heat_i > 0 else ROSEWOOD_BG,
			Color("#E8C166") if heat_i > 0 else Illustrated.BRASS_DIM,
			Color("#FFF0C4") if heat_i > 0 else Illustrated.BONE,
			16, 6.0, 1.0, &"", "ShadowHeatPill"
		)
	)
	if emb_bypass:
		pill_flow.add_child(
			_UI.pill(
				_t_or("ui.market.shadow_embargo_bypass", "Embargo Bypassed", "Vượt Lệnh Cấm Vận"),
				Color("#173623") if not colourblind else Color("#122B42"),
				Color("#55C280") if not colourblind else Color("#5AB4E8"),
				Color("#DCFAEA") if not colourblind else Color("#E2F4FF"),
				16, 6.0, 1.0, &"", "ShadowEmbargoBypassPill"
			)
		)
	if not c_tags.is_empty():
		var tags_flow := _UI.hflow(hdr_in, 6, 3, "ShadowContrabandTagsRow")
		for raw_t in c_tags:
			var ts: String = str(raw_t).strip_edges()
			if ts == "":
				continue
			tags_flow.add_child(
				_UI.pill(
					_humanize_contraband_tag(ts),
					Color("#2E1D38"), Color("#C9A25A"), Color("#F5E6FF"), 16, 6.0, 1.0, &"", "ShadowTag_" + ts
				)
			)

	var picked: Dictionary = {}
	var picked_mode: String = ""

	# Illicit Showcase Lots section
	var sc_sec: VBoxContainer = section_in(
		body_col,
		"shadow_showcase",
		_t_or("ui.market.shadow_showcase_heading", "Illicit Showcase Lots ({n})", "Bảo Vật Chợ Đen ({n})", {"n": lots.size()}),
		true,
		"elem_am"
	)
	sc_sec.name = "ShadowShowcaseSection"
	sc_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if lots.is_empty():
		_UI.wlbl(
			sc_sec,
			_t_or("ui.market.shadow_no_lots", "No illicit lots on offer at this shadow desk this season.", "Mùa này Ám Quầy chưa bày bán bảo vật cấm nào."),
			16, Illustrated.INK, &"", "ShadowShowcaseEmpty", true
		)
	else:
		for raw_l in lots:
			if not (raw_l is Dictionary):
				continue
			var ld: Dictionary = raw_l as Dictionary
			var lid: String = str(ld.get("lot_id", ld.get("id", "")))
			var row_it: Dictionary = ld.duplicate(false)
			row_it["id"] = lid
			var badges: Array[String] = []
			var ctag: String = str(ld.get("contraband_tag", "")).strip_edges()
			if ctag != "":
				badges.append(_humanize_contraband_tag(ctag))
			var l_sc_pct: int = roundi(float(ld.get("scandal_risk", sd.get("scandal_risk", 0.15))) * 100.0)
			badges.append(_t_or("ui.market.shadow_lot_scandal_badge", "Scandal {pct}%", "Tai tiếng {pct}%", {"pct": l_sc_pct}))
			if bool(ld.get("already_learned", false)):
				badges.append(_t("ui.market.already_learned"))
			var owned_n: int = int(ld.get("owned_qty", 0))
			if owned_n > 0:
				badges.append(_t("ui.market.owned_n", {"p0": owned_n}))
			var btn: Button = _build_item_list_row(sc_sec, row_it, "shadow_buy", int(ld.get("price", 0)), badges, true)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == lid and _selected_bucket == "shadow_buy":
				picked = ld
				picked_mode = "shadow_buy"

	# Fenceable Player Gear section
	var fn_sec: VBoxContainer = section_in(
		body_col,
		"shadow_fence",
		_t_or("ui.market.shadow_fence_heading", "Fence Gear — No Questions Asked ({n})", "Tẩy Đồ Chợ Đen ({n})", {"n": fences.size()}),
		true,
		"lt"
	)
	fn_sec.name = "ShadowFenceSection"
	fn_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if fences.is_empty():
		_UI.wlbl(
			fn_sec,
			_t_or("ui.market.shadow_no_fence", "You carry no gear eligible to fence at this shadow desk.", "Bạn không mang theo vật phẩm nào có thể tẩy tại Ám Quầy."),
			16, Illustrated.INK, &"", "ShadowFenceEmpty", true
		)
	else:
		for raw_f in fences:
			if not (raw_f is Dictionary):
				continue
			var fd: Dictionary = raw_f as Dictionary
			var fid: String = str(fd.get("id", ""))
			var badges: Array[String] = []
			if bool(fd.get("is_forbidden", false)):
				badges.append(_t("ui.market.forbidden"))
			if bool(fd.get("is_natal", false)):
				badges.append(_t("ui.barter.natal"))
			if bool(fd.get("is_capped", false)):
				badges.append(_t("ui.market.capped"))
			if bool(fd.get("is_provenance_capped", false)):
				badges.append("0.55×")
			if bool(fd.get("will_split", false)):
				badges.append(_t("ui.market.qty_1_split"))
			var f_offer: int = int(fd.get("capped_offer", fd.get("offer_raw", 0)))
			var btn: Button = _build_item_list_row(fn_sec, fd, "shadow_fence", f_offer, badges, false)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == fid and _selected_bucket == "shadow_fence":
				picked = fd
				picked_mode = "shadow_fence"

	_build_shadow_selected_pane(v, sd, side_col, picked, picked_mode, stale_ro, sd_access_ok)


func _build_shadow_selected_pane(
	v: Dictionary,
	sd: Dictionary,
	side_col: VBoxContainer,
	it: Dictionary,
	mode: String,
	stale_ro: bool,
	sd_access_ok: bool
) -> void:
	var title: String = (
		_t_or("ui.market.shadow_selected_lot", "Selected Illicit Lot", "Bảo vật chợ đen đang chọn")
		if mode == "shadow_buy"
		else (
			_t_or("ui.market.shadow_selected_fence", "Selected Fence Offer", "Báo giá tẩy đồ đang chọn")
			if mode == "shadow_fence"
			else _t("ui.focus.selected")
		)
	)
	var box: VBoxContainer = Illustrated.inset(side_col, title, true, "elem_am" if mode == "shadow_buy" else "lt")
	box.name = "SelectedPane"
	_tighten_selected_inset(box)
	if it.is_empty():
		box.add_child(
			_paper_label(
				_t_or("ui.market.shadow_select_prompt", "Select an illicit lot to buy or an item from your pack to fence.", "Chọn một bảo vật chợ đen để mua hoặc vật phẩm của bạn để tẩy."),
				16, Illustrated.INK
			)
		)
		return
	var v_app: int = int(it.get("v_appraised", 0))
	var heat_i: int = int(sd.get("player_thien_xu_heat", 0))
	var scandal_pct: int = roundi(float(it.get("scandal_risk", sd.get("scandal_risk", 0.15))) * 100.0)
	_add_selected_item_header(box, it, int(it.get("qty", 1)), int(it.get("weight_unit", 0)))
	_add_lt_line(box, _t("ui.market.appraisal_v", {"p0": HudReadouts.format_stones(v_app, _stone_fmt)}), 16, Illustrated.INK)
	box.add_child(
		_paper_label(
			_t_or(
				"ui.market.shadow_scandal_heat_line",
				"Scandal Risk: {pct}% · Thiên Xu Heat: {heat}",
				"Nguy cơ tai tiếng: {pct}% · Truy nã Thiên Xu: {heat}",
				{"pct": scandal_pct, "heat": heat_i}
			),
			16,
			AMBER_PAPER
		)
	)

	if mode == "shadow_buy":
		var lot_id: String = str(it.get("lot_id", it.get("id", "")))
		var price: int = int(it.get("price", 0))
		var m_mult: float = float(it.get("markup_mult", sd.get("markup_mult", 1.35)))
		_add_lt_line(
			box,
			_t_or(
				"ui.market.shadow_buy_price_line",
				"Illicit Price (×{mult}): {price}",
				"Giá chợ đen (×{mult}): {price}",
				{"mult": "%.2f" % m_mult, "price": HudReadouts.format_stones(price, _stone_fmt)}
			),
			16, Illustrated.INK
		)
		var purse: int = int(sd.get("player_stones", v.get("player_stones", 0)))
		var can_aff: bool = bool(it.get("can_afford", purse >= price))
		var fits_c: bool = bool(it.get("fits_cargo", true))
		var cw_s: int = int(sd.get("cargo_weight", v.get("cargo_weight", 0)))
		var ccap_s: int = maxi(1, int(sd.get("cargo_capacity", v.get("cargo_capacity", 30))))
		var wt_s: int = maxi(0, int(it.get("weight_unit", 0)))
		var cargo_short_s: int = maxi(1, (cw_s + wt_s) - ccap_s)
		var why: String = ""
		if stale_ro:
			why = _t("ui.market.not_at_this_settlement_read_only")
		elif not sd_access_ok:
			why = str(sd.get("message", _t("ui.market.market_access_restricted")))
		elif locked:
			why = _t("ui.window.locked_event_waits")
		elif not can_aff:
			why = _t("ui.market.need_more", {"p0": HudReadouts.format_stones(maxi(1, price - purse), _stone_fmt)})
		elif not fits_c:
			why = _t("ui.market.cargo_full_free_wt_first", {"p0": cargo_short_s})
		var b: Button = _make_action_btn(
			_t_or(
				"ui.market.buy_shadow_lot_btn",
				"Buy Illicit Lot ({price})",
				"Mua Bảo Vật Cấm ({price})",
				{"price": HudReadouts.format_stones(price, _stone_fmt)}
			),
			"BuyShadowLotBtn",
			box,
			why,
			true
		)
		_set_btn_icon(b, "lt", 15)
		b.pressed.connect(func(): action_requested.emit("buy_shadow_lot", [lot_id]))
		_side_first_btn = b
		_add_inline_refusal_note(box, why, not fits_c and not stale_ro and not locked and sd_access_ok)
		_add_item_card_details(box, it)
		return

	# Fence mode
	var fid: String = str(it.get("id", ""))
	var f_mult: float = float(it.get("fence_buyback_mult", sd.get("fence_buyback_mult", 0.72)))
	var offer_raw: int = int(it.get("offer_raw", 0))
	var capped_offer: int = int(it.get("capped_offer", offer_raw))
	var is_capped: bool = bool(it.get("is_capped", false))
	var shortfall: int = int(it.get("shortfall", maxi(0, offer_raw - capped_offer)))
	_add_lt_line(
		box,
		_t_or(
			"ui.market.shadow_fence_offer_line",
			"Fence Payout (×{mult}): {offer}",
			"Tiền tẩy đồ (×{mult}): {offer}",
			{"mult": "%.2f" % f_mult, "offer": HudReadouts.format_stones(capped_offer, _stone_fmt)}
		),
		16,
		AMBER_PAPER if (is_capped and shortfall > 0) else Illustrated.INK
	)
	if is_capped and shortfall > 0:
		_add_lt_line(
			box,
			_t(
				"ui.market.payout_s_shortfall_s",
				{
					"p0": HudReadouts.format_stones(capped_offer, _stone_fmt),
					"p1": HudReadouts.format_stones(shortfall, _stone_fmt)
				}
			),
			16,
			AMBER_PAPER
		)
	var why_f: String = ""
	if stale_ro:
		why_f = _t("ui.market.not_at_this_settlement_read_only")
	elif not sd_access_ok:
		why_f = str(sd.get("message", _t("ui.market.market_access_restricted")))
	elif locked:
		why_f = _t("ui.window.locked_event_waits")
	elif not bool(it.get("ok", true)):
		why_f = str(it.get("message", it.get("reason", _t("ui.market.cannot_pawn_this_item"))))
	var triggers: Array[String] = []
	if bool(it.get("is_natal", false)):
		triggers.append(_t_or("ui.market.shadow_fence_natal_warn", "Fencing this item breaks its Natal bond.", "Tẩy vật phẩm này sẽ phá vỡ liên kết Bản Mệnh."))
	if is_capped and shortfall > 0:
		triggers.append(
			_t(
				"ui.market.pool_cap_pay_s_of_s_forfeit_s",
				{
					"p0": HudReadouts.format_stones(capped_offer, _stone_fmt),
					"p1": HudReadouts.format_stones(offer_raw, _stone_fmt),
					"p2": HudReadouts.format_stones(shortfall, _stone_fmt)
				}
			)
		)
	if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "FenceShadowItemBtn":
		_render_confirm_in_place(box)
	else:
		var fb: Button = _make_action_btn(
			_t_or(
				"ui.market.fence_shadow_item_btn",
				"Fence Item ({offer})",
				"Tẩy Vật Phẩm ({offer})",
				{"offer": HudReadouts.format_stones(capped_offer, _stone_fmt)}
			),
			"FenceShadowItemBtn",
			box,
			why_f,
			true
		)
		_set_btn_icon(fb, "lt", 15)
		if triggers.is_empty():
			fb.pressed.connect(func(): action_requested.emit("fence_shadow_item", [fid]))
		else:
			fb.pressed.connect(
				_arm_confirm.bind(
					"fence_shadow_item",
					[fid, {"confirm_natal": true, "confirm_shortfall": true, "confirmed": true}],
					triggers,
					_t_or("ui.market.confirm_fence", "Confirm Fence", "Xác nhận tẩy đồ"),
					"FenceShadowItemBtn"
				)
			)
		_side_first_btn = fb
		_add_inline_refusal_note(box, why_f, false)
	_add_item_card_details(box, it)


# --- Tab 4: Auctions (Đấu Giá Hội) ----------------------------------------------


func _build_auctions_tab(
	v: Dictionary, body_col: VBoxContainer, side_col: VBoxContainer, stale_ro: bool, access_ok: bool
) -> void:
	var aucs: Array = Array(v.get("auctions", []))
	var local_auc: Dictionary = aucs[0] as Dictionary if (not aucs.is_empty() and aucs[0] is Dictionary) else {}
	var auc_detail: Dictionary = Dictionary(v.get("auction_detail", {}))
	if auc_detail.is_empty() and not local_auc.is_empty():
		auc_detail = local_auc

	# Local Auction Card
	var lsec: VBoxContainer = section_in(
		body_col, "auction_local", _t("ui.market.periodic_auction_au_gia_hoi"), true, "badge_star_dao"
	)
	if local_auc.is_empty():
		lsec.add_child(_paper_label(_t("ui.market.no_local_auction_scheduled_within_4_seasons"), 16, Illustrated.INK))
	else:
		var aid: String = str(local_auc.get("id", ""))
		var ast: String = str(local_auc.get("status", "announced"))
		var s_rem: int = int(local_auc.get("seasons_until_fire", 0))
		var lot_cnt: int = int(local_auc.get("lot_count", Array(auc_detail.get("lots", [])).size()))
		if ast == "open":
			lsec.add_child(
				_paper_label(_t("ui.market.status_open_season_t_lots", {"p0": lot_cnt}), 16, Illustrated.INK)
			)
			_UI.wlbl(
				lsec,
				_t("ui.market.warning_ending_season_t_before_concluding_wi"),
				16,
				AMBER_PAPER,
				&"",
				"EndOfTWarning"
			)
			var a_why: String = ""
			if stale_ro:
				a_why = _t("ui.market.not_at_this_settlement_read_only")
			elif not access_ok:
				a_why = str(Dictionary(v.get("access", {})).get("message", _t("ui.market.market_access_restricted")))
			elif locked:
				a_why = _t("ui.window.locked_event_waits")
			var abtn: Button = _make_action_btn(
				_t("ui.market.attend_auction_0_seasons_full_screen"), "AttendAuctionBtn", lsec, a_why, true
			)
			abtn.pressed.connect(func(): action_requested.emit("auction_enter", [aid]))
			_attend_btn = abtn
		else:
			lsec.add_child(
				_paper_label(
					_t(
						"ui.market.status_announced_fires_in_season_s_t_lots", {"p0": s_rem, "p1": s_rem, "p2": lot_cnt}
					),
					16,
					Illustrated.INK
				)
			)
			lsec.add_child(
				_paper_label(
					_t(
						"ui.market.consignment_open_through_t1_max_player_lots",
						{"p0": int(auc_detail.get("consign_max_lots", 2))}
					),
					16,
					Illustrated.GILT
				)
			)

		# Catalog Preview
		var lots: Array = Array(auc_detail.get("lots", []))
		if not lots.is_empty():
			var csec: VBoxContainer = section_in(
				body_col, "auction_catalog", _t("ui.market.catalog_preview_lots", {"p0": lots.size()}), true, "item:cong_phap_kim"
			)
			for i in lots.size():
				var lot: Dictionary = lots[i] as Dictionary
				var lrow := _UI.hbox(csec, 8)
				var linfo := _UI.vbox(lrow, 2, "", true)
				var is_yours: bool = bool(lot.get("is_player_consignor", false))
				var src_s: String = (
					_t("ui.market.yours")
					if is_yours
					else (_t("ui.market.house") if str(lot.get("source", "")) == "house" else _t("ui.barter.npc"))
				)
				var ltext: String = _t(
					"ui.market.lot_d_s_s_res_s",
					{
						"p0": i + 1,
						"p1": src_s,
						"p2": str(lot.get("name", lot.get("item_id", ""))),
						"p3": HudReadouts.format_stones(float(lot.get("reserve", 0)), _stone_fmt)
					}
				)
				var llbl := _paper_label(ltext, 16, _rarity_colour(int(lot.get("rarity", 1)), "paper"))
				_UI.ctl(
					llbl, {"sfh": Control.SIZE_EXPAND_FILL, "fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP}
				)
				var lot_lines: Array[String] = [
					_t(
						"ui.market.appraisal_v",
						{"p0": HudReadouts.format_stones(float(lot.get("v_appraised", 0)), _stone_fmt)}
					),
					_t(
						"ui.auction.opening_reserve",
						{"p0": HudReadouts.format_stones(float(lot.get("reserve", 0)), _stone_fmt)}
					)
				]
				if str(lot.get("kind", "")) == "cong_phap":
					lot_lines.append(_t_dyn(MANUAL_RESALE_WARN))
				if is_yours:
					lot_lines.append(
						_t(
							"ui.market.escrow_locked_2_deposit",
							{
								"p0":
								HudReadouts.format_stones(
									float(lot.get("reserved_listing_fee", lot.get("listing_fee", 0))), _stone_fmt
								)
							}
						)
					)
				var lot_tip := {
					"id": "auc_lot_" + str(lot.get("lot_id", i)),
					"title": str(lot.get("name", "")),
					"fact":
					"[%s] · %s" % [src_s, HudReadouts.format_stones(float(lot.get("reserve", 0)), _stone_fmt)],
					"lines": lot_lines
				}
				var lot_lore: String = ItemCardView.resolve_item_lore(lot, _loc())
				if lot_lore != "":
					lot_tip["lore"] = lot_lore
				TooltipLayer.set_tip(llbl, lot_tip)
				linfo.add_child(llbl)
				var lot_learned: bool = bool(lot.get("already_learned", false))
				var lot_owned: int = int(lot.get("owned_qty", 0))
				if lot_learned or lot_owned > 0:
					var badge_flow := _UI.hflow(linfo, 6, 2, "AuctionLotBadges_" + str(lot.get("lot_id", i)))
					badge_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					if lot_learned:
						badge_flow.add_child(_make_learned_pill(_t("ui.market.already_learned")))
					if lot_owned > 0:
						badge_flow.add_child(_make_status_pill(_t("ui.market.owned_n", {"p0": lot_owned})))
				if is_yours and ast == "announced":
					var c_why: String = (
						_t("ui.market.not_at_this_settlement")
						if stale_ro
						else (_t("ui.window.locked_event_waits") if locked else "")
					)
					var liid: String = str(lot.get("item_id", ""))
					var cbtn: Button = _make_action_btn(
						_t("ui.dao_do.cancel"), "CancelConsign_" + liid, lrow, c_why, false
					)
					cbtn.pressed.connect(func(): action_requested.emit("cancel_auction_consignment", [aid, liid]))

	# Continental / Regional Auction Calendar with arrival ETA & Watch Auction toggles
	var cont_auc: Dictionary = Dictionary(v.get("continental_auctions", {}))
	var cont_list: Array = Array(cont_auc.get("auctions", []))
	if not cont_list.is_empty():
		var ccal_sec: VBoxContainer = section_in(
			body_col,
			"continental_auction_calendar",
			_t_or(
				"ui.market.continental_auctions_heading",
				"Continental Auctions ({open} Open · {ann} Announced)",
				"Đấu giá toàn đại lục ({open} đang mở · {ann} sắp mở)",
				{"open": int(cont_auc.get("open_count", 0)), "ann": int(cont_auc.get("announced_count", 0))}
			),
			true,
			"season_summer"
		)
		ccal_sec.name = "MarketContinentalAuctionsSection"
		for raw_ca in cont_list:
			if not (raw_ca is Dictionary):
				continue
			var ca: Dictionary = raw_ca as Dictionary
			var ca_id: String = str(ca.get("id", ""))
			var ca_venue: String = str(ca.get("venue", ca.get("place_name", ca_id)))
			var ca_st: String = str(ca.get("status", "announced"))
			var ca_until: int = int(ca.get("seasons_until_open", ca.get("seasons_until_fire", 0)))
			var ca_arr: int = int(ca.get("arrival_seasons", -1))
			var ca_reach: bool = bool(ca.get("travel_reachable", ca_arr >= 0))
			var ca_in_time: bool = bool(ca.get("can_arrive_in_time", false))
			var ca_here: bool = bool(ca.get("is_here", false))
			var ca_watched: bool = bool(ca.get("watched", false))
			var ca_tag: String = (
				_t("ui.market.open_2")
				if ca_st == "open"
				else ("T-%d" % ca_until)
			)
			var eta_tag: String = ""
			var eta_col: Color = AMBER_PAPER
			if ca_here:
				eta_tag = _t_or("ui.economy.auctions.eta_here", "At venue (0s)", "Tại điểm đấu giá (0 mùa)")
				eta_col = RosewoodTheme.semantic_good_paper()
			elif not ca_reach or ca_arr < 0:
				eta_tag = _t_or("ui.economy.auctions.eta_unreachable", "Unreachable", "Không thể di chuyển tới")
				eta_col = Illustrated.CINNABAR
			elif ca_in_time:
				eta_tag = _t_or("ui.economy.auctions.eta_can_arrive", "Arrival: {p0}s (In time)", "Di chuyển: {p0} mùa (Kịp giờ)", {"p0": ca_arr})
				eta_col = RosewoodTheme.semantic_good_paper()
			else:
				eta_tag = _t_or("ui.economy.auctions.eta_too_far", "Arrival: {p0}s (Too late)", "Di chuyển: {p0} mùa (Không kịp)", {"p0": ca_arr})
				eta_col = AMBER_PAPER
			var carow := _UI.hbox(ccal_sec, 6, "MarketContAuction_" + ca_id)
			var clbl := _paper_label(
				"%s — %s · %s (%d lots)" % [ca_venue, ca_tag, eta_tag, int(ca.get("lot_count", 0))],
				15 if compact else 16,
				eta_col
			)
			clbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			carow.add_child(clbl)
			var wbtn := _UI.btn(
				carow,
				_t_or("ui.economy.auctions.watching_btn", "Watching Auction", "Đang theo dõi") if ca_watched else _t_or("ui.economy.auctions.watch_btn", "Watch Auction", "Theo dõi đấu giá"),
				func(): action_requested.emit("watch_auction", [ca_id, not ca_watched]),
				"MarketWatchAuction_" + ca_id,
				&"",
				Vector2(0, 32),
				null,
				locked or ca_id == "",
				14
			)
			_UI.style_active_tab(wbtn, ca_watched, true)
	else:
		# Regional Calendar fallback
		var cal: Array = Array(v.get("regional_auctions", []))
		var rsec: VBoxContainer = section_in(
			body_col, "auction_calendar", _t("ui.market.regional_auction_calendar_next_4_seasons"), true, "season_summer"
		)
		if cal.is_empty():
			rsec.add_child(_paper_label(_t("ui.market.no_other_regional_auctions_announced_within"), 16, Illustrated.GILT))
		else:
			for raw_c in cal:
				if raw_c is Dictionary:
					var cd: Dictionary = raw_c as Dictionary
					var tag_t: String = (
						_t("ui.market.open_2")
						if str(cd.get("status", "")) == "open"
						else "T−%d" % int(cd.get("seasons_until_fire", 0))
					)
					rsec.add_child(
						_paper_label(
							"• %s — %s (%d lots)" % [str(cd.get("place_name", "")), tag_t, int(cd.get("lot_count", 0))],
							16,
							Illustrated.INK
						)
					)

	# M6 Consign Lot Pane
	_build_consign_pane(v, side_col, local_auc, auc_detail, stale_ro, access_ok)


func _build_consign_pane(
	v: Dictionary,
	side_col: VBoxContainer,
	local_auc: Dictionary,
	auc_detail: Dictionary,
	stale_ro: bool,
	access_ok: bool
) -> void:
	var c_used: int = int(auc_detail.get("consign_count", 0))
	var c_max: int = maxi(1, int(auc_detail.get("consign_max_lots", 2)))
	var box: VBoxContainer = Illustrated.inset(
		side_col, _t("ui.market.consign_lot_used", {"p0": c_used, "p1": c_max}), true, "badge_star_dao"
	)
	box.name = "ConsignPane"
	_tighten_selected_inset(box)
	if local_auc.is_empty():
		box.add_child(_paper_label(_t("ui.market.no_local_auction_accepting_consignments_here"), 16, Illustrated.INK))
		return
	var aid: String = str(local_auc.get("id", ""))
	var ast: String = str(local_auc.get("status", "announced"))
	if ast != "announced":
		box.add_child(_paper_label(_t("ui.market.consignment_closed_cutoff_t1_auction_is_now"), 16, AMBER_PAPER))
		return
	var cands: Array = Array(Dictionary(v.get("pavilion", {})).get("pawn_candidates", []))
	if cands.is_empty():
		box.add_child(_paper_label(_t("ui.market.no_eligible_tier_2_treasures_in_inventory_to"), 16, Illustrated.INK))
		return
	var picked: Dictionary = {}
	for raw_p in cands:
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			var pid: String = str(pd.get("id", ""))
			var is_sel: bool = _selected_bucket == "consign" and _selected_id == pid
			if is_sel:
				picked = pd
			var rb := _UI.btn(
				box,
				(
					"%s (%s)"
					% [str(pd.get("name", pid)), HudReadouts.format_stones(float(pd.get("v_appraised", 0)), _stone_fmt)]
				),
				select_item.bind(pid, "consign"),
				"ConsignCand_" + pid,
				&"",
				Vector2(0, 32),
				null,
				false,
				16
			)
			rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_style_wood_button(rb, is_sel)
	if picked.is_empty():
		picked = cands[0] as Dictionary
		_selected_id = str(picked.get("id", ""))
		_selected_bucket = "consign"
	var iid: String = str(picked.get("id", ""))
	var inner: Dictionary = Dictionary(picked.get("item", {}))
	var v_app: int = maxi(1, int(picked.get("v_appraised", 1)))
	var deposit: int = maxi(1, int(floor(float(v_app) * 0.02)))
	var max_res: int = maxi(deposit, int(floor(float(v_app) * 10.0)))
	if _reserve_amt < deposit or _reserve_amt > max_res:
		_reserve_amt = clampi(int(round(float(v_app) * 0.85)), deposit, max_res)
	_add_lt_line(box, _t("ui.market.appraisal_v", {"p0": HudReadouts.format_stones(v_app, _stone_fmt)}), 16, Illustrated.INK)
	if int(picked.get("qty", 1)) > 1:
		box.add_child(_paper_label(_t("ui.market.stack_split_consigns_qty_1_unit"), 16, Illustrated.GILT))
	var res_row := _UI.hbox(box, 6)
	res_row.add_child(_paper_label(_t("ui.auction.reserve"), 16, Illustrated.INK))
	var sp := SpinBox.new()
	sp.name = "ReserveSpinBox"
	sp.min_value = deposit
	sp.max_value = max_res
	sp.step = maxi(1, int(floor(float(v_app) * 0.05)))
	sp.value = _reserve_amt
	_UI.ctl(
		sp, {"min": Vector2(120, 32), "sfh": Control.SIZE_EXPAND_FILL, "a11y": _t("ui.market.auction_reserve_price")}
	)
	sp.value_changed.connect(_on_reserve_changed)
	res_row.add_child(sp)
	_reserve_spin = sp
	var cap_ratio: float = effective_npc_cap_ratio(inner)
	var cap_limit: int = int(floor(cap_ratio * float(v_app)))
	var over_cap: bool = _reserve_amt > cap_limit
	var warn_cap := _UI.wlbl(
		box,
		_t(
			"ui.market.above_maximum_npc_bidding_cap_likely_unsold",
			{"p0": HudReadouts.format_stones(cap_limit, _stone_fmt)}
		),
		16,
		AMBER_PAPER,
		&"",
		"OverCapReserveWarning"
	)
	warn_cap.visible = over_cap
	_UI.wlbl(
		box,
		_t(
			"ui.market.deposit_2_2_deposit_now_credited_to_10_fee_i",
			{"p0": HudReadouts.format_stones(deposit, _stone_fmt)}
		),
		16,
		Illustrated.GILT,
		&"",
		"AuctionDepositTerms"
	)
	var purse: int = int(v.get("player_stones", 0))
	var why: String = ""
	if stale_ro:
		why = _t("ui.market.not_at_this_settlement_read_only")
	elif not access_ok:
		why = str(Dictionary(v.get("access", {})).get("message", _t("ui.market.market_access_restricted")))
	elif locked:
		why = _t("ui.window.locked_event_waits")
	elif c_used >= c_max:
		why = _t("ui.market.consignment_limit_reached", {"p0": c_used, "p1": c_max})
	elif deposit > purse:
		why = _t("ui.market.need_for_2_deposit", {"p0": HudReadouts.format_stones(deposit, _stone_fmt)})
	elif bool(inner.get("bound", false)):
		why = _t("ui.market.bound_cannot_be_consigned")
	elif bool(inner.get("reserved", false)):
		why = _t("ui.market.reserved_for_active_crafting")

	# Trigger #5 (Auction consignment 2% deposit), merged with #1 (Natal) and #6 (Outside-territory Chân Truyền -40 F16)
	var triggers: Array[String] = [
		_t(
			"ui.market.escrows_2_deposit_until_fire_season_t_credit",
			{"p0": HudReadouts.format_stones(deposit, _stone_fmt)}
		)
	]
	if over_cap:
		triggers.append(
			_t(
				"ui.market.reserve_s_exceeds_max_npc_cap_s_high_risk_of",
				{
					"p0": HudReadouts.format_stones(_reserve_amt, _stone_fmt),
					"p1": HudReadouts.format_stones(cap_limit, _stone_fmt)
				}
			)
		)
	if bool(picked.get("is_natal", false)) or Array(picked.get("warnings", [])).has("natal"):
		triggers.append(_t("ui.market.breaks_natal_bond_immediately_at_consignment"))
	if bool(picked.get("is_forbidden_outside", false)):
		triggers.append(_t("ui.market.sect_forbidden_legacy_arms_40_standing_2"))
	var cflags := {"confirm_natal": true, "confirm_forbidden": true, "confirmed": true}
	if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "ConsignCommitBtn":
		_render_confirm_in_place(box)
	else:
		var b: Button = _make_action_btn(
			_t("ui.market.consign_lot_deposit", {"p0": HudReadouts.format_stones(deposit, _stone_fmt)}),
			"ConsignCommitBtn",
			box,
			why,
			true
		)
		_set_btn_icon(b, "lt", 15)
		b.pressed.connect(
			_arm_confirm.bind(
				"consign_auction_item",
				[aid, iid, _reserve_amt, cflags],
				triggers,
				_t("ui.market.confirm_consign"),
				"ConsignCommitBtn"
			)
		)
		_side_first_btn = b
		_add_inline_refusal_note(box, why, false)


func _on_reserve_changed(val: float) -> void:
	_reserve_amt = int(round(val))
	var w: Label = find_child("OverCapReserveWarning", true, false) as Label
	if w != null:
		var cands: Array = Array(Dictionary(view.get("pavilion", {})).get("pawn_candidates", []))
		for raw_p in cands:
			if raw_p is Dictionary and str((raw_p as Dictionary).get("id", "")) == _selected_id:
				var pd: Dictionary = raw_p as Dictionary
				var inner: Dictionary = Dictionary(pd.get("item", {}))
				var v_app: int = maxi(1, int(pd.get("v_appraised", 1)))
				var cap_limit: int = int(floor(effective_npc_cap_ratio(inner) * float(v_app)))
				w.text = _t(
					"ui.market.above_maximum_npc_bidding_cap_likely_unsold",
					{"p0": HudReadouts.format_stones(cap_limit, _stone_fmt)}
				)
				w.visible = _reserve_amt > cap_limit
				break


# --- Shared Row, Header, Stepper, Breakdown, & Confirm Builders ------------------


func _build_item_list_row(
	parent: Control, it: Dictionary, bucket: String, price: int, badges: Array[String], is_buy_channel: bool
) -> Button:
	var iid: String = str(it.get("id", ""))
	var row_key: String = "%s:%s" % [bucket, iid]
	var selected: bool = _selected_id == iid and _selected_bucket == bucket
	var rarity: int = int(it.get("rarity", 1))
	var rword: String = _rarity_word(rarity)
	var name_s: String = str(it.get("name", iid))
	var disp_name: String = _clean_item_display_name(name_s, it, badges)
	var qty: int = maxi(1, int(it.get("qty", 1)))
	var delta_pct: int = _item_price_delta_pct(it, price)
	var b := _UI.btn(
		null,
		"",
		Callable(),
		"MarketRow_%s_%s" % [bucket, iid],
		&"",
		Vector2(0, (62 if delta_pct != 0 else 56) if compact else (68 if delta_pct != 0 else 64))
	)
	b.clip_contents = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var edge: Color = Color("#C9A25A") if selected else Color(Illustrated.BRASS_DIM, 0.72)
	var bg_norm: Color = ROW_PAPER_SEL if selected else ROW_PAPER
	var sb_n := Illustrated.box(bg_norm, edge, 2 if selected else 1, 6.0, 3)
	var sb_h := Illustrated.box(Color("#EFE4C6"), Illustrated.BRASS, 2 if selected else 1, 6.0, 3)
	_UI.apply_btn_styles(b, sb_n, sb_h, sb_h)
	var hbox := _UI.hbox(b, 8)
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 6
	hbox.offset_right = -6
	hbox.offset_top = 4
	hbox.offset_bottom = -4
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_make_item_icon(str(it.get("icon", "")), rarity, 46 if compact else 54, it))
	var mid := _UI.vbox(hbox, 2, "", true)
	_UI.ctl(mid, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var title_s: String = ("%s ×%d" % [disp_name, qty]) if qty > 1 else disp_name
	_UI.ctl(
		_UI.lbl(mid, title_s, 16, _rarity_colour(rarity, "paper"), false, &"", "RowName"),
		{"clip": true, "overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	var meta_flow := _UI.hflow(mid, 6, 2)
	meta_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub_lbl := _UI.lbl(meta_flow, "%s · T%d" % [rword, int(it.get("tier", 0))], 16, Illustrated.GILT)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rare_badge_txt: String = _t("ui.refining.rarity.r3")
	var learned_badge_txt: String = _t("ui.market.already_learned")
	for bg_txt in badges:
		var pill_ctl: PanelContainer
		if bg_txt == learned_badge_txt:
			pill_ctl = _make_learned_pill(bg_txt)
		elif bool(it.get("shelf_protected", false)) and bg_txt == rare_badge_txt:
			pill_ctl = _make_status_pill(bg_txt, "badge_lock_brass", colourblind)
		else:
			pill_ctl = _make_status_pill(bg_txt)
		pill_ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meta_flow.add_child(pill_ctl)
	var right_col := _UI.vbox(hbox, 2)
	_UI.ctl(right_col, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var price_row := _UI.hbox(right_col, 4)
	price_row.alignment = BoxContainer.ALIGNMENT_END
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lt_tex: Texture2D = UiSymbols.tex("lt", colourblind)
	if lt_tex != null:
		var lt_ic := _UI.tex_rect(
			price_row, lt_tex, Vector2(15, 15), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "RowPriceIcon"
		)
		_UI.ctl(lt_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var purse_now: int = int(view.get("player_stones", view.get("purse", 0)))
	var price_col: Color = Illustrated.CINNABAR if (is_buy_channel and price > purse_now) else Illustrated.INK
	var p_lbl := _UI.lbl(
		price_row, HudReadouts.format_stones(price, _stone_fmt), 16, price_col, false, &"", "RowPrice"
	)
	_UI.ctl(
		p_lbl,
		{
			"halign": HORIZONTAL_ALIGNMENT_RIGHT,
			"valign": VERTICAL_ALIGNMENT_CENTER,
			"sfv": Control.SIZE_SHRINK_CENTER,
			"mf": Control.MOUSE_FILTER_IGNORE
		}
	)
	if delta_pct != 0:
		var delta_wrap := _UI.hbox(right_col, 0)
		delta_wrap.alignment = BoxContainer.ALIGNMENT_END
		delta_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		delta_wrap.add_child(_make_price_delta_pill(delta_pct, is_buy_channel))
	var badge_a11y: String = (", " + ", ".join(badges)) if not badges.is_empty() else ""
	var disp_cat: String = _cat_label(display_kind(it))
	b.accessibility_name = (
		"%s, %s, %s, %s%s"
		% [title_s, disp_cat, rword, HudReadouts.format_stones_tooltip(price), badge_a11y]
	)
	b.set_meta(
		&"search",
		TextNorm.fold("%s %s %s %s %s" % [name_s, disp_cat, _category_title(display_kind(it)), rword, " ".join(badges)])
	)
	b.set_meta(&"copy_text", _build_copy_text(it, price, is_buy_channel))
	TooltipLayer.set_tip(b, _build_item_tooltip(it, price, is_buy_channel))
	b.pressed.connect(select_item.bind(iid, bucket))
	b.gui_input.connect(_on_row_gui_input.bind(b))
	parent.add_child(b)
	_rows[row_key] = b
	_row_meta[row_key] = it
	return b


static func _clean_item_display_name(raw_name: String, it: Dictionary, badges: Array[String]) -> String:
	var s: String = raw_name.strip_edges()
	var is_bp: bool = str(it.get("kind", "")) == "artifact_blueprint"
	if not is_bp:
		for bg in badges:
			if bg.to_lower().contains("đồ phổ"):
				is_bp = true
				break
	if not is_bp or s == "":
		return s
	var s_low: String = s.to_lower()
	for suffix in [
		" — blueprint (đồ phổ)",
		" - blueprint (đồ phổ)",
		" blueprint (đồ phổ)",
		" — (đồ phổ)",
		" - (đồ phổ)",
		" (đồ phổ)",
		" — đồ phổ",
		" - đồ phổ",
		" đồ phổ",
		" — blueprint",
		" - blueprint",
		" blueprint",
	]:
		if s_low.ends_with(suffix):
			var trimmed: String = s.substr(0, s.length() - suffix.length()).strip_edges()
			if trimmed != "":
				return trimmed
	return s


func _tighten_selected_inset(box: VBoxContainer) -> void:
	box.add_theme_constant_override(&"separation", 2 if compact else 4)
	if compact and box.get_parent() is PanelContainer:
		var sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		(box.get_parent() as PanelContainer).add_theme_stylebox_override(&"panel", sb)
	var frule: Control = box.get_node_or_null("FiligreeRule") as Control
	if frule != null:
		frule.custom_minimum_size.y = 5.0 if compact else 8.0


func _add_selected_item_header(box: Control, it: Dictionary, qty: int, wt_unit: int) -> void:
	var h := _UI.hbox(box, 6 if compact else 8)
	h.add_child(_make_item_icon(str(it.get("icon", "")), int(it.get("rarity", 1)), 40 if compact else 58, it))
	var col := _UI.vbox(h, 0 if compact else 2, "", true)
	var hdr_name: String = _clean_item_display_name(str(it.get("name", "")), it, [])
	var name_lbl := _UI.wlbl(
		col,
		hdr_name,
		16 if compact else 18,
		_rarity_colour(int(it.get("rarity", 1)), "paper"),
		&"RowLabel"
	)
	if compact:
		name_lbl.add_theme_constant_override(&"line_spacing", -2)
	var rword: String = _rarity_word(int(it.get("rarity", 1)))
	var sub_k: String = _sub_kind_label(str(it.get("kind", "")))
	var cat_disp: String = sub_k if sub_k != "" else _cat_label(display_kind(it))
	col.add_child(
		_paper_label(
			"%s · %s · T%d" % [rword, cat_disp, int(it.get("tier", 0))], 16, Illustrated.GILT
		)
	)
	var origin: String = str(it.get("origin_market", ""))
	var meta_s: String = (
		(_t("ui.market.stk_wt", {"p0": qty, "p1": wt_unit}))
		if compact
		else (_t("ui.market.stock_wt_ea", {"p0": qty, "p1": wt_unit}))
	)
	if origin != "":
		meta_s += " · " + (origin if compact else (_t("ui.market.origin", {"p0": origin})))
	col.add_child(_paper_label(meta_s, 16, Illustrated.INK))
	var sel_learned: bool = bool(it.get("already_learned", false))
	var sel_owned: int = int(it.get("owned_qty", 0))
	if (_selected_bucket in ["buy", "showcase", ""]) and (sel_learned or sel_owned > 0):
		var own_flow := _UI.hflow(col, 6, 2)
		own_flow.name = "SelectedOwnershipBadges"
		if sel_learned:
			own_flow.add_child(_make_learned_pill(_t("ui.market.already_learned")))
		if sel_owned > 0:
			own_flow.add_child(_make_status_pill(_t("ui.market.owned_n", {"p0": sel_owned})))


func _add_breakdown_row(
	box: Control, label: String, amount: int, bd: Dictionary, extra_notes: Array[String], node_name: String
) -> void:
	var rtl := _UI.rtl(null, "", Illustrated.INK, 16, node_name, true)
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(rtl, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	rtl.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	var price_s: String = HudReadouts.format_stones(amount, _stone_fmt)
	var bd_s: String = _t("ui.barter.breakdown")
	var cinnabar_hex: String = Illustrated.CINNABAR.to_html(false)
	var lt_bb: String = UiSymbols.bb("lt", 15, colourblind)
	var val_part: String = ("%s %s" % [lt_bb, price_s.replace("[", "[lb]")]) if lt_bb != "" else price_s.replace("[", "[lb]")
	# Keep value text in #2B2118 ink; render (Breakdown) as underlined cinnabar inspectable term (Art Bible §4).
	rtl.text = (
		"%s: %s [color=#%s][u](%s)[/u][/color]"
		% [label.replace("[", "[lb]"), val_part, cinnabar_hex, bd_s.replace("[", "[lb]")]
	)
	var lines: Array[String] = HudReadouts.format_breakdown_steps(bd, _stone_fmt, true)
	lines.append(_t("ui.barter.exact_value", {"p0": HudReadouts.format_stones_tooltip(amount)}))
	for note in extra_notes:
		if not lines.has(note):
			lines.append(note)
	rtl.accessibility_name = "%s: %s" % [label, HudReadouts.format_stones_tooltip(amount)]
	rtl.set_meta(&"copy_text", "%s: %s\n%s" % [label, HudReadouts.format_stones_tooltip(amount), "\n".join(lines)])
	rtl.gui_input.connect(_on_copyable_gui_input.bind(rtl))
	TooltipLayer.set_tip(
		rtl,
		_with_first_use_hint(
			{
				"id": "bd_" + node_name + "_" + _selected_id,
				"title": str(bd.get("label", label)),
				"fact": HudReadouts.format_stones_tooltip(amount),
				"lines": lines
			}
		)
	)
	box.add_child(rtl)


func _add_bulk_stepper_cluster(box: Control, max_qty: int, on_change: Callable) -> void:
	_UI.bulk_stepper(
		box, max_qty, _qty, on_change, _loc(), compact, Vector2(36 if compact else 44, 32 if compact else 34)
	)


func _arm_confirm(
	action: String, args: Array, lines: Array[String], confirm_label: String, trigger_focus_name: String
) -> void:
	_armed = {
		"action": action,
		"args": args,
		"lines": lines,
		"confirm_label": confirm_label,
		"trigger_focus_name": trigger_focus_name
	}
	_announce_assertive(_t("ui.barter.confirm_required_focus_on_cancel", {"p0": " ".join(lines)}))
	_rebuild()


func _render_confirm_in_place(box: Control) -> void:
	var act: String = str(_armed.get("action", ""))
	var args: Array = Array(_armed.get("args", []))
	_side_first_btn = _UI.render_confirm_panel(
		box,
		_armed,
		_loc(),
		cancel_inline,
		func():
			_armed = {}
			if act == "__sell_t1_surplus__":
				_start_surplus_sell_batch(Array(args[0]) if not args.is_empty() else [])
			else:
				action_requested.emit(act, args),
		AMBER_PAPER,
		false,
		3,
		88.0,
		116.0
	)
	focus_later(_side_first_btn)
	if _side_scroll != null:
		_side_scroll.set_deferred("scroll_vertical", 9999)


func _make_action_btn(text: String, node_name: String, parent: Control, reason: String, is_primary: bool) -> Button:
	var b := _UI.btn(null, text, Callable(), node_name, &"", Vector2(84, 32 if compact else 36), null, false, 16)
	if is_primary:
		b.theme_type_variation = &"CommitButton"
	else:
		_style_wood_button(b, false)
	b.disabled = reason != ""
	b.accessibility_name = text + ((": " + reason) if reason != "" else "")
	var tip: Variant = {"id": "btn_" + node_name, "title": text, "summary": reason} if reason != "" else null
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	if locked and reason != "":
		var wrap := _UI.hbox(parent, 6, "LockedActionRow_" + node_name)
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip)  # 16 px LockBadge prerequisite!
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
	else:
		parent.add_child(b)
	return b


func _add_inline_refusal_note(box: Control, why: String, show_inv_link: bool) -> void:
	if why == "":
		return
	var row := _UI.vbox(box, 2 if compact else 4, "RefusalRow", true)
	var rl := _UI.wlbl(row, why, 16, AMBER_PAPER, &"", "RefusalNote", true)
	if compact:
		rl.add_theme_constant_override(&"line_spacing", -2)
	rl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_refusal_label = rl
	if show_inv_link:
		var ib := _UI.btn(
			row,
			_t("ui.barter.inventory"),
			func(): open_requested.emit("inventory", "", ""),
			"RefusalInventoryLink",
			&"TextButton",
			Vector2(32, 32),
			null,
			false,
			16
		)
		ib.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_refusal_inv_btn = ib


func _build_item_tooltip(it: Dictionary, price: int, is_buy_channel: bool) -> Dictionary:
	var card: Variant = it.get("card", null)
	var bd: Dictionary = Dictionary(it.get("breakdown", {}))
	var bd_lines: Array[String] = HudReadouts.format_breakdown_steps(bd, _stone_fmt, true)
	var extra: Array[String] = _item_extra_tooltip_notes(it, is_buy_channel)
	for ex in extra:
		if not bd_lines.has(ex):
			bd_lines.append(ex)
	# Comparison-first ItemCard tooltip for unequipped artifacts when card.compare is present
	if str(it.get("kind", "")) == "artifact" and card is Dictionary and not (card as Dictionary).is_empty():
		var cd: Dictionary = (card as Dictionary).duplicate(true)
		if not bd_lines.is_empty():
			var notes: Array = Array(cd.get("notes", []))
			for bl in bd_lines:
				notes.append(bl)
			cd["notes"] = notes
		return _with_first_use_hint(
			{
				"id": "mkt_item_" + str(it.get("id", "")),
				"title": "%s (%s)" % [str(it.get("name", "")), _rarity_word(int(it.get("rarity", 1)))],
				"icon": str(it.get("icon", "")),
				"item_card": cd
			}
		)
	var summary_s: String = Loc.en_inline_realms(str(it.get("text", "")), _loc())
	if bd_lines.is_empty():
		bd_lines.append(_t("ui.dao_do.price", {"p0": HudReadouts.format_stones_tooltip(price)}))
	var fallback_tip := {
		"id": "mkt_item_" + str(it.get("id", "")),
		"title": "%s (%s)" % [str(it.get("name", "")), _rarity_word(int(it.get("rarity", 1)))],
		"fact": HudReadouts.format_stones_tooltip(price),
		"summary": summary_s,
		"lines": bd_lines
	}
	var item_lore: String = ItemCardView.resolve_item_lore(it, _loc())
	if item_lore != "":
		fallback_tip["lore"] = item_lore
	return _with_first_use_hint(fallback_tip)


func _item_extra_tooltip_notes(it: Dictionary, is_buy_channel: bool) -> Array[String]:
	var out: Array[String] = []
	var k: String = str(it.get("kind", ""))
	var inner: Dictionary = Dictionary(it.get("item", {}))
	if is_buy_channel and k == "cong_phap":
		out.append(_t_dyn(MANUAL_RESALE_WARN))
	if k == "pill" and (int(inner.get("max_uses", 0)) > 0 or int(it.get("max_uses", 0)) > 0):
		out.append(_t_dyn(ELIXIR_CAP_NOTE))
	return out


func _with_first_use_hint(tip: Dictionary) -> Dictionary:
	if _first_use_hints_remaining > 0:
		tip["footer_hint"] = _t_dyn(FIRST_USE_HINT)
	return tip


func _build_copy_text(it: Dictionary, price: int, is_buy_channel: bool) -> String:
	var lines: Array[String] = [
		(
			"%s (%s) — %s"
			% [
				str(it.get("name", "")),
				_rarity_word(int(it.get("rarity", 1))),
				HudReadouts.format_stones_tooltip(price)
			]
		)
	]
	lines.append_array(HudReadouts.format_breakdown_steps(Dictionary(it.get("breakdown", {})), _stone_fmt, true))
	lines.append_array(_item_extra_tooltip_notes(it, is_buy_channel))
	return "\n".join(lines)


func _on_row_gui_input(event: InputEvent, b: Button) -> void:
	_on_copyable_gui_input(event, b)


func _on_copyable_gui_input(event: InputEvent, ctl: Control) -> void:
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_C:
			DisplayServer.clipboard_set(str(ctl.get_meta(&"copy_text", "")))
			show_reply([_t("ui.auction.copied_to_clipboard")])
			ctl.accept_event()


# --- Keyboard & Gamepad Navigation (Ctrl+F, Ctrl+Tab, LT/RT) ---------------------


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_F and _tab in ["buy", "sell"] and _search.is_inside_tree():
			_search.grab_focus()
			_search.select_all()
			get_viewport().set_input_as_handled()
			return
		if ke.ctrl_pressed and ke.physical_keycode == KEY_TAB:
			var dir: int = -1 if ke.shift_pressed else 1
			var avail: Array[String] = _available_tabs()
			var idx: int = avail.find(_tab)
			set_tab(avail[posmod(idx + dir, avail.size())])
			get_viewport().set_input_as_handled()
			return
		if is_text_input_active(owner_ctl):
			return
	elif event is InputEventJoypadMotion and event.is_pressed() and not event.is_echo() and _owns_focus():
		var jm := event as InputEventJoypadMotion
		if jm.axis_value > 0.6 and (jm.axis == JOY_AXIS_TRIGGER_LEFT or jm.axis == JOY_AXIS_TRIGGER_RIGHT):
			var dir: int = -1 if jm.axis == JOY_AXIS_TRIGGER_LEFT else 1
			var avail2: Array[String] = _available_tabs()
			var idx: int = avail2.find(_tab)
			set_tab(avail2[posmod(idx + dir, avail2.size())])
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		_clear_surplus_sell_queue()
	elif what == NOTIFICATION_PREDELETE:
		for c: Control in [_search, _count, _cat_option, _sort_option]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()


# --- Visual & Accessibility Helpers ----------------------------------------------


func _announce_polite(msg: String) -> void:
	_announce.accessibility_live = AccessibilityServer.LIVE_POLITE
	_announce.text = msg


func _announce_assertive(msg: String) -> void:
	_announce.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_announce.text = msg


func _add_notice_banner(parent: Control, node_name: String, text: String, ink: Color) -> void:
	var p := _UI.panel(parent, Illustrated.box(Color("#EFE2BE"), ink, 2, 6.0, 3), node_name)
	_UI.wlbl(p, text, 16, ink)


static func _paper_label(text: String, px: int, color: Color) -> Label:
	var l := _UI.wlbl(null, text, px, color)
	if color.is_equal_approx(Illustrated.INK):
		_UI.apply_surface_ink(l, &"paper", false)
	elif color.is_equal_approx(Illustrated.GILT):
		_UI.apply_surface_ink(l, &"paper", true)
	return l


static func _make_status_pill(text: String, sym_id: String = "", cb: bool = false) -> PanelContainer:
	if sym_id != "":
		return _UI.icon_pill(null, sym_id, text, ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 16, 14, "", cb)
	return _UI.status_pill(text)


static func _make_learned_pill(text: String) -> PanelContainer:
	return _UI.pill(text, ROSEWOOD_ACTIVE, ACTIVE_TAB_GOLD, Illustrated.BONE, 16, 6.0, 1.0, &"", "AlreadyLearnedBadge")


static func _style_wood_button(b: Button, active: bool) -> void:
	_UI.style_wood_btn(b, active)


func _set_btn_icon(b: Button, sym_id: String, px: int = 16) -> void:
	var t: Texture2D = UiSymbols.tex(sym_id, colourblind)
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)


func _add_lt_line(parent: Control, text: String, px: int, color: Color, node_name: String = "") -> RichTextLabel:
	var lt_bb: String = UiSymbols.bb("lt", 15, colourblind)
	var bb: String = (
		("%s %s" % [lt_bb, UiSymbols.escape_bbcode(text)]) if lt_bb != "" else UiSymbols.escape_bbcode(text)
	)
	return _UI.rtxt(parent, bb, px, color, true, node_name, true)


static func _category_icon_id(ck: String) -> String:
	match ck:
		"artifact":
			return "item:artifact_phi_kiem"
		"cong_phap":
			return "item:cong_phap_kim"
		"diagram_manual":
			return "item:diagram_manual"
		"pill":
			return "item:pill_hoi_xuan_dan"
		"treasure":
			return "item:treasure_cuu_chuyen_dinh_hon_chau"
		"talisman":
			return "item:talisman_pha_canh"
		"beast_egg":
			return "good:class_beast1"
		"insect_brood":
			return "insect:bich_doc"
		"herb":
			return "good:class_herb1"
		"material":
			return "good:class_ore1"
		_:
			return "win_inventory"


static func _item_price_delta_pct(it: Dictionary, price: int) -> int:
	var raw_mp: Variant = it.get("markup_pct", null)
	if raw_mp is int or raw_mp is float:
		var mp: int = int(round(float(raw_mp)))
		return mp if (absi(mp) >= 3 and absi(mp) <= 150) else 0
	var raw_pi: Variant = it.get("price_index", null)
	if raw_pi is int or raw_pi is float:
		var pi: float = float(raw_pi)
		if pi > 0.0:
			var pct_idx: int = int(round((pi - 1.0) * 100.0))
			return pct_idx if (absi(pct_idx) >= 3 and absi(pct_idx) <= 150) else 0
	var unit_p: float = float(it.get("unit_price", 0.0))
	if unit_p <= 0.0:
		unit_p = float(price)
	if unit_p <= 0.0:
		return 0
	var base_v: float = float(it.get("fair_value", 0.0))
	if base_v <= 0.0:
		base_v = float(it.get("base_price", 0.0))
	if base_v <= 0.0:
		base_v = float(it.get("v_appraised", 0.0))
	if base_v <= 0.0 and it.get("breakdown") is Dictionary:
		var bd: Dictionary = it.get("breakdown") as Dictionary
		var bd_total: float = float(bd.get("total", 0.0))
		if bd_total > 0.0 and absf(bd_total - unit_p) <= maxf(2.0, unit_p * 0.05):
			var steps: Array = Array(bd.get("steps", []))
			if not steps.is_empty() and steps[0] is Dictionary:
				var s0: Dictionary = steps[0] as Dictionary
				if str(s0.get("op", "")) == "=":
					base_v = float(s0.get("value", 0.0))
	if base_v <= 0.0:
		return 0
	var pct: int = int(round(((unit_p / base_v) - 1.0) * 100.0))
	return pct if (absi(pct) >= 3 and absi(pct) <= 150) else 0


func _make_price_delta_pill(delta_pct: int, is_buy_channel: bool) -> PanelContainer:
	var is_good: bool = (delta_pct < 0) if is_buy_channel else (delta_pct > 0)
	var bg: Color = (
		(Color("#D0E2F0") if colourblind else Color("#D3E6D8"))
		if is_good
		else (Color("#F0DEC9") if colourblind else Color("#EDD5D1"))
	)
	var fg: Color = (
		(RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else Color("#14523B"))
		if is_good
		else (RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else Illustrated.CINNABAR)
	)
	var arrow: String = "▼" if delta_pct < 0 else "▲"
	var txt: String = "%s %+d%%" % [arrow, delta_pct]
	return _UI.pill(txt, bg, fg, fg, 16, 5.0, 0.0, &"", "PriceDeltaPill")


static func _art_path_exists(path: String) -> bool:
	if path == "":
		return false
	if ResourceLoader.exists(path):
		return true
	var abs_p: String = ProjectSettings.globalize_path(path)
	if abs_p == "":
		return false
	var dir := DirAccess.open(abs_p.get_base_dir())
	return dir != null and dir.file_exists(abs_p.get_file())


static func _load_trade_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _trade_tex_cache.has(path):
		return _trade_tex_cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	else:
		var abs_p: String = ProjectSettings.globalize_path(path)
		if abs_p != "":
			var dir := DirAccess.open(abs_p.get_base_dir())
			if dir != null and dir.file_exists(abs_p.get_file()):
				var img := Image.load_from_file(abs_p)
				if img != null and not img.is_empty():
					img.generate_mipmaps()
					tex = ImageTexture.create_from_image(img)
	_trade_tex_cache[path] = tex
	return tex


## Resolves raw trade goods ([code]kind in ["herb", "material"][/code]) to their backgroundless RGBA icon under
## [code]res://assets/icons/trade_goods/<id>.png[/code]. Returns [code]""[/code] for all other item kinds.
static func _trade_good_cutout_path(item: Dictionary) -> String:
	var k: String = str(item.get("kind", ""))
	if k != "herb" and k != "material":
		return ""
	var icon_s: String = str(item.get("icon", ""))
	if icon_s.begins_with("res://assets/icons/trade_goods/") and icon_s.ends_with(".png") and _art_path_exists(icon_s):
		return icon_s
	var tid: String = str(item.get("template_id", ""))
	if tid == "":
		tid = str(item.get("template", ""))
	if tid == "" and item.get("item", null) is Dictionary:
		var inner: Dictionary = item["item"] as Dictionary
		tid = str(inner.get("template_id", ""))
		if tid == "":
			tid = str(inner.get("template", ""))
	if tid == "" and icon_s != "":
		var fname: String = icon_s.get_file()
		if fname.begins_with("herb_") and fname.ends_with(".png"):
			tid = fname.substr(5, fname.length() - 9)
		elif fname.begins_with("material_") and fname.ends_with(".png"):
			tid = fname.substr(9, fname.length() - 13)
	if tid == "":
		return ""
	var candidate: String = "res://assets/icons/trade_goods/%s.png" % tid
	return candidate if _art_path_exists(candidate) else ""


func _make_item_icon(icon_path: String, rarity: int, px: int, item: Dictionary = {}) -> PanelContainer:
	var frame := PanelContainer.new()
	_UI.ctl(frame, {"min": Vector2(px, px), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var cutout_path: String = _trade_good_cutout_path(item) if not item.is_empty() else ""
	if cutout_path != "":
		var cutout_tex: Texture2D = _load_trade_texture(cutout_path)
		if cutout_tex != null:
			frame.name = "TradeGoodIconSlot"
			# Transparent cutout slot on parchment with a crisp rarity bar on the left (zero opaque dark-brown square).
			var sb := _UI.sb(Color(0.0, 0.0, 0.0, 0.0), _rarity_colour(rarity, "paper"), 0, 2)
			sb.border_width_left = 3
			sb.border_width_top = 0
			sb.border_width_right = 0
			sb.border_width_bottom = 0
			sb.content_margin_left = 4.0
			sb.content_margin_right = 1.0
			sb.content_margin_top = 1.0
			sb.content_margin_bottom = 1.0
			frame.add_theme_stylebox_override(&"panel", sb)
			frame.set_meta(&"trade_good_icon_path", cutout_path)
			var cpic := TextureRect.new()
			cpic.name = "ItemIconTexture"
			cpic.texture = cutout_tex
			cpic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			cpic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			cpic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			cpic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.add_child(cpic)
			return frame
	frame.add_theme_stylebox_override(
		&"panel", Illustrated.box(ROSEWOOD_DARK, _rarity_colour(rarity, "wood"), 2, 2.0, 3)
	)
	var is_flat_sticker: bool = (
		icon_path.contains("/icons/symbols/sym_") or icon_path.contains("/icons/ui/status_")
	)
	var tex: Texture2D = null if is_flat_sticker else Illustrated.tex(icon_path)
	if tex == null and icon_path != "" and not is_flat_sticker:
		tex = _load_trade_texture(icon_path)
	if tex == null or PlaceholderArt.is_placeholder(tex):
		tex = _fallback_item_icon_tex(item)
	var pic := TextureRect.new()
	pic.name = "ItemIconTexture"
	pic.texture = tex if tex != null else PlaceholderArt.texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if tex != null else TextureRect.STRETCH_TILE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	return frame


static func _insect_icon_id(item: Dictionary) -> String:
	var inner: Dictionary = item["item"] as Dictionary if item.get("item", null) is Dictionary else {}
	for cand in [
		str(item.get("species_id", "")),
		str(inner.get("species_id", "")),
		str(item.get("species", "")),
		str(inner.get("species", "")),
		str(item.get("template_id", "")),
		str(inner.get("template", "")),
	]:
		var slug: String = cand.strip_edges().to_lower().replace("-", "_")
		if slug != "" and UiSymbols.path("insect:" + slug) != "":
			return "insect:" + slug
	var folded: String = TextNorm.fold(str(item.get("name", "")))
	for sp in ["bich_doc", "han_tam", "huyet_sat", "loi_cham", "thiet_khai", "thon_linh", "u_anh", "xich_diem"]:
		if folded.contains(sp.replace("_", " ")):
			return "insect:" + sp
	return "insect:bich_doc"


func _fallback_item_icon_tex(item: Dictionary) -> Texture2D:
	var raw_k: String = str(item.get("kind", ""))
	if raw_k == "" and item.get("item", null) is Dictionary:
		raw_k = str((item["item"] as Dictionary).get("kind", ""))
	var sym_id: String = ""
	match raw_k:
		"artifact_blueprint", "do_pho", "cong_phap":
			sym_id = "item:cong_phap_kim"
		"talisman_pattern", "talisman":
			sym_id = "item:talisman_pha_canh"
		"diagram_manual", "tran_do":
			sym_id = "item:diagram_manual"
		"pill":
			sym_id = "item:pill_hoi_xuan_dan"
		"artifact":
			sym_id = "item:artifact_phi_kiem"
		"treasure", "storage":
			sym_id = "item:treasure_cuu_chuyen_dinh_hon_chau"
		"beast_egg":
			sym_id = "good:class_beast1"
		"insect_brood":
			sym_id = _insect_icon_id(item)
		"herb":
			sym_id = "good:class_herb1"
		"material":
			sym_id = "good:class_ore1"
		_:
			sym_id = _category_icon_id(display_kind(item))
	var t: Texture2D = UiSymbols.tex(sym_id, colourblind)
	if t == null:
		t = UiSymbols.tex("badge_combat_jian", colourblind)
	return t


func _rarity_colour(r: int, surface: String = "paper") -> Color:
	var st: Dictionary = LinkStyle.style_of("item", str(r), surface)
	return st.colour if st.colour is Color else (Illustrated.INK if surface == "paper" else Illustrated.BRASS)


func _rarity_word(r: int) -> String:
	var key: String = "ui.refining.rarity.r%d" % clampi(r, 1, 6)
	var l: Loc = _loc()
	if l != null and l.has_key(key):
		return l.t(key)
	return str(
		cfg.get("rarity_words", {"1": "Phàm", "2": "Hạ", "3": "Trung", "4": "Thượng", "5": "Cực", "6": "Thánh"}).get(
			str(r), "r%d" % r
		)
	)


func _cat_label(ck: String, fallback: String = "") -> String:
	var key: String = str(_CAT_L10N_KEYS.get(ck, ""))
	var l: Loc = _loc()
	if key != "" and l != null and l.has_key(key):
		return l.t(key)
	return _t_dyn(fallback if fallback != "" else _category_title(ck))


func _sub_kind_label(raw_kind: String) -> String:
	var key: String = str(_SUB_KIND_L10N_KEYS.get(raw_kind, ""))
	var l: Loc = _loc()
	if key != "" and l != null and l.has_key(key):
		return l.t(key)
	var fallback: String = str(SUB_KIND_LABELS.get(raw_kind, ""))
	return _t_dyn(fallback) if fallback != "" else ""


static func _category_title(ck: String) -> String:
	for pair in CATEGORY_ORDER:
		if str(pair[0]) == ck:
			return str(pair[1])
	return ck


## Deterministic rich Great-Seat fixture for screenshot evidence & UI unit/integration tests (AC-2, AC-3).
static func sample_view(stone_format_mode: String = "plain", embargoed: bool = false) -> Dictionary:
	var bd_ore := {
		"label": "Buy price",
		"total": 16.0,
		"steps":
		[
			{"label": "Base value", "op": "=", "value": 15.0, "after": 15.0},
			{"label": "Raw bulk spread", "op": "x", "value": 1.10, "after": 16.5},
			{"label": "Settlement margin", "op": "x", "value": 0.96, "after": 15.84},
			{"label": "Rounding (ceil)", "op": "+", "value": 0.16, "after": 16.0}
		]
	}
	var bd_manual := {
		"label": "Buy price",
		"total": 1420.0,
		"steps":
		[
			{"label": "Base value", "op": "=", "value": 1000.0, "after": 1000.0},
			{"label": "Retail buy markup", "op": "x", "value": 1.50, "after": 1500.0},
			{"label": "Presence (Mị lực)", "op": "x", "value": 0.9467, "after": 1420.0}
		]
	}
	var bd_pill := {
		"label": "Buy price",
		"total": 135.0,
		"steps":
		[
			{"label": "Base value", "op": "=", "value": 153.0, "after": 153.0},
			{"label": "Local price", "op": "x", "value": 0.88, "after": 134.64},
			{"label": "Rounding (ceil)", "op": "+", "value": 0.36, "after": 135.0}
		]
	}
	var bd_diag := {
		"label": "Buy price",
		"total": 320.0,
		"steps":
		[
			{"label": "Base value", "op": "=", "value": 271.0, "after": 271.0},
			{"label": "Scarcity", "op": "x", "value": 1.18, "after": 319.78},
			{"label": "Rounding (ceil)", "op": "+", "value": 0.22, "after": 320.0}
		]
	}
	var bd_egg := {
		"label": "Buy price",
		"total": 240.0,
		"steps":
		[
			{"label": "Base value", "op": "=", "value": 275.0, "after": 275.0},
			{"label": "Local price", "op": "x", "value": 0.87, "after": 239.25},
			{"label": "Rounding (ceil)", "op": "+", "value": 0.75, "after": 240.0}
		]
	}
	var bd_pb := {
		"label": "Collector offer",
		"total": 2520.0,
		"steps":
		[
			{"label": "V_appraised", "op": "=", "value": 2800.0, "after": 2800.0},
			{"label": "Collector offer", "op": "x", "value": 0.90, "after": 2520.0}
		]
	}
	var bd_sell_ore := {
		"label": "Sell price",
		"total": 13.0,
		"steps":
		[
			{"label": "Base value", "op": "=", "value": 15.0, "after": 15.0},
			{"label": "Raw bulk spread", "op": "x", "value": 0.90, "after": 13.5},
			{"label": "Settlement margin", "op": "x", "value": 0.96, "after": 12.96},
			{"label": "Rounding (ceil)", "op": "+", "value": 0.04, "after": 13.0}
		]
	}
	var bd_pawn := {
		"label": "Pawn offer",
		"total": 25520.0,
		"steps":
		[
			{"label": "V_appraised", "op": "=", "value": 46400.0, "after": 46400.0},
			{"label": "Pavilion pawn rate", "op": "x", "value": 0.55, "after": 25520.0}
		]
	}
	var bd_sc := {
		"label": "Showcase price",
		"total": 2462.0,
		"steps":
		[
			{"label": "V_appraised", "op": "=", "value": 1368.0, "after": 1368.0},
			{"label": "Showcase markup", "op": "x", "value": 1.80, "after": 2462.4}
		]
	}
	return {
		"place_id": "lac_ha_seat",
		"market_id": "mk:lac_ha",
		"place_name": "Lạc Hà Tiên Thành",
		"place_kind": "great_seat",
		"has_market": true,
		"is_here": true,
		"access":
		{
			"ok": not embargoed,
			"reason": "market_embargoed" if embargoed else "",
			"message": "Controlling sect embargoed outsiders." if embargoed else ""
		},
		"look_only": false,
		"max_tier_consumable": 4,
		"cargo_weight": 142,
		"cargo_capacity": 400,
		"player_stones": 12450,
		"spirit_stone_format": stone_format_mode,
		"on_continent": true,
		"pool_balance": 184200.0,
		"pool_start_of_season": 184200.0,
		"default_selected_id": "pill_1",
		"buy":
		[
			{
				"id": "m_r18",
				"name": "Huyền Kim Chân Quyết",
				"kind": "cong_phap",
				"rarity": 4,
				"tier": 2,
				"qty": 1,
				"price": 1420,
				"breakdown": bd_manual,
				"is_raw": false,
				"shelf_protected": true,
				"origin_market": "",
				"weight_unit": 1,
				"icon": "res://assets/icons/items/cong_phap_kim.png",
				"text": "Core Formation Metal main cultivation manual.",
				"item": {"kind": "cong_phap", "tier": 2}
			},
			{
				"id": "pill_1",
				"name": "Hoàng Long Đan",
				"kind": "pill",
				"rarity": 2,
				"tier": 1,
				"qty": 5,
				"price": 135,
				"breakdown": bd_pill,
				"is_raw": false,
				"shelf_protected": false,
				"origin_market": "",
				"weight_unit": 1,
				"icon": "res://assets/icons/items/pill_hoi_xuan_dan.png",
				"text": "Repeatable cultivation pill.",
				"item": {"kind": "pill", "qty": 5}
			},
			{
				"id": "diag_1",
				"name": "Tam Tài Trận Đồ",
				"kind": "diagram_manual",
				"rarity": 3,
				"tier": 1,
				"qty": 1,
				"price": 320,
				"breakdown": bd_diag,
				"is_raw": false,
				"shelf_protected": false,
				"origin_market": "",
				"weight_unit": 1,
				"icon": "res://assets/icons/items/diagram_manual.png",
				"text": "Formation diagram manual.",
				"item": {"kind": "diagram_manual"}
			},
			{
				"id": "egg_1",
				"name": "Xích Hỏa Khuyển Đản",
				"kind": "beast_egg",
				"rarity": 2,
				"tier": 0,
				"qty": 1,
				"price": 240,
				"breakdown": bd_egg,
				"is_raw": false,
				"shelf_protected": false,
				"origin_market": "",
				"weight_unit": 4,
				"icon": "res://assets/icons/items/material_yeu_dan.png",
				"text": "Starter T0 Spirit Beast Egg.",
				"item": {"kind": "beast_egg"}
			},
			{
				"id": "mat_1",
				"name": "Tinh Thiết",
				"kind": "material",
				"rarity": 1,
				"tier": 0,
				"qty": 20,
				"price": 16,
				"breakdown": bd_ore,
				"is_raw": true,
				"shelf_protected": false,
				"origin_market": "Lạc Hà",
				"weight_unit": 2,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "Refined iron ore from the regional commons pool.",
				"item": {"kind": "material", "qty": 20}
			},
		],
		"sell":
		[
			{
				"id": "pb_1",
				"name": "Thanh Long Kiếm Phù Bảo",
				"kind": "talisman",
				"rarity": 5,
				"tier": 3,
				"qty": 1,
				"price": 2520,
				"collector_offer": 2520,
				"breakdown": bd_pb,
				"is_non_fungible": true,
				"is_phu_bao": true,
				"outbound_ok": true,
				"outbound_reason": "",
				"outbound_message": "",
				"is_natal": false,
				"natal_seasons": 0,
				"weight_unit": 1,
				"icon": "res://assets/icons/items/talisman_pha_canh.png",
				"item": {"kind": "talisman", "is_phu_bao": true, "charges": 2, "max_charges": 3}
			},
			{
				"id": "sell_ore",
				"name": "Tinh Thiết",
				"kind": "material",
				"rarity": 1,
				"tier": 0,
				"qty": 12,
				"price": 13,
				"breakdown": bd_sell_ore,
				"is_non_fungible": false,
				"is_phu_bao": false,
				"is_raw": true,
				"outbound_ok": true,
				"outbound_reason": "",
				"outbound_message": "",
				"is_natal": false,
				"natal_seasons": 0,
				"weight_unit": 2,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"item": {"kind": "material", "qty": 12}
			},
		],
		"pavilion":
		{
			"showcase_slot_max": 4,
			"vault_dest_place_id": "lac_ha_seat",
			"vault_dest_place_name": "Lạc Hà Tiên Thành",
			"pawn_season_cap": 46050,
			"pawn_paid_season": 36050,
			"pawn_cap_remaining": 10000,
			"showcase":
			[
				{
					"id": "sc_1",
					"name": "Thanh Lam Phi Kiếm",
					"kind": "artifact",
					"rarity": 3,
					"tier": 2,
					"qty": 1,
					"v_appraised": 1368,
					"price": 2462,
					"breakdown": bd_sc,
					"pavilion_source": "auto",
					"weight_unit": 4,
					"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
					"item": {"kind": "artifact", "tier": 2, "grade": 2}
				},
				{
					"id": "sc_2",
					"name": "Thái Ất Kiếm Quyết",
					"kind": "cong_phap",
					"rarity": 4,
					"tier": 2,
					"qty": 1,
					"v_appraised": 2200,
					"price": 3960,
					"breakdown": bd_sc,
					"pavilion_source": "pawned",
					"weight_unit": 1,
					"icon": "res://assets/icons/items/cong_phap_kim.png",
					"item": {"kind": "cong_phap", "tier": 2}
				},
			],
			"pawn_candidates":
			[
				{
					"id": "pw_1",
					"name": "Cửu Tiêu Trảm Yêu Kiếm",
					"kind": "artifact",
					"rarity": 5,
					"tier": 3,
					"qty": 1,
					"will_split": false,
					"v_appraised": 46400,
					"offer_raw": 25520,
					"capped_offer": 10000,
					"is_capped": true,
					"shortfall": 15520,
					"ok": true,
					"reason": "",
					"message": "",
					"warnings": ["natal", "unique", "shortfall"],
					"is_natal": true,
					"natal_seasons": 18,
					"natal_bonus_pct": 10.6,
					"is_forbidden_outside": false,
					"breakdown": bd_pawn,
					"weight_unit": 5,
					"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
					"item":
					{"kind": "artifact", "tier": 3, "grade": 4, "unique": true, "named": "Cửu Tiêu Trảm Yêu Kiếm"},
				},
				{
					"id": "pw_2",
					"name": "Tẩy Tủy Đan",
					"kind": "pill",
					"rarity": 4,
					"tier": 2,
					"qty": 3,
					"will_split": true,
					"v_appraised": 800,
					"offer_raw": 440,
					"capped_offer": 440,
					"is_capped": false,
					"shortfall": 0,
					"ok": true,
					"reason": "",
					"message": "",
					"warnings": [],
					"is_forbidden_outside": false,
					"breakdown": bd_pawn,
					"weight_unit": 1,
					"icon": "res://assets/icons/items/pill_truc_co_dan.png",
					"item": {"kind": "pill", "qty": 3, "max_uses": 3}
				},
			],
		},
		"auctions":
		[
			{
				"id": "auc_lac_ha_14",
				"place_id": "lac_ha_seat",
				"place_name": "Lạc Hà Tiên Thành",
				"is_great_seat": true,
				"status": "open",
				"announce_season": 52,
				"fire_season": 56,
				"seasons_until_fire": 0,
				"lot_count": 2,
				"can_consign": false,
				"can_attend": not embargoed
			}
		],
		"auction_detail":
		{
			"id": "auc_lac_ha_14",
			"status": "open",
			"consign_count": 1,
			"consign_max_lots": 2,
			"lots":
			[
				{
					"lot_id": "l1",
					"item_id": "i_house",
					"name": "Thiên Nguyên Đan",
					"kind": "pill",
					"rarity": 4,
					"source": "house",
					"v_appraised": 12000,
					"reserve": 13800,
					"is_player_consignor": false
				},
				{
					"lot_id": "l2",
					"item_id": "i_mine",
					"name": "Huyền Kim Phi Kiếm",
					"kind": "artifact",
					"rarity": 5,
					"source": "player",
					"v_appraised": 6960,
					"reserve": 6000,
					"reserved_listing_fee": 139,
					"is_player_consignor": true
				}
			]
		},
		"regional_auctions":
		[
			{
				"id": "auc_bt",
				"place_name": "Băng Tâm Thành",
				"status": "announced",
				"seasons_until_fire": 2,
				"lot_count": 5
			}
		],
		"claim_box":
		{
			"place_id": "lac_ha_seat",
			"place_name": "Lạc Hà Tiên Thành",
			"is_here": true,
			"count": 2,
			"cargo_weight": 142,
			"cargo_capacity": 400,
			"items":
			[
				{
					"id": "cb_1",
					"name": "Bích Lân Giáp",
					"kind": "artifact",
					"rarity": 4,
					"qty": 1,
					"weight_unit": 12,
					"icon": "res://assets/icons/items/named_blade-edge-hiding-robe.png"
				},
				{
					"id": "cb_2",
					"name": "Thiên Hỏa Phù Bảo",
					"kind": "talisman",
					"rarity": 5,
					"qty": 1,
					"weight_unit": 4,
					"icon": "res://assets/icons/items/talisman_pha_canh.png"
				}
			]
		},
	}
