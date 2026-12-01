extends DaoTestSuite
## Unit tests for Story m3-l10n-002 AC-3 (AC-L10N-08, AC-L10N-09):
## - Profile-driven LocaleFormat across vi, en, zh_CN, and zh_TW (zero 2-branch locale switches)
## - Numbers, data-driven short_tiers (ZH 10^4/10^8 & negative truncation toward zero),
##   Market #20 F5 decompose_lt (lossless 4-tuple, zero guard, signed deltas, Z1 Compact Graded),
##   ordinals (n <= 0 -> "—"), calendar, lifespan/years_left, Breakdown.to_dict().steps,
##   and the 5 relocated GameData display helpers (retiring "[Hỏa]" and "%s years %s")

static func _make_loc_with_all_profiles() -> Loc:
	var gd := TestFixtures.game_data()
	var cfg: Dictionary = gd.file("l10n_config").duplicate(true)
	cfg["enabled_locales"] = ["vi", "en", "zh_CN", "zh_TW"]
	var domain := TranslationDomain.new()
	return Loc.new(cfg, domain, "", "", gd)


func test_ac3_no_hardcoded_locale_branches_or_forbidden_apis_in_l10n_runtime() -> void:
	var banned_patterns: Array[String] = [
		'locale == "vi"',
		"locale == 'vi'",
		'begins_with("vi")',
		"begins_with('vi')",
		"OptimizedTranslation",
		"TranslationPO",
	]
	for path in ["res://src/ui/l10n/loc.gd", "res://src/ui/l10n/locale_format.gd"]:
		var src: String = FileAccess.get_file_as_string(path)
		assert_true(not src.is_empty(), "%s readable" % path)
		for line in src.split("\n"):
			var code: String = line.split("#")[0]
			for pat in banned_patterns:
				assert_false(code.contains(pat), "%s must not contain '%s' in code: %s" % [path, pat, line])


func test_ac3_numbers_and_data_driven_short_tiers_including_zh_and_negatives() -> void:
	var loc := _make_loc_with_all_profiles()
	var fmt := loc.fmt

	# English
	loc.set_locale("en")
	assert_eq(fmt.format_int(1240), "1,240", "en format_int(1240)")
	assert_eq(fmt.format_int(-1240), "-1,240", "en format_int(-1240)")
	assert_eq(fmt.format_decimal(1.5, 1), "1.5", "en format_decimal(1.5, 1)")
	assert_eq(fmt.format_decimal(1240.5, 1), "1,240.5", "en format_decimal(1240.5, 1)")
	assert_eq(fmt.format_decimal(-0.0, 1), "0.0", "en -0.0 normalized")
	assert_eq(fmt.format_pct(12.5, 1, true), "+12.5%", "en format_pct signed")
	assert_eq(fmt.format_pct(62.0, 0, false), "62%", "en format_pct unsigned")
	assert_eq(fmt.format_signed(20.0, 0), "+20", "en format_signed(+20)")
	assert_eq(fmt.format_signed(-1240.0, 0), "-1,240", "en format_signed(-1240)")
	assert_eq(fmt.format_short_number(123456.0), "123k", "en short 123456")
	assert_eq(fmt.format_short_number(1200000.0), "1.2M", "en short 1.2M")
	assert_eq(fmt.format_short_number(-99999.9), "-99,999", "en negative truncates toward zero (-99,999)")
	assert_eq(fmt.format_short_number(-100000.9), "-100k", "en negative truncates toward zero (-100k)")

	# Vietnamese
	loc.set_locale("vi")
	assert_eq(fmt.format_int(1240), "1.240", "vi format_int(1240)")
	assert_eq(fmt.format_decimal(1.5, 1), "1,5", "vi format_decimal(1.5, 1)")
	assert_eq(fmt.format_pct(12.5, 1, true), "+12,5%", "vi format_pct signed")
	assert_eq(fmt.format_short_number(123456.0), "123N", "vi short 123456")
	assert_eq(fmt.format_short_number(1200000.0), "1,2Tr", "vi short 1.2M")
	assert_eq(fmt.format_short_number(-99999.9), "-99.999", "vi negative truncates toward zero")
	assert_eq(fmt.format_short_number(-100000.9), "-100N", "vi negative short truncates toward zero")

	# Simplified Chinese (div = 10^4 / 10^8)
	loc.set_locale("zh_CN")
	assert_eq(fmt.format_int(1240), "1,240", "zh_CN format_int(1240)")
	assert_eq(fmt.format_decimal(1.5, 1), "1.5", "zh_CN format_decimal(1.5, 1)")
	assert_eq(fmt.format_short_number(123000.0), "12.3万", "zh_CN short 123,000 == 12.3万")
	assert_eq(fmt.format_short_number(120000000.0), "1.2亿", "zh_CN short 120,000,000 == 1.2亿")

	# Traditional Chinese (div = 10^4 / 10^8)
	loc.set_locale("zh_TW")
	assert_eq(fmt.format_short_number(123000.0), "12.3萬", "zh_TW short 123,000 == 12.3萬")
	assert_eq(fmt.format_short_number(120000000.0), "1.2億", "zh_TW short 120,000,000 == 1.2億")


func test_ac3_decompose_lt_lossless_and_exact_z1_compact_graded() -> void:
	var loc := _make_loc_with_all_profiles()
	var fmt := loc.fmt

	var samples: Array[float] = [
		0.0, -125.0, 456.0, 4567.0, 9999.0, 99999.0,
		234567.0, 999999.0, 1000050.0, 1234567.0, 999999999.0, 1000000000.0,
	]
	for v in samples:
		var parts: Dictionary = LocaleFormat.decompose_lt_parts(v, v < 0.0)
		var recon: int = (
			1000000 * int(parts["cuc"])
			+ 10000 * int(parts["thuong"])
			+ 100 * int(parts["trung"])
			+ int(parts["ha"])
		)
		assert_eq(recon, int(parts["abs"]), "lossless 4-tuple reconstruction for %.0f" % v)

	# Zero guard never returns ""
	loc.set_locale("vi")
	assert_eq(fmt.decompose_lt(0.0, "graded"), "0 Hạ", "vi graded zero")
	assert_eq(fmt.decompose_lt(0.0, "graded_z1"), "0H", "vi graded_z1 zero")
	assert_eq(fmt.decompose_lt(0.0, "plain"), "0 linh thạch", "vi plain zero")
	assert_eq(fmt.decompose_lt(0.0, "plain_z1"), "0", "vi plain_z1 zero")

	# Signed delta truncation toward zero (-125 and -125.9)
	assert_eq(fmt.decompose_lt(-125.0, "graded", true), "-1 Trung 25 Hạ", "vi delta -125")
	assert_eq(fmt.decompose_lt(-125.9, "graded", true), "-1 Trung 25 Hạ", "vi delta -125.9 truncates toward zero")
	assert_eq(fmt.decompose_lt(125.0, "graded", true), "+1 Trung 25 Hạ", "vi positive delta +125")

	# Full Plain & Full Graded
	assert_eq(fmt.decompose_lt(1234567.0, "plain"), "1.234.567 linh thạch", "vi full plain")
	assert_eq(fmt.decompose_lt(1234567.0, "graded"), "1 Cực 23 Thượng 45 Trung 67 Hạ", "vi full graded")
	assert_eq(fmt.decompose_lt(124500.0, "plain_z1"), "124N", "vi plain_z1")

	# Exact integer-tenths Z1 Compact Graded in VI
	var expected_vi_z1 := {
		0.0: "0H",
		456.0: "4,5Tr",
		4567.0: "45Tr",
		9999.0: "99Tr",
		99999.0: "9,9Th",
		234567.0: "23Th",
		999999.0: "99Th",
		1000050.0: "1C",
		1234567.0: "1,2C",
		999999999.0: "999C",
		1000000000.0: "1kC",
	}
	for amt in expected_vi_z1:
		assert_eq(fmt.decompose_lt(float(amt), "graded_z1"), str(expected_vi_z1[amt]),
			"vi graded_z1 for %.0f" % float(amt))

	# English parity
	loc.set_locale("en")
	assert_eq(fmt.decompose_lt(0.0, "graded"), "0 Lower", "en graded zero")
	assert_eq(fmt.decompose_lt(-125.0, "graded", true), "-1 Mid 25 Lower", "en delta -125")
	assert_eq(fmt.decompose_lt(124500.0, "plain"), "124,500 Spirit Stones", "en full plain")
	assert_eq(fmt.decompose_lt(124500.0, "plain_z1"), "124k", "en plain_z1")
	assert_eq(fmt.decompose_lt(1234567.0, "graded"), "1 Supreme 23 High 45 Mid 67 Lower", "en full graded")

	var expected_en_z1 := {
		0.0: "0L",
		456.0: "4.5M",
		4567.0: "45M",
		9999.0: "99M",
		99999.0: "9.9H",
		234567.0: "23H",
		999999.0: "99H",
		1000050.0: "1S",
		1234567.0: "1.2S",
		999999999.0: "999S",
		1000000000.0: "1kS",
	}
	for amt in expected_en_z1:
		assert_eq(fmt.decompose_lt(float(amt), "graded_z1"), str(expected_en_z1[amt]),
			"en graded_z1 for %.0f" % float(amt))

	# Never mutates character linh_thach
	var c := Character.new()
	c.linh_thach = 1234567
	var _s: String = fmt.decompose_lt(float(c.linh_thach), "graded_z1")
	assert_eq(c.linh_thach, 1234567, "decompose_lt never mutates Character.linh_thach")


func test_ac3_ordinals_calendar_and_lifespan() -> void:
	var loc := _make_loc_with_all_profiles()
	var fmt := loc.fmt
	var inputs: Array[int] = [-3, 0, 1, 2, 3, 11, 12, 13, 21, 1240]

	loc.set_locale("en")
	var en_ords: Array[String] = []
	for n in inputs:
		en_ords.append(fmt.format_ordinal(n))
	assert_eq(en_ords, ["—", "—", "1st", "2nd", "3rd", "11th", "12th", "13th", "21st", "1,240th"], "en ordinals")
	assert_eq(fmt.season_name(-1), "Winter", "en season(-1) == Winter")
	assert_eq(fmt.season_name(0), "Spring", "en season(0) == Spring")
	assert_eq(fmt.season_name(1), "Summer", "en season(1) == Summer")
	assert_eq(fmt.season_name(2), "Autumn", "en season(2) == Autumn")
	assert_eq(fmt.season_name(3), "Winter", "en season(3) == Winter")
	assert_eq(fmt.season_name(4), "Spring", "en season(4) == Spring")
	assert_eq(fmt.format_date(1204, 0, false), "Year 1204, Spring", "en full date")
	assert_eq(fmt.format_date(1204, 0, true), "1204, Spring", "en compact date")
	assert_eq(fmt.years_left_text(64.0, 200.0), "136 y", "en years_left_text(64, 200)")
	assert_eq(fmt.years_left_text(250.0, 200.0), "0 y", "en years_left_text clamps at 0")
	assert_eq(fmt.lifespan_text(84.7, 220.9), "84 / 220", "en lifespan_text")

	loc.set_locale("vi")
	var vi_ords: Array[String] = []
	for n in inputs:
		vi_ords.append(fmt.format_ordinal(n))
	assert_eq(vi_ords, ["—", "—", "Hạng 1", "Hạng 2", "Hạng 3", "Hạng 11", "Hạng 12", "Hạng 13", "Hạng 21", "Hạng 1.240"], "vi ordinals")
	assert_eq(fmt.season_name(-1), "Đông", "vi season(-1) == Đông")
	assert_eq(fmt.season_name(0), "Xuân", "vi season(0) == Xuân")
	assert_eq(fmt.season_name(1), "Hạ", "vi season(1) == Hạ")
	assert_eq(fmt.season_name(2), "Thu", "vi season(2) == Thu")
	assert_eq(fmt.season_name(3), "Đông", "vi season(3) == Đông")
	assert_eq(fmt.season_name(4), "Xuân", "vi season(4) == Xuân")
	assert_eq(fmt.format_date(1204, 0, false), "Thiên Nguyên 1204 · Xuân", "vi full date")
	assert_eq(fmt.format_date(1204, 0, true), "1204 · Xuân", "vi compact date")
	assert_eq(fmt.years_left_text(64.0, 200.0), "136 năm", "vi years_left_text(64, 200)")

	loc.set_locale("zh_CN")
	var zh_ords: Array[String] = []
	for n in inputs:
		zh_ords.append(fmt.format_ordinal(n))
	assert_eq(zh_ords, ["—", "—", "第1名", "第2名", "第3名", "第11名", "第12名", "第13名", "第21名", "第1,240名"], "zh_CN ordinals")
	assert_eq(fmt.season_name(0), "春", "zh_CN season(0)")
	assert_eq(fmt.format_date(1204, 0, false), "天元1204年·春", "zh_CN full date")
	assert_eq(fmt.years_left_text(64.0, 200.0), "136年", "zh_CN years_left_text")


func test_ac3_breakdown_steps_and_relocated_game_data_helpers() -> void:
	var loc := _make_loc_with_all_profiles()
	var fmt := loc.fmt

	# Structured Breakdown.to_dict().steps formatting (no Breakdown._fmt)
	var b := Breakdown.new("Tu vi")
	b.base("Realm base", 1200.0)
	b.add("Cave abode", 25.5)
	b.add_pct("Đạo Đồ", 12.5)
	b.clamp_to(0.0, 1000.0)
	b.clamp_to(0.0, 900.0, "Realm cap", "ceil")
	var bd_dict: Dictionary = b.to_dict()

	loc.set_locale("vi")
	var vi_steps: Array[Dictionary] = fmt.format_breakdown_steps(bd_dict)
	assert_eq(vi_steps.size(), 5, "all 5 breakdown steps formatted")
	assert_eq(str(vi_steps[0]["text"]), "Realm base: 1.200", "vi base step uses '.' thousands")
	assert_eq(str(vi_steps[1]["text"]), "Cave abode: +25,5 → 1.225,5", "vi add step uses ',' decimal")
	assert_eq(str(vi_steps[2]["pct_text"]), "+12,5%", "vi add_pct preserves pct metadata with ',' decimal")
	assert_true(str(vi_steps[2]["text"]).contains("(+12,5%)"), "vi add_pct line renders pct")
	assert_eq(str(vi_steps[3]["bound_kind"]), "range", "clamp preserves bound_kind")
	assert_eq(str(vi_steps[3]["clamped_side"]), "ceil", "clamp preserves clamped_side")
	assert_true(str(vi_steps[3]["label"]).contains("1.000"), "default clamp label formats hi with locale sep")
	assert_eq(str(vi_steps[4]["label"]), "Realm cap", "custom step_label preserved verbatim")
	assert_eq(str(vi_steps[4]["bound_kind"]), "ceil", "explicit bound_kind preserved")

	loc.set_locale("en")
	var en_steps: Array[Dictionary] = fmt.format_breakdown_steps(bd_dict)
	assert_eq(str(en_steps[0]["text"]), "Realm base: 1,200", "en base step uses ',' thousands")
	assert_eq(str(en_steps[1]["text"]), "Cave abode: +25.5 → 1,225.5", "en add step uses '.' decimal")
	assert_eq(str(en_steps[2]["pct_text"]), "+12.5%", "en add_pct uses '.' decimal")

	# 5 relocated GameData display helpers on LocaleFormat
	loc.set_locale("en")
	assert_eq(fmt.element_name("hoa"), "Fire", "en element_name('hoa')")
	assert_eq(fmt.element_name("bang"), "Ice", "en element_name('bang')")
	assert_eq(fmt.element_display("hoa", "tight_hud"), "Fire", "en tight_hud element_display == 'Fire'")
	assert_eq(fmt.element_display("hoa", "rich_header"), "Fire (Hỏa)", "en rich_header element_display == 'Fire (Hỏa)'")
	assert_false(fmt.element_display("hoa", "rich_header").contains("[Hỏa]"), "square brackets [Hỏa] retired")
	assert_eq(fmt.element_display("unknown_elem", "rich_header"), "unknown_elem", "unknown element returns id")
	assert_eq(fmt.stat_name("ngo_tinh"), "Comprehension", "en stat_name('ngo_tinh') from glossary")
	var en_life_mod: String = fmt.format_mod("lifespan_years", 20.0)
	assert_false(en_life_mod.contains(" years "), "en format_mod retires hardcoded '%s years %s': %s" % en_life_mod)
	assert_true(en_life_mod.begins_with("+20 y "), "en format_mod uses years_left_format: %s" % en_life_mod)
	assert_eq(fmt.grade_name(15.0), "Lower", "en grade_name(15)")
	assert_eq(fmt.grade_name(50.0), "Mid", "en grade_name(50)")
	assert_eq(fmt.grade_name(70.0), "High", "en grade_name(70)")
	assert_eq(fmt.grade_name(95.0), "Supreme", "en grade_name(95)")
	assert_eq(fmt.grade_name(100.0), "Heavenly", "en grade_name(100)")
	assert_eq(fmt.grade_name(NAN), "", "grade_name(NAN) == ''")

	loc.set_locale("vi")
	assert_eq(fmt.element_name("hoa"), "Hỏa", "vi element_name('hoa')")
	assert_eq(fmt.element_display("hoa", "tight_hud"), "Hỏa", "vi tight_hud element_display == 'Hỏa'")
	assert_eq(fmt.element_display("hoa", "rich_header"), "Hỏa", "vi rich_header element_display == 'Hỏa'")
	assert_eq(fmt.stat_name("ngo_tinh"), "Ngộ tính", "vi stat_name('ngo_tinh')")
	var vi_life_mod: String = fmt.format_mod("lifespan_years", 20.0)
	assert_false(vi_life_mod.contains(" years "), "vi format_mod has zero hardcoded 'years': %s" % vi_life_mod)
	assert_true(vi_life_mod.begins_with("+20 năm "), "vi format_mod uses 'năm': %s" % vi_life_mod)
	assert_eq(fmt.grade_name(15.0), "Hạ", "vi grade_name(15)")
	assert_eq(fmt.grade_name(100.0), "Thiên", "vi grade_name(100)")

	loc.set_locale("zh_CN")
	assert_eq(fmt.element_display("hoa", "rich_header"), "火", "zh_CN element_display == '火'")

	# GameData deprecated wrappers remain intact for #36 Debug Terminal & legacy tests
	var gd := TestFixtures.game_data()
	assert_eq(gd.element_name("hoa"), "Hỏa", "deprecated GameData.element_name stays compatible")
	assert_eq(gd.grade_name(30.0), "Hạ", "deprecated GameData.grade_name stays compatible")
