class_name NewsWindow
extends GameWindow
## The World News & Uncovered Chronicles window (Event Engine #23 Rule 20 AC-EV-36 + World Gen AC-WG-56;
## Z6 hotkey N). Built strictly from read-only [method GameQuery.event_news] dictionaries (ADR-0006):
## never reads or mutates [GameSession], and strictly never displays still-hidden secret chronicles.

## Emitted when the player changes the filter tab ("all", "news", "chronicles").

signal filter_selected(filter_id: String)

const FILTER_ALL := "all"
const FILTER_NEWS := "news"
const FILTER_CHRONICLES := "chronicles"
const FILTER_ORDER := [FILTER_ALL, FILTER_NEWS, FILTER_CHRONICLES]

## Optional `ui_windows.json` config.
var cfg: Dictionary = {}

var _filter: String = FILTER_ALL
var _search := LineEdit.new()
var _count := Label.new()
var _rows: Array = []  # [[Control, folded_text]]


## Window kind identifier for WindowHost routing (`"news"`).
func kind() -> String:
	return "news"


func _is_en() -> bool:
	var l: Loc = _loc()
	return l != null and l.active_locale().strip_edges().to_lower().begins_with("en")


## Localized title for the News & Chronicles window.
func window_title(_v: Dictionary) -> String:
	return "News & Chronicles" if _is_en() else "Tin Giang Hồ & Bí Sử"


## Returns the search bar when mounted and visible, or falls back to the base focus target.
func first_focus() -> Control:
	if _search.is_inside_tree() and _search.visible:
		return _search
	return super.first_focus()


func _detach_keepers() -> void:
	for c in [_search, _count]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


## Refreshes localized search chrome, filter tabs, and news rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if is_instance_valid(_search):
		_search.placeholder_text = (
			"Search news or chronicles... (Ctrl+F)" if _is_en() else _t("ui.news.tim_kiem_tin_tuc_hoac_bi_su_ctrl_f")
		)
		_search.accessibility_name = _t("ui.news.search_news_and_uncovered_chronicles")
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		var keep_q: String = _search.text if is_instance_valid(_search) else ""
		_detach_keepers()
		super.show_view(view, "", locked)
		if is_instance_valid(_search):
			_search.text = keep_q
			_on_search(keep_q)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Resets chronicle filter, cached rows, and search query when switching sessions.
func reset_session() -> void:
	_filter = FILTER_ALL
	_rows.clear()
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	super.reset_session()


## The active filter ("all", "news", "chronicles").
func active_filter() -> String:
	return _filter


## Switches filter to [param filter_id] and rebuilds in place.
func select_filter(filter_id: String) -> void:
	if not (filter_id in FILTER_ORDER) or filter_id == _filter:
		return
	_filter = filter_id
	filter_selected.emit(filter_id)
	if not view.is_empty():
		var saved: String = _search.text
		show_view(view, "", locked)
		_search.text = saved
		_on_search(saved)


## Renders the news chronicle from [param v] with optional category filter [param section].
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	_detach_keepers()
	if section in FILTER_ORDER:
		_filter = section
	elif str(v.get("active_filter", "")) in FILTER_ORDER:
		_filter = str(v.get("active_filter", ""))
	super.show_view(v, "", is_locked)


func _build() -> void:
	var v: Dictionary = view
	_rows.clear()
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var news_list: Array = _filter_visible(Array(v.get("news", [])))
	var annals_list: Array = _filter_visible(Array(v.get("annals_uncovered", [])))
	_build_header(news_list.size(), annals_list.size())
	var ground: VBoxContainer = Illustrated.ground(body)
	if _filter in [FILTER_ALL, FILTER_CHRONICLES]:
		_build_chronicles_section(ground, annals_list)
	if _filter in [FILTER_ALL, FILTER_NEWS]:
		_build_news_section(ground, news_list)
	var foot_txt: String = (
		"World News (N) · Acquaintance news, major world events, and uncovered chronicles"
		if _is_en()
		else _t("ui.news.tin_giang_ho_n_chi_hien_thi_tin_nguoi_quen_s")
	)
	_UI.wlbl(bar, foot_txt, 0, null, &"RowLabel", "", true)
	_on_search(_search.text)


func _build_header(news_n: int, annals_n: int) -> void:
	var en: bool = _is_en()
	var sum_row := _UI.hbox(header, 6, "NewsSummaryRow", true)
	var sum_tex: Texture2D = UiSymbols.tex("win_news")
	if sum_tex != null:
		var sum_ic: TextureRect = _UI.tex_rect(
			sum_row, sum_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "NewsSummaryIcon"
		)
		sum_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sum_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sum_txt: String = (
		("World News: %d · Uncovered Chronicles: %d" % [news_n, annals_n])
		if en
		else _t("ui.news.tin_giang_ho_bi_su_a_khai_mo_kiep_nay", {"p0": news_n, "p1": annals_n})
	)
	var summary := _UI.wlbl(
		sum_row,
		sum_txt,
		0,
		null,
		&"RowLabel",
		"NewsSummary",
		true
	)
	TooltipLayer.set_tip(
		summary,
		{
			"title": "News & Chronicles" if en else _t("ui.news.tin_giang_ho_bi_su"),
			"summary": _t("ui.news.ghi_nhan_bien_co_cua_nhan_vat_a_quen_biet_su")
		}
	)
	var tabs := _UI.hflow(null, 6, 4, "NewsFilterTabs")
	for fid in FILTER_ORDER:
		var b := _UI.btn(null, "", Callable(), "Filter_" + fid)
		var active: bool = fid == _filter
		b.theme_type_variation = &"CommitButton" if active else &"TextButton"
		match fid:
			FILTER_ALL:
				b.text = ("All (%d)" % (news_n + annals_n)) if en else _t("ui.news.tat_ca", {"p0": news_n + annals_n})
			FILTER_NEWS:
				b.text = ("World News (%d)" % news_n) if en else _t("ui.news.tin_giang_ho", {"p0": news_n})
			FILTER_CHRONICLES:
				b.text = ("Uncovered Chronicles (%d)" % annals_n) if en else _t("ui.news.bi_su_a_khai_mo", {"p0": annals_n})
		_set_btn_icon(b, _filter_icon_id(fid), 15)
		TooltipLayer.set_tip(b, b.text)
		b.pressed.connect(func(): select_filter(fid))
		tabs.add_child(b)
	header.add_child(tabs)
	_search.placeholder_text = (
		"Search news or chronicles... (Ctrl+F)" if en else _t("ui.news.tim_kiem_tin_tuc_hoac_bi_su_ctrl_f")
	)
	_search.accessibility_name = _t("ui.news.search_news_and_uncovered_chronicles")
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	header.add_child(_search)
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	header.add_child(_count)


func _build_chronicles_section(parent: Control, annals_list: Array) -> void:
	var en: bool = _is_en()
	var chron_hdr: String = (
		("Uncovered Chronicles (%d)" % annals_list.size())
		if en
		else ("Bí sử đã giải mật (%d)" % annals_list.size())
	)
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
			("Ancient Chronicle" if en else _t("ui.news.bi_su_co_ai"))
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
		var col := _UI.vbox(outer, 4, "", true)
		var top := _UI.hbox(col, 8, "", true)
		_UI.icon_pill(
			top, "sym_chronicle", tier_tag, Color("#24150E"), Illustrated.BRASS, Illustrated.BONE, 12, 14, "ChronicleIdTag"
		)
		_UI.wlbl(top, display_title, 0, null, &"HeadingLabel", "", true)
		var status_txt: String = "Uncovered" if en else "Bí sử đã giải mật"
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
		# Date only — tier badge (`Annal` / `Biên Niên`) is already shown above, so do not repeat it on line 2.
		var meta_txt: String = (
			("Year %d · %s" % [year_n, season_txt])
			if en
			else _t("ui.news.nam", {"p0": year_n, "p1": season_txt})
		)
		var meta_lbl := _UI.wlbl(
			meta_row,
			meta_txt,
			0,
			Illustrated.GILT,
			&"RowLabel",
			"",
			true
		)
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
				"fact":
				("Uncovered · Year %d" % year_n) if en else _t("ui.news.bi_su_a_giai_mat_nam", {"p0": year_n}),
				"summary": text
			}
		)
		box.add_child(card)
		_rows.append([card, TextNorm.fold(cid + " " + display_title + " " + text)])


func _build_news_section(parent: Control, news_list: Array) -> void:
	var en: bool = _is_en()
	var news_hdr: String = (
		("World News (%d)" % news_list.size()) if en else ("Tin giang hồ (%d)" % news_list.size())
	)
	var box: VBoxContainer = section_in(
		parent, "world_news", news_hdr, true, "win_news"
	)
	box.get_parent().name = "WorldNewsSection"
	if news_list.is_empty():
		var empty_l := line(_t("ui.news.chua_co_tin_tuc_moi_tu_nguoi_quen_hoac_su_ki"), box)
		empty_l.name = "EmptyNews"
		return
	for i in news_list.size():
		var ev: Dictionary = news_list[i] as Dictionary
		var data: Dictionary = Dictionary(ev.get("data", {}))
		var eid: String = str(ev.get("id", "news_%d" % i))
		var text: String = _loc().render_chronicle(ev)
		var year_n: int = int(ev.get("year", 0))
		var season_n: int = int(ev.get("season", 0))
		var season_txt: String = _season_name(season_n)
		var is_major: bool = bool(data.get("newsworthy", false))
		var narration: String = str(data.get("narration", "")).strip_edges()
		var cat_icon: String = _news_category_icon_id(ev, is_major, text, narration)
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
		var col := _UI.vbox(outer, 3, "", true)
		var top := _UI.hbox(col, 6, "", true)
		var s_tex: Texture2D = UiSymbols.tex(_season_icon_id(season_n, season_txt))
		if s_tex != null:
			var s_ic: TextureRect = _UI.tex_rect(
				top, s_tex, Vector2(22, 22), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SeasonIcon"
			)
			s_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			s_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var date_txt: String = (
			("Year %d · %s" % [year_n, season_txt])
			if en
			else _t("ui.news.nam", {"p0": year_n, "p1": season_txt})
		)
		var date_lbl := _UI.wlbl(top, date_txt, 0, Illustrated.GILT, &"RowLabel", "", true)
		date_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var tag_txt: String = (
			("Newsworthy" if is_major else "Acquaintance")
			if en
			else ("Tin chấn động" if is_major else _t("ui.news.tin_nguoi_quen"))
		)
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
		TooltipLayer.set_tip(
			card,
			{"title": date_txt, "fact": tag_txt, "summary": text}
		)
		box.add_child(card)
		_rows.append([card, TextNorm.fold(text + " " + narration + " " + tag_txt)])


func _chronicle_tier_tag(tier_raw: String) -> String:
	var l: Loc = _loc()
	var is_en: bool = l != null and l.active_locale().strip_edges().to_lower().begins_with("en")
	match tier_raw.strip_edges().to_lower():
		"annal", "annals":
			return "Annal" if is_en else "Biên Niên"
		"legend", "myth":
			return "Legend" if is_en else "Truyền Thuyết"
		"secret", "chronicle":
			return "Chronicle" if is_en else "Bí Sử"
	return "Chronicle" if is_en else "Bí Sử"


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
		FILTER_NEWS:
			return "win_places"
		FILTER_CHRONICLES:
			return "sym_chronicle"
	return "win_news"


static func _season_icon_id(season_idx: int, season_text: String = "") -> String:
	var low: String = season_text.to_lower()
	if low.contains("spring") or low.contains("xuân") or low.contains("xuan"):
		return "season_spring"
	if low.contains("summer") or low.contains("hạ") or low.contains("ha"):
		return "season_summer"
	if low.contains("autumn") or low.contains("fall") or low.contains("thu"):
		return "season_autumn"
	if low.contains("winter") or low.contains("đông") or low.contains("dong"):
		return "season_winter"
	const SEASON_IDS := ["season_spring", "season_summer", "season_autumn", "season_winter"]
	return SEASON_IDS[posmod(season_idx, 4)]


static func _news_category_icon_id(ev: Dictionary, is_major: bool, text: String, narration: String) -> String:
	var data: Dictionary = Dictionary(ev.get("data", {}))
	var ev_type: String = str(ev.get("type", "")).to_lower()
	var cat_s: String = str(data.get("category", data.get("kind", ""))).to_lower()
	var blob: String = TextNorm.fold(ev_type + " " + cat_s + " " + text + " " + narration)
	if (
		blob.contains("duel") or blob.contains("combat") or blob.contains("fight") or blob.contains("war")
		or blob.contains("giao dau") or blob.contains("chien") or blob.contains("tu vong")
		or blob.contains("slain") or blob.contains("ambush") or blob.contains("spared") or blob.contains("tha mang")
	):
		return "status_combat"
	if (
		blob.contains("market") or blob.contains("trade") or blob.contains("price") or blob.contains("auction")
		or blob.contains("gia ") or blob.contains("thuong") or blob.contains("duoc lieu")
		or blob.contains("linh thao") or blob.contains("dau gia") or blob.contains("mua ban")
	):
		return "bubble_market"
	if (
		blob.contains("sect") or blob.contains("tong mon") or blob.contains("phai")
		or blob.contains("truong lao") or blob.contains("mon chu") or blob.contains("de tu")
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


func _on_search(text: String) -> void:
	var q: String = TextNorm.fold(text.strip_edges())
	var hit: int = 0
	for r in _rows:
		var ctrl: Control = r[0] as Control
		var m: bool = q == "" or str(r[1]).contains(q)
		ctrl.visible = m
		hit += 1 if m else 0
	_count.text = "" if q == "" else _t("ui.news.ket_qua_khop", {"p0": hit})
	_count.visible = _count.text != ""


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
