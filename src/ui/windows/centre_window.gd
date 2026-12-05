class_name CentreWindow
extends PanelContainer
## Z7, the centre window (design/ux/hud.md, Layout Zones): the season summary, the Event Engine (#23) card
## (Rule 23, AC-EV-42), and post-duel cultivator Mercy decision (Rule 17, AC-EV-30). One window at a time;
## takes focus when it opens. Display only: choices and mercy decisions emit signals to the map screen.

## The player closed the summary.
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal closed
## The player picked event option [param index] (0-based).
signal option_chosen(index: int)
## The player chose Mercy after a cultivator duel: [param kill] == false spares, true kills.
signal mercy_chosen(kill: bool)

const MODAL_WIDTH := 720.0
const BODY_WIDTH := 660.0
const BODY_MIN_HEIGHT := 80.0
const BODY_MAX_HEIGHT_1080 := 420.0
const BODY_MAX_HEIGHT_720 := 320.0
const COMPACT_LAYOUT_H := 780.0
const CHROME_RESERVE_H := 250.0
const CHOICE_ROW_H := 42.0

## True while the window shows a blocking event or mercy card, false for a non-blocking summary.
var showing_event: bool = false
## True while the window shows the post-duel cultivator Mercy buttons.
var showing_mercy: bool = false

var _badges := HFlowContainer.new()
var _title := Label.new()
var _scroll := ScrollContainer.new()
var _content := VBoxContainer.new()
var _check_banner := PanelContainer.new()
var _check_label := Label.new()
var _body := RichTextLabel.new()
var _effects_box := VBoxContainer.new()
var _buttons := VBoxContainer.new()
var _choice_count: int = 1
var _last_mode: String = ""
var _last_summary_title: String = ""
var _last_summary_lines: Array = []
var _last_event: Dictionary = {}
var _last_odds: Array = []
var _last_mercy: Dictionary = {}


## Re-renders an open summary, blocking Event Card, or Mercy modal in place on [signal Loc.locale_changed]
## without dismissing the modal or resetting choices/odds (ADR-0010, AC-L10N-12).
func refresh_locale() -> void:
	if not visible:
		return
	var saved_scroll: int = _scroll.scroll_vertical
	match _last_mode:
		"event":
			if not _last_event.is_empty():
				show_event(_last_event, _last_odds)
				_scroll.scroll_vertical = saved_scroll
		"mercy":
			if not _last_mercy.is_empty():
				show_mercy_result(
					str(_last_mercy.get("title", "")),
					str(_last_mercy.get("check_line", "")),
					Array(_last_mercy.get("effect_lines", [])),
					str(_last_mercy.get("outcome_text", "")),
					Dictionary(_last_mercy.get("mercy_info", {}))
				)
				_scroll.scroll_vertical = saved_scroll
		"summary":
			show_summary(_last_summary_title, _last_summary_lines)
			_scroll.scroll_vertical = saved_scroll


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(MODAL_WIDTH, 0)
	var box := _UI.vbox(null, 8)
	add_child(box)
	_badges.name = "EventBadges"
	_badges.add_theme_constant_override(&"h_separation", 6)
	_badges.add_theme_constant_override(&"v_separation", 4)
	_badges.visible = false
	box.add_child(_badges)
	_title.name = "HeaderTitle"
	_title.theme_type_variation = &"HeadingLabel"
	_title.add_theme_color_override(&"font_color", Illustrated.INK)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_title)
	_UI.rule(box, Illustrated.BRASS_DIM, 1.0, "HeaderDivider")
	var well := _UI.panel(
		box, Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 10.0, 2), "BodyWell", true
	)
	_scroll.name = "BodyScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_UI.ctl(
		_scroll,
		{"min": Vector2(BODY_WIDTH, BODY_MIN_HEIGHT), "sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_BEGIN}
	)
	well.add_child(_scroll)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override(&"separation", 8)
	_scroll.add_child(_content)
	_check_banner.name = "CheckBanner"
	_UI.ctl(_check_banner, {"vis": false, "sb": Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 3)})
	_check_label.name = "CheckLine"
	_check_label.theme_type_variation = &"RowLabel"
	_check_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_check_banner.add_child(_check_label)
	_content.add_child(_check_banner)
	_body.name = "BodyText"
	_body.fit_content = true
	_body.scroll_active = false
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_color_override(&"default_color", Illustrated.INK)
	_content.add_child(_body)
	_effects_box.name = "EffectLines"
	_effects_box.visible = false
	_effects_box.add_theme_constant_override(&"separation", 4)
	_content.add_child(_effects_box)
	_UI.rule(box, Color(Illustrated.BRASS_DIM, 0.6), 1.0, "FooterDivider")
	_buttons.name = "ButtonsBox"
	_buttons.add_theme_constant_override(&"separation", 6)
	box.add_child(_buttons)


func _ready() -> void:
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)


## Shows the season summary [param lines] under [param title], with a primary CommitButton Continue control.
func show_summary(title: String, lines: Array) -> void:
	_last_mode = "summary"
	_last_summary_title = title
	_last_summary_lines = lines.duplicate(true)
	showing_event = false
	showing_mercy = false
	_choice_count = 1
	_clear_badges()
	_clear_effects()
	_check_banner.visible = false
	_title.text = title
	var l: Loc = _loc()
	_body.text = "\n".join(lines.map(func(line): return format_summary_line(str(line), l)))
	_scroll.scroll_vertical = 0
	_clear_buttons()
	var b := _UI.btn(
		_buttons, _t("ui.map.continue"), func(): _close(), "ContinueButton", &"CommitButton", Vector2(160, 36)
	)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	_open(b)


## Formats a summary line for the graphical UI, replacing CLI-only start-element hints (e.g. `'tree start <...>'`)
## with player-facing Rosewood guidance pointing to Đạo Đồ (D).
static func format_summary_line(raw: String, loc_override: Loc = null) -> String:
	if not raw.to_lower().contains("tree start"):
		return raw
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var guidance: String = l.t("ui.centre.before_opening_your_first_dao_mark_you_may_s") if l != null else raw
	var re := RegEx.new()
	re.compile("Before opening a Dao mark you may move it:\\s*'tree start\\s*<[^>]*>'\\.?")
	var formatted: String = re.sub(raw, guidance, true)
	if formatted.to_lower().contains("tree start"):
		var fallback := RegEx.new()
		fallback.compile("(?i)'?tree start(?:\\s*<[^>]*>)?'?")
		formatted = fallback.sub(formatted, l.t("ui.centre.ao_o_d") if l != null else "Dao Tu (D)", true)
	return formatted


## Shows the session's pending event as a rich Event Engine (#23) card (Rule 23, AC-EV-42):
## [param ev] is [method GameQuery.pending_event]; [param odds] gives per-option {ok, chance, text, reason}.
## When [param ev] represents a pending cultivator Mercy decision (empty choices + mercy_pending),
## delegates directly to [method show_mercy_result].
func show_event(ev: Dictionary, odds: Array) -> void:
	var choices: Array = Array(ev.get("choices", []))
	if bool(ev.get("mercy_pending", false)) and choices.is_empty():
		show_mercy_result(
			str(ev.get("title", _t("ui.map.inh_oat_sinh_tu"))),
			str(ev.get("check_line", "")),
			Array(ev.get("effect_lines", [])),
			str(ev.get("text", "")),
			ev
		)
		return
	_last_mode = "event"
	_last_event = ev.duplicate(true)
	_last_odds = odds.duplicate(true)
	showing_event = true
	showing_mercy = false
	_choice_count = maxi(1, choices.size())
	_clear_badges()
	_clear_effects()
	_check_banner.visible = false
	_populate_event_badges(ev)
	_title.text = str(ev.get("title", ""))
	_body.text = str(ev.get("text", ""))
	_scroll.scroll_vertical = 0
	_clear_buttons()
	var first: Button = null
	for i in choices.size():
		var ch: Dictionary = choices[i] if choices[i] is Dictionary else {}
		var o: Dictionary = odds[i] if i < odds.size() and odds[i] is Dictionary else {}
		var btn: Button = _build_choice_card(i, ch, o)
		if first == null and btn != null and not btn.disabled:
			first = btn
	_open(first)


## Shows the post-fight result view with check line, itemized effect lines, outcome text, and
## Mercy choice buttons ("Tha mạng" / "Kết liễu") when [param mercy_info] is pending (AC-EV-30).
func show_mercy_result(
	title: String, check_line: String, effect_lines: Array, outcome_text: String, mercy_info: Dictionary = {}
) -> void:
	_last_mode = "mercy"
	_last_mercy = {
		"title": title,
		"check_line": check_line,
		"effect_lines": effect_lines.duplicate(true),
		"outcome_text": outcome_text,
		"mercy_info": mercy_info.duplicate(true)
	}
	showing_event = true
	showing_mercy = true
	_choice_count = 2
	_clear_badges()
	_clear_effects()
	_add_badge(_t("ui.outliner.inh_oat_sinh_tu_mercy"), Illustrated.CINNABAR, Illustrated.BONE)
	var target_name: String = str(mercy_info.get("mercy_target_name", mercy_info.get("target_name", "")))
	if target_name != "":
		_add_badge(_t("ui.centre.oi_thu", {"p0": target_name}), Illustrated.PAPER_TILE, Illustrated.INK)
	_badges.visible = _badges.get_child_count() > 0
	_title.text = title if title != "" else _t("ui.map.inh_oat_sinh_tu")
	if check_line.strip_edges() != "":
		_check_label.text = check_line
		_check_banner.visible = true
	else:
		_check_banner.visible = false
	_body.text = outcome_text
	_scroll.scroll_vertical = 0
	if not effect_lines.is_empty():
		var inset_col: VBoxContainer = Illustrated.inset(_effects_box, _t("ui.centre.ket_qua_anh_huong"))
		for raw_line in effect_lines:
			var sline: String = str(raw_line).strip_edges()
			if sline == "":
				continue
			_UI.wlbl(inset_col, "• " + sline, 0, Illustrated.INK)
		_effects_box.visible = true
	_clear_buttons()
	var prompt_panel := _UI.panel(
		null, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.CINNABAR, 2, 10.0, 3), "MercyPrompt"
	)
	var pcol := _UI.vbox(prompt_panel, 8)
	_UI.wlbl(
		pcol,
		_t(
			"ui.centre.a_bai_tran_nguoi_chon_tha_mang_hay_ket_lieu",
			{"p0": target_name if target_name != "" else _t("ui.centre.oi_thu_2")}
		),
		0,
		Illustrated.CINNABAR,
		&"RowLabel"
	)
	var row := _UI.hbox(pcol, 12)
	var spare_btn := _UI.btn(
		row,
		_t("ui.centre.tha_mang_spare"),
		func(): mercy_chosen.emit(false),
		"MercySpare",
		&"",
		Vector2.ZERO,
		{
			"title": _t("ui.centre.tha_mang_spare"),
			"summary": _t("ui.centre.giu_lai_tinh_mang_oi_thu_ghi_dau_an_oan_spar")
		}
	)
	spare_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kill_btn := _UI.btn(
		row,
		_t("ui.centre.ket_lieu_kill"),
		func(): mercy_chosen.emit(true),
		"MercyKill",
		&"CommitButton",
		Vector2.ZERO,
		{
			"title": _t("ui.centre.ket_lieu_kill"),
			"summary": _t("ui.centre.oan_tuyet_sinh_co_cua_oi_thu_ghi_vao_su_ky_t")
		}
	)
	kill_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons.add_child(prompt_panel)
	_open(spare_btn)


## Clamps the scrollable body height so the modal stays comfortably inside [param layout_h] (e.g. 720p or 1080p),
## keeping the antique-brass vertical scrollbar active whenever the text exceeds the clamped viewport.
func fit_height(layout_h: float = 0.0) -> void:
	var vh: float = layout_h
	if vh <= 0.0:
		vh = get_viewport_rect().size.y if is_inside_tree() else 1080.0
	if vh <= 0.0:
		vh = 1080.0
	var buttons_h: float = float(_choice_count) * CHOICE_ROW_H
	var cap: float = BODY_MAX_HEIGHT_720 if vh <= COMPACT_LAYOUT_H else BODY_MAX_HEIGHT_1080
	var max_h: float = clampf(vh - CHROME_RESERVE_H - buttons_h, 110.0, cap)
	var content_h: float = float(_body.get_content_height())
	if content_h <= 0.0:
		content_h = _estimate_body_height(_body.text)
	if showing_mercy and not _effects_box.get_children().is_empty():
		content_h = maxf(content_h, 280.0)
	var target_h: float = clampf(content_h + 12.0, BODY_MIN_HEIGHT, max_h)
	_scroll.custom_minimum_size = Vector2(BODY_WIDTH, target_h)


## Hides the window.
func hide_window() -> void:
	visible = false


func _populate_event_badges(ev: Dictionary) -> void:
	var story_name: String = str(ev.get("story_name", ""))
	var story_stage: String = str(ev.get("story_stage", ""))
	if story_name != "":
		var st_txt: String = _t("ui.centre.chuoi_su_kien", {"p0": story_name})
		if story_stage != "":
			st_txt += " · " + story_stage
		_add_badge(st_txt, Illustrated.CINNABAR, Illustrated.BONE)
	var followup_of: String = str(ev.get("followup_of", ""))
	if followup_of != "":
		_add_badge(_t("ui.centre.tiep_noi", {"p0": followup_of}), Illustrated.PAPER_TILE, Illustrated.GILT)
	var ev_kind: String = str(ev.get("kind", ""))
	var origin_badge: String = str(ev.get("origin_badge", ""))
	if origin_badge != "":
		_add_badge(origin_badge, Illustrated.PAPER_TILE, Illustrated.INK)
	elif ev_kind == "hook" and str(ev.get("hook", "")) != "":
		_add_badge(_t("ui.centre.co_duyen", {"p0": str(ev.get("hook", ""))}), Illustrated.PAPER_TILE, Illustrated.INK)
	elif ev_kind == "followup_only" and followup_of == "":
		_add_badge(_t("ui.centre.hau_qua_tiep_noi"), Illustrated.PAPER_TILE, Illustrated.GILT)
	_badges.visible = _badges.get_child_count() > 0


func _add_badge(text: String, bg: Color, fg: Color) -> void:
	var p := _UI.panel(_badges, Illustrated.box(bg, Illustrated.BRASS, 1, 4.0, 3))
	_UI.lbl(p, text, 0, fg, false, &"RowLabel")


func _build_choice_card(index: int, ch: Dictionary, o: Dictionary) -> Button:
	var is_special: bool = bool(ch.get("special_branch", o.get("special_branch", false)))
	var is_locked: bool = bool(ch.get("locked", o.get("locked", false)))
	var affordable: bool = bool(ch.get("affordable", o.get("ok", true)))
	var disable_reason: String = str(ch.get("disable_reason", o.get("reason", "")))
	if is_locked or not bool(o.get("ok", true)):
		affordable = false
		if disable_reason == "":
			disable_reason = str(o.get("reason", ""))
	var lock_reason: String = ""
	var unlock_reason: String = ""
	if is_locked:
		lock_reason = _localized_choice_field(ch, o, "lock_reason", "reason", disable_reason)
	elif is_special:
		unlock_reason = _localized_choice_field(ch, o, "lock_reason", "unlock_reason", "")
	var card_bg: Color = Illustrated.PAPER_TILE if affordable else Color("#CFC3A8")
	var card_border: Color = Illustrated.BRASS if affordable else Illustrated.BRASS_DIM
	var card_bw: int = 1
	if is_special and affordable:
		card_bg = Color("#F5EBD0")
		card_border = Illustrated.GILT
		card_bw = 2
	elif is_special and is_locked:
		card_border = Illustrated.GILT
	var card := _UI.panel(
		null,
		Illustrated.box(card_bg, card_border, card_bw, 8.0, 3),
		"ChoiceCard_%d" % index
	)
	if not affordable:
		card.modulate = Color(1.0, 1.0, 1.0, 0.86 if is_locked else 0.84)
	var col := _UI.vbox(card, 4)
	var top := _UI.hbox(col, 8)
	var trait_badge: String = str(ch.get("trait_badge", ""))
	var trait_display: String = str(ch.get("trait_label", trait_badge))
	var label_txt: String = str(ch.get("label", ""))
	var btn_text: String = "%d) %s" % [index + 1, label_txt]
	if trait_display != "":
		btn_text = "%d) [%s] %s" % [index + 1, trait_display, label_txt]
	var b := _UI.btn(top, btn_text, Callable(), "Choice_%d" % index)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	if is_special and not is_locked:
		var badge_txt: String = _t("ui.centre.special_branch_badge")
		var badge_tip: String = (
			_t("ui.centre.special_branch_unlocked_reason", {"p0": unlock_reason})
			if unlock_reason != ""
			else badge_txt
		)
		top.add_child(_special_branch_pill(index, badge_txt, true, label_txt, badge_tip))

	# Check / Fight odds pill with Breakdown tooltip (ADR-0005: TooltipLayer.set_tip only).
	var check_bd: Dictionary = Dictionary(ch.get("check_breakdown", {}))
	var fight_odds: Dictionary = Dictionary(ch.get("fight_odds", {}))
	var situation: String = str(ch.get("situation", Dictionary(ch.get("check", {})).get("situation", "")))
	var tip_payload: Variant = str(o.get("text", ""))
	if not is_locked and (not fight_odds.is_empty() or str(Dictionary(ch.get("check", {})).get("type", "")) == "combat"):
		var f_chance: float = float(fight_odds.get("chance", o.get("chance", 0.5)))
		var sit_key: String = str(fight_odds.get("situation", situation))
		if sit_key == "":
			sit_key = "foreseen"
		var sit_label: String = _situation_label(sit_key)
		var pill_txt: String = "◆ %d%% · %s" % [roundi(f_chance * 100.0), sit_label]
		var enemy_name: String = str(fight_odds.get("enemy_name", ""))
		var f_lines: Array = []
		if enemy_name != "":
			f_lines.append(_t("ui.centre.oi_thu", {"p0": enemy_name}))
		if float(fight_odds.get("player_power", 0.0)) > 0.0 or float(fight_odds.get("enemy_power", 0.0)) > 0.0:
			f_lines.append(
				_t(
					"ui.centre.chien_luc_vs",
					{
						"p0": "%.0f" % (float(fight_odds.get("player_power", 0.0))),
						"p1": "%.0f" % (float(fight_odds.get("enemy_power", 0.0)))
					}
				)
			)
		f_lines.append(_t("ui.centre.tinh_huong", {"p0": sit_label}))
		tip_payload = {
			"title": _t("ui.centre.ti_le_giao_au"),
			"fact": "%d%% · %s" % [roundi(f_chance * 100.0), sit_label],
			"summary": str(o.get("text", _t("ui.centre.giao_au_quyet_inh_thanh_bai"))),
			"lines": f_lines
		}
		var pill := _odds_pill(
			pill_txt, Illustrated.CINNABAR if sit_key in ["ambush", "blind"] else Illustrated.GILT, tip_payload
		)
		pill.name = "OddsBadge_%d" % index
		top.add_child(pill)
	elif not is_locked and (not check_bd.is_empty() or float(o.get("chance", -1.0)) >= 0.0):
		var s_chance: float = float(check_bd.get("chance", o.get("chance", 0.0)))
		var cstat: String = str(check_bd.get("stat", Dictionary(ch.get("check", {})).get("stat", "")))
		var stat_lbl: String = _stat_label(cstat)
		var pill_txt: String = "%d%%" % roundi(s_chance * 100.0)
		if stat_lbl != "":
			pill_txt += " · " + stat_lbl
		var bd_lines: Array = Array(check_bd.get("lines", []))
		tip_payload = {
			"title": _t("ui.centre.kiem_tra", {"p0": stat_lbl if stat_lbl != "" else _t("ui.centre.chi_so")}),
			"fact": "%d%%" % roundi(s_chance * 100.0),
			"summary":
			str(o.get("text", _t("ui.centre.o_kho", {"p0": "%.0f" % (float(check_bd.get("difficulty", 50.0)))}))),
			"lines": bd_lines,
		}
		var pill := _odds_pill(pill_txt, Illustrated.GILT, tip_payload)
		pill.name = "OddsBadge_%d" % index
		top.add_child(pill)
		if not bd_lines.is_empty():
			_UI.wlbl(
				col,
				_t("ui.centre.chi_tiet_kiem_tra") + " · ".join(bd_lines.map(func(x): return str(x))),
				0,
				Color(Illustrated.INK, 0.78),
				&"RowLabel",
				"CheckBreakdown_%d" % index
			)

	if is_special and not is_locked and unlock_reason != "":
		_UI.wlbl(
			col,
			_t("ui.centre.special_branch_unlocked_reason", {"p0": unlock_reason}),
			0,
			Illustrated.GILT,
			&"RowLabel",
			"SpecialBranchUnlock_%d" % index
		)

	# Always costs line (AC-EV-42).
	var always_costs: Array = Array(ch.get("always_costs", ch.get("always", [])))
	var cost_txt: String = _format_always_costs(always_costs)
	if cost_txt != "":
		_UI.wlbl(
			col,
			_t("ui.centre.chi_phi_chac_chan", {"p0": cost_txt}),
			0,
			Illustrated.GILT,
			&"RowLabel",
			"AlwaysCost_%d" % index
		)

	# Outcome summary / Hidden / Deadly hidden warning (AC-EV-42).
	var is_hidden: bool = bool(ch.get("hidden", false))
	var is_deadly: bool = bool(ch.get("deadly", false))
	var out_summary: String = str(ch.get("outcome_summary", "")).strip_edges()
	if is_hidden:
		var hl := _UI.wlbl(
			null, "", 0, null, &"RowLabel", "DeadlyWarn_%d" % index if is_deadly else "HiddenOutcome_%d" % index
		)
		if is_deadly:
			hl.text = _t("ui.centre.co_the_tu_vong")
			hl.add_theme_color_override("font_color", Illustrated.CINNABAR)
		else:
			hl.text = _t("ui.centre.ket_qua_an")
			hl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.72))
		col.add_child(hl)
	elif out_summary != "":
		_UI.wlbl(col, out_summary, 0, Color(Illustrated.INK, 0.88), &"RowLabel", "OutcomeSummary_%d" % index)

	# Disabled locked special-branch or unaffordable state + explicit reason (AC-EV-42).
	if is_locked:
		b.disabled = true
		var why_lock: String = lock_reason if lock_reason != "" else _t("ui.centre.khong_u_ieu_kien")
		var formatted_why: String = (
			_t("ui.centre.special_branch_locked_reason", {"p0": why_lock})
			if is_special
			else _t("ui.centre.khong_the_chon", {"p0": why_lock})
		)
		TooltipLayer.set_tip(b, {"title": label_txt, "summary": formatted_why})
		top.add_child(
			_special_branch_pill(index, _t("ui.centre.special_branch_locked_badge"), false, label_txt, formatted_why)
		)
		_UI.wlbl(
			col,
			formatted_why,
			0,
			Illustrated.CINNABAR,
			&"RowLabel",
			"DisableReason_%d" % index
		)
	elif not affordable:
		b.disabled = true
		var why: String = disable_reason if disable_reason != "" else _t("ui.centre.khong_u_ieu_kien")
		TooltipLayer.set_tip(b, {"title": label_txt, "summary": why})
		top.add_child(_make_odds_badge(index, false, -1, label_txt, "", why, _loc()))
		_UI.wlbl(
			col,
			_t("ui.centre.khong_the_chon", {"p0": why}),
			0,
			Illustrated.CINNABAR,
			&"RowLabel",
			"DisableReason_%d" % index
		)
	else:
		if is_special and unlock_reason != "" and (tip_payload is String and str(tip_payload).strip_edges() == ""):
			tip_payload = {
				"title": label_txt,
				"summary": _t("ui.centre.special_branch_unlocked_reason", {"p0": unlock_reason}),
			}
		TooltipLayer.set_tip(b, tip_payload)
		b.pressed.connect(func(): option_chosen.emit(index))
	_buttons.add_child(card)
	return b


func _localized_choice_field(
	ch: Dictionary, o: Dictionary, ch_prefix: String, o_prefix: String, fallback: String = ""
) -> String:
	var l: Loc = _loc()
	var lang: String = "en"
	if l != null:
		var code: String = l.active_locale().strip_edges().to_lower()
		lang = code.get_slice("_", 0)
		if lang == "":
			lang = "en"
	var o_key: String = "%s_%s" % [o_prefix, lang]
	var ch_key: String = "%s_%s" % [ch_prefix, lang]
	var val: String = str(o.get(o_key, "")).strip_edges()
	if val == "":
		val = str(ch.get(ch_key, "")).strip_edges()
	if val == "":
		val = str(o.get("%s_en" % o_prefix, ch.get("%s_en" % ch_prefix, ""))).strip_edges()
	if val == "":
		val = str(o.get("%s_vi" % o_prefix, ch.get("%s_vi" % ch_prefix, ""))).strip_edges()
	if val == "":
		val = fallback.strip_edges()
	return val


func _special_branch_pill(
	index: int, text: String, unlocked: bool, choice_label: String, tip_summary: String
) -> PanelContainer:
	var pill := _UI.panel(null, null, "SpecialBranchBadge_%d" % index)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	var lbl := _UI.lbl(null, text, 13, null, false, &"RowLabel", "SpecialBranchLabel")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if unlocked:
		sb.bg_color = Color("#3A2814")
		sb.border_color = Illustrated.GILT
		lbl.add_theme_color_override(&"font_color", Color("#F4D78B"))
	else:
		sb.bg_color = RosewoodTheme.DISABLED_PAPER_BG
		sb.border_color = Illustrated.GILT
		lbl.add_theme_color_override(&"font_color", RosewoodTheme.DISABLED_PAPER_INK)
	pill.add_theme_stylebox_override(&"panel", sb)
	pill.add_child(lbl)
	if tip_summary != "":
		TooltipLayer.set_tip(pill, {"title": choice_label, "summary": tip_summary})
	return pill


func _odds_pill(text: String, fg: Color, tip: Variant) -> PanelContainer:
	var p := _UI.panel(null, Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 1, 5.0, 3))
	_UI.ctl(p, {"fm": Control.FOCUS_NONE, "mf": Control.MOUSE_FILTER_STOP})
	_UI.lbl(p, text, 0, fg, false, &"RowLabel", "OddsLabel")
	TooltipLayer.set_tip(p, tip)
	return p


static func _situation_label(sit: String) -> String:
	match sit:
		"foreseen":
			return "Chủ động (foreseen)"
		"ambush":
			return "Phục kích (ambush)"
		"blind":
			return "Bất ngờ (blind)"
	return sit


static func _stat_label(stat_id: String) -> String:
	match stat_id:
		"ngo_tinh":
			return "Ngộ tính"
		"can_cot":
			return "Căn cốt"
		"than_hon":
			return "Thần hồn"
		"than_thuc":
			return "Thần thức"
		"khi_van":
			return "Khí vận"
		"dao_tam":
			return "Đạo tâm"
		"mi_luc":
			return "Mị lực"
		"attack":
			return "Công kích"
		"defense":
			return "Phòng ngự"
	return stat_id


static func _format_always_costs(always_costs: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for raw in always_costs:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw as Dictionary
		var t: String = str(d.get("type", ""))
		match t:
			"linh_thach":
				parts.append("%+d linh thạch" % int(d.get("amount", 0)))
			"khi_huyet_loss_pct":
				parts.append("-%d%% khí huyết" % int(roundf(absf(float(d.get("amount", 0.0))))))
			"tam_ma":
				parts.append("%+d tâm ma" % int(d.get("amount", 0)))
			"dan_doc":
				parts.append("%+d đan độc" % int(d.get("amount", 0)))
			"relationship":
				parts.append("hảo cảm %+d" % int(d.get("amount", 0)))
			"tu_vi":
				parts.append("%+.0f tu vi" % float(d.get("amount", 0.0)))
			_:
				if t != "":
					var amt: Variant = d.get("amount", "")
					parts.append("%s %s" % [t, str(amt)] if str(amt) != "" else t)
	return ", ".join(parts)


func _close() -> void:
	visible = false
	closed.emit()


func _open(focus_target: Control) -> void:
	visible = true
	fit_height()
	fit_height.call_deferred()
	_trap_focus()
	if focus_target != null:
		_focus_now.bind(focus_target).call_deferred()


func _trap_focus() -> void:
	_UI.trap_focus(self)


func _focus_now(c: Control) -> void:
	_UI.focus_now(c)


func _on_viewport_resized() -> void:
	if visible:
		fit_height()


func _clear_buttons() -> void:
	_UI.clear(_buttons)


func _clear_badges() -> void:
	_UI.clear(_badges)
	_badges.visible = false


func _clear_effects() -> void:
	_UI.clear(_effects_box)
	_effects_box.visible = false


static func _estimate_body_height(txt: String) -> float:
	if txt == "":
		return BODY_MIN_HEIGHT
	var total_lines: int = 0
	for raw in txt.split("\n"):
		total_lines += maxi(1, int(ceil(float(maxi(1, raw.length())) / 56.0)))
	return float(total_lines) * 23.0 + 12.0


static func _make_odds_badge(
	index: int, ok: bool, pct: int, choice_label: String, note: String, reason: String, loc_override: Loc = null
) -> PanelContainer:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var pill := _UI.panel(null, null, "OddsBadge_%d" % index)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	var lbl := _UI.lbl(null, "", 13, null, false, &"RowLabel", "OddsLabel")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not ok:
		sb.bg_color = RosewoodTheme.DISABLED_PAPER_BG
		sb.border_color = Illustrated.SEPIA
		lbl.text = l.t("ui.centre.unavailable") if l != null else "Unavailable"
		lbl.add_theme_color_override(&"font_color", RosewoodTheme.DISABLED_PAPER_INK)
		if reason != "":
			TooltipLayer.set_tip(pill, {"title": choice_label, "summary": reason})
	else:
		sb.bg_color = Color("#2A1A12")
		lbl.text = "%d%%" % pct
		lbl.custom_minimum_size = Vector2(44, 0)
		if pct >= 70:
			sb.border_color = Color("#6CA876")
			lbl.add_theme_color_override(&"font_color", Color("#CFECC8"))
		elif pct >= 40:
			sb.border_color = Illustrated.BRASS
			lbl.add_theme_color_override(&"font_color", Color("#F0D99E"))
		else:
			sb.border_color = Color("#B83B35")
			lbl.add_theme_color_override(&"font_color", Color("#F5C4BC"))
		TooltipLayer.set_tip(pill, {"title": choice_label, "fact": "%d%%" % pct, "summary": note})
	pill.add_theme_stylebox_override(&"panel", sb)
	pill.add_child(lbl)
	return pill
