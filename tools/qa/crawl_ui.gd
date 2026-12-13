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

var _re_l10n_key: RegEx
var _re_missing_marker: RegEx
var _re_el_key: RegEx
var _re_todo: RegEx
var _re_emoji: RegEx

var _screens_visited: Array[String] = []
var _text_findings: Array[Dictionary] = []
var _layout_findings: Array[Dictionary] = []
var _runtime_findings: Array[Dictionary] = []
var _seen_finding_keys: Dictionary = {}
var _clean_text_cache: Dictionary = {}
var _orphan_checkpoints: Array[Dictionary] = []
var _locale_switch_timings: Array[Dictionary] = []

## Wall-clock watchdog state (FP-03). `_wd_label` is shared with the watchdog thread under `_wd_mutex`.
const DEFAULT_BUDGET_MS := 150000
const HARD_KILL_GRACE_MS := 15000
var _t0_ms: int = 0
var _budget_ms: int = DEFAULT_BUDGET_MS
var _verbose: bool = false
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


func _frames(n: int = 2) -> void:
	for _i in n:
		await process_frame
		_check_budget()


func _arg_val(prefix: String, default_val: String = "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix + "="):
			return a.substr(prefix.length() + 1)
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


func _check_text(txt: String, ctx: String, where: String) -> void:
	if txt.is_empty() or _clean_text_cache.has(txt):
		return
	if txt.strip_edges() == "":
		_clean_text_cache[txt] = true
		return
	var found: bool = false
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
	if not found:
		_clean_text_cache[txt] = true


func _check_text_lazy(txt: String, ctx: String, ctl: Node, ms: Control, suffix: String = "") -> void:
	if txt.is_empty() or _clean_text_cache.has(txt):
		return
	var where: String = _node_path_label(ctl, ms)
	if suffix != "":
		where += suffix
	_check_text(txt, ctx, where)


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
				_check_text_lazy((ctl as Label).text, ctx, ctl, ms)
			elif ctl is RichTextLabel:
				_check_text_lazy((ctl as RichTextLabel).get_parsed_text(), ctx, ctl, ms)
			elif ctl is Button:
				_check_text_lazy((ctl as Button).text, ctx, ctl, ms)
			elif ctl is LinkButton:
				_check_text_lazy((ctl as LinkButton).text, ctx, ctl, ms)
			elif ctl is LineEdit:
				_check_text_lazy((ctl as LineEdit).placeholder_text, ctx, ctl, ms, ".placeholder")
				_check_text_lazy((ctl as LineEdit).text, ctx, ctl, ms, ".text")

			if ctl.has_meta(TooltipLayer.META):
				var tip_strs: Array[String] = []
				_collect_tip_strings(ctl.get_meta(TooltipLayer.META), tip_strs)
				for ts in tip_strs:
					_check_text_lazy(ts, ctx, ctl, ms, ".tooltip")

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
	var slot_name := "crawl_ui_tmp_slot"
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


func _run() -> void:
	_phase("startup")
	var orphans_start: int = _record_orphan("startup_before_map")

	var gd: GameData = _build_headless_gd()
	var packed: PackedScene = load(MAP_SCENE_PATH) as PackedScene
	if packed == null:
		printerr("CRAWL_FAIL: could not load %s" % MAP_SCENE_PATH)
		_finish(1)
		return

	_phase("worldgen")
	var ms: Control = packed.instantiate() as Control
	ms.gd = gd
	ms._args = PackedStringArray(["--windowed-run", "--ratings-off", "--seed=%d" % SEED_VALUE, "--locale=en"])
	root.size = RES_1080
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

	var prov_id: int = _find_rich_province(ms.session)
	var npc_id: String = _find_local_npc(ms.session)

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

	# Close everything & check orphans
	_phase("teardown")
	ms._close_full()
	ms._win.close_panel()
	ms._places.close_panel()
	ms._panel.close_panel()
	ms._menu.close_menu()
	ms._fight.close_screen()
	await _frames(4)
	_record_orphan("before_free_map_screen")

	ms.queue_free()
	await _frames(8)
	var orphans_end: int = _record_orphan("after_free_map_screen")

	var report := {
		"screens_visited_count": _screens_visited.size(),
		"screens_visited": _screens_visited,
		"text_findings_count": _text_findings.size(),
		"text_findings": _text_findings,
		"layout_findings_count": _layout_findings.size(),
		"layout_findings": _layout_findings,
		"runtime_findings_count": _runtime_findings.size(),
		"runtime_findings": _runtime_findings,
		"locale_switch_timings": _locale_switch_timings,
		"orphan_checkpoints": _orphan_checkpoints,
		"orphan_delta": orphans_end - orphans_start,
	}
	var out_json: String = _arg_val("--report-json", "")
	if out_json != "":
		var abs_json: String = ProjectSettings.globalize_path(out_json)
		DirAccess.make_dir_recursive_absolute(abs_json.get_base_dir())
		var f := FileAccess.open(abs_json, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(report, "\t"))
			f.close()

	print("UI_CRAWL_SUMMARY screens=%d text_findings=%d layout_findings=%d runtime_findings=%d orphan_delta=%d wall_ms=%d" % [
		_screens_visited.size(), _text_findings.size(), _layout_findings.size(), _runtime_findings.size(), orphans_end - orphans_start,
		_elapsed_ms()
	])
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
