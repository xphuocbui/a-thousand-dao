extends Control
## PROTOTYPE - NOT FOR PRODUCTION.
## Value-over-time plot for the motion demo: each series is sampled once per frame, values 0..1.

var duration: float = 1.0
var label: String = ""
var colors: Array = [Color("#e8c66a"), Color(0.62, 0.62, 0.62)]
var _series: Array = []
var _t: float = 0.0


## Clears the plot for a new pass of [param dur] seconds of animation time.
func reset(dur: float, lbl: String, series_colors: Array = []) -> void:
	duration = maxf(0.01, dur)
	label = lbl
	if not series_colors.is_empty():
		colors = series_colors
	_series = []
	_t = 0.0
	queue_redraw()


## Adds one sample per series at animation time [param t].
func add_sample(t: float, values: Array) -> void:
	_t = t
	while _series.size() < values.size():
		_series.append(PackedVector2Array())
	var y_top: float = 14.0
	var y_bot: float = size.y - 8.0
	for i in values.size():
		var v: float = clampf(float(values[i]), -0.05, 1.05)
		var s: PackedVector2Array = _series[i]
		s.append(Vector2(t / duration * size.x, y_bot - v * (y_bot - y_top)))
		_series[i] = s
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.28))
	var y_top: float = 14.0
	var y_bot: float = size.y - 8.0
	draw_line(Vector2(0, y_top), Vector2(size.x, y_top), Color(1, 1, 1, 0.08))
	draw_line(Vector2(0, y_bot), Vector2(size.x, y_bot), Color(1, 1, 1, 0.08))
	var font: Font = get_theme_default_font()
	draw_string(font, Vector2(6, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.5))
	for i in range(_series.size() - 1, -1, -1):
		var s: PackedVector2Array = _series[i]
		if s.size() >= 2:
			draw_polyline(s, colors[i % colors.size()], 2.0, true)
	var x: float = _t / duration * size.x
	draw_line(Vector2(x, 0), Vector2(x, size.y), Color(1, 1, 1, 0.3), 1.0)
