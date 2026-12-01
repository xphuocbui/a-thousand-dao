class_name HudReadouts
extends RefCounted
## Pure formatting for the HUD's always-on readouts (design/ux/hud.md, HUD Element Specifications 2, 3, 8, 9, 10):
## numbers in, display text out, so the screen holds no rules of its own and tests need no scene.


## Element 9: cultivation progress to the next level as a 0..1 share ([param requirement] 0 or less gives 1).
static func cultivation_share(tu_vi: float, requirement: float) -> float:
	if requirement <= 0.0:
		return 1.0
	return clampf(tu_vi / requirement, 0.0, 1.0)


## Element 9's text: "62%".
static func cultivation_text(tu_vi: float, requirement: float) -> String:
	return "%d%%" % int(floor(cultivation_share(tu_vi, requirement) * 100.0))


## Element 10: "age 84 / 220" (whole years, rounded down).
static func lifespan_text(age: float, lifespan: float) -> String:
	return "%s %s" % [TranslationServer.translate("age"), lifespan_numbers(age, lifespan)]


## Element 10's numbers alone, "84 / 220": the tooltipable part of the readout (styled as a number).
static func lifespan_numbers(age: float, lifespan: float) -> String:
	return "%d / %d" % [int(floor(age)), int(floor(lifespan))]


## Element 10's warning: true when [param warn_share] (lifespan_warn_share) or less of the lifespan is left.
static func lifespan_warning(age: float, lifespan: float, warn_share: float) -> bool:
	if lifespan <= 0.0:
		return true
	return (lifespan - age) / lifespan <= warn_share


## The number separators of the current language (hud.md Localisation: numbers follow the language, 2026-11-22):
## [thousands, decimal], "," and "." in English, "." and "," in Vietnamese.
static func separators() -> Array:
	return [".", ","] if TranslationServer.get_locale().begins_with("vi") else [",", "."]


## Element 2: linh thạch with thousands separators, "1,240" ("1.240" in Vietnamese).
static func stones_text(amount: float) -> String:
	var n: int = int(floor(amount))
	var neg: bool = n < 0
	var digits: String = str(absi(n))
	var out: String = ""
	var sep: String = separators()[0]
	while digits.length() > 3:
		out = sep + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if neg else "") + digits + out


## Resource boxes (elements 2, 8, 10, 33-35): the season's change as "▲ +30", "▼ −12", or "" for no change. Whole
## numbers unless [param decimals] is set; [param suffix] follows the number ("%" for the cultivation rate, " y" for
## lifespan). The sign is always printed, so the change never rests on colour or the mark alone.
static func change_text(delta: float, decimals: int = 0, suffix: String = "") -> String:
	var q: float = snappedf(delta, pow(10.0, -decimals)) if decimals > 0 else roundf(delta)
	if is_zero_approx(q):
		return ""
	var num: String = stones_text(absf(q)) if decimals == 0 else String.num(absf(q), decimals).replace(".", separators()[1])
	return ("▲ +" if q > 0.0 else "▼ −") + num + suffix


## The compact layout's change: the mark alone ("▲", "▼" or "").
static func change_mark(delta: float, decimals: int = 0) -> String:
	var t: String = change_text(delta, decimals)
	return t.left(1)


## Element 10's box number: whole years left, "136 y" (0 when the lifespan is spent).
static func years_left_text(age: float, lifespan: float) -> String:
	return "%d y" % maxi(0, int(floor(lifespan - age)))


## A resource box's number: grouped up to 99,999 ("1,240"), then shortened ("123k", "1.2M"); the full number stays in
## the tooltip and the accessible name (hud.md Resource box).
static func short_number(n: float) -> String:
	var a: float = absf(n)
	var sign: String = "-" if n < 0.0 else ""
	if a < 100000.0:
		return stones_text(n)
	if a < 1000000.0:
		return sign + "%dk" % int(floor(a / 1000.0))
	return sign + String.num(floor(a / 100000.0) / 10.0, 1).replace(".", separators()[1]) + "M"


## Locale profiles for Formula F5 spirit-stone formatting (market.md F5, AC-MK-10a, ADR-0010 data-driven lookup).
const STONE_PROFILES := {
	"vi": {
		"thousands": ".",
		"decimal": ",",
		"plain_unit": "linh thạch",
		"full_units": ["Hạ", "Trung", "Thượng", "Cực"],
		"compact_codes": ["H", "Tr", "Th", "C"],
	},
	"en": {
		"thousands": ",",
		"decimal": ".",
		"plain_unit": "Spirit Stones",
		"full_units": ["Lower", "Mid", "High", "Supreme"],
		"compact_codes": ["L", "M", "H", "S"],
	},
}


static func _stone_profile(locale_override: String = "") -> Dictionary:
	var raw: String = locale_override if locale_override != "" else TranslationServer.get_locale()
	var code: String = raw.to_lower().get_slice("_", 0).get_slice("-", 0)
	return STONE_PROFILES.get(code, STONE_PROFILES["en"])


static func _group_unsigned(m: int, sep: String) -> String:
	var digits: String = str(maxi(0, m))
	var out: String = ""
	while digits.length() > 3:
		out = sep + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return digits + out


static func _fmt_tenths(m: int, div10: int, code: String, dec: String) -> String:
	var q10: int = m / div10
	var whole: int = q10 / 10
	var frac: int = q10 % 10
	if frac > 0:
		return "%d%s%d%s" % [whole, dec, frac, code]
	return "%d%s" % [whole, code]


## Lossless 100x xianxia denomination decomposition for Spirit Stones (market.md Formula F5, AC-MK-10a):
## 1 Cực = 100 Thượng = 10,000 Trung = 1,000,000 Hạ. Presentation only; never mutates stored balances.
static func decompose_lt_parts(val: float, is_delta: bool = false) -> Dictionary:
	var d: int = int(val) if is_delta else int(floor(val))
	var m: int = absi(d)
	var cuc: int = m / 1000000
	var thuong: int = (m % 1000000) / 10000
	var trung: int = (m % 10000) / 100
	var ha: int = m % 100
	return {
		"d": d,
		"sign": -1 if d < 0 else (1 if d > 0 else 0),
		"abs": m,
		"cuc": cuc,
		"thuong": thuong,
		"trung": trung,
		"ha": ha,
	}


## Formats a Spirit Stone balance or signed delta according to Formula F5 (market.md F5, AC-MK-10a):
## [param format_mode]: "plain" (default) or "graded" (100x tiers).
## [param show_sign]: true for signed deltas (uses trunc toward zero and prepends "+" on positive values).
## [param compact_z1]: true for Z1 top bar (unsigned exact integer tenths <= 4-5 chars in graded mode; k/M in plain).
## [param locale_override]: optional "vi"/"en" override for deterministic tests; defaults to active locale.
## [param include_unit]: in Full Plain mode, appends localized unit ("linh thạch" / "Spirit Stones") when true.
static func decompose_lt(
	val: float,
	format_mode: String = "graded",
	show_sign: bool = false,
	compact_z1: bool = false,
	locale_override: String = "",
	include_unit: bool = false
) -> String:
	var prof: Dictionary = _stone_profile(locale_override)
	var parts: Dictionary = decompose_lt_parts(val, show_sign)
	var d: int = int(parts.d)
	var m: int = int(parts.abs)
	var sign_str: String = "-" if d < 0 else ("+" if (show_sign and d > 0) else "")
	var dec: String = str(prof.decimal)
	var thou: String = str(prof.thousands)
	if format_mode != "graded":
		if compact_z1:
			if m == 0:
				return "0"
			if m < 100000:
				return sign_str + _group_unsigned(m, thou)
			if m < 1000000:
				return sign_str + "%dk" % (m / 1000)
			var q10p: int = m / 100000
			return sign_str + "%d%s%dM" % [q10p / 10, dec, q10p % 10]
		var grouped: String = _group_unsigned(m, thou)
		if include_unit:
			return "%s%s %s" % [sign_str, grouped, str(prof.plain_unit)]
		return sign_str + grouped
	if compact_z1:
		var codes: Array = Array(prof.compact_codes)
		var um: int = maxi(0, d) if not show_sign else m
		var zsign: String = "-" if (d < 0 and show_sign) else ("+" if (show_sign and d > 0) else "")
		if um == 0:
			return zsign + "0" + str(codes[0])
		if um < 100:
			return zsign + "%d%s" % [um, str(codes[0])]
		if um < 1000:
			return zsign + _fmt_tenths(um, 10, str(codes[1]), dec)
		if um < 10000:
			return zsign + "%d%s" % [um / 100, str(codes[1])]
		if um < 100000:
			return zsign + _fmt_tenths(um, 1000, str(codes[2]), dec)
		if um < 1000000:
			return zsign + "%d%s" % [um / 10000, str(codes[2])]
		if um < 10000000:
			return zsign + _fmt_tenths(um, 100000, str(codes[3]), dec)
		if um < 1000000000:
			return zsign + "%d%s" % [um / 1000000, str(codes[3])]
		return zsign + "%dk%s" % [um / 1000000000, str(codes[3])]
	var units: Array = Array(prof.full_units)
	if m == 0:
		return "0 " + str(units[0])
	var segs: PackedStringArray = PackedStringArray()
	var cuc: int = int(parts.cuc)
	var thuong: int = int(parts.thuong)
	var trung: int = int(parts.trung)
	var ha: int = int(parts.ha)
	if cuc > 0:
		segs.append("%d %s" % [cuc, str(units[3])])
	if thuong > 0:
		segs.append("%d %s" % [thuong, str(units[2])])
	if trung > 0:
		segs.append("%d %s" % [trung, str(units[1])])
	if ha > 0:
		segs.append("%d %s" % [ha, str(units[0])])
	return sign_str + " ".join(segs)


## Convenience wrapper formatting a Spirit Stone amount for panel displays ("plain" grouped integer or "graded" 100x).
static func format_stones(val: float, format_mode: String = "plain", show_sign: bool = false, compact_z1: bool = false, locale_override: String = "", include_unit: bool = false) -> String:
	return decompose_lt(val, format_mode, show_sign, compact_z1, locale_override, include_unit)


## Full tooltip / AccessKit Spirit Stone readout showing BOTH exact grouped integer AND full 4-tier Graded decomposition.
static func format_stones_tooltip(val: float, locale_override: String = "") -> String:
	var plain_full: String = decompose_lt(val, "plain", false, false, locale_override, true)
	var graded_full: String = decompose_lt(val, "graded", false, false, locale_override, false)
	return "%s (%s)" % [plain_full, graded_full]


static func _fmt_plain_float(v: float, dec: String, thou: String) -> String:
	if is_nan(v):
		return "nan"
	if is_inf(v):
		return "inf" if v > 0.0 else "-inf"
	var nv: float = 0.0 if absf(v) < 1e-9 else v
	var neg: String = "-" if nv < 0.0 else ""
	var av: float = absf(nv)
	if absf(av - roundf(av)) <= 1e-6:
		return neg + _group_unsigned(int(roundf(av)), thou)
	var s: String = ("%.2f" % av).rstrip("0").rstrip(".")
	if s.contains("."):
		var pieces: PackedStringArray = s.split(".")
		return neg + _group_unsigned(int(pieces[0]), thou) + dec + pieces[1]
	return neg + _group_unsigned(int(s), thou)


## Formats structured `Breakdown.to_dict().steps` metadata for UI tooltips (ADR-0005, ADR-0013).
## Strictly avoids `Breakdown._fmt()`, `Breakdown.lines()`, and legacy `GameWindow.breakdown_tip()`.
static func format_breakdown_steps(
	bd: Dictionary,
	stone_mode: String = "plain",
	is_stones: bool = false,
	locale_override: String = ""
) -> Array[String]:
	var out: Array[String] = []
	if bd.is_empty():
		return out
	var prof: Dictionary = _stone_profile(locale_override)
	var dec: String = str(prof.decimal)
	var thou: String = str(prof.thousands)
	var fmt_amt := func(v: float) -> String:
		if is_stones and absf(v - roundf(v)) <= 1e-6:
			return decompose_lt(roundf(v), stone_mode, false, false, locale_override, false)
		return _fmt_plain_float(v, dec, thou)
	for raw_s in Array(bd.get("steps", [])):
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		var lbl: String = str(s.get("label", ""))
		var op: String = str(s.get("op", ""))
		var val: float = float(s.get("value", 0.0))
		var after: float = float(s.get("after", 0.0))
		match op:
			"=":
				out.append("%s: %s" % [lbl, fmt_amt.call(val)])
			"+":
				var sign_ch: String = "+" if val >= 0.0 else "−"
				out.append("%s: %s%s → %s" % [lbl, sign_ch, fmt_amt.call(absf(val)), fmt_amt.call(after)])
			"x":
				if s.has("pct"):
					var p: float = float(s.get("pct", 0.0))
					var psign: String = "+" if p >= 0.0 else ""
					out.append("%s (%s%.1f%%): ×%s → %s" % [lbl, psign, p, _fmt_plain_float(val, dec, thou), fmt_amt.call(after)])
				else:
					out.append("%s: ×%s → %s" % [lbl, _fmt_plain_float(val, dec, thou), fmt_amt.call(after)])
			"clamp":
				var clbl: String = lbl
				if clbl == "" or clbl == "clamp":
					var bk: String = str(s.get("bound_kind", "range"))
					if bk == "floor" and s.has("lo"):
						clbl = "Floor (>= %s)" % fmt_amt.call(float(s.get("lo", 0.0)))
					elif bk == "ceil" and s.has("hi"):
						clbl = "Cap (<= %s)" % fmt_amt.call(float(s.get("hi", 0.0)))
					elif s.has("lo") and s.has("hi"):
						clbl = "Clamped [%s..%s]" % [fmt_amt.call(float(s.get("lo", 0.0))), fmt_amt.call(float(s.get("hi", 0.0)))]
					else:
						clbl = "Clamped"
				out.append("%s → %s" % [clbl, fmt_amt.call(after)])
			_:
				out.append("%s → %s" % [lbl, fmt_amt.call(after)])
	return out
