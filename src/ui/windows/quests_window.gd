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
const DEFAULT_NAV_WIDTH := 256

## Optional `ui_windows.json` configuration.
var cfg: Dictionary = {}

var _active_tab: String = TAB_JOURNAL
var _focus_id: String = ""
var _sort_by: String = "expiry"  # "expiry", "reward", "realm"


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
	var root_title: String = _t("ui.quests.root_title")
	var tab_name: String = _tab_title_loc(_active_tab)
	var act_n: int = Array(v.get("active", [])).size()
	var cap: int = int(v.get("active_cap", 3))
	if _active_tab == TAB_JOURNAL:
		return "%s — %s (%d/%d)" % [root_title, tab_name, act_n, cap]
	return "%s — %s" % [root_title, tab_name]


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
	_sort_by = "expiry"
	super.reset_session()


static func _quest_expiry_key(q: Dictionary) -> int:
	if q.has("seasons_left"):
		return int(q.get("seasons_left", 99999))
	if q.has("deadline"):
		return int(q.get("deadline", 99999))
	if q.has("expires_in"):
		return int(q.get("expires_in", 99999))
	return 99999


static func _quest_reward_key(q: Dictionary) -> int:
	var bd: Variant = q.get("budget", {})
	if bd is Dictionary and (bd as Dictionary).has("B"):
		return int((bd as Dictionary).get("B", 0))
	return int(q.get("reward_lt", q.get("paid_total", 0)))


static func _quest_realm_key(q: Dictionary) -> int:
	if q.has("realm_index"):
		return int(q.get("realm_index", 0))
	if q.has("min_realm"):
		return int(q.get("min_realm", 0))
	var tier: String = str(q.get("tier", "")).to_lower()
	match tier:
		"legendary":
			return 4
		"major":
			return 3
		"ordinary":
			return 2
		"errand":
			return 1
	return 0


func _sort_quests(arr: Array) -> Array:
	var out: Array = arr.duplicate()
	out.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			if not (a is Dictionary) or not (b is Dictionary):
				return false
			var da: Dictionary = a as Dictionary
			var db: Dictionary = b as Dictionary
			match _sort_by:
				"reward":
					var ra: int = _quest_reward_key(da)
					var rb: int = _quest_reward_key(db)
					if ra != rb:
						return ra > rb
				"realm":
					var ma: int = _quest_realm_key(da)
					var mb: int = _quest_realm_key(db)
					if ma != mb:
						return ma > mb
				_:
					var ea: int = _quest_expiry_key(da)
					var eb: int = _quest_expiry_key(db)
					if ea != eb:
						return ea < eb
			return str(da.get("id", "")) < str(db.get("id", ""))
	)
	return out


func _build() -> void:
	var v: Dictionary = view
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var active_list: Array = _sort_quests(Array(v.get("active", [])))
	var offers_list: Array = _sort_quests(Array(v.get("offers", [])))
	var board_list: Array = _sort_quests(Array(v.get("board", [])))
	var stories_list: Array = Array(v.get("stories", []))
	var cap: int = int(v.get("active_cap", 3))
	var gain_w: float = float(v.get("gain_total_w", 0.0))
	var cap_w: float = float(v.get("gain_cap_w", 48.0))
	var can_boon: bool = bool(v.get("can_gain_boon", gain_w < cap_w))
	_build_header(active_list, offers_list, board_list, stories_list, cap, gain_w, cap_w, can_boon)
	var ground: VBoxContainer = Illustrated.ground(body)
	if not compact:
		use_side(DEFAULT_NAV_WIDTH, true)
		_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_side_scroll.size_flags_horizontal = Control.SIZE_FILL
		_build_nav(
			Illustrated.ground(side), active_list, offers_list, board_list, stories_list, cap, gain_w, cap_w, can_boon
		)
	var pinned_offer: Dictionary = {}
	var pinned_is_board: bool = false
	match _active_tab:
		TAB_OFFERS:
			pinned_offer = _pick_pinned_offer(offers_list)
			_build_offers_tab(
				ground, offers_list, active_list.size(), cap, gain_w, cap_w, can_boon, str(pinned_offer.get("id", ""))
			)
		TAB_BOARD:
			pinned_offer = _pick_pinned_offer(board_list)
			pinned_is_board = true
			_build_board_tab(ground, board_list, active_list.size(), cap, str(pinned_offer.get("id", "")))
		TAB_STORIES:
			_build_stories_tab(ground, stories_list)
		_:
			_build_journal_tab(ground, active_list, Array(v.get("completed", [])), cap)
	var cap_pct: int = clampi(roundi((gain_w / maxf(1.0, cap_w)) * 100.0), 0, 100)
	var cap_state_s: String = (
		_t("ui.quests.perm_cap_reached") if not can_boon else _t("ui.quests.perm_cap_pct", {"p0": cap_pct})
	)
	var bar_txt: String = _t("ui.quests.footer_bar", {"p0": cap, "p1": cap_state_s})
	var bar_r: RichTextLabel = _UI.rtxt(
		bar,
		_decorate_icon_clauses(bar_txt, ["win_quests", "sym_quest", "sym_reward"], 13),
		13,
		Illustrated.GILT,
		true,
		"QuestsBarSummary",
		true
	)
	bar_r.theme_type_variation = &"PaperRichText"
	bar_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not pinned_offer.is_empty():
		var pqid: String = str(pinned_offer.get("id", ""))
		var accept_reason: String = (
			_t("ui.quests.a_u_uy_thac_ang_lam", {"p0": active_list.size(), "p1": cap})
			if active_list.size() >= cap
			else ""
		)
		var foot_actions := _UI.hbox(bar, 8, "PinnedOfferActions")
		foot_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not pinned_is_board:
			var dec := action_button(
				_t("ui.quests.decline_btn"), "quest_decline", [pqid], foot_actions
			)
			dec.name = "Decline_" + pqid
			_set_btn_icon(dec, "sym_cross_no", 16)
		var acc := action_button(
			_t("ui.quests.accept_btn"), "quest_accept", [pqid], foot_actions, accept_reason
		)
		acc.name = "Accept_" + pqid
		acc.theme_type_variation = &"CommitButton"
		_set_btn_icon(acc, "sym_check_ok", 16)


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
	var summary_raw: String = _t(
		"ui.quests.uy_thac_ang_lam_d_d_loi_moi_d_bang_uy_thac_d",
		{
			"p0": active_list.size(),
			"p1": cap,
			"p2": offers_list.size(),
			"p3": board_list.size(),
			"p4": stories_list.size()
		}
	)
	var hdr_row := _UI.hbox(header, 8, "QuestsHeaderRow")
	var summary: RichTextLabel = _UI.rtxt(
		hdr_row,
		_decorate_icon_clauses(summary_raw, ["win_quests", "sym_scroll", "bubble_sect", "sym_chronicle"], 14),
		14,
		Illustrated.INK,
		true,
		"QuestsSummary",
		true
	)
	summary.theme_type_variation = &"PaperRichText"
	if _active_tab != TAB_STORIES:
		var sort_opt := OptionButton.new()
		sort_opt.name = "QuestsSort"
		sort_opt.custom_minimum_size = Vector2(112, 28)
		sort_opt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var skeys: Array[String] = ["expiry", "reward", "realm"]
		var slbls: Array[String] = [
			_t("ui.quests.sort_expiry"), _t("ui.quests.sort_reward"), _t("ui.quests.sort_realm")
		]
		for si in skeys.size():
			sort_opt.add_item(slbls[si], si)
			if skeys[si] == _sort_by:
				sort_opt.select(si)
		sort_opt.item_selected.connect(_on_sort_selected.bind(skeys))
		hdr_row.add_child(sort_opt)
	_UI.ctl(
		summary,
		{
			"mf": Control.MOUSE_FILTER_STOP,
			"fm": Control.FOCUS_ALL,
			"a11y": summary_raw,
			"tip":
			{
				"title": _t("ui.quests.so_uy_thac_chuoi_su_kien"),
				"fact": _t("ui.quests.thuong_vinh_vien_w", {"p0": "%.1f" % (gain_w), "p1": "%.0f" % (cap_w)}),
				"summary": _t("ui.quests.nhan_toi_a_uy_thac_cung_luc_chuoi_su_kien_ta", {"p0": cap})
			}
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


func _on_sort_selected(idx: int, skeys: Array[String]) -> void:
	if idx >= 0 and idx < skeys.size() and skeys[idx] != _sort_by:
		_sort_by = skeys[idx]
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		scroll.set_deferred(&"scroll_vertical", y)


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
	var nav_box: VBoxContainer = Illustrated.inset(
		parent, _t("ui.quests.sections"), true, "win_quests"
	)
	nav_box.get_parent().name = "QuestNav"
	for tid in TAB_ORDER:
		nav_box.add_child(
			_make_tab_button(tid, _tab_count_label(tid, active_list, offers_list, board_list, stories_list, cap), false)
		)
	var meter_box: VBoxContainer = Illustrated.inset(
		parent, _t("ui.quests.perm_cap_title"), true, "sym_reward"
	)
	var cap_pct: int = clampi(roundi((gain_w / maxf(1.0, cap_w)) * 100.0), 0, 100)
	var cap_readable: String = (
		_t("ui.quests.perm_cap_dot_reached") if not can_boon else _t("ui.quests.perm_cap_dot_pct", {"p0": cap_pct})
	)
	var cap_spec: String = (
		"{sym:sym_reward} {bad:%s}" % cap_readable if not can_boon else "{sym:sym_reward} %s" % cap_readable
	)
	var cap_r: RichTextLabel = _UI.sym_rtxt(meter_box, cap_spec, 13, true, true, "PermRewardCapValue", true)
	cap_r.mouse_filter = Control.MOUSE_FILTER_STOP
	TooltipLayer.set_tip(
		meter_box.get_parent() as Control,
		{
			"title": _t("ui.quests.perm_cap_title"),
			"fact": "%.1f / %.0f W" % [gain_w, cap_w],
			"summary": _t("ui.quests.thuong_vinh_vien_w", {"p0": "%.1f" % (gain_w), "p1": "%.0f" % (cap_w)}),
		}
	)
	meter_box.add_child(
		Illustrated.gauge(gain_w / maxf(1.0, cap_w), Illustrated.CINNABAR if not can_boon else Illustrated.BRASS, 10.0)
	)

	# Compact active stories overview in sidebar so story budget left stays visible alongside Journal (AC-QS-81).
	if not stories_list.is_empty():
		var stories_hdr: String = _t("ui.quests.chuoi_su_kien_ang_chay")
		var sb: VBoxContainer = Illustrated.inset(parent, stories_hdr, true, "sym_chronicle")
		sb.get_parent().name = "SidebarStories"
		for raw_s in stories_list:
			if not (raw_s is Dictionary):
				continue
			var st: Dictionary = raw_s as Dictionary
			var item_col: VBoxContainer = _UI.panel_vbox(
				sb, Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.45), 1, 5.0, 2), 2, "", true
			)
			_UI.wlbl(item_col, str(st.get("name", "")), 13, Illustrated.INK, &"RowLabel", "", true)
			var st_lbl: String = str(st.get("stage_label", st.get("stage", "")))
			var st_budget_txt: String = _t("ui.quests.story_budget_left", {"p0": int(st.get("budget_left", 0))})
			var rail_bb: String = (
				"%s  ·  %s"
				% [UiSymbols.escape_bbcode(st_lbl), UiSymbols.auto_decorate_line(st_budget_txt, 13, true)]
				if st_lbl != ""
				else UiSymbols.auto_decorate_line(st_budget_txt, 13, true)
			)
			var rail_r: RichTextLabel = _UI.rtxt(item_col, rail_bb, 13, Color(Illustrated.INK, 0.88), true, "", true)
			rail_r.theme_type_variation = &"PaperRichText"


func _make_tab_button(tab_id: String, count_str: String, is_compact: bool) -> Button:
	var active: bool = tab_id == _active_tab
	var b := _UI.btn(null, "", Callable(), "Tab_" + tab_id, &"CommitButton" if active else &"TextButton")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_set_btn_icon(b, _tab_icon_id(tab_id), 16)
	var title: String = _tab_title_loc(tab_id)
	if is_compact:
		b.text = "%s (%s)" % [title, count_str]
	else:
		b.text = "%s [%s]" % [title, count_str]
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_UI.ctl(
		b,
		{
			"a11y": "%s, %s" % [title, count_str],
			"tip": {"title": title, "fact": count_str, "summary": _tab_summary_loc(tab_id)}
		}
	)
	b.pressed.connect(func(): select_tab(tab_id))
	return b


# --- Tab 1: Active Journal -------------------------------------------------------------------------------------------


func _build_journal_tab(parent: Control, active_list: Array, completed_list: Array, cap: int) -> void:
	var box: VBoxContainer = section_in(
		parent,
		"active_journal",
		_t("ui.quests.nhat_ky_uy_thac_ang_lam", {"p0": active_list.size(), "p1": cap}),
		true,
		"win_quests"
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
			parent,
			"completed_quests",
			_t("ui.quests.uy_thac_a_ket_thuc", {"p0": completed_list.size()}),
			true,
			"sym_check_ok"
		)
		for raw_c in completed_list.slice(0, 8):
			if not (raw_c is Dictionary):
				continue
			var cq: Dictionary = _loc().render_quest(raw_c as Dictionary)
			var c_state: String = str(cq.get("state", ""))
			var c_sym: String = "sym_check_ok" if c_state == "completed" else "sym_cross_no"
			var c_txt: String = (
				"[%s] %s — %s (%s)"
				% [
					_tier_label(str(cq.get("tier", ""))),
					str(cq.get("name", "")),
					_state_label(c_state),
					str(cq.get("offerer_name", ""))
				]
			)
			_UI.sym_rtxt(cbox, "{sym:%s} %s" % [c_sym, c_txt], 14, true, true, "", true)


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
	var tier_s: String = str(q.get("tier", ""))
	var card := _UI.panel(
		null,
		Illustrated.box(
			Illustrated.PAPER, Illustrated.CINNABAR if (tight or is_focused) else Illustrated.BRASS, 2, 8.0, 3
		),
		"QuestCard_" + qid,
		true
	)
	var col := _UI.vbox(card, 5)
	var top := _UI.hbox(col, 8)
	top.add_child(_make_quest_emblem(q, false))
	var title_lbl: Label = _UI.wlbl(top, str(q.get("name", qid)), 0, null, &"HeadingLabel", "", true)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_lbl.custom_minimum_size = Vector2(120, 0)
	var badges := _UI.hbox(top, 5)
	badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badges.add_child(
		_icon_badge_pill(
			"status_star",
			_tier_label(tier_s),
			Illustrated.CINNABAR if tier_s in ["major", "legendary"] else Illustrated.PAPER_TILE,
			Illustrated.BRASS,
			Illustrated.BONE if tier_s in ["major", "legendary"] else Illustrated.GILT
		)
	)
	badges.add_child(
		_icon_badge_pill(
			"status_warn" if is_orphaned else "sym_quest",
			(
				_t("ui.quests.orphaned_badge")
				if is_orphaned
				else _t("ui.quests.giai_oan", {"p0": stage_n, "p1": stage_cnt})
			),
			Illustrated.CINNABAR if is_orphaned else Illustrated.PAPER_TILE,
			Illustrated.BRASS,
			Illustrated.BONE if is_orphaned else Illustrated.INK
		)
	)
	if is_orphaned:
		var orph_meta := _UI.lbl(col, "Khuyết chủ", 0, null, false, &"", "OrphanedMeta_" + qid)
		orph_meta.visible = false
		orph_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Progress gauge + deadline line.
	col.add_child(
		Illustrated.gauge(float(stage_n) / float(stage_cnt), Illustrated.CINNABAR if tight else Illustrated.BRASS, 10.0)
	)
	var offerer_str: String = str(q.get("offerer_name", ""))
	var budget_b: int = int(Dictionary(q.get("budget", {})).get("B", 0))
	var paid_tot: int = int(q.get("paid_total", 0))
	var meta_raw: String = _t(
		"ui.quests.nguoi_giao_s_con_lai_d_mua_can_d_mua_ngan_sa",
		{
			"p0": offerer_str if offerer_str != "" else _t("ui.quests.bang_uy_thac"),
			"p1": seasons_left,
			"p2": rem_s,
			"p3": budget_b,
			"p4": paid_tot
		}
	)
	var meta_r: RichTextLabel = _UI.rtxt(
		col, _decorate_quest_meta(meta_raw, 14), 14, Illustrated.INK, true, "QuestMeta_" + qid, true
	)
	meta_r.theme_type_variation = &"PaperRichText"
	if tight:
		var warn_txt: String = _strip_ascii_warn(
			_t("ui.quests.canh_bao_gap_han_chi_con_mua_nhung_cac_buoc", {"p0": seasons_left, "p1": rem_s})
		)
		_UI.warn_banner(col, warn_txt, 14, "TightDeadlineWarn_" + qid)
	if not cur.is_empty():
		var st_box: VBoxContainer = Illustrated.inset(
			col,
			_t("ui.quests.buoc_hien_tai", {"p0": stage_n, "p1": stage_cnt, "p2": _stage_kind_label(cur_kind)}),
			true,
			_stage_kind_icon_id(cur_kind)
		)
		var st_title: String = str(cur.get("title", ""))
		var st_place: String = str(cur.get("place_name", cur.get("place_id", "")))
		var st_desc: String = str(cur.get("description", _text_join(cur.get("text", []))))
		var head_bb: String = _format_stage_head_bb(st_title, st_place, 0, 14)
		if head_bb != "":
			var head_r: RichTextLabel = _UI.rtxt(st_box, head_bb, 14, Illustrated.GILT, true, "", true)
			head_r.theme_type_variation = &"PaperRichText"
		if st_desc != "":
			var desc_r: RichTextLabel = _UI.rtxt(
				st_box, UiSymbols.auto_decorate_line(st_desc, 14, true), 14, Illustrated.INK, true, "", true
			)
			desc_r.theme_type_variation = &"PaperRichText"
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
							"p2": _t("ui.quests.at_place_suffix", {"p0": lp}) if lp != "" else ""
						}
					)
				)
		var later_txt: String = _t("ui.quests.cac_buoc_sau_chi_loai_noi") + " · ".join(parts)
		var later_r: RichTextLabel = _UI.sym_rtxt(
			col, "{sym:sym_travel} %s" % later_txt, 13, true, true, "", true
		)
		later_r.add_theme_color_override(&"default_color", Color(Illustrated.INK, 0.80))

	# Action buttons row.
	var actions := _UI.hflow(col, 8, 6)
	match cur_kind:
		"deliver":
			var db := action_button(_t("ui.quests.giao_nop_vat_pham_1_mua"), "quest_deliver", [qid, ""], actions)
			db.name = "Deliver_" + qid
			db.theme_type_variation = &"CommitButton"
			_set_btn_icon(db, "sym_quest", 16)
		"mission":
			var mb := action_button(_t("ui.quests.lam_nhiem_vu_uy_thac_1_mua"), "quest_mission", [qid], actions)
			mb.name = "Mission_" + qid
			mb.theme_type_variation = &"CommitButton"
			_set_btn_icon(mb, "sym_quest", 16)
		"event", "defeat":
			var sb := action_button(_t("ui.quests.bat_au_buoc_nay_1_mua"), "quest_start_stage", [qid], actions)
			sb.name = "StartStage_" + qid
			sb.theme_type_variation = &"CommitButton"
			_set_btn_icon(sb, "status_combat" if cur_kind == "defeat" else "sym_quest", 16)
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
		_set_btn_icon(tb, "sym_travel", 16)
	if is_orphaned:
		var drop_b := action_button(_t("ui.quests.bo_uy_thac_khong_phat"), "quest_drop", [qid], actions)
		drop_b.name = "Drop_" + qid
		_set_btn_icon(drop_b, "sym_cross_no", 16)
	else:
		var ab := action_button(_t("ui.quests.abandon_btn"), "quest_abandon", [qid], actions)
		ab.name = "Abandon_" + qid
		_set_btn_icon(ab, "sym_cross_no", 16)
	parent.add_child(card)


# --- Tab 2: Offers (AC-QS-79, 80, 89, 119, 128) ----------------------------------------------------------------------


func _build_offers_tab(
	parent: Control,
	offers_list: Array,
	active_count: int,
	cap: int,
	gain_w: float,
	cap_w: float,
	can_boon: bool,
	pinned_qid: String = ""
) -> void:
	var box: VBoxContainer = section_in(
		parent,
		"quest_offers",
		_t("ui.quests.loi_moi_uy_thac_ca_nhan_tong_mon", {"p0": offers_list.size()}),
		true,
		"sym_scroll"
	)
	box.get_parent().name = "OffersSection"
	if offers_list.is_empty():
		var empty_l := line(_t("ui.quests.hien_khong_co_loi_moi_uy_thac_nao_gap_go_nha"), box)
		empty_l.name = "EmptyOffers"
		return
	for raw_o in offers_list:
		if raw_o is Dictionary:
			var od: Dictionary = raw_o as Dictionary
			var is_pinned: bool = pinned_qid != "" and str(od.get("id", "")) == pinned_qid
			_add_offer_card(box, od, active_count, cap, gain_w, cap_w, can_boon, false, is_pinned)


func _add_offer_card(
	parent: Control,
	raw_q: Dictionary,
	active_count: int,
	cap: int,
	gain_w: float,
	cap_w: float,
	can_boon_global: bool,
	is_board: bool,
	pin_in_footer: bool = false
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
	var col := _UI.vbox(card, 5)

	# Precompute reward & duration metadata so both decision pills sit cleanly in the top header strip.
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

	# Header: Portrait/Emblem + Name + Reward + Duration + Tier + Deadline (all 1-second glanceable, zero clip)
	var top := _UI.hbox(col, 8)
	top.add_child(_make_quest_emblem(q, false))
	var head_col: VBoxContainer = _UI.vbox(top, 4, "", true) if compact else null
	var title_lbl: Label = _UI.wlbl(
		head_col if compact else top, str(q.get("name", qid)), 0, null, &"HeadingLabel", "", true
	)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_lbl.custom_minimum_size = Vector2(120, 0)
	var badges: Control = _UI.hflow(head_col, 5, 4, "HeaderPills_" + qid) if compact else _UI.hbox(top, 4, "HeaderPills_" + qid)
	badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bd_panel := _UI.panel(
		badges,
		_UI.sb(Color("#24150E"), Illustrated.BRASS, 1, 3, 7.0, 2.0),
		"BudgetBreakdown_" + qid
	)
	_UI.ctl(
		bd_panel,
		{"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP, "sfh": Control.SIZE_SHRINK_BEGIN, "sfv": Control.SIZE_SHRINK_CENTER}
	)
	var bd_row := _UI.hbox(bd_panel, 4)
	bd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lt_tex: Texture2D = UiSymbols.tex("linh_thach")
	if lt_tex != null:
		var lt_ic := _UI.tex_rect(bd_row, lt_tex, Vector2(15, 15))
		lt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lt_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rew_lbl := _UI.lbl(bd_row, "%d" % b_val, 13, Color("#F5E6C4"), false, &"RowLabel", "RewardPillValue_" + qid)
	rew_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TooltipLayer.set_tip(
		bd_panel,
		{
			"title": _t("ui.quests.reward_breakdown"),
			"fact": "%d LT" % b_val,
			"summary": _t("ui.quests.ngan_sach_bi_khoa_co_inh_ngay_khi_nhan_uy_th"),
			"lines": bd_lines
		}
	)
	if s_plan > 0:
		badges.add_child(
			_icon_badge_pill(
				"sym_time",
				_t("ui.quests.seasons_count", {"p0": s_plan}),
				Illustrated.PAPER_TILE,
				Illustrated.BRASS_DIM,
				Illustrated.INK
			)
		)
	badges.add_child(
		_icon_badge_pill(
			"status_star",
			_tier_label(tier),
			Illustrated.CINNABAR if tier in ["major", "legendary"] else Illustrated.PAPER_TILE,
			Illustrated.BRASS,
			Illustrated.BONE if tier in ["major", "legendary"] else Illustrated.GILT
		)
	)
	badges.add_child(
		_icon_badge_pill(
			"sym_time",
			_t("ui.quests.han_mua", {"p0": deadline}),
			Illustrated.PAPER_TILE,
			Illustrated.BRASS_DIM,
			Illustrated.INK
		)
	)
	var rew_meta := _UI.lbl(col, "%d LT" % b_val, 0, null, false, &"", "RewardMeta_" + qid)
	rew_meta.visible = false
	rew_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Secondary offers (when not pinned in footer bar) show Accept/Decline above the lore wall so they never hide below fold.
	if not pin_in_footer:
		var top_actions := _UI.hflow(col, 10, 4, "InlineOfferActions_" + qid)
		var accept_reason_top: String = (
			_t("ui.quests.a_u_uy_thac_ang_lam", {"p0": active_count, "p1": cap}) if active_count >= cap else ""
		)
		var acc_top := action_button(
			_t("ui.quests.accept_btn"), "quest_accept", [qid], top_actions, accept_reason_top
		)
		acc_top.name = "Accept_" + qid
		acc_top.theme_type_variation = &"CommitButton"
		_set_btn_icon(acc_top, "sym_check_ok", 16)
		if not is_board:
			var dec_top := action_button(_t("ui.quests.decline_btn"), "quest_decline", [qid], top_actions)
			dec_top.name = "Decline_" + qid
			_set_btn_icon(dec_top, "sym_cross_no", 16)

	# Offerer, Place, Source Fact, Adversary (Rule 6, AC-QS-79, AC-QS-119)
	var meta_parts: PackedStringArray = PackedStringArray()
	if offerer_name != "":
		var off_sym: String = "win_sect" if offer_kind == "sect" else ("bubble_sect" if offer_kind == "board" else "bubble_people")
		meta_parts.append(
			"{sym:%s} %s" % [off_sym, _t("ui.quests.nguoi_giao", {"p0": _offer_kind_label(offer_kind), "p1": offerer_name})]
		)
	if place_name != "":
		meta_parts.append("{sym:win_places} %s" % _t("ui.quests.ia_iem", {"p0": place_name}))
	if not meta_parts.is_empty():
		_UI.sym_rtxt(col, "  ·  ".join(meta_parts), 14, true, true, "", true)
	var sf_text: String = _format_source_fact(source_fact, stake_text)
	if sf_text != "":
		var sf_lbl: String = _t("ui.quests.source_line", {"p0": sf_text})
		_UI.sym_rtxt(
			col,
			"{sym:sym_scroll} %s" % sf_lbl,
			14,
			true,
			true,
			"SourceFact_" + qid,
			true
		)
	var offer_body: String = _text_join(offer_lines)
	if offer_body != "":
		var ob_r: RichTextLabel = _UI.rtxt(
			col, UiSymbols.auto_decorate_line(offer_body, 14, true), 14, Color(Illustrated.INK, 0.92), true, "", true
		)
		ob_r.theme_type_variation = &"PaperRichText"
	if adversary_name != "":
		var adv_txt: String = _t("ui.quests.adversary_line", {"p0": adversary_name})
		var adv_r: RichTextLabel = _UI.sym_rtxt(
			col, "{sym:status_combat} {bad:%s}" % adv_txt, 14, true, true, "Adversary_" + qid, true
		)
		adv_r.add_theme_color_override(&"default_color", Illustrated.CINNABAR)

	# Resolved world effects (outcomes: ending, role, effect, amount; AC-QS-119, AC-QS-128)
	if not outcomes.is_empty():
		var ob: VBoxContainer = Illustrated.inset(
			col, _t("ui.quests.world_outcomes_title"), true, "sym_reward"
		)
		ob.get_parent().name = "WorldOutcomes_" + qid
		var ogrid: GridContainer = Illustrated.grid(ob, 1 if compact else 2, 6)
		for raw_oc in outcomes:
			if not (raw_oc is Dictionary):
				continue
			var oc: Dictionary = raw_oc as Dictionary
			var oc_r: RichTextLabel = _UI.rtxt(
				ogrid,
				UiSymbols.auto_decorate_line(_format_world_outcome_spec(oc), 14, true),
				14,
				Illustrated.INK,
				true,
				"",
				true
			)
			oc_r.theme_type_variation = &"PaperRichText"

	# Stage 1 in full + Later stages as kind & place ONLY (AC-QS-79)
	if not stage_1.is_empty():
		var s1_kind: String = str(stage_1.get("kind", ""))
		var s1_box: VBoxContainer = Illustrated.inset(
			col,
			_t("ui.quests.buoc_1_chi_tiet_ay_u", {"p0": _stage_kind_label(s1_kind)}),
			true,
			_stage_kind_icon_id(s1_kind)
		)
		s1_box.get_parent().name = "Stage1Full_" + qid
		var s1_title: String = str(stage_1.get("title", ""))
		var s1_place: String = str(stage_1.get("place_name", stage_1.get("place_id", "")))
		var s1_win: int = int(stage_1.get("window", 0))
		var s1_head_bb: String = _format_stage_head_bb(s1_title, s1_place, s1_win, 14)
		if s1_head_bb != "":
			var s1_hr: RichTextLabel = _UI.rtxt(s1_box, s1_head_bb, 14, Illustrated.GILT, true, "", true)
			s1_hr.theme_type_variation = &"PaperRichText"
		var s1_desc: String = str(stage_1.get("description", _text_join(stage_1.get("text", []))))
		if s1_desc != "":
			var s1_dr: RichTextLabel = _UI.rtxt(
				s1_box, UiSymbols.auto_decorate_line(s1_desc, 14, true), 14, Illustrated.INK, true, "", true
			)
			s1_dr.theme_type_variation = &"PaperRichText"
	if not later_stages.is_empty():
		var l_parts: PackedStringArray = PackedStringArray()
		for i in later_stages.size():
			var ls: Dictionary = later_stages[i] if later_stages[i] is Dictionary else {}
			var st_num: int = int(ls.get("stage", i + 2))
			var lk: String = _stage_kind_label(str(ls.get("kind", "")))
			var lp: String = str(ls.get("place_name", ls.get("place_id", "")))
			l_parts.append(_t("ui.quests.buoc", {"p0": st_num, "p1": lk, "p2": _t("ui.quests.at_place_suffix", {"p0": lp}) if lp != "" else ""}))
		var ls_txt: String = _t("ui.quests.cac_buoc_sau_chi_hien_loai_ia_iem") + "  ·  ".join(l_parts)
		var ls_r: RichTextLabel = _UI.sym_rtxt(
			col, "{sym:sym_travel} %s" % ls_txt, 13, true, true, "LaterStages_" + qid, true
		)
		ls_r.add_theme_color_override(&"default_color", Color(Illustrated.INK, 0.82))

	# Lasting-gain / Cap-0 notice (AC-QS-89)
	if has_lasting or (not can_boon and tier in ["major", "legendary"]):
		var no_room: bool = not can_boon
		var lg_txt: String = (
			_t(
				"ui.quests.khong_con_han_muc_thuong_vinh_vien_w_con_0_w",
				{"p0": "%.1f" % (gain_w), "p1": "%.0f" % (cap_w)}
			)
			if no_room
			else _t(
				"ui.quests.co_co_hoi_nhan_thuong_vinh_vien_quest_boon_i",
				{"p0": "%.1f" % (gain_w), "p1": "%.0f" % (cap_w)}
			)
		)
		_UI.warn_banner(col, lg_txt, 14, "LastingGainNotice_" + qid, not no_room)

	parent.add_child(card)


# --- Tab 3: Board (AC-QS-80) -----------------------------------------------------------------------------------------


func _build_board_tab(
	parent: Control, board_list: Array, active_count: int, cap: int, pinned_qid: String = ""
) -> void:
	var box: VBoxContainer = section_in(
		parent,
		"quest_board",
		_t("ui.quests.bang_uy_thac_ia_phuong_3", {"p0": board_list.size()}),
		true,
		"bubble_sect"
	)
	box.get_parent().name = "BoardSection"
	_UI.warn_banner(box, _t("ui.quests.bang_uy_thac_tai_tong_mon_tran_thi_ang_toi_a"), 13, "BoardInfo", true)
	if board_list.is_empty():
		var empty_l := line(_t("ui.quests.ia_iem_hien_tai_khong_co_phieu_nao_tren_bang"), box)
		empty_l.name = "EmptyBoard"
		return
	for raw_b in board_list:
		if raw_b is Dictionary:
			var bd: Dictionary = raw_b as Dictionary
			var is_pinned: bool = pinned_qid != "" and str(bd.get("id", "")) == pinned_qid
			_add_offer_card(box, bd, active_count, cap, 0.0, 48.0, false, true, is_pinned)


# --- Tab 4: Stories (AC-QS-81) ---------------------------------------------------------------------------------------


func _build_stories_tab(parent: Control, stories_list: Array) -> void:
	var box: VBoxContainer = section_in(
		parent,
		"active_stories",
		_t("ui.quests.chuoi_su_kien_ang_dien_ra", {"p0": stories_list.size()}),
		true,
		"sym_chronicle"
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
		var col := _UI.vbox(card, 5)
		var top := _UI.hbox(col, 8)
		top.add_child(_make_quest_emblem(st, true))
		var title_lbl: Label = _UI.wlbl(top, str(st.get("name", sid)), 0, null, &"HeadingLabel", "", true)
		title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_lbl.custom_minimum_size = Vector2(120, 0)
		top.add_child(
			_icon_badge_pill(
				"sym_chronicle",
				str(st.get("stage_label", st.get("stage", ""))),
				Illustrated.PAPER_TILE,
				Illustrated.BRASS,
				Illustrated.GILT
			)
		)
		var last_ev: String = str(st.get("last_event", ""))
		if last_ev != "":
			_UI.sym_rtxt(
				col, "{sym:sym_event} %s" % _t("ui.quests.su_kien_gan_nhat", {"p0": last_ev}), 14, true, true, "", true
			)
		var sb_raw: String = _t(
			"ui.quests.ngan_sach_chuoi_con_lai_d_lt_vat_pham_con_la",
			{
				"p0": int(st.get("budget_left", 0)),
				"p1": int(st.get("items_left", 0)),
				"p2": int(st.get("timeout_left", 0))
			}
		)
		var sb_r: RichTextLabel = _UI.rtxt(
			col,
			_decorate_story_budget(sb_raw, 14),
			14,
			Illustrated.INK,
			true,
			"StoryBudget_" + sid,
			true
		)
		sb_r.theme_type_variation = &"PaperRichText"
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


static func _icon_badge_pill(sym_id: String, text: String, bg: Color, border: Color, fg: Color) -> PanelContainer:
	return _UI.icon_pill(null, sym_id, text, bg, border, fg, 13, 14)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 16) -> void:
	if sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)
		b.add_theme_constant_override(&"h_separation", 6)


static func _tab_icon_id(tab_id: String) -> String:
	match tab_id:
		TAB_JOURNAL:
			return "win_quests"
		TAB_OFFERS:
			return "sym_scroll"
		TAB_BOARD:
			return "bubble_sect"
		TAB_STORIES:
			return "sym_chronicle"
	return "win_quests"


static func _stage_kind_icon_id(k: String) -> String:
	match k:
		"defeat":
			return "status_combat"
		"deliver", "mission":
			return "bubble_market"
		"visit", "event":
			return "bubble_explore"
		"craft":
			return "sym_forge"
		"reach":
			return "sym_breakthrough"
	return "sym_quest"


static func _quest_emblem_icon_id(q: Dictionary, is_story: bool) -> String:
	if is_story:
		return "sym_chronicle"
	var off_kind: String = str(q.get("offer_kind", ""))
	if off_kind == "sect":
		return "win_sect"
	var st_raw: Variant = q.get("current_stage", q.get("stage_1", {}))
	var st_kind: String = str((st_raw as Dictionary).get("kind", "")) if st_raw is Dictionary else ""
	match st_kind:
		"defeat":
			return "status_combat"
		"deliver", "mission":
			return "bubble_market"
		"visit", "event":
			return "bubble_explore"
		"craft":
			return "sym_forge"
		"reach":
			return "sym_breakthrough"
	if off_kind == "board":
		return "bubble_sect"
	return "win_quests"


## Renders a 40×40 circular offerer portrait medallion when portrait metadata is present, else a brass-rimmed 36×36 emblem.
static func _make_quest_emblem(q: Dictionary, is_story: bool = false) -> Control:
	var raw_p: Variant = q.get("offerer_portrait", q.get("portrait", null))
	var ptex: Texture2D = null
	if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
		ptex = PortraitPicker.texture_for(raw_p as Dictionary)
	elif raw_p is String and str(raw_p) != "":
		ptex = Illustrated.tex(str(raw_p))
	if ptex != null:
		var med: Control = Illustrated.medallion(ptex, 40.0)
		med.name = "QuestPortrait"
		med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return med
	var emblem := _UI.panel(null, _UI.sb(Color("#24150E"), Illustrated.BRASS, 2, 18, 4.0, 4.0), "QuestEmblem")
	emblem.custom_minimum_size = Vector2(36, 36)
	emblem.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic_tex: Texture2D = UiSymbols.tex(_quest_emblem_icon_id(q, is_story))
	if ic_tex != null:
		var ic := _UI.tex_rect(emblem, ic_tex, Vector2(22, 22), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "EmblemIcon")
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return emblem


static func _strip_ascii_warn(s: String) -> String:
	var t: String = s.strip_edges()
	if t.begins_with("[!] "):
		return t.substr(4)
	if t.begins_with("[!]"):
		return t.substr(3).strip_edges()
	return t


static func _decorate_icon_clauses(raw: String, icon_ids: Array, font_size: int) -> String:
	var parts: PackedStringArray = raw.split("·")
	var out: PackedStringArray = PackedStringArray()
	var px: int = UiSymbols.icon_px(font_size)
	for i in parts.size():
		var seg: String = parts[i].strip_edges()
		if seg == "":
			continue
		var sym_id: String = str(icon_ids[i]) if i < icon_ids.size() else ""
		var bb_ic: String = UiSymbols.bb(sym_id, px) if sym_id != "" else ""
		var esc: String = UiSymbols.escape_bbcode(seg)
		out.append(("%s %s" % [bb_ic, esc]) if bb_ic != "" else esc)
	return "  ·  ".join(out)


static func _decorate_clauses(raw: String, font_size: int) -> String:
	var parts: PackedStringArray = raw.split("·")
	if parts.size() <= 1:
		return UiSymbols.auto_decorate_line(raw, font_size, true)
	var out: PackedStringArray = PackedStringArray()
	for part in parts:
		var seg: String = part.strip_edges()
		if seg != "":
			out.append(UiSymbols.auto_decorate_line(seg, font_size, true))
	return "  ·  ".join(out)


static func _decorate_quest_meta(raw: String, font_size: int) -> String:
	var parts: PackedStringArray = raw.split("·")
	var out: PackedStringArray = PackedStringArray()
	var px: int = UiSymbols.icon_px(font_size)
	for i in parts.size():
		var seg: String = parts[i].strip_edges()
		if seg == "":
			continue
		var dec: String = UiSymbols.auto_decorate_line(seg, font_size, true)
		if i == 0 and not dec.begins_with("[img "):
			var bb_ic: String = UiSymbols.bb("bubble_people", px)
			if bb_ic != "":
				dec = "%s %s" % [bb_ic, dec]
		out.append(dec)
	return "  ·  ".join(out)


static func _decorate_story_budget(raw: String, font_size: int) -> String:
	var parts: PackedStringArray = raw.split("·")
	var out: PackedStringArray = PackedStringArray()
	var px: int = UiSymbols.icon_px(font_size)
	for i in parts.size():
		var seg: String = parts[i].strip_edges()
		if seg == "":
			continue
		var dec: String = UiSymbols.auto_decorate_line(seg, font_size, true)
		if i == 1 and not dec.begins_with("[img "):
			var bb_ic: String = UiSymbols.bb("win_inventory", px)
			if bb_ic != "":
				dec = "%s %s" % [bb_ic, dec]
		out.append(dec)
	return "  ·  ".join(out)


func _format_stage_head_bb(title: String, place: String, window_seasons: int, font_size: int) -> String:
	var chunks: PackedStringArray = PackedStringArray()
	if title != "":
		chunks.append("[b]%s[/b]" % UiSymbols.escape_bbcode(title))
	if place != "":
		var pl_txt: String = _t("ui.quests.tai" if window_seasons > 0 else "ui.quests.ia_iem", {"p0": place})
		var pl_ic: String = UiSymbols.bb("win_places", UiSymbols.icon_px(font_size))
		chunks.append(("%s %s" % [pl_ic, UiSymbols.escape_bbcode(pl_txt)]) if pl_ic != "" else UiSymbols.escape_bbcode(pl_txt))
	var head: String = " — ".join(chunks)
	if window_seasons > 0:
		var win_txt: String = _t("ui.quests.cua_so_mua", {"p0": window_seasons}).strip_edges()
		var win_ic: String = UiSymbols.bb("sym_time", UiSymbols.icon_px(font_size))
		head += ("  %s %s" % [win_ic, UiSymbols.escape_bbcode(win_txt)]) if win_ic != "" else (" " + UiSymbols.escape_bbcode(win_txt))
	return head


func _pick_pinned_offer(items: Array) -> Dictionary:
	if items.is_empty():
		return {}
	if _focus_id != "":
		for raw in items:
			if raw is Dictionary and str((raw as Dictionary).get("id", "")) == _focus_id:
				return raw as Dictionary
	for raw in items:
		if raw is Dictionary:
			return raw as Dictionary
	return {}


func _tab_title_loc(tab_id: String) -> String:
	match tab_id:
		TAB_JOURNAL:
			return _t("ui.quests.tab.journal")
		TAB_OFFERS:
			return _t("ui.quests.tab.offers")
		TAB_BOARD:
			return _t("ui.quests.tab.board")
		TAB_STORIES:
			return _t("ui.quests.tab.stories")
	return tab_id


func _tab_summary_loc(tab_id: String) -> String:
	match tab_id:
		TAB_JOURNAL:
			return _t("ui.quests.tab_summary.journal")
		TAB_OFFERS:
			return _t("ui.quests.tab_summary.offers")
		TAB_BOARD:
			return _t("ui.quests.tab_summary.board")
		TAB_STORIES:
			return _t("ui.quests.tab_summary.stories")
	return _tab_summary(tab_id)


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


static func _format_world_outcome_spec(oc: Dictionary) -> String:
	var on_key: String = str(oc.get("on", "completed"))
	var on_lbl: String = (
		"Khi hoàn thành" if on_key == "completed" else ("Khi thất bại" if on_key == "failed" else on_key)
	)
	var role_key: String = str(oc.get("role", ""))
	var role_lbl: String = _outcome_role_label(role_key)
	var eff: String = str(oc.get("effect", ""))
	var amt: Variant = oc.get("amount", null)
	var sym_id: String = "sym_reward"
	var eff_spec: String = ""
	match eff:
		"wealth":
			sym_id = "linh_thach"
			var n: int = int(amt) if amt != null else 0
			if n > 0:
				eff_spec = "Tài sản {good:%+d LT}" % n
			elif n < 0:
				eff_spec = "Tài sản {bad:%+d LT}" % n
			else:
				eff_spec = "Biến động tài sản"
		"standing":
			sym_id = "renown"
			var ns: int = int(amt) if amt != null else 0
			if ns > 0:
				eff_spec = "{good:Danh vọng %+d}" % ns
			elif ns < 0:
				eff_spec = "{bad:Danh vọng %+d}" % ns
			else:
				eff_spec = "Biến động danh vọng"
		"injury":
			sym_id = "sym_hp"
			var inj: float = float(amt) if amt != null else 0.0
			var pct: int = roundi(inj * 100.0) if inj <= 1.0 and inj > 0.0 else roundi(inj)
			eff_spec = "{bad:Thương tích %d%%}" % pct
		"rank":
			sym_id = "sym_sect_rank"
			eff_spec = "{gold:Biến động chức vị (rank)}"
		"death":
			sym_id = "status_warn"
			eff_spec = "{bad:Tử vong (death)}"
		_:
			eff_spec = eff
	return "{sym:%s} %s · %s · %s" % [sym_id, on_lbl, role_lbl, eff_spec]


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
