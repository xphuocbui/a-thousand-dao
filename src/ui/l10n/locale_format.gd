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
	"short_tiers":
	[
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
	var d: int = maxi(0, decimals)
	var abs_str: String = ("%%.%df" % d) % absf(x)
	var sign_str: String = "-" if (x < 0.0 and not _is_all_zeros(abs_str)) else ""
	return sign_str + _group_dot_str(abs_str)


## Formats [param x] as a percentage string (e.g. [code]"12.5%"[/code] / [code]"+12,5%"[/code]).
func format_pct(x: float, decimals: int = 0, signed: bool = false) -> String:
	if is_nan(x):
		return "nan%"
	if is_inf(x):
		return ("+inf%" if signed else "inf%") if x > 0.0 else "-inf%"
	var body: String = format_decimal(x, decimals)
	return ("+" + body if (signed and not body.begins_with("-")) else body) + "%"


## Formats [param x] with an explicit leading [code]"+"[/code] or [code]"-"[/code] sign.
func format_signed(x: float, decimals: int = 0) -> String:
	if is_nan(x):
		return "nan"
	if is_inf(x):
		return "+inf" if x > 0.0 else "-inf"
	var body: String = format_decimal(x, decimals)
	return body if body.begins_with("-") else "+" + body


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
			return "0" if m == 0 else sign_str + format_short_number(float(m))
		"plain", "plain_full":
			return "%s%s %s" % [sign_str, format_int(m), str(p.get("lt_plain_unit", "Spirit Stones"))]
		"graded_z1":
			var codes: Array = Array(p.get("lt_units_z1", ["L", "M", "H", "S"]))
			if codes.size() < 4:
				codes = ["L", "M", "H", "S"]
			var z1_k: String = str(p.get("lt_z1_k_suffix", "k"))
			if z1_k.is_empty():
				z1_k = "k"
			var um: int = m if is_delta else maxi(0, d)
			var zsign: String = sign_str if is_delta else ""
			if um < 100:
				return "%s%d%s" % [zsign, um, str(codes[0])]
			if um < 1000:
				return zsign + _fmt_tenths(um, 10, str(codes[1]), dec)
			if um < 10000:
				return "%s%d%s" % [zsign, um / 100, str(codes[1])]
			if um < 100000:
				return zsign + _fmt_tenths(um, 1000, str(codes[2]), dec)
			if um < 1000000:
				return "%s%d%s" % [zsign, um / 10000, str(codes[2])]
			if um < 10000000:
				return zsign + _fmt_tenths(um, 100000, str(codes[3]), dec)
			if um < 1000000000:
				return "%s%d%s" % [zsign, um / 1000000, str(codes[3])]
			return "%s%d%s%s" % [zsign, um / 1000000000, z1_k, str(codes[3])]
		_:
			var units: Array = Array(p.get("lt_units_full", ["Lower", "Mid", "High", "Supreme"]))
			if units.size() < 4:
				units = ["Lower", "Mid", "High", "Supreme"]
			if m == 0:
				return "0 " + str(units[0])
			var segs := PackedStringArray()
			for entry in [
				[int(parts["cuc"]), 3, true],
				[int(parts["thuong"]), 2, false],
				[int(parts["trung"]), 1, false],
				[int(parts["ha"]), 0, false]
			]:
				var v: int = int(entry[0])
				if v > 0:
					segs.append("%s %s" % [format_int(v) if bool(entry[2]) else str(v), str(units[int(entry[1])])])
			return sign_str + " ".join(segs)


# --- Ordinals & Calendar ------------------------------------------------------


## Formats a rank ordinal using [code]locale_profiles[L].ordinal_mode[/code] with grouped thousands.
## Returns [code]"—"[/code] (U+2014) for any [param n] <= 0 across all locales.
func format_ordinal(n: int) -> String:
	if n <= 0:
		return "—"
	var grouped: String = format_int(n)
	match str(_profile().get("ordinal_mode", "suffix_en")):
		"prefix_vi":
			return "Hạng %s" % grouped
		"circumfix_zh":
			return "第%s名" % grouped
		_:
			var mod100: int = n % 100
			var suf: String = "th"
			if mod100 < 11 or mod100 > 13:
				suf = {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")
			return grouped + suf


## Returns the localized season name for [param season_idx] normalized via [code]posmod(idx, 4)[/code].
func season_name(season_idx: int) -> String:
	var seasons: Array = Array(_profile().get("seasons", ["Spring", "Summer", "Autumn", "Winter"]))
	return "" if seasons.is_empty() else str(seasons[posmod(season_idx, seasons.size())])


## Formats a Thiên Nguyên calendar date using [code]date_format[/code] / [code]date_compact_format[/code].
func format_date(year: int, season_idx: int, compact: bool = false) -> String:
	var tpl: String = str(
		_profile().get(
			"date_compact_format" if compact else "date_format",
			"{year}, {season}" if compact else "Year {year}, {season}"
		)
	)
	return _replace_tokens_once(tpl, {"year": str(year), "season": season_name(season_idx)})


## Formats remaining whole years of lifespan using [code]locale_profiles[L].years_left_format[/code]
## (e.g. [code]"136 năm"[/code] in VI, [code]"136 y"[/code] in EN, [code]"136年"[/code] in ZH).
func years_left_text(age: float, lifespan: float) -> String:
	var left: int = maxi(0, int(floor(lifespan - age)))
	return _replace_tokens_once(str(_profile().get("years_left_format", "{years} y")), {"years": format_int(left)})


## Formats whole-year age vs lifespan (e.g. [code]"84 / 220"[/code], or via catalog [code]cal.lifespan[/code]).
func lifespan_text(age: float, lifespan: float) -> String:
	var a_str: String = format_int(int(floor(age)))
	var l_str: String = format_int(int(floor(lifespan)))
	return _loc_t("cal.lifespan", "%s / %s" % [a_str, l_str], {"age": a_str, "lifespan": l_str})


# --- Breakdown Formatting (ADR-0013 OQ-2) ------------------------------------


## Formats one structured [code]Breakdown.to_dict().steps[/code] entry using locale-aware numbers
## without calling [code]Breakdown._fmt()[/code]. Preserves [code]lo[/code], [code]hi[/code],
## [code]bound_kind[/code], [code]clamped_side[/code], [code]pct[/code], and custom [code]label[/code].
func format_breakdown_step(step: Dictionary) -> Dictionary:
	return _format_step_core(step, false)


## Formats every step of a serialized [code]Breakdown.to_dict()[/code] payload.
func format_breakdown_steps(bd: Dictionary) -> Array[Dictionary]:
	return _map_breakdown_steps(bd, false)


## Formats one structured [code]Breakdown.to_dict().steps[/code] entry whose base/after values are
## 0..1 probabilities (displayed as percentages and percentage points [code]pp[/code] via locale separators).
func format_pct_breakdown_step(step: Dictionary) -> Dictionary:
	return _format_step_core(step, true)


## Formats every step of a probability [code]Breakdown.to_dict()[/code] payload as percentages / pp.
func format_pct_breakdown_steps(bd: Dictionary) -> Array[Dictionary]:
	return _map_breakdown_steps(bd, true)


func _map_breakdown_steps(bd: Dictionary, is_pct: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var steps_v: Variant = bd.get("steps", [])
	if steps_v is Array:
		for raw_s in steps_v as Array:
			if raw_s is Dictionary:
				out.append(_format_step_core(raw_s as Dictionary, is_pct))
	return out


func _format_step_core(step: Dictionary, is_pct: bool) -> Dictionary:
	var op: String = str(step.get("op", ""))
	var raw_lbl: String = str(step.get("label", ""))
	var val: float = float(step.get("value", 0.0))
	var after: float = float(step.get("after", 0.0))
	var after_text: String = format_pct(after * 100.0, 1, false) if is_pct else _format_compact_float(after)
	var value_text: String = ""
	var pct_text: String = ""
	var bound_kind: String = str(step.get("bound_kind", ""))
	var resolved_label: String = _resolve_breakdown_step_label(raw_lbl)
	var line_text: String = ""
	if not is_pct and str(step.get("step_kind", "")) == "sealing_exhaustion":
		var seasons_left: int = int(step.get("seasons_left", 0))
		pct_text = format_pct(float(step.get("pct", val)), 0, false)
		value_text = pct_text
		var loc: Object = _get_loc()
		if loc != null and loc.call("has_key", "ui.talisman.sealing_exhaustion_step"):
			line_text = str(
				loc.call(
					"t", "ui.talisman.sealing_exhaustion_step", {"pct": pct_text, "seasons": format_int(seasons_left)}
				)
			)
		else:
			resolved_label = _loc_t("ui.talisman.sealing_exhaustion", raw_lbl)
			line_text = "%s (%s, %d)" % [resolved_label, pct_text, seasons_left]
	else:
		match op:
			"=", "base":
				value_text = format_pct(val * 100.0, 1, false) if is_pct else _format_compact_float(val)
				line_text = "%s: %s" % [resolved_label, value_text]
			"+", "add":
				if is_pct:
					var pp: float = val * 100.0
					value_text = "%s%s pp" % ["+" if pp >= 0.0 else "−", format_decimal(absf(pp), 1)]
				else:
					value_text = ("+" if val >= 0.0 else "-") + _format_compact_float(absf(val))
				line_text = "%s: %s → %s" % [resolved_label, value_text, after_text]
			"x", "mul":
				value_text = "×" + (format_decimal(val, 2) if is_pct else _format_compact_float(val))
				if step.has("pct"):
					var pct_val: float = float(step.get("pct", 0.0))
					var pct_dec: int = 1 if is_pct else (2 if (absf(pct_val) > 0.0 and absf(pct_val) < 0.05) else 1)
					pct_text = format_pct(pct_val, pct_dec, true)
					line_text = "%s (%s): %s → %s" % [resolved_label, pct_text, value_text, after_text]
				else:
					line_text = "%s: %s → %s" % [resolved_label, value_text, after_text]
			"add_pct":
				if is_pct:
					value_text = after_text
					line_text = "%s → %s" % [resolved_label, after_text]
				else:
					pct_text = format_pct(val, 2 if (absf(val) > 0.0 and absf(val) < 0.05) else 1, true)
					value_text = pct_text
					line_text = (
						("%s (%s) → %s" % [resolved_label, pct_text, after_text])
						if step.has("after")
						else ("%s: %s" % [resolved_label, pct_text])
					)
			"clamp":
				if bound_kind.is_empty():
					bound_kind = "range"
				if resolved_label.is_empty() or resolved_label == "clamp":
					resolved_label = _format_pct_clamp_label(step) if is_pct else _format_clamp_label(step, bound_kind)
				value_text = after_text
				line_text = "%s → %s" % [resolved_label, after_text]
			_:
				value_text = after_text if is_pct else _format_compact_float(val)
				line_text = "%s → %s" % [resolved_label, after_text]
	var out: Dictionary = {
		"op": op,
		"label": resolved_label,
		"value_text": value_text,
		"after_text": after_text,
		"pct_text": pct_text,
		"bound_kind": bound_kind,
		"clamped_side": str(step.get("clamped_side", "")),
		"text": line_text,
	}
	for bk in ["lo", "hi"]:
		if step.has(bk):
			out[bk + "_text"] = (
				format_decimal(float(step[bk]) * 100.0, 1) if is_pct else _format_compact_float(float(step[bk]))
			)
	return out


func _format_pct_clamp_label(step: Dictionary) -> String:
	if step.has("lo") and step.has("hi"):
		var lo_s: String = format_decimal(float(step["lo"]) * 100.0, 1)
		var hi_s: String = format_decimal(float(step["hi"]) * 100.0, 1)
		return _loc_t(
			"ui.char.breakthrough.clamped_range", "Clamped [%s..%s%%]" % [lo_s, hi_s], {"lo": lo_s, "hi": hi_s}
		)
	return _loc_t("ui.char.breakthrough.clamped", "Clamped")


# --- Relocated GameData Display Helpers (ADR-0010 / ADR-0012 #1 OQ #4) -------


## Returns the localized display name of a modifier/talent stat key.
func stat_name(stat_id: String) -> String:
	if stat_id.is_empty():
		return ""
	var t_res: String = _loc_t("stat.%s.name" % stat_id, "")
	if not t_res.is_empty():
		return t_res
	var eff_lower: String = _effective_locale().to_lower()
	if _glossary_by_id.has(stat_id):
		var g_val: String = str((_glossary_by_id[stat_id] as Dictionary).get(eff_lower, ""))
		if not g_val.is_empty():
			return _maybe_pseudo(g_val)
	var ov_name: String = _lookup_stat_overlay(stat_id)
	if not ov_name.is_empty():
		return ov_name
	if _gd != null:
		for raw_def in _gd.thien_phu_defs():
			if raw_def is Dictionary and str((raw_def as Dictionary).get("id", "")) == stat_id:
				var dname: Variant = (raw_def as Dictionary).get("name")
				if dname != null and not str(dname).is_empty():
					return _maybe_pseudo(str(dname))
		var labels: Variant = _gd.file("character_stat_labels").get("labels", {})
		if labels is Dictionary and (labels as Dictionary).get(stat_id) is Dictionary:
			var lname: Variant = ((labels as Dictionary)[stat_id] as Dictionary).get("name")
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
		if labels is Dictionary and (labels as Dictionary).get(stat_id) is Dictionary:
			var u: Variant = ((labels as Dictionary)[stat_id] as Dictionary).get("unit")
			if u != null:
				unit = str(u)
	var dec: int = _mod_decimals(value)
	match unit:
		"flag":
			return nm
		"pct":
			return "%s %s" % [format_pct(value, dec, true), nm]
		"years":
			var sv: String = format_signed(value, dec)
			var y_fb: String = (
				"%s %s"
				% [_replace_tokens_once(str(_profile().get("years_left_format", "{years} y")), {"years": sv}), nm]
			)
			return _loc_t("fmt.mod.years", y_fb, {"value": sv, "stat": nm})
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
	return null if _loc_ref == null else _loc_ref.get_ref()


func _loc_t(key: String, fallback: String, params: Dictionary = {}) -> String:
	var loc: Object = _get_loc()
	if loc != null and loc.call("has_key", key):
		return str(loc.call("t", key, params)) if not params.is_empty() else str(loc.call("t", key))
	return fallback


func _group_dot_str(abs_str: String) -> String:
	var p: Dictionary = _profile()
	var sep_thou: String = str(p.get("sep_thou", ","))
	var dot_idx: int = abs_str.find(".")
	if dot_idx < 0:
		return _group_digits(abs_str, sep_thou)
	return (
		_group_digits(abs_str.substr(0, dot_idx), sep_thou) + str(p.get("sep_dec", ".")) + abs_str.substr(dot_idx + 1)
	)


func _maybe_pseudo(s: String) -> String:
	if _active_locale == _PSEUDO_LOCALE and not s.is_empty() and not s.begins_with("««"):
		var loc: Object = _get_loc()
		if loc != null:
			return str(loc.call("pseudo_transform", s))
	return s


func _lookup_stat_overlay(stat_id: String) -> String:
	var loc: Object = _get_loc()
	if loc == null:
		return ""
	var stat_doc: Variant = loc.call("load_overlay_document", "character_stat_labels")
	if stat_doc is Dictionary and Dictionary((stat_doc as Dictionary).get("records", {})).has(stat_id):
		var ov_name: String = str(loc.call("resolve_data", "character_stat_labels", stat_id, "name", {}, "en"))
		if not ov_name.is_empty() and not ov_name.begins_with("[MISSING:"):
			return ov_name
	return ""


func _resolve_breakdown_step_label(raw_lbl: String) -> String:
	if raw_lbl.is_empty() or raw_lbl.contains(" "):
		return raw_lbl
	var t_res: String = _loc_t("stat.%s.name" % raw_lbl, "")
	if not t_res.is_empty():
		return t_res
	if raw_lbl == raw_lbl.to_lower():
		var ov: String = _lookup_stat_overlay(raw_lbl)
		if not ov.is_empty():
			return ov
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
	var s: String = ("%.2f" % av).rstrip("0").rstrip(".")
	var sign_str: String = "-" if (nv < 0.0 and not _is_all_zeros(s)) else ""
	return sign_str + _group_dot_str(s)


func _format_clamp_label(step: Dictionary, bound_kind: String) -> String:
	if bound_kind == "floor" and step.has("lo"):
		var lo_s: String = _format_compact_float(float(step["lo"]))
		return _loc_t("fmt.breakdown.floor", "Floor (>= %s)" % lo_s, {"lo": lo_s})
	if bound_kind == "ceil" and step.has("hi"):
		var hi_s: String = _format_compact_float(float(step["hi"]))
		return _loc_t("fmt.breakdown.ceil", "Cap (<= %s)" % hi_s, {"hi": hi_s})
	if step.has("lo") and step.has("hi"):
		var lo_s: String = _format_compact_float(float(step["lo"]))
		var hi_s: String = _format_compact_float(float(step["hi"]))
		return _loc_t("fmt.breakdown.range", "Clamped [%s..%s]" % [lo_s, hi_s], {"lo": lo_s, "hi": hi_s})
	return _loc_t("fmt.breakdown.clamped", "Clamped")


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


const _EN_REALM_STAGES := [
	["Hóa Thần Đại viên mãn", "Deity Transformation · Peak"],
	["Hóa Thần Đại Viên Mãn", "Deity Transformation · Peak"],
	["Hóa Thần Hậu kỳ", "Deity Transformation · Late"],
	["Hóa Thần Hậu Kỳ", "Deity Transformation · Late"],
	["Hóa Thần Trung kỳ", "Deity Transformation · Mid"],
	["Hóa Thần Trung Kỳ", "Deity Transformation · Mid"],
	["Hóa Thần Sơ kỳ", "Deity Transformation · Early"],
	["Hóa Thần Sơ Kỳ", "Deity Transformation · Early"],
	["Nguyên Anh Đại viên mãn", "Nascent Soul · Peak"],
	["Nguyên Anh Đại Viên Mãn", "Nascent Soul · Peak"],
	["Nguyên Anh Hậu kỳ", "Nascent Soul · Late"],
	["Nguyên Anh Hậu Kỳ", "Nascent Soul · Late"],
	["Nguyên Anh Trung kỳ", "Nascent Soul · Mid"],
	["Nguyên Anh Trung Kỳ", "Nascent Soul · Mid"],
	["Nguyên Anh Sơ kỳ", "Nascent Soul · Early"],
	["Nguyên Anh Sơ Kỳ", "Nascent Soul · Early"],
	["Kết Đan Đại viên mãn", "Core Formation · Peak"],
	["Kết Đan Đại Viên Mãn", "Core Formation · Peak"],
	["Kết Đan Hậu kỳ", "Core Formation · Late"],
	["Kết Đan Hậu Kỳ", "Core Formation · Late"],
	["Kết Đan Trung kỳ", "Core Formation · Mid"],
	["Kết Đan Trung Kỳ", "Core Formation · Mid"],
	["Kết Đan Sơ kỳ", "Core Formation · Early"],
	["Kết Đan Sơ Kỳ", "Core Formation · Early"],
	["Kim Đan Đại viên mãn", "Core Formation · Peak"],
	["Kim Đan Hậu kỳ", "Core Formation · Late"],
	["Kim Đan Trung kỳ", "Core Formation · Mid"],
	["Kim Đan Sơ kỳ", "Core Formation · Early"],
	["Trúc Cơ Đại viên mãn", "Foundation Establishment · Peak"],
	["Trúc Cơ Đại Viên Mãn", "Foundation Establishment · Peak"],
	["Trúc Cơ Hậu kỳ", "Foundation Establishment · Late"],
	["Trúc Cơ Hậu Kỳ", "Foundation Establishment · Late"],
	["Trúc Cơ Trung kỳ", "Foundation Establishment · Mid"],
	["Trúc Cơ Trung Kỳ", "Foundation Establishment · Mid"],
	["Trúc Cơ Sơ kỳ", "Foundation Establishment · Early"],
	["Trúc Cơ Sơ Kỳ", "Foundation Establishment · Early"],
	["Luyện Khí Đại viên mãn", "Qi Refining · Peak"],
	["Luyện Khí Đại Viên Mãn", "Qi Refining · Peak"],
	["Luyện Khí Hậu kỳ", "Qi Refining · Late"],
	["Luyện Khí Hậu Kỳ", "Qi Refining · Late"],
	["Luyện Khí Trung kỳ", "Qi Refining · Mid"],
	["Luyện Khí Trung Kỳ", "Qi Refining · Mid"],
	["Luyện Khí Sơ kỳ", "Qi Refining · Early"],
	["Luyện Khí Sơ Kỳ", "Qi Refining · Early"],
	["Luyện Khí Tầng 1", "Qi Refining · Layer 1"],
]

const _EN_BARE_REALMS := [
	["Hóa Thần", "Deity Transformation"],
	["Hoá Thần", "Deity Transformation"],
	["Nguyên Anh", "Nascent Soul"],
	["Kết Đan", "Core Formation"],
	["Kim Đan", "Core Formation"],
	["Trúc Cơ", "Foundation Establishment"],
	["Luyện Khí", "Qi Refining"],
]

const _EN_BARE_STAGES := [
	["Đại viên mãn", "Peak"],
	["Đại Viên Mãn", "Peak"],
	["Hậu kỳ", "Late"],
	["Hậu Kỳ", "Late"],
	["Trung kỳ", "Mid"],
	["Trung Kỳ", "Mid"],
	["Sơ kỳ", "Early"],
	["Sơ Kỳ", "Early"],
]

const _EN_PROTECTED_VI_PHRASES := [
	"Hóa Thần Quả",
	"Hóa Thần Đan",
	"Trúc Cơ Đan",
	"Kết Đan Đan",
	"Luyện khí phòng",
	"Luyện Khí Phòng",
	"luyện khí sư",
	"Luyện khí sư",
]


## Replaces bare Vietnamese realm and stage tokens in an English UI string while preserving
## intentional parenthetical annotations and proper pill/herb/room names.
static func translate_inline_vi_realms_en(text: String) -> String:
	if (
		text.is_empty()
		or (
			not text.contains("Thần")
			and not text.contains("Anh")
			and not text.contains("Đan")
			and not text.contains("Cơ")
			and not text.contains("Khí")
			and not text.contains("thần")
			and not text.contains("anh")
			and not text.contains("đan")
			and not text.contains("cơ")
			and not text.contains("khí")
			and not text.contains("Mạch")
			and not text.contains("kỳ")
			and not text.contains("Kỳ")
			and not text.contains("viên mãn")
			and not text.contains("Viên Mãn")
		)
	):
		return text
	var out: String = text
	var masks: Array[Array] = []
	for pi in _EN_PROTECTED_VI_PHRASES.size():
		var ph: String = _EN_PROTECTED_VI_PHRASES[pi]
		if out.contains(ph):
			var mk: String = "\u0001P%d\u0002" % pi
			out = out.replace(ph, mk)
			masks.append([mk, ph])
	var re_paren := RegEx.new()
	if re_paren.compile("\\([^()]*\\)") == OK:
		var matches: Array[RegExMatch] = re_paren.search_all(out)
		for mi in range(matches.size() - 1, -1, -1):
			var m: RegExMatch = matches[mi]
			var mk2: String = "\u0001A%d\u0002" % mi
			out = out.substr(0, m.get_start()) + mk2 + out.substr(m.get_end())
			masks.append([mk2, m.get_string()])
	for pair in _EN_REALM_STAGES:
		var vi_s: String = str(pair[0])
		if out.contains(vi_s):
			out = out.replace(vi_s, str(pair[1]))
		if out.to_lower().contains(vi_s.to_lower()):
			out = out.replacen(vi_s, str(pair[1]))
	for pair_b in _EN_BARE_REALMS:
		var vi_b: String = str(pair_b[0])
		if out.to_lower().contains(vi_b.to_lower()):
			out = out.replacen(vi_b, str(pair_b[1]))
	for pair_st in _EN_BARE_STAGES:
		var vi_st: String = str(pair_st[0])
		if out.to_lower().contains(vi_st.to_lower()):
			out = out.replacen(vi_st, str(pair_st[1]))
	if out.contains("Nhất Mạch"):
		out = out.replace(" Nhất Mạch", " Dao Lineage").replace("Nhất Mạch", "Dao Lineage")
	for kv in masks:
		out = out.replace(str(kv[0]), str(kv[1]))
	return out
