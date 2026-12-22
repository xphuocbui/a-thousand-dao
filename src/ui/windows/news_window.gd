class_name NewsWindow
extends GameWindow
## The World News & Uncovered Chronicles window (Event Engine #23 Rule 20 + World Gen; Z6 hotkey N).
## Built strictly from read-only [method GameQuery.event_news] dictionaries (ADR-0006):
## never reads or mutates [GameSession], and strictly never displays still-hidden secret chronicles.

## Emitted when the player changes the filter tab ("all", "world", "sects", "cast", "personal", "chronicles").
signal filter_selected(filter_id: String)
## Emitted when the player navigates to another page of the World News feed.
signal page_changed(page_index: int)
## Emitted whenever News cards are built or rebuilt (initial show, filter, page, search, or locale refresh).
signal cards_rebuilt
## Emitted when the player clicks a contextual strategic CTA button on a chronicle row (`T2-05`):
## [param cta_kind] is one of `"open_war_lens"`, `"enter_tournament"`, `"locate_wonder"`, `"open_market"`.
signal strategic_cta_requested(cta_kind: String, payload: Dictionary)
## Emitted when the player clicks the [Last Digest] recall button in the News Log header.
signal last_digest_requested

const FILTER_ALL := "all"
const FILTER_WORLD := "world"
const FILTER_SECTS := "sects"
const FILTER_CAST := "cast"
const FILTER_PERSONAL := "personal"
const FILTER_CHRONICLES := "chronicles"
const FILTER_DIVINE := "divine"
const FILTER_NEWS := "news"  # Backward-compatible alias for all non-chronicle news
const FILTER_ORDER := [
	FILTER_ALL, FILTER_WORLD, FILTER_SECTS, FILTER_CAST, FILTER_PERSONAL, FILTER_CHRONICLES
]
const CATEGORY_FILTERS := [FILTER_WORLD, FILTER_SECTS, FILTER_CAST, FILTER_PERSONAL]
const DEFAULT_PAGE_SIZE := 20
const CARD_ICON_PX := 36.0
const SEARCH_MIN_W := 148.0
const _BANNED_CHROME_CODES: Array[int] = [0x25C6, 0x25C8, 0x2726, 0x25CF, 0x25C7, 0x2605, 0x25B8]

static var _re_delta: RegEx = null

## Optional `ui_windows.json` config.
var cfg: Dictionary = {}
## Maximum news cards rendered per page.
var page_size: int = DEFAULT_PAGE_SIZE

var _filter: String = FILTER_ALL
var _page: int = 0
var _total_pages: int = 1
var _search := LineEdit.new()
var _count := Label.new()
var _rows: Array = []  # [[Control, folded_text]]
var _group_headers: Array = []  # [[Control, Array[Control]]]
var _unread_ids: Dictionary = {}  # event_id -> true (highlighted with NEW badge during current view)
var _session_ref: GameSession = null
var _sandbox_mode: bool = false
var _last_digest_available: bool = false


## Window kind identifier for WindowHost routing (`"news"`).
func kind() -> String:
	return "news"


## Localized title for the News & Chronicles window.
func window_title(_v: Dictionary) -> String:
	return _t("ui.news.tin_giang_ho_bi_su")


## Returns the search bar when mounted and visible, or falls back to the base focus target.
func first_focus() -> Control:
	if _search.is_inside_tree() and _search.visible:
		return _search
	return super.first_focus()


## Marks [param ids] as unread for highlighting on the current/next build.
func set_unread_ids(ids: Dictionary) -> void:
	_unread_ids = ids.duplicate(true)


## Returns a copy of the currently tracked unread news IDs.
func unread_ids() -> Dictionary:
	return _unread_ids.duplicate(true)


## Pure read-only helper: computes `{event_id: true}` for visible news items absent from [param seen_ids].
static func compute_unread_ids(items: Array, seen_ids: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for raw in _filter_visible(items):
		var ev: Dictionary = raw as Dictionary
		var eid: String = str(ev.get("id", "")).strip_edges()
		if eid != "" and not seen_ids.has(eid):
			out[eid] = true
	return out


func _detach_keepers() -> void:
	for c in [_search, _count]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


## Refreshes localized search chrome, filter tabs, and news rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if is_instance_valid(_search):
		_search.placeholder_text = _t("ui.news.tim_kiem_tin_tuc_hoac_bi_su_ctrl_f")
		_search.accessibility_name = _t("ui.news.search_news_and_uncovered_chronicles")
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		var keep_q: String = _search.text if is_instance_valid(_search) else ""
		_detach_keepers()
		super.show_view(view, "", locked)
		if is_instance_valid(_search):
			_search.text = keep_q
			_apply_search_filter(keep_q)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Resets chronicle filter, pagination, unread highlights, cached rows, and search query when switching sessions.
func reset_session() -> void:
	_filter = FILTER_ALL
	_page = 0
	_total_pages = 1
	_unread_ids.clear()
	_rows.clear()
	_group_headers.clear()
	_session_ref = null
	_sandbox_mode = false
	_last_digest_available = false
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	super.reset_session()


## Binds a read-only [GameSession] reference for sandbox-only `[Divine]` filter detection (ADR-0006).
func bind_session_context(s: GameSession) -> void:
	_session_ref = s
	_sandbox_mode = s.is_sandbox_mode() if s != null else false
	if not _sandbox_mode and _filter == FILTER_DIVINE:
		_filter = FILTER_ALL


## Explicitly sets Sandbox Mode visibility for the conditional `[Divine]` filter pill.
func set_sandbox_mode(enabled: bool) -> void:
	var changed: bool = _sandbox_mode != enabled
	_sandbox_mode = enabled
	if not _sandbox_mode and _filter == FILTER_DIVINE:
		_filter = FILTER_ALL
		changed = true
	if changed and not view.is_empty():
		var saved: String = _search.text if is_instance_valid(_search) else ""
		show_view(view, "", locked)
		if is_instance_valid(_search):
			_search.text = saved
			_apply_search_filter(saved)


## Shows or hides the subtle `[Last Digest]` recall button in the News Log header.
func set_last_digest_available(available: bool) -> void:
	var changed: bool = _last_digest_available != available
	_last_digest_available = available
	if not changed or view.is_empty():
		return
	var saved: String = _search.text if is_instance_valid(_search) else ""
	show_view(view, "", locked)
	if is_instance_valid(_search):
		_search.text = saved
		_apply_search_filter(saved)


func _is_sandbox_active(v: Dictionary = view) -> bool:
	if _sandbox_mode or bool(v.get("sandbox_mode", false)):
		return true
	if _session_ref != null and _session_ref.is_sandbox_mode():
		return true
	return false


func _is_valid_filter(fid: String, v: Dictionary = view) -> bool:
	if fid in FILTER_ORDER or fid == FILTER_NEWS:
		return true
	return fid == FILTER_DIVINE and _is_sandbox_active(v)


## Pure predicate matching divine interventions and `div:` causal ripple events for the sandbox-only `[Divine]` filter.
static func is_divine_event(ev: Dictionary) -> bool:
	if str(ev.get("type", "")).strip_edges().to_lower() == "divine_intervention":
		return true
	if bool(ev.get("divine", false)):
		return true
	if str(ev.get("cause_ref", "")).strip_edges().begins_with("div:"):
		return true
	var data_raw: Variant = ev.get("data", null)
	if data_raw is Dictionary:
		var data: Dictionary = data_raw as Dictionary
		if bool(data.get("divine", false)):
			return true
		if str(data.get("cause_ref", "")).strip_edges().begins_with("div:"):
			return true
	return false


## The active filter ("all", "world", "sects", "cast", "personal", "chronicles", or legacy "news").
func active_filter() -> String:
	return _filter


## Current 0-based news page index.
func active_page() -> int:
	return _page


## Total page count for the active news filter.
func total_pages() -> int:
	return _total_pages


## Switches filter to [param filter_id], resets pagination to page 0, and rebuilds in place.
func select_filter(filter_id: String) -> void:
	var valid: bool = _is_valid_filter(filter_id, view)
	if not valid or filter_id == _filter:
		return
	_filter = filter_id
	_page = 0
	filter_selected.emit(filter_id)
	if not view.is_empty():
		var saved: String = _search.text
		show_view(view, "", locked)
		_search.text = saved
		_apply_search_filter(saved)


## Navigates to 0-based news page [param next_page] and rebuilds in place.
func select_page(next_page: int) -> void:
	var clamped: int = clampi(next_page, 0, maxi(0, _total_pages - 1))
	if clamped == _page:
		return
	_page = clamped
	page_changed.emit(_page)
	if not view.is_empty():
		var saved: String = _search.text
		show_view(view, "", locked)
		_search.text = saved
		_apply_search_filter(saved)
		scroll.scroll_vertical = 0


## Renders the news chronicle from [param v] with optional category filter [param section].
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	_detach_keepers()
	if v.has("sandbox_mode"):
		_sandbox_mode = bool(v.get("sandbox_mode", _sandbox_mode))
	if v.has("last_digest_available"):
		_last_digest_available = bool(v.get("last_digest_available", _last_digest_available))
	if _is_valid_filter(section, v):
		if _filter != section:
			_page = 0
		_filter = section
	elif _is_valid_filter(str(v.get("active_filter", "")), v):
		_filter = str(v.get("active_filter", ""))
	if _filter == FILTER_DIVINE and not _is_sandbox_active(v):
		_filter = FILTER_ALL
	if v.has("unread_ids") and v.get("unread_ids") is Dictionary:
		_unread_ids = Dictionary(v.get("unread_ids", {})).duplicate(true)
	super.show_view(v, "", is_locked)


func _build() -> void:
	var v: Dictionary = view
	_rows.clear()
	_group_headers.clear()
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	add_theme_constant_override(&"separation", 4 if compact else 6)
	var all_news: Array = _filter_visible(Array(v.get("news", [])))
	var annals_list: Array = _filter_visible(Array(v.get("annals_uncovered", [])))
	var cat_counts: Dictionary = _count_categories(all_news)
	var filtered_news: Array = _filter_news_by_tab(all_news, _filter)
	var q_fold: String = TextNorm.fold(_search.text.strip_edges()) if is_instance_valid(_search) else ""
	var search_news: Array = _filter_items_by_query(filtered_news, q_fold) if q_fold != "" else filtered_news
	var search_annals: Array = _filter_items_by_query(annals_list, q_fold) if q_fold != "" else annals_list

	var eff_ps: int = maxi(1, int(v.get("page_size", page_size)))
	var active_total: int = search_annals.size() if _filter == FILTER_CHRONICLES else search_news.size()
	_total_pages = maxi(1, int(ceili(float(active_total) / float(eff_ps))))
	_page = clampi(_page, 0, _total_pages - 1)
	var start_i: int = _page * eff_ps
	var end_i: int = mini(active_total, start_i + eff_ps)
	var page_news: Array = search_news.slice(start_i, end_i) if _filter != FILTER_CHRONICLES else []
	var page_annals: Array = (
		search_annals.slice(start_i, end_i)
		if _filter == FILTER_CHRONICLES
		else (search_annals.slice(0, mini(search_annals.size(), eff_ps)) if _page == 0 else [])
	)

	_build_header(all_news.size(), annals_list.size(), cat_counts)
	var ground: VBoxContainer = Illustrated.ground(body, 5 if compact else 8)
	if compact and ground.get_parent() is PanelContainer:
		var gpanel: PanelContainer = ground.get_parent() as PanelContainer
		var gsb: StyleBoxFlat = gpanel.get_theme_stylebox(&"panel") as StyleBoxFlat
		if gsb != null:
			var cgsb: StyleBoxFlat = gsb.duplicate() as StyleBoxFlat
			cgsb.content_margin_top = 4.0
			cgsb.content_margin_bottom = 4.0
			gpanel.add_theme_stylebox_override(&"panel", cgsb)
	if _filter == FILTER_CHRONICLES or (_filter == FILTER_ALL and (_page == 0 or not page_annals.is_empty())):
		_build_chronicles_section(ground, page_annals, search_annals.size())
	if _filter != FILTER_CHRONICLES:
		_build_news_section(ground, page_news, search_news.size())

	_build_footer(active_total)
	_update_search_count(q_fold, search_news.size(), search_annals.size())
	cards_rebuilt.emit()


func _build_header(news_n: int, annals_n: int, cat_counts: Dictionary) -> void:
	header.add_theme_constant_override(&"separation", 3 if compact else 5)
	var sum_row: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	sum_row.name = "NewsSummaryRow"
	sum_row.add_theme_constant_override(&"separation", 6)
	var sum_tex: Texture2D = UiSymbols.tex("win_news")
	if sum_tex != null:
		var sum_ic: TextureRect = _UI.tex_rect(
			sum_row,
			sum_tex,
			Vector2(16, 16) if compact else Vector2(18, 18),
			TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"NewsSummaryIcon"
		)
		sum_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sum_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sum_txt: String = ""
	if _session_ref != null and _session_ref.is_observer_mode():
		var total_count: int = news_n + annals_n
		var l_obs: Loc = _loc()
		if l_obs != null and l_obs.has_key("ui.news.observer_subtitle"):
			sum_txt = l_obs.t("ui.news.observer_subtitle", {"n": total_count})
		else:
			var fb_obs: String = "World chronicles recorded: {n}"
			if l_obs != null:
				if l_obs.active_locale() == Loc.PSEUDO_LOCALE:
					fb_obs = l_obs.pseudo_transform(fb_obs)
				sum_txt = l_obs.substitute_tokens(fb_obs, {"n": total_count})
			else:
				sum_txt = fb_obs.replace("{n}", str(total_count))
	else:
		sum_txt = _t(
			"ui.news.tin_giang_ho_bi_su_a_khai_mo_kiep_nay", {"p0": news_n, "p1": annals_n}
		)
	var summary: Label = _UI.wlbl(sum_row, sum_txt, 13 if compact else 14, null, &"", "NewsSummary", true)
	_UI.apply_surface_ink(summary, &"paper", false)
	summary.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(
		summary,
		{
			"title": _t("ui.news.tin_giang_ho_bi_su"),
			"summary": _t("ui.news.ghi_nhan_bien_co_cua_nhan_vat_a_quen_biet_su")
		}
	)
	if _last_digest_available:
		var digest_lbl: String = _t_or("ui.observer.recap.last_digest", "Last Digest", "Tóm lược gần nhất")
		var digest_btn := _UI.btn(
			sum_row,
			digest_lbl,
			func(): last_digest_requested.emit(),
			"NewsLastDigestBtn",
			&"",
			Vector2(0.0, 24.0 if compact else 26.0),
			{
				"title": digest_lbl,
				"summary": _t_or(
					"ui.observer.recap.last_digest_tip",
					"Reopen the last multi-year fast-forward digest.",
					"Mở lại bản tóm lược lần tua nhanh nhiều năm gần nhất."
				),
			},
			false,
			12 if compact else 13
		)
		digest_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dg_ic: String = "badge_biography_scroll" if UiSymbols.tex("badge_biography_scroll") != null else "win_news"
		_set_btn_icon(digest_btn, dg_ic, 14)
		_UI.style_wood_btn(digest_btn, false)
		digest_btn.accessibility_name = digest_lbl

	var active_tab_id: String = FILTER_ALL if _filter == FILTER_NEWS else _filter
	var tab_defs: Array = []
	var tab_order: Array = Array(FILTER_ORDER).duplicate()
	if _is_sandbox_active(view):
		tab_order.append(FILTER_DIVINE)
	for fid in tab_order:
		var t_lbl: String = _filter_tab_label(fid, news_n, annals_n, cat_counts)
		tab_defs.append(
			{
				"id": fid,
				"name": "Filter_" + fid,
				"label": t_lbl,
				"icon": _filter_icon_tex(fid),
				"a11y": t_lbl,
				"tip": t_lbl,
			}
		)
	var tabs: Control = _UI.tab_strip(header, tab_defs, active_tab_id, select_filter, compact)
	tabs.name = "NewsFilterTabs"
	if compact:
		if tabs is HFlowContainer:
			tabs.add_theme_constant_override(&"h_separation", 4)
			tabs.add_theme_constant_override(&"v_separation", 2)
		for ch in tabs.get_children():
			if ch is Button:
				var tb := ch as Button
				tb.custom_minimum_size = Vector2(0.0, 24.0)
				tb.add_theme_font_size_override(&"font_size", 12)
				tb.add_theme_constant_override(&"icon_max_width", 14)

	var search_row: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	search_row.name = "NewsSearchRow"
	search_row.add_theme_constant_override(&"separation", 8)
	_search.placeholder_text = _t("ui.news.tim_kiem_tin_tuc_hoac_bi_su_ctrl_f")
	_search.accessibility_name = _t("ui.news.search_news_and_uncovered_chronicles")
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size = Vector2(SEARCH_MIN_W, 24.0 if compact else 28.0)
	_search.add_theme_font_size_override(&"font_size", 13 if compact else 14)
	_search.add_theme_color_override(&"font_color", Illustrated.INK)
	_search.add_theme_color_override(&"font_placeholder_color", Color(Illustrated.GILT, 0.85))
	_search.add_theme_color_override(&"caret_color", Illustrated.INK)
	var pad_y: float = 2.0 if compact else 3.0
	var search_sb: StyleBoxFlat = _UI.sb(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.80), 1, 2, 8.0, pad_y)
	var search_focus_sb: StyleBoxFlat = _UI.sb(Illustrated.PAPER, Color("#24150E"), 2, 2, 8.0, pad_y)
	_search.add_theme_stylebox_override(&"normal", search_sb)
	_search.add_theme_stylebox_override(&"read_only", search_sb)
	_search.add_theme_stylebox_override(&"focus", search_focus_sb)
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	search_row.add_child(_search)
	_UI.apply_surface_ink(_count, &"paper", true)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	search_row.add_child(_count)


func _build_footer(total_items_in_tab: int) -> void:
	if _total_pages > 1:
		var pager := _UI.hbox(bar, 6, "NewsPaginationBar", false)
		pager.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var btn_sz := Vector2(72.0, 26.0 if compact else 28.0)
		var prev_btn := _UI.btn(
			pager,
			_t("ui.news.page_prev"),
			func(): select_page(_page - 1),
			"NewsPrevPageBtn",
			&"",
			btn_sz,
			null,
			_page <= 0,
			12 if compact else 13
		)
		_UI.style_wood_btn(prev_btn, false)
		TooltipLayer.set_tip(prev_btn, prev_btn.text)
		var page_lbl := _UI.lbl(
			pager,
			_t("ui.news.page_indicator", {"p0": _page + 1, "p1": _total_pages, "p2": total_items_in_tab}),
			12,
			null,
			false,
			&"RowLabel",
			"NewsPageLabel"
		)
		_UI.apply_surface_ink(page_lbl, &"paper", true)
		page_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var next_btn := _UI.btn(
			pager,
			_t("ui.news.page_next"),
			func(): select_page(_page + 1),
			"NewsNextPageBtn",
			&"",
			btn_sz,
			null,
			_page >= _total_pages - 1,
			12 if compact else 13
		)
		_UI.style_wood_btn(next_btn, false)
		TooltipLayer.set_tip(next_btn, next_btn.text)
	var foot_bar: HBoxContainer = _UI.header_meta_bar(bar, &"paper")
	foot_bar.name = "NewsFooterBar"
	var foot_txt: String = _t("ui.news.tin_giang_ho_n_chi_hien_thi_tin_nguoi_quen_s")
	var foot_lbl: Label = _UI.wlbl(foot_bar, foot_txt, 12 if compact else 13, null, &"RowLabel", "NewsFooter", true)
	_UI.apply_surface_ink(foot_lbl, &"paper", true)
	foot_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _make_chronicle_section(
	parent: Control, key: String, title: String, icon_tex: Texture2D, count_n: int, panel_name: String
) -> VBoxContainer:
	var col: VBoxContainer = Illustrated.inset(parent, "", true)
	col.add_theme_constant_override(&"separation", 5 if compact else 6)
	var panel_host: PanelContainer = col.get_parent() as PanelContainer
	if panel_host != null:
		panel_host.name = panel_name
		if compact:
			var psb: StyleBoxFlat = panel_host.get_theme_stylebox(&"panel") as StyleBoxFlat
			if psb != null:
				var cpsb: StyleBoxFlat = psb.duplicate() as StyleBoxFlat
				cpsb.content_margin_top = 5.0
				cpsb.content_margin_bottom = 5.0
				panel_host.add_theme_stylebox_override(&"panel", cpsb)
	var count_pill: PanelContainer = _UI.pill(
		str(count_n), Color("#24150E"), Illustrated.BRASS_DIM, Illustrated.BONE, 11, 7.0, 1.0, &"", "SectionCountPill"
	)
	var hdr_row: HBoxContainer = Illustrated.brass_section_header(col, title, icon_tex, count_pill)
	hdr_row.name = "SectionHeader_" + key
	hdr_row.custom_minimum_size = Vector2(0.0, 28.0 if compact else 32.0)
	hdr_row.focus_mode = Control.FOCUS_ALL
	hdr_row.accessibility_name = title
	_headings[key] = hdr_row
	_heading_order.append(key)
	return col


func _make_season_divider(
	parent: Control, year_n: int, season_n: int, season_txt: String, group_count: int, node_name: String
) -> HBoxContainer:
	var date_txt: String = _t("ui.news.nam", {"p0": year_n, "p1": season_txt})
	var s_tex: Texture2D = UiSymbols.tex(_season_icon_id(season_n, season_txt))
	var trailing: Control = null
	if group_count > 1:
		trailing = _UI.pill(
			str(group_count),
			Color("#2A1A12"),
			Illustrated.BRASS_DIM,
			Illustrated.BONE,
			11,
			6.0,
			1.0,
			&"",
			"SeasonGroupCount"
		)
	var div: HBoxContainer = Illustrated.brass_section_header(parent, date_txt, s_tex, trailing)
	div.name = node_name
	div.custom_minimum_size = Vector2(0.0, 24.0 if compact else 28.0)
	var title_lbl: Label = div.get_node_or_null("HeaderTitle") as Label
	if title_lbl != null:
		title_lbl.add_theme_font_size_override(&"font_size", 12 if compact else 13)
	return div


func _build_chronicles_section(parent: Control, annals_list: Array, total_annals: int = -1) -> void:
	var shown_total: int = total_annals if total_annals >= 0 else annals_list.size()
	var chron_hdr: String = _t("ui.news.bi_su_a_khai_mo", {"p0": shown_total})
	var box: VBoxContainer = _make_chronicle_section(
		parent,
		"uncovered_chronicles",
		chron_hdr,
		_resolve_painted_tex("seal_jade"),
		shown_total,
		"ChroniclesSection"
	)
	if annals_list.is_empty():
		if _filter == FILTER_CHRONICLES:
			var empty_l: Label = line(_t("ui.news.chua_giai_mat_thien_bi_su_nao_trong_kiep_nay"), box)
			_UI.apply_surface_ink(empty_l, &"paper", true)
			empty_l.name = "EmptyChronicles"
		return

	var last_group_key: String = ""
	var cur_group_cards: Array = []
	for i in annals_list.size():
		var ev: Dictionary = annals_list[i] as Dictionary
		var data: Dictionary = Dictionary(ev.get("data", {}))
		var cid: String = str(data.get("id", ev.get("id", "chron_%d" % i)))
		var title: String = str(data.get("title", data.get("name", cid)))
		var tier_raw: String = str(data.get("tier", "annal"))
		var tier_tag: String = _chronicle_tier_tag(tier_raw)
		var display_title: String = (
			_t("ui.news.bi_su_co_ai")
			if (title == cid or _looks_like_raw_chronicle_id(title))
			else title
		)
		var text: String = _loc().render_chronicle(ev)
		var year_n: int = int(ev.get("year", 0))
		var season_n: int = int(ev.get("season", 0))
		var season_txt: String = _season_name(season_n)
		var gkey: String = "%d_%d" % [year_n, season_n]
		if gkey != last_group_key:
			var run_len: int = _count_consecutive_season(annals_list, i, year_n, season_n)
			var div: HBoxContainer = _make_season_divider(
				box, year_n, season_n, season_txt, run_len, "SeasonGroup_chron_" + gkey
			)
			cur_group_cards = []
			_group_headers.append([div, cur_group_cards])
			last_group_key = gkey

		var art_info: Dictionary = _resolve_chronicle_art(ev, tier_raw)
		var card_parts: Dictionary = Illustrated.icon_entry_card(
			box,
			art_info["tex"] as Texture2D,
			display_title,
			"",
			Color(0, 0, 0, 0),
			"",
			"",
			CARD_ICON_PX
		)
		var card: PanelContainer = card_parts["card"] as PanelContainer
		card.name = "Chronicle_" + cid
		card.focus_mode = Control.FOCUS_ALL
		_apply_card_frame(card, true, true)
		_apply_socket_frame(card, card_parts["icon_rect"] as TextureRect, art_info, true)

		var col: VBoxContainer = card_parts["body_col"] as VBoxContainer
		col.name = "CardBodyCol"
		col.add_theme_constant_override(&"separation", 4)
		var title_lbl: Label = card_parts["title_label"] as Label
		var top: HBoxContainer = title_lbl.get_parent() as HBoxContainer
		_UI.apply_surface_ink(title_lbl, &"paper", false)
		title_lbl.theme_type_variation = &"HeadingLabel"
		title_lbl.add_theme_font_size_override(&"font_size", 14 if compact else 15)

		var tier_pill: PanelContainer = _make_badge_pill(
			null,
			_resolve_painted_tex("win_codex"),
			tier_tag,
			Color("#24150E"),
			Illustrated.BRASS,
			Illustrated.BONE,
			11,
			14,
			"ChronicleIdTag"
		)
		top.add_child(tier_pill)
		top.move_child(tier_pill, 0)

		var status_txt: String = _strip_chrome_glyphs(_t("ui.news.bi_su_a_giai_mat"))
		_make_badge_pill(
			top,
			UiSymbols.tex("achievement_earned"),
			status_txt,
			Color("#2E1D13"),
			Illustrated.BRASS_DIM,
			Illustrated.BONE,
			11,
			14,
			"ChronicleStatusTag"
		)

		var meta_row := _UI.hbox(col, 6, "", true)
		var s_tex: Texture2D = UiSymbols.tex(_season_icon_id(season_n, season_txt))
		if s_tex != null:
			var s_ic: TextureRect = _UI.tex_rect(
				meta_row, s_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SeasonIcon"
			)
			s_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			s_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var meta_txt: String = _t("ui.news.nam", {"p0": year_n, "p1": season_txt})
		var meta_lbl: Label = _UI.wlbl(meta_row, meta_txt, 12, null, &"RowLabel", "", true)
		_UI.apply_surface_ink(meta_lbl, &"paper", true)
		meta_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var body_r: RichTextLabel = _UI.rtxt(
			col, _decorate_news_line(text, 14), 14, Illustrated.INK, true, "ChronicleBody", true
		)
		body_r.theme_type_variation = &"PaperRichText"
		var body_plain := _UI.lbl(col, text, 0, null, false, &"", "ChronicleBodyPlain")
		body_plain.visible = false
		body_plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var raw_ev_text: String = str(ev.get("text", ""))
		var id_meta_txt: String = cid if (raw_ev_text == "" or raw_ev_text == text) else ("%s %s" % [cid, raw_ev_text])
		var id_meta := _UI.lbl(col, id_meta_txt, 0, null, false, &"", "ChronicleIdMeta")
		id_meta.visible = false
		id_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_attach_entity_chips(col, ev)
		TooltipLayer.set_tip(
			card,
			{
				"title": display_title,
				"fact": _t("ui.news.bi_su_a_giai_mat_nam", {"p0": year_n}),
				"summary": text
			}
		)
		cur_group_cards.append(card)
		_rows.append([card, TextNorm.fold(cid + " " + display_title + " " + text)])


func _build_news_section(parent: Control, page_news: Array, total_in_tab: int) -> void:
	var news_hdr: String = _news_section_header(total_in_tab)
	var box: VBoxContainer = _make_chronicle_section(
		parent,
		"world_news",
		news_hdr,
		_filter_icon_tex(_filter),
		total_in_tab,
		"WorldNewsSection"
	)
	if page_news.is_empty():
		var empty_key: String = (
			"ui.news.chua_co_tin_tuc_moi_tu_nguoi_quen_hoac_su_ki"
			if _filter in [FILTER_ALL, FILTER_NEWS]
			else "ui.news.empty_category"
		)
		var empty_l: Label = line(_t(empty_key), box)
		_UI.apply_surface_ink(empty_l, &"paper", true)
		empty_l.name = "EmptyNews"
		return

	var last_group_key: String = ""
	var cur_group_cards: Array = []
	for i in page_news.size():
		var ev: Dictionary = page_news[i] as Dictionary
		var data: Dictionary = Dictionary(ev.get("data", {}))
		var eid: String = str(ev.get("id", "news_%d" % i))
		var text: String = _loc().render_chronicle(ev)
		var year_n: int = int(ev.get("year", 0))
		var season_n: int = int(ev.get("season", 0))
		var season_txt: String = _season_name(season_n)
		var is_major: bool = bool(data.get("newsworthy", false))
		var narration: String = _loc().render_chronicle_narration(ev).strip_edges()
		var cat_id: String = _event_category(ev)
		var is_unread: bool = eid != "" and _unread_ids.has(eid)

		var gkey: String = "%d_%d" % [year_n, season_n]
		if gkey != last_group_key:
			var run_len: int = _count_consecutive_season(page_news, i, year_n, season_n)
			var div: HBoxContainer = _make_season_divider(
				box, year_n, season_n, season_txt, run_len, "SeasonGroup_" + gkey
			)
			cur_group_cards = []
			_group_headers.append([div, cur_group_cards])
			last_group_key = gkey

		var date_txt: String = _t("ui.news.nam", {"p0": year_n, "p1": season_txt})
		var art_info: Dictionary = _resolve_news_art(ev, cat_id, is_major, text, narration)
		var card_parts: Dictionary = Illustrated.icon_entry_card(
			box,
			art_info["tex"] as Texture2D,
			date_txt,
			"",
			Color(0, 0, 0, 0),
			"",
			"",
			CARD_ICON_PX
		)
		var card: PanelContainer = card_parts["card"] as PanelContainer
		card.name = "News_" + eid
		card.focus_mode = Control.FOCUS_ALL
		_apply_card_frame(card, is_major, false)
		_apply_socket_frame(card, card_parts["icon_rect"] as TextureRect, art_info, is_major)

		var col: VBoxContainer = card_parts["body_col"] as VBoxContainer
		col.name = "CardBodyCol"
		col.add_theme_constant_override(&"separation", 3)

		var date_lbl: Label = card_parts["title_label"] as Label
		var top: HBoxContainer = date_lbl.get_parent() as HBoxContainer
		_UI.apply_surface_ink(date_lbl, &"paper", true)
		date_lbl.add_theme_font_size_override(&"font_size", 12 if compact else 13)
		date_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var s_tex: Texture2D = UiSymbols.tex(_season_icon_id(season_n, season_txt))
		if s_tex != null:
			var s_ic: TextureRect = _UI.tex_rect(
				null, s_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SeasonIcon"
			)
			s_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			s_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			top.add_child(s_ic)
			top.move_child(s_ic, 0)

		if is_unread:
			_make_badge_pill(
				top,
				UiSymbols.tex("badge_star_dao"),
				_strip_chrome_glyphs(_t("ui.news.unread_pill")),
				Color("#6E1E16"),
				Illustrated.BRASS,
				Illustrated.BONE,
				11,
				12,
				"NewsUnreadPill"
			)
		var tag_txt: String = _strip_chrome_glyphs(
			_t("ui.news.tag_newsworthy" if is_major else "ui.news.tin_nguoi_quen")
		)
		_make_badge_pill(
			top,
			UiSymbols.tex("badge_star_dao") if is_major else UiSymbols.tex("win_character"),
			tag_txt,
			Color("#3A1D16") if is_major else Color("#D4C39C"),
			Illustrated.BRASS if is_major else Illustrated.SEPIA,
			Illustrated.BONE if is_major else Illustrated.INK,
			11,
			13,
			"NewsTagPill"
		)
		var cat_label: String = _category_tag_label(cat_id)
		_make_badge_pill(
			top,
			_filter_icon_tex(cat_id),
			cat_label,
			Color("#24150E"),
			Illustrated.BRASS_DIM,
			Illustrated.BONE,
			11,
			12,
			"NewsCategoryPill"
		)

		var body_r: RichTextLabel = _UI.rtxt(
			col, _decorate_news_line(text, 14), 14, Illustrated.INK, true, "NewsBody", true
		)
		body_r.theme_type_variation = &"PaperRichText"
		var body_plain := _UI.lbl(col, text, 0, null, false, &"", "NewsBodyPlain")
		body_plain.visible = false
		body_plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if narration != "" and narration != text:
			var nar_r: RichTextLabel = _UI.rtxt(
				col, _decorate_news_line(narration, 13), 13, Color(Illustrated.INK, 0.82), true, "NewsConsequence", true
			)
			nar_r.theme_type_variation = &"PaperRichText"
		_attach_entity_chips(col, ev)
		TooltipLayer.set_tip(card, {"title": date_txt, "fact": tag_txt, "summary": text})
		cur_group_cards.append(card)
		_rows.append([card, TextNorm.fold(text + " " + narration + " " + tag_txt + " " + cat_label)])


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


## Pure classifier returning contextual strategic CTA specs for chronicle event [param ev] (`T2-05`):
## War -> `open_war_lens`, Tournament -> `enter_tournament`, Great Project -> `locate_wonder`,
## Shortage / Auction -> `open_market`.
static func classify_strategic_ctas(ev: Dictionary) -> Array:
	if ev.is_empty():
		return []
	var data: Dictionary = Dictionary(ev.get("data", {})) if ev.get("data") is Dictionary else {}
	var params: Dictionary = Dictionary(ev.get("text_params", data.get("text_params", {})))
	var ev_type: String = str(ev.get("type", ev.get("kind", ""))).strip_edges().to_lower()
	var d_kind: String = str(data.get("kind", data.get("cycle_kind", data.get("event_kind", "")))).strip_edges().to_lower()
	var tkey: String = str(ev.get("text_key", data.get("text_key", ""))).strip_edges().to_lower()
	var tag_blob: String = " %s %s %s " % [ev_type, d_kind, tkey]
	var place_id: String = str(
		ev.get(
			"place_id",
			data.get("place_id", params.get("place_id", ""))
		)
	).strip_edges()
	if place_id == "":
		var pl_ids: Array = Array(ev.get("place_ids", data.get("place_ids", [])))
		if not pl_ids.is_empty():
			place_id = str(pl_ids[0]).strip_edges()
	var sect_id: String = str(ev.get("sect_id", data.get("sect_id", params.get("sect_id", "")))).strip_edges()
	var war_id: String = str(ev.get("war_id", data.get("war_id", params.get("war_id", "")))).strip_edges()
	var auction_id: String = str(ev.get("auction_id", data.get("auction_id", params.get("auction_id", "")))).strip_edges()
	var out: Array = []

	var is_war: bool = (
		war_id != ""
		or ev_type in ["sect_war", "war", "war_declared", "war_started", "war_ended", "war_truce", "siege", "province_conquest"]
		or ev_type.begins_with("war_")
		or ev_type.ends_with("_war")
		or d_kind.contains("sect_war")
		or tkey.contains("sect_war")
		or tkey.contains(".war_")
		or tkey.contains("history.war")
	)
	if is_war:
		out.append({
			"kind": "open_war_lens",
			"icon": "badge_combat_jian",
			"payload": {
				"event_id": str(ev.get("id", "")),
				"war_id": war_id,
				"sect_id": sect_id,
				"place_id": place_id,
			},
		})

	var is_tournament: bool = (
		tag_blob.contains("tournament")
		or tag_blob.contains("dai_hoi")
		or tag_blob.contains("grand_tourney")
	)
	if is_tournament:
		out.append({
			"kind": "enter_tournament",
			"icon": "badge_star_dao",
			"payload": {
				"event_id": str(ev.get("id", "")),
				"place_id": place_id,
				"sect_id": sect_id,
			},
		})

	var is_gp: bool = (
		str(data.get("great_project_id", data.get("wonder_id", ""))).strip_edges() != ""
		or tag_blob.contains("great_project")
		or tag_blob.contains("wonder")
		or ev_type.begins_with("gp_")
		or tkey.contains("history.great_project")
		or tkey.contains("history.gp_")
	)
	if is_gp:
		out.append({
			"kind": "locate_wonder",
			"icon": "win_places",
			"payload": {
				"event_id": str(ev.get("id", "")),
				"place_id": place_id,
				"wonder_id": str(data.get("wonder_id", data.get("great_project_id", ""))),
				"event": ev.duplicate(true),
			},
		})

	var is_market: bool = (
		auction_id != ""
		or tag_blob.contains("shortage")
		or tag_blob.contains("auction")
		or tag_blob.contains("scarcity")
		or tag_blob.contains("market_boom")
		or tag_blob.contains("price_spike")
		or tag_blob.contains("dau_gia")
	)
	if is_market:
		out.append({
			"kind": "open_market",
			"icon": "win_economy",
			"payload": {
				"event_id": str(ev.get("id", "")),
				"place_id": place_id,
				"auction_id": auction_id,
			},
		})
	return out


func _emit_strategic_cta(cta_kind: String, payload: Dictionary) -> void:
	strategic_cta_requested.emit(cta_kind, payload.duplicate(true))
	match cta_kind:
		"open_war_lens":
			var target: String = str(payload.get("war_id", payload.get("sect_id", "")))
			action_requested.emit("open_war_lens", [target])
		"enter_tournament":
			action_requested.emit("enter_evergreen_tournament", [])
		"locate_wonder":
			var pid: String = str(payload.get("place_id", ""))
			action_requested.emit("locate_wonder", [pid])
		"open_market":
			var m_pid: String = str(payload.get("place_id", ""))
			open_requested.emit("market", m_pid, "")


func _attach_entity_chips(col: VBoxContainer, ev: Dictionary) -> void:
	var p_chips: Array = _resolve_chips(ev, "person_chips", "person_ids")
	var pl_chips: Array = _resolve_chips(ev, "place_chips", "place_ids")
	var s_chips: Array = _resolve_sect_chips(ev)
	var ctas: Array = classify_strategic_ctas(ev)
	if p_chips.is_empty() and pl_chips.is_empty() and s_chips.is_empty() and ctas.is_empty():
		return
	var row := _UI.hflow(col, 6, 4, "NewsEntityChips")
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for raw_p in p_chips:
		var pd: Dictionary = raw_p as Dictionary
		var pid: String = str(pd.get("id", "")).strip_edges()
		var pname: String = str(pd.get("name", pid)).strip_edges()
		if pid == "":
			continue
		var pb: Button = _make_jump_chip(
			row,
			pname,
			"win_character",
			"PersonChip_" + pid,
			_t("ui.news.open_person_tip", {"p0": pname}),
			func(): open_requested.emit("person", pid, "")
		)
		pb.accessibility_name = _t("ui.news.open_person_tip", {"p0": pname})
	for raw_pl in pl_chips:
		var pld: Dictionary = raw_pl as Dictionary
		var plid: String = str(pld.get("id", "")).strip_edges()
		var plname: String = str(pld.get("name", plid)).strip_edges()
		if plid == "":
			continue
		var plb: Button = _make_jump_chip(
			row,
			plname,
			"win_places",
			"PlaceChip_" + plid,
			_t("ui.news.open_place_tip", {"p0": plname}),
			func(): open_requested.emit("place", plid, "")
		)
		plb.accessibility_name = _t("ui.news.open_place_tip", {"p0": plname})
	for raw_s in s_chips:
		var sd: Dictionary = raw_s as Dictionary
		var sid: String = str(sd.get("id", "")).strip_edges()
		var sname: String = str(sd.get("name", "")).strip_edges()
		if sid == "" or sname == "":
			continue
		var stip: String = _t("ui.window.open_target", {"target": sname})
		var sb: Button = _make_jump_chip(
			row,
			sname,
			"win_sect",
			"SectChip_" + sid,
			stip,
			func(): open_requested.emit("sect", sid, "")
		)
		sb.accessibility_name = stip
	for raw_cta in ctas:
		var cta: Dictionary = raw_cta as Dictionary
		var ckind: String = str(cta.get("kind", ""))
		var cicon: String = str(cta.get("icon", "win_news"))
		var cpay: Dictionary = Dictionary(cta.get("payload", {}))
		var clabel: String = ""
		var ctip: String = ""
		var needs_unlocked: bool = false
		match ckind:
			"open_war_lens":
				clabel = _t_or("ui.news.cta_open_war_lens", "Open War Lens", "Mở Bản Đồ Chiến Sự")
				ctip = _t_or("ui.news.cta_open_war_lens_tip", "Switch the map to the Diplomatic War Lens.", "Chuyển bản đồ sang lớp Chiến Sự Tông Môn.")
			"enter_tournament":
				clabel = _t_or("ui.news.cta_enter_tournament", "Enter Tournament", "Tham Gia Đại Hội")
				ctip = _t_or("ui.news.cta_enter_tournament_tip", "Register for the active Continental Grand Tournament.", "Ghi danh tham dự Đại Hội Thiên Kiêu đang diễn ra.")
				needs_unlocked = true
			"locate_wonder":
				clabel = _t_or("ui.news.cta_locate_wonder", "Locate Wonder", "Định Vị Kỳ Quan")
				ctip = _t_or("ui.news.cta_locate_wonder_tip", "Focus the map on this Great Project wonder.", "Đưa góc nhìn bản đồ tới vị trí Kỳ Quan này.")
			"open_market":
				clabel = _t_or("ui.news.cta_open_market", "Open Market", "Mở Phường Thị")
				ctip = _t_or("ui.news.cta_open_market_tip", "Open the Market & Auction window to act on this trade event.", "Mở Phường Thị & Đấu Giá để giao dịch theo biến động này.")
			_:
				continue
		var cbtn: Button = _make_cta_chip(
			row,
			clabel,
			cicon,
			"NewsCta_" + ckind,
			{"title": clabel, "summary": ctip},
			func(): _emit_strategic_cta(ckind, cpay),
			locked and needs_unlocked
		)
		cbtn.accessibility_name = clabel


static func _make_cta_chip(
	parent: Control,
	label: String,
	icon_id: String,
	node_name: String,
	tip: Variant,
	on_pressed: Callable,
	is_disabled: bool = false
) -> Button:
	var b := _UI.btn(parent, "%s  ›" % label, on_pressed, node_name, &"", Vector2(0.0, 24.0), tip, is_disabled, 12)
	b.focus_mode = Control.FOCUS_ALL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var norm: StyleBoxFlat = _UI.sb(Color("#3B2414"), Illustrated.BRASS, 1, 10, 9.0, 2.0)
	var hov: StyleBoxFlat = _UI.sb_dup(norm, Color("#52321B"), Color("#F0CF78"))
	var prs: StyleBoxFlat = _UI.sb_dup(norm, Color("#24150D"), Color("#E8C166"))
	var dis: StyleBoxFlat = _UI.sb_dup(norm, Color("#241913"), Illustrated.SEPIA)
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		true,
		{"c": Color("#FFF0C8"), "h": Color("#FFF8E0"), "f": Color("#FFF0C8"), "p": Color("#E8C166"), "d": Color("#9E8E72")},
		12,
		hov
	)
	_set_btn_icon(b, icon_id, 13)
	return b


static func _make_jump_chip(
	parent: Control, label: String, icon_id: String, node_name: String, tip: Variant, on_pressed: Callable
) -> Button:
	var b := _UI.btn(parent, "%s  ›" % label, on_pressed, node_name, &"", Vector2(0.0, 24.0), tip, false, 12)
	b.focus_mode = Control.FOCUS_ALL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var norm: StyleBoxFlat = _UI.sb(Color("#2B1B12"), Illustrated.BRASS_DIM, 1, 10, 9.0, 2.0)
	var hov: StyleBoxFlat = _UI.sb_dup(norm, Color("#3F2719"), Illustrated.BRASS)
	var prs: StyleBoxFlat = _UI.sb_dup(norm, Color("#1E120C"), Color("#E8C166"))
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		null,
		true,
		{"c": Illustrated.BONE, "h": Color("#FFF4D8"), "f": Color("#FFF4D8"), "p": Color("#E8C166")},
		12,
		hov
	)
	_set_btn_icon(b, icon_id, 14)
	return b


static func _apply_card_frame(card: PanelContainer, is_highlight: bool, is_chronicle: bool) -> void:
	var bg: Color = Illustrated.PAPER if (is_highlight or is_chronicle) else Illustrated.PAPER_TILE
	var edge: Color = Illustrated.BRASS if (is_highlight or is_chronicle) else Color(Illustrated.SEPIA, 0.82)
	var bw: int = 2 if (is_highlight or is_chronicle) else 1
	var sb: StyleBoxFlat = Illustrated.recess(bg, edge, bw, 6.0, 3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sb.border_width_bottom = 2
	if is_highlight or is_chronicle:
		sb.border_width_left = 3
	card.add_theme_stylebox_override(&"panel", sb)


static func _apply_socket_frame(
	card: PanelContainer, icon_rect: TextureRect, art_info: Dictionary, is_highlight: bool
) -> void:
	var sock: PanelContainer = card.find_child("IconSocket", true, false) as PanelContainer
	if sock != null:
		var sbg: Color = Color("#341714") if is_highlight else Color("#22150E")
		var sedge: Color = Illustrated.BRASS if is_highlight else Illustrated.BRASS_DIM
		sock.add_theme_stylebox_override(&"panel", Illustrated.box(sbg, sedge, 2 if is_highlight else 1, 2.0, 3))
	if icon_rect != null:
		var use_cover: bool = bool(art_info.get("cover", false))
		var use_top: bool = bool(art_info.get("top_crop", false))
		var raw_tex: Texture2D = art_info.get("tex", null) as Texture2D
		if raw_tex != null and use_top:
			icon_rect.texture = Illustrated.top_crop_square(raw_tex)
		if use_cover:
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			icon_rect.clip_contents = true
		else:
			icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED


static func _make_badge_pill(
	parent: Control,
	icon_tex: Texture2D,
	text: String,
	bg: Color,
	border: Color,
	text_col: Color,
	fs: int = 11,
	icon_px: int = 13,
	ctl_name: String = ""
) -> PanelContainer:
	var p: PanelContainer = _UI.panel(parent, _UI.sb(bg, border, 1, 3, 6.0, 2.0), ctl_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _UI.hbox(p, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_tex != null:
		var ic := _UI.tex_rect(row, icon_tex, Vector2(icon_px, icon_px))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.lbl(row, text, fs, text_col)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


static func _count_consecutive_season(items: Array, start_idx: int, year_n: int, season_n: int) -> int:
	var n: int = 0
	for idx in range(start_idx, items.size()):
		if not (items[idx] is Dictionary):
			break
		var d: Dictionary = items[idx] as Dictionary
		if int(d.get("year", 0)) != year_n or int(d.get("season", 0)) != season_n:
			break
		n += 1
	return n


static func _resolve_chips(ev: Dictionary, chips_key: String, ids_key: String) -> Array:
	var raw_chips: Variant = ev.get(chips_key, [])
	if raw_chips is Array and not (raw_chips as Array).is_empty():
		var out: Array = []
		for item in raw_chips as Array:
			if item is Dictionary and str((item as Dictionary).get("id", "")).strip_edges() != "":
				out.append(item)
		if not out.is_empty():
			return out
	var raw_ids: Variant = ev.get(ids_key, [])
	var fallback: Array = []
	if raw_ids is Array:
		for raw_id in raw_ids as Array:
			var sid: String = str(raw_id).strip_edges()
			if sid != "":
				fallback.append({"id": sid, "name": sid})
	return fallback


static func _resolve_sect_chips(ev: Dictionary) -> Array:
	var raw_chips: Variant = ev.get("sect_chips", [])
	if raw_chips is Array and not (raw_chips as Array).is_empty():
		var out: Array = []
		for item in raw_chips as Array:
			if item is Dictionary:
				var sd: Dictionary = item as Dictionary
				var sid: String = str(sd.get("id", "")).strip_edges()
				var sname: String = str(sd.get("name", "")).strip_edges()
				if sid != "" and sname != "":
					out.append({"id": sid, "name": sname})
		if not out.is_empty():
			return out
	var data: Dictionary = Dictionary(ev.get("data", {}))
	var d_sid: String = str(data.get("sect_id", "")).strip_edges()
	var d_sname: String = str(data.get("sect_name", "")).strip_edges()
	if d_sid != "" and d_sname != "":
		return [{"id": d_sid, "name": d_sname}]
	return []


func _filter_tab_label(fid: String, news_n: int, annals_n: int, cat_counts: Dictionary) -> String:
	match fid:
		FILTER_ALL:
			return _t("ui.news.tat_ca", {"p0": news_n + annals_n})
		FILTER_WORLD:
			return _t("ui.news.cat_world", {"p0": int(cat_counts.get(FILTER_WORLD, 0))})
		FILTER_SECTS:
			return _t("ui.news.cat_sects", {"p0": int(cat_counts.get(FILTER_SECTS, 0))})
		FILTER_CAST:
			return _t("ui.news.cat_cast", {"p0": int(cat_counts.get(FILTER_CAST, 0))})
		FILTER_PERSONAL:
			return _t("ui.news.cat_personal", {"p0": int(cat_counts.get(FILTER_PERSONAL, 0))})
		FILTER_CHRONICLES:
			return _t("ui.news.bi_su_a_khai_mo", {"p0": annals_n})
		FILTER_DIVINE:
			var div_n: int = int(cat_counts.get(FILTER_DIVINE, 0))
			var base_div: String = _t_or("ui.news.filter_divine", "Divine", "Thiên Đạo", {"p0": div_n, "n": div_n})
			return base_div if base_div.contains("(%d)" % div_n) else ("%s (%d)" % [base_div, div_n])
	return _t("ui.news.tat_ca", {"p0": news_n + annals_n})


func _news_section_header(total_in_tab: int) -> String:
	match _filter:
		FILTER_WORLD:
			return _t("ui.news.cat_world", {"p0": total_in_tab})
		FILTER_SECTS:
			return _t("ui.news.cat_sects", {"p0": total_in_tab})
		FILTER_CAST:
			return _t("ui.news.cat_cast", {"p0": total_in_tab})
		FILTER_PERSONAL:
			return _t("ui.news.cat_personal", {"p0": total_in_tab})
		FILTER_DIVINE:
			var base_h: String = _t_or("ui.news.filter_divine", "Divine", "Thiên Đạo", {"p0": total_in_tab, "n": total_in_tab})
			return base_h if base_h.contains("(%d)" % total_in_tab) else ("%s (%d)" % [base_h, total_in_tab])
	return _t("ui.news.tin_giang_ho", {"p0": total_in_tab})


func _category_tag_label(cat_id: String) -> String:
	match cat_id:
		FILTER_SECTS:
			return _t("ui.news.cat_tag_sects")
		FILTER_CAST:
			return _t("ui.news.cat_tag_cast")
		FILTER_PERSONAL:
			return _t("ui.news.cat_tag_personal")
	return _t("ui.news.cat_tag_world")


func _chronicle_tier_tag(tier_raw: String) -> String:
	match tier_raw.strip_edges().to_lower():
		"annal", "annals":
			return _t("ui.news.tier_annal")
		"legend", "myth":
			return _t("ui.news.tier_legend")
		"secret", "chronicle":
			return _t("ui.news.tier_chronicle")
	return _t("ui.news.tier_chronicle")


static func _event_category(ev: Dictionary) -> String:
	var direct: String = str(ev.get("category", "")).strip_edges().to_lower()
	if direct in CATEGORY_FILTERS:
		return direct
	var data: Dictionary = Dictionary(ev.get("data", {}))
	var dcat: String = str(data.get("category", "")).strip_edges().to_lower()
	if dcat in CATEGORY_FILTERS:
		return dcat
	var ev_type: String = str(ev.get("type", "")).to_lower()
	if str(data.get("scripted_event_id", "")) != "" or ev_type == "scripted_world_event":
		return FILTER_WORLD
	if not bool(data.get("newsworthy", false)):
		return FILTER_PERSONAL
	if bool(data.get("cast_life", false)) or ev_type == "cast_life":
		return FILTER_CAST
	if (
		str(data.get("sect_id", "")) != ""
		or str(data.get("sect_key", "")) != ""
		or ev_type.contains("sect")
		or ev_type.contains("war")
	):
		return FILTER_SECTS
	return FILTER_WORLD


static func _count_categories(items: Array) -> Dictionary:
	var counts: Dictionary = {
		FILTER_WORLD: 0,
		FILTER_SECTS: 0,
		FILTER_CAST: 0,
		FILTER_PERSONAL: 0,
		FILTER_DIVINE: 0,
	}
	for raw in items:
		if raw is Dictionary:
			var ev: Dictionary = raw as Dictionary
			var c: String = _event_category(ev)
			counts[c] = int(counts.get(c, 0)) + 1
			if is_divine_event(ev):
				counts[FILTER_DIVINE] = int(counts.get(FILTER_DIVINE, 0)) + 1
	return counts


static func _filter_news_by_tab(items: Array, tab: String) -> Array:
	if tab in [FILTER_ALL, FILTER_NEWS]:
		return items
	if tab == FILTER_CHRONICLES:
		return []
	if tab == FILTER_DIVINE:
		var div_out: Array = []
		for raw in items:
			if raw is Dictionary and is_divine_event(raw as Dictionary):
				div_out.append(raw)
		return div_out
	var out: Array = []
	for raw in items:
		if raw is Dictionary and _event_category(raw as Dictionary) == tab:
			out.append(raw)
	return out


func _filter_items_by_query(items: Array, q_fold: String) -> Array:
	if q_fold == "":
		return items
	var out: Array = []
	for raw in items:
		if not (raw is Dictionary):
			continue
		var ev: Dictionary = raw as Dictionary
		var data: Dictionary = Dictionary(ev.get("data", {}))
		var blob: String = TextNorm.fold(
			"%s %s %s %s %s %s" % [
				str(data.get("id", ev.get("id", ""))),
				str(data.get("title", data.get("name", ""))),
				_loc().render_chronicle(ev),
				str(ev.get("text", "")),
				_loc().render_chronicle_narration(ev),
				str(data.get("narration", "")),
			]
		)
		if blob.contains(q_fold):
			out.append(ev)
	return out


static func _looks_like_raw_chronicle_id(s: String) -> bool:
	var t: String = s.strip_edges()
	if t == "":
		return true
	var re := RegEx.new()
	re.compile("^[A-Z]-[a-z0-9_]+-\\d+$|^chron_\\d+$")
	return re.search(t) != null


static func _strip_chrome_glyphs(raw: String) -> String:
	var out: String = raw
	for code in _BANNED_CHROME_CODES:
		var ch: String = String.chr(code)
		if out.contains(ch):
			out = out.replace(ch, "")
	return out.strip_edges()


static func _resolve_painted_tex(id: String) -> Texture2D:
	if id == "":
		return null
	var t: Texture2D = UiSymbols.tex(id)
	if t != null:
		return t
	return UiSymbols.ornament_tex(id, true)


static func _set_btn_icon(b: Button, icon_id: String, px: int = 15) -> void:
	var t: Texture2D = _resolve_painted_tex(icon_id)
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)
		b.add_theme_constant_override(&"h_separation", 5)


static func _filter_icon_id(fid: String) -> String:
	match fid:
		FILTER_WORLD, FILTER_NEWS:
			return "win_places"
		FILTER_SECTS:
			return "win_sect"
		FILTER_CAST:
			return "badge_star_dao"
		FILTER_PERSONAL:
			return "win_character"
		FILTER_CHRONICLES:
			return "win_codex"
		FILTER_DIVINE:
			return "seal_thien_dao" if UiSymbols.tex("seal_thien_dao") != null else "badge_star_dao"
	return "win_news"


static func _filter_icon_tex(fid: String) -> Texture2D:
	return _resolve_painted_tex(_filter_icon_id(fid))


static func _season_icon_id(season_idx: int, season_text: String = "") -> String:
	var low: String = season_text.to_lower()
	if low.contains("spring") or low.contains("xuân") or low.contains("xuan") or low.contains("春"):
		return "season_spring"
	if low.contains("summer") or low.contains("hạ") or low.contains("ha") or low.contains("夏"):
		return "season_summer"
	if low.contains("autumn") or low.contains("fall") or low.contains("thu") or low.contains("秋"):
		return "season_autumn"
	if low.contains("winter") or low.contains("đông") or low.contains("dong") or low.contains("冬"):
		return "season_winter"
	const SEASON_IDS := ["season_spring", "season_summer", "season_autumn", "season_winter"]
	return SEASON_IDS[posmod(season_idx, 4)]


static func _try_entity_art(ev: Dictionary, data: Dictionary) -> Dictionary:
	var p_raw: Variant = ev.get("portrait", data.get("portrait", null))
	if p_raw is Dictionary and not (p_raw as Dictionary).is_empty():
		var ptex: Texture2D = PortraitPicker.texture_for(p_raw as Dictionary)
		if ptex != null:
			return {"tex": ptex, "cover": true, "top_crop": true}
	var pchips: Variant = ev.get("person_chips", [])
	if pchips is Array and not (pchips as Array).is_empty() and (pchips as Array)[0] is Dictionary:
		var p0: Dictionary = (pchips as Array)[0] as Dictionary
		var cp_raw: Variant = p0.get("portrait", null)
		if cp_raw is Dictionary and not (cp_raw as Dictionary).is_empty():
			var cptex: Texture2D = PortraitPicker.texture_for(cp_raw as Dictionary)
			if cptex != null:
				return {"tex": cptex, "cover": true, "top_crop": true}
		var ckey0: String = str(p0.get("cast_key", "")).strip_edges()
		if ckey0 != "":
			var cktex0: Texture2D = PortraitPicker.texture_for({"cast": ckey0})
			if cktex0 != null:
				return {"tex": cktex0, "cover": true, "top_crop": true}
	var cast_k: String = str(data.get("cast_key", ev.get("cast_key", ""))).strip_edges()
	if cast_k != "":
		var cktex: Texture2D = PortraitPicker.texture_for({"cast": cast_k})
		if cktex != null:
			return {"tex": cktex, "cover": true, "top_crop": true}
	var cont_v: Variant = ev.get("continent_id", data.get("continent_id", -1))
	if cont_v is int or cont_v is float:
		var cid_i: int = int(cont_v)
		if cid_i >= 0:
			var vtex: Texture2D = PortraitPicker.place_painting(cid_i)
			if vtex != null:
				return {"tex": vtex, "cover": true, "top_crop": false}
	var plchips: Variant = ev.get("place_chips", [])
	if plchips is Array and not (plchips as Array).is_empty() and (plchips as Array)[0] is Dictionary:
		var pl0: Dictionary = (plchips as Array)[0] as Dictionary
		var pl_cid_v: Variant = pl0.get("continent_id", -1)
		if pl_cid_v is int or pl_cid_v is float:
			var pl_cid: int = int(pl_cid_v)
			if pl_cid >= 0:
				var pvtex: Texture2D = PortraitPicker.place_painting(pl_cid)
				if pvtex != null:
					return {"tex": pvtex, "cover": true, "top_crop": false}
	return {}


static func _resolve_chronicle_art(ev: Dictionary, tier_raw: String) -> Dictionary:
	var data: Dictionary = Dictionary(ev.get("data", {}))
	var entity_art: Dictionary = _try_entity_art(ev, data)
	if not entity_art.is_empty():
		return entity_art
	var tier_l: String = tier_raw.strip_edges().to_lower()
	var orn_id: String = "seal_vermilion" if tier_l in ["legend", "myth"] else "seal_jade"
	var t: Texture2D = _resolve_painted_tex(orn_id)
	if t == null:
		t = _resolve_painted_tex("win_codex")
	return {"tex": t, "cover": false, "top_crop": false}


static func _resolve_news_art(
	ev: Dictionary, cat_id: String, is_major: bool, text: String, narration: String
) -> Dictionary:
	var data: Dictionary = Dictionary(ev.get("data", {}))
	var entity_art: Dictionary = _try_entity_art(ev, data)
	if not entity_art.is_empty():
		return entity_art
	var ev_type: String = str(ev.get("type", "")).to_lower()
	var gp_id: String = str(ev.get("gp_id", data.get("gp_id", ""))).strip_edges()
	if gp_id != "" or ev_type.contains("great_project") or ev_type.contains("monument"):
		var gp_kind: String = str(data.get("kind", "")).strip_edges()
		var gp_tex: Texture2D = _resolve_painted_tex("building:" + gp_kind) if gp_kind != "" else null
		if gp_tex == null:
			gp_tex = _resolve_painted_tex("building:warding_wall")
		return {"tex": gp_tex, "cover": false, "top_crop": false}
	var icon_id: String = _news_category_icon_id(ev, cat_id, is_major, text, narration)
	var tex: Texture2D = _resolve_painted_tex(icon_id)
	if tex == null:
		tex = _resolve_painted_tex("win_news")
	return {"tex": tex, "cover": false, "top_crop": false}


static func _news_category_icon_id(
	ev: Dictionary, cat_id: String, is_major: bool, text: String, narration: String
) -> String:
	var data: Dictionary = Dictionary(ev.get("data", {}))
	var ev_type: String = str(ev.get("type", "")).to_lower()
	var cat_s: String = str(ev.get("category", data.get("category", data.get("kind", "")))).to_lower()
	var blob: String = TextNorm.fold(ev_type + " " + cat_s + " " + text + " " + narration)
	var raw_zh: String = text + " " + narration
	if (
		blob.contains("duel") or blob.contains("combat") or blob.contains("fight") or blob.contains("war")
		or blob.contains("giao dau") or blob.contains("chien") or blob.contains("tu vong")
		or blob.contains("slain") or blob.contains("ambush") or blob.contains("spared") or blob.contains("tha mang")
		or raw_zh.contains("决斗") or raw_zh.contains("交手") or raw_zh.contains("战斗") or raw_zh.contains("切磋")
		or raw_zh.contains("开战") or raw_zh.contains("大战") or raw_zh.contains("伏击") or raw_zh.contains("阵亡")
		or raw_zh.contains("身陨") or raw_zh.contains("陨落") or raw_zh.contains("斩杀") or raw_zh.contains("饶命")
	):
		return "badge_combat_jian"
	if (
		blob.contains("breakthrough") or blob.contains("dot pha") or blob.contains("tribulation")
		or blob.contains("thien kiep") or blob.contains("dao ") or blob.contains("dao do")
		or raw_zh.contains("突破") or raw_zh.contains("天劫") or raw_zh.contains("渡劫") or raw_zh.contains("悟道")
	):
		var realm_ic: String = UiSymbols.realm_id_from_text(text)
		return realm_ic if realm_ic != "" else "win_dao_do"
	if (
		blob.contains("market") or blob.contains("trade") or blob.contains("price") or blob.contains("auction")
		or blob.contains("gia ") or blob.contains("thuong") or blob.contains("duoc lieu")
		or blob.contains("linh thao") or blob.contains("dau gia") or blob.contains("mua ban")
		or raw_zh.contains("坊市") or raw_zh.contains("商市") or raw_zh.contains("交易") or raw_zh.contains("市价")
		or raw_zh.contains("拍卖") or raw_zh.contains("灵草") or raw_zh.contains("灵药") or raw_zh.contains("丹药")
		or raw_zh.contains("买卖") or raw_zh.contains("物价") or raw_zh.contains("奇宝")
	):
		if blob.contains("duoc lieu") or blob.contains("linh thao") or blob.contains("herb") or raw_zh.contains("灵草"):
			return "good:herb1"
		return "win_economy"
	if (
		blob.contains("achievement") or blob.contains("thanh tuu") or blob.contains("crowned")
		or blob.contains("triumph") or blob.contains("renown") or blob.contains("danh vong")
		or raw_zh.contains("成就") or raw_zh.contains("威名")
	):
		return "achievement_earned"
	if (
		cat_s == FILTER_SECTS or cat_id == FILTER_SECTS
		or blob.contains("sect") or blob.contains("tong mon") or blob.contains("phai")
		or blob.contains("truong lao") or blob.contains("mon chu") or blob.contains("de tu")
		or raw_zh.contains("宗门") or raw_zh.contains("门派") or raw_zh.contains("长老") or raw_zh.contains("掌门")
		or raw_zh.contains("宗主") or raw_zh.contains("弟子") or raw_zh.contains("大宗") or raw_zh.contains("世家")
	):
		return "win_sect"
	if (
		ev_type.contains("territory") or blob.contains("conquest") or blob.contains("province")
		or blob.contains("region") or blob.contains("chiem") or raw_zh.contains("攻占") or raw_zh.contains("领地")
	):
		return "win_places"
	if cat_id == FILTER_CAST:
		return "badge_star_dao"
	if is_major:
		return "seal_vermilion"
	if cat_id == FILTER_PERSONAL:
		return "win_character"
	return "win_news"


static func _decorate_news_line(raw: String, font_size: int) -> String:
	if raw == "":
		return ""
	if raw.contains("{good:") or raw.contains("{bad:") or raw.contains("{gold:") or raw.contains("{b:"):
		return UiSymbols.expand(raw, font_size, true)
	if _re_delta == null:
		_re_delta = RegEx.new()
		_re_delta.compile(
			"(?<![A-Za-z0-9])(\\+\\d+(?:[.,]\\d+)?%?|[-−]\\d+(?:[.,]\\d+)?%?|▲\\s*\\d*(?:[.,]\\d+)?%?|▼\\s*\\d*(?:[.,]\\d+)?%?|×\\d+(?:[.,]\\d+)?)"
		)
	var escaped: String = UiSymbols.escape_bbcode(raw)
	var g_hex: String = UiSymbols.good_hex(true)
	var b_hex: String = UiSymbols.bad_hex(true)
	var out: String = ""
	var cursor: int = 0
	for m in _re_delta.search_all(escaped):
		var start_i: int = m.get_start()
		var end_i: int = m.get_end()
		out += escaped.substr(cursor, start_i - cursor)
		var tok: String = m.get_string(1)
		var col_hex: String = ""
		if tok.begins_with("+") or tok.begins_with("▲"):
			col_hex = g_hex
		elif tok.begins_with("-") or tok.begins_with("−") or tok.begins_with("▼"):
			col_hex = b_hex
		elif tok.begins_with("×"):
			var num_str: String = tok.substr(1).replace(",", ".")
			if num_str.is_valid_float():
				var fv: float = float(num_str)
				if fv > 1.0:
					col_hex = g_hex
				elif fv < 1.0:
					col_hex = b_hex
		out += ("[color=%s]%s[/color]" % [col_hex, tok]) if col_hex != "" else tok
		cursor = end_i
	out += escaped.substr(cursor)
	var folded: String = TextNorm.fold(raw)
	var domain_ic: String = ""
	var r_id: String = UiSymbols.realm_id_from_text(raw)
	if r_id != "":
		domain_ic = r_id
	elif folded.contains("linh thao") or folded.contains("duoc lieu") or folded.contains("herb"):
		domain_ic = "good:herb1"
	elif folded.contains("gia ") or folded.contains("price") or folded.contains("thi truong") or folded.contains("market"):
		domain_ic = "win_economy"
	elif folded.contains("tong mon") or folded.contains("sect") or folded.contains("truong lao"):
		domain_ic = "win_sect"
	if domain_ic != "":
		var bb_ic: String = UiSymbols.bb(domain_ic, UiSymbols.icon_px(font_size))
		if bb_ic != "":
			return "%s %s" % [bb_ic, out]
	return out


## Defensive filter: never show hidden/secret chronicle records even if passed in a malformed view.
static func _filter_visible(items: Array) -> Array:
	var out: Array = []
	for raw in items:
		if not (raw is Dictionary):
			continue
		var ev: Dictionary = raw as Dictionary
		var data: Dictionary = Dictionary(ev.get("data", {}))
		if str(ev.get("type", "")) == "hidden" or bool(data.get("secret", false)):
			continue
		out.append(ev)
	return out


func _season_name(season_idx: int) -> String:
	return _loc().fmt.season_name(season_idx)


func _update_search_count(q_fold: String, news_hits: int, annals_hits: int) -> void:
	if q_fold == "":
		_count.text = ""
		_count.visible = false
		return
	var total_hits: int = (
		annals_hits if _filter == FILTER_CHRONICLES
		else (news_hits + annals_hits if _filter == FILTER_ALL else news_hits)
	)
	_count.text = _t("ui.news.ket_qua_khop", {"p0": total_hits})
	_count.visible = true


func _apply_search_filter(text: String) -> void:
	var q: String = TextNorm.fold(text.strip_edges())
	var hit: int = 0
	for r in _rows:
		var ctrl: Control = r[0] as Control
		var m: bool = q == "" or str(r[1]).contains(q)
		ctrl.visible = m
		hit += 1 if m else 0
	for grp in _group_headers:
		var hdr: Control = grp[0] as Control
		var cards: Array = grp[1] as Array
		var any_vis: bool = false
		for c in cards:
			if c is Control and (c as Control).visible:
				any_vis = true
				break
		if is_instance_valid(hdr):
			hdr.visible = any_vis
	_count.text = "" if q == "" else _t("ui.news.ket_qua_khop", {"p0": hit})
	_count.visible = _count.text != ""


func _on_search(text: String) -> void:
	if view.is_empty():
		_apply_search_filter(text)
		return
	var had_focus: bool = _search.has_focus()
	var caret: int = _search.caret_column
	if is_instance_valid(_search) and _search.text != text:
		_search.text = text
	_page = 0
	_detach_keepers()
	super.show_view(view, "", locked)
	if is_instance_valid(_search):
		if had_focus and _search.is_inside_tree():
			_search.grab_focus()
			_search.caret_column = clampi(caret, 0, text.length())


func _unhandled_input(event: InputEvent) -> void:
	if (
		is_visible_in_tree()
		and event is InputEventKey
		and event.is_pressed()
		and (event as InputEventKey).ctrl_pressed
		and (event as InputEventKey).physical_keycode == KEY_F
		and _search.is_inside_tree()
	):
		_search.grab_focus()
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c in [_search, _count]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()
