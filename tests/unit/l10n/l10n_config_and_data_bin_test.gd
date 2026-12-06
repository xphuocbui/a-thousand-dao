extends DaoTestSuite
## Unit tests for Story m3-l10n-001 AC-1 & AC-4:
## - l10n_config.json SSOT, frozen GameData load, ui_windows.json:settings.locale (no static options),
##   and 0-byte assets/data/l10n/ exclusion from DataRegistry._files and RatingWorkerPool data.bin.
## - Dev-only #33 autoplay.gd structured out.chance + #36 TerminalApp._style() tag decoupling +
##   terminal_views.gd stale copy verification.

const _Autoplay := preload("res://tools/balance/autoplay.gd")

var _tmp_dirs: Array[String] = []
var _sessions: Array[GameSession] = []
var _seq: int = 0


func after_test() -> void:
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions.clear()
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_l10n_001_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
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


static func _write_text(abs_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	assert(f != null, "failed to open %s for writing" % abs_path)
	f.store_string(text)
	f.flush()
	f.close()


# --- AC-1: l10n_config.json SSOT, ui_windows.json:settings.locale & 0-byte data.bin exclusion ---

func test_l10n_config_and_glossary_load_frozen_with_complete_profiles() -> void:
	var gd := GameData.load_from("res://assets/data")
	assert_true(gd.registry.errors.is_empty(), "GameData.load_from has 0 errors: %s" % str(gd.registry.errors))
	gd.freeze()

	assert_true(gd.registry.has_file("l10n_config"), "l10n_config loaded")
	assert_true(gd.registry.has_file("glossary"), "glossary loaded")

	var cfg: Dictionary = gd.file("l10n_config")
	assert_true(DataRegistry.is_json_int(cfg.get("schema_version")), "l10n_config schema_version is JSON int")
	assert_eq(int(cfg.get("schema_version", 0)), 1, "l10n_config schema_version == 1")
	assert_eq(Array(cfg.get("enabled_locales", [])), ["vi", "en", "zh_CN"], "enabled_locales SSOT == ['vi', 'en', 'zh_CN']")
	assert_eq(str(cfg.get("default_fallback_locale", "")), "en", "default_fallback_locale == 'en'")
	assert_true(bool(cfg.get("strict_missing_markers", false)), "strict_missing_markers == true")
	assert_near(float(cfg.get("expansion_budget_pct", 0.0)), 0.40, 1e-9, "expansion_budget_pct == 0.40")
	assert_near(float(cfg.get("pseudo_expansion_pct", 0.0)), 0.40, 1e-9, "pseudo_expansion_pct == 0.40")

	var typo: Dictionary = Dictionary(cfg.get("typography", {}))
	assert_near(float(typo.get("min_diacritic_line_height_ratio", 0.0)), 1.35, 1e-9, "min diacritic ratio 1.35")
	assert_near(float(typo.get("max_diacritic_line_height_ratio", 0.0)), 1.55, 1e-9, "max diacritic ratio 1.55")

	var gates: Dictionary = Dictionary(cfg.get("ci_gates", {}))
	assert_near(float(gates.get("min_ui_coverage_alpha", 0.0)), 1.0, 1e-9, "min_ui_coverage_alpha == 1.0")
	assert_near(float(gates.get("min_data_p0_coverage_alpha", 0.0)), 1.0, 1e-9, "min_data_p0_coverage_alpha == 1.0")
	assert_near(float(gates.get("min_data_p1_coverage_launch", 0.0)), 1.0, 1e-9, "min_data_p1_coverage_launch == 1.0")

	var profiles: Dictionary = Dictionary(cfg.get("locale_profiles", {}))
	var required_profile_keys := [
		"native_name", "sep_thou", "sep_dec", "short_tiers", "lt_units_full", "lt_units_z1",
		"ordinal_mode", "seasons", "address_mode", "supported_tokens", "nplurals", "has_parenthetical_gloss",
	]
	for loc_code in ["vi", "en", "zh_CN", "zh_TW"]:
		assert_true(profiles.has(loc_code), "locale_profiles has '%s'" % loc_code)
		var p: Dictionary = profiles[loc_code]
		for k in required_profile_keys:
			assert_true(p.has(k), "locale_profiles['%s'] has '%s'" % [loc_code, k])
		assert_eq(Array(p["lt_units_full"]).size(), 4, "%s lt_units_full has 4 tiers" % loc_code)
		assert_eq(Array(p["lt_units_z1"]).size(), 4, "%s lt_units_z1 has 4 tiers" % loc_code)
		assert_eq(Array(p["seasons"]).size(), 4, "%s seasons has 4 seasons" % loc_code)
		# short_tiers sorted descending by min
		var tiers: Array = Array(p["short_tiers"])
		assert_true(tiers.size() >= 2, "%s has >= 2 short_tiers" % loc_code)
		for ti in range(1, tiers.size()):
			assert_true(float(tiers[ti - 1]["min"]) > float(tiers[ti]["min"]), "%s short_tiers sorted desc" % loc_code)

	# ZH short_tiers must use 10^8 and 10^4 divisors
	for zh_code in ["zh_CN", "zh_TW"]:
		var zt: Array = Array(profiles[zh_code]["short_tiers"])
		assert_eq(int(zt[0]["div"]), 100000000, "%s top short_tier div == 10^8" % zh_code)
		assert_eq(int(zt[1]["div"]), 10000, "%s second short_tier div == 10^4" % zh_code)

	# ui_windows.json:settings.locale has default == "en" and strictly NO static "options" array
	var ui_win_settings: Dictionary = Dictionary(gd.file("ui_windows").get("settings", {}))
	assert_true(ui_win_settings.has("locale"), "ui_windows.settings has locale")
	var loc_setting: Dictionary = Dictionary(ui_win_settings["locale"])
	assert_eq(str(loc_setting.get("default", "")), "en", "ui_windows.settings.locale.default == 'en'")
	assert_false(loc_setting.has("options"), "ui_windows.settings.locale must NOT duplicate a static options array")

	# Recursive freeze check (Godot 4.7.1 make_read_only post-order)
	assert_true(cfg.is_read_only(), "frozen l10n_config root is read-only")
	assert_true(profiles.is_read_only(), "frozen locale_profiles dict is read-only")
	assert_true((profiles["vi"] as Dictionary).is_read_only(), "frozen locale_profiles['vi'] is read-only")
	assert_true((profiles["vi"]["short_tiers"] as Array).is_read_only(), "frozen short_tiers array is read-only")
	assert_true(gd.file("glossary").is_read_only(), "frozen glossary root is read-only")


func test_l10n_subdirectories_add_zero_entries_and_zero_bytes_to_data_bin() -> void:
	# Mirror a clean top-level data dir vs identical dir with populated l10n/vi/ and l10n/en/ overlays.
	var dir_clean: String = _make_tmp_dir("data_clean")
	var dir_with_l10n: String = _make_tmp_dir("data_with_l10n")
	for stem in ["l10n_config.json", "glossary.json", "ui_windows.json", "ui_terms.json", "character_stat_labels.json"]:
		var raw: String = FileAccess.get_file_as_string("res://assets/data/" + stem)
		_write_text(dir_clean.path_join(stem), raw)
		_write_text(dir_with_l10n.path_join(stem), raw)

	# Populate substantial Tier-2 fixture files under l10n/vi/ and l10n/en/ (> 16 KB combined).
	var big_records: Dictionary = {}
	for i in 120:
		big_records["rec_%03d" % i] = {
			"name": "Linh Thảo Mẫu %d — 靈草樣本" % i,
			"desc": "Một đoạn mô tả dài cho vật phẩm thử nghiệm bản địa hóa tầng hai số %d." % i,
		}
	var vi_overlay: String = JSON.stringify({"schema_version": 1, "locale": "vi", "domain": "items", "records": big_records})
	var en_overlay: String = JSON.stringify({"schema_version": 1, "locale": "en", "domain": "items", "records": big_records})
	_write_text(dir_with_l10n.path_join("l10n/vi/items.json"), vi_overlay)
	_write_text(dir_with_l10n.path_join("l10n/en/items.json"), en_overlay)

	var gd_clean := GameData.load_from(dir_clean)
	var gd_l10n := GameData.load_from(dir_with_l10n)
	assert_true(gd_clean.registry.errors.is_empty(), "clean fixture loads with 0 errors")
	assert_true(gd_l10n.registry.errors.is_empty(), "l10n fixture loads with 0 errors")

	# Verify 0 l10n/ keys in DataRegistry.files()
	for k in gd_l10n.registry.files().keys():
		assert_false(str(k).contains("l10n/"), "DataRegistry.files() contains no l10n/ key: %s" % str(k))
		assert_true(str(k) != "items", "overlay items.json never enters top-level DataRegistry.files()")
	assert_eq(gd_l10n.registry.files().keys(), gd_clean.registry.files().keys(), "identical top-level registry keys")

	# Serialize via RatingWorkerPool._prepare() and assert exact 0-byte data.bin delta.
	var pool_clean := RatingWorkerPool.new(gd_clean, 1, 10.0)
	var pool_l10n := RatingWorkerPool.new(gd_l10n, 1, 10.0)
	assert_true(pool_clean._prepare(), "clean RatingWorkerPool._prepare() succeeds")
	assert_true(pool_l10n._prepare(), "l10n RatingWorkerPool._prepare() succeeds")
	var bytes_clean: PackedByteArray = FileAccess.get_file_as_bytes(pool_clean._data_file)
	var bytes_l10n: PackedByteArray = FileAccess.get_file_as_bytes(pool_l10n._data_file)
	assert_true(bytes_clean.size() > 0, "data.bin written and non-empty")
	assert_eq(bytes_l10n.size() - bytes_clean.size(), 0, "data.bin byte delta with l10n/ overlays is strictly 0")
	assert_eq(bytes_l10n, bytes_clean, "data.bin is bit-identical with or without assets/data/l10n/ overlays")

	# Clean up pool temp snapshot folders immediately
	_rm_tree(pool_clean._root)
	_rm_tree(pool_l10n._root)


# --- AC-4: #33 autoplay.gd structured out.chance & #36 TerminalApp._style() decoupling ---

func test_breakthrough_returns_structured_chance_and_autoplay_reads_it_directly() -> void:
	var gd := TestFixtures.game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(4242, {"mode": "custom", "name": "Thử", "gender": "male", "origin": "tan_tu", "thien_phu": {}, "purities": {"hoa": 86, "kim": 40}, "variants": [], "edge": false})
	s.pending_event = {}
	_sessions.append(s)

	# Refused breakthrough (not at bottleneck) returns clean structured dict without crashing
	var refused: Dictionary = s.breakthrough(true)
	assert_false(bool(refused.get("ok", true)), "not-at-bottleneck breakthrough fails cleanly")
	assert_near(_Autoplay.Runner.resolve_breakthrough_odds(refused, 0.25), 0.25, 1e-9,
		"resolve_breakthrough_odds handles refused dict cleanly")

	# Move player to Qi Refining bottleneck and run breakthrough(true)
	var c: Character = s.player
	c.realm_index = 0
	c.level = Ladder.band(gd, 0)[1]
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(gd, c.level)
	c.tu_vi = Ladder.bar_cost(gd, 0)
	c.age = 40.0
	var expected_chance: float = CultivationRules.breakthrough_chance(c, gd, s.sheet(), -1, false).total

	var out: Dictionary = s.breakthrough(true)
	assert_true(bool(out.get("ok", false)), "bottleneck breakthrough succeeds as action")
	assert_true(out.has("chance"), "breakthrough() result includes structured numeric 'chance'")
	assert_true(out["chance"] is float, "chance is float")
	var ch: float = float(out["chance"])
	assert_true(ch >= 0.0 and ch <= 1.0, "chance in [0.0, 1.0]")
	assert_near(ch, expected_chance, 1e-9, "returned chance matches computed breakthrough probability")

	# Autoplay reads out.chance directly (ignoring pre_odds sentinel -1.0 and ignoring prose!)
	assert_near(_Autoplay.Runner.resolve_breakthrough_odds(out, -1.0), expected_chance, 1e-9,
		"autoplay.gd reads structured out.chance directly")

	# Breakthrough result also carries structured line_meta tags
	var line_meta: Array = Array(out.get("line_meta", []))
	assert_eq(line_meta.size(), Array(out.get("lines", [])).size(), "line_meta matches lines count")
	var has_outcome_tag: bool = line_meta.any(func(m):
		return m is Dictionary and str((m as Dictionary).get("kind", "")) in ["breakthrough_success", "breakthrough_fail"]
	)
	assert_true(has_outcome_tag, "line_meta tags breakthrough outcome without prose scraping")

	# Verify zero Loc imports in gameplay GameSession
	var gs_src: String = FileAccess.get_file_as_string("res://src/gameplay/session/game_session.gd")
	assert_false(gs_src.contains("Loc."), "game_session.gd never imports or calls Loc")


func test_terminal_app_style_uses_structured_kind_metadata_not_prose_substrings() -> void:
	var gd := TestFixtures.game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var io := TerminalIO.new()
	io.capture = true
	io.scripted_only = true
	io.color = true
	var app := TerminalApp.new(gd, llm, io)

	# Structured {kind, text} metadata drives ANSI colours regardless of prose language/wording
	var ok_s: String = app._style({"kind": "breakthrough_success", "text": "Neutral copy A"})
	assert_true(ok_s.contains("\u001b[1;32m"), "breakthrough_success paints bold green (1;32)")
	var fail_s: String = app._style({"kind": "breakthrough_fail", "text": "Neutral copy B"})
	assert_true(fail_s.contains("\u001b[31m"), "breakthrough_fail paints red (31)")
	var qd_s: String = app._style({"kind": "qi_deviation", "text": "Neutral copy C"})
	assert_true(qd_s.contains("\u001b[31m"), "qi_deviation paints red (31)")
	var bn_s: String = app._style({"kind": "bottleneck", "text": "Neutral copy D"})
	assert_true(bn_s.contains("\u001b[1;33m"), "bottleneck paints bold yellow (1;33)")
	var rum_s: String = app._style({"kind": "rumor", "text": "Neutral copy E"})
	assert_true(rum_s.contains("\u001b[2m"), "rumor paints dim (2)")
	var tag_s: String = app._style({"tag": "warning", "text": "Tag alias copy"})
	assert_true(tag_s.contains("\u001b[1;33m"), "tag alias also works")

	# Legacy prose substrings WITHOUT structured kind must NOT trigger ANSI colouring
	for legacy_prose in ["THÀNH CÔNG", "Breakthrough failed: x", "Bình cảnh!", "Tẩu hỏa nhập ma!", "  [tin đồn] x", "wounded"]:
		var styled: String = app._style(legacy_prose)
		assert_eq(styled, legacy_prose, "untagged legacy prose <%s> is NOT substring-matched" % legacy_prose)

	# _r() handles structured line_meta and plain error dicts cleanly
	io.captured.clear()
	app._r({
		"ok": true,
		"lines": ["Done", "Blocked"],
		"line_meta": [
			{"kind": "breakthrough_success", "text": "Done"},
			{"kind": "bottleneck", "text": "Blocked"},
		],
	})
	assert_eq(io.captured.size(), 2, "_r emitted both line_meta lines")
	assert_true(io.captured[0].contains("\u001b[1;32m"), "_r styled first line green")
	assert_true(io.captured[1].contains("\u001b[1;33m"), "_r styled second line yellow")

	# terminal_views.gd contains zero stale "not yet the world you play in" copy
	var tv_src: String = FileAccess.get_file_as_string("res://src/debug_terminal/terminal_views.gd")
	assert_false(tv_src.contains("not yet the world you play in"), "terminal_views.gd has no stale continent copy")
