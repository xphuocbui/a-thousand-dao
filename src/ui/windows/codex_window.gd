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
	"recipes", "variants", "secrets", "cast", "history",
	"techniques", "items", "beasts", "herbs", "lives", "achievements",
]

## Semantic M3-ready string table for Achievements & 11-scroll chrome (swapped to Loc.t() in m3-localization).
const UI_STRINGS := {
	"ui.codex.nav.eleven_scrolls": "Thiên Thư · Eleven Scrolls (Thập Nhất Quyển)",
	"ui.codex.book.achievements.summary": "Profile-wide commemorative milestones (strictly badge-only, zero stats or Karma).",
	"ui.codex.book.achievements.counts": "Earned: {earned} / {total} (badge-only, zero Karma)",
	"ui.achievements.title": "Achievements (Thành Tựu)",
	"ui.achievements.completion": "{earned} / {total} earned · {pct}%",
	"ui.achievements.badge_only": "Strictly commemorative · Profile-wide across all lives · Grants zero stats, items, or Karma.",
	"ui.achievements.header.tip": "Achievements record cultivation milestones in user://achievements.json outside save slots and never roll back on reload. Strictly badge-only.",
	"ui.achievements.eligibility.title": "Active-Life Eligibility",
	"ui.achievements.eligibility.all_ok": "Active life eligible for all achievements.",
	"ui.achievements.eligibility.normal_ok": "Active life eligible for normal achievements (restricted gates listed below).",
	"ui.achievements.eligibility.blocked": "Achievements are currently disabled for this life.",
	"ui.achievements.eligibility.fated": "Fated (Thiên Định)",
	"ui.achievements.eligibility.self_made": "Self-made (Tự Định) · Disabled",
	"ui.achievements.eligibility.no_active_life": "No active life",
	"ui.achievements.eligibility.cheated": "Cheated · Disabled",
	"ui.achievements.eligibility.one_life_intact": "One Life Intact",
	"ui.achievements.eligibility.death_reloaded": "One Life Reloaded (death_reloaded)",
	"ui.achievements.eligibility.one_life_blocked": "One Life Blocked",
	"ui.achievements.eligibility.continue_mode": "Continue Mode",
	"ui.achievements.eligibility.tribulation_on": "Tribulation ON",
	"ui.achievements.eligibility.tribulation_off": "Tribulation OFF · Restricted",
	"ui.achievements.reason.no_active_life": "No active life in progress (start a Fated life to earn achievements).",
	"ui.achievements.reason.self_made": "Self-made (Tự Định) life: achievements are disabled.",
	"ui.achievements.reason.cheated": "Debug commands, buildgen, or --set overrides were used in this playthrough: achievements are disabled.",
	"ui.achievements.reason.continue_mode": "Continue mode playthrough: [One Life] prestige achievements are unavailable.",
	"ui.achievements.reason.death_reloaded": "One Life save was reloaded after a prior death (death_reloaded): [One Life] prestige achievements are blocked.",
	"ui.achievements.reason.missing_playthrough_id": "Missing playthrough identifier (playthrough_id): [One Life] prestige achievements are blocked.",
	"ui.achievements.reason.tribulation_off": "Heavenly Tribulation is OFF: [Tribulation] and One Life Deity Transformation achievements are blocked.",
	"ui.achievements.status.earned": "Earned",
	"ui.achievements.status.locked": "Locked",
	"ui.achievements.ribbon.one_life": "[One Life]",
	"ui.achievements.ribbon.tribulation": "[Tribulation]",
	"ui.achievements.earned_meta": "Earned by {life} · Year {year} · Age {age}",
	"ui.achievements.tier_progress": "{earned} / {total} root tiers",
	"ui.achievements.empty": "No achievements loaded.",
}

## Optional `ui_windows.json` config dictionary (reads `codex.seen_alpha`, `codex.known_alpha`, `codex.nav_width`).
var cfg: Dictionary = {}

var _selected_book: String = ""
var _search := LineEdit.new()
var _count := Label.new()
var _entry_rows: Array = []   # [[Control, folded_search_text]]


func kind() -> String:
	return "codex"


func window_title(v: Dictionary) -> String:
	var active: String = _resolve_book(v)
	for b in Array(v.get("books", [])):
		if b is Dictionary and str(b.get("id", "")) == active:
			return "%s: %s" % [_t("ui.codex.codex_thien_thu"), str(b.get("name", active))]
	return _t("ui.codex.codex_thien_thu")


func first_focus() -> Control:
	if _search.is_inside_tree() and _search.visible:
		return _search
	return super.first_focus()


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


func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	for c in [_search, _count]:
		if c.get_parent() != null:
			c.get_parent().remove_child(c)
	var req_book: String = str(v.get("active_book", ""))
	if req_book != "":
		_selected_book = req_book
	elif section != "" and _has_book(v, section):
		_selected_book = section
	super.show_view(v, "", is_locked)


func _build() -> void:
	var v: Dictionary = view
	_entry_rows.clear()
	var books: Array = Array(v.get("books", []))
	_selected_book = _resolve_book(v)
	_build_header(v, books)

	var ground: VBoxContainer = Illustrated.ground(body)
	if not compact and not books.is_empty():
		var nav_w: int = int(Dictionary(cfg.get("codex", {})).get("nav_width", DEFAULT_NAV_WIDTH))
		use_side(nav_w, true)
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

	var foot := Label.new()
	foot.text = _t("ui.codex.thien_thu_profile_memory_shared_across_playt")
	foot.theme_type_variation = &"RowLabel"
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bar.add_child(foot)
	_on_search(_search.text)


func _build_header(v: Dictionary, books: Array) -> void:
	var summary := Label.new()
	summary.name = "CodexSummary"
	var summary_text: String = _t("ui.codex.codex_thien_thu_d_knowledge_entries_d_lives", {"p0": int(v.get("total_entries", 0)), "p1": int(v.get("lives_count", 0))})
	if v.has("achievements") and v["achievements"] is Dictionary:
		var av_hdr: Dictionary = v["achievements"]
		summary_text += " · %d/%d achievements" % [
			int(av_hdr.get("earned_count", 0)),
			int(av_hdr.get("total", 0)),
		]
	summary.text = summary_text
	summary.theme_type_variation = &"RowLabel"
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	TooltipLayer.set_tip(summary, {
		"title": _t("ui.codex.codex_thien_thu"),
		"summary": _t("ui.codex.entries_are_written_the_moment_they_are_disc"),
	})
	header.add_child(summary)

	var notice_parts: PackedStringArray = PackedStringArray()
	var codex_notice: String = str(v.get("notice", "")).strip_edges()
	if codex_notice != "":
		notice_parts.append(codex_notice)
	if v.has("achievements") and v["achievements"] is Dictionary:
		var ach_notice: String = str((v["achievements"] as Dictionary).get("notice", "")).strip_edges()
		if ach_notice != "" and ach_notice != codex_notice:
			notice_parts.append(ach_notice)
	if not notice_parts.is_empty():
		var notice_panel := PanelContainer.new()
		notice_panel.name = "CodexNotice"
		notice_panel.add_theme_stylebox_override("panel", Illustrated.box(Illustrated.PAPER_TILE, Illustrated.CINNABAR, 2, 6.0, 2))
		var nl := Label.new()
		nl.text = "\n".join(notice_parts)
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.add_theme_color_override("font_color", Illustrated.CINNABAR)
		notice_panel.add_child(nl)
		header.add_child(notice_panel)

	if compact and not books.is_empty():
		header.add_theme_constant_override(&"separation", 3)
		var tabs := HFlowContainer.new()
		tabs.name = "CompactBookTabs"
		tabs.add_theme_constant_override("h_separation", 4)
		tabs.add_theme_constant_override("v_separation", 2)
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
	var box: VBoxContainer = Illustrated.inset(parent, _ui_text("ui.codex.nav.eleven_scrolls"))
	box.get_parent().name = "BookList"
	for b in books:
		if not (b is Dictionary):
			continue
		box.add_child(_make_book_button(b, false))


func _make_book_button(b: Dictionary, is_compact: bool) -> Button:
	var bid: String = str(b.get("id", ""))
	var bname: String = str(b.get("name", bid))
	var nk: String = str(b.get("name_key", ""))
	if not nk.is_empty() and _loc().has_key(nk):
		bname = _loc().t(nk)
	var seen_n: int = int(b.get("seen", 0))
	var known_n: int = int(b.get("known", 0))
	var earned_n: int = int(b.get("earned", 0))
	var total_n: int = int(b.get("total", seen_n + known_n))
	var active: bool = bid == _selected_book

	var btn := Button.new()
	btn.name = "Book_" + bid
	btn.theme_type_variation = &"CommitButton" if active else &"TextButton"
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var count_str: String = ""
	if bid == "achievements":
		count_str = "%d/%d" % [earned_n, total_n]
	elif bid == "lives":
		count_str = "%d" % total_n
	else:
		count_str = "%d/%d" % [known_n, total_n]
	if is_compact:
		btn.text = "%s (%s)" % [bname.split(" (")[0], count_str]
		btn.add_theme_font_size_override(&"font_size", 13)
		btn.custom_minimum_size = Vector2(0, 26)
	else:
		btn.text = ("%s%s  [%s]" % [("▸ " if active else ""), bname, count_str])
	var count_summary: String = _book_count_summary(bid, seen_n, known_n, total_n, earned_n)
	btn.accessibility_name = "%s, %s" % [bname, count_summary]
	var tip_summary: String = str(b.get("effect", ""))
	if bid == "achievements" and tip_summary == "":
		tip_summary = _ui_text("ui.codex.book.achievements.summary")
	TooltipLayer.set_tip(btn, {
		"title": bname,
		"fact": count_summary,
		"summary": tip_summary,
	})
	btn.pressed.connect(func(): select_book(bid))
	return btn


func _build_book_header(parent: Control, book_data: Dictionary) -> void:
	var bid: String = str(book_data.get("id", _selected_book))
	var bname: String = str(book_data.get("name", bid))
	var box: VBoxContainer = section_in(parent, "book_header", bname)
	box.get_parent().name = "BookHeader"

	var effect_txt: String = str(book_data.get("effect", ""))
	if effect_txt != "":
		var ef := Label.new()
		ef.name = "BookEffect"
		ef.text = _t("ui.codex.effect", {"p0": effect_txt})
		ef.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ef.add_theme_color_override("font_color", Illustrated.INK)
		box.add_child(ef)

	var seen_n: int = int(book_data.get("seen", 0))
	var known_n: int = int(book_data.get("known", 0))
	var total_n: int = int(book_data.get("total", seen_n + known_n))
	var counts := Label.new()
	counts.name = "BookCounts"
	counts.theme_type_variation = &"RowLabel"
	counts.text = _book_count_summary(bid, seen_n, known_n, total_n)
	box.add_child(counts)


func _build_knowledge_entries(parent: Control, book_data: Dictionary) -> void:
	var bid: String = str(book_data.get("id", _selected_book))
	var entries: Array = Array(book_data.get("entries", []))
	var box: VBoxContainer = section_in(parent, "entries", _t("ui.codex.entries", {"p0": entries.size()}))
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
		var title: String = str(e.get("title", eid))
		var desc: String = str(e.get("desc", ""))
		if bid == Codex.BOOK_HISTORY and e.has("event_year"):
			title = _t("ui.codex.history.entry_title", {"id": eid, "year": int(e.get("event_year", 0))})
			var hist_txt: String = _loc().resolve_data("world_history", eid, "text", e, "vi")
			if not hist_txt.begins_with("[MISSING:"):
				desc = hist_txt
		var effect_txt: String = str(e.get("effect", book_data.get("effect", "")))

		var card := PanelContainer.new()
		card.name = "Entry_" + eid
		card.focus_mode = Control.FOCUS_ALL
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.set_meta(&"entry_id", eid)
		card.set_meta(&"entry_level", lv)
		# Visual ink-wash distinction: faint ink for seen, full ink for known (GDD Visual/Audio, AC-CK-19).
		card.add_theme_stylebox_override("panel", Illustrated.box(
			Illustrated.PAPER if is_known else Illustrated.PAPER_TILE,
			Illustrated.BRASS if is_known else Illustrated.BRASS_DIM,
			2 if is_known else 1,
			8.0,
			2
		))
		card.modulate = Color(1.0, 1.0, 1.0, known_alpha if is_known else seen_alpha)

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		card.add_child(col)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		col.add_child(top)

		var title_l := Label.new()
		title_l.name = "EntryTitle"
		title_l.text = title
		title_l.theme_type_variation = &"HeadingLabel"
		title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		top.add_child(title_l)

		var badge := Label.new()
		badge.name = "LevelBadge"
		badge.text = _t("ui.codex.known_a_thong") if is_known else _t("ui.codex.seen_a_thay")
		badge.theme_type_variation = &"RowLabel"
		badge.add_theme_color_override("font_color", Illustrated.CINNABAR if is_known else Color("#5E4F3D"))
		top.add_child(badge)

		if desc != "":
			var dl := Label.new()
			dl.text = desc
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(dl)

		var search_extra: String = ""
		if bid == Codex.BOOK_VARIANTS:
			var vline := Label.new()
			vline.name = "VariantFormation_" + eid
			vline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			if bool(e.get("formation_known", false)):
				var reqs: PackedStringArray = PackedStringArray()
				for rq in Array(e.get("requires", [])):
					reqs.append(str(rq))
				var req_text: String = ", ".join(reqs) if not reqs.is_empty() else _t("ui.codex.special")
				var orig_text: String = str(e.get("origin", ""))
				vline.text = _t("ui.codex.formation_conditions_requires", {"p0": orig_text if orig_text != "" else _t("ui.codex.awakened"), "p1": req_text})
				search_extra += " " + vline.text
			else:
				vline.text = _t("ui.codex.formation_conditions_unknown_own_this_varian")
			col.add_child(vline)
		elif bid == Codex.BOOK_SECRETS:
			search_extra += _append_secret_candidates(col, eid, is_known, e)
		elif bid == Codex.BOOK_CAST:
			search_extra += _append_cast_fates(col, eid, Array(e.get("fates", [])))

		if effect_txt != "":
			var eff_l := Label.new()
			eff_l.name = "EntryEffect"
			eff_l.text = _t("ui.codex.effect", {"p0": effect_txt})
			eff_l.theme_type_variation = &"RowLabel"
			eff_l.add_theme_color_override("font_color", Color(Illustrated.INK, 0.85))
			eff_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(eff_l)

		var first_year: int = int(e.get("first_year", 0))
		var first_life: String = str(e.get("first_life", ""))
		if first_year > 0 or first_life != "":
			var meta_l := Label.new()
			meta_l.theme_type_variation = &"RowLabel"
			meta_l.add_theme_color_override("font_color", Color(Illustrated.INK, 0.65))
			meta_l.text = _t("ui.codex.first_recorded_year", {"p0": first_year, "p1": (" · " + first_life) if first_life != "" else ""})
			col.add_child(meta_l)

		card.accessibility_name = "%s, %s. %s" % [title, badge.text, desc]
		TooltipLayer.set_tip(card, {
			"title": title,
			"fact": badge.text,
			"summary": effect_txt if effect_txt != "" else desc,
		})
		box.add_child(card)
		_entry_rows.append([card, TextNorm.fold(title + " " + desc + " " + lv + " " + search_extra)])


func _append_secret_candidates(col: VBoxContainer, eid: String, is_known: bool, e: Dictionary) -> String:
	var cbox := VBoxContainer.new()
	cbox.name = "Candidates_" + eid
	cbox.add_theme_constant_override("separation", 2)
	col.add_child(cbox)
	if not is_known:
		var rum := Label.new()
		rum.text = _t("ui.codex.heard_in_rumour_enter_this_hidden_place_to_r")
		rum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cbox.add_child(rum)
		return rum.text

	# AC-CK-14: display ONLY authored candidate regions and candidate sites as rumours, never the rolled site.
	var reg_names: PackedStringArray = PackedStringArray()
	for r in Array(e.get("candidate_regions", [])):
		if r is Dictionary:
			var rn: String = str(r.get("region_name", ""))
			reg_names.append(rn if rn != "" else ("Region %d" % int(r.get("region_id", 0))))
	var site_parts: PackedStringArray = PackedStringArray()
	for c in Array(e.get("candidates", [])):
		if c is Dictionary:
			var rn: String = str(c.get("region_name", ""))
			var tile: Array = Array(c.get("tile", []))
			var coord: String = "(%d, %d)" % [int(tile[0]), int(tile[1])] if tile.size() >= 2 else ""
			site_parts.append("%s %s" % [rn if rn != "" else ("Region %d" % int(c.get("region_id", 0))), coord])

	var head_l := Label.new()
	head_l.name = "CandidateRegions_" + eid
	head_l.theme_type_variation = &"RowLabel"
	head_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head_l.text = _t("ui.codex.candidate_regions_rumours_actual_site_varies", {
		"p0": ", ".join(reg_names) if not reg_names.is_empty() else _t("ui.codex.none_listed"),
	})
	cbox.add_child(head_l)

	var sites_text: String = ""
	if not site_parts.is_empty():
		var sl := Label.new()
		sl.name = "CandidateSites_" + eid
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sl.text = _t("ui.codex.candidate_sites", {"p0": " · ".join(site_parts)})
		cbox.add_child(sl)
		sites_text = sl.text
	return head_l.text + " " + sites_text


func _append_cast_fates(col: VBoxContainer, eid: String, fates: Array) -> String:
	if fates.is_empty():
		return ""
	var fbox := VBoxContainer.new()
	fbox.name = "CastFates_" + eid
	fbox.add_theme_constant_override("separation", 2)
	col.add_child(fbox)
	var parts: PackedStringArray = PackedStringArray()
	for f in fates:
		if not (f is Dictionary):
			continue
		var txt: String = _t("ui.codex.year_d_s_s", {"p0": int(f.get("year", 0)), "p1": str(f.get("life", "")), "p2": str(f.get("fate", f.get("text", "")))})
		var fl := Label.new()
		fl.text = "• " + txt
		fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fbox.add_child(fl)
		parts.append(txt)
	return " ".join(parts)


func _build_lives_entries(parent: Control, lives: Array) -> void:
	var box: VBoxContainer = section_in(parent, "lives", _t("ui.codex.lives_lived", {"p0": lives.size()}))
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
		var card := PanelContainer.new()
		card.name = "Life_%d" % i
		card.focus_mode = Control.FOCUS_ALL
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.set_meta(&"entry_level", CodexStore.LEVEL_KNOWN)
		card.add_theme_stylebox_override("panel", Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 10.0, 2))
		card.modulate = Color(1.0, 1.0, 1.0, KNOWN_INK_ALPHA)

		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		card.add_child(col)

		var name_str: String = str(l.get("name", _t("ui.codex.unnamed")))
		var mode_id: String = str(l.get("mode", "one_life"))
		var mode_label: String = _t("ui.codex.continue_luan_hoi") if mode_id == "continue" else _t("ui.codex.one_life_nhat_sinh")
		var realm_str: String = str(l.get("realm_label", ""))
		var age_n: int = int(roundf(float(l.get("age", 0.0))))
		var year_n: int = int(l.get("year", 0))
		var cause_str: String = str(l.get("cause", ""))
		var epitaph_str: String = str(l.get("epitaph", "")).strip_edges()
		var chron_str: String = str(l.get("chronicle_summary", "")).strip_edges()

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		col.add_child(top)

		var tl := Label.new()
		tl.text = "#%d  %s" % [i + 1, name_str]
		tl.theme_type_variation = &"HeadingLabel"
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(tl)

		var mb := Label.new()
		mb.name = "LifeModeBadge_%d" % i
		mb.text = mode_label
		mb.theme_type_variation = &"RowLabel"
		mb.add_theme_color_override("font_color", Illustrated.CINNABAR if mode_id == "one_life" else Illustrated.GILT)
		top.add_child(mb)

		var facts := Label.new()
		facts.name = "LifeFacts_%d" % i
		facts.text = _t("ui.codex.age_year_cause", {"p0": realm_str, "p1": age_n, "p2": year_n, "p3": cause_str})
		facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(facts)

		if epitaph_str != "":
			var ep := Label.new()
			ep.name = "LifeEpitaph_%d" % i
			ep.text = "“%s”" % epitaph_str
			ep.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ep.add_theme_color_override("font_color", Color(Illustrated.INK, 0.9))
			col.add_child(ep)

		if chron_str != "":
			var ch := Label.new()
			ch.name = "LifeChronicle_%d" % i
			ch.text = chron_str
			ch.theme_type_variation = &"RowLabel"
			ch.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(ch)

		card.accessibility_name = "%s, %s, %s, age %d, %s" % [name_str, mode_label, realm_str, age_n, cause_str]
		TooltipLayer.set_tip(card, {
			"title": name_str,
			"fact": "%s · %s" % [mode_label, realm_str],
			"summary": epitaph_str if epitaph_str != "" else cause_str,
		})
		box.add_child(card)
		_entry_rows.append([card, TextNorm.fold(name_str + " " + mode_label + " " + realm_str + " " + cause_str + " " + epitaph_str + " " + chron_str)])


func _build_achievements_view(parent: Control, av: Dictionary) -> void:
	var earned_n: int = int(av.get("earned_count", 0))
	var total_n: int = int(av.get("total", 0))
	var pct_f: float = float(av.get("pct", 0.0 if total_n == 0 else (100.0 * float(earned_n) / float(total_n))))
	var pct_str: String = ("%.0f" % pct_f) if absf(pct_f - roundf(pct_f)) < 0.05 else ("%.1f" % pct_f)

	# (a) Profile completion header
	var hdr_box: VBoxContainer = section_in(parent, "achievements_header", _ui_text("ui.achievements.title"))
	if compact:
		hdr_box.add_theme_constant_override(&"separation", 3)
	var hdr_panel: Control = hdr_box.get_parent() as Control
	hdr_panel.name = "AchievementsHeader"
	hdr_panel.focus_mode = Control.FOCUS_ALL
	TooltipLayer.set_tip(hdr_panel, {
		"title": _ui_text("ui.achievements.title"),
		"fact": _ui_text("ui.achievements.completion", {"earned": earned_n, "total": total_n, "pct": pct_str}),
		"summary": _ui_text("ui.achievements.header.tip"),
	})

	var comp_row := HBoxContainer.new()
	comp_row.add_theme_constant_override(&"separation", 10)
	hdr_box.add_child(comp_row)

	var comp_lbl := Label.new()
	comp_lbl.name = "AchievementsCompletion"
	comp_lbl.text = _ui_text("ui.achievements.completion", {"earned": earned_n, "total": total_n, "pct": pct_str})
	comp_lbl.theme_type_variation = &"HeadingLabel"
	comp_lbl.add_theme_font_size_override(&"font_size", 17 if compact else 20)
	comp_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	comp_row.add_child(comp_lbl)

	var gauge: ProgressBar = Illustrated.gauge(clampf(pct_f / 100.0, 0.0, 1.0), Illustrated.BRASS, 12.0 if compact else 14.0)
	gauge.name = "AchievementsGauge"
	comp_row.add_child(gauge)

	var note_lbl := Label.new()
	note_lbl.name = "AchievementsBadgeOnlyNote"
	note_lbl.text = _ui_text("ui.achievements.badge_only")
	note_lbl.theme_type_variation = &"RowLabel"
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
		var cat_box: VBoxContainer = section_in(parent, "ach_cat_" + cid, "%s  (%d / %d)" % [cname, cearned, ctotal])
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

	var banner := PanelContainer.new()
	banner.name = "AchievementsEligibilityBanner"
	banner.focus_mode = Control.FOCUS_ALL
	banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner.add_theme_stylebox_override(&"panel", Illustrated.box(
		Color("#E8D2AA") if has_warn else Illustrated.PAPER,
		Illustrated.CINNABAR if (not can_normal) else (Illustrated.GILT if has_warn else RosewoodTheme.SEMANTIC_GOOD_PAPER),
		2 if has_warn else 1,
		6.0 if compact else 8.0,
		3
	))
	parent.add_child(banner)

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 3 if compact else 5)
	banner.add_child(col)

	var title_l := Label.new()
	title_l.name = "EligibilityHeading"
	title_l.text = _ui_text("ui.achievements.eligibility.title").to_upper()
	title_l.theme_type_variation = &"RowLabel"
	title_l.add_theme_color_override(&"font_color", Illustrated.CINNABAR if not can_normal else Illustrated.GILT)
	col.add_child(title_l)

	var pills := HFlowContainer.new()
	pills.name = "EligibilityPills"
	pills.add_theme_constant_override(&"h_separation", 6)
	pills.add_theme_constant_override(&"v_separation", 4)
	col.add_child(pills)

	if birth_mode == "thien_dinh":
		pills.add_child(_make_pill("PillBirth", _ui_text("ui.achievements.eligibility.fated"), RosewoodTheme.SEMANTIC_GOOD_BG, RosewoodTheme.SEMANTIC_GOOD_PAPER, RosewoodTheme.SEMANTIC_GOOD_PAPER))
	elif birth_mode != "":
		pills.add_child(_make_pill("PillBirth", _ui_text("ui.achievements.eligibility.self_made"), Color("#F2D4D0"), Illustrated.CINNABAR, Illustrated.CINNABAR))
	else:
		pills.add_child(_make_pill("PillBirth", _ui_text("ui.achievements.eligibility.no_active_life"), Illustrated.PAPER_TILE, Illustrated.SEPIA, Illustrated.INK))

	if cheated:
		pills.add_child(_make_pill("PillCheated", _ui_text("ui.achievements.eligibility.cheated"), Color("#F2D4D0"), Illustrated.CINNABAR, Illustrated.CINNABAR))

	if mode == "one_life":
		if death_reloaded:
			pills.add_child(_make_pill("PillMode", _ui_text("ui.achievements.eligibility.death_reloaded"), Color("#F2D4D0"), Illustrated.CINNABAR, Illustrated.CINNABAR))
		elif can_one_life:
			pills.add_child(_make_pill("PillMode", _ui_text("ui.achievements.eligibility.one_life_intact"), RosewoodTheme.SEMANTIC_GOOD_BG, RosewoodTheme.SEMANTIC_GOOD_PAPER, RosewoodTheme.SEMANTIC_GOOD_PAPER))
		else:
			pills.add_child(_make_pill("PillMode", _ui_text("ui.achievements.eligibility.one_life_blocked"), Color("#F2D4D0"), Illustrated.CINNABAR, Illustrated.CINNABAR))
	elif mode == "continue":
		pills.add_child(_make_pill("PillMode", _ui_text("ui.achievements.eligibility.continue_mode"), Illustrated.PAPER_TILE, Illustrated.GILT, Illustrated.GILT))

	if not trib_on:
		pills.add_child(_make_pill("PillTribulation", _ui_text("ui.achievements.eligibility.tribulation_off"), Color("#F2D4D0"), Illustrated.CINNABAR, Illustrated.CINNABAR))
	elif birth_mode != "":
		pills.add_child(_make_pill("PillTribulation", _ui_text("ui.achievements.eligibility.tribulation_on"), RosewoodTheme.SEMANTIC_GOOD_BG, RosewoodTheme.SEMANTIC_GOOD_PAPER, RosewoodTheme.SEMANTIC_GOOD_PAPER))

	var reason_lines: Array[String] = _collect_eligibility_reasons(elig)
	if reason_lines.is_empty():
		var ok_l := Label.new()
		ok_l.name = "EligibilitySummary"
		ok_l.text = _ui_text("ui.achievements.eligibility.all_ok") if (can_normal and can_one_life and can_trib) else (
			_ui_text("ui.achievements.eligibility.normal_ok") if can_normal else _ui_text("ui.achievements.eligibility.blocked")
		)
		ok_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ok_l.add_theme_color_override(&"font_color", RosewoodTheme.SEMANTIC_GOOD_PAPER if can_normal else Illustrated.CINNABAR)
		col.add_child(ok_l)
	else:
		for i in reason_lines.size():
			var rl := Label.new()
			rl.name = "EligibilityReason_%d" % i
			rl.text = "• " + reason_lines[i]
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl.add_theme_color_override(&"font_color", Illustrated.CINNABAR if (not can_normal or reason_lines[i].contains("blocked")) else Illustrated.GILT)
			col.add_child(rl)

	var tip_lines: Array[String] = [
		"Normal badges: %s" % ("Eligible" if can_normal else "Blocked"),
		"[One Life] prestige: %s" % ("Eligible" if can_one_life else "Blocked / Unavailable"),
		"[Tribulation] badges: %s" % ("Eligible" if can_trib else "Blocked"),
	]
	for rline in reason_lines:
		tip_lines.append(rline)
	banner.accessibility_name = "%s: %s" % [
		_ui_text("ui.achievements.eligibility.title"),
		" ".join(reason_lines) if not reason_lines.is_empty() else _ui_text("ui.achievements.eligibility.all_ok"),
	]
	TooltipLayer.set_tip(banner, {
		"title": _ui_text("ui.achievements.eligibility.title"),
		"fact": "Normal: %s · One Life: %s · Tribulation: %s" % [
			"ON" if can_normal else "OFF",
			"ON" if can_one_life else "OFF",
			"ON" if can_trib else "OFF",
		],
		"summary": _ui_text("ui.achievements.badge_only"),
		"lines": tip_lines,
	})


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

	var card := PanelContainer.new()
	card.name = "Achievement_" + aid
	card.focus_mode = Control.FOCUS_ALL
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_meta(&"entry_id", aid)
	card.set_meta(&"entry_level", CodexStore.LEVEL_KNOWN if is_earned else CodexStore.LEVEL_SEEN)
	card.add_theme_stylebox_override(&"panel", Illustrated.box(
		Illustrated.PAPER if is_earned else Illustrated.PAPER_TILE,
		Illustrated.BRASS if is_earned else Illustrated.BRASS_DIM,
		2 if is_earned else 1,
		8.0,
		2
	))
	card.modulate = Color(1.0, 1.0, 1.0, known_alpha if is_earned else seen_alpha)

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 4)
	card.add_child(col)

	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 8)
	col.add_child(top)

	if is_earned:
		top.add_child(_make_earned_badge_icon(20.0))
	else:
		var dot := Label.new()
		dot.name = "LockedMarker"
		dot.text = "·"
		dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		dot.custom_minimum_size = Vector2(24, 24)
		dot.add_theme_font_size_override(&"font_size", 20)
		dot.add_theme_color_override(&"font_color", Color(Illustrated.INK, 0.72))
		top.add_child(dot)

	var title_l := Label.new()
	title_l.name = "AchievementName"
	title_l.text = ename
	title_l.theme_type_variation = &"HeadingLabel"
	title_l.add_theme_font_size_override(&"font_size", 18)
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(title_l)

	var ribbons := HBoxContainer.new()
	ribbons.name = "AchievementRibbons"
	ribbons.add_theme_constant_override(&"separation", 4)
	ribbons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(ribbons)

	if is_one_life:
		var ol_blocked: bool = not is_earned and not can_one_life
		ribbons.add_child(_make_pill(
			"RibbonOneLife",
			_ui_text("ui.achievements.ribbon.one_life"),
			Color("#4A191B") if ol_blocked else Color("#2A1A12"),
			Illustrated.CINNABAR if ol_blocked else Illustrated.BRASS,
			Illustrated.BONE
		))
	if req_trib:
		var tr_blocked: bool = not is_earned and not can_trib
		ribbons.add_child(_make_pill(
			"RibbonTribulation",
			_ui_text("ui.achievements.ribbon.tribulation"),
			Color("#4A191B") if tr_blocked else Color("#24202C"),
			Illustrated.CINNABAR if tr_blocked else Illustrated.BRASS,
			Illustrated.BONE
		))

	var status_l := Label.new()
	status_l.name = "EarnedStatus"
	status_l.text = _ui_text("ui.achievements.status.earned") if is_earned else _ui_text("ui.achievements.status.locked")
	status_l.theme_type_variation = &"RowLabel"
	status_l.add_theme_color_override(&"font_color", RosewoodTheme.SEMANTIC_GOOD_PAPER if is_earned else Color("#5E4F3D"))
	ribbons.add_child(status_l)

	if edesc != "":
		var dl := Label.new()
		dl.name = "AchievementDesc"
		dl.text = edesc
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(dl)

	if is_earned:
		var meta_l := Label.new()
		meta_l.name = "AchievementEarnedMeta"
		meta_l.theme_type_variation = &"RowLabel"
		meta_l.add_theme_color_override(&"font_color", Illustrated.GILT)
		meta_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		meta_l.text = _ui_text("ui.achievements.earned_meta", {
			"life": life_str if life_str != "" else "Unknown",
			"year": year_n,
			"age": age_n,
		})
		col.add_child(meta_l)

	if aid == "ngu_can_hoa_than" or str(e.get("progress_key", "")) == "ui.achievements.progress.root_tier_mastery":
		var pparams: Dictionary = Dictionary(e.get("progress_params", {}))
		var req_tiers: Array = Array(pparams.get("required_tiers", [1, 2, 3, 4, 5]))
		if req_tiers.is_empty():
			req_tiers = [1, 2, 3, 4, 5]
		var earned_tiers_raw: Array = Array(pparams.get("earned_tiers", profile_tiers))
		var earned_set: Dictionary = {}
		for t in earned_tiers_raw:
			earned_set[int(t)] = true
		var pips_row := HBoxContainer.new()
		pips_row.name = "RootTierPips_" + aid
		pips_row.add_theme_constant_override(&"separation", 6)
		col.add_child(pips_row)
		var completed_n: int = 0
		for t in req_tiers:
			var ti: int = int(t)
			var done_t: bool = earned_set.has(ti)
			if done_t:
				completed_n += 1
			var pip := PanelContainer.new()
			pip.name = "TierPip_%d" % ti
			pip.custom_minimum_size = Vector2(28, 22)
			pip.set_meta(&"completed", done_t)
			pip.add_theme_stylebox_override(&"panel", Illustrated.box(
				Color("#5E4316") if done_t else Color("#CFC09A"),
				Illustrated.BRASS if done_t else Illustrated.BRASS_DIM,
				1,
				2.0,
				3
			))
			var pl := Label.new()
			pl.text = str(ti)
			pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			pl.add_theme_font_size_override(&"font_size", 13)
			pl.add_theme_color_override(&"font_color", Illustrated.BONE if done_t else Color(Illustrated.INK, 0.70))
			pip.add_child(pl)
			TooltipLayer.set_tip(pip, {
				"title": "%d-Element Root Tier" % ti,
				"fact": "Completed" if done_t else "Remaining",
				"summary": "Reach Deity Transformation (Hóa Thần) in a life with %d basic Spiritual Root element(s)." % ti,
			})
			pips_row.add_child(pip)
		var prog_l := Label.new()
		prog_l.name = "TierProgressLabel"
		prog_l.theme_type_variation = &"RowLabel"
		prog_l.add_theme_color_override(&"font_color", Illustrated.GILT)
		prog_l.text = _ui_text("ui.achievements.tier_progress", {"earned": completed_n, "total": req_tiers.size()})
		pips_row.add_child(prog_l)

	var tip_lines: Array[String] = []
	if is_earned:
		tip_lines.append(_ui_text("ui.achievements.earned_meta", {
			"life": life_str if life_str != "" else "Unknown",
			"year": year_n,
			"age": age_n,
		}))
	else:
		if not can_normal:
			tip_lines.append("Current life cannot earn achievements (requires uncheated Fated birth).")
		elif is_one_life and not can_one_life:
			tip_lines.append("Blocked in this life: requires unbroken One Life playthrough.")
		if req_trib and not can_trib:
			tip_lines.append("Blocked in this life: requires Heavenly Tribulation enabled.")
	if prog_text != "":
		tip_lines.append(prog_text)
	tip_lines.append(_ui_text("ui.achievements.badge_only"))

	var fact_parts: PackedStringArray = PackedStringArray([status_l.text])
	if is_one_life:
		fact_parts.append(_ui_text("ui.achievements.ribbon.one_life"))
	if req_trib:
		fact_parts.append(_ui_text("ui.achievements.ribbon.tribulation"))
	card.accessibility_name = "%s, %s. %s" % [ename, ", ".join(fact_parts), edesc]
	TooltipLayer.set_tip(card, {
		"title": ename,
		"fact": " · ".join(fact_parts),
		"summary": edesc,
		"lines": tip_lines,
	})
	parent.add_child(card)
	var search_blob: String = "%s %s %s %s %s %s %s" % [
		ename,
		edesc,
		cname,
		cid,
		life_str,
		"one life nhat sinh" if is_one_life else "",
		"tribulation thien kiep" if req_trib else "",
	]
	_entry_rows.append([card, TextNorm.fold(search_blob)])


static func _make_earned_badge_icon(size_px: float = 20.0) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.name = "EarnedBadgeIcon"
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.custom_minimum_size = Vector2(size_px + 4.0, size_px + 4.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = RosewoodTheme.ELEMENT_CHIP_BG   # #0B0D10 canonical dark tile backing
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(2.0)
	frame.add_theme_stylebox_override(&"panel", sb)

	var icon_rect := TextureRect.new()
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.custom_minimum_size = Vector2(size_px, size_px)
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


static func _make_pill(node_name: String, text: String, bg: Color, edge: Color, fg: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = node_name
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	pill.add_theme_stylebox_override(&"panel", sb)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override(&"font_size", 12)
	lbl.add_theme_color_override(&"font_color", fg)
	pill.add_child(lbl)
	return pill


static func _collect_eligibility_reasons(elig: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var raw_entries: Array = Array(elig.get("reason_entries", []))
	var raw_reasons: Array = Array(elig.get("reasons", []))
	if not raw_entries.is_empty():
		for i in raw_entries.size():
			var item: Variant = raw_entries[i]
			var fallback: String = str(raw_reasons[i]) if i < raw_reasons.size() else ""
			if item is Dictionary:
				var rkey: String = str((item as Dictionary).get("reason_key", ""))
				var mapped: String = _map_reason_key(rkey, Dictionary((item as Dictionary).get("params", {})), fallback)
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


static func _map_reason_key(reason_key: String, params: Dictionary, fallback: String) -> String:
	var l: Loc = HudReadouts.default_loc()
	var lookup_key: String = reason_key.replace("ui.achievements.eligibility.", "ui.achievements.reason.")
	if l.has_key(lookup_key):
		return l.t(lookup_key, params)
	if l.has_key(reason_key):
		return l.t(reason_key, params)
	if UI_STRINGS.has(lookup_key):
		return _ui_text(lookup_key, params)
	if UI_STRINGS.has(reason_key):
		return _ui_text(reason_key, params)
	return fallback if fallback != "" else reason_key


func _resolve_ach_field(record_id: String, field: String, base_rec: Dictionary, base_locale: String, fallback: String) -> String:
	var l: Loc = _loc()
	if l != null and not record_id.is_empty():
		var resolved: String = l.resolve_data("meta_achievements", record_id, field, base_rec, base_locale)
		if not resolved.is_empty() and not resolved.begins_with("[MISSING:"):
			return resolved
	return fallback


static func _ui_text(key: String, params: Dictionary = {}) -> String:
	var l: Loc = HudReadouts.default_loc()
	if l != null and l.has_key(key):
		return l.t(key, params)
	var tpl: String = str(UI_STRINGS.get(key, key))
	for pk in params.keys():
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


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
		var base_a: float = known_alpha if str(ctrl.get_meta(&"entry_level", CodexStore.LEVEL_KNOWN)) == CodexStore.LEVEL_KNOWN else seen_alpha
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
