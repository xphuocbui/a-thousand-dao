class_name FighterCardView
extends RefCounted
## Rich Fighter Dossier Hover Card renderer for [TooltipLayer] (ADR-0005, ADR-0006),
## mirroring [ItemCardView]'s Carved Rosewood & Brass + Xuan Parchment polish.
##
## Pure UI renderer: consumes a pre-built read-only `fighter_card` Dictionary and touches
## zero gameplay state, WorldDB records, or files.

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")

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
const DIVIDER_SEPIA := Color(0.541, 0.451, 0.333, 0.40)  # #8A7355 @ 40%
const MUTED_INK := Color("#685A48")
const CHIP_BG := Color("#0B0D10")
const CHIP_TEXT := Color("#F4F1E8")
const BAR_TROUGH_BG := Color("#160E0A")
const BAR_TROUGH_RIM := Color("#8A6D3B")
const BAR_HP_COL := Color("#B83838")
const BAR_HP_COL_CB := Color("#D55E00")
const BAR_QI_COL := Color("#1F5498")
const BAR_WARD_COL := Color("#3B8A7E")
const BAR_WARD_COL_CB := Color("#56B4E9")
const BAR_RESERVED_COL := Color("#3B3438")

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
const _RESIST_ELEM := {
	"fire": "hoa",
	"hoa": "hoa",
	"cold": "bang",
	"ice": "bang",
	"bang": "bang",
	"lightning": "loi",
	"loi": "loi",
	"water": "thuy",
	"thuy": "thuy",
	"wood": "moc",
	"moc": "moc",
	"earth": "tho",
	"tho": "tho",
	"metal": "kim",
	"kim": "kim",
	"wind": "phong",
	"phong": "phong",
	"light": "quang",
	"quang": "quang",
	"dark": "am",
	"darkness": "am",
	"am": "am",
	"chaos": "hon_don",
	"hon_don": "hon_don",
}


static func _tr(loc_override: Loc, key: String, fallback: String = "") -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null and (l.has_key(key) or fallback == ""):
		return l.t(key)
	return fallback if fallback != "" else key


static func _eff_w(width: float) -> float:
	return maxf(width, MIN_WIDTH - 24.0) if width > 0.0 else (MIN_WIDTH - 24.0)


static func _panel(node_name: String, width: float, sb: StyleBox) -> PanelContainer:
	var p := _W.panel(null, sb, node_name, true)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(width, 0.0)
	p.size.x = width
	return p


static func _vbox(
	parent: Control, sep: int, node_name: String = "", width: float = 0.0, vflag: int = -1
) -> VBoxContainer:
	var v := _W.vbox(parent, sep, node_name, true)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		v.custom_minimum_size = Vector2(width, 0.0)
		v.size.x = width
	if vflag >= 0:
		v.size_flags_vertical = vflag
	return v


static func _hbox(parent: Control, sep: int, node_name: String = "") -> HBoxContainer:
	var h := _W.hbox(parent, sep, node_name, true)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func _lbl(
	parent: Control,
	text: String,
	fs: int,
	col: Color,
	variation: StringName = &"",
	node_name: String = "",
	wrap: bool = false,
	sfh: int = -1,
	sfv: int = -1
) -> Label:
	var l := _W.lbl(parent, text, fs, col, wrap, variation, node_name, wrap and sfh < 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sfh >= 0:
		l.size_flags_horizontal = sfh
	if sfv >= 0:
		l.size_flags_vertical = sfv
	return l


## Builds the Hero Header banner (`FighterCardHeader`): dark rosewood `#1E140D` subtly washed
## with the side's colour, 2 px antique-brass trim, dark-wood brass portrait socket accented with
## `frame_portrait_hero`, fighter name + side badge, painted Realm crest medallion, optional primary
## Dao Way crest (`24 px`), sect affiliation, and optional LockBadge + Power pill.
static func build_header(
	card: Dictionary, width: float, portrait_tex: Texture2D = null, lock_pill: Control = null, loc_override: Loc = null
) -> PanelContainer:
	var eff_w: float = _eff_w(width)
	var is_player: bool = bool(card.get("is_player", str(card.get("side", "A")) == "A"))
	var cb: bool = bool(card.get("colourblind", false))
	var wash_col: Color = (
		(SIDE_A_WASH_CB if cb else SIDE_A_WASH) if is_player else (SIDE_B_WASH_CB if cb else SIDE_B_WASH)
	)
	var outer := _panel(
		"FighterCardHeader", eff_w, _W.sb(HEADER_BG.lerp(wash_col, 0.22), Illustrated.BRASS, 2, 3, 10, 6)
	)
	var hrow := _hbox(outer, 10)
	var ptex: Texture2D = portrait_tex
	if ptex == null:
		var raw_p: Variant = card.get("portrait", null)
		if raw_p is Texture2D:
			ptex = raw_p as Texture2D
		elif raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
			ptex = PortraitPicker.texture_for(raw_p as Dictionary)
	var socket_rim: Color = Illustrated.BRASS.lerp(wash_col, 0.28)
	var psocket := _W.panel(
		hrow, _W.sb(Color("#140C08"), socket_rim, 2, 3, 2, 2, 2, Color(0.03, 0.015, 0.008, 0.55)), "FighterPortraitSocket"
	)
	_W.ctl(
		psocket,
		{
			"min": Vector2(54.0, 68.0),
			"mf": Control.MOUSE_FILTER_IGNORE,
			"sfh": Control.SIZE_SHRINK_BEGIN,
			"sfv": Control.SIZE_SHRINK_CENTER,
		}
	)
	if ptex != null:
		var med := _W.tex_rect(
			psocket,
			ptex,
			Vector2(54.0, 68.0),
			TextureRect.STRETCH_KEEP_ASPECT_COVERED,
			"FighterPortraitMedallion"
		)
		med.clip_contents = true
		med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		var ph := PlaceholderArt.make(Vector2(54.0, 68.0), "", loc_override)
		ph.name = "FighterPortraitMedallion"
		ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		psocket.add_child(ph)
	Illustrated.attach_realm_portrait_frame(psocket, _resolve_realm_index(card))
	var mid := _vbox(hrow, 2, "FighterHeaderInfo", 0.0, Control.SIZE_SHRINK_CENTER)
	var name_str: String = str(card.get("name", ""))
	var name_row := _hbox(mid, 6, "FighterNameRow")
	var long_nm: bool = name_str.length() > 16
	_lbl(
		name_row,
		name_str,
		19,
		NAME_GOLD,
		&"HeadingLabel",
		"TooltipTitle",
		long_nm,
		Control.SIZE_EXPAND_FILL if long_nm else Control.SIZE_SHRINK_BEGIN,
		Control.SIZE_SHRINK_CENTER
	)
	_lbl(
		name_row,
		_tr(loc_override, "ui.fight.you", "You") if is_player else _tr(loc_override, "ui.fight.foe", "Foe"),
		12,
		SECT_MUTED,
		&"RowLabel",
		"FighterSideBadge",
		false,
		Control.SIZE_SHRINK_BEGIN,
		Control.SIZE_SHRINK_CENTER
	)
	var hdr_rhythm: String = str(card.get("rhythm_state", "")).strip_edges().to_lower()
	var hdr_composed: bool = bool(card.get("composed", false)) or hdr_rhythm == "composed"
	var hdr_pressing: bool = (bool(card.get("pressing", false)) or hdr_rhythm == "pressing") and not hdr_composed
	if hdr_composed or hdr_pressing:
		var crest_col: Color = (
			(FightHudTelegraphs.COL_JADE_CB if cb else FightHudTelegraphs.COL_JADE)
			if hdr_composed
			else (FightHudTelegraphs.COL_PRESSING_CB if cb else FightHudTelegraphs.COL_PRESSING)
		)
		var crest_txt: String = (
			FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.composed_crest", "COMPOSED")
			if hdr_composed
			else FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.pressing_crest", "PRESSING")
		)
		var crest_pill := _make_telegraph_pill(crest_txt, crest_col, "FighterRhythmCrest")
		crest_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		crest_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		name_row.add_child(crest_pill)
	var way_dict: Dictionary = _resolve_primary_way(card)
	var realm_str: String = str(card.get("realm", "")).strip_edges()
	if realm_str != "" or not way_dict.is_empty():
		var realm_tex: Texture2D = _resolve_realm_crest(card, realm_str) if realm_str != "" else null
		if realm_tex != null or not way_dict.is_empty():
			var realm_row := _hbox(mid, 5, "FighterRealmRow")
			if realm_tex != null:
				realm_row.add_child(_make_realm_medallion(realm_tex, 24.0))
			if not way_dict.is_empty():
				var way_badge: PanelContainer = Illustrated.dao_way_badge(way_dict, 24.0)
				way_badge.name = "FighterDaoWayBadge"
				way_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				way_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				way_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
				realm_row.add_child(way_badge)
			if realm_str != "":
				_lbl(
					realm_row,
					realm_str,
					14,
					REALM_BONE,
					&"",
					"FighterRealmLabel",
					true,
					Control.SIZE_EXPAND_FILL,
					Control.SIZE_SHRINK_CENTER
				)
		else:
			_lbl(mid, realm_str, 14, REALM_BONE, &"", "FighterRealmLabel", true)
	var sect_raw: String = str(card.get("sect_name", "")).strip_edges()
	_lbl(
		mid,
		sect_raw if sect_raw != "" else _tr(loc_override, "ui.fight.rogue_cultivator", "Rogue Cultivator"),
		12,
		SECT_MUTED,
		&"",
		"FighterSectLabel",
		true
	)
	var power_text: String = _format_power_pill(str(card.get("power", "")), loc_override)
	if lock_pill != null or power_text != "":
		var right_col := _W.vbox(hrow, 4, "FighterHeaderRight")
		_W.ctl(
			right_col,
			{"mf": Control.MOUSE_FILTER_IGNORE, "sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_BEGIN}
		)
		if lock_pill != null:
			_W.ctl(lock_pill, {"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_BEGIN})
			right_col.add_child(lock_pill)
		if power_text != "":
			var ppill := _W.panel(
				right_col, _W.sb(POWER_PILL_BG, Illustrated.BRASS_DIM, 1, 3, 8, 3), "FighterPowerPill"
			)
			_W.ctl(
				ppill,
				{"mf": Control.MOUSE_FILTER_IGNORE, "sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_BEGIN}
			)
			var prow := _W.hbox(ppill, 4, "FighterPowerRow")
			prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			prow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var rating_tex: Texture2D = UiSymbols.tex("rating", cb)
			if rating_tex != null:
				var ric := _W.tex_rect(
					prow,
					rating_tex,
					Vector2(16.0, 16.0),
					TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
					"FighterPowerIcon"
				)
				ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_lbl(
				prow,
				power_text,
				12,
				NAME_GOLD,
				&"RowLabel",
				"FighterPowerLabel",
				false,
				Control.SIZE_SHRINK_BEGIN,
				Control.SIZE_SHRINK_CENTER
			)
	return outer


## Populates [param body_box] with the structured fighter dossier sections:
## Linh Căn Strip, Live Combat Vitals Grid, 4-Up Secondary Stat Strip,
## Resistances & Soul Strip, and (when non-empty) Công pháp (Techniques).
static func populate_body(body_box: VBoxContainer, card: Dictionary, width: float, loc_override: Loc = null) -> void:
	# Tighten inter-section spacing so locked/pinned cards keep clean bottom clearance above the 720p playback strip.
	body_box.add_theme_constant_override(&"separation", 4)
	var eff_w: float = _eff_w(width)
	var cb: bool = bool(card.get("colourblind", false))
	body_box.add_child(_build_linh_can_section(card, eff_w, cb, loc_override))
	body_box.add_child(_build_vitals_grid(card, eff_w, cb, loc_override))
	var live_sec: Control = _build_live_telegraphs_section(card, eff_w, cb, loc_override)
	if live_sec != null:
		body_box.add_child(live_sec)
	body_box.add_child(_build_stats_strip(card, eff_w, cb, loc_override))
	body_box.add_child(_build_resist_section(card, eff_w, cb, loc_override))
	var clean_techs: PackedStringArray = PackedStringArray()
	for raw_t in Array(card.get("techniques", [])):
		var ts: String = str(raw_t).strip_edges()
		if ts != "":
			clean_techs.append(ts)
	if not clean_techs.is_empty():
		body_box.add_child(_build_techniques_section(clean_techs, eff_w, cb, loc_override))


## Builds the Formation Footer Strip (`FighterCardFooter`): shaded `#E4D8BE` bottom band
## showing active formation & share plus the quiet lock/close hint.
static func build_footer(card: Dictionary, width: float, loc_override: Loc = null) -> Control:
	var eff_w: float = _eff_w(width)
	var cb: bool = bool(card.get("colourblind", false))
	var sb := _W.sb(FOOTER_BG, Illustrated.BRASS_DIM, 0, 0, 9, 4)
	sb.border_width_top = 1
	sb.corner_radius_bottom_left = 2
	sb.corner_radius_bottom_right = 2
	var outer := _panel("FighterCardFooter", eff_w, sb)
	var col := _vbox(outer, 1)
	var form_str: String = _normalize_pct_spacing(str(card.get("formation_label", "")).strip_edges())
	if form_str == "":
		form_str = _tr(loc_override, "ui.fight.plain_row", "Plain row")
	var form_row := _hbox(col, 5, "FighterFormationRow")
	var form_tex: Texture2D = UiSymbols.tex("trait:formation_master", cb)
	if form_tex == null:
		form_tex = UiSymbols.tex("win_dao_do", cb)
	if form_tex != null:
		var fic := _W.tex_rect(
			form_row,
			form_tex,
			Vector2(16.0, 16.0),
			TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"FighterFormationIcon"
		)
		fic.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		fic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl(
		form_row,
		"%s · %s" % [_tr(loc_override, "ui.fight_card.formation", "Formation"), form_str],
		12,
		Illustrated.GILT,
		&"RowLabel",
		"FighterFormationLabel",
		true,
		Control.SIZE_EXPAND_FILL,
		Control.SIZE_SHRINK_CENTER
	)
	_lbl(
		col,
		_tr(loc_override, "ui.fight_card.middle_click_or_pause_to_lock_esc_to_close", ""),
		11,
		MUTED_INK,
		&"",
		"FighterFooterHint",
		true
	)
	return outer


# --- Section builders ---------------------------------------------------------------------------


static func _build_linh_can_section(
	card: Dictionary, width: float, cb: bool, loc_override: Loc = null
) -> PanelContainer:
	var sb := _W.sb(PARCHMENT_STRIP, Illustrated.BRASS_DIM, 0, 0, 8, 4)
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	var sec := _panel("FighterLinhCanSection", width, sb)
	var col := _vbox(sec, 4)
	var grade: String = str(card.get("roots_grade", "")).strip_edges()
	var lc_hdr: String = _tr(loc_override, "ui.char.linh_can", "LINH CĂN").to_upper()
	col.add_child(_micro_heading(lc_hdr + ((" · " + grade) if grade != "" else "")))
	var inner_w: float = maxf(120.0, width - 16.0)
	var roots_list: Array = Array(card.get("roots_list", []))
	var added_chips: int = 0
	if not roots_list.is_empty():
		var flow := _W.hflow(null, 8, 4, "FighterRootsFlow")
		_W.ctl(flow, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(inner_w, 0.0), "mf": Control.MOUSE_FILTER_IGNORE})
		flow.size.x = inner_w
		for raw_r in roots_list:
			if not (raw_r is Dictionary):
				continue
			var rd: Dictionary = raw_r as Dictionary
			var eid: String = str(rd.get("id", "")).strip_edges().to_lower()
			if eid == "":
				continue
			var pur_txt: String = _fmt_purity(float(rd.get("purity", 0.0)))
			var chip: HBoxContainer = RosewoodTheme.make_element_chip(eid, true, pur_txt, cb, loc_override)
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var canon_lbl: String = _root_element_label(eid, rd, loc_override)
			var word_node: Label = chip.find_child("ElementWord", false, false) as Label
			if canon_lbl != "" and word_node != null:
				word_node.text = "%s %s" % [canon_lbl, pur_txt]
			flow.add_child(chip)
			added_chips += 1
		if added_chips > 0:
			col.add_child(flow)
		else:
			flow.free()
	if added_chips == 0:
		var fb_str: String = str(card.get("roots", "")).strip_edges()
		var fb := _lbl(
			col,
			fb_str if fb_str != "" else "—",
			13,
			Illustrated.INK if fb_str != "" else MUTED_INK,
			&"",
			"FighterRootsFallback",
			true
		)
		fb.custom_minimum_size = Vector2(inner_w, 0.0)
	return sec


static func _build_vitals_grid(
	card: Dictionary, width: float, cb: bool = false, loc_override: Loc = null
) -> PanelContainer:
	var sec := _panel("FighterVitalsGrid", width, _W.sb(PARCHMENT_STRIP, DIVIDER_SEPIA, 1, 3, 8, 5))
	var col := _vbox(sec, 4)
	var row1 := _hbox(col, 8)
	var hp_cur: float = maxf(0.0, float(card.get("hp_cur", 0.0)))
	var hp_max: float = maxf(0.0, float(card.get("hp_max", 0.0)))
	var hp_share: float = clampf(hp_cur / hp_max, 0.0, 1.0) if hp_max > 0.0 else 0.0
	var hp_cell := _vital_cell(
		_tr(loc_override, "ui.fight_card.health", "Health"),
		"%s / %s" % [_fmt_amount(hp_cur, loc_override), _fmt_amount(hp_max, loc_override)],
		"",
		14,
		false,
		"tp_can_cot",
		cb,
		hp_share,
		BAR_HP_COL_CB if cb else BAR_HP_COL
	)
	hp_cell.name = "VitalHealth"
	row1.add_child(hp_cell)
	row1.add_child(_v_hairline())
	var qi_cur: float = maxf(0.0, float(card.get("qi_cur", 0.0)))
	var qi_max: float = maxf(0.0, float(card.get("qi_max", 0.0)))
	var qi_share: float = clampf(qi_cur / qi_max, 0.0, 1.0) if qi_max > 0.0 else 0.0
	var res_pct: float = float(card.get("reserved_pct", 0.0))
	var qi_cell := _vital_cell(
		_tr(loc_override, "ui.char.vital_short.linh_luc", "Spiritual Power").to_upper(),
		"%s / %s" % [_fmt_amount(qi_cur, loc_override), _fmt_amount(qi_max, loc_override)],
		("res %.0f%%" % res_pct) if res_pct >= 0.5 else "",
		14,
		false,
		"cult",
		cb,
		qi_share,
		BAR_QI_COL,
		clampf(res_pct / 100.0, 0.0, 1.0)
	)
	qi_cell.name = "VitalQi"
	row1.add_child(qi_cell)
	col.add_child(_h_hairline())
	var row2 := _hbox(col, 8)
	var ward_pts: float = float(card.get("ward_pts", 0.0))
	var ward_layer: float = float(card.get("ward_layer", 1.0))
	var ward_drain: float = float(card.get("drain", 0.0))
	var ward_parts: PackedStringArray = PackedStringArray(["%s pts" % _fmt_amount(ward_pts, loc_override)])
	if not is_equal_approx(ward_layer, 1.0) and absf(ward_layer - 1.0) >= 0.005:
		ward_parts.append("×%.2f" % ward_layer)
	if absf(ward_drain) >= 0.005:
		ward_parts.append("drain %s" % _fmt_amount(ward_drain, loc_override))
	var ward_txt: String = " · ".join(ward_parts)
	var ward_cell := _vital_cell(
		_tr(loc_override, "ui.fight_card.ward", "Ward"),
		ward_txt,
		"",
		13,
		false,
		"status_shield",
		cb,
		1.0 if ward_pts > 0.0 else -1.0,
		BAR_WARD_COL_CB if cb else BAR_WARD_COL
	)
	ward_cell.name = "VitalWard"
	row2.add_child(ward_cell)
	row2.add_child(_v_hairline())
	var bs_raw: String = str(card.get("body_shield_val", "")).strip_edges()
	var bs_txt: String = bs_raw if bs_raw != "" else "—"
	var bs_sym: String = "status_shield"
	var bs_cell := _vital_cell(
		_tr(loc_override, "ui.fight_card.body_shield", "Body Shield"),
		bs_txt,
		"",
		13,
		bs_txt == "—",
		bs_sym,
		cb
	)
	bs_cell.name = "VitalBodyShield"
	row2.add_child(bs_cell)
	var has_soul_bar: bool = bool(card.get("has_soul_bar", false)) or float(card.get("soul_share", 1.0)) < 0.999
	var ref_state: int = int(card.get("death_refusal_state", 0))
	if has_soul_bar or ref_state > 0:
		col.add_child(_h_hairline())
		var row3 := _hbox(col, 8)
		if has_soul_bar:
			var soul_sh: float = clampf(float(card.get("soul_share", 1.0)), 0.0, 1.0)
			var s_pct: int = int(round(soul_sh * 100.0))
			var p_pct: int = int(round(clampf(float(card.get("parity_share", 1.0)), 0.0, 1.0) * 100.0))
			var soul_cell := _vital_cell(
				FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.soul_integrity_title", "Soul Integrity"),
				"%d%%" % s_pct,
				FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.parity_short", "parity {p}%", {"p": p_pct}),
				13,
				false,
				"tp_than_hon",
				cb,
				soul_sh,
				FightHudTelegraphs.COL_INDIGO_SOUL_CB if cb else FightHudTelegraphs.COL_INDIGO_SOUL
			)
			soul_cell.name = "VitalSoulIntegrity"
			row3.add_child(soul_cell)
		if has_soul_bar and ref_state > 0:
			row3.add_child(_v_hairline())
		if ref_state > 0:
			var r_lbl: String = (
				FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.refusal_armed_short", "Armed (1 HP)")
				if ref_state == 1
				else FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.refusal_spent_short", "Shattered")
			)
			var ref_cell := _vital_cell(
				FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.refusal_heading", "Death Refusal"),
				r_lbl,
				str(card.get("death_refusal_source", "")),
				13,
				ref_state == 2,
				"badge_star_dao",
				cb
			)
			ref_cell.name = "VitalDeathRefusal"
			row3.add_child(ref_cell)
	return sec


static func _build_live_telegraphs_section(
	card: Dictionary, width: float, cb: bool, loc_override: Loc = null
) -> PanelContainer:
	var rhythm_s: String = str(card.get("rhythm_state", "")).strip_edges().to_lower()
	var composed: bool = bool(card.get("composed", false)) or rhythm_s == "composed"
	var pressing: bool = (bool(card.get("pressing", false)) or rhythm_s == "pressing") and not composed
	var stances: Array = Array(card.get("active_stances", []))
	var bind_mode: String = str(card.get("bind_flame_mode", "")).strip_edges().to_lower()
	var held_rest: bool = bool(card.get("held_rest", false))
	var ward_intents: Array = Array(card.get("ward_intents", []))
	if not composed and not pressing and stances.is_empty() and bind_mode == "" and not held_rest and ward_intents.is_empty():
		return null
	var sb := _W.sb(PARCHMENT_STRIP, DIVIDER_SEPIA, 1, 3, 8, 5)
	var sec := _panel("FighterLiveTelegraphsSection", width, sb)
	var col := _vbox(sec, 4)
	col.add_child(_micro_heading(FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.live_state_heading", "LIVE COMBAT STATE")))
	var inner_w: float = maxf(120.0, width - 16.0)
	var flow := _W.hflow(col, 6, 4, "FighterTelegraphsFlow")
	_W.ctl(flow, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(inner_w, 0.0), "mf": Control.MOUSE_FILTER_IGNORE})
	flow.size.x = inner_w
	if composed:
		var jade_c: Color = FightHudTelegraphs.COL_JADE_CB if cb else FightHudTelegraphs.COL_JADE
		flow.add_child(_make_telegraph_pill(
			FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.composed_crest", "COMPOSED"),
			jade_c,
			"TelegraphPillComposed"
		))
	elif pressing:
		var press_c: Color = FightHudTelegraphs.COL_PRESSING_CB if cb else FightHudTelegraphs.COL_PRESSING
		flow.add_child(_make_telegraph_pill(
			FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.pressing_crest", "PRESSING"),
			press_c,
			"TelegraphPillPressing"
		))
	if not stances.is_empty():
		var st_names: PackedStringArray = PackedStringArray()
		for raw_s in stances:
			if raw_s is Dictionary:
				st_names.append(str((raw_s as Dictionary).get("name", "")))
		var st_txt: String = " · ".join(st_names) if stances.size() >= 2 else (st_names[0] if not st_names.is_empty() else "")
		if st_txt != "":
			var st_col: Color = (FightHudTelegraphs.COL_JADE_CB if cb else FightHudTelegraphs.COL_JADE) if stances.size() >= 2 else Illustrated.BRASS
			flow.add_child(_make_telegraph_pill(st_txt, st_col, "TelegraphPillStance"))
	if bind_mode == "wall" or bind_mode == "fuse":
		var is_fuse: bool = bind_mode == "fuse"
		flow.add_child(_make_telegraph_pill(
			FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.mode_fuse", "[FUSE]") if is_fuse else FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.mode_wall", "[WALL]"),
			FightHudTelegraphs.COL_FUSE_FLAME if is_fuse else FightHudTelegraphs.COL_WALL_AMBER,
			"TelegraphPillMode"
		))
	if held_rest:
		flow.add_child(_make_telegraph_pill(
			FightHudTelegraphs.tr_hud(loc_override, "ui.fight_hud.held_rest_pill", "[HELD REST +{dr}% DR]", {"dr": int(card.get("held_rest_dr_pct", 35))}),
			FightHudTelegraphs.COL_CRIMSON_REST_CB if cb else FightHudTelegraphs.COL_CRIMSON_REST,
			"TelegraphPillHeldRest"
		))
	for raw_wi in ward_intents:
		if raw_wi is Dictionary:
			var wid: Dictionary = raw_wi as Dictionary
			var wcol: Color = wid.get("color", Illustrated.BRASS) as Color if wid.get("color") is Color else Illustrated.BRASS
			flow.add_child(_make_telegraph_pill(str(wid.get("label", wid.get("short_tag", "Ward"))), wcol, "TelegraphPillWard_" + str(wid.get("intent", "cast"))))
	return sec


static func _make_telegraph_pill(text: String, hue: Color, node_name: String) -> PanelContainer:
	var pill := _W.panel(null, _W.sb(CHIP_BG, hue, 1, 3, 6, 2), node_name)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl(pill, text, 11, CHIP_TEXT)
	return pill


static func _build_stats_strip(
	card: Dictionary, width: float, cb: bool = false, loc_override: Loc = null
) -> PanelContainer:
	var sec := _panel("FighterStatsStrip", width, _W.sb(STATS_BAND_BG, Color(Illustrated.SEPIA, 0.55), 1, 3, 6, 4))
	var row := _hbox(sec, 4)
	var cols: Array = [
		[_tr(loc_override, "ui.fight_card.block", "Block"), "%.2f" % float(card.get("block", 0.0)), "status_shield"],
		[
			_tr(loc_override, "ui.fight_card.evade", "Evade"),
			"%.0f%%" % (float(card.get("evade", 0.0)) * 100.0),
			"tp_khi_van"
		],
		[
			_tr(loc_override, "ui.fight_card.crit", "Crit"),
			"%.0f%% (×%.1f)" % [float(card.get("crit", 0.0)) * 100.0, float(card.get("crit_mult", 1.7))],
			"badge_combat_jian"
		],
		[
			_tr(loc_override, "ui.fight.stat_divine_sense", "DIVINE SENSE"),
			"%.2f" % float(card.get("divine_sense", 1.0)),
			"tp_than_hon"
		],
	]
	if card.has("atk") or card.has("attack"):
		var atk_v: float = float(card.get("atk", card.get("attack", 0.0)))
		cols.push_front(["ATK", _fmt_amount(atk_v, loc_override), "badge_combat_jian"])
	if card.has("speed"):
		cols.append(["Speed", "%.2f" % float(card.get("speed", 0.0)), "elem:phong"])
	for idx in cols.size():
		if idx > 0:
			row.add_child(_v_hairline())
		var cell := _vbox(row, 1)
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		var hdr_txt: String = str(cols[idx][0])
		var sym_id: String = str(cols[idx][2])
		var hdr_bb: String = "[b]%s[/b]" % UiSymbols.stat_bb(sym_id, hdr_txt, 11, "#" + Illustrated.GILT.to_html(false), cb)
		var hdr_r: RichTextLabel = _W.rtxt(cell, hdr_bb, 11, Illustrated.GILT, false, "", false, hdr_txt)
		hdr_r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var hvsb: VScrollBar = hdr_r.get_v_scroll_bar()
		if hvsb != null:
			hvsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var val := _lbl(cell, str(cols[idx][1]), 13, Illustrated.INK, &"RowLabel")
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return sec


static func _build_resist_section(card: Dictionary, width: float, cb: bool, loc_override: Loc = null) -> VBoxContainer:
	var sec := _vbox(null, 4, "FighterResistSection", width)
	var top := _hbox(sec, 6)
	var rh := _micro_heading(_tr(loc_override, "ui.fight_card.resistances", "Resistances"))
	rh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(rh)
	var soul_row := _W.hbox(top, 4, "FighterSoulResRow")
	soul_row.size_flags_horizontal = Control.SIZE_SHRINK_END
	soul_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	soul_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var soul_tex: Texture2D = UiSymbols.tex("dmg_soul", cb)
	if soul_tex != null:
		var sic := _W.tex_rect(
			soul_row, soul_tex, Vector2(14.0, 14.0), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FighterSoulResIcon"
		)
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var soul_lbl := _lbl(
		soul_row,
		(
			"%s: %s"
			% [
				_tr(loc_override, "ui.fight_card.soul_res", "Soul Res"),
				_fmt_amount(float(card.get("soul_res", 0.0)), loc_override)
			]
		),
		12,
		Illustrated.GILT,
		&"RowLabel",
		"FighterSoulResLabel",
		false,
		Control.SIZE_SHRINK_END,
		Control.SIZE_SHRINK_CENTER
	)
	soul_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var resist: Dictionary = card.get("resist", {}) if card.get("resist") is Dictionary else {}
	if resist.is_empty():
		_lbl(sec, _tr(loc_override, "ui.fight_card.none_by_type", "None"), 12, MUTED_INK, &"", "FighterResistNone")
	else:
		var flow := _W.hflow(sec, 6, 4, "FighterResistFlow")
		_W.ctl(flow, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(width, 0.0), "mf": Control.MOUSE_FILTER_IGNORE})
		flow.size.x = width
		for k in resist.keys():
			flow.add_child(_make_resist_chip(str(k), float(resist[k]), cb))
	return sec


static func _build_techniques_section(
	techs: PackedStringArray, width: float, cb: bool = false, loc_override: Loc = null
) -> VBoxContainer:
	var sec := _vbox(null, 3, "FighterTechniquesSection", width)
	_W.filigree_rule(sec, 6.0, "FighterTechDivider")
	sec.add_child(_micro_heading_sym(_tr(loc_override, "ui.fight.arts_header", "CULTIVATION ARTS"), "win_codex", cb))
	var list_lbl := _lbl(sec, " · ".join(techs), 13, Illustrated.INK, &"", "FighterTechniquesList", true)
	list_lbl.custom_minimum_size = Vector2(width, 0.0)
	list_lbl.size.x = width
	return sec


# --- Helpers ------------------------------------------------------------------------------------


static func _make_realm_medallion(realm_tex: Texture2D, px: float = 24.0) -> Control:
	var sz: float = maxf(px, 18.0)
	var root := Control.new()
	root.name = "FighterRealmSocket"
	root.custom_minimum_size = Vector2(sz, sz)
	root.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	root.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset_px: float = 0.0
	var sock_tex: Texture2D = UiSymbols.ornament_tex("crest_socket_realm", true)
	if sock_tex != null:
		var sock := _W.tex_rect(
			root, sock_tex, Vector2.ZERO, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FighterRealmSocketRim"
		)
		sock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset_px = roundf(sz * 0.16)
	var crest := _W.tex_rect(
		root, realm_tex, Vector2.ZERO, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FighterRealmCrest"
	)
	crest.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crest.offset_left = inset_px
	crest.offset_top = inset_px
	crest.offset_right = -inset_px
	crest.offset_bottom = -inset_px
	crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root


static func _resolve_primary_way(card: Dictionary) -> Dictionary:
	for k in ["primary_way", "dao_way", "way", "school_way"]:
		var raw: Variant = card.get(k, null)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			return raw as Dictionary
		if raw is String and str(raw).strip_edges() != "":
			return {"id": str(raw).strip_edges()}
	for arr_k in ["dao_ways", "ways"]:
		var raw_arr: Variant = card.get(arr_k, null)
		if raw_arr is Array:
			for entry in raw_arr as Array:
				if entry is Dictionary and not (entry as Dictionary).is_empty():
					return entry as Dictionary
				if entry is String and str(entry).strip_edges() != "":
					return {"id": str(entry).strip_edges()}
	return {}


static func _resolve_realm_index(card: Dictionary, realm_str: String = "") -> int:
	var idx: int = UiSymbols.realm_index_of(card)
	if idx >= 0:
		return idx
	var rs: String = realm_str.strip_edges()
	if rs != "":
		return UiSymbols.realm_index_of({"realm": rs})
	return -1


static func _resolve_realm_crest(card: Dictionary, realm_str: String) -> Texture2D:
	var idx: int = _resolve_realm_index(card, realm_str)
	return UiSymbols.realm_tex(idx) if idx >= 0 else null


static func _vital_cell(
	label_txt: String,
	val_txt: String,
	note_txt: String,
	val_fs: int = 14,
	muted_val: bool = false,
	sym_id: String = "",
	cb: bool = false,
	bar_share: float = -1.0,
	bar_col: Color = BAR_HP_COL,
	reserved_share: float = 0.0
) -> VBoxContainer:
	var cell := _vbox(null, 2)
	if sym_id != "":
		cell.add_child(_micro_heading_sym(label_txt, sym_id, cb))
	else:
		cell.add_child(_micro_heading(label_txt))
	var vcol: Color = MUTED_INK if muted_val else Illustrated.INK
	if note_txt != "":
		var vrow := _hbox(cell, 6)
		_lbl(vrow, val_txt, val_fs, vcol, &"RowLabel")
		_lbl(vrow, note_txt, 12, MUTED_INK, &"", "", false, -1, Control.SIZE_SHRINK_CENTER)
	else:
		_lbl(cell, val_txt, val_fs, vcol, &"RowLabel", "", true)
	if bar_share >= 0.0:
		cell.add_child(_vital_bar(bar_share, bar_col, reserved_share))
	return cell


static func _vital_bar(share: float, fill_col: Color, reserved_share: float = 0.0) -> PanelContainer:
	var s: float = clampf(share, 0.0, 1.0)
	var r_s: float = clampf(reserved_share, 0.0, 1.0)
	var bar := _W.panel(null, _W.sb(BAR_TROUGH_BG, BAR_TROUGH_RIM, 1, 2, 1, 1), "VitalGauge")
	_W.ctl(bar, {"min": Vector2(0.0, 7.0), "sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
	var track := Control.new()
	track.name = "VitalGaugeTrack"
	track.custom_minimum_size = Vector2(0.0, 5.0)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.size_flags_vertical = Control.SIZE_EXPAND_FILL
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.draw.connect(
		func():
			var sz: Vector2 = track.size
			if sz.x <= 1.0 or sz.y <= 0.5:
				return
			var fw: float = sz.x * s
			if fw > 0.5:
				track.draw_rect(Rect2(Vector2.ZERO, Vector2(fw, sz.y)), fill_col)
				track.draw_rect(Rect2(Vector2.ZERO, Vector2(fw, maxf(1.0, sz.y * 0.35))), Color(1.0, 0.97, 0.88, 0.22))
			if r_s > 0.005:
				var rw: float = sz.x * r_s
				track.draw_rect(Rect2(Vector2(sz.x - rw, 0.0), Vector2(rw, sz.y)), BAR_RESERVED_COL)
	)
	bar.add_child(track)
	return bar


static func _resist_icon_texture(kl: String, cb: bool) -> Texture2D:
	if _RESIST_ELEM.has(kl):
		return RosewoodTheme.element_icon_texture(str(_RESIST_ELEM[kl]), cb)
	if kl == "phys" or kl == "physical":
		return UiSymbols.tex("dmg_physical", cb)
	if kl == "force":
		return UiSymbols.tex("dmg_force", cb)
	if kl == "soul":
		return UiSymbols.tex("dmg_soul", cb)
	return null


static func _make_resist_chip(key: String, val: float, cb: bool) -> PanelContainer:
	var kl: String = key.strip_edges().to_lower()
	var hue: Color = _resist_hue(kl, cb)
	var pill := _W.panel(null, _W.sb(CHIP_BG, hue, 1, 3, 6, 2), "ResistChip_" + kl)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _W.hbox(pill, 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_tex: Texture2D = _resist_icon_texture(kl, cb)
	if icon_tex != null:
		var ic := _W.tex_rect(
			row, icon_tex, Vector2(16.0, 16.0), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ResistIcon_" + kl
		)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		var swatch := ColorRect.new()
		swatch.color = hue
		_W.ctl(
			swatch, {"min": Vector2(6.0, 6.0), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
		)
		row.add_child(swatch)
	_lbl(
		row,
		"%s %s" % [str(_RESIST_LABELS.get(kl, FightLog.humanize_id(key))), _fmt_amount(val)],
		12,
		CHIP_TEXT,
		&"",
		"",
		false,
		Control.SIZE_SHRINK_BEGIN,
		Control.SIZE_SHRINK_CENTER
	)
	return pill


static func _resist_hue(kl: String, cb: bool) -> Color:
	if _RESIST_ELEM.has(kl):
		return RosewoodTheme.element_meta(str(_RESIST_ELEM[kl]), cb).color as Color
	if kl == "phys" or kl == "physical":
		return Color("#D6DCE5")
	if kl == "force":
		return Color("#9AD0EC") if cb else Color("#B5F5E0")
	if kl == "soul":
		return Color("#C8B0FF")
	return Color("#E8D9B5")


static func _micro_heading(text: String) -> Label:
	return _lbl(null, text, 11, Illustrated.GILT, &"RowLabel")


static func _micro_heading_sym(text: String, sym_id: String, cb: bool = false) -> Control:
	var bb: String = "[b]%s[/b]" % UiSymbols.stat_bb(sym_id, text, 11, "#" + Illustrated.GILT.to_html(false), cb)
	var r: RichTextLabel = _W.rtxt(null, bb, 11, Illustrated.GILT, false, "", false, text)
	var vsb: VScrollBar = r.get_v_scroll_bar()
	if vsb != null:
		vsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _h_hairline() -> ColorRect:
	var r := ColorRect.new()
	r.color = DIVIDER_SEPIA
	_W.ctl(r, {"min": Vector2(0.0, 1.0), "sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
	return r


static func _v_hairline() -> ColorRect:
	var r := ColorRect.new()
	r.color = DIVIDER_SEPIA
	_W.ctl(r, {"min": Vector2(1.0, 0.0), "sfv": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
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


static func _root_element_label(eid: String, rd: Dictionary, loc_override: Loc = null) -> String:
	var key: String = "ui.fight_card.root_elem." + eid
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null and l.has_key(key):
		return l.t(key)
	var from_card: String = str(rd.get("label", "")).strip_edges()
	if from_card != "":
		return from_card
	if RosewoodTheme.ELEMENT_HUES.has(eid):
		return str((RosewoodTheme.ELEMENT_HUES[eid] as Dictionary).get("label", ""))
	return ""


static func _normalize_pct_spacing(s: String) -> String:
	var out: String = s
	while out.contains("\u00a0%") or out.contains(" %") or out.contains("\u202f%"):
		out = out.replace("\u00a0%", "%").replace(" %", "%").replace("\u202f%", "%")
	return out


static func _fmt_amount(x: float, loc_override: Loc = null) -> String:
	return HudReadouts.stones_text(x, loc_override)
