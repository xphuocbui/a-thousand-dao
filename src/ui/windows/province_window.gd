class_name ProvinceWindow
extends GameWindow
## The province window (design/ux/province-panel.md; user 2026-11-23: "Design a panel for provinces, learn from eu4 or
## eu5 ... use the unique place catalogue images"; moved into the window host 2026-11-24). EU4's province view and
## EU5's location panel lead its shape: a hero banner with overlaid name/holder cartouche, four painted Illustrated stat
## tiles (population, development, market access, main good), sticky section jump tabs, and five parchment insets on a
## carved rosewood ground (overview, places, economy, works, modifiers). It shows GameQuery.province's copy (Provinces
## rule 3's inventory) and never changes the world. A known place opens its place panel; a Fund action asks for
## fund_building through action_requested.

## The sections, in order (keys are jump targets).
const SECTIONS := [["overview", "Overview"], ["places", "Places"], ["economy", "Economy"], ["works", "Works"],
	["modifiers", "Modifiers"]]
## A raw good class is its kind and rarity band (TradeGoods.class_of: band = ceil(rarity / 2)), so "herb2" is herbs of
## rarity 3-4; the window names it that way.
const GOOD_KINDS := {"herb": "Herbs", "ore": "Ore", "beast": "Beast parts", "special": "Specialties"}
const KIND_NAMES := {"great_seat": "Great sect seat", "minor_seat": "Minor sect seat", "city": "City", "town": "Town", "sect_hall": "Sect hall",
	"market": "Market", "village": "Village", "mine": "Mine", "ruin": "Ruin", "peak": "Peak", "spirit_vein": "Spirit vein",
	"hot_spring": "Hot spring", "lake": "Lake", "forest": "Forest", "beast_lair": "Beast lair", "gorge": "Gorge",
	"volcano": "Volcano", "lava_vent": "Lava vent", "lightning_wood": "Lightning wood", "island": "Island"}

## The province states' names (Provinces States table).
const STATE_NAMES := {"normal": "Normal", "under_connected": "Under-connected", "struck": "Struck", "war_touched": "War-touched"}
## Painted medallion icons for the four header stat tiles.
const STAT_ICONS := {
	"population": "res://assets/icons/ui/prov_pop.png",
	"development": "res://assets/icons/ui/prov_dev.png",
	"access": "res://assets/icons/ui/prov_access.png",
}

## Mortals per settlement unit for the display (ui_hud.json greybox.mortals_per_unit; user decision 2026-11-24).
var mortals_per_unit: float = 1000.0
var _picture: Control = null
var _texts: Dictionary = {}          # section key -> its RichTextLabel (when built as BBCode)
var _section_boxes: Dictionary = {}  # section key -> its inset VBoxContainer
var _tab_buttons: Dictionary = {}    # section key -> its sticky jump Button


func kind() -> String:
	return "provinces"


func window_title(v: Dictionary) -> String:
	var name: String = str(v.get("name", ""))
	return name if name != "" else _t("ui.province.unnamed_land")


## Whether the picture is the missing-art placeholder (no painting for this province; tests).
func shows_placeholder() -> bool:
	return _picture != null and _picture.get_children().any(func(c): return bool(c.get_meta("placeholder", false)))


## The text of section [param key] without markup (tests).
func section_text(key: String) -> String:
	var box: Control = _section_boxes.get(key)
	if box != null:
		var parts: Array = []
		_collect_text(box, parts, true)
		return "\n".join(parts)
	var t: RichTextLabel = _texts.get(key)
	return t.get_parsed_text() if t != null else ""


static func _collect_text(node: Node, out: Array, skip_first_heading: bool = false) -> void:
	for c in node.get_children():
		if skip_first_heading and c is Label and (c as Label).theme_type_variation == &"RowLabel" and out.is_empty() and c.get_index() == 0:
			continue
		if c is RichTextLabel:
			var txt: String = (c as RichTextLabel).get_parsed_text().strip_edges()
			if txt != "":
				out.append(txt)
		elif c is LinkButton:
			var txt: String = (c as LinkButton).text.strip_edges()
			if txt != "":
				out.append(txt)
		elif c is Button:
			var txt: String = (c as Button).text.strip_edges()
			if txt != "":
				out.append(txt)
		elif c is Label:
			var txt: String = (c as Label).text.strip_edges()
			if txt != "":
				out.append(txt)
		else:
			_collect_text(c, out, false)


func jump_to(key: String) -> void:
	for k in _tab_buttons:
		var b: Button = _tab_buttons[k]
		if is_instance_valid(b):
			var is_sel: bool = str(k) == key
			b.button_pressed = is_sel
			b.accessibility_name = (_t("ui.province.jump_to", {"p0": b.text})) + ((", " + _t("ui.dao_do.selected")) if is_sel else "")
	super.jump_to(key)


func _build() -> void:
	_texts.clear()
	_section_boxes.clear()
	_tab_buttons.clear()
	var v: Dictionary = view
	add_theme_constant_override("separation", 3 if compact else 6)
	header.add_theme_constant_override("separation", 2 if compact else 6)
	_build_banner(v)
	header.add_child(_stat_strip(v))
	header.add_child(_build_section_tabs())
	var g: VBoxContainer = Illustrated.ground(body, 4 if compact else 8)
	if compact and g.get_parent() is PanelContainer:
		(g.get_parent() as PanelContainer).add_theme_stylebox_override("panel", Illustrated.box(Illustrated.GROUND, Illustrated.BRASS_DIM, 1, 4.0, 3))
	for sk in SECTIONS:
		var key: String = str(sk[0])
		var box: VBoxContainer = section_in(g, key, _t_dyn(str(sk[1])))
		if compact:
			box.add_theme_constant_override("separation", 3)
			if box.get_parent() is PanelContainer:
				var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 5.0, 2)
				sb.content_margin_top = 4.0
				sb.content_margin_bottom = 4.0
				(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		_section_boxes[key] = box
		match key:
			"places":
				_build_places(v, box)
			"economy":
				_build_economy(v, box)
			"works":
				_build_works(v, box)
			"modifiers":
				_build_modifiers(v, box)
			_:
				_build_bbcode_section(v, key, box)


func _build_banner(v: Dictionary) -> void:
	var han: String = str(v.get("name_han", ""))
	var gloss: String = str(v.get("gloss", ""))
	var kind_s: String = _t("ui.province.wilderness") if str(v.get("kind", "")) == "wilderness" else _t_dyn(KIND_NAMES.get(str(v.get("seat_kind", "")), "Settlement"))
	var bits: Array = [kind_s]
	if str(v.get("region_name", "")) != "":
		bits.append(_t("ui.province.in", {"p0": str(v.region_name)}))
	if str(v.get("holder_name", "")) != "":
		bits.append(_t("ui.map_view.held_by", {"p0": str(v.holder_name)}))
	var sub_text: String = " · ".join(bits)
	var tex: Texture2D = null
	for cid in v.get("art_order", []):
		tex = PortraitPicker.place_painting(int(cid))
		if tex != null:
			break
	var h: float = 76.0 if compact else 142.0
	_picture = Illustrated.framed(tex, Vector2(0, h), _t("ui.illus.no_painting_yet"))
	_picture.name = "Banner"
	header.add_child(_picture)
	# Overlaid dark rosewood/brass cartouche (SectWindow hero pattern): keeps Overview + Land above the fold at 720p
	var plate := PanelContainer.new()
	plate.name = "BannerPlate"
	var psb: StyleBoxFlat = Illustrated.box(Color(0.11, 0.07, 0.05, 0.86), Illustrated.BRASS, 1, 4.0 if compact else 8.0, 2)
	if compact:
		psb.content_margin_left = 7.0
		psb.content_margin_right = 7.0
		psb.content_margin_top = 2.0
		psb.content_margin_bottom = 3.0
	plate.add_theme_stylebox_override("panel", psb)
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_SHRINK_BEGIN
	plate.size_flags_vertical = Control.SIZE_SHRINK_END
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pc := VBoxContainer.new()
	pc.add_theme_constant_override("separation", 0 if compact else 1)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(pc)
	if han != "" or gloss != "":
		var hl := Label.new()
		hl.name = "BannerHan"
		hl.text = han + ("  ·  " + gloss if gloss != "" else "")
		hl.theme_type_variation = &"WoodLabel"
		hl.add_theme_color_override("font_color", Illustrated.BONE)
		hl.add_theme_font_size_override("font_size", 13 if compact else 16)
		hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(hl)
	var sub := Label.new()
	sub.name = "BannerSub"
	sub.text = sub_text
	sub.theme_type_variation = &"WoodLabel"
	sub.add_theme_color_override("font_color", Color(Illustrated.BONE, 0.88))
	sub.add_theme_font_size_override("font_size", 11 if compact else 14)
	if compact:
		sub.add_theme_constant_override("line_spacing", -1)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub.custom_minimum_size = Vector2(180 if compact else 320, 0)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(sub)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 6 if compact else 12)
	pad.add_theme_constant_override("margin_right", 6 if compact else 12)
	pad.add_theme_constant_override("margin_top", 4 if compact else 0)
	pad.add_theme_constant_override("margin_bottom", 4 if compact else 10)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(plate)
	_picture.add_child(pad)


func _build_section_tabs() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "SectionTabs"
	row.add_theme_constant_override("separation", 2 if compact else 4)
	for i in SECTIONS.size():
		var sk: Array = SECTIONS[i]
		var key: String = str(sk[0])
		var b := Button.new()
		b.name = "Tab_" + key
		b.text = _t_dyn(str(sk[1]))
		b.toggle_mode = true
		b.button_pressed = i == 0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 12 if compact else 14)
		if compact:
			b.custom_minimum_size = Vector2(0, 24)
		b.clip_text = false
		b.accessibility_name = (_t("ui.province.jump_to", {"p0": b.text})) + ((", " + _t("ui.dao_do.selected")) if b.button_pressed else "")
		_style_tab_button(b, compact)
		b.pressed.connect(jump_to.bind(key))
		row.add_child(b)
		_tab_buttons[key] = b
	return row


## Styles a section jump tab so the active section shows a crisp 2 px antique-brass (#C9A25A) border and lit wood fill.
static func _style_tab_button(b: Button, is_compact: bool = false) -> void:
	var hpad: float = 4.0 if is_compact else 8.0
	var vpad: float = 2.0 if is_compact else 4.0
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#24160F")
	norm.border_color = Illustrated.BRASS_DIM
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(3)
	norm.content_margin_left = hpad
	norm.content_margin_right = hpad
	norm.content_margin_top = vpad
	norm.content_margin_bottom = vpad
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#362116")
	hov.border_color = Color("#DFB967")
	var prs := norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#422819")
	prs.border_color = Illustrated.BRASS
	prs.set_border_width_all(2)
	var hov_prs := prs.duplicate() as StyleBoxFlat
	hov_prs.bg_color = Color("#4C2F1E")
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", hov_prs)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF3D0"))
	b.add_theme_color_override(&"font_focus_color", Color("#FFF3D0"))
	b.add_theme_color_override(&"font_pressed_color", Color("#FFF5D6"))
	b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF5D6"))


func _build_bbcode_section(v: Dictionary, key: String, box: VBoxContainer) -> void:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_theme_color_override("default_color", Illustrated.INK)
	t.add_theme_font_size_override("normal_font_size", 14 if compact else 15)
	t.add_theme_font_size_override("bold_font_size", 14 if compact else 15)
	t.text = "\n".join(section_lines(v, key))
	t.meta_clicked.connect(_on_link)
	box.add_child(t)
	_texts[key] = t


func _build_places(v: Dictionary, box: VBoxContainer) -> void:
	var places: Array = Array(v.get("places", []))
	if places.is_empty():
		var empty := Label.new()
		empty.text = _t("ui.province.no_named_places_recorded_in_this_province")
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		empty.add_theme_font_size_override("font_size", 13 if compact else 14)
		box.add_child(empty)
		return
	var ids: Dictionary = v.get("place_ids", {})
	for p in places:
		var card := PanelContainer.new()
		var csb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.65), 1, 5.0 if compact else 6.0, 2)
		if compact:
			csb.content_margin_top = 4.0
			csb.content_margin_bottom = 4.0
		card.add_theme_stylebox_override("panel", csb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(card)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 2 if compact else 3)
		card.add_child(col)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 4 if compact else 6)
		col.add_child(head)
		var title_flow := HFlowContainer.new()
		title_flow.add_theme_constant_override("h_separation", 4 if compact else 6)
		title_flow.add_theme_constant_override("v_separation", 2)
		title_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(title_flow)
		var nm: String = str(p.get("name", ""))
		if nm == "":
			nm = _t("ui.province.unnamed")
		var han: String = str(p.get("name_han", ""))
		var kind_s: String = _t_dyn(KIND_NAMES.get(str(p.get("kind", "")), str(p.get("kind", "")).capitalize()))
		var title_s: String = nm + ((" (" + han + ")") if han != "" else "")
		if p.has("id") and ids.has(str(int(p.id))):
			var cid_s: String = str(int(p.id))
			var lb := LinkButton.new()
			lb.name = "PlaceLink_" + cid_s
			lb.text = title_s
			LinkStyle.apply(lb, "person", "neutral", "paper")
			if not lb.has_theme_color_override(&"font_color"):
				for cname in [&"font_color", &"font_focus_color", &"font_pressed_color"]:
					lb.add_theme_color_override(cname, Illustrated.CINNABAR)
				for cname in [&"font_hover_color", &"font_hover_pressed_color"]:
					lb.add_theme_color_override(cname, Illustrated.INK)
			lb.add_theme_font_size_override("font_size", 14 if compact else 15)
			lb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lb.underline = LinkButton.UNDERLINE_MODE_ALWAYS
			lb.pressed.connect(_on_link.bind(cid_s))
			title_flow.add_child(lb)
		else:
			var nl := Label.new()
			nl.text = title_s
			nl.add_theme_color_override("font_color", Illustrated.INK)
			nl.add_theme_font_size_override("font_size", 14 if compact else 15)
			nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			title_flow.add_child(nl)
		var kl := Label.new()
		kl.text = "— " + kind_s
		kl.theme_type_variation = &"RowLabel"
		kl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		kl.add_theme_font_size_override("font_size", 12 if compact else 13)
		kl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_flow.add_child(kl)
		if bool(p.get("new", false)):
			var new_b := _badge(_t("ui.province.new"), Illustrated.CINNABAR, Illustrated.BONE, compact)
			new_b.size_flags_horizontal = Control.SIZE_SHRINK_END
			head.add_child(new_b)
		var desc_bb: String = _place_desc_bbcode(p)
		if desc_bb != "":
			var dt := RichTextLabel.new()
			dt.bbcode_enabled = true
			dt.fit_content = true
			dt.scroll_active = false
			dt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			dt.add_theme_color_override("default_color", Color(Illustrated.INK, 0.92))
			dt.add_theme_font_size_override("normal_font_size", 13 if compact else 14)
			dt.add_theme_font_size_override("italics_font_size", 13 if compact else 14)
			dt.text = desc_bb
			col.add_child(dt)


func _build_economy(v: Dictionary, box: VBoxContainer) -> void:
	var st: Dictionary = v.get("stats", {})
	var prod: Dictionary = st.get("production", {})
	var own: Dictionary = st.get("own_output", {})
	var card_pad: float = 4.0 if compact else 5.0
	var body_fs: int = 13 if compact else 14
	var sub_fs: int = 12 if compact else 13

	if str(v.get("kind", "")) == "wilderness":
		var oh := Label.new()
		oh.text = _t("ui.province.output_gathered_by_its_neighbours")
		oh.theme_type_variation = &"RowLabel"
		oh.add_theme_font_size_override("font_size", body_fs)
		oh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(oh)
		if own.is_empty():
			var none_o := Label.new()
			none_o.text = _t("ui.province.no_recorded_output")
			none_o.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
			none_o.add_theme_font_size_override("font_size", body_fs)
			box.add_child(none_o)
		for k in own:
			var ocard := PanelContainer.new()
			ocard.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, card_pad, 2))
			ocard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(ocard)
			var orow := HBoxContainer.new()
			orow.add_theme_constant_override("separation", 6 if compact else 8)
			ocard.add_child(orow)
			var gl := Label.new()
			gl.text = good_name(str(k))
			gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			gl.add_theme_color_override("font_color", Illustrated.INK)
			gl.add_theme_font_size_override("font_size", body_fs)
			orow.add_child(gl)
			var vl := Label.new()
			vl.text = "%.0f" % float(own[k])
			vl.theme_type_variation = &"RowLabel"
			vl.add_theme_color_override("font_color", Illustrated.GILT)
			vl.add_theme_font_size_override("font_size", body_fs)
			vl.size_flags_horizontal = Control.SIZE_SHRINK_END
			orow.add_child(vl)
		var to: Array = Array(v.get("passes_to", []))
		if not to.is_empty():
			var sep := ColorRect.new()
			sep.color = Color(Illustrated.BRASS_DIM, 0.45)
			sep.custom_minimum_size = Vector2(0, 1)
			box.add_child(sep)
			var ph := Label.new()
			ph.text = _t("ui.province.passed_on_to")
			ph.theme_type_variation = &"RowLabel"
			ph.add_theme_font_size_override("font_size", body_fs)
			box.add_child(ph)
			for t in to:
				var pcard := PanelContainer.new()
				pcard.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.55), 1, card_pad, 2))
				pcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				box.add_child(pcard)
				var pcol := VBoxContainer.new()
				pcol.add_theme_constant_override("separation", 2 if compact else 3)
				pcard.add_child(pcol)
				var who: String = str(t.get("name", "")) if str(t.get("name", "")) != "" else str(t.get("province", ""))
				var share_f: float = float(t.get("share", 0.0))
				var pl := Label.new()
				pl.text = "%s  %d %%" % [who, int(round(share_f * 100.0))]
				pl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				pl.add_theme_color_override("font_color", Illustrated.INK)
				pl.add_theme_font_size_override("font_size", body_fs)
				pcol.add_child(pl)
				pcol.add_child(Illustrated.gauge(share_f, Illustrated.BRASS, 5.0 if compact else 6.0))
		return

	var hdr := Label.new()
	hdr.text = _t("ui.province.production_a_season")
	hdr.theme_type_variation = &"RowLabel"
	hdr.add_theme_font_size_override("font_size", body_fs)
	box.add_child(hdr)
	if prod.is_empty():
		var none_p := Label.new()
		none_p.text = _t("ui.province.no_recorded_output")
		none_p.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		none_p.add_theme_font_size_override("font_size", body_fs)
		box.add_child(none_p)
	for k in prod:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, card_pad, 2))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(card)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 1 if compact else 2)
		card.add_child(col)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6 if compact else 8)
		col.add_child(row)
		var gl := Label.new()
		gl.text = good_name(str(k))
		gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		gl.add_theme_color_override("font_color", Illustrated.INK)
		gl.add_theme_font_size_override("font_size", body_fs)
		row.add_child(gl)
		var vl := Label.new()
		vl.text = "%.0f" % float(prod[k])
		vl.theme_type_variation = &"RowLabel"
		vl.add_theme_color_override("font_color", Illustrated.GILT)
		vl.add_theme_font_size_override("font_size", body_fs)
		vl.size_flags_horizontal = Control.SIZE_SHRINK_END
		row.add_child(vl)
		var from_wild: float = float(prod[k]) - float(own.get(k, 0.0))
		if from_wild > 0.5:
			var wl := Label.new()
			wl.text = _t("ui.province.from_the_wilds", {"p0": ("%.0f" % (from_wild))})
			wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			wl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
			wl.add_theme_font_size_override("font_size", sub_fs)
			col.add_child(wl)
	var sec: Array = Array(st.get("secondary_goods", []))
	if not sec.is_empty():
		var sl := Label.new()
		sl.text = _t("ui.province.also_known_for", {"p0": ", ".join(sec.map(func(g): return good_name(str(g))))})
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.85))
		sl.add_theme_font_size_override("font_size", sub_fs)
		box.add_child(sl)
	var sep := ColorRect.new()
	sep.color = Color(Illustrated.BRASS_DIM, 0.45)
	sep.custom_minimum_size = Vector2(0, 1)
	box.add_child(sep)
	var mh := Label.new()
	mh.text = _t("ui.province.market_access")
	mh.theme_type_variation = &"RowLabel"
	mh.add_theme_font_size_override("font_size", body_fs)
	box.add_child(mh)
	var mcard := PanelContainer.new()
	mcard.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, card_pad, 2))
	mcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(mcard)
	var mcol := VBoxContainer.new()
	mcol.add_theme_constant_override("separation", 2 if compact else 3)
	mcard.add_child(mcol)
	var il := Label.new()
	il.text = _t("ui.province.infrastructure_against_usage", {"p0": int(st.get("infrastructure", 0)), "p1": int(st.get("usage", 0))})
	il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	il.add_theme_color_override("font_color", Illustrated.INK)
	il.add_theme_font_size_override("font_size", body_fs)
	mcol.add_child(il)
	if int(st.get("infra_old", 0)) > 0:
		var ol := Label.new()
		ol.text = _t("ui.province.of_which_old_roads_and_porters", {"p0": int(st.infra_old)})
		ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ol.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		ol.add_theme_font_size_override("font_size", sub_fs)
		mcol.add_child(ol)
	var acc: Variant = st.get("access", null)
	if acc != null:
		var acc_f: float = clampf(float(acc), 0.0, 1.0)
		var fill_c: Color = Color("#2E6B5E") if acc_f >= 0.8 else (Illustrated.BRASS if acc_f >= 0.5 else Illustrated.CINNABAR)
		mcol.add_child(Illustrated.gauge(acc_f, fill_c, 6.0 if compact else 8.0))


## Collapses identical duplicate building entries (same kind, name, level, state, target) into grouped rows in
## first-seen order: [{item: Dictionary, count: int}, ...].
static func group_buildings(buildings: Array) -> Array:
	var groups: Array = []
	var index_by_key: Dictionary = {}
	for raw in buildings:
		var it: Dictionary = raw if raw is Dictionary else {}
		var gk: String = "%s|%s|%d|%s|%d" % [
			str(it.get("kind", "")),
			str(it.get("name", it.get("kind", ""))),
			int(it.get("level", 1)),
			str(it.get("state", "active")),
			int(it.get("target", 0)),
		]
		if index_by_key.has(gk):
			var pos: int = int(index_by_key[gk])
			groups[pos]["count"] = int(groups[pos]["count"]) + 1
		else:
			index_by_key[gk] = groups.size()
			groups.append({"item": it, "count": 1})
	return groups


func _build_works(v: Dictionary, box: VBoxContainer) -> void:
	var st: Dictionary = v.get("stats", {})
	var b: Array = Array(st.get("buildings", []))
	var slots: int = int(st.get("slots", 0))
	var over_cap: bool = b.size() > slots
	var body_fs: int = 13 if compact else 14
	var sub_fs: int = 12 if compact else 13
	var hdr_row := HBoxContainer.new()
	hdr_row.name = "BuildingsHeader"
	hdr_row.add_theme_constant_override("separation", 6)
	box.add_child(hdr_row)
	var hdr := Label.new()
	hdr.name = "BuildingsCount"
	hdr.text = "%s  %d / %d" % [_t("ui.province.buildings"), b.size(), slots]
	hdr.theme_type_variation = &"RowLabel"
	hdr.add_theme_font_size_override("font_size", body_fs)
	hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hdr_row.add_child(hdr)
	if over_cap:
		var severe: bool = slots <= 0 or b.size() >= slots * 2
		var over_col: Color = Illustrated.CINNABAR if severe else Color("#7A4A10")
		hdr.add_theme_color_override("font_color", over_col)
		var over_badge := _badge(_t("ui.province.over_cap"), over_col, Illustrated.BONE, compact)
		over_badge.name = "OverCapBadge"
		TooltipLayer.set_tip(over_badge, {
			"title": _t("ui.province.buildings_over_cap"),
			"fact": "%d / %d (+%d)" % [b.size(), slots, b.size() - slots],
			"summary": _t("ui.province.this_province_holds_more_buildings_than_its"),
		})
		hdr_row.add_child(over_badge)
	var grouped: Array = group_buildings(b)
	for gi in grouped.size():
		var entry: Dictionary = grouped[gi]
		var it: Dictionary = entry["item"]
		var count: int = int(entry["count"])
		var lv: int = int(it.get("level", 1))
		var card := PanelContainer.new()
		card.name = "BuildingCard_%d" % gi
		var bsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, 4.0 if compact else 5.0, 2)
		if compact:
			bsb.content_margin_top = 3.0
			bsb.content_margin_bottom = 3.0
		card.add_theme_stylebox_override("panel", bsb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(card)
		var bcol := VBoxContainer.new()
		bcol.add_theme_constant_override("separation", 2 if compact else 3)
		card.add_child(bcol)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6 if compact else 8)
		bcol.add_child(row)
		var left := HFlowContainer.new()
		left.add_theme_constant_override("h_separation", 5 if compact else 6)
		left.add_theme_constant_override("v_separation", 2)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(left)
		var nm := Label.new()
		nm.name = "BuildingName"
		nm.text = _t_dyn(str(it.get("name", it.get("kind", ""))))
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.add_theme_color_override("font_color", Illustrated.INK)
		nm.add_theme_font_size_override("font_size", body_fs)
		left.add_child(nm)
		if count > 1:
			var mult_badge := _badge("×%d" % count, Color("#5E4316"), Color("#FFF5D6"), compact)
			mult_badge.name = "CountBadge"
			mult_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			left.add_child(mult_badge)
		var lv_lbl := Label.new()
		lv_lbl.name = "BuildingLevel"
		lv_lbl.text = "· " + (_t("ui.abode.level", {"p0": lv}))
		lv_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lv_lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.72))
		lv_lbl.add_theme_font_size_override("font_size", sub_fs)
		left.add_child(lv_lbl)
		var pips := Label.new()
		pips.name = "BuildingPips"
		pips.text = level_pips(lv)
		pips.add_theme_color_override("font_color", Illustrated.GILT)
		pips.add_theme_font_size_override("font_size", body_fs)
		pips.size_flags_horizontal = Control.SIZE_SHRINK_END
		pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pips)
		var state_s: String = str(it.get("state", "active"))
		if state_s != "active":
			var st_lbl: String = _state_plain(it)
			var bg: Color = Illustrated.CINNABAR if state_s in ["ruined", "unpaid"] else Color("#5E4316")
			var badge := _badge(st_lbl, bg, Illustrated.BONE, compact)
			badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			bcol.add_child(badge)
		elif str(it.get("kind", "")) == "talisman_hall":
			var open_ts := Button.new()
			open_ts.name = "OpenTalismanWorkshop_talisman_hall"
			open_ts.text = _t("ui.abode.open_talisman_workshop")
			open_ts.theme_type_variation = &"TextButton"
			open_ts.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			open_ts.accessibility_name = _t("ui.province.open_talisman_workshop_from_talisman_hall")
			TooltipLayer.set_tip(open_ts, {
				"title": _t("ui.abode.talisman_workshop"),
				"summary": _t("ui.province.open_the_talisman_workshop_tab_1_with_this_t"),
			})
			open_ts.pressed.connect(func(): open_requested.emit("talismans", "tab:0|return:map", ""))
			bcol.add_child(open_ts)
	for i in maxi(0, slots - b.size()):
		var slot_card := PanelContainer.new()
		slot_card.add_theme_stylebox_override("panel", Illustrated.recess(Color(Illustrated.PAPER_TILE, 0.55), Color(Illustrated.BRASS_DIM, 0.45), 1, 3.0 if compact else 4.0, 2))
		slot_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var el := Label.new()
		el.text = _t("ui.province.empty_slot")
		el.add_theme_color_override("font_color", Color(Illustrated.INK, 0.72))
		el.add_theme_font_size_override("font_size", sub_fs)
		slot_card.add_child(el)
		box.add_child(slot_card)
	var orders: Array = Array(v.get("orders", []))
	if not orders.is_empty():
		var sep := ColorRect.new()
		sep.color = Color(Illustrated.BRASS_DIM, 0.45)
		sep.custom_minimum_size = Vector2(0, 1)
		box.add_child(sep)
		var oh := Label.new()
		oh.text = _t("ui.province.fund_for_your_sect")
		oh.theme_type_variation = &"RowLabel"
		oh.add_theme_font_size_override("font_size", body_fs)
		box.add_child(oh)
		for o in orders:
			var ocard := PanelContainer.new()
			var osb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.7), 1, 5.0 if compact else 6.0, 2)
			if compact:
				osb.content_margin_top = 4.0
				osb.content_margin_bottom = 4.0
			ocard.add_theme_stylebox_override("panel", osb)
			ocard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(ocard)
			var orow := HBoxContainer.new()
			orow.add_theme_constant_override("separation", 6 if compact else 8)
			ocard.add_child(orow)
			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.add_theme_constant_override("separation", 1)
			orow.add_child(info)
			var what: String = _t("ui.province.repair_level_d" if bool(o.get("repair", false)) else "ui.province.level_d", {"p0": int(o.get("level", 1))})
			var price: String = _t("ui.province.linh_thach", {"p0": int(o.get("cost", 0))})
			var title := Label.new()
			title.text = "%s, %s" % [_t_dyn(str(o.get("name", o.kind))), what]
			title.add_theme_color_override("font_color", Illustrated.INK)
			title.add_theme_font_size_override("font_size", body_fs)
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(title)
			var cost_l := Label.new()
			cost_l.text = price
			cost_l.theme_type_variation = &"RowLabel"
			cost_l.add_theme_color_override("font_color", Illustrated.GILT)
			cost_l.add_theme_font_size_override("font_size", sub_fs)
			info.add_child(cost_l)
			var okind: String = str(o.kind)
			var affordable: bool = bool(o.get("affordable", false))
			var btn := Button.new()
			btn.name = "Fund_" + okind
			btn.text = _t("ui.province.fund") if affordable else _t("ui.province.too_costly")
			btn.theme_type_variation = &"CommitButton" if affordable and not locked else &""
			btn.disabled = locked or not affordable
			btn.custom_minimum_size = Vector2(74 if compact else 90, 26 if compact else 30)
			btn.add_theme_font_size_override("font_size", sub_fs)
			btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if not affordable:
				TooltipLayer.set_tip(btn, {"title": _t("ui.province.fund"), "summary": _t("ui.province.not_enough_linh_thach", {"p0": price})})
			elif locked:
				TooltipLayer.set_tip(btn, {"title": _t("ui.province.fund"), "summary": _t("ui.window.locked_event_waits")})
			btn.pressed.connect(func(): _on_link("fund:" + okind))
			orow.add_child(btn)
	var infra := Label.new()
	infra.text = _t("ui.province.road_tiles_river_tiles", {"p0": int(v.get("road_tiles", 0)), "p1": int(v.get("river_tiles", 0))})
	infra.theme_type_variation = &"RowLabel"
	infra.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	infra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	infra.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
	infra.add_theme_font_size_override("font_size", sub_fs)
	box.add_child(infra)


func _build_modifiers(v: Dictionary, box: VBoxContainer) -> void:
	var st: Dictionary = v.get("stats", {})
	var states: Array = Array(st.get("states", []))
	var body_fs: int = 13 if compact else 14
	var sub_fs: int = 12 if compact else 13
	if not states.is_empty():
		var srow := HFlowContainer.new()
		srow.add_theme_constant_override("h_separation", 5 if compact else 6)
		srow.add_theme_constant_override("v_separation", 3 if compact else 4)
		var sl := Label.new()
		sl.text = _t("ui.province.state") + ":"
		sl.theme_type_variation = &"RowLabel"
		sl.add_theme_color_override("font_color", Illustrated.INK)
		sl.add_theme_font_size_override("font_size", sub_fs)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		srow.add_child(sl)
		for x in states:
			var xs: String = str(x)
			var sname: String = _t_dyn(str(STATE_NAMES.get(xs, xs)))
			var bg: Color = Illustrated.CINNABAR if xs in ["struck", "war_touched"] else (Color("#6E4600") if xs == "under_connected" else Color("#4A3623"))
			srow.add_child(_badge(sname, bg, Illustrated.BONE, compact))
		box.add_child(srow)
	var mods: Array = Array(st.get("modifiers", []))
	if mods.is_empty():
		var none_l := Label.new()
		none_l.text = _t("ui.province.no_modifiers_no_works_scars_events_or_polici")
		none_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		none_l.add_theme_color_override("font_color", Color(Illustrated.INK, 0.80))
		none_l.add_theme_font_size_override("font_size", body_fs)
		box.add_child(none_l)
		return
	for m in mods:
		var card := PanelContainer.new()
		var msb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.6), 1, 4.0 if compact else 5.0, 2)
		msb.border_width_left = 3
		msb.content_margin_left = 6.0 if compact else 7.0
		msb.content_margin_right = 6.0 if compact else 7.0
		card.add_theme_stylebox_override("panel", msb)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ml := Label.new()
		ml.text = "%s — %s" % [str(m.get("text", "")), str(m.get("source", ""))]
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ml.add_theme_color_override("font_color", Illustrated.INK)
		ml.add_theme_font_size_override("font_size", body_fs)
		card.add_child(ml)
		box.add_child(card)


static func _badge(text: String, bg: Color, fg: Color, is_compact: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := Illustrated.recess(bg, Illustrated.BRASS_DIM, 1, 3.0, 3)
	sb.content_margin_left = 5.0 if is_compact else 6.0
	sb.content_margin_right = 5.0 if is_compact else 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", fg)
	l.add_theme_font_size_override("font_size", 11 if is_compact else 12)
	p.add_child(l)
	return p


func _on_link(meta: Variant) -> void:
	if str(meta).begins_with("fund:"):   # Stage 8: Provinces rule 9, the player funds a building for their sect
		action_requested.emit("fund_building", [Provinces.rid(int(view.get("id", 0))), str(meta).substr(5)])
		return
	var sid: String = str(Dictionary(view.get("place_ids", {})).get(str(meta), ""))
	if sid != "":
		open_requested.emit("place", sid, "")


func _stat_strip(v: Dictionary) -> GridContainer:
	var strip := GridContainer.new()
	strip.name = "StatStrip"
	strip.columns = 4 if compact else 2
	strip.add_theme_constant_override("h_separation", 3 if compact else 6)
	strip.add_theme_constant_override("v_separation", 0 if compact else 6)
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st: Dictionary = v.get("stats", {})
	var wild: bool = str(v.get("kind", "")) == "wilderness"
	var acc: Variant = st.get("access", null)
	var good: String = str(st.get("main_good", ""))
	var items: Array = [
		["population", _t("ui.province.population"), "—" if wild else "%s / %s" % [people(float(st.get("population", 0)), mortals_per_unit),
				people(float(st.get("capacity", 0)), mortals_per_unit)],
			_t("ui.province.mortals_now_capacity_provinces_f3_one_settle", {"p0": people(1.0, mortals_per_unit)}),
			_t("ui.province.population")],
		["development", _t("ui.province.development"), str(int(st.get("development", 0))), _t("ui.province.built_levels_plus_population_units_a_display"),
			_t("ui.province.dev")],
		["access", _t("ui.province.access"), "—" if acc == null else "%d %%" % int(round(float(acc) * 100.0)),
			_t("ui.province.market_access_infrastructure_usage_at_most_1"),
			_t("ui.province.access")],
		["main_good", _t("ui.province.main_good"), good_name(good) if good != "" else _t("ui.fight.none"), _t("ui.province.the_class_with_the_largest_potential_provinc"),
			_t("ui.province.main_good")],
	]
	for it in items:
		var icon_path: String = str(STAT_ICONS.get(str(it[0]), ""))
		var icon_tex: Texture2D = Illustrated.tex(icon_path)
		var tile: PanelContainer
		if compact:
			tile = _compact_stat_cell(icon_tex, str(it[4]), str(it[2]), str(it[1]))
		else:
			tile = Illustrated.tile(icon_tex, str(it[1]), str(it[2]), "", 0.0)
		tile.name = "Stat_" + str(it[0])
		TooltipLayer.set_tip(tile, {"title": str(it[1]), "fact": str(it[2]), "summary": str(it[3])})
		strip.add_child(tile)
	return strip


func _compact_stat_cell(icon: Texture2D, label_s: String, value_s: String, full_label_s: String = "") -> PanelContainer:
	var tile := PanelContainer.new()
	var sb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 4.0, 2)
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	tile.add_theme_stylebox_override("panel", sb)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.focus_mode = Control.FOCUS_ALL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	tile.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 3)
	col.add_child(head)
	if icon != null:
		var ic := TextureRect.new()
		ic.name = "TileIcon"
		ic.texture = icon
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.custom_minimum_size = Vector2(14, 14)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(ic)
	var ll := Label.new()
	ll.name = "TileLabel"
	ll.text = label_s
	ll.theme_type_variation = &"RowLabel"
	ll.add_theme_font_size_override("font_size", 11)
	ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ll.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(ll)
	var vl := Label.new()
	vl.name = "TileValue"
	vl.text = value_s
	vl.theme_type_variation = &"HeadingLabel"
	vl.add_theme_font_size_override("font_size", 10 if value_s.length() >= 18 else (11 if value_s.length() >= 13 else (12 if value_s.length() >= 9 else 14)))
	vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(vl)
	var a11y_label: String = full_label_s if full_label_s != "" else label_s
	tile.accessibility_name = "%s %s" % [a11y_label, value_s]
	return tile


## A building's level as pips, five to a row's worth and a count past that (levels have no highest, 2026-11-24).
static func level_pips(lv: int) -> String:
	return "●".repeat(mini(lv, 5)) + "○".repeat(maxi(0, 5 - lv)) + ((" +%d" % (lv - 5)) if lv > 5 else "")


static func _state_plain(b: Dictionary) -> String:
	var T := func(s: String) -> String: return HudReadouts.t_dyn(s)
	match str(b.get("state", "active")):
		"building":
			return T.call("building to level %d") % int(b.get("target", 1))
		"unpaid":
			return T.call("unpaid: counts nothing")
		"ruined":
			return T.call("ruined: needs a repair")
	return ""


## A building's state in words, "" while active (Provinces States): building toward its target, unpaid, ruined.
static func state_text(b: Dictionary) -> String:
	var plain: String = _state_plain(b)
	return ("  [i]%s[/i]" % plain) if plain != "" else ""


static func _place_desc_bbcode(p: Dictionary) -> String:
	var gl: String = str(p.get("gloss", "")).strip_edges().trim_suffix(".")
	var body_bits: Array = []
	if str(p.get("look", "")).strip_edges() != "":
		body_bits.append(str(p.look).strip_edges())
	if str(p.get("lore", "")).strip_edges() != "":
		body_bits.append(str(p.lore).strip_edges())
	var rest: String = " ".join(body_bits)
	if gl != "" and rest != "":
		return "[i]%s[/i] — %s" % [gl, rest]
	if gl != "":
		return "[i]%s[/i]" % gl
	return rest


## A good class's display name: "herb2" -> "Herbs, rarity 3–4" (the kind and its rarity band).
static func good_name(c: String) -> String:
	for k in GOOD_KINDS:
		if c.begins_with(k) and c.substr(k.length()).is_valid_int():
			var band: int = int(c.substr(k.length()))
			return "%s, %s" % [HudReadouts.t_dyn(GOOD_KINDS[k]), HudReadouts.default_loc().t("ui.province.rarity", {"p0": band * 2 - 1, "p1": band * 2})]
	return c


## Mortals shown for [param units] settlement units (user decision 2026-11-24: population as people, 1 unit = 1,000
## mortals; the game computes in units), rounded to the hundred, with thousands separators: 3.4 -> "3,400".
static func people(units: float, per_unit: float = 1000.0) -> String:
	var n: int = int(round(units * per_unit / 100.0)) * 100
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## The BBCode lines of section [param key] for province view [param v] (overview, places, economy, works, modifiers).
## A known place's line is a link ([url=<continent id>]).
static func section_lines(v: Dictionary, key: String) -> Array:
	var T := func(s: String) -> String: return HudReadouts.t_dyn(s)
	var st: Dictionary = v.get("stats", {})
	var lines: Array = []
	match key:
		"overview":   # the lore and the land
			if str(v.get("lore", "")) != "":
				lines.append(str(v.lore))
				lines.append("")
			lines.append("[b]%s[/b]" % T.call("Land"))
			var land: Dictionary = v.get("land", {})
			for k in land:
				lines.append("  %s  %d %%" % [str(k).replace("_", " ").capitalize(), int(round(float(land[k]) * 100.0))])
			lines.append("  " + T.call("%d tiles, height %d–%d m") % [int(v.get("tiles", 0)), int(float(v.get("elev_mean", 0))), int(float(v.get("elev_max", 0)))])
			var water: Array = []
			if int(v.get("river_tiles", 0)) > 0:
				water.append(T.call("a river (%d tiles)") % int(v.river_tiles))
			if bool(v.get("coast", false)):
				water.append(T.call("the coast"))
			if not water.is_empty():
				lines.append("  " + T.call("On %s") % T.call(" and ").join(water))
			if str(v.get("lord_name", "")) != "":
				lines.append("")
				lines.append(T.call("Local lord: %s") % str(v.lord_name))
		"places":
			var ids: Dictionary = v.get("place_ids", {})
			for p in v.get("places", []):
				var nm: String = str(p.get("name", ""))
				if nm == "":
					nm = T.call("(unnamed)")
				var kind_s: String = T.call(KIND_NAMES.get(str(p.get("kind", "")), str(p.get("kind", "")).capitalize()))
				var han: String = str(p.get("name_han", ""))
				var line: String = "%s %s — %s" % [nm, ("(" + han + ")") if han != "" else "", kind_s]
				if p.has("id") and ids.has(str(int(p.id))):   # a known place opens its panel
					line = "[color=#84191B][url=%d]%s[/url][/color]" % [int(p.id), line]
				if bool(p.get("new", false)):
					line += "  [color=#84191B][b]%s[/b][/color]" % T.call("NEW")
				lines.append(line)
				var desc_bb: String = _place_desc_bbcode(p)
				if desc_bb != "":
					lines.append("[font_size=13][indent]%s[/indent][/font_size]" % desc_bb)
				lines.append("")
		"economy":
			var prod: Dictionary = st.get("production", {})
			var own: Dictionary = st.get("own_output", {})
			if str(v.get("kind", "")) == "wilderness":
				lines.append("[b]%s[/b]" % T.call("Output, gathered by its neighbours"))
				for k in own:
					lines.append("  %s  %.0f" % [good_name(str(k)), float(own[k])])
				var to: Array = v.get("passes_to", [])
				if not to.is_empty():
					lines.append("")
					lines.append(T.call("Passed on to:"))
					for t in to:
						var who: String = str(t.get("name", "")) if str(t.get("name", "")) != "" else str(t.province)
						lines.append("  %s  %d %%" % [who, int(round(float(t.share) * 100.0))])
			else:
				lines.append("[b]%s[/b]" % T.call("Production a season"))
				for k in prod:
					var from_wild: float = float(prod[k]) - float(own.get(k, 0.0))
					var extra: String = ("  (" + T.call("%.0f from the wilds") % from_wild + ")") if from_wild > 0.5 else ""
					lines.append("  %s  %.0f%s" % [good_name(str(k)), float(prod[k]), extra])
				var sec: Array = st.get("secondary_goods", [])
				if not sec.is_empty():
					lines.append("")
					lines.append(T.call("Also known for: %s") % ", ".join(sec.map(func(g): return good_name(str(g)))))
				lines.append("")
				lines.append("[b]%s[/b]" % T.call("Market access"))
				lines.append("  " + T.call("Infrastructure %d against usage %d") % [int(st.get("infrastructure", 0)), int(st.get("usage", 0))])
				if int(st.get("infra_old", 0)) > 0:
					lines.append("  " + T.call("of which old roads and porters: %d") % int(st.infra_old))
		"works":
			var b: Array = st.get("buildings", [])
			var cap_slots: int = int(st.get("slots", 0))
			var cap_note: String = (" (%s)" % T.call("over cap")) if b.size() > cap_slots else ""
			lines.append("[b]%s[/b]  %d / %d%s" % [T.call("Buildings"), b.size(), cap_slots, cap_note])
			for entry in group_buildings(b):
				var it: Dictionary = entry["item"]
				var cnt: int = int(entry["count"])
				var lv: int = int(it.get("level", 1))
				var mult: String = (" ×%d" % cnt) if cnt > 1 else ""
				lines.append("  %s%s · %s  %s%s" % [T.call(str(it.get("name", it.get("kind", "")))), mult, T.call("level %d") % lv, level_pips(lv), state_text(it)])
			for i in maxi(0, cap_slots - b.size()):
				lines.append("  [i]%s[/i]" % T.call("empty slot"))
			var orders: Array = v.get("orders", [])
			if not orders.is_empty():   # Stage 8: what the player could fund for their sect here
				lines.append("")
				lines.append("[b]%s[/b]" % T.call("Fund for your sect"))
				for o in orders:
					var what: String = (T.call("repair level %d") if bool(o.get("repair", false)) else T.call("level %d")) % int(o.get("level", 1))
					var price: String = T.call("%d linh thạch") % int(o.get("cost", 0))
					if bool(o.get("affordable", false)):
						lines.append("  [color=#84191B][url=fund:%s]%s[/url][/color]  %s, %s — %s" % [str(o.kind), T.call("Fund"), T.call(str(o.get("name", o.kind))), what, price])
					else:
						lines.append("  [i]%s[/i]  %s, %s — %s" % [T.call("too costly"), T.call(str(o.get("name", o.kind))), what, price])
			lines.append("")
			lines.append(T.call("Road tiles %d · river tiles %d") % [int(v.get("road_tiles", 0)), int(v.get("river_tiles", 0))])
		"modifiers":
			var states: Array = st.get("states", [])
			if not states.is_empty():   # Stage 7-8: the province states (Provinces States table)
				lines.append("[b]%s[/b]  %s" % [T.call("State"), ", ".join(states.map(func(x): return T.call(str(STATE_NAMES.get(str(x), str(x))))))])
				lines.append("")
			var mods: Array = st.get("modifiers", [])
			if mods.is_empty():
				lines.append(T.call("No modifiers: no works, scars, events or policies touch this province yet."))
			for m in mods:
				lines.append("  %s — %s" % [str(m.get("text", "")), str(m.get("source", ""))])
	return lines
