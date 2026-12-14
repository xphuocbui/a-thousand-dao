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


## Returns a copy of a [method GameQuery.quests_journal] view enriched with regional
## Major rumor leads from [method GameQuery.board_rumor_leads].
static func enrich_with_rumor_leads(journal_view: Dictionary, leads: Array) -> Dictionary:
	var out: Dictionary = journal_view.duplicate(false)
	out["board_rumor_leads"] = leads.duplicate(true)
	return out


## Renders the quests journal/offers view from [param v], switching to [param section] when provided.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var req_tab: String = str(v.get("active_tab", ""))
	var req_focus: String = str(v.get("focus_id", ""))
	if section != "":
		if section == "rumors":
			_active_tab = TAB_BOARD
		elif section in TAB_ORDER:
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
	var rumor_leads: Array = Array(v.get("board_rumor_leads", []))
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
			_build_board_tab(ground, board_list, active_list.size(), cap, str(pinned_offer.get("id", "")), rumor_leads)
		TAB_STORIES:
			_build_stories_tab(ground, stories_list)
		_:
			_build_journal_tab(ground, active_list, Array(v.get("completed", [])), cap)
			if not rumor_leads.is_empty():
				_build_journal_rumor_hint(ground, rumor_leads)
	var cap_pct: int = clampi(roundi((gain_w / maxf(1.0, cap_w)) * 100.0), 0, 100)
	var cap_state_s: String = (
		_t("ui.quests.perm_cap_reached") if not can_boon else _t("ui.quests.perm_cap_pct", {"p0": cap_pct})
	)
	var bar_txt: String = _t("ui.quests.footer_bar", {"p0": cap, "p1": cap_state_s})
	var bar_r: RichTextLabel = _UI.rtxt(
		bar,
		_decorate_icon_clauses(bar_txt, ["win_quests", "badge_star_dao", "achievement_earned"], 13),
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
			_set_btn_icon(dec, "seal_vermilion", 16)
		var acc := action_button(
			_t("ui.quests.accept_btn"), "quest_accept", [pqid], foot_actions, accept_reason
		)
		acc.name = "Accept_" + pqid
		acc.theme_type_variation = &"CommitButton"
		_set_btn_icon(acc, "seal_jade", 16)


func _build_header(
	active_list: Array,
	offers_list: Array,
	board_list: Array,
	stories_list: Array,
	cap: int,
	gain_w: float,
	cap_w: float,
	_can_boon: bool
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
		_decorate_icon_clauses(summary_raw, ["win_quests", "bubble_people", "bubble_sect", "win_news"], 14),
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
		var tab_defs: Array = []
		for tid in TAB_ORDER:
			var cnt_s: String = _tab_count_label(tid, active_list, offers_list, board_list, stories_list, cap)
			var title: String = _tab_title_loc(tid)
			tab_defs.append(
				{
					"id": tid,
					"name": "Tab_" + tid,
					"label": "%s (%s)" % [title, cnt_s],
					"icon_id": _tab_icon_id(tid),
					"a11y": "%s, %s" % [title, cnt_s],
					"tip": {"title": title, "fact": cnt_s, "summary": _tab_summary_loc(tid)},
				}
			)
		var strip: Control = WindowUiHelpers.tab_strip(header, tab_defs, _active_tab, select_tab, true)
		strip.name = "CompactQuestTabs"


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
	var nav_panel := _UI.panel(
		parent, Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 7.0, 2), "QuestNav", true
	)
	var nav_box := _UI.vbox(nav_panel, 5, "", true)
	_sidebar_section_header(nav_box, _t("ui.quests.sections"), UiSymbols.tex("win_quests"))
	for tid in TAB_ORDER:
		nav_box.add_child(
			_make_tab_button(tid, _tab_count_label(tid, active_list, offers_list, board_list, stories_list, cap), false)
		)
	var meter_panel := _UI.panel(
		parent, Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 7.0, 2), "PermCapPanel", true
	)
	var meter_box := _UI.vbox(meter_panel, 4, "", true)
	_sidebar_section_header(meter_box, _t("ui.quests.perm_cap_title"), UiSymbols.tex("achievement_earned"))
	var cap_pct: int = clampi(roundi((gain_w / maxf(1.0, cap_w)) * 100.0), 0, 100)
	var cap_readable: String = (
		_t("ui.quests.perm_cap_dot_reached") if not can_boon else _t("ui.quests.perm_cap_dot_pct", {"p0": cap_pct})
	)
	var cap_spec: String = (
		"{sym:achievement_earned} {bad:%s}" % cap_readable if not can_boon else "{sym:achievement_earned} %s" % cap_readable
	)
	var cap_r: RichTextLabel = _UI.sym_rtxt(meter_box, cap_spec, 13, true, true, "PermRewardCapValue", true)
	cap_r.mouse_filter = Control.MOUSE_FILTER_STOP
	TooltipLayer.set_tip(
		meter_panel,
		{
			"title": _t("ui.quests.perm_cap_title"),
			"fact": "%.1f / %.0f W" % [gain_w, cap_w],
			"summary": _t("ui.quests.thuong_vinh_vien_w", {"p0": "%.1f" % (gain_w), "p1": "%.0f" % (cap_w)}),
		}
	)
	meter_box.add_child(
		Illustrated.gauge(gain_w / maxf(1.0, cap_w), Illustrated.CINNABAR if not can_boon else Illustrated.BRASS, 9.0)
	)

	# Compact active stories overview in sidebar so story budget left stays visible alongside Journal (AC-QS-81).
	if not stories_list.is_empty():
		var stories_hdr: String = _t("ui.quests.chuoi_su_kien_ang_chay")
		var sb_panel := _UI.panel(
			parent, Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 7.0, 2), "SidebarStories", true
		)
		var sb := _UI.vbox(sb_panel, 4, "", true)
		_sidebar_section_header(sb, stories_hdr, UiSymbols.tex("win_news"))
		for raw_s in stories_list:
			if not (raw_s is Dictionary):
				continue
			var st: Dictionary = raw_s as Dictionary
			var item_col: VBoxContainer = _UI.panel_vbox(
				sb, Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.45), 1, 5.0, 2), 2, "", true
			)
			_UI.wlbl(item_col, str(st.get("name", "")), 13, Illustrated.INK, &"RowLabel", "", true)
			var st_lbl: String = str(st.get("stage_label", st.get("stage", "")))
			var b_left: int = int(st.get("budget_left", 0))
			var lt_ic: String = UiSymbols.bb("linh_thach", 14)
			var budget_part: String = ("%s %s" % [lt_ic, HudReadouts.stones_text(float(b_left))]) if lt_ic != "" else HudReadouts.stones_text(float(b_left))
			var rail_bb: String = (
				"%s  ·  %s" % [UiSymbols.escape_bbcode(st_lbl), budget_part]
				if st_lbl != ""
				else budget_part
			)
			var rail_r: RichTextLabel = _UI.rtxt(item_col, rail_bb, 13, Color(Illustrated.INK, 0.88), true, "", true)
			rail_r.theme_type_variation = &"PaperRichText"


func _sidebar_section_header(parent: Control, title: String, icon_tex: Texture2D = null) -> HBoxContainer:
	var row: HBoxContainer = Illustrated.brass_section_header(parent, title, icon_tex)
	var lbl: Label = row.get_node_or_null("HeaderTitle") as Label
	if lbl != null:
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.clip_text = true
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var filigree: Control = row.get_node_or_null("HeaderFiligree") as Control
	if filigree != null:
		filigree.size_flags_horizontal = Control.SIZE_FILL
	return row


func _make_tab_button(tab_id: String, count_str: String, is_compact: bool) -> Button:
	var active: bool = tab_id == _active_tab
	var b := _UI.btn(null, "", Callable(), "Tab_" + tab_id)
	b.toggle_mode = true
	b.button_pressed = active
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_set_btn_icon(b, _tab_icon_id(tab_id), 16)
	var title: String = _tab_title_loc(tab_id)
	if is_compact:
		b.text = "%s (%s)" % [title, count_str]
	else:
		b.text = "%s [%s]" % [title, count_str]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	WindowUiHelpers.style_active_tab(b, active, is_compact)
	if not is_compact:
		for st_name in [&"normal", &"hover", &"pressed", &"disabled"]:
			var sb: StyleBox = b.get_theme_stylebox(st_name)
			if sb != null:
				var dup: StyleBox = sb.duplicate()
				dup.content_margin_left = 8.0
				dup.content_margin_right = 8.0
				b.add_theme_stylebox_override(st_name, dup)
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
	var box: VBoxContainer = _quest_section(
		parent,
		"active_journal",
		_t("ui.quests.nhat_ky_uy_thac_ang_lam", {"p0": active_list.size(), "p1": cap}),
		UiSymbols.tex("win_quests"),
		"ActiveJournalSection"
	)
	if active_list.is_empty():
		var empty_l := line(_t("ui.quests.chua_nhan_uy_thac_nao_xem_muc_loi_moi_hoac_b"), box)
		empty_l.name = "EmptyJournal"
	else:
		for raw_q in active_list:
			if raw_q is Dictionary:
				_add_active_quest_card(box, raw_q as Dictionary)
	if not completed_list.is_empty():
		var cbox: VBoxContainer = _quest_section(
			parent,
			"completed_quests",
			_t("ui.quests.uy_thac_a_ket_thuc", {"p0": completed_list.size()}),
			UiSymbols.ornament_texture("seal_jade"),
			"CompletedQuestsSection"
		)
		for raw_c in completed_list.slice(0, 8):
			if not (raw_c is Dictionary):
				continue
			var cq: Dictionary = _loc().render_quest(raw_c as Dictionary) if _loc() != null else (raw_c as Dictionary)
			var c_state: String = str(cq.get("state", ""))
			var c_tex: Texture2D = (
				UiSymbols.ornament_texture("seal_jade")
				if c_state == "completed"
				else UiSymbols.ornament_texture("seal_vermilion")
			)
			var c_row := _UI.hbox(cbox, 6, "", true)
			if c_tex != null:
				var cic := _UI.tex_rect(c_row, c_tex, Vector2(14, 14))
				cic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var cq_loc: Dictionary = _localize_quest_fields(cq)
			var c_txt: String = (
				"[%s] %s — %s (%s)"
				% [
					_tier_label(str(cq_loc.get("tier", ""))),
					str(cq_loc.get("name", "")),
					_state_label(c_state),
					str(cq_loc.get("offerer_name", ""))
				]
			)
			_UI.wlbl(c_row, c_txt, 13, Illustrated.INK, &"", "", true)


func _localize_quest_fields(raw_q: Dictionary) -> Dictionary:
	var l: Loc = _loc()
	var q: Dictionary = l.render_quest(raw_q) if l != null else raw_q.duplicate(true)
	if l == null:
		return q
	var shared_p: Dictionary = Dictionary(q.get("params", {})) if q.get("params") is Dictionary else {}
	var nk: String = str(q.get("name_key", "")).strip_edges()
	if not nk.is_empty() and l.has_key(nk):
		var np: Dictionary = Dictionary(q.get("name_params", {})) if q.get("name_params") is Dictionary else {}
		q["name"] = l.t(nk, np if not np.is_empty() else shared_p)
	var sk: String = str(q.get("stake_text_key", "")).strip_edges()
	if not sk.is_empty() and l.has_key(sk):
		var sp: Dictionary = Dictionary(q.get("stake_text_params", {})) if q.get("stake_text_params") is Dictionary else {}
		q["stake_text"] = l.t(sk, sp if not sp.is_empty() else shared_p)
	var ok_k: String = str(q.get("offer_text_key", q.get("text_key", ""))).strip_edges()
	if not ok_k.is_empty() and l.has_key(ok_k):
		var op: Dictionary = Dictionary(q.get("offer_text_params", {})) if q.get("offer_text_params") is Dictionary else {}
		if op.is_empty() and q.get("text_params") is Dictionary:
			op = Dictionary(q.get("text_params", {}))
		q["offer_text"] = [l.t(ok_k, op if not op.is_empty() else shared_p)]
	return q


func _add_active_quest_card(parent: Control, raw_q: Dictionary) -> void:
	var q: Dictionary = _localize_quest_fields(raw_q)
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
	var offer_kind: String = str(q.get("offer_kind", "person"))
	var offerer_str: String = str(q.get("offerer_name", ""))
	var budget_b: int = int(Dictionary(q.get("budget", {})).get("B", 0))
	var paid_tot: int = int(q.get("paid_total", 0))
	var outcomes: Array = Array(q.get("outcomes", []))

	var card := _UI.panel(
		null,
		Illustrated.box(
			Illustrated.PAPER, Illustrated.CINNABAR if (tight or is_focused) else Illustrated.BRASS, 2, 6.0, 3
		),
		"QuestCard_" + qid,
		true
	)
	_attach_bagua_watermark(card)
	var col := _UI.vbox(card, 3)

	# Row 1: Framed 44x44 destination vista + title/badges + compact meta/reward pills
	var top := _UI.hbox(col, 8, "", true)
	top.add_child(_make_quest_emblem(q, false))
	var head_col := _UI.vbox(top, 2, "", true)
	var title_row := _UI.hbox(head_col, 6, "", true)
	var title_lbl: Label = _UI.wlbl(title_row, str(q.get("name", qid)), 15, Illustrated.INK, &"HeadingLabel", "", true)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_lbl.custom_minimum_size = Vector2(110, 0)
	var badges := _UI.hbox(title_row, 4)
	badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badges.add_child(
		_icon_badge_pill(
			"badge_star_dao",
			_tier_label(tier_s),
			Illustrated.CINNABAR if tier_s in ["major", "legendary"] else Illustrated.PAPER_TILE,
			Illustrated.BRASS,
			Illustrated.BONE if tier_s in ["major", "legendary"] else Illustrated.GILT
		)
	)
	badges.add_child(
		_icon_badge_pill(
			"seal_vermilion" if is_orphaned else "win_quests",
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

	var meta_row := _UI.hflow(head_col, 8, 2, "QuestMeta_" + qid)
	var issuer_name: String = offerer_str if offerer_str != "" else _t("ui.quests.bang_uy_thac")
	var issuer_ic: String = "win_sect" if offer_kind == "sect" else "bubble_people"
	meta_row.add_child(UiSymbols.inline_chip(issuer_ic, issuer_name, 14, null, 13, Illustrated.INK))
	var left_txt: String = _tn("ui.abode.season", "ui.abode.seasons", seasons_left, {"n": seasons_left})
	meta_row.add_child(
		UiSymbols.inline_chip(
			"lifespan", left_txt, 14, null, 13, Illustrated.CINNABAR if tight else Illustrated.GILT
		)
	)
	var paid_tip: String = _t_or(
		"ui.quests.reward_paid_tip",
		"Total reward: {p0} Spirit Stones ({p1} received)",
		"Tổng thưởng: {p0} linh thạch (đã nhận {p1})",
		{"p0": HudReadouts.stones_text(float(budget_b)), "p1": HudReadouts.stones_text(float(paid_tot))}
	)
	_make_reward_pill(
		meta_row,
		"linh_thach",
		HudReadouts.stones_text(float(budget_b)),
		{"title": _t("ui.quests.reward_breakdown"), "fact": paid_tip},
		"QuestRewardPill_" + qid
	)
	_add_bonus_reward_pills(meta_row, q, outcomes, qid)
	_add_deadline_slack_pill(meta_row, q, qid)

	if is_orphaned:
		_add_hidden_meta(col, "OrphanedMeta_" + qid, "Khuyết chủ")

	# Row 2: Sleek 6 px progress gauge
	col.add_child(
		Illustrated.gauge(float(stage_n) / float(stage_cnt), Illustrated.CINNABAR if tight else Illustrated.BRASS, 6.0)
	)
	if tight:
		var warn_txt: String = _strip_ascii_warn(
			_t("ui.quests.canh_bao_gap_han_chi_con_mua_nhung_cac_buoc", {"p0": seasons_left, "p1": rem_s})
		)
		_quest_notice_banner(col, warn_txt, 12, "TightDeadlineWarn_" + qid, false)
	_add_deadline_slack_banner(col, q, qid, tight)

	# Row 3: Compact Current Stage well (saves ~70 px over nested Illustrated.inset)
	var cur_place_id: String = str(cur.get("place_id", ""))
	var cur_place_name: String = str(cur.get("place_name", cur_place_id))
	var cur_presence: String = str(cur.get("presence", "")).strip_edges().to_lower()
	var is_field_mission: bool = cur_kind == "mission" and cur_presence == "field"
	var is_remote_mission: bool = cur_kind == "mission" and cur_presence == "remote"
	var off_site_mission: bool = false
	if is_field_mission and cur_place_id != "":
		if cur.has("off_site"):
			off_site_mission = bool(cur.get("off_site", false))
		elif cur.has("at_stage_place"):
			off_site_mission = not bool(cur.get("at_stage_place", true))
		elif q.has("at_stage_place"):
			off_site_mission = not bool(q.get("at_stage_place", true))
		else:
			var pl_loc: String = str(
				view.get("player_place_id", view.get("location_id", q.get("player_place_id", "")))
			).strip_edges()
			if pl_loc != "":
				off_site_mission = pl_loc != cur_place_id
	if not cur.is_empty():
		var st_panel := _UI.panel(
			col,
			Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 5.0, 2),
			"CurrentStageWell_" + qid,
			true
		)
		var st_col := _UI.vbox(st_panel, 2, "", true)
		var st_head_row := _UI.hbox(st_col, 5, "", true)
		var st_ic_tex: Texture2D = UiSymbols.tex(_stage_kind_icon_id(cur_kind))
		if st_ic_tex != null:
			var st_ic := _UI.tex_rect(st_head_row, st_ic_tex, Vector2(15, 15))
			st_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			st_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st_title: String = str(cur.get("title", ""))
		var st_place: String = cur_place_name
		var st_desc: String = str(cur.get("description", _text_join(cur.get("text", []))))
		var stage_tag: String = _t_or(
			"ui.quests.stage_compact_head",
			"Stage {p0}/{p1} · {p2}",
			"Bước {p0}/{p1} · {p2}",
			{"p0": stage_n, "p1": stage_cnt, "p2": _stage_kind_label(cur_kind)}
		)
		var head_parts: PackedStringArray = PackedStringArray(["[b]%s[/b]" % UiSymbols.escape_bbcode(stage_tag)])
		if st_title != "":
			head_parts.append(UiSymbols.escape_bbcode(st_title))
		var head_bb: String = " — ".join(head_parts)
		if st_place != "":
			var pl_ic: String = UiSymbols.bb("win_places", 14)
			head_bb += (
				("  ·  %s %s" % [pl_ic, UiSymbols.escape_bbcode(st_place)])
				if pl_ic != ""
				else ("  ·  " + UiSymbols.escape_bbcode(st_place))
			)
		var head_r: RichTextLabel = _UI.rtxt(st_head_row, head_bb, 13, Illustrated.GILT, true, "", true)
		head_r.theme_type_variation = &"PaperRichText"
		if is_field_mission or is_remote_mission:
			var pres_badge: PanelContainer = _icon_badge_pill(
				"win_places" if is_field_mission else "bubble_explore",
				(
					_t_or("ui.quests.presence_field", "On-site", "Tại chỗ")
					if is_field_mission
					else _t_or("ui.quests.presence_remote", "Remote", "Từ xa")
				),
				(
					(Color("#E8D2AA") if off_site_mission else Illustrated.PAPER)
					if is_field_mission
					else RosewoodTheme.semantic_good_bg()
				),
				(
					(Illustrated.CINNABAR if off_site_mission else Illustrated.BRASS)
					if is_field_mission
					else RosewoodTheme.semantic_good_paper()
				),
				(
					(Illustrated.CINNABAR if off_site_mission else Illustrated.INK)
					if is_field_mission
					else RosewoodTheme.semantic_good_paper()
				)
			)
			pres_badge.name = "MissionPresenceBadge_" + qid
			pres_badge.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(
				pres_badge,
				{
					"title": (
						_t_or("ui.quests.presence_field", "On-site", "Tại chỗ")
						if is_field_mission
						else _t_or("ui.quests.presence_remote", "Remote", "Từ xa")
					),
					"summary": (
						_t_or(
							"ui.quests.presence_field_tip",
							"Field mission: must be performed while standing at {p0}.",
							"Nhiệm vụ thực địa: cần có mặt trực tiếp tại {p0}.",
							{"p0": st_place if st_place != "" else _t_or("ui.quests.target_location", "the quest destination", "địa điểm ủy thác")}
						)
						if is_field_mission
						else _t_or(
							"ui.quests.presence_remote_tip",
							"Remote mission: can be carried out from any location.",
							"Nhiệm vụ từ xa: có thể thực hiện ở bất kỳ địa điểm nào."
						)
					),
				}
			)
			st_head_row.add_child(pres_badge)
		if st_desc != "":
			var desc_lbl := _UI.wlbl(st_col, _clean_lt_text(st_desc), 13, Illustrated.INK, &"", "", true)
			desc_lbl.max_lines_visible = 2
			desc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			if st_desc.length() > 96:
				_UI.ctl(
					st_panel,
					{
						"mf": Control.MOUSE_FILTER_STOP,
						"tip": {"title": st_title if st_title != "" else stage_tag, "summary": _clean_lt_text(st_desc)}
					}
				)

	# Row 4: Concise later stages line + compact action buttons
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
			col, "{sym:win_places} %s" % later_txt, 12, true, true, "", true
		)
		later_r.add_theme_color_override(&"default_color", Color(Illustrated.INK, 0.80))

	var actions := _UI.hflow(col, 6, 4)
	match cur_kind:
		"deliver":
			var db := action_button(
				_t_or("ui.quests.deliver_items_instant", "Deliver items (0 seasons)", "Giao nộp vật phẩm (0 mùa)"),
				"quest_deliver",
				[qid, ""],
				actions
			)
			db.name = "Deliver_" + qid
			db.theme_type_variation = &"CommitButton"
			_set_btn_icon(db, "seal_jade", 15)
		"mission":
			var mb := action_button(_t("ui.quests.lam_nhiem_vu_uy_thac_1_mua"), "quest_mission", [qid], actions)
			mb.name = "Mission_" + qid
			mb.theme_type_variation = &"CommitButton" if not off_site_mission else &""
			_set_btn_icon(mb, "badge_lock_brass" if off_site_mission else "seal_jade", 15)
			if off_site_mission:
				mb.disabled = true
				var loc_hint: String = _t_or(
					"ui.quests.presence_field_offsite_tip",
					"This field mission must be carried out on-site at {p0}. Travel there first.",
					"Nhiệm vụ thực địa này phải thực hiện trực tiếp tại {p0}. Hãy di chuyển tới đó trước.",
					{"p0": cur_place_name}
				)
				mb.accessibility_name = "%s — %s" % [mb.text, loc_hint]
				TooltipLayer.set_tip(
					mb,
					{
						"title": mb.text,
						"fact": _t_or(
							"ui.quests.presence_field_required_fact",
							"Requires presence at {p0}",
							"Cần có mặt tại {p0}",
							{"p0": cur_place_name}
						),
						"summary": loc_hint,
					}
				)
		"event", "defeat":
			var sb := action_button(_t("ui.quests.bat_au_buoc_nay_1_mua"), "quest_start_stage", [qid], actions)
			sb.name = "StartStage_" + qid
			sb.theme_type_variation = &"CommitButton"
			_set_btn_icon(sb, "badge_combat_jian" if cur_kind == "defeat" else "seal_jade", 15)
	if cur_place_id != "":
		var tb := action_button(
			_t("ui.quests.i_toi", {"p0": cur_place_name}),
			"travel_place",
			[cur_place_id],
			actions
		)
		tb.name = "Travel_" + qid
		_set_btn_icon(tb, "win_places", 15)
	if is_orphaned:
		var drop_b := action_button(_t("ui.quests.bo_uy_thac_khong_phat"), "quest_drop", [qid], actions)
		drop_b.name = "Drop_" + qid
		_set_btn_icon(drop_b, "seal_vermilion", 15)
		_style_demoted_danger_button(drop_b)
	else:
		var ab := action_button(_t("ui.quests.abandon_btn"), "quest_abandon", [qid], actions)
		ab.name = "Abandon_" + qid
		_set_btn_icon(ab, "seal_vermilion", 15)
		_style_demoted_danger_button(ab)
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
	var box: VBoxContainer = _quest_section(
		parent,
		"quest_offers",
		_t("ui.quests.loi_moi_uy_thac_ca_nhan_tong_mon", {"p0": offers_list.size()}),
		UiSymbols.tex("bubble_people"),
		"OffersSection"
	)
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
	var q: Dictionary = _localize_quest_fields(raw_q)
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
			Illustrated.PAPER, Illustrated.CINNABAR if tier in ["major", "legendary"] else Illustrated.BRASS, 2, 7.0, 3
		),
		("BoardCard_" if is_board else "OfferCard_") + qid,
		true
	)
	_attach_bagua_watermark(card)
	var col := _UI.vbox(card, 4)

	# Precompute reward & duration metadata so both decision pills sit cleanly in the top header strip.
	var b_val: int = int(budget.get("B", 0))
	var stage_pays: Array = Array(budget.get("stage_pays", []))
	var final_pay: int = int(budget.get("final_pay", 0))
	var cash_max: int = int(budget.get("cash_max", 0))
	var deliver_max: int = int(budget.get("deliver_max", 0))
	var s_plan: int = int(budget.get("S_plan", 0))
	var sp_strs: PackedStringArray = PackedStringArray()
	for sp in stage_pays:
		sp_strs.append(HudReadouts.stones_text(float(int(sp))))
	var bd_lines: Array = [
		_clean_lt_text(_t("ui.quests.tong_ngan_sach_b_lt_s_plan_mua", {"p0": b_val, "p1": s_plan})),
		_clean_lt_text(_t("ui.quests.thuong_cac_buoc", {"p0": ", ".join(sp_strs) if not sp_strs.is_empty() else "—"})),
		_clean_lt_text(_t("ui.quests.thuong_chot_final_lt", {"p0": final_pay})),
		_clean_lt_text(_t("ui.quests.tran_tien_mat_20_lt_tran_giao_nop_50_lt", {"p0": cash_max, "p1": deliver_max})),
	]

	# Header: Framed 44x44 vista/emblem + Name + Painted Reward Pills + Duration + Tier + Deadline
	var top := _UI.hbox(col, 8)
	top.add_child(_make_quest_emblem(q, false))
	var head_col: VBoxContainer = _UI.vbox(top, 3, "", true) if compact else null
	var title_lbl: Label = _UI.wlbl(
		head_col if compact else top, str(q.get("name", qid)), 15, Illustrated.INK, &"HeadingLabel", "", true
	)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_lbl.custom_minimum_size = Vector2(120, 0)
	var badges: Control = _UI.hflow(head_col, 5, 4, "HeaderPills_" + qid) if compact else _UI.hbox(top, 4, "HeaderPills_" + qid)
	badges.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_make_reward_pill(
		badges,
		"linh_thach",
		HudReadouts.stones_text(float(b_val)),
		{
			"title": _t("ui.quests.reward_breakdown"),
			"fact": _clean_lt_text("%d LT" % b_val),
			"summary": _t("ui.quests.ngan_sach_bi_khoa_co_inh_ngay_khi_nhan_uy_th"),
			"lines": bd_lines
		},
		"BudgetBreakdown_" + qid
	)
	_add_bonus_reward_pills(badges, q, outcomes, qid)
	if s_plan > 0:
		badges.add_child(
			_icon_badge_pill(
				"lifespan",
				_t("ui.quests.seasons_count", {"p0": s_plan}),
				Illustrated.PAPER_TILE,
				Illustrated.BRASS_DIM,
				Illustrated.INK
			)
		)
	badges.add_child(
		_icon_badge_pill(
			"badge_star_dao",
			_tier_label(tier),
			Illustrated.CINNABAR if tier in ["major", "legendary"] else Illustrated.PAPER_TILE,
			Illustrated.BRASS,
			Illustrated.BONE if tier in ["major", "legendary"] else Illustrated.GILT
		)
	)
	badges.add_child(
		_icon_badge_pill(
			"lifespan",
			_t("ui.quests.han_mua", {"p0": deadline}),
			Illustrated.PAPER_TILE,
			Illustrated.BRASS_DIM,
			Illustrated.INK
		)
	)
	_add_deadline_slack_pill(badges, q, qid)
	_add_hidden_meta(col, "RewardMeta_" + qid, "%d LT" % b_val)
	if tier == "major":
		_add_hidden_meta(col, "TierMeta_" + qid, "Trọng vụ")
	_add_deadline_slack_banner(col, q, qid, false)

	# Secondary offers (when not pinned in footer bar) show Accept/Decline above the lore wall so they never hide below fold.
	if not pin_in_footer:
		var top_actions := _UI.hflow(col, 8, 4, "InlineOfferActions_" + qid)
		var accept_reason_top: String = (
			_t("ui.quests.a_u_uy_thac_ang_lam", {"p0": active_count, "p1": cap}) if active_count >= cap else ""
		)
		var acc_top := action_button(
			_t("ui.quests.accept_btn"), "quest_accept", [qid], top_actions, accept_reason_top
		)
		acc_top.name = "Accept_" + qid
		acc_top.theme_type_variation = &"CommitButton"
		_set_btn_icon(acc_top, "seal_jade", 15)
		if not is_board:
			var dec_top := action_button(_t("ui.quests.decline_btn"), "quest_decline", [qid], top_actions)
			dec_top.name = "Decline_" + qid
			_set_btn_icon(dec_top, "seal_vermilion", 15)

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
		_UI.sym_rtxt(col, "  ·  ".join(meta_parts), 13, true, true, "", true)
	var sf_text: String = _format_source_fact(source_fact, stake_text)
	if sf_text != "":
		var sf_lbl: String = _t("ui.quests.source_line", {"p0": sf_text})
		_UI.sym_rtxt(
			col,
			"{sym:win_quests} %s" % sf_lbl,
			13,
			true,
			true,
			"SourceFact_" + qid,
			true
		)
	var offer_body: String = _text_join(offer_lines)
	if offer_body != "":
		var ob_r: RichTextLabel = _UI.rtxt(
			col, UiSymbols.auto_decorate_line(_clean_lt_text(offer_body), 13, true), 13, Color(Illustrated.INK, 0.92), true, "", true
		)
		ob_r.theme_type_variation = &"PaperRichText"
	if adversary_name != "":
		var adv_txt: String = _t("ui.quests.adversary_line", {"p0": adversary_name})
		var adv_r: RichTextLabel = _UI.sym_rtxt(
			col, "{sym:badge_combat_jian} {bad:%s}" % adv_txt, 13, true, true, "Adversary_" + qid, true
		)
		adv_r.add_theme_color_override(&"default_color", Illustrated.CINNABAR)

	# Resolved world effects (outcomes: ending, role, effect, amount; AC-QS-119, AC-QS-128)
	if not outcomes.is_empty():
		var ob_panel := _UI.panel(
			col,
			Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 6.0, 2),
			"WorldOutcomes_" + qid,
			true
		)
		var ob := _UI.vbox(ob_panel, 4, "", true)
		Illustrated.brass_section_header(ob, _t("ui.quests.world_outcomes_title"), UiSymbols.tex("achievement_earned"))
		var ogrid: GridContainer = Illustrated.grid(ob, 1 if compact else 2, 6)
		for oi in outcomes.size():
			var raw_oc: Variant = outcomes[oi]
			if not (raw_oc is Dictionary):
				continue
			var oc: Dictionary = raw_oc as Dictionary
			var oc_r: RichTextLabel = _UI.rtxt(
				ogrid,
				UiSymbols.auto_decorate_line(_format_world_outcome_spec(oc), 13, true),
				13,
				Illustrated.INK,
				true,
				"",
				true
			)
			oc_r.theme_type_variation = &"PaperRichText"
			if str(oc.get("effect", "")) == "wealth" and oc.get("amount", null) != null:
				var wn: int = int(oc.get("amount", 0))
				if wn != 0:
					_add_hidden_meta(col, "OutcomeMeta_%s_%d" % [qid, oi], "%+d LT" % wn)

	# Stage 1 in full + Later stages as kind & place ONLY (AC-QS-79)
	if not stage_1.is_empty():
		var s1_kind: String = str(stage_1.get("kind", ""))
		var s1_panel := _UI.panel(
			col,
			Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 6.0, 2),
			"Stage1Full_" + qid,
			true
		)
		var s1_box := _UI.vbox(s1_panel, 3, "", true)
		Illustrated.brass_section_header(
			s1_box,
			_t("ui.quests.buoc_1_chi_tiet_ay_u", {"p0": _stage_kind_label(s1_kind)}),
			UiSymbols.tex(_stage_kind_icon_id(s1_kind))
		)
		var s1_title: String = str(stage_1.get("title", ""))
		var s1_place: String = str(stage_1.get("place_name", stage_1.get("place_id", "")))
		var s1_win: int = int(stage_1.get("window", 0))
		var s1_head_bb: String = _format_stage_head_bb(s1_title, s1_place, s1_win, 13)
		if s1_head_bb != "":
			var s1_hr: RichTextLabel = _UI.rtxt(s1_box, s1_head_bb, 13, Illustrated.GILT, true, "", true)
			s1_hr.theme_type_variation = &"PaperRichText"
		var s1_desc: String = str(stage_1.get("description", _text_join(stage_1.get("text", []))))
		if s1_desc != "":
			var s1_dr: RichTextLabel = _UI.rtxt(
				s1_box, UiSymbols.auto_decorate_line(_clean_lt_text(s1_desc), 13, true), 13, Illustrated.INK, true, "", true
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
			col, "{sym:win_places} %s" % ls_txt, 12, true, true, "LaterStages_" + qid, true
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
		_quest_notice_banner(col, _strip_ascii_warn(lg_txt), 13, "LastingGainNotice_" + qid, not no_room)

	parent.add_child(card)


# --- Tab 3: Board (AC-QS-80) -----------------------------------------------------------------------------------------


func _build_board_tab(
	parent: Control,
	board_list: Array,
	active_count: int,
	cap: int,
	pinned_qid: String = "",
	rumor_leads: Array = []
) -> void:
	var box: VBoxContainer = _quest_section(
		parent,
		"quest_board",
		_t("ui.quests.bang_uy_thac_ia_phuong_3", {"p0": board_list.size()}),
		UiSymbols.tex("bubble_sect"),
		"BoardSection"
	)
	_quest_notice_banner(box, _t("ui.quests.bang_uy_thac_tai_tong_mon_tran_thi_ang_toi_a"), 13, "BoardInfo", true)
	if board_list.is_empty():
		var empty_l := line(_t("ui.quests.ia_iem_hien_tai_khong_co_phieu_nao_tren_bang"), box)
		empty_l.name = "EmptyBoard"
	else:
		for raw_b in board_list:
			if raw_b is Dictionary:
				var bd: Dictionary = raw_b as Dictionary
				var is_pinned: bool = pinned_qid != "" and str(bd.get("id", "")) == pinned_qid
				_add_offer_card(box, bd, active_count, cap, 0.0, 48.0, false, true, is_pinned)
	_build_rumor_leads_section(parent, rumor_leads)


func _build_journal_rumor_hint(parent: Control, rumor_leads: Array) -> void:
	var panel := _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 2),
		"JournalRumorLeadsHint",
		true
	)
	var row := _UI.hbox(panel, 8, "", true)
	var msg: String = _t_or(
		"ui.quests.journal_rumor_hint",
		"{p0} Regional Major Rumor Lead(s) posted on nearby Quest Boards.",
		"Có {p0} đầu mối Trọng vụ đang lưu truyền trên bảng ủy thác trong vùng.",
		{"p0": rumor_leads.size()}
	)
	var lbl := _UI.wlbl(row, msg, 13, Illustrated.INK, &"RowLabel", "", true)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var go_btn := _UI.btn(
		row,
		_t_or("ui.quests.view_rumor_leads_btn", "View Rumor Leads", "Xem đầu mối"),
		func(): select_tab(TAB_BOARD),
		"OpenRumorLeadsBtn"
	)
	_set_btn_icon(go_btn, "badge_star_dao", 14)


func _build_rumor_leads_section(parent: Control, rumor_leads: Array) -> void:
	var box: VBoxContainer = _quest_section(
		parent,
		"rumor_leads",
		_t_or(
			"ui.quests.rumor_leads_title",
			"Regional Major Rumor Leads ({p0})",
			"Đầu mối Trọng vụ trong vùng ({p0})",
			{"p0": rumor_leads.size()}
		),
		UiSymbols.tex("badge_star_dao"),
		"RegionalRumorLeadsPanel"
	)
	_quest_notice_banner(
		box,
		_t_or(
			"ui.quests.rumor_leads_intro",
			"Major commissions are never posted directly on boards; seek out the named contact in person before the rumor fades.",
			"Trọng vụ không treo trực tiếp trên bảng; hãy đích thân tìm người liên hệ trước khi lời đồn lắng xuống."
		),
		12,
		"RumorLeadsIntro",
		true
	)
	if rumor_leads.is_empty():
		var empty_l := line(
			_t_or(
				"ui.quests.rumor_leads_empty",
				"No Major rumor leads are circulating on regional boards right now.",
				"Hiện chưa có đầu mối Trọng vụ nào trên bảng ủy thác trong vùng."
			),
			box
		)
		empty_l.name = "EmptyRumorLeads"
		return
	for idx in rumor_leads.size():
		var raw_l: Variant = rumor_leads[idx]
		if not (raw_l is Dictionary):
			continue
		var lead: Dictionary = raw_l as Dictionary
		var lid: String = str(lead.get("id", "lead_%d" % idx))
		var safe_lid: String = lid.replace(":", "_").replace("/", "_")
		var t_name: String = str(lead.get("template_name", lead.get("template_id", "")))
		if t_name == "":
			t_name = _t_or("ui.quests.rumor_unnamed", "Regional Major Lead", "Đầu mối Trọng vụ")
		var contact_id: String = str(lead.get("contact_npc_id", ""))
		var contact_name: String = str(lead.get("contact_npc_name", contact_id))
		var contact_place_id: String = str(lead.get("contact_place_id", ""))
		var contact_place_name: String = str(lead.get("contact_place_name", contact_place_id))
		var board_place_name: String = str(lead.get("board_place_name", lead.get("board_place_id", "")))
		var exp_s: int = int(lead.get("expires_season", 0))

		var card := _UI.panel(
			box,
			Illustrated.box(Illustrated.PAPER, Illustrated.CINNABAR, 2, 6.0, 3),
			"RumorLeadCard_" + safe_lid,
			true
		)
		_attach_bagua_watermark(card)
		var col := _UI.vbox(card, 4)
		var top := _UI.hbox(col, 8, "", true)
		var title_lbl: Label = _UI.wlbl(top, t_name, 14, Illustrated.INK, &"HeadingLabel", "", true)
		title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(
			_icon_badge_pill(
				"badge_star_dao",
				_t_or("ui.quests.rumor_major_badge", "Major Rumor", "Tin đồn Trọng vụ"),
				Illustrated.CINNABAR,
				Illustrated.BRASS,
				Illustrated.BONE
			)
		)
		var meta := _UI.hflow(col, 8, 3, "RumorMeta_" + safe_lid)
		if contact_name != "":
			meta.add_child(
				UiSymbols.inline_chip(
					"bubble_people",
					_t_or(
						"ui.quests.rumor_contact",
						"Contact: {p0}",
						"Liên hệ: {p0}",
						{"p0": contact_name}
					),
					14,
					null,
					13,
					Illustrated.INK
				)
			)
		if contact_place_name != "":
			meta.add_child(
				UiSymbols.inline_chip(
					"win_places",
					_t_or(
						"ui.quests.rumor_location",
						"Whereabouts: {p0}",
						"Tung tích: {p0}",
						{"p0": contact_place_name}
					),
					14,
					null,
					13,
					Illustrated.GILT
				)
			)
		if board_place_name != "":
			meta.add_child(
				UiSymbols.inline_chip(
					"bubble_sect",
					_t_or(
						"ui.quests.rumor_posted_at",
						"Posted at: {p0}",
						"Niêm yết tại: {p0}",
						{"p0": board_place_name}
					),
					14,
					null,
					12,
					Color(Illustrated.INK, 0.80)
				)
			)
		if exp_s > 0:
			meta.add_child(
				UiSymbols.inline_chip(
					"lifespan",
					_t_or(
						"ui.quests.rumor_expires_season",
						"Expires season {p0}",
						"Hết hạn mùa {p0}",
						{"p0": exp_s}
					),
					14,
					null,
					12,
					Illustrated.GILT
				)
			)
		var acts := _UI.hflow(col, 6, 4, "RumorActions_" + safe_lid)
		if contact_id != "":
			var person_btn := _UI.btn(
				acts,
				_t_or(
					"ui.quests.rumor_inspect_contact",
					"Inspect {p0}",
					"Xem {p0}",
					{"p0": contact_name if contact_name != "" else contact_id}
				),
				func(): open_requested.emit("person", contact_id, ""),
				"RumorContact_" + safe_lid
			)
			_set_btn_icon(person_btn, "bubble_people", 14)
		if contact_place_id != "":
			var tr_btn := action_button(
				_t_or(
					"ui.quests.rumor_travel_btn",
					"Travel to {p0}",
					"Đi tới {p0}",
					{"p0": contact_place_name if contact_place_name != "" else contact_place_id}
				),
				"travel_place",
				[contact_place_id],
				acts
			)
			tr_btn.name = "RumorTravel_" + safe_lid
			_set_btn_icon(tr_btn, "win_places", 14)


func _add_deadline_slack_pill(pill_row: Control, q: Dictionary, qid: String) -> void:
	var has_inacc: bool = bool(q.get("has_inaccessible", false))
	if not has_inacc and not q.has("slack_seasons"):
		return
	var slack_s: int = int(q.get("slack_seasons", 0))
	var travel_s: float = float(q.get("travel_seasons", 0.0))
	var travel_ceil: int = int(q.get("travel_seasons_ceil", ceili(travel_s)))
	var total_s: int = int(q.get("total_seasons", 0))
	var can_meet: bool = bool(q.get("can_meet_deadline", slack_s >= 0 and not has_inacc))
	var pill_sym: String = "win_places"
	var pill_text: String = ""
	var bg: Color = Illustrated.PAPER_TILE
	var border: Color = Color("#2D7A56")
	var fg: Color = Color("#2D7A56")
	if has_inacc:
		pill_sym = "seal_vermilion"
		pill_text = _t_or("ui.quests.slack_unreachable_pill", "Unreachable Stop", "Chặng không tới được")
		bg = Illustrated.CINNABAR
		border = Illustrated.BRASS
		fg = Illustrated.BONE
	elif slack_s < 0 or not can_meet:
		pill_sym = "seal_vermilion"
		var deficit: int = maxi(1, absi(slack_s))
		pill_text = (
			_t_or(
				"ui.quests.slack_short_pill",
				"Short {p0}s (Travel {p1}s)",
				"Thiếu {p0} mùa (Đi {p1}m)",
				{"p0": deficit, "p1": travel_ceil}
			)
			if travel_ceil > 0
			else _t_or("ui.quests.slack_short_no_travel", "Short {p0}s", "Thiếu {p0} mùa", {"p0": deficit})
		)
		bg = Illustrated.CINNABAR
		border = Illustrated.BRASS
		fg = Illustrated.BONE
	elif slack_s <= 1:
		pill_sym = "lifespan"
		pill_text = (
			_t_or(
				"ui.quests.slack_tight_pill",
				"Slack +{p0}s (Travel {p1}s)",
				"Dư +{p0} mùa (Đi {p1}m)",
				{"p0": slack_s, "p1": travel_ceil}
			)
			if travel_ceil > 0
			else _t_or("ui.quests.slack_ok_no_travel", "Slack +{p0}s", "Dư +{p0} mùa", {"p0": slack_s})
		)
		bg = Color("#E8D2AA")
		border = Illustrated.CINNABAR
		fg = Illustrated.CINNABAR
	else:
		pill_sym = "win_places"
		pill_text = (
			_t_or(
				"ui.quests.slack_ok_pill",
				"Slack +{p0}s (Travel {p1}s)",
				"Dư +{p0} mùa (Đi {p1}m)",
				{"p0": slack_s, "p1": travel_ceil}
			)
			if travel_ceil > 0
			else _t_or("ui.quests.slack_ok_no_travel", "Slack +{p0}s", "Dư +{p0} mùa", {"p0": slack_s})
		)
	var pill: PanelContainer = _icon_badge_pill(pill_sym, pill_text, bg, border, fg)
	pill.name = "QuestSlackPill_" + qid
	pill.mouse_filter = Control.MOUSE_FILTER_STOP
	pill.focus_mode = Control.FOCUS_ALL
	var tip_lines: Array = [
		_t_or(
			"ui.quests.slack_tip_travel",
			"Estimated travel: {p0} seasons (rounded {p1}s)",
			"Thời gian di chuyển ước tính: {p0} mùa (làm tròn {p1} mùa)",
			{"p0": "%.1f" % travel_s, "p1": travel_ceil}
		),
		_t_or(
			"ui.quests.slack_tip_total",
			"Total required (stages + travel): {p0} seasons",
			"Tổng thời gian cần (chặng + đi lại): {p0} mùa",
			{"p0": total_s}
		),
		_t_or(
			"ui.quests.slack_tip_slack",
			"Deadline slack: {p0} seasons",
			"Độ dư hạn chót: {p0} mùa",
			{"p0": "%+d" % slack_s}
		),
	]
	TooltipLayer.set_tip(
		pill,
		{
			"title": _t_or("ui.quests.slack_tip_title", "Travel-Aware Deadline Slack", "Độ dư hạn chót (tính đường đi)"),
			"fact": pill_text,
			"lines": tip_lines,
		}
	)
	pill_row.add_child(pill)


func _unreachable_reason_label(code: String) -> String:
	match code.strip_edges().to_lower():
		"place_closed":
			return _t_or("ui.quests.unreachable_reason.place_closed", "closed", "đang đóng")
		"missing_place":
			return _t_or("ui.quests.unreachable_reason.missing_place", "location unavailable", "không có địa điểm")
		"unreachable":
			return _t_or("ui.quests.unreachable_reason.unreachable", "no route", "không có đường tới")
		"destination_unknown":
			return _t_or("ui.quests.unreachable_reason.destination_unknown", "unknown destination", "chưa biết đường")
		"no_origin":
			return _t_or("ui.quests.unreachable_reason.no_origin", "origin unknown", "chưa rõ xuất phát")
		_:
			return code.replace("_", " ")


func _add_deadline_slack_banner(card_col: Control, q: Dictionary, qid: String, already_tight_banner: bool) -> void:
	var has_inacc: bool = bool(q.get("has_inaccessible", false))
	var inacc_stops: Array = Array(q.get("inaccessible_stops", []))
	var slack_s: int = int(q.get("slack_seasons", 0))
	var travel_s: float = float(q.get("travel_seasons", 0.0))
	var travel_ceil: int = int(q.get("travel_seasons_ceil", ceili(travel_s)))
	var total_s: int = int(q.get("total_seasons", 0))
	var can_meet: bool = bool(q.get("can_meet_deadline", slack_s >= 0 and not has_inacc))
	if has_inacc:
		var stop_names: PackedStringArray = PackedStringArray()
		for raw_st in inacc_stops:
			if raw_st is Dictionary:
				var sd: Dictionary = raw_st as Dictionary
				var lbl: String = str(sd.get("place_name", sd.get("place_id", "")))
				var rsn_raw: String = str(sd.get("reason", sd.get("code", "")))
				var rsn_loc: String = _unreachable_reason_label(rsn_raw) if rsn_raw != "" else ""
				if lbl != "":
					stop_names.append("%s (%s)" % [lbl, rsn_loc] if rsn_loc != "" else lbl)
			elif str(raw_st) != "":
				stop_names.append(str(raw_st))
		var warn_msg: String = (
			_t_or(
				"ui.quests.slack_unreachable_banner",
				"Route blocked: one or more stops are currently unreachable ({p0}).",
				"Tuyến đường bị chặn: có chặng hiện chưa thể tới được ({p0}).",
				{"p0": ", ".join(stop_names)}
			)
			if not stop_names.is_empty()
			else _t_or(
				"ui.quests.slack_unreachable_banner_generic",
				"Route blocked: one or more quest destinations are currently unreachable or closed.",
				"Tuyến đường bị chặn: một hoặc nhiều điểm đến hiện chưa mở hoặc chưa biết đường."
			)
		)
		_quest_notice_banner(card_col, warn_msg, 12, "QuestUnreachableWarn_" + qid, false)
	elif q.has("slack_seasons") and (slack_s < 0 or not can_meet) and not already_tight_banner:
		var deficit: int = maxi(1, absi(slack_s))
		var short_msg: String = _t_or(
			"ui.quests.slack_short_banner",
			"Travel-inclusive schedule exceeds deadline by {p0} season(s) (needs ~{p1}s incl. {p2}s travel).",
			"Tính cả đường đi sẽ trễ hạn {p0} mùa (cần ~{p1} mùa, gồm {p2} mùa di chuyển).",
			{"p0": deficit, "p1": total_s, "p2": travel_ceil}
		)
		_quest_notice_banner(card_col, short_msg, 12, "QuestUnreachableWarn_" + qid, false)


# --- Tab 4: Stories (AC-QS-81) ---------------------------------------------------------------------------------------


func _build_stories_tab(parent: Control, stories_list: Array) -> void:
	var box: VBoxContainer = _quest_section(
		parent,
		"active_stories",
		_t("ui.quests.chuoi_su_kien_ang_dien_ra", {"p0": stories_list.size()}),
		UiSymbols.tex("win_news"),
		"StoriesSection"
	)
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
			Illustrated.box(Illustrated.PAPER, Illustrated.CINNABAR if is_focused else Illustrated.BRASS, 2, 8.0, 3),
			"StoryCard_" + sid,
			true
		)
		_attach_bagua_watermark(card)
		var col := _UI.vbox(card, 4)
		var top := _UI.hbox(col, 8)
		top.add_child(_make_quest_emblem(st, true))
		var title_lbl: Label = _UI.wlbl(top, str(st.get("name", sid)), 15, Illustrated.INK, &"HeadingLabel", "", true)
		title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_lbl.custom_minimum_size = Vector2(120, 0)
		top.add_child(
			_icon_badge_pill(
				"win_news",
				str(st.get("stage_label", st.get("stage", ""))),
				Illustrated.PAPER_TILE,
				Illustrated.BRASS,
				Illustrated.GILT
			)
		)
		var last_ev: String = str(st.get("last_event", ""))
		if last_ev != "":
			_UI.sym_rtxt(
				col, "{sym:win_news} %s" % _t("ui.quests.su_kien_gan_nhat", {"p0": last_ev}), 13, true, true, "", true
			)
		var budget_left: int = int(st.get("budget_left", 0))
		var items_left: int = int(st.get("items_left", 0))
		var timeout_left: int = int(st.get("timeout_left", 0))
		var sb_row := _UI.hflow(col, 8, 4, "StoryBudget_" + sid)
		_make_reward_pill(
			sb_row,
			"linh_thach",
			HudReadouts.stones_text(float(budget_left)),
			{
				"title": _t_or("ui.quests.story_budget_title", "Story Reward Pool", "Ngân sách chuỗi"),
				"fact": _clean_lt_text("%d LT" % budget_left)
			},
			"StoryBudgetPill_" + sid
		)
		sb_row.add_child(
			UiSymbols.inline_chip(
				"win_inventory",
				_t_or("ui.quests.story_items_left", "Items left: {p0}", "Vật phẩm còn lại: {p0}", {"p0": items_left}),
				14,
				null,
				13,
				Illustrated.INK
			)
		)
		sb_row.add_child(
			UiSymbols.inline_chip(
				"lifespan",
				_t_or(
					"ui.quests.story_expires_in",
					"Expires in: {p0} seasons",
					"Hết hạn sau: {p0} mùa",
					{"p0": timeout_left}
				),
				14,
				null,
				13,
				Illustrated.GILT
			)
		)
		_add_hidden_meta(col, "StoryBudgetMeta_" + sid, "%d LT" % budget_left)
		box.add_child(card)


# --- Helpers ---------------------------------------------------------------------------------------------------------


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


func _clean_lt_text(raw: String) -> String:
	if not raw.contains(" LT"):
		return raw
	var unit: String = _t_or("ui.quests.spirit_stones_unit", "Spirit Stones", "linh thạch")
	return raw.replace(" LT", " " + unit)


func _quest_section(
	parent: Control, key: String, title: String, icon_tex: Texture2D, panel_name: String = ""
) -> VBoxContainer:
	var p := _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 7.0, 2),
		panel_name,
		true
	)
	var col := _UI.vbox(p, 5, "", true)
	var hdr_row: HBoxContainer = Illustrated.brass_section_header(col, title, icon_tex)
	var hdr_lbl: Label = hdr_row.find_child("HeaderTitle", true, false) as Label
	if hdr_lbl != null:
		hdr_lbl.focus_mode = Control.FOCUS_ALL
		hdr_lbl.accessibility_name = title
		_headings[key] = hdr_lbl
		_heading_order.append(key)
	return col


static func _style_demoted_danger_button(b: Button) -> void:
	if b == null:
		return
	var sb_n: StyleBoxFlat = _UI.sb(Color(Illustrated.CINNABAR, 0.06), Color(Illustrated.CINNABAR, 0.45), 1, 3, 10.0, 4.0)
	var sb_h: StyleBoxFlat = _UI.sb(Color(Illustrated.CINNABAR, 0.14), Color(Illustrated.CINNABAR, 0.78), 1, 3, 10.0, 4.0)
	var sb_p: StyleBoxFlat = _UI.sb(Color(Illustrated.CINNABAR, 0.22), Illustrated.CINNABAR, 1, 3, 10.0, 4.0)
	var sb_d: StyleBoxFlat = _UI.sb(Color(Illustrated.PAPER_TILE, 0.55), Color(Illustrated.SEPIA, 0.35), 1, 3, 10.0, 4.0)
	b.add_theme_stylebox_override(&"normal", sb_n)
	b.add_theme_stylebox_override(&"hover", sb_h)
	b.add_theme_stylebox_override(&"pressed", sb_p)
	b.add_theme_stylebox_override(&"hover_pressed", sb_p)
	b.add_theme_stylebox_override(&"disabled", sb_d)
	var fg := Color("#7A2824")
	b.add_theme_color_override(&"font_color", fg)
	b.add_theme_color_override(&"font_hover_color", Illustrated.CINNABAR)
	b.add_theme_color_override(&"font_focus_color", Illustrated.CINNABAR)
	b.add_theme_color_override(&"font_pressed_color", Color("#5C1012"))
	b.add_theme_color_override(&"font_disabled_color", Color("#5A4A3A"))


static func _add_hidden_meta(parent: Control, node_name: String, text: String) -> void:
	var m := _UI.lbl(parent, text, 0, null, false, &"", node_name)
	m.visible = false
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _attach_bagua_watermark(card: PanelContainer) -> void:
	var wm_tex: Texture2D = UiSymbols.ornament_texture("watermark_bagua")
	if wm_tex == null:
		return
	var host := Control.new()
	host.name = "WatermarkLayer"
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.clip_contents = true
	var wm := TextureRect.new()
	wm.name = "BaguaWatermark"
	wm.texture = wm_tex
	wm.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wm.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wm.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	wm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wm.modulate = Color(1.0, 1.0, 1.0, 0.06)
	wm.anchor_left = 1.0
	wm.anchor_top = 1.0
	wm.anchor_right = 1.0
	wm.anchor_bottom = 1.0
	wm.offset_left = -84.0
	wm.offset_top = -84.0
	wm.offset_right = -4.0
	wm.offset_bottom = -4.0
	host.add_child(wm)
	card.add_child(host)


static func _make_reward_pill(
	parent: Control, icon_id: String, value_text: String, tip: Variant = null, ctl_name: String = ""
) -> PanelContainer:
	var pill := _UI.panel(
		parent, _UI.sb(Color("#24150E"), Illustrated.BRASS, 1, 3, 6.0, 2.0), ctl_name
	)
	_UI.ctl(
		pill,
		{
			"fm": Control.FOCUS_ALL if tip != null else Control.FOCUS_NONE,
			"mf": Control.MOUSE_FILTER_STOP if tip != null else Control.MOUSE_FILTER_IGNORE,
			"sfh": Control.SIZE_SHRINK_BEGIN,
			"sfv": Control.SIZE_SHRINK_CENTER,
		}
	)
	var prow := _UI.hbox(pill, 4)
	prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = UiSymbols.tex(icon_id)
	if tex != null:
		var ic := _UI.tex_rect(prow, tex, Vector2(14, 14))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(prow, value_text, 12, Color("#F5E6C4"), false, &"RowLabel")
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tip != null:
		TooltipLayer.set_tip(pill, tip)
	return pill


func _add_bonus_reward_pills(parent: Control, q: Dictionary, outcomes: Array, qid: String) -> void:
	var shown_renown: bool = false
	var shown_sect: bool = false
	for raw_oc in outcomes:
		if not (raw_oc is Dictionary):
			continue
		var oc: Dictionary = raw_oc as Dictionary
		if str(oc.get("on", "completed")) != "completed":
			continue
		var eff: String = str(oc.get("effect", ""))
		if eff == "standing" and not shown_renown:
			var ns: int = int(oc.get("amount", 0))
			if ns > 0:
				shown_renown = true
				_make_reward_pill(
					parent,
					"renown",
					"+%d" % ns,
					{"title": _t_or("ui.quests.renown_reward", "Renown Reward", "Danh vọng"), "fact": "+%d" % ns},
					"RenownPill_" + qid
				)
		elif eff == "rank" and not shown_sect:
			shown_sect = true
			_make_reward_pill(
				parent,
				"sect",
				_t_or("ui.quests.sect_pill", "Sect", "Tông môn"),
				{"title": _t_or("ui.quests.sect_reward", "Sect Standing & Rank", "Chức vị tông môn")},
				"SectPill_" + qid
			)
	if not shown_sect and str(q.get("offer_kind", "")) == "sect":
		_make_reward_pill(
			parent,
			"sect",
			_t_or("ui.quests.sect_pill", "Sect", "Tông môn"),
			{"title": _t_or("ui.quests.sect_commission", "Sect Commission", "Ủy thác tông môn")},
			"SectPill_" + qid
		)


static func _quest_notice_banner(
	parent: Control, text: String, fs: int = 13, ctl_name: String = "NoticeBanner", is_info: bool = false
) -> PanelContainer:
	var bg: Color = Color("#DDD1B5") if is_info else Color("#E8D2AA")
	var accent: Color = Illustrated.GILT if is_info else Illustrated.CINNABAR
	var text_col: Color = Illustrated.INK if is_info else accent
	var p := _UI.panel(parent, _UI.sb(bg, accent, 1, 3, 7.0, 4.0), ctl_name, true)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _UI.hbox(p, 6, "", true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var icon_tex: Texture2D = (
		UiSymbols.tex("badge_star_dao") if is_info else UiSymbols.ornament_texture("seal_vermilion")
	)
	if icon_tex != null:
		var ic := _UI.tex_rect(row, icon_tex, Vector2(15, 15))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clean_t: String = text.replace("✦ ", "").replace("✦", "").strip_edges()
	var r: RichTextLabel = _UI.sym_rtxt(row, clean_t, fs, true, true, "", true)
	r.add_theme_color_override(&"default_color", text_col)
	return p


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


static func _icon_badge_pill(sym_id: String, text: String, bg: Color, border: Color, fg: Color) -> PanelContainer:
	var p := _UI.panel(null, _UI.sb(bg, border, 1, 3, 6.0, 2.0))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _UI.hbox(p, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if sym_id != "":
		var t: Texture2D = UiSymbols.tex(sym_id)
		if t == null:
			t = UiSymbols.ornament_texture(sym_id)
		if t != null:
			var ic := _UI.tex_rect(row, t, Vector2(14, 14))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.lbl(row, text, 12, fg)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


static func _set_btn_icon(b: Button, sym_id: String, px: int = 16) -> void:
	if sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		t = UiSymbols.ornament_texture(sym_id)
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)
		b.add_theme_constant_override(&"h_separation", 5)


static func _tab_icon_id(tab_id: String) -> String:
	match tab_id:
		TAB_JOURNAL:
			return "win_quests"
		TAB_OFFERS:
			return "bubble_people"
		TAB_BOARD:
			return "bubble_sect"
		TAB_STORIES:
			return "win_news"
	return "win_quests"


static func _stage_kind_icon_id(k: String) -> String:
	match k:
		"defeat":
			return "badge_combat_jian"
		"deliver", "mission":
			return "bubble_market"
		"visit", "event":
			return "bubble_explore"
		"craft":
			return "bubble_work"
		"reach":
			return "cult"
	return "win_quests"


static func _quest_emblem_icon_id(q: Dictionary, is_story: bool) -> String:
	if is_story:
		return "win_news"
	var off_kind: String = str(q.get("offer_kind", ""))
	if off_kind == "sect":
		return "win_sect"
	var st_raw: Variant = q.get("current_stage", q.get("stage_1", {}))
	var st_dict: Dictionary = st_raw as Dictionary if st_raw is Dictionary else {}
	var st_kind: String = str(st_dict.get("kind", ""))
	match st_kind:
		"defeat":
			return "badge_combat_jian"
		"deliver", "mission":
			return "bubble_market"
		"visit", "event":
			return "bubble_explore"
		"craft":
			return "bubble_work"
		"reach":
			return "cult"
	if str(st_dict.get("place_id", q.get("place_id", ""))) != "":
		return "win_places"
	if off_kind == "board":
		return "bubble_sect"
	return "win_quests"


static func _resolve_place_vista(q: Dictionary) -> Texture2D:
	var st_raw: Variant = q.get("current_stage", q.get("stage_1", {}))
	var st_d: Dictionary = st_raw as Dictionary if st_raw is Dictionary else {}
	var place_candidates: Array[String] = []
	for raw_pid in [
		st_d.get("place_id", ""),
		q.get("dest_place_id", ""),
		q.get("place_id", ""),
	]:
		var pid: String = str(raw_pid).strip_edges()
		if pid != "" and not place_candidates.has(pid):
			place_candidates.append(pid)
	for pid in place_candidates:
		var p_path: String = "res://assets/art/places/%s.webp" % pid
		if ResourceLoader.exists(p_path):
			return Illustrated.tex(p_path)
	for raw_cid in [
		st_d.get("continent_id", -1),
		st_d.get("place_continent_id", -1),
		q.get("continent_id", -1),
		q.get("place_continent_id", -1),
	]:
		var cid: int = int(raw_cid)
		if cid > 0:
			var c_path: String = "res://assets/art/places/%d.webp" % cid
			if ResourceLoader.exists(c_path):
				return Illustrated.tex(c_path)
	return null


## Renders a 44×44 framed destination vista (assets/art/places/<dest_place_id>.webp), else an offerer portrait
## medallion when portrait metadata is present, else a brass-rimmed 44×44 dark-wood emblem socket (win_quests/win_places).
static func _make_quest_emblem(q: Dictionary, is_story: bool = false) -> Control:
	var vista_tex: Texture2D = _resolve_place_vista(q)
	if vista_tex != null:
		var v_frame := _UI.panel(null, _UI.sb(Color("#22150E"), Illustrated.BRASS, 2, 3, 2.0, 2.0), "QuestVista")
		v_frame.custom_minimum_size = Vector2(44, 44)
		v_frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		v_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v_frame.clip_contents = true
		var vr := _UI.tex_rect(v_frame, vista_tex, Vector2(36, 36), TextureRect.STRETCH_KEEP_ASPECT_COVERED, "VistaArt")
		vr.clip_contents = true
		vr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return v_frame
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
	var emblem := _UI.panel(null, _UI.sb(Color("#22150E"), Illustrated.BRASS, 2, 4, 4.0, 4.0), "QuestEmblem")
	emblem.custom_minimum_size = Vector2(44, 44)
	emblem.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic_tex: Texture2D = UiSymbols.tex(_quest_emblem_icon_id(q, is_story))
	if ic_tex == null:
		ic_tex = UiSymbols.tex("win_quests")
	if ic_tex != null:
		var ic := _UI.tex_rect(emblem, ic_tex, Vector2(26, 26), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "EmblemIcon")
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
		var win_ic: String = UiSymbols.bb("lifespan", UiSymbols.icon_px(font_size))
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


func _tier_label(tier: String) -> String:
	match tier:
		"errand", "minor":
			return _t_or("ui.quests.tier.errand", "Errand", "Tạp vụ")
		"ordinary":
			return _t_or("ui.quests.tier.ordinary", "Ordinary", "Thường vụ")
		"major":
			return _t_or("ui.quests.tier.major", "Major", "Trọng vụ")
		"legendary":
			return _t_or("ui.quests.tier.legendary", "Legendary", "Truyền kỳ")
	return tier.capitalize()


func _state_label(st: String) -> String:
	match st:
		"active":
			return _t_or("ui.quests.state.active", "Active", "Đang làm")
		"orphaned":
			return _t("ui.quests.orphaned_badge")
		"offered", "unclaimed":
			return _t_or("ui.quests.state.unclaimed", "Unclaimed", "Chưa nhận")
		"completed":
			return _t_or("ui.quests.state.completed", "Completed", "Hoàn thành")
		"failed":
			return _t_or("ui.quests.state.failed", "Failed", "Thất bại")
		"lapsed":
			return _t_or("ui.quests.state.lapsed", "Expired", "Quá hạn")
		"dropped":
			return _t_or("ui.quests.state.dropped", "Dropped", "Đã bỏ")
		"declined":
			return _t_or("ui.quests.state.declined", "Declined", "Từ chối")
		"withdrawn":
			return _t_or("ui.quests.state.withdrawn", "Withdrawn", "Đã rút")
	return st


func _offer_kind_label(k: String) -> String:
	match k:
		"person":
			return _t_or("ui.quests.kind.person", "Cultivator", "Nhân vật")
		"sect":
			return _t_or("ui.quests.kind.sect", "Sect", "Tông môn")
		"board":
			return _t("ui.quests.bang_uy_thac")
	return k


func _stage_kind_label(k: String) -> String:
	match k:
		"event":
			return _t_or("ui.quests.stage.event", "Event", "Sự kiện")
		"visit":
			return _t_or("ui.quests.stage.visit", "Visit", "Thăm gặp")
		"deliver":
			return _t_or("ui.quests.stage.deliver", "Turn In", "Giao nộp")
		"craft":
			return _t_or("ui.quests.stage.craft", "Craft", "Luyện chế")
		"mission":
			return _t_or("ui.quests.stage.mission", "Mission", "Nhiệm vụ")
		"reach":
			return _t_or("ui.quests.stage.reach", "Breakthrough", "Đột phá")
		"defeat":
			return _t_or("ui.quests.stage.defeat", "Defeat", "Đánh bại")
	return k.capitalize()


static func _format_source_fact(sf: Dictionary, stake_text: String) -> String:
	var sf_txt: String = str(sf.get("text", sf.get("summary", ""))).strip_edges()
	var sf_kind: String = str(sf.get("kind", "")).strip_edges()
	if sf_txt != "" and stake_text != "" and sf_txt != stake_text:
		return "%s — %s" % [sf_txt, stake_text]
	if sf_txt != "":
		return sf_txt
	if stake_text != "":
		return stake_text
	if sf_kind != "":
		return sf_kind.capitalize()
	return ""


func _format_world_outcome_spec(oc: Dictionary) -> String:
	var on_key: String = str(oc.get("on", "completed"))
	var on_lbl: String = (
		_t_or("ui.quests.outcome.on_completed", "On Completion", "Khi hoàn thành")
		if on_key == "completed"
		else (_t_or("ui.quests.outcome.on_failed", "On Failure", "Khi thất bại") if on_key == "failed" else on_key)
	)
	var role_key: String = str(oc.get("role", ""))
	var role_lbl: String = _outcome_role_label(role_key)
	var eff: String = str(oc.get("effect", ""))
	var amt: Variant = oc.get("amount", null)
	var sym_id: String = "achievement_earned"
	var eff_spec: String = ""
	match eff:
		"wealth":
			sym_id = "linh_thach"
			var n: int = int(amt) if amt != null else 0
			var w_lbl: String = _t_or("ui.quests.outcome.wealth", "Wealth", "Tài sản")
			if n > 0:
				eff_spec = "%s {good:+%s}" % [w_lbl, HudReadouts.stones_text(float(n))]
			elif n < 0:
				eff_spec = "%s {bad:-%s}" % [w_lbl, HudReadouts.stones_text(float(absi(n)))]
			else:
				eff_spec = _t_or("ui.quests.outcome.wealth_shift", "Wealth shift", "Biến động tài sản")
		"standing":
			sym_id = "renown"
			var ns: int = int(amt) if amt != null else 0
			var r_lbl: String = _t_or("ui.quests.outcome.renown", "Renown", "Danh vọng")
			if ns > 0:
				eff_spec = "{good:%s %+d}" % [r_lbl, ns]
			elif ns < 0:
				eff_spec = "{bad:%s %+d}" % [r_lbl, ns]
			else:
				eff_spec = _t_or("ui.quests.outcome.renown_shift", "Renown shift", "Biến động danh vọng")
		"injury":
			sym_id = "tp_can_cot"
			var inj: float = float(amt) if amt != null else 0.0
			var pct: int = roundi(inj * 100.0) if inj <= 1.0 and inj > 0.0 else roundi(inj)
			eff_spec = "{bad:%s}" % _t_or("ui.quests.outcome.injury", "Injury {p0}%", "Thương tích {p0}%", {"p0": pct})
		"rank":
			sym_id = "sect"
			eff_spec = "{gold:%s}" % _t_or("ui.quests.outcome.rank", "Sect rank shift", "Biến động chức vị")
		"death":
			sym_id = "badge_combat_jian"
			eff_spec = "{bad:%s}" % _t_or("ui.quests.outcome.death", "Death", "Tử vong")
		_:
			eff_spec = eff
	return "{sym:%s} %s · %s · %s" % [sym_id, on_lbl, role_lbl, eff_spec]


func _outcome_role_label(role: String) -> String:
	match role:
		"offerer":
			return _t_or("ui.quests.role.offerer", "Issuer", "Người giao")
		"adversary":
			return _t_or("ui.quests.role.adversary", "Adversary", "Đối thủ")
		"offerer_ties":
			return _t_or("ui.quests.role.offerer_ties", "Issuer's Ties", "Thân hữu người giao")
		"adversary_ties":
			return _t_or("ui.quests.role.adversary_ties", "Adversary's Ties", "Thân hữu đối thủ")
		"offerer_sect":
			return _t_or("ui.quests.role.offerer_sect", "Issuer's Sect", "Tông môn người giao")
		"adversary_sect":
			return _t_or("ui.quests.role.adversary_sect", "Adversary's Sect", "Tông môn đối thủ")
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
