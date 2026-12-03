class_name EconomyWindow
extends GameWindow
## EU5 / Victoria 3 style World & Regional Economy Ledger (Trade Goods & Regional Markets).
##
## Architectural contracts:
## - ADR-0005: Every tooltip registers via TooltipLayer.set_tip() (zero Control.tooltip_text).
## - ADR-0006: Pure presentation view built strictly from GameQuery.economy_view deep copies; zero session/WorldDB/RNG reads.
## - Art Bible §4: Carved Rosewood (#2A1A12) & Antique Brass (#C9A25A) frames with Xuan Parchment (#E3D4AE / #EFE9D8) insets,
##   #2B2118 ink, #6E4600 amber-on-parchment, high-contrast price badges, >= 32x32 hit targets, focus rings & accessibility_name.
## - Trade-good icons render backgroundless (zero opaque box behind transparent 128x128 RGBA icons) with unimported-PNG fallback.

## Emitted when the player switches between Trade Goods ("goods") and Regional Markets ("markets") tabs.
signal tab_selected(tab_id: String)
## Emitted when desired layout width changes.
signal preferred_width_changed()

const TABS := ["goods", "markets"]
const KIND_FILTERS := [
	["all", "All", ""],
	["herb", "Herbs", "res://assets/icons/trade_goods/class_herb1.png"],
	["ore", "Ore", "res://assets/icons/trade_goods/class_ore1.png"],
	["beast", "Beast", "res://assets/icons/trade_goods/class_beast1.png"],
	["special", "Special", "res://assets/icons/trade_goods/class_special1.png"],
]
const SORT_OPTIONS := [
	["output", "Output"],
	["local_price", "Local Price %"],
	["rarity", "Rarity"],
	["name", "Name"],
]
const CLASS_ORDER := ["herb1", "herb2", "herb3", "ore1", "ore2", "beast1", "beast2", "special1", "special2"]
const KIND_LABELS := {"herb": "Herb", "ore": "Ore", "beast": "Beast", "special": "Special"}
const ELEMENT_LABELS := {"kim": "Kim", "moc": "Mộc", "thuy": "Thủy", "hoa": "Hỏa", "tho": "Thổ"}

const ROSEWOOD_BG := Color("#2A1A12")
const ROSEWOOD_HOVER := Color("#3B251A")
const ROSEWOOD_ACTIVE := Color("#462B1B")
const ROSEWOOD_DARK := Color("#1C110B")
const PARCHMENT_BG := Color("#E3D4AE")
const PARCHMENT_LIGHT := Color("#EFE9D8")
const ROW_PAPER := Color("#E8DBB9")
const ROW_PAPER_HOVER := Color("#EFE3C4")
const ROW_PAPER_SEL := Color("#F4E9CC")
const AMBER_PAPER := Color("#6E4600")
const CHEAP_GREEN := Color("#1E5E36")
const EXPENSIVE_RED := Color("#84191B")

## Optional ui_windows.json config (rarity_words).
var cfg: Dictionary = {}

static var _icon_cache: Dictionary = {}   # res:// path -> Texture2D or null

var _tab: String = "goods"
var _kind_filter: String = "all"
var _specialties_only: bool = false
var _sort_by: String = "output"
var _search_text: String = ""
var _selected_good_id: String = ""
var _focused_market_id: String = ""
var _pending_focus_target: String = ""
var _pending_focus_sub: String = ""

var _search := LineEdit.new()
var _sort_option := OptionButton.new()
var _count_label := Label.new()
var _tab_buttons: Dictionary = {}
var _filter_buttons: Dictionary = {}
var _spec_toggle: Button = null
var _good_rows: Dictionary = {}          # good_id -> Button
var _market_cards: Dictionary = {}       # market_id -> PanelContainer
var _visible_good_ids: Array[String] = []
var _first_focus_ctl: Control = null


func _init() -> void:
	super._init()
	_search.name = "EconomySearch"
	_search.placeholder_text = "Search goods by name, id, element..."
	_search.accessibility_name = "Search trade goods"
	_search.custom_minimum_size = Vector2(150, 32)
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.add_theme_font_size_override(&"font_size", 15)
	_search.text_changed.connect(_on_search_changed)

	_sort_option.name = "EconomySort"
	_sort_option.accessibility_name = "Sort trade goods"
	_sort_option.custom_minimum_size = Vector2(146, 32)
	_sort_option.add_theme_font_size_override(&"font_size", 14)
	for i in SORT_OPTIONS.size():
		_sort_option.add_item("Sort: " + str(SORT_OPTIONS[i][1]), i)
		_sort_option.set_item_metadata(i, str(SORT_OPTIONS[i][0]))
	_sort_option.item_selected.connect(_on_sort_selected)
	TooltipLayer.set_tip(_sort_option, {"title": "Sort Order", "summary": "Sort trade goods by seasonal output, local market price index, rarity, or name."})

	_count_label.name = "EconomyMatchCount"
	_count_label.accessibility_live = AccessibilityServer.LIVE_POLITE
	_count_label.add_theme_font_size_override(&"font_size", 14)
	_count_label.add_theme_color_override(&"font_color", Illustrated.INK)
	_count_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c: Control in [_search, _sort_option, _count_label]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()


func kind() -> String:
	return "economy"


func hide_empty_bar() -> bool:
	return true


func window_title(v: Dictionary) -> String:
	if bool(v.get("gone", false)):
		return _t("ui.economy.title_ledger")
	var tab_lbl: String = _t("ui.economy.tab.goods") if _tab == "goods" else _t("ui.economy.tab.markets")
	var yr: int = int(v.get("year", 0))
	if yr > 0:
		return "%s · %s (Y%d)" % [_t("ui.economy.title_world"), tab_lbl, yr]
	return "%s · %s" % [_t("ui.economy.title_world"), tab_lbl]


## Wide EU5 / Victoria 3 ledger width reported to [WindowHost] (880 px on 1080p+, gracefully narrower on compact viewports).
func desired_width_px(viewport_w: float) -> float:
	if viewport_w >= 480.0 and viewport_w < 1100.0:
		return clampf(viewport_w - 32.0, 340.0, 740.0)
	if compact or (viewport_w >= 480.0 and viewport_w < 1500.0):
		return clampf(viewport_w * 0.72, 660.0, 820.0)
	return 880.0


func first_focus() -> Control:
	if _tab == "goods" and _search.is_inside_tree() and _search.visible:
		return _search
	if _first_focus_ctl != null and is_instance_valid(_first_focus_ctl):
		return _first_focus_ctl
	return super.first_focus()


## Called by [WindowHost] before [method show_view] on fresh opens / history steps to pass deep-link target & sub-target.
func set_pending_focus(target: String, sub: String = "") -> void:
	_pending_focus_target = target.strip_edges()
	_pending_focus_sub = sub.strip_edges()


## Builds the window from [param v] (a pure [method GameQuery.economy_view] deep copy); supports deep-link focus via
## [param section] (e.g. "good:xich_dong", a market_id like "mk:1", "goods", "markets") or pending host subject.
func show_view(v: Dictionary, section: String = "", is_locked: bool = false) -> void:
	var target: String = _pending_focus_target
	var sub: String = _pending_focus_sub
	_pending_focus_target = ""
	_pending_focus_sub = ""
	if target == "" and v.has("_focus_target"):
		target = str(v.get("_focus_target", "")).strip_edges()
	if target == "" and section != "":
		target = section.strip_edges()
	elif sub == "" and section != "":
		sub = section.strip_edges()
	_apply_focus_state(target, sub, v)
	_detach_keepers()
	super.show_view(v, "", is_locked)
	_scroll_focused_into_view.call_deferred()


## Applies deep-link focus ([code]"good:<id>"[/code] -> Trade Goods tab on that good; [code]<market_id>[/code] ->
## Regional Markets tab, or focuses [param sub] good if non-empty) and rebuilds in place.
func select_focus(target: String, sub: String = "") -> void:
	_apply_focus_state(target.strip_edges(), sub.strip_edges(), view)
	_rebuild()
	tab_selected.emit(_tab)
	_scroll_focused_into_view.call_deferred()


## Active tab id ("goods" or "markets").
func active_tab() -> String:
	return _tab


## Active kind filter ("all", "herb", "ore", "beast", "special").
func active_kind_filter() -> String:
	return _kind_filter


## True when the "Specialties Only" filter pill is active.
func is_specialties_only() -> bool:
	return _specialties_only


## Active sort key ("output", "local_price", "rarity", "name").
func active_sort() -> String:
	return _sort_by


## Current search query text.
func search_query() -> String:
	return _search_text


## Currently selected good id in the Trade Goods ledger ("" when none).
func selected_good_id() -> String:
	return _selected_good_id


## Currently focused market id in the Regional Markets tab ("" when none).
func focused_market_id() -> String:
	return _focused_market_id


## Ordered good ids currently displayed after active filters and sorting.
func visible_good_ids() -> Array[String]:
	return _visible_good_ids.duplicate()


## Switches between "goods" and "markets" tabs.
func set_tab(tab_id: String) -> void:
	if not TABS.has(tab_id) or _tab == tab_id:
		return
	_tab = tab_id
	_rebuild()
	tab_selected.emit(_tab)


## Sets the kind filter ("all", "herb", "ore", "beast", "special") and rebuilds.
func set_kind_filter(kind_id: String) -> void:
	if kind_id == _kind_filter:
		return
	_kind_filter = kind_id
	_rebuild()


## Toggles the "Specialties Only" filter and rebuilds.
func set_specialties_only(enabled: bool) -> void:
	if enabled == _specialties_only:
		return
	_specialties_only = enabled
	_rebuild()


## Sets the goods sort order ("output", "local_price", "rarity", "name") and rebuilds.
func set_sort_by(sort_key: String) -> void:
	if sort_key == _sort_by:
		return
	_sort_by = sort_key
	for i in SORT_OPTIONS.size():
		if str(SORT_OPTIONS[i][0]) == _sort_by:
			_sort_option.select(i)
			break
	_rebuild()


## Sets the search filter text and rebuilds.
func set_search_text(query: String) -> void:
	_search_text = query
	if _search.text != query:
		_search.text = query
	_rebuild()


## Selects a trade good in the ledger (switching to "goods" tab if needed) and rebuilds the dossier.
func select_good(good_id: String) -> void:
	_selected_good_id = good_id
	if _tab != "goods":
		_tab = "goods"
		tab_selected.emit(_tab)
	_ensure_good_not_filtered_out(good_id, view)
	_rebuild()
	_scroll_focused_into_view.call_deferred()


## Loads a backgroundless trade-good icon texture with ResourceLoader + unimported-PNG fallback cache.
static func load_icon_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D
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
	_icon_cache[path] = tex
	return tex


# --- Focus & Rebuild -----------------------------------------------------------------------------

func _apply_focus_state(target: String, sub: String, v: Dictionary) -> void:
	if target == "" and sub == "":
		return
	var known_goods: Dictionary = {}
	for g_v in Array(v.get("goods", [])):
		if g_v is Dictionary:
			known_goods[str((g_v as Dictionary).get("id", ""))] = true
	var known_markets: Dictionary = {}
	for m_v in Array(v.get("markets", [])):
		if m_v is Dictionary:
			known_markets[str((m_v as Dictionary).get("market_id", ""))] = true

	if target.begins_with("good:"):
		var gid: String = target.substr(5).strip_edges()
		_tab = "goods"
		if gid != "":
			_selected_good_id = gid
			_ensure_good_not_filtered_out(gid, v)
		return
	if target == "goods":
		_tab = "goods"
		var sub_g: String = sub.trim_prefix("good:").strip_edges()
		if sub_g != "" and known_goods.has(sub_g):
			_selected_good_id = sub_g
			_ensure_good_not_filtered_out(sub_g, v)
		return
	if target == "markets":
		_tab = "markets"
		if sub != "" and (known_markets.has(sub) or sub.begins_with("mk:")):
			_focused_market_id = sub
		return
	if known_markets.has(target) or target.begins_with("mk:"):
		_focused_market_id = target
		var sub_clean: String = sub.trim_prefix("good:").strip_edges()
		if sub_clean != "" and (sub.begins_with("good:") or known_goods.has(sub_clean)):
			_tab = "goods"
			_selected_good_id = sub_clean
			_ensure_good_not_filtered_out(sub_clean, v)
		else:
			_tab = "markets"
		return
	if known_goods.has(target):
		_tab = "goods"
		_selected_good_id = target
		_ensure_good_not_filtered_out(target, v)


func _ensure_good_not_filtered_out(gid: String, v: Dictionary) -> void:
	if gid == "":
		return
	var g_dict: Dictionary = {}
	for g_v in Array(v.get("goods", [])):
		if g_v is Dictionary and str((g_v as Dictionary).get("id", "")) == gid:
			g_dict = g_v as Dictionary
			break
	if g_dict.is_empty():
		return
	if _kind_filter != "all" and str(g_dict.get("kind", "")) != _kind_filter:
		_kind_filter = "all"
	if _specialties_only and not bool(g_dict.get("is_specialty", false)):
		_specialties_only = false
	if _search_text.strip_edges() != "" and not _matches_search(g_dict, _search_text.strip_edges().to_lower()):
		_search_text = ""
		_search.text = ""


func _detach_keepers() -> void:
	for c: Control in [_search, _sort_option, _count_label]:
		if c.get_parent() != null:
			c.get_parent().remove_child(c)


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	_detach_keepers()
	super.show_view(view, "", locked)
	scroll.set_deferred(&"scroll_vertical", y)


func _scroll_focused_into_view() -> void:
	if _tab == "goods" and _selected_good_id != "" and _good_rows.has(_selected_good_id):
		var btn: Control = _good_rows[_selected_good_id] as Control
		if is_instance_valid(btn) and btn.is_inside_tree() and scroll.is_ancestor_of(btn):
			scroll.ensure_control_visible(btn)
	elif _tab == "markets" and _focused_market_id != "" and _market_cards.has(_focused_market_id):
		var card: Control = _market_cards[_focused_market_id] as Control
		if is_instance_valid(card) and card.is_inside_tree() and scroll.is_ancestor_of(card):
			scroll.ensure_control_visible(card)


func _on_search_changed(new_text: String) -> void:
	_search_text = new_text
	_rebuild()
	if _search.is_inside_tree():
		_search.grab_focus()
		_search.caret_column = _search.text.length()


func _on_sort_selected(index: int) -> void:
	var key: String = str(_sort_option.get_item_metadata(index))
	if key != "":
		set_sort_by(key)


# --- Build UI ------------------------------------------------------------------------------------

func _build() -> void:
	_tab_buttons.clear()
	_filter_buttons.clear()
	_good_rows.clear()
	_market_cards.clear()
	_visible_good_ids.clear()
	_spec_toggle = null
	_first_focus_ctl = null

	var v: Dictionary = view
	if v.is_empty() or bool(v.get("gone", false)):
		var empty_col: VBoxContainer = Illustrated.inset(body, _t("ui.economy.title_world"))
		empty_col.add_child(_paper_label(_t("ui.economy.no_data"), 15, Illustrated.INK))
		return

	header.add_theme_constant_override(&"separation", 6)
	_build_summary_strip(v)
	_build_tab_bar(v)

	if _tab == "goods":
		_build_goods_toolbar()
		_build_goods_tab(v)
	else:
		_build_markets_tab(v)


func _build_summary_strip(v: Dictionary) -> void:
	var sum: Dictionary = Dictionary(v.get("summary", {}))
	var markets: Array = Array(v.get("markets", []))
	var player_mid: String = str(v.get("player_market_id", ""))
	var player_reg: String = str(v.get("player_region_name", ""))
	var player_idx_str: String = "—"
	for m_v in markets:
		if m_v is Dictionary and str((m_v as Dictionary).get("market_id", "")) == player_mid and player_mid != "":
			var md: Dictionary = m_v as Dictionary
			if player_reg == "":
				player_reg = str(md.get("region_name", ""))
			player_idx_str = _t("ui.economy.summary.avg_index", {"pct": int(round(float(md.get("avg_price_mult", 1.0)) * 100.0))})
			break
	if player_reg == "":
		player_reg = _t("ui.economy.summary.unattached")

	var cols: int = 2 if compact else 4
	var strip: GridContainer = Illustrated.grid(header, cols, 6)
	strip.name = "SummaryStrip"

	var t_out: PanelContainer = Illustrated.tile(
		load_icon_texture("res://assets/icons/trade_goods/class_ore1.png"),
		_t("ui.economy.summary.world_output"),
		"%s LT" % _fmt_lt(float(sum.get("world_output_lt", 0.0))),
		_t("ui.economy.summary.goods_active", {"active": int(sum.get("active_goods", 0)), "total": int(sum.get("total_goods", 0))}),
		120.0
	)
	t_out.name = "SummaryWorldOutput"
	TooltipLayer.set_tip(t_out, {
		"title": "World Seasonal Output",
		"fact": "%s LT" % _fmt_lt(float(sum.get("world_output_lt", 0.0))),
		"summary": "Combined seasonal raw trade-good production across all settlement provinces.",
		"lines": ["World market stock: %s LT" % _fmt_lt(float(sum.get("world_stock_lt", 0.0)))],
	})
	strip.add_child(t_out)

	var t_mkt: PanelContainer = Illustrated.tile(
		load_icon_texture("res://assets/icons/trade_goods/class_special1.png"),
		_t("ui.economy.summary.markets_links"),
		_t("ui.economy.summary.markets_count", {"n": int(sum.get("market_count", markets.size()))}),
		_t("ui.economy.summary.active_links", {"n": int(sum.get("active_links", 0))}),
		120.0
	)
	t_mkt.name = "SummaryMarkets"
	TooltipLayer.set_tip(t_mkt, {
		"title": "Regional Markets & Trade Links",
		"fact": "%d Markets · %d Links" % [int(sum.get("market_count", markets.size())), int(sum.get("active_links", 0))],
		"summary": "Active sect-anchored regional markets exchanging goods over open trade corridors.",
	})
	strip.add_child(t_mkt)

	var t_spec: PanelContainer = Illustrated.tile(
		load_icon_texture("res://assets/icons/trade_goods/class_herb3.png"),
		_t("ui.economy.summary.specialties"),
		_t("ui.economy.summary.specialties_active", {"n": int(sum.get("specialty_count", 0))}),
		_t("ui.economy.summary.regional_signature"),
		120.0
	)
	t_spec.name = "SummarySpecialties"
	TooltipLayer.set_tip(t_spec, {
		"title": "Regional Specialties",
		"fact": "%d Specialties" % int(sum.get("specialty_count", 0)),
		"summary": "Scarce raw goods concentrated in specific regions, driving cross-market arbitrage.",
	})
	strip.add_child(t_spec)

	var t_here: PanelContainer = Illustrated.tile(
		load_icon_texture("res://assets/icons/trade_goods/class_beast1.png"),
		_t("ui.economy.summary.your_market"),
		player_reg,
		player_idx_str,
		120.0
	)
	t_here.name = "SummaryPlayerMarket"
	TooltipLayer.set_tip(t_here, {
		"title": "Your Current Market",
		"fact": player_reg,
		"summary": "Prices shown as 'Local' reflect scarcity and class price multipliers in this market (%s)." % player_idx_str,
	})
	strip.add_child(t_here)


func _build_tab_bar(v: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.name = "TabBar"
	row.add_theme_constant_override(&"separation", 6)
	header.add_child(row)

	var g_count: int = Array(v.get("goods", [])).size()
	var m_count: int = Array(v.get("markets", [])).size()
	var defs: Array = [
		["goods", _t("ui.economy.tab.goods_count", {"n": g_count}), "res://assets/icons/trade_goods/class_ore1.png", "Inspect all world raw trade goods, local pricing, arbitrage spreads, and top producing provinces."],
		["markets", _t("ui.economy.tab.markets_count", {"n": m_count}), "res://assets/icons/trade_goods/class_special1.png", "Compare regional markets, class price indices, specialties, and active trade links."],
	]
	for d in defs:
		var tid: String = str(d[0])
		var active: bool = _tab == tid
		var b := Button.new()
		b.name = "Tab_" + tid
		b.toggle_mode = true
		b.button_pressed = active
		b.text = str(d[1])
		b.custom_minimum_size = Vector2(140, 34)
		b.accessibility_name = str(d[1])
		var ic: Texture2D = load_icon_texture(str(d[2]))
		if ic != null:
			b.icon = ic
			b.add_theme_constant_override(&"icon_max_width", 20)
		_style_rosewood_button(b, active)
		TooltipLayer.set_tip(b, {"title": str(d[1]), "summary": str(d[3])})
		b.pressed.connect(func(): set_tab(tid))
		row.add_child(b)
		_tab_buttons[tid] = b


func _build_goods_toolbar() -> void:
	var wrap := VBoxContainer.new()
	wrap.name = "GoodsToolbar"
	wrap.add_theme_constant_override(&"separation", 5)
	header.add_child(wrap)

	var pill_row := HFlowContainer.new()
	pill_row.name = "KindFilterRow"
	pill_row.add_theme_constant_override(&"h_separation", 5)
	pill_row.add_theme_constant_override(&"v_separation", 4)
	wrap.add_child(pill_row)

	for kf in KIND_FILTERS:
		var kid: String = str(kf[0])
		var klbl: String = _kind_filter_label(kid, str(kf[1]))
		var kicon: String = str(kf[2])
		var active: bool = _kind_filter == kid
		var b := Button.new()
		b.name = "Filter_" + kid
		b.toggle_mode = true
		b.button_pressed = active
		b.text = klbl
		b.custom_minimum_size = Vector2(64, 32)
		b.accessibility_name = "Filter goods: " + klbl
		if kicon != "":
			var ic: Texture2D = load_icon_texture(kicon)
			if ic != null:
				b.icon = ic
				b.add_theme_constant_override(&"icon_max_width", 20)
		_style_pill_button(b, active)
		TooltipLayer.set_tip(b, {"title": klbl, "summary": "Filter trade goods list to %s." % klbl.to_lower()})
		b.pressed.connect(func(): set_kind_filter(kid))
		pill_row.add_child(b)
		_filter_buttons[kid] = b

	var sp := Button.new()
	sp.name = "SpecialtiesToggle"
	sp.toggle_mode = true
	sp.button_pressed = _specialties_only
	sp.text = _t("ui.economy.filter.specialties_only")
	sp.custom_minimum_size = Vector2(128, 32)
	sp.accessibility_name = "Filter regional specialties only"
	_style_pill_button(sp, _specialties_only, true)
	TooltipLayer.set_tip(sp, {"title": _t("ui.economy.filter.specialties_only"), "summary": "Show only regional specialty trade goods."})
	sp.pressed.connect(func(): set_specialties_only(not _specialties_only))
	pill_row.add_child(sp)
	_spec_toggle = sp

	var ctrl_row := HBoxContainer.new()
	ctrl_row.name = "SearchSortRow"
	ctrl_row.add_theme_constant_override(&"separation", 6)
	wrap.add_child(ctrl_row)
	_search.placeholder_text = _t("ui.economy.search_placeholder")
	_search.text = _search_text
	ctrl_row.add_child(_search)
	for i in SORT_OPTIONS.size():
		var skey: String = str(SORT_OPTIONS[i][0])
		_sort_option.set_item_text(i, _t("ui.economy.sort.prefix", {"label": _sort_option_label(skey, str(SORT_OPTIONS[i][1]))}))
		if skey == _sort_by:
			_sort_option.select(i)
	ctrl_row.add_child(_sort_option)
	ctrl_row.add_child(_count_label)


func _kind_filter_label(kid: String, fallback: String) -> String:
	match kid:
		"all": return _t("ui.economy.filter.all")
		"herb": return _t("ui.economy.filter.herb")
		"ore": return _t("ui.economy.filter.ore")
		"beast": return _t("ui.economy.filter.beast")
		"special": return _t("ui.economy.filter.special")
		_: return fallback


func _sort_option_label(skey: String, fallback: String) -> String:
	match skey:
		"output": return _t("ui.economy.sort.output")
		"local_price": return _t("ui.economy.sort.local_price")
		"rarity": return _t("ui.economy.sort.rarity")
		"name": return _t("ui.economy.sort.name")
		_: return fallback


# --- Tab 1: Trade Goods Ledger -------------------------------------------------------------------

func _build_goods_tab(v: Dictionary) -> void:
	var all_goods: Array = Array(v.get("goods", []))
	var q_low: String = _search_text.strip_edges().to_lower()
	var filtered: Array[Dictionary] = []
	for g_v in all_goods:
		if not (g_v is Dictionary):
			continue
		var g: Dictionary = g_v as Dictionary
		if _kind_filter != "all" and str(g.get("kind", "")) != _kind_filter:
			continue
		if _specialties_only and not bool(g.get("is_specialty", false)):
			continue
		if q_low != "" and not _matches_search(g, q_low):
			continue
		filtered.append(g)

	filtered.sort_custom(_compare_goods)
	_count_label.text = "%d / %d" % [filtered.size(), all_goods.size()]

	var side_w: int = 320 if compact else 410
	use_side(side_w, false)

	var list_inset: VBoxContainer = Illustrated.inset(body, _t("ui.economy.ledger_heading", {"n": filtered.size()}))
	list_inset.name = "GoodsListBox"
	list_inset.add_theme_constant_override(&"separation", 4)

	var selected_dict: Dictionary = {}
	for g in filtered:
		var gid: String = str(g.get("id", ""))
		_visible_good_ids.append(gid)
		if gid == _selected_good_id:
			selected_dict = g

	if selected_dict.is_empty() and not filtered.is_empty():
		selected_dict = filtered[0]
		_selected_good_id = str(selected_dict.get("id", ""))

	if filtered.is_empty():
		list_inset.add_child(_paper_label(_t("ui.economy.no_matches"), 15, AMBER_PAPER))
	else:
		for g in filtered:
			var gid: String = str(g.get("id", ""))
			var is_sel: bool = gid == _selected_good_id
			var row_btn: Button = _make_good_row(g, is_sel)
			list_inset.add_child(row_btn)
			_good_rows[gid] = row_btn
			if _first_focus_ctl == null:
				_first_focus_ctl = row_btn

	_build_good_dossier(selected_dict, v)


func _matches_search(g: Dictionary, q_low: String) -> bool:
	if str(g.get("name", "")).to_lower().contains(q_low):
		return true
	if str(g.get("id", "")).to_lower().contains(q_low):
		return true
	var el: String = str(g.get("element", "")).to_lower()
	if el != "" and (el.contains(q_low) or str(ELEMENT_LABELS.get(el, "")).to_lower().contains(q_low)):
		return true
	if str(g.get("good_class", "")).to_lower().contains(q_low):
		return true
	return false


func _compare_goods(a: Dictionary, b: Dictionary) -> bool:
	match _sort_by:
		"local_price":
			var pa: float = float(a.get("local_price_mult", 1.0))
			var pb: float = float(b.get("local_price_mult", 1.0))
			if absf(pa - pb) > 1e-4:
				return pa > pb
		"rarity":
			var ra: int = int(a.get("rarity", 1))
			var rb: int = int(b.get("rarity", 1))
			if ra != rb:
				return ra > rb
		"name":
			var na: String = str(a.get("name", ""))
			var nb: String = str(b.get("name", ""))
			if na != nb:
				return na.naturalnocasecmp_to(nb) < 0
		_:
			var oa: float = float(a.get("world_output", 0.0))
			var ob: float = float(b.get("world_output", 0.0))
			if absf(oa - ob) > 1e-4:
				return oa > ob
	return str(a.get("id", "")) < str(b.get("id", ""))


func _make_good_row(g: Dictionary, selected: bool) -> Button:
	var gid: String = str(g.get("id", ""))
	var gname: String = str(g.get("name", gid))
	var gkind: String = str(g.get("kind", ""))
	var grarity: int = int(g.get("rarity", 1))
	var gel: String = str(g.get("element", ""))
	var w_out: float = float(g.get("world_output", 0.0))
	var loc_mult: float = float(g.get("local_price_mult", 1.0))
	var loc_stk: float = float(g.get("local_stock", 0.0))
	var is_spec: bool = bool(g.get("is_specialty", false))

	var btn := Button.new()
	btn.name = "GoodRow_" + gid
	btn.toggle_mode = true
	btn.button_pressed = selected
	btn.custom_minimum_size = Vector2(0, 48)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.accessibility_name = "%s, %s, output %s LT, local price %.2f times" % [gname, str(KIND_LABELS.get(gkind, gkind)), _fmt_lt(w_out), loc_mult]
	_style_parchment_row_button(btn, selected)
	btn.pressed.connect(func(): select_good(gid))

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override(&"separation", 8)
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 8
	hb.offset_right = -8
	hb.offset_top = 4
	hb.offset_bottom = -4
	btn.add_child(hb)

	# Backgroundless 32x32 trade-good icon (zero opaque box!).
	var icon_tex: Texture2D = load_icon_texture(str(g.get("icon", "")))
	if icon_tex == null:
		icon_tex = load_icon_texture(str(g.get("class_icon", "")))
	var ic := TextureRect.new()
	ic.name = "GoodIcon"
	ic.texture = icon_tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.custom_minimum_size = Vector2(32, 32)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)

	# Name + metadata column
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.add_theme_constant_override(&"separation", 1)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(mid)

	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override(&"separation", 5)
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(top_line)

	var name_lbl := Label.new()
	name_lbl.text = gname
	name_lbl.add_theme_font_size_override(&"font_size", 15)
	name_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_line.add_child(name_lbl)

	if is_spec:
		var spec_pill := _make_mini_badge(_t("ui.economy.dossier.specialty_badge"), ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 11)
		spec_pill.name = "SpecialtyBadge"
		top_line.add_child(spec_pill)

	var meta_parts: PackedStringArray = PackedStringArray([
		str(KIND_LABELS.get(gkind, gkind.capitalize())),
		_rarity_label(grarity),
	])
	if gel != "":
		meta_parts.append(str(ELEMENT_LABELS.get(gel, gel.capitalize())))
	var sub_lbl := Label.new()
	sub_lbl.text = " · ".join(meta_parts)
	sub_lbl.add_theme_font_size_override(&"font_size", 12)
	sub_lbl.add_theme_color_override(&"font_color", Color("#5A4329"))
	sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(sub_lbl)

	# Right metrics column (output, local price mult, local stock)
	var right := VBoxContainer.new()
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_theme_constant_override(&"separation", 1)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(right)

	var out_lbl := Label.new()
	out_lbl.text = "%s LT" % _fmt_lt(w_out)
	out_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	out_lbl.add_theme_font_size_override(&"font_size", 14)
	out_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	out_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(out_lbl)

	var p_row := HBoxContainer.new()
	p_row.alignment = BoxContainer.ALIGNMENT_END
	p_row.add_theme_constant_override(&"separation", 5)
	p_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(p_row)

	var mult_lbl := Label.new()
	mult_lbl.name = "PriceMultLabel"
	mult_lbl.text = "%.2f×" % loc_mult
	mult_lbl.add_theme_font_size_override(&"font_size", 13)
	mult_lbl.add_theme_color_override(&"font_color", _price_mult_color(loc_mult))
	mult_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_row.add_child(mult_lbl)

	var stk_lbl := Label.new()
	stk_lbl.text = "Stk %s" % _fmt_lt(loc_stk)
	stk_lbl.add_theme_font_size_override(&"font_size", 12)
	stk_lbl.add_theme_color_override(&"font_color", Color("#5A4329"))
	stk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_row.add_child(stk_lbl)

	TooltipLayer.set_tip(btn, _build_good_tooltip(g))
	return btn


func _build_good_dossier(g: Dictionary, v: Dictionary) -> void:
	var dossier: VBoxContainer = Illustrated.inset(side, _t("ui.economy.dossier.heading"))
	dossier.name = "GoodDossier"
	dossier.add_theme_constant_override(&"separation", 8)

	if g.is_empty():
		dossier.add_child(_paper_label(_t("ui.economy.dossier.empty"), 15, Color("#5A4329")))
		return

	var gid: String = str(g.get("id", ""))
	var gname: String = str(g.get("name", gid))
	var gkind: String = str(g.get("kind", ""))
	var gcls: String = str(g.get("good_class", ""))
	var gel: String = str(g.get("element", ""))
	var grarity: int = int(g.get("rarity", 1))
	var uval: float = float(g.get("unit_value", 1.0))
	var wt: float = float(g.get("weight", 1.0))
	var is_spec: bool = bool(g.get("is_specialty", false))

	# Hero strip: large 64x64 backgroundless icon floating directly on Xuan Parchment.
	var hero := HBoxContainer.new()
	hero.name = "DossierHero"
	hero.add_theme_constant_override(&"separation", 10)
	dossier.add_child(hero)

	var hero_tex: Texture2D = load_icon_texture(str(g.get("icon", "")))
	if hero_tex == null:
		hero_tex = load_icon_texture(str(g.get("class_icon", "")))
	var hero_ic := TextureRect.new()
	hero_ic.name = "DossierHeroIcon"
	hero_ic.texture = hero_tex
	hero_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hero_ic.custom_minimum_size = Vector2(64, 64)
	hero_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hero.add_child(hero_ic)

	var hero_col := VBoxContainer.new()
	hero_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_col.add_theme_constant_override(&"separation", 4)
	hero.add_child(hero_col)

	var title_lbl := Label.new()
	title_lbl.name = "DossierTitle"
	title_lbl.text = gname
	title_lbl.theme_type_variation = &"HeadingLabel"
	title_lbl.add_theme_font_size_override(&"font_size", 20)
	title_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero_col.add_child(title_lbl)

	var badges := HFlowContainer.new()
	badges.add_theme_constant_override(&"h_separation", 5)
	badges.add_theme_constant_override(&"v_separation", 4)
	hero_col.add_child(badges)
	badges.add_child(_make_mini_badge("%s · %s" % [str(KIND_LABELS.get(gkind, gkind)), gcls], PARCHMENT_LIGHT, Illustrated.SEPIA, Illustrated.INK, 12))
	badges.add_child(_make_mini_badge(_rarity_label(grarity), PARCHMENT_LIGHT, Illustrated.SEPIA, AMBER_PAPER, 12))
	if gel != "":
		badges.add_child(_make_mini_badge("Element: " + str(ELEMENT_LABELS.get(gel, gel.capitalize())), PARCHMENT_LIGHT, Illustrated.SEPIA, Illustrated.INK, 12))
	if is_spec:
		badges.add_child(_make_mini_badge(_t("ui.economy.dossier.regional_specialty"), ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 12))

	var base_lbl := _paper_label("Base Unit Value: %s LT   ·   Weight: %.1f" % [_fmt_lt(uval), wt], 13, Color("#4D3922"))
	hero_col.add_child(base_lbl)

	# Key metrics strip (2x2 compact grid)
	var metrics: GridContainer = Illustrated.grid(dossier, 2, 6)
	metrics.name = "DossierMetrics"
	var w_out: float = float(g.get("world_output", 0.0))
	var w_stk: float = float(g.get("world_stock", 0.0))
	var prod_regs: int = int(g.get("producing_regions", 0))
	var avg_mult: float = float(g.get("avg_price_mult", 1.0))
	var loc_mult: float = float(g.get("local_price_mult", 1.0))
	var loc_sf: float = float(g.get("local_scarcity", 1.0))
	var loc_price: float = float(g.get("local_unit_price", uval))
	var min_m: Dictionary = Dictionary(g.get("min_market", {}))
	var max_m: Dictionary = Dictionary(g.get("max_market", {}))

	metrics.add_child(_make_metric_well(_t("ui.economy.dossier.world_output"), "%s LT" % _fmt_lt(w_out), "%d producing regions" % prod_regs, Illustrated.INK))
	metrics.add_child(_make_metric_well(_t("ui.economy.dossier.world_stock"), "%s LT" % _fmt_lt(w_stk), "Avg index %.2f×" % avg_mult, Illustrated.INK))
	metrics.add_child(_make_metric_well(_t("ui.economy.dossier.local_price"), "%.2f× (%s LT)" % [loc_mult, _fmt_lt(loc_price)], "Scarcity %.2f× · Stock %s" % [loc_sf, _fmt_lt(float(g.get("local_stock", 0.0)))], _price_mult_color(loc_mult)))

	var arb_val: String = "—"
	var arb_note: String = "No active market spread"
	var min_reg: String = str(min_m.get("region_name", ""))
	var max_reg: String = str(max_m.get("region_name", ""))
	if min_reg != "" and max_reg != "":
		var lo_m: float = float(min_m.get("price_mult", 1.0))
		var hi_m: float = float(max_m.get("price_mult", 1.0))
		var spread_pct: int = int(round(((hi_m / maxf(0.01, lo_m)) - 1.0) * 100.0))
		arb_val = "+%d%% spread" % maxi(0, spread_pct)
		arb_note = "Low: %s (%.2f×) → High: %s (%.2f×)" % [min_reg, lo_m, max_reg, hi_m]
	metrics.add_child(_make_metric_well(_t("ui.economy.dossier.arbitrage"), arb_val, arb_note, AMBER_PAPER))

	# Top Producing Provinces
	_add_sub_heading(dossier, _t("ui.economy.dossier.top_provinces"))
	var top_provs: Array = Array(g.get("top_provinces", []))
	if top_provs.is_empty():
		dossier.add_child(_paper_label("No settlement provinces currently report seasonal output for this good.", 13, Color("#5A4329")))
	else:
		var prov_list := VBoxContainer.new()
		prov_list.name = "TopProvincesList"
		prov_list.add_theme_constant_override(&"separation", 4)
		dossier.add_child(prov_list)
		for p_v in top_provs:
			if not (p_v is Dictionary):
				continue
			var pr: Dictionary = p_v as Dictionary
			var pid_i: int = int(pr.get("province_id", 0))
			var pname: String = str(pr.get("name", "Province %d" % pid_i))
			var rname: String = str(pr.get("region_name", ""))
			var hname: String = str(pr.get("holder_name", ""))
			var pval: float = float(pr.get("value", 0.0))
			var is_main: bool = bool(pr.get("is_main_good", false))

			var pb := Button.new()
			pb.name = "ProvJump_%d" % pid_i
			pb.custom_minimum_size = Vector2(0, 36)
			pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pb.accessibility_name = "Inspect province %s, output %s LT" % [pname, _fmt_lt(pval)]
			_style_parchment_row_button(pb, false)
			TooltipLayer.set_tip(pb, {
				"title": pname,
				"fact": "%s LT / season" % _fmt_lt(pval),
				"summary": "Click to open %s in the Province Window." % pname,
			})
			pb.pressed.connect(func(): open_requested.emit("provinces", str(pid_i), ""))

			var pr_row := HBoxContainer.new()
			pr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pr_row.add_theme_constant_override(&"separation", 6)
			pr_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			pr_row.offset_left = 8
			pr_row.offset_right = -8
			pr_row.offset_top = 3
			pr_row.offset_bottom = -3
			pb.add_child(pr_row)

			var p_left := VBoxContainer.new()
			p_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			p_left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			p_left.add_theme_constant_override(&"separation", 0)
			p_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pr_row.add_child(p_left)

			var p_title := HBoxContainer.new()
			p_title.add_theme_constant_override(&"separation", 5)
			p_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p_left.add_child(p_title)
			var plbl := Label.new()
			plbl.text = pname
			plbl.add_theme_font_size_override(&"font_size", 14)
			plbl.add_theme_color_override(&"font_color", Illustrated.INK)
			plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			p_title.add_child(plbl)
			if is_main:
				p_title.add_child(_make_mini_badge(_t("ui.economy.dossier.main_good"), ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 11))

			var sub_txt: String = rname + ((" · " + hname) if hname != "" else "")
			if sub_txt != "":
				var psub := Label.new()
				psub.text = sub_txt
				psub.add_theme_font_size_override(&"font_size", 12)
				psub.add_theme_color_override(&"font_color", Color("#5A4329"))
				psub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				psub.mouse_filter = Control.MOUSE_FILTER_IGNORE
				p_left.add_child(psub)

			var pval_lbl := Label.new()
			pval_lbl.text = "%s LT ›" % _fmt_lt(pval)
			pval_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pval_lbl.add_theme_font_size_override(&"font_size", 13)
			pval_lbl.add_theme_color_override(&"font_color", AMBER_PAPER)
			pval_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pr_row.add_child(pval_lbl)

			prov_list.add_child(pb)

	# Regional Market Prices comparison table
	_add_sub_heading(dossier, _t("ui.economy.dossier.regional_prices"))
	var m_prices: Array = Array(g.get("market_prices", []))
	var player_mid: String = str(v.get("player_market_id", ""))
	if m_prices.is_empty():
		dossier.add_child(_paper_label("No regional markets currently carry stock or supply of this good.", 13, Color("#5A4329")))
	else:
		var tbl := VBoxContainer.new()
		tbl.name = "MarketPricesTable"
		tbl.add_theme_constant_override(&"separation", 3)
		dossier.add_child(tbl)

		var hdr_row := HBoxContainer.new()
		hdr_row.add_theme_constant_override(&"separation", 4)
		tbl.add_child(hdr_row)
		_add_col_header(hdr_row, _t("ui.economy.dossier.col_market"), true)
		_add_col_header(hdr_row, _t("ui.economy.dossier.col_index"), false, 54)
		_add_col_header(hdr_row, _t("ui.economy.dossier.col_unit"), false, 58)
		_add_col_header(hdr_row, _t("ui.economy.dossier.col_stock"), false, 56)
		_add_col_header(hdr_row, _t("ui.economy.dossier.col_supply"), false, 56)

		for mp_v in m_prices:
			if not (mp_v is Dictionary):
				continue
			var mp: Dictionary = mp_v as Dictionary
			var mid_s: String = str(mp.get("market_id", ""))
			var is_here: bool = mid_s != "" and mid_s == player_mid
			var rname: String = str(mp.get("region_name", mid_s))
			var pmult: float = float(mp.get("price_mult", 1.0))
			var uprice: float = float(mp.get("unit_price", uval))
			var stk: float = float(mp.get("stock", 0.0))
			var sup: float = float(mp.get("supply", 0.0))

			var mb := Button.new()
			mb.name = "MarketPriceRow_" + mid_s.replace(":", "_")
			mb.custom_minimum_size = Vector2(0, 32)
			mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mb.accessibility_name = "%s: %.2f times, unit %s LT, stock %s" % [rname, pmult, _fmt_lt(uprice), _fmt_lt(stk)]
			_style_parchment_row_button(mb, is_here)
			TooltipLayer.set_tip(mb, {
				"title": rname + (" (Your Market)" if is_here else ""),
				"fact": "%.2f× · %s LT" % [pmult, _fmt_lt(uprice)],
				"summary": "Click to inspect %s in the Regional Markets tab." % rname,
				"lines": [
					"Scarcity factor: %.2f×" % float(mp.get("scarcity", 1.0)),
					"Pool stock: %s LT · Seasonal supply: %s LT" % [_fmt_lt(stk), _fmt_lt(sup)],
				],
			})
			mb.pressed.connect(func(): select_focus(mid_s))

			var mr := HBoxContainer.new()
			mr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mr.add_theme_constant_override(&"separation", 4)
			mr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			mr.offset_left = 6
			mr.offset_right = -6
			mr.offset_top = 2
			mr.offset_bottom = -2
			mb.add_child(mr)

			var m_lbl := Label.new()
			m_lbl.text = (rname + " ✦") if is_here else rname
			m_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			m_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			m_lbl.add_theme_font_size_override(&"font_size", 13)
			m_lbl.add_theme_color_override(&"font_color", AMBER_PAPER if is_here else Illustrated.INK)
			m_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mr.add_child(m_lbl)

			_add_cell_label(mr, "%.2f×" % pmult, 54, _price_mult_color(pmult))
			_add_cell_label(mr, _fmt_lt(uprice), 58, Illustrated.INK)
			_add_cell_label(mr, _fmt_lt(stk), 56, Color("#4D3922"))
			_add_cell_label(mr, _fmt_lt(sup), 56, Color("#4D3922"))

			tbl.add_child(mb)

	# Crafting Uses chips
	var uses: Array = Array(g.get("used_in_crafts", []))
	_add_sub_heading(dossier, _t("ui.economy.dossier.crafting_uses"))
	if uses.is_empty():
		dossier.add_child(_paper_label(_t("ui.economy.dossier.general_commodity"), 13, Color("#5A4329")))
	else:
		var chips := HFlowContainer.new()
		chips.name = "CraftingUsesChips"
		chips.add_theme_constant_override(&"h_separation", 5)
		chips.add_theme_constant_override(&"v_separation", 4)
		dossier.add_child(chips)
		for u_v in uses:
			var label_s: String = str((u_v as Dictionary).get("name", "")) if u_v is Dictionary else str(u_v)
			if label_s != "":
				chips.add_child(_make_mini_badge(label_s, PARCHMENT_LIGHT, Illustrated.BRASS_DIM, Illustrated.INK, 12))


# --- Tab 2: Regional Markets & Trade Routes ------------------------------------------------------

func _build_markets_tab(v: Dictionary) -> void:
	var markets: Array = Array(v.get("markets", []))
	if markets.is_empty():
		var col: VBoxContainer = Illustrated.inset(body, "Regional Markets")
		col.add_child(_paper_label("No active regional markets are registered in this world.", 15, Color("#5A4329")))
		return

	var list_col := VBoxContainer.new()
	list_col.name = "RegionalMarketsList"
	list_col.add_theme_constant_override(&"separation", 8)
	list_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(list_col)

	for m_v in markets:
		if not (m_v is Dictionary):
			continue
		var m: Dictionary = m_v as Dictionary
		var mid_s: String = str(m.get("market_id", ""))
		var card: PanelContainer = _make_market_card(m, mid_s == _focused_market_id)
		list_col.add_child(card)
		_market_cards[mid_s] = card


func _make_market_card(m: Dictionary, is_focused: bool) -> PanelContainer:
	var mid_s: String = str(m.get("market_id", ""))
	var rname: String = str(m.get("region_name", mid_s))
	var hname: String = str(m.get("holder_name", ""))
	var is_here: bool = bool(m.get("is_player_here", false))
	var prov_n: int = int(m.get("province_count", 0))
	var avg_acc: float = float(m.get("avg_access", 1.0))
	var tot_out: float = float(m.get("total_output", 0.0))
	var avg_p: float = float(m.get("avg_price_mult", 1.0))

	var card := PanelContainer.new()
	card.name = "MarketCard_" + mid_s.replace(":", "_")
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var edge: Color = Illustrated.BRASS if (is_here or is_focused) else Color(Illustrated.SEPIA, 0.85)
	var bg: Color = ROW_PAPER_SEL if (is_here or is_focused) else PARCHMENT_BG
	card.add_theme_stylebox_override(&"panel", Illustrated.recess(bg, edge, 2 if (is_here or is_focused) else 1, 10.0, 3))

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 6)
	card.add_child(col)

	# Header strip
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 8)
	col.add_child(top)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override(&"separation", 1)
	top.add_child(title_box)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override(&"separation", 6)
	title_box.add_child(name_row)

	var name_lbl := Label.new()
	name_lbl.text = rname
	name_lbl.theme_type_variation = &"HeadingLabel"
	name_lbl.add_theme_font_size_override(&"font_size", 18)
	name_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	name_row.add_child(name_lbl)

	if is_here:
		var here_pill := _make_mini_badge(_t("ui.economy.markets.you_are_here"), ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 12)
		here_pill.name = "YouAreHereBadge"
		name_row.add_child(here_pill)

	if hname != "":
		var holder_lbl := _paper_label("Holder: " + hname, 13, Color("#5A4329"))
		title_box.add_child(holder_lbl)

	var stats_row := HFlowContainer.new()
	stats_row.add_theme_constant_override(&"h_separation", 6)
	stats_row.add_theme_constant_override(&"v_separation", 4)
	stats_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(stats_row)
	stats_row.add_child(_make_mini_badge("%d Provinces" % prov_n, PARCHMENT_LIGHT, Illustrated.SEPIA, Illustrated.INK, 12))
	stats_row.add_child(_make_mini_badge("Access %d%%" % int(round(avg_acc * 100.0)), PARCHMENT_LIGHT, Illustrated.SEPIA, Illustrated.INK, 12))
	stats_row.add_child(_make_mini_badge("Output %s LT" % _fmt_lt(tot_out), PARCHMENT_LIGHT, Illustrated.SEPIA, AMBER_PAPER, 12))
	stats_row.add_child(_make_mini_badge("Index %d%%" % int(round(avg_p * 100.0)), PARCHMENT_LIGHT, Illustrated.SEPIA, _price_mult_color(avg_p), 12))

	# Top Produced Goods strip (clicking any jumps to that good in Trade Goods tab!)
	var top_goods: Array = Array(m.get("top_goods", []))
	if not top_goods.is_empty():
		_add_sub_heading(col, _t("ui.economy.markets.top_produced"))
		var tg_flow := HFlowContainer.new()
		tg_flow.add_theme_constant_override(&"h_separation", 6)
		tg_flow.add_theme_constant_override(&"v_separation", 5)
		col.add_child(tg_flow)
		for tg_v in top_goods:
			if not (tg_v is Dictionary):
				continue
			var tg: Dictionary = tg_v as Dictionary
			var gid: String = str(tg.get("id", ""))
			var gname: String = str(tg.get("name", gid))
			var gval: float = float(tg.get("value", 0.0))
			var gbtn := _make_good_chip_button(gid, gname, str(tg.get("icon", "")), "%s LT" % _fmt_lt(gval), 24, "MarketGood_%s_%s" % [mid_s.replace(":", "_"), gid])
			tg_flow.add_child(gbtn)
			if _first_focus_ctl == null:
				_first_focus_ctl = gbtn

	# Specialties strip (if any)
	var specs: Array = Array(m.get("specialties", []))
	if not specs.is_empty():
		_add_sub_heading(col, _t("ui.economy.markets.specialties"))
		var sp_flow := HFlowContainer.new()
		sp_flow.add_theme_constant_override(&"h_separation", 6)
		sp_flow.add_theme_constant_override(&"v_separation", 5)
		col.add_child(sp_flow)
		for sp_v in specs:
			if not (sp_v is Dictionary):
				continue
			var spd: Dictionary = sp_v as Dictionary
			var gid: String = str(spd.get("id", ""))
			var gname: String = str(spd.get("name", gid))
			var sbtn := _make_good_chip_button(gid, "✦ " + gname, str(spd.get("icon", "")), "", 22, "MarketSpec_%s_%s" % [mid_s.replace(":", "_"), gid])
			sp_flow.add_child(sbtn)

	# Class Price Indices compact pill row
	var cls_prices: Dictionary = Dictionary(m.get("class_prices", {}))
	if not cls_prices.is_empty():
		_add_sub_heading(col, _t("ui.economy.markets.class_prices"))
		var cp_flow := HFlowContainer.new()
		cp_flow.add_theme_constant_override(&"h_separation", 5)
		cp_flow.add_theme_constant_override(&"v_separation", 4)
		col.add_child(cp_flow)
		for cid in CLASS_ORDER:
			if not cls_prices.has(cid):
				continue
			var mult: float = float(cls_prices[cid])
			cp_flow.add_child(_make_class_price_pill(cid, mult))

	# Active Trade Links list
	var links: Array = Array(m.get("links", []))
	_add_sub_heading(col, _t("ui.economy.markets.active_links", {"n": links.size()}))
	if links.is_empty():
		col.add_child(_paper_label(_t("ui.economy.markets.no_links"), 13, Color("#5A4329")))
	else:
		var lk_flow := HFlowContainer.new()
		lk_flow.add_theme_constant_override(&"h_separation", 6)
		lk_flow.add_theme_constant_override(&"v_separation", 4)
		col.add_child(lk_flow)
		for l_v in links:
			if not (l_v is Dictionary):
				continue
			var lk: Dictionary = l_v as Dictionary
			var other_id: String = str(lk.get("other_market_id", ""))
			var other_name: String = str(lk.get("other_region_name", other_id))
			var dir_s: String = str(lk.get("direction", "balanced"))
			var flow_lt: float = float(lk.get("flow_lt", 0.0))
			var dir_badge: String = _t("ui.economy.markets.export") if dir_s == "export" else (_t("ui.economy.markets.import") if dir_s == "import" else _t("ui.economy.markets.balanced"))
			var lb := Button.new()
			lb.name = "TradeLink_%s_%s" % [mid_s.replace(":", "_"), other_id.replace(":", "_")]
			lb.text = "%s · %s · %s LT" % [other_name, dir_badge, _fmt_lt(flow_lt)]
			lb.custom_minimum_size = Vector2(0, 32)
			lb.accessibility_name = "Trade link to %s, %s, flow %s LT" % [other_name, dir_s, _fmt_lt(flow_lt)]
			_style_parchment_row_button(lb, false)
			lb.add_theme_font_size_override(&"font_size", 13)
			lb.add_theme_color_override(&"font_color", Illustrated.INK)
			TooltipLayer.set_tip(lb, {
				"title": "%s ←→ %s" % [rname, other_name],
				"fact": "%s · %s LT" % [dir_badge, _fmt_lt(flow_lt)],
				"summary": "Click to focus %s in Regional Markets." % other_name,
			})
			lb.pressed.connect(func(): select_focus(other_id))
			lk_flow.add_child(lb)

	return card


func _make_good_chip_button(good_id: String, label_txt: String, icon_path: String, value_txt: String, icon_px: int, node_name: String) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.custom_minimum_size = Vector2(0, maxi(32, icon_px + 10))
	btn.accessibility_name = "Inspect %s in Trade Goods ledger" % label_txt
	_style_parchment_row_button(btn, false)
	TooltipLayer.set_tip(btn, {
		"title": label_txt,
		"fact": value_txt if value_txt != "" else "Regional Specialty",
		"summary": "Click to open %s in the Trade Goods Ledger." % label_txt,
	})
	btn.pressed.connect(func(): select_focus("good:" + good_id))

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override(&"separation", 5)
	btn.add_child(hb)
	# Use a MarginContainer wrapper inside Button? No — Button sizes to text unless we set text or icon!
	# Setting btn.icon + btn.text keeps Button's native minimum size accurate with zero clipping!
	btn.remove_child(hb)
	hb.free()
	var tex: Texture2D = load_icon_texture(icon_path)
	if tex != null:
		btn.icon = tex
		btn.add_theme_constant_override(&"icon_max_width", icon_px)
	btn.text = ("%s  %s" % [label_txt, value_txt]) if value_txt != "" else label_txt
	btn.add_theme_font_size_override(&"font_size", 13)
	btn.add_theme_color_override(&"font_color", Illustrated.INK)
	return btn


func _make_class_price_pill(cid: String, mult: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "ClassPrice_" + cid
	p.focus_mode = Control.FOCUS_ALL
	p.add_theme_stylebox_override(&"panel", Illustrated.recess(PARCHMENT_LIGHT, Color(Illustrated.SEPIA, 0.7), 1, 4.0, 3))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 4)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(hb)
	var tex: Texture2D = load_icon_texture("res://assets/icons/trade_goods/class_%s.png" % cid)
	if tex != null:
		var ic := TextureRect.new()
		ic.texture = tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.custom_minimum_size = Vector2(20, 20)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(ic)
	var l := Label.new()
	l.text = "%.2f×" % mult
	l.add_theme_font_size_override(&"font_size", 12)
	l.add_theme_color_override(&"font_color", _price_mult_color(mult))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)
	p.accessibility_name = "%s price index %.2f times" % [cid, mult]
	TooltipLayer.set_tip(p, {
		"title": cid.to_upper(),
		"fact": "%.2f× (%d%%)" % [mult, int(round(mult * 100.0))],
		"summary": "Regional market price multiplier for raw trade-good class %s." % cid,
	})
	return p


# --- Visual Helpers ------------------------------------------------------------------------------

func _build_good_tooltip(g: Dictionary) -> Dictionary:
	var gname: String = str(g.get("name", g.get("id", "")))
	var gkind: String = str(g.get("kind", ""))
	var grarity: int = int(g.get("rarity", 1))
	var loc_mult: float = float(g.get("local_price_mult", 1.0))
	var loc_price: float = float(g.get("local_unit_price", g.get("unit_value", 1.0)))
	var min_m: Dictionary = Dictionary(g.get("min_market", {}))
	var max_m: Dictionary = Dictionary(g.get("max_market", {}))
	var lines: Array[String] = [
		"World seasonal output: %s LT (%d regions)" % [_fmt_lt(float(g.get("world_output", 0.0))), int(g.get("producing_regions", 0))],
		"World stock: %s LT · Local stock: %s LT" % [_fmt_lt(float(g.get("world_stock", 0.0))), _fmt_lt(float(g.get("local_stock", 0.0)))],
		"Local price: %.2f× (%s LT) · Scarcity: %.2f×" % [loc_mult, _fmt_lt(loc_price), float(g.get("local_scarcity", 1.0))],
	]
	if str(min_m.get("region_name", "")) != "" and str(max_m.get("region_name", "")) != "":
		lines.append("Cheapest: %s (%.2f×) · Priciest: %s (%.2f×)" % [
			str(min_m.get("region_name", "")), float(min_m.get("price_mult", 1.0)),
			str(max_m.get("region_name", "")), float(max_m.get("price_mult", 1.0)),
		])
	return {
		"id": "econ_good_" + str(g.get("id", "")),
		"title": "%s (%s)" % [gname, _rarity_label(grarity)],
		"fact": "%.2f× · %s LT" % [loc_mult, _fmt_lt(loc_price)],
		"summary": "%s · Class %s%s" % [str(KIND_LABELS.get(gkind, gkind)), str(g.get("good_class", "")), " · ✦ Regional Specialty" if bool(g.get("is_specialty", false)) else ""],
		"lines": lines,
	}


func _rarity_label(r: int) -> String:
	var words: Dictionary = Dictionary(cfg.get("rarity_words", {}))
	var w: String = str(words.get(str(r), ""))
	return "%s (R%d)" % [w, r] if w != "" else "Rarity %d" % r


static func _price_mult_color(mult: float) -> Color:
	if mult < 0.92:
		return CHEAP_GREEN
	if mult > 1.35:
		return EXPENSIVE_RED
	if mult > 1.12:
		return AMBER_PAPER
	return Illustrated.INK


static func _fmt_lt(v: float) -> String:
	if absf(v) >= 100.0:
		return str(int(round(v)))
	if absf(v - round(v)) < 0.05:
		return str(int(round(v)))
	return "%.1f" % v


static func _paper_label(text: String, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", px)
	l.add_theme_color_override(&"font_color", color)
	return l


static func _add_sub_heading(parent: Control, text: String) -> void:
	var h := Label.new()
	h.text = text
	h.theme_type_variation = &"RowLabel"
	h.add_theme_font_size_override(&"font_size", 12)
	h.add_theme_color_override(&"font_color", AMBER_PAPER)
	parent.add_child(h)
	var rule := ColorRect.new()
	rule.color = Color(Illustrated.SEPIA, 0.45)
	rule.custom_minimum_size = Vector2(0, 1)
	parent.add_child(rule)


static func _add_col_header(parent: Control, text: String, expand: bool, min_w: float = 0.0) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 11)
	l.add_theme_color_override(&"font_color", Color("#5A4329"))
	if expand:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		l.custom_minimum_size = Vector2(min_w, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	parent.add_child(l)


static func _add_cell_label(parent: Control, text: String, min_w: float, col: Color) -> void:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(min_w, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override(&"font_size", 12)
	l.add_theme_color_override(&"font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)


static func _make_metric_well(label_txt: String, value_txt: String, note_txt: String, value_col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override(&"panel", Illustrated.recess(PARCHMENT_LIGHT, Color(Illustrated.SEPIA, 0.65), 1, 6.0, 3))
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 1)
	p.add_child(col)
	var l := Label.new()
	l.text = label_txt
	l.add_theme_font_size_override(&"font_size", 11)
	l.add_theme_color_override(&"font_color", Color("#5A4329"))
	col.add_child(l)
	var v := Label.new()
	v.text = value_txt
	v.add_theme_font_size_override(&"font_size", 15)
	v.add_theme_color_override(&"font_color", value_col)
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(v)
	if note_txt != "":
		var n := Label.new()
		n.text = note_txt
		n.add_theme_font_size_override(&"font_size", 11)
		n.add_theme_color_override(&"font_color", Color("#5A4329"))
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(n)
	return p


static func _make_mini_badge(text: String, bg: Color, border: Color, fg: Color, font_px: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	p.add_theme_stylebox_override(&"panel", sb)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", font_px)
	l.add_theme_color_override(&"font_color", fg)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


static func _style_rosewood_button(b: Button, active: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = ROSEWOOD_ACTIVE if active else ROSEWOOD_BG
	normal.border_color = Illustrated.BRASS if active else Illustrated.BRASS_DIM
	normal.set_border_width_all(2 if active else 1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ROSEWOOD_HOVER
	hover.border_color = Color("#E6C882")
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = ROSEWOOD_DARK
	pressed.border_color = Illustrated.BRASS
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", pressed)
	b.add_theme_stylebox_override(&"hover_pressed", hover)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_font_size_override(&"font_size", 15)
	b.add_theme_color_override(&"font_color", Color("#F6ECD4") if active else Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF4DB"))
	b.add_theme_color_override(&"font_pressed_color", Illustrated.BRASS)
	b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF4DB"))
	b.add_theme_color_override(&"font_focus_color", Illustrated.BONE)


static func _style_pill_button(b: Button, active: bool, is_accent: bool = false) -> void:
	var normal := StyleBoxFlat.new()
	if active:
		normal.bg_color = ROSEWOOD_ACTIVE if not is_accent else Color("#4F3316")
		normal.border_color = Illustrated.BRASS
		normal.set_border_width_all(2)
	else:
		normal.bg_color = ROSEWOOD_BG
		normal.border_color = Illustrated.SEPIA
		normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 8.0
	normal.content_margin_right = 8.0
	normal.content_margin_top = 3.0
	normal.content_margin_bottom = 3.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ROSEWOOD_HOVER
	hover.border_color = Illustrated.BRASS
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", normal)
	b.add_theme_stylebox_override(&"hover_pressed", hover)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_font_size_override(&"font_size", 13)
	b.add_theme_color_override(&"font_color", Color("#FFF4DB") if active else Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF4DB"))
	b.add_theme_color_override(&"font_pressed_color", Color("#FFF4DB"))
	b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF4DB"))
	b.add_theme_color_override(&"font_focus_color", Illustrated.BONE)


static func _style_parchment_row_button(b: Button, selected: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = ROW_PAPER_SEL if selected else ROW_PAPER
	normal.border_color = Illustrated.BRASS if selected else Color(Illustrated.SEPIA, 0.55)
	normal.set_border_width_all(2 if selected else 1)
	normal.set_corner_radius_all(3)
	normal.content_margin_left = 8.0
	normal.content_margin_right = 8.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ROW_PAPER_HOVER
	hover.border_color = Illustrated.BRASS
	b.add_theme_stylebox_override(&"normal", normal)
	b.add_theme_stylebox_override(&"hover", hover)
	b.add_theme_stylebox_override(&"pressed", normal)
	b.add_theme_stylebox_override(&"hover_pressed", hover)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.INK, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.INK)
	b.add_theme_color_override(&"font_hover_color", Illustrated.INK)
	b.add_theme_color_override(&"font_pressed_color", Illustrated.INK)
	b.add_theme_color_override(&"font_hover_pressed_color", Illustrated.INK)
	b.add_theme_color_override(&"font_focus_color", Illustrated.INK)


# --- Sample Fixture for Isolated Tests & Visual QA -----------------------------------------------

## Returns a deterministic sample [method GameQuery.economy_view] snapshot for unit tests & visual QA.
static func sample_view() -> Dictionary:
	var sample_goods: Array[Dictionary] = [
		{
			"id": "xich_dong", "name": "Xích Đồng", "kind": "ore", "good_class": "ore1", "element": "kim",
			"rarity": 1, "unit_value": 15.0, "weight": 2.0,
			"icon": "res://assets/icons/trade_goods/xich_dong.png",
			"class_icon": "res://assets/icons/trade_goods/class_ore1.png",
			"is_specialty": false, "producing_regions": 4, "world_output": 420.0, "world_stock": 860.0,
			"avg_price_mult": 1.04, "local_price_mult": 0.88, "local_scarcity": 0.92, "local_stock": 280.0,
			"local_unit_price": 13.2,
			"min_market": {"market_id": "mk:1", "region_name": "Trung Châu", "price_mult": 0.88, "unit_price": 13.2},
			"max_market": {"market_id": "mk:2", "region_name": "Bắc Minh", "price_mult": 1.28, "unit_price": 19.2},
			"top_provinces": [
				{"province_id": 12, "name": "Xích Đồng Lĩnh", "region_name": "Trung Châu", "holder_name": "Thanh Vân Tông", "value": 185.0, "is_main_good": true},
				{"province_id": 27, "name": "Thiết Sơn Bảo", "region_name": "Bắc Minh", "holder_name": "Băng Tâm Các", "value": 110.0, "is_main_good": false},
			],
			"market_prices": [
				{"market_id": "mk:1", "region_id": "r1", "region_name": "Trung Châu", "holder_name": "Thanh Vân Tông", "price_mult": 0.88, "scarcity": 0.92, "unit_price": 13.2, "stock": 280.0, "supply": 240.0},
				{"market_id": "mk:2", "region_id": "r2", "region_name": "Bắc Minh", "holder_name": "Băng Tâm Các", "price_mult": 1.28, "scarcity": 1.18, "unit_price": 19.2, "stock": 95.0, "supply": 110.0},
			],
			"used_in_crafts": ["Artifacts (T1–T2)", "Talismans (T1)"],
		},
		{
			"id": "ngung_khi_thao", "name": "Ngưng Khí Thảo", "kind": "herb", "good_class": "herb1", "element": "moc",
			"rarity": 1, "unit_value": 12.0, "weight": 0.5,
			"icon": "res://assets/icons/trade_goods/ngung_khi_thao.png",
			"class_icon": "res://assets/icons/trade_goods/class_herb1.png",
			"is_specialty": false, "producing_regions": 5, "world_output": 510.0, "world_stock": 1120.0,
			"avg_price_mult": 0.98, "local_price_mult": 0.95, "local_scarcity": 0.96, "local_stock": 310.0,
			"local_unit_price": 11.4,
			"min_market": {"market_id": "mk:1", "region_name": "Trung Châu", "price_mult": 0.95, "unit_price": 11.4},
			"max_market": {"market_id": "mk:2", "region_name": "Bắc Minh", "price_mult": 1.16, "unit_price": 13.9},
			"top_provinces": [
				{"province_id": 5, "name": "Thanh Dược Cốc", "region_name": "Trung Châu", "holder_name": "Thanh Vân Tông", "value": 215.0, "is_main_good": true},
			],
			"market_prices": [
				{"market_id": "mk:1", "region_id": "r1", "region_name": "Trung Châu", "holder_name": "Thanh Vân Tông", "price_mult": 0.95, "scarcity": 0.96, "unit_price": 11.4, "stock": 310.0, "supply": 290.0},
				{"market_id": "mk:2", "region_id": "r2", "region_name": "Bắc Minh", "holder_name": "Băng Tâm Các", "price_mult": 1.16, "scarcity": 1.09, "unit_price": 13.9, "stock": 140.0, "supply": 120.0},
			],
			"used_in_crafts": ["Ngưng Khí Đan", "Hồi Xuân Tán"],
		},
		{
			"id": "yeu_dan", "name": "Yêu Đan", "kind": "beast", "good_class": "beast1", "element": "hoa",
			"rarity": 2, "unit_value": 45.0, "weight": 0.6,
			"icon": "res://assets/icons/trade_goods/yeu_dan.png",
			"class_icon": "res://assets/icons/trade_goods/class_beast1.png",
			"is_specialty": false, "producing_regions": 3, "world_output": 290.0, "world_stock": 420.0,
			"avg_price_mult": 1.15, "local_price_mult": 1.24, "local_scarcity": 1.12, "local_stock": 85.0,
			"local_unit_price": 55.8,
			"min_market": {"market_id": "mk:2", "region_name": "Bắc Minh", "price_mult": 1.02, "unit_price": 45.9},
			"max_market": {"market_id": "mk:1", "region_name": "Trung Châu", "price_mult": 1.24, "unit_price": 55.8},
			"top_provinces": [
				{"province_id": 41, "name": "Hàn Thú Lâm", "region_name": "Bắc Minh", "holder_name": "Băng Tâm Các", "value": 160.0, "is_main_good": true},
			],
			"market_prices": [
				{"market_id": "mk:2", "region_id": "r2", "region_name": "Bắc Minh", "holder_name": "Băng Tâm Các", "price_mult": 1.02, "scarcity": 0.99, "unit_price": 45.9, "stock": 190.0, "supply": 160.0},
				{"market_id": "mk:1", "region_id": "r1", "region_name": "Trung Châu", "holder_name": "Thanh Vân Tông", "price_mult": 1.24, "scarcity": 1.12, "unit_price": 55.8, "stock": 85.0, "supply": 90.0},
			],
			"used_in_crafts": ["Spirit Beasts & Insects", "Artifacts (T1–T2)"],
		},
		{
			"id": "thien_hoa_tinh", "name": "Thiên Hỏa Tinh", "kind": "special", "good_class": "special2", "element": "hoa",
			"rarity": 5, "unit_value": 420.0, "weight": 1.5,
			"icon": "res://assets/icons/trade_goods/thien_hoa_tinh.png",
			"class_icon": "res://assets/icons/trade_goods/class_special2.png",
			"is_specialty": true, "producing_regions": 1, "world_output": 140.0, "world_stock": 180.0,
			"avg_price_mult": 1.38, "local_price_mult": 1.46, "local_scarcity": 1.32, "local_stock": 22.0,
			"local_unit_price": 613.2,
			"min_market": {"market_id": "mk:2", "region_name": "Bắc Minh", "price_mult": 1.12, "unit_price": 470.4},
			"max_market": {"market_id": "mk:1", "region_name": "Trung Châu", "price_mult": 1.46, "unit_price": 613.2},
			"top_provinces": [
				{"province_id": 88, "name": "Xích Viêm Khẩu", "region_name": "Bắc Minh", "holder_name": "Băng Tâm Các", "value": 140.0, "is_main_good": true},
			],
			"market_prices": [
				{"market_id": "mk:2", "region_id": "r2", "region_name": "Bắc Minh", "holder_name": "Băng Tâm Các", "price_mult": 1.12, "scarcity": 1.05, "unit_price": 470.4, "stock": 110.0, "supply": 140.0},
				{"market_id": "mk:1", "region_id": "r1", "region_name": "Trung Châu", "holder_name": "Thanh Vân Tông", "price_mult": 1.46, "scarcity": 1.32, "unit_price": 613.2, "stock": 22.0, "supply": 0.0},
			],
			"used_in_crafts": ["High-Tier Catalysts", "Artifacts (T1–T5)"],
		},
	]
	var sample_markets: Array[Dictionary] = [
		{
			"market_id": "mk:1", "region_id": "r1", "region_name": "Trung Châu", "holder_name": "Thanh Vân Tông",
			"is_player_here": true, "avg_price_mult": 1.04, "total_output": 760.0, "total_stock": 1420.0,
			"province_count": 18, "avg_access": 0.91,
			"specialties": [],
			"top_goods": [
				{"id": "ngung_khi_thao", "name": "Ngưng Khí Thảo", "icon": "res://assets/icons/trade_goods/ngung_khi_thao.png", "good_class": "herb1", "value": 290.0},
				{"id": "xich_dong", "name": "Xích Đồng", "icon": "res://assets/icons/trade_goods/xich_dong.png", "good_class": "ore1", "value": 240.0},
			],
			"class_prices": {"herb1": 0.95, "herb2": 1.02, "herb3": 1.15, "ore1": 0.92, "ore2": 1.08, "beast1": 1.18, "beast2": 1.10, "special1": 1.22, "special2": 1.35},
			"links": [
				{"other_market_id": "mk:2", "other_region_name": "Bắc Minh", "flow_lt": 195.0, "direction": "export"},
			],
		},
		{
			"market_id": "mk:2", "region_id": "r2", "region_name": "Bắc Minh", "holder_name": "Băng Tâm Các",
			"is_player_here": false, "avg_price_mult": 1.11, "total_output": 600.0, "total_stock": 1160.0,
			"province_count": 14, "avg_access": 0.84,
			"specialties": [
				{"id": "thien_hoa_tinh", "name": "Thiên Hỏa Tinh", "icon": "res://assets/icons/trade_goods/thien_hoa_tinh.png", "good_class": "special2"},
			],
			"top_goods": [
				{"id": "yeu_dan", "name": "Yêu Đan", "icon": "res://assets/icons/trade_goods/yeu_dan.png", "good_class": "beast1", "value": 160.0},
				{"id": "thien_hoa_tinh", "name": "Thiên Hỏa Tinh", "icon": "res://assets/icons/trade_goods/thien_hoa_tinh.png", "good_class": "special2", "value": 140.0},
			],
			"class_prices": {"herb1": 1.12, "herb2": 1.08, "herb3": 1.04, "ore1": 1.20, "ore2": 1.10, "beast1": 1.02, "beast2": 0.98, "special1": 1.05, "special2": 1.12},
			"links": [
				{"other_market_id": "mk:1", "other_region_name": "Trung Châu", "flow_lt": 195.0, "direction": "import"},
			],
		},
	]
	var sample_classes: Array[Dictionary] = []
	for cid in CLASS_ORDER:
		var k: String = "herb" if cid.begins_with("herb") else ("ore" if cid.begins_with("ore") else ("beast" if cid.begins_with("beast") else "special"))
		var band: int = int(cid.substr(k.length()))
		sample_classes.append({
			"id": cid, "kind": k, "rarity_band": band,
			"icon": "res://assets/icons/trade_goods/class_%s.png" % cid,
			"world_output": 200.0, "world_stock": 350.0, "avg_price_mult": 1.05, "local_price_mult": 1.02,
		})
	return {
		"season": 1,
		"year": 1001,
		"player_market_id": "mk:1",
		"player_region_id": "r1",
		"player_region_name": "Trung Châu",
		"summary": {
			"total_goods": sample_goods.size(),
			"active_goods": sample_goods.size(),
			"specialty_count": 1,
			"market_count": sample_markets.size(),
			"active_links": 1,
			"world_output_lt": 1360.0,
			"world_stock_lt": 2580.0,
		},
		"goods": sample_goods,
		"markets": sample_markets,
		"classes": sample_classes,
	}
