class_name LocaleFormat
extends RefCounted
## Pure profile-driven locale formatting service owned by [Loc] (exposed as [member Loc.fmt]).
##
## Reads all locale-varying rules (separators, data-driven [code]short_tiers[/code], spirit-stone
## denomination units, ordinal mode, calendar formats, and parenthetical gloss flag) exclusively
## from [code]assets/data/l10n_config.json:locale_profiles[/code] — zero hardcoded 2-branch locale
## switches, zero [code]session.rng[/code] draws, and zero simulation mutation.
##
## Design: [code]design/gdd/localization.md[/code] Rules 1, 3, 11 & Formula F2;
## [code]docs/architecture/adr-0010-string-externalization.md[/code] Decision 3;
## [code]docs/architecture/adr-0013-stat-sheet-and-provider-interface.md[/code] Decision 5.

const _PSEUDO_LOCALE: String = "en_PSEUDO"

const _DEFAULT_PROFILE: Dictionary = {
	"native_name": "English",
	"sep_thou": ",",
	"sep_dec": ".",
	"short_tiers": [
		{"min": 1000000, "div": 1000000, "decimals": 1, "suffix": "M"},
		{"min": 100000, "div": 1000, "decimals": 0, "suffix": "k"},
	],
	"lt_units_full": ["Lower", "Mid", "High", "Supreme"],
	"lt_units_z1": ["L", "M", "H", "S"],
	"lt_plain_unit": "Spirit Stones",
	"ordinal_mode": "suffix_en",
	"seasons": ["Spring", "Summer", "Autumn", "Winter"],
	"date_format": "Year {year}, {season}",
	"date_compact_format": "{year}, {season}",
	"years_left_format": "{years} y",
	"address_mode": "vocative_en",
	"nplurals": 2,
	"has_parenthetical_gloss": true,
}

# Default 5-band grade names keyed by canonical locale code when no .po/overlay override exists.
const _GRADE_BAND_IDS: Array[String] = ["ha", "trung", "thuong", "cuc_pham", "thien"]
const _GRADE_BAND_DEFAULTS: Array[Dictionary] = [
	{"id": "ha", "name": "Hạ", "max": 30},
	{"id": "trung", "name": "Trung", "max": 60},
	{"id": "thuong", "name": "Thượng", "max": 85},
	{"id": "cuc_pham", "name": "Cực phẩm", "max": 99},
	{"id": "thien", "name": "Thiên", "max": 100},
]
const _GRADE_NAMES_BY_LOCALE: Dictionary = {
	"vi": ["Hạ", "Trung", "Thượng", "Cực phẩm", "Thiên"],
	"en": ["Lower", "Mid", "High", "Supreme", "Heavenly"],
	"zh_cn": ["下品", "中品", "上品", "极品", "天品"],
	"zh_tw": ["下品", "中品", "上品", "極品", "天品"],
}

# Fallback element/variant labels keyed by id -> locale_lower when GameData/glossary is unbound.
const _FALLBACK_ELEMENTS: Dictionary = {
	"kim": {"vi": "Kim", "en": "Metal", "zh_cn": "金", "zh_tw": "金"},
	"moc": {"vi": "Mộc", "en": "Wood", "zh_cn": "木", "zh_tw": "木"},
	"thuy": {"vi": "Thủy", "en": "Water", "zh_cn": "水", "zh_tw": "水"},
	"hoa": {"vi": "Hỏa", "en": "Fire", "zh_cn": "火", "zh_tw": "火"},
	"tho": {"vi": "Thổ", "en": "Earth", "zh_cn": "土", "zh_tw": "土"},
	"bang": {"vi": "Băng", "en": "Ice", "zh_cn": "冰", "zh_tw": "冰"},
	"loi": {"vi": "Lôi", "en": "Thunder", "zh_cn": "雷", "zh_tw": "雷"},
	"phong": {"vi": "Phong", "en": "Wind", "zh_cn": "风", "zh_tw": "風"},
	"huyet": {"vi": "Huyết", "en": "Blood", "zh_cn": "血", "zh_tw": "血"},
	"quang": {"vi": "Quang", "en": "Light", "zh_cn": "光", "zh_tw": "光"},
	"am": {"vi": "Ám", "en": "Darkness", "zh_cn": "暗", "zh_tw": "暗"},
	"hu_khong": {"vi": "Hư Không", "en": "Void", "zh_cn": "虚空", "zh_tw": "虛空"},
	"hon_don": {"vi": "Hỗn Độn", "en": "Primordial Chaos", "zh_cn": "混沌", "zh_tw": "混沌"},
}

var _profiles: Dictionary = {}
var _active_locale: String = "en"
var _fallback_locale: String = "en"
var _loc_ref: WeakRef = null
var _gd: GameData = null
var _glossary_by_id: Dictionary = {}


## Creates a [LocaleFormat] bound to [param l10n_cfg] (read-only safe), optional [param loc_owner]
## (held via [WeakRef] to avoid reference cycles), and optional [param gd] for data-driven
## stat/grade/element lookups.
func _init(l10n_cfg: Dictionary = {}, loc_owner: Object = null, gd: GameData = null) -> void:
	var raw_profiles: Variant = l10n_cfg.get("locale_profiles", {})
	if raw_profiles is Dictionary:
		_profiles = raw_profiles as Dictionary
	var fb: String = str(l10n_cfg.get("default_fallback_locale", "en")).strip_edges()
	_fallback_locale = fb if not fb.is_empty() else "en"
	_active_locale = _fallback_locale
	if loc_owner != null:
		_loc_ref = weakref(loc_owner)
	if gd != null:
		bind_game_data(gd)


## Binds (or rebinds) a [GameData] instance for stat, grade, element, and glossary lookups.
func bind_game_data(gd: GameData) -> void:
	_gd = gd
	_glossary_by_id = {}
	if _gd == null:
		return
	var glossary: Dictionary = _gd.file("glossary")
	var terms: Variant = glossary.get("terms", [])
	if terms is Array:
		for raw_t in terms as Array:
			if raw_t is Dictionary and (raw_t as Dictionary).has("id"):
				var tid: String = str((raw_t as Dictionary)["id"])
				if not tid.is_empty():
					_glossary_by_id[tid] = raw_t as Dictionary


## Updates the active locale code used for profile resolution (called automatically by [Loc]).
func set_locale(locale: String) -> void:
	if not locale.is_empty():
		_active_locale = locale


## Returns the currently active locale code.
func active_locale() -> String:
	return _active_locale


## Returns the active [code]locale_profiles[/code] dictionary for the effective locale.
func current_profile(locale_override: String = "") -> Dictionary:
	return _profile(locale_override)


# --- Numbers ------------------------------------------------------------------

## Formats an integer with the active locale's thousands separator ([code]sep_thou[/code]).
func format_int(n: int) -> String:
	var p: Dictionary = _profile()
	var sep_thou: String = str(p.get("sep_thou", ","))
	var raw: String = str(n)
	var neg: bool = raw.begins_with("-")
	var digits: String = raw.substr(1) if neg else raw
	return ("-" if neg else "") + _group_digits(digits, sep_thou)


## Formats a floating-point number with [param decimals] fractional places using the active
## locale's [code]sep_thou[/code] and [code]sep_dec[/code]. Guards NaN, INF, and negative zero.
func format_decimal(x: float, decimals: int = 1) -> String:
	if is_nan(x):
		return "nan"
	if is_inf(x):
		return "inf" if x > 0.0 else "-inf"
	var p: Dictionary = _profile()
	var sep_thou: String = str(p.get("sep_thou", ","))
	var sep_dec: String = str(p.get("sep_dec", "."))
	var d: int = maxi(0, decimals)
	var fmt_spec: String = "%%.%df" % d
	var abs_str: String = fmt_spec % absf(x)
	var is_zero_text: bool = _is_all_zeros(abs_str)
	var sign_str: String = "-" if (x < 0.0 and not is_zero_text) else ""
	if d == 0:
		return sign_str + _group_digits(abs_str, sep_thou)
	var dot_idx: int = abs_str.find(".")
	if dot_idx < 0:
		return sign_str + _group_digits(abs_str, sep_thou)
	var int_part: String = abs_str.substr(0, dot_idx)
	var frac_part: String = abs_str.substr(dot_idx + 1)
	return sign_str + _group_digits(int_part, sep_thou) + sep_dec + frac_part


## Formats [param x] as a percentage string (e.g. [code]"12.5%"[/code] / [code]"+12,5%"[/code]).
func format_pct(x: float, decimals: int = 0, signed: bool = false) -> String:
	if is_nan(x):
		return "nan%"
	if is_inf(x):
		return ("+inf%" if signed else "inf%") if x > 0.0 else "-inf%"
	var body: String = format_decimal(x, decimals)
	if signed and not body.begins_with("-"):
		body = "+" + body
	return body + "%"


## Formats [param x] with an explicit leading [code]"+"[/code] or [code]"-"[/code] sign.
func format_signed(x: float, decimals: int = 0) -> String:
	if is_nan(x):
		return "nan"
	if is_inf(x):
		return "+inf" if x > 0.0 else "-inf"
	var body: String = format_decimal(x, decimals)
	if not body.begins_with("-"):
		body = "+" + body
	return body


## Data-driven compact number formatter reading [code]locale_profiles[L].short_tiers[/code]
## (EN [code]k[/code]/[code]M[/code], VI [code]N[/code]/[code]Tr[/code], ZH [code]万[/code]/[code]亿[/code]
## at [code]div = 10^4 / 10^8[/code]). Truncates consistently toward zero for positive and negative values.
func format_short_number(x: float) -> String:
	if is_nan(x):
		return "nan"
	if is_inf(x):
		return "inf" if x > 0.0 else "-inf"
	var p: Dictionary = _profile()
	var ax: float = absf(x)
	var sign_str: String = "-" if x < 0.0 else ""
	var tiers: Variant = p.get("short_tiers", [])
	if tiers is Array:
		for raw_t in tiers as Array:
			if not (raw_t is Dictionary):
				continue
			var tier: Dictionary = raw_t as Dictionary
			var t_min: float = float(tier.get("min", INF))
			if ax >= t_min:
				var t_div: float = maxf(1.0, float(tier.get("div", 1.0)))
				var t_dec: int = maxi(0, int(tier.get("decimals", 0)))
				var t_suf: String = str(tier.get("suffix", ""))
				var scale: float = pow(10.0, float(t_dec))
				var v: float = floor(ax * scale / t_div) / scale
				var num_str: String = format_int(int(v)) if t_dec == 0 else format_decimal(v, t_dec)
				return sign_str + num_str + t_suf
	var trunc_i: int = int(floor(ax))
	if trunc_i == 0:
		return "0"
	return sign_str + format_int(trunc_i)


# --- Spirit Stone Denomination (Market #20 Formula F5) -----------------------

## Lossless 100x spirit-stone decomposition (1 Cực = 100 Thượng = 10,000 Trung = 1,000,000 Hạ).
## Balances floor ([code]is_delta == false[/code]); signed deltas truncate toward zero
## ([code]is_delta == true[/code]). Presentation only — never mutates stored balances.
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


## Formats a spirit-stone balance or signed delta per Market #20 Formula F5 & Localization F2.
## [param mode]: [code]"plain"[/code] (Full Plain with unit), [code]"plain_z1"[/code] (Z1 short),
## [code]"graded"[/code] (Full 4-tier Graded), or [code]"graded_z1"[/code] (exact integer-tenths
## Z1 Compact Graded, <= 42 px VI / <= 36 px EN). Never mutates caller balances or returns [code]""[/code].
func decompose_lt(val: float, mode: String = "graded", is_delta: bool = false) -> String:
	var p: Dictionary = _profile()
	var parts: Dictionary = decompose_lt_parts(val, is_delta)
	var d: int = int(parts["d"])
	var m: int = int(parts["abs"])
	var sign_str: String = "-" if d < 0 else ("+" if (is_delta and d > 0) else "")
	var dec: String = str(p.get("sep_dec", "."))

	match mode:
		"plain_z1":
			if m == 0:
				return "0"
			var short_body: String = format_short_number(float(m))
			return sign_str + short_body
		"plain", "plain_full":
			var plain_unit: String = str(p.get("lt_plain_unit", "Spirit Stones"))
			return "%s%s %s" % [sign_str, format_int(m), plain_unit]
		"graded_z1":
			var default_codes := ["L", "M", "H", "S"]
			var codes: Array = Array(p.get("lt_units_z1", default_codes))
			if codes.size() < 4:
				codes = default_codes
			var z1_k: String = str(p.get("lt_z1_k_suffix", "k"))
			if z1_k.is_empty():
				z1_k = "k"
			var um: int = m if is_delta else maxi(0, d)
			var zsign: String = sign_str if is_delta else ""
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
		_:
			# "graded" / "graded_full"
			var default_units := ["Lower", "Mid", "High", "Supreme"]
			var units: Array = Array(p.get("lt_units_full", default_units))
			if units.size() < 4:
				units = default_units
			if m == 0:
				return "0 " + str(units[0])
			var segs := PackedStringArray()
			var cuc: int = int(parts["cuc"])
			var thuong: int = int(parts["thuong"])
			var trung: int = int(parts["trung"])
			var ha: int = int(parts["ha"])
			if cuc > 0:
				segs.append("%s %s" % [format_int(cuc), str(units[3])])
			if thuong > 0:
				segs.append("%d %s" % [thuong, str(units[2])])
			if trung > 0:
				segs.append("%d %s" % [trung, str(units[1])])
			if ha > 0:
				segs.append("%d %s" % [ha, str(units[0])])
			return sign_str + " ".join(segs)


# --- Ordinals & Calendar ------------------------------------------------------

## Formats a rank ordinal using [code]locale_profiles[L].ordinal_mode[/code] with grouped thousands.
## Returns [code]"—"[/code] (U+2014) for any [param n] <= 0 across all locales.
func format_ordinal(n: int) -> String:
	if n <= 0:
		return "—"
	var p: Dictionary = _profile()
	var mode: String = str(p.get("ordinal_mode", "suffix_en"))
	var grouped: String = format_int(n)
	match mode:
		"prefix_vi":
			return "Hạng %s" % grouped
		"circumfix_zh":
			return "第%s名" % grouped
		_:
			var mod100: int = n % 100
			var suf: String = "th"
			if mod100 < 11 or mod100 > 13:
				match n % 10:
					1:
						suf = "st"
					2:
						suf = "nd"
					3:
						suf = "rd"
			return grouped + suf


## Returns the localized season name for [param season_idx] normalized via [code]posmod(idx, 4)[/code].
func season_name(season_idx: int) -> String:
	var p: Dictionary = _profile()
	var seasons: Array = Array(p.get("seasons", ["Spring", "Summer", "Autumn", "Winter"]))
	if seasons.is_empty():
		return ""
	return str(seasons[posmod(season_idx, seasons.size())])


## Formats a Thiên Nguyên calendar date using [code]date_format[/code] / [code]date_compact_format[/code].
func format_date(year: int, season_idx: int, compact: bool = false) -> String:
	var p: Dictionary = _profile()
	var key: String = "date_compact_format" if compact else "date_format"
	var fallback_tpl: String = "{year}, {season}" if compact else "Year {year}, {season}"
	var tpl: String = str(p.get(key, fallback_tpl))
	return _replace_tokens_once(tpl, {
		"year": str(year),
		"season": season_name(season_idx),
	})


## Formats remaining whole years of lifespan using [code]locale_profiles[L].years_left_format[/code]
## (e.g. [code]"136 năm"[/code] in VI, [code]"136 y"[/code] in EN, [code]"136年"[/code] in ZH).
func years_left_text(age: float, lifespan: float) -> String:
	var left: int = maxi(0, int(floor(lifespan - age)))
	var p: Dictionary = _profile()
	var tpl: String = str(p.get("years_left_format", "{years} y"))
	return _replace_tokens_once(tpl, {"years": format_int(left)})


## Formats whole-year age vs lifespan (e.g. [code]"84 / 220"[/code], or via catalog [code]cal.lifespan[/code]).
func lifespan_text(age: float, lifespan: float) -> String:
	var a_str: String = format_int(int(floor(age)))
	var l_str: String = format_int(int(floor(lifespan)))
	var loc: Object = _get_loc()
	if loc != null and loc.call("has_key", "cal.lifespan"):
		return str(loc.call("t", "cal.lifespan", {"age": a_str, "lifespan": l_str}))
	return "%s / %s" % [a_str, l_str]


# --- Breakdown Formatting (ADR-0013 OQ-2) ------------------------------------

## Formats one structured [code]Breakdown.to_dict().steps[/code] entry using locale-aware numbers
## without calling [code]Breakdown._fmt()[/code]. Preserves [code]lo[/code], [code]hi[/code],
## [code]bound_kind[/code], [code]clamped_side[/code], [code]pct[/code], and custom [code]label[/code].
func format_breakdown_step(step: Dictionary) -> Dictionary:
	var op: String = str(step.get("op", ""))
	var step_kind: String = str(step.get("step_kind", ""))
	var raw_lbl: String = str(step.get("label", ""))
	var val: float = float(step.get("value", 0.0))
	var after: float = float(step.get("after", 0.0))
	var after_text: String = _format_compact_float(after)
	var value_text: String = ""
	var pct_text: String = ""
	var bound_kind: String = str(step.get("bound_kind", ""))
	var clamped_side: String = str(step.get("clamped_side", ""))
	var resolved_label: String = _resolve_breakdown_step_label(raw_lbl)
	var line_text: String = ""

	if step_kind == "sealing_exhaustion":
		var pen_pct: float = float(step.get("pct", val))
		var seasons_left: int = int(step.get("seasons_left", 0))
		pct_text = format_pct(pen_pct, 0, false)
		value_text = pct_text
		var loc: Object = _get_loc()
		if loc != null and loc.call("has_key", "ui.talisman.sealing_exhaustion_step"):
			line_text = str(loc.call("t", "ui.talisman.sealing_exhaustion_step", {
				"pct": pct_text,
				"seasons": format_int(seasons_left),
			}))
		else:
			resolved_label = str(loc.call("t", "ui.talisman.sealing_exhaustion")) if (loc != null and loc.call("has_key", "ui.talisman.sealing_exhaustion")) else raw_lbl
			line_text = "%s (%s, %d)" % [resolved_label, pct_text, seasons_left]
	else:
		match op:
			"=", "base":
				value_text = _format_compact_float(val)
				line_text = "%s: %s" % [resolved_label, value_text]
			"+", "add":
				var sign_ch: String = "+" if val >= 0.0 else "-"
				value_text = sign_ch + _format_compact_float(absf(val))
				line_text = "%s: %s → %s" % [resolved_label, value_text, after_text]
			"x", "mul":
				value_text = "×" + _format_compact_float(val)
				if step.has("pct"):
					var pct_val: float = float(step.get("pct", 0.0))
					var pct_dec: int = 2 if (absf(pct_val) > 0.0 and absf(pct_val) < 0.05) else 1
					pct_text = format_pct(pct_val, pct_dec, true)
					line_text = "%s (%s): %s → %s" % [resolved_label, pct_text, value_text, after_text]
				else:
					line_text = "%s: %s → %s" % [resolved_label, value_text, after_text]
			"add_pct":
				var p_dec: int = 2 if (absf(val) > 0.0 and absf(val) < 0.05) else 1
				pct_text = format_pct(val, p_dec, true)
				value_text = pct_text
				if step.has("after"):
					line_text = "%s (%s) → %s" % [resolved_label, pct_text, after_text]
				else:
					line_text = "%s: %s" % [resolved_label, pct_text]
			"clamp":
				if bound_kind.is_empty():
					bound_kind = "range"
				if resolved_label.is_empty() or resolved_label == "clamp":
					resolved_label = _format_clamp_label(step, bound_kind)
				value_text = after_text
				line_text = "%s → %s" % [resolved_label, after_text]
			_:
				value_text = _format_compact_float(val)
				line_text = "%s → %s" % [resolved_label, after_text]

	var out: Dictionary = {
		"op": op,
		"label": resolved_label,
		"value_text": value_text,
		"after_text": after_text,
		"pct_text": pct_text,
		"bound_kind": bound_kind,
		"clamped_side": clamped_side,
		"text": line_text,
	}
	if step.has("lo"):
		out["lo_text"] = _format_compact_float(float(step["lo"]))
	if step.has("hi"):
		out["hi_text"] = _format_compact_float(float(step["hi"]))
	return out


## Formats every step of a serialized [code]Breakdown.to_dict()[/code] payload.
func format_breakdown_steps(bd: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var steps_v: Variant = bd.get("steps", [])
	if steps_v is Array:
		for raw_s in steps_v as Array:
			if raw_s is Dictionary:
				out.append(format_breakdown_step(raw_s as Dictionary))
	return out


## Formats one structured [code]Breakdown.to_dict().steps[/code] entry whose base/after values are
## 0..1 probabilities (displayed as percentages and percentage points [code]pp[/code] via locale separators).
func format_pct_breakdown_step(step: Dictionary) -> Dictionary:
	var op: String = str(step.get("op", ""))
	var raw_lbl: String = str(step.get("label", ""))
	var val: float = float(step.get("value", 0.0))
	var after: float = float(step.get("after", 0.0))
	var after_text: String = format_pct(after * 100.0, 1, false)
	var value_text: String = ""
	var pct_text: String = ""
	var bound_kind: String = str(step.get("bound_kind", ""))
	var clamped_side: String = str(step.get("clamped_side", ""))
	var resolved_label: String = _resolve_breakdown_step_label(raw_lbl)
	var line_text: String = ""
	var loc: Object = _get_loc()

	match op:
		"=", "base":
			value_text = format_pct(val * 100.0, 1, false)
			line_text = "%s: %s" % [resolved_label, value_text]
		"+", "add":
			var pp: float = val * 100.0
			var sign_ch: String = "+" if pp >= 0.0 else "−"
			value_text = "%s%s pp" % [sign_ch, format_decimal(absf(pp), 1)]
			line_text = "%s: %s → %s" % [resolved_label, value_text, after_text]
		"x", "mul":
			value_text = "×" + format_decimal(val, 2)
			if step.has("pct"):
				var pct_val: float = float(step.get("pct", 0.0))
				pct_text = format_pct(pct_val, 1, true)
				line_text = "%s (%s): %s → %s" % [resolved_label, pct_text, value_text, after_text]
			else:
				line_text = "%s: %s → %s" % [resolved_label, value_text, after_text]
		"clamp":
			if bound_kind.is_empty():
				bound_kind = "range"
			if resolved_label.is_empty() or resolved_label == "clamp":
				if step.has("lo") and step.has("hi"):
					var lo_s: String = format_decimal(float(step["lo"]) * 100.0, 1)
					var hi_s: String = format_decimal(float(step["hi"]) * 100.0, 1)
					if loc != null and loc.call("has_key", "ui.char.breakthrough.clamped_range"):
						resolved_label = str(loc.call("t", "ui.char.breakthrough.clamped_range", {"lo": lo_s, "hi": hi_s}))
					else:
						resolved_label = "Clamped [%s..%s%%]" % [lo_s, hi_s]
				else:
					if loc != null and loc.call("has_key", "ui.char.breakthrough.clamped"):
						resolved_label = str(loc.call("t", "ui.char.breakthrough.clamped"))
					else:
						resolved_label = "Clamped"
			value_text = after_text
			line_text = "%s → %s" % [resolved_label, after_text]
		_:
			value_text = after_text
			line_text = "%s → %s" % [resolved_label, after_text]

	var out: Dictionary = {
		"op": op,
		"label": resolved_label,
		"value_text": value_text,
		"after_text": after_text,
		"pct_text": pct_text,
		"bound_kind": bound_kind,
		"clamped_side": clamped_side,
		"text": line_text,
	}
	if step.has("lo"):
		out["lo_text"] = format_decimal(float(step["lo"]) * 100.0, 1)
	if step.has("hi"):
		out["hi_text"] = format_decimal(float(step["hi"]) * 100.0, 1)
	return out


## Formats every step of a probability [code]Breakdown.to_dict()[/code] payload as percentages / pp.
func format_pct_breakdown_steps(bd: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var steps_v: Variant = bd.get("steps", [])
	if steps_v is Array:
		for raw_s in steps_v as Array:
			if raw_s is Dictionary:
				out.append(format_pct_breakdown_step(raw_s as Dictionary))
	return out


# --- Relocated GameData Display Helpers (ADR-0010 / ADR-0012 #1 OQ #4) -------

## Returns the localized display name of a modifier/talent stat key.
func stat_name(stat_id: String) -> String:
	if stat_id.is_empty():
		return ""
	var loc: Object = _get_loc()
	var t_key: String = "stat.%s.name" % stat_id
	if loc != null and loc.call("has_key", t_key):
		return str(loc.call("t", t_key))
	var eff_lower: String = _effective_locale().to_lower()
	if _glossary_by_id.has(stat_id):
		var term: Dictionary = _glossary_by_id[stat_id] as Dictionary
		var g_val: String = str(term.get(eff_lower, ""))
		if not g_val.is_empty():
			return _maybe_pseudo(g_val)
	if loc != null:
		var stat_doc: Variant = loc.call("load_overlay_document", "character_stat_labels")
		if stat_doc is Dictionary and Dictionary((stat_doc as Dictionary).get("records", {})).has(stat_id):
			var ov_name: String = str(loc.call("resolve_data", "character_stat_labels", stat_id, "name", {}, "en"))
			if not ov_name.is_empty() and not ov_name.begins_with("[MISSING:"):
				return ov_name
	if _gd != null:
		for raw_def in _gd.thien_phu_defs():
			if raw_def is Dictionary and str((raw_def as Dictionary).get("id", "")) == stat_id:
				var dname: Variant = (raw_def as Dictionary).get("name")
				if dname != null and not str(dname).is_empty():
					return _maybe_pseudo(str(dname))
		var labels: Variant = _gd.file("character_stat_labels").get("labels", {})
		if labels is Dictionary and (labels as Dictionary).has(stat_id):
			var rec: Variant = (labels as Dictionary)[stat_id]
			if rec is Dictionary:
				var lname: Variant = (rec as Dictionary).get("name")
				if lname != null and not str(lname).is_empty():
					return _maybe_pseudo(str(lname))
	return stat_id


## Formats a modifier stat value using locale-aware numbers and unit formatting.
## Retires [GameData]'s hardcoded [code]"%s years %s"[/code] in favor of [code]years_left_format[/code]
## (or Tier-1 catalog [code]fmt.mod.years[/code]).
func format_mod(stat_id: String, value: float) -> String:
	var nm: String = stat_name(stat_id)
	var unit: String = "flat"
	if _gd != null:
		var labels: Variant = _gd.file("character_stat_labels").get("labels", {})
		if labels is Dictionary and (labels as Dictionary).has(stat_id):
			var rec: Variant = (labels as Dictionary)[stat_id]
			if rec is Dictionary and (rec as Dictionary).get("unit") != null:
				unit = str((rec as Dictionary)["unit"])
	var dec: int = _mod_decimals(value)
	match unit:
		"flag":
			return nm
		"pct":
			return "%s %s" % [format_pct(value, dec, true), nm]
		"years":
			var sv: String = format_signed(value, dec)
			var loc: Object = _get_loc()
			if loc != null and loc.call("has_key", "fmt.mod.years"):
				return str(loc.call("t", "fmt.mod.years", {"value": sv, "stat": nm}))
			var p: Dictionary = _profile()
			var y_tpl: String = str(p.get("years_left_format", "{years} y"))
			var y_str: String = _replace_tokens_once(y_tpl, {"years": sv})
			return "%s %s" % [y_str, nm]
	return "%s %s" % [format_signed(value, dec), nm]


## Returns the localized grade band name for a 1–100 talent/attribute value ([code]""[/code] on NaN).
func grade_name(value: float) -> String:
	if is_nan(value):
		return ""
	var bands: Array = _GRADE_BAND_DEFAULTS
	if _gd != null:
		var raw_bands: Variant = _gd.attributes().get("grade_bands", [])
		if raw_bands is Array and not (raw_bands as Array).is_empty():
			bands = raw_bands as Array
	var band_idx: int = -1
	var matched_band: Dictionary = {}
	for i in bands.size():
		if not (bands[i] is Dictionary):
			continue
		var bd: Dictionary = bands[i] as Dictionary
		var max_v: Variant = bd.get("max")
		if max_v != null and typeof(max_v) in [TYPE_INT, TYPE_FLOAT] and value <= float(max_v):
			band_idx = i
			matched_band = bd
			break
	if band_idx < 0 and not bands.is_empty() and bands[-1] is Dictionary:
		band_idx = bands.size() - 1
		matched_band = bands[-1] as Dictionary
	if band_idx < 0:
		return ""

	var band_id: String = str(matched_band.get("id", ""))
	if band_id.is_empty() and band_idx < _GRADE_BAND_IDS.size():
		band_id = _GRADE_BAND_IDS[band_idx]

	var loc: Object = _get_loc()
	if loc != null and not band_id.is_empty() and loc.call("has_key", "grade.%s" % band_id):
		return str(loc.call("t", "grade.%s" % band_id))

	var eff_lower: String = _effective_locale().to_lower()
	if _GRADE_NAMES_BY_LOCALE.has(eff_lower):
		var names: Array = _GRADE_NAMES_BY_LOCALE[eff_lower] as Array
		if band_idx < names.size():
			return _maybe_pseudo(str(names[band_idx]))
	var raw_name: Variant = matched_band.get("name")
	return _maybe_pseudo(str(raw_name)) if raw_name != null else ""


## Returns the localized display name of a base element or variant root id.
func element_name(element_id: String) -> String:
	var raw: String = _element_name_raw(element_id)
	if raw.is_empty() or raw == element_id:
		return raw
	return _maybe_pseudo(raw)


func _element_name_raw(element_id: String) -> String:
	if element_id.is_empty():
		return ""
	var loc: Object = _get_loc()
	var t_key: String = "element.%s" % element_id
	if loc != null and loc.call("has_key", t_key):
		return str(loc.call("t", t_key))
	var eff_lower: String = _effective_locale().to_lower()
	if _glossary_by_id.has(element_id):
		var term: Dictionary = _glossary_by_id[element_id] as Dictionary
		var g_val: String = str(term.get(eff_lower, ""))
		if not g_val.is_empty():
			return g_val
	if _gd != null:
		var rec: Dictionary = _gd.element(element_id)
		if rec.is_empty():
			rec = _gd.variant(element_id)
		if not rec.is_empty():
			var field_loc: String = "name_%s" % eff_lower
			if rec.has(field_loc) and rec[field_loc] != null and not str(rec[field_loc]).is_empty():
				return str(rec[field_loc])
			if bool(_profile().get("has_parenthetical_gloss", false)) and rec.get("name_en") != null:
				return str(rec["name_en"])
			if rec.get("name") != null and not str(rec["name"]).is_empty():
				return str(rec["name"])
	if _FALLBACK_ELEMENTS.has(element_id):
		var fb_map: Dictionary = _FALLBACK_ELEMENTS[element_id] as Dictionary
		var fb_val: String = str(fb_map.get(eff_lower, fb_map.get(_fallback_locale.to_lower(), "")))
		if not fb_val.is_empty():
			return fb_val
	return element_id


## Context-tiered element/variant display (retiring [GameData.element_label]'s [code]"[Hỏa]"[/code]
## square brackets). Returns clean English ([code]"Fire"[/code]) in [code]"tight_hud"[/code],
## parenthetical [code]"Fire (Hỏa)"[/code] in [code]"rich_header"[/code] when the locale profile
## enables [code]has_parenthetical_gloss[/code], and pure Hán-Việt ([code]"Hỏa"[/code]) / CJK
## ([code]"火"[/code]) in locales where [code]has_parenthetical_gloss == false[/code].
func element_display(element_id: String, context: String = "tight_hud") -> String:
	var base_name: String = _element_name_raw(element_id)
	if base_name == element_id:
		return element_id
	var p: Dictionary = _profile()
	var is_rich: bool = context == "rich_header" or context == "rich" or context == "tooltip_header"
	if is_rich and bool(p.get("has_parenthetical_gloss", false)):
		if _glossary_by_id.has(element_id):
			var rich_fmt: String = str((_glossary_by_id[element_id] as Dictionary).get("en_rich_format", ""))
			if not rich_fmt.is_empty():
				return _maybe_pseudo(rich_fmt)
		var hv: String = _element_han_viet(element_id)
		if not hv.is_empty() and hv != base_name:
			return _maybe_pseudo("%s (%s)" % [base_name, hv])
	return _maybe_pseudo(base_name)


# --- Internal Helpers ---------------------------------------------------------

func _effective_locale(locale_override: String = "") -> String:
	var code: String = locale_override if not locale_override.is_empty() else _active_locale
	if code == _PSEUDO_LOCALE:
		return _fallback_locale
	return code


func _profile(locale_override: String = "") -> Dictionary:
	var code: String = _effective_locale(locale_override)
	if _profiles.has(code) and _profiles[code] is Dictionary:
		return _profiles[code] as Dictionary
	if _profiles.has(_fallback_locale) and _profiles[_fallback_locale] is Dictionary:
		return _profiles[_fallback_locale] as Dictionary
	return _DEFAULT_PROFILE


func _get_loc() -> Object:
	if _loc_ref == null:
		return null
	return _loc_ref.get_ref()


func _maybe_pseudo(s: String) -> String:
	if _active_locale == _PSEUDO_LOCALE and not s.is_empty() and not s.begins_with("««"):
		var loc: Object = _get_loc()
		if loc != null:
			return str(loc.call("pseudo_transform", s))
	return s


func _resolve_breakdown_step_label(raw_lbl: String) -> String:
	if raw_lbl.is_empty() or raw_lbl.contains(" "):
		return raw_lbl
	var loc: Object = _get_loc()
	if loc != null:
		var t_key: String = "stat.%s.name" % raw_lbl
		if loc.call("has_key", t_key):
			return str(loc.call("t", t_key))
		if raw_lbl == raw_lbl.to_lower():
			var stat_doc: Variant = loc.call("load_overlay_document", "character_stat_labels")
			if stat_doc is Dictionary and Dictionary((stat_doc as Dictionary).get("records", {})).has(raw_lbl):
				var ov_name: String = str(loc.call("resolve_data", "character_stat_labels", raw_lbl, "name", {}, "en"))
				if not ov_name.is_empty() and not ov_name.begins_with("[MISSING:"):
					return ov_name
	return raw_lbl


func _element_han_viet(element_id: String) -> String:
	if _glossary_by_id.has(element_id):
		var hv_g: String = str((_glossary_by_id[element_id] as Dictionary).get("vi", ""))
		if not hv_g.is_empty():
			return hv_g
	if _gd != null:
		var rec: Dictionary = _gd.element(element_id)
		if rec.is_empty():
			rec = _gd.variant(element_id)
		if not rec.is_empty() and rec.get("name") != null:
			return str(rec["name"])
	if _FALLBACK_ELEMENTS.has(element_id):
		return str((_FALLBACK_ELEMENTS[element_id] as Dictionary).get("vi", ""))
	return ""


func _format_compact_float(v: float) -> String:
	if is_nan(v):
		return "nan"
	if is_inf(v):
		return "inf" if v > 0.0 else "-inf"
	var nv: float = 0.0 if absf(v) < 1e-9 else v
	var av: float = absf(nv)
	if av < 1e15 and absf(av - roundf(av)) <= 1e-6:
		var ri: int = int(roundf(nv))
		return "0" if ri == 0 else format_int(ri)
	var p: Dictionary = _profile()
	var sep_thou: String = str(p.get("sep_thou", ","))
	var sep_dec: String = str(p.get("sep_dec", "."))
	var s: String = ("%.2f" % av).rstrip("0").rstrip(".")
	var sign_str: String = "-" if (nv < 0.0 and not _is_all_zeros(s)) else ""
	var dot_idx: int = s.find(".")
	if dot_idx >= 0:
		return sign_str + _group_digits(s.substr(0, dot_idx), sep_thou) + sep_dec + s.substr(dot_idx + 1)
	return sign_str + _group_digits(s, sep_thou)


func _format_clamp_label(step: Dictionary, bound_kind: String) -> String:
	var loc: Object = _get_loc()
	if bound_kind == "floor" and step.has("lo"):
		var lo_s: String = _format_compact_float(float(step["lo"]))
		if loc != null and loc.call("has_key", "fmt.breakdown.floor"):
			return str(loc.call("t", "fmt.breakdown.floor", {"lo": lo_s}))
		return "Floor (>= %s)" % lo_s
	if bound_kind == "ceil" and step.has("hi"):
		var hi_s: String = _format_compact_float(float(step["hi"]))
		if loc != null and loc.call("has_key", "fmt.breakdown.ceil"):
			return str(loc.call("t", "fmt.breakdown.ceil", {"hi": hi_s}))
		return "Cap (<= %s)" % hi_s
	if step.has("lo") and step.has("hi"):
		var lo_s: String = _format_compact_float(float(step["lo"]))
		var hi_s: String = _format_compact_float(float(step["hi"]))
		if loc != null and loc.call("has_key", "fmt.breakdown.range"):
			return str(loc.call("t", "fmt.breakdown.range", {"lo": lo_s, "hi": hi_s}))
		return "Clamped [%s..%s]" % [lo_s, hi_s]
	if loc != null and loc.call("has_key", "fmt.breakdown.clamped"):
		return str(loc.call("t", "fmt.breakdown.clamped"))
	return "Clamped"


static func _mod_decimals(v: float) -> int:
	if is_nan(v) or is_inf(v):
		return 0
	if absf(v) < 1e15 and absf(v - roundf(v)) <= 1e-6:
		return 0
	return 1 if absf(v) >= 1.0 else 2


static func _fmt_tenths(m: int, div10: int, code: String, dec: String) -> String:
	var q10: int = m / div10
	var whole: int = q10 / 10
	var frac: int = q10 % 10
	if frac > 0:
		return "%d%s%d%s" % [whole, dec, frac, code]
	return "%d%s" % [whole, code]


static func _group_digits(digits: String, sep: String) -> String:
	var n: int = digits.length()
	if n <= 3 or sep.is_empty():
		return digits
	var rem: int = n % 3
	var parts := PackedStringArray()
	var idx: int = 0
	if rem > 0:
		parts.append(digits.substr(0, rem))
		idx = rem
	while idx < n:
		parts.append(digits.substr(idx, 3))
		idx += 3
	return sep.join(parts)


static func _is_all_zeros(s: String) -> bool:
	for i in s.length():
		var ch: int = s.unicode_at(i)
		if ch >= 0x31 and ch <= 0x39:
			return false
	return true


static func _replace_tokens_once(tpl: String, params: Dictionary) -> String:
	if params.is_empty() or not tpl.contains("{"):
		return tpl
	var parts := PackedStringArray()
	var i: int = 0
	var n: int = tpl.length()
	while i < n:
		var open_idx: int = tpl.find("{", i)
		if open_idx < 0:
			parts.append(tpl.substr(i))
			break
		var close_idx: int = tpl.find("}", open_idx + 1)
		if close_idx < 0:
			parts.append(tpl.substr(i))
			break
		if open_idx > i:
			parts.append(tpl.substr(i, open_idx - i))
		var tok: String = tpl.substr(open_idx + 1, close_idx - open_idx - 1)
		if params.has(tok):
			parts.append(str(params[tok]))
		else:
			parts.append(tpl.substr(open_idx, close_idx - open_idx + 1))
		i = close_idx + 1
	return "".join(parts)
