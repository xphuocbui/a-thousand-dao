class_name TerminalIO
extends RefCounted
## Line-based console I/O for the debug terminal.

## Bytes asked of stdin per read.
const READ_SIZE := 4096
## Minimum UTF-8 byte size indicating OS.read_string_from_stdin stopped mid-line
## (covers POSIX fgets returning READ_SIZE - 1 = 4095 and multi-byte UTF-8 boundaries 4092-4095).
const CONTINUATION_MIN_BYTES := READ_SIZE - 4
## A read returning "" within this many ms did not wait for input.
const INSTANT_MS := 5
## Consecutive instant empty reads before declaring EOF in interactive vs protocol (--json / --stay-open) mode.
const INTERACTIVE_EOF_READS := 2
const PROTOCOL_EOF_READS := 32

## Emit ANSI colour codes.
var color: bool = false
## Echo input lines (useful when input comes from a file or pipe).
var echo: bool = false
## Structured NDJSON mode: suppresses ANSI codes, prompts, and echo; responses are emitted via [method emit_json].
var json_mode: bool = false
## Persistent protocol mode (--json / --stay-open / --repl / --batch-stdin): tolerates consecutive piped blank lines.
var protocol_mode: bool = false
## When true, [method read_line] refuses to consume stdin/scripted lines (guards interactive prompts during --json commands).
var block_interactive_reads: bool = false
## Set to true when a command called [method read_line] while [member block_interactive_reads] was active.
var interactive_read_blocked: bool = false
## ANSI-stripped prompt string passed to the first blocked [method read_line] call in the current command.
var interactive_prompt: String = ""
## When true, [method out] and [method emit_json] still populate [member captured] without printing to stdout.
var suppress_stdout: bool = false
## Lines queued from a command file or tests; consumed before stdin.
var scripted: Array = []
## When true, never touch stdin (tests); end of [member scripted] is end of input.
var scripted_only: bool = false
## Everything written, when [member capture] is on (tests).
var captured: PackedStringArray = PackedStringArray()
var capture: bool = false
## Reads raw stdin: (buffer_size) -> String. Replaced by tests with a fake.
var reader: Callable = func(size: int) -> String: return OS.read_string_from_stdin(size)
## Milliseconds clock used to tell an empty line from end of input. Replaced by tests.
var clock: Callable = func() -> int: return Time.get_ticks_msec()

var _buffer: String = ""
var _eof: bool = false
var _instant_empty_streak: int = 0
var _continuing_line: bool = false
var _buffering: bool = false
var _cmd_buffer: PackedStringArray = PackedStringArray()


## Begins capturing [method out] lines into an internal per-command buffer instead of printing them.
func begin_command_capture() -> void:
	_buffering = true
	_cmd_buffer.clear()
	interactive_read_blocked = false
	interactive_prompt = ""
	block_interactive_reads = json_mode


## Ends per-command capture and returns all lines written since [method begin_command_capture].
func end_command_capture() -> PackedStringArray:
	_buffering = false
	block_interactive_reads = false
	var lines: PackedStringArray = _cmd_buffer.duplicate()
	_cmd_buffer.clear()
	return lines


## Emits one compact NDJSON line to stdout (and [member captured] when [member capture] is true).
func emit_json(payload: Dictionary) -> void:
	var line: String = JSON.stringify(payload)
	if capture:
		captured.append(line)
	if not suppress_stdout:
		print(line)


## Strips ANSI SGR escape sequences ([code]\u001b[...m[/code]) from [param text].
static func strip_ansi(text: String) -> String:
	if not text.contains("\u001b"):
		return text
	var out: String = ""
	var i: int = 0
	var n: int = text.length()
	while i < n:
		if text.unicode_at(i) == 27 and i + 1 < n and text.unicode_at(i + 1) == 91:  # ESC '['
			i += 2
			while i < n:
				var ch: int = text.unicode_at(i)
				i += 1
				if (ch >= 65 and ch <= 90) or (ch >= 97 and ch <= 122):
					break
			continue
		out += text.substr(i, 1)
		i += 1
	return out


## Prints one line.
func out(text: String = "") -> void:
	if _buffering:
		_cmd_buffer.append(text)
		return
	if capture:
		captured.append(text)
	if not suppress_stdout:
		print(text)


## Prints several lines.
func out_lines(lines: Variant) -> void:
	for l in lines:
		out(str(l))


## Wraps text in an ANSI colour when colour is on (disabled in [member json_mode]).
func paint(text: String, ansi_code: String) -> String:
	if json_mode or not color or ansi_code == "":
		return text
	return "\u001b[%sm%s\u001b[0m" % [ansi_code, text]


## Reads one line (without the newline). Returns null at end of input or when interactive reads are blocked.
func read_line(prompt: String = "") -> Variant:
	if block_interactive_reads:
		interactive_read_blocked = true
		if interactive_prompt == "":
			interactive_prompt = strip_ansi(prompt).strip_edges()
		return null
	if not json_mode and prompt != "":
		printraw(prompt)
	if not scripted.is_empty():
		var line: String = scripted.pop_front()
		if not json_mode and (echo or prompt != ""):
			print(line)
		return line
	if scripted_only:
		return null
	while true:
		var nl: int = _buffer.find("\n")
		if nl != -1:
			var line2: String = _buffer.substr(0, nl).trim_suffix("\r")
			_buffer = _buffer.substr(nl + 1)
			if not json_mode and echo:
				print(line2)
			return line2
		if _eof:
			if _buffer != "":
				var rest: String = _buffer
				_buffer = ""
				return rest
			return null
		_fill()
	return null


## Reads one chunk of stdin into the buffer, restoring the newline the engine strips.
func _fill() -> void:
	var t: int = clock.call()
	var chunk: String = reader.call(READ_SIZE)
	var instant: bool = clock.call() - t <= INSTANT_MS
	if chunk == "" and _continuing_line:
		# Previous chunk ended right before the trailing newline (or EOF): finish that line without triggering EOF.
		_continuing_line = false
		_instant_empty_streak = 0
		_buffer += "\n"
		return
	if chunk == "" and instant:
		_instant_empty_streak += 1
		var eof_limit: int = PROTOCOL_EOF_READS if (json_mode or protocol_mode) else INTERACTIVE_EOF_READS
		if _instant_empty_streak >= eof_limit:
			_eof = true
			return
		_buffer += "\n"
		return
	_instant_empty_streak = 0
	# A read filling the buffer (or POSIX fgets returning READ_SIZE - 1, or UTF-8 boundary READ_SIZE - 4..READ_SIZE)
	# without a trailing newline stopped mid-line: do not inject a synthetic newline yet.
	var chunk_bytes: int = chunk.to_utf8_buffer().size()
	var is_continuation: bool = not chunk.ends_with("\n") and chunk_bytes >= CONTINUATION_MIN_BYTES
	_continuing_line = is_continuation
	_buffer += chunk + ("" if is_continuation else "\n")


## Loads lines from a text file into the scripted queue (blank lines and # comments skipped).
func queue_file(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	for line in f.get_as_text().split("\n"):
		var l: String = line.strip_edges()
		if l != "" and not l.begins_with("#"):
			scripted.append(l)
	return true


## Queues one verbatim command string into [member scripted]; returns true if non-empty.
func queue_command(cmd: String) -> bool:
	var l: String = cmd.strip_edges()
	if l == "" or l.begins_with("#"):
		return false
	scripted.append(l)
	return true


## Splits a semicolon-separated inline command list and queues each non-empty command; returns the count queued.
func queue_inline_commands(spec: String) -> int:
	var count: int = 0
	for raw_part in spec.split(";"):
		if queue_command(raw_part):
			count += 1
	return count
