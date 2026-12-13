class_name CodexWindow
extends GameWindow
## The 11-scroll ink-wash Codex (Thiên Thư) window: 10 knowledge books (design/gdd/codex-karmic-carryover.md,
## Rules 7-10, AC-CK-14, AC-CK-19) plus the synthetic 11th Achievements (Thành Tựu) scroll
## (design/gdd/achievements.md Rule 10, AC-AC-20; design/ux/codex-achievements-book.md).
## Built strictly from read-only [method GameQuery.codex_view] dictionaries (ADR-0006): never reads
## or mutates [GameSession], [CodexStore], or [AchievementStore].

## Emitted when the player switches to another Codex book.

signal book_selected(book_id: String)

const SEEN_INK_ALPHA := 0.65
const SEEN_INK := Color("#120B06")
const KNOWN_INK_ALPHA := 1.0
const DEFAULT_NAV_WIDTH := 270
const EARNED_ICON_PATH := "res://assets/icons/ui/achievement_earned.png"
const KNOWN_PILL_BG := Color("#1B4332")
const SEEN_PILL_BG := Color("#5C2A1A")
const DEFAULT_ENTRY_ICON_PX := 44.0
const FALLBACK_BOOK_ORDER := [
	"recipes",
	"variants",
	"secrets",
	"cast",
	"history",
	"techniques",
	"items",
	"beasts",
	"herbs",
	"lives",
	"achievements"
]

## Optional `ui_windows.json` config dictionary (reads `codex.seen_alpha`, `codex.known_alpha`, `codex.nav_width`).
var cfg: Dictionary = {}

var _selected_book: String = ""
var _search := LineEdit.new()
var _count := Label.new()
var _entry_rows: Array = []  # [[Control, folded_search_text]]

static var _named_beast_portraits: Dictionary = {}
static var _named_beast_portraits_loaded: bool = false
static var _raw_history_re: RegEx = null


## Window kind identifier for WindowHost routing (`"codex"`).
func kind() -> String:
	return "codex"


func _codex_root_title() -> String:
	return _t("ui.codex.root_title")


func _book_display_name(bid: String, fallback: String = "") -> String:
	match bid:
		"recipes":
			return _t("ui.codex.book.recipes")
		"variants":
			return _t("ui.codex.book.variants")
		"secrets":
			return _t("ui.codex.book.secrets")
		"cast":
			return _t("ui.codex.book.cast")
		"history":
			return _t("ui.codex.book.history")
		"techniques":
			return _t("ui.codex.book.techniques")
		"items":
			return _t("ui.codex.book.items")
		"beasts":
			return _t("ui.codex.book.beasts")
		"herbs":
			return _t("ui.codex.book.herbs")
		"lives":
			return _t("ui.codex.book.lives")
		"achievements":
			return _t("ui.codex.book.achievements")
	return fallback if fallback != "" else bid


## Localized title for the Thiên Thư Codex window showing the active book name.
func window_title(v: Dictionary) -> String:
	var active: String = _resolve_book(v)
	var root_title: String = _codex_root_title()
	for b in Array(v.get("books", [])):
		if b is Dictionary and str(b.get("id", "")) == active:
			return "%s: %s" % [root_title, _book_display_name(active, str(b.get("name", active)))]
	return root_title


## Returns the search bar when mounted and visible, or falls back to the base focus target.
func first_focus() -> Control:
	if _search.is_inside_tree() and _search.visible:
		return _search
	return super.first_focus()


func _detach_keepers() -> void:
	for c in [_search, _count]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


## Refreshes localized search chrome and active codex book entries in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if is_instance_valid(_search):
		_search.placeholder_text = _t("ui.codex.search_this_book_ctrl_f")
		_search.accessibility_name = _t("ui.codex.search_this_codex_book")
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


## Clears selected book, cached rows, and search query when switching sessions.
func reset_session() -> void:
	_selected_book = ""
	_entry_rows.clear()
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	super.reset_session()


## The currently displayed book id ("" if view has no books).
func selected_book() -> String:
	return _selected_book


## Switches the displayed book to [param book_id] and rebuilds the view in place.
func select_book(book_id: String) -> void:
	if book_id == "" or book_id == _selected_book:
		return
	_selected_book = book_id
	book_selected.emit(book_id)
	if not view.is_empty():
		var saved_search: String = _search.text
		show_view(view, "", locked)
		_search.text = saved_search
		_on_search(saved_search)


## Renders the codex view from [param v], activating [param section] or `active_book` when provided.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	_detach_keepers()
	var req_book: String = str(v.get("active_book", ""))
	if req_book != "":
		_selected_book = req_book
	elif section != "" and _has_book(v, section):
		_selected_book = section
	super.show_view(v, "", is_locked)


func _build() -> void:
	var v: Dictionary = view
	_entry_rows.clear()
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var books: Array = Array(v.get("books", []))
	_selected_book = _resolve_book(v)
	add_theme_constant_override(&"separation", 4 if compact else 6)
	_build_header(v, books)
	var ground: VBoxContainer = Illustrated.ground(body, 4 if compact else 8)
	if compact and ground.get_parent() is PanelContainer:
		var ground_panel: PanelContainer = ground.get_parent() as PanelContainer
		var ground_sb: StyleBoxFlat = ground_panel.get_theme_stylebox(&"panel") as StyleBoxFlat
		if ground_sb != null:
			var compact_ground_sb: StyleBoxFlat = ground_sb.duplicate() as StyleBoxFlat
			compact_ground_sb.content_margin_top = 4.0
			compact_ground_sb.content_margin_bottom = 4.0
			ground_panel.add_theme_stylebox_override(&"panel", compact_ground_sb)
	if not compact and not books.is_empty():
		var nav_w: int = int(Dictionary(cfg.get("codex", {})).get("nav_width", DEFAULT_NAV_WIDTH))
		use_side(nav_w, true)
		_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_side_scroll.size_flags_horizontal = Control.SIZE_FILL
		_build_book_nav(Illustrated.ground(side), books)
	if _selected_book == "achievements":
		_build_achievements_view(ground, Dictionary(v.get("achievements", {})))
	else:
		var book_data: Dictionary = _book_payload(v, _selected_book)
		_build_book_header(ground, book_data)
		if _selected_book == "lives":
			_build_lives_entries(ground, Array(book_data.get("entries", [])))
		else:
			_build_knowledge_entries(ground, book_data)
	var footer_txt: String = _t("ui.codex.thien_thu_profile_memory_shared_across_playt")
	footer_txt = footer_txt.replace("Thiên Thư · ", "%s · " % _codex_root_title())
	var footer_bar: HBoxContainer = _UI.header_meta_bar(bar, &"paper")
	footer_bar.name = "CodexFooterBar"
	var footer_lbl: Label = _UI.wlbl(footer_bar, footer_txt, 12, null, &"RowLabel", "CodexFooter", true)
	_UI.apply_surface_ink(footer_lbl, &"paper", true)
	_on_search(_search.text)


func _build_header(v: Dictionary, books: Array) -> void:
	header.add_theme_constant_override(&"separation", 2 if compact else 5)
	var meta_bar: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	var total_entries: int = int(v.get("total_entries", 0))
	var lives_count: int = int(v.get("lives_count", 0))
	var by_book_hdr: Dictionary = Dictionary(v.get("by_book", {}))
	var book_entries_sum: int = 0
	var book_lives_sum: int = 0
	for raw_b in books:
		if not (raw_b is Dictionary):
			continue
		var bd: Dictionary = raw_b as Dictionary
		var bid_h: String = str(bd.get("id", ""))
		if bid_h == "achievements":
			continue
		var bpayload: Dictionary = (
			Dictionary(by_book_hdr[bid_h])
			if by_book_hdr.has(bid_h) and by_book_hdr[bid_h] is Dictionary
			else bd
		)
		if bid_h == "lives":
			var l_tot: int = int(bd.get("total", bpayload.get("total", Array(bpayload.get("entries", [])).size())))
			book_lives_sum += maxi(0, l_tot)
		else:
			var k_n: int = int(bd.get("known", bpayload.get("known", 0)))
			var s_n: int = int(bd.get("seen", bpayload.get("seen", 0)))
			var disc_n: int = maxi(0, k_n) + maxi(0, s_n)
			if disc_n == 0:
				disc_n = Array(bpayload.get("entries", [])).size()
			book_entries_sum += disc_n
	if total_entries <= 0 and book_entries_sum > 0:
		total_entries = book_entries_sum
	if lives_count <= 0 and book_lives_sum > 0:
		lives_count = book_lives_sum
	var summary_text: String = _t(
		"ui.codex.codex_thien_thu_d_knowledge_entries_d_lives",
		{"p0": total_entries, "p1": lives_count}
	).replace("Codex (Thiên Thư)", _codex_root_title())
	if v.has("achievements") and v["achievements"] is Dictionary:
		var av_hdr: Dictionary = v["achievements"]
		summary_text += (
			" · "
			+ _t(
				"ui.codex.achievements_count",
				{"earned": int(av_hdr.get("earned_count", 0)), "total": int(av_hdr.get("total", 0))}
			)
		)
	var summary: Label = _UI.wlbl(meta_bar, summary_text, 13 if compact else 14, null, &"", "CodexSummary", true)
	_UI.apply_surface_ink(summary, &"paper", false)
	TooltipLayer.set_tip(
		summary,
		{
			"title": _codex_root_title(),
			"summary": _t("ui.codex.entries_are_written_the_moment_they_are_disc")
		}
	)
	if str(v.get("playthrough_mode", "")) == KarmicRules.MODE_CONTINUE:
		var acc_k: int = int(v.get("accrued_karma_this_life", 0))
		var bank_k: int = int(v.get("karma", 0))
		var k_new: int = int(v.get("k_new_this_life", 0))
		var k_per: int = maxi(1, int(v.get("known_per_karma", 6)))
		var k_pill := _UI.icon_pill(
			meta_bar,
			"badge_star_dao",
			_t("ui.codex.accrued_karma_pill", {"p0": acc_k}),
			Color("#352714"),
			Illustrated.BRASS,
			Color("#F7E0A3"),
			12,
			14,
			"CodexKarmaPill"
		)
		TooltipLayer.set_tip(
			k_pill,
			{
				"id": "codex_accrued_karma",
				"title": _t("ui.codex.accrued_karma_title"),
				"fact": _t("ui.codex.accrued_karma_fact", {"p0": acc_k, "p1": bank_k}),
				"summary": _t("ui.codex.accrued_karma_summary", {"p0": k_new, "p1": k_per}),
			}
		)
	var notice_parts: PackedStringArray = PackedStringArray()
	var codex_notice: String = str(v.get("notice", "")).strip_edges()
	if codex_notice != "":
		notice_parts.append(codex_notice)
	if v.has("achievements") and v["achievements"] is Dictionary:
		var ach_notice: String = str((v["achievements"] as Dictionary).get("notice", "")).strip_edges()
		if ach_notice != "" and ach_notice != codex_notice:
			notice_parts.append(ach_notice)
	if not notice_parts.is_empty():
		var notice_panel := _UI.panel(
			header, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.CINNABAR, 2, 6.0, 2), "CodexNotice"
		)
		_UI.wlbl(notice_panel, "\n".join(notice_parts), 0, Illustrated.CINNABAR)
	if compact and not books.is_empty():
		var tab_defs: Array = []
		for b in books:
			if not (b is Dictionary):
				continue
			tab_defs.append(_make_book_tab_def(b as Dictionary))
		var tabs: Control = _UI.tab_strip(header, tab_defs, _selected_book, select_book, true)
		tabs.name = "CompactBookTabs"
		if tabs is HFlowContainer:
			tabs.add_theme_constant_override(&"h_separation", 4)
			tabs.add_theme_constant_override(&"v_separation", 2)
		for ch in tabs.get_children():
			if ch is Button:
				(ch as Button).custom_minimum_size = Vector2(0.0, 24.0)
				(ch as Button).add_theme_font_size_override(&"font_size", 12)
				(ch as Button).add_theme_constant_override(&"icon_max_width", 14)
	var search_row: HBoxContainer = _UI.hbox(header, 8, "CodexSearchRow", true)
	_search.placeholder_text = _t("ui.codex.search_this_book_ctrl_f")
	_search.accessibility_name = _t("ui.codex.search_this_codex_book")
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size = Vector2(148.0, 24.0 if compact else 28.0)
	_search.add_theme_font_size_override(&"font_size", 13 if compact else 14)
	var search_pad_y: float = 2.0 if compact else 3.0
	var search_sb: StyleBoxFlat = _UI.sb(
		Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.80), 1, 2, 8.0, search_pad_y
	)
	var search_focus_sb: StyleBoxFlat = _UI.sb(
		Illustrated.PAPER, Color("#24150E"), 2, 2, 8.0, search_pad_y
	)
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


func _build_book_nav(parent: Control, books: Array) -> void:
	var nav_title: String = _t("ui.codex.eleven_scrolls")
	var box: VBoxContainer = Illustrated.inset(parent, nav_title, true, "win_codex")
	var nav_panel: PanelContainer = box.get_parent() as PanelContainer
	nav_panel.name = "BookList"
	nav_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_panel.custom_minimum_size.x = 0.0
	for b in books:
		if not (b is Dictionary):
			continue
		box.add_child(_make_book_button(b as Dictionary))


func _make_book_tab_def(b: Dictionary) -> Dictionary:
	var bid: String = str(b.get("id", ""))
	var bname: String = _book_display_name(bid, str(b.get("name", bid)))
	var seen_n: int = int(b.get("seen", 0))
	var known_n: int = int(b.get("known", 0))
	var earned_n: int = int(b.get("earned", 0))
	var total_n: int = int(b.get("total", seen_n + known_n))
	var count_str: String = _book_count_short(bid, known_n, total_n, earned_n)
	var count_summary: String = _book_count_summary(bid, seen_n, known_n, total_n, earned_n)
	var tip_summary: String = _resolve_book_effect(bid, str(b.get("effect", "")))
	if bid == "achievements" and tip_summary == "":
		tip_summary = _ui_text("ui.codex.book.achievements.summary")
	return {
		"id": bid,
		"name": "Book_" + bid,
		"label": "%s (%s)" % [bname, count_str],
		"icon": _book_icon_tex(bid),
		"a11y": "%s, %s" % [bname, count_summary],
		"tip": {"title": bname, "fact": count_summary, "summary": tip_summary},
	}


func _make_book_button(b: Dictionary) -> Button:
	var bid: String = str(b.get("id", ""))
	var bname: String = _book_display_name(bid, str(b.get("name", bid)))
	var seen_n: int = int(b.get("seen", 0))
	var known_n: int = int(b.get("known", 0))
	var earned_n: int = int(b.get("earned", 0))
	var total_n: int = int(b.get("total", seen_n + known_n))
	var active: bool = bid == _selected_book
	var count_str: String = _book_count_short(bid, known_n, total_n, earned_n)
	var btn := _UI.btn(null, "%s  [%s]" % [bname, count_str], Callable(), "Book_" + bid)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.toggle_mode = true
	btn.button_pressed = active
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, 30.0)
	_set_btn_icon_tex(btn, _book_icon_tex(bid), 16)
	_UI.style_active_tab(btn, active, false)
	var count_summary: String = _book_count_summary(bid, seen_n, known_n, total_n, earned_n)
	btn.accessibility_name = "%s, %s" % [bname, count_summary]
	var tip_summary: String = _resolve_book_effect(bid, str(b.get("effect", "")))
	if bid == "achievements" and tip_summary == "":
		tip_summary = _ui_text("ui.codex.book.achievements.summary")
	TooltipLayer.set_tip(btn, {"title": bname, "fact": count_summary, "summary": tip_summary})
	btn.pressed.connect(func(): select_book(bid))
	return btn


static func _book_count_short(bid: String, known_n: int, total_n: int, earned_n: int) -> String:
	if bid == "achievements":
		return "%d/%d" % [earned_n, total_n]
	if bid == "lives":
		return "%d" % total_n
	return "%d/%d" % [known_n, total_n]


func _resolve_book_effect(bid: String, fallback: String) -> String:
	var l: Loc = _loc()
	if l != null and bid != "":
		var ov: String = l.resolve_optional_data("meta_codex", bid, "effect")
		if ov != "":
			return ov
	return fallback


func _build_book_header(parent: Control, book_data: Dictionary) -> void:
	var bid: String = str(book_data.get("id", _selected_book))
	var bname: String = _book_display_name(bid, str(book_data.get("name", bid)))
	var effect_txt: String = _resolve_book_effect(bid, str(book_data.get("effect", "")))
	var seen_n: int = int(book_data.get("seen", 0))
	var known_n: int = int(book_data.get("known", 0))
	var total_n: int = int(book_data.get("total", seen_n + known_n))
	var summary_str: String = _book_count_summary(bid, seen_n, known_n, total_n)

	var hdr_col: VBoxContainer = _UI.vbox(parent, 1 if compact else 2, "BookHeader", true)
	var counts_bar: HBoxContainer = _build_book_counts_strip(bid, summary_str)
	var hdr_row: HBoxContainer = Illustrated.brass_section_header(hdr_col, bname, _book_icon_tex(bid), counts_bar)
	hdr_row.focus_mode = Control.FOCUS_ALL
	hdr_row.accessibility_name = "%s · %s" % [bname, summary_str]
	TooltipLayer.set_tip(hdr_row, {"title": bname, "fact": summary_str, "summary": effect_txt})
	_headings["book_header"] = hdr_row
	_heading_order.append("book_header")
	if effect_txt != "":
		var eff_lbl: Label = _UI.wlbl(
			hdr_col, _t("ui.codex.effect", {"p0": effect_txt}), 12 if compact else 13, null, &"RowLabel", "BookEffect", true
		)
		_UI.apply_surface_ink(eff_lbl, &"paper", true)


func _build_book_counts_strip(bid: String, summary_str: String) -> HBoxContainer:
	var row := _UI.hbox(null, 4, "BookCountsBar")
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var parts: PackedStringArray = summary_str.split(" · ", false)
	if bid != "lives" and parts.size() >= 3:
		_add_sealed_pill(
			row,
			parts[0],
			KNOWN_PILL_BG,
			Illustrated.BRASS,
			Color("#FFF4D8"),
			UiSymbols.ornament_texture("seal_jade"),
			"KnownCountPill"
		)
		_add_sealed_pill(
			row,
			parts[1],
			SEEN_PILL_BG,
			Illustrated.BRASS_DIM,
			Color("#FFF4D8"),
			UiSymbols.ornament_texture("seal_vermilion"),
			"SeenCountPill"
		)
		var tot_pill := _add_sealed_pill(
			row,
			parts[2],
			Illustrated.PAPER_TILE,
			Illustrated.SEPIA,
			Illustrated.INK,
			null,
			"TotalCountPill",
			"BookCounts"
		)
		tot_pill.accessibility_name = summary_str
	else:
		var single := _add_sealed_pill(
			row,
			summary_str,
			Illustrated.PAPER_TILE,
			Illustrated.SEPIA,
			Illustrated.INK,
			UiSymbols.ornament_texture("seal_jade") if bid == "lives" else null,
			"BookCountsPill",
			"BookCounts"
		)
		single.accessibility_name = summary_str
	row.accessibility_name = summary_str
	return row


func _build_knowledge_entries(parent: Control, book_data: Dictionary) -> void:
	var bid: String = str(book_data.get("id", _selected_book))
	var entries: Array = Array(book_data.get("entries", []))
	var box: VBoxContainer = _UI.vbox(parent, 4 if compact else 6, "Entries", true)
	if entries.is_empty():
		var empty_l := line(_t("ui.codex.no_entries_recorded_in_this_book_yet"), box)
		empty_l.name = "EmptyNotice"
		_UI.apply_surface_ink(empty_l, &"paper", true)
		return
	var book_effect_raw: String = str(book_data.get("effect", "")).strip_edges()
	var book_effect_resolved: String = _resolve_book_effect(bid, book_effect_raw).strip_edges()
	var seen_alpha: float = float(Dictionary(cfg.get("codex", {})).get("seen_alpha", SEEN_INK_ALPHA))
	var known_alpha: float = float(Dictionary(cfg.get("codex", {})).get("known_alpha", KNOWN_INK_ALPHA))
	for raw in entries:
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw
		var eid: String = str(e.get("id", ""))
		var lv: String = str(e.get("level", CodexStore.LEVEL_SEEN))
		var is_known: bool = lv == CodexStore.LEVEL_KNOWN
		var resolved: Dictionary = _localize_knowledge_entry(bid, e)
		var title: String = str(resolved.get("title", str(e.get("title", eid))))
		var desc: String = str(resolved.get("desc", str(e.get("desc", ""))))
		if bid == Codex.BOOK_HISTORY:
			if title == eid or _looks_like_raw_history_id(title):
				var fallback_hdg: String = _t("ui.news.bi_su_co_ai")
				title = (
					_t("ui.codex.history.entry_title", {"id": fallback_hdg, "year": int(e.get("event_year", 0))})
					if e.has("event_year")
					else fallback_hdg
				)
			if desc == eid or _looks_like_raw_history_id(desc):
				desc = ""
		var entry_effect_txt: String = str(e.get("effect", "")).strip_edges()
		if entry_effect_txt == book_effect_raw or entry_effect_txt == book_effect_resolved:
			entry_effect_txt = ""
		var badge_txt: String = _t("ui.codex.badge_known") if is_known else _t("ui.codex.badge_seen")
		var art_tex: Texture2D = _resolve_entry_art(bid, e)
		var card_parts: Dictionary = Illustrated.icon_entry_card(
			box,
			art_tex,
			title,
			badge_txt,
			KNOWN_PILL_BG if is_known else SEEN_PILL_BG,
			desc,
			"",
			40.0 if compact else DEFAULT_ENTRY_ICON_PX
		)
		var card: PanelContainer = card_parts["card"] as PanelContainer
		var col: VBoxContainer = card_parts["body_col"] as VBoxContainer
		var title_lbl: Label = card_parts["title_label"] as Label
		var badge_panel: PanelContainer = card_parts["badge"] as PanelContainer
		var icon_rect: TextureRect = card_parts["icon_rect"] as TextureRect
		var icon_sock: PanelContainer = icon_rect.get_parent() as PanelContainer if icon_rect != null else null
		if icon_sock != null:
			icon_sock.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		card.name = "Entry_" + eid
		card.focus_mode = Control.FOCUS_ALL
		card.set_meta(&"entry_id", eid)
		card.set_meta(&"entry_level", lv)
		title_lbl.name = "EntryTitle"
		col.add_theme_constant_override(&"separation", 2 if compact else 3)
		# Visual ink-wash distinction: faint paper/art wash for seen, full ink for known (GDD Visual/Audio, AC-CK-19).
		# Keep card.modulate & state badge 100% opaque (Color.WHITE) so Seen badge stays >= 4.5:1 AA (R-1 / Codex P2-02).
		var card_sb := Illustrated.recess(
			Illustrated.PAPER if is_known else Illustrated.PAPER_TILE,
			Illustrated.BRASS if is_known else Illustrated.BRASS_DIM,
			2 if is_known else 1,
			0.0,
			3
		)
		card_sb.content_margin_left = 8.0
		card_sb.content_margin_right = 8.0
		card_sb.content_margin_top = 4.0 if compact else 6.0
		card_sb.content_margin_bottom = 4.0 if compact else 6.0
		card_sb.border_width_bottom = 2
		card.add_theme_stylebox_override(&"panel", card_sb)
		card.modulate = Color(1.0, 1.0, 1.0, known_alpha)
		card.self_modulate = Color(1.0, 1.0, 1.0, known_alpha if is_known else seen_alpha)
		var entry_text_ink: Color = Illustrated.INK if is_known else SEEN_INK
		if not is_known:
			if icon_rect != null:
				icon_rect.modulate = Color(1.0, 1.0, 1.0, 0.72)
			if icon_sock != null:
				icon_sock.self_modulate = Color(1.0, 1.0, 1.0, 0.78)
			title_lbl.add_theme_color_override(&"font_color", SEEN_INK)
			var desc_lbl: Label = col.get_node_or_null("BodyLabel") as Label
			if desc_lbl != null:
				desc_lbl.add_theme_color_override(&"font_color", SEEN_INK)
		if badge_panel != null:
			badge_panel.modulate = Color.WHITE
		var badge: Label = _decorate_state_pill_with_seal(
			badge_panel,
			UiSymbols.ornament_texture("seal_jade" if is_known else "seal_vermilion"),
			"LevelBadge"
		)
		var search_extra: String = ""
		if bid == Codex.BOOK_VARIANTS:
			var vline := _UI.wlbl(null, "", 12 if compact else 13, entry_text_ink, &"", "VariantFormation_" + eid)
			if bool(e.get("formation_known", false)):
				var reqs: PackedStringArray = PackedStringArray()
				for rq in Array(e.get("requires", [])):
					reqs.append(str(rq))
				var req_text: String = ", ".join(reqs) if not reqs.is_empty() else _t("ui.codex.special")
				var orig_text: String = str(e.get("origin", ""))
				vline.text = _t(
					"ui.codex.formation_conditions_requires",
					{"p0": orig_text if orig_text != "" else _t("ui.codex.awakened"), "p1": req_text}
				)
				search_extra += " " + vline.text
			else:
				vline.text = _t("ui.codex.formation_conditions_unknown_own_this_varian")
			col.add_child(vline)
		elif bid == Codex.BOOK_SECRETS:
			search_extra += _append_secret_candidates(col, eid, is_known, e)
		elif bid == Codex.BOOK_CAST:
			search_extra += _append_cast_fates(col, eid, Array(e.get("fates", [])), entry_text_ink)
		if entry_effect_txt != "":
			_UI.wlbl(
				col,
				_t("ui.codex.effect", {"p0": entry_effect_txt}),
				12 if compact else 13,
				Color(Illustrated.INK, 0.88) if is_known else SEEN_INK,
				&"RowLabel",
				"EntryEffect"
			)
		var prov_txt: String = _resolve_entry_provenance(bid, eid)
		if is_known and prov_txt != "":
			var prov_lbl := _UI.wlbl(col, prov_txt, 12, Illustrated.GILT, &"RowLabel", "EntryProvenance")
			_UI.apply_surface_ink(prov_lbl, &"paper", true)
			search_extra += " " + prov_txt
		var lore_txt: String = _resolve_entry_lore(bid, eid)
		if is_known and lore_txt != "":
			_UI.wlbl(col, lore_txt, 12 if compact else 13, Color("#4A3520"), &"", "EntryLore")
			search_extra += " " + lore_txt
		var first_year: int = int(e.get("first_year", 0))
		var first_life: String = str(e.get("first_life", ""))
		if first_year > 0 or first_life != "":
			var rec_lbl := _UI.lbl(
				col,
				_t(
					"ui.codex.first_recorded_year",
					{"p0": first_year, "p1": (" · " + first_life) if first_life != "" else ""}
				),
				11 if compact else 12,
				Illustrated.GILT if is_known else SEEN_INK,
				false,
				&"RowLabel",
				"FirstRecorded"
			)
			if is_known:
				_UI.apply_surface_ink(rec_lbl, &"paper", true)
			else:
				rec_lbl.add_theme_color_override(&"font_color", SEEN_INK)
		var badge_lbl_txt: String = badge.text if badge != null else badge_txt
		var card_tip: Dictionary = {
			"title": title,
			"fact": ("%s · %s" % [badge_lbl_txt, prov_txt]) if (is_known and prov_txt != "") else badge_lbl_txt,
			"summary": desc if desc != "" else entry_effect_txt
		}
		if is_known and lore_txt != "":
			card_tip["lore"] = lore_txt
		_UI.ctl(
			card,
			{
				"a11y": "%s, %s. %s" % [title, badge_lbl_txt, desc],
				"tip": card_tip
			}
		)
		_entry_rows.append([card, TextNorm.fold(title + " " + desc + " " + lv + " " + search_extra)])


static func _looks_like_raw_history_id(s: String) -> bool:
	var t: String = s.strip_edges()
	if t == "":
		return true
	if _raw_history_re == null:
		_raw_history_re = RegEx.new()
		_raw_history_re.compile("^[A-Z][A-Za-z0-9]*-[a-z0-9_]+-\\d+$|^chron_\\d+$")
	return _raw_history_re.search(t) != null


func _localize_knowledge_entry(bid: String, e: Dictionary) -> Dictionary:
	var eid: String = str(e.get("id", ""))
	var title: String = str(e.get("title", eid))
	var desc: String = str(e.get("desc", ""))
	var l: Loc = _loc()
	if l == null or eid == "":
		return {"title": title, "desc": desc}
	match bid:
		Codex.BOOK_HISTORY:
			var ov_title: String = l.resolve_optional_data("world_history", eid, "title").strip_edges()
			var heading: String = ""
			if ov_title != "" and not ov_title.begins_with("[MISSING:") and not _looks_like_raw_history_id(ov_title):
				heading = ov_title
			elif title != "" and title != eid and not _looks_like_raw_history_id(title):
				heading = title
			else:
				heading = _t("ui.news.bi_su_co_ai")
			if e.has("event_year"):
				title = _t("ui.codex.history.entry_title", {"id": heading, "year": int(e.get("event_year", 0))})
			else:
				title = heading
			var hist_txt: String = l.resolve_data("world_history", eid, "text", e, "vi")
			if not hist_txt.begins_with("[MISSING:") and not _looks_like_raw_history_id(hist_txt):
				desc = hist_txt
			elif desc == eid or _looks_like_raw_history_id(desc):
				desc = ""
		Codex.BOOK_RECIPES:
			if eid.begins_with("phu_bao_t") or e.has("pb_tier"):
				var pb_tier: int = int(e.get("pb_tier", eid.substr(9).to_int()))
				title = _t("ui.codex.phu_bao_pattern_title", {"tier": pb_tier})
				desc = _t("ui.codex.phu_bao_pattern_desc", {"tier": pb_tier})
			else:
				var src_dom: String = str(e.get("source_domain", ""))
				var doms: Array = [src_dom] if src_dom != "" else [
					"items_recipes", "crafting_talismans", "crafting_formations", "items_artifacts"
				]
				for dom in doms:
					var ov_nm: String = l.resolve_optional_data(str(dom), eid, "name")
					var ov_ds: String = l.resolve_optional_data(str(dom), eid, "desc")
					if ov_nm != "":
						title = ov_nm
					if ov_ds != "":
						desc = ov_ds
					if ov_nm != "" or ov_ds != "":
						break
		Codex.BOOK_VARIANTS:
			var v_nm: String = l.resolve_optional_data("character_elements", eid, "name")
			if v_nm != "":
				title = v_nm
			var v_ds: String = l.resolve_optional_data("character_elements", eid, "desc")
			if v_ds != "":
				desc = v_ds
		Codex.BOOK_SECRETS:
			var skind: String = str(e.get("secret_kind", "")).strip_edges().to_lower()
			var s_known: bool = str(e.get("level", "")) == CodexStore.LEVEL_KNOWN
			if skind != "":
				var kslug: String = skind.replace(" ", "_")
				var kind_key: String = "ui.codex.secret_kind." + kslug
				var kind_lbl: String = l.t(kind_key) if l.has_key(kind_key) else skind.replace("_", " ").capitalize()
				var sreg: String = str(e.get("secret_region", "")).strip_edges()
				title = "%s — %s" % [kind_lbl, sreg] if sreg != "" else kind_lbl
				var origin_id: String = str(e.get("origin_id", "")).strip_edges()
				var ov_origin: String = l.resolve_optional_data("world_history", origin_id, "text") if origin_id != "" else ""
				if ov_origin != "":
					desc = ov_origin
				else:
					var where_str: String = (
						_t("ui.codex.secret_where_region", {"region": sreg})
						if sreg != ""
						else _t("ui.codex.secret_where_continent")
					)
					var desc_key: String = "ui.codex.secret_desc." + kslug
					if l.has_key(desc_key):
						desc = l.t(desc_key, {"where": where_str})
					else:
						desc = _t("ui.codex.secret_desc.default", {"where": where_str})
			if s_known:
				var sfam: String = str(e.get("secret_family", "")).strip_edges()
				var key_order: Array = (
					["tile_secret." + eid, "hidden_slot." + eid]
					if sfam == "tile_secret"
					else ["hidden_slot." + eid, "tile_secret." + eid]
				)
				var ov_snm: String = ""
				var ov_slr: String = ""
				for skey in key_order:
					if ov_snm == "":
						ov_snm = l.resolve_optional_data("world_history", str(skey), "name")
					if ov_slr == "":
						ov_slr = l.resolve_optional_data("world_history", str(skey), "lore")
					if ov_snm != "" and ov_slr != "":
						break
				if ov_snm == "":
					ov_snm = str(e.get("authored_name", "")).strip_edges()
				if ov_slr == "":
					ov_slr = str(e.get("authored_lore", "")).strip_edges()
				if ov_snm != "":
					title = ov_snm
				if ov_slr != "":
					desc = ov_slr
		Codex.BOOK_CAST:
			var pkey: String = "person." + eid
			var p_nm: String = l.resolve_optional_data("world_history", pkey, "name")
			if p_nm != "":
				title = p_nm
			var p_role: String = l.resolve_optional_data("world_history", pkey, "role")
			var p_app: String = l.resolve_optional_data("world_history", pkey, "appearance")
			var p_gloss: String = l.resolve_optional_data("world_history", pkey, "gloss")
			var p_parts := PackedStringArray()
			if p_role != "":
				p_parts.append(p_role)
			if p_app != "" and p_app != p_role:
				p_parts.append(p_app)
			elif p_parts.is_empty() and p_gloss != "":
				p_parts.append(p_gloss)
			if not p_parts.is_empty():
				desc = " — ".join(p_parts)
		Codex.BOOK_TECHNIQUES:
			var cp_nm: String = l.resolve_optional_data("items_cong_phap", eid, "name")
			if cp_nm != "":
				title = cp_nm
			var cp_ds: String = l.resolve_optional_data("items_cong_phap", eid, "desc")
			if cp_ds != "":
				desc = cp_ds
		Codex.BOOK_ITEMS:
			var item_dom: String = str(e.get("source_domain", ""))
			if item_dom == "world_history":
				var ikey: String = "item." + eid
				var i_nm: String = l.resolve_optional_data("world_history", ikey, "name")
				if i_nm != "":
					title = i_nm
				var i_st: String = l.resolve_optional_data("world_history", ikey, "story")
				if i_st == "":
					i_st = l.resolve_optional_data("world_history", ikey, "gloss")
				if i_st != "":
					desc = i_st
			else:
				var probe_doms: Array = [item_dom] if item_dom != "" else ["items_named", "items_treasures"]
				for dom in probe_doms:
					var it_nm: String = l.resolve_optional_data(str(dom), eid, "name")
					var it_ds: String = l.resolve_optional_data(str(dom), eid, "desc")
					if it_nm != "":
						title = it_nm
					if it_ds != "":
						desc = it_ds
					if it_nm != "" or it_ds != "":
						break
		Codex.BOOK_BEASTS:
			if eid.begins_with("family:"):
				var fid: String = eid.substr(7)
				var f_nm: String = l.resolve_optional_data("creatures_linh_thu", fid, "name")
				if f_nm != "":
					title = f_nm
				if e.has("element_id") or e.has("mount_eligible"):
					var fel: String = str(e.get("element_id", "")).strip_edges()
					var el_lbl: String = l.fmt.element_display(fel, "tight") if (fel != "" and l.fmt != null) else ""
					var is_mount: bool = bool(e.get("mount_eligible", false))
					if el_lbl != "" and is_mount:
						desc = _t("ui.codex.beast_family_desc_el_mount", {"element": el_lbl})
					elif el_lbl != "":
						desc = _t("ui.codex.beast_family_desc_el", {"element": el_lbl})
					elif is_mount:
						desc = _t("ui.codex.beast_family_desc_mount")
					else:
						desc = _t("ui.codex.beast_family_desc")
			elif eid.begins_with("insect:"):
				var sid: String = eid.substr(7)
				var s_nm: String = l.resolve_optional_data("creatures_linh_trung", sid, "name")
				if s_nm != "":
					title = s_nm
				if e.has("element_id"):
					var sel: String = str(e.get("element_id", "")).strip_edges()
					var sel_lbl: String = l.fmt.element_display(sel, "tight") if (sel != "" and l.fmt != null) else ""
					if sel_lbl != "":
						desc = _t("ui.codex.insect_species_desc_el", {"element": sel_lbl})
					else:
						desc = _t("ui.codex.insect_species_desc")
			else:
				var beast_key: String = "beast." + eid
				var ov_title: String = l.resolve_optional_data("world_history", beast_key, "title")
				if ov_title == "":
					ov_title = l.resolve_optional_data("world_history", beast_key, "name")
				if ov_title != "":
					title = ov_title
				var ov_story: String = l.resolve_optional_data("world_history", beast_key, "backstory")
				if ov_story == "":
					ov_story = l.resolve_optional_data("world_history", beast_key, "appearance")
				if ov_story != "":
					desc = ov_story
		Codex.BOOK_HERBS:
			var h_nm: String = l.resolve_optional_data("items_herbs", eid, "name")
			if h_nm != "":
				title = h_nm
			var h_ds: String = l.resolve_optional_data("items_herbs", eid, "desc")
			if h_ds != "":
				desc = h_ds
	return {"title": title, "desc": desc}


func _resolve_entry_provenance(book_id: String, entry_id: String) -> String:
	var l: Loc = _loc()
	if l == null or entry_id == "":
		return ""
	match book_id:
		Codex.BOOK_ITEMS:
			return l.resolve_optional_data("items_named", entry_id, "provenance")
		Codex.BOOK_TECHNIQUES:
			return l.resolve_optional_data("items_cong_phap", entry_id, "provenance")
	return ""


func _resolve_entry_lore(book_id: String, entry_id: String) -> String:
	var l: Loc = _loc()
	if l == null or entry_id == "":
		return ""
	match book_id:
		Codex.BOOK_HERBS:
			return l.resolve_optional_data("items_herbs", entry_id, "lore")
		Codex.BOOK_RECIPES:
			return l.resolve_optional_data("items_recipes", entry_id, "lore")
		Codex.BOOK_ITEMS:
			var tr_lore: String = l.resolve_optional_data("items_treasures", entry_id, "lore")
			if tr_lore != "":
				return tr_lore
			var nm_lore: String = l.resolve_optional_data("items_named", entry_id, "lore")
			if nm_lore != "":
				return nm_lore
			var set_id: String = l.resolve_optional_data("items_named", entry_id, "set_id")
			if set_id != "":
				return l.resolve_optional_data("items_sets", set_id, "story")
			return ""
		Codex.BOOK_TECHNIQUES:
			return l.resolve_optional_data("items_cong_phap", entry_id, "lore")
		Codex.BOOK_BEASTS:
			if entry_id.begins_with("family:"):
				return l.resolve_optional_data("creatures_linh_thu", entry_id.substr(7), "lore")
			if entry_id.begins_with("insect:"):
				return l.resolve_optional_data("creatures_linh_trung", entry_id.substr(7), "lore")
	return ""


func _append_secret_candidates(col: VBoxContainer, eid: String, is_known: bool, e: Dictionary) -> String:
	var meta_fs: int = 12 if compact else 13
	var cbox := _UI.vbox(col, 2, "Candidates_" + eid)
	if not is_known:
		var rum := _UI.wlbl(cbox, _t("ui.codex.heard_in_rumour_enter_this_hidden_place_to_r"), meta_fs, SEEN_INK)
		return rum.text

	# AC-CK-14: display ONLY authored candidate regions and candidate sites as rumours, never the rolled site.
	var reg_names: PackedStringArray = PackedStringArray()
	for r in Array(e.get("candidate_regions", [])):
		if r is Dictionary:
			var rn: String = str(r.get("region_name", ""))
			var r_disp: String = rn if rn != "" else _t("ui.codex.region_n", {"p0": int(r.get("region_id", 0))})
			if not reg_names.has(r_disp):
				reg_names.append(r_disp)
	var site_parts: PackedStringArray = PackedStringArray()
	var has_regions_line: bool = not reg_names.is_empty()
	for c in Array(e.get("candidates", [])):
		if c is Dictionary:
			var rn: String = str(c.get("region_name", ""))
			var tile: Array = Array(c.get("tile", []))
			var coord: String = "(%d, %d)" % [int(tile[0]), int(tile[1])] if tile.size() >= 2 else ""
			if has_regions_line:
				if coord != "":
					site_parts.append(coord)
			else:
				var rlabel: String = rn if rn != "" else _t("ui.codex.region_n", {"p0": int(c.get("region_id", 0))})
				site_parts.append(("%s %s" % [rlabel, coord]) if coord != "" else rlabel)
	var head_l := _UI.wlbl(
		cbox,
		_t(
			"ui.codex.candidate_regions_rumours_actual_site_varies",
			{"p0": ", ".join(reg_names) if not reg_names.is_empty() else _t("ui.codex.none_listed")}
		),
		meta_fs,
		Color(Illustrated.INK, 0.88),
		&"RowLabel",
		"CandidateRegions_" + eid
	)
	var sites_text: String = ""
	if not site_parts.is_empty():
		var sl := _UI.wlbl(
			cbox,
			_t("ui.codex.candidate_sites", {"p0": " · ".join(site_parts)}),
			meta_fs,
			Color(Illustrated.INK, 0.88),
			&"RowLabel",
			"CandidateSites_" + eid
		)
		sites_text = sl.text
	return head_l.text + " " + sites_text


func _append_cast_fates(
	col: VBoxContainer, eid: String, fates: Array, text_col: Color = Illustrated.INK
) -> String:
	if fates.is_empty():
		return ""
	var fbox := _UI.vbox(col, 2, "CastFates_" + eid)
	var parts: PackedStringArray = PackedStringArray()
	for f in fates:
		if not (f is Dictionary):
			continue
		var txt: String = _t(
			"ui.codex.year_d_s_s",
			{"p0": int(f.get("year", 0)), "p1": str(f.get("life", "")), "p2": str(f.get("fate", f.get("text", "")))}
		)
		_UI.wlbl(fbox, "• " + txt, 0, text_col)
		parts.append(txt)
	return " ".join(parts)


func _build_lives_entries(parent: Control, lives: Array) -> void:
	var box: VBoxContainer = _UI.vbox(parent, 5 if compact else 6, "Entries", true)
	if lives.is_empty():
		var empty_l := line(_t("ui.codex.no_past_lives_recorded_yet"), box)
		empty_l.name = "EmptyNotice"
		_UI.apply_surface_ink(empty_l, &"paper", true)
		return
	for i in lives.size():
		var raw: Variant = lives[i]
		if not (raw is Dictionary):
			continue
		var l: Dictionary = raw
		var card := _UI.panel(
			null, Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 8.0, 3), "Life_%d" % i, true
		)
		card.focus_mode = Control.FOCUS_ALL
		card.set_meta(&"entry_level", CodexStore.LEVEL_KNOWN)
		card.modulate = Color(1.0, 1.0, 1.0, KNOWN_INK_ALPHA)
		var name_str: String = str(l.get("name", _t("ui.codex.unnamed")))
		var mode_id: String = str(l.get("mode", "one_life"))
		var mode_label: String = (
			_t("ui.codex.mode_continue") if mode_id == "continue" else _t("ui.codex.mode_one_life")
		)
		var realm_str: String = str(l.get("realm_label", ""))
		var realm_idx: int = _resolve_life_realm_index(l, realm_str)
		var age_n: int = int(roundf(float(l.get("age", 0.0))))
		var year_n: int = int(l.get("year", 0))
		var cause_str: String = str(l.get("cause", ""))
		var epitaph_str: String = str(l.get("epitaph", "")).strip_edges()
		var chron_str: String = str(l.get("chronicle_summary", "")).strip_edges()
		var outer := _UI.hbox(card, 10, "", true)
		var crest: Control = Illustrated.realm_crest(realm_idx, 42.0, true)
		crest.name = "LifeRealmCrest_%d" % i
		outer.add_child(crest)
		var col := _UI.vbox(outer, 3, "", true)
		var top := _UI.hbox(col, 8, "", true)
		_UI.wlbl(top, "#%d  %s" % [i + 1, name_str], 15, Illustrated.INK, &"HeadingLabel", "", true)
		var mode_pill := _UI.panel(
			top,
			_UI.sb(
				Color("#2E1916") if mode_id == "one_life" else Color("#24150E"),
				Illustrated.BRASS if mode_id == "one_life" else Illustrated.BRASS_DIM,
				1,
				3,
				6.0,
				2.0
			),
			"LifeModePill_%d" % i
		)
		mode_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mode_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mode_row := _UI.hbox(mode_pill, 4)
		mode_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mode_ic_tex: Texture2D = UiSymbols.tex("achievement_earned" if mode_id == "one_life" else "badge_star_dao")
		if mode_ic_tex != null:
			var mic: TextureRect = _UI.tex_rect(
				mode_row, mode_ic_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			)
			mic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			mic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mode_lbl := _UI.lbl(
			mode_row, mode_label, 12, Illustrated.BONE, false, &"RowLabel", "LifeModeBadge_%d" % i
		)
		mode_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badges := _UI.hflow(col, 6, 3, "LifeBadges_%d" % i)
		_UI.icon_pill(
			badges,
			"lifespan",
			"%d" % age_n,
			Color("#D5C49D"),
			Illustrated.SEPIA,
			Illustrated.INK,
			12,
			14,
			"LifeAgeBadge_%d" % i
		)
		var karma_n: int = int(l.get("karma_earned", 0))
		if karma_n > 0 or mode_id == "continue":
			_UI.icon_pill(
				badges,
				"badge_star_dao",
				"+%d" % karma_n if karma_n > 0 else str(year_n),
				Color("#D5C49D"),
				Illustrated.BRASS_DIM,
				Illustrated.GILT,
				12,
				14,
				"LifeKarmaBadge_%d" % i
			)
		var ach_n: int = int(l.get("achievements_earned", 0))
		if ach_n > 0 or mode_id == "one_life":
			_UI.icon_pill(
				badges,
				"achievement_earned",
				"%d" % ach_n if ach_n > 0 else str(year_n),
				Color("#24150E"),
				Illustrated.BRASS,
				Illustrated.BONE,
				12,
				14,
				"LifeAchBadge_%d" % i
			)
		_UI.wlbl(
			col,
			_t("ui.codex.age_year_cause", {"p0": realm_str, "p1": age_n, "p2": year_n, "p3": cause_str}),
			13,
			Illustrated.INK,
			&"",
			"LifeFacts_%d" % i
		)
		if epitaph_str != "":
			_UI.wlbl(col, "“%s”" % epitaph_str, 13, Color(Illustrated.INK, 0.9), &"", "LifeEpitaph_%d" % i)
		if chron_str != "":
			_UI.wlbl(col, chron_str, 12, Illustrated.GILT, &"RowLabel", "LifeChronicle_%d" % i)
		_UI.ctl(
			card,
			{
				"a11y":
				_t(
					"ui.codex.life_a11y",
					{"p0": name_str, "p1": mode_label, "p2": realm_str, "p3": age_n, "p4": cause_str}
				),
				"tip":
				{
					"title": name_str,
					"fact": "%s · %s" % [mode_label, realm_str],
					"summary": epitaph_str if epitaph_str != "" else cause_str
				}
			}
		)
		box.add_child(card)
		_entry_rows.append(
			[
				card,
				TextNorm.fold(
					(
						name_str
						+ " "
						+ mode_label
						+ " "
						+ realm_str
						+ " "
						+ cause_str
						+ " "
						+ epitaph_str
						+ " "
						+ chron_str
					)
				)
			]
		)


func _build_achievements_view(parent: Control, av: Dictionary) -> void:
	var earned_n: int = int(av.get("earned_count", 0))
	var total_n: int = int(av.get("total", 0))
	var pct_f: float = float(av.get("pct", 0.0 if total_n == 0 else (100.0 * float(earned_n) / float(total_n))))
	var pct_str: String = ("%.0f" % pct_f) if absf(pct_f - roundf(pct_f)) < 0.05 else ("%.1f" % pct_f)
	var comp_text: String = _ui_text("ui.achievements.completion", {"earned": earned_n, "total": total_n, "pct": pct_str})

	# (a) Compact profile completion header (R-7 brass_section_header)
	var hdr_panel: PanelContainer = _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0 if compact else 8.0, 2),
		"AchievementsHeader",
		true
	)
	var hdr_box: VBoxContainer = _UI.vbox(hdr_panel, 3 if compact else 4, "", true)
	var hdr_row: HBoxContainer = Illustrated.brass_section_header(
		hdr_box, _ui_text("ui.achievements.title"), Illustrated.tex(EARNED_ICON_PATH)
	)
	hdr_row.focus_mode = Control.FOCUS_ALL
	_headings["achievements_header"] = hdr_row
	_heading_order.append("achievements_header")
	_UI.ctl(
		hdr_panel,
		{
			"fm": Control.FOCUS_ALL,
			"tip":
			{
				"title": _ui_text("ui.achievements.title"),
				"fact": comp_text,
				"summary": _ui_text("ui.achievements.header.tip")
			}
		}
	)
	var comp_row := _UI.hbox(hdr_box, 10)
	_UI.lbl(
		comp_row,
		comp_text,
		16 if compact else 19,
		Illustrated.INK,
		false,
		&"HeadingLabel",
		"AchievementsCompletion"
	)
	var gauge: ProgressBar = Illustrated.gauge(
		clampf(pct_f / 100.0, 0.0, 1.0), Illustrated.BRASS, 12.0 if compact else 14.0
	)
	gauge.name = "AchievementsGauge"
	comp_row.add_child(gauge)
	var note_lbl := _UI.wlbl(
		hdr_box, _ui_text("ui.achievements.badge_only"), 12 if compact else 13, null, &"RowLabel", "AchievementsBadgeOnlyNote"
	)
	_UI.apply_surface_ink(note_lbl, &"paper", true)

	# (b) Active-life eligibility banner
	var elig: Dictionary = Dictionary(av.get("eligibility", {}))
	_build_eligibility_banner(parent, elig)

	# (c) Six grouped category sections
	var categories: Array = Array(av.get("categories", []))
	if categories.is_empty():
		var empty_l := line(_ui_text("ui.achievements.empty"), parent)
		empty_l.name = "EmptyAchievementsNotice"
		_UI.apply_surface_ink(empty_l, &"paper", true)
		return
	var seen_alpha: float = float(Dictionary(cfg.get("codex", {})).get("seen_alpha", SEEN_INK_ALPHA))
	var known_alpha: float = float(Dictionary(cfg.get("codex", {})).get("known_alpha", KNOWN_INK_ALPHA))
	var profile_tiers: Array = Array(av.get("hoa_than_root_tiers", []))
	var can_normal: bool = bool(elig.get("can_earn_normal", true))
	var can_one_life: bool = bool(elig.get("can_earn_one_life", true))
	var can_trib: bool = bool(elig.get("can_earn_tribulation", true))
	for raw_cat in categories:
		if not (raw_cat is Dictionary):
			continue
		var cat: Dictionary = raw_cat as Dictionary
		var cid: String = str(cat.get("id", ""))
		var cname: String = _resolve_ach_field("cat." + cid, "name", cat, "en", str(cat.get("name", cid)))
		var cearned: int = int(cat.get("earned_count", 0))
		var ctotal: int = int(cat.get("total", 0))
		var cat_box: VBoxContainer = _UI.vbox(parent, 4 if compact else 5, "AchCategory_" + cid, true)
		var cat_pill := _add_sealed_pill(
			null,
			"%d / %d" % [cearned, ctotal],
			KNOWN_PILL_BG if cearned > 0 else Illustrated.PAPER_TILE,
			Illustrated.BRASS if cearned > 0 else Illustrated.SEPIA,
			Color("#FFF4D8") if cearned > 0 else Illustrated.INK,
			UiSymbols.ornament_texture("seal_jade") if cearned > 0 else null,
			"AchCatCount_" + cid
		)
		var cat_hdr: HBoxContainer = Illustrated.brass_section_header(
			cat_box, cname, _ach_cat_icon_tex(cid), cat_pill
		)
		cat_hdr.focus_mode = Control.FOCUS_ALL
		_headings["ach_cat_" + cid] = cat_hdr
		_heading_order.append("ach_cat_" + cid)
		for raw_e in Array(cat.get("entries", [])):
			if not (raw_e is Dictionary):
				continue
			_build_achievement_card(
				cat_box,
				raw_e as Dictionary,
				cid,
				cname,
				profile_tiers,
				seen_alpha,
				known_alpha,
				can_normal,
				can_one_life,
				can_trib
			)


func _build_eligibility_banner(parent: Control, elig: Dictionary) -> void:
	var can_normal: bool = bool(elig.get("can_earn_normal", false))
	var can_one_life: bool = bool(elig.get("can_earn_one_life", false))
	var can_trib: bool = bool(elig.get("can_earn_tribulation", false))
	var birth_mode: String = str(elig.get("birth_mode", ""))
	var cheated: bool = bool(elig.get("cheated", false))
	var mode: String = str(elig.get("playthrough_mode", ""))
	var death_reloaded: bool = bool(elig.get("death_reloaded", false))
	var trib_on: bool = bool(elig.get("tribulation_enabled", true))
	var has_warn: bool = (not can_normal) or (not can_one_life) or (not can_trib)
	var banner := _UI.panel(parent, null, "AchievementsEligibilityBanner", true)
	banner.focus_mode = Control.FOCUS_ALL
	banner.add_theme_stylebox_override(
		&"panel",
		Illustrated.box(
			Color("#E8D2AA") if has_warn else Illustrated.PAPER,
			(
				Illustrated.CINNABAR
				if (not can_normal)
				else (Illustrated.GILT if has_warn else RosewoodTheme.SEMANTIC_GOOD_PAPER)
			),
			2 if has_warn else 1,
			6.0 if compact else 8.0,
			3
		)
	)
	var col := _UI.vbox(banner, 3 if compact else 5)
	_UI.lbl(
		col,
		_ui_text("ui.achievements.eligibility.title").to_upper(),
		0,
		Illustrated.CINNABAR if not can_normal else Illustrated.GILT,
		false,
		&"RowLabel",
		"EligibilityHeading"
	)
	var pills := _UI.hflow(col, 6, 4, "EligibilityPills")
	var jade_seal: Texture2D = UiSymbols.ornament_texture("seal_jade")
	var verm_seal: Texture2D = UiSymbols.ornament_texture("seal_vermilion")
	var lock_tex: Texture2D = UiSymbols.tex("badge_lock_brass")
	if birth_mode == "thien_dinh":
		_add_sealed_pill(
			pills,
			_ui_text("ui.achievements.eligibility.fated"),
			RosewoodTheme.SEMANTIC_GOOD_BG,
			RosewoodTheme.SEMANTIC_GOOD_PAPER,
			RosewoodTheme.SEMANTIC_GOOD_PAPER,
			jade_seal,
			"PillBirth"
		)
	elif birth_mode != "":
		_add_sealed_pill(
			pills,
			_ui_text("ui.achievements.eligibility.self_made"),
			Color("#F2D4D0"),
			Illustrated.CINNABAR,
			Illustrated.CINNABAR,
			lock_tex,
			"PillBirth"
		)
	else:
		_add_sealed_pill(
			pills,
			_ui_text("ui.achievements.eligibility.no_active_life"),
			Illustrated.PAPER_TILE,
			Illustrated.SEPIA,
			Illustrated.INK,
			verm_seal,
			"PillBirth"
		)
	if cheated:
		_add_sealed_pill(
			pills,
			_ui_text("ui.achievements.eligibility.cheated"),
			Color("#F2D4D0"),
			Illustrated.CINNABAR,
			Illustrated.CINNABAR,
			lock_tex,
			"PillCheated"
		)
	if mode == "one_life":
		if death_reloaded:
			_add_sealed_pill(
				pills,
				_ui_text("ui.achievements.eligibility.death_reloaded"),
				Color("#F2D4D0"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				lock_tex,
				"PillMode"
			)
		elif can_one_life:
			_add_sealed_pill(
				pills,
				_ui_text("ui.achievements.eligibility.one_life_intact"),
				RosewoodTheme.SEMANTIC_GOOD_BG,
				RosewoodTheme.SEMANTIC_GOOD_PAPER,
				RosewoodTheme.SEMANTIC_GOOD_PAPER,
				jade_seal,
				"PillMode"
			)
		else:
			_add_sealed_pill(
				pills,
				_ui_text("ui.achievements.eligibility.one_life_blocked"),
				Color("#F2D4D0"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				lock_tex,
				"PillMode"
			)
	elif mode == "continue":
		_add_sealed_pill(
			pills,
			_ui_text("ui.achievements.eligibility.continue_mode"),
			Illustrated.PAPER_TILE,
			Illustrated.GILT,
			Illustrated.GILT,
			verm_seal,
			"PillMode"
		)
	if not trib_on:
		_add_sealed_pill(
			pills,
			_ui_text("ui.achievements.eligibility.tribulation_off"),
			Color("#F2D4D0"),
			Illustrated.CINNABAR,
			Illustrated.CINNABAR,
			lock_tex,
			"PillTribulation"
		)
	elif birth_mode != "":
		_add_sealed_pill(
			pills,
			_ui_text("ui.achievements.eligibility.tribulation_on"),
			RosewoodTheme.SEMANTIC_GOOD_BG,
			RosewoodTheme.SEMANTIC_GOOD_PAPER,
			RosewoodTheme.SEMANTIC_GOOD_PAPER,
			jade_seal,
			"PillTribulation"
		)
	var reason_lines: Array[String] = _collect_eligibility_reasons(elig, _loc())
	if reason_lines.is_empty():
		var ok_l := _UI.lbl(col, "", 0, null, false, &"", "EligibilitySummary")
		ok_l.text = (
			_t("ui.achievements.eligibility.all_ok")
			if (can_normal and can_one_life and can_trib)
			else (
				_t("ui.achievements.eligibility.normal_ok") if can_normal else _t("ui.achievements.eligibility.blocked")
			)
		)
		ok_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ok_l.add_theme_color_override(
			&"font_color", RosewoodTheme.SEMANTIC_GOOD_PAPER if can_normal else Illustrated.CINNABAR
		)
	else:
		for i in reason_lines.size():
			_UI.wlbl(
				col,
				"• " + reason_lines[i],
				0,
				Illustrated.CINNABAR if (not can_normal or reason_lines[i].contains("blocked")) else Illustrated.GILT,
				&"",
				"EligibilityReason_%d" % i
			)
	var elig_s: String = _t("ui.achievements.elig.eligible")
	var blk_s: String = _t("ui.achievements.elig.blocked")
	var blk_unavail_s: String = _t("ui.achievements.elig.blocked_unavailable")
	var on_s: String = _t("ui.achievements.elig.on")
	var off_s: String = _t("ui.achievements.elig.off")
	var tip_lines: Array[String] = [
		_t("ui.achievements.elig_line.normal", {"status": elig_s if can_normal else blk_s}),
		_t("ui.achievements.elig_line.one_life", {"status": elig_s if can_one_life else blk_unavail_s}),
		_t("ui.achievements.elig_line.tribulation", {"status": elig_s if can_trib else blk_s}),
	]
	for rline in reason_lines:
		tip_lines.append(rline)
	banner.accessibility_name = (
		"%s: %s"
		% [
			_t("ui.achievements.eligibility.title"),
			" ".join(reason_lines) if not reason_lines.is_empty() else _t("ui.achievements.eligibility.all_ok")
		]
	)
	(
		TooltipLayer
		. set_tip(
			banner,
			{
				"title": _t("ui.achievements.eligibility.title"),
				"fact":
				_t(
					"ui.achievements.elig_fact",
					{
						"normal": on_s if can_normal else off_s,
						"one_life": on_s if can_one_life else off_s,
						"trib": on_s if can_trib else off_s
					}
				),
				"summary": _t("ui.achievements.badge_only"),
				"lines": tip_lines,
			}
		)
	)


func _build_achievement_card(
	parent: Control,
	e: Dictionary,
	cid: String,
	cname: String,
	profile_tiers: Array,
	seen_alpha: float,
	known_alpha: float,
	can_normal: bool,
	can_one_life: bool,
	can_trib: bool
) -> void:
	var aid: String = str(e.get("id", ""))
	var ename: String = _resolve_ach_field(aid, "name", e, "vi", str(e.get("name", aid)))
	var edesc: String = _resolve_ach_field(aid, "desc", e, "en", str(e.get("desc", "")))
	var is_earned: bool = bool(e.get("earned", false))
	var is_one_life: bool = bool(e.get("one_life", false))
	var req_trib: bool = bool(e.get("requires_tribulation", false))
	var life_str: String = str(e.get("life", ""))
	var year_n: int = int(e.get("year", 0))
	var age_n: int = int(e.get("age", 0))
	var prog_text: String = str(e.get("progress_text", ""))
	var badge_tex: Texture2D = (
		Illustrated.tex(EARNED_ICON_PATH) if is_earned else UiSymbols.tex("badge_lock_brass")
	)
	var status_txt: String = (
		_ui_text("ui.achievements.status.earned") if is_earned else _ui_text("ui.achievements.status.locked")
	)
	var card_parts: Dictionary = Illustrated.icon_entry_card(
		parent,
		badge_tex,
		ename,
		status_txt,
		KNOWN_PILL_BG if is_earned else SEEN_PILL_BG,
		edesc,
		"",
		40.0 if compact else DEFAULT_ENTRY_ICON_PX
	)
	var card: PanelContainer = card_parts["card"] as PanelContainer
	var col: VBoxContainer = card_parts["body_col"] as VBoxContainer
	var title_lbl: Label = card_parts["title_label"] as Label
	var badge_panel: PanelContainer = card_parts["badge"] as PanelContainer
	var icon_rect: TextureRect = card_parts["icon_rect"] as TextureRect
	card.name = "Achievement_" + aid
	card.focus_mode = Control.FOCUS_ALL
	card.set_meta(&"entry_id", aid)
	card.set_meta(&"entry_level", CodexStore.LEVEL_KNOWN if is_earned else CodexStore.LEVEL_SEEN)
	title_lbl.name = "AchievementName"
	var body_lbl_node: Node = col.get_node_or_null("BodyLabel")
	if body_lbl_node != null:
		body_lbl_node.name = "AchievementDesc"
	var sock: PanelContainer = icon_rect.get_parent() as PanelContainer
	if sock != null:
		sock.name = "EarnedBadgeIcon" if is_earned else "LockedMarker"
		if is_earned and badge_tex == null:
			sock.set_meta(&"placeholder", true)
		elif not is_earned:
			sock.add_theme_stylebox_override(&"panel", _UI.sb(Color("#2B1C12"), Illustrated.BRASS_DIM, 1, 3, 2.0))
	var card_sb := Illustrated.recess(
		Illustrated.PAPER if is_earned else Illustrated.PAPER_TILE,
		Illustrated.BRASS if is_earned else Illustrated.BRASS_DIM,
		2 if is_earned else 1,
		0.0,
		3
	)
	card_sb.content_margin_left = 8.0
	card_sb.content_margin_right = 8.0
	card_sb.content_margin_top = 5.0 if compact else 6.0
	card_sb.content_margin_bottom = 5.0 if compact else 6.0
	card_sb.border_width_bottom = 2
	card.add_theme_stylebox_override(&"panel", card_sb)
	card.modulate = Color(1.0, 1.0, 1.0, known_alpha)
	card.self_modulate = Color(1.0, 1.0, 1.0, known_alpha if is_earned else seen_alpha)
	if not is_earned:
		if icon_rect != null:
			icon_rect.modulate = Color(1.0, 1.0, 1.0, 0.72)
		if sock != null:
			sock.self_modulate = Color(1.0, 1.0, 1.0, 0.78)
		title_lbl.add_theme_color_override(&"font_color", SEEN_INK)
		if body_lbl_node is Label:
			(body_lbl_node as Label).add_theme_color_override(&"font_color", SEEN_INK)
	if badge_panel != null:
		badge_panel.modulate = Color.WHITE
	var status_l: Label = _decorate_state_pill_with_seal(
		badge_panel,
		UiSymbols.ornament_texture("seal_jade" if is_earned else "seal_vermilion"),
		"EarnedStatus"
	)
	var title_row: HBoxContainer = title_lbl.get_parent() as HBoxContainer
	var ribbons := _UI.hbox(null, 4, "AchievementRibbons")
	ribbons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if is_one_life:
		var ol_blocked: bool = not is_earned and not can_one_life
		_add_sealed_pill(
			ribbons,
			_ui_text("ui.achievements.ribbon.one_life"),
			Color("#4A191B") if ol_blocked else Color("#2A1A12"),
			Illustrated.CINNABAR if ol_blocked else Illustrated.BRASS,
			Illustrated.BONE,
			UiSymbols.tex("badge_lock_brass" if ol_blocked else "achievement_earned"),
			"RibbonOneLife"
		)
	if req_trib:
		var tr_blocked: bool = not is_earned and not can_trib
		_add_sealed_pill(
			ribbons,
			_ui_text("ui.achievements.ribbon.tribulation"),
			Color("#4A191B") if tr_blocked else Color("#24202C"),
			Illustrated.CINNABAR if tr_blocked else Illustrated.BRASS,
			Illustrated.BONE,
			UiSymbols.tex("badge_lock_brass") if tr_blocked else DaoWayIcons.atlas_texture("start_loi_start"),
			"RibbonTribulation"
		)
	if title_row != null:
		title_row.add_child(ribbons)
		if badge_panel != null and badge_panel.get_parent() == title_row:
			title_row.move_child(ribbons, badge_panel.get_index())
	if is_earned:
		var earned_meta := _UI.wlbl(
			col,
			_ui_text(
				"ui.achievements.earned_meta",
				{"life": life_str if life_str != "" else _t("ui.common.unknown"), "year": year_n, "age": age_n}
			),
			12,
			Illustrated.GILT,
			&"RowLabel",
			"AchievementEarnedMeta"
		)
		_UI.apply_surface_ink(earned_meta, &"paper", true)
	if aid == "ngu_can_hoa_than" or str(e.get("progress_key", "")) == "ui.achievements.progress.root_tier_mastery":
		var pparams: Dictionary = Dictionary(e.get("progress_params", {}))
		var req_tiers: Array = Array(pparams.get("required_tiers", [1, 2, 3, 4, 5]))
		if req_tiers.is_empty():
			req_tiers = [1, 2, 3, 4, 5]
		var earned_tiers_raw: Array = Array(pparams.get("earned_tiers", profile_tiers))
		var earned_set: Dictionary = {}
		for t in earned_tiers_raw:
			earned_set[int(t)] = true
		var pips_row := _UI.hbox(col, 6, "RootTierPips_" + aid)
		var completed_n: int = 0
		for t in req_tiers:
			var ti: int = int(t)
			var done_t: bool = earned_set.has(ti)
			if done_t:
				completed_n += 1
			var pip := _UI.panel(
				pips_row,
				Illustrated.box(
					Color("#5E4316") if done_t else Color("#CFC09A"),
					Illustrated.BRASS if done_t else Illustrated.BRASS_DIM,
					1,
					2.0,
					3
				),
				"TierPip_%d" % ti
			)
			pip.custom_minimum_size = Vector2(28, 22)
			pip.set_meta(&"completed", done_t)
			_UI.ctl(
				_UI.lbl(pip, str(ti), 13, Illustrated.BONE if done_t else Color(Illustrated.INK, 0.70)),
				{"halign": HORIZONTAL_ALIGNMENT_CENTER, "valign": VERTICAL_ALIGNMENT_CENTER}
			)
			TooltipLayer.set_tip(
				pip,
				{
					"title": _t("ui.achievements.root_tier.title", {"n": ti}),
					"fact":
					_t("ui.achievements.root_tier.completed") if done_t else _t("ui.achievements.root_tier.remaining"),
					"summary": _t("ui.achievements.root_tier.summary", {"n": ti})
				}
			)
		_UI.lbl(
			pips_row,
			_t("ui.achievements.tier_progress", {"earned": completed_n, "total": req_tiers.size()}),
			0,
			Illustrated.GILT,
			false,
			&"RowLabel",
			"TierProgressLabel"
		)
	var tip_lines: Array[String] = []
	if is_earned:
		tip_lines.append(
			_t(
				"ui.achievements.earned_meta",
				{"life": life_str if life_str != "" else _t("ui.common.unknown"), "year": year_n, "age": age_n}
			)
		)
	else:
		if not can_normal:
			tip_lines.append(_t("ui.achievements.tip.no_normal"))
		elif is_one_life and not can_one_life:
			tip_lines.append(_t("ui.achievements.tip.no_one_life"))
		if req_trib and not can_trib:
			tip_lines.append(_t("ui.achievements.tip.no_tribulation"))
	if prog_text != "":
		tip_lines.append(prog_text)
	tip_lines.append(_ui_text("ui.achievements.badge_only"))
	var status_fact: String = status_l.text if status_l != null else status_txt
	var fact_parts: PackedStringArray = PackedStringArray([status_fact])
	if is_one_life:
		fact_parts.append(_ui_text("ui.achievements.ribbon.one_life"))
	if req_trib:
		fact_parts.append(_ui_text("ui.achievements.ribbon.tribulation"))
	_UI.ctl(
		card,
		{
			"a11y": "%s, %s. %s" % [ename, ", ".join(fact_parts), edesc],
			"tip": {"title": ename, "fact": " · ".join(fact_parts), "summary": edesc, "lines": tip_lines}
		}
	)
	var search_blob: String = (
		"%s %s %s %s %s %s %s"
		% [
			ename,
			edesc,
			cname,
			cid,
			life_str,
			"one life nhat sinh" if is_one_life else "",
			"tribulation thien kiep" if req_trib else ""
		]
	)
	_entry_rows.append([card, TextNorm.fold(search_blob)])


static func _add_sealed_pill(
	parent: Control,
	text: String,
	bg: Color,
	edge: Color,
	fg: Color,
	icon_tex: Texture2D = null,
	node_name: String = "",
	label_name: String = ""
) -> PanelContainer:
	var p := _UI.panel(parent, _UI.sb(bg, edge, 1, 3, 6.0, 2.0), node_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _UI.hbox(p, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_tex != null:
		var ic: TextureRect = _UI.tex_rect(row, icon_tex, Vector2(13, 13), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.lbl(row, text, 12, fg, false, &"", label_name)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


static func _decorate_state_pill_with_seal(
	badge_panel: PanelContainer, seal_tex: Texture2D, label_name: String
) -> Label:
	if badge_panel == null:
		return null
	var existing_lbl: Label = badge_panel.get_node_or_null("StatePillLabel") as Label
	if existing_lbl == null:
		return null
	existing_lbl.name = label_name
	if seal_tex == null:
		return existing_lbl
	badge_panel.remove_child(existing_lbl)
	var row := _UI.hbox(badge_panel, 4, "StatePillRow")
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic: TextureRect = _UI.tex_rect(
		row, seal_tex, Vector2(13, 13), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "StateSealIcon"
	)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	existing_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(existing_lbl)
	return existing_lbl


static func _set_btn_icon_tex(b: Button, t: Texture2D, px: int = 16) -> void:
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)
		b.add_theme_constant_override(&"h_separation", 6)


static func _first_tex(paths: Array[String]) -> Texture2D:
	for p in paths:
		if p != "" and ResourceLoader.exists(p):
			var loaded: Texture2D = Illustrated.tex(p)
			if loaded != null:
				return loaded
	return null


static func _square_if_portrait(t: Texture2D) -> Texture2D:
	if t != null and t.get_height() > t.get_width():
		return Illustrated.top_crop_square(t)
	return t


static func _book_icon_tex(bid: String) -> Texture2D:
	match bid:
		"recipes":
			return _first_tex(["res://assets/icons/items/pill_tu_khi_dan.png", "res://assets/icons/ui/win_inventory.png"])
		"variants":
			var dt: Texture2D = DaoWayIcons.atlas_texture("start_hon_don_start")
			return dt if dt != null else UiSymbols.tex("win_dao_do")
		"secrets":
			return UiSymbols.tex("bubble_explore")
		"cast":
			return UiSymbols.tex("win_character")
		"history":
			return UiSymbols.tex("win_news")
		"techniques":
			return _first_tex(["res://assets/icons/items/cong_phap_kim.png", "res://assets/icons/ui/win_wiki.png"])
		"items":
			return _first_tex(["res://assets/icons/items/artifact_phi_kiem.png", "res://assets/icons/ui/win_inventory.png"])
		"beasts":
			return UiSymbols.tex("win_beasts")
		"herbs":
			return _first_tex(["res://assets/icons/items/herb_ngung_khi_thao.png", "res://assets/icons/trade_goods/class_herb1.png"])
		"lives":
			return UiSymbols.tex("badge_star_dao")
		"achievements":
			return Illustrated.tex(EARNED_ICON_PATH)
	return UiSymbols.tex("win_codex")


static func _ach_cat_icon_tex(cid: String) -> Texture2D:
	match cid:
		"realms_roots":
			return UiSymbols.tex("realm_truc_co")
		"crafts_abode":
			return _first_tex(["res://assets/icons/buildings/artifact_forge.png", "res://assets/icons/ui/win_abode.png"])
		"combat_rankings":
			return UiSymbols.tex("badge_combat_jian")
		"world_ties":
			return UiSymbols.tex("win_relationships")
		"dao_do_builds":
			return UiSymbols.tex("win_dao_do")
		"one_life_prestige":
			return Illustrated.tex(EARNED_ICON_PATH)
	return Illustrated.tex(EARNED_ICON_PATH)


static func _ensure_named_beast_portraits() -> void:
	if _named_beast_portraits_loaded:
		return
	_named_beast_portraits_loaded = true
	var lt_cfg: Dictionary = {}
	var fb: FileAccess = FileAccess.open("res://assets/data/creatures_linh_thu.json", FileAccess.READ)
	if fb != null:
		var parsed_lt: Variant = JSON.parse_string(fb.get_as_text())
		if parsed_lt is Dictionary:
			lt_cfg = parsed_lt as Dictionary
	var fams: Dictionary = lt_cfg.get("beast_families", {}) if lt_cfg.get("beast_families", {}) is Dictionary else {}
	var fw: FileAccess = FileAccess.open("res://assets/data/world_history.json", FileAccess.READ)
	if fw == null:
		return
	var parsed_wh: Variant = JSON.parse_string(fw.get_as_text())
	if not (parsed_wh is Dictionary):
		return
	var beasts_v: Variant = (parsed_wh as Dictionary).get("beasts", [])
	if not (beasts_v is Array):
		return
	for b in beasts_v as Array:
		if not (b is Dictionary):
			continue
		var bd: Dictionary = b as Dictionary
		var bk: String = str(bd.get("key", "")).strip_edges().to_lower().replace("-", "_")
		if bk == "":
			continue
		var resolved_p: String = str(bd.get("portrait_path", "")).strip_edges()
		if resolved_p == "":
			var tags: Array = Array(bd.get("tags", [])) if bd.get("tags", []) is Array else []
			var fid: String = CompanionRules.infer_family(lt_cfg, tags)
			if fid != "":
				var fdef_v: Variant = fams.get(fid, {})
				if fdef_v is Dictionary:
					resolved_p = str((fdef_v as Dictionary).get("portrait_path", "")).strip_edges()
				if resolved_p == "":
					resolved_p = "res://assets/portraits/beasts/family_%s.webp" % fid
		if resolved_p != "":
			_named_beast_portraits[bk] = resolved_p


static func _resolve_entry_art(book_id: String, e: Dictionary) -> Texture2D:
	var eid: String = str(e.get("id", "")).strip_edges()
	var slug: String = eid.to_lower().replace("-", "_")
	var src_dom: String = str(e.get("source_domain", "")).strip_edges()
	match book_id:
		Codex.BOOK_BEASTS:
			if eid.begins_with("family:"):
				var fid: String = eid.substr(7).strip_edges().to_lower().replace("-", "_")
				var ft: Texture2D = _first_tex(["res://assets/portraits/beasts/family_%s.webp" % fid])
				if ft != null:
					return _square_if_portrait(ft)
			elif eid.begins_with("insect:"):
				var sid: String = eid.substr(7).strip_edges().to_lower().replace("-", "_")
				var it: Texture2D = _first_tex(["res://assets/icons/insects/%s.png" % sid])
				if it != null:
					return it
			else:
				var probe_paths: Array[String] = [
					"res://assets/portraits/beasts/%s.webp" % slug,
					"res://assets/portraits/beasts/family_%s.webp" % slug,
				]
				var explicit_p: String = str(e.get("portrait_path", "")).strip_edges()
				if explicit_p != "":
					probe_paths.append(explicit_p)
				var entry_fid: String = str(e.get("family_id", "")).strip_edges().to_lower().replace("-", "_")
				if entry_fid != "":
					probe_paths.append("res://assets/portraits/beasts/family_%s.webp" % entry_fid)
				_ensure_named_beast_portraits()
				var mapped_p: String = str(_named_beast_portraits.get(slug, ""))
				if mapped_p != "":
					probe_paths.append(mapped_p)
				var bt: Texture2D = _first_tex(probe_paths)
				if bt != null:
					return _square_if_portrait(bt)
			return UiSymbols.tex("win_beasts")
		Codex.BOOK_CAST:
			var ct: Texture2D = _first_tex(["res://assets/portraits/cast/%s.webp" % slug])
			if ct != null:
				return _square_if_portrait(ct)
			return UiSymbols.tex("win_character")
		Codex.BOOK_RECIPES:
			if eid.begins_with("phu_bao_t") or e.has("pb_tier"):
				var pbt: Texture2D = _first_tex(["res://assets/icons/items/talisman_phu_bao.png"])
				if pbt != null:
					return pbt
			var rt: Texture2D = _first_tex([
				"res://assets/icons/items/pill_%s.png" % eid,
				"res://assets/icons/items/talisman_%s.png" % eid,
				"res://assets/icons/items/artifact_%s.png" % eid,
				"res://assets/icons/items/%s.png" % eid,
				"res://assets/icons/wards/ward_%s.png" % slug,
			])
			if rt != null:
				return rt
			if src_dom == "crafting_formations":
				return _first_tex([
					"res://assets/icons/items/diagram_manual.png",
					"res://assets/icons/buildings/formation_hall.png",
				])
			return _book_icon_tex(book_id)
		Codex.BOOK_ITEMS:
			var item_t: Texture2D = _first_tex([
				"res://assets/icons/items/named_%s.png" % eid,
				"res://assets/icons/items/treasure_%s.png" % eid,
				"res://assets/icons/items/artifact_%s.png" % eid,
				"res://assets/icons/items/%s.png" % eid,
				"res://assets/icons/trade_goods/%s.png" % slug,
			])
			if item_t != null:
				return item_t
			return _book_icon_tex(book_id)
		Codex.BOOK_HERBS:
			var ht: Texture2D = _first_tex([
				"res://assets/icons/items/herb_%s.png" % eid,
				"res://assets/icons/items/herb_%s.png" % slug,
				"res://assets/icons/trade_goods/%s.png" % slug,
				"res://assets/icons/trade_goods/class_herb1.png",
			])
			if ht != null:
				return ht
			return _book_icon_tex(book_id)
		Codex.BOOK_TECHNIQUES:
			var tt: Texture2D = _first_tex([
				"res://assets/icons/techniques/tech_%s.png" % slug,
				"res://assets/icons/techniques/%s.png" % slug,
				"res://assets/icons/arts/art_%s.png" % slug,
			])
			if tt != null:
				return tt
			for el in ["kim", "moc", "thuy", "hoa", "tho"]:
				if slug.contains(el):
					var et: Texture2D = _first_tex(["res://assets/icons/items/cong_phap_%s.png" % el])
					if et != null:
						return et
			var dwt: Texture2D = DaoWayIcons.icon_texture({"id": slug, "category": "arts"})
			return dwt if dwt != null else _book_icon_tex(book_id)
		Codex.BOOK_VARIANTS:
			var vt: Texture2D = DaoWayIcons.icon_texture({"id": slug, "element": slug, "category": "element"})
			return vt if vt != null else _book_icon_tex(book_id)
		Codex.BOOK_SECRETS:
			var skind: String = str(e.get("secret_kind", "")).strip_edges().to_lower()
			match skind:
				"abode":
					return _first_tex([
						"res://assets/icons/ui/bubble_abode.png",
						"res://assets/icons/buildings/meditation_chamber.png",
					])
				"rare herb patch":
					return _first_tex([
						"res://assets/icons/trade_goods/class_herb2.png",
						"res://assets/icons/items/herb_ngung_khi_thao.png",
					])
				"pocket vein", "hidden spring":
					return _first_tex([
						"res://assets/icons/buildings/qi_channel.png",
						"res://assets/icons/items/treasure_tay_tran_linh_tuyen.png",
					])
				"buried cache":
					return _first_tex([
						"res://assets/icons/items/treasure_dao_an.png",
						"res://assets/icons/trade_goods/class_special1.png",
					])
				"blessed_large", "blessed_small":
					return _first_tex([
						"res://assets/icons/buildings/gathering_array.png",
						"res://assets/icons/ui/win_places.png",
					])
				"ruin", "secret_realm":
					return _first_tex([
						"res://assets/illustrations/great_projects/ho_thanh_dai_tran.png",
						"res://assets/icons/ui/bubble_explore.png",
					])
			return UiSymbols.tex("bubble_explore")
		Codex.BOOK_HISTORY:
			return _first_tex([
				"res://assets/icons/ui/win_news.png",
				"res://assets/ui/ornaments/seal_vermilion.png",
			])
	return _book_icon_tex(book_id)


static func _resolve_life_realm_index(life: Dictionary, realm_str: String) -> int:
	if life.has("realm_index"):
		return clampi(int(life.get("realm_index", 0)), 0, 4)
	var rid: String = UiSymbols.realm_id_from_text(realm_str)
	if rid != "":
		var idx: int = UiSymbols.REALM_IDS.find(rid)
		if idx >= 0:
			return idx
	return 0


static func _collect_eligibility_reasons(elig: Dictionary, loc_override: Loc = null) -> Array[String]:
	var out: Array[String] = []
	var raw_entries: Array = Array(elig.get("reason_entries", []))
	var raw_reasons: Array = Array(elig.get("reasons", []))
	if not raw_entries.is_empty():
		for i in raw_entries.size():
			var item: Variant = raw_entries[i]
			var fallback: String = str(raw_reasons[i]) if i < raw_reasons.size() else ""
			if item is Dictionary:
				var rkey: String = str((item as Dictionary).get("reason_key", ""))
				var mapped: String = _map_reason_key(
					rkey, Dictionary((item as Dictionary).get("params", {})), fallback, loc_override
				)
				if mapped != "":
					out.append(mapped)
			elif fallback != "":
				out.append(fallback)
		return out
	for r in raw_reasons:
		var s: String = str(r).strip_edges()
		if s != "":
			out.append(s)
	return out


static func _map_reason_key(
	reason_key: String, params: Dictionary, fallback: String, loc_override: Loc = null
) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var lookup_key: String = reason_key.replace("ui.achievements.eligibility.", "ui.achievements.reason.")
	if l != null and l.has_key(lookup_key):
		return l.t(lookup_key, params)
	if l != null and l.has_key(reason_key):
		return l.t(reason_key, params)
	return fallback if fallback != "" else reason_key


func _resolve_ach_field(
	record_id: String, field: String, base_rec: Dictionary, base_locale: String, fallback: String
) -> String:
	var l: Loc = _loc()
	if l != null and not record_id.is_empty():
		var resolved: String = l.resolve_data("meta_achievements", record_id, field, base_rec, base_locale)
		if not resolved.is_empty() and not resolved.begins_with("[MISSING:"):
			return resolved
	return fallback


func _ui_text(key: String, params: Dictionary = {}) -> String:
	return _t(key, params)


func _resolve_book(v: Dictionary) -> String:
	var books: Array = Array(v.get("books", []))
	if _selected_book != "" and _has_book(v, _selected_book):
		return _selected_book
	if not books.is_empty() and books[0] is Dictionary:
		return str(books[0].get("id", FALLBACK_BOOK_ORDER[0]))
	return FALLBACK_BOOK_ORDER[0]


func _has_book(v: Dictionary, bid: String) -> bool:
	for b in Array(v.get("books", [])):
		if b is Dictionary and str(b.get("id", "")) == bid:
			return true
	if bid == "achievements" and v.has("achievements") and v["achievements"] is Dictionary:
		return true
	var by_book: Dictionary = Dictionary(v.get("by_book", {}))
	return by_book.has(bid)


func _book_payload(v: Dictionary, bid: String) -> Dictionary:
	var by_book: Dictionary = Dictionary(v.get("by_book", {}))
	if by_book.has(bid) and by_book[bid] is Dictionary:
		return Dictionary(by_book[bid])
	for b in Array(v.get("books", [])):
		if b is Dictionary and str(b.get("id", "")) == bid:
			return b
	return {"id": bid, "name": bid, "effect": "", "seen": 0, "known": 0, "total": 0, "entries": []}


func _book_count_summary(bid: String, seen_n: int, known_n: int, total_n: int, earned_n: int = 0) -> String:
	if bid == "achievements":
		return _ui_text("ui.codex.book.achievements.counts", {"earned": earned_n, "total": total_n})
	if bid == "lives":
		return _t("ui.codex.lives_recorded", {"p0": total_n})
	return _t("ui.codex.known_seen_total", {"p0": known_n, "p1": seen_n, "p2": total_n})


func _on_search(text: String) -> void:
	var q: String = TextNorm.fold(text.strip_edges())
	var hit: int = 0
	var known_alpha: float = float(Dictionary(cfg.get("codex", {})).get("known_alpha", KNOWN_INK_ALPHA))
	for r in _entry_rows:
		var ctrl: Control = r[0] as Control
		var m: bool = q == "" or str(r[1]).contains(q)
		ctrl.modulate.a = known_alpha if m else (known_alpha * 0.35)
		hit += 1 if m else 0
	_count.text = "" if q == "" else _t("ui.codex.matches", {"p0": hit})
	_count.visible = _count.text != ""


func _is_text_input_active() -> bool:
	return InputGuards.is_text_input_active(get_viewport())


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_F and _search.is_inside_tree():
			_search.grab_focus()
			get_viewport().set_input_as_handled()
			return
		if _is_text_input_active():
			return
	super._unhandled_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c in [_search, _count]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()
