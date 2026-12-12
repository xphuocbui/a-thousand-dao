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
const KNOWN_INK_ALPHA := 1.0
const DEFAULT_NAV_WIDTH := 270
const EARNED_ICON_PATH := "res://assets/icons/ui/achievement_earned.png"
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
	_build_header(v, books)
	var ground: VBoxContainer = Illustrated.ground(body)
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
	_UI.wlbl(bar, footer_txt, 0, null, &"RowLabel", "", true)
	_on_search(_search.text)


func _build_header(v: Dictionary, books: Array) -> void:
	var summary := _UI.lbl(null, "", 0, null, false, &"", "CodexSummary")
	var summary_text: String = _t(
		"ui.codex.codex_thien_thu_d_knowledge_entries_d_lives",
		{"p0": int(v.get("total_entries", 0)), "p1": int(v.get("lives_count", 0))}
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
	summary.text = summary_text
	summary.theme_type_variation = &"RowLabel"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	TooltipLayer.set_tip(
		summary,
		{
			"title": _codex_root_title(),
			"summary": _t("ui.codex.entries_are_written_the_moment_they_are_disc")
		}
	)
	header.add_child(summary)
	if str(v.get("playthrough_mode", "")) == KarmicRules.MODE_CONTINUE:
		var acc_k: int = int(v.get("accrued_karma_this_life", 0))
		var bank_k: int = int(v.get("karma", 0))
		var k_new: int = int(v.get("k_new_this_life", 0))
		var k_per: int = maxi(1, int(v.get("known_per_karma", 6)))
		var k_row := _UI.hbox(header, 6, "CodexKarmaRow")
		var k_pill := _UI.icon_pill(
			k_row,
			"sym_karma",
			_t("ui.codex.accrued_karma_pill", {"p0": acc_k}),
			Color("#352714"),
			Illustrated.BRASS,
			Color("#F7E0A3"),
			12,
			14
		)
		k_pill.name = "CodexKarmaPill"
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
		header.add_theme_constant_override(&"separation", 3)
		var tabs := _UI.hflow(null, 4, 2, "CompactBookTabs")
		for b in books:
			if not (b is Dictionary):
				continue
			tabs.add_child(_make_book_button(b, true))
		header.add_child(tabs)
	_search.placeholder_text = _t("ui.codex.search_this_book_ctrl_f")
	_search.accessibility_name = _t("ui.codex.search_this_codex_book")
	if compact:
		_search.custom_minimum_size = Vector2(0, 28)
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	header.add_child(_search)
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	header.add_child(_count)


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
		box.add_child(_make_book_button(b, false))


func _make_book_button(b: Dictionary, is_compact: bool) -> Button:
	var bid: String = str(b.get("id", ""))
	var bname: String = _book_display_name(bid, str(b.get("name", bid)))
	var seen_n: int = int(b.get("seen", 0))
	var known_n: int = int(b.get("known", 0))
	var earned_n: int = int(b.get("earned", 0))
	var total_n: int = int(b.get("total", seen_n + known_n))
	var active: bool = bid == _selected_book
	var btn := _UI.btn(null, "", Callable(), "Book_" + bid, &"CommitButton" if active else &"TextButton")
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_set_btn_icon(btn, _book_icon_id(bid), 14 if is_compact else 16)
	var count_str: String = ""
	if bid == "achievements":
		count_str = "%d/%d" % [earned_n, total_n]
	elif bid == "lives":
		count_str = "%d" % total_n
	else:
		count_str = "%d/%d" % [known_n, total_n]
	if is_compact:
		btn.text = "%s (%s)" % [bname, count_str]
		_UI.ctl(btn, {"fs": 13, "min": Vector2(0, 26)})
	else:
		btn.text = ("%s%s  [%s]" % ["▸ " if active else "", bname, count_str])
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size.x = 0.0
	var count_summary: String = _book_count_summary(bid, seen_n, known_n, total_n, earned_n)
	btn.accessibility_name = "%s, %s" % [bname, count_summary]
	var tip_summary: String = _resolve_book_effect(bid, str(b.get("effect", "")))
	if bid == "achievements" and tip_summary == "":
		tip_summary = _ui_text("ui.codex.book.achievements.summary")
	TooltipLayer.set_tip(btn, {"title": bname, "fact": count_summary, "summary": tip_summary})
	btn.pressed.connect(func(): select_book(bid))
	return btn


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
	var box: VBoxContainer = section_in(parent, "book_header", bname, true, _book_icon_id(bid))
	box.get_parent().name = "BookHeader"
	var effect_txt: String = _resolve_book_effect(bid, str(book_data.get("effect", "")))
	if effect_txt != "":
		_UI.wlbl(box, _t("ui.codex.effect", {"p0": effect_txt}), 0, Illustrated.INK, &"", "BookEffect")
	var seen_n: int = int(book_data.get("seen", 0))
	var known_n: int = int(book_data.get("known", 0))
	var total_n: int = int(book_data.get("total", seen_n + known_n))
	_UI.lbl(box, _book_count_summary(bid, seen_n, known_n, total_n), 0, null, false, &"RowLabel", "BookCounts")


func _build_knowledge_entries(parent: Control, book_data: Dictionary) -> void:
	var bid: String = str(book_data.get("id", _selected_book))
	var entries: Array = Array(book_data.get("entries", []))
	var box: VBoxContainer = section_in(
		parent, "entries", _t("ui.codex.entries", {"p0": entries.size()}), true, _book_icon_id(bid)
	)
	box.get_parent().name = "Entries"
	if entries.is_empty():
		var empty_l := line(_t("ui.codex.no_entries_recorded_in_this_book_yet"), box)
		empty_l.name = "EmptyNotice"
		return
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
		var effect_txt: String = _resolve_book_effect(bid, str(e.get("effect", book_data.get("effect", ""))))
		var card := _UI.panel(null, null, "Entry_" + eid, true)
		card.focus_mode = Control.FOCUS_ALL
		card.set_meta(&"entry_id", eid)
		card.set_meta(&"entry_level", lv)
		# Visual ink-wash distinction: faint ink for seen, full ink for known (GDD Visual/Audio, AC-CK-19).
		card.add_theme_stylebox_override(
			"panel",
			Illustrated.box(
				Illustrated.PAPER if is_known else Illustrated.PAPER_TILE,
				Illustrated.BRASS if is_known else Illustrated.BRASS_DIM,
				2 if is_known else 1,
				8.0,
				2
			)
		)
		card.modulate = Color(1.0, 1.0, 1.0, known_alpha if is_known else seen_alpha)
		var col := _UI.vbox(card, 4)
		var top := _UI.hbox(col, 8)
		_UI.wlbl(top, title, 0, null, &"HeadingLabel", "EntryTitle", true)
		var badge_txt: String = _t("ui.codex.badge_known") if is_known else _t("ui.codex.badge_seen")
		var badge := _UI.lbl(
			top,
			badge_txt,
			0,
			RosewoodTheme.semantic_good_paper() if is_known else Color("#5E4F3D"),
			false,
			&"RowLabel",
			"LevelBadge"
		)
		if desc != "":
			_UI.wlbl(col, desc)
		var search_extra: String = ""
		if bid == Codex.BOOK_VARIANTS:
			var vline := _UI.wlbl(null, "", 0, null, &"", "VariantFormation_" + eid)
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
			search_extra += _append_cast_fates(col, eid, Array(e.get("fates", [])))
		if effect_txt != "":
			_UI.wlbl(
				col,
				_t("ui.codex.effect", {"p0": effect_txt}),
				0,
				Color(Illustrated.INK, 0.85),
				&"RowLabel",
				"EntryEffect"
			)
		var lore_txt: String = _resolve_entry_lore(bid, eid)
		if is_known and lore_txt != "":
			var lore_lbl := _UI.wlbl(col, lore_txt, 13, Color("#5B432A"), &"", "EntryLore")
			lore_lbl.modulate = Color(1.0, 1.0, 1.0, 0.92)
			search_extra += " " + lore_txt
		var first_year: int = int(e.get("first_year", 0))
		var first_life: String = str(e.get("first_life", ""))
		if first_year > 0 or first_life != "":
			_UI.lbl(
				col,
				_t(
					"ui.codex.first_recorded_year",
					{"p0": first_year, "p1": (" · " + first_life) if first_life != "" else ""}
				),
				0,
				Color(Illustrated.INK, 0.65),
				false,
				&"RowLabel"
			)
		var card_tip: Dictionary = {
			"title": title, "fact": badge.text, "summary": effect_txt if effect_txt != "" else desc
		}
		if is_known and lore_txt != "":
			card_tip["lore"] = lore_txt
		_UI.ctl(
			card,
			{
				"a11y": "%s, %s. %s" % [title, badge.text, desc],
				"tip": card_tip
			}
		)
		box.add_child(card)
		_entry_rows.append([card, TextNorm.fold(title + " " + desc + " " + lv + " " + search_extra)])


func _localize_knowledge_entry(bid: String, e: Dictionary) -> Dictionary:
	var eid: String = str(e.get("id", ""))
	var title: String = str(e.get("title", eid))
	var desc: String = str(e.get("desc", ""))
	var l: Loc = _loc()
	if l == null or eid == "":
		return {"title": title, "desc": desc}
	match bid:
		Codex.BOOK_HISTORY:
			if e.has("event_year"):
				title = _t("ui.codex.history.entry_title", {"id": eid, "year": int(e.get("event_year", 0))})
				var hist_txt: String = l.resolve_data("world_history", eid, "text", e, "vi")
				if not hist_txt.begins_with("[MISSING:"):
					desc = hist_txt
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
			return l.resolve_optional_data("items_named", entry_id, "lore")
		Codex.BOOK_TECHNIQUES:
			return l.resolve_optional_data("items_cong_phap", entry_id, "lore")
	return ""


func _append_secret_candidates(col: VBoxContainer, eid: String, is_known: bool, e: Dictionary) -> String:
	var cbox := _UI.vbox(col, 2, "Candidates_" + eid)
	if not is_known:
		var rum := _UI.wlbl(cbox, _t("ui.codex.heard_in_rumour_enter_this_hidden_place_to_r"))
		return rum.text

	# AC-CK-14: display ONLY authored candidate regions and candidate sites as rumours, never the rolled site.
	var reg_names: PackedStringArray = PackedStringArray()
	for r in Array(e.get("candidate_regions", [])):
		if r is Dictionary:
			var rn: String = str(r.get("region_name", ""))
			reg_names.append(rn if rn != "" else _t("ui.codex.region_n", {"p0": int(r.get("region_id", 0))}))
	var site_parts: PackedStringArray = PackedStringArray()
	for c in Array(e.get("candidates", [])):
		if c is Dictionary:
			var rn: String = str(c.get("region_name", ""))
			var tile: Array = Array(c.get("tile", []))
			var coord: String = "(%d, %d)" % [int(tile[0]), int(tile[1])] if tile.size() >= 2 else ""
			site_parts.append(
				"%s %s" % [rn if rn != "" else _t("ui.codex.region_n", {"p0": int(c.get("region_id", 0))}), coord]
			)
	var head_l := _UI.wlbl(
		cbox,
		_t(
			"ui.codex.candidate_regions_rumours_actual_site_varies",
			{"p0": ", ".join(reg_names) if not reg_names.is_empty() else _t("ui.codex.none_listed")}
		),
		0,
		null,
		&"RowLabel",
		"CandidateRegions_" + eid
	)
	var sites_text: String = ""
	if not site_parts.is_empty():
		var sl := _UI.wlbl(
			cbox, _t("ui.codex.candidate_sites", {"p0": " · ".join(site_parts)}), 0, null, &"", "CandidateSites_" + eid
		)
		sites_text = sl.text
	return head_l.text + " " + sites_text


func _append_cast_fates(col: VBoxContainer, eid: String, fates: Array) -> String:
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
		_UI.wlbl(fbox, "• " + txt)
		parts.append(txt)
	return " ".join(parts)


func _build_lives_entries(parent: Control, lives: Array) -> void:
	var box: VBoxContainer = section_in(parent, "lives", _t("ui.codex.lives_lived", {"p0": lives.size()}), true, "sym_karma")
	box.get_parent().name = "Entries"
	if lives.is_empty():
		var empty_l := line(_t("ui.codex.no_past_lives_recorded_yet"), box)
		empty_l.name = "EmptyNotice"
		return
	for i in lives.size():
		var raw: Variant = lives[i]
		if not (raw is Dictionary):
			continue
		var l: Dictionary = raw
		var card := _UI.panel(
			null, Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 10.0, 2), "Life_%d" % i, true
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
		var crest: Control = Illustrated.realm_crest(realm_idx, 36.0, true)
		crest.name = "LifeRealmCrest_%d" % i
		outer.add_child(crest)
		var col := _UI.vbox(outer, 4, "", true)
		var top := _UI.hbox(col, 8, "", true)
		_UI.wlbl(top, "#%d  %s" % [i + 1, name_str], 0, null, &"HeadingLabel", "", true)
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
		var mode_ic_tex: Texture2D = UiSymbols.tex("achievement_earned" if mode_id == "one_life" else "sym_karma")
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
				"sym_karma",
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
			0,
			null,
			&"",
			"LifeFacts_%d" % i
		)
		if epitaph_str != "":
			_UI.wlbl(col, "“%s”" % epitaph_str, 0, Color(Illustrated.INK, 0.9), &"", "LifeEpitaph_%d" % i)
		if chron_str != "":
			_UI.wlbl(col, chron_str, 0, null, &"RowLabel", "LifeChronicle_%d" % i)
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

	# (a) Profile completion header
	var hdr_box: VBoxContainer = section_in(
		parent, "achievements_header", _ui_text("ui.achievements.title"), true, "achievement_earned"
	)
	if compact:
		hdr_box.add_theme_constant_override(&"separation", 3)
	var hdr_panel: Control = hdr_box.get_parent() as Control
	hdr_panel.name = "AchievementsHeader"
	_UI.ctl(
		hdr_panel,
		{
			"fm": Control.FOCUS_ALL,
			"tip":
			{
				"title": _ui_text("ui.achievements.title"),
				"fact": _ui_text("ui.achievements.completion", {"earned": earned_n, "total": total_n, "pct": pct_str}),
				"summary": _ui_text("ui.achievements.header.tip")
			}
		}
	)
	var comp_row := _UI.hbox(hdr_box, 10)
	_UI.lbl(
		comp_row,
		_ui_text("ui.achievements.completion", {"earned": earned_n, "total": total_n, "pct": pct_str}),
		17 if compact else 20,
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
	var note_lbl := _UI.lbl(
		null, _ui_text("ui.achievements.badge_only"), 0, null, false, &"RowLabel", "AchievementsBadgeOnlyNote"
	)
	if compact:
		note_lbl.add_theme_font_size_override(&"font_size", 13)
	note_lbl.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.80))
	note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr_box.add_child(note_lbl)

	# (b) Active-life eligibility banner
	var elig: Dictionary = Dictionary(av.get("eligibility", {}))
	_build_eligibility_banner(parent, elig)

	# (c) Six grouped category sections
	var categories: Array = Array(av.get("categories", []))
	if categories.is_empty():
		var empty_l := line(_ui_text("ui.achievements.empty"), parent)
		empty_l.name = "EmptyAchievementsNotice"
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
		var cat_box: VBoxContainer = section_in(
			parent, "ach_cat_" + cid, "%s  (%d / %d)" % [cname, cearned, ctotal], true, _ach_cat_icon_id(cid)
		)
		cat_box.get_parent().name = "AchCategory_" + cid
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
	if birth_mode == "thien_dinh":
		pills.add_child(
			_make_pill(
				"PillBirth",
				_ui_text("ui.achievements.eligibility.fated"),
				RosewoodTheme.SEMANTIC_GOOD_BG,
				RosewoodTheme.SEMANTIC_GOOD_PAPER,
				RosewoodTheme.SEMANTIC_GOOD_PAPER,
				"sym_check_ok"
			)
		)
	elif birth_mode != "":
		pills.add_child(
			_make_pill(
				"PillBirth",
				_ui_text("ui.achievements.eligibility.self_made"),
				Color("#F2D4D0"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				"status_lock"
			)
		)
	else:
		pills.add_child(
			_make_pill(
				"PillBirth",
				_ui_text("ui.achievements.eligibility.no_active_life"),
				Illustrated.PAPER_TILE,
				Illustrated.SEPIA,
				Illustrated.INK,
				"status_warn"
			)
		)
	if cheated:
		pills.add_child(
			_make_pill(
				"PillCheated",
				_ui_text("ui.achievements.eligibility.cheated"),
				Color("#F2D4D0"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				"status_lock"
			)
		)
	if mode == "one_life":
		if death_reloaded:
			pills.add_child(
				_make_pill(
					"PillMode",
					_ui_text("ui.achievements.eligibility.death_reloaded"),
					Color("#F2D4D0"),
					Illustrated.CINNABAR,
					Illustrated.CINNABAR,
					"status_lock"
				)
			)
		elif can_one_life:
			pills.add_child(
				_make_pill(
					"PillMode",
					_ui_text("ui.achievements.eligibility.one_life_intact"),
					RosewoodTheme.SEMANTIC_GOOD_BG,
					RosewoodTheme.SEMANTIC_GOOD_PAPER,
					RosewoodTheme.SEMANTIC_GOOD_PAPER,
					"sym_check_ok"
				)
			)
		else:
			pills.add_child(
				_make_pill(
					"PillMode",
					_ui_text("ui.achievements.eligibility.one_life_blocked"),
					Color("#F2D4D0"),
					Illustrated.CINNABAR,
					Illustrated.CINNABAR,
					"status_lock"
				)
			)
	elif mode == "continue":
		pills.add_child(
			_make_pill(
				"PillMode",
				_ui_text("ui.achievements.eligibility.continue_mode"),
				Illustrated.PAPER_TILE,
				Illustrated.GILT,
				Illustrated.GILT,
				"status_warn"
			)
		)
	if not trib_on:
		pills.add_child(
			_make_pill(
				"PillTribulation",
				_ui_text("ui.achievements.eligibility.tribulation_off"),
				Color("#F2D4D0"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				"status_lock"
			)
		)
	elif birth_mode != "":
		pills.add_child(
			_make_pill(
				"PillTribulation",
				_ui_text("ui.achievements.eligibility.tribulation_on"),
				RosewoodTheme.SEMANTIC_GOOD_BG,
				RosewoodTheme.SEMANTIC_GOOD_PAPER,
				RosewoodTheme.SEMANTIC_GOOD_PAPER,
				"sym_check_ok"
			)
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
	var card := _UI.panel(null, null, "Achievement_" + aid, true)
	card.focus_mode = Control.FOCUS_ALL
	card.set_meta(&"entry_id", aid)
	card.set_meta(&"entry_level", CodexStore.LEVEL_KNOWN if is_earned else CodexStore.LEVEL_SEEN)
	card.add_theme_stylebox_override(
		&"panel",
		Illustrated.box(
			Illustrated.PAPER if is_earned else Illustrated.PAPER_TILE,
			Illustrated.BRASS if is_earned else Illustrated.BRASS_DIM,
			2 if is_earned else 1,
			8.0,
			2
		)
	)
	card.modulate = Color(1.0, 1.0, 1.0, known_alpha if is_earned else seen_alpha)
	var col := _UI.vbox(card, 4)
	var top := _UI.hbox(col, 8)
	if is_earned:
		top.add_child(_make_earned_badge_icon(22.0))
	else:
		top.add_child(_make_locked_badge_icon(22.0))
	_UI.wlbl(top, ename, 18, null, &"HeadingLabel", "AchievementName", true)
	var ribbons := _UI.hbox(top, 4, "AchievementRibbons")
	ribbons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if is_one_life:
		var ol_blocked: bool = not is_earned and not can_one_life
		ribbons.add_child(
			_make_pill(
				"RibbonOneLife",
				_ui_text("ui.achievements.ribbon.one_life"),
				Color("#4A191B") if ol_blocked else Color("#2A1A12"),
				Illustrated.CINNABAR if ol_blocked else Illustrated.BRASS,
				Illustrated.BONE,
				"status_lock" if ol_blocked else "achievement_earned"
			)
		)
	if req_trib:
		var tr_blocked: bool = not is_earned and not can_trib
		ribbons.add_child(
			_make_pill(
				"RibbonTribulation",
				_ui_text("ui.achievements.ribbon.tribulation"),
				Color("#4A191B") if tr_blocked else Color("#24202C"),
				Illustrated.CINNABAR if tr_blocked else Illustrated.BRASS,
				Illustrated.BONE,
				"status_lock" if tr_blocked else "sym_tribulation"
			)
		)
	var status_l := _UI.lbl(
		ribbons,
		_ui_text("ui.achievements.status.earned") if is_earned else _ui_text("ui.achievements.status.locked"),
		0,
		RosewoodTheme.SEMANTIC_GOOD_PAPER if is_earned else Color("#5E4F3D"),
		false,
		&"RowLabel",
		"EarnedStatus"
	)
	if edesc != "":
		_UI.wlbl(col, edesc, 0, null, &"", "AchievementDesc")
	if is_earned:
		_UI.wlbl(
			col,
			_ui_text(
				"ui.achievements.earned_meta",
				{"life": life_str if life_str != "" else "Unknown", "year": year_n, "age": age_n}
			),
			0,
			Illustrated.GILT,
			&"RowLabel",
			"AchievementEarnedMeta"
		)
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
	var fact_parts: PackedStringArray = PackedStringArray([status_l.text])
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
	parent.add_child(card)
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


static func _make_earned_badge_icon(size_px: float = 20.0) -> PanelContainer:
	var frame := _UI.panel(null, null, "EarnedBadgeIcon")
	_UI.ctl(frame, {"sfv": Control.SIZE_SHRINK_CENTER, "min": Vector2(size_px + 4.0, size_px + 4.0)})
	var sb := _UI.sb(RosewoodTheme.ELEMENT_CHIP_BG, Illustrated.BRASS, 1, 3, 2.0)
	frame.add_theme_stylebox_override(&"panel", sb)
	var icon_rect := TextureRect.new()
	_UI.ctl(icon_rect, {"mf": Control.MOUSE_FILTER_IGNORE, "min": Vector2(size_px, size_px)})
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var tex: Texture2D = Illustrated.tex(EARNED_ICON_PATH)
	if tex != null:
		icon_rect.name = "BadgeTexture"
		icon_rect.texture = tex
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	else:
		icon_rect.name = "BadgePlaceholder"
		icon_rect.texture = PlaceholderArt.texture()
		icon_rect.stretch_mode = TextureRect.STRETCH_TILE
		frame.set_meta(&"placeholder", true)
	frame.add_child(icon_rect)
	return frame


static func _make_locked_badge_icon(size_px: float = 22.0) -> PanelContainer:
	var frame := _UI.panel(null, null, "LockedMarker")
	_UI.ctl(frame, {"sfv": Control.SIZE_SHRINK_CENTER, "min": Vector2(size_px + 4.0, size_px + 4.0)})
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override(&"panel", _UI.sb(Color("#C9B78E"), Color(Illustrated.SEPIA, 0.85), 1, 3, 2.0))
	var lock_tex: Texture2D = UiSymbols.tex("status_lock")
	if lock_tex != null:
		var icon_rect: TextureRect = _UI.tex_rect(
			frame, lock_tex, Vector2(size_px, size_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "LockedTexture"
		)
		icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.modulate = Color(0.95, 0.90, 0.82, 0.90)
	return frame


static func _make_pill(
	node_name: String, text: String, bg: Color, edge: Color, fg: Color, icon_id: String = ""
) -> PanelContainer:
	if icon_id != "":
		return _UI.icon_pill(null, icon_id, text, bg, edge, fg, 12, 14, node_name)
	return _UI.pill(text, bg, edge, fg, 12, 6.0, 2.0, &"", node_name)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 16) -> void:
	if sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)
		b.add_theme_constant_override(&"h_separation", 6)


static func _book_icon_id(bid: String) -> String:
	match bid:
		"recipes":
			return "sym_pill"
		"variants":
			return "elem_hon_don"
		"secrets":
			return "bubble_explore"
		"cast":
			return "win_character"
		"history":
			return "sym_chronicle"
		"techniques":
			return "sym_scroll"
		"items":
			return "sym_artifact"
		"beasts":
			return "win_beasts"
		"herbs":
			return "sym_herb"
		"lives":
			return "sym_karma"
		"achievements":
			return "achievement_earned"
	return "win_codex"


static func _ach_cat_icon_id(cid: String) -> String:
	match cid:
		"realms_roots":
			return "realm_truc_co"
		"crafts_abode":
			return "sym_forge"
		"combat_rankings":
			return "status_combat"
		"world_ties":
			return "win_relationships"
		"dao_do_builds":
			return "win_dao_do"
		"one_life_prestige":
			return "achievement_earned"
	return "achievement_earned"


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
	var seen_alpha: float = float(Dictionary(cfg.get("codex", {})).get("seen_alpha", SEEN_INK_ALPHA))
	var known_alpha: float = float(Dictionary(cfg.get("codex", {})).get("known_alpha", KNOWN_INK_ALPHA))
	for r in _entry_rows:
		var ctrl: Control = r[0] as Control
		var m: bool = q == "" or str(r[1]).contains(q)
		var base_a: float = (
			known_alpha
			if str(ctrl.get_meta(&"entry_level", CodexStore.LEVEL_KNOWN)) == CodexStore.LEVEL_KNOWN
			else seen_alpha
		)
		ctrl.modulate.a = base_a if m else (base_a * 0.35)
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
