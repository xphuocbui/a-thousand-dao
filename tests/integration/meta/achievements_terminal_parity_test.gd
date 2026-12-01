extends DaoTestSuite
## M2 Achievements Story 003 (`m2-ach-003`) — AC-4 Debug Terminal Parity & `TerminalViews.achievements()`:
## - `TerminalApp` injects `achievements` into `GameSession.new(..., codex_store, achievements)` and renders
##   `newly_earned_achievements` on `new`, `load`, succession, and actions without duplicate checks/prints.
## - CLI `--set` flags `session.cheated = true` on every created or loaded session (`new`, `new quick`, `load`).
## - Bare `debug`, `debug templates`, unknown `debug` subcommands, invalid `debug item named`, and invalid
##   `buildgen` archetypes leave `session.cheated == false`.
## - `achievements` / `thanhtuu` works cleanly at the start menu (`session == null`).
## - `TerminalViews.achievements()` displays `earned / 40` grouped by the 6 categories, earned `life`,
##   `năm <year>`, `tuổi <age>`, `[One Life]` / `[Tribulation]` tags, explicit yellow warnings for
##   `Tự Định`, `cheated`, `death_reloaded`, `continue`, and `tribulation_enabled == false`, plus
##   one-shot `store.take_notice()` quarantine warning (printed once and drained).

const _Achievements := preload("res://src/gameplay/meta/achievements.gd")
const _AchievementStore := preload("res://src/gameplay/meta/achievement_store.gd")
const _TerminalMain := preload("res://src/debug_terminal/terminal_main.gd")

static var _small_gd_cache: GameData = null

var _tmp_dir: String = ""
var _seq: int = 0
var _apps_to_shutdown: Array[TerminalApp] = []


static func _small_gd() -> GameData:
	if _small_gd_cache != null:
		return _small_gd_cache
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_small_gd_cache = gd
	return _small_gd_cache


class BufferIO extends TerminalIO:
	var lines: Array[String] = []
	var _inputs: Array[String] = []

	func _init() -> void:
		color = false
		echo = false
		scripted_only = true

	func queue_lines(cmds: Array) -> void:
		for c in cmds:
			_inputs.append(str(c))

	func out(text: String = "") -> void:
		lines.append(text)

	func ask(_prompt: String = "> ") -> String:
		if _inputs.is_empty():
			return ""
		return _inputs.pop_front()

	func joined() -> String:
		return "\n".join(lines)


func before_test() -> void:
	_seq += 1
	_tmp_dir = "user://m2_ach003_term_%d_%d" % [OS.get_process_id(), _seq]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_tmp_dir))
	_apps_to_shutdown = []


func after_test() -> void:
	for app in _apps_to_shutdown:
		if app != null and app.session != null:
			app.session.shutdown()
	_apps_to_shutdown = []
	if _tmp_dir != "":
		_remove_tree(ProjectSettings.globalize_path(_tmp_dir))
	_tmp_dir = ""


static func _remove_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	for sub in DirAccess.get_directories_at(abs_dir):
		_remove_tree(abs_dir.path_join(sub))
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	DirAccess.remove_absolute(abs_dir)


func _tmp_file(name: String) -> String:
	return _tmp_dir.path_join(name)


func _make_app(io: BufferIO, ach_path: String = "", force_cheat: bool = false, use_small_gd: bool = false) -> TerminalApp:
	var gd: GameData = _small_gd() if use_small_gd else game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var app := TerminalApp.new(gd, llm, io)
	app.show_menu = false
	app.next_seed = 777
	app.force_cheated = force_cheat
	app.store = SaveStore.new(_tmp_dir.path_join("saves"))
	app.codex_store = CodexStore.new("")
	app.achievements = _Achievements.new(gd, _AchievementStore.new(ach_path))
	_apps_to_shutdown.append(app)
	return app


func test_ac4_cli_set_forces_cheated_across_new_quick_and_load_and_injects_achievements() -> void:
	# 1. Create a clean save first (force_cheated = false).
	var io_clean := BufferIO.new()
	var app_clean := _make_app(io_clean, "", false, true)
	app_clean.execute("new quick")
	assert_that(app_clean.session).is_not_null()
	assert_bool(app_clean.session.achievements == app_clean.achievements).is_true()
	assert_bool(app_clean.session.cheated).is_false()
	app_clean.execute("save slot_clean")
	assert_bool(app_clean.store.read("slot_clean") is Dictionary).is_true()

	# 2. Launch an app with force_cheated = true (as TerminalMain sets on --set).
	var io_cheat := BufferIO.new()
	var ach_file: String = _tmp_file("cheat_ach.json")
	var app_cheat := _make_app(io_cheat, ach_file, true, true)
	app_cheat.execute("new quick")
	assert_that(app_cheat.session).is_not_null()
	assert_bool(app_cheat.session.cheated).is_true()
	assert_bool(app_cheat.session.achievements == app_cheat.achievements).is_true()

	# Loading the clean save under --set MUST also force cheated == true BEFORE _check_achievements().
	var clean_dump: Dictionary = app_clean.store.read("slot_clean") as Dictionary
	var pid: String = str(clean_dump["player_id"])
	clean_dump["db"]["tables"]["people"][pid]["skills"] = {"dan_dao": {"level": 6, "xp": 0.0}}
	app_cheat.store.write("slot_clean", clean_dump)
	app_cheat.execute("load slot_clean")
	assert_bool(app_cheat.session.cheated).is_true()
	assert_int(app_cheat.achievements.store.earned.size()).is_equal(0)

	# 3. Verify TerminalMain.run() accepts --set and propagates cleanly without touching user://achievements.json.
	var cmd_path: String = _tmp_file("cmds.txt")
	var f := FileAccess.open(cmd_path, FileAccess.WRITE)
	assert_that(f).is_not_null()
	f.store_string("achievements\nquit\n")
	f.close()
	var exit_code: int = _TerminalMain.run(PackedStringArray([
		"--no-llm",
		"--no-color",
		"--set", "cultivation_realms.breakthrough.chance_min=0.95",
		"--commands", cmd_path,
		"--exit-after-commands",
	]))
	assert_int(exit_code).is_equal(0)


func test_ac4_prevalidated_debug_and_buildgen_keep_cheated_false() -> void:
	var io := BufferIO.new()
	var app := _make_app(io, "", false)
	app.session = TestFixtures.cached_session(
		4242,
		{"mode": "roll", "gender": "male", "origin": "tan_tu"},
		app.gd,
		app.llm,
		app.codex_store,
		app.achievements
	)
	assert_that(app.session).is_not_null()
	assert_bool(app.session.cheated).is_false()

	# Invalid / read-only debug & buildgen invocations must keep cheated == false.
	for cmd in [
		"debug",
		"debug templates",
		"debug nope",
		"debug item named bad_id_does_not_exist",
		"buildgen bad_arch_does_not_exist",
	]:
		app.execute(cmd)
		assert_bool(app.session.cheated).override_failure_message("Command '%s' must NOT set cheated = true" % cmd).is_false()

	# Valid mutating debug command sets cheated = true.
	app.execute("debug lt 25")
	assert_bool(app.session.cheated).is_true()


func test_ac4_start_menu_achievements_and_terminal_views_categories_tags_warnings_and_notice() -> void:
	var gd: GameData = game_data()
	var io := BufferIO.new()
	var app := _make_app(io, "", false)
	assert_that(app.session).is_null()

	# Start menu access (`session == null`) via both `achievements` and `thanhtuu`.
	app.execute("achievements")
	var out_start: String = io.joined()
	assert_bool(out_start.contains("0 / 40 earned across lives")).is_true()
	assert_bool(out_start.contains("No life in progress")).is_false()

	io.lines.clear()
	app.execute("thanhtuu")
	assert_bool(io.joined().contains("0 / 40 earned across lives")).is_true()
	assert_bool(io.joined().contains("No life in progress")).is_false()

	# Build a corrupt achievements file to test one-shot take_notice() in TerminalViews.achievements().
	var bad_path: String = _tmp_file("corrupt_ach.json")
	var bf := FileAccess.open(bad_path, FileAccess.WRITE)
	assert_that(bf).is_not_null()
	bf.store_string("{not valid json")
	bf.close()
	var store := _AchievementStore.new(bad_path)
	var book := _Achievements.new(gd, store)
	store.earn("truc_co", {"life": "Bạch Vân", "year": 1240, "age": 39})

	# Create a session with colour enabled to verify ANSI yellow warnings, categories, age, and tags.
	var color_io := BufferIO.new()
	color_io.color = true
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), null, book)
	s.player = TestFixtures.character({"hoa": 60.0}, 50, 1, 0)
	s.player.birth_mode = "tu_dinh"
	s.cheated = true
	s.death_reloaded = true
	s.playthrough_mode = KarmicRules.MODE_CONTINUE
	s.tribulation_enabled = false

	var view_lines: Array = TerminalViews.achievements(s, book, color_io)
	var joined: String = "\n".join(view_lines)

	# 1. Quarantine notice rendered on first call (in yellow) and drained on second call.
	assert_bool(joined.contains("corrupt") or joined.contains("unreadable") or joined.contains("backup")).is_true()
	assert_str(store.load_notice).is_equal("")
	var second_joined: String = "\n".join(TerminalViews.achievements(s, book, color_io))
	assert_bool(second_joined.contains("unreadable")).is_false()

	# 2. Header count, all 6 categories, earned age (`tuổi 39`), and `[One Life]` / `[Tribulation]` tags.
	assert_bool(joined.contains("1 / 40 earned across lives")).is_true()
	for cat in book.categories():
		assert_bool(joined.contains(str(cat.name))).override_failure_message("Missing category header: %s" % str(cat.name)).is_true()
	assert_bool(joined.contains("Bạch Vân, năm 1240, tuổi 39")).is_true()
	assert_bool(joined.contains("[One Life]")).is_true()
	assert_bool(joined.contains("[Tribulation]")).is_true()

	# 3. All 5 explicit yellow warnings present with ANSI yellow (`\u001b[33m`).
	assert_bool(joined.contains("\u001b[33m")).is_true()
	assert_bool(joined.contains("Tự Định")).is_true()
	assert_bool(joined.contains("--set")).is_true()
	assert_bool(joined.contains("death_reloaded")).is_true()
	assert_bool(joined.contains("Continue")).is_true()
	assert_bool(joined.contains("Heavenly Tribulation is OFF")).is_true()
	s.shutdown()
