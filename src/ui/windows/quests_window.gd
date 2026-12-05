class_name QuestsWindow
extends GameWindow
## The Quests & Stories window (Template Quests #31 Rules 6-18 + Event Engine #23 Rule 12; Z6 hotkey J).
## Built strictly from read-only [method GameQuery.quests_journal] / [method GameQuery.quest_offer_view]
## dictionaries (ADR-0006): never reads or mutates [GameSession].
##
## Four sub-tabs:
## - "journal": Active & Orphaned quests (stage tracker, seasons left, tight-deadline warning, actions).
## - "offers":  Open person/sect offers (tier, offerer, source fact, adversary & resolved world outcomes,
##              budget Breakdown, stage 1 full / later stages kind+place only, lasting-gain / cap-0 notice).
## - "board":   Local sect hall / town board (up to 3 Errand/Ordinary slots, zero-cooldown browsing).
## - "stories": Active Event Engine non-quest stories (stage, last event, remaining budget/items/timeout).

## Emitted when the player switches between the 4 sub-tabs.

signal tab_selected(tab_id: String)

const TAB_JOURNAL := "journal"
const TAB_OFFERS := "offers"
const TAB_BOARD := "board"
const TAB_STORIES := "stories"
const TAB_ORDER := [TAB_JOURNAL, TAB_OFFERS, TAB_BOARD, TAB_STORIES]
const DEFAULT_NAV_WIDTH := 230

## Optional `ui_windows.json` configuration.
var cfg: Dictionary = {}

var _active_tab: String = TAB_JOURNAL
var _focus_id: String = ""


## Window kind identifier for WindowHost routing (`"quests"`).
func kind() -> String:
	return "quests"


## Refreshes localized quest tabs, journal cards, and offers in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Localized title for the Quests window showing the active tab and active quest capacity.
func window_title(v: Dictionary) -> String:
	var tab_name: String = _tab_title(_active_tab)
	var act_n: int = Array(v.get("active", [])).size()
	var cap: int = int(v.get("active_cap", 3))
	if _active_tab == TAB_JOURNAL:
		return "%s — %s (%d/%d)" % [_t("ui.quests.quests_uy_thac"), tab_name, act_n, cap]
	return "%s — %s" % [_t("ui.quests.quests_uy_thac"), tab_name]


## Returns the currently active sub-tab id.
func active_tab() -> String:
	return _active_tab


## Returns the currently focused quest or story id ("" when none).
func focused_id() -> String:
	return _focus_id


## Switches to sub-tab [param tab_id] and rebuilds in place.
func select_tab(tab_id: String) -> void:
	if not (tab_id in TAB_ORDER) or tab_id == _active_tab:
		return
	_active_tab = tab_id
	tab_selected.emit(tab_id)
	if not view.is_empty():
		show_view(view, "", locked)


## Renders the quests journal/offers view from [param v], switching to [param section] when provided.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var req_tab: String = str(v.get("active_tab", ""))
	var req_focus: String = str(v.get("focus_id", ""))
	if section != "":
		if section in TAB_ORDER:
			_active_tab = section
		elif section.begins_with("story:"):
			_active_tab = TAB_STORIES
			req_focus = section.substr(6)
		elif section.begins_with("quest:"):
			req_focus = section.substr(6)
			_active_tab = _infer_tab_for_id(v, req_focus)
		else:
			var inferred: String = _infer_tab_for_id(v, section)
			if inferred != "":
				_active_tab = inferred
				req_focus = section
	elif req_tab != "" and req_tab in TAB_ORDER:
		_active_tab = req_tab
	if req_focus != "":
		_focus_id = req_focus
		var inferred_f: String = _infer_tab_for_id(v, _focus_id)
		if inferred_f != "" and section == "" and req_tab == "":
			_active_tab = inferred_f
	super.show_view(v, "", is_locked)


## Resets active quests tab and focused quest id when switching sessions.
func reset_session() -> void:
	_active_tab = TAB_JOURNAL
	_focus_id = ""
	super.reset_session()


func _build() -> void:
	var v: Dictionary = view
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var active_list: Array = Array(v.get("active", []))
	var offers_list: Array = Array(v.get("offers", []))
	var board_list: Array = Array(v.get("board", []))
	var stories_list: Array = Array(v.get("stories", []))
	var cap: int = int(v.get("active_cap", 3))
	var gain_w: float = float(v.get("gain_total_w", 0.0))
	var cap_w: float = float(v.get("gain_cap_w", 48.0))
	var can_boon: bool = bool(v.get("can_gain_boon", gain_w < cap_w))
	_build_header(active_list, offers_list, board_list, stories_list, cap, gain_w, cap_w, can_boon)
	var ground: VBoxContainer = Illustrated.ground(body)
	if not compact:
		use_side(DEFAULT_NAV_WIDTH, true)
		_build_nav(
			Illustrated.ground(side), active_list, offers_list, board_list, stories_list, cap, gain_w, cap_w, can_boon
		)
	match _active_tab:
		TAB_OFFERS:
			_build_offers_tab(ground, offers_list, active_list.size(), cap, gain_w, cap_w, can_boon)
		TAB_BOARD:
			_build_board_tab(ground, board_list, active_list.size(), cap)
		TAB_STORIES:
			_build_stories_tab(ground, stories_list)
		_:
			_build_journal_tab(ground, active_list, Array(v.get("completed", [])), cap)
	_UI.wlbl(
		bar,
		_t(
			"ui.quests.uy_thac_j_toi_a_uy_thac_ang_nhan_thuong_vinh",
			{"p0": cap, "p1": "%.1f" % (gain_w), "p2": "%.0f" % (cap_w)}
		),
		0,
		null,
		&"RowLabel",
		"",
		true
	)


func _build_header(
	active_list: Array,
	offers_list: Array,
	board_list: Array,
	stories_list: Array,
	cap: int,
	gain_w: float,
	cap_w: float,
	can_boon: bool
) -> void:
	var summary := _UI.wlbl(
		header,
		_t(
			"ui.quests.uy_thac_ang_lam_d_d_loi_moi_d_bang_uy_thac_d",
			{
				"p0": active_list.size(),
				"p1": cap,
				"p2": offers_list.size(),
				"p3": board_list.size(),
				"p4": stories_list.size()
			}
		),
		0,
		null,
		&"RowLabel",
		"QuestsSummary"
	)
	TooltipLayer.set_tip(
		summary,
		{
			"title": _t("ui.quests.so_uy_thac_chuoi_su_kien"),
			"fact": _t("ui.quests.thuong_vinh_vien_w", {"p0": "%.1f" % (gain_w), "p1": "%.0f" % (cap_w)}),
			"summary": _t("ui.quests.nhan_toi_a_uy_thac_cung_luc_chuoi_su_kien_ta", {"p0": cap})
		}
	)
	if compact:
		var tabs := _UI.hflow(null, 6, 4, "CompactQuestTabs")
		for tid in TAB_ORDER:
			tabs.add_child(
				_make_tab_button(
					tid, _tab_count_label(tid, active_list, offers_list, board_list, stories_list, cap), true
				)
			)
		header.add_child(tabs)


func _build_nav(
	parent: Control,
	active_list: Array,
	offers_list: Array,
	board_list: Array,
	stories_list: Array,
	cap: int,
	gain_w: float,
	cap_w: float,
	can_boon: bool
) -> void:
	var nav_box: VBoxContainer = Illustrated.inset(parent, _t("ui.quests.danh_muc_sections"))
	nav_box.get_parent().name = "QuestNav"
	for tid in TAB_ORDER:
		nav_box.add_child(
			_make_tab_button(tid, _tab_count_label(tid, active_list, offers_list, board_list, stories_list, cap), false)
		)
	var meter_box: VBoxContainer = Illustrated.inset(parent, _t("ui.quests.thuong_vinh_vien_cap"))
	_UI.wlbl(
		meter_box,
		"%.1f / %.0f W%s" % [gain_w, cap_w, " (0 W còn lại)" if not can_boon else ""],
		0,
		Illustrated.CINNABAR if not can_boon else Illustrated.INK,
		&"RowLabel"
	)
	meter_box.add_child(
		Illustrated.gauge(gain_w / maxf(1.0, cap_w), Illustrated.CINNABAR if not can_boon else Illustrated.BRASS, 10.0)
	)

	# Compact active stories overview in sidebar so story budget left stays visible alongside Journal (AC-QS-81).
	if not stories_list.is_empty():
		var sb: VBoxContainer = Illustrated.inset(parent, _t("ui.quests.chuoi_su_kien_ang_chay"))
		sb.get_parent().name = "SidebarStories"
		for raw_s in stories_list:
			if not (raw_s is Dictionary):
				continue
			var st: Dictionary = raw_s as Dictionary
			_UI.wlbl(
				sb,
				(
					"• %s\n  %s · Quỹ còn: %d LT"
					% [
						str(st.get("name", "")),
						str(st.get("stage_label", st.get("stage", ""))),
						int(st.get("budget_left", 0))
					]
				),
				0,
				Illustrated.INK,
				&"RowLabel"
			)


func _make_tab_button(tab_id: String, count_str: String, is_compact: bool) -> Button:
	var active: bool = tab_id == _active_tab
	var b := _UI.btn(null, "", Callable(), "Tab_" + tab_id, &"CommitButton" if active else &"TextButton")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var title: String = _tab_title(tab_id)
	if is_compact:
		b.text = "%s (%s)" % [title, count_str]
	else:
		b.text = "%s%s  [%s]" % ["▸ " if active else "", title, count_str]
	_UI.ctl(
		b,
		{
			"a11y": "%s, %s" % [title, count_str],
			"tip": {"title": title, "fact": count_str, "summary": _tab_summary(tab_id)}
		}
	)
	b.pressed.connect(func(): select_tab(tab_id))
	return b


# --- Tab 1: Active Journal -------------------------------------------------------------------------------------------


func _build_journal_tab(parent: Control, active_list: Array, completed_list: Array, cap: int) -> void:
	var box: VBoxContainer = section_in(
		parent, "active_journal", _t("ui.quests.nhat_ky_uy_thac_ang_lam", {"p0": active_list.size(), "p1": cap})
	)
	box.get_parent().name = "ActiveJournalSection"
	if active_list.is_empty():
		var empty_l := line(_t("ui.quests.chua_nhan_uy_thac_nao_xem_muc_loi_moi_hoac_b"), box)
		empty_l.name = "EmptyJournal"
	else:
		for raw_q in active_list:
			if raw_q is Dictionary:
				_add_active_quest_card(box, raw_q as Dictionary)
	if not completed_list.is_empty():
		var cbox: VBoxContainer = section_in(
			parent, "completed_quests", _t("ui.quests.uy_thac_a_ket_thuc", {"p0": completed_list.size()})
		)
		for raw_c in completed_list.slice(0, 8):
			if not (raw_c is Dictionary):
				continue
			var cq: Dictionary = _loc().render_quest(raw_c as Dictionary)
			_UI.wlbl(
				cbox,
				(
					"• [%s] %s — %s (%s)"
					% [
						_tier_label(str(cq.get("tier", ""))),
						str(cq.get("name", "")),
						_state_label(str(cq.get("state", ""))),
						str(cq.get("offerer_name", ""))
					]
				)
			)


func _add_active_quest_card(parent: Control, raw_q: Dictionary) -> void:
	var q: Dictionary = _loc().render_quest(raw_q)
	var qid: String = str(q.get("id", ""))
	var state_s: String = str(q.get("state", "active"))
	var is_orphaned: bool = state_s == "orphaned"
	var is_focused: bool = _focus_id != "" and _focus_id == qid
	var stage_n: int = int(q.get("stage", 1))
	var stage_cnt: int = maxi(1, int(q.get("stage_count", 1)))
	var seasons_left: int = int(q.get("seasons_left", 0))
	var rem_s: int = int(q.get("remaining_s_i", 0))
	var tight: bool = bool(q.get("tight_deadline_warn", false))
	var cur: Dictionary = Dictionary(q.get("current_stage", {}))
	var cur_kind: String = str(cur.get("kind", ""))
	var card := _UI.panel(
		null,
		Illustrated.box(
			Illustrated.PAPER, Illustrated.CINNABAR if (tight or is_focused) else Illustrated.BRASS, 2, 8.0, 3
		),
		"QuestCard_" + qid,
		true
	)
	var col := _UI.vbox(card, 4)
	var top := _UI.hbox(col, 8)
	_UI.wlbl(top, str(q.get("name", qid)), 0, null, &"HeadingLabel", "", true)
	top.add_child(_badge_pill(_tier_label(str(q.get("tier", ""))), Illustrated.PAPER_TILE, Illustrated.GILT))
	top.add_child(
		_badge_pill(
			(
				_t("ui.quests.khuyet_chu_orphaned")
				if is_orphaned
				else _t("ui.quests.giai_oan", {"p0": stage_n, "p1": stage_cnt})
			),
			Illustrated.CINNABAR if is_orphaned else Illustrated.PAPER_TILE,
			Illustrated.BONE if is_orphaned else Illustrated.INK
		)
	)

	# Progress gauge + deadline line.
	col.add_child(
		Illustrated.gauge(float(stage_n) / float(stage_cnt), Illustrated.CINNABAR if tight else Illustrated.BRASS, 10.0)
	)
	var meta := _UI.wlbl(col, "", 0, null, &"RowLabel", "QuestMeta_" + qid)
	var offerer_str: String = str(q.get("offerer_name", ""))
	var budget_b: int = int(Dictionary(q.get("budget", {})).get("B", 0))
	var paid_tot: int = int(q.get("paid_total", 0))
	meta.text = _t(
		"ui.quests.nguoi_giao_s_con_lai_d_mua_can_d_mua_ngan_sa",
		{
			"p0": offerer_str if offerer_str != "" else _t("ui.quests.bang_uy_thac"),
			"p1": seasons_left,
			"p2": rem_s,
			"p3": budget_b,
			"p4": paid_tot
		}
	)
	if tight:
		var warn_panel := _UI.panel(
			col, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.CINNABAR, 1, 6.0, 2), "TightDeadlineWarn_" + qid
		)
		_UI.wlbl(
			warn_panel,
			_t("ui.quests.canh_bao_gap_han_chi_con_mua_nhung_cac_buoc", {"p0": seasons_left, "p1": rem_s}),
			0,
			Illustrated.CINNABAR,
			&"RowLabel"
		)
	if not cur.is_empty():
		var st_box: VBoxContainer = Illustrated.inset(
			col, _t("ui.quests.buoc_hien_tai", {"p0": stage_n, "p1": stage_cnt, "p2": _stage_kind_label(cur_kind)})
		)
		var st_title: String = str(cur.get("title", ""))
		var st_place: String = str(cur.get("place_name", cur.get("place_id", "")))
		var st_desc: String = str(cur.get("description", _text_join(cur.get("text", []))))
		var head_txt: String = st_title
		if st_place != "":
			head_txt += (" — " if head_txt != "" else "") + _t("ui.quests.ia_iem", {"p0": st_place})
		if head_txt != "":
			_UI.wlbl(st_box, head_txt, 0, null, &"RowLabel")
		if st_desc != "":
			_UI.wlbl(st_box, st_desc)
	var later: Array = Array(q.get("later_stages", []))
	if not later.is_empty():
		var parts: PackedStringArray = PackedStringArray()
		for ls in later:
			if ls is Dictionary:
				var ld: Dictionary = ls as Dictionary
				var lp: String = str(ld.get("place_name", ld.get("place_id", "")))
				parts.append(
					_t(
						"ui.quests.buoc_d_s_s",
						{
							"p0": int(ld.get("stage", 0)),
							"p1": _stage_kind_label(str(ld.get("kind", ""))),
							"p2": (" tại %s" % lp) if lp != "" else ""
						}
					)
				)
		_UI.wlbl(
			col,
			_t("ui.quests.cac_buoc_sau_chi_loai_noi") + " · ".join(parts),
			0,
			Color(Illustrated.INK, 0.78),
			&"RowLabel"
		)

	# Action buttons row.
	var actions := _UI.hflow(col, 8, 6)
	match cur_kind:
		"deliver":
			var db := action_button(_t("ui.quests.giao_nop_vat_pham_1_mua"), "quest_deliver", [qid, ""], actions)
			db.name = "Deliver_" + qid
			db.theme_type_variation = &"CommitButton"
		"mission":
			var mb := action_button(_t("ui.quests.lam_nhiem_vu_uy_thac_1_mua"), "quest_mission", [qid], actions)
			mb.name = "Mission_" + qid
			mb.theme_type_variation = &"CommitButton"
		"event", "defeat":
			var sb := action_button(_t("ui.quests.bat_au_buoc_nay_1_mua"), "quest_start_stage", [qid], actions)
			sb.name = "StartStage_" + qid
			sb.theme_type_variation = &"CommitButton"
	var cur_place_id: String = str(cur.get("place_id", ""))
	if cur_place_id != "":
		var tb := action_button(
			_t("ui.quests.i_toi", {"p0": str(cur.get("place_name", cur_place_id))}),
			"travel_place",
			[cur_place_id],
			actions
		)
		tb.name = "Travel_" + qid
		tb.theme_type_variation = &"TextButton"
	if is_orphaned:
		var drop_b := action_button(_t("ui.quests.bo_uy_thac_khong_phat"), "quest_drop", [qid], actions)
		drop_b.name = "Drop_" + qid
	else:
		var ab := action_button(_t("ui.quests.tu_bo_abandon"), "quest_abandon", [qid], actions)
		ab.name = "Abandon_" + qid
	parent.add_child(card)


# --- Tab 2: Offers (AC-QS-79, 80, 89, 119, 128) ----------------------------------------------------------------------


func _build_offers_tab(
	parent: Control, offers_list: Array, active_count: int, cap: int, gain_w: float, cap_w: float, can_boon: bool
) -> void:
	var box: VBoxContainer = section_in(
		parent, "quest_offers", _t("ui.quests.loi_moi_uy_thac_ca_nhan_tong_mon", {"p0": offers_list.size()})
	)
	box.get_parent().name = "OffersSection"
	if offers_list.is_empty():
		var empty_l := line(_t("ui.quests.hien_khong_co_loi_moi_uy_thac_nao_gap_go_nha"), box)
		empty_l.name = "EmptyOffers"
		return
	for raw_o in offers_list:
		if raw_o is Dictionary:
			_add_offer_card(box, raw_o as Dictionary, active_count, cap, gain_w, cap_w, can_boon, false)


func _add_offer_card(
	parent: Control,
	raw_q: Dictionary,
	active_count: int,
	cap: int,
	gain_w: float,
	cap_w: float,
	can_boon_global: bool,
	is_board: bool
) -> void:
	var q: Dictionary = _loc().render_quest(raw_q)
	var qid: String = str(q.get("id", ""))
	var tier: String = str(q.get("tier", "ordinary"))
	var offer_kind: String = str(q.get("offer_kind", "board" if is_board else "person"))
	var deadline: int = int(q.get("deadline", q.get("seasons_left", 0)))
	var offerer_name: String = str(q.get("offerer_name", q.get("offerer_id", "")))
	var place_name: String = str(q.get("place_name", q.get("place_id", "")))
	var adversary_name: String = str(q.get("adversary_name", q.get("adversary_id", "")))
	var source_fact: Dictionary = Dictionary(q.get("source_fact", {}))
	var stake_text: String = str(q.get("stake_text", ""))
	var offer_lines: Array = Array(q.get("offer_text", []))
	var budget: Dictionary = Dictionary(q.get("budget", {}))
	var outcomes: Array = Array(q.get("outcomes", []))
	var stage_1: Dictionary = Dictionary(q.get("stage_1", q.get("current_stage", {})))
	var later_stages: Array = Array(q.get("later_stages", []))
	var has_lasting: bool = bool(q.get("has_lasting_gain", false))
	var can_boon: bool = bool(q.get("can_gain_boon", can_boon_global))
	var card := _UI.panel(
		null,
		Illustrated.box(
			Illustrated.PAPER, Illustrated.CINNABAR if tier in ["major", "legendary"] else Illustrated.BRASS, 2, 8.0, 3
		),
		("BoardCard_" if is_board else "OfferCard_") + qid,
		true
	)
	var col := _UI.vbox(card, 4)

	# Header: Name + Tier + Offer kind + Deadline
	var top := _UI.hbox(col, 8)
	_UI.wlbl(top, str(q.get("name", qid)), 0, null, &"HeadingLabel", "", true)
	top.add_child(
		_badge_pill(
			_tier_label(tier),
			Illustrated.CINNABAR if tier in ["major", "legendary"] else Illustrated.PAPER_TILE,
			Illustrated.BONE if tier in ["major", "legendary"] else Illustrated.GILT
		)
	)
	top.add_child(_badge_pill(_t("ui.quests.han_mua", {"p0": deadline}), Illustrated.PAPER_TILE, Illustrated.INK))

	# Offerer, Place, Source Fact, Adversary (Rule 6, AC-QS-79, AC-QS-119)
	var meta_lines: PackedStringArray = PackedStringArray()
	if offerer_name != "":
		meta_lines.append(_t("ui.quests.nguoi_giao", {"p0": _offer_kind_label(offer_kind), "p1": offerer_name}))
	if place_name != "":
		meta_lines.append(_t("ui.quests.ia_iem", {"p0": place_name}))
	if not meta_lines.is_empty():
		_UI.wlbl(col, "  ·  ".join(meta_lines), 0, null, &"RowLabel")
	var sf_text: String = _format_source_fact(source_fact, stake_text)
	if sf_text != "":
		_UI.wlbl(
			col, _t("ui.quests.nguyen_do_source_fact", {"p0": sf_text}), 0, Illustrated.INK, &"", "SourceFact_" + qid
		)
	var offer_body: String = _text_join(offer_lines)
	if offer_body != "":
		_UI.wlbl(col, offer_body, 0, Color(Illustrated.INK, 0.9))
	if adversary_name != "":
		_UI.wlbl(
			col,
			_t("ui.quests.oi_thu_lien_quan_adversary", {"p0": adversary_name}),
			0,
			Illustrated.CINNABAR,
			&"RowLabel",
			"Adversary_" + qid
		)

	# Resolved world effects (outcomes: ending, role, effect, amount; AC-QS-119, AC-QS-128)
	if not outcomes.is_empty():
		var ob: VBoxContainer = Illustrated.inset(col, _t("ui.quests.tac_ong_the_gioi_resolved_world_outcomes"))
		ob.get_parent().name = "WorldOutcomes_" + qid
		var ogrid: GridContainer = Illustrated.grid(ob, 1 if compact else 2, 4)
		for raw_oc in outcomes:
			if not (raw_oc is Dictionary):
				continue
			var oc: Dictionary = raw_oc as Dictionary
			_UI.wlbl(ogrid, "• " + _format_world_outcome(oc), 0, null, &"RowLabel", "", true)

	# Budget Breakdown (Rule 6, Formula A)
	var b_val: int = int(budget.get("B", 0))
	var stage_pays: Array = Array(budget.get("stage_pays", []))
	var final_pay: int = int(budget.get("final_pay", 0))
	var cash_max: int = int(budget.get("cash_max", 0))
	var deliver_max: int = int(budget.get("deliver_max", 0))
	var s_plan: int = int(budget.get("S_plan", 0))
	var sp_strs: PackedStringArray = PackedStringArray()
	for sp in stage_pays:
		sp_strs.append("%d LT" % int(sp))
	var bd_lines: Array = [
		_t("ui.quests.tong_ngan_sach_b_lt_s_plan_mua", {"p0": b_val, "p1": s_plan}),
		_t("ui.quests.thuong_cac_buoc", {"p0": ", ".join(sp_strs) if not sp_strs.is_empty() else "—"}),
		_t("ui.quests.thuong_chot_final_lt", {"p0": final_pay}),
		_t("ui.quests.tran_tien_mat_20_lt_tran_giao_nop_50_lt", {"p0": cash_max, "p1": deliver_max}),
	]
	var bd_panel := _UI.panel(
		col, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 8.0, 2), "BudgetBreakdown_" + qid
	)
	_UI.ctl(bd_panel, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	_UI.wlbl(
		bd_panel,
		_t(
			"ui.quests.ngan_sach_b_d_lt_cac_buoc_s_chot_d_lt_tran_t",
			{"p0": b_val, "p1": ", ".join(sp_strs) if not sp_strs.is_empty() else "0", "p2": final_pay, "p3": cash_max}
		),
		0,
		null,
		&"RowLabel"
	)
	TooltipLayer.set_tip(
		bd_panel,
		{
			"title": _t("ui.quests.chi_tiet_ngan_sach_uy_thac_budget_breakdown"),
			"fact": "%d LT" % b_val,
			"summary": _t("ui.quests.ngan_sach_bi_khoa_co_inh_ngay_khi_nhan_uy_th"),
			"lines": bd_lines
		}
	)

	# Stage 1 in full + Later stages as kind & place ONLY (AC-QS-79)
	if not stage_1.is_empty():
		var s1_kind: String = str(stage_1.get("kind", ""))
		var s1_box: VBoxContainer = Illustrated.inset(
			col, _t("ui.quests.buoc_1_chi_tiet_ay_u", {"p0": _stage_kind_label(s1_kind)})
		)
		s1_box.get_parent().name = "Stage1Full_" + qid
		var s1_title: String = str(stage_1.get("title", ""))
		var s1_place: String = str(stage_1.get("place_name", stage_1.get("place_id", "")))
		var s1_win: int = int(stage_1.get("window", 0))
		var s1_head: String = s1_title
		if s1_place != "":
			s1_head += (" — " if s1_head != "" else "") + _t("ui.quests.tai", {"p0": s1_place})
		if s1_win > 0:
			s1_head += _t("ui.quests.cua_so_mua", {"p0": s1_win})
		if s1_head != "":
			_UI.wlbl(s1_box, s1_head, 0, null, &"RowLabel")
		var s1_desc: String = str(stage_1.get("description", _text_join(stage_1.get("text", []))))
		if s1_desc != "":
			_UI.wlbl(s1_box, s1_desc)
	if not later_stages.is_empty():
		var l_parts: PackedStringArray = PackedStringArray()
		for i in later_stages.size():
			var ls: Dictionary = later_stages[i] if later_stages[i] is Dictionary else {}
			var st_num: int = int(ls.get("stage", i + 2))
			var lk: String = _stage_kind_label(str(ls.get("kind", "")))
			var lp: String = str(ls.get("place_name", ls.get("place_id", "")))
			l_parts.append(_t("ui.quests.buoc", {"p0": st_num, "p1": lk, "p2": (" tại %s" % lp) if lp != "" else ""}))
		_UI.wlbl(
			col,
			_t("ui.quests.cac_buoc_sau_chi_hien_loai_ia_iem") + "  ·  ".join(l_parts),
			0,
			Color(Illustrated.INK, 0.8),
			&"RowLabel",
			"LaterStages_" + qid
		)

	# Lasting-gain / Cap-0 notice (AC-QS-89)
	if has_lasting or (not can_boon and tier in ["major", "legendary"]):
		var lg_panel := _UI.panel(null, null, "LastingGainNotice_" + qid)
		var no_room: bool = not can_boon
		lg_panel.add_theme_stylebox_override(
			"panel",
			Illustrated.box(Illustrated.PAPER_TILE, Illustrated.CINNABAR if no_room else Illustrated.BRASS, 1, 6.0, 2)
		)
		var lgl := _UI.wlbl(null, "", 0, null, &"RowLabel")
		if no_room:
			lgl.text = _t(
				"ui.quests.khong_con_han_muc_thuong_vinh_vien_w_con_0_w",
				{"p0": "%.1f" % (gain_w), "p1": "%.0f" % (cap_w)}
			)
			lgl.add_theme_color_override("font_color", Illustrated.CINNABAR)
		else:
			lgl.text = _t(
				"ui.quests.co_co_hoi_nhan_thuong_vinh_vien_quest_boon_i",
				{"p0": "%.1f" % (gain_w), "p1": "%.0f" % (cap_w)}
			)
			lgl.add_theme_color_override("font_color", Illustrated.GILT)
		lg_panel.add_child(lgl)
		col.add_child(lg_panel)

	# Accept / Decline buttons
	var actions := _UI.hbox(col, 10)
	var accept_reason: String = (
		_t("ui.quests.a_u_uy_thac_ang_lam", {"p0": active_count, "p1": cap}) if active_count >= cap else ""
	)
	var acc := action_button(_t("ui.quests.nhan_uy_thac_accept"), "quest_accept", [qid], actions, accept_reason)
	acc.name = "Accept_" + qid
	acc.theme_type_variation = &"CommitButton"
	if not is_board:
		var dec := action_button(_t("ui.quests.tu_choi_decline"), "quest_decline", [qid], actions)
		dec.name = "Decline_" + qid
	parent.add_child(card)


# --- Tab 3: Board (AC-QS-80) -----------------------------------------------------------------------------------------


func _build_board_tab(parent: Control, board_list: Array, active_count: int, cap: int) -> void:
	var box: VBoxContainer = section_in(
		parent, "quest_board", _t("ui.quests.bang_uy_thac_ia_phuong_3", {"p0": board_list.size()})
	)
	box.get_parent().name = "BoardSection"
	_UI.wlbl(box, _t("ui.quests.bang_uy_thac_tai_tong_mon_tran_thi_ang_toi_a"), 0, null, &"RowLabel", "BoardInfo")
	if board_list.is_empty():
		var empty_l := line(_t("ui.quests.ia_iem_hien_tai_khong_co_phieu_nao_tren_bang"), box)
		empty_l.name = "EmptyBoard"
		return
	for raw_b in board_list:
		if raw_b is Dictionary:
			_add_offer_card(box, raw_b as Dictionary, active_count, cap, 0.0, 48.0, false, true)


# --- Tab 4: Stories (AC-QS-81) ---------------------------------------------------------------------------------------


func _build_stories_tab(parent: Control, stories_list: Array) -> void:
	var box: VBoxContainer = section_in(
		parent, "active_stories", _t("ui.quests.chuoi_su_kien_ang_dien_ra", {"p0": stories_list.size()})
	)
	box.get_parent().name = "StoriesSection"
	if stories_list.is_empty():
		var empty_l := line(_t("ui.quests.chua_co_chuoi_su_kien_nao_ang_mo_kham_pha_th"), box)
		empty_l.name = "EmptyStories"
		return
	for raw_st in stories_list:
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = raw_st as Dictionary
		var sid: String = str(st.get("id", ""))
		var is_focused: bool = _focus_id != "" and _focus_id == sid
		var card := _UI.panel(
			null,
			Illustrated.box(Illustrated.PAPER, Illustrated.CINNABAR if is_focused else Illustrated.BRASS, 2, 10.0, 3),
			"StoryCard_" + sid,
			true
		)
		var col := _UI.vbox(card, 4)
		var top := _UI.hbox(col, 8)
		_UI.wlbl(top, str(st.get("name", sid)), 0, null, &"HeadingLabel", "", true)
		top.add_child(
			_badge_pill(str(st.get("stage_label", st.get("stage", ""))), Illustrated.PAPER_TILE, Illustrated.GILT)
		)
		var last_ev: String = str(st.get("last_event", ""))
		if last_ev != "":
			_UI.wlbl(col, _t("ui.quests.su_kien_gan_nhat", {"p0": last_ev}))
		_UI.wlbl(
			col,
			_t(
				"ui.quests.ngan_sach_chuoi_con_lai_d_lt_vat_pham_con_la",
				{
					"p0": int(st.get("budget_left", 0)),
					"p1": int(st.get("items_left", 0)),
					"p2": int(st.get("timeout_left", 0))
				}
			),
			0,
			null,
			&"RowLabel",
			"StoryBudget_" + sid
		)
		box.add_child(card)


# --- Helpers ---------------------------------------------------------------------------------------------------------


func _infer_tab_for_id(v: Dictionary, target_id: String) -> String:
	for raw in Array(v.get("active", [])):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == target_id:
			return TAB_JOURNAL
	for raw in Array(v.get("offers", [])):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == target_id:
			return TAB_OFFERS
	for raw in Array(v.get("board", [])):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == target_id:
			return TAB_BOARD
	for raw in Array(v.get("stories", [])):
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == target_id:
			return TAB_STORIES
	return ""


static func _badge_pill(text: String, bg: Color, fg: Color) -> PanelContainer:
	var p := _UI.panel(null, Illustrated.box(bg, Illustrated.BRASS, 1, 4.0, 3))
	_UI.lbl(p, text, 0, fg, false, &"RowLabel")
	return p


static func _tab_title(tab_id: String) -> String:
	match tab_id:
		TAB_JOURNAL:
			return "Nhật ký (Journal)"
		TAB_OFFERS:
			return "Lời mời (Offers)"
		TAB_BOARD:
			return "Bảng ủy thác (Board)"
		TAB_STORIES:
			return "Chuỗi sự kiện (Stories)"
	return tab_id


static func _tab_summary(tab_id: String) -> String:
	match tab_id:
		TAB_JOURNAL:
			return "Các ủy thác đang thực hiện và ủy thác khuyết chủ, kèm tiến độ bước và cảnh báo hạn."
		TAB_OFFERS:
			return "Lời mời ủy thác từ nhân vật và tông môn, hiển thị đầy đủ ngân sách, tác động thế giới và bước 1."
		TAB_BOARD:
			return "Bảng ủy thác địa phương (3 phiếu, không hồi chiêu khi xem hoặc bỏ qua)."
		TAB_STORIES:
			return "Các mạch truyện Event Engine đang diễn ra, tách biệt khỏi hạn mức ủy thác."
	return ""


static func _tab_count_label(
	tab_id: String, active_list: Array, offers_list: Array, board_list: Array, stories_list: Array, cap: int
) -> String:
	match tab_id:
		TAB_JOURNAL:
			return "%d/%d" % [active_list.size(), cap]
		TAB_OFFERS:
			return "%d" % offers_list.size()
		TAB_BOARD:
			return "%d/3" % board_list.size()
		TAB_STORIES:
			return "%d" % stories_list.size()
	return "0"


static func _tier_label(tier: String) -> String:
	match tier:
		"errand", "minor":
			return "Tạp vụ"
		"ordinary":
			return "Thường vụ"
		"major":
			return "Trọng vụ"
		"legendary":
			return "Truyền kỳ"
	return tier.capitalize()


static func _state_label(st: String) -> String:
	match st:
		"active":
			return "Đang làm"
		"orphaned":
			return "Khuyết chủ"
		"completed":
			return "Hoàn thành"
		"failed":
			return "Thất bại"
		"lapsed":
			return "Quá hạn"
		"dropped":
			return "Đã bỏ"
		"declined":
			return "Từ chối"
		"withdrawn":
			return "Đã rút"
	return st


static func _offer_kind_label(k: String) -> String:
	match k:
		"person":
			return "Nhân vật"
		"sect":
			return "Tông môn"
		"board":
			return "Bảng ủy thác"
	return k


static func _stage_kind_label(k: String) -> String:
	match k:
		"event":
			return "Sự kiện (event)"
		"visit":
			return "Thăm gặp (visit)"
		"deliver":
			return "Giao nộp (deliver)"
		"craft":
			return "Luyện chế (craft)"
		"mission":
			return "Nhiệm vụ (mission)"
		"reach":
			return "Đột phá / Đạt mốc (reach)"
		"defeat":
			return "Đánh bại (defeat)"
	return k


static func _format_source_fact(sf: Dictionary, stake_text: String) -> String:
	var sf_txt: String = str(sf.get("text", sf.get("summary", ""))).strip_edges()
	var sf_kind: String = str(sf.get("kind", "")).strip_edges()
	if sf_txt != "" and stake_text != "" and sf_txt != stake_text:
		return "%s — %s" % [sf_txt, stake_text]
	if sf_txt != "":
		return ("[%s] %s" % [sf_kind, sf_txt]) if sf_kind != "" else sf_txt
	if stake_text != "":
		return ("[%s] %s" % [sf_kind, stake_text]) if sf_kind != "" else stake_text
	if sf_kind != "":
		return sf_kind
	return ""


static func _format_world_outcome(oc: Dictionary) -> String:
	var on_key: String = str(oc.get("on", "completed"))
	var on_lbl: String = (
		"Khi hoàn thành" if on_key == "completed" else ("Khi thất bại" if on_key == "failed" else on_key)
	)
	var role_key: String = str(oc.get("role", ""))
	var role_lbl: String = _outcome_role_label(role_key)
	var eff: String = str(oc.get("effect", ""))
	var amt: Variant = oc.get("amount", null)
	var eff_lbl: String = ""
	match eff:
		"wealth":
			var n: int = int(amt) if amt != null else 0
			eff_lbl = "Tài sản %+d LT" % n if n != 0 else "Biến động tài sản"
		"standing":
			var ns: int = int(amt) if amt != null else 0
			eff_lbl = "Danh vọng %+d" % ns if ns != 0 else "Biến động danh vọng"
		"injury":
			var inj: float = float(amt) if amt != null else 0.0
			var pct: int = roundi(inj * 100.0) if inj <= 1.0 and inj > 0.0 else roundi(inj)
			eff_lbl = "Thương tích %d%%" % pct
		"rank":
			eff_lbl = "Biến động chức vị (rank)"
		"death":
			eff_lbl = "Tử vong (death)"
		_:
			eff_lbl = eff
	return "%s · %s · %s" % [on_lbl, role_lbl, eff_lbl]


static func _outcome_role_label(role: String) -> String:
	match role:
		"offerer":
			return "Người giao"
		"adversary":
			return "Đối thủ"
		"offerer_ties":
			return "Thân hữu người giao"
		"adversary_ties":
			return "Thân hữu đối thủ"
		"offerer_sect":
			return "Tông môn người giao"
		"adversary_sect":
			return "Tông môn đối thủ"
	return role


static func _text_join(raw: Variant) -> String:
	if raw is Array:
		var out: PackedStringArray = PackedStringArray()
		for item in raw:
			var s: String = str(item).strip_edges()
			if s != "":
				out.append(s)
		return " ".join(out)
	return str(raw).strip_edges()
