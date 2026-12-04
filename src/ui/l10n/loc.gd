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
var _overlay_doc_cache: Dictionary = {} # locale_code -> { domain -> full_doc_dict }
var _warned_missing: Dictionary = {}  # sentinel -> true
var _token_re: RegEx = null
var _pseudo_re: RegEx = null
var _gd: GameData = null
static var _fallback_realm_ids: PackedStringArray = PackedStringArray()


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
	_gd = gd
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


const _MAX_CACHED_OVERLAY_LOCALES: int = 4

## Clears the lazy Tier-2 overlay caches (normally retained per locale across [method set_locale]
## switches to avoid re-parsing large JSON overlays such as [code]world_history.json[/code]).
func clear_overlay_cache() -> void:
	_overlay_cache.clear()
	_overlay_doc_cache.clear()


## Switches the active locale, clamping unsupported codes to [code]default_fallback_locale[/code],
## updating the [TranslationDomain], preserving locale-keyed lazy Tier-2 overlay caches (< 50 ms),
## rebinding [member fmt], and emitting [signal locale_changed].
func set_locale(locale: String) -> String:
	var req: String = locale.strip_edges()
	var next: String = req if (req == PSEUDO_LOCALE or _enabled.has(req)) else _default_fallback
	_active_locale = next
	var backing: String = _backing_locale()
	_ensure_catalog_loaded(_default_fallback)
	_ensure_catalog_loaded(backing)
	_domain.set_locale_override(backing)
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


func _realm_ids() -> PackedStringArray:
	if _gd != null:
		var realms: Array = _gd.realms()
		if not realms.is_empty():
			var out := PackedStringArray()
			for raw_r in realms:
				if raw_r is Dictionary:
					var rid: String = str((raw_r as Dictionary).get("id", ""))
					if not rid.is_empty():
						out.append(rid)
			if not out.is_empty():
				return out
	if _fallback_realm_ids.is_empty():
		var reg := DataRegistry.new()
		var raw_doc: Variant = reg.load_json_file("res://assets/data/cultivation_realms.json")
		if raw_doc is Dictionary:
			for raw_r in Array((raw_doc as Dictionary).get("realms", [])):
				if raw_r is Dictionary:
					var rid: String = str((raw_r as Dictionary).get("id", ""))
					if not rid.is_empty():
						_fallback_realm_ids.append(rid)
	return _fallback_realm_ids


## Returns the lazy-cached full Tier-2 overlay JSON document for [param domain] in the active
## backing locale (falling back to [code]default_fallback_locale[/code] when absent).
## Used by presentation callers passing [code]npc_dialogue_lines[/code] into [DialogueVoice].
func load_overlay_document(domain: String, locale_override: String = "") -> Dictionary:
	var loc_code: String = locale_override if not locale_override.is_empty() else _backing_locale()
	var doc: Dictionary = _load_overlay_doc(loc_code, domain)
	if doc.is_empty() and loc_code != _default_fallback:
		doc = _load_overlay_doc(_default_fallback, domain)
	return doc


## Builds pure-data [param locale_opts] for [method DialogueVoice.pick_line] in the active locale
## (keeping [code]src/gameplay/[/code] strictly free of [Loc] imports per ADR-0006 Decision 4).
func dialogue_locale_opts(chronicle_param_resolver: Callable = Callable()) -> Dictionary:
	var backing: String = _backing_locale()
	var prof: Dictionary = _profile_for(backing)
	var doc: Dictionary = _load_overlay_doc(backing, "npc_dialogue_lines")
	if doc.is_empty() and backing != _default_fallback:
		doc = _load_overlay_doc(_default_fallback, "npc_dialogue_lines")
	var opts: Dictionary = {
		"locale": _active_locale,
		"address_mode": str(prof.get("address_mode", doc.get("address_mode", "relational"))),
		"default_tokens": Dictionary(doc.get("default_tokens", {})),
		"fallback_empty": str(doc.get("fallback_empty", "")),
		"history_resolver": func(ev: Dictionary) -> String:
			return render_chronicle(ev, chronicle_param_resolver),
		"realm_resolver": func(realm_idx: int, _stage: int) -> String:
			return _realm_display_name(realm_idx),
	}
	return opts


## Multi-stage frozen quest brief re-renderer ([code]TR-quests-001[/code], AC-L10N-14).
## Re-renders quest title, stake text, offer text ([code]offer_variant_idx[/code]), every stage's
## title and body ([code]stages[i].text_variant_idx[/code]), and [code]source_fact[/code] in the
## active locale while keeping bound entity IDs, deadline, stage index, and reward budgets bitwise
## identical. Legacy pre-#34 saves (no [code]template_id[/code]) and retired templates return their
## retained fallback strings cleanly with zero errors.
func render_quest(quest_rec: Dictionary, resolver: Callable = Callable()) -> Dictionary:
	var out: Dictionary = quest_rec.duplicate(true)
	var is_pseudo: bool = (_active_locale == PSEUDO_LOCALE)
	var backing: String = _backing_locale()

	# Explicitly normalize integer variant indices after JSON reload (TYPE_FLOAT -> int).
	var plan_ref: Dictionary = out["plan"] as Dictionary if out.get("plan") is Dictionary else {}
	var raw_offer_idx: Variant = out.get("offer_variant_idx", plan_ref.get("offer_variant_idx", 0))
	var offer_idx: int = int(raw_offer_idx) if (raw_offer_idx is int or raw_offer_idx is float) else 0
	if out.has("offer_variant_idx"):
		out["offer_variant_idx"] = offer_idx
	if not plan_ref.is_empty() and plan_ref.has("offer_variant_idx"):
		plan_ref["offer_variant_idx"] = offer_idx

	# Always re-render snapshotted source_fact if present (even on legacy/retired templates).
	var sf_param_resolver := Callable()
	if out.get("source_fact") is Dictionary and not (out["source_fact"] as Dictionary).is_empty():
		var sf: Dictionary = out["source_fact"] as Dictionary
		var sf_text: String = render_chronicle(sf, sf_param_resolver)
		if not sf_text.is_empty():
			sf["text"] = sf_text
		if not plan_ref.is_empty() and plan_ref.get("source_fact") is Dictionary:
			(plan_ref["source_fact"] as Dictionary)["text"] = sf_text

	var tid: String = str(out.get("template_id", plan_ref.get("template_id", "")))
	if tid.is_empty():
		return out

	var tpl_ov: Dictionary = _lookup_overlay_record(backing, "quest_templates", tid)
	if tpl_ov.is_empty() and backing != _default_fallback:
		tpl_ov = _lookup_overlay_record(_default_fallback, "quest_templates", tid)
	if tpl_ov.is_empty():
		# Retired or unknown template_id: preserve retained fallback strings verbatim with 0 errors.
		return out

	var subs: Dictionary = _build_quest_subs(out, resolver)

	# 1. Quest name
	var ov_name: String = _non_empty_str(tpl_ov.get("name"))
	if not ov_name.is_empty():
		var nm_tpl: String = pseudo_transform(ov_name) if is_pseudo else ov_name
		var nm_rendered: String = substitute_tokens(nm_tpl, subs)
		out["name"] = nm_rendered
		subs["name"] = nm_rendered
		if not plan_ref.is_empty():
			plan_ref["name"] = nm_rendered

	# 2. Stake text
	var ov_stake: String = _non_empty_str(tpl_ov.get("stake_text"))
	if not ov_stake.is_empty():
		var st_tpl: String = pseudo_transform(ov_stake) if is_pseudo else ov_stake
		var st_rendered: String = substitute_tokens(st_tpl, subs)
		out["stake_text"] = st_rendered
		if not plan_ref.is_empty():
			plan_ref["stake_text"] = st_rendered

	# 3. Offer text (indexed by offer_variant_idx with safe out-of-bounds clamping)
	var ov_offers_v: Variant = tpl_ov.get("offer_text", [])
	if ov_offers_v is Array and not (ov_offers_v as Array).is_empty():
		var ov_offers: Array = ov_offers_v as Array
		var safe_offer_idx: int = clampi(offer_idx, 0, ov_offers.size() - 1)
		var raw_offer: String = _non_empty_str(ov_offers[safe_offer_idx])
		if not raw_offer.is_empty():
			var of_tpl: String = pseudo_transform(raw_offer) if is_pseudo else raw_offer
			var of_rendered: String = substitute_tokens(of_tpl, subs)
			if out.get("offer_text") is Array:
				out["offer_text"] = [of_rendered]
			else:
				out["offer_text"] = of_rendered
			if not plan_ref.is_empty():
				plan_ref["offer_text"] = of_rendered

	# 4. Multi-stage title & body (plan.stages[], top-level stages[], current_stage, stage_1)
	var ov_stages_v: Variant = tpl_ov.get("stages", [])
	if ov_stages_v is Array and not (ov_stages_v as Array).is_empty():
		var ov_stages: Array = ov_stages_v as Array
		if not plan_ref.is_empty() and plan_ref.get("stages") is Array:
			_apply_quest_stages(plan_ref["stages"] as Array, ov_stages, subs, is_pseudo)
		if out.get("stages") is Array:
			_apply_quest_stages(out["stages"] as Array, ov_stages, subs, is_pseudo)
		# GameQuery view shapes: stage_1 (index 0) and current_stage (index stage - 1)
		if out.get("stage_1") is Dictionary and not (out["stage_1"] as Dictionary).is_empty():
			_apply_single_quest_stage(out["stage_1"] as Dictionary, ov_stages, 0, subs, is_pseudo)
		if out.get("current_stage") is Dictionary and not (out["current_stage"] as Dictionary).is_empty():
			var cur_idx: int = clampi(int(out.get("stage", 1)) - 1, 0, ov_stages.size() - 1)
			_apply_single_quest_stage(out["current_stage"] as Dictionary, ov_stages, cur_idx, subs, is_pseudo)

	return out


## World Chronicle & epitaph re-renderer (W10, AC-L10N-14).
## Resolution order:
## 1. Runtime W10 [code](text_key, text_params)[/code] (top-level or inside [code]data[/code]) via
##    Tier-1 [code].po[/code] or Tier-2 [code]world_generation[/code] overlay;
## 2. Authored [code]world_history.json[/code] event by [code]event.data.id[/code] (resolving
##    [code]world_history[/code] overlay, [code]data.text_en[/code], or [code]event.text[/code]);
## 3. Legacy pre-#34 event fallback returning [code]event_rec.text[/code] verbatim.
func render_chronicle(event_rec: Dictionary, resolver: Callable = Callable()) -> String:
	var data_v: Variant = event_rec.get("data", {})
	var data_d: Dictionary = data_v as Dictionary if data_v is Dictionary else {}

	# Path 1: Runtime W10 (text_key, text_params)
	var text_key: String = str(event_rec.get("text_key", data_d.get("text_key", ""))).strip_edges()
	if not text_key.is_empty():
		var raw_params_v: Variant = event_rec.get("text_params", data_d.get("text_params", {}))
		var params: Dictionary = _enrich_chronicle_params(raw_params_v as Dictionary if raw_params_v is Dictionary else {}, resolver)
		var ui_tpl: String = _try_ui_template(text_key, "")
		if not ui_tpl.is_empty():
			if _active_locale == PSEUDO_LOCALE:
				ui_tpl = pseudo_transform(ui_tpl)
			return substitute_tokens(ui_tpl, params)
		var backing: String = _backing_locale()
		var tpl: String = _lookup_overlay_field(backing, "world_generation", text_key, "text")
		if tpl.is_empty() and text_key.begins_with("history."):
			tpl = _lookup_overlay_field(backing, "world_generation", text_key.substr(8), "text")
		if tpl.is_empty() and backing != _default_fallback:
			tpl = _lookup_overlay_field(_default_fallback, "world_generation", text_key, "text")
			if tpl.is_empty() and text_key.begins_with("history."):
				tpl = _lookup_overlay_field(_default_fallback, "world_generation", text_key.substr(8), "text")
		if not tpl.is_empty():
			if _active_locale == PSEUDO_LOCALE:
				tpl = pseudo_transform(tpl)
			return substitute_tokens(tpl, params)

	# Path 2: Authored world_history.json event via event.data.id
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

	# Path 3: Legacy pre-#34 fallback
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


func _try_ui_template(key: String, ctx: String) -> String:
	var backing: String = _backing_locale()
	_ensure_catalog_loaded(backing)
	var k_sn := StringName(key)
	var ctx_sn := StringName(ctx)

	var tr_eff: Translation = _catalogs.get(backing) as Translation
	if tr_eff != null:
		var eff_msg: StringName = tr_eff.get_message(k_sn, ctx_sn)
		if eff_msg != &"":
			return String(eff_msg)

	if backing != _default_fallback:
		_ensure_catalog_loaded(_default_fallback)
		var tr_fb: Translation = _catalogs.get(_default_fallback) as Translation
		if tr_fb != null:
			var fb_msg: StringName = tr_fb.get_message(k_sn, ctx_sn)
			if fb_msg != &"":
				return String(fb_msg)
	return ""


func _resolve_ui_template(key: String, ctx: String) -> String:
	var backing: String = _backing_locale()
	_ensure_catalog_loaded(backing)
	var k_sn := StringName(key)
	var ctx_sn := StringName(ctx)

	var tr_eff: Translation = _catalogs.get(backing) as Translation
	if tr_eff != null:
		var eff_msg: StringName = tr_eff.get_message(k_sn, ctx_sn)
		if eff_msg != &"":
			return String(eff_msg)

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
	if tr_eff != null:
		var eff_msg: StringName = tr_eff.get_plural_message(k_sn, pk_sn, int_n, ctx_sn)
		if eff_msg != &"":
			return String(eff_msg)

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
		for k in (quest_rec["params"] as Dictionary):
			subs[str(k)] = (quest_rec["params"] as Dictionary)[k]
	var offerer_nm: String = str(quest_rec.get("offerer_name", ""))
	var place_nm: String = str(quest_rec.get("place_name", ""))
	var adv_nm: String = str(quest_rec.get("adversary_name", ""))
	if not offerer_nm.is_empty():
		subs["offerer"] = offerer_nm
	if not place_nm.is_empty():
		subs["place"] = place_nm
		subs["target_place"] = place_nm
	if not adv_nm.is_empty():
		subs["adversary"] = adv_nm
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
			for k in (resolved_v as Dictionary):
				var v_str: String = str((resolved_v as Dictionary)[k])
				if not v_str.is_empty():
					subs[str(k)] = v_str
	var fallback_person: String = _lookup_overlay_field(_backing_locale(), "npc_dialogue_lines", "default_tokens", "target")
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


func _apply_single_quest_stage(st: Dictionary, ov_stages: Array, stage_idx: int, subs: Dictionary, is_pseudo: bool) -> void:
	var raw_tv: Variant = st.get("text_variant_idx", 0)
	var tv_idx: int = int(raw_tv) if (raw_tv is int or raw_tv is float) else 0
	if st.has("text_variant_idx"):
		st["text_variant_idx"] = tv_idx
	if stage_idx < 0 or stage_idx >= ov_stages.size() or not (ov_stages[stage_idx] is Dictionary):
		return
	var ov_st: Dictionary = ov_stages[stage_idx] as Dictionary
	var ov_title: String = _non_empty_str(ov_st.get("title"))
	if not ov_title.is_empty():
		var t_tpl: String = pseudo_transform(ov_title) if is_pseudo else ov_title
		st["title"] = substitute_tokens(t_tpl, subs)
	var ov_texts_v: Variant = ov_st.get("text", [])
	if ov_texts_v is Array and not (ov_texts_v as Array).is_empty():
		var ov_texts: Array = ov_texts_v as Array
		var safe_tv: int = clampi(tv_idx, 0, ov_texts.size() - 1)
		var raw_body: String = _non_empty_str(ov_texts[safe_tv])
		if not raw_body.is_empty():
			var b_tpl: String = pseudo_transform(raw_body) if is_pseudo else raw_body
			var rendered_body: String = substitute_tokens(b_tpl, subs)
			st["text_rendered"] = rendered_body
			if st.has("description"):
				st["description"] = rendered_body
			if st.get("text") is Array:
				st["text"] = [rendered_body]
			elif st.has("text"):
				st["text"] = rendered_body


func _enrich_chronicle_params(raw_params: Dictionary, resolver: Callable) -> Dictionary:
	var params: Dictionary = raw_params.duplicate(true)
	# Normalize numeric fields explicitly (JSON.parse_string parses ints as TYPE_FLOAT).
	for int_k in ["year", "season", "realm_index", "waves", "wave", "choice_index", "stage", "max_stages", "refinement", "continent_id"]:
		if params.has(int_k) and (params[int_k] is int or params[int_k] is float):
			params[int_k] = int(params[int_k])

	# Resolve localized Great Project name when kind is present (mid-save vi <-> en hot-switch, AC-GP-25).
	if params.has("kind") and not str(params["kind"]).is_empty():
		var gp_tpl: String = _try_ui_template("gp.kind.%s.name" % str(params["kind"]), "")
		if not gp_tpl.is_empty():
			params["project_name"] = gp_tpl

	# Resolve localized realm name when realm_index is present.
	if params.has("realm_index"):
		params["realm"] = _realm_display_name(int(params["realm_index"]))

	# Resolve localized story name / event title when IDs are present.
	var backing: String = _backing_locale()
	if params.has("story_id") and not str(params["story_id"]).is_empty():
		var st_nm: String = _lookup_overlay_field(backing, "events_stories", str(params["story_id"]), "name")
		if not st_nm.is_empty():
			params["story_name"] = st_nm
	if params.has("template_id") and not str(params["template_id"]).is_empty():
		var et_id: String = str(params["template_id"])
		for ev_dom in ["events_templates", "events_hooks", "events_stories", "events_cultivation"]:
			var ev_t: String = _lookup_overlay_field(backing, ev_dom, et_id, "title")
			if not ev_t.is_empty():
				params["title"] = ev_t
				break

	# Caller-supplied entity ID resolver (e.g. WorldDB or GameQuery name lookup).
	if resolver.is_valid():
		var resolved: Variant = resolver.call(params)
		if resolved is Dictionary:
			for k in (resolved as Dictionary):
				params[k] = (resolved as Dictionary)[k]

	# Populate display name aliases from stored pure-JSON *_name fallbacks when entity IDs remain unresolved.
	var alias_pairs := [
		["actor", "actor_name"],
		["target", "target_name"],
		["a", "a_name"],
		["b", "b_name"],
		["winner", "winner_name"],
		["place", "place_name"],
		["s1", "s1_name"],
		["s2", "s2_name"],
	]
	for pair in alias_pairs:
		var slot_k: String = pair[0]
		var name_k: String = pair[1]
		if params.has(name_k) and not str(params[name_k]).is_empty():
			var cur_val: String = str(params.get(slot_k, ""))
			if cur_val.is_empty() or _looks_like_entity_id(cur_val):
				params[slot_k] = str(params[name_k])
	return params


static func _looks_like_entity_id(s: String) -> bool:
	if s.length() < 2:
		return false
	var pref: String = s.substr(0, 1)
	if not (pref in ["p", "s", "l", "r", "i", "e"]):
		return false
	return s.substr(1).is_valid_int()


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
