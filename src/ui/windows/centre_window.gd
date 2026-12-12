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
const BODY_MIN_HEIGHT := 56.0
const TALL_VIEWPORT_H := 900.0
const BODY_MIN_LINES_WIDE := 5
const BODY_PAD_Y := 14.0
const BODY_DEFAULT_LINE_H := 23.0
const BODY_MAX_HEIGHT_1080 := 420.0
const BODY_MAX_HEIGHT_720 := 320.0
const COMPACT_LAYOUT_H := 780.0
const CHROME_RESERVE_H := 250.0
const CHOICE_ROW_H := 42.0
const SCENE_BANNER_HEIGHT := 120.0
const SCENE_BANNER_HEIGHT_COMPACT := 96.0
## The choice stack scrolls inside its own container once it is taller than this share of the viewport.
const BUTTONS_MAX_VIEWPORT_FRACTION := 0.45
const BUTTONS_MAX_VIEWPORT_FRACTION_WIDE := 0.52
const _EXTERNAL_BAR_NAMES := ["EventTalismanBar", "EventPrepOverrideBar"]

## True while the window shows a blocking event or mercy card, false for a non-blocking summary.
var showing_event: bool = false
## True while the window shows the post-duel cultivator Mercy buttons.
var showing_mercy: bool = false
## Reduced-motion flag propagated from PlayerSettings (bypasses entrance fade when true).
var reduced_motion: bool = false
## Optional gate checked before handling modal hotkeys (returns true when an overlaying modal owns input).
var modal_open_check: Callable = Callable()

var _header_banner := PanelContainer.new()
var _header_emblem_frame := PanelContainer.new()
var _header_emblem := TextureRect.new()
var _header_portrait_host := HBoxContainer.new()
var _badges := HFlowContainer.new()
var _title := Label.new()
var _scene_banner := PanelContainer.new()
var _scene_box := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _content := VBoxContainer.new()
var _check_banner := PanelContainer.new()
var _check_icon := TextureRect.new()
var _check_label := Label.new()
var _body: RichTextLabel = null
var _effects_box := VBoxContainer.new()
var _buttons := VBoxContainer.new()
var _buttons_scroll := ScrollContainer.new()
var _choice_count: int = 1
var _last_mode: String = ""
var _last_summary_title: String = ""
var _last_summary_lines: Array = []
var _last_event: Dictionary = {}
var _last_odds: Array = []
var _last_mercy: Dictionary = {}
var _fit_queued: bool = false
var _fit_pass: int = 0
var _open_serial: int = 0
var _preserve_scroll_serial: int = -1


## Re-renders an open summary, blocking Event Card, or Mercy modal in place on [signal Loc.locale_changed]
## without dismissing the modal or resetting choices/odds (ADR-0010, AC-L10N-12).
func refresh_locale() -> void:
	if not visible:
		return
	var saved_scroll: int = _scroll.scroll_vertical
	var saved_btn_scroll: int = _buttons_scroll.scroll_vertical
	match _last_mode:
		"event":
			if not _last_event.is_empty():
				show_event(_last_event, _last_odds)
				_preserve_scroll_serial = _open_serial
				_scroll.scroll_vertical = saved_scroll
				_buttons_scroll.scroll_vertical = saved_btn_scroll
				_restore_scroll_deferred.bind(_open_serial, saved_scroll, saved_btn_scroll).call_deferred()
		"mercy":
			if not _last_mercy.is_empty():
				show_mercy_result(
					str(_last_mercy.get("title", "")),
					str(_last_mercy.get("check_line", "")),
					Array(_last_mercy.get("effect_lines", [])),
					str(_last_mercy.get("outcome_text", "")),
					Dictionary(_last_mercy.get("mercy_info", {}))
				)
				_preserve_scroll_serial = _open_serial
				_scroll.scroll_vertical = saved_scroll
				_buttons_scroll.scroll_vertical = saved_btn_scroll
				_restore_scroll_deferred.bind(_open_serial, saved_scroll, saved_btn_scroll).call_deferred()
		"summary":
			show_summary(_last_summary_title, _last_summary_lines)
			_preserve_scroll_serial = _open_serial
			_scroll.scroll_vertical = saved_scroll
			_buttons_scroll.scroll_vertical = saved_btn_scroll
			_restore_scroll_deferred.bind(_open_serial, saved_scroll, saved_btn_scroll).call_deferred()


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(MODAL_WIDTH, 0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := _UI.vbox(null, 8)
	add_child(box)

	# Carved dark-rosewood & antique-brass Event Header Banner with subtle 4-corner framing.
	_header_banner.name = "EventHeaderBanner"
	_header_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var banner_sb: StyleBoxFlat = _UI.sb(
		Color("#24150E"), Illustrated.BRASS, 1, 3, 12.0, 8.0, 2, Color(0.05, 0.03, 0.02, 0.35)
	)
	banner_sb.border_width_bottom = 2
	_header_banner.add_theme_stylebox_override(&"panel", banner_sb)
	box.add_child(_header_banner)
	_attach_corner_flourishes(_header_banner, 14.0, 0.55)

	var hrow := _UI.hbox(_header_banner, 10, "EventHeaderRow", true)
	hrow.alignment = BoxContainer.ALIGNMENT_BEGIN
	_header_emblem_frame.name = "HeaderEmblemFrame"
	_header_emblem_frame.add_theme_stylebox_override(
		&"panel", _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 1, 3, 3.0, 3.0)
	)
	_header_emblem_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_emblem_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_emblem.name = "HeaderEmblem"
	_header_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_emblem.custom_minimum_size = Vector2(30, 30)
	_header_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_emblem_frame.add_child(_header_emblem)
	hrow.add_child(_header_emblem_frame)

	_header_portrait_host.name = "HeaderPortraitHost"
	_header_portrait_host.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_portrait_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_portrait_host.visible = false
	hrow.add_child(_header_portrait_host)

	var hcol := _UI.vbox(hrow, 5, "HeaderTitleCol", true)
	hcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title.name = "HeaderTitle"
	_title.theme_type_variation = &"HeadingLabel"
	_title.add_theme_color_override(&"font_color", Illustrated.BONE)
	_title.add_theme_color_override(&"font_outline_color", Color("#140B06"))
	_title.add_theme_constant_override(&"outline_size", 2)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hcol.add_child(_title)

	_badges.name = "EventBadges"
	_badges.add_theme_constant_override(&"h_separation", 6)
	_badges.add_theme_constant_override(&"v_separation", 4)
	_badges.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_badges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badges.visible = false
	hcol.add_child(_badges)

	_UI.rule(box, Illustrated.BRASS_DIM, 1.0, "HeaderDivider")

	# Optional 120px scene illustration banner or carved brass-and-rosewood crest strip (zero PlaceholderArt).
	_scene_banner.name = "EventSceneBanner"
	_scene_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scene_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene_banner.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	_scene_banner.visible = false
	_scene_box.name = "EventSceneContent"
	_scene_box.add_theme_constant_override(&"separation", 0)
	_scene_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scene_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene_banner.add_child(_scene_box)
	box.add_child(_scene_banner)

	var well := _UI.panel(
		box, Illustrated.recess(Illustrated.PAPER, Color(Illustrated.BRASS_DIM, 0.85), 1, 10.0, 3), "BodyWell", true
	)
	_scroll.name = "BodyScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_UI.ctl(
		_scroll,
		{"min": Vector2(BODY_WIDTH, BODY_MIN_HEIGHT), "sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_BEGIN}
	)
	_UI.style_scrollbar(_scroll.get_v_scroll_bar())
	well.add_child(_scroll)
	_UI.add_scroll_fade(_scroll, Illustrated.PAPER)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override(&"separation", 8)
	_scroll.add_child(_content)
	_check_banner.name = "CheckBanner"
	_UI.ctl(_check_banner, {"vis": false, "sb": Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 3)})
	var check_row := _UI.hbox(_check_banner, 6, "CheckRow", true)
	check_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_check_icon.name = "CheckIcon"
	_check_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_check_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_check_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_check_icon.custom_minimum_size = Vector2(18, 18)
	_check_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_check_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check_row.add_child(_check_icon)
	_check_label.name = "CheckLine"
	_check_label.theme_type_variation = &"RowLabel"
	_check_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_check_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_check_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check_row.add_child(_check_label)
	_content.add_child(_check_banner)

	_body = _UI.rtxt(_content, "", 15, Illustrated.INK, true, "BodyText", true)
	_body.theme_type_variation = &"PaperRichText"
	_effects_box.name = "EffectLines"
	_effects_box.visible = false
	_effects_box.add_theme_constant_override(&"separation", 4)
	_content.add_child(_effects_box)
	_UI.filigree_rule(box, 10.0, "FooterDivider")
	_buttons.name = "ButtonsBox"
	_buttons.add_theme_constant_override(&"separation", 6)
	_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons_scroll.name = "ButtonsScroll"
	_buttons_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_buttons_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_buttons_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buttons_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_buttons_scroll.follow_focus = true
	_UI.style_scrollbar(_buttons_scroll.get_v_scroll_bar())
	_buttons_scroll.add_child(_buttons)
	box.add_child(_buttons_scroll)


func _ready() -> void:
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)


func _exit_tree() -> void:
	_UI.stop_entrance_fade(self)
	NonCombatVfxFx.cleanup_vfx_in(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		_UI.stop_entrance_fade(self)
		NonCombatVfxFx.cleanup_vfx_in(self)


func _input(event: InputEvent) -> void:
	if not visible or (is_inside_tree() and not is_visible_in_tree()):
		return
	if modal_open_check.is_valid() and bool(modal_open_check.call()):
		return
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	if not ke.pressed or ke.echo or ke.ctrl_pressed or ke.alt_pressed or ke.meta_pressed:
		return
	var vp: Viewport = get_viewport()
	if vp != null:
		if InputGuards.is_text_input_active(vp):
			return
		var fo: Control = vp.gui_get_focus_owner()
		if fo is LineEdit or fo is TextEdit:
			return
	var key: Key = ke.keycode if ke.keycode != KEY_NONE else ke.physical_keycode
	if showing_event and not showing_mercy and _last_mode == "event":
		var idx: int = -1
		if key >= KEY_1 and key <= KEY_9:
			idx = int(key - KEY_1)
		elif key >= KEY_KP_1 and key <= KEY_KP_9:
			idx = int(key - KEY_KP_1)
		if idx >= 0:
			var choice_btn: Button = _buttons.find_child("Choice_%d" % idx, true, false) as Button
			if choice_btn != null and choice_btn.visible:
				if not choice_btn.disabled:
					choice_btn.pressed.emit()
				if vp != null:
					vp.set_input_as_handled()
			return
	elif showing_event and showing_mercy and _last_mode == "mercy":
		# FP-34: 1 = Spare, 2 = Execute on post-duel Mercy decision modal.
		var mercy_btn_name: String = ""
		if key in [KEY_1, KEY_KP_1]:
			mercy_btn_name = "MercySpare"
		elif key in [KEY_2, KEY_KP_2]:
			mercy_btn_name = "MercyKill"
		if mercy_btn_name != "":
			var mercy_btn: Button = _buttons.find_child(mercy_btn_name, true, false) as Button
			if mercy_btn != null and mercy_btn.visible:
				if not mercy_btn.disabled:
					mercy_btn.pressed.emit()
				if vp != null:
					vp.set_input_as_handled()
			return
	elif not showing_event and not showing_mercy and _last_mode == "summary":
		if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			var cont_btn: Button = _buttons.find_child("ContinueButton", true, false) as Button
			if cont_btn != null and cont_btn.visible and not cont_btn.disabled:
				cont_btn.pressed.emit()
				if vp != null:
					vp.set_input_as_handled()
			return


## Shows the season summary [param lines] under [param title], with a primary CommitButton Continue control.
func show_summary(title: String, lines: Array) -> void:
	_open_serial += 1
	_preserve_scroll_serial = -1
	_last_mode = "summary"
	_last_summary_title = title
	_last_summary_lines = lines.duplicate(true)
	showing_event = false
	showing_mercy = false
	_choice_count = 1
	_clear_external_bars()
	_clear_badges()
	_clear_effects()
	_check_banner.visible = false
	_set_header_emblem("sym_chronicle")
	_set_header_portrait({})
	_set_scene_banner({}, "sym_chronicle", false)
	_title.text = title
	var l: Loc = _loc()
	var formatted_lines: PackedStringArray = PackedStringArray()
	for line in lines:
		formatted_lines.append(UiSymbols.escape_bbcode(format_summary_line(str(line), l)))
	_body.text = "\n".join(formatted_lines)
	_scroll.scroll_vertical = 0
	_buttons_scroll.scroll_vertical = 0
	_clear_buttons()
	var b := _UI.btn(
		_buttons, _t("ui.map.continue"), func(): _close(), "ContinueButton", &"CommitButton", Vector2(160, 36)
	)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	_open(b)


## Formats a summary line for the graphical UI, replacing CLI-only start-element hints (e.g. `'tree start <...>'`)
## with player-facing Rosewood guidance pointing to Đạo Đồ (D).
static func format_summary_line(raw: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var out: String = raw
	if out.begins_with("  [tin đồn] ") or out.begins_with("[tin đồn] "):
		var pfx: String = l.t("ui.summary.rumour_prefix") if l != null else "[Rumour]"
		if out.begins_with("  [tin đồn] "):
			out = "  %s %s" % [pfx, out.substr("  [tin đồn] ".length())]
		else:
			out = "%s %s" % [pfx, out.substr("[tin đồn] ".length())]
	if not out.to_lower().contains("tree start"):
		return out
	var guidance: String = l.t("ui.centre.before_opening_your_first_dao_mark_you_may_s") if l != null else out
	var re := RegEx.new()
	re.compile("Before opening a Dao mark you may move it:\\s*'tree start\\s*<[^>]*>'\\.?")
	var formatted: String = re.sub(out, guidance, true)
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
	_open_serial += 1
	_preserve_scroll_serial = -1
	_last_mode = "event"
	_last_event = ev.duplicate(true)
	_last_odds = odds.duplicate(true)
	showing_event = true
	showing_mercy = false
	_choice_count = maxi(1, choices.size())
	_clear_badges()
	_clear_effects()
	_check_banner.visible = false
	var emblem_id: String = _event_emblem_id(ev, odds)
	_set_header_emblem(emblem_id)
	_set_header_portrait(ev)
	_set_scene_banner(ev, emblem_id, true)
	_populate_event_badges(ev)
	_title.text = str(ev.get("title", ""))
	_body.text = UiSymbols.escape_bbcode(str(ev.get("text", "")))
	_scroll.scroll_vertical = 0
	_buttons_scroll.scroll_vertical = 0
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
	_open_serial += 1
	_preserve_scroll_serial = -1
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
	_clear_external_bars()
	_clear_badges()
	_clear_effects()
	_set_header_emblem("sym_karma")
	_set_header_portrait(mercy_info)
	_set_scene_banner(mercy_info, "sym_karma", true)
	_add_badge(_t("ui.outliner.inh_oat_sinh_tu_mercy"), Illustrated.CINNABAR, Illustrated.BONE, "sym_karma")
	var target_name: String = str(mercy_info.get("mercy_target_name", mercy_info.get("target_name", "")))
	if target_name != "":
		_add_badge(
			_t("ui.centre.oi_thu", {"p0": target_name}),
			Color("#362315"),
			Color("#F0D99E"),
			"status_combat"
		)
	_badges.visible = _badges.get_child_count() > 0
	_title.text = title if title != "" else _t("ui.map.inh_oat_sinh_tu")
	var clean_check: String = _strip_marker_prefix(check_line.strip_edges())
	if clean_check != "":
		var chk_tex: Texture2D = UiSymbols.tex("status_combat")
		_check_icon.texture = chk_tex
		_check_icon.visible = chk_tex != null
		_check_label.text = clean_check
		_check_banner.visible = true
	else:
		_check_banner.visible = false
	_body.text = UiSymbols.escape_bbcode(outcome_text)
	_scroll.scroll_vertical = 0
	_buttons_scroll.scroll_vertical = 0
	if not effect_lines.is_empty():
		var inset_col: VBoxContainer = Illustrated.inset(_effects_box, _t("ui.centre.ket_qua_anh_huong"), true, "sym_reward")
		for raw_line in effect_lines:
			var sline: String = str(raw_line).strip_edges()
			if sline == "":
				continue
			_UI.rtxt(inset_col, _decorate_mercy_effect_line(sline, 14), 14, Illustrated.INK, true)
		_effects_box.visible = true
	_clear_buttons()
	var prompt_panel := _UI.panel(
		null, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.CINNABAR, 2, 10.0, 3), "MercyPrompt"
	)
	var pcol := _UI.vbox(prompt_panel, 8)
	var prompt_row := _UI.hbox(pcol, 6, "MercyPromptRow", true)
	var karma_tex: Texture2D = UiSymbols.tex("sym_karma")
	if karma_tex != null:
		var kic := _UI.tex_rect(prompt_row, karma_tex, Vector2(18, 18))
		kic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		kic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		prompt_row,
		_t(
			"ui.centre.a_bai_tran_nguoi_chon_tha_mang_hay_ket_lieu",
			{"p0": target_name if target_name != "" else _t("ui.centre.oi_thu_2")}
		),
		0,
		Illustrated.CINNABAR,
		&"RowLabel",
		"",
		true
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
	var spare_ic: Texture2D = UiSymbols.tex("sym_karma")
	if spare_ic != null:
		spare_btn.icon = spare_ic
		spare_btn.add_theme_constant_override(&"icon_max_width", 18)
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
	var mc: Dictionary = Dictionary(mercy_info.get("mercy_consequences", {}))
	var chips_row := _UI.hbox(pcol, 12, "MercyConsequencesRow")
	var spare_chip := _UI.icon_pill(
		chips_row,
		"sym_karma",
		_t("ui.centre.mercy_spare_chip"),
		Color("#1E3B2B"),
		Illustrated.BRASS_DIM,
		Color("#CFE6D3"),
		11,
		13
	)
	spare_chip.name = "MercySpareChip"
	spare_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t_sect_nm: String = str(mc.get("target_sect_name", ""))
	var t_ties_n: int = int(mc.get("target_close_ties", 0))
	var kill_chip_txt: String = (
		_t("ui.centre.mercy_kill_chip_sect", {"p0": t_sect_nm})
		if t_sect_nm != ""
		else (
			_t("ui.centre.mercy_kill_chip_kin", {"p0": t_ties_n})
			if t_ties_n > 0
			else _t("ui.centre.mercy_kill_chip_lone")
		)
	)
	var kill_chip := _UI.icon_pill(
		chips_row,
		"status_warn",
		kill_chip_txt,
		Color("#3E1A16"),
		Illustrated.CINNABAR,
		Color("#F7D4B6"),
		11,
		13
	)
	kill_chip.name = "MercyKillChip"
	kill_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kill_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kill_ic: Texture2D = UiSymbols.tex("status_combat")
	if kill_ic != null:
		kill_btn.icon = kill_ic
		kill_btn.add_theme_constant_override(&"icon_max_width", 18)
	_buttons.add_child(prompt_panel)
	_open(spare_btn)


## Clamps the scrollable body height so the modal stays comfortably inside [param layout_h] (e.g. 720p or 1080p),
## keeping the antique-brass vertical scrollbar active whenever the text exceeds the clamped viewport.
func fit_height(layout_h: float = 0.0) -> void:
	_polish_guidance_pills()
	var vh: float = layout_h
	if vh <= 0.0:
		vh = get_viewport_rect().size.y if is_inside_tree() else 1080.0
	if vh <= 0.0:
		vh = 1080.0
	var safe_vh: float = maxf(320.0, vh - 24.0)
	var scene_frame: Control = _scene_box.get_node_or_null("EventSceneFrame") as Control
	if scene_frame != null:
		var want_bh: float = SCENE_BANNER_HEIGHT_COMPACT if vh <= COMPACT_LAYOUT_H else SCENE_BANNER_HEIGHT
		scene_frame.custom_minimum_size = Vector2(0.0, want_bh)
		var art_rect: Control = scene_frame.get_node_or_null("Art") as Control
		if art_rect != null:
			art_rect.custom_minimum_size = Vector2(0.0, maxf(0.0, want_bh - 4.0))
	# Bars attached by the map screen (talisman toggles, prep override) sit outside the scroll:
	# measure them first (with the outer VBoxContainer separation of 8px) so ButtonsScroll respects the remaining budget.
	var bars_h: float = 0.0
	for bar_name in _EXTERNAL_BAR_NAMES:
		var bar: Control = find_child(bar_name, true, false) as Control
		if bar != null and bar.visible:
			bars_h += bar.get_combined_minimum_size().y + 8.0
	var scene_h: float = (_scene_banner.get_combined_minimum_size().y + 8.0) if _scene_banner.visible else 0.0
	var header_h: float = maxf(54.0, _header_banner.get_combined_minimum_size().y) + 8.0
	var chrome_budget: float = maxf(190.0, header_h + scene_h + 76.0)
	var body_laid_out: bool = _body.size.x >= BODY_WIDTH * 0.7
	var body_content_h: float = float(_body.get_content_height()) if body_laid_out else 0.0
	var parsed: String = _body.get_parsed_text()
	var est_h: float = _estimate_body_height(parsed if parsed != "" else _body.text)
	var prose_h: float = body_content_h if body_content_h > 0.0 else est_h
	var extra_h: float = 0.0
	if _check_banner.visible:
		extra_h += _check_banner.get_combined_minimum_size().y + 8.0
	if _effects_box.visible:
		extra_h += maxf(_effects_box.get_combined_minimum_size().y, 160.0 if showing_mercy else 0.0) + 8.0
	var content_h: float = prose_h + extra_h
	if body_laid_out and _content.size.x >= BODY_WIDTH * 0.7:
		content_h = maxf(content_h, _content.get_combined_minimum_size().y)
	var line_h: float = _body_line_height()
	# FP-38: reserve at least 5 full lines for BodyScroll on >= 900p viewports when prose has that many lines,
	# while keeping short 1-3 line summaries snug with zero empty parchment void.
	var wide_floor_h: float = (
		maxf(BODY_MIN_HEIGHT, float(BODY_MIN_LINES_WIDE) * line_h + BODY_PAD_Y)
		if vh >= TALL_VIEWPORT_H
		else BODY_MIN_HEIGHT
	)
	var body_floor_h: float = clampf(content_h + BODY_PAD_Y, BODY_MIN_HEIGHT, wide_floor_h)
	# Rich special-branch cards are far taller than one row: measure the real stack once laid out, and bound it so
	# short events wrap snugly without blank bottom voids while long stacks scroll cleanly inside ButtonsScroll.
	var btns_laid_out: bool = _buttons.size.x >= BODY_WIDTH * 0.7
	var measured_h: float = (
		_buttons.get_combined_minimum_size().y
		if btns_laid_out
		else float(_choice_count) * (CHOICE_ROW_H + 10.0)
	)
	var buttons_full_h: float = maxf(float(_choice_count) * CHOICE_ROW_H, measured_h + 4.0)
	var btn_frac: float = (
		BUTTONS_MAX_VIEWPORT_FRACTION if vh <= COMPACT_LAYOUT_H else BUTTONS_MAX_VIEWPORT_FRACTION_WIDE
	)
	var scroll_cap: float = minf(
		vh * btn_frac,
		maxf(140.0, safe_vh - chrome_budget - body_floor_h - bars_h)
	)
	var buttons_h: float = minf(buttons_full_h, scroll_cap)
	_buttons_scroll.custom_minimum_size = Vector2(BODY_WIDTH, buttons_h)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var cap: float = BODY_MAX_HEIGHT_720 if vh <= COMPACT_LAYOUT_H else BODY_MAX_HEIGHT_1080
	var max_h: float = clampf(safe_vh - chrome_budget - buttons_h - bars_h, BODY_MIN_HEIGHT, cap)
	var target_h: float = clampf(content_h + 24.0, BODY_MIN_HEIGHT, max_h)
	if content_h + BODY_PAD_Y > target_h:
		target_h = _snap_body_scroll_height(target_h, max_h, extra_h, line_h, vh)
	_scroll.custom_minimum_size = Vector2(BODY_WIDTH, target_h)
	# Overflow safety guard: trim BodyScroll only down to body_floor_h first so >= 5 prose lines survive at >= 900p,
	# then ButtonsScroll down to 110px, then BodyScroll to BODY_MIN_HEIGHT only on very cramped viewports.
	var total_h: float = get_combined_minimum_size().y
	if total_h > safe_vh:
		var excess: float = total_h - safe_vh
		var body_trim: float = minf(excess, maxf(0.0, target_h - body_floor_h))
		if body_trim > 0.0:
			target_h -= body_trim
			if content_h + BODY_PAD_Y > target_h:
				target_h = _snap_body_scroll_height(target_h, target_h, extra_h, line_h, vh)
			_scroll.custom_minimum_size = Vector2(BODY_WIDTH, target_h)
			excess -= body_trim
		if excess > 0.0:
			var btn_trim: float = minf(excess, maxf(0.0, buttons_h - 110.0))
			if btn_trim > 0.0:
				buttons_h -= btn_trim
				_buttons_scroll.custom_minimum_size = Vector2(BODY_WIDTH, buttons_h)
				excess -= btn_trim
		if excess > 0.0:
			var deep_trim: float = minf(excess, maxf(0.0, target_h - BODY_MIN_HEIGHT))
			if deep_trim > 0.0:
				target_h -= deep_trim
				if content_h + BODY_PAD_Y > target_h:
					target_h = _snap_body_scroll_height(target_h, target_h, extra_h, line_h, vh)
				_scroll.custom_minimum_size = Vector2(BODY_WIDTH, target_h)
	# Clamp modal height snugly to minf(needed_h, safe_vh) so short events never leave a tall empty parchment void.
	custom_minimum_size = Vector2(MODAL_WIDTH, 0.0)
	reset_size()
	var parent_c: Container = get_parent() as Container
	if parent_c != null:
		parent_c.queue_sort()
	_UI.sync_scroll_fade(_scroll)
	_UI.sync_scroll_fade.call_deferred(_scroll)


func _body_line_height() -> float:
	if _body == null:
		return BODY_DEFAULT_LINE_H
	var font: Font = _body.get_theme_font(&"normal_font")
	var fsize: int = _body.get_theme_font_size(&"normal_font_size")
	if fsize <= 0:
		fsize = 15
	var line_sep: float = float(maxi(0, _body.get_theme_constant(&"line_separation")))
	var h: float = (font.get_height(fsize) + line_sep) if font != null else 0.0
	return h if h >= 18.0 else BODY_DEFAULT_LINE_H


static func _snap_body_scroll_height(
	target_h: float, max_h: float, extra_h: float, line_h: float, vh: float
) -> float:
	var safe_lh: float = maxf(18.0, line_h)
	var avail_prose: float = maxf(safe_lh, target_h - extra_h - BODY_PAD_Y)
	var whole_lines: int = maxi(1, int(floor(avail_prose / safe_lh)))
	if vh >= TALL_VIEWPORT_H and extra_h <= 0.0:
		var max_lines: int = maxi(1, int(floor(maxf(safe_lh, max_h - BODY_PAD_Y) / safe_lh)))
		whole_lines = maxi(whole_lines, mini(BODY_MIN_LINES_WIDE, max_lines))
	return clampf(float(whole_lines) * safe_lh + extra_h + BODY_PAD_Y, BODY_MIN_HEIGHT, maxf(BODY_MIN_HEIGHT, max_h))


## Schedules a single deferred [method fit_height] pass for the current frame, coalescing duplicate calls.
func queue_fit_height() -> void:
	if _fit_queued:
		return
	_fit_queued = true
	_flush_fit_height.call_deferred()


func _flush_fit_height() -> void:
	_fit_queued = false
	if visible:
		fit_height()
		if _preserve_scroll_serial != _open_serial:
			_scroll.scroll_vertical = 0
			_buttons_scroll.scroll_vertical = 0
		if _fit_pass < 2 and (_body.size.x < BODY_WIDTH * 0.7 or _buttons.size.x < BODY_WIDTH * 0.7):
			_fit_pass += 1
			queue_fit_height()


## Rebuilds the modal Tab focus ring over all visible, enabled controls (including attached external bars).
func refresh_focus_trap() -> void:
	_polish_guidance_pills()
	_trap_focus()


## Removes external bars attached to the modal's outer container (e.g. EventTalismanBar, EventPrepOverrideBar).
func clear_external_bars() -> void:
	_clear_external_bars()


## Hides the window and clears any attached external bars.
func hide_window() -> void:
	_UI.stop_entrance_fade(self)
	NonCombatVfxFx.cleanup_vfx_in(self)
	_clear_external_bars()
	visible = false


func _populate_event_badges(ev: Dictionary) -> void:
	var story_name: String = str(ev.get("story_name", ""))
	var chain_name: String = str(ev.get("chain", ""))
	var story_stage: String = str(ev.get("story_stage", ""))
	if story_name != "":
		var st_txt: String = _t("ui.centre.chuoi_su_kien", {"p0": story_name})
		if story_stage != "":
			st_txt += " · " + story_stage
		_add_badge(st_txt, Illustrated.CINNABAR, Illustrated.BONE, "sym_chronicle")
	elif chain_name != "":
		var ch_txt: String = _t("ui.centre.chuoi_su_kien", {"p0": chain_name})
		if story_stage != "":
			ch_txt += " · " + story_stage
		_add_badge(ch_txt, Illustrated.CINNABAR, Illustrated.BONE, "sym_chronicle")
	var followup_of: String = str(ev.get("followup_of", ""))
	if followup_of != "":
		_add_badge(
			_t("ui.centre.tiep_noi", {"p0": followup_of}),
			Color("#362315"),
			Color("#F0D99E"),
			"sym_chronicle"
		)
	var ev_kind: String = str(ev.get("kind", ""))
	var origin_badge: String = str(ev.get("origin_badge", ""))
	if origin_badge != "":
		_add_badge(origin_badge, Color("#362315"), Illustrated.BONE, "sym_event")
	elif ev_kind == "hook" and str(ev.get("hook", "")) != "":
		_add_badge(
			_t("ui.centre.co_duyen", {"p0": str(ev.get("hook", ""))}),
			Color("#362315"),
			Illustrated.BONE,
			"sym_event"
		)
	elif ev_kind == "followup_only" and followup_of == "":
		_add_badge(_t("ui.centre.hau_qua_tiep_noi"), Color("#362315"), Color("#F0D99E"), "sym_chronicle")
	_badges.visible = _badges.get_child_count() > 0


func _add_badge(text: String, bg: Color, fg: Color, sym_id: String = "") -> void:
	var p: PanelContainer = _UI.icon_pill(_badges, sym_id, text, bg, Illustrated.BRASS, fg, 13, 15)
	p.focus_mode = Control.FOCUS_NONE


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
		unlock_reason = _localized_choice_field(ch, o, "unlock_reason", "unlock_reason", "")
		if unlock_reason == "":
			# Explicit lock_hint_* strings (and pre-unlock_reason saves) only carry the "Requires ..." form.
			unlock_reason = _localized_choice_field(ch, o, "lock_reason", "unlock_reason", "")
	var card_bg: Color = Illustrated.PAPER if affordable else Color("#CFC3A8")
	var card_border: Color = Illustrated.BRASS if affordable else Illustrated.SEPIA
	var card_bw: int = 1
	if is_special and affordable:
		card_bg = Color("#F5EBD0")
		card_border = Illustrated.BRASS
		card_bw = 2
	elif is_special:
		card_border = Illustrated.GILT
	var card_sb: StyleBoxFlat = _UI.sb(card_bg, card_border, card_bw, 3, 7.0, 6.0)
	if affordable and card_bw == 1:
		card_sb.border_width_bottom = 2
	var card := _UI.panel(null, card_sb, "ChoiceCard_%d" % index)
	if not affordable:
		card.modulate = Color(1.0, 1.0, 1.0, 0.86 if is_locked else 0.84)
	var col := _UI.vbox(card, 4)
	var top := _UI.hbox(col, 5)
	var trait_badge: String = str(ch.get("trait_badge", ""))
	var trait_display: String = str(ch.get("trait_label", trait_badge)).strip_edges()
	var raw_label: String = str(ch.get("label", ""))
	var parsed_trait: Dictionary = _extract_bracket_trait(raw_label)
	if trait_display == "" and str(parsed_trait.get("trait", "")) != "":
		trait_display = str(parsed_trait.get("trait", ""))
		raw_label = str(parsed_trait.get("label", raw_label))
	elif str(parsed_trait.get("trait", "")) != "":
		raw_label = str(parsed_trait.get("label", raw_label))
	var label_txt: String = _sanitize_chronicle_ids(raw_label, _loc())
	var btn_text: String = "%d) %s" % [index + 1, label_txt]
	var b := _UI.btn(top, btn_text, Callable(), "Choice_%d" % index)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if trait_display != "":
		var trait_pill: PanelContainer = _UI.icon_pill(
			top,
			"status_star",
			trait_display,
			Color("#3A2614"),
			Illustrated.BRASS,
			Color("#F2D89B"),
			11,
			13,
			"TraitBadge_%d" % index
		)
		trait_pill.focus_mode = Control.FOCUS_NONE
		trait_pill.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(trait_pill, {"title": trait_display, "summary": label_txt})
		var trait_meta := _UI.lbl(col, "[%s]" % trait_display, 0, null, false, &"", "TraitMeta_%d" % index)
		trait_meta.visible = false
		trait_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if is_special and not is_locked:
		var badge_txt: String = _t("ui.centre.special_branch_badge")
		var badge_tip: String = (
			_unlocked_by_text(unlock_reason) if unlock_reason != "" else badge_txt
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
		var sit_label: String = _situation_label(sit_key, _loc())
		var pill_txt: String = "%d%% · %s" % [roundi(f_chance * 100.0), sit_label]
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
		var is_ambush: bool = sit_key in ["ambush", "blind"]
		var f_cols: Dictionary = _odds_colors(f_chance, is_ambush)
		var pill := _odds_pill(
			pill_txt,
			f_cols.fg as Color,
			tip_payload,
			"status_combat",
			f_cols.bg as Color,
			f_cols.border as Color
		)
		pill.name = "OddsBadge_%d" % index
		top.add_child(pill)
	elif not is_locked and (not check_bd.is_empty() or float(o.get("chance", -1.0)) >= 0.0):
		var s_chance: float = float(check_bd.get("chance", o.get("chance", 0.0)))
		var cstat: String = str(check_bd.get("stat", Dictionary(ch.get("check", {})).get("stat", "")))
		var stat_lbl: String = _stat_label(cstat, _loc())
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
		var stat_sym: String = _stat_symbol_id(cstat)
		var s_cols: Dictionary = _odds_colors(s_chance, false)
		var pill := _odds_pill(
			pill_txt, s_cols.fg as Color, tip_payload, stat_sym, s_cols.bg as Color, s_cols.border as Color
		)
		pill.name = "OddsBadge_%d" % index
		top.add_child(pill)
		if not bd_lines.is_empty():
			var bd_joined: String = _t("ui.centre.chi_tiet_kiem_tra") + " · ".join(
				bd_lines.map(func(x): return str(x))
			)
			var bd_bb: String = _prefixed_bb(stat_sym, bd_joined, 12)
			_UI.rtxt(col, bd_bb, 12, Color(Illustrated.INK, 0.80), true, "CheckBreakdown_%d" % index)

	if is_special and not is_locked and affordable and unlock_reason != "":
		var unlock_bb: String = _prefixed_bb("status_star", _unlocked_by_text(unlock_reason), 13)
		_UI.rtxt(col, unlock_bb, 13, Illustrated.GILT, true, "SpecialBranchUnlock_%d" % index)

	# Always costs line (AC-EV-42) with Paradox inline symbols & WCAG polarity.
	var always_costs: Array = Array(ch.get("always_costs", ch.get("always", [])))
	var cost_txt: String = _format_always_costs(always_costs, _loc())
	if cost_txt != "" and not is_locked:
		var cost_line: String = _t("ui.centre.chi_phi_chac_chan", {"p0": cost_txt})
		_UI.rtxt(
			col,
			_decorate_event_line(cost_line, 13, "sym_cost"),
			13,
			Illustrated.GILT,
			true,
			"AlwaysCost_%d" % index
		)

	# Outcome summary / Hidden / Deadly hidden warning (AC-EV-42).
	# Hidden/Deadly pills right-align in `top` beside the choice button (same scanning column as Choices #1/#2).
	var is_hidden: bool = bool(ch.get("hidden", false))
	var is_deadly: bool = bool(ch.get("deadly", false))
	var out_summary: String = str(ch.get("outcome_summary", "")).strip_edges()
	if is_locked:
		pass
	elif is_hidden:
		if is_deadly:
			var raw_deadly: String = _t("ui.centre.co_the_tu_vong")
			var clean_deadly: String = raw_deadly.replace("[!] ", "").replace("[!]", "").strip_edges()
			var warn_chip: PanelContainer = _UI.icon_pill(
				top,
				"status_warn",
				clean_deadly,
				Color("#F2D9D2"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				12,
				14,
				"DeadlyWarn_%d" % index
			)
			warn_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			warn_chip.focus_mode = Control.FOCUS_NONE
		else:
			var hid_chip: PanelContainer = _UI.icon_pill(
				top,
				"sym_odds",
				_t("ui.centre.ket_qua_an"),
				Color("#E6DAC0"),
				Illustrated.BRASS_DIM,
				Color(Illustrated.INK, 0.84),
				12,
				14,
				"HiddenOutcome_%d" % index
			)
			hid_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hid_chip.focus_mode = Control.FOCUS_NONE
	elif out_summary != "":
		var clean_summary: String = _sanitize_chronicle_ids(out_summary, _loc())
		_UI.rtxt(
			col,
			_decorate_event_line(clean_summary, 13, ""),
			13,
			Color(Illustrated.INK, 0.88),
			true,
			"OutcomeSummary_%d" % index
		)

	# Disabled locked special-branch or unaffordable state + explicit reason (AC-EV-42).
	if is_locked:
		b.disabled = true
		b.focus_mode = Control.FOCUS_NONE
		var why_lock: String = lock_reason if lock_reason != "" else _t("ui.centre.khong_u_ieu_kien")
		var formatted_why: String = (
			_requires_text(why_lock) if is_special else _cannot_choose_line(why_lock)
		)
		TooltipLayer.set_tip(b, {"title": label_txt, "summary": formatted_why})
		top.add_child(
			_special_branch_pill(index, _t("ui.centre.special_branch_locked_badge"), false, label_txt, formatted_why)
		)
		_UI.rtxt(
			col,
			_prefixed_bb("status_lock", formatted_why, 13),
			13,
			Illustrated.CINNABAR,
			true,
			"DisableReason_%d" % index
		)
	elif not affordable:
		b.disabled = true
		b.focus_mode = Control.FOCUS_NONE
		var why: String = disable_reason if disable_reason != "" else _t("ui.centre.khong_u_ieu_kien")
		TooltipLayer.set_tip(b, {"title": label_txt, "summary": why})
		top.add_child(_make_odds_badge(index, false, -1, label_txt, "", why, _loc()))
		var unavail_line: String = _cannot_choose_line(why)
		_UI.rtxt(
			col,
			_prefixed_bb("status_lock", unavail_line, 13),
			13,
			Illustrated.CINNABAR,
			true,
			"DisableReason_%d" % index
		)
	else:
		if is_special and unlock_reason != "" and (tip_payload is String and str(tip_payload).strip_edges() == ""):
			tip_payload = {
				"title": label_txt,
				"summary": _unlocked_by_text(unlock_reason),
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
		lang = code.replace("-", "_").get_slice("_", 0)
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


## Matches a leading "Requires"/"Cần" clause, with an optional ": " (e.g. "Requires Way: ").
static var _req_prefix_re: RegEx = null


static func _requirement_regex() -> RegEx:
	if _req_prefix_re == null:
		_req_prefix_re = RegEx.new()
		# Bounded label (<= 20 chars before the colon) so a later colon in the phrase is never eaten.
		_req_prefix_re.compile("^(?:Requires|Cần)\\s*[^:]{0,20}:\\s*|^(?:Requires|Cần)\\s+")
	return _req_prefix_re


## Locked-card text: "Requires: ..." / "Cần: ...". Hints that already start with the clause are kept as-is.
func _requires_text(raw: String) -> String:
	var t: String = raw.strip_edges()
	if t.begins_with("Requires") or t.begins_with("Cần"):
		return t
	return _t("ui.centre.requires_line", {"p0": t})


## Unlocked-card text: "Unlocked by: ..." / "Mở khóa nhờ: ..." with any leading "Requires"/"Cần" clause removed.
func _unlocked_by_text(raw: String) -> String:
	var t: String = raw.strip_edges()
	var m: RegExMatch = _requirement_regex().search(t)
	if m != null and m.get_end() < t.length():
		t = t.substr(m.get_end())
	return _t("ui.centre.special_branch_unlocked_reason", {"p0": t})


func _special_branch_pill(
	index: int, text: String, unlocked: bool, choice_label: String, tip_summary: String
) -> PanelContainer:
	var pill := _UI.panel(null, null, "SpecialBranchBadge_%d" % index)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	var row := _UI.hbox(pill, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sym_tex: Texture2D = UiSymbols.tex("status_star" if unlocked else "status_lock")
	if sym_tex != null:
		var ic := _UI.tex_rect(row, sym_tex, Vector2(14, 14))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(row, text, 13, null, false, &"RowLabel", "SpecialBranchLabel")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if unlocked:
		sb.bg_color = Color("#3A2814")
		sb.border_color = Illustrated.BRASS
		lbl.add_theme_color_override(&"font_color", Color("#F4D78B"))
	else:
		sb.bg_color = RosewoodTheme.DISABLED_PAPER_BG
		sb.border_color = Illustrated.GILT
		lbl.add_theme_color_override(&"font_color", RosewoodTheme.DISABLED_PAPER_INK)
	pill.add_theme_stylebox_override(&"panel", sb)
	if tip_summary != "":
		TooltipLayer.set_tip(pill, {"title": choice_label, "summary": tip_summary})
	return pill


static func _odds_colors(chance: float, force_danger: bool = false) -> Dictionary:
	var pct: int = roundi(chance * 100.0)
	if force_danger or pct < 40:
		return {"bg": Color("#F2D9D2"), "border": Illustrated.CINNABAR, "fg": Illustrated.CINNABAR}
	if pct >= 70:
		return {"bg": Color("#DCEAD8"), "border": Color("#2E6F4E"), "fg": Color("#1B4D33")}
	return {"bg": Color("#F1E4C5"), "border": Color("#A97B2E"), "fg": Color("#6B4510")}


func _odds_pill(
	text: String,
	fg: Color,
	tip: Variant,
	sym_id: String = "sym_odds",
	bg: Color = Illustrated.PAPER,
	border: Color = Illustrated.BRASS
) -> PanelContainer:
	var p := _UI.panel(null, _UI.sb(bg, border, 1, 3, 6.0, 3.0))
	_UI.ctl(p, {"fm": Control.FOCUS_NONE, "mf": Control.MOUSE_FILTER_STOP, "sfv": Control.SIZE_SHRINK_CENTER})
	var row := _UI.hbox(p, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sym_tex: Texture2D = UiSymbols.tex(sym_id) if sym_id != "" else null
	if sym_tex != null:
		var ic := _UI.tex_rect(row, sym_tex, Vector2(14, 14))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(row, text, 12, fg, false, &"RowLabel", "OddsLabel")
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TooltipLayer.set_tip(p, tip)
	return p


static func _situation_label(sit: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	match sit:
		"foreseen":
			return l.t("ui.centre.sit.foreseen") if l != null else "Foreseen"
		"ambush":
			return l.t("ui.centre.sit.ambush") if l != null else "Ambush"
		"blind":
			return l.t("ui.centre.sit.blind") if l != null else "Caught Off Guard"
	return sit


static func _stat_label(stat_id: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var key: String = ""
	match stat_id:
		"ngo_tinh":
			key = "ui.centre.stat.ngo_tinh"
		"can_cot":
			key = "ui.centre.stat.can_cot"
		"than_hon":
			key = "ui.centre.stat.than_hon"
		"than_thuc":
			key = "ui.centre.stat.than_thuc"
		"khi_van":
			key = "ui.centre.stat.khi_van"
		"dao_tam":
			key = "ui.centre.stat.dao_tam"
		"mi_luc":
			key = "ui.centre.stat.mi_luc"
		"attack":
			key = "ui.centre.stat.attack"
		"defense":
			key = "ui.centre.stat.defense"
	if key != "" and l != null:
		return l.t(key)
	return stat_id


static func _format_always_costs(always_costs: Array, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var parts: PackedStringArray = PackedStringArray()
	for raw in always_costs:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw as Dictionary
		var t: String = str(d.get("type", ""))
		match t:
			"story_stage", "story_end", "set_flag", "clear_flag", "var_add", "var_set", \
			"start_story", "followup", "set_world_flag", "clear_world_flag", "world_flag", \
			"world_var", "queue_event", "chronicle", "add_tag", "remove_tag":
				continue
			"linh_thach":
				var amt_lt: int = int(d.get("amount", 0))
				var s_lt: String = "%+d" % amt_lt
				parts.append(l.t("ui.centre.cost.linh_thach", {"p0": s_lt}) if l != null else "%s Spirit Stones" % s_lt)
			"khi_huyet_loss_pct":
				var pct: int = int(roundf(absf(float(d.get("amount", 0.0)))))
				parts.append(l.t("ui.centre.cost.khi_huyet_loss_pct", {"p0": pct}) if l != null else "-%d%% Vitality" % pct)
			"tam_ma":
				var amt_tm: int = int(d.get("amount", 0))
				var s_tm: String = "%+d" % amt_tm
				parts.append(l.t("ui.centre.cost.tam_ma", {"p0": s_tm}) if l != null else "%s Heart Demon" % s_tm)
			"dan_doc":
				var amt_dd: int = int(d.get("amount", 0))
				var s_dd: String = "%+d" % amt_dd
				parts.append(l.t("ui.centre.cost.dan_doc", {"p0": s_dd}) if l != null else "%s Pill Toxicity" % s_dd)
			"relationship":
				var amt_rel: int = int(d.get("amount", 0))
				var s_rel: String = "%+d" % amt_rel
				parts.append(l.t("ui.centre.cost.relationship", {"p0": s_rel}) if l != null else "Attitude %s" % s_rel)
			"tu_vi":
				var amt_tv: float = float(d.get("amount", 0.0))
				var s_tv: String = "%+.0f" % amt_tv
				parts.append(l.t("ui.centre.cost.tu_vi", {"p0": s_tv}) if l != null else "%s Cultivation" % s_tv)
			"sect_standing":
				var amt_ss: int = int(d.get("amount", 0))
				var s_ss: String = "%+d" % amt_ss
				parts.append(l.t("ui.centre.cost.sect_standing", {"p0": s_ss}) if l != null else "Sect Standing %s" % s_ss)
			_:
				if t != "":
					var amt: Variant = d.get("amount", "")
					parts.append("%s %s" % [t, str(amt)] if str(amt) != "" else t)
	return ", ".join(parts)


func _close() -> void:
	_UI.stop_entrance_fade(self)
	NonCombatVfxFx.cleanup_vfx_in(self)
	_clear_external_bars()
	visible = false
	closed.emit()


func _open(focus_target: Control) -> void:
	var was_visible: bool = visible
	visible = true
	_fit_pass = 0
	fit_height()
	if not was_visible:
		_UI.play_entrance_fade(self, _UI.is_reduced_motion(reduced_motion), _UI.ENTRANCE_FADE_DEFAULT_SEC, Vector2(0.0, 8.0))
	else:
		_UI.stop_entrance_fade(self)
	if _preserve_scroll_serial != _open_serial:
		_scroll.scroll_vertical = 0
		_buttons_scroll.scroll_vertical = 0
	# Re-measure after containers lay out wrapped text (deferred); the deferred flush also pins scroll_vertical = 0
	# on fresh opens so Choice 1 is never clipped at the top of ButtonsScroll.
	queue_fit_height()
	_trap_focus()
	if focus_target != null:
		_focus_now.bind(focus_target, _open_serial).call_deferred()


func _restore_scroll_deferred(expected_serial: int, body_y: int, btn_y: int) -> void:
	if visible and _open_serial == expected_serial:
		_scroll.scroll_vertical = body_y
		_buttons_scroll.scroll_vertical = btn_y


func _trap_focus() -> void:
	_UI.trap_focus(self)


func _focus_now(c: Control, expected_serial: int = -1) -> void:
	if expected_serial >= 0 and expected_serial != _open_serial:
		return
	var prev_follow: bool = _buttons_scroll.follow_focus
	_buttons_scroll.follow_focus = false
	_UI.focus_now(c)
	if _preserve_scroll_serial != _open_serial:
		_scroll.scroll_vertical = 0
		_buttons_scroll.scroll_vertical = 0
	_buttons_scroll.follow_focus = prev_follow


func _on_viewport_resized() -> void:
	if visible:
		fit_height()


func _clear_external_bars() -> void:
	for bar_name in _EXTERNAL_BAR_NAMES:
		var bar: Node = find_child(bar_name, true, false)
		if bar != null:
			if bar.get_parent() != null:
				bar.get_parent().remove_child(bar)
			bar.queue_free()


func _clear_buttons() -> void:
	_UI.clear(_buttons)


func _clear_badges() -> void:
	_UI.clear(_badges)
	_badges.visible = false


func _clear_effects() -> void:
	_UI.clear(_effects_box)
	_effects_box.visible = false


func _set_header_emblem(sym_id: String) -> void:
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		t = UiSymbols.tex("sym_event")
	_header_emblem.texture = t
	_header_emblem_frame.visible = t != null


func _set_header_portrait(info: Dictionary) -> void:
	_UI.clear(_header_portrait_host)
	var ptex: Texture2D = _resolve_portrait_texture(info)
	if ptex == null:
		_header_portrait_host.visible = false
		return
	var med: Control = Illustrated.medallion(ptex, 56.0, false, _loc())
	med.name = "HeaderPortraitMedallion"
	med.focus_mode = Control.FOCUS_NONE
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_portrait_host.add_child(med)
	_header_portrait_host.visible = true


func _set_scene_banner(info: Dictionary, emblem_id: String, show_crest_fallback: bool) -> void:
	_UI.clear(_scene_box)
	var scene_tex: Texture2D = _resolve_scene_texture(info)
	if scene_tex == null and show_crest_fallback:
		var banner_path: String = _resolve_event_banner_path(info)
		if banner_path != "" and ResourceLoader.exists(banner_path):
			scene_tex = Illustrated.tex(banner_path)
			if scene_tex == null:
				scene_tex = load(banner_path) as Texture2D
	if scene_tex != null:
		var vh_now: float = get_viewport_rect().size.y if is_inside_tree() else 1080.0
		var banner_h: float = (
			SCENE_BANNER_HEIGHT_COMPACT if (vh_now > 0.0 and vh_now <= COMPACT_LAYOUT_H) else SCENE_BANNER_HEIGHT
		)
		var framed: PanelContainer = Illustrated.framed(
			scene_tex, Vector2(0.0, banner_h), "", false, _loc(), true, true
		)
		framed.name = "EventSceneFrame"
		framed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		framed.focus_mode = Control.FOCUS_NONE
		framed.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_scene_box.add_child(framed)
		_scene_banner.visible = true
		return
	if not show_crest_fallback:
		_scene_banner.visible = false
		return
	var strip_sb: StyleBoxFlat = _UI.sb(Color("#24150E"), Illustrated.BRASS_DIM, 1, 3, 10.0, 3.0)
	var strip := _UI.panel(_scene_box, strip_sb, "EventCrestStrip", true)
	strip.focus_mode = Control.FOCUS_NONE
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var srow := _UI.hbox(strip, 8, "EventCrestRow", true)
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.filigree_rule(srow, 10.0, "CrestFiligreeLeft")
	var crest_tex: Texture2D = UiSymbols.tex(emblem_id)
	if crest_tex == null:
		crest_tex = UiSymbols.tex("sym_event")
	if crest_tex != null:
		var sock := _UI.panel(srow, _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 1, 3, 2.0, 2.0), "CrestEmblemSocket")
		sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := _UI.tex_rect(sock, crest_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "CrestEmblem")
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.filigree_rule(srow, 10.0, "CrestFiligreeRight")
	_scene_banner.visible = true


static func _attach_corner_flourishes(target: PanelContainer, px: float = 14.0, alpha: float = 0.55) -> void:
	var c_tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
	if c_tex == null:
		return
	var corners := Control.new()
	corners.name = "HeaderCornerFlourishes"
	corners.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corners.focus_mode = Control.FOCUS_NONE
	for spec in [
		["CornerTL", 0.0, 0.0, 0.0, 0.0, -8.0, -5.0, px - 8.0, px - 5.0, false, false],
		["CornerTR", 1.0, 0.0, 1.0, 0.0, 8.0 - px, -5.0, 8.0, px - 5.0, true, false],
		["CornerBL", 0.0, 1.0, 0.0, 1.0, -8.0, 5.0 - px, px - 8.0, 5.0, false, true],
		["CornerBR", 1.0, 1.0, 1.0, 1.0, 8.0 - px, 5.0 - px, 8.0, 5.0, true, true],
	]:
		var tr := TextureRect.new()
		tr.name = str(spec[0])
		tr.texture = c_tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.anchor_left = float(spec[1])
		tr.anchor_top = float(spec[2])
		tr.anchor_right = float(spec[3])
		tr.anchor_bottom = float(spec[4])
		tr.offset_left = float(spec[5])
		tr.offset_top = float(spec[6])
		tr.offset_right = float(spec[7])
		tr.offset_bottom = float(spec[8])
		tr.flip_h = bool(spec[9])
		tr.flip_v = bool(spec[10])
		tr.modulate = Color(1.0, 1.0, 1.0, alpha)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.focus_mode = Control.FOCUS_NONE
		corners.add_child(tr)
	target.add_child(corners)


static func _event_emblem_id(ev: Dictionary, odds: Array) -> String:
	var choices: Array = Array(ev.get("choices", []))
	for i in choices.size():
		if choices[i] is Dictionary:
			var ch: Dictionary = choices[i] as Dictionary
			if not Dictionary(ch.get("fight_odds", {})).is_empty():
				return "status_combat"
			if str(Dictionary(ch.get("check", {})).get("type", "")) == "combat":
				return "status_combat"
		if i < odds.size() and odds[i] is Dictionary:
			var od: Dictionary = odds[i] as Dictionary
			if bool(od.get("has_fight", false)) or not Dictionary(od.get("fight_odds", {})).is_empty():
				return "status_combat"
	if (
		str(ev.get("story_name", "")) != ""
		or str(ev.get("chain", "")) != ""
		or str(ev.get("followup_of", "")) != ""
		or str(ev.get("kind", "")) == "story"
	):
		return "sym_chronicle"
	return "sym_event"


static func _resolve_portrait_texture(info: Dictionary) -> Texture2D:
	if info.is_empty():
		return null
	for tex_key in ["portrait_tex", "target_portrait_tex", "npc_portrait_tex"]:
		var tv: Variant = info.get(tex_key, null)
		if tv is Texture2D:
			return tv as Texture2D
	for dict_key in ["portrait", "target_portrait", "npc_portrait", "mercy_target_portrait"]:
		var dv: Variant = info.get(dict_key, null)
		if dv is Dictionary and not (dv as Dictionary).is_empty():
			var resolved: Texture2D = PortraitPicker.texture_for(dv as Dictionary)
			if resolved != null:
				return resolved
	for path_key in ["portrait_path", "target_portrait_path"]:
		var pv: String = str(info.get(path_key, "")).strip_edges()
		if pv != "":
			var loaded: Texture2D = Illustrated.tex(pv)
			if loaded != null:
				return loaded
	return null


static func _resolve_event_banner_path(ev: Dictionary) -> String:
	var direct_banner: String = str(ev.get("banner", "")).strip_edges()
	if direct_banner.begins_with("res://") and ResourceLoader.exists(direct_banner):
		return direct_banner
	var parts: PackedStringArray = PackedStringArray([
		direct_banner,
		str(ev.get("category", "")),
		str(ev.get("tag", "")),
		str(ev.get("story_stage", "")),
		str(ev.get("title", "")),
		str(ev.get("text", "")),
	])
	for raw_t in Array(ev.get("tags", [])):
		parts.append(str(raw_t))
	var blob: String = TextNorm.fold(" ".join(parts))
	const CATEGORY_RULES := [
		["ambush", ["ambush", "phuc kich", "mai phuc", "fight", "raid", "giao dau", "chan duong", "duel"]],
		["market", ["market", "bazaar", "merchant", "shop", "trade", "thuong hoi", "cho", "phien cho"]],
		["alchemy", ["alchemy", "pill", "furnace", "herb", "cauldron", "luyen dan", "lo dan", "linh thao", "duoc"]],
		["hermitage", ["hermitage", "abode", "cave", "meditat", "seclu", "dong phu", "be quan", "tinh that"]],
		["sect", ["sect", "elder", "disciple", "pavilion", "hall", "tong mon", "truong lao", "de tu", "cac", "phai"]],
		["spirit_vein", ["vein", "crystal", "qi", "spring", "gorge", "linh mach", "suoi", "hem nui"]],
		["ruin", ["stele", "ruin", "ancient", "array", "tomb", "relic", "co tich", "tran phap", "bi canh", "co pho"]],
	]
	for rule in CATEGORY_RULES:
		var slug: String = str(rule[0])
		for kw in Array(rule[1]):
			if blob.contains(str(kw)):
				return "res://assets/art/ui_banners/event_%s.png" % slug
	return "res://assets/art/ui_banners/event_road.png"


static func _extract_bracket_trait(raw_label: String) -> Dictionary:
	var s: String = raw_label.strip_edges()
	if not s.contains("[") or not s.contains("]"):
		return {"trait": "", "label": raw_label}
	var re := RegEx.new()
	re.compile("^\\[([^\\]]+)\\]\\s*(.*)$")
	var m: RegExMatch = re.search(s)
	if m != null:
		var tr_name: String = m.get_string(1).strip_edges()
		var rest: String = m.get_string(2).strip_edges()
		if tr_name != "" and tr_name != "!" and rest != "":
			return {"trait": tr_name, "label": rest}
	return {"trait": "", "label": raw_label}


func _cannot_choose_line(why: String) -> String:
	if why.begins_with("Requires") or why.begins_with("Need"):
		return _t("ui.centre.locked_reason", {"p0": why})
	return _t("ui.centre.khong_the_chon", {"p0": why})


static func _sanitize_chronicle_ids(raw: String, loc_override: Loc = null) -> String:
	if raw == "" or not raw.contains("-"):
		return raw
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var out: String = raw
	var re_clue := RegEx.new()
	re_clue.compile("(?i)(mở manh mối|manh mối|uncover(?:s|ed)?\\s+chronicle|chronicle\\s+clue|clue)\\s+[A-Z]-[a-z0-9_]+-\\d+")
	var repl_clue: String = l.t("ui.centre.uncover_chronicle") if l != null else "Uncover Chronicle"
	out = re_clue.sub(out, repl_clue, true)
	var re_id := RegEx.new()
	re_id.compile("\\b[A-Z]-[a-z0-9_]+-\\d+\\b")
	var repl_noun: String = l.t("ui.centre.chronicle_noun") if l != null else "Chronicle"
	out = re_id.sub(out, repl_noun, true)
	return out


func _polish_guidance_pills() -> void:
	for node in _buttons.find_children("GuidanceOddsPill_*", "PanelContainer", true, false):
		var pill := node as PanelContainer
		if pill == null or pill.has_meta(&"_polished_odds_pill"):
			continue
		var lbl: Label = null
		for ch in pill.get_children():
			if ch is Label:
				lbl = ch as Label
				break
		if lbl == null:
			continue
		var raw_txt: String = lbl.text.strip_edges()
		var clean_txt: String = raw_txt
		if clean_txt.begins_with("◆ "):
			clean_txt = clean_txt.substr(2).strip_edges()
		var has_qa_stats: bool = (
			clean_txt.contains("trials")
			or clean_txt.contains("floor")
			or clean_txt.contains("CI_95")
			or clean_txt.contains("±")
			or clean_txt.contains("non-spoiler")
		)
		var detail_extra: String = ""
		if has_qa_stats:
			var segs: PackedStringArray = clean_txt.split(" · ")
			if segs.size() >= 2:
				clean_txt = "%s · %s" % [segs[0].strip_edges(), segs[1].strip_edges()]
				var rem_segs: PackedStringArray = PackedStringArray()
				for si in range(2, segs.size()):
					rem_segs.append(segs[si].strip_edges())
				detail_extra = " · ".join(rem_segs)
		lbl.text = clean_txt
		var fg: Color = lbl.get_theme_color(&"font_color")
		pill.remove_child(lbl)
		var row := _UI.hbox(pill, 5)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sym_tex: Texture2D = UiSymbols.tex("sym_odds")
		if sym_tex != null:
			var ic := _UI.tex_rect(row, sym_tex, Vector2(15, 15))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_color_override(&"font_color", fg)
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(lbl)
		if detail_extra != "" and pill.has_meta(TooltipLayer.META):
			var tip_v: Variant = pill.get_meta(TooltipLayer.META)
			if tip_v is Dictionary:
				var tip_d: Dictionary = (tip_v as Dictionary).duplicate(true)
				if str(tip_d.get("fact", "")).strip_edges() == "":
					tip_d["fact"] = detail_extra
				TooltipLayer.set_tip(pill, tip_d)
		pill.set_meta(&"_polished_odds_pill", true)
	for wnode in _buttons.find_children("W6CautionChip_*", "PanelContainer", true, false):
		var chip := wnode as PanelContainer
		if chip == null or chip.has_meta(&"_polished_w6_chip"):
			continue
		var wlbl: Label = null
		for ch in chip.get_children():
			if ch is Label:
				wlbl = ch as Label
				break
		if wlbl == null:
			continue
		var wtxt: String = wlbl.text.replace("[!] ", "").replace("[!]", "").replace("(non-spoiler W6)", "").replace("non-spoiler W6", "").strip_edges()
		wlbl.text = wtxt
		var wfg: Color = wlbl.get_theme_color(&"font_color")
		chip.remove_child(wlbl)
		var wrow := _UI.hbox(chip, 5)
		wrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var warn_tex: Texture2D = UiSymbols.tex("status_warn")
		if warn_tex != null:
			var wic := _UI.tex_rect(wrow, warn_tex, Vector2(14, 14))
			wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wlbl.add_theme_color_override(&"font_color", wfg)
		wlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrow.add_child(wlbl)
		chip.set_meta(&"_polished_w6_chip", true)


static func _resolve_scene_texture(info: Dictionary) -> Texture2D:
	if info.is_empty():
		return null
	for tex_key in ["scene_texture", "illustration_tex", "scene_tex"]:
		var tv: Variant = info.get(tex_key, null)
		if tv is Texture2D:
			return tv as Texture2D
	for path_key in ["illustration", "scene_art", "painting", "banner"]:
		var pv: String = str(info.get(path_key, "")).strip_edges()
		if pv != "":
			var loaded: Texture2D = Illustrated.tex(pv)
			if loaded != null:
				return loaded
	var art_ctx_v: Variant = info.get("art_context", null)
	if art_ctx_v is Dictionary and not (art_ctx_v as Dictionary).is_empty():
		var ctx_tex: Texture2D = PortraitPicker.tile_painting_for(art_ctx_v as Dictionary)
		if ctx_tex != null:
			return ctx_tex
	for cid_key in ["continent_id", "place_continent_id"]:
		if info.has(cid_key):
			var cid_v: Variant = info.get(cid_key, -1)
			if (cid_v is int or cid_v is float) and int(cid_v) >= 0:
				var ptex: Texture2D = PortraitPicker.place_painting(int(cid_v))
				if ptex != null:
					return ptex
	var biome: String = str(info.get("biome", "")).strip_edges()
	if biome != "":
		var btex: Texture2D = PortraitPicker.tile_painting(biome, int(info.get("tx", 0)), int(info.get("ty", 0)))
		if btex != null:
			return btex
	var pid_s: String = str(info.get("place_id", "")).strip_edges()
	if pid_s.is_valid_int() and int(pid_s) >= 0:
		var ptex2: Texture2D = PortraitPicker.place_painting(int(pid_s))
		if ptex2 != null:
			return ptex2
	return null


static func _stat_symbol_id(stat_id: String) -> String:
	match stat_id:
		"ngo_tinh":
			return "tp_ngo_tinh"
		"can_cot":
			return "tp_can_cot"
		"than_hon":
			return "tp_than_hon"
		"than_thuc":
			return "sym_than_thuc"
		"khi_van":
			return "tp_khi_van"
		"dao_tam":
			return "tp_dao_tam"
		"mi_luc":
			return "tp_mi_luc"
		"attack":
			return "sym_atk"
		"defense":
			return "sym_def"
	return "sym_odds"


static func _strip_marker_prefix(raw: String) -> String:
	var s: String = raw
	for prefix in ["◆ ", String.chr(0x2694) + " ", "[!] "]:
		if s.begins_with(prefix):
			s = s.substr(prefix.length()).strip_edges()
	return s


static func _prefixed_bb(sym_id: String, raw: String, font_size: int = 13) -> String:
	var escaped: String = UiSymbols.escape_bbcode(raw)
	var icon: String = UiSymbols.bb(sym_id, UiSymbols.icon_px(font_size)) if sym_id != "" else ""
	return ("%s %s" % [icon, escaped]) if icon != "" else escaped


static func _infer_clause_symbol(clause: String, fallback_sym: String = "") -> String:
	var low: String = clause.to_lower()
	if (
		low.contains("trọng thương")
		or low.contains("tử vong")
		or low.contains("bị thương")
		or low.contains("thất bại")
		or low.contains("injury")
		or low.contains("wound")
		or low.contains("failure")
		or low.contains("danger")
	):
		return "status_warn"
	if low.contains("định đoạt sinh tử") or low.contains("mercy"):
		return "sym_karma"
	if low.contains("giao đấu") or low.contains("phục kích") or low.contains("combat") or low.contains("ambush"):
		return "status_combat"
	if low.contains("manh mối") or low.contains("giai đoạn") or low.contains("chronicle") or low.contains("clue"):
		return "sym_chronicle"
	if low.contains("hảo cảm") or low.contains("attitude") or low.contains("uy vọng") or low.contains("standing"):
		return "sym_reputation"
	if low.contains("thoát") or low.contains("an toàn") or low.contains("safe") or low.contains("escape"):
		return "sym_check_ok"
	if low.contains("thành công") or low.contains("success"):
		return "sym_reward"
	return fallback_sym


static func _decorate_event_line(raw: String, font_size: int = 13, fallback_sym: String = "") -> String:
	var clean: String = raw.replace("[!] ", "").replace("[!]", "").strip_edges()
	if clean == "":
		return ""
	var parts: PackedStringArray = clean.split(" | ")
	var decorated_parts: PackedStringArray = PackedStringArray()
	var px: int = UiSymbols.icon_px(font_size)
	for raw_part in parts:
		var part: String = raw_part.strip_edges()
		if part == "":
			continue
		var dec: String = UiSymbols.auto_decorate_line(part, font_size, true, false)
		if not dec.contains("[img"):
			var sym_id: String = _infer_clause_symbol(part, fallback_sym)
			if sym_id != "":
				var ic: String = UiSymbols.bb(sym_id, px)
				if ic != "":
					dec = "%s %s" % [ic, dec]
		decorated_parts.append(dec)
	return "  [color=#8A6D3B]|[/color]  ".join(decorated_parts)


static func _decorate_mercy_effect_line(sline: String, font_size: int = 14) -> String:
	var clean: String = sline.replace("[!] ", "").replace("[!]", "").strip_edges()
	if clean == "":
		return ""
	# Short signed effect tokens (e.g. "+180 LT", "-12% khí huyết"): colour the whole token with a leading icon
	# so both readability and substring queries (like "+180 LT") stay intact.
	var starts_pos: bool = clean.begins_with("+") or clean.begins_with("▲")
	var starts_neg: bool = clean.begins_with("-") or clean.begins_with("−") or clean.begins_with("▼")
	if starts_pos or starts_neg:
		var probe: String = UiSymbols.auto_decorate_line(clean, font_size, true, false)
		var icon_tag: String = ""
		var img_end: int = probe.find("[/img]")
		if probe.begins_with("[img") and img_end > 0:
			icon_tag = probe.substr(0, img_end + 6)
		else:
			var sym_id: String = _infer_clause_symbol(clean, "sym_positive_up" if starts_pos else "sym_negative_down")
			icon_tag = UiSymbols.bb(sym_id, UiSymbols.icon_px(font_size))
		var col_hex: String = UiSymbols.good_hex(true, false) if starts_pos else UiSymbols.bad_hex(true, false)
		var body_bb: String = "[color=%s]%s[/color]" % [col_hex, UiSymbols.escape_bbcode(clean)]
		return ("%s %s" % [icon_tag, body_bb]) if icon_tag != "" else body_bb
	return _decorate_event_line(clean, font_size, "sym_reward")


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
	pill.focus_mode = Control.FOCUS_NONE
	var sb := StyleBoxFlat.new()
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	var row := _UI.hbox(pill, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic_tex: Texture2D = UiSymbols.tex("sym_odds" if ok else "status_lock")
	if ic_tex != null:
		var ic := _UI.tex_rect(row, ic_tex, Vector2(15, 15))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(row, "", 13, null, false, &"RowLabel", "OddsLabel")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	return pill
