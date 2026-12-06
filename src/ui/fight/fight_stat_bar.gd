class_name FightStatBar
extends Control
## A fight-screen stat bar (design/ux/interaction-patterns.md, Stat bar): a filled bar with its name and numbers drawn
## inside, an optional locked (reserved) segment at the far end, and a mirrored fill for the foe's column so both
## columns fill from the outside in. Display only: the fight screen sets [member value], [member max_value] and
## [member reserved] from the recorded fight.

## The bar's name ("Health", "Linh lực").
var title: String = ""
## Current and maximum value.
var value: float = 0.0
var max_value: float = 1.0
## The locked share of [member max_value] drawn as a hatched segment at the far end (reserved linh lực).
var reserved: float = 0.0
## Fill colour.
var fill: Color = Color(0.75, 0.25, 0.25)
## True fills from the right (the foe's column).
var mirrored: bool = false
## Optional words after the numbers ("loadout only: not recorded").
var note: String = ""
## True draws the fill hatched (ward shields, art bible Section 4).
var hatched: bool = false
## Trailing damage-lag bar (enabled on Health bars): holds briefly after HP drops, then ease-out drains.
var lag_enabled: bool = false
var lag_color: Color = Color("#C9A46B")
var lag_hold_sec: float = 0.15
var lag_drain_sec: float = 0.60
var lag_value: float = 0.0

## Width in pixels of the dark outline drawn behind the stat bar label for crisp contrast over fills.
var text_outline_size: int = 3

var _lag_hold_left: float = 0.0
var _lag_drain_start: float = 0.0
var _lag_drain_elapsed: float = 0.0
var _lag_draining: bool = false
var _lag_initialized: bool = false

const TROUGH_BG := Color("#18110C")
const TROUGH_RIM := Color("#8A6D3B", 0.85)
const LEAD_HIGHLIGHT := Color(1.0, 0.97, 0.90, 0.58)
const TEXT_OUTLINE := Color("#100A06")
const TEXT_SHADOW := Color(0.05, 0.03, 0.02, 0.90)
const BRIGHT_FILL_SCRIM := Color(0.08, 0.05, 0.03, 0.52)
const BRIGHT_FILL_LUMINANCE_THRESHOLD := 0.18
const TEXT_DEFAULT := Color("#F8F4EC")


## Computes WCAG 2.1 sRGB relative luminance for [param c] in [0.0, 1.0].
static func relative_luminance(c: Color) -> float:
	var sr: float = c.r / 12.92 if c.r <= 0.03928 else pow((c.r + 0.055) / 1.055, 2.4)
	var sg: float = c.g / 12.92 if c.g <= 0.03928 else pow((c.g + 0.055) / 1.055, 2.4)
	var sb: float = c.b / 12.92 if c.b <= 0.03928 else pow((c.b + 0.055) / 1.055, 2.4)
	return 0.2126 * sr + 0.7152 * sg + 0.0722 * sb


## Computes WCAG 2.1 contrast ratio between [param a] and [param b] (1.0 .. 21.0).
static func contrast_ratio(a: Color, b: Color) -> float:
	var la: float = relative_luminance(a)
	var lb: float = relative_luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _init() -> void:
	custom_minimum_size = Vector2(0, 24)
	mouse_filter = Control.MOUSE_FILTER_PASS


func _reset_lag(inited: bool) -> void:
	lag_value = value
	_lag_initialized = inited
	_lag_hold_left = 0.0
	_lag_draining = false
	_lag_drain_elapsed = 0.0
	_lag_drain_start = value


## Sets the readings and redraws. Updates the trailing damage-lag state when [member lag_enabled] is true.
func set_reading(v: float, mx: float, res: float = 0.0) -> void:
	var prev_value: float = value
	value = maxf(0.0, v)
	max_value = maxf(1.0, mx)
	reserved = clampf(res, 0.0, max_value)
	if not lag_enabled:
		_reset_lag(false)
	elif not _lag_initialized or value >= lag_value:
		_reset_lag(true)
	elif value < prev_value:
		lag_value = maxf(lag_value, prev_value)
		_lag_hold_left = maxf(0.0, lag_hold_sec)
		_lag_draining = false
		_lag_drain_elapsed = 0.0
		_lag_drain_start = lag_value
	elif not _lag_draining and _lag_hold_left <= 0.0:
		_lag_hold_left = maxf(0.0, lag_hold_sec)
	queue_redraw()


## Snaps the trailing damage-lag bar immediately to [member value] (used on load, seek/scrub jumps, or reset).
func snap_lag() -> void:
	_reset_lag(true)
	queue_redraw()


## Advances the trailing damage-lag hold and ease-out drain by [param delta] seconds; snaps under [param reduced_motion].
func step_lag(delta: float, reduced_motion: bool = false) -> void:
	if not lag_enabled:
		return
	if reduced_motion or value >= lag_value:
		if not is_equal_approx(lag_value, value) or _lag_draining or _lag_hold_left > 0.0:
			snap_lag()
		return
	if delta <= 0.0:
		return
	var rem: float = delta
	if _lag_hold_left > 0.0:
		if rem <= _lag_hold_left:
			_lag_hold_left -= rem
			return
		rem -= _lag_hold_left
		_lag_hold_left = 0.0
		_lag_draining = true
		_lag_drain_start = lag_value
		_lag_drain_elapsed = 0.0
	if not _lag_draining:
		_lag_draining = true
		_lag_drain_start = lag_value
		_lag_drain_elapsed = 0.0
	_lag_drain_elapsed += rem
	var dur: float = maxf(0.001, lag_drain_sec)
	var p: float = clampf(_lag_drain_elapsed / dur, 0.0, 1.0)
	var ease_out: float = 1.0 - pow(1.0 - p, 2.0)
	lag_value = lerpf(_lag_drain_start, value, ease_out)
	if p >= 1.0 or lag_value <= value + 0.001:
		lag_value = value
		_lag_draining = false
		_lag_drain_elapsed = 0.0
	queue_redraw()


func _draw() -> void:
	var outer := Rect2(Vector2.ZERO, size)
	draw_rect(outer, TROUGH_BG)
	var r: Rect2 = outer.grow(-2.0)
	if r.size.x > 0.0 and r.size.y > 0.0:
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2.0)), Color(0.0, 0.0, 0.0, 0.42))
	if lag_enabled and lag_value > value and r.size.x > 0.0 and r.size.y > 0.0:
		var lag_share: float = clampf(lag_value / max_value, 0.0, 1.0)
		var lw: float = r.size.x * lag_share
		if lw > 0.0:
			var lr := Rect2(Vector2(r.end.x - lw if mirrored else r.position.x, r.position.y), Vector2(lw, r.size.y))
			draw_rect(lr, lag_color)
			draw_rect(Rect2(lr.position, Vector2(lr.size.x, maxf(1.0, lr.size.y * 0.30))), Color(1.0, 0.96, 0.85, 0.24))
			var lbot_h: float = maxf(1.0, lr.size.y * 0.24)
			draw_rect(
				Rect2(Vector2(lr.position.x, lr.end.y - lbot_h), Vector2(lr.size.x, lbot_h)), Color(0.0, 0.0, 0.0, 0.18)
			)
	var share: float = clampf(value / max_value, 0.0, 1.0)
	var w: float = r.size.x * share
	var fr := Rect2(Vector2(r.end.x - w if mirrored else r.position.x, r.position.y), Vector2(w, r.size.y))
	if w > 0.0 and r.size.y > 0.0:
		draw_rect(fr, fill)
		draw_rect(Rect2(fr.position, Vector2(fr.size.x, maxf(1.0, fr.size.y * 0.32))), Color(1.0, 1.0, 1.0, 0.14))
		var bot_h: float = maxf(1.0, fr.size.y * 0.26)
		draw_rect(
			Rect2(Vector2(fr.position.x, fr.end.y - bot_h), Vector2(fr.size.x, bot_h)), Color(0.0, 0.0, 0.0, 0.20)
		)
		if w > 1.5 and share < 0.995:
			var edge_x: float = fr.position.x + 0.5 if mirrored else fr.end.x - 0.5
			draw_line(Vector2(edge_x, fr.position.y), Vector2(edge_x, fr.end.y), LEAD_HIGHLIGHT, 1.0)
	if hatched and w > 0.0:  # ward shields are hatched, so they never read as linh lực (art bible Section 4)
		var hx: float = fr.position.x
		while hx < fr.end.x:
			draw_line(
				Vector2(hx, fr.end.y), Vector2(minf(hx + fr.size.y, fr.end.x), fr.position.y), Color(1, 1, 1, 0.35), 1.0
			)
			hx += 5.0
	if reserved > 0.0:
		var rw: float = r.size.x * reserved / max_value
		var rr := Rect2(Vector2(r.position.x if mirrored else r.end.x - rw, r.position.y), Vector2(rw, r.size.y))
		draw_rect(rr, Color(0.22, 0.20, 0.22, 0.92))
		var x: float = rr.position.x
		while x < rr.end.x:  # hatching: the reserved share is locked, not empty
			draw_line(
				Vector2(x, rr.end.y),
				Vector2(minf(x + rr.size.y, rr.end.x), rr.position.y),
				Color(0.55, 0.50, 0.48, 0.85),
				1.0
			)
			x += 6.0
	draw_rect(outer.grow(-0.5), TROUGH_RIM, false, 1.0)
	var font: Font = get_theme_default_font()
	var fs: int = 12 if size.y <= 19.0 else 14
	var text: String = (
		"%s  %s / %s%s"
		% [
			title,
			HudReadouts.stones_text(value),
			HudReadouts.stones_text(max_value),
			("   " + note) if note != "" else ""
		]
	)
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var tx: float = size.x - tw - 7.0 if mirrored else 7.0
	var ty: float = (size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	var bright_fill: bool = relative_luminance(fill) > BRIGHT_FILL_LUMINANCE_THRESHOLD
	if bright_fill and w > 0.0 and r.size.y > 0.0:
		var sx0: float = maxf(r.position.x, tx - 4.0)
		var sx1: float = minf(r.end.x, tx + tw + 4.0)
		var scrim: Rect2 = Rect2(Vector2(sx0, r.position.y), Vector2(maxf(0.0, sx1 - sx0), r.size.y)).intersection(fr)
		if scrim.size.x > 0.0 and scrim.size.y > 0.0:
			draw_rect(scrim, BRIGHT_FILL_SCRIM)
	draw_string(font, Vector2(tx + 1.0, ty + 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT_SHADOW)
	draw_string_outline(font, Vector2(tx, ty), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, text_outline_size, TEXT_OUTLINE)
	var ink: Color = TEXT_DEFAULT
	if has_theme_color_override(&"text"):
		ink = get_theme_color(&"text")
	elif not bright_fill and has_theme_color(&"text", &"FightStatBar"):
		ink = get_theme_color(&"text", &"FightStatBar")
	draw_string(font, Vector2(tx, ty), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
