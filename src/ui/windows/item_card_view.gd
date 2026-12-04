class_name ItemCardView
extends RefCounted
## Baldur's Gate 3-inspired structured ARPG item card renderer harmonized with the game's
## Carved Rosewood & Brass / Ink-on-Parchment palette ([Illustrated] + [LinkStyle]).
##
## Shared by both [TooltipLayer] (hover/locked item popups) and [InventoryWindow]
## (the Selected side pane). Consumes the pure read-only Dictionary produced by
## [method ItemCard.build] without touching gameplay state or data files (ADR-0006).

const HEADER_BG := Color("#1E140D")
const ICON_BG := Color("#120B07")
const SUBTITLE_BONE := Color("#D4C3A0")
const HERO_VALUE_GOLD := Color("#F6E4BE")
const HERO_LABEL_BONE := Color("#C9A970")
const HERO_DETAIL_BONE := Color("#B8A582")
const FOOTER_BG := Color("#D3C198")
const SEPIA_MUTED := Color("#5B432A")
const RANGE_MUTED := Color("#6B5237")
const MOD_COBALT := Color("#1B3F7B")
const JADE_GOOD := Color("#1B5E38")
const JADE_SET := Color("#195738")
const CINNABAR_BAD := Color("#8B1E20")
const EFFECT_TITLE := Color("#7E2A14")
const EFFECT_BG := Color("#DFCCA4")
const EFFECT_BORDER := Color("#8B4326")
const GRANT_BG := Color("#D6C59E")


static func _t(key: String, params: Dictionary = {}, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	return l.t(key, params)


static func _slot_label(slot_raw: String, loc_override: Loc = null) -> String:
	match slot_raw:
		"weapon":
			return _t("ui.item_card.slot.weapon", {}, loc_override)
		"armour":
			return _t("ui.item_card.slot.armour", {}, loc_override)
		"ring":
			return _t("ui.item_card.slot.ring", {}, loc_override)
		"necklace":
			return _t("ui.item_card.slot.necklace", {}, loc_override)
		"extra":
			return _t("ui.item_card.slot.extra", {}, loc_override)
		"unslotted":
			return _t("ui.item_card.slot.unslotted", {}, loc_override)
	return slot_raw.capitalize()


## Builds the dark rosewood rarity-washed BG3 hero header banner: left column holds the
## rarity-coloured title ([code]TooltipTitle[/code]), subtitle, status flag pills, and large
## hero stat callouts; right column holds an optional [param lock_pill] above the framed
## painted item artwork ([code]ItemCardIconFrame[/code] / [code]ItemCardIcon[/code]).
static func build_header(
	card: Dictionary,
	width: float,
	compact: bool = false,
	icon_tex: Texture2D = null,
	lock_pill: Control = null,
	show_placeholder_if_missing: bool = false
) -> PanelContainer:
	var hdr: Dictionary = card.get("header", {}) if card.get("header") is Dictionary else {}
	var rarity: int = int(hdr.get("rarity", 1))
	var is_unique: bool = bool(hdr.get("unique", false))
	var st: Dictionary = LinkStyle.style_of("item", str(rarity), "wood")
	var rarity_col: Color = st.colour if st.colour is Color else Illustrated.BRASS
	var title_col: Color = st.colour if st.colour is Color else Illustrated.BONE
	var double_trim: bool = is_unique or rarity >= 5
	var washed_bg: Color = HEADER_BG.lerp(rarity_col, 0.13)

	var outer := PanelContainer.new()
	outer.name = "ItemCardHeader"
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if width > 0.0:
		outer.custom_minimum_size = Vector2(width, 0.0)
		outer.size.x = width

	var pad_x: float = 7.0 if compact else 10.0
	var pad_y: float = 6.0 if compact else 8.0
	var content_parent: PanelContainer = outer

	if double_trim:
		var outer_col: Color = rarity_col.lerp(Illustrated.BRASS, 0.35)
		var outer_sb := StyleBoxFlat.new()
		outer_sb.bg_color = washed_bg
		outer_sb.border_color = outer_col
		outer_sb.set_border_width_all(3)   # widened for Godot 4.7 non-feathered rim clarity
		outer_sb.set_corner_radius_all(3)
		outer_sb.set_content_margin_all(2.0)
		outer.add_theme_stylebox_override(&"panel", outer_sb)

		var inner := PanelContainer.new()
		inner.name = "ItemCardHeaderInner"
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var inner_sb := StyleBoxFlat.new()
		inner_sb.bg_color = washed_bg
		inner_sb.border_color = Color(Illustrated.BRASS, 0.72)
		inner_sb.set_border_width_all(1)
		inner_sb.set_corner_radius_all(2)
		inner_sb.content_margin_left = pad_x - 1.0
		inner_sb.content_margin_right = pad_x - 1.0
		inner_sb.content_margin_top = pad_y - 1.0
		inner_sb.content_margin_bottom = pad_y - 1.0
		inner.add_theme_stylebox_override(&"panel", inner_sb)
		outer.add_child(inner)
		content_parent = inner
	else:
		var sb := StyleBoxFlat.new()
		sb.bg_color = washed_bg
		sb.border_color = rarity_col
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(3)
		sb.content_margin_left = pad_x
		sb.content_margin_right = pad_x
		sb.content_margin_top = pad_y
		sb.content_margin_bottom = pad_y
		outer.add_theme_stylebox_override(&"panel", sb)

	# Resolve painted item artwork (or obvious PlaceholderArt when missing and requested)
	var resolved_tex: Texture2D = icon_tex
	var icon_path: String = str(hdr.get("icon", ""))
	if resolved_tex == null and icon_path != "":
		resolved_tex = Illustrated.tex(icon_path)
	if resolved_tex == null and (show_placeholder_if_missing or icon_path != ""):
		resolved_tex = PlaceholderArt.texture()

	var gap: int = 8 if compact else 10
	var icon_px: float = (56.0 if compact else 72.0) if resolved_tex != null else 0.0
	var has_right_col: bool = resolved_tex != null or lock_pill != null
	var right_w: float = maxf(icon_px, 64.0 if lock_pill != null else 0.0) if has_right_col else 0.0
	var chrome_x: float = pad_x * 2.0 + (10.0 if double_trim else 4.0) + (right_w + float(gap) if has_right_col else 0.0)
	var text_w: float = maxf(100.0, width - chrome_x) if width > 0.0 else 0.0

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override(&"separation", gap)
	hrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_parent.add_child(hrow)

	# Left column: Item Name -> Subtitle -> Status Flag Pills -> BG3 Hero Stat Callout
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 2 if compact else 3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(col)

	var title := Label.new()
	title.name = "TooltipTitle"
	title.text = str(hdr.get("name", ""))
	title.theme_type_variation = &"RowLabel"
	title.add_theme_font_size_override(&"font_size", 15 if compact else 16)
	title.add_theme_color_override(&"font_color", title_col)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if text_w > 0.0:
		title.custom_minimum_size = Vector2(text_w, 0.0)
		title.size.x = text_w
	col.add_child(title)

	var subtitle_text: String = str(hdr.get("subtitle", ""))
	if subtitle_text != "":
		var sub := Label.new()
		sub.name = "ItemCardSubtitle"
		sub.text = subtitle_text
		sub.add_theme_font_size_override(&"font_size", 11 if compact else 12)
		sub.add_theme_color_override(&"font_color", SUBTITLE_BONE)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if text_w > 0.0:
			sub.custom_minimum_size = Vector2(text_w, 0.0)
			sub.size.x = text_w
		col.add_child(sub)

	var flags: Array = Array(card.get("flags", [])).duplicate()
	var hdr_is_natal: bool = bool(hdr.get("is_natal", false))
	var hdr_natal_paused: bool = bool(hdr.get("natal_paused", false))
	var has_natal_flag: bool = false
	for raw_chk in flags:
		if raw_chk is Dictionary:
			var t_chk: String = str((raw_chk as Dictionary).get("tone", ""))
			var l_chk: String = str((raw_chk as Dictionary).get("label", "")).to_lower()
			if t_chk in ["natal_active", "natal_paused"] or l_chk.contains("natal") or l_chk.contains("bản mệnh"):
				has_natal_flag = true
				break
	if hdr_is_natal and not has_natal_flag:
		flags.push_front({
			"label": _t("ui.item_card.natal_paused") if hdr_natal_paused else _t("ui.item_card.natal_active"),
			"tone": "natal_paused" if hdr_natal_paused else "natal_active",
		})
	if not flags.is_empty():
		var flow := HFlowContainer.new()
		flow.name = "ItemCardFlags"
		flow.add_theme_constant_override(&"h_separation", 4)
		flow.add_theme_constant_override(&"v_separation", 3)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if text_w > 0.0:
			flow.custom_minimum_size = Vector2(text_w, 0.0)
			flow.size.x = text_w
		for raw_f in flags:
			if raw_f is Dictionary:
				var fd: Dictionary = raw_f as Dictionary
				var flbl: String = str(fd.get("label", ""))
				if flbl != "":
					flow.add_child(_make_flag_pill(flbl, str(fd.get("tone", "")), compact))
		if flow.get_child_count() > 0:
			col.add_child(flow)

	# BG3 Big Hero Stat Callout inside the dark header banner
	var hero_stats: Array = Array(hdr.get("hero_stats", []))
	var is_jewellery_focus: bool = str(card.get("kind", "")) == "artifact" and hero_stats.is_empty()
	if not hero_stats.is_empty() or is_jewellery_focus:
		var rule := ColorRect.new()
		rule.name = "HeroStatsRule"
		rule.color = Color(rarity_col, 0.38)
		rule.custom_minimum_size = Vector2(0.0, 2.0)   # Godot 4.7 non-feathered divider compensation
		rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(rule)

		var hbox := VBoxContainer.new()
		hbox.name = "ItemCardHeroStats"
		hbox.add_theme_constant_override(&"separation", 1 if compact else 2)
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if text_w > 0.0:
			hbox.custom_minimum_size = Vector2(text_w, 0.0)
			hbox.size.x = text_w

		if is_jewellery_focus:
			var jf := _make_label(_t("ui.item_card.jewellery_modifier_focus"), HERO_DETAIL_BONE, 11 if compact else 12, text_w, false)
			jf.name = "HeroFocusNote"
			hbox.add_child(jf)
		else:
			var vfs: int = 17 if compact else 20
			var lfs: int = 11 if compact else 12
			var dfs: int = 11 if compact else 12
			var val_hex: String = _hex(HERO_VALUE_GOLD)
			var lbl_hex: String = _hex(HERO_LABEL_BONE)
			var det_hex: String = _hex(HERO_DETAIL_BONE)
			for raw_hs in hero_stats:
				if not (raw_hs is Dictionary):
					continue
				var hs: Dictionary = raw_hs as Dictionary
				var hval: String = str(hs.get("value", ""))
				var hlbl: String = str(hs.get("label", ""))
				var hdet: String = str(hs.get("detail", ""))
				if hval == "" and hlbl == "":
					continue
				var bb: String = "[b][color=%s][font_size=%d]%s[/font_size][/color][/b]" % [val_hex, vfs, _esc(hval)]
				if hlbl != "":
					bb += " [b][color=%s][font_size=%d]%s[/font_size][/color][/b]" % [lbl_hex, lfs, _esc(hlbl)]
				if hdet != "":
					bb += "  [color=%s][font_size=%d](%s)[/font_size][/color]" % [det_hex, dfs, _esc(hdet)]
				var rl: RichTextLabel = _make_rich_line(bb, lfs, text_w, HERO_VALUE_GOLD)
				rl.name = "HeroStatLine"
				hbox.add_child(rl)

		if hbox.get_child_count() > 0:
			col.add_child(hbox)
		else:
			hbox.free()

	# Right column: optional LockBadge tucked above the 72x72 (56x56 compact) painted artwork frame
	if has_right_col:
		var right_col := VBoxContainer.new()
		right_col.name = "ItemCardHeaderRight"
		right_col.add_theme_constant_override(&"separation", 4)
		right_col.size_flags_horizontal = Control.SIZE_SHRINK_END
		right_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(right_col)

		if lock_pill != null:
			lock_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
			lock_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			right_col.add_child(lock_pill)

		if resolved_tex != null:
			var frame := PanelContainer.new()
			frame.name = "ItemCardIconFrame"
			frame.add_theme_stylebox_override(&"panel", Illustrated.box(ICON_BG, rarity_col, 2, 2.0, 3))
			frame.custom_minimum_size = Vector2(icon_px, icon_px)
			frame.size_flags_horizontal = Control.SIZE_SHRINK_END
			frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic := TextureRect.new()
			ic.name = "ItemCardIcon"
			ic.texture = resolved_tex
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			var is_ph: bool = PlaceholderArt.is_placeholder(resolved_tex)
			ic.stretch_mode = TextureRect.STRETCH_TILE if is_ph else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.add_child(ic)
			if is_ph:
				frame.set_meta(&"placeholder", true)
			right_col.add_child(frame)

	return outer


## Builds the pinned BG3 bottom metadata bar ([code]ItemCardFooter[/code]) showing slot fit /
## stack quantity on the left and formatted spirit-stone value in gilt on the right.
## Returns null when [code]card.footer[/code] has neither left nor right text.
static func build_footer(card: Dictionary, width: float, compact: bool = false) -> Control:
	var ftr: Dictionary = card.get("footer", {}) if card.get("footer") is Dictionary else {}
	var left_txt: String = str(ftr.get("left", "")).strip_edges()
	var right_txt: String = str(ftr.get("right", "")).strip_edges()
	if left_txt == "" and right_txt == "":
		return null

	var outer := PanelContainer.new()
	outer.name = "ItemCardFooter"
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if width > 0.0:
		outer.custom_minimum_size = Vector2(width, 0.0)
		outer.size.x = width

	var sb := StyleBoxFlat.new()
	sb.bg_color = FOOTER_BG
	sb.border_color = Illustrated.BRASS_DIM
	sb.border_width_top = 1
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.corner_radius_bottom_left = 2
	sb.corner_radius_bottom_right = 2
	sb.content_margin_left = 7.0 if compact else 9.0
	sb.content_margin_right = 7.0 if compact else 9.0
	sb.content_margin_top = 4.0 if compact else 5.0
	sb.content_margin_bottom = 4.0 if compact else 5.0
	outer.add_theme_stylebox_override(&"panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(row)

	var left_lbl := Label.new()
	left_lbl.name = "ItemCardFooterLeft"
	left_lbl.text = left_txt
	left_lbl.add_theme_font_size_override(&"font_size", 11 if compact else 12)
	left_lbl.add_theme_color_override(&"font_color", SEPIA_MUTED)
	left_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left_lbl)

	if right_txt != "":
		var right_lbl := Label.new()
		right_lbl.name = "ItemCardFooterRight"
		right_lbl.text = right_txt
		right_lbl.theme_type_variation = &"RowLabel"
		right_lbl.add_theme_font_size_override(&"font_size", 12 if compact else 13)
		right_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
		right_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		right_lbl.size_flags_horizontal = Control.SIZE_SHRINK_END
		right_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		right_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(right_lbl)

	return outer


## Builds a standalone comparison strip for [param compare] (from [code]card.compare[/code]).
## Used directly by [InventoryWindow] above action buttons and by [method populate_body].
static func build_compare(compare: Dictionary, width: float, compact: bool = false, colourblind: bool = false) -> VBoxContainer:
	var sec := VBoxContainer.new()
	sec.name = "CompareSection"
	sec.add_theme_constant_override(&"separation", 2 if compact else 3)
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		sec.custom_minimum_size = Vector2(width, 0.0)
		sec.size.x = width

	var slot_raw: String = str(compare.get("against_slot", ""))
	var slot_lbl: String = _slot_label(slot_raw) if slot_raw != "" else ""
	var against_name: String = str(compare.get("against_name", ""))
	var head_txt: String = _t("ui.item_card.vs_equipped_slot", {"slot": slot_lbl, "name": against_name}) if slot_lbl != "" else _t("ui.item_card.vs_equipped", {"name": against_name})
	var hl := _make_label(head_txt, SEPIA_MUTED, 11 if compact else 12, width, false)
	hl.name = "CompareHeader"
	sec.add_child(hl)

	var flow := HFlowContainer.new()
	flow.name = "CompareRows"
	flow.add_theme_constant_override(&"h_separation", 10 if compact else 12)
	flow.add_theme_constant_override(&"v_separation", 2)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		flow.custom_minimum_size = Vector2(width, 0.0)
		flow.size.x = width
	sec.add_child(flow)

	var fs: int = 12 if compact else 13
	var good_col: Color = RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else JADE_GOOD
	var bad_col: Color = RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else CINNABAR_BAD
	for raw_r in Array(compare.get("rows", [])):
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var r_lbl: String = str(r.get("label", ""))
		var mine_s: String = _fmt_num(float(r.get("mine", 0.0)))
		var delta: float = float(r.get("delta", 0.0))
		var col: Color = SEPIA_MUTED
		var suffix: String = "="
		var bold: bool = false
		if delta > 1e-4:
			col = good_col
			suffix = "▲ +%s" % _fmt_num(delta)
			bold = true
		elif delta < -1e-4:
			col = bad_col
			suffix = "▼ -%s" % _fmt_num(absf(delta))
			bold = true
		var item_lbl := Label.new()
		item_lbl.text = "%s %s %s" % [r_lbl, mine_s, suffix]
		if bold:
			item_lbl.theme_type_variation = &"RowLabel"
		item_lbl.add_theme_font_size_override(&"font_size", fs)
		item_lbl.add_theme_color_override(&"font_color", col)
		item_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow.add_child(item_lbl)

	return sec


## Populates [param body_box] with the segmented PoE2-style card sections separated by
## crisp 2 px antique-brass dividers: Comparison (unless [param include_compare] is false),
## Properties, Modifiers/Affixes, Granted Arts/Wards/Reserve Arts, Unique Effects,
## Item Set checklist & bonuses, and Notes.
static func populate_body(
	body_box: VBoxContainer,
	card: Dictionary,
	width: float,
	compact: bool = false,
	include_compare: bool = true,
	colourblind: bool = false
) -> void:
	var sections: int = 0

	# 1. Comparison block
	var cmp: Dictionary = card.get("compare", {}) if card.get("compare") is Dictionary else {}
	if include_compare and not cmp.is_empty():
		body_box.add_child(build_compare(cmp, width, compact, colourblind))
		sections += 1

	# 2. Secondary Properties block (skips entries already shown in BG3 Hero Banner or Footer Bar)
	var visible_props: Array = []
	for raw_p in Array(card.get("properties", [])):
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			if not bool(pd.get("in_hero", false)) and not bool(pd.get("in_footer", false)):
				visible_props.append(pd)
	if not visible_props.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		var psec := VBoxContainer.new()
		psec.name = "PropertiesSection"
		psec.add_theme_constant_override(&"separation", 2)
		psec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		psec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			psec.custom_minimum_size = Vector2(width, 0.0)
			psec.size.x = width
		var pfs: int = 12 if compact else 13
		for pd in visible_props:
			var plbl: String = str((pd as Dictionary).get("label", ""))
			var pval: String = str((pd as Dictionary).get("value", ""))
			var pdet: String = str((pd as Dictionary).get("detail", ""))
			var ptone: String = str((pd as Dictionary).get("tone", ""))
			var det_hex: String = "#1B5E38" if ptone == "good" else ("#1B4B7B" if ptone == "nurture" else "#6B5237")
			var bb: String = "[color=#5B432A]%s:[/color] [b][color=#2B2118]%s[/color][/b]" % [_esc(plbl), _esc(pval)]
			if pdet != "":
				bb += "  [color=%s](%s)[/color]" % [det_hex, _esc(pdet)]
			psec.add_child(_make_rich_line(bb, pfs, width))
		body_box.add_child(psec)
		sections += 1

	# 3. Modifiers / Affixes block
	var mods: Array = Array(card.get("modifiers", []))
	if not mods.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		var msec := VBoxContainer.new()
		msec.name = "ModifiersSection"
		msec.add_theme_constant_override(&"separation", 2)
		msec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		msec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			msec.custom_minimum_size = Vector2(width, 0.0)
			msec.size.x = width
		var all_affix: bool = true
		for raw_m in mods:
			if raw_m is Dictionary and str((raw_m as Dictionary).get("source", "")) != "affix":
				all_affix = false
				break
		msec.add_child(_make_heading("AFFIXES" if all_affix else "MODIFIERS", SEPIA_MUTED, width))
		var mfs: int = 12 if compact else 13
		var rfs: int = 11 if compact else 12
		for raw_m in mods:
			if not (raw_m is Dictionary):
				continue
			var md: Dictionary = raw_m as Dictionary
			var mtxt: String = str(md.get("text", ""))
			var rtxt: String = str(md.get("range_text", ""))
			if rtxt != "":
				var bb: String = "[color=#1B3F7B]%s[/color]  [color=#6B5237][font_size=%d]%s[/font_size][/color]" % [_esc(mtxt), rfs, _esc(rtxt)]
				var rl: RichTextLabel = _make_rich_line(bb, mfs, width)
				rl.name = "ModifierLine"
				msec.add_child(rl)
			else:
				var ml: Label = _make_label(mtxt, MOD_COBALT, mfs, width, false)
				ml.name = "ModifierLine"
				msec.add_child(ml)
		body_box.add_child(msec)
		sections += 1

	# 4. Granted Combat Arts / Wards / Reserve Arts block
	var granted: Array = Array(card.get("granted", []))
	if not granted.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		var gsec := VBoxContainer.new()
		gsec.name = "GrantedSection"
		gsec.add_theme_constant_override(&"separation", 4 if compact else 5)
		gsec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gsec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			gsec.custom_minimum_size = Vector2(width, 0.0)
			gsec.size.x = width
		gsec.add_child(_make_heading("GRANTS", SEPIA_MUTED, width))
		var card_inner_w: float = maxf(0.0, width - 14.0) if width > 0.0 else 0.0
		for raw_g in granted:
			if raw_g is Dictionary:
				gsec.add_child(_make_granted_card(raw_g as Dictionary, card_inner_w, compact))
		body_box.add_child(gsec)
		sections += 1

	# 5. Unique / Named Effects block
	var effects: Array = Array(card.get("effects", []))
	if not effects.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		var esec := VBoxContainer.new()
		esec.name = "EffectsSection"
		esec.add_theme_constant_override(&"separation", 4 if compact else 5)
		esec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		esec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			esec.custom_minimum_size = Vector2(width, 0.0)
			esec.size.x = width
		esec.add_child(_make_heading(_t("ui.item_card.unique_effects"), EFFECT_TITLE, width))
		var e_inner_w: float = maxf(0.0, width - 14.0) if width > 0.0 else 0.0
		for raw_e in effects:
			if raw_e is Dictionary:
				esec.add_child(_make_effect_card(raw_e as Dictionary, e_inner_w, compact))
		body_box.add_child(esec)
		sections += 1

	# 6. Item Set block
	var set_info: Dictionary = card.get("set", {}) if card.get("set") is Dictionary else {}
	if not set_info.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		body_box.add_child(_make_set_section(set_info, width, compact))
		sections += 1

	# 7. Notes block
	var notes: Array = Array(card.get("notes", []))
	if not notes.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		var nsec := VBoxContainer.new()
		nsec.name = "NotesSection"
		nsec.add_theme_constant_override(&"separation", 2)
		nsec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nsec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			nsec.custom_minimum_size = Vector2(width, 0.0)
			nsec.size.x = width
		for n in notes:
			var ns: String = str(n)
			if ns != "":
				nsec.add_child(_make_label(ns, SEPIA_MUTED, 11 if compact else 12, width, false))
		if nsec.get_child_count() > 0:
			body_box.add_child(nsec)
			sections += 1


# --- Internal builders -------------------------------------------------------------------------

static func _make_divider() -> ColorRect:
	var div := ColorRect.new()
	div.name = "SectionDivider"
	div.color = Color(Illustrated.BRASS_DIM, 0.62)
	div.custom_minimum_size = Vector2(0.0, 2.0)   # Godot 4.7 non-feathered divider compensation
	div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return div


static func _make_heading(text: String, col: Color, width: float) -> Label:
	var h := _make_label(text, col, 11, width, true)
	h.name = "SectionHeading"
	return h


static func _make_label(text: String, col: Color, font_size: int, width: float, bold: bool) -> Label:
	var l := Label.new()
	l.text = text
	if bold:
		l.theme_type_variation = &"RowLabel"
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		l.custom_minimum_size = Vector2(width, 0.0)
		l.size.x = width
	return l


static func _make_rich_line(bbcode: String, font_size: int, width: float, default_col: Color = Illustrated.INK) -> RichTextLabel:
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.selection_enabled = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.add_theme_font_size_override(&"normal_font_size", font_size)
	rtl.add_theme_font_size_override(&"bold_font_size", font_size)
	rtl.add_theme_color_override(&"default_color", default_col)
	rtl.text = bbcode
	var vsb: VScrollBar = rtl.get_v_scroll_bar()
	if vsb != null:
		vsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		rtl.custom_minimum_size = Vector2(width, 0.0)
		rtl.size.x = width
	return rtl


static func _make_flag_pill(label_text: String, tone: String, compact: bool) -> PanelContainer:
	var bg := Color("#2B1E15")
	var border := Illustrated.BRASS_DIM
	var fg := Illustrated.BONE
	match tone:
		"unique":
			bg = Color("#421D12")
			border = Color("#DFA742")
			fg = Color("#FFE3A3")
		"equipped":
			bg = Color("#163826")
			border = Color("#4EA875")
			fg = Color("#CCF5DC")
		"warn":
			bg = Color("#4D1517")
			border = Color("#DB686A")
			fg = Color("#FFDBDB")
		"bound":
			bg = Color("#2C221B")
			border = Color("#A18663")
			fg = Color("#EADAC0")
		"nurture":
			bg = Color("#192C40")
			border = Color("#5A9CE0")
			fg = Color("#D0E8FF")
		"natal_active":
			bg = Color(0.043, 0.051, 0.063, 0.92)   # #0B0D10 Art Bible §7.6 (>14:1 contrast)
			border = Illustrated.BRASS
			fg = Color("#F4F1E8")
		"natal_paused":
			bg = Color(0.043, 0.051, 0.063, 0.92)
			border = Color("#DB686A")
			fg = Color("#FFD6B8")
		"info":
			bg = Color("#17332C")
			border = Color("#5AA88B")
			fg = Color("#D2F5E7")
		"reserved":
			bg = Color("#3B1C14")
			border = Color("#E0A040")
			fg = Color("#FFE3B3")
		"role":
			bg = Color("#241911")
			border = Illustrated.BRASS
			fg = Color("#F5E2BC")
		"known":
			bg = Color("#2E2620")
			border = Color("#8A7A63")
			fg = Color("#CFC2AB")
	return _make_pill(label_text.to_upper(), bg, border, fg, 11)


## Shared Phù Bảo charge pips row (`● ● ○` + `2/3` numeral) strictly for detail panes (`InventoryWindow` Selected pane,
## `CharacterWindow` CombatTab Guard & Phù Bảo Inspector, and tooltips) — NEVER used on 116×132 cards or 32–50 px Combat tiles.
static func make_phu_bao_pips_row(charges: int, max_charges: int, compact: bool = false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PhuBaoPipsRow"
	row.add_theme_constant_override(&"separation", 4 if compact else 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap: int = maxi(1, max_charges)
	var cur: int = clampi(charges, 0, cap)
	var pips_parts: PackedStringArray = PackedStringArray()
	for i in cap:
		pips_parts.append("●" if i < cur else "○")
	var pips_lbl := Label.new()
	pips_lbl.name = "PhuBaoPipsGlyphs"
	pips_lbl.text = " ".join(pips_parts)
	pips_lbl.add_theme_font_size_override(&"font_size", 14 if compact else 16)
	pips_lbl.add_theme_color_override(&"font_color", Illustrated.GILT if cur > 0 else CINNABAR_BAD)
	pips_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pips_lbl)
	var num_lbl := Label.new()
	num_lbl.name = "PhuBaoPipsCount"
	num_lbl.text = "%d/%d" % [cur, cap]
	num_lbl.theme_type_variation = &"RowLabel"
	num_lbl.add_theme_font_size_override(&"font_size", 13 if compact else 15)
	num_lbl.add_theme_color_override(&"font_color", Illustrated.INK if cur > 0 else CINNABAR_BAD)
	num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(num_lbl)
	return row


## Exact cross-screen talisman role badge (never prints "used automatically"; design/ux/talisman-screen.md §5.7).
static func talisman_role_badge(it: Dictionary, pouch_view: Dictionary = {}, loc_override: Loc = null) -> String:
	var k: String = str(it.get("kind", ""))
	if k == "talisman_pattern":
		return _t("ui.item_card.role.talisman_pattern", {}, loc_override)
	if bool(it.get("is_phu_bao", false)) or str(it.get("template", "")) == "phu_bao":
		var spb: Dictionary = Dictionary(pouch_view.get("slotted_phu_bao", {}))
		if not spb.is_empty() and str(spb.get("item_id", "")) == str(it.get("id", "")):
			return _t("ui.item_card.role.slotted_safety_latch", {}, loc_override)
		if bool(it.get("slotted_in_combat", false)):
			return _t("ui.item_card.role.slotted_safety_latch", {}, loc_override)
		return _t("ui.item_card.role.unslotted_combat_tab", {}, loc_override)
	var tpl: String = str(it.get("template", ""))
	var cat: String = str(it.get("talisman_category", it.get("category", "")))
	var dual: bool = bool(it.get("dual_use_combat", tpl == "than_hanh"))
	if cat == "":
		if tpl in ["hoa_cau", "kim_cuong", "thanh_tam"]:
			cat = "slotted_combat"
		elif tpl in ["liet_hoa_phu", "canh_kim_phu", "doc_sat_phu", "thiet_cot_phu", "huyen_thuan_phu"]:
			cat = "fight_prep"
		elif tpl == "pha_canh":
			cat = "breakthrough"
		elif tpl in ["than_hanh", "an_than", "suc_dia"]:
			cat = "world_utility"
	if cat == "fight_prep":
		return _t("ui.item_card.role.fight_prep", {}, loc_override)
	if cat == "breakthrough":
		return _t("ui.item_card.role.breakthrough", {}, loc_override)
	if cat == "slotted_combat" or dual:
		var slotted: bool = bool(it.get("slotted_in_combat", false))
		if not slotted:
			for raw_sc in Array(pouch_view.get("slotted_combat", [])):
				if raw_sc is Dictionary and str((raw_sc as Dictionary).get("template", "")) == tpl:
					slotted = true
					break
		if slotted:
			return _t("ui.item_card.role.slotted_combat", {}, loc_override)
		if cat == "world_utility":
			return _t("ui.item_card.role.world_utility", {}, loc_override)
		return _t("ui.item_card.role.unslotted_combat_tab", {}, loc_override)
	return _t("ui.item_card.role.world_utility", {}, loc_override)


## Canonical Art Bible §7.6 top-left Bản Mệnh micro-badge plate (#0B0D10 85% alpha, 1 px #1E2227 border, #F4F1E8 text,
## >= 11 px font, occupying <= 30% of tile width). Shared by InventoryWindow, RefiningWindow, and CharacterWindow.
static func make_natal_tile_badge(paused: bool, _compact: bool = false, loc_override: Loc = null) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.name = "NatalBadgePlate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	plate.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	plate.accessibility_name = _t("ui.item_card.natal_a11y_paused", {}, loc_override) if paused else _t("ui.item_card.natal_a11y_active", {}, loc_override)
	plate.set_meta(&"natal_paused", paused)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.043, 0.051, 0.063, 0.85)   # #0B0D10 @ 85% (Art Bible §7.6)
	sb.border_color = Color("#1E2227")               # 1 px #1E2227 border (Art Bible §7.6)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 3.0
	sb.content_margin_right = 3.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	plate.add_theme_stylebox_override(&"panel", sb)
	var lbl := Label.new()
	lbl.name = "NatalBadgeLabel"
	lbl.text = "BM·P" if paused else "BM"
	lbl.add_theme_font_size_override(&"font_size", 11)
	lbl.add_theme_color_override(&"font_color", Color("#F4F1E8"))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(lbl)
	return plate


static func _make_pill(text: String, bg: Color, border: Color, fg: Color, font_size: int) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	pill.add_theme_stylebox_override(&"panel", sb)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override(&"font_size", font_size)
	lbl.add_theme_color_override(&"font_color", fg)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(lbl)
	return pill


static func _make_granted_card(g: Dictionary, inner_w: float, compact: bool) -> PanelContainer:
	var gid: String = str(g.get("id", "")).strip_edges()
	var gkind: String = str(g.get("kind", "art"))
	var card := PanelContainer.new()
	card.name = "ItemCardGrant_%s" % (gid if gid != "" else gkind)
	card.add_theme_stylebox_override(&"panel", Illustrated.recess(GRANT_BG, Color(Illustrated.SEPIA, 0.55), 1, 5.0 if compact else 6.0, 2))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var g_icon_path: String = str(g.get("icon", ""))
	var g_tex: Texture2D = Illustrated.tex(g_icon_path) if g_icon_path != "" else null
	var text_w: float = inner_w

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 2 if compact else 3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if g_tex != null:
		var hrow := HBoxContainer.new()
		hrow.add_theme_constant_override(&"separation", 6)
		hrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(hrow)

		var ifr := PanelContainer.new()
		ifr.name = "GrantIconFrame"
		ifr.add_theme_stylebox_override(&"panel", Illustrated.box(ICON_BG, Illustrated.BRASS_DIM, 1, 1.0, 2))
		ifr.custom_minimum_size = Vector2(28.0, 28.0)
		ifr.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		ifr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		ifr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.name = "GrantArtIcon"
		ic.texture = g_tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ifr.add_child(ic)
		hrow.add_child(ifr)
		hrow.add_child(col)
		if inner_w > 0.0:
			text_w = maxf(80.0, inner_w - 34.0)
	else:
		card.add_child(col)

	var top := HFlowContainer.new()
	top.add_theme_constant_override(&"h_separation", 6)
	top.add_theme_constant_override(&"v_separation", 2)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if text_w > 0.0:
		top.custom_minimum_size = Vector2(text_w, 0.0)
		top.size.x = text_w
	col.add_child(top)

	var is_common: bool = bool(g.get("common", false))
	var badge_txt: String = _t("ui.item_card.badge.common_art") if is_common else _t("ui.item_card.badge.art")
	var b_bg := Color("#3B2F23") if is_common else Color("#2C1B12")
	var b_edge := Illustrated.BRASS_DIM if is_common else Illustrated.BRASS
	var b_fg := Color("#DFD1B5") if is_common else Color("#F5E2BC")
	if gkind == "ward":
		badge_txt = _t("ui.item_card.badge.common_ward") if is_common else _t("ui.item_card.badge.ward")
		b_bg = Color("#243340") if is_common else Color("#192D40")
		b_edge = Color("#6A8BA6") if is_common else Color("#5A9CE0")
		b_fg = Color("#D6E8F8")
	elif gkind == "reserve_art":
		badge_txt = _t("ui.item_card.badge.reserve_aura")
		b_bg = Color("#301D3D")
		b_edge = Color("#9B6EC2")
		b_fg = Color("#EEDBFA")
	top.add_child(_make_pill(badge_txt, b_bg, b_edge, b_fg, 11))

	var gname := Label.new()
	gname.text = str(g.get("name", ""))
	gname.theme_type_variation = &"RowLabel"
	gname.add_theme_font_size_override(&"font_size", 12 if compact else 13)
	gname.add_theme_color_override(&"font_color", Illustrated.INK)
	gname.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(gname)

	var meta_s: String = str(g.get("meta", ""))
	if meta_s != "":
		var ml := Label.new()
		ml.text = meta_s
		ml.add_theme_font_size_override(&"font_size", 11 if compact else 12)
		ml.add_theme_color_override(&"font_color", SEPIA_MUTED)
		ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(ml)

	var rule_s: String = str(g.get("rule", ""))
	if rule_s != "":
		col.add_child(_make_label(rule_s, Illustrated.INK, 12 if compact else 13, text_w, false))

	return card


static func _make_effect_card(ef: Dictionary, inner_w: float, compact: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "EffectCard"
	card.add_theme_stylebox_override(&"panel", Illustrated.recess(EFFECT_BG, Color(EFFECT_BORDER, 0.65), 1, 5.0 if compact else 6.0, 2))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 2 if compact else 3)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(col)

	var ename: String = str(ef.get("name", ""))
	if ename != "":
		col.add_child(_make_label(ename, EFFECT_TITLE, 13 if compact else 14, inner_w, true))

	var erule: String = str(ef.get("rule", ""))
	if erule != "":
		col.add_child(_make_label(erule, Illustrated.INK, 12 if compact else 13, inner_w, false))

	var ecloses: String = str(ef.get("closes", ""))
	if ecloses != "":
		var bb: String = "[b][color=#84191B]%s[/color][/b] [color=#84191B]%s[/color]" % [_esc(_t("ui.item_card.trade_off")), _esc(ecloses)]
		col.add_child(_make_rich_line(bb, 12, inner_w))

	return card


static func _make_set_section(set_info: Dictionary, width: float, compact: bool) -> VBoxContainer:
	var sec := VBoxContainer.new()
	sec.name = "SetSection"
	sec.add_theme_constant_override(&"separation", 3)
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		sec.custom_minimum_size = Vector2(width, 0.0)
		sec.size.x = width

	var sname: String = str(set_info.get("name", ""))
	var worn: int = int(set_info.get("worn", 0))
	var total: int = int(set_info.get("total", 0))
	var hdr := _make_label("%s  (%d/%d)" % [sname, worn, total], JADE_SET, 13 if compact else 14, width, true)
	hdr.name = "SetHeader"
	sec.add_child(hdr)

	var pieces: Array = Array(set_info.get("pieces", []))
	if not pieces.is_empty():
		var pbox := VBoxContainer.new()
		pbox.name = "SetPieces"
		pbox.add_theme_constant_override(&"separation", 1)
		pbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for raw_p in pieces:
			if not (raw_p is Dictionary):
				continue
			var pd: Dictionary = raw_p as Dictionary
			var is_worn: bool = bool(pd.get("worn", false))
			var mark: String = "✓ " if is_worn else "○ "
			var col: Color = JADE_SET if is_worn else Color(Illustrated.INK, 0.55)
			pbox.add_child(_make_label(mark + str(pd.get("name", "")), col, 12, width, is_worn))
		sec.add_child(pbox)

	var bonuses: Array = Array(set_info.get("bonuses", []))
	if not bonuses.is_empty():
		var bbox := VBoxContainer.new()
		bbox.name = "SetBonuses"
		bbox.add_theme_constant_override(&"separation", 2)
		bbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bfs: int = 12 if compact else 12
		for raw_b in bonuses:
			if not (raw_b is Dictionary):
				continue
			var bd: Dictionary = raw_b as Dictionary
			var req_p: int = int(bd.get("pieces", 2))
			var active: bool = bool(bd.get("active", false))
			var lines: Array = Array(bd.get("lines", []))
			var ef_name: String = str(bd.get("effect_name", ""))
			var ef_rule: String = str(bd.get("effect_rule", ""))
			var prefix_col: Color = JADE_SET if active else Color(Illustrated.INK, 0.52)
			var text_col: Color = Illustrated.INK if active else Color(Illustrated.INK, 0.52)
			var prefix: String = _t("ui.item_card.set_pieces", {"n": req_p})
			if lines.size() == 1 and ef_name == "":
				var bb := "[b][color=%s]%s[/color][/b] [color=%s]%s[/color]" % [
					_hex(prefix_col), _esc(prefix), _hex(text_col), _esc(str(lines[0]))
				]
				bbox.add_child(_make_rich_line(bb, bfs, width))
			elif lines.is_empty() and ef_name != "":
				var ef_txt: String = _t("ui.item_card.set_effect_rule", {"name": ef_name, "rule": ef_rule}) if ef_rule != "" else _t("ui.item_card.set_effect", {"name": ef_name})
				var bb := "[b][color=%s]%s[/color][/b] [color=%s]%s[/color]" % [
					_hex(prefix_col), _esc(prefix), _hex(text_col), _esc(ef_txt)
				]
				bbox.add_child(_make_rich_line(bb, bfs, width))
			else:
				bbox.add_child(_make_label(prefix, prefix_col, bfs, width, active))
				for ln in lines:
					bbox.add_child(_make_label("  " + str(ln), text_col, bfs, width, false))
				if ef_name != "":
					var ef_txt: String = "  " + (_t("ui.item_card.set_effect_rule", {"name": ef_name, "rule": ef_rule}) if ef_rule != "" else _t("ui.item_card.set_effect", {"name": ef_name}))
					bbox.add_child(_make_label(ef_txt, text_col, bfs, width, false))
		sec.add_child(bbox)

	var story: String = str(set_info.get("story", ""))
	if story != "":
		var sl := _make_label(story, Color(Illustrated.INK, 0.68), 11 if compact else 12, width, false)
		sl.name = "SetStory"
		sec.add_child(sl)

	return sec


static func _esc(text: String) -> String:
	return text.replace("[", "[lb]")


static func _hex(c: Color) -> String:
	return "#" + c.to_html(true)


static func _fmt_num(v: float) -> String:
	if absf(v - roundf(v)) <= 1e-4:
		return "%d" % int(roundf(v))
	return "%.1f" % v if absf(v) >= 1.0 else "%.2f" % v
