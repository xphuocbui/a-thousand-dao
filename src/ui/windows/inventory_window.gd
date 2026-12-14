class_name InventoryWindow
extends GameWindow
## The inventory (design/ux/inventory.md) in the window host: a sticky header (linh thạch, gear slots, search, kind
## chips), one section per kind in a fixed order, item rows with the rarity word and colour, the item tooltip with the
## comparison first, and each item's verbs (equip with a slot chooser and a Replace confirm, unequip, nurture, eat or
## use with a confirm, read a manual, the element chooser a treasure may ask for). Built from [method GameQuery.inventory];
## the verbs are requested through [signal GameWindow.action_requested].
## Laid out as an inventory (weak-point review 2026-11-24: "a list, not an inventory"): on the left each kind is a
## parchment inset holding a grid of item tiles (painted icon in a frame of its rarity colour, the name under it, the
## count, a gold edge when equipped); on the right the Equipped panel lists each gear slot and what sits in it (empty
## slots as recessed sockets), and the Selected panel shows the chosen item large with its facts, the comparison and
## its verbs.

## ui_windows.json (rarity_words, inventory.kind_order).

const _RefiningWindow = preload("res://src/ui/windows/refining_window.gd")
## Warm Art Bible jade border for uncommon (rank 2) items on dark rosewood tiles/sockets (replaces neon green).
const TILE_UNCOMMON_JADE := Color("#2D8A64")
## +10% brighter warm bone ink for dark-rosewood inventory tile names so labels pop cleanly.
const TILE_NAME_BONE := Color("#F5E9CE")
const SORT_MODES := [
	["default", "ui.sort.default"],
	["rarity", "ui.sort.rarity"],
	["tier", "ui.sort.tier"],
	["value", "ui.sort.value"],
	["weight", "ui.sort.weight"],
]
const _KIND_L10N_KEYS := {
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
var cfg: Dictionary = {}

var _search := LineEdit.new()
var _count := Label.new()
var _sort_option := OptionButton.new()
var _sort_mode: String = "default"
var _chips_off: Dictionary = {}  # kind -> true while its chip is off (persists across opens)
var _expanded: String = ""  # the item id explicitly selected by the player
var _displayed_id: String = ""  # the item id currently shown in Selected (explicit or auto-selected first visible)
var _user_deselected: bool = false  # true after explicit Esc/toggle-off so auto-select stays off until re-open
var _chooser: String = ""  # "slot" or "element" while a chooser shows under the expanded row
var _armed: Dictionary = {}  # {verb, args, text}: the confirm row shown
var _elements: Array = []  # the element options a treasure asked for, with preview lines
var _rows: Dictionary = {}  # item id -> its row Button


## Window kind identifier for WindowHost routing (`"inventory"`).
func kind() -> String:
	return "inventory"


## Localized title for the Inventory window.
func window_title(_v: Dictionary) -> String:
	return _t("ui.beasts.inventory")


## Spacious layout pixel width reported to [WindowHost] so the left item grid and right Selected pane sit cleanly side-by-side.
func desired_width_px(viewport_w: float) -> float:
	if viewport_w >= 480.0 and viewport_w < 840.0:
		return clampf(viewport_w - 32.0, 340.0, 740.0)
	if compact or (viewport_w >= 480.0 and viewport_w < 1500.0):
		return clampf(viewport_w * 0.64, 720.0, 840.0)
	return clampf(viewport_w * 0.60, 780.0, 980.0)


## The expanded item id ("" when none), for tests.
func expanded() -> String:
	return _expanded


## The row button of [param item_id] (null when not shown), for tests.
func row_of(item_id: String) -> Button:
	return _rows.get(item_id)


## Returns the active inventory sort mode (`"default"`, `"rarity"`, `"tier"`, `"value"`, `"weight"`).
func sort_mode() -> String:
	return _sort_mode


## Sets the active inventory sort mode and rebuilds cleanly.
func set_sort_mode(mode: String) -> void:
	var normalized: String = "default"
	for spec in SORT_MODES:
		if str(spec[0]) == mode:
			normalized = mode
			break
	if _sort_mode == normalized:
		return
	_sort_mode = normalized
	_armed = {}
	_sync_sort_option()
	if not view.is_empty():
		_rebuild()


## A treasure asked for an element ([param options] from the session's use_item answer, [param lines] its preview):
## opens the element chooser under that item's row.
func ask_element(item_id: String, options: Array, lines: Array) -> void:
	_expanded = item_id
	_chooser = "element"
	_elements = []
	var off: int = 1 if lines.size() == options.size() + 1 else 0  # the session's preview: a header, then one line each
	for i in options.size():
		_elements.append(
			{"id": str(options[i]), "line": str(lines[i + off]) if i + off < lines.size() else str(options[i])}
		)
	_rebuild()


## Esc inside the window (inventory.md Interaction Map): the confirm, then the chooser, then the expanded row. Returns
## true when it did something (the window closes otherwise).
func cancel_inline() -> bool:
	if not _armed.is_empty():
		_armed = {}
	elif _chooser != "":
		_chooser = ""
	elif _expanded != "":
		var was: String = _expanded
		_expanded = ""
		_user_deselected = true
		_rebuild()
		if _rows.has(was):
			focus_later(_rows[was])  # back to the tile it came from
		return true
	else:
		return false
	_rebuild()
	return true


## Renders the inventory view from [param v], resetting pending confirmations.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	_armed = {}
	_user_deselected = false
	_chooser = "" if _chooser != "element" else _chooser
	_detach_keepers()
	super.show_view(v, section, is_locked)


## The search field, match count, and sort selector live across rebuilds (the typed text and focus stay):
## taken out of the header before the base class frees the header's children.
func _detach_keepers() -> void:
	for c in [_search, _count, _sort_option]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


func _sync_sort_option() -> void:
	if not is_instance_valid(_sort_option):
		return
	_sort_option.clear()
	var sel_idx: int = 0
	for i in SORT_MODES.size():
		var spec: Array = SORT_MODES[i]
		_sort_option.add_item(_t(str(spec[1])), i)
		if str(spec[0]) == _sort_mode:
			sel_idx = i
	_sort_option.select(sel_idx)


func _on_sort_selected(index: int) -> void:
	if index >= 0 and index < SORT_MODES.size():
		set_sort_mode(str(SORT_MODES[index][0]))


## Refreshes localized search chrome and inventory cards in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if is_instance_valid(_search):
		_search.placeholder_text = _t("ui.inv.search_items_ctrl_f")
		_search.accessibility_name = _t("ui.inv.search_items")
	_sync_sort_option()
	_armed = {}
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


func _open_slots() -> void:
	if _expanded == "" and _displayed_id != "":
		_expanded = _displayed_id
	_chooser = "slot"
	_rebuild()


func _confirm(verb: String, args: Array) -> void:
	if _armed.is_empty() or str(_armed.get("verb", "")) != verb or Array(_armed.get("args", [])) != args:
		return
	_armed = {}
	action_requested.emit(verb, args)


func _pick(verb: String, args: Array) -> void:
	_chooser = ""
	_elements = []
	action_requested.emit(verb, args)


## Returns the search bar when mounted and visible, or falls back to the base focus target.
func first_focus() -> Control:
	if _search.is_inside_tree() and _search.visible:
		return _search
	return super.first_focus()


## Clears expanded row, element chooser, confirmation state, and filter controls on session reset.
func reset_session() -> void:
	_expanded = ""
	_displayed_id = ""
	_user_deselected = false
	_sort_mode = "default"
	_chooser = ""
	_armed = {}
	_elements.clear()
	_rows.clear()
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	super.reset_session()


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	var keep: String = _search.text if is_instance_valid(_search) else ""
	_detach_keepers()
	super.show_view(view, "", locked)
	if is_instance_valid(_search):
		_search.text = keep
	scroll.set_deferred("scroll_vertical", y)


func _kind_label(k: String, raw_title: String = "") -> String:
	var tab_key: String = str(_KIND_L10N_KEYS.get(k, ""))
	if tab_key != "" and _loc() != null:
		return _t(tab_key)
	return _t_dyn(raw_title if raw_title != "" else _kind_title(k))


func _stones_label(formatted_amount: String) -> String:
	return _t("ui.inv.linh_thach", {"p0": formatted_amount})


func _build() -> void:
	var v: Dictionary = view
	_rows.clear()
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	add_theme_constant_override("separation", 2 if compact else 5)
	header.add_theme_constant_override("separation", 2 if compact else 5)
	_split_row.add_theme_constant_override("separation", 6 if compact else 10)
	var gear: Dictionary = v.get("gear", {})
	var top_row: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	top_row.add_theme_constant_override(&"separation", 8)
	var sfmt: String = str(v.get("spirit_stone_format", "plain"))
	var consigned_n: int = int(v.get("consigned_count", 0))
	var stones_txt: String = _stones_label(HudReadouts.format_stones(float(v.get("stones", 0)), sfmt))
	var gear_txt: String = _t(
		"ui.inv.gear_of_base_of_extra",
		{
			"p0": int(gear.get("base_used", 0)),
			"p1": int(gear.get("base_total", 0)),
			"p2": int(gear.get("extra_used", 0)),
			"p3": int(gear.get("extra_limit", 0))
		}
	)
	var consigned_txt: String = (
		("  ·  " + _t("ui.inv.consigned_0_wt", {"p0": consigned_n})) if consigned_n > 0 else ""
	)
	var top_spec: String = "{sym:linh_thach} %s  ·  {sym:win_inventory} %s%s" % [stones_txt, gear_txt, consigned_txt]
	var top: RichTextLabel = _UI.sym_rtxt(
		top_row, top_spec, 13 if compact else 15, true, true, "InventorySummary", true
	)
	_UI.ctl(
		top,
		{
			"mf": Control.MOUSE_FILTER_STOP,
			"fm": Control.FOCUS_ALL,
			"a11y": "%s · %s%s" % [stones_txt, gear_txt, consigned_txt],
			"tip":
			{"title": _t("ui.inv.gear_slots"), "summary": _t("ui.inv.base_slots_1_weapon_1_armour_2_rings_1_neckl")}
		}
	)
	if int(gear.get("unslotted", 0)) > 0:
		var uw := _UI.icon_pill(
			null,
			"badge_combat_jian",
			_t("ui.inv.unslotted", {"p0": int(gear.unslotted)}),
			Illustrated.CINNABAR,
			Illustrated.BRASS,
			Illustrated.BONE,
			12 if compact else 13,
			15 if compact else 16,
			"UnslottedBadge"
		)
		uw.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			uw,
			{"title": _t("ui.inv.unslotted_gear"), "summary": _t("ui.inv.equipped_pieces_beyond_your_extra_slot_limit")}
		)
		top_row.add_child(uw)
	# search + count + Sort selector (single compact row, zero 720p overflow, >= 148 px search floor per R-6)
	var search_row := _UI.hbox(header, 6, "SearchSortRow")
	_search.placeholder_text = _t("ui.inv.search_items_ctrl_f")
	_search.accessibility_name = _t("ui.inv.search_items")
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size = Vector2(156 if compact else 180, 26 if compact else 30)
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	search_row.add_child(_search)
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	search_row.add_child(_count)
	var sort_lbl := _UI.lbl(
		search_row, _t("ui.sort.label"), 12 if compact else 13, Illustrated.INK, false, &"", "SortLabel"
	)
	sort_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sort_option.name = "InventorySortOption"
	_sort_option.custom_minimum_size = Vector2(104 if compact else 124, 26 if compact else 30)
	_sort_option.size_flags_horizontal = Control.SIZE_SHRINK_END
	_sort_option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.style_sort_option(_sort_option, compact, 12 if compact else 13)
	_UI.ctl(
		_sort_option,
		{
			"a11y": _t("ui.sort.tooltip_title"),
			"tip": {"title": _t("ui.sort.tooltip_title"), "summary": _t("ui.sort.tooltip_summary")},
		}
	)
	if not _sort_option.item_selected.is_connected(_on_sort_selected):
		_sort_option.item_selected.connect(_on_sort_selected)
	_sync_sort_option()
	search_row.add_child(_sort_option)
	var items: Array = Array(v.get("items", []))
	var chips := _UI.hflow(header, 4 if compact else 5, 3 if compact else 4, "CategoryChips")
	var chip_icon_px: int = 13 if compact else 14
	var chip_icon_sep: int = 3 if compact else 4
	var present: Dictionary = {}
	for it in items:
		present[_display_kind(it)] = true
	var all_active: bool = _chips_off.is_empty()
	if present.size() > 1:
		var all := _UI.btn(chips, "", _show_all, "Chip_all")
		all.text = _t("ui.inv.all")
		all.accessibility_name = _t("ui.inv.show_all_kinds") + (", " + _t("ui.dao_do.selected") if all_active else "")
		_set_btn_icon(all, "win_inventory", chip_icon_px, chip_icon_sep)
		_style_chip_button(all, all_active, compact)
	for pair in _kind_order():
		if not present.has(str(pair[0])):
			continue
		var chip := Button.new()
		var k: String = str(pair[0])
		chip.name = "Chip_" + k
		chip.toggle_mode = true
		chip.text = _kind_label(k, str(pair[1]))
		var shown: bool = not _chips_off.has(k)
		chip.button_pressed = shown
		var chip_active: bool = shown and (not all_active or present.size() <= 1)
		_set_btn_icon(chip, _kind_icon_id(k), chip_icon_px, chip_icon_sep)
		_style_chip_button(chip, chip_active, compact)
		chip.modulate.a = 1.0 if shown else 0.6
		chip.accessibility_name = "%s, %s" % [chip.text, _t("ui.menu.shown") if shown else _t("ui.inv.hidden")]
		chip.toggled.connect(_on_chip.bind(k))
		chips.add_child(chip)
	_g = Illustrated.ground(body, 3 if compact else 8)
	if compact and _g.get_parent() is PanelContainer:
		(_g.get_parent() as PanelContainer).add_theme_stylebox_override(
			"panel", Illustrated.box(Illustrated.GROUND, Illustrated.BRASS_DIM, 1, 3.0, 3)
		)
	var left: VBoxContainer = _g
	# Keep a clean side-by-side split at BOTH 1600x900/1080p and 1280x720 (compact), locking _side_scroll so Selected
	# never expands past its share or crushes its actions against the right edge.
	use_side(330 if compact else 370)
	_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_side_scroll.size_flags_horizontal = Control.SIZE_FILL
	var right: VBoxContainer = Illustrated.ground(side, 3 if compact else 8)
	if compact and right.get_parent() is PanelContainer:
		(right.get_parent() as PanelContainer).add_theme_stylebox_override(
			"panel", Illustrated.box(Illustrated.GROUND, Illustrated.BRASS_DIM, 1, 3.0, 3)
		)
	_into = left
	if items.is_empty():
		line(_t("ui.inv.you_carry_nothing_yet"), left)
	# Pre-group and sort visible sections in display order so Selected can auto-select the first visible item on open.
	var visible_sections: Array = []
	var first_visible_item: Dictionary = {}
	for pair in _kind_order():
		var k: String = str(pair[0])
		if _chips_off.has(k):
			continue
		var of_kind: Array = items.filter(func(x): return _display_kind(x) == k)
		if of_kind.is_empty():
			continue
		_sort_items(of_kind)
		if first_visible_item.is_empty():
			first_visible_item = of_kind[0]
		visible_sections.append({"key": k, "title": str(pair[1]), "items": of_kind})
	# Selected first (compact at 720p so Equipped also fits visibly right below it), Equipped under it
	_detail_box = Illustrated.inset(right, _t("ui.focus.selected"), true, "badge_star_dao")
	_detail_box.name = "Selected"
	if compact:
		_detail_box.add_theme_constant_override("separation", 3)
		if _detail_box.get_parent() is PanelContainer:
			var sel_sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 5.0, 2)
			sel_sb.content_margin_top = 4.0
			sel_sb.content_margin_bottom = 4.0
			(_detail_box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sel_sb)
		var sel_rule: Control = _detail_box.find_child("FiligreeRule", true, false) as Control
		if sel_rule != null:
			sel_rule.custom_minimum_size.y = 4.0
	var picked: Dictionary = {}
	if _expanded != "":
		for sec_info in visible_sections:
			for it in Array(sec_info.items):
				if str(it.id) == _expanded:
					picked = it
					break
			if not picked.is_empty():
				break
		if picked.is_empty():
			_expanded = ""
			_armed = {}
			_chooser = ""
	if picked.is_empty() and not _user_deselected and not first_visible_item.is_empty():
		picked = first_visible_item
	_displayed_id = str(picked.get("id", ""))
	if picked.is_empty():
		line(_t("ui.inv.select_an_item_to_see_it_and_what_you_can_do"), _detail_box)
	else:
		_build_detail(picked)
	for sec_info in visible_sections:
		var k: String = str(sec_info.key)
		var of_kind: Array = sec_info.items as Array
		var sec: VBoxContainer = section_in(
			left, k, "%s (%d)" % [_kind_label(k, str(sec_info.title)), of_kind.size()], true, _kind_icon_id(k)
		)
		if compact:
			sec.add_theme_constant_override("separation", 2)
			if sec.get_parent() is PanelContainer:
				var sec_sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 4.0, 2)
				sec_sb.content_margin_top = 2.0
				sec_sb.content_margin_bottom = 3.0
				(sec.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sec_sb)
			var srule: Control = sec.find_child("FiligreeRule", true, false) as Control
			if srule != null:
				srule.custom_minimum_size.y = 4.0
		var ws_cfg: Dictionary = _section_workshop_button(k)
		if not ws_cfg.is_empty():
			var hdr_row: HBoxContainer = sec.find_child("SectionHeader_" + k, false, false) as HBoxContainer
			if hdr_row == null and sec.get_child_count() > 0:
				var h0: Control = sec.get_child(0) as Control
				sec.remove_child(h0)
				hdr_row = _UI.hbox(sec, 6, "SectionHeader_" + k, true)
				hdr_row.add_child(h0)
				sec.move_child(hdr_row, 0)
			var target_kind: String = str(ws_cfg["kind"])
			var target_sub: String = str(ws_cfg["subject"])
			var target_sec: String = str(ws_cfg["section"])
			var ws_btn: Button = _UI.btn(
				hdr_row if hdr_row != null else sec,
				_t(str(ws_cfg["label_key"])),
				func(): open_requested.emit(target_kind, target_sub, target_sec),
				str(ws_cfg["btn_name"]),
				&"",
				Vector2.ZERO,
				{
					"title": _t(str(ws_cfg["tip_title_key"])),
					"summary": _t(str(ws_cfg["tip_summary_key"]))
				},
				false,
				11 if compact else 12
			)
			ws_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_set_btn_icon(ws_btn, str(ws_cfg["icon"]), 13 if compact else 14)
		_into = _UI.hflow(sec, 5 if compact else 8, 4 if compact else 8, "Grid_" + k)
		for it in of_kind:
			_item_row(it)
	_build_equipped(right)
	bar.add_theme_constant_override(&"separation", 6)
	var char_btn: Button = bar_open(_t("ui.map.character"), "character")
	_style_carved_footer_btn(char_btn, compact)
	_set_btn_icon(char_btn, "win_character", 14 if compact else 15)
	_on_search(_search.text)


## Carved rosewood plaque style for bottom footer navigation button (`Character ›`) matching SectWindow (>= 4.5:1 contrast).
static func _style_carved_footer_btn(b: Button, is_compact: bool = false) -> void:
	if b == null:
		return
	b.theme_type_variation = &""
	var norm := _UI.sb(
		Color("#2A1A12"),
		Color("#A88647"),
		1,
		3,
		9.0 if is_compact else 11.0,
		3.0 if is_compact else 4.0,
		1,
		Color(0.06, 0.03, 0.02, 0.32)
	)
	var hov := _UI.sb_dup(norm, Color("#3D2619"), Color("#E8C166"))
	var prs := _UI.sb_dup(norm, Color("#1D120C"), Illustrated.BRASS)
	var dis := _UI.sb_dup(norm, Color("#241710"), Illustrated.SEPIA)
	dis.shadow_size = 0
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		true,
		{
			"c": Color("#F2E5C6"),
			"h": Color("#FFF6DF"),
			"f": Color("#F2E5C6"),
			"p": Color("#E8C166"),
			"hp": Color("#E8C166"),
			"d": Color("#B8A586"),
		},
		12 if is_compact else 13
	)


## Styles a category filter chip via [method WindowUiHelpers.style_active_tab] with compact padding
## and a crisp 2 px antique-brass (#C9A25A) active border when selected.
static func _style_chip_button(b: Button, active: bool, is_compact: bool = false) -> void:
	_UI.style_active_tab(b, active, true)
	var pad_x: float = 6.0 if is_compact else 8.0
	var pad_y: float = 2.0 if is_compact else 3.0
	b.add_theme_font_size_override(&"font_size", 12 if is_compact else 13)
	b.custom_minimum_size = Vector2(0.0, 24.0 if is_compact else 28.0)
	for st_name in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var sb_existing: StyleBox = b.get_theme_stylebox(st_name)
		if sb_existing is StyleBoxFlat:
			var sb_copy: StyleBoxFlat = sb_existing.duplicate() as StyleBoxFlat
			sb_copy.content_margin_left = pad_x
			sb_copy.content_margin_right = pad_x
			sb_copy.content_margin_top = pad_y
			sb_copy.content_margin_bottom = pad_y
			if st_name in [&"normal", &"pressed", &"hover_pressed"]:
				if active:
					sb_copy.border_color = Illustrated.BRASS
					sb_copy.set_border_width_all(2)
				else:
					sb_copy.border_color = Color("#7A5E36")
					sb_copy.set_border_width_all(1)
			b.add_theme_stylebox_override(st_name, sb_copy)


static func _section_workshop_button(section_key: String) -> Dictionary:
	match section_key:
		"talisman":
			return {
				"btn_name": "OpenWorkshopBtn",
				"label_key": "ui.inv.open_workshop",
				"tip_title_key": "ui.abode.talisman_workshop",
				"tip_summary_key": "ui.inv.open_the_talisman_workshop_to_draw_talismans",
				"icon": "building:talisman_hall",
				"kind": "talismans",
				"subject": "return:inventory",
				"section": "",
			}
		"artifact_blueprint":
			return {
				"btn_name": "OpenRefiningBtn",
				"label_key": "ui.inv.open_refining",
				"tip_title_key": "ui.inv.open_refining",
				"tip_summary_key": "ui.inv.open_refining_tip",
				"icon": "building:artifact_forge",
				"kind": "refining",
				"subject": "tab:0|return:inventory",
				"section": "",
			}
		"material":
			return {
				"btn_name": "OpenRefiningMatBtn",
				"label_key": "ui.inv.open_refining",
				"tip_title_key": "ui.inv.open_refining",
				"tip_summary_key": "ui.inv.open_refining_tip",
				"icon": "building:artifact_forge",
				"kind": "refining",
				"subject": "tab:0|return:inventory",
				"section": "",
			}
		"herb":
			return {
				"btn_name": "OpenAbodeBtn",
				"label_key": "ui.inv.open_abode",
				"tip_title_key": "ui.inv.open_abode",
				"tip_summary_key": "ui.inv.open_abode_tip",
				"icon": "building:alchemy_hall",
				"kind": "abode",
				"subject": "",
				"section": "alchemy",
			}
		"beast_egg":
			return {
				"btn_name": "OpenBeastsBtn",
				"label_key": "ui.inv.open_beasts",
				"tip_title_key": "ui.inv.open_beasts",
				"tip_summary_key": "ui.inv.open_beasts_tip",
				"icon": "win_beasts",
				"kind": "beasts",
				"subject": "",
				"section": "",
			}
		"insect_brood":
			return {
				"btn_name": "OpenBeastsBroodBtn",
				"label_key": "ui.inv.open_beasts",
				"tip_title_key": "ui.inv.open_beasts",
				"tip_summary_key": "ui.inv.open_beasts_tip",
				"icon": "insect:thiet_khai",
				"kind": "beasts",
				"subject": "",
				"section": "",
			}
	return {}


static func _item_tier_score(it: Dictionary) -> int:
	for k in ["tier", "grade", "quality", "tier_hint"]:
		if it.has(k):
			return int(it.get(k, 0))
	var card_v: Variant = it.get("card", null)
	if card_v is Dictionary:
		var hdr: Variant = (card_v as Dictionary).get("header", null)
		if hdr is Dictionary:
			for hk in ["tier", "grade", "quality"]:
				if (hdr as Dictionary).has(hk):
					return int((hdr as Dictionary).get(hk, 0))
	return int(it.get("rarity", 0))


static func _item_value_score(it: Dictionary) -> float:
	for k in ["value", "base_value", "v_appraised", "price", "reserve"]:
		if it.has(k) and float(it.get(k, 0.0)) > 0.0:
			return float(it.get(k, 0.0))
	var card_v: Variant = it.get("card", null)
	if card_v is Dictionary:
		var cd: Dictionary = card_v as Dictionary
		if cd.has("value") and float(cd.get("value", 0.0)) > 0.0:
			return float(cd.get("value", 0.0))
		var hdr: Variant = cd.get("header", null)
		if hdr is Dictionary and (hdr as Dictionary).has("value"):
			return float((hdr as Dictionary).get("value", 0.0))
	return 0.0


static func _item_weight_score(it: Dictionary) -> float:
	if bool(it.get("consigned", false)):
		return 0.0
	if it.has("carried_wt"):
		return float(it.get("carried_wt", 0.0))
	if it.has("weight"):
		return float(it.get("weight", 0.0))
	if it.has("weight_unit"):
		return float(it.get("weight_unit", 0.0)) * float(maxi(1, int(it.get("qty", 1))))
	return float(maxi(1, int(it.get("qty", 1))))


func _sort_items(arr: Array) -> void:
	var mode: String = _sort_mode
	arr.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			match mode:
				"rarity":
					var ra: int = int(a.get("rarity", 0))
					var rb: int = int(b.get("rarity", 0))
					if ra != rb:
						return ra > rb
					var ta: int = _item_tier_score(a)
					var tb: int = _item_tier_score(b)
					if ta != tb:
						return ta > tb
				"tier":
					var ta: int = _item_tier_score(a)
					var tb: int = _item_tier_score(b)
					if ta != tb:
						return ta > tb
					var ra: int = int(a.get("rarity", 0))
					var rb: int = int(b.get("rarity", 0))
					if ra != rb:
						return ra > rb
				"value":
					var va: float = _item_value_score(a)
					var vb: float = _item_value_score(b)
					if not is_equal_approx(va, vb):
						return va > vb
					var ra: int = int(a.get("rarity", 0))
					var rb: int = int(b.get("rarity", 0))
					if ra != rb:
						return ra > rb
				"weight":
					var wa: float = _item_weight_score(a)
					var wb: float = _item_weight_score(b)
					if not is_equal_approx(wa, wb):
						return wa < wb
					var ra: int = int(a.get("rarity", 0))
					var rb: int = int(b.get("rarity", 0))
					if ra != rb:
						return ra > rb
				_:
					if bool(a.get("equipped", false)) != bool(b.get("equipped", false)):
						return bool(a.get("equipped", false))
					if int(a.get("rarity", 0)) != int(b.get("rarity", 0)):
						return int(a.get("rarity", 0)) > int(b.get("rarity", 0))
			var na: String = str(a.get("name", ""))
			var nb: String = str(b.get("name", ""))
			if na != nb:
				return na < nb
			return str(a.get("id", "")) < str(b.get("id", ""))
	)


## Attaches a crisp square painted symbol icon to [param b] via [UiSymbols] without distorting aspect ratio.
static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 5) -> void:
	if sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)
		b.add_theme_constant_override(&"h_separation", sep)


## Maps an inventory display kind slug to its canonical painted [UiSymbols] domain art ID (R-2: zero `sym_*` stickers).
static func _kind_icon_id(k: String) -> String:
	match k:
		"artifact":
			return "item:artifact_phi_kiem"
		"cong_phap":
			return "item:cong_phap_kim"
		"diagram_manual":
			return "item:diagram_manual"
		"artifact_blueprint":
			return "building:artifact_forge"
		"pill":
			return "item:pill_tu_khi_dan"
		"treasure":
			return "item:treasure_dao_an"
		"talisman", "talisman_pattern":
			return "item:talisman_pha_canh"
		"beast_egg":
			return "win_beasts"
		"insect_brood":
			return "insect:thiet_khai"
		"herb":
			return "item:herb_hoa_linh_chi"
		"material":
			return "good:class_ore1"
	return "win_inventory"


## Maps an equipment slot slug to its painted empty-socket [UiSymbols] icon ID (R-2).
static func _slot_icon_id(slot_key: String) -> String:
	match slot_key:
		"weapon":
			return "badge_combat_jian"
		"armour":
			return "item:artifact_giap"
		"ward", "guard", "extra":
			return "ward:golden_bell"
		"ring":
			return "item:artifact_nhan"
		"necklace":
			return "item:artifact_ngoc_boi"
		"talisman":
			return "item:talisman_pha_canh"
	return "badge_combat_jian"


## Maps an inventory item verb ID to its painted button [UiSymbols] icon ID (R-2: zero `sym_*` / `status_*` stickers).
static func _verb_icon_id(verb_id: String) -> String:
	match verb_id:
		"equip":
			return "badge_combat_jian"
		"unequip":
			return "badge_lock_brass"
		"attune_natal", "nurture":
			return "badge_star_dao"
		"upgrade_temper", "learn_blueprint":
			return "building:artifact_forge"
		"learn_talisman_pattern":
			return "item:talisman_pha_canh"
		"learn":
			return "item:cong_phap_kim"
		"use_item":
			return "item:pill_tu_khi_dan"
		"hatch_beast":
			return "win_beasts"
		"hatch_insect":
			return "insect:thiet_khai"
		"discard_bound":
			return "badge_lock_brass"
	return ""


## Decorates a `·`-separated stat/fact line with Vic3/EU5 inline icons and jade/cinnabar delta colouring.
static func _decorate_stat_line(raw: String, font_size: int) -> String:
	var parts: PackedStringArray = raw.split(" · ")
	if parts.size() <= 1:
		return UiSymbols.auto_decorate_line(raw, font_size, true)
	var out: PackedStringArray = PackedStringArray()
	for part in parts:
		var seg: String = part.strip_edges()
		if seg != "":
			out.append(UiSymbols.auto_decorate_line(seg, font_size, true))
	return "  ·  ".join(out)


## Themed brass-and-cinnabar warning pill with a painted vermilion seal medallion (zero `status_*` stickers or raw `[!]`).
static func _warning_badge(text: String = "") -> PanelContainer:
	if text != "":
		return _UI.icon_pill(
			null, "badge_lock_brass", text, Illustrated.CINNABAR, Illustrated.BRASS, Illustrated.BONE, 13, 16
		)
	var pill := PanelContainer.new()
	var sb := _UI.sb(Illustrated.CINNABAR, Illustrated.BRASS, 1, 3, 4.0, 2.0)
	_UI.ctl(pill, {"sb": sb, "sfv": Control.SIZE_SHRINK_CENTER, "a11y": "Warning"})
	var warn_tex: Texture2D = UiSymbols.ornament_tex("seal_vermilion")
	if warn_tex == null:
		warn_tex = UiSymbols.tex("badge_lock_brass")
	if warn_tex != null:
		var ic := _UI.tex_rect(pill, warn_tex, Vector2(16, 16))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pill


var _g: VBoxContainer = null  # the wood ground of this build
var _into: Control = null  # the kind's tile grid the tiles go into (the Selected panel while its verbs build)
var _detail_box: VBoxContainer = null  # the Selected panel


# The Equipped panel: each gear slot in a compact 2-column grid (Weapon | Armour, Ring | Necklace, Extra) so all
# sockets sit cleanly above the fold at both 1080p and 720p with zero bottom clipping.
func _build_equipped(parent: Control) -> void:
	var box: VBoxContainer = Illustrated.inset(parent, _t("ui.barter.equipped"), true, "win_character")
	box.add_theme_constant_override("separation", 2 if compact else 4)
	box.get_parent().name = "Equipped"
	if compact and box.get_parent() is PanelContainer:
		var eq_sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 5.0, 2)
		eq_sb.content_margin_top = 3.0
		eq_sb.content_margin_bottom = 4.0
		(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", eq_sb)
		var erule: Control = box.find_child("FiligreeRule", true, false) as Control
		if erule != null:
			erule.custom_minimum_size.y = 4.0
	var sock_px: int = 28 if compact else 38
	var etch_px: int = 16 if compact else 22
	var etch_col := Color(0.50, 0.39, 0.26, 0.55)
	var grid: GridContainer = Illustrated.grid(box, 2, 5 if compact else 7)
	grid.name = "EquippedSlotsGrid"
	grid.add_theme_constant_override("v_separation", 4 if compact else 6)
	for sl in Array(view.get("slots", [])):
		var sl_key: String = str(sl.slot)
		var cell := _UI.vbox(grid, 2, "SlotCell_" + sl_key, true)
		var l := _UI.lbl(cell, _t_dyn(sl_key).capitalize(), 11 if compact else 12, null, false, &"RowLabel")
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sockets_flow := _UI.hflow(cell, 4, 4)
		sockets_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var held: Array = Array(sl.get("items", []))
		var empty_tex: Texture2D = UiSymbols.tex(_slot_icon_id(sl_key))
		for i in maxi(int(sl.get("size", 0)), held.size()):
			if i < held.size():
				var h: Dictionary = held[i]
				var b := _UI.btn(
					null, "", Callable(), "Socket_%s_%d" % [sl_key, i], &"", Vector2(sock_px, sock_px)
				)
				b.icon = _icon_tex(str(h.get("icon", "")))
				b.expand_icon = true
				b.add_theme_stylebox_override(
					"normal",
					Illustrated.box(Color("#3D2B1D"), _rarity_colour(int(h.get("rarity", 1)), "wood"), 2, 2.0, 3)
				)
				b.accessibility_name = "%s: %s" % [l.text, str(h.name)]
				var h_card: Variant = h.get("card")
				if h_card is Dictionary and not (h_card as Dictionary).is_empty():
					TooltipLayer.set_tip(
						b, {"id": str(h.id), "title": str(h.name), "icon": str(h.get("icon", "")), "item_card": h_card}
					)
				else:
					TooltipLayer.set_tip(b, {"title": str(h.name), "fact": l.text})
				var hid: String = str(h.id)
				b.pressed.connect(_toggle_row.bind(hid))
				sockets_flow.add_child(b)
			else:
				var empty := _UI.panel(sockets_flow, Illustrated.box(Color("#C9B890"), Illustrated.BRASS_DIM, 1, 0.0, 3))
				empty.custom_minimum_size = Vector2(sock_px, sock_px)
				empty.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				if empty_tex != null:
					var etch := _UI.tex_rect(
						empty, empty_tex, Vector2(etch_px, etch_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SocketEtch"
					)
					etch.modulate = etch_col
					etch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
					etch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					etch.mouse_filter = Control.MOUSE_FILTER_IGNORE
				TooltipLayer.set_tip(empty, {"title": l.text, "summary": _t("ui.inv.empty_equip_a_piece_that_fits_it")})
	var gear: Dictionary = view.get("gear", {})
	var unslotted_cnt: int = int(gear.get("unslotted", 0))
	if unslotted_cnt > 0:
		var wrow := _UI.hbox(null, 6)
		wrow.add_child(_warning_badge())
		var wl := _UI.lbl(wrow, "", 0, null, false, &"", "UnslottedWarning")
		wl.text = (
			_t("ui.inv.n_1_equipped_piece_unslotted_it_adds_nothing")
			if unslotted_cnt == 1
			else _t("ui.inv.equipped_pieces_unslotted_they_add_nothing_u", {"p0": unslotted_cnt})
		)
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_UI.ctl(wl, {"sfh": Control.SIZE_EXPAND_FILL, "fs": 14})
		box.add_child(wrow)


# The Selected panel: the item large, its name in its rarity colour, kind and rarity in words, its facts and text, the
# comparison, then its verbs (in compact 720p mode, verbs sit right below stats and above flavor text so actions stay
# visible above the fold without scrolling).
func _build_detail(it: Dictionary) -> void:
	var card: Variant = it.get("card")
	if card is Dictionary and not (card as Dictionary).is_empty():
		var cd: Dictionary = card as Dictionary
		_detail_box.add_child(
			ItemCardView.build_header(cd, 0.0, compact, _icon_tex(str(it.get("icon", ""))), null, true, false, _loc())
		)
		var cmp: Dictionary = cd.get("compare", {}) if cd.get("compare") is Dictionary else {}
		if not cmp.is_empty():
			_detail_box.add_child(ItemCardView.build_compare(cmp, 0.0, compact, false, _loc()))
		_build_talisman_detail_extras(it)
		_into = _detail_box
		_verbs(it)
		var body_col := _UI.vbox(null, 4 if compact else 5, "ItemCardBody", true)
		ItemCardView.populate_body(body_col, cd, 0.0, compact, false, false, _loc())
		if body_col.get_child_count() > 0:
			_UI.rule(_detail_box, Color(Illustrated.BRASS_DIM, 0.70), 1.0, "VerbsDivider")
			_detail_box.add_child(body_col)
		else:
			body_col.free()
		var footer: Control = ItemCardView.build_footer(cd, 0.0, compact, false, _loc())
		if footer != null:
			_detail_box.add_child(footer)
		return
	var top := _UI.hbox(_detail_box, 6 if compact else 10)
	var frame := _UI.panel(top, Illustrated.box(Color("#3D2B1D"), _rarity_colour(int(it.rarity), "wood"), 3, 2.0, 3))
	var fpx: int = 52 if compact else 80
	_UI.ctl(frame, {"min": Vector2(fpx, fpx), "sfv": Control.SIZE_SHRINK_BEGIN})
	var ic := TextureRect.new()
	ic.texture = _icon_tex(str(it.get("icon", "")))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	frame.add_child(ic)
	var col := _UI.vbox(top, 1 if compact else 2, "", true)
	var n := _UI.lbl(null, str(it.name), 0, null, false, &"HeadingLabel")
	if compact:
		n.add_theme_font_size_override("font_size", 15)
		n.add_theme_constant_override("line_spacing", -2)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.add_theme_color_override("font_color", _rarity_colour(int(it.rarity), "paper"))
	col.add_child(n)
	var k_txt: String = (
		"%s · %s" % [_kind_label(_display_kind(it), _kind_title(str(it.kind))), rarity_word(int(it.rarity))]
		+ (
			(
				" · "
				+ (
					_t("ui.inv.unslotted_adds_nothing")
					if str(it.get("slot", "")) == "unslotted"
					else _t("ui.inv.equipped", {"p0": _t_dyn(str(it.slot))})
				)
			)
			if bool(it.get("equipped", false))
			else ""
		)
	)
	var k := _UI.wlbl(col, k_txt, 12 if compact else 0, null, &"RowLabel")
	if compact:
		k.add_theme_constant_override("line_spacing", -2)
	var fact_fs: int = 13 if compact else 14
	var fact_raw: String = str(it.get("fact", ""))
	if fact_raw != "":
		var fl: RichTextLabel = _UI.rtxt(
			col, _decorate_stat_line(fact_raw, fact_fs), fact_fs, Illustrated.INK, true, "ItemFact", true
		)
		fl.theme_type_variation = &"PaperRichText"
	var item_val: float = float(it.get("value", it.get("base_value", 0)))
	if item_val > 0.0 and not fact_raw.to_lower().contains("lt") and not fact_raw.to_lower().contains("linh thạch"):
		var sfmt_d: String = str(view.get("spirit_stone_format", "plain"))
		var val_txt: String = "{sym:linh_thach} %s" % _stones_label(HudReadouts.format_stones(item_val, sfmt_d))
		var vl: RichTextLabel = _UI.rtxt(
			col, UiSymbols.expand(val_txt, 12 if compact else 13, true), 12 if compact else 13, Illustrated.GILT, true, "ItemValue", true
		)
		vl.theme_type_variation = &"PaperRichText"
	if bool(it.get("is_natal", false)):
		var nat_s: int = int(it.get("natal_seasons", 0))
		var nat_pct: float = float(it.get("natal_bonus_pct", 0.0))
		var nat_paused: bool = bool(it.get("natal_paused", false))
		var nat_spec: String = (
			"{sym:badge_star_dao} {gold:%s} · %s · {good:+%.1f%% ATK/DEF}%s"
			% [
				_t("ui.inv.natal_treasure"),
				_RefiningWindow.format_natal_tenure(nat_s),
				nat_pct,
				(" ({bad:%s})" % _t("ui.inv.natal_paused")) if nat_paused else ""
			]
		)
		_UI.sym_rtxt(_detail_box, nat_spec, 12 if compact else 13, true, true, "ItemNatalBond", true)
	var cmp_fs: int = 13 if compact else 14
	if compact:
		for c in Array(it.get("compare", [])):
			var d: float = float(c.mine) - float(c.equipped)
			var cmp_txt: String = (
				"%s %s %s  (%s %s)"
				% [
					str(c.label),
					num(float(c.mine)),
					("▲ +" + num(d)) if d > 0.0 else (("▼ " + num(d)) if d < 0.0 else "="),
					_t("ui.inv.vs"),
					str(c.against)
				]
			)
			var cl: RichTextLabel = _UI.rtxt(
				_detail_box, UiSymbols.auto_decorate_line(cmp_txt, cmp_fs, true), cmp_fs, Illustrated.INK, true, "", true
			)
			cl.theme_type_variation = &"PaperRichText"
		_build_talisman_detail_extras(it)
		_into = _detail_box
		_verbs(it)
		if str(it.get("text", "")) != "":
			var tl := _UI.wlbl(_detail_box, str(it.text), 13, null, &"", "FlavorText")
			tl.add_theme_constant_override("line_spacing", -1)
	else:
		if str(it.get("text", "")) != "":
			_UI.wlbl(_detail_box, str(it.text), 0, null, &"", "FlavorText")
		for c in Array(it.get("compare", [])):
			var d: float = float(c.mine) - float(c.equipped)
			var cmp_txt: String = (
				"%s %s %s  (%s %s)"
				% [
					str(c.label),
					num(float(c.mine)),
					("▲ +" + num(d)) if d > 0.0 else (("▼ " + num(d)) if d < 0.0 else "="),
					_t("ui.inv.vs"),
					str(c.against)
				]
			)
			var cl: RichTextLabel = _UI.rtxt(
				_detail_box, UiSymbols.auto_decorate_line(cmp_txt, cmp_fs, true), cmp_fs, Illustrated.INK, true, "", true
			)
			cl.theme_type_variation = &"PaperRichText"
		_build_talisman_detail_extras(it)
		_into = _detail_box
		_verbs(it)


func _rarity_colour(r: int, surface: String = "paper") -> Color:
	if surface == "wood" and r == 2:
		return TILE_UNCOMMON_JADE
	var st: Dictionary = LinkStyle.style_of("item", str(r), surface)
	return st.colour if st.colour is Color else Illustrated.BRASS


static func _rarity_gem_tex() -> Texture2D:
	return UiSymbols.tex("badge_star_dao")


func _icon_tex(path: String) -> Texture2D:
	var t: Texture2D = Illustrated.tex(path)
	return t if t != null else PlaceholderArt.texture()


func _kind_order() -> Array:
	return Array(
		cfg.get("inventory", {}).get(
			"kind_order",
			[
				["artifact", "Pháp bảo"],
				["cong_phap", "Công pháp"],
				["diagram_manual", "Trận đồ"],
				["artifact_blueprint", "Đồ phổ"],
				["pill", "Đan dược"],
				["treasure", "Bảo vật"],
				["talisman", "Phù lục"],
				["beast_egg", "Trứng Linh Thú"],
				["insect_brood", "Trùng Noãn"],
				["herb", "Linh thảo"],
				["material", "Tài liệu"]
			]
		)
	)


## Enriches a pure-peek [method GameQuery.inventory] view with [method GameQuery.beasts] data (ADR-0006):
## adds [code]hatch_beast[/code] to [code]beast_egg[/code] items and [code]hatch_insect[/code] to
## [code]insect_brood[/code] items with dynamic colony start counts, slot checks, and Cap #17 warnings.
static func enrich_from_beasts(inv_view: Dictionary, beasts_view: Dictionary) -> Dictionary:
	if inv_view.is_empty():
		return inv_view
	var out: Dictionary = inv_view.duplicate(true)
	var cap: Dictionary = Dictionary(beasts_view.get("capacity", beasts_view.get("caps", {})))
	var guard: Dictionary = Dictionary(beasts_view.get("guard", {}))
	var pt_status: String = str(guard.get("playthrough_status", beasts_view.get("phase", "active")))
	var life_over: bool = bool(guard.get("life_over", false))
	var locked_ev: bool = bool(guard.get("event_waiting", beasts_view.get("event_waiting", false)))
	var focus_low: bool = bool(guard.get("focus_low", not bool(beasts_view.get("can_timed_action", true))))
	var beast_used: int = int(cap.get("beast_used", cap.get("beast_total", 0)))
	var beast_max: int = int(cap.get("beast_total", cap.get("beast_total_max", 2)))
	var colony_used: int = int(cap.get("colony_used", cap.get("colony_slots", 0)))
	var colony_max: int = int(cap.get("colony_total", cap.get("colony_slots_max", 1)))
	var has_cap17: bool = bool(cap.get("has_cap17", false))
	var active_count: int = 0
	for raw_b in Array(beasts_view.get("beasts", [])):
		if (
			raw_b is Dictionary
			and not bool((raw_b as Dictionary).get("dead", false))
			and bool((raw_b as Dictionary).get("active_in_combat", false))
		):
			active_count += 1
	var active_max: int = 1 if has_cap17 else maxi(1, beast_max)
	var start_counts: Dictionary = Dictionary(beasts_view.get("brood_start_counts", {}))
	for raw_it in Array(out.get("items", [])):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if bool(it.get("consigned", false)):
			it["verbs"] = []
			continue
		var k: String = str(it.get("kind", ""))
		if k == "beast_egg":
			var why: String = ""
			if life_over or pt_status in ["succession", "ended"]:
				why = "Unavailable in %s mode" % pt_status
			elif locked_ev:
				why = "Resolve pending event first (locked)"
			elif focus_low:
				why = "Not enough season focus remaining (< 50%)"
			elif beast_used >= beast_max and beast_max > 0:
				why = "Beast roster full (%d/%d)" % [beast_used, beast_max]
			var verbs: Array = Array(it.get("verbs", [])).filter(
				func(x): return str((x as Dictionary).get("id", "")) != "hatch_beast"
			)
			verbs.insert(
				0,
				{
					"id": "hatch_beast",
					"label": "Hatch… (1 season)",
					"reason": why,
					"has_cap17": has_cap17,
					"active_full": active_count >= active_max,
					"active_max": active_max
				}
			)
			it["verbs"] = verbs
		elif k == "insect_brood":
			var why: String = ""
			if life_over or pt_status in ["succession", "ended"]:
				why = "Unavailable in %s mode" % pt_status
			elif locked_ev:
				why = "Resolve pending event first (locked)"
			elif focus_low:
				why = "Not enough season focus remaining (< 50%)"
			elif colony_used >= colony_max and colony_max > 0:
				why = "Colony slots full (%d/%d)" % [colony_used, colony_max]
			var sp_id: String = str(it.get("species_id", it.get("insect_species_id", "")))
			var scount: int = int(it.get("start_count", start_counts.get(sp_id, 40)))
			var verbs: Array = Array(it.get("verbs", [])).filter(
				func(x): return str((x as Dictionary).get("id", "")) != "hatch_insect"
			)
			verbs.insert(
				0,
				{
					"id": "hatch_insect",
					"label": "Hatch Colony… (1 season)",
					"reason": why,
					"start_count": scount,
					"has_cap17": has_cap17
				}
			)
			it["verbs"] = verbs
	return out


## Enriches a pure-peek [method GameQuery.inventory] view with [method GameQuery.refining_view] data (ADR-0006):
## adds Natal status, bound/unique flags, Blueprint learn verbs, Upgrade/Temper & Attune Natal deep-links,
## Discard / Relinquish guards, and displaces_natal flags without touching simulation state.
static func enrich_from_refining(inv_view: Dictionary, ref_view: Dictionary) -> Dictionary:
	if inv_view.is_empty():
		return inv_view
	var out: Dictionary = inv_view.duplicate(true)
	if ref_view.is_empty():
		return out
	out["refining_ready"] = true
	out["refining_locks"] = Dictionary(ref_view.get("locks", {})).duplicate(true)
	var natal: Dictionary = Dictionary(ref_view.get("natal", {})).duplicate(true)
	out["natal"] = natal
	var natal_id: String = str(natal.get("natal_item_id", ""))
	var natal_seasons: int = int(natal.get("natal_seasons", 0))
	var natal_paused: bool = bool(natal.get("natal_paused", false))
	var natal_pct: float = float(natal.get("natal_bonus_pct", 0.0))
	var ref_arts: Dictionary = {}
	for raw_a in Array(ref_view.get("artifacts", [])):
		if raw_a is Dictionary:
			ref_arts[str((raw_a as Dictionary).get("item_id", ""))] = raw_a
	var ref_bps: Dictionary = {}
	for raw_b in Array(ref_view.get("blueprint_items", [])):
		if raw_b is Dictionary:
			ref_bps[str((raw_b as Dictionary).get("item_id", ""))] = raw_b

	# Map equipped slot -> item_id so Replace confirms know if the displaced item is natal_item_id.
	var slot_holders: Dictionary = {}
	for raw_sl in Array(out.get("slots", [])):
		if raw_sl is Dictionary:
			var sl_k: String = str((raw_sl as Dictionary).get("slot", ""))
			var sl_ids: Array = []
			for raw_h in Array((raw_sl as Dictionary).get("items", [])):
				if raw_h is Dictionary:
					sl_ids.append(str((raw_h as Dictionary).get("id", "")))
			slot_holders[sl_k] = sl_ids
	for raw_it in Array(out.get("items", [])):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if bool(it.get("consigned", false)):
			it["verbs"] = []
			continue
		var iid: String = str(it.get("id", ""))
		var k: String = str(it.get("kind", ""))
		if k == "artifact":
			var ra: Dictionary = Dictionary(ref_arts.get(iid, {}))
			var is_nat: bool = bool(ra.get("is_natal", iid == natal_id and natal_id != ""))
			var is_bnd: bool = bool(ra.get("bound", it.get("bound", false)))
			var is_unq: bool = bool(ra.get("unique", it.get("unique", false)))
			var can_disc: bool = bool(ra.get("can_discard", false))
			var rkey: String = str(ra.get("refusal_key", ""))
			it["bound"] = is_bnd
			it["unique"] = is_unq
			it["is_natal"] = is_nat
			it["natal_seasons"] = natal_seasons if is_nat else 0
			it["natal_paused"] = natal_paused if is_nat else false
			it["natal_bonus_pct"] = natal_pct if is_nat else 0.0
			it["can_discard"] = can_disc
			it["refusal_key"] = rkey
			if it.get("card") is Dictionary and (it["card"] as Dictionary).get("header") is Dictionary:
				(it["card"]["header"] as Dictionary)["is_natal"] = is_nat
				(it["card"]["header"] as Dictionary)["natal_paused"] = natal_paused if is_nat else false
			# Replace legacy "nurture" with "attune_natal", add "upgrade_temper" & conditional "discard_bound"
			var new_verbs: Array = []
			for raw_vb in Array(it.get("verbs", [])):
				if not (raw_vb is Dictionary):
					continue
				var vb: Dictionary = raw_vb as Dictionary
				if str(vb.get("id", "")) == "nurture":
					new_verbs.append({"id": "attune_natal", "label": "Attune Natal… (1 season)", "reason": ""})
				else:
					new_verbs.append(vb)
			new_verbs.append({"id": "upgrade_temper", "label": "Upgrade / Temper…", "reason": ""})
			if is_bnd:
				var disc_reason: String = ""
				if rkey == "err.refining.active_quest_target":
					disc_reason = "Required by active quest"
				elif not can_disc:
					disc_reason = "Cannot discard quest token"
				new_verbs.append({"id": "discard_bound", "label": "Discard / Relinquish", "reason": disc_reason})
			it["verbs"] = new_verbs
			# Detect whether any fitting slot would displace the Natal Treasure
			var disp_nat: Dictionary = {}
			var disp: Dictionary = Dictionary(it.get("displaces", {}))
			for sl_name in disp:
				var ids_in_slot: Array = Array(slot_holders.get(str(sl_name), []))
				if natal_id != "" and not ids_in_slot.is_empty() and str(ids_in_slot[0]) == natal_id:
					disp_nat[str(sl_name)] = true
			it["displaces_natal"] = disp_nat
		elif k == "artifact_blueprint":
			var rb: Dictionary = Dictionary(ref_bps.get(iid, {}))
			var is_kn: bool = bool(rb.get("known", it.get("known", false)))
			var is_val: bool = bool(rb.get("valid", true))
			var bp_why: String = ""
			if not is_val:
				bp_why = "Unavailable blueprint"
			elif is_kn:
				bp_why = "Already known"
			it["known"] = is_kn
			it["fact"] = "blueprint · grade %d%s" % [int(rb.get("grade", 1)), " · known" if is_kn else ""]
			it["verbs"] = [{"id": "learn_blueprint", "label": "Learn Blueprint", "reason": bp_why}]
	return out


## Groups `talisman_pattern` items into `"talisman"` (`Phù lục`) and `storage` items into `"treasure"` (`Bảo vật`).
static func _display_kind(it: Dictionary) -> String:
	var k: String = str(it.get("kind", ""))
	if k == "talisman_pattern":
		return "talisman"
	if k == "storage":
		return "treasure"
	return k


## Enriches a pure-peek [method GameQuery.inventory] view with [method GameQuery.talismans] and
## [method GameQuery.talisman_pouch] data (ADR-0006): adds exact role badges (never "used automatically"),
## 0-season `learn_talisman_pattern` verbs, `🔒 Reserved (Sealing)` flags, and `AC-TG-26` capped-offer notes.
static func enrich_from_talismans(
	inv_view: Dictionary, tal_view: Dictionary, pouch_view: Dictionary = {}
) -> Dictionary:
	if inv_view.is_empty():
		return inv_view
	var out: Dictionary = inv_view.duplicate(true)
	if not pouch_view.is_empty():
		out["talisman_pouch"] = pouch_view.duplicate(true)
	if tal_view.is_empty():
		return out
	var raw_job: Variant = tal_view.get("sealing_job", {})
	var job: Dictionary = raw_job as Dictionary if raw_job is Dictionary else {}
	out["talisman_sealing_job"] = job.duplicate(true)
	var reserved_ids: Dictionary = {}
	if bool(job.get("active", false)):
		for raw_rid in Array(job.get("reserved_material_ids", job.get("reserved_items", []))):
			reserved_ids[str(raw_rid)] = true
		var core_id: String = str(job.get("core_item_id", ""))
		if core_id != "":
			reserved_ids[core_id] = true
	var known_patterns: Dictionary = {}
	for raw_kp in Array(tal_view.get("known_patterns", [])):
		known_patterns[str(raw_kp)] = true
	var tpl_by_id: Dictionary = {}
	for raw_t in Array(tal_view.get("templates", [])):
		if raw_t is Dictionary:
			var td: Dictionary = raw_t as Dictionary
			var tid: String = str(td.get("id", ""))
			tpl_by_id[tid] = td
			if bool(td.get("known", false)) or bool(td.get("pattern_known", false)):
				known_patterns[tid] = true
	for raw_it in Array(out.get("items", [])):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if bool(it.get("consigned", false)):
			it["verbs"] = []
			continue
		var iid: String = str(it.get("id", ""))
		var k: String = str(it.get("kind", ""))
		if reserved_ids.has(iid) or bool(it.get("reserved_sealing", false)):
			it["reserved_sealing"] = true
			it["sellable"] = false
		if k == "talisman" or k == "talisman_pattern":
			var tmpl: String = str(it.get("template", it.get("pattern_id", "")))
			var td: Dictionary = Dictionary(tpl_by_id.get(tmpl, {}))
			if not td.is_empty() and str(it.get("category", "")) == "":
				it["category"] = str(td.get("category", ""))
			var is_pb: bool = bool(it.get("is_phu_bao", false)) or tmpl == "phu_bao"
			it["is_phu_bao"] = is_pb
			var role_badge: String = ItemCardView.talisman_role_badge(it, pouch_view)
			it["role_badge"] = role_badge
			var fact_s: String = str(it.get("fact", ""))
			if fact_s.to_lower().contains("used automatically"):
				it["fact"] = role_badge
			if is_pb:
				var chg: int = int(it.get("charges", 3))
				var max_c: int = maxi(1, int(it.get("max_charges", 3)))
				it["charges"] = chg
				it["max_charges"] = max_c
				var base_val: int = int(it.get("base_value", it.get("value", 0)))
				var ratio: float = float(chg) / float(max_c)
				if chg < max_c:
					var cap_txt: String = (
						"AC-TG-26 capped resale preview: %d/%d charges (%.0f%% scale%s)."
						% [
							chg,
							max_c,
							ratio * 100.0,
							(" · ~%d linh thạch" % roundi(float(base_val) * ratio)) if base_val > 0 else ""
						]
					)
					it["capped_offer_note"] = cap_txt
				else:
					it["capped_offer_note"] = (
						"AC-TG-26 resale preview: full %d/%d charges (100%% offer scale)." % [chg, max_c]
					)
			if k == "talisman_pattern":
				var is_kn: bool = bool(it.get("known", false)) or known_patterns.has(tmpl)
				it["known"] = is_kn
				var p_verbs: Array = Array(it.get("verbs", [])).filter(
					func(x): return str((x as Dictionary).get("id", "")) != "learn_talisman_pattern"
				)
				p_verbs.insert(
					0, {"id": "learn_talisman_pattern", "label": "Learn Pattern", "reason": "Known" if is_kn else ""}
				)
				it["verbs"] = p_verbs
	return out


func _build_talisman_detail_extras(it: Dictionary) -> void:
	if bool(it.get("consigned", false)):
		var sfmt: String = str(view.get("spirit_stone_format", "plain"))
		var cbox := _UI.panel(
			_detail_box, Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 1, 6.0, 2), "SelectedConsignedNotice"
		)
		var cl := Label.new()
		var place_nm: String = str(it.get("place_name", it.get("place_id", "")))
		var res_str: String = HudReadouts.format_stones(float(it.get("reserve", 0)), sfmt)
		var fee_str: String = HudReadouts.format_stones(float(it.get("reserved_listing_fee", 0)), sfmt)
		cl.text = _t(
			"ui.inv.consigned_at_0_wt_carried_reserve_escrow_rea", {"p0": place_nm, "p1": res_str, "p2": fee_str}
		)
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_UI.ctl(cl, {"fs": 14, "fc": Illustrated.BONE})
		cbox.add_child(cl)
	var k: String = str(it.get("kind", ""))
	if bool(it.get("reserved_sealing", false)):
		var rbox := _UI.panel(
			_detail_box, Illustrated.box(Color("#2E1D12"), Color("#C98A28"), 1, 5.0, 2), "SelectedReservedSealing"
		)
		_UI.wlbl(rbox, _t("ui.inv.locked_reserved_sealing_unsellable_while_an"), 12, Color("#F4E5C0"))
	if not (k in ["talisman", "talisman_pattern"]):
		return
	var pouch: Dictionary = Dictionary(view.get("talisman_pouch", {}))
	var role: String = str(it.get("role_badge", ""))
	if role == "" or role.to_lower().contains("used automatically"):
		role = ItemCardView.talisman_role_badge(it, pouch)
	var badge_row := _UI.hflow(null, 6, -1, "TalismanRoleRow")
	var role_pill := _UI.panel(
		badge_row, Illustrated.box(Color("#241811"), Color("#B08D57"), 1, 5.0, 2), "TalismanRoleBadge"
	)
	_UI.lbl(role_pill, role, 12, Color("#F4E5C0"))
	if k == "talisman_pattern" and bool(it.get("known", false)):
		var kn_pill := _UI.panel(
			badge_row, Illustrated.box(Color("#2E2822"), Color("#8E867B"), 1, 5.0, 2), "SelectedPatternKnownBadge"
		)
		_UI.lbl(kn_pill, _t("ui.char.known_2"), 12, Color("#CFC8BD"))
	_detail_box.add_child(badge_row)
	var is_pb: bool = bool(it.get("is_phu_bao", false)) or str(it.get("template", "")) == "phu_bao"
	if is_pb:
		var chg: int = int(it.get("charges", 3))
		var max_c: int = maxi(1, int(it.get("max_charges", 3)))
		# `● ● ○` + `2/3` charge pips live in the Selected detail pane ONLY (never on inset cards).
		var pips: HBoxContainer = ItemCardView.make_phu_bao_pips_row(chg, max_c, compact)
		pips.name = "SelectedPhuBaoPips"
		_detail_box.add_child(pips)
		var offer_txt: String = str(it.get("capped_offer_note", ""))
		if offer_txt == "":
			var ratio: float = float(chg) / float(max_c)
			offer_txt = _t(
				"ui.inv.ac_tg_26_resale_preview_charges_capped_offer",
				{"p0": chg, "p1": max_c, "p2": "%.0f" % (ratio * 100.0)}
			)
		var note_r: RichTextLabel = _UI.rtxt(
			_detail_box,
			UiSymbols.auto_decorate_line(offer_txt, 12, true),
			12,
			Color(Illustrated.INK, 0.84),
			true,
			"PhuBaoCappedOfferNote",
			true
		)
		note_r.theme_type_variation = &"PaperRichText"


## The rarity word of rank [param r] (item-database.md Formulas A; ui_windows.json rarity_words).
func rarity_word(r: int) -> String:
	return str(cfg.get("rarity_words", {}).get(str(r), "r%d" % r))


static func _make_tile_seal_badge(
	node_name: String, sym_id: String, border_col: Color, a11y_text: String, icon_px: float = 16.0
) -> PanelContainer:
	var plate := _UI.panel(null, _UI.sb(Color(0.043, 0.051, 0.063, 0.90), border_col, 1, 3, 2.0, 2.0), node_name)
	_UI.ctl(
		plate,
		{
			"mf": Control.MOUSE_FILTER_IGNORE,
			"sfh": Control.SIZE_SHRINK_BEGIN,
			"sfv": Control.SIZE_SHRINK_BEGIN,
			"a11y": a11y_text
		}
	)
	var tex: Texture2D = UiSymbols.tex(sym_id)
	if tex == null:
		tex = UiSymbols.tex("badge_star_dao")
	if tex != null:
		var ic := _UI.tex_rect(
			plate, tex, Vector2(icon_px, icon_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, node_name + "Icon"
		)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return plate


func _item_row(it: Dictionary) -> void:
	var marks: Array = []
	var unslotted: bool = str(it.get("slot", "")) == "unslotted"
	var natal_block: Dictionary = Dictionary(view.get("natal", {}))
	var natal_id_v: String = str(natal_block.get("natal_item_id", ""))
	var is_natal: bool = bool(it.get("is_natal", false)) or (natal_id_v != "" and str(it.id) == natal_id_v)
	var natal_paused: bool = bool(it.get("natal_paused", natal_block.get("natal_paused", false))) if is_natal else false
	var is_consigned: bool = bool(it.get("consigned", false))
	var is_equipped: bool = bool(it.get("equipped", false))
	if is_consigned:
		marks.append(_t("ui.inv.consigned_0_wt_2"))
	if is_natal:
		marks.append("Natal Treasure (%s)" % ("Paused — unslotted" if natal_paused else "Active"))
	if unslotted:
		marks.append(_t("ui.inv.unslotted_adds_nothing"))
	elif is_equipped:
		marks.append("[%s]" % _t_dyn(str(it.slot)))
	var iid: String = str(it.id)
	var name_s: String = str(it.name)
	var k_it: String = str(it.get("kind", ""))
	var is_tal_card: bool = k_it in ["talisman", "talisman_pattern"]
	var is_pb_card: bool = (
		is_tal_card and (bool(it.get("is_phu_bao", false)) or str(it.get("template", "")) == "phu_bao")
	)
	var is_reserved_sealing: bool = bool(it.get("reserved_sealing", false))
	var is_known_pattern: bool = k_it == "talisman_pattern" and bool(it.get("known", false))
	var r_rank: int = int(it.get("rarity", 1))
	# Talismans inset cards follow §8/AC-3 on desktop (116×132, 64 px icon); compact 720p tightens slightly to prevent mid-row clipping.
	var tile_sz: Vector2 = (
		(Vector2(110, 96) if compact else Vector2(116, 132))
		if is_tal_card
		else (Vector2(128, 82) if compact else Vector2(142, 120))
	)
	var b := _UI.btn(null, "", Callable(), "Item_" + iid, &"", tile_sz)
	var rc: Color = _rarity_colour(r_rank, "wood")
	var is_shown_sel: bool = _displayed_id != "" and _displayed_id == iid
	var edge: Color = Color("#E3B860") if is_equipped else rc
	var w: int = 3 if is_equipped or is_shown_sel else 2
	var card_bg: Color = Color("#261911") if is_tal_card else Color("#362519")
	var hover_bg: Color = Color("#38261A") if is_tal_card else Color("#473121")
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb: StyleBoxFlat = Illustrated.box(
			card_bg if st != "hover" else hover_bg, edge if not is_shown_sel else Color("#F4D28A"), w, 4.0, 3
		)
		if r_rank >= 2 and not is_equipped and not is_shown_sel:
			sb.border_width_top = 3
		b.add_theme_stylebox_override(st, sb)
	var col := _UI.vbox(b, 1 if compact else 2)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 4 if compact else 5
	col.offset_right = -4 if compact else -5
	col.offset_top = 2 if compact else 5
	col.offset_bottom = -2 if compact else -4
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ipx: int = (44 if compact else 64) if is_tal_card else (44 if compact else 52)
	var socket_pad: float = 1.0 if compact else 2.0
	var socket_sb: StyleBoxFlat = Illustrated.recess(Color("#4A3525"), Color(rc, 0.65), 1, socket_pad, 3)
	var socket := _UI.panel(col, socket_sb, "ItemIconSocket")
	_UI.ctl(socket, {"sfh": Control.SIZE_SHRINK_CENTER, "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var pic := _UI.tex_rect(
		socket, _icon_tex(str(it.get("icon", ""))), Vector2(ipx, ipx), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ItemIcon"
	)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = (
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if not PlaceholderArt.is_placeholder(pic.texture)
		else TextureRect.STRETCH_TILE
	)
	_UI.ctl(pic, {"sfh": Control.SIZE_SHRINK_CENTER, "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var nm := _UI.wlbl(col, name_s, 0, null, &"", "ItemName", true)
	_UI.ctl(
		nm,
		{"halign": HORIZONTAL_ALIGNMENT_CENTER, "valign": VERTICAL_ALIGNMENT_CENTER, "sfv": Control.SIZE_EXPAND_FILL}
	)
	var tile_fs: int = (
		12 if (compact or is_tal_card) else (12 if name_s.length() > 44 else (13 if name_s.length() > 28 else 14))
	)
	nm.max_lines_visible = 2
	_UI.ctl(nm, {"clip": true, "overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "fc": TILE_NAME_BONE, "fs": tile_fs})
	nm.add_theme_constant_override("line_spacing", -2)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var disp_kind_lbl: String = _kind_label(_display_kind(it), _kind_title(str(it.kind)))
	_UI.ctl(
		b,
		{
			"a11y":
			(
				"%s, %s, %s, %s%s"
				% [
					str(it.name),
					disp_kind_lbl,
					rarity_word(r_rank),
					str(it.get("fact", "")),
					(", " + ", ".join(marks)) if not marks.is_empty() else ""
				]
			),
			"tip": _item_tip(it)
		}
	)
	b.pressed.connect(_toggle_row.bind(iid))
	b.set_meta(
		&"search",
		TextNorm.fold(str(it.name) + " " + _kind_title(str(it.kind)) + " " + disp_kind_lbl + " " + rarity_word(r_rank))
	)
	b.set_meta(&"text", str(it.get("text", "")))
	b.gui_input.connect(_row_input.bind(b))
	# Micro-signals capped strictly at <= 2 per tile so icons stay clean and scannable.
	var tile_signals: int = 0
	var top_right_used: bool = false
	var top_left_used: bool = false
	if unslotted:
		var wb := _warning_badge()
		wb.name = "UnslottedPill"
		wb.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		wb.offset_top = 4
		wb.offset_right = -4
		wb.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		wb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for ch in wb.get_children():
			if ch is Control:
				(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(wb)
		tile_signals += 1
		top_right_used = true
	elif is_pb_card or int(it.get("qty", 1)) > 1:  # crisp near-black numeral plate (16 px outlined on talisman cards; NO pips on cards)
		var qbox := _UI.panel(null, null, "PhuBaoCardNumeral" if is_pb_card else "QtyBadge")
		var qsb := _UI.sb(Color(0.043, 0.051, 0.063, 0.92), Color("#1E2227"), 1, 2, 4, 0)
		qbox.add_theme_stylebox_override(&"panel", qsb)
		qbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		qbox.offset_top = 4
		qbox.offset_right = -4
		qbox.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		qbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var q := Label.new()
		q.text = (
			"%d/%d" % [int(it.get("charges", 3)), maxi(1, int(it.get("max_charges", 3)))]
			if is_pb_card
			else "×%d" % int(it.qty)
		)
		q.add_theme_color_override("font_color", Color("#F4F1E8"))
		if is_tal_card:
			q.add_theme_font_size_override("font_size", 16)
			q.add_theme_constant_override("outline_size", 2)
			q.add_theme_color_override("font_outline_color", Color("#0B0D10"))
		else:
			q.add_theme_font_size_override("font_size", 12)
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE
		qbox.add_child(q)
		b.add_child(qbox)
		tile_signals += 1
		top_right_used = true
	if is_natal and tile_signals < 2:
		# Painted 16x16 Natal Seal icon badge (preserves NatalBadgePlate node name without raw "BM" text stamp)
		var nplate: PanelContainer = _make_tile_seal_badge(
			"NatalBadgePlate",
			"badge_lock_brass" if natal_paused else "badge_star_dao",
			Color("#DB686A") if natal_paused else Illustrated.BRASS,
			_t("ui.item_card.natal_a11y_paused") if natal_paused else _t("ui.item_card.natal_a11y_active"),
			16.0
		)
		nplate.set_meta(&"natal_paused", natal_paused)
		b.add_child(nplate)
		if not top_right_used:
			nplate.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			nplate.offset_top += 4
			nplate.offset_bottom += 4
			nplate.offset_left -= 4
			nplate.offset_right -= 4
			nplate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			top_right_used = true
		else:
			nplate.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			nplate.offset_left += 4
			nplate.offset_right += 4
			nplate.offset_top += 4
			nplate.offset_bottom += 4
			top_left_used = true
		tile_signals += 1
	elif is_equipped and not top_right_used and tile_signals < 2:
		var eplate: PanelContainer = _make_tile_seal_badge(
			"EquippedSealBadge",
			"medal_rank_1_gold",
			Illustrated.BRASS,
			_t("ui.inv.equipped", {"p0": _t_dyn(str(it.get("slot", "")))}),
			16.0
		)
		b.add_child(eplate)
		eplate.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		eplate.offset_top += 4
		eplate.offset_bottom += 4
		eplate.offset_left -= 4
		eplate.offset_right -= 4
		eplate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		tile_signals += 1
		top_right_used = true
	if tile_signals < 2 and not top_left_used:
		if is_consigned:
			var cplate := _UI.panel(b, Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 1, 3.0, 2), "ConsignedBadge")
			cplate.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			cplate.offset_left = 4
			cplate.offset_top = 4
			cplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var clbl := _UI.lbl(cplate, _t("ui.inv.consigned_0_wt_3"), 11, Illustrated.BONE)
			clbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile_signals += 1
			top_left_used = true
		elif is_reserved_sealing:
			var rplate := _UI.panel(
				b, Illustrated.box(Color(0.11, 0.08, 0.05, 0.94), Color("#C98A28"), 1, 2.0, 2), "ReservedSealingBadge"
			)
			rplate.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			rplate.offset_left = 4
			rplate.offset_top = 4
			rplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var rl := _UI.lbl(rplate, _t("ui.inv.locked_reserved_sealing"), 10, Color("#F4E5C0"))
			rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile_signals += 1
			top_left_used = true
		elif is_known_pattern:
			var kplate := _UI.panel(b, Illustrated.box(Color("#2E2822"), Color("#8E867B"), 1, 3.0, 2), "KnownBadge")
			kplate.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			kplate.offset_left = 4
			kplate.offset_top = 4
			kplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var kl := _UI.lbl(kplate, _t("ui.char.known_2"), 11, Color("#CFC8BD"))
			kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile_signals += 1
			top_left_used = true
		elif r_rank >= 2:
			var rgem_tex: Texture2D = _rarity_gem_tex()
			if rgem_tex != null:
				var rpip := _UI.tex_rect(
					b, rgem_tex, Vector2(12, 12), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "RarityCornerPip"
				)
				rpip.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
				rpip.offset_left = 4
				rpip.offset_top = 4
				rpip.offset_right = 16
				rpip.offset_bottom = 16
				rpip.modulate = Color.WHITE.lerp(rc, 0.55)
				rpip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				tile_signals += 1
				top_left_used = true
	_into.add_child(b)
	_rows[iid] = b


func _kind_title(k: String) -> String:
	for pair in _kind_order():
		if str(pair[0]) == k:
			return str(pair[1])
	return k


## The item tooltip (Item tooltip pattern): rich BG3 item card when [code]it.card[/code] is present, else legacy lines.
func _item_tip(it: Dictionary) -> Dictionary:
	var card: Variant = it.get("card")
	if card is Dictionary and not (card as Dictionary).is_empty():
		return {
			"id": str(it.id),
			"title": "%s (%s)" % [str(it.name), rarity_word(int(it.rarity))],
			"icon": str(it.get("icon", "")),
			"item_card": card
		}
	var lines: Array = []
	for c in Array(it.get("compare", [])):
		var d: float = float(c.mine) - float(c.equipped)
		lines.append(
			(
				"%s %s %s  (%s %s)"
				% [
					str(c.label),
					num(float(c.mine)),
					("▲ +" + num(d)) if d > 0.0 else (("▼ " + num(d)) if d < 0.0 else "="),
					_t("ui.inv.vs"),
					str(c.against)
				]
			)
		)
	var tip: Dictionary = {
		"id": str(it.id),
		"title": "%s  (%s)" % [str(it.name), rarity_word(int(it.rarity))],
		"fact": str(it.get("fact", "")),
		"summary": str(it.get("text", "")),
		"lines": lines
	}
	var lore: String = ItemCardView.resolve_item_lore(it, _loc())
	if lore != "":
		tip["lore"] = lore
	return tip


func _row_input(event: InputEvent, b: Button) -> void:
	if (
		event is InputEventKey
		and event.is_pressed()
		and (event as InputEventKey).ctrl_pressed
		and (event as InputEventKey).physical_keycode == KEY_C
	):
		DisplayServer.clipboard_set(str(b.get_meta(&"text", b.text)))
		show_reply([_t("ui.inv.copied_the_item_text")])
		b.accept_event()


func _toggle_row(item_id: String) -> void:
	if _expanded == item_id:
		_expanded = ""
		_user_deselected = true
	else:
		_expanded = item_id
		_user_deselected = false
	_chooser = ""
	_armed = {}
	_rebuild()
	# opened: focus its first usable verb in the Selected panel (keyboard and gamepad reach the verbs at once; Esc
	# closes it and focus returns to the tile); closed: back to the tile
	var first: Button = null
	if _expanded != "" and _detail_box != null:
		for b in _detail_box.find_children("*", "Button", true, false):
			if not (b as Button).disabled:
				first = b
				break
	if first != null:
		focus_later(first)
	elif _rows.has(item_id):
		focus_later(_rows[item_id])


func _verbs(it: Dictionary) -> void:
	var box := _UI.vbox(null, -1, "Verbs")
	if compact:
		box.add_theme_constant_override("separation", 3)
	_into.add_child(box)
	# Always wrap verbs in HFlowContainer (both desktop and compact) so long verb lists never stretch the side pane!
	var row: HFlowContainer = _UI.hflow(box, 4 if compact else 6, 4 if compact else 5)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var verbs: Array = Array(it.get("verbs", []))
	var is_consigned: bool = bool(it.get("consigned", false))
	var is_tal_item: bool = str(it.get("kind", "")) in ["talisman", "talisman_pattern"]
	if is_consigned:
		_UI.wlbl(box, _t("ui.inv.read_only_consigned_lot_0_wt_carried"), 0, null, &"", "ConsignedReadOnlyNote")
		return
	if verbs.is_empty() and not is_tal_item:
		_UI.wlbl(box, "    " + _t("ui.inv.crafting_uses_this_the_crafting_screens"))
	var iid: String = str(it.id)
	var ref_locks: Dictionary = Dictionary(view.get("refining_locks", {}))
	var focus_share: float = float(ref_locks.get("focus_yield_share", 1.0))
	var low_focus: bool = (
		focus_share < 0.50 - 1e-6
		or (ref_locks.has("can_timed_action") and not bool(ref_locks.get("can_timed_action", true)) and not locked)
	)
	var natal_d: Dictionary = Dictionary(view.get("natal", {}))
	var natal_id: String = str(natal_d.get("natal_item_id", ""))
	var natal_seasons: int = int(it.get("natal_seasons", natal_d.get("natal_seasons", 0)))
	var natal_pct: float = float(it.get("natal_bonus_pct", natal_d.get("natal_bonus_pct", 0.0)))
	for vb in verbs:
		var reason: String = str(vb.get("reason", ""))
		var b: Button
		var vid: String = str(vb.id)
		match vid:
			"equip":
				b = _verb_button(_t_dyn(str(vb.label)), row, reason)
				b.name = "Verb_equip"
				b.pressed.connect(_open_slots)
			"unequip":
				b = _verb_button(_t_dyn(str(vb.label)), row, reason)
				b.name = "Verb_unequip"
				var unq_guard: Dictionary = _RefiningWindow.check_outbound_item_guard(
					it, natal_id, natal_seasons, natal_pct, "unequip"
				)
				if bool(unq_guard.get("needs_confirm", false)):
					b.pressed.connect(_arm.bind("unequip", [iid], str(unq_guard.confirm_text)))
				else:
					b.pressed.connect(func(): action_requested.emit("unequip", [iid]))
			"attune_natal":
				var nat_why: String = reason
				if locked:
					nat_why = "Resolve pending event first (locked)"
				elif low_focus and nat_why == "":
					nat_why = "Not enough season focus remaining (< 50%)"
				b = _verb_button(_t_dyn(str(vb.label)), row, nat_why)
				b.name = "Verb_attune_natal"
				b.pressed.connect(func(): open_requested.emit("refining", "tab:3|item:" + iid + "|return:map", ""))
			"upgrade_temper":
				b = _verb_button(_t_dyn(str(vb.label)), row, reason, false)
				b.name = "Verb_upgrade_temper"
				b.pressed.connect(func(): open_requested.emit("refining", "tab:2|item:" + iid + "|return:map", ""))
			"learn_blueprint":
				# 0-season free action: locked on event_waiting ONLY; stays enabled at < 50% focus!
				b = _verb_button(_t_dyn(str(vb.label)), row, reason)
				b.name = "Verb_learn_blueprint"
				b.pressed.connect(func(): action_requested.emit("learn_blueprint", [iid]))
			"learn_talisman_pattern":
				# 0-season free action: locked under Look-only lock ONLY; disabled as "Known" on duplicates.
				var is_kn_pat: bool = bool(it.get("known", false))
				var pat_why: String = "Known" if is_kn_pat else reason
				b = _verb_button(_t_dyn(str(vb.label)), row, pat_why)
				b.name = "Verb_learn_talisman_pattern"
				b.pressed.connect(func(): action_requested.emit("learn_talisman_pattern", [{"item_id": iid}]))
			"discard_bound":
				# 0-season, 0-LT discard strictly for bound artifacts: locked on event_waiting ONLY (not < 50% focus)
				var is_valid_disc: bool = str(it.get("kind", "")) == "artifact" and bool(it.get("bound", false))
				var d_why: String = reason if is_valid_disc else "Only bound artifacts can be discarded"
				b = _verb_button(_t_dyn(str(vb.label)), row, d_why)
				b.name = "Verb_discard_bound"
				var ask_parts: PackedStringArray = ["Permanently destroys bound artifact %s (0 LT)." % str(it.name)]
				if (natal_id != "" and iid == natal_id) or bool(it.get("is_natal", false)):
					ask_parts.append(
						(
							"Resets Natal bond (%s, +%.1f%% ATK/DEF) to 0 seasons (+0 heart demon)."
							% [_RefiningWindow.format_natal_tenure(natal_seasons), natal_pct]
						)
					)
				if bool(it.get("unique", false)):
					ask_parts.append(
						"Unique artifact may return to the world after 50 years (unique_return_years = 50)."
					)
				b.pressed.connect(_arm.bind("discard_bound_artifact", [iid], " ".join(ask_parts)))
			"use_item":
				b = _verb_button(_t_dyn(str(vb.label)), row, reason)
				b.name = "Verb_use_item"
				var ask: String = _t(
					"ui.inv.eat_1_s" if str(it.kind) == "pill" else "ui.inv.use_s", {"p0": str(it.name)}
				)
				b.pressed.connect(_arm.bind("use_item", [iid, ""], ask))
			"hatch_beast":
				var hb_why: String = reason
				if hb_why == "" and low_focus and not locked:
					hb_why = _t("ui.inv.not_enough_season_focus_remaining_50")
				b = _verb_button(_t_dyn(str(vb.label)), row, hb_why)
				b.name = "Verb_hatch_beast"
				var hb_parts: PackedStringArray = [_t("ui.inv.hatch_spends_1_season", {"p0": str(it.name)})]
				if bool(vb.get("active_full", false)):
					hb_parts.append(
						_t("ui.inv.active_beast_slots_are_full_the_new_beast_wi", {"p0": int(vb.get("active_max", 1))})
					)
				if bool(vb.get("has_cap17", false)):
					hb_parts.append(_t("ui.inv.cap_17_beast_soul_union_active_1_active_slot"))
				b.pressed.connect(_arm.bind("hatch_beast", [iid], " ".join(hb_parts), _t("ui.inv.hatch")))
			"hatch_insect":
				var hi_why: String = reason
				if hi_why == "" and low_focus and not locked:
					hi_why = _t("ui.inv.not_enough_season_focus_remaining_50")
				b = _verb_button(_t_dyn(str(vb.label)), row, hi_why)
				b.name = "Verb_hatch_insect"
				var scount: int = int(vb.get("start_count", it.get("start_count", 40)))
				var hi_parts: PackedStringArray = [
					_t("ui.inv.hatch_spends_1_season_starts_colony_at_insec", {"p0": str(it.name), "p1": scount})
				]
				if bool(vb.get("has_cap17", false)):
					hi_parts.append(_t("ui.inv.cap_17_beast_soul_union_active"))
				b.pressed.connect(_arm.bind("hatch_insect", [iid], " ".join(hi_parts), _t("ui.inv.hatch")))
			_:
				b = _verb_button(_t_dyn(str(vb.label)), row, reason)
				b.name = "Verb_" + vid
				b.pressed.connect(func(): action_requested.emit(vid, [iid]))
		if b != null:
			_set_btn_icon(b, _verb_icon_id(vid), 13 if compact else 14, 4 if compact else 5)
	if is_tal_item:
		var ow := _verb_button(_t("ui.inv.open_workshop"), row, "", false)
		ow.name = "Verb_open_workshop"
		_set_btn_icon(ow, "building:talisman_hall", 13 if compact else 14, 4 if compact else 5)
		ow.pressed.connect(func(): open_requested.emit("talismans", "return:inventory", ""))
	if _chooser == "slot":
		_slot_chooser(it, box)
	elif _chooser == "element":
		_element_chooser(it, box)
	if not _armed.is_empty() and str(_armed.get("item_id", str(it.id))) == str(it.id):
		_UI.wlbl(box, "    " + str(_armed.text))
		var cr := _UI.hflow(box, 6, 4)
		var ok := _UI.btn(
			cr, str(_armed.get("confirm_label", _t("ui.dao_do.confirm"))), Callable(), "Confirm", &"CommitButton"
		)
		_set_btn_icon(ok, "badge_star_dao", 13 if compact else 14, 4 if compact else 5)
		var verb: String = str(_armed.verb)
		var args: Array = Array(_armed.args)
		ok.pressed.connect(_confirm.bind(verb, args))
		var cancel := _UI.btn(cr, "", cancel_inline, "Cancel")
		cancel.text = _t("ui.dao_do.cancel")
		focus_later(cancel)


func _verb_button(text: String, parent: Control, reason: String, lock_on_event: bool = true) -> Button:
	var b := Button.new()
	var why: String = reason
	if why == "" and locked and lock_on_event:
		why = _t("ui.inv.resolve_pending_event_first_locked")
	b.text = text + ((" — " + why) if why != "" and not locked else "")
	b.disabled = why != ""
	if compact:
		b.add_theme_font_size_override("font_size", 12)
	b.accessibility_name = text + ((": " + why) if why != "" else "")
	var tip: Variant = {"title": text, "summary": why} if why != "" else null
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	if locked and lock_on_event:
		var wrap := _UI.hbox(parent, 6, "LockedActionRow")
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip)
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
	else:
		parent.add_child(b)
	return b


func _arm(verb: String, args: Array, text: String, confirm_label: String = "") -> void:
	if _expanded == "" and _displayed_id != "":
		_expanded = _displayed_id
	var target_id: String = _expanded if _expanded != "" else (str(args[0]) if not args.is_empty() else "")
	_armed = {
		"item_id": target_id,
		"verb": verb,
		"args": args,
		"text": text,
		"confirm_label": confirm_label if confirm_label != "" else _t("ui.dao_do.confirm")
	}
	_rebuild()


func _slot_chooser(it: Dictionary, box: Control) -> void:
	var ch := _UI.vbox(box, -1, "SlotChooser")
	var iid: String = str(it.id)
	var disp: Dictionary = it.get("displaces", {})
	var disp_natal: Dictionary = Dictionary(it.get("displaces_natal", {}))
	var natal_d: Dictionary = Dictionary(view.get("natal", {}))
	var natal_seasons: int = int(natal_d.get("natal_seasons", 0))
	var natal_pct: float = float(natal_d.get("natal_bonus_pct", 0.0))
	var first: Button = null
	for slot in Array(it.get("fits", [])):
		var b := _UI.btn(null, "", Callable(), "Slot_" + str(slot))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var sl: String = str(slot)
		_set_btn_icon(b, _slot_icon_id(sl), 14)
		var held: String = str(disp.get(slot, ""))
		b.text = (
			"%s — %s"
			% [_t_dyn(sl), (_t("ui.inv.replaces", {"p0": held})) if held != "" else _t("ui.char.free")]
		)
		if held != "":
			var ask_rep: String = _t("ui.inv.replace_with", {"p0": held, "p1": str(it.name)})
			if bool(disp_natal.get(sl, false)):
				ask_rep = (
					"Warning: Replacing %s breaks your Natal Treasure bond (%s, +%.1f%% ATK/DEF) and resets nourishment to 0 seasons (+0 heart demon). Equip %s?"
					% [held, _RefiningWindow.format_natal_tenure(natal_seasons), natal_pct, str(it.name)]
				)
			b.pressed.connect(_arm.bind("equip", [iid, sl], ask_rep))
		else:
			b.pressed.connect(_pick.bind("equip", [iid, sl]))
		ch.add_child(b)
		if first == null:
			first = b
	var cancel := _UI.btn(ch, "    " + _t("ui.char.cancel_esc"), cancel_inline)
	if _armed.is_empty():
		focus_later(first if first != null else cancel)


func _element_chooser(it: Dictionary, box: Control) -> void:
	var ch := _UI.vbox(box, -1, "ElementChooser")
	var iid: String = str(it.id)
	for e in _elements:
		var eid: String = str(e.id)
		var b := _UI.btn(ch, str(e.line), Callable(), "Element_" + eid)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_set_btn_icon(b, "elem:" + eid, 15)
		b.pressed.connect(_pick.bind("use_item", [iid, eid]))
	_UI.btn(ch, "    " + _t("ui.char.cancel_esc"), cancel_inline)


func _on_chip(on: bool, k: String) -> void:
	if on:
		_chips_off.erase(k)
	else:
		_chips_off[k] = true
	_armed = {}
	_chooser = ""
	_rebuild()


## Search (Searchable list): matches stay full, the rest are dimmed; diacritics fold ("thanh phong" finds "Thanh Phong").
func _on_search(text: String) -> void:
	var q: String = TextNorm.fold(text.strip_edges())
	if not _armed.is_empty() and q != "":
		var armed_id: String = str(_armed.get("item_id", ""))
		var ab: Button = _rows.get(armed_id, null) as Button
		if ab == null or not str(ab.get_meta(&"search", "")).contains(q):
			_armed = {}
			_rebuild()
	var shown: int = 0
	var hit: int = 0
	for iid in _rows:
		var b: Button = _rows[iid]
		shown += 1
		var m: bool = q == "" or str(b.get_meta(&"search", "")).contains(q)
		if m:
			hit += 1
		b.modulate.a = 1.0 if m else 0.45
	_count.text = "" if q == "" else _t("ui.inv.of_match", {"p0": hit, "p1": shown})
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
	if what == NOTIFICATION_PREDELETE:
		for c in [_search, _count, _sort_option]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()  # detached keepers are not freed with the tree


func _show_all() -> void:
	_chips_off.clear()
	_armed = {}
	_chooser = ""
	_rebuild()


## A display-only view with a fuller bag than a new game carries (the --inventory-fixture screenshot): every kind, real
## painted icons, an equipped weapon and ring, a stack, an unslotted piece. [param crowded] (--crowded) adds 30 more with
## long names, and a few with no painted icon (the placeholder), for the crowding evidence.
static func sample_view(crowded: bool = false) -> Dictionary:
	var it := func(
		id: String, kind: String, name: String, rarity: int, icon: String, fact: String, extra: Dictionary = {}
	) -> Dictionary:
		var d := {
			"id": id,
			"kind": kind,
			"name": name,
			"rarity": rarity,
			"text": "",
			"qty": 1,
			"equipped": false,
			"slot": "",
			"known": false,
			"fact": fact,
			"fits": [],
			"displaces": {},
			"compare": [],
			"verbs": [],
			"icon": "res://assets/icons/items/%s.png" % icon
		}
		d.merge(extra, true)
		return d
	var v := {
		"stones": 1240,
		"gear": {"base_used": 2, "base_total": 5, "extra_used": 1, "extra_limit": 2, "unslotted": 1},
		"slots":
		[
			{
				"slot": "weapon",
				"size": 1,
				"items":
				[
					{
						"id": "a1",
						"name": "Mirror-Trace Flying Sword",
						"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
						"rarity": 5
					}
				]
			},
			{"slot": "armour", "size": 1, "items": []},
			{
				"slot": "ring",
				"size": 2,
				"items":
				[
					{
						"id": "a3",
						"name": "Ring of Unbroken Edges",
						"icon": "res://assets/icons/items/named_blade-unbroken-edge-ring.png",
						"rarity": 4
					}
				]
			},
			{"slot": "necklace", "size": 1, "items": []},
			{
				"slot": "extra",
				"size": 2,
				"items":
				[
					{
						"id": "a4",
						"name": "Edge-Hiding Robe",
						"icon": "res://assets/icons/items/named_blade-edge-hiding-robe.png",
						"rarity": 4
					}
				]
			}
		],
		"items":
		[
			it.call(
				"a1",
				"artifact",
				"Mirror-Trace Flying Sword",
				5,
				"named_blade-mirror-trace-sword",
				"ATK 182 · DEF 0",
				{
					"equipped": true,
					"slot": "weapon",
					"verbs":
					[
						{"id": "unequip", "label": "Unequip", "reason": ""},
						{"id": "nurture", "label": "Nurture", "reason": ""}
					],
					"text": "A legendary flying sword that remembers every cut it has made."
				}
			),
			it.call(
				"a3",
				"artifact",
				"Ring of Unbroken Edges",
				4,
				"named_blade-unbroken-edge-ring",
				"ATK 40 · DEF 22",
				{"equipped": true, "slot": "ring"}
			),
			it.call(
				"a4",
				"artifact",
				"Edge-Hiding Robe",
				4,
				"named_blade-edge-hiding-robe",
				"ATK 0 · DEF 96",
				{"equipped": true, "slot": "unslotted"}
			),
			it.call(
				"a5",
				"artifact",
				"Bronze Bell",
				2,
				"artifact_chuong",
				"ATK 12 · DEF 30",
				{"verbs": [{"id": "equip", "label": "Equip…", "reason": ""}]}
			),
			it.call("a6", "artifact", "Calabash Gourd", 3, "artifact_ho_lo", "ATK 0 · DEF 18"),
			it.call(
				"m1", "cong_phap", "Bạch Kim Bí Điển", 2, "cong_phap_kim", "main · 6 layers · known", {"known": true}
			),
			it.call("p1", "pill", "Trúc Cơ Đan", 4, "pill_truc_co_dan", "x1 · phẩm 2"),
			it.call("p2", "pill", "Hồi Xuân Đan", 2, "pill_hoi_xuan_dan", "x6 · phẩm 1", {"qty": 6}),
			it.call(
				"t1",
				"talisman",
				"Phá Cảnh Phù",
				4,
				"talisman_pha_canh",
				"x2 · Breakthrough · Pill only",
				{"qty": 2, "template": "pha_canh", "category": "utility"}
			),
			it.call("h1", "herb", "Hỏa Linh Chi", 2, "herb_hoa_linh_chi", "Hỏa · 12.0 năm"),
			it.call("h2", "herb", "Hoàng Tinh Sâm", 3, "herb_hoang_tinh_sam", "Thổ · 41.0 năm"),
			it.call("x1", "material", "Tinh Thiết", 1, "material_tinh_thiet", "x8", {"qty": 8}),
			it.call("x2", "material", "Yêu Đan", 3, "material_yeu_dan", "x1"),
		]
	}
	if crowded:
		var long_names: Array = [
			"Nine-Layered Crimson Phoenix Feather Fan of the Northern Dipper",
			"Thousand-Year Black Tortoise Shell Shield",
			"Hồng Liên Nghiệp Hỏa Bảo Đỉnh",
			"Sword of the Seven Severed Dawns",
			"Thất Tinh Bắc Đẩu Trấn Hồn Ấn",
			"Moon-Drinking Jade Gourd"
		]
		var kinds: Array = [
			["artifact", "named_blade-mirror-trace-sword", "ATK 60 · DEF 10"],
			["pill", "pill_hoi_xuan_dan", "x3 · phẩm 1"],
			["herb", "herb_hoa_linh_chi", "Hỏa · 30.0 năm"],
			["material", "material_tinh_thiet", "x12"],
			["talisman", "missing_icon", "x1 · Combat Pouch"]
		]
		for i in 30:
			var k: Array = kinds[i % kinds.size()]
			v.items.append(
				it.call(
					"c%d" % i,
					str(k[0]),
					str(long_names[i % long_names.size()]) + (" %d" % (i + 1) if i >= long_names.size() else ""),
					1 + i % 6,
					str(k[1]),
					str(k[2]),
					{"qty": 1 + (i * 7) % 15}
				)
			)
	return v
