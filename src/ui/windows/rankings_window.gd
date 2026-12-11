class_name RankingsWindow
extends GameWindow
## The rankings (design/ux/rankings.md) in the window host: the player's standing and the last season's batch in a
## sticky header with realm tabs (and the Vấn Đỉnh Bảng), search and Jump to me; the ranking's top rows, a gap, and
## the rows around the player. Built from [method GameQuery.rankings] (subject: "" the player's realm, "0".."4", "top");
## a tab opens the same window about another realm (one history step). Read-only.
## Illustrated (user 2026-11-24): on the dark wood ground, a podium of the top three (portrait, rank plaque, name, sect,
## stage, power), then the table in a parchment inset with a portrait medallion on every row and the player's row framed.

## ui_windows.json (rankings.top_rows, rankings.around; realm names come with the view).

var cfg: Dictionary = {}
## The realm names for the tabs (gd realms, set by the map screen).
var realm_names: Array = []

var _search := LineEdit.new()
var _count := Label.new()
var _expanded_gaps: Dictionary = {}  # "a-b" -> true
var _rows_by_rank: Dictionary = {}  # rank -> its row control
var _me_row: Control = null
var _into: Control = null  # the table inset the rows go into


## Window kind identifier for WindowHost routing (`"rankings"`).
func kind() -> String:
	return "rankings"


## Localized title for the Power Rankings window (with realm/board subtitle when present).
func window_title(v: Dictionary) -> String:
	return _t("ui.char.rankings") + ((": " + str(v.get("title", ""))) if str(v.get("title", "")) != "" else "")


## Returns the player's own row, the search field, or the base focus target.
func first_focus() -> Control:
	if _me_row != null and is_instance_valid(_me_row):
		return _me_row
	if _search.is_inside_tree():
		return _search
	return super.first_focus()


func _detach_keepers() -> void:
	for c in [_search, _count]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


## Refreshes localized search chrome, board tabs, and rankings table in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if is_instance_valid(_search):
		_search.placeholder_text = _t("ui.rank.search_names_ctrl_f")
		_search.accessibility_name = _t("ui.rank.search_the_ranking")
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


## Clears expanded gap rows, row cache, and search filter when switching sessions.
func reset_session() -> void:
	_expanded_gaps.clear()
	_rows_by_rank.clear()
	_me_row = null
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	super.reset_session()


## The row control of rank [param r] (null when it is in a closed gap or filtered out), for tests.
func row_of_rank(r: int) -> Control:
	return _rows_by_rank.get(r)


## Renders the rankings ladder from [param v], scrolling to the player's row when present.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	_detach_keepers()
	if str(v.get("which", "")) != str(view.get("which", "-")):
		_expanded_gaps.clear()
	super.show_view(v, section, is_locked)
	if _me_row != null:
		_scroll_to.call_deferred(_me_row)


func _scroll_to(c: Control) -> void:
	if is_instance_valid(c) and scroll.is_ancestor_of(c) and not c.is_queued_for_deletion():
		scroll.ensure_control_visible(c)


func _update_scroll_cue() -> void:
	# Styled brass scrollbars cleanly carry overflow without a bottom fade caret artifact.
	_more.visible = false


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


func _build() -> void:
	var v: Dictionary = view
	_rows_by_rank.clear()
	_me_row = null
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	if not bool(v.get("on", false)):
		var spacer_top := Control.new()
		spacer_top.custom_minimum_size = Vector2(0, 12 if compact else 26)
		body.add_child(spacer_top)
		var emblem_tex: Texture2D = Illustrated.tex("res://assets/icons/ui/win_rankings.png")
		var emblem_wrap := CenterContainer.new()
		emblem_wrap.name = "OffEmblem"
		emblem_wrap.add_child(Illustrated.medallion(emblem_tex, 56.0 if compact else 72.0))
		body.add_child(emblem_wrap)
		var emblem_gap := Control.new()
		emblem_gap.custom_minimum_size = Vector2(0, 4 if compact else 6)
		body.add_child(emblem_gap)
		var off_lbl := line(_t("ui.rank.power_rankings_is_off_in_this_run"))
		off_lbl.theme_type_variation = &"HeadingLabel"
		if compact:
			off_lbl.add_theme_font_size_override("font_size", 20)
		off_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var rule_margin := _UI.margin(body, 40 if compact else 96, 40 if compact else 96, 2, 0, true, "OffTitleFiligree")
		_UI.filigree_rule(rule_margin, 10.0)
		var card_margin := MarginContainer.new()
		card_margin.name = "OffCardMargin"
		var side_pad: int = 14 if compact else 44
		card_margin.add_theme_constant_override("margin_left", side_pad)
		card_margin.add_theme_constant_override("margin_right", side_pad)
		card_margin.add_theme_constant_override("margin_top", 8 if compact else 14)
		card_margin.add_theme_constant_override("margin_bottom", 8 if compact else 12)
		body.add_child(card_margin)
		var note_box: VBoxContainer = Illustrated.inset(card_margin, _t("ui.rank.rated_panels"), true, "rating")
		var note_panel: PanelContainer = note_box.get_parent() as PanelContainer
		if note_panel != null:
			var np_sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 0.0, 2)
			var hpad_card: float = 12.0 if compact else 16.0
			var vpad_card: float = 10.0 if compact else 12.0
			np_sb.content_margin_left = hpad_card
			np_sb.content_margin_right = hpad_card
			np_sb.content_margin_top = vpad_card
			np_sb.content_margin_bottom = vpad_card
			note_panel.add_theme_stylebox_override("panel", np_sb)
		note_box.add_theme_constant_override("separation", 8 if compact else 10)
		var note := _UI.wlbl(note_box, _t("ui.rank.seasonal_rating_panels_and_the_van_inh_bang"))
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_UI.filigree_rule(note_box, 10.0)
		var hint_strip := _UI.panel(note_box, null, "SettingsHint")
		var hsb := _UI.sb(Color(Illustrated.PAPER_TILE, 0.48), Illustrated.BRASS)
		hsb.border_width_left = 3
		hsb.border_width_top = 0
		hsb.border_width_right = 0
		hsb.border_width_bottom = 0
		hsb.content_margin_left = 10.0
		hsb.content_margin_right = 8.0
		hsb.content_margin_top = 5.0
		hsb.content_margin_bottom = 5.0
		hint_strip.add_theme_stylebox_override("panel", hsb)
		var hint_row := _UI.hbox(hint_strip, 8)
		var star_t: Texture2D = UiSymbols.tex("status_star")
		if star_t != null:
			var sic: TextureRect = _UI.tex_rect(
				hint_row, star_t, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SettingsHintIcon"
			)
			sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hint_lbl := _UI.wlbl(
			hint_row, _t("ui.rank.ratings_are_configured_when_starting_a_new_r"), 0, Color("#4E3A22"), &"RowLabel", "", true
		)
		hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hint_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_set_btn_icon(bar_open(_t("ui.map.character"), "character"), "win_character", 15)
		return
	header.add_theme_constant_override("separation", 4 if compact else 6)
	var you := Label.new()
	var rank: int = int(v.get("player_rank", 0))
	var rows_all: Array = Array(v.get("rows", []))
	var my: Dictionary = {}
	for raw_r in rows_all:
		if raw_r is Dictionary and bool((raw_r as Dictionary).get("you", false)):
			my = raw_r as Dictionary
	var prov_n: int = (
		rows_all
		. filter(func(r): return r is Dictionary and str((r as Dictionary).get("state", "")) == "provisional")
		. size()
	)
	_tint_prov = rows_all.any(
		func(r):
			return (
				r is Dictionary
				and str((r as Dictionary).get("state", "")) != "provisional"
				and not bool((r as Dictionary).get("you", false))
			)
	)
	if rank > 0:
		# rule 9 (user decision 2026-11-24): one order by rating, provisional people mixed in by their estimate (marked ~)
		var my_state: String = str(my.get("state", ""))
		var mine_prov: bool = my_state == "provisional"
		you.text = (
			_t(
				"ui.rank.you_of_power",
				{
					"p0": _ordinal(rank),
					"p1": int(v.get("total", 0)),
					"p2": str(v.get("title", "")),
					"p3": "~" if mine_prov else "",
					"p4": HudReadouts.stones_text(float(my.get("power", 0.0)))
				}
			)
			+ (" (" + _t("ui.rank.stale") + ")" if my_state == "stale" else "")
			+ (
				(
					"  ·  "
					+ _t(
						"ui.rank.still_provisional_estimated_until_they_fight",
						{"p0": HudReadouts.stones_text(float(prov_n))}
					)
				)
				if prov_n > 0
				else ""
			)
		)
	else:
		you.text = _t("ui.rank.you_are_not_in_this_list_you_are_in", {"p0": _realm_name(int(v.get("player_realm", 0)))})
	you.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	you.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	you.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(
		you,
		{"title": _t("ui.rank.your_power_number"), "summary": _t("ui.rank.your_rating_as_a_power_number_each_realm_is")}
	)
	var you_row := _UI.hbox(header, 6, "HeaderStandingRow")
	var which_s: String = str(v.get("which", ""))
	var hdr_tex: Texture2D = (
		UiSymbols.realm_tex(int(which_s))
		if which_s.is_valid_int()
		else UiSymbols.tex("win_rankings")
	)
	if hdr_tex != null:
		var hic: TextureRect = _UI.tex_rect(
			you_row, hdr_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderRealmCrest"
		)
		hic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if rank > 0:
		var rtex_h: Texture2D = UiSymbols.tex("rating")
		if rtex_h != null:
			var ric: TextureRect = _UI.tex_rect(you_row, rtex_h, Vector2(16, 16))
			ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	you_row.add_child(you)
	var lb: Dictionary = Dictionary(v.get("last_batch", {}))
	if not lb.is_empty():
		_UI.wlbl(
			header,
			_t(
				"ui.rank.shown_one_season_late_last_season_of_panels",
				{
					"p0": int(lb.get("panels", 0)),
					"p1": int(lb.get("queued", 0)),
					"p2": int(lb.get("panel_fights", 0)) + int(lb.get("pair_fights", 0))
				}
			),
			0,
			Color("#4E3A22"),
			&"RowLabel"
		)
	var tabs := _UI.hflow(header, 6, 4, "Tabs")
	var ctrl_h: float = 30.0 if compact else 32.0
	if compact:
		# the compact layout folds the realm tabs into one dropdown, leaving the body room for rows
		var pick := OptionButton.new()
		pick.name = "RealmPick"
		pick.get_popup().max_size = Vector2i(360, 320)
		pick.add_theme_constant_override(&"icon_max_width", 20)
		_UI.ctl(pick, {"min": Vector2(0, ctrl_h), "a11y": _t("ui.rank.which_ranking")})
		for i in realm_names.size() + 1:
			var key0: String = str(i) if i < realm_names.size() else "top"
			pick.add_item(_realm_name(i) if i < realm_names.size() else _t("ui.rank.van_inh_bang"), i)
			var ptex: Texture2D = UiSymbols.realm_tex(i) if i < realm_names.size() else UiSymbols.tex("win_rankings")
			if ptex != null:
				pick.set_item_icon(i, ptex)
				pick.get_popup().set_item_icon_max_width(i, 20)
			pick.set_item_metadata(i, key0)
			if str(v.get("which", "")) == key0:
				pick.select(i)
		pick.item_selected.connect(func(i: int): open_requested.emit("rankings", str(pick.get_item_metadata(i)), ""))
		tabs.add_child(pick)
	for i in 0 if compact else realm_names.size() + 1:
		var key: String = str(i) if i < realm_names.size() else "top"
		var t := _UI.btn(
			tabs,
			_realm_name(i) if i < realm_names.size() else _t("ui.rank.van_inh_bang"),
			func(): open_requested.emit("rankings", key, ""),
			"Tab_" + key,
			&"",
			Vector2(0, ctrl_h)
		)
		_UI.ctl(t, {"toggle": true, "pressed": str(v.get("which", "")) == key})
		var t_ic: Texture2D = UiSymbols.realm_tex(i) if i < realm_names.size() else UiSymbols.tex("win_rankings")
		if t_ic != null:
			t.icon = t_ic
			t.add_theme_constant_override(&"icon_max_width", 20)
			t.add_theme_constant_override(&"h_separation", 5)
		_style_tab_button(t, t.button_pressed)
		t.accessibility_name = t.text + (", " + _t("ui.dao_do.selected") if t.button_pressed else "")
	var tools := _UI.hbox(header, 6 if compact else 8)
	_search.placeholder_text = _t("ui.rank.search_names_ctrl_f")
	_UI.ctl(
		_search,
		{
			"a11y": _t("ui.rank.search_the_ranking"),
			"min": Vector2(0, ctrl_h),
			"sfh": Control.SIZE_EXPAND_FILL,
			"sfv": Control.SIZE_SHRINK_CENTER
		}
	)
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	tools.add_child(_search)
	var jump := _UI.btn(tools, _t("ui.rank.jump_to_me"), _jump_me, "JumpToMe", &"", Vector2(0, ctrl_h), null, rank <= 0)
	_set_btn_icon(jump, "win_rankings", 15)
	jump.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	header.add_child(_count)
	var rows: Array = Array(v.get("rows", []))
	var q: String = TextNorm.fold(_search.text.strip_edges())
	var g: VBoxContainer = Illustrated.ground(body, 6 if compact else 8)
	if q == "" and rows.size() >= 3 and not compact:  # 1280x720: the table first; the top three still head it
		_podium(g, rows.slice(0, 3))
	_into = Illustrated.inset(g, "")
	_into.add_theme_constant_override("separation", 3 if compact else 5)
	_column_head()
	if q != "":
		var hits: Array = rows.filter(
			func(r): return r is Dictionary and TextNorm.fold(str((r as Dictionary).get("name", ""))).contains(q)
		)
		_count.text = _t("ui.codex.matches", {"p0": hits.size()})
		for r in hits:
			_row(r)
	else:
		_count.text = ""
		var top_n: int = int(cfg.get("rankings", {}).get("top_rows", 50))
		var around: int = int(cfg.get("rankings", {}).get("around", 5))
		var shown: Array = []
		for r in rows:
			if not (r is Dictionary):
				continue
			var rk: int = int((r as Dictionary).get("rank", 0))
			if rk > 0 and (rk <= top_n or (rank > 0 and absi(rk - rank) <= around)):
				shown.append(rk)
		var last: int = 0
		for rk in shown:
			if rk > last + 1:
				_gap(last + 1, rk - 1, rows)
			if rk - 1 >= 0 and rk - 1 < rows.size():
				_row(rows[rk - 1])
			last = rk
		if last < rows.size():
			_gap(last + 1, rows.size(), rows)
	_count.visible = _count.text != ""
	if rows.is_empty():
		line(_t("ui.rank.nobody_is_ranked_here_yet"), _into)
	_set_btn_icon(bar_open(_t("ui.map.character"), "character"), "win_character", 15)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _make_rank_seal(rank_val: int, text: String, min_w: int = 0, icon_px: int = 12, fs: int = 13) -> PanelContainer:
	var bg := Color("#6E4B12")
	var bd: Color = Illustrated.BRASS
	var fg := Color("#FFF4D2")
	if rank_val == 2:
		bg = Color("#4A525C")
		bd = Color("#C2CBD4")
		fg = Color("#F2F6FA")
	elif rank_val == 3:
		bg = Color("#5E3822")
		bd = Color("#C48A5A")
		fg = Color("#F5E2CC")
	var p := PanelContainer.new()
	p.name = "RankSeal_%d" % rank_val
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if min_w > 0:
		p.custom_minimum_size = Vector2(float(min_w), 0.0)
	p.add_theme_stylebox_override(&"panel", _UI.sb(bg, bd, 1, 3, 4.0, 1.0))
	var row := _UI.hbox(p, 3)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var star_t: Texture2D = UiSymbols.tex("sym_rarity_star")
	if star_t != null:
		var sic: TextureRect = _UI.tex_rect(row, star_t, Vector2(icon_px, icon_px))
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(row, text, fs, fg, false, &"RowLabel")
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func _attach_label_lead_icon(l: Label, tex: Texture2D, icon_px: float = 15.0, pad_gap: float = 4.0) -> void:
	if l == null or tex == null:
		return
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = icon_px + pad_gap
	l.add_theme_stylebox_override(&"normal", sb)
	var ic := TextureRect.new()
	ic.texture = tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.anchor_left = 0.0
	ic.anchor_right = 0.0
	ic.anchor_top = 0.5
	ic.anchor_bottom = 0.5
	ic.offset_left = 0.0
	ic.offset_right = icon_px
	ic.offset_top = -icon_px * 0.5
	ic.offset_bottom = icon_px * 0.5
	l.add_child(ic)


func _realm_name(i: int) -> String:
	return str(realm_names[i]) if i >= 0 and i < realm_names.size() else "?"


func _ordinal(n: int) -> String:
	return _loc().fmt.format_ordinal(n)


# The top three as cards: second, first, third (the first raised), each with its portrait, rank plaque and power.
func _podium(parent: Control, top: Array) -> void:
	var pad := _UI.margin(parent, 4, 4, 6, 8)
	var row := _UI.hbox(pad, 14, "Podium")
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in [1, 0, 2]:
		var r: Dictionary = top[i]
		var card := _UI.panel(row, null, "Podium_%d" % int(r.rank))
		var card_sb: StyleBoxFlat = (
			Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 12.0, 3)
			if i == 0
			else Illustrated.recess(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 10.0, 3)
		)
		_UI.ctl(
			card,
			{
				"sb": card_sb,
				"min": Vector2(0, 232 if i == 0 else 204),
				"sfh": Control.SIZE_EXPAND_FILL,
				"sfv": Control.SIZE_SHRINK_END,
				"fm": Control.FOCUS_NONE
			}
		)
		var col := _UI.vbox(card, 6)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		var d: float = (96.0 if i == 0 else 76.0) * (0.75 if compact else 1.0)
		var m: Control = Illustrated.medallion(PortraitPicker.texture_for(r.get("portrait", {})), d)
		m.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(m)
		var plq: PanelContainer = _make_rank_seal(int(r.rank), _ordinal(int(r.rank)), 0, 15, 16)
		plq.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(plq)
		var name := _UI.link(null, str(r.name) + (" (" + _t("ui.rank.you") + ")" if bool(r.get("you", false)) else ""))
		LinkStyle.apply(name, "person", "neutral", "paper")
		name.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var pid: String = str(r.id)
		if not bool(r.get("you", false)):
			name.pressed.connect(func(): open_requested.emit("person", pid, ""))
		col.add_child(name)
		var who_row := _UI.hflow(col, 4, 2)
		who_row.alignment = FlowContainer.ALIGNMENT_CENTER
		var r_sect_s: String = str(r.get("sect", ""))
		if r_sect_s != "":
			var s_grp := _UI.hbox(who_row, 3)
			var s_tex: Texture2D = UiSymbols.tex("sect")
			if s_tex != null:
				var sic: TextureRect = _UI.tex_rect(s_grp, s_tex, Vector2(15, 15))
				sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_UI.lbl(s_grp, r_sect_s, 0, null, false, &"RowLabel")
		else:
			_UI.lbl(who_row, _t("ui.rank.loose_cultivator"), 0, null, false, &"RowLabel")
		var tail_parts: Array = [str(r.stage)] + ([str(r.get("realm", ""))] if str(view.get("which", "")) == "top" else [])
		var tail_txt: String = " · ".join(tail_parts.filter(func(x): return str(x) != ""))
		if tail_txt != "":
			_UI.lbl(who_row, "· " + tail_txt, 0, null, false, &"RowLabel")
		var pw_row := _UI.hbox(col, 4)
		pw_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var pw_ic: Texture2D = UiSymbols.tex("rating")
		if pw_ic != null:
			var pic: TextureRect = _UI.tex_rect(pw_row, pw_ic, Vector2(16, 16))
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pw := _UI.lbl(
			pw_row,
			(
				_t("ui.rank.power")
				+ " "
				+ ("~" if str(r.state) == "provisional" else "")
				+ HudReadouts.stones_text(float(r.power))
				+ ((" (" + _t("ui.rank.stale") + ")") if str(r.state) == "stale" else "")
			),
			0,
			null,
			false,
			&"HeadingLabel"
		)
		pw.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.accessibility_name = "%s, %s, %s" % [_ordinal(int(r.rank)), str(r.name), pw.text]


## Styles a realm tab with a crisp 2 px antique-brass (#C9A25A) active border when selected.
static func _style_tab_button(b: Button, active: bool) -> void:
	_UI.style_tab_active(b, active)


func _col_widths() -> Dictionary:
	if compact:
		return {
			"rank": 46,
			"medal": 30,
			"sect": 0,
			"realm": 74,
			"stage": 212,
			"power": 82,
			"change": 54,
			"fights": 44,
			"sep": 6
		}
	return {
		"rank": 54,
		"medal": 36,
		"sect": 192,
		"realm": 90,
		"stage": 222,
		"power": 92,
		"change": 64,
		"fights": 50,
		"sep": 8
	}


func _column_head() -> void:
	var cw: Dictionary = _col_widths()
	var h := _UI.hbox(null, int(cw.sep), "ColumnHead")
	var cols: Array = [
		["#", int(cw.rank), false],
		["", int(cw.medal), false],
		[_t("ui.rank.name"), 0, false],
		[_t("ui.map.sect"), int(cw.sect), false],
		[_t("ui.rank.stage"), int(cw.stage), false],
		[_t("ui.fight_card.power"), int(cw.power), true],
		[_t("ui.char.change"), int(cw.change), true],
		[_t("ui.rank.fights"), int(cw.fights), true]
	]
	if str(view.get("which", "")) == "top":
		cols.insert(4, [_t("ui.rank.realm"), int(cw.realm), false])  # the Vấn Đỉnh Bảng holds two realms (rule 9); after #, portrait, Name, Sect
	if compact:
		cols.remove_at(3)  # the compact layout drops the Sect column (after #, portrait, Name) (the sect is in the row's tooltip and name)
	for spec in cols:
		var l := _UI.lbl(null, str(spec[0]), 0, null, false, &"RowLabel")
		if bool(spec[2]):
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if str(spec[0]) == _t("ui.char.change"):
			_UI.ctl(
				l,
				{
					"mf": Control.MOUSE_FILTER_STOP,
					"tip":
					{
						"title": _t("ui.rank.change_since_last_season"),
						"summary": _t("ui.rank.places_climbed_or_lost_since_the_season_s_re")
					}
				}
			)
		if int(spec[1]) > 0:
			l.custom_minimum_size = Vector2(int(spec[1]), 0)
		else:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
	_into.add_child(h)
	_UI.filigree_rule(_into, 8.0)


var _tint_prov: bool = false  # some rows are rated: tint the provisional ones


func _row(r: Dictionary) -> void:
	var cw: Dictionary = _col_widths()
	var h := HBoxContainer.new()
	var rk_val: int = int(r.get("rank", 0))
	var rname: String = str(r.get("name", ""))
	var rsect: String = str(r.get("sect", ""))
	var rstage: String = str(r.get("stage", ""))
	var rstate: String = str(r.get("state", ""))
	var rpower: float = float(r.get("power", 0.0))
	var rn: int = int(r.get("n", 0))
	h.name = "Rank_%d" % rk_val
	h.add_theme_constant_override("separation", int(cw.sep))
	var you: bool = bool(r.get("you", false))
	if rk_val >= 1 and rk_val <= 3:
		var seal_txt: String = _ordinal(rk_val) + (" ▶" if you else "")
		h.add_child(_make_rank_seal(rk_val, seal_txt, int(cw.rank), 11 if compact else 12, 12 if compact else 13))
	else:
		_UI.ctl(
			_UI.lbl(h, "%d%s" % [rk_val, " ▶" if you else ""]),
			{"min": Vector2(int(cw.rank), 0), "sfv": Control.SIZE_SHRINK_CENTER}
		)
	h.add_child(Illustrated.medallion(PortraitPicker.texture_for(r.get("portrait", {})), float(cw.medal)))
	var name := _UI.link(null, rname + (" (" + _t("ui.rank.you") + ")" if you else ""))
	_UI.ctl(name, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER})
	LinkStyle.apply(name, "person", "neutral", "paper")
	var pid: String = str(r.get("id", ""))
	if not you:
		name.pressed.connect(func(): open_requested.emit("person", pid, ""))
	h.add_child(name)
	var prov: bool = rstate == "provisional"
	var mv_txt: String = move_text(r)
	var power_txt: String = (
		("~" if prov else "")
		+ HudReadouts.stones_text(rpower)
		+ (" (" + _t("ui.rank.stale") + ")" if rstate == "stale" else "")
	)
	var cells2: Array = [
		["sect", rsect if rsect != "" else "—", int(cw.sect), false],
		["stage", rstage, int(cw.stage), false],
		["power", power_txt, int(cw.power), true],
		["change", mv_txt, int(cw.change), true],
		["fights", "%d" % rn, int(cw.fights), true]
	]
	if str(view.get("which", "")) == "top":
		cells2.insert(1, ["realm", str(r.get("realm", "")), int(cw.realm), false])
	if compact:
		cells2.remove_at(0)
	for cell in cells2:
		var ckind: String = str(cell[0])
		var ctxt: String = str(cell[1])
		var cmin: int = int(cell[2])
		var cright: bool = bool(cell[3])
		if ckind == "power":
			var pbox := _UI.hbox(h, 3, "PowerCell")
			pbox.alignment = BoxContainer.ALIGNMENT_END
			pbox.custom_minimum_size = Vector2(cmin, 0)
			pbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var rtex: Texture2D = UiSymbols.tex("rating")
			if rtex != null:
				var ic_px: float = 14.0 if compact else 16.0
				var pic: TextureRect = _UI.tex_rect(pbox, rtex, Vector2(ic_px, ic_px))
				pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var pl := _UI.lbl(pbox, ctxt)
			pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			continue
		var l := _UI.lbl(null, ctxt)
		_UI.ctl(l, {"min": Vector2(cmin, 0), "sfv": Control.SIZE_SHRINK_CENTER})
		if cright:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if ckind == "sect" and rsect != "":
			_attach_label_lead_icon(l, UiSymbols.tex("sect"), 15.0, 4.0)
		elif ckind == "realm" and ctxt != "":
			var rid_r: String = UiSymbols.realm_id_from_text(ctxt)
			if rid_r != "":
				_attach_label_lead_icon(l, UiSymbols.tex(rid_r), 16.0, 4.0)
		elif ckind == "change":
			if ctxt.begins_with("▲"):
				l.add_theme_color_override(&"font_color", RosewoodTheme.SEMANTIC_GOOD_PAPER)
			elif ctxt.begins_with("▼"):
				l.add_theme_color_override(&"font_color", RosewoodTheme.SEMANTIC_BAD_PAPER)
			elif ctxt == "new":
				l.add_theme_color_override(&"font_color", Illustrated.GILT)
		h.add_child(l)
	if prov and not you and _tint_prov:  # a provisional tint (weak-point review 2026-11-24): an estimate reads as one
		# among rated rows; when nearly everyone is still provisional (a new world) the header says so instead
		h.modulate = Color(1, 1, 1, 0.68)
	h.focus_mode = Control.FOCUS_ALL
	h.accessibility_name = (
		"%s, %s, %s, %s, %s %s%s, %d %s%s"
		% [
			_ordinal(rk_val),
			rname,
			rsect if rsect != "" else _t("ui.rank.no_sect"),
			rstage,
			_t("ui.rank.power"),
			(_t("ui.rank.about") + " ") if prov else "",
			HudReadouts.stones_text(rpower),
			rn,
			_t("ui.rank.rated_fights"),
			(", " + _t("ui.rank.you")) if you else ""
		]
	)
	h.accessibility_name += (
		", "
		+ _t("ui.rank.since_last_season")
		+ " "
		+ {"new": _t("ui.rank.new_in_this_list"), "=": _t("ui.rank.no_change"), "—": _t("ui.rank.no_results_yet")}.get(
			move_text(r), move_text(r).replace("▲", _t("ui.rank.up")).replace("▼", _t("ui.rank.down"))
		)
	)
	TooltipLayer.set_tip(
		h,
		{
			"id": pid,
			"title": rname + ((" · " + rsect) if rsect != "" else ""),
			"fact":
			_t(
				"ui.rank.rating_base_offset",
				{
					"p0": "%.1f" % (float(r.get("rating", rpower))),
					"p1": "%.1f" % (float(r.get("base", rpower))),
					"p2": "%+.1f" % (float(r.get("offset", 0.0)))
				}
			),
			"summary":
			(
				_t("ui.rank.provisional_from_realm_and_stage_until_a_pan")
				if prov
				else (_t("ui.rank.stale_the_build_changed_since_the_last_panel") if rstate == "stale" else "")
			)
		}
	)
	if you:
		var frame := PanelContainer.new()
		var fsb := Illustrated.box(Color("#EFE2BE"), Illustrated.BRASS, 2, 0.0, 3)
		fsb.content_margin_top = 3.0
		fsb.content_margin_bottom = 3.0
		fsb.expand_margin_left = 4.0
		fsb.expand_margin_right = 4.0
		frame.add_theme_stylebox_override("panel", fsb)
		frame.name = h.name
		h.name = "RankYou"
		frame.add_child(h)
		_into.add_child(frame)
		_me_row = h
	else:
		_into.add_child(h)
	_rows_by_rank[rk_val] = h


## The Change cell of row [param r]: ▲N climbed, ▼N fell, "=" held, "new" entered the list, "—" before any results.
static func move_text(r: Dictionary) -> String:
	if bool(r.get("new", false)):
		return "new"
	var m: int = int(r.get("move", 0))
	if m > 0:
		return "▲%d" % m
	if m < 0:
		return "▼%d" % -m
	return "=" if bool(r.get("has_prev", false)) else "—"


func _gap(a: int, b: int, rows: Array) -> void:
	var key: String = "%d-%d" % [a, b]
	if _expanded_gaps.has(key):
		for rk in range(a, b + 1):
			_row(rows[rk - 1])
		return
	var g := _UI.btn(
		_into,
		"  …  " + _t("ui.rank.ranks_people_show", {"p0": a, "p1": b, "p2": b - a + 1}),
		_open_gap.bind(key),
		"Gap_" + key
	)
	g.flat = true
	g.alignment = HORIZONTAL_ALIGNMENT_LEFT


func _jump_me() -> void:
	if _me_row != null:
		_scroll_to(_me_row)
		_me_row.grab_focus()


func _open_gap(key: String) -> void:
	_expanded_gaps[key] = true
	_rebuild()


func _on_search(_text: String) -> void:
	_rebuild()
	_search.grab_focus()
	_search.caret_column = _search.text.length()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.is_pressed() and not ke.is_echo() and ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			_search.grab_focus()
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c in [_search, _count]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()
