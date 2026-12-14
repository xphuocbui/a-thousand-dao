class_name ItemCardView
extends RefCounted
## Baldur's Gate 3-inspired structured ARPG item card renderer harmonized with the game's
## Carved Rosewood & Brass / Ink-on-Parchment palette ([Illustrated] + [LinkStyle]).
##
## Shared by both [TooltipLayer] (hover/locked item popups) and [InventoryWindow]
## (the Selected side pane). Consumes the pure read-only Dictionary produced by
## [method ItemCard.build] without touching gameplay state or data files (ADR-0006).

const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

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

const _GRADE_OVERLAY_KEYS := {
	"Phàm phẩm": "grade.pham",
	"Hạ phẩm": "grade.ha",
	"Trung phẩm": "grade.trung",
	"Thượng phẩm": "grade.thuong",
	"Cực phẩm": "grade.cuc",
}
const _TIER_OVERLAY_KEYS := {
	"Pháp khí": "tier.luyen_khi",
	"Pháp bảo": "tier.truc_co",
	"Linh bảo": "tier.ket_dan",
	"Thông thiên linh bảo": "tier.nguyen_anh",
	"Tiên khí phỏng chế": "tier.hoa_than",
}
const _TECH_TIER_OVERLAY_KEYS := {
	"Hoàng giai": "tier.hoang",
	"Huyền giai": "tier.huyen",
	"Địa giai": "tier.dia",
	"Thiên giai": "tier.thien",
}
const _RARITY_WORD_KEYS := {
	"Phàm": "ui.refining.rarity.r1",
	"Hạ": "ui.refining.rarity.r2",
	"Linh": "ui.refining.rarity.r2",
	"Trung": "ui.refining.rarity.r3",
	"Huyền": "ui.refining.rarity.r3",
	"Thượng": "ui.refining.rarity.r4",
	"Địa": "ui.refining.rarity.r4",
	"Cực": "ui.refining.rarity.r5",
	"Thiên": "ui.refining.rarity.r5",
	"Thánh": "ui.refining.rarity.r6",
	"Thần": "ui.refining.rarity.r6",
}
const _KIND_TAB_KEYS := {
	"artifact": "ui.inv.tab_artifact",
	"cong_phap": "ui.inv.tab_cong_phap",
	"diagram_manual": "ui.inv.tab_diagram_manual",
	"artifact_blueprint": "ui.inv.tab_artifact_blueprint",
	"pill": "ui.inv.tab_pill",
	"treasure": "ui.inv.tab_treasure",
	"talisman": "ui.inv.tab_talisman",
	"talisman_pattern": "ui.inv.tab_talisman_pattern",
	"beast_egg": "ui.inv.tab_beast_egg",
	"insect_brood": "ui.inv.tab_insect_brood",
	"herb": "ui.inv.tab_herb",
	"material": "ui.inv.tab_material",
}
const _KIND_VI_TO_KEY := {
	"Pháp bảo": "ui.inv.tab_artifact",
	"Công pháp": "ui.inv.tab_cong_phap",
	"Trận đồ": "ui.inv.tab_diagram_manual",
	"Đồ phổ": "ui.inv.tab_artifact_blueprint",
	"Đan dược": "ui.inv.tab_pill",
	"Bảo vật": "ui.inv.tab_treasure",
	"Phù lục": "ui.inv.tab_talisman",
	"Phù văn": "ui.inv.tab_talisman_pattern",
	"Trứng Linh Thú": "ui.inv.tab_beast_egg",
	"Trùng Noãn": "ui.inv.tab_insect_brood",
	"Linh thảo": "ui.inv.tab_herb",
	"Tài liệu": "ui.inv.tab_material",
}
const _SLOT_EN_TO_KEY := {
	"Weapon": "weapon",
	"Armour": "armour",
	"Ring": "ring",
	"Necklace": "necklace",
	"Extra": "extra",
	"Unslotted": "unslotted",
}


static func _t(key: String, params: Dictionary = {}, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	return l.t(key, params) if l != null else key


static func _tf(key: String, fallback: String, params: Dictionary = {}, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params) if not params.is_empty() else fallback
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


static func _infer_stat_sym(text: String) -> String:
	var t: String = text.strip_edges().to_lower()
	if t == "":
		return ""
	var realm_hit: String = UiSymbols.realm_id_from_text(t)
	if realm_hit != "":
		return realm_hit
	if t.contains("linh thạch") or t.contains("spirit stone"):
		return "linh_thach"
	if t.contains("tu vi") or t.contains("cultivation"):
		return "tu_vi"
	if t.contains("thọ nguyên") or t.contains("lifespan"):
		return "tho_nguyen"
	if t.contains("hỏa") or t.contains("fire"):
		return "elem_hoa"
	if t.contains("băng") or t.contains("ice") or t.contains("cold"):
		return "elem_bang"
	if t.contains("lôi") or t.contains("lightning"):
		return "elem_loi"
	if t.contains("thủy") or t.contains("water"):
		return "elem_thuy"
	if t.contains("mộc") or t.contains("wood"):
		return "elem_moc"
	if t.contains("thổ") or t.contains("earth"):
		return "elem_tho"
	if t.contains("kim") or t.contains("metal"):
		return "elem_kim"
	if t.contains("phong") or t.contains("wind"):
		return "elem_phong"
	if t.contains("quang") or t.contains("light"):
		return "elem_quang"
	if t.contains("ám") or t.contains("dark") or t.contains("shadow"):
		return "elem_am"
	if t.contains("hỗn độn") or t.contains("chaos"):
		return "elem_hon_don"
	if t.contains("huyết") or t.contains("blood"):
		return "elem_huyet"
	if t.contains("hư không") or t.contains("void"):
		return "elem_hu_khong"
	if t.contains("thần thức") or t.contains("divine sense"):
		return "sym_than_thuc"
	if t.contains("hộ thuẫn") or t.contains("ward"):
		return "sym_ward"
	if t.contains("bạo kích") or t.contains("crit"):
		return "sym_crit"
	if t.contains("né tránh") or t.contains("dodge") or t.contains("evade"):
		return "sym_dodge"
	if t.contains("tốc độ") or t.contains("speed") or t.contains("cooldown") or t.contains("cd "):
		return "sym_speed"
	if t.contains("xuyên") or t.contains("penetration") or t.contains("pierc"):
		return "sym_penetration"
	if t.contains("hồi phục") or t.contains("regen") or t.contains("heal"):
		return "sym_regen"
	if t.contains("khí huyết") or t.contains("health") or t.contains("vitality") or t == "hp" or t.contains(" hp"):
		return "sym_hp"
	if t.contains("linh lực") or t == "qi" or t.contains(" qi") or t.contains("qi "):
		return "sym_qi"
	if t.contains("tấn công") or t.contains("attack") or t.contains("damage") or t == "atk" or t.contains("atk"):
		return "sym_atk"
	if t.contains("phòng thủ") or t.contains("defense") or t.contains("armour") or t.contains("block") or t == "def" or t.contains("def"):
		return "sym_def"
	if t.contains("physical") or t.contains("phys"):
		return "dmg_physical"
	if t.contains("force"):
		return "dmg_force"
	if t.contains("soul") or t.contains("thần hồn"):
		return "dmg_soul"
	return ""


static func _decorate_line(
	raw: String, font_size: int, on_paper: bool, cb: bool, wrap_color_hex: String = ""
) -> String:
	var decorated: String = UiSymbols.auto_decorate_line(raw, font_size, on_paper, cb)
	var prefix_img: String = ""
	var body_bb: String = decorated
	if decorated.begins_with("[img "):
		var close_i: int = decorated.find("[/img]")
		if close_i > 0:
			var split_at: int = close_i + 6
			if split_at < decorated.length() and decorated.substr(split_at, 1) == " ":
				split_at += 1
			prefix_img = decorated.substr(0, split_at)
			body_bb = decorated.substr(split_at)
	else:
		var extra_sym: String = _infer_stat_sym(raw)
		if extra_sym != "":
			var img_tag: String = UiSymbols.bb(extra_sym, UiSymbols.icon_px(font_size), cb)
			if img_tag != "":
				prefix_img = img_tag + " "
	if wrap_color_hex != "":
		return "%s[color=%s]%s[/color]" % [prefix_img, wrap_color_hex, body_bb]
	return prefix_img + body_bb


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


static func _localize_grade(raw: String, loc_override: Loc = null) -> String:
	var s: String = raw.strip_edges()
	var gk: String = str(_GRADE_OVERLAY_KEYS.get(s, ""))
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if gk != "" and l != null:
		var resolved: String = l.resolve_optional_data("items_artifacts", gk, "name")
		if resolved != "":
			return resolved
	return raw


static func _localize_tier(raw: String, loc_override: Loc = null) -> String:
	var s: String = raw.strip_edges()
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null:
		var tk: String = str(_TIER_OVERLAY_KEYS.get(s, ""))
		if tk != "":
			var res_art: String = l.resolve_optional_data("items_artifacts", tk, "name")
			if res_art != "":
				return res_art
		var ttk: String = str(_TECH_TIER_OVERLAY_KEYS.get(s, ""))
		if ttk != "":
			var res_cp: String = l.resolve_optional_data("items_cong_phap", ttk, "name")
			if res_cp != "":
				return res_cp
	return raw


static func _localize_rarity_word(raw: String, loc_override: Loc = null) -> String:
	var s: String = raw.strip_edges()
	var rk: String = str(_RARITY_WORD_KEYS.get(s, ""))
	if rk != "":
		var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
		if l != null and l.has_key(rk):
			return l.t(rk)
	return raw


static func _localize_kind_label(kind_slug: String, raw_label: String, loc_override: Loc = null) -> String:
	var key: String = str(_KIND_TAB_KEYS.get(kind_slug, _KIND_VI_TO_KEY.get(raw_label.strip_edges(), "")))
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if key != "" and l != null and l.has_key(key):
		return l.t(key)
	return raw_label


static func _localize_token(raw: String, card: Dictionary, loc_override: Loc = null) -> String:
	var s: String = raw.strip_edges()
	if s == "":
		return raw
	if _GRADE_OVERLAY_KEYS.has(s):
		return _localize_grade(s, loc_override)
	if _TIER_OVERLAY_KEYS.has(s) or _TECH_TIER_OVERLAY_KEYS.has(s):
		return _localize_tier(s, loc_override)
	if _RARITY_WORD_KEYS.has(s):
		return _localize_rarity_word(s, loc_override)
	if _KIND_VI_TO_KEY.has(s):
		return _localize_kind_label(str(card.get("kind", "")), s, loc_override)
	return raw


static func _localize_subtitle(card: Dictionary, loc_override: Loc = null) -> String:
	var hdr: Dictionary = card.get("header", {}) if card.get("header") is Dictionary else {}
	var raw_sub: String = str(hdr.get("subtitle", "")).strip_edges()
	if raw_sub == "":
		return ""
	var kind: String = str(card.get("kind", ""))
	if kind == "artifact":
		var raw_grade: String = str(hdr.get("grade_name", "")).strip_edges()
		var raw_tier: String = str(hdr.get("tier_name", "")).strip_edges()
		var raw_base: String = str(hdr.get("base_name", "")).strip_edges()
		if raw_grade != "" or raw_tier != "":
			var loc_grade: String = _localize_grade(raw_grade, loc_override)
			var loc_tier: String = _localize_tier(raw_tier, loc_override)
			var parts := PackedStringArray()
			if loc_grade != "" and loc_tier != "":
				parts.append("%s %s" % [loc_grade, loc_tier])
			elif loc_grade != "" or loc_tier != "":
				parts.append(loc_grade if loc_grade != "" else loc_tier)
			if raw_base != "":
				parts.append(raw_base)
			if not parts.is_empty():
				return " · ".join(parts)
	var kind_raw: String = str(hdr.get("kind_label", "")).strip_edges()
	var elem_id: String = str(hdr.get("element", "")).strip_edges()
	var elem_name: String = str(hdr.get("element_name", "")).strip_edges()
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var out := PackedStringArray()
	for seg in raw_sub.split(" · "):
		var st: String = seg.strip_edges()
		if st == "":
			continue
		if st == kind_raw and kind != "" and _KIND_TAB_KEYS.has(kind):
			out.append(_localize_kind_label(kind, st, loc_override))
		elif elem_id != "" and st == elem_name and l != null and l.fmt != null:
			var el_disp: String = l.fmt.element_display(elem_id, "tight_hud")
			out.append(el_disp if el_disp != "" else st)
		else:
			out.append(_localize_token(st, card, loc_override))
	return " · ".join(out)


static func _localize_note(raw_note: String, card: Dictionary, loc_override: Loc = null) -> String:
	var s: String = raw_note.strip_edges()
	if s.begins_with("No affixes (") and s.ends_with(")"):
		var inner: String = s.substr(12, s.length() - 13).strip_edges()
		var loc_inner: String = _localize_token(inner, card, loc_override)
		return "No affixes (%s)" % loc_inner
	return raw_note


static func _localize_footer_left(raw_left: String, card: Dictionary, loc_override: Loc = null) -> String:
	if raw_left == "":
		return ""
	var out := PackedStringArray()
	for seg in raw_left.split(" · "):
		var st: String = seg.strip_edges()
		if st == "":
			continue
		var slot_key: String = str(_SLOT_EN_TO_KEY.get(st, ""))
		if slot_key != "":
			out.append(_slot_label(slot_key, loc_override))
		elif _KIND_VI_TO_KEY.has(st):
			out.append(_localize_kind_label(str(card.get("kind", "")), st, loc_override))
		else:
			out.append(st)
	return " · ".join(out)


static func _localize_footer_right(raw_right: String, loc_override: Loc = null) -> String:
	if raw_right == "":
		return ""
	var low: String = raw_right.to_lower()
	var idx: int = low.rfind(" linh thạch")
	if idx > 0:
		var amt: String = raw_right.substr(0, idx).strip_edges()
		var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
		if l != null:
			if l.has_key("ui.map.spirit_stones_linh_thach"):
				return "%s %s" % [amt, l.t("ui.map.spirit_stones_linh_thach")]
			if l.has_key("ui.inv.linh_thach"):
				return l.t("ui.inv.linh_thach", {"p0": amt})
	return raw_right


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
	show_placeholder_if_missing: bool = false,
	colourblind: bool = false,
	loc_override: Loc = null
) -> PanelContainer:
	var hdr: Dictionary = card.get("header", {}) if card.get("header") is Dictionary else {}
	var rarity: int = int(hdr.get("rarity", 1))
	var is_unique: bool = bool(hdr.get("unique", false))
	var st: Dictionary = LinkStyle.style_of("item", str(rarity), "wood")
	var rarity_col: Color = st.colour if st.colour is Color else Illustrated.BRASS
	var title_col: Color = st.colour if st.colour is Color else Illustrated.BONE
	var is_mythic: bool = is_unique or rarity >= 5
	var double_trim: bool = is_mythic or rarity >= 4
	var washed_bg: Color = HEADER_BG.lerp(rarity_col, 0.13)
	var outer := _UI.panel(null, null, "ItemCardHeader", true)
	outer.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		outer.custom_minimum_size = Vector2(width, 0.0)
		outer.size = Vector2(width, 0.0)
	var pad_x: float = 7.0 if compact else 10.0
	var pad_y: float = 6.0 if compact else 8.0
	var content_parent: PanelContainer = outer
	if double_trim:
		var outer_col: Color = rarity_col.lerp(Illustrated.BRASS, 0.35 if is_mythic else 0.28)
		var outer_bw: int = 3 if is_mythic else 2
		var outer_sb := _UI.sb(washed_bg, outer_col, outer_bw, 3, 2.0)
		outer.add_theme_stylebox_override(&"panel", outer_sb)
		var inner := _UI.panel(outer, null, "ItemCardHeaderInner", true)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var inner_sb := _UI.sb(
			washed_bg, Color(Illustrated.BRASS, 0.78 if is_mythic else 0.58), 1, 2, pad_x - 1.0, pad_y - 1.0
		)
		inner.add_theme_stylebox_override(&"panel", inner_sb)
		content_parent = inner
	else:
		var sb := _UI.sb(washed_bg, rarity_col, 2, 3, pad_x, pad_y)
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
	var chrome_x: float = (
		pad_x * 2.0 + (10.0 if double_trim else 4.0) + (right_w + float(gap) if has_right_col else 0.0)
	)
	var text_w: float = maxf(100.0, width - chrome_x) if width > 0.0 else 0.0
	var hrow := _UI.hbox(content_parent, gap, "", true)
	hrow.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Left column: Item Name (+ Rarity Star for Thượng/Cực/Thánh) -> Subtitle -> Status Flag Pills -> BG3 Hero Stat Callout
	var col := _UI.vbox(hrow, 2 if compact else 3, "", true)
	col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star_tex: Texture2D = UiSymbols.tex("sym_rarity_star", colourblind) if double_trim else null
	var title := _UI.wlbl(
		null, str(hdr.get("name", "")), 15 if compact else 16, title_col, &"RowLabel", "TooltipTitle", true
	)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if star_tex != null:
		var star_px: float = 14.0 if compact else 16.0
		var title_row := _UI.hbox(col, 4, "ItemCardTitleRow", true)
		title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if text_w > 0.0:
			title_row.custom_minimum_size = Vector2(text_w, 0.0)
			title_row.size.x = text_w
		var star_ic := _UI.tex_rect(
			title_row, star_tex, Vector2(star_px, star_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ItemRarityStar"
		)
		star_ic.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		star_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		star_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var title_inner_w: float = maxf(60.0, text_w - star_px - 4.0) if text_w > 0.0 else 0.0
		if title_inner_w > 0.0:
			title.custom_minimum_size = Vector2(title_inner_w, 0.0)
			title.size.x = title_inner_w
		title_row.add_child(title)
	else:
		if text_w > 0.0:
			title.custom_minimum_size = Vector2(text_w, 0.0)
			title.size.x = text_w
		col.add_child(title)
	var subtitle_text: String = _localize_subtitle(card, loc_override)
	if subtitle_text != "":
		var sub := _UI.wlbl(null, subtitle_text, 11 if compact else 12, SUBTITLE_BONE, &"", "ItemCardSubtitle", true)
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
		flags.push_front(
			{
				"label":
				(
					_t("ui.item_card.natal_paused", {}, loc_override)
					if hdr_natal_paused
					else _t("ui.item_card.natal_active", {}, loc_override)
				),
				"tone": "natal_paused" if hdr_natal_paused else "natal_active"
			}
		)
	if not flags.is_empty():
		var flow := _UI.hflow(null, 4, 3, "ItemCardFlags")
		_UI.ctl(flow, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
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
		_UI.rule(col, Color(rarity_col, 0.38), 2.0, "HeroStatsRule")
		var hbox := _UI.vbox(null, 1 if compact else 2, "ItemCardHeroStats", true)
		hbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if text_w > 0.0:
			hbox.custom_minimum_size = Vector2(text_w, 0.0)
			hbox.size.x = text_w
		if is_jewellery_focus:
			var jf := _make_label(
				_t("ui.item_card.jewellery_modifier_focus", {}, loc_override),
				HERO_DETAIL_BONE,
				11 if compact else 12,
				text_w,
				false
			)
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
				var hs_sym: String = _infer_stat_sym(hlbl + " " + hdet)
				var hs_icon: String = (
					(UiSymbols.bb(hs_sym, UiSymbols.icon_px(vfs), colourblind) + " ") if hs_sym != "" else ""
				)
				var bb: String = (
					"%s[b][color=%s][font_size=%d]%s[/font_size][/color][/b]"
					% [hs_icon, val_hex, vfs, _esc(hval)]
				)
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
		var right_col := _UI.vbox(hrow, 4, "ItemCardHeaderRight")
		_UI.ctl(
			right_col,
			{"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_BEGIN, "mf": Control.MOUSE_FILTER_IGNORE}
		)
		if lock_pill != null:
			_UI.ctl(lock_pill, {"sfh": Control.SIZE_SHRINK_END, "sfv": Control.SIZE_SHRINK_BEGIN})
			right_col.add_child(lock_pill)
		if resolved_tex != null:
			var frame := _UI.panel(null, Illustrated.box(ICON_BG, rarity_col, 2, 2.0, 3), "ItemCardIconFrame")
			_UI.ctl(
				frame,
				{
					"min": Vector2(icon_px, icon_px),
					"sfh": Control.SIZE_SHRINK_END,
					"sfv": Control.SIZE_SHRINK_BEGIN,
					"mf": Control.MOUSE_FILTER_IGNORE
				}
			)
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
static func build_footer(
	card: Dictionary,
	width: float,
	compact: bool = false,
	colourblind: bool = false,
	loc_override: Loc = null
) -> Control:
	var ftr: Dictionary = card.get("footer", {}) if card.get("footer") is Dictionary else {}
	var left_txt: String = _localize_footer_left(str(ftr.get("left", "")).strip_edges(), card, loc_override)
	var right_txt: String = _localize_footer_right(str(ftr.get("right", "")).strip_edges(), loc_override)
	if left_txt == "" and right_txt == "":
		return null
	var outer := _UI.panel(null, null, "ItemCardFooter", true)
	outer.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		outer.custom_minimum_size = Vector2(width, 0.0)
		outer.size = Vector2(width, 0.0)
	var sb := _UI.sb(FOOTER_BG, Illustrated.BRASS_DIM, 0, 0, 7.0 if compact else 9.0, 4.0 if compact else 5.0)
	sb.border_width_top = 1
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.corner_radius_bottom_left = 2
	sb.corner_radius_bottom_right = 2
	outer.add_theme_stylebox_override(&"panel", sb)
	var row := _UI.hbox(outer, 8, "", true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.ctl(
		_UI.wlbl(row, left_txt, 11 if compact else 12, SEPIA_MUTED, &"", "ItemCardFooterLeft", true),
		{"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	if right_txt != "":
		var rfs: int = 12 if compact else 13
		var right_bb: String = _decorate_line(right_txt, rfs, true, colourblind)
		var right_r: RichTextLabel = _UI.rtxt(
			row, "[b]%s[/b]" % right_bb, rfs, Illustrated.GILT, false, "ItemCardFooterRight", false, right_txt
		)
		right_r.size_flags_horizontal = Control.SIZE_SHRINK_END
		right_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var rvsb: VScrollBar = right_r.get_v_scroll_bar()
		if rvsb != null:
			rvsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return outer


## Builds a standalone comparison strip for [param compare] (from [code]card.compare[/code]).
## Used directly by [InventoryWindow] above action buttons and by [method populate_body].
static func build_compare(
	compare: Dictionary, width: float, compact: bool = false, colourblind: bool = false, loc_override: Loc = null
) -> VBoxContainer:
	var sec := _UI.vbox(null, 2 if compact else 3, "CompareSection", true)
	sec.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sec.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		sec.custom_minimum_size = Vector2(width, 0.0)
		sec.size.x = width
	var slot_raw: String = str(compare.get("against_slot", ""))
	var slot_lbl: String = _slot_label(slot_raw, loc_override) if slot_raw != "" else ""
	var against_name: String = str(compare.get("against_name", ""))
	var head_txt: String = (
		_t("ui.item_card.vs_equipped_slot", {"slot": slot_lbl, "name": against_name}, loc_override)
		if slot_lbl != ""
		else _t("ui.item_card.vs_equipped", {"name": against_name}, loc_override)
	)
	var hl := _make_label(head_txt, SEPIA_MUTED, 11 if compact else 12, width, false)
	hl.name = "CompareHeader"
	sec.add_child(hl)
	var good_col: Color = RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else JADE_GOOD
	var bad_col: Color = RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else CINNABAR_BAD
	var has_impact: bool = (
		bool(compare.get("has_build_context", false))
		or compare.has("matched_art_count")
		or compare.has("delta_power")
	)
	var rendered_delta_badge: bool = false
	if has_impact:
		var impact_flow := _UI.hflow(null, 6, 3, "CompareBuildImpactRow")
		_UI.ctl(impact_flow, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
		if width > 0.0:
			impact_flow.custom_minimum_size = Vector2(width, 0.0)
			impact_flow.size.x = width
		if compare.has("matched_art_count"):
			var mac: int = int(compare.get("matched_art_count", 0))
			var eq_mac: int = int(compare.get("equipped_matched_art_count", mac))
			var raw_m: int = int(compare.get("raw_modifiers_mine", 0))
			var art_txt: String = (
				_tf("ui.item_card.matched_arts_zero", "0 active arts matched", {}, loc_override)
				if mac <= 0
				else (
					_tf("ui.item_card.matched_arts_one", "Matches 1 active art", {}, loc_override)
					if mac == 1
					else _tf("ui.item_card.matched_arts_many", "Matches {count} active arts", {"count": mac}, loc_override)
				)
			)
			if compare.has("equipped_matched_art_count") and eq_mac != mac:
				art_txt += " " + _tf("ui.item_card.matched_arts_vs", "(vs {eq})", {"eq": eq_mac}, loc_override)
			var art_bg: Color = Color("#173623") if mac > 0 else (Color("#3D1619") if raw_m > 0 else Color("#2B1E15"))
			var art_bd: Color = Color("#55C280") if mac > 0 else (Color("#E06668") if raw_m > 0 else Illustrated.BRASS_DIM)
			var art_fg: Color = Color("#DCFAEA") if mac > 0 else (Color("#FFE5E5") if raw_m > 0 else Illustrated.BONE)
			if colourblind:
				if mac > 0:
					art_bg = Color("#122B42")
					art_bd = Color("#5AB4E8")
					art_fg = Color("#E2F4FF")
				elif raw_m > 0:
					art_bg = Color("#42200C")
					art_bd = Color("#F08A38")
					art_fg = Color("#FFEAD6")
			var art_pill: PanelContainer = _UI.icon_pill(
				impact_flow,
				"sym_check_ok" if mac > 0 else "status_warn",
				art_txt,
				art_bg,
				art_bd,
				art_fg,
				11,
				14,
				"CompareMatchedArtsBadge"
			)
			art_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if compare.has("delta_power"):
			var dp: float = float(compare.get("delta_power", 0.0))
			var bp: float = float(compare.get("before_power", 0.0))
			var ap: float = float(compare.get("after_power", 0.0))
			var dp_sign: String = (
				("+%s" % _fmt_num(dp))
				if dp > 1e-4
				else (("-%s" % _fmt_num(absf(dp))) if dp < -1e-4 else "±0")
			)
			var dp_lbl: String = _tf("ui.item_card.delta_power_label", "Δ Chiến lực", {}, loc_override)
			var dp_txt: String = "%s %s" % [dp_lbl, dp_sign]
			if bp > 1e-4 or ap > 1e-4:
				dp_txt += " (%s → %s)" % [_fmt_num(bp), _fmt_num(ap)]
			var dp_bg: Color = Color("#173623") if dp > 1e-4 else (Color("#3D1619") if dp < -1e-4 else Color("#2B1E15"))
			var dp_bd: Color = Color("#55C280") if dp > 1e-4 else (Color("#E06668") if dp < -1e-4 else Illustrated.BRASS_DIM)
			var dp_fg: Color = Color("#DCFAEA") if dp > 1e-4 else (Color("#FFE5E5") if dp < -1e-4 else Illustrated.BONE)
			if colourblind:
				if dp > 1e-4:
					dp_bg = Color("#122B42")
					dp_bd = Color("#5AB4E8")
					dp_fg = Color("#E2F4FF")
				elif dp < -1e-4:
					dp_bg = Color("#42200C")
					dp_bd = Color("#F08A38")
					dp_fg = Color("#FFEAD6")
			var dp_pill: PanelContainer = _UI.icon_pill(
				impact_flow,
				"rating",
				dp_txt,
				dp_bg,
				dp_bd,
				dp_fg,
				11,
				14,
				"CompareDeltaPowerBadge"
			)
			dp_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rendered_delta_badge = true
		if impact_flow.get_child_count() > 0:
			sec.add_child(impact_flow)
		else:
			impact_flow.free()
	var flow := _UI.hflow(null, 10 if compact else 12, 2, "CompareRows")
	_UI.ctl(flow, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
	if width > 0.0:
		flow.custom_minimum_size = Vector2(width, 0.0)
		flow.size.x = width
	sec.add_child(flow)
	var fs: int = 12 if compact else 13
	for raw_r in Array(compare.get("rows", [])):
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var r_lbl: String = str(r.get("label", ""))
		if rendered_delta_badge and (r_lbl == "Δ Power" or r_lbl == "Delta Power"):
			continue
		if r_lbl == "Δ Power" or r_lbl == "Delta Power":
			r_lbl = _tf("ui.item_card.delta_power_label", "Δ Chiến lực", {}, loc_override)
		elif r_lbl == "Matching mods":
			r_lbl = _tf("ui.item_card.matching_mods_label", "Matching mods", {}, loc_override)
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
		var plain_cmp: String = "%s %s %s" % [r_lbl, mine_s, suffix]
		var cmp_sym: String = _infer_stat_sym(r_lbl)
		var cmp_icon: String = (
			(UiSymbols.bb(cmp_sym, UiSymbols.icon_px(fs), colourblind) + " ") if cmp_sym != "" else ""
		)
		var cmp_body: String = _esc(plain_cmp)
		if bold:
			cmp_body = "[b]%s[/b]" % cmp_body
		var cmp_r: RichTextLabel = _UI.rtxt(
			flow, "%s%s" % [cmp_icon, cmp_body], fs, col, false, "", false, plain_cmp
		)
		var cvsb: VScrollBar = cmp_r.get_v_scroll_bar()
		if cvsb != null:
			cvsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return sec


## Resolves localized set story provenance for [param card] from [code]items_sets[/code]
## (using either [code]card.set.id[/code] or the named item's [code]set_id[/code] overlay).
static func resolve_card_set_story(card: Dictionary, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var set_info: Dictionary = card.get("set", {}) if card.get("set") is Dictionary else {}
	var set_id: String = str(set_info.get("id", "")).strip_edges()
	var hdr: Dictionary = card.get("header", {}) if card.get("header") is Dictionary else {}
	if set_id == "" and l != null:
		var nid: String = str(hdr.get("named", hdr.get("blueprint_id", ""))).strip_edges()
		if nid != "":
			set_id = l.resolve_optional_data("items_named", nid, "set_id")
	if set_id != "" and l != null:
		var loc_story: String = l.resolve_optional_data("items_sets", set_id, "story")
		if loc_story != "":
			return loc_story
	return str(set_info.get("story", "")).strip_edges()


## Resolves compact localized provenance stamp (`Origin · Holder / Set`) for [param card]
## when [code]legendary_key[/code], [code]set_id[/code], or named/manual provenance is present.
static func resolve_card_provenance(card: Dictionary, loc_override: Loc = null) -> String:
	var explicit_prov: String = str(card.get("provenance", "")).strip_edges()
	if explicit_prov != "":
		return explicit_prov
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var hdr: Dictionary = card.get("header", {}) if card.get("header") is Dictionary else {}
	if l != null:
		var named_id: String = str(hdr.get("named", "")).strip_edges()
		if named_id != "":
			var np: String = l.resolve_optional_data("items_named", named_id, "provenance")
			if np != "":
				return np
		var bp_id: String = str(hdr.get("blueprint_id", "")).strip_edges()
		if bp_id != "":
			var bp: String = l.resolve_optional_data("items_named", bp_id, "provenance")
			if bp != "":
				return bp
		var tech_id: String = str(hdr.get("tech_id", "")).strip_edges()
		if tech_id != "":
			var tp: String = l.resolve_optional_data("items_cong_phap", tech_id, "provenance")
			if tp != "":
				return tp
	var set_info: Dictionary = card.get("set", {}) if card.get("set") is Dictionary else {}
	if not set_info.is_empty():
		var sid: String = str(set_info.get("id", "")).strip_edges()
		if sid != "" and l != null:
			var sn: String = l.resolve_optional_data("items_sets", sid, "name")
			if sn != "":
				return sn
		return str(set_info.get("name", "")).strip_edges()
	return ""


## Resolves localized provenance lore for [param card] from the lazy Tier-2 L10n overlays
## ([code]items_named[/code], [code]items_sets[/code], [code]items_cong_phap[/code],
## [code]items_herbs[/code], [code]items_materials[/code], [code]items_recipes[/code], or
## [code]items_treasures[/code]). Automatically inherits [code]items_sets.story[/code] onto
## set pieces when no item-specific lore is present. Returns [code]""[/code] cleanly for
## procedural items or records without provenance lore.
static func resolve_card_lore(card: Dictionary, loc_override: Loc = null) -> String:
	var explicit_lore: String = str(card.get("lore", "")).strip_edges()
	if explicit_lore != "":
		return explicit_lore
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l == null:
		return resolve_card_set_story(card, null)
	var hdr: Dictionary = card.get("header", {}) if card.get("header") is Dictionary else {}
	var named_id: String = str(hdr.get("named", "")).strip_edges()
	if named_id != "":
		var nl: String = l.resolve_optional_data("items_named", named_id, "lore")
		if nl != "":
			return nl
		return resolve_card_set_story(card, l)
	var bp_id: String = str(hdr.get("blueprint_id", "")).strip_edges()
	if bp_id != "":
		var bl: String = l.resolve_optional_data("items_named", bp_id, "lore")
		if bl != "":
			return bl
		return resolve_card_set_story(card, l)
	var tech_id: String = str(hdr.get("tech_id", "")).strip_edges()
	if tech_id != "":
		return l.resolve_optional_data("items_cong_phap", tech_id, "lore")
	var tpl_id: String = str(hdr.get("template", "")).strip_edges()
	if tpl_id != "":
		match str(card.get("kind", "")):
			"herb":
				return l.resolve_optional_data("items_herbs", tpl_id, "lore")
			"material":
				return l.resolve_optional_data("items_materials", tpl_id, "lore")
			"pill":
				return l.resolve_optional_data("items_recipes", tpl_id, "lore")
			"treasure":
				return l.resolve_optional_data("items_treasures", tpl_id, "lore")
	return resolve_card_set_story(card, l)


## Resolves localized provenance lore for a raw item/offer view Dictionary (e.g., Market, Auction,
## or Barter rows that may carry an embedded [code]card[/code] or nested [code]item[/code] record).
static func resolve_item_lore(it: Dictionary, loc_override: Loc = null) -> String:
	var card_v: Variant = it.get("card", null)
	if card_v is Dictionary and not (card_v as Dictionary).is_empty():
		var from_card: String = resolve_card_lore(card_v as Dictionary, loc_override)
		if from_card != "":
			return from_card
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l == null:
		return ""
	var inner: Dictionary = it.get("item", {}) if it.get("item") is Dictionary else {}
	var named_id: String = str(it.get("named", inner.get("named", ""))).strip_edges()
	if named_id != "":
		var nl: String = l.resolve_optional_data("items_named", named_id, "lore")
		if nl != "":
			return nl
		var sid: String = l.resolve_optional_data("items_named", named_id, "set_id")
		if sid != "":
			return l.resolve_optional_data("items_sets", sid, "story")
		return ""
	var kind: String = str(it.get("kind", inner.get("kind", "")))
	if kind == "cong_phap":
		var tid: String = str(it.get("tech_id", inner.get("tech_id", ""))).strip_edges()
		if tid != "":
			return l.resolve_optional_data("items_cong_phap", tid, "lore")
	elif kind == "artifact_blueprint":
		var bp_id: String = str(it.get("template", inner.get("template", ""))).strip_edges()
		if bp_id != "":
			var bl: String = l.resolve_optional_data("items_named", bp_id, "lore")
			if bl != "":
				return bl
			var bsid: String = l.resolve_optional_data("items_named", bp_id, "set_id")
			if bsid != "":
				return l.resolve_optional_data("items_sets", bsid, "story")
	elif kind in ["herb", "material", "pill", "treasure"]:
		var tpl_id: String = str(it.get("template", inner.get("template", ""))).strip_edges()
		if tpl_id != "":
			var dom: String = (
				"items_herbs"
				if kind == "herb"
				else (
					"items_materials"
					if kind == "material"
					else ("items_recipes" if kind == "pill" else "items_treasures")
				)
			)
			return l.resolve_optional_data(dom, tpl_id, "lore")
	return ""


## Populates [param body_box] with the segmented PoE2-style card sections separated by
## crisp 2 px antique-brass dividers: Comparison (unless [param include_compare] is false),
## Properties, Modifiers/Affixes, Granted Arts/Wards/Reserve Arts, Unique Effects,
## Item Set checklist & bonuses, Notes, and Provenance Lore.
static func populate_body(
	body_box: VBoxContainer,
	card: Dictionary,
	width: float,
	compact: bool = false,
	include_compare: bool = true,
	colourblind: bool = false,
	loc_override: Loc = null
) -> void:
	var sections: int = 0

	# 1. Comparison block
	var cmp: Dictionary = card.get("compare", {}) if card.get("compare") is Dictionary else {}
	if include_compare and not cmp.is_empty():
		body_box.add_child(build_compare(cmp, width, compact, colourblind, loc_override))
		sections += 1
	elif card.has("matched_art_count") or card.has("delta_power"):
		var synthetic_cmp: Dictionary = {
			"against_name": "",
			"against_slot": "",
			"has_build_context": true,
			"rows": [],
		}
		for bk in ["matched_art_count", "equipped_matched_art_count", "raw_modifiers_mine", "before_power", "after_power", "delta_power"]:
			if card.has(bk):
				synthetic_cmp[bk] = card[bk]
		var impact_sec: VBoxContainer = build_compare(synthetic_cmp, width, compact, colourblind, loc_override)
		var hdr_n: Control = impact_sec.find_child("CompareHeader", false, false) as Control
		if hdr_n != null:
			hdr_n.visible = false
		body_box.add_child(impact_sec)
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
		var psec := _UI.vbox(null, 2, "PropertiesSection", true)
		psec.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		psec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			psec.custom_minimum_size = Vector2(width, 0.0)
			psec.size.x = width
		var pfs: int = 12 if compact else 13
		for pd in visible_props:
			var plbl: String = str((pd as Dictionary).get("label", ""))
			var pval: String = _localize_token(str((pd as Dictionary).get("value", "")), card, loc_override)
			var pdet: String = str((pd as Dictionary).get("detail", ""))
			var ptone: String = str((pd as Dictionary).get("tone", ""))
			var det_hex: String = (
				UiSymbols.good_hex(true, colourblind)
				if ptone == "good"
				else (
					UiSymbols.bad_hex(true, colourblind)
					if ptone == "bad"
					else ("#1B4B7B" if ptone == "nurture" else "#6B5237")
				)
			)
			var p_sym: String = _infer_stat_sym(plbl + " " + pval)
			var p_icon: String = (
				(UiSymbols.bb(p_sym, UiSymbols.icon_px(pfs), colourblind) + " ") if p_sym != "" else ""
			)
			var bb: String = (
				"%s[color=#5B432A]%s:[/color] [b][color=#2B2118]%s[/color][/b]"
				% [p_icon, _esc(plbl), _esc(pval)]
			)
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
		var msec := _UI.vbox(null, 2, "ModifiersSection", true)
		msec.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		msec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			msec.custom_minimum_size = Vector2(width, 0.0)
			msec.size.x = width
		var all_affix: bool = true
		for raw_m in mods:
			if raw_m is Dictionary and str((raw_m as Dictionary).get("source", "")) != "affix":
				all_affix = false
				break
		msec.add_child(
			_make_heading(
				_t("ui.item_card.affixes" if all_affix else "ui.item_card.modifiers", {}, loc_override),
				SEPIA_MUTED,
				width
			)
		)
		var mfs: int = 12 if compact else 13
		var rfs: int = 11 if compact else 12
		for raw_m in mods:
			if not (raw_m is Dictionary):
				continue
			var md: Dictionary = raw_m as Dictionary
			var mtxt: String = str(md.get("text", ""))
			var rtxt: String = str(md.get("range_text", ""))
			var bb: String = _decorate_line(mtxt, mfs, true, colourblind, "#1B3F7B")
			if rtxt != "":
				bb += "  [color=#6B5237][font_size=%d]%s[/font_size][/color]" % [rfs, _esc(rtxt)]
			var rl: RichTextLabel = _make_rich_line(bb, mfs, width, MOD_COBALT)
			rl.name = "ModifierLine"
			msec.add_child(rl)
		body_box.add_child(msec)
		sections += 1

	# 4. Granted Combat Arts / Wards / Reserve Arts block
	var granted: Array = Array(card.get("granted", []))
	if not granted.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		var gsec := _UI.vbox(null, 4 if compact else 5, "GrantedSection", true)
		gsec.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		gsec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			gsec.custom_minimum_size = Vector2(width, 0.0)
			gsec.size.x = width
		gsec.add_child(_make_heading(_t("ui.item_card.grants", {}, loc_override), SEPIA_MUTED, width))
		var card_inner_w: float = maxf(0.0, width - 14.0) if width > 0.0 else 0.0
		for raw_g in granted:
			if raw_g is Dictionary:
				gsec.add_child(
					_make_granted_card(raw_g as Dictionary, card_inner_w, compact, loc_override, colourblind)
				)
		body_box.add_child(gsec)
		sections += 1

	# 5. Unique / Named Effects block
	var effects: Array = Array(card.get("effects", []))
	if not effects.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		var esec := _UI.vbox(null, 4 if compact else 5, "EffectsSection", true)
		esec.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		esec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			esec.custom_minimum_size = Vector2(width, 0.0)
			esec.size.x = width
		esec.add_child(_make_heading(_t("ui.item_card.unique_effects", {}, loc_override), EFFECT_TITLE, width))
		var not_run_lookup: Dictionary = {}
		var not_run_list: Array = Array(card.get("not_run_effects", []))
		var has_not_run_flag: bool = bool(card.get("has_not_run_effects", not not_run_list.is_empty()))
		for raw_nr in not_run_list:
			var nr_s: String = str(raw_nr).strip_edges()
			if nr_s != "":
				not_run_lookup[nr_s] = true
				var nr_base: String = nr_s.split(" (")[0].strip_edges()
				if nr_base != "":
					not_run_lookup[nr_base] = true
		var e_inner_w: float = maxf(0.0, width - 14.0) if width > 0.0 else 0.0
		for raw_e in effects:
			if raw_e is Dictionary:
				var ed: Dictionary = raw_e as Dictionary
				var ename_s: String = str(ed.get("name", "")).strip_edges()
				var ebase_s: String = ename_s.split(" (")[0].strip_edges()
				var is_not_run: bool = (
					bool(ed.get("not_run", false))
					or not_run_lookup.has(ename_s)
					or (ebase_s != "" and not_run_lookup.has(ebase_s))
					or (has_not_run_flag and not_run_lookup.is_empty())
				)
				esec.add_child(_make_effect_card(ed, e_inner_w, compact, loc_override, is_not_run))
		body_box.add_child(esec)
		sections += 1

	# 6. Item Set block
	var set_info: Dictionary = card.get("set", {}) if card.get("set") is Dictionary else {}
	if not set_info.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		body_box.add_child(_make_set_section(set_info, width, compact, loc_override, colourblind))
		sections += 1

	# 7. Notes block
	var notes: Array = Array(card.get("notes", []))
	if not notes.is_empty():
		if sections > 0:
			body_box.add_child(_make_divider())
		var nsec := _UI.vbox(null, 2, "NotesSection", true)
		nsec.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		nsec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			nsec.custom_minimum_size = Vector2(width, 0.0)
			nsec.size.x = width
		var nfs: int = 11 if compact else 12
		for n in notes:
			var ns: String = _localize_note(str(n), card, loc_override)
			if ns != "":
				nsec.add_child(_make_rich_line(_decorate_line(ns, nfs, true, colourblind), nfs, width, SEPIA_MUTED))
		if nsec.get_child_count() > 0:
			body_box.add_child(nsec)
			sections += 1

	# 8. Provenance Stamp & Lore block (compact provenance line + italic sepia-ink flavor)
	var prov_txt: String = resolve_card_provenance(card, loc_override)
	var lore_txt: String = resolve_card_lore(card, loc_override)
	var set_story_rendered: String = ""
	if not set_info.is_empty():
		set_story_rendered = resolve_card_set_story(card, loc_override)
	var show_lore: bool = lore_txt != "" and lore_txt != set_story_rendered
	if prov_txt != "" or show_lore:
		if sections > 0:
			body_box.add_child(_make_divider())
		var lsec := _UI.vbox(null, 2, "LoreSection", true)
		lsec.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		lsec.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if width > 0.0:
			lsec.custom_minimum_size = Vector2(width, 0.0)
			lsec.size.x = width
		if prov_txt != "":
			var prov_lbl := _make_label(prov_txt, Illustrated.GILT, 11 if compact else 12, width, true)
			prov_lbl.name = "ItemCardProvenance"
			lsec.add_child(prov_lbl)
		if show_lore:
			var lfs: int = 12 if compact else 13
			var lore_rtl: RichTextLabel = _make_rich_line(
				"[i][color=%s]%s[/color][/i]" % [_hex(SEPIA_MUTED), _esc(lore_txt)], lfs, width, SEPIA_MUTED
			)
			lore_rtl.name = "ItemCardLore"
			lsec.add_child(lore_rtl)
		body_box.add_child(lsec)
		sections += 1


# --- Internal builders -------------------------------------------------------------------------


static func _make_divider() -> ColorRect:
	var div := _UI.rule(null, Color(Illustrated.BRASS_DIM, 0.62), 2.0, "SectionDivider")
	return div


static func _make_heading(text: String, col: Color, width: float) -> Label:
	var h := _make_label(text, col, 11, width, true)
	h.name = "SectionHeading"
	return h


static func _make_label(text: String, col: Color, font_size: int, width: float, bold: bool) -> Label:
	var l := _UI.lbl(null, text)
	if bold:
		l.theme_type_variation = &"RowLabel"
	_UI.ctl(l, {"fs": font_size, "fc": col})
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(
		l, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_BEGIN, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	if width > 0.0:
		l.custom_minimum_size = Vector2(width, 0.0)
		l.size = Vector2(width, 0.0)
	return l


static func _make_rich_line(
	bbcode: String, font_size: int, width: float, default_col: Color = Illustrated.INK
) -> RichTextLabel:
	var rtl: RichTextLabel = _UI.rtxt(null, bbcode, font_size, default_col, true, "", true)
	rtl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var vsb: VScrollBar = rtl.get_v_scroll_bar()
	if vsb != null:
		vsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if width > 0.0:
		rtl.custom_minimum_size = Vector2(width, 0.0)
		rtl.size = Vector2(width, 0.0)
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
			bg = Color(0.043, 0.051, 0.063, 0.92)  # #0B0D10 Art Bible §7.6 (>14:1 contrast)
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
	var row := _UI.hbox(null, 4 if compact else 6, "PhuBaoPipsRow")
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap: int = maxi(1, max_charges)
	var cur: int = clampi(charges, 0, cap)
	var pips_parts: PackedStringArray = PackedStringArray()
	for i in cap:
		pips_parts.append("●" if i < cur else "○")
	var pips_lbl := _UI.lbl(
		row,
		" ".join(pips_parts),
		14 if compact else 16,
		Illustrated.GILT if cur > 0 else CINNABAR_BAD,
		false,
		&"",
		"PhuBaoPipsGlyphs"
	)
	pips_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var num_lbl := _UI.lbl(
		row,
		"%d/%d" % [cur, cap],
		13 if compact else 15,
		Illustrated.INK if cur > 0 else CINNABAR_BAD,
		false,
		&"RowLabel",
		"PhuBaoPipsCount"
	)
	num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	var plate := _UI.panel(null, null, "NatalBadgePlate")
	_UI.ctl(
		plate,
		{
			"mf": Control.MOUSE_FILTER_IGNORE,
			"sfv": Control.SIZE_SHRINK_BEGIN,
			"sfh": Control.SIZE_SHRINK_BEGIN,
			"a11y":
			(
				_t("ui.item_card.natal_a11y_paused", {}, loc_override)
				if paused
				else _t("ui.item_card.natal_a11y_active", {}, loc_override)
			)
		}
	)
	plate.set_meta(&"natal_paused", paused)
	var sb := _UI.sb(Color(0.043, 0.051, 0.063, 0.85), Color("#1E2227"), 1, 2, 3.0, 1.0)
	plate.add_theme_stylebox_override(&"panel", sb)
	var lbl := _UI.lbl(plate, "BM·P" if paused else "BM", 11, Color("#F4F1E8"), false, &"", "NatalBadgeLabel")
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return plate


static func _make_pill(text: String, bg: Color, border: Color, fg: Color, font_size: int) -> PanelContainer:
	return _UI.pill(text, bg, border, fg, font_size, 5.0, 1.0)


static func _make_granted_card(
	g: Dictionary, inner_w: float, compact: bool, loc_override: Loc = null, colourblind: bool = false
) -> PanelContainer:
	var gid: String = str(g.get("id", "")).strip_edges()
	var gkind: String = str(g.get("kind", "art"))
	var card := _UI.panel(
		null,
		Illustrated.recess(GRANT_BG, Color(Illustrated.SEPIA, 0.55), 1, 5.0 if compact else 6.0, 2),
		"ItemCardGrant_%s" % (gid if gid != "" else gkind),
		true
	)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if inner_w > 0.0:
		var card_w: float = inner_w + (12.0 if compact else 14.0)
		card.custom_minimum_size = Vector2(card_w, 0.0)
		card.size = Vector2(card_w, 0.0)
	var g_icon_path: String = str(g.get("icon", ""))
	var g_tex: Texture2D = Illustrated.tex(g_icon_path) if g_icon_path != "" else null
	var text_w: float = inner_w
	var col := _UI.vbox(null, 2 if compact else 3, "", true)
	col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if g_tex != null:
		var hrow := _UI.hbox(card, 6, "", true)
		hrow.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		hrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if inner_w > 0.0:
			hrow.size = Vector2(inner_w, 0.0)
		var ifr := _UI.panel(hrow, Illustrated.box(ICON_BG, Illustrated.BRASS_DIM, 1, 1.0, 2), "GrantIconFrame")
		_UI.ctl(
			ifr,
			{
				"min": Vector2(28.0, 28.0),
				"sfh": Control.SIZE_SHRINK_BEGIN,
				"sfv": Control.SIZE_SHRINK_BEGIN,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
		var ic := TextureRect.new()
		ic.name = "GrantArtIcon"
		ic.texture = g_tex
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ifr.add_child(ic)
		hrow.add_child(col)
		if inner_w > 0.0:
			text_w = maxf(80.0, inner_w - 34.0)
	else:
		card.add_child(col)
	if text_w > 0.0:
		col.custom_minimum_size = Vector2(text_w, 0.0)
		col.size = Vector2(text_w, 0.0)
	var top := _UI.hflow(null, 6, 2)
	_UI.ctl(top, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
	if text_w > 0.0:
		top.custom_minimum_size = Vector2(text_w, 0.0)
		top.size.x = text_w
	col.add_child(top)
	var is_common: bool = bool(g.get("common", false))
	var badge_txt: String = (
		_t("ui.item_card.badge.common_art", {}, loc_override)
		if is_common
		else _t("ui.item_card.badge.art", {}, loc_override)
	)
	var b_bg := Color("#3B2F23") if is_common else Color("#2C1B12")
	var b_edge := Illustrated.BRASS_DIM if is_common else Illustrated.BRASS
	var b_fg := Color("#DFD1B5") if is_common else Color("#F5E2BC")
	if gkind == "ward":
		badge_txt = (
			_t("ui.item_card.badge.common_ward", {}, loc_override)
			if is_common
			else _t("ui.item_card.badge.ward", {}, loc_override)
		)
		b_bg = Color("#243340") if is_common else Color("#192D40")
		b_edge = Color("#6A8BA6") if is_common else Color("#5A9CE0")
		b_fg = Color("#D6E8F8")
	elif gkind == "reserve_art":
		badge_txt = _t("ui.item_card.badge.reserve_aura", {}, loc_override)
		b_bg = Color("#301D3D")
		b_edge = Color("#9B6EC2")
		b_fg = Color("#EEDBFA")
	top.add_child(_make_pill(badge_txt, b_bg, b_edge, b_fg, 11))
	var gname := _UI.lbl(top, str(g.get("name", "")), 12 if compact else 13, Illustrated.INK, false, &"RowLabel")
	gname.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var meta_s: String = str(g.get("meta", ""))
	if meta_s != "":
		var ml := _UI.lbl(top, meta_s, 11 if compact else 12, SEPIA_MUTED)
		ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rule_s: String = str(g.get("rule", ""))
	if rule_s != "":
		var gfs: int = 12 if compact else 13
		col.add_child(_make_rich_line(_decorate_line(rule_s, gfs, true, colourblind), gfs, text_w, Illustrated.INK))
	if gkind == "art" and gid != "":
		var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
		var art_lore: String = l.resolve_optional_data("combat_library", gid, "lore") if l != null else ""
		if art_lore != "":
			var alfs: int = 11 if compact else 12
			var al_rtl: RichTextLabel = _make_rich_line(
				"[i][color=%s]%s[/color][/i]" % [_hex(SEPIA_MUTED), _esc(art_lore)], alfs, text_w, SEPIA_MUTED
			)
			al_rtl.name = "GrantArtLore"
			col.add_child(al_rtl)
	return card


static func _make_effect_card(
	ef: Dictionary, inner_w: float, compact: bool, loc_override: Loc = null, is_not_run: bool = false
) -> PanelContainer:
	var card := _UI.panel(
		null,
		Illustrated.recess(EFFECT_BG, Color(EFFECT_BORDER, 0.65), 1, 5.0 if compact else 6.0, 2),
		"EffectCard",
		true
	)
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var col := _UI.vbox(card, 2 if compact else 3, "", true)
	col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if inner_w > 0.0:
		var card_w: float = inner_w + (12.0 if compact else 14.0)
		card.custom_minimum_size = Vector2(card_w, 0.0)
		card.size = Vector2(card_w, 0.0)
		col.custom_minimum_size = Vector2(inner_w, 0.0)
		col.size = Vector2(inner_w, 0.0)
	var ename: String = str(ef.get("name", ""))
	if is_not_run:
		var hdr_flow := _UI.hflow(col, 6, 2, "EffectTitleRow")
		hdr_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if ename != "":
			var name_lbl := _make_label(ename, EFFECT_TITLE, 13 if compact else 14, 0.0, true)
			name_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			hdr_flow.add_child(name_lbl)
		var nr_txt: String = _tf("ui.item_card.not_yet_active", "Not yet active", {}, loc_override)
		var nr_pill: PanelContainer = _make_pill(
			nr_txt, Color("#3D2B1F"), Color("#9B7A4A"), Color("#E8D6B3"), 10 if compact else 11
		)
		nr_pill.name = "NotRunEffectBadge"
		nr_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nr_pill.accessibility_name = nr_txt
		hdr_flow.add_child(nr_pill)
	elif ename != "":
		col.add_child(_make_label(ename, EFFECT_TITLE, 13 if compact else 14, inner_w, true))
	var erule: String = str(ef.get("rule", ""))
	if erule != "":
		col.add_child(_make_label(erule, Illustrated.INK, 12 if compact else 13, inner_w, false))
	var ecloses: String = str(ef.get("closes", ""))
	if ecloses != "":
		var bb: String = (
			"[b][color=#84191B]%s[/color][/b] [color=#84191B]%s[/color]"
			% [_esc(_t("ui.item_card.trade_off", {}, loc_override)), _esc(ecloses)]
		)
		col.add_child(_make_rich_line(bb, 12, inner_w))
	return card


static func _make_set_section(
	set_info: Dictionary, width: float, compact: bool, loc_override: Loc = null, colourblind: bool = false
) -> VBoxContainer:
	var sec := _UI.vbox(null, 3, "SetSection", true)
	sec.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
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
		var pbox := _UI.vbox(null, 1, "SetPieces", true)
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
		var bbox := _UI.vbox(null, 2, "SetBonuses", true)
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
			var prefix: String = _t("ui.item_card.set_pieces", {"n": req_p}, loc_override)
			if lines.size() == 1 and ef_name == "":
				var line0_bb: String = (
					_decorate_line(str(lines[0]), bfs, true, colourblind, _hex(text_col))
					if active
					else ("[color=%s]%s[/color]" % [_hex(text_col), _esc(str(lines[0]))])
				)
				var bb := "[b][color=%s]%s[/color][/b] %s" % [_hex(prefix_col), _esc(prefix), line0_bb]
				bbox.add_child(_make_rich_line(bb, bfs, width))
			elif lines.is_empty() and ef_name != "":
				var ef_txt: String = (
					_t("ui.item_card.set_effect_rule", {"name": ef_name, "rule": ef_rule}, loc_override)
					if ef_rule != ""
					else _t("ui.item_card.set_effect", {"name": ef_name}, loc_override)
				)
				var bb := (
					"[b][color=%s]%s[/color][/b] [color=%s]%s[/color]"
					% [_hex(prefix_col), _esc(prefix), _hex(text_col), _esc(ef_txt)]
				)
				bbox.add_child(_make_rich_line(bb, bfs, width))
			else:
				bbox.add_child(_make_label(prefix, prefix_col, bfs, width, active))
				for ln in lines:
					bbox.add_child(_make_label("  " + str(ln), text_col, bfs, width, false))
				if ef_name != "":
					var ef_txt: String = (
						"  "
						+ (
							_t("ui.item_card.set_effect_rule", {"name": ef_name, "rule": ef_rule}, loc_override)
							if ef_rule != ""
							else _t("ui.item_card.set_effect", {"name": ef_name}, loc_override)
						)
					)
					bbox.add_child(_make_label(ef_txt, text_col, bfs, width, false))
		sec.add_child(bbox)
	var set_id_s: String = str(set_info.get("id", "")).strip_edges()
	var l_set: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var story: String = (
		l_set.resolve_optional_data("items_sets", set_id_s, "story")
		if (l_set != null and set_id_s != "")
		else ""
	)
	if story == "":
		story = str(set_info.get("story", ""))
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
