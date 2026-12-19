class_name UiMotion
extends RefCounted
## Shared UI motion tokens: one set of curves and durations for every window, workbench, popover and button
## (production/qa/reports/ui-motion-review-2026-12-19.md, findings 2-6; Emil Kowalski's motion rules translated to
## Godot 4.7 tweens). Use the curves through [method PropertyTweener.set_custom_interpolator]:
## [codeblock]
## tw.tween_property(ctrl, "modulate:a", 1.0, UiMotion.ENTER_SEC).set_custom_interpolator(UiMotion.ease_out)
## [/codeblock]
## Reduced motion stays the caller's job (WindowUiHelpers.is_reduced_motion): these are only the values.

## Strong ease-out for anything entering or leaving (CSS cubic-bezier(0.23, 1, 0.32, 1)).
const EASE_OUT_CURVE := Vector4(0.23, 1.0, 0.32, 1.0)
## Strong ease-in-out for things moving on screen (CSS cubic-bezier(0.77, 0, 0.175, 1)).
const EASE_IN_OUT_CURVE := Vector4(0.77, 0.0, 0.175, 1.0)

## Window, screen and workbench entrance.
const ENTER_SEC := 0.14
## Window, screen and popover exit: faster than the entrance (the system's response snaps).
const EXIT_SEC := 0.10
## Pointer press feedback in, and release back out.
const PRESS_SEC := 0.10
const RELEASE_SEC := 0.16
## Scale of a pressed button (subtle: 0.95-0.98).
const PRESS_SCALE := 0.97
## Popover open: from this scale and transparent, anchored at its trigger.
const POPOVER_SEC := 0.15
const POPOVER_FROM_SCALE := 0.96
## Entrance settle distance in layout px.
const SETTLE_PX := 8.0


## The strong ease-out curve at progress [param x] (0..1).
static func ease_out(x: float) -> float:
	return cubic_bezier(EASE_OUT_CURVE, x)


## The strong ease-in-out curve at progress [param x] (0..1).
static func ease_in_out(x: float) -> float:
	return cubic_bezier(EASE_IN_OUT_CURVE, x)


## Evaluates a CSS-style cubic-bezier [param c] = (x1, y1, x2, y2) at progress [param x] (0..1); 0 and 1 are exact.
static func cubic_bezier(c: Vector4, x: float) -> float:
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	# Newton-Raphson for the curve parameter whose x equals the progress; bisection when the slope is too flat.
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
