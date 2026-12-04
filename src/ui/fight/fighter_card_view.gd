class_name FighterCardView
extends RefCounted
## Rich Fighter Dossier Hover Card renderer for [TooltipLayer] (ADR-0005, ADR-0006),
## mirroring [ItemCardView]'s Carved Rosewood & Brass + Xuan Parchment polish.
##
## Pure UI renderer: consumes a pre-built read-only `fighter_card` Dictionary and touches
## zero gameplay state, WorldDB records, or files.

const MIN_WIDTH := 404.0
const HEADER_BG := Color("#1E140D")
const POWER_PILL_BG := Color("#120B07")
const SIDE_A_WASH := Color("#284177")
const SIDE_B_WASH := Color("#84191B")
const SIDE_A_WASH_CB := Color("#1B5A8C")
const SIDE_B_WASH_CB := Color("#8F3500")
const NAME_GOLD := Color("#F6E4BE")
const REALM_BONE := Color("#E8D9B5")
const SECT_MUTED := Color("#C9A970")
const PARCHMENT_STRIP := Color("#EFE9D8")
const STATS_BAND_BG := Color("#E6DEC8")
const FOOTER_BG := Color("#E4D8BE")
const DIVIDER_SEPIA := Color(0.541, 0.451, 0.333, 0.40)   # #8A7355 @ 40%
const MUTED_INK := Color("#685A48")
const CHIP_BG := Color("#0B0D10")
const CHIP_TEXT := Color("#F4F1E8")

const _RESIST_LABELS := {
	"phys": "Physical",
	"physical": "Physical",
	"fire": "Fire",
	"hoa": "Fire",
	"cold": "Cold",
	"ice": "Ice",
	"bang": "Ice",
	"lightning": "Lightning",
	"loi": "Lightning",
	"water": "Water",
	"thuy": "Water",
	"wood": "Wood",
	"moc": "Wood",
	"earth": "Earth",
	"tho": "Earth",
	"metal": "Metal",
	"kim": "Metal",
	"wind": "Wind",
	"phong": "Wind",
	"light": "Light",
	"quang": "Light",
	"dark": "Darkness",
	"darkness": "Darkness",
	"am": "Darkness",
	"force": "Force",
	"chaos": "Chaos",
	"hon_don": "Chaos",
	"soul": "Soul",
}


static func _tr(loc_override: Loc, key: String, fallback: String = "") -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null:
		return l.t(key)
	return fallback if fallback != "" else key


## Builds the Hero Header banner (`FighterCardHeader`): dark rosewood `#1E140D` subtly washed
## with the side's colour, 2 px antique-brass trim, 64×64 circular portrait medallion, fighter
## name + side badge, realm & stage, sect affiliation, and optional LockBadge + Power pill.
static func build_header(
	card: Dictionary,
	width: float,
	portrait_tex: Texture2D = null,
	lock_pill: Control = null,
	loc_override: Loc = null
) -> PanelContainer:
	var eff_w: float = maxf(width, MIN_WIDTH - 24.0) if width > 0.0 else (MIN_WIDTH - 24.0)
	var is_player: bool = bool(card.get("is_player", str(card.get("side", "A")) == "A"))
	var cb: bool = bool(card.get("colourblind", false))
	var wash_col: Color = (SIDE_A_WASH_CB if cb else SIDE_A_WASH) if is_player else (SIDE_B_WASH_CB if cb else SIDE_B_WASH)
	var bg_col: Color = HEADER_BG.lerp(wash_col, 0.22)

	var outer := PanelContainer.new()
	outer.name = "FighterCardHeader"
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.custom_minimum_size = Vector2(eff_w, 0.0)
	outer.size.x = eff_w

	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	outer.add_theme_stylebox_override(&"panel", sb)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override(&"separation", 10)
	hrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(hrow)

	# Left: 64x64 circular portrait medallion (falls back to PlaceholderArt when missing)
	var ptex: Texture2D = portrait_tex
	if ptex == null:
		var raw_p: Variant = card.get("portrait", null)
		if raw_p is Texture2D:
			ptex = raw_p as Texture2D
		elif raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
			ptex = PortraitPicker.texture_for(raw_p as Dictionary)
	var med: Control = Illustrated.medallion(ptex if ptex != null else PlaceholderArt.texture(), 64.0)
	med.name = "FighterPortraitMedallion"
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(med)

	# Middle: Name + Side Badge, Realm & Stage, Sect / Affiliation
	var mid := VBoxContainer.new()
	mid.name = "FighterHeaderInfo"
	mid.add_theme_constant_override(&"separation", 2)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(mid)

	var name_str: String = str(card.get("name", ""))
	var name_row := HBoxContainer.new()
	name_row.name = "FighterNameRow"
	name_row.add_theme_constant_override(&"separation", 6)
	name_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(name_row)

	var title := Label.new()
	title.name = "TooltipTitle"
	title.text = name_str
	title.theme_type_variation = &"HeadingLabel"
	title.add_theme_font_size_override(&"font_size", 19)
	title.add_theme_color_override(&"font_color", NAME_GOLD)
	if name_str.length() > 16:
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(title)

	var side_lbl := Label.new()
	side_lbl.name = "FighterSideBadge"
	side_lbl.text = _tr(loc_override, "ui.fight.you", "You") if is_player else _tr(loc_override, "ui.fight.foe", "Foe")
	side_lbl.theme_type_variation = &"RowLabel"
	side_lbl.add_theme_font_size_override(&"font_size", 12)
	side_lbl.add_theme_color_override(&"font_color", SECT_MUTED)
	side_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	side_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.add_child(side_lbl)

	var realm_str: String = str(card.get("realm", "")).strip_edges()
	if realm_str != "":
		var realm_lbl := Label.new()
		realm_lbl.name = "FighterRealmLabel"
		realm_lbl.text = realm_str
		realm_lbl.add_theme_font_size_override(&"font_size", 14)
		realm_lbl.add_theme_color_override(&"font_color", REALM_BONE)
		realm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		realm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		realm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid.add_child(realm_lbl)

	var sect_raw: String = str(card.get("sect_name", "")).strip_edges()
	var sect_lbl := Label.new()
	sect_lbl.name = "FighterSectLabel"
	sect_lbl.text = sect_raw if sect_raw != "" else _tr(loc_override, "ui.fight.rogue_cultivator", "Rogue Cultivator")
	sect_lbl.add_theme_font_size_override(&"font_size", 12)
	sect_lbl.add_theme_color_override(&"font_color", SECT_MUTED)
	sect_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sect_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sect_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(sect_lbl)

	# Right: optional LockBadge stacked above dark #120B07 Power Rating pill
	var power_text: String = _format_power_pill(str(card.get("power", "")), loc_override)
	if lock_pill != null or power_text != "":
		var right_col := VBoxContainer.new()
		right_col.name = "FighterHeaderRight"
		right_col.add_theme_constant_override(&"separation", 4)
		right_col.size_flags_horizontal = Control.SIZE_SHRINK_END
		right_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(right_col)

		if lock_pill != null:
			lock_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
			lock_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			right_col.add_child(lock_pill)

		if power_text != "":
			var ppill := PanelContainer.new()
			ppill.name = "FighterPowerPill"
			ppill.size_flags_horizontal = Control.SIZE_SHRINK_END
			ppill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			ppill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var psb := StyleBoxFlat.new()
			psb.bg_color = POWER_PILL_BG
			psb.border_color = Illustrated.BRASS_DIM
			psb.set_border_width_all(1)
			psb.set_corner_radius_all(3)
			psb.content_margin_left = 8.0
			psb.content_margin_right = 8.0
			psb.content_margin_top = 3.0
			psb.content_margin_bottom = 3.0
			ppill.add_theme_stylebox_override(&"panel", psb)
			var plbl := Label.new()
			plbl.name = "FighterPowerLabel"
			plbl.text = power_text
			plbl.theme_type_variation = &"RowLabel"
			plbl.add_theme_font_size_override(&"font_size", 12)
			plbl.add_theme_color_override(&"font_color", NAME_GOLD)
			plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			ppill.add_child(plbl)
			right_col.add_child(ppill)

	return outer


## Populates [param body_box] with the structured fighter dossier sections:
## Linh Căn Strip, Live Combat Vitals Grid, 4-Up Secondary Stat Strip,
## Resistances & Soul Strip, and (when non-empty) Công pháp (Techniques).
static func populate_body(body_box: VBoxContainer, card: Dictionary, width: float, loc_override: Loc = null) -> void:
	var eff_w: float = maxf(width, MIN_WIDTH - 24.0) if width > 0.0 else (MIN_WIDTH - 24.0)
	var cb: bool = bool(card.get("colourblind", false))

	# B) Linh Căn Strip (FighterLinhCanSection)
	body_box.add_child(_build_linh_can_section(card, eff_w, cb, loc_override))

	# C) Live Combat Vitals Grid (FighterVitalsGrid)
	body_box.add_child(_build_vitals_grid(card, eff_w, loc_override))

	# D) 4-Up Secondary Stat Strip (FighterStatsStrip)
	body_box.add_child(_build_stats_strip(card, eff_w, loc_override))

	# E) Resistances & Soul Strip (FighterResistSection)
	body_box.add_child(_build_resist_section(card, eff_w, cb, loc_override))

	# F) Công pháp (Techniques) Row (FighterTechniquesSection) — only when non-empty
	var techs: Array = Array(card.get("techniques", []))
	var clean_techs: PackedStringArray = PackedStringArray()
	for raw_t in techs:
		var ts: String = str(raw_t).strip_edges()
		if ts != "":
			clean_techs.append(ts)
	if not clean_techs.is_empty():
		var tsec := _build_techniques_section(clean_techs, eff_w, loc_override)
		body_box.add_child(tsec)


## Builds the Formation Footer Strip (`FighterCardFooter`): shaded `#E4D8BE` bottom band
## showing active formation & share plus the quiet lock/close hint.
static func build_footer(card: Dictionary, width: float, loc_override: Loc = null) -> Control:
	var eff_w: float = maxf(width, MIN_WIDTH - 24.0) if width > 0.0 else (MIN_WIDTH - 24.0)
	var outer := PanelContainer.new()
	outer.name = "FighterCardFooter"
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer.custom_minimum_size = Vector2(eff_w, 0.0)
	outer.size.x = eff_w

	var sb := StyleBoxFlat.new()
	sb.bg_color = FOOTER_BG
	sb.border_color = Illustrated.BRASS_DIM
	sb.border_width_top = 1
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.corner_radius_bottom_left = 2
	sb.corner_radius_bottom_right = 2
	sb.content_margin_left = 9.0
	sb.content_margin_right = 9.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	outer.add_theme_stylebox_override(&"panel", sb)

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.add_child(col)

	var form_str: String = str(card.get("formation_label", "")).strip_edges()
	if form_str == "":
		form_str = _tr(loc_override, "ui.fight.plain_row", "Plain row")
	var flbl := Label.new()
	flbl.name = "FighterFormationLabel"
	flbl.text = "%s · %s" % [_tr(loc_override, "ui.fight_card.formation", "Formation"), form_str]
	flbl.theme_type_variation = &"RowLabel"
	flbl.add_theme_font_size_override(&"font_size", 12)
	flbl.add_theme_color_override(&"font_color", Illustrated.GILT)
	flbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(flbl)

	var hint := Label.new()
	hint.name = "FighterFooterHint"
	hint.text = _tr(loc_override, "ui.fight_card.middle_click_or_pause_to_lock_esc_to_close", "")
	hint.add_theme_font_size_override(&"font_size", 11)
	hint.add_theme_color_override(&"font_color", MUTED_INK)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(hint)

	return outer


# --- Section builders ---------------------------------------------------------------------------

static func _build_linh_can_section(card: Dictionary, width: float, cb: bool, loc_override: Loc = null) -> PanelContainer:
	var sec := PanelContainer.new()
	sec.name = "FighterLinhCanSection"
	sec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.custom_minimum_size = Vector2(width, 0.0)
	sec.size.x = width

	var sb := StyleBoxFlat.new()
	sb.bg_color = PARCHMENT_STRIP
	sb.border_color = Illustrated.BRASS_DIM
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sec.add_theme_stylebox_override(&"panel", sb)

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 5)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sec.add_child(col)

	var grade: String = str(card.get("roots_grade", "")).strip_edges()
	var head_txt: String = "LINH CĂN" + ((" · " + grade) if grade != "" else "")
	col.add_child(_micro_heading(head_txt))

	var inner_w: float = maxf(120.0, width - 16.0)
	var roots_list: Array = Array(card.get("roots_list", []))
	var added_chips: int = 0
	if not roots_list.is_empty():
		var flow := HFlowContainer.new()
		flow.name = "FighterRootsFlow"
		flow.add_theme_constant_override(&"h_separation", 8)
		flow.add_theme_constant_override(&"v_separation", 4)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.custom_minimum_size = Vector2(inner_w, 0.0)
		flow.size.x = inner_w
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for raw_r in roots_list:
			if not (raw_r is Dictionary):
				continue
			var rd: Dictionary = raw_r as Dictionary
			var eid: String = str(rd.get("id", "")).strip_edges().to_lower()
			if eid == "":
				continue
			var pur: float = float(rd.get("purity", 0.0))
			var is_var: bool = bool(rd.get("variant", false))
			var pur_txt: String = _fmt_purity(pur)
			var extra_txt: String = ("%s ✦" % pur_txt) if is_var else pur_txt
			var chip: HBoxContainer = RosewoodTheme.make_element_chip(eid, true, extra_txt, cb, loc_override)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if not RosewoodTheme.ELEMENT_HUES.has(eid):
				var custom_lbl: String = str(rd.get("label", "")).strip_edges()
				var word_node: Label = chip.find_child("ElementWord", false, false) as Label
				if custom_lbl != "" and word_node != null:
					word_node.text = "%s %s" % [custom_lbl, extra_txt]
			flow.add_child(chip)
			added_chips += 1
		if added_chips > 0:
			col.add_child(flow)
		else:
			flow.free()

	if added_chips == 0:
		var fallback_str: String = str(card.get("roots", "")).strip_edges()
		var fb := Label.new()
		fb.name = "FighterRootsFallback"
		fb.text = fallback_str if fallback_str != "" else "—"
		fb.add_theme_font_size_override(&"font_size", 13)
		fb.add_theme_color_override(&"font_color", Illustrated.INK if fallback_str != "" else MUTED_INK)
		fb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size = Vector2(inner_w, 0.0)
		fb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(fb)

	return sec


static func _build_vitals_grid(card: Dictionary, width: float, loc_override: Loc = null) -> PanelContainer:
	var sec := PanelContainer.new()
	sec.name = "FighterVitalsGrid"
	sec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.custom_minimum_size = Vector2(width, 0.0)
	sec.size.x = width

	var sb := StyleBoxFlat.new()
	sb.bg_color = PARCHMENT_STRIP
	sb.border_color = DIVIDER_SEPIA
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sec.add_theme_stylebox_override(&"panel", sb)

	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 5)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sec.add_child(col)

	# Row 1: HEALTH | LINH LỰC
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override(&"separation", 8)
	row1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row1)

	var hp_cur: float = maxf(0.0, float(card.get("hp_cur", 0.0)))
	var hp_max: float = maxf(0.0, float(card.get("hp_max", 0.0)))
	var hp_cell := _vital_cell(
		_tr(loc_override, "ui.fight_card.health", "Health"),
		"%s / %s" % [_fmt_amount(hp_cur, loc_override), _fmt_amount(hp_max, loc_override)],
		""
	)
	hp_cell.name = "VitalHealth"
	row1.add_child(hp_cell)
	row1.add_child(_v_hairline())

	var qi_cur: float = maxf(0.0, float(card.get("qi_cur", 0.0)))
	var qi_max: float = maxf(0.0, float(card.get("qi_max", 0.0)))
	var res_pct: float = float(card.get("reserved_pct", 0.0))
	var res_note: String = ("res %.0f%%" % res_pct) if res_pct >= 0.5 else ""
	var qi_cell := _vital_cell(
		_tr(loc_override, "ui.fight_card.linh_luc", "Linh Lực"),
		"%s / %s" % [_fmt_amount(qi_cur, loc_override), _fmt_amount(qi_max, loc_override)],
		res_note
	)
	qi_cell.name = "VitalQi"
	row1.add_child(qi_cell)

	col.add_child(_h_hairline())

	# Row 2: WARD | BODY SHIELD
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override(&"separation", 8)
	row2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row2)

	var ward_pts: float = float(card.get("ward_pts", 0.0))
	var ward_layer: float = float(card.get("ward_layer", 1.0))
	var drain: float = float(card.get("drain", 0.0))
	var ward_txt: String = "%s pts · ×%.2f · drain %s" % [_fmt_amount(ward_pts, loc_override), ward_layer, _fmt_amount(drain, loc_override)]
	var ward_cell := _vital_cell(_tr(loc_override, "ui.fight_card.ward", "Ward"), ward_txt, "", 13)
	ward_cell.name = "VitalWard"
	row2.add_child(ward_cell)
	row2.add_child(_v_hairline())

	var bs_raw: String = str(card.get("body_shield_val", "")).strip_edges()
	var bs_txt: String = bs_raw if bs_raw != "" else "—"
	var bs_cell := _vital_cell(_tr(loc_override, "ui.fight_card.body_shield", "Body Shield"), bs_txt, "", 13, bs_txt == "—")
	bs_cell.name = "VitalBodyShield"
	row2.add_child(bs_cell)

	return sec


static func _build_stats_strip(card: Dictionary, width: float, loc_override: Loc = null) -> PanelContainer:
	var sec := PanelContainer.new()
	sec.name = "FighterStatsStrip"
	sec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.custom_minimum_size = Vector2(width, 0.0)
	sec.size.x = width

	var sb := StyleBoxFlat.new()
	sb.bg_color = STATS_BAND_BG
	sb.border_color = Color(Illustrated.SEPIA, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	sec.add_theme_stylebox_override(&"panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sec.add_child(row)

	var blk_val: float = float(card.get("block", 0.0))
	var eva_val: float = float(card.get("evade", 0.0))
	var crit_val: float = float(card.get("crit", 0.0))
	var crit_mult: float = float(card.get("crit_mult", 1.7))
	var ds_val: float = float(card.get("divine_sense", 1.0))

	var cols := [
		[_tr(loc_override, "ui.fight_card.block", "Block"), "%.2f" % blk_val],
		[_tr(loc_override, "ui.fight_card.evade", "Evade"), "%.0f%%" % (eva_val * 100.0)],
		[_tr(loc_override, "ui.fight_card.crit", "Crit"), "%.0f%% (×%.1f)" % [crit_val * 100.0, crit_mult]],
		[_tr(loc_override, "ui.fight_card.than_thuc", "Thần Thức"), "%.2f" % ds_val],
	]
	for idx in cols.size():
		if idx > 0:
			row.add_child(_v_hairline())
		var kv: Array = cols[idx]
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override(&"separation", 1)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lbl := Label.new()
		lbl.text = str(kv[0])
		lbl.theme_type_variation = &"RowLabel"
		lbl.add_theme_font_size_override(&"font_size", 11)
		lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(lbl)
		var val := Label.new()
		val.text = str(kv[1])
		val.theme_type_variation = &"RowLabel"
		val.add_theme_font_size_override(&"font_size", 13)
		val.add_theme_color_override(&"font_color", Illustrated.INK)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(val)
		row.add_child(cell)

	return sec


static func _build_resist_section(card: Dictionary, width: float, cb: bool, loc_override: Loc = null) -> VBoxContainer:
	var sec := VBoxContainer.new()
	sec.name = "FighterResistSection"
	sec.add_theme_constant_override(&"separation", 4)
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.custom_minimum_size = Vector2(width, 0.0)
	sec.size.x = width
	sec.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 6)
	top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sec.add_child(top)

	var rh := _micro_heading(_tr(loc_override, "ui.fight_card.resistances", "Resistances"))
	rh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(rh)

	var soul_res: float = float(card.get("soul_res", 0.0))
	var soul_lbl := Label.new()
	soul_lbl.name = "FighterSoulResLabel"
	soul_lbl.text = "%s: %s" % [_tr(loc_override, "ui.fight_card.soul_res", "Soul Res"), _fmt_amount(soul_res, loc_override)]
	soul_lbl.theme_type_variation = &"RowLabel"
	soul_lbl.add_theme_font_size_override(&"font_size", 12)
	soul_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
	soul_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	soul_lbl.size_flags_horizontal = Control.SIZE_SHRINK_END
	soul_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(soul_lbl)

	var resist: Dictionary = card.get("resist", {}) if card.get("resist") is Dictionary else {}
	if resist.is_empty():
		var none_lbl := Label.new()
		none_lbl.name = "FighterResistNone"
		none_lbl.text = _tr(loc_override, "ui.fight_card.none_by_type", "None")
		none_lbl.add_theme_font_size_override(&"font_size", 12)
		none_lbl.add_theme_color_override(&"font_color", MUTED_INK)
		none_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sec.add_child(none_lbl)
	else:
		var flow := HFlowContainer.new()
		flow.name = "FighterResistFlow"
		flow.add_theme_constant_override(&"h_separation", 6)
		flow.add_theme_constant_override(&"v_separation", 4)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flow.custom_minimum_size = Vector2(width, 0.0)
		flow.size.x = width
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for k in resist.keys():
			var ks: String = str(k)
			flow.add_child(_make_resist_chip(ks, float(resist[k]), cb))
		sec.add_child(flow)

	return sec


static func _build_techniques_section(techs: PackedStringArray, width: float, loc_override: Loc = null) -> VBoxContainer:
	var sec := VBoxContainer.new()
	sec.name = "FighterTechniquesSection"
	sec.add_theme_constant_override(&"separation", 3)
	sec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec.custom_minimum_size = Vector2(width, 0.0)
	sec.size.x = width
	sec.mouse_filter = Control.MOUSE_FILTER_IGNORE

	sec.add_child(_h_hairline())
	sec.add_child(_micro_heading(_tr(loc_override, "ui.fight_card.cong_phap", "Công pháp")))

	var list_lbl := Label.new()
	list_lbl.name = "FighterTechniquesList"
	list_lbl.text = " · ".join(techs)
	list_lbl.add_theme_font_size_override(&"font_size", 13)
	list_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	list_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_lbl.custom_minimum_size = Vector2(width, 0.0)
	list_lbl.size.x = width
	list_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sec.add_child(list_lbl)

	return sec


# --- Helpers ------------------------------------------------------------------------------------

static func _vital_cell(label_txt: String, val_txt: String, note_txt: String, val_fs: int = 14, muted_val: bool = false) -> VBoxContainer:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override(&"separation", 1)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(_micro_heading(label_txt))

	if note_txt != "":
		var vrow := HBoxContainer.new()
		vrow.add_theme_constant_override(&"separation", 6)
		vrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vl := Label.new()
		vl.text = val_txt
		vl.theme_type_variation = &"RowLabel"
		vl.add_theme_font_size_override(&"font_size", val_fs)
		vl.add_theme_color_override(&"font_color", MUTED_INK if muted_val else Illustrated.INK)
		vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vrow.add_child(vl)
		var nl := Label.new()
		nl.text = note_txt
		nl.add_theme_font_size_override(&"font_size", 12)
		nl.add_theme_color_override(&"font_color", MUTED_INK)
		nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vrow.add_child(nl)
		cell.add_child(vrow)
	else:
		var vl := Label.new()
		vl.text = val_txt
		vl.theme_type_variation = &"RowLabel"
		vl.add_theme_font_size_override(&"font_size", val_fs)
		vl.add_theme_color_override(&"font_color", MUTED_INK if muted_val else Illustrated.INK)
		vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(vl)
	return cell


static func _make_resist_chip(key: String, val: float, cb: bool) -> PanelContainer:
	var kl: String = key.strip_edges().to_lower()
	var hue: Color = _resist_hue(kl, cb)
	var label_txt: String = str(_RESIST_LABELS.get(kl, FightLog.humanize_id(key)))

	var pill := PanelContainer.new()
	pill.name = "ResistChip_" + kl
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = CHIP_BG
	sb.border_color = hue
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	pill.add_theme_stylebox_override(&"panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(row)

	var swatch := ColorRect.new()
	swatch.color = hue
	swatch.custom_minimum_size = Vector2(6.0, 6.0)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(swatch)

	var lbl := Label.new()
	lbl.text = "%s %s" % [label_txt, _fmt_amount(val)]
	lbl.add_theme_font_size_override(&"font_size", 12)
	lbl.add_theme_color_override(&"font_color", CHIP_TEXT)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)
	return pill


static func _resist_hue(kl: String, cb: bool) -> Color:
	var elem_map := {
		"fire": "hoa", "hoa": "hoa",
		"cold": "bang", "ice": "bang", "bang": "bang",
		"lightning": "loi", "loi": "loi",
		"water": "thuy", "thuy": "thuy",
		"wood": "moc", "moc": "moc",
		"earth": "tho", "tho": "tho",
		"metal": "kim", "kim": "kim",
		"wind": "phong", "phong": "phong",
		"light": "quang", "quang": "quang",
		"dark": "am", "darkness": "am", "am": "am",
		"chaos": "hon_don", "hon_don": "hon_don",
	}
	if elem_map.has(kl):
		return RosewoodTheme.element_meta(str(elem_map[kl]), cb).color as Color
	if kl == "phys" or kl == "physical":
		return Color("#D6DCE5")
	if kl == "force":
		return Color("#9AD0EC") if cb else Color("#B5F5E0")
	if kl == "soul":
		return Color("#C8B0FF")
	return Color("#E8D9B5")


static func _micro_heading(text: String) -> Label:
	var h := Label.new()
	h.text = text
	h.theme_type_variation = &"RowLabel"
	h.add_theme_font_size_override(&"font_size", 11)
	h.add_theme_color_override(&"font_color", Illustrated.GILT)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func _h_hairline() -> ColorRect:
	var r := ColorRect.new()
	r.color = DIVIDER_SEPIA
	r.custom_minimum_size = Vector2(0.0, 1.0)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _v_hairline() -> ColorRect:
	var r := ColorRect.new()
	r.color = DIVIDER_SEPIA
	r.custom_minimum_size = Vector2(1.0, 0.0)
	r.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _format_power_pill(raw: String, loc_override: Loc = null) -> String:
	var s: String = raw.strip_edges()
	if s == "":
		return ""
	var low: String = s.to_lower()
	if low.begins_with("power "):
		s = s.substr(6).strip_edges()
	elif low.begins_with("chiến lực "):
		s = s.substr(10).strip_edges()
	return ("%s %s" % [_tr(loc_override, "ui.fight_card.power", "Power"), s]) if s != "" else ""


static func _fmt_purity(p: float) -> String:
	return str(int(roundf(p))) if is_equal_approx(p, roundf(p)) else ("%.1f" % p)


static func _fmt_amount(x: float, loc_override: Loc = null) -> String:
	return HudReadouts.stones_text(x, loc_override)
