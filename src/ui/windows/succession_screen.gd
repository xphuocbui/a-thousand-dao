class_name SuccessionScreen
extends GameWindow
## The Continue-mode succession screen (design/gdd/codex-karmic-carryover.md, Rules 4-6, Formulas B,
## UI Requirements, AC-CK-18, AC-CK-20). Shown inside [FullScreenHost] after a Continue-mode death.
## Built strictly from read-only [method GameQuery.succession_view] dictionaries (ADR-0006): never
## reads or mutates [GameSession]; emits clean signals and [signal GameWindow.action_requested].
##
## Displays: epitaph scroll, karma total (`earned + carried` breakdown), heir candidate cards
## (portrait, relation, realm, age, sect, place, notable ties, karma cost — unaffordable heirs greyed
## with cost label), Rebirth panel (3 free origins + Lineage sect/clan with karma cost and survival
## badge), destiny perk extra-options selector (`0..max_perk_extra` clamped against remaining unheld
## perks), and an "End this playthrough" confirm-in-place control.

## Emitted when the player confirms succeeding as heir [param heir_id] with [param opts].

signal heir_chosen(heir_id: String, opts: Dictionary)
## Emitted when the player confirms rebirth with [param opts].
signal rebirth_chosen(opts: Dictionary)
## Emitted when the player confirms ending this playthrough.
signal end_playthrough_chosen

const DEFAULT_BASE_PERKS := 3
const DEFAULT_TOTAL_PERKS := 8
const UNAFFORDABLE_ALPHA := 0.55

var _selected_kind: String = ""  # "heir" | "rebirth_origin" | "rebirth_lineage_sect" | "rebirth_lineage_clan"
var _selected_id: String = ""  # heir_id or origin_id
var _rebirth_name: String = "Tái Sinh"
var _rebirth_gender: String = "male"
var _rebirth_birth_mode: String = "thien_dinh"
var _perk_extra: int = 0
var _armed_end: bool = false


## Window kind identifier for FullScreenHost routing (`"succession"`).
func kind() -> String:
	return "succession"


## Refreshes localized succession headers, heir cards, and rebirth controls in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		_rebuild()
	else:
		super.refresh_locale()


## Localized title for the Continue-mode Succession screen.
func window_title(_v: Dictionary) -> String:
	return "Succession" if _is_en() else "Luân Hồi Kế Thừa"


## Preferred parchment column width (`900` compact, `1440` widescreen).
func column_width() -> int:
	return 900 if compact else 1440


## The active choice kind ("heir", "rebirth_origin", "rebirth_lineage_sect", "rebirth_lineage_clan", or "").
func selected_kind() -> String:
	return _selected_kind


## The active heir id or origin id ("" for lineage or no selection).
func selected_id() -> String:
	return _selected_id


## Total karma available at this succession (earned + carried).
func karma_total() -> int:
	return maxi(0, int(view.get("karma", 0)))


## Karma earned by the life that just ended.
func karma_earned() -> int:
	return maxi(0, int(view.get("karma_earned", 0)))


## Karma carried over from earlier successions of this playthrough.
func karma_carried() -> int:
	return maxi(0, karma_total() - karma_earned())


## Base karma cost of the currently selected heir or lineage option (0 for free origin / Luyện Khí heir).
func base_cost() -> int:
	if _selected_kind == "heir":
		var h: Dictionary = _find_heir(_selected_id)
		return maxi(0, int(h.get("cost", 0)))
	if _selected_kind == "rebirth_lineage_sect" or _selected_kind == "rebirth_lineage_clan":
		return maxi(0, int(Dictionary(view.get("lineage", {})).get("cost", 3)))
	return 0


## Effective birth mode of the selected successor (Rule 5: heir keeps dead life's mode; reborn chooses it).
func effective_birth_mode() -> String:
	if _selected_kind == "heir":
		var bm: String = str(view.get("birth_mode", "thien_dinh"))
		return bm if bm != "" else "thien_dinh"
	return _rebirth_birth_mode


## Unheld destiny perk count for the currently selected successor.
func current_unheld_perks() -> int:
	var total_p: int = int(view.get("total_perks", DEFAULT_TOTAL_PERKS))
	if _selected_kind == "heir":
		var h: Dictionary = _find_heir(_selected_id)
		if h.has("unheld_perks"):
			return maxi(0, int(h.unheld_perks))
		if h.has("perks"):
			return maxi(0, total_p - Array(h.perks).size())
	if view.has("unheld_perks"):
		return maxi(0, int(view.unheld_perks))
	return maxi(0, total_p)


## Maximum valid `perk_extra` for the current selection (Formula B, AC-CK-09, AC-CK-17).
func max_perk_extra() -> int:
	if effective_birth_mode() != "thien_dinh":
		return 0
	var cap_data: int = int(view.get("perk_extra_max", 3))
	var cap_karma: int = karma_total() - base_cost()
	var cap_pool: int = maxi(0, current_unheld_perks() - DEFAULT_BASE_PERKS)
	return maxi(0, mini(mini(cap_data, cap_karma), cap_pool))


## Current selected extra destiny perk options (`0..max_perk_extra()`).
func perk_extra() -> int:
	return clampi(_perk_extra, 0, max_perk_extra())


## Total karma cost of the current selection (`base_cost() + perk_extra()`).
func total_cost() -> int:
	return base_cost() + perk_extra()


## Selects affordable heir [param heir_id]. Returns false if not found or unaffordable.
func select_heir(heir_id: String) -> bool:
	var h: Dictionary = _find_heir(heir_id)
	if h.is_empty() or not _is_heir_affordable(h):
		return false
	_selected_kind = "heir"
	_selected_id = heir_id
	_armed_end = false
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	_rebuild()
	return true


## Selects a free rebirth origin [param origin_id]. Returns false if unknown.
func select_rebirth_origin(origin_id: String) -> bool:
	if not _has_origin(origin_id):
		return false
	_selected_kind = "rebirth_origin"
	_selected_id = origin_id
	_armed_end = false
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	_rebuild()
	return true


## Selects a paid lineage rebirth ([param lineage_kind] is `"sect"` or `"clan"`). Returns false if unavailable/unaffordable.
func select_rebirth_lineage(lineage_kind: String) -> bool:
	var lin: Dictionary = Dictionary(view.get("lineage", {}))
	var cost: int = int(lin.get("cost", 3))
	var affordable: bool = bool(lin.get("affordable", karma_total() >= cost)) and karma_total() >= cost
	if not affordable:
		return false
	if lineage_kind == "sect":
		if str(lin.get("sect_id", "")) == "" or not bool(lin.get("sect_alive", false)):
			return false
		_selected_kind = "rebirth_lineage_sect"
		_selected_id = ""
	elif lineage_kind == "clan":
		if not bool(lin.get("clan_available", false)):
			return false
		_selected_kind = "rebirth_lineage_clan"
		_selected_id = ""
	else:
		return false
	_armed_end = false
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	_rebuild()
	return true


## Sets extra destiny perk options clamped to `0..max_perk_extra()`.
func set_perk_extra(n: int) -> void:
	_perk_extra = clampi(n, 0, max_perk_extra())
	_rebuild()


## Sets rebirth birth mode (`"thien_dinh"` or `"tu_dinh"`).
func set_rebirth_birth_mode(mode: String) -> void:
	_rebirth_birth_mode = "tu_dinh" if mode == "tu_dinh" else "thien_dinh"
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	_rebuild()


## Emits the selected heir or rebirth succession signal and [signal GameWindow.action_requested].
func confirm_selection() -> bool:
	if locked or _selected_kind == "":
		return false
	var extra: int = perk_extra()
	if _selected_kind == "heir":
		var h: Dictionary = _find_heir(_selected_id)
		if h.is_empty() or not _is_heir_affordable(h):
			return false
		var opts := {"perk_extra": extra, "defer_perk_pick": true}
		heir_chosen.emit(_selected_id, opts)
		action_requested.emit("succeed_heir", [_selected_id, opts])
		return true
	var lin_kind: String = ""
	var origin: String = _selected_id
	if _selected_kind == "rebirth_lineage_sect":
		lin_kind = "sect"
		origin = "tong_mon"
	elif _selected_kind == "rebirth_lineage_clan":
		lin_kind = "clan"
		origin = "gia_toc"
	var clean_name: String = _rebirth_name.strip_edges()
	var ropts := {
		"name": clean_name if clean_name != "" else "Tái Sinh",
		"gender": _rebirth_gender,
		"origin": origin if origin != "" else "tan_tu",
		"birth_mode": _rebirth_birth_mode,
		"mode": "custom" if _rebirth_birth_mode == "tu_dinh" else "roll",
		"lineage_kind": lin_kind,
		"perk_extra": extra,
		"defer_perk_pick": true,
	}
	rebirth_chosen.emit(ropts)
	action_requested.emit("succeed_rebirth", [ropts])
	return true


## Cancels an armed "End this playthrough" confirm on Esc (FullScreenHost convention).
func cancel_inline() -> bool:
	if _armed_end:
		_armed_end = false
		_rebuild()
		return true
	return false


## Renders the succession screen from [param v], resetting stale selections when the payload changes.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	# Reset stale selection when a brand-new view arrives.
	if v != view:
		_selected_kind = ""
		_selected_id = ""
		_perk_extra = 0
		_armed_end = false
		_rebirth_birth_mode = str(v.get("birth_mode", "thien_dinh"))
		if _rebirth_birth_mode != "tu_dinh":
			_rebirth_birth_mode = "thien_dinh"
	super.show_view(v, section, is_locked)


## Resets selected heir/rebirth choices and rebirth form fields when switching sessions.
func reset_session() -> void:
	_selected_kind = ""
	_selected_id = ""
	_rebirth_name = "Tái Sinh"
	_rebirth_gender = "male"
	_rebirth_birth_mode = "thien_dinh"
	_perk_extra = 0
	_armed_end = false
	super.reset_session()


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


func _build() -> void:
	var v: Dictionary = view
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	add_theme_constant_override("separation", 3 if compact else 6)
	header.add_theme_constant_override("separation", 2 if compact else 4)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_sticky_header()
	var g: VBoxContainer = Illustrated.ground(body, 4 if compact else 8)
	_build_epitaph_and_karma(g, v)
	var left_col: VBoxContainer = g
	var right_col: VBoxContainer = g
	if not compact:
		var cols := _UI.hbox(g, 12)
		left_col = _UI.vbox(cols, 8, "", true)
		right_col = _UI.vbox(cols, 8, "", true)
	_build_heirs_section(left_col, Array(v.get("heirs", [])))
	_build_rebirth_section(right_col, v)
	_build_perk_extra_section(g)
	_build_action_bar()


func _is_en() -> bool:
	var l: Loc = _loc()
	return l == null or l.active_locale().strip_edges().to_lower().begins_with("en")


func _build_sticky_header() -> void:
	var k_total: int = karma_total()
	var k_earn: int = karma_earned()
	var k_carry: int = karma_carried()
	var spent: int = total_cost()
	var base_c: int = base_cost()
	var extra_c: int = perk_extra()
	var rem: int = maxi(0, k_total - spent)
	var en: bool = _is_en()
	var full_txt: String = _t(
		"ui.succession.karma_nghiep_duyen_d_earned_d_carried_d_sele",
		{"p0": k_total, "p1": k_earn, "p2": k_carry, "p3": spent, "p4": rem}
	)
	var parts: PackedStringArray = full_txt.split("·")
	var total_txt: String = (
		("Karma: %d  (earned %d + carried %d)" % [k_total, k_earn, k_carry])
		if en
		else ("Nghiệp Duyên: %d  (kiếp này %d + tích lũy %d)" % [k_total, k_earn, k_carry])
	)
	var spent_txt: String = parts[1].strip_edges() if parts.size() >= 3 else str(spent)
	var rem_txt: String = parts[2].strip_edges() if parts.size() >= 3 else str(rem)
	if not en:
		spent_txt = "Chi: %d Nghiệp" % spent
		rem_txt = "Còn lại: %d" % rem
	if spent > 0:
		var role_lbl: String = (
			("heir" if _selected_kind == "heir" else "lineage")
			if en
			else ("hậu duệ" if _selected_kind == "heir" else "huyết mạch")
		)
		if base_c > 0 and extra_c > 0:
			spent_txt = (
				("Spend: %d Karma (%d %s + %d %s)" % [spent, base_c, role_lbl, extra_c, "perk" if extra_c == 1 else "perks"])
				if en
				else ("Chi: %d Nghiệp (%d %s + %d thiên mệnh)" % [spent, base_c, role_lbl, extra_c])
			)
		elif base_c > 0:
			spent_txt = (
				("Spend: %d Karma (%d %s)" % [spent, base_c, role_lbl])
				if en
				else ("Chi: %d Nghiệp (%d %s)" % [spent, base_c, role_lbl])
			)
		elif extra_c > 0:
			spent_txt = (
				("Spend: %d Karma (%d %s)" % [spent, extra_c, "perk" if extra_c == 1 else "perks"])
				if en
				else ("Chi: %d Nghiệp (%d thiên mệnh)" % [spent, extra_c])
			)
	var karma_tip := {
		"title": "Karma" if en else "Nghiệp Duyên",
		"fact": _t("ui.succession.total_earned_carried", {"p0": k_total, "p1": k_earn, "p2": k_carry}),
		"summary": _t("ui.succession.karma_belongs_to_this_continue_playthrough_o")
	}
	var pills := _UI.hflow(header, 8, 4, "KarmaStatPills")
	var total_pill := _make_karma_stat_pill(
		pills, "KarmaPillTotal", "sym_karma", total_txt, Color("#24150E"), Illustrated.BRASS, "KarmaSummary"
	)
	var kh: Label = total_pill.find_child("KarmaSummary", true, false) as Label
	TooltipLayer.set_tip(total_pill, karma_tip)
	if kh != null:
		TooltipLayer.set_tip(kh, karma_tip)
	var spent_pill := _make_karma_stat_pill(
		pills,
		"KarmaPillSpent",
		"tp_khi_van",
		spent_txt,
		Color("#2E1E14"),
		Illustrated.BRASS if spent > 0 else Illustrated.BRASS_DIM,
		"KarmaSpentLabel"
	)
	TooltipLayer.set_tip(spent_pill, karma_tip)
	var rem_pill := _make_karma_stat_pill(
		pills,
		"KarmaPillRemaining",
		"status_star",
		rem_txt,
		Color("#162B20") if rem > 0 else Color("#3A1715"),
		Illustrated.BRASS if rem > 0 else Illustrated.CINNABAR,
		"KarmaRemainingLabel"
	)
	TooltipLayer.set_tip(rem_pill, karma_tip)


func _build_epitaph_and_karma(parent: Control, v: Dictionary) -> void:
	var box: VBoxContainer = section_in(
		parent, "epitaph", "Epitaph Scroll" if _is_en() else "Bia Mộ", true, "sym_karma"
	)
	box.get_parent().name = "EpitaphScroll"
	var ep_text: String = str(v.get("epitaph", "")).strip_edges()
	var shown_ep: String = (
		ep_text if ep_text != "" else _t("ui.succession.a_cultivator_s_flame_dims_yet_the_world_reme")
	)
	var plaque := _UI.panel(
		box,
		_UI.sb(Color("#24150E"), Illustrated.BRASS, 2, 4, 10.0 if compact else 14.0, 8.0 if compact else 10.0),
		"MemorialPlaque",
		true
	)
	var prow := _UI.hbox(plaque, 10 if compact else 12, "", true)

	# Deceased cultivator faded 64x64 portrait medallion (or brass-rimmed sym_karma memorial crest)
	var raw_p: Variant = v.get("portrait", v.get("deceased_portrait", {}))
	var ptex: Texture2D = null
	if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
		ptex = PortraitPicker.texture_for(raw_p as Dictionary)
	elif raw_p is String and str(raw_p) != "":
		ptex = Illustrated.tex(str(raw_p))
	if ptex != null:
		var med: Control = Illustrated.medallion(ptex, 64.0, true)
		med.name = "MemorialPortrait"
		prow.add_child(med)
	else:
		var crest_box := _UI.panel(
			prow, _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 2, 32, 6.0, 6.0), "MemorialKarmaCrest"
		)
		crest_box.custom_minimum_size = Vector2(64, 64)
		crest_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		crest_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var kt: Texture2D = UiSymbols.tex("sym_karma")
		if kt != null:
			var kic: TextureRect = _UI.tex_rect(
				crest_box, kt, Vector2(36, 36), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "MemorialKarmaIcon"
			)
			kic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			kic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			kic.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var center := _UI.vbox(prow, 4, "", true)
	center.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dead_nm: String = str(v.get("dead_name", v.get("deceased_name", ""))).strip_edges()
	var dead_realm_s: String = str(v.get("realm_label", v.get("realm_name", ""))).strip_edges()
	if dead_nm != "":
		var head_s: String = ("%s · %s" % [dead_nm, dead_realm_s]) if dead_realm_s != "" else dead_nm
		_UI.wlbl(center, head_s, 15, Illustrated.BRASS, &"HeadingLabel", "MemorialDeceasedName", true)
	_UI.wlbl(center, shown_ep, 14 if compact else 15, Illustrated.BONE, &"", "EpitaphText", true)
	_UI.filigree_rule(center, 8.0, "MemorialFiligree")

	# Inline lifetime highlights strip: Age/Passing Year · Peak Realm · Karma Earned (never a dead "—")
	var en_ep: bool = _is_en()
	var realm_idx: int = _resolve_realm_index(v, dead_realm_s if dead_realm_s != "" else shown_ep)
	var age_s: String = str(v.get("age_text", "")).strip_edges()
	if age_s == "":
		var yrs: int = int(roundf(float(v.get("age", v.get("years_lived", v.get("dead_age", 0))))))
		if yrs > 0:
			var max_life: int = int(roundf(float(v.get("lifespan", 0))))
			if max_life > 0:
				age_s = ("%d / %d yr" % [yrs, max_life]) if en_ep else ("%d / %d tuổi" % [yrs, max_life])
			else:
				age_s = ("Age %d" % yrs) if en_ep else ("%d tuổi" % yrs)
		else:
			var yr_val: int = int(v.get("year", v.get("death_year", 0)))
			if yr_val <= 0:
				yr_val = _extract_year_from_epitaph(shown_ep)
			if yr_val > 0:
				age_s = ("Year %d" % yr_val) if en_ep else ("Năm %d" % yr_val)
			else:
				age_s = "Life Complete" if en_ep else "Trọn kiếp"
	var peak_realm_s: String = dead_realm_s if dead_realm_s != "" else _realm_display_name(realm_idx, en_ep)
	var karma_earn_s: String = (
		("+%d Karma" % karma_earned()) if en_ep else ("+%d Nghiệp duyên" % karma_earned())
	)
	var hi_parts: PackedStringArray = PackedStringArray([
		UiSymbols.stat_bb("lifespan", age_s, 13, "#E8D9B5"),
		UiSymbols.stat_bb(UiSymbols.realm_id(realm_idx), peak_realm_s, 13, "#F0D99E"),
		UiSymbols.stat_bb("sym_karma", karma_earn_s, 13, "#C9A25A"),
	])
	var hi_r: RichTextLabel = _UI.rtxt(
		center, "   ·   ".join(hi_parts), 13, Illustrated.BONE, true, "MemorialHighlights", true
	)
	hi_r.theme_type_variation = &"WoodRichText"

	var rcrest: Control = Illustrated.realm_crest(realm_idx, 48.0, true)
	rcrest.name = "MemorialRealmCrest"
	prow.add_child(rcrest)


func _build_heirs_section(parent: Control, heirs: Array) -> void:
	var heirs_title: String = (
		("Heirs — %d candidates" % heirs.size())
		if _is_en()
		else ("Kế Thừa — %d ứng viên" % heirs.size())
	)
	var box: VBoxContainer = section_in(parent, "heirs", heirs_title, true, "bubble_people")
	box.get_parent().name = "HeirsPanel"
	if heirs.is_empty():
		var none := line(_t("ui.succession.no_living_children_or_disciples_are_eligible"), box)
		none.name = "NoHeirsLabel"
		return
	_UI.wlbl(box, _t("ui.succession.continue_directly_as_a_living_child_or_disci"), 0, null, &"RowLabel")
	for raw in heirs:
		if not (raw is Dictionary):
			continue
		var h: Dictionary = raw
		var hid: String = str(h.get("id", ""))
		var hname: String = str(h.get("name", hid))
		var rel: String = str(h.get("relation", "heir"))
		var realm_lbl: String = str(h.get("realm_label", h.get("realm", "")))
		var h_realm_idx: int = _resolve_realm_index(h, realm_lbl)
		var age_n: int = int(roundf(float(h.get("age", 16.0))))
		var sect_name: String = str(h.get("sect_name", ""))
		var place_name: String = str(h.get("place_name", ""))
		var cost: int = maxi(0, int(h.get("cost", 0)))
		var affordable: bool = _is_heir_affordable(h)
		var is_sel: bool = _selected_kind == "heir" and _selected_id == hid
		var card := _UI.panel(null, null, "HeirCard_" + hid, true)
		card.focus_mode = Control.FOCUS_ALL
		card.set_meta(&"heir_id", hid)
		card.set_meta(&"affordable", affordable)
		card.set_meta(&"heir_cost", cost)
		card.add_theme_stylebox_override(
			"panel",
			Illustrated.box(
				Illustrated.PAPER if is_sel else Illustrated.PAPER_TILE,
				Illustrated.CINNABAR if is_sel else (Illustrated.BRASS if affordable else Illustrated.BRASS_DIM),
				3 if is_sel else (2 if affordable else 1),
				8.0,
				2
			)
		)
		if not affordable:
			card.modulate = Color(0.78, 0.78, 0.78, UNAFFORDABLE_ALPHA)
		var row_box := _UI.hbox(card, 10)
		var portrait_dict: Dictionary = Dictionary(h.get("portrait", {}))
		var ptex: Texture2D = PortraitPicker.texture_for(portrait_dict) if not portrait_dict.is_empty() else null
		var med: Control = Illustrated.medallion(ptex, 60.0, not affordable)
		med.name = "HeirPortrait_" + hid
		row_box.add_child(med)
		var info := _UI.vbox(row_box, 3, "", true)
		var head_row := _UI.hbox(info, 8)
		_UI.wlbl(head_row, "%s (%s)" % [hname, rel], 0, null, &"HeadingLabel", "", true)
		var cost_pill := _UI.panel(
			head_row,
			_UI.sb(
				Color("#F2D4D0") if not affordable else Color("#24150E"),
				Illustrated.CINNABAR if not affordable else Illustrated.BRASS,
				1,
				3,
				6.0,
				2.0
			),
			"HeirCostPill_" + hid
		)
		cost_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cost_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cost_row := _UI.hbox(cost_pill, 4)
		cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var k_tex: Texture2D = UiSymbols.tex("sym_karma")
		if k_tex != null:
			var kic: TextureRect = _UI.tex_rect(
				cost_row, k_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			)
			kic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			kic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cost_l := _UI.lbl(
			cost_row,
			_t("ui.succession.free_0_karma") if cost == 0 else _t("ui.succession.cost_karma", {"p0": cost}),
			12,
			Illustrated.CINNABAR if not affordable else Illustrated.BONE,
			false,
			&"RowLabel",
			"HeirCost_" + hid
		)
		cost_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var realm_row := _UI.hbox(info, 6, "", true)
		var hcrest: Control = Illustrated.realm_crest(h_realm_idx, 24.0, false)
		hcrest.name = "HeirRealmCrest_" + hid
		realm_row.add_child(hcrest)
		var details_l := _UI.wlbl(
			realm_row,
			_t(
				"ui.succession.s_age_d_s_s",
				{
					"p0": realm_lbl,
					"p1": age_n,
					"p2": sect_name if sect_name != "" else _t("ui.succession.loose_cultivator"),
					"p3": place_name if place_name != "" else _t("ui.succession.unknown_place")
				}
			),
			0,
			null,
			&"",
			"HeirDetails_" + hid,
			true
		)
		details_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var notable_ties: Array = Array(h.get("notable_ties", []))
		if not notable_ties.is_empty():
			var tie_chips := _UI.hflow(info, 5, 3, "HeirTieChips_" + hid)
			for raw_t in notable_ties:
				var chip_txt: String = ""
				var tie_sym: String = "win_relationships"
				if raw_t is Dictionary:
					var td: Dictionary = raw_t as Dictionary
					var nm: String = str(td.get("name", td.get("id", "")))
					var kinds: Array = Array(td.get("kinds", []))
					if not kinds.is_empty():
						var first_k: String = str(kinds[0]).strip_edges().to_lower()
						if UiSymbols.path("tie:" + first_k) != "":
							tie_sym = "tie:" + first_k
						var k_strs: PackedStringArray = PackedStringArray()
						for k in kinds:
							k_strs.append(str(k))
						chip_txt = "%s (%s)" % [nm, ", ".join(k_strs)]
					else:
						chip_txt = nm
				elif str(raw_t) != "":
					chip_txt = str(raw_t)
				if chip_txt != "":
					_UI.icon_pill(
						tie_chips,
						tie_sym,
						chip_txt,
						Color("#D5C49D"),
						Illustrated.SEPIA,
						Illustrated.INK,
						12,
						16
					)
		else:
			_UI.wlbl(
				info,
				_t("ui.succession.notable_ties", {"p0": _t("ui.auction.none")}),
				0,
				null,
				&"RowLabel",
				"HeirTies_" + hid
			)
		var held_p: Array = Array(h.get("perks", []))
		if not held_p.is_empty() or h.has("unheld_perks"):
			var unheld_h: int = int(
				h.get("unheld_perks", maxi(0, int(view.get("total_perks", DEFAULT_TOTAL_PERKS)) - held_p.size()))
			)
			var perk_txt: String = _t(
				"ui.succession.destiny_perks_held_unheld_in_pool", {"p0": held_p.size(), "p1": unheld_h}
			)
			var perk_bb: String = UiSymbols.bb("status_star", 15)
			var pr: RichTextLabel = _UI.rtxt(
				info,
				(
					("%s %s" % [perk_bb, UiSymbols.auto_decorate_line(perk_txt, 13, true)])
					if perk_bb != ""
					else UiSymbols.auto_decorate_line(perk_txt, 13, true)
				),
				13,
				Illustrated.GILT,
				true,
				"HeirPerks_" + hid,
				true
			)
			pr.theme_type_variation = &"PaperRichText"
		var btn := _UI.btn(
			null,
			"",
			Callable(),
			"SelectHeir_" + hid,
			&"CommitButton" if is_sel else &"",
			Vector2.ZERO,
			null,
			locked or not affordable
		)
		if is_sel:
			btn.text = _t("ui.succession.selected")
		elif not affordable:
			btn.text = _t("ui.succession.need_karma", {"p0": cost})
		else:
			btn.text = _t("ui.succession.choose_heir")
		btn.accessibility_name = "%s, %s, %s, %s" % [hname, rel, realm_lbl, cost_l.text]
		if not affordable:
			TooltipLayer.set_tip(
				btn,
				{
					"title": hname,
					"fact": cost_l.text,
					"summary":
					_t("ui.succession.not_enough_karma_costs_karma_you_have", {"p0": cost, "p1": karma_total()})
				}
			)
		else:
			TooltipLayer.set_tip(
				btn,
				{
					"title": hname,
					"fact": "%s · %s" % [realm_lbl, cost_l.text],
					"summary":
					_t("ui.succession.continue_immediately_as_at", {"p0": hname, "p1": rel, "p2": place_name})
				}
			)
		btn.pressed.connect(func(): select_heir(hid))
		info.add_child(btn)
		card.accessibility_name = "%s, %s, %s, age %d, %s" % [hname, rel, realm_lbl, age_n, cost_l.text]
		box.add_child(card)


func _build_rebirth_section(parent: Control, v: Dictionary) -> void:
	var years: int = int(v.get("rebirth_years", 16))
	var seasons: int = int(v.get("rebirth_seasons", 64))
	var en: bool = _is_en()
	var rebirth_title: String = (
		("Rebirth — +%d years" % years) if en else ("Chuyển Thế — +%d năm" % years)
	)
	var box: VBoxContainer = section_in(parent, "rebirth", rebirth_title, true, "sym_karma")
	box.get_parent().name = "RebirthPanel"
	var desc_txt: String = _t(
		"ui.succession.the_same_world_advances_years_seasons_while", {"p0": years, "p1": seasons}
	)
	var desc_r: RichTextLabel = _UI.rtxt(
		box, UiSymbols.auto_decorate_line(desc_txt, 13, true), 13, Color(Illustrated.INK, 0.85), true, "RebirthDesc", true
	)
	desc_r.theme_type_variation = &"PaperRichText"

	# Name, gender, birth mode controls for rebirth
	var id_row := _UI.hbox(box, 6)
	var name_ed := LineEdit.new()
	name_ed.name = "RebirthName"
	name_ed.text = _rebirth_name
	name_ed.placeholder_text = _t("ui.succession.successor_name")
	_UI.ctl(name_ed, {"sfh": Control.SIZE_EXPAND_FILL, "a11y": _t("ui.succession.reborn_cultivator_name")})
	name_ed.text_changed.connect(func(t: String): _rebirth_name = t)
	id_row.add_child(name_ed)
	for g_pair in [["male", _t("ui.succession.male")], ["female", _t("ui.succession.female")]]:
		var gid: String = str(g_pair[0])
		var gb := _UI.btn(
			id_row,
			str(g_pair[1]),
			Callable(),
			"RebirthGender_" + gid,
			&"CommitButton" if _rebirth_gender == gid else &"TextButton"
		)
		gb.accessibility_name = _t("ui.succession.gender", {"p0": str(g_pair[1])})
		gb.pressed.connect(
			func():
				_rebirth_gender = gid
				_rebuild()
		)
	var bm_row := _UI.hbox(box, 6)
	_UI.lbl(bm_row, _t("ui.succession.birth_mode"), 0, null, false, &"RowLabel")
	for bm_pair in [
		["thien_dinh", "Fated" if en else "Thiên Định"], ["tu_dinh", "Self-made" if en else "Tự Định"]
	]:
		var bmid: String = str(bm_pair[0])
		var bmb := _UI.btn(
			bm_row,
			str(bm_pair[1]),
			Callable(),
			"BirthMode_" + bmid,
			&"CommitButton" if _rebirth_birth_mode == bmid else &"TextButton"
		)
		_UI.ctl(
			bmb,
			{
				"a11y": _t("ui.succession.rebirth_birth_mode", {"p0": str(bm_pair[1])}),
				"tip":
				{
					"title": str(bm_pair[1]),
					"summary":
					(
						_t("ui.succession.writes_to_the_codex_earns_karma_and_rolls_3")
						if bmid == "thien_dinh"
						else _t("ui.succession.custom_stats_and_free_perk_pick_earns_0_karm")
					)
				}
			}
		)
		bmb.pressed.connect(func(): set_rebirth_birth_mode(bmid))

	# Free origins
	_UI.lbl(box, _t("ui.succession.ordinary_origins_free_0_karma"), 0, null, false, &"RowLabel")
	var origins: Array = Array(v.get("origins", []))
	if origins.is_empty():
		origins = [
			{"id": "tan_tu", "name": "Tán tu", "desc": "Loose cultivator — free, poor, no sect obligations."},
			{"id": "tong_mon", "name": "Đệ tử tông môn", "desc": "Outer disciple of a sect — stipend and missions."},
			{
				"id": "gia_toc",
				"name": "Con cháu gia tộc",
				"desc": "Minor clan heir — more stones and a growing herb field."
			},
		]
	for raw_o in origins:
		if not (raw_o is Dictionary):
			continue
		var o: Dictionary = raw_o
		var oid: String = str(o.get("id", ""))
		var oname: String = str(o.get("name", oid))
		var odesc: String = str(o.get("desc", ""))
		var is_sel: bool = _selected_kind == "rebirth_origin" and _selected_id == oid
		var ocard := _UI.panel(
			box,
			Illustrated.box(
				Illustrated.PAPER if is_sel else Illustrated.PAPER_TILE,
				Illustrated.CINNABAR if is_sel else Illustrated.BRASS_DIM,
				2 if is_sel else 1,
				5.0,
				3
			),
			"OriginCard_" + oid,
			true
		)
		var orow := _UI.hbox(ocard, 8, "", true)
		orow.add_child(_make_origin_emblem(_origin_icon_id(oid), is_sel))
		var ocol := _UI.vbox(orow, 2, "", true)
		var ob := _UI.btn(
			ocol,
			"%s%s — %s  [%s]" % ["✓ " if is_sel else "", oname, odesc, _t("ui.succession.free_badge")],
			func(): select_rebirth_origin(oid),
			"Origin_" + oid,
			&"CommitButton" if is_sel else &"",
			Vector2.ZERO,
			{"title": oname, "fact": _t("ui.succession.free_0_karma"), "summary": odesc},
			locked
		)
		ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ob.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_UI.ctl(
			ob,
			{
				"sfh": Control.SIZE_EXPAND_FILL,
				"a11y": _t("ui.succession.free_origin_a11y", {"name": oname, "desc": odesc})
			}
		)
		for raw_b in Array(o.get("bullets", o.get("effects", []))):
			var btxt: String = str(raw_b).strip_edges()
			if btxt != "":
				var br: RichTextLabel = _UI.rtxt(
					ocol, UiSymbols.auto_decorate_line(btxt, 13, true), 13, Illustrated.INK, true, "", true
				)
				br.theme_type_variation = &"PaperRichText"

	# Lineage rebirth (sect / clan) with survival badge and karma cost
	var lin: Dictionary = Dictionary(v.get("lineage", {}))
	var lin_cost: int = int(lin.get("cost", 3))
	var lin_afford: bool = bool(lin.get("affordable", karma_total() >= lin_cost)) and karma_total() >= lin_cost
	_UI.lbl(
		box,
		("Lineage Rebirth — %d karma" % lin_cost) if en else ("Tái Sinh Huyết Mạch — %d nghiệp duyên" % lin_cost),
		0,
		null,
		false,
		&"RowLabel"
	)
	var lbox := _UI.vbox(box, 6, "LineageBox")

	# Sect lineage row
	var sect_id: String = str(lin.get("sect_id", ""))
	var sect_name: String = str(lin.get("sect_name", ""))
	var sect_alive: bool = bool(lin.get("sect_alive", false)) and sect_id != ""
	var sect_ok: bool = sect_alive and lin_afford
	var sect_sel: bool = _selected_kind == "rebirth_lineage_sect"
	var sect_card := _UI.panel(
		lbox,
		Illustrated.box(
			Illustrated.PAPER if sect_sel else Illustrated.PAPER_TILE,
			Illustrated.CINNABAR if sect_sel else Illustrated.BRASS_DIM,
			2 if sect_sel else 1,
			5.0,
			3
		),
		"LineageSectCard",
		true
	)
	var sect_row := _UI.hbox(sect_card, 8, "LineageSectRow", true)
	sect_row.add_child(_make_origin_emblem("win_sect", sect_sel))
	var sect_col := _UI.vbox(sect_row, 3, "", true)
	var sect_badge_sym: String = "sym_check_ok" if sect_alive else ("status_warn" if sect_id == "" else "status_lock")
	var sect_badge_text: String = (
		("No Sect" if en else "Chưa có tông môn")
		if sect_id == ""
		else (
			("Sect Active" if en else "Tông Môn Tồn Tại")
			if sect_alive
			else ("Sect Fallen" if en else "Tông Môn Đã Diệt")
		)
	)
	var sect_badge_fg: Color = (
		Illustrated.BRASS_DIM
		if sect_id == ""
		else (RosewoodTheme.SEMANTIC_GOOD_PAPER if sect_alive else Illustrated.CINNABAR)
	)
	var sect_badge_bg: Color = (
		Illustrated.PAPER_TILE if sect_id == "" else (RosewoodTheme.SEMANTIC_GOOD_BG if sect_alive else Color("#F2D4D0"))
	)
	var sect_badge_wrap := _UI.panel(
		sect_col, _UI.sb(sect_badge_bg, sect_badge_fg, 1, 3, 6.0, 2.0), "LineageSectBadgePill"
	)
	sect_badge_wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sect_badge_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_row := _UI.hbox(sect_badge_wrap, 4)
	sb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_tex: Texture2D = UiSymbols.tex(sect_badge_sym)
	if sb_tex != null:
		var sbic: TextureRect = _UI.tex_rect(sb_row, sb_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		sbic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sbic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sect_badge := _UI.lbl(sb_row, sect_badge_text, 12, sect_badge_fg, false, &"RowLabel", "LineageSectBadge")
	sect_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sect_btn := _UI.btn(
		sect_col,
		"",
		Callable(),
		"LineageSect",
		&"CommitButton" if sect_sel else &"",
		Vector2.ZERO,
		null,
		locked or not sect_ok
	)
	_UI.ctl(sect_btn, {"sfh": Control.SIZE_EXPAND_FILL, "align": HORIZONTAL_ALIGNMENT_LEFT})
	sect_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var sect_title: String = sect_name if sect_name != "" else _t("ui.succession.dead_life_s_sect")
	sect_btn.text = (
		"%s%s (%d karma)"
		% ["✓ " if sect_sel else "", _t("ui.succession.outer_disciple_of", {"p0": sect_title}), lin_cost]
	)
	sect_btn.accessibility_name = "%s, %s, %d karma" % [sect_btn.text, sect_badge.text, lin_cost]
	TooltipLayer.set_tip(
		sect_btn,
		{
			"title": _t("ui.succession.sect_lineage_rebirth"),
			"fact": "%s · %d karma" % [sect_badge.text, lin_cost],
			"summary":
			_t(
				"ui.succession.begin_as_an_outer_disciple_of_if_the_sect_fa",
				{"p0": sect_title, "p1": years, "p2": lin_cost}
			)
		}
	)
	sect_btn.pressed.connect(func(): select_rebirth_lineage("sect"))

	# Clan lineage row
	var clan_avail: bool = bool(lin.get("clan_available", false))
	var clan_surname: String = str(lin.get("clan_surname", ""))
	var clan_ok: bool = clan_avail and lin_afford
	var clan_sel: bool = _selected_kind == "rebirth_lineage_clan"
	var clan_card := _UI.panel(
		lbox,
		Illustrated.box(
			Illustrated.PAPER if clan_sel else Illustrated.PAPER_TILE,
			Illustrated.CINNABAR if clan_sel else Illustrated.BRASS_DIM,
			2 if clan_sel else 1,
			5.0,
			3
		),
		"LineageClanCard",
		true
	)
	var clan_row := _UI.hbox(clan_card, 8, "LineageClanRow", true)
	clan_row.add_child(_make_origin_emblem("win_abode", clan_sel))
	var clan_col := _UI.vbox(clan_row, 3, "", true)
	var clan_fg: Color = RosewoodTheme.SEMANTIC_GOOD_PAPER if clan_avail else Illustrated.CINNABAR
	var clan_bg: Color = RosewoodTheme.SEMANTIC_GOOD_BG if clan_avail else Color("#F2D4D0")
	var clan_badge_wrap := _UI.panel(
		clan_col, _UI.sb(clan_bg, clan_fg, 1, 3, 6.0, 2.0), "LineageClanBadgePill"
	)
	clan_badge_wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	clan_badge_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cb_row := _UI.hbox(clan_badge_wrap, 4)
	cb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cb_tex: Texture2D = UiSymbols.tex("sym_check_ok" if clan_avail else "status_lock")
	if cb_tex != null:
		var cbic: TextureRect = _UI.tex_rect(cb_row, cb_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		cbic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cbic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clan_badge := _UI.lbl(
		cb_row,
		(
			("Clan Active" if en else "Gia Tộc Tồn Tại")
			if clan_avail
			else ("Clan Unavailable" if en else "Gia Tộc Không Khả Dụng")
		),
		12,
		clan_fg,
		false,
		&"RowLabel",
		"LineageClanBadge"
	)
	clan_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clan_btn := _UI.btn(
		clan_col,
		"",
		Callable(),
		"LineageClan",
		&"CommitButton" if clan_sel else &"",
		Vector2.ZERO,
		null,
		locked or not clan_ok
	)
	_UI.ctl(clan_btn, {"sfh": Control.SIZE_EXPAND_FILL, "align": HORIZONTAL_ALIGNMENT_LEFT})
	clan_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var clan_label: String = (
		(_t("ui.succession.clan", {"p0": clan_surname})) if clan_surname != "" else _t("ui.succession.dead_life_s_clan")
	)
	clan_btn.text = (
		"%s%s (%d karma)" % ["✓ " if clan_sel else "", _t("ui.succession.born_into", {"p0": clan_label}), lin_cost]
	)
	clan_btn.accessibility_name = "%s, %s, %d karma" % [clan_btn.text, clan_badge.text, lin_cost]
	TooltipLayer.set_tip(
		clan_btn,
		{
			"title": _t("ui.succession.clan_lineage_rebirth"),
			"fact": "%s · %d karma" % [clan_badge.text, lin_cost],
			"summary": _t("ui.succession.begin_in_your_predecessor_s_clan_region_refu")
		}
	)
	clan_btn.pressed.connect(func(): select_rebirth_lineage("clan"))


func _build_perk_extra_section(parent: Control) -> void:
	var box: VBoxContainer = section_in(
		parent, "perks", "Destiny Perk Options" if _is_en() else "Lựa Chọn Thiên Mệnh", true, "status_star"
	)
	box.get_parent().name = "PerkExtraPanel"
	var bm: String = effective_birth_mode()
	var unheld: int = current_unheld_perks()
	var max_ex: int = max_perk_extra()
	var cur_ex: int = perk_extra()
	var info_txt: String = ""
	if bm != "thien_dinh":
		info_txt = _t("ui.succession.self_made_birth_choose_any_of_the_unheld_des", {"p0": unheld})
	elif unheld <= 0:
		info_txt = _t("ui.succession.this_successor_already_holds_all_destiny_per")
	elif unheld <= DEFAULT_BASE_PERKS:
		info_txt = _t("ui.succession.all_remaining_unheld_destiny_perks_will_be_o", {"p0": unheld})
	else:
		var shown_opts: int = mini(unheld, DEFAULT_BASE_PERKS + cur_ex)
		info_txt = _t(
			"ui.succession.roll_d_destiny_perk_options_3_base_d_extra_a",
			{"p0": shown_opts, "p1": cur_ex, "p2": unheld, "p3": max_ex}
		)
	var perk_row := _UI.hbox(box, 10, "", true)
	perk_row.add_child(_make_origin_emblem("sym_karma", cur_ex > 0))
	var perk_col := _UI.vbox(perk_row, 4, "", true)
	var info_r: RichTextLabel = _UI.rtxt(
		perk_col, UiSymbols.auto_decorate_line(info_txt, 14, true), 14, Illustrated.INK, true, "PerkExtraInfo", true
	)
	info_r.theme_type_variation = &"PaperRichText"
	var ctrl_row := _UI.hbox(perk_col, 8)
	var minus := _UI.btn(
		ctrl_row,
		"−",
		func(): set_perk_extra(cur_ex - 1),
		"PerkExtraMinus",
		&"",
		Vector2.ZERO,
		_t("ui.succession.remove_1_extra_destiny_perk_option_refunds_1"),
		locked or cur_ex <= 0 or bm != "thien_dinh"
	)
	minus.accessibility_name = _t("ui.succession.decrease_extra_destiny_perk_options")
	_UI.lbl(
		ctrl_row,
		_t("ui.succession.extra_options", {"p0": cur_ex, "p1": max_ex}),
		0,
		null,
		false,
		&"HeadingLabel",
		"PerkExtraValue"
	)
	var plus := _UI.btn(
		ctrl_row,
		"+",
		func(): set_perk_extra(cur_ex + 1),
		"PerkExtraPlus",
		&"",
		Vector2.ZERO,
		_t("ui.succession.spend_1_karma_for_1_extra_destiny_perk_optio", {"p0": max_ex}),
		locked or cur_ex >= max_ex or bm != "thien_dinh"
	)
	plus.accessibility_name = _t("ui.succession.increase_extra_destiny_perk_options")


func _build_action_bar() -> void:
	var confirm := _UI.btn(
		null, "", Callable(), "ConfirmSuccession", &"CommitButton", Vector2.ZERO, null, locked or _selected_kind == ""
	)
	if _selected_kind == "heir":
		var h: Dictionary = _find_heir(_selected_id)
		confirm.text = _t(
			"ui.succession.continue_as_karma", {"p0": str(h.get("name", _selected_id)), "p1": total_cost()}
		)
	elif _selected_kind == "rebirth_origin":
		confirm.text = _t("ui.succession.begin_rebirth_karma", {"p0": total_cost()})
	elif _selected_kind == "rebirth_lineage_sect":
		confirm.text = _t("ui.succession.rebirth_into_sect_karma", {"p0": total_cost()})
	elif _selected_kind == "rebirth_lineage_clan":
		confirm.text = _t("ui.succession.rebirth_into_clan_karma", {"p0": total_cost()})
	else:
		confirm.text = _t("ui.succession.select_an_heir_or_rebirth_option")
	confirm.accessibility_name = confirm.text
	TooltipLayer.set_tip(
		confirm,
		{
			"title": confirm.text,
			"summary":
			_t(
				"ui.succession.spend_karma_remaining_and_begin_the_next_lif",
				{"p0": total_cost(), "p1": maxi(0, karma_total() - total_cost())}
			)
		}
	)
	confirm.pressed.connect(func(): confirm_selection())
	bar.add_child(confirm)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	if _armed_end:
		var ask := _UI.btn(
			bar,
			_t("ui.succession.confirm_end_this_playthrough"),
			Callable(),
			"ConfirmEndPlaythrough",
			&"",
			Vector2.ZERO,
			_t("ui.succession.marks_this_continue_playthrough_ended_your_c"),
			locked
		)
		ask.accessibility_name = _t("ui.succession.confirm_ending_this_playthrough_permanently")
		ask.pressed.connect(
			func():
				_armed_end = false
				end_playthrough_chosen.emit()
				action_requested.emit("end_playthrough", [])
		)
		var cancel := _UI.btn(bar, "", Callable(), "CancelEndPlaythrough")
		cancel.text = _t("ui.dao_do.cancel")
		cancel.accessibility_name = _t("ui.succession.cancel_ending_this_playthrough")
		cancel.pressed.connect(
			func():
				_armed_end = false
				_rebuild()
		)
	else:
		var end_btn := _UI.btn(
			bar,
			_t("ui.succession.end_this_playthrough"),
			Callable(),
			"EndPlaythrough",
			&"",
			Vector2.ZERO,
			_t("ui.succession.close_this_continue_playthrough_instead_of_c"),
			locked
		)
		end_btn.accessibility_name = _t("ui.succession.end_this_playthrough")
		end_btn.pressed.connect(
			func():
				_armed_end = true
				_rebuild()
		)


func _find_heir(heir_id: String) -> Dictionary:
	for raw in Array(view.get("heirs", [])):
		if raw is Dictionary and str(raw.get("id", "")) == heir_id:
			return raw
	return {}


func _is_heir_affordable(h: Dictionary) -> bool:
	var cost: int = maxi(0, int(h.get("cost", 0)))
	if bool(h.get("greyed", false)):
		return false
	return bool(h.get("affordable", cost <= karma_total())) and cost <= karma_total()


func _has_origin(origin_id: String) -> bool:
	var origins: Array = Array(view.get("origins", []))
	if origins.is_empty():
		return origin_id in ["tan_tu", "tong_mon", "gia_toc"]
	for o in origins:
		if o is Dictionary and str(o.get("id", "")) == origin_id:
			return true
	return false


static func _format_notable_ties(ties: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for raw in ties:
		if raw is Dictionary:
			var nm: String = str(raw.get("name", raw.get("id", "")))
			var kinds: PackedStringArray = PackedStringArray()
			for k in Array(raw.get("kinds", [])):
				kinds.append(str(k))
			parts.append("%s (%s)" % [nm, ", ".join(kinds)] if not kinds.is_empty() else nm)
		elif str(raw) != "":
			parts.append(str(raw))
	return ", ".join(parts)


static func _make_karma_stat_pill(
	parent: Control,
	pill_name: String,
	sym_id: String,
	text: String,
	bg: Color,
	border: Color,
	lbl_name: String
) -> PanelContainer:
	var p := _UI.panel(parent, _UI.sb(bg, border, 1, 3, 8.0, 3.0), pill_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.focus_mode = Control.FOCUS_ALL
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var r := _UI.hbox(p, 5)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		var ic: TextureRect = _UI.tex_rect(r, t, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.lbl(r, text, 13, Illustrated.BONE, false, &"RowLabel", lbl_name)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


static func _origin_icon_id(oid: String) -> String:
	match oid.strip_edges().to_lower():
		"tong_mon", "sect", "sect_disciple":
			return "win_sect"
		"tan_tu", "wanderer", "loose", "loose_cultivator":
			return "sym_travel"
		"gia_toc", "noble", "clan", "clan_heir":
			return "win_abode"
	return "sym_karma"


static func _make_origin_emblem(sym_id: String, active: bool = false) -> PanelContainer:
	var bg: Color = Color("#341B12") if active else Color("#24150E")
	var edge: Color = Color("#E6C068") if active else Illustrated.BRASS
	var p := _UI.panel(
		null,
		_UI.sb(bg, edge, 2, 21, 5.0, 5.0, 2 if active else 1, Color(0.08, 0.04, 0.02, 0.35)),
		"OriginEmblem"
	)
	p.custom_minimum_size = Vector2(42, 42)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		t = UiSymbols.tex("sym_karma")
	if t != null:
		var ic: TextureRect = _UI.tex_rect(p, t, Vector2(26, 26), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func _extract_year_from_epitaph(ep: String) -> int:
	if ep == "":
		return 0
	var re := RegEx.new()
	re.compile("(?i)(?:year|năm)\\s+(\\d{2,5})")
	var m: RegExMatch = re.search(ep)
	if m != null and m.get_string(1).is_valid_int():
		return int(m.get_string(1))
	return 0


static func _realm_display_name(idx: int, is_en: bool) -> String:
	const EN_REALMS := ["Qi Refining", "Foundation Establishment", "Core Formation", "Nascent Soul", "Deity Transformation"]
	const VI_REALMS := ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần"]
	var i: int = clampi(idx, 0, EN_REALMS.size() - 1)
	return EN_REALMS[i] if is_en else VI_REALMS[i]


static func _resolve_realm_index(d: Dictionary, realm_text: String) -> int:
	if d.has("realm_index"):
		return clampi(int(d.get("realm_index", 0)), 0, 4)
	var rid: String = UiSymbols.realm_id_from_text(realm_text)
	if rid != "":
		var idx: int = UiSymbols.REALM_IDS.find(rid)
		if idx >= 0:
			return idx
	var low: String = realm_text.to_lower()
	if low.contains("four great realms"):
		return 4
	if low.contains("three great realms") or low.contains("three bottlenecks"):
		return 3
	if low.contains("two great realms"):
		return 2
	return 0
