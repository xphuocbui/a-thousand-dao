class_name HistoricalChartCanvas
extends Control
## Procedural `Control._draw()` multi-series historical ledger chart (`WorldLegendsWindow` Tab 6
## `"ledger"`, `design/ux/observer-and-chronicle.md` Surface 7.1, `ADR-0006`, `ADR-0010`).
##
## Features:
## - Okabe-Ito colorblind-safe palette (`#0072B2`, `#D55E00`, `#009E73`, `#CC79A7`, `#E69F00`,
##   `#56B4E9`, `#000000`, `#8B5A2B`) paired with distinct stroke patterns and point markers.
## - Three switchable modes:
##   1. `pop_realms`: Living Population + Realm Pyramid (`realm_counts[0..4]`)
##   2. `top_sects`: Top-8 Sect Power & Territory over time
##   3. `economy_wars`: Spirit-Stone Economy (`money_supply`, `gdp_turnover`, `commons_min_cover`)
##      & Active Warfare (`active_wars`)
## - Visually marks 5-year downsampled historical buckets whenever `resolution_years` contains `>= 5`.
## - Interactive hover / keyboard Left-Right crosshair + clamped parchment readout + legend strip.
## - Zero per-frame allocations inside [method _draw]: all geometry and hover strings are cached
##   whenever data, mode, hover index, or control size changes.

## Emitted when the hovered or keyboard-scrubbed sample year changes (`year = -1` when cleared).
signal year_hovered(year: int, summary: String)

## Chart mode: Living Population & Realm Pyramid (`living_pop` + `realm_counts[0..4]`).
const MODE_POP_REALMS := "pop_realms"
## Chart mode: Dedicated High Realms (`realm_counts[2..4]`: Core Formation & Nascent Soul on Left Axis, Deity Transformation on Right Axis).
const MODE_HIGH_REALMS := "high_realms"
## Chart mode: Top-8 Sect Power & Territory (`top_sects`).
const MODE_TOP_SECTS := "top_sects"
## Chart mode: Spirit-Stone Economy & Active Wars (`money_supply`, `gdp_turnover`, `commons_min_cover`, `active_wars`).
const MODE_ECONOMY_WARS := "economy_wars"
## Chart mode: Annual Vital Flows (`births`, `deaths_nat`, `deaths_viol`, `active_wars`).
const MODE_FLOWS := "flows"

const VALID_MODES: PackedStringArray = [MODE_POP_REALMS, MODE_HIGH_REALMS, MODE_TOP_SECTS, MODE_ECONOMY_WARS, MODE_FLOWS]

## Canonical Okabe-Ito colorblind-safe 8-color series palette.
const OKABE_ITO_PALETTE: Array[Color] = [
	Color("#0072B2"),
	Color("#D55E00"),
	Color("#009E73"),
	Color("#CC79A7"),
	Color("#E69F00"),
	Color("#56B4E9"),
	Color("#000000"),
	Color("#8B5A2B"),
]

## Strictly distinct per-realm colors for `pop_realms` (zero duplicate oranges / high contrast on parchment).
const POP_REALM_SERIES_COLORS: Dictionary = {
	"living_pop": Color("#2C3E50"),  # Deep Slate Ink
	"realm_0": Color("#4C9A6A"),     # Qi Refining — Warm Sage-Jade
	"realm_1": Color("#3B82C4"),     # Foundation — Cerulean Blue
	"realm_2": Color("#D4A017"),     # Core Formation — Royal Gold
	"realm_3": Color("#8E44AD"),     # Nascent Soul — Vivid Violet
	"realm_4": Color("#C4451C"),     # Deity Transformation — Crimson
}

const PARCHMENT_BG := Color("#E3D4AE")
const PARCHMENT_PLOT := Color("#EADDC0")
const DOWNSAMPLE_BAND := Color("#C9B386", 0.42)
const GRID_INK := Color(0.169, 0.129, 0.094, 0.16)
const AXIS_INK := Color("#2B2118")
const GILT_INK := Color("#5E4316")
const READOUT_BG := Color("#EFE3C6", 0.96)
const READOUT_BORDER := Color("#5E4316")

const STROKE_SOLID := 0
const STROKE_DASHED := 1
const STROKE_DOTTED := 2
const STROKE_LONG_DASH := 3

const MARKER_CIRCLE := 0
const MARKER_SQUARE := 1
const MARKER_DIAMOND := 2
const MARKER_TRIANGLE := 3

var _loc_ref: Loc = null
var _mode: String = MODE_POP_REALMS
var _annual_series: Dictionary = {}
var _sect_names: Dictionary = {}
var _era_names: Dictionary = {}
var _era_list_dto: Array = []
var _event_marker_years: Array[Dictionary] = []  # [{year: int, kind: String, label: String}]

# Pre-computed plot geometry (rebuilt on data / mode / resize change; read-only in _draw)
var _plot_rect: Rect2 = Rect2()
var _years: PackedInt32Array = PackedInt32Array()
var _resolutions: PackedInt32Array = PackedInt32Array()
var _x_coords: PackedFloat32Array = PackedFloat32Array()
var _has_downsampled: bool = false
var _downsample_rects: Array[Rect2] = []
var _downsample_boundaries: PackedFloat32Array = PackedFloat32Array()
var _era_bands: Array[Dictionary] = []  # [{rect: Rect2, color: Color, label: String, era_id: String, start_year: int}]
var _era_ticks: Array[Dictionary] = []  # [{x: float, label: String}]
var _event_ticks: Array[Dictionary] = []  # [{x: float, year: int, kind: String, color: Color, label: String}]
var _band_guides: Array[Dictionary] = []  # [{id: String, top_y: float, bottom_y: float, label: String, range_text: String, color: Color, right_axis: bool}]
var _y_ticks: Array[Dictionary] = []  # [{y: float, label: String}]
var _y2_ticks: Array[Dictionary] = []  # [{y: float, label: String}]
var _x_ticks: Array[Dictionary] = []  # [{x: float, label: String}]
var _series_cache: Array[Dictionary] = []
var _legend_items: Array[Dictionary] = []
var _legend_top_y: float = 0.0
var _empty_label: String = ""
var _downsample_caption: String = ""
var _hover_hint_caption: String = ""
var _y_axis_header: String = ""
var _y2_axis_header: String = ""
var _y_axis_header_end_x: float = 0.0
var _top_note_x: float = 0.0
var _top_note_max_w: float = 0.0

## Vertical sub-band layout fractions (`[lo, hi]` measured upward from plot bottom) for `pop_realms`.
## Every single series occupies a strictly disjoint slice (0% overlap) with `realm_2` peaking at `0.50`.
const POP_REALM_BANDS: Dictionary = {
	"living_pop": Vector2(0.85, 0.98),
	"realm_0": Vector2(0.69, 0.82),
	"realm_1": Vector2(0.53, 0.66),
	"realm_2": Vector2(0.37, 0.50),
	"realm_3": Vector2(0.20, 0.33),
	"realm_4": Vector2(0.03, 0.16),
}

## Subtle parchment-compatible Dynamic Age background tint palette keyed by era archetype ID.
const ERA_BAND_COLORS: Dictionary = {
	"great_compact": Color("#7A8B6A", 0.11),
	"golden_trade": Color("#C9962B", 0.13),
	"warring_sects": Color("#A83B32", 0.12),
	"demon_tide": Color("#5C4872", 0.13),
	"dao_boom": Color("#2E8577", 0.12),
	"arcane_renaissance": Color("#2E8577", 0.12),
	"heavenly_tribulation": Color("#8B5A2B", 0.13),
	"quiet_autumn": Color("#6C7A89", 0.10),
}
const ERA_BAND_FALLBACK_A := Color("#A68D5B", 0.09)
const ERA_BAND_FALLBACK_B := Color("#6E7B6A", 0.09)

## Distinct colors for Annual Vital Flows (`MODE_FLOWS`).
const FLOW_SERIES_COLORS: Dictionary = {
	"births": Color("#009E73"),
	"deaths_nat": Color("#0072B2"),
	"deaths_viol": Color("#D55E00"),
	"active_wars": Color("#8E44AD"),
}

# Cached hover state (updated only when _hover_idx changes; zero alloc in _draw)
var _hover_idx: int = -1
var _hover_header: String = ""
var _hover_lines: Array[Dictionary] = []  # [{color: Color, text: String}]
var _hover_box_rect: Rect2 = Rect2()

# Reusable marker polygon scratch buffers (zero per-frame allocations inside _draw)
var _dia_buf: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _tri_buf: PackedVector2Array = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


func _init() -> void:
	name = "HistoricalChartCanvas"
	custom_minimum_size = Vector2(320.0, 296.0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	resized.connect(_on_resized)


## Injects the localization provider [param loc_svc] and rebuilds cached labels.
func set_loc(loc_svc: Loc) -> void:
	_loc_ref = loc_svc
	_rebuild_geometry()


## Loads ledger DTO data from [method GameQuery.world_ledgers] (`{"tab": "ledger"}`) and rebuilds
## cached plot geometry.
func set_ledger_data(ledger_dto: Dictionary, loc_svc: Loc = null) -> void:
	if loc_svc != null:
		_loc_ref = loc_svc
	var ser_v: Variant = ledger_dto.get("annual_series", null)
	_annual_series = (ser_v as Dictionary).duplicate(true) if ser_v is Dictionary else {}
	_sect_names.clear()
	var gp_v: Variant = ledger_dto.get("great_powers", null)
	if gp_v is Dictionary:
		for raw_r in Array((gp_v as Dictionary).get("ranked", [])):
			if raw_r is Dictionary:
				var sid: String = str((raw_r as Dictionary).get("sect_id", "")).strip_edges()
				var snm: String = str((raw_r as Dictionary).get("sect_name", sid)).strip_edges()
				if sid != "" and snm != "":
					_sect_names[sid] = snm
	var extra_names_v: Variant = ledger_dto.get("sect_names", null)
	if extra_names_v is Dictionary:
		for k in (extra_names_v as Dictionary):
			var sid2: String = str(k).strip_edges()
			var snm2: String = str((extra_names_v as Dictionary)[k]).strip_edges()
			if sid2 != "" and snm2 != "":
				_sect_names[sid2] = snm2
	_era_names.clear()
	_era_list_dto.clear()
	for raw_e in Array(ledger_dto.get("eras", [])):
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			_era_list_dto.append(ed.duplicate(true))
			var eid: String = str(ed.get("id", ed.get("archetype_id", ""))).strip_edges()
			var aid: String = str(ed.get("archetype_id", eid)).strip_edges()
			var sn: String = str(ed.get("short_name", ed.get("name", eid))).strip_edges()
			if eid != "" and sn != "":
				_era_names[eid] = sn
			if aid != "" and sn != "":
				_era_names[aid] = sn
	# Collect major event marker years strictly from read-only DTO (`eras`, `ruins`, `great_powers.history`).
	_event_marker_years.clear()
	for raw_e2 in _era_list_dto:
		var ed2: Dictionary = raw_e2 as Dictionary
		var sy2: int = int(ed2.get("start_year", -1))
		if sy2 > 0:
			_event_marker_years.append({
				"year": sy2,
				"kind": "era",
				"label": str(ed2.get("short_name", ed2.get("name", ""))),
			})
	for raw_ru in Array(ledger_dto.get("ruins", [])):
		if raw_ru is Dictionary:
			var rd: Dictionary = raw_ru as Dictionary
			var ry: int = int(rd.get("year", -1))
			if ry > 0:
				_event_marker_years.append({
					"year": ry,
					"kind": "ruin",
					"label": str(rd.get("title", rd.get("place_name", ""))),
				})
	if gp_v is Dictionary:
		for raw_h in Array((gp_v as Dictionary).get("history", [])):
			if raw_h is Dictionary:
				var hd: Dictionary = raw_h as Dictionary
				var hy: int = int(hd.get("year", -1))
				if hy > 0:
					_event_marker_years.append({
						"year": hy,
						"kind": "gp_shift",
						"label": str(hd.get("kind", "shift")),
					})
	_hover_idx = -1
	_rebuild_geometry()


## Switches between `pop_realms`, `top_sects`, and `economy_wars` and rebuilds cached geometry.
func set_mode(mode_id: String) -> void:
	var norm: String = mode_id.strip_edges().to_lower()
	if not VALID_MODES.has(norm):
		norm = MODE_POP_REALMS
	if _mode == norm and not _series_cache.is_empty():
		return
	_mode = norm
	_rebuild_geometry()


## Returns the currently active chart mode ID.
func get_mode() -> String:
	return _mode


## Returns the count of currently plotted series (for tests and inspection).
func get_series_count() -> int:
	return _series_cache.size()


## Returns the list of plotted series labels (for tests and inspection).
func get_series_labels() -> PackedStringArray:
	var out := PackedStringArray()
	for s in _series_cache:
		out.append(str(s["label"]))
	return out


## Returns a map of plotted `series_id -> Color` (for tests and palette uniqueness checks).
func get_series_colors() -> Dictionary:
	var out: Dictionary = {}
	for s in _series_cache:
		out[str(s["id"])] = s["color"]
	return out


## Returns the cached left Y-axis tick labels (bottom to top, for tests and inspection).
func get_left_axis_tick_labels() -> PackedStringArray:
	var out := PackedStringArray()
	for yt in _y_ticks:
		out.append(str(yt["label"]))
	return out


## Returns the cached right Y-axis tick labels (bottom to top, for tests and inspection).
func get_right_axis_tick_labels() -> PackedStringArray:
	var out := PackedStringArray()
	for yt2 in _y2_ticks:
		out.append(str(yt2["label"]))
	return out


## Returns the vertical screen-space span metrics of a plotted series by [param series_id]
## (`{found, min_y, max_y, plot_top, plot_bottom, peak_height_ratio, span_ratio, right_axis}`).
func get_series_y_span(series_id: String) -> Dictionary:
	for s in _series_cache:
		if str(s["id"]) == series_id:
			var pts: PackedVector2Array = s["points"] as PackedVector2Array
			if pts.is_empty() or _plot_rect.size.y <= 0.0:
				return {"found": true, "peak_height_ratio": 0.0, "span_ratio": 0.0, "right_axis": bool(s["right_axis"])}
			var min_y: float = INF
			var max_y: float = -INF
			for pt in pts:
				min_y = minf(min_y, pt.y)
				max_y = maxf(max_y, pt.y)
			var peak_h: float = (_plot_rect.end.y - min_y) / _plot_rect.size.y
			var span_r: float = (max_y - min_y) / _plot_rect.size.y
			return {
				"found": true,
				"min_y": min_y,
				"max_y": max_y,
				"plot_top": _plot_rect.position.y,
				"plot_bottom": _plot_rect.end.y,
				"peak_height_ratio": clampf(peak_h, 0.0, 1.0),
				"span_ratio": clampf(span_r, 0.0, 1.0),
				"right_axis": bool(s["right_axis"]),
			}
	return {"found": false, "peak_height_ratio": 0.0, "span_ratio": 0.0, "right_axis": false}


## Returns header spacing metrics (`{y_axis_header, y_axis_header_end_x, top_note_x, gap_px}`)
## for verifying clear `12–16 px` horizontal separation between left axis header and hover hint.
func get_header_layout_metrics() -> Dictionary:
	return {
		"y_axis_header": _y_axis_header,
		"y_axis_header_end_x": _y_axis_header_end_x,
		"top_note_x": _top_note_x,
		"gap_px": (_top_note_x - _y_axis_header_end_x) if _y_axis_header != "" else 0.0,
	}


## Returns true if the loaded annual series contains any 5-year downsampled historical buckets.
func has_downsampled_segments() -> bool:
	return _has_downsampled


## Returns the number of cached 5-year downsampled shaded bands.
func get_downsampled_band_count() -> int:
	return _downsample_rects.size()


## Returns the number of cached Dynamic Age / Era background bands.
func get_era_band_count() -> int:
	return _era_bands.size()


## Returns the number of cached major-event tick markers along the time axis.
func get_event_marker_count() -> int:
	return _event_ticks.size()


## Returns the fraction (`0.0..1.0`) of plotted sample points where series [param id_a] and
## [param id_b] lie within [param threshold_px] vertically of one another.
func get_series_overlap_fraction(id_a: String, id_b: String, threshold_px: float = 4.0) -> float:
	var pts_a := PackedVector2Array()
	var pts_b := PackedVector2Array()
	for s in _series_cache:
		var sid: String = str(s["id"])
		if sid == id_a:
			pts_a = s["points"] as PackedVector2Array
		elif sid == id_b:
			pts_b = s["points"] as PackedVector2Array
	var cnt: int = mini(pts_a.size(), pts_b.size())
	if cnt <= 0:
		return 0.0
	var close_n: int = 0
	for i in cnt:
		if absf(pts_a[i].y - pts_b[i].y) <= threshold_px:
			close_n += 1
	return float(close_n) / float(cnt)


## Returns the currently hovered year index (`-1` if none).
func get_hover_index() -> int:
	return _hover_idx


## Programmatically sets the hovered year index (used by keyboard scrubbing and unit tests).
func set_hover_index(idx: int) -> void:
	var n: int = _years.size()
	var clamped: int = clampi(idx, 0, n - 1) if (idx >= 0 and n > 0) else -1
	if clamped == _hover_idx:
		return
	_hover_idx = clamped
	_rebuild_hover_cache()
	queue_redraw()
	if _hover_idx >= 0:
		year_hovered.emit(_years[_hover_idx], get_hover_summary())
	else:
		year_hovered.emit(-1, "")


## Returns a plain-text summary of the currently hovered year (empty when not hovering).
func get_hover_summary() -> String:
	if _hover_idx < 0 or _hover_header == "":
		return ""
	var parts := PackedStringArray([_hover_header])
	for ln in _hover_lines:
		parts.append(str(ln["text"]))
	return " | ".join(parts)


func _on_resized() -> void:
	_rebuild_geometry()


func _loc() -> Loc:
	return _loc_ref if _loc_ref != null else HudReadouts.default_loc()


func _gl(record_id: String, fallback: String, params: Dictionary = {}, field: String = "name") -> String:
	var l: Loc = _loc()
	if l != null and record_id != "":
		var hit: String = l.resolve_optional_data("grand_sim_ledger", record_id, field)
		if hit != "":
			return l.substitute_tokens(hit, params) if not params.is_empty() else hit
	var tpl: String = fallback
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


static func _fmt_compact(val: float, locale_code: String = "en") -> String:
	var av: float = absf(val)
	var is_vi: bool = locale_code.strip_edges().to_lower().begins_with("vi")
	if is_vi:
		if av >= 1000000.0:
			return ("%.1fTr" % (val / 1000000.0)).replace(".", ",")
		if av >= 10000.0:
			return "%.0fN" % (val / 1000.0)
		if av >= 1000.0:
			return ("%.1fN" % (val / 1000.0)).replace(".", ",")
		if is_equal_approx(val, roundf(val)):
			return "%d" % int(roundf(val))
		return ("%.2f" % val).replace(".", ",")
	if av >= 1000000.0:
		return "%.1fM" % (val / 1000000.0)
	if av >= 10000.0:
		return "%.0fk" % (val / 1000.0)
	if av >= 1000.0:
		return "%.1fk" % (val / 1000.0)
	if is_equal_approx(val, roundf(val)):
		return "%d" % int(roundf(val))
	return "%.2f" % val


func _active_locale_code() -> String:
	var l: Loc = _loc()
	return l.active_locale() if l != null else "en"


static func _nice_ceiling(raw_max: float) -> float:
	if raw_max <= 0.0:
		return 10.0
	var mag: float = pow(10.0, floorf(log(raw_max) / log(10.0)))
	var norm: float = raw_max / mag
	var nice: float = 1.0
	if norm <= 1.0:
		nice = 1.0
	elif norm <= 1.25:
		nice = 1.25
	elif norm <= 1.5:
		nice = 1.5
	elif norm <= 2.0:
		nice = 2.0
	elif norm <= 2.5:
		nice = 2.5
	elif norm <= 3.0:
		nice = 3.0
	elif norm <= 4.0:
		nice = 4.0
	elif norm <= 5.0:
		nice = 5.0
	elif norm <= 6.0:
		nice = 6.0
	elif norm <= 8.0:
		nice = 8.0
	else:
		nice = 10.0
	return nice * mag


static func _build_dash_segments(pts: PackedVector2Array, dash_len: float, gap_len: float) -> PackedVector2Array:
	var segs := PackedVector2Array()
	var n: int = pts.size()
	if n < 2:
		return segs
	var pattern_len: float = dash_len + gap_len
	for i in range(n - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var dist: float = a.distance_to(b)
		if dist <= 0.5:
			continue
		var dir: Vector2 = (b - a) / dist
		var t: float = 0.0
		while t < dist:
			var t_end: float = minf(dist, t + dash_len)
			segs.append(a + dir * t)
			segs.append(a + dir * t_end)
			t += pattern_len
	return segs


func _rebuild_geometry() -> void:
	_series_cache.clear()
	_legend_items.clear()
	_downsample_rects.clear()
	_downsample_boundaries = PackedFloat32Array()
	_era_bands.clear()
	_era_ticks.clear()
	_event_ticks.clear()
	_band_guides.clear()
	_y_ticks.clear()
	_y2_ticks.clear()
	_x_ticks.clear()
	_has_downsampled = false

	_empty_label = _gl("chart_no_data", "Awaiting annual ledger samples...")
	_downsample_caption = _gl("chart_downsample_note", "Shaded: 5-year historical buckets")
	if _mode == MODE_POP_REALMS:
		_hover_hint_caption = _gl("chart_pop_band_hint", "Separated bands (min–max per metric) · Era shading & event ticks")
	elif not _event_ticks.is_empty():
		_hover_hint_caption = _gl("chart_event_ticks_note", "Ticks: era shifts, ruins & power shifts")
	else:
		_hover_hint_caption = _gl("chart_hover_hint", "Hover or use Left/Right arrows to inspect annual metrics")

	var raw_years: Array = Array(_annual_series.get("years", []))
	var n: int = raw_years.size()
	_years = PackedInt32Array()
	_resolutions = PackedInt32Array()
	_x_coords = PackedFloat32Array()

	var w: float = maxf(size.x, custom_minimum_size.x)
	var h: float = maxf(size.y, custom_minimum_size.y)
	var dual_axis: bool = _mode == MODE_ECONOMY_WARS or _mode == MODE_HIGH_REALMS or _mode == MODE_POP_REALMS or _mode == MODE_FLOWS
	var is_vi_now: bool = _active_locale_code().strip_edges().to_lower().begins_with("vi")
	if _mode == MODE_HIGH_REALMS:
		_y_axis_header = _gl("chart_axis_kd_na", "CF / NS (L)")
		_y2_axis_header = _gl("chart_axis_ht", "DT (R)")
	elif _mode == MODE_POP_REALMS:
		_y_axis_header = _gl("chart_axis_pop_low", "Dân / LK / TC (T)" if is_vi_now else "Pop / QR / Fnd (L)")
		_y2_axis_header = _gl("chart_axis_pop_high", "KĐ / NA / HT (P)" if is_vi_now else "CF / NS / DT (R)")
	elif _mode == MODE_FLOWS:
		_y_axis_header = _gl("chart_series_births", "Births")
		_y2_axis_header = _gl("chart_series_active_wars", "Active Wars")
	else:
		_y_axis_header = ""
		_y2_axis_header = ""
	var pad_left: float = 82.0 if _mode == MODE_POP_REALMS else 54.0
	var pad_right: float = 82.0 if _mode == MODE_POP_REALMS else (48.0 if dual_axis else 18.0)
	var pad_top: float = 52.0
	var legend_h: float = 46.0
	var x_axis_h: float = 22.0
	var plot_w: float = maxf(60.0, w - pad_left - pad_right)
	var plot_h: float = maxf(60.0, h - pad_top - x_axis_h - legend_h)
	_plot_rect = Rect2(pad_left, pad_top, plot_w, plot_h)
	_legend_top_y = _plot_rect.end.y + x_axis_h + 4.0

	var hdr_font: Font = get_theme_default_font()
	var y_hdr_w: float = 0.0
	if _y_axis_header != "":
		y_hdr_w = (
			hdr_font.get_string_size(_y_axis_header, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9).x
			if hdr_font != null
			else float(_y_axis_header.length()) * 5.6
		)
		_y_axis_header_end_x = 4.0 + y_hdr_w
		_top_note_x = maxf(_plot_rect.position.x + 14.0, _y_axis_header_end_x + 14.0)
	else:
		_y_axis_header_end_x = 0.0
		_top_note_x = _plot_rect.position.x + 2.0
	var y2_hdr_w: float = 0.0
	if _y2_axis_header != "":
		y2_hdr_w = (
			hdr_font.get_string_size(_y2_axis_header, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9).x
			if hdr_font != null
			else float(_y2_axis_header.length()) * 5.6
		)
	var top_note_right_bound: float = minf(_plot_rect.end.x - 6.0, w - y2_hdr_w - 14.0) if y2_hdr_w > 0.0 else (_plot_rect.end.x - 6.0)
	_top_note_max_w = maxf(40.0, top_note_right_bound - _top_note_x)

	if n <= 0:
		_hover_idx = -1
		_rebuild_hover_cache()
		queue_redraw()
		return

	_years.resize(n)
	_resolutions.resize(n)
	_x_coords.resize(n)
	var raw_res: Array = Array(_annual_series.get("resolution_years", []))
	for i in n:
		_years[i] = int(raw_years[i])
		var rv: int = maxi(1, int(raw_res[i])) if i < raw_res.size() else 1
		_resolutions[i] = rv
		if rv >= 5:
			_has_downsampled = true

	var min_yr: float = float(_years[0])
	var max_yr: float = float(_years[n - 1])
	var span_yr: float = maxf(1.0, max_yr - min_yr)
	for i in n:
		var frac: float = (float(_years[i]) - min_yr) / span_yr if n > 1 else 0.5
		_x_coords[i] = _plot_rect.position.x + frac * _plot_rect.size.x

	# 1. Pre-compute 5-year downsampled bucket shading bands.
	if _has_downsampled:
		var seg_start: int = -1
		for i in n:
			if _resolutions[i] >= 5:
				if seg_start < 0:
					seg_start = i
			elif seg_start >= 0:
				_append_downsample_band(seg_start, i - 1, n)
				seg_start = -1
		if seg_start >= 0:
			_append_downsample_band(seg_start, n - 1, n)

	# 2. Pre-compute Dynamic Age / Era background bands and transition boundary ticks.
	var raw_eras: Array = Array(_annual_series.get("era_ids", []))
	var band_start_i: int = 0
	var cur_era: String = ""
	var era_band_idx: int = 0
	for i in mini(n, raw_eras.size()):
		var eid: String = str(raw_eras[i]).strip_edges()
		if eid == "":
			continue
		if cur_era == "":
			cur_era = eid
			band_start_i = i
		elif eid != cur_era:
			_append_era_band(cur_era, band_start_i, i, era_band_idx)
			_era_ticks.append({
				"x": _x_coords[i],
				"label": str(_era_names.get(eid, eid.replace("_", " ").capitalize())),
			})
			era_band_idx += 1
			cur_era = eid
			band_start_i = i
	if cur_era != "":
		_append_era_band(cur_era, band_start_i, n - 1, era_band_idx)
	elif not _era_list_dto.is_empty():
		for ei in _era_list_dto.size():
			var ed_fb: Dictionary = _era_list_dto[ei] as Dictionary
			var eid_fb: String = str(ed_fb.get("archetype_id", ed_fb.get("id", ""))).strip_edges()
			var sy_fb: int = int(ed_fb.get("start_year", int(min_yr)))
			var ey_fb: int = int(ed_fb.get("end_year", -1))
			if ey_fb < 0:
				ey_fb = int(max_yr)
			var f0: float = clampf((float(sy_fb) - min_yr) / span_yr, 0.0, 1.0)
			var f1: float = clampf((float(ey_fb) - min_yr) / span_yr, 0.0, 1.0)
			if f1 > f0 + 0.005:
				var ex0: float = _plot_rect.position.x + f0 * _plot_rect.size.x
				var ex1: float = _plot_rect.position.x + f1 * _plot_rect.size.x
				_era_bands.append({
					"rect": Rect2(ex0, _plot_rect.position.y, maxf(2.0, ex1 - ex0), _plot_rect.size.y),
					"color": _era_band_color(eid_fb, ei),
					"label": str(_era_names.get(eid_fb, eid_fb.replace("_", " ").capitalize())),
					"era_id": eid_fb,
					"start_year": sy_fb,
				})

	# 2b. Pre-compute major-event tick markers along the X-axis (deduped by >= 8 px spacing per kind).
	var seen_ev_x: Dictionary = {}
	for ev_m in _event_marker_years:
		var ev_y: int = int(ev_m.get("year", -1))
		if ev_y < int(min_yr) or ev_y > int(max_yr):
			continue
		var ev_kind: String = str(ev_m.get("kind", "era"))
		var ex_pos: float = _plot_rect.position.x + ((float(ev_y) - min_yr) / span_yr) * _plot_rect.size.x
		var bucket_k: String = "%s:%d" % [ev_kind, int(roundf(ex_pos / 8.0))]
		if seen_ev_x.has(bucket_k):
			continue
		seen_ev_x[bucket_k] = true
		var ev_col: Color = Color("#6E1E16", 0.85) if ev_kind == "ruin" else (Color("#5E4316", 0.90) if ev_kind == "era" else Color("#0072B2", 0.82))
		_event_ticks.append({
			"x": ex_pos,
			"year": ev_y,
			"kind": ev_kind,
			"color": ev_col,
			"label": str(ev_m.get("label", "")),
		})
	if _mode != MODE_POP_REALMS and not _event_ticks.is_empty():
		_hover_hint_caption = _gl("chart_event_ticks_note", "Ticks: era shifts, ruins & power shifts")

	# 3. Extract raw series definitions per active chart mode.
	var raw_series: Array[Dictionary] = _extract_series_for_mode(n)

	# 4. Compute left & optional right Y-axis bounds.
	var left_max: float = 0.0
	var right_max: float = 0.0
	for sd in raw_series:
		var vals: PackedFloat64Array = sd["values"] as PackedFloat64Array
		var is_right: bool = bool(sd.get("right_axis", false))
		for v in vals:
			if v > 0.0:
				if is_right:
					right_max = maxf(right_max, float(v))
				else:
					left_max = maxf(left_max, float(v))
	var left_ceil: float = _nice_ceiling(left_max * 1.08)
	var right_ceil: float = _nice_ceiling(maxf(right_max * 1.24, 1.0)) if dual_axis else 1.0
	var high_realms_int_right: bool = _mode == MODE_HIGH_REALMS
	var r_step_int: int = 1
	var r_top_int: int = 1
	if high_realms_int_right:
		var r_max_int: int = maxi(1, int(ceilf(right_max)))
		if r_max_int <= 6:
			r_step_int = 1
		elif r_max_int <= 12:
			r_step_int = 2
		elif r_max_int <= 25:
			r_step_int = 5
		elif r_max_int <= 50:
			r_step_int = 10
		else:
			r_step_int = maxi(10, int(ceilf(float(r_max_int) / 50.0)) * 10)
		r_top_int = maxi(r_step_int, int(ceilf(float(r_max_int) / float(r_step_int))) * r_step_int)
		right_ceil = float(r_top_int)

	# 5. Pre-compute Y-axis ticks (left & optional right).
	var loc_code: String = _active_locale_code()
	var is_banded_pop: bool = _mode == MODE_POP_REALMS
	if is_banded_pop:
		var band_short_keys := {
			"living_pop": ["chart_band_pop", "Pop"],
			"realm_0": ["chart_band_qr", "QR"],
			"realm_1": ["chart_band_fnd", "Fnd"],
			"realm_2": ["chart_band_cf", "CF"],
			"realm_3": ["chart_band_ns", "NS"],
			"realm_4": ["chart_band_dt", "DT"],
		}
		for sd_b in raw_series:
			var bid: String = str(sd_b["id"])
			var bspec: Vector2 = POP_REALM_BANDS.get(bid, Vector2(0.05, 0.95)) as Vector2
			var b_top_y: float = _plot_rect.end.y - bspec.y * _plot_rect.size.y
			var b_bot_y: float = _plot_rect.end.y - bspec.x * _plot_rect.size.y
			var b_mid_y: float = 0.5 * (b_top_y + b_bot_y)
			var vals_b: PackedFloat64Array = sd_b["values"] as PackedFloat64Array
			var v_lo: float = INF
			var v_hi: float = -INF
			for vb in vals_b:
				v_lo = minf(v_lo, float(vb))
				v_hi = maxf(v_hi, float(vb))
			if v_lo > v_hi:
				v_lo = 0.0
				v_hi = 0.0
			var sk_pair: Array = band_short_keys.get(bid, ["", bid])
			var b_short: String = _gl(str(sk_pair[0]), str(sk_pair[1])) if str(sk_pair[0]) != "" else str(sk_pair[1])
			var _use_exact: bool = (v_hi - v_lo) < 150.0
			var _pc := preload("res://src/ui/widgets/observer_preset_cards.gd")
			var _lo_s: String = _pc.fmt_precise_val(v_lo, loc_code) if _use_exact else _fmt_compact(v_lo, loc_code)
			var _hi_s: String = _pc.fmt_precise_val(v_hi, loc_code) if _use_exact else _fmt_compact(v_hi, loc_code)
			var range_txt: String = _lo_s if is_equal_approx(v_lo, v_hi) else "%s–%s" % [_lo_s, _hi_s]
			var is_r_b: bool = bool(sd_b.get("right_axis", false))
			_band_guides.append({
				"id": bid,
				"top_y": b_top_y,
				"bottom_y": b_bot_y,
				"mid_y": b_mid_y,
				"label": b_short,
				"range_text": range_txt,
				"color": sd_b["color"] as Color,
				"right_axis": is_r_b,
			})
			var tick_entry := {"y": b_mid_y, "label": "%s %s" % [b_short, range_txt]}
			if is_r_b:
				_y2_ticks.append(tick_entry)
			else:
				_y_ticks.append(tick_entry)
	else:
		const Y_STEPS := 4
		for ti in range(Y_STEPS + 1):
			var ratio: float = float(ti) / float(Y_STEPS)
			var yy: float = _plot_rect.end.y - ratio * _plot_rect.size.y
			_y_ticks.append({
				"y": yy,
				"label": _fmt_compact(left_ceil * ratio, loc_code),
			})
			if dual_axis and not high_realms_int_right:
				_y2_ticks.append({
					"y": yy,
					"label": _fmt_compact(right_ceil * ratio, loc_code),
				})
		if high_realms_int_right:
			var hr_plot_h: float = maxf(20.0, _plot_rect.size.y - 10.0)
			var tick_v: int = 0
			while tick_v <= r_top_int:
				var ratio2: float = float(tick_v) / float(maxi(1, r_top_int))
				var yy2: float = _plot_rect.end.y - ratio2 * hr_plot_h
				_y2_ticks.append({
					"y": yy2,
					"label": "%d" % tick_v,
				})
				tick_v += r_step_int

	# 6. Pre-compute X-axis year ticks (5..6 evenly spaced ticks).
	var x_tick_count: int = mini(n, 6)
	if x_tick_count == 1:
		_x_ticks.append({
			"x": _x_coords[0],
			"label": _gl("chart_year_fmt", "Y{year}", {"year": _years[0]}),
		})
	elif x_tick_count > 1:
		var last_idx: int = -1
		for k in x_tick_count:
			var idx: int = int(roundf(float(k) * float(n - 1) / float(x_tick_count - 1)))
			if idx == last_idx:
				continue
			last_idx = idx
			_x_ticks.append({
				"x": _x_coords[idx],
				"label": _gl("chart_year_fmt", "Y{year}", {"year": _years[idx]}),
			})

	# 7. Pre-compute polyline points, dash segments, and optional area fill polygons.
	for si in raw_series.size():
		var sd: Dictionary = raw_series[si]
		var s_id_p: String = str(sd["id"])
		var vals: PackedFloat64Array = sd["values"] as PackedFloat64Array
		var is_right: bool = bool(sd.get("right_axis", false))
		var pts := PackedVector2Array()
		pts.resize(n)
		var band_bottom_y: float = _plot_rect.end.y
		if is_banded_pop:
			var bspec_p: Vector2 = POP_REALM_BANDS.get(s_id_p, Vector2(0.05, 0.95)) as Vector2
			var b_top_p: float = _plot_rect.end.y - bspec_p.y * _plot_rect.size.y
			var b_bot_p: float = _plot_rect.end.y - bspec_p.x * _plot_rect.size.y
			var b_h_p: float = maxf(8.0, b_bot_p - b_top_p)
			band_bottom_y = b_bot_p
			var vmin_p: float = INF
			var vmax_p: float = -INF
			for vp in vals:
				vmin_p = minf(vmin_p, float(vp))
				vmax_p = maxf(vmax_p, float(vp))
			if vmin_p > vmax_p:
				vmin_p = 0.0
				vmax_p = 1.0
			var vspan_p: float = vmax_p - vmin_p
			for i in n:
				var y_frac_b: float = 0.5 if vspan_p <= 1e-6 else clampf(0.10 + 0.80 * ((float(vals[i]) - vmin_p) / vspan_p), 0.06, 0.94)
				pts[i] = Vector2(_x_coords[i], b_bot_p - y_frac_b * b_h_p)
		else:
			var ceil_v: float = right_ceil if is_right else left_ceil
			var axis_plot_h: float = maxf(20.0, _plot_rect.size.y - 10.0) if (high_realms_int_right and is_right) else _plot_rect.size.y
			for i in n:
				var v_clamped: float = maxf(0.0, float(vals[i]))
				var y_frac: float = clampf(v_clamped / maxf(ceil_v, 1e-6), 0.0, 1.0)
				pts[i] = Vector2(_x_coords[i], _plot_rect.end.y - y_frac * axis_plot_h)

		var col: Color = sd["color"] as Color
		var stroke_style: int = int(sd.get("stroke_style", STROKE_SOLID))
		var dash_segs := PackedVector2Array()
		if stroke_style == STROKE_DASHED:
			dash_segs = _build_dash_segments(pts, 7.0, 4.0)
		elif stroke_style == STROKE_DOTTED:
			dash_segs = _build_dash_segments(pts, 2.5, 4.0)
		elif stroke_style == STROKE_LONG_DASH:
			dash_segs = _build_dash_segments(pts, 11.0, 4.0)

		var fill_poly := PackedVector2Array()
		var fill_colors := PackedColorArray()
		if bool(sd.get("area_fill", false)) and n >= 2:
			fill_poly.resize(n + 2)
			fill_colors.resize(n + 2)
			var fc := Color(col.r, col.g, col.b, 0.16 if is_banded_pop else 0.13)
			for i in n:
				fill_poly[i] = pts[i]
				fill_colors[i] = fc
			fill_poly[n] = Vector2(pts[n - 1].x, band_bottom_y)
			fill_colors[n] = fc
			fill_poly[n + 1] = Vector2(pts[0].x, band_bottom_y)
			fill_colors[n + 1] = fc

		_series_cache.append({
			"id": str(sd["id"]),
			"label": str(sd["label"]),
			"color": col,
			"stroke_style": stroke_style,
			"marker_kind": int(sd.get("marker_kind", MARKER_CIRCLE)),
			"width": float(sd.get("width", 2.0)),
			"right_axis": is_right,
			"points": pts,
			"dash_segs": dash_segs,
			"fill_poly": fill_poly,
			"fill_colors": fill_colors,
			"values": vals,
			"aux_values": sd.get("aux_values", PackedFloat64Array()),
			"is_sect": bool(sd.get("is_sect", false)),
		})

	# 8. Pre-compute legend strip layout (wraps cleanly into 2 rows if needed).
	var lx: float = 12.0
	var ly: float = _legend_top_y
	var max_x: float = w - 12.0
	var font: Font = get_theme_default_font()
	for s in _series_cache:
		var lbl: String = str(s["label"])
		var txt_w: float = font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11).x if font != null else float(lbl.length()) * 6.5
		var item_w: float = 20.0 + txt_w + 12.0
		if lx + item_w > max_x and lx > 14.0:
			lx = 12.0
			ly += 18.0
		_legend_items.append({
			"swatch_from": Vector2(lx, ly + 6.0),
			"swatch_to": Vector2(lx + 14.0, ly + 6.0),
			"marker_pos": Vector2(lx + 7.0, ly + 6.0),
			"text_pos": Vector2(lx + 18.0, ly + 10.0),
			"label": lbl,
			"color": s["color"],
			"stroke_style": int(s["stroke_style"]),
			"marker_kind": int(s["marker_kind"]),
		})
		lx += item_w

	if _hover_idx >= n:
		_hover_idx = n - 1
	_rebuild_hover_cache()
	queue_redraw()


func _era_band_color(era_id: String, band_idx: int) -> Color:
	var k: String = era_id.strip_edges().to_lower()
	if ERA_BAND_COLORS.has(k):
		return ERA_BAND_COLORS[k] as Color
	return ERA_BAND_FALLBACK_A if (band_idx % 2 == 0) else ERA_BAND_FALLBACK_B


func _append_era_band(era_id: String, start_i: int, end_i: int, band_idx: int) -> void:
	if start_i < 0 or end_i < start_i or start_i >= _x_coords.size() or end_i >= _x_coords.size():
		return
	var x0: float = _x_coords[start_i]
	var x1: float = _x_coords[end_i]
	var bw: float = maxf(2.0, x1 - x0)
	_era_bands.append({
		"rect": Rect2(x0, _plot_rect.position.y, bw, _plot_rect.size.y),
		"color": _era_band_color(era_id, band_idx),
		"label": str(_era_names.get(era_id, era_id.replace("_", " ").capitalize())),
		"era_id": era_id,
		"start_year": _years[start_i],
	})


func _append_downsample_band(seg_start: int, seg_end: int, n: int) -> void:
	var x0: float = _x_coords[seg_start]
	var x1: float = _x_coords[seg_end]
	if seg_end + 1 < n:
		x1 = 0.5 * (_x_coords[seg_end] + _x_coords[seg_end + 1])
		_downsample_boundaries.append(x1)
	if seg_start > 0:
		x0 = 0.5 * (_x_coords[seg_start - 1] + _x_coords[seg_start])
		_downsample_boundaries.append(x0)
	var bw: float = maxf(6.0, x1 - x0)
	_downsample_rects.append(Rect2(x0, _plot_rect.position.y, bw, _plot_rect.size.y))


func _extract_series_for_mode(n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _mode == MODE_POP_REALMS:
		var pop_vals := PackedFloat64Array()
		pop_vals.resize(n)
		var raw_pop: Array = Array(_annual_series.get("living_pop", []))
		for i in n:
			pop_vals[i] = float(raw_pop[i]) if i < raw_pop.size() else 0.0
		var is_vi_pop: bool = _active_locale_code().strip_edges().to_lower().begins_with("vi")
		var right_tag: String = " (P)" if is_vi_pop else " (R)"
		out.append({
			"id": "living_pop",
			"label": _gl("chart_series_living_pop", "Living Pop"),
			"color": POP_REALM_SERIES_COLORS["living_pop"] as Color,
			"stroke_style": STROKE_SOLID,
			"marker_kind": MARKER_CIRCLE,
			"width": 2.4,
			"right_axis": false,
			"area_fill": true,
			"values": pop_vals,
		})
		var raw_rc: Array = Array(_annual_series.get("realm_counts", []))
		var realm_keys := [
			["chart_series_realm_0", "Qi Refining"],
			["chart_series_realm_1", "Foundation"],
			["chart_series_realm_2", "Core Formation"],
			["chart_series_realm_3", "Nascent Soul"],
			["chart_series_realm_4", "Deity Transf."],
		]
		var strokes := [STROKE_SOLID, STROKE_DASHED, STROKE_SOLID, STROKE_LONG_DASH, STROKE_SOLID]
		var markers := [MARKER_SQUARE, MARKER_CIRCLE, MARKER_TRIANGLE, MARKER_DIAMOND, MARKER_DIAMOND]
		for r in 5:
			var r_vals := PackedFloat64Array()
			r_vals.resize(n)
			for i in n:
				var row_v: Variant = raw_rc[i] if i < raw_rc.size() else null
				if row_v is Array and r < (row_v as Array).size():
					r_vals[i] = float((row_v as Array)[r])
				else:
					r_vals[i] = 0.0
			var is_upper: bool = r >= 2
			var base_lbl: String = _gl(str(realm_keys[r][0]), str(realm_keys[r][1]))
			var r_id: String = "realm_%d" % r
			out.append({
				"id": r_id,
				"label": (base_lbl + right_tag) if is_upper else base_lbl,
				"color": POP_REALM_SERIES_COLORS[r_id] as Color,
				"stroke_style": strokes[r],
				"marker_kind": markers[r],
				"width": 2.4 if r == 4 else (2.25 if r == 3 else (2.15 if is_upper else 1.85)),
				"right_axis": is_upper,
				"area_fill": true,
				"values": r_vals,
			})
		return out

	if _mode == MODE_HIGH_REALMS:
		var raw_rc_hi: Array = Array(_annual_series.get("realm_counts", []))
		var hi_specs := [
			[2, "chart_series_realm_2", "Core Formation", 0, STROKE_SOLID, MARKER_SQUARE, 2.2, false, true],
			[3, "chart_series_realm_3", "Nascent Soul", 2, STROKE_LONG_DASH, MARKER_DIAMOND, 2.2, false, false],
			[4, "chart_series_realm_4", "Deity Transf.", 1, STROKE_SOLID, MARKER_TRIANGLE, 2.6, true, false],
		]
		for hspec in hi_specs:
			var r_idx_hi: int = int(hspec[0])
			var r_vals_hi := PackedFloat64Array()
			r_vals_hi.resize(n)
			for i in n:
				var row_hi: Variant = raw_rc_hi[i] if i < raw_rc_hi.size() else null
				if row_hi is Array and r_idx_hi < (row_hi as Array).size():
					r_vals_hi[i] = maxf(0.0, float((row_hi as Array)[r_idx_hi]))
				else:
					r_vals_hi[i] = 0.0
			var lbl_hi: String = _gl(str(hspec[1]), str(hspec[2]))
			if bool(hspec[7]):
				lbl_hi += " · " + _gl("chart_axis_ht", "DT (R)")
			out.append({
				"id": "realm_%d" % r_idx_hi,
				"label": lbl_hi,
				"color": OKABE_ITO_PALETTE[int(hspec[3])],
				"stroke_style": int(hspec[4]),
				"marker_kind": int(hspec[5]),
				"width": float(hspec[6]),
				"right_axis": bool(hspec[7]),
				"area_fill": bool(hspec[8]),
				"values": r_vals_hi,
			})
		return out

	if _mode == MODE_TOP_SECTS:
		var raw_ts: Array = Array(_annual_series.get("top_sects", []))
		var peak_by_sect: Dictionary = {}
		var latest_order: Array[String] = []
		var seen_latest: Dictionary = {}
		for i in range(mini(n, raw_ts.size()) - 1, -1, -1):
			var row_v: Variant = raw_ts[i]
			if not (row_v is Array):
				continue
			for entry in row_v as Array:
				var parsed: Dictionary = _parse_sect_tuple(entry)
				var sid: String = str(parsed["sect_id"])
				if sid == "":
					continue
				if str(parsed["sect_name"]) != "" and not _sect_names.has(sid):
					_sect_names[sid] = str(parsed["sect_name"])
				var pwr: float = float(parsed["power_score"])
				peak_by_sect[sid] = maxf(float(peak_by_sect.get(sid, 0.0)), pwr)
				if i == mini(n, raw_ts.size()) - 1 and not seen_latest.has(sid):
					seen_latest[sid] = true
					latest_order.append(sid)
		var ordered_sids: Array[String] = []
		for lsid in latest_order:
			if ordered_sids.size() >= 8:
				break
			ordered_sids.append(lsid)
		if ordered_sids.size() < 8:
			var rest: Array[String] = []
			for sid_k in peak_by_sect:
				var s_str: String = str(sid_k)
				if not seen_latest.has(s_str):
					rest.append(s_str)
			rest.sort_custom(func(a: String, b: String) -> bool:
				var pa: float = float(peak_by_sect.get(a, 0.0))
				var pb: float = float(peak_by_sect.get(b, 0.0))
				return pa > pb if not is_equal_approx(pa, pb) else a < b
			)
			for rsid in rest:
				if ordered_sids.size() >= 8:
					break
				ordered_sids.append(rsid)

		for si in ordered_sids.size():
			var sid: String = ordered_sids[si]
			var pwr_vals := PackedFloat64Array()
			var reg_vals := PackedFloat64Array()
			pwr_vals.resize(n)
			reg_vals.resize(n)
			for i in n:
				var found_p: float = 0.0
				var found_r: float = 0.0
				if i < raw_ts.size() and raw_ts[i] is Array:
					for entry in raw_ts[i] as Array:
						var parsed2: Dictionary = _parse_sect_tuple(entry)
						if str(parsed2["sect_id"]) == sid:
							found_p = float(parsed2["power_score"])
							found_r = float(parsed2["regions"])
							break
				pwr_vals[i] = found_p
				reg_vals[i] = found_r
			out.append({
				"id": sid,
				"label": str(_sect_names.get(sid, sid)),
				"color": OKABE_ITO_PALETTE[si % OKABE_ITO_PALETTE.size()],
				"stroke_style": si % 4,
				"marker_kind": si % 4,
				"width": 2.2 if si < 3 else 1.8,
				"area_fill": si == 0,
				"values": pwr_vals,
				"aux_values": reg_vals,
				"is_sect": true,
			})
		return out

	if _mode == MODE_FLOWS:
		var flow_specs := [
			["births", "chart_series_births", "Births", FLOW_SERIES_COLORS["births"], STROKE_SOLID, MARKER_CIRCLE, false, true],
			["deaths_nat", "chart_series_deaths_nat", "Natural Deaths", FLOW_SERIES_COLORS["deaths_nat"], STROKE_LONG_DASH, MARKER_SQUARE, false, false],
			["deaths_viol", "chart_series_deaths_viol", "Violent Deaths", FLOW_SERIES_COLORS["deaths_viol"], STROKE_DASHED, MARKER_DIAMOND, false, false],
			["active_wars", "chart_series_active_wars", "Active Wars", FLOW_SERIES_COLORS["active_wars"], STROKE_DOTTED, MARKER_TRIANGLE, true, false],
		]
		for fspec in flow_specs:
			var f_key: String = str(fspec[0])
			var raw_farr: Array = Array(_annual_series.get(f_key, []))
			var f_vals := PackedFloat64Array()
			f_vals.resize(n)
			for i in n:
				f_vals[i] = maxf(0.0, float(raw_farr[i])) if i < raw_farr.size() else 0.0
			out.append({
				"id": f_key,
				"label": _gl(str(fspec[1]), str(fspec[2])),
				"color": fspec[3] as Color,
				"stroke_style": int(fspec[4]),
				"marker_kind": int(fspec[5]),
				"width": 2.2,
				"right_axis": bool(fspec[6]),
				"area_fill": bool(fspec[7]),
				"values": f_vals,
			})
		return out

	# MODE_ECONOMY_WARS: dual-axis (Left: money_supply & gdp_turnover; Right: commons_min_cover & active_wars)
	var econ_specs := [
		["money_supply", "chart_series_money_supply", "Spirit Stones", 0, STROKE_SOLID, MARKER_CIRCLE, false, true],
		["gdp_turnover", "chart_series_gdp_turnover", "Annual Trade", 2, STROKE_LONG_DASH, MARKER_SQUARE, false, false],
		["commons_min_cover", "chart_series_commons_cover", "Commons Cover", 4, STROKE_DASHED, MARKER_DIAMOND, true, false],
		["active_wars", "chart_series_active_wars", "Active Wars", 1, STROKE_DOTTED, MARKER_TRIANGLE, true, false],
	]
	for spec in econ_specs:
		var col_key: String = str(spec[0])
		var raw_arr: Array = Array(_annual_series.get(col_key, []))
		var vals := PackedFloat64Array()
		vals.resize(n)
		for i in n:
			vals[i] = maxf(0.0, float(raw_arr[i])) if i < raw_arr.size() else 0.0
		out.append({
			"id": col_key,
			"label": _gl(str(spec[1]), str(spec[2])),
			"color": OKABE_ITO_PALETTE[int(spec[3])],
			"stroke_style": int(spec[4]),
			"marker_kind": int(spec[5]),
			"width": 2.2,
			"right_axis": bool(spec[6]),
			"area_fill": bool(spec[7]),
			"values": vals,
		})
	return out


static func _parse_sect_tuple(entry: Variant) -> Dictionary:
	if entry is Array:
		var arr: Array = entry as Array
		if arr.is_empty():
			return {"sect_id": "", "sect_name": "", "power_score": 0.0, "regions": 0.0}
		return {
			"sect_id": str(arr[0]).strip_edges(),
			"sect_name": "",
			"power_score": float(arr[3]) if arr.size() > 3 else 0.0,
			"regions": float(arr[4]) if arr.size() > 4 else 0.0,
		}
	if entry is Dictionary:
		var d: Dictionary = entry as Dictionary
		return {
			"sect_id": str(d.get("sect_id", d.get("id", ""))).strip_edges(),
			"sect_name": str(d.get("sect_name", d.get("name", ""))).strip_edges(),
			"power_score": float(d.get("power_score", d.get("power", 0.0))),
			"regions": float(d.get("regions", 0.0)),
		}
	return {"sect_id": "", "sect_name": "", "power_score": 0.0, "regions": 0.0}


func _rebuild_hover_cache() -> void:
	_hover_lines.clear()
	_hover_header = ""
	_hover_box_rect = Rect2()
	if _hover_idx < 0 or _hover_idx >= _years.size():
		return
	var yr: int = _years[_hover_idx]
	var res_y: int = _resolutions[_hover_idx] if _hover_idx < _resolutions.size() else 1
	_hover_header = _gl("chart_year_fmt", "Y{year}", {"year": yr})
	if res_y >= 5:
		_hover_header += " · " + _gl("chart_bucket_5y", "5-yr bucket")

	var max_line_w: float = 0.0
	var font: Font = get_theme_default_font()
	if font != null:
		max_line_w = font.get_string_size(_hover_header, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11).x

	var loc_code: String = _active_locale_code()
	var max_rows: int = mini(_series_cache.size(), 8)
	for si in max_rows:
		var s: Dictionary = _series_cache[si]
		var vals: PackedFloat64Array = s["values"] as PackedFloat64Array
		var v: float = float(vals[_hover_idx]) if _hover_idx < vals.size() else 0.0
		var txt: String
		if bool(s.get("is_sect", false)):
			var aux: PackedFloat64Array = s["aux_values"] as PackedFloat64Array
			var reg_v: int = int(roundf(float(aux[_hover_idx]))) if _hover_idx < aux.size() else 0
			txt = "%s: %s" % [
				str(s["label"]),
				_gl("chart_sect_regions_fmt", "{power} pwr · {regions} reg", {"power": _fmt_compact(v, loc_code), "regions": reg_v}),
			]
		else:
			txt = "%s: %s" % [str(s["label"]), _fmt_compact(v, loc_code)]
		_hover_lines.append({"color": s["color"], "text": txt})
		if font != null:
			var lw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11).x + 14.0
			max_line_w = maxf(max_line_w, lw)

	var box_w: float = clampf(max_line_w + 18.0, 130.0, maxf(150.0, _plot_rect.size.x * 0.56))
	var box_h: float = 22.0 + float(_hover_lines.size()) * 14.5 + 8.0
	var hx: float = _x_coords[_hover_idx]
	var bx: float = hx + 10.0
	if bx + box_w > _plot_rect.end.x - 4.0:
		bx = hx - box_w - 10.0
	bx = clampf(bx, _plot_rect.position.x + 4.0, maxf(_plot_rect.position.x + 4.0, _plot_rect.end.x - box_w - 4.0))
	var by: float = clampf(_plot_rect.position.y + 6.0, _plot_rect.position.y + 2.0, maxf(_plot_rect.position.y + 2.0, _plot_rect.end.y - box_h - 4.0))
	_hover_box_rect = Rect2(bx, by, box_w, minf(box_h, _plot_rect.size.y - 6.0))


func _draw() -> void:
	if size.x <= 8.0 or size.y <= 8.0:
		return
	var font: Font = get_theme_default_font()

	# Warm parchment canvas & recessed plot area
	draw_rect(Rect2(Vector2.ZERO, size), PARCHMENT_BG, true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(Illustrated.SEPIA, 0.8), false, 1.0)
	draw_rect(_plot_rect, PARCHMENT_PLOT, true)

	# Dynamic Age / Era background bands (subtle washes inside plot + dedicated 16px header strip strictly above plot)
	var era_strip_h: float = 16.0
	var era_strip_y: float = _plot_rect.position.y - era_strip_h - 3.0
	var last_era_lbl_end_x: float = -INF
	if not _era_bands.is_empty():
		draw_rect(
			Rect2(_plot_rect.position.x, era_strip_y, _plot_rect.size.x, era_strip_h),
			Color(PARCHMENT_PLOT, 0.55),
			true
		)
		draw_line(
			Vector2(_plot_rect.position.x, era_strip_y + era_strip_h),
			Vector2(_plot_rect.end.x, era_strip_y + era_strip_h),
			Color(GILT_INK, 0.30),
			1.0
		)
	for eb in _era_bands:
		var er: Rect2 = eb["rect"] as Rect2
		var ecol: Color = eb["color"] as Color
		draw_rect(er, ecol, true)
		var hdr_rect := Rect2(er.position.x, era_strip_y, er.size.x, era_strip_h)
		draw_rect(hdr_rect, Color(ecol.r, ecol.g, ecol.b, minf(0.30, ecol.a * 2.0)), true)
		draw_line(
			Vector2(er.position.x, era_strip_y),
			Vector2(er.position.x, era_strip_y + era_strip_h),
			Color(GILT_INK, 0.42),
			1.0
		)
		if font != null:
			var text_x: float = er.position.x + 4.0
			var right_cap: float = minf(er.end.x - 4.0, _plot_rect.end.x - 3.0)
			var avail_w: float = right_cap - text_x
			if text_x >= last_era_lbl_end_x + 6.0 and avail_w >= 28.0:
				var elbl: String = _elide_string(font, str(eb["label"]), avail_w, 9)
				if elbl != "":
					var drawn_w: float = font.get_string_size(elbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9).x
					draw_string(
						font,
						Vector2(text_x, era_strip_y + 11.5),
						elbl,
						HORIZONTAL_ALIGNMENT_LEFT,
						avail_w,
						9,
						Color(GILT_INK, 0.90)
					)
					last_era_lbl_end_x = text_x + drawn_w

	# 5-year downsampled historical segment shading
	for dr in _downsample_rects:
		draw_rect(dr, DOWNSAMPLE_BAND, true)
	for bx in _downsample_boundaries:
		var y_cur: float = _plot_rect.position.y
		while y_cur < _plot_rect.end.y:
			draw_line(
				Vector2(bx, y_cur),
				Vector2(bx, minf(_plot_rect.end.y, y_cur + 5.0)),
				Color(GILT_INK, 0.55),
				1.0
			)
			y_cur += 9.0

	# Banded small-multiples horizontal tracks (`pop_realms`) OR standard horizontal gridlines
	if not _band_guides.is_empty():
		for bg in _band_guides:
			var bcol: Color = bg["color"] as Color
			var btop: float = float(bg["top_y"])
			var bbot: float = float(bg["bottom_y"])
			var bmid: float = float(bg["mid_y"])
			draw_rect(
				Rect2(_plot_rect.position.x, btop, _plot_rect.size.x, maxf(1.0, bbot - btop)),
				Color(bcol.r, bcol.g, bcol.b, 0.04),
				true
			)
			draw_line(Vector2(_plot_rect.position.x, bbot), Vector2(_plot_rect.end.x, bbot), Color(AXIS_INK, 0.22), 1.0)
			if font != null:
				var tag_s: String = "%s %s" % [str(bg["label"]), str(bg["range_text"])]
				if bool(bg["right_axis"]):
					draw_string(
						font,
						Vector2(_plot_rect.end.x + 5.0, bmid + 3.5),
						tag_s,
						HORIZONTAL_ALIGNMENT_LEFT,
						size.x - _plot_rect.end.x - 8.0,
						9,
						bcol.darkened(0.18)
					)
				else:
					draw_string(
						font,
						Vector2(4.0, bmid + 3.5),
						tag_s,
						HORIZONTAL_ALIGNMENT_RIGHT,
						_plot_rect.position.x - 10.0,
						9,
						bcol.darkened(0.18)
					)
	else:
		for yt in _y_ticks:
			var yy: float = float(yt["y"])
			draw_line(Vector2(_plot_rect.position.x, yy), Vector2(_plot_rect.end.x, yy), GRID_INK, 1.0)
			if font != null:
				draw_string(
					font,
					Vector2(4.0, yy + 4.0),
					str(yt["label"]),
					HORIZONTAL_ALIGNMENT_RIGHT,
					_plot_rect.position.x - 10.0,
					10,
					AXIS_INK
				)

		for yt2 in _y2_ticks:
			var yy2: float = float(yt2["y"])
			if font != null:
				draw_string(
					font,
					Vector2(_plot_rect.end.x + 5.0, yy2 + 4.0),
					str(yt2["label"]),
					HORIZONTAL_ALIGNMENT_LEFT,
					40.0,
					10,
					GILT_INK
				)

	# Dynamic Era boundary markers
	for et in _era_ticks:
		var ex: float = float(et["x"])
		var ey: float = _plot_rect.position.y
		while ey < _plot_rect.end.y:
			draw_line(
				Vector2(ex, ey),
				Vector2(ex, minf(_plot_rect.end.y, ey + 4.0)),
				Color(GILT_INK, 0.50),
				1.0
			)
			ey += 8.0

	# Major-event tick markers along the X-axis (era shifts, ruins, Great Power shifts)
	for evt in _event_ticks:
		var evx: float = float(evt["x"])
		var evc: Color = evt["color"] as Color
		var evk: String = str(evt["kind"])
		var tick_h: float = 7.0 if evk == "era" else 5.0
		draw_line(
			Vector2(evx, _plot_rect.end.y - tick_h),
			Vector2(evx, _plot_rect.end.y),
			evc,
			1.6
		)
		if evk == "ruin":
			draw_circle(Vector2(evx, _plot_rect.end.y - tick_h - 1.0), 1.8, evc)

	# Axes border
	draw_line(
		Vector2(_plot_rect.position.x, _plot_rect.position.y),
		Vector2(_plot_rect.position.x, _plot_rect.end.y),
		AXIS_INK,
		1.5
	)
	draw_line(
		Vector2(_plot_rect.position.x, _plot_rect.end.y),
		Vector2(_plot_rect.end.x, _plot_rect.end.y),
		AXIS_INK,
		1.5
	)
	if not _y2_ticks.is_empty():
		draw_line(
			Vector2(_plot_rect.end.x, _plot_rect.position.y),
			Vector2(_plot_rect.end.x, _plot_rect.end.y),
			Color(GILT_INK, 0.75),
			1.2
		)

	# Top subtle helper / 5-yr bucket legend caption + optional dual-axis headers
	if font != null:
		if _y_axis_header != "":
			draw_string(font, Vector2(4.0, 14.0), _y_axis_header, HORIZONTAL_ALIGNMENT_LEFT, _y_axis_header_end_x - 2.0, 9, AXIS_INK)
		if _y2_axis_header != "":
			var y2_col: Color = (
				(POP_REALM_SERIES_COLORS["realm_4"] as Color)
				if _mode == MODE_POP_REALMS
				else OKABE_ITO_PALETTE[1]
			)
			var y2_w_meas: float = font.get_string_size(_y2_axis_header, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9).x
			var y2_x: float = minf(_plot_rect.end.x + 4.0, size.x - y2_w_meas - 4.0)
			draw_string(font, Vector2(y2_x, 14.0), _y2_axis_header, HORIZONTAL_ALIGNMENT_LEFT, size.x - y2_x - 2.0, 9, y2_col)
		var top_note: String = _downsample_caption if _has_downsampled else _hover_hint_caption
		draw_string(
			font,
			Vector2(_top_note_x, 14.0),
			top_note,
			HORIZONTAL_ALIGNMENT_LEFT,
			_top_note_max_w,
			10,
			GILT_INK
		)

	# Empty state
	if _years.is_empty() or _series_cache.is_empty():
		if font != null:
			draw_string(
				font,
				Vector2(_plot_rect.position.x, _plot_rect.position.y + _plot_rect.size.y * 0.52),
				_empty_label,
				HORIZONTAL_ALIGNMENT_CENTER,
				_plot_rect.size.x,
				12,
				Color(AXIS_INK, 0.75)
			)
		return

	# X-axis year ticks
	for xt in _x_ticks:
		var xx: float = float(xt["x"])
		draw_line(Vector2(xx, _plot_rect.end.y), Vector2(xx, _plot_rect.end.y + 4.0), AXIS_INK, 1.2)
		if font != null:
			draw_string(
				font,
				Vector2(xx - 24.0, _plot_rect.end.y + 16.0),
				str(xt["label"]),
				HORIZONTAL_ALIGNMENT_CENTER,
				48.0,
				10,
				AXIS_INK
			)

	# Plot each cached series
	var pt_count: int = _years.size()
	var marker_step: int = maxi(1, int(ceilf(float(pt_count) / 14.0)))
	for s in _series_cache:
		var col: Color = s["color"] as Color
		var pts: PackedVector2Array = s["points"] as PackedVector2Array
		var fill_poly: PackedVector2Array = s["fill_poly"] as PackedVector2Array
		if fill_poly.size() >= 3:
			draw_polygon(fill_poly, s["fill_colors"] as PackedColorArray)

		var stroke_style: int = int(s["stroke_style"])
		var lw: float = float(s["width"])
		if pts.size() >= 2:
			if stroke_style == STROKE_SOLID:
				draw_polyline(pts, col, lw, true)
			else:
				var segs: PackedVector2Array = s["dash_segs"] as PackedVector2Array
				if segs.size() >= 2:
					draw_multiline(segs, col, lw, true)
		elif pts.size() == 1:
			_draw_marker(pts[0], col, int(s["marker_kind"]), 4.0)

		var mkind: int = int(s["marker_kind"])
		var m_rad: float = 3.5 if bool(s.get("right_axis", false)) else 2.6
		for pi in range(0, pts.size(), marker_step):
			_draw_marker(pts[pi], col, mkind, m_rad)
		if pts.size() > 1:
			_draw_marker(pts[pts.size() - 1], col, mkind, m_rad + 0.3)

	# Hover crosshair & clamped parchment readout card
	if _hover_idx >= 0 and _hover_idx < _x_coords.size():
		var hx: float = _x_coords[_hover_idx]
		draw_line(
			Vector2(hx, _plot_rect.position.y),
			Vector2(hx, _plot_rect.end.y),
			Color(AXIS_INK, 0.72),
			1.2
		)
		for s in _series_cache:
			var pts2: PackedVector2Array = s["points"] as PackedVector2Array
			if _hover_idx < pts2.size():
				var hp: Vector2 = pts2[_hover_idx]
				draw_circle(hp, 5.2, PARCHMENT_PLOT)
				_draw_marker(hp, s["color"] as Color, int(s["marker_kind"]), 3.8)
		if _hover_box_rect.size.x > 10.0 and font != null:
			draw_rect(_hover_box_rect, READOUT_BG, true)
			draw_rect(_hover_box_rect, READOUT_BORDER, false, 1.2)
			var rx: float = _hover_box_rect.position.x + 8.0
			var ry: float = _hover_box_rect.position.y + 15.0
			var max_tw: float = _hover_box_rect.size.x - 16.0
			draw_string(font, Vector2(rx, ry), _hover_header, HORIZONTAL_ALIGNMENT_LEFT, max_tw, 11, GILT_INK)
			ry += 15.0
			for hline in _hover_lines:
				if ry > _hover_box_rect.end.y - 3.0:
					break
				draw_circle(Vector2(rx + 3.5, ry - 3.5), 3.2, hline["color"] as Color)
				draw_string(
					font,
					Vector2(rx + 11.0, ry),
					str(hline["text"]),
					HORIZONTAL_ALIGNMENT_LEFT,
					max_tw - 11.0,
					10,
					AXIS_INK
				)
				ry += 14.0

	# Legend strip
	if font != null:
		for li in _legend_items:
			var lcol: Color = li["color"] as Color
			draw_line(li["swatch_from"] as Vector2, li["swatch_to"] as Vector2, lcol, 2.2, true)
			_draw_marker(li["marker_pos"] as Vector2, lcol, int(li["marker_kind"]), 2.8)
			draw_string(font, li["text_pos"] as Vector2, str(li["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, AXIS_INK)

	# Unified Art Bible §7.12 double focus ring (bone outer, ink inner)
	if has_focus():
		draw_rect(Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)), Illustrated.BONE, false, 2.0)
		draw_rect(Rect2(Vector2(3.0, 3.0), size - Vector2(6.0, 6.0)), AXIS_INK, false, 1.0)


func _elide_string(font: Font, raw_text: String, max_w: float, font_size: int) -> String:
	var clean: String = raw_text.strip_edges()
	if clean == "" or max_w <= 4.0:
		return ""
	if font.get_string_size(clean, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x <= max_w:
		return clean
	var ell: String = "…"
	var ell_w: float = font.get_string_size(ell, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	if ell_w >= max_w:
		return ""
	var cut: int = clean.length() - 1
	while cut > 0:
		var cand: String = clean.substr(0, cut).strip_edges()
		if cand == "":
			return ""
		if font.get_string_size(cand + ell, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x <= max_w:
			return cand + ell
		cut -= 1
	return ""


func _draw_marker(pos: Vector2, col: Color, mkind: int, r: float) -> void:
	match mkind:
		MARKER_SQUARE:
			draw_rect(Rect2(pos.x - r, pos.y - r, r * 2.0, r * 2.0), col, true)
		MARKER_DIAMOND:
			var dr: float = r * 1.2
			_dia_buf[0] = Vector2(pos.x, pos.y - dr)
			_dia_buf[1] = Vector2(pos.x + dr, pos.y)
			_dia_buf[2] = Vector2(pos.x, pos.y + dr)
			_dia_buf[3] = Vector2(pos.x - dr, pos.y)
			draw_colored_polygon(_dia_buf, col)
		MARKER_TRIANGLE:
			_tri_buf[0] = Vector2(pos.x, pos.y - r * 1.25)
			_tri_buf[1] = Vector2(pos.x + r * 1.15, pos.y + r)
			_tri_buf[2] = Vector2(pos.x - r * 1.15, pos.y + r)
			draw_colored_polygon(_tri_buf, col)
		_:
			draw_circle(pos, r, col)


func _gui_input(event: InputEvent) -> void:
	if _years.is_empty():
		return
	if event is InputEventMouseMotion:
		var pos: Vector2 = (event as InputEventMouseMotion).position
		if _plot_rect.grow(8.0).has_point(pos):
			var nearest: int = _nearest_index_for_x(pos.x)
			set_hover_index(nearest)
		elif _hover_idx >= 0:
			set_hover_index(-1)
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.keycode == KEY_LEFT:
				var prev_i: int = (_years.size() - 1) if _hover_idx < 0 else maxi(0, _hover_idx - 1)
				set_hover_index(prev_i)
				accept_event()
			elif ke.keycode == KEY_RIGHT:
				var next_i: int = 0 if _hover_idx < 0 else mini(_years.size() - 1, _hover_idx + 1)
				set_hover_index(next_i)
				accept_event()
			elif ke.keycode == KEY_ESCAPE and _hover_idx >= 0:
				set_hover_index(-1)
				accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover_idx >= 0:
		set_hover_index(-1)


func _nearest_index_for_x(x_pos: float) -> int:
	var best_i: int = 0
	var best_d: float = INF
	for i in _x_coords.size():
		var d: float = absf(_x_coords[i] - x_pos)
		if d < best_d:
			best_d = d
			best_i = i
	return best_i
