class_name TribulationScreen
extends GameWindow
## Full-screen Heavenly Tribulation (Thiên Kiếp) flow UI (design/gdd/thien-kiep.md, AC-TK-80..83).
##
## Strictly read-only (ADR-0006): reads only the view Dictionary snapshot passed to [method show_view]
## (from [method GameQuery.tribulation_preview] or [method GameQuery.tribulation_result]) and never
## accesses or mutates [GameSession]. Emits clean signals for actions, replay handoff, and navigation.
## Every tooltip uses [TooltipLayer.set_tip] (ADR-0005, zero built-in tooltip_text).
##
## Two modes (auto-detected from [member view]):
## - **Confirmation mode** ([code]mode == "confirm"[/code] or a preview snapshot with [code]pool[/code]
##   and no [code]waves[/code]): shows breakthrough odds, high-stakes warning, [code]wave_count[/code],
##   full boss pool profiles & draw weights, player setup summary, and escape-art warning when slotted.
##   Never reveals any pre-rolled draw (AC-TK-80, AC-TK-81).
## - **Wave progression & result mode** ([code]mode == "result"[/code] or a result snapshot with
##   [code]waves[/code]): displays ordered wave headers ([code]Wave k / N — <Boss> | Start HP X% · Qi Y%[/code];
##   AC-TK-82), fight summary (ending, duration, HP/Qi left, deciding layer), [code]Watch Fight[/code]
##   handoff signal for [FightScreen], and survival buff ([code]tribulation_tempered[/code] 60 W) plus
##   selectable reward choice cards, or a failure summary naming the fatal wave and boss (AC-TK-83).

## Player pressed "Watch Fight" on wave [param wave_index] (0-based); [param fight_data] carries the
## wave's replay payload for [FightScreen].

signal watch_fight_requested(wave_index: int, fight_data: Dictionary)
## Player backed out of the attempt confirmation view.
signal confirm_cancelled
## Player pressed Continue on the final result view ([param survived] is true on survival, false on death).
signal continue_requested(survived: bool)

const MODE_CONFIRM := "confirm"
const MODE_RESULT := "result"

const THREAT_LABELS := {"body": "Body (Physical)", "qi": "Qi (Elemental)", "soul": "Soul"}

const DECIDING_LAYER_LABELS := {0: "Body (Physical)", 1: "Qi (Elemental)", 2: "Soul", 3: "Fatigue", -1: "None / Draw"}

const ENDING_LABELS := {
	"knockout": "Knockout", "draw": "Draw", "flight": "Flight", "time": "Time / Fatigue", "error": "Error"
}

## When true, waves reveal one at a time with Next Wave / View Final Result controls.
## Defaults to false (all waves and the outcome render immediately) unless [code]view.step_mode[/code] is true.
var step_mode: bool = false

var _last_tk_id: int = -1
var _revealed_count: int = 0
var _final_shown: bool = true
var _primary_focus: Control = null


## Window kind identifier for FullScreenHost routing (`"tribulation"`).
func kind() -> String:
	return "tribulation"


## Preferred parchment column width (`900` compact, `1360` widescreen).
func column_width() -> int:
	return 900 if compact else 1360


## Localized title reflecting confirm vs survived/ended Heavenly Tribulation state.
func window_title(v: Dictionary) -> String:
	if _detect_mode(v) == MODE_CONFIRM:
		return _t("ui.trib.heavenly_tribulation_thien_kiep_attempt_conf")
	if bool(v.get("survived", false)):
		return _t("ui.trib.heavenly_tribulation_thien_kiep_survived")
	if v.has("waves"):
		return _t("ui.trib.heavenly_tribulation_thien_kiep_result")
	return _t("ui.char.heavenly_tribulation_thien_kiep")


## Returns the primary focus target on the tribulation screen.
func first_focus() -> Control:
	if _primary_focus != null and is_instance_valid(_primary_focus):
		return _primary_focus
	var base: Control = super.first_focus()
	if base != null:
		return base
	return self


## Returns the active mode ("confirm" or "result") for the current [member view].
func active_mode() -> String:
	return _detect_mode(view)


## Number of waves currently revealed in result mode (for tests and step-by-step pacing).
func revealed_count() -> int:
	return _revealed_count


## True when the final outcome block (survival buff + rewards, or failure summary) is visible.
func showing_final() -> bool:
	return _final_shown


## Reveals the next wave in step-by-step mode, or reveals the final outcome once all waves are visible.
func reveal_next_wave() -> void:
	var waves: Array = Array(view.get("waves", []))
	if _revealed_count < waves.size():
		_revealed_count += 1
	else:
		_final_shown = true
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


## Reveals every wave and the final outcome immediately.
func reveal_all_waves() -> void:
	var waves: Array = Array(view.get("waves", []))
	_revealed_count = waves.size()
	_final_shown = true
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


## Clears cross-session tribulation wave-reveal progress and focus state on Load / New Game.
func reset_session() -> void:
	_last_tk_id = -1
	_revealed_count = 0
	_final_shown = true
	_primary_focus = null
	super.reset_session()


## Renders the Heavenly Tribulation confirm or wave-result view from [param v].
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var mode: String = _detect_mode(v)
	if mode == MODE_RESULT:
		var tk_id: int = int(v.get("tribulation_id", -1))
		var waves: Array = Array(v.get("waves", []))
		var use_step: bool = step_mode or bool(v.get("step_mode", false))
		var is_new_run: bool = (tk_id != _last_tk_id) or (tk_id == -1 and _revealed_count == 0)
		if is_new_run:
			_last_tk_id = tk_id
			if use_step and not waves.is_empty():
				_revealed_count = 1
				_final_shown = false
			else:
				_revealed_count = waves.size()
				_final_shown = true
		elif not use_step:
			_revealed_count = waves.size()
			_final_shown = true
	else:
		_last_tk_id = -1
		_revealed_count = 0
		_final_shown = true
	super.show_view(v, section, is_locked)


## Refreshes localized tribulation headers, wave cards, and rewards in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Formats a share (0..1) cleanly: whole percentages as "100%", fractional as "43.8%".
static func format_pct(share: float) -> String:
	var pct: float = clampf(share, 0.0, 1.0) * 100.0
	if absf(pct - roundf(pct)) < 0.05:
		return "%d%%" % int(roundf(pct))
	return "%.1f%%" % pct


## Canonical wave header (AC-TK-82): "Wave k / N — <Boss> | Start HP X% · Qi Y%".
static func format_wave_header(w: Dictionary, wave_count: int) -> String:
	var k: int = int(w.get("wave", 1))
	var n: int = maxi(wave_count, k)
	var bname: String = str(w.get("boss_name", w.get("boss_id", "?")))
	var hp_s: String = format_pct(float(w.get("start_h", 1.0)))
	var qi_s: String = format_pct(float(w.get("start_q", 1.0)))
	return "Wave %d / %d — %s | Start HP %s · Qi %s" % [k, n, bname, hp_s, qi_s]


## Human-readable deciding layer name for [member FightResult.deciding_layer].
static func deciding_layer_label(layer: int) -> String:
	return str(DECIDING_LAYER_LABELS.get(layer, "Layer %d" % layer))


## Human-readable ending name.
static func ending_label(ending: String) -> String:
	return str(ENDING_LABELS.get(ending, ending.capitalize()))


## Formats one tempered-buff stat modifier dictionary ({stat, value}) for display.
static func format_mod_line(m: Dictionary) -> String:
	var stat: String = str(m.get("stat", ""))
	var val: float = float(m.get("value", 0.0))
	var is_pct: bool = stat.ends_with("_pct")
	var num_s: String = ("%+d" % int(roundf(val))) if absf(val - roundf(val)) < 0.01 else ("%+.1f" % val)
	var suffix: String = "%" if is_pct else ""
	var label: String = stat.trim_suffix("_pct").replace("_", " ").capitalize()
	return "%s%s %s (%s)" % [num_s, suffix, label, stat]


func _build() -> void:
	_primary_focus = null
	if view.is_empty():
		line(_t("ui.trib.no_heavenly_tribulation_data_to_show"))
		return
	var mode: String = _detect_mode(view)
	var g: VBoxContainer = Illustrated.ground(body)
	if mode == MODE_CONFIRM:
		_build_confirmation(view, g)
	else:
		_build_result(view, g)


static func _detect_mode(v: Dictionary) -> String:
	var explicit: String = str(v.get("mode", ""))
	if explicit == MODE_CONFIRM or explicit == MODE_RESULT:
		return explicit
	if v.has("waves") and v.get("waves") is Array:
		return MODE_RESULT
	return MODE_CONFIRM


# --- Attempt Confirmation View (AC-TK-80, AC-TK-81) -------------------------------------------------------------


func _build_confirmation(v: Dictionary, g: VBoxContainer) -> void:
	var prev: Dictionary = v.get("preview", v) if v.get("preview") is Dictionary else v
	var wave_count: int = int(prev.get("wave_count", v.get("wave_count", 3)))
	var from_realm: String = str(prev.get("from_realm", ""))
	var to_realm: String = str(prev.get("to_realm", ""))
	var has_escape: bool = bool(prev.get("has_escape_art", false))
	var escape_warn: String = str(prev.get("escape_warning", ""))
	if has_escape and escape_warn == "":
		escape_warn = _t("ui.char.escape_arts_cannot_flee_a_heavenly_tribulati")

	# Sticky header
	_UI.lbl(
		header,
		_t("ui.trib.heavenly_tribulation_thien_kiep_waves", {"p0": wave_count}),
		0,
		null,
		false,
		&"HeadingLabel",
		"ConfirmTitle"
	)
	var hsub := Label.new()
	var step_text: String = (
		"%s → %s · " % [from_realm.replace("_", " ").capitalize(), to_realm.replace("_", " ").capitalize()]
		if (from_realm != "" and to_realm != "")
		else ""
	)
	hsub.text = step_text + _t("ui.trib.foreseen_no_healing_between_waves_boss_draw")
	hsub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(hsub)

	# High-stakes warning banner
	var warn_box := _UI.panel(
		g, Illustrated.box(Illustrated.CINNABAR, Illustrated.BRASS, 2, 10.0, 3), "TribulationWarningBanner", true
	)
	var wcol := _UI.vbox(warn_box, 4)
	_UI.lbl(wcol, _t("ui.trib.high_stakes_warning_heavenly_tribulation"), 0, Illustrated.BONE, false, &"TitleLabel")
	_UI.wlbl(
		wcol,
		_t("ui.trib.if_your_breakthrough_roll_succeeds_you_immed", {"p0": wave_count, "p1": wave_count}),
		0,
		Illustrated.BONE
	)
	TooltipLayer.set_tip(
		warn_box,
		{
			"title": _t("ui.trib.heavenly_tribulation_rules"),
			"fact": _t("ui.trib.waves_foreseen_death_on_failure", {"p0": wave_count}),
			"summary": _t("ui.trib.only_a_knockout_win_clears_a_wave_draw_time")
		}
	)

	# Escape-art warning (AC-TK-81)
	if has_escape:
		var esc_box := _UI.panel(
			g, Illustrated.box(Color("#4A1416"), Color("#E6A94C"), 2, 10.0, 3), "EscapeArtWarning", true
		)
		var esc_lbl := _UI.wlbl(esc_box, "[!] " + escape_warn, 0, Color("#FFD98A"), &"", "EscapeArtWarningLabel")
		_UI.ctl(
			esc_box,
			{
				"fm": Control.FOCUS_ALL,
				"a11y": esc_lbl.text,
				"tip":
				{
					"title": _t("ui.trib.slotted_escape_art_warning"),
					"fact": _t("ui.trib.wasted_slot_in_tribulation"),
					"summary": _t("ui.trib.a_successful_flight_fails_the_heavenly_tribu")
				}
			}
		)

	# Odds + Setup side by side
	var top_grid: GridContainer = Illustrated.grid(g, 1 if compact else 2, 10)
	_build_odds_inset(v, prev, wave_count, top_grid)
	_build_setup_inset(Dictionary(prev.get("setup", {})), top_grid)

	# Full Boss Pool (AC-TK-80: full profile & draw weight, NEVER any pre-rolled draw)
	_build_boss_pool_inset(Array(prev.get("pool", [])), wave_count, g)

	# Action bar
	var confirm_bare: bool = bool(v.get("confirm_bare", false))
	var use_talisman: bool = bool(v.get("use_talisman", true))
	var burn_life: bool = bool(v.get("burn_life", false))
	var confirm_btn: Button = action_button(
		_t("ui.trib.confirm_attempt"), "breakthrough", [confirm_bare, use_talisman, burn_life], bar
	)
	confirm_btn.name = "ConfirmAttempt"
	confirm_btn.theme_type_variation = &"CommitButton"
	_UI.ctl(
		confirm_btn,
		{
			"a11y": _t("ui.trib.confirm_heavenly_tribulation_breakthrough_at", {"p0": wave_count}),
			"tip":
			{
				"title": _t("ui.trib.confirm_attempt"),
				"fact": _t("ui.trib.commits_your_current_setup"),
				"summary": _t("ui.trib.rolls_the_breakthrough_and_on_success_runs_a", {"p0": wave_count})
			}
		}
	)
	_primary_focus = confirm_btn
	var prep_btn: Button = bar_open(_t("ui.trib.prepare_combat"), "character", "", "combat")
	prep_btn.name = "PrepareCombat"
	TooltipLayer.set_tip(prep_btn, _t("ui.trib.adjust_your_formation_arts_and_equipment_bef"))
	var back_btn := _UI.btn(
		bar,
		_t("ui.trib.back_out"),
		func(): confirm_cancelled.emit(),
		"BackOut",
		&"",
		Vector2.ZERO,
		_t("ui.trib.cancel_without_attempting_the_breakthrough")
	)
	back_btn.accessibility_name = _t("ui.trib.back_out_of_attempt_confirmation")


func _build_odds_inset(v: Dictionary, prev: Dictionary, wave_count: int, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "odds", _t("ui.trib.attempt_odds"))
	box.name = "OddsSummary"
	var chance: float = float(v.get("chance", prev.get("chance", -1.0)))
	if chance >= 0.0:
		var pct: float = chance * 100.0 if chance <= 1.0 else chance
		row(
			_t("ui.trib.pill_roll_chance"),
			"%.1f %%" % pct,
			breakdown_tip(_t("ui.char.breakthrough_chance"), v.get("breakthrough_breakdown", {})),
			box
		)
	else:
		row(_t("ui.trib.pill_roll_chance"), _t("ui.trib.see_bottleneck_sheet"), null, box)
	if v.has("backlash"):
		row(_t("ui.trib.qi_deviation_if_roll_fails"), "%.0f %%" % float(v.get("backlash", 0.0)), null, box)
	var pill_name: String = str(v.get("pill", ""))
	if pill_name != "":
		var pq: int = int(v.get("pill_quality", -1))
		row(
			_t("ui.focus.breakthrough_pill"), ("%s (quality %d)" % [pill_name, pq]) if pq >= 0 else pill_name, null, box
		)
	elif v.has("pill"):
		row(_t("ui.focus.breakthrough_pill"), _t("ui.trib.none_held_bare_attempt"), null, box)
	if v.has("talisman"):
		row(_t("ui.trib.breakthrough_talisman"), str(v.get("talisman", "none")), null, box)
	row(
		_t("ui.trib.tribulation_waves"),
		_t("ui.trib.consecutive_boss_waves", {"p0": wave_count}),
		{
			"title": _t("ui.trib.wave_count"),
			"fact": "%d" % wave_count,
			"summary": _t("ui.trib.distinct_bosses_drawn_weighted_without_repla")
		},
		box
	)
	var draw_note: Label = line(_t("ui.trib.boss_draw_is_sealed_until_each_wave_starts_n"), box)
	draw_note.name = "DrawHiddenNote"
	draw_note.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))


func _build_setup_inset(setup: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "setup", _t("ui.trib.your_setup_locked_on_confirm"))
	box.name = "SetupSummary"
	if setup.is_empty():
		line(_t("ui.trib.current_character_build_and_equipment"), box)
		return
	var rlabel: String = str(setup.get("realm_label", ""))
	if rlabel != "":
		row(
			_t("ui.trib.fighting_as"),
			rlabel,
			{
				"title": _t("ui.trib.pre_breakthrough_realm"),
				"summary": _t("ui.trib.you_fight_every_wave_at_your_pre_breakthroug")
			},
			box
		)
	row(_t("ui.trib.starting_vitality"), format_pct(float(setup.get("vitality", 1.0))), null, box)
	var diag_id: String = str(setup.get("diagram_id", ""))
	row(_t("ui.trib.formation"), diag_id if diag_id != "" else _t("ui.fight.plain_row"), null, box)
	var ptags: Array = Array(setup.get("place_tags", []))
	var tag_strs: PackedStringArray = []
	for pt in ptags:
		tag_strs.append(str(pt))
	if not tag_strs.has("tribulation"):
		tag_strs.append("tribulation")
	row(_t("ui.trib.ground_tags"), ", ".join(tag_strs), null, box)
	var arts: Array = Array(setup.get("arts", []))
	row(
		_t("ui.trib.slotted_arts", {"p0": arts.size()}),
		", ".join(arts.map(func(a): return str(a))) if not arts.is_empty() else _t("ui.fight.none"),
		null,
		box
	)
	var tals: Dictionary = setup.get("talismans", {}) if setup.get("talismans") is Dictionary else {}
	var tal_parts: PackedStringArray = []
	for tk in tals.keys():
		tal_parts.append("%s ×%d" % [str(tk), int(tals[tk])])
	row(
		_t("ui.trib.prepared_talismans"),
		", ".join(tal_parts) if not tal_parts.is_empty() else _t("ui.fight.none"),
		null,
		box
	)
	if setup.has("run_pb_charges") or setup.get("slotted_phu_bao") is Dictionary:
		var spb: Dictionary = Dictionary(setup.get("slotted_phu_bao", {}))
		var pb_c: int = int(setup.get("run_pb_charges", spb.get("charges", 0)))
		var pb_m: int = maxi(1, int(setup.get("max_pb_charges", spb.get("max_charges", 3))))
		var pb_armed: bool = bool(setup.get("phu_bao_armed", false))
		row(
			_t("ui.trib.phu_bao_carry_over"),
			"%d/%d · %s" % [pb_c, pb_m, _t("ui.fight.armed") if pb_armed else _t("ui.fight.safe")],
			{
				"title": _t("ui.trib.tribulation_phu_bao_carry_over"),
				"summary": _t("ui.trib.phu_bao_charges_and_combat_talisman_per_figh")
			},
			box
		)


func _build_boss_pool_inset(pool: Array, wave_count: int, parent: Control) -> void:
	var box: VBoxContainer = section_in(
		parent,
		"pool",
		_t("ui.trib.tribulation_boss_pool_bosses_drawn_without_r", {"p0": pool.size(), "p1": wave_count})
	)
	box.name = "BossPool"
	if pool.is_empty():
		line(_t("ui.trib.no_bosses_configured_for_this_tribulation_st"), box)
		return
	var total_weight: float = 0.0
	for raw_b in pool:
		if raw_b is Dictionary:
			total_weight += maxf(0.0, float((raw_b as Dictionary).get("weight", 0.0)))
	var grid: GridContainer = Illustrated.grid(box, 1 if compact else 3, 8)
	for raw_b in pool:
		if not (raw_b is Dictionary):
			continue
		grid.add_child(_boss_pool_card(raw_b as Dictionary, total_weight))


func _boss_pool_card(b: Dictionary, total_weight: float) -> PanelContainer:
	var bid: String = str(b.get("id", "boss"))
	var bname: String = str(b.get("name", bid))
	var mk: String = str(b.get("main_kind", ""))
	var mk_label: String = str(THREAT_LABELS.get(mk, mk.capitalize()))
	var w: float = float(b.get("weight", 1.0))
	var w_share: float = (w / total_weight) if total_weight > 0.0 else 0.0
	var mult: float = float(b.get("boss_pool_mult", 1.0))
	var off_est: float = float(b.get("off_estimate", 0.0))
	var ehp_est: float = float(b.get("ehp_estimate", 0.0))
	var arts: Array = Array(b.get("arts", []))
	var shares: Dictionary = b.get("off_shares", {}) if b.get("off_shares") is Dictionary else {}
	var resist: Dictionary = b.get("resist", {}) if b.get("resist") is Dictionary else {}
	var reward_lbl: String = str(b.get("reward_label", ""))
	var card := _UI.panel(
		null, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 8.0, 2), "BossCard_" + bid, true
	)
	card.focus_mode = Control.FOCUS_ALL
	var col := _UI.vbox(card, 3)
	var top := _UI.hbox(col, 6)
	_UI.wlbl(
		top, bname + (" [provisional]" if bool(b.get("provisional", false)) else ""), 0, null, &"HeadingLabel", "", true
	)
	_UI.lbl(
		top,
		_t("ui.trib.weight", {"p0": "%.1f" % (w), "p1": format_pct(w_share)}),
		0,
		null,
		false,
		&"RowLabel",
		"BossWeight_" + bid
	)
	_UI.wlbl(
		col,
		_t(
			"ui.trib.threat_pool_off_ehp",
			{"p0": mk_label, "p1": "%.2f" % (mult), "p2": "%.0f" % (off_est), "p3": "%.0f" % (ehp_est)}
		)
	)
	if not shares.is_empty():
		_UI.wlbl(
			col,
			_t(
				"ui.trib.offence_shares_body_s_qi_s_soul_s",
				{
					"p0": format_pct(float(shares.get("body", 0.0))),
					"p1": format_pct(float(shares.get("qi", 0.0))),
					"p2": format_pct(float(shares.get("soul", 0.0)))
				}
			),
			0,
			Color(Illustrated.INK, 0.8)
		)
	var arts_text: String = ", ".join(arts.map(func(a): return str(a))) if not arts.is_empty() else _t("ui.fight.none")
	_UI.wlbl(col, _t("ui.trib.arts", {"p0": arts.size(), "p1": arts_text}))
	var res_parts: PackedStringArray = []
	for rk in resist.keys():
		res_parts.append("%s %+.0f" % [str(rk), float(resist[rk])])
	if not res_parts.is_empty():
		_UI.wlbl(col, _t("ui.trib.resistances", {"p0": ", ".join(res_parts)}), 0, Color(Illustrated.INK, 0.82))
	if reward_lbl != "":
		_UI.wlbl(col, _t("ui.trib.defeat_reward_offer", {"p0": reward_lbl}), 0, Illustrated.GILT)
	card.accessibility_name = (
		"%s, %s, weight %.1f (%s), pool mult %.2f, arts %s" % [bname, mk_label, w, format_pct(w_share), mult, arts_text]
	)
	var tip_lines: Array = [
		_t("ui.trib.main_threat", {"p0": mk_label}),
		_t("ui.trib.draw_weight_of_pool", {"p0": "%.1f" % (w), "p1": format_pct(w_share)}),
		_t("ui.trib.base_pool_mult", {"p0": "%.2f" % (mult)}),
		_t("ui.trib.estimates_off_ehp", {"p0": "%.0f" % (off_est), "p1": "%.0f" % (ehp_est)}),
		_t("ui.trib.arts_2", {"p0": arts_text}),
	]
	if not res_parts.is_empty():
		tip_lines.append(_t("ui.trib.resist", {"p0": ", ".join(res_parts)}))
	if reward_lbl != "":
		tip_lines.append(_t("ui.trib.reward_if_beaten", {"p0": reward_lbl}))
	TooltipLayer.set_tip(
		card,
		{
			"id": "tk_boss:" + bid,
			"title": bname,
			"fact": "%s · Weight %.1f" % [mk_label, w],
			"summary": _t("ui.trib.part_of_the_step_s_visible_boss_pool_may_app"),
			"lines": tip_lines
		}
	)
	return card


# --- Wave-by-Wave Progression & Result View (AC-TK-82, AC-TK-83) ------------------------------------------------


func _build_result(v: Dictionary, g: VBoxContainer) -> void:
	var waves: Array = Array(v.get("waves", []))
	var wave_count: int = int(v.get("wave_count", waves.size()))
	var waves_cleared: int = int(v.get("waves_cleared", 0))
	var survived: bool = bool(v.get("survived", false))
	var shown_n: int = clampi(_revealed_count, 0, waves.size())
	if shown_n == 0 and not waves.is_empty():
		shown_n = waves.size()

	# Sticky header
	var htitle := _UI.lbl(null, "", 0, null, false, &"", "ResultTitle")
	if _final_shown:
		htitle.text = (
			(_t("ui.trib.heavenly_tribulation_survived_waves_cleared", {"p0": waves_cleared, "p1": wave_count}))
			if survived
			else (_t("ui.trib.heavenly_tribulation_failed_waves_cleared", {"p0": waves_cleared, "p1": wave_count}))
		)
	else:
		htitle.text = _t("ui.trib.heavenly_tribulation_wave_of", {"p0": shown_n, "p1": wave_count})
	htitle.theme_type_variation = &"HeadingLabel"
	header.add_child(htitle)

	# Waves section
	var waves_box: VBoxContainer = section_in(
		g, "waves", _t("ui.trib.tribulation_waves_2", {"p0": shown_n, "p1": wave_count})
	)
	waves_box.name = "WavesSection"
	if waves.is_empty():
		line(_t("ui.trib.no_waves_recorded"), waves_box)
	else:
		for i in shown_n:
			if waves[i] is Dictionary:
				waves_box.add_child(_wave_card(i, waves[i] as Dictionary, wave_count))

	# Step-by-step progression button when waves remain hidden or final outcome is pending
	if not _final_shown:
		var prog_row := _UI.hbox(g, 8, "WaveProgressionRow")
		if shown_n < waves.size():
			var next_btn := _UI.btn(
				prog_row,
				_t("ui.trib.next_wave", {"p0": shown_n + 1, "p1": wave_count}),
				reveal_next_wave,
				"NextWave",
				&"CommitButton",
				Vector2.ZERO,
				_t("ui.trib.advance_to_the_next_tribulation_wave")
			)
			next_btn.accessibility_name = _t("ui.trib.reveal_wave_of", {"p0": shown_n + 1, "p1": wave_count})
			_primary_focus = next_btn
		else:
			var fin_btn := _UI.btn(
				prog_row,
				_t("ui.trib.view_final_result"),
				reveal_next_wave,
				"ShowResult",
				&"CommitButton",
				Vector2.ZERO,
				_t("ui.trib.show_the_survival_buff_reward_choice_or_fail")
			)
			fin_btn.accessibility_name = _t("ui.trib.view_final_heavenly_tribulation_outcome")
			_primary_focus = fin_btn
		var skip_btn := _UI.btn(
			prog_row,
			_t("ui.market.show_all"),
			reveal_all_waves,
			"RevealAllWaves",
			&"",
			Vector2.ZERO,
			_t("ui.trib.show_every_wave_and_the_final_result_at_once")
		)
		skip_btn.accessibility_name = _t("ui.trib.reveal_all_waves_and_the_final_result")
		return

	# Final outcome section (AC-TK-83)
	if survived:
		_build_survival_outcome(v, g)
	else:
		_build_failure_outcome(v, g)
	var notes: Array = Array(v.get("notes", []))
	if not notes.is_empty():
		var notes_box: VBoxContainer = section_in(g, "notes", _t("ui.trib.tribulation_log_notes"))
		for n in notes:
			line("• " + str(n), notes_box)

	# Action bar
	var cont := _UI.btn(
		bar,
		_t("ui.map.continue"),
		func(): continue_requested.emit(survived),
		"ContinueAfterTribulation",
		&"CommitButton",
		Vector2.ZERO,
		_t("ui.trib.return_to_the_map") if survived else _t("ui.trib.proceed_to_the_life_ended_succession_view")
	)
	cont.accessibility_name = _t("ui.trib.continue_after_heavenly_tribulation")
	if _primary_focus == null:
		_primary_focus = cont


func _wave_card(idx: int, w: Dictionary, wave_count: int) -> PanelContainer:
	var k: int = int(w.get("wave", idx + 1))
	var bname: String = str(w.get("boss_name", w.get("boss_id", "?")))
	var mk: String = str(w.get("main_kind", ""))
	var cleared: bool = bool(w.get("cleared", false))
	var ending: String = str(w.get("ending", ""))
	var secs: float = float(w.get("seconds", 0.0))
	var hp_end: float = float(w.get("health_end", 0.0))
	var hp_max: float = float(w.get("health_max", 0.0))
	var qi_end: float = float(w.get("qi_end", 0.0))
	var qi_max: float = float(w.get("qi_max", 0.0))
	var layer: int = int(w.get("deciding_layer", -1))
	var m_eff: float = float(w.get("m_eff", 1.0))
	var m_capped: bool = bool(w.get("m_capped", false))
	var header_text: String = format_wave_header(w, wave_count)
	var card := _UI.panel(null, null, "WaveCard_%d" % k)
	var edge: Color = Color("#2C6E49") if cleared else Illustrated.CINNABAR
	_UI.ctl(card, {"sb": Illustrated.box(Illustrated.PAPER_TILE, edge, 2, 6.0, 2), "sfh": Control.SIZE_EXPAND_FILL})
	var col := _UI.vbox(card, 2)
	var top := _UI.hbox(col, 8)
	_UI.wlbl(top, header_text, 0, null, &"HeadingLabel", "WaveHeader_%d" % k, true)
	_UI.lbl(
		top,
		("✓ " + _t("ui.trib.cleared")) if cleared else ("✗ " + _t("ui.trib.failed")),
		0,
		Color("#1F5E2E") if cleared else Illustrated.CINNABAR,
		false,
		&"RowLabel",
		"WaveStatus_%d" % k
	)

	# Health / Qi start-vs-end summary
	var hp_pct: String = format_pct(hp_end / hp_max) if hp_max > 0.0 else "—"
	var qi_pct: String = format_pct(qi_end / qi_max) if qi_max > 0.0 else "—"
	_UI.wlbl(
		col,
		_t(
			"ui.trib.ending_s_time_1f_s_hp_left_0f_0f_s_qi_left_0",
			{
				"p0": ending_label(ending),
				"p1": "%.1f" % (secs),
				"p2": "%.0f" % (hp_end),
				"p3": "%.0f" % (hp_max),
				"p4": hp_pct,
				"p5": "%.0f" % (qi_end),
				"p6": "%.0f" % (qi_max),
				"p7": qi_pct,
				"p8": deciding_layer_label(layer)
			}
		),
		0,
		null,
		&"",
		"WaveSummary_%d" % k
	)
	var has_run_pb: bool = w.has("run_pb_charges")
	var run_rem: Dictionary = w.get("run_remaining", {}) if w.get("run_remaining") is Dictionary else {}
	if has_run_pb or not run_rem.is_empty():
		var tal_bits: PackedStringArray = []
		if has_run_pb:
			var max_pb: int = maxi(1, int(w.get("max_pb_charges", 3)))
			tal_bits.append(_t("ui.trib.phu_bao", {"p0": int(w.get("run_pb_charges", 0)), "p1": max_pb}))
		for slot_k in run_rem.keys():
			tal_bits.append("%s ×%d" % [str(slot_k), int(run_rem[slot_k])])
		_UI.wlbl(
			col,
			_t("ui.trib.carry_over_stock_after_wave", {"p0": " · ".join(tal_bits)}),
			12,
			Color("#5C4018"),
			&"",
			"WaveTalismans_%d" % k
		)
	var meta_row := _UI.hbox(col, 10)
	var meta_lbl := Label.new()
	var mk_txt: String = str(THREAT_LABELS.get(mk, mk.capitalize())) if mk != "" else _t("ui.text_panel.unknown")
	meta_lbl.text = _t(
		"ui.trib.threat_pool_mult", {"p0": mk_txt, "p1": "%.2f" % (m_eff), "p2": " [CAPPED]" if m_capped else ""}
	)
	_UI.ctl(meta_lbl, {"fc": Color(Illustrated.INK, 0.78), "sfh": Control.SIZE_EXPAND_FILL})
	meta_row.add_child(meta_lbl)
	var watch := _UI.btn(meta_row, _t("ui.trib.watch_fight"), Callable(), "WatchFight_%d" % k)
	watch.accessibility_name = _t("ui.trib.watch_fight_wave_of_against", {"p0": k, "p1": wave_count, "p2": bname})
	var log_n: int = Array(w.get("log_rows", [])).size()
	TooltipLayer.set_tip(
		watch,
		{
			"title": _t("ui.trib.watch_fight_wave", {"p0": k}),
			"fact": _t("ui.trib.s_log_rows", {"p0": bname, "p1": "%.1f" % (secs), "p2": log_n}),
			"summary": _t("ui.trib.opens_this_wave_s_recorded_combat_in_the_fig")
		}
	)
	var payload: Dictionary = _wave_replay_payload(idx, w, wave_count)
	watch.pressed.connect(func(): watch_fight_requested.emit(idx, payload))
	return card


static func _wave_replay_payload(idx: int, w: Dictionary, wave_count: int) -> Dictionary:
	var out: Dictionary = {
		"wave_index": idx,
		"wave": int(w.get("wave", idx + 1)),
		"wave_count": wave_count,
		"header": format_wave_header(w, wave_count),
		"boss_id": str(w.get("boss_id", "")),
		"boss_name": str(w.get("boss_name", "")),
		"main_kind": str(w.get("main_kind", "")),
		"fight_seed": int(w.get("fight_seed", 0)),
		"winner": str(w.get("winner", "")),
		"ending": str(w.get("ending", "")),
		"seconds": float(w.get("seconds", 0.0)),
		"start_h": float(w.get("start_h", 1.0)),
		"start_q": float(w.get("start_q", 1.0)),
		"health_end": float(w.get("health_end", 0.0)),
		"health_max": float(w.get("health_max", 0.0)),
		"qi_end": float(w.get("qi_end", 0.0)),
		"qi_max": float(w.get("qi_max", 0.0)),
		"deciding_layer": int(w.get("deciding_layer", -1)),
		"log_rows": Array(w.get("log_rows", [])).duplicate(),
	}
	if w.get("fight") is Dictionary:
		out["fight"] = (w.fight as Dictionary).duplicate(true)
	for tk_key in [
		"run_pb_charges",
		"max_pb_charges",
		"run_remaining",
		"talisman_usages",
		"phu_bao_charges_used",
		"blood_essence_hp_paid",
		"talisman_non_fire_reasons"
	]:
		if w.has(tk_key):
			out[tk_key] = w[tk_key].duplicate(true) if (w[tk_key] is Dictionary or w[tk_key] is Array) else w[tk_key]
	return out


func _build_survival_outcome(v: Dictionary, g: VBoxContainer) -> void:
	var box: VBoxContainer = section_in(g, "outcome", _t("ui.trib.tribulation_survived_ascension_spoils"))
	box.name = "TribulationOutcome"
	var banner := _UI.panel(box, Illustrated.box(Color("#1F3B28"), Illustrated.BRASS, 2, 6.0, 3), "SurvivalBanner")
	_UI.wlbl(
		banner,
		_t(
			"ui.trib.all_waves_cleared_you_cross_into_the_next_re",
			{"p0": int(v.get("waves_cleared", v.get("wave_count", 3)))}
		),
		0,
		Illustrated.BONE,
		&"TitleLabel"
	)

	# Lasting Buff (tribulation_tempered, 60 W budget)
	var pend: Dictionary = v.get("pending_reward", {}) if v.get("pending_reward") is Dictionary else {}
	var buff: Dictionary = v.get("tempered_buff", {}) if v.get("tempered_buff") is Dictionary else {}
	if buff.is_empty() and pend.get("buff") is Dictionary:
		buff = pend.buff
	var buff_panel := _UI.panel(
		box, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 2), "TemperedBuffPanel"
	)
	buff_panel.focus_mode = Control.FOCUS_ALL
	var bcol := _UI.vbox(buff_panel, 2)
	var btitle := Label.new()
	var buff_src: String = str(buff.get("source", "tribulation_tempered"))
	var buff_label: String = str(buff.get("label", _t("ui.char.thien_kiep_toi_luyen_tribulation_tempered")))
	btitle.name = "TemperedBuffTitle"
	btitle.text = _t("ui.trib.lasting_buff_60_w", {"p0": buff_label, "p1": buff_src})
	btitle.theme_type_variation = &"HeadingLabel"
	btitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bcol.add_child(btitle)
	var mod_lines: Array = []
	for raw_m in Array(buff.get("mods", [])):
		if raw_m is Dictionary:
			mod_lines.append(format_mod_line(raw_m as Dictionary))
	var m_lbl := _UI.wlbl(bcol, "")
	m_lbl.text = (
		"  • " + _t("ui.trib.tribulation_tempered_active_for_the_rest_of")
		if mod_lines.is_empty()
		else "  • " + "   ·   ".join(mod_lines)
	)
	_UI.ctl(
		buff_panel,
		{
			"a11y": "%s: %s" % [btitle.text, ", ".join(mod_lines)],
			"tip":
			{
				"id": "tk_buff:" + buff_src,
				"title": buff_label,
				"fact": "%s (60 W budget)" % buff_src,
				"summary": _t("ui.trib.permanent_sheet_modifier_line_carried_for_th"),
				"lines": mod_lines
			}
		}
	)

	# Reward Choice Picker (AC-TK-83)
	var choices: Array = Array(pend.get("choices", []))
	var claimed: bool = bool(v.get("reward_claimed", false))
	if choices.is_empty() and not claimed:
		choices = Array(v.get("reward_choices", []))
	var picker := _UI.vbox(box, 6, "RewardPicker")
	_UI.lbl(picker, _t("ui.trib.choose_one_tribulation_reward"), 0, null, false, &"RowLabel")
	if claimed:
		line(_t("ui.trib.tribulation_reward_claimed"), picker)
	elif choices.is_empty():
		line(_t("ui.trib.no_reward_choices_pending"), picker)
	else:
		var rgrid: GridContainer = Illustrated.grid(picker, 1 if compact else mini(3, choices.size()), 8)
		for i in choices.size():
			if not (choices[i] is Dictionary):
				continue
			var ch: Dictionary = choices[i] as Dictionary
			rgrid.add_child(_reward_choice_card(i, ch))


func _reward_choice_card(idx: int, ch: Dictionary) -> PanelContainer:
	var label: String = str(ch.get("label", ch.get("template", "Reward %d" % (idx + 1))))
	var rkind: String = str(ch.get("kind", "item"))
	var qty: int = int(ch.get("qty", 1))
	var rarity: int = int(ch.get("rarity", 1))
	var card := _UI.panel(
		null, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 2, 6.0, 2), "RewardCard_%d" % idx, true
	)
	var col := _UI.vbox(card, 3)
	_UI.wlbl(col, "%d) %s" % [idx + 1, label], 0, null, &"HeadingLabel")
	_UI.lbl(
		col,
		_t("ui.trib.qty_rarity", {"p0": rkind.capitalize(), "p1": qty, "p2": rarity}),
		0,
		Color(Illustrated.INK, 0.78)
	)
	var pick: Button = action_button(_t("ui.trib.choose_reward"), "choose_tribulation_reward", [idx], col)
	pick.name = "ChooseReward_%d" % idx
	pick.theme_type_variation = &"CommitButton"
	_UI.ctl(
		pick,
		{
			"a11y": _t("ui.trib.choose_reward_rarity", {"p0": idx + 1, "p1": label, "p2": rkind, "p3": rarity}),
			"tip":
			{
				"id": "tk_reward:%d" % idx,
				"title": label,
				"fact": _t("ui.trib.qty_rarity", {"p0": rkind.capitalize(), "p1": qty, "p2": rarity}),
				"summary": _t("ui.trib.claims_this_reward_into_your_inventory_you_m")
			}
		}
	)
	if _primary_focus == null and not pick.disabled:
		_primary_focus = pick
	return card


func _build_failure_outcome(v: Dictionary, g: VBoxContainer) -> void:
	var box: VBoxContainer = section_in(g, "outcome", _t("ui.trib.tribulation_failed"))
	box.name = "TribulationOutcome"
	var panel := _UI.panel(box, Illustrated.box(Illustrated.CINNABAR, Illustrated.BRASS, 2, 10.0, 3), "FailureSummary")
	var col := _UI.vbox(panel, 4)
	var fatal_wave: int = int(v.get("fatal_wave", int(v.get("waves_cleared", 0)) + 1))
	var fb: Dictionary = v.get("fatal_boss", {}) if v.get("fatal_boss") is Dictionary else {}
	var fb_name: String = str(fb.get("name", fb.get("id", "?")))
	var fail_reason: String = str(v.get("fail_reason", "failed"))
	var waves: Array = Array(v.get("waves", []))
	var last_layer: int = -1
	if not waves.is_empty() and waves[-1] is Dictionary:
		last_layer = int((waves[-1] as Dictionary).get("deciding_layer", -1))
	var title := _UI.wlbl(
		col,
		_t("ui.trib.fallen_under_heavenly_tribulation_on_wave_ag", {"p0": fatal_wave, "p1": fb_name}),
		0,
		Illustrated.BONE,
		&"TitleLabel",
		"FailureHeadline"
	)
	_UI.wlbl(
		col,
		_t(
			"ui.trib.cause_tribulation_ending_s_deciding_layer_s",
			{
				"p0": ending_label(fail_reason),
				"p1": deciding_layer_label(last_layer),
				"p2": int(v.get("waves_cleared", 0)),
				"p3": int(v.get("wave_count", waves.size()))
			}
		),
		0,
		Illustrated.BONE,
		&"",
		"FailureDetail"
	)
	TooltipLayer.set_tip(
		panel,
		{
			"title": _t("ui.trib.tribulation_failure"),
			"fact": _t("ui.trib.wave", {"p0": fatal_wave, "p1": fb_name}),
			"summary": _t("ui.trib.losing_any_heavenly_tribulation_wave_kills_t")
		}
	)
