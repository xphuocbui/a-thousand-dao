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
	"a": "ậ",
	"A": "Ậ",
	"e": "ệ",
	"E": "Ệ",
	"i": "ỉ",
	"I": "Ỉ",
	"o": "ộ",
	"O": "Ộ",
	"u": "ự",
	"U": "Ự",
	"d": "đ",
	"D": "Đ",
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
var _is_default_domain: bool = false
var _catalog_dir: String = DEFAULT_CATALOG_DIR
var _overlay_root: String = DEFAULT_OVERLAY_ROOT
var _catalogs: Dictionary = {}  # locale_code -> Translation
var _attempted_catalogs: Dictionary = {}  # locale_code -> true
var _overlay_cache: Dictionary = {}  # locale_code -> { domain -> records_dict }
var _overlay_doc_cache: Dictionary = {}  # locale_code -> { domain -> full_doc_dict }
var _merged_doc_cache: Dictionary = {}  # locale_code -> { domain -> merged_doc_dict }
var _warned_missing: Dictionary = {}  # sentinel -> true
var _token_re: RegEx = null
var _pseudo_re: RegEx = null
var _extract_tpl_re_cache: Dictionary = {}  # template_str -> {re: RegEx, names: Array[String]}
var _gd: GameData = null
static var _fallback_realm_ids: PackedStringArray = PackedStringArray()
static var _fallback_gp_doc: Dictionary = {}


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
	_gd = gd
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
	_is_default_domain = (domain == null)
	_domain.set_enabled(true)
	_token_re = RegEx.new()
	_token_re.compile("\\{([A-Za-z0-9_]+)\\}")
	_pseudo_re = RegEx.new()
	(
		_pseudo_re
		. compile(
			"(\\{[A-Za-z0-9_]+\\}|\\[\\[[^\\[\\]\\|\\n]+\\]\\]|\\[\\[[^\\[\\]\\|\\n]+\\||\\]\\]|\\[/?[A-Za-z][^\\[\\]\\n]*\\])"
		)
	)
	_active_locale = _default_fallback
	fmt = LocaleFormat.new(_cfg, self, gd)
	fmt.set_locale(_active_locale)
	_ensure_catalog_loaded(_default_fallback)
	_domain.set_locale_override(_backing_locale())
	if _is_default_domain:
		GameQuery.register_l10n_provider(self)


## Binds a [GameData] instance onto [member fmt] for stat, grade, element, and glossary lookups.
func bind_game_data(gd: GameData) -> void:
	_gd = gd
	if fmt != null:
		fmt.bind_game_data(gd)


## Returns the currently active locale code (including [code]"en_PSEUDO"[/code] when active).
func active_locale() -> String:
	return _active_locale


## Returns the configured enabled locales from [code]l10n_config.json[/code]; appends
## [code]"en_PSEUDO"[/code] when [param include_dev] is true.
func enabled_locales(include_dev: bool = false) -> PackedStringArray:
	var out: PackedStringArray = _enabled.duplicate()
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
	var code: String = (
		locale_code
		if not locale_code.is_empty()
		else (tr_res.locale if not tr_res.locale.is_empty() else _default_fallback)
	)
	if tr_res.locale.is_empty():
		tr_res.locale = code
	if _catalogs.get(code) is Translation:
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


const _MAX_CACHED_OVERLAY_LOCALES: int = 4


## Clears the lazy Tier-2 overlay caches (normally retained per locale across [method set_locale]
## switches to avoid re-parsing large JSON overlays such as [code]world_history.json[/code]).
func clear_overlay_cache() -> void:
	_overlay_cache.clear()
	_overlay_doc_cache.clear()
	_merged_doc_cache.clear()


## Switches the active locale, clamping unsupported codes to [code]default_fallback_locale[/code],
## updating the [TranslationDomain], preserving locale-keyed lazy Tier-2 overlay caches (< 50 ms),
## rebinding [member fmt], and emitting [signal locale_changed].
func set_locale(locale: String) -> String:
	var req: String = locale.strip_edges()
	_active_locale = req if (req == PSEUDO_LOCALE or _enabled.has(req)) else _default_fallback
	var backing: String = _backing_locale()
	_ensure_catalog_loaded(_default_fallback)
	_ensure_catalog_loaded(backing)
	_domain.set_locale_override(backing)
	if fmt != null:
		fmt.set_locale(_active_locale)
	if _is_default_domain:
		GameQuery.register_l10n_provider(self)
	locale_changed.emit(_active_locale)
	return _active_locale


## Computes the float-safe Gettext plural index for [param locale] and [param n] (Formula F1).
## Reads [code]nplurals[/code] from [code]l10n_config.json:locale_profiles[/code] (zero 2-branch
## locale switches): returns [code]0[/code] for [code]nplurals == 1[/code] locales and
## [code]0 if is_equal_approx(absf(float(n)), 1.0) else 1[/code] for 2-form locales so float
## counts like [code]1.4[/code] select English plural ([code]"1.4 seasons away"[/code]).
func plural_index(locale: String, n: Variant) -> int:
	var code: String = "en" if locale == PSEUDO_LOCALE else locale
	if int(_profile_for(code).get("nplurals", 2)) <= 1:
		return 0
	return 0 if is_equal_approx(absf(float(n)), 1.0) else 1


## Returns true if [param key] (with optional [param ctx]) exists in the active or fallback Tier-1 catalog.
func has_key(key: String, ctx: String = "") -> bool:
	if key.is_empty():
		return false
	var backing: String = _backing_locale()
	var k_sn := StringName(key)
	var ctx_sn := StringName(ctx)
	for code in [backing] if backing == _default_fallback else [backing, _default_fallback]:
		var tr_cat: Translation = _catalogs.get(code) as Translation
		if tr_cat != null and tr_cat.get_message(k_sn, ctx_sn) != &"":
			return true
	return false


## Resolves a Tier-1 UI catalog key with optional [param ctx] ([code]msgctxt[/code]) and single-pass
## non-recursive [code]{token}[/code] substitution (Formula F1).
## Under [code]en_PSEUDO[/code], applies Formula F3 transform to the English template before token
## substitution so dynamic values stay unmangled. Emits [code]"[MISSING:<key>]"[/code] or
## [code]"[MISSING:<ctx>|<key>]"[/code] on unresolved keys.
func t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	return "" if key.is_empty() else _finalize_ui_tpl(_resolve_ui_template(key, ctx), params)


## Resolves a pluralized Tier-1 UI catalog key with float-safe [method plural_index], optional
## [param ctx], and single-pass non-recursive [code]{token}[/code] substitution (Formula F1).
func tn(key: String, plural_key: String, n: Variant, params: Dictionary = {}, ctx: String = "") -> String:
	return "" if key.is_empty() else _finalize_ui_tpl(_resolve_ui_plural_template(key, plural_key, n, ctx), params)


func _finalize_ui_tpl(tpl: String, params: Dictionary) -> String:
	if tpl.begins_with("[MISSING:"):
		return tpl
	return substitute_tokens(pseudo_transform(tpl) if _active_locale == PSEUDO_LOCALE else tpl, params)


## Resolves a Tier-2 bulk data field via the lazy JSON sidecar cache strictly following Formula F1's
## 6-step fallback chain (never touching [DataRegistry] or [code]data.bin[/code]):
## 1. [code]Overlay[L_eff][domain][record_id][field][/code]
## 2. [code]base_rec[field + "_" + L_eff][/code]
## 3. [code]base_rec[field][/code] when [code]L_eff == base_locale[/code]
## 4. [code]Overlay[default_fallback][domain][record_id][field][/code]
## 5. [code]base_rec[field][/code] ONLY when [code]not strict_missing_markers[/code]
## 6. [code]"[MISSING:<domain>.<record_id>.<field>]"[/code]
func resolve_data(
	domain: String, record_id: String, field: String, base_rec: Dictionary = {}, base_locale: String = "vi"
) -> String:
	var is_pseudo: bool = _active_locale == PSEUDO_LOCALE
	var l_eff: String = "en" if is_pseudo else _active_locale
	var hit: String = _lookup_overlay_field(l_eff, domain, record_id, field)
	if hit.is_empty():
		hit = _non_empty_str(base_rec.get("%s_%s" % [field, l_eff]))
	if hit.is_empty() and l_eff == base_locale:
		hit = _non_empty_str(base_rec.get(field))
	if hit.is_empty() and l_eff != _default_fallback:
		hit = _lookup_overlay_field(_default_fallback, domain, record_id, field)
	if hit.is_empty() and not _strict_missing:
		hit = _non_empty_str(base_rec.get(field))
	if not hit.is_empty():
		return pseudo_transform(hit) if is_pseudo else hit
	var sentinel: String = "[MISSING:%s.%s.%s]" % [domain, record_id, field]
	_warn_missing_once(sentinel)
	return sentinel


## Resolves an optional Tier-2 overlay field ([code]domain[/code], [code]record_id[/code],
## [code]field[/code]) via the lazy JSON sidecar cache, falling back to
## [code]default_fallback_locale[/code] and applying [method pseudo_transform] under
## [code]en_PSEUDO[/code]. Returns [code]""[/code] silently (never emitting a
## [code][MISSING:...][/code] sentinel or warning) when the record or field is legitimately
## absent (e.g., procedural items, tier records, or basic attacks without provenance lore).
func resolve_optional_data(domain: String, record_id: String, field: String) -> String:
	if domain.is_empty() or record_id.is_empty() or field.is_empty():
		return ""
	var is_pseudo: bool = _active_locale == PSEUDO_LOCALE
	var l_eff: String = "en" if is_pseudo else _active_locale
	var hit: String = _lookup_overlay_field(l_eff, domain, record_id, field)
	if hit.is_empty() and l_eff != _default_fallback:
		hit = _lookup_overlay_field(_default_fallback, domain, record_id, field)
	if hit.is_empty():
		return ""
	return pseudo_transform(hit) if is_pseudo else hit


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


func _realm_ids() -> PackedStringArray:
	if _gd != null:
		var out := _extract_ids(_gd.realms())
		if not out.is_empty():
			return out
	if _fallback_realm_ids.is_empty():
		var raw_doc: Variant = DataRegistry.new().load_json_file("res://assets/data/cultivation_realms.json")
		if raw_doc is Dictionary:
			_fallback_realm_ids = _extract_ids(Array((raw_doc as Dictionary).get("realms", [])))
	return _fallback_realm_ids


static func _extract_ids(arr: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for raw_r in arr:
		if raw_r is Dictionary:
			var rid: String = str((raw_r as Dictionary).get("id", ""))
			if not rid.is_empty():
				out.append(rid)
	return out


## Returns the lazy-cached full Tier-2 overlay JSON document for [param domain] in the active
## backing locale (falling back to [code]default_fallback_locale[/code] when absent).
## For [code]npc_dialogue_lines[/code], performs a per-entry fallback merge so partial locales
## (e.g. [code]zh_CN[/code] Beta) retain fallback cast voices, verb/tone lines, and reactive
## flag/bond/rumour entries instead of dropping missing entries silently.
func load_overlay_document(domain: String, locale_override: String = "") -> Dictionary:
	var loc_code: String = locale_override if not locale_override.is_empty() else _backing_locale()
	var doc: Dictionary = _load_overlay_doc(loc_code, domain)
	if doc.is_empty() and loc_code != _default_fallback:
		return _load_overlay_doc(_default_fallback, domain)
	if domain == "npc_dialogue_lines" and not doc.is_empty() and loc_code != _default_fallback:
		return _load_merged_dialogue_doc(loc_code, doc)
	return doc


func _load_merged_dialogue_doc(loc_code: String, primary: Dictionary) -> Dictionary:
	if _merged_doc_cache.has(loc_code):
		var loc_map: Dictionary = _merged_doc_cache[loc_code] as Dictionary
		if loc_map.has("npc_dialogue_lines"):
			return loc_map["npc_dialogue_lines"] as Dictionary
	var fallback: Dictionary = _load_overlay_doc(_default_fallback, "npc_dialogue_lines")
	var merged: Dictionary = primary if fallback.is_empty() else _merge_dialogue_overlay_doc(primary, fallback)
	if not _merged_doc_cache.has(loc_code):
		_merged_doc_cache[loc_code] = {}
	(_merged_doc_cache[loc_code] as Dictionary)["npc_dialogue_lines"] = merged
	return merged


static func _merge_dialogue_overlay_doc(primary: Dictionary, fallback: Dictionary) -> Dictionary:
	var out: Dictionary = primary.duplicate(false)
	for dict_key in ["tone_by_trait", "address_table", "default_tokens", "person_lines", "lines", "records"]:
		var fb_v: Variant = fallback.get(dict_key)
		if not (fb_v is Dictionary):
			continue
		var pr_v: Variant = out.get(dict_key)
		if pr_v is Dictionary:
			out[dict_key] = _merge_dict_missing(pr_v as Dictionary, fb_v as Dictionary)
		else:
			out[dict_key] = fb_v
	for list_key in ["world_flag_lines", "bond_lines", "regional_rumours"]:
		var fb_list: Variant = fallback.get(list_key)
		if not (fb_list is Array):
			continue
		var pr_list: Variant = out.get(list_key)
		if pr_list is Array:
			out[list_key] = _merge_id_list_missing(pr_list as Array, fb_list as Array)
		else:
			out[list_key] = fb_list
	if _non_empty_str(out.get("fallback_empty")).is_empty():
		var fb_empty: String = _non_empty_str(fallback.get("fallback_empty"))
		if not fb_empty.is_empty():
			out["fallback_empty"] = fb_empty
	return out


static func _merge_dict_missing(primary: Dictionary, fallback: Dictionary) -> Dictionary:
	var out: Dictionary = primary.duplicate(false)
	for k in fallback.keys():
		var fb_v: Variant = fallback[k]
		if not out.has(k):
			out[k] = fb_v
			continue
		var pr_v: Variant = out[k]
		if pr_v is Dictionary and fb_v is Dictionary:
			out[k] = _merge_dict_missing(pr_v as Dictionary, fb_v as Dictionary)
		elif pr_v is Array and (pr_v as Array).is_empty() and fb_v is Array and not (fb_v as Array).is_empty():
			out[k] = fb_v
		elif pr_v is String and (pr_v as String).is_empty() and fb_v is String and not (fb_v as String).is_empty():
			out[k] = fb_v
	return out


static func _merge_id_list_missing(primary_arr: Array, fallback_arr: Array) -> Array:
	if fallback_arr.is_empty():
		return primary_arr
	if primary_arr.is_empty():
		return fallback_arr
	var seen: Dictionary = {}
	for item in primary_arr:
		if item is Dictionary:
			var iid: String = str((item as Dictionary).get("id", ""))
			if not iid.is_empty():
				seen[iid] = true
	var merged: Array = primary_arr.duplicate(false)
	for item in fallback_arr:
		if item is Dictionary:
			var iid: String = str((item as Dictionary).get("id", ""))
			if iid.is_empty() or not seen.has(iid):
				merged.append(item)
	return merged


## Builds pure-data [param locale_opts] for [method DialogueVoice.pick_line] in the active locale
## (keeping [code]src/gameplay/[/code] strictly free of [Loc] imports per ADR-0006 Decision 4).
func dialogue_locale_opts(chronicle_param_resolver: Callable = Callable()) -> Dictionary:
	var prof: Dictionary = _profile_for(_backing_locale())
	var doc: Dictionary = load_overlay_document("npc_dialogue_lines")
	return {
		"locale": _active_locale,
		"address_mode": str(prof.get("address_mode", doc.get("address_mode", "relational"))),
		"default_tokens": Dictionary(doc.get("default_tokens", {})),
		"fallback_empty": str(doc.get("fallback_empty", "")),
		"history_resolver": func(ev: Dictionary) -> String: return render_chronicle(ev, chronicle_param_resolver),
		"realm_resolver": func(realm_idx: int, _stage: int) -> String: return _realm_display_name(realm_idx),
	}


## Multi-stage frozen quest brief re-renderer ([code]TR-quests-001[/code], AC-L10N-14).
## Re-renders quest title, stake text, offer text ([code]offer_variant_idx[/code]), every stage's
## title and body ([code]stages[i].text_variant_idx[/code]), and [code]source_fact[/code] in the
## active locale while keeping bound entity IDs, deadline, stage index, and reward budgets bitwise
## identical. Legacy pre-#34 saves (no [code]template_id[/code]) and retired templates return their
## retained fallback strings cleanly with zero errors.
func render_quest(quest_rec: Dictionary, resolver: Callable = Callable()) -> Dictionary:
	var out: Dictionary = quest_rec.duplicate(true)
	var is_pseudo: bool = _active_locale == PSEUDO_LOCALE
	var backing: String = _backing_locale()
	var plan_ref: Dictionary = out["plan"] as Dictionary if out.get("plan") is Dictionary else {}
	var raw_offer_idx: Variant = out.get("offer_variant_idx", plan_ref.get("offer_variant_idx", 0))
	var offer_idx: int = int(raw_offer_idx) if (raw_offer_idx is int or raw_offer_idx is float) else 0
	if out.has("offer_variant_idx"):
		out["offer_variant_idx"] = offer_idx
	if plan_ref.has("offer_variant_idx"):
		plan_ref["offer_variant_idx"] = offer_idx
	if out.get("source_fact") is Dictionary and not (out["source_fact"] as Dictionary).is_empty():
		var sf: Dictionary = out["source_fact"] as Dictionary
		var sf_text: String = render_chronicle(sf)
		if not sf_text.is_empty():
			sf["text"] = sf_text
		if plan_ref.get("source_fact") is Dictionary:
			(plan_ref["source_fact"] as Dictionary)["text"] = sf_text
	var base_q_params: Dictionary = (
		Dictionary(out.get("params", plan_ref.get("params", {})))
		if (out.get("params") is Dictionary or plan_ref.get("params") is Dictionary)
		else {}
	)
	var nk: String = str(out.get("name_key", plan_ref.get("name_key", ""))).strip_edges()
	if not nk.is_empty() and has_key(nk):
		var np: Dictionary = (
			Dictionary(out.get("name_params", plan_ref.get("name_params", {})))
			if (out.get("name_params") is Dictionary or plan_ref.get("name_params") is Dictionary)
			else base_q_params
		)
		if np.is_empty():
			np = base_q_params
		var rendered_n: String = t(nk, np)
		out["name"] = rendered_n
		if not plan_ref.is_empty():
			plan_ref["name"] = rendered_n
	var sk: String = str(out.get("stake_text_key", plan_ref.get("stake_text_key", ""))).strip_edges()
	if not sk.is_empty() and has_key(sk):
		var sp: Dictionary = (
			Dictionary(out.get("stake_text_params", plan_ref.get("stake_text_params", {})))
			if (out.get("stake_text_params") is Dictionary or plan_ref.get("stake_text_params") is Dictionary)
			else base_q_params
		)
		if sp.is_empty():
			sp = base_q_params
		var rendered_s: String = t(sk, sp)
		out["stake_text"] = rendered_s
		if not plan_ref.is_empty():
			plan_ref["stake_text"] = rendered_s
	var ok_k: String = str(out.get("offer_text_key", plan_ref.get("offer_text_key", out.get("text_key", "")))).strip_edges()
	if not ok_k.is_empty() and has_key(ok_k):
		var op: Dictionary = (
			Dictionary(out.get("offer_text_params", plan_ref.get("offer_text_params", {})))
			if (out.get("offer_text_params") is Dictionary or plan_ref.get("offer_text_params") is Dictionary)
			else {}
		)
		if op.is_empty():
			op = (
				Dictionary(out.get("text_params", plan_ref.get("text_params", {})))
				if (out.get("text_params") is Dictionary or plan_ref.get("text_params") is Dictionary)
				else base_q_params
			)
		if op.is_empty():
			op = base_q_params
		var rendered_o: String = t(ok_k, op)
		out["offer_text"] = [rendered_o]
		if not plan_ref.is_empty():
			plan_ref["offer_text"] = [rendered_o]
	var tid: String = str(out.get("template_id", plan_ref.get("template_id", "")))
	if tid.is_empty():
		return out
	var tpl_ov: Dictionary = _lookup_overlay_record(backing, "quest_templates", tid)
	if tpl_ov.is_empty() and backing != _default_fallback:
		tpl_ov = _lookup_overlay_record(_default_fallback, "quest_templates", tid)
	if tpl_ov.is_empty():
		return out
	var subs: Dictionary = _build_quest_subs(out, resolver)
	for field in ["name", "stake_text"]:
		var rendered: String = _render_tpl(_non_empty_str(tpl_ov.get(field)), subs, is_pseudo)
		if not rendered.is_empty():
			out[field] = rendered
			if field == "name":
				subs["name"] = rendered
			if not plan_ref.is_empty():
				plan_ref[field] = rendered
	var ov_offers_v: Variant = tpl_ov.get("offer_text", [])
	if ov_offers_v is Array and not (ov_offers_v as Array).is_empty():
		var ov_offers: Array = ov_offers_v as Array
		var of_rendered: String = _render_tpl(
			_non_empty_str(ov_offers[clampi(offer_idx, 0, ov_offers.size() - 1)]), subs, is_pseudo
		)
		if not of_rendered.is_empty():
			out["offer_text"] = [of_rendered] if out.get("offer_text") is Array else of_rendered
			if not plan_ref.is_empty():
				plan_ref["offer_text"] = of_rendered
	var ov_stages_v: Variant = tpl_ov.get("stages", [])
	if ov_stages_v is Array and not (ov_stages_v as Array).is_empty():
		var ov_stages: Array = ov_stages_v as Array
		if plan_ref.get("stages") is Array:
			_apply_quest_stages(plan_ref["stages"] as Array, ov_stages, subs, is_pseudo)
		if out.get("stages") is Array:
			_apply_quest_stages(out["stages"] as Array, ov_stages, subs, is_pseudo)
		if out.get("stage_1") is Dictionary and not (out["stage_1"] as Dictionary).is_empty():
			_apply_single_quest_stage(out["stage_1"] as Dictionary, ov_stages, 0, subs, is_pseudo)
		if out.get("current_stage") is Dictionary and not (out["current_stage"] as Dictionary).is_empty():
			_apply_single_quest_stage(
				out["current_stage"] as Dictionary,
				ov_stages,
				clampi(int(out.get("stage", 1)) - 1, 0, ov_stages.size() - 1),
				subs,
				is_pseudo
			)
	return out


func _render_tpl(raw: String, subs: Dictionary, is_pseudo: bool) -> String:
	return "" if raw.is_empty() else substitute_tokens(pseudo_transform(raw) if is_pseudo else raw, subs)


## World Chronicle & epitaph re-renderer (W10, AC-L10N-14).
## Resolution order:
## 1. Runtime W10 [code](text_key, text_params)[/code] (top-level or inside [code]data[/code]) via
##    Tier-1 [code].po[/code] or Tier-2 [code]world_generation[/code] overlay;
## 2. Scripted World Events ([code]data.scripted_event_id[/code]) via Tier-2
##    [code]world_scripted_events[/code] overlay;
## 3. Cast Life Events ([code]data.cast_life[/code]) via Tier-2 [code]cast_life_events[/code]
##    overlay (handling [code]arrival.*[/code], [code]courtship.*[/code], and tokenized
##    [code]scenario.*[/code] templates cleanly across all locales);
## 4. Authored [code]world_history.json[/code] event by [code]event.data.id[/code] (resolving
##    [code]world_history[/code] overlay, [code]data.text_en[/code], or [code]event.text[/code]);
## 5. Legacy pre-#34 event fallback returning [code]event_rec.text[/code] verbatim.
func render_chronicle(event_rec: Dictionary, resolver: Callable = Callable()) -> String:
	var data_v: Variant = event_rec.get("data", {})
	var data_d: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
	var is_pseudo: bool = _active_locale == PSEUDO_LOCALE
	var backing: String = _backing_locale()
	var text_key: String = str(event_rec.get("text_key", data_d.get("text_key", ""))).strip_edges()
	if not text_key.is_empty():
		var raw_params_v: Variant = event_rec.get("text_params", data_d.get("text_params", {}))
		var params: Dictionary = _enrich_chronicle_params(
			raw_params_v as Dictionary if raw_params_v is Dictionary else {}, resolver
		)
		if text_key == "history.tie_end" or text_key == "history.tie_end_part":
			if params.has("reason"):
				var raw_r: String = str(params.get("reason", "")).strip_edges().to_lower()
				if raw_r != "":
					if text_key == "history.tie_end":
						var spec_k: String = "history.tie_end." + raw_r
						if not _try_ui_template(spec_k, "").is_empty():
							text_key = spec_k
					var r_tpl: String = _try_ui_template("history.tie_end_reason." + raw_r, "")
					if not r_tpl.is_empty():
						params["reason"] = r_tpl
			if params.has("part"):
				var raw_pt: String = str(params.get("part", "")).strip_edges().to_lower()
				var colon_i: int = raw_pt.find(":")
				if colon_i >= 0:
					raw_pt = raw_pt.substr(0, colon_i)
				if raw_pt != "":
					var pt_tpl: String = _try_ui_template("history.tie_part." + raw_pt, "")
					if not pt_tpl.is_empty():
						params["part"] = pt_tpl
		var tpl: String = _try_ui_template(text_key, "")
		if tpl.is_empty():
			tpl = _lookup_world_gen_text(backing, text_key)
			if tpl.is_empty() and backing != _default_fallback:
				tpl = _lookup_world_gen_text(_default_fallback, text_key)
		if not tpl.is_empty():
			var rendered_main: String = _render_tpl(tpl, params, is_pseudo)
			var raw_suffixes: Variant = event_rec.get(
				"text_suffixes",
				data_d.get(
					"text_suffixes",
					event_rec.get("text_suffix_keys", data_d.get("text_suffix_keys", []))
				)
			)
			if raw_suffixes is Array and not (raw_suffixes as Array).is_empty():
				var parts := PackedStringArray([rendered_main])
				for raw_s in raw_suffixes as Array:
					var skey: String = ""
					var sparams: Dictionary = params
					if raw_s is String:
						skey = str(raw_s).strip_edges()
					elif raw_s is Dictionary:
						var sd: Dictionary = raw_s as Dictionary
						skey = str(sd.get("key", "")).strip_edges()
						var sp_v: Variant = sd.get("params", null)
						if sp_v is Dictionary:
							sparams = _enrich_chronicle_params(sp_v as Dictionary, resolver)
					if skey.is_empty():
						continue
					var stpl: String = _try_ui_template(skey, "")
					if stpl.is_empty():
						stpl = _lookup_world_gen_text(backing, skey)
						if stpl.is_empty() and backing != _default_fallback:
							stpl = _lookup_world_gen_text(_default_fallback, skey)
					if not stpl.is_empty():
						var s_out: String = _render_tpl(stpl, sparams, is_pseudo)
						if not s_out.is_empty():
							parts.append(s_out)
				return " ".join(parts)
			return rendered_main
	# 1b. Event Engine authored hook / template / story chronicle logs (P2-2)
	var l10n_domain: String = str(event_rec.get("l10n_domain", data_d.get("l10n_domain", ""))).strip_edges()
	var l10n_id: String = str(event_rec.get("l10n_id", data_d.get("l10n_id", ""))).strip_edges()
	var l10n_field: String = str(event_rec.get("l10n_field", data_d.get("l10n_field", ""))).strip_edges()
	if not l10n_domain.is_empty() and not l10n_id.is_empty() and not l10n_field.is_empty():
		var ev_l10n_rendered: String = _render_event_l10n_chronicle(
			event_rec, data_d, l10n_domain, l10n_id, l10n_field, backing, is_pseudo, resolver
		)
		if not ev_l10n_rendered.is_empty():
			return ev_l10n_rendered
	# 2. Scripted World Events overlay (world_scripted_events)
	var swe_ev_id: String = str(data_d.get("scripted_event_id", "")).strip_edges()
	if not swe_ev_id.is_empty():
		var swe_rendered: String = _render_swe_chronicle(event_rec, data_d, swe_ev_id, backing, is_pseudo)
		if not swe_rendered.is_empty():
			return swe_rendered
	# 3. Cast Life Events overlay (cast_life_events)
	if bool(data_d.get("cast_life", false)):
		var cl_rendered: String = _render_cast_life_chronicle(event_rec, data_d, backing, is_pseudo, resolver)
		if not cl_rendered.is_empty():
			return cl_rendered
	# 4. Authored world_history.json event
	var authored_id: String = str(data_d.get("id", "")).strip_edges()
	if not authored_id.is_empty():
		var base_hist: Dictionary = data_d.duplicate()
		var raw_ev_txt: String = str(event_rec.get("text", ""))
		if not raw_ev_txt.is_empty():
			if not base_hist.has("text"):
				base_hist["text"] = raw_ev_txt
			if not base_hist.has("text_vi"):
				base_hist["text_vi"] = raw_ev_txt
		var resolved_hist: String = resolve_data("world_history", authored_id, "text", base_hist, "vi")
		if not resolved_hist.begins_with("[MISSING:"):
			return resolved_hist
	return str(event_rec.get("text", ""))


## Re-renders an Event Engine chronicle entry's consequence narration ([code]data.narration[/code])
## in the active locale when [code]l10n_domain[/code], [code]l10n_id[/code], [code]l10n_choice_idx[/code],
## and [code]l10n_outcome[/code] are persisted on the entry, falling back to stored [code]data.narration[/code] (P2-2).
func render_chronicle_narration(event_rec: Dictionary, resolver: Callable = Callable()) -> String:
	var data_v: Variant = event_rec.get("data", {})
	var data_d: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
	var stored: String = str(data_d.get("narration", ""))
	var l10n_domain: String = str(event_rec.get("l10n_domain", data_d.get("l10n_domain", ""))).strip_edges()
	var l10n_id: String = str(event_rec.get("l10n_id", data_d.get("l10n_id", ""))).strip_edges()
	var raw_ci: Variant = event_rec.get("l10n_choice_idx", data_d.get("l10n_choice_idx", -1))
	var ch_idx: int = int(raw_ci) if (raw_ci is int or raw_ci is float) else -1
	var outcome: String = str(event_rec.get("l10n_outcome", data_d.get("l10n_outcome", ""))).strip_edges()
	if l10n_domain.is_empty() or l10n_id.is_empty() or ch_idx < 0 or outcome.is_empty():
		return stored
	var is_pseudo: bool = _active_locale == PSEUDO_LOCALE
	var backing: String = _backing_locale()
	var tpl: String = _lookup_event_choice_outcome_text(backing, l10n_domain, l10n_id, ch_idx, outcome)
	if tpl.is_empty() and backing != _default_fallback:
		tpl = _lookup_event_choice_outcome_text(_default_fallback, l10n_domain, l10n_id, ch_idx, outcome)
	if tpl.is_empty():
		return stored
	var subs: Dictionary = _prepare_event_l10n_subs(event_rec, data_d, l10n_domain, l10n_id, backing, resolver)
	var rendered: String = _render_tpl(tpl, subs, is_pseudo)
	return rendered if not rendered.is_empty() else stored


func _render_event_l10n_chronicle(
	event_rec: Dictionary,
	data_d: Dictionary,
	l10n_domain: String,
	l10n_id: String,
	l10n_field: String,
	backing: String,
	is_pseudo: bool,
	resolver: Callable
) -> String:
	var raw_var: Variant = event_rec.get("l10n_variant", data_d.get("l10n_variant", 0))
	var var_idx: int = int(raw_var) if (raw_var is int or raw_var is float) else 0
	var tpl: String = _lookup_event_l10n_field(backing, l10n_domain, l10n_id, l10n_field, var_idx)
	if tpl.is_empty() and backing != _default_fallback:
		tpl = _lookup_event_l10n_field(_default_fallback, l10n_domain, l10n_id, l10n_field, var_idx)
	if tpl.is_empty():
		return ""
	var subs: Dictionary = _prepare_event_l10n_subs(event_rec, data_d, l10n_domain, l10n_id, backing, resolver)
	return _render_tpl(tpl, subs, is_pseudo)


func _lookup_event_l10n_field(
	locale_code: String, domain: String, rec_id: String, field: String, variant_idx: int
) -> String:
	var rec: Dictionary = _lookup_overlay_record(locale_code, domain, rec_id)
	if rec.is_empty() or not rec.has(field):
		return ""
	return _extract_l10n_text_variant(rec.get(field), variant_idx)


func _lookup_event_choice_outcome_text(
	locale_code: String, domain: String, rec_id: String, choice_idx: int, outcome: String
) -> String:
	var rec: Dictionary = _lookup_overlay_record(locale_code, domain, rec_id)
	if rec.is_empty():
		return ""
	var ch_v: Variant = rec.get("choices", null)
	if not (ch_v is Array):
		return ""
	var ch_arr: Array = ch_v as Array
	if choice_idx < 0 or choice_idx >= ch_arr.size() or not (ch_arr[choice_idx] is Dictionary):
		return ""
	var ch_d: Dictionary = ch_arr[choice_idx] as Dictionary
	var out_v: Variant = ch_d.get(outcome, null)
	if not (out_v is Dictionary) and outcome != "success":
		out_v = ch_d.get("success", null)
	if not (out_v is Dictionary):
		return ""
	return _extract_l10n_text_variant((out_v as Dictionary).get("text", ""), 0)


static func _extract_l10n_text_variant(raw_v: Variant, variant_idx: int) -> String:
	if raw_v is String:
		return raw_v as String
	if raw_v is Array:
		var arr: Array = raw_v as Array
		if arr.is_empty():
			return ""
		return _non_empty_str(arr[clampi(variant_idx, 0, arr.size() - 1)])
	return ""


func _prepare_event_l10n_subs(
	event_rec: Dictionary,
	data_d: Dictionary,
	l10n_domain: String,
	l10n_id: String,
	backing: String,
	resolver: Callable
) -> Dictionary:
	var raw_subs_v: Variant = event_rec.get("l10n_subs", data_d.get("l10n_subs", {}))
	var subs: Dictionary = (raw_subs_v as Dictionary).duplicate(true) if raw_subs_v is Dictionary else {}
	if l10n_domain == "events_stories":
		var sid: String = str(data_d.get("story_id", l10n_id)).strip_edges()
		if not sid.is_empty():
			var st_nm: String = _lookup_overlay_field(backing, "events_stories", sid, "name")
			if st_nm.is_empty() and backing != _default_fallback:
				st_nm = _lookup_overlay_field(_default_fallback, "events_stories", sid, "name")
			if not st_nm.is_empty():
				subs["story_name"] = st_nm
	if resolver.is_valid():
		var resolved: Variant = resolver.call(subs)
		if resolved is Dictionary:
			subs.merge(resolved as Dictionary, true)
	return subs


func _render_swe_chronicle(
	event_rec: Dictionary, data_d: Dictionary, swe_ev_id: String, backing: String, is_pseudo: bool
) -> String:
	var candidates: PackedStringArray = PackedStringArray()
	var data_id: String = str(data_d.get("id", "")).strip_edges()
	if not data_id.is_empty():
		candidates.append(data_id)
	var branch_id: String = str(data_d.get("branch_id", "")).strip_edges()
	if not branch_id.is_empty():
		var synth: String = "SWE-%s-%s" % [swe_ev_id, branch_id]
		if not candidates.has(synth):
			candidates.append(synth)
	var legacy_subs: Dictionary = {}
	var fb_name: String = str(data_d.get("fallback_actor_name", data_d.get("fallback_actor", ""))).strip_edges()
	if not fb_name.is_empty():
		legacy_subs["fallback_actor"] = fb_name
	var orig_name: String = str(
		data_d.get("original_actor_name", data_d.get("original_actor", data_d.get("original_actor_key", "")))
	).strip_edges()
	if not orig_name.is_empty():
		legacy_subs["original_actor"] = orig_name
	for cid in candidates:
		var txt: String = _lookup_overlay_field(backing, "world_scripted_events", cid, "text")
		if txt.is_empty() and backing != _default_fallback:
			txt = _lookup_overlay_field(_default_fallback, "world_scripted_events", cid, "text")
		if not txt.is_empty():
			if txt.contains("{") and not legacy_subs.is_empty():
				return _render_tpl(txt, legacy_subs, is_pseudo)
			return pseudo_transform(txt) if is_pseudo else txt
	var fallback_txt: String = _chronicle_inline_fallback(event_rec, data_d, backing, false)
	if fallback_txt.is_empty():
		return ""
	if fallback_txt.contains("{") and not legacy_subs.is_empty():
		return _render_tpl(fallback_txt, legacy_subs, is_pseudo)
	return pseudo_transform(fallback_txt) if is_pseudo else fallback_txt


func _render_cast_life_chronicle(
	event_rec: Dictionary, data_d: Dictionary, backing: String, is_pseudo: bool, resolver: Callable
) -> String:
	var cl_key: String = ""
	if bool(data_d.get("arrival", false)):
		var ck: String = str(data_d.get("cast_key", "")).strip_edges()
		if not ck.is_empty():
			cl_key = "arrival." + ck
	elif bool(data_d.get("courtship", false)):
		var cid: String = str(data_d.get("courtship_id", "")).strip_edges()
		var stg: int = int(data_d.get("stage", 0))
		var bid: String = str(data_d.get("branch_id", "")).strip_edges()
		if not cid.is_empty() and stg > 0 and not bid.is_empty():
			cl_key = "courtship.%s.s%d.%s" % [cid, stg, bid]
	else:
		var sc_id: String = str(data_d.get("scenario_id", "")).strip_edges()
		var oc_id: String = str(data_d.get("outcome_id", "")).strip_edges()
		if not sc_id.is_empty() and not oc_id.is_empty():
			cl_key = "scenario.%s.%s" % [sc_id, oc_id]
	if cl_key.is_empty():
		return _chronicle_inline_fallback(event_rec, data_d, backing, is_pseudo)
	var tpl: String = _lookup_overlay_field(backing, "cast_life_events", cl_key, "text")
	if tpl.is_empty() and backing != _default_fallback:
		tpl = _lookup_overlay_field(_default_fallback, "cast_life_events", cl_key, "text")
	if tpl.is_empty():
		return _chronicle_inline_fallback(event_rec, data_d, backing, is_pseudo)
	if not tpl.contains("{"):
		return pseudo_transform(tpl) if is_pseudo else tpl
	var subs: Dictionary = _collect_cast_life_subs(event_rec, data_d, cl_key, resolver)
	var rendered: String = _render_tpl(tpl, subs, is_pseudo)
	if not _has_unresolved_cast_tokens(rendered):
		return rendered
	return _chronicle_inline_fallback(event_rec, data_d, backing, is_pseudo)


func _collect_cast_life_subs(
	event_rec: Dictionary, data_d: Dictionary, cl_key: String, resolver: Callable
) -> Dictionary:
	var subs: Dictionary = {}
	for raw_src in [event_rec.get("text_params", {}), data_d.get("text_params", {}), data_d.get("tokens", {})]:
		if raw_src is Dictionary:
			for k in (raw_src as Dictionary).keys():
				var clean_k: String = str(k).trim_prefix("{").trim_suffix("}")
				var v_str: String = str((raw_src as Dictionary)[k]).strip_edges()
				if not clean_k.is_empty() and not v_str.is_empty():
					subs[clean_k] = v_str
	if resolver.is_valid():
		var res_v: Variant = resolver.call(subs)
		if res_v is Dictionary:
			for k in (res_v as Dictionary).keys():
				var clean_k: String = str(k).trim_prefix("{").trim_suffix("}")
				var v_str: String = str((res_v as Dictionary)[k]).strip_edges()
				if not clean_k.is_empty() and not v_str.is_empty():
					subs[clean_k] = v_str
	for pair in [["en", str(data_d.get("text_en", ""))], ["vi", str(data_d.get("text_vi", event_rec.get("text", "")))]]:
		var src_loc: String = str(pair[0])
		var sample_txt: String = str(pair[1]).strip_edges()
		if sample_txt.is_empty():
			continue
		var ref_tpl: String = _lookup_overlay_field(src_loc, "cast_life_events", cl_key, "text")
		if ref_tpl.is_empty() or not ref_tpl.contains("{"):
			continue
		var extracted: Dictionary = _extract_tokens_from_template(ref_tpl, sample_txt)
		for ek in extracted.keys():
			if not subs.has(ek):
				subs[ek] = extracted[ek]
		if not extracted.is_empty():
			break
	return subs


func _extract_tokens_from_template(tpl: String, rendered: String) -> Dictionary:
	var cached: Variant = _extract_tpl_re_cache.get(tpl)
	var full_re: RegEx = null
	var names: Array[String] = []
	if cached is Dictionary:
		var cd: Dictionary = cached as Dictionary
		full_re = cd.get("re") as RegEx
		names = cd.get("names", []) as Array[String]
	else:
		var matches: Array[RegExMatch] = _token_re.search_all(tpl)
		if matches.is_empty():
			_extract_tpl_re_cache[tpl] = {"re": null, "names": names}
			return {}
		var pat_parts := PackedStringArray(["^"])
		var cursor: int = 0
		for m in matches:
			var st: int = m.get_start()
			if st > cursor:
				pat_parts.append(_regex_escape(tpl.substr(cursor, st - cursor)))
			pat_parts.append("(.+?)")
			names.append(m.get_string(1))
			cursor = m.get_end()
		if cursor < tpl.length():
			pat_parts.append(_regex_escape(tpl.substr(cursor)))
		pat_parts.append("$")
		var compiled := RegEx.new()
		if compiled.compile("".join(pat_parts)) == OK:
			full_re = compiled
		_extract_tpl_re_cache[tpl] = {"re": full_re, "names": names}
	if full_re == null:
		return {}
	var fm: RegExMatch = full_re.search(rendered)
	if fm == null:
		return {}
	var out: Dictionary = {}
	for i in names.size():
		var val: String = fm.get_string(i + 1).strip_edges()
		if not val.is_empty() and not out.has(names[i]):
			out[names[i]] = val
	return out


static func _regex_escape(s: String) -> String:
	const SPECIAL := "\\.^$|?*+()[]{}"
	var parts := PackedStringArray()
	for i in s.length():
		var ch: String = s.substr(i, 1)
		if SPECIAL.contains(ch):
			parts.append("\\" + ch)
		else:
			parts.append(ch)
	return "".join(parts)


static func _has_unresolved_cast_tokens(text: String) -> bool:
	for tok in ["{a}", "{b}", "{c}", "{place}", "{sect_a}", "{sect_b}"]:
		if text.contains(tok):
			return true
	return false


func _chronicle_inline_fallback(
	event_rec: Dictionary, data_d: Dictionary, backing: String, is_pseudo: bool
) -> String:
	var field_pref: String = "text_" + backing
	var raw: String = str(data_d.get(field_pref, "")).strip_edges()
	if raw.is_empty() and backing != _default_fallback:
		raw = str(data_d.get("text_" + _default_fallback, "")).strip_edges()
	if raw.is_empty():
		raw = str(event_rec.get("text", "")).strip_edges()
	if raw.is_empty():
		return ""
	return pseudo_transform(raw) if is_pseudo else raw


func _lookup_world_gen_text(locale_code: String, text_key: String) -> String:
	var tpl: String = _lookup_overlay_field(locale_code, "world_generation", text_key, "text")
	if tpl.is_empty() and text_key.begins_with("history."):
		tpl = _lookup_overlay_field(locale_code, "world_generation", text_key.substr(8), "text")
	return tpl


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


func _try_ui_template(key: String, ctx: String) -> String:
	var backing: String = _backing_locale()
	var k_sn := StringName(key)
	var ctx_sn := StringName(ctx)
	for code in [backing] if backing == _default_fallback else [backing, _default_fallback]:
		_ensure_catalog_loaded(code)
		var tr_cat: Translation = _catalogs.get(code) as Translation
		if tr_cat != null:
			var msg: StringName = tr_cat.get_message(k_sn, ctx_sn)
			if msg != &"":
				return String(msg)
	return ""


func _resolve_ui_template(key: String, ctx: String) -> String:
	var found: String = _try_ui_template(key, ctx)
	if not found.is_empty():
		return found
	var k_sn := StringName(key)
	var dom_msg: StringName = _domain.translate(k_sn, StringName(ctx))
	if dom_msg != k_sn and dom_msg != &"":
		return String(dom_msg)
	return _missing_ui_sentinel(key, ctx)


func _resolve_ui_plural_template(key: String, plural_key: String, n: Variant, ctx: String) -> String:
	var backing: String = _backing_locale()
	var k_sn := StringName(key)
	var pk_sn := StringName(plural_key)
	var ctx_sn := StringName(ctx)
	var backing_n: int = 1 if plural_index(backing, n) == 0 else 2
	for code in [backing] if backing == _default_fallback else [backing, _default_fallback]:
		_ensure_catalog_loaded(code)
		var tr_cat: Translation = _catalogs.get(code) as Translation
		if tr_cat != null:
			var int_n: int = backing_n if code == backing else (1 if plural_index(code, n) == 0 else 2)
			var msg: StringName = tr_cat.get_plural_message(k_sn, pk_sn, int_n, ctx_sn)
			if msg != &"":
				return String(msg)
	var dom_msg: StringName = _domain.translate_plural(k_sn, pk_sn, backing_n, ctx_sn)
	if dom_msg != k_sn and dom_msg != pk_sn and dom_msg != &"":
		return String(dom_msg)
	return _missing_ui_sentinel(key, ctx)


func _missing_ui_sentinel(key: String, ctx: String) -> String:
	var sentinel: String = "[MISSING:%s]" % (key if ctx.is_empty() else "%s|%s" % [ctx, key])
	_warn_missing_once(sentinel)
	return sentinel


func _lookup_overlay_record(locale_code: String, domain: String, record_id: String) -> Dictionary:
	var records: Dictionary = _load_overlay_domain(locale_code, domain)
	if records.is_empty() or not records.has(record_id):
		return {}
	var rec: Variant = records[record_id]
	return rec as Dictionary if rec is Dictionary else {}


func _lookup_overlay_field(locale_code: String, domain: String, record_id: String, field: String) -> String:
	var rec: Dictionary = _lookup_overlay_record(locale_code, domain, record_id)
	if rec.is_empty():
		return ""
	return _non_empty_str(rec.get(field))


func _evict_overlay_locales_if_needed(keep_locale: String) -> void:
	if _overlay_doc_cache.size() < _MAX_CACHED_OVERLAY_LOCALES:
		return
	var active_backing: String = _backing_locale()
	var to_drop: Array[String] = []
	for k in _overlay_doc_cache:
		var ks: String = str(k)
		if ks != keep_locale and ks != active_backing and ks != _default_fallback:
			to_drop.append(ks)
	for ks in to_drop:
		_overlay_doc_cache.erase(ks)
		_overlay_cache.erase(ks)
		_merged_doc_cache.erase(ks)


func _load_overlay_doc(locale_code: String, domain: String) -> Dictionary:
	if locale_code.is_empty() or domain.is_empty() or _overlay_root.is_empty():
		return {}
	if not _overlay_doc_cache.has(locale_code):
		_evict_overlay_locales_if_needed(locale_code)
		_overlay_doc_cache[locale_code] = {}
	var loc_map: Dictionary = _overlay_doc_cache[locale_code] as Dictionary
	if loc_map.has(domain):
		return loc_map[domain] as Dictionary

	var path: String = _overlay_root.path_join(locale_code).path_join(domain + ".json")
	var doc: Dictionary = {}
	if FileAccess.file_exists(path):
		var raw: String = FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			var pd: Dictionary = parsed as Dictionary
			var sv: Variant = pd.get("schema_version")
			if DataRegistry.is_json_int(sv) and float(sv) >= 1.0 and pd.get("records") is Dictionary:
				doc = pd
			else:
				push_warning("Loc: invalid Tier-2 overlay schema at %s" % path)
		else:
			push_warning("Loc: failed to parse Tier-2 overlay JSON at %s" % path)
	loc_map[domain] = doc
	return doc


func _load_overlay_domain(locale_code: String, domain: String) -> Dictionary:
	if locale_code.is_empty() or domain.is_empty() or _overlay_root.is_empty():
		return {}
	if not _overlay_cache.has(locale_code):
		_overlay_cache[locale_code] = {}
	var loc_map: Dictionary = _overlay_cache[locale_code] as Dictionary
	if loc_map.has(domain):
		return loc_map[domain] as Dictionary

	var doc: Dictionary = _load_overlay_doc(locale_code, domain)
	var records: Dictionary = doc["records"] as Dictionary if doc.get("records") is Dictionary else {}
	loc_map[domain] = records
	return records


func _realm_display_name(realm_idx: int) -> String:
	var ids: PackedStringArray = _realm_ids()
	if ids.is_empty():
		return "Realm %d" % maxi(0, realm_idx)
	var idx: int = clampi(realm_idx, 0, ids.size() - 1)
	var rid: String = ids[idx]
	var resolved: String = resolve_data("cultivation_realms", rid, "name", {}, "vi")
	if not resolved.begins_with("[MISSING:") and not resolved.is_empty():
		return resolved
	if _gd != null and idx >= 0 and idx < _gd.realms().size():
		var nm: String = str(_gd.realm(idx).get("name", ""))
		if not nm.is_empty():
			return nm
	return rid


func _build_quest_subs(quest_rec: Dictionary, resolver: Callable) -> Dictionary:
	var subs: Dictionary = {}
	if quest_rec.get("params") is Dictionary:
		for k in quest_rec["params"] as Dictionary:
			subs[str(k)] = (quest_rec["params"] as Dictionary)[k]
	var offerer_nm: String = str(quest_rec.get("offerer_name", ""))
	var place_nm: String = str(quest_rec.get("place_name", ""))
	var adv_nm: String = str(quest_rec.get("adversary_name", ""))
	var sect_nm: String = str(quest_rec.get("offerer_sect_name", ""))
	if sect_nm.is_empty():
		sect_nm = str(quest_rec.get("sect_name", ""))
	if sect_nm.is_empty() and str(quest_rec.get("offer_kind", "")) == "sect":
		sect_nm = offerer_nm
	if not offerer_nm.is_empty():
		subs["offerer"] = offerer_nm
	if not place_nm.is_empty():
		subs["place"] = place_nm
		subs["target_place"] = place_nm
	if not adv_nm.is_empty():
		subs["adversary"] = adv_nm
	if not sect_nm.is_empty():
		subs["sect"] = sect_nm
	if quest_rec.get("current_stage") is Dictionary:
		var csp: String = str((quest_rec["current_stage"] as Dictionary).get("place_name", ""))
		if not csp.is_empty():
			subs["target_place"] = csp
	if quest_rec.get("stage_1") is Dictionary:
		var s1p: String = str((quest_rec["stage_1"] as Dictionary).get("place_name", ""))
		if not s1p.is_empty() and not subs.has("target_place"):
			subs["target_place"] = s1p
	if resolver.is_valid():
		var resolved_v: Variant = resolver.call(quest_rec)
		if resolved_v is Dictionary:
			for k in resolved_v as Dictionary:
				var v_str: String = str((resolved_v as Dictionary)[k])
				if not v_str.is_empty():
					subs[str(k)] = v_str
	var fallback_person: String = _lookup_overlay_field(
		_backing_locale(), "npc_dialogue_lines", "default_tokens", "target"
	)
	if fallback_person.is_empty():
		fallback_person = "that person"
	for req_slot in ["offerer", "place", "target_person", "target_place", "adversary", "sect"]:
		if not subs.has(req_slot) or str(subs[req_slot]).is_empty() or str(subs[req_slot]).begins_with("__new_person_"):
			if req_slot == "target_place" and subs.has("place") and not str(subs["place"]).is_empty():
				subs["target_place"] = subs["place"]
			else:
				subs[req_slot] = fallback_person
	return subs


func _apply_quest_stages(stages_arr: Array, ov_stages: Array, subs: Dictionary, is_pseudo: bool) -> void:
	for i in stages_arr.size():
		if stages_arr[i] is Dictionary:
			_apply_single_quest_stage(stages_arr[i] as Dictionary, ov_stages, i, subs, is_pseudo)


func _apply_single_quest_stage(
	st: Dictionary, ov_stages: Array, stage_idx: int, subs: Dictionary, is_pseudo: bool
) -> void:
	var raw_tv: Variant = st.get("text_variant_idx", 0)
	var tv_idx: int = int(raw_tv) if (raw_tv is int or raw_tv is float) else 0
	if st.has("text_variant_idx"):
		st["text_variant_idx"] = tv_idx
	if stage_idx < 0 or stage_idx >= ov_stages.size() or not (ov_stages[stage_idx] is Dictionary):
		return
	var ov_st: Dictionary = ov_stages[stage_idx] as Dictionary
	var rendered_title: String = _render_tpl(_non_empty_str(ov_st.get("title")), subs, is_pseudo)
	if not rendered_title.is_empty():
		st["title"] = rendered_title
	var ov_texts_v: Variant = ov_st.get("text", [])
	if ov_texts_v is Array and not (ov_texts_v as Array).is_empty():
		var ov_texts: Array = ov_texts_v as Array
		var rendered_body: String = _render_tpl(
			_non_empty_str(ov_texts[clampi(tv_idx, 0, ov_texts.size() - 1)]), subs, is_pseudo
		)
		if not rendered_body.is_empty():
			st["text_rendered"] = rendered_body
			if st.has("description"):
				st["description"] = rendered_body
			if st.get("text") is Array:
				st["text"] = [rendered_body]
			elif st.has("text"):
				st["text"] = rendered_body


func _enrich_chronicle_params(raw_params: Dictionary, resolver: Callable) -> Dictionary:
	var params: Dictionary = raw_params.duplicate(true)
	for int_k in [
		"year",
		"season",
		"realm_index",
		"waves",
		"wave",
		"choice_index",
		"stage",
		"max_stages",
		"refinement",
		"continent_id"
	]:
		if params.has(int_k) and (params[int_k] is int or params[int_k] is float):
			params[int_k] = int(params[int_k])
	var backing: String = _backing_locale()
	if not str(params.get("kind", "")).is_empty():
		var gp_kind: String = str(params["kind"])
		var resolved_gp_name: String = _resolve_gp_chronicle_name(params, gp_kind, backing)
		if not resolved_gp_name.is_empty():
			params["project_name"] = resolved_gp_name
	if params.has("realm_index"):
		params["realm"] = _realm_display_name(int(params["realm_index"]))
	if not str(params.get("story_id", "")).is_empty():
		var st_nm: String = _lookup_overlay_field(backing, "events_stories", str(params["story_id"]), "name")
		if not st_nm.is_empty():
			params["story_name"] = st_nm
	if not str(params.get("template_id", "")).is_empty():
		var et_id: String = str(params["template_id"])
		for ev_dom in ["events_templates", "events_hooks", "events_stories", "events_cultivation"]:
			var ev_t: String = _lookup_overlay_field(backing, ev_dom, et_id, "title")
			if not ev_t.is_empty():
				params["title"] = ev_t
				break
	var ga_pid_v: Variant = params.get("auction_venue_place_id", null)
	if ga_pid_v != null and (ga_pid_v is int or ga_pid_v is float) and int(ga_pid_v) > 0:
		var ga_key: String = "grand_auction.%d" % int(ga_pid_v)
		var ga_en_nm: String = _lookup_overlay_field("en", "economy", ga_key, "name")
		if not ga_en_nm.is_empty():
			params["auction_venue_en"] = ga_en_nm
		var ga_vi_nm: String = _lookup_overlay_field("vi", "economy", ga_key, "name")
		if not ga_vi_nm.is_empty():
			params["auction_venue"] = ga_vi_nm
		var ga_loc_nm: String = _lookup_overlay_field(backing, "economy", ga_key, "name")
		if not ga_loc_nm.is_empty():
			if backing == "en":
				params["auction_venue_en"] = ga_loc_nm
			else:
				params["auction_venue"] = ga_loc_nm
	if params.has("auction_venue") or params.has("auction_venue_en"):
		var av_vi: String = str(params.get("auction_venue", "")).strip_edges()
		var av_en: String = str(params.get("auction_venue_en", "")).strip_edges()
		if av_en.is_empty() and not av_vi.is_empty():
			av_en = av_vi
			params["auction_venue_en"] = av_en
		if backing == "en":
			var av_disp: String = av_en if not av_en.is_empty() else av_vi
			if not av_en.is_empty() and not av_vi.is_empty() and av_en != av_vi and not av_en.contains(av_vi):
				av_disp = "%s (%s)" % [av_en, av_vi]
			params["auction_venue_display"] = av_disp
		else:
			params["auction_venue_display"] = av_vi if not av_vi.is_empty() else av_en
	if resolver.is_valid():
		var resolved: Variant = resolver.call(params)
		if resolved is Dictionary:
			params.merge(resolved as Dictionary, true)
	var cls_key: String = str(params.get("class_key", "")).strip_edges()
	if not cls_key.is_empty():
		var cls_tr: String = _try_ui_template(cls_key, "")
		if not cls_tr.is_empty():
			params["class"] = cls_tr
	var hub_id_s: String = str(params.get("hub_id", "")).strip_edges()
	var hub_vi: String = str(params.get("hub_name_vi", "")).strip_edges()
	var hub_en: String = str(params.get("hub_name_en", "")).strip_edges()
	if not hub_id_s.is_empty():
		var ov_hub: String = _lookup_overlay_field(backing, "economy", "black_market." + hub_id_s, "name")
		if not ov_hub.is_empty():
			if backing == "vi":
				hub_vi = ov_hub
			else:
				hub_en = ov_hub
		elif _gd != null and _gd.registry != null and _gd.registry.has_file(WorldEconomy.FILE):
			var bm_h: Dictionary = Dictionary(Dictionary(_gd.file(WorldEconomy.FILE).get("black_markets", {})).get("hubs", {}))
			if bm_h.has(hub_id_s) and bm_h[hub_id_s] is Dictionary:
				var hd: Dictionary = bm_h[hub_id_s] as Dictionary
				if hub_vi.is_empty():
					hub_vi = str(hd.get("name_vi", "")).strip_edges()
				if hub_en.is_empty():
					hub_en = str(hd.get("name_en", "")).strip_edges()
	if not hub_vi.is_empty() or not hub_en.is_empty():
		var hub_loc: String = (
			(hub_vi if not hub_vi.is_empty() else hub_en)
			if backing == "vi"
			else (hub_en if not hub_en.is_empty() else hub_vi)
		)
		params["hub"] = hub_loc
		params["hub_name"] = hub_loc
	if params.has("price") and fmt != null:
		var pv: Variant = params["price"]
		if pv is float:
			params["price"] = fmt.format_decimal(float(pv), 2)
		elif pv is int:
			params["price"] = fmt.format_int(int(pv))
		elif pv is String:
			var ps: String = str(pv).strip_edges()
			if ps.is_valid_float():
				var dec_i: int = ps.find(".")
				var decimals: int = ps.length() - dec_i - 1 if dec_i >= 0 else 0
				params["price"] = fmt.format_decimal(float(ps), decimals) if decimals > 0 else fmt.format_int(int(ps))
	for slot_k in ["actor", "target", "a", "b", "winner", "place", "s1", "s2"]:
		var name_v: String = str(params.get(slot_k + "_name", ""))
		if not name_v.is_empty():
			var cur_val: String = str(params.get(slot_k, ""))
			if cur_val.is_empty() or _looks_like_entity_id(cur_val):
				params[slot_k] = name_v
	return params


static func _looks_like_entity_id(s: String) -> bool:
	if s.length() < 2:
		return false
	var pref: String = s.substr(0, 1)
	if not (pref in ["p", "s", "l", "r", "i", "e"]):
		return false
	return s.substr(1).is_valid_int()


func _great_projects_doc() -> Dictionary:
	if _gd != null:
		var doc: Dictionary = _gd.file("great_projects")
		if not doc.is_empty():
			return doc
	if _fallback_gp_doc.is_empty():
		var raw_doc: Variant = DataRegistry.new().load_json_file("res://assets/data/great_projects.json")
		if raw_doc is Dictionary:
			_fallback_gp_doc = raw_doc as Dictionary
	return _fallback_gp_doc


## Resolves the localized Great Project / Wonder display name for chronicle parameters without
## overwriting custom Wonder names (e.g. Ngọc Hồ Đại Trận / Jade Vessel Grand Array) with generic
## kind labels (P2-3).
func _resolve_gp_chronicle_name(params: Dictionary, kind: String, backing: String) -> String:
	var lang: String = backing.strip_edges().to_lower().get_slice("_", 0).get_slice("-", 0)
	# 1. Explicit localized custom names carried on params
	var p_cen: String = str(params.get("custom_name_en", "")).strip_edges()
	var p_cvi: String = str(params.get("custom_name_vi", "")).strip_edges()
	if not p_cen.is_empty() or not p_cvi.is_empty():
		if lang == "en":
			return p_cen if not p_cen.is_empty() else p_cvi
		return p_cvi if not p_cvi.is_empty() else p_cen
	# 2. Authored starting Wonder override keyed by (continent_id, kind) in great_projects.json
	var gp_doc: Dictionary = _great_projects_doc()
	var cid: int = int(params.get("continent_id", -1))
	if cid >= 0 and not gp_doc.is_empty():
		var raw_sp: Variant = gp_doc.get("starting_projects", null)
		if raw_sp is Array:
			var fallback_no_kind: Dictionary = {}
			var matched_sp: Dictionary = {}
			for raw_e in raw_sp as Array:
				if not (raw_e is Dictionary):
					continue
				var ed: Dictionary = raw_e as Dictionary
				if int(ed.get("continent_id", -1)) != cid:
					continue
				var ekind: String = str(ed.get("kind", "")).strip_edges()
				if ekind == kind:
					matched_sp = ed
					break
				if ekind == "" and fallback_no_kind.is_empty():
					fallback_no_kind = ed
			if matched_sp.is_empty():
				matched_sp = fallback_no_kind
			if not matched_sp.is_empty():
				var sp_en: String = str(matched_sp.get("custom_name_en", "")).strip_edges()
				var sp_vi: String = str(matched_sp.get("custom_name_vi", "")).strip_edges()
				if not sp_en.is_empty() or not sp_vi.is_empty():
					if lang == "en":
						return sp_en if not sp_en.is_empty() else sp_vi
					return sp_vi if not sp_vi.is_empty() else sp_en
	# 3. Explicit non-generic custom project_name_key
	var generic_key: String = "gp.kind.%s.name" % kind
	var pkey: String = str(params.get("project_name_key", "")).strip_edges()
	if not pkey.is_empty() and pkey != generic_key:
		var custom_tpl: String = _try_ui_template(pkey, "")
		if not custom_tpl.is_empty():
			return custom_tpl
	# 4. Preserve non-generic custom project_name already prepared by caller; translate generic kind names
	var gp_tpl: String = _try_ui_template(generic_key, "")
	var cur_name: String = str(params.get("project_name", "")).strip_edges()
	if not cur_name.is_empty() and cur_name != kind and cur_name != gp_tpl:
		var kd: Dictionary = Dictionary(Dictionary(gp_doc.get("kinds", {})).get(kind, {}))
		var k_en: String = str(kd.get("name_en", kd.get("name", ""))).strip_edges()
		var k_vi: String = str(kd.get("name_vi", "")).strip_edges()
		var is_generic: bool = (cur_name == k_en) or (cur_name == k_vi)
		if not is_generic:
			return cur_name
	return gp_tpl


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


## Returns true when [param loc_obj] (or global [TranslationServer]) is active in English (`en*`).
static func is_en_locale(loc_obj: Object = null) -> bool:
	var code: String = ""
	if loc_obj != null and loc_obj.has_method(&"active_locale"):
		code = str(loc_obj.call(&"active_locale"))
	else:
		code = TranslationServer.get_locale()
	code = code.strip_edges().to_lower()
	return code.begins_with("en") and not code.begins_with("en_pseudo")


## Translates a VI realm or realm+stage label (e.g. `"Kết Đan Sơ kỳ"`, `"Trúc Cơ · Rogue"`) into
## clean English when [param loc_obj] (or active locale) is EN, preserving VI untouched in VI mode.
static func en_realm(raw: String, loc_obj: Object = null) -> String:
	if raw.is_empty() or not is_en_locale(loc_obj):
		return raw
	return en_inline_realms(raw, loc_obj)


## Replaces bare Vietnamese realm/stage tokens in an English UI string while preserving intentional
## `"English (Hán-Việt)"` parenthetical annotations and proper pill/herb/room names (e.g. `Hóa Thần Quả`).
static func en_inline_realms(text: String, loc_obj: Object = null) -> String:
	if text.is_empty() or not is_en_locale(loc_obj):
		return text
	if (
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
	):
		return text
	var out: String = text
	# Mask intentional proper item/room names so they are never mangled.
	var masks: Array[Array] = []
	for pi in _EN_PROTECTED_VI_PHRASES.size():
		var ph: String = _EN_PROTECTED_VI_PHRASES[pi]
		if out.contains(ph):
			var mk: String = "\u0001P%d\u0002" % pi
			out = out.replace(ph, mk)
			masks.append([mk, ph])
	# Mask intentional parenthetical annotations like `(Hóa Thần)` or `(Kết Đan)`.
	var re_paren := RegEx.new()
	if re_paren.compile("\\([^()]*\\)") == OK:
		var matches: Array[RegExMatch] = re_paren.search_all(out)
		for mi in range(matches.size() - 1, -1, -1):
			var m: RegExMatch = matches[mi]
			var seg: String = m.get_string()
			var mk2: String = "\u0001A%d\u0002" % mi
			out = out.substr(0, m.get_start()) + mk2 + out.substr(m.get_end())
			masks.append([mk2, seg])
	# Replace stage-qualified realms first (case-insensitive variants), then bare realm names.
	for pair in _EN_REALM_STAGES:
		var vi_s: String = str(pair[0])
		if out.contains(vi_s):
			out = out.replace(vi_s, str(pair[1]))
		var vi_low: String = vi_s.to_lower()
		if out.to_lower().contains(vi_low):
			out = out.replacen(vi_s, str(pair[1]))
	for pair_b in _EN_BARE_REALMS:
		var vi_b: String = str(pair_b[0])
		if out.to_lower().contains(vi_b.to_lower()):
			out = out.replacen(vi_b, str(pair_b[1]))
	if out.contains("Nhất Mạch"):
		out = out.replace(" Nhất Mạch", " Dao Lineage").replace("Nhất Mạch", "Dao Lineage")
	# Restore masked proper names and parentheticals.
	for kv in masks:
		out = out.replace(str(kv[0]), str(kv[1]))
	return out
