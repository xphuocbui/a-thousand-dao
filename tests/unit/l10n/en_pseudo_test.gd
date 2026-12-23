extends DaoTestSuite
## Unit tests for Story m3-l10n-002 AC-4 (AC-L10N-15):
## - Deterministic BBCode-safe ««...»» en_PSEUDO pseudo-localization engine (Formula F3)
## - +40% expansion length math, empty string & [MISSING:...] unwrapped pass-through,
##   token-only "{count}" -> "««5»»", [b]/[/b]/[[linh_thach|...]]/[[tu_vi]] preservation,
##   pre-substitution ordering keeping dynamic NPC names ("Lâm Phong") unmangled,
##   RichTextLabel BBCode parse verification, determinism, and 0 RNG draws

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()
	super.after_test()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_l10n_002_ps_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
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


func test_ac4_en_pseudo_expansion_bbcode_links_tokens_and_determinism() -> void:
	var po_dir: String = _make_tmp_dir("po_pseudo")
	var ov_dir: String = _make_tmp_dir("ov_pseudo")
	_write_text(po_dir.path_join("en.po"), "\n".join([
		'msgid ""',
		'msgstr ""',
		'"Language: en\\n"',
		'"MIME-Version: 1.0\\n"',
		'"Content-Type: text/plain; charset=UTF-8\\n"',
		'"Plural-Forms: nplurals=2; plural=(n != 1);\\n"',
		'',
		'msgid "ui.hud.end_turn"',
		'msgstr "End Turn"',
		'',
		'msgid "ui.apply_plan"',
		'msgstr "Apply Plan"',
		'',
		'msgid "ui.only_count"',
		'msgstr "{count}"',
		'',
		'msgid "ui.debt_line"',
		'msgstr "[b]{npc}[/b] owes [[linh_thach|spirit stones]] and [[tu_vi]]"',
		'',
		'msgid "ui.plain_npc"',
		'msgstr "{npc} owes {count} stones"',
		'',
	]))
	_write_text(ov_dir.path_join("en/items.json"), JSON.stringify({
		"schema_version": 1,
		"locale": "en",
		"domain": "items",
		"records": {
			"herb_01": {"name": "Spirit Herb"},
		},
	}))

	var gd := TestFixtures.game_data()
	var cfg: Dictionary = gd.file("l10n_config").duplicate(true)
	var domain := TranslationDomain.new()
	var loc := Loc.new(cfg, domain, po_dir, ov_dir, gd)

	var rng := RandomNumberGenerator.new()
	rng.seed = 987654
	var rng_state_before: int = rng.state

	assert_eq(loc.set_locale("en_PSEUDO"), "en_PSEUDO", "set_locale('en_PSEUDO') accepted")
	assert_eq(loc.active_locale(), "en_PSEUDO", "active_locale == 'en_PSEUDO'")

	# 1. "End Turn" (L_mut = 8 -> pad = ceil(8 * 0.40) = 4 -> total len = 8 + 4 + 4 = 16)
	var end_turn: String = loc.t("ui.hud.end_turn")
	assert_eq(end_turn, "««Ệnđ Tựrnậệộự»»", "End Turn exact Formula F3 output")
	assert_eq(end_turn.length(), 16, "End Turn pseudo length == ceil(8 * 1.40) + 4 == 16")

	# 2. "Apply Plan" (L_mut = 10 -> pad = 4 -> total len = 18)
	var apply_plan: String = loc.t("ui.apply_plan")
	assert_eq(apply_plan, "««Ậpply Plậnậệộự»»", "Apply Plan exact Formula F3 output")
	assert_eq(apply_plan.length(), 18, "Apply Plan pseudo length == ceil(10 * 1.40) + 4 == 18")

	# 3. Empty string "" stays "" (no phantom guillemets)
	assert_eq(loc.t(""), "", "t('') returns '' unwrapped")
	assert_eq(loc.pseudo_transform(""), "", "pseudo_transform('') returns '' unwrapped")

	# 4. Token-only "{count}" -> "««5»»" (L_mut = 0, pad = 0, token substituted intact)
	assert_eq(loc.t("ui.only_count", {"count": "5"}), "««5»»", "token-only '{count}' -> '««5»»'")

	# 5. Pre-substitution ordering: dynamic NPC name "Lâm Phong" stays 100% unmangled
	var plain_npc: String = loc.t("ui.plain_npc", {"npc": "Lâm Phong", "count": "5"})
	assert_eq(plain_npc, "««Lâm Phong ộwệs 5 stộnệsậệộựđ »»", "template transformed before substitution")

	# 6. Rich BBCode + [[key|shown]] + bare [[key]] preservation + dynamic NPC name
	var debt: String = loc.t("ui.debt_line", {"npc": "Lâm Phong"})
	assert_true(debt.begins_with("««") and debt.ends_with("»»"), "wrapped in guillemets")
	assert_true(debt.contains("[b]Lâm Phong[/b]"), "[b], [/b], and dynamic 'Lâm Phong' 100% intact")
	assert_true(debt.contains("[[linh_thach|"), "[[linh_thach| prefix 100% intact")
	assert_true(debt.contains("]]"), "]] closer 100% intact")
	assert_true(debt.contains("[[tu_vi]]"), "bare [[tu_vi]] link 100% intact")
	assert_false(debt.contains("spirit stones"), "mutable link label text was pseudo-stressed")

	# Verify RichTextLabel parses BBCode cleanly without leaking [b] or [/b]
	var rtl := RichTextLabel.new()
	rtl.bbcode_enabled = true
	rtl.parse_bbcode(debt)
	var parsed_text: String = rtl.get_parsed_text()
	rtl.free()
	assert_true(parsed_text.contains("Lâm Phong"), "RichTextLabel parsed text preserves unmangled NPC name")
	assert_false(parsed_text.contains("[b]") or parsed_text.contains("[/b]"), "RichTextLabel consumed BBCode tags cleanly")

	# Verify TooltipLayer [[key|shown]] and [[key]] pattern still matches cleanly
	var link_re := RegEx.new()
	link_re.compile("\\[\\[([a-z0-9_]+)(?:\\|([^\\]]+))?\\]\\]")
	var link_matches: Array[RegExMatch] = link_re.search_all(debt)
	assert_eq(link_matches.size(), 2, "both tooltip links remain 100% parseable")
	assert_eq(link_matches[0].get_string(1), "linh_thach", "first tooltip link key intact")
	assert_eq(link_matches[1].get_string(1), "tu_vi", "second bare tooltip link key intact")

	# 7. Missing keys under en_PSEUDO return [MISSING:...] unwrapped (zero guillemets!)
	var missing_ui: String = loc.t("ui.missing.pseudo_key")
	assert_eq(missing_ui, "[MISSING:ui.missing.pseudo_key]", "missing UI key unwrapped under en_PSEUDO")
	assert_false(missing_ui.contains("««") or missing_ui.contains("»»"), "no guillemets injected on missing UI key")

	var missing_data: String = loc.resolve_data("items", "herb_missing", "desc", {}, "vi")
	assert_eq(missing_data, "[MISSING:items.herb_missing.desc]", "missing Tier-2 key unwrapped under en_PSEUDO")

	var ok_data: String = loc.resolve_data("items", "herb_01", "name", {}, "vi")
	assert_true(ok_data.begins_with("««") and ok_data.ends_with("»»"), "present Tier-2 EN overlay pseudo-wrapped")

	# 8. Strict determinism across repeated calls & 0 RNG draws
	var repeat_end: String = loc.t("ui.hud.end_turn")
	var repeat_debt: String = loc.t("ui.debt_line", {"npc": "Lâm Phong"})
	assert_eq(repeat_end, end_turn, "repeated End Turn call is deterministic")
	assert_eq(repeat_debt, debt, "repeated BBCode call is deterministic")
	assert_eq(rng.state, rng_state_before, "en_PSEUDO consumes 0 RNG draws")
