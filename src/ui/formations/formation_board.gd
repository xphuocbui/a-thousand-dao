class_name FormationBoard
extends Control
## A combat formation (trận đồ) drawn as a glowing array on a dark lacquered board (design/ux/diagram-editor.md C2,
## design/ux/fight-screen.md; the user's picks 2026-11-24, mock-ups r5-tab-a and r5-fight-b2): the formation's figure in
## gold strokes, curved links (feeds as light-blue arrows with their seconds, adjacency as plain strokes), and one round
## node per formation node holding its art's painted icon, with a + / − / ? badge; a node or link closed at the
## current level is dashed and marked "L<n>". Built from a [method GameQuery.diagram_view]; display only: clicks are
## signals, the owner asks the session.
##
## Nodes are child buttons ([method node_button]) so focus, keyboard and tooltips work; the fight screen may put its
## own slot widgets on them ([method node_rect]).

## A node was pressed (1-based index).
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _tr(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _trf(key: String, fallback: String, params: Dictionary = {}) -> String:
	return _trf_with_loc(_loc(), key, fallback, params)


static func _trf_with_loc(l: Loc, key: String, fallback: String, params: Dictionary = {}) -> String:
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params) if not params.is_empty() else fallback
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal node_pressed(n: int)
## Emitted when the player picks a pre-committed Guard / Gambit preset for a regular art.
signal art_guard_changed(art_id: String, guard_preset_id: String, guard_spec: Array)
## Emitted when the player moves a regular art up (`-1`) or down (`+1`) in Plain-Row priority order.
signal plain_row_reordered(art_id: String, delta: int)

const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

## Curated pre-committed Guard / Gambit predicates for regular arts (FightCore EffectDef.CondDef vocabulary;
## defaults to "always" / empty guard_spec ("Automatic" policy) so unconfigured arts preserve smart automatic timing).
const REGULAR_ART_GUARDS := [
	{
		"id": "always",
		"key": "ui.formation.guard.automatic",
		"fallback": "Automatic",
		"guard_spec": [],
	},
	{
		"id": "hp_le_50",
		"key": "ui.formation.guard.hp_le_50",
		"fallback": "Own HP <= 50%",
		"guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.50}],
	},
	{
		"id": "hp_le_30",
		"key": "ui.formation.guard.hp_le_30",
		"fallback": "Own HP <= 30%",
		"guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.30}],
	},
	{
		"id": "qi_ge_25",
		"key": "ui.formation.guard.qi_ge_25",
		"fallback": "Own Qi >= 25% (Ward Reserve)",
		"guard_spec": [{"read": "own.qi_share", "op": ">=", "value": 0.25}],
	},
	{
		"id": "qi_ge_40",
		"key": "ui.formation.guard.qi_ge_40",
		"fallback": "Own Qi >= 40%",
		"guard_spec": [{"read": "own.qi_share", "op": ">=", "value": 0.40}],
	},
	{
		"id": "qi_ge_65",
		"key": "ui.formation.guard.qi_ge_65",
		"fallback": "Own Qi >= 65%",
		"guard_spec": [{"read": "own.qi_share", "op": ">=", "value": 0.65}],
	},
	{
		"id": "foe_hp_le_35",
		"key": "ui.formation.guard.foe_hp_le_35",
		"fallback": "Finisher: Foe HP <= 35%",
		"guard_spec": [{"read": "foe.hp_share", "op": "<=", "value": 0.35}],
	},
	{
		"id": "cleanse_any",
		"key": "ui.formation.guard.cleanse_any",
		"fallback": "When Debuffed (>= 1)",
		"guard_spec": [{"read": "own.cleansable", "op": ">=", "value": 1.0}],
	},
	{
		"id": "after_6s",
		"key": "ui.formation.guard.after_6s",
		"fallback": "After 6 s",
		"guard_spec": [{"read": "fight.time", "op": ">=", "value": 6.0}],
	},
]

const GOLD := Color(0.87, 0.70, 0.40)
const BRONZE := Color("#B08D57")
const PB_BANNER := Color("#D8CFC0")
const PB_CREST := Color("#9E9689")
const PLATE_BG := Color(0.043, 0.051, 0.063, 0.90)
const PLATE_EDGE := Color("#1E2227")
const PLATE_TEXT := Color("#F4F1E8")
const FEED := Color(0.47, 0.80, 1.0)
const ADJ := Color(0.75, 0.65, 0.49)
const BOARD := Color("#231610")
const BOARD_INNER_FILL := Color("#2B1B13")
const PLAIN_RAIL_BG := Color("#1E120C")
const BEZEL_OPEN := Color("#C29B52")
const BEZEL_CLOSED := Color("#7A6B5D")
const COLLAR_OBSIDIAN := Color("#140C09")
const FEED_PLATE_BG := Color("#21140E")
const PIP_INK := Color("#120A07")
const PIP_INK_LIGHT := Color("#FAF4E6")
const PIP_CLOSED_BG := Color("#9A9288")
const FOCUS_RING_OUTER := Color("#E8D9B5")
const FOCUS_RING_INNER := Color("#1A100B")
const SELECT_HALO_GLOW := Color("#E3B860")
const SELECT_HALO_RING := Color("#F4E4BC")
const WATERMARK_BAGUA_PATH := "res://assets/ui/ornaments/watermark_bagua.png"
const _ATTACH_HOVER_META := &"_fb_hover_handlers"
const POL := {"+": Color(0.43, 0.75, 0.41), "-": Color(0.86, 0.37, 0.33), "?": Color(0.45, 0.67, 0.92)}
const POL_CB := {"+": Color("#2B7BBA"), "-": Color("#D55E00"), "?": Color("#CC79A7")}
static var _vignette_tex: GradientTexture2D = null
static var _bagua_checked: bool = false
static var _bagua_tex: Texture2D = null

## The view drawn ({} draws an empty board).
var view: Dictionary = {}
## The node radius in px at scale 1 (the board shrinks it to fit).
var node_px: float = 22.0
## Dim the whole drawing (a carried formation on the fight screen).
var dim: float = 1.0
## The selected node (1-based, 0 none): its ring glows.
var selected: int = 0
## Draw seconds on feeds and "L<n>" on closed parts.
var labels: bool = true
## Draw the art icons in the nodes (off when the fight screen lays its own slot widgets over them).
var draw_icons: bool = true
## A thumbnail (the collection's medallions): no node buttons, no labels, nodes as small dots, no board fill.
var thumb: bool = false
## Optional preset badge drawn at the top-left corner of the board (e.g. "Foreseen · Laid 100%" or "Ambush · Carried 70%").
var preset_badge_text: String = ""
## Red-green colourblind accessibility mode (Okabe-Ito polarity palette + distinct badge shapes).
var colourblind: bool = false
## Reduced motion accessibility flag propagated by MapScreen.
var reduced_motion: bool = false

var _buttons: Array = []
var _font: Font = null
var _attached: Dictionary = {}  # node (1-based) -> a Control laid over it (the fight screen's live art slot)
var _label_rects: Array[Rect2] = []  # feed label boxes from the last draw (for collision checks)
var _hovered_node: int = 0  # 1-based board node currently mouse-hovered (0 none)
var _external_hover_node: int = 0  # 1-based node hovered externally (e.g. an art card in YOUR ARTS; 0 none)
var _pip_overlay := Control.new()  # top-most overlay so polarity pips, lock labels & focus rings draw above attached slots


## Updates red-green colourblind mode and redraws polarity rings and badges.
func set_colourblind(on: bool) -> void:
	if colourblind == on:
		return
	colourblind = on
	_redraw_both()


## Propagates reduced-motion and colourblind accessibility settings from MapScreen.
func set_accessibility(reduced_on: bool, colourblind_on: bool) -> void:
	reduced_motion = reduced_on
	if colourblind != colourblind_on:
		colourblind = colourblind_on
		_redraw_both()


## True when colourblind polarity styling is active (directly on this board or globally via [UiSymbols]).
func is_colourblind() -> bool:
	return colourblind or UiSymbols.path("sym_positive_up").ends_with("_cb.png")


## True when this board renders an unformed Plain Row (no formation diagram laid).
func is_plain_row() -> bool:
	return bool(view.get("plain", false)) or Array(view.get("nodes", [])).is_empty()


## Real Formation Power bonus percentage from [method GameQuery.diagram_view] (`sheet.total("formation_power_pct")`).
func formation_power_pct() -> float:
	return float(view.get("formation_power_pct", 0.0))


## Effective F1 diagram strength multiplier from [method GameQuery.diagram_view].
func formation_strength() -> float:
	return float(view.get("strength", 1.0))


## Formatted Formation Power badge text displayed on the board corner (and read by tests).
func formation_power_badge_text() -> String:
	if view.is_empty() or is_plain_row():
		return ""
	var fp: float = formation_power_pct()
	var st: float = formation_strength()
	var fp_s: String = ("%+.0f%%" % fp) if not is_zero_approx(fp) else "+0%"
	return _trf(
		"ui.formation.power_badge_short",
		"Formation Power {fp} · ×{str}",
		{"fp": fp_s, "str": "%.2f" % st}
	)


const _TAG_ELEMENT_ALIAS := {
	"metal": "kim",
	"wood": "moc",
	"water": "thuy",
	"fire": "hoa",
	"earth": "tho",
	"ice": "bang",
	"thunder": "loi",
	"lightning": "loi",
	"wind": "phong",
	"light": "quang",
	"dark": "am",
	"darkness": "am",
	"blood": "huyet",
	"void": "hu_khong",
	"chaos": "hon_don",
}


static func _localize_tag_id(tag_id: String, l: Loc) -> String:
	var t_raw: String = tag_id.strip_edges()
	var t_low: String = t_raw.to_lower()
	if t_low == "":
		return ""
	if l != null:
		var k_tag: String = "ui.combat.tag." + t_low
		if l.has_key(k_tag):
			return l.t(k_tag)
		var elem_id: String = str(_TAG_ELEMENT_ALIAS.get(t_low, t_low))
		var from_el: String = l.resolve_optional_data("character_elements", elem_id, "name")
		if from_el != "":
			return from_el
		var from_terms: String = l.resolve_optional_data("ui_terms", t_low, "title")
		if from_terms != "":
			return from_terms
		var from_stat: String = l.resolve_optional_data("character_stat_labels", t_low, "name")
		if from_stat != "":
			return from_stat
	return HudReadouts.t_dyn(FightLog.humanize_id(t_raw), l)


## Formats a structured diagram node warning dictionary (`code`, `missing_tags`, `required_tag`,
## `rule_key`, `art`, `node`) through [Loc] + `loc.resolve_data` (zero raw English fallback or raw tag IDs).
static func format_node_warning(nw: Dictionary, fallback_art_name: String, l: Loc) -> String:
	var node_n: int = int(nw.get("node", 0))
	var code: String = str(nw.get("code", "")).strip_edges().to_lower()
	var art_id: String = str(nw.get("art", "")).strip_edges()
	var disp_art: String = fallback_art_name.strip_edges()
	if l != null and art_id != "":
		var resolved_art: String = l.resolve_data(
			"combat_library", art_id, "name", {"name": disp_art}, "en"
		).strip_edges()
		if resolved_art != "":
			disp_art = resolved_art
	if disp_art == "" and art_id != "":
		disp_art = FightLog.humanize_id(art_id)
	match code:
		"phu_bao_unslotted":
			return _trf_with_loc(
				l,
				"ui.formation.warn_phu_bao_unslotted",
				"Node {node}: no Talisman Treasure is currently slotted.",
				{"node": node_n}
			)
		"phu_bao_ignores_mod":
			var rkey: String = str(nw.get("rule_key", nw.get("key", ""))).strip_edges()
			var stat_lbl: String = ""
			if rkey != "":
				if l != null:
					stat_lbl = l.resolve_optional_data("character_stat_labels", rkey, "name").strip_edges()
				if stat_lbl == "":
					stat_lbl = HudReadouts.t_dyn(FightLog.humanize_id(rkey), l)
			else:
				stat_lbl = _trf_with_loc(l, "ui.formation.warn_mod_generic", "node modifier")
			return _trf_with_loc(
				l,
				"ui.formation.warn_phu_bao_ignores_mod",
				"Node {node}: Talisman Treasure ignores {stat} bonuses (only drawback penalties & gate conditions apply).",
				{"node": node_n, "stat": stat_lbl}
			)
		"phu_bao_feed_ignored":
			return _trf_with_loc(
				l,
				"ui.formation.warn_phu_bao_feed_ignored",
				"Node {node}: cooldown feed links do not trigger on a Talisman Treasure.",
				{"node": node_n}
			)
		"free_slot_art_ignored":
			return _trf_with_loc(
				l,
				"ui.formation.warn_free_slot_art_ignored",
				"Node {node}: free-slot talisman or art cannot occupy a formation node.",
				{"node": node_n}
			)
		"scope_mismatch":
			var loc_tags := PackedStringArray()
			for raw_t in Array(nw.get("missing_tags", [])):
				var t_lbl: String = _localize_tag_id(str(raw_t), l)
				if t_lbl != "":
					loc_tags.append(t_lbl)
			if loc_tags.is_empty():
				return _trf_with_loc(
					l,
					"ui.formation.warn_scope_mismatch_generic",
					"Node {node}: {art} does not match this node's required tag; node modifier will not apply.",
					{"node": node_n, "art": disp_art}
				)
			return _trf_with_loc(
				l,
				"ui.formation.warn_scope_mismatch",
				"Node {node}: {art} lacks required tag(s) ({tags}); node modifier will not apply.",
				{"node": node_n, "art": disp_art, "tags": ", ".join(loc_tags)}
			)
		"adj_tag_unmet":
			var req_lbl: String = _localize_tag_id(str(nw.get("required_tag", "")), l)
			if req_lbl == "":
				return _trf_with_loc(
					l,
					"ui.formation.warn_adj_tag_unmet_generic",
					"Node {node}: no adjacent open node satisfies this adjacency tag; bonus inactive.",
					{"node": node_n}
				)
			return _trf_with_loc(
				l,
				"ui.formation.warn_adj_tag_unmet",
				"Node {node}: no adjacent open node holds a {tag} art; adjacency bonus inactive.",
				{"node": node_n, "tag": req_lbl}
			)
		_:
			return _trf_with_loc(
				l,
				"ui.formation.warn_generic",
				"Node {node}: formation rule condition is unmet.",
				{"node": node_n}
			)


## Returns node compatibility warnings from [method GameQuery.diagram_view] (`node_warnings`).
func node_warnings() -> Array:
	return Array(view.get("node_warnings", [])).duplicate(true)


## Counts unique regular arts placed in open nodes of [member view] (matching [method Diagrams.placed_count]).
func placed_art_count() -> int:
	var seen: Dictionary = {}
	for raw_nd in Array(view.get("nodes", [])):
		if not (raw_nd is Dictionary):
			continue
		var nd: Dictionary = raw_nd as Dictionary
		if not bool(nd.get("open", true)):
			continue
		if bool(nd.get("is_phu_bao", false)) or bool(nd.get("is_talisman", false)):
			continue
		var aid: String = str(nd.get("art", "")).strip_edges()
		if aid == "" or aid == "phu_bao":
			continue
		seen[aid] = true
	return seen.size()


## Looks up a curated regular-art guard preset by [param preset_id] (defaults to `"always"`).
static func guard_preset_by_id(preset_id: String) -> Dictionary:
	var pid: String = preset_id.strip_edges().to_lower()
	for raw_g in REGULAR_ART_GUARDS:
		var gd_row: Dictionary = raw_g as Dictionary
		if str(gd_row.get("id", "")) == pid:
			return gd_row.duplicate(true)
	return (REGULAR_ART_GUARDS[0] as Dictionary).duplicate(true)


## Matches a persisted [param guard_spec] array back to its curated preset ID (or `"always"`).
static func guard_preset_for_spec(guard_spec: Array) -> String:
	if guard_spec.is_empty():
		return "always"
	var first_v: Variant = guard_spec[0]
	if not (first_v is Dictionary):
		return "always"
	var first: Dictionary = first_v as Dictionary
	var rk: String = str(first.get("read", "")).strip_edges()
	var op: String = str(first.get("op", "")).strip_edges()
	var val: float = float(first.get("value", 0.0))
	for raw_g in REGULAR_ART_GUARDS:
		var gd_row: Dictionary = raw_g as Dictionary
		var gs: Array = Array(gd_row.get("guard_spec", []))
		if gs.size() == 1 and gs[0] is Dictionary:
			var g0: Dictionary = gs[0] as Dictionary
			if (
				str(g0.get("read", "")) == rk
				and str(g0.get("op", "")) == op
				and is_equal_approx(float(g0.get("value", 0.0)), val)
			):
				return str(gd_row.get("id", "always"))
	return "always"


## Summarizes the active guard policy layers for [param art] (`innate`, `automatic`, `diagram`, `user`)
## so players clearly see whether built-in automatic timing, an innate art rule, a formation node gate,
## or an explicit user gambit override governs casting.
static func describe_guard_layers(
	art: Dictionary, active_pid: String = "always", loc_ref: Loc = null
) -> Dictionary:
	var pid: String = active_pid.strip_edges().to_lower()
	if pid == "":
		var raw_g: Variant = art.get("guard_spec", art.get("guards", []))
		pid = guard_preset_for_spec(raw_g as Array) if raw_g is Array else "always"
	var has_user: bool = pid != "always"
	var innate_arr: Array = Array(art.get("innate_guards", art.get("art_guards", [])))
	var has_innate: bool = bool(art.get("has_innate_guard", false)) or not innate_arr.is_empty()
	var diag_gate: String = str(art.get("diagram_guard", art.get("node_gate", ""))).strip_edges()
	var has_diagram: bool = bool(art.get("has_diagram_gate", false)) or diag_gate != ""
	var layers: Array[String] = []
	var lines: PackedStringArray = PackedStringArray()
	if has_innate:
		layers.append("innate")
		lines.append(
			_trf_with_loc(
				loc_ref,
				"ui.formation.guard_layer.innate",
				"Innate Guard: Art's built-in condition always applies."
			)
		)
	if has_diagram:
		layers.append("diagram")
		lines.append(
			_trf_with_loc(
				loc_ref,
				"ui.formation.guard_layer.diagram",
				"Diagram Gate: Formation node condition ({gate}) also applies.",
				{"gate": diag_gate if diag_gate != "" else "node"}
			)
		)
	if has_user:
		layers.append("user")
		var gp: Dictionary = guard_preset_by_id(pid)
		var g_lbl: String = _trf_with_loc(loc_ref, str(gp.get("key", "")), str(gp.get("fallback", pid)))
		lines.append(
			_trf_with_loc(
				loc_ref,
				"ui.formation.guard_layer.user",
				"User Gambit: {guard} (overrides Automatic smart timing).",
				{"guard": g_lbl}
			)
		)
	else:
		layers.append("automatic")
		lines.append(
			_trf_with_loc(
				loc_ref,
				"ui.formation.guard_layer.automatic",
				"Automatic: Uses built-in smart timing when ready and affordable."
			)
		)
	var badge_parts: PackedStringArray = PackedStringArray()
	if has_user:
		badge_parts.append(_trf_with_loc(loc_ref, "ui.formation.guard_badge.user", "User"))
	else:
		badge_parts.append(_trf_with_loc(loc_ref, "ui.formation.guard_badge.auto", "Auto"))
	if has_innate:
		badge_parts.append(_trf_with_loc(loc_ref, "ui.formation.guard_badge.innate", "Innate"))
	if has_diagram:
		badge_parts.append(_trf_with_loc(loc_ref, "ui.formation.guard_badge.diagram", "Gate"))
	return {
		"active_layer": "user" if has_user else "automatic",
		"layers": layers,
		"has_user": has_user,
		"has_innate": has_innate,
		"has_diagram": has_diagram,
		"badge_text": " · ".join(badge_parts),
		"lines": lines,
		"summary": "\n".join(lines),
	}


## Builds a compact per-art control row providing a curated Pre-Committed Guard / Gambit selector
## (1 optional guard per regular art) and optional Plain-Row priority Up/Down reorder buttons.
static func build_art_controls_row(
	art: Dictionary,
	idx: int,
	total: int,
	can_edit: bool,
	show_reorder: bool,
	loc_ref: Loc = null,
	on_guard: Callable = Callable(),
	on_move: Callable = Callable(),
	current_preset_id: String = ""
) -> HBoxContainer:
	var aid: String = str(art.get("id", ""))
	var row := _UI.hbox(null, 4, "ArtControls_" + aid)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var guard_opt := OptionButton.new()
	guard_opt.name = "ArtGuardSelect_" + aid
	guard_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guard_opt.custom_minimum_size = Vector2(110, 26)
	guard_opt.disabled = not can_edit
	guard_opt.add_theme_font_size_override(&"font_size", 11)
	var active_pid: String = current_preset_id.strip_edges().to_lower()
	if active_pid == "":
		var raw_g: Variant = art.get("guard_spec", art.get("guards", []))
		active_pid = guard_preset_for_spec(raw_g as Array) if raw_g is Array else "always"
	var sel_idx: int = 0
	for gi in REGULAR_ART_GUARDS.size():
		var gp: Dictionary = REGULAR_ART_GUARDS[gi] as Dictionary
		var g_lbl: String = _trf_with_loc(loc_ref, str(gp.get("key", "")), str(gp.get("fallback", "")))
		guard_opt.add_item(g_lbl, gi)
		guard_opt.set_item_metadata(gi, str(gp.get("id", "always")))
		if str(gp.get("id", "")) == active_pid:
			sel_idx = gi
	guard_opt.select(sel_idx)
	var layer_info: Dictionary = describe_guard_layers(art, active_pid, loc_ref)
	TooltipLayer.set_tip(
		guard_opt,
		{
			"title": _trf_with_loc(loc_ref, "ui.formation.guard_tip_title", "Pre-Committed Guard / Gambit"),
			"fact": str(layer_info["badge_text"]),
			"summary": str(layer_info["summary"]),
		}
	)
	var badge_lbl := Label.new()
	badge_lbl.name = "ArtGuardLayerBadge_" + aid
	badge_lbl.text = str(layer_info["badge_text"])
	badge_lbl.add_theme_font_size_override(&"font_size", 10)
	badge_lbl.add_theme_color_override(
		&"font_color",
		Color("#E6C068") if bool(layer_info["has_user"]) else Color("#B8A583")
	)
	badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(
		badge_lbl,
		{
			"title": _trf_with_loc(loc_ref, "ui.formation.guard_layers_title", "Active Guard Layers"),
			"summary": str(layer_info["summary"]),
		}
	)
	guard_opt.item_selected.connect(
		func(selected_i: int):
			var pid: String = str(guard_opt.get_item_metadata(selected_i))
			var preset: Dictionary = guard_preset_by_id(pid)
			var upd: Dictionary = describe_guard_layers(art, pid, loc_ref)
			badge_lbl.text = str(upd["badge_text"])
			badge_lbl.add_theme_color_override(
				&"font_color",
				Color("#E6C068") if bool(upd["has_user"]) else Color("#B8A583")
			)
			TooltipLayer.set_tip(
				guard_opt,
				{
					"title": _trf_with_loc(loc_ref, "ui.formation.guard_tip_title", "Pre-Committed Guard / Gambit"),
					"fact": str(upd["badge_text"]),
					"summary": str(upd["summary"]),
				}
			)
			if on_guard.is_valid():
				on_guard.call(aid, pid, Array(preset.get("guard_spec", [])).duplicate(true))
	)
	guard_opt.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	for tr_child in guard_opt.find_children("*", "TextureRect", true, false):
		(tr_child as TextureRect).texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	row.add_child(guard_opt)
	row.add_child(badge_lbl)
	if show_reorder:
		var up_btn := _UI.btn(
			row,
			"↑",
			func():
				if on_move.is_valid():
					on_move.call(aid, -1),
			"ArtMoveUp_" + aid,
			&"",
			Vector2(26, 26),
			{
				"title": _trf_with_loc(loc_ref, "ui.formation.priority_up", "Move Priority Up"),
				"summary": _trf_with_loc(loc_ref, "ui.formation.priority_tip", "Reorders Plain-Row firing priority."),
			},
			(not can_edit) or idx <= 0,
			12
		)
		up_btn.accessibility_name = _trf_with_loc(loc_ref, "ui.formation.priority_up", "Move Priority Up")
		var dn_btn := _UI.btn(
			row,
			"↓",
			func():
				if on_move.is_valid():
					on_move.call(aid, 1),
			"ArtMoveDown_" + aid,
			&"",
			Vector2(26, 26),
			{
				"title": _trf_with_loc(loc_ref, "ui.formation.priority_down", "Move Priority Down"),
				"summary": _trf_with_loc(loc_ref, "ui.formation.priority_tip", "Reorders Plain-Row firing priority."),
			},
			(not can_edit) or idx >= total - 1,
			12
		)
		dn_btn.accessibility_name = _trf_with_loc(loc_ref, "ui.formation.priority_down", "Move Priority Down")
	return row


## Polarity colour respecting red-green colourblind mode (Okabe-Ito sky-blue / vermilion / rose-purple).
func polarity_color(polarity: String) -> Color:
	var table: Dictionary = POL_CB if is_colourblind() else POL
	return table.get(polarity, GOLD) as Color


## Distinct non-colour geometric badge shape per polarity (`"+" -> "diamond"`, `"-" -> "square"`, `"?" -> "circle"`).
static func polarity_shape(polarity: String) -> String:
	match polarity:
		"+":
			return "diamond"
		"-":
			return "square"
		"?":
			return "circle"
	return "circle"


## Returns `{color, shape, mark, colourblind}` describing how [param polarity] is drawn (for tests & accessibility).
func polarity_badge_info(polarity: String) -> Dictionary:
	return {
		"color": polarity_color(polarity),
		"shape": polarity_shape(polarity),
		"mark": {"+": "+", "-": "−", "?": "?"}.get(polarity, ""),
		"colourblind": is_colourblind(),
	}


## The bounding rectangles of feed labels placed during the last draw.
func feed_label_rects() -> Array[Rect2]:
	return _label_rects.duplicate()


## Sets an externally hovered node (1-based; 0 clears), e.g. when hovering an art card in YOUR ARTS,
## so its connected feed timing pills and links illuminate on the board.
func set_hovered_node(n: int) -> void:
	var next: int = maxi(0, n)
	if next == _external_hover_node:
		return
	_external_hover_node = next
	_redraw_both()


## The 1-based node whose connected feed timing pills should currently be shown (0 at rest).
func active_feed_node() -> int:
	if _hovered_node > 0:
		return _hovered_node
	if _external_hover_node > 0:
		return _external_hover_node
	var nodes_arr: Array = Array(view.get("nodes", []))
	for i in _buttons.size():
		var btn: Button = _buttons[i] as Button
		if btn != null and is_instance_valid(btn) and btn.has_focus():
			return (
				int((nodes_arr[i] as Dictionary).get("n", i + 1))
				if (i < nodes_arr.size() and nodes_arr[i] is Dictionary)
				else i + 1
			)
	for k in _attached:
		var att: Control = _attached[k] as Control
		if att != null and is_instance_valid(att) and att.has_focus():
			return int(k)
	return selected if selected > 0 else 0


## Draws [param tex] clipped cleanly inside a circle at [param center] with radius [param radius].
static func draw_circle_icon(
	ci: CanvasItem, tex: Texture2D, center: Vector2, radius: float, modulate: Color = Color.WHITE, segments: int = 36
) -> void:
	if tex == null or radius <= 0.0:
		return
	var n: int = maxi(8, segments)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	pts.resize(n)
	uvs.resize(n)
	cols.resize(n)
	for i in n:
		var a: float = TAU * float(i) / float(n)
		var dir := Vector2(cos(a), sin(a))
		pts[i] = center + dir * radius
		uvs[i] = Vector2(0.5, 0.5) + dir * 0.5
		cols[i] = modulate
	ci.draw_polygon(pts, cols, uvs, tex)


## Lays [param c] over node [param n] (it becomes this board's child and follows its layout).
func attach(n: int, c: Control) -> void:
	if c.get_parent() != self:
		add_child(c)
	_attached[n] = c
	_wire_attached_hover(n, c)
	var btn: Button = node_button(n)
	if btn != null and c.focus_mode != Control.FOCUS_NONE:
		btn.focus_mode = Control.FOCUS_NONE
	_raise_pip_overlay()
	_layout()
	_redraw_both()


func _redraw_both() -> void:
	queue_redraw()
	_pip_overlay.queue_redraw()


func _wire_attached_hover(n: int, c: Control) -> void:
	if c.has_meta(_ATTACH_HOVER_META):
		var old_h: Dictionary = c.get_meta(_ATTACH_HOVER_META) as Dictionary
		for pair in [
			[c.mouse_entered, "enter"], [c.mouse_exited, "exit"], [c.focus_entered, "focus"], [c.focus_exited, "focus"]
		]:
			if old_h.has(pair[1]) and (pair[0] as Signal).is_connected(old_h[pair[1]]):
				(pair[0] as Signal).disconnect(old_h[pair[1]])
	var on_enter := func():
		_hovered_node = n
		_redraw_both()
	var on_exit := func():
		if _hovered_node == n:
			_hovered_node = 0
			_redraw_both()
	var on_focus := _redraw_both
	c.mouse_entered.connect(on_enter)
	c.mouse_exited.connect(on_exit)
	c.focus_entered.connect(on_focus)
	c.focus_exited.connect(on_focus)
	c.set_meta(_ATTACH_HOVER_META, {"enter": on_enter, "exit": on_exit, "focus": on_focus})


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	custom_minimum_size = Vector2(180, 120)
	_pip_overlay.name = "PipOverlay"
	_pip_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pip_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pip_overlay.draw.connect(_draw_pip_overlay)
	add_child(_pip_overlay)


func _raise_pip_overlay() -> void:
	if _pip_overlay.get_parent() == self:
		move_child(_pip_overlay, get_child_count() - 1)


## Shows [param v] (a diagram view).
func show_view(v: Dictionary) -> void:
	view = v
	var nodes_arr: Array = Array(v.get("nodes", []))
	if _hovered_node > nodes_arr.size():
		_hovered_node = 0
	if _external_hover_node > nodes_arr.size():
		_external_hover_node = 0
	for b in _buttons:
		b.queue_free()
	_buttons.clear()
	var empty := StyleBoxEmpty.new()
	for nd in nodes_arr if not thumb else []:
		var n: int = int(nd.n)
		var att: Control = _attached.get(n, null) as Control
		var b := Button.new()
		b.name = "Node_%d" % n
		b.flat = true
		b.focus_mode = (
			Control.FOCUS_NONE if (att != null and att.focus_mode != Control.FOCUS_NONE) else Control.FOCUS_ALL
		)
		b.mouse_filter = Control.MOUSE_FILTER_STOP
		b.accessibility_name = _node_words(nd)
		var is_open: bool = bool(nd.get("open", true))
		b.pressed.connect(
			func():
				if is_open:
					node_pressed.emit(n)
		)
		_wire_attached_hover(n, b)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(st, empty)
		var note: String = (
			("  ·  " + _tr("ui.formation.unarmed_dimmed"))
			if bool(nd.get("unarmed", false))
			else (("  ·  " + _tr("ui.formation.exhausted")) if bool(nd.get("exhausted", false)) else "")
		)
		var node_tip: Dictionary = {
			"title":
			(
				_tr("ui.formation.node", {"p0": n})
				+ ("  ·  " + str(nd.art_name) if str(nd.get("art_name", "")) != "" else "")
			),
			"fact":
			(
				{
					"+": _tr("ui.formation.benefit"),
					"-": _tr("ui.formation.drawback"),
					"?": _tr("ui.formation.condition")
				}
				. get(
					str(nd.polarity),
					(
						_tr("ui.formation.talisman")
						if (bool(nd.get("is_talisman", false)) or bool(nd.get("is_phu_bao", false)))
						else ""
					)
				)
			),
			"summary":
			(
				str(nd.words)
				+ note
				+ ("" if bool(nd.open) else "  ·  " + _tr("ui.formation.opens_at_level", {"p0": int(nd.unlock)}))
			),
		}
		var node_warns: Array = Array(nd.get("warnings", []))
		var l_node: Loc = _loc()
		if not node_warns.is_empty():
			var wlines: Array = []
			for raw_nw in node_warns:
				if raw_nw is Dictionary:
					var nw_d: Dictionary = (raw_nw as Dictionary).duplicate()
					if not nw_d.has("node"):
						nw_d["node"] = n
					if not nw_d.has("art"):
						nw_d["art"] = str(nd.get("art", ""))
					var fmt_w: String = format_node_warning(nw_d, str(nd.get("art_name", "")), l_node)
					if fmt_w != "":
						wlines.append(fmt_w)
			if not wlines.is_empty():
				node_tip["lines"] = wlines
		var node_art_id: String = str(nd.get("art", "")).strip_edges()
		var node_lore: String = (
			l_node.resolve_optional_data("combat_library", node_art_id, "lore")
			if (l_node != null and node_art_id != "")
			else ""
		)
		if node_lore != "":
			node_tip["lore"] = node_lore
		TooltipLayer.set_tip(b, node_tip)
		add_child(b)
		_buttons.append(b)
	_raise_pip_overlay()
	if not thumb and bool(v.get("plain", false)):
		var compact_h: float = clampf(node_px * 2.4 + 28.0, 74.0, 108.0)
		if custom_minimum_size.y > compact_h or custom_minimum_size.y <= 0.0:
			custom_minimum_size.y = compact_h
	_layout()
	_redraw_both()


## The button of node [param n] (1-based; null when none), for tests and the fight screen.
func node_button(n: int) -> Button:
	return _buttons[n - 1] if n >= 1 and n <= _buttons.size() else null


## Node [param n]'s rect in this control (the fight screen lays its slot widget over it).
func node_rect(n: int) -> Rect2:
	var b: Button = node_button(n)
	return Rect2(b.position, b.size) if b != null else Rect2()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()
		_redraw_both()


var _sc: float = 1.0
var _off := Vector2.ZERO
var _r: float = 22.0


func _fit() -> void:
	var pts: Array = []
	for nd in Array(view.get("nodes", [])):
		pts.append(Vector2(float(nd.pos[0]), float(nd.pos[1])))
	for f in Array(view.get("figure", [])):
		pts.append_array(_figure_extent(f))
	if pts.is_empty():
		_sc = 1.0
		_off = size * 0.5
		return
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var span := Vector2(maxf(hi.x - lo.x, 0.8), maxf(hi.y - lo.y, 0.8))
	var pad: float = node_px * 1.85 if not thumb else 6.0
	var pad_y: float = maxf(node_px * 1.45, node_px + 10.0) if not thumb else 6.0
	var sy: float = (size.y - pad_y * 2.0) / span.y if hi.y - lo.y > 0.05 else INF
	_sc = minf((size.x - pad * 2.0) / span.x, sy)
	if not thumb:
		_sc = minf(_sc, node_px * 4.8)
	_sc = maxf(_sc, 1.0)
	_r = clampf(minf(node_px, _sc * (0.38 if not thumb else 0.32)), 11.0 if not thumb else 2.0, node_px)
	_off = size * 0.5 - (lo + hi) * 0.5 * _sc


func _figure_extent(f: Dictionary) -> Array:
	var out: Array = []
	for key in ["c", "from", "to"]:
		if f.has(key):
			out.append(Vector2(float(f[key][0]), float(f[key][1])))
	for p in Array(f.get("points", [])):
		out.append(Vector2(float(p[0]), float(p[1])))
	var r: float = float(
		f.get(
			"r",
			f.get(
				"r1", f.get("size", 0.0) * 0.5 if f.has("size") else (f.get("len", 0.0) * 0.5 if f.has("len") else 0.0)
			)
		)
	)
	if f.has("c") and r > 0.0:
		var c := Vector2(float(f.c[0]), float(f.c[1]))
		out.append_array([c - Vector2(r, r), c + Vector2(r, r)])
	return out


func _t(p: Variant) -> Vector2:
	return Vector2(float(p[0]), float(p[1])) * _sc + _off


func _layout() -> void:
	_fit()
	var nodes: Array = view.get("nodes", [])
	var hit_d: float = maxf(32.0, _r * 2.0)
	for i in _buttons.size():
		_buttons[i].position = _t(nodes[i].pos) - Vector2(hit_d, hit_d) * 0.5
		_buttons[i].size = Vector2(hit_d, hit_d)
	for n in _attached:
		if int(n) >= 1 and int(n) <= nodes.size():
			var c2: Vector2 = _t(nodes[int(n) - 1].pos)
			(_attached[n] as Control).position = c2 - Vector2(_r, _r)
			(_attached[n] as Control).size = Vector2(_r, _r) * 2.0


static func _board_vignette() -> GradientTexture2D:
	if _vignette_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.42, 0.29, 0.16, 0.34))
		g.set_color(1, Color(0.07, 0.04, 0.024, 0.56))
		g.add_point(0.55, Color(0.20, 0.13, 0.08, 0.14))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 128
		gt.height = 128
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.05, 1.05)
		_vignette_tex = gt
	return _vignette_tex


static func _bagua_watermark() -> Texture2D:
	if not _bagua_checked:
		_bagua_checked = true
		if ResourceLoader.exists(WATERMARK_BAGUA_PATH):
			_bagua_tex = load(WATERMARK_BAGUA_PATH) as Texture2D
	return _bagua_tex


func _draw_rosewood_backdrop(board_r: Rect2, a: float, plain_mode: bool) -> void:
	draw_rect(board_r, BOARD)
	draw_texture_rect(_board_vignette(), board_r, false)
	var inner_r: Rect2 = board_r.grow(-4.0)
	if inner_r.size.x > 12.0 and inner_r.size.y > 12.0:
		draw_rect(inner_r, Color(BOARD_INNER_FILL, 0.42 * a))
		draw_rect(inner_r, Color(GOLD, (0.20 if plain_mode else 0.26) * a), false, 1.0)
	var wm: Texture2D = _bagua_watermark()
	if wm != null and board_r.size.x >= 60.0 and board_r.size.y >= 48.0:
		var wm_side: float = minf(board_r.size.x * 0.72, board_r.size.y * 0.86)
		var wm_r := Rect2((board_r.size - Vector2(wm_side, wm_side)) * 0.5, Vector2(wm_side, wm_side))
		draw_texture_rect(wm, wm_r, false, Color(0.92, 0.78, 0.52, (0.08 if plain_mode else 0.12) * a))
	var c_mid: Vector2 = board_r.size * 0.5
	var compass_r: float = minf(board_r.size.x, board_r.size.y) * 0.40
	if not plain_mode and compass_r >= 24.0:
		draw_arc(c_mid, compass_r, 0.0, TAU, 56, Color(GOLD, 0.13 * a), 1.0, true)
		draw_arc(c_mid, compass_r * 0.66, 0.0, TAU, 48, Color(GOLD, 0.09 * a), 1.0, true)
	draw_rect(board_r.grow(-0.5), Color(GOLD, 0.58 * a), false, 1.5)
	var tick: float = 9.0
	for corner in [
		[Vector2(3.0, 3.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0)],
		[Vector2(board_r.size.x - 3.0, 3.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0)],
		[Vector2(3.0, board_r.size.y - 3.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0)],
		[Vector2(board_r.size.x - 3.0, board_r.size.y - 3.0), Vector2(-1.0, 0.0), Vector2(0.0, -1.0)],
	]:
		var cp: Vector2 = corner[0]
		var dx: Vector2 = corner[1]
		var dy: Vector2 = corner[2]
		draw_line(cp, cp + dx * tick, Color(GOLD, 0.65 * a), 1.4, true)
		draw_line(cp, cp + dy * tick, Color(GOLD, 0.65 * a), 1.4, true)


func _draw_plain_row_seal(board_r: Rect2, has_nodes: bool, a: float) -> void:
	if _font == null or board_r.size.x < 80.0 or board_r.size.y < 36.0:
		return
	var seal_txt: String = _tr("ui.formation.plain_row_seal")
	var fs: int = 11 if has_nodes else 12
	var ts: Vector2 = _font.get_string_size(seal_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pill_w: float = minf(board_r.size.x - 20.0, ts.x + 18.0)
	var pill_h: float = 18.0 if has_nodes else 22.0
	var pill_y: float = 6.0 if has_nodes else maxf(8.0, board_r.size.y * 0.5 - pill_h * 0.5 - 8.0)
	var pr := Rect2(Vector2((board_r.size.x - pill_w) * 0.5, pill_y), Vector2(pill_w, pill_h))
	draw_rect(pr, Color(PLAIN_RAIL_BG, 0.84 * a))
	draw_rect(pr, Color(GOLD, 0.52 * a), false, 1.0)
	draw_string(
		_font,
		Vector2(
			pr.position.x + (pr.size.x - minf(ts.x, pr.size.x - 10.0)) * 0.5,
			pr.position.y + (pr.size.y + _font.get_ascent(fs) - _font.get_descent(fs)) * 0.5
		),
		seal_txt,
		HORIZONTAL_ALIGNMENT_LEFT,
		pr.size.x - 10.0,
		fs,
		Color(0.91, 0.83, 0.66, 0.88 * a)
	)
	if not has_nodes and board_r.size.y >= 64.0:
		var hint_txt: String = _tr("ui.formation.plain_row_hint")
		var hfs: int = 11
		var hts: Vector2 = _font.get_string_size(hint_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, hfs)
		var hx: float = maxf(10.0, (board_r.size.x - minf(hts.x, board_r.size.x - 20.0)) * 0.5)
		draw_string(
			_font,
			Vector2(hx, pr.end.y + 16.0),
			hint_txt,
			HORIZONTAL_ALIGNMENT_LEFT,
			board_r.size.x - 20.0,
			hfs,
			Color(0.82, 0.74, 0.59, 0.76 * a)
		)


func _draw() -> void:
	if _font == null:
		_font = get_theme_default_font()
	var plain_mode: bool = is_plain_row()
	if not thumb:
		var board_r := Rect2(Vector2.ZERO, size)
		_draw_rosewood_backdrop(board_r, dim, plain_mode)
	_label_rects.clear()
	if view.is_empty():
		if not thumb:
			_draw_plain_row_seal(Rect2(Vector2.ZERO, size), false, dim)
		return
	if thumb:
		_draw_thumb()
		return
	var a: float = dim
	var nodes_v: Array = Array(view.get("nodes", []))
	if plain_mode:
		_draw_plain_row_seal(Rect2(Vector2.ZERO, size), not nodes_v.is_empty(), a)
		if nodes_v.is_empty():
			return
	for f in Array(view.get("figure", [])):
		for ln in _figure_lines(f):
			if ln.size() >= 2:
				draw_polyline(ln, Color(GOLD, 0.16 * a), 7.0, true)
				draw_polyline(ln, Color(GOLD, 0.78 * a), 1.6, true)
		if str(f.shape) == "stars":
			var rnd := RandomNumberGenerator.new()
			rnd.seed = 7
			var c := Vector2(float(f.c[0]), float(f.c[1]))
			for i in int(f.n):
				var ang: float = rnd.randf_range(0.0, TAU)
				var rr: float = float(f.r) * sqrt(rnd.randf_range(0.05, 1.0))
				draw_circle(_t([c.x + rr * cos(ang), c.y + rr * sin(ang)]), 1.6, Color(0.94, 0.88, 0.7, 0.85 * a))
	var active_n: int = active_feed_node()
	var hover_n: int = _hovered_node if _hovered_node > 0 else _external_hover_node
	var nodes: Array = view.get("nodes", [])
	var pending_labels: Array = []
	for l in Array(view.get("links", [])):
		var la: int = int(l.get("a", l.get("from", 0)))
		var lb: int = int(l.get("b", l.get("to", 0)))
		if la < 1 or la > nodes.size() or lb < 1 or lb > nodes.size():
			continue
		var pa: Vector2 = _t(nodes[la - 1].pos)
		var pb: Vector2 = _t(nodes[lb - 1].pos)
		var cut := PackedVector2Array()
		for p in _bez(pa, pb, float(l.get("bend", 0.0))):
			if p.distance_to(pa) > _r + 3.0 and p.distance_to(pb) > _r + 7.0:
				cut.append(p)
		if cut.size() < 2:
			continue
		var open: bool = bool(l.get("open", true))
		var is_feed: bool = str(l.kind) == "feed"
		var connected: bool = active_n > 0 and (la == active_n or lb == active_n)
		var col: Color = FEED if is_feed else ADJ
		var stroke_w: float = (2.4 if open else 2.0) + (0.6 if connected else 0.0)
		var arrow_w: float = 3.0 if connected else 2.4
		col.a = (
			((1.0 if open else 0.78) if connected else ((0.95 if open else 0.45) * (0.38 if active_n > 0 else 1.0))) * a
		)
		if is_feed and open:
			draw_polyline(
				cut,
				Color(FEED, ((0.28 if connected else 0.18 * 0.38) if active_n > 0 else 0.18) * a),
				7.5 if connected else 7.0,
				true
			)
		elif is_feed and connected:
			draw_polyline(cut, Color(FEED, 0.14 * a), 5.5, true)
		if open:
			draw_polyline(cut, col, stroke_w, true)
		else:
			_dashed(cut, col, stroke_w)
		if is_feed:
			var e: Vector2 = cut[cut.size() - 1]
			var d: Vector2 = (e - cut[cut.size() - 2]).normalized()
			for da in [2.6, -2.6]:
				draw_line(e, e + d.rotated(da) * (10.5 if connected else 10.0), col, arrow_w, true)
			if labels and connected:
				pending_labels.append(
					{"cut": cut, "pa": pa, "pb": pb, "seconds": float(l.seconds), "unlock": int(l.unlock), "open": open}
				)
	var node_circles: Array = []
	var collar: float = clampf(_r * 0.15, 2.5, 4.0)
	for nd in nodes:
		var c: Vector2 = _t(nd.pos)
		node_circles.append([c, _r + collar + 3.0])
		var open: bool = bool(nd.open)
		var is_pb: bool = bool(nd.get("is_phu_bao", false))
		var is_tal: bool = is_pb or bool(nd.get("is_talisman", false))
		var tal_empty: bool = is_tal and (bool(nd.get("unarmed", false)) or bool(nd.get("exhausted", false)))
		var pol_key: String = str(nd.polarity)
		var pol: Color = BRONZE if is_tal else polarity_color(pol_key)
		var bezel_col: Color = (
			Color(BRONZE, (0.35 if tal_empty else 0.85) * a)
			if is_tal
			else (Color(BEZEL_OPEN, a) if open else Color(BEZEL_CLOSED, 0.90 * a))
		)
		if int(nd.n) == selected:
			draw_arc(c, _r + collar + 3.5, 0.0, TAU, 48, Color(SELECT_HALO_GLOW, 0.45 * a), 6.0, true)
		elif int(nd.n) == hover_n:
			draw_arc(c, _r + collar + 3.2, 0.0, TAU, 48, Color(FEED, 0.32 * a), 5.5, true)
		draw_circle(c, _r + collar, Color(COLLAR_OBSIDIAN, a))
		draw_arc(c, _r + collar, 0.0, TAU, 44, bezel_col, 1.8, true)
		draw_circle(c, _r, Color(0.08, 0.06, 0.05, a) if tal_empty else Color(COLLAR_OBSIDIAN, a))
		if int(nd.n) == selected:
			draw_arc(c, _r + collar + 1.4, 0.0, TAU, 48, Color(BOARD, a), 1.5, true)
			draw_arc(c, _r + collar + 3.0, 0.0, TAU, 48, Color(SELECT_HALO_RING, a), 3.0, true)
			for k_tick in 4:
				var dir_t := Vector2(cos(PI * 0.5 * float(k_tick)), sin(PI * 0.5 * float(k_tick)))
				draw_line(
					c + dir_t * (_r + collar + 1.5),
					c + dir_t * (_r + collar + 5.5),
					Color(SELECT_HALO_RING, a),
					2.2,
					true
				)
		elif int(nd.n) == hover_n:
			draw_arc(c, _r + collar + 1.8, 0.0, TAU, 48, Color(0.84, 0.95, 1.0, 0.85 * a), 2.0, true)
		var tex: Texture2D = Illustrated.tex(str(nd.get("icon", ""))) if str(nd.get("icon", "")) != "" else null
		if open and draw_icons:
			if tex != null:
				draw_circle_icon(self, tex, c, maxf(1.0, _r - 1.5), Color(1, 1, 1, (0.35 if tal_empty else 1.0) * a))
			elif is_pb:
				var br := Rect2(
					c - Vector2(maxf(8.0, _r * 0.88), maxf(10.0, _r * 1.15)) * 0.5,
					Vector2(maxf(8.0, _r * 0.88), maxf(10.0, _r * 1.15))
				)
				var pb_a: float = (0.38 if tal_empty else 0.92) * a
				draw_rect(br, Color(PB_BANNER, pb_a))
				draw_rect(br.grow(-2.0), Color(PB_CREST, pb_a), false, 1.5)
				draw_circle(c, maxf(2.5, _r * 0.24), Color(PB_CREST, pb_a))
		if open and not tal_empty:
			draw_arc(c, _r, 0.0, TAU, 40, Color(pol, a), 2.6 if _r < 24.0 else 3.0, true)
			if is_colourblind() and pol_key == "-":
				for k_cb in 10:
					draw_arc(
						c,
						_r + 2.2,
						TAU * float(k_cb) / 10.0,
						TAU * (float(k_cb) + 0.45) / 10.0,
						4,
						Color(pol, 0.85 * a),
						1.4,
						true
					)
		else:
			var dash_col: Color = Color(BRONZE, 0.48 * a) if tal_empty else Color(0.6, 0.56, 0.5, a)
			for k in 12:
				draw_arc(c, _r, TAU * k / 12.0, TAU * (k + 0.55) / 12.0, 4, dash_col, 2.2, true)
		var badge_txt: String = str(nd.get("badge", ""))
		if badge_txt != "" and open and draw_icons:
			var bts: Vector2 = _font.get_string_size(badge_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			var bpw: float = minf(_r * 1.45, bts.x + 5.0)
			var bpr := Rect2(Vector2(c.x + _r - bpw, c.y + _r - 14.0), Vector2(bpw, 14.0))
			draw_rect(bpr, Color(PLATE_BG, PLATE_BG.a * a))
			draw_rect(bpr, Color(PLATE_EDGE, a), false, 1.0)
			draw_string(
				_font,
				Vector2(
					bpr.position.x + 2.5, bpr.position.y + (14.0 + _font.get_ascent(11) - _font.get_descent(11)) * 0.5
				),
				badge_txt,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				11,
				Color(PLATE_TEXT, (0.60 if tal_empty else 1.0) * a)
			)
		if str(nd.polarity) != "":
			node_circles.append([c + Vector2(_r * 0.74, -_r * 0.74), clampf(_r * 0.34, 6.5, 8.5) + 3.0])
	_draw_feed_labels(pending_labels, node_circles, nodes, a)


static func _draw_pip_shape(
	ci: CanvasItem, center: Vector2, radius: float, shape: String, fill: Color, rim: Color, collar: Color
) -> void:
	match shape:
		"diamond":
			var r_out: float = radius + 2.0
			var r_mid: float = radius + 1.0
			var pts_out := PackedVector2Array([
				center + Vector2(0.0, -r_out),
				center + Vector2(r_out, 0.0),
				center + Vector2(0.0, r_out),
				center + Vector2(-r_out, 0.0),
			])
			var pts_mid := PackedVector2Array([
				center + Vector2(0.0, -r_mid),
				center + Vector2(r_mid, 0.0),
				center + Vector2(0.0, r_mid),
				center + Vector2(-r_mid, 0.0),
			])
			var pts_in := PackedVector2Array([
				center + Vector2(0.0, -radius),
				center + Vector2(radius, 0.0),
				center + Vector2(0.0, radius),
				center + Vector2(-radius, 0.0),
			])
			ci.draw_colored_polygon(pts_out, collar)
			ci.draw_colored_polygon(pts_mid, rim)
			ci.draw_colored_polygon(pts_in, fill)
		"square":
			var s_out: float = radius * 0.92 + 2.0
			var s_mid: float = radius * 0.92 + 1.0
			var s_in: float = radius * 0.92
			ci.draw_rect(Rect2(center - Vector2(s_out, s_out), Vector2(s_out * 2.0, s_out * 2.0)), collar)
			ci.draw_rect(Rect2(center - Vector2(s_mid, s_mid), Vector2(s_mid * 2.0, s_mid * 2.0)), rim)
			ci.draw_rect(Rect2(center - Vector2(s_in, s_in), Vector2(s_in * 2.0, s_in * 2.0)), fill)
		_:
			ci.draw_circle(center, radius + 2.0, collar)
			ci.draw_circle(center, radius + 1.0, rim)
			ci.draw_circle(center, radius, fill)


func _draw_pip_overlay() -> void:
	if thumb or view.is_empty():
		return
	if _font == null:
		_font = get_theme_default_font()
	var a: float = dim
	var cb_on: bool = is_colourblind()
	var collar: float = clampf(_r * 0.15, 2.5, 4.0)
	for nd in Array(view.get("nodes", [])):
		var c: Vector2 = _t(nd.pos)
		var open: bool = bool(nd.open)
		var is_tal: bool = bool(nd.get("is_phu_bao", false)) or bool(nd.get("is_talisman", false))
		var pol_key: String = str(nd.polarity)
		var pol: Color = BRONZE if is_tal else polarity_color(pol_key)
		var btn: Button = node_button(int(nd.n))
		if btn != null and btn.has_focus():
			_pip_overlay.draw_arc(c, _r + collar + 7.5, 0.0, TAU, 48, Color(FOCUS_RING_OUTER, a), 2.0, true)
			_pip_overlay.draw_arc(c, _r + collar + 5.8, 0.0, TAU, 48, Color(FOCUS_RING_INNER, a), 1.5, true)
		if pol_key != "":
			var pip_r: float = clampf(_r * 0.36, 7.0, 9.0)
			var pip_fs: int = 12 if _r < 23.0 else 14
			var bp: Vector2 = c + Vector2(_r * 0.74, -_r * 0.74)
			var fill_col: Color = Color(pol, a) if open else Color(PIP_CLOSED_BG, a)
			var rim_col: Color = Color(BEZEL_OPEN, 0.92 * a) if open else Color(BEZEL_CLOSED, 0.75 * a)
			_draw_pip_shape(
				_pip_overlay,
				bp,
				pip_r,
				polarity_shape(pol_key),
				fill_col,
				rim_col,
				Color(COLLAR_OBSIDIAN, 0.92 * a)
			)
			var mark: String = {"+": "+", "-": "−", "?": "?"}.get(pol_key, "")
			if mark != "" and _font != null:
				var ink_col: Color = (
					Color(PIP_INK_LIGHT, a)
					if (open and cb_on and (pol_key == "+" or pol_key == "-"))
					else Color(PIP_INK, a)
				)
				var ms: Vector2 = _font.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, pip_fs)
				_pip_overlay.draw_string(
					_font,
					Vector2(bp.x - ms.x * 0.5, bp.y + (_font.get_ascent(pip_fs) - _font.get_descent(pip_fs)) * 0.5),
					mark,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					pip_fs,
					ink_col
				)
		if not open and labels and _font != null:
			var lock_fs: int = 12 if _r < 22.0 else 14
			var ltxt: String = "L%d" % int(nd.unlock)
			var ls: Vector2 = _font.get_string_size(ltxt, HORIZONTAL_ALIGNMENT_LEFT, -1, lock_fs)
			_pip_overlay.draw_string(
				_font,
				Vector2(c.x - ls.x * 0.5, c.y + (_font.get_ascent(lock_fs) - _font.get_descent(lock_fs)) * 0.5),
				ltxt,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				lock_fs,
				Color(0.9, 0.84, 0.66, a)
			)
		if open and not Array(nd.get("warnings", [])).is_empty():
			var wcol: Color = Color("#F08A38", a) if cb_on else Color("#E8A444", a)
			var wp: Vector2 = c + Vector2(-_r * 0.72, -_r * 0.72)
			var wr: float = clampf(_r * 0.30, 6.0, 8.0)
			var tri := PackedVector2Array([
				wp + Vector2(0.0, -wr),
				wp + Vector2(wr * 0.92, wr * 0.78),
				wp + Vector2(-wr * 0.92, wr * 0.78),
			])
			_pip_overlay.draw_colored_polygon(tri, Color(COLLAR_OBSIDIAN, 0.92 * a))
			var tri_in := PackedVector2Array([
				wp + Vector2(0.0, -wr + 1.5),
				wp + Vector2(wr * 0.92 - 1.5, wr * 0.78 - 1.0),
				wp + Vector2(-wr * 0.92 + 1.5, wr * 0.78 - 1.0),
			])
			_pip_overlay.draw_colored_polygon(tri_in, wcol)
			if _font != null:
				var es: Vector2 = _font.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
				_pip_overlay.draw_string(
					_font,
					Vector2(wp.x - es.x * 0.5, wp.y + 4.0),
					"!",
					HORIZONTAL_ALIGNMENT_LEFT,
					-1,
					11,
					Color(PIP_INK, a)
				)
	if preset_badge_text != "" and _font != null:
		var ts: Vector2 = _font.get_string_size(preset_badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		var rect := Rect2(Vector2(8.0, 8.0), Vector2(minf(size.x - 16.0, ts.x + 14.0), 22.0))
		_pip_overlay.draw_rect(rect, Color(PLATE_BG, 0.92 * a), true)
		_pip_overlay.draw_rect(rect, Color(BEZEL_OPEN, 0.90 * a), false, 1.0)
		_pip_overlay.draw_string(
			_font,
			Vector2(
				rect.position.x + 7.0,
				rect.position.y + (rect.size.y + _font.get_ascent(12) - _font.get_descent(12)) * 0.5
			),
			preset_badge_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			rect.size.x - 14.0,
			12,
			Color(PLATE_TEXT, a)
		)
	var fp_badge: String = formation_power_badge_text()
	if fp_badge != "" and _font != null and size.x >= 240.0:
		var fts: Vector2 = _font.get_string_size(fp_badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		var fpw: float = minf(size.x * 0.48, fts.x + 14.0)
		var frect := Rect2(Vector2(size.x - fpw - 8.0, 8.0), Vector2(fpw, 20.0))
		_pip_overlay.draw_rect(frect, Color(PLATE_BG, 0.92 * a), true)
		_pip_overlay.draw_rect(frect, Color(GOLD, 0.88 * a), false, 1.0)
		_pip_overlay.draw_string(
			_font,
			Vector2(
				frect.position.x + 7.0,
				frect.position.y + (frect.size.y + _font.get_ascent(11) - _font.get_descent(11)) * 0.5
			),
			fp_badge,
			HORIZONTAL_ALIGNMENT_LEFT,
			frect.size.x - 14.0,
			11,
			Color(Color("#F6E4BE"), a)
		)
		var nw_cnt: int = Array(view.get("node_warnings", [])).size()
		if nw_cnt > 0:
			var wtxt: String = _trf(
				"ui.formation.warnings_badge",
				"{count} node warning(s)",
				{"count": nw_cnt}
			)
			var wts: Vector2 = _font.get_string_size(wtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			var ww: float = minf(size.x * 0.48, wts.x + 14.0)
			var wrect := Rect2(Vector2(size.x - ww - 8.0, 32.0), Vector2(ww, 19.0))
			var warn_bd: Color = Color("#F08A38", 0.92 * a) if cb_on else Color("#E8A444", 0.92 * a)
			_pip_overlay.draw_rect(wrect, Color("#352212", 0.94 * a), true)
			_pip_overlay.draw_rect(wrect, warn_bd, false, 1.0)
			_pip_overlay.draw_string(
				_font,
				Vector2(
					wrect.position.x + 7.0,
					wrect.position.y + (wrect.size.y + _font.get_ascent(11) - _font.get_descent(11)) * 0.5
				),
				wtxt,
				HORIZONTAL_ALIGNMENT_LEFT,
				wrect.size.x - 14.0,
				11,
				Color("#FFE4B5", a)
			)


static func _sample_curve(pts: PackedVector2Array, t: float, fallback_dir: Vector2) -> Dictionary:
	var fd: Vector2 = fallback_dir.normalized() if fallback_dir.length_squared() > 0.001 else Vector2.RIGHT
	var n: int = pts.size()
	if n <= 1:
		return {"pos": pts[0] if n == 1 else Vector2.ZERO, "tang": fd, "nrm": Vector2(-fd.y, fd.x)}
	var cum := PackedFloat32Array()
	cum.resize(n)
	cum[0] = 0.0
	for i in range(1, n):
		cum[i] = cum[i - 1] + pts[i - 1].distance_to(pts[i])
	if cum[n - 1] <= 0.001:
		return {"pos": pts[0], "tang": fd, "nrm": Vector2(-fd.y, fd.x)}
	var target: float = clampf(t, 0.0, 1.0) * cum[n - 1]
	for i in range(1, n):
		if cum[i] >= target or i == n - 1:
			var tang: Vector2 = (pts[i] - pts[i - 1]).normalized()
			if tang.length_squared() < 0.01:
				tang = fd
			return {
				"pos":
				pts[i - 1].lerp(pts[i], clampf((target - cum[i - 1]) / maxf(0.001, cum[i] - cum[i - 1]), 0.0, 1.0)),
				"tang": tang,
				"nrm": Vector2(-tang.y, tang.x)
			}
	return {"pos": pts[n - 1], "tang": fd, "nrm": Vector2(-fd.y, fd.x)}


static func _rect_hits_nodes(cand: Rect2, node_circles: Array) -> bool:
	for nc in node_circles:
		var nc_c: Vector2 = nc[0]
		if (
			(
				Vector2(clampf(nc_c.x, cand.position.x, cand.end.x), clampf(nc_c.y, cand.position.y, cand.end.y))
				. distance_to(nc_c)
			)
			< float(nc[1])
		):
			return true
	return false


static func _rect_hits_pills(cand: Rect2, placed: Array[Rect2]) -> bool:
	var padded: Rect2 = cand.grow(2.0)
	for prev in placed:
		if padded.intersects(prev):
			return true
	return false


func _draw_feed_labels(pending: Array, node_circles: Array, nodes: Array, a: float) -> void:
	if pending.is_empty():
		return
	var fs: int = 12 if _r < 24.0 else 13
	var bounds := Rect2(Vector2(4.0, 4.0), Vector2(maxf(8.0, size.x - 8.0), maxf(8.0, size.y - 8.0)))
	var centroid := Vector2.ZERO
	if not nodes.is_empty():
		for nd in nodes:
			centroid += _t(nd.pos)
		centroid /= float(nodes.size())
	else:
		centroid = size * 0.5
	var ordered: Array = (
		pending.filter(func(it): return bool(it.open)) + pending.filter(func(it): return not bool(it.open))
	)
	const T_CANDS: Array[float] = [0.50, 0.36, 0.64, 0.30, 0.70, 0.22, 0.78]
	for item in ordered:
		var cut: PackedVector2Array = item.cut
		var open: bool = bool(item.open)
		var tight: bool = cut[0].distance_to(cut[cut.size() - 1]) < 64.0 or _r < 28.0
		var text_cands: Array[String] = (
			(["%.1fs" % float(item.seconds)] as Array[String])
			if open
			else (
				(["%.1fs L%d" % [float(item.seconds), int(item.unlock)], "L%d" % int(item.unlock)] as Array[String])
				if not tight
				else (["L%d" % int(item.unlock)] as Array[String])
			)
		)
		var chosen_rect := Rect2()
		var chosen_txt: String = ""
		for txt in text_cands:
			var box_sz := Vector2(
				_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 8.0, float(fs) + 5.0
			)
			var best_cost: float = INF
			var best_rect := Rect2()
			for t in T_CANDS:
				var sp: Dictionary = _sample_curve(cut, t, item.pb - item.pa)
				var pos: Vector2 = sp.pos
				var nrm: Vector2 = sp.nrm
				var outward: float = 1.0 if nrm.dot(pos - centroid) >= 0.0 else -1.0
				var offs: Array = (
					[
						outward * 14.0,
						outward * 20.0,
						outward * 10.0,
						outward * 26.0,
						0.0,
						-outward * 14.0,
						-outward * 20.0,
						outward * 32.0,
						-outward * 10.0,
						-outward * 26.0
					]
					if open
					else [
						0.0,
						outward * 10.0,
						-outward * 10.0,
						outward * 16.0,
						-outward * 16.0,
						outward * 22.0,
						-outward * 22.0
					]
				)
				for raw_off in offs:
					var off: float = float(raw_off)
					var cand := Rect2(pos + nrm * off - box_sz * 0.5, box_sz)
					if not bounds.encloses(cand):
						var clamped := Vector2(
							clampf(
								cand.position.x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - cand.size.x)
							),
							clampf(
								cand.position.y, bounds.position.y, maxf(bounds.position.y, bounds.end.y - cand.size.y)
							)
						)
						if clamped.distance_to(cand.position) > 12.0:
							continue
						cand.position = clamped
					if (
						not bounds.encloses(cand)
						or _rect_hits_nodes(cand, node_circles)
						or _rect_hits_pills(cand, _label_rects)
					):
						continue
					var cost: float = absf(t - 0.50) * 30.0 + absf(off) * 0.35 + (0.0 if off * outward >= 0.0 else 6.0)
					if cost < best_cost:
						best_cost = cost
						best_rect = cand
			if best_cost < INF:
				chosen_rect = best_rect
				chosen_txt = txt
				break
		if chosen_txt == "":
			continue
		_label_rects.append(chosen_rect)
		draw_rect(chosen_rect, Color(FEED_PLATE_BG, 0.92 * a))
		draw_rect(chosen_rect, Color(FEED, (0.55 if open else 0.50) * a), false, 1.0)
		draw_string(
			_font,
			Vector2(
				chosen_rect.position.x + 4.0,
				chosen_rect.position.y + (chosen_rect.size.y + _font.get_ascent(fs) - _font.get_descent(fs)) * 0.5
			),
			chosen_txt,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			fs,
			Color(0.84, 0.95, 1.0, (0.98 if open else 0.84) * a)
		)


func _draw_thumb() -> void:
	for f in Array(view.get("figure", [])):
		for ln in _figure_lines(f):
			if ln.size() >= 2:
				draw_polyline(ln, Color(GOLD, 0.55 * dim), 1.0, true)
	var nodes: Array = view.get("nodes", [])
	for l in Array(view.get("links", [])):
		draw_polyline(
			_bez(_t(nodes[int(l.a) - 1].pos), _t(nodes[int(l.b) - 1].pos), float(l.get("bend", 0.0)), 10),
			Color(GOLD, 0.8 * dim),
			1.2,
			true
		)
	for nd in nodes:
		var open: bool = bool(nd.get("open", true))
		draw_circle(_t(nd.pos), 3.0 if open else 2.0, Color(GOLD, (1.0 if open else 0.45) * dim))


func _bez(a: Vector2, b: Vector2, bend: float, n: int = 24) -> PackedVector2Array:
	var d: Vector2 = b - a
	var ctl: Vector2 = (a + b) * 0.5 + Vector2(-d.y, d.x) * bend * 0.5
	var out := PackedVector2Array()
	for i in n + 1:
		var t: float = float(i) / n
		out.append(a * (1 - t) * (1 - t) + ctl * 2.0 * (1 - t) * t + b * t * t)
	return out


func _dashed(pts: PackedVector2Array, col: Color, w: float) -> void:
	var acc: float = 0.0
	var on: bool = true
	for i in range(1, pts.size()):
		if on:
			draw_line(pts[i - 1], pts[i], col, w, true)
		acc += pts[i - 1].distance_to(pts[i])
		if acc > (7.0 if on else 6.0):
			acc = 0.0
			on = not on


func _node_words(nd: Dictionary) -> String:
	var extra: String = (
		(", " + _tr("ui.formation.unarmed"))
		if bool(nd.get("unarmed", false))
		else ((", " + _tr("ui.formation.exhausted")) if bool(nd.get("exhausted", false)) else "")
	)
	return (
		"%s %d, %s, %s%s%s"
		% [
			_tr("ui.formation.node_2"),
			int(nd.n),
			(
				{
					"+": _tr("ui.formation.benefit"),
					"-": _tr("ui.formation.drawback"),
					"?": _tr("ui.formation.condition")
				}
				. get(str(nd.polarity), "")
			),
			str(nd.words),
			(
				(", " + _tr("ui.formation.holds", {"p0": str(nd.art_name)}))
				if str(nd.get("art_name", "")) != ""
				else (
					", " + _tr("ui.formation.empty")
					if bool(nd.open)
					else ", " + _tr("ui.formation.opens_at_level", {"p0": int(nd.unlock)})
				)
			),
			extra
		]
	)


func _arcpts(c: Vector2, r: float, a0: float, a1: float, step: float = 4.0, ry: float = -1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var a: float = a0
	var yr: float = r if ry < 0.0 else ry
	while a <= a1 + 0.01:
		out.append(_t([c.x + r * cos(deg_to_rad(a)), c.y + yr * sin(deg_to_rad(a))]))
		a += step
	return out


func _seg(a: Array, b: Array) -> PackedVector2Array:
	return PackedVector2Array([_t(a), _t(b)])


static func _v2(arr: Array) -> Vector2:
	return Vector2(float(arr[0]), float(arr[1]))


func _figure_lines(f: Dictionary) -> Array:
	var L: Array = []
	var c: Vector2 = _v2(f.get("c", [0, 0]))
	var a: Vector2 = _v2(f.from) if f.has("from") else Vector2.ZERO
	var b: Vector2 = _v2(f.to) if f.has("to") else Vector2.ZERO
	match str(f.shape):
		"circle":
			L.append(_arcpts(c, float(f.r), 0, 360))
		"arc":
			L.append(_arcpts(c, float(f.r), float(f.a0), float(f.a1)))
		"poly", "chevron":
			var pts := PackedVector2Array()
			for p in Array(f.points):
				pts.append(_t(p))
			if bool(f.get("closed", false)) and pts.size() > 0:
				pts.append(pts[0])
			L.append(pts)
		"wave":
			var u: Vector2 = (b - a).normalized()
			var nrm := Vector2(-u.y, u.x)
			var pts2 := PackedVector2Array()
			for i in 81:
				var t: float = i / 80.0
				var p: Vector2 = a + (b - a) * t + nrm * float(f.amp) * sin(t * float(f.waves) * TAU)
				pts2.append(_t([p.x, p.y]))
			L.append(pts2)
		"spiral":
			var pts3 := PackedVector2Array()
			for i in 161:
				var t: float = i / 160.0
				var r: float = float(f.r0) + (float(f.r1) - float(f.r0)) * t
				pts3.append(_t([c.x + r * cos(t * float(f.turns) * TAU), c.y + r * sin(t * float(f.turns) * TAU)]))
			L.append(pts3)
		"taiji":
			var r: float = float(f.r)
			L.append(_arcpts(c, r, 0, 360))
			var s := PackedVector2Array()
			for k in range(90, -91, -4):
				s.append(_t([c.x + r / 2 * cos(deg_to_rad(k)), c.y - r / 2 + r / 2 * sin(deg_to_rad(k))]))
			for k in range(270, 89, -4):
				s.append(_t([c.x + r / 2 * cos(deg_to_rad(k)), c.y + r / 2 + r / 2 * sin(deg_to_rad(k))]))
			L.append(s)
		"star":
			var n: int = int(f.n)
			var pts4 := PackedVector2Array()
			for i in n + 1:
				var ang: float = deg_to_rad(-90.0 + 360.0 * ((i * int(f.step)) % n) / n)
				pts4.append(_t([c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang)]))
			L.append(pts4)
		"rays":
			var a0: float = deg_to_rad(float(f.get("a0", 0)))
			var a1: float = deg_to_rad(float(f.get("a1", 360)))
			var denom: float = (
				float(f.n) if float(f.get("a1", 360)) - float(f.get("a0", 0)) >= 360.0 else maxf(float(f.n) - 1.0, 1.0)
			)
			for i in int(f.n):
				var ang: float = a0 + (a1 - a0) * i / denom
				L.append(
					_seg(
						[c.x + float(f.r0) * cos(ang), c.y + float(f.r0) * sin(ang)],
						[c.x + float(f.r1) * cos(ang), c.y + float(f.r1) * sin(ang)]
					)
				)
		"trigrams":
			for i in 8:
				var ang: float = -PI / 2 + TAU * i / 8.0
				var px: float = c.x + float(f.r) * cos(ang)
				var py: float = c.y + float(f.r) * sin(ang)
				var tx: float = -sin(ang)
				var ty: float = cos(ang)
				for row in 3:
					var off: float = (row - 1) * 0.07
					var bx: float = px + cos(ang) * off
					var by: float = py + sin(ang) * off
					if (i >> row) & 1:
						for sg in [-1.0, 1.0]:
							L.append(
								_seg(
									[bx + tx * 0.04 * sg, by + ty * 0.04 * sg],
									[bx + tx * 0.14 * sg, by + ty * 0.14 * sg]
								)
							)
					else:
						L.append(_seg([bx - tx * 0.14, by - ty * 0.14], [bx + tx * 0.14, by + ty * 0.14]))
		"petals":
			for i in int(f.n):
				var ang: float = -PI / 2 + TAU * i / int(f.n)
				var pts5 := PackedVector2Array()
				for k in range(0, 361, 6):
					var tt: float = deg_to_rad(k % 181 if k <= 180 else 360 - k)
					var q := (
						Vector2(
							float(f.r) * sin(tt),
							float(f.w) * sin(tt) * (1.0 - absf(cos(tt))) * 0.9 * (1.0 if k <= 180 else -1.0)
						)
						. rotated(ang)
					)
					pts5.append(_t([c.x + q.x, c.y + q.y]))
				L.append(pts5)
		"wheel":
			L.append(_arcpts(c, float(f.r), 0, 360))
			L.append(_arcpts(c, float(f.r) * 0.25, 0, 360, 10))
			for i in int(f.n):
				var ang: float = TAU * i / float(f.n)
				L.append(
					_seg(
						[c.x + float(f.r) * 0.25 * cos(ang), c.y + float(f.r) * 0.25 * sin(ang)],
						[c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang)]
					)
				)
		"sword":
			var u: Vector2 = (b - a).normalized()
			var nn := Vector2(-u.y, u.x)
			var w: float = float(f.w)
			var hilt: Vector2 = a + (b - a) * 0.18
			for seg in [
				[hilt + nn * w, b - u * w * 2 + nn * w * 0.6],
				[b - u * w * 2 + nn * w * 0.6, b],
				[b, b - u * w * 2 - nn * w * 0.6],
				[b - u * w * 2 - nn * w * 0.6, hilt - nn * w],
				[hilt + nn * w * 2.6, hilt - nn * w * 2.6],
				[a, hilt]
			]:
				L.append(_seg([seg[0].x, seg[0].y], [seg[1].x, seg[1].y]))
		"branch":
			var stem := PackedVector2Array()
			var raw: Array = []
			for i in 41:
				var t: float = i / 40.0
				var p := Vector2(a.x + (b.x - a.x) * t + 0.15 * sin(t * 6.0), a.y + (b.y - a.y) * t)
				raw.append(p)
				stem.append(_t([p.x, p.y]))
			L.append(stem)
			for k in int(f.leaves):
				var q: Vector2 = raw[int((k + 1) * 40 / (int(f.leaves) + 1))]
				var sg: float = 1.0 if k % 2 else -1.0
				L.append(
					PackedVector2Array(
						[
							_t([q.x, q.y]),
							_t([q.x + sg * 0.45, q.y - 0.15]),
							_t([q.x + sg * 0.2, q.y - 0.3]),
							_t([q.x, q.y])
						]
					)
				)
		"zigzag":
			var nn2 := Vector2(-(b - a).normalized().y, (b - a).normalized().x)
			var pts6 := PackedVector2Array()
			for i in int(f.n) + 1:
				var p: Vector2 = (
					a
					+ (b - a) * (float(i) / float(f.n))
					+ nn2 * float(f.amp) * (0.0 if i == 0 or i == int(f.n) else (1.0 if i % 2 else -1.0))
				)
				pts6.append(_t([p.x, p.y]))
			L.append(pts6)
		"mountains":
			var pts7 := PackedVector2Array()
			for i in int(f.n):
				var x0: float = a.x + (b.x - a.x) * i / float(f.n)
				var x1: float = a.x + (b.x - a.x) * (i + 1) / float(f.n)
				pts7.append(_t([x0, a.y]))
				pts7.append(_t([(x0 + x1) / 2, a.y - float(f.h) * (0.8 + 0.2 * (i % 2))]))
			pts7.append(_t([b.x, b.y]))
			L.append(pts7)
			L.append(_seg([a.x, a.y], [b.x, b.y]))
		"gates":
			for k in 4:
				var ang: float = PI / 2 * k
				var g := Vector2(c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang))
				var tv := Vector2(-sin(ang), cos(ang))
				var o := Vector2(cos(ang), sin(ang)) * 0.25
				L.append(
					PackedVector2Array(
						[
							_t([g.x + tv.x * 0.28 + o.x, g.y + tv.y * 0.28 + o.y]),
							_t([g.x + tv.x * 0.28, g.y + tv.y * 0.28]),
							_t([g.x - tv.x * 0.28, g.y - tv.y * 0.28]),
							_t([g.x - tv.x * 0.28 + o.x, g.y - tv.y * 0.28 + o.y])
						]
					)
				)
		"strings":
			for i in int(f.n):
				if bool(f.get("horizontal", false)):
					L.append(_seg([a.x, a.y + float(f.gap) * i], [b.x, b.y + float(f.gap) * i]))
				else:
					L.append(_seg([a.x + float(f.gap) * i, a.y], [b.x + float(f.gap) * i, b.y]))
		"flame":
			for sc2 in [1.0, 0.6]:
				var pts8 := PackedVector2Array()
				var r: float = float(f.r) * sc2
				for k in range(-180, 181, 8):
					var tt: float = deg_to_rad(k)
					pts8.append(
						_t([c.x + r * sin(tt) * (0.6 + 0.4 * cos(tt)), c.y - r * 1.4 * (0.5 - 0.5 * cos(tt)) + r * 0.5])
					)
				L.append(pts8)
		"crystal":
			for i in 6:
				var ang: float = TAU * i / 6.0 - PI / 2
				L.append(_seg([c.x, c.y], [c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang)]))
				for fr in [0.45, 0.7]:
					var m := Vector2(c.x + float(f.r) * fr * cos(ang), c.y + float(f.r) * fr * sin(ang))
					for da in [0.5, -0.5]:
						L.append(
							_seg(
								[m.x, m.y],
								[m.x + 0.25 * float(f.r) * cos(ang + da), m.y + 0.25 * float(f.r) * sin(ang + da)]
							)
						)
		"net":
			for k in range(1, int(f.rings) + 1):
				L.append(_arcpts(c, float(f.r) * k / float(f.rings), 0, 360, 5))
			for i in int(f.spokes):
				var ang: float = TAU * i / float(f.spokes)
				L.append(_seg([c.x, c.y], [c.x + float(f.r) * cos(ang), c.y + float(f.r) * sin(ang)]))
		"cloud":
			for e in [[-0.5, 0.1, 0.45], [0.0, -0.2, 0.55], [0.5, 0.1, 0.45]]:
				var pts9 := PackedVector2Array()
				for k in range(0, 541, 10):
					var rr: float = float(e[2]) * float(f.r) * (1.0 - k / 900.0)
					pts9.append(
						_t(
							[
								c.x + float(e[0]) * float(f.r) + rr * cos(deg_to_rad(k)),
								c.y + float(e[1]) * float(f.r) + rr * sin(deg_to_rad(k))
							]
						)
					)
				L.append(pts9)
		"bell":
			var r: float = float(f.r)
			var pts10 := PackedVector2Array()
			for q in [
				[-0.25, -1.0],
				[-0.35, -0.6],
				[-0.45, 0.2],
				[-0.75, 0.75],
				[0.75, 0.75],
				[0.45, 0.2],
				[0.35, -0.6],
				[0.25, -1.0],
				[-0.25, -1.0]
			]:
				pts10.append(_t([c.x + q[0] * r, c.y + q[1] * r]))
			L.append(pts10)
			L.append(_seg([c.x - 0.6 * r, c.y + 0.5 * r], [c.x + 0.6 * r, c.y + 0.5 * r]))
			L.append(_arcpts(Vector2(c.x, c.y - 1.12 * r), 0.12 * r, 0, 360, 20))
		"crescent":
			var r: float = float(f.r)
			var pts11 := _arcpts(c, r, 60, 300, 5)
			var a2: float = 285.0
			while a2 >= 75.0:
				pts11.append(_t([c.x + 0.45 * r + r * 0.8 * cos(deg_to_rad(a2)), c.y + r * 0.8 * sin(deg_to_rad(a2))]))
				a2 -= 5.0
			L.append(pts11)
		"grid":
			var h: float = float(f.size) / 2.0
			for i in int(f.n) + 1:
				var v: float = -h + float(f.size) * i / float(f.n)
				L.append(_seg([c.x + v, c.y - h], [c.x + v, c.y + h]))
				L.append(_seg([c.x - h, c.y + v], [c.x + h, c.y + v]))
		"band":
			for off in [-float(f.w) / 2.0, float(f.w) / 2.0]:
				var pts12 := PackedVector2Array()
				for i in 41:
					var t: float = i / 40.0
					pts12.append(
						_t([a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t + float(f.sag) * 4.0 * t * (1.0 - t) + off])
					)
				L.append(pts12)
		"vajra":
			var ln: float = float(f.len)
			L.append(_seg([c.x, c.y - 0.15], [c.x, c.y + 0.15]))
			for sg in [-1.0, 1.0]:
				for dx in [-0.35, 0.0, 0.35]:
					L.append(
						PackedVector2Array(
							[
								_t([c.x + dx * 0.4, c.y + sg * 0.2]),
								_t([c.x + dx, c.y + sg * ln * 0.3]),
								_t([c.x, c.y + sg * ln / 2.0])
							]
						)
					)
			L.append(_arcpts(c, 0.25, 0, 360, 15))
		"lanterns":
			var pts13 := PackedVector2Array()
			for i in 31:
				var t: float = i / 30.0
				pts13.append(_t([a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t + 0.25 * sin(t * PI)]))
			L.append(pts13)
			for i in int(f.n):
				var t: float = (i + 0.5) / float(f.n)
				var x: float = a.x + (b.x - a.x) * t
				var y: float = a.y + (b.y - a.y) * t + 0.25 * sin(t * PI)
				L.append(_seg([x, y], [x, y + 0.15]))
				L.append(_arcpts(Vector2(x, y + 0.3), 0.12, 0, 360, 20, 0.16))
		"drill":
			var w: float = float(f.w)
			L.append(
				PackedVector2Array(
					[_t([a.x, a.y - w / 2]), _t([b.x, b.y]), _t([a.x, a.y + w / 2]), _t([a.x, a.y - w / 2])]
				)
			)
			var pts14 := PackedVector2Array()
			for i in 81:
				var t: float = i / 80.0
				pts14.append(_t([a.x + (b.x - a.x) * t, a.y + (w / 2) * (1 - t) * sin(t * float(f.turns) * TAU)]))
			L.append(pts14)
		"wings":
			for sg in [-1.0, 1.0]:
				for k in 3:
					var fr: float = [1.0, 0.75, 0.5][k]
					var pts15 := PackedVector2Array()
					for i in 25:
						var t: float = i / 24.0
						pts15.append(
							_t([c.x + sg * float(f.r) * fr * t, c.y - float(f.r) * 0.5 * fr * sin(t * PI) + 0.1 * k])
						)
					L.append(pts15)
		"cauldron":
			var r: float = float(f.r)
			L.append(_arcpts(c, r, 0, 180, 5, r * 0.75))
			L.append(_seg([c.x - r * 1.05, c.y], [c.x + r * 1.05, c.y]))
			for dx in [-0.6, 0.0, 0.6]:
				L.append(_seg([c.x + dx * r, c.y + r * 0.65], [c.x + dx * r * 1.15, c.y + r * 1.15]))
			for sg in [-1.0, 1.0]:
				L.append(
					PackedVector2Array(
						[
							_t([c.x + sg * r * 0.6, c.y]),
							_t([c.x + sg * r * 0.65, c.y - 0.35 * r]),
							_t([c.x + sg * r * 0.4, c.y - 0.35 * r])
						]
					)
				)
		"swirl":
			for k in int(f.arms):
				var ph: float = TAU * k / float(f.arms)
				var pts16 := PackedVector2Array()
				for i in 61:
					var t: float = i / 60.0
					pts16.append(
						_t([c.x + float(f.r) * t * cos(ph + t * 4.0), c.y + float(f.r) * t * sin(ph + t * 4.0)])
					)
				L.append(pts16)
	return L
