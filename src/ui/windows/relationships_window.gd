class_name RelationshipsWindow
extends GameWindow
## The relationships page (design/ux/relationships-page.md) in the window host: a surface-locked parchment capacity
## bar, search, sort, and unified Rosewood filter tab strip in a sticky header; the player's ties grouped Pinned,
## Feuds, Soft ties and debts, then people met with no tie under brass-filigree section headers.
## Illustrated (Wave 5B Rosewood Campaign Table): each contact card pairs a dark-wood brass-rimmed portrait socket
## (head-cropped via Illustrated.top_crop_square + hero frame accent) with a realm crest, sect badge, painted tie
## badges (tie_*.png + jade/vermilion wax seals + carved strength strokes), center-0 attitude micro-gauge, and
## carved secondary quick-action buttons (Inspect / Pin). Read-only view (ADR-0006): requests person windows via
## [signal GameWindow.open_requested] ("person") and outliner pinning via [signal GameWindow.action_requested].

## ui_windows.json (tie_kinds).
var cfg: Dictionary = {}
## Reduced motion flag propagated from PlayerSettings.
var reduced_motion: bool = false
## Optional read-only callback returning [method GameQuery.giang_ho_social_view] when not embedded in `view`.
var giang_ho_social_reader: Callable = Callable()

const BOND_TIE_KINDS := ["dao_lu", "companion", "ket_nghia"]
const HERO_FRAME_TIE_KINDS := ["dao_lu", "companion", "ket_nghia", "master", "disciple", "kin", "feud"]

const GROUPS := [["pinned", "Pinned"], ["feud", "Feuds"], ["soft", "Soft ties and debts"], ["met", "Met, no tie"]]
const GROUP_CHIP_ICONS := {
	"pinned": "tie_dao_lu",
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

var _search := LineEdit.new()
var _count := Label.new()
var _sort: String = "kind"
var _groups_off: Dictionary = {}
var _rows: Array = []  # [Control, folded search text]
var _adoptable_by_id: Dictionary = {}  # npc_id -> candidate dict from session.adoptable_child_candidates()
var _social_dao_lu_by_id: Dictionary = {}
var _social_disciple_by_id: Dictionary = {}
var _social_master_by_id: Dictionary = {}
var _social_companion_by_id: Dictionary = {}
var _social_sibling_by_id: Dictionary = {}
var _social_feud_by_id: Dictionary = {}
var _social_protector: Dictionary = {}
var _social_comp_guard: Dictionary = {}
var _social_feuds_meta: Dictionary = {}
var _seen_bond_keys: Dictionary = {}
var _has_bond_baseline: bool = false


## Enriches a [method GameQuery.relationships] view with eligible living NPCs from
## [method GameSession.adoptable_child_candidates] without mutating the source dictionary.
static func enrich_with_adoptable_candidates(rel_view: Dictionary, candidates: Array) -> Dictionary:
	var out: Dictionary = rel_view.duplicate(true)
	out["adoptable_child_candidates"] = candidates.duplicate(true)
	return out


## Enriches a [method GameQuery.relationships] view with [method GameQuery.giang_ho_social_view] (`T2-07`)
## without mutating the source dictionary.
static func enrich_with_giang_ho_social(rel_view: Dictionary, social_view: Dictionary) -> Dictionary:
	var out: Dictionary = rel_view.duplicate(true)
	if not social_view.is_empty():
		out["giang_ho_social"] = social_view.duplicate(true)
	return out


func _t_or(key: String, en_fallback: String, vi_fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if key != "" and l.has_key(key):
			return l.t(key, params)
		var code: String = l.active_locale()
		var base: String = vi_fallback if code == "vi" else en_fallback
		if code == Loc.PSEUDO_LOCALE:
			base = l.pseudo_transform(base)
		return l.substitute_tokens(base, params)
	var out: String = en_fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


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
	_adoptable_by_id.clear()
	_clear_social_index()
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


## The label of tie kind [param k]: "Vietnamese (English)" paired with its painted tie_*.png icon.
func kind_label(k: String) -> String:
	var t: Array = Array(cfg.get("tie_kinds", {}).get(k, ["-", k, k]))
	return "%s (%s)" % [str(t[1]), _t_dyn(str(t[2]))]


## The painted dark-tile icon of tie kind [param k] (reads ui_windows.json tie_kinds[k][0] when res://, else
## UiSymbols tie_<kind>, assets/icons/ui/tie_<kind>.png, or assets/icons/ties/<kind>.png), or "".
static func kind_icon(k: String, tie_cfg: Dictionary = {}) -> String:
	var row: Variant = tie_cfg.get(k, [])
	if row is Array and not (row as Array).is_empty():
		var cfg_p: String = str((row as Array)[0])
		if cfg_p.begins_with("res://") and ResourceLoader.exists(cfg_p):
			return cfg_p
	var sym_p: String = UiSymbols.path("tie_" + k)
	if sym_p != "":
		return sym_p
	var p_ui: String = "res://assets/icons/ui/tie_%s.png" % k
	if ResourceLoader.exists(p_ui):
		return p_ui
	var p_ties: String = "res://assets/icons/ties/%s.png" % k
	return p_ties if ResourceLoader.exists(p_ties) else ""


## Numeric strength stroke count (1..3) for a tie strength band (`faint` -> 1, `firm` -> 2, `deep` -> 3).
static func band_strokes(band: String) -> int:
	return int({"faint": 1, "firm": 2, "deep": 3}.get(band, 0))


## Compact text representation of a strength band (`faint` -> "1/3", `firm` -> "2/3", `deep` -> "3/3").
static func band_pips(band: String) -> String:
	return str({"faint": "1/3", "firm": "2/3", "deep": "3/3"}.get(band, ""))


func _clear_social_index() -> void:
	_social_dao_lu_by_id.clear()
	_social_disciple_by_id.clear()
	_social_master_by_id.clear()
	_social_companion_by_id.clear()
	_social_sibling_by_id.clear()
	_social_feud_by_id.clear()
	_social_protector = {}
	_social_comp_guard = {}
	_social_feuds_meta = {}


func _resolve_giang_ho_social(v: Dictionary) -> Dictionary:
	var raw_s: Variant = v.get("giang_ho_social", v.get("giang_ho_social_view", null))
	if raw_s is Dictionary and not (raw_s as Dictionary).is_empty():
		return raw_s as Dictionary
	if giang_ho_social_reader.is_valid():
		var res: Variant = giang_ho_social_reader.call()
		if res is Dictionary:
			return res as Dictionary
	return {}


func _index_giang_ho_social(social: Dictionary) -> void:
	_clear_social_index()
	if social.is_empty() or not bool(social.get("ok", true)):
		return
	var dl_blk: Dictionary = Dictionary(social.get("dao_lu", {}))
	for raw_sp in Array(dl_blk.get("spouses", [])):
		if raw_sp is Dictionary:
			var sid: String = str((raw_sp as Dictionary).get("id", ""))
			if sid != "":
				_social_dao_lu_by_id[sid] = raw_sp as Dictionary
	var sd_blk: Dictionary = Dictionary(social.get("su_do", {}))
	_social_protector = Dictionary(sd_blk.get("protector", {}))
	for raw_d in Array(sd_blk.get("disciples", [])):
		if raw_d is Dictionary:
			var did: String = str((raw_d as Dictionary).get("id", ""))
			if did != "":
				_social_disciple_by_id[did] = raw_d as Dictionary
	for raw_m in Array(sd_blk.get("masters", [])):
		if raw_m is Dictionary:
			var mid: String = str((raw_m as Dictionary).get("id", ""))
			if mid != "":
				_social_master_by_id[mid] = raw_m as Dictionary
	var cmp_blk: Dictionary = Dictionary(social.get("companions", {}))
	_social_comp_guard = Dictionary(cmp_blk.get("guard", {}))
	for raw_cp in Array(cmp_blk.get("active", [])):
		if raw_cp is Dictionary:
			var cid: String = str((raw_cp as Dictionary).get("id", ""))
			if cid != "":
				_social_companion_by_id[cid] = raw_cp as Dictionary
	for raw_sb in Array(social.get("sworn_siblings", [])):
		if raw_sb is Dictionary:
			var sbid: String = str((raw_sb as Dictionary).get("id", ""))
			if sbid != "":
				_social_sibling_by_id[sbid] = raw_sb as Dictionary
	var fd_blk: Dictionary = Dictionary(social.get("feuds", {}))
	_social_feuds_meta = fd_blk
	for raw_fd in Array(fd_blk.get("rivals", [])):
		if raw_fd is Dictionary:
			var fid: String = str((raw_fd as Dictionary).get("id", ""))
			if fid != "":
				_social_feud_by_id[fid] = raw_fd as Dictionary


func _build() -> void:
	var v: Dictionary = view
	_rows.clear()
	_adoptable_by_id.clear()
	_index_giang_ho_social(_resolve_giang_ho_social(v))
	var adoptable_list: Array = []
	for raw_ac in Array(v.get("adoptable_child_candidates", v.get("adoptable_candidates", []))):
		if raw_ac is Dictionary:
			var acd: Dictionary = raw_ac as Dictionary
			var acid: String = str(acd.get("id", "")).strip_edges()
			if acid != "" and not _adoptable_by_id.has(acid):
				_adoptable_by_id[acid] = acd
				adoptable_list.append(acd)
	if bool(v.get("gone", false)):
		var gone_lbl: Label = line(_t("ui.char.this_window_s_subject_is_gone"))
		_UI.apply_surface_ink(gone_lbl, &"paper", true)
		return
	if bool(v.get("off", false)):
		var off_lbl: Label = line(_t("ui.rel.relationships_are_switched_off_in_this_build"))
		_UI.apply_surface_ink(off_lbl, &"paper", true)
		return

	var ties: Array = Array(v.get("ties", []))
	var met_list: Array = Array(v.get("met", []))
	var group_rows: Dictionary = {}
	for g in GROUPS:
		var gk0: String = str(g[0])
		if gk0 == "met":
			group_rows[gk0] = met_list.duplicate()
		else:
			group_rows[gk0] = ties.filter(func(t): return str(t.group) == gk0)

	_build_header(v, ties.size() + met_list.size(), group_rows)

	if ties.is_empty():
		var empty_lbl: Label = line(_t("ui.rel.you_hold_no_ties_yet"))
		_UI.apply_surface_ink(empty_lbl, &"paper", true)

	var ground: VBoxContainer = Illustrated.ground(body, 5 if compact else 7)
	if not adoptable_list.is_empty():
		_build_adoptable_candidates_strip(ground, adoptable_list)
	for g in GROUPS:
		var gk: String = str(g[0])
		var sec_ic: String = str(GROUP_SECTION_ICONS.get(gk, "win_relationships"))
		var rows: Array = Array(group_rows.get(gk, []))
		var is_hidden: bool = _groups_off.has(gk)
		var box: VBoxContainer = _section_inset(ground, gk, _t_dyn(str(g[1])), rows.size(), sec_ic, is_hidden)
		if is_hidden:
			var hid_lbl: Label = line("  " + _t("ui.rel.hidden_by_the_filter"), box)
			_UI.apply_surface_ink(hid_lbl, &"paper", true)
			continue
		rows.sort_custom(_sorter(gk))
		if rows.is_empty():
			var none_lbl: Label = line("  " + _t("ui.fight.none"), box)
			_UI.apply_surface_ink(none_lbl, &"paper", true)
			continue
		var grid: GridContainer = Illustrated.grid(box, 1 if compact else 2, 6)
		for r in rows:
			if gk == "met":
				_met_row(r, grid)
			else:
				_tie_row(r, grid)

	_set_btn_icon(bar_open(_t("ui.map.character"), "character"), "win_character", 15)
	_on_search(_search.text)


func _build_adoptable_candidates_strip(parent: Control, candidates: Array) -> void:
	var box: VBoxContainer = Illustrated.inset(parent, "", true)
	box.get_parent().name = "AdoptableCandidatesStrip"
	box.add_theme_constant_override(&"separation", 4 if compact else 5)
	var count_pill: PanelContainer = _make_section_count_pill("pinned", candidates.size(), false)
	var hdr: HBoxContainer = Illustrated.brass_section_header(
		box,
		_t_or(
			"ui.rel.adoptable_candidates_heading",
			"Adoptable Candidates ({p0})",
			"Ứng viên có thể nhận nghĩa tử ({p0})",
			{"p0": candidates.size()}
		),
		UiSymbols.tex("tie_kin"),
		count_pill
	)
	hdr.name = "SectionHeader_adoptable_candidates"
	var hint_lbl := _UI.wlbl(
		box,
		_t_or(
			"ui.rel.adoptable_candidates_hint",
			"Eligible disciples and local unparented orphans you can formally adopt as your child (0 seasons).",
			"Đệ tử và cô nhi bản địa đủ điều kiện có thể chính thức nhận làm nghĩa tử (0 mùa)."
		),
		12,
		Color(Illustrated.INK, 0.82),
		&"",
		"AdoptableCandidatesHint",
		true
	)
	hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grid: GridContainer = Illustrated.grid(box, 1 if compact else 2, 6)
	grid.name = "AdoptableCandidatesGrid"
	for raw_c in candidates:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		var cid: String = str(cd.get("id", "")).strip_edges()
		if cid == "":
			continue
		var cname: String = str(cd.get("name", cid))
		var is_disc: bool = bool(cd.get("is_disciple", false))
		var role_note: String = (
			_t_or("ui.rel.adopt_role_disciple", "Eligible Disciple", "Đệ tử đủ điều kiện")
			if is_disc
			else _t_or("ui.rel.adopt_role_orphan", "Unparented Orphan", "Cô nhi không cha mẹ")
		)
		var realm_s: String = str(cd.get("realm_label", cd.get("realm", ""))).strip_edges()
		var age_n: int = int(roundf(float(cd.get("age", 0.0))))
		var ccard := _UI.panel(
			grid,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 2),
			"AdoptableCandidate_" + cid,
			true
		)
		var crow := _UI.hbox(ccard, 8, "", true)
		var info_col := _UI.vbox(crow, 2, "", true)
		var top_r := _UI.hflow(info_col, 6, 2)
		var nlink := _UI.link(top_r, cname)
		LinkStyle.apply(nlink, "person", "friend" if int(cd.get("attitude", 0)) >= 30 else "neutral", "paper")
		nlink.pressed.connect(func(): open_requested.emit("person", cid, ""))
		nlink.accessibility_name = _t("ui.rel.open", {"p0": cname})
		_UI.icon_pill(
			top_r,
			"tie_disciple" if is_disc else "tie_kin",
			role_note,
			Color("#24150E"),
			Illustrated.BRASS,
			Color("#F5E2AC"),
			11,
			13,
			"AdoptRolePill_" + cid
		)
		var meta_bits: PackedStringArray = PackedStringArray()
		if realm_s != "":
			meta_bits.append(realm_s)
		if age_n > 0:
			meta_bits.append(_t("ui.succession.age_only", {"p0": age_n}))
		if not meta_bits.is_empty():
			_UI.wlbl(info_col, " · ".join(meta_bits), 12, Color(Illustrated.INK, 0.8), &"", "", true)
		var adopt_lbl: String = _t_or("ui.rel.adopt_as_child", "Adopt as Child", "Nhận nghĩa tử")
		var adopt_btn := _UI.btn(
			crow,
			adopt_lbl,
			func(): action_requested.emit("adopt_disciple_as_child", [cid]),
			"AdoptCandidateBtn_" + cid,
			&"",
			Vector2.ZERO,
			{
				"title": adopt_lbl,
				"fact": "%s · %s" % [cname, role_note],
				"summary": _t_or(
					"ui.rel.adopt_as_child_tip",
					"Formally adopt {p0} as your child (0 seasons), unlocking child lineage and heir succession.",
					"Chính thức nhận {p0} làm nghĩa tử (0 mùa), mở khóa huyết mạch kế thừa.",
					{"p0": cname}
				),
			},
			locked
		)
		_style_card_action_btn(adopt_btn, compact)
		_set_btn_icon(adopt_btn, "tie_kin", 14, 4)
		adopt_btn.accessibility_name = "%s %s" % [adopt_lbl, cname]
		_rows.append([ccard, TextNorm.fold(cname)])


func _build_header(v: Dictionary, total_count: int, group_rows: Dictionary) -> void:
	header.add_theme_constant_override(&"separation", 3 if compact else 4)

	# Row 1: Surface-locked parchment metadata bar (R-1: dark ink >= 4.5:1 on paper).
	var summary_row: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	summary_row.add_theme_constant_override(&"separation", 8)
	var cap_group := _UI.hbox(summary_row, 6, "CapSummaryGroup")
	cap_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
	var cap_line: Label = _UI.lbl(cap_group, cap_txt, 13 if compact else 14, null, false, &"", "CapSummaryLabel")
	_UI.apply_surface_ink(cap_line, &"paper", false)
	cap_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(
		cap_line, {"title": _t("ui.rel.the_cap"), "summary": _t("ui.rel.pinned_ties_kin_master_and_disciple_sworn_si")}
	)

	var ev: Dictionary = v.get("next_evict", {})
	var ev_group := _UI.hbox(summary_row, 5, "EvictSummaryGroup", true)
	ev_group.alignment = BoxContainer.ALIGNMENT_END if not compact else BoxContainer.ALIGNMENT_BEGIN
	ev_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ev_seal_tex: Texture2D = UiSymbols.ornament_texture("seal_vermilion" if not ev.is_empty() else "seal_jade")
	if ev_seal_tex != null:
		var ev_seal: TextureRect = _UI.tex_rect(
			ev_group, ev_seal_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderStatusSeal"
		)
		ev_seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ev_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var evl: Label = _UI.wlbl(ev_group, "", 12 if compact else 13, null, &"RowLabel", "EvictSummaryLabel", true)
	evl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if not compact else HORIZONTAL_ALIGNMENT_LEFT
	evl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not ev.is_empty():
		evl.text = _t(
			"ui.rel.next_to_go_if_a_new_tie_forms",
			{"p0": str(ev.partner), "p1": kind_label(str(ev.kind)), "p2": _t_dyn(str(ev.band))}
		)
		_UI.apply_surface_ink(evl, &"paper", false, &"bad")
	else:
		evl.text = _t("ui.rel.room_for_more_soft_ties_or_debts", {"p0": int(v.get("room", 0))})
		_UI.apply_surface_ink(evl, &"paper", true)
	TooltipLayer.set_tip(
		evl,
		{"title": _t("ui.rel.who_goes_first"), "summary": _t("ui.rel.the_weakest_soft_tie_or_debt_then_the_oldest")}
	)

	# Row 2: Search (min_w >= 148 px, R-6) + match counter + Rosewood Sort OptionButton.
	var search_row := _UI.hbox(header, 6, "SearchSortRow")
	_search.placeholder_text = _t("ui.rel.search_people_ctrl_f")
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(148.0 if compact else 184.0, 26.0 if compact else 30.0)
	_UI.ctl(_search, {"a11y": _t("ui.rel.search_people"), "sfh": Control.SIZE_EXPAND_FILL})
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	search_row.add_child(_search)
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	_UI.apply_surface_ink(_count, &"paper", true)
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	search_row.add_child(_count)
	var sort := OptionButton.new()
	sort.name = "Sort"
	sort.custom_minimum_size = Vector2(126.0 if compact else 144.0, 26.0 if compact else 30.0)
	sort.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sort.get_popup().max_size = Vector2i(360, 320)
	for i in SORTS.size():
		sort.add_item(_t("ui.rel.sort", {"p0": _t_dyn(SORTS[i])}), i)
		if SORTS[i] == _sort:
			sort.select(i)
	sort.accessibility_name = _t("ui.rel.sort_by")
	_UI.style_sort_option(sort, compact)
	sort.item_selected.connect(_on_sort)
	search_row.add_child(sort)

	# Row 3: Unified Rosewood Tab Strip (R-3 Single Tab-Bar SSOT — zero cinnabar, zero frameless parchment tabs).
	var active_tab_id: String = _active_filter_tab_id()
	var tab_defs: Array = [
		{
			"id": "all",
			"name": "Chip_all",
			"label": "%s (%d)" % [_t("ui.inv.all"), total_count],
			"icon_id": "win_relationships",
			"a11y": "%s (%d)" % [_t("ui.inv.all"), total_count],
		}
	]
	for g in GROUPS:
		var gk_tab: String = str(g[0])
		var g_cnt: int = Array(group_rows.get(gk_tab, [])).size()
		var g_lbl: String = _t_dyn(str(g[1]))
		tab_defs.append(
			{
				"id": gk_tab,
				"name": "Chip_" + gk_tab,
				"label": "%s (%d)" % [g_lbl, g_cnt],
				"icon_id": str(GROUP_CHIP_ICONS.get(gk_tab, "win_relationships")),
				"a11y": "%s (%d)" % [g_lbl, g_cnt],
			}
		)
	var tab_strip_ctl: Control = _UI.tab_strip(header, tab_defs, active_tab_id, _on_filter_tab, compact)
	tab_strip_ctl.name = "FilterTabStrip"
	if active_tab_id == "":
		var btn_map: Dictionary = Dictionary(tab_strip_ctl.get_meta(&"tab_buttons", {}))
		for tid in btn_map:
			var b: Variant = btn_map[tid]
			if not (b is Button):
				continue
			var tb := b as Button
			var is_on: bool = str(tid) != "all" and not _groups_off.has(str(tid))
			tb.button_pressed = is_on
			_UI.style_active_tab(tb, is_on, compact)
			tb.modulate.a = 1.0 if (str(tid) == "all" or is_on) else 0.65


func _active_filter_tab_id() -> String:
	if _groups_off.is_empty():
		return "all"
	var enabled: Array[String] = []
	for g in GROUPS:
		var gk: String = str(g[0])
		if not _groups_off.has(gk):
			enabled.append(gk)
	return enabled[0] if enabled.size() == 1 else ""


func _on_filter_tab(tab_id: String) -> void:
	if tab_id == "all":
		_groups_off.clear()
	else:
		var cur_single: String = _active_filter_tab_id()
		if cur_single == tab_id:
			_groups_off.clear()
		else:
			_groups_off.clear()
			for g in GROUPS:
				var gk: String = str(g[0])
				if gk != tab_id:
					_groups_off[gk] = true
	_rebuild()


func _section_inset(
	parent: Control, key: String, title: String, count: int, icon_id: String, is_hidden: bool
) -> VBoxContainer:
	var col: VBoxContainer = Illustrated.inset(parent, "", true)
	col.add_theme_constant_override(&"separation", 4 if compact else 6)
	var count_pill: PanelContainer = _make_section_count_pill(key, count, is_hidden)
	var hdr: HBoxContainer = Illustrated.brass_section_header(col, title, UiSymbols.tex(icon_id), count_pill)
	hdr.name = "SectionHeader_" + key
	hdr.focus_mode = Control.FOCUS_ALL
	hdr.accessibility_name = "%s (%d)" % [title, count]
	_headings[key] = hdr
	_heading_order.append(key)
	return col


static func _make_section_count_pill(group_key: String, count: int, is_hidden: bool) -> PanelContainer:
	var bg: Color = Color("#24160F")
	var rim: Color = Illustrated.BRASS_DIM
	var seal_tex: Texture2D = null
	if not is_hidden:
		match group_key:
			"pinned":
				bg = Color("#2E1D12")
				rim = Illustrated.BRASS
				seal_tex = UiSymbols.ornament_texture("seal_jade")
			"feud":
				bg = Color("#4A1415")
				rim = Color("#D68C6E")
				seal_tex = UiSymbols.ornament_texture("seal_vermilion")
			"soft":
				bg = Color("#1F3835")
				rim = Illustrated.BRASS_DIM
				seal_tex = UiSymbols.tex("tie_debt")
			_:
				bg = Color("#2A1B12")
				rim = Illustrated.BRASS_DIM
				seal_tex = UiSymbols.tex("bubble_people")
	var sb: StyleBoxFlat = _UI.sb(bg, rim, 1, 3, 6.0, 2.0)
	var pill: PanelContainer = _UI.panel(null, sb, "SectionCountPill_" + group_key)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _UI.hbox(pill, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if seal_tex != null:
		var ic: TextureRect = _UI.tex_rect(
			row, seal_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SectionSeal"
		)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl: Label = _UI.lbl(
		row, str(count), 12, Color("#FFF4D8") if not is_hidden else Color("#B5A58A"), false, &"", "SectionCountLabel"
	)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pill


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _set_btn_tex(b: Button, t: Texture2D, px: int = 14, sep: int = 4) -> void:
	if b == null or t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _style_card_action_btn(b: Button, is_compact: bool) -> void:
	var pad_x: float = 7.0 if is_compact else 9.0
	var pad_y: float = 2.0 if is_compact else 3.0
	var norm: StyleBoxFlat = _UI.sb(Color("#2A1A12"), Illustrated.BRASS_DIM, 1, 3, pad_x, pad_y)
	var hov: StyleBoxFlat = _UI.sb_dup(norm, Color("#3B251A"), Illustrated.BRASS)
	var prs: StyleBoxFlat = _UI.sb_dup(norm, Color("#1D110B"), Color("#E8C166"))
	var dis: StyleBoxFlat = _UI.sb_dup(norm, Color("#241913"), Illustrated.SEPIA)
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		true,
		{
			"c": Illustrated.BONE,
			"h": Color("#FFF4D8"),
			"f": Illustrated.BONE,
			"p": Illustrated.BRASS,
			"d": Color("#9E8E72"),
		},
		12 if is_compact else 13
	)
	b.custom_minimum_size = Vector2(0.0, 24.0 if is_compact else 26.0)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER


static func _attitude_color(att: int) -> Color:
	if att > 0:
		return RosewoodTheme.semantic_good_paper()
	if att < 0:
		return RosewoodTheme.semantic_bad_paper()
	return Illustrated.GILT


static func _make_attitude_bar(att: int, is_compact: bool = false) -> PanelContainer:
	var bar_w: float = 58.0 if is_compact else 68.0
	var bar_h: float = 7.0
	var frame := PanelContainer.new()
	frame.name = "AttitudeMiniBar"
	frame.custom_minimum_size = Vector2(bar_w, bar_h)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_END
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#24160F"), Illustrated.BRASS_DIM, 1, 0.0, 2))
	var fill := Control.new()
	fill.custom_minimum_size = Vector2(bar_w - 2.0, bar_h - 2.0)
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clamped_att: int = clampi(att, -100, 100)
	fill.draw.connect(
		func():
			var w: float = fill.size.x
			var h: float = fill.size.y
			var mid: float = w * 0.5
			fill.draw_rect(Rect2(w * 0.25, 0.0, 1.0, h), Color(Illustrated.BRASS_DIM, 0.35))
			fill.draw_rect(Rect2(w * 0.75, 0.0, 1.0, h), Color(Illustrated.BRASS_DIM, 0.35))
			if clamped_att > 0:
				var fw: float = maxf(2.0, (float(clamped_att) / 100.0) * mid)
				fill.draw_rect(Rect2(mid, 0.0, minf(fw, w - mid), h), RosewoodTheme.semantic_good_bar())
			elif clamped_att < 0:
				var fw: float = maxf(2.0, (float(-clamped_att) / 100.0) * mid)
				fill.draw_rect(Rect2(maxf(0.0, mid - fw), 0.0, minf(fw, mid), h), RosewoodTheme.semantic_bad_bar())
			fill.draw_rect(Rect2(mid - 0.75, 0.0, 1.5, h), Illustrated.BRASS)
	)
	frame.add_child(fill)
	return frame


static func _realm_index_from_row(d: Dictionary) -> int:
	return UiSymbols.realm_index_of(d)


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
		var ta: bool = ka.any(func(k): return k is Dictionary and str((k as Dictionary).get("direction", "")) == "toward_you")
		var tb: bool = kb.any(func(k): return k is Dictionary and str((k as Dictionary).get("direction", "")) == "toward_you")
		if group == "feud" and ta != tb:
			return ta
		var na: String = str(ka[0].kind) if not ka.is_empty() else ""
		var nb: String = str(kb[0].kind) if not kb.is_empty() else ""
		return na < nb if na != nb else str(a.get("partner", "")) < str(b.get("partner", ""))


func _make_portrait_socket(d: Dictionary, px: float, group_key: String, is_dead: bool) -> PanelContainer:
	var use_hero: bool = group_key in ["pinned", "feud"]
	if not use_hero:
		for raw_k in Array(d.get("kinds", [])):
			if raw_k is Dictionary and str((raw_k as Dictionary).get("kind", "")) in HERO_FRAME_TIE_KINDS:
				use_hero = true
				break
	var rim_col: Color = Illustrated.BRASS_DIM
	var bw: int = 1
	if group_key == "pinned":
		rim_col = Illustrated.BRASS
		bw = 2
	elif group_key == "feud":
		rim_col = Illustrated.CINNABAR.lerp(Illustrated.BRASS, 0.35)
		bw = 2
	elif use_hero:
		rim_col = Illustrated.BRASS
		bw = 2

	var sock := PanelContainer.new()
	sock.name = "PortraitSocket"
	sock.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#22150E"), rim_col, bw, 2.0, 3))
	var sock_sz: Vector2 = Vector2(px, roundf(px * 1.28)) if use_hero else Vector2(px + 4.0, px + 4.0)
	var art_sz: Vector2 = Vector2(px, roundf(px * 1.28)) if use_hero else Vector2(px, px)
	sock.custom_minimum_size = sock_sz
	sock.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sock.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var raw_tex: Texture2D = PortraitPicker.texture_for(d.get("portrait", {}))
	var art: TextureRect
	if raw_tex != null:
		var display_tex: Texture2D = raw_tex if use_hero else Illustrated.top_crop_square(raw_tex)
		art = _UI.tex_rect(sock, display_tex, art_sz, TextureRect.STRETCH_KEEP_ASPECT_COVERED, "PortraitArt")
		art.clip_contents = true
		if is_dead and not use_hero:
			art.modulate = Color(0.68, 0.65, 0.62, 0.85)
	else:
		art = _UI.tex_rect(sock, PlaceholderArt.texture(), art_sz, TextureRect.STRETCH_TILE, "PortraitArt")
		art.set_meta("placeholder", true)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if use_hero:
		var ridx: int = _realm_index_from_row(d)
		var f_ov: TextureRect = Illustrated.attach_realm_portrait_frame(sock, ridx, "PortraitHeroFrame", is_dead)
		if f_ov != null and group_key == "feud":
			f_ov.modulate = (
				f_ov.modulate * Color(1.0, 0.84, 0.82, 1.0)
				if is_dead
				else Color(1.0, 0.72, 0.68, 0.92)
			)
	return sock


static func _card_stylebox(group_key: String) -> StyleBoxFlat:
	var accent: Color = Illustrated.SEPIA
	var edge: Color = Color(Illustrated.SEPIA, 0.82)
	match group_key:
		"pinned":
			accent = Illustrated.BRASS
			edge = Color(Illustrated.BRASS_DIM, 0.92)
		"feud":
			accent = Illustrated.CINNABAR
			edge = Illustrated.CINNABAR.lerp(Illustrated.SEPIA, 0.45)
		"soft":
			accent = Color("#2F5D58")
			edge = Color(Illustrated.SEPIA, 0.85)
	var sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER_TILE, edge, 1, 6.0, 3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sb.border_width_left = 3
	sb.border_width_bottom = 2
	if group_key in ["pinned", "feud"]:
		sb.border_color = accent
	return sb


# A person card: carved dark-wood portrait socket, name link + wax seal & attitude micro-gauge, realm crest + sect
# badge + place tag, compact 1-line painted tie pills with carved strength strokes and secondary ink detail lines,
# and crisp carved secondary quick-action buttons.
func _card(
	parent: Control,
	node_name: String,
	id: String,
	name_text: String,
	d: Dictionary,
	badges: Array,
	att: int,
	portrait_px: float,
	group_key: String
) -> PanelContainer:
	var alive: bool = bool(d.get("alive", true))
	var card := _UI.panel(parent, _card_stylebox(group_key), node_name, true)
	card.focus_mode = Control.FOCUS_ALL
	var row := _UI.hbox(card, 10)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_make_portrait_socket(d, portrait_px, group_key, not alive))

	var col := _UI.vbox(row, 3, "ContactBodyCol", true)
	var top_row := _UI.hbox(col, 6, "IdentityRow")
	var name_link := _UI.link(null, name_text)
	name_link.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_link.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	LinkStyle.apply(name_link, "person", "friend" if att >= 30 else ("hostile" if att <= -30 else "neutral"), "paper")
	name_link.pressed.connect(func(): open_requested.emit("person", id, ""))
	name_link.accessibility_name = _t("ui.rel.open", {"p0": name_text})
	top_row.add_child(name_link)

	var mood_box := _UI.vbox(top_row, 2, "MoodBox")
	mood_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	mood_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mood_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mood_hdr := _UI.hbox(mood_box, 4, "MoodHeader")
	mood_hdr.alignment = BoxContainer.ALIGNMENT_END
	mood_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_id: String = ""
	if group_key == "feud" or att <= -30:
		seal_id = "seal_vermilion"
	elif group_key == "pinned" or att >= 30:
		seal_id = "seal_jade"
	if seal_id != "":
		var seal_tex: Texture2D = UiSymbols.ornament_texture(seal_id)
		if seal_tex != null:
			var seal_ic: TextureRect = _UI.tex_rect(
				mood_hdr, seal_tex, Vector2(15, 15), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "BondSealIcon"
			)
			seal_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			seal_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mood := _UI.lbl(
		mood_hdr,
		"%s %+d" % [_t_dyn(str(d.get("band_word", ""))), att],
		12 if compact else 13,
		_attitude_color(att),
		false,
		&"RowLabel",
		"AttitudeLabel"
	)
	mood.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mood.size_flags_horizontal = Control.SIZE_SHRINK_END
	mood.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not alive:
		var l_dec: Loc = _loc()
		var dec_txt: String = (
			l_dec.t("ui.rel.deceased_short")
			if (l_dec != null and l_dec.has_key("ui.rel.deceased_short"))
			else ("† " + _t("ui.outliner.died"))
		)
		var dec_sb: StyleBoxFlat = _UI.sb(Color("#D9CCB0"), Color(Illustrated.SEPIA, 0.72), 1, 3, 5.0, 1.0)
		var dec_badge := _UI.panel(mood_hdr, dec_sb, "DeceasedBadge")
		dec_badge.size_flags_horizontal = Control.SIZE_SHRINK_END
		dec_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dec_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dec_lbl := _UI.lbl(
			dec_badge,
			dec_txt,
			11 if compact else 12,
			Color("#4A3A2C"),
			false,
			&"RowLabel",
			"DeceasedLabel"
		)
		dec_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dec_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mood_box.add_child(_make_attitude_bar(att, compact))

	# Realm crest + Sect badge + Place tag
	var who_flow := _UI.hflow(col, 5, 3, "WhoMeta")
	who_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var realm_s: String = str(d.get("realm", ""))
	var sect_s: String = str(d.get("sect", ""))
	var place_s: String = str(d.get("place", ""))
	if realm_s != "":
		var rchip := _UI.hbox(who_flow, 3, "RealmChip")
		rchip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ridx: int = _realm_index_from_row(d)
		if ridx >= 0:
			var rtex: Texture2D = UiSymbols.realm_tex(ridx)
			if rtex != null:
				var ric: TextureRect = _UI.tex_rect(
					rchip, rtex, Vector2(19, 19), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "NpcRealmCrest"
				)
				ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rlbl := _UI.lbl(rchip, realm_s, 12 if compact else 13, null, false, &"RowLabel")
		_UI.apply_surface_ink(rlbl, &"paper", false)
		rlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sect_display: String = sect_s if sect_s != "" else _t("ui.rank.loose_cultivator")
	if sect_display != "":
		var sect_sb: StyleBoxFlat = _UI.sb(Color("#CFC09A"), Color(Illustrated.SEPIA, 0.58), 1, 3, 5.0, 1.0)
		var sect_badge := _UI.panel(who_flow, sect_sb, "SectBadge")
		sect_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sect_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var schip := _UI.hbox(sect_badge, 3)
		schip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if sect_s != "":
			var stex: Texture2D = UiSymbols.tex("win_sect")
			if stex == null:
				stex = UiSymbols.tex("sect")
			if stex != null:
				var sic: TextureRect = _UI.tex_rect(schip, stex, Vector2(14, 14))
				sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var slbl := _UI.lbl(schip, sect_display, 12, null, false, &"RowLabel")
		_UI.apply_surface_ink(slbl, &"paper", sect_s == "")
		slbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if place_s != "":
		var pchip := _UI.hbox(who_flow, 3, "PlaceChip")
		pchip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ptex: Texture2D = UiSymbols.tex("win_places")
		if ptex != null:
			var pic: TextureRect = _UI.tex_rect(
				pchip, ptex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "NpcPlaceIcon"
			)
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var plbl := _UI.lbl(pchip, _t("ui.rel.at", {"p0": place_s}), 12, null, false, &"RowLabel")
		_UI.apply_surface_ink(plbl, &"paper", true)
		plbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		plbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Relationship tie badges
	if not badges.is_empty():
		var simple_flow: HFlowContainer = null
		for b in badges:
			var detail: String = str(b[3]) if b.size() > 3 else ""
			var strokes: int = int(b[4]) if b.size() > 4 else 0
			var pill: PanelContainer = _badge_pill(
				str(b[0]), Color(str(b[1])), str(b[2]) if b.size() > 2 else "", strokes
			)
			if detail == "":
				if simple_flow == null:
					simple_flow = _UI.hflow(col, 4, 3)
					simple_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
				simple_flow.add_child(pill)
			else:
				simple_flow = null
				var block := _UI.vbox(col, 2)
				block.mouse_filter = Control.MOUSE_FILTER_IGNORE
				pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				block.add_child(pill)
				var det_lbl: Label = _UI.wlbl(
					block, detail, 12 if compact else 13, Color(Illustrated.INK, 0.85), &"RowLabel", "BadgeDetail", true
				)
				det_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Giang Hồ Social Status Badges & Action Controls (`T2-07`)
	if alive:
		_attach_giang_ho_social_ui(col, id, name_text)

	# Carved secondary quick-action row (Inspect / Pin / optional Visit)
	var actions := _UI.hbox(col, 6, "CardActions")
	actions.alignment = BoxContainer.ALIGNMENT_END
	var inspect_btn := _UI.btn(
		actions,
		_t("ui.char.inspect"),
		func(): open_requested.emit("person", id, ""),
		"Inspect_" + id
	)
	_style_card_action_btn(inspect_btn, compact)
	_set_btn_icon(inspect_btn, "win_character", 14, 4)
	inspect_btn.accessibility_name = _t("ui.rel.open", {"p0": name_text})

	if alive:
		var pin_btn := _UI.btn(
			actions,
			_t("ui.char.pin"),
			func(): action_requested.emit("person_pin", [id, true]),
			"Pin_" + id,
			&"",
			Vector2.ZERO,
			null,
			locked
		)
		_style_card_action_btn(pin_btn, compact)
		var pin_tex: Texture2D = UiSymbols.ornament_texture("tooltip_pin_brass", true)
		if pin_tex == null:
			pin_tex = UiSymbols.tex("badge_star_dao")
		_set_btn_tex(pin_btn, pin_tex, 14, 4)
		pin_btn.accessibility_name = "%s %s" % [_t("ui.char.pin"), name_text]

		var place_id: String = str(d.get("place_id", ""))
		if place_id != "":
			var visit_btn := _UI.btn(
				actions,
				_t("ui.quests.stage.visit"),
				func(): action_requested.emit("person_travel", [place_id]),
				"Visit_" + id,
				&"",
				Vector2.ZERO,
				null,
				locked
			)
			_style_card_action_btn(visit_btn, compact)
			_set_btn_icon(visit_btn, "win_places", 14, 4)
			visit_btn.accessibility_name = "%s %s" % [_t("ui.quests.stage.visit"), place_s]

		if _adoptable_by_id.has(id) or bool(d.get("can_adopt_child", false)):
			var cand_info: Dictionary = Dictionary(_adoptable_by_id.get(id, {}))
			var role_note: String = (
				_t_or("ui.rel.adopt_role_disciple", "Eligible Disciple", "Đệ tử đủ điều kiện")
				if bool(cand_info.get("is_disciple", false))
				else _t_or("ui.rel.adopt_role_orphan", "Unparented Orphan", "Cô nhi không cha mẹ")
			)
			var adopt_lbl: String = _t_or("ui.rel.adopt_as_child", "Adopt as Child", "Nhận nghĩa tử")
			var adopt_btn := _UI.btn(
				actions,
				adopt_lbl,
				func(): action_requested.emit("adopt_disciple_as_child", [id]),
				"AdoptChild_" + id,
				&"",
				Vector2.ZERO,
				{
					"title": adopt_lbl,
					"fact": "%s · %s" % [name_text, role_note],
					"summary": _t_or(
						"ui.rel.adopt_as_child_tip",
						"Formally adopt {p0} as your child (0 seasons), unlocking child lineage and heir succession.",
						"Chính thức nhận {p0} làm nghĩa tử (0 mùa), mở khóa huyết mạch kế thừa.",
						{"p0": name_text}
					),
				},
				locked
			)
			_style_card_action_btn(adopt_btn, compact)
			_set_btn_icon(adopt_btn, "tie_kin", 14, 4)
			adopt_btn.accessibility_name = "%s %s" % [adopt_lbl, name_text]

	return card


func _attach_giang_ho_social_ui(col: VBoxContainer, id: String, name_text: String) -> void:
	var dl_d: Dictionary = Dictionary(_social_dao_lu_by_id.get(id, {}))
	var disc_d: Dictionary = Dictionary(_social_disciple_by_id.get(id, {}))
	var mast_d: Dictionary = Dictionary(_social_master_by_id.get(id, {}))
	var comp_d: Dictionary = Dictionary(_social_companion_by_id.get(id, {}))
	var sib_d: Dictionary = Dictionary(_social_sibling_by_id.get(id, {}))
	var feud_d: Dictionary = Dictionary(_social_feud_by_id.get(id, {}))
	if dl_d.is_empty() and disc_d.is_empty() and mast_d.is_empty() and comp_d.is_empty() and sib_d.is_empty() and feud_d.is_empty():
		return

	var badge_flow: HFlowContainer = null
	var ensure_badges := func() -> HFlowContainer:
		if badge_flow == null:
			badge_flow = _UI.hflow(col, 5, 3, "GiangHoBadgesRow_" + id)
			badge_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return badge_flow

	# 1. Dao Lu Co-Residing status badge
	if not dl_d.is_empty() and bool(dl_d.get("co_residing", false)):
		var cult_pct: float = float(dl_d.get("daolu_cult_pct", 8.0))
		var cr_pill := _UI.icon_pill(
			ensure_badges.call(),
			"tie_dao_lu",
			_t_or(
				"ui.rel.dao_lu_co_residing_badge",
				"Co-Residing (+{p0}% Cult.)",
				"Đồng Cư Động Phủ (+{p0}% Tu Luyện)",
				{"p0": "%.0f" % cult_pct}
			),
			Color("#1D3B2A"),
			Illustrated.BRASS,
			Color("#E8F5D6"),
			11,
			13,
			"CoResidingBadge_" + id
		)
		cr_pill.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			cr_pill,
			{
				"title": _t_or("ui.rel.co_reside_title", "Co-Reside (Đồng Cư Động Phủ)", "Đồng Cư Động Phủ"),
				"summary": _t_or(
					"ui.rel.dao_lu_co_residing_tip",
					"{name} resides at your cave abode, granting +{pct}% cultivation speed when meditating together.",
					"{name} đang đồng cư tại động phủ của bạn, tăng +{pct}% tốc độ tu luyện khi cùng bế quan.",
					{"name": name_text, "pct": "%.0f" % cult_pct}
				),
			}
		)

	# 2. Su Do / Protector (Hộ Pháp) active badge
	var su_do_ref: Dictionary = disc_d if not disc_d.is_empty() else mast_d
	var can_prot: bool = bool(su_do_ref.get("can_protect", false))
	var prot_active: bool = bool(_social_protector.get("active", false)) and (
		str(_social_protector.get("protector_id", "")) == id or can_prot
	)
	if not su_do_ref.is_empty() and (can_prot or prot_active):
		var prot_bonus: float = float(_social_protector.get("bonus_pct", _social_protector.get("breakthrough_bonus_pct", 0.0)))
		var hp_lbl: String = (
			_t_or("ui.rel.ho_phap_active_pct", "Hộ Pháp Active (+{p0}%)", "Hộ Pháp (+{p0}%)", {"p0": "%.0f" % prot_bonus})
			if prot_bonus > 0.0
			else _t_or("ui.rel.ho_phap_active", "Hộ Pháp Protector Active", "Hộ Pháp Đột Phá")
		)
		var hp_pill := _UI.icon_pill(
			ensure_badges.call(),
			"badge_star_dao",
			hp_lbl,
			Color("#1D3B2A"),
			Illustrated.BRASS,
			Color("#FFF0B8"),
			11,
			13,
			"BreakthroughProtectorBadge_" + id
		)
		hp_pill.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			hp_pill,
			{
				"title": _t_or("ui.rel.ho_phap_title", "Breakthrough Protector (Hộ Pháp)", "Hộ Pháp Đột Phá"),
				"summary": _t_or(
					"ui.rel.ho_phap_tip",
					"{name} is co-located with you and stands guard as Hộ Pháp during your breakthroughs.",
					"{name} đang ở cùng chỗ với bạn và sẽ đứng ra Hộ Pháp khi bạn đột phá cảnh giới.",
					{"name": name_text}
				),
			}
		)

	# 3. Traveling Companion Travel-Guard badge
	if not comp_d.is_empty() and (bool(comp_d.get("co_located", false)) or bool(_social_comp_guard.get("active", false))):
		var hmult: float = float(_social_comp_guard.get("hazard_mult", 0.8))
		var red_pct: int = maxi(0, roundi((1.0 - hmult) * 100.0))
		var tg_lbl: String = (
			_t_or("ui.rel.companion_guard_pct", "Travel Guard (-{p0}% Ambush)", "Hộ Hành (-{p0}% Phục Kích)", {"p0": red_pct})
			if red_pct > 0
			else _t_or("ui.rel.companion_guard_active", "Travel Guard Active", "Đang Hộ Hành")
		)
		var tg_pill := _UI.icon_pill(
			ensure_badges.call(),
			"tie_companion",
			tg_lbl,
			Color("#233746"),
			Illustrated.BRASS,
			Color("#E5F2FF"),
			11,
			13,
			"CompanionTravelGuardBadge_" + id
		)
		tg_pill.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			tg_pill,
			{
				"title": _t_or("ui.rel.companion_guard_title", "Companion Travel Guard", "Đồng Hành Hộ Vệ"),
				"summary": _t_or(
					"ui.rel.companion_guard_tip",
					"{name} travels alongside you, reducing road ambush hazard and vendetta risk.",
					"{name} đồng hành cùng bạn, giảm nguy cơ phục kích trên đường và hiểm họa thù địch.",
					{"name": name_text}
				),
			}
		)

	# 4. Feud Vendetta Heat & Alarm Protection badges
	if not feud_d.is_empty():
		var in_reg: bool = bool(feud_d.get("in_player_region", false))
		var ambush_p: float = float(_social_feuds_meta.get("estimated_ambush_chance", 0.0))
		var cd_left: int = int(_social_feuds_meta.get("cooldown_left", 0))
		var alarm_on: bool = bool(_social_feuds_meta.get("alarm_protected", false))
		var heat_lbl: String = ""
		if in_reg:
			if cd_left > 0:
				heat_lbl = _t_or(
					"ui.rel.feud_heat_cooldown",
					"Vendetta Heat (Cooldown {p0}s)",
					"Thù Oán Khu Vực (Hồi {p0} mùa)",
					{"p0": cd_left}
				)
			else:
				heat_lbl = _t_or(
					"ui.rel.feud_heat_local",
					"Vendetta Heat · {p0}% Ambush",
					"Thù Oán Khu Vực · {p0}% Phục Kích",
					{"p0": roundi(ambush_p * 100.0)}
				)
		else:
			heat_lbl = _t_or("ui.rel.feud_heat_distant", "Distant Vendetta", "Thù Địch Ngoại Vực")
		var fh_pill := _UI.icon_pill(
			ensure_badges.call(),
			"tie_feud",
			heat_lbl,
			Color("#6E1E16") if in_reg else Color("#4A2B24"),
			Color("#E07C5A") if in_reg else Illustrated.BRASS_DIM,
			Illustrated.BONE,
			11,
			13,
			"FeudHeatBadge_" + id
		)
		fh_pill.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			fh_pill,
			{
				"title": _t_or("ui.rel.feud_heat_title", "Vendetta Heat", "Độ Nguy Hiểm Thù Oán"),
				"summary": _t_or(
					"ui.rel.feud_heat_tip",
					"Feud rivals in your current region can ambush you ({p0}% seasonal hazard).",
					"Kẻ thù cùng khu vực có thể phục kích bạn ({p0}% nguy cơ mỗi mùa).",
					{"p0": roundi(ambush_p * 100.0)}
				),
			}
		)
		if alarm_on:
			var al_pill := _UI.icon_pill(
				ensure_badges.call(),
				"sym_check_ok",
				_t_or("ui.rel.feud_alarm_protected", "Alarm Array (-50%)", "Cảnh Giới Trận (-50%)"),
				Color("#1D3B2A"),
				Illustrated.BRASS,
				Color("#E8F5D6"),
				11,
				13,
				"FeudAlarmBadge_" + id
			)
			al_pill.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(
				al_pill,
				{
					"title": _t_or("ui.rel.feud_alarm_title", "Alarm Array Protection", "Cảnh Giới Trận Bảo Hộ"),
					"summary": _t_or(
						"ui.rel.feud_alarm_tip",
						"Your abode's Alarm Array halves vendetta ambush risk at this location.",
						"Cảnh Giới Trận tại động phủ giảm một nửa nguy cơ bị kẻ thù phục kích.",
					),
				}
			)

	# 5. Interactive Giang Hồ Social Buttons (Co-Reside, Dispatch Errand, Call for Help)
	var social_actions: HFlowContainer = null
	var ensure_actions := func() -> HFlowContainer:
		if social_actions == null:
			social_actions = _UI.hflow(col, 6, 4, "GiangHoActionsRow_" + id)
			social_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return social_actions

	if not dl_d.is_empty():
		var can_cr: bool = bool(dl_d.get("can_co_reside", false))
		var is_cr: bool = bool(dl_d.get("co_residing", false))
		var no_home: bool = str(dl_d.get("player_home_id", "")) == ""
		var cr_lbl: String = _t_or("ui.rel.co_reside_btn", "Co-Reside (Đồng Cư)", "Đồng Cư Động Phủ")
		var cr_tip: String = _t_or(
			"ui.rel.co_reside_tip",
			"Invite {name} to reside at your cave abode (+{pct}% cultivation synergy).",
			"Mời {name} về đồng cư tại động phủ (+{pct}% tốc độ tu luyện).",
			{"name": name_text, "pct": "%.0f" % float(dl_d.get("daolu_cult_pct", 8.0))}
		)
		if is_cr:
			cr_tip = _t_or("ui.rel.co_reside_already", "{name} is already co-residing at your abode.", "{name} đã đồng cư tại động phủ của bạn.", {"name": name_text})
		elif no_home:
			cr_tip = _t_or("ui.rel.co_reside_need_abode", "Claim a cave abode first to invite your Dao Companion.", "Cần sở hữu động phủ trước khi mời đạo lữ đồng cư.")
		var cr_btn := _UI.btn(
			ensure_actions.call(),
			cr_lbl,
			func(): action_requested.emit("co_reside_dao_lu", [id]),
			"CoResideBtn_" + id,
			&"",
			Vector2.ZERO,
			{"title": cr_lbl, "summary": cr_tip},
			locked or not can_cr
		)
		_style_card_action_btn(cr_btn, compact)
		_set_btn_icon(cr_btn, "tie_dao_lu", 14, 4)

	if not disc_d.is_empty():
		var e_ok: bool = bool(disc_d.get("errand_eligible", false))
		var e_cost: int = int(disc_d.get("errand_cost_lt", 0))
		var e_budget: int = int(disc_d.get("errand_budget_lt", 0))
		var e_reason: String = str(disc_d.get("errand_reason", ""))
		var e_cd: int = int(disc_d.get("errand_cooldown_left", 0))
		var e_cost_txt: String = HudReadouts.stones_text(float(e_cost))
		var e_budget_txt: String = HudReadouts.stones_text(float(e_budget))
		var err_lbl: String = _t_or(
			"ui.rel.dispatch_errand_btn",
			"Dispatch Errand ({p0})",
			"Phái Đệ Tử ({p0})",
			{"p0": e_cost_txt}
		)
		var err_tip: String = _t_or(
			"ui.rel.dispatch_errand_tip",
			"Send {name} on a regional errand (stipend {cost}, foraging budget {budget}).",
			"Phái {name} đi làm nhiệm vụ khu vực (chi phí {cost}, ngân sách {budget}).",
			{"name": name_text, "cost": e_cost_txt, "budget": e_budget_txt}
		)
		if not e_ok:
			if e_reason == "errand_cooldown":
				err_tip = _t_or(
					"ui.rel.errand_cooldown_tip",
					"Disciple errand on cooldown ({p0} season(s) remaining).",
					"Đệ tử đang nghỉ giữa hai lần xuất hành (còn {p0} mùa).",
					{"p0": e_cd}
				)
			elif e_reason == "insufficient_stones":
				err_tip = _t_or(
					"ui.rel.errand_stones_tip",
					"Need {p0} to fund this disciple errand.",
					"Cần {p0} để cấp lộ phí cho đệ tử.",
					{"p0": e_cost_txt}
				)
		var err_btn := _UI.btn(
			ensure_actions.call(),
			err_lbl,
			func(): action_requested.emit("dispatch_disciple_errand", [id, ""]),
			"DispatchErrandBtn_" + id,
			&"",
			Vector2.ZERO,
			{"title": _t_or("ui.rel.dispatch_errand_title", "Dispatch Disciple Errand", "Phái Đệ Tử Xuất Hành"), "summary": err_tip},
			locked or not e_ok
		)
		_style_card_action_btn(err_btn, compact)
		_set_btn_icon(err_btn, "tie_disciple", 14, 4)

	if not sib_d.is_empty():
		var can_help: bool = bool(sib_d.get("can_call_help", false))
		var fav_owed: bool = bool(sib_d.get("favour_owed", false))
		var help_cd_left: int = int(sib_d.get("help_cooldown_left", 0))
		var p_help_pct: int = roundi(clampf(float(sib_d.get("p_help", 0.0)) * 100.0, 0.0, 100.0))
		var help_lbl: String = _t_or(
			"ui.rel.call_sworn_help_btn",
			"Call for Help ({p0}%)",
			"Cầu Viện Nghĩa Huynh ({p0}%)",
			{"p0": p_help_pct}
		)
		var help_tip: String = (
			_t_or(
				"ui.rel.call_sworn_help_favour_owed",
				"You already owe {name} a favour — repay it before calling for aid again.",
				"Bạn đang nợ ân tình {name} — hãy hoàn trả trước khi cầu viện tiếp.",
				{"name": name_text}
			)
			if fav_owed
			else (
				_t_or(
					"ui.rel.call_sworn_help_cooldown",
					"Sworn sibling aid on cooldown ({p0} season(s) remaining).",
					"Cầu viện kết nghĩa đang hồi ({p0} mùa còn lại).",
					{"p0": help_cd_left}
				)
				if help_cd_left > 0
				else _t_or(
					"ui.rel.call_sworn_help_tip",
					"Summon sworn sibling {name} for emergency aid ({pct}% chance to answer; creates a favour owed).",
					"Nhờ nghĩa huynh/đệ {name} tương trợ khẩn cấp ({pct}% xác suất đáp ứng; sẽ nợ một ân tình).",
					{"name": name_text, "pct": p_help_pct}
				)
			)
		)
		var help_btn := _UI.btn(
			ensure_actions.call(),
			help_lbl,
			func(): action_requested.emit("call_sworn_sibling_help", [id, {}]),
			"CallSwornHelpBtn_" + id,
			&"",
			Vector2.ZERO,
			{"title": _t_or("ui.rel.call_sworn_help_title", "Call Sworn Sibling for Help", "Cầu Viện Kết Nghĩa"), "summary": help_tip},
			locked or not can_help
		)
		_style_card_action_btn(help_btn, compact)
		_set_btn_icon(help_btn, "tie_ket_nghia", 14, 4)


static func _make_band_strokes(strokes: int) -> HBoxContainer:
	var row := _UI.hbox(null, 2, "BandStrokes")
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(1, 4):
		var lit: bool = i <= strokes
		var pip := PanelContainer.new()
		pip.custom_minimum_size = Vector2(5.0, 5.0)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.add_theme_stylebox_override(
			&"panel",
			_UI.sb(
				Color("#F0CF78") if lit else Color("#1A100A"),
				Color("#FFF3C8") if lit else Color(Illustrated.BRASS_DIM, 0.7),
				1,
				2,
				0.0
			)
		)
		row.add_child(pip)
	return row


# A sleek 1-line status badge pill with painted tie icon and optional carved 1..3 strength strokes (never a multi-line brick).
func _badge_pill(text: String, bg: Color, icon_path: String, strokes: int = 0) -> PanelContainer:
	var pill := _UI.panel(null, null, "BadgePill")
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = Illustrated.recess(bg, Illustrated.BRASS, 1, 2.0, 3)
	sb.content_margin_left = 7.0
	sb.content_margin_right = 7.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	pill.add_theme_stylebox_override(&"panel", sb)
	var pr := _UI.hbox(pill, 5)
	pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_path != "":
		var ti := _UI.tex_rect(pr, Illustrated.tex(icon_path), Vector2(18, 18))
		ti.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ti.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bl := _UI.lbl(pr, text, 13 if compact else 14, Color("#FFF4D8"))
	bl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if strokes > 0:
		pr.add_child(_make_band_strokes(strokes))
	return pill


func _tie_row(t: Dictionary, parent: Control) -> void:
	var badges: Array = []
	var spoken: Array = []
	var tip_lines: Array = []
	for k in Array(t.get("kinds", [])):
		var kind_key: String = str(k.kind)
		var pill_words: Array = [kind_label(kind_key)]
		var detail_words: Array = []
		var strokes: int = 0
		if kind_key == "feud":
			# Keep the crimson feud pill to a compact 1-line badge; put permanence, direction and inheritance in ink below.
			detail_words.append(_t("ui.rel.does_not_fade"))
		elif str(k.get("band", "")) != "":
			var band_key: String = str(k.band)
			pill_words.append(_t_dyn(band_key))
			strokes = band_strokes(band_key)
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
				" · ".join(detail_words),
				strokes,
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
		var fav_icon: String = UiSymbols.ornament_path("seal_jade")
		if fav_icon == "":
			fav_icon = UiSymbols.path("tie_debt")
		badges.append([_t("ui.rel.favour_owed", {"p0": str(t.favour)}), BADGE.debt, fav_icon, "", 0])
	var pid: String = str(t.partner_id)
	var card: PanelContainer = _card(
		parent,
		"Tie_" + pid,
		pid,
		str(t.partner),
		t,
		badges,
		int(t.get("attitude", 0)),
		48.0 if compact else 52.0,
		str(t.get("group", "soft"))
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
		parent,
		"Met_" + pid,
		pid,
		str(m.name),
		m,
		[],
		int(m.get("attitude", 0)),
		48.0,
		"met"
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
