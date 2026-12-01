extends DaoTestSuite
## Unit tests for Foundation TextNorm (ADR-0010 Decision 4, ADR-0011 Decision 1,
## localization.md Rule 13 & Formula F5, AC-L10N-04, AC-SL-03b, AC-SL-22).

const _TextNorm := preload("res://src/core/text_norm.gd")

const _VI_LOWER := "àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ"
const _VI_LOWER_FOLD := "aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd"

const _VI_TWO_MARK_CASES := [
	# [expected_nfc, base, vowel_mod, tone]
	["ầ", "a", 0x0302, 0x0300], ["ấ", "a", 0x0302, 0x0301], ["ẩ", "a", 0x0302, 0x0309], ["ẫ", "a", 0x0302, 0x0303], ["ậ", "a", 0x0302, 0x0323],
	["ằ", "a", 0x0306, 0x0300], ["ắ", "a", 0x0306, 0x0301], ["ẳ", "a", 0x0306, 0x0309], ["ẵ", "a", 0x0306, 0x0303], ["ặ", "a", 0x0306, 0x0323],
	["ề", "e", 0x0302, 0x0300], ["ế", "e", 0x0302, 0x0301], ["ể", "e", 0x0302, 0x0309], ["ễ", "e", 0x0302, 0x0303], ["ệ", "e", 0x0302, 0x0323],
	["ồ", "o", 0x0302, 0x0300], ["ố", "o", 0x0302, 0x0301], ["ổ", "o", 0x0302, 0x0309], ["ỗ", "o", 0x0302, 0x0303], ["ộ", "o", 0x0302, 0x0323],
	["ờ", "o", 0x031B, 0x0300], ["ớ", "o", 0x031B, 0x0301], ["ở", "o", 0x031B, 0x0309], ["ỡ", "o", 0x031B, 0x0303], ["ợ", "o", 0x031B, 0x0323],
	["ừ", "u", 0x031B, 0x0300], ["ứ", "u", 0x031B, 0x0301], ["ử", "u", 0x031B, 0x0309], ["ữ", "u", 0x031B, 0x0303], ["ự", "u", 0x031B, 0x0323],
	["Ầ", "A", 0x0302, 0x0300], ["Ấ", "A", 0x0302, 0x0301], ["Ẩ", "A", 0x0302, 0x0309], ["Ẫ", "A", 0x0302, 0x0303], ["Ậ", "A", 0x0302, 0x0323],
	["Ằ", "A", 0x0306, 0x0300], ["Ắ", "A", 0x0306, 0x0301], ["Ẳ", "A", 0x0306, 0x0309], ["Ẵ", "A", 0x0306, 0x0303], ["Ặ", "A", 0x0306, 0x0323],
	["Ề", "E", 0x0302, 0x0300], ["Ế", "E", 0x0302, 0x0301], ["Ể", "E", 0x0302, 0x0309], ["Ễ", "E", 0x0302, 0x0303], ["Ệ", "E", 0x0302, 0x0323],
	["Ồ", "O", 0x0302, 0x0300], ["Ố", "O", 0x0302, 0x0301], ["Ổ", "O", 0x0302, 0x0309], ["Ỗ", "O", 0x0302, 0x0303], ["Ộ", "O", 0x0302, 0x0323],
	["Ờ", "O", 0x031B, 0x0300], ["Ớ", "O", 0x031B, 0x0301], ["Ở", "O", 0x031B, 0x0309], ["Ỡ", "O", 0x031B, 0x0303], ["Ợ", "O", 0x031B, 0x0323],
	["Ừ", "U", 0x031B, 0x0300], ["Ứ", "U", 0x031B, 0x0301], ["Ử", "U", 0x031B, 0x0309], ["Ữ", "U", 0x031B, 0x0303], ["Ự", "U", 0x031B, 0x0323],
]

const _VI_ONE_MARK_CASES := [
	# Plain vowels + 5 tones (60) + modified vowels without tone (12) = 72
	["à", "a", 0x0300], ["á", "a", 0x0301], ["ả", "a", 0x0309], ["ã", "a", 0x0303], ["ạ", "a", 0x0323], ["â", "a", 0x0302], ["ă", "a", 0x0306],
	["è", "e", 0x0300], ["é", "e", 0x0301], ["ẻ", "e", 0x0309], ["ẽ", "e", 0x0303], ["ẹ", "e", 0x0323], ["ê", "e", 0x0302],
	["ì", "i", 0x0300], ["í", "i", 0x0301], ["ỉ", "i", 0x0309], ["ĩ", "i", 0x0303], ["ị", "i", 0x0323],
	["ò", "o", 0x0300], ["ó", "o", 0x0301], ["ỏ", "o", 0x0309], ["õ", "o", 0x0303], ["ọ", "o", 0x0323], ["ô", "o", 0x0302], ["ơ", "o", 0x031B],
	["ù", "u", 0x0300], ["ú", "u", 0x0301], ["ủ", "u", 0x0309], ["ũ", "u", 0x0303], ["ụ", "u", 0x0323], ["ư", "u", 0x031B],
	["ỳ", "y", 0x0300], ["ý", "y", 0x0301], ["ỷ", "y", 0x0309], ["ỹ", "y", 0x0303], ["ỵ", "y", 0x0323],
	["À", "A", 0x0300], ["Á", "A", 0x0301], ["Ả", "A", 0x0309], ["Ã", "A", 0x0303], ["Ạ", "A", 0x0323], ["Â", "A", 0x0302], ["Ă", "A", 0x0306],
	["È", "E", 0x0300], ["É", "E", 0x0301], ["Ẻ", "E", 0x0309], ["Ẽ", "E", 0x0303], ["Ẹ", "E", 0x0323], ["Ê", "E", 0x0302],
	["Ì", "I", 0x0300], ["Í", "I", 0x0301], ["Ỉ", "I", 0x0309], ["Ĩ", "I", 0x0303], ["Ị", "I", 0x0323],
	["Ò", "O", 0x0300], ["Ó", "O", 0x0301], ["Ỏ", "O", 0x0309], ["Õ", "O", 0x0303], ["Ọ", "O", 0x0323], ["Ô", "O", 0x0302], ["Ơ", "O", 0x031B],
	["Ù", "U", 0x0300], ["Ú", "U", 0x0301], ["Ủ", "U", 0x0309], ["Ũ", "U", 0x0303], ["Ụ", "U", 0x0323], ["Ư", "U", 0x031B],
	["Ỳ", "Y", 0x0300], ["Ý", "Y", 0x0301], ["Ỷ", "Y", 0x0309], ["Ỹ", "Y", 0x0303], ["Ỵ", "Y", 0x0323],
]

const _ALL_RESERVED := [
	"con", "prn", "aux", "nul",
	"com1", "com2", "com3", "com4", "com5", "com6", "com7", "com8", "com9",
	"lpt1", "lpt2", "lpt3", "lpt4", "lpt5", "lpt6", "lpt7", "lpt8", "lpt9",
]


func test_to_nfc_composes_all_132_vietnamese_vowels_in_both_orders() -> void:
	assert_eq(_VI_ONE_MARK_CASES.size() + _VI_TWO_MARK_CASES.size(), 132, "covers all 132 accented Vietnamese vowels")
	for row in _VI_ONE_MARK_CASES:
		var expected: String = str(row[0])
		var nfd: String = str(row[1]) + String.chr(int(row[2]))
		assert_eq(_TextNorm.to_nfc(nfd), expected, "single-mark NFD -> NFC for %s" % expected)
		assert_eq(_TextNorm.to_nfc(expected), expected, "already-NFC unchanged for %s" % expected)

	for row in _VI_TWO_MARK_CASES:
		var expected: String = str(row[0])
		var base: String = str(row[1])
		var mod_mark: String = String.chr(int(row[2]))
		var tone_mark: String = String.chr(int(row[3]))
		var mod_then_tone: String = base + mod_mark + tone_mark
		var tone_then_mod: String = base + tone_mark + mod_mark
		assert_eq(_TextNorm.to_nfc(mod_then_tone), expected, "mod+tone -> NFC for %s" % expected)
		assert_eq(_TextNorm.to_nfc(tone_then_mod), expected, "tone+mod -> NFC for %s" % expected)
		# Partially precomposed forms: (base+mod)+tone and (base+tone)+mod
		var partial_mod: String = _TextNorm.to_nfc(base + mod_mark) + tone_mark
		var partial_tone: String = _TextNorm.to_nfc(base + tone_mark) + mod_mark
		assert_eq(_TextNorm.to_nfc(partial_mod), expected, "partial(base+mod)+tone -> NFC for %s" % expected)
		assert_eq(_TextNorm.to_nfc(partial_tone), expected, "partial(base+tone)+mod -> NFC for %s" % expected)
		assert_eq(_TextNorm.to_nfc(expected), expected, "already-NFC unchanged for %s" % expected)


func test_to_nfc_preserves_ascii_cjk_stroked_d_and_matches_stable_hash() -> void:
	assert_eq(_TextNorm.to_nfc(""), "", "empty string")
	assert_eq(_TextNorm.to_nfc("Ten Thousand Daos 123!"), "Ten Thousand Daos 123!", "ASCII fast path")
	assert_eq(_TextNorm.to_nfc("đĐ"), "đĐ", "stroked d/D untouched")
	assert_eq(_TextNorm.to_nfc("宗 金 木 水 火 土"), "宗 金 木 水 火 土", "CJK untouched")

	var nfd_lam: String = "L" + "a" + String.chr(0x0302) + "m"
	var nfc_lam: String = "Lâm"
	assert_eq(_TextNorm.to_nfc(nfd_lam), nfc_lam, "NFD Lâm -> NFC")
	assert_eq(RngUtils.stable_hash(_TextNorm.to_nfc(nfd_lam)), RngUtils.stable_hash(_TextNorm.to_nfc(nfc_lam)),
		"NFD and NFC produce identical RngUtils.stable_hash")

	var nfd_sect: String = "La" + String.chr(0x0323) + "c Ha" + String.chr(0x0300) + " To" + String.chr(0x0302) + "ng (落霞宗)"
	var nfc_sect: String = "Lạc Hà Tông (落霞宗)"
	assert_eq(_TextNorm.to_nfc(nfd_sect), nfc_sect, "mixed NFD Vietnamese + CJK")
	assert_eq(RngUtils.stable_hash(_TextNorm.to_nfc(nfd_sect)), RngUtils.stable_hash(nfc_sect),
		"mixed NFD + CJK hash matches NFC")

	# Common Latin combining pairs
	assert_eq(_TextNorm.to_nfc("e" + String.chr(0x0308)), "ë", "Latin diaeresis")
	assert_eq(_TextNorm.to_nfc("n" + String.chr(0x0303)), "ñ", "Latin tilde")
	assert_eq(_TextNorm.to_nfc("c" + String.chr(0x0327)), "ç", "Latin cedilla")


func test_to_nfc_is_idempotent_including_orphan_and_uncomposable_marks() -> void:
	var samples: Array[String] = [
		"",
		"ASCII only 42",
		"Lâm Phong — Trúc Cơ",
		"L" + "a" + String.chr(0x0302) + "m",
		"a" + String.chr(0x0323) + String.chr(0x0302),
		"a" + String.chr(0x0302) + String.chr(0x0323),
		"u" + String.chr(0x0300) + String.chr(0x031B),
		"o" + String.chr(0x0323) + String.chr(0x031B),
		"a" + String.chr(0x0301) + String.chr(0x0302) + String.chr(0x0308),
		"i" + String.chr(0x031B) + String.chr(0x0301),
		String.chr(0x0301) + String.chr(0x0323) + "abc",
		"宗" + String.chr(0x0301),
	]
	for s in samples:
		var once: String = _TextNorm.to_nfc(s)
		var twice: String = _TextNorm.to_nfc(once)
		assert_eq(twice, once, "to_nfc idempotent on <%s>" % s)


func test_fold_matches_world_db_fold_on_all_precomposed_vietnamese_and_phrases() -> void:
	assert_eq(_TextNorm.fold(""), "", "empty string")
	assert_eq(_TextNorm.fold("Hello World 123!"), "hello world 123!", "ASCII fast path")

	# Every lowercase and uppercase Vietnamese letter matches WorldDB.fold identically
	assert_eq(_TextNorm.fold(_VI_LOWER), _VI_LOWER_FOLD, "all 67 lowercase Vietnamese letters fold")
	assert_eq(_TextNorm.fold(_VI_LOWER.to_upper()), _VI_LOWER_FOLD, "all 67 uppercase Vietnamese letters fold")
	assert_eq(_TextNorm.fold(_VI_LOWER), WorldDB.fold(_VI_LOWER), "matches WorldDB.fold lowercase")
	assert_eq(_TextNorm.fold(_VI_LOWER.to_upper()), WorldDB.fold(_VI_LOWER.to_upper()), "matches WorldDB.fold uppercase")

	var phrases: Array[String] = [
		"Hàn Lập Phong",
		"Trúc Cơ",
		"Kết Đan",
		"Đạo Đồ",
		"Lạc Hà Tông (落霞宗)",
		"Thiên Nguyên 1204 · Xuân",
		"Ấy, Ực, Ỡm, Ặc, Đạo!",
	]
	for p in phrases:
		assert_eq(_TextNorm.fold(p), WorldDB.fold(p), "matches WorldDB.fold on <%s>" % p)


func test_fold_handles_nfd_reversed_marks_and_strips_residual_combining_marks() -> void:
	var nfd_truc_co: String = "Tru" + String.chr(0x0301) + "c Co" + String.chr(0x031B)
	assert_eq(_TextNorm.fold(nfd_truc_co), "truc co", "NFD Trúc Cơ folds to truc co")

	var nfd_lam: String = "L" + "a" + String.chr(0x0302) + "m"
	assert_eq(_TextNorm.fold(nfd_lam), "lam", "NFD Lâm folds to lam")

	# Both canonical and reversed NFD for every 2-mark Vietnamese vowel fold to the same ASCII base
	for row in _VI_TWO_MARK_CASES:
		var nfc_ch: String = str(row[0])
		var base_lower: String = str(row[1]).to_lower()
		var mod_mark: String = String.chr(int(row[2]))
		var tone_mark: String = String.chr(int(row[3]))
		assert_eq(_TextNorm.fold(str(row[1]) + mod_mark + tone_mark), base_lower, "fold mod+tone %s" % nfc_ch)
		assert_eq(_TextNorm.fold(str(row[1]) + tone_mark + mod_mark), base_lower, "fold tone+mod %s" % nfc_ch)

	# Residual uncomposed combining marks are stripped cleanly
	assert_eq(_TextNorm.fold("x" + String.chr(0x0301)), "x", "residual acute on x stripped")
	assert_eq(_TextNorm.fold("a" + String.chr(0x0302) + String.chr(0x0301) + String.chr(0x0308)), "a",
		"residual diaeresis after Vietnamese vowel stripped")
	assert_eq(_TextNorm.fold(String.chr(0x0301) + String.chr(0x0323)), "", "orphan combining marks stripped")


func test_is_windows_reserved_covers_all_22_dos_names_and_extensions() -> void:
	assert_eq(_ALL_RESERVED.size(), 22, "22 Windows reserved DOS device names")
	for name in _ALL_RESERVED:
		assert_true(_TextNorm.is_windows_reserved(name), "lowercase %s" % name)
		assert_true(_TextNorm.is_windows_reserved(name.to_upper()), "UPPERCASE %s" % name)
		assert_true(_TextNorm.is_windows_reserved(name + ".json"), "with .json %s" % name)
		assert_true(_TextNorm.is_windows_reserved(name.to_upper() + ".save.bak"), "multi-dot %s" % name)
		assert_true(_TextNorm.is_windows_reserved(name + "."), "trailing dot %s" % name)

	var non_reserved: Array[String] = [
		"", "save", "slot_con", "con_2", "con1", "cone", "null", "prnt", "aux1",
		"com0", "com10", "lpt0", "lpt10", ".con", "my_nul", "lam_truc_co_2",
	]
	for ok_name in non_reserved:
		assert_false(_TextNorm.is_windows_reserved(ok_name), "non-reserved <%s>" % ok_name)


func test_safe_slot_stem_normalizes_vietnamese_punctuation_and_fallbacks() -> void:
	assert_eq(_TextNorm.safe_slot_stem("  Lâm — Trúc Cơ #2!  "), "lam_truc_co_2", "AC-SL-03b canonical example")
	assert_eq(_TextNorm.safe_slot_stem("Lâm Phong — Xuân 1200"), "lam_phong_xuan_1200", "save-load example")

	var nfd_example: String = "  L" + "a" + String.chr(0x0302) + "m — Tru" + String.chr(0x0301) + "c Co" + String.chr(0x031B) + " #2!  "
	assert_eq(_TextNorm.safe_slot_stem(nfd_example), "lam_truc_co_2", "NFD input matches NFC stem")

	# Fallbacks for empty, dot-only, control-char-only, and ASCII punctuation-only inputs
	assert_eq(_TextNorm.safe_slot_stem(""), "save", "empty -> save")
	assert_eq(_TextNorm.safe_slot_stem("   "), "save", "spaces -> save")
	assert_eq(_TextNorm.safe_slot_stem("."), "save", "single dot -> save")
	assert_eq(_TextNorm.safe_slot_stem(".."), "save", "double dot -> save")
	assert_eq(_TextNorm.safe_slot_stem("..."), "save", "triple dot -> save")
	assert_eq(_TextNorm.safe_slot_stem("___---!!!"), "save", "punctuation only -> save")
	assert_eq(_TextNorm.safe_slot_stem(String.chr(0x01) + String.chr(0x09) + String.chr(0x0A) + String.chr(0x1F) + String.chr(0x7F)), "save",
		"control chars only -> save")

	# W9: CJK-only input disambiguates to deterministic save_<8hex> instead of collapsing to "save"
	var cjk_sect: String = _TextNorm.safe_slot_stem("落霞宗")
	assert_eq(cjk_sect, "save_%08x" % RngUtils.stable_hash(_TextNorm.to_nfc("落霞宗")), "CJK-only -> save_<8hex>")

	# ASCII control chars (0x01..0x1F, 0x7F) are stripped rather than turned into underscores
	assert_eq(_TextNorm.safe_slot_stem("lam" + String.chr(0x01) + "phong" + String.chr(0x1F) + String.chr(0x7F)),
		"lamphong", "ASCII control chars stripped")
	assert_eq(_TextNorm.safe_slot_stem("Lạc Hà 落霞 1"), "lac_ha_1", "mixed Vietnamese + CJK + digit")


func test_safe_slot_stem_guards_windows_reserved_names_after_folding() -> void:
	for name in _ALL_RESERVED:
		assert_eq(_TextNorm.safe_slot_stem(name), "slot_" + name, "reserved lowercase %s" % name)
		assert_eq(_TextNorm.safe_slot_stem(name.to_upper()), "slot_" + name, "reserved uppercase %s" % name)

	# Vietnamese words whose folded ASCII stem collides with Windows CON
	assert_eq(_TextNorm.safe_slot_stem("Còn"), "slot_con", "Vietnamese Còn -> slot_con")
	assert_eq(_TextNorm.safe_slot_stem("Côn"), "slot_con", "Vietnamese Côn -> slot_con")
	assert_eq(_TextNorm.safe_slot_stem("Con"), "slot_con", "Con -> slot_con")
	assert_eq(_TextNorm.safe_slot_stem("Co" + String.chr(0x0300) + "n"), "slot_con", "NFD Còn -> slot_con")
	assert_eq(_TextNorm.safe_slot_stem("...CON..."), "slot_con", "trimmed punctuation CON -> slot_con")
	assert_eq(_TextNorm.safe_slot_stem("c" + String.chr(0x01) + "on"), "slot_con",
		"control-char split con -> slot_con")

	# Non-reserved compound stems stay unprefixed
	assert_eq(_TextNorm.safe_slot_stem("CON.json"), "con_json", "CON.json collapses dot to underscore")
	assert_eq(_TextNorm.safe_slot_stem("con_2"), "con_2", "con_2 is not reserved")


func test_safe_slot_stem_enforces_byte_cap_min_clamp_and_truncate_before_reserved() -> void:
	# 300-char Vietnamese string truncates strictly to <= 64 UTF-8 bytes without trailing "_"
	var long_vi: String = "Lâm Trúc Cơ ".repeat(30)
	var stemmed: String = _TextNorm.safe_slot_stem(long_vi)
	assert_true(stemmed.to_utf8_buffer().size() <= 64, "default <= 64 UTF-8 bytes")
	assert_false(stemmed.is_empty(), "non-empty after truncation")
	assert_false(stemmed.ends_with("_"), "no trailing underscore after truncation")

	# Truncation landing directly on "_" trims trailing "_"
	var edge_sep: String = "a".repeat(63) + "_b"
	assert_eq(_TextNorm.safe_slot_stem(edge_sep), "a".repeat(63), "trailing underscore trimmed after 64-byte cut")

	# Custom cap > 16 respected
	assert_eq(_TextNorm.safe_slot_stem("a".repeat(30), 20), "a".repeat(20), "custom max_bytes = 20")

	# Minimum cap clamp maxi(16, max_bytes) per ADR-0010 / AC-L10N-04
	assert_eq(_TextNorm.safe_slot_stem("con_abc", 4), "con_abc", "max_bytes=4 clamps to 16")
	assert_eq(_TextNorm.safe_slot_stem("a".repeat(30), 4), "a".repeat(16), "tiny cap clamps to 16 bytes")
	assert_eq(_TextNorm.safe_slot_stem("a".repeat(30), 0), "a".repeat(16), "zero cap clamps to 16 bytes")
	assert_eq(_TextNorm.safe_slot_stem("a".repeat(30), -8), "a".repeat(16), "negative cap clamps to 16 bytes")

	# Reserved stem still fits strictly within clamped cap (slot_lpt9 = 9 <= 16)
	var res_small: String = _TextNorm.safe_slot_stem("LPT9", 4)
	assert_eq(res_small, "slot_lpt9", "reserved stem prefixed under clamped cap")
	assert_true(res_small.to_utf8_buffer().size() <= 16, "prefixed reserved stem <= 16 bytes")

	# Direct check of Step 5 -> Step 6 ordering (localization.md F5 / AC-L10N-04):
	# truncation + trailing-"_" trim runs BEFORE reserved-name check.
	assert_eq(_TextNorm._safe_slot_stem_with_cap("con_abc", 4), "slot_con",
		"truncation + trim runs before Windows reserved check")
	assert_eq(_TextNorm._safe_slot_stem_with_cap("lpt9_save", 5), "slot_lpt9",
		"5-byte cut on lpt9_save trims to lpt9 then prefixes slot_")


func test_safe_slot_stem_output_invariants_across_edge_inputs() -> void:
	var rx := RegEx.new()
	rx.compile("^[a-z0-9]+(_[a-z0-9]+)*$")
	var inputs: Array[String] = [
		"", "   ", ".", "..", "...", "CON", "Còn", "Côn", "PRN", "AUX", "NUL", "COM1", "LPT9",
		"  Lâm — Trúc Cơ #2!  ", "___abc___def___", "落霞宗", "Đạo Đồ #10 — Hóa Thần",
		"a".repeat(200), "Lâm ".repeat(100), String.chr(0x07) + "NUL" + String.chr(0x1B),
	]
	for raw in inputs:
		for cap in [64, 32, 16, 4]:
			var out: String = _TextNorm.safe_slot_stem(raw, cap)
			var eff_cap: int = maxi(16, cap)
			assert_true(out.to_utf8_buffer().size() <= eff_cap,
				"byte cap <= %d for <%s> -> <%s>" % [eff_cap, raw, out])
			assert_true(rx.search(out) != null,
				"strict [a-z0-9] single-underscore invariant for <%s> -> <%s>" % [raw, out])
			assert_false(_TextNorm.is_windows_reserved(out),
				"never Windows reserved for <%s> -> <%s>" % [raw, out])


func test_safe_slot_stem_w9_cjk_short_hash_disambiguation_and_purity() -> void:
	var rx := RegEx.new()
	rx.compile("^save_[0-9a-f]{8}$")

	var stem_lin: String = _TextNorm.safe_slot_stem("林风")
	var stem_zhang: String = _TextNorm.safe_slot_stem("张无忌")
	var stem_sword: String = _TextNorm.safe_slot_stem("劍道第一")

	assert_true(rx.search(stem_lin) != null, "林风 -> save_<8hex>: %s" % stem_lin)
	assert_true(rx.search(stem_zhang) != null, "张无忌 -> save_<8hex>: %s" % stem_zhang)
	assert_true(rx.search(stem_sword) != null, "劍道第一 -> save_<8hex>: %s" % stem_sword)
	assert_true(stem_lin != stem_zhang, "distinct CJK names produce distinct stems")
	assert_true(stem_lin != stem_sword, "distinct CJK names produce distinct stems")
	assert_true(stem_zhang != stem_sword, "distinct CJK names produce distinct stems")

	# Deterministic across repeated calls and matches FNV-1a over to_nfc(raw)
	assert_eq(_TextNorm.safe_slot_stem("林风"), stem_lin, "repeated call is identical")
	assert_eq(stem_lin, "save_%08x" % RngUtils.stable_hash(_TextNorm.to_nfc("林风")), "matches 32-bit FNV-1a over NFC UTF-8")
	assert_eq(stem_zhang, "save_%08x" % RngUtils.stable_hash(_TextNorm.to_nfc("张无忌")), "matches 32-bit FNV-1a over NFC UTF-8")

	# NFD vs NFC non-ASCII equivalents produce identical W9 hash stems
	var nfd_cjk_mark: String = "林" + String.chr(0x0341)
	var nfc_cjk_mark: String = "林" + String.chr(0x0301)
	assert_eq(_TextNorm.safe_slot_stem(nfd_cjk_mark), _TextNorm.safe_slot_stem(nfc_cjk_mark),
		"equivalent combining forms produce identical W9 stems")

	# Mixed CJK + ASCII retains ASCII alnum without colliding with CJK-only hash stems
	assert_eq(_TextNorm.safe_slot_stem("林风 2"), "2", "mixed CJK + ASCII keeps ASCII alnum")
	assert_true(_TextNorm.safe_slot_stem("林风 2") != stem_lin, "mixed CJK + ASCII does not collide with CJK-only stem")

	# max_bytes = 4 clamps cap = 16 so save_<8hex> (13 bytes) always fits intact
	var clamped: String = _TextNorm.safe_slot_stem("林风", 4)
	assert_eq(clamped, stem_lin, "max_bytes=4 clamps to 16 keeping full 13-byte save_<8hex>")
	assert_eq(clamped.to_utf8_buffer().size(), 13, "save_<8hex> is exactly 13 bytes <= 16")

	# Pure Foundation contract: src/core/text_norm.gd has zero external/gameplay/UI/RNG imports
	var src: String = FileAccess.get_file_as_string("res://src/core/text_norm.gd")
	for forbidden in ["WorldDB", "GameData", "GameSession", "RngUtils", "Loc", "src/ui", "src/gameplay"]:
		var code_lines: PackedStringArray = src.split("\n")
		for line in code_lines:
			var code: String = line.split("#")[0]
			assert_false(code.contains(forbidden), "text_norm.gd code must not reference %s" % forbidden)


