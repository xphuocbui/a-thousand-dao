extends SceneTree
## Systematic headless UI crawler across all MapScreen states, WindowHost windows/tabs,
## FullScreenHost screens/tabs, FightScreen, HUD panels, GameMenu, WindowHost history (incl. gone),
## locale switches (en <-> vi), post-load reload, and dual resolutions (1920x1080 & 1280x720).
##
## Usage:
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/qa/crawl_ui.gd
##   [-- --report-json=res://production/qa/reports/ui-crawl-2026-12-04.json] [--budget-ms=90000] [--verbose]
##
## Watchdog (FP-03): the budget is wall-clock (Time.get_ticks_msec), not SceneTree time. Every phase and every
## awaited frame checks it on the main thread (UI_CRAWL_WATCHDOG_TIMEOUT, exit 2), and a watchdog thread kills the
## process if the main thread stops returning to the loop (a synchronous stall the frame checks cannot see).
## Each phase prints `UI_CRAWL_PHASE +<ms> <label>`; --verbose also prints each first-visited screen.

const MAP_SCENE_PATH := "res://src/ui/greybox/map_screen.tscn"
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const SEED_VALUE := 7331
const RES_1080 := Vector2i(1920, 1080)
const RES_720 := Vector2i(1280, 720)

const FORBIDDEN_LITERALS := [
	["raw warning emoji (U+26A0)", "⚠"],
	["raw lock emoji (U+1F512)", "🔒"],
	["raw CLI hint ('tree start)", "'tree start"],
	["raw ASCII route placeholder ( · ... · )", " · ... · "],
	["raw Unicode route placeholder ( · … · )", " · … · "],
]

const _EN_FORBIDDEN_VI_TOKENS: PackedStringArray = [
	"luyện khí",
	"trúc cơ",
	"kết đan",
	"nguyên anh",
	"hóa thần",
	"hoá thần",
	"nhất mạch",
	"đạo lữ",
	"cân bằng",
	"đạo thống",
]

const _EN_ALLOWED_PROPER_NOUN_PHRASES: PackedStringArray = [
	"hóa thần quả",
	"hóa thần đan",
	"trúc cơ đan",
	"kết đan đan",
	"luyện khí phòng",
	"luyện khí sư",
]

const _VI_FORBIDDEN_EN_TOKENS: PackedStringArray = [
	"(age ",
	"rogue cultivator",
	"aging sect master",
	"divine decree",
	"sect master",
	"cultivation realm",
	"breakthrough chance",
	"spirit stone",
	"life expectancy",
	"world legends",
	"character finder",
]

var _re_l10n_key: RegEx
var _re_missing_marker: RegEx
var _re_el_key: RegEx
var _re_todo: RegEx
var _re_emoji: RegEx
var _re_unsub_token: RegEx

var _screens_visited: Array[String] = []
var _text_findings: Array[Dictionary] = []
var _annotated_vi_findings: Array[Dictionary] = []
var _truncated_labels: Array[Dictionary] = []
var _layout_findings: Array[Dictionary] = []
var _runtime_findings: Array[Dictionary] = []
var _seen_finding_keys: Dictionary = {}
var _clean_text_cache: Dictionary = {}
var _clean_en_text_cache: Dictionary = {}
var _clean_vi_text_cache: Dictionary = {}
var _orphan_checkpoints: Array[Dictionary] = []
var _locale_switch_timings: Array[Dictionary] = []

## Wall-clock watchdog state (FP-03). `_wd_label` is shared with the watchdog thread under `_wd_mutex`.
const DEFAULT_BUDGET_MS := 300000
const HARD_KILL_GRACE_MS := 15000
const VALID_SUITES := [
	"all",
	"early_mid_en",
	"mid_vi_postload",
	"observer_god",
	"observer",
	"god_mode",
	"npc_agency",
	"npc_agency_obs",
	"npc_agency_mortal",
	"emergent_arcs",
	"emergent_arcs_obs",
	"emergent_arcs_mortal",
]
var _t0_ms: int = 0
var _budget_ms: int = DEFAULT_BUDGET_MS
var _verbose: bool = false
var _suite: String = "all"
var _emergent_arcs_live_total: int = -1
var _emergent_arcs_mortal_totals: Array[int] = []
var _emergent_arcs_mortal_after_step_total: int = -1
var _emergent_arcs_mortal_revealed_total: int = -1
var _emergent_arcs_mortal_fog_audit_note: String = ""
var _timed_out: bool = false
var _finishing: bool = false
var _wd_mutex := Mutex.new()
var _wd_label: String = "init"
var _wd_stop: bool = false
var _wd_thread: Thread


func _initialize() -> void:
	_t0_ms = Time.get_ticks_msec()
	_budget_ms = maxi(1000, int(_arg_val("--budget-ms", str(DEFAULT_BUDGET_MS))))
	_verbose = OS.get_cmdline_user_args().has("--verbose")
	_suite = _arg_val("--suite", "all").strip_edges().to_lower()
	if _suite == "":
		_suite = "all"
	_compile_regexes()
	_wd_thread = Thread.new()
	_wd_thread.start(_watchdog_loop)
	_run.call_deferred()


## Milliseconds of wall-clock time since the crawl started.
func _elapsed_ms() -> int:
	return Time.get_ticks_msec() - _t0_ms


func _set_wd_label(label: String) -> void:
	_wd_mutex.lock()
	_wd_label = label
	_wd_mutex.unlock()


func _get_wd_label() -> String:
	_wd_mutex.lock()
	var s: String = _wd_label
	_wd_mutex.unlock()
	return s


## Phase checkpoint: prints the wall-clock offset and label, and enforces the budget.
func _phase(label: String) -> void:
	_set_wd_label(label)
	print("UI_CRAWL_PHASE +%dms %s" % [_elapsed_ms(), label])
	_check_budget()


## Main-thread budget check: past the wall-clock budget, report where and exit 2.
func _check_budget() -> void:
	if _timed_out or _elapsed_ms() <= _budget_ms:
		return
	_timed_out = true
	printerr("UI_CRAWL_WATCHDOG_TIMEOUT wall=%dms budget=%dms at=%s" % [_elapsed_ms(), _budget_ms, _get_wd_label()])
	_finish(2)


## Watchdog thread: if the main thread has not exited within budget + grace (a synchronous stall that never
## returns to the frame loop), print where it was and kill the process so CI fails fast instead of hanging.
func _watchdog_loop() -> void:
	var hard_ms: int = _budget_ms + HARD_KILL_GRACE_MS
	while true:
		OS.delay_msec(200)
		_wd_mutex.lock()
		var stop: bool = _wd_stop
		var label: String = _wd_label
		_wd_mutex.unlock()
		if stop:
			return
		if _elapsed_ms() > hard_ms:
			printerr("UI_CRAWL_WATCHDOG_TIMEOUT (main thread stalled) wall=%dms budget=%dms at=%s" % [_elapsed_ms(), _budget_ms, label])
			OS.kill(OS.get_process_id())
			return


## Stops the watchdog thread, then quits with `code`. Every exit goes through here; the first exit code wins.
func _finish(code: int) -> void:
	if _finishing:
		return
	_finishing = true
	_wd_mutex.lock()
	_wd_stop = true
	_wd_mutex.unlock()
	if _wd_thread != null and _wd_thread.is_started():
		_wd_thread.wait_to_finish()
	_wd_thread = null
	quit(code)


func _compile_regexes() -> void:
	_re_l10n_key = RegEx.new()
	_re_l10n_key.compile("\\b(?:ui|err|a11y|tip)\\.[a-z0-9_]+(?:\\.[a-z0-9_]+)+")
	_re_missing_marker = RegEx.new()
	_re_missing_marker.compile("\\[MISSING:[^\\]]*\\]")
	_re_el_key = RegEx.new()
	_re_el_key.compile("(?<![A-Za-z0-9_])el:[a-z0-9_]*")
	_re_todo = RegEx.new()
	_re_todo.compile("\\b(?:TODO|FIXME|PLACEHOLDER)\\b")
	_re_emoji = RegEx.new()
	_re_emoji.compile("[\\x{1F300}-\\x{1FAFF}\\x{26A0}\\x{2705}\\x{274C}\\x{2B50}]")
	_re_unsub_token = RegEx.new()
	_re_unsub_token.compile("\\{[a-zA-Z0-9_]+\\}")


func _frames(n: int = 2) -> void:
	for _i in n:
		await process_frame
		_check_budget()


func _arg_val(prefix: String, default_val: String = "") -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i in args.size():
		var a: String = args[i]
		if a.begins_with(prefix + "="):
			return a.substr(prefix.length() + 1)
		if a == prefix and i + 1 < args.size():
			return args[i + 1]
	return default_val


func _build_headless_gd() -> GameData:
	var base := GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()

	var hud_cfg: Dictionary = base.file("ui_hud").duplicate(true)
	var gb: Dictionary = Dictionary(hud_cfg.get("greybox", {})).duplicate(true)
	for k in ["far_layer", "near_layer", "place_sprites", "near_hi"]:
		gb[k] = ""
	gb["terrain_shader"] = {}
	gb["alive"] = {}
	hud_cfg["greybox"] = gb
	files_copy["ui_hud"] = hud_cfg

	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast_n: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast_n += int(n)
	wg["people"]["world_cultivators"] = cast_n + 80
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg

	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk

	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


func _record_orphan(label: String) -> int:
	var cnt: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_orphan_checkpoints.append({"label": label, "count": cnt})
	return cnt


func _add_text_finding(ctx: String, where: String, kind: String, snippet: String) -> void:
	var dedup := "%s|%s|%s|%s" % [ctx, where, kind, snippet.substr(0, 80)]
	if _seen_finding_keys.has(dedup):
		return
	_seen_finding_keys[dedup] = true
	_text_findings.append({
		"context": ctx,
		"node": where,
		"kind": kind,
		"snippet": snippet.substr(0, 140),
	})


func _add_layout_finding(ctx: String, where: String, kind: String, detail: String) -> void:
	var dedup := "%s|%s|%s|%s" % [ctx, where, kind, detail]
	if _seen_finding_keys.has(dedup):
		return
	_seen_finding_keys[dedup] = true
	_layout_findings.append({
		"context": ctx,
		"node": where,
		"kind": kind,
		"detail": detail,
	})


func _add_runtime_finding(ctx: String, detail: String) -> void:
	var dedup := "RT|%s|%s" % [ctx, detail]
	if _seen_finding_keys.has(dedup):
		return
	_seen_finding_keys[dedup] = true
	_runtime_findings.append({
		"context": ctx,
		"detail": detail,
	})


func _add_annotated_vi_finding(ctx: String, where: String, snippet: String) -> void:
	var dedup := "ANN|%s|%s|%s" % [ctx, where, snippet.substr(0, 80)]
	if _seen_finding_keys.has(dedup):
		return
	_seen_finding_keys[dedup] = true
	_annotated_vi_findings.append({
		"context": ctx,
		"node": where,
		"kind": "annotated_vi_in_en",
		"snippet": snippet.substr(0, 140),
	})


func _add_truncated_label_finding(ctx: String, where: String, detail: String, text_s: String) -> void:
	var dedup := "TRUNC|%s|%s|%s" % [ctx, where, text_s.substr(0, 80)]
	if _seen_finding_keys.has(dedup):
		return
	_seen_finding_keys[dedup] = true
	_truncated_labels.append({
		"context": ctx,
		"node": where,
		"kind": "truncated_label",
		"detail": detail,
		"text": text_s.substr(0, 140),
	})


static func find_vi_token_in_en(txt: String) -> String:
	if txt.is_empty():
		return ""
	var low: String = txt.to_lower()
	for tok in _EN_FORBIDDEN_VI_TOKENS:
		if low.contains(tok):
			return tok
	return ""


static func _is_pos_inside_allowed_proper_noun(low: String, pos: int, tok_len: int) -> bool:
	for phrase in _EN_ALLOWED_PROPER_NOUN_PHRASES:
		var sf: int = 0
		while sf < low.length():
			var pidx: int = low.find(phrase, sf)
			if pidx < 0:
				break
			if pos >= pidx and pos + tok_len <= pidx + phrase.length():
				return true
			sf = pidx + phrase.length()
	return false


## Classifies every VI token inside an EN string as either `"annotated_vi_in_en"` (inside
## `(...)` immediately preceded by English/Latin text, e.g. `"Foundation (Trúc Cơ)"`, or an
## intentional proper pill/herb/room/craft name like `"Trúc Cơ Đan"`) or
## `"bare_vi_in_en"` (unannotated leak — target 0!). If ANY occurrence is bare, returns bare.
static func classify_vi_token_in_en(txt: String) -> Dictionary:
	if txt.is_empty():
		return {"kind": "", "token": ""}
	var low: String = txt.to_lower()
	var first_ann_tok: String = ""
	for tok in _EN_FORBIDDEN_VI_TOKENS:
		var search_from: int = 0
		while search_from < low.length():
			var idx: int = low.find(tok, search_from)
			if idx < 0:
				break
			var is_ann: bool = _is_pos_inside_english_paren(txt, idx, tok.length()) or _is_pos_inside_allowed_proper_noun(low, idx, tok.length())
			if not is_ann:
				return {"kind": "bare_vi_in_en", "token": tok}
			if first_ann_tok == "":
				first_ann_tok = tok
			search_from = idx + tok.length()
	if first_ann_tok != "":
		return {"kind": "annotated_vi_in_en", "token": first_ann_tok}
	return {"kind": "", "token": ""}


static func classify_en_token_in_vi(txt: String) -> Dictionary:
	if txt.is_empty():
		return {"kind": "", "token": ""}
	var low: String = txt.to_lower()
	for tok in _VI_FORBIDDEN_EN_TOKENS:
		if low.contains(tok):
			return {"kind": "bare_en_in_vi", "token": tok}
	return {"kind": "", "token": ""}


func _current_git_branch() -> String:
	var out: Array = []
	var rc: int = OS.execute("git", ["rev-parse", "--abbrev-ref", "HEAD"], out, false)
	if rc == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	return "unknown"


func _current_git_head_commit() -> String:
	var out: Array = []
	var rc: int = OS.execute("git", ["rev-parse", "HEAD"], out, false)
	if rc == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	var env_head: String = OS.get_environment("TTD_VERIFIED_GIT_HEAD").strip_edges()
	return env_head if not env_head.is_empty() else "unknown"


func _current_git_write_tree() -> String:
	var out: Array = []
	var rc: int = OS.execute("git", ["write-tree"], out, false)
	if rc == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	var env_tree: String = OS.get_environment("TTD_VERIFIED_GIT_TREE").strip_edges()
	return env_tree if not env_tree.is_empty() else "unknown"


func _current_git_short_commit(head_fallback: String = "") -> String:
	var out: Array = []
	var rc: int = OS.execute("git", ["rev-parse", "--short", "HEAD"], out, false)
	if rc == 0 and not out.is_empty():
		var s: String = str(out[0]).strip_edges()
		if not s.is_empty():
			return s
	if head_fallback != "" and head_fallback != "unknown":
		return head_fallback.left(9)
	return "working-tree"


static func _is_pos_inside_english_paren(txt: String, pos: int, tok_len: int) -> bool:
	var open_p: int = txt.rfind("(", pos)
	if open_p < 0:
		return false
	var close_between: int = txt.rfind(")", pos)
	if close_between > open_p:
		return false
	var close_p: int = txt.find(")", pos + tok_len)
	if close_p < 0:
		return false
	var prefix: String = txt.substr(0, open_p).strip_edges()
	if prefix.is_empty():
		return false
	# Require at least one ASCII letter in the word immediately preceding `(`.
	var tail_start: int = maxi(0, prefix.length() - 24)
	var tail: String = prefix.substr(tail_start)
	for i in range(tail.length() - 1, -1, -1):
		var c: int = tail.unicode_at(i)
		if (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			return true
		if tail[i] == "\n":
			break
	return false


## Returns true if a visible Label is horizontally clipped or ellipsis-truncated at its current size.
static func is_label_truncated(lbl: Label) -> bool:
	if lbl == null or not is_instance_valid(lbl):
		return false
	var txt: String = lbl.text
	if txt.strip_edges().is_empty():
		return false
	var sz: Vector2 = lbl.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return false
	if lbl.max_lines_visible > 0 and lbl.get_line_count() > lbl.max_lines_visible:
		return true
	if lbl.get_visible_line_count() < lbl.get_line_count():
		return true
	if lbl.autowrap_mode == TextServer.AUTOWRAP_OFF and (lbl.clip_text or lbl.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
		var font: Font = lbl.get_theme_font("font")
		if font != null:
			var fsize: int = lbl.get_theme_font_size("font_size")
			var lines: PackedStringArray = txt.split("\n")
			for ln in lines:
				var measured_w: float = font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
				if measured_w > sz.x + 1.5:
					return true
	return false


static func is_button_truncated(btn: Button) -> bool:
	if btn == null or not is_instance_valid(btn):
		return false
	var txt: String = btn.text
	if txt.strip_edges().is_empty():
		return false
	var sz: Vector2 = btn.size
	if sz.x <= 1.0:
		return false
	if btn.clip_text or btn.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING:
		var font: Font = btn.get_theme_font("font")
		if font != null:
			var fsize: int = btn.get_theme_font_size("font_size")
			var measured_w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
			var pad_w: float = 12.0 + (btn.get_theme_constant("h_separation") + 16.0 if btn.icon != null else 0.0)
			var sb: StyleBox = btn.get_theme_stylebox("normal")
			if sb != null:
				pad_w = sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT) + (btn.get_theme_constant("h_separation") + 16.0 if btn.icon != null else 0.0)
			if measured_w + pad_w > sz.x + 1.5:
				return true
	return false


func _check_text(txt: String, ctx: String, where: String, is_en: bool = false, is_vi: bool = false) -> void:
	if txt.is_empty():
		return
	if txt.strip_edges() == "":
		_clean_text_cache[txt] = true
		return
	var found: bool = false
	if not _clean_text_cache.has(txt):
		for rule in FORBIDDEN_LITERALS:
			if txt.contains(str(rule[1])):
				_add_text_finding(ctx, where, str(rule[0]), txt)
				found = true
		if _re_missing_marker.search(txt) != null:
			_add_text_finding(ctx, where, "missing_l10n_marker", txt)
			found = true
		if _re_l10n_key.search(txt) != null:
			_add_text_finding(ctx, where, "raw_l10n_key", txt)
			found = true
		if _re_el_key.search(txt) != null:
			_add_text_finding(ctx, where, "raw_el_key", txt)
			found = true
		if _re_todo.search(txt) != null:
			var is_art_ph: bool = where.contains("PlaceholderLabel") or txt == "PLACEHOLDER" or txt.begins_with("PLACEHOLDER —") or txt.begins_with("PLACEHOLDER ·")
			_add_text_finding(ctx, where, "placeholder_art" if is_art_ph else "todo_or_placeholder", txt)
			found = true
		if _re_emoji.search(txt) != null:
			_add_text_finding(ctx, where, "forbidden_emoji", txt)
			found = true
		if _re_unsub_token.search(txt) != null:
			_add_text_finding(ctx, where, "unsubstituted_token", txt)
			found = true
		if not found:
			_clean_text_cache[txt] = true
	if is_en and not _clean_en_text_cache.has(txt):
		var cls: Dictionary = classify_vi_token_in_en(txt)
		var vi_kind: String = str(cls.get("kind", ""))
		var vi_tok: String = str(cls.get("token", ""))
		if vi_kind == "bare_vi_in_en":
			_add_text_finding(ctx, where, "bare_vi_in_en", "%s in: %s" % [vi_tok, txt.left(120)])
		elif vi_kind == "annotated_vi_in_en":
			_add_annotated_vi_finding(ctx, where, "%s in: %s" % [vi_tok, txt.left(120)])
		else:
			_clean_en_text_cache[txt] = true
	if is_vi and not _clean_vi_text_cache.has(txt):
		var en_cls: Dictionary = classify_en_token_in_vi(txt)
		var en_kind: String = str(en_cls.get("kind", ""))
		var en_tok: String = str(en_cls.get("token", ""))
		if en_kind == "bare_en_in_vi":
			_add_text_finding(ctx, where, "bare_en_in_vi", "%s in: %s" % [en_tok, txt.left(120)])
		else:
			_clean_vi_text_cache[txt] = true


func _check_text_lazy(txt: String, ctx: String, ctl: Node, ms: Control, suffix: String = "", is_en: bool = false, is_vi: bool = false) -> void:
	if txt.is_empty():
		return
	if _clean_text_cache.has(txt) and (not is_en or _clean_en_text_cache.has(txt)) and (not is_vi or _clean_vi_text_cache.has(txt)):
		return
	var where: String = _node_path_label(ctl, ms)
	if suffix != "":
		where += suffix
	_check_text(txt, ctx, where, is_en, is_vi)


func _collect_tip_strings(tip: Variant, out: Array[String]) -> void:
	if tip is String:
		var s: String = tip
		if s != "":
			out.append(s)
	elif tip is Dictionary:
		var d: Dictionary = tip
		for k in ["title", "fact", "summary", "text", "body", "reason"]:
			if d.has(k) and str(d[k]) != "":
				out.append(str(d[k]))
		if d.has("lines") and d.lines is Array:
			for ln in Array(d.lines):
				out.append(str(ln))
	elif tip is Array:
		for item in Array(tip):
			_collect_tip_strings(item, out)


func _node_path_label(n: Node, scope_root: Node) -> String:
	var parts: Array[String] = []
	var cur: Node = n
	while cur != null and cur != scope_root:
		parts.append("%s(%s)" % [cur.name, cur.get_class()])
		cur = cur.get_parent()
		if parts.size() >= 6:
			break
	parts.reverse()
	return "/".join(parts)


func _is_zero_size_exempt(c: Control) -> bool:
	if c is Label:
		return (c as Label).text.strip_edges() == ""
	if c is RichTextLabel:
		return (c as RichTextLabel).get_parsed_text().strip_edges() == ""
	if c is Button:
		return (c as Button).text.strip_edges() == "" and (c as Button).icon == null
	if c is TextureRect:
		return (c as TextureRect).texture == null
	if c is Container or c.get_class() == "Control":
		return c.get_child_count() == 0
	return false


func _find_clipping_ancestors(c: Control, ms_root: Node) -> Dictionary:
	var scroll_anc: ScrollContainer = null
	var clip_anc: Control = null
	var p: Node = c.get_parent()
	while p != null and p != ms_root:
		if p is ScrollContainer and scroll_anc == null:
			scroll_anc = p as ScrollContainer
		elif p is Control and (p as Control).clip_contents and clip_anc == null:
			clip_anc = p as Control
		p = p.get_parent()
	return {"scroll": scroll_anc, "clip": clip_anc}


func _audit_tree(ms: Control, scope: Node, ctx: String, vp_size: Vector2) -> void:
	if not _screens_visited.has(ctx):
		_screens_visited.append(ctx)
		_set_wd_label(ctx)
		if _verbose:
			print("UI_CRAWL_SCREEN +%dms %s" % [_elapsed_ms(), ctx])
	if scope == null or not is_instance_valid(scope):
		_add_runtime_finding(ctx, "scope node is null/invalid")
		return
	if scope is CanvasLayer and not (scope as CanvasLayer).visible:
		return
	if scope is Control and not (scope as Control).is_visible_in_tree():
		return
	var anc_chk: Node = scope.get_parent()
	while anc_chk != null:
		if anc_chk is CanvasLayer and not (anc_chk as CanvasLayer).visible:
			return
		anc_chk = anc_chk.get_parent()

	var vp_rect := Rect2(Vector2.ZERO, vp_size)
	var is_en_ctx: bool = (
		ms != null
		and ms.loc != null
		and ms.loc.active_locale() == "en"
		and not ctx.contains("_vi/")
		and not ctx.contains("PSEUDO")
	)
	var is_vi_ctx: bool = (
		ms != null
		and ms.loc != null
		and ms.loc.active_locale() == "vi"
		and not ctx.contains("_en/")
		and not ctx.contains("PSEUDO")
	)
	var init_anc: Dictionary = _find_clipping_ancestors(scope as Control, ms) if scope is Control else {"scroll": null, "clip": null}
	var stack_n: Array[Node] = [scope]
	var stack_sc: Array[ScrollContainer] = [init_anc.get("scroll", null) as ScrollContainer]
	var stack_cl: Array[Control] = [init_anc.get("clip", null) as Control]
	while not stack_n.is_empty():
		var n: Node = stack_n.pop_back()
		var sc: ScrollContainer = stack_sc.pop_back()
		var clip_c: Control = stack_cl.pop_back()
		if n == null or not is_instance_valid(n):
			continue
		if n is CanvasLayer and not (n as CanvasLayer).visible:
			continue
		var child_sc: ScrollContainer = sc
		var child_cl: Control = clip_c
		if n is Control:
			var ctl := n as Control
			if not ctl.visible or not ctl.is_visible_in_tree():
				continue
			if ctl.tooltip_text != "":
				_add_text_finding(ctx, _node_path_label(ctl, ms), "builtin_tooltip_text", ctl.tooltip_text)

			if ctl is Label:
				var lbl_c := ctl as Label
				_check_text_lazy(lbl_c.text, ctx, ctl, ms, "", is_en_ctx, is_vi_ctx)
				if is_label_truncated(lbl_c):
					_add_truncated_label_finding(ctx, _node_path_label(lbl_c, ms), "size=%.1fx%.1f overrun=%d lines=%d/%d" % [lbl_c.size.x, lbl_c.size.y, lbl_c.text_overrun_behavior, lbl_c.get_visible_line_count(), lbl_c.get_line_count()], lbl_c.text)
			elif ctl is RichTextLabel:
				_check_text_lazy((ctl as RichTextLabel).get_parsed_text(), ctx, ctl, ms, "", is_en_ctx, is_vi_ctx)
			elif ctl is Button:
				var btn_c := ctl as Button
				_check_text_lazy(btn_c.text, ctx, ctl, ms, "", is_en_ctx, is_vi_ctx)
				if is_button_truncated(btn_c):
					_add_truncated_label_finding(ctx, _node_path_label(btn_c, ms), "button size=%.1fx%.1f overrun=%d clip=%s" % [btn_c.size.x, btn_c.size.y, btn_c.text_overrun_behavior, str(btn_c.clip_text)], btn_c.text)
			elif ctl is LinkButton:
				_check_text_lazy((ctl as LinkButton).text, ctx, ctl, ms, "", is_en_ctx, is_vi_ctx)
			elif ctl is LineEdit:
				_check_text_lazy((ctl as LineEdit).placeholder_text, ctx, ctl, ms, ".placeholder", is_en_ctx, is_vi_ctx)
				_check_text_lazy((ctl as LineEdit).text, ctx, ctl, ms, ".text", is_en_ctx, is_vi_ctx)

			if ctl.has_meta(TooltipLayer.META):
				var tip_strs: Array[String] = []
				_collect_tip_strings(ctl.get_meta(TooltipLayer.META), tip_strs)
				for ts in tip_strs:
					_check_text_lazy(ts, ctx, ctl, ms, ".tooltip", is_en_ctx, is_vi_ctx)

			if ctl.modulate.a > 0.01 and ctl.name != "A11yLiveRegion":
				var sz: Vector2 = ctl.size
				if (sz.x <= 0.5 or sz.y <= 0.5) and not _is_zero_size_exempt(ctl):
					_add_layout_finding(ctx, _node_path_label(ctl, ms), "zero_size", "size=%s min=%s" % [str(sz), str(ctl.custom_minimum_size)])
				elif sz.x > 0.5 and sz.y > 0.5:
					var gr: Rect2 = ctl.get_global_rect()
					if sc == null and clip_c == null:
						if gr.position.x < vp_rect.position.x - 2.0 or gr.position.y < vp_rect.position.y - 2.0 or gr.end.x > vp_rect.end.x + 2.0 or gr.end.y > vp_rect.end.y + 2.0:
							_add_layout_finding(ctx, _node_path_label(ctl, ms), "viewport_overflow", "rect=%s vp=%s" % [str(gr), str(vp_size)])
					elif sc != null:
						var sc_r: Rect2 = sc.get_global_rect()
						var h_off: bool = sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED or sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER
						if h_off and (gr.position.x < sc_r.position.x - 2.0 or gr.end.x > sc_r.end.x + 2.0):
							_add_layout_finding(ctx, _node_path_label(ctl, ms), "scroll_horiz_overflow", "rect=%s scroll=%s" % [str(gr), str(sc_r)])
						var v_off: bool = sc.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED or sc.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER
						if v_off and (gr.position.y < sc_r.position.y - 2.0 or gr.end.y > sc_r.end.y + 2.0):
							_add_layout_finding(ctx, _node_path_label(ctl, ms), "scroll_vert_overflow", "rect=%s scroll=%s" % [str(gr), str(sc_r)])

			if ctl != ms:
				if ctl is ScrollContainer:
					child_sc = ctl as ScrollContainer
				elif ctl.clip_contents and child_cl == null:
					child_cl = ctl

		for ch in n.get_children():
			stack_n.append(ch)
			stack_sc.append(child_sc)
			stack_cl.append(child_cl)

	if scope == ms._win:
		_audit_window_host_bounds(ms, ctx, vp_size)
	elif scope == ms._full:
		_audit_full_overlay_clearance(ms, ctx, vp_size)


func _audit_window_host_bounds(ms: Control, ctx: String, vp_size: Vector2) -> void:
	var wh: WindowHost = ms._win
	if wh == null or not is_instance_valid(wh) or not wh.visible or not wh.is_visible_in_tree():
		return
	if wh.size.x <= 0.5 or wh.size.y <= 0.5:
		return
	var host_r: Rect2 = wh.get_global_rect()
	var slot_bottom: float = vp_size.y * wh.anchor_bottom + wh.offset_bottom
	if host_r.end.y > slot_bottom + 2.0:
		_add_layout_finding(
			ctx,
			"WindowHost",
			"z6_slot_bottom_overflow",
			"host_end_y=%.1f slot_bottom=%.1f host=%s" % [host_r.end.y, slot_bottom, str(host_r)]
		)
	if ms._z3 != null and is_instance_valid(ms._z3) and ms._z3.is_visible_in_tree():
		var z3_r: Rect2 = ms._z3.get_global_rect()
		var z3_inter: Rect2 = host_r.intersection(z3_r)
		if z3_inter.size.x > 2.0 and z3_inter.size.y > 2.0:
			_add_layout_finding(
				ctx,
				"WindowHost vs Z3",
				"z6_overlaps_z3",
				"intersection=%s host=%s z3=%s" % [str(z3_inter), str(host_r), str(z3_r)]
			)
	var cur_kind: String = wh.current_kind()
	var cur_w: GameWindow = wh.window(cur_kind) if cur_kind != "" else null
	if cur_w == null or not is_instance_valid(cur_w) or not cur_w.is_visible_in_tree() or cur_w.size.y <= 0.5:
		return
	var win_r: Rect2 = cur_w.get_global_rect()
	if win_r.end.y > host_r.end.y + 2.0:
		_add_layout_finding(
			ctx,
			"WindowHost/%s" % cur_kind,
			"z6_window_bottom_overflow",
			"win_end_y=%.1f host_end_y=%.1f win=%s host=%s" % [win_r.end.y, host_r.end.y, str(win_r), str(host_r)]
		)
	if cur_w.bar != null and is_instance_valid(cur_w.bar) and cur_w.bar.is_visible_in_tree() and cur_w.bar.size.y > 0.5:
		var bar_r: Rect2 = cur_w.bar.get_global_rect()
		if bar_r.end.y > host_r.end.y + 2.0:
			_add_layout_finding(
				ctx,
				"WindowHost/%s/bar" % cur_kind,
				"z6_footer_bottom_overflow",
				"bar_end_y=%.1f host_end_y=%.1f bar=%s host=%s" % [bar_r.end.y, host_r.end.y, str(bar_r), str(host_r)]
			)
	# Verify non-scrolled, non-clipped chrome children stay inside Z6's bottom edge without flagging
	# intentional horizontal exterior chrome (e.g. ProvinceWindow's WorksWingOverlay / WorksWingToggle).
	var bstack: Array[Node] = []
	for ch in cur_w.get_children():
		bstack.append(ch)
	while not bstack.is_empty():
		var cn: Node = bstack.pop_back()
		if cn == null or not is_instance_valid(cn) or not (cn is Control):
			continue
		var cctl := cn as Control
		if not cctl.visible or not cctl.is_visible_in_tree() or cctl.modulate.a <= 0.01:
			continue
		if cctl.name in ["WorksWingOverlay", "WorksWingToggle", "A11yLiveRegion"]:
			continue
		if cctl.size.x > 0.5 and cctl.size.y > 0.5:
			var cr: Rect2 = cctl.get_global_rect()
			if cr.end.y > host_r.end.y + 2.0:
				_add_layout_finding(
					ctx,
					_node_path_label(cctl, ms),
					"z6_child_bottom_overflow",
					"child_end_y=%.1f host_end_y=%.1f rect=%s host=%s"
					% [cr.end.y, host_r.end.y, str(cr), str(host_r)]
				)
		if cctl is ScrollContainer or cctl.clip_contents:
			continue
		for gch in cctl.get_children():
			bstack.append(gch)


func _audit_full_overlay_clearance(ms: Control, ctx: String, vp_size: Vector2) -> void:
	if ms._full == null or not is_instance_valid(ms._full) or not ms._full.is_visible_in_tree():
		return
	var footer_top_y: float = vp_size.y - 85.0
	if (
		ms._hint_banner != null
		and is_instance_valid(ms._hint_banner)
		and ms._hint_banner.is_visible_in_tree()
		and ms._hint_banner.size.y > 0.5
		and ms._hint_banner.modulate.a > 0.01
	):
		var hr: Rect2 = ms._hint_banner.get_global_rect()
		if hr.end.y > footer_top_y + 2.0:
			_add_layout_finding(
				ctx,
				"OnboardingHintBanner",
				"full_hint_overlaps_footer",
				"hint_end_y=%.1f footer_top_y=%.1f rect=%s vp=%s" % [hr.end.y, footer_top_y, str(hr), str(vp_size)]
			)
		var tab_scope: Node = ms._full.current() if (ms._full.has_method("current") and ms._full.current() != null) else ms._full
		if tab_scope != null and is_instance_valid(tab_scope):
			var checked_btns: Dictionary = {}
			for strip_name in ["WorkbenchTabs", "TabBar", "JumpButtons", "SectionJumpBar", "DaoDoTabBar"]:
				var strip_n: Node = tab_scope.find_child(strip_name, true, false)
				if strip_n == null or not is_instance_valid(strip_n) or not (strip_n is Control):
					continue
				var strip_ctl := strip_n as Control
				if not strip_ctl.visible or not strip_ctl.is_visible_in_tree():
					continue
				var tab_btns: Array[Control] = []
				var btn_map_v: Variant = strip_ctl.get_meta(&"tab_buttons", null)
				if btn_map_v is Dictionary:
					for bk in (btn_map_v as Dictionary):
						var mapped_b: Variant = (btn_map_v as Dictionary)[bk]
						if mapped_b is Control:
							tab_btns.append(mapped_b as Control)
				for desc_b in strip_ctl.find_children("*", "Button", true, false):
					if desc_b is Control:
						tab_btns.append(desc_b as Control)
				for tb in tab_btns:
					if tb == null or not is_instance_valid(tb):
						continue
					var bid: int = tb.get_instance_id()
					if checked_btns.has(bid):
						continue
					checked_btns[bid] = true
					if not tb.visible or not tb.is_visible_in_tree() or tb.size.x <= 0.5 or tb.size.y <= 0.5:
						continue
					var br: Rect2 = tb.get_global_rect()
					var inter: Rect2 = hr.intersection(br)
					if inter.size.x > 2.0 and inter.size.y > 2.0:
						_add_layout_finding(
							ctx,
							"OnboardingHintBanner vs %s/%s" % [strip_ctl.name, tb.name],
							"full_hint_overlaps_tab_bar",
							"intersection=%s hint=%s tab=%s" % [str(inter), str(hr), str(br)]
						)
	if ms._toast_stack != null and is_instance_valid(ms._toast_stack) and ms._toast_stack.is_visible_in_tree():
		for ch in ms._toast_stack.get_children():
			if not (ch is Control):
				continue
			var tc := ch as Control
			if not tc.visible or not tc.is_visible_in_tree() or tc.size.y <= 0.5 or tc.modulate.a <= 0.01:
				continue
			var tr: Rect2 = tc.get_global_rect()
			if tr.end.y > footer_top_y + 2.0:
				_add_layout_finding(
					ctx,
					"ToastStack/%s" % tc.name,
					"full_toast_overlaps_footer",
					"toast_end_y=%.1f footer_top_y=%.1f rect=%s vp=%s"
					% [tr.end.y, footer_top_y, str(tr), str(vp_size)]
				)


func _audit_hud_zone_overlaps(ms: Control, ctx: String) -> void:
	var zones: Array = [
		["Z1", ms._z1],
		["Z3", ms._z3],
		["Z4", ms._z4],
		["Z5", ms._z5],
		["Z2_Outliner", ms._outliner_plate],
	]
	for i in zones.size():
		var za: Control = zones[i][1] as Control
		if za == null or not is_instance_valid(za) or not za.is_visible_in_tree():
			continue
		var ra: Rect2 = za.get_global_rect()
		for j in range(i + 1, zones.size()):
			var zb: Control = zones[j][1] as Control
			if zb == null or not is_instance_valid(zb) or not zb.is_visible_in_tree():
				continue
			var rb: Rect2 = zb.get_global_rect()
			var inter: Rect2 = ra.intersection(rb)
			if inter.size.x > 2.0 and inter.size.y > 2.0:
				_add_layout_finding(ctx, "%s vs %s" % [zones[i][0], zones[j][0]], "hud_zone_overlap",
					"intersection=%s a=%s b=%s" % [str(inter), str(ra), str(rb)])


func _resize_and_settle(ms: Control, res: Vector2i) -> Vector2:
	if root.size != res:
		root.size = res
		await _frames(4)
	else:
		await _frames(1)
	if ms._win != null and ms._win.visible:
		ms._win.sync_width()
		await _frames(2)
	if ms._full != null and ms._full.visible:
		ms._full._apply_full_bleed()
		await _frames(2)
	if ms._menu != null and ms._menu.visible:
		ms._menu.fit_height(float(res.y))
		await _frames(2)
	if ms._centre != null and ms._centre.visible:
		ms._centre.fit_height(float(res.y))
		await _frames(2)
	if ms._comparison != null and ms._comparison.visible:
		ms._comparison.fit_height(float(res.y))
		await _frames(2)
	return ms.get_viewport_rect().size


func _dismiss_startup_modals(ms: Control) -> void:
	if ms._perk_picker != null and ms._perk_picker.visible:
		ms._perk_picker.close_picker()
	if ms._way_glimpse_modal != null and ms._way_glimpse_modal.visible:
		ms._way_glimpse_modal.close_modal()
	if ms._centre != null and ms._centre.visible:
		ms._centre.hide_window()
		ms._on_centre_closed()
	ms._dim.visible = false
	if ms._tips != null:
		ms._tips.close_all()
	await _frames(2)


func _find_rich_province(session: GameSession) -> int:
	var best_pid: int = 1
	var best_score: int = -1
	var count: int = 0
	for r_v in GameQuery.provinces(session):
		if not (r_v is Dictionary):
			continue
		var r: Dictionary = r_v as Dictionary
		var pid: int = int(r.get("id", 0))
		if pid <= 0:
			continue
		count += 1
		if count > 40:
			break
		var full_p: Dictionary = GameQuery.province(session, pid)
		var st: Dictionary = Dictionary(full_p.get("stats", {}))
		var score: int = (100 if str(r.get("kind", "")) == "settlement" else 0) + Dictionary(st.get("production", {})).size() * 20
		if score > best_score:
			best_score = score
			best_pid = pid
	return best_pid


func _find_local_npc(session: GameSession) -> String:
	var here_id: String = str(GameQuery.player(session).get("location_id", ""))
	for rec in GameQuery.people_at(session, here_id):
		if rec is Dictionary and str(rec.get("id", "")) != "":
			return str(rec.get("id", ""))
	var rels: Dictionary = GameQuery.relationships(session)
	for row in Array(rels.get("ties", [])) + Array(rels.get("met", [])):
		if row is Dictionary:
			var nid: String = str(row.get("partner_id", row.get("id", "")))
			if nid != "":
				return nid
	for p in GameQuery.known_places(session):
		for rec in GameQuery.people_at(session, str(p.get("id", ""))):
			if rec is Dictionary and str(rec.get("id", "")) != "":
				return str(rec.get("id", ""))
	return ""


func _enrich_mid_life_state(ms: Control) -> void:
	var s: GameSession = ms.session
	var gd: GameData = ms.gd
	# 1. Move to a Great Sect seat or city if available, join a Great Sect, advance realm & resources
	var target_sect_id: String = ""
	var target_seat_id: String = ""
	for sec in s.db.all("sects"):
		if sec is Dictionary and str(sec.get("kind", "")) == "great" and str(sec.get("seat_id", "")) != "":
			target_sect_id = str(sec.get("id", ""))
			target_seat_id = str(sec.get("seat_id", ""))
			break
	if target_seat_id != "":
		s.player.location_id = target_seat_id
		s.db.discover_place(target_seat_id)
	s.player.realm_index = 1
	s.player.stage = 1
	s.player.level = Ladder.stage_first_level(gd, 1, 1)
	s.player.level_peak = s.player.level
	s.player.linh_thach = 25000
	s.player.tree_points = 35
	s.player.linh_can.elements["hoa"] = 55.0
	s.player.linh_can.elements["kim"] = 35.0
	s.sync_player()

	if target_sect_id != "":
		s.join_sect(target_sect_id)

	# 2. Unlock Đạo Đồ nodes & Side Trees & Ways so DaoDoScreen is richly populated
	var t: DaoDoTree = ms._dao_do_screen.tree
	if t != null:
		var start_id: int = t.npc_start(s.player.linh_can, gd)
		if start_id >= 0 and not s.player.tree_nodes.has(start_id):
			s.player.tree_nodes.append(start_id)
	s.player.ways_unlocked = ["kiem", "hoa"]
	var kiem_path: PackedInt32Array = DaoWay.shortest_path(gd, "kiem", 0, 12)
	var open_arr: Array = []
	for nid in kiem_path:
		open_arr.append(int(nid))
	if open_arr.is_empty():
		open_arr = [0]
	s.player.way_nodes_open = {"kiem": open_arr, "hoa": [0]}

	# 3. Buy diverse real items from the local market (gear, pills, herbs, ore, manuals, diagrams, etc.)
	var mv_here: Dictionary = GameQuery.market_view(s, s.player.location_id)
	var bought_n: int = 0
	for row_v in Array(mv_here.get("buy", [])):
		if bought_n >= 8:
			break
		if row_v is Dictionary:
			var iid: String = str((row_v as Dictionary).get("id", ""))
			if iid != "":
				var br: Dictionary = s.buy_bulk(iid, 1)
				if bool(br.get("ok", false)):
					bought_n += 1
	s.sync_player()

	# 4. Claim/rent abode if none
	if str(s.player.home_id) == "":
		s.claim_abode()
	if str(s.player.home_id) == "":
		s.take_residence(0)

	# 5. Advance 3 seasons via TurnController so news, economy, quests, and history populate
	for _i in 3:
		ms.turn.choose_cultivate()
		var res: Dictionary = ms.turn.end_turn()
		ms.turn.after_turn(res, str(GameQuery.player(s).get("location_id", "")))
		if s.has_pending_event():
			var ev: Dictionary = GameQuery.pending_event(s)
			var choices: Array = Array(ev.get("choices", []))
			var pick: int = 0
			for ci in choices.size():
				if bool(Advisor.choice_odds(s, ci).get("ok", false)):
					pick = ci
					break
			s.run(s.choose.bind(pick))
		if s.has_pending_mercy():
			s.run(s.mercy.bind(0))

	# 6. Companion beast / insect colony if available
	if target_sect_id != "":
		var egg_r: Dictionary = s.buy_sect_starter_companion(target_sect_id, "beast_egg")
		if bool(egg_r.get("ok", false)) and str(egg_r.get("item_id", "")) != "":
			s.hatch_beast(str(egg_r.get("item_id", "")))
		var brood_r: Dictionary = s.buy_sect_starter_companion(target_sect_id, "insect_brood")
		if bool(brood_r.get("ok", false)) and str(brood_r.get("item_id", "")) != "":
			s.hatch_insect(str(brood_r.get("item_id", "")))

	ms._refresh()
	await _frames(3)


func _crawl_hud_and_overlays(ms: Control, phase_tag: String, res: Vector2i) -> void:
	var vp: Vector2 = await _resize_and_settle(ms, res)
	var tag := "%s/%dx%d" % [phase_tag, res.x, res.y]
	await _dismiss_startup_modals(ms)
	ms._set_zones_shown(true)
	ms._refresh()
	await _frames(3)
	_audit_tree(ms, ms._z1, tag + "/HUD/Z1", vp)
	_audit_tree(ms, ms._z2_box, tag + "/HUD/Z2", vp)
	_audit_tree(ms, ms._outliner_plate, tag + "/HUD/Outliner", vp)
	_audit_tree(ms, ms._z3, tag + "/HUD/Z3", vp)
	_audit_tree(ms, ms._z4, tag + "/HUD/Z4", vp)
	_audit_tree(ms, ms._z5, tag + "/HUD/Z5", vp)
	_audit_hud_zone_overlaps(ms, tag + "/HUD/Overlaps")

	# Map modes: default, development, goods + all 3 Strategic Map Lenses (Opus P3-6)
	for mode_k in [
		"",
		"development",
		"goods",
		MapView.MODE_DIPLO_WAR,
		MapView.MODE_MARKET_AUCTIONS,
		MapView.MODE_QI_DANGER,
	]:
		ms._set_province_mode(mode_k)
		await _frames(2)
		_audit_tree(ms, ms._mode_legend, tag + "/MapMode:" + (mode_k if mode_k != "" else "default"), vp)
	ms._set_province_mode("")

	# PlacesPanel + filters (already opens on "all"; avoid rebuilding "all" twice per pass)
	ms._toggle_places(ms._places_button)
	await _frames(2)
	_audit_tree(ms, ms._places, tag + "/PlacesPanel:all", vp)
	for fk in ["seats", "towns", "markets", "natural"]:
		ms._places.set_filter(fk)
		await _frames(2)
		_audit_tree(ms, ms._places, tag + "/PlacesPanel:" + fk, vp)
	ms._places.close_panel()

	# TextPanel (place details & people here)
	var here_id: String = ms._here_id()
	ms._open_place_details(here_id)
	await _frames(2)
	_audit_tree(ms, ms._panel, tag + "/TextPanel:place", vp)
	ms._panel.close_panel()
	ms._open_people_here(here_id)
	await _frames(2)
	_audit_tree(ms, ms._panel, tag + "/TextPanel:people", vp)
	ms._panel.close_panel()

	# FocusComparison
	ms._open_comparison(TurnController.FOCUS_CULTIVATE, "")
	ms._comparison.fit_height(float(res.y))
	await _frames(2)
	_audit_tree(ms, ms._comparison, tag + "/FocusComparison", vp)
	ms._comparison.cancel()
	ms._on_comparison_closed()

	# CentreWindow (summary & synthetic event card)
	ms._centre.show_summary("Season Summary", ["Cultivated steadily.", "Gained 120 tu vi."])
	ms._centre.fit_height(float(res.y))
	await _frames(2)
	_audit_tree(ms, ms._centre, tag + "/CentreWindow:Summary", vp)
	ms._centre.show_event({
		"title": "Ancient Stele",
		"text": "An inscription hums with spiritual pressure.",
		"choices": [{"label": "Inspect carefully"}, {"label": "Leave it alone"}],
	}, [
		{"ok": true, "chance": 0.78, "text": "High chance", "reason": ""},
		{"ok": false, "chance": -1.0, "text": "", "reason": "Requires higher realm"},
	])
	ms._centre.fit_height(float(res.y))
	await _frames(2)
	_audit_tree(ms, ms._centre, tag + "/CentreWindow:Event", vp)
	ms._centre.hide_window()
	ms._on_centre_closed()

	# GameMenu all pages
	for page in ["menu", "new_game", "save", "load", "settings", "credits"]:
		ms._open_menu(page, ms._menu_button, false)
		ms._menu.fit_height(float(res.y))
		await _frames(2)
		_audit_tree(ms, ms._menu, tag + "/GameMenu:" + page, vp)
		ms._menu.close_menu()

	# PerkPickerOverlay
	var perk_view: Dictionary = PerkPickerOverlay.build_offer_view(ms.gd, ["dao_cot", "dan_tam", "tho_nguyen"], "birth", "thien_dinh", false, {"name": "Vô Danh", "realm_label": "Luyện Khí", "origin": "tan_tu", "held_perks": []})
	if not Array(perk_view.get("perks", [])).is_empty():
		ms._perk_picker.open_picker(perk_view, ms._end_turn)
		await _frames(2)
		_audit_tree(ms, ms._perk_picker, tag + "/PerkPickerOverlay", vp)
		ms._perk_picker.close_picker()
	await _frames(2)


func _crawl_all_window_host_windows(ms: Control, phase_tag: String, res: Vector2i, npc_id: String, prov_id: int) -> void:
	var vp: Vector2 = await _resize_and_settle(ms, res)
	var tag := "%s/%dx%d" % [phase_tag, res.x, res.y]
	var wh: WindowHost = ms._win

	# 1. CharacterWindow (Player) - all 4 player tabs
	ms._open_window("character", "", "", ms._sheet_button)
	await _frames(2)
	var cw: CharacterWindow = wh.window("character") as CharacterWindow
	for tab in ["overview", "combat", "equipment", "fate"]:
		cw.open_tab(tab)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:character:player:" + tab, vp)

	# 2. CharacterWindow (NPC Subject) - all 5 tabs incl. interact
	if npc_id != "":
		ms._open_window("character", npc_id, "interact", ms._end_turn)
		await _frames(2)
		for tab in ["interact", "overview", "combat", "equipment", "fate"]:
			cw.open_tab(tab)
			await _frames(2)
			_audit_tree(ms, wh, tag + "/Window:character:npc:" + tab, vp)
	else:
		_add_runtime_finding(tag + "/Window:character:npc", "No NPC id found to test NPC subject mode")

	# 3. ProvinceWindow - all 5 sections
	ms._open_window("provinces", str(prov_id), "overview", ms._end_turn)
	await _frames(2)
	var pw: ProvinceWindow = wh.window("provinces") as ProvinceWindow
	for sec in ["overview", "places", "economy", "works", "modifiers"]:
		pw.jump_to(sec)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:provinces:" + sec, vp)

	# 4. InventoryWindow (plus select first item row so Selected panel populates)
	ms._open_window("inventory", "", "", ms._stones)
	await _frames(2)
	var iw: InventoryWindow = wh.window("inventory") as InventoryWindow
	if iw != null and not iw._rows.is_empty():
		var first_iid: String = str(iw._rows.keys()[0])
		var row_btn: Button = iw.row_of(first_iid)
		if row_btn != null:
			row_btn.pressed.emit()
			await _frames(2)
	_audit_tree(ms, wh, tag + "/Window:inventory", vp)

	# 5. SectWindow (player sect + outsider Great Sect)
	ms._open_window("sect", "", "", ms._end_turn)
	await _frames(2)
	_audit_tree(ms, wh, tag + "/Window:sect:player", vp)
	var sv_loose: Dictionary = GameQuery.sect(ms.session, "")
	var greats: Array = Array(sv_loose.get("great", []))
	if greats.is_empty():
		for sec in ms.session.db.all("sects"):
			if sec is Dictionary and str(sec.get("kind", "")) == "great":
				greats.append({"id": str(sec.get("id", ""))})
				break
	if not greats.is_empty():
		ms._open_window("sect", str(greats[0].get("id", "")), "", ms._end_turn)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:sect:detail", vp)

	# 6. RelationshipsWindow
	ms._open_window("relationships", "", "", ms._end_turn)
	await _frames(2)
	_audit_tree(ms, wh, tag + "/Window:relationships", vp)

	# 7. RankingsWindow (live off + populated sample view with podium & table)
	for rk_subj in ["", "0", "1", "top"]:
		ms._open_window("rankings", rk_subj, "", ms._box_power)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:rankings:" + (rk_subj if rk_subj != "" else "player_realm"), vp)
	var rk_win: RankingsWindow = wh.window("rankings") as RankingsWindow
	if rk_win != null:
		rk_win.realm_names = ms.gd.realms().map(func(r): return str(r.get("name", "")))
		var target_ri: int = 1 if ms.gd.realms().size() > 1 else 0
		var target_title: String = str(ms.gd.realm(target_ri).get("name", ""))
		var living_npcs: Array[Dictionary] = []
		for raw_p in ms.session.db.living_raw():
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
				continue
			if str(p.get("id", "")) == ms.session.player.id:
				continue
			living_npcs.append(p)
		living_npcs.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				var a_pref: int = 0 if int(a.get("realm_index", 0)) == target_ri else 1
				var b_pref: int = 0 if int(b.get("realm_index", 0)) == target_ri else 1
				if a_pref != b_pref:
					return a_pref < b_pref
				return str(a.get("id", "")) < str(b.get("id", ""))
		)
		var sample_specs: Array = [
			{"power": 182.0, "rating": 182.0, "base": 180.0, "offset": 2.0, "state": "rated", "move": 4, "has_prev": true, "n": 6},
			{"power": 164.0, "rating": 164.0, "base": 164.0, "offset": 0.0, "state": "provisional", "move": 0, "has_prev": true, "n": 2},
			{"power": 158.0, "rating": 158.0, "base": 156.0, "offset": 2.0, "state": "rated", "move": -1, "has_prev": true, "n": 5},
		]
		var rk_rows: Array = []
		for idx in mini(3, living_npcs.size()):
			var npc: Dictionary = living_npcs[idx]
			var n_ri: int = int(npc.get("realm_index", 0))
			var n_st: int = int(npc.get("stage", 0))
			var n_sid: String = str(npc.get("sect_id", ""))
			var n_sect: String = str(ms.session.db.peek_record("sects", n_sid).get("name", "")) if n_sid != "" else ""
			var sp: Dictionary = sample_specs[idx]
			rk_rows.append({
				"rank": idx + 1,
				"id": str(npc.get("id", "")),
				"name": str(npc.get("name", "")),
				"sect": n_sect,
				"stage": ms.gd.realm_label(n_ri, n_st),
				"realm": str(ms.gd.realm(n_ri).get("name", "")),
				"power": float(sp.power),
				"rating": float(sp.rating),
				"base": float(sp.base),
				"offset": float(sp.offset),
				"state": str(sp.state),
				"move": int(sp.move),
				"has_prev": bool(sp.has_prev),
				"n": int(sp.n),
				"you": false,
				"portrait": GameQuery.portrait_of(ms.session, npc),
			})
		var me_d: Dictionary = ms.session.player.to_dict()
		var me_ri: int = int(me_d.get("realm_index", 0))
		var me_st: int = int(me_d.get("stage", 0))
		var me_sid: String = str(me_d.get("sect_id", ""))
		var me_sect: String = str(ms.session.db.peek_record("sects", me_sid).get("name", "")) if me_sid != "" else ""
		var me_rank: int = rk_rows.size() + 1
		rk_rows.append({
			"rank": me_rank,
			"id": str(me_d.get("id", "")),
			"name": str(me_d.get("name", "")),
			"sect": me_sect,
			"stage": ms.gd.realm_label(me_ri, me_st),
			"realm": str(ms.gd.realm(me_ri).get("name", "")),
			"power": 120.0,
			"rating": 120.0,
			"base": 120.0,
			"offset": 0.0,
			"state": "provisional",
			"move": 2,
			"has_prev": true,
			"n": 3,
			"you": true,
			"portrait": GameQuery.portrait_of(ms.session, me_d),
		})
		var rk_sample := {
			"on": true, "which": str(target_ri), "title": target_title, "player_realm": me_ri, "player_rank": me_rank, "total": maxi(120, living_npcs.size() + 1),
			"last_batch": {"panels": 4, "queued": 10, "panel_fights": 24, "pair_fights": 8},
			"rows": rk_rows,
		}
		wh.open_view("rankings", rk_sample, "", ms._box_power)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:rankings:populated", vp)

	# 8. WikiWindow (index + entries)
	for wk in ["", "linh_thach", "trait:quick_minded", "formation:tam_tai"]:
		ms._open_window("wiki", wk, "", ms._end_turn)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:wiki:" + (wk if wk != "" else "index"), vp)

	# 9. CodexWindow (all 11 books)
	ms._open_window("codex", "", "", ms._end_turn)
	await _frames(2)
	var cx: CodexWindow = wh.window("codex") as CodexWindow
	for bk in CodexWindow.FALLBACK_BOOK_ORDER:
		cx.select_book(bk)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:codex:" + bk, vp)

	# 10. QuestsWindow (all 4 tabs)
	ms._open_window("quests", "", "", ms._end_turn)
	await _frames(2)
	var qw: QuestsWindow = wh.window("quests") as QuestsWindow
	for qt in QuestsWindow.TAB_ORDER:
		qw.select_tab(qt)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:quests:" + qt, vp)

	# 11. NewsWindow (all 3 filters)
	ms._open_window("news", "", "", ms._end_turn)
	await _frames(2)
	var nw: NewsWindow = wh.window("news") as NewsWindow
	for nf in NewsWindow.FILTER_ORDER:
		nw.select_filter(nf)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:news:" + nf, vp)

	# 12. BeastsWindow (beasts + insects)
	ms._open_window("beasts", "", "", ms._end_turn)
	await _frames(2)
	var bw: BeastsWindow = wh.window("beasts") as BeastsWindow
	for bt in [BeastsWindow.TAB_BEASTS, BeastsWindow.TAB_INSECTS]:
		bw.set_tab(bt)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:beasts:" + bt, vp)

	# 13. MarketWindow (all 4 tabs)
	var mk_place: String = ms._here_id()
	var mv_test: Dictionary = GameQuery.market_view(ms.session, mk_place)
	if mv_test.is_empty():
		for pl in GameQuery.known_places(ms.session):
			var pid_s: String = str(pl.get("id", ""))
			if not GameQuery.market_view(ms.session, pid_s).is_empty():
				mk_place = pid_s
				break
	ms._open_window("market", mk_place, "", ms._end_turn)
	await _frames(2)
	var mw: MarketWindow = wh.window("market") as MarketWindow
	if mw != null and wh.visible and wh.current_kind() == "market":
		for mt in MarketWindow.TABS:
			mw.set_tab(mt)
			await _frames(2)
			_audit_tree(ms, wh, tag + "/Window:market:" + mt, vp)
	else:
		wh.open_view("market", MarketWindow.sample_view("plain", false), "buy", ms._end_turn)
		await _frames(2)
		for mt in MarketWindow.TABS:
			mw.set_tab(mt)
			await _frames(2)
			_audit_tree(ms, wh, tag + "/Window:market_sample:" + mt, vp)

	# 14. BarterWindow (tier1 + tier2)
	if npc_id != "" and ms._open_window_bool_check("barter", npc_id) if ms.has_method("_open_window_bool_check") else true:
		ms._open_window("barter", npc_id, "", ms._end_turn)
		await _frames(2)
		var barw: BarterWindow = wh.window("barter") as BarterWindow
		if wh.visible and wh.current_kind() == "barter":
			for btab in BarterWindow.TABS:
				barw.set_tab(btab)
				await _frames(2)
				_audit_tree(ms, wh, tag + "/Window:barter:" + btab, vp)
		else:
			wh.open_view("barter", BarterWindow.sample_view("plain", false, 18), "tier1", ms._end_turn)
			await _frames(2)
			for btab in BarterWindow.TABS:
				barw.set_tab(btab)
				await _frames(2)
				_audit_tree(ms, wh, tag + "/Window:barter_sample:" + btab, vp)

	# 15. EconomyWindow (goods + markets)
	ms._open_window("economy", "", "", ms._end_turn)
	await _frames(2)
	var ew: EconomyWindow = wh.window("economy") as EconomyWindow
	for et in EconomyWindow.TABS:
		ew.set_tab(et)
		await _frames(2)
		_audit_tree(ms, wh, tag + "/Window:economy:" + et, vp)

	wh.close_panel()
	await _frames(2)


func _crawl_all_full_screens(ms: Control, phase_tag: String, res: Vector2i) -> void:
	var vp: Vector2 = await _resize_and_settle(ms, res)
	var tag := "%s/%dx%d" % [phase_tag, res.x, res.y]
	var fh: FullScreenHost = ms._full

	# 1. AbodeScreen (and section jumps)
	ms._open_full("abode")
	await _frames(2)
	_audit_tree(ms, fh, tag + "/Full:abode", vp)
	for ab_sec in ["home", "works", "build", "monument"]:
		if ms._abode_screen != null and ms._abode_screen.has_method("jump_to"):
			ms._abode_screen.call("jump_to", ab_sec)
			await _frames(1)
			_audit_tree(ms, fh, tag + "/Full:abode:" + ab_sec, vp)

	# 2. DaoDoScreen (all 3 D1 tabs + hover card)
	ms._open_full("dao_do")
	await _frames(2)
	var dds: DaoDoScreen = ms._dao_do_screen
	for dt in [DaoDoScreen.TAB_DAO_DO, DaoDoScreen.TAB_SIDE_TREES, DaoDoScreen.TAB_THE_WAY]:
		dds.switch_tab(dt, true)
		await _frames(2)
		if dt == DaoDoScreen.TAB_DAO_DO:
			var dv: Dictionary = GameQuery.dao_do(ms.session)
			var frontier: Array = Array(dv.get("frontier", []))
			if not frontier.is_empty():
				dds.call("_show_card", int(frontier[0]), Vector2(240, 200))
				await _frames(1)
		_audit_tree(ms, fh, tag + "/Full:dao_do:" + dt, vp)

	# 3. RefiningWindow (tabs 0..3)
	ms._open_full("refining")
	await _frames(2)
	for rt in [0, 1, 2, 3]:
		ms._refining_screen.select_tab(rt)
		await _frames(2)
		_audit_tree(ms, fh, tag + "/Full:refining:tab" + str(rt), vp)

	# 4. TalismanScreen (tabs 0..2 + active hint/toast footer-clearance probe over full-screen workshop)
	ms._open_full("talismans")
	await _frames(2)
	for tt in [0, 1, 2]:
		ms._talisman_screen.select_tab(tt)
		await _frames(2)
		_audit_tree(ms, fh, tag + "/Full:talismans:tab" + str(tt), vp)
		if tt == 0 and ms._toast_stack != null and ms._hint_banner != null:
			var injected_hint: bool = ms._hint_banner.current_hint_id() == ""
			if injected_hint:
				ms._hint_banner.show_hint({"id": "hint_talisman_crawl_probe", "body_text": "Workshop footer clearance check."})
			ms._toast_stack.push_toast({"text": "Workshop toast clearance check."})
			ms._layout_bottom_toolbar()
			await _frames(2)
			_audit_full_overlay_clearance(ms, tag + "/Full:talismans:overlay_clearance", vp)
			ms._toast_stack.clear_all()
			if injected_hint:
				ms._hint_banner.clear_hint()
			ms._layout_bottom_toolbar()
			await _frames(2)

	# 5. AuctionHouse (live if any, else sample_view fixture)
	var opened_live_auc: bool = false
	var mv: Dictionary = GameQuery.market_view(ms.session, ms._here_id())
	var aucs: Array = Array(mv.get("auctions", []))
	if not aucs.is_empty() and aucs[0] is Dictionary:
		var aid: String = str((aucs[0] as Dictionary).get("id", ""))
		if aid != "":
			ms._open_full("auction", aid)
			await _frames(2)
			if fh.visible and fh.current() == ms._auction_screen:
				opened_live_auc = true
				_audit_tree(ms, fh, tag + "/Full:auction:live", vp)
	if not opened_live_auc:
		ms._open_full_fixture("auction", AuctionHouse.sample_view("live", "plain"))
		await _frames(2)
		_audit_tree(ms, fh, tag + "/Full:auction:sample_live", vp)

	# 6. TribulationScreen (confirm live + result view)
	ms._open_full("tribulation", "confirm")
	await _frames(2)
	_audit_tree(ms, fh, tag + "/Full:tribulation:confirm", vp)
	var tk_res: Dictionary = GameQuery.tribulation_result(ms.session)
	if tk_res.is_empty():
		tk_res = {
			"mode": "result",
			"survived": true,
			"wave_count": 1,
			"waves": [{
				"wave": 1, "boss_id": "boss_1", "boss_name": "Thunder Fiend",
				"start_hp_pct": 1.0, "start_qi_pct": 1.0, "end_hp_pct": 0.65, "end_qi_pct": 0.55,
				"ending": "knockout", "duration_ms": 18000, "deciding_layer": 1,
				"fight": {},
			}],
			"rewards": [],
		}
	else:
		tk_res["mode"] = "result"
	ms._open_full_fixture("tribulation", tk_res)
	await _frames(2)
	_audit_tree(ms, fh, tag + "/Full:tribulation:result", vp)

	# 6b. TribulationScreen in MODE_ASCENSION (unarmed + armed Peaceful Retirement + Ascension survival outcome)
	var asc_fx := {
		"mode": TribulationScreen.MODE_ASCENSION,
		"ascension_preview": {
			"ok": true,
			"eligible": true,
			"required_level": 110,
			"current_level": 110,
			"step_id": TribulationRules.ASCENSION_STEP_ID,
			"step_name": "Cửu Thiên Phi Thăng Kiếp",
			"wave_count": 4,
			"rest_pulses": 3,
			"base_rest_pulses": 2,
			"bonus_rest_pulses": 1,
			"tribulation_enabled": true,
			"sanctuary_quote": {"eligible": true, "mult": 1.35, "fee_lt": 5000.0, "affordable": true},
			"sanctuary_fee_lt": 5000.0,
			"sanctuary_affordable": true,
			"loadout_warnings": {
				"has_suppressed_heals": true,
				"no_heal_active": true,
				"rest_pulses": 3,
				"suppressed_heal_sources": [
					{"category": "health_regen", "label": "Trường Sinh Tâm Pháp"},
					{"category": "life_leech", "label": "Huyết Sát Kiếm"},
				],
				"hp_carry_note": {"in_wave_heal_suppressed": true},
				"qi_recovery_note": {"rest_pulses": 3, "base_rest_pulses": 2, "bonus_rest_pulses": 1},
			},
			"omen_checklist": {
				"wave_count": 4,
				"dao_tam_readiness": {
					"band": "steady",
					"dao_tam": 78.0,
					"tam_ma": 10.0,
					"dao_tam_target": 70.0,
					"dao_tam_danger": 45.0,
					"tam_ma_warn": 25.0,
				},
				"wave_domains": [
					{"wave": 1, "domain": "body"},
					{"wave": 2, "domain": "qi"},
					{"wave": 3, "domain": "soul"},
					{"wave": 4, "domain": "realm_barrier"},
				],
				"checks": [
					{"id": "no_heal_loadout", "status": "warn"},
					{"id": "hp_carry_and_qi_rest", "status": "info"},
					{"id": "dao_tam_vs_tam_ma", "status": "ok"},
					{"id": "wave_domains", "status": "info"},
				],
			},
		},
	}
	ms._open_full_fixture("tribulation", asc_fx)
	await _frames(2)
	_audit_tree(ms, fh, tag + "/Full:tribulation:ascension_unarmed", vp)
	var ts_screen: TribulationScreen = fh.current() as TribulationScreen
	if ts_screen != null:
		var ret_btn: Button = ts_screen.find_child("RetirePeacefullyBtn", true, false) as Button
		if ret_btn != null and not ret_btn.disabled:
			ret_btn.pressed.emit()
			await _frames(2)
			var armed_ctx: String = tag + "/Full:tribulation:ascension_armed_retire"
			_audit_tree(ms, fh, armed_ctx, vp)
			var prompt_n: Control = ts_screen.find_child("RetireConfirmPrompt", true, false) as Control
			var cancel_n: Control = ts_screen.find_child("CancelRetirePeacefullyBtn", true, false) as Control
			if prompt_n == null or cancel_n == null:
				_add_runtime_finding(armed_ctx, "Armed Peaceful Retirement missing RetireConfirmPrompt or CancelRetirePeacefullyBtn")
			var commit_n: int = 0
			for b_node in ts_screen.find_children("*", "Button", true, false):
				var b_ctl := b_node as Button
				if b_ctl.visible and b_ctl.theme_type_variation == &"CommitButton":
					commit_n += 1
			if commit_n > 1:
				_add_layout_finding(armed_ctx, "TribulationScreen", "r3_multiple_commit_buttons", "count=%d" % commit_n)
			_audit_bar_sibling_overlaps(ts_screen.bar, armed_ctx)
			var ret_row: Control = ts_screen.find_child("RetireConfirmRow", true, false) as Control
			if ret_row != null:
				_audit_bar_sibling_overlaps(ret_row, armed_ctx + "/RetireConfirmRow")
			ts_screen.cancel_inline()
			await _frames(1)
	var asc_res_fx := {
		"mode": TribulationScreen.MODE_RESULT,
		"step_id": TribulationRules.ASCENSION_STEP_ID,
		"is_ascension": true,
		"survived": true,
		"wave_count": 4,
		"waves_cleared": 4,
		"waves": [],
		"ascension_heirlooms_escrowed": ["asc_heirloom_1"],
	}
	ms._open_full_fixture("tribulation", asc_res_fx)
	await _frames(2)
	_audit_tree(ms, fh, tag + "/Full:tribulation:ascension_result", vp)

	# 7. SuccessionScreen (GameQuery.succession_view)
	var sv: Dictionary = GameQuery.succession_view(ms.session)
	if sv.is_empty():
		sv = {"karma": 5, "karma_earned": 3, "birth_mode": "thien_dinh", "heirs": [], "origins": []}
	ms._open_full_fixture("succession", sv)
	await _frames(2)
	_audit_tree(ms, fh, tag + "/Full:succession", vp)

	ms._close_full()
	await _frames(2)


func _crawl_fight_screen(ms: Control, phase_tag: String, npc_id: String, res: Vector2i) -> void:
	var vp: Vector2 = await _resize_and_settle(ms, res)
	var tag := "%s/%dx%d" % [phase_tag, res.x, res.y]
	if npc_id == "":
		_add_runtime_finding(tag, "No NPC id available for practice fight")
		return
	ms._open_practice_fight(npc_id)
	await _frames(3)
	if not ms._fight.visible:
		_add_runtime_finding(tag, "FightScreen did not open for npc_id=%s" % npc_id)
		return
	_audit_tree(ms, ms._fight, tag + "/FightScreen:start", vp)
	# Step playback forward if scrubber exists
	if ms._fight._scrub != null and ms._fight._scrub.max_value > 100.0:
		ms._fight._t = ms._fight._scrub.max_value * 0.5
		ms._fight._render()
		await _frames(2)
		_audit_tree(ms, ms._fight, tag + "/FightScreen:mid", vp)
	ms._fight.close_screen()
	await _frames(2)
	# Also check Fight Preparation overlay
	var fp_ctx: Dictionary = {
		"situation": "foreseen",
		"enemy_name": "Test Adversary",
		"enemy_realm": "Trúc Cơ",
		"fight_prep": GameQuery.talisman_pouch(ms.session),
	}
	ms._fight.open_fight_prep(fp_ctx)
	await _frames(2)
	_audit_tree(ms, ms._fight, tag + "/FightScreen:prep", vp)
	ms._fight.close_fight_prep()
	ms._fight.close_screen()
	await _frames(2)


func _exercise_window_host_history(ms: Control, npc_id: String, prov_id: int) -> void:
	var wh: WindowHost = ms._win
	wh.close_panel()
	await _frames(1)

	ms._open_window("character", "", "", ms._sheet_button)
	ms._open_window("inventory", "", "", ms._stones)
	ms._open_window("provinces", str(prov_id), "overview", ms._end_turn)
	ms._open_window("wiki", "linh_thach", "", ms._end_turn)
	if npc_id != "":
		ms._open_window("character", npc_id, "interact", ms._end_turn)

	var h_before: Dictionary = wh.history()
	var count_before: int = Array(h_before.get("entries", [])).size()
	if count_before < 4:
		_add_runtime_finding("WindowHostHistory", "Expected >=4 history entries, got %d" % count_before)

	wh.back()
	await _frames(1)
	if wh.current_kind() != "wiki":
		_add_runtime_finding("WindowHostHistory", "Back did not land on wiki, got %s" % wh.current_kind())

	wh.forward()
	await _frames(1)
	var expected_last: String = "character" if npc_id != "" else "wiki"
	if wh.current_kind() != expected_last:
		_add_runtime_finding("WindowHostHistory", "Forward did not land on %s, got %s" % [expected_last, wh.current_kind()])

	# Gone-record test: open a temporary NPC/subject entry, then simulate the subject becoming unreadable on back/forward
	var orig_reader: Callable = wh.reader
	wh.reader = func(k: String, sub: String) -> Dictionary:
		if k == "character" and sub == "__crawl_gone_npc__":
			return {"id": "__crawl_gone_npc__", "name": "Ephemeral NPC", "is_player": false, "alive": true, "realm_label": "Qi", "person": {"met": true, "verbs": {}}}
		return orig_reader.call(k, sub)
	wh.open("character", "__crawl_gone_npc__", "")
	wh.open("economy", "", "")
	# Now make __crawl_gone_npc__ return {} (gone)
	wh.reader = func(k: String, sub: String) -> Dictionary:
		if k == "character" and sub == "__crawl_gone_npc__":
			return {}
		return orig_reader.call(k, sub)
	wh.back()
	await _frames(2)
	var vp: Vector2 = ms.get_viewport_rect().size
	_audit_tree(ms, wh, "WindowHost:gone_record", vp)
	wh.reader = orig_reader
	wh.close_panel()
	await _frames(2)


func _test_save_and_load(ms: Control) -> void:
	var slot_name := "crawl_ui_tmp_slot_%d_%s" % [OS.get_process_id(), _suite]
	var saves_dir: String = ms._saves_dir()
	ms._on_save_requested("Crawl Tmp", slot_name)
	var waited: int = 0
	while ms._job.is_running() and waited < 1200:
		await _frames(1)
		waited += 1
	await _frames(3)

	ms._on_load_requested(slot_name)
	waited = 0
	while ms._job.is_running() and waited < 1200:
		await _frames(1)
		waited += 1
	await _frames(6)
	await _dismiss_startup_modals(ms)

	# Cleanup temp test save files
	var store := SaveStore.new(saves_dir)
	store.delete(slot_name)
	var meta_store := SaveStore.new(saves_dir.path_join("meta"))
	meta_store.delete(slot_name)


func _save_clean_snapshot_slot(ms: Control, slot_name: String) -> bool:
	if ms == null or ms.session == null or slot_name == "":
		return false
	var store := SaveStore.new(ms._saves_dir())
	var err: int = ms.session.save_to_store(store, slot_name)
	return err == OK


func _load_snapshot_slot(ms: Control, slot_name: String) -> bool:
	if ms == null or slot_name == "":
		return false
	ms._on_load_requested(slot_name)
	var waited: int = 0
	while ms._job.is_running() and waited < 1200:
		await _frames(1)
		waited += 1
	await _frames(4)
	return ms.session != null


func _delete_snapshot_slot(ms: Control, slot_name: String) -> void:
	if ms == null or slot_name == "":
		return
	var saves_dir: String = ms._saves_dir()
	var store := SaveStore.new(saves_dir)
	store.delete(slot_name)
	var meta_store := SaveStore.new(saves_dir.path_join("meta"))
	meta_store.delete(slot_name)


func _run() -> void:
	if not VALID_SUITES.has(_suite):
		printerr("CRAWL_FAIL: unknown --suite '%s' (valid: %s)" % [_suite, ", ".join(VALID_SUITES)])
		_finish(1)
		return
	_phase("startup suite=" + _suite)
	var orphans_start: int = _record_orphan("startup_before_map")

	var gd: GameData = _build_headless_gd()
	var packed: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if packed == null:
		printerr("CRAWL_FAIL: could not load %s" % MAP_SCENE_PATH)
		_finish(1)
		return

	var run_id: String = "%d_%s" % [OS.get_process_id(), _suite]
	var tmp_journal_rel := "user://qa_crawl_ui_journal_tmp_%s.json" % run_id
	var tmp_journal_abs: String = ProjectSettings.globalize_path(tmp_journal_rel)
	if FileAccess.file_exists(tmp_journal_abs):
		DirAccess.remove_absolute(tmp_journal_abs)

	var observer_boot_seed: int = -1
	if _suite in ["observer_god", "observer", "god_mode", "npc_agency", "npc_agency_obs"]:
		observer_boot_seed = SEED_VALUE
	elif _suite in ["emergent_arcs", "emergent_arcs_obs"]:
		observer_boot_seed = 11
	var boot_seed: int = 11 if _suite == "emergent_arcs_mortal" else SEED_VALUE

	_phase("worldgen")
	var ms: Control = packed.instantiate() as Control
	ms.gd = gd
	ms._args = PackedStringArray([
		"--windowed-run",
		"--ratings-off",
		"--seed=%d" % boot_seed,
		"--locale=en",
		"--observer-journal-file=" + tmp_journal_rel,
	])
	root.size = RES_1080
	if observer_boot_seed >= 0:
		# Inject a real Observer Mode session before add_child so MapScreen._ready() skips wasted mortal worldgen.
		gd.freeze()
		var obs_llm := LlmService.new(gd)
		obs_llm.enabled = false
		var obs_session := GameSession.new(gd, obs_llm, null)
		var obs_res: Dictionary = obs_session.new_game(observer_boot_seed, {}, null, "observer")
		if not bool(obs_res.get("ok", false)) or not obs_session.is_observer_mode():
			printerr("CRAWL_FAIL: observer session bootstrap failed (seed=%d): %s" % [observer_boot_seed, str(obs_res)])
			_finish(1)
			return
		ms.session = obs_session
		ms._llm = obs_llm
		root.add_child(ms)
		await _frames(2)
		var char_swap: CharacterWindow = ms._win.window("character") as CharacterWindow
		if char_swap != null:
			char_swap.bind_session_context(ms.session)
		var g_now := ContinentGrid.from_continent(gd)
		if g_now.errors.is_empty():
			ms._continent_grid = g_now
			ms._update_map_safe_margins()
			ms._map.setup(g_now, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
		ms._z1.visible = true
		ms._sync_succession_chrome(false)
		ms._set_zones_shown(true)
		ms._rebuild_places()
		ms._refresh()
		ms._map.zoom_fit()
		ms._sync_observer_chrome()
		ms._layout_observer_hud()
		await _frames(3)
	else:
		root.add_child(ms)
		var waited: int = 0
		while (ms.session == null or ms._loading.visible or ms._job.is_running()) and waited < 3600:
			await _frames(1)
			waited += 1
		if ms.session == null:
			printerr("CRAWL_FAIL: MapScreen worldgen timed out")
			_finish(1)
			return
		await _frames(4)

	var mortal_snap_slot: String = ""
	var obs_snap_slot: String = ""
	if _suite == "all":
		mortal_snap_slot = "crawl_ui_snap_mortal7331_" + run_id
		if not _save_clean_snapshot_slot(ms, mortal_snap_slot):
			mortal_snap_slot = ""
		obs_snap_slot = "crawl_ui_snap_obs7331_" + run_id

	var prov_id: int = _find_rich_province(ms.session)
	var npc_id: String = _find_local_npc(ms.session)

	if _suite == "all" or _suite == "early_mid_en":
		# Phase 1: Early Life (en) at 1920x1080 & 1280x720 (grouped by resolution to avoid redundant resize bounces)
		_phase("early_en hud 1920x1080")
		await _crawl_hud_and_overlays(ms, "early_en", RES_1080)
		_phase("early_en windows 1920x1080")
		await _crawl_all_window_host_windows(ms, "early_en", RES_1080, npc_id, prov_id)
		_phase("early_en full_screens 1920x1080")
		await _crawl_all_full_screens(ms, "early_en", RES_1080)
		_phase("early_en hud 1280x720")
		await _crawl_hud_and_overlays(ms, "early_en", RES_720)

		# Phase 2: Mid-Life (sect, items, dao_do, beasts, abode, 3 seasons) at 1280x720 & 1920x1080
		_phase("mid_life enrich")
		await _enrich_mid_life_state(ms)
		npc_id = _find_local_npc(ms.session)
		prov_id = _find_rich_province(ms.session)

		for res in [RES_720, RES_1080]:
			var rs: String = "%dx%d" % [res.x, res.y]
			_phase("mid_en hud " + rs)
			await _crawl_hud_and_overlays(ms, "mid_en", res)
			_phase("mid_en windows " + rs)
			await _crawl_all_window_host_windows(ms, "mid_en", res, npc_id, prov_id)
			_phase("mid_en full_screens " + rs)
			await _crawl_all_full_screens(ms, "mid_en", res)
			_phase("mid_en fight " + rs)
			await _crawl_fight_screen(ms, "mid_en", npc_id, res)

		# Phase 3: WindowHost back/forward & gone-record handling
		_phase("window_host history")
		await _exercise_window_host_history(ms, npc_id, prov_id)

	if _suite == "mid_vi_postload":
		_phase("mid_life enrich")
		await _enrich_mid_life_state(ms)
		npc_id = _find_local_npc(ms.session)
		prov_id = _find_rich_province(ms.session)

	if _suite == "all" or _suite == "mid_vi_postload":
		# Phase 4: Live Locale Switch en -> vi -> en
		_phase("locale -> vi")
		ms.loc.set_locale("vi")
		await _frames(3)
		_locale_switch_timings.append({"to": "vi", "ms": ms.last_locale_switch_ms()})
		for res in [RES_1080, RES_720]:
			var rs: String = "%dx%d" % [res.x, res.y]
			_phase("mid_vi hud " + rs)
			await _crawl_hud_and_overlays(ms, "mid_vi", res)
			_phase("mid_vi windows " + rs)
			await _crawl_all_window_host_windows(ms, "mid_vi", res, npc_id, prov_id)
			_phase("mid_vi full_screens " + rs)
			await _crawl_all_full_screens(ms, "mid_vi", res)
			_phase("mid_vi fight " + rs)
			await _crawl_fight_screen(ms, "mid_vi", npc_id, res)

		_phase("locale -> en")
		ms.loc.set_locale("en")
		await _frames(3)
		_locale_switch_timings.append({"to": "en", "ms": ms.last_locale_switch_ms()})

		# Phase 5: Save & Reload (post-load state; 720p phases back-to-back before 1080p)
		_phase("save_and_load")
		await _test_save_and_load(ms)
		_record_orphan("after_post_load_idle")
		_phase("post_load_en hud 1280x720")
		await _crawl_hud_and_overlays(ms, "post_load_en", RES_1280_OR_1080(RES_720))
		_phase("post_load_en full_screens 1280x720")
		await _crawl_all_full_screens(ms, "post_load_en", RES_720)
		_phase("post_load_en windows 1920x1080")
		await _crawl_all_window_host_windows(ms, "post_load_en", RES_1080, npc_id, prov_id)

	if _suite == "all" or _suite == "observer_god" or _suite == "observer":
		# Phase 6: Observer Mode Crawl Pass (real "observer" session across all Phase 1 Observer screens at 1080p & 720p)
		_phase("observer_mode_pass")
		await _crawl_observer_mode(ms, _suite != "all", obs_snap_slot)
		_record_orphan("after_observer_mode_idle")

	if _suite == "all" or _suite == "observer_god" or _suite == "god_mode":
		# Phase 7: God Mode & POSSESSED_SANDBOX Crawl Pass (Surface 1.3 Consent, 5-tab Drawer, Journal, News Divine, Contextual Sheets, 720p Arbitration)
		_phase("god_mode_pass")
		await _crawl_god_mode(ms)
		_record_orphan("after_god_mode_idle")

	if _suite == "all" or _suite == "npc_agency" or _suite == "npc_agency_obs" or _suite == "npc_agency_mortal":
		# Phase 8: Story 3.3 NPC Agency UI Crawl Pass (MapTravelersFilterBtn, Cluster Picker, Province Incoming Travelers, Character Ambition & Route Observer + Mortal Veiled)
		_phase("npc_agency_ui_pass")
		var run_n_obs: bool = _suite != "npc_agency_mortal"
		var run_n_mortal: bool = _suite != "npc_agency_obs"
		await _crawl_npc_agency_ui(
			ms,
			run_n_obs,
			run_n_mortal,
			obs_snap_slot if _suite == "all" else "",
			mortal_snap_slot if _suite == "all" else ""
		)
		_record_orphan("after_npc_agency_idle")

	if _suite == "all" or _suite == "emergent_arcs" or _suite == "emergent_arcs_obs" or _suite == "emergent_arcs_mortal":
		# Phase 9: Story 4.3 Emergent Arcs UI Crawl Pass (Live Dramas Tab 5, Watchlist TAB_ARCS, GodMode Trigger Emergent Arc, Arc Leads Overlay, Mortal Fog-of-War)
		_phase("emergent_arcs_ui_pass")
		var run_e_obs: bool = _suite != "emergent_arcs_mortal"
		var run_e_mortal: bool = _suite != "emergent_arcs_obs"
		await _crawl_emergent_arcs(ms, run_e_obs, run_e_mortal)
		_record_orphan("after_emergent_arcs_idle")

	# Phase 10: Living World Grand-Sim v2 (Story S3.2) GodModeDrawer Tab 6 (Rules & Forge) & Z1a Map-Click Target Banner
	_phase("god_mode_v2_rules_forge_pass")
	await _crawl_god_mode_v2_rules_forge(ms)
	_record_orphan("after_god_mode_v2_idle")

	# Phase 11: Living World Grand-Sim v2 (Phase 4) 9 Remaining P4 Screen & Lens States (completing all 11 P3/P4 states)
	_phase("grand_sim_v2_p4_pass")
	await _crawl_grand_sim_v2_p4_surfaces(ms)
	_record_orphan("after_grand_sim_v2_p4_idle")

	# Close everything & check orphans
	_phase("teardown")
	if ms._lenses_popover != null and ms._lenses_popover.visible:
		ms._lenses_popover.close_popover()
	if ms.has_method(&"cancel_map_click_target_mode"):
		ms.call(&"cancel_map_click_target_mode", false)
	if ms.turn != null:
		ms.turn.stop_observer()
	if ms._map != null and ms._map.has_method(&"close_traveler_cluster_picker"):
		ms._map.call(&"close_traveler_cluster_picker")
	if ms.has_method(&"_close_sandbox_consent_modal"):
		ms._close_sandbox_consent_modal(true)
	if ms._journal_win != null and ms._journal_win.visible:
		ms._journal_win.close_dialog()
	if ms.has_method(&"_close_god_drawer"):
		ms._close_god_drawer()
	if ms._observer_watchlist_popover != null and ms._observer_watchlist_popover is Popup:
		(ms._observer_watchlist_popover as Popup).hide()
	if ms._world_legends_win != null and ms._world_legends_win.visible:
		ms._world_legends_win.visible = false
	if ms._season_pause_banner != null and ms._season_pause_banner.has_method(&"hide_banner"):
		ms._season_pause_banner.call(&"hide_banner")
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	ms._fight.close_screen()
	ms._reap_shutdown_jobs(true)
	await _frames(4)
	_record_orphan("before_free_map_screen")

	_cleanup_divine_checkpoints(ms)
	if mortal_snap_slot != "":
		_delete_snapshot_slot(ms, mortal_snap_slot)
	if obs_snap_slot != "":
		_delete_snapshot_slot(ms, obs_snap_slot)
	if FileAccess.file_exists(tmp_journal_abs):
		DirAccess.remove_absolute(tmp_journal_abs)
	ms.queue_free()
	await _frames(8)
	var orphans_end: int = _record_orphan("after_free_map_screen")

	var bare_vi_cnt: int = 0
	var bare_en_cnt: int = 0
	for tf_c in _text_findings:
		var fk_c: String = str(tf_c.get("kind", ""))
		if fk_c == "bare_vi_in_en":
			bare_vi_cnt += 1
		elif fk_c == "bare_en_in_vi":
			bare_en_cnt += 1
	var git_head_s: String = _current_git_head_commit()
	var git_tree_s: String = _current_git_write_tree()
	var git_branch_s: String = _current_git_branch()
	var git_short_s: String = _current_git_short_commit(git_head_s)
	var report := {
		"git_branch": git_branch_s,
		"git_head": git_head_s,
		"git_write_tree": git_tree_s,
		"git_short_commit": git_short_s,
		"suite": _suite,
		"emergent_arcs_live_total": _emergent_arcs_live_total,
		"emergent_arcs_mortal_totals": _emergent_arcs_mortal_totals,
		"emergent_arcs_mortal_after_step_total": _emergent_arcs_mortal_after_step_total,
		"emergent_arcs_mortal_revealed_total": _emergent_arcs_mortal_revealed_total,
		"emergent_arcs_mortal_fog_audit_note": _emergent_arcs_mortal_fog_audit_note,
		"screens_visited_count": _screens_visited.size(),
		"screens_visited": _screens_visited,
		"text_findings_count": _text_findings.size(),
		"text_findings": _text_findings,
		"bare_vi_in_en_count": bare_vi_cnt,
		"bare_en_in_vi_count": bare_en_cnt,
		"annotated_vi_in_en_count": _annotated_vi_findings.size(),
		"vi_token_in_en_total_count": bare_vi_cnt + _annotated_vi_findings.size(),
		"annotated_vi_in_en_findings": _annotated_vi_findings,
		"truncated_label_count": _truncated_labels.size(),
		"truncated_labels": _truncated_labels,
		"layout_findings_count": _layout_findings.size(),
		"layout_findings": _layout_findings,
		"runtime_findings_count": _runtime_findings.size(),
		"runtime_findings": _runtime_findings,
		"locale_switch_timings": _locale_switch_timings,
		"orphan_checkpoints": _orphan_checkpoints,
		"orphan_delta": orphans_end - orphans_start,
	}
	var out_json: String = _arg_val("--report-json", "")
	if out_json == "":
		out_json = _arg_val("--out", "")
	if out_json != "":
		var abs_json: String = out_json
		if out_json.begins_with("res://") or out_json.begins_with("user://"):
			abs_json = ProjectSettings.globalize_path(out_json)
		elif not out_json.is_absolute_path():
			abs_json = ProjectSettings.globalize_path("res://" + out_json)
		DirAccess.make_dir_recursive_absolute(abs_json.get_base_dir())
		var f := FileAccess.open(abs_json, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(report, "\t"))
			f.close()
			print("UI_CRAWL_REPORT_WRITTEN %s" % abs_json)
		else:
			printerr("UI_CRAWL_REPORT_ERROR could not open %s for writing" % abs_json)

	print("UI_CRAWL_SUMMARY screens=%d text_findings=%d (bare_vi_in_en=%d annotated_vi_in_en=%d bare_en_in_vi=%d) truncated_labels=%d layout_findings=%d runtime_findings=%d orphan_delta=%d head=%s tree=%s wall_ms=%d" % [
		_screens_visited.size(), _text_findings.size(), bare_vi_cnt, _annotated_vi_findings.size(), bare_en_cnt, _truncated_labels.size(), _layout_findings.size(), _runtime_findings.size(), orphans_end - orphans_start,
		git_head_s.left(10), git_tree_s.left(10),
		_elapsed_ms()
	])
	for tl in _truncated_labels.slice(0, 20):
		print("  [TRUNC] %s | %s | %s | %s" % [tl.context, tl.node, tl.detail, tl.text])
	for tf in _text_findings.slice(0, 40):
		print("  [TEXT] %s | %s | %s | %s" % [tf.context, tf.kind, tf.node, tf.snippet])
	for lf in _layout_findings.slice(0, 40):
		print("  [LAYOUT] %s | %s | %s | %s" % [lf.context, lf.kind, lf.node, lf.detail])
	for rf in _runtime_findings:
		print("  [RUNTIME] %s | %s" % [rf.context, rf.detail])

	_finish(0)


static func RES_1280_OR_1080(v: Vector2i) -> Vector2i:
	return v


func _audit_bar_sibling_overlaps(container: Control, ctx: String) -> void:
	if container == null or not is_instance_valid(container) or not container.is_visible_in_tree():
		return
	var vis: Array[Control] = []
	for ch in container.get_children():
		if ch is Control:
			var c := ch as Control
			if c.visible and c.is_visible_in_tree() and c.size.x > 0.5 and c.size.y > 0.5 and c.get_class() != "Control":
				vis.append(c)
	for i in vis.size():
		var ra: Rect2 = vis[i].get_global_rect()
		for j in range(i + 1, vis.size()):
			var rb: Rect2 = vis[j].get_global_rect()
			var inter: Rect2 = ra.intersection(rb)
			if inter.size.x > 2.0 and inter.size.y > 2.0:
				_add_layout_finding(
					ctx,
					"%s vs %s" % [vis[i].name, vis[j].name],
					"sibling_overlap",
					"intersection=%s a=%s b=%s" % [str(inter), str(ra), str(rb)]
				)


func _pick_observer_notable_npcs(session: GameSession, limit: int = 12) -> Array[Dictionary]:
	var living: Array[Dictionary] = []
	for raw_p in session.db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		living.append(p)
	living.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ar: int = int(a.get("realm_index", 0))
			var br: int = int(b.get("realm_index", 0))
			if ar != br:
				return ar > br
			var al: int = int(a.get("level", 0))
			var bl: int = int(b.get("level", 0))
			if al != bl:
				return al > bl
			return str(a.get("id", "")) < str(b.get("id", ""))
	)
	var out: Array[Dictionary] = []
	for i in mini(limit, living.size()):
		out.append(living[i])
	return out


func _pick_observer_richest_bio_npc(session: GameSession, candidates: Array[Dictionary]) -> String:
	var best_pid: String = ""
	var best_score: int = -1
	var pool: Array[Dictionary] = candidates.duplicate()
	var extra_checked: int = 0
	for raw_p in session.db.living_raw():
		if extra_checked >= 60:
			break
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		var has_fam: bool = (
			not Array(p.get("parents", [])).is_empty()
			or not Array(p.get("children", [])).is_empty()
			or str(p.get("master_id", "")) != ""
			or not Array(p.get("disciples", [])).is_empty()
		)
		if has_fam:
			pool.append(p)
			extra_checked += 1
	var seen: Dictionary = {}
	for p in pool:
		var pid: String = str(p.get("id", "")).strip_edges()
		if pid == "" or seen.has(pid):
			continue
		seen[pid] = true
		var bio: Dictionary = GameQuery.biography(session, pid, {"page": 1, "page_size": 20})
		var ev_n: int = int(bio.get("total", Array(bio.get("events", [])).size()))
		var ch_n: int = Array(bio.get("chapters", [])).size()
		var lin: Dictionary = Dictionary(bio.get("lineage", {}))
		var lin_n: int = (
			Array(lin.get("parents", [])).size()
			+ Array(lin.get("children", [])).size()
			+ Array(lin.get("masters", [])).size()
			+ Array(lin.get("disciples", [])).size()
		)
		var score: int = ev_n * 3 + ch_n * 8 + lin_n * 12 + int(p.get("realm_index", 0)) * 2
		if score > best_score:
			best_score = score
			best_pid = pid
	if best_pid == "" and not candidates.is_empty():
		best_pid = str(candidates[0].get("id", ""))
	return best_pid


func _observer_everything_auto_pause_prefs() -> Dictionary:
	var prefs: Dictionary = {"spoiler_safe_duels": true}
	for k in ObserverWatchlistPopover.CANONICAL_TRIGGER_KEYS:
		prefs[k] = true
	return prefs


func _audit_observer_hud_overlaps(ms: Control, ctx: String) -> void:
	var zones: Array = [
		["Z1", ms._z1],
		["Z2_Dock", ms._z2_box],
		["ObserverSpotlightStrip", ms._observer_spotlight_strip],
		["Z4", ms._z4],
	]
	if ms._season_pause_banner != null and is_instance_valid(ms._season_pause_banner) and ms._season_pause_banner.is_visible_in_tree():
		zones.append(["SeasonPauseBanner", ms._season_pause_banner])
	for i in zones.size():
		var za: Control = zones[i][1] as Control
		if za == null or not is_instance_valid(za) or not za.is_visible_in_tree():
			continue
		var ra: Rect2 = za.get_global_rect()
		if ra.size.x <= 0.5 or ra.size.y <= 0.5:
			continue
		for j in range(i + 1, zones.size()):
			var zb: Control = zones[j][1] as Control
			if zb == null or not is_instance_valid(zb) or not zb.is_visible_in_tree():
				continue
			var rb: Rect2 = zb.get_global_rect()
			if rb.size.x <= 0.5 or rb.size.y <= 0.5:
				continue
			var inter: Rect2 = ra.intersection(rb)
			if inter.size.x > 2.0 and inter.size.y > 2.0:
				_add_layout_finding(
					ctx,
					"%s vs %s" % [zones[i][0], zones[j][0]],
					"observer_hud_zone_overlap",
					"intersection=%s a=%s b=%s" % [str(inter), str(ra), str(rb)]
				)


func _audit_popup_panel(ms: Control, pop: PopupPanel, ctx: String, main_vp: Vector2) -> void:
	if pop == null or not is_instance_valid(pop):
		_add_runtime_finding(ctx, "PopupPanel is null/invalid")
		return
	if not pop.visible:
		_add_runtime_finding(ctx, "PopupPanel did not become visible")
		return
	var pop_rect := Rect2(Vector2(pop.position), Vector2(pop.size))
	if pop_rect.size.x <= 0.5 or pop_rect.size.y <= 0.5:
		_add_layout_finding(ctx, pop.name, "popup_zero_size", "rect=%s" % str(pop_rect))
		return
	if (
		pop_rect.position.x < -2.0
		or pop_rect.position.y < -2.0
		or pop_rect.end.x > main_vp.x + 2.0
		or pop_rect.end.y > main_vp.y + 2.0
	):
		_add_layout_finding(ctx, pop.name, "popup_viewport_overflow", "rect=%s vp=%s" % [str(pop_rect), str(main_vp)])
	if ms._z4 != null and is_instance_valid(ms._z4) and ms._z4.is_visible_in_tree():
		var z4_r: Rect2 = ms._z4.get_global_rect()
		var inter_z4: Rect2 = pop_rect.intersection(z4_r)
		if inter_z4.size.x > 2.0 and inter_z4.size.y > 2.0:
			_add_layout_finding(
				ctx,
				"%s vs Z4" % pop.name,
				"popup_overlaps_z4",
				"intersection=%s popup=%s z4=%s" % [str(inter_z4), str(pop_rect), str(z4_r)]
			)
	var inner_root: Node = pop.get_node_or_null("WatchlistShell")
	if inner_root == null:
		inner_root = pop
	_audit_tree(ms, inner_root, ctx, Vector2(pop.size))


func _crawl_observer_screens_at_res(
	ms: Control,
	phase_tag: String,
	res: Vector2i,
	bio_pid: String,
	watched_sect_id: String,
	notable: Array[Dictionary],
	real_pause_banner: Dictionary,
	full_pass: bool = true
) -> void:
	var vp: Vector2 = await _resize_and_settle(ms, res)
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	await _frames(3)
	var tag := "%s/%dx%d" % [phase_tag, res.x, res.y]
	var wh: WindowHost = ms._win

	# 1. Observer HUD: Z1 + ObserverClockBar + ObserverSpotlightStrip + Z2 + Z4 + Overlaps
	if ms._observer_clock_bar == null or not ms._observer_clock_bar.is_visible_in_tree():
		_add_runtime_finding(tag + "/Observer/ClockBar", "ObserverClockBar is not visible in Observer Mode")
	else:
		var god_btn: Control = ms._observer_clock_bar.find_child("BtnGodMode", true, false) as Control
		var phase2_on: bool = bool(ms._observer_clock_bar.get("phase2_god_mode_enabled"))
		if god_btn != null and god_btn.visible != phase2_on:
			_add_runtime_finding(
				tag + "/Observer/ClockBar",
				"BtnGodMode visibility (%s) mismatches phase2_god_mode_enabled (%s)"
				% [str(god_btn.visible), str(phase2_on)]
			)
		_audit_tree(ms, ms._observer_clock_bar, tag + "/Observer/ClockBar", vp)
	_audit_tree(ms, ms._z1, tag + "/Observer/HUD/Z1", vp)
	_audit_tree(ms, ms._z2_box, tag + "/Observer/HUD/Z2", vp)
	_audit_tree(ms, ms._z4, tag + "/Observer/HUD/Z4", vp)
	if ms._observer_spotlight_strip == null or not ms._observer_spotlight_strip.is_visible_in_tree():
		_add_runtime_finding(tag + "/Observer/SpotlightStrip", "ObserverSpotlightStrip is not visible in Observer Mode")
	else:
		_audit_tree(ms, ms._observer_spotlight_strip, tag + "/Observer/SpotlightStrip", vp)
	_audit_observer_hud_overlaps(ms, tag + "/Observer/HUD/Overlaps")

	# 2. SeasonPauseBanner (when a real auto-pause fired during stepping)
	if full_pass and not real_pause_banner.is_empty():
		ms._on_observer_auto_paused(real_pause_banner)
		await _frames(3)
		if ms._season_pause_banner == null or not ms._season_pause_banner.is_visible_in_tree():
			_add_runtime_finding(tag + "/Observer/SeasonPauseBanner", "SeasonPauseBanner did not display for real auto-pause payload")
		else:
			_audit_tree(ms, ms._season_pause_banner, tag + "/Observer/SeasonPauseBanner", vp)
			_audit_observer_hud_overlaps(ms, tag + "/Observer/SeasonPauseBanner/Overlaps")
		if ms._season_pause_banner != null and ms._season_pause_banner.has_method(&"hide_banner"):
			ms._season_pause_banner.call(&"hide_banner")
		ms._layout_observer_hud()
		await _frames(2)

	# 3. ObserverWatchlistPopover (all 6 tabs)
	if full_pass:
		ms._toggle_observer_watchlist()
		await _frames(3)
		var wl_pop: ObserverWatchlistPopover = ms._observer_watchlist_popover as ObserverWatchlistPopover
		if wl_pop != null and is_instance_valid(wl_pop):
			for tab_id in [
				ObserverWatchlistPopover.TAB_NPCS,
				ObserverWatchlistPopover.TAB_SECTS,
				ObserverWatchlistPopover.TAB_ARCS,
				ObserverWatchlistPopover.TAB_MEMORIALS,
				ObserverWatchlistPopover.TAB_ONES,
				ObserverWatchlistPopover.TAB_AUTO_PAUSE,
			]:
				var tbtn: Button = wl_pop._tab_buttons.get(tab_id, null) as Button
				if tbtn != null:
					tbtn.pressed.emit()
					await _frames(2)
				_audit_popup_panel(ms, wl_pop, tag + "/Observer/WatchlistPopover:" + tab_id, vp)
			var npc_tab_btn: Button = wl_pop._tab_buttons.get(ObserverWatchlistPopover.TAB_NPCS, null) as Button
			if npc_tab_btn != null:
				npc_tab_btn.pressed.emit()
				await _frames(1)
		else:
			_add_runtime_finding(tag + "/Observer/WatchlistPopover", "ObserverWatchlistPopover is null")
		ms._toggle_observer_watchlist()
		await _frames(2)

	# 4. WorldLegendsWindow (all 4 tabs in full pass, eras in quick pass)
	ms._toggle_world_legends(ms._observer_clock_bar, "eras")
	await _frames(3)
	var wl_win: WorldLegendsWindow = ms._world_legends_win as WorldLegendsWindow
	if wl_win == null or not wl_win.is_visible_in_tree():
		_add_runtime_finding(tag + "/Observer/WorldLegends", "WorldLegendsWindow did not open")
	else:
		var wl_tabs: Array = WorldLegendsWindow.TABS if full_pass else ["eras"]
		for wl_tab in wl_tabs:
			wl_win.open_tab(str(wl_tab), ms.session)
			await _frames(2)
			_audit_tree(ms, wl_win, tag + "/Observer/WorldLegends:" + str(wl_tab), vp)
	ms._toggle_world_legends(ms._observer_clock_bar, "eras")
	await _frames(2)

	# 5. CharacterWindow Biography in Observer Mode
	if bio_pid != "":
		ms._open_person(bio_pid, ms._map)
		await _frames(3)
		var cw: CharacterWindow = wh.window("character") as CharacterWindow
		if cw == null or not wh.is_visible_in_tree():
			_add_runtime_finding(tag + "/Observer/Window:character", "CharacterWindow failed to open for bio_pid=%s" % bio_pid)
		else:
			var interact_tab: Control = cw.find_child("Tab_interact", true, false) as Control
			if interact_tab != null and interact_tab.visible:
				_add_runtime_finding(tag + "/Observer/Window:character", "Tab_interact must be hidden in Observer Mode")
			_audit_tree(ms, wh, tag + "/Observer/Window:character:biography", vp)
			if full_pass:
				for tab in ["overview", "combat", "equipment", "fate"]:
					cw.open_tab(tab)
					await _frames(2)
					_audit_tree(ms, wh, tag + "/Observer/Window:character:" + tab, vp)
				cw.open_tab("biography")
				await _frames(1)
	else:
		_add_runtime_finding(tag + "/Observer/Window:character", "No living NPC found for Observer Biography audit")

	# 6. RankingsWindow Rank Delta in Observer Mode
	if full_pass:
		ms._open_window("rankings", "1", "", null)
		await _frames(2)
		var rk_win: RankingsWindow = wh.window("rankings") as RankingsWindow
		if rk_win != null:
			rk_win.realm_names = ms.gd.realms().map(func(r): return str(r.get("name", "")))
			rk_win.sync_observer_from_session(ms.session)
			await _frames(2)
			_audit_tree(ms, wh, tag + "/Observer/Window:rankings:live", vp)
			if not bool(rk_win.view.get("on", false)) or Array(rk_win.view.get("rows", [])).is_empty():
				var target_ri: int = 1 if ms.gd.realms().size() > 1 else 0
				var target_title: String = str(ms.gd.realm(target_ri).get("name", ""))
				var rk_rows: Array = []
				var moves: Array[int] = [3, 0, -2, 1]
				for idx in mini(4, notable.size()):
					var npc: Dictionary = notable[idx]
					var n_ri: int = int(npc.get("realm_index", 0))
					var n_st: int = int(npc.get("stage", 0))
					var n_sid: String = str(npc.get("sect_id", ""))
					var n_sect: String = str(ms.session.db.peek_record("sects", n_sid).get("name", "")) if n_sid != "" else ""
					rk_rows.append({
						"rank": idx + 1,
						"id": str(npc.get("id", "")),
						"name": str(npc.get("name", "")),
						"sect": n_sect,
						"stage": ms.gd.realm_label(n_ri, n_st),
						"realm": str(ms.gd.realm(n_ri).get("name", "")),
						"power": 210.0 - float(idx) * 12.0,
						"rating": 210.0 - float(idx) * 12.0,
						"base": 208.0 - float(idx) * 12.0,
						"offset": 2.0,
						"state": "rated",
						"move": moves[idx],
						"has_prev": true,
						"n": 6,
						"you": false,
						"portrait": GameQuery.portrait_of(ms.session, npc),
					})
				var obs_rk_view := {
					"on": true,
					"observer_mode": true,
					"which": str(target_ri),
					"title": target_title,
					"player_realm": -1,
					"player_rank": 0,
					"total": maxi(80, notable.size()),
					"last_batch": {"panels": 4, "queued": 10, "panel_fights": 24, "pair_fights": 8},
					"rows": rk_rows,
				}
				wh.open_view("rankings", obs_rk_view, "", null)
				rk_win.sync_observer_from_session(ms.session)
				await _frames(2)
				_audit_tree(ms, wh, tag + "/Observer/Window:rankings:rank_delta", vp)

	# 7. EconomyWindow Observer Mode
	ms._open_window("economy", "", "", null)
	await _frames(2)
	var ew: EconomyWindow = wh.window("economy") as EconomyWindow
	if ew != null:
		var ec_tabs: Array = EconomyWindow.TABS if full_pass else ["arbitrage"]
		for et in ec_tabs:
			ew.set_tab(str(et))
			await _frames(2)
			_audit_tree(ms, wh, tag + "/Observer/Window:economy:" + str(et), vp)

	# 8. SectWindow Watch Sect
	if full_pass and watched_sect_id != "":
		ms._open_window("sect", watched_sect_id, "", null)
		await _frames(2)
		var sw: SectWindow = wh.window("sect") as SectWindow
		if sw != null:
			var watch_btn: Control = sw.find_child("ObserverWatchSectBtn", true, false) as Control
			if watch_btn == null or not watch_btn.visible:
				_add_runtime_finding(tag + "/Observer/Window:sect", "ObserverWatchSectBtn missing/hidden in Observer Mode")
			_audit_tree(ms, wh, tag + "/Observer/Window:sect:watch", vp)

	wh.close_panel()
	await _frames(2)

	# 9. GameMenu New Game Observer
	ms._open_menu("new_game", ms._menu_button, false)
	ms._menu.set_start_mode("observer")
	ms._menu.fit_height(float(res.y))
	await _frames(2)
	_audit_tree(ms, ms._menu, tag + "/Observer/GameMenu:new_game", vp)
	ms._menu.close_menu()
	await _frames(2)


func _crawl_observer_mode(ms: Control, reuse_clean_obs: bool = false, obs_snap_slot: String = "") -> void:
	# Start a real "observer" session on MapScreen (or reuse the pre-injected clean observer session).
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	await _frames(2)

	if not (reuse_clean_obs and ms.session != null and ms.session.is_observer_mode() and not ms.session.is_sandbox_mode()):
		ms._on_new_game_requested({"start_mode": "observer", "seed": SEED_VALUE})
		var waited: int = 0
		while (ms._job.is_running() or ms.session == null or not ms.session.is_observer_mode()) and waited < 3600:
			await _frames(1)
			waited += 1
		ms._reap_shutdown_jobs(true)
		await _frames(4)
	if ms.session == null or not ms.session.is_observer_mode():
		_add_runtime_finding("observer_boot", "Failed to start real observer session on MapScreen")
		return
	if obs_snap_slot != "":
		_save_clean_snapshot_slot(ms, obs_snap_slot)

	# Watch 4 notable living cultivators and 1 Great Sect
	var notable: Array[Dictionary] = _pick_observer_notable_npcs(ms.session, 12)
	var watched_sect_id: String = ""
	for idx in mini(4, notable.size()):
		var pid: String = str(notable[idx].get("id", ""))
		if pid != "":
			ms.session.observer_set_watch("npc", pid, true, 2 if idx < 2 else 1)
		if watched_sect_id == "":
			var sid: String = str(notable[idx].get("sect_id", ""))
			if sid != "":
				watched_sect_id = sid
	if watched_sect_id == "":
		for sec in ms.session.db.all("sects"):
			if sec is Dictionary and str(sec.get("kind", "")) == "great" and str(sec.get("id", "")) != "":
				watched_sect_id = str(sec.get("id", ""))
				break
	if watched_sect_id != "":
		ms.session.observer_set_watch("sect", watched_sect_id, true, 2)

	# Step world-only seasons (capturing any real _collect_observer_auto_pause banner)
	var all_ap: Dictionary = _observer_everything_auto_pause_prefs()
	var real_pause_banner: Dictionary = {}
	for step_i in 8:
		var sr: Dictionary = ms.session.observer_step("1x", all_ap, {})
		if bool(sr.get("pause_triggered", false)) and real_pause_banner.is_empty():
			var pb: Dictionary = Dictionary(sr.get("pause_banner", {}))
			if not Array(pb.get("rows", [])).is_empty():
				real_pause_banner = pb
		if step_i >= 3 and not real_pause_banner.is_empty():
			break

	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	await _frames(3)

	var bio_pid: String = _pick_observer_richest_bio_npc(ms.session, notable)

	# Full Observer crawl in EN at 1920x1080 and 1280x720
	_phase("observer_en 1920x1080")
	await _crawl_observer_screens_at_res(ms, "observer_en", RES_1080, bio_pid, watched_sect_id, notable, real_pause_banner, true)
	_phase("observer_en 1280x720")
	await _crawl_observer_screens_at_res(ms, "observer_en", RES_720, bio_pid, watched_sect_id, notable, real_pause_banner, true)

	# Quick bilingual Observer crawl in VI at 1280x720, then restore EN
	_phase("observer_vi 1280x720")
	ms.loc.set_locale("vi")
	await _frames(3)
	await _crawl_observer_screens_at_res(ms, "observer_vi", RES_720, bio_pid, watched_sect_id, notable, real_pause_banner, false)
	ms.loc.set_locale("en")
	await _frames(2)


func _wait_ms_idle(ms: Control, max_frames: int = 1200) -> bool:
	var waited: int = 0
	var settle: int = 0
	while ms != null and is_instance_valid(ms) and waited < max_frames:
		var busy_now: bool = (
			ms._job_busy()
			or bool(ms._consent_modal_saving)
			or (ms._job != null and ms._job.is_running())
		)
		if busy_now:
			settle = 0
		else:
			settle += 1
			if settle >= 4:
				return true
		await _frames(1)
		waited += 1
	return ms != null and is_instance_valid(ms) and not ms._job_busy()


func _cleanup_divine_checkpoints(ms: Control) -> void:
	if ms == null or not is_instance_valid(ms):
		return
	var saves_dir: String = ms._saves_dir()
	var store := SaveStore.new(saves_dir)
	var meta_store := SaveStore.new(saves_dir.path_join("meta"))
	for slot in store.list_slots():
		if str(slot).begins_with("divine_cp_"):
			store.delete(str(slot))
			meta_store.delete(str(slot))


func _audit_god_arbitration_overlaps(ms: Control, ctx: String, vp_size: Vector2, expect_possessed: bool) -> void:
	var zones: Array = []
	if ms._z1 != null and is_instance_valid(ms._z1) and ms._z1.is_visible_in_tree():
		zones.append(["Z1", ms._z1.get_global_rect()])
	if ms._cartouche != null and is_instance_valid(ms._cartouche) and ms._cartouche.is_visible_in_tree():
		zones.append(["Z1_Cartouche", ms._cartouche.get_global_rect()])
	if ms._season_pause_banner != null and is_instance_valid(ms._season_pause_banner) and ms._season_pause_banner.is_visible_in_tree():
		zones.append(["Z1a_PauseBanner", ms._season_pause_banner.get_global_rect()])
	if ms._z2_box != null and is_instance_valid(ms._z2_box) and ms._z2_box.is_visible_in_tree():
		zones.append(["Z2", ms._z2_box.get_global_rect()])
	if ms._z3 != null and is_instance_valid(ms._z3) and ms._z3.is_visible_in_tree():
		zones.append(["Z3", ms._z3.get_global_rect()])
	if ms._z4 != null and is_instance_valid(ms._z4) and ms._z4.is_visible_in_tree():
		zones.append(["Z4", ms._z4.get_global_rect()])
	if ms._z5 != null and is_instance_valid(ms._z5) and ms._z5.is_visible_in_tree():
		zones.append(["Z5", ms._z5.get_global_rect()])
	if ms._win != null and is_instance_valid(ms._win) and ms._win.is_visible_in_tree():
		zones.append(["Z6_WindowHost", ms._win.get_global_rect()])
	elif ms._world_legends_win != null and is_instance_valid(ms._world_legends_win) and ms._world_legends_win.is_visible_in_tree():
		zones.append(["Z6_WorldLegends", ms._world_legends_win.get_global_rect()])
	if ms._god_drawer != null and is_instance_valid(ms._god_drawer) and ms._god_drawer.is_visible_in_tree():
		zones.append(["GodModeDrawer", ms._god_drawer.get_global_rect()])
	if ms.has_method(&"get_map_click_target_banner"):
		var mcb: Control = ms.call(&"get_map_click_target_banner") as Control
		if mcb != null and is_instance_valid(mcb) and mcb.is_visible_in_tree():
			zones.append(["Z1a_MapClickTargetBanner", mcb.get_global_rect()])

	for i in zones.size():
		var na: String = str(zones[i][0])
		var ra: Rect2 = zones[i][1] as Rect2
		if ra.size.x <= 0.5 or ra.size.y <= 0.5:
			continue
		for j in range(i + 1, zones.size()):
			var nb: String = str(zones[j][0])
			var rb: Rect2 = zones[j][1] as Rect2
			if rb.size.x <= 0.5 or rb.size.y <= 0.5:
				continue
			# Z1_Cartouche sits inside Z1's top-bar layout with intentional 12 px bottom overhang.
			if (na == "Z1" and nb == "Z1_Cartouche") or (na == "Z1_Cartouche" and nb == "Z1"):
				continue
			var inter: Rect2 = ra.intersection(rb)
			if inter.size.x > 0.5 and inter.size.y > 0.5:
				_add_layout_finding(
					ctx,
					"%s vs %s" % [na, nb],
					"god_arbitration_overlap",
					"intersection=%s a=%s b=%s vp=%s" % [str(inter), str(ra), str(rb), str(vp_size)]
				)

	# Include visible _music_player in pairwise overlap checks against top-bar items & HUD zones (0 px tolerance).
	if ms._music_player != null and is_instance_valid(ms._music_player) and ms._music_player.is_visible_in_tree():
		var mpr: Rect2 = ms._music_player.get_global_rect()
		if mpr.size.x > 0.5 and mpr.size.y > 0.5:
			var mp_targets: Array = [
				["Z1SandboxMenuBtn", ms._z1_sandbox_menu_btn],
				["Z1SandboxBar", ms._z1_sandbox_bar],
				["ObserverClockBar", ms._observer_clock_bar],
				["Z1_Cartouche", ms._cartouche],
				["Z1_Boxes", ms._z1_boxes],
				["MenuButton", ms._menu_button],
				["Z1a_PauseBanner", ms._season_pause_banner],
				["Z2", ms._z2_box],
				["Z6_WindowHost", ms._win],
				["Z6_WorldLegends", ms._world_legends_win],
				["GodModeDrawer", ms._god_drawer],
			]
			for tpair in mp_targets:
				var tctl: Control = tpair[1] as Control
				if tctl == null or not is_instance_valid(tctl) or not tctl.is_visible_in_tree():
					continue
				var tr: Rect2 = tctl.get_global_rect()
				if tr.size.x <= 0.5 or tr.size.y <= 0.5:
					continue
				var mp_inter: Rect2 = mpr.intersection(tr)
				if mp_inter.size.x > 0.5 and mp_inter.size.y > 0.5:
					_add_layout_finding(
						ctx,
						"MusicPlayer vs %s" % str(tpair[0]),
						"music_player_overlap",
						"intersection=%s music=%s target=%s vp=%s" % [str(mp_inter), str(mpr), str(tr), str(vp_size)]
					)

	if expect_possessed and vp_size.x < 1360.0:
		if ms._z1_bar != null and is_instance_valid(ms._z1_bar) and ms._z1_bar.is_visible_in_tree():
			_audit_bar_sibling_overlaps(ms._z1_bar, ctx + "/Z1Bar")
		# Verify Z1 Option A compact fold: _box_power & _box_renown <= 52 px, _z1_sandbox_menu_btn visible, no right overflow
		for box_pair in [["BoxPower", ms._box_power], ["BoxRenown", ms._box_renown]]:
			var bctl: Control = box_pair[1] as Control
			if bctl != null and is_instance_valid(bctl) and bctl.is_visible_in_tree():
				var br: Rect2 = bctl.get_global_rect()
				if br.size.x > 56.0:
					_add_layout_finding(
						ctx,
						str(box_pair[0]),
						"z1_option_a_not_folded",
						"width=%.1f expected<=52.0 rect=%s" % [br.size.x, str(br)]
					)
		if ms._z1_sandbox_menu_btn == null or not ms._z1_sandbox_menu_btn.is_visible_in_tree():
			_add_runtime_finding(ctx, "Z1 folded SandboxMenuBtn missing/hidden in POSSESSED_SANDBOX at 720p")
		if ms._menu_button != null and ms._menu_button.is_visible_in_tree():
			var mr: Rect2 = ms._menu_button.get_global_rect()
			if mr.end.x > vp_size.x + 2.0:
				_add_layout_finding(ctx, "MenuButton", "z1_menu_overflow", "rect=%s vp=%s" % [str(mr), str(vp_size)])
		# Verify Z2 1-col slim rail (32 px h / 2 px sep) when GodModeDrawer is open at 720p
		if ms._god_drawer != null and ms._god_drawer.is_visible_in_tree() and ms._z2_box != null and ms._z2_box.is_visible_in_tree():
			if ms._z2_box.columns != 1:
				_add_layout_finding(ctx, "Z2", "z2_not_1col_slim_rail", "columns=%d expected=1" % ms._z2_box.columns)
			var z2r: Rect2 = ms._z2_box.get_global_rect()
			if z2r.size.x > 56.0:
				_add_layout_finding(ctx, "Z2", "z2_slim_rail_too_wide", "width=%.1f expected<=52.0" % z2r.size.x)
			if ms._z2_box.get_theme_constant(&"v_separation") != 2:
				_add_layout_finding(
					ctx,
					"Z2",
					"z2_slim_rail_sep_mismatch",
					"v_sep=%d expected=2" % ms._z2_box.get_theme_constant(&"v_separation")
				)
			for kind_k in ms._win_buttons:
				var wb: Button = ms._win_buttons[kind_k] as Button
				if wb != null and wb.visible and wb.is_visible_in_tree():
					if absf(wb.custom_minimum_size.y - 32.0) > 1.0:
						_add_layout_finding(
							ctx,
							"Z2/" + str(kind_k),
							"z2_slim_btn_height_mismatch",
							"min_h=%.1f actual_h=%.1f expected=32.0" % [wb.custom_minimum_size.y, wb.size.y]
						)
					break
			# Verify Z6 clamped <= 540 px when Drawer is open at 720p, and CharacterWindow footer buttons stay inside Z6
			if ms._win != null and ms._win.is_visible_in_tree():
				var z6r: Rect2 = ms._win.get_global_rect()
				if z6r.size.x > 544.0:
					_add_layout_finding(ctx, "Z6_WindowHost", "z6_not_clamped_540", "width=%.1f rect=%s" % [z6r.size.x, str(z6r)])
				if ms._win.current_kind() == "character":
					var cw_z6: CharacterWindow = ms._win.window("character") as CharacterWindow
					if cw_z6 != null and is_instance_valid(cw_z6) and cw_z6.is_visible_in_tree():
						for fbtn_name in ["ObserverFollowBtn", "ObserverWatchBtn", "ObserverInterveneBtn", "ObserverPossessBtn"]:
							var fbtn: Control = cw_z6.find_child(fbtn_name, true, false) as Control
							if fbtn == null or not is_instance_valid(fbtn) or not fbtn.is_visible_in_tree():
								_add_runtime_finding(ctx, "Z6 CharacterWindow footer button '%s' missing/hidden in POSSESSED_SANDBOX" % fbtn_name)
								continue
							var fbr: Rect2 = fbtn.get_global_rect()
							if (
								fbr.position.x < z6r.position.x - 1.0
								or fbr.position.y < z6r.position.y - 1.0
								or fbr.end.x > z6r.end.x + 1.0
								or fbr.end.y > z6r.end.y + 1.0
							):
								_add_layout_finding(
									ctx,
									"Z6/CharacterWindow/" + fbtn_name,
									"z6_footer_btn_outside_bounds",
									"btn=%s z6=%s" % [str(fbr), str(z6r)]
								)


func _audit_god_drawer_geometry(ms: Control, drawer: Control, ctx: String) -> void:
	if drawer == null or not is_instance_valid(drawer) or not drawer.is_visible_in_tree():
		return
	var dr: Rect2 = drawer.get_global_rect()
	if dr.size.x > 340.5:
		_add_layout_finding(
			ctx,
			"GodModeDrawer",
			"god_drawer_width_overflow",
			"width=%.1f expected<=340.5 rect=%s" % [dr.size.x, str(dr)]
		)
	if ms._z2_box != null and is_instance_valid(ms._z2_box) and ms._z2_box.is_visible_in_tree():
		var z2r: Rect2 = ms._z2_box.get_global_rect()
		var inter: Rect2 = dr.intersection(z2r)
		if inter.size.x > 0.5 and inter.size.y > 0.5:
			_add_layout_finding(
				ctx,
				"GodModeDrawer vs Z2",
				"god_drawer_overlaps_z2",
				"intersection=%s drawer=%s z2=%s" % [str(inter), str(dr), str(z2r)]
			)


func _crawl_god_drawer_all_tabs(
	ms: Control,
	tag: String,
	vp: Vector2,
	npc_a: String,
	npc_b: String,
	place_id: String,
	sect_id: String,
	expand_accordions: bool
) -> void:
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	if drawer == null:
		_add_runtime_finding(tag + "/GodDrawer", "GodModeDrawer is null on MapScreen")
		return
	drawer._target_npc_id = npc_a
	drawer._fighter_a_id = npc_a
	drawer._fighter_b_id = npc_b
	drawer._tie_a_id = npc_a
	drawer._tie_b_id = npc_b
	drawer._target_place_id = place_id
	drawer._relocate_place_id = place_id
	drawer._sect_a_id = sect_id
	drawer._qi_mult = 3.0

	ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", npc_a)
	await _frames(3)
	if not drawer.is_visible_in_tree():
		_add_runtime_finding(tag + "/GodDrawer", "GodModeDrawer did not become visible")
		return

	var saved_folds: Dictionary = drawer._fold_states.duplicate(true)
	for tab_idx in _GodModeDrawer.TAB_SPECS.size():
		var spec: Dictionary = _GodModeDrawer.TAB_SPECS[tab_idx]
		var tab_slug: String = str(spec.get("id", str(tab_idx)))
		if tab_idx < drawer._tab_buttons.size() and drawer._tab_buttons[tab_idx] != null:
			drawer._tab_buttons[tab_idx].pressed.emit()
		else:
			drawer.open_for_target(tab_idx, "", "")
		await _frames(2)
		var tab_ctx := "%s/GodDrawer:%s" % [tag, tab_slug]
		_audit_tree(ms, drawer, tab_ctx, vp)
		_audit_god_drawer_geometry(ms, drawer, tab_ctx)
		if expand_accordions and tab_idx in [
			_GodModeDrawer.TAB_SCULPT,
			_GodModeDrawer.TAB_WEAVE,
			_GodModeDrawer.TAB_WORLD,
			_GodModeDrawer.TAB_RULES_FORGE,
		]:
			for fk in drawer._fold_states.keys():
				drawer._fold_states[fk] = false
			drawer._rebuild_active_tab()
			await _frames(2)
			var exp_ctx := "%s/GodDrawer:%s:expanded" % [tag, tab_slug]
			_audit_tree(ms, drawer, exp_ctx, vp)
			_audit_god_drawer_geometry(ms, drawer, exp_ctx)
		if tab_idx == _GodModeDrawer.TAB_RIPPLES:
			# Expand any "What Happened Since" downstream ripple rows and audit them too.
			var expanded_any: bool = false
			for b_node in drawer.find_children("BtnRipplesExpand_*", "Button", true, false):
				if b_node is Button and (b_node as Button).is_visible_in_tree():
					(b_node as Button).pressed.emit()
					expanded_any = true
					break
			if expanded_any:
				await _frames(2)
				var rip_ctx := "%s/GodDrawer:ripples:expanded" % tag
				_audit_tree(ms, drawer, rip_ctx, vp)
				_audit_god_drawer_geometry(ms, drawer, rip_ctx)
	drawer._fold_states = saved_folds
	drawer._rebuild_active_tab()
	await _frames(2)


func _crawl_god_mode(ms: Control) -> void:
	# Ensure we start Phase 7 on a live Observer Mode session with sandbox_mode == false
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	if ms._world_legends_win != null and ms._world_legends_win.visible:
		ms._world_legends_win.visible = false
	if ms._season_pause_banner != null and ms._season_pause_banner.has_method(&"hide_banner"):
		ms._season_pause_banner.call(&"hide_banner")
	await _frames(2)

	if ms.session == null or not ms.session.is_observer_mode() or ms.session.is_sandbox_mode():
		ms._on_new_game_requested({"start_mode": "observer", "seed": SEED_VALUE})
		var waited: int = 0
		while (ms._job.is_running() or ms.session == null or not ms.session.is_observer_mode()) and waited < 3600:
			await _frames(1)
			waited += 1
		ms._reap_shutdown_jobs(true)
		await _frames(4)
	if ms.session == null or not ms.session.is_observer_mode():
		_add_runtime_finding("god_mode_boot", "Failed to prepare Observer Mode session for Phase 7")
		return

	# Pick two distinct living non-beast NPCs, a Great Sect, and a rich settled place/province
	var notable: Array[Dictionary] = _pick_observer_notable_npcs(ms.session, 16)
	var npc_a: String = str(notable[0].get("id", "")) if notable.size() >= 1 else ""
	var npc_b: String = str(notable[1].get("id", "")) if notable.size() >= 2 else ""
	var possess_pid: String = str(notable[2].get("id", "")) if notable.size() >= 3 else npc_b
	if npc_a == "" or npc_b == "":
		_add_runtime_finding("god_mode_boot", "Insufficient living cultivators for Phase 7 God Mode crawl")
		return
	var watched_sect_id: String = ""
	for n_rec in notable:
		var sid_c: String = str(n_rec.get("sect_id", "")).strip_edges()
		if sid_c != "":
			watched_sect_id = sid_c
			break
	if watched_sect_id == "":
		for sec in ms.session.db.all("sects"):
			if sec is Dictionary and str(sec.get("id", "")) != "":
				watched_sect_id = str(sec.get("id", ""))
				break
	var target_place_id: String = str(notable[0].get("location_id", "")).strip_edges()
	var target_prov_id: int = _find_rich_province(ms.session)
	for kp_v in GameQuery.known_places(ms.session):
		if kp_v is Dictionary:
			var kp: Dictionary = kp_v as Dictionary
			var kp_id: String = str(kp.get("id", "")).strip_edges()
			var kp_kind: String = str(kp.get("kind", "")).strip_edges()
			if kp_id != "" and kp_kind in ["city", "sect_hall", "town", "market", "village"]:
				target_place_id = kp_id
				break

	# Ensure standalone `--suite god_mode` runs observer watch setup & enough seasons to populate
	# spotlight/watchlist/history before capturing a real auto-pause banner for Z1a pill arbitration.
	var obs_st_pre: Dictionary = ms.session.observer_state()
	if Array(obs_st_pre.get("watchlist_npcs", [])).is_empty():
		for idx in mini(4, notable.size()):
			var wpid: String = str(notable[idx].get("id", ""))
			if wpid != "":
				ms.session.observer_set_watch("npc", wpid, true, 2 if idx < 2 else 1)
	if Array(obs_st_pre.get("watchlist_sects", [])).is_empty() and watched_sect_id != "":
		ms.session.observer_set_watch("sect", watched_sect_id, true, 2)

	# Capture a real auto-pause banner before entering sandbox so Z1a pill arbitration can also be audited
	var real_pause_banner: Dictionary = {}
	var all_ap: Dictionary = _observer_everything_auto_pause_prefs()
	var min_steps: int = 4 if _suite == "god_mode" else 1
	for step_i in 8:
		var sr: Dictionary = ms.session.observer_step("1x", all_ap, {})
		if bool(sr.get("pause_triggered", false)) and real_pause_banner.is_empty():
			var pb: Dictionary = Dictionary(sr.get("pause_banner", {}))
			if not Array(pb.get("rows", [])).is_empty():
				real_pause_banner = pb
		if step_i + 1 >= min_steps and not real_pause_banner.is_empty():
			break
	ms._sync_god_mode_session_bindings()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	await _frames(3)

	# 1. Read-only GodModeDrawer in OBSERVER_READONLY + clicking an actual commit action triggers Surface 1.3 SandboxConsentModal
	var drawer_ref: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	for res_c in [RES_720, RES_1080]:
		var vp_c: Vector2 = await _resize_and_settle(ms, res_c)
		var ctag := "god_readonly_en/%dx%d" % [res_c.x, res_c.y]
		ms._toggle_observer_drawer()
		await _frames(3)
		if drawer_ref == null or not drawer_ref.is_visible_in_tree():
			_add_runtime_finding(ctag + "/ReadOnlyDrawer", "Read-only GodModeDrawer did not open in OBSERVER_READONLY on drawer toggle")
		else:
			drawer_ref._target_npc_id = npc_a
			drawer_ref._stones_amount = 10000
			drawer_ref._fold_states["sculpt_stones"] = false
			drawer_ref._rebuild_active_tab()
			await _frames(2)
			_audit_tree(ms, drawer_ref, ctag + "/ReadOnlyDrawer", vp_c)
			_audit_god_drawer_geometry(ms, drawer_ref, ctag + "/ReadOnlyDrawer")
			var ro_grant_btn: Button = drawer_ref.find_child("BtnGrantStones", true, false) as Button
			if ro_grant_btn == null or not ro_grant_btn.is_visible_in_tree():
				_add_runtime_finding(ctag + "/SandboxConsentModal", "BtnGrantStones missing/hidden in read-only GodModeDrawer")
			else:
				ro_grant_btn.pressed.emit()
				await _frames(3)
				if not ms._is_sandbox_consent_open():
					_add_runtime_finding(ctag + "/SandboxConsentModal", "Clicking BtnGrantStones in OBSERVER_READONLY did not open SandboxConsentModal")
				else:
					_audit_tree(ms, ms._sandbox_consent_modal, ctag + "/SandboxConsentModal", vp_c)
					var modal_r: Rect2 = ms._sandbox_consent_modal.get_global_rect()
					if modal_r.size.y > vp_c.y - 24.0:
						_add_layout_finding(
							ctag + "/SandboxConsentModal",
							"SandboxConsentModal",
							"consent_modal_height_overflow",
							"height=%.1f max=%.1f rect=%s vp=%s" % [modal_r.size.y, vp_c.y - 24.0, str(modal_r), str(vp_c)]
						)
					ms._close_sandbox_consent_modal(true)
					await _frames(2)
		ms._close_god_drawer()
		await _frames(2)

	# 2. Verify GodModeDrawer -> GodModeOps preview & op contract produces 0 runtime errors,
	#    and enact real decrees through GodModeDrawer buttons + MapScreen handlers (organically earning Journal milestones)
	var pv_stones: Dictionary = GameQuery.god_mode_preview(ms.session, "grant_stones", {"target_id": npc_a, "amount": 10000})
	if not bool(pv_stones.get("ok", false)):
		_add_runtime_finding("god_drawer_contract/grant_stones", "god_mode_preview(grant_stones) failed: %s" % str(pv_stones))
	var pv_drain: Dictionary = GameQuery.god_mode_preview(ms.session, "drain_stones", {"target_id": npc_a, "amount": 1000})
	if not bool(pv_drain.get("ok", false)):
		_add_runtime_finding("god_drawer_contract/drain_stones", "god_mode_preview(drain_stones) failed: %s" % str(pv_drain))
	var pv_qi: Dictionary = GameQuery.god_mode_preview(ms.session, "shift_land_qi", {"place_id": target_place_id, "qi_mult_divine": 2.5})
	if not bool(pv_qi.get("ok", false)):
		_add_runtime_finding("god_drawer_contract/shift_land_qi", "god_mode_preview(shift_land_qi) failed: %s" % str(pv_qi))
	var pv_duel: Dictionary = GameQuery.preview_duel_odds(ms.session, npc_a, npc_b)
	if not bool(pv_duel.get("ok", false)):
		_add_runtime_finding("god_drawer_contract/force_duel", "preview_duel_odds(%s, %s) failed: %s" % [npc_a, npc_b, str(pv_duel)])

	# Open drawer, click BtnGrantStones -> accept SandboxConsentModal -> executes grant_stones through MapScreen
	ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", npc_a)
	await _frames(2)
	if drawer_ref != null:
		drawer_ref._target_npc_id = npc_a
		drawer_ref._stones_amount = 10000
		drawer_ref._fold_states["sculpt_stones"] = false
		drawer_ref._rebuild_active_tab()
		await _frames(2)
		var btn_grant: Button = drawer_ref.find_child("BtnGrantStones", true, false) as Button
		if btn_grant != null:
			btn_grant.pressed.emit()
			await _frames(3)
		if ms._is_sandbox_consent_open() and ms._sandbox_consent_accept_btn != null:
			ms._sandbox_consent_accept_btn.pressed.emit()
			await _wait_ms_idle(ms)
	if not ms.session.is_sandbox_mode():
		_add_runtime_finding("god_mode_enable", "Accepting SandboxConsentModal did not enable sandbox mode")
		return

	# Enact shift_land_qi via real BtnApplyQi button
	if drawer_ref != null:
		drawer_ref._target_place_id = target_place_id
		drawer_ref._qi_mult = 3.0
		drawer_ref._fold_states["world_qi"] = false
		drawer_ref.open_for_target(_GodModeDrawer.TAB_WORLD, "place", target_place_id)
		drawer_ref._qi_mult = 3.0
		drawer_ref._rebuild_active_tab()
		await _frames(2)
		var btn_qi: Button = drawer_ref.find_child("BtnApplyQi", true, false) as Button
		if btn_qi == null:
			_add_runtime_finding("god_mode_ops", "BtnApplyQi not found on World tab")
		else:
			btn_qi.pressed.emit()
			await _wait_ms_idle(ms)

		# Enact non-lethal force_duel via real BtnLaunchDuel button (and close spectator replay afterward)
		drawer_ref._fighter_a_id = npc_a
		drawer_ref._fighter_b_id = npc_b
		drawer_ref._duel_lethal = false
		drawer_ref._fold_states["weave_duel"] = false
		drawer_ref._tab_buttons[_GodModeDrawer.TAB_WEAVE].pressed.emit()
		await _frames(2)
		var btn_duel: Button = drawer_ref.find_child("BtnLaunchDuel", true, false) as Button
		if btn_duel == null:
			_add_runtime_finding("god_mode_ops", "BtnLaunchDuel not found on Weave tab")
		else:
			btn_duel.pressed.emit()
			await _wait_ms_idle(ms)
			if ms._fight != null and ms._fight.visible:
				ms._fight.close_screen()
				await _wait_ms_idle(ms)

	var iv_count: int = int(ms.session.observer_state().get("intervention_count", 0))
	if iv_count < 3:
		_add_runtime_finding("god_mode_ops", "Expected >= 3 button-driven interventions, got %d" % iv_count)

	ms._sync_god_mode_session_bindings()
	ms._rebuild_places()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	await _frames(3)

	# 3. Walk all 5 GodModeDrawer tabs + expand accordions + ObserverJournalWindow + Contextual Sheets at 1080p & 720p (EN)
	for res_g in [RES_1080, RES_720]:
		var vp_g: Vector2 = await _resize_and_settle(ms, res_g)
		ms._sync_observer_chrome()
		ms._layout_observer_hud()
		await _frames(2)
		var gtag := "god_en/%dx%d" % [res_g.x, res_g.y]

		_phase("god_en drawer %dx%d" % [res_g.x, res_g.y])
		await _crawl_god_drawer_all_tabs(ms, gtag, vp_g, npc_a, npc_b, target_place_id, watched_sect_id, true)

		# ObserverJournalWindow across categories + height <= vp.y - 32 + FooterBar/BtnCloseFooter inside viewport
		ms._on_god_drawer_open_journal_requested()
		await _frames(3)
		if ms._journal_win == null or not ms._journal_win.is_visible_in_tree():
			_add_runtime_finding(gtag + "/ObserverJournal", "ObserverJournalWindow did not open")
		else:
			var jrect: Rect2 = ms._journal_win.get_global_rect()
			if jrect.size.y > vp_g.y - 32.0:
				_add_layout_finding(
					gtag + "/ObserverJournal",
					"ObserverJournalWindow",
					"journal_height_overflow",
					"height=%.1f max=%.1f rect=%s vp=%s" % [jrect.size.y, vp_g.y - 32.0, str(jrect), str(vp_g)]
				)
			var vp_box := Rect2(Vector2.ZERO, vp_g)
			for jnode_name in ["FooterBar", "BtnCloseFooter"]:
				var jctl: Control = ms._journal_win.find_child(jnode_name, true, false) as Control
				if jctl == null or not is_instance_valid(jctl) or not jctl.is_visible_in_tree():
					_add_runtime_finding(gtag + "/ObserverJournal", "Journal node '%s' missing/hidden" % jnode_name)
				else:
					var jr: Rect2 = jctl.get_global_rect()
					if (
						jr.position.x < vp_box.position.x - 1.0
						or jr.position.y < vp_box.position.y - 1.0
						or jr.end.x > vp_box.end.x + 1.0
						or jr.end.y > vp_box.end.y + 1.0
					):
						_add_layout_finding(
							gtag + "/ObserverJournal",
							"ObserverJournalWindow/" + jnode_name,
							"journal_footer_outside_viewport",
							"rect=%s vp=%s" % [str(jr), str(vp_g)]
						)
			_audit_tree(ms, ms._journal_win, gtag + "/ObserverJournal:all", vp_g)
			for cat_id in ["intervene", "sculpt", "world", "incarnate"]:
				var cbtn: Button = ms._journal_win._cat_buttons.get(cat_id, null) as Button
				if cbtn != null:
					cbtn.pressed.emit()
					await _frames(2)
					_audit_tree(ms, ms._journal_win, gtag + "/ObserverJournal:" + cat_id, vp_g)
			ms._journal_win.close_dialog()
			await _frames(2)

		ms._close_god_drawer()
		await _frames(2)

		# NewsWindow with sandbox-only [Divine] filter active
		ms._open_window("news", "", "", null)
		await _frames(3)
		var nw: NewsWindow = ms._win.window("news") as NewsWindow
		if nw == null or not ms._win.is_visible_in_tree():
			_add_runtime_finding(gtag + "/NewsWindow", "NewsWindow failed to open in OBSERVER_GOD")
		else:
			var div_btn: Button = nw.find_child("Filter_divine", true, false) as Button
			if div_btn == null or not div_btn.is_visible_in_tree():
				_add_runtime_finding(gtag + "/NewsWindow", "Sandbox-only [Divine] filter pill (Filter_divine) missing/hidden")
			else:
				div_btn.pressed.emit()
				await _frames(3)
				_audit_tree(ms, ms._win, gtag + "/NewsWindow:divine", vp_g)

		# CharacterWindow: [Intervene], [Possess], and "Caused by your hand" badge
		ms._open_person(npc_a, ms._map)
		await _frames(3)
		var cw: CharacterWindow = ms._win.window("character") as CharacterWindow
		if cw == null or not ms._win.is_visible_in_tree():
			_add_runtime_finding(gtag + "/CharacterWindow", "CharacterWindow failed to open for npc_a in OBSERVER_GOD")
		else:
			var iv_btn: Control = cw.find_child("ObserverInterveneBtn", true, false) as Control
			var pos_btn: Control = cw.find_child("ObserverPossessBtn", true, false) as Control
			if iv_btn == null or not iv_btn.is_visible_in_tree():
				_add_runtime_finding(gtag + "/CharacterWindow", "ObserverInterveneBtn missing/hidden in OBSERVER_GOD")
			if pos_btn == null or not pos_btn.is_visible_in_tree():
				_add_runtime_finding(gtag + "/CharacterWindow", "ObserverPossessBtn missing/hidden in OBSERVER_GOD")
			var ripple_nodes: Array[Node] = cw.find_children("BioDivineRipple_*", "", true, false)
			if ripple_nodes.is_empty():
				_add_runtime_finding(gtag + "/CharacterWindow", "No 'Caused by your hand' (BioDivineRipple_*) badge found after divine ops on npc_a")
			_audit_tree(ms, ms._win, gtag + "/CharacterWindow:god_bio", vp_g)

		# SectWindow: [Intervene]
		if watched_sect_id != "":
			ms._open_window("sect", watched_sect_id, "", null)
			await _frames(3)
			var sw: SectWindow = ms._win.window("sect") as SectWindow
			if sw != null and ms._win.is_visible_in_tree():
				var siv_btn: Control = sw.find_child("ObserverInterveneSectBtn", true, false) as Control
				if siv_btn == null or not siv_btn.is_visible_in_tree():
					_add_runtime_finding(gtag + "/SectWindow", "ObserverInterveneSectBtn missing/hidden in OBSERVER_GOD")
				_audit_tree(ms, ms._win, gtag + "/SectWindow:god", vp_g)

		# ProvinceWindow: [Weave / Qi]
		ms._open_window("provinces", str(target_prov_id), "", null)
		await _frames(3)
		var pw: ProvinceWindow = ms._win.window("provinces") as ProvinceWindow
		if pw != null and ms._win.is_visible_in_tree():
			var wqi_btn: Control = pw.find_child("ObserverWeaveQiBtn", true, false) as Control
			if wqi_btn == null or not wqi_btn.is_visible_in_tree():
				_add_runtime_finding(gtag + "/ProvinceWindow", "ObserverWeaveQiBtn missing/hidden in OBSERVER_GOD")
			_audit_tree(ms, ms._win, gtag + "/ProvinceWindow:god", vp_g)

		ms._win.close_panel()
		await _frames(2)

	# 3b. Walk ALL 5 GodModeDrawer tabs in vi AND en_PSEUDO at 1280x720 (asserting width <= 340.5 & 0 px Z2 overlap)
	for loc_drawer in ["vi", Loc.PSEUDO_LOCALE]:
		ms.loc.set_locale(loc_drawer)
		await _frames(3)
		var vp_loc: Vector2 = await _resize_and_settle(ms, RES_720)
		ms._sync_observer_chrome()
		ms._layout_observer_hud()
		await _frames(2)
		var ltag := "god_%s/1280x720" % loc_drawer
		_phase("god_%s drawer 1280x720" % loc_drawer)
		await _crawl_god_drawer_all_tabs(ms, ltag, vp_loc, npc_a, npc_b, target_place_id, watched_sect_id, true)
		ms._close_god_drawer()
		await _frames(2)
	ms.loc.set_locale("en")
	await _frames(2)

	# 4. Real button-driven possess_npc into POSSESSED_SANDBOX & 1280x720 zero-overlap arbitration (EN & VI)
	_phase("god_possessed_sandbox 1280x720")
	if drawer_ref != null:
		ms._open_god_drawer(_GodModeDrawer.TAB_INCARNATE, "npc", possess_pid)
		await _frames(2)
		var btn_poss: Button = drawer_ref.find_child("BtnPossessCultivator", true, false) as Button
		if btn_poss != null:
			btn_poss.pressed.emit()
			await _frames(2)
			var btn_confirm_poss: Button = drawer_ref.find_child("BtnConfirmCommit", true, false) as Button
			if btn_confirm_poss != null:
				btn_confirm_poss.pressed.emit()
				await _wait_ms_idle(ms)
	if ms.session.session_mode() != "POSSESSED_SANDBOX":
		_add_runtime_finding("god_possessed_boot", "Button-driven possess_npc(%s) did not enter POSSESSED_SANDBOX (mode=%s)" % [possess_pid, ms.session.session_mode()])
		return
	ms._sync_god_mode_session_bindings()
	ms._rebuild_places()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_right_rail()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	await _frames(4)

	for loc_code in ["en", "vi"]:
		ms.loc.set_locale(loc_code)
		await _frames(3)
		var vp_p: Vector2 = await _resize_and_settle(ms, RES_720)
		var ptag := "possessed_sandbox_%s/1280x720" % loc_code

		# Open Z6 (CharacterWindow) + GodModeDrawer + Z1a auto-docked pill simultaneously
		ms._open_person(npc_a, ms._map)
		await _frames(2)
		ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", npc_a)
		await _frames(2)
		ms._sync_observer_chrome()
		ms._layout_right_rail()
		ms._layout_observer_hud()
		ms._layout_bottom_toolbar()
		if not real_pause_banner.is_empty():
			ms._on_observer_auto_paused(real_pause_banner)
		await _frames(3)

		_audit_tree(ms, ms._z1, ptag + "/HUD/Z1", vp_p)
		_audit_tree(ms, ms._z2_box, ptag + "/HUD/Z2", vp_p)
		_audit_tree(ms, ms._z5, ptag + "/HUD/Z5", vp_p)
		_audit_tree(ms, ms._win, ptag + "/Z6:character", vp_p)
		_audit_tree(ms, ms._god_drawer, ptag + "/GodDrawer", vp_p)
		if ms._season_pause_banner != null and ms._season_pause_banner.is_visible_in_tree():
			_audit_tree(ms, ms._season_pause_banner, ptag + "/Z1a:pause_banner", vp_p)
		_audit_god_arbitration_overlaps(ms, ptag + "/Arbitration:character", vp_p, true)

		# Also verify WorldLegendsWindow + GodModeDrawer at 1280x720 in POSSESSED_SANDBOX
		ms._win.close_panel()
		await _frames(2)
		ms._open_world_legends_at("eras", "", ms._z1_sandbox_menu_btn)
		await _frames(3)
		ms._layout_observer_hud()
		await _frames(2)
		if ms._world_legends_win != null and ms._world_legends_win.is_visible_in_tree():
			_audit_tree(ms, ms._world_legends_win, ptag + "/Z6:world_legends", vp_p)
		_audit_god_arbitration_overlaps(ms, ptag + "/Arbitration:world_legends", vp_p, true)

		if ms._world_legends_win != null and ms._world_legends_win.visible:
			ms._world_legends_win.visible = false
		if ms._season_pause_banner != null and ms._season_pause_banner.has_method(&"hide_banner"):
			ms._season_pause_banner.call(&"hide_banner")
		ms._close_god_drawer()
		ms._win.close_panel()
		await _frames(2)

	ms.loc.set_locale("en")
	await _frames(2)


func _find_all_active_travelers(session: GameSession) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if session == null or session.db == null:
		return out
	var player_id: String = str(session.player.id) if session.player != null else ""
	var people_tbl: Dictionary = session.db.table_view("people")
	for raw_pid in people_tbl:
		var raw_p: Variant = people_tbl[raw_pid]
		if not (raw_p is Dictionary):
			continue
		var rec: Dictionary = raw_p as Dictionary
		if not bool(rec.get("alive", false)) or bool(rec.get("is_beast", false)) or bool(rec.get("is_player", false)):
			continue
		var pid: String = raw_pid if raw_pid is String else str(rec.get("id", raw_pid))
		if pid == "" or (player_id != "" and pid == player_id):
			continue
		var agent_v: Variant = rec.get("agent", null)
		if not (agent_v is Dictionary):
			continue
		var travel_v: Variant = (agent_v as Dictionary).get("travel", null)
		if not (travel_v is Dictionary):
			continue
		var dest_id: String = str((travel_v as Dictionary).get("dest_id", "")).strip_edges()
		if dest_id == "":
			continue
		out.append({
			"pid": pid,
			"rec": rec,
			"dest_id": dest_id,
			"realm_index": int(rec.get("realm_index", 0)),
			"eta_seasons": int((travel_v as Dictionary).get("eta_seasons", 1)),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = int(a.get("realm_index", 0))
		var rb: int = int(b.get("realm_index", 0))
		if ra != rb:
			return ra > rb
		return str(a.get("pid", "")) < str(b.get("pid", ""))
	)
	return out


func _find_province_with_incoming_travelers(session: GameSession) -> Dictionary:
	if session == null or session.db == null:
		return {"province_id": 0, "place_id": "", "count": 0}
	var dest_counts: Dictionary = {}
	for entry in _find_all_active_travelers(session):
		var did: String = str(entry.get("dest_id", "")).strip_edges()
		if did != "":
			dest_counts[did] = int(dest_counts.get(did, 0)) + 1
	var best_prov: int = 0
	var best_place: String = ""
	var best_count: int = 0
	for prov_v in GameQuery.provinces(session):
		if not (prov_v is Dictionary):
			continue
		var prov_id: int = int((prov_v as Dictionary).get("id", 0))
		if prov_id <= 0:
			continue
		var pv: Dictionary = GameQuery.province(session, prov_id)
		var pids_map: Dictionary = Dictionary(pv.get("place_ids", {}))
		var prov_total: int = 0
		var hit_place: String = ""
		for raw_pl_id in pids_map.values():
			var pl_id: String = str(raw_pl_id).strip_edges()
			if pl_id == "" or not dest_counts.has(pl_id):
				continue
			var inc: Dictionary = GameQuery.incoming_travelers(session, pl_id)
			var cnt: int = Array(inc.get("travelers", [])).size()
			if cnt > 0:
				prov_total += cnt
				if hit_place == "":
					hit_place = pl_id
		if prov_total > best_count:
			best_count = prov_total
			best_prov = prov_id
			best_place = hit_place
	return {"province_id": best_prov, "place_id": best_place, "count": best_count}


func _audit_cluster_picker_popup(ms: Control, pop: PopupPanel, ctx: String, main_vp: Vector2) -> void:
	if pop == null or not is_instance_valid(pop):
		_add_runtime_finding(ctx, "TravelerClusterPickerPopup is null/invalid")
		return
	if not pop.visible:
		_add_runtime_finding(ctx, "TravelerClusterPickerPopup did not become visible")
		return
	var pop_rect := Rect2(Vector2(pop.position), Vector2(pop.size))
	if pop_rect.size.x <= 0.5 or pop_rect.size.y <= 0.5:
		_add_layout_finding(ctx, pop.name, "cluster_popup_zero_size", "rect=%s" % str(pop_rect))
		return
	if (
		pop_rect.position.x < -2.0
		or pop_rect.position.y < -2.0
		or pop_rect.end.x > main_vp.x + 2.0
		or pop_rect.end.y > main_vp.y + 2.0
	):
		_add_layout_finding(ctx, pop.name, "cluster_popup_viewport_overflow", "rect=%s vp=%s" % [str(pop_rect), str(main_vp)])
	var inner_root: Node = pop.get_node_or_null("ClusterPickerRoot")
	if inner_root == null:
		inner_root = pop
	_audit_tree(ms, inner_root, ctx, Vector2(pop.size))


func _crawl_npc_agency_ui(
	ms: Control,
	run_obs: bool = true,
	run_mortal: bool = true,
	obs_snap_slot: String = "",
	mortal_snap_slot: String = ""
) -> void:
	# Clean state & start/reuse a real Observer Mode session on a live world
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	if ms.has_method(&"_close_god_drawer"):
		ms._close_god_drawer()
	if ms._world_legends_win != null and ms._world_legends_win.visible:
		ms._world_legends_win.visible = false
	if ms._season_pause_banner != null and ms._season_pause_banner.has_method(&"hide_banner"):
		ms._season_pause_banner.call(&"hide_banner")
	if ms._map != null and ms._map.has_method(&"close_traveler_cluster_picker"):
		ms._map.call(&"close_traveler_cluster_picker")
	await _frames(2)

	if run_obs:
		await _crawl_npc_agency_obs_body(ms, obs_snap_slot)
	if run_mortal:
		await _crawl_npc_agency_mortal_body(ms, mortal_snap_slot)


func _crawl_npc_agency_obs_body(ms: Control, obs_snap_slot: String) -> void:
	var waited: int = 0
	var have_clean_obs: bool = (
		_suite in ["npc_agency", "npc_agency_obs"]
		and ms.session != null
		and ms.session.is_observer_mode()
		and not ms.session.is_sandbox_mode()
	)
	if not have_clean_obs:
		var loaded_obs: bool = false
		if obs_snap_slot != "":
			loaded_obs = await _load_snapshot_slot(ms, obs_snap_slot)
			ms._reap_shutdown_jobs(true)
			await _frames(3)
		if not (loaded_obs and ms.session != null and ms.session.is_observer_mode() and not ms.session.is_sandbox_mode()):
			ms._on_new_game_requested({"start_mode": "observer", "seed": SEED_VALUE})
			waited = 0
			while (ms._job.is_running() or ms.session == null or not ms.session.is_observer_mode()) and waited < 3600:
				await _frames(1)
				waited += 1
			ms._reap_shutdown_jobs(true)
			await _frames(4)
	if ms.session == null or not ms.session.is_observer_mode():
		_add_runtime_finding("npc_agency_boot", "Failed to boot real Observer Mode session for Phase 8")
		return

	# Watch notable living cultivators, then advance 4-8 real observer seasons so S8.3 NPCs travel across the continent
	var notable: Array[Dictionary] = _pick_observer_notable_npcs(ms.session, 16)
	for idx in mini(6, notable.size()):
		var npid: String = str(notable[idx].get("id", ""))
		if npid != "":
			ms.session.observer_set_watch("npc", npid, true, 2 if idx < 3 else 1)

	var active_travelers: Array[Dictionary] = []
	for step_i in 8:
		ms.session.observer_step("1x", {}, {})
		if step_i >= 3:
			active_travelers = _find_all_active_travelers(ms.session)
			if active_travelers.size() >= 6:
				break
	if active_travelers.is_empty():
		for _extra in 6:
			ms.session.observer_step("1x", {}, {})
			active_travelers = _find_all_active_travelers(ms.session)
			if not active_travelers.is_empty():
				break
	if active_travelers.is_empty():
		_add_runtime_finding("npc_agency_sim", "No active S8.3 traveling NPCs found after advancing observer seasons")
		return

	# Watch up to 4 real actively traveling NPCs so 'watched' filter is richly populated too
	for ti in mini(4, active_travelers.size()):
		var tpid: String = str(active_travelers[ti].get("pid", ""))
		if tpid != "":
			ms.session.observer_set_watch("npc", tpid, true, 2)

	ms._map.zoom_fit()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	ms._refresh_map_traveler_overlay()
	await _frames(3)

	# 8.1 Cycle MapTravelersFilterBtn across watched, arc_leads, elites, off in Observer Mode (en, vi, en_PSEUDO) at 1280x720
	_phase("npc_agency_z4_filters 1280x720")
	var filter_btn: Button = ms._travelers_button
	if filter_btn == null or not is_instance_valid(filter_btn):
		_add_runtime_finding("npc_agency/MapTravelersFilterBtn", "MapTravelersFilterBtn is missing on MapScreen")
	else:
		for loc_code in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(loc_code)
			await _frames(3)
			var vp_720: Vector2 = await _resize_and_settle(ms, RES_720)
			ms._sync_observer_chrome()
			ms._layout_observer_hud()
			ms._layout_bottom_toolbar()
			await _frames(2)
			var ltag := "npc_agency_%s/1280x720" % loc_code

			# Start from "off" then click MapTravelersFilterBtn 4 times to cover watched -> arc_leads -> elites -> off
			ms._set_map_traveler_filter("off")
			await _frames(2)
			for expected_f in ["watched", "arc_leads", "elites", "off"]:
				filter_btn.pressed.emit()
				await _frames(2)
				var got_f: String = ms._current_map_traveler_filter()
				if got_f != expected_f:
					_add_runtime_finding(
						ltag + "/MapTravelersFilterBtn",
						"Filter cycle mismatch: expected=%s got=%s" % [expected_f, got_f]
					)
				_audit_tree(ms, ms._z4, ltag + "/Z4:travelers:" + expected_f, vp_720)
				_audit_bar_sibling_overlaps(ms._z4_controls_row, ltag + "/Z4Row:travelers:" + expected_f)
				_audit_observer_hud_overlaps(ms, ltag + "/HUD/Overlaps:travelers:" + expected_f)

		ms.loc.set_locale("en")
		await _frames(2)

	# 8.2 Traveler Cluster Picker Popover: open on multi-member cluster, audit 0 findings, close via Esc Step 7
	_phase("npc_agency_cluster_picker 1280x720")
	var vp_obs: Vector2 = await _resize_and_settle(ms, RES_720)
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	await _frames(2)

	var multi_cluster_idx: int = -1
	var used_converged_overlay: bool = false
	for try_f in ["elites", "watched", "arc_leads"]:
		ms._set_map_traveler_filter(try_f)
		await _frames(2)
		for ci in ms._map._traveler_clusters.size():
			var cl: Dictionary = ms._map._traveler_clusters[ci] as Dictionary
			if int(cl.get("count", 0)) >= 2:
				multi_cluster_idx = ci
				break
		if multi_cluster_idx >= 0:
			break

	if multi_cluster_idx < 0:
		# Build a view-layer converged cluster from real live traveler DTOs (zero DB mutation) when headless pop doesn't collide
		var live_rows: Array = []
		for f_try in ["elites", "watched", "arc_leads"]:
			var q_res: Dictionary = GameQuery.active_travelers(ms.session, f_try)
			for r_v in Array(q_res.get("travelers", [])):
				if r_v is Dictionary:
					var dup_r: Dictionary = (r_v as Dictionary).duplicate(true)
					var already: bool = false
					for ex in live_rows:
						if str((ex as Dictionary).get("pid", "")) == str(dup_r.get("pid", "")):
							already = true
							break
					if not already:
						live_rows.append(dup_r)
		if live_rows.size() >= 2:
			var anchor_pos: Variant = (live_rows[0] as Dictionary).get("step_pos", Vector2(20, 20))
			var anchor_step: String = str((live_rows[0] as Dictionary).get("route_step_id", ""))
			for ci in mini(3, live_rows.size()):
				(live_rows[ci] as Dictionary)["step_pos"] = anchor_pos
				(live_rows[ci] as Dictionary)["route_step_id"] = anchor_step
			ms._map.set_travelers(live_rows, "elites", false)
			used_converged_overlay = true
			await _frames(2)
			for ci2 in ms._map._traveler_clusters.size():
				var cl2: Dictionary = ms._map._traveler_clusters[ci2] as Dictionary
				if int(cl2.get("count", 0)) >= 2:
					multi_cluster_idx = ci2
					break

	if multi_cluster_idx < 0:
		_add_runtime_finding("npc_agency/ClusterPicker", "Could not obtain a multi-member traveler cluster on live world")
	else:
		for cl_loc in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(cl_loc)
			await _frames(2)
			var opened_cp: bool = ms._map.open_traveler_cluster_picker_for_index(multi_cluster_idx)
			await _frames(3)
			var cp_ctx := "npc_agency_%s/1280x720/ClusterPicker" % cl_loc
			if not opened_cp or not ms._map.is_traveler_cluster_picker_open():
				_add_runtime_finding(cp_ctx, "open_traveler_cluster_picker_for_index(%d) failed to open popover" % multi_cluster_idx)
			else:
				_audit_cluster_picker_popup(ms, ms._map._traveler_cluster_popup, cp_ctx, vp_obs)
				# Close via Esc Step 7 ladder on MapScreen
				var esc_pick: String = ms.pick_observer_escape_action({
					"text_input_active": false,
					"modal_open": false,
					"tooltip_open": false,
					"running_multi": false,
					"drawer_open": false,
					"z7_non_blocking_open": false,
					"pause_banner_open": false,
					"watchlist_open": false,
					"traveler_cluster_picker_open": true,
					"card_blocking": false,
					"observer_clock_running": false,
					"z6_focused": false,
					"z6_open": false,
				})
				if esc_pick != "close_traveler_cluster_picker":
					_add_runtime_finding(cp_ctx, "Esc Step 7 expected close_traveler_cluster_picker, got %s" % esc_pick)
				ms._on_escape(null)
				await _frames(2)
				if ms._map.is_traveler_cluster_picker_open():
					_add_runtime_finding(cp_ctx, "Esc Step 7 did not close TravelerClusterPickerPopup")
					ms._map.close_traveler_cluster_picker()
					await _frames(1)
		ms.loc.set_locale("en")
		await _frames(2)

	if used_converged_overlay:
		ms._refresh_map_traveler_overlay()
		await _frames(2)

	# 8.3 ProvinceWindow on a place with real Incoming Travelers (N) -> audit collapsible section & row wrapping
	_phase("npc_agency_province_incoming 1280x720")
	var inc_info: Dictionary = _find_province_with_incoming_travelers(ms.session)
	var inc_prov_id: int = int(inc_info.get("province_id", 0))
	if inc_prov_id <= 0:
		_add_runtime_finding("npc_agency/ProvinceIncoming", "No province with real Incoming Travelers found on live world")
	else:
		for p_loc in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(p_loc)
			await _frames(2)
			var vp_p: Vector2 = await _resize_and_settle(ms, RES_720)
			var ptag := "npc_agency_%s/1280x720/ProvinceIncoming" % p_loc
			ms._open_window("provinces", str(inc_prov_id), "places", null)
			await _frames(3)
			var pw: ProvinceWindow = ms._win.window("provinces") as ProvinceWindow
			if pw == null or not ms._win.is_visible_in_tree():
				_add_runtime_finding(ptag, "ProvinceWindow failed to open for province_id=%d" % inc_prov_id)
			else:
				pw.jump_to("places")
				await _frames(2)
				var inc_card: Control = pw.find_child("IncomingTravelersCard", true, false) as Control
				var inc_toggle: Button = pw.find_child("IncomingTravelersToggleBtn", true, false) as Button
				var inc_rows: Array[Node] = pw.find_children("IncomingTravelerRow_*", "", true, false)
				if inc_card == null or not inc_card.is_visible_in_tree():
					_add_runtime_finding(ptag, "IncomingTravelersCard missing/hidden for province_id=%d" % inc_prov_id)
				if inc_toggle == null or not inc_toggle.is_visible_in_tree():
					_add_runtime_finding(ptag, "IncomingTravelersToggleBtn missing/hidden")
				if inc_rows.is_empty():
					_add_runtime_finding(ptag, "IncomingTravelersCard has 0 IncomingTravelerRow_* despite count=%d" % int(inc_info.get("count", 0)))
				_audit_tree(ms, ms._win, ptag + ":expanded", vp_p)
				if inc_toggle != null and inc_toggle.is_visible_in_tree():
					inc_toggle.pressed.emit()
					await _frames(2)
					_audit_tree(ms, ms._win, ptag + ":collapsed", vp_p)
					var toggle_after: Button = pw.find_child("IncomingTravelersToggleBtn", true, false) as Button
					if toggle_after != null:
						toggle_after.pressed.emit()
						await _frames(2)
		ms._win.close_panel()
		ms.loc.set_locale("en")
		await _frames(2)

	# 8.4 CharacterWindow Biography on active traveling NPC in Observer Mode (omniscient Current Ambition & Route inset)
	_phase("npc_agency_char_observer 1280x720")
	var travel_pid: String = str(active_travelers[0].get("pid", ""))
	if travel_pid == "":
		_add_runtime_finding("npc_agency/ObserverCharAmbition", "No traveling NPC pid available")
	else:
		for c_loc in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(c_loc)
			await _frames(2)
			var vp_c: Vector2 = await _resize_and_settle(ms, RES_720)
			var ctag := "npc_agency_%s/1280x720/ObserverCharAmbition" % c_loc
			ms._open_person(travel_pid, ms._map)
			await _frames(3)
			var cw: CharacterWindow = ms._win.window("character") as CharacterWindow
			if cw == null or not ms._win.is_visible_in_tree():
				_add_runtime_finding(ctag, "CharacterWindow failed to open for traveling npc=%s" % travel_pid)
			else:
				cw.open_tab("biography")
				await _frames(2)
				for req_node in [
					"AmbitionRouteInset",
					"AmbitionProminenceBadge",
					"AmbitionGoalLabel",
					"AmbitionRouteLabel",
					"AmbitionLocateBtn",
				]:
					var rn: Control = cw.find_child(req_node, true, false) as Control
					if rn == null or not rn.is_visible_in_tree():
						_add_runtime_finding(ctag, "Missing/hidden '%s' on traveling NPC %s in Observer Mode" % [req_node, travel_pid])
				_audit_tree(ms, ms._win, ctag, vp_c)
		ms._win.close_panel()
		ms.loc.set_locale("en")
		await _frames(2)

	# 8.4b 1920x1080 Phase 8 verification pass: MapTravelersFilterBtn, ClusterPicker, ProvinceIncoming (expanded + collapsed), AmbitionRouteInset
	_phase("npc_agency_1080p 1920x1080")
	var vp_1080: Vector2 = await _resize_and_settle(ms, RES_1080)
	ms._map.zoom_fit()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	ms._refresh_map_traveler_overlay()
	await _frames(3)

	if filter_btn != null and is_instance_valid(filter_btn):
		for loc_1080 in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(loc_1080)
			await _frames(3)
			vp_1080 = await _resize_and_settle(ms, RES_1080)
			ms._sync_observer_chrome()
			ms._layout_observer_hud()
			ms._layout_bottom_toolbar()
			await _frames(2)
			var ltag_1080 := "npc_agency_%s/1920x1080" % loc_1080
			ms._set_map_traveler_filter("off")
			await _frames(2)
			for expected_f1080 in ["watched", "arc_leads", "elites", "off"]:
				filter_btn.pressed.emit()
				await _frames(2)
				var got_f1080: String = ms._current_map_traveler_filter()
				if got_f1080 != expected_f1080:
					_add_runtime_finding(
						ltag_1080 + "/MapTravelersFilterBtn",
						"Filter cycle mismatch at 1080p: expected=%s got=%s" % [expected_f1080, got_f1080]
					)
				_audit_tree(ms, ms._z4, ltag_1080 + "/Z4:travelers:" + expected_f1080, vp_1080)
				_audit_bar_sibling_overlaps(ms._z4_controls_row, ltag_1080 + "/Z4Row:travelers:" + expected_f1080)
				_audit_observer_hud_overlaps(ms, ltag_1080 + "/HUD/Overlaps:travelers:" + expected_f1080)
		ms.loc.set_locale("en")
		await _frames(2)

	# 1080p ClusterPicker pass (en, vi, en_PSEUDO)
	var multi_cluster_1080: int = -1
	var used_conv_1080: bool = false
	for try_f1080 in ["elites", "watched", "arc_leads"]:
		ms._set_map_traveler_filter(try_f1080)
		await _frames(2)
		for ci1080 in ms._map._traveler_clusters.size():
			var cl1080: Dictionary = ms._map._traveler_clusters[ci1080] as Dictionary
			if int(cl1080.get("count", 0)) >= 2:
				multi_cluster_1080 = ci1080
				break
		if multi_cluster_1080 >= 0:
			break
	if multi_cluster_1080 < 0:
		var live_rows_1080: Array = []
		for f_try1080 in ["elites", "watched", "arc_leads"]:
			var q_res1080: Dictionary = GameQuery.active_travelers(ms.session, f_try1080)
			for r_v1080 in Array(q_res1080.get("travelers", [])):
				if r_v1080 is Dictionary:
					var dup_r1080: Dictionary = (r_v1080 as Dictionary).duplicate(true)
					var already1080: bool = false
					for ex1080 in live_rows_1080:
						if str((ex1080 as Dictionary).get("pid", "")) == str(dup_r1080.get("pid", "")):
							already1080 = true
							break
					if not already1080:
						live_rows_1080.append(dup_r1080)
		if live_rows_1080.size() >= 2:
			var anchor_pos1080: Variant = (live_rows_1080[0] as Dictionary).get("step_pos", Vector2(20, 20))
			var anchor_step1080: String = str((live_rows_1080[0] as Dictionary).get("route_step_id", ""))
			for ci_c1080 in mini(3, live_rows_1080.size()):
				(live_rows_1080[ci_c1080] as Dictionary)["step_pos"] = anchor_pos1080
				(live_rows_1080[ci_c1080] as Dictionary)["route_step_id"] = anchor_step1080
			ms._map.set_travelers(live_rows_1080, "elites", false)
			used_conv_1080 = true
			await _frames(2)
			for ci2_1080 in ms._map._traveler_clusters.size():
				var cl2_1080: Dictionary = ms._map._traveler_clusters[ci2_1080] as Dictionary
				if int(cl2_1080.get("count", 0)) >= 2:
					multi_cluster_1080 = ci2_1080
					break
	if multi_cluster_1080 < 0:
		_add_runtime_finding("npc_agency/1920x1080/ClusterPicker", "Could not obtain a multi-member traveler cluster at 1920x1080")
	else:
		for cl_loc1080 in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(cl_loc1080)
			await _frames(2)
			var opened_cp1080: bool = ms._map.open_traveler_cluster_picker_for_index(multi_cluster_1080)
			await _frames(3)
			var cp_ctx1080 := "npc_agency_%s/1920x1080/ClusterPicker" % cl_loc1080
			if not opened_cp1080 or not ms._map.is_traveler_cluster_picker_open():
				_add_runtime_finding(cp_ctx1080, "open_traveler_cluster_picker_for_index(%d) failed at 1080p" % multi_cluster_1080)
			else:
				_audit_cluster_picker_popup(ms, ms._map._traveler_cluster_popup, cp_ctx1080, vp_1080)
				ms._on_escape(null)
				await _frames(2)
				if ms._map.is_traveler_cluster_picker_open():
					_add_runtime_finding(cp_ctx1080, "Esc Step 7 did not close TravelerClusterPickerPopup at 1080p")
					ms._map.close_traveler_cluster_picker()
					await _frames(1)
		ms.loc.set_locale("en")
		await _frames(2)
	if used_conv_1080:
		ms._refresh_map_traveler_overlay()
		await _frames(2)

	# 1080p ProvinceIncoming (expanded + collapsed) pass
	if inc_prov_id > 0:
		for p_loc1080 in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(p_loc1080)
			await _frames(2)
			vp_1080 = await _resize_and_settle(ms, RES_1080)
			var ptag1080 := "npc_agency_%s/1920x1080/ProvinceIncoming" % p_loc1080
			ms._open_window("provinces", str(inc_prov_id), "places", null)
			await _frames(3)
			var pw1080: ProvinceWindow = ms._win.window("provinces") as ProvinceWindow
			if pw1080 == null or not ms._win.is_visible_in_tree():
				_add_runtime_finding(ptag1080, "ProvinceWindow failed to open at 1080p for province_id=%d" % inc_prov_id)
			else:
				pw1080.jump_to("places")
				await _frames(2)
				var inc_card1080: Control = pw1080.find_child("IncomingTravelersCard", true, false) as Control
				var inc_toggle1080: Button = pw1080.find_child("IncomingTravelersToggleBtn", true, false) as Button
				var inc_rows1080: Array[Node] = pw1080.find_children("IncomingTravelerRow_*", "", true, false)
				if inc_card1080 == null or not inc_card1080.is_visible_in_tree():
					_add_runtime_finding(ptag1080, "IncomingTravelersCard missing/hidden at 1080p for province_id=%d" % inc_prov_id)
				if inc_toggle1080 == null or not inc_toggle1080.is_visible_in_tree():
					_add_runtime_finding(ptag1080, "IncomingTravelersToggleBtn missing/hidden at 1080p")
				if inc_rows1080.is_empty():
					_add_runtime_finding(ptag1080, "IncomingTravelersCard has 0 rows at 1080p")
				_audit_tree(ms, ms._win, ptag1080 + ":expanded", vp_1080)
				if inc_toggle1080 != null and inc_toggle1080.is_visible_in_tree():
					inc_toggle1080.pressed.emit()
					await _frames(2)
					_audit_tree(ms, ms._win, ptag1080 + ":collapsed", vp_1080)
					var toggle_after1080: Button = pw1080.find_child("IncomingTravelersToggleBtn", true, false) as Button
					if toggle_after1080 != null:
						toggle_after1080.pressed.emit()
						await _frames(2)
		ms._win.close_panel()
		ms.loc.set_locale("en")
		await _frames(2)

	# 1080p AmbitionRouteInset pass
	if travel_pid != "":
		for c_loc1080 in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(c_loc1080)
			await _frames(2)
			vp_1080 = await _resize_and_settle(ms, RES_1080)
			var ctag1080 := "npc_agency_%s/1920x1080/ObserverCharAmbition" % c_loc1080
			ms._open_person(travel_pid, ms._map)
			await _frames(3)
			var cw1080: CharacterWindow = ms._win.window("character") as CharacterWindow
			if cw1080 == null or not ms._win.is_visible_in_tree():
				_add_runtime_finding(ctag1080, "CharacterWindow failed to open at 1080p for traveling npc=%s" % travel_pid)
			else:
				cw1080.open_tab("biography")
				await _frames(2)
				for req_node1080 in [
					"AmbitionRouteInset",
					"AmbitionProminenceBadge",
					"AmbitionGoalLabel",
					"AmbitionRouteLabel",
					"AmbitionLocateBtn",
				]:
					var rn1080: Control = cw1080.find_child(req_node1080, true, false) as Control
					if rn1080 == null or not rn1080.is_visible_in_tree():
						_add_runtime_finding(ctag1080, "Missing/hidden '%s' on traveling NPC %s at 1080p" % [req_node1080, travel_pid])
				_audit_tree(ms, ms._win, ctag1080, vp_1080)
		ms._win.close_panel()
		ms.loc.set_locale("en")
		await _frames(2)

	# 8.5 CharacterWindow Biography in Mortal Play on a stranger (attitude < 30 -> veiled ui.char.ambition_veiled, 0 leak)
func _crawl_npc_agency_mortal_body(ms: Control, mortal_snap_slot: String) -> void:
	_phase("npc_agency_char_mortal_veiled 1280x720")
	var have_clean_mortal: bool = (
		_suite == "npc_agency_mortal"
		and ms.session != null
		and not ms.session.is_observer_mode()
	)
	if not have_clean_mortal:
		var loaded_mortal: bool = false
		if mortal_snap_slot != "":
			loaded_mortal = await _load_snapshot_slot(ms, mortal_snap_slot)
			ms._reap_shutdown_jobs(true)
			await _frames(3)
		if not (loaded_mortal and ms.session != null and not ms.session.is_observer_mode()):
			ms._on_new_game_requested({"start_mode": "mortal", "seed": SEED_VALUE})
			var waited: int = 0
			while (ms._job.is_running() or ms.session == null or ms.session.is_observer_mode()) and waited < 3600:
				await _frames(1)
				waited += 1
			ms._reap_shutdown_jobs(true)
			await _frames(4)
	await _dismiss_startup_modals(ms)
	if ms.session == null or ms.session.is_observer_mode():
		_add_runtime_finding("npc_agency/MortalVeiled", "Failed to boot Mortal Play session for Phase 8.5")
		return

	# Advance 3 mortal seasons so S8.3 NPCs are actively traveling in Mortal Play too
	for _mturn in 3:
		ms.turn.choose_cultivate()
		var tr_res: Dictionary = ms.turn.end_turn()
		ms.turn.after_turn(tr_res, str(GameQuery.player(ms.session).get("location_id", "")))
		if ms.session.has_pending_event():
			var ev_d: Dictionary = GameQuery.pending_event(ms.session)
			var choices_a: Array = Array(ev_d.get("choices", []))
			var pick_i: int = 0
			for ci_m in choices_a.size():
				if bool(Advisor.choice_odds(ms.session, ci_m).get("ok", false)):
					pick_i = ci_m
					break
			ms.session.run(ms.session.choose.bind(pick_i))
		if ms.session.has_pending_mercy():
			ms.session.run(ms.session.mercy.bind(0))
	ms._refresh()
	await _frames(3)
	await _dismiss_startup_modals(ms)

	# Pick a stranger with attitude < 30 and veiled agency (preferring an actively traveling stranger)
	var stranger_pid: String = ""
	var stranger_traveling: bool = false
	for cand in _find_all_active_travelers(ms.session):
		var crec: Dictionary = cand.get("rec", {}) as Dictionary
		if int(crec.get("attitude", 0)) < 30:
			var cvis: Dictionary = GameQuery._can_see_npc_agency(ms.session, crec)
			if not bool(cvis.get("visible", true)):
				stranger_pid = str(cand.get("pid", ""))
				stranger_traveling = true
				break
	if stranger_pid == "":
		for raw_p in ms.session.db.living_raw():
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
				continue
			var pid_m: String = str(p.get("id", "")).strip_edges()
			if pid_m == "" or (ms.session.player != null and pid_m == str(ms.session.player.id)):
				continue
			if int(p.get("attitude", 0)) < 30 and not bool(GameQuery._can_see_npc_agency(ms.session, p).get("visible", true)):
				stranger_pid = pid_m
				break

	if stranger_pid == "":
		_add_runtime_finding("npc_agency/MortalVeiled", "No stranger NPC (attitude < 30, veiled agency) found in Mortal Play")
	else:
		for m_loc in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(m_loc)
			await _frames(2)
			var vp_m: Vector2 = await _resize_and_settle(ms, RES_720)
			var mtag := "npc_agency_%s/1280x720/MortalCharVeiled" % m_loc
			ms._open_person(stranger_pid, ms._map)
			await _frames(3)
			var cw_m: CharacterWindow = ms._win.window("character") as CharacterWindow
			if cw_m == null or not ms._win.is_visible_in_tree():
				_add_runtime_finding(mtag, "CharacterWindow failed to open for stranger=%s" % stranger_pid)
			else:
				cw_m.open_tab("biography")
				await _frames(2)
				var inset_m: Control = cw_m.find_child("AmbitionRouteInset", true, false) as Control
				var veiled_m: RichTextLabel = cw_m.find_child("AmbitionVeiledLabel", true, false) as RichTextLabel
				if inset_m == null or not inset_m.is_visible_in_tree():
					_add_runtime_finding(mtag, "AmbitionRouteInset missing/hidden on Mortal stranger %s" % stranger_pid)
				if veiled_m == null or not veiled_m.is_visible_in_tree():
					_add_runtime_finding(mtag, "AmbitionVeiledLabel missing/hidden on Mortal stranger %s (traveling=%s)" % [stranger_pid, str(stranger_traveling)])
				else:
					var expected_v: String = ms.loc.t("ui.char.ambition_veiled")
					var actual_v: String = veiled_m.get_parsed_text().strip_edges()
					if actual_v != expected_v.strip_edges():
						_add_runtime_finding(mtag, "AmbitionVeiledLabel text mismatch: expected='%s' got='%s'" % [expected_v, actual_v])
				for forbidden_n in ["AmbitionGoalLabel", "AmbitionRouteLabel", "AmbitionProminenceBadge", "AmbitionLocateBtn", "AmbitionFollowBtn"]:
					var fn_ctl: Control = cw_m.find_child(forbidden_n, true, false) as Control
					if fn_ctl != null and fn_ctl.is_visible_in_tree():
						_add_runtime_finding(mtag, "Mortal redaction leak: '%s' visible for stranger %s" % [forbidden_n, stranger_pid])
				_audit_tree(ms, ms._win, mtag, vp_m)
		ms._win.close_panel()
		ms.loc.set_locale("en")
		await _frames(2)


func _find_eligible_arc_actors(session: GameSession, family: String) -> Dictionary:
	if session == null or session.db == null:
		return {"primary": "", "secondary": "", "ok": false}
	var cands: Array[Dictionary] = _pick_observer_notable_npcs(session, 48)
	# Also include additional living non-beast NPCs if top notables are all claimed
	var seen_ids: Dictionary = {}
	for c in cands:
		seen_ids[str(c.get("id", ""))] = true
	for raw_p in session.db.living_raw():
		if cands.size() >= 140:
			break
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var pid: String = str(p.get("id", "")).strip_edges()
		if pid == "" or seen_ids.has(pid):
			continue
		seen_ids[pid] = true
		cands.append(p)
	for c in cands:
		var pid: String = str(c.get("id", "")).strip_edges()
		if pid == "":
			continue
		var pv: Dictionary = GameQuery.god_mode_preview(session, "trigger_arc", {"target_id": pid, "family": family})
		if bool(pv.get("ok", false)):
			var sec_id: String = ""
			for c2 in cands:
				var pid2: String = str(c2.get("id", "")).strip_edges()
				if pid2 == "" or pid2 == pid:
					continue
				var pv2: Dictionary = GameQuery.god_mode_preview(
					session,
					"trigger_arc",
					{"target_id": pid, "family": family, "secondary_id": pid2, "lead_b": pid2}
				)
				if bool(pv2.get("ok", false)):
					sec_id = pid2
					break
			return {"primary": pid, "secondary": sec_id, "ok": true}
	var fallback_a: String = str(cands[0].get("id", "")) if cands.size() >= 1 else ""
	var fallback_b: String = str(cands[1].get("id", "")) if cands.size() >= 2 else ""
	return {"primary": fallback_a, "secondary": fallback_b, "ok": false}


func _crawl_emergent_arcs(ms: Control, run_obs: bool = true, run_mortal: bool = true) -> void:
	# Clean slate & boot live Observer Mode world on Seed 11 (Y1200 bootstrapped emergent arcs)
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	if ms.has_method(&"_close_god_drawer"):
		ms._close_god_drawer()
	if ms._observer_watchlist_popover != null and ms._observer_watchlist_popover is Popup:
		(ms._observer_watchlist_popover as Popup).hide()
	if ms._world_legends_win != null and ms._world_legends_win.visible:
		ms._world_legends_win.visible = false
	if ms._season_pause_banner != null and ms._season_pause_banner.has_method(&"hide_banner"):
		ms._season_pause_banner.call(&"hide_banner")
	if ms._map != null and ms._map.has_method(&"close_traveler_cluster_picker"):
		ms._map.call(&"close_traveler_cluster_picker")
	await _frames(2)

	if run_obs:
		await _crawl_emergent_arcs_obs_body(ms)
	if run_mortal:
		await _crawl_emergent_arcs_mortal_body(ms)


func _crawl_emergent_arcs_obs_body(ms: Control) -> void:
	const ARC_SEED := 11
	var have_clean_obs: bool = (
		_suite in ["emergent_arcs", "emergent_arcs_obs"]
		and ms.session != null
		and ms.session.is_observer_mode()
		and not ms.session.is_sandbox_mode()
		and ms.session.seed_value == ARC_SEED
	)
	if not have_clean_obs:
		ms._on_new_game_requested({"start_mode": "observer", "seed": ARC_SEED})
		var waited: int = 0
		while (ms._job.is_running() or ms.session == null or not ms.session.is_observer_mode()) and waited < 3600:
			await _frames(1)
			waited += 1
		ms._reap_shutdown_jobs(true)
		await _frames(4)
	if ms.session == null or not ms.session.is_observer_mode():
		_add_runtime_finding("emergent_arcs_boot", "Failed to boot Observer Mode session (seed=%d) for Phase 9" % ARC_SEED)
		return

	var boot_arcs: Dictionary = GameQuery.active_arcs(ms.session, {"page_size": 0, "loc": ms.loc})
	var boot_total: int = int(boot_arcs.get("total_all", Array(boot_arcs.get("rows", [])).size()))
	if boot_total <= 0:
		_add_runtime_finding("emergent_arcs_boot", "Seed %d Y1200 Observer world has 0 bootstrapped active arcs" % ARC_SEED)
		return

	# Tick 4 real seasons so arc stage advances, climaxes, and arc_leads travelers populate
	for _si in 4:
		ms.session.observer_step("1x", {}, {})

	var live_arcs: Dictionary = GameQuery.active_arcs(ms.session, {"page_size": 0, "loc": ms.loc})
	var live_rows: Array = Array(live_arcs.get("rows", []))
	var live_total: int = int(live_arcs.get("total_all", live_rows.size()))
	_emergent_arcs_live_total = live_total
	if live_rows.is_empty():
		_add_runtime_finding("emergent_arcs_sim", "Active arcs became empty after ticking 4 seasons on seed %d" % ARC_SEED)
		return

	var sample_search_term: String = ""
	var first_arc_id: String = ""
	for raw_r in live_rows:
		if not (raw_r is Dictionary):
			continue
		var rd: Dictionary = raw_r as Dictionary
		if first_arc_id == "":
			first_arc_id = str(rd.get("arc_id", rd.get("id", ""))).strip_edges()
		if sample_search_term == "":
			var pl_nm: String = str(rd.get("place_name", "")).strip_edges()
			if pl_nm != "":
				sample_search_term = pl_nm
			else:
				var parts_a: Array = Array(rd.get("participants", []))
				if not parts_a.is_empty() and parts_a[0] is Dictionary:
					sample_search_term = str((parts_a[0] as Dictionary).get("name", "")).strip_edges()
		if first_arc_id != "" and sample_search_term != "":
			break

	ms._map.zoom_fit()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	ms._refresh_map_traveler_overlay()
	await _frames(3)

	# 9.1 WorldLegendsWindow Tab 5 ("arcs" — Live Dramas) across 1280x720 & 1920x1080 (en, vi, en_PSEUDO)
	_phase("emergent_arcs_legends_tab5")
	var bv_fam_idx: int = WorldLegendsWindow.ARC_FAMILIES.find("blood_vendetta") + 1
	var legends_watch_tested: bool = false
	for res_leg in [RES_720, RES_1080]:
		for loc_leg in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(loc_leg)
			await _frames(2)
			var vp_l: Vector2 = await _resize_and_settle(ms, res_leg)
			ms._sync_observer_chrome()
			ms._layout_observer_hud()
			ms._layout_bottom_toolbar()
			await _frames(2)
			var ltag := "emergent_arcs_%s/%dx%d/WorldLegends" % [loc_leg, res_leg.x, res_leg.y]

			ms._open_world_legends_at("arcs", "", ms._observer_clock_bar)
			await _frames(3)
			var wl_win: WorldLegendsWindow = ms._world_legends_win as WorldLegendsWindow
			if wl_win == null or not wl_win.is_visible_in_tree():
				_add_runtime_finding(ltag, "WorldLegendsWindow failed to open on Tab 5 ('arcs')")
				continue
			if wl_win.active_tab() != "arcs":
				_add_runtime_finding(ltag, "WorldLegendsWindow active_tab expected 'arcs', got '%s'" % wl_win.active_tab())
			var arc_cards: Array[Node] = wl_win.find_children("ArcCard_*", "", true, false)
			if arc_cards.is_empty():
				_add_runtime_finding(ltag, "WorldLegendsWindow Tab 5 rendered 0 ArcCard_* rows (live_total=%d)" % live_total)
			_audit_tree(ms, wl_win, ltag + ":default", vp_l)

			# Test [Watch Arc] button once via real button emission & async host job settle
			if not legends_watch_tested:
				var watch_btns: Array[Node] = wl_win.find_children("BtnLegendsWatchArc_*", "Button", true, false)
				if watch_btns.is_empty():
					_add_runtime_finding(ltag, "No BtnLegendsWatchArc_* button found on WorldLegendsWindow Tab 5")
				else:
					var wbtn: Button = watch_btns[0] as Button
					wbtn.pressed.emit()
					await _wait_ms_idle(ms)
					await _frames(2)
					wl_win.refresh_from_session(ms.session)
					await _frames(2)
					legends_watch_tested = true
					_audit_tree(ms, wl_win, ltag + ":after_watch_arc", vp_l)

			# Family filter: blood_vendetta
			if wl_win._arc_family_opt != null and bv_fam_idx > 0 and bv_fam_idx < wl_win._arc_family_opt.item_count:
				wl_win._arc_family_opt.select(bv_fam_idx)
				wl_win._arc_family_opt.item_selected.emit(bv_fam_idx)
				await _frames(2)
				_audit_tree(ms, wl_win, ltag + ":family_blood_vendetta", vp_l)
				wl_win._arc_family_opt.select(0)
				wl_win._arc_family_opt.item_selected.emit(0)
				await _frames(2)
			else:
				_add_runtime_finding(ltag, "ArcFamilyOption missing or blood_vendetta index out of range")

			# Stage / Climax filter (Stage 4 Climax Imminent)
			if wl_win._arc_stage_opt != null and wl_win._arc_stage_opt.item_count >= 5:
				wl_win._arc_stage_opt.select(4)
				wl_win._arc_stage_opt.item_selected.emit(4)
				await _frames(2)
				_audit_tree(ms, wl_win, ltag + ":stage_climax", vp_l)
				wl_win._arc_stage_opt.select(0)
				wl_win._arc_stage_opt.item_selected.emit(0)
				await _frames(2)
			else:
				_add_runtime_finding(ltag, "ArcStageOption missing or fewer than 5 items")

			# Search filter
			if sample_search_term != "":
				wl_win.set_search_query(sample_search_term)
				await _frames(2)
				_audit_tree(ms, wl_win, ltag + ":search", vp_l)
				wl_win.set_search_query("")
				await _frames(2)

			wl_win.close_window()
			await _frames(2)
	ms.loc.set_locale("en")
	await _frames(2)

	# Ensure at least 1 arc is watched for Watchlist Popover TAB_ARCS pinned-top check
	var obs_st_now: Dictionary = ms.session.observer_state()
	if Array(obs_st_now.get("watchlist_arcs", [])).is_empty() and first_arc_id != "":
		ms.session.observer_set_watch("arc", first_arc_id, true, 2)

	# 9.2 ObserverWatchlistPopover TAB_ARCS (Live Dramas) across 1280x720 & 1920x1080 (en, vi, en_PSEUDO)
	_phase("emergent_arcs_watchlist_popover")
	var pop_leads_tested: bool = false
	for res_pop in [RES_720, RES_1080]:
		for loc_pop in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(loc_pop)
			await _frames(2)
			var vp_p: Vector2 = await _resize_and_settle(ms, res_pop)
			ms._sync_observer_chrome()
			ms._layout_observer_hud()
			ms._layout_bottom_toolbar()
			await _frames(2)
			var ptag := "emergent_arcs_%s/%dx%d/WatchlistPopover" % [loc_pop, res_pop.x, res_pop.y]

			ms._toggle_observer_watchlist()
			await _frames(3)
			var wl_pop: ObserverWatchlistPopover = ms._observer_watchlist_popover as ObserverWatchlistPopover
			if wl_pop == null or not is_instance_valid(wl_pop) or not wl_pop.visible:
				_add_runtime_finding(ptag, "ObserverWatchlistPopover failed to open")
				continue
			if wl_pop.size.x > 482 or wl_pop.size.x < 420:
				_add_layout_finding(ptag, "ObserverWatchlistPopover", "watchlist_width_unexpected", "width=%d expected=480" % wl_pop.size.x)
			var arcs_tab_btn: Button = wl_pop._tab_buttons.get(ObserverWatchlistPopover.TAB_ARCS, null) as Button
			if arcs_tab_btn == null:
				_add_runtime_finding(ptag, "Tab_arcs button missing in ObserverWatchlistPopover")
			else:
				arcs_tab_btn.pressed.emit()
				await _frames(2)
				_audit_popup_panel(ms, wl_pop, ptag + ":arcs:all", vp_p)

				# Scope toggle: Watched only
				var btn_wscope: Button = wl_pop.find_child("BtnArcScopeWatched", true, false) as Button
				var btn_ascope: Button = wl_pop.find_child("BtnArcScopeAll", true, false) as Button
				var btn_cscope: Button = wl_pop.find_child("BtnArcClimaxOnly", true, false) as Button
				if btn_wscope == null or btn_ascope == null or btn_cscope == null:
					_add_runtime_finding(ptag, "Missing scope toggle buttons on WatchlistPopover TAB_ARCS")
				else:
					btn_wscope.pressed.emit()
					await _frames(2)
					_audit_popup_panel(ms, wl_pop, ptag + ":arcs:watched_only", vp_p)

					var btn_ascope2: Button = wl_pop.find_child("BtnArcScopeAll", true, false) as Button
					if btn_ascope2 != null:
						btn_ascope2.pressed.emit()
						await _frames(2)

					var btn_cscope2: Button = wl_pop.find_child("BtnArcClimaxOnly", true, false) as Button
					if btn_cscope2 != null:
						btn_cscope2.pressed.emit()
						await _frames(2)
						_audit_popup_panel(ms, wl_pop, ptag + ":arcs:climax_only", vp_p)
						var btn_cscope3: Button = wl_pop.find_child("BtnArcClimaxOnly", true, false) as Button
						if btn_cscope3 != null:
							btn_cscope3.pressed.emit()
							await _frames(2)

				# Family filter dropdown
				var fam_opt: OptionButton = wl_pop.find_child("OptArcFamilyFilter", true, false) as OptionButton
				if fam_opt == null or fam_opt.item_count < 9:
					_add_runtime_finding(ptag, "OptArcFamilyFilter missing or incomplete (expected 9 items)")
				else:
					fam_opt.select(1)
					fam_opt.item_selected.emit(1)
					await _frames(2)
					_audit_popup_panel(ms, wl_pop, ptag + ":arcs:family_blood_vendetta", vp_p)
					var fam_opt2: OptionButton = wl_pop.find_child("OptArcFamilyFilter", true, false) as OptionButton
					if fam_opt2 != null:
						fam_opt2.select(0)
						fam_opt2.item_selected.emit(0)
						await _frames(2)

				# Verify [Watch Arc] & [Watch All Leads] controls exist and work once via live buttons
				var tog_btns: Array[Node] = wl_pop.find_children("BtnToggleArc_*", "Button", true, false)
				var lead_btns: Array[Node] = wl_pop.find_children("BtnWatchLeads_*", "Button", true, false)
				if tog_btns.is_empty() or lead_btns.is_empty():
					_add_runtime_finding(ptag, "Missing BtnToggleArc_* (%d) or BtnWatchLeads_* (%d) on TAB_ARCS" % [tog_btns.size(), lead_btns.size()])
				elif not pop_leads_tested:
					for lb_n in lead_btns:
						var lb: Button = lb_n as Button
						if lb != null and not lb.disabled:
							lb.pressed.emit()
							await _wait_ms_idle(ms)
							await _frames(2)
							pop_leads_tested = true
							_audit_popup_panel(ms, wl_pop, ptag + ":arcs:after_watch_leads", vp_p)
							break

			ms._toggle_observer_watchlist()
			await _frames(2)
	ms.loc.set_locale("en")
	await _frames(2)

	# 9.3 GodModeDrawer Tab 2 (Weave) -> Trigger Event / Arc (Emergent Arc mode) at 1280x720 & 1920x1080 (en, vi, en_PSEUDO)
	_phase("emergent_arcs_god_drawer")
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	if drawer == null:
		_add_runtime_finding("emergent_arcs/GodDrawer", "GodModeDrawer is null on MapScreen")
	else:
		var elig_info: Dictionary = _find_eligible_arc_actors(ms.session, "blood_vendetta")
		var arc_primary_id: String = str(elig_info.get("primary", ""))
		var arc_secondary_id: String = str(elig_info.get("secondary", ""))
		var saved_folds: Dictionary = drawer._fold_states.duplicate(true)
		var saved_ev_mode: String = drawer._event_trigger_mode
		drawer._fold_states["weave_duel"] = true
		drawer._fold_states["weave_ties"] = true
		drawer._fold_states["weave_relocate"] = true
		drawer._fold_states["weave_event"] = false
		drawer._fold_states["weave_seeds"] = true
		drawer._selected_arc_family = "blood_vendetta"
		drawer._arc_secondary_actor_id = arc_secondary_id

		for res_gd in [RES_720, RES_1080]:
			for loc_gd in ["en", "vi", Loc.PSEUDO_LOCALE]:
				ms.loc.set_locale(loc_gd)
				await _frames(2)
				var vp_gd: Vector2 = await _resize_and_settle(ms, res_gd)
				ms._sync_observer_chrome()
				ms._layout_observer_hud()
				ms._layout_bottom_toolbar()
				await _frames(2)
				var gdtag := "emergent_arcs_%s/%dx%d/GodDrawer:weave_arc" % [loc_gd, res_gd.x, res_gd.y]

				ms._open_god_drawer(_GodModeDrawer.TAB_WEAVE, "npc", arc_primary_id)
				await _frames(2)
				var mode_arc_btn: Button = drawer.find_child("BtnEventModeArc", true, false) as Button
				if mode_arc_btn == null:
					_add_runtime_finding(gdtag, "BtnEventModeArc missing in GodModeDrawer Weave tab")
				else:
					mode_arc_btn.pressed.emit()
					await _frames(2)

				var opt_fam: OptionButton = drawer.find_child("OptArcFamily", true, false) as OptionButton
				var btn_sec: Button = drawer.find_child("BtnPickArcSecondaryNpc", true, false) as Button
				var elig_row: Control = drawer.find_child("ArcEligibilityRow", true, false) as Control
				var elig_lbl: Label = drawer.find_child("ArcEligibilityLabel", true, false) as Label
				if opt_fam == null or not opt_fam.is_visible_in_tree():
					_add_runtime_finding(gdtag, "OptArcFamily missing/hidden in Emergent Arc mode")
				elif opt_fam.item_count != _GodModeDrawer.ARC_FAMILIES.size():
					_add_runtime_finding(gdtag, "OptArcFamily item_count=%d expected=%d" % [opt_fam.item_count, _GodModeDrawer.ARC_FAMILIES.size()])
				if btn_sec == null or not btn_sec.is_visible_in_tree():
					_add_runtime_finding(gdtag, "BtnPickArcSecondaryNpc missing/hidden in Emergent Arc mode")
				if elig_row == null or not elig_row.is_visible_in_tree() or elig_lbl == null or elig_lbl.text.strip_edges() == "":
					_add_runtime_finding(gdtag, "ArcEligibilityRow/ArcEligibilityLabel missing or blank")

				_audit_tree(ms, drawer, gdtag, vp_gd)
				_audit_god_drawer_geometry(ms, drawer, gdtag)

		drawer._fold_states = saved_folds
		drawer._event_trigger_mode = saved_ev_mode
		drawer._arc_secondary_actor_id = ""
		ms._close_god_drawer()
		ms.loc.set_locale("en")
		await _frames(2)

	# 9.4 MapView Traveler Overlay set to "arc_leads" filter with populated active arcs
	_phase("emergent_arcs_map_overlay")
	for res_map in [RES_720, RES_1080]:
		var vp_map: Vector2 = await _resize_and_settle(ms, res_map)
		ms._map.zoom_fit()
		ms._sync_observer_chrome()
		ms._layout_observer_hud()
		ms._layout_bottom_toolbar()
		ms._set_map_traveler_filter("arc_leads")
		await _frames(3)
		var mtag := "emergent_arcs_en/%dx%d/MapOverlay:arc_leads" % [res_map.x, res_map.y]
		if ms._current_map_traveler_filter() != "arc_leads":
			_add_runtime_finding(mtag, "Map traveler filter expected 'arc_leads', got '%s'" % ms._current_map_traveler_filter())
		var arc_trav_q: Dictionary = GameQuery.active_travelers(ms.session, "arc_leads")
		if not arc_trav_q.has("travelers") or not (arc_trav_q["travelers"] is Array):
			_add_runtime_finding(mtag, "GameQuery.active_travelers(arc_leads) returned malformed DTO")
		elif int(arc_trav_q.get("count", 0)) <= 0:
			_add_runtime_finding(
				mtag,
				"GameQuery.active_travelers(arc_leads) returned 0 travelers despite %d active arcs after 4 seasons" % live_total
			)
		_audit_tree(ms, ms._z4, mtag + "/Z4", vp_map)
		_audit_bar_sibling_overlaps(ms._z4_controls_row, mtag + "/Z4Row")
		_audit_observer_hud_overlaps(ms, mtag + "/HUD/Overlaps")

	# 9.5 Mortal Play WorldLegendsWindow Tab 5 ("arcs") — Mortal Fog-of-War verification (en, vi, en_PSEUDO; 720p & 1080p)
func _crawl_emergent_arcs_mortal_body(ms: Control) -> void:
	const ARC_SEED := 11
	_phase("emergent_arcs_mortal_fog")
	var have_clean_mortal: bool = (
		_suite == "emergent_arcs_mortal"
		and ms.session != null
		and not ms.session.is_observer_mode()
		and ms.session.seed_value == ARC_SEED
	)
	if not have_clean_mortal:
		ms._on_new_game_requested({"start_mode": "mortal", "seed": ARC_SEED})
		var waited: int = 0
		while (ms._job.is_running() or ms.session == null or ms.session.is_observer_mode()) and waited < 3600:
			await _frames(1)
			waited += 1
		ms._reap_shutdown_jobs(true)
		await _frames(4)
	await _dismiss_startup_modals(ms)
	if ms.session == null or ms.session.is_observer_mode():
		_add_runtime_finding("emergent_arcs/MortalFog", "Failed to boot Mortal Play session (seed=%d) for Phase 9.5" % ARC_SEED)
		return

	var live_total: int = _emergent_arcs_live_total
	for res_mf in [RES_720, RES_1080]:
		for loc_mf in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(loc_mf)
			await _frames(2)
			var vp_mf: Vector2 = await _resize_and_settle(ms, res_mf)
			var mftag := "emergent_arcs_%s/%dx%d/MortalFog/WorldLegends:arcs" % [loc_mf, res_mf.x, res_mf.y]
			ms._open_world_legends_at("arcs", "", null)
			await _frames(3)
			var wl_m: WorldLegendsWindow = ms._world_legends_win as WorldLegendsWindow
			if wl_m == null or not wl_m.is_visible_in_tree():
				_add_runtime_finding(mftag, "WorldLegendsWindow failed to open on Tab 5 in Mortal Play")
				continue
			if bool(wl_m._last_payload.get("is_observer", true)):
				_add_runtime_finding(mftag, "Mortal Play Tab 5 payload reported is_observer=true")
			var mortal_tot: int = int(wl_m._last_payload.get("total_all", 0))
			_emergent_arcs_mortal_totals.append(mortal_tot)
			if live_total > 10 and mortal_tot >= live_total:
				_add_runtime_finding(mftag, "Mortal Fog-of-War did not filter world arcs (mortal=%d vs observer=%d)" % [mortal_tot, live_total])
			# Observer-only [Watch Arc] buttons must never render in Mortal Play
			var leak_watch: Array[Node] = wl_m.find_children("BtnLegendsWatchArc_*", "Button", true, false)
			if not leak_watch.is_empty():
				_add_runtime_finding(mftag, "Mortal Play leaked %d observer-only BtnLegendsWatchArc_* buttons" % leak_watch.size())
			if mortal_tot == 0:
				var empty_expected: String = ms.loc.t("ui.arcs.empty_mortal_fog")
				var found_fog_lbl: bool = false
				for lbl_n in wl_m.find_children("*", "Label", true, false):
					if lbl_n is Label and (lbl_n as Label).is_visible_in_tree() and (lbl_n as Label).text.strip_edges() == empty_expected.strip_edges():
						found_fog_lbl = true
						break
				if not found_fog_lbl:
					_add_runtime_finding(mftag, "Expected Mortal Fog-of-War empty text ('%s') not found when total_all=0" % empty_expected)
			_audit_tree(ms, wl_m, mftag, vp_mf)
			var wlr_m: Rect2 = wl_m.get_global_rect()
			if ms._alert_row != null and is_instance_valid(ms._alert_row) and ms._alert_row.is_visible_in_tree():
				var ar_r: Rect2 = ms._alert_row.get_global_rect()
				var ar_inter: Rect2 = wlr_m.intersection(ar_r)
				if ar_inter.size.x > 2.0 and ar_inter.size.y > 2.0:
					_add_layout_finding(
						mftag,
						"WorldLegendsWindow vs AlertRow",
						"world_legends_overlaps_alert_row",
						"intersection=%s legends=%s alert_row=%s vp=%s" % [str(ar_inter), str(wlr_m), str(ar_r), str(vp_mf)]
					)
			if ms._hint_banner != null and is_instance_valid(ms._hint_banner) and ms._hint_banner.is_visible_in_tree():
				var hb_r: Rect2 = ms._hint_banner.get_global_rect()
				var hb_inter: Rect2 = wlr_m.intersection(hb_r)
				if hb_inter.size.x > 2.0 and hb_inter.size.y > 2.0:
					_add_layout_finding(
						mftag,
						"WorldLegendsWindow vs OnboardingHintBanner",
						"world_legends_overlaps_hint_banner",
						"intersection=%s legends=%s hint_banner=%s vp=%s" % [str(hb_inter), str(wlr_m), str(hb_r), str(vp_mf)]
					)
			wl_m.close_window()
			await _frames(2)

	# Verify post-step and post-acquaintance Mortal Fog-of-War honestly without fabricating counts:
	# Season-0 Mortal Play starts with 0 NPCs at attitude >= 30 and 0 rumours, so total_all == 0 is
	# expected above; after stepping and legitimately greeting/gifting a real active-arc participant,
	# verify that fog-filtered active_arcs reveals that arc while still hiding unrelated world arcs.
	_emergent_arcs_mortal_fog_audit_note = "Season-0 Mortal start has 0 NPCs with attitude>=30 and 0 rumours; emergent_arcs_mortal_totals records real season-0 fog-filtered counts, while emergent_arcs_mortal_after_step_total and emergent_arcs_mortal_revealed_total record post-step and post-greet/gift visibility."
	if ms.session != null and not ms.session.is_observer_mode() and ms.session.player != null and ms.session.db != null:
		ms.loc.set_locale("en")
		await _frames(1)
		if str(ms.session.pending_blocker().get("kind", "none")) == "none":
			ms.session.cultivate(1)
		var after_step_dto: Dictionary = GameQuery.active_arcs(ms.session, {"page_size": 0, "loc": ms.loc})
		_emergent_arcs_mortal_after_step_total = int(after_step_dto.get("total_all", 0))
		var reveal_pid: String = ""
		var reveal_loc: String = ""
		var raw_arcs_m: Array = Array(ms.session.db.peek_record("world", "w_npc_arcs").get("active", []))
		var seen_arc_places: int = 0
		for raw_a in raw_arcs_m:
			if not (raw_a is Dictionary):
				continue
			var roles_v: Variant = (raw_a as Dictionary).get("roles", null)
			var cand_ids: Array = []
			for rp_v in GameQuery._extract_arc_role_pairs(roles_v):
				if rp_v is Dictionary and str((rp_v as Dictionary).get("pid", "")) != "":
					cand_ids.append(str((rp_v as Dictionary).get("pid", "")))
			for cid_m in cand_ids:
				var prec_m: Dictionary = ms.session.db.peek_record("people", str(cid_m))
				if prec_m.is_empty() or not bool(prec_m.get("alive", false)) or bool(prec_m.get("is_player", false)):
					continue
				var ploc_m: String = str(prec_m.get("location_id", ""))
				if ploc_m == "":
					continue
				seen_arc_places += 1
				if ploc_m == ms.session.player.location_id or ms.session.knowledge == null or ms.session.knowledge.knows_place(ploc_m):
					reveal_pid = str(cid_m)
					reveal_loc = ploc_m
					if ploc_m == ms.session.player.location_id:
						break
			if reveal_pid != "" and reveal_loc == ms.session.player.location_id:
				break
		if reveal_pid != "" and str(ms.session.pending_blocker().get("kind", "none")) == "none":
			if reveal_loc != ms.session.player.location_id:
				ms.session.travel(reveal_loc)
			var reveal_att_need: int = int(ms.session.gd.npc_agency().get("ambition_reveal_attitude", 30)) if ms.session.gd != null else 30
			for _bi in 5:
				if str(ms.session.pending_blocker().get("kind", "none")) != "none":
					break
				var r_now: Dictionary = ms.session.db.peek_record("people", reveal_pid)
				if not bool(r_now.get("alive", false)) or int(r_now.get("attitude", 0)) >= reveal_att_need:
					break
				var cur_p_loc: String = str(r_now.get("location_id", ""))
				if cur_p_loc != "" and cur_p_loc != ms.session.player.location_id:
					if ms.session.knowledge != null and not ms.session.knowledge.knows_place(cur_p_loc):
						break
					ms.session.travel(cur_p_loc)
				ms.session.interact(reveal_pid, "greet", {})
				var r_after_g: Dictionary = ms.session.db.peek_record("people", reveal_pid)
				if int(r_after_g.get("attitude", 0)) < reveal_att_need and ms.session.player.linh_thach >= 10:
					var gift_s: int = mini(60, ms.session.player.linh_thach)
					ms.session.interact(reveal_pid, "gift", {"stones": gift_s})
				var r_after_gf: Dictionary = ms.session.db.peek_record("people", reveal_pid)
				if int(r_after_gf.get("attitude", 0)) < reveal_att_need and str(ms.session.pending_blocker().get("kind", "none")) == "none":
					ms.session.cultivate(1)
			var r_final_m: Dictionary = ms.session.db.peek_record("people", reveal_pid)
			_emergent_arcs_mortal_fog_audit_note += " (probe pid=%s final_att=%d need=%d active_arcs=%d)" % [reveal_pid, int(r_final_m.get("attitude", 0)), reveal_att_need, raw_arcs_m.size()]
		else:
			_emergent_arcs_mortal_fog_audit_note += " (no reachable arc participant at season 1; active_arcs=%d placed_roles=%d)" % [raw_arcs_m.size(), seen_arc_places]
		var rev_dto: Dictionary = GameQuery.active_arcs(ms.session, {"page_size": 0, "loc": ms.loc})
		_emergent_arcs_mortal_revealed_total = int(rev_dto.get("total_all", 0))
		if live_total > 10 and _emergent_arcs_mortal_revealed_total >= live_total:
			_add_runtime_finding("emergent_arcs_en/MortalFog:post_bond", "Mortal Fog-of-War leaked world arcs after bonding (mortal=%d vs observer=%d)" % [_emergent_arcs_mortal_revealed_total, live_total])
		ms._open_world_legends_at("arcs", "", null)
		await _frames(2)
		var wl_rev: WorldLegendsWindow = ms._world_legends_win as WorldLegendsWindow
		if wl_rev != null and wl_rev.is_visible_in_tree():
			var leak_watch_rev: Array[Node] = wl_rev.find_children("BtnLegendsWatchArc_*", "Button", true, false)
			if not leak_watch_rev.is_empty():
				_add_runtime_finding("emergent_arcs_en/MortalFog:post_bond", "Mortal Play leaked %d observer-only BtnLegendsWatchArc_* buttons after bonding" % leak_watch_rev.size())
			wl_rev.close_window()
			await _frames(2)

	ms.loc.set_locale("en")
	await _frames(2)


## Phase 10 (Story S3.2): Audits `god_mode_drawer:tab_rules_forge` (collapsed & expanded accordions)
## and `map_click_target_banner` (`province`, `tile_drop`, `sect` + `Esc` cancel) across
## `1920x1080` and `1280x720` in `en`, `vi`, and `en_PSEUDO` with zero text/layout/runtime/orphan findings.
func _crawl_god_mode_v2_rules_forge(ms: Control) -> void:
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	if ms._world_legends_win != null and ms._world_legends_win.visible:
		ms._world_legends_win.visible = false
	if ms._season_pause_banner != null and ms._season_pause_banner.has_method(&"hide_banner"):
		ms._season_pause_banner.call(&"hide_banner")
	await _frames(2)

	# Boot clean Observer + Sandbox session for Phase 10
	if ms.session == null or not ms.session.is_observer_mode():
		ms._on_new_game_requested({"start_mode": "observer", "seed": SEED_VALUE})
		var waited: int = 0
		while (ms._job.is_running() or ms.session == null or not ms.session.is_observer_mode()) and waited < 3600:
			await _frames(1)
			waited += 1
		ms._reap_shutdown_jobs(true)
		await _frames(4)
	if ms.session == null or not ms.session.is_observer_mode():
		_add_runtime_finding("god_mode_v2/boot", "Failed to start Observer Mode session for Phase 10")
		return
	if not ms.session.is_sandbox_mode():
		ms.session.enable_sandbox_mode()
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	await _frames(2)

	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	if drawer == null:
		_add_runtime_finding("god_mode_v2/drawer", "GodModeDrawer is null on MapScreen")
		return
	var saved_folds: Dictionary = drawer._fold_states.duplicate(true)

	for res in [RES_1080, RES_720]:
		for loc_code in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(loc_code)
			await _frames(2)
			var vp: Vector2 = await _resize_and_settle(ms, res)
			ms._sync_observer_chrome()
			ms._layout_observer_hud()
			ms._layout_bottom_toolbar()
			await _frames(2)

			var base_tag := "god_mode_v2_%s/%dx%d" % [loc_code, res.x, res.y]

			# 1. god_mode_drawer:tab_rules_forge (default collapsed Forge accordions)
			var opened_ok: bool = ms.open_god_drawer_tab("rules_forge")
			await _frames(2)
			if not opened_ok or not drawer.is_visible_in_tree() or drawer.active_tab_index() != _GodModeDrawer.TAB_RULES_FORGE:
				_add_runtime_finding(base_tag + "/god_mode_drawer:tab_rules_forge", "Failed to open GodModeDrawer Tab 6 (rules_forge)")
				continue
			_audit_tree(ms, drawer, base_tag + "/god_mode_drawer:tab_rules_forge", vp)
			_audit_god_drawer_geometry(ms, drawer, base_tag + "/god_mode_drawer:tab_rules_forge")
			_audit_god_arbitration_overlaps(ms, base_tag + "/god_mode_drawer:tab_rules_forge:overlaps", vp, false)

			# 2. god_mode_drawer:tab_rules_forge (all Tab 6 accordions expanded)
			for fk in [
				"rf_storyteller",
				"rf_create_cultivator",
				"rf_drop_relic",
				"rf_found_sect",
				"rf_bless_bloodline",
				"rf_shatter_sect",
			]:
				drawer._fold_states[fk] = false
			drawer._rebuild_active_tab()
			await _frames(2)
			_audit_tree(ms, drawer, base_tag + "/god_mode_drawer:tab_rules_forge:expanded", vp)
			_audit_god_drawer_geometry(ms, drawer, base_tag + "/god_mode_drawer:tab_rules_forge:expanded")

			# 3. map_click_target_banner for province, tile_drop, and sect + Esc cancel verification
			for pick_mode in ["province", "tile_drop", "sect"]:
				var started_pick: bool = ms.begin_map_click_target_mode(pick_mode)
				await _frames(2)
				var b_ctx := "%s/map_click_target_banner:%s" % [base_tag, pick_mode]
				var banner: Control = ms.get_map_click_target_banner()
				if not started_pick or banner == null or not banner.is_visible_in_tree():
					_add_runtime_finding(b_ctx, "MapClickTargetBanner failed to become visible for mode '%s'" % pick_mode)
					continue
				var br: Rect2 = banner.get_global_rect()
				if br.size.y > 40.0 or br.size.y < 28.0:
					_add_layout_finding(
						b_ctx,
						"MapClickTargetBanner",
						"map_click_banner_height_unexpected",
						"height=%.1f expected~36.0 rect=%s" % [br.size.y, str(br)]
					)
				_audit_tree(ms, banner, b_ctx, vp)
				_audit_god_arbitration_overlaps(ms, b_ctx + ":overlaps", vp, false)

				# Press Esc: must cancel cursor mode cleanly without closing GodModeDrawer
				var esc_ev := InputEventKey.new()
				esc_ev.pressed = true
				esc_ev.keycode = KEY_ESCAPE
				esc_ev.physical_keycode = KEY_ESCAPE
				ms._unhandled_key_input(esc_ev)
				await _frames(2)
				if ms.is_map_click_target_mode_active() or banner.is_visible_in_tree():
					_add_runtime_finding(b_ctx, "Esc failed to cancel map-click target mode '%s'" % pick_mode)
				if not drawer.is_visible_in_tree():
					_add_runtime_finding(b_ctx, "Esc closed GodModeDrawer instead of only cancelling map-click mode '%s'" % pick_mode)

	drawer._fold_states = saved_folds
	ms.cancel_map_click_target_mode(false)
	ms._close_god_drawer()
	ms.loc.set_locale("en")
	await _frames(2)


## Phase 11 (Wave 4B): Audits the 9 P4 Grand-Sim v2 screen & map lens states across 1920x1080 & 1280x720
## in EN, VI, and en_PSEUDO (completing all 11 P3/P4 states from `design/ux/observer-and-chronicle.md` §8.3):
## `observer_hud:era_pill`, `character_finder` (+ compact beside `GodModeDrawer`), `world_legends:ledger`,
## `character_window:biography_v2`, `map_lenses_popover`, `map_mode:sect_realms`, `map_mode:live_dramas`,
## `map_mode:titans_relics`, `map_mode:legacy_ruins`.
func _crawl_grand_sim_v2_p4_surfaces(ms: Control) -> void:
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	if ms._world_legends_win != null and ms._world_legends_win.visible:
		ms._world_legends_win.visible = false
	if ms._lenses_popover != null and ms._lenses_popover.visible:
		ms._lenses_popover.close_popover()
	if ms._season_pause_banner != null and ms._season_pause_banner.has_method(&"hide_banner"):
		ms._season_pause_banner.call(&"hide_banner")
	await _frames(2)

	if ms.session == null or not ms.session.is_observer_mode():
		ms._on_new_game_requested({"start_mode": "observer", "seed": SEED_VALUE})
		var waited: int = 0
		while (ms._job.is_running() or ms.session == null or not ms.session.is_observer_mode()) and waited < 3600:
			await _frames(1)
			waited += 1
		ms._reap_shutdown_jobs(true)
		await _frames(4)
	if ms.session == null or not ms.session.is_observer_mode():
		_add_runtime_finding("grand_sim_v2_p4/boot", "Failed to boot Observer session for Phase 11")
		return
	if not ms.session.is_sandbox_mode():
		ms.session.enable_sandbox_mode()

	# Advance 4 seasons so WorldLedgers, Dynamic Ages, Ambitions, and Lenses have real history points.
	for _st in 4:
		ms.session.observer_step("1x", {}, {})
	ms._refresh()
	ms._sync_observer_chrome()
	ms._layout_observer_hud()
	ms._layout_bottom_toolbar()
	await _frames(2)

	# Pick a living cultivator for Biography v2 audit.
	var bio_pid: String = ""
	var fc_probe: Dictionary = GameQuery.find_characters(ms.session, {"living_only": true, "page": 0, "page_size": 5})
	var fc_rows: Array = Array(fc_probe.get("rows", []))
	if not fc_rows.is_empty() and fc_rows[0] is Dictionary:
		bio_pid = str((fc_rows[0] as Dictionary).get("id", (fc_rows[0] as Dictionary).get("person_id", "")))

	for res in [RES_1080, RES_720]:
		for loc_code in ["en", "vi", Loc.PSEUDO_LOCALE]:
			ms.loc.set_locale(loc_code)
			await _frames(2)
			var vp: Vector2 = await _resize_and_settle(ms, res)
			ms._sync_observer_chrome()
			ms._layout_observer_hud()
			ms._layout_bottom_toolbar()
			ms._sync_observer_active_era()
			await _frames(2)

			var base_tag := "grand_sim_v2_p4_%s/%dx%d" % [loc_code, res.x, res.y]

			# 1. observer_hud:era_pill (Z1 Dynamic Era Pill <= 140 px & Z1 <= 1,050 px at 720p)
			var era_ctx := base_tag + "/observer_hud:era_pill"
			if ms._observer_clock_bar == null or not ms._observer_clock_bar.is_visible_in_tree():
				_add_runtime_finding(era_ctx, "ObserverClockBar missing/hidden")
			else:
				var era_btn: Button = ms._observer_clock_bar.call(&"get_era_pill_button") as Button
				if era_btn == null or not era_btn.is_visible_in_tree():
					_add_runtime_finding(era_ctx, "Z1 Dynamic Era Pill (OC11) missing/hidden")
				elif res == RES_720 and era_btn.size.x > 142.0:
					_add_layout_finding(
						era_ctx,
						"BtnEraPill",
						"era_pill_exceeds_140px",
						"width=%.1f > 140.0 at 720p" % era_btn.size.x
					)
				if res == RES_720 and ms._observer_clock_bar.size.x > 1050.0:
					_add_layout_finding(
						era_ctx,
						"ObserverClockBar",
						"observer_z1_exceeds_1050px",
						"width=%.1f > 1050.0 at 720p" % ms._observer_clock_bar.size.x
					)
				_audit_tree(ms, ms._observer_clock_bar, era_ctx, vp)
				_audit_observer_hud_overlaps(ms, era_ctx + ":overlaps")

			# 2. character_finder (standalone + compact clamp beside GodModeDrawer at 720p)
			var cf_ctx := base_tag + "/character_finder"
			var cf_opened: bool = ms._open_window("character_finder", "", "", null)
			await _frames(3)
			if not cf_opened or not ms._win.visible or ms._win.current_kind() != "character_finder":
				_add_runtime_finding(cf_ctx, "CharacterFinderWindow failed to open in WindowHost")
			else:
				_audit_tree(ms, ms._win, cf_ctx, vp)
				if res == RES_720:
					ms._open_god_drawer(_GodModeDrawer.TAB_SCULPT, "npc", bio_pid)
					await _frames(3)
					var cf_cmp_ctx := cf_ctx + ":compact_with_drawer"
					var win_r: Rect2 = ms._win.get_global_rect()
					var drw_r: Rect2 = ms._god_drawer.get_global_rect()
					if win_r.size.x > 542.0:
						_add_layout_finding(
							cf_cmp_ctx,
							"CharacterFinderWindow",
							"finder_compact_exceeds_540px",
							"width=%.1f > 540.0 beside GodModeDrawer" % win_r.size.x
						)
					if drw_r.position.x - win_r.end.x < 300.0:
						_add_layout_finding(
							cf_cmp_ctx,
							"CharacterFinderWindow vs GodModeDrawer",
							"corridor_below_300px",
							"corridor=%.1f < 300.0" % (drw_r.position.x - win_r.end.x)
						)
					_audit_tree(ms, ms._win, cf_cmp_ctx, vp)
					ms._close_god_drawer()
					await _frames(2)
				ms._win.close_panel()
				await _frames(2)

			# 3. world_legends:ledger (Tab 6 across all 3 chart modes)
			var led_ctx := base_tag + "/world_legends:ledger"
			ms._open_world_legends_at("ledger", "", null)
			await _frames(3)
			if ms._world_legends_win == null or not ms._world_legends_win.is_visible_in_tree():
				_add_runtime_finding(led_ctx, "WorldLegendsWindow Tab 6 'ledger' failed to open")
			else:
				for cm in ["pop_realms", "top_sects", "economy_wars"]:
					if ms._world_legends_win.has_method(&"set_ledger_chart_mode"):
						ms._world_legends_win.call(&"set_ledger_chart_mode", cm)
						await _frames(2)
					_audit_tree(ms, ms._world_legends_win, led_ctx + ":" + cm, vp)
				if ms._world_legends_win.has_method(&"close_window"):
					ms._world_legends_win.call(&"close_window")
				else:
					ms._world_legends_win.visible = false
				await _frames(2)

			# 4. character_window:biography_v2
			if bio_pid != "":
				var bio_ctx := base_tag + "/character_window:biography_v2"
				var ch_opened: bool = ms._open_window("character", bio_pid, "biography", null)
				await _frames(3)
				if not ch_opened or not ms._win.visible or ms._win.current_kind() != "character":
					_add_runtime_finding(bio_ctx, "CharacterWindow failed to open for biography_v2 audit")
				else:
					var cw: CharacterWindow = ms._win.window("character") as CharacterWindow
					if cw != null and cw.has_method(&"open_tab"):
						cw.call(&"open_tab", "biography")
						await _frames(2)
					_audit_tree(ms, ms._win, bio_ctx, vp)
					ms._win.close_panel()
					await _frames(2)

			# 5. map_lenses_popover + Z4 <= 480 px at 720p + Esc close
			var pop_ctx := base_tag + "/map_lenses_popover"
			ms._layout_bottom_toolbar()
			await _frames(2)
			if res == RES_720 and ms._z4.size.x > 480.5:
				_add_layout_finding(
					pop_ctx,
					"Z4",
					"z4_exceeds_480px_at_720p",
					"width=%.1f > 480.0" % ms._z4.size.x
				)
			if ms._lenses_popover_btn == null or ms._lenses_popover == null:
				_add_runtime_finding(pop_ctx, "MapLensesPopover or Z4 [Lenses] button missing")
			else:
				ms._toggle_lenses_popover()
				await _frames(2)
				if not ms._lenses_popover.is_visible_in_tree():
					_add_runtime_finding(pop_ctx, "MapLensesPopover failed to open")
				else:
					_audit_tree(ms, ms._lenses_popover, pop_ctx, vp)
					var esc_pop := InputEventKey.new()
					esc_pop.pressed = true
					esc_pop.keycode = KEY_ESCAPE
					esc_pop.physical_keycode = KEY_ESCAPE
					ms._unhandled_key_input(esc_pop)
					await _frames(2)
					if ms._lenses_popover.visible:
						_add_runtime_finding(pop_ctx, "Esc failed to close MapLensesPopover")
						ms._lenses_popover.close_popover()

			# 6..9. 4 New Grand-Sim v2 Strategic Map Lenses
			for lens_id in ["sect_realms", "live_dramas", "titans_relics", "legacy_ruins"]:
				var l_ctx := "%s/map_mode:%s" % [base_tag, lens_id]
				ms._set_province_mode(lens_id, true)
				await _frames(2)
				if ms._map.get_active_strategic_lens() != lens_id:
					_add_runtime_finding(l_ctx, "MapView active lens='%s' expected='%s'" % [ms._map.get_active_strategic_lens(), lens_id])
				_audit_tree(ms, ms._z4, l_ctx + "/Z4", vp)
				if ms._mode_legend != null and ms._mode_legend.is_visible_in_tree():
					_audit_tree(ms, ms._mode_legend, l_ctx + "/Legend", vp)
				_audit_observer_hud_overlaps(ms, l_ctx + "/Overlaps")

	ms._set_province_mode("sect_realms", false)
	ms.loc.set_locale("en")
	await _frames(2)
