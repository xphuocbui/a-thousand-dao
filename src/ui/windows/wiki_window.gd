class_name WikiWindow
extends GameWindow
## The in-game encyclopedia (design/ux/wiki.md) aligned with the Rosewood & Brass prestige standard of [CodexWindow]
## and [PlacesPanel]: surface-locked header/footer chrome (R-1), unified rosewood category tabs (R-3), brass-filigree
## section headers, dark-wood brass-rimmed domain art sockets (`36-44 px` on index tiles, `88-104 px` hero frame with
## subtle 5% `watermark_bagua` on entry headers; R-2, R-4), and search input `>= 148 px` (R-6).
## Built strictly from read-only [method WikiData.view] dictionaries (ADR-0006): never reads or mutates session state.

const _DEFAULT_NAV_WIDTH := 270
const _TRAIT_CATEGORY_IDS := [
	"personality",
	"callings",
	"upbringing",
	"talent",
	"path",
	"lifestyle",
	"health",
	"coping",
	"fate",
	"gained",
]
const _FORMATION_ART_POOL := [
	"res://assets/icons/items/diagram_manual.png",
	"res://assets/icons/buildings/formation_hall.png",
	"res://assets/icons/buildings/gathering_array.png",
	"res://assets/icons/buildings/warding_wall.png",
	"res://assets/icons/wards/ward_golden_bell.png",
	"res://assets/icons/wards/ward_black_tortoise_shell.png",
	"res://assets/icons/wards/ward_clear_heart_ward.png",
	"res://assets/icons/wards/ward_fire_shunning_veil.png",
	"res://assets/icons/wards/ward_mountain_screen.png",
	"res://assets/icons/wards/ward_still_lake_aura.png",
	"res://assets/icons/wards/ward_surging_tide.png",
	"res://assets/icons/wards/ward_soul_guarding_lamp.png",
	"res://assets/icons/wards/ward_thousand_layer_cloud.png",
	"res://assets/icons/wards/ward_golden_light_shield.png",
	"res://assets/icons/traits/formation_master.png",
	"res://assets/icons/arts/art_lotus_seal_ground.png",
	"res://assets/icons/arts/art_binding_seal.png",
	"res://assets/icons/techniques/tech_armillary_array_canon.png",
]
const _TERM_ART_PATHS := {
	"linh_thach": "res://assets/icons/hud/res_linh_thach.png",
	"linh_khi": "res://assets/icons/buildings/qi_channel.png",
	"tu_vi": "res://assets/icons/hud/res_cultivation.png",
	"tho_nguyen": "res://assets/icons/hud/res_lifespan.png",
	"dot_pha": "res://assets/icons/items/pill_truc_co_dan.png",
	"binh_canh": "res://assets/icons/ui/badge_lock_brass.png",
	"dong_phu": "res://assets/icons/ui/win_abode.png",
	"mua": "res://assets/icons/hud/season_spring.png",
	"combat_belt_pills": "res://assets/icons/items/pill_tu_khi_dan.png",
	"tay_mach": "res://assets/icons/items/pill_tay_tuy_dan.png",
	"linh_dien": "res://assets/icons/buildings/spirit_fields.png",
	"closed_door_stepper": "res://assets/icons/buildings/meditation_chamber.png",
	"cultivator_aging": "res://assets/icons/hud/res_lifespan.png",
	"dao_do": "res://assets/icons/ui/win_dao_do.png",
	"the_way": "res://assets/icons/ui/win_dao_do.png",
	"thien_thu": "res://assets/icons/ui/win_codex.png",
	"van_dinh_bang": "res://assets/icons/ui/win_rankings.png",
	"tooltip_pinning": "res://assets/icons/ui/win_wiki.png",
}
const _GUIDE_ART_PATHS := {
	"controls_shortcuts": "res://assets/icons/buildings/scripture_pavilion.png",
	"tooltips": "res://assets/icons/ui/win_wiki.png",
	"artifact_refining": "res://assets/icons/buildings/artifact_forge.png",
	"breakthroughs": "res://assets/icons/ui/achievement_earned.png",
	"cave_abode": "res://assets/icons/ui/win_abode.png",
	"combat_formations": "res://assets/icons/items/diagram_manual.png",
	"combat_stances_wards": "res://assets/icons/wards/ward_golden_bell.png",
	"dao_do": "res://assets/icons/ui/win_dao_do.png",
	"dao_do_respec": "res://assets/icons/items/pill_tay_tuy_dan.png",
	"great_projects": "res://assets/icons/ui/win_provinces.png",
	"herbs_alchemy": "res://assets/icons/buildings/alchemy_hall.png",
	"alchemy_spirit_fields": "res://assets/icons/buildings/spirit_fields.png",
	"market_auctions": "res://assets/icons/buildings/market_hall.png",
	"seasons": "res://assets/icons/hud/season_autumn.png",
	"spirit_beasts_insects": "res://assets/icons/ui/win_beasts.png",
	"succession_karma_codex": "res://assets/icons/ui/win_codex.png",
	"talismans_phu_bao": "res://assets/icons/buildings/talisman_hall.png",
	"ties_mercy_duels": "res://assets/icons/ui/win_relationships.png",
	"combat_belt_pills": "res://assets/icons/items/pill_tu_khi_dan.png",
	"closed_door_stepper": "res://assets/icons/buildings/meditation_chamber.png",
	"cultivator_aging": "res://assets/icons/hud/res_lifespan.png",
}

static var _re_fact_delta: RegEx = null

var _search := LineEdit.new()
var _count := Label.new()
var _entry_rows: Array = []  # [Control, folded text] on the index
var _pane: Control = null  # the right pane the index or the article builds into
var _nav_buttons: Dictionary = {}  # category id -> Button in Contents
var _cat_strip: Control = null  # top rosewood chapter tab strip on Index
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
	_cat_strip = null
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


## The active/selected category id in Contents (for tests).
func active_category() -> String:
	return _active_cat


func _build() -> void:
	var v: Dictionary = view
	_entry_rows.clear()
	_nav_buttons.clear()
	_cat_strip = null
	add_theme_constant_override(&"separation", 4 if compact else 6)
	header.add_theme_constant_override(&"separation", 2 if compact else 4)
	if bool(v.get("gone", false)):
		var gone_lbl: Label = line(_t("ui.char.this_window_s_subject_is_gone"))
		_UI.apply_surface_ink(gone_lbl, &"paper", false)
		return
	var right: VBoxContainer = Illustrated.ground(body, 4 if compact else 8)
	if compact and right.get_parent() is PanelContainer:
		var ground_panel: PanelContainer = right.get_parent() as PanelContainer
		var ground_sb: StyleBoxFlat = ground_panel.get_theme_stylebox(&"panel") as StyleBoxFlat
		if ground_sb != null:
			var compact_ground_sb: StyleBoxFlat = ground_sb.duplicate() as StyleBoxFlat
			compact_ground_sb.content_margin_top = 4.0
			compact_ground_sb.content_margin_bottom = 4.0
			ground_panel.add_theme_stylebox_override(&"panel", compact_ground_sb)
	var nav: Array = Array(v.get("categories", v.get("nav", [])))
	if not compact and not nav.is_empty():  # the Contents pinned on the left, scrolling on its own
		use_side(_DEFAULT_NAV_WIDTH, true)
		_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_side_scroll.size_flags_horizontal = Control.SIZE_FILL
		_build_nav(Illustrated.ground(side, 4), nav, v)
	_pane = right
	if bool(v.get("index", false)):
		_build_index(v)
	elif bool(v.get("unknown", false)):
		_build_unknown_header()
		_pane = Illustrated.inset(right, "", true)
		Illustrated.brass_section_header(_pane, _t("ui.map.wiki"), UiSymbols.tex("win_wiki"))
		var unk_lbl: Label = line(_t("ui.wiki.no_entry_for_this_word_yet"), _pane)
		_UI.apply_surface_ink(unk_lbl, &"paper", false)
		_icon_link(_t("ui.wiki.index"), "", _pane, UiSymbols.tex("win_wiki"))
	else:
		_build_entry(v)
	_build_footer()
	var pad_bottom := Control.new()
	_UI.ctl(pad_bottom, {"min": Vector2(0, 6 if compact else 8), "mf": Control.MOUSE_FILTER_IGNORE})
	body.add_child(pad_bottom)


func _chrome_strip_lbl(
	parent: Control,
	text: String,
	font_sz: int,
	variation: StringName,
	node_name: String,
	muted: bool
) -> Label:
	# Single-line clipped chrome strip label: an autowrapping Label outside a ScrollContainer wraps at 1 px width on
	# Frame 0 before HBoxContainer layout, spiking WindowHost's minimum height past the viewport and latching its size.
	var l: Label = _UI.lbl(parent, text, font_sz, null, false, variation, node_name, true)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_UI.apply_surface_ink(l, &"paper", muted)
	return l


func _build_footer() -> void:
	var footer_bar: HBoxContainer = _UI.header_meta_bar(bar, &"paper")
	footer_bar.name = "WikiFooterBar"
	_chrome_strip_lbl(
		footer_bar,
		_t("ui.map.wiki_f1_terms_traits_realms_elements_ties"),
		12,
		&"RowLabel",
		"WikiFooter",
		true
	)


func _build_unknown_header() -> void:
	var meta_bar: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	meta_bar.name = "EntryBreadcrumbBar"
	_chrome_strip_lbl(meta_bar, _t("ui.map.wiki"), 13, &"RowLabel", "EntryBreadcrumb", true)


func _build_index(v: Dictionary) -> void:
	var cats: Array = Array(v.get("categories", []))
	var total_entries: int = 0
	for raw_cat in cats:
		if raw_cat is Dictionary:
			total_entries += Array((raw_cat as Dictionary).get("entries", [])).size()
	var meta_bar: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	meta_bar.name = "WikiHeaderMeta"
	var summary_txt: String = "%s · %s" % [_t("ui.map.wiki"), _t("ui.codex.entries", {"p0": total_entries})]
	_chrome_strip_lbl(meta_bar, summary_txt, 12 if compact else 14, &"", "WikiSummary", false)
	_add_sealed_pill(
		meta_bar,
		str(total_entries),
		Illustrated.PAPER_TILE,
		Illustrated.SEPIA,
		Illustrated.INK,
		UiSymbols.ornament_texture("seal_jade"),
		"WikiTotalPill"
	)

	var tab_defs: Array = _build_chapter_tab_defs(cats)
	if not tab_defs.is_empty():
		var init_chap: String = (
			_chapter_id_for(_active_cat)
			if _active_cat != ""
			else str((tab_defs[0] as Dictionary).get("id", "terms"))
		)
		_cat_strip = _UI.tab_strip(header, tab_defs, init_chap, _on_chapter_tab_selected, compact)
		_cat_strip.name = "CategoryTabStrip"
		if _cat_strip is HFlowContainer:
			_cat_strip.add_theme_constant_override(&"h_separation", 4)
			_cat_strip.add_theme_constant_override(&"v_separation", 2 if compact else 4)
		for ch in _cat_strip.get_children():
			if ch is Button:
				var tb := ch as Button
				if compact:
					tb.custom_minimum_size = Vector2(0.0, 24.0)
					tb.add_theme_font_size_override(&"font_size", 12)
					tb.add_theme_constant_override(&"icon_max_width", 14)
				else:
					tb.custom_minimum_size = Vector2(0.0, 28.0)
					tb.add_theme_font_size_override(&"font_size", 13)
					tb.add_theme_constant_override(&"icon_max_width", 16)

	var search_row: HBoxContainer = _UI.hbox(header, 8, "WikiSearchRow", true)
	_search.name = "WikiSearchInput"
	_search.placeholder_text = _t("ui.wiki.search_the_wiki_ctrl_f")
	_search.accessibility_name = _t("ui.wiki.search_the_wiki")
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size = Vector2(148.0, 24.0 if compact else 28.0)
	_search.add_theme_font_size_override(&"font_size", 13 if compact else 14)
	_search.add_theme_color_override(&"font_color", Illustrated.INK)
	_search.add_theme_color_override(&"font_placeholder_color", Color(Illustrated.GILT, 0.85))
	var search_pad_y: float = 2.0 if compact else 3.0
	var search_sb: StyleBoxFlat = _UI.sb(
		Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.80), 1, 2, 8.0, search_pad_y
	)
	var search_focus_sb: StyleBoxFlat = _UI.sb(
		Illustrated.PAPER, Color("#24150E"), 2, 2, 8.0, search_pad_y
	)
	_search.add_theme_stylebox_override(&"normal", search_sb)
	_search.add_theme_stylebox_override(&"read_only", search_sb)
	_search.add_theme_stylebox_override(&"focus", search_focus_sb)
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	search_row.add_child(_search)
	_count.name = "WikiMatchCount"
	_UI.apply_surface_ink(_count, &"paper", true)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	search_row.add_child(_count)

	var icon_px: float = 34.0 if compact else 38.0
	for cat in cats:
		if not (cat is Dictionary):
			continue
		var entries: Array = Array(cat.get("entries", []))
		var cid: String = str(cat.get("id", ""))
		var cat_title: String = _t_dyn(str(cat.get("title", cid)))
		var cat_tex: Texture2D = _cat_icon_tex(cid)
		var box: VBoxContainer = Illustrated.inset(_pane, "", true)
		box.get_parent().name = "Category_" + cid
		var count_pill: PanelContainer = _add_sealed_pill(
			null,
			str(entries.size()),
			Illustrated.PAPER_TILE,
			Illustrated.SEPIA,
			Illustrated.INK,
			UiSymbols.ornament_texture("seal_jade"),
			"CatCount_" + cid
		)
		var hdr_row: HBoxContainer = Illustrated.brass_section_header(box, cat_title, cat_tex, count_pill)
		hdr_row.name = "SectionHeader_" + cid
		hdr_row.focus_mode = Control.FOCUS_ALL
		hdr_row.accessibility_name = "%s (%d)" % [cat_title, entries.size()]
		_headings[cid] = hdr_row
		_heading_order.append(cid)
		var flow: HFlowContainer = _UI.hflow(box, 8 if compact else 10, 6 if compact else 8, "Entries_" + cid)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for raw_e in entries:
			if not (raw_e is Dictionary):
				continue
			var e: Dictionary = raw_e as Dictionary
			var e_title: String = str(e.get("title", ""))
			var e_vi: String = str(e.get("name_vi", ""))
			var e_key: String = str(e.get("key", ""))
			var e_sum: String = str(e.get("summary", ""))
			var e_tex: Texture2D = _resolve_entry_dict_icon_tex(e, cid)
			var is_ph: bool = str(e.get("icon", "")) == "placeholder"
			var tile_sb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 0.0, 3)
			tile_sb.content_margin_left = 6.0
			tile_sb.content_margin_right = 8.0
			tile_sb.content_margin_top = 4.0
			tile_sb.content_margin_bottom = 4.0
			tile_sb.border_width_bottom = 2
			var cell: PanelContainer = _UI.panel(flow, tile_sb, "Idx_" + e_key.replace(":", "_"))
			cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var row: HBoxContainer = _UI.hbox(cell, 7)
			var sock: PanelContainer = _make_icon_socket(e_tex, icon_px, is_ph, 1)
			row.add_child(sock)
			var display_title: String = _en_first_term(e_title + ((" (" + e_vi + ")") if e_vi != "" else ""))
			var b: LinkButton = _link(display_title, e_key, row)
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if e_sum != "":
				var tip_spec: Dictionary = {"title": _en_first_term(e_title), "fact": cat_title, "summary": e_sum}
				TooltipLayer.set_tip(b, tip_spec)
				TooltipLayer.set_tip(cell, tip_spec)
			_entry_rows.append([cell, TextNorm.fold(e_title + " " + e_vi + " " + e_sum)])
	_on_search(_search.text)


func _build_chapter_tab_defs(cats: Array) -> Array:
	var by_id: Dictionary = {}
	for raw_c in cats:
		if raw_c is Dictionary:
			by_id[str((raw_c as Dictionary).get("id", ""))] = raw_c
	var defs: Array = []
	if by_id.has("terms"):
		var t_lbl: String = _t_dyn(str((by_id["terms"] as Dictionary).get("title", "Terms")))
		defs.append({
			"id": "terms",
			"name": "CatTab_terms",
			"label": t_lbl,
			"icon": _cat_icon_tex("terms"),
			"a11y": _t("ui.wiki.go_to_the_section", {"p0": t_lbl}),
		})
	var first_trait: String = _first_present_id(by_id, _TRAIT_CATEGORY_IDS)
	if first_trait != "":
		var tr_lbl: String = _t("ui.char.traits")
		defs.append({
			"id": "traits",
			"name": "CatTab_traits",
			"label": tr_lbl,
			"icon": _cat_icon_tex(first_trait),
			"a11y": _t("ui.wiki.go_to_the_section", {"p0": tr_lbl}),
		})
	for simple_id in ["realms", "elements", "ties"]:
		if by_id.has(simple_id):
			var s_lbl: String = _t_dyn(str((by_id[simple_id] as Dictionary).get("title", simple_id)))
			defs.append({
				"id": simple_id,
				"name": "CatTab_" + simple_id,
				"label": s_lbl,
				"icon": _cat_icon_tex(simple_id),
				"a11y": _t("ui.wiki.go_to_the_section", {"p0": s_lbl}),
			})
	var first_item: String = _first_present_id(
		by_id,
		["items_artifact", "items_pill", "items_herb", "items_material", "items_talisman", "items_treasure"]
	)
	if first_item != "":
		var it_lbl: String = _t_dyn(str((by_id[first_item] as Dictionary).get("title", "Artifacts")))
		defs.append({
			"id": "items",
			"name": "CatTab_items",
			"label": it_lbl,
			"icon": _cat_icon_tex(first_item),
			"a11y": _t("ui.wiki.go_to_the_section", {"p0": it_lbl}),
		})
	for tail_id in ["formations", "guides"]:
		if by_id.has(tail_id):
			var g_lbl: String = _t_dyn(str((by_id[tail_id] as Dictionary).get("title", tail_id)))
			defs.append({
				"id": tail_id,
				"name": "CatTab_" + tail_id,
				"label": g_lbl,
				"icon": _cat_icon_tex(tail_id),
				"a11y": _t("ui.wiki.go_to_the_section", {"p0": g_lbl}),
			})
	return defs


func _en_first_term(text: String) -> String:
	if text == "" or not Loc.is_en_locale(_loc()):
		return text
	return (
		text
		.replace("Đạo lữ (道侶, Dao Companion)", "Dao Companion (道侶, Đạo lữ)")
		.replace("Đạo lữ (Dao Companion)", "Dao Companion (Đạo lữ)")
		.replace("Đạo Lữ (道侶, Dao Companion)", "Dao Companion (道侶, Đạo Lữ)")
		.replace("Đạo Lữ (Dao Companion)", "Dao Companion (Đạo Lữ)")
	)


static func _first_present_id(by_id: Dictionary, ids: Array) -> String:
	for raw_id in ids:
		var sid: String = str(raw_id)
		if by_id.has(sid):
			return sid
	return ""


static func _chapter_id_for(cid: String) -> String:
	if cid in _TRAIT_CATEGORY_IDS:
		return "traits"
	if cid.begins_with("items_"):
		return "items"
	return cid


func _on_chapter_tab_selected(chap_id: String) -> void:
	var target: String = chap_id
	if chap_id == "traits":
		target = _first_present_id(_headings, _TRAIT_CATEGORY_IDS)
	elif chap_id == "items":
		target = _first_present_id(
			_headings,
			["items_artifact", "items_pill", "items_herb", "items_material", "items_talisman", "items_treasure"]
		)
	if target != "":
		_select_category(target)


# The Contents pane: each category as a unified rosewood tab button; the current entry's category opens with its
# neighbours, the active article highlighted on burnished rosewood without raw Unicode bullets.
func _build_nav(parent: Control, nav: Array, v: Dictionary) -> void:
	var box: VBoxContainer = Illustrated.inset(parent, "", true)
	box.add_theme_constant_override(&"separation", 3)
	var nav_panel: PanelContainer = box.get_parent() as PanelContainer
	nav_panel.name = "Contents"
	nav_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_panel.custom_minimum_size.x = 0.0
	Illustrated.brass_section_header(box, _t("ui.wiki.contents"), UiSymbols.tex("win_wiki"))
	var index: bool = bool(v.get("index", false))
	var cur: String = str(v.get("key", ""))
	if index and _active_cat == "" and not nav.is_empty():
		_active_cat = str(nav[0].get("id", ""))
	for cat in nav:
		if not (cat is Dictionary):
			continue
		var entries: Array = Array(cat.get("entries", []))
		var cid: String = str(cat.get("id", ""))
		var cat_title: String = _t_dyn(str(cat.get("title", cid)))
		var mine: bool = entries.any(func(e): return str(e.get("key", "")) == cur)
		if mine:
			_active_cat = cid
		var active: bool = cid == _active_cat
		var b := _UI.btn(
			null,
			("▾ " if mine else "") + "%s (%d)" % [cat_title, entries.size()],
			Callable(),
			"Nav_" + cid
		)
		_set_btn_icon_tex(b, _cat_icon_tex(cid), 16)
		_UI.ctl(
			b,
			{
				"align": HORIZONTAL_ALIGNMENT_LEFT,
				"min": Vector2(0.0, 28.0),
				"sfh": Control.SIZE_EXPAND_FILL,
				"clip": true,
				"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
				"toggle": true,
				"pressed": active,
			}
		)
		_UI.style_active_tab(b, active, false)
		if index:
			b.accessibility_name = _t("ui.wiki.go_to_the_section", {"p0": cat_title})
			b.pressed.connect(_select_category.bind(cid))
		else:
			b.accessibility_name = _t("ui.wiki.back_to_the_index", {"p0": cat_title})
			b.pressed.connect(func(): open_requested.emit("wiki", "", cid))
		box.add_child(b)
		_nav_buttons[cid] = b
		if mine:
			for e in entries:
				if not (e is Dictionary):
					continue
				var e_key: String = str(e.get("key", ""))
				var e_title: String = str(e.get("title", ""))
				var e_tex: Texture2D = _resolve_entry_dict_icon_tex(e, cid)
				var m := MarginContainer.new()
				m.add_theme_constant_override(&"margin_left", 10)
				m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				box.add_child(m)
				if e_key == cur:
					var active_sb := _UI.sb(Color("#4D301C"), Color("#E8C166"), 1, 3, 6.0, 3.0)
					active_sb.border_width_left = 2
					var cur_pill := _UI.panel(m, active_sb, "ActiveEntryItem", true)
					var erow := _UI.hbox(cur_pill, 5, "", true)
					var cur_ic_tex: Texture2D = e_tex if e_tex != null else UiSymbols.ornament_texture("seal_jade")
					if cur_ic_tex != null:
						var cic: TextureRect = _UI.tex_rect(
							erow, cur_ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
						)
						cic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
						cic.mouse_filter = Control.MOUSE_FILTER_IGNORE
					var cur_l := _UI.wlbl(erow, _en_first_term(e_title), 13, Color("#FFF4D8"), &"", "ActiveEntryTitle", true)
					cur_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				else:
					var erow := _UI.hbox(m, 5, "", true)
					if e_tex != null:
						var eic: TextureRect = _UI.tex_rect(
							erow, e_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
						)
						eic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
						eic.mouse_filter = Control.MOUSE_FILTER_IGNORE
					var eb := _UI.btn(
						erow,
						_en_first_term(e_title),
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
							"a11y": e_title + ", " + _t("ui.tooltip.opens_in_the_wiki"),
						}
					)
					eb.add_theme_color_override(&"font_color", Illustrated.INK)
					eb.add_theme_color_override(&"font_hover_color", Illustrated.GILT)
					eb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_refresh_nav_highlight()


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
		b.button_pressed = active
		_UI.style_active_tab(b, active, false)
	if _cat_strip != null and is_instance_valid(_cat_strip):
		_UI.set_tab_strip_active(_cat_strip, _chapter_id_for(_active_cat))


func _build_entry(v: Dictionary) -> void:
	var full_title: String = (
		str(v.get("title", ""))
		+ ((" (" + str(v.get("name_vi", "")) + ")") if str(v.get("name_vi", "")) != "" else "")
	)
	var cat_txt: String = _t_dyn(str(v.get("category", "")))
	var sub_txt: String = str(v.get("summary", "")).strip_edges()

	# Surface-locked parchment breadcrumb strip in sticky header (R-1).
	var meta_bar: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	meta_bar.name = "EntryBreadcrumbBar"
	var crumb_parts: PackedStringArray = PackedStringArray([_t("ui.map.wiki")])
	if cat_txt != "":
		crumb_parts.append(cat_txt)
	if full_title != "":
		crumb_parts.append(full_title)
	_chrome_strip_lbl(
		meta_bar, "  ›  ".join(crumb_parts), 12 if compact else 13, &"RowLabel", "EntryBreadcrumb", true
	)
	var idx_btn: Button = _UI.btn(
		meta_bar,
		_t("ui.wiki.index"),
		func(): open_requested.emit("wiki", "", ""),
		"HeaderIndexButton"
	)
	_set_btn_icon_tex(idx_btn, UiSymbols.tex("win_wiki"), 14 if compact else 16)
	_UI.style_active_tab(idx_btn, false, compact)
	idx_btn.custom_minimum_size = Vector2(0.0, 24.0 if compact else 28.0)
	idx_btn.add_theme_font_size_override(&"font_size", 12 if compact else 13)
	idx_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Carved dark-rosewood Entry Header Plaque with framed 88-104 px hero socket and subtle 5% watermark_bagua.
	var plaque_sb := _UI.sb(
		Color("#24150E"),
		Illustrated.BRASS,
		2,
		4,
		12.0,
		10.0,
		2,
		Color(0.06, 0.03, 0.02, 0.35)
	)
	var plaque: PanelContainer = _UI.panel(_pane, plaque_sb, "EntryHeaderPlaque", true)
	_mount_bagua_watermark(plaque)

	var prow: HBoxContainer = _UI.hbox(plaque, 12 if compact else 14, "EntryHeaderRow", true)
	var is_ph: bool = str(v.get("icon", "")) == "placeholder"
	var entry_tex: Texture2D = _resolve_entry_icon_tex(v)
	var hero_px: float = 80.0 if compact else 96.0
	var icon_frame: PanelContainer = _make_icon_socket(entry_tex, hero_px, is_ph, 2, true)
	icon_frame.name = "EntryIconFrame"
	var art_rect: TextureRect = icon_frame.get_node_or_null("SocketIcon") as TextureRect
	if art_rect != null:
		art_rect.name = "EntryArt"
	prow.add_child(icon_frame)

	var pcol: VBoxContainer = _UI.vbox(prow, 4, "EntryHeaderText", true)
	pcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if cat_txt != "":
		_add_sealed_pill(
			pcol,
			cat_txt,
			Color("#1B4332"),
			Illustrated.BRASS,
			Color("#FFF4D8"),
			UiSymbols.ornament_texture("seal_jade"),
			"EntryCategorySeal"
		)
	_UI.wlbl(pcol, full_title, 18 if compact else 20, Illustrated.BONE, &"HeadingLabel", "EntryTitle", true)
	if sub_txt != "":
		_UI.wlbl(pcol, sub_txt, 13, Color("#DEC89A"), &"RowLabel", "EntrySubtitle", true)

	# Parchment Article inset with brass-filigree section header.
	var article_col: VBoxContainer = Illustrated.inset(_pane, "", true)
	article_col.get_parent().name = "Article"
	var hdr_title: String = cat_txt if cat_txt != "" else _t("ui.map.wiki")
	var hdr_row: HBoxContainer = Illustrated.brass_section_header(
		article_col, hdr_title, _entry_category_icon_tex(v)
	)
	hdr_row.focus_mode = Control.FOCUS_ALL
	_headings["article"] = hdr_row
	_heading_order.append("article")
	_pane = article_col

	var segs: Array = Array(v.get("body", []))
	if not segs.is_empty():
		var rt: RichTextLabel = _UI.rtl(null, "", Illustrated.INK, 15, "Body", true)
		rt.theme_type_variation = &"PaperRichText"
		var text: String = ""
		for seg in segs:
			if seg is Dictionary:
				var seg_key: String = str(seg.get("key", ""))
				var seg_bb: String = _key_icon_bb(seg_key, 16)
				var url_part: String = "[url=%s][u]%s[/u][/url]" % [
					seg_key, UiSymbols.escape_bbcode(str(seg.get("text", "")))
				]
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

	var facts: Array = Array(v.get("facts", []))
	if not facts.is_empty():
		var facts_box: VBoxContainer = _UI.vbox(_pane, 4, "EntryFacts", true)
		for f in facts:
			var fact_txt: String = _t_dyn(str(f))
			var fact_sb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.55), 1, 0.0, 3)
			fact_sb.content_margin_left = 8.0
			fact_sb.content_margin_right = 8.0
			fact_sb.content_margin_top = 4.0
			fact_sb.content_margin_bottom = 4.0
			var fpanel: PanelContainer = _UI.panel(facts_box, fact_sb, "", true)
			var frow: HBoxContainer = _UI.hbox(fpanel, 6, "", true)
			var seal_tex: Texture2D = _fact_seal_tex(fact_txt)
			if seal_tex != null:
				var sic: TextureRect = _UI.tex_rect(
					frow, seal_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				)
				sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var fr: RichTextLabel = _UI.rtxt(
				frow, _format_fact_bbcode(fact_txt), 14, Illustrated.INK, true, "", true
			)
			fr.theme_type_variation = &"PaperRichText"

	var links_arr: Array = Array(v.get("links", []))
	if not links_arr.is_empty():
		_UI.filigree_rule(_pane, 8.0, "RelatedRule")
		for l in links_arr:
			if l is Dictionary:
				_icon_link(str((l as Dictionary).get("title", "")), str((l as Dictionary).get("key", "")), _pane)

	_UI.filigree_rule(_pane, 8.0, "IndexRule")
	_icon_link(_t("ui.wiki.index"), "", _pane, UiSymbols.tex("win_wiki"))


func _icon_link(text: String, key: String, parent: Control, fallback_tex: Texture2D = null) -> LinkButton:
	var row: HBoxContainer = _UI.hbox(parent, 6, "", false)
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var ic_tex: Texture2D = _resolve_key_icon_tex(key) if key != "" else null
	if ic_tex == null:
		ic_tex = fallback_tex
	if ic_tex != null:
		var ic: TextureRect = _UI.tex_rect(row, ic_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b: LinkButton = _link(text, key, row)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _link(text: String, key: String, parent: Control = null) -> LinkButton:
	var b: LinkButton = _UI.link(null, text)
	LinkStyle.apply(b, "term", "", "paper")
	b.accessibility_name = text + ", " + _t("ui.tooltip.opens_in_the_wiki")
	b.pressed.connect(func(): open_requested.emit("wiki", key, ""))
	(parent if parent != null else (_pane if _pane != null else body)).add_child(b)
	return b


static func _mount_bagua_watermark(plaque: PanelContainer) -> void:
	var wm_tex: Texture2D = UiSymbols.ornament_texture("watermark_bagua")
	if wm_tex == null:
		return
	var host := Control.new()
	host.name = "BaguaWatermarkLayer"
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.clip_contents = true
	var wm := TextureRect.new()
	wm.name = "BaguaWatermark"
	wm.texture = wm_tex
	wm.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wm.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wm.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	wm.modulate = Color(1.0, 1.0, 1.0, 0.05)
	wm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wm.anchor_left = 1.0
	wm.anchor_right = 1.0
	wm.anchor_top = 0.0
	wm.anchor_bottom = 1.0
	wm.offset_left = -132.0
	wm.offset_right = 12.0
	wm.offset_top = -12.0
	wm.offset_bottom = 12.0
	host.add_child(wm)
	plaque.add_child(host)


static func _make_icon_socket(
	tex: Texture2D,
	inner_px: float,
	is_placeholder: bool = false,
	border_w: int = 1,
	with_corners: bool = false
) -> PanelContainer:
	var pad: float = 4.0 if border_w >= 2 else 2.0
	var sb := _UI.sb(
		Color("#1A0F0A"),
		Illustrated.BRASS,
		border_w,
		4 if border_w >= 2 else 3,
		pad,
		pad,
		1 if border_w >= 2 else 0,
		Color(0.04, 0.02, 0.01, 0.40)
	)
	var sock := PanelContainer.new()
	sock.name = "IconSocket"
	sock.add_theme_stylebox_override(&"panel", sb)
	var outer_px: float = inner_px + (pad + float(border_w)) * 2.0
	sock.custom_minimum_size = Vector2(outer_px, outer_px)
	sock.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var resolved: Texture2D = tex if tex != null else UiSymbols.tex("win_wiki")
	if is_placeholder or resolved == null:
		resolved = PlaceholderArt.texture()
	var stretch_mode: TextureRect.StretchMode = (
		TextureRect.STRETCH_TILE if is_placeholder else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)
	var tr: TextureRect = _UI.tex_rect(sock, resolved, Vector2(inner_px, inner_px), stretch_mode, "SocketIcon")
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if with_corners:
		var c_tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
		if c_tex != null:
			var corners := Control.new()
			corners.name = "SocketCorners"
			corners.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for spec in [
				["CornerTL", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 18.0, 18.0, false, false],
				["CornerTR", 1.0, 0.0, 1.0, 0.0, -18.0, 0.0, 0.0, 18.0, true, false],
				["CornerBL", 0.0, 1.0, 0.0, 1.0, 0.0, -18.0, 18.0, 0.0, false, true],
				["CornerBR", 1.0, 1.0, 1.0, 1.0, -18.0, -18.0, 0.0, 0.0, true, true],
			]:
				var c := TextureRect.new()
				c.name = str(spec[0])
				c.texture = c_tex
				c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				c.anchor_left = float(spec[1])
				c.anchor_top = float(spec[2])
				c.anchor_right = float(spec[3])
				c.anchor_bottom = float(spec[4])
				c.offset_left = float(spec[5])
				c.offset_top = float(spec[6])
				c.offset_right = float(spec[7])
				c.offset_bottom = float(spec[8])
				c.flip_h = bool(spec[9])
				c.flip_v = bool(spec[10])
				c.mouse_filter = Control.MOUSE_FILTER_IGNORE
				corners.add_child(c)
			sock.add_child(corners)
	return sock


static func _add_sealed_pill(
	parent: Control,
	text: String,
	bg: Color,
	edge: Color,
	fg: Color,
	icon_tex: Texture2D = null,
	node_name: String = ""
) -> PanelContainer:
	var p := _UI.panel(parent, _UI.sb(bg, edge, 1, 3, 6.0, 2.0), node_name)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _UI.hbox(p, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_tex != null:
		var ic: TextureRect = _UI.tex_rect(row, icon_tex, Vector2(13, 13), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.lbl(row, text, 12, fg)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


static func _set_btn_icon_tex(b: Button, t: Texture2D, px: int = 16) -> void:
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)
		b.add_theme_constant_override(&"h_separation", 6)


static func _first_tex(paths: Array[String]) -> Texture2D:
	for p in paths:
		if p != "" and ResourceLoader.exists(p):
			var loaded: Texture2D = Illustrated.tex(p)
			if loaded != null:
				return loaded
	return null


static func _first_path(paths: Array[String]) -> String:
	for p in paths:
		if p != "" and ResourceLoader.exists(p):
			return p
	return ""


static func _is_painted_path(p: String) -> bool:
	if p == "" or not ResourceLoader.exists(p):
		return false
	for pref in [
		"res://assets/icons/hud/",
		"res://assets/icons/items/",
		"res://assets/icons/traits/",
		"res://assets/icons/buildings/",
		"res://assets/icons/wards/",
		"res://assets/icons/arts/",
		"res://assets/icons/techniques/",
		"res://assets/icons/trade_goods/",
		"res://assets/icons/insects/",
		"res://assets/icons/dao_do/",
		"res://assets/ui/ornaments/",
		"res://assets/icons/ui/win_",
		"res://assets/icons/ui/tp_",
		"res://assets/icons/ui/tie_",
		"res://assets/icons/ui/bubble_",
		"res://assets/icons/ui/badge_",
		"res://assets/icons/ui/medal_",
		"res://assets/icons/ui/seal_",
		"res://assets/icons/ui/prov_",
		"res://assets/icons/ui/sect_",
		"res://assets/icons/ui/achievement_",
		"res://assets/icons/symbols/realm_",
		"res://assets/icons/symbols/elem_",
	]:
		if p.begins_with(pref):
			return true
	return false


static func _fnv1a(s: String) -> int:
	var h: int = 2166136261
	for i in s.length():
		h = int(((h ^ s.unicode_at(i)) * 16777619) & 0x7FFFFFFF)
	return h


static func _cat_icon_tex(cid: String) -> Texture2D:
	match cid:
		"terms":
			return UiSymbols.tex("win_wiki")
		"personality":
			return _first_tex(["res://assets/icons/traits/calm.png", "res://assets/icons/ui/badge_star_dao.png"])
		"callings":
			return _first_tex(["res://assets/icons/traits/alchemist.png", "res://assets/icons/ui/win_dao_do.png"])
		"upbringing":
			return _first_tex(["res://assets/icons/traits/sect_raised.png", "res://assets/icons/ui/bubble_people.png"])
		"talent":
			return _first_tex(["res://assets/icons/traits/quick_minded.png", "res://assets/icons/ui/tp_ngo_tinh.png"])
		"path":
			return _first_tex(["res://assets/icons/traits/pill_fed.png", "res://assets/icons/ui/win_dao_do.png"])
		"lifestyle":
			return _first_tex(["res://assets/icons/traits/poet.png", "res://assets/icons/ui/tp_mi_luc.png"])
		"health":
			return _first_tex(["res://assets/icons/traits/body_tempered.png", "res://assets/icons/ui/tp_can_cot.png"])
		"coping":
			return _first_tex(["res://assets/icons/traits/cold_detachment.png", "res://assets/icons/ui/tp_dao_tam.png"])
		"fate":
			return _first_tex(["res://assets/icons/traits/heaven_favoured.png", "res://assets/icons/ui/badge_star_dao.png"])
		"gained":
			return _first_tex(["res://assets/icons/traits/enlightened.png", "res://assets/icons/ui/achievement_earned.png"])
		"realms":
			return UiSymbols.tex("realm_truc_co")
		"elements":
			var dt: Texture2D = DaoWayIcons.atlas_texture("start_hon_don_start")
			return dt if dt != null else UiSymbols.tex("win_dao_do")
		"ties":
			return UiSymbols.tex("win_relationships")
		"items_artifact":
			return _first_tex(["res://assets/icons/items/artifact_phi_kiem.png", "res://assets/icons/ui/win_inventory.png"])
		"items_pill":
			return _first_tex(["res://assets/icons/items/pill_tu_khi_dan.png", "res://assets/icons/ui/win_inventory.png"])
		"items_herb":
			return _first_tex(["res://assets/icons/items/herb_ngung_khi_thao.png", "res://assets/icons/trade_goods/class_herb1.png"])
		"items_material":
			return _first_tex(["res://assets/icons/items/material_han_thiet.png", "res://assets/icons/buildings/artifact_forge.png"])
		"items_talisman":
			return _first_tex(["res://assets/icons/items/talisman_hoa_cau.png", "res://assets/icons/buildings/talisman_hall.png"])
		"items_treasure":
			return _first_tex(["res://assets/icons/items/treasure_dao_an.png", "res://assets/icons/trade_goods/class_special1.png"])
		"formations":
			return _first_tex(["res://assets/icons/items/diagram_manual.png", "res://assets/icons/buildings/formation_hall.png"])
		"guides":
			return _first_tex(["res://assets/icons/buildings/scripture_pavilion.png", "res://assets/icons/ui/win_wiki.png"])
	return UiSymbols.tex("win_wiki")


static func _entry_category_icon_tex(v: Dictionary) -> Texture2D:
	var key: String = str(v.get("key", ""))
	var colon: int = key.find(":")
	var kind_s: String = key.substr(0, colon) if colon > 0 else "term"
	match kind_s:
		"trait":
			return _first_tex(["res://assets/icons/traits/calm.png", "res://assets/icons/ui/badge_star_dao.png"])
		"realm":
			return UiSymbols.tex("realm_truc_co")
		"element":
			var dt: Texture2D = DaoWayIcons.atlas_texture("start_hon_don_start")
			return dt if dt != null else UiSymbols.tex("win_dao_do")
		"tie":
			return UiSymbols.tex("win_relationships")
		"item":
			return UiSymbols.tex("win_inventory")
		"formation":
			return _first_tex(["res://assets/icons/items/diagram_manual.png", "res://assets/icons/buildings/formation_hall.png"])
		"wiki":
			return _first_tex(["res://assets/icons/buildings/scripture_pavilion.png", "res://assets/icons/ui/win_wiki.png"])
	return UiSymbols.tex("win_wiki")


static func _formation_icon_tex(slug: String) -> Texture2D:
	if slug.contains("bat_quai"):
		var bq: Texture2D = DaoWayIcons.atlas_texture("effect_before_heaven_notable")
		if bq != null:
			return bq
	if slug.contains("ngu_hanh"):
		var nh: Texture2D = DaoWayIcons.atlas_texture("note_five_phases_notable")
		if nh != null:
			return nh
	if slug.contains("nhat_nguyet"):
		var nn: Texture2D = DaoWayIcons.atlas_texture("keystone_hidden_moon_keystone")
		if nn != null:
			return nn
	if slug.contains("song_long"):
		var sl: Texture2D = DaoWayIcons.atlas_texture("keystone_rising_tide_keystone")
		if sl != null:
			return sl
	if slug.contains("that_tinh"):
		var st: Texture2D = _first_tex(["res://assets/icons/arts/art_north_star_writ.png"])
		if st != null:
			return st
	if slug.contains("kiem"):
		var km: Texture2D = _first_tex(["res://assets/icons/arts/art_blade_sword_rain.png"])
		if km != null:
			return km
	if slug.contains("quy"):
		var qy: Texture2D = _first_tex(["res://assets/icons/wards/ward_black_tortoise_shell.png"])
		if qy != null:
			return qy
	if slug.contains("hoa"):
		var ha: Texture2D = _first_tex(["res://assets/icons/wards/ward_fire_shunning_veil.png"])
		if ha != null:
			return ha
	if slug.contains("thuy"):
		var ty: Texture2D = _first_tex(["res://assets/icons/wards/ward_surging_tide.png"])
		if ty != null:
			return ty
	var idx: int = _fnv1a("formation|" + slug) % _FORMATION_ART_POOL.size()
	var picked: String = str(_FORMATION_ART_POOL[idx])
	if ResourceLoader.exists(picked):
		var loaded: Texture2D = Illustrated.tex(picked)
		if loaded != null:
			return loaded
	return _first_tex(["res://assets/icons/items/diagram_manual.png", "res://assets/icons/buildings/formation_hall.png"])


static func _resolve_key_icon_path(raw_key: String) -> String:
	var k: String = raw_key.strip_edges().to_lower()
	if k == "":
		return ""
	var colon: int = k.find(":")
	var prefix: String = k.substr(0, colon) if colon > 0 else "term"
	var slug: String = k.substr(colon + 1) if colon > 0 else k
	match prefix:
		"trait":
			var tp: String = WikiData.trait_icon(slug)
			if tp != "" and tp != "placeholder" and ResourceLoader.exists(tp):
				return tp
			return _first_path(["res://assets/icons/traits/%s.png" % slug, "res://assets/icons/ui/badge_star_dao.png"])
		"item":
			return _first_path([
				"res://assets/icons/items/%s.png" % slug,
				"res://assets/icons/trade_goods/%s.png" % slug,
				"res://assets/icons/ui/win_inventory.png",
			])
		"realm":
			var rp: String = UiSymbols.path("realm:" + slug)
			return rp if _is_painted_path(rp) else UiSymbols.path("realm_truc_co")
		"element", "elem":
			var ep: String = UiSymbols.path("elem:" + slug)
			return ep if _is_painted_path(ep) else UiSymbols.path("win_dao_do")
		"tie":
			var tie_p: String = UiSymbols.path("tie:" + slug)
			return tie_p if _is_painted_path(tie_p) else UiSymbols.path("win_relationships")
		"formation":
			var fidx: int = _fnv1a("formation|" + slug) % _FORMATION_ART_POOL.size()
			var fp: String = str(_FORMATION_ART_POOL[fidx])
			return fp if ResourceLoader.exists(fp) else _first_path(["res://assets/icons/items/diagram_manual.png"])
		"wiki":
			if _GUIDE_ART_PATHS.has(slug):
				var gp: String = str(_GUIDE_ART_PATHS[slug])
				if ResourceLoader.exists(gp):
					return gp
			return _first_path(["res://assets/icons/buildings/scripture_pavilion.png", "res://assets/icons/ui/win_wiki.png"])
		"term":
			if slug == "canh_gioi":
				return UiSymbols.path("realm_truc_co")
			if slug == "luyen_khi":
				return UiSymbols.path("realm_luyen_khi")
			if _TERM_ART_PATHS.has(slug):
				var mp: String = str(_TERM_ART_PATHS[slug])
				if ResourceLoader.exists(mp):
					return mp
			var direct: String = UiSymbols.path(slug)
			if _is_painted_path(direct):
				return direct
			var tid: String = UiSymbols.term_icon_id(slug)
			if tid != "":
				var tp_res: String = UiSymbols.path(tid)
				if _is_painted_path(tp_res):
					return tp_res
			return UiSymbols.ornament_path("seal_jade")
	var fb: String = UiSymbols.path(slug)
	return fb if _is_painted_path(fb) else ""


static func _key_icon_bb(raw_key: String, px: int = 16) -> String:
	var p: String = _resolve_key_icon_path(raw_key)
	if p == "":
		return ""
	return "[img width=%d height=%d valign=center]%s[/img]" % [px, px, p]


static func _resolve_key_icon_tex(raw_key: String) -> Texture2D:
	var k: String = raw_key.strip_edges().to_lower()
	if k == "":
		return null
	var colon: int = k.find(":")
	var prefix: String = k.substr(0, colon) if colon > 0 else "term"
	var slug: String = k.substr(colon + 1) if colon > 0 else k
	match prefix:
		"element", "elem":
			var et: Texture2D = DaoWayIcons.icon_texture({"id": slug, "element": slug, "category": "element"})
			if et != null:
				return et
		"formation":
			return _formation_icon_tex(slug)
		"wiki":
			if slug == "heavenly_tribulation":
				var lt: Texture2D = DaoWayIcons.atlas_texture("start_loi_start")
				if lt != null:
					return lt
		"term":
			if slug == "linh_can" or slug == "dao_nguyen":
				var dt: Texture2D = DaoWayIcons.atlas_texture("start_hon_don_start")
				if dt != null:
					return dt
	var p: String = _resolve_key_icon_path(k)
	if p != "":
		var loaded: Texture2D = Illustrated.tex(p)
		if loaded != null:
			return loaded
	return UiSymbols.tex("win_wiki")


static func _resolve_entry_dict_icon_tex(e: Dictionary, cid: String = "") -> Texture2D:
	var explicit_icon: String = str(e.get("icon", ""))
	if explicit_icon == "placeholder":
		return PlaceholderArt.texture()
	if explicit_icon != "" and ResourceLoader.exists(explicit_icon):
		var loaded: Texture2D = Illustrated.tex(explicit_icon)
		if loaded != null:
			return loaded
	var key_tex: Texture2D = _resolve_key_icon_tex(str(e.get("key", "")))
	if key_tex != null:
		return key_tex
	return _cat_icon_tex(cid)


static func _resolve_entry_icon_tex(v: Dictionary) -> Texture2D:
	var explicit_icon: String = str(v.get("icon", ""))
	if explicit_icon == "placeholder":
		return PlaceholderArt.texture()
	if explicit_icon != "" and ResourceLoader.exists(explicit_icon):
		var loaded: Texture2D = Illustrated.tex(explicit_icon)
		if loaded != null:
			return loaded
	var key_tex: Texture2D = _resolve_key_icon_tex(str(v.get("key", "")))
	return key_tex if key_tex != null else UiSymbols.tex("win_wiki")


func _fact_seal_tex(fact_txt: String) -> Texture2D:
	var lo: String = fact_txt.to_lower()
	var cost_pref: String = _t("ui.wiki.trait.cost", {"mod": ""}).strip_edges().to_lower()
	var opp_pref: String = _t("ui.wiki.trait.opposed", {"id": ""}).strip_edges().to_lower()
	var draw_word: String = _t("ui.wiki.formation.polarity_drawback").strip_edges().to_lower()
	if (
		(cost_pref != "" and lo.begins_with(cost_pref))
		or (opp_pref != "" and lo.begins_with(opp_pref))
		or (draw_word != "" and lo.contains("(" + draw_word + ")"))
	):
		return UiSymbols.ornament_texture("seal_vermilion")
	return UiSymbols.ornament_texture("seal_jade")


static func _format_fact_bbcode(fact_txt: String) -> String:
	if _re_fact_delta == null:
		_re_fact_delta = RegEx.new()
		_re_fact_delta.compile("(?<![A-Za-z0-9])(\\+\\d+(?:[.,]\\d+)?%?|[-−]\\d+(?:[.,]\\d+)?%?|×\\d+(?:[.,]\\d+)?)")
	var g_hex: String = UiSymbols.good_hex(true)
	var b_hex: String = UiSymbols.bad_hex(true)
	var escaped: String = UiSymbols.escape_bbcode(fact_txt)
	var out: String = ""
	var cursor: int = 0
	for m in _re_fact_delta.search_all(escaped):
		var start_i: int = m.get_start()
		var end_i: int = m.get_end()
		out += escaped.substr(cursor, start_i - cursor)
		var tok: String = m.get_string(1)
		var col_hex: String = ""
		if tok.begins_with("+"):
			col_hex = g_hex
		elif tok.begins_with("-") or tok.begins_with("−"):
			col_hex = b_hex
		elif tok.begins_with("×"):
			var num_str: String = tok.substr(1).replace(",", ".")
			if num_str.is_valid_float():
				var fv: float = float(num_str)
				if fv > 1.0:
					col_hex = g_hex
				elif fv < 1.0:
					col_hex = b_hex
		out += ("[color=%s]%s[/color]" % [col_hex, tok]) if col_hex != "" else tok
		cursor = end_i
	out += escaped.substr(cursor)
	return out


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
