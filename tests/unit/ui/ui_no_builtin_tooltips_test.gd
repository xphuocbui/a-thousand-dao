extends DaoTestSuite
## ADR-0005 (tooltip layer): every tooltip goes through TooltipLayer.set_tip. A built-in tooltip API anywhere in the game
## code would show Godot's own popup beside the layer, so this scans src/ for them. An integration test because it reads
## files.

const ROOT := "res://src"
## Built-in tooltip setters, as regexes; assigning an empty tooltip_text (set_tip clearing it) is allowed.
const BANNED := [
	["tooltip_text = (non-empty)", "tooltip_text\\s*=(?!\\s*\"\")"],
	["ItemList / PopupMenu set_item_tooltip", "set_item_tooltip\\s*\\("],
	["TabBar / TabContainer set_tab_tooltip", "set_tab_tooltip\\s*\\("],
	["TreeItem set_tooltip_text", "set_tooltip_text\\s*\\("],
	["RichTextLabel push_meta with a tooltip argument", "push_meta\\s*\\([^)]*,[^)]*,"],
	["Control _make_custom_tooltip override", "\\bfunc\\s+_make_custom_tooltip\\b"],
]


func test_no_game_code_uses_a_builtin_tooltip_api() -> void:
	var files: Array = []
	_collect(ROOT, files)
	assert_true(files.size() > 50, "the scan found the game code (%d files)" % files.size())
	var hits: Array = []
	for f in files:
		hits.append_array(scan_source(FileAccess.get_file_as_string(f), f))
	assert_true(hits.is_empty(), "built-in tooltip APIs (use TooltipLayer.set_tip):\n" + "\n".join(hits))


func test_synthetic_make_custom_tooltip_is_flagged_and_comments_ignored() -> void:
	var bad_override := "extends Control\nfunc _make_custom_tooltip(for_text: String) -> Object:\n\treturn null\n"
	var hits_override: Array = scan_source(bad_override, "synthetic_override.gd")
	assert_true(not hits_override.is_empty(), "synthetic `func _make_custom_tooltip(...)` is flagged")
	assert_true(str(hits_override[0]).contains("_make_custom_tooltip"), "hit names _make_custom_tooltip: %s" % str(hits_override))

	var bad_assign := "func f(c: Control) -> void:\n\tc.tooltip_text = \"not allowed\"\n"
	var hits_assign: Array = scan_source(bad_assign, "synthetic_assign.gd")
	assert_true(not hits_assign.is_empty(), "synthetic non-empty `tooltip_text = ...` is flagged")

	var safe_snippet := "## Docs mentioning func _make_custom_tooltip\n# func _make_custom_tooltip(x):\nvar s := \"func _make_custom_tooltip(x):\"\nctrl.tooltip_text = \"\"\n"
	var hits_safe: Array = scan_source(safe_snippet, "synthetic_safe.gd")
	assert_true(hits_safe.is_empty(), "comments, strings, and empty tooltip_text = \"\" do not false-positive: %s" % str(hits_safe))


## Scans GDScript [param text] for forbidden built-in tooltip APIs after stripping comments and string contents.
static func scan_source(text: String, file_label: String = "<snippet>") -> Array:
	var clean_lines: PackedStringArray = _strip_comments_and_strings(text)
	var hits: Array = []
	for pair in BANNED:
		var re := RegEx.new()
		re.compile(pair[1])
		for i in clean_lines.size():
			if re.search(clean_lines[i]) != null:
				hits.append("%s:%d %s" % [file_label, i + 1, pair[0]])
	return hits


static func _strip_comments_and_strings(text: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var in_triple: String = ""
	for raw_line in text.split("\n"):
		var line: String = raw_line
		if in_triple == "" and line.strip_edges().begins_with("##"):
			out.append("")
			continue
		var buf: String = ""
		var i: int = 0
		var n: int = line.length()
		var in_str: String = ""
		var str_has_chars: bool = false
		while i < n:
			var ch: String = line.substr(i, 1)
			if in_triple != "":
				if line.substr(i, 3) == in_triple:
					in_triple = ""
					i += 3
					continue
				i += 1
				continue
			if in_str != "":
				if ch == "\\" and i + 1 < n:
					str_has_chars = true
					i += 2
					continue
				if ch == in_str:
					buf += "\"_\"" if str_has_chars else "\"\""
					in_str = ""
					i += 1
					continue
				str_has_chars = true
				i += 1
				continue
			if ch == "#":
				break
			var tri: String = line.substr(i, 3)
			if tri == "\"\"\"" or tri == "'''":
				in_triple = tri
				buf += "\"_\""
				i += 3
				continue
			if ch == "\"" or ch == "'":
				in_str = ch
				str_has_chars = false
				i += 1
				continue
			buf += ch
			i += 1
		if in_str != "":
			buf += "\"_\""
		out.append(buf)
	return out


func _collect(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(d), out)
