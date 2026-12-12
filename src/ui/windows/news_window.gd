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

const FILTER_ALL := "all"
const FILTER_WORLD := "world"
const FILTER_SECTS := "sects"
const FILTER_CAST := "cast"
const FILTER_PERSONAL := "personal"
const FILTER_CHRONICLES := "chronicles"
const FILTER_NEWS := "news"  # Backward-compatible alias for all non-chronicle news
const FILTER_ORDER := [
	FILTER_ALL, FILTER_WORLD, FILTER_SECTS, FILTER_CAST, FILTER_PERSONAL, FILTER_CHRONICLES
]
const CATEGORY_FILTERS := [FILTER_WORLD, FILTER_SECTS, FILTER_CAST, FILTER_PERSONAL]
const DEFAULT_PAGE_SIZE := 20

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
var _unread_ids: Dictionary = {}  # event_id -> true (highlighted with NEW badge during current view)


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
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	super.reset_session()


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
	var valid: bool = (filter_id in FILTER_ORDER) or filter_id == FILTER_NEWS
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
	if section in FILTER_ORDER or section == FILTER_NEWS:
		if _filter != section:
			_page = 0
		_filter = section
	elif str(v.get("active_filter", "")) in FILTER_ORDER or str(v.get("active_filter", "")) == FILTER_NEWS:
		_filter = str(v.get("active_filter", ""))
	if v.has("unread_ids") and v.get("unread_ids") is Dictionary:
		_unread_ids = Dictionary(v.get("unread_ids", {})).duplicate(true)
	super.show_view(v, "", is_locked)


func _build() -> void:
	var v: Dictionary = view
	_rows.clear()
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var all_news: Array = _filter_visible(Array(v.get("news", [])))
	var annals_list: Array = _filter_visible(Array(v.get("annals_uncovered", [])))
	var cat_counts: Dictionary = _count_categories(all_news)
	var filtered_news: Array = _filter_news_by_tab(all_news, _filter)
	var q_fold: String = TextNorm.fold(_search.text.strip_edges()) if is_instance_valid(_search) else ""
	var search_news: Array = _filter_items_by_query(filtered_news, q_fold) if q_fold != "" else filtered_news
	var search_annals: Array = _filter_items_by_query(annals_list, q_fold) if q_fold != "" else annals_list

	var eff_ps: int = maxi(1, int(v.get("page_size", page_size)))
	_total_pages = maxi(1, int(ceili(float(search_news.size()) / float(eff_ps))))
	_page = clampi(_page, 0, _total_pages - 1)
	var start_i: int = _page * eff_ps
	var end_i: int = mini(search_news.size(), start_i + eff_ps)
	var page_news: Array = search_news.slice(start_i, end_i)

	_build_header(all_news.size(), annals_list.size(), cat_counts)
	var ground: VBoxContainer = Illustrated.ground(body)
	if _filter in [FILTER_ALL, FILTER_CHRONICLES]:
		_build_chronicles_section(ground, search_annals)
	if _filter != FILTER_CHRONICLES:
		_build_news_section(ground, page_news, search_news.size())

	_build_footer(search_news.size())
	_update_search_count(q_fold, search_news.size(), search_annals.size())
	cards_rebuilt.emit()


func _build_header(news_n: int, annals_n: int, cat_counts: Dictionary) -> void:
	var sum_row := _UI.hbox(header, 6, "NewsSummaryRow", true)
	var sum_tex: Texture2D = UiSymbols.tex("win_news")
	if sum_tex != null:
		var sum_ic: TextureRect = _UI.tex_rect(
			sum_row, sum_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "NewsSummaryIcon"
		)
		sum_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sum_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sum_txt: String = _t(
		"ui.news.tin_giang_ho_bi_su_a_khai_mo_kiep_nay", {"p0": news_n, "p1": annals_n}
	)
	var summary := _UI.wlbl(sum_row, sum_txt, 0, null, &"RowLabel", "NewsSummary", true)
	TooltipLayer.set_tip(
		summary,
		{
			"title": _t("ui.news.tin_giang_ho_bi_su"),
			"summary": _t("ui.news.ghi_nhan_bien_co_cua_nhan_vat_a_quen_biet_su")
		}
	)
	var tabs := _UI.hflow(null, 6, 4, "NewsFilterTabs")
	for fid in FILTER_ORDER:
		var b := _UI.btn(null, "", Callable(), "Filter_" + fid)
		var active: bool = fid == _filter or (_filter == FILTER_NEWS and fid == FILTER_ALL)
		b.theme_type_variation = &"CommitButton" if active else &"TextButton"
		match fid:
			FILTER_ALL:
				b.text = _t("ui.news.tat_ca", {"p0": news_n + annals_n})
			FILTER_WORLD:
				b.text = _t("ui.news.cat_world", {"p0": int(cat_counts.get(FILTER_WORLD, 0))})
			FILTER_SECTS:
				b.text = _t("ui.news.cat_sects", {"p0": int(cat_counts.get(FILTER_SECTS, 0))})
			FILTER_CAST:
				b.text = _t("ui.news.cat_cast", {"p0": int(cat_counts.get(FILTER_CAST, 0))})
			FILTER_PERSONAL:
				b.text = _t("ui.news.cat_personal", {"p0": int(cat_counts.get(FILTER_PERSONAL, 0))})
			FILTER_CHRONICLES:
				b.text = _t("ui.news.bi_su_a_khai_mo", {"p0": annals_n})
		_set_btn_icon(b, _filter_icon_id(fid), 15)
		TooltipLayer.set_tip(b, b.text)
		b.pressed.connect(func(): select_filter(fid))
		tabs.add_child(b)
	header.add_child(tabs)
	_search.placeholder_text = _t("ui.news.tim_kiem_tin_tuc_hoac_bi_su_ctrl_f")
	_search.accessibility_name = _t("ui.news.search_news_and_uncovered_chronicles")
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	header.add_child(_search)
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	header.add_child(_count)


func _build_footer(total_news_in_tab: int) -> void:
	if _filter != FILTER_CHRONICLES and _total_pages > 1:
		var pager := _UI.hbox(bar, 6, "NewsPaginationBar", false)
		pager.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var prev_btn := _UI.btn(
			pager,
			_t("ui.news.page_prev"),
			func(): select_page(_page - 1),
			"NewsPrevPageBtn",
			&"TextButton",
			Vector2(74, 28)
		)
		prev_btn.disabled = _page <= 0
		TooltipLayer.set_tip(prev_btn, prev_btn.text)
		var page_lbl := _UI.lbl(
			pager,
			_t("ui.news.page_indicator", {"p0": _page + 1, "p1": _total_pages, "p2": total_news_in_tab}),
			12,
			Illustrated.GILT,
			false,
			&"RowLabel",
			"NewsPageLabel"
		)
		page_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var next_btn := _UI.btn(
			pager,
			_t("ui.news.page_next"),
			func(): select_page(_page + 1),
			"NewsNextPageBtn",
			&"TextButton",
			Vector2(74, 28)
		)
		next_btn.disabled = _page >= _total_pages - 1
		TooltipLayer.set_tip(next_btn, next_btn.text)
	var foot_txt: String = _t("ui.news.tin_giang_ho_n_chi_hien_thi_tin_nguoi_quen_s")
	_UI.wlbl(bar, foot_txt, 0, null, &"RowLabel", "", true)


func _build_chronicles_section(parent: Control, annals_list: Array) -> void:
	var chron_hdr: String = _t("ui.news.bi_su_a_khai_mo", {"p0": annals_list.size()})
	var box: VBoxContainer = section_in(
		parent,
		"uncovered_chronicles",
		chron_hdr,
		true,
		"sym_chronicle"
	)
	box.get_parent().name = "ChroniclesSection"
	if annals_list.is_empty():
		var empty_l := line(_t("ui.news.chua_giai_mat_thien_bi_su_nao_trong_kiep_nay"), box)
		empty_l.name = "EmptyChronicles"
		return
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
		var card := _UI.panel(
			null, Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 10.0, 3), "Chronicle_" + cid, true
		)
		card.focus_mode = Control.FOCUS_ALL
		var outer := _UI.hbox(card, 10, "", true)
		outer.add_child(_make_seal_emblem("sym_chronicle", true))
		var col := _UI.vbox(outer, 4, "CardBodyCol", true)
		var top := _UI.hbox(col, 8, "", true)
		_UI.icon_pill(
			top, "sym_chronicle", tier_tag, Color("#24150E"), Illustrated.BRASS, Illustrated.BONE, 12, 14, "ChronicleIdTag"
		)
		_UI.wlbl(top, display_title, 0, null, &"HeadingLabel", "", true)
		var status_txt: String = _t("ui.news.bi_su_a_giai_mat")
		_UI.icon_pill(
			top,
			"status_star",
			status_txt,
			Color("#2E1D13"),
			Illustrated.BRASS_DIM,
			Illustrated.BONE,
			12,
			13,
			"ChronicleStatusTag"
		)
		var meta_row := _UI.hbox(col, 6, "", true)
		var s_tex: Texture2D = UiSymbols.tex(_season_icon_id(season_n, season_txt))
		if s_tex != null:
			var s_ic: TextureRect = _UI.tex_rect(
				meta_row, s_tex, Vector2(22, 22), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SeasonIcon"
			)
			s_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			s_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var meta_txt: String = _t("ui.news.nam", {"p0": year_n, "p1": season_txt})
		var meta_lbl := _UI.wlbl(meta_row, meta_txt, 0, Illustrated.GILT, &"RowLabel", "", true)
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
		TooltipLayer.set_tip(
			card,
			{
				"title": display_title,
				"fact": _t("ui.news.bi_su_a_giai_mat_nam", {"p0": year_n}),
				"summary": text
			}
		)
		box.add_child(card)
		_rows.append([card, TextNorm.fold(cid + " " + display_title + " " + text)])


func _build_news_section(parent: Control, page_news: Array, total_in_tab: int) -> void:
	var news_hdr: String = _news_section_header(total_in_tab)
	var box: VBoxContainer = section_in(parent, "world_news", news_hdr, true, "win_news")
	box.get_parent().name = "WorldNewsSection"
	if page_news.is_empty():
		var empty_key: String = (
			"ui.news.chua_co_tin_tuc_moi_tu_nguoi_quen_hoac_su_ki"
			if _filter in [FILTER_ALL, FILTER_NEWS]
			else "ui.news.empty_category"
		)
		var empty_l := line(_t(empty_key), box)
		empty_l.name = "EmptyNews"
		return
	for i in page_news.size():
		var ev: Dictionary = page_news[i] as Dictionary
		var data: Dictionary = Dictionary(ev.get("data", {}))
		var eid: String = str(ev.get("id", "news_%d" % i))
		var text: String = _loc().render_chronicle(ev)
		var year_n: int = int(ev.get("year", 0))
		var season_n: int = int(ev.get("season", 0))
		var season_txt: String = _season_name(season_n)
		var is_major: bool = bool(data.get("newsworthy", false))
		var narration: String = str(data.get("narration", "")).strip_edges()
		var cat_id: String = _event_category(ev)
		var cat_icon: String = _news_category_icon_id(ev, is_major, text, narration)
		var is_unread: bool = eid != "" and _unread_ids.has(eid)
		var card := _UI.panel(null, null, "News_" + eid, true)
		_UI.ctl(
			card,
			{
				"fm": Control.FOCUS_ALL,
				"sb":
				Illustrated.box(
					Illustrated.PAPER if is_major else Illustrated.PAPER_TILE,
					Illustrated.BRASS if is_major else Illustrated.BRASS_DIM,
					2 if is_major else 1,
					8.0,
					3
				)
			}
		)
		var outer := _UI.hbox(card, 10, "", true)
		outer.add_child(_make_seal_emblem(cat_icon, is_major))
		var col := _UI.vbox(outer, 3, "CardBodyCol", true)
		var top := _UI.hbox(col, 6, "", true)
		var s_tex: Texture2D = UiSymbols.tex(_season_icon_id(season_n, season_txt))
		if s_tex != null:
			var s_ic: TextureRect = _UI.tex_rect(
				top, s_tex, Vector2(22, 22), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SeasonIcon"
			)
			s_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			s_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var date_txt: String = _t("ui.news.nam", {"p0": year_n, "p1": season_txt})
		var date_lbl := _UI.wlbl(top, date_txt, 0, Illustrated.GILT, &"RowLabel", "", true)
		date_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if is_unread:
			_UI.icon_pill(
				top,
				"status_star",
				_t("ui.news.unread_pill"),
				Color("#6E1E16"),
				Illustrated.BRASS,
				Illustrated.BONE,
				11,
				12,
				"NewsUnreadPill"
			)
		var tag_txt: String = _t("ui.news.tag_newsworthy" if is_major else "ui.news.tin_nguoi_quen")
		_UI.icon_pill(
			top,
			"status_star" if is_major else "bubble_people",
			tag_txt,
			Color("#3A1D16") if is_major else Color("#D4C39C"),
			Illustrated.BRASS if is_major else Illustrated.SEPIA,
			Illustrated.BONE if is_major else Illustrated.INK,
			12,
			13,
			"NewsTagPill"
		)
		var cat_label: String = _category_tag_label(cat_id)
		_UI.icon_pill(
			top,
			_filter_icon_id(cat_id),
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
				col, _decorate_news_line(narration, 13), 13, Color(Illustrated.INK, 0.80), true, "NewsConsequence", true
			)
			nar_r.theme_type_variation = &"PaperRichText"
		_attach_entity_chips(col, ev)
		TooltipLayer.set_tip(card, {"title": date_txt, "fact": tag_txt, "summary": text})
		box.add_child(card)
		_rows.append([card, TextNorm.fold(text + " " + narration + " " + tag_txt + " " + cat_label)])


func _attach_entity_chips(col: VBoxContainer, ev: Dictionary) -> void:
	var p_chips: Array = _resolve_chips(ev, "person_chips", "person_ids")
	var pl_chips: Array = _resolve_chips(ev, "place_chips", "place_ids")
	if p_chips.is_empty() and pl_chips.is_empty():
		return
	var row := _UI.hflow(col, 6, 4, "NewsEntityChips")
	for raw_p in p_chips:
		var pd: Dictionary = raw_p as Dictionary
		var pid: String = str(pd.get("id", "")).strip_edges()
		var pname: String = str(pd.get("name", pid)).strip_edges()
		if pid == "":
			continue
		var pb := _UI.btn(row, pname, Callable(), "PersonChip_" + pid, &"TextButton", Vector2(0, 24))
		_set_btn_icon(pb, "bubble_people", 13)
		TooltipLayer.set_tip(pb, _t("ui.news.open_person_tip", {"p0": pname}))
		pb.pressed.connect(func(): open_requested.emit("person", pid, ""))
	for raw_pl in pl_chips:
		var pld: Dictionary = raw_pl as Dictionary
		var plid: String = str(pld.get("id", "")).strip_edges()
		var plname: String = str(pld.get("name", plid)).strip_edges()
		if plid == "":
			continue
		var plb := _UI.btn(row, plname, Callable(), "PlaceChip_" + plid, &"TextButton", Vector2(0, 24))
		_set_btn_icon(plb, "win_places", 13)
		TooltipLayer.set_tip(plb, _t("ui.news.open_place_tip", {"p0": plname}))
		plb.pressed.connect(func(): open_requested.emit("place", plid, ""))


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
	}
	for raw in items:
		if raw is Dictionary:
			var c: String = _event_category(raw as Dictionary)
			counts[c] = int(counts.get(c, 0)) + 1
	return counts


static func _filter_news_by_tab(items: Array, tab: String) -> Array:
	if tab in [FILTER_ALL, FILTER_NEWS]:
		return items
	if tab == FILTER_CHRONICLES:
		return []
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
			"%s %s %s %s %s" % [
				str(data.get("id", ev.get("id", ""))),
				str(data.get("title", data.get("name", ""))),
				_loc().render_chronicle(ev),
				str(ev.get("text", "")),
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


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15) -> void:
	if sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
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
			return "status_star"
		FILTER_PERSONAL:
			return "bubble_people"
		FILTER_CHRONICLES:
			return "sym_chronicle"
	return "win_news"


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


static func _news_category_icon_id(ev: Dictionary, is_major: bool, text: String, narration: String) -> String:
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
		return "status_combat"
	if (
		blob.contains("market") or blob.contains("trade") or blob.contains("price") or blob.contains("auction")
		or blob.contains("gia ") or blob.contains("thuong") or blob.contains("duoc lieu")
		or blob.contains("linh thao") or blob.contains("dau gia") or blob.contains("mua ban")
		or raw_zh.contains("坊市") or raw_zh.contains("商市") or raw_zh.contains("交易") or raw_zh.contains("市价")
		or raw_zh.contains("拍卖") or raw_zh.contains("灵草") or raw_zh.contains("灵药") or raw_zh.contains("丹药")
		or raw_zh.contains("买卖") or raw_zh.contains("物价") or raw_zh.contains("奇宝")
	):
		return "bubble_market"
	if (
		cat_s == FILTER_SECTS
		or blob.contains("sect") or blob.contains("tong mon") or blob.contains("phai")
		or blob.contains("truong lao") or blob.contains("mon chu") or blob.contains("de tu")
		or raw_zh.contains("宗门") or raw_zh.contains("门派") or raw_zh.contains("长老") or raw_zh.contains("掌门")
		or raw_zh.contains("宗主") or raw_zh.contains("弟子") or raw_zh.contains("大宗") or raw_zh.contains("世家")
	):
		return "win_sect"
	if is_major:
		return "status_star"
	return "bubble_people"


static func _make_seal_emblem(sym_id: String, is_highlight: bool = false) -> PanelContainer:
	var bg: Color = Color("#341714") if is_highlight else Color("#24150E")
	var border: Color = Illustrated.BRASS if is_highlight else Illustrated.BRASS_DIM
	var seal := _UI.panel(null, _UI.sb(bg, border, 2, 14, 4.0, 4.0), "CategorySeal")
	seal.custom_minimum_size = Vector2(28, 28)
	seal.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		var ic: TextureRect = _UI.tex_rect(
			seal, t, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SealIcon"
		)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return seal


static func _decorate_news_line(raw: String, font_size: int) -> String:
	var dec: String = UiSymbols.auto_decorate_line(raw, font_size, true)
	if dec.begins_with("[img "):
		return dec
	var folded: String = TextNorm.fold(raw)
	var extra_sym: String = ""
	var r_id: String = UiSymbols.realm_id_from_text(raw)
	if r_id != "":
		extra_sym = r_id
	elif folded.contains("linh thao") or folded.contains("duoc lieu") or folded.contains("herb"):
		extra_sym = "sym_herb"
	elif folded.contains("gia ") or folded.contains("price") or folded.contains("thi truong") or folded.contains("market"):
		extra_sym = "bubble_market"
	elif folded.contains("tong mon") or folded.contains("sect") or folded.contains("truong lao"):
		extra_sym = "win_sect"
	if extra_sym != "":
		var bb_ic: String = UiSymbols.bb(extra_sym, UiSymbols.icon_px(font_size))
		if bb_ic != "":
			return "%s %s" % [bb_ic, dec]
	return dec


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
