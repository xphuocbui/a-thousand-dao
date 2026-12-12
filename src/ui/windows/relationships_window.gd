class_name RelationshipsWindow
extends GameWindow
## The relationships page (design/ux/relationships-page.md) in the window host: the cap line and the next eviction,
## search, sort and group chips in a sticky header; the player's ties grouped Pinned, Feuds, Soft and debts, then the
## people met with no tie. Illustrated (user 2026-11-24, "the character list, show the character and some info"): each
## person is a card with their painted portrait medallion (PortraitPicker), name, realm, sect and place, attitude, and
## a badge per tie kind (glyph, Vietnamese and English, band strokes and direction in words), two cards a row.
## Read-only: partners' names open their person window ([signal GameWindow.open_requested] "person").

## ui_windows.json (tie_kinds).

var cfg: Dictionary = {}
## Reduced motion flag propagated from PlayerSettings.
var reduced_motion: bool = false

const BOND_TIE_KINDS := ["dao_lu", "companion", "ket_nghia"]

const GROUPS := [["pinned", "Pinned"], ["feud", "Feuds"], ["soft", "Soft ties and debts"], ["met", "Met, no tie"]]
const GROUP_CHIP_ICONS := {
	"pinned": "status_star",
	"feud": "tie_feud",
	"soft": "tie_debt",
	"met": "bubble_people",
}
const GROUP_SECTION_ICONS := {
	"pinned": "win_relationships",
	"feud": "tie_feud",
	"soft": "tie_debt",
	"met": "bubble_people",
}
const SORTS := ["kind", "strength", "name", "realm"]
const DIRECTIONS := {
	"toward_you": "toward you", "toward_them": "toward them", "you_owe": "you owe", "they_owe": "they owe"
}

var _search := LineEdit.new()
var _count := Label.new()
var _sort: String = "kind"
var _groups_off: Dictionary = {}
var _rows: Array = []  # [Control, folded search text]
var _seen_bond_keys: Dictionary = {}
var _has_bond_baseline: bool = false


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)


## True when Reduced Motion is active via settings or OS accessibility preference.
func is_reduced_motion() -> bool:
	return _UI.is_reduced_motion(reduced_motion)


## Fires the soft peach-gold lotus bloom when a Dao Companion (Đạo Lữ) or Sworn Bond forms.
func play_dao_companion_bond_vfx() -> Control:
	return NonCombatVfxFx.play_dao_companion_bond_burst(self, is_reduced_motion())


static func _extract_bond_keys(v: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for raw_t in Array(v.get("ties", [])):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var pid: String = str(td.get("partner_id", td.get("id", "")))
		for raw_k in Array(td.get("kinds", [])):
			if raw_k is Dictionary:
				var kk: String = str((raw_k as Dictionary).get("kind", ""))
				if kk in BOND_TIE_KINDS:
					out["%s:%s" % [pid, kk]] = true
	return out


## Window kind identifier for WindowHost routing (`"relationships"`).
func kind() -> String:
	return "relationships"


## Localized title for the Relationships window.
func window_title(_v: Dictionary) -> String:
	return _t("ui.rel.relationships")


## Returns the search field when mounted and visible, or falls back to the base focus target.
func first_focus() -> Control:
	if _search.is_inside_tree() and _search.visible:
		return _search
	return super.first_focus()


func _detach_keepers() -> void:
	for c in [_search, _count]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


## Refreshes localized search chrome, sort labels, and relationship cards in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if is_instance_valid(_search):
		_search.placeholder_text = _t("ui.rel.search_people_ctrl_f")
		_search.accessibility_name = _t("ui.rel.search_people")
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


## Resets sort mode, collapsed groups, cached rows, and search query on session reset.
func reset_session() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_sort = "kind"
	_groups_off.clear()
	_rows.clear()
	_seen_bond_keys.clear()
	_has_bond_baseline = false
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	super.reset_session()


## Fills the search (the person window's "Relations" action opens the page filtered to that person); every group
## is shown again so the filter never hides them.
func preset_search(text: String) -> void:
	_groups_off.clear()
	_search.text = text
	_rebuild()


## The sort in use (for tests).
func sort_key() -> String:
	return _sort


## Renders the relationships ledger from [param v], detaching persistent keeper controls first.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var valid_view: bool = not bool(v.get("gone", false)) and not bool(v.get("off", false))
	var formed_bond: bool = false
	if valid_view:
		var cur_bonds: Dictionary = _extract_bond_keys(v)
		if _has_bond_baseline:
			for bk in cur_bonds:
				if not _seen_bond_keys.has(bk):
					formed_bond = true
					break
		_seen_bond_keys = cur_bonds
		_has_bond_baseline = true
	_detach_keepers()
	super.show_view(v, section, is_locked)
	if formed_bond:
		play_dao_companion_bond_vfx()


func _update_scroll_cue() -> void:
	# Styled brass scrollbars carry overflow cleanly without a bottom fade caret artifact.
	_more.visible = false


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


## The label of tie kind [param k]: "Vietnamese (English)" (the painted icon beside it replaced the glyph; weak-point
## review 2026-11-24: no emoji).
func kind_label(k: String) -> String:
	var t: Array = Array(cfg.get("tie_kinds", {}).get(k, ["·", k, k]))
	return "%s (%s)" % [str(t[1]), _t_dyn(str(t[2]))]


## The painted dark-tile icon of tie kind [param k] (reads ui_windows.json tie_kinds[k][0] when res://, else
## assets/icons/ties/<kind>.png or assets/icons/ui/tie_<kind>.png), or "".
static func kind_icon(k: String, tie_cfg: Dictionary = {}) -> String:
	var row: Variant = tie_cfg.get(k, [])
	if row is Array and not (row as Array).is_empty():
		var cfg_p: String = str((row as Array)[0])
		if cfg_p.begins_with("res://") and ResourceLoader.exists(cfg_p):
			return cfg_p
	var p_ties: String = "res://assets/icons/ties/%s.png" % k
	if ResourceLoader.exists(p_ties):
		return p_ties
	var p: String = "res://assets/icons/ui/tie_%s.png" % k
	return p if ResourceLoader.exists(p) else ""


## A strength band as pips: faint ●○○, firm ●●○, deep ●●● (the GDD's 1-3 strokes).
static func band_pips(band: String) -> String:
	return {"faint": "●○○", "firm": "●●○", "deep": "●●●"}.get(band, "")


func _build() -> void:
	var v: Dictionary = view
	_rows.clear()
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	if bool(v.get("off", false)):
		line(_t("ui.rel.relationships_are_switched_off_in_this_build"))
		return
	header.add_theme_constant_override("separation", 3)
	var summary_row := _UI.hbox(header, 10)
	var cap_group := _UI.hbox(summary_row, 6, "CapSummaryGroup")
	var rel_ic_tex: Texture2D = UiSymbols.tex("win_relationships")
	if rel_ic_tex != null:
		var rel_ic: TextureRect = _UI.tex_rect(
			cap_group, rel_ic_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderRelationshipsIcon"
		)
		rel_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rel_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap_txt: String = (
		_t("ui.rel.ties", {"p0": int(v.get("held", 0)), "p1": int(v.get("cap", 0))})
		+ (
			(" (" + _t("ui.rel.outside_the_cap", {"p0": int(v.outside_cap)}) + ")")
			if int(v.get("outside_cap", 0)) > 0
			else ""
		)
		+ "  ·  "
		+ _t("ui.rel.soft_slots", {"p0": int(v.get("soft_used", 0)), "p1": int(v.get("soft_limit", 0))})
	)
	var cap_line := _UI.lbl(cap_group, cap_txt, 0, Illustrated.INK, false, &"RowLabel")
	cap_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(
		cap_line, {"title": _t("ui.rel.the_cap"), "summary": _t("ui.rel.pinned_ties_kin_master_and_disciple_sworn_si")}
	)
	var ev: Dictionary = v.get("next_evict", {})
	var evl := _UI.wlbl(null, "", 0, Color(Illustrated.INK, 0.8), &"RowLabel", "", true)
	evl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if not compact else HORIZONTAL_ALIGNMENT_LEFT
	if not ev.is_empty():
		evl.text = _t(
			"ui.rel.next_to_go_if_a_new_tie_forms",
			{"p0": str(ev.partner), "p1": kind_label(str(ev.kind)), "p2": _t_dyn(str(ev.band))}
		)
	else:
		evl.text = _t("ui.rel.room_for_more_soft_ties_or_debts", {"p0": int(v.get("room", 0))})
	TooltipLayer.set_tip(
		evl,
		{"title": _t("ui.rel.who_goes_first"), "summary": _t("ui.rel.the_weakest_soft_tie_or_debt_then_the_oldest")}
	)
	summary_row.add_child(evl)
	var search_row := _UI.hbox(header, 6)
	_search.placeholder_text = _t("ui.rel.search_people_ctrl_f")
	_UI.ctl(_search, {"a11y": _t("ui.rel.search_people"), "sfh": Control.SIZE_EXPAND_FILL})
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	search_row.add_child(_search)
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	_count.theme_type_variation = &"RowLabel"
	search_row.add_child(_count)
	var sort := OptionButton.new()
	sort.name = "Sort"
	sort.get_popup().max_size = Vector2i(360, 320)
	for i in SORTS.size():
		sort.add_item(_t("ui.rel.sort", {"p0": _t_dyn(SORTS[i])}), i)
		if SORTS[i] == _sort:
			sort.select(i)
	sort.accessibility_name = _t("ui.rel.sort_by")
	sort.item_selected.connect(_on_sort)
	search_row.add_child(sort)
	var tools := _UI.hflow(header, 4, 4)
	for g in GROUPS:
		var gk_chip: String = str(g[0])
		var chip := _UI.btn(tools, _t_dyn(str(g[1])), Callable(), "Chip_" + gk_chip)
		_UI.ctl(chip, {"toggle": true, "pressed": not _groups_off.has(gk_chip)})
		_set_btn_icon(chip, str(GROUP_CHIP_ICONS.get(gk_chip, "")), 15)
		chip.modulate.a = 1.0 if chip.button_pressed else 0.6
		chip.toggled.connect(_on_chip.bind(gk_chip))
	var ties: Array = Array(v.get("ties", []))
	if ties.is_empty():
		line(_t("ui.rel.you_hold_no_ties_yet"))
	var ground: VBoxContainer = Illustrated.ground(body, 6)
	for g in GROUPS:
		var gk: String = str(g[0])
		var sec_ic: String = str(GROUP_SECTION_ICONS.get(gk, "win_relationships"))
		if _groups_off.has(gk):
			var off: VBoxContainer = section_in(ground, gk, _t_dyn(str(g[1])), true, sec_ic)  # sections never vanish (pattern library)
			line("  " + _t("ui.rel.hidden_by_the_filter"), off)
			continue
		var rows: Array = Array(v.get("met", [])) if gk == "met" else ties.filter(func(t): return str(t.group) == gk)
		rows.sort_custom(_sorter(gk))
		var box: VBoxContainer = section_in(ground, gk, "%s (%d)" % [_t_dyn(str(g[1])), rows.size()], true, sec_ic)
		if rows.is_empty():
			line("  " + _t("ui.fight.none"), box)
			continue
		var grid: GridContainer = Illustrated.grid(box, 1 if compact else 2, 6)
		for r in rows:
			if gk == "met":
				_met_row(r, grid)
			else:
				_tie_row(r, grid)
	_set_btn_icon(bar_open(_t("ui.map.character"), "character"), "win_character", 15)
	_on_search(_search.text)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _attitude_color(att: int) -> Color:
	if att > 0:
		return RosewoodTheme.SEMANTIC_GOOD_PAPER
	if att < 0:
		return RosewoodTheme.SEMANTIC_BAD_PAPER
	return Illustrated.GILT


static func _make_attitude_bar(att: int) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.name = "AttitudeMiniBar"
	frame.custom_minimum_size = Vector2(56, 6)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_END
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#3A2A1C"), Illustrated.BRASS_DIM, 1, 0.0, 2))
	var fill := Control.new()
	fill.custom_minimum_size = Vector2(54, 4)
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clamped_att: int = clampi(att, -100, 100)
	fill.draw.connect(
		func():
			var w: float = fill.size.x
			var h: float = fill.size.y
			var mid: float = w * 0.5
			if clamped_att > 0:
				var fw: float = (float(clamped_att) / 100.0) * mid
				fill.draw_rect(Rect2(mid, 0.0, fw, h), RosewoodTheme.semantic_good_bar())
			elif clamped_att < 0:
				var fw: float = (float(-clamped_att) / 100.0) * mid
				fill.draw_rect(Rect2(mid - fw, 0.0, fw, h), RosewoodTheme.semantic_bad_bar())
			fill.draw_rect(Rect2(mid - 0.5, 0.0, 1.0, h), Illustrated.BRASS)
	)
	frame.add_child(fill)
	return frame


static func _realm_index_from_row(d: Dictionary) -> int:
	if d.has("realm_index"):
		return clampi(int(d.get("realm_index", 0)), 0, 4)
	var rid: String = UiSymbols.realm_id_from_text(str(d.get("realm", "")))
	if rid != "":
		return UiSymbols.REALM_IDS.find(rid)
	return -1


func _sorter(group: String) -> Callable:
	match _sort:
		"strength":
			return func(a, b):
				return int(a.get("strength", a.get("attitude", 0))) > int(b.get("strength", b.get("attitude", 0)))
		"name":
			return func(a, b):
				return (
					TextNorm.fold(str(a.get("partner", a.get("name", ""))))
					< TextNorm.fold(str(b.get("partner", b.get("name", ""))))
				)
		"realm":
			return func(a, b): return str(a.get("realm", "")) < str(b.get("realm", ""))
	# kind (default): feuds toward the player first among feuds; then by the first kind's name
	return func(a, b):
		var ka: Array = Array(a.get("kinds", []))
		var kb: Array = Array(b.get("kinds", []))
		var ta: bool = ka.any(func(k): return str(k.direction) == "toward_you")
		var tb: bool = kb.any(func(k): return str(k.direction) == "toward_you")
		if group == "feud" and ta != tb:
			return ta
		var na: String = str(ka[0].kind) if not ka.is_empty() else ""
		var nb: String = str(kb[0].kind) if not kb.is_empty() else ""
		return na < nb if na != nb else str(a.get("partner", "")) < str(b.get("partner", ""))


# Tie kinds by family, for the badge colour: pinned brass, feud cinnabar, enmity dark red, soft ties teal, debt amber.
const BADGE := {
	"feud": "#84191B",
	"enmity": "#6E2A22",
	"debt": "#8A6420",
	"master": "#6D5426",
	"disciple": "#6D5426",
	"kin": "#6D5426",
	"ket_nghia": "#6D5426",
	"dao_lu": "#6D5426",
	"companion": "#6D5426"
}
const BADGE_SOFT := "#2F5D58"


# A person card: the portrait medallion, the name link + mood row, who they are, and compact 1-line tie pills with
# clean secondary ink detail lines below.
func _card(
	parent: Control,
	node_name: String,
	id: String,
	name_text: String,
	d: Dictionary,
	badges: Array,
	att: int,
	medal: float
) -> PanelContainer:
	var card := _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 6.0, 2),
		node_name,
		true
	)
	card.focus_mode = Control.FOCUS_ALL
	var row := _UI.hbox(card, 8)
	row.add_child(
		Illustrated.medallion(PortraitPicker.texture_for(d.get("portrait", {})), medal, not bool(d.get("alive", true)))
	)
	var col := _UI.vbox(row, 2, "", true)
	var top_row := _UI.hbox(col, 8)
	var name := _UI.link(null, name_text + ("" if bool(d.get("alive", true)) else " †"))
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	LinkStyle.apply(name, "person", "friend" if att >= 30 else ("hostile" if att <= -30 else "neutral"), "paper")
	name.pressed.connect(func(): open_requested.emit("person", id, ""))
	name.accessibility_name = _t("ui.rel.open", {"p0": name_text})
	top_row.add_child(name)
	var mood_box := _UI.vbox(top_row, 2, "MoodBox")
	mood_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	mood_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var mood := _UI.lbl(
		mood_box,
		(
			"%s %+d" % [_t_dyn(str(d.get("band_word", ""))), att]
			+ ("" if bool(d.get("alive", true)) else " · " + _t("ui.outliner.died"))
		),
		0,
		_attitude_color(att),
		false,
		&"RowLabel",
		"AttitudeLabel"
	)
	mood.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mood.size_flags_horizontal = Control.SIZE_SHRINK_END
	mood_box.add_child(_make_attitude_bar(att))
	var who_flow := _UI.hflow(col, 4, 2, "WhoMeta")
	var realm_s: String = str(d.get("realm", ""))
	var sect_s: String = str(d.get("sect", ""))
	var place_s: String = str(d.get("place", ""))
	var has_prev_chip: bool = false
	if realm_s != "":
		var rchip := _UI.hbox(who_flow, 3)
		var ridx: int = _realm_index_from_row(d)
		if ridx >= 0:
			var rtex: Texture2D = UiSymbols.realm_tex(ridx)
			if rtex != null:
				var ric: TextureRect = _UI.tex_rect(
					rchip, rtex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "NpcRealmCrest"
				)
				ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rlbl := _UI.lbl(rchip, realm_s, 0, null, false, &"RowLabel")
		rlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		has_prev_chip = true
	var sect_display: String = sect_s if sect_s != "" else _t("ui.rank.loose_cultivator")
	if sect_display != "":
		var schip := _UI.hbox(who_flow, 3)
		if has_prev_chip:
			var dot1 := _UI.lbl(schip, "·", 0, Color(Illustrated.INK, 0.65), false, &"RowLabel")
			dot1.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if sect_s != "":
			var stex: Texture2D = UiSymbols.tex("sect")
			if stex != null:
				var sic: TextureRect = _UI.tex_rect(schip, stex, Vector2(14, 14))
				sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var slbl := _UI.lbl(schip, sect_display, 0, null, false, &"RowLabel")
		slbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		has_prev_chip = true
	if place_s != "":
		var pchip := _UI.hbox(who_flow, 3)
		if has_prev_chip:
			var dot2 := _UI.lbl(pchip, "·", 0, Color(Illustrated.INK, 0.65), false, &"RowLabel")
			dot2.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var ptex: Texture2D = UiSymbols.tex("win_places")
		if ptex != null:
			var pic: TextureRect = _UI.tex_rect(
				pchip, ptex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "NpcPlaceIcon"
			)
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var plbl := _UI.lbl(pchip, _t("ui.rel.at", {"p0": place_s}), 0, null, false, &"RowLabel")
		plbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not badges.is_empty():
		var simple_flow: HFlowContainer = null
		for b in badges:
			var detail: String = str(b[3]) if b.size() > 3 else ""
			var pill: PanelContainer = _badge_pill(str(b[0]), Color(str(b[1])), str(b[2]) if b.size() > 2 else "")
			if detail == "":
				if simple_flow == null:
					simple_flow = _UI.hflow(col, 4, 3)
				simple_flow.add_child(pill)
			else:
				simple_flow = null
				var block := _UI.vbox(col, 2)
				pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				block.add_child(pill)
				_UI.wlbl(block, detail, 0, Color(Illustrated.INK, 0.85), &"RowLabel", "BadgeDetail", true)
	return card


# A sleek 1-line status badge pill (never a tall multi-line brick).
func _badge_pill(text: String, bg: Color, icon_path: String) -> PanelContainer:
	var pill := _UI.panel(null, null, "BadgePill")
	var sb: StyleBoxFlat = Illustrated.recess(bg, Illustrated.BRASS_DIM, 1, 2.0, 3)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	pill.add_theme_stylebox_override("panel", sb)
	var pr := _UI.hbox(pill, 4)
	if icon_path != "":
		var ti := _UI.tex_rect(pr, Illustrated.tex(icon_path), Vector2(18, 18))
		ti.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.lbl(pr, text, 16, Illustrated.BONE)
	return pill


func _tie_row(t: Dictionary, parent: Control) -> void:
	var badges: Array = []
	var spoken: Array = []
	var tip_lines: Array = []
	for k in Array(t.get("kinds", [])):
		var kind_key: String = str(k.kind)
		var pill_words: Array = [kind_label(kind_key)]
		var detail_words: Array = []
		if kind_key == "feud":
			# Keep the crimson feud pill to a compact 1-line badge; put permanence, direction and inheritance in ink below.
			detail_words.append(_t("ui.rel.does_not_fade"))
		elif str(k.get("band", "")) != "":
			pill_words.append(_t_dyn(str(k.band)) + " " + band_pips(str(k.band)))  # GDD: 1-3 strokes, drawn as pips
		if str(k.get("direction", "")) != "":
			detail_words.append(_t_dyn(str(DIRECTIONS.get(str(k.direction), k.direction))))
		if bool(k.get("inherited", false)):
			detail_words.append(
				_t("ui.rel.inherited") + ((": " + str(k.cause)) if str(k.get("cause", "")) != "" else "")
			)
		var all_words: Array = pill_words + detail_words
		badges.append(
			[
				" · ".join(pill_words),
				BADGE.get(kind_key, BADGE_SOFT),
				kind_icon(kind_key, Dictionary(cfg.get("tie_kinds", {}))),
				" · ".join(detail_words)
			]
		)
		spoken.append(", ".join(all_words))
		tip_lines.append(
			(
				" · ".join(all_words)
				+ ((" — " + _t("ui.rel.strength", {"p0": int(k.strength)})) if int(k.get("strength", -1)) >= 0 else "")
				+ (
					(" — " + str(k.cause))
					if str(k.get("cause", "")) != "" and not bool(k.get("inherited", false))
					else ""
				)
			)
		)
	if str(t.get("favour", "")) != "":
		var fav_icon: String = UiSymbols.path("status_star")
		if fav_icon == "":
			fav_icon = UiSymbols.path("tie_debt")
		badges.append([_t("ui.rel.favour_owed", {"p0": str(t.favour)}), BADGE.debt, fav_icon, ""])
	var pid: String = str(t.partner_id)
	var card: PanelContainer = _card(
		parent, "Tie_" + pid, pid, str(t.partner), t, badges, int(t.get("attitude", 0)), 50.0 if compact else 56.0
	)
	var fav: Dictionary = t.get("favour_info", {})
	if not fav.is_empty():
		tip_lines.append(
			_t(
				"ui.rel.favour_owed_to_awaiting_call_in_presented_wi",
				{"p0": str(t.favour), "p1": int(fav.call_seasons)}
			)
		)
		tip_lines.append(
			_t(
				"ui.rel.refusing_it_is_a_slight_friend_or_enmity_pay",
				{
					"p0": int(fav.refuse_delta),
					"p1": int(fav.refuse_delta),
					"p2": HudReadouts.stones_text(float(fav.cost))
				}
			)
		)
	_UI.ctl(
		card,
		{
			"a11y": "%s, %s" % ["; ".join(spoken), str(t.partner)],
			"tip": {"id": pid, "title": str(t.partner), "fact": str(t.get("realm", "")), "lines": tip_lines}
		}
	)
	_rows.append([card, TextNorm.fold(str(t.partner))])


func _met_row(m: Dictionary, parent: Control) -> void:
	var pid: String = str(m.id)
	var card: PanelContainer = _card(
		parent, "Met_" + pid, pid, str(m.name), m, [], int(m.get("attitude", 0)), 42.0 if compact else 48.0
	)
	card.accessibility_name = "%s, %s" % [str(m.name), str(m.get("realm", ""))]
	_rows.append([card, TextNorm.fold(str(m.name))])


func _on_sort(i: int) -> void:
	_sort = SORTS[i]
	_rebuild()


func _on_chip(on: bool, g: String) -> void:
	if on:
		_groups_off.erase(g)
	else:
		_groups_off[g] = true
	_rebuild()


func _on_search(text: String) -> void:
	var q: String = TextNorm.fold(text.strip_edges())
	var hit: int = 0
	for r in _rows:
		var m: bool = q == "" or str(r[1]).contains(q)
		(r[0] as Control).modulate.a = 1.0 if m else 0.45
		hit += 1 if m else 0
	_count.text = "" if q == "" else _t("ui.inv.of_match", {"p0": hit, "p1": _rows.size()})
	_count.visible = _count.text != ""


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.is_pressed() and not ke.is_echo() and ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			_search.grab_focus()
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		NonCombatVfxFx.cleanup_vfx_in(self)
	elif what == NOTIFICATION_PREDELETE:
		NonCombatVfxFx.cleanup_vfx_in(self)
		for c in [_search, _count]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()
