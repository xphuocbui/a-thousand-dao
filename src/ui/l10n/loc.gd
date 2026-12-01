class_name Loc
extends RefCounted
## Dependency-injected localization runtime (zero Autoload, isolated [TranslationDomain]).
##
## Loads Tier-1 Gettext [code].po[/code]/[code].mo[/code] catalogs directly via
## [code]ResourceLoader.load() as Translation[/code] (preserving [code]msgctxt[/code],
## [code]msgid_plural[/code], and [code]Plural-Forms[/code] on Godot 4.7.1 without lossy binary
## optimization), provides a lazy Tier-2 JSON sidecar overlay cache strictly outside
## [DataRegistry]/[code]data.bin[/code], owns [member fmt] ([LocaleFormat]), and implements
## deterministic BBCode-safe [code]««...»»[/code] [code]en_PSEUDO[/code] pseudo-localization.
##
## Design: [code]design/gdd/localization.md[/code] Rules 1, 5, 6, 11, 12 & Formulas F1–F3;
## [code]docs/architecture/adr-0010-string-externalization.md[/code] Decisions 1 & 3.

## Emitted after [method set_locale] clamps the requested locale, updates the [TranslationDomain],
## clears the Tier-2 overlay cache, and rebinds [member fmt].
signal locale_changed(new_locale: String)

## Default [TranslationServer] domain name used when no isolated domain is injected.
const DEFAULT_DOMAIN_NAME: StringName = &"game_ui"
## Built-in deterministic QA pseudo-localization code (Formula F3).
const PSEUDO_LOCALE: String = "en_PSEUDO"
## Default directory holding Tier-1 Gettext catalogs ([code]<locale>.po[/code] / [code].mo[/code]).
const DEFAULT_CATALOG_DIR: String = "res://assets/l10n/ui"
## Default root holding lazy Tier-2 JSON overlays ([code]<locale>/<domain>.json[/code]).
const DEFAULT_OVERLAY_ROOT: String = "res://assets/data/l10n"

const _PSEUDO_OPEN: String = "««"
const _PSEUDO_CLOSE: String = "»»"
const _PSEUDO_PAD_CYCLE: String = "ậệộựđ "
const _PSEUDO_CHAR_MAP: Dictionary = {
	"a": "ậ", "A": "Ậ",
	"e": "ệ", "E": "Ệ",
	"i": "ỉ", "I": "Ỉ",
	"o": "ộ", "O": "Ộ",
	"u": "ự", "U": "Ự",
	"d": "đ", "D": "Đ",
}

## Profile-driven locale formatting service bound to this [Loc] instance.
var fmt: LocaleFormat

var _cfg: Dictionary = {}
var _profiles: Dictionary = {}
var _enabled: PackedStringArray = PackedStringArray()
var _default_fallback: String = "en"
var _strict_missing: bool = true
var _pseudo_expansion_pct: float = 0.40
var _active_locale: String = "en"
var _domain: TranslationDomain = null
var _catalog_dir: String = DEFAULT_CATALOG_DIR
var _overlay_root: String = DEFAULT_OVERLAY_ROOT
var _catalogs: Dictionary = {}        # locale_code -> Translation
var _attempted_catalogs: Dictionary = {}  # locale_code -> true
var _overlay_cache: Dictionary = {}   # locale_code -> { domain -> records_dict }
var _warned_missing: Dictionary = {}  # sentinel -> true
var _token_re: RegEx = null
var _pseudo_re: RegEx = null


## Constructs a dependency-injected [Loc] runtime.
## Pass an isolated [code]TranslationDomain.new()[/code] in unit tests for zero global
## [TranslationServer] pollution; omit [param domain] in gameplay UI to use the dedicated
## [code]&"game_ui"[/code] domain.
func _init(
	l10n_cfg: Dictionary = {},
	domain: TranslationDomain = null,
	catalog_dir: String = DEFAULT_CATALOG_DIR,
	overlay_root: String = DEFAULT_OVERLAY_ROOT,
	gd: GameData = null
) -> void:
	_cfg = l10n_cfg
	var raw_profiles: Variant = l10n_cfg.get("locale_profiles", {})
	if raw_profiles is Dictionary:
		_profiles = raw_profiles as Dictionary

	var fb: String = str(l10n_cfg.get("default_fallback_locale", "en")).strip_edges()
	_default_fallback = fb if not fb.is_empty() else "en"
	_strict_missing = bool(l10n_cfg.get("strict_missing_markers", true))
	_pseudo_expansion_pct = maxf(0.0, float(l10n_cfg.get("pseudo_expansion_pct", 0.40)))

	var raw_enabled: Variant = l10n_cfg.get("enabled_locales", ["vi", "en"])
	if raw_enabled is Array or raw_enabled is PackedStringArray:
		for item in raw_enabled:
			var code: String = str(item).strip_edges()
			if not code.is_empty() and not _enabled.has(code):
				_enabled.append(code)
	if _enabled.is_empty():
		_enabled.append(_default_fallback)

	_catalog_dir = catalog_dir
	_overlay_root = overlay_root
	_domain = domain if domain != null else TranslationServer.get_or_add_domain(DEFAULT_DOMAIN_NAME)
	_domain.set_enabled(true)

	_token_re = RegEx.new()
	_token_re.compile("\\{([A-Za-z0-9_]+)\\}")

	_pseudo_re = RegEx.new()
	_pseudo_re.compile("(\\{[A-Za-z0-9_]+\\}|\\[\\[[^\\[\\]\\|\\n]+\\]\\]|\\[\\[[^\\[\\]\\|\\n]+\\||\\]\\]|\\[/?[A-Za-z][^\\[\\]\\n]*\\])")

	_active_locale = _default_fallback
	fmt = LocaleFormat.new(_cfg, self, gd)
	fmt.set_locale(_active_locale)

	_ensure_catalog_loaded(_default_fallback)
	_domain.set_locale_override(_backing_locale())


## Binds a [GameData] instance onto [member fmt] for stat, grade, element, and glossary lookups.
func bind_game_data(gd: GameData) -> void:
	if fmt != null:
		fmt.bind_game_data(gd)


## Returns the currently active locale code (including [code]"en_PSEUDO"[/code] when active).
func active_locale() -> String:
	return _active_locale


## Returns the configured enabled locales from [code]l10n_config.json[/code]; appends
## [code]"en_PSEUDO"[/code] when [param include_dev] is true.
func enabled_locales(include_dev: bool = false) -> PackedStringArray:
	var out := PackedStringArray()
	for code in _enabled:
		out.append(code)
	if include_dev and not out.has(PSEUDO_LOCALE):
		out.append(PSEUDO_LOCALE)
	return out


## Returns the [TranslationDomain] backing this [Loc] instance.
func translation_domain() -> TranslationDomain:
	return _domain


## Returns the loaded [Translation] catalog for [param locale_code], or [code]null[/code].
func catalog_for(locale_code: String) -> Translation:
	_ensure_catalog_loaded(locale_code)
	var tr_res: Variant = _catalogs.get(locale_code)
	return tr_res as Translation if tr_res is Translation else null


## Registers an in-memory [Translation] directly into this [Loc]'s isolated [TranslationDomain].
func register_catalog(tr_res: Translation, locale_code: String = "") -> void:
	if tr_res == null:
		return
	var code: String = locale_code if not locale_code.is_empty() else tr_res.locale
	if code.is_empty():
		code = _default_fallback
	if tr_res.locale.is_empty():
		tr_res.locale = code
	if _catalogs.has(code) and _catalogs[code] is Translation:
		_domain.remove_translation(_catalogs[code] as Translation)
	_catalogs[code] = tr_res
	_attempted_catalogs[code] = true
	_domain.add_translation(tr_res)


## Toggles [code]strict_missing_markers[/code] (gating Tier-2 Step 5 fallback vs. Step 6 sentinel).
func set_strict_missing_markers(strict: bool) -> void:
	_strict_missing = strict


## Returns whether [code]strict_missing_markers[/code] is currently active.
func is_strict_missing_markers() -> bool:
	return _strict_missing


## Switches the active locale, clamping unsupported codes to [code]default_fallback_locale[/code],
## updating the [TranslationDomain], clearing the lazy Tier-2 overlay cache (< 50 ms), rebinding
## [member fmt], and emitting [signal locale_changed].
func set_locale(locale: String) -> String:
	var req: String = locale.strip_edges()
	var next: String = req if (req == PSEUDO_LOCALE or _enabled.has(req)) else _default_fallback
	_active_locale = next
	var backing: String = _backing_locale()
	_ensure_catalog_loaded(_default_fallback)
	_ensure_catalog_loaded(backing)
	_domain.set_locale_override(backing)
	_overlay_cache.clear()
	if fmt != null:
		fmt.set_locale(_active_locale)
	locale_changed.emit(_active_locale)
	return _active_locale


## Computes the float-safe Gettext plural index for [param locale] and [param n] (Formula F1).
## Reads [code]nplurals[/code] from [code]l10n_config.json:locale_profiles[/code] (zero 2-branch
## locale switches): returns [code]0[/code] for [code]nplurals == 1[/code] locales and
## [code]0 if is_equal_approx(absf(float(n)), 1.0) else 1[/code] for 2-form locales so float
## counts like [code]1.4[/code] select English plural ([code]"1.4 seasons away"[/code]).
func plural_index(locale: String, n: Variant) -> int:
	var code: String = "en" if locale == PSEUDO_LOCALE else locale
	var nplurals: int = int(_profile_for(code).get("nplurals", 2))
	if nplurals <= 1:
		return 0
	var fv: float = float(n)
	return 0 if is_equal_approx(absf(fv), 1.0) else 1


## Returns true if [param key] (with optional [param ctx]) exists in the active or fallback Tier-1 catalog.
func has_key(key: String, ctx: String = "") -> bool:
	if key.is_empty():
		return false
	var backing: String = _backing_locale()
	var k_sn := StringName(key)
	var ctx_sn := StringName(ctx)
	var tr_eff: Translation = _catalogs.get(backing) as Translation
	if tr_eff != null and tr_eff.get_message(k_sn, ctx_sn) != &"":
		return true
	if backing != _default_fallback:
		var tr_fb: Translation = _catalogs.get(_default_fallback) as Translation
		if tr_fb != null and tr_fb.get_message(k_sn, ctx_sn) != &"":
			return true
	return false


## Resolves a Tier-1 UI catalog key with optional [param ctx] ([code]msgctxt[/code]) and single-pass
## non-recursive [code]{token}[/code] substitution (Formula F1).
## Under [code]en_PSEUDO[/code], applies Formula F3 transform to the English template before token
## substitution so dynamic values stay unmangled. Emits [code]"[MISSING:<key>]"[/code] or
## [code]"[MISSING:<ctx>|<key>]"[/code] on unresolved keys.
func t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	if key.is_empty():
		return ""
	var tpl: String = _resolve_ui_template(key, ctx)
	if tpl.begins_with("[MISSING:"):
		return tpl
	if _active_locale == PSEUDO_LOCALE:
		tpl = pseudo_transform(tpl)
	return substitute_tokens(tpl, params)


## Resolves a pluralized Tier-1 UI catalog key with float-safe [method plural_index], optional
## [param ctx], and single-pass non-recursive [code]{token}[/code] substitution (Formula F1).
func tn(key: String, plural_key: String, n: Variant, params: Dictionary = {}, ctx: String = "") -> String:
	if key.is_empty():
		return ""
	var tpl: String = _resolve_ui_plural_template(key, plural_key, n, ctx)
	if tpl.begins_with("[MISSING:"):
		return tpl
	if _active_locale == PSEUDO_LOCALE:
		tpl = pseudo_transform(tpl)
	return substitute_tokens(tpl, params)


## Resolves a Tier-2 bulk data field via the lazy JSON sidecar cache strictly following Formula F1's
## 6-step fallback chain (never touching [DataRegistry] or [code]data.bin[/code]):
## 1. [code]Overlay[L_eff][domain][record_id][field][/code]
## 2. [code]base_rec[field + "_" + L_eff][/code]
## 3. [code]base_rec[field][/code] when [code]L_eff == base_locale[/code]
## 4. [code]Overlay[default_fallback][domain][record_id][field][/code]
## 5. [code]base_rec[field][/code] ONLY when [code]not strict_missing_markers[/code]
## 6. [code]"[MISSING:<domain>.<record_id>.<field>]"[/code]
func resolve_data(
	domain: String,
	record_id: String,
	field: String,
	base_rec: Dictionary = {},
	base_locale: String = "vi"
) -> String:
	var is_pseudo: bool = (_active_locale == PSEUDO_LOCALE)
	var l_eff: String = "en" if is_pseudo else _active_locale

	# Step 1: Overlay[L_eff][domain][record_id][field]
	var s1: String = _lookup_overlay_field(l_eff, domain, record_id, field)
	if not s1.is_empty():
		return pseudo_transform(s1) if is_pseudo else s1

	# Step 2: Dual-language base field base_rec["<field>_<L_eff>"]
	var dual_key: String = "%s_%s" % [field, l_eff]
	var s2: String = _non_empty_str(base_rec.get(dual_key))
	if not s2.is_empty():
		return pseudo_transform(s2) if is_pseudo else s2

	# Step 3: base_rec[field] when L_eff == base_locale
	if l_eff == base_locale:
		var s3: String = _non_empty_str(base_rec.get(field))
		if not s3.is_empty():
			return pseudo_transform(s3) if is_pseudo else s3

	# Step 4: Overlay[default_fallback ("en")][domain][record_id][field]
	if l_eff != _default_fallback:
		var s4: String = _lookup_overlay_field(_default_fallback, domain, record_id, field)
		if not s4.is_empty():
			return pseudo_transform(s4) if is_pseudo else s4

	# Step 5: base_rec[field] ONLY when not strict_missing_markers (release graceful degradation)
	if not _strict_missing:
		var s5: String = _non_empty_str(base_rec.get(field))
		if not s5.is_empty():
			return pseudo_transform(s5) if is_pseudo else s5

	# Step 6: Dev/CI missing sentinel (never pseudo-wrapped)
	var sentinel: String = "[MISSING:%s.%s.%s]" % [domain, record_id, field]
	_warn_missing_once(sentinel)
	return sentinel


## Single-pass non-recursive [code]{token}[/code] substitution. Parameter values containing
## [code]{other}[/code] are emitted verbatim and never re-expanded.
func substitute_tokens(template: String, params: Dictionary) -> String:
	if params.is_empty() or template.is_empty() or not template.contains("{"):
		return template
	var matches: Array[RegExMatch] = _token_re.search_all(template)
	if matches.is_empty():
		return template
	var parts := PackedStringArray()
	var cursor: int = 0
	for m in matches:
		var start_idx: int = m.get_start()
		var end_idx: int = m.get_end()
		if start_idx > cursor:
			parts.append(template.substr(cursor, start_idx - cursor))
		var tok_name: String = m.get_string(1)
		if params.has(tok_name):
			parts.append(str(params[tok_name]))
		else:
			parts.append(m.get_string(0))
		cursor = end_idx
	if cursor < template.length():
		parts.append(template.substr(cursor))
	return "".join(parts)


## Deterministic BBCode-safe Formula F3 [code]en_PSEUDO[/code] transform.
## Leaves [code]""[/code] and [code]"[MISSING:...]"[/code] unchanged; partitions protected spans
## ([code]{token}[/code], [code][bbcode][/code], [code][[key|[/code], [code]]][/code], and bare
## [code][[key]][/code]) from mutable prose; maps ASCII vowels/d to Vietnamese stress glyphs;
## appends [code]max(1, ceil(L_mut * pseudo_expansion_pct))[/code] deterministic pad chars onto
## the final mutable span; and wraps in [code]««...»»[/code] (U+00AB / U+00BB).
func pseudo_transform(s: String) -> String:
	if s.is_empty() or s.begins_with("[MISSING:"):
		return s
	var segments: Array[Dictionary] = []
	var matches: Array[RegExMatch] = _pseudo_re.search_all(s)
	var cursor: int = 0
	var l_mut: int = 0
	var last_mut_idx: int = -1

	for m in matches:
		var start_idx: int = m.get_start()
		var end_idx: int = m.get_end()
		if start_idx > cursor:
			var mut_slice: String = s.substr(cursor, start_idx - cursor)
			last_mut_idx = segments.size()
			l_mut += mut_slice.length()
			segments.append({"protected": false, "text": mut_slice})
		segments.append({"protected": true, "text": s.substr(start_idx, end_idx - start_idx)})
		cursor = end_idx

	if cursor < s.length():
		var tail_slice: String = s.substr(cursor)
		last_mut_idx = segments.size()
		l_mut += tail_slice.length()
		segments.append({"protected": false, "text": tail_slice})

	var pad_chars: int = maxi(1, int(ceil(float(l_mut) * _pseudo_expansion_pct - 1e-9))) if l_mut > 0 else 0
	var out_parts := PackedStringArray()
	out_parts.append(_PSEUDO_OPEN)
	for i in segments.size():
		var seg: Dictionary = segments[i]
		if bool(seg["protected"]):
			out_parts.append(str(seg["text"]))
		else:
			out_parts.append(_stress_ascii(str(seg["text"])))
			if i == last_mut_idx and pad_chars > 0:
				out_parts.append(_pseudo_pad(pad_chars))
	out_parts.append(_PSEUDO_CLOSE)
	return "".join(out_parts)


## Ready hook for Story 005 frozen quest brief re-rendering ([code]TR-quests-001[/code]).
## Preserves retained pre-rendered fallback fields when no Tier-2 quest overlay is installed.
func render_quest(quest_rec: Dictionary, _resolver: Callable = Callable()) -> Dictionary:
	var out: Dictionary = quest_rec.duplicate(true)
	var tid: String = str(quest_rec.get("template_id", ""))
	if tid.is_empty():
		return out
	var params: Dictionary = {}
	if quest_rec.get("params") is Dictionary:
		params = (quest_rec["params"] as Dictionary).duplicate()
	if _resolver.is_valid() and quest_rec.get("slots") is Dictionary:
		var resolved_slots: Variant = _resolver.call(quest_rec)
		if resolved_slots is Dictionary:
			for k in (resolved_slots as Dictionary):
				params[k] = (resolved_slots as Dictionary)[k]
	var ov_name: String = _lookup_overlay_field(_backing_locale(), "quest_templates", tid, "name")
	if not ov_name.is_empty():
		var nm: String = pseudo_transform(ov_name) if _active_locale == PSEUDO_LOCALE else ov_name
		out["name"] = substitute_tokens(nm, params)
	var ov_stake: String = _lookup_overlay_field(_backing_locale(), "quest_templates", tid, "stake_text")
	if not ov_stake.is_empty():
		var st: String = pseudo_transform(ov_stake) if _active_locale == PSEUDO_LOCALE else ov_stake
		out["stake_text"] = substitute_tokens(st, params)
	return out


## Ready hook for Story 005 World Chronicle & epitaph re-rendering.
## Resolves [code]text_key[/code]+[code]text_params[/code], then authored [code]data.id[/code]
## via [code]world_history[/code], falling back verbatim to retained [code]event_rec.text[/code].
func render_chronicle(event_rec: Dictionary, _resolver: Callable = Callable()) -> String:
	var text_key: String = str(event_rec.get("text_key", ""))
	if not text_key.is_empty():
		var raw_params: Variant = event_rec.get("text_params", {})
		var params: Dictionary = raw_params as Dictionary if raw_params is Dictionary else {}
		if _resolver.is_valid():
			var resolved: Variant = _resolver.call(params)
			if resolved is Dictionary:
				params = resolved as Dictionary
		return t(text_key, params)
	var data_v: Variant = event_rec.get("data", {})
	if data_v is Dictionary:
		var data_d: Dictionary = data_v as Dictionary
		var authored_id: String = str(data_d.get("id", ""))
		if not authored_id.is_empty():
			var resolved_hist: String = resolve_data("world_history", authored_id, "text", data_d, "vi")
			if not resolved_hist.begins_with("[MISSING:"):
				return resolved_hist
	return str(event_rec.get("text", ""))


# --- Internal Helpers ---------------------------------------------------------

func _backing_locale() -> String:
	return "en" if _active_locale == PSEUDO_LOCALE else _active_locale


func _profile_for(locale_code: String) -> Dictionary:
	if _profiles.has(locale_code) and _profiles[locale_code] is Dictionary:
		return _profiles[locale_code] as Dictionary
	if _profiles.has(_default_fallback) and _profiles[_default_fallback] is Dictionary:
		return _profiles[_default_fallback] as Dictionary
	return {}


func _ensure_catalog_loaded(locale_code: String) -> void:
	if locale_code.is_empty() or _attempted_catalogs.has(locale_code):
		return
	_attempted_catalogs[locale_code] = true
	if _catalog_dir.is_empty():
		return
	for ext in [".po", ".mo"]:
		var path: String = _catalog_dir.path_join(locale_code + ext)
		if FileAccess.file_exists(path) or ResourceLoader.exists(path):
			var loaded: Resource = ResourceLoader.load(path, "Translation", ResourceLoader.CACHE_MODE_IGNORE)
			if loaded is Translation:
				var tr_res: Translation = loaded as Translation
				if tr_res.locale.is_empty():
					tr_res.locale = locale_code
				_catalogs[locale_code] = tr_res
				_domain.add_translation(tr_res)
				return


func _resolve_ui_template(key: String, ctx: String) -> String:
	var backing: String = _backing_locale()
	_ensure_catalog_loaded(backing)
	var k_sn := StringName(key)
	var ctx_sn := StringName(ctx)

	var tr_eff: Translation = _catalogs.get(backing) as Translation
	if tr_eff != null and tr_eff.get_message(k_sn, ctx_sn) != &"":
		return String(_domain.translate(k_sn, ctx_sn))

	if backing != _default_fallback:
		_ensure_catalog_loaded(_default_fallback)
		var tr_fb: Translation = _catalogs.get(_default_fallback) as Translation
		if tr_fb != null:
			var fb_msg: StringName = tr_fb.get_message(k_sn, ctx_sn)
			if fb_msg != &"":
				return String(fb_msg)

	# Support translations attached directly to an injected domain in tests.
	var dom_msg: StringName = _domain.translate(k_sn, ctx_sn)
	if dom_msg != k_sn and dom_msg != &"":
		return String(dom_msg)

	var sentinel: String = "[MISSING:%s]" % (key if ctx.is_empty() else "%s|%s" % [ctx, key])
	_warn_missing_once(sentinel)
	return sentinel


func _resolve_ui_plural_template(key: String, plural_key: String, n: Variant, ctx: String) -> String:
	var backing: String = _backing_locale()
	_ensure_catalog_loaded(backing)
	var k_sn := StringName(key)
	var pk_sn := StringName(plural_key)
	var ctx_sn := StringName(ctx)

	var i_pl: int = plural_index(backing, n)
	var int_n: int = 1 if i_pl == 0 else 2
	var tr_eff: Translation = _catalogs.get(backing) as Translation
	if tr_eff != null and tr_eff.get_plural_message(k_sn, pk_sn, int_n, ctx_sn) != &"":
		return String(_domain.translate_plural(k_sn, pk_sn, int_n, ctx_sn))

	if backing != _default_fallback:
		_ensure_catalog_loaded(_default_fallback)
		var tr_fb: Translation = _catalogs.get(_default_fallback) as Translation
		if tr_fb != null:
			var fb_pl: int = plural_index(_default_fallback, n)
			var fb_n: int = 1 if fb_pl == 0 else 2
			var fb_msg: StringName = tr_fb.get_plural_message(k_sn, pk_sn, fb_n, ctx_sn)
			if fb_msg != &"":
				return String(fb_msg)

	var dom_msg: StringName = _domain.translate_plural(k_sn, pk_sn, int_n, ctx_sn)
	if dom_msg != k_sn and dom_msg != pk_sn and dom_msg != &"":
		return String(dom_msg)

	var sentinel: String = "[MISSING:%s]" % (key if ctx.is_empty() else "%s|%s" % [ctx, key])
	_warn_missing_once(sentinel)
	return sentinel


func _lookup_overlay_field(locale_code: String, domain: String, record_id: String, field: String) -> String:
	var records: Dictionary = _load_overlay_domain(locale_code, domain)
	if records.is_empty() or not records.has(record_id):
		return ""
	var rec: Variant = records[record_id]
	if not (rec is Dictionary):
		return ""
	return _non_empty_str((rec as Dictionary).get(field))


func _load_overlay_domain(locale_code: String, domain: String) -> Dictionary:
	if locale_code.is_empty() or domain.is_empty() or _overlay_root.is_empty():
		return {}
	if not _overlay_cache.has(locale_code):
		_overlay_cache[locale_code] = {}
	var loc_map: Dictionary = _overlay_cache[locale_code] as Dictionary
	if loc_map.has(domain):
		return loc_map[domain] as Dictionary

	var path: String = _overlay_root.path_join(locale_code).path_join(domain + ".json")
	var records: Dictionary = {}
	if FileAccess.file_exists(path):
		var raw: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			var pd: Dictionary = parsed as Dictionary
			var sv: Variant = pd.get("schema_version")
			if DataRegistry.is_json_int(sv) and float(sv) >= 1.0 and pd.get("records") is Dictionary:
				records = pd["records"] as Dictionary
			else:
				push_warning("Loc: invalid Tier-2 overlay schema at %s" % path)
		else:
			push_warning("Loc: failed to parse Tier-2 overlay JSON at %s" % path)
	loc_map[domain] = records
	return records


func _warn_missing_once(sentinel: String) -> void:
	if _warned_missing.has(sentinel):
		return
	_warned_missing[sentinel] = true
	push_warning("Loc: missing translation %s (locale=%s)" % [sentinel, _active_locale])


static func _non_empty_str(v: Variant) -> String:
	if v == null or not (v is String):
		return ""
	return v as String


static func _stress_ascii(text: String) -> String:
	if text.is_empty():
		return ""
	var parts := PackedStringArray()
	parts.resize(text.length())
	for i in text.length():
		var ch: String = text[i]
		parts[i] = str(_PSEUDO_CHAR_MAP.get(ch, ch))
	return "".join(parts)


static func _pseudo_pad(count: int) -> String:
	var parts := PackedStringArray()
	parts.resize(count)
	var cycle_len: int = _PSEUDO_PAD_CYCLE.length()
	for i in count:
		parts[i] = _PSEUDO_PAD_CYCLE[i % cycle_len]
	return "".join(parts)
