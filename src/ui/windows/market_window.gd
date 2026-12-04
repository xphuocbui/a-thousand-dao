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

const SUB_KIND_LABELS := {
	"artifact_blueprint": "Đồ phổ",
	"storage": "Túi trữ vật",
	"talisman_pattern": "Phù mẫu",
}

const PLACE_KIND_LABELS := {
	"great_seat": "Great Seat",
	"minor_seat": "Minor Seat",
	"sect_hall": "Sect Hall",
	"city": "Trade City",
	"town": "Town",
	"market": "Market Town",
	"village": "Village",
}

const AMBER_PAPER := Color("#6E4600")
const ROSEWOOD_BG := Color("#2A1A12")
const ROSEWOOD_HOVER := Color("#3B251A")
const ROSEWOOD_ACTIVE := Color("#3D2516")
const ROSEWOOD_DARK := Color("#1B120C")
const ROW_PAPER := Color("#E5D7B4")
const ROW_PAPER_SEL := Color("#EFE2BE")
const ROW_PAPER_DIS := Color("#D8C9A6")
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
var _selected_id: String = ""
var _selected_bucket: String = ""     # "buy", "sell", "collector", "showcase", "pawn", "consign"
var _qty: int = 1
var _reserve_amt: int = 0
var _claim_open: bool = false
var _armed: Dictionary = {}           # {action, args, lines: Array[String], confirm_label, trigger_focus_name}
var _stone_fmt: String = "plain"
var _search := LineEdit.new()
var _count := Label.new()
var _cat_option := OptionButton.new()
var _announce := Label.new()
var _rows: Dictionary = {}            # row key -> Button
var _tab_buttons: Dictionary = {}     # tab_id -> Button
var _row_meta: Dictionary = {}        # row key -> Dictionary
var _reserve_spin: SpinBox = null
var _claim_pill_btn: Button = null
var _attend_btn: Button = null
var _first_collect_btn: Button = null
var _first_row_btn: Button = null
var _side_first_btn: Button = null
var _refusal_label: Label = null
var _refusal_inv_btn: Button = null


func _init() -> void:
	super._init()
	_search.name = "MarketSearch"
	_search.placeholder_text = _t("ui.market.search_items_ctrl_f")
	_search.accessibility_name = _t("ui.inv.search_items")
	_search.custom_minimum_size = Vector2(120, 32)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.add_theme_font_size_override(&"font_size", 16)
	_search.text_changed.connect(_on_search_changed)

	_count.name = "MarketMatchCount"
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	_count.add_theme_font_size_override(&"font_size", 16)
	_count.add_theme_color_override(&"font_color", Illustrated.INK)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_cat_option.name = "CategoryOption"
	_cat_option.custom_minimum_size = Vector2(132, 32)
	_cat_option.add_theme_font_size_override(&"font_size", 16)
	_cat_option.item_selected.connect(_on_cat_option_selected)

	_announce.name = "MarketLiveRegion"
	_announce.visible = true
	_announce.modulate.a = 0.0
	_announce.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_announce.focus_mode = Control.FOCUS_NONE
	_announce.custom_minimum_size = Vector2(1.0, 1.0)
	_announce.size = Vector2(1.0, 1.0)
	_announce.position = Vector2(-10000.0, -10000.0)
	_announce.accessibility_live = AccessibilityServer.LIVE_POLITE
	_a11y_host.add_child(_announce)
	refresh_chrome_locale()


## Refreshes keeper search/filter chrome in place for the active [Loc].
func refresh_chrome_locale() -> void:
	_search.placeholder_text = _t("ui.market.search_items_ctrl_f")
	_search.accessibility_name = _t("ui.inv.search_items")
	_cat_option.accessibility_name = _t("ui.market.category_filter")
	TooltipLayer.set_tip(_cat_option, {"title": _t("ui.market.category_filter"), "summary": _t("ui.market.filter_market_items_by_category")})
	var keys: Array = Array(_cat_option.get_meta(&"cat_keys", []))
	for i in mini(_cat_option.item_count, keys.size()):
		var ck: String = str(keys[i])
		if ck == "all":
			_cat_option.set_item_text(i, _t("ui.inv.all"))
		else:
			for pair in CATEGORY_ORDER:
				if str(pair[0]) == ck:
					_cat_option.set_item_text(i, _t_dyn(str(pair[1])))
					break


## Refreshes localized chrome and rebuilds the market view in place on locale change.
func refresh_locale() -> void:
	refresh_chrome_locale()
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		var keep_q: String = _search.text
		_detach_keepers()
		super.show_view(view, "", locked)
		_search.text = keep_q
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Resets active market tab, category filter, selection, and hint counters on session reset.
func reset_session() -> void:
	_first_use_hints_remaining = 3
	_tab = "buy"
	_category = "all"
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


## Switches to [param tab_id] and rebuilds cleanly.
func set_tab(tab_id: String) -> void:
	if not TABS.has(tab_id) or _tab == tab_id:
		return
	_tab = tab_id
	_selected_id = ""
	_selected_bucket = ""
	_qty = 1
	_armed = {}
	_rebuild()
	tab_selected.emit(_tab)


## Sets the active category filter and rebuilds.
func set_category(cat_id: String) -> void:
	_category = cat_id if cat_id != "" else "all"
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
	if _side_first_btn != null and not _side_first_btn.disabled:
		focus_later(_side_first_btn)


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
			_tab = section
			_claim_open = false
		"claim_box":
			_claim_open = true
	var cb: Dictionary = Dictionary(v.get("claim_box", {}))
	if int(cb.get("count", Array(cb.get("items", [])).size())) <= 0:
		_claim_open = false
	_detach_keepers()
	super.show_view(v, "", is_locked)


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
	if owner_ctl != null and (owner_ctl == _search or (_reserve_spin != null and (owner_ctl == _reserve_spin or _reserve_spin.is_ancestor_of(owner_ctl)))):
		if InputGuards.is_ime_composing():
			return true   # Let IME cancel active composition first.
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
	for c: Control in [_search, _count, _cat_option]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	var keep_q: String = _search.text
	_detach_keepers()
	super.show_view(view, "", locked)
	_search.text = keep_q
	scroll.set_deferred("scroll_vertical", y)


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

	add_theme_constant_override(&"separation", 3 if compact else 5)
	header.add_theme_constant_override(&"separation", 3 if compact else 5)
	body.add_theme_constant_override(&"separation", 4 if compact else 6)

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

	if gone:
		_add_notice_banner(ground_col, "StaleReadOnlyBanner", _t("ui.market.this_settlement_is_no_longer_available_read"), AMBER_PAPER)
		return
	if stale_ro:
		_add_notice_banner(ground_col, "StaleReadOnlyBanner", _t("ui.market.not_at_read_only_prices_and_breakdowns_stay", {"p0": str(v.get("place_name", ""))}), AMBER_PAPER)
	if not has_mkt:
		var empty_in: VBoxContainer = Illustrated.inset(ground_col, _t("ui.market.no_local_market"))
		var nl := _paper_label(_t("ui.market.there_is_no_market_at_visit_a_settlement_wit", {"p0": str(v.get("place_name", ""))}), 16, Illustrated.INK)
		nl.name = "NoMarketNotice"
		empty_in.add_child(nl)
		if _claim_open and not cb_items.is_empty() and compact:
			_build_claim_box_panel(ground_col, cb, stale_ro, 0)
		return

	if not access_ok:
		var r_code: String = str(acc.get("reason", "market_embargoed"))
		var msg: String = str(acc.get("message", _t("ui.market.market_closed_to_outsiders")))
		var title_tag: String = _t("ui.market.market_closed") if r_code == "market_closed" else _t("ui.market.market_embargoed")
		_add_notice_banner(ground_col, "EmbargoBanner", "%s — %s" % [title_tag, msg], AMBER_PAPER)

	# Compact mode swaps M5 body cleanly when Claim Box is expanded so M5 is never squeezed!
	if _claim_open and not cb_items.is_empty() and compact:
		_build_claim_box_panel(ground_col, cb, stale_ro, 0)
		return

	# Pinned M6 Selected / Consign Pane (GameWindow.use_side(290) compact / 350 desktop)
	var side_w: int = 290 if compact else 350
	use_side(side_w)
	var side_ground: VBoxContainer = Illustrated.ground(side, 6 if compact else 8)

	match _tab:
		"buy":
			_build_buy_tab(v, ground_col, side_ground, stale_ro, access_ok)
		"sell":
			_build_sell_tab(v, ground_col, side_ground, stale_ro, access_ok)
		"pavilion":
			_build_pavilion_tab(v, ground_col, side_ground, stale_ro, access_ok)
		"auctions":
			_build_auctions_tab(v, ground_col, side_ground, stale_ro, access_ok)


# --- M2 Status Row ---------------------------------------------------------------

func _build_status_row(v: Dictionary, stale_ro: bool) -> void:
	var row := HBoxContainer.new()
	row.name = "StatusRow"
	row.add_theme_constant_override(&"separation", 6 if compact else 10)
	row.custom_minimum_size = Vector2(0, 32)
	header.add_child(row)

	var on_cont: bool = bool(v.get("on_continent", true))
	var pool_bal: float = float(v.get("pool_balance", 0.0))
	var pool_start: float = float(v.get("pool_start_of_season", 0.0))
	var pav: Dictionary = Dictionary(v.get("pavilion", {}))
	var pawn_cap: int = int(pav.get("pawn_season_cap", 0))
	var pawn_rem: int = int(pav.get("pawn_cap_remaining", 0))

	# Commons Pool readout (underlined focusable tooltip stop)
	var pool_lbl := Label.new()
	pool_lbl.name = "PoolReadout"
	pool_lbl.focus_mode = Control.FOCUS_ALL
	pool_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	pool_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pool_lbl.add_theme_font_size_override(&"font_size", 16)
	pool_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	if not on_cont:
		pool_lbl.text = _t("ui.market.pool_direct_purse")
	elif compact:
		pool_lbl.text = _t("ui.market.pool", {"p0": HudReadouts.format_stones(pool_bal, _stone_fmt, false, true)})
	else:
		pool_lbl.text = _t("ui.market.pool", {"p0": HudReadouts.format_stones(pool_bal, _stone_fmt, false, false)})
	pool_lbl.accessibility_name = _t("ui.market.commons_pool", {"p0": (_t("ui.market.direct_purse") if not on_cont else HudReadouts.format_stones_tooltip(pool_bal))})
	var pool_lines: Array[String] = []
	if on_cont:
		pool_lines.append(_t("ui.market.current_balance", {"p0": HudReadouts.format_stones_tooltip(pool_bal)}))
		pool_lines.append(_t("ui.market.season_start_pool", {"p0": HudReadouts.format_stones(pool_start, _stone_fmt)}))
		pool_lines.append(_t("ui.market.seasonal_pawn_cap_remaining_s_s_25", {"p0": HudReadouts.format_stones(pawn_rem, _stone_fmt), "p1": HudReadouts.format_stones(pawn_cap, _stone_fmt)}))
	else:
		pool_lines.append(_t("ui.market.off_continent_direct_purse_settlement_no_reg"))
	TooltipLayer.set_tip(pool_lbl, _with_first_use_hint({
		"id": "market_pool",
		"title": _t("ui.market.commons_pool_liquidity"),
		"fact": HudReadouts.format_stones_tooltip(pool_bal) if on_cont else _t("ui.market.direct_purse"),
		"summary": _t("ui.market.regional_liquidity_backing_local_market_and"),
		"lines": pool_lines,
	}))
	row.add_child(pool_lbl)

	# Clickable Cargo link -> open_requested("inventory", "", "")
	var cw: int = int(v.get("cargo_weight", 0))
	var ccap: int = maxi(1, int(v.get("cargo_capacity", 30)))
	var cargo_btn := Button.new()
	cargo_btn.name = "CargoLinkBtn"
	cargo_btn.theme_type_variation = &"TextButton"
	cargo_btn.custom_minimum_size = Vector2(32, 32)
	cargo_btn.add_theme_font_size_override(&"font_size", 16)
	cargo_btn.text = _t("ui.market.d_d_wt" if compact else "ui.market.cargo_d_d_wt", {"p0": cw, "p1": ccap})
	cargo_btn.accessibility_name = _t("ui.barter.cargo_of_weight_open_inventory", {"p0": cw, "p1": ccap})
	cargo_btn.pressed.connect(func(): open_requested.emit("inventory", "", ""))
	TooltipLayer.set_tip(cargo_btn, {
		"id": "market_cargo",
		"title": _t("ui.barter.cargo_capacity"),
		"fact": _t("ui.barter.wt_wt_free", {"p0": cw, "p1": ccap, "p2": maxi(0, ccap - cw)}),
		"summary": _t("ui.market.click_to_open_inventory_to_equip_a_storage_r"),
	})
	row.add_child(cargo_btn)

	# Spacer pushes right-side controls cleanly
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	# Purse quick readout (desktop only — Z1 already carries purse at compact)
	if not compact:
		var purse_v: float = float(v.get("player_stones", 0))
		var purse_lbl := Label.new()
		purse_lbl.name = "PurseReadout"
		purse_lbl.focus_mode = Control.FOCUS_ALL
		purse_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
		purse_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		purse_lbl.add_theme_font_size_override(&"font_size", 16)
		purse_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
		purse_lbl.text = _t("ui.market.purse", {"p0": HudReadouts.format_stones(purse_v, _stone_fmt)})
		purse_lbl.accessibility_name = _t("ui.market.your_purse", {"p0": HudReadouts.format_stones_tooltip(purse_v)})
		TooltipLayer.set_tip(purse_lbl, {
			"id": "market_purse",
			"title": _t("ui.market.spirit_stones_linh_thach"),
			"fact": HudReadouts.format_stones_tooltip(purse_v),
			"summary": _t("ui.market.single_integer_currency_plain_graded_toggle"),
		})
		row.add_child(purse_lbl)

	# World Economy shortcut -> open_requested("economy", market_id, "")
	var econ_btn := Button.new()
	econ_btn.name = "MarketWorldEconomyBtn"
	econ_btn.custom_minimum_size = Vector2(32, 32)
	econ_btn.add_theme_font_size_override(&"font_size", 16)
	econ_btn.text = _t("ui.economy.title_world") + " ›"
	_style_wood_button(econ_btn, false)
	econ_btn.accessibility_name = _t("ui.economy.title_world")
	econ_btn.pressed.connect(func(): open_requested.emit("economy", str(v.get("market_id", "")), ""))
	TooltipLayer.set_tip(econ_btn, {
		"id": "market_world_economy",
		"title": _t("ui.economy.title_world"),
		"summary": _t("ui.market.world_economy_summary"),
	})
	row.add_child(econ_btn)

	# Plain / Graded quick-toggle
	var fmt_btn := Button.new()
	fmt_btn.name = "StoneFormatToggle"
	fmt_btn.custom_minimum_size = Vector2(76, 32)
	fmt_btn.add_theme_font_size_override(&"font_size", 16)
	fmt_btn.text = _t("ui.barter.graded") if _stone_fmt == "graded" else _t("ui.barter.plain")
	_style_wood_button(fmt_btn, _stone_fmt == "graded")
	fmt_btn.accessibility_name = _t("ui.market.spirit_stone_display_press_to_switch", {"p0": fmt_btn.text})
	fmt_btn.pressed.connect(_on_toggle_stone_format)
	TooltipLayer.set_tip(fmt_btn, {
		"id": "market_stone_format",
		"title": _t("ui.barter.spirit_stone_display_format"),
		"fact": _t("ui.barter.graded_100_tiers") if _stone_fmt == "graded" else _t("ui.barter.plain_grouped_integers"),
		"summary": _t("ui.market.lossless_display_switch_synced_with_game_men"),
	})
	row.add_child(fmt_btn)

	# Conditional Claim (N) pill — strictly hidden when N == 0!
	var cb: Dictionary = Dictionary(v.get("claim_box", {}))
	var cb_n: int = int(cb.get("count", Array(cb.get("items", [])).size()))
	if cb_n > 0:
		var cp := Button.new()
		cp.name = "ClaimPillBtn"
		cp.custom_minimum_size = Vector2(96, 32)
		cp.add_theme_font_size_override(&"font_size", 16)
		cp.text = _t("ui.market.claim", {"p0": cb_n, "p1": "▾" if _claim_open else "▸"})
		_style_wood_button(cp, _claim_open)
		cp.accessibility_name = _t("ui.market.place_claim_box_unclaimed_lots_waiting", {"p0": cb_n, "p1": (", " + _t("ui.market.expanded")) if _claim_open else ""})
		cp.pressed.connect(func(): set_claim_box_open(not _claim_open))
		TooltipLayer.set_tip(cp, {
			"id": "market_claim_pill",
			"title": _t("ui.market.place_claim_box"),
			"fact": _t("ui.market.lots_held_safely_here_never_decays", {"p0": cb_n}),
			"summary": _t("ui.market.collect_won_or_returned_auction_items_anytim") if not stale_ro else _t("ui.market.travel_here_to_collect_held_lots"),
		})
		row.add_child(cp)
		_claim_pill_btn = cp


func _on_toggle_stone_format() -> void:
	var next_mode: String = "plain" if _stone_fmt == "graded" else "graded"
	_stone_fmt = next_mode
	view["spirit_stone_format"] = next_mode
	_announce_polite(_t("ui.barter.spirit_stone_display_set_to_graded_100") if next_mode == "graded" else _t("ui.barter.spirit_stone_display_set_to_plain_integers"))
	setting_changed.emit("spirit_stone_format", next_mode)
	_rebuild()


# --- M3 Tab Bar ------------------------------------------------------------------

func _build_tab_bar(v: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.name = "TabBar"
	row.add_theme_constant_override(&"separation", 4)
	row.custom_minimum_size = Vector2(0, 32)
	header.add_child(row)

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
		["buy", _t("ui.abode.buy") if compact else _t("ui.market.buy", {"p0": buy_n}), _t("ui.market.buy_items", {"p0": buy_n})],
		["sell", _t("ui.barter.sell") if compact else _t("ui.market.sell", {"p0": sell_n}), _t("ui.market.sell_items", {"p0": sell_n})],
		["pavilion", _t("ui.market.pavilion") if compact else _t("ui.market.pavilion_2", {"p0": sc_n}), _t("ui.market.van_bao_lau_pavilion_showcase_items", {"p0": sc_n})],
		["auctions", (_t("ui.market.auctions", {"p0": auc_tag})) if auc_tag != "" else _t("ui.market.auctions_2"), _t("ui.market.periodic_auctions")],
	]
	for spec in specs:
		var tid: String = str(spec[0])
		var active: bool = _tab == tid
		var b := Button.new()
		b.name = "Tab_" + tid
		b.text = str(spec[1])
		b.toggle_mode = true
		b.button_pressed = active
		b.custom_minimum_size = Vector2(68, 32)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override(&"font_size", 16)
		_style_wood_button(b, active)
		b.accessibility_name = "%s%s" % [str(spec[2]), (", " + _t("ui.dao_do.selected")) if active else ""]
		b.pressed.connect(set_tab.bind(tid))
		TooltipLayer.set_tip(b, {"id": "tab_" + tid, "title": str(spec[2]), "summary": _t("ui.barter.switch_tab_ctrl_tab_or_lt_rt")})
		row.add_child(b)
		_tab_buttons[tid] = b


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
		# Single-row inline [Search...] [Category v] <= 34 px
		var srow := HBoxContainer.new()
		srow.name = "CompactSearchRow"
		srow.add_theme_constant_override(&"separation", 6)
		srow.custom_minimum_size = Vector2(0, 32)
		header.add_child(srow)
		srow.add_child(_search)
		srow.add_child(_count)
		_populate_cat_option(present)
		srow.add_child(_cat_option)
	else:
		var srow := HBoxContainer.new()
		srow.name = "SearchRow"
		srow.add_theme_constant_override(&"separation", 8)
		header.add_child(srow)
		srow.add_child(_search)
		srow.add_child(_count)

		var chips := HFlowContainer.new()
		chips.name = "CategoryChips"
		chips.add_theme_constant_override(&"h_separation", 6)
		chips.add_theme_constant_override(&"v_separation", 4)
		header.add_child(chips)

		var all_b := Button.new()
		all_b.name = "CatChip_all"
		all_b.text = _t("ui.inv.all")
		all_b.custom_minimum_size = Vector2(44, 32)
		all_b.add_theme_font_size_override(&"font_size", 16)
		_style_wood_button(all_b, _category == "all")
		all_b.accessibility_name = _t("ui.market.all_categories") + ((", " + _t("ui.dao_do.selected")) if _category == "all" else "")
		all_b.pressed.connect(set_category.bind("all"))
		chips.add_child(all_b)

		for pair in CATEGORY_ORDER:
			var ck: String = str(pair[0])
			if not present.has(ck):
				continue   # Hide absent category chips at >= 1500 px!
			var clbl: String = _t_dyn(str(pair[1]))
			var active: bool = _category == ck
			var cb_btn := Button.new()
			cb_btn.name = "CatChip_" + ck
			cb_btn.text = clbl
			cb_btn.custom_minimum_size = Vector2(44, 32)
			cb_btn.add_theme_font_size_override(&"font_size", 16)
			_style_wood_button(cb_btn, active)
			cb_btn.accessibility_name = "%s%s" % [clbl, (", " + _t("ui.dao_do.selected")) if active else ""]
			cb_btn.pressed.connect(set_category.bind(ck))
			chips.add_child(cb_btn)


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
		_cat_option.add_item(_t_dyn(str(pair[1])), idx)
		if _category == ck:
			sel_idx = idx
	_cat_option.set_meta(&"cat_keys", keys)
	_cat_option.select(sel_idx)


func _on_cat_option_selected(index: int) -> void:
	var keys: Array = Array(_cat_option.get_meta(&"cat_keys", ["all"]))
	if index >= 0 and index < keys.size():
		set_category(str(keys[index]))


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
	var inset_col: VBoxContainer = Illustrated.inset(parent, _t("ui.market.place_claim_box_safe_never_decays"))
	inset_col.get_parent().name = "ClaimBoxInset"
	var place_id: String = str(cb.get("place_id", view.get("place_id", "")))
	var cw: int = int(cb.get("cargo_weight", view.get("cargo_weight", 0)))
	var ccap: int = maxi(1, int(cb.get("cargo_capacity", view.get("cargo_capacity", 30))))
	var free_wt: int = maxi(0, ccap - cw)
	var items: Array = Array(cb.get("items", []))

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override(&"separation", 8)
	inset_col.add_child(top_bar)
	var head_lbl := _paper_label(_t("ui.market.cargo_headroom_wt_free_wt", {"p0": free_wt, "p1": cw, "p2": ccap}), 16, Illustrated.INK)
	head_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(head_lbl)

	var fit_ids: Array = []
	var rem_wt: int = free_wt
	for raw_it in items:
		if raw_it is Dictionary:
			var wt_i: int = int((raw_it as Dictionary).get("weight_unit", 1)) * maxi(1, int((raw_it as Dictionary).get("qty", 1)))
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
	var all_btn := _make_action_btn(_t("ui.market.collect_all_fitting"), "CollectAllClaimBtn", top_bar, collect_all_why, compact)
	all_btn.custom_minimum_size = Vector2(128, 32)
	all_btn.pressed.connect(func(): action_requested.emit("collect_claim_box", [place_id, fit_ids]))

	if compact:
		var back_btn := Button.new()
		back_btn.name = "CloseClaimBoxBtn"
		back_btn.text = _t("ui.market.back_to_market")
		back_btn.custom_minimum_size = Vector2(96, 32)
		back_btn.add_theme_font_size_override(&"font_size", 16)
		_style_wood_button(back_btn, false)
		back_btn.pressed.connect(func(): set_claim_box_open(false))
		top_bar.add_child(back_btn)

	var list_host: VBoxContainer = inset_col
	if max_scroll_h > 0:
		var sc := ScrollContainer.new()
		sc.name = "ClaimBoxScroll"
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.custom_minimum_size = Vector2(0, mini(max_scroll_h, maxi(44, items.size() * 40)))
		inset_col.add_child(sc)
		list_host = VBoxContainer.new()
		list_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list_host.add_theme_constant_override(&"separation", 3)
		sc.add_child(list_host)

	for raw_it in items:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var iid: String = str(it.get("id", ""))
		var wt: int = int(it.get("weight_unit", 1)) * maxi(1, int(it.get("qty", 1)))
		var r := HBoxContainer.new()
		r.name = "ClaimRow_" + iid
		r.add_theme_constant_override(&"separation", 8)
		list_host.add_child(r)

		r.add_child(_make_item_icon(str(it.get("icon", "")), int(it.get("rarity", 1)), 36, it))
		var info := _paper_label("%s  ·  %d wt" % [str(it.get("name", iid)), wt], 16, _rarity_colour(int(it.get("rarity", 1)), "paper"))
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(info)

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
			var inv_l := Button.new()
			inv_l.name = "ClaimInventoryLink_" + iid
			inv_l.theme_type_variation = &"TextButton"
			inv_l.custom_minimum_size = Vector2(32, 32)
			inv_l.add_theme_font_size_override(&"font_size", 16)
			inv_l.text = _t("ui.barter.inventory")
			inv_l.pressed.connect(func(): open_requested.emit("inventory", "", ""))
			r.add_child(inv_l)


# --- Tab 1: Buy ------------------------------------------------------------------

func _build_buy_tab(v: Dictionary, body_col: VBoxContainer, side_col: VBoxContainer, stale_ro: bool, access_ok: bool) -> void:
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
		var group: Array = by_cat[ck]
		if group.is_empty():
			continue
		any_shown = true
		var sec: VBoxContainer = section_in(body_col, "buy_" + ck, "%s (%d)" % [_t_dyn(str(pair[1])), group.size()])
		for raw_it in group:
			var it: Dictionary = raw_it as Dictionary
			var iid: String = str(it.get("id", ""))
			var badges: Array[String] = []
			if bool(it.get("shelf_protected", false)):
				badges.append(_t("ui.market.rule_18"))
			if bool(it.get("is_raw", false)):
				badges.append(_t("ui.market.raw_pool"))
			var sub_k: String = str(SUB_KIND_LABELS.get(str(it.get("kind", "")), ""))
			if sub_k != "":
				badges.append(_t_dyn(sub_k))
			var orig_m: String = str(it.get("origin_market", ""))
			if orig_m != "":
				badges.append(_t("ui.market.origin", {"p0": orig_m}))
			var btn: Button = _build_item_list_row(sec, it, "buy", int(it.get("price", 0)), badges, true)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == iid and (_selected_bucket == "buy" or _selected_bucket == ""):
				picked = it

	if not any_shown:
		var emp: VBoxContainer = Illustrated.inset(body_col, _t("ui.market.tier_1_stalls"))
		var msg: String = _t("ui.market.no_items_match_this_filter") if _category != "all" else _t("ui.market.no_goods_on_stall_this_season")
		emp.add_child(_paper_label(msg, 16, Illustrated.INK))
		if _category != "all":
			var reset_b := Button.new()
			reset_b.name = "ShowAllCategoriesBtn"
			reset_b.text = _t("ui.market.show_all")
			reset_b.custom_minimum_size = Vector2(96, 32)
			reset_b.add_theme_font_size_override(&"font_size", 16)
			_style_wood_button(reset_b, false)
			reset_b.pressed.connect(set_category.bind("all"))
			emp.add_child(reset_b)

	_on_search_changed(_search.text)
	_build_buy_selected_pane(v, side_col, picked, stale_ro, access_ok)


func _build_buy_selected_pane(v: Dictionary, side_col: VBoxContainer, it: Dictionary, stale_ro: bool, access_ok: bool) -> void:
	var box: VBoxContainer = Illustrated.inset(side_col, _t("ui.focus.selected"))
	box.name = "SelectedPane"
	box.add_theme_constant_override(&"separation", 3 if compact else 4)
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
	_add_breakdown_row(box, _t("ui.market.unit") if compact else _t("ui.market.unit_price"), unit_p, bd, extra_notes, "BuyUnitPriceBreakdown")

	if str(it.get("kind", "")) == "cong_phap":
		box.add_child(_paper_label(_t_dyn(MANUAL_RESALE_WARN), 16, AMBER_PAPER))

	# Bulk steppers: HFlowContainer (2 rows inside 290 px), HIDDEN when stack.qty == 1!
	if stock_qty > 1:
		_add_bulk_stepper_cluster(box, stock_qty, func(new_q: int):
			_qty = clampi(new_q, 1, stock_qty)
			_armed = {}
			_rebuild())

	if compact:
		box.add_child(_paper_label(_t("ui.market.total_s_d_wt_d_d_wt", {"p0": HudReadouts.format_stones(total_p, _stone_fmt), "p1": total_wt, "p2": cw + total_wt, "p3": ccap}), 16, Illustrated.INK))
	else:
		box.add_child(_paper_label(_t("ui.market.total_wt", {"p0": HudReadouts.format_stones(total_p, _stone_fmt), "p1": total_wt}), 16, Illustrated.INK))
		box.add_child(_paper_label(_t("ui.market.after_s_d_d_wt", {"p0": HudReadouts.format_stones(purse - total_p, _stone_fmt), "p1": cw + total_wt, "p2": ccap}), 16, Illustrated.GILT))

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

	var lbl_buy: String = _t("ui.market.buy_2", {"p0": _qty, "p1": HudReadouts.format_stones(total_p, _stone_fmt)}) if _qty > 1 else _t("ui.market.buy", {"p0": HudReadouts.format_stones(total_p, _stone_fmt)})
	var b: Button = _make_action_btn(lbl_buy, "BuyCommitBtn", box, why, true)
	b.pressed.connect(func(): action_requested.emit("buy_bulk", [place_id, iid, _qty]))
	_side_first_btn = b
	_add_inline_refusal_note(box, why, cargo_short > 0 and not stale_ro and not locked and access_ok)


# --- Tab 2: Sell -----------------------------------------------------------------

func _build_sell_tab(v: Dictionary, body_col: VBoxContainer, side_col: VBoxContainer, stale_ro: bool, access_ok: bool) -> void:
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

	# Dedicated Phù Bảo Private Collector Offer card
	if not phu_baos.is_empty():
		var pb_sec: VBoxContainer = section_in(body_col, "sell_phu_bao_collector", _t("ui.market.phu_bao_private_collector_0_60"))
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
		var group: Array = regular[ck]
		if group.is_empty():
			continue
		any_shown = true
		var sec: VBoxContainer = section_in(body_col, "sell_" + ck, "%s (%d)" % [_t_dyn(str(pair[1])), group.size()])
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
	return badges


func _build_sell_selected_pane(v: Dictionary, side_col: VBoxContainer, it: Dictionary, is_collector: bool, stale_ro: bool, access_ok: bool) -> void:
	var box: VBoxContainer = Illustrated.inset(side_col, _t("ui.market.collector_offer") if is_collector else _t("ui.focus.selected"))
	box.name = "SelectedPane"
	if it.is_empty():
		box.add_child(_paper_label(_t("ui.market.select_an_item_to_inspect_its_sell_price_and"), 16, Illustrated.INK))
		return

	var iid: String = str(it.get("id", ""))
	var stock_qty: int = maxi(1, int(it.get("qty", 1)))
	if is_collector:
		_qty = 1
	else:
		_qty = clampi(_qty, 1, stock_qty)
	var wt_unit: int = maxi(0, int(it.get("weight_unit", 0)))
	var unit_p: int = maxi(0, int(it.get("collector_offer", it.get("price", 0)))) if is_collector else maxi(0, int(it.get("price", 0)))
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
	var inner: Dictionary = Dictionary(it.get("item", {}))
	var is_raw: bool = bool(it.get("is_raw", str(it.get("kind", "")) in ["herb", "material"]))
	var is_t2: bool = bool(it.get("is_non_fungible", false))
	var place_id: String = str(v.get("place_id", ""))

	_add_selected_item_header(box, it, stock_qty, wt_unit)
	var bd: Dictionary = Dictionary(it.get("collector_breakdown", it.get("breakdown", {}))) if is_collector else Dictionary(it.get("breakdown", {}))
	_add_breakdown_row(box, _t("ui.market.collector_offer") if is_collector else _t("ui.market.unit_price"), unit_p, bd, _item_extra_tooltip_notes(it, false), "SellUnitPriceBreakdown")

	if not is_collector and stock_qty > 1 and not is_t2:
		_add_bulk_stepper_cluster(box, stock_qty, func(new_q: int):
			_qty = clampi(new_q, 1, stock_qty)
			_armed = {}
			_rebuild())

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
				triggers.append(_t("ui.market.pool_can_pay_s_of_s_forfeit_s", {"p0": HudReadouts.format_stones(payout, _stone_fmt), "p1": HudReadouts.format_stones(total_offer, _stone_fmt), "p2": HudReadouts.format_stones(shortfall, _stone_fmt)}))
		elif pool_floor < total_offer:
			why = _t("ui.market.pool_cannot_pay_lower_qty_or_visit_a_larger", {"p0": HudReadouts.format_stones(total_offer, _stone_fmt)})

	if bool(it.get("is_natal", false)):
		var ns: int = int(it.get("natal_seasons", 0))
		var npct: float = float(it.get("natal_bonus_pct", float(ns) * 0.5))
		triggers.append(_t("ui.market.breaks_natal_bond_seasons_permanently_lost_0", {"p0": ns, "p1": ("%.1f" % (npct))}))

	if shortfall > 0:
		box.add_child(_paper_label(_t("ui.market.payout_today_s_shortfall_s", {"p0": HudReadouts.format_stones(payout, _stone_fmt), "p1": HudReadouts.format_stones(shortfall, _stone_fmt)}), 16, AMBER_PAPER))
	else:
		box.add_child(_paper_label(_t("ui.market.payout_wt", {"p0": HudReadouts.format_stones(payout, _stone_fmt), "p1": wt_unit * _qty}), 16, Illustrated.INK))

	var act_name: String = "sell_phu_bao_collector" if is_collector else "sell_bulk"
	var act_args: Array = [place_id, iid, {"confirm_shortfall": true, "confirm_natal": true, "confirmed": true}] if is_collector else [place_id, iid, _qty, {"confirm_shortfall": true, "confirm_natal": true, "confirmed": true}]
	var btn_name: String = "SellCollectorBtn" if is_collector else "SellCommitBtn"
	var btn_txt: String = (_t("ui.market.sell_to_collector", {"p0": HudReadouts.format_stones(payout, _stone_fmt)})) if is_collector else (
		(_t("ui.market.sell_2", {"p0": _qty, "p1": HudReadouts.format_stones(payout, _stone_fmt)})) if _qty > 1 else (_t("ui.market.sell", {"p0": HudReadouts.format_stones(payout, _stone_fmt)})))

	if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == btn_name:
		_render_confirm_in_place(box)
	else:
		var b: Button = _make_action_btn(btn_txt, btn_name, box, why, true)
		if triggers.is_empty():
			b.pressed.connect(func(): action_requested.emit(act_name, act_args))
		else:
			b.pressed.connect(_arm_confirm.bind(act_name, act_args, triggers, _t("ui.market.confirm_sell"), btn_name))
		_side_first_btn = b
		_add_inline_refusal_note(box, why, false)


# --- Tab 3: Pavilion (Vạn Bảo Lâu) ----------------------------------------------

func _build_pavilion_tab(v: Dictionary, body_col: VBoxContainer, side_col: VBoxContainer, stale_ro: bool, access_ok: bool) -> void:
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
	var sub_txt: String = _t("ui.market.seasonal_pawn_cap_remaining_s_s_25_of_start", {"p0": HudReadouts.format_stones(pawn_rem, _stone_fmt), "p1": HudReadouts.format_stones(pawn_cap, _stone_fmt), "p2": sc_items.size(), "p3": sc_max}) if on_cont else _t("ui.market.off_continent_pavilion_direct_purse_no_seaso", {"p0": sc_items.size(), "p1": sc_max})
	var sub_lbl := _paper_label(sub_txt, 16, Illustrated.INK)
	sub_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.add_child(sub_lbl)

	var picked: Dictionary = {}
	var picked_mode: String = ""

	# Showcase Section
	var sc_sec: VBoxContainer = section_in(body_col, "pavilion_showcase", _t("ui.market.van_bao_lau_appraised_showcase_1_80_appraisa"))
	sc_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if sc_max <= 0:
		var dest_nm: String = vault_dest if vault_dest != "" else _t("ui.market.regional_hub")
		var vnote := _paper_label(_t("ui.market.n_0_showcase_slots_here_pawned_treasures_for", {"p0": dest_nm}), 16, Illustrated.INK)
		vnote.name = "VaultForwardNotice"
		vnote.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc_sec.add_child(vnote)
	elif sc_items.is_empty():
		var sc_empty := _paper_label(_t("ui.market.no_showcase_curiosities_on_display_this_year"), 16, Illustrated.INK)
		sc_empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc_sec.add_child(sc_empty)
	else:
		for raw_s in sc_items:
			if not (raw_s is Dictionary):
				continue
			var s_it: Dictionary = raw_s as Dictionary
			var sid: String = str(s_it.get("id", ""))
			var src_tag: String = _t("ui.market.pawned") if str(s_it.get("pavilion_source", "auto")) == "pawned" else _t("ui.market.curated")
			var badges: Array[String] = [src_tag]
			if str(s_it.get("kind", "")) == "cong_phap":
				badges.append("0.55× Resale")
			var btn: Button = _build_item_list_row(sc_sec, s_it, "showcase", int(s_it.get("price", 0)), badges, true)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == sid and _selected_bucket == "showcase":
				picked = s_it
				picked_mode = "showcase"

	# Instant Pawn Desk Section
	var pw_sec: VBoxContainer = section_in(body_col, "pavilion_pawn", _t("ui.market.instant_pawn_desk_your_tier_2_items_0_55_qty"))
	pw_sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if pawn_items.is_empty():
		var pw_empty := _paper_label(_t("ui.market.you_carry_no_tier_2_treasures_eligible_for_t"), 16, Illustrated.INK)
		pw_empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pw_sec.add_child(pw_empty)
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


func _build_pavilion_selected_pane(v: Dictionary, side_col: VBoxContainer, it: Dictionary, mode: String, stale_ro: bool, access_ok: bool) -> void:
	var title: String = _t("ui.market.selected_showcase") if mode == "showcase" else (_t("ui.market.selected_pawn_offer") if mode == "pawn" else _t("ui.focus.selected"))
	var box: VBoxContainer = Illustrated.inset(side_col, title)
	box.name = "SelectedPane"
	box.add_theme_constant_override(&"separation", 3)
	if it.is_empty():
		box.add_child(_paper_label(_t("ui.market.select_a_showcase_curiosity_or_tier_2_treasu"), 16, Illustrated.INK))
		return

	var iid: String = str(it.get("id", ""))
	var place_id: String = str(v.get("place_id", ""))
	var v_app: int = int(it.get("v_appraised", 0))
	var bd: Dictionary = Dictionary(it.get("breakdown", {}))
	_add_selected_item_header(box, it, int(it.get("qty", 1)), int(it.get("weight_unit", 0)))
	box.add_child(_paper_label(_t("ui.market.appraisal_v", {"p0": HudReadouts.format_stones(v_app, _stone_fmt)}), 16, Illustrated.INK))

	if mode == "showcase":
		var price: int = int(it.get("price", 0))
		var pawn_est: int = maxi(1, int(floor(float(v_app) * 0.55)))
		_add_breakdown_row(box, _t("ui.market.showcase_1_80"), price, bd, _item_extra_tooltip_notes(it, true), "ShowcasePriceBreakdown")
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
			_t("ui.market.showcase_buy_costs_1_80_s_vs_0_55_instant_pa", {"p0": HudReadouts.format_stones(price, _stone_fmt), "p1": HudReadouts.format_stones(pawn_est, _stone_fmt)}),
		]
		if str(it.get("kind", "")) == "cong_phap":
			triggers.append("• " + _t_dyn(MANUAL_RESALE_WARN))

		if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "BuyShowcaseBtn":
			_render_confirm_in_place(box)
		else:
			var b: Button = _make_action_btn(_t("ui.market.buy_showcase", {"p0": HudReadouts.format_stones(price, _stone_fmt)}), "BuyShowcaseBtn", box, why, true)
			b.pressed.connect(_arm_confirm.bind("buy_showcase", [place_id, iid, true], triggers, _t("ui.market.confirm_buy"), "BuyShowcaseBtn"))
			_side_first_btn = b
			_add_inline_refusal_note(box, why, cargo_short > 0 and not stale_ro and not locked and access_ok)
		return

	# Pawn mode
	var offer_raw: int = int(it.get("offer_raw", 0))
	var capped_offer: int = int(it.get("capped_offer", offer_raw))
	var is_capped: bool = bool(it.get("is_capped", false))
	var shortfall: int = int(it.get("shortfall", maxi(0, offer_raw - capped_offer)))
	var inner: Dictionary = Dictionary(it.get("item", {}))
	var is_forb_out: bool = bool(it.get("is_forbidden_outside", false))
	var has_bm_bonus: bool = is_forb_out and not bool(inner.get("shelf_origin", false)) and not bool(inner.get("market_bought", false))
	var rate_lbl: String = _t("ui.market.black_market_pawn_0_825") if has_bm_bonus else _t("ui.market.pawn_0_55")
	_add_breakdown_row(box, rate_lbl, offer_raw, bd, _item_extra_tooltip_notes(it, false), "PawnPriceBreakdown")

	if bool(it.get("will_split", false)) or int(it.get("qty", 1)) > 1:
		box.add_child(_paper_label(_t("ui.market.stack_split_pawns_exactly_qty_1_unit"), 16, Illustrated.INK))

	if is_capped and shortfall > 0:
		box.add_child(_paper_label(_t("ui.market.payout_s_shortfall_s", {"p0": HudReadouts.format_stones(capped_offer, _stone_fmt), "p1": HudReadouts.format_stones(shortfall, _stone_fmt)}), 16, AMBER_PAPER))
	else:
		box.add_child(_paper_label(_t("ui.market.payout_today", {"p0": HudReadouts.format_stones(capped_offer, _stone_fmt)}), 16, Illustrated.INK))

	if is_forb_out:
		box.add_child(_paper_label(_t("ui.market.dest_black_market_absorbed_no_showcase"), 16, AMBER_PAPER))
	else:
		var sc_max: int = int(Dictionary(v.get("pavilion", {})).get("showcase_slot_max", 0))
		box.add_child(_paper_label(_t("ui.market.dest_showcase_held_2y") if sc_max > 0 else _t("ui.market.dest_regional_hub_vault_held_2y"), 16, Illustrated.GILT))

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
		triggers.append(_t("ui.market.breaks_natal_bond_seasons_lost", {"p0": ns, "p1": ("%.1f" % (npct))}))
	var is_unq: bool = bool(inner.get("unique", false)) or str(inner.get("named", "")) != "" or warns.has("unique")
	if is_unq:
		triggers.append(_t("ui.market.unique_heirloom_pawned_re_buy_costs_1_80"))
	if is_capped and shortfall > 0:
		triggers.append(_t("ui.market.pool_cap_pay_s_of_s_forfeit_s", {"p0": HudReadouts.format_stones(capped_offer, _stone_fmt), "p1": HudReadouts.format_stones(offer_raw, _stone_fmt), "p2": HudReadouts.format_stones(shortfall, _stone_fmt)}))
	if is_forb_out:
		var rate_s: String = "0.825×" if has_bm_bonus else "0.55×"
		triggers.append(_t("ui.market.sect_forbidden_legacy_arms_40_standing", {"p0": rate_s}))

	var cflags := {
		"confirm_natal": true,
		"confirm_unique": true,
		"confirm_shortfall": true,
		"confirm_forbidden": true,
		"confirmed": true,
	}
	if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "PawnCommitBtn":
		_render_confirm_in_place(box)
	else:
		var b: Button = _make_action_btn(_t("ui.market.pawn", {"p0": HudReadouts.format_stones(capped_offer, _stone_fmt)}), "PawnCommitBtn", box, why, true)
		if triggers.is_empty():
			b.pressed.connect(func(): action_requested.emit("pawn_item", [place_id, iid, cflags]))
		else:
			b.pressed.connect(_arm_confirm.bind("pawn_item", [place_id, iid, cflags], triggers, _t("ui.market.confirm_pawn"), "PawnCommitBtn"))
		_side_first_btn = b
		_add_inline_refusal_note(box, why, false)


# --- Tab 4: Auctions (Đấu Giá Hội) ----------------------------------------------

func _build_auctions_tab(v: Dictionary, body_col: VBoxContainer, side_col: VBoxContainer, stale_ro: bool, access_ok: bool) -> void:
	var aucs: Array = Array(v.get("auctions", []))
	var local_auc: Dictionary = aucs[0] as Dictionary if (not aucs.is_empty() and aucs[0] is Dictionary) else {}
	var auc_detail: Dictionary = Dictionary(v.get("auction_detail", {}))
	if auc_detail.is_empty() and not local_auc.is_empty():
		auc_detail = local_auc

	# Local Auction Card
	var lsec: VBoxContainer = section_in(body_col, "auction_local", _t("ui.market.periodic_auction_au_gia_hoi"))
	if local_auc.is_empty():
		lsec.add_child(_paper_label(_t("ui.market.no_local_auction_scheduled_within_4_seasons"), 16, Illustrated.INK))
	else:
		var aid: String = str(local_auc.get("id", ""))
		var ast: String = str(local_auc.get("status", "announced"))
		var s_rem: int = int(local_auc.get("seasons_until_fire", 0))
		var lot_cnt: int = int(local_auc.get("lot_count", Array(auc_detail.get("lots", [])).size()))
		if ast == "open":
			lsec.add_child(_paper_label(_t("ui.market.status_open_season_t_lots", {"p0": lot_cnt}), 16, Illustrated.INK))
			var warn_t := _paper_label(_t("ui.market.warning_ending_season_t_before_concluding_wi"), 16, AMBER_PAPER)
			warn_t.name = "EndOfTWarning"
			lsec.add_child(warn_t)
			var a_why: String = ""
			if stale_ro:
				a_why = _t("ui.market.not_at_this_settlement_read_only")
			elif not access_ok:
				a_why = str(Dictionary(v.get("access", {})).get("message", _t("ui.market.market_access_restricted")))
			elif locked:
				a_why = _t("ui.window.locked_event_waits")
			var abtn: Button = _make_action_btn(_t("ui.market.attend_auction_0_seasons_full_screen"), "AttendAuctionBtn", lsec, a_why, true)
			abtn.pressed.connect(func(): action_requested.emit("auction_enter", [aid]))
			_attend_btn = abtn
		else:
			lsec.add_child(_paper_label(_t("ui.market.status_announced_fires_in_season_s_t_lots", {"p0": s_rem, "p1": s_rem, "p2": lot_cnt}), 16, Illustrated.INK))
			lsec.add_child(_paper_label(_t("ui.market.consignment_open_through_t1_max_player_lots", {"p0": int(auc_detail.get("consign_max_lots", 2))}), 16, Illustrated.GILT))

		# Catalog Preview
		var lots: Array = Array(auc_detail.get("lots", []))
		if not lots.is_empty():
			var csec: VBoxContainer = section_in(body_col, "auction_catalog", _t("ui.market.catalog_preview_lots", {"p0": lots.size()}))
			for i in lots.size():
				var lot: Dictionary = lots[i] as Dictionary
				var lrow := HBoxContainer.new()
				lrow.add_theme_constant_override(&"separation", 8)
				csec.add_child(lrow)
				var is_yours: bool = bool(lot.get("is_player_consignor", false))
				var src_s: String = _t("ui.market.yours") if is_yours else (_t("ui.market.house") if str(lot.get("source", "")) == "house" else _t("ui.barter.npc"))
				var ltext: String = _t("ui.market.lot_d_s_s_res_s", {"p0": i + 1, "p1": src_s, "p2": str(lot.get("name", lot.get("item_id", ""))), "p3": HudReadouts.format_stones(float(lot.get("reserve", 0)), _stone_fmt)})
				var llbl := _paper_label(ltext, 16, _rarity_colour(int(lot.get("rarity", 1)), "paper"))
				llbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				llbl.focus_mode = Control.FOCUS_ALL
				llbl.mouse_filter = Control.MOUSE_FILTER_STOP
				var lot_lines: Array[String] = [
					_t("ui.market.appraisal_v", {"p0": HudReadouts.format_stones(float(lot.get("v_appraised", 0)), _stone_fmt)}),
					_t("ui.auction.opening_reserve", {"p0": HudReadouts.format_stones(float(lot.get("reserve", 0)), _stone_fmt)}),
				]
				if str(lot.get("kind", "")) == "cong_phap":
					lot_lines.append(_t_dyn(MANUAL_RESALE_WARN))
				if is_yours:
					lot_lines.append(_t("ui.market.escrow_locked_2_deposit", {"p0": HudReadouts.format_stones(float(lot.get("reserved_listing_fee", lot.get("listing_fee", 0))), _stone_fmt)}))
				TooltipLayer.set_tip(llbl, {
					"id": "auc_lot_" + str(lot.get("lot_id", i)),
					"title": str(lot.get("name", "")),
					"fact": "[%s] · %s" % [src_s, HudReadouts.format_stones(float(lot.get("reserve", 0)), _stone_fmt)],
					"lines": lot_lines,
				})
				lrow.add_child(llbl)
				if is_yours and ast == "announced":
					var c_why: String = _t("ui.market.not_at_this_settlement") if stale_ro else (_t("ui.window.locked_event_waits") if locked else "")
					var liid: String = str(lot.get("item_id", ""))
					var cbtn: Button = _make_action_btn(_t("ui.dao_do.cancel"), "CancelConsign_" + liid, lrow, c_why, false)
					cbtn.pressed.connect(func(): action_requested.emit("cancel_auction_consignment", [aid, liid]))

	# Regional Calendar
	var cal: Array = Array(v.get("regional_auctions", []))
	var rsec: VBoxContainer = section_in(body_col, "auction_calendar", _t("ui.market.regional_auction_calendar_next_4_seasons"))
	if cal.is_empty():
		rsec.add_child(_paper_label(_t("ui.market.no_other_regional_auctions_announced_within"), 16, Illustrated.GILT))
	else:
		for raw_c in cal:
			if raw_c is Dictionary:
				var cd: Dictionary = raw_c as Dictionary
				var tag_t: String = _t("ui.market.open_2") if str(cd.get("status", "")) == "open" else "T−%d" % int(cd.get("seasons_until_fire", 0))
				rsec.add_child(_paper_label("• %s — %s (%d lots)" % [str(cd.get("place_name", "")), tag_t, int(cd.get("lot_count", 0))], 16, Illustrated.INK))

	# M6 Consign Lot Pane
	_build_consign_pane(v, side_col, local_auc, auc_detail, stale_ro, access_ok)


func _build_consign_pane(v: Dictionary, side_col: VBoxContainer, local_auc: Dictionary, auc_detail: Dictionary, stale_ro: bool, access_ok: bool) -> void:
	var c_used: int = int(auc_detail.get("consign_count", 0))
	var c_max: int = maxi(1, int(auc_detail.get("consign_max_lots", 2)))
	var box: VBoxContainer = Illustrated.inset(side_col, _t("ui.market.consign_lot_used", {"p0": c_used, "p1": c_max}))
	box.name = "ConsignPane"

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
			var is_sel: bool = (_selected_bucket == "consign" and _selected_id == pid)
			if is_sel:
				picked = pd
			var rb := Button.new()
			rb.name = "ConsignCand_" + pid
			rb.text = "%s (%s)" % [str(pd.get("name", pid)), HudReadouts.format_stones(float(pd.get("v_appraised", 0)), _stone_fmt)]
			rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			rb.custom_minimum_size = Vector2(0, 32)
			rb.add_theme_font_size_override(&"font_size", 16)
			_style_wood_button(rb, is_sel)
			rb.pressed.connect(select_item.bind(pid, "consign"))
			box.add_child(rb)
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

	box.add_child(_paper_label(_t("ui.market.appraisal_v", {"p0": HudReadouts.format_stones(v_app, _stone_fmt)}), 16, Illustrated.INK))
	if int(picked.get("qty", 1)) > 1:
		box.add_child(_paper_label(_t("ui.market.stack_split_consigns_qty_1_unit"), 16, Illustrated.GILT))

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override(&"separation", 6)
	box.add_child(res_row)
	res_row.add_child(_paper_label(_t("ui.auction.reserve"), 16, Illustrated.INK))
	var sp := SpinBox.new()
	sp.name = "ReserveSpinBox"
	sp.min_value = deposit
	sp.max_value = max_res
	sp.step = maxi(1, int(floor(float(v_app) * 0.05)))
	sp.value = _reserve_amt
	sp.custom_minimum_size = Vector2(120, 32)
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.accessibility_name = _t("ui.market.auction_reserve_price")
	sp.value_changed.connect(_on_reserve_changed)
	res_row.add_child(sp)
	_reserve_spin = sp

	var cap_ratio: float = effective_npc_cap_ratio(inner)
	var cap_limit: int = int(floor(cap_ratio * float(v_app)))
	var over_cap: bool = _reserve_amt > cap_limit
	var warn_cap := _paper_label(
		_t("ui.market.above_maximum_npc_bidding_cap_likely_unsold", {"p0": HudReadouts.format_stones(cap_limit, _stone_fmt)}),
		16,
		AMBER_PAPER
	)
	warn_cap.name = "OverCapReserveWarning"
	warn_cap.visible = over_cap
	box.add_child(warn_cap)

	var dep_terms := _paper_label(
		_t("ui.market.deposit_2_2_deposit_now_credited_to_10_fee_i", {"p0": HudReadouts.format_stones(deposit, _stone_fmt)}),
		16,
		Illustrated.GILT
	)
	dep_terms.name = "AuctionDepositTerms"
	box.add_child(dep_terms)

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
		_t("ui.market.escrows_2_deposit_until_fire_season_t_credit", {"p0": HudReadouts.format_stones(deposit, _stone_fmt)}),
	]
	if over_cap:
		triggers.append(_t("ui.market.reserve_s_exceeds_max_npc_cap_s_high_risk_of", {"p0": HudReadouts.format_stones(_reserve_amt, _stone_fmt), "p1": HudReadouts.format_stones(cap_limit, _stone_fmt)}))
	if bool(picked.get("is_natal", false)) or Array(picked.get("warnings", [])).has("natal"):
		triggers.append(_t("ui.market.breaks_natal_bond_immediately_at_consignment"))
	if bool(picked.get("is_forbidden_outside", false)):
		triggers.append(_t("ui.market.sect_forbidden_legacy_arms_40_standing_2"))

	var cflags := {"confirm_natal": true, "confirm_forbidden": true, "confirmed": true}
	if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "ConsignCommitBtn":
		_render_confirm_in_place(box)
	else:
		var b: Button = _make_action_btn(_t("ui.market.consign_lot_deposit", {"p0": HudReadouts.format_stones(deposit, _stone_fmt)}), "ConsignCommitBtn", box, why, true)
		b.pressed.connect(_arm_confirm.bind("consign_auction_item", [aid, iid, _reserve_amt, cflags], triggers, _t("ui.market.confirm_consign"), "ConsignCommitBtn"))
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
				w.text = _t("ui.market.above_maximum_npc_bidding_cap_likely_unsold", {"p0": HudReadouts.format_stones(cap_limit, _stone_fmt)})
				w.visible = _reserve_amt > cap_limit
				break


# --- Shared Row, Header, Stepper, Breakdown, & Confirm Builders ------------------

func _build_item_list_row(parent: Control, it: Dictionary, bucket: String, price: int, badges: Array[String], is_buy_channel: bool) -> Button:
	var iid: String = str(it.get("id", ""))
	var row_key: String = "%s:%s" % [bucket, iid]
	var selected: bool = (_selected_id == iid and _selected_bucket == bucket)
	var rarity: int = int(it.get("rarity", 1))
	var rword: String = _rarity_word(rarity)
	var name_s: String = str(it.get("name", iid))
	var qty: int = maxi(1, int(it.get("qty", 1)))

	var b := Button.new()
	b.name = "MarketRow_%s_%s" % [bucket, iid]
	b.clip_contents = true
	b.custom_minimum_size = Vector2(0, 56 if compact else 64)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var edge: Color = Color("#C9A25A") if selected else Color(Illustrated.BRASS_DIM, 0.72)
	var bg_norm: Color = ROW_PAPER_SEL if selected else ROW_PAPER
	var sb_n := Illustrated.box(bg_norm, edge, 2 if selected else 1, 6.0, 3)
	var sb_h := Illustrated.box(Color("#EFE4C6"), Illustrated.BRASS, 2 if selected else 1, 6.0, 3)
	b.add_theme_stylebox_override(&"normal", sb_n)
	b.add_theme_stylebox_override(&"hover", sb_h)
	b.add_theme_stylebox_override(&"pressed", sb_h)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))

	var hbox := HBoxContainer.new()
	hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 6
	hbox.offset_right = -6
	hbox.offset_top = 4
	hbox.offset_bottom = -4
	hbox.add_theme_constant_override(&"separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hbox)

	hbox.add_child(_make_item_icon(str(it.get("icon", "")), rarity, 46 if compact else 54, it))

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.add_theme_constant_override(&"separation", 2)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(mid)

	var title_s: String = ("%s ×%d" % [name_s, qty]) if qty > 1 else name_s
	var nm_lbl := Label.new()
	nm_lbl.name = "RowName"
	nm_lbl.text = title_s
	nm_lbl.add_theme_font_size_override(&"font_size", 16)
	nm_lbl.add_theme_color_override(&"font_color", _rarity_colour(rarity, "paper"))
	nm_lbl.clip_text = true
	nm_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(nm_lbl)

	var meta_flow := HFlowContainer.new()
	meta_flow.add_theme_constant_override(&"h_separation", 6)
	meta_flow.add_theme_constant_override(&"v_separation", 2)
	meta_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(meta_flow)

	var sub_lbl := Label.new()
	sub_lbl.text = "%s · T%d" % [rword, int(it.get("tier", 0))]
	sub_lbl.add_theme_font_size_override(&"font_size", 16)
	sub_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_flow.add_child(sub_lbl)

	for bg_txt in badges:
		meta_flow.add_child(_make_status_pill(bg_txt))

	var p_lbl := Label.new()
	p_lbl.name = "RowPrice"
	p_lbl.text = HudReadouts.format_stones(price, _stone_fmt)
	p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	p_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p_lbl.add_theme_font_size_override(&"font_size", 16)
	p_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(p_lbl)

	var badge_a11y: String = (", " + ", ".join(badges)) if not badges.is_empty() else ""
	b.accessibility_name = "%s, %s, %s, %s%s" % [
		title_s,
		_category_title(display_kind(it)),
		rword,
		HudReadouts.format_stones_tooltip(price),
		badge_a11y,
	]
	b.set_meta(&"search", TextNorm.fold("%s %s %s %s" % [name_s, _category_title(display_kind(it)), rword, " ".join(badges)]))
	b.set_meta(&"copy_text", _build_copy_text(it, price, is_buy_channel))
	TooltipLayer.set_tip(b, _build_item_tooltip(it, price, is_buy_channel))
	b.pressed.connect(select_item.bind(iid, bucket))
	b.gui_input.connect(_on_row_gui_input.bind(b))

	parent.add_child(b)
	_rows[row_key] = b
	_row_meta[row_key] = it
	return b


func _add_selected_item_header(box: Control, it: Dictionary, qty: int, wt_unit: int) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override(&"separation", 6 if compact else 8)
	box.add_child(h)
	h.add_child(_make_item_icon(str(it.get("icon", "")), int(it.get("rarity", 1)), 44 if compact else 60, it))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override(&"separation", 1 if compact else 2)
	h.add_child(col)
	var nm := _paper_label(str(it.get("name", "")), 17 if compact else 18, _rarity_colour(int(it.get("rarity", 1)), "paper"))
	nm.theme_type_variation = &"RowLabel"
	col.add_child(nm)
	var rword: String = _rarity_word(int(it.get("rarity", 1)))
	col.add_child(_paper_label("%s · %s · T%d" % [rword, _category_title(display_kind(it)), int(it.get("tier", 0))], 16, Illustrated.GILT))
	var origin: String = str(it.get("origin_market", ""))
	var meta_s: String = (_t("ui.market.stk_wt", {"p0": qty, "p1": wt_unit})) if compact else (_t("ui.market.stock_wt_ea", {"p0": qty, "p1": wt_unit}))
	if origin != "":
		meta_s += " · " + (origin if compact else (_t("ui.market.origin", {"p0": origin})))
	col.add_child(_paper_label(meta_s, 16, Illustrated.INK))


func _add_breakdown_row(box: Control, label: String, amount: int, bd: Dictionary, extra_notes: Array[String], node_name: String) -> void:
	var rtl := RichTextLabel.new()
	rtl.name = node_name
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.focus_mode = Control.FOCUS_ALL
	rtl.mouse_filter = Control.MOUSE_FILTER_STOP
	rtl.add_theme_font_size_override(&"normal_font_size", 16)
	rtl.add_theme_color_override(&"default_color", Illustrated.INK)
	rtl.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	var price_s: String = HudReadouts.format_stones(amount, _stone_fmt)
	var bd_s: String = _t("ui.barter.breakdown")
	var cinnabar_hex: String = Illustrated.CINNABAR.to_html(false)
	# Keep value text in #2B2118 ink; render (Breakdown) as underlined cinnabar inspectable term (Art Bible §4).
	rtl.text = "%s: %s [color=#%s][u](%s)[/u][/color]" % [
		label.replace("[", "[lb]"),
		price_s.replace("[", "[lb]"),
		cinnabar_hex,
		bd_s.replace("[", "[lb]"),
	]
	var lines: Array[String] = HudReadouts.format_breakdown_steps(bd, _stone_fmt, true)
	lines.append(_t("ui.barter.exact_value", {"p0": HudReadouts.format_stones_tooltip(amount)}))
	for note in extra_notes:
		if not lines.has(note):
			lines.append(note)
	rtl.accessibility_name = "%s: %s" % [label, HudReadouts.format_stones_tooltip(amount)]
	rtl.set_meta(&"copy_text", "%s: %s\n%s" % [label, HudReadouts.format_stones_tooltip(amount), "\n".join(lines)])
	rtl.gui_input.connect(_on_copyable_gui_input.bind(rtl))
	TooltipLayer.set_tip(rtl, _with_first_use_hint({
		"id": "bd_" + node_name + "_" + _selected_id,
		"title": str(bd.get("label", label)),
		"fact": HudReadouts.format_stones_tooltip(amount),
		"lines": lines,
	}))
	box.add_child(rtl)


func _add_bulk_stepper_cluster(box: Control, max_qty: int, on_change: Callable) -> void:
	var q_lbl := _paper_label(_t("ui.barter.quantity_max", {"p0": _qty, "p1": max_qty}), 16, Illustrated.INK)
	q_lbl.name = "BulkQtyLabel"
	box.add_child(q_lbl)
	var flow := HFlowContainer.new()
	flow.name = "BulkSteppers"
	flow.add_theme_constant_override(&"h_separation", 4)
	flow.add_theme_constant_override(&"v_separation", 4)
	box.add_child(flow)
	var steps: Array = [
		["StepM10", "−10", maxi(1, _qty - 10)],
		["StepM1", "−1", maxi(1, _qty - 1)],
		["StepP1", "+1", mini(max_qty, _qty + 1)],
		["StepP10", "+10", mini(max_qty, _qty + 10)],
		["StepMax", _t("ui.market.max") if compact else (_t("ui.barter.max_2", {"p0": max_qty})), max_qty],
	]
	for sp in steps:
		var b := Button.new()
		b.name = str(sp[0])
		b.text = str(sp[1])
		b.custom_minimum_size = Vector2(36 if compact else 44, 32 if compact else 34)   # >= 32x32 layout px hit target!
		b.add_theme_font_size_override(&"font_size", 16)
		_style_wood_button(b, false)
		var target_q: int = int(sp[2])
		b.disabled = target_q == _qty
		b.accessibility_name = _t("ui.barter.set_quantity_to", {"p0": target_q})
		b.pressed.connect(on_change.bind(target_q))
		flow.add_child(b)


func _arm_confirm(action: String, args: Array, lines: Array[String], confirm_label: String, trigger_focus_name: String) -> void:
	_armed = {
		"action": action,
		"args": args,
		"lines": lines,
		"confirm_label": confirm_label,
		"trigger_focus_name": trigger_focus_name,
	}
	_announce_assertive(_t("ui.barter.confirm_required_focus_on_cancel", {"p0": " ".join(lines)}))
	_rebuild()


func _render_confirm_in_place(box: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "ConfirmInPlace"
	panel.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#EFE2BE"), AMBER_PAPER, 2, 6.0, 3))
	box.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 3)
	panel.add_child(col)
	var hdr := _paper_label(_t("ui.barter.confirm_in_place"), 16, AMBER_PAPER)
	hdr.theme_type_variation = &"RowLabel"
	col.add_child(hdr)
	for ln in Array(_armed.get("lines", [])):
		var l := _paper_label(str(ln), 16, AMBER_PAPER)
		col.add_child(l)
	var brow := HFlowContainer.new()
	brow.add_theme_constant_override(&"h_separation", 8)
	brow.add_theme_constant_override(&"v_separation", 4)
	col.add_child(brow)

	# Visual left-to-right matches Tab order: [Cancel] left & initially focused, [Confirm] right (single Cinnabar CommitButton)
	var cancel_b := Button.new()
	cancel_b.name = "ConfirmCancelBtn"
	cancel_b.text = _t("ui.dao_do.cancel")
	cancel_b.custom_minimum_size = Vector2(88, 34)
	cancel_b.add_theme_font_size_override(&"font_size", 16)
	_style_wood_button(cancel_b, false)
	cancel_b.pressed.connect(cancel_inline)
	brow.add_child(cancel_b)

	var ok_b := Button.new()
	ok_b.name = "ConfirmCommitBtn"
	ok_b.text = str(_armed.get("confirm_label", _t("ui.dao_do.confirm")))
	ok_b.theme_type_variation = &"CommitButton"
	ok_b.custom_minimum_size = Vector2(116, 34)
	ok_b.add_theme_font_size_override(&"font_size", 16)
	var act: String = str(_armed.get("action", ""))
	var args: Array = Array(_armed.get("args", []))
	ok_b.pressed.connect(func():
		_armed = {}
		action_requested.emit(act, args))
	brow.add_child(ok_b)
	_side_first_btn = cancel_b
	focus_later(cancel_b)
	if _side_scroll != null:
		_side_scroll.set_deferred("scroll_vertical", 9999)


func _make_action_btn(text: String, node_name: String, parent: Control, reason: String, is_primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(84, 36)
	b.add_theme_font_size_override(&"font_size", 16)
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
		var wrap := HBoxContainer.new()
		wrap.name = "LockedActionRow_" + node_name
		wrap.add_theme_constant_override(&"separation", 6)
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip)   # 16 px LockBadge prerequisite!
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
		parent.add_child(wrap)
	else:
		parent.add_child(b)
	return b


func _add_inline_refusal_note(box: Control, why: String, show_inv_link: bool) -> void:
	if why == "":
		return
	var row := VBoxContainer.new()
	row.name = "RefusalRow"
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override(&"separation", 4)
	box.add_child(row)
	var rl := _paper_label(why, 16, AMBER_PAPER)
	rl.name = "RefusalNote"
	rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	row.add_child(rl)
	_refusal_label = rl
	if show_inv_link:
		var ib := Button.new()
		ib.name = "RefusalInventoryLink"
		ib.theme_type_variation = &"TextButton"
		ib.custom_minimum_size = Vector2(32, 32)
		ib.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		ib.add_theme_font_size_override(&"font_size", 16)
		ib.text = _t("ui.barter.inventory")
		ib.pressed.connect(func(): open_requested.emit("inventory", "", ""))
		row.add_child(ib)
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
		return _with_first_use_hint({
			"id": "mkt_item_" + str(it.get("id", "")),
			"title": "%s (%s)" % [str(it.get("name", "")), _rarity_word(int(it.get("rarity", 1)))],
			"icon": str(it.get("icon", "")),
			"item_card": cd,
		})
	var summary_s: String = str(it.get("text", ""))
	if bd_lines.is_empty():
		bd_lines.append(_t("ui.dao_do.price", {"p0": HudReadouts.format_stones_tooltip(price)}))
	return _with_first_use_hint({
		"id": "mkt_item_" + str(it.get("id", "")),
		"title": "%s (%s)" % [str(it.get("name", "")), _rarity_word(int(it.get("rarity", 1)))],
		"fact": HudReadouts.format_stones_tooltip(price),
		"summary": summary_s,
		"lines": bd_lines,
	})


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
		"%s (%s) — %s" % [str(it.get("name", "")), _rarity_word(int(it.get("rarity", 1))), HudReadouts.format_stones_tooltip(price)],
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
			var idx: int = TABS.find(_tab)
			set_tab(TABS[posmod(idx + dir, TABS.size())])
			get_viewport().set_input_as_handled()
			return
		if is_text_input_active(owner_ctl):
			return
	elif event is InputEventJoypadMotion and event.is_pressed() and not event.is_echo() and _owns_focus():
		var jm := event as InputEventJoypadMotion
		if jm.axis_value > 0.6 and (jm.axis == JOY_AXIS_TRIGGER_LEFT or jm.axis == JOY_AXIS_TRIGGER_RIGHT):
			var dir: int = -1 if jm.axis == JOY_AXIS_TRIGGER_LEFT else 1
			var idx: int = TABS.find(_tab)
			set_tab(TABS[posmod(idx + dir, TABS.size())])
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c: Control in [_search, _count, _cat_option]:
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
	var p := PanelContainer.new()
	p.name = node_name
	p.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#EFE2BE"), ink, 2, 6.0, 3))
	parent.add_child(p)
	var l := _paper_label(text, 16, ink)
	p.add_child(l)


static func _paper_label(text: String, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", px)
	l.add_theme_color_override(&"font_color", color)
	return l


static func _make_status_pill(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROSEWOOD_BG
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	p.add_theme_stylebox_override(&"panel", sb)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 16)
	l.add_theme_color_override(&"font_color", Illustrated.BONE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


static func _style_wood_button(b: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROSEWOOD_ACTIVE if active else ROSEWOOD_BG
	sb.border_color = Illustrated.BRASS if active else Color(Illustrated.BRASS_DIM, 0.85)
	sb.set_border_width_all(2 if active else 1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = ROSEWOOD_HOVER
	hov.border_color = Color("#E6C882")
	var dis := sb.duplicate() as StyleBoxFlat
	dis.bg_color = Color("#241710")
	dis.border_color = Illustrated.SEPIA
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", hov)
	b.add_theme_stylebox_override(&"hover_pressed", hov)
	b.add_theme_stylebox_override(&"disabled", dis)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Color("#F6E2B3") if active else Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF0CC"))
	b.add_theme_color_override(&"font_focus_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_pressed_color", Color("#F6E2B3"))
	b.add_theme_color_override(&"font_disabled_color", Color("#B5A58A"))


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
	frame.custom_minimum_size = Vector2(px, px)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cutout_path: String = _trade_good_cutout_path(item) if not item.is_empty() else ""
	if cutout_path != "":
		var cutout_tex: Texture2D = _load_trade_texture(cutout_path)
		if cutout_tex != null:
			frame.name = "TradeGoodIconSlot"
			# Transparent cutout slot on parchment with a crisp rarity bar on the left (zero opaque dark-brown square).
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
			sb.border_color = _rarity_colour(rarity, "paper")
			sb.border_width_left = 3
			sb.border_width_top = 0
			sb.border_width_right = 0
			sb.border_width_bottom = 0
			sb.set_corner_radius_all(2)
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
	frame.add_theme_stylebox_override(&"panel", Illustrated.box(ROSEWOOD_DARK, _rarity_colour(rarity, "wood"), 2, 2.0, 3))
	var tex: Texture2D = Illustrated.tex(icon_path)
	var pic := TextureRect.new()
	pic.name = "ItemIconTexture"
	pic.texture = tex if tex != null else PlaceholderArt.texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if tex != null else TextureRect.STRETCH_TILE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	return frame


func _rarity_colour(r: int, surface: String = "paper") -> Color:
	var st: Dictionary = LinkStyle.style_of("item", str(r), surface)
	return st.colour if st.colour is Color else (Illustrated.INK if surface == "paper" else Illustrated.BRASS)


func _rarity_word(r: int) -> String:
	return str(cfg.get("rarity_words", {"1": "Phàm", "2": "Hạ", "3": "Trung", "4": "Thượng", "5": "Cực", "6": "Thánh"}).get(str(r), "r%d" % r))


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
		"steps": [
			{"label": "Base value", "op": "=", "value": 15.0, "after": 15.0},
			{"label": "Raw bulk spread", "op": "x", "value": 1.10, "after": 16.5},
			{"label": "Settlement margin", "op": "x", "value": 0.96, "after": 15.84},
			{"label": "Rounding (ceil)", "op": "+", "value": 0.16, "after": 16.0},
		],
	}
	var bd_manual := {
		"label": "Buy price",
		"total": 1420.0,
		"steps": [
			{"label": "Base value", "op": "=", "value": 1000.0, "after": 1000.0},
			{"label": "Retail buy markup", "op": "x", "value": 1.50, "after": 1500.0},
			{"label": "Presence (Mị lực)", "op": "x", "value": 0.9467, "after": 1420.0},
		],
	}
	var bd_pawn := {
		"label": "Pawn offer",
		"total": 25520.0,
		"steps": [
			{"label": "V_appraised", "op": "=", "value": 46400.0, "after": 46400.0},
			{"label": "Pavilion pawn rate", "op": "x", "value": 0.55, "after": 25520.0},
		],
	}
	var bd_sc := {
		"label": "Showcase price",
		"total": 2462.0,
		"steps": [
			{"label": "V_appraised", "op": "=", "value": 1368.0, "after": 1368.0},
			{"label": "Showcase markup", "op": "x", "value": 1.80, "after": 2462.4},
		],
	}
	return {
		"place_id": "lac_ha_seat",
		"market_id": "mk:lac_ha",
		"place_name": "Lạc Hà Tiên Thành",
		"place_kind": "great_seat",
		"has_market": true,
		"is_here": true,
		"access": {"ok": not embargoed, "reason": "market_embargoed" if embargoed else "", "message": "Controlling sect embargoed outsiders." if embargoed else ""},
		"look_only": false,
		"max_tier_consumable": 4,
		"cargo_weight": 142,
		"cargo_capacity": 400,
		"player_stones": 12450,
		"spirit_stone_format": stone_format_mode,
		"on_continent": true,
		"pool_balance": 184200.0,
		"pool_start_of_season": 184200.0,
		"buy": [
			{
				"id": "m_r18", "name": "Huyền Kim Chân Quyết", "kind": "cong_phap", "rarity": 4, "tier": 2, "qty": 1,
				"price": 1420, "breakdown": bd_manual, "is_raw": false, "shelf_protected": true,
				"origin_market": "", "weight_unit": 1, "icon": "res://assets/icons/items/cong_phap_kim.png",
				"text": "Core Formation Metal main cultivation manual.", "item": {"kind": "cong_phap", "tier": 2},
			},
			{
				"id": "mat_1", "name": "Tinh Thiết", "kind": "material", "rarity": 1, "tier": 0, "qty": 20,
				"price": 16, "breakdown": bd_ore, "is_raw": true, "shelf_protected": false,
				"origin_market": "Lạc Hà", "weight_unit": 2, "icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "Refined iron ore from the regional commons pool.", "item": {"kind": "material", "qty": 20},
			},
			{
				"id": "pill_1", "name": "Hoàng Long Đan", "kind": "pill", "rarity": 2, "tier": 1, "qty": 5,
				"price": 135, "breakdown": bd_ore, "is_raw": false, "shelf_protected": false,
				"origin_market": "", "weight_unit": 1, "icon": "res://assets/icons/items/pill_hoi_xuan_dan.png",
				"text": "Repeatable cultivation pill.", "item": {"kind": "pill", "qty": 5},
			},
			{
				"id": "diag_1", "name": "Tam Tài Trận Đồ", "kind": "diagram_manual", "rarity": 3, "tier": 1, "qty": 1,
				"price": 320, "breakdown": bd_ore, "is_raw": false, "shelf_protected": false,
				"origin_market": "", "weight_unit": 1, "icon": "res://assets/icons/items/diagram_manual.png",
				"text": "Formation diagram manual.", "item": {"kind": "diagram_manual"},
			},
			{
				"id": "egg_1", "name": "Xích Hỏa Khuyển Đản", "kind": "beast_egg", "rarity": 2, "tier": 0, "qty": 1,
				"price": 240, "breakdown": bd_ore, "is_raw": false, "shelf_protected": false,
				"origin_market": "", "weight_unit": 4, "icon": "res://assets/icons/items/material_yeu_dan.png",
				"text": "Starter T0 Spirit Beast Egg.", "item": {"kind": "beast_egg"},
			},
		],
		"sell": [
			{
				"id": "pb_1", "name": "Thanh Long Kiếm Phù Bảo", "kind": "talisman", "rarity": 5, "tier": 3, "qty": 1,
				"price": 2520, "collector_offer": 2520, "breakdown": bd_ore, "is_non_fungible": true, "is_phu_bao": true,
				"outbound_ok": true, "outbound_reason": "", "outbound_message": "", "is_natal": false, "natal_seasons": 0,
				"weight_unit": 1, "icon": "res://assets/icons/items/talisman_pha_canh.png",
				"item": {"kind": "talisman", "is_phu_bao": true, "charges": 2, "max_charges": 3},
			},
			{
				"id": "sell_ore", "name": "Tinh Thiết", "kind": "material", "rarity": 1, "tier": 0, "qty": 12,
				"price": 13, "breakdown": bd_ore, "is_non_fungible": false, "is_phu_bao": false, "is_raw": true,
				"outbound_ok": true, "outbound_reason": "", "outbound_message": "", "is_natal": false, "natal_seasons": 0,
				"weight_unit": 2, "icon": "res://assets/icons/items/material_tinh_thiet.png",
				"item": {"kind": "material", "qty": 12},
			},
		],
		"pavilion": {
			"showcase_slot_max": 4,
			"vault_dest_place_id": "lac_ha_seat",
			"vault_dest_place_name": "Lạc Hà Tiên Thành",
			"pawn_season_cap": 46050,
			"pawn_paid_season": 36050,
			"pawn_cap_remaining": 10000,
			"showcase": [
				{
					"id": "sc_1", "name": "Thanh Lam Phi Kiếm", "kind": "artifact", "rarity": 3, "tier": 2, "qty": 1,
					"v_appraised": 1368, "price": 2462, "breakdown": bd_sc, "pavilion_source": "auto", "weight_unit": 4,
					"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
					"item": {"kind": "artifact", "tier": 2, "grade": 2},
				},
				{
					"id": "sc_2", "name": "Thái Ất Kiếm Quyết", "kind": "cong_phap", "rarity": 4, "tier": 2, "qty": 1,
					"v_appraised": 2200, "price": 3960, "breakdown": bd_sc, "pavilion_source": "pawned", "weight_unit": 1,
					"icon": "res://assets/icons/items/cong_phap_kim.png",
					"item": {"kind": "cong_phap", "tier": 2},
				},
			],
			"pawn_candidates": [
				{
					"id": "pw_1", "name": "Cửu Tiêu Trảm Yêu Kiếm", "kind": "artifact", "rarity": 5, "tier": 3, "qty": 1,
					"will_split": false, "v_appraised": 46400, "offer_raw": 25520, "capped_offer": 10000,
					"is_capped": true, "shortfall": 15520, "ok": true, "reason": "", "message": "",
					"warnings": ["natal", "unique", "shortfall"], "is_natal": true, "natal_seasons": 18, "natal_bonus_pct": 10.6,
					"is_forbidden_outside": false, "breakdown": bd_pawn, "weight_unit": 5,
					"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
					"item": {"kind": "artifact", "tier": 3, "grade": 4, "unique": true, "named": "Cửu Tiêu Trảm Yêu Kiếm"},
				},
				{
					"id": "pw_2", "name": "Tẩy Tủy Đan", "kind": "pill", "rarity": 4, "tier": 2, "qty": 3,
					"will_split": true, "v_appraised": 800, "offer_raw": 440, "capped_offer": 440,
					"is_capped": false, "shortfall": 0, "ok": true, "reason": "", "message": "",
					"warnings": [], "is_forbidden_outside": false, "breakdown": bd_pawn, "weight_unit": 1,
					"icon": "res://assets/icons/items/pill_truc_co_dan.png",
					"item": {"kind": "pill", "qty": 3, "max_uses": 3},
				},
			],
		},
		"auctions": [
			{
				"id": "auc_lac_ha_14", "place_id": "lac_ha_seat", "place_name": "Lạc Hà Tiên Thành",
				"is_great_seat": true, "status": "open", "announce_season": 52, "fire_season": 56,
				"seasons_until_fire": 0, "lot_count": 2, "can_consign": false, "can_attend": not embargoed,
			},
		],
		"auction_detail": {
			"id": "auc_lac_ha_14", "status": "open", "consign_count": 1, "consign_max_lots": 2,
			"lots": [
				{"lot_id": "l1", "item_id": "i_house", "name": "Thiên Nguyên Đan", "kind": "pill", "rarity": 4, "source": "house", "v_appraised": 12000, "reserve": 13800, "is_player_consignor": false},
				{"lot_id": "l2", "item_id": "i_mine", "name": "Huyền Kim Phi Kiếm", "kind": "artifact", "rarity": 5, "source": "player", "v_appraised": 6960, "reserve": 6000, "reserved_listing_fee": 139, "is_player_consignor": true},
			],
		},
		"regional_auctions": [
			{"id": "auc_bt", "place_name": "Băng Tâm Thành", "status": "announced", "seasons_until_fire": 2, "lot_count": 5},
		],
		"claim_box": {
			"place_id": "lac_ha_seat", "place_name": "Lạc Hà Tiên Thành", "is_here": true,
			"count": 2, "cargo_weight": 142, "cargo_capacity": 400,
			"items": [
				{"id": "cb_1", "name": "Bích Lân Giáp", "kind": "artifact", "rarity": 4, "qty": 1, "weight_unit": 12, "icon": "res://assets/icons/items/named_blade-edge-hiding-robe.png"},
				{"id": "cb_2", "name": "Thiên Hỏa Phù Bảo", "kind": "talisman", "rarity": 5, "qty": 1, "weight_unit": 4, "icon": "res://assets/icons/items/talisman_pha_canh.png"},
			],
		},
	}
