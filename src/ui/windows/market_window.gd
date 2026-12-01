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
## - Art Bible §4: Strictly 1 primary gold CommitButton per active pane; #6E4600 amber on parchment (never #E0A040 or
##   #C9A25A on parchment); zero Cinnabar #84191B on buttons or dark wood; >= 16 px panel text/badges; >= 32x32 hit targets.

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

static var _first_use_hints_remaining: int = 3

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
	_search.placeholder_text = tr("Search items… (Ctrl+F)")
	_search.accessibility_name = tr("Search items")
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
	_cat_option.accessibility_name = tr("Category filter")
	_cat_option.item_selected.connect(_on_cat_option_selected)
	TooltipLayer.set_tip(_cat_option, {"title": tr("Category filter"), "summary": tr("Filter market items by category.")})

	_announce.name = "MarketLiveRegion"
	_announce.visible = false
	_announce.accessibility_live = AccessibilityServer.LIVE_POLITE
	add_child(_announce)


func kind() -> String:
	return "market"


func hide_empty_bar() -> bool:
	return true


func window_title(v: Dictionary) -> String:
	if bool(v.get("gone", false)):
		return tr("Market — Read-Only")
	var pname: String = str(v.get("place_name", tr("Market")))
	var pkind: String = str(v.get("place_kind", ""))
	var klabel: String = str(PLACE_KIND_LABELS.get(pkind, pkind.replace("_", " ").capitalize()))
	var max_t: int = int(v.get("max_tier_consumable", 0))
	var tier_tag: String = " (T0–T%d)" % max_t if bool(v.get("has_market", false)) else ""
	var state_tag: String = ""
	if not bool(v.get("has_market", false)):
		state_tag = tr("No Market")
	elif not bool(v.get("is_here", true)):
		state_tag = tr("Read-Only")
	else:
		var acc: Dictionary = Dictionary(v.get("access", {}))
		if bool(acc.get("ok", true)):
			state_tag = tr("Open")
		else:
			var r: String = str(acc.get("reason", ""))
			state_tag = tr("Closed") if r == "market_closed" else tr("Embargoed")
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
	if DisplayServer.has_feature(DisplayServer.FEATURE_IME) and DisplayServer.ime_get_text() != "":
		return true
	return owner_ctl is LineEdit or owner_ctl is TextEdit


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
		if DisplayServer.has_feature(DisplayServer.FEATURE_IME) and DisplayServer.ime_get_text() != "":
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
		if c.get_parent() != null:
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
		_add_notice_banner(ground_col, "StaleReadOnlyBanner", tr("This settlement is no longer available — read-only."), AMBER_PAPER)
		return
	if stale_ro:
		_add_notice_banner(ground_col, "StaleReadOnlyBanner", tr("Not at %s — read-only. Prices and breakdowns stay inspectable.") % str(v.get("place_name", "")), AMBER_PAPER)
	if not has_mkt:
		var empty_in: VBoxContainer = Illustrated.inset(ground_col, tr("No Local Market"))
		var nl := _paper_label(tr("There is no market at %s. Visit a settlement with a market, or barter directly with a co-located cultivator.") % str(v.get("place_name", "")), 16, Illustrated.INK)
		nl.name = "NoMarketNotice"
		empty_in.add_child(nl)
		if _claim_open and not cb_items.is_empty() and compact:
			_build_claim_box_panel(ground_col, cb, stale_ro, 0)
		return

	if not access_ok:
		var r_code: String = str(acc.get("reason", "market_embargoed"))
		var msg: String = str(acc.get("message", tr("Market closed to outsiders.")))
		var title_tag: String = tr("Market Closed") if r_code == "market_closed" else tr("Market Embargoed")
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
		pool_lbl.text = tr("Pool: Direct Purse")
	elif compact:
		pool_lbl.text = tr("Pool: %s") % HudReadouts.format_stones(pool_bal, _stone_fmt, false, true)
	else:
		pool_lbl.text = tr("Pool: %s") % HudReadouts.format_stones(pool_bal, _stone_fmt, false, false)
	pool_lbl.accessibility_name = tr("Commons Pool %s") % (tr("Direct Purse") if not on_cont else HudReadouts.format_stones_tooltip(pool_bal))
	var pool_lines: Array[String] = []
	if on_cont:
		pool_lines.append(tr("Current balance: %s") % HudReadouts.format_stones_tooltip(pool_bal))
		pool_lines.append(tr("Season start pool: %s") % HudReadouts.format_stones(pool_start, _stone_fmt))
		pool_lines.append(tr("Seasonal Pawn cap remaining: %s / %s (25%%)") % [
			HudReadouts.format_stones(pawn_rem, _stone_fmt),
			HudReadouts.format_stones(pawn_cap, _stone_fmt),
		])
	else:
		pool_lines.append(tr("Off-continent direct purse settlement (no regional pool liquidity cap)."))
	TooltipLayer.set_tip(pool_lbl, _with_first_use_hint({
		"id": "market_pool",
		"title": tr("Commons Pool Liquidity"),
		"fact": HudReadouts.format_stones_tooltip(pool_bal) if on_cont else tr("Direct Purse"),
		"summary": tr("Regional liquidity backing local market and Pavilion payouts this season."),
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
	cargo_btn.text = (tr("%d/%d wt ›") if compact else tr("Cargo: %d/%d wt ›")) % [cw, ccap]
	cargo_btn.accessibility_name = tr("Cargo %d of %d weight, open Inventory") % [cw, ccap]
	cargo_btn.pressed.connect(func(): open_requested.emit("inventory", "", ""))
	TooltipLayer.set_tip(cargo_btn, {
		"id": "market_cargo",
		"title": tr("Cargo Capacity"),
		"fact": tr("%d / %d wt (%d wt free)") % [cw, ccap, maxi(0, ccap - cw)],
		"summary": tr("Click to open Inventory to equip a storage ring or free weight."),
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
		purse_lbl.text = tr("Purse: %s") % HudReadouts.format_stones(purse_v, _stone_fmt)
		purse_lbl.accessibility_name = tr("Your purse: %s") % HudReadouts.format_stones_tooltip(purse_v)
		TooltipLayer.set_tip(purse_lbl, {
			"id": "market_purse",
			"title": tr("Spirit Stones (Linh Thạch)"),
			"fact": HudReadouts.format_stones_tooltip(purse_v),
			"summary": tr("Single integer currency; Plain / Graded toggle is purely cosmetic."),
		})
		row.add_child(purse_lbl)

	# Plain / Graded quick-toggle
	var fmt_btn := Button.new()
	fmt_btn.name = "StoneFormatToggle"
	fmt_btn.custom_minimum_size = Vector2(76, 32)
	fmt_btn.add_theme_font_size_override(&"font_size", 16)
	fmt_btn.text = tr("Graded") if _stone_fmt == "graded" else tr("Plain")
	_style_wood_button(fmt_btn, _stone_fmt == "graded")
	fmt_btn.accessibility_name = tr("Spirit stone display: %s, press to switch") % fmt_btn.text
	fmt_btn.pressed.connect(_on_toggle_stone_format)
	TooltipLayer.set_tip(fmt_btn, {
		"id": "market_stone_format",
		"title": tr("Spirit Stone Display Format"),
		"fact": tr("Graded (100× tiers)") if _stone_fmt == "graded" else tr("Plain (grouped integers)"),
		"summary": tr("Lossless display switch synced with Game Menu Settings. Never alters stored stones."),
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
		cp.text = tr("Claim (%d) %s") % [cb_n, "▾" if _claim_open else "▸"]
		_style_wood_button(cp, _claim_open)
		cp.accessibility_name = tr("Place Claim Box, %d unclaimed lots waiting%s") % [cb_n, (", " + tr("expanded")) if _claim_open else ""]
		cp.pressed.connect(func(): set_claim_box_open(not _claim_open))
		TooltipLayer.set_tip(cp, {
			"id": "market_claim_pill",
			"title": tr("Place Claim Box"),
			"fact": tr("%d lots held safely here (never decays)") % cb_n,
			"summary": tr("Collect won or returned auction items anytime — works even under Embargo.") if not stale_ro else tr("Travel here to collect held lots."),
		})
		row.add_child(cp)
		_claim_pill_btn = cp


func _on_toggle_stone_format() -> void:
	var next_mode: String = "plain" if _stone_fmt == "graded" else "graded"
	_stone_fmt = next_mode
	view["spirit_stone_format"] = next_mode
	_announce_polite(tr("Spirit Stone display set to Graded (100×)") if next_mode == "graded" else tr("Spirit Stone display set to Plain integers"))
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
				auc_tag = tr("Open!")
				break
			var rem_s: int = int(ad.get("seasons_until_fire", 0))
			if auc_tag == "" and rem_s > 0:
				auc_tag = "T−%d" % rem_s

	var specs: Array = [
		["buy", tr("Buy") if compact else tr("Buy (%d)") % buy_n, tr("Buy, %d items") % buy_n],
		["sell", tr("Sell") if compact else tr("Sell (%d)") % sell_n, tr("Sell, %d items") % sell_n],
		["pavilion", tr("Pavilion") if compact else tr("Pavilion (%d)") % sc_n, tr("Vạn Bảo Lâu Pavilion, %d showcase items") % sc_n],
		["auctions", (tr("Auctions (%s)") % auc_tag) if auc_tag != "" else tr("Auctions"), tr("Periodic Auctions")],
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
		b.accessibility_name = "%s%s" % [str(spec[2]), (", " + tr("selected")) if active else ""]
		b.pressed.connect(set_tab.bind(tid))
		TooltipLayer.set_tip(b, {"id": "tab_" + tid, "title": str(spec[2]), "summary": tr("Switch tab (Ctrl+Tab or LT/RT).")})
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
		all_b.text = tr("All")
		all_b.custom_minimum_size = Vector2(44, 32)
		all_b.add_theme_font_size_override(&"font_size", 16)
		_style_wood_button(all_b, _category == "all")
		all_b.accessibility_name = tr("All categories") + ((", " + tr("selected")) if _category == "all" else "")
		all_b.pressed.connect(set_category.bind("all"))
		chips.add_child(all_b)

		for pair in CATEGORY_ORDER:
			var ck: String = str(pair[0])
			if not present.has(ck):
				continue   # Hide absent category chips at >= 1500 px!
			var clbl: String = tr(str(pair[1]))
			var active: bool = _category == ck
			var cb_btn := Button.new()
			cb_btn.name = "CatChip_" + ck
			cb_btn.text = clbl
			cb_btn.custom_minimum_size = Vector2(44, 32)
			cb_btn.add_theme_font_size_override(&"font_size", 16)
			_style_wood_button(cb_btn, active)
			cb_btn.accessibility_name = "%s%s" % [clbl, (", " + tr("selected")) if active else ""]
			cb_btn.pressed.connect(set_category.bind(ck))
			chips.add_child(cb_btn)


func _populate_cat_option(present: Dictionary) -> void:
	_cat_option.clear()
	var keys: Array[String] = ["all"]
	_cat_option.add_item(tr("All"), 0)
	var sel_idx: int = 0
	for pair in CATEGORY_ORDER:
		var ck: String = str(pair[0])
		if not present.has(ck):
			continue
		var idx: int = keys.size()
		keys.append(ck)
		_cat_option.add_item(tr(str(pair[1])), idx)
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
		_count.text = ("%d/%d" if compact else tr("%d of %d match")) % [hit, total]
		_count.visible = true


# --- M2c Place Claim Box Inset ---------------------------------------------------

func _build_claim_box_panel(parent: Control, cb: Dictionary, stale_ro: bool, max_scroll_h: int) -> void:
	var inset_col: VBoxContainer = Illustrated.inset(parent, tr("Place Claim Box — Safe, Never Decays"))
	inset_col.get_parent().name = "ClaimBoxInset"
	var place_id: String = str(cb.get("place_id", view.get("place_id", "")))
	var cw: int = int(cb.get("cargo_weight", view.get("cargo_weight", 0)))
	var ccap: int = maxi(1, int(cb.get("cargo_capacity", view.get("cargo_capacity", 30))))
	var free_wt: int = maxi(0, ccap - cw)
	var items: Array = Array(cb.get("items", []))

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override(&"separation", 8)
	inset_col.add_child(top_bar)
	var head_lbl := _paper_label(tr("Cargo Headroom: %d wt free (%d / %d wt)") % [free_wt, cw, ccap], 16, Illustrated.INK)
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
		collect_all_why = tr("Travel to %s to collect") % str(cb.get("place_name", place_id))
	elif locked:
		collect_all_why = tr("locked while an event waits")
	elif fit_ids.is_empty():
		collect_all_why = tr("Cargo full — free space in Inventory first")
	var all_btn := _make_action_btn(tr("Collect All Fitting"), "CollectAllClaimBtn", top_bar, collect_all_why, compact)
	all_btn.custom_minimum_size = Vector2(128, 32)
	all_btn.pressed.connect(func(): action_requested.emit("collect_claim_box", [place_id, fit_ids]))

	if compact:
		var back_btn := Button.new()
		back_btn.name = "CloseClaimBoxBtn"
		back_btn.text = tr("Back to Market")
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

		r.add_child(_make_item_icon(str(it.get("icon", "")), int(it.get("rarity", 1)), 36))
		var info := _paper_label("%s  ·  %d wt" % [str(it.get("name", iid)), wt], 16, _rarity_colour(int(it.get("rarity", 1)), "paper"))
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(info)

		var c_why: String = ""
		var cargo_short: int = maxi(0, wt - free_wt)
		if stale_ro:
			c_why = tr("Not at this settlement")
		elif locked:
			c_why = tr("locked while an event waits")
		elif cargo_short > 0:
			c_why = tr("Cargo full — free %d wt first") % cargo_short
		var cbtn := _make_action_btn(tr("Collect"), "CollectClaim_" + iid, r, c_why, false)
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
			inv_l.text = tr("Inventory ›")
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
		var sec: VBoxContainer = section_in(body_col, "buy_" + ck, "%s (%d)" % [tr(str(pair[1])), group.size()])
		for raw_it in group:
			var it: Dictionary = raw_it as Dictionary
			var iid: String = str(it.get("id", ""))
			var badges: Array[String] = []
			if bool(it.get("shelf_protected", false)):
				badges.append(tr("Rule 18"))
			if bool(it.get("is_raw", false)):
				badges.append(tr("Raw Pool"))
			var sub_k: String = str(SUB_KIND_LABELS.get(str(it.get("kind", "")), ""))
			if sub_k != "":
				badges.append(tr(sub_k))
			var orig_m: String = str(it.get("origin_market", ""))
			if orig_m != "":
				badges.append(tr("Origin: %s") % orig_m)
			var btn: Button = _build_item_list_row(sec, it, "buy", int(it.get("price", 0)), badges, true)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == iid and (_selected_bucket == "buy" or _selected_bucket == ""):
				picked = it

	if not any_shown:
		var emp: VBoxContainer = Illustrated.inset(body_col, tr("Tier-1 Stalls"))
		var msg: String = tr("No items match this filter.") if _category != "all" else tr("No goods on stall this season.")
		emp.add_child(_paper_label(msg, 16, Illustrated.INK))
		if _category != "all":
			var reset_b := Button.new()
			reset_b.name = "ShowAllCategoriesBtn"
			reset_b.text = tr("Show All")
			reset_b.custom_minimum_size = Vector2(96, 32)
			reset_b.add_theme_font_size_override(&"font_size", 16)
			_style_wood_button(reset_b, false)
			reset_b.pressed.connect(set_category.bind("all"))
			emp.add_child(reset_b)

	_on_search_changed(_search.text)
	_build_buy_selected_pane(v, side_col, picked, stale_ro, access_ok)


func _build_buy_selected_pane(v: Dictionary, side_col: VBoxContainer, it: Dictionary, stale_ro: bool, access_ok: bool) -> void:
	var box: VBoxContainer = Illustrated.inset(side_col, tr("Selected"))
	box.name = "SelectedPane"
	box.add_theme_constant_override(&"separation", 3 if compact else 4)
	if it.is_empty():
		box.add_child(_paper_label(tr("Select an item to inspect price breakdown and buy."), 16, Illustrated.INK))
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
	_add_breakdown_row(box, tr("Unit") if compact else tr("Unit Price"), unit_p, bd, extra_notes, "BuyUnitPriceBreakdown")

	if str(it.get("kind", "")) == "cong_phap":
		box.add_child(_paper_label(tr(MANUAL_RESALE_WARN), 16, AMBER_PAPER))

	# Bulk steppers: HFlowContainer (2 rows inside 290 px), HIDDEN when stack.qty == 1!
	if stock_qty > 1:
		_add_bulk_stepper_cluster(box, stock_qty, func(new_q: int):
			_qty = clampi(new_q, 1, stock_qty)
			_armed = {}
			_rebuild())

	if compact:
		box.add_child(_paper_label(tr("Total: %s (+%d wt) · %d/%d wt") % [
			HudReadouts.format_stones(total_p, _stone_fmt), total_wt, cw + total_wt, ccap,
		], 16, Illustrated.INK))
	else:
		box.add_child(_paper_label(tr("Total: %s (+%d wt)") % [HudReadouts.format_stones(total_p, _stone_fmt), total_wt], 16, Illustrated.INK))
		box.add_child(_paper_label(tr("After: %s · %d/%d wt") % [
			HudReadouts.format_stones(purse - total_p, _stone_fmt),
			cw + total_wt,
			ccap,
		], 16, Illustrated.GILT))

	var why: String = ""
	var cargo_short: int = maxi(0, (cw + total_wt) - ccap)
	if stale_ro:
		why = tr("Not at this settlement — read-only")
	elif not access_ok:
		why = str(Dictionary(v.get("access", {})).get("message", tr("Market access restricted")))
	elif locked:
		why = tr("locked while an event waits")
	elif total_p > purse:
		why = tr("Need %s more") % HudReadouts.format_stones(total_p - purse, _stone_fmt)
	elif cargo_short > 0:
		why = tr("Cargo full — free %d wt first") % cargo_short

	var lbl_buy: String = tr("Buy %d (%s)") % [_qty, HudReadouts.format_stones(total_p, _stone_fmt)] if _qty > 1 else tr("Buy (%s)") % HudReadouts.format_stones(total_p, _stone_fmt)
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
		var pb_sec: VBoxContainer = section_in(body_col, "sell_phu_bao_collector", tr("Phù Bảo Private Collector (0.60×)"))
		pb_sec.get_parent().name = "PhuBaoCollectorCard"
		for raw_pb in phu_baos:
			var pb: Dictionary = raw_pb as Dictionary
			var pid: String = str(pb.get("id", ""))
			var inner_it: Dictionary = Dictionary(pb.get("item", {}))
			var chg: int = int(inner_it.get("charges", pb.get("charges", 0)))
			var max_c: int = maxi(1, int(inner_it.get("max_charges", pb.get("max_charges", 3))))
			var badges: Array[String] = ["%d/%d" % [chg, max_c]]
			if chg <= 0:
				badges.append(tr("Spent"))
			if bool(inner_it.get("bound", false)):
				badges.append(tr("Bound"))
			if bool(inner_it.get("reserved", false)):
				badges.append(tr("Reserved"))
			if bool(pb.get("is_natal", false)):
				badges.append(tr("Natal"))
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
		var sec: VBoxContainer = section_in(body_col, "sell_" + ck, "%s (%d)" % [tr(str(pair[1])), group.size()])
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
		var emp: VBoxContainer = Illustrated.inset(body_col, tr("Your Inventory"))
		emp.add_child(_paper_label(tr("No items to sell."), 16, Illustrated.INK))

	_on_search_changed(_search.text)
	_build_sell_selected_pane(v, side_col, picked, picked_is_collector, stale_ro, access_ok)


func _sell_item_badges(it: Dictionary) -> Array[String]:
	var badges: Array[String] = []
	var inner: Dictionary = Dictionary(it.get("item", {}))
	var reason: String = str(it.get("outbound_reason", ""))
	if bool(it.get("is_non_fungible", false)) and not bool(it.get("is_phu_bao", false)):
		badges.append(tr("Tier-2"))
	if bool(it.get("is_natal", false)):
		badges.append(tr("Natal"))
	if bool(inner.get("bound", false)) or reason == "bound":
		badges.append(tr("Bound"))
	if bool(inner.get("reserved", false)) or reason == "reserved":
		badges.append(tr("Reserved"))
	if bool(inner.get("consigned", false)) or reason == "consigned":
		badges.append(tr("Consigned"))
	if reason == "equipped":
		badges.append(tr("Equipped"))
	if reason == "planted":
		badges.append(tr("Planted"))
	if reason == "forbidden_manual":
		badges.append(tr("Forbidden"))
	if bool(inner.get("is_phu_bao", false)) and int(inner.get("charges", 0)) <= 0:
		badges.append(tr("Spent"))
	if bool(inner.get("shelf_origin", false)) or bool(inner.get("market_bought", false)):
		badges.append("0.55×")
	if str(it.get("kind", "")) == "pill" and int(inner.get("max_uses", 0)) > 0:
		badges.append("0.79× Elixir")
	return badges


func _build_sell_selected_pane(v: Dictionary, side_col: VBoxContainer, it: Dictionary, is_collector: bool, stale_ro: bool, access_ok: bool) -> void:
	var box: VBoxContainer = Illustrated.inset(side_col, tr("Collector Offer") if is_collector else tr("Selected"))
	box.name = "SelectedPane"
	if it.is_empty():
		box.add_child(_paper_label(tr("Select an item to inspect its sell price and breakdown."), 16, Illustrated.INK))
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
	_add_breakdown_row(box, tr("Collector Offer") if is_collector else tr("Unit Price"), unit_p, bd, _item_extra_tooltip_notes(it, false), "SellUnitPriceBreakdown")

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
		why = tr("Not at this settlement — read-only")
	elif not access_ok:
		why = str(Dictionary(v.get("access", {})).get("message", tr("Market access restricted")))
	elif locked:
		why = tr("locked while an event waits")
	elif not bool(it.get("outbound_ok", true)):
		why = str(it.get("outbound_message", it.get("outbound_reason", tr("Cannot sell this item"))))
	elif is_t2 and not is_collector:
		why = tr("Tier-2 treasure — use the Pavilion, Barter, or Auctions tab")
	elif on_cont:
		if is_collector or (_qty == 1 and not is_raw):
			if pool_floor < 1:
				why = tr("Pool is empty (0 Spirit Stones available)")
			elif pool_floor < total_offer:
				payout = pool_floor
				shortfall = total_offer - pool_floor
				triggers.append(tr("• Pool can pay %s of %s — forfeit %s?") % [
					HudReadouts.format_stones(payout, _stone_fmt),
					HudReadouts.format_stones(total_offer, _stone_fmt),
					HudReadouts.format_stones(shortfall, _stone_fmt),
				])
		elif pool_floor < total_offer:
			why = tr("Pool cannot pay %s — lower qty or visit a larger market") % HudReadouts.format_stones(total_offer, _stone_fmt)

	if bool(it.get("is_natal", false)):
		var ns: int = int(it.get("natal_seasons", 0))
		var npct: float = float(it.get("natal_bonus_pct", float(ns) * 0.5))
		triggers.append(tr("• Breaks Natal bond (%d seasons, +%.1f%% permanently lost; 0 heart demon)") % [ns, npct])

	if shortfall > 0:
		box.add_child(_paper_label(tr("Payout Today: %s (Shortfall −%s)") % [
			HudReadouts.format_stones(payout, _stone_fmt),
			HudReadouts.format_stones(shortfall, _stone_fmt),
		], 16, AMBER_PAPER))
	else:
		box.add_child(_paper_label(tr("Payout: %s (−%d wt)") % [HudReadouts.format_stones(payout, _stone_fmt), wt_unit * _qty], 16, Illustrated.INK))

	var act_name: String = "sell_phu_bao_collector" if is_collector else "sell_bulk"
	var act_args: Array = [place_id, iid, {"confirm_shortfall": true, "confirm_natal": true, "confirmed": true}] if is_collector else [place_id, iid, _qty, {"confirm_shortfall": true, "confirm_natal": true, "confirmed": true}]
	var btn_name: String = "SellCollectorBtn" if is_collector else "SellCommitBtn"
	var btn_txt: String = (tr("Sell to Collector (%s)") % HudReadouts.format_stones(payout, _stone_fmt)) if is_collector else (
		(tr("Sell %d (%s)") % [_qty, HudReadouts.format_stones(payout, _stone_fmt)]) if _qty > 1 else (tr("Sell (%s)") % HudReadouts.format_stones(payout, _stone_fmt)))

	if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == btn_name:
		_render_confirm_in_place(box)
	else:
		var b: Button = _make_action_btn(btn_txt, btn_name, box, why, true)
		if triggers.is_empty():
			b.pressed.connect(func(): action_requested.emit(act_name, act_args))
		else:
			b.pressed.connect(_arm_confirm.bind(act_name, act_args, triggers, tr("Confirm Sell"), btn_name))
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

	# M5a Sub-Header
	var sub := Illustrated.inset(body_col, "")
	sub.get_parent().name = "PavilionSubHeader"
	var sub_txt: String = tr("Seasonal Pawn Cap Remaining: %s / %s (25%% of start pool) · Showcase: %d / %d slots") % [
		HudReadouts.format_stones(pawn_rem, _stone_fmt),
		HudReadouts.format_stones(pawn_cap, _stone_fmt),
		sc_items.size(),
		sc_max,
	] if on_cont else tr("Off-continent Pavilion · Direct Purse (no seasonal Pawn cap) · Showcase: %d / %d slots") % [sc_items.size(), sc_max]
	sub.add_child(_paper_label(sub_txt, 16, Illustrated.INK))

	var picked: Dictionary = {}
	var picked_mode: String = ""

	# Showcase Section
	var sc_sec: VBoxContainer = section_in(body_col, "pavilion_showcase", tr("Vạn Bảo Lâu — Appraised Showcase (1.80× Appraisal)"))
	if sc_max <= 0:
		var dest_nm: String = vault_dest if vault_dest != "" else tr("regional hub")
		var vnote := _paper_label(tr("0 Showcase slots here — pawned treasures forward to %s Vault.") % dest_nm, 16, Illustrated.INK)
		vnote.name = "VaultForwardNotice"
		sc_sec.add_child(vnote)
	elif sc_items.is_empty():
		sc_sec.add_child(_paper_label(tr("No Showcase curiosities on display this year."), 16, Illustrated.INK))
	else:
		for raw_s in sc_items:
			if not (raw_s is Dictionary):
				continue
			var s_it: Dictionary = raw_s as Dictionary
			var sid: String = str(s_it.get("id", ""))
			var src_tag: String = tr("Pawned") if str(s_it.get("pavilion_source", "auto")) == "pawned" else tr("Curated")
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
	var pw_sec: VBoxContainer = section_in(body_col, "pavilion_pawn", tr("Instant Pawn Desk — Your Tier-2 Items (0.55×, qty=1)"))
	if pawn_items.is_empty():
		pw_sec.add_child(_paper_label(tr("You carry no Tier-2 treasures eligible for the Pavilion Desk."), 16, Illustrated.INK))
	else:
		for raw_p in pawn_items:
			if not (raw_p is Dictionary):
				continue
			var p_it: Dictionary = raw_p as Dictionary
			var pid: String = str(p_it.get("id", ""))
			var inner: Dictionary = Dictionary(p_it.get("item", {}))
			var badges: Array[String] = []
			if bool(inner.get("unique", false)) or str(inner.get("named", "")) != "":
				badges.append(tr("Unique"))
			if bool(p_it.get("is_natal", false)) or Array(p_it.get("warnings", [])).has("natal"):
				badges.append(tr("Natal"))
			if bool(p_it.get("will_split", false)) or int(p_it.get("qty", 1)) > 1:
				badges.append(tr("qty=1 split"))
			if bool(p_it.get("is_forbidden_outside", false)):
				badges.append(tr("Sect Forbidden -40"))
			if bool(p_it.get("is_capped", false)):
				badges.append(tr("Capped!"))
			if bool(inner.get("bound", false)):
				badges.append(tr("Bound"))
			if bool(inner.get("reserved", false)):
				badges.append(tr("Reserved"))
			var offer_shown: int = int(p_it.get("capped_offer", p_it.get("offer_raw", 0)))
			var btn: Button = _build_item_list_row(pw_sec, p_it, "pawn", offer_shown, badges, false)
			if _first_row_btn == null:
				_first_row_btn = btn
			if _selected_id == pid and _selected_bucket == "pawn":
				picked = p_it
				picked_mode = "pawn"

	_build_pavilion_selected_pane(v, side_col, picked, picked_mode, stale_ro, access_ok)


func _build_pavilion_selected_pane(v: Dictionary, side_col: VBoxContainer, it: Dictionary, mode: String, stale_ro: bool, access_ok: bool) -> void:
	var title: String = tr("Selected (Showcase)") if mode == "showcase" else (tr("Selected (Pawn Offer)") if mode == "pawn" else tr("Selected"))
	var box: VBoxContainer = Illustrated.inset(side_col, title)
	box.name = "SelectedPane"
	box.add_theme_constant_override(&"separation", 3)
	if it.is_empty():
		box.add_child(_paper_label(tr("Select a Showcase curiosity or Tier-2 treasure to appraise."), 16, Illustrated.INK))
		return

	var iid: String = str(it.get("id", ""))
	var place_id: String = str(v.get("place_id", ""))
	var v_app: int = int(it.get("v_appraised", 0))
	var bd: Dictionary = Dictionary(it.get("breakdown", {}))
	_add_selected_item_header(box, it, int(it.get("qty", 1)), int(it.get("weight_unit", 0)))
	box.add_child(_paper_label(tr("Appraisal (V): %s") % HudReadouts.format_stones(v_app, _stone_fmt), 16, Illustrated.INK))

	if mode == "showcase":
		var price: int = int(it.get("price", 0))
		var pawn_est: int = maxi(1, int(floor(float(v_app) * 0.55)))
		_add_breakdown_row(box, tr("Showcase (1.80×)"), price, bd, _item_extra_tooltip_notes(it, true), "ShowcasePriceBreakdown")
		if str(it.get("kind", "")) == "cong_phap":
			box.add_child(_paper_label(tr(MANUAL_RESALE_WARN), 16, AMBER_PAPER))
		var purse: int = int(v.get("player_stones", 0))
		var cw: int = int(v.get("cargo_weight", 0))
		var ccap: int = maxi(1, int(v.get("cargo_capacity", 30)))
		var wt_u: int = int(it.get("weight_unit", 0))
		var cargo_short: int = maxi(0, (cw + wt_u) - ccap)
		var why: String = ""
		if stale_ro:
			why = tr("Not at this settlement — read-only")
		elif not access_ok:
			why = str(Dictionary(v.get("access", {})).get("message", tr("Market access restricted")))
		elif locked:
			why = tr("locked while an event waits")
		elif price > purse:
			why = tr("Need %s more") % HudReadouts.format_stones(price - purse, _stone_fmt)
		elif cargo_short > 0:
			why = tr("Cargo full — free %d wt first") % cargo_short

		# Trigger #7: Buying from Vạn Bảo Lâu Showcase prints 1.80x vs 0.55x Pawn spread!
		var triggers: Array[String] = [
			tr("• Showcase buy costs 1.80× (%s) vs 0.55× instant Pawn (%s) — 69%% spread loss if resold.") % [
				HudReadouts.format_stones(price, _stone_fmt),
				HudReadouts.format_stones(pawn_est, _stone_fmt),
			],
		]
		if str(it.get("kind", "")) == "cong_phap":
			triggers.append("• " + tr(MANUAL_RESALE_WARN))

		if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "BuyShowcaseBtn":
			_render_confirm_in_place(box)
		else:
			var b: Button = _make_action_btn(tr("Buy Showcase (%s)") % HudReadouts.format_stones(price, _stone_fmt), "BuyShowcaseBtn", box, why, true)
			b.pressed.connect(_arm_confirm.bind("buy_showcase", [place_id, iid, true], triggers, tr("Confirm Buy"), "BuyShowcaseBtn"))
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
	var rate_lbl: String = tr("Black-market Pawn (0.825×)") if has_bm_bonus else tr("Pawn (0.55×)")
	_add_breakdown_row(box, rate_lbl, offer_raw, bd, _item_extra_tooltip_notes(it, false), "PawnPriceBreakdown")

	if bool(it.get("will_split", false)) or int(it.get("qty", 1)) > 1:
		box.add_child(_paper_label(tr("Stack split: pawns exactly qty = 1 unit."), 16, Illustrated.INK))

	if is_capped and shortfall > 0:
		box.add_child(_paper_label(tr("Payout: %s · Shortfall −%s") % [
			HudReadouts.format_stones(capped_offer, _stone_fmt),
			HudReadouts.format_stones(shortfall, _stone_fmt),
		], 16, AMBER_PAPER))
	else:
		box.add_child(_paper_label(tr("Payout Today: %s") % HudReadouts.format_stones(capped_offer, _stone_fmt), 16, Illustrated.INK))

	if is_forb_out:
		box.add_child(_paper_label(tr("Dest: Black-market absorbed (No Showcase)"), 16, AMBER_PAPER))
	else:
		var sc_max: int = int(Dictionary(v.get("pavilion", {})).get("showcase_slot_max", 0))
		box.add_child(_paper_label(tr("Dest: Showcase (held 2y)") if sc_max > 0 else tr("Dest: Regional Hub Vault (held 2y)"), 16, Illustrated.GILT))

	var why: String = ""
	if stale_ro:
		why = tr("Not at this settlement — read-only")
	elif not access_ok:
		why = str(Dictionary(v.get("access", {})).get("message", tr("Market access restricted")))
	elif locked:
		why = tr("locked while an event waits")
	elif not bool(it.get("ok", true)):
		why = str(it.get("message", it.get("reason", tr("Cannot pawn this item"))))

	# Merge ALL applicable triggers (#1 Natal, #2 Pool Shortfall, #3 Unique/Signature, #6 Outside Forbidden Chân Truyền)
	var triggers: Array[String] = []
	var warns: Array = Array(it.get("warnings", []))
	var is_nat: bool = bool(it.get("is_natal", false)) or warns.has("natal")
	if is_nat:
		var ns: int = int(it.get("natal_seasons", 0))
		var npct: float = float(it.get("natal_bonus_pct", float(ns) * 0.5))
		triggers.append(tr("• Breaks Natal bond (%d seasons, +%.1f%% lost)") % [ns, npct])
	var is_unq: bool = bool(inner.get("unique", false)) or str(inner.get("named", "")) != "" or warns.has("unique")
	if is_unq:
		triggers.append(tr("• Unique heirloom pawned (re-buy costs 1.80×)"))
	if is_capped and shortfall > 0:
		triggers.append(tr("• Pool cap: pay %s of %s — forfeit %s") % [
			HudReadouts.format_stones(capped_offer, _stone_fmt),
			HudReadouts.format_stones(offer_raw, _stone_fmt),
			HudReadouts.format_stones(shortfall, _stone_fmt),
		])
	if is_forb_out:
		var rate_s: String = "0.825×" if has_bm_bonus else "0.55×"
		triggers.append(tr("• Sect-forbidden Chân Truyền (%s): arms −40 standing F16 leak risk") % rate_s)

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
		var b: Button = _make_action_btn(tr("Pawn (%s)") % HudReadouts.format_stones(capped_offer, _stone_fmt), "PawnCommitBtn", box, why, true)
		if triggers.is_empty():
			b.pressed.connect(func(): action_requested.emit("pawn_item", [place_id, iid, cflags]))
		else:
			b.pressed.connect(_arm_confirm.bind("pawn_item", [place_id, iid, cflags], triggers, tr("Confirm Pawn"), "PawnCommitBtn"))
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
	var lsec: VBoxContainer = section_in(body_col, "auction_local", tr("Periodic Auction (Đấu Giá Hội)"))
	if local_auc.is_empty():
		lsec.add_child(_paper_label(tr("No local auction scheduled within 4 seasons (see Regional Calendar below)."), 16, Illustrated.INK))
	else:
		var aid: String = str(local_auc.get("id", ""))
		var ast: String = str(local_auc.get("status", "announced"))
		var s_rem: int = int(local_auc.get("seasons_until_fire", 0))
		var lot_cnt: int = int(local_auc.get("lot_count", Array(auc_detail.get("lots", [])).size()))
		if ast == "open":
			lsec.add_child(_paper_label(tr("STATUS: OPEN (Season T · %d lots)") % lot_cnt, 16, Illustrated.INK))
			var warn_t := _paper_label(tr("WARNING: Ending Season T before concluding will auto-resolve all remaining lots via NPC-only bidding (proceeds → purse; unsold/overflow → Place Claim Box)."), 16, AMBER_PAPER)
			warn_t.name = "EndOfTWarning"
			lsec.add_child(warn_t)
			var a_why: String = ""
			if stale_ro:
				a_why = tr("Not at this settlement — read-only")
			elif not access_ok:
				a_why = str(Dictionary(v.get("access", {})).get("message", tr("Market access restricted")))
			elif locked:
				a_why = tr("locked while an event waits")
			var abtn: Button = _make_action_btn(tr("Attend Auction (0 Seasons — Full Screen)"), "AttendAuctionBtn", lsec, a_why, true)
			abtn.pressed.connect(func(): action_requested.emit("auction_enter", [aid]))
			_attend_btn = abtn
		else:
			lsec.add_child(_paper_label(tr("STATUS: ANNOUNCED — Fires in %d season(s) (T−%d) · %d lots") % [s_rem, s_rem, lot_cnt], 16, Illustrated.INK))
			lsec.add_child(_paper_label(tr("Consignment open through T−1 (max %d player lots · qty=1 split).") % int(auc_detail.get("consign_max_lots", 2)), 16, Illustrated.GILT))

		# Catalog Preview
		var lots: Array = Array(auc_detail.get("lots", []))
		if not lots.is_empty():
			var csec: VBoxContainer = section_in(body_col, "auction_catalog", tr("Catalog Preview (%d Lots)") % lots.size())
			for i in lots.size():
				var lot: Dictionary = lots[i] as Dictionary
				var lrow := HBoxContainer.new()
				lrow.add_theme_constant_override(&"separation", 8)
				csec.add_child(lrow)
				var is_yours: bool = bool(lot.get("is_player_consignor", false))
				var src_s: String = tr("Yours") if is_yours else (tr("House") if str(lot.get("source", "")) == "house" else tr("NPC"))
				var ltext: String = tr("Lot %d [%s] %s · Res: %s") % [
					i + 1,
					src_s,
					str(lot.get("name", lot.get("item_id", ""))),
					HudReadouts.format_stones(float(lot.get("reserve", 0)), _stone_fmt),
				]
				var llbl := _paper_label(ltext, 16, _rarity_colour(int(lot.get("rarity", 1)), "paper"))
				llbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				llbl.focus_mode = Control.FOCUS_ALL
				llbl.mouse_filter = Control.MOUSE_FILTER_STOP
				var lot_lines: Array[String] = [
					tr("Appraisal (V): %s") % HudReadouts.format_stones(float(lot.get("v_appraised", 0)), _stone_fmt),
					tr("Opening Reserve: %s") % HudReadouts.format_stones(float(lot.get("reserve", 0)), _stone_fmt),
				]
				if str(lot.get("kind", "")) == "cong_phap":
					lot_lines.append(tr(MANUAL_RESALE_WARN))
				if is_yours:
					lot_lines.append(tr("Escrow locked: %s (2%% deposit)") % HudReadouts.format_stones(float(lot.get("reserved_listing_fee", lot.get("listing_fee", 0))), _stone_fmt))
				TooltipLayer.set_tip(llbl, {
					"id": "auc_lot_" + str(lot.get("lot_id", i)),
					"title": str(lot.get("name", "")),
					"fact": "[%s] · %s" % [src_s, HudReadouts.format_stones(float(lot.get("reserve", 0)), _stone_fmt)],
					"lines": lot_lines,
				})
				lrow.add_child(llbl)
				if is_yours and ast == "announced":
					var c_why: String = tr("Not at this settlement") if stale_ro else (tr("locked while an event waits") if locked else "")
					var liid: String = str(lot.get("item_id", ""))
					var cbtn: Button = _make_action_btn(tr("Cancel"), "CancelConsign_" + liid, lrow, c_why, false)
					cbtn.pressed.connect(func(): action_requested.emit("cancel_auction_consignment", [aid, liid]))

	# Regional Calendar
	var cal: Array = Array(v.get("regional_auctions", []))
	var rsec: VBoxContainer = section_in(body_col, "auction_calendar", tr("Regional Auction Calendar (Next 4 Seasons)"))
	if cal.is_empty():
		rsec.add_child(_paper_label(tr("No other regional auctions announced within 4 seasons."), 16, Illustrated.GILT))
	else:
		for raw_c in cal:
			if raw_c is Dictionary:
				var cd: Dictionary = raw_c as Dictionary
				var tag_t: String = tr("Open!") if str(cd.get("status", "")) == "open" else "T−%d" % int(cd.get("seasons_until_fire", 0))
				rsec.add_child(_paper_label("• %s — %s (%d lots)" % [str(cd.get("place_name", "")), tag_t, int(cd.get("lot_count", 0))], 16, Illustrated.INK))

	# M6 Consign Lot Pane
	_build_consign_pane(v, side_col, local_auc, auc_detail, stale_ro, access_ok)


func _build_consign_pane(v: Dictionary, side_col: VBoxContainer, local_auc: Dictionary, auc_detail: Dictionary, stale_ro: bool, access_ok: bool) -> void:
	var c_used: int = int(auc_detail.get("consign_count", 0))
	var c_max: int = maxi(1, int(auc_detail.get("consign_max_lots", 2)))
	var box: VBoxContainer = Illustrated.inset(side_col, tr("Consign Lot (%d / %d used)") % [c_used, c_max])
	box.name = "ConsignPane"

	if local_auc.is_empty():
		box.add_child(_paper_label(tr("No local auction accepting consignments here."), 16, Illustrated.INK))
		return
	var aid: String = str(local_auc.get("id", ""))
	var ast: String = str(local_auc.get("status", "announced"))
	if ast != "announced":
		box.add_child(_paper_label(tr("Consignment closed (cutoff T−1 — auction is now Open)."), 16, AMBER_PAPER))
		return

	var cands: Array = Array(Dictionary(v.get("pavilion", {})).get("pawn_candidates", []))
	if cands.is_empty():
		box.add_child(_paper_label(tr("No eligible Tier-2 treasures in inventory to consign."), 16, Illustrated.INK))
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

	box.add_child(_paper_label(tr("Appraisal (V): %s") % HudReadouts.format_stones(v_app, _stone_fmt), 16, Illustrated.INK))
	if int(picked.get("qty", 1)) > 1:
		box.add_child(_paper_label(tr("Stack split: consigns qty = 1 unit."), 16, Illustrated.GILT))

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override(&"separation", 6)
	box.add_child(res_row)
	res_row.add_child(_paper_label(tr("Reserve:"), 16, Illustrated.INK))
	var sp := SpinBox.new()
	sp.name = "ReserveSpinBox"
	sp.min_value = deposit
	sp.max_value = max_res
	sp.step = maxi(1, int(floor(float(v_app) * 0.05)))
	sp.value = _reserve_amt
	sp.custom_minimum_size = Vector2(120, 32)
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.accessibility_name = tr("Auction reserve price")
	sp.value_changed.connect(_on_reserve_changed)
	res_row.add_child(sp)
	_reserve_spin = sp

	var cap_ratio: float = effective_npc_cap_ratio(inner)
	var cap_limit: int = int(floor(cap_ratio * float(v_app)))
	var over_cap: bool = _reserve_amt > cap_limit
	var warn_cap := _paper_label(
		tr("• Above maximum NPC bidding cap (%s) — likely unsold, forfeiting your 2%% deposit.") % HudReadouts.format_stones(cap_limit, _stone_fmt),
		16,
		AMBER_PAPER
	)
	warn_cap.name = "OverCapReserveWarning"
	warn_cap.visible = over_cap
	box.add_child(warn_cap)

	var dep_terms := _paper_label(
		tr("Deposit: %s (2%%) — 2%% deposit now · credited to 10%% fee if sold · refunded if cancelled before T · forfeited if unsold.") % HudReadouts.format_stones(deposit, _stone_fmt),
		16,
		Illustrated.GILT
	)
	dep_terms.name = "AuctionDepositTerms"
	box.add_child(dep_terms)

	var purse: int = int(v.get("player_stones", 0))
	var why: String = ""
	if stale_ro:
		why = tr("Not at this settlement — read-only")
	elif not access_ok:
		why = str(Dictionary(v.get("access", {})).get("message", tr("Market access restricted")))
	elif locked:
		why = tr("locked while an event waits")
	elif c_used >= c_max:
		why = tr("Consignment limit reached (%d/%d)") % [c_used, c_max]
	elif deposit > purse:
		why = tr("Need %s for 2%% deposit") % HudReadouts.format_stones(deposit, _stone_fmt)
	elif bool(inner.get("bound", false)):
		why = tr("Bound — cannot be consigned")
	elif bool(inner.get("reserved", false)):
		why = tr("Reserved for active crafting")

	# Trigger #5 (Auction consignment 2% deposit), merged with #1 (Natal) and #6 (Outside-territory Chân Truyền -40 F16)
	var triggers: Array[String] = [
		tr("• Escrows %s (2%% deposit) until fire season T — credited to 10%% fee if sold, refunded if cancelled < T, forfeited if unsold.") % HudReadouts.format_stones(deposit, _stone_fmt),
	]
	if over_cap:
		triggers.append(tr("• Reserve %s exceeds max NPC cap %s — high risk of losing 2%% deposit.") % [
			HudReadouts.format_stones(_reserve_amt, _stone_fmt),
			HudReadouts.format_stones(cap_limit, _stone_fmt),
		])
	if bool(picked.get("is_natal", false)) or Array(picked.get("warnings", [])).has("natal"):
		triggers.append(tr("• Breaks Natal bond immediately at consignment commit."))
	if bool(picked.get("is_forbidden_outside", false)):
		triggers.append(tr("• Sect-forbidden Chân Truyền: arms −40 standing F16 leak risk upon sale."))

	var cflags := {"confirm_natal": true, "confirm_forbidden": true, "confirmed": true}
	if not _armed.is_empty() and str(_armed.get("trigger_focus_name", "")) == "ConsignCommitBtn":
		_render_confirm_in_place(box)
	else:
		var b: Button = _make_action_btn(tr("Consign Lot (%s deposit)") % HudReadouts.format_stones(deposit, _stone_fmt), "ConsignCommitBtn", box, why, true)
		b.pressed.connect(_arm_confirm.bind("consign_auction_item", [aid, iid, _reserve_amt, cflags], triggers, tr("Confirm Consign"), "ConsignCommitBtn"))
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
				w.text = tr("• Above maximum NPC bidding cap (%s) — likely unsold, forfeiting your 2%% deposit.") % HudReadouts.format_stones(cap_limit, _stone_fmt)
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

	hbox.add_child(_make_item_icon(str(it.get("icon", "")), rarity, 46 if compact else 54))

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
	h.add_child(_make_item_icon(str(it.get("icon", "")), int(it.get("rarity", 1)), 44 if compact else 60))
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
	var meta_s: String = (tr("%d stk · %d wt") % [qty, wt_unit]) if compact else (tr("Stock: %d · Wt: %d ea") % [qty, wt_unit])
	if origin != "":
		meta_s += " · " + (origin if compact else (tr("Origin: %s") % origin))
	col.add_child(_paper_label(meta_s, 16, Illustrated.INK))


func _add_breakdown_row(box: Control, label: String, amount: int, bd: Dictionary, extra_notes: Array[String], node_name: String) -> void:
	var lbl := Label.new()
	lbl.name = node_name
	lbl.text = "%s: %s (%s)" % [label, HudReadouts.format_stones(amount, _stone_fmt), tr("Breakdown")]
	lbl.focus_mode = Control.FOCUS_ALL
	lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override(&"font_size", 16)
	lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)   # Underlined cinnabar term on parchment ONLY (Art Bible §4)
	var lines: Array[String] = HudReadouts.format_breakdown_steps(bd, _stone_fmt, true)
	lines.append(tr("Exact value: %s") % HudReadouts.format_stones_tooltip(amount))
	for note in extra_notes:
		if not lines.has(note):
			lines.append(note)
	lbl.accessibility_name = "%s: %s" % [label, HudReadouts.format_stones_tooltip(amount)]
	lbl.set_meta(&"copy_text", "%s: %s\n%s" % [label, HudReadouts.format_stones_tooltip(amount), "\n".join(lines)])
	lbl.gui_input.connect(_on_copyable_gui_input.bind(lbl))
	TooltipLayer.set_tip(lbl, _with_first_use_hint({
		"id": "bd_" + node_name + "_" + _selected_id,
		"title": str(bd.get("label", label)),
		"fact": HudReadouts.format_stones_tooltip(amount),
		"lines": lines,
	}))
	box.add_child(lbl)


func _add_bulk_stepper_cluster(box: Control, max_qty: int, on_change: Callable) -> void:
	var q_lbl := _paper_label(tr("Quantity: %d (max %d)") % [_qty, max_qty], 16, Illustrated.INK)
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
		["StepMax", tr("Max") if compact else (tr("Max (%d)") % max_qty), max_qty],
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
		b.accessibility_name = tr("Set quantity to %d") % target_q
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
	_announce_assertive(tr("Confirm required: %s Focus on Cancel.") % " ".join(lines))
	_rebuild()


func _render_confirm_in_place(box: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "ConfirmInPlace"
	panel.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#EFE2BE"), AMBER_PAPER, 2, 6.0, 3))
	box.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 3)
	panel.add_child(col)
	var hdr := _paper_label(tr("CONFIRM IN PLACE"), 16, AMBER_PAPER)
	hdr.theme_type_variation = &"RowLabel"
	col.add_child(hdr)
	for ln in Array(_armed.get("lines", [])):
		var l := _paper_label(str(ln), 16, AMBER_PAPER)
		col.add_child(l)
	var brow := HFlowContainer.new()
	brow.add_theme_constant_override(&"h_separation", 8)
	brow.add_theme_constant_override(&"v_separation", 4)
	col.add_child(brow)

	# Visual left-to-right matches Tab order: [Cancel] left & initially focused, [Confirm] right (single gold CommitButton)
	var cancel_b := Button.new()
	cancel_b.name = "ConfirmCancelBtn"
	cancel_b.text = tr("Cancel")
	cancel_b.custom_minimum_size = Vector2(88, 34)
	cancel_b.add_theme_font_size_override(&"font_size", 16)
	_style_wood_button(cancel_b, false)
	cancel_b.pressed.connect(cancel_inline)
	brow.add_child(cancel_b)

	var ok_b := Button.new()
	ok_b.name = "ConfirmCommitBtn"
	ok_b.text = str(_armed.get("confirm_label", tr("Confirm")))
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
	var row := HFlowContainer.new()
	row.name = "RefusalRow"
	row.add_theme_constant_override(&"h_separation", 6)
	row.add_theme_constant_override(&"v_separation", 4)
	box.add_child(row)
	var rl := _paper_label(why, 16, AMBER_PAPER)
	rl.name = "RefusalNote"
	rl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	row.add_child(rl)
	_refusal_label = rl
	if show_inv_link:
		var ib := Button.new()
		ib.name = "RefusalInventoryLink"
		ib.theme_type_variation = &"TextButton"
		ib.custom_minimum_size = Vector2(32, 32)
		ib.add_theme_font_size_override(&"font_size", 16)
		ib.text = tr("Inventory ›")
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
		bd_lines.append(tr("Price: %s") % HudReadouts.format_stones_tooltip(price))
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
		out.append(tr(MANUAL_RESALE_WARN))
	if k == "pill" and (int(inner.get("max_uses", 0)) > 0 or int(it.get("max_uses", 0)) > 0):
		out.append(tr(ELIXIR_CAP_NOTE))
	return out


func _with_first_use_hint(tip: Dictionary) -> Dictionary:
	if _first_use_hints_remaining > 0:
		tip["footer_hint"] = tr(FIRST_USE_HINT)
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
			show_reply([tr("Copied to clipboard.")])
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


func _make_item_icon(icon_path: String, rarity: int, px: int) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(px, px)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override(&"panel", Illustrated.box(ROSEWOOD_DARK, _rarity_colour(rarity, "wood"), 2, 2.0, 3))
	var tex: Texture2D = Illustrated.tex(icon_path)
	var pic := TextureRect.new()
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
