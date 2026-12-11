class_name WikiWindow
extends GameWindow
## The in-game wiki (design/ux/wiki.md) in the window host: an index of categories with search, and entries whose
## highlighted words and related names are links to other entries (one history step each). Built from
## [method WikiData.view]; read-only. Illustrated (user 2026-11-24): the index is a parchment inset per category with
## a flow of entries, each its link beside its trait medallion or item icon where it has one (the PlaceholderArt
## stripes when that art is missing); an entry opens with its icon framed large.
## Two panes (weak-point review 2026-11-24: "a link dump"): a Contents inset on the left lists the categories (on the
## index each jumps to its section; on an entry its own category opens to show the entry's neighbours, the others go
## back to the index), and the index or the article fills the right. The host adds "nav" (the categories) to an
## entry's view. Compact (1280x720): one pane, as before.

var _search := LineEdit.new()
var _count := Label.new()
var _entry_rows: Array = []  # [Control, folded text] on the index
var _pane: Control = null  # the right pane the index or the article builds into
var _nav_buttons: Dictionary = {}  # category id -> Button in Contents
var _active_cat: String = ""  # currently selected/visible category in Contents


func _update_scroll_cue() -> void:
	# Visible brass scrollbars cleanly carry overflow without bottom fade caret artifacts.
	_more.visible = false


## Window kind identifier for WindowHost routing (`"wiki"`).
func kind() -> String:
	return "wiki"


## Localized title for the Wiki index or current entry page.
func window_title(v: Dictionary) -> String:
	if bool(v.get("index", false)) or bool(v.get("unknown", false)) or bool(v.get("gone", false)):
		return _t("ui.map.wiki")
	return (
		_t("ui.map.wiki")
		+ ": "
		+ str(v.get("title", ""))
		+ ((" (" + str(v.name_vi) + ")") if str(v.get("name_vi", "")) != "" else "")
	)


func _detach_keepers() -> void:
	for c in [_search, _count]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


## Refreshes localized wiki search chrome, contents pane, and index/article in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if is_instance_valid(_search):
		_search.placeholder_text = _t("ui.wiki.search_the_wiki_ctrl_f")
		_search.accessibility_name = _t("ui.wiki.search_the_wiki")
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		var keep_q: String = _search.text if is_instance_valid(_search) else ""
		_detach_keepers()
		super.show_view(view, "", locked)
		if is_instance_valid(_search) and bool(view.get("index", false)):
			_search.text = keep_q
			_on_search(keep_q)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Clears cached wiki entries, category buttons, active category, and search query on session reset.
func reset_session() -> void:
	_entry_rows.clear()
	_nav_buttons.clear()
	_active_cat = ""
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	super.reset_session()


## Returns the search bar on the Wiki index view, or falls back to the base focus target.
func first_focus() -> Control:
	return _search if bool(view.get("index", false)) else super.first_focus()


## Renders the Wiki index or entry view from [param v] for category/section [param section].
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	_detach_keepers()
	_active_cat = section
	super.show_view(v, section, is_locked)
	if bool(v.get("index", false)):
		var vbar: VScrollBar = scroll.get_v_scroll_bar()
		if not vbar.value_changed.is_connected(_on_scroll_changed):
			vbar.value_changed.connect(_on_scroll_changed)
		if _active_cat == "" and not _heading_order.is_empty():
			_active_cat = str(_heading_order[0])
		_refresh_nav_highlight()


func _build() -> void:
	var v: Dictionary = view
	_entry_rows.clear()
	_nav_buttons.clear()
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var right: VBoxContainer = Illustrated.ground(body)
	var nav: Array = Array(v.get("categories", v.get("nav", [])))
	if not compact and not nav.is_empty():  # the Contents pinned on the left, scrolling on its own
		use_side(270, true)
		_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_side_scroll.size_flags_horizontal = Control.SIZE_FILL
		_build_nav(Illustrated.ground(side), nav, v)
	_pane = right
	if bool(v.get("index", false)):
		_build_index(v)
	elif bool(v.get("unknown", false)):
		_pane = Illustrated.inset(right, "", true, "win_wiki")
		line(_t("ui.wiki.no_entry_for_this_word_yet"), _pane)
		_link(_t("ui.wiki.index"), "")
	else:
		_build_entry(v)
	var pad_bottom := Control.new()
	_UI.ctl(pad_bottom, {"min": Vector2(0, 8), "mf": Control.MOUSE_FILTER_IGNORE})
	body.add_child(pad_bottom)


func _build_index(v: Dictionary) -> void:
	_search.placeholder_text = _t("ui.wiki.search_the_wiki_ctrl_f")
	_search.accessibility_name = _t("ui.wiki.search_the_wiki")
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	header.add_child(_search)
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	header.add_child(_count)
	for cat in Array(v.get("categories", [])):
		var entries: Array = Array(cat.get("entries", []))
		var cid: String = str(cat.id)
		var box: VBoxContainer = section_in(
			_pane, cid, "%s (%d)" % [_t_dyn(str(cat.title)), entries.size()], true, _cat_icon_id(cid)
		)
		var flow := _UI.hflow(box, 14, 6)
		for e in entries:
			var cell := _UI.hbox(flow, 6)
			if str(e.get("icon", "")) != "":
				_UI.tex_rect(
					cell,
					PlaceholderArt.texture() if str(e.icon) == "placeholder" else Illustrated.tex(str(e.icon)),
					Vector2(32, 32)
				)
			else:
				var concept_tex: Texture2D = _resolve_key_icon_tex(str(e.get("key", "")))
				if concept_tex != null:
					var ic: TextureRect = _UI.tex_rect(
						cell, concept_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					)
					ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var b := _link(
				str(e.title) + ((" (" + str(e.name_vi) + ")") if str(e.get("name_vi", "")) != "" else ""),
				str(e.key),
				cell
			)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if str(e.get("summary", "")) != "":
				TooltipLayer.set_tip(b, {"title": str(e.title), "summary": str(e.summary)})
			_entry_rows.append(
				[cell, TextNorm.fold(str(e.title) + " " + str(e.get("name_vi", "")) + " " + str(e.get("summary", "")))]
			)
	_on_search(_search.text)


# The Contents pane: each category as a text button; the current entry's category open with its entries, the
# current one marked, and the active/selected category clearly highlighted.
func _build_nav(parent: Control, nav: Array, v: Dictionary) -> void:
	var box: VBoxContainer = Illustrated.inset(parent, _t("ui.wiki.contents"), true, "win_wiki")
	box.add_theme_constant_override("separation", 2)
	box.get_parent().name = "Contents"
	var index: bool = bool(v.get("index", false))
	var cur: String = str(v.get("key", ""))
	if index and _active_cat == "" and not nav.is_empty():
		_active_cat = str(nav[0].id)
	for cat in nav:
		var entries: Array = Array(cat.get("entries", []))
		var cid: String = str(cat.id)
		var mine: bool = entries.any(func(e): return str(e.get("key", "")) == cur)
		if mine:
			_active_cat = cid
		var b := _UI.btn(
			null,
			("▾ " if mine else "") + "%s (%d)" % [_t_dyn(str(cat.title)), entries.size()],
			Callable(),
			"Nav_" + cid,
			&"TextButton"
		)
		_set_btn_icon(b, _cat_icon_id(cid), 16)
		_UI.ctl(
			b,
			{
				"align": HORIZONTAL_ALIGNMENT_LEFT,
				"min": Vector2.ZERO,
				"sfh": Control.SIZE_EXPAND_FILL,
				"clip": true,
				"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS
			}
		)
		if index:
			b.accessibility_name = _t("ui.wiki.go_to_the_section", {"p0": _t_dyn(str(cat.title))})
			b.pressed.connect(_select_category.bind(cid))
		else:
			b.accessibility_name = _t("ui.wiki.back_to_the_index", {"p0": _t_dyn(str(cat.title))})
			b.pressed.connect(func(): open_requested.emit("wiki", "", cid))
		box.add_child(b)
		_nav_buttons[cid] = b
		if mine:
			for e in entries:
				var e_key: String = str(e.get("key", ""))
				var e_tex: Texture2D = _resolve_entry_dict_icon_tex(e)
				var m := MarginContainer.new()
				m.add_theme_constant_override("margin_left", 10)
				m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				box.add_child(m)
				var erow := _UI.hbox(m, 4, "", true)
				if e_tex != null:
					var eic: TextureRect = _UI.tex_rect(
						erow, e_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					)
					eic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					eic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				if e_key == cur:
					var cur_l := _UI.wlbl(erow, "▸ " + str(e.title), 0, Illustrated.CINNABAR, &"RowLabel", "", true)
					cur_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				else:
					var eb := _UI.btn(
						erow,
						str(e.title),
						func(): open_requested.emit("wiki", e_key, ""),
						"Entry_" + e_key.replace(":", "_"),
						&"TextButton"
					)
					_UI.ctl(
						eb,
						{
							"align": HORIZONTAL_ALIGNMENT_LEFT,
							"min": Vector2.ZERO,
							"sfh": Control.SIZE_EXPAND_FILL,
							"sfv": Control.SIZE_SHRINK_CENTER,
							"clip": true,
							"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
							"a11y": str(e.title) + ", " + _t("ui.tooltip.opens_in_the_wiki")
						}
					)
					eb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_refresh_nav_highlight()


## The active/selected category id in Contents (for tests).
func active_category() -> String:
	return _active_cat


func _select_category(cid: String) -> void:
	_active_cat = cid
	_refresh_nav_highlight()
	jump_to(cid)


func _on_scroll_changed(_val: float) -> void:
	if not bool(view.get("index", false)) or _heading_order.is_empty():
		return
	var idx: int = _current_heading_index()
	if idx >= 0 and idx < _heading_order.size():
		var cid: String = str(_heading_order[idx])
		if cid != _active_cat:
			_active_cat = cid
			_refresh_nav_highlight()


func _refresh_nav_highlight() -> void:
	for cid in _nav_buttons:
		var b: Button = _nav_buttons[cid] as Button
		if not is_instance_valid(b):
			continue
		var active: bool = str(cid) == _active_cat
		b.set_meta("active_category", active)
		if active:
			var hi := _UI.sb(Color(Illustrated.CINNABAR, 0.14), Illustrated.CINNABAR, 0, 2)
			hi.border_width_left = 3
			hi.content_margin_left = 7.0
			hi.content_margin_right = 6.0
			hi.content_margin_top = 3.0
			hi.content_margin_bottom = 3.0
			b.add_theme_stylebox_override(&"normal", hi)
			b.add_theme_stylebox_override(&"hover", hi)
			b.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
			b.add_theme_color_override(&"font_hover_color", Illustrated.INK)
		else:
			b.remove_theme_stylebox_override(&"normal")
			b.remove_theme_stylebox_override(&"hover")
			b.remove_theme_color_override(&"font_color")
			b.remove_theme_color_override(&"font_hover_color")


func _build_entry(v: Dictionary) -> void:
	# Carved dark-rosewood Entry Header Plaque at the top of the right pane.
	var plaque := _UI.panel(
		_pane,
		_UI.sb(Color("#24150E"), Illustrated.BRASS, 2, 4, 12.0, 9.0, 2, Color(0.06, 0.03, 0.02, 0.35)),
		"EntryHeaderPlaque",
		true
	)
	var prow := _UI.hbox(plaque, 10, "", true)
	var icon_frame := _UI.panel(prow, _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 1, 4, 4.0, 4.0), "EntryIconFrame")
	icon_frame.custom_minimum_size = Vector2(44, 44)
	icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var entry_tex: Texture2D = _resolve_entry_icon_tex(v)
	var pic := _UI.tex_rect(
		icon_frame,
		entry_tex if entry_tex != null else UiSymbols.tex("win_wiki"),
		Vector2(36, 36),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"EntryArt"
	)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pcol := _UI.vbox(prow, 2, "", true)
	pcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var full_title: String = (
		str(v.get("title", ""))
		+ ((" (" + str(v.get("name_vi", "")) + ")") if str(v.get("name_vi", "")) != "" else "")
	)
	_UI.wlbl(pcol, full_title, 20, Illustrated.BONE, &"HeadingLabel", "EntryTitle", true)
	var sub_txt: String = str(v.get("summary", "")).strip_edges()
	var cat_txt: String = _t_dyn(str(v.get("category", "")))
	if sub_txt != "":
		_UI.wlbl(pcol, sub_txt, 13, Color("#DEC89A"), &"RowLabel", "EntrySubtitle", true)
	elif cat_txt != "":
		_UI.wlbl(pcol, cat_txt, 13, Illustrated.BRASS, &"RowLabel", "EntrySubtitle", true)

	var cat_icon: String = _entry_category_icon_id(v)
	_pane = Illustrated.inset(_pane, cat_txt, true, cat_icon)
	_pane.get_parent().name = "Article"
	var segs: Array = Array(v.get("body", []))
	if not segs.is_empty():
		var rt := _UI.rtl(null, "", Illustrated.INK, 15, "Body", true)
		rt.theme_type_variation = &"PaperRichText"
		var text: String = ""
		for seg in segs:
			if seg is Dictionary:
				var seg_key: String = str(seg.get("key", ""))
				var seg_bb: String = _key_icon_bb(seg_key, 16)
				var url_part: String = "[url=%s][u]%s[/u][/url]" % [seg_key, UiSymbols.escape_bbcode(str(seg.get("text", "")))]
				text += ("%s %s" % [seg_bb, url_part]) if seg_bb != "" else url_part
			else:
				text += UiSymbols.escape_bbcode(str(seg))
		rt.text = text
		rt.meta_clicked.connect(func(meta: Variant): open_requested.emit("wiki", str(meta), ""))
		rt.focus_mode = Control.FOCUS_ALL
		rt.accessibility_name = rt.get_parsed_text()
		_pane.add_child(rt)
		for seg in segs:  # the highlighted words again as focusable links, for keyboard and screen readers
			if seg is Dictionary:
				_icon_link("→ " + str(seg.text), str(seg.key), _pane)
	for f in Array(v.get("facts", [])):
		var fact_txt: String = _t_dyn(str(f))
		var fr: RichTextLabel = _UI.rtxt(
			_pane, UiSymbols.auto_decorate_line(fact_txt, 14, true), 14, Illustrated.INK, true, "", true
		)
		fr.theme_type_variation = &"PaperRichText"
	for l in Array(v.get("links", [])):
		_icon_link(str(l.title), str(l.key), _pane)
	_icon_link(_t("ui.wiki.index"), "", _pane, "win_wiki")


func _icon_link(text: String, key: String, parent: Control, fallback_sym: String = "") -> LinkButton:
	var row := _UI.hbox(parent, 5, "", false)
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var ic_tex: Texture2D = _resolve_key_icon_tex(key) if key != "" else null
	if ic_tex == null and fallback_sym != "":
		ic_tex = UiSymbols.tex(fallback_sym)
	if ic_tex != null:
		var ic: TextureRect = _UI.tex_rect(row, ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := _link(text, key, row)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _link(text: String, key: String, parent: Control = null) -> LinkButton:
	var b := _UI.link(null, text)
	LinkStyle.apply(b, "term", "", "paper")
	b.accessibility_name = text + ", " + _t("ui.tooltip.opens_in_the_wiki")
	b.pressed.connect(func(): open_requested.emit("wiki", key, ""))
	(parent if parent != null else (_pane if _pane != null else body)).add_child(b)
	return b


static func _set_btn_icon(b: Button, sym_id: String, px: int = 16) -> void:
	if sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)
		b.add_theme_constant_override(&"h_separation", 6)


static func _cat_icon_id(cid: String) -> String:
	match cid:
		"terms":
			return "win_wiki"
		"personality":
			return "status_star"
		"callings":
			return "win_dao_do"
		"upbringing":
			return "bubble_people"
		"talent":
			return "tp_ngo_tinh"
		"path":
			return "win_dao_do"
		"lifestyle":
			return "tp_mi_luc"
		"health":
			return "sym_hp"
		"coping":
			return "tp_dao_tam"
		"fate":
			return "sym_karma"
		"gained":
			return "sym_breakthrough"
		"realms":
			return "realm_truc_co"
		"elements":
			return "elem_hon_don"
		"ties":
			return "win_relationships"
		"items_artifact":
			return "sym_artifact"
		"items_pill":
			return "sym_pill"
		"items_herb":
			return "sym_herb"
		"items_material":
			return "sym_forge"
		"items_talisman":
			return "sym_talisman"
		"items_treasure":
			return "sym_reward"
		"formations":
			return "sym_formation"
		"guides":
			return "sym_scroll"
	return "win_wiki"


static func _entry_category_icon_id(v: Dictionary) -> String:
	var key: String = str(v.get("key", ""))
	var colon: int = key.find(":")
	var kind_s: String = key.substr(0, colon) if colon > 0 else "term"
	match kind_s:
		"trait":
			return "status_star"
		"realm":
			return "realm_truc_co"
		"element":
			return "elem_hon_don"
		"tie":
			return "win_relationships"
		"item":
			return "win_inventory"
		"formation":
			return "sym_formation"
		"wiki":
			return "sym_scroll"
	return "win_wiki"


static func _resolve_key_icon_id(raw_key: String) -> String:
	var k: String = raw_key.strip_edges().to_lower()
	if k == "":
		return ""
	var colon: int = k.find(":")
	var prefix: String = k.substr(0, colon) if colon > 0 else "term"
	var slug: String = k.substr(colon + 1) if colon > 0 else k
	match prefix:
		"term", "wiki":
			var tid: String = UiSymbols.term_icon_id(slug)
			if tid != "":
				return tid
			if UiSymbols.path(slug) != "":
				return slug
			return "sym_scroll" if prefix == "wiki" else ""
		"trait":
			var tp: String = "trait:" + slug
			return tp if UiSymbols.path(tp) != "" else "status_star"
		"element", "elem":
			return "elem:" + slug
		"realm":
			return "realm:" + slug
		"tie":
			return "tie:" + slug
		"formation":
			return "sym_formation"
		"item":
			var ip: String = "item:" + slug
			return ip if UiSymbols.path(ip) != "" else "win_inventory"
	return UiSymbols.term_icon_id(slug, prefix)


static func _key_icon_bb(raw_key: String, px: int = 16) -> String:
	var sym_id: String = _resolve_key_icon_id(raw_key)
	return UiSymbols.bb(sym_id, px) if sym_id != "" else ""


static func _resolve_key_icon_tex(raw_key: String) -> Texture2D:
	var k: String = raw_key.strip_edges().to_lower()
	if k.begins_with("trait:"):
		var tid: String = k.substr(6)
		var tp: String = WikiData.trait_icon(tid)
		if tp != "" and tp != "placeholder":
			var loaded: Texture2D = Illustrated.tex(tp)
			if loaded != null:
				return loaded
	var sym_id: String = _resolve_key_icon_id(k)
	return UiSymbols.tex(sym_id) if sym_id != "" else null


static func _resolve_entry_dict_icon_tex(e: Dictionary) -> Texture2D:
	var explicit_icon: String = str(e.get("icon", ""))
	if explicit_icon != "" and explicit_icon != "placeholder":
		var loaded: Texture2D = Illustrated.tex(explicit_icon)
		if loaded != null:
			return loaded
	return _resolve_key_icon_tex(str(e.get("key", "")))


static func _resolve_entry_icon_tex(v: Dictionary) -> Texture2D:
	var explicit_icon: String = str(v.get("icon", ""))
	if explicit_icon == "placeholder":
		return PlaceholderArt.texture()
	if explicit_icon != "":
		var loaded: Texture2D = Illustrated.tex(explicit_icon)
		if loaded != null:
			return loaded
	var key_tex: Texture2D = _resolve_key_icon_tex(str(v.get("key", "")))
	return key_tex if key_tex != null else UiSymbols.tex("win_wiki")


func _on_search(text: String) -> void:
	var q: String = TextNorm.fold(text.strip_edges())
	var hit: int = 0
	for r in _entry_rows:
		var m: bool = q == "" or str(r[1]).contains(q)
		(r[0] as Control).modulate.a = 1.0 if m else 0.4  # Searchable list: matches stay, the rest are dimmed in place
		hit += 1 if m else 0
	_count.text = "" if q == "" else _t("ui.codex.matches", {"p0": hit})
	_count.visible = _count.text != ""


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey:
		var ke := event as InputEventKey
		if (
			ke.is_pressed()
			and not ke.is_echo()
			and ke.ctrl_pressed
			and ke.physical_keycode == KEY_F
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
