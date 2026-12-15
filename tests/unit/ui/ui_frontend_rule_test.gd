extends DaoTestSuite
## ADR-0006 decision 4, the frontend rule: the shipped frontend (src/ui/) names only GameSession members that are
## marked "## Action.", "## Job." or "## Read-only." in game_session.gd (the allowlist is derived from those marks, so a
## new method is covered the day it is marked), and never the debug terminal's code. An integration test because it
## reads files.

const SESSION := "res://src/gameplay/session/game_session.gd"
const UI_ROOT := "res://src/ui"
const GAMEPLAY_ROOT := "res://src/gameplay"
const BANNED_NAMES := ["TerminalViews", "TerminalIO", "TerminalApp", "terminal_main", "WorldDB"]
const GAMEPLAY_BANNED_NAMES := ["TerminalViews", "TerminalIO", "TerminalApp", "terminal_main", "res://src/debug_terminal", "res://src/ui"]


func test_the_frontend_names_only_allowlisted_session_members_and_no_terminal_code() -> void:
	var allowed: Dictionary = _allowlist()
	assert_true(allowed.size() > 40, "the allowlist was derived from the marks (%d members)" % allowed.size())
	assert_true(allowed.has("cultivate") and allowed.has("run") and allowed.has("has_pending_event") and not allowed.has("sync_player"),
		"actions, jobs and reads are in; internal methods are out")
	assert_true(
		allowed.has("validate_frontend_block") and allowed.has("clear_frontend_life_block") and not allowed.has("evict_all_caches"),
		"marked static funcs are in; unmarked static funcs are out"
	)
	var files: Array = []
	_collect(UI_ROOT, files)
	assert_true(files.size() > 10, "the scan found the UI code (%d files)" % files.size())
	var hits: Array = []
	for f in files:
		var source: String = FileAccess.get_file_as_string(f)
		hits.append_array(scan_ui_source(source, allowed, f))
	assert_true(hits.is_empty(), "the frontend rule (ADR-0006) is broken; read through GameQuery / StateSnapshot / Advisor:\n" + "\n".join(hits))


func test_synthetic_gamesession_aliases_are_flagged_by_frontend_matcher() -> void:
	var allowed: Dictionary = _allowlist()
	var bad_local := "var s: GameSession; s.db"
	var hits_local: Array = scan_ui_source(bad_local, allowed, "synthetic_local.gd")
	assert_true(not hits_local.is_empty(), "synthetic `var s: GameSession; s.db` is flagged")
	assert_true(str(hits_local[0]).contains("s.db"), "hit identifies s.db: %s" % str(hits_local))

	var bad_param := "func f(gs: GameSession) -> void:\n\tvar x = gs.life_over\n\tprint(x)"
	var hits_param: Array = scan_ui_source(bad_param, allowed, "synthetic_param.gd")
	assert_true(not hits_param.is_empty(), "synthetic `func f(gs: GameSession): gs.life_over` is flagged")
	assert_true(str(hits_param[0]).contains("gs.life_over"), "hit identifies gs.life_over: %s" % str(hits_param))

	var bad_infer := "func g() -> void:\n\tvar sess := GameSession.new(null)\n\tsess.sync_player()"
	var hits_infer: Array = scan_ui_source(bad_infer, allowed, "synthetic_infer.gd")
	assert_true(not hits_infer.is_empty(), "synthetic `:= GameSession.new(...)` alias is flagged")

	var bad_cast := "func k(raw: Variant) -> void:\n\t(raw as GameSession).sync_player()"
	var hits_cast: Array = scan_ui_source(bad_cast, allowed, "synthetic_cast.gd")
	assert_true(not hits_cast.is_empty(), "synthetic `(raw as GameSession).sync_player()` cast is flagged")

	var ok_snippet := "func ok(gs: GameSession) -> void:\n\t# gs.life_over\n\tvar txt := \"s.db\"\n\tgs.cultivate()"
	var hits_ok: Array = scan_ui_source(ok_snippet, allowed, "synthetic_ok.gd")
	assert_true(hits_ok.is_empty(), "allowlisted calls, comments, and strings produce 0 violations: %s" % str(hits_ok))


func test_gameplay_code_never_references_debug_terminal_or_ui() -> void:
	var files: Array = []
	_collect(GAMEPLAY_ROOT, files)
	assert_true(files.size() > 20, "the scan found the gameplay code (%d files)" % files.size())
	var hits: Array = []
	for f in files:
		var lines: PackedStringArray = FileAccess.get_file_as_string(f).split("\n")
		for i in lines.size():
			var code: String = lines[i].split("#")[0] if not lines[i].strip_edges().begins_with("##") else ""
			for name in GAMEPLAY_BANNED_NAMES:
				if code.contains(name):
					hits.append("%s:%d %s (reverse layer reference)" % [f, i + 1, name])
	assert_true(hits.is_empty(), "gameplay code (ADR-0006 Decision 4 / AC-GL-04) must never reference debug_terminal or ui:\n" + "\n".join(hits))


## The GameSession members a frontend may use: every func or static func whose doc comment carries one of the three marks.
static func _allowlist() -> Dictionary:
	var out: Dictionary = {}
	var doc: Array = []
	for line in FileAccess.get_file_as_string(SESSION).split("\n"):
		if line.begins_with("##"):
			doc.append(line)
			continue
		var fn_prefix_len: int = -1
		if line.begins_with("func "):
			fn_prefix_len = 5
		elif line.begins_with("static func "):
			fn_prefix_len = 12
		if fn_prefix_len > 0:
			var paren: int = line.find("(")
			if paren > fn_prefix_len:
				var name: String = line.substr(fn_prefix_len, paren - fn_prefix_len).strip_edges()
				for d in doc:
					if str(d).begins_with("## Action.") or str(d).begins_with("## Job.") or str(d).begins_with("## Read-only."):
						out[name] = true
						break
		doc = []
	return out


## Scans [param source] for non-allowlisted GameSession member access across `_?session` and any
## discovered `GameSession`-typed identifiers (class fields, `var x: GameSession`, `:= GameSession`,
## `func f(x: GameSession)`, and `as GameSession`), plus banned terminal/WorldDB symbols.
static func scan_ui_source(source: String, allowed: Dictionary, file_label: String = "<snippet>") -> Array:
	var stripped: Dictionary = _strip_comments_and_strings(source)
	var comment_free: PackedStringArray = stripped["comment_free"]
	var code_lines: PackedStringArray = stripped["code_lines"]
	var hits: Array = []

	var hdr_re := RegEx.new()
	hdr_re.compile("^(?:(?:static\\s+)?func|class)\\s+")
	var decl_type_re := RegEx.new()
	decl_type_re.compile("\\b([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*GameSession\\b")
	var decl_infer_re := RegEx.new()
	decl_infer_re.compile("\\bvar\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:=\\s*GameSession\\b")
	var decl_as_re := RegEx.new()
	decl_as_re.compile("\\bvar\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*(?::=|=)[^\\n]*\\bas\\s+GameSession\\b")
	var cast_re := RegEx.new()
	cast_re.compile("\\bas\\s+GameSession\\)\\s*\\.([A-Za-z_][A-Za-z0-9_]*)")
	var decl_res: Array = [decl_type_re, decl_infer_re, decl_as_re]

	# Partition into scope blocks (block 0 = top-level/class fields; subsequent blocks = func/inner class).
	var blocks: Array = []
	var cur_start: int = 0
	var cur_lines: Array[String] = []
	var cur_is_fn: bool = false
	for i in code_lines.size():
		var ln: String = code_lines[i]
		if hdr_re.search(ln) != null:
			blocks.append({"start": cur_start, "is_fn": cur_is_fn, "lines": cur_lines})
			cur_start = i
			cur_lines = [ln]
			cur_is_fn = not ln.begins_with("class ")
		else:
			cur_lines.append(ln)
	blocks.append({"start": cur_start, "is_fn": cur_is_fn, "lines": cur_lines})

	var class_idents: Dictionary = {"session": true, "_session": true}
	for blk in blocks:
		if not bool(blk["is_fn"]):
			_collect_idents("\n".join(PackedStringArray(blk["lines"])), decl_res, class_idents)

	for blk in blocks:
		var blines: Array[String] = blk["lines"]
		var idents: Dictionary = class_idents.duplicate()
		if bool(blk["is_fn"]):
			_collect_idents("\n".join(PackedStringArray(blines)), decl_res, idents)
		var ident_list: Array = idents.keys()
		ident_list.sort()
		var mem_re := RegEx.new()
		mem_re.compile("\\b(" + "|".join(ident_list) + ")\\.([A-Za-z_][A-Za-z0-9_]*)")
		var start_idx: int = int(blk["start"])
		for off in blines.size():
			var line_no: int = start_idx + off + 1
			var code: String = blines[off]
			for m in mem_re.search_all(code):
				var ident: String = m.get_string(1)
				var mem_name: String = m.get_string(2)
				if not allowed.has(mem_name):
					hits.append("%s:%d %s.%s" % [file_label, line_no, ident, mem_name])
			for m in cast_re.search_all(code):
				var mem_name_c: String = m.get_string(1)
				if not allowed.has(mem_name_c):
					hits.append("%s:%d (as GameSession).%s" % [file_label, line_no, mem_name_c])
			var c_line: String = comment_free[start_idx + off]
			for bname in BANNED_NAMES:
				if c_line.contains(bname):
					hits.append("%s:%d %s (banned frontend reference)" % [file_label, line_no, bname])
	return hits


static func _collect_idents(text: String, regexes: Array, out: Dictionary) -> void:
	for re in regexes:
		for m in (re as RegEx).search_all(text):
			var ident: String = m.get_string(1)
			if ident != "":
				out[ident] = true


static func _strip_comments_and_strings(source: String) -> Dictionary:
	var comment_free: PackedStringArray = []
	var code_lines: PackedStringArray = []
	var in_triple: String = ""
	for raw_line in source.split("\n"):
		var line: String = raw_line
		if in_triple == "" and line.strip_edges().begins_with("##"):
			comment_free.append("")
			code_lines.append("")
			continue
		var cf_buf: String = ""
		var cd_buf: String = ""
		var i: int = 0
		var n: int = line.length()
		var in_str: String = ""
		while i < n:
			var ch: String = line.substr(i, 1)
			if in_triple != "":
				cf_buf += ch
				if line.substr(i, 3) == in_triple:
					in_triple = ""
					cf_buf += line.substr(i + 1, 2)
					i += 3
					continue
				i += 1
				continue
			if in_str != "":
				cf_buf += ch
				if ch == "\\" and i + 1 < n:
					cf_buf += line.substr(i + 1, 1)
					i += 2
					continue
				if ch == in_str:
					cd_buf += "\"\""
					in_str = ""
				i += 1
				continue
			if ch == "#":
				break
			var tri: String = line.substr(i, 3)
			if tri == "\"\"\"" or tri == "'''":
				in_triple = tri
				cf_buf += tri
				cd_buf += "\"\""
				i += 3
				continue
			if ch == "\"" or ch == "'":
				in_str = ch
				cf_buf += ch
				i += 1
				continue
			cf_buf += ch
			cd_buf += ch
			i += 1
		if in_str != "":
			cd_buf += "\"\""
		comment_free.append(cf_buf)
		code_lines.append(cd_buf)
	return {"comment_free": comment_free, "code_lines": code_lines}


func _collect(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), out)
