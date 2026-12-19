extends RefCounted
## PROTOTYPE - NOT FOR PRODUCTION.
## Suggested shared motion tokens: Emil Kowalski's curves and durations translated to Godot 4.7 Tweens.
## Use with PropertyTweener.set_custom_interpolator(func(x): return Motion.ease_out_strong(x)).

## Strong ease-out for UI enter / exit (CSS cubic-bezier(0.23, 1, 0.32, 1)).
const EASE_OUT_STRONG := Vector4(0.23, 1.0, 0.32, 1.0)
## Strong ease-in-out for on-screen movement (CSS cubic-bezier(0.77, 0, 0.175, 1)).
const EASE_IN_OUT_STRONG := Vector4(0.77, 0.0, 0.175, 1.0)

## Window / workbench entrance.
const ENTER_SEC := 0.14
## Window / popover exit (faster than the entrance: the system's response snaps).
const EXIT_SEC := 0.10
## Pointer press and release feedback.
const PRESS_SEC := 0.10
const RELEASE_SEC := 0.16
const PRESS_SCALE := 0.97
## Popover open.
const POPOVER_SEC := 0.15
const POPOVER_FROM_SCALE := 0.96
## Entrance settle distance in px.
const SETTLE_PX := 8.0


## Returns the strong ease-out curve at progress [param x] (0..1).
static func ease_out_strong(x: float) -> float:
	return cubic_bezier(EASE_OUT_STRONG, x)


## Returns the strong ease-in-out curve at progress [param x] (0..1).
static func ease_in_out_strong(x: float) -> float:
	return cubic_bezier(EASE_IN_OUT_STRONG, x)


## Evaluates a CSS-style cubic-bezier(x1, y1, x2, y2) easing at progress [param x] (0..1).
static func cubic_bezier(c: Vector4, x: float) -> float:
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	# Newton-Raphson for the curve parameter t whose x equals the progress, then bisection as a fallback.
	var t: float = x
	for _i in 8:
		var err: float = _axis(c.x, c.z, t) - x
		if absf(err) < 0.00001:
			return _axis(c.y, c.w, t)
		var d: float = _axis_d(c.x, c.z, t)
		if absf(d) < 0.000001:
			break
		t = clampf(t - err / d, 0.0, 1.0)
	var lo: float = 0.0
	var hi: float = 1.0
	t = x
	for _i in 40:
		var v: float = _axis(c.x, c.z, t)
		if absf(v - x) < 0.00001:
			break
		if v < x:
			lo = t
		else:
			hi = t
		t = (lo + hi) * 0.5
	return _axis(c.y, c.w, t)


static func _axis(p1: float, p2: float, t: float) -> float:
	var u: float = 1.0 - t
	return 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t


static func _axis_d(p1: float, p2: float, t: float) -> float:
	var u: float = 1.0 - t
	return 3.0 * u * u * p1 + 6.0 * u * t * (p2 - p1) + 3.0 * t * t * (1.0 - p2)
