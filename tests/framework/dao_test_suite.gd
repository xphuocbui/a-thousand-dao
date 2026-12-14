class_name DaoTestSuite
extends GdUnitTestSuite
## Base suite for this project's gdUnit4 tests. Adds message-first assertion helpers
## (`assert_eq`, `assert_near`, `assert_true`, `assert_false`, `assert_ok`, `assert_err`,
## `assert_dict_has`), automatic per-test locale/session/temp-dir cleanup, UI mounting helpers,
## and shared fixtures. Equality uses GDScript `==` (so 1 == 1.0 and dictionaries compare by
## content), as before the move.
##
## Usage:
## [codeblock]
## extends DaoTestSuite
## func test_addition_sums() -> void:
##     assert_eq(1 + 1, 2, "sum")
## [/codeblock]

static var _dao_tmp_seq: int = 0
static var _dao_ui_baseline_captured: bool = false
static var _dao_orig_min_size: Vector2i = Vector2i.ZERO
static var _dao_orig_size: Vector2i = Vector2i(1152, 648)
static var _dao_orig_scale_mode: Window.ContentScaleMode = Window.CONTENT_SCALE_MODE_DISABLED
static var _dao_orig_scale_aspect: Window.ContentScaleAspect = Window.CONTENT_SCALE_ASPECT_IGNORE
static var _dao_orig_scale_size: Vector2i = Vector2i.ZERO
static var _dao_orig_scale_factor: float = 1.0
static var _dao_orig_ts_locale: String = "en"
var _dao_saved_active_loc: Loc = null
var _dao_tracked_sessions: Array = []
var _dao_tmp_dirs: Array[String] = []


func _dao_capture_ui_baseline() -> void:
	if _dao_ui_baseline_captured:
		return
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return
	var win: Window = tree.root
	_dao_orig_min_size = win.min_size
	_dao_orig_size = win.size
	_dao_orig_scale_mode = win.content_scale_mode
	_dao_orig_scale_aspect = win.content_scale_aspect
	_dao_orig_scale_size = win.content_scale_size
	_dao_orig_scale_factor = win.content_scale_factor
	var ts_loc: String = TranslationServer.get_locale()
	_dao_orig_ts_locale = ts_loc if ts_loc != "" else "en"
	_dao_ui_baseline_captured = true


func _dao_reset_ui_globals() -> void:
	_dao_capture_ui_baseline()
	var tree: SceneTree = get_tree()
	if _dao_ui_baseline_captured and tree != null and tree.root != null:
		var win: Window = tree.root
		# Restore min_size before size so shrinking back from MapScreen's 1280x720 floor is never clamped.
		if win.min_size != _dao_orig_min_size:
			win.min_size = _dao_orig_min_size
		if win.size != _dao_orig_size:
			win.size = _dao_orig_size
		if win.content_scale_mode != _dao_orig_scale_mode:
			win.content_scale_mode = _dao_orig_scale_mode
		if win.content_scale_aspect != _dao_orig_scale_aspect:
			win.content_scale_aspect = _dao_orig_scale_aspect
		if win.content_scale_size != _dao_orig_scale_size:
			win.content_scale_size = _dao_orig_scale_size
		if not is_equal_approx(win.content_scale_factor, _dao_orig_scale_factor):
			win.content_scale_factor = _dao_orig_scale_factor
	if UiSymbols.is_colourblind():
		UiSymbols.set_colourblind(false)
	InputGuards.clear_test_ime_preedit()
	if _dao_ui_baseline_captured and TranslationServer.get_locale() != _dao_orig_ts_locale:
		TranslationServer.set_locale(_dao_orig_ts_locale)


func before() -> void:
	_dao_reset_ui_globals()
	HudReadouts.set_active_loc(TestFixtures.shared_loc("en"))


func before_test() -> void:
	_dao_reset_ui_globals()
	var cur: Loc = HudReadouts.active_loc()
	if cur == null:
		cur = TestFixtures.shared_loc("en")
		HudReadouts.set_active_loc(cur)
	_dao_saved_active_loc = cur


func after_test() -> void:
	for s in _dao_tracked_sessions:
		if s != null and is_instance_valid(s):
			(s as GameSession).shutdown()
	_dao_tracked_sessions.clear()
	var shared_en: Loc = TestFixtures.shared_loc("en")
	if shared_en.active_locale() != "en":
		shared_en.set_locale("en")
	HudReadouts.set_active_loc(
		_dao_saved_active_loc if _dao_saved_active_loc != null else shared_en
	)
	_dao_reset_ui_globals()


func after() -> void:
	for s in _dao_tracked_sessions:
		if s != null and is_instance_valid(s):
			(s as GameSession).shutdown()
	_dao_tracked_sessions.clear()
	for dir_path in _dao_tmp_dirs:
		_dao_rm_tree(dir_path)
	_dao_tmp_dirs.clear()
	_dao_reset_ui_globals()


## Registers [param s] so [method after_test] automatically calls [method GameSession.shutdown].
func track_session(s: GameSession) -> GameSession:
	if s != null:
		_dao_tracked_sessions.append(s)
	return s


## Runs [param fn] with [method HudReadouts.active_loc] temporarily set to [param locale_code],
## restoring the previous active [Loc] (or shared EN) afterward.
func with_locale(locale_code: String, fn: Callable) -> Variant:
	var prev: Loc = HudReadouts.active_loc()
	HudReadouts.set_active_loc(TestFixtures.shared_loc(locale_code))
	var res: Variant = fn.call()
	HudReadouts.set_active_loc(prev if prev != null else TestFixtures.shared_loc("en"))
	return res


## Creates a worker-unique temporary directory under [code]user://[/code] (keyed by process PID
## and monotonic counter) and registers it for recursive removal in [method after].
func make_tmp_dir(tag: String = "dao_test") -> String:
	_dao_tmp_seq += 1
	var safe_tag: String = tag.replace("/", "_").replace("\\", "_").replace(":", "_")
	var rel: String = "user://dao_tmp_%d_%d_%s" % [OS.get_process_id(), _dao_tmp_seq, safe_tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_dao_tmp_dirs.append(abs_p)
	return rel


static func _dao_rm_tree(dir_path: String) -> void:
	if dir_path == "" or not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_dao_rm_tree(dir_path.path_join(sub))
	for fname in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(fname))
	DirAccess.remove_absolute(dir_path)


## Registers [param ctrl] with [method auto_free] and mounts it as a child of this suite node.
func mount_control(ctrl: Control) -> Control:
	auto_free(ctrl)
	add_child(ctrl)
	return ctrl


## Finds a descendant node by exact name under [param root] (returns null if absent).
static func find_node(root: Node, node_name: String) -> Node:
	if root == null:
		return null
	return root.find_child(node_name, true, false)


## Recursively collects non-empty text from Label, RichTextLabel, Button, LineEdit, and TextEdit
## nodes under [param root], joined by newlines.
static func collect_texts(root: Node) -> String:
	var out := PackedStringArray()
	_collect_texts_rec(root, out)
	return "\n".join(out)


static func _collect_texts_rec(n: Node, out: PackedStringArray) -> void:
	if n == null:
		return
	if n is Label:
		var t: String = (n as Label).text
		if t != "":
			out.append(t)
	elif n is RichTextLabel:
		var t: String = (n as RichTextLabel).text
		if t != "":
			out.append(t)
	elif n is Button:
		var t: String = (n as Button).text
		if t != "":
			out.append(t)
	elif n is LineEdit:
		var t: String = (n as LineEdit).text
		if t != "":
			out.append(t)
	elif n is TextEdit:
		var t: String = (n as TextEdit).text
		if t != "":
			out.append(t)
	for child in n.get_children():
		_collect_texts_rec(child, out)


## Asserts equality with a message.
func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	assert_bool(same(actual, expected)).override_failure_message("%s: expected <%s> got <%s>" % [msg, str(expected), str(actual)]).is_true()


## GDScript `==`, except that inside dictionaries and arrays an int and a float of the same value are equal too
## (purities became floats, ADR-0004), as they are at the top level.
static func same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not same(a[k], b[k]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not same(a[i], b[i]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		return float(a) == float(b)
	return a == b


## Asserts a float is within [param tolerance] of [param expected].
func assert_near(actual: float, expected: float, tolerance: float, msg: String = "") -> void:
	assert_bool(absf(actual - expected) <= tolerance).override_failure_message("%s: expected %s ± %s got %s" % [msg, str(expected), str(tolerance), str(actual)]).is_true()


## Asserts a condition is true.
func assert_true(condition: bool, msg: String = "") -> void:
	assert_bool(condition).override_failure_message("%s: expected true" % msg).is_true()


## Asserts a condition is false.
func assert_false(condition: bool, msg: String = "") -> void:
	assert_bool(condition).override_failure_message("%s: expected false" % msg).is_false()


## Asserts a result dictionary has `ok == true`, printing `res.get("lines", res)` on failure.
func assert_ok(res: Dictionary, msg: String = "") -> void:
	var prefix: String = "%s: " % msg if msg != "" else ""
	assert_bool(bool(res.get("ok", false))).override_failure_message(
		"%sexpected ok=true, got %s" % [prefix, str(res.get("lines", res))]
	).is_true()


## Asserts a result dictionary has `ok == false`.
func assert_err(res: Dictionary, msg: String = "") -> void:
	var prefix: String = "%s: " % msg if msg != "" else ""
	assert_bool(bool(res.get("ok", false))).override_failure_message(
		"%sexpected ok=false, got %s" % [prefix, str(res.get("lines", res))]
	).is_false()


## Asserts dictionary [param d] contains [param key].
func assert_dict_has(d: Dictionary, key: Variant, msg: String = "") -> void:
	var prefix: String = "%s: " % msg if msg != "" else ""
	assert_bool(d.has(key)).override_failure_message(
		"%sexpected dictionary to have key <%s> (keys=%s)" % [prefix, str(key), str(d.keys())]
	).is_true()


## The real game data, loaded once per process (shared, read-only).
static func game_data() -> GameData:
	return TestFixtures.game_data()


## A fresh, isolated GameSession restored from a process-wide cached snapshot.
static func cached_session(seed_v: int = 4242, spec: Dictionary = {}, gd: GameData = null, llm: LlmService = null) -> GameSession:
	return TestFixtures.cached_session(seed_v, spec, gd, llm)


## A fresh, isolated WorldDB restored from a process-wide cached snapshot.
static func cached_world(seed_v: int = 4242, gd: GameData = null) -> WorldDB:
	return TestFixtures.cached_world(seed_v, gd)


## A fresh, isolated GameSession built from [method TestFixtures.small_game_data].
static func cached_small_session(seed_v: int = 4242, spec: Dictionary = {}, ratings_enabled: bool = false, llm: LlmService = null) -> GameSession:
	return TestFixtures.cached_small_session(seed_v, spec, ratings_enabled, llm)


## A fresh, isolated WorldDB built from [method TestFixtures.small_game_data].
static func cached_small_world(seed_v: int = 4242, ratings_enabled: bool = false) -> WorldDB:
	return TestFixtures.cached_small_world(seed_v, ratings_enabled)


## A seeded RNG for deterministic tests.
static func rng(seed_value: int = 12345) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r
