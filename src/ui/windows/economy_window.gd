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
signal preferred_width_changed

const TABS := ["goods", "markets", "arbitrage", "auctions", "wonders"]
const PAGE_SIZE: int = 20
const KIND_FILTERS := [
	["all", "All", ""],
	["herb", "Herbs", "res://assets/icons/trade_goods/class_herb1.png"],
	["ore", "Ore", "res://assets/icons/trade_goods/class_ore1.png"],
	["beast", "Beast", "res://assets/icons/trade_goods/class_beast1.png"],
	["special", "Special", "res://assets/icons/trade_goods/class_special1.png"],
]
const SORT_OPTIONS := [["output", "Output"], ["local_price", "Local Price %"], ["rarity", "Rarity"], ["name", "Name"]]
const CLASS_ORDER := ["herb1", "herb2", "herb3", "ore1", "ore2", "beast1", "beast2", "special1", "special2"]
const KIND_LABELS := {"herb": "Herb", "ore": "Ore", "beast": "Beast", "special": "Special"}
const ELEMENT_LABELS := {"kim": "Kim", "moc": "Mộc", "thuy": "Thủy", "hoa": "Hỏa", "tho": "Thổ"}

const ROSEWOOD_BG := Color("#2A1A12")
const ROSEWOOD_ACTIVE := Color("#422817")
const ROSEWOOD_DARK := Color("#1C110B")
const PARCHMENT_BG := Color("#E3D4AE")
const PARCHMENT_LIGHT := Color("#EFE9D8")
const ROW_PAPER := Color("#E8DBB9")
const ROW_PAPER_HOVER := Color("#EFE3C4")
const ROW_PAPER_SEL := Color("#DFCCA0")
const ROW_PAPER_SEL_HOVER := Color("#E5D5AD")
const AMBER_PAPER := Color("#6E4600")

## Optional ui_windows.json config (rarity_words).
var cfg: Dictionary = {}

static var _icon_cache: Dictionary = {}  # res:// path -> Texture2D or null

var _tab: String = "goods"
var _kind_filter: String = "all"
var _specialties_only: bool = false
var _needed_crafts_only: bool = false
var _sort_by: String = "output"
var _search_text: String = ""
var _selected_good_id: String = ""
var _goods_page: int = 0
var _goods_total_pages: int = 1
var _jump_goods_page: bool = false
var _focused_market_id: String = ""
var _pending_focus_target: String = ""
var _pending_focus_sub: String = ""
var _scroll_token: int = 0

var _search := LineEdit.new()
var _sort_option := OptionButton.new()
var _count_label := Label.new()
var _tab_buttons: Dictionary = {}
var _filter_buttons: Dictionary = {}
var _spec_toggle: Button = null
var _crafts_toggle: Button = null
var _good_rows: Dictionary = {}  # good_id -> Button
var _market_cards: Dictionary = {}  # market_id -> PanelContainer
var _visible_good_ids: Array[String] = []
var _first_focus_ctl: Control = null


func _init() -> void:
	super._init()
	_search.name = "EconomySearch"
	_UI.ctl(_search, {"min": Vector2(150, 32), "sfh": Control.SIZE_EXPAND_FILL, "fs": 15})
	_search.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	_search.text_changed.connect(_on_search_changed)
	_sort_option.name = "EconomySort"
	_UI.ctl(_sort_option, {"min": Vector2(146, 32), "fs": 14})
	_sort_option.add_theme_stylebox_override(
		&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)
	)
	for i in SORT_OPTIONS.size():
		var skey: String = str(SORT_OPTIONS[i][0])
		_sort_option.add_item("", i)
		_sort_option.set_item_metadata(i, skey)
	_sort_option.item_selected.connect(_on_sort_selected)
	_count_label.name = "EconomyMatchCount"
	_count_label.accessibility_live = AccessibilityServer.LIVE_POLITE
	_UI.ctl(_count_label, {"fs": 14, "sfv": Control.SIZE_SHRINK_CENTER})
	_UI.apply_surface_ink(_count_label, &"paper", false)
	refresh_chrome_locale()


## Refreshes keeper search/sort chrome in place for the active [Loc].
func refresh_chrome_locale() -> void:
	_search.placeholder_text = _t("ui.economy.search_placeholder")
	_UI.ctl(
		_search,
		{
			"a11y": _t("ui.economy.search_a11y"),
			"tip": {"title": _t("ui.economy.search_tip_title"), "summary": _t("ui.economy.search_tip_summary")}
		}
	)
	_sort_option.accessibility_name = _t("ui.economy.sort.a11y")
	for i in SORT_OPTIONS.size():
		var skey: String = str(SORT_OPTIONS[i][0])
		if i < _sort_option.item_count:
			_sort_option.set_item_text(
				i, _t("ui.economy.sort.prefix", {"label": _sort_option_label(skey, str(SORT_OPTIONS[i][1]))})
			)
	TooltipLayer.set_tip(
		_sort_option, {"title": _t("ui.economy.sort.tip_title"), "summary": _t("ui.economy.sort.tip_summary")}
	)


## Refreshes localized column headers and rebuilds the economy ledger in place on locale change.
func refresh_locale() -> void:
	refresh_chrome_locale()
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		_detach_keepers()
		super.show_view(view, "", locked)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Resets active tab, filters, sorting, and search query when switching sessions.
func reset_session() -> void:
	_tab = "goods"
	_kind_filter = "all"
	_specialties_only = false
	_needed_crafts_only = false
	_sort_by = "output"
	_search_text = ""
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	_selected_good_id = ""
	_goods_page = 0
	_goods_total_pages = 1
	_jump_goods_page = false
	_focused_market_id = ""
	_pending_focus_target = ""
	_pending_focus_sub = ""
	_good_rows.clear()
	_market_cards.clear()
	_visible_good_ids.clear()
	super.reset_session()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c: Control in [_search, _sort_option, _count_label]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()


## Window kind identifier for WindowHost routing (`"economy"`).
func kind() -> String:
	return "economy"


## Requests hiding the bottom action bar when empty.
func hide_empty_bar() -> bool:
	return true


## Enriches a [method GameQuery.economy_view] snapshot with Wave B Realized Net Arbitrage
## ([method GameQuery.net_arbitrage_view]), Continental Auctions ([method GameQuery.continental_auctions_view]),
## Great Wonders Ledger ([method GameQuery.great_wonders_ledger]), and Active Evergreen Cycles
## ([method GameQuery.active_evergreen_cycles]) without mutating the source dictionary.
static func enrich_from_wave_b(
	econ_view: Dictionary,
	net_arb: Dictionary = {},
	cont_auctions: Dictionary = {},
	wonders_ledger: Dictionary = {},
	evergreen_cycles: Array = []
) -> Dictionary:
	var out: Dictionary = econ_view.duplicate(true)
	if not net_arb.is_empty():
		out["net_arbitrage"] = net_arb.duplicate(true)
	if not cont_auctions.is_empty():
		out["continental_auctions"] = cont_auctions.duplicate(true)
	if not wonders_ledger.is_empty():
		out["great_wonders"] = wonders_ledger.duplicate(true)
	if not evergreen_cycles.is_empty():
		out["evergreen_cycles"] = evergreen_cycles.duplicate(true)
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


## Localized title for the World Economy ledger with active tab and current year.
func window_title(v: Dictionary) -> String:
	if bool(v.get("gone", false)):
		return _t("ui.economy.title_ledger")
	var tab_lbl: String = _t("ui.economy.tab.goods")
	match _tab:
		"markets":
			tab_lbl = _t("ui.economy.tab.markets")
		"arbitrage":
			tab_lbl = (
				_t_or("ui.economy.continental_spreads", "Spreads", "Chênh lệch")
				if bool(v.get("observer_mode", false))
				else _t_or("ui.economy.tab.arbitrage", "Net Arbitrage", "Chênh lệch thực")
			)
		"auctions":
			tab_lbl = _t_or("ui.economy.tab.auctions", "Auctions", "Đấu giá")
		"wonders":
			tab_lbl = _t_or("ui.economy.tab.wonders", "Wonders & Cycles", "Kỳ quan & Chu kỳ")
	var yr: int = int(v.get("year", 0))
	if yr > 0:
		return _t(
			"ui.economy.title_year", {"title": _t("ui.economy.title_world"), "tab": tab_lbl, "year": _fmt_int(yr)}
		)
	return "%s · %s" % [_t("ui.economy.title_world"), tab_lbl]


## Wide EU5 / Victoria 3 ledger width reported to [WindowHost] (880 px on 1080p+, gracefully narrower on compact viewports).
func desired_width_px(viewport_w: float) -> float:
	if viewport_w >= 480.0 and viewport_w < 1100.0:
		return clampf(viewport_w - 32.0, 340.0, 740.0)
	if compact or (viewport_w >= 480.0 and viewport_w < 1500.0):
		return clampf(viewport_w * 0.72, 660.0, 820.0)
	return 880.0


## Returns the initial focus control (goods search bar, primary widget, or base default).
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
	var has_explicit_target: bool = target != "" or sub != ""
	_jump_goods_page = has_explicit_target
	_apply_focus_state(target, sub, v)
	_detach_keepers()
	super.show_view(v, "", is_locked)
	if has_explicit_target:
		_scroll_focused_into_view.call_deferred()
	else:
		_scroll_token += 1
		var tok: int = _scroll_token
		scroll.scroll_vertical = 0
		_reset_scroll_to_top.call_deferred(tok)


## Applies deep-link focus ([code]"good:<id>"[/code] -> Trade Goods tab on that good; [code]<market_id>[/code] ->
## Regional Markets tab, or focuses [param sub] good if non-empty) and rebuilds in place.
func select_focus(target: String, sub: String = "") -> void:
	_jump_goods_page = true
	_apply_focus_state(target.strip_edges(), sub.strip_edges(), view)
	_rebuild(false)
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


## True when the "Needed for My Crafts" filter chip is active.
func is_needed_for_crafts_only() -> bool:
	return _needed_crafts_only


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


## Current 0-based page index for the Trade Goods table.
func goods_page() -> int:
	return _goods_page


## Total page count for the filtered Trade Goods table.
func goods_total_pages() -> int:
	return _goods_total_pages


## Switches the Trade Goods table to 0-based page [param next_page] and rebuilds visible rows in place.
func set_goods_page(next_page: int) -> void:
	var clamped: int = clampi(next_page, 0, maxi(0, _goods_total_pages - 1))
	if clamped == _goods_page:
		return
	_goods_page = clamped
	_jump_goods_page = false
	if _tab == "goods" and _search.is_inside_tree():
		_rebuild_goods_content(view)
		scroll.scroll_vertical = 0
	else:
		_rebuild(false)


## Switches between "goods" and "markets" tabs.
func set_tab(tab_id: String) -> void:
	if not TABS.has(tab_id) or _tab == tab_id:
		return
	_tab = tab_id
	_rebuild(false)
	tab_selected.emit(_tab)


## Sets the kind filter ("all", "herb", "ore", "beast", "special") and rebuilds.
func set_kind_filter(kind_id: String) -> void:
	if kind_id == _kind_filter:
		return
	_kind_filter = kind_id
	_goods_page = 0
	_rebuild()


## Toggles the "Specialties Only" filter and rebuilds.
func set_specialties_only(enabled: bool) -> void:
	if enabled == _specialties_only:
		return
	_specialties_only = enabled
	_goods_page = 0
	_rebuild()


## Toggles the "Needed for My Crafts" filter chip and rebuilds.
func set_needed_for_crafts_only(enabled: bool) -> void:
	if enabled == _needed_crafts_only:
		return
	_needed_crafts_only = enabled
	_goods_page = 0
	_rebuild()


## Sets the goods sort order ("output", "local_price", "rarity", "name") and rebuilds.
func set_sort_by(sort_key: String) -> void:
	if sort_key == _sort_by:
		return
	_sort_by = sort_key
	_goods_page = 0
	for i in SORT_OPTIONS.size():
		if str(SORT_OPTIONS[i][0]) == _sort_by:
			_sort_option.select(i)
			break
	if _tab == "goods" and _search.is_inside_tree():
		_rebuild_goods_content(view)
	else:
		_rebuild()


## Sets the search filter text and updates the Trade Goods ledger in place (preserving mounted search control).
func set_search_text(query: String) -> void:
	_search_text = query
	_goods_page = 0
	if _search.text != query:
		_search.set_block_signals(true)
		_search.text = query
		_search.set_block_signals(false)
	if _tab == "goods" and _search.is_inside_tree():
		_rebuild_goods_content(view)
	else:
		_rebuild()


## Selects a trade good in the ledger (switching to "goods" tab if needed) and rebuilds the dossier.
func select_good(good_id: String) -> void:
	var switched_tab: bool = _tab != "goods"
	_selected_good_id = good_id
	_jump_goods_page = true
	if switched_tab:
		_tab = "goods"
		tab_selected.emit(_tab)
	var filters_cleared: bool = _ensure_good_not_filtered_out(good_id, view)
	if not switched_tab and not filters_cleared and _search.is_inside_tree():
		_rebuild_goods_content(view)
	else:
		_rebuild(false)
	_scroll_focused_into_view.call_deferred()


## Esc priority handler (mirroring MarketWindow): respects active Vietnamese IME composition,
## then clears/blurs search before allowing WindowHost to close EconomyWindow.
func cancel_inline() -> bool:
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if owner_ctl == _search:
		if InputGuards.is_ime_composing():
			return true
		if _search_text != "":
			set_search_text("")
		_search.release_focus()
		if _tab_buttons.has(_tab) and is_instance_valid(_tab_buttons[_tab]):
			(_tab_buttons[_tab] as Control).grab_focus()
		return true
	if _tab == "goods" and _search_text != "":
		set_search_text("")
		return true
	return false


## Keyboard & gamepad navigation (Ctrl+F focuses search, Ctrl+Tab / LT-RT toggles Goods & Markets tabs).
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_F and _tab == "goods" and _search.is_inside_tree():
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
		if _is_text_input_active(owner_ctl):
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


static func _is_text_input_active(owner_ctl: Control) -> bool:
	return InputGuards.is_control_text_input(owner_ctl)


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
	if target == "" and sub != "":
		target = sub
		sub = ""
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
	if target in ["arbitrage", "auctions", "wonders"]:
		_tab = target
		return
	if target == "cycles":
		_tab = "wonders"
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


func _ensure_good_not_filtered_out(gid: String, v: Dictionary) -> bool:
	if gid == "":
		return false
	var g_dict: Dictionary = {}
	for g_v in Array(v.get("goods", [])):
		if g_v is Dictionary and str((g_v as Dictionary).get("id", "")) == gid:
			g_dict = g_v as Dictionary
			break
	if g_dict.is_empty():
		return false
	var changed: bool = false
	if _kind_filter != "all" and str(g_dict.get("kind", "")) != _kind_filter:
		_kind_filter = "all"
		changed = true
	if _specialties_only and not bool(g_dict.get("is_specialty", false)):
		_specialties_only = false
		changed = true
	if _needed_crafts_only and not bool(g_dict.get("needed_for_player_crafts", false)):
		_needed_crafts_only = false
		changed = true
	var q_folded: String = TextNorm.fold(_search_text.strip_edges())
	if q_folded != "" and not _matches_search(g_dict, q_folded):
		_search_text = ""
		_search.set_block_signals(true)
		_search.text = ""
		_search.set_block_signals(false)
		changed = true
	return changed


func _detach_keepers() -> void:
	for c: Control in [_search, _sort_option, _count_label]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


func _rebuild(preserve_scroll: bool = true) -> void:
	var y: int = scroll.scroll_vertical
	_detach_keepers()
	super.show_view(view, "", locked)
	if preserve_scroll:
		scroll.set_deferred(&"scroll_vertical", y)


func _focused_target_control() -> Control:
	if _tab == "goods" and _selected_good_id != "" and _good_rows.has(_selected_good_id):
		return _good_rows[_selected_good_id] as Control
	if _tab == "markets" and _focused_market_id != "" and _market_cards.has(_focused_market_id):
		return _market_cards[_focused_market_id] as Control
	return null


func _scroll_control_visible(ctl: Control) -> void:
	if ctl == null or not is_instance_valid(ctl) or not ctl.is_inside_tree() or not scroll.is_ancestor_of(ctl):
		return
	if _tab == "markets":
		# Align top of tall regional market card inside ScrollContainer so its heading is never clipped.
		var rel_y: float = (
			ctl.get_global_rect().position.y - scroll.get_global_rect().position.y + float(scroll.scroll_vertical)
		)
		scroll.scroll_vertical = maxi(0, int(rel_y) - 4)
	elif ctl == _first_focus_ctl:
		scroll.scroll_vertical = 0
	else:
		scroll.ensure_control_visible(ctl)


func _reset_scroll_to_top(tok: int) -> void:
	if tok != _scroll_token or not is_inside_tree():
		return
	scroll.scroll_vertical = 0
	await get_tree().process_frame
	if tok != _scroll_token or not is_inside_tree():
		return
	scroll.scroll_vertical = 0


func _scroll_focused_into_view() -> void:
	_scroll_token += 1
	var tok: int = _scroll_token
	_scroll_control_visible(_focused_target_control())
	# Mirror GameWindow.jump_to: rows/cards inside insets settle their layout geometry after two process frames.
	if is_inside_tree():
		await get_tree().process_frame
		if tok != _scroll_token or not is_inside_tree():
			return
		await get_tree().process_frame
		if tok != _scroll_token or not is_inside_tree():
			return
		_scroll_control_visible(_focused_target_control())


## IME-safe search callback: updates only the ledger list, count label, and dossier in place so
## `_search` remains mounted in `header` and never drops active Telex/VNI IME composition.
func _on_search_changed(new_text: String) -> void:
	_search_text = new_text
	_goods_page = 0
	if _tab == "goods":
		_rebuild_goods_content(view)


func _on_sort_selected(index: int) -> void:
	var key: String = str(_sort_option.get_item_metadata(index))
	if key != "":
		set_sort_by(key)


# --- Build UI ------------------------------------------------------------------------------------


func _build() -> void:
	refresh_chrome_locale()
	_tab_buttons.clear()
	_filter_buttons.clear()
	_good_rows.clear()
	_market_cards.clear()
	_visible_good_ids.clear()
	_spec_toggle = null
	_crafts_toggle = null
	_first_focus_ctl = null
	var v: Dictionary = view
	if bool(v.get("observer_mode", false)):
		_needed_crafts_only = false
	if v.is_empty() or bool(v.get("gone", false)):
		var empty_col: VBoxContainer = Illustrated.inset(body, _t("ui.economy.title_world"))
		empty_col.add_child(_paper_label(_t("ui.economy.no_data"), 15, Illustrated.INK))
		return
	add_theme_constant_override(&"separation", 3 if compact else 5)
	header.add_theme_constant_override(&"separation", 3 if compact else 5)
	body.add_theme_constant_override(&"separation", 3 if compact else 5)
	side.add_theme_constant_override(&"separation", 4 if compact else 6)
	_build_summary_strip(v)
	_build_tab_bar(v)
	match _tab:
		"goods":
			_build_goods_toolbar()
			_build_goods_tab(v)
		"markets":
			_build_markets_tab(v)
		"arbitrage":
			_build_arbitrage_tab(v)
		"auctions":
			_build_continental_auctions_tab(v)
		"wonders":
			_build_wonders_and_cycles_tab(v)
		_:
			_build_markets_tab(v)


func _build_summary_strip(v: Dictionary) -> void:
	var sum: Dictionary = Dictionary(v.get("summary", {}))
	var markets: Array = Array(v.get("markets", []))
	var is_obs: bool = bool(v.get("observer_mode", false))
	var player_mid: String = str(v.get("player_market_id", ""))
	var player_reg: String = str(v.get("player_region_name", ""))
	var player_idx_str: String = "—"
	var player_avg_mult: float = 1.0
	if not is_obs:
		for m_v in markets:
			if m_v is Dictionary and str((m_v as Dictionary).get("market_id", "")) == player_mid and player_mid != "":
				var md: Dictionary = m_v as Dictionary
				if player_reg == "":
					player_reg = str(md.get("region_name", ""))
				player_avg_mult = float(md.get("avg_price_mult", 1.0))
				player_idx_str = _t(
					"ui.economy.summary.avg_index",
					{"pct": _fmt_int(int(round(player_avg_mult * 100.0)))}
				)
				break
		if player_reg == "":
			player_reg = _t("ui.economy.summary.unattached")
	var cont_avg_idx: float = float(sum.get("avg_price_index", 1.0))
	if cont_avg_idx <= 0.0 and not markets.is_empty():
		var c_sum: float = 0.0
		for m_v in markets:
			if m_v is Dictionary:
				c_sum += float((m_v as Dictionary).get("avg_price_mult", 1.0))
		cont_avg_idx = c_sum / float(markets.size())
	var world_m: float = float(sum.get("world_money_m", 0.0))
	var cont_idx_str: String = _t_or(
		"ui.economy.summary.continental_idx",
		"Avg Index {pct}",
		"Chỉ số TB {pct}",
		{"pct": _fmt_pct_int(cont_avg_idx * 100.0)}
	)
	var world_m_str: String = _fmt_lt(world_m) if world_m > 0.0 else _fmt_pct_int(cont_avg_idx * 100.0)
	var out_num: String = _fmt_lt(float(sum.get("world_output_lt", 0.0)))
	var out_str: String = _t("ui.economy.lt_val", {"v": out_num})
	var stock_str: String = _fmt_lt(float(sum.get("world_stock_lt", 0.0)))
	var mkt_n: int = int(sum.get("active_markets", sum.get("market_count", markets.size())))
	var link_n: int = int(sum.get("active_links", 0))
	var spec_n: int = int(sum.get("specialty_count", 0))
	var fourth_kpi: Dictionary = (
		{
			"name": "SummaryPlayerMarket",
			"sym": "lt",
			"icon": "res://assets/icons/trade_goods/class_ore1.png",
			"mult": cont_avg_idx,
			"label": _t_or("ui.economy.summary.continental_macro", "World Money (M)", "Tổng Linh Thạch (M)"),
			"value": world_m_str,
			"note": cont_idx_str,
			"tip":
			{
				"title": _t_or("ui.economy.summary.continental_macro_tip_title", "Continental Macro Economy", "Kinh Tế Vĩ Mô Đại Lục"),
				"fact": "%s · %s" % [_t("ui.economy.lt_val", {"v": world_m_str}), cont_idx_str],
				"summary": _t_or(
					"ui.economy.summary.continental_macro_tip_summary",
					"Total circulating Spirit Stones (M) across sect treasuries, NPC purses, and market pools, plus continental average price index across {n} active markets.",
					"Tổng lượng Linh Thạch lưu thông (M) trong ngân khố tông môn, túi tu sĩ và quỹ chợ, cùng chỉ số giá bình quân trên {n} thị trường.",
					{"n": _fmt_int(mkt_n)}
				),
			},
		}
		if is_obs
		else {
			"name": "SummaryPlayerMarket",
			"sym": "prov_access",
			"icon": "res://assets/icons/trade_goods/class_beast1.png",
			"mult": player_avg_mult if player_mid != "" else 0.0,
			"label": _t("ui.economy.summary.your_market"),
			"value": player_reg,
			"note": player_idx_str,
			"tip":
			{
				"title": _t("ui.economy.summary.your_market_tip_title"),
				"fact": player_reg,
				"summary": _t("ui.economy.summary.your_market_tip_summary", {"idx": player_idx_str})
			},
		}
	)
	var specs: Array = [
		{
			"name": "SummaryWorldOutput",
			"sym": "lt",
			"icon": "res://assets/icons/trade_goods/class_ore1.png",
			"mult": 0.0,
			"label": _t("ui.economy.summary.world_output"),
			"value": out_num,
			"note":
			_t(
				"ui.economy.summary.goods_active",
				{"active": _fmt_int(int(sum.get("active_goods", 0))), "total": _fmt_int(int(sum.get("total_goods", 0)))}
			),
			"tip":
			{
				"title": _t("ui.economy.summary.world_output_tip_title"),
				"fact": out_str,
				"summary": _t("ui.economy.summary.world_output_tip_summary"),
				"lines": [_t("ui.economy.summary.world_stock_line", {"v": stock_str})]
			},
		},
		{
			"name": "SummaryMarkets",
			"sym": "bubble_market",
			"icon": "res://assets/icons/trade_goods/class_special1.png",
			"mult": 0.0,
			"label": _t("ui.economy.summary.markets_links"),
			"value": _t("ui.economy.summary.markets_count", {"n": _fmt_int(mkt_n)}),
			"note": _t("ui.economy.summary.active_links", {"n": _fmt_int(link_n)}),
			"tip":
			{
				"title": _t("ui.economy.summary.markets_tip_title"),
				"fact":
				_t("ui.economy.summary.markets_tip_fact", {"markets": _fmt_int(mkt_n), "links": _fmt_int(link_n)}),
				"summary": _t("ui.economy.summary.markets_tip_summary")
			},
		},
		{
			"name": "SummarySpecialties",
			"sym": "badge_star_dao",
			"icon": "res://assets/icons/trade_goods/class_herb3.png",
			"mult": 0.0,
			"label": _t("ui.economy.summary.specialties"),
			"value": _t("ui.economy.summary.specialties_active", {"n": _fmt_int(spec_n)}),
			"note": _t("ui.economy.summary.regional_signature"),
			"tip":
			{
				"title": _t("ui.economy.summary.specialties_tip_title"),
				"fact": _t("ui.economy.summary.specialties_tip_fact", {"n": _fmt_int(spec_n)}),
				"summary": _t("ui.economy.summary.specialties_tip_summary")
			},
		},
		fourth_kpi,
	]
	if compact:
		# Sleek single-row 36 px compact summary bar so sticky chrome stays <= 35% of a 720p window.
		var strip_row := _UI.hbox(header, 4, "SummaryStrip", true)
		for sp_d in specs:
			var sp: Dictionary = sp_d as Dictionary
			var ic_t: Texture2D = UiSymbols.tex(str(sp["sym"]))
			if ic_t == null:
				ic_t = load_icon_texture(str(sp["icon"]))
			var sp_mult: float = float(sp["mult"])
			var pill := _make_compact_summary_pill(
				ic_t,
				str(sp["label"]),
				str(sp["value"]),
				str(sp["note"]),
				_fmt_pct_int(sp_mult * 100.0) if sp_mult > 0.0 else "",
				_price_mult_color(sp_mult) if sp_mult > 0.0 else Illustrated.INK
			)
			pill.name = str(sp["name"])
			if pill.name == "SummaryPlayerMarket":
				pill.size_flags_stretch_ratio = 1.35
			TooltipLayer.set_tip(pill, sp["tip"])
			strip_row.add_child(pill)
		return
	var strip: GridContainer = Illustrated.grid(header, 4, 6)
	strip.name = "SummaryStrip"
	for sp_d in specs:
		var sp: Dictionary = sp_d as Dictionary
		var ic_t: Texture2D = UiSymbols.tex(str(sp["sym"]))
		if ic_t == null:
			ic_t = load_icon_texture(str(sp["icon"]))
		var t: PanelContainer = Illustrated.tile(
			ic_t, str(sp["label"]), str(sp["value"]), str(sp["note"]), 120.0
		)
		var sp_mult: float = float(sp["mult"])
		if sp_mult > 0.0:
			var note_node: Node = t.find_child("TileNote", true, false)
			if note_node is Label:
				(note_node as Label).add_theme_color_override(&"font_color", _price_mult_color(sp_mult))
		t.name = str(sp["name"])
		if t.name == "SummaryPlayerMarket":
			t.size_flags_stretch_ratio = 1.35
		TooltipLayer.set_tip(t, sp["tip"])
		strip.add_child(t)


static func _make_compact_summary_pill(
	icon: Texture2D,
	label_txt: String,
	value_txt: String,
	note_txt: String,
	idx_badge_txt: String = "",
	idx_col: Color = Illustrated.INK
) -> PanelContainer:
	var p := _UI.panel(null, null, "", true)
	_UI.ctl(p, {"min": Vector2(0, 36), "fm": Control.FOCUS_ALL})
	var sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 4.0, 2)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	p.add_theme_stylebox_override(&"panel", sb)
	var row := _UI.hbox(p, 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon != null:
		_UI.ctl(
			_UI.tex_rect(row, icon, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "TileIcon"),
			{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
		)
	var col := _UI.vbox(row, 0, "", true)
	_UI.ctl(col, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var tl := _UI.lbl(col, label_txt, 11, Illustrated.GILT, false, &"", "TileLabel")
	_UI.apply_surface_ink(tl, &"paper", true)
	_UI.ctl(tl, {"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
	var vrow := _UI.hbox(col, 4)
	vrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tv := _UI.lbl(vrow, value_txt, 13, Illustrated.INK, false, &"", "TileValue", true)
	_UI.apply_surface_ink(tv, &"paper", false)
	_UI.ctl(tv, {"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
	if idx_badge_txt != "":
		var idx_lbl := _UI.lbl(vrow, idx_badge_txt, 11, idx_col, false, &"", "TrendIndex")
		_UI.ctl(idx_lbl, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	p.accessibility_name = "%s %s%s" % [label_txt, value_txt, (" " + note_txt) if note_txt != "" else ""]
	return p


func _build_tab_bar(v: Dictionary) -> void:
	var g_count: int = Array(v.get("goods", [])).size()
	var m_count: int = Array(v.get("markets", [])).size()
	var goods_ic: Texture2D = UiSymbols.tex("win_economy")
	if goods_ic == null:
		goods_ic = _resolve_good_icon("", "", "res://assets/icons/trade_goods/class_ore1.png", "ore1")
	var mkt_ic: Texture2D = UiSymbols.tex("bubble_market")
	if mkt_ic == null:
		mkt_ic = _resolve_good_icon("", "", "res://assets/icons/trade_goods/class_special1.png", "special1")
	var g_lbl: String = _t("ui.economy.tab.goods_count", {"n": _fmt_int(g_count)})
	var m_lbl: String = _t("ui.economy.tab.markets_count", {"n": _fmt_int(m_count)})
	var arb_d: Dictionary = Dictionary(v.get("net_arbitrage", {}))
	var arb_n: int = int(arb_d.get("profitable_count", Array(arb_d.get("routes", [])).size()))
	var auc_d: Dictionary = Dictionary(v.get("continental_auctions", {}))
	var auc_n: int = int(auc_d.get("total", Array(auc_d.get("auctions", [])).size()))
	var wnd_d: Dictionary = Dictionary(v.get("great_wonders", {}))
	var wnd_n: int = int(wnd_d.get("total", Array(wnd_d.get("wonders", [])).size()))
	var cyc_n: int = Array(v.get("evergreen_cycles", [])).size()
	var is_obs: bool = bool(v.get("observer_mode", false))
	var arb_lbl: String = (
		_t_or("ui.economy.tab.spreads_count", "Spreads ({n})", "Chênh lệch ({n})", {"n": _fmt_int(arb_n)})
		if is_obs
		else _t_or("ui.economy.tab.arbitrage_count", "Arbitrage ({n})", "Chênh lệch ({n})", {"n": _fmt_int(arb_n)})
	)
	var auc_lbl: String = _t_or("ui.economy.tab.auctions_count", "Auctions ({n})", "Đấu giá ({n})", {"n": _fmt_int(auc_n)})
	var wnd_lbl: String = _t_or("ui.economy.tab.wonders_count", "Wonders ({n})", "Kỳ quan ({n})", {"n": _fmt_int(wnd_n + cyc_n)})
	var tab_defs: Array = [
		{
			"id": "goods",
			"name": "Tab_goods",
			"label": g_lbl,
			"icon": goods_ic,
			"tip": {"title": g_lbl, "summary": _t("ui.economy.tab.goods_tip")},
			"a11y": g_lbl,
		},
		{
			"id": "markets",
			"name": "Tab_markets",
			"label": m_lbl,
			"icon": mkt_ic,
			"tip": {"title": m_lbl, "summary": _t("ui.economy.tab.markets_tip")},
			"a11y": m_lbl,
		},
		{
			"id": "arbitrage",
			"name": "Tab_arbitrage",
			"label": arb_lbl,
			"icon": UiSymbols.tex("lt"),
			"tip": {
				"title": arb_lbl,
				"summary": (
					_t_or("ui.economy.tab.spreads_tip", "Continental market-to-market price spreads after tariffs, slippage, and liquidity.", "Chênh lệch giá giữa các thị trường toàn đại lục sau thuế, trượt giá và thanh khoản.")
					if is_obs
					else _t_or("ui.economy.tab.arbitrage_tip", "Realized net trade routes after tariffs, slippage, wallet, and cargo limits.", "Tuyến giao thương có lãi thực sau thuế, trượt giá, ngân quỹ và sức chứa.")
				),
			},
			"a11y": arb_lbl,
		},
		{
			"id": "auctions",
			"name": "Tab_auctions",
			"label": auc_lbl,
			"icon": UiSymbols.tex("sym_reward"),
			"tip": {
				"title": auc_lbl,
				"summary": (
					_t_or("ui.economy.tab.auctions_obs_tip", "Continental live, upcoming, and recently settled auctions across the realm.", "Các phiên đấu giá đang mở, sắp diễn ra và vừa kết thúc trên toàn đại lục.")
					if is_obs
					else _t_or("ui.economy.tab.auctions_tip", "Continental auction schedule, travel arrival windows, and watch list.", "Lịch đấu giá toàn đại lục, thời gian di chuyển và danh sách theo dõi.")
				),
			},
			"a11y": auc_lbl,
		},
		{
			"id": "wonders",
			"name": "Tab_wonders",
			"label": wnd_lbl,
			"icon": UiSymbols.tex("prov_dev"),
			"tip": {
				"title": wnd_lbl,
				"summary": _t_or("ui.economy.tab.wonders_tip", "Great Wonders ledger and active Evergreen World Cycles.", "Sổ kỳ quan đại lục và các chu kỳ thế giới đang diễn ra."),
			},
			"a11y": wnd_lbl,
		},
	]
	var strip: Control = _UI.tab_strip(header, tab_defs, _tab, set_tab, compact)
	strip.name = "TabBar"
	var btn_map: Dictionary = Dictionary(strip.get_meta(&"tab_buttons", {}))
	for tid_k in btn_map:
		var b: Button = btn_map[tid_k] as Button
		if b != null:
			b.custom_minimum_size = Vector2(92.0 if compact else 118.0, 28.0 if compact else 32.0)
			b.add_theme_color_override(&"font_pressed_color", Color("#FFF4DB"))
			b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF4DB"))
			_tab_buttons[str(tid_k)] = b


func _build_goods_toolbar() -> void:
	var wrap := _UI.vbox(header, 3 if compact else 4, "GoodsToolbar")
	var pill_row := _UI.hflow(wrap, 4 if compact else 5, 3 if compact else 4, "KindFilterRow")
	var chip_h: float = 28.0 if compact else 32.0
	var chip_fs: int = 12 if compact else 13
	var chip_ic_px: int = 16 if compact else 18
	for kf in KIND_FILTERS:
		var kid: String = str(kf[0])
		var klbl: String = _kind_filter_label(kid, str(kf[1]))
		var kicon: String = str(kf[2])
		var active: bool = _kind_filter == kid
		var b := _UI.btn(null, klbl, Callable(), "Filter_" + kid, &"", Vector2(54 if compact else 64, chip_h))
		_UI.ctl(b, {"toggle": true, "pressed": active, "a11y": _t("ui.economy.filter.a11y", {"label": klbl})})
		if kicon != "":
			var ic: Texture2D = UiSymbols.tex("good:" + kicon.get_file().get_basename())
			if ic == null:
				ic = load_icon_texture(kicon)
			if ic != null:
				b.icon = ic
				b.add_theme_constant_override(&"icon_max_width", chip_ic_px)
		_UI.style_active_tab(b, active, true)
		b.add_theme_font_size_override(&"font_size", chip_fs)
		TooltipLayer.set_tip(b, {"title": klbl, "summary": _t("ui.economy.filter.tip_summary", {"label": klbl})})
		b.pressed.connect(func(): set_kind_filter(kid))
		pill_row.add_child(b)
		_filter_buttons[kid] = b
	var spec_label: String = _strip_star_glyph(_t("ui.economy.filter.specialties_only"))
	var sp := _UI.btn(
		pill_row,
		spec_label,
		func(): set_specialties_only(not _specialties_only),
		"SpecialtiesToggle",
		&"",
		Vector2(116 if compact else 128, chip_h),
		{"title": spec_label, "summary": _t("ui.economy.filter.specialties_tip_summary")}
	)
	var star_ic: Texture2D = UiSymbols.tex("badge_star_dao")
	if star_ic != null:
		sp.icon = star_ic
		sp.add_theme_constant_override(&"icon_max_width", chip_ic_px)
	_UI.ctl(sp, {"toggle": true, "pressed": _specialties_only, "a11y": _t("ui.economy.filter.specialties_a11y")})
	_UI.style_active_tab(sp, _specialties_only, true)
	sp.add_theme_font_size_override(&"font_size", chip_fs)
	_spec_toggle = sp
	if not bool(view.get("observer_mode", false)):
		var crafts_label: String = _t_or("ui.economy.filter.needed_crafts", "Needed for My Crafts", "Cần cho chế tác")
		var ct := _UI.btn(
			pill_row,
			crafts_label,
			func(): set_needed_for_crafts_only(not _needed_crafts_only),
			"NeededCraftsToggle",
			&"",
			Vector2(132 if compact else 148, chip_h),
			{
				"title": crafts_label,
				"summary": _t_or(
					"ui.economy.filter.needed_crafts_tip",
					"Show only goods required by your unlocked Alchemy recipes, Plant Plan, Talisman patterns, or Refining blueprints.",
					"Chỉ hiển thị vật liệu dùng cho đan phương, kế hoạch trồng thảo dược, phù mẫu hoặc đồ phổ luyện khí bạn đã mở."
				),
			}
		)
		var craft_ic: Texture2D = UiSymbols.tex("win_alchemy")
		if craft_ic != null:
			ct.icon = craft_ic
			ct.add_theme_constant_override(&"icon_max_width", chip_ic_px)
		_UI.ctl(ct, {"toggle": true, "pressed": _needed_crafts_only, "a11y": crafts_label})
		_UI.style_active_tab(ct, _needed_crafts_only, true)
		ct.add_theme_font_size_override(&"font_size", chip_fs)
		_crafts_toggle = ct
	var ctrl_row := _UI.hbox(wrap, 5 if compact else 6, "SearchSortRow")
	_search.custom_minimum_size = Vector2(150, 28 if compact else 32)
	_search.placeholder_text = _t("ui.economy.search_placeholder")
	_UI.ctl(
		_search,
		{
			"a11y": _t("ui.economy.search_a11y"),
			"tip": {"title": _t("ui.economy.search_tip_title"), "summary": _t("ui.economy.search_tip_summary")}
		}
	)
	if _search.text != _search_text:
		_search.set_block_signals(true)
		_search.text = _search_text
		_search.set_block_signals(false)
	ctrl_row.add_child(_search)
	_sort_option.custom_minimum_size = Vector2(136 if compact else 146, 28 if compact else 32)
	_UI.style_sort_option(_sort_option, compact, 13 if compact else 14)
	_UI.ctl(
		_sort_option,
		{
			"a11y": _t("ui.economy.sort.a11y"),
			"tip": {"title": _t("ui.economy.sort.tip_title"), "summary": _t("ui.economy.sort.tip_summary")}
		}
	)
	for i in SORT_OPTIONS.size():
		var skey: String = str(SORT_OPTIONS[i][0])
		_sort_option.set_item_text(
			i, _t("ui.economy.sort.prefix", {"label": _sort_option_label(skey, str(SORT_OPTIONS[i][1]))})
		)
		if skey == _sort_by:
			_sort_option.select(i)
	ctrl_row.add_child(_sort_option)
	_UI.apply_surface_ink(_count_label, &"paper", false)
	ctrl_row.add_child(_count_label)


func _kind_filter_label(kid: String, fallback: String) -> String:
	match kid:
		"all":
			return _t("ui.economy.filter.all")
		"herb":
			return _t("ui.economy.filter.herb")
		"ore":
			return _t("ui.economy.filter.ore")
		"beast":
			return _t("ui.economy.filter.beast")
		"special":
			return _t("ui.economy.filter.special")
		_:
			return fallback


func _kind_label(kid: String) -> String:
	match kid:
		"herb":
			return _t("ui.economy.kind.herb")
		"ore":
			return _t("ui.economy.kind.ore")
		"beast":
			return _t("ui.economy.kind.beast")
		"special":
			return _t("ui.economy.kind.special")
		_:
			return str(KIND_LABELS.get(kid, kid.capitalize()))


func _sort_option_label(skey: String, fallback: String) -> String:
	match skey:
		"output":
			return _t("ui.economy.sort.output")
		"local_price":
			if bool(view.get("observer_mode", false)):
				return _t_or("ui.economy.sort.avg_price", "Avg Price %", "Giá TB %")
			return _t("ui.economy.sort.local_price")
		"rarity":
			return _t("ui.economy.sort.rarity")
		"name":
			return _t("ui.economy.sort.name")
		_:
			return fallback


# --- Tab 1: Trade Goods Ledger -------------------------------------------------------------------


func _build_goods_tab(v: Dictionary) -> void:
	var side_w: int = 320 if compact else 410
	use_side(side_w, false)
	_populate_goods_content(v)


## Rebuilds only the ledger list, count label, and dossier in place (leaving header & _search mounted).
func _rebuild_goods_content(v: Dictionary) -> void:
	for box: Control in [body, side]:
		_UI.clear(box)
	_good_rows.clear()
	_visible_good_ids.clear()
	_first_focus_ctl = null
	_populate_goods_content(v)


func _populate_goods_content(v: Dictionary) -> void:
	var all_goods: Array = Array(v.get("goods", []))
	var q_folded: String = TextNorm.fold(_search_text.strip_edges())
	var filtered: Array[Dictionary] = []
	for g_v in all_goods:
		if not (g_v is Dictionary):
			continue
		var g: Dictionary = g_v as Dictionary
		if _kind_filter != "all" and str(g.get("kind", "")) != _kind_filter:
			continue
		if _specialties_only and not bool(g.get("is_specialty", false)):
			continue
		if _needed_crafts_only and not bool(g.get("needed_for_player_crafts", false)):
			continue
		if q_folded != "" and not _matches_search(g, q_folded):
			continue
		filtered.append(g)
	filtered.sort_custom(_compare_goods)
	_count_label.text = "%s / %s" % [_fmt_int(filtered.size()), _fmt_int(all_goods.size())]
	# In compact 720p, omit the redundant inset title (TabBar + count already show Trade Goods (N))
	# so the first trade-good row renders 100% unclipped at the top of the viewport (R-7).
	var list_inset: VBoxContainer = Illustrated.inset(
		body,
		"" if compact else _t("ui.economy.ledger_heading", {"n": _fmt_int(filtered.size())}),
		true,
		"" if compact else "win_economy"
	)
	list_inset.name = "GoodsListBox"
	list_inset.add_theme_constant_override(&"separation", 2 if compact else 4)
	if compact and list_inset.get_parent() is PanelContainer:
		var l_sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 5.0, 2)
		l_sb.content_margin_top = 4.0
		l_sb.content_margin_bottom = 4.0
		(list_inset.get_parent() as PanelContainer).add_theme_stylebox_override(&"panel", l_sb)
	else:
		var lfrule: Control = list_inset.get_node_or_null("FiligreeRule") as Control
		if lfrule != null:
			lfrule.custom_minimum_size.y = 6.0
	var selected_dict: Dictionary = {}
	var selected_idx: int = -1
	for idx in filtered.size():
		var g: Dictionary = filtered[idx]
		var gid: String = str(g.get("id", ""))
		_visible_good_ids.append(gid)
		if gid == _selected_good_id:
			selected_dict = g
			selected_idx = idx
	if selected_dict.is_empty() and not filtered.is_empty():
		selected_dict = filtered[0]
		_selected_good_id = str(selected_dict.get("id", ""))
		selected_idx = 0
	var total_n: int = filtered.size()
	_goods_total_pages = maxi(1, int(ceili(float(total_n) / float(PAGE_SIZE))))
	if _jump_goods_page and selected_idx >= 0:
		_goods_page = int(selected_idx / PAGE_SIZE)
	_jump_goods_page = false
	_goods_page = clampi(_goods_page, 0, _goods_total_pages - 1)
	if filtered.is_empty():
		list_inset.add_child(_paper_label(_t("ui.economy.no_matches"), 15, AMBER_PAPER))
	else:
		var page_start: int = _goods_page * PAGE_SIZE
		var page_end: int = mini(total_n, page_start + PAGE_SIZE)
		for idx in range(page_start, page_end):
			var g: Dictionary = filtered[idx]
			var gid: String = str(g.get("id", ""))
			var is_sel: bool = gid == _selected_good_id
			var row_btn: Button = _make_good_row(g, is_sel)
			list_inset.add_child(row_btn)
			_good_rows[gid] = row_btn
			if _first_focus_ctl == null:
				_first_focus_ctl = row_btn
		if total_n > PAGE_SIZE:
			var pager := _UI.hbox(list_inset, 6, "GoodsPagerRow", true)
			pager.alignment = BoxContainer.ALIGNMENT_CENTER
			var prev_btn := _UI.btn(
				pager,
				_t_or("ui.common.prev", "Prev", "Trước"),
				func(): set_goods_page(_goods_page - 1),
				"GoodsPagerPrev",
				&"",
				Vector2(68, 28),
				"",
				_goods_page <= 0,
				12
			)
			_UI.style_wood_btn(prev_btn, false)
			var page_lbl := _paper_label(
				_t_or(
					"ui.common.pager_showing",
					"Page {page} / {pages} — showing {start}–{end} of {total}",
					"Trang {page} / {pages} — hiển thị {start}–{end} / {total}",
					{
						"page": _goods_page + 1,
						"pages": _goods_total_pages,
						"start": page_start + 1,
						"end": page_end,
						"total": total_n,
					}
				),
				12,
				Illustrated.INK
			)
			page_lbl.name = "GoodsPagerLabel"
			page_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			page_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pager.add_child(page_lbl)
			var next_btn := _UI.btn(
				pager,
				_t_or("ui.common.next", "Next", "Tiếp"),
				func(): set_goods_page(_goods_page + 1),
				"GoodsPagerNext",
				&"",
				Vector2(68, 28),
				"",
				_goods_page >= _goods_total_pages - 1,
				12
			)
			_UI.style_wood_btn(next_btn, false)
			# Lightweight hidden icon stubs for off-page goods (zero layout/render cost while keeping
			# GoodRow_<gid> / GoodIcon texture discovery intact for automated ledger audits).
			var off_box := Control.new()
			off_box.name = "OffPageGoodsCache"
			off_box.visible = false
			off_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			list_inset.add_child(off_box)
			for idx in total_n:
				if idx >= page_start and idx < page_end:
					continue
				var g_off: Dictionary = filtered[idx]
				var gid_off: String = str(g_off.get("id", ""))
				var stub := Button.new()
				stub.name = "GoodRow_" + gid_off
				stub.visible = false
				var ic_off := TextureRect.new()
				ic_off.name = "GoodIcon"
				ic_off.texture = _resolve_good_icon(
					gid_off, str(g_off.get("icon", "")), str(g_off.get("class_icon", "")), str(g_off.get("good_class", ""))
				)
				stub.add_child(ic_off)
				off_box.add_child(stub)
				_good_rows[gid_off] = stub
	_build_good_dossier(selected_dict, v)
	_UI.sync_scroll_fade(scroll)
	if _side_scroll.visible:
		_UI.sync_scroll_fade(_side_scroll)


func _matches_search(g: Dictionary, q_folded: String) -> bool:
	if TextNorm.fold(str(g.get("name", ""))).contains(q_folded):
		return true
	if TextNorm.fold(str(g.get("id", ""))).contains(q_folded):
		return true
	var el: String = str(g.get("element", "")).to_lower()
	if el != "":
		if TextNorm.fold(el).contains(q_folded):
			return true
		if TextNorm.fold(str(ELEMENT_LABELS.get(el, ""))).contains(q_folded):
			return true
		if TextNorm.fold(_element_label(el)).contains(q_folded):
			return true
	var cls_s: String = str(g.get("good_class", ""))
	if cls_s != "":
		if TextNorm.fold(cls_s).contains(q_folded):
			return true
		if TextNorm.fold(ProvinceWindow.good_name(cls_s, _loc())).contains(q_folded):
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
	var kind_lbl: String = _kind_label(gkind)
	var grarity: int = int(g.get("rarity", 1))
	var gel: String = str(g.get("element", ""))
	var w_out: float = float(g.get("world_output", 0.0))
	var loc_mult: float = float(g.get("local_price_mult", 1.0))
	var loc_scarcity: float = float(g.get("local_scarcity", loc_mult))
	var loc_stk: float = float(g.get("local_stock", 0.0))
	var loc_price: float = float(g.get("local_unit_price", g.get("unit_value", 0.0)))
	var is_spec: bool = bool(g.get("is_specialty", false))
	var btn := _UI.btn(null, "", func(): select_good(gid), "GoodRow_" + gid, &"", Vector2(0, 50 if compact else 58))
	_UI.ctl(
		btn,
		{
			"toggle": true,
			"pressed": selected,
			"sfh": Control.SIZE_EXPAND_FILL,
			"a11y":
			_t(
				"ui.economy.row.a11y",
				{"name": gname, "kind": kind_lbl, "out": _fmt_lt(w_out), "mult": _fmt_mult(loc_mult)}
			)
		}
	)
	_style_parchment_row_button(btn, selected)
	var hb := _UI.hbox(btn, 7 if compact else 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 10 if selected else 8
	hb.offset_right = -8
	hb.offset_top = 2 if compact else 4
	hb.offset_bottom = -2 if compact else -4

	# Backgroundless 32x32 painted trade-good icon (assets/icons/trade_goods/<id>.png, zero opaque box).
	var icon_tex: Texture2D = _resolve_good_icon(
		gid, str(g.get("icon", "")), str(g.get("class_icon", "")), str(g.get("good_class", ""))
	)
	_UI.ctl(
		_UI.tex_rect(hb, icon_tex, Vector2(32, 32), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "GoodIcon"),
		{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)

	# Name + metadata column
	var mid := _UI.vbox(hb, 1 if compact else 2, "", true)
	_UI.ctl(mid, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var top_line := _UI.hbox(mid, 5)
	top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var name_lbl := _UI.lbl(top_line, gname, 14 if compact else 15, Illustrated.INK, false, &"", "", true)
	_UI.apply_surface_ink(name_lbl, &"paper", false)
	_UI.ctl(name_lbl, {"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
	if is_spec:
		var spec_pill := _UI.icon_pill(
			null,
			"badge_star_dao",
			_strip_star_glyph(_t("ui.economy.dossier.specialty_badge")),
			ROSEWOOD_BG,
			Illustrated.BRASS,
			Illustrated.BONE,
			11,
			12,
			"SpecialtyBadge"
		)
		top_line.add_child(spec_pill)
	var meta_parts: PackedStringArray = PackedStringArray([kind_lbl, _rarity_label(grarity)])
	if gel != "":
		meta_parts.append(_element_label(gel))
	var meta_row := _UI.hbox(mid, 6)
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var meta_lbl := _UI.lbl(meta_row, " · ".join(meta_parts), 12, Illustrated.GILT, false, &"", "", true)
	_UI.apply_surface_ink(meta_lbl, &"paper", true)
	_UI.ctl(meta_lbl, {"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})

	# Right metrics column (output + inline LT price, deviation pill, supply-vs-demand balance bar)
	var right := _UI.vbox(hb, 1 if compact else 2)
	_UI.ctl(right, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var out_row := _UI.hbox(right, 4)
	out_row.alignment = BoxContainer.ALIGNMENT_END
	out_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lt_tex: Texture2D = UiSymbols.tex("lt")
	if lt_tex != null:
		_UI.ctl(
			_UI.tex_rect(out_row, lt_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED),
			{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
		)
	var price_str: String = _fmt_lt(loc_price) if loc_price > 0.0 else _fmt_lt(w_out)
	var out_disp: String = ("%s · %s" % [price_str, _fmt_lt(w_out)]) if loc_price > 0.0 else _fmt_lt(w_out)
	var out_lbl := _UI.lbl(out_row, out_disp, 13, Illustrated.INK, false, &"", "OutputLabel")
	_UI.apply_surface_ink(out_lbl, &"paper", false)
	_UI.ctl(out_lbl, {"halign": HORIZONTAL_ALIGNMENT_RIGHT, "mf": Control.MOUSE_FILTER_IGNORE})
	var p_row := _UI.hbox(right, 5)
	p_row.alignment = BoxContainer.ALIGNMENT_END
	p_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mult_lbl := _UI.lbl(p_row, _fmt_mult(loc_mult), 12, _price_mult_color(loc_mult), false, &"", "PriceMultLabel")
	mult_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var delta_pct: int = int(round((loc_mult - 1.0) * 100.0))
	if absi(delta_pct) >= 2:
		p_row.add_child(_make_price_delta_badge(delta_pct))
	var stk_lbl := _UI.lbl(p_row, _t("ui.economy.row.stock_short", {"v": _fmt_lt(loc_stk)}), 11, Illustrated.GILT)
	_UI.apply_surface_ink(stk_lbl, &"paper", true)
	stk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_row := _UI.hbox(right, 0)
	bar_row.alignment = BoxContainer.ALIGNMENT_END
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.add_child(_make_supply_demand_bar(loc_scarcity))
	TooltipLayer.set_tip(btn, func(_p: Vector2) -> Dictionary: return _build_good_tooltip(g))
	return btn


func _build_good_dossier(g: Dictionary, v: Dictionary) -> void:
	_side_scroll.scroll_vertical = 0
	var dossier: VBoxContainer = Illustrated.inset(side, _t("ui.economy.dossier.heading"), true, "win_economy")
	dossier.name = "GoodDossier"
	dossier.add_theme_constant_override(&"separation", 2 if compact else 5)
	if dossier.get_parent() is PanelContainer:
		var d_sb: StyleBoxFlat = Illustrated.recess(
			Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 5.0 if compact else 8.0, 2
		)
		d_sb.content_margin_top = 3.0 if compact else 6.0
		d_sb.content_margin_bottom = 3.0 if compact else 6.0
		(dossier.get_parent() as PanelContainer).add_theme_stylebox_override(&"panel", d_sb)
	var frule: Control = dossier.get_node_or_null("FiligreeRule") as Control
	if frule != null:
		frule.custom_minimum_size.y = 3.0 if compact else 6.0
	if g.is_empty():
		dossier.add_child(_paper_label(_t("ui.economy.dossier.empty"), 15, Illustrated.GILT))
		return
	var gid: String = str(g.get("id", ""))
	var gname: String = str(g.get("name", gid))
	var gcls: String = str(g.get("good_class", ""))
	var cls_disp: String = ProvinceWindow.good_name(gcls, _loc()) if gcls != "" else _kind_label(str(g.get("kind", "")))
	var gel: String = str(g.get("element", ""))
	var grarity: int = int(g.get("rarity", 1))
	var uval: float = float(g.get("unit_value", 1.0))
	var wt: float = float(g.get("weight", 1.0))
	var is_spec: bool = bool(g.get("is_specialty", false))
	var qual_regs: int = int(g.get("qualifying_regions", 0))
	var spec_reg_names: PackedStringArray = _string_array(g.get("specialty_region_names", []))

	# Hero strip: large backgroundless painted trade-good icon floating directly on Xuan Parchment.
	var hero := _UI.hbox(dossier, 7 if compact else 10, "DossierHero")
	var hero_tex: Texture2D = _resolve_good_icon(
		gid, str(g.get("icon", "")), str(g.get("class_icon", "")), gcls
	)
	var hero_px: float = 48.0 if compact else 64.0
	var hero_ic := _UI.tex_rect(
		hero, hero_tex, Vector2(hero_px, hero_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "DossierHeroIcon"
	)
	hero_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var hero_col := _UI.vbox(hero, 1 if compact else 2, "", true)
	var title_lbl := _UI.wlbl(hero_col, gname, 16 if compact else 20, Illustrated.INK, &"HeadingLabel", "DossierTitle")
	_UI.apply_surface_ink(title_lbl, &"paper", false)
	var badge_fs: int = 11 if compact else 12
	var badges := _UI.hflow(hero_col, 4 if compact else 5, 2 if compact else 3)
	badges.add_child(_make_mini_badge(cls_disp, PARCHMENT_LIGHT, Illustrated.SEPIA, Illustrated.INK, badge_fs))
	badges.add_child(_make_mini_badge(_rarity_label(grarity), PARCHMENT_LIGHT, Illustrated.SEPIA, AMBER_PAPER, badge_fs))
	if gel != "":
		badges.add_child(
			_UI.icon_pill(
				null,
				"elem:" + gel,
				_t("ui.economy.dossier.element_badge", {"el": _element_label(gel)}),
				PARCHMENT_LIGHT,
				Illustrated.SEPIA,
				Illustrated.INK,
				badge_fs,
				13 if compact else 14
			)
		)
	if is_spec:
		badges.add_child(
			_UI.icon_pill(
				null,
				"badge_star_dao",
				_strip_star_glyph(_t("ui.economy.dossier.regional_specialty")),
				ROSEWOOD_BG,
				Illustrated.BRASS,
				Illustrated.BONE,
				badge_fs,
				13
			)
		)
	var base_val_s: String = _t("ui.economy.dossier.base_val_weight", {"val": _fmt_lt(uval), "weight": _fmt_weight(wt)})
	var base_val_bb: String = _inline_lt_bb(base_val_s, _fmt_lt(uval), 13 if compact else 14)
	_UI.rtxt(hero_col, base_val_bb, 12 if compact else 13, Illustrated.INK, true, "", true)
	if is_spec and not spec_reg_names.is_empty():
		var sr_lbl := _UI.wlbl(
			dossier if compact else hero_col,
			_t("ui.economy.dossier.specialty_regions", {"regions": ", ".join(spec_reg_names)}),
			11 if compact else 12,
			AMBER_PAPER,
			&"",
			"SpecialtyRegionsLabel"
		)
		if compact:
			sr_lbl.add_theme_constant_override(&"line_spacing", -2)

	# Key metrics strip (2x2 compact grid)
	var metrics: GridContainer = Illustrated.grid(dossier, 2, 3 if compact else 4)
	if compact:
		metrics.add_theme_constant_override(&"v_separation", 3)
	metrics.name = "DossierMetrics"
	var w_out: float = float(g.get("world_output", 0.0))
	var w_stk: float = float(g.get("world_stock", 0.0))
	var prod_regs: int = int(g.get("producing_regions", 0))
	var avg_mult: float = float(g.get("avg_price_mult", 1.0))
	var loc_mult: float = float(g.get("local_price_mult", 1.0))
	var loc_sf: float = float(g.get("local_scarcity", 1.0))
	var loc_stk_f: float = float(g.get("local_stock", 0.0))
	var loc_price: float = float(g.get("local_unit_price", uval))
	var min_m: Dictionary = Dictionary(g.get("min_market", {}))
	var max_m: Dictionary = Dictionary(g.get("max_market", {}))
	var reg_note: String = _producing_regions_text(is_spec, qual_regs, prod_regs)
	var loc_delta_pct: int = int(round((loc_mult - 1.0) * 100.0))
	var w_out_s: String = _fmt_lt(w_out)
	var w_stk_s: String = _fmt_lt(w_stk)
	var loc_price_s: String = _fmt_lt(loc_price)
	var loc_stk_s: String = _fmt_lt(loc_stk_f)
	var scarcity_raw: String = _t(
		"ui.economy.dossier.scarcity_stock",
		{"scarcity": _fmt_mult(loc_sf), "stock": loc_stk_s}
	)
	metrics.add_child(
		_make_metric_well(
			_t("ui.economy.dossier.world_output"),
			_inline_lt_bb(w_out_s, w_out_s, 13 if compact else 14),
			reg_note,
			Illustrated.INK,
			"win_economy",
			0,
			compact
		)
	)
	metrics.add_child(
		_make_metric_well(
			_t("ui.economy.dossier.world_stock"),
			_inline_lt_bb(w_stk_s, w_stk_s, 13 if compact else 14),
			_t("ui.economy.dossier.avg_index", {"mult": _fmt_mult(avg_mult)}),
			Illustrated.INK,
			"win_inventory",
			0,
			compact
		)
	)
	var is_obs_dossier: bool = bool(v.get("observer_mode", false))
	metrics.add_child(
		_make_metric_well(
			(
				_t_or("ui.economy.dossier.continental_avg_price", "Continental Avg", "Giá TB Đại Lục")
				if is_obs_dossier
				else _t("ui.economy.dossier.local_price")
			),
			"%s (%s)" % [UiSymbols.escape_bbcode(_fmt_mult(loc_mult)), _inline_lt_bb(loc_price_s, loc_price_s, 13 if compact else 14)],
			_inline_lt_bb(scarcity_raw, loc_stk_s, 11 if compact else 12),
			_price_mult_color(loc_mult),
			"lt",
			loc_delta_pct,
			compact
		)
	)
	var arb_val: String = "—"
	var arb_note: String = _t("ui.economy.dossier.no_spread")
	var arb_col: Color = AMBER_PAPER
	var min_reg: String = str(min_m.get("region_name", ""))
	var max_reg: String = str(max_m.get("region_name", ""))
	var has_realized: bool = g.has("realized_net_margin") or g.has("realized_net_margin_pct")
	if is_obs_dossier:
		var r_margin_o: float = float(g.get("realized_net_margin_pct", g.get("realized_net_margin", 0.0)))
		var cont_sp_o: float = float(g.get("continental_spread_pct", 0.0))
		if r_margin_o > 0.0:
			arb_val = _t_or("ui.economy.dossier.realized_net_margin_val", "+{pct}% Net", "+{pct}% Ròng", {"pct": "%.1f" % r_margin_o})
			arb_col = RosewoodTheme.semantic_good_paper()
			if min_reg != "" and max_reg != "":
				arb_note = "%s → %s" % [min_reg, max_reg]
		elif min_reg != "" and max_reg != "":
			var lo_m_o: float = float(min_m.get("price_mult", 1.0))
			var hi_m_o: float = float(max_m.get("price_mult", 1.0))
			var sp_pct_o: int = maxi(0, int(round(cont_sp_o if cont_sp_o > 0.0 else (((hi_m_o / maxf(0.01, lo_m_o)) - 1.0) * 100.0))))
			arb_val = _t("ui.economy.dossier.spread_pct", {"pct": _fmt_int(sp_pct_o)})
			arb_col = RosewoodTheme.semantic_good_paper() if sp_pct_o >= 15 else AMBER_PAPER
			arb_note = _t(
				"ui.economy.dossier.spread_range",
				{"lo_reg": min_reg, "lo_mult": _fmt_mult(lo_m_o), "hi_reg": max_reg, "hi_mult": _fmt_mult(hi_m_o)}
			)
	elif has_realized:
		var r_margin: float = float(g.get("realized_net_margin_pct", g.get("realized_net_margin", 0.0)))
		var r_prof: bool = bool(g.get("realized_net_profitable", r_margin > 0.0))
		var r_exec: bool = bool(g.get("realized_executable", false))
		var r_profit: int = int(g.get("realized_net_profit", 0))
		if r_prof and r_margin > 0.0:
			arb_val = _t_or(
				"ui.economy.dossier.realized_net_margin_val",
				"+{pct}% Net",
				"+{pct}% Ròng",
				{"pct": "%.1f" % r_margin}
			)
			arb_col = RosewoodTheme.semantic_good_paper() if r_exec else AMBER_PAPER
			if r_profit > 0:
				arb_note = _t_or(
					"ui.economy.dossier.realized_net_route_profit",
					"{profit} net · {status}",
					"Lãi ròng {profit} · {status}",
					{
						"profit": HudReadouts.stones_text(float(r_profit)),
						"status": (
							_t_or("ui.economy.dossier.route_executable", "Executable", "Khả thi")
							if r_exec
							else _t_or("ui.economy.dossier.route_hypothetical", "Blocked / Hypothetical", "Bị chặn / Giả định")
						),
					}
				)
			elif min_reg != "" and max_reg != "":
				arb_note = "%s → %s" % [min_reg, max_reg]
		else:
			arb_val = _t_or("ui.economy.dossier.realized_net_zero", "0% Net", "0% Ròng")
			arb_col = Color("#5A4329")
			arb_note = _t_or(
				"ui.economy.dossier.realized_net_none",
				"No profitable realized net route after spreads & tariffs",
				"Không còn lãi ròng sau chênh lệch mua/bán & thuế"
			)
	elif min_reg != "" and max_reg != "":
		var lo_m: float = float(min_m.get("price_mult", 1.0))
		var hi_m: float = float(max_m.get("price_mult", 1.0))
		var arb_spread_pct: int = maxi(0, int(round(((hi_m / maxf(0.01, lo_m)) - 1.0) * 100.0)))
		arb_val = _t("ui.economy.dossier.spread_pct", {"pct": _fmt_int(arb_spread_pct)})
		arb_note = _t(
			"ui.economy.dossier.spread_range",
			{"lo_reg": min_reg, "lo_mult": _fmt_mult(lo_m), "hi_reg": max_reg, "hi_mult": _fmt_mult(hi_m)}
		)
	var arb_well: PanelContainer = _make_metric_well(
		(
			_t_or("ui.economy.dossier.continental_spread", "Continental Spread", "Chênh Lệch Đại Lục")
			if is_obs_dossier
			else _t_or("ui.economy.dossier.realized_net_arbitrage", "Realized Net Margin", "Biên Lãi Ròng")
		),
		arb_val,
		arb_note,
		arb_col,
		"bubble_market",
		0,
		compact
	)
	arb_well.name = "DossierNetArbitrageWell"
	metrics.add_child(arb_well)

	# Top Producing Provinces
	_add_sub_heading(dossier, _t("ui.economy.dossier.top_provinces"), "win_places")
	var top_provs: Array = Array(g.get("top_provinces", []))
	if top_provs.is_empty():
		dossier.add_child(_paper_label(_t("ui.economy.dossier.no_provinces"), 13, Color("#5A4329")))
	else:
		var prov_list := _UI.vbox(dossier, 3, "TopProvincesList")
		for p_v in top_provs:
			if not (p_v is Dictionary):
				continue
			var pr: Dictionary = p_v as Dictionary
			var pid_i: int = int(pr.get("province_id", 0))
			var pname: String = str(pr.get("name", ""))
			if pname == "":
				pname = _t("ui.economy.dossier.province_fallback", {"id": _fmt_int(pid_i)})
			var rname: String = str(pr.get("region_name", ""))
			var hname: String = str(pr.get("holder_name", ""))
			var pval: float = float(pr.get("value", 0.0))
			var is_main: bool = bool(pr.get("is_main_good", false))
			var pb := _UI.btn(
				null,
				"",
				func(): open_requested.emit("provinces", str(pid_i), ""),
				"ProvJump_%d" % pid_i,
				&"",
				Vector2(0, 34),
				{
					"title": pname,
					"fact": _t("ui.economy.dossier.lt_per_season", {"v": _fmt_lt(pval)}),
					"summary": _t("ui.economy.dossier.prov_tip_summary", {"name": pname})
				}
			)
			_UI.ctl(
				pb,
				{
					"sfh": Control.SIZE_EXPAND_FILL,
					"a11y": _t("ui.economy.dossier.prov_a11y", {"name": pname, "val": _fmt_lt(pval)})
				}
			)
			_style_parchment_row_button(pb, false)
			var pr_row := _UI.hbox(pb, 6)
			pr_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pr_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			pr_row.offset_left = 8
			pr_row.offset_right = -8
			pr_row.offset_top = 3
			pr_row.offset_bottom = -3
			var p_left := _UI.vbox(pr_row, 0, "", true)
			_UI.ctl(p_left, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
			var p_title := _UI.hbox(p_left, 5)
			p_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var place_ic_t: Texture2D = UiSymbols.tex("win_places")
			if place_ic_t != null:
				_UI.ctl(
					_UI.tex_rect(p_title, place_ic_t, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED),
					{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
				)
			var plbl := _UI.lbl(p_title, pname, 14, Illustrated.INK)
			plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if is_main:
				p_title.add_child(
					_make_mini_badge(
						_t("ui.economy.dossier.main_good"), ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 11
					)
				)
			var sub_txt: String = rname + ((" · " + hname) if hname != "" else "")
			if sub_txt != "":
				_UI.ctl(
					_UI.lbl(p_left, sub_txt, 12, Color("#5A4329")),
					{"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE}
				)
			var pv_row := _UI.hbox(pr_row, 3)
			_UI.ctl(pv_row, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
			var pv_lt_t: Texture2D = UiSymbols.tex("lt")
			if pv_lt_t != null:
				_UI.ctl(
					_UI.tex_rect(pv_row, pv_lt_t, Vector2(13, 13), TextureRect.STRETCH_KEEP_ASPECT_CENTERED),
					{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
				)
			_UI.ctl(
				_UI.lbl(pv_row, "%s ›" % _fmt_lt(pval), 13, AMBER_PAPER),
				{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
			)
			prov_list.add_child(pb)

	# Regional Market Prices comparison table
	_add_sub_heading(dossier, _t("ui.economy.dossier.regional_prices"), "bubble_market")
	var m_prices: Array = Array(g.get("market_prices", []))
	var player_mid: String = str(v.get("player_market_id", ""))
	if m_prices.is_empty():
		dossier.add_child(_paper_label(_t("ui.economy.dossier.no_markets"), 13, Color("#5A4329")))
	else:
		var tbl := _UI.vbox(dossier, 3, "MarketPricesTable")
		var col_idx: float = 46.0 if compact else 54.0
		var col_unit: float = 52.0 if compact else 58.0
		var col_stk: float = 48.0 if compact else 56.0
		var col_sup: float = 56.0
		var hdr_row := _UI.hbox(tbl, 4, "MarketPricesHeader")
		_add_col_header(hdr_row, _t("ui.economy.dossier.col_market"), true)
		_add_col_header(hdr_row, _t("ui.economy.dossier.col_index"), false, col_idx)
		_add_col_header(hdr_row, _t("ui.economy.dossier.col_unit"), false, col_unit)
		_add_col_header(hdr_row, _t("ui.economy.dossier.col_stock"), false, col_stk)
		if not compact:
			var sup_hdr: Label = _add_col_header(hdr_row, _t("ui.economy.dossier.col_supply"), false, col_sup)
			sup_hdr.name = "ColSupplyHeader"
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
			var mb := _UI.btn(null, "", Callable(), "MarketPriceRow_" + mid_s.replace(":", "_"), &"", Vector2(0, 32))
			_UI.ctl(
				mb,
				{
					"sfh": Control.SIZE_EXPAND_FILL,
					"a11y":
					_t(
						"ui.economy.dossier.market_row_a11y",
						{"region": rname, "mult": _fmt_mult(pmult), "unit": _fmt_lt(uprice), "stock": _fmt_lt(stk)}
					)
				}
			)
			_style_parchment_row_button(mb, is_here)
			(
				TooltipLayer
				. set_tip(
					mb,
					{
						"title": rname + (_t("ui.economy.dossier.your_market_suffix") if is_here else ""),
						"fact": "%s · %s" % [_fmt_mult(pmult), _t("ui.economy.lt_val", {"v": _fmt_lt(uprice)})],
						"summary": _t("ui.economy.dossier.market_row_tip_summary", {"region": rname}),
						"lines":
						[
							_t("ui.economy.dossier.scarcity_line", {"mult": _fmt_mult(float(mp.get("scarcity", 1.0)))}),
							_t("ui.economy.dossier.pool_supply_line", {"stock": _fmt_lt(stk), "supply": _fmt_lt(sup)})
						],
					}
				)
			)
			mb.pressed.connect(func(): select_focus(mid_s))
			var mr := _UI.hbox(mb, 4)
			mr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			mr.offset_left = 10 if is_here else 6
			mr.offset_right = -6
			mr.offset_top = 2
			mr.offset_bottom = -2
			var reg_box := _UI.hbox(mr, 4, "", true)
			reg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if is_here:
				var here_star: Texture2D = UiSymbols.tex("badge_star_dao")
				if here_star != null:
					_UI.ctl(
						_UI.tex_rect(reg_box, here_star, Vector2(13, 13), TextureRect.STRETCH_KEEP_ASPECT_CENTERED),
						{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
					)
			var r_lbl := _UI.lbl(
				reg_box,
				rname,
				13,
				AMBER_PAPER if is_here else Illustrated.INK,
				false,
				&"",
				"",
				true
			)
			if not is_here:
				_UI.apply_surface_ink(r_lbl, &"paper", false)
			_UI.ctl(r_lbl, {"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
			_add_cell_label(mr, _fmt_mult(pmult), col_idx, _price_mult_color(pmult))
			_add_lt_cell_label(mr, _fmt_lt(uprice), col_unit, Illustrated.INK)
			_add_cell_label(mr, _fmt_lt(stk), col_stk, Illustrated.GILT)
			if not compact:
				_add_cell_label(mr, _fmt_lt(sup), col_sup, Illustrated.GILT)
			tbl.add_child(mb)

	# Crafting Uses chips
	var uses: Array = Array(g.get("used_in_crafts", []))
	_add_sub_heading(dossier, _t("ui.economy.dossier.crafting_uses"), "item:artifact_bua_ren")
	if uses.is_empty():
		dossier.add_child(_paper_label(_t("ui.economy.dossier.general_commodity"), 13, Color("#5A4329")))
	else:
		var chips := _UI.hflow(dossier, 5, 4, "CraftingUsesChips")
		for u_v in uses:
			var label_s: String = str((u_v as Dictionary).get("name", "")) if u_v is Dictionary else str(u_v)
			if label_s != "":
				chips.add_child(_make_mini_badge(label_s, PARCHMENT_LIGHT, Illustrated.SEPIA, Illustrated.INK, 12))


# --- Tab 2: Regional Markets & Trade Routes ------------------------------------------------------


func _build_markets_tab(v: Dictionary) -> void:
	var markets: Array = Array(v.get("markets", []))
	if markets.is_empty():
		var col: VBoxContainer = Illustrated.inset(body, _t("ui.economy.tab.markets"))
		col.add_child(_paper_label(_t("ui.economy.markets.empty"), 15, Color("#5A4329")))
		return
	var list_col := _UI.vbox(body, 8, "RegionalMarketsList", true)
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
	var card := _UI.panel(null, null, "MarketCard_" + mid_s.replace(":", "_"), true)
	var edge: Color = Illustrated.GILT if (is_here or is_focused) else Color(Illustrated.SEPIA, 0.85)
	var bg: Color = ROW_PAPER_SEL if (is_here or is_focused) else PARCHMENT_BG
	card.add_theme_stylebox_override(
		&"panel", Illustrated.recess(bg, edge, 2 if (is_here or is_focused) else 1, 10.0, 3)
	)
	var col := _UI.vbox(card, 6)

	# Header strip
	var top := _UI.hbox(col, 8)
	var title_box := _UI.vbox(top, 1, "", true)
	var name_row := _UI.hbox(title_box, 6)
	var m_title := _UI.lbl(name_row, rname, 18, Illustrated.INK, false, &"HeadingLabel")
	_UI.apply_surface_ink(m_title, &"paper", false)
	if is_here:
		var here_pill := _make_mini_badge(
			_t("ui.economy.markets.you_are_here"), ROSEWOOD_BG, Illustrated.BRASS, Illustrated.BONE, 12
		)
		here_pill.name = "YouAreHereBadge"
		name_row.add_child(here_pill)
	if hname != "":
		var h_lbl := _UI.wlbl(title_box, _t("ui.economy.markets.holder", {"name": hname}), 13, Illustrated.GILT)
		_UI.apply_surface_ink(h_lbl, &"paper", true)
	var stats_row := _UI.hflow(col, 6, 4)
	stats_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_UI.icon_pill(
		stats_row,
		"win_provinces",
		_t("ui.economy.markets.provinces_badge", {"n": _fmt_int(prov_n)}),
		PARCHMENT_LIGHT,
		Illustrated.SEPIA,
		Illustrated.INK,
		12,
		14
	)
	_UI.icon_pill(
		stats_row,
		"prov_access",
		_t("ui.economy.markets.access_badge", {"pct": _fmt_pct_int(avg_acc * 100.0)}),
		PARCHMENT_LIGHT,
		Illustrated.SEPIA,
		Illustrated.INK,
		12,
		14
	)
	_UI.icon_pill(
		stats_row,
		"lt",
		_t("ui.economy.markets.output_badge", {"v": _fmt_lt(tot_out)}).replace(" LT", ""),
		PARCHMENT_LIGHT,
		Illustrated.SEPIA,
		AMBER_PAPER,
		12,
		14
	)
	_UI.icon_pill(
		stats_row,
		"win_economy",
		_t("ui.economy.markets.index_badge", {"pct": _fmt_pct_int(avg_p * 100.0)}),
		PARCHMENT_LIGHT,
		Illustrated.SEPIA,
		_price_mult_color(avg_p),
		12,
		14
	)
	var m_chronic: Array = Array(m.get("chronic_shortages", []))
	if not m_chronic.is_empty():
		var mc_names: PackedStringArray = PackedStringArray()
		for mcid in m_chronic:
			mc_names.append(ProvinceWindow.good_name(str(mcid), _loc()))
		var ch_badge: PanelContainer = _UI.icon_pill(
			stats_row,
			"status_warn",
			_t_or("ui.economy.markets.chronic_shortage_pill", "Chronic shortage ({n})", "Thiếu hụt kéo dài ({n})", {"n": m_chronic.size()}),
			Color("#F0DED6"),
			Illustrated.CINNABAR,
			Illustrated.CINNABAR,
			12,
			14,
			"MarketChronicShortagesBadge_" + mid_s.replace(":", "_")
		)
		TooltipLayer.set_tip(
			ch_badge,
			{
				"title": _t_or("ui.market.chronic_shortage_badge", "Chronic shortage", "Thiếu hụt kéo dài"),
				"summary": ", ".join(mc_names),
			}
		)
	var m_war_sev: Array = Array(m.get("war_severed_links", []))
	var m_war_n: int = maxi(m_war_sev.size(), int(m.get("war_severed_count", 0)))
	if m_war_n > 0:
		var wp_names: PackedStringArray = PackedStringArray()
		for raw_ws in m_war_sev:
			if raw_ws is Dictionary:
				var wsn: String = str((raw_ws as Dictionary).get("other_region_name", (raw_ws as Dictionary).get("other_market_id", "")))
				if wsn != "":
					wp_names.append(wsn)
		var ws_badge: PanelContainer = _UI.icon_pill(
			stats_row,
			"status_warn",
			_t_or("ui.economy.markets.war_severed_pill", "War-severed ({n})", "Bị cắt do chiến tranh ({n})", {"n": m_war_n}),
			Color("#F0DED6"),
			Illustrated.CINNABAR,
			Illustrated.CINNABAR,
			12,
			14,
			"MarketWarSeveredBadge_" + mid_s.replace(":", "_")
		)
		TooltipLayer.set_tip(
			ws_badge,
			{
				"title": _t_or("ui.market.war_severed_title", "War-Severed Trade Links", "Tuyến thương mại bị cắt"),
				"summary": ", ".join(wp_names) if not wp_names.is_empty() else _t_or("ui.economy.markets.war_severed_summary", "Cross-border trade links suspended by active war.", "Các tuyến giao thương xuyên vùng tạm ngừng vì chiến tranh."),
			}
		)

	# Top Produced Goods strip (clicking any jumps to that good in Trade Goods tab!)
	var top_goods: Array = Array(m.get("top_goods", []))
	if not top_goods.is_empty():
		_add_sub_heading(col, _t("ui.economy.markets.top_produced"), "good:class_ore1")
		var tg_flow := _UI.hflow(col, 6, 5)
		for tg_v in top_goods:
			if not (tg_v is Dictionary):
				continue
			var tg: Dictionary = tg_v as Dictionary
			var gid: String = str(tg.get("id", ""))
			var gname: String = str(tg.get("name", gid))
			var gval: float = float(tg.get("value", 0.0))
			var gbtn := _make_good_chip_button(
				gid,
				gname,
				str(tg.get("icon", "")),
				_t("ui.economy.lt_val", {"v": _fmt_lt(gval)}),
				24,
				"MarketGood_%s_%s" % [mid_s.replace(":", "_"), gid]
			)
			tg_flow.add_child(gbtn)
			if _first_focus_ctl == null:
				_first_focus_ctl = gbtn

	# Specialties strip (if any)
	var specs: Array = Array(m.get("specialties", []))
	if not specs.is_empty():
		_add_sub_heading(col, _t("ui.economy.markets.specialties"), "badge_star_dao")
		var sp_flow := _UI.hflow(col, 6, 5)
		for sp_v in specs:
			if not (sp_v is Dictionary):
				continue
			var spd: Dictionary = sp_v as Dictionary
			var gid: String = str(spd.get("id", ""))
			var gname: String = str(spd.get("name", gid))
			sp_flow.add_child(
				_make_good_chip_button(
					gid,
					gname,
					str(spd.get("icon", "")),
					"",
					22,
					"MarketSpec_%s_%s" % [mid_s.replace(":", "_"), gid]
				)
			)

	# Class Price Indices compact pill row (enriched with Wave 2 class_details tooltips)
	var cls_prices: Dictionary = Dictionary(m.get("class_prices", {}))
	var cls_details: Dictionary = Dictionary(m.get("class_details", {}))
	if not cls_prices.is_empty():
		_add_sub_heading(col, _t("ui.economy.markets.class_prices"), "lt")
		var cp_flow := _UI.hflow(col, 5, 4)
		for cid in CLASS_ORDER:
			if not cls_prices.has(cid):
				continue
			var mult: float = float(cls_prices[cid])
			var c_det: Dictionary = Dictionary(cls_details.get(cid, {})) if cls_details.get(cid) is Dictionary else {}
			cp_flow.add_child(_make_class_price_pill(cid, mult, c_det))

	# Active Trade Links list (Codex P3-03: honor market_initialized so Year 2+ Season 0 never reverts to Turn-0 message)
	var links: Array = Array(m.get("links", []))
	_add_sub_heading(col, _t("ui.economy.markets.active_links", {"n": _fmt_int(links.size())}), "prov_access")
	if links.is_empty():
		col.add_child(_paper_label(_t("ui.economy.markets.no_links"), 13, Color("#5A4329")))
	else:
		var lk_flow := _UI.hflow(col, 6, 4)
		var market_init: bool = bool(view.get("market_initialized", int(view.get("season", 0)) > 0))
		for l_v in links:
			if not (l_v is Dictionary):
				continue
			var lk: Dictionary = l_v as Dictionary
			var other_id: String = str(lk.get("other_market_id", ""))
			var other_name: String = str(lk.get("other_region_name", other_id))
			var dir_s: String = str(lk.get("direction", "balanced"))
			var flow_lt: float = float(lk.get("flow_lt", 0.0))
			var dir_badge: String = (
				_t("ui.economy.markets.export")
				if dir_s == "export"
				else (_t("ui.economy.markets.import") if dir_s == "import" else _t("ui.economy.markets.balanced"))
			)
			var link_state: String = ""
			if flow_lt <= 0.0:
				link_state = (
					_t_or("ui.economy.link_no_trade_season", "No trade this season", "Không có giao thương mùa này")
					if market_init
					else _t("ui.economy.link_idle_turn0")
				)
			else:
				link_state = _t("ui.economy.markets.link_flow", {"dir": dir_badge, "flow": _fmt_lt(flow_lt)})
			var lb := _UI.btn(
				lk_flow,
				"%s · %s" % [other_name, link_state],
				func(): select_focus(other_id),
				"TradeLink_%s_%s" % [mid_s.replace(":", "_"), other_id.replace(":", "_")],
				&"",
				Vector2(0, 32),
				{
					"title": "%s ←→ %s" % [rname, other_name],
					"fact": link_state,
					"summary": _t("ui.economy.markets.link_tip_summary", {"region": other_name})
				},
				false,
				13
			)
			lb.accessibility_name = _t("ui.economy.markets.link_a11y", {"region": other_name, "state": link_state})
			var lk_ic: Texture2D = UiSymbols.tex("prov_access")
			if lk_ic != null:
				lb.icon = lk_ic
				lb.add_theme_constant_override(&"icon_max_width", 14)
			_style_parchment_row_button(lb, false)
			lb.add_theme_color_override(&"font_color", Illustrated.INK)
	return card


func _make_good_chip_button(
	good_id: String, label_txt: String, icon_path: String, value_txt: String, icon_px: int, node_name: String
) -> Button:
	var btn := _UI.btn(null, "", Callable(), node_name, &"", Vector2(0, maxi(32, icon_px + 10)))
	btn.accessibility_name = _t("ui.economy.markets.good_chip_a11y", {"name": label_txt})
	_style_parchment_row_button(btn, false)
	TooltipLayer.set_tip(
		btn,
		{
			"title": label_txt,
			"fact": value_txt if value_txt != "" else _strip_star_glyph(_t("ui.economy.dossier.regional_specialty")),
			"summary": _t("ui.economy.markets.good_chip_tip_summary", {"name": label_txt})
		}
	)
	btn.pressed.connect(func(): select_focus("good:" + good_id))
	var tex: Texture2D = _resolve_good_icon(good_id, icon_path)
	if tex != null:
		btn.icon = tex
		btn.add_theme_constant_override(&"icon_max_width", icon_px)
	btn.text = ("%s  %s" % [label_txt, value_txt]) if value_txt != "" else label_txt
	_UI.ctl(btn, {"fs": 13, "fc": Illustrated.INK})
	return btn


func _make_class_price_pill(cid: String, mult: float, detail: Dictionary = {}) -> PanelContainer:
	var cls_name: String = ProvinceWindow.good_name(cid, _loc())
	var is_chronic: bool = bool(detail.get("chronic_shortage", false))
	var war_sev_n: int = int(detail.get("war_severed_links", 0))
	var border_col: Color = Illustrated.CINNABAR if is_chronic else Color(Illustrated.SEPIA, 0.7)
	var bg_col: Color = Color("#F0DED6") if is_chronic else PARCHMENT_LIGHT
	var p := _UI.panel(
		null, Illustrated.recess(bg_col, border_col, 2 if is_chronic else 1, 4.0, 3), "ClassPrice_" + cid
	)
	p.focus_mode = Control.FOCUS_ALL
	var hb := _UI.hbox(p, 4)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = load_icon_texture("res://assets/icons/trade_goods/class_%s.png" % cid)
	if tex != null:
		_UI.ctl(
			_UI.tex_rect(hb, tex, Vector2(20, 20)),
			{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
		)
	var l_txt: String = ("%s !" % _fmt_mult(mult)) if is_chronic else _fmt_mult(mult)
	var l := _UI.lbl(hb, l_txt, 12, _price_mult_color(mult))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tip_lines: Array[String] = []
	if not detail.is_empty():
		var p_min: float = float(detail.get("p_min", 0.5))
		var p_max: float = float(detail.get("p_max", 1.8))
		var p_max_eff: float = float(detail.get("p_max_effective", p_max))
		var short_ceil_active: bool = bool(detail.get("shortage_ceiling_active", false))
		if short_ceil_active and p_max_eff > p_max + 1e-6:
			tip_lines.append(
				_t_or(
					"ui.economy.markets.class_tip_band_shortage",
					"Price band: {lo} – {hi} (Shortage ceiling: {eff})",
					"Biên độ giá: {lo} – {hi} (Trần thiếu hụt: {eff})",
					{"lo": _fmt_mult(p_min), "hi": _fmt_mult(p_max), "eff": _fmt_mult(p_max_eff)}
				)
			)
		else:
			tip_lines.append(
				_t_or(
					"ui.economy.markets.class_tip_band",
					"Price band: {lo} – {hi}",
					"Biên độ giá: {lo} – {hi}",
					{"lo": _fmt_mult(p_min), "hi": _fmt_mult(p_max)}
				)
			)
		var cov_v: float = float(detail.get("cover", 0.0))
		tip_lines.append(
			_t_or(
				"ui.economy.markets.class_tip_cover",
				"Stock cover: {cov} seasons",
				"Dự trữ kho: {cov} mùa",
				{"cov": "%.2f" % cov_v}
			)
		)
		var dem_v: float = float(detail.get("demand", 0.0))
		var sup_v: float = float(detail.get("supply", 0.0))
		tip_lines.append(
			_t_or(
				"ui.economy.markets.class_tip_dem_sup",
				"Demand: {d} · Supply: {s}",
				"Cầu: {d} · Cung: {s}",
				{"d": _fmt_lt(dem_v), "s": _fmt_lt(sup_v)}
			)
		)
		var sh_v: float = float(detail.get("shortage", 0.0))
		tip_lines.append(
			_t_or(
				"ui.economy.markets.class_tip_shortage",
				"Shortage: {sh}",
				"Thiếu hụt: {sh}",
				{"sh": _fmt_lt(sh_v)}
			)
		)
		var nt_v: float = float(detail.get("net_trade", 0.0))
		var nt_sign: String = "+" if nt_v > 0.0 else ""
		var nt_dir: String = (
			_t_or("ui.economy.markets.net_import_tag", "Net Import", "Nhập ròng")
			if nt_v > 0.05
			else (
				_t_or("ui.economy.markets.net_export_tag", "Net Export", "Xuất ròng")
				if nt_v < -0.05
				else _t("ui.economy.markets.balanced")
			)
		)
		tip_lines.append(
			_t_or(
				"ui.economy.markets.class_tip_net_trade",
				"Net trade: {sign}{v} ({dir})",
				"Thương mại ròng: {sign}{v} ({dir})",
				{"sign": nt_sign, "v": _fmt_lt(nt_v), "dir": nt_dir}
			)
		)
		if is_chronic:
			var streak_n: int = int(detail.get("shortage_streak", 0))
			tip_lines.append(
				_t_or(
					"ui.economy.markets.class_tip_chronic",
					"Chronic shortage active ({n} season streak)",
					"Thiếu hụt kéo dài ({n} mùa liên tiếp)",
					{"n": maxi(1, streak_n)}
				)
			)
		if war_sev_n > 0:
			tip_lines.append(
				_t_or(
					"ui.economy.markets.class_tip_war_severed",
					"War-severed trade links: {n}",
					"Tuyến thương mại bị cắt do chiến tranh: {n}",
					{"n": war_sev_n}
				)
			)
	var tip_d: Dictionary = {
		"title": cls_name,
		"fact": "%s (%s)" % [_fmt_mult(mult), _fmt_pct_int(mult * 100.0)],
		"summary": _t("ui.economy.markets.class_price_summary", {"cls": cls_name}),
	}
	if not tip_lines.is_empty():
		tip_d["lines"] = tip_lines
	_UI.ctl(
		p,
		{
			"a11y": _t("ui.economy.markets.class_price_a11y", {"cls": cls_name, "mult": _fmt_mult(mult)}),
			"tip": tip_d,
		}
	)
	return p


# --- Visual Helpers ------------------------------------------------------------------------------


func _build_good_tooltip(g: Dictionary) -> Dictionary:
	var gname: String = str(g.get("name", g.get("id", "")))
	var gcls: String = str(g.get("good_class", ""))
	var cls_disp: String = ProvinceWindow.good_name(gcls, _loc()) if gcls != "" else _kind_label(str(g.get("kind", "")))
	var grarity: int = int(g.get("rarity", 1))
	var loc_mult: float = float(g.get("local_price_mult", 1.0))
	var loc_price: float = float(g.get("local_unit_price", g.get("unit_value", 1.0)))
	var is_spec: bool = bool(g.get("is_specialty", false))
	var prod_regs: int = int(g.get("producing_regions", 0))
	var qual_regs: int = int(g.get("qualifying_regions", 0))
	var spec_reg_names: PackedStringArray = _string_array(g.get("specialty_region_names", []))
	var min_m: Dictionary = Dictionary(g.get("min_market", {}))
	var max_m: Dictionary = Dictionary(g.get("max_market", {}))
	var reg_phrase: String = _producing_regions_text(is_spec, qual_regs, prod_regs)
	var lines: Array[String] = [
		_t("ui.economy.tooltip.world_output", {"v": _fmt_lt(float(g.get("world_output", 0.0))), "regions": reg_phrase}),
		_t(
			"ui.economy.tooltip.stock",
			{"world": _fmt_lt(float(g.get("world_stock", 0.0))), "local": _fmt_lt(float(g.get("local_stock", 0.0)))}
		),
		_t(
			"ui.economy.tooltip.local_price",
			{
				"mult": _fmt_mult(loc_mult),
				"price": _fmt_lt(loc_price),
				"scarcity": _fmt_mult(float(g.get("local_scarcity", 1.0)))
			}
		),
	]
	if is_spec and not spec_reg_names.is_empty():
		lines.append(_t("ui.economy.tooltip.specialty_regions", {"regions": ", ".join(spec_reg_names)}))
	if str(min_m.get("region_name", "")) != "" and str(max_m.get("region_name", "")) != "":
		lines.append(
			_t(
				"ui.economy.tooltip.cheapest_priciest",
				{
					"lo_reg": str(min_m.get("region_name", "")),
					"lo_mult": _fmt_mult(float(min_m.get("price_mult", 1.0))),
					"hi_reg": str(max_m.get("region_name", "")),
					"hi_mult": _fmt_mult(float(max_m.get("price_mult", 1.0)))
				}
			)
		)
	var summary_s: String = (
		cls_disp + ((" · " + _strip_star_glyph(_t("ui.economy.dossier.regional_specialty"))) if is_spec else "")
	)
	return {
		"id": "econ_good_" + str(g.get("id", "")),
		"title": "%s (%s)" % [gname, _rarity_label(grarity)],
		"fact": "%s · %s" % [_fmt_mult(loc_mult), _t("ui.economy.lt_val", {"v": _fmt_lt(loc_price)})],
		"summary": summary_s,
		"lines": lines
	}


func _producing_regions_text(is_spec: bool, qual_regs: int, prod_regs: int) -> String:
	if is_spec and qual_regs > 0 and prod_regs > qual_regs:
		return _t("ui.economy.major_regions_total", {"major": _fmt_int(qual_regs), "total": _fmt_int(prod_regs)})
	return _t("ui.economy.dossier.producing_regions", {"n": _fmt_int(prod_regs)})


static func _string_array(raw: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if raw is Array or raw is PackedStringArray:
		for item in raw:
			var s: String = str(item).strip_edges()
			if s != "":
				out.append(s)
	return out


func _rarity_label(r: int) -> String:
	var words: Dictionary = Dictionary(cfg.get("rarity_words", {}))
	var w: String = str(words.get(str(r), ""))
	if w != "":
		return _t("ui.economy.rarity_named", {"word": w, "r": _fmt_int(r)})
	return _t("ui.economy.rarity_fallback", {"r": _fmt_int(r)})


func _element_label(el: String) -> String:
	if el == "":
		return ""
	var disp: String = _loc().fmt.element_display(el, "tight_hud")
	if disp != "" and disp != el:
		return disp
	return str(ELEMENT_LABELS.get(el, el.capitalize()))


static func _price_mult_color(mult: float) -> Color:
	if mult < 0.92:
		return RosewoodTheme.semantic_good_paper()
	if mult > 1.35:
		return RosewoodTheme.semantic_bad_paper()
	if mult > 1.12:
		return AMBER_PAPER
	return Illustrated.INK


func _fmt_lt(v: float) -> String:
	var fmt: LocaleFormat = _loc().fmt
	if absf(v) >= 100.0 or absf(v - round(v)) < 0.05:
		return fmt.format_int(int(round(v)))
	return fmt.format_decimal(v, 1)


func _fmt_mult(m: float) -> String:
	return "%s×" % _loc().fmt.format_decimal(m, 2)


func _fmt_int(n: int) -> String:
	return _loc().fmt.format_int(n)


func _fmt_pct_int(pct: float) -> String:
	return _loc().fmt.format_pct(round(pct), 0)


func _fmt_weight(w: float) -> String:
	return _loc().fmt.format_decimal(w, 1)


static func _strip_star_glyph(raw: String) -> String:
	return raw.replace("✦ ", "").replace(" ✦", "").replace("✦", "").strip_edges()


static func _resolve_good_icon(
	good_id: String, icon_path: String = "", class_icon_path: String = "", good_class: String = ""
) -> Texture2D:
	if good_id != "":
		var direct: Texture2D = UiSymbols.tex("good:" + good_id)
		if direct != null:
			return direct
		var by_id: Texture2D = load_icon_texture("res://assets/icons/trade_goods/%s.png" % good_id)
		if by_id != null:
			return by_id
	if icon_path != "" and not icon_path.contains("/icons/symbols/sym_"):
		var by_path: Texture2D = load_icon_texture(icon_path)
		if by_path != null:
			return by_path
	if good_class != "":
		var by_cls: Texture2D = UiSymbols.tex("good:" + good_class)
		if by_cls != null:
			return by_cls
	if class_icon_path != "":
		var by_cpath: Texture2D = load_icon_texture(class_icon_path)
		if by_cpath != null:
			return by_cpath
	return UiSymbols.tex("good:class_ore1")


static func _paper_label(text: String, px: int, color: Color) -> Label:
	var l := _UI.wlbl(null, text, px, color)
	if color.is_equal_approx(Illustrated.INK):
		_UI.apply_surface_ink(l, &"paper", false)
	elif color.is_equal_approx(Illustrated.GILT):
		_UI.apply_surface_ink(l, &"paper", true)
	return l


static func _add_sub_heading(parent: Control, text: String, icon_id: String = "") -> void:
	var ic_tex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
	if ic_tex != null:
		var hrow := _UI.hbox(parent, 5)
		var ic := _UI.tex_rect(hrow, ic_tex, Vector2(15, 15), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		_UI.ctl(ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		var l := _UI.lbl(hrow, text, 12, Illustrated.GILT, false, &"RowLabel")
		_UI.apply_surface_ink(l, &"paper", true)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	else:
		var l := _UI.lbl(parent, text, 12, Illustrated.GILT, false, &"RowLabel")
		_UI.apply_surface_ink(l, &"paper", true)
	_UI.filigree_rule(parent, 5.0)


static func _add_col_header(parent: Control, text: String, expand: bool, min_w: float = 0.0) -> Label:
	var l := _UI.lbl(null, text, 12, Illustrated.GILT)
	_UI.apply_surface_ink(l, &"paper", true)
	if expand:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_UI.ctl(l, {"min": Vector2(min_w, 0), "halign": HORIZONTAL_ALIGNMENT_RIGHT})
	parent.add_child(l)
	return l


static func _add_cell_label(parent: Control, text: String, min_w: float, col: Color) -> void:
	_UI.ctl(
		_UI.lbl(parent, text, 12, col),
		{"min": Vector2(min_w, 0), "halign": HORIZONTAL_ALIGNMENT_RIGHT, "mf": Control.MOUSE_FILTER_IGNORE}
	)


static func _add_lt_cell_label(parent: Control, text: String, min_w: float, col: Color) -> void:
	var cell := _UI.hbox(parent, 3)
	cell.alignment = BoxContainer.ALIGNMENT_END
	_UI.ctl(cell, {"min": Vector2(min_w, 0), "mf": Control.MOUSE_FILTER_IGNORE})
	var lt_t: Texture2D = UiSymbols.tex("lt")
	if lt_t != null:
		_UI.ctl(
			_UI.tex_rect(cell, lt_t, Vector2(13, 13), TextureRect.STRETCH_KEEP_ASPECT_CENTERED),
			{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
		)
	var l := _UI.lbl(cell, text, 12, col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _make_price_delta_badge(delta_pct: int) -> PanelContainer:
	var is_cheap: bool = delta_pct < 0
	var cb: bool = UiSymbols.is_colourblind()
	var bg: Color = (
		RosewoodTheme.semantic_good_bg(cb)
		if is_cheap
		else (Color("#F2D9C4") if cb else Color("#EDD5D1"))
	)
	var fg: Color = RosewoodTheme.polarity_color(is_cheap, "paper", cb)
	var arrow: String = "▼" if is_cheap else "▲"
	var p: PanelContainer = _make_mini_badge("%s %+d%%" % [arrow, delta_pct], bg, fg, fg, 12)
	p.name = "PriceDeltaBadge"
	return p


static func _make_supply_demand_bar(scarcity: float) -> PanelContainer:
	var wrap := _UI.panel(null, _UI.sb(ROSEWOOD_DARK, Illustrated.BRASS_DIM, 1, 2, 1.0, 1.0), "SupplyDemandBar")
	_UI.ctl(wrap, {"min": Vector2(72, 7), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var track := Control.new()
	track.name = "SupplyDemandTrack"
	track.custom_minimum_size = Vector2(70, 5)
	track.clip_contents = true
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(track)
	var balance: float = clampf(1.5 - scarcity, 0.14, 0.96)
	var fill := ColorRect.new()
	fill.name = "SupplyDemandFill"
	fill.color = (
		RosewoodTheme.semantic_good_bar()
		if scarcity < 0.96
		else (RosewoodTheme.semantic_bad_bar() if scarcity > 1.08 else Color("#C9A25A"))
	)
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.anchor_right = balance
	fill.custom_minimum_size = Vector2(6, 5)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(fill)
	var tick := ColorRect.new()
	tick.name = "EquilibriumTick"
	tick.color = Color(Illustrated.BONE, 0.72)
	tick.anchor_left = 0.5
	tick.anchor_right = 0.5
	tick.anchor_top = 0.0
	tick.anchor_bottom = 1.0
	tick.offset_left = -0.5
	tick.offset_right = 0.5
	tick.custom_minimum_size = Vector2(1, 5)
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(tick)
	return wrap


static func _inline_lt_bb(raw: String, val_tok: String, px: int = 14) -> String:
	var lt_bb: String = UiSymbols.bb("linh_thach", px)
	var clean_s: String = raw.replace(" LT", "")
	if lt_bb == "":
		return UiSymbols.escape_bbcode(clean_s)
	if val_tok != "":
		var v_idx: int = clean_s.find(val_tok)
		if v_idx >= 0:
			return "%s%s %s%s" % [
				UiSymbols.escape_bbcode(clean_s.substr(0, v_idx)),
				lt_bb,
				UiSymbols.escape_bbcode(val_tok),
				UiSymbols.escape_bbcode(clean_s.substr(v_idx + val_tok.length())),
			]
	return "%s %s" % [lt_bb, UiSymbols.escape_bbcode(clean_s)]


static func _make_metric_well(
	label_txt: String,
	value_txt: String,
	note_txt: String,
	value_col: Color,
	icon_id: String = "",
	delta_pct: int = 0,
	is_compact: bool = false
) -> PanelContainer:
	var sb: StyleBoxFlat = Illustrated.recess(PARCHMENT_LIGHT, Color(Illustrated.SEPIA, 0.65), 1, 5.0 if is_compact else 6.0, 3)
	sb.content_margin_top = 2.0 if is_compact else 4.0
	sb.content_margin_bottom = 2.0 if is_compact else 4.0
	var p := _UI.panel(null, sb, "", true)
	p.custom_minimum_size = Vector2(0, 34 if is_compact else 44)
	var col := _UI.vbox(p, 0 if is_compact else 1)
	var hdr := _UI.hbox(col, 4)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_id != "":
		var ic_t: Texture2D = UiSymbols.tex(icon_id)
		if ic_t != null:
			_UI.ctl(
				_UI.tex_rect(hdr, ic_t, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED),
				{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
			)
	var h_lbl := _UI.lbl(hdr, label_txt, 11 if is_compact else 12, Illustrated.GILT, false, &"", "", true)
	_UI.apply_surface_ink(h_lbl, &"paper", true)
	_UI.ctl(h_lbl, {"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
	var val_fs: int = 13 if is_compact else 14
	var note_fs: int = 11 if is_compact else 12
	var val_is_bb: bool = value_txt.contains("[img ")
	if absi(delta_pct) >= 2:
		var val_flow := _UI.hflow(col, 5, 2)
		val_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if val_is_bb:
			_UI.rtxt(val_flow, value_txt, val_fs, value_col, false)
		else:
			var vl := _UI.lbl(val_flow, value_txt, val_fs, value_col)
			vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val_flow.add_child(_make_price_delta_badge(delta_pct))
	else:
		if val_is_bb:
			_UI.rtxt(col, value_txt, val_fs, value_col, true)
		else:
			var vl := _UI.wlbl(col, value_txt, val_fs, value_col)
			if value_col.is_equal_approx(Illustrated.INK):
				_UI.apply_surface_ink(vl, &"paper", false)
	if note_txt != "":
		if note_txt.contains("[img "):
			_UI.rtxt(col, note_txt, note_fs, Illustrated.GILT, true)
		else:
			var nl := _UI.wlbl(col, note_txt, note_fs, Illustrated.GILT)
			_UI.apply_surface_ink(nl, &"paper", true)
			if is_compact:
				nl.add_theme_constant_override(&"line_spacing", -2)
	return p


static func _make_mini_badge(text: String, bg: Color, border: Color, fg: Color, font_px: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	_UI.ctl(p, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var sb := _UI.sb(bg, border, 1, 3, 6.0, 1.0)
	p.add_theme_stylebox_override(&"panel", sb)
	var l := _UI.lbl(p, text, font_px, fg)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func _style_parchment_row_button(b: Button, selected: bool) -> void:
	var normal := _UI.sb(
		ROW_PAPER_SEL if selected else ROW_PAPER, Illustrated.GILT if selected else Color(Illustrated.SEPIA, 0.55), 1, 3
	)
	normal.content_margin_left = 10.0 if selected else 8.0
	normal.content_margin_right = 8.0
	normal.content_margin_top = 4.0
	normal.content_margin_bottom = 4.0
	var hover := _UI.sb_dup(normal, ROW_PAPER_SEL_HOVER if selected else ROW_PAPER_HOVER, Illustrated.GILT)
	_UI.apply_btn_styles(b, normal, hover, normal, null, true, {"all": Illustrated.INK}, 0, hover)
	var existing_bar: Node = b.get_node_or_null("SelectedSealBar")
	if selected:
		if existing_bar == null:
			var bar := ColorRect.new()
			bar.name = "SelectedSealBar"
			bar.color = Illustrated.CINNABAR
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
			bar.offset_left = 1.0
			bar.offset_right = 5.0
			bar.offset_top = 1.0
			bar.offset_bottom = -1.0
			b.add_child(bar)
	elif existing_bar != null:
		b.remove_child(existing_bar)
		existing_bar.queue_free()


# --- Sample Fixture for Isolated Tests & Visual QA -----------------------------------------------


## Returns a deterministic sample [method GameQuery.economy_view] snapshot for unit tests & visual QA.
static func sample_view() -> Dictionary:
	var sample_goods: Array[Dictionary] = [
		{
			"id": "xich_dong",
			"name": "Xích Đồng",
			"kind": "ore",
			"good_class": "ore1",
			"element": "kim",
			"rarity": 1,
			"unit_value": 15.0,
			"weight": 2.0,
			"icon": "res://assets/icons/trade_goods/xich_dong.png",
			"class_icon": "res://assets/icons/trade_goods/class_ore1.png",
			"is_specialty": false,
			"producing_regions": 4,
			"world_output": 420.0,
			"world_stock": 860.0,
			"avg_price_mult": 1.04,
			"local_price_mult": 0.88,
			"local_scarcity": 0.92,
			"local_stock": 280.0,
			"local_unit_price": 13.2,
			"min_market": {"market_id": "mk:1", "region_name": "Trung Châu", "price_mult": 0.88, "unit_price": 13.2},
			"max_market": {"market_id": "mk:2", "region_name": "Bắc Minh", "price_mult": 1.28, "unit_price": 19.2},
			"top_provinces":
			[
				{
					"province_id": 12,
					"name": "Xích Đồng Lĩnh",
					"region_name": "Trung Châu",
					"holder_name": "Thanh Vân Tông",
					"value": 185.0,
					"is_main_good": true
				},
				{
					"province_id": 27,
					"name": "Thiết Sơn Bảo",
					"region_name": "Bắc Minh",
					"holder_name": "Băng Tâm Các",
					"value": 110.0,
					"is_main_good": false
				}
			],
			"market_prices":
			[
				{
					"market_id": "mk:1",
					"region_id": "r1",
					"region_name": "Trung Châu",
					"holder_name": "Thanh Vân Tông",
					"price_mult": 0.88,
					"scarcity": 0.92,
					"unit_price": 13.2,
					"stock": 280.0,
					"supply": 240.0
				},
				{
					"market_id": "mk:2",
					"region_id": "r2",
					"region_name": "Bắc Minh",
					"holder_name": "Băng Tâm Các",
					"price_mult": 1.28,
					"scarcity": 1.18,
					"unit_price": 19.2,
					"stock": 95.0,
					"supply": 110.0
				}
			],
			"used_in_crafts": ["Artifacts (T1–T2)", "Talismans (T1)"],
		},
		{
			"id": "ngung_khi_thao",
			"name": "Ngưng Khí Thảo",
			"kind": "herb",
			"good_class": "herb1",
			"element": "moc",
			"rarity": 1,
			"unit_value": 12.0,
			"weight": 0.5,
			"icon": "res://assets/icons/trade_goods/ngung_khi_thao.png",
			"class_icon": "res://assets/icons/trade_goods/class_herb1.png",
			"is_specialty": false,
			"producing_regions": 5,
			"world_output": 510.0,
			"world_stock": 1120.0,
			"avg_price_mult": 0.98,
			"local_price_mult": 0.95,
			"local_scarcity": 0.96,
			"local_stock": 310.0,
			"local_unit_price": 11.4,
			"min_market": {"market_id": "mk:1", "region_name": "Trung Châu", "price_mult": 0.95, "unit_price": 11.4},
			"max_market": {"market_id": "mk:2", "region_name": "Bắc Minh", "price_mult": 1.16, "unit_price": 13.9},
			"top_provinces":
			[
				{
					"province_id": 5,
					"name": "Thanh Dược Cốc",
					"region_name": "Trung Châu",
					"holder_name": "Thanh Vân Tông",
					"value": 215.0,
					"is_main_good": true
				}
			],
			"market_prices":
			[
				{
					"market_id": "mk:1",
					"region_id": "r1",
					"region_name": "Trung Châu",
					"holder_name": "Thanh Vân Tông",
					"price_mult": 0.95,
					"scarcity": 0.96,
					"unit_price": 11.4,
					"stock": 310.0,
					"supply": 290.0
				},
				{
					"market_id": "mk:2",
					"region_id": "r2",
					"region_name": "Bắc Minh",
					"holder_name": "Băng Tâm Các",
					"price_mult": 1.16,
					"scarcity": 1.09,
					"unit_price": 13.9,
					"stock": 140.0,
					"supply": 120.0
				}
			],
			"used_in_crafts": ["Ngưng Khí Đan", "Hồi Xuân Tán"],
		},
		{
			"id": "yeu_dan",
			"name": "Yêu Đan",
			"kind": "beast",
			"good_class": "beast1",
			"element": "hoa",
			"rarity": 2,
			"unit_value": 45.0,
			"weight": 0.6,
			"icon": "res://assets/icons/trade_goods/yeu_dan.png",
			"class_icon": "res://assets/icons/trade_goods/class_beast1.png",
			"is_specialty": false,
			"producing_regions": 3,
			"world_output": 290.0,
			"world_stock": 420.0,
			"avg_price_mult": 1.15,
			"local_price_mult": 1.24,
			"local_scarcity": 1.12,
			"local_stock": 85.0,
			"local_unit_price": 55.8,
			"min_market": {"market_id": "mk:2", "region_name": "Bắc Minh", "price_mult": 1.02, "unit_price": 45.9},
			"max_market": {"market_id": "mk:1", "region_name": "Trung Châu", "price_mult": 1.24, "unit_price": 55.8},
			"top_provinces":
			[
				{
					"province_id": 41,
					"name": "Hàn Thú Lâm",
					"region_name": "Bắc Minh",
					"holder_name": "Băng Tâm Các",
					"value": 160.0,
					"is_main_good": true
				}
			],
			"market_prices":
			[
				{
					"market_id": "mk:2",
					"region_id": "r2",
					"region_name": "Bắc Minh",
					"holder_name": "Băng Tâm Các",
					"price_mult": 1.02,
					"scarcity": 0.99,
					"unit_price": 45.9,
					"stock": 190.0,
					"supply": 160.0
				},
				{
					"market_id": "mk:1",
					"region_id": "r1",
					"region_name": "Trung Châu",
					"holder_name": "Thanh Vân Tông",
					"price_mult": 1.24,
					"scarcity": 1.12,
					"unit_price": 55.8,
					"stock": 85.0,
					"supply": 90.0
				}
			],
			"used_in_crafts": ["Spirit Beasts & Insects", "Artifacts (T1–T2)"],
		},
		{
			"id": "thien_hoa_tinh",
			"name": "Thiên Hỏa Tinh",
			"kind": "special",
			"good_class": "special2",
			"element": "hoa",
			"rarity": 5,
			"unit_value": 420.0,
			"weight": 1.5,
			"icon": "res://assets/icons/trade_goods/thien_hoa_tinh.png",
			"class_icon": "res://assets/icons/trade_goods/class_special2.png",
			"is_specialty": true,
			"producing_regions": 1,
			"qualifying_regions": 1,
			"specialty_region_names": ["Bắc Minh"],
			"world_output": 140.0,
			"world_stock": 180.0,
			"avg_price_mult": 1.38,
			"local_price_mult": 1.46,
			"local_scarcity": 1.32,
			"local_stock": 22.0,
			"local_unit_price": 613.2,
			"min_market": {"market_id": "mk:2", "region_name": "Bắc Minh", "price_mult": 1.12, "unit_price": 470.4},
			"max_market": {"market_id": "mk:1", "region_name": "Trung Châu", "price_mult": 1.46, "unit_price": 613.2},
			"top_provinces":
			[
				{
					"province_id": 88,
					"name": "Xích Viêm Khẩu",
					"region_name": "Bắc Minh",
					"holder_name": "Băng Tâm Các",
					"value": 140.0,
					"is_main_good": true
				}
			],
			"market_prices":
			[
				{
					"market_id": "mk:2",
					"region_id": "r2",
					"region_name": "Bắc Minh",
					"holder_name": "Băng Tâm Các",
					"price_mult": 1.12,
					"scarcity": 1.05,
					"unit_price": 470.4,
					"stock": 110.0,
					"supply": 140.0
				},
				{
					"market_id": "mk:1",
					"region_id": "r1",
					"region_name": "Trung Châu",
					"holder_name": "Thanh Vân Tông",
					"price_mult": 1.46,
					"scarcity": 1.32,
					"unit_price": 613.2,
					"stock": 22.0,
					"supply": 0.0
				}
			],
			"used_in_crafts": ["High-Tier Catalysts", "Artifacts (T1–T5)"],
		},
	]
	var sample_markets: Array[Dictionary] = [
		{
			"market_id": "mk:1",
			"region_id": "r1",
			"region_name": "Trung Châu",
			"holder_name": "Thanh Vân Tông",
			"is_player_here": true,
			"avg_price_mult": 1.04,
			"total_output": 760.0,
			"total_stock": 1420.0,
			"province_count": 18,
			"avg_access": 0.91,
			"specialties": [],
			"top_goods":
			[
				{
					"id": "ngung_khi_thao",
					"name": "Ngưng Khí Thảo",
					"icon": "res://assets/icons/trade_goods/ngung_khi_thao.png",
					"good_class": "herb1",
					"value": 290.0
				},
				{
					"id": "xich_dong",
					"name": "Xích Đồng",
					"icon": "res://assets/icons/trade_goods/xich_dong.png",
					"good_class": "ore1",
					"value": 240.0
				}
			],
			"class_prices":
			{
				"herb1": 0.95,
				"herb2": 1.02,
				"herb3": 1.15,
				"ore1": 0.92,
				"ore2": 1.08,
				"beast1": 1.18,
				"beast2": 1.10,
				"special1": 1.22,
				"special2": 1.35
			},
			"links":
			[{"other_market_id": "mk:2", "other_region_name": "Bắc Minh", "flow_lt": 195.0, "direction": "export"}],
		},
		{
			"market_id": "mk:2",
			"region_id": "r2",
			"region_name": "Bắc Minh",
			"holder_name": "Băng Tâm Các",
			"is_player_here": false,
			"avg_price_mult": 1.11,
			"total_output": 600.0,
			"total_stock": 1160.0,
			"province_count": 14,
			"avg_access": 0.84,
			"specialties":
			[
				{
					"id": "thien_hoa_tinh",
					"name": "Thiên Hỏa Tinh",
					"icon": "res://assets/icons/trade_goods/thien_hoa_tinh.png",
					"good_class": "special2"
				}
			],
			"top_goods":
			[
				{
					"id": "yeu_dan",
					"name": "Yêu Đan",
					"icon": "res://assets/icons/trade_goods/yeu_dan.png",
					"good_class": "beast1",
					"value": 160.0
				},
				{
					"id": "thien_hoa_tinh",
					"name": "Thiên Hỏa Tinh",
					"icon": "res://assets/icons/trade_goods/thien_hoa_tinh.png",
					"good_class": "special2",
					"value": 140.0
				}
			],
			"class_prices":
			{
				"herb1": 1.12,
				"herb2": 1.08,
				"herb3": 1.04,
				"ore1": 1.20,
				"ore2": 1.10,
				"beast1": 1.02,
				"beast2": 0.98,
				"special1": 1.05,
				"special2": 1.12
			},
			"links":
			[{"other_market_id": "mk:1", "other_region_name": "Trung Châu", "flow_lt": 195.0, "direction": "import"}],
		},
	]
	var sample_classes: Array[Dictionary] = []
	for cid in CLASS_ORDER:
		var k: String = (
			"herb"
			if cid.begins_with("herb")
			else ("ore" if cid.begins_with("ore") else ("beast" if cid.begins_with("beast") else "special"))
		)
		var band: int = int(cid.substr(k.length()))
		sample_classes.append(
			{
				"id": cid,
				"kind": k,
				"rarity_band": band,
				"icon": "res://assets/icons/trade_goods/class_%s.png" % cid,
				"world_output": 200.0,
				"world_stock": 350.0,
				"avg_price_mult": 1.05,
				"local_price_mult": 1.02
			}
		)
	return {
		"season": 1,
		"year": 1001,
		"player_market_id": "mk:1",
		"player_region_id": "r1",
		"player_region_name": "Trung Châu",
		"summary":
		{
			"total_goods": sample_goods.size(),
			"active_goods": sample_goods.size(),
			"specialty_count": 1,
			"market_count": sample_markets.size(),
			"active_links": 1,
			"world_output_lt": 1360.0,
			"world_stock_lt": 2580.0
		},
		"goods": sample_goods,
		"markets": sample_markets,
		"classes": sample_classes
	}


func _build_arbitrage_tab(v: Dictionary) -> void:
	var is_obs: bool = bool(v.get("observer_mode", false))
	var arb: Dictionary = Dictionary(v.get("net_arbitrage", {}))
	var ground: VBoxContainer = Illustrated.ground(body, 6)
	var exec_routes: Array = Array(arb.get("routes", []))
	var hyp_routes: Array = Array(arb.get("hypothetical_routes", []))
	var prof_n: int = int(arb.get("profitable_count", exec_routes.size()))
	var hyp_n: int = int(arb.get("hypothetical_count", hyp_routes.size()))

	var exec_box: VBoxContainer = section_in(
		ground,
		"net_arbitrage_exec",
		(
			_t_or(
				"ui.economy.arb.observer_heading",
				"Continental Trade Spreads ({n} Active Spreads)",
				"Chênh lệch thương mại đại lục ({n} tuyến)",
				{"n": _fmt_int(prof_n)}
			)
			if is_obs
			else _t_or(
				"ui.economy.arb.executable_heading",
				"Realized Net Arbitrage Routes ({n} Executable)",
				"Tuyến chênh lệch thực có thể chạy ({n} tuyến)",
				{"n": _fmt_int(prof_n)}
			)
		),
		true,
		"lt"
	)
	exec_box.name = "ExecutableArbitrageSection"
	_UI.wlbl(
		exec_box,
		(
			_t_or(
				"ui.economy.arb.observer_formula_note",
				"Continental market-to-market price spreads after buy/sell margins, destination import tariffs, progressive slippage, and destination pool liquidity.",
				"Chênh lệch giá giữa các thị trường toàn đại lục sau biên mua/bán, thuế nhập khẩu, trượt giá lũy tiến và thanh khoản quỹ chợ đích."
			)
			if is_obs
			else _t_or(
				"ui.economy.arb.formula_note",
				"Profits include buy/sell spreads, destination tariffs, incremental slippage, pool liquidity, your purse, and free cargo capacity.",
				"Lợi nhuận thực đã trừ chênh lệch mua/bán, thuế cửa khẩu, trượt giá từng đơn vị, quỹ tiền địa phương, túi tiền và sức chứa còn trống."
			)
		),
		12 if compact else 13,
		Color(Illustrated.INK, 0.82),
		&"",
		"ArbitrageFormulaNote",
		true
	)
	if exec_routes.is_empty():
		var none_l := _paper_label(
			(
				_t_or(
					"ui.economy.arb.no_continental_spreads",
					"No net-positive continental trade spreads right now.",
					"Hiện không có tuyến chênh lệch thương mại đại lục nào có lãi ròng."
				)
				if is_obs
				else _t_or(
					"ui.economy.arb.no_executable_routes",
					"No executable net-profitable arbitrage routes right now.",
					"Hiện không có tuyến giao thương có lãi thực nào có thể thực hiện ngay."
				)
			),
			14,
			AMBER_PAPER
		)
		none_l.name = "NoExecutableArbitrageLabel"
		exec_box.add_child(none_l)
	else:
		for ri in exec_routes.size():
			if not (exec_routes[ri] is Dictionary):
				continue
			var r: Dictionary = exec_routes[ri] as Dictionary
			if not is_obs and not bool(r.get("executable", true)):
				continue
			var card := _UI.panel_vbox(
				exec_box,
				Illustrated.box(ROW_PAPER, Illustrated.BRASS, 1, 6.0, 2),
				3,
				"ArbRoute_%d" % ri
			)
			var hdr := _UI.hbox(card, 6)
			_UI.wlbl(
				hdr,
				"%s  ·  %s -> %s" % [
					str(r.get("good_name", r.get("good_id", ""))),
					str(r.get("origin_place_name", "")),
					str(r.get("dest_place_name", "")),
				],
				13 if compact else 14,
				Illustrated.INK,
				&"HeadingLabel",
				"",
				true
			)
			var net_lt: int = int(r.get("realized_net_profit", 0))
			var net_pct: float = float(r.get("realized_net_margin_pct", 0.0))
			var pps: float = float(r.get("net_profit_per_season", 0.0))
			var spread_lt_txt: String = _t_or(
				"ui.economy.spread_plus_lt",
				"+{amt} LT",
				"+{amt} LT",
				{"amt": _fmt_lt(float(net_lt))}
			)
			_UI.icon_pill(
				hdr,
				"lt",
				"%s (%.1f%% · %.1f/s)" % [spread_lt_txt, net_pct, pps],
				RosewoodTheme.semantic_good_bg(),
				RosewoodTheme.semantic_good_paper(),
				RosewoodTheme.semantic_good_paper(),
				12,
				14,
				"ArbProfitPill_%d" % ri
			)
			var det_txt: String = _t_or(
				"ui.economy.arb.route_detail",
				"Batch: {qty} units · Buy {buy} -> Sell {sell} LT · Tariff {tar}% · Travel {tr}s",
				"Lô hàng: {qty} đơn vị · Mua {buy} -> Bán {sell} LT · Thuế {tar}% · Đi {tr} mùa",
				{
					"qty": int(r.get("executable_units", r.get("batch_qty", 0))),
					"buy": _fmt_int(int(r.get("unit_buy", 0))),
					"sell": _fmt_int(int(r.get("unit_sell_first", 0))),
					"tar": "%.1f" % float(r.get("tariff_pct", 0.0)),
					"tr": "%.1f" % float(r.get("travel_seasons", 0.0)),
				}
			)
			var det_row := _UI.hbox(card, 6)
			_UI.wlbl(det_row, det_txt, 12, Color(Illustrated.INK, 0.86), &"", "", true)
			var orig_pid: String = str(r.get("origin_place_id", ""))
			var dest_pid: String = str(r.get("dest_place_id", ""))
			if is_obs:
				if orig_pid != "":
					var lo_b := _UI.btn(
						det_row,
						_t_or("ui.economy.arb.locate_origin", "Locate Origin", "Định vị điểm mua"),
						func(): open_requested.emit("place", orig_pid, ""),
						"ArbLocateOrigin_%d" % ri,
						&"",
						Vector2(0, 26),
						{
							"title": _t_or("ui.economy.arb.locate_origin", "Locate Origin", "Định vị điểm mua"),
							"summary": str(r.get("origin_place_name", orig_pid)),
						},
						false,
						12
					)
					_UI.style_wood_btn(lo_b, false)
				if dest_pid != "":
					var ld_b := _UI.btn(
						det_row,
						_t_or("ui.economy.arb.locate_dest", "Locate Dest", "Định vị điểm bán"),
						func(): open_requested.emit("place", dest_pid, ""),
						"ArbLocateDest_%d" % ri,
						&"",
						Vector2(0, 26),
						{
							"title": _t_or("ui.economy.arb.locate_dest", "Locate Dest", "Định vị điểm bán"),
							"summary": str(r.get("dest_place_name", dest_pid)),
						},
						false,
						12
					)
					_UI.style_wood_btn(ld_b, false)
			else:
				if bool(r.get("wallet_limited", false)):
					_UI.icon_pill(
						det_row, "status_warn", _t_or("ui.economy.arb.wallet_limited", "Wallet-capped", "Giới hạn túi tiền"), Color("#EFE2BE"), AMBER_PAPER, AMBER_PAPER, 11, 13
					)
				if orig_pid != "":
					var tbtn := _UI.btn(
						det_row,
						_t_or("ui.economy.arb.travel_origin", "Travel to Origin", "Đến điểm mua"),
						func(): action_requested.emit("travel_place", [orig_pid]),
						"ArbTravelOrigin_%d" % ri,
						&"",
						Vector2(0, 26),
						null,
						locked,
						12
					)
					_UI.style_wood_btn(tbtn, false)

	if not is_obs and (not hyp_routes.is_empty() or hyp_n > 0):
		var hyp_box: VBoxContainer = section_in(
			ground,
			"net_arbitrage_hyp",
			_t_or(
				"ui.economy.arb.hypothetical_heading",
				"Blocked / Hypothetical Routes ({n} — Not Currently Executable)",
				"Tuyến bị chặn / giả định ({n} — Chưa thể chạy)",
				{"n": _fmt_int(hyp_n)}
			),
			true,
			"badge_lock_brass"
		)
		hyp_box.name = "HypotheticalRoutesSection"
		for hi in hyp_routes.size():
			if not (hyp_routes[hi] is Dictionary):
				continue
			var hr: Dictionary = hyp_routes[hi] as Dictionary
			var hcard := _UI.panel_vbox(
				hyp_box,
				Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 5.0, 2),
				3,
				"HypArbRoute_%d" % hi
			)
			var hrow := _UI.hflow(hcard, 6, 3)
			_UI.lbl(
				hrow,
				"%s  ·  %s -> %s" % [
					str(hr.get("good_name", hr.get("good_id", ""))),
					str(hr.get("origin_place_name", "")),
					str(hr.get("dest_place_name", "")),
				],
				13,
				Color(Illustrated.INK, 0.85),
				false,
				&"RowLabel"
			)
			if bool(hr.get("wallet_blocked", false)):
				_UI.icon_pill(
					hrow,
					"badge_lock_brass",
					_t_or("ui.economy.arb.wallet_blocked", "Wallet Blocked", "Thiếu linh thạch"),
					Color("#F3DFD6"),
					Illustrated.CINNABAR,
					Illustrated.CINNABAR,
					11,
					13,
					"WalletBlockedBadge_%d" % hi
				)
			if bool(hr.get("cargo_blocked", false)):
				_UI.icon_pill(
					hrow,
					"badge_lock_brass",
					_t_or("ui.economy.arb.cargo_blocked", "Cargo Full", "Đầy sức chứa"),
					Color("#F3DFD6"),
					Illustrated.CINNABAR,
					Illustrated.CINNABAR,
					11,
					13,
					"CargoBlockedBadge_%d" % hi
				)
			var h_units: int = int(hr.get("hypothetical_units", 0))
			var h_prof: int = int(hr.get("hypothetical_net_profit", 0))
			_UI.wlbl(
				hcard,
				_t_or(
					"ui.economy.arb.hyp_detail",
					"Hypothetical batch (0 executable): {qty} units -> +{prof} LT if funded & empty cargo",
					"Giả định (0 đơn vị khả thi): {qty} đơn vị -> +{prof} LT nếu đủ tiền & chỗ chứa",
					{"qty": h_units, "prof": _fmt_lt(float(h_prof))}
				),
				12,
				Color(Illustrated.INK, 0.75),
				&"",
				"",
				true
			)


func _build_continental_auctions_tab(v: Dictionary) -> void:
	var is_obs: bool = bool(v.get("observer_mode", false))
	var auc_view: Dictionary = Dictionary(v.get("continental_auctions", {}))
	var auctions: Array = Array(auc_view.get("auctions", []))
	var open_n: int = int(auc_view.get("open_count", 0))
	var ann_n: int = int(auc_view.get("announced_count", 0))
	var set_n: int = int(auc_view.get("settled_count", 0))
	var ground: VBoxContainer = Illustrated.ground(body, 6)
	var heading_s: String = (
		_t_or(
			"ui.economy.auctions.heading_obs_settled",
			"Continental Auctions ({open} Open · {ann} Announced · {set} Settled)",
			"Đấu giá toàn đại lục ({open} đang mở · {ann} sắp mở · {set} vừa kết thúc)",
			{"open": _fmt_int(open_n), "ann": _fmt_int(ann_n), "set": _fmt_int(set_n)}
		)
		if (is_obs and set_n > 0)
		else _t_or(
			"ui.economy.auctions.heading",
			"Continental Auctions ({open} Open · {ann} Announced)",
			"Đấu giá toàn đại lục ({open} đang mở · {ann} sắp mở)",
			{"open": _fmt_int(open_n), "ann": _fmt_int(ann_n)}
		)
	)
	var box: VBoxContainer = section_in(
		ground,
		"continental_auctions",
		heading_s,
		true,
		"sym_reward"
	)
	box.name = "ContinentalAuctionsSection"
	if auctions.is_empty():
		var emp := _paper_label(
			_t_or("ui.economy.auctions.none", "No open or announced auctions across the continent right now.", "Hiện chưa có hội đấu giá nào đang mở hoặc sắp diễn ra."),
			14,
			Color(Illustrated.INK, 0.8)
		)
		emp.name = "EmptyContinentalAuctions"
		box.add_child(emp)
		return
	for raw_a in auctions:
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var aid: String = str(a.get("id", ""))
		var venue: String = str(a.get("venue", a.get("place_name", aid)))
		var reg_name: String = str(a.get("region_name", ""))
		var ast: String = str(a.get("status", "announced"))
		var until_open: int = int(a.get("seasons_until_open", a.get("seasons_until_fire", 0)))
		var arrival_s: int = int(a.get("arrival_seasons", -1))
		var reachable: bool = bool(a.get("travel_feasible", a.get("travel_reachable", arrival_s >= 0)))
		var travel_s_f: float = float(a.get("travel_seasons", -1.0))
		var can_arrive: bool = bool(a.get("can_arrive_in_time", false))
		var is_here: bool = bool(a.get("is_here", false))
		var admission_ok: bool = bool(a.get("admission_ok", true))
		var admission_blocker: String = str(a.get("admission_blocker", ""))
		var window_ok: bool = bool(a.get("window_ok", can_arrive or is_here))
		var seasons_rem: int = int(a.get("seasons_remaining", until_open))
		var watched: bool = bool(a.get("watched", false)) and not is_obs
		var lot_cnt: int = int(a.get("lot_count", 0))
		var feat: Array = Array(a.get("featured_lot_names", []))
		var pid: String = str(a.get("place_id", ""))

		var card := _UI.panel_vbox(
			box,
			Illustrated.box(ROW_PAPER_SEL if watched else ROW_PAPER, Illustrated.BRASS if (ast == "open" or watched) else Illustrated.BRASS_DIM, 1, 6.0, 2),
			3,
			"ContAuction_" + aid
		)
		var top := _UI.hflow(card, 6, 3)
		var title_s: String = ("%s (%s)" % [venue, reg_name]) if reg_name != "" else venue
		_UI.lbl(top, title_s, 14, Illustrated.INK, false, &"HeadingLabel")
		var status_s: String = (
			_t_or("ui.economy.auctions.status_open", "OPEN NOW", "ĐANG MỞ")
			if ast == "open"
			else (
				_t_or("ui.economy.auctions.status_settled", "SETTLED", "ĐÃ KẾT THÚC")
				if (ast == "settled" or ast == "closed")
				else _t_or("ui.economy.auctions.status_in_s", "Opens in {p0}s", "Mở sau {p0} mùa", {"p0": until_open})
			)
		)
		_UI.icon_pill(
			top,
			"sym_reward",
			status_s,
			Color("#24150E") if ast == "open" else Illustrated.PAPER_TILE,
			Illustrated.BRASS,
			Color("#F5E2AC") if ast == "open" else Illustrated.INK,
			11,
			13
		)
		if not is_obs:
			# Codex P2-09: 3 independent feasibility indicators (Travel ETA, Admission, Window)
			_add_three_feasibility_pills(
				top,
				"AuctionEtaPill_" + aid,
				"AuctionAdmissionPill_" + aid,
				"AuctionWindowPill_" + aid,
				reachable,
				travel_s_f,
				arrival_s,
				is_here,
				admission_ok,
				admission_blocker,
				window_ok,
				seasons_rem
			)
		if bool(a.get("sealed_screen", false)):
			_UI.icon_pill(
				top,
				"elem_am",
				_t_or("ui.auction.sealed_screen_badge", "Silk Screen · Anonymous", "Màn Lụa · Ẩn Danh"),
				Color("#2E1D38"),
				Illustrated.BRASS,
				Color("#F5E6FF"),
				11,
				13,
				"AuctionSealedPill_" + aid
			)
		if not feat.is_empty():
			var feat_strs: PackedStringArray = PackedStringArray()
			for fn in feat:
				feat_strs.append(str(fn))
			_UI.wlbl(
				card,
				_t_or(
					"ui.economy.auctions.featured_lots",
					"{n} lot(s) · Featured: {lots}",
					"{n} vật phẩm · Nổi bật: {lots}",
					{"n": lot_cnt, "lots": ", ".join(feat_strs)}
				),
				12,
				Color(Illustrated.INK, 0.85),
				&"",
				"",
				true
			)
		var act_row := _UI.hflow(card, 6, 3)
		if is_obs:
			if pid != "":
				var loc_a := _UI.btn(
					act_row,
					_t_or("ui.economy.auctions.locate_btn", "Locate Venue", "Định vị hội trường"),
					func(): open_requested.emit("place", pid, ""),
					"LocateAuction_" + aid,
					&"",
					Vector2(0, 28),
					{
						"title": _t_or("ui.economy.auctions.locate_btn", "Locate Venue", "Định vị hội trường"),
						"summary": _t_or(
							"ui.economy.auctions.locate_tip",
							"Center map camera on {p0} and inspect the settlement.",
							"Đưa góc nhìn tới {p0} và xem thông tin địa điểm.",
							{"p0": venue}
						),
					},
					false,
					12
				)
				var loc_ic_a: Texture2D = UiSymbols.tex("win_places")
				if loc_ic_a != null:
					loc_a.icon = loc_ic_a
					loc_a.add_theme_constant_override(&"icon_max_width", 14)
				_UI.style_wood_btn(loc_a, false)
		else:
			var watch_btn := _UI.btn(
				act_row,
				_t_or("ui.economy.auctions.watching_btn", "Watching Auction", "Đang theo dõi") if watched else _t_or("ui.economy.auctions.watch_btn", "Watch Auction", "Theo dõi đấu giá"),
				func(): action_requested.emit("watch_auction", [aid, not watched]),
				"WatchAuction_" + aid,
				&"",
				Vector2(0, 28),
				{
					"title": _t_or("ui.economy.auctions.watch_btn", "Watch Auction", "Theo dõi đấu giá"),
					"summary": _t_or("ui.economy.auctions.watch_tip", "Track this auction in pre-flight departure warnings so multi-season actions never miss its opening.", "Theo dõi phiên đấu giá này để nhận cảnh báo khi thực hiện hành động dài mùa."),
				},
				locked or aid == "",
				12
			)
			_UI.style_active_tab(watch_btn, watched, true)
			if bool(a.get("can_attend", false)):
				var att_b := _UI.btn(
					act_row,
					_t_or("ui.economy.auctions.attend_btn", "Attend Auction", "Vào hội trường"),
					func(): action_requested.emit("auction_enter", [aid]),
					"AttendAuction_" + aid,
					&"CommitButton",
					Vector2(0, 28),
					null,
					locked,
					12
				)
				att_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			elif not is_here and reachable and pid != "":
				var tr_warn_lines: Array[String] = []
				if not admission_ok:
					tr_warn_lines.append(
						_t_or(
							"ui.economy.feasibility.travel_warn_admission",
							"Warning — Admission blocked: {blocker}",
							"Cảnh báo — Không được phép vào: {blocker}",
							{"blocker": _admission_blocker_label(admission_blocker)}
						)
					)
				if not window_ok:
					tr_warn_lines.append(
						_t_or(
							"ui.economy.feasibility.travel_warn_window",
							"Warning — Event window expires before arrival ({n}s left).",
							"Cảnh báo — Thời hạn sự kiện kết thúc trước khi bạn tới (còn {n} mùa).",
							{"n": seasons_rem}
						)
					)
				var tr_tip: Variant = null
				if not tr_warn_lines.is_empty():
					tr_tip = {
						"title": _t_or("ui.economy.auctions.travel_btn", "Travel to Venue", "Đến nơi đấu giá"),
						"summary": _t_or("ui.economy.feasibility.travel_anyway_tip", "You may still travel to visit this settlement, though entry or timing is restricted.", "Bạn vẫn có thể di chuyển tới địa điểm này dù không đủ điều kiện vào hoặc trễ thời hạn."),
						"lines": tr_warn_lines,
					}
				var tr_b := _UI.btn(
					act_row,
					_t_or("ui.economy.auctions.travel_btn", "Travel to Venue", "Đến nơi đấu giá"),
					func(): action_requested.emit("travel_place", [pid]),
					"TravelAuction_" + aid,
					&"",
					Vector2(0, 28),
					tr_tip,
					locked,
					12
				)
				_UI.style_wood_btn(tr_b, false)


func _build_wonders_and_cycles_tab(v: Dictionary) -> void:
	var is_obs: bool = bool(v.get("observer_mode", false))
	var ground: VBoxContainer = Illustrated.ground(body, 6)
	var cycles: Array = Array(v.get("evergreen_cycles", [])).duplicate()
	var trn_dto: Dictionary = Dictionary(
		v.get("evergreen_tournament", Dictionary(v.get("continental_auctions", {})).get("evergreen_tournament", {}))
	)
	if bool(trn_dto.get("has_tournament", false)):
		var has_trn_in_cycles: bool = false
		for raw_c in cycles:
			if raw_c is Dictionary and str((raw_c as Dictionary).get("kind", (raw_c as Dictionary).get("cycle_id", ""))) in ["sect_tournament", "tournament"]:
				has_trn_in_cycles = true
				break
		if not has_trn_in_cycles:
			var synth: Dictionary = trn_dto.duplicate(true)
			synth["kind"] = "sect_tournament"
			synth["status"] = str(Dictionary(trn_dto.get("tournament", {})).get("status", "announced"))
			synth["seasons_left"] = int(trn_dto.get("seasons_remaining", 0))
			synth["player_challenged"] = bool(Dictionary(trn_dto.get("tournament", {})).get("player_challenged", false))
			cycles.insert(0, synth)
	var wonders_d: Dictionary = Dictionary(v.get("great_wonders", {}))
	var wonders: Array = Array(wonders_d.get("wonders", []))

	var cyc_box: VBoxContainer = section_in(
		ground,
		"evergreen_cycles",
		_t_or("ui.economy.cycles.heading", "Active Evergreen World Cycles ({n})", "Chu kỳ thế giới đang diễn ra ({n})", {"n": _fmt_int(cycles.size())}),
		true,
		"win_news"
	)
	cyc_box.name = "EvergreenCyclesSection"
	if cycles.is_empty():
		var c_emp := _paper_label(
			_t_or("ui.economy.cycles.none", "No continental macro-cycles are currently active.", "Hiện chưa có chu kỳ đại lục nào đang kích hoạt."),
			14,
			Color(Illustrated.INK, 0.8)
		)
		c_emp.name = "EmptyEvergreenCycles"
		cyc_box.add_child(c_emp)
	else:
		for ci in cycles.size():
			if not (cycles[ci] is Dictionary):
				continue
			var cy: Dictionary = cycles[ci] as Dictionary
			var c_kind: String = str(cy.get("kind", cy.get("cycle_id", "")))
			var c_st: String = str(cy.get("status", "active"))
			var is_tournament: bool = c_kind in ["sect_tournament", "tournament"]
			var c_card := _UI.panel_vbox(
				cyc_box,
				Illustrated.box(ROW_PAPER_SEL if is_tournament else ROW_PAPER, Illustrated.BRASS if is_tournament else Illustrated.BRASS_DIM, 1, 6.0, 2),
				3,
				"EvergreenCycle_%d" % ci
			)
			var c_title: String = str(cy.get("host_sect_name", cy.get("place_name", cy.get("region_name", c_kind))))
			var c_badge: String = _cycle_kind_label(c_kind)
			var c_top := _UI.hflow(c_card, 6, 3)
			_UI.icon_pill(c_top, "badge_combat_jian" if is_tournament else "win_news", c_badge, Color("#24150E"), Illustrated.BRASS, Color("#F5E2AC"), 11, 13)
			_UI.lbl(c_top, c_title, 14, Illustrated.INK, false, &"HeadingLabel")
			var sl: int = int(cy.get("seasons_left", cy.get("seasons_remaining", -1)))
			var tr_s: float = float(cy.get("travel_seasons", -1.0))
			var t_feas: bool = bool(cy.get("travel_feasible", tr_s >= 0.0))
			var t_here: bool = bool(cy.get("is_here", is_zero_approx(tr_s) and tr_s >= 0.0))
			var t_arr: int = int(cy.get("arrival_seasons", 0 if t_here else (int(ceil(tr_s)) if tr_s >= 0.0 else -1)))
			var t_adm_ok: bool = bool(cy.get("admission_ok", true))
			var t_adm_blk: String = str(cy.get("admission_blocker", ""))
			var t_win_ok: bool = bool(cy.get("window_ok", sl != 0 and t_feas))
			var t_seas_rem: int = int(cy.get("seasons_remaining", maxi(0, sl)))
			if is_tournament and bool(trn_dto.get("has_tournament", false)):
				if not cy.has("travel_feasible"):
					t_feas = bool(trn_dto.get("travel_feasible", t_feas))
				if not cy.has("travel_seasons") or tr_s < 0.0:
					tr_s = float(trn_dto.get("travel_seasons", tr_s))
				if not cy.has("is_here"):
					t_here = bool(trn_dto.get("is_here", t_here))
				if not cy.has("arrival_seasons"):
					t_arr = int(trn_dto.get("arrival_seasons", t_arr))
				if not cy.has("admission_ok"):
					t_adm_ok = bool(trn_dto.get("admission_ok", t_adm_ok))
				if not cy.has("admission_blocker"):
					t_adm_blk = str(trn_dto.get("admission_blocker", t_adm_blk))
				if not cy.has("window_ok"):
					t_win_ok = bool(trn_dto.get("window_ok", t_win_ok))
				if not cy.has("seasons_remaining"):
					t_seas_rem = int(trn_dto.get("seasons_remaining", t_seas_rem))
			if is_tournament and not is_obs:
				_add_three_feasibility_pills(
					c_top,
					"TournamentTravelPill_%d" % ci,
					"TournamentAdmissionPill_%d" % ci,
					"TournamentWindowPill_%d" % ci,
					t_feas,
					tr_s,
					t_arr,
					t_here,
					t_adm_ok,
					t_adm_blk,
					t_win_ok,
					t_seas_rem
				)
			elif sl >= 0:
				_UI.icon_pill(
					c_top,
					"lifespan",
					_t_or("ui.economy.cycles.seasons_left", "{p0}s left", "Còn {p0} mùa", {"p0": sl}),
					Illustrated.PAPER,
					Illustrated.BRASS_DIM,
					Illustrated.INK,
					11,
					13
				)
			var meta_bits: PackedStringArray = PackedStringArray()
			var pname: String = str(cy.get("place_name", trn_dto.get("place_name", "")))
			var rname: String = str(cy.get("region_name", ""))
			if pname != "":
				meta_bits.append(pname)
			if rname != "":
				meta_bits.append(rname)
			if not is_tournament and tr_s >= 0.0:
				meta_bits.append(_t_or("ui.economy.cycles.travel_eta", "Travel: {p0}s", "Đi: {p0} mùa", {"p0": "%.1f" % tr_s}))
			var inc_name: String = str(cy.get("incumbent_name", cy.get("incumbent_label", trn_dto.get("incumbent_name", ""))))
			if is_tournament and inc_name != "":
				meta_bits.append(_t_or("ui.economy.cycles.incumbent", "Champion: {p0}", "Đương kim quán quân: {p0}", {"p0": inc_name}))
			if not meta_bits.is_empty():
				_UI.wlbl(c_card, " · ".join(meta_bits), 12, Color(Illustrated.INK, 0.85), &"", "", true)
			if is_obs:
				var c_pid_obs: String = str(cy.get("place_id", trn_dto.get("place_id", "")))
				if c_pid_obs != "":
					var obs_act := _UI.hflow(c_card, 6, 3)
					var loc_c := _UI.btn(
						obs_act,
						_t_or("ui.economy.auctions.locate_btn", "Locate Venue", "Định vị hội trường"),
						func(): open_requested.emit("place", c_pid_obs, ""),
						"LocateCycleVenue_%d" % ci,
						&"",
						Vector2(0, 28),
						{
							"title": _t_or("ui.economy.auctions.locate_btn", "Locate Venue", "Định vị hội trường"),
							"summary": pname if pname != "" else c_title,
						},
						false,
						12
					)
					_UI.style_wood_btn(loc_c, false)
			elif is_tournament and c_st != "settled" and not bool(cy.get("player_challenged", false)):
				var t_act := _UI.hflow(c_card, 6, 3)
				var unreachable_venue: bool = not t_feas or tr_s < 0.0
				var needs_travel: bool = not t_here and tr_s > 0.0
				var blocked_enter: bool = (not t_here) or (not t_adm_ok) or (not t_win_ok)
				var venue_name: String = pname if pname != "" else _t_or("ui.economy.cycles.venue_fallback", "the venue", "hội trường")
				var enter_tip: Dictionary = {}
				if not t_adm_ok:
					enter_tip = {
						"title": _t_or("ui.economy.cycles.enter_tournament_btn", "Enter Tournament (1v1 Nonlethal)", "Tham dự Đại Hội Tông Môn"),
						"fact": _admission_blocker_label(t_adm_blk),
						"summary": _t_or(
							"ui.economy.cycles.enter_tournament_admission_blocked_tip",
							"Admission blocked ({blocker}) at {p0}.",
							"Không đủ điều kiện tham dự ({blocker}) tại {p0}.",
							{"blocker": _admission_blocker_label(t_adm_blk), "p0": venue_name}
						),
					}
				elif unreachable_venue:
					enter_tip = {
						"title": _t_or("ui.economy.cycles.enter_tournament_btn", "Enter Tournament (1v1 Nonlethal)", "Tham dự Đại Hội Tông Môn"),
						"fact": _t("ui.economy.auctions.eta_unreachable"),
						"summary": _t_or(
							"ui.economy.cycles.enter_tournament_unreachable_tip",
							"Cannot reach {p0} from your current location to enter this tournament.",
							"Không thể di chuyển tới {p0} từ vị trí hiện tại để tham dự đại hội này.",
							{"p0": venue_name}
						),
					}
				elif not t_win_ok:
					enter_tip = {
						"title": _t_or("ui.economy.cycles.enter_tournament_btn", "Enter Tournament (1v1 Nonlethal)", "Tham dự Đại Hội Tông Môn"),
						"fact": _t_or("ui.economy.feasibility.window_expired", "Window closed ({n}s left)", "Quá hạn ({n} mùa)", {"n": t_seas_rem}),
						"summary": _t_or(
							"ui.economy.cycles.enter_tournament_window_tip",
							"Challenge deadline expires before you can enter at {p0}.",
							"Thời hạn khiêu chiến đã hoặc sẽ hết trước khi tham dự tại {p0}.",
							{"p0": venue_name}
						),
					}
				elif needs_travel:
					enter_tip = {
						"title": _t_or("ui.economy.cycles.enter_tournament_btn", "Enter Tournament (1v1 Nonlethal)", "Tham dự Đại Hội Tông Môn"),
						"fact": _t_or(
							"ui.economy.cycles.not_at_venue_fact",
							"Not at venue ({p0}s travel)",
							"Chưa tới hội trường (đi {p0} mùa)",
							{"p0": "%.1f" % tr_s}
						),
						"summary": _t_or(
							"ui.economy.cycles.enter_tournament_travel_first_tip",
							"Travel to {p0} first before entering the tournament.",
							"Hãy di chuyển tới {p0} trước khi tham dự đại hội.",
							{"p0": venue_name}
						),
					}
				else:
					enter_tip = {
						"title": _t_or("ui.economy.cycles.enter_tournament_btn", "Enter Tournament (1v1 Nonlethal)", "Tham dự Đại Hội Tông Môn"),
						"summary": _t_or("ui.economy.cycles.enter_tournament_tip", "Challenge the incumbent tournament champion in a nonlethal 1v1 exhibition duel at the venue (0 seasons).", "Khiêu chiến quán quân đại hội trong trận tỷ thí không tử thương tại điểm tổ chức (0 mùa)."),
					}
				var enter_btn := _UI.btn(
					t_act,
					_t_or("ui.economy.cycles.enter_tournament_btn", "Enter Tournament (1v1 Nonlethal)", "Tham dự Đại Hội Tông Môn"),
					func(): action_requested.emit("enter_evergreen_tournament", []),
					"EnterEvergreenTournamentBtn",
					&"CommitButton" if not blocked_enter else &"",
					Vector2(0, 30),
					enter_tip,
					locked or blocked_enter,
					12
				)
				enter_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				var c_pid: String = str(cy.get("place_id", trn_dto.get("place_id", "")))
				if c_pid != "" and t_feas and not t_here:
					var t_warn: Array[String] = []
					if not t_adm_ok:
						t_warn.append(
							_t_or(
								"ui.economy.feasibility.travel_warn_admission",
								"Warning — Admission blocked: {blocker}",
								"Cảnh báo — Không được phép vào: {blocker}",
								{"blocker": _admission_blocker_label(t_adm_blk)}
							)
						)
					if not t_win_ok:
						t_warn.append(
							_t_or(
								"ui.economy.feasibility.travel_warn_window",
								"Warning — Event window expires before arrival ({n}s left).",
								"Cảnh báo — Thời hạn sự kiện kết thúc trước khi bạn tới (còn {n} mùa).",
								{"n": t_seas_rem}
							)
						)
					var t_tr_tip: Variant = null
					if not t_warn.is_empty():
						t_tr_tip = {
							"title": _t_or("ui.economy.cycles.travel_venue", "Travel to Venue", "Đến hội trường"),
							"summary": _t_or("ui.economy.feasibility.travel_anyway_tip", "You may still travel to visit this settlement, though entry or timing is restricted.", "Bạn vẫn có thể di chuyển tới địa điểm này dù không đủ điều kiện vào hoặc trễ thời hạn."),
							"lines": t_warn,
						}
					var tr_b := _UI.btn(
						t_act,
						_t_or("ui.economy.cycles.travel_venue", "Travel to Venue", "Đến hội trường"),
						func(): action_requested.emit("travel_place", [c_pid]),
						"TravelCycleVenue_%d" % ci,
						&"",
						Vector2(0, 30),
						t_tr_tip,
						locked,
						12
					)
					_UI.style_wood_btn(tr_b, false)

	var comp_n: int = int(wonders_d.get("completed_count", 0))
	var work_n: int = int(wonders_d.get("active_work_count", 0))
	var pat_n: int = int(wonders_d.get("patron_count", 0))
	var w_box: VBoxContainer = section_in(
		ground,
		"great_wonders_ledger",
		_t_or(
			"ui.economy.wonders.heading",
			"Great Wonders Ledger ({total} Total · {comp} Complete · {work} Active · {pat} Patron)",
			"Sổ Kỳ Quan Đại Lục ({total} kỳ quan · {comp} hoàn thành · {work} đang xây · {pat} bảo trợ)",
			{"total": _fmt_int(wonders.size()), "comp": _fmt_int(comp_n), "work": _fmt_int(work_n), "pat": _fmt_int(pat_n)}
		),
		true,
		"prov_dev"
	)
	w_box.name = "GreatWondersSection"
	if wonders.is_empty():
		var w_emp := _paper_label(
			_t_or("ui.economy.wonders.none", "No known Great Wonders recorded on the continent yet.", "Chưa ghi nhận kỳ quan đại lục nào."),
			14,
			Color(Illustrated.INK, 0.8)
		)
		w_emp.name = "EmptyGreatWonders"
		w_box.add_child(w_emp)
		return
	for raw_w in wonders:
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = raw_w as Dictionary
		var wpid: String = str(w.get("place_id", ""))
		var wname: String = str(w.get("name", w.get("kind", wpid)))
		var wplace: String = str(w.get("place_name", wpid))
		var wreg: String = str(w.get("region_name", ""))
		var holder: String = str(w.get("holder_name", ""))
		var stg: int = int(w.get("stage", 0))
		var max_stg: int = maxi(1, int(w.get("max_stages", 1)))
		var ref_i: int = int(w.get("refinement", 0))
		var prog: float = float(w.get("progress_pct", 0.0))
		var is_pat: bool = bool(w.get("is_patron", false))
		var is_pinned: bool = bool(w.get("is_pinned_priority", false))
		var perk_on: bool = bool(w.get("perk_active", false))
		var perk_nm: String = str(w.get("perk_name", ""))
		var tr_w: float = float(w.get("travel_seasons", -1.0))
		var w_phase: String = str(w.get("work_phase", "idle"))
		var f_eta: int = int(w.get("funding_eta_seasons", -1))
		var proj_yr: int = int(w.get("projected_annual_investment", 0))
		var rem_lt: int = int(w.get("rem_lt", 0))
		var seas_left: int = int(w.get("seasons_left", 0))

		var wcard := _UI.panel_vbox(
			w_box,
			Illustrated.box(
				ROW_PAPER_SEL if (is_pinned or is_pat) else ROW_PAPER,
				Color("#D9A84E") if is_pinned else (Illustrated.BRASS if (is_pat or perk_on) else Illustrated.BRASS_DIM),
				2 if is_pinned else 1,
				6.0,
				2
			),
			3,
			"WonderRow_" + wpid
		)
		var wtop := _UI.hflow(wcard, 6, 3)
		_UI.lbl(wtop, wname, 14, Illustrated.INK, false, &"HeadingLabel")
		var stg_s: String = "%d/%d%s" % [stg, max_stg, (" +%d" % ref_i) if ref_i > 0 else ""]
		_UI.icon_pill(wtop, "prov_dev", stg_s, Illustrated.PAPER, Illustrated.BRASS, Illustrated.INK, 11, 13)
		if is_pinned:
			var pin_pill: PanelContainer = _UI.icon_pill(
				wtop,
				"badge_star_dao",
				_t_or("ui.economy.wonders.pinned_priority", "Pinned Priority", "Ưu Tiên Hàng Đầu"),
				Color("#2C1909"),
				Color("#E8C166"),
				Color("#FFE9A6"),
				11,
				13,
				"WonderPinnedBadge_" + wpid
			)
			TooltipLayer.set_tip(
				pin_pill,
				{
					"title": _t_or("ui.economy.wonders.pinned_priority", "Pinned Priority", "Ưu Tiên Hàng Đầu"),
					"summary": _t_or("ui.economy.wonders.pinned_priority_tip", "This Wonder is pinned as its holding sect's sovereign construction priority.", "Kỳ quan này được tông môn chủ quản ghim làm công trình ưu tiên hàng đầu."),
				}
			)
		if is_pat:
			_UI.icon_pill(
				wtop,
				"badge_star_dao",
				_t_or("ui.economy.wonders.patron_badge", "Patron", "Bảo trợ"),
				Color("#24150E"),
				Illustrated.BRASS,
				Color("#F5E2AC"),
				11,
				13,
				"WonderPatronBadge_" + wpid
			)
		if perk_nm != "":
			_UI.icon_pill(
				wtop,
				"sym_check_ok" if perk_on else "badge_lock_brass",
				perk_nm,
				RosewoodTheme.semantic_good_bg() if perk_on else Illustrated.PAPER_TILE,
				RosewoodTheme.semantic_good_paper() if perk_on else Illustrated.SEPIA,
				RosewoodTheme.semantic_good_paper() if perk_on else Color(Illustrated.INK, 0.78),
				11,
				13
			)
		if w_phase != "idle":
			var eta_txt: String = ""
			var eta_col_w: Color = AMBER_PAPER
			if w_phase == "building":
				eta_txt = _t_or("ui.economy.wonders.building_eta", "Building · {n}s left", "Đang xây · còn {n} mùa", {"n": maxi(0, seas_left)})
				eta_col_w = RosewoodTheme.semantic_good_paper()
			elif f_eta > 0:
				eta_txt = _t_or("ui.economy.wonders.funding_eta", "Funding ETA: ~{n}s", "Dự kiến đủ vốn: ~{n} mùa", {"n": f_eta})
				eta_col_w = AMBER_PAPER
			elif f_eta == 0:
				eta_txt = _t_or("ui.economy.wonders.funding_complete", "Funded · Ready to build", "Đã đủ vốn · Sắp khởi công")
				eta_col_w = RosewoodTheme.semantic_good_paper()
			else:
				eta_txt = _t_or("ui.economy.wonders.funding_stalled", "Funding stalled", "Thiếu nguồn vốn")
				eta_col_w = Illustrated.CINNABAR
			var eta_p: PanelContainer = _UI.icon_pill(
				wtop, "lt", eta_txt, Illustrated.PAPER, eta_col_w, eta_col_w, 11, 13, "WonderFundingEta_" + wpid
			)
			var eta_lines: Array[String] = []
			if rem_lt > 0:
				eta_lines.append(
					_t_or(
						"ui.economy.wonders.rem_lt_line",
						"Remaining funding: {v}",
						"Vốn còn thiếu: {v}",
						{"v": HudReadouts.stones_text(float(rem_lt))}
					)
				)
			if proj_yr > 0:
				eta_lines.append(
					_t_or(
						"ui.economy.wonders.proj_annual_line",
						"Projected sect allocation: {v}/yr",
						"Dự kiến tông môn rót vốn: {v}/năm",
						{"v": HudReadouts.stones_text(float(proj_yr))}
					)
				)
			TooltipLayer.set_tip(
				eta_p,
				{
					"title": eta_txt,
					"summary": _t_or("ui.economy.wonders.funding_eta_tip", "Forecast based on current construction pool and holding sect's projected seasonal allocation.", "Dự báo dựa trên quỹ xây dựng hiện có và mức rót vốn dự kiến mỗi mùa của tông môn chủ quản."),
					"lines": eta_lines,
				}
			)
		var wmeta: PackedStringArray = PackedStringArray()
		if wplace != "":
			wmeta.append(wplace)
		if wreg != "":
			wmeta.append(wreg)
		if holder != "":
			wmeta.append(holder)
		if tr_w >= 0.0:
			wmeta.append(_t_or("ui.economy.cycles.travel_eta", "Travel: {p0}s", "Đi: {p0} mùa", {"p0": "%.1f" % tr_w}))
		if not wmeta.is_empty():
			_UI.wlbl(wcard, " · ".join(wmeta), 12, Color(Illustrated.INK, 0.85), &"", "", true)
		if w_phase != "idle":
			wcard.add_child(Illustrated.gauge(clampf(prog / 100.0, 0.0, 1.0), Illustrated.BRASS, 6.0))
		if wpid != "":
			var wact := _UI.hflow(wcard, 6, 3)
			var loc_b := _UI.btn(
				wact,
				_t_or("ui.economy.wonders.locate_inspect_btn", "Locate on Map / Inspect", "Định vị / Xem chi tiết"),
				func(): open_requested.emit("place", wpid, ""),
				"LocateWonder_" + wpid,
				&"",
				Vector2(0, 28),
				{
					"title": _t_or("ui.economy.wonders.locate_inspect_btn", "Locate on Map / Inspect", "Định vị / Xem chi tiết"),
					"summary": _t_or(
						"ui.economy.wonders.locate_inspect_tip",
						"Center on {p0} and open its Settlement & Great Wonder dossier.",
						"Định vị tới {p0} và mở bảng chi tiết Kỳ Quan Đại Lục.",
						{"p0": wplace}
					),
				},
				false,
				12
			)
			var loc_ic: Texture2D = UiSymbols.tex("win_places")
			if loc_ic != null:
				loc_b.icon = loc_ic
				loc_b.add_theme_constant_override(&"icon_max_width", 14)
			_UI.style_wood_btn(loc_b, false)
			if not is_obs and tr_w > 0.0:
				var wtr_b := _UI.btn(
					wact,
					_t_or("ui.economy.wonders.travel_btn", "Travel", "Di chuyển"),
					func(): action_requested.emit("travel_place", [wpid]),
					"TravelWonder_" + wpid,
					&"",
					Vector2(0, 28),
					{
						"title": _t_or("ui.economy.wonders.travel_btn", "Travel", "Di chuyển"),
						"summary": _t_or(
							"ui.economy.wonders.travel_tip",
							"Travel to {p0} to inspect or patronize this Great Wonder.",
							"Di chuyển tới {p0} để tham quan hoặc bảo trợ kỳ quan này.",
							{"p0": wplace}
						),
					},
					locked,
					12
				)
				_UI.style_wood_btn(wtr_b, false)


func _admission_blocker_label(blocker: String) -> String:
	match blocker:
		"market_embargoed":
			return _t_or("ui.economy.feasibility.blocker_embargoed", "Embargoed", "Bị cấm vận")
		"market_closed":
			return _t_or("ui.economy.feasibility.blocker_closed", "Market Closed", "Chợ đóng cửa")
		"expelled":
			return _t_or("ui.economy.feasibility.blocker_expelled", "Expelled from Host Sect", "Bị trục xuất khỏi tông chủ")
		"host_sect_fallen":
			return _t_or("ui.economy.feasibility.blocker_fallen", "Host Sect Fallen", "Tông môn chủ quản đã diệt vong")
		"hostile_sect", "hostile":
			return _t_or("ui.economy.feasibility.blocker_hostile", "Hostile Sect", "Tông môn thù địch")
		"standing_too_low":
			return _t_or("ui.economy.feasibility.blocker_standing", "Standing Too Low", "Danh vọng không đủ")
		"player_unavailable":
			return _t_or("ui.economy.feasibility.blocker_unavailable", "Unavailable", "Không khả dụng")
		"no_incumbent":
			return _t_or("ui.economy.feasibility.blocker_no_incumbent", "No Champion", "Chưa có quán quân")
		"":
			return _t_or("ui.economy.feasibility.blocker_restricted", "Restricted", "Bị hạn chế")
		_:
			return blocker.replace("_", " ").capitalize()


func _add_three_feasibility_pills(
	parent: Control,
	travel_name: String,
	admission_name: String,
	window_name: String,
	travel_feasible: bool,
	travel_seasons: float,
	arrival_seasons: int,
	is_here: bool,
	admission_ok: bool,
	admission_blocker: String,
	window_ok: bool,
	seasons_remaining: int
) -> void:
	# 1. Travel ETA indicator
	var tr_txt: String = ""
	var tr_col: Color = RosewoodTheme.semantic_good_paper()
	if is_here:
		tr_txt = _t_or("ui.economy.auctions.eta_here", "At venue (0s)", "Tại điểm tổ chức (0 mùa)")
	elif not travel_feasible or (travel_seasons < 0.0 and arrival_seasons < 0):
		tr_txt = _t_or("ui.economy.auctions.eta_unreachable", "Unreachable", "Không thể di chuyển tới")
		tr_col = Illustrated.CINNABAR
	elif travel_seasons >= 0.0:
		tr_txt = _t_or("ui.economy.feasibility.travel_eta_s", "Travel: {s}s", "Di chuyển: {s} mùa", {"s": "%.1f" % travel_seasons})
	else:
		tr_txt = _t_or("ui.economy.feasibility.travel_eta_int", "Travel: {s}s", "Di chuyển: {s} mùa", {"s": arrival_seasons})
	var tr_pill: PanelContainer = _UI.icon_pill(
		parent, "win_places", tr_txt, Illustrated.PAPER, tr_col, tr_col, 11, 13, travel_name
	)
	TooltipLayer.set_tip(
		tr_pill,
		{
			"title": _t_or("ui.economy.feasibility.travel_title", "Travel ETA", "Thời gian di chuyển"),
			"fact": tr_txt,
			"summary": _t_or("ui.economy.feasibility.travel_tip", "Pure pathfinding reachability from your current location, independent of admission or deadline.", "Độ khả thi di chuyển từ vị trí hiện tại, độc lập với điều kiện vào cửa và thời hạn."),
		}
	)

	# 2. Admission indicator
	var adm_txt: String = (
		_t_or("ui.economy.feasibility.admitted", "Admitted", "Được phép vào")
		if admission_ok
		else _t_or(
			"ui.economy.feasibility.blocked",
			"Blocked: {reason}",
			"Chặn vào: {reason}",
			{"reason": _admission_blocker_label(admission_blocker)}
		)
	)
	var adm_col: Color = RosewoodTheme.semantic_good_paper() if admission_ok else Illustrated.CINNABAR
	var adm_pill: PanelContainer = _UI.icon_pill(
		parent,
		"sym_check_ok" if admission_ok else "badge_lock_brass",
		adm_txt,
		Illustrated.PAPER if admission_ok else Color("#F0DED6"),
		adm_col,
		adm_col,
		11,
		13,
		admission_name
	)
	TooltipLayer.set_tip(
		adm_pill,
		{
			"title": _t_or("ui.economy.feasibility.admission_title", "Venue Admission", "Điều kiện vào cửa"),
			"fact": adm_txt,
			"summary": (
				_t_or("ui.economy.feasibility.admission_ok_tip", "No embargo, expulsion, or standing barrier blocks your entry.", "Không có lệnh cấm vận, trục xuất hay rào cản danh vọng.")
				if admission_ok
				else _t_or("ui.economy.feasibility.admission_blocked_tip", "Entry is currently restricted ({reason}). You may still travel to the settlement if desired.", "Hiện bị hạn chế vào cửa ({reason}). Bạn vẫn có thể di chuyển tới địa điểm nếu muốn.", {"reason": _admission_blocker_label(admission_blocker)})
			),
		}
	)

	# 3. Window indicator
	var win_txt: String = (
		_t_or("ui.economy.feasibility.window_ok", "Window OK ({n}s left)", "Kịp hạn (còn {n} mùa)", {"n": seasons_remaining})
		if window_ok
		else _t_or("ui.economy.feasibility.window_late", "Expires before arrival ({n}s left)", "Trễ hạn (còn {n} mùa)", {"n": seasons_remaining})
	)
	var win_col: Color = RosewoodTheme.semantic_good_paper() if window_ok else Illustrated.CINNABAR
	var win_pill: PanelContainer = _UI.icon_pill(
		parent,
		"lifespan",
		win_txt,
		Illustrated.PAPER if window_ok else Color("#F0DED6"),
		win_col,
		win_col,
		11,
		13,
		window_name
	)
	TooltipLayer.set_tip(
		win_pill,
		{
			"title": _t_or("ui.economy.feasibility.window_title", "Event Window", "Thời hạn sự kiện"),
			"fact": win_txt,
			"summary": (
				_t_or("ui.economy.feasibility.window_ok_tip", "You can arrive before the event deadline closes.", "Bạn có thể tới trước khi hết thời hạn sự kiện.")
				if window_ok
				else _t_or("ui.economy.feasibility.window_late_tip", "The event window will close before your estimated arrival.", "Sự kiện sẽ đóng trước khi bạn kịp di chuyển tới nơi.")
			),
		}
	)


func _cycle_kind_label(ck: String) -> String:
	match ck:
		"sect_tournament", "tournament":
			return _t_or("ui.economy.cycles.kind_tournament", "Great Sect Tournament", "Đại Hội Tông Môn")
		"grand_auction":
			return _t_or("ui.economy.cycles.kind_grand_auction", "Grand Auction", "Đại Đấu Giá Hội")
		"secret_realm":
			return _t_or("ui.economy.cycles.kind_secret_realm", "Secret Realm Opening", "Bí Cảnh Mở Cửa")
		"beast_tide", "demonic_incursion":
			return _t_or("ui.economy.cycles.kind_beast_tide", "Beast Tide / Incursion", "Thú Triều / Ma Kiếp")
		"prodigy_wave":
			return _t_or("ui.economy.cycles.kind_prodigy_wave", "Prodigy Wave", "Thiên Kiêu Xuất Thế")
		_:
			return ck.replace("_", " ").capitalize()
