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
var _entry_rows: Array = []   # [Control, folded text] on the index
var _pane: Control = null     # the right pane the index or the article builds into
var _nav_buttons: Dictionary = {}   # category id -> Button in Contents
var _active_cat: String = ""        # currently selected/visible category in Contents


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
	return _t("ui.map.wiki") + ": " + str(v.get("title", "")) + ((" (" + str(v.name_vi) + ")") if str(v.get("name_vi", "")) != "" else "")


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
	if not compact and not nav.is_empty():   # the Contents pinned on the left, scrolling on its own
		use_side(270, true)
		_build_nav(Illustrated.ground(side), nav, v)
	_pane = right
	if bool(v.get("index", false)):
		_build_index(v)
	elif bool(v.get("unknown", false)):
		_pane = Illustrated.inset(right, "")
		line(_t("ui.wiki.no_entry_for_this_word_yet"), _pane)
		_link(_t("ui.wiki.index"), "")
	else:
		_build_entry(v)
	var pad_bottom := Control.new()
	pad_bottom.custom_minimum_size = Vector2(0, 8)
	pad_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		var box: VBoxContainer = section_in(_pane, str(cat.id), "%s (%d)" % [_t_dyn(str(cat.title)), entries.size()])
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 14)
		flow.add_theme_constant_override("v_separation", 6)
		box.add_child(flow)
		for e in entries:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 6)
			flow.add_child(cell)
			if str(e.get("icon", "")) != "":
				var ic := TextureRect.new()
				ic.texture = PlaceholderArt.texture() if str(e.icon) == "placeholder" else Illustrated.tex(str(e.icon))
				ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				ic.custom_minimum_size = Vector2(32, 32)
				cell.add_child(ic)
			var b := _link(str(e.title) + ((" (" + str(e.name_vi) + ")") if str(e.get("name_vi", "")) != "" else ""), str(e.key), cell)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if str(e.get("summary", "")) != "":
				TooltipLayer.set_tip(b, {"title": str(e.title), "summary": str(e.summary)})
			_entry_rows.append([cell, TextNorm.fold(str(e.title) + " " + str(e.get("name_vi", "")) + " " + str(e.get("summary", "")))])
	_on_search(_search.text)


# The Contents pane: each category as a text button; the current entry's category open with its entries, the
# current one marked, and the active/selected category clearly highlighted.
func _build_nav(parent: Control, nav: Array, v: Dictionary) -> void:
	var box: VBoxContainer = Illustrated.inset(parent, _t("ui.wiki.contents"))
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
		var b := Button.new()
		b.name = "Nav_" + cid
		b.theme_type_variation = &"TextButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = ("▾ " if mine else "") + "%s (%d)" % [_t_dyn(str(cat.title)), entries.size()]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
				if str(e.key) == cur:
					var here := Label.new()
					here.text = "    ▸ " + str(e.title)
					here.theme_type_variation = &"RowLabel"
					here.add_theme_color_override("font_color", Illustrated.CINNABAR)
					box.add_child(here)
				else:   # indented by a margin, not spaces (spaces would be underlined with the link)
					var m := MarginContainer.new()
					m.add_theme_constant_override("margin_left", 18)
					box.add_child(m)
					_link(str(e.title), str(e.key), m).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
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
			var hi := StyleBoxFlat.new()
			hi.bg_color = Color(Illustrated.CINNABAR, 0.14)
			hi.border_color = Illustrated.CINNABAR
			hi.border_width_left = 3
			hi.set_corner_radius_all(2)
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
	_pane = Illustrated.inset(_pane, _t_dyn(str(v.get("category", ""))))
	_pane.get_parent().name = "Article"
	if str(v.get("icon", "")) != "":   # the entry's own art, large (a trait medallion, an item icon)
		var pic := TextureRect.new()
		pic.name = "EntryArt"
		pic.texture = PlaceholderArt.texture() if str(v.icon) == "placeholder" else Illustrated.tex(str(v.icon))
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.custom_minimum_size = Vector2(112, 112)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		header.add_child(pic)
	if str(v.get("summary", "")) != "":
		var s := Label.new()
		s.text = str(v.summary)
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		header.add_child(s)
	var segs: Array = Array(v.get("body", []))
	if not segs.is_empty():
		var rt := RichTextLabel.new()
		rt.name = "Body"
		rt.bbcode_enabled = true
		rt.fit_content = true
		rt.scroll_active = false
		rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var text: String = ""
		for seg in segs:
			if seg is Dictionary:
				text += "[url=%s][u]%s[/u][/url]" % [str(seg.key), str(seg.text)]
			else:
				text += str(seg).replace("[", "[lb]")
		rt.text = text
		rt.meta_clicked.connect(func(meta: Variant): open_requested.emit("wiki", str(meta), ""))
		rt.focus_mode = Control.FOCUS_ALL
		rt.accessibility_name = rt.get_parsed_text()
		_pane.add_child(rt)
		for seg in segs:   # the highlighted words again as focusable links, for keyboard and screen readers
			if seg is Dictionary:
				_link("→ " + str(seg.text), str(seg.key))
	for f in Array(v.get("facts", [])):
		line(_t_dyn(str(f)), _pane)
	for l in Array(v.get("links", [])):
		_link(str(l.title), str(l.key))
	_link(_t("ui.wiki.index"), "")


func _link(text: String, key: String, parent: Control = null) -> LinkButton:
	var b := LinkButton.new()
	b.text = text
	LinkStyle.apply(b, "term", "", "paper")
	b.accessibility_name = text + ", " + _t("ui.tooltip.opens_in_the_wiki")
	b.pressed.connect(func(): open_requested.emit("wiki", key, ""))
	(parent if parent != null else (_pane if _pane != null else body)).add_child(b)
	return b


func _on_search(text: String) -> void:
	var q: String = TextNorm.fold(text.strip_edges())
	var hit: int = 0
	for r in _entry_rows:
		var m: bool = q == "" or str(r[1]).contains(q)
		(r[0] as Control).modulate.a = 1.0 if m else 0.4   # Searchable list: matches stay, the rest are dimmed in place
		hit += 1 if m else 0
	_count.text = "" if q == "" else _t("ui.codex.matches", {"p0": hit})
	_count.visible = _count.text != ""


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.is_pressed() and not ke.is_echo() and ke.ctrl_pressed and ke.physical_keycode == KEY_F and _search.is_inside_tree():
			_search.grab_focus()
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c in [_search, _count]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()
