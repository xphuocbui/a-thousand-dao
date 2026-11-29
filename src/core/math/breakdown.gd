class_name Breakdown
extends RefCounted
## A number that remembers how it was computed, so every value in the game can be
## explained to the player (pillar: Every Number Is Bounded and Visible).
##
## Usage:
## [codeblock]
## var b := Breakdown.new("Tu luyện / mùa")
## b.base("Realm base", 10.0)
## b.mul("Linh căn curve", 0.6)
## b.add_pct("Đạo Đồ", 12.0)
## print(b.total)          # 6.72
## print("\n".join(b.lines()))
## [/codeblock]

## Label of the quantity being computed.
var label: String = ""
## Current value after all steps.
var total: float = 0.0
## Ordered steps: {label, op, value, after}.
var steps: Array = []


func _init(quantity_label: String = "") -> void:
	label = quantity_label


## Sets the starting value.
func base(step_label: String, value: float) -> Breakdown:
	var v: float = _norm_zero(value)
	total = v
	steps.append({"label": step_label, "op": "=", "value": v, "after": total})
	return self


## Adds a flat amount.
func add(step_label: String, value: float) -> Breakdown:
	var v: float = _norm_zero(value)
	total = _norm_zero(total + v)
	steps.append({"label": step_label, "op": "+", "value": v, "after": total})
	return self


## Multiplies by a factor.
func mul(step_label: String, factor: float) -> Breakdown:
	var f: float = _norm_zero(factor)
	total = _norm_zero(total * f)
	steps.append({"label": step_label, "op": "x", "value": f, "after": total})
	return self


## Multiplies by (1 + pct/100); skipped when pct is zero.
## Records an unpolluted [param step_label] alongside raw [code]pct[/code] metadata (ADR-0013 / OQ-2 Option A).
func add_pct(step_label: String, pct: float) -> Breakdown:
	if is_zero_approx(pct):
		return self
	var p: float = _norm_zero(pct)
	var factor: float = _norm_zero(1.0 + p / 100.0)
	total = _norm_zero(total * factor)
	steps.append({
		"label": step_label,
		"op": "x",
		"value": factor,
		"after": total,
		"pct": p,
	})
	return self


## Clamps the running total to [param lo]..[param hi], recording a structured clamp step only when
## the clamp changes [member total] by more than 1e-6 (fixed absolute epsilon, ADR-0013 / OQ-2 Option A).
## Leaves [member total] unmutated with 0 steps appended when [member total] is NaN or bounds are invalid
## (NaN, inverted lo > hi, or degenerate [+INF, +INF] / [-INF, -INF]).
func clamp_to(lo: float, hi: float, step_label: String = "clamp", bound_kind: String = "") -> Breakdown:
	var before: float = total
	if is_nan(before) or not (lo < INF and hi > -INF and lo <= hi):
		return self
	var clamped: float = _norm_zero(clampf(before, lo, hi))
	total = clamped
	if before != clamped and absf(clamped - before) > 1e-6:
		var bk: String = bound_kind
		if bk == "":
			if hi == INF and lo > -INF:
				bk = "floor"
			elif lo == -INF and hi < INF:
				bk = "ceil"
			else:
				bk = "range"
		var side: String = "floor" if before < lo else "ceil"
		steps.append({
			"label": step_label,
			"op": "clamp",
			"value": total,
			"after": total,
			"lo": _norm_zero(lo),
			"hi": _norm_zero(hi),
			"bound_kind": bk,
			"clamped_side": side,
		})
	return self


## Renders the computation as plain-text lines (Debug Terminal, logs, and plain-text fallbacks only).
func lines() -> PackedStringArray:
	var out := PackedStringArray()
	if label != "":
		out.append("%s = %s" % [label, fmt(total)])
	for s in steps:
		match s.op:
			"=":
				out.append("    %-34s = %s" % [s.label, fmt(float(s.value))])
			"+":
				var sv: float = float(s.value)
				var mag: String = fmt(absf(sv))
				var sign_prefix: String = "" if is_nan(sv) else ("+" if (sv >= 0.0 or mag == "0" or mag == "0.00") else "-")
				out.append("    %-34s %s%s  -> %s" % [s.label, sign_prefix, mag, fmt(float(s.after))])
			"x":
				var xlabel: String = str(s.label)
				if s.has("pct"):
					xlabel = "%s (%s)" % [xlabel, fmt(float(s.pct), true)]
				out.append("    %-34s x%s  -> %s" % [xlabel, fmt(float(s.value)), fmt(float(s.after))])
			"clamp":
				var clabel: String = "%s [%s..%s]" % [s.label, fmt(float(s.lo)), fmt(float(s.hi))] if (s.has("lo") and s.has("hi")) else str(s.label)
				out.append("    %-34s -> %s" % [clabel, fmt(float(s.after))])
			_:
				out.append("    %-34s -> %s" % [s.label, fmt(float(s.after))])
	return out


## Serializable structured form for UI tooltips, logs, and saves.
func to_dict() -> Dictionary:
	return {"label": label, "total": total, "steps": steps.duplicate(true)}


## Formats a number for plain-text output (Debug Terminal / logs / tests only; Game UI uses LocaleFormat).
## Uses fixed 1e-6 integer detection, explicit non-finite guards, and symmetric zero normalization (Formula G).
static func fmt(v: float, pct: bool = false) -> String:
	if is_nan(v):
		return "nan"
	if is_inf(v):
		return "inf" if v > 0.0 else "-inf"
	var nv: float = _norm_zero(v)
	if pct:
		if nv == 0.0:
			return "+0.0%"
		if absf(nv) < 0.05:
			return "%+.2f%%" % nv
		return "%+.1f%%" % nv
	if absf(nv) >= 1000.0:
		return "%.0f" % nv
	if absf(nv - roundf(nv)) <= 1e-6:
		var ri: int = int(roundf(nv))
		return "0" if ri == 0 else "%d" % ri
	var s: String = "%.2f" % nv
	return "0.00" if s == "-0.00" else s


## Backward-compatible private alias delegating to [method fmt] until UI callers migrate to LocaleFormat.
static func _fmt(v: float) -> String:
	return fmt(v)


static func _norm_zero(v: float) -> float:
	return 0.0 if v == 0.0 else v
