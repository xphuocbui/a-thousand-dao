class_name BuildPreflightStrip
extends RefCounted
## Tier 4 In-Game Build Sheet Pre-Flight UI widget & helpers (Sprint 5: E7, E8, E9, E10).
##
## Builds clutter-free, theme-matched rosewood & Xuan-parchment summary strips, inline pills,
## vector micro-icons (zero font tofu), and stat-tile override styling for [CharacterWindow].

const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

const COL_ERR_BG := Color("#3D1619")
const COL_ERR_EDGE := Color("#E06668")
const COL_ERR_TEXT := Color("#FFE5E5")
const COL_ERR_INK := Color("#9E1C1C")
const COL_ERR_BG_CB := Color("#42200C")
const COL_ERR_EDGE_CB := Color("#F08A38")
const COL_ERR_TEXT_CB := Color("#FFEAD6")
const COL_ERR_INK_CB := Color("#8F3500")

const COL_WARN_BG := Color("#3A2710")
const COL_WARN_EDGE := Color("#E0A43E")
const COL_WARN_TEXT := Color("#FFF0CC")
const COL_WARN_INK := Color("#8A4E00")

const COL_OK_BG := Color("#173623")
const COL_OK_EDGE := Color("#55C280")
const COL_OK_TEXT := Color("#DCFAEA")
const COL_OK_BG_CB := Color("#122B42")
const COL_OK_EDGE_CB := Color("#5AB4E8")
const COL_OK_TEXT_CB := Color("#E2F4FF")

const COL_NEUTRAL_BG := Color("#2B1C12")
const COL_NEUTRAL_EDGE := Color("#B08D4C")
const COL_NEUTRAL_TEXT := Color("#F5EBD6")


static func _tone_colors(tone: String, cb: Variant = null) -> Dictionary:
	var use_cb: bool = (cb as bool) if cb is bool else UiSymbols.is_colourblind()
	match tone:
		"error":
			return {
				"bg": COL_ERR_BG_CB if use_cb else COL_ERR_BG,
				"edge": COL_ERR_EDGE_CB if use_cb else COL_ERR_EDGE,
				"fg": COL_ERR_TEXT_CB if use_cb else COL_ERR_TEXT,
			}
		"warn":
			return {"bg": COL_WARN_BG, "edge": COL_WARN_EDGE, "fg": COL_WARN_TEXT}
		"ok":
			return {
				"bg": COL_OK_BG_CB if use_cb else COL_OK_BG,
				"edge": COL_OK_EDGE_CB if use_cb else COL_OK_EDGE,
				"fg": COL_OK_TEXT_CB if use_cb else COL_OK_TEXT,
			}
	return {"bg": COL_NEUTRAL_BG, "edge": COL_NEUTRAL_EDGE, "fg": COL_NEUTRAL_TEXT}


## Lightweight vector micro-icon Control (`"lock"`, `"warn"`, `"strike"`) avoiding emoji/tofu glyphs.
class MicroIcon extends Control:
	var icon_kind: String = "warn"
	var icon_color: Color = Color.WHITE

	func _init(kind: String, col: Color, px: float = 12.0) -> void:
		icon_kind = kind
		icon_color = col
		custom_minimum_size = Vector2(px, px)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		if s <= 2.0:
			return
		var ox: float = (size.x - s) * 0.5
		var oy: float = (size.y - s) * 0.5
		match icon_kind:
			"lock":
				# Shackle arc + solid lock body
				var cx: float = ox + s * 0.5
				var rad: float = s * 0.24
				draw_arc(Vector2(cx, oy + s * 0.42), rad, PI, TAU, 12, icon_color, maxf(1.4, s * 0.13), true)
				draw_rect(Rect2(ox + s * 0.16, oy + s * 0.44, s * 0.68, s * 0.48), icon_color, true)
				draw_circle(Vector2(cx, oy + s * 0.66), maxf(1.0, s * 0.08), Color("#2B1113"))
			"warn":
				# Warning triangle + exclamation stem
				var pts := PackedVector2Array([
					Vector2(ox + s * 0.50, oy + s * 0.08),
					Vector2(ox + s * 0.94, oy + s * 0.90),
					Vector2(ox + s * 0.06, oy + s * 0.90),
				])
				draw_colored_polygon(pts, icon_color)
				var cx: float = ox + s * 0.50
				draw_line(
					Vector2(cx, oy + s * 0.34),
					Vector2(cx, oy + s * 0.64),
					Color("#2B170A"),
					maxf(1.4, s * 0.13),
					true
				)
				draw_circle(Vector2(cx, oy + s * 0.77), maxf(1.0, s * 0.075), Color("#2B170A"))
			"strike":
				var cx: float = ox + s * 0.5
				var cy: float = oy + s * 0.5
				var r: float = s * 0.40
				draw_arc(Vector2(cx, cy), r, 0.0, TAU, 16, icon_color, maxf(1.4, s * 0.13), true)
				draw_line(
					Vector2(cx - r * 0.68, cy - r * 0.68),
					Vector2(cx + r * 0.68, cy + r * 0.68),
					icon_color,
					maxf(1.4, s * 0.13),
					true
				)


## Draws a crisp crimson (or colourblind vermilion) strikethrough line over a Control (used for E7 `only_tag`-stripped art names).
static func add_strikethrough_overlay(target: Control, col: Variant = null) -> void:
	if target == null:
		return
	var line_col: Color = (
		col as Color
		if col is Color
		else (COL_ERR_INK_CB if UiSymbols.is_colourblind() else COL_ERR_INK)
	)
	var ov := Control.new()
	ov.name = "StrikethroughOverlay"
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.draw.connect(
		func():
			var y: float = ov.size.y * 0.50
			ov.draw_line(Vector2(0.0, y), Vector2(ov.size.x, y), line_col, 2.0, true)
	)
	target.resized.connect(ov.queue_redraw)
	target.add_child(ov)


## Resolves a localized `ui.preflight.*` string from Tier-1 `Loc` or `ui_terms.json`, with clean fallback.
static func _t_fallback(loc_ref: Loc, key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = loc_ref if loc_ref != null else HudReadouts.default_loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		var from_terms: String = l.resolve_optional_data("ui_terms", key, "title")
		if from_terms != "":
			return l.substitute_tokens(from_terms, params) if not params.is_empty() else from_terms
		return l.substitute_tokens(fallback, params) if not params.is_empty() else fallback
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


## Formats the Breakthrough Extras C¹ soft-knee (`6.0 pp` 1:1 -> logarithmic above `6.0 pp`) and
## uncapped `>10 pp` overflow backlash mitigation lines from a [method CultivationRules.breakthrough_extras_breakdown]
## dictionary (or default parameters when [param extras] is empty).
static func format_breakthrough_soft_knee_lines(extras: Dictionary = {}, loc_ref: Loc = null) -> Array[String]:
	var ceiling_pp: float = float(extras.get("ceiling_pp", 10.0))
	var knee_pp: float = float(extras.get("soft_knee_pp", 6.0))
	var raw_pp: float = float(extras.get("raw_extras_pp", 0.0))
	var eff_pp: float = float(extras.get("effective_extras_pp", 0.0))
	var overflow_pp: float = float(extras.get("overflow_pp", maxf(0.0, raw_pp - ceiling_pp)))
	var mit_pct: float = float(extras.get("backlash_mitigation_frac", 0.0)) * 100.0
	var lines: Array[String] = []
	if extras.has("raw_extras_pp"):
		lines.append(
			_t_fallback(
				loc_ref,
				"ui.preflight.bt_soft_knee_current",
				"Pill extras: {raw} pp raw → +{eff} pp chance (C¹ soft-knee: 1:1 up to {knee} pp, logarithmic above {knee} pp).",
				{
					"raw": "%.1f" % raw_pp,
					"eff": "%.1f" % eff_pp,
					"knee": "%.1f" % knee_pp,
				}
			)
		)
	else:
		lines.append(
			_t_fallback(
				loc_ref,
				"ui.preflight.bt_soft_knee_rule",
				"Pill extras use a C¹ soft-knee: 1:1 up to {knee} pp, then smooth logarithmic scaling above {knee} pp (no flat wall).",
				{"knee": "%.1f" % knee_pp}
			)
		)
	if overflow_pp > 0.001:
		lines.append(
			_t_fallback(
				loc_ref,
				"ui.preflight.bt_overflow_backlash_active",
				"Overflow above {ceiling} pp (+{overflow} pp) mitigates failed-breakthrough backlash by -{mit}% (uncapped).",
				{
					"ceiling": "%.0f" % ceiling_pp,
					"overflow": "%.1f" % overflow_pp,
					"mit": "%.1f" % mit_pct,
				}
			)
		)
	else:
		lines.append(
			_t_fallback(
				loc_ref,
				"ui.preflight.bt_overflow_backlash_rule",
				"Extras above {ceiling} pp continuously mitigate failed-breakthrough backlash (uncapped).",
				{"ceiling": "%.0f" % ceiling_pp}
			)
		)
	return lines


## Builds a compact Rosewood pill/card displaying the C¹ soft-knee (`6.0 pp`) & uncapped `>10 pp` backlash
## mitigation breakdown for breakthrough tooltips and pre-flight summaries.
static func build_breakthrough_soft_knee_badge(
	extras: Dictionary, parent: Control, loc_ref: Loc = null, compact: bool = false
) -> PanelContainer:
	var knee_pp: float = float(extras.get("soft_knee_pp", 6.0))
	var ceiling_pp: float = float(extras.get("ceiling_pp", 10.0))
	var raw_pp: float = float(extras.get("raw_extras_pp", 0.0))
	var eff_pp: float = float(extras.get("effective_extras_pp", 0.0))
	var overflow_pp: float = float(extras.get("overflow_pp", maxf(0.0, raw_pp - ceiling_pp)))
	var mit_pct: float = float(extras.get("backlash_mitigation_frac", 0.0)) * 100.0
	var tone: String = "ok" if overflow_pp > 0.001 else "neutral"
	var summary_txt: String = (
		_t_fallback(
			loc_ref,
			"ui.preflight.bt_soft_knee_pill_overflow",
			"Breakthrough extras: {raw}→+{eff} pp (soft-knee {knee} pp; >{ceiling} pp: -{mit}% backlash)",
			{
				"raw": "%.1f" % raw_pp,
				"eff": "%.1f" % eff_pp,
				"knee": "%.1f" % knee_pp,
				"ceiling": "%.0f" % ceiling_pp,
				"mit": "%.1f" % mit_pct,
			}
		)
		if overflow_pp > 0.001
		else _t_fallback(
			loc_ref,
			"ui.preflight.bt_soft_knee_pill",
			"Breakthrough extras: {raw}→+{eff} pp (C¹ soft-knee {knee} pp; >{ceiling} pp cuts backlash)",
			{
				"raw": "%.1f" % raw_pp,
				"eff": "%.1f" % eff_pp,
				"knee": "%.1f" % knee_pp,
				"ceiling": "%.0f" % ceiling_pp,
			}
		)
	)
	var tip: Dictionary = {
		"title": _t_fallback(loc_ref, "ui.preflight.bt_soft_knee_title", "Breakthrough Extras (C¹ Soft-Knee)"),
		"fact": "+%.1f pp" % eff_pp,
		"summary": "",
		"lines": format_breakthrough_soft_knee_lines(extras, loc_ref),
	}
	return make_pill(
		parent,
		summary_txt,
		tone,
		"PreflightBreakthroughSoftKneePill",
		"sym_breakthrough",
		tip,
		11 if compact else 12
	)


## Resolves a localized `ui.preflight.*` string from `assets/data/l10n/<locale>/ui_terms.json`.
static func pf_text(loc_ref: Loc, key: String, params: Dictionary = {}) -> String:
	var l: Loc = loc_ref if loc_ref != null else HudReadouts.default_loc()
	if l == null:
		return key
	var tpl: String = l.resolve_optional_data("ui_terms", key, "title")
	if tpl == "":
		return key
	return l.substitute_tokens(tpl, params) if not params.is_empty() else tpl


## Localized combat stat name for E7 override chips.
static func stat_label(loc_ref: Loc, stat_key: String) -> String:
	var k: String = "ui.preflight.stat." + stat_key
	var resolved: String = pf_text(loc_ref, k)
	return resolved if resolved != k else stat_key.replace("_", " ").capitalize()


## Localized variant root element name for E8 padlock badges.
static func elem_label(loc_ref: Loc, elem_key: String) -> String:
	var k: String = "ui.preflight.elem." + elem_key.to_lower()
	var resolved: String = pf_text(loc_ref, k)
	return resolved if resolved != k else elem_key.capitalize()


## Formats a numeric or string stat value cleanly for E7 `before → after` display.
static func format_stat_val(val: Variant) -> String:
	if val is String or val is StringName:
		return str(val)
	var fv: float = float(val)
	if is_equal_approx(fv, roundf(fv)):
		return "%d" % roundi(fv)
	return "%.1f" % fv


## Maps a [CharacterWindow] Combat Numbers tile key (`block`, `crit`, `ward_pts`, etc.)
## to its active E7 override dictionary in [param preflight], or `{}` if none applies.
static func override_for_combat_key(preflight: Dictionary, combat_key: String) -> Dictionary:
	var ovs: Dictionary = Dictionary(preflight.get("stat_overrides", {}))
	if ovs.is_empty():
		return {}
	var candidates: Array = []
	match combat_key:
		"block":
			candidates = ["block", "block_rating"]
		"crit":
			candidates = ["crit_chance", "crit"]
		"ward_pts", "ward_layer":
			candidates = ["ward_strength"]
		"evade":
			candidates = ["evade"]
		"body_shield":
			candidates = ["body_shield"]
		"hregen":
			candidates = ["healing_taken"]
		_:
			candidates = [combat_key]
	for ck in candidates:
		if ovs.has(ck) and ovs[ck] is Dictionary:
			return ovs[ck] as Dictionary
	return {}


## Applies E7 crimson/amber override styling (`107 → 0 — Keen Edge`) onto a Combat Numbers tile.
static func apply_stat_tile_override(
	tl: PanelContainer, ov: Dictionary, base_shown: String, stat_title: String, loc_ref: Loc
) -> void:
	if tl == null or ov.is_empty():
		return
	var use_cb: bool = UiSymbols.is_colourblind()
	var is_err: bool = str(ov.get("severity", "warn")) == "error"
	var edge: Color = (Color("#C96B1E") if use_cb else Color("#B83B3B")) if is_err else Color("#C98A2B")
	var bg: Color = (Color("#F7ECE0") if use_cb else Color("#F5E7E5")) if is_err else Color("#F5EFE0")
	var ink: Color = (COL_ERR_INK_CB if use_cb else COL_ERR_INK) if is_err else COL_WARN_INK
	tl.add_theme_stylebox_override("panel", Illustrated.recess(bg, edge, 2, 7.0, 3))
	var before_v: Variant = ov.get("before", "")
	var before_s: String = format_stat_val(before_v)
	if (
		before_s == ""
		or (before_s == "0" and base_shown != "" and base_shown != "0")
		or (str(ov.get("kind", "")) == "tax" and before_s == "100%" and base_shown != "")
	):
		before_s = base_shown
	var after_s: String = format_stat_val(ov.get("after", 0))
	var source_s: String = str(ov.get("source_name", ""))
	var val_lbl: Label = tl.find_child("TileValue", true, false) as Label
	if val_lbl != null:
		val_lbl.text = "%s → %s" % [before_s, after_s]
		val_lbl.add_theme_color_override("font_color", ink)
	var note_lbl: Label = tl.find_child("TileNote", true, false) as Label
	if note_lbl != null:
		note_lbl.text = pf_text(loc_ref, "ui.preflight.override_tile_note", {"source": source_s})
		note_lbl.visible = true
		note_lbl.add_theme_color_override("font_color", ink)
	elif val_lbl != null and val_lbl.get_parent() != null:
		var added := _UI.lbl(
			val_lbl.get_parent(),
			pf_text(loc_ref, "ui.preflight.override_tile_note", {"source": source_s}),
			11,
			ink,
			false,
			&"",
			"TileOverrideNote"
		)
		added.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	TooltipLayer.set_tip(
		tl,
		{
			"title": stat_title,
			"fact": "%s → %s" % [before_s, after_s],
			"summary": pf_text(
				loc_ref,
				"ui.preflight.override_tip",
				{"source": source_s, "before": before_s, "after": after_s}
			),
		}
	)


## Resolves a [UiSymbols] ID from an explicit [param icon_kind] (or legacy MicroIcon tag) and pill [param tone].
static func _resolve_sym_id(icon_kind: String, tone: String) -> String:
	var k: String = icon_kind.strip_edges().to_lower()
	match k:
		"lock":
			return "status_lock"
		"warn":
			return "status_warn"
		"strike":
			return "sym_cross_no"
		"ok", "check", "ready":
			return "sym_check_ok"
		"cost", "stones", "res_linh_thach", "lt":
			return "lt"
		"time", "seasons":
			return "sym_time"
		"realm", "gate", "cult", "cultivation":
			return "cultivation"
	if k != "" and UiSymbols.path(k) != "":
		return k
	match tone:
		"ok":
			return "sym_check_ok"
		"error":
			return "sym_cross_no"
		"warn":
			return "status_warn"
		"neutral":
			return "status_combat"
	return ""


static func _stat_override_sym_id(stat_key: String, is_err: bool) -> String:
	match stat_key.strip_edges().to_lower():
		"block", "block_rating":
			return "sym_def"
		"crit", "crit_chance":
			return "sym_crit"
		"ward_strength", "ward_pts", "ward_layer":
			return "sym_ward"
		"passive_qi_regen", "qi":
			return "sym_qi"
		"evade", "dodge":
			return "sym_dodge"
		"healing_taken", "hregen", "health":
			return "sym_hp"
	return "sym_cross_no" if is_err else "status_warn"


## Builds a Paradox `_UI.icon_pill()` chip (`error` / `warn` / `ok` / `neutral`) with painted [UiSymbols] icon.
static func make_pill(
	parent: Control,
	text: String,
	tone: String,
	pill_name: String = "",
	icon_kind: String = "",
	tip: Variant = null,
	font_px: int = 11
) -> PanelContainer:
	var tc: Dictionary = _tone_colors(tone)
	var bg: Color = tc["bg"] as Color
	var edge: Color = tc["edge"] as Color
	var fg: Color = tc["fg"] as Color
	var sym_id: String = _resolve_sym_id(icon_kind, tone)
	var eff_font_px: int = maxi(font_px, 11)
	var icon_px: int = clampi(eff_font_px + 3, 14, 18)
	var p: PanelContainer = _UI.icon_pill(parent, sym_id, text, bg, edge, fg, eff_font_px, icon_px, pill_name)
	if sym_id == "" and icon_kind != "" and p.get_child_count() > 0 and p.get_child(0) is HBoxContainer:
		var hb: HBoxContainer = p.get_child(0) as HBoxContainer
		hb.add_child(MicroIcon.new(icon_kind, edge, float(eff_font_px)))
		hb.move_child(hb.get_child(hb.get_child_count() - 1), 0)
	if tip != null:
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(p, tip)
	return p


## Builds a wrapping row of Paradox `_UI.icon_pill()` chips for stone cost, seasons, realm/prerequisite gates,
## and Ready (jade / CB cobalt) / Short (cinnabar / CB vermilion) status badges.
static func build_cost_gate_chips(parent: Control, cfg: Dictionary, font_px: int = 12) -> HFlowContainer:
	var flow := _UI.hflow(parent, 6, 4, "PreflightCostGateRow")
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var icon_px: int = clampi(font_px + 3, 14, 18)
	var ok_c: Dictionary = _tone_colors("ok")
	var err_c: Dictionary = _tone_colors("error")
	var neu_c: Dictionary = _tone_colors("neutral")
	var cost_txt: String = str(cfg.get("cost_text", ""))
	if cost_txt == "" and cfg.has("cost_lt"):
		cost_txt = "%s LT" % _UI.fmt_int(int(cfg.get("cost_lt", 0)))
	if cost_txt != "":
		var cost_ok: bool = bool(cfg.get("cost_ok", true))
		var c_pal: Dictionary = neu_c if cost_ok else err_c
		_UI.icon_pill(
			flow,
			"lt",
			cost_txt,
			c_pal["bg"] as Color,
			c_pal["edge"] as Color,
			c_pal["fg"] as Color,
			font_px,
			icon_px,
			"PreflightCostChip"
		)
	var time_txt: String = str(cfg.get("seasons_text", ""))
	if time_txt == "" and int(cfg.get("seasons", 0)) > 0:
		var n_s: int = int(cfg.get("seasons", 0))
		time_txt = "%d %s" % [n_s, "season" if n_s == 1 else "seasons"]
	if time_txt != "":
		_UI.icon_pill(
			flow,
			"sym_time",
			time_txt,
			neu_c["bg"] as Color,
			neu_c["edge"] as Color,
			neu_c["fg"] as Color,
			font_px,
			icon_px,
			"PreflightSeasonsChip"
		)
	var gate_txt: String = str(cfg.get("realm_gate", cfg.get("prereq_gate", "")))
	if gate_txt != "":
		var gate_ok: bool = bool(cfg.get("gate_ok", true))
		var g_pal: Dictionary = ok_c if gate_ok else err_c
		_UI.icon_pill(
			flow,
			"cultivation" if gate_ok else "status_lock",
			gate_txt,
			g_pal["bg"] as Color,
			g_pal["edge"] as Color,
			g_pal["fg"] as Color,
			font_px,
			icon_px,
			"PreflightGateChip"
		)
	if cfg.has("ready"):
		var is_ready: bool = bool(cfg.get("ready", false))
		var st_txt: String = str(cfg.get("ready_text", "Ready" if is_ready else "Short"))
		var r_pal: Dictionary = ok_c if is_ready else err_c
		_UI.icon_pill(
			flow,
			"sym_check_ok" if is_ready else "status_warn",
			st_txt,
			r_pal["bg"] as Color,
			r_pal["edge"] as Color,
			r_pal["fg"] as Color,
			font_px,
			icon_px,
			"PreflightReadyChip"
		)
	return flow


## Builds the compact inline Match / Inactive pill for E9 notable or gear rows.
static func make_match_pill(
	parent: Control,
	matched_count: int,
	loc_ref: Loc,
	pill_name: String = "",
	prefix_name: String = ""
) -> PanelContainer:
	var txt: String = ""
	var tone: String = "ok"
	if matched_count <= 0:
		tone = "error"
		txt = pf_text(loc_ref, "ui.preflight.inactive_zero_arts")
	elif matched_count == 1:
		txt = pf_text(loc_ref, "ui.preflight.matches_one_art")
	else:
		txt = pf_text(loc_ref, "ui.preflight.matches_arts", {"count": matched_count})
	var shown: String = ("%s · %s" % [prefix_name, txt]) if prefix_name != "" else txt
	if tone == "ok":
		shown = "✓ " + shown
	else:
		shown = "✗ " + shown
	return make_pill(parent, shown, tone, pill_name, "sym_check_ok" if tone == "ok" else "sym_cross_no", null, 11)


## Builds the Combat Tab Pre-Flight Summary Strip (`BuildPreflightStrip`) covering E7, E8, E9, E10.
static func build_summary_strip(
	preflight: Dictionary, parent: Control, loc_ref: Loc, compact: bool
) -> PanelContainer:
	var err_cnt: int = int(preflight.get("error_count", 0))
	var warn_cnt: int = int(preflight.get("warning_count", 0))
	var is_clean: bool = bool(preflight.get("is_clean", err_cnt == 0 and warn_cnt == 0))
	var strip_tone: String = "error" if err_cnt > 0 else ("warn" if warn_cnt > 0 else "ok")
	var border_col: Color = _tone_colors(strip_tone)["edge"] as Color
	var strip := _UI.panel(
		parent,
		Illustrated.box(Color("#23160F"), border_col, 1, 8.0 if not compact else 6.0, 4),
		"BuildPreflightStrip",
		true
	)
	var root_box := _UI.vbox(strip, 6 if not compact else 4, "PreflightBody", true)

	# 1. Header row: Painted icon + Title + Active Arts X / Y badge + Ready/Issues status pill
	var head: Container = _UI.hflow(root_box, 8, 4, "PreflightHeader") if compact else _UI.hbox(root_box, 8, "PreflightHeader")
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title_box := _UI.hbox(head, 5)
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_ic: Texture2D = UiSymbols.tex("status_combat")
	if title_ic != null:
		var ttr := _UI.tex_rect(title_box, title_ic, Vector2(16, 16))
		ttr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ttr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_lbl := _UI.lbl(title_box, pf_text(loc_ref, "ui.preflight.title"), 14 if not compact else 13, Color("#F4E5C0"))
	title_lbl.name = "PreflightTitle"
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not compact:
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(sp)
	var ratio_s: String = str(preflight.get("active_art_ratio", "0 / 0"))
	var has_stripped: bool = not PackedStringArray(preflight.get("stripped_art_ids", PackedStringArray())).is_empty()
	var has_locked: bool = not Array(preflight.get("root_locked_arts", [])).is_empty()
	var arts_sym: String = "sym_cross_no" if has_stripped else ("status_lock" if has_locked else "status_combat")
	make_pill(
		head,
		pf_text(loc_ref, "ui.preflight.active_arts", {"ratio": ratio_s}),
		"error" if (has_stripped or has_locked) else "neutral",
		"PreflightActiveArtsBadge",
		arts_sym,
		null,
		11
	)
	if is_clean:
		make_pill(head, "✓ " + pf_text(loc_ref, "ui.preflight.status_clean"), "ok", "PreflightStatusBadge", "sym_check_ok", null, 11)
	else:
		make_pill(
			head,
			pf_text(loc_ref, "ui.preflight.issue_counts", {"errors": err_cnt, "warnings": warn_cnt}),
			"error" if err_cnt > 0 else "warn",
			"PreflightStatusBadge",
			"status_warn",
			null,
			11
		)

	# Optional Cost / Gate Paradox chip strip when cost/gate keys are present
	if (
		preflight.has("cost_lt")
		or preflight.has("cost_text")
		or preflight.has("seasons")
		or preflight.has("seasons_text")
		or preflight.has("realm_gate")
		or preflight.has("prereq_gate")
		or preflight.has("ready")
	):
		build_cost_gate_chips(root_box, preflight, 11)

	var has_zero_offense: bool = bool(preflight.get("has_zero_offense", false))
	var ovs: Dictionary = Dictionary(preflight.get("stat_overrides", {}))
	var notable_m: Dictionary = Dictionary(preflight.get("notable_matches", {}))
	var item_m: Dictionary = Dictionary(preflight.get("item_matches", {}))
	var scoped_m: Array = Array(preflight.get("scoped_matches", []))
	var phantom: Dictionary = Dictionary(preflight.get("phantom_companions", {}))
	var dead_h: Dictionary = Dictionary(preflight.get("dead_healing", {}))
	var has_e9: bool = (
		not notable_m.is_empty()
		or not item_m.is_empty()
		or not scoped_m.is_empty()
		or bool(phantom.get("detected", false))
		or bool(dead_h.get("detected", false))
	)
	var coex: Array = Array(preflight.get("coexisting_stance_pairs", []))
	var clashes: Array = Array(preflight.get("stance_clashes", []))
	var clocks: Array = Array(preflight.get("clock_conflicts", []))
	var has_e10: bool = not coex.is_empty() or not clashes.is_empty() or not clocks.is_empty()
	if has_zero_offense or not ovs.is_empty() or has_e9 or has_e10:
		_UI.filigree_rule(root_box, 8.0, "PreflightDivider")

	# 2. E8 Zero-Offense Banner
	if has_zero_offense:
		var err_pal: Dictionary = _tone_colors("error")
		var zban := _UI.panel(
			root_box,
			Illustrated.box(err_pal["bg"] as Color, err_pal["edge"] as Color, 2, 7.0, 3),
			"PreflightZeroOffenseBanner",
			true
		)
		var zb_row := _UI.hbox(zban, 8)
		var warn_tex: Texture2D = UiSymbols.tex("status_warn")
		if warn_tex != null:
			var wic := _UI.tex_rect(zb_row, warn_tex, Vector2(20, 20))
			wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		else:
			zb_row.add_child(MicroIcon.new("warn", Color("#F5C16C"), 16.0))
		var zb_col := _UI.vbox(zb_row, 2, "", true)
		_UI.wlbl(zb_col, pf_text(loc_ref, "ui.preflight.zero_offense_banner"), 13, err_pal["fg"] as Color, &"", "ZeroOffenseTitle", true)
		_UI.wlbl(zb_col, pf_text(loc_ref, "ui.preflight.zero_offense_summary"), 12, Color("#FFE8D6") if UiSymbols.is_colourblind() else Color("#FFE2E2"), &"", "ZeroOffenseDesc", true)

	# 3. E7 Keystone Stat Overrides row
	if not ovs.is_empty():
		var ov_flow := _UI.hflow(root_box, 6, 4, "PreflightOverridesRow")
		ov_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ov_keys: Array = ovs.keys()
		ov_keys.sort()
		for ok in ov_keys:
			var ov: Dictionary = ovs[ok] as Dictionary
			var sk: String = str(ov.get("stat", ok))
			var txt: String = pf_text(
				loc_ref,
				"ui.preflight.override_line",
				{
					"stat": stat_label(loc_ref, sk),
					"before": format_stat_val(ov.get("before", 0)),
					"after": format_stat_val(ov.get("after", 0)),
					"source": str(ov.get("source_name", "")),
				}
			)
			var is_err_ov: bool = str(ov.get("severity", "warn")) == "error"
			var tone: String = "error" if is_err_ov else "warn"
			make_pill(ov_flow, txt, tone, "PreflightOverride_" + sk, _stat_override_sym_id(sk, is_err_ov), null, 11)

	# 4. E9 Scoped Match / Phantom Companion / Dead Healing pills
	if has_e9:
		var e9_flow := _UI.hflow(root_box, 6, 4, "PreflightMatchPillsRow")
		e9_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rendered_groups: int = 0
		var nkeys: Array = notable_m.keys()
		nkeys.sort()
		for nk in nkeys:
			var nm: Dictionary = notable_m[nk] as Dictionary
			make_match_pill(
				e9_flow,
				int(nm.get("matched_art_count", 0)),
				loc_ref,
				"PreflightNotablePill_" + str(nk).replace(":", "_"),
				str(nm.get("source_name", nk))
			)
			rendered_groups += 1
		var ikeys: Array = item_m.keys()
		ikeys.sort()
		for ik in ikeys:
			var im: Dictionary = item_m[ik] as Dictionary
			make_match_pill(
				e9_flow,
				int(im.get("matched_art_count", 0)),
				loc_ref,
				"PreflightItemPill_" + str(ik).replace(":", "_"),
				str(im.get("source_name", ik))
			)
			rendered_groups += 1
		if rendered_groups == 0:
			for idx in mini(scoped_m.size(), 6):
				var sm: Dictionary = scoped_m[idx] as Dictionary
				make_match_pill(
					e9_flow,
					int(sm.get("matched_art_count", 0)),
					loc_ref,
					"PreflightScopedPill_%d" % idx,
					str(sm.get("source_name", sm.get("stat", "")))
				)
		if bool(phantom.get("detected", false)):
			var p_srcs: Array = Array(phantom.get("sources", []))
			var p_prefix: String = (
				str((p_srcs[0] as Dictionary).get("name", "")) if (not p_srcs.is_empty() and p_srcs[0] is Dictionary) else ""
			)
			var p_txt: String = pf_text(loc_ref, "ui.preflight.no_bonded_beast")
			var shown_p: String = ("✗ %s · %s" % [p_prefix, p_txt]) if p_prefix != "" else ("✗ " + p_txt)
			make_pill(e9_flow, shown_p, "error", "PreflightPhantomCompanionPill", "sym_beast", null, 11)
		if bool(dead_h.get("detected", false)):
			var pct_s: String = format_stat_val(dead_h.get("healing_pct", 0.0))
			make_pill(
				e9_flow,
				"✗ " + pf_text(loc_ref, "ui.preflight.dead_healing", {"pct": pct_s}),
				"error",
				"PreflightDeadHealingPill",
				"sym_hp",
				null,
				11
			)

	# 5. E10 Coexisting Dual-Stance & Stance/Clock Conflict chips
	if has_e10:
		var e10_flow := _UI.hflow(root_box, 6, 4, "PreflightStanceClockRow")
		e10_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i in coex.size():
			var cp: Dictionary = coex[i] as Dictionary
			make_pill(
				e10_flow,
				pf_text(loc_ref, "ui.preflight.coexists_pair", {"a": str(cp.get("name_a", cp.get("art_a", ""))), "b": str(cp.get("name_b", cp.get("art_b", "")))}),
				"ok",
				"PreflightCoexistsChip_%d" % i,
				"sym_check_ok",
				null,
				11
			)
		for i in clashes.size():
			var cl: Dictionary = clashes[i] as Dictionary
			make_pill(
				e10_flow,
				pf_text(loc_ref, "ui.preflight.stance_clash_pair", {"a": str(cl.get("name_a", cl.get("art_a", ""))), "b": str(cl.get("name_b", cl.get("art_b", "")))}),
				"warn",
				"PreflightStanceClashChip_%d" % i,
				"status_warn",
				null,
				11
			)
		for i in clocks.size():
			var ck: Dictionary = clocks[i] as Dictionary
			var cd_v: float = float(ck.get("cd", 0.0))
			var win_v: float = float(ck.get("window", 0.0))
			var ctxt: String = (
				pf_text(
					loc_ref,
					"ui.preflight.clock_conflict",
					{"source": str(ck.get("source_name", "")), "cd": "%.1f" % cd_v, "window": "%.1f" % win_v}
				)
				if win_v > 0.0
				else pf_text(loc_ref, "ui.preflight.sequence_conflict", {"source": str(ck.get("source_name", ""))})
			)
			make_pill(e10_flow, ctxt, "warn", "PreflightClockChip_%d" % i, "sym_time", null, 11)

	# 6. Optional Breakthrough Extras C¹ Soft-Knee telemetry pill
	var bt_ext_v: Variant = preflight.get("breakthrough_extras", null)
	if bt_ext_v is Dictionary and not (bt_ext_v as Dictionary).is_empty():
		var bt_flow := _UI.hflow(root_box, 6, 4, "PreflightBreakthroughRow")
		bt_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		build_breakthrough_soft_knee_badge(bt_ext_v as Dictionary, bt_flow, loc_ref, compact)

	return strip
