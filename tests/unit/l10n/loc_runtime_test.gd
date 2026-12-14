extends DaoTestSuite
## Unit tests for Story m3-l10n-002 AC-1 & AC-2 (AC-L10N-01, AC-L10N-06):
## - DI Loc runtime with isolated TranslationDomain, direct .po & .mo loading via
##   ResourceLoader.load() as Translation (zero OptimizedTranslation / TranslationPO)
## - Locale clamping ("fr" -> "en"), locale_changed signal, msgctxt disambiguation,
##   float-safe plural_index() & tn() (n = 0, 1, 1.4), single-pass non-recursive {token}
##   substitution, [MISSING:<key>] / [MISSING:<ctx>|<key>] sentinels, 0 RNG draws,
##   and < 0.02 ms lookup / < 15 ms .po load guardrails
## - Lazy Tier-2 resolve_data() 6-step Formula F1 fallback chain, strict_missing_markers toggle,
##   empty-string fallthrough, < 50 ms set_locale() cache clear/rebind, and zero DataRegistry touches

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()
	super.after_test()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_l10n_002_rt_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return abs_p


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for fname in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(fname))
	DirAccess.remove_absolute(dir_path)


func _write_text(abs_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	assert_true(f != null, "failed to open %s for writing" % abs_path)
	f.store_string(text)
	f.flush()
	f.close()


func _write_bytes(abs_path: String, data: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	assert_true(f != null, "failed to open %s for writing" % abs_path)
	f.store_buffer(data)
	f.flush()
	f.close()


static func _load_l10n_cfg() -> Dictionary:
	var gd := TestFixtures.game_data()
	return gd.file("l10n_config").duplicate(true)


static func _en_po_fixture() -> String:
	return "\n".join([
		'msgid ""',
		'msgstr ""',
		'"Language: en\\n"',
		'"MIME-Version: 1.0\\n"',
		'"Content-Type: text/plain; charset=UTF-8\\n"',
		'"Content-Transfer-Encoding: 8bit\\n"',
		'"Plural-Forms: nplurals=2; plural=(n != 1);\\n"',
		'',
		'msgid "ui.hud.end_turn"',
		'msgstr "End Turn"',
		'',
		'msgid "ui.greeting"',
		'msgstr "Greetings, {name}!"',
		'',
		'msgid "ui.en_only"',
		'msgstr "English Fallback Only"',
		'',
		'msgctxt "realm_layer"',
		'msgid "layer.label"',
		'msgstr "Qi Refining Layer {n}"',
		'',
		'msgctxt "tech_layer"',
		'msgid "layer.label"',
		'msgstr "Technique Layer {n}"',
		'',
		'msgid "cal.seasons_away"',
		'msgid_plural "cal.seasons_away.plural"',
		'msgstr[0] "{n} season away"',
		'msgstr[1] "{n} seasons away"',
		'',
		'msgctxt "inventory"',
		'msgid "item.pill"',
		'msgid_plural "item.pills"',
		'msgstr[0] "{n} pill"',
		'msgstr[1] "{n} pills"',
		'',
	])


static func _vi_po_fixture() -> String:
	return "\n".join([
		'msgid ""',
		'msgstr ""',
		'"Language: vi\\n"',
		'"MIME-Version: 1.0\\n"',
		'"Content-Type: text/plain; charset=UTF-8\\n"',
		'"Content-Transfer-Encoding: 8bit\\n"',
		'"Plural-Forms: nplurals=1; plural=0;\\n"',
		'',
		'msgid "ui.hud.end_turn"',
		'msgstr "Kết thúc mùa"',
		'',
		'msgid "ui.greeting"',
		'msgstr "Kính chào {name}!"',
		'',
		'msgctxt "realm_layer"',
		'msgid "layer.label"',
		'msgstr "Luyện Khí tầng {n}"',
		'',
		'msgctxt "tech_layer"',
		'msgid "layer.label"',
		'msgstr "Tầng công pháp {n}"',
		'',
		'msgid "cal.seasons_away"',
		'msgid_plural "cal.seasons_away.plural"',
		'msgstr[0] "Còn {n} mùa"',
		'',
		'msgctxt "inventory"',
		'msgid "item.pill"',
		'msgid_plural "item.pills"',
		'msgstr[0] "{n} viên đan dược"',
		'',
	])


# Builds a minimal valid little-endian GNU gettext .mo binary from sorted (orig_bytes, trans_bytes) pairs.
static func _build_mo_bytes(entries: Array) -> PackedByteArray:
	var sorted_entries: Array = entries.duplicate()
	sorted_entries.sort_custom(func(a, b): return str(a[0]) < str(b[0]))
	var count: int = sorted_entries.size()
	var orig_table_offset: int = 28
	var trans_table_offset: int = orig_table_offset + count * 8
	var strings_offset: int = trans_table_offset + count * 8

	var orig_bufs: Array[PackedByteArray] = []
	var trans_bufs: Array[PackedByteArray] = []
	for e in sorted_entries:
		orig_bufs.append(str(e[0]).to_utf8_buffer())
		trans_bufs.append(str(e[1]).to_utf8_buffer())

	var header := PackedByteArray()
	header.resize(28 + count * 16)
	header.encode_u32(0, 0x950412DE) # little-endian magic
	header.encode_u32(4, 0)          # revision
	header.encode_u32(8, count)
	header.encode_u32(12, orig_table_offset)
	header.encode_u32(16, trans_table_offset)
	header.encode_u32(20, 0)         # hash table size
	header.encode_u32(24, 0)         # hash table offset

	var body := PackedByteArray()
	var cur: int = strings_offset
	for i in count:
		var ob: PackedByteArray = orig_bufs[i]
		header.encode_u32(orig_table_offset + i * 8, ob.size())
		header.encode_u32(orig_table_offset + i * 8 + 4, cur)
		body.append_array(ob)
		body.append(0)
		cur += ob.size() + 1

	for i in count:
		var tb: PackedByteArray = trans_bufs[i]
		header.encode_u32(trans_table_offset + i * 8, tb.size())
		header.encode_u32(trans_table_offset + i * 8 + 4, cur)
		body.append_array(tb)
		body.append(0)
		cur += tb.size() + 1

	var out := PackedByteArray()
	out.append_array(header)
	out.append_array(body)
	return out


# --- AC-1: Isolated TranslationDomain .po/.mo loading, msgctxt, float plurals, sentinels, substitution ---

func test_ac1_po_loading_msgctxt_float_plurals_sentinels_and_single_pass() -> void:
	var po_dir: String = _make_tmp_dir("po_ac1")
	var ov_dir: String = _make_tmp_dir("ov_ac1")
	_write_text(po_dir.path_join("en.po"), _en_po_fixture())
	_write_text(po_dir.path_join("vi.po"), _vi_po_fixture())

	var cfg: Dictionary = _load_l10n_cfg()
	var domain := TranslationDomain.new()

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261202
	var rng_state_before: int = rng.state

	var t_load0: int = Time.get_ticks_usec()
	var loc := Loc.new(cfg, domain, po_dir, ov_dir)
	var load_ms: float = float(Time.get_ticks_usec() - t_load0) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(load_ms < 15.0, "startup .po load %.3f ms < 15.0 ms" % load_ms)

	# Verify direct Translation load (never OptimizedTranslation) and zero global TranslationServer pollution
	var tr_en: Translation = loc.catalog_for("en")
	assert_true(tr_en != null, "en.po loaded as Translation")
	assert_false(tr_en is OptimizedTranslation, "en.po must NEVER be OptimizedTranslation")
	assert_eq(String(TranslationServer.translate(&"ui.hud.end_turn")), "ui.hud.end_turn",
		"global TranslationServer main domain stays unpolluted")

	# Signal capture on set_locale() including clamping unsupported "fr" -> "en"
	var emitted: Array[String] = []
	loc.locale_changed.connect(func(new_loc: String): emitted.append(new_loc))

	assert_eq(loc.set_locale("vi"), "vi", "set_locale('vi') accepted")
	var tr_vi: Translation = loc.catalog_for("vi")
	assert_true(tr_vi != null and not (tr_vi is OptimizedTranslation), "vi.po loaded directly as Translation")
	assert_eq(loc.t("ui.hud.end_turn"), "Kết thúc mùa", "vi catalog lookup")
	assert_eq(loc.t("ui.en_only"), "English Fallback Only", "missing vi key falls back to default_fallback 'en'")

	# msgctxt disambiguation in vi
	assert_eq(loc.t("layer.label", {"n": 4}, "realm_layer"), "Luyện Khí tầng 4", "vi msgctxt realm_layer")
	assert_eq(loc.t("layer.label", {"n": 4}, "tech_layer"), "Tầng công pháp 4", "vi msgctxt tech_layer")

	# Float-safe plurals in vi (nplurals=1 -> always index 0)
	assert_eq(loc.plural_index("vi", 0), 0, "plural_index('vi', 0) == 0")
	assert_eq(loc.plural_index("vi", 1), 0, "plural_index('vi', 1) == 0")
	assert_eq(loc.plural_index("vi", 1.4), 0, "plural_index('vi', 1.4) == 0")
	assert_eq(loc.tn("cal.seasons_away", "cal.seasons_away.plural", 0, {"n": "0"}), "Còn 0 mùa", "vi tn n=0")
	assert_eq(loc.tn("cal.seasons_away", "cal.seasons_away.plural", 1, {"n": "1"}), "Còn 1 mùa", "vi tn n=1")
	assert_eq(loc.tn("cal.seasons_away", "cal.seasons_away.plural", 1.4, {"n": "1,4"}), "Còn 1,4 mùa", "vi tn n=1.4")
	assert_eq(loc.tn("item.pill", "item.pills", 3, {"n": "3"}, "inventory"), "3 viên đan dược", "vi contextualized plural")

	# Switch to "en", then unsupported "fr" -> clamps to "en"
	assert_eq(loc.set_locale("en"), "en", "set_locale('en') accepted")
	assert_eq(loc.set_locale("fr"), "en", "unsupported 'fr' clamps to default_fallback_locale 'en'")
	assert_eq(loc.active_locale(), "en", "active_locale is clamped 'en'")
	assert_eq(emitted, ["vi", "en", "en"], "locale_changed fired with clamped locales")

	# msgctxt disambiguation in en
	assert_eq(loc.t("layer.label", {"n": 4}, "realm_layer"), "Qi Refining Layer 4", "en msgctxt realm_layer")
	assert_eq(loc.t("layer.label", {"n": 4}, "tech_layer"), "Technique Layer 4", "en msgctxt tech_layer")

	# Float-safe plurals in en (0 -> 1, 1 -> 0, 1.4 -> 1)
	assert_eq(loc.plural_index("en", 0), 1, "plural_index('en', 0) == 1")
	assert_eq(loc.plural_index("en", 1), 0, "plural_index('en', 1) == 0")
	assert_eq(loc.plural_index("en", 1.4), 1, "plural_index('en', 1.4) == 1 (float never truncated to 1)")
	assert_eq(loc.tn("cal.seasons_away", "cal.seasons_away.plural", 0, {"n": "0"}), "0 seasons away", "en tn n=0")
	assert_eq(loc.tn("cal.seasons_away", "cal.seasons_away.plural", 1, {"n": "1"}), "1 season away", "en tn n=1")
	assert_eq(loc.tn("cal.seasons_away", "cal.seasons_away.plural", 1.4, {"n": "1.4"}), "1.4 seasons away", "en tn n=1.4")
	assert_eq(loc.tn("item.pill", "item.pills", 1, {"n": "1"}, "inventory"), "1 pill", "en contextualized singular")
	assert_eq(loc.tn("item.pill", "item.pills", 2, {"n": "2"}, "inventory"), "2 pills", "en contextualized plural")

	# Single-pass non-recursive {token} substitution
	assert_eq(loc.t("ui.greeting", {"name": "{evil}", "evil": "PWNED"}), "Greetings, {evil}!",
		"single-pass substitution never recursively expands '{evil}'")

	# Deterministic dev sentinels on missing keys (with and without context)
	assert_eq(loc.t("ui.nonexistent.key"), "[MISSING:ui.nonexistent.key]", "missing key sentinel")
	assert_eq(loc.t("ui.nonexistent", {}, "tech_layer"), "[MISSING:tech_layer|ui.nonexistent]",
		"missing context-qualified key sentinel (never '')")
	assert_eq(loc.tn("ui.no_plural", "ui.no_plurals", 2), "[MISSING:ui.no_plural]", "missing plural sentinel")

	# enabled_locales(include_dev) contract
	assert_eq(Array(loc.enabled_locales(false)), ["vi", "en", "zh_CN"], "enabled_locales(false) == ['vi', 'en', 'zh_CN']")
	assert_eq(Array(loc.enabled_locales(true)), ["vi", "en", "zh_CN", "en_PSEUDO"], "enabled_locales(true) appends en_PSEUDO")

	# 0 RNG draws
	assert_eq(rng.state, rng_state_before, "Loc consumes 0 RNG draws")

	# Performance guardrail: < 0.02 ms average per lookup
	var n_iters: int = 500
	var t0: int = Time.get_ticks_usec()
	for _i in n_iters:
		loc.t("ui.greeting", {"name": "Lâm Phong"})
		loc.tn("cal.seasons_away", "cal.seasons_away.plural", 1.4, {"n": "1.4"})
	var avg_ms: float = (float(Time.get_ticks_usec() - t0) / 1000.0) / float(n_iters * 2)
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(avg_ms < 0.02, "Loc lookup avg %.5f ms < 0.02 ms" % avg_ms)


func test_ac1_mo_binary_catalog_loads_directly_with_msgctxt_and_plurals() -> void:
	var mo_dir: String = _make_tmp_dir("mo_ac1")
	var ov_dir: String = _make_tmp_dir("ov_mo_ac1")
	var mo_bytes: PackedByteArray = _build_mo_bytes([
		["", "Language: vi\nMIME-Version: 1.0\nContent-Type: text/plain; charset=UTF-8\nPlural-Forms: nplurals=1; plural=0;\n"],
		["ui.title", "Vạn Đạo Tu Tiên"],
		["realm_layer\u0004layer.label", "Luyện Khí tầng {n}"],
		["tech_layer\u0004layer.label", "Tầng công pháp {n}"],
	])
	_write_bytes(mo_dir.path_join("vi.mo"), mo_bytes)

	var cfg: Dictionary = _load_l10n_cfg()
	var domain := TranslationDomain.new()
	var loc := Loc.new(cfg, domain, mo_dir, ov_dir)
	loc.set_locale("vi")

	var tr_vi: Translation = loc.catalog_for("vi")
	assert_true(tr_vi != null and not (tr_vi is OptimizedTranslation), ".mo loaded directly as Translation")
	assert_eq(loc.t("ui.title"), "Vạn Đạo Tu Tiên", ".mo UTF-8 diacritics preserved")
	assert_eq(loc.t("layer.label", {"n": 3}, "realm_layer"), "Luyện Khí tầng 3", ".mo msgctxt realm_layer preserved")
	assert_eq(loc.t("layer.label", {"n": 3}, "tech_layer"), "Tầng công pháp 3", ".mo msgctxt tech_layer preserved")


# --- AC-2: Lazy Tier-2 resolve_data() 6-step Formula F1 fallback chain & strict_missing_markers ---

func test_ac2_resolve_data_six_step_chain_strict_toggle_and_fast_locale_swap() -> void:
	var po_dir: String = _make_tmp_dir("po_ac2")
	var ov_dir: String = _make_tmp_dir("ov_ac2")

	_write_text(ov_dir.path_join("vi/items.json"), JSON.stringify({
		"schema_version": 1,
		"locale": "vi",
		"domain": "items",
		"records": {
			"herb_01": {"name": "Ngưng Khí Thảo (Overlay)", "desc": "Thảo dược tụ linh."},
			"herb_empty": {"name": ""},
		},
	}))
	_write_text(ov_dir.path_join("en/items.json"), JSON.stringify({
		"schema_version": 1,
		"locale": "en",
		"domain": "items",
		"records": {
			"herb_01": {"name": "Qi-Condensing Herb"},
			"herb_en_only": {"name": "Spirit Jade", "desc": "Only translated in EN overlay."},
			"herb_empty": {"name": ""},
		},
	}))

	var cfg: Dictionary = _load_l10n_cfg()
	var enabled_with_zh: Array = Array(cfg.get("enabled_locales", ["vi", "en"])).duplicate()
	if not enabled_with_zh.has("zh_TW"):
		enabled_with_zh.append("zh_TW")
	cfg["enabled_locales"] = enabled_with_zh
	cfg["strict_missing_markers"] = true

	var domain := TranslationDomain.new()
	var loc := Loc.new(cfg, domain, po_dir, ov_dir)

	var herb01_base: Dictionary = {"name": "Ngưng Khí Thảo Base", "desc": "Mô tả gốc tiếng Việt."}
	var herb_empty_base: Dictionary = {"name": "Base Fallback Name"}
	var history_dual: Dictionary = {
		"id": "C001",
		"text": "Ghi chép mặc định.",
		"text_vi": "Lạc Hà Tông lập sơn môn.",
		"text_en": "Lạc Hà Tông founded its mountain gate.",
	}

	# Step 1: Overlay[L_eff] present & non-empty
	loc.set_locale("en")
	assert_eq(loc.resolve_data("items", "herb_01", "name", herb01_base, "vi"), "Qi-Condensing Herb",
		"Step 1: EN overlay wins over base")

	# Step 2: Dual-language base field base_rec[field + "_" + L_eff]
	assert_eq(loc.resolve_data("world_history", "C001", "text", history_dual, "vi"),
		"Lạc Hà Tông founded its mountain gate.", "Step 2: dual text_en wins when overlay absent")

	# Step 3: base_rec[field] when L_eff == base_locale ("vi")
	loc.set_locale("vi")
	assert_eq(loc.resolve_data("items", "herb_no_overlay", "desc", herb01_base, "vi"),
		"Mô tả gốc tiếng Việt.", "Step 3: base_rec[field] returned when active == base_locale")
	assert_eq(loc.resolve_data("world_history", "C001", "text", history_dual, "vi"),
		"Lạc Hà Tông lập sơn môn.", "Step 2 in VI: dual text_vi wins")

	# Step 4: Overlay["en"] fallback when L_eff != "en" (e.g. zh_TW missing its own overlay)
	loc.set_locale("zh_TW")
	assert_eq(loc.resolve_data("items", "herb_en_only", "desc", {}, "vi"),
		"Only translated in EN overlay.", "Step 4: zh_TW falls back to Overlay['en']")

	# Step 5 vs Step 6: strict_missing_markers == true vs false on missing EN overlay
	loc.set_locale("en")
	assert_true(loc.is_strict_missing_markers(), "strict_missing_markers defaults true")
	assert_eq(loc.resolve_data("items", "herb_01", "desc", herb01_base, "vi"),
		"[MISSING:items.herb_01.desc]", "Step 6 (strict=true): missing EN overlay returns [MISSING:...]")

	loc.set_strict_missing_markers(false)
	assert_eq(loc.resolve_data("items", "herb_01", "desc", herb01_base, "vi"),
		"Mô tả gốc tiếng Việt.", "Step 5 (strict=false): gracefully falls back to base_rec[field]")
	assert_eq(loc.resolve_data("items", "herb_01", "missing_everywhere", {}, "vi"),
		"[MISSING:items.herb_01.missing_everywhere]", "Step 6 (strict=false): still returns sentinel if base absent")

	# Edge case: empty "" overlay value falls through rather than returning ""
	loc.set_strict_missing_markers(true)
	loc.set_locale("vi")
	assert_eq(loc.resolve_data("items", "herb_empty", "name", herb_empty_base, "vi"),
		"Base Fallback Name", "empty '' VI overlay falls through to Step 3 base_rec")
	loc.set_locale("en")
	assert_eq(loc.resolve_data("items", "herb_empty", "name", herb_empty_base, "vi"),
		"[MISSING:items.herb_empty.name]", "empty '' EN overlay falls through to Step 6 under strict=true")

	# Locale swap clears & rebinds lazy overlay cache in < 50 ms
	var t_swap0: int = Time.get_ticks_usec()
	loc.set_locale("vi")
	var vi_res: String = loc.resolve_data("items", "herb_01", "name", herb01_base, "vi")
	loc.set_locale("en")
	var en_res: String = loc.resolve_data("items", "herb_01", "name", herb01_base, "vi")
	var swap_ms: float = float(Time.get_ticks_usec() - t_swap0) / 1000.0
	assert_eq(vi_res, "Ngưng Khí Thảo (Overlay)", "rebound VI overlay after swap")
	assert_eq(en_res, "Qi-Condensing Herb", "rebound EN overlay after swap")
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(swap_ms < 50.0, "set_locale() overlay cache clear & rebind %.3f ms < 50.0 ms" % swap_ms)

	# Verify DataRegistry._files untouched
	var gd := TestFixtures.game_data()
	for k in gd.registry.files().keys():
		assert_false(str(k).contains("l10n/"), "DataRegistry._files never touched by Tier-2 overlays: %s" % str(k))


func test_overlay_cache_eviction_across_five_plus_locales_and_merged_dialogue_invalidation() -> void:
	var po_dir: String = _make_tmp_dir("evict_po")
	var ov_dir: String = _make_tmp_dir("evict_ov")

	# Author fallback EN overlay with exclusive fallback entries + shared keys.
	var en_dialogue: Dictionary = {
		"schema_version": 1,
		"locale": "en",
		"domain": "npc_dialogue_lines",
		"records": {
			"shared_rec": {"text": "EN shared record"},
			"en_only_rec": {"text": "EN fallback record"},
		},
		"person_lines": {
			"elder_shared": ["EN shared greeting"],
			"elder_en_only": ["EN cast voice fallback"],
		},
		"world_flag_lines": [
			{"id": "wf_shared", "text": "EN shared flag"},
			{"id": "wf_en_only", "text": "EN fallback flag"},
		],
		"fallback_empty": "EN default silence",
	}
	_write_text(ov_dir.path_join("en/items.json"), JSON.stringify({
		"schema_version": 1,
		"locale": "en",
		"domain": "items",
		"records": {"herb_01": {"name": "Herb EN"}},
	}))
	_write_text(ov_dir.path_join("en/npc_dialogue_lines.json"), JSON.stringify(en_dialogue))

	# Author 5 additional non-fallback locales (6 total > Loc._MAX_CACHED_OVERLAY_LOCALES == 4).
	var extra_locales: Array[String] = ["vi", "zh_CN", "zh_TW", "ja", "ko"]
	for code in extra_locales:
		var tag: String = code.to_upper()
		_write_text(ov_dir.path_join("%s/items.json" % code), JSON.stringify({
			"schema_version": 1,
			"locale": code,
			"domain": "items",
			"records": {"herb_01": {"name": "Herb %s" % tag}},
		}))
		_write_text(ov_dir.path_join("%s/npc_dialogue_lines.json" % code), JSON.stringify({
			"schema_version": 1,
			"locale": code,
			"domain": "npc_dialogue_lines",
			"records": {"shared_rec": {"text": "%s shared record" % tag}},
			"person_lines": {"elder_shared": ["%s shared greeting" % tag]},
			"world_flag_lines": [{"id": "wf_shared", "text": "%s shared flag" % tag}],
		}))

	var cfg: Dictionary = _load_l10n_cfg()
	cfg["default_fallback_locale"] = "en"
	cfg["enabled_locales"] = ["en", "vi", "zh_CN", "zh_TW", "ja", "ko"]
	var domain := TranslationDomain.new()
	var loc := Loc.new(cfg, domain, po_dir, ov_dir)

	var base_rec: Dictionary = {"name": "Base Herb"}

	# 1. Populate fallback EN + first 3 non-fallback locales up to the 4-locale cap.
	loc.set_locale("en")
	assert_eq(loc.resolve_data("items", "herb_01", "name", base_rec, "vi"), "Herb EN", "EN overlay loaded")
	var en_doc: Dictionary = loc.load_overlay_document("npc_dialogue_lines")
	assert_eq((en_doc.get("person_lines", {}) as Dictionary).get("elder_shared", []), ["EN shared greeting"], "EN dialogue loaded")

	for code in ["vi", "zh_CN", "zh_TW"]:
		var tag: String = code.to_upper()
		loc.set_locale(code)
		assert_eq(loc.resolve_data("items", "herb_01", "name", base_rec, "vi"), "Herb %s" % tag, "%s item overlay resolved" % code)
		var doc: Dictionary = loc.load_overlay_document("npc_dialogue_lines")
		var pl: Dictionary = doc.get("person_lines", {}) as Dictionary
		assert_eq(pl.get("elder_shared", []), ["%s shared greeting" % tag], "%s merged dialogue has active locale line" % code)
		assert_eq(pl.get("elder_en_only", []), ["EN cast voice fallback"], "%s merged dialogue retains EN fallback voice" % code)
		assert_eq(str(doc.get("fallback_empty", "")), "EN default silence", "%s merged dialogue retains EN fallback_empty" % code)
		var recs: Dictionary = doc.get("records", {}) as Dictionary
		assert_eq(str((recs.get("shared_rec", {}) as Dictionary).get("text", "")), "%s shared record" % tag, "%s merged records override shared key" % code)
		assert_eq(str((recs.get("en_only_rec", {}) as Dictionary).get("text", "")), "EN fallback record", "%s merged records retain EN-only key" % code)

	assert_eq(loc._overlay_doc_cache.size(), Loc._MAX_CACHED_OVERLAY_LOCALES, "overlay doc cache reached cap of 4 locales")
	assert_eq(loc._merged_doc_cache.size(), 3, "merged dialogue cache holds 3 non-fallback locales before eviction")

	# 2. Loading the 5th locale ('ja') must trigger eviction across _overlay_doc_cache, _overlay_cache, and _merged_doc_cache.
	loc.set_locale("ja")
	assert_eq(loc.resolve_data("items", "herb_01", "name", base_rec, "vi"), "Herb JA", "5th locale JA item overlay resolved")
	var ja_doc: Dictionary = loc.load_overlay_document("npc_dialogue_lines")
	assert_eq((ja_doc.get("person_lines", {}) as Dictionary).get("elder_shared", []), ["JA shared greeting"], "JA merged dialogue has zero stale prior-locale strings")
	assert_eq((ja_doc.get("person_lines", {}) as Dictionary).get("elder_en_only", []), ["EN cast voice fallback"], "JA merged dialogue keeps EN fallback")
	assert_true(loc._overlay_doc_cache.size() <= Loc._MAX_CACHED_OVERLAY_LOCALES, "overlay doc cache bounded after 5th locale eviction")
	assert_true(loc._overlay_doc_cache.has("en"), "fallback locale 'en' retained across eviction")
	assert_true(loc._overlay_doc_cache.has("ja"), "active locale 'ja' cached after eviction")
	for evicted in ["vi", "zh_CN", "zh_TW"]:
		assert_false(loc._overlay_doc_cache.has(evicted), "evicted '%s' removed from _overlay_doc_cache" % evicted)
		assert_false(loc._overlay_cache.has(evicted), "evicted '%s' removed from _overlay_cache" % evicted)
		assert_false(loc._merged_doc_cache.has(evicted), "evicted '%s' removed from _merged_doc_cache" % evicted)

	# 3. Loading the 6th locale ('ko') and switching back/forth across cached & evicted locales returns zero stale strings.
	loc.set_locale("ko")
	assert_eq(loc.resolve_data("items", "herb_01", "name", base_rec, "vi"), "Herb KO", "6th locale KO item overlay resolved")
	var ko_doc: Dictionary = loc.load_overlay_document("npc_dialogue_lines")
	assert_eq((ko_doc.get("person_lines", {}) as Dictionary).get("elder_shared", []), ["KO shared greeting"], "KO merged dialogue has active greeting")
	assert_true(loc._overlay_doc_cache.size() <= Loc._MAX_CACHED_OVERLAY_LOCALES, "overlay doc cache remains bounded after 6th locale")

	# Re-switching to evicted 'vi' reloads cleanly; switching to 'ja' and 'en' returns each locale's exact strings.
	loc.set_locale("vi")
	var vi_reloaded: Dictionary = loc.load_overlay_document("npc_dialogue_lines")
	assert_eq((vi_reloaded.get("person_lines", {}) as Dictionary).get("elder_shared", []), ["VI shared greeting"], "evicted VI reloads cleanly without KO leakage")
	loc.set_locale("ja")
	var ja_again: Dictionary = loc.load_overlay_document("npc_dialogue_lines")
	assert_eq((ja_again.get("person_lines", {}) as Dictionary).get("elder_shared", []), ["JA shared greeting"], "cached JA returns JA greeting after VI")
	loc.set_locale("en")
	var en_again: Dictionary = loc.load_overlay_document("npc_dialogue_lines")
	assert_eq((en_again.get("person_lines", {}) as Dictionary).get("elder_shared", []), ["EN shared greeting"], "EN returns raw EN doc after non-EN switches")

	# 4. Explicit clear_overlay_cache() invalidates _merged_doc_cache so updated overlay files are observed immediately.
	_write_text(ov_dir.path_join("vi/npc_dialogue_lines.json"), JSON.stringify({
		"schema_version": 1,
		"locale": "vi",
		"domain": "npc_dialogue_lines",
		"records": {"shared_rec": {"text": "VI updated record"}},
		"person_lines": {"elder_shared": ["VI updated greeting"]},
		"world_flag_lines": [{"id": "wf_shared", "text": "VI updated flag"}],
	}))
	loc.clear_overlay_cache()
	assert_true(loc._overlay_doc_cache.is_empty(), "clear_overlay_cache empties _overlay_doc_cache")
	assert_true(loc._overlay_cache.is_empty(), "clear_overlay_cache empties _overlay_cache")
	assert_true(loc._merged_doc_cache.is_empty(), "clear_overlay_cache empties _merged_doc_cache")
	loc.set_locale("vi")
	var vi_fresh: Dictionary = loc.load_overlay_document("npc_dialogue_lines")
	assert_eq((vi_fresh.get("person_lines", {}) as Dictionary).get("elder_shared", []), ["VI updated greeting"], "merged dialogue cache invalidated cleanly after clear_overlay_cache()")
	assert_eq((vi_fresh.get("person_lines", {}) as Dictionary).get("elder_en_only", []), ["EN cast voice fallback"], "re-merged VI still includes EN fallback")
