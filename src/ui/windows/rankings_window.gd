class_name RankingsWindow
extends GameWindow
## The rankings (design/ux/rankings.md) in the window host: the player's standing and the last season's batch in a
## sticky header with realm tabs (and the Vấn Đỉnh Bảng), search and Jump to me; the ranking's top rows, a gap, and
## the rows around the player. Built from [method GameQuery.rankings] (subject: "" the player's realm, "0".."4", "top");
## a tab opens the same window about another realm (one history step). Read-only.
## Illustrated (user 2026-11-24): on the dark wood ground, a podium of the top three (portrait, rank plaque, name, sect,
## stage, power), then the table in a parchment inset with a portrait medallion on every row and the player's row framed.

## ui_windows.json (rankings.top_rows, rankings.around; realm names come with the view).

const SEARCH_PAGE_SIZE: int = 60
const GAP_PAGE_SIZE: int = 60
const TAB_SECT_HEGEMONY := "sects"
const STALE_INK := Color("#5B4B3A")
const CHAMPION_GOLD_BG := Color("#3B2608")
const CHAMPION_GOLD_RIM := Color("#E8C166")
const CHAMPION_GOLD_TEXT := Color("#FFF0B8")
const SEPARATE_REALM_MIN_TABLE_W: float = 1048.0
const _TABLE_INNER_CHROME_PX: float = 42.0
const _HOST_DEFAULT_H_MARGIN_PX: float = 36.0
const _DESKTOP_FALLBACK_TABLE_W: float = 1110.0

var cfg: Dictionary = {}
## The realm names for the tabs (gd realms, set by the map screen).
var realm_names: Array = []
## Optional read-only callback returning [method GameQuery.sect_hegemony_rankings] when not embedded in `view`.
var sect_hegemony_reader: Callable = Callable()
## Optional read-only callback `func(pid: String) -> Dictionary` returning [method GameQuery.portrait_of] fields for lazy rows.
var portrait_reader: Callable = Callable()
## True when the rankings window is displaying in detached Observer Mode (relabels change column to `Rank Δ`).
var observer_mode: bool = false

var _search := LineEdit.new()
var _count := Label.new()
var _expanded_gaps: Dictionary = {}  # "a-b" -> shown row count (int)
var _gap_meta: Dictionary = {}  # "a-b" -> {"a": int, "b": int, "btn": Button}
var _search_limit: int = SEARCH_PAGE_SIZE
var _search_hits: Array = []
var _search_shown: int = 0
var _search_more_btn: Button = null
var _rows_by_rank: Dictionary = {}  # rank -> its row control
var _me_row: Control = null
var _into: Control = null  # the table inset the rows go into
var _built_separate_realm: bool = true
var _unparented_auto_sized: bool = false
var _active_subtab: String = ""
var _lazy_portrait_cache: Dictionary = {}  # pid -> portrait descriptor Dictionary


## Enriches a [method GameQuery.rankings] view with [method GameQuery.sect_hegemony_rankings] without mutating source.
static func enrich_with_sect_hegemony(rankings_view: Dictionary, hegemony: Dictionary) -> Dictionary:
	var out: Dictionary = rankings_view.duplicate(true)
	if not hegemony.is_empty():
		out["sect_hegemony"] = hegemony.duplicate(true)
	return out


## Pure read-only Observer Mode probe on [param s] without touching non-allowlisted internals (ADR-0006).
static func detect_observer_mode(s: Object) -> bool:
	return s != null and s.has_method("is_observer_mode") and bool(s.call("is_observer_mode"))


## Sets [member observer_mode] and rebuilds the active table when the flag changes.
func set_observer_mode(enabled: bool) -> void:
	if observer_mode == enabled:
		return
	observer_mode = enabled
	if not view.is_empty():
		_rebuild(true)


## Detects Observer Mode from session [param s] and synchronizes [member observer_mode].
func sync_observer_from_session(s: Object) -> bool:
	var obs: bool = detect_observer_mode(s)
	set_observer_mode(obs)
	return obs


## True when Observer Mode is active (via [member observer_mode], `view.observer_mode`, or detached `player_realm < 0`).
func is_observer_mode() -> bool:
	return (
		observer_mode
		or bool(view.get("observer_mode", false))
		or (view.has("player_realm") and int(view.get("player_realm", 0)) < 0)
	)


func _init() -> void:
	super._init()
	scroll.follow_focus = true


## Window kind identifier for WindowHost routing (`"rankings"`).
func kind() -> String: return "rankings"


## Localized title for the Power Rankings window (with realm/board subtitle when present).
func window_title(v: Dictionary) -> String:
	var t: String = Loc.en_realm(str(v.get("title", "")), _loc())
	return _t("ui.char.rankings") + ((": " + t) if t != "" else "")


## Returns the sticky search field (keeping scroll at y = 0 so the Top-3 Podium stays visible) or the base focus target.
func first_focus() -> Control:
	if _search.is_inside_tree():
		return _search
	return super.first_focus()


func _detach_keepers() -> void:
	for c in [_search, _count]:
		if c != null and is_instance_valid(c) and c.get_parent() != null:
			c.get_parent().remove_child(c)


## Refreshes localized search chrome, board tabs, and rankings table in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if is_instance_valid(_search):
		_search.placeholder_text = _t("ui.rank.search_names_ctrl_f")
		_search.accessibility_name = _t("ui.rank.search_the_ranking")
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		var keep_q: String = _search.text if is_instance_valid(_search) else ""
		_detach_keepers()
		super.show_view(view, "", locked)
		if is_instance_valid(_search):
			_search.text = keep_q
			if keep_q != "":
				_on_search(keep_q)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Clears expanded gap rows, pagination limits, row cache, and search filter when switching sessions.
func reset_session() -> void:
	_expanded_gaps.clear()
	_gap_meta.clear()
	_search_limit = SEARCH_PAGE_SIZE
	_search_hits.clear()
	_search_shown = 0
	_search_more_btn = null
	_rows_by_rank.clear()
	_lazy_portrait_cache.clear()
	_me_row = null
	_active_subtab = ""
	observer_mode = false
	_detach_keepers()
	if is_instance_valid(_search):
		_search.text = ""
	super.reset_session()


## The row control of rank [param r] (null when it is in a closed gap or filtered out), for tests.
func row_of_rank(r: int) -> Control:
	return _rows_by_rank.get(r)


## Renders the rankings ladder from [param v], keeping scroll at y = 0 so the podium and top ranks show cleanly.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	_detach_keepers()
	var incoming_which: String = str(v.get("which", ""))
	if incoming_which == TAB_SECT_HEGEMONY or incoming_which == "sect_hegemony":
		_active_subtab = TAB_SECT_HEGEMONY
	elif incoming_which != str(view.get("which", "-")):
		_expanded_gaps.clear()
		_search_limit = SEARCH_PAGE_SIZE
		if incoming_which != "":
			_active_subtab = ""
	super.show_view(v, section, is_locked)


func _scroll_to(c: Control) -> void:
	if is_instance_valid(c) and c.is_inside_tree() and scroll.is_ancestor_of(c) and not c.is_queued_for_deletion():
		scroll.ensure_control_visible(c)


func _focus_and_reveal(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl) or ctrl.is_queued_for_deletion():
		return
	ctrl.call_deferred("grab_focus")
	_scroll_to.call_deferred(ctrl)


func _update_scroll_cue() -> void:
	# Styled brass scrollbars cleanly carry overflow without a bottom fade caret artifact.
	_more.visible = false


func _rebuild(preserve_scroll: bool = true) -> void:
	var y: int = scroll.scroll_vertical
	show_view(view, "", locked)
	if preserve_scroll:
		scroll.set_deferred("scroll_vertical", y)


func _t_opt(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null and l.has_key(key):
		return l.t(key, params)
	return fallback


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


func _resolve_sect_hegemony(v: Dictionary) -> Dictionary:
	var raw_h: Variant = v.get("sect_hegemony", v.get("sect_hegemony_rankings", null))
	if raw_h is Dictionary and not (raw_h as Dictionary).is_empty():
		return raw_h as Dictionary
	var which_s: String = str(v.get("which", ""))
	if (which_s == TAB_SECT_HEGEMONY or which_s == "sect_hegemony") and v.has("rows"):
		return v
	if sect_hegemony_reader.is_valid():
		var res: Variant = sect_hegemony_reader.call()
		if res is Dictionary:
			return res as Dictionary
	return {}


func _is_sect_hegemony_mode(v: Dictionary) -> bool:
	var which_s: String = str(v.get("which", ""))
	return _active_subtab == TAB_SECT_HEGEMONY or which_s == TAB_SECT_HEGEMONY or which_s == "sect_hegemony"


func _select_ranking_tab(tab_key: String) -> void:
	if tab_key == TAB_SECT_HEGEMONY:
		var heg: Dictionary = _resolve_sect_hegemony(view)
		if not heg.is_empty():
			_active_subtab = TAB_SECT_HEGEMONY
			_rebuild(false)
			return
		open_requested.emit("rankings", TAB_SECT_HEGEMONY, "")
		return
	var was_heg: bool = _active_subtab == TAB_SECT_HEGEMONY
	_active_subtab = ""
	if was_heg and str(view.get("which", "")) == tab_key:
		_rebuild(false)
		return
	open_requested.emit("rankings", tab_key, "")


static func _hegemony_delta_text(delta_val: int, delta_available: bool = true) -> String:
	if not delta_available:
		return "—"
	if delta_val > 0:
		return "▲%d" % delta_val
	if delta_val < 0:
		return "▼%d" % absi(delta_val)
	return "="


func _sect_tier_label(kind_s: String, tier_rank: int) -> String:
	if kind_s == "great" or tier_rank >= 2:
		return _t_or("ui.rank.sect_tier_great", "Great", "Đại Tông")
	if kind_s == "minor" or tier_rank == 1:
		return _t_or("ui.rank.sect_tier_minor", "Minor", "Tiểu Tông")
	return _t_or("ui.rank.sect_tier_clan", "Clan", "Gia Tộc")


func _make_tournament_champion_badge(champ: Dictionary) -> PanelContainer:
	var wins: int = maxi(1, int(champ.get("wins", 1)))
	var renown: int = int(champ.get("renown", 0))
	var ctitle: String = str(champ.get("title", "")).strip_edges()
	var last_yr: int = int(champ.get("last_year", 0))
	var badge_txt: String = (
		_t_or("ui.rank.champion_badge_multi", "Champion ×{p0}", "Quán Quân ×{p0}", {"p0": wins})
		if wins > 1
		else _t_or("ui.rank.champion_badge", "Champion", "Quán Quân")
	)
	var badge := _UI.panel(
		null,
		_UI.sb(CHAMPION_GOLD_BG, CHAMPION_GOLD_RIM, 1, 3, 5.0, 1.0),
		"TournamentChampionBadge"
	)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_STOP
	var brow := _UI.hbox(badge, 3, "ChampionBadgeRow")
	brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stex: Texture2D = UiSymbols.tex("badge_star_dao")
	if stex != null:
		var sic: TextureRect = _UI.tex_rect(
			brow, stex, Vector2(12, 12), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ChampionStarIcon"
		)
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var blbl := _UI.lbl(brow, badge_txt, 11, CHAMPION_GOLD_TEXT, false, &"WoodLabel", "ChampionBadgeLabel")
	blbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	blbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tip_fact_parts: PackedStringArray = PackedStringArray()
	if ctitle != "":
		tip_fact_parts.append(ctitle)
	tip_fact_parts.append(_t_or("ui.rank.champion_wins_fact", "{p0} title(s)", "{p0} lần đoạt giải", {"p0": wins}))
	if renown > 0:
		tip_fact_parts.append(_t_or("ui.rank.champion_renown_fact", "Renown +{p0}", "Danh vọng +{p0}", {"p0": renown}))
	if last_yr > 0:
		tip_fact_parts.append(_t_or("ui.rank.champion_year_fact", "Year {p0}", "Năm {p0}", {"p0": last_yr}))
	TooltipLayer.set_tip(
		badge,
		{
			"title": _t_or("ui.rank.champion_badge_title", "Tournament Champion", "Quán Quân Đại Hội"),
			"fact": " · ".join(tip_fact_parts),
			"summary": _t_or(
				"ui.rank.champion_badge_tip",
				"Winner of a Continental Grand Tournament, honored across the realm.",
				"Nhà vô địch Đại Hội Thiên Kiêu, danh chấn thiên hạ."
			),
		}
	)
	return badge


static func _compact_power_text(power: float) -> String:
	var ap: float = absf(power)
	if ap >= 999_500_000.0:
		var b: float = power / 1_000_000_000.0
		return ("%dB" % roundi(b)) if absf(b) >= 100.0 else ("%.1fB" % b)
	if ap >= 999_500.0:
		var m: float = power / 1_000_000.0
		return ("%dM" % roundi(m)) if absf(m) >= 100.0 else ("%.1fM" % m)
	if ap >= 99_950.0:
		return "%dk" % roundi(power / 1_000.0)
	if ap >= 10_000.0:
		return "%.1fk" % (power / 1_000.0)
	return HudReadouts.stones_text(power)


static func _make_name_link(
	text: String, font_sz: int = 0, on_pressed: Callable = Callable(), a11y: String = ""
) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2.ZERO
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_sb := StyleBoxEmpty.new()
	b.add_theme_stylebox_override(&"normal", empty_sb)
	b.add_theme_stylebox_override(&"hover", empty_sb)
	b.add_theme_stylebox_override(&"pressed", empty_sb)
	b.add_theme_stylebox_override(&"hover_pressed", empty_sb)
	b.add_theme_stylebox_override(&"disabled", empty_sb)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.INK, RosewoodTheme.FOCUS_INNER))
	LinkStyle.apply(b, "person", "neutral", "paper")
	if font_sz > 0:
		b.add_theme_font_size_override(&"font_size", font_sz)
	if a11y != "":
		b.accessibility_name = a11y
	if on_pressed.is_valid():
		b.pressed.connect(on_pressed)
	b.draw.connect(_draw_btn_underline.bind(b))
	return b


static func _draw_btn_underline(b: Button) -> void:
	if b.text == "" or b.size.x <= 0.0:
		return
	var font: Font = b.get_theme_font(&"font")
	if font == null:
		return
	var fs: int = b.get_theme_font_size(&"font_size")
	var sb: StyleBox = b.get_theme_stylebox(&"normal")
	var right_pad: float = sb.content_margin_right if sb != null else 0.0
	var max_w: float = maxf(0.0, b.size.x - right_pad)
	var tw: float = minf(font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, max_w)
	var h: float = font.get_height(fs)
	var top: float = (b.size.y - h) * 0.5
	var y: float = minf(top + font.get_ascent(fs) + maxf(2.0, float(fs) * 0.12), maxf(1.0, b.size.y - 1.0))
	b.draw_line(Vector2(0.0, y), Vector2(tw, y), b.get_theme_color(&"font_color"), maxf(1.0, float(fs) / 14.0))


func _build() -> void:
	var v: Dictionary = view
	if not (get_parent() is Control) and size.x <= 120.0:
		_unparented_auto_sized = true
	_built_separate_realm = _use_separate_realm_col()
	_rows_by_rank.clear()
	_gap_meta.clear()
	_search_hits.clear()
	_search_shown = 0
	_search_more_btn = null
	_me_row = null
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var heg_mode: bool = _is_sect_hegemony_mode(v)
	var heg_data: Dictionary = _resolve_sect_hegemony(v)
	if not bool(v.get("on", false)) and not (heg_mode and not heg_data.is_empty()):
		var spacer_top := Control.new()
		spacer_top.custom_minimum_size = Vector2(0, 12 if compact else 26)
		body.add_child(spacer_top)
		var emblem_tex: Texture2D = Illustrated.tex("res://assets/icons/ui/win_rankings.png")
		var emblem_wrap := CenterContainer.new()
		emblem_wrap.name = "OffEmblem"
		emblem_wrap.add_child(Illustrated.medallion(emblem_tex, 56.0 if compact else 72.0))
		body.add_child(emblem_wrap)
		var emblem_gap := Control.new()
		emblem_gap.custom_minimum_size = Vector2(0, 4 if compact else 6)
		body.add_child(emblem_gap)
		var off_lbl := line(_t("ui.rank.power_rankings_is_off_in_this_run"))
		off_lbl.theme_type_variation = &"HeadingLabel"
		if compact:
			off_lbl.add_theme_font_size_override("font_size", 20)
		off_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var rule_margin := _UI.margin(body, 40 if compact else 96, 40 if compact else 96, 2, 0, true, "OffTitleFiligree")
		_UI.filigree_rule(rule_margin, 10.0)
		var card_margin := MarginContainer.new()
		card_margin.name = "OffCardMargin"
		var side_pad: int = 14 if compact else 44
		card_margin.add_theme_constant_override("margin_left", side_pad)
		card_margin.add_theme_constant_override("margin_right", side_pad)
		card_margin.add_theme_constant_override("margin_top", 8 if compact else 14)
		card_margin.add_theme_constant_override("margin_bottom", 8 if compact else 12)
		body.add_child(card_margin)
		var note_box: VBoxContainer = Illustrated.inset(card_margin, _t("ui.rank.rated_panels"), true, "rating")
		var note_panel: PanelContainer = note_box.get_parent() as PanelContainer
		if note_panel != null:
			var np_sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 0.0, 2)
			var hpad_card: float = 12.0 if compact else 16.0
			var vpad_card: float = 10.0 if compact else 12.0
			np_sb.content_margin_left = hpad_card
			np_sb.content_margin_right = hpad_card
			np_sb.content_margin_top = vpad_card
			np_sb.content_margin_bottom = vpad_card
			note_panel.add_theme_stylebox_override("panel", np_sb)
		note_box.add_theme_constant_override("separation", 8 if compact else 10)
		var note := _UI.wlbl(note_box, _t("ui.rank.seasonal_rating_panels_and_the_van_inh_bang"))
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_UI.filigree_rule(note_box, 10.0)
		var hint_strip := _UI.panel(note_box, null, "SettingsHint")
		var hsb := _UI.sb(Color(Illustrated.PAPER_TILE, 0.48), Illustrated.BRASS)
		hsb.border_width_left = 3
		hsb.border_width_top = 0
		hsb.border_width_right = 0
		hsb.border_width_bottom = 0
		hsb.content_margin_left = 10.0
		hsb.content_margin_right = 8.0
		hsb.content_margin_top = 5.0
		hsb.content_margin_bottom = 5.0
		hint_strip.add_theme_stylebox_override("panel", hsb)
		var hint_row := _UI.hbox(hint_strip, 8)
		var star_t: Texture2D = UiSymbols.tex("badge_star_dao")
		if star_t != null:
			var sic: TextureRect = _UI.tex_rect(
				hint_row, star_t, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SettingsHintIcon"
			)
			sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var hint_lbl := _UI.wlbl(
			hint_row, _t("ui.rank.ratings_are_configured_when_starting_a_new_r"), 0, Color("#4E3A22"), &"RowLabel", "", true
		)
		hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hint_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if not is_observer_mode():
			_set_btn_icon(bar_open(_t("ui.map.character"), "character"), "win_character", 15)
		return
	header.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	header.add_theme_constant_override("separation", 2 if compact else 6)
	var you := Label.new()
	var rank: int = int(heg_data.get("player_sect_rank", 0)) if heg_mode else int(v.get("player_rank", 0))
	var rows_all: Array = Array(heg_data.get("rows", [])) if heg_mode else Array(v.get("rows", []))
	var my: Dictionary = {}
	for raw_r in rows_all:
		if raw_r is Dictionary and bool((raw_r as Dictionary).get("is_player_sect" if heg_mode else "you", false)):
			my = raw_r as Dictionary
	var prov_n: int = 0
	_tint_prov = false
	if not heg_mode:
		prov_n = (
			rows_all
			. filter(func(r): return r is Dictionary and str((r as Dictionary).get("state", "")) == "provisional")
			. size()
		)
		_tint_prov = rows_all.any(
			func(r):
				return (
					r is Dictionary
					and str((r as Dictionary).get("state", "")) != "provisional"
					and not bool((r as Dictionary).get("you", false))
				)
		)
	if heg_mode:
		if rank > 0:
			you.text = _t_or(
				"ui.rank.hegemony_your_sect_standing",
				"Your sect ({p0}) ranks {p1} of {p2} active sects · Power {p3}",
				"Tông môn của bạn ({p0}) xếp hạng {p1}/{p2} tông môn · Thực lực {p3}",
				{
					"p0": str(my.get("name", "")),
					"p1": _ordinal(rank),
					"p2": rows_all.size(),
					"p3": HudReadouts.stones_text(float(my.get("power", 0.0))),
				}
			)
		else:
			you.text = _t_or(
				"ui.rank.hegemony_no_sect_standing",
				"Continental Sect Hegemony — {p0} active sects ranked by power, provinces, and treasury",
				"Bảng Thế Lực Tông Môn — {p0} tông môn xếp theo thực lực, lãnh thổ và ngân khố",
				{"p0": rows_all.size()}
			)
	elif rank > 0:
		# rule 9 (user decision 2026-11-24): one order by rating, provisional people mixed in by their estimate (marked ~)
		var my_state: String = str(my.get("state", ""))
		var mine_prov: bool = my_state == "provisional"
		you.text = (
			_t(
				"ui.rank.you_of_power",
				{
					"p0": _ordinal(rank),
					"p1": int(v.get("total", 0)),
					"p2": Loc.en_realm(str(v.get("title", "")), _loc()),
					"p3": "~" if mine_prov else "",
					"p4": HudReadouts.stones_text(float(my.get("power", 0.0)))
				}
			)
			+ (" (" + _t("ui.rank.stale") + ")" if my_state == "stale" else "")
			+ (
				(
					"  ·  "
					+ _t(
						"ui.rank.still_provisional_estimated_until_they_fight",
						{"p0": HudReadouts.stones_text(float(prov_n))}
					)
				)
				if prov_n > 0
				else ""
			)
		)
	elif is_observer_mode():
		you.text = _t_or(
			"ui.rankings.observer_standing",
			"Observer View — {p0} cultivators ranked in {p1}",
			"Chế độ Quan Sát — {p0} tu sĩ trên bảng {p1}",
			{"p0": int(v.get("total", rows_all.size())), "p1": Loc.en_realm(str(v.get("title", "")), _loc())}
		)
	else:
		you.text = _t("ui.rank.you_are_not_in_this_list_you_are_in", {"p0": _realm_name(int(v.get("player_realm", 0)))})
	you.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	you.custom_minimum_size = Vector2.ZERO
	if compact:
		you.add_theme_font_size_override(&"font_size", 13)
		you.max_lines_visible = 2
		you.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	you.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	you.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	you.accessibility_name = you.text
	TooltipLayer.set_tip(
		you,
		{"title": _t("ui.rank.your_power_number"), "summary": _t("ui.rank.your_rating_as_a_power_number_each_realm_is")}
	)
	var you_row: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	you_row.name = "HeaderStandingRow"
	you_row.add_theme_constant_override(&"separation", 6)
	var which_s: String = TAB_SECT_HEGEMONY if heg_mode else str(v.get("which", ""))
	var hdr_tex: Texture2D = (
		UiSymbols.tex("win_sect")
		if heg_mode
		else (UiSymbols.realm_tex(int(which_s)) if which_s.is_valid_int() else UiSymbols.tex("win_rankings"))
	)
	if hdr_tex != null:
		var hic: TextureRect = _UI.tex_rect(
			you_row, hdr_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeaderRealmCrest"
		)
		hic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if rank > 0:
		var rank_pill := _UI.panel(
			you_row, _UI.sb(Color("#2A1A12"), Illustrated.BRASS, 1, 3, 7.0, 2.0), "YourRankPill"
		)
		rank_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		TooltipLayer.set_tip(
			rank_pill,
			{"title": _t("ui.rank.your_power_number"), "summary": _t("ui.rank.your_rating_as_a_power_number_each_realm_is")}
		)
		var rp_row := _UI.hbox(rank_pill, 4)
		rp_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var rp_tex: Texture2D = _rank_medal_tex(rank) if rank <= 3 else UiSymbols.tex("rating")
		if rp_tex != null:
			var rpic: TextureRect = _UI.tex_rect(rp_row, rp_tex, Vector2(15, 15))
			rpic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			rpic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rp_lbl := _UI.lbl(rp_row, "#%d" % rank, 13, Color("#FFF4D8"), false, &"WoodLabel", "YourRankPillLabel")
		rp_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rank_pill.accessibility_name = "%s #%d" % [_t("ui.rank.you"), rank]
	you_row.add_child(you)
	var lb: Dictionary = Dictionary(v.get("last_batch", {}))
	if not lb.is_empty():
		var batch_lbl: Label = _UI.wlbl(
			header,
			_t(
				"ui.rank.shown_one_season_late_last_season_of_panels",
				{
					"p0": int(lb.get("panels", 0)),
					"p1": int(lb.get("queued", 0)),
					"p2": int(lb.get("panel_fights", 0)) + int(lb.get("pair_fights", 0))
				}
			),
			12 if compact else 0,
			Color("#4E3A22"),
			&"RowLabel"
		)
		batch_lbl.custom_minimum_size = Vector2.ZERO
		batch_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		batch_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if compact:
			batch_lbl.max_lines_visible = 2
			batch_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		batch_lbl.accessibility_name = batch_lbl.text
	var ctrl_h: float = 28.0 if compact else 32.0
	if not compact:
		var tab_specs: Array = []
		for i in realm_names.size() + 1:
			var key: String = str(i) if i < realm_names.size() else "top"
			var t_lbl: String = _realm_name(i) if i < realm_names.size() else _t("ui.rank.van_inh_bang")
			var is_sel: bool = which_s == key
			var t_ic: Texture2D = UiSymbols.realm_tex(i) if i < realm_names.size() else UiSymbols.tex("win_rankings")
			tab_specs.append(
				{
					"id": key,
					"name": "Tab_" + key,
					"label": t_lbl,
					"icon": t_ic,
					"a11y": t_lbl + (", " + _t("ui.dao_do.selected") if is_sel else ""),
				}
			)
		var heg_lbl: String = _t_or("ui.rank.sect_hegemony_tab", "Sect Hegemony", "Thế Lực Tông Môn")
		tab_specs.append(
			{
				"id": TAB_SECT_HEGEMONY,
				"name": "Tab_" + TAB_SECT_HEGEMONY,
				"label": heg_lbl,
				"icon": UiSymbols.tex("win_sect"),
				"a11y": heg_lbl + (", " + _t("ui.dao_do.selected") if which_s == TAB_SECT_HEGEMONY else ""),
			}
		)
		var tabs: Control = _UI.tab_strip(
			header, tab_specs, which_s, _select_ranking_tab, false
		)
		tabs.name = "Tabs"
		var btn_map: Dictionary = Dictionary(tabs.get_meta(&"tab_buttons", {}))
		for bk in btn_map:
			var tb := btn_map[bk] as Button
			if tb != null:
				tb.custom_minimum_size = Vector2(0, ctrl_h)
				tb.add_theme_constant_override(&"icon_max_width", 20)
				_style_tab_button(tb, str(bk) == which_s)
	var tools := _UI.hbox(header, 6 if compact else 8, "ControlsRow")
	if compact:
		# Merge the realm picker inline beside Search + Jump to me, reclaiming ~40 px of vertical height (R-7).
		var pick := OptionButton.new()
		pick.name = "RealmPick"
		pick.get_popup().max_size = Vector2i(360, 320)
		pick.add_theme_constant_override(&"icon_max_width", 18)
		pick.clip_text = true
		pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_UI.ctl(
			pick,
			{
				"min": Vector2(126.0, ctrl_h),
				"sfv": Control.SIZE_SHRINK_CENTER,
				"a11y": _t("ui.rank.which_ranking")
			}
		)
		for i in realm_names.size() + 1:
			var key0: String = str(i) if i < realm_names.size() else "top"
			pick.add_item(_realm_name(i) if i < realm_names.size() else _t("ui.rank.van_inh_bang"), i)
			var ptex: Texture2D = UiSymbols.realm_tex(i) if i < realm_names.size() else UiSymbols.tex("win_rankings")
			if ptex != null:
				pick.set_item_icon(i, ptex)
				pick.get_popup().set_item_icon_max_width(i, 18)
			pick.set_item_metadata(i, key0)
			if which_s == key0:
				pick.select(i)
		var heg_idx: int = realm_names.size() + 1
		pick.add_item(_t_or("ui.rank.sect_hegemony_tab", "Sect Hegemony", "Thế Lực Tông Môn"), heg_idx)
		var htex: Texture2D = UiSymbols.tex("win_sect")
		if htex != null:
			pick.set_item_icon(heg_idx, htex)
			pick.get_popup().set_item_icon_max_width(heg_idx, 18)
		pick.set_item_metadata(heg_idx, TAB_SECT_HEGEMONY)
		if which_s == TAB_SECT_HEGEMONY:
			pick.select(heg_idx)
		pick.item_selected.connect(func(i: int): _select_ranking_tab(str(pick.get_item_metadata(i))))
		tools.add_child(pick)
	_search.placeholder_text = _t("ui.rank.search_names_ctrl_f")
	_UI.ctl(
		_search,
		{
			"a11y": _t("ui.rank.search_the_ranking"),
			"min": Vector2(148.0, ctrl_h),
			"sfh": Control.SIZE_EXPAND_FILL,
			"sfv": Control.SIZE_SHRINK_CENTER
		}
	)
	if not _search.text_changed.is_connected(_on_search):
		_search.text_changed.connect(_on_search)
	tools.add_child(_search)
	var jump := _UI.btn(tools, _t("ui.rank.jump_to_me"), _jump_me, "JumpToMe", &"", Vector2(0, ctrl_h), null, rank <= 0)
	_set_btn_icon(jump, "win_rankings", 15)
	jump.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if is_observer_mode() and rank <= 0:
		jump.visible = false
	_count.accessibility_live = AccessibilityServer.LIVE_POLITE
	_count.custom_minimum_size = Vector2.ZERO
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_count.clip_text = true
	_count.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_count)
	var q: String = TextNorm.fold(_search.text.strip_edges())
	var g: VBoxContainer = Illustrated.ground(body, 4 if compact else 8)
	if heg_mode:
		_build_sect_hegemony_board(g, heg_data, q)
		if not is_observer_mode():
			_set_btn_icon(bar_open(_t("ui.map.character"), "character"), "win_character", 15)
		return
	var rows: Array = Array(v.get("rows", []))
	if q == "" and rows.size() >= 3:
		_podium(g, rows.slice(0, 3), compact)
	_into = Illustrated.inset(g, "")
	_into.add_theme_constant_override("separation", 2 if compact else 5)
	if compact and _into.get_parent() is PanelContainer:
		var inset_p := _into.get_parent() as PanelContainer
		var base_sb: StyleBox = inset_p.get_theme_stylebox(&"panel")
		if base_sb != null:
			var dup_sb: StyleBox = base_sb.duplicate()
			dup_sb.content_margin_top = 4.0
			dup_sb.content_margin_bottom = 4.0
			inset_p.add_theme_stylebox_override(&"panel", dup_sb)
	_column_head()
	if q != "":
		var hits: Array = rows.filter(
			func(r): return r is Dictionary and TextNorm.fold(str((r as Dictionary).get("name", ""))).contains(q)
		)
		var total_hits: int = hits.size()
		_count.text = _t("ui.codex.matches", {"p0": total_hits})
		var show_n: int = mini(total_hits, _search_limit)
		_search_hits = hits
		_search_shown = show_n
		for i in show_n:
			_row(hits[i])
		if total_hits > show_n:
			var rem: int = total_hits - show_n
			var more_btn := _UI.btn(
				_into,
				"  …  " + _t_opt("ui.rank.show_more", "Show more… (%d remaining)" % rem, {"p0": rem}),
				_show_more_search,
				"SearchShowMore"
			)
			more_btn.flat = true
			more_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			more_btn.focus_mode = Control.FOCUS_ALL
			_search_more_btn = more_btn
	else:
		_count.text = ""
		var top_n: int = int(cfg.get("rankings", {}).get("top_rows", 50))
		var around: int = int(cfg.get("rankings", {}).get("around", 5))
		var shown: Array = []
		for r in rows:
			if not (r is Dictionary):
				continue
			var rk: int = int((r as Dictionary).get("rank", 0))
			if rk > 0 and (rk <= top_n or (rank > 0 and absi(rk - rank) <= around)):
				shown.append(rk)
		var last: int = 0
		for rk in shown:
			if rk > last + 1:
				_gap(last + 1, rk - 1, rows)
			if rk - 1 >= 0 and rk - 1 < rows.size():
				_row(rows[rk - 1])
			last = rk
		if last < rows.size():
			_gap(last + 1, rows.size(), rows)
	_count.visible = _count.text != ""
	if rows.is_empty():
		line(_t("ui.rank.nobody_is_ranked_here_yet"), _into)
	if not is_observer_mode():
		_set_btn_icon(bar_open(_t("ui.map.character"), "character"), "win_character", 15)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _rank_medal_tex(rank_val: int) -> Texture2D:
	match rank_val:
		1:
			return UiSymbols.tex("medal_rank_1_gold")
		2:
			return UiSymbols.tex("medal_rank_2_silver")
		3:
			return UiSymbols.tex("medal_rank_3_bronze")
	return UiSymbols.tex("badge_star_dao")


static func _make_rank_seal(rank_val: int, text: String, min_w: int = 0, icon_px: int = 16, fs: int = 13) -> PanelContainer:
	var bg := Color("#C89B3C")
	var bd := Color("#8C6318")
	var fg := Color("#1F140A")
	if rank_val == 2:
		bg = Color("#5B6B7A")
		bd = Color("#C4D0DC")
		fg = Color("#F5F8FA")
	elif rank_val == 3:
		bg = Color("#7A3E24")
		bd = Color("#D28B5C")
		fg = Color("#FFF0DC")
	var p := PanelContainer.new()
	p.name = "RankSeal_%d" % rank_val
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.clip_contents = true
	if min_w > 0:
		p.custom_minimum_size = Vector2(float(min_w), 0.0)
	p.add_theme_stylebox_override(&"panel", _UI.sb(bg, bd, 1, 3, 3.0, 1.0))
	var row := _UI.hbox(p, 2)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var medal_t: Texture2D = _rank_medal_tex(rank_val)
	if medal_t != null:
		var mic: TextureRect = _UI.tex_rect(row, medal_t, Vector2(icon_px, icon_px))
		mic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(row, text, fs, fg, false, &"RowLabel")
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func _row_realm_index(r: Dictionary, fallback_which: Variant = "") -> int:
	var fallback_realm: int = -1
	var ws: String = str(fallback_which).strip_edges()
	if ws.is_valid_int():
		var wi: int = int(ws)
		if wi >= 0:
			fallback_realm = clampi(wi, 0, 4)
	return UiSymbols.realm_index_of(r, fallback_realm)


static func _framed_podium_portrait(portrait_data: Variant, px: float = 48.0, realm_index: int = -1) -> Control:
	var pd: Dictionary = portrait_data as Dictionary if portrait_data is Dictionary else {}
	var sz := Vector2(px, roundf(px * 1.22))
	var pf: PanelContainer = Illustrated.portrait_frame(PortraitPicker.texture_for(pd), sz)
	pf.name = "PodiumPortraitFrame"
	pf.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Illustrated.attach_realm_portrait_frame(pf, clampi(realm_index, 0, 4) if realm_index >= 0 else -1)
	return pf


static func _attach_label_lead_icon(l: Label, tex: Texture2D, icon_px: float = 15.0, pad_gap: float = 4.0) -> void:
	if l == null or tex == null:
		return
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = icon_px + pad_gap
	l.add_theme_stylebox_override(&"normal", sb)
	var ic := TextureRect.new()
	ic.texture = tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.anchor_left = 0.0
	ic.anchor_right = 0.0
	ic.anchor_top = 0.5
	ic.anchor_bottom = 0.5
	ic.offset_left = 0.0
	ic.offset_right = icon_px
	ic.offset_top = -icon_px * 0.5
	ic.offset_bottom = icon_px * 0.5
	l.add_child(ic)


static func _attach_right_aligned_lead_icon(
	l: Label,
	tex: Texture2D,
	icon_px: float = 14.0,
	pad_gap: float = 4.0,
	icon_name: String = "",
	tint: Color = Color.WHITE
) -> void:
	if l == null or tex == null:
		return
	var ic := TextureRect.new()
	if icon_name != "":
		ic.name = icon_name
	ic.texture = tex
	ic.modulate = tint
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.anchor_left = 1.0
	ic.anchor_right = 1.0
	ic.anchor_top = 0.5
	ic.anchor_bottom = 0.5
	ic.offset_top = -icon_px * 0.5
	ic.offset_bottom = icon_px * 0.5
	l.add_child(ic)
	var sync_pos := func() -> void:
		if not is_instance_valid(l) or not is_instance_valid(ic):
			return
		var f: Font = l.get_theme_font(&"font")
		var fs: int = l.get_theme_font_size(&"font_size")
		var tw: float = (
			f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if f != null
			else float(l.text.length()) * 7.5
		)
		var right_x: float = -tw - pad_gap
		var left_x: float = right_x - icon_px
		var col_w: float = maxf(l.size.x, l.custom_minimum_size.x)
		if col_w > 0.0 and left_x < -col_w:
			left_x = -col_w
			right_x = left_x + icon_px
		ic.offset_left = left_x
		ic.offset_right = right_x
	sync_pos.call()
	l.ready.connect(sync_pos)
	l.theme_changed.connect(sync_pos)
	l.resized.connect(sync_pos)


func _realm_name(i: int) -> String:
	return Loc.en_realm(str(realm_names[i]), _loc()) if i >= 0 and i < realm_names.size() else "?"


func _ordinal(n: int) -> String:
	return _loc().fmt.format_ordinal(n)


# Top-3 Podium Strip (62–64 px compact / 78–84 px 1080p, 3 horizontal cards for #1, #2, #3) showcasing painted rank
# medals, realm-framed vertical portraits, Cultivator Name, Realm/Stage, and Power rating (clickable to inspect).
func _podium(parent: Control, top: Array, is_compact: bool = false) -> void:
	var pad := _UI.margin(parent, 2 if is_compact else 4, 2 if is_compact else 4, 0 if is_compact else 2, 2 if is_compact else 4)
	var strip_name: String = "TopThreeStrip" if is_compact else "Podium"
	var row := _UI.hbox(pad, 6 if is_compact else 12, strip_name)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in [0, 1, 2]:
		var r: Dictionary = top[i]
		var rk_val: int = int(r.get("rank", i + 1))
		var is_first: bool = rk_val == 1
		var card_prefix: String = "TopThreeCard_" if is_compact else "Podium_"
		var card := _UI.panel(row, null, "%s%d" % [card_prefix, rk_val])
		var edge_col: Color = Color("#C89B3C") if is_first else (Color("#5B6B7A") if rk_val == 2 else Color("#7A3E24"))
		var bg_col: Color = Color("#F2E4BA") if is_first else Illustrated.PAPER
		var card_sb: StyleBoxFlat = Illustrated.box(bg_col, edge_col, 2 if is_first else 1, 5.0 if is_compact else 8.0, 3)
		card_sb.content_margin_top = 3.0 if is_compact else 6.0
		card_sb.content_margin_bottom = 3.0 if is_compact else 6.0
		var card_h: float = (64.0 if is_first else 62.0) if is_compact else (84.0 if is_first else 78.0)
		_UI.ctl(
			card,
			{
				"sb": card_sb,
				"min": Vector2(0.0, card_h),
				"sfh": Control.SIZE_EXPAND_FILL,
				"sfv": Control.SIZE_SHRINK_END,
				"fm": Control.FOCUS_ALL
			}
		)
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.focus_entered.connect(card.queue_redraw)
		card.focus_exited.connect(card.queue_redraw)
		card.draw.connect(
			func():
				if card.has_focus():
					RosewoodTheme.focus_ring(Illustrated.BRASS, RosewoodTheme.FOCUS_INNER).draw(
						card.get_canvas_item(), Rect2(Vector2.ZERO, card.size)
					)
		)
		var hrow := _UI.hbox(card, 5 if is_compact else 8)
		hrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var medal_tex: Texture2D = _rank_medal_tex(rk_val)
		if medal_tex != null:
			var m_px: float = 22.0 if is_compact else 28.0
			var m_ic: TextureRect = _UI.tex_rect(
				hrow, medal_tex, Vector2(m_px, m_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "PodiumMedal_%d" % rk_val
			)
			m_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			m_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hrow.add_child(
			_framed_podium_portrait(
				r.get("portrait", {}), 44.0 if is_compact else 52.0, _row_realm_index(r, view.get("which", ""))
			)
		)
		var info := _UI.vbox(hrow, 0 if is_compact else 1, "", true)
		info.custom_minimum_size = Vector2.ZERO
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var is_you: bool = bool(r.get("you", false))
		var rname: String = str(r.get("name", ""))
		var pid: String = str(r.get("id", ""))
		var name_text: String = rname + (" (" + _t("ui.rank.you") + ")" if is_you else "")
		var name_btn: Button = _make_name_link(
			name_text,
			12 if is_compact else 14,
			func(): open_requested.emit("person", pid, ""),
			name_text
		)
		name_btn.name = "PodiumName_%d" % rk_val
		name_btn.focus_mode = Control.FOCUS_NONE
		card.gui_input.connect(
			func(ev: InputEvent):
				if ev is InputEventMouseButton:
					var mb := ev as InputEventMouseButton
					if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
						open_requested.emit("person", pid, "")
						card.accept_event()
				elif ev.is_action_pressed(&"ui_accept"):
					open_requested.emit("person", pid, "")
					card.accept_event()
		)
		info.add_child(name_btn)
		var stage_parts: Array = []
		var r_realm: String = Loc.en_realm(str(r.get("realm", "")).strip_edges(), _loc())
		var r_stage: String = Loc.en_realm(str(r.get("stage", "")).strip_edges(), _loc())
		var stage_has_realm: bool = (
			r_realm != ""
			and r_stage != ""
			and (
				r_stage.begins_with(r_realm)
				or TextNorm.fold(r_stage).contains(TextNorm.fold(r_realm))
			)
		)
		if str(view.get("which", "")) == "top" and r_realm != "" and not stage_has_realm:
			stage_parts.append(r_realm)
		if r_stage != "":
			stage_parts.append(r_stage)
		elif r_realm != "" and not stage_parts.has(r_realm):
			stage_parts.append(r_realm)
		var stage_sub_txt: String = " · ".join(stage_parts)
		var tip_parts: Array = stage_parts.duplicate()
		var r_sect_s: String = str(r.get("sect", "")).strip_edges()
		if r_sect_s != "":
			tip_parts.append(r_sect_s)
		var tip_sub_txt: String = " · ".join(tip_parts)
		var sub_disp: String = stage_sub_txt if (is_compact and stage_sub_txt != "") else tip_sub_txt
		if sub_disp != "":
			var sub_lbl := _UI.lbl(info, sub_disp, 11 if is_compact else 12, Illustrated.GILT, false, &"RowLabel", "", true)
			sub_lbl.custom_minimum_size = Vector2.ZERO
			sub_lbl.clip_text = true
			sub_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pw_row := _UI.hbox(info, 2 if is_compact else 4, "", true)
		pw_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pw_ic: Texture2D = UiSymbols.tex("rating")
		if pw_ic != null:
			var pic: TextureRect = _UI.tex_rect(pw_row, pw_ic, Vector2(12 if is_compact else 13, 12 if is_compact else 13))
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rstate: String = str(r.get("state", ""))
		var rpower: float = float(r.get("power", 0.0))
		var pw_val: String = (
			("~" if rstate == "provisional" else "")
			+ HudReadouts.stones_text(rpower)
			+ ((" (" + _t("ui.rank.stale") + ")") if rstate == "stale" else "")
		)
		var pw_disp: String = (
			("~" if rstate == "provisional" else "")
			+ (_compact_power_text(rpower) if is_compact else HudReadouts.stones_text(rpower))
		)
		if rstate == "stale":
			var stale_tex: Texture2D = UiSymbols.tex("sym_time")
			if stale_tex != null:
				var st_px: float = 11.0 if is_compact else 12.0
				var sic: TextureRect = _UI.tex_rect(
					pw_row, stale_tex, Vector2(st_px, st_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "PodiumStaleIcon"
				)
				sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				sic.modulate = Color(1.0, 1.0, 1.0, 0.88)
		var pw_col: Color = STALE_INK if rstate == "stale" else Illustrated.INK
		var pw := _UI.lbl(pw_row, pw_disp, 12 if is_compact else 13, pw_col, false, &"HeadingLabel")
		pw.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		pw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pw.clip_text = false
		pw.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		pw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pw_full: String = "%s %s" % [_t("ui.rank.power"), pw_val]
		card.accessibility_name = "%s, %s, %s" % [_ordinal(rk_val), rname, pw_full]
		TooltipLayer.set_tip(
			card,
			{
				"id": pid,
				"title": "%s · %s" % [_ordinal(rk_val), rname],
				"fact": pw_full,
				"summary": tip_sub_txt if tip_sub_txt != "" else _t("ui.rank.loose_cultivator")
			}
		)


## Styles a realm tab via the R-3 Single Tab-Bar SSOT (`WindowUiHelpers.style_active_tab`) with a crisp 2 px
## antique-brass (#C9A25A) active border when selected.
static func _style_tab_button(b: Button, active: bool) -> void:
	_UI.style_active_tab(b, active, false)
	if active:
		for st in [&"normal", &"pressed"]:
			var sb := b.get_theme_stylebox(st) as StyleBoxFlat
			if sb != null:
				sb.border_color = Illustrated.BRASS
				sb.set_border_width_all(2)


func _ancestor_window_host() -> WindowHost:
	var p: Node = get_parent()
	for _i in 4:
		if p == null:
			return null
		if p is WindowHost:
			return p as WindowHost
		p = p.get_parent()
	return null


func _available_table_width() -> float:
	var compact_thresh: float = float(cfg.get("compact_width", 1500.0))
	var host: WindowHost = _ancestor_window_host()
	if host != null:
		var host_h_margin: float = _HOST_DEFAULT_H_MARGIN_PX
		var psb: StyleBox = host.get_theme_stylebox(&"panel")
		if psb != null:
			var m: float = psb.get_margin(SIDE_LEFT) + psb.get_margin(SIDE_RIGHT)
			if m > 0.0:
				host_h_margin = m
		var parent_w: float = 0.0
		var hp: Node = host.get_parent()
		if hp is Control:
			parent_w = (hp as Control).size.x
		if parent_w <= 0.0 and is_inside_tree():
			parent_w = get_viewport_rect().size.x
		var panel_w: float = 0.0
		if host.widths.has(kind()) and (parent_w >= compact_thresh or compact) and parent_w > 0.0:
			var share: float = float(host.widths.get(kind(), 0.62))
			panel_w = maxf(0.0, parent_w * (share - host.anchor_left) + host.offset_right - host.offset_left)
		elif host.size.x > 120.0:
			panel_w = host.size.x
		elif parent_w > 0.0 and (parent_w >= compact_thresh or compact):
			var share2: float = float(host.widths.get(kind(), 0.62))
			panel_w = maxf(0.0, parent_w * share2 - maxf(0.0, host.offset_left))
		if panel_w > 0.0:
			return maxf(0.0, panel_w - host_h_margin - _TABLE_INNER_CHROME_PX)
	var parent_ctl := get_parent() as Control
	if parent_ctl != null and parent_ctl.size.x > 120.0:
		return maxf(0.0, parent_ctl.size.x - _TABLE_INNER_CHROME_PX)
	if size.x > 120.0 and (parent_ctl != null or not _unparented_auto_sized):
		return maxf(0.0, size.x - _TABLE_INNER_CHROME_PX)
	var vp_w: float = get_viewport_rect().size.x if is_inside_tree() else 0.0
	if not compact and (vp_w <= 0.0 or vp_w < compact_thresh):
		return _DESKTOP_FALLBACK_TABLE_W
	if vp_w > 0.0:
		var share_fb: float = float(Dictionary(cfg.get("widths", {})).get("rankings", 0.62))
		return maxf(0.0, vp_w * share_fb - 16.0 - _HOST_DEFAULT_H_MARGIN_PX - _TABLE_INNER_CHROME_PX)
	return _DESKTOP_FALLBACK_TABLE_W


func _use_separate_realm_col() -> bool:
	return not compact and _available_table_width() >= SEPARATE_REALM_MIN_TABLE_W


func _col_widths() -> Dictionary:
	if compact:
		return {
			"rank": 46,
			"medal": 30,
			"sect": 0,
			"realm": 0,
			"stage": 222,
			"power": 82,
			"change": 54,
			"fights": 44,
			"sep": 6
		}
	if not _use_separate_realm_col():
		return {
			"rank": 46,
			"medal": 36,
			"sect": 144,
			"realm": 0,
			"stage": 204,
			"power": 84,
			"change": 54,
			"fights": 44,
			"sep": 6
		}
	return {
		"rank": 54,
		"medal": 36,
		"sect": 162,
		"realm": 120,
		"stage": 204,
		"power": 114,
		"change": 64,
		"fights": 50,
		"sep": 8
	}


func _column_head() -> void:
	var cw: Dictionary = _col_widths()
	var obs_mode: bool = is_observer_mode()
	var change_hdr: String = (
		_t_opt("ui.rankings.col_change_observer", "Rank Δ") if obs_mode else _t("ui.char.change")
	)
	var h := _UI.hbox(null, int(cw.sep), "ColumnHead", true)
	var cols: Array = [
		["rank", "#", int(cw.rank), false],
		["medal", "", int(cw.medal), false],
		["name", _t("ui.rank.name"), 0, false],
		["sect", _t("ui.map.sect"), int(cw.sect), false],
		["stage", _t("ui.rank.stage"), int(cw.stage), false],
		["power", _t("ui.fight_card.power"), int(cw.power), true],
		["change", change_hdr, int(cw.change), true],
		["fights", _t("ui.rank.fights"), int(cw.fights), true]
	]
	if str(view.get("which", "")) == "top" and _use_separate_realm_col():
		cols.insert(4, ["realm", _t("ui.rank.realm"), int(cw.realm), false])  # full-width desktop Vấn Đỉnh Bảng holds two realms; compact & intermediate desktop embed the realm crest in Stage
	if compact:
		cols.remove_at(3)  # the compact layout drops the Sect column (after #, portrait, Name) (the sect is in the row's tooltip and name)
	for spec in cols:
		var cid: String = str(spec[0])
		var l := _UI.lbl(null, str(spec[1]), 0, null, false, &"RowLabel")
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if bool(spec[3]):
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if cid == "power":
			_attach_right_aligned_lead_icon(l, UiSymbols.tex("rating"), 14.0, 4.0)
		elif cid == "change":
			l.name = "ChangeColumnHead"
			var tip_dict: Dictionary = (
				{
					"title": change_hdr,
					"summary": _t_opt(
						"ui.rankings.col_change_observer_tip",
						"Change since last full rating batch (4 seasons)"
					)
				}
				if obs_mode
				else {
					"title": _t("ui.rank.change_since_last_season"),
					"summary": _t("ui.rank.places_climbed_or_lost_since_the_season_s_re")
				}
			)
			_UI.ctl(l, {"mf": Control.MOUSE_FILTER_STOP, "tip": tip_dict})
		if int(spec[2]) > 0:
			l.custom_minimum_size = Vector2(int(spec[2]), 0)
		else:
			l.custom_minimum_size = Vector2.ZERO
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
	_into.add_child(h)
	_UI.rule(_into, Color(Illustrated.BRASS_DIM, 0.65), 1.0, "ColumnHeadRule")


var _tint_prov: bool = false  # some rows are rated: tint the provisional ones


func _resolve_row_portrait_dict(r: Dictionary, ridx: int) -> Dictionary:
	var raw_pd: Variant = r.get("portrait", {})
	if raw_pd is Dictionary and not (raw_pd as Dictionary).is_empty():
		return raw_pd as Dictionary
	var pid: String = str(r.get("id", "")).strip_edges()
	if pid == "":
		return {}
	if _lazy_portrait_cache.has(pid):
		return _lazy_portrait_cache[pid] as Dictionary
	var resolved: Dictionary = {}
	if portrait_reader.is_valid():
		var rv: Variant = portrait_reader.call(pid)
		if rv is Dictionary and not (rv as Dictionary).is_empty():
			resolved = rv as Dictionary
	if resolved.is_empty():
		var age_v: float = float(r.get("age", 28.0))
		var look_s: String = "youth" if age_v < 24.0 else ("elder" if age_v >= 90.0 else "prime")
		var g_raw: String = str(r.get("gender", r.get("sex", ""))).strip_edges().to_lower()
		var sex_s: String = (
			"f"
			if (g_raw == "f" or g_raw == "female")
			else (
				"m"
				if (g_raw == "m" or g_raw == "male")
				else ("f" if (absi(RngUtils.stable_hash(pid + ":sex")) % 2) == 1 else "m")
			)
		)
		resolved = {
			"id": pid,
			"cast": "",
			"sex": sex_s,
			"look": look_s,
			"dress": "loose",
			"tier": "high" if ridx >= 2 else "low",
			"alive": true,
			"realm": ridx,
			"age": int(age_v),
		}
	_lazy_portrait_cache[pid] = resolved
	return resolved


func _row(r: Dictionary, insert_idx: int = -1) -> Control:
	var cw: Dictionary = _col_widths()
	var h := HBoxContainer.new()
	var rk_val: int = int(r.get("rank", 0))
	var rname: String = str(r.get("name", ""))
	var rsect: String = str(r.get("sect", ""))
	var rstage: String = Loc.en_realm(str(r.get("stage", "")), _loc())
	var rstate: String = str(r.get("state", ""))
	var rpower: float = float(r.get("power", 0.0))
	var rn: int = int(r.get("n", 0))
	h.name = "Rank_%d" % rk_val
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", int(cw.sep))
	var separate_realm: bool = _use_separate_realm_col()
	var tight_cols: bool = compact or not separate_realm
	var you: bool = bool(r.get("you", false))
	if rk_val >= 1 and rk_val <= 3:
		h.add_child(_make_rank_seal(rk_val, "#%d" % rk_val, int(cw.rank), 14 if tight_cols else 16, 12 if tight_cols else 13))
	else:
		_UI.ctl(
			_UI.lbl(h, "%d" % rk_val),
			{
				"min": Vector2(int(cw.rank), 0),
				"sfv": Control.SIZE_SHRINK_CENTER,
				"clip": true,
				"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS
			}
		)
	var ridx: int = _row_realm_index(r, view.get("which", ""))
	var pd: Dictionary = _resolve_row_portrait_dict(r, ridx)
	var med: Control = Illustrated.medallion(PortraitPicker.texture_for(pd), float(cw.medal), false, null, ridx)
	med.name = "RowPortraitMedallion"
	med.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(med)
	var pid: String = str(r.get("id", ""))
	var name_text: String = rname + (" (" + _t("ui.rank.you") + ")" if you else "")
	var name_btn: Button = _make_name_link(name_text, 0, func(): open_requested.emit("person", pid, ""), name_text)
	name_btn.name = "NameLink"
	name_btn.focus_mode = Control.FOCUS_NONE
	var champ_d: Dictionary = Dictionary(r.get("tournament_champion", {}))
	var is_champ: bool = bool(champ_d.get("is_champion", false))
	if is_champ:
		var cbadge: PanelContainer = _make_tournament_champion_badge(champ_d)
		cbadge.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		cbadge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		cbadge.grow_vertical = Control.GROW_DIRECTION_BOTH
		name_btn.add_child(cbadge)
		var reserve_w: float = maxf(86.0, cbadge.get_combined_minimum_size().x + 6.0)
		var pad_sb := StyleBoxEmpty.new()
		pad_sb.content_margin_right = reserve_w
		name_btn.add_theme_stylebox_override(&"normal", pad_sb)
		name_btn.add_theme_stylebox_override(&"hover", pad_sb)
		name_btn.add_theme_stylebox_override(&"pressed", pad_sb)
		name_btn.add_theme_stylebox_override(&"hover_pressed", pad_sb)
		name_btn.add_theme_stylebox_override(&"disabled", pad_sb)
	h.add_child(name_btn)
	var prov: bool = rstate == "provisional"
	var mv_key: String = move_text(r)
	var mv_disp: String = _t_opt("ui.rank.new_short", "new") if mv_key == "new" else mv_key
	var power_full: String = (
		("~" if prov else "")
		+ HudReadouts.stones_text(rpower)
		+ (" (" + _t("ui.rank.stale") + ")" if rstate == "stale" else "")
	)
	var power_disp: String = (
		("~" if prov else "")
		+ (_compact_power_text(rpower) if tight_cols else HudReadouts.stones_text(rpower))
	)
	var cells2: Array = [
		["sect", rsect if rsect != "" else "—", int(cw.sect), false],
		["stage", rstage, int(cw.stage), false],
		["power", power_disp, int(cw.power), true],
		["change", mv_disp, int(cw.change), true],
		["fights", "%d" % rn, int(cw.fights), true]
	]
	var is_top_board: bool = str(view.get("which", "")) == "top"
	if is_top_board and separate_realm:
		cells2.insert(1, ["realm", Loc.en_realm(str(r.get("realm", "")), _loc()), int(cw.realm), false])
	if compact:
		cells2.remove_at(0)
	for cell in cells2:
		var ckind: String = str(cell[0])
		var ctxt: String = str(cell[1])
		var cmin: int = int(cell[2])
		var cright: bool = bool(cell[3])
		if ckind == "power":
			var pl := _UI.lbl(null, ctxt)
			_UI.ctl(
				pl,
				{
					"min": Vector2(cmin, 0),
					"sfv": Control.SIZE_SHRINK_CENTER,
					"clip": true,
					"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS
				}
			)
			pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			pl.autowrap_mode = TextServer.AUTOWRAP_OFF
			if rstate == "stale":
				pl.add_theme_color_override(&"font_color", STALE_INK)
				_attach_right_aligned_lead_icon(
					pl,
					UiSymbols.tex("sym_time"),
					12.0 if tight_cols else 14.0,
					3.0,
					"StaleIcon",
					Color(1.0, 1.0, 1.0, 0.88)
				)
			h.add_child(pl)
			continue
		var l := _UI.lbl(null, ctxt)
		_UI.ctl(
			l,
			{
				"min": Vector2(cmin, 0),
				"sfv": Control.SIZE_SHRINK_CENTER,
				"clip": true,
				"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS
			}
		)
		if cright:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		if ckind == "realm" and ctxt != "":
			var rid_r: String = UiSymbols.realm_id_from_text(ctxt)
			if rid_r != "":
				_attach_label_lead_icon(l, UiSymbols.tex(rid_r), 16.0, 4.0)
		elif ckind == "stage" and is_top_board and not separate_realm:
			var rid_s: String = UiSymbols.realm_id_from_text(str(r.get("realm", "")))
			if rid_s == "":
				rid_s = UiSymbols.realm_id_from_text(ctxt)
			if rid_s == "" and ridx >= 0:
				rid_s = UiSymbols.realm_id(ridx)
			if rid_s != "":
				_attach_label_lead_icon(l, UiSymbols.tex(rid_s), 16.0, 3.0)
		elif ckind == "change":
			if mv_key.begins_with("▲"):
				l.add_theme_color_override(&"font_color", RosewoodTheme.SEMANTIC_GOOD_PAPER)
			elif mv_key.begins_with("▼"):
				l.add_theme_color_override(&"font_color", RosewoodTheme.SEMANTIC_BAD_PAPER)
			elif mv_key == "new":
				l.add_theme_color_override(&"font_color", Illustrated.GILT)
		h.add_child(l)
	if prov and not you and _tint_prov:  # a provisional tint (weak-point review 2026-11-24): an estimate reads as one
		# among rated rows; when nearly everyone is still provisional (a new world) the header says so instead
		h.modulate = Color(1, 1, 1, 0.68)
	h.focus_mode = Control.FOCUS_ALL
	h.focus_entered.connect(h.queue_redraw)
	h.focus_exited.connect(h.queue_redraw)
	h.draw.connect(
		func():
			if h.has_focus():
				RosewoodTheme.focus_ring(Illustrated.INK, RosewoodTheme.FOCUS_INNER).draw(
					h.get_canvas_item(), Rect2(Vector2.ZERO, h.size)
				)
	)
	h.gui_input.connect(
		func(ev: InputEvent):
			if ev.is_action_pressed(&"ui_accept") and h.has_focus():
				open_requested.emit("person", pid, "")
				h.accept_event()
	)
	h.accessibility_name = (
		"%s, %s, %s, %s, %s %s%s%s, %d %s%s"
		% [
			_ordinal(rk_val),
			rname,
			rsect if rsect != "" else _t("ui.rank.no_sect"),
			rstage,
			_t("ui.rank.power"),
			(_t("ui.rank.about") + " ") if prov else "",
			HudReadouts.stones_text(rpower),
			(" (" + _t("ui.rank.stale") + ")") if rstate == "stale" else "",
			rn,
			_t("ui.rank.rated_fights"),
			(", " + _t("ui.rank.you")) if you else ""
		]
	)
	h.accessibility_name += (
		", "
		+ _t("ui.rank.since_last_season")
		+ " "
		+ {"new": _t("ui.rank.new_in_this_list"), "=": _t("ui.rank.no_change"), "—": _t("ui.rank.no_results_yet")}.get(
			mv_key, mv_key.replace("▲", _t("ui.rank.up")).replace("▼", _t("ui.rank.down"))
		)
	)
	var tip_stage: String = rstage.strip_edges()
	var tip_realm: String = Loc.en_realm(str(r.get("realm", "")).strip_edges(), _loc())
	if (
		tip_realm != ""
		and tip_stage != ""
		and not tip_stage.begins_with(tip_realm)
		and not TextNorm.fold(tip_stage).contains(TextNorm.fold(tip_realm))
	):
		tip_stage = "%s · %s" % [tip_realm, tip_stage]
	elif tip_stage == "":
		tip_stage = tip_realm
	var tip_summary: String = (
		_t("ui.rank.provisional_from_realm_and_stage_until_a_pan")
		if prov
		else (_t("ui.rank.stale_the_build_changed_since_the_last_panel") if rstate == "stale" else "")
	)
	if is_champ:
		var champ_note: String = _t_or(
			"ui.rank.champion_row_tip_note",
			"Tournament Champion ({p0} win(s), Renown +{p1})",
			"Quán Quân Đại Hội ({p0} lần thắng, Danh vọng +{p1})",
			{"p0": maxi(1, int(champ_d.get("wins", 1))), "p1": int(champ_d.get("renown", 0))}
		)
		tip_summary = champ_note if tip_summary == "" else (champ_note + " · " + tip_summary)
	TooltipLayer.set_tip(
		h,
		{
			"id": pid,
			"title": rname + ((" · " + rsect) if rsect != "" else ""),
			"fact":
			(
				((tip_stage + " · ") if tip_stage != "" else "")
				+ "%s %s · %s"
				% [
					_t("ui.rank.power"),
					power_full,
					_t(
						"ui.rank.rating_base_offset",
						{
							"p0": "%.1f" % (float(r.get("rating", rpower))),
							"p1": "%.1f" % (float(r.get("base", rpower))),
							"p2": "%+.1f" % (float(r.get("offset", 0.0)))
						}
					)
				]
			),
			"summary": tip_summary
		}
	)
	var added_node: Control = h
	if you:
		var frame := PanelContainer.new()
		var fsb := Illustrated.box(Color("#EFE2BE"), Illustrated.BRASS, 2, 0.0, 3)
		fsb.content_margin_top = 3.0
		fsb.content_margin_bottom = 3.0
		fsb.expand_margin_left = 4.0
		fsb.expand_margin_right = 4.0
		frame.add_theme_stylebox_override("panel", fsb)
		frame.name = h.name
		h.name = "RankYou"
		frame.add_child(h)
		_into.add_child(frame)
		added_node = frame
		_me_row = h
	else:
		_into.add_child(h)
	if insert_idx >= 0 and insert_idx < _into.get_child_count() - 1:
		_into.move_child(added_node, insert_idx)
	_rows_by_rank[rk_val] = h
	return h


func _build_sect_hegemony_board(g: VBoxContainer, heg: Dictionary, q: String) -> void:
	_into = Illustrated.inset(g, "")
	_into.add_theme_constant_override("separation", 3 if compact else 5)
	var rows: Array = Array(heg.get("rows", []))
	var head := _UI.hbox(_into, 6 if compact else 8, "SectHegemonyColumnHead", true)
	var obs_heg: bool = is_observer_mode()
	var heg_delta_lbl: String = _t_opt("ui.rankings.col_change_observer", "Rank Δ") if obs_heg else "Δ"
	var cols: Array = [
		["#", 44 if compact else 50, false],
		[heg_delta_lbl, 48 if compact else 56, true],
		[_t("ui.map.sect"), 0, false],
		[_t_or("ui.rank.hegemony_col_tier", "Tier", "Cấp"), 64 if compact else 76, false],
		[_t_or("ui.rank.hegemony_col_provinces", "Prov.", "Châu"), 46 if compact else 54, true],
		[_t("ui.fight_card.power"), 76 if compact else 92, true],
		[_t_or("ui.rank.hegemony_col_treasury", "Treasury", "Ngân khố"), 76 if compact else 92, true],
		[_t_or("ui.rank.hegemony_col_champions", "Champs", "Quán Quân"), 56 if compact else 68, true],
	]
	if compact:
		cols.remove_at(6)  # keep Treasury in tooltip on compact widths
	for spec in cols:
		var cl := _UI.lbl(null, str(spec[0]), 12 if compact else 0, null, false, &"RowLabel")
		cl.clip_text = true
		cl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if bool(spec[2]):
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		if str(spec[0]) == heg_delta_lbl and obs_heg:
			cl.name = "SectHegemonyChangeHead"
			_UI.ctl(
				cl,
				{
					"mf": Control.MOUSE_FILTER_STOP,
					"tip": {
						"title": heg_delta_lbl,
						"summary": _t_opt(
							"ui.rankings.col_change_observer_tip",
							"Change since last full rating batch (4 seasons)"
						),
					}
				}
			)
		if int(spec[1]) > 0:
			cl.custom_minimum_size = Vector2(int(spec[1]), 0)
		else:
			cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(cl)
	_UI.rule(_into, Color(Illustrated.BRASS_DIM, 0.65), 1.0, "SectHegemonyColumnRule")

	var filtered: Array = rows
	if q != "":
		filtered = rows.filter(
			func(raw_s):
				if not (raw_s is Dictionary):
					return false
				var sd: Dictionary = raw_s as Dictionary
				var hay: String = TextNorm.fold(
					"%s %s %s" % [str(sd.get("name", "")), str(sd.get("leader_name", "")), str(sd.get("doctrine", ""))]
				)
				return hay.contains(q)
		)
		_count.text = _t("ui.codex.matches", {"p0": filtered.size()})
	else:
		_count.text = ""
	_count.visible = _count.text != ""
	if filtered.is_empty():
		line(_t_or("ui.rank.hegemony_empty", "No active sects ranked.", "Chưa có tông môn nào trên bảng."), _into)
		return
	for raw_s in filtered:
		if raw_s is Dictionary:
			_sect_hegemony_row(raw_s as Dictionary)


func _sect_hegemony_row(srow: Dictionary) -> Control:
	var sid: String = str(srow.get("id", ""))
	var sname: String = str(srow.get("name", sid))
	var rk_val: int = int(srow.get("rank", 0))
	var delta_val: int = int(srow.get("rank_delta", 0))
	var tier_lbl: String = _sect_tier_label(str(srow.get("kind", "minor")), int(srow.get("tier", 1)))
	var prov_n: int = int(srow.get("provinces", 0))
	var power_v: float = float(srow.get("power", 0.0))
	var treas_v: float = float(srow.get("treasury", 0.0))
	var at_war: bool = bool(srow.get("at_war", false))
	var war_cnt: int = int(srow.get("war_count", Array(srow.get("active_wars", [])).size()))
	var champ_cnt: int = int(srow.get("champion_count", 0))
	var is_mine: bool = bool(srow.get("is_player_sect", false))

	var h := HBoxContainer.new()
	h.name = "SectHegemonyRow_" + (sid if sid != "" else str(rk_val))
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 6 if compact else 8)

	if rk_val >= 1 and rk_val <= 3:
		h.add_child(_make_rank_seal(rk_val, "#%d" % rk_val, 44 if compact else 50, 14 if compact else 16, 12 if compact else 13))
	else:
		_UI.ctl(
			_UI.lbl(h, "%d" % rk_val),
			{"min": Vector2(44 if compact else 50, 0), "sfv": Control.SIZE_SHRINK_CENTER}
		)

	var delta_avail: bool = bool(
		srow.get("rank_delta_available", int(srow.get("prev_rank", 0)) > 0 or delta_val != 0)
	)
	var dtxt: String = _hegemony_delta_text(delta_val, delta_avail)
	var dlbl := _UI.lbl(h, dtxt, 12 if compact else 0, null, false, &"RowLabel", "RankDeltaLabel")
	dlbl.custom_minimum_size = Vector2(42 if compact else 48, 0)
	dlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	dlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if delta_avail and delta_val > 0:
		dlbl.add_theme_color_override(&"font_color", RosewoodTheme.SEMANTIC_GOOD_PAPER)
	elif delta_avail and delta_val < 0:
		dlbl.add_theme_color_override(&"font_color", RosewoodTheme.SEMANTIC_BAD_PAPER)

	var name_box := _UI.hbox(h, 5, "SectNameCell", true)
	name_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sbtn: Button = _make_name_link(
		sname + (" (" + _t("ui.rank.you") + ")" if is_mine else ""),
		0,
		func(): open_requested.emit("sect", sid, ""),
		sname
	)
	sbtn.name = "SectNameLink"
	sbtn.focus_mode = Control.FOCUS_NONE
	name_box.add_child(sbtn)
	if at_war:
		var war_pill := _UI.panel(
			name_box,
			_UI.sb(Color("#6E1E16"), Color("#E07C5A"), 1, 3, 5.0, 1.0),
			"SectWarBadge_" + sid
		)
		war_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		war_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var war_txt: String = (
			_t_or("ui.rank.hegemony_war_badge_n", "War ×{p0}", "Chiến ×{p0}", {"p0": war_cnt})
			if war_cnt > 1
			else _t_or("ui.rank.hegemony_war_badge", "At War", "Đang Chiến")
		)
		var wlbl := _UI.lbl(war_pill, war_txt, 11, Illustrated.BONE, false, &"WoodLabel")
		wlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var tier_l := _UI.lbl(h, tier_lbl, 12 if compact else 0)
	tier_l.custom_minimum_size = Vector2(64 if compact else 76, 0)
	tier_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tier_l.clip_text = true
	tier_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var prov_l := _UI.lbl(h, str(prov_n), 12 if compact else 0)
	prov_l.custom_minimum_size = Vector2(46 if compact else 54, 0)
	prov_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	prov_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var pwr_l := _UI.lbl(h, _compact_power_text(power_v) if compact else HudReadouts.stones_text(power_v), 12 if compact else 0)
	pwr_l.custom_minimum_size = Vector2(76 if compact else 92, 0)
	pwr_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pwr_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	if not compact:
		var tr_l := _UI.lbl(h, HudReadouts.stones_text(treas_v), 0)
		tr_l.custom_minimum_size = Vector2(92, 0)
		tr_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tr_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var ch_box := _UI.hbox(h, 3, "SectChampionsCell")
	ch_box.custom_minimum_size = Vector2(56 if compact else 68, 0)
	ch_box.alignment = BoxContainer.ALIGNMENT_END
	ch_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if champ_cnt > 0:
		var cpill := _UI.panel(
			ch_box,
			_UI.sb(CHAMPION_GOLD_BG, CHAMPION_GOLD_RIM, 1, 3, 5.0, 1.0),
			"SectChampionCountBadge_" + sid
		)
		cpill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var cprow := _UI.hbox(cpill, 2)
		var ct: Texture2D = UiSymbols.tex("badge_star_dao")
		if ct != null:
			var cic := _UI.tex_rect(cprow, ct, Vector2(11, 11))
			cic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.lbl(cprow, str(champ_cnt), 11, CHAMPION_GOLD_TEXT, false, &"WoodLabel")
	else:
		_UI.lbl(ch_box, "0", 12 if compact else 0, Color(Illustrated.INK, 0.55))

	var war_opps: PackedStringArray = PackedStringArray()
	for raw_w in Array(srow.get("active_wars", [])):
		if raw_w is Dictionary:
			war_opps.append(str((raw_w as Dictionary).get("opponent_name", "")))
	var champ_names: PackedStringArray = PackedStringArray()
	for raw_ch in Array(srow.get("champions", [])):
		if raw_ch is Dictionary:
			champ_names.append(str((raw_ch as Dictionary).get("name", "")))
	var sum_bits: PackedStringArray = PackedStringArray()
	if str(srow.get("leader_name", "")) != "":
		sum_bits.append("%s: %s" % [_t_or("ui.rank.hegemony_leader", "Head", "Tông Chủ"), str(srow.get("leader_name", ""))])
	sum_bits.append("%s: %s" % [_t_or("ui.rank.hegemony_col_treasury", "Treasury", "Ngân khố"), HudReadouts.stones_text(treas_v)])
	if not war_opps.is_empty():
		sum_bits.append("%s: %s" % [_t_or("ui.rank.hegemony_at_war_with", "Wars", "Đang giao chiến"), ", ".join(war_opps)])
	if not champ_names.is_empty():
		sum_bits.append("%s: %s" % [_t_or("ui.rank.hegemony_champions_list", "Champions", "Quán Quân"), ", ".join(champ_names)])
	TooltipLayer.set_tip(
		h,
		{
			"id": "hegemony_" + sid,
			"title": "#%d %s (%s)" % [rk_val, sname, tier_lbl],
			"fact": "%s %s · %d %s · %s" % [
				_t("ui.fight_card.power"),
				HudReadouts.stones_text(power_v),
				prov_n,
				_t_or("ui.rank.hegemony_col_provinces", "Prov.", "Châu"),
				dtxt,
			],
			"summary": " · ".join(sum_bits),
		}
	)

	h.focus_mode = Control.FOCUS_ALL
	h.gui_input.connect(
		func(ev: InputEvent):
			if ev.is_action_pressed(&"ui_accept") and h.has_focus():
				open_requested.emit("sect", sid, "")
				h.accept_event()
	)
	if is_mine:
		var frame := PanelContainer.new()
		var fsb := Illustrated.box(Color("#EFE2BE"), Illustrated.BRASS, 2, 0.0, 3)
		fsb.content_margin_top = 3.0
		fsb.content_margin_bottom = 3.0
		frame.add_theme_stylebox_override("panel", fsb)
		frame.name = h.name
		h.name = "SectHegemonyYou"
		frame.add_child(h)
		_into.add_child(frame)
		_me_row = h
	else:
		_into.add_child(h)
	_rows_by_rank[rk_val] = h
	return h


## The Change cell of row [param r]: ▲N climbed, ▼N fell, "=" held, "new" entered the list, "—" before any results.
static func move_text(r: Dictionary) -> String:
	if bool(r.get("new", false)):
		return "new"
	var m: int = int(r.get("move", 0))
	if m > 0:
		return "▲%d" % m
	if m < 0:
		return "▼%d" % -m
	return "=" if bool(r.get("has_prev", false)) else "—"


func _gap(a: int, b: int, rows: Array) -> void:
	var key: String = "%d-%d" % [a, b]
	var shown_cnt: int = int(_expanded_gaps.get(key, 0))
	if shown_cnt > 0:
		var total_gap: int = b - a + 1
		var limit: int = mini(total_gap, shown_cnt)
		for idx in limit:
			var rk: int = a + idx
			if rk - 1 >= 0 and rk - 1 < rows.size():
				_row(rows[rk - 1])
		if limit < total_gap:
			var rem: int = total_gap - limit
			var more_g := _UI.btn(
				_into,
				"  …  " + _t_opt("ui.rank.show_more", "Show more… (%d remaining)" % rem, {"p0": rem}),
				_open_gap.bind(key),
				"GapMore_" + key
			)
			more_g.flat = true
			more_g.alignment = HORIZONTAL_ALIGNMENT_LEFT
			more_g.focus_mode = Control.FOCUS_ALL
			_gap_meta[key] = {"a": a, "b": b, "btn": more_g}
		return
	var g := _UI.btn(
		_into,
		"  …  " + _t("ui.rank.ranks_people_show", {"p0": a, "p1": b, "p2": b - a + 1}),
		_open_gap.bind(key),
		"Gap_" + key
	)
	g.flat = true
	g.alignment = HORIZONTAL_ALIGNMENT_LEFT
	g.focus_mode = Control.FOCUS_ALL
	_gap_meta[key] = {"a": a, "b": b, "btn": g}


func _jump_me() -> void:
	if (_me_row == null or not is_instance_valid(_me_row)) and is_instance_valid(_search) and _search.text != "":
		_search.text = ""
		_search_limit = SEARCH_PAGE_SIZE
		_rebuild(false)
	if _me_row != null and is_instance_valid(_me_row):
		_scroll_to(_me_row)
		_scroll_to.call_deferred(_me_row)
		_me_row.grab_focus()


func _open_gap(key: String) -> void:
	if _into == null or not is_instance_valid(_into) or not _gap_meta.has(key):
		_expanded_gaps[key] = int(_expanded_gaps.get(key, 0)) + GAP_PAGE_SIZE
		_rebuild()
		return
	var meta: Dictionary = Dictionary(_gap_meta[key])
	var a: int = int(meta.get("a", 0))
	var b: int = int(meta.get("b", -1))
	var btn: Button = meta.get("btn", null) as Button
	var rows: Array = Array(view.get("rows", []))
	var total_gap: int = maxi(0, b - a + 1)
	var prev_shown: int = mini(total_gap, int(_expanded_gaps.get(key, 0)))
	var next_shown: int = mini(total_gap, prev_shown + GAP_PAGE_SIZE)
	_expanded_gaps[key] = next_shown
	var insert_at: int = (
		btn.get_index()
		if (btn != null and is_instance_valid(btn) and btn.get_parent() == _into)
		else _into.get_child_count()
	)
	var first_new_row: Control = null
	for idx in range(prev_shown, next_shown):
		var rk: int = a + idx
		if rk - 1 >= 0 and rk - 1 < rows.size():
			var row_ctl: Control = _row(rows[rk - 1], insert_at)
			insert_at += 1
			if first_new_row == null:
				first_new_row = row_ctl
	if next_shown < total_gap:
		var rem: int = total_gap - next_shown
		if btn != null and is_instance_valid(btn):
			btn.name = "GapMore_" + key
			btn.text = "  …  " + _t_opt("ui.rank.show_more", "Show more… (%d remaining)" % rem, {"p0": rem})
			btn.focus_mode = Control.FOCUS_ALL
	else:
		if btn != null and is_instance_valid(btn):
			if btn.get_parent() == _into:
				_into.remove_child(btn)
			btn.queue_free()
		_gap_meta.erase(key)
	_UI.sync_scroll_fade(scroll)
	_focus_and_reveal(first_new_row)


func _show_more_search() -> void:
	if _into == null or not is_instance_valid(_into) or _search_hits.is_empty():
		_search_limit += SEARCH_PAGE_SIZE
		_rebuild()
		return
	var total_hits: int = _search_hits.size()
	var start_i: int = mini(total_hits, _search_shown)
	var end_i: int = mini(total_hits, start_i + SEARCH_PAGE_SIZE)
	_search_limit = maxi(_search_limit + SEARCH_PAGE_SIZE, end_i)
	var insert_at: int = (
		_search_more_btn.get_index()
		if (_search_more_btn != null and is_instance_valid(_search_more_btn) and _search_more_btn.get_parent() == _into)
		else _into.get_child_count()
	)
	var first_new_row: Control = null
	for i in range(start_i, end_i):
		var row_ctl: Control = _row(_search_hits[i], insert_at)
		insert_at += 1
		if first_new_row == null:
			first_new_row = row_ctl
	_search_shown = end_i
	if _search_shown < total_hits:
		var rem: int = total_hits - _search_shown
		if _search_more_btn != null and is_instance_valid(_search_more_btn):
			_search_more_btn.text = "  …  " + _t_opt("ui.rank.show_more", "Show more… (%d remaining)" % rem, {"p0": rem})
	else:
		if _search_more_btn != null and is_instance_valid(_search_more_btn):
			if _search_more_btn.get_parent() == _into:
				_into.remove_child(_search_more_btn)
			_search_more_btn.queue_free()
		_search_more_btn = null
	_UI.sync_scroll_fade(scroll)
	_focus_and_reveal(first_new_row)


func _on_search(_text: String) -> void:
	_search_limit = SEARCH_PAGE_SIZE
	_rebuild()
	_search.grab_focus()
	_search.caret_column = _search.text.length()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.is_pressed() and not ke.is_echo() and ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			_search.grab_focus()
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if (
			get_parent() is Control
			and not view.is_empty()
			and is_visible_in_tree()
			and _use_separate_realm_col() != _built_separate_realm
		):
			_rebuild.call_deferred(true)
	elif what == NOTIFICATION_PREDELETE:
		for c in [_search, _count]:
			if is_instance_valid(c) and c.get_parent() == null:
				c.free()
