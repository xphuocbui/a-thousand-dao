class_name HudReadouts
extends RefCounted
## Pure formatting for the HUD's always-on readouts (design/ux/hud.md, HUD Element Specifications 2, 3, 8, 9, 10):
## numbers in, display text out, so the screen holds no rules of its own and tests need no scene.
## Routes all locale-varying formatting and text lookups through [Loc] / [LocaleFormat] (ADR-0010).

## Active dependency-injected [Loc] bound by [MapScreen] while mounted (null when uninjected).
static var _active_loc: Loc = null


## Binds (or clears) the active [MapScreen] [Loc] instance for static UI format helpers.
static func set_active_loc(loc: Loc) -> void:
	_active_loc = loc
	GameQuery.register_l10n_provider(loc)


## Returns the currently bound [MapScreen] [Loc] instance, or [code]null[/code].
static func active_loc() -> Loc:
	return _active_loc


## Returns the active dependency-injected [Loc] instance (or [code]null[/code] when none is bound).
static func default_loc() -> Loc:
	return _active_loc


static func _resolve_loc(loc_override: Loc = null) -> Loc:
	return loc_override if loc_override != null else _active_loc


static func _fmt_for(loc_override: Loc = null) -> LocaleFormat:
	var l: Loc = _resolve_loc(loc_override)
	if l != null and l.fmt != null:
		return l.fmt
	return LocaleFormat.new()


static func _tr_key(l: Loc, key: String, params: Dictionary = {}) -> String:
	if l != null:
		return l.t(key, params)
	return key


## Translates a dynamic string [param raw] via [param loc_override] (or [method default_loc]):
## resolves semantic dot-keys directly, then checks [code]ui.dyn.<slug>[/code] for known table labels,
## falling back to [param raw] verbatim for runtime data strings (names, titles).
static func t_dyn(raw: String, loc_override: Loc = null) -> String:
	if raw.is_empty():
		return ""
	var l: Loc = loc_override if loc_override != null else default_loc()
	if l == null:
		return raw
	if l.has_key(raw):
		return l.t(raw)
	var slug: String = _dyn_slug(raw)
	if not slug.is_empty():
		var dk: String = "ui.dyn." + slug
		if l.has_key(dk):
			return l.t(dk)
	return raw


static func _dyn_slug(raw: String) -> String:
	var folded: String = TextNorm.fold(raw).strip_edges()
	var parts := PackedStringArray()
	var cur := ""
	for i in folded.length():
		var ch: int = folded.unicode_at(i)
		var is_alnum: bool = (ch >= 0x30 and ch <= 0x39) or (ch >= 0x61 and ch <= 0x7A)
		if is_alnum:
			cur += folded[i]
		elif cur != "":
			parts.append(cur)
			cur = ""
	if cur != "":
		parts.append(cur)
	if parts.is_empty():
		return ""
	var joined: String = "_".join(parts)
	return joined.substr(0, mini(joined.length(), 64))


## Element 9: cultivation progress to the next level as a 0..1 share ([param requirement] 0 or less gives 1).
static func cultivation_share(tu_vi: float, requirement: float) -> float:
	if requirement <= 0.0:
		return 1.0
	return clampf(tu_vi / requirement, 0.0, 1.0)


## Element 9's text: "62%".
static func cultivation_text(tu_vi: float, requirement: float) -> String:
	return "%d%%" % int(floor(cultivation_share(tu_vi, requirement) * 100.0))


## Element 10: "age 84 / 220" (whole years, rounded down).
static func lifespan_text(age: float, lifespan: float, loc_override: Loc = null) -> String:
	var l: Loc = _resolve_loc(loc_override)
	if l == null:
		return "age %s" % lifespan_numbers(age, lifespan)
	return l.t("hud.lifespan.age_ratio", {"ratio": lifespan_numbers(age, lifespan)})


## Element 10's numbers alone, "84 / 220": the tooltipable part of the readout (styled as a number).
static func lifespan_numbers(age: float, lifespan: float) -> String:
	return "%d / %d" % [int(floor(age)), int(floor(lifespan))]


## Element 10's warning: true when [param warn_share] (lifespan_warn_share) or less of the lifespan is left.
static func lifespan_warning(age: float, lifespan: float, warn_share: float) -> bool:
	if lifespan <= 0.0:
		return true
	return (lifespan - age) / lifespan <= warn_share


## Unified lifespan warning severity matching `Advisor.lifespan_severity()` (guidance-layer.md Rule 3, Formula F4):
## returns `"urgent"` (`<= 0.03` or `<= 5.0y`), `"warn"` (`<= 0.10`), or `"none"`.
static func lifespan_severity(age: float, lifespan: float, cfg: Dictionary = {}) -> String:
	return Advisor.lifespan_severity(age, lifespan, cfg)


## Formats a Foreseen trial-fight combat preview (`mode == "trial_fights"`) with `round(p_hat * 100)%`,
## `CI_95` half-width, Wilson continuity floor at `0` / `N` wins, and Alarm Array step-up metadata (F3, AC-GL-26).
static func format_foreseen_odds(fo: Dictionary, loc_override: Loc = null) -> Dictionary:
	var l: Loc = _resolve_loc(loc_override)
	var samples: int = maxi(1, int(fo.get("samples", fo.get("n_trials", 24))))
	var chance: float = clampf(float(fo.get("chance", fo.get("p_hat", 0.5))), 0.0, 1.0)
	var wins: int = int(fo.get("wins", roundi(chance * float(samples))))
	var ci_hw: float = clampf(
		float(fo.get("ci_half_width", fo.get("ci_95", 1.96 * sqrt(chance * (1.0 - chance) / float(samples))))), 0.0, 0.5
	)
	var ci_pct: int = int(fo.get("ci_pct", roundi(ci_hw * 100.0)))
	var w_floor: int = int(
		fo.get("wilson_floor_pct", roundi(float(fo.get("wilson_lo", 1.0 / float(samples + 1))) * 100.0))
	)
	var w_ceil: int = int(fo.get("wilson_ceil_pct", roundi(100.0 - 100.0 / float(samples + 1))))
	var pct_int: int = roundi(chance * 100.0)
	var main_pct: String = str(fo.get("display_pct", "%d%%" % pct_int))
	var band_detail: String = ""
	if wins <= 0:
		band_detail = (
			l.t("odds.foreseen.band_low", {"floor": w_floor, "wins": wins, "samples": samples})
			if l != null
			else ("<= %d%% (%d/%d)" % [w_floor, wins, samples])
		)
	elif wins >= samples:
		band_detail = (
			l.t("odds.foreseen.band_high", {"ceil": w_ceil, "wins": wins, "samples": samples})
			if l != null
			else (">= %d%% (%d/%d)" % [w_ceil, wins, samples])
		)
	else:
		band_detail = (
			l.t(
				"odds.foreseen.band_mid",
				{"pct": pct_int, "ci": ci_pct, "wins": wins, "samples": samples, "floor": w_floor}
			)
			if l != null
			else ("%d%% +/- %d%% (%d/%d, floor %d%%)" % [pct_int, ci_pct, wins, samples, w_floor])
		)
	var alarm_stepped: bool = bool(fo.get("alarm_stepped", false))
	var alarm_badge: String = _tr_key(l, "odds.alarm.foreseen") if alarm_stepped else ""
	var lines: Array = []
	var enemy_name: String = str(fo.get("enemy_name", ""))
	if enemy_name != "":
		lines.append(_tr_key(l, "odds.opponent", {"name": enemy_name}))
	lines.append(l.t("odds.trial_fights", {"detail": band_detail}) if l != null else band_detail)
	if alarm_stepped:
		lines.append(_tr_key(l, "odds.alarm.stepped_foreseen"))
	if bool(fo.get("enemy_talisman_caution", false)):
		lines.append(_tr_key(l, "odds.w6.caution_foreseen"))
	var preset_used: String = str(fo.get("preset_used", ""))
	if preset_used != "":
		lines.append(_tr_key(l, "odds.formation_preset", {"preset": preset_used}))
	return {
		"text": main_pct,
		"detail": band_detail,
		"pill_text": "◆ %s · %s" % [main_pct, _tr_key(l, "odds.foreseen.label")],
		"fact_text": band_detail,
		"alarm_stepped": alarm_stepped,
		"alarm_badge": alarm_badge,
		"has_w6_caution": bool(fo.get("enemy_talisman_caution", false)),
		"w6_badge": _tr_key(l, "odds.w6.badge") if bool(fo.get("enemy_talisman_caution", false)) else "",
		"tooltip_lines": lines,
	}


## Formats an Ambush/Blind qualitative combat band preview (`mode == "qualitative_band"`).
## Strictly emits ZERO `%` characters anywhere on Ambush/Blind cards (guidance-layer.md Rule 5, AC-GL-15, AC-GL-26, W6).
static func format_qualitative_band(fo: Dictionary, loc_override: Loc = null) -> Dictionary:
	var l: Loc = _resolve_loc(loc_override)
	var band_key: String = str(fo.get("band_key", fo.get("band", "even"))).strip_edges().to_lower()
	var glyphs := {
		"overwhelming": "✦",
		"favored": "▲",
		"even": "◆",
		"risky": "[!]",
		"deadly": "✗",
	}
	if not glyphs.has(band_key):
		band_key = "even"
	var glyph: String = str(glyphs[band_key])
	var sit_key: String = str(fo.get("situation", "ambush")).strip_edges().to_lower()
	var sit_a: int = int(fo.get("sit_a", 1))
	var sit_word: String = (
		_tr_key(l, "odds.situation.blind")
		if (sit_key == "blind" or sit_a == 2)
		else _tr_key(l, "odds.situation.ambush")
	)
	var alarm_stepped: bool = bool(fo.get("alarm_stepped", false))
	var alarm_badge: String = _tr_key(l, "odds.alarm.ambush") if alarm_stepped else ""
	var has_w6: bool = bool(fo.get("enemy_talisman_caution", false))
	var w6_badge: String = _tr_key(l, "odds.w6.badge") if has_w6 else ""
	var band_label: String = _tr_key(l, "odds.band." + band_key)
	var band_display: String = "%s %s" % [glyph, band_label]
	var lines: Array = []
	var enemy_name: String = str(fo.get("enemy_name", ""))
	if enemy_name != "":
		lines.append(_tr_key(l, "odds.opponent", {"name": enemy_name}))
	lines.append(_tr_key(l, "odds.danger_band", {"band": band_display}))
	lines.append(_tr_key(l, "odds.qualitative_note"))
	if alarm_stepped:
		lines.append(_tr_key(l, "odds.alarm.stepped_ambush"))
	if has_w6:
		lines.append(_tr_key(l, "odds.w6.caution_ambush"))
	return {
		"band_key": band_key,
		"pill_text": "%s · %s" % [band_display, sit_word],
		"band_display": band_display,
		"sit_word": sit_word,
		"alarm_stepped": alarm_stepped,
		"alarm_badge": alarm_badge,
		"has_w6_caution": has_w6,
		"w6_badge": w6_badge,
		"tooltip_lines": lines,
	}


## Formats a 5-tier Focus Risk Band (`none | low | medium | high | can_kill`) with non-colour-only glyph & tone.
static func format_risk_band(band: String, loc_override: Loc = null) -> Dictionary:
	const SPECS := {
		"can_kill": ["✗", "cinnabar"],
		"high": ["◆", "cinnabar"],
		"medium": ["▲", "gilt"],
		"low": ["◇", "ink"],
		"none": ["○", "jade"]
	}
	var key: String = band.strip_edges().to_lower()
	if not SPECS.has(key):
		key = "none"
	var sp: Array = SPECS[key]
	return {"key": key, "glyph": sp[0], "label": _tr_key(_resolve_loc(loc_override), "odds.risk." + key), "tone": sp[1]}


## The number separators of the active locale profile (data-driven from l10n_config.json, zero 2-branch checks).
static func separators(loc_override: Loc = null) -> Array:
	var p: Dictionary = _fmt_for(loc_override).current_profile()
	return [str(p.get("sep_thou", ",")), str(p.get("sep_dec", "."))]


## Element 2: linh thạch with thousands separators, "1,240" ("1.240" in Vietnamese).
static func stones_text(amount: float, loc_override: Loc = null) -> String:
	return _fmt_for(loc_override).format_int(int(floor(amount)))


## Resource boxes (elements 2, 8, 10, 33-35): the season's change as "▲ +30", "▼ −12", or "" for no change. Whole
## numbers unless [param decimals] is set; [param suffix] follows the number ("%" for the cultivation rate, " y" for
## lifespan). The sign is always printed, so the change never rests on colour or the mark alone.
static func change_text(delta: float, decimals: int = 0, suffix: String = "", loc_override: Loc = null) -> String:
	var fmt: LocaleFormat = _fmt_for(loc_override)
	var q: float = snappedf(delta, pow(10.0, -decimals)) if decimals > 0 else roundf(delta)
	if is_zero_approx(q):
		return ""
	var num: String = fmt.format_int(int(floor(absf(q)))) if decimals == 0 else fmt.format_decimal(absf(q), decimals)
	return ("▲ +" if q > 0.0 else "▼ −") + num + suffix


## The compact layout's change: the mark alone ("▲", "▼" or "").
static func change_mark(delta: float, decimals: int = 0, loc_override: Loc = null) -> String:
	var t: String = change_text(delta, decimals, "", loc_override)
	return t.left(1)


## Element 10's box number: whole years left via data-driven locale profile ("136 y" EN / "136 năm" VI).
static func years_left_text(age: float, lifespan: float, loc_override: Loc = null) -> String:
	return _fmt_for(loc_override).years_left_text(age, lifespan)


## Strips a trailing localized "left" suffix (e.g. "182y left" -> "182y") when a multi-character numeric delta
## (e.g. "▲ +80 y") sits beside it, keeping wide top-bar chips concise without clipping or locale branching.
static func compact_value_for_delta(number: String, change: String, loc_override: Loc = null) -> String:
	if number.is_empty() or change.strip_edges().length() <= 1:
		return number
	var l: Loc = _resolve_loc(loc_override)
	if l == null or not l.has_key("ui.abode.left"):
		return number
	var left_word: String = l.t("ui.abode.left").strip_edges()
	if left_word.is_empty():
		return number
	var suffix: String = " " + left_word
	if number.ends_with(suffix) and number.length() > suffix.length():
		return number.substr(0, number.length() - suffix.length()).strip_edges()
	return number


## A resource box's number via data-driven [code]short_tiers[/code] ("123k"/"1.2M" EN, "123N"/"1,2Tr" VI).
static func short_number(n: float, loc_override: Loc = null) -> String:
	return _fmt_for(loc_override).format_short_number(n)


static func _stone_profile(locale_override: String = "", loc_override: Loc = null) -> Dictionary:
	var p: Dictionary = _fmt_for(loc_override).current_profile(locale_override)
	return {
		"thousands": str(p.get("sep_thou", ",")),
		"decimal": str(p.get("sep_dec", ".")),
		"plain_unit": str(p.get("lt_plain_unit", "Spirit Stones")),
		"full_units": Array(p.get("lt_units_full", ["Lower", "Mid", "High", "Supreme"])),
		"compact_codes": Array(p.get("lt_units_z1", ["L", "M", "H", "S"])),
		"z1_k_suffix": str(p.get("lt_z1_k_suffix", "k")),
	}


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
	return LocaleFormat.decompose_lt_parts(val, is_delta)


## Formats a Spirit Stone balance or signed delta according to Formula F5 (market.md F5, AC-MK-10a).
static func decompose_lt(
	val: float,
	format_mode: String = "graded",
	show_sign: bool = false,
	compact_z1: bool = false,
	locale_override: String = "",
	include_unit: bool = false,
	loc_override: Loc = null
) -> String:
	var prof: Dictionary = _stone_profile(locale_override, loc_override)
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
			if locale_override == "":
				return sign_str + _fmt_for(loc_override).format_short_number(float(m))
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
		if codes.size() < 4:
			codes = ["L", "M", "H", "S"]
		var z1_k: String = str(prof.get("z1_k_suffix", "k"))
		if z1_k.is_empty():
			z1_k = "k"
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
		return zsign + "%d%s%s" % [um / 1000000000, z1_k, str(codes[3])]
	var units: Array = Array(prof.full_units)
	if units.size() < 4:
		units = ["Lower", "Mid", "High", "Supreme"]
	if m == 0:
		return "0 " + str(units[0])
	var segs := PackedStringArray()
	for pair in [[int(parts.cuc), 3], [int(parts.thuong), 2], [int(parts.trung), 1], [int(parts.ha), 0]]:
		if pair[0] > 0:
			segs.append("%d %s" % [pair[0], str(units[pair[1]])])
	return sign_str + " ".join(segs)


## Convenience wrapper formatting a Spirit Stone amount for panel displays ("plain" grouped integer or "graded" 100x).
static func format_stones(
	val: float,
	format_mode: String = "plain",
	show_sign: bool = false,
	compact_z1: bool = false,
	locale_override: String = "",
	include_unit: bool = false,
	loc_override: Loc = null
) -> String:
	return decompose_lt(val, format_mode, show_sign, compact_z1, locale_override, include_unit, loc_override)


## Full tooltip / AccessKit Spirit Stone readout showing BOTH exact grouped integer AND full 4-tier Graded decomposition.
static func format_stones_tooltip(val: float, locale_override: String = "", loc_override: Loc = null) -> String:
	var plain_full: String = decompose_lt(val, "plain", false, false, locale_override, true, loc_override)
	var graded_full: String = decompose_lt(val, "graded", false, false, locale_override, false, loc_override)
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
	locale_override: String = "",
	loc_override: Loc = null
) -> Array[String]:
	var out: Array[String] = []
	if bd.is_empty():
		return out
	var prof: Dictionary = _stone_profile(locale_override, loc_override)
	var dec: String = str(prof.decimal)
	var thou: String = str(prof.thousands)
	var l: Loc = _resolve_loc(loc_override)
	var fmt_amt := func(v: float) -> String:
		if is_stones and absf(v - roundf(v)) <= 1e-6:
			return decompose_lt(roundf(v), stone_mode, false, false, locale_override, false, loc_override)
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
					out.append(
						(
							"%s (%s%.1f%%): ×%s → %s"
							% [lbl, psign, p, _fmt_plain_float(val, dec, thou), fmt_amt.call(after)]
						)
					)
				else:
					out.append("%s: ×%s → %s" % [lbl, _fmt_plain_float(val, dec, thou), fmt_amt.call(after)])
			"clamp":
				var clbl: String = lbl
				if clbl == "" or clbl == "clamp":
					var bk: String = str(s.get("bound_kind", "range"))
					if bk == "floor" and s.has("lo"):
						clbl = (
							l.t("fmt.breakdown.floor", {"lo": fmt_amt.call(float(s.get("lo", 0.0)))})
							if l != null
							else ("Floor (>= %s)" % fmt_amt.call(float(s.get("lo", 0.0))))
						)
					elif bk == "ceil" and s.has("hi"):
						clbl = (
							l.t("fmt.breakdown.ceil", {"hi": fmt_amt.call(float(s.get("hi", 0.0)))})
							if l != null
							else ("Cap (<= %s)" % fmt_amt.call(float(s.get("hi", 0.0))))
						)
					elif s.has("lo") and s.has("hi"):
						clbl = (
							l.t(
								"fmt.breakdown.range",
								{
									"lo": fmt_amt.call(float(s.get("lo", 0.0))),
									"hi": fmt_amt.call(float(s.get("hi", 0.0)))
								}
							)
							if l != null
							else (
								"Clamped [%s..%s]"
								% [fmt_amt.call(float(s.get("lo", 0.0))), fmt_amt.call(float(s.get("hi", 0.0)))]
							)
						)
					else:
						clbl = l.t("fmt.breakdown.clamped") if l != null else "Clamped"
				out.append("%s → %s" % [clbl, fmt_amt.call(after)])
			_:
				out.append("%s → %s" % [lbl, fmt_amt.call(after)])
	return out
