class_name DebugConsole
extends PanelContainer
## Paradox / CK3-style Backtick (`) Developer Debug Console for fast playtesting of
## events, screens, fights / VFX / SFX, and live game state.
##
## Mounted as a top-anchored drop-down drawer (`z_index = 100`) on [MapScreen].
## Enabled when `OS.is_debug_build()` or `--debug-console` is passed in CLI args
## (or explicitly via [method set_enabled] in automated tests).
##
## Usage:
## [codeblock]
## var console := DebugConsole.new()
## console.configure(self, func(): return session, gd)
## console.set_enabled(true)
## var res: Dictionary = console.execute("state")
## [/codeblock]

## Emitted whenever the console opens or closes (`true` = open, `false` = closed).
signal toggled(is_now_open: bool)

const _DebugConsoleOps := preload("res://src/gameplay/session/debug_console_ops.gd")

const CONSOLE_BG := Color("#120D0A", 0.94)
const CONSOLE_BORDER := Color("#C9A25A")
const CONSOLE_RIM := Color("#4A3724")
const INPUT_BG := Color("#0B0806", 0.98)
const TEXT_INK := Color("#E8D9B5")
const TEXT_MUTED := Color("#A8987A")
const TEXT_BRASS := Color("#E2C070")
const TEXT_OK := Color("#7CE08A")
const TEXT_ERR := Color("#F07868")
const TEXT_INFO := Color("#8CC4F0")

const MAX_HISTORY: int = 80
const MAX_LIST_ROWS: int = 28

const _SCREEN_TARGETS: PackedStringArray = [
	"character",
	"dao_do",
	"sect",
	"inventory",
	"combat",
	"market",
	"beasts",
	"talismans",
	"refining",
	"alchemy",
	"abode",
	"rankings",
	"chronicle",
	"encyclopedia",
	"great_projects",
	"travel",
	"tribulation",
	"settings",
	"relationships",
	"quests",
	"provinces",
	"economy",
	"codex",
]

const _DUMMY_HP_MAX: float = 999999999.0
const _DUMMY_QI_MAX: float = 999999.0

const _DUMMY_ELEMENTS: PackedStringArray = [
	"fire",
	"ice",
	"earth",
	"metal",
	"wood",
	"water",
	"wind",
	"thunder",
	"chaos",
	"soul",
	"phys",
]

const _DUMMY_MODES: PackedStringArray = [
	"all",
	"tier1",
	"tier2",
	"tier3",
	"tier3_all",
	"fire",
	"ice",
	"earth",
	"metal",
	"wood",
	"water",
	"wind",
	"thunder",
	"chaos",
	"soul",
	"phys",
]

const _VARIETY_MODES: PackedStringArray = [
	"wood",
	"fire",
	"water",
	"earth",
	"metal",
	"ice",
	"wind",
	"thunder",
	"soul",
	"chaos",
	"phys",
	"support",
	"tier2",
	"tier3",
	"talismans",
]

const _VARIETY_TALISMAN_TEMPLATES: PackedStringArray = [
	"hoa_cau",
	"kim_cuong",
	"thanh_tam",
	"liet_hoa_phu",
	"canh_kim_phu",
	"doc_sat_phu",
	"thiet_cot_phu",
	"huyen_thuan_phu",
	"than_hanh",
	"an_than",
	"suc_dia",
	"pha_canh",
]

const _DUMMY_ALL_CURATED: PackedStringArray = [
	"answering-cut",
	"apricot-second-spring",
	"flint-volley",
	"ice-toll-stamp",
	"a-thousand-sleeves",
	"ambush-talisman",
	"aftershock-slam",
	"earth-mountain-presses-sky",
	"metal-golden-coin-rain",
	"corona-lance-of-totality",
	"stilled-instant",
	"water-abyss-seal-descends",
	"wind-heron-takes-wing",
	"tribulation-seal",
	"blade-thousand-cut-return",
	"ash-feather-gale",
	"umbral-eclipse-shroud",
	"soul-song-seal-thousand-string-dirge",
	"returning-light",
	"penumbra-mirror-ward",
]

const _COMMAND_ORDER: PackedStringArray = [
	"help",
	"clear",
	"state",
	"whoami",
	"open",
	"event",
	"fight",
	"vfx",
	"vfx_flipbook",
	"ward",
	"realm",
	"stones",
	"add_stones",
	"dao_points",
	"mastery_points",
	"heal",
	"tp",
	"flag",
	"advance",
	"audio",
	"give_item",
]

const _COMMAND_DOCS: Dictionary = {
	"help": {
		"cat": "General",
		"usage": "help [cmd]",
		"desc": "List all commands grouped by category, or detailed usage for one command.",
	},
	"clear": {
		"cat": "General",
		"usage": "clear",
		"desc": "Clear the console output log.",
	},
	"state": {
		"cat": "General",
		"usage": "state",
		"desc": "Print player name, realm/stage, stones, place/province, arts, wards, companions, and clock.",
	},
	"whoami": {
		"cat": "General",
		"usage": "whoami",
		"desc": "Alias for `state`.",
	},
	"open": {
		"cat": "Navigation & UI",
		"usage": "open <screen|list>",
		"desc": "Open any game window/screen (character, dao_do, sect, inventory, combat, market, beasts, talismans, refining, alchemy, abode, rankings, chronicle, encyclopedia, great_projects, travel, tribulation, settings).",
	},
	"event": {
		"cat": "Events & Story",
		"usage": "event <id|list [query]>",
		"desc": "Search stories/templates (`event list [query]`) or immediately trigger & open event/story `<id>`.",
	},
	"fight": {
		"cat": "Combat & VFX/SFX",
		"usage": "fight <tier3|dummy|variety|clash|support|wards|polish|tribulation|blind|random> [mode|boss_id|list] [all]",
		"desc": "Launch a Tier-3 showcase duel, Infinite-HP Training Dummy (`fight dummy [all|tier1|tier2|tier3|tier3_all|<element>]`), Variety Audition (`fight variety [wood|fire|water|earth|metal|ice|wind|thunder|soul|chaos|phys|support|tier2|tier3|talismans] [all]`), Simultaneous Both-Sides Multi-Skill Clash (`fight clash`), Support/Heal/Stance/Buff/Cleanse/Curse/Stacking Showcase (`fight support`), Stacked Wards Showcase (`fight wards`), Combat A VFX Polish Showcase (`fight polish`), Act XI Heavenly Tribulation boss duel (`fight tribulation [boss_id|random|list]`), Blind encounter, or NPC practice fight.",
	},
	"vfx": {
		"cat": "Combat & VFX/SFX",
		"usage": "vfx <art_id|tribulation|list [query]> [A|B]",
		"desc": "List all 634 arts or audition any art's FightVfxLayer + CombatSfxMixer live while FightScreen is open.",
	},
	"vfx_flipbook": {
		"cat": "Combat & VFX/SFX",
		"usage": "vfx_flipbook <path> [cols] [rows] [A|B] [duration_ms]",
		"desc": "Audition a Prototype B WebP flipbook sprite-sheet live on FightScreen via vfx_flipbook.gdshader.",
	},
	"ward": {
		"cat": "Combat & VFX/SFX",
		"usage": "ward <raise|absorb|crack|shatter|clear> [A|B] [ward_id]",
		"desc": "Trigger Option B Ward Mandala states & reactive shatter while FightScreen is open.",
	},
	"realm": {
		"cat": "Character & World",
		"usage": "realm <1..6|name> [stage]",
		"desc": "Set player realm (1=Luyện Khí .. 5=Hóa Thần) and optional stage (0..3 or early/mid/late/peak).",
	},
	"stones": {
		"cat": "Character & World",
		"usage": "stones <amount>",
		"desc": "Set player spirit stones (linh thạch) to an exact amount.",
	},
	"add_stones": {
		"cat": "Character & World",
		"usage": "add_stones <delta>",
		"desc": "Add (or subtract) spirit stones (linh thạch).",
	},
	"dao_points": {
		"cat": "Character & World",
		"usage": "dao_points <delta>",
		"desc": "Add (or subtract, clamped >= 0) Đạo Đồ points (`tree_points`, shared with Side Trees & The Way). Alias: `dp`. Cluster Mastery budget is realm-derived; use `realm <1..5>` to unlock more mastery slots.",
	},
	"mastery_points": {
		"cat": "Character & World",
		"usage": "mastery_points <delta>",
		"desc": "Add (or subtract, clamped >= spent) bonus Cluster Mastery points (`bonus_mastery_points`) at any realm. Alias: `mp`.",
	},
	"heal": {
		"cat": "Character & World",
		"usage": "heal",
		"desc": "Restore player vitality (100%), clear pill toxicity & heart demon, refresh lifespan & qi.",
	},
	"tp": {
		"cat": "Character & World",
		"usage": "tp <place_id|province_id|list [query]>",
		"desc": "List places or teleport the player to any place ID, province ID, or place name.",
	},
	"flag": {
		"cat": "Character & World",
		"usage": "flag <list|get|set|clear> [key] [value]",
		"desc": "Inspect or mutate player/world flags (prefix `world:` for world scope; default is player scope).",
	},
	"advance": {
		"cat": "Character & World",
		"usage": "advance <turns>",
		"desc": "Advance 1..20 seasons cleanly and refresh HUD/events.",
	},
	"give_item": {
		"cat": "Character & World",
		"usage": "give_item <item_id|list [query]> [count]",
		"desc": "Search items or add herbs, pills, materials, treasures, talismans, or named artifacts to inventory.",
	},
	"audio": {
		"cat": "Audio",
		"usage": "audio <status|sfx <cue>|ui <cue>|skip>",
		"desc": "Inspect active music track, skip music, or audition any SFX/UI cue via AudioManager.",
	},
}

var _host: Node = null
var _session_getter: Callable = Callable()
var _gd: GameData = null
var _enabled: bool = false

var _mono_font: SystemFont = null
var _title_lbl := Label.new()
var _status_lbl := Label.new()
var _log := RichTextLabel.new()
var _prompt_lbl := Label.new()
var _input_edit := LineEdit.new()
var _hint_lbl := Label.new()

var _history: Array[String] = []
var _history_idx: int = -1
var _history_draft: String = ""
var _log_plain: Array[String] = []


func _init() -> void:
	name = "DebugConsole"
	visible = false
	z_as_relative = false
	z_index = 100
	mouse_filter = Control.MOUSE_FILTER_STOP
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 0.45
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0

	_mono_font = SystemFont.new()
	_mono_font.font_names = PackedStringArray(["Cascadia Mono", "Consolas", "JetBrains Mono", "DejaVu Sans Mono", "Courier New", "monospace"])
	_mono_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY

	var root_sb := StyleBoxFlat.new()
	root_sb.bg_color = CONSOLE_BG
	root_sb.border_color = CONSOLE_BORDER
	root_sb.border_width_left = 0
	root_sb.border_width_top = 0
	root_sb.border_width_right = 0
	root_sb.border_width_bottom = 2
	root_sb.content_margin_left = 14.0
	root_sb.content_margin_right = 14.0
	root_sb.content_margin_top = 8.0
	root_sb.content_margin_bottom = 8.0
	root_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	root_sb.shadow_size = 10
	root_sb.shadow_offset = Vector2(0, 4)
	add_theme_stylebox_override(&"panel", root_sb)

	var vbox := VBoxContainer.new()
	vbox.name = "ConsoleVBox"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override(&"separation", 6)
	add_child(vbox)

	# Header bar
	var hdr := HBoxContainer.new()
	hdr.name = "ConsoleHeader"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(hdr)

	_title_lbl.name = "ConsoleTitle"
	_title_lbl.text = "DEBUG CONSOLE"
	_title_lbl.add_theme_font_override(&"font", _mono_font)
	_title_lbl.add_theme_font_size_override(&"font_size", 13)
	_title_lbl.add_theme_color_override(&"font_color", TEXT_BRASS)
	hdr.add_child(_title_lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(spacer)

	_status_lbl.name = "ConsoleStatus"
	_status_lbl.text = "DEV MODE"
	_status_lbl.add_theme_font_override(&"font", _mono_font)
	_status_lbl.add_theme_font_size_override(&"font_size", 12)
	_status_lbl.add_theme_color_override(&"font_color", TEXT_MUTED)
	hdr.add_child(_status_lbl)

	# Output log
	var log_frame := PanelContainer.new()
	log_frame.name = "ConsoleLogFrame"
	log_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var log_sb := StyleBoxFlat.new()
	log_sb.bg_color = Color("#0D0907", 0.85)
	log_sb.border_color = CONSOLE_RIM
	log_sb.set_border_width_all(1)
	log_sb.set_corner_radius_all(3)
	log_sb.set_content_margin_all(8.0)
	log_frame.add_theme_stylebox_override(&"panel", log_sb)
	vbox.add_child(log_frame)

	_log.name = "ConsoleOutput"
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.fit_content = false
	_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.add_theme_font_override(&"normal_font", _mono_font)
	_log.add_theme_font_override(&"mono_font", _mono_font)
	_log.add_theme_font_override(&"bold_font", _mono_font)
	_log.add_theme_font_size_override(&"normal_font_size", 13)
	_log.add_theme_font_size_override(&"mono_font_size", 13)
	_log.add_theme_font_size_override(&"bold_font_size", 13)
	_log.add_theme_color_override(&"default_color", TEXT_INK)
	log_frame.add_child(_log)

	# Input row
	var input_row := HBoxContainer.new()
	input_row.name = "ConsoleInputRow"
	input_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_row.add_theme_constant_override(&"separation", 6)
	vbox.add_child(input_row)

	_prompt_lbl.name = "ConsolePrompt"
	_prompt_lbl.text = ">"
	_prompt_lbl.add_theme_font_override(&"font", _mono_font)
	_prompt_lbl.add_theme_font_size_override(&"font_size", 15)
	_prompt_lbl.add_theme_color_override(&"font_color", TEXT_BRASS)
	_prompt_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	input_row.add_child(_prompt_lbl)

	_input_edit.name = "ConsoleInput"
	_input_edit.placeholder_text = "Enter command (type `help` for commands)..."
	_input_edit.caret_blink = true
	_input_edit.keep_editing_on_text_submit = true
	_input_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input_edit.custom_minimum_size = Vector2(0, 30)
	_input_edit.add_theme_font_override(&"font", _mono_font)
	_input_edit.add_theme_font_size_override(&"font_size", 14)
	_input_edit.add_theme_color_override(&"font_color", TEXT_INK)
	_input_edit.add_theme_color_override(&"font_placeholder_color", Color("#7A6C56"))
	_input_edit.add_theme_color_override(&"caret_color", CONSOLE_BORDER)
	var inp_sb := StyleBoxFlat.new()
	inp_sb.bg_color = INPUT_BG
	inp_sb.border_color = CONSOLE_RIM
	inp_sb.set_border_width_all(1)
	inp_sb.set_corner_radius_all(3)
	inp_sb.content_margin_left = 8.0
	inp_sb.content_margin_right = 8.0
	inp_sb.content_margin_top = 4.0
	inp_sb.content_margin_bottom = 4.0
	var inp_focus := inp_sb.duplicate() as StyleBoxFlat
	inp_focus.border_color = CONSOLE_BORDER
	_input_edit.add_theme_stylebox_override(&"normal", inp_sb)
	_input_edit.add_theme_stylebox_override(&"focus", inp_focus)
	_input_edit.text_submitted.connect(_on_input_submitted)
	_input_edit.text_changed.connect(_on_input_text_changed)
	input_row.add_child(_input_edit)

	# Hint bar
	_hint_lbl.name = "ConsoleHint"
	_hint_lbl.text = "Tab: autocomplete · ↑/↓: history · ` / Esc: close"
	_hint_lbl.add_theme_font_override(&"font", _mono_font)
	_hint_lbl.add_theme_font_size_override(&"font_size", 11)
	_hint_lbl.add_theme_color_override(&"font_color", TEXT_MUTED)
	vbox.add_child(_hint_lbl)

	_append_bbcode("[color=#C9A25A]Developer Console ready.[/color] Type [color=#E8D9B5]help[/color] for commands.", "Developer Console ready. Type help for commands.")


## Configures the console with its [param host] screen (e.g. [MapScreen]), a [param session_getter]
## returning the active [GameSession], and the loaded [GameData] [param gd].
func configure(host: Node, session_getter: Callable, gd: GameData) -> void:
	_host = host
	_session_getter = session_getter
	_gd = gd
	_refresh_status_badge()


## Enables or disables the console (disabling while open closes it cleanly).
func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not _enabled and visible:
		close()


## Returns true when the debug console is enabled and may be toggled.
func is_enabled() -> bool:
	return _enabled


## Toggles the debug console open or closed when enabled.
func toggle() -> void:
	if not _enabled:
		return
	if visible:
		close()
	else:
		open()


## Opens the debug console drawer and focuses the command input line.
func open() -> void:
	if not _enabled:
		return
	if visible:
		_focus_input()
		return
	visible = true
	_strip_stray_backtick()
	_refresh_status_badge()
	_reset_hint()
	_focus_input()
	toggled.emit(true)


## Closes the debug console drawer and releases focus from the command input line.
func close() -> void:
	if not visible:
		return
	visible = false
	if _input_edit.has_focus():
		_input_edit.release_focus()
	toggled.emit(false)


## Returns true while the debug console drawer is currently visible/open.
func is_open() -> bool:
	return visible


## Returns the list of all canonical command names registered on this console.
func available_commands() -> PackedStringArray:
	return _COMMAND_ORDER.duplicate()


## Returns the command input [LineEdit] node (for tests and accessibility wiring).
func input_line_edit() -> LineEdit:
	return _input_edit


## Returns the plain-text log history currently displayed in the console output.
func log_text() -> String:
	return "\n".join(_log_plain)


## Returns the recorded command history (oldest first).
func history() -> PackedStringArray:
	return PackedStringArray(_history)


## Processes console key events (backtick toggle, Esc close, Tab autocomplete, Up/Down history).
## Returns true when the event was handled and should be consumed by the caller.
func handle_key_event(event: InputEvent) -> bool:
	if not (event is InputEventKey):
		return false
	var ke: InputEventKey = event as InputEventKey
	if not ke.pressed:
		return false
	var is_backtick: bool = (
		ke.physical_keycode == KEY_QUOTELEFT
		or ke.keycode == KEY_QUOTELEFT
		or (ke.unicode == 96 and not ke.ctrl_pressed and not ke.alt_pressed)
	)
	if is_backtick:
		if not _enabled:
			return false
		if not ke.echo:
			toggle()
		return true
	if not visible:
		return false
	if ke.physical_keycode == KEY_ESCAPE or ke.keycode == KEY_ESCAPE:
		if not ke.echo:
			close()
		return true
	if ke.physical_keycode == KEY_TAB or ke.keycode == KEY_TAB:
		_apply_tab_complete()
		return true
	if ke.physical_keycode == KEY_UP or ke.keycode == KEY_UP:
		_step_history(-1)
		return true
	if ke.physical_keycode == KEY_DOWN or ke.keycode == KEY_DOWN:
		_step_history(1)
		return true
	return false


func _input(event: InputEvent) -> void:
	if handle_key_event(event):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


## Computes Tab autocomplete for [param input_text], returning
## `{"completed": String, "matches": PackedStringArray}` without mutating UI state.
func autocomplete(input_text: String) -> Dictionary:
	var raw: String = input_text
	var trimmed_left: String = raw.strip_edges(true, false)
	if trimmed_left == "":
		return {"completed": "", "matches": available_commands()}
	var trailing_space: bool = raw.ends_with(" ")
	var tokens: PackedStringArray = _split_tokens(trimmed_left)
	if tokens.is_empty():
		return {"completed": "", "matches": available_commands()}

	var cmd: String = tokens[0].to_lower()
	# Completing command name (single token, no trailing space)
	if tokens.size() == 1 and not trailing_space:
		var matches: PackedStringArray = _prefix_matches(_COMMAND_ORDER, cmd)
		var completed: String = raw
		if matches.size() == 1:
			completed = matches[0] + " "
		elif matches.size() > 1:
			var lcp: String = _common_prefix(matches)
			if lcp.length() > cmd.length():
				completed = lcp
		return {"completed": completed, "matches": matches}

	# Completing argument
	var arg_prefix: String = "" if trailing_space else tokens[tokens.size() - 1]
	var arg_index: int = tokens.size() if trailing_space else (tokens.size() - 1)
	var candidates: PackedStringArray = _arg_candidates(cmd, arg_index, tokens)
	var arg_matches: PackedStringArray = _prefix_matches(candidates, arg_prefix)
	var base_tokens: Array[String] = []
	var keep_count: int = tokens.size() if trailing_space else (tokens.size() - 1)
	for i in keep_count:
		base_tokens.append(tokens[i])
	var prefix_str: String = " ".join(base_tokens) + " "
	var out_str: String = raw
	if arg_matches.size() == 1:
		var chosen: String = arg_matches[0]
		if chosen.contains(" "):
			chosen = "\"%s\"" % chosen
		out_str = prefix_str + chosen
	elif arg_matches.size() > 1:
		var lcp2: String = _common_prefix(arg_matches)
		if lcp2.length() > arg_prefix.length():
			out_str = prefix_str + lcp2
	return {"completed": out_str, "matches": arg_matches}


## Parses and executes a single console command line [param line].
## Returns `{"ok": bool, "output": String, "cmd": String}` for deterministic verification.
func execute(line: String) -> Dictionary:
	var trimmed: String = line.strip_edges()
	if trimmed == "":
		return {"ok": true, "output": "", "cmd": ""}
	_push_history(trimmed)
	_append_bbcode("[color=#C9A25A]> %s[/color]" % _escape_bbcode(trimmed), "> " + trimmed)

	var tokens: PackedStringArray = _split_tokens(trimmed)
	if tokens.is_empty():
		return {"ok": true, "output": "", "cmd": ""}
	var cmd: String = tokens[0].to_lower()
	var args: Array[String] = []
	for i in range(1, tokens.size()):
		args.append(tokens[i])

	var res: Dictionary
	match cmd:
		"help", "?":
			res = _cmd_help(args)
		"clear", "cls":
			res = _cmd_clear()
		"state", "whoami":
			res = _cmd_state()
		"open":
			res = _cmd_open(args)
		"event":
			res = _cmd_event(args)
		"fight":
			res = _cmd_fight(args)
		"vfx":
			res = _cmd_vfx(args)
		"vfx_flipbook":
			res = _cmd_vfx_flipbook(args)
		"ward":
			res = _cmd_ward(args)
		"realm":
			res = _cmd_realm(args)
		"stones":
			res = _cmd_stones(args, false)
		"add_stones":
			res = _cmd_stones(args, true)
		"dao_points", "dp":
			res = _cmd_dao_points(args)
		"mastery_points", "mp":
			res = _cmd_mastery_points(args)
		"heal":
			res = _cmd_heal()
		"tp":
			res = _cmd_tp(args)
		"flag":
			res = _cmd_flag(args)
		"advance":
			res = _cmd_advance(args)
		"audio":
			res = _cmd_audio(args)
		"give_item":
			res = _cmd_give_item(args)
		_:
			res = _err("Unknown command '%s'. Type `help` for a list of commands." % cmd)

	res["cmd"] = cmd
	var out_txt: String = str(res.get("output", ""))
	if cmd != "clear" and out_txt != "":
		var color_hex: String = "#7CE08A" if bool(res.get("ok", false)) else "#F07868"
		if bool(res.get("info", false)):
			color_hex = "#E8D9B5"
		_append_bbcode("[color=%s]%s[/color]" % [color_hex, _escape_bbcode(out_txt)], out_txt)
	_refresh_status_badge()
	return {"ok": bool(res.get("ok", false)), "output": out_txt, "cmd": cmd}


# --- Commands -----------------------------------------------------------------


func _cmd_help(args: Array[String]) -> Dictionary:
	if not args.is_empty():
		var target: String = args[0].to_lower()
		if not _COMMAND_DOCS.has(target):
			return _err("Unknown command '%s'." % target)
		var d: Dictionary = _COMMAND_DOCS[target]
		return _info("%s\n  Usage: %s\n  %s" % [target, str(d.usage), str(d.desc)])
	var categories: Array[String] = [
		"General",
		"Navigation & UI",
		"Events & Story",
		"Combat & VFX/SFX",
		"Character & World",
		"Audio",
	]
	var lines: Array[String] = ["Available Debug Commands (type `help <cmd>` for details):"]
	for cat in categories:
		lines.append(" [%s]" % cat)
		for cname in _COMMAND_ORDER:
			var d: Dictionary = _COMMAND_DOCS.get(cname, {})
			if str(d.get("cat", "")) == cat:
				lines.append("   %-44s %s" % [str(d.get("usage", cname)), str(d.get("desc", ""))])
	return _info("\n".join(lines))


func _cmd_clear() -> Dictionary:
	_log.clear()
	_log_plain.clear()
	return {"ok": true, "output": ""}


func _cmd_state() -> Dictionary:
	var s: GameSession = _session()
	var gd: GameData = _data(s)
	var res: Dictionary = _DebugConsoleOps.state_lines(s, gd)
	if not bool(res.get("ok", false)):
		return _err(str(res.get("error", "No active GameSession or player.")))
	return _info("\n".join(res.get("lines", [])))


func _cmd_open(args: Array[String]) -> Dictionary:
	if args.is_empty() or args[0].to_lower() == "list":
		return _info("Openable screens:\n  " + ", ".join(_SCREEN_TARGETS))
	var target: String = args[0].to_lower()
	if _host == null or not is_instance_valid(_host):
		return _err("No host MapScreen attached.")
	if _host.has_method(&"debug_open_screen"):
		var r_v: Variant = _host.call(&"debug_open_screen", target)
		if r_v is Dictionary:
			var r: Dictionary = r_v as Dictionary
			return _ok(str(r.get("output", "Opened %s." % target))) if bool(r.get("ok", false)) else _err(str(r.get("output", "Failed to open %s." % target)))
	return _err("Host does not expose debug_open_screen().")


func _cmd_event(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	var gd: GameData = _data(s)
	if gd == null:
		return _err("GameData unavailable.")
	if args.is_empty() or args[0].to_lower() == "list":
		var query: String = " ".join(args.slice(1)).to_lower() if args.size() > 1 else ""
		var matches: Array[String] = []
		var stories_arr: Array = Array(gd.file("events_stories").get("stories", [])) if gd.registry.has_file("events_stories") else []
		for raw_st in stories_arr:
			if raw_st is Dictionary:
				var sd: Dictionary = raw_st as Dictionary
				var sid: String = str(sd.get("id", ""))
				var sname: String = str(sd.get("name", ""))
				if query == "" or sid.to_lower().contains(query) or sname.to_lower().contains(query):
					matches.append("[story] %-36s %s" % [sid, sname])
		var tpl_arr: Array = Array(gd.file("events_templates").get("templates", [])) if gd.registry.has_file("events_templates") else []
		for raw_t in tpl_arr:
			if raw_t is Dictionary:
				var td: Dictionary = raw_t as Dictionary
				var tid: String = str(td.get("id", ""))
				var ttitle: String = _raw_text_preview(td.get("title", ""))
				if query == "" or tid.to_lower().contains(query) or ttitle.to_lower().contains(query):
					matches.append("[event] %-36s %s" % [tid, ttitle])
		if matches.is_empty():
			return _info("No events or stories matched '%s'." % query)
		var shown: Array[String] = matches.slice(0, mini(matches.size(), MAX_LIST_ROWS))
		var hdr: String = "Events & Stories (%d matches%s):" % [matches.size(), ", showing first %d" % shown.size() if matches.size() > shown.size() else ""]
		return _info(hdr + "\n  " + "\n  ".join(shown))

	var ev_id: String = args[0]
	var triggered: Dictionary = _DebugConsoleOps.trigger_event_or_story(s, ev_id)
	if not bool(triggered.get("ok", false)):
		return _err(str(triggered.get("error", "Could not trigger '%s'." % ev_id)))
	_refresh_host()
	if _host != null and _host.has_method(&"debug_show_pending_event"):
		_host.call(&"debug_show_pending_event")
	return _ok("Triggered %s '%s': %s" % [str(triggered.get("kind", "event")), ev_id, str(triggered.get("title", ev_id))])


func _cmd_fight(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	var gd: GameData = _data(s)
	var fs: FightScreen = _fight_screen()
	if fs == null:
		return _err("FightScreen unavailable on host.")
	var mode: String = args[0].to_lower() if not args.is_empty() else "random"

	if mode == "tier3":
		var dto: Dictionary = _build_tier3_showcase_fight(s, gd)
		_open_fight_on_host(dto, "Tier-3 Apex Showcase Duel")
		return _ok("Launched Tier-3 Showcase Duel (%d events, Wards + Companions + Tier-2/3 Arts)." % Array(dto.get("rows", [])).size())

	if mode == "dummy":
		var sub_mode: String = args[1].to_lower() if args.size() > 1 else "all"
		var norm_mode: String = _normalize_dummy_mode(sub_mode)
		if norm_mode == "":
			return _err("Unknown dummy mode '%s'. Usage: fight dummy [all|tier1|tier2|tier3|tier3_all|<element>]\n  Valid: %s" % [
				sub_mode, ", ".join(_DUMMY_MODES)
			])
		var dto_d: Dictionary = _build_dummy_showcase_dto(gd, norm_mode, s)
		var arts_cnt: int = Array(Dictionary(dto_d.get("a", {})).get("arts", [])).size()
		var ev_cnt: int = Array(dto_d.get("rows", [])).size()
		var secs: float = float(dto_d.get("seconds", 0.0))
		_open_fight_on_host(dto_d, "Training Dummy — %s (%d Arts)" % [_dummy_mode_label(norm_mode), arts_cnt])
		return _ok("Launched Training Dummy (%s): %d arts, %d events, %.1fs (Dummy HP: 999,999,999)." % [
			norm_mode, arts_cnt, ev_cnt, secs
		])

	if mode == "variety":
		var v_sub: String = args[1].to_lower() if args.size() > 1 else "wood"
		var v_norm: String = _normalize_variety_mode(v_sub)
		if v_norm == "":
			return _err("Unknown variety mode '%s'. Usage: fight variety [%s] [all]" % [
				v_sub, "|".join(_VARIETY_MODES)
			])
		var want_all: bool = args.size() > 2 and args[2].to_lower() == "all"
		var v_limit: int = 60 if want_all else 14
		var dto_v: Dictionary = _build_variety_showcase_dto(gd, v_norm, s, v_limit)
		var v_cnt: int = int(dto_v.get("variety_count", v_limit))
		var ev_cnt_v: int = Array(dto_v.get("rows", [])).size()
		var secs_v: float = float(dto_v.get("seconds", 0.0))
		_open_fight_on_host(dto_v, "Variety Showcase — %s (%d Abilities)" % [_variety_mode_label(v_norm), v_cnt])
		return _ok("Launched Variety Showcase (%s%s): %d abilities @1,650 ms spacing, %d events, %.1fs (Dummy HP: 999,999,999)." % [
			v_norm, " all" if want_all else "", v_cnt, ev_cnt_v, secs_v
		])

	if mode == "clash":
		var dto_c: Dictionary = _build_clash_showcase_dto(gd, s)
		var a_cnt: int = Array(Dictionary(dto_c.get("a", {})).get("arts", [])).size()
		var b_cnt: int = Array(Dictionary(dto_c.get("b", {})).get("arts", [])).size()
		var ev_cnt_c: int = Array(dto_c.get("rows", [])).size()
		var secs_c: float = float(dto_c.get("seconds", 0.0))
		_open_fight_on_host(dto_c, "Simultaneous Clash — 4 Waves (%d vs %d Arts)" % [a_cnt, b_cnt])
		return _ok("Launched Simultaneous Multi-Skill Clash: %d vs %d arts, 4 escalating waves, %d events, %.1fs (Both Sides HP: 999,999,999)." % [
			a_cnt, b_cnt, ev_cnt_c, secs_c
		])

	if mode == "support":
		var dto_s: Dictionary = _build_support_showcase_dto(gd, s)
		var s_cnt: int = Array(Dictionary(dto_s.get("a", {})).get("arts", [])).size()
		var ev_cnt_s: int = Array(dto_s.get("rows", [])).size()
		var secs_s: float = float(dto_s.get("seconds", 0.0))
		_open_fight_on_host(dto_s, "Support, Stance, Curse & Status VFX Showcase (%d Arts)" % s_cnt)
		return _ok("Launched Support & Status VFX Showcase: %d arts (Heals, Stances, Buffs, Cleanses, Curses, DoT Ticks, Reflect), %d events, %.1fs (Both Sides HP: 999,999,999)." % [
			s_cnt, ev_cnt_s, secs_s
		])

	if mode == "wards":
		var dto_w: Dictionary = _build_wards_showcase_dto(gd, s)
		var ev_cnt_w: int = Array(dto_w.get("rows", [])).size()
		var secs_w: float = float(dto_w.get("seconds", 0.0))
		_open_fight_on_host(dto_w, "Stacked Wards & Cinema VFX Showcase (3 vs 2 Layers)")
		return _ok("Launched Stacked Wards Showcase: Side A (3 stacked wards) vs Side B (2 stacked wards), %d events, %.1fs." % [
			ev_cnt_w, secs_w
		])

	if mode == "polish":
		var dto_p: Dictionary = _build_polish_showcase_dto(gd, s)
		var ev_cnt_p: int = Array(dto_p.get("rows", [])).size()
		var secs_p: float = float(dto_p.get("seconds", 0.0))
		_open_fight_on_host(dto_p, "Combat A VFX Polish Showcase (All 6 Features)")
		return _ok("Launched Combat A VFX Polish Showcase: Auras + Dragon/Insect Companions + Feed/Bank/Step/Empower/Cull + PB Seal Snap + Movement/Heal/Escape + Snow Weather (%d events, %.1fs)." % [
			ev_cnt_p, secs_p
		])

	if mode == "tribulation":
		var sub_q: String = " ".join(args.slice(1)).strip_edges() if args.size() > 1 else "random"
		if sub_q.to_lower() == "list":
			var list_res: Dictionary = _DebugConsoleOps.list_tribulation_bosses(s, gd)
			if not bool(list_res.get("ok", false)):
				return _err(str(list_res.get("error", "Tribulation boss catalog unavailable.")))
			var blines: Array = Array(list_res.get("lines", []))
			return _info("Heavenly Tribulation Bosses (%d total):\n%s" % [blines.size(), "\n".join(blines)])
		var dto_t: Dictionary = _DebugConsoleOps.build_tribulation_fight(s, sub_q, gd)
		if not bool(dto_t.get("ok", false)) and sub_q.to_lower() == "random" and gd != null:
			var raw_bosses: Array = Array(gd.file("tribulation_bosses").get("bosses", []))
			for raw_b in raw_bosses:
				if not (raw_b is Dictionary):
					continue
				var bid_fb: String = str((raw_b as Dictionary).get("id", ""))
				if bid_fb == "":
					continue
				var retry_dto: Dictionary = _DebugConsoleOps.build_tribulation_fight(s, bid_fb, gd)
				if bool(retry_dto.get("ok", false)):
					dto_t = retry_dto
					break
		if not bool(dto_t.get("ok", false)):
			return _err(str(dto_t.get("error", "Could not build tribulation fight.")))
		var b_name: String = str(dto_t.get("boss_name", dto_t.get("boss_id", "Tribulation Boss")))
		var b_id: String = str(dto_t.get("boss_id", ""))
		_open_fight_on_host(dto_t, "Heavenly Tribulation — %s (Wave 1/3)" % b_name)
		return _ok("Launched Heavenly Tribulation vs %s (%s): %d events, %.1fs, winner=%s." % [
			b_name,
			b_id,
			Array(dto_t.get("rows", [])).size(),
			float(dto_t.get("seconds", 0.0)),
			str(dto_t.get("winner", "")),
		])

	if not _DebugConsoleOps.has_player(s):
		return _err("No active GameSession for NPC fight.")

	if mode == "blind":
		var pid_b: String = _DebugConsoleOps.pick_npc_id(s, args[1] if args.size() > 1 else "random")
		if pid_b == "":
			return _err("No living NPC found for blind encounter.")
		var f_b: Dictionary = GameQuery.practice_fight(s, pid_b, {"situation": "blind"})
		if not bool(f_b.get("ok", false)):
			return _err(str(f_b.get("reason", "Blind fight could not run.")))
		f_b["blind"] = true
		_open_fight_on_host(f_b, "Blind Encounter")
		return _ok("Launched Blind Encounter vs %s (%s)." % [str(Dictionary(f_b.get("b", {})).get("name", pid_b)), pid_b])

	var target_query: String = " ".join(args) if not args.is_empty() else "random"
	var pid: String = _DebugConsoleOps.pick_npc_id(s, target_query)
	if pid == "":
		return _err("No living NPC matched '%s'." % target_query)
	var f: Dictionary = GameQuery.practice_fight(s, pid)
	if not bool(f.get("ok", false)):
		return _err(str(f.get("reason", "Practice fight could not run.")))
	_open_fight_on_host(f, "Practice Fight (Debug)")
	return _ok("Launched Practice Fight vs %s (%s)." % [str(Dictionary(f.get("b", {})).get("name", pid)), pid])


func _cmd_vfx(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	var gd: GameData = _data(s)
	var lib_arts: Dictionary = _combat_library_arts(gd)
	var vfx_arts: Dictionary = _vfx_recipe_arts(gd)

	if args.is_empty() or args[0].to_lower() == "list":
		var query: String = " ".join(args.slice(1)).to_lower() if args.size() > 1 else ""
		var keys: Array[String] = []
		for k in lib_arts.keys():
			var ks: String = str(k)
			var aname: String = str(Dictionary(lib_arts[k]).get("name", "")) if lib_arts[k] is Dictionary else ""
			if query == "" or ks.to_lower().contains(query) or aname.to_lower().contains(query):
				keys.append(ks)
		keys.sort()
		if keys.is_empty():
			return _info("No combat arts matched '%s'." % query)
		var rows_out: Array[String] = []
		var limit: int = mini(keys.size(), MAX_LIST_ROWS)
		for i in limit:
			var aid: String = keys[i]
			var arec: Dictionary = lib_arts.get(aid, {}) if lib_arts.get(aid) is Dictionary else {}
			var vrec: Dictionary = vfx_arts.get(aid, {}) if vfx_arts.get(aid) is Dictionary else {}
			var tier_s: String = "T%d" % int(vrec.get("tier", 1)) if not vrec.is_empty() else "T?"
			rows_out.append("  %-34s [%s] %s" % [aid, tier_s, str(arec.get("name", ""))])
		var hdr: String = "Combat Arts (%d matches of %d%s; also `tribulation`):" % [
			keys.size(),
			lib_arts.size(),
			", showing first %d" % limit if keys.size() > limit else "",
		]
		return _info(hdr + "\n" + "\n".join(rows_out))

	var fs: FightScreen = _fight_screen()
	if fs == null or not fs.visible:
		return _err("FightScreen must be open to trigger VFX (run `fight tier3` first).")
	var vl: FightVfxLayer = fs.vfx_layer()
	var sm: CombatSfxMixer = fs.sfx_mixer()
	if vl == null:
		return _err("FightVfxLayer unavailable.")

	var raw_art: String = args[0]
	var side_arg: String = args[1].to_upper() if args.size() > 1 else "A"
	var caster_side: String = "B" if side_arg == "B" else "A"
	var target_side: String = "A" if caster_side == "B" else "B"

	if raw_art.to_lower() in ["tribulation", "tribulation_strike"]:
		var tres: Dictionary = vl.play_tribulation_strike(target_side, {"art_name": "Heavenly Tribulation", "element": "thunder"})
		var sres: Dictionary = sm.play_tribulation_strike() if sm != null else {}
		return _ok("Played tribulation_strike -> target %s (tier=%d, archetype=%s, beats=%d, sfx=%s)." % [
			target_side,
			int(tres.get("tier", 3)),
			str(tres.get("archetype", "")),
			int(tres.get("beats_scheduled", 0)),
			str(sres.get("reason", "none")),
		])

	var resolved_id: String = _resolve_art_id(raw_art, lib_arts, vfx_arts)
	var art_rec: Dictionary = lib_arts.get(resolved_id, {}) if lib_arts.get(resolved_id) is Dictionary else {}
	var vfx_rec: Dictionary = vfx_arts.get(resolved_id, {}) if vfx_arts.get(resolved_id) is Dictionary else {}
	var meta: Dictionary = {
		"art_name": str(art_rec.get("name", resolved_id)),
		"element": str(art_rec.get("element", "")),
		"caster_name": "Side " + caster_side,
	}
	var icon_path: String = str(vfx_rec.get("icon_path", "")).strip_edges()
	if icon_path != "":
		meta["icon_path"] = icon_path
		var cached_icon: Texture2D = fs._icon(icon_path)
		if cached_icon != null:
			meta["art_icon"] = cached_icon
	var vres: Dictionary = vl.play_art(resolved_id, caster_side, target_side, meta)
	var sfx_res: Dictionary = sm.play_art(resolved_id, meta) if sm != null else {}
	return _ok("Played VFX+SFX '%s' (%s -> %s): tier=%d, archetype=%s, beats=%d, domain=%s, sfx=%s." % [
		resolved_id,
		caster_side,
		target_side,
		int(vres.get("tier", 0)),
		str(vres.get("archetype", "")),
		int(vres.get("beats_scheduled", 0)),
		str(bool(vres.get("domain_takeover", false))),
		str(sfx_res.get("reason", "none")),
	])


func _cmd_vfx_flipbook(args: Array[String]) -> Dictionary:
	if args.is_empty():
		return _err("Usage: vfx_flipbook <path> [cols] [rows] [A|B] [duration_ms]")
	var fs: FightScreen = _fight_screen()
	if fs == null or not fs.visible:
		return _err("FightScreen must be open to play a flipbook (run `fight tier3` first).")
	var vl: FightVfxLayer = fs.vfx_layer()
	if vl == null:
		return _err("FightVfxLayer unavailable.")

	var webp_path: String = args[0].strip_edges()
	var cols: int = 4
	var rows: int = 4
	var caster_side: String = "A"
	var duration_ms: int = 900

	var idx: int = 1
	if args.size() > idx and args[idx].is_valid_int():
		cols = clampi(args[idx].to_int(), 1, 16)
		idx += 1
	if args.size() > idx and args[idx].is_valid_int():
		rows = clampi(args[idx].to_int(), 1, 16)
		idx += 1
	if args.size() > idx and args[idx].to_upper() in ["A", "B"]:
		caster_side = args[idx].to_upper()
		idx += 1
	if args.size() > idx and args[idx].is_valid_int():
		duration_ms = clampi(args[idx].to_int(), FightVfxLayer.MIN_BEAT_MS, 5000)

	var target_side: String = "A" if caster_side == "B" else "B"
	var ok_play: bool = vl.play_flipbook_test(webp_path, cols, rows, caster_side, target_side, duration_ms)
	if not ok_play:
		return _err("Could not load flipbook texture at '%s' (or VFX layer suppressed)." % webp_path)
	return _ok("Played flipbook '%s' (%dx%d, %d ms, %s -> %s)." % [
		webp_path,
		cols,
		rows,
		duration_ms,
		caster_side,
		target_side,
	])


func _cmd_ward(args: Array[String]) -> Dictionary:
	if args.is_empty():
		return _err("Usage: ward <raise|absorb|crack|shatter|clear> [A|B] [ward_id]")
	var fs: FightScreen = _fight_screen()
	if fs == null or not fs.visible:
		return _err("FightScreen must be open to trigger ward states (run `fight tier3` first).")
	var vl: FightVfxLayer = fs.vfx_layer()
	var sm: CombatSfxMixer = fs.sfx_mixer()
	if vl == null:
		return _err("FightVfxLayer unavailable.")

	var action: String = args[0].to_lower()
	if action not in ["raise", "absorb", "crack", "shatter", "clear"]:
		return _err("Unknown ward action '%s'. Valid: raise, absorb, crack, shatter, clear." % action)

	var side: String = "A"
	var ward_id_parts: Array[String] = []
	if args.size() >= 2:
		var a1_up: String = args[1].to_upper()
		if a1_up in ["A", "B"]:
			side = a1_up
			if args.size() >= 3:
				ward_id_parts = args.slice(2)
		else:
			ward_id_parts = args.slice(1)
	var ward_id: String = " ".join(ward_id_parts).strip_edges()
	if ward_id == "":
		ward_id = _default_ward_id(_data(_session()), side)

	match action:
		"raise":
			vl.sync_ward_state(side, ward_id, 1.0, true)
			vl.trigger_ward_raise(side, ward_id)
			if sm != null:
				sm.play_ward_event(ward_id, "raise")
			return _ok("Ward raised on Side %s (%s, 100%%)." % [side, ward_id])
		"absorb":
			var st_a: Dictionary = vl.ward_state(side)
			if not bool(st_a.get("active", false)):
				vl.sync_ward_state(side, ward_id, 0.75, true)
			vl.trigger_ward_absorb(side)
			if sm != null:
				sm.play_ward_event(ward_id, "absorb")
			return _ok("Ward absorb ripple triggered on Side %s (%s)." % [side, ward_id])
		"crack":
			vl.sync_ward_state(side, ward_id, 0.20, true)
			vl.trigger_ward_absorb(side)
			if sm != null:
				sm.play_ward_event(ward_id, "absorb")
			return _ok("Ward cracked on Side %s (%s, 20%% amber stress rim)." % [side, ward_id])
		"shatter":
			vl.sync_ward_state(side, ward_id, 0.15, true)
			vl.trigger_ward_shatter(side, ward_id)
			if sm != null:
				sm.play_ward_event(ward_id, "shatter")
			return _ok("Ward shattered on Side %s (%s)." % [side, ward_id])
		"clear":
			vl.sync_ward_state(side, "", 0.0, false)
			return _ok("Ward cleared on Side %s." % side)
	return _err("Unhandled ward action.")


func _cmd_realm(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	var gd: GameData = _data(s)
	if not _DebugConsoleOps.has_player(s) or gd == null:
		return _err("No active GameSession.")
	if args.is_empty():
		var list_parts: PackedStringArray = PackedStringArray()
		var realms: Array = gd.realms()
		for i in realms.size():
			list_parts.append("%d=%s (%s)" % [i + 1, str(realms[i].get("name", "")), str(realms[i].get("id", ""))])
		return _err("Usage: realm <1..%d|name> [stage 0..3]\n  Realms: %s" % [realms.size(), ", ".join(list_parts)])

	var realm_idx: int = _parse_realm_index(gd, args[0])
	if realm_idx < 0:
		return _err("Unknown realm '%s'." % args[0])
	var stage: int = 0
	if args.size() >= 2:
		stage = _parse_stage(args[1])
		if stage < 0:
			return _err("Invalid stage '%s'. Use 0..3 or early/mid/late/peak." % args[1])
	stage = clampi(stage, 0, maxi(0, gd.stage_count(realm_idx) - 1))

	var res: Dictionary = _DebugConsoleOps.set_realm(s, gd, realm_idx, stage)
	if not bool(res.get("ok", false)):
		return _err(str(res.get("error", "Failed to set realm.")))
	_refresh_host()
	return _ok("Realm changed: %s -> %s (L%d)." % [str(res.get("old_lbl", "")), str(res.get("new_lbl", "")), int(res.get("level", 1))])


func _cmd_stones(args: Array[String], is_delta: bool) -> Dictionary:
	var s: GameSession = _session()
	if not _DebugConsoleOps.has_player(s):
		return _err("No active GameSession.")
	if args.is_empty() or not args[0].is_valid_int():
		return _err("Usage: %s <integer>" % ("add_stones" if is_delta else "stones"))
	var res: Dictionary = _DebugConsoleOps.set_stones(s, args[0].to_int(), is_delta)
	if not bool(res.get("ok", false)):
		return _err(str(res.get("error", "No active GameSession.")))
	_refresh_host()
	return _ok("Spirit stones (linh thạch): %d -> %d." % [int(res.get("prev", 0)), int(res.get("cur", 0))])


func _cmd_dao_points(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	if not _DebugConsoleOps.has_player(s):
		return _err("No active GameSession.")
	if args.is_empty() or not args[0].is_valid_int():
		return _err("Usage: dao_points <delta> (alias: dp <delta>)\n  Example: dao_points 25 | dp -5")
	var res: Dictionary = _DebugConsoleOps.add_dao_points(s, args[0].to_int())
	if not bool(res.get("ok", false)):
		return _err(str(res.get("error", "Failed to update Đạo Đồ points.")))
	_refresh_host()
	return _ok(str(res.get("message", "Đạo Đồ points: %d -> %d." % [int(res.get("before", 0)), int(res.get("after", 0))])))


func _cmd_mastery_points(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	if not _DebugConsoleOps.has_player(s):
		return _err("No active GameSession.")
	if args.is_empty() or not args[0].is_valid_int():
		return _err("Usage: mastery_points <delta> (alias: mp <delta>)\n  Example: mastery_points 5 | mp -2")
	var res: Dictionary = _DebugConsoleOps.add_mastery_points(s, args[0].to_int())
	if not bool(res.get("ok", false)):
		return _err(str(res.get("error", "Failed to update Cluster Mastery points.")))
	_refresh_host()
	return _ok(str(res.get("message", "Cluster Mastery bonus: %d -> %d." % [int(res.get("before", 0)), int(res.get("after", 0))])))


func _cmd_heal() -> Dictionary:
	var s: GameSession = _session()
	var gd: GameData = _data(s)
	var res: Dictionary = _DebugConsoleOps.heal_player(s, gd)
	if not bool(res.get("ok", false)):
		return _err(str(res.get("error", "No active GameSession.")))
	_refresh_host()
	return _ok("Restored %s: Vitality 100%%, Đan độc 0, Tâm ma 0, Sealing exhaustion 0, Age %.1f/%.0f." % [
		str(res.get("name", "")), float(res.get("age", 0.0)), float(res.get("life_max", 100.0))
	])


func _cmd_tp(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	if not _DebugConsoleOps.has_player(s):
		return _err("No active GameSession.")
	if args.is_empty() or args[0].to_lower() == "list":
		var query: String = " ".join(args.slice(1)).to_lower() if args.size() > 1 else ""
		var list_res: Dictionary = _DebugConsoleOps.list_places(s, query, MAX_LIST_ROWS)
		if not bool(list_res.get("ok", false)):
			return _err(str(list_res.get("error", "No active GameSession.")))
		if bool(list_res.get("empty", false)):
			return _info("No places matched '%s'." % query)
		var shown: Array = Array(list_res.get("shown", []))
		var total: int = int(list_res.get("total", shown.size()))
		var hdr: String = "Places (%d matches%s):" % [total, ", showing first %d" % shown.size() if total > shown.size() else ""]
		return _info(hdr + "\n" + "\n".join(shown))

	var target: String = " ".join(args).strip_edges()
	var tp_res: Dictionary = _DebugConsoleOps.teleport_player(s, target)
	if not bool(tp_res.get("ok", false)):
		return _err(str(tp_res.get("error", "No place or province matched '%s'. Use `tp list [query]`." % target)))
	var dest_id: String = str(tp_res.get("dest_id", ""))
	var dest_name: String = str(tp_res.get("dest_name", dest_id))
	if _host != null and _host.has_method(&"debug_focus_place"):
		_host.call(&"debug_focus_place", dest_id)
	_refresh_host()
	return _ok("Teleported to %s (%s)." % [dest_name, dest_id])


func _cmd_flag(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	if not _DebugConsoleOps.has_player(s):
		return _err("No active GameSession.")
	if args.is_empty():
		return _err("Usage: flag <list|get|set|clear> [key] [value]")
	var sub: String = args[0].to_lower()
	var raw_key: String = ""
	var parsed_val: Variant = true
	match sub:
		"list":
			pass
		"get":
			if args.size() < 2:
				return _err("Usage: flag get <key>")
			raw_key = args[1]
		"set":
			if args.size() < 2:
				return _err("Usage: flag set <key> [value]")
			raw_key = args[1]
			parsed_val = _parse_flag_value(" ".join(args.slice(2))) if args.size() >= 3 else true
		"clear":
			if args.size() < 2:
				return _err("Usage: flag clear <key>")
			raw_key = args[1]
		_:
			return _err("Unknown flag subcommand '%s'. Use list, get, set, or clear." % sub)
	var res: Dictionary = _DebugConsoleOps.flag_op(s, sub, raw_key, parsed_val, MAX_LIST_ROWS)
	if not bool(res.get("ok", false)):
		return _err(str(res.get("error", "Flag command failed.")))
	match sub:
		"list":
			var lines: Array = Array(res.get("lines", []))
			if lines.is_empty():
				return _info("No active flags.")
			return _info("Active flags (%d):\n%s" % [int(res.get("total", lines.size())), "\n".join(lines)])
		"get":
			if not bool(res.get("found", false)):
				return _info("Flag '%s' is not set." % raw_key)
			return _info("Flag %s:%s = %s" % [str(res.get("scope_id", "")), str(res.get("name", "")), str(res.get("val", null))])
		"set":
			return _ok("Set flag %s:%s = %s." % [str(res.get("scope_id", "")), str(res.get("name", "")), str(res.get("val", null))])
		"clear":
			return _ok("Cleared flag '%s'." % raw_key)
	return _err("Flag command failed.")


func _cmd_advance(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	if not _DebugConsoleOps.has_player(s):
		return _err("No active GameSession.")
	var n: int = 1
	if not args.is_empty():
		if not args[0].is_valid_int():
			return _err("Usage: advance <1..20>")
		n = args[0].to_int()
	if n < 1 or n > 20:
		return _err("advance turns must be between 1 and 20 (got %d)." % n)
	if s.has_pending_event() or s.has_pending_mercy():
		return _err("Cannot advance while a pending event or mercy decision is waiting.")
	var before_idx: int = s.season_index()
	var res: Dictionary = s.cultivate(n)
	if not bool(res.get("ok", false)):
		return _err("\n".join(Array(res.get("lines", ["Advance failed."]))))
	var passed: int = s.season_index() - before_idx
	_refresh_host()
	if (s.has_pending_event() or s.has_pending_mercy()) and _host != null and _host.has_method(&"debug_show_pending_event"):
		_host.call(&"debug_show_pending_event")
	return _ok("Advanced %d season(s) -> %s.%s" % [
		passed,
		s.clock_label(),
		" (Stopped early: pending event opened)" if s.has_pending_event() else "",
	])


func _cmd_audio(args: Array[String]) -> Dictionary:
	var am: AudioManager = _audio_manager()
	var gd: GameData = _data(_session())
	var acfg: Dictionary = gd.file("audio_config") if (gd != null and gd.registry != null and gd.registry.has_file("audio_config")) else {}
	if args.is_empty() or args[0].to_lower() == "status":
		if am == null:
			return _err("AudioManager unavailable on host.")
		var tr: Dictionary = am.current_music_track()
		var track_label: String = str(tr.get("title", tr.get("id", "idle"))) if not tr.is_empty() else "idle"
		var ui_cnt: int = Dictionary(Dictionary(acfg.get("ui", {})).get("cues", {})).size()
		var sfx_cnt: int = Dictionary(Dictionary(acfg.get("sfx", {})).get("cues", {})).size()
		return _info("Audio status: track='%s' · paused=%s · duck=%.1f dB · cues(sfx=%d, ui=%d)." % [
			track_label, str(am.is_music_paused()), am.current_music_duck_db(), sfx_cnt, ui_cnt
		])
	var sub: String = args[0].to_lower()
	if am == null:
		return _err("AudioManager unavailable on host.")
	match sub:
		"skip":
			am.skip_music()
			return _ok("Skipped current music track.")
		"sfx":
			if args.size() < 2 or args[1].to_lower() == "list":
				var cues_s: PackedStringArray = PackedStringArray(Dictionary(Dictionary(acfg.get("sfx", {})).get("cues", {})).keys())
				cues_s.sort()
				return _info("SFX cues (%d): %s" % [cues_s.size(), ", ".join(cues_s)])
			var cue_s: String = args[1]
			var played_s: bool = am.play_sfx(cue_s)
			return _ok("Triggered SFX cue '%s' (stream_played=%s)." % [cue_s, str(played_s)])
		"ui":
			if args.size() < 2 or args[1].to_lower() == "list":
				var cues_u: PackedStringArray = PackedStringArray(Dictionary(Dictionary(acfg.get("ui", {})).get("cues", {})).keys())
				cues_u.sort()
				return _info("UI cues (%d): %s" % [cues_u.size(), ", ".join(cues_u)])
			var cue_u: String = args[1]
			var played_u: bool = am.play_ui(cue_u)
			return _ok("Triggered UI cue '%s' (stream_played=%s)." % [cue_u, str(played_u)])
		_:
			return _err("Usage: audio <status|sfx <cue>|ui <cue>|skip>")


func _cmd_give_item(args: Array[String]) -> Dictionary:
	var s: GameSession = _session()
	var gd: GameData = _data(s)
	if gd == null:
		return _err("GameData unavailable.")
	if args.is_empty() or args[0].to_lower() == "list":
		var query: String = " ".join(args.slice(1)).to_lower() if args.size() > 1 else ""
		var catalog: Array[Dictionary] = _item_catalog(gd)
		var rows_out: Array[String] = []
		for entry in catalog:
			var eid: String = str(entry.id)
			var ename: String = str(entry.name)
			var ekind: String = str(entry.kind)
			if query == "" or eid.to_lower().contains(query) or ename.to_lower().contains(query) or ekind.contains(query):
				rows_out.append("  [%-9s] %-32s %s" % [ekind, eid, ename])
		if rows_out.is_empty():
			return _info("No items matched '%s'." % query)
		var shown: Array[String] = rows_out.slice(0, mini(rows_out.size(), MAX_LIST_ROWS))
		var hdr: String = "Items (%d matches%s):" % [rows_out.size(), ", showing first %d" % shown.size() if rows_out.size() > shown.size() else ""]
		return _info(hdr + "\n" + "\n".join(shown))

	if not _DebugConsoleOps.has_player(s):
		return _err("No active GameSession.")
	var item_id: String = args[0]
	var count: int = 1
	if args.size() >= 2 and args[1].is_valid_int():
		count = clampi(args[1].to_int(), 1, 99)

	var res: Dictionary = _DebugConsoleOps.spawn_item(s, gd, item_id, count)
	if not bool(res.get("ok", false)):
		return _err(str(res.get("error", "Unknown item '%s'. Use `give_item list [query]`." % item_id)))
	_refresh_host()
	return _ok("Gave %dx %s (%s)." % [count, str(res.get("name", item_id)), item_id])


# --- Fight Showcase Builders --------------------------------------------------


static func _default_cultivator_portrait(
	id_tag: String = "debug_showcase_cultivator", sex: String = "m", dress: String = "loose"
) -> Dictionary:
	return {"sex": sex, "look": "prime", "dress": dress, "tier": "high", "id": id_tag}


func _build_tier3_showcase_fight(s: GameSession, gd: GameData) -> Dictionary:
	var lib: Dictionary = _combat_library_arts(gd)
	var a_art_ids: Array[String] = [
		"a-thousand-sleeves",
		"corona-lance-of-totality",
		"blade-thousand-cut-return",
		"anvil-blow",
	]
	var b_art_ids: Array[String] = [
		"black-frost-seal",
		"body-splitting-the-mountain",
		"ash-feather-gale",
		"aftershock-slam",
	]
	var a_arts: Array = []
	for aid in a_art_ids:
		a_arts.append(_showcase_art_entry(aid, lib, "fire" if aid == "corona-lance-of-totality" else "metal"))
	var b_arts: Array = []
	for bid in b_art_ids:
		b_arts.append(_showcase_art_entry(bid, lib, "ice" if bid == "black-frost-seal" else "earth"))

	var ward_a: String = "Golden Bell (Kim Chung Tráo)"
	var ward_b: String = "Black Tortoise Shell (Huyền Quy Giáp)"
	var place_cid: int = _DebugConsoleOps.pick_showcase_place_cid(s)
	var has_p: bool = _DebugConsoleOps.has_player(s)
	var reg_id: String = str(GameQuery.here(s).get("region_id", "")) if has_p else ""
	var st_p: Dictionary = _DebugConsoleOps.player_status(s) if has_p else {}
	var p_name: String = str(st_p.get("name", "Thanh Huyền Kiếm Tôn")) if has_p else "Thanh Huyền Kiếm Tôn"
	var p_portrait: Dictionary = Dictionary(GameQuery.player(s).get("portrait", {})) if has_p else {}
	if p_portrait.is_empty():
		p_portrait = _default_cultivator_portrait("debug_showcase_cultivator")
	var engine_rules: Dictionary = GameQuery.combat_engine_rules(gd) if gd != null else {}

	var rows: Array = [
		_row("pulse", 0, "A", "", [2400.0, 1200.0]),
		_row("pulse", 0, "B", "", [2300.0, 1150.0]),
		_row("ward_raise", 400, "A", ward_a, [520.0]),
		_row("ward_raise", 500, "B", ward_b, [500.0]),
		_row("art", 1100, "A", a_art_ids[0], [45.0, 2400.0, 1155.0]),
		_row("hit", 1150, "A", a_art_ids[0], [210.0, 150.0, 2150.0, 1150.0, 2400.0, 1155.0]),
		_row("ward_absorb", 1200, "B", ward_b, [60.0]),
		_row("art", 2000, "B", b_art_ids[0], [50.0, 2150.0, 1100.0]),
		_row("hit", 2050, "B", b_art_ids[0], [230.0, 140.0, 2260.0, 1155.0, 2150.0, 1100.0]),
		_row("ward_absorb", 2100, "A", ward_a, [90.0]),
		_row("hit", 2800, "A", "wolf_hound", [165.0, 140.0, 2010.0, 1100.0, 2260.0, 1155.0], "B", "companion"),
		_row("hit", 3400, "B", "thiet_khai", [155.0, 125.0, 2135.0, 1155.0, 2010.0, 1100.0], "A", "companion"),
		_row("art", 4200, "A", a_art_ids[1], [120.0, 2135.0, 1035.0]),
		_row("hit", 4250, "A", a_art_ids[1], [680.0, 520.0, 1490.0, 1100.0, 2135.0, 1035.0]),
		_row("ward_shatter", 4350, "B", ward_b, []),
		_row("art", 5600, "B", b_art_ids[1], [130.0, 1490.0, 970.0]),
		_row("hit", 5650, "B", b_art_ids[1], [640.0, 480.0, 1655.0, 1035.0, 1490.0, 970.0]),
		_row("ward_shatter", 5750, "A", ward_a, []),
		_row("art", 7000, "B", b_art_ids[2], [115.0, 1490.0, 855.0]),
		_row("hit", 7050, "B", b_art_ids[2], [520.0, 450.0, 1205.0, 1035.0, 1490.0, 855.0]),
		_row("art", 8400, "A", a_art_ids[2], [140.0, 1205.0, 895.0]),
		_row("hit", 8450, "A", a_art_ids[2], [1620.0, 1490.0, 0.0, 855.0, 1205.0, 895.0]),
		_row("down", 8600, "B", "", []),
	]

	return {
		"ok": true,
		"winner": "A",
		"ending": "knockout",
		"seconds": 8.6,
		"place_continent_id": place_cid,
		"region_id": reg_id,
		"is_tribulation": false,
		"engine_rules": engine_rules,
		"a": {
			"name": p_name,
			"realm": "Hóa Thần Sơ Kỳ",
			"roots": "Kim · Hỏa",
			"roots_grade": "Dual Root",
			"portrait": p_portrait,
			"arts": a_arts,
			"diagram": _showcase_diagram("Seven Stars Sword Array", "Thất Tinh Kiếm Trận", a_art_ids),
			"diagram_lines": ["Seven Stars Sword Array · 100%"],
			"wards": [{"id": ward_a, "model": "shield", "cost": 60.0, "drain": 4.0, "cooldown": 8.0, "up": 6.0, "shield": 520.0, "block": 0.15, "evade": 0.0}],
			"shields": [{"size": 520.0, "body": false, "standing": 520.0, "pieces": 1}],
			"body_shield": 0.12,
			"block": 0.15,
			"evade": 0.10,
			"crit": 0.25,
			"reserved": 60.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [{"id": "wolf_hound", "name": "Huyền Lang Thú", "kind": "beast", "is_swarm": false, "cd": 2.4}],
			"slotted_combat": [{"template": "hoa_cau", "name": "Hỏa Cầu Phù", "tier": 3, "uses": 3, "uses_per_fight": 3, "remaining": 3, "element": "fire"}],
			"slotted_phu_bao": {"item_id": "debug_pb", "name": "Cửu Tiêu Lôi Ấn Phù Bảo", "tier": 4, "charges": 3, "start_charges": 3, "max_charges": 3, "armed": true, "safety_latch_armed": true},
			"sheet": {"ward_pts": 520.0, "ward_layer": 1, "drain": 4.0, "resist": {}, "soul_res": 0.35, "divine_sense": 480.0, "crit_mult": 1.85, "hregen": 18.0, "healing": 1.0, "power": "9850"},
		},
		"b": {
			"name": "Huyền Minh Ma Quân",
			"realm": "Hóa Thần Trung Kỳ",
			"roots": "Băng · Thổ",
			"roots_grade": "Variant Root",
			"portrait": _default_cultivator_portrait("debug_tier3_rival", "m", "minor_ma"),
			"arts": b_arts,
			"diagram": _showcase_diagram("Dark Tortoise Bastion", "Huyền Quy Trận", b_art_ids),
			"diagram_lines": ["Dark Tortoise Bastion · 95%"],
			"wards": [{"id": ward_b, "model": "shield", "cost": 65.0, "drain": 4.5, "cooldown": 9.0, "up": 6.0, "shield": 500.0, "block": 0.20, "evade": 0.0}],
			"shields": [{"size": 500.0, "body": false, "standing": 500.0, "pieces": 1}],
			"body_shield": 0.15,
			"block": 0.20,
			"evade": 0.08,
			"crit": 0.20,
			"reserved": 65.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [{"id": "thiet_khai", "name": "Thiết Khải Linh Trùng", "kind": "swarm", "is_swarm": true, "cd": 2.6}],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"sheet": {"ward_pts": 500.0, "ward_layer": 1, "drain": 4.5, "resist": {}, "soul_res": 0.30, "divine_sense": 460.0, "crit_mult": 1.75, "hregen": 15.0, "healing": 1.0, "power": "9620"},
		},
		"rows": rows,
	}


## Builds a replay DTO featuring an infinite-vitality Training Dummy (Side B) so
## the player can watch 16-20 real combat arts fire cleanly with generous pacing.
func _build_dummy_showcase_dto(gd: GameData, mode: String = "all", s: GameSession = null) -> Dictionary:
	var sess: GameSession = s if s != null else _session()
	var norm_mode: String = _normalize_dummy_mode(mode)
	if norm_mode == "":
		norm_mode = "all"
	var lib: Dictionary = _combat_library_arts(gd)
	var vfx: Dictionary = _vfx_recipe_arts(gd)
	var selected_ids: Array[String] = _select_dummy_arts(lib, vfx, norm_mode)

	var a_arts: Array = []
	for aid in selected_ids:
		var vrec: Dictionary = vfx.get(aid, {}) if vfx.get(aid) is Dictionary else {}
		var fallback_el: String = str(vrec.get("element", "phys"))
		if fallback_el == "":
			fallback_el = "phys"
		a_arts.append(_showcase_art_entry(aid, lib, fallback_el))

	var dummy_ward_id: String = "Black Tortoise Shell (Huyền Quy Giáp)"
	var place_cid: int = _DebugConsoleOps.pick_showcase_place_cid(sess)
	var has_p: bool = _DebugConsoleOps.has_player(sess)
	var reg_id: String = str(GameQuery.here(sess).get("region_id", "")) if has_p else ""
	var st_p: Dictionary = _DebugConsoleOps.player_status(sess) if has_p else {}
	var p_name: String = str(st_p.get("name", "Thanh Huyền Kiếm Tôn")) if has_p else "Thanh Huyền Kiếm Tôn"
	var p_realm: String = (
		str(st_p.get("realm_label", ""))
		if (has_p and gd != null and str(st_p.get("realm_label", "")) != "")
		else "Hóa Thần Viên Mãn"
	)
	var p_portrait: Dictionary = Dictionary(GameQuery.player(sess).get("portrait", {})) if has_p else {}
	if p_portrait.is_empty():
		p_portrait = _default_cultivator_portrait("debug_showcase_cultivator")
	var engine_rules: Dictionary = GameQuery.combat_engine_rules(gd) if gd != null else {}

	var a_hp: float = 5000.0
	var a_qi_max: float = 5000.0
	var a_qi: float = a_qi_max
	var dummy_hp: float = _DUMMY_HP_MAX
	var n_arts: int = selected_ids.size()
	var absorb_idx_1: int = 1 if n_arts >= 4 else -1
	var shatter_idx: int = mini(maxi(3, n_arts / 3), n_arts - 2) if n_arts >= 6 else -1
	var reraise_idx: int = mini(maxi(shatter_idx + 3, (n_arts * 2) / 3), n_arts - 2) if (shatter_idx >= 0 and n_arts >= 9) else -1

	var rows: Array = [
		_row("pulse", 0, "A", "", [a_hp, a_qi_max]),
		_row("pulse", 0, "B", "", [_DUMMY_HP_MAX, _DUMMY_QI_MAX]),
		_row("ward_raise", 400, "B", dummy_ward_id, [1800.0]),
	]

	var cur_t_ms: int = 1100
	for i in n_arts:
		var aid: String = selected_ids[i]
		var vrec: Dictionary = vfx.get(aid, {}) if vfx.get(aid) is Dictionary else {}
		var tier: int = int(vrec.get("tier", 1))
		var dmg: float = _dummy_hit_damage(tier, i)
		var qi_cost: float = _dummy_art_cost(tier)

		if i > 0 and i % 4 == 0:
			a_qi = a_qi_max
			rows.append(_row("pulse", cur_t_ms - 400, "A", "", [a_hp, a_qi]))
			rows.append(_row("pulse", cur_t_ms - 400, "B", "", [dummy_hp, _DUMMY_QI_MAX]))

		if i == reraise_idx:
			rows.append(_row("ward_raise", cur_t_ms - 600, "B", dummy_ward_id, [2200.0]))

		a_qi = maxf(250.0, a_qi - qi_cost)
		dummy_hp = maxf(1.0, dummy_hp - dmg)
		rows.append(_row("art", cur_t_ms, "A", aid, [qi_cost, a_hp, a_qi]))
		rows.append(_row("hit", cur_t_ms, "A", aid, [dmg, dmg, dummy_hp, _DUMMY_QI_MAX, a_hp, a_qi]))

		if i == absorb_idx_1 or i == reraise_idx:
			var soak: float = roundf(clampf(dmg * 0.35, 160.0, 520.0))
			rows.append(_row("ward_absorb", cur_t_ms + 80, "B", dummy_ward_id, [soak]))
		elif i == shatter_idx:
			rows.append(_row("ward_shatter", cur_t_ms + 100, "B", dummy_ward_id, []))

		cur_t_ms += 2400 if norm_mode == "tier3_all" else (2600 if tier >= 3 else 2200)

	var end_t_ms: int = maxi(cur_t_ms, 3000)
	rows.append(_row("pulse", end_t_ms, "A", "", [a_hp, a_qi_max]))
	rows.append(_row("pulse", end_t_ms, "B", "", [dummy_hp, _DUMMY_QI_MAX]))

	return {
		"ok": true,
		"winner": "A",
		"ending": "practice",
		"seconds": float(end_t_ms) / 1000.0,
		"place_continent_id": place_cid,
		"region_id": reg_id,
		"is_tribulation": false,
		"engine_rules": engine_rules,
		"a": {
			"name": p_name,
			"realm": p_realm,
			"roots": "Ngũ Hành · Toàn Năng",
			"roots_grade": "Showcase",
			"portrait": p_portrait,
			"hp_max": a_hp,
			"qi_max": a_qi_max,
			"arts": a_arts,
			"diagram": _showcase_diagram("Ten Thousand Arts Array", "Vạn Pháp Luyện Công Trận", selected_ids, lib),
			"diagram_lines": ["Ten Thousand Arts Array · %d Arts" % n_arts],
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"block": 0.10,
			"evade": 0.10,
			"crit": 0.25,
			"reserved": 0.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"sheet": {"ward_pts": 0.0, "ward_layer": 0, "drain": 0.0, "resist": {}, "soul_res": 0.35, "divine_sense": 480.0, "crit_mult": 1.85, "hregen": 25.0, "healing": 1.0, "power": "9999"},
		},
		"b": {
			"name": "Training Dummy (Mộc Nhân Trụ)",
			"realm": "Luyện Công Mộc Nhân · ∞ HP",
			"roots": "Mộc · Bất Hoại",
			"roots_grade": "Construct",
			"portrait": {"path": "res://assets/portraits/training_dummy.webp"},
			"hp_max": _DUMMY_HP_MAX,
			"qi_max": _DUMMY_QI_MAX,
			"arts": [],
			"diagram": {},
			"diagram_lines": ["Training Dummy · Infinite Vitality"],
			"wards": [{"id": dummy_ward_id, "model": "shield", "cost": 0.0, "drain": 0.0, "cooldown": 99.0, "up": 99.0, "shield": 1800.0, "block": 0.0, "evade": 0.0}],
			"shields": [{"size": 1800.0, "body": false, "standing": 1800.0, "pieces": 1}],
			"body_shield": 0.0,
			"block": 0.0,
			"evade": 0.0,
			"crit": 0.0,
			"reserved": 0.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"sheet": {"ward_pts": 1800.0, "ward_layer": 1, "drain": 0.0, "resist": {}, "soul_res": 0.0, "divine_sense": 100.0, "crit_mult": 1.0, "hregen": 0.0, "healing": 1.0, "power": "∞"},
		},
		"rows": rows,
	}


## Builds a replay DTO featuring infinite-vitality combatants on BOTH sides firing
## 4 escalating waves of simultaneous multi-skill crossfire (T1 -> T2+Wards+Companions
## -> Dual T3 Ultimates -> 6+ overlapping T3 Immortal Chaos Barrage + Tribulation).
func _build_clash_showcase_dto(gd: GameData, sess: GameSession = null) -> Dictionary:
	var s: GameSession = sess if sess != null else _session()
	var lib: Dictionary = _combat_library_arts(gd)
	var vfx: Dictionary = _vfx_recipe_arts(gd)

	var a_preferred: Array = [
		["answering-cut", 1],
		["apricot-second-spring", 1],
		["cloud-splitting-bolt", 1],
		["cast-the-pearl", 1],
		["ash-rebirth", 2],
		["open-the-sky", 2],
		["anvil-blow", 2],
		["brimming-cup", 2],
		["earth-mooring-drop", 2],
		["earth-mountain-presses-sky", 3],
		["metal-golden-coin-rain", 3],
		["aftershock-slam", 3],
		["wind-heron-takes-wing", 3],
		["ambush-talisman", 3],
		["blade-thousand-cut-return", 3],
		["ash-feather-gale", 3],
	]
	var b_preferred: Array = [
		["flint-volley", 1],
		["a-thousand-sleeves", 2],
		["black-ice-glaze", 1],
		["bell-of-waking", 1],
		["black-frost-seal", 2],
		["crucible-guard", 2],
		["blood-fed-pyre", 2],
		["crescent-corona-arc", 2],
		["the-chain-carries-it-down", 2],
		["corona-lance-of-totality", 3],
		["stilled-instant", 3],
		["water-abyss-seal-descends", 3],
		["penumbra-mirror-ward", 3],
		["tribulation-seal", 3],
		["umbral-eclipse-shroud", 3],
		["soul-song-seal-thousand-string-dirge", 3],
	]

	var used_ids: Dictionary = {}
	var a_ids: Array[String] = []
	for spec in a_preferred:
		a_ids.append(_resolve_clash_art_id(str(spec[0]), int(spec[1]), lib, vfx, used_ids))
	var b_ids: Array[String] = []
	for spec in b_preferred:
		b_ids.append(_resolve_clash_art_id(str(spec[0]), int(spec[1]), lib, vfx, used_ids))

	var a_arts: Array = []
	for aid in a_ids:
		var vrec_a: Dictionary = vfx.get(aid, {}) if vfx.get(aid) is Dictionary else {}
		var el_a: String = str(vrec_a.get("element", "metal"))
		a_arts.append(_showcase_art_entry(aid, lib, el_a if el_a != "" else "metal"))
	var b_arts: Array = []
	for bid in b_ids:
		var vrec_b: Dictionary = vfx.get(bid, {}) if vfx.get(bid) is Dictionary else {}
		var el_b: String = str(vrec_b.get("element", "fire"))
		b_arts.append(_showcase_art_entry(bid, lib, el_b if el_b != "" else "fire"))

	var ward_a: String = "Golden Bell (Kim Chung Tráo)"
	var ward_b: String = "Black Tortoise Shell (Huyền Quy Giáp)"
	var place_cid: int = _DebugConsoleOps.pick_showcase_place_cid(s)
	var has_p: bool = _DebugConsoleOps.has_player(s)
	var reg_id: String = str(GameQuery.here(s).get("region_id", "")) if has_p else ""
	var st_p: Dictionary = _DebugConsoleOps.player_status(s) if has_p else {}
	var p_name: String = str(st_p.get("name", "Thanh Huyền Kiếm Tôn")) if has_p else "Thanh Huyền Kiếm Tôn"
	var p_realm: String = (
		str(st_p.get("realm_label", ""))
		if (has_p and gd != null and str(st_p.get("realm_label", "")) != "")
		else "Hóa Thần Viên Mãn"
	)
	var p_portrait: Dictionary = Dictionary(GameQuery.player(s).get("portrait", {})) if has_p else {}
	if p_portrait.is_empty():
		p_portrait = _default_cultivator_portrait("debug_showcase_cultivator")
	var engine_rules: Dictionary = GameQuery.combat_engine_rules(gd) if gd != null else {}

	var st: Dictionary = {
		"a_hp": _DUMMY_HP_MAX,
		"b_hp": _DUMMY_HP_MAX,
		"a_qi": _DUMMY_QI_MAX,
		"b_qi": _DUMMY_QI_MAX,
		"hit_idx": 0,
	}
	var rows: Array = [
		_row("pulse", 0, "A", "", [float(st.a_hp), float(st.a_qi)]),
		_row("pulse", 0, "B", "", [float(st.b_hp), float(st.b_qi)]),
	]

	# Wave 1 (800 ms – 4,400 ms): Simultaneous Tier-1 Crossfire
	# Burst 1A (800 – 880 ms): 4 arts crisscrossing mid-stage within 80 ms
	_append_clash_art(rows, st, 800, "A", a_ids[0], vfx)
	_append_clash_art(rows, st, 800, "B", b_ids[0], vfx)
	_append_clash_art(rows, st, 860, "A", a_ids[1], vfx)
	_append_clash_art(rows, st, 880, "B", b_ids[1], vfx)

	# Burst 1B (2,600 – 2,660 ms): 4 contrasting Tier-1 arts simultaneously (60 ms stagger)
	_append_clash_art(rows, st, 2600, "A", a_ids[2], vfx)
	_append_clash_art(rows, st, 2600, "B", b_ids[2], vfx)
	_append_clash_art(rows, st, 2660, "A", a_ids[3], vfx)
	_append_clash_art(rows, st, 2660, "B", b_ids[3], vfx)

	# Wave 2 (5,000 ms – 10,200 ms): Simultaneous Tier-2 Multi-Cast + Dual Ward Clash
	st.a_qi = _DUMMY_QI_MAX
	st.b_qi = _DUMMY_QI_MAX
	rows.append(_row("pulse", 4800, "A", "", [float(st.a_hp), float(st.a_qi)]))
	rows.append(_row("pulse", 4800, "B", "", [float(st.b_hp), float(st.b_qi)]))
	rows.append(_row("ward_raise", 5000, "A", ward_a, [2400.0]))
	rows.append(_row("ward_raise", 5000, "B", ward_b, [2400.0]))

	# Burst 2A (5,800 – 5,980 ms): Dual Tier-2 + Companion Strikes + Dual Ward Absorb
	_append_clash_art(rows, st, 5800, "A", a_ids[4], vfx)
	_append_clash_art(rows, st, 5800, "B", b_ids[4], vfx)
	_append_clash_art(rows, st, 5860, "A", a_ids[5], vfx)
	_append_clash_art(rows, st, 5860, "B", b_ids[5], vfx)
	_append_clash_companion(rows, st, 5920, "A", "wolf_hound", 420.0)
	_append_clash_companion(rows, st, 5920, "B", "thiet_khai", 410.0)
	rows.append(_row("ward_absorb", 5980, "B", ward_b, [460.0]))
	rows.append(_row("ward_absorb", 5980, "A", ward_a, [460.0]))

	# Burst 2B (8,400 – 8,640 ms): Dual 3-skill Tier-2 burst triggering dual ward_shatter
	_append_clash_art(rows, st, 8400, "A", a_ids[6], vfx)
	_append_clash_art(rows, st, 8400, "B", b_ids[6], vfx)
	_append_clash_art(rows, st, 8460, "A", a_ids[7], vfx)
	_append_clash_art(rows, st, 8460, "B", b_ids[7], vfx)
	_append_clash_art(rows, st, 8520, "A", a_ids[8], vfx)
	_append_clash_art(rows, st, 8520, "B", b_ids[8], vfx)
	rows.append(_row("ward_shatter", 8600, "B", ward_b, []))
	rows.append(_row("ward_shatter", 8640, "A", ward_a, []))

	# Wave 3 (11,500 ms – 17,200 ms): Simultaneous Dual Tier-3 Ultimate Clash
	st.a_qi = _DUMMY_QI_MAX
	st.b_qi = _DUMMY_QI_MAX
	rows.append(_row("pulse", 11200, "A", "", [float(st.a_hp), float(st.a_qi)]))
	rows.append(_row("pulse", 11200, "B", "", [float(st.b_hp), float(st.b_qi)]))

	# Burst 3A (11,500 – 11,560 ms)
	_append_clash_art(rows, st, 11500, "A", a_ids[9], vfx)
	_append_clash_art(rows, st, 11500, "B", b_ids[9], vfx)
	_append_clash_art(rows, st, 11560, "A", a_ids[10], vfx)
	_append_clash_art(rows, st, 11560, "B", b_ids[10], vfx)

	# Burst 3B (15,000 – 15,060 ms)
	_append_clash_art(rows, st, 15000, "A", a_ids[11], vfx)
	_append_clash_art(rows, st, 15000, "B", b_ids[11], vfx)
	_append_clash_art(rows, st, 15060, "A", a_ids[12], vfx)
	_append_clash_art(rows, st, 15060, "B", b_ids[12], vfx)

	# Wave 4 (18,800 ms – 25,600 ms): Total Immortal Chaos Barrage (6+ Overlapping Skills)
	st.a_qi = _DUMMY_QI_MAX
	st.b_qi = _DUMMY_QI_MAX
	rows.append(_row("pulse", 18500, "A", "", [float(st.a_hp), float(st.a_qi)]))
	rows.append(_row("pulse", 18500, "B", "", [float(st.b_hp), float(st.b_qi)]))

	# Burst 4A (18,800 – 19,020 ms): 6 Tier-3 Ultimates erupting across both sides at once
	# Side A staggered 0 / 90 / 180 ms; Side B staggered 40 / 130 / 220 ms
	_append_clash_art(rows, st, 18800, "A", a_ids[13], vfx)
	_append_clash_art(rows, st, 18840, "B", b_ids[13], vfx)
	_append_clash_art(rows, st, 18890, "A", a_ids[14], vfx)
	_append_clash_art(rows, st, 18930, "B", b_ids[14], vfx)
	_append_clash_art(rows, st, 18980, "A", a_ids[15], vfx)
	_append_clash_art(rows, st, 19020, "B", b_ids[15], vfx)

	# Burst 4B (22,500 – 23,000 ms): Final simultaneous double-cast from both sides + tribulation_strike
	_append_clash_art(rows, st, 22500, "A", a_ids[9], vfx)
	_append_clash_art(rows, st, 22500, "B", b_ids[9], vfx)
	_append_clash_art(rows, st, 22580, "A", a_ids[14], vfx)
	_append_clash_art(rows, st, 22580, "B", b_ids[13], vfx)
	var trib_dmg: float = 3600.0
	st.a_hp = maxf(1.0, float(st.a_hp) - trib_dmg)
	rows.append(_row("tribulation_strike", 23000, "B", "tribulation_strike", [
		trib_dmg, trib_dmg, float(st.a_hp), float(st.a_qi), float(st.b_hp), float(st.b_qi)
	], "A"))

	# Clean 2.6 s tail buffer before end
	var end_t_ms: int = 25600
	rows.append(_row("pulse", end_t_ms, "A", "", [float(st.a_hp), _DUMMY_QI_MAX]))
	rows.append(_row("pulse", end_t_ms, "B", "", [float(st.b_hp), _DUMMY_QI_MAX]))

	return {
		"ok": true,
		"winner": "A",
		"ending": "practice",
		"seconds": float(end_t_ms) / 1000.0,
		"place_continent_id": place_cid,
		"region_id": reg_id,
		"is_tribulation": false,
		"engine_rules": engine_rules,
		"a": {
			"name": p_name,
			"realm": "%s · ∞ HP" % p_realm,
			"roots": "Ngũ Hành · Toàn Năng",
			"roots_grade": "Showcase",
			"portrait": p_portrait,
			"hp_max": _DUMMY_HP_MAX,
			"qi_max": _DUMMY_QI_MAX,
			"arts": a_arts,
			"diagram": _showcase_diagram("Immortal Clash Array", "Vạn Pháp Giao Phong Trận", a_ids, lib),
			"diagram_lines": ["Immortal Clash Array · %d Arts" % a_ids.size()],
			"wards": [{"id": ward_a, "model": "shield", "cost": 60.0, "drain": 4.0, "cooldown": 8.0, "up": 6.0, "shield": 2400.0, "block": 0.15, "evade": 0.0}],
			"shields": [{"size": 2400.0, "body": false, "standing": 2400.0, "pieces": 1}],
			"body_shield": 0.12,
			"block": 0.15,
			"evade": 0.10,
			"crit": 0.25,
			"reserved": 60.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [{"id": "wolf_hound", "name": "Huyền Lang Thú", "kind": "beast", "is_swarm": false, "cd": 2.4}],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"sheet": {"ward_pts": 2400.0, "ward_layer": 1, "drain": 4.0, "resist": {}, "soul_res": 0.35, "divine_sense": 520.0, "crit_mult": 1.85, "hregen": 25.0, "healing": 1.0, "power": "∞"},
		},
		"b": {
			"name": "Clash Rival (Đối Thủ Mộc Nhân)",
			"realm": "Hóa Thần Đấu Trụ · ∞ HP",
			"roots": "Âm Dương · Vạn Pháp",
			"roots_grade": "Construct",
			"portrait": {"path": "res://assets/portraits/training_dummy.webp"},
			"hp_max": _DUMMY_HP_MAX,
			"qi_max": _DUMMY_QI_MAX,
			"arts": b_arts,
			"diagram": _showcase_diagram("Rival Counter Array", "Nghịch Pháp Phản Kích Trận", b_ids, lib),
			"diagram_lines": ["Rival Counter Array · %d Arts" % b_ids.size()],
			"wards": [{"id": ward_b, "model": "shield", "cost": 60.0, "drain": 4.0, "cooldown": 8.0, "up": 6.0, "shield": 2400.0, "block": 0.15, "evade": 0.0}],
			"shields": [{"size": 2400.0, "body": false, "standing": 2400.0, "pieces": 1}],
			"body_shield": 0.12,
			"block": 0.15,
			"evade": 0.10,
			"crit": 0.25,
			"reserved": 60.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [{"id": "thiet_khai", "name": "Thiết Khải Linh Trùng", "kind": "swarm", "is_swarm": true, "cd": 2.6}],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"sheet": {"ward_pts": 2400.0, "ward_layer": 1, "drain": 4.0, "resist": {}, "soul_res": 0.35, "divine_sense": 520.0, "crit_mult": 1.85, "hregen": 25.0, "healing": 1.0, "power": "∞"},
		},
		"rows": rows,
	}


## Builds the Stacked Wards & Cinema VFX Showcase DTO (`fight wards`).
## Side A starts with Black Tortoise Shell + Golden Bell and raises a Kim Cương Talisman (3 concentric
## silhouettes); Side B starts with Ice Glacier Shell + Blade Edge Hiding Veil (2 concentric silhouettes).
## Sequences absorbs, individual outer-layer shatters (leaving inner wards glowing), and re-raises.
func _build_wards_showcase_dto(gd: GameData, sess: GameSession = null) -> Dictionary:
	var s: GameSession = sess if sess != null else _session()
	var lib: Dictionary = _combat_library_arts(gd)
	var vfx: Dictionary = _vfx_recipe_arts(gd)
	var a_ids: Array[String] = ["a-branch-in-spring", "aftershock-slam"]
	var b_ids: Array[String] = ["a-thousand-washings", "ambush-talisman"]
	var a_arts: Array = []
	for aid in a_ids:
		var vrec: Dictionary = vfx.get(aid, {}) if vfx.get(aid) is Dictionary else {}
		a_arts.append(_showcase_art_entry(aid, lib, str(vrec.get("element", "metal"))))
	var b_arts: Array = []
	for aid in b_ids:
		var vrec_b: Dictionary = vfx.get(aid, {}) if vfx.get(aid) is Dictionary else {}
		b_arts.append(_showcase_art_entry(aid, lib, str(vrec_b.get("element", "ice"))))

	var place_cid: int = _DebugConsoleOps.pick_showcase_place_cid(s)
	var has_p: bool = _DebugConsoleOps.has_player(s)
	var reg_id: String = str(GameQuery.here(s).get("region_id", "")) if has_p else ""
	var st_p: Dictionary = _DebugConsoleOps.player_status(s) if has_p else {}
	var p_name: String = str(st_p.get("name", "Thanh Huyền Kiếm Tôn")) if has_p else "Thanh Huyền Kiếm Tôn"
	var p_realm: String = (
		str(st_p.get("realm_label", ""))
		if (has_p and gd != null and str(st_p.get("realm_label", "")) != "")
		else "Hóa Thần Viên Mãn"
	)
	var p_portrait: Dictionary = Dictionary(GameQuery.player(s).get("portrait", {})) if has_p else {}
	if p_portrait.is_empty():
		p_portrait = _default_cultivator_portrait("debug_showcase_cultivator")
	var rival_portrait: Dictionary = _default_cultivator_portrait("debug_wards_rival")
	var engine_rules: Dictionary = GameQuery.combat_engine_rules(gd) if gd != null else {}

	var hp_a: float = 24000.0
	var qi_a: float = 12000.0
	var hp_b: float = 24000.0
	var qi_b: float = 12000.0
	var rows: Array = [
		_row("pulse", 0, "A", "", [hp_a, qi_a]),
		_row("pulse", 0, "B", "", [hp_b, qi_b]),
		# 0.8s: Side A stacks Kim Cuong Talisman ON TOP of Black Tortoise + Golden Bell (3 simultaneous wards!)
		_row("tal_ward", 800, "A", "kim_cuong", [600.0]),
		# 2.0s: Side B attacks Side A -> outermost Kim Cuong absorbs 300
		_row("art", 2000, "B", b_ids[0], [40.0, hp_b, qi_b - 40.0]),
		_row("hit", 2000, "B", b_ids[0], [300.0, 0.0, hp_a, qi_a, hp_b, qi_b - 40.0], "A", "", {"ward_sh": 300.0}),
		# 3.4s: Side A attacks Side B -> outermost blade-edge-hiding-veil absorbs 280
		_row("art", 3400, "A", a_ids[0], [40.0, hp_a, qi_a - 40.0]),
		_row("hit", 3400, "A", a_ids[0], [280.0, 0.0, hp_b, qi_b - 40.0, hp_a, qi_a - 40.0], "B", "", {"ward_sh": 280.0}),
		# 4.8s: Side B shatters Side A's outer Kim Cuong layer -> Golden Bell + Black Tortoise stay visibly active!
		_row("art", 4800, "B", b_ids[1], [80.0, hp_b, qi_b - 120.0]),
		_row("hit", 4800, "B", b_ids[1], [350.0, 50.0, hp_a - 50.0, qi_a - 40.0, hp_b, qi_b - 120.0], "A", "", {"ward_sh": 300.0}),
		_row("ward_break", 4850, "A", "kim_cuong", []),
		# 6.8s: Side A shatters Side B's outer blade-edge-hiding-veil -> ice-glacier-shell remains active!
		_row("art", 6800, "A", a_ids[1], [120.0, hp_a - 50.0, qi_a - 160.0]),
		_row("hit", 6800, "A", a_ids[1], [620.0, 20.0, hp_b - 20.0, qi_b - 120.0, hp_a - 50.0, qi_a - 160.0], "B", "", {"ward_sh": 600.0}),
		_row("ward_break", 6850, "B", "blade-edge-hiding-veil", []),
		# 9.2s: Golden Bell shatters on Side A -> Black Tortoise inner ward remains glowing!
		_row("ward_absorb", 8400, "A", "Golden Bell (Kim Chung Tráo)", [350.0]),
		_row("ward_break", 9200, "A", "Golden Bell (Kim Chung Tráo)", []),
		# 11.2s: Side A raises Flame Phoenix ward (`cinder-veil`) & Side B raises `body-mountain-gate-ward`
		_row("ward_raise", 11200, "A", "cinder-veil", [500.0]),
		_row("ward_raise", 11400, "B", "body-mountain-gate-ward", [500.0]),
		_row("pulse", 13500, "A", "", [hp_a - 50.0, qi_a - 160.0]),
		_row("pulse", 13500, "B", "", [hp_b - 20.0, qi_b - 120.0]),
	]
	return {
		"ok": true,
		"winner": "A",
		"ending": "showcase",
		"seconds": 13.5,
		"debug_showcase": true,
		"is_tribulation": false,
		"place_cid": place_cid,
		"region_id": reg_id,
		"engine_rules": engine_rules,
		"a": {
			"name": p_name,
			"realm": p_realm,
			"roots": "Kim · Thổ · Hỏa",
			"portrait": p_portrait,
			"arts": a_arts,
			"diagram": _showcase_diagram("Stacked Ward Array", "Trùng Điệp Hộ Thể Trận", a_ids, lib),
			"diagram_lines": ["Stacked Ward Showcase · 3 Concentric Layers"],
			"wards": [
				{"id": "Black Tortoise Shell (Huyền Quy Giáp)", "model": "shield", "cost": 60.0, "drain": 4.0, "cooldown": 8.0, "up": 8.0, "shield": 800.0, "block": 24.0},
				{"id": "Golden Bell (Kim Chung Tráo)", "model": "shield", "cost": 60.0, "drain": 4.0, "cooldown": 8.0, "up": 8.0, "shield": 700.0, "block": 22.0},
			],
			"shields": [],
			"body_shield": 0.15,
			"slotted_combat": [{"template": "kim_cuong", "tier": 2, "charges": 2, "name": "Kim Cương Phù"}],
			"companions": [],
			"effect_info": {},
			"sheet": {"ward_pts": 2100.0, "ward_layer": 3, "drain": 8.0, "resist": {}, "soul_res": 0.40, "divine_sense": 500.0, "crit_mult": 1.80, "hregen": 20.0, "healing": 1.0, "power": "24k"},
		},
		"b": {
			"name": "Hàn Kiếm Trưởng Lão",
			"realm": "Hóa Thần Trung Kỳ",
			"roots": "Băng · Kim",
			"portrait": rival_portrait,
			"arts": b_arts,
			"diagram": _showcase_diagram("Glacier Blade Array", "Hàn Phong Kiếm Màn Trận", b_ids, lib),
			"diagram_lines": ["Stacked Ward Showcase · 2 Concentric Layers"],
			"wards": [
				{"id": "ice-glacier-shell", "model": "shield", "cost": 60.0, "drain": 4.0, "cooldown": 8.0, "up": 8.0, "shield": 800.0, "block": 24.0},
				{"id": "blade-edge-hiding-veil", "model": "shield", "cost": 60.0, "drain": 4.0, "cooldown": 8.0, "up": 8.0, "shield": 600.0, "block": 20.0},
			],
			"shields": [],
			"body_shield": 0.10,
			"companions": [],
			"effect_info": {},
			"sheet": {"ward_pts": 1400.0, "ward_layer": 2, "drain": 6.0, "resist": {}, "soul_res": 0.35, "divine_sense": 480.0, "crit_mult": 1.75, "hregen": 18.0, "healing": 1.0, "power": "24k"},
		},
		"rows": rows,
	}


func _build_polish_showcase_dto(gd: GameData, sess: GameSession = null) -> Dictionary:
	var s: GameSession = sess if sess != null else _session()
	var lib: Dictionary = _combat_library_arts(gd)
	var vfx: Dictionary = _vfx_recipe_arts(gd)
	var a_ids: Array[String] = ["ice-toll-stamp", "answering-cut", "blade-thousand-cut-return"]
	var b_ids: Array[String] = ["flint-volley", "a-thousand-sleeves"]
	var a_arts: Array = []
	for aid in a_ids:
		var vrec: Dictionary = vfx.get(aid, {}) if vfx.get(aid) is Dictionary else {}
		a_arts.append(_showcase_art_entry(aid, lib, str(vrec.get("element", "ice"))))
	var b_arts: Array = []
	for aid in b_ids:
		var vrec_b: Dictionary = vfx.get(aid, {}) if vfx.get(aid) is Dictionary else {}
		b_arts.append(_showcase_art_entry(aid, lib, str(vrec_b.get("element", "fire"))))

	var place_cid: int = _DebugConsoleOps.pick_showcase_place_cid(s)
	var has_p: bool = _DebugConsoleOps.has_player(s)
	var reg_id: String = str(GameQuery.here(s).get("region_id", "")) if has_p else ""
	var st_p: Dictionary = _DebugConsoleOps.player_status(s) if has_p else {}
	var p_name: String = str(st_p.get("name", "Băng Tâm Kiếm Tôn")) if has_p else "Băng Tâm Kiếm Tôn"
	var p_realm: String = (
		str(st_p.get("realm_label", ""))
		if (has_p and gd != null and str(st_p.get("realm_label", "")) != "")
		else "Nguyên Anh Hậu Kỳ"
	)
	var p_portrait: Dictionary = Dictionary(GameQuery.player(s).get("portrait", {})) if has_p else {}
	if p_portrait.is_empty():
		p_portrait = _default_cultivator_portrait("debug_polish_cultivator")
	var rival_portrait: Dictionary = _default_cultivator_portrait("debug_polish_rival")
	var engine_rules: Dictionary = GameQuery.combat_engine_rules(gd) if gd != null else {}

	var hp_a: float = 10000.0
	var qi_a: float = 5000.0
	var hp_b: float = 10000.0
	var qi_b: float = 5000.0
	var rows: Array = [
		_row("pulse", 0, "A", "", [hp_a, qi_a]),
		_row("pulse", 0, "B", "", [hp_b, qi_b]),
		# 0.4s: Persistent portrait status auras (Burn + Frost + Sealed on B; Empowered on A)
		_row("status", 400, "A", "burn", [2.0, 7200.0], "B"),
		_row("status", 450, "A", "frost", [2.0, 7200.0], "B"),
		_row("status", 500, "A", "sealed", [1.0, 6200.0], "B"),
		_row("empower", 550, "A", a_ids[0], []),
		# 1.1s: Build-engine FEED + BANK + STEP + EMPOWER
		_row("feed", 1100, "A", "", [0, 1, 800.0]),
		_row("bank", 1400, "A", "qi_bank", [1.5]),
		_row("step", 1700, "A", a_ids[1], [2]),
		_row("empower", 1900, "A", a_ids[1], []),
		# 2.3s: Spirit Beast Dragon companion strike (A -> B)
		_row("hit", 2300, "A", "water_dragon_seal", [900.0, 900.0, hp_b - 900.0, qi_b, hp_a, qi_a], "B", "companion"),
		# 3.1s: Movement stance shift ("pressing") + fast sword strike (dash afterimages!)
		_row("movement", 3100, "A", "pressing", ["pressing"]),
		_row("art", 3250, "A", a_ids[1], [40.0, hp_a, qi_a - 40.0]),
		_row("hit", 3250, "A", a_ids[1], [1200.0, 1200.0, hp_b - 2100.0, qi_b, hp_a, qi_a - 40.0], "B"),
		# 3.8s -> 4.6s: Floating Phù Bảo Channel Seal hovers, then snaps cleanly in two on pb_interrupt!
		_row("pb_start", 3800, "B", "phu_bao", []),
		_row("pb_interrupt", 4600, "B", "phu_bao", []),
		# 5.2s: Spirit Insect Swarm companion strike (B -> A)
		_row("hit", 5200, "B", "bich_doc", [1600.0, 1600.0, hp_a - 1600.0, qi_a - 40.0, hp_b - 2100.0, qi_b], "A", "companion"),
		# 5.8s: Composed movement shift + big Heal Wash (>= 12% max HP -> wash + flipbook!)
		_row("movement", 5800, "A", "composed", ["composed"]),
		_row("heal", 5950, "A", "spirit_spring", [1500.0]),
		# 6.4s: Escape ink-mist vanish on B
		_row("escape", 6400, "B", "mist_escape", []),
		# 6.9s: Drop Side B below 25% HP -> Low-HP crimson urgency rim pulse!
		_row("art", 6900, "A", a_ids[2], [120.0, hp_a - 100.0, qi_a - 160.0]),
		_row("hit", 6900, "A", a_ids[2], [5800.0, 5800.0, 2100.0, qi_b, hp_a - 100.0, qi_a - 160.0], "B"),
		# 7.4s: CULL execution crimson-gold cross-slash + focus zoom!
		_row("cull", 7400, "A", a_ids[2], [2100.0], "B"),
		_row("pulse", 8000, "A", "", [hp_a - 100.0, qi_a - 160.0]),
		_row("pulse", 8000, "B", "", [2100.0, qi_b]),
	]
	return {
		"ok": true,
		"winner": "A",
		"ending": "showcase",
		"seconds": 8.0,
		"debug_showcase": true,
		"is_tribulation": false,
		"place_cid": place_cid,
		"region_id": reg_id,
		"engine_rules": engine_rules,
		"a": {
			"name": p_name,
			"realm": p_realm,
			"sect": "Băng Tâm Các",
			"roots": "Băng · Kim",
			"portrait": p_portrait,
			"arts": a_arts,
			"diagram": _showcase_diagram("Glacier Sword Polish Array", "Băng Tâm Kiếm Ý Trận", a_ids, lib),
			"diagram_lines": ["Combat A Polish Showcase · All 6 VFX Features"],
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"companions": [
				{"id": "water_dragon_seal", "name": "Huyền Thủy Giao Long", "kind": "beast", "family": "water_dragon", "element": "water", "cd": 2.4},
			],
			"effect_info": {"qi_bank": {"name": "Tụ Linh Bảo Khố"}},
			"sheet": {"ward_pts": 0.0, "ward_layer": 0, "drain": 0.0, "resist": {}, "soul_res": 0.35, "divine_sense": 480.0, "crit_mult": 1.80, "hregen": 20.0, "healing": 1.0, "power": "18k"},
		},
		"b": {
			"name": "Cổ Trùng Đạo Nhân",
			"realm": "Nguyên Anh Trung Kỳ",
			"sect": "Băng Tâm Các",
			"roots": "Băng · Hỏa · Độc",
			"portrait": rival_portrait,
			"arts": b_arts,
			"diagram": _showcase_diagram("Venom Swarm Array", "Bích Độc Cổ Trận", b_ids, lib),
			"diagram_lines": ["Combat A Polish Rival · Insect Swarm & Phù Bảo"],
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"phu_bao": {"id": "phu_bao", "name": "Cửu Tiêu Lôi Phù Bảo", "element": "fire", "tier": 2, "charges": 2, "max_charges": 2},
			"companions": [
				{"id": "bich_doc", "name": "Bích Độc Cổ Trùng", "kind": "insect", "is_swarm": true, "element": "wood", "cd": 2.2},
			],
			"effect_info": {},
			"sheet": {"ward_pts": 0.0, "ward_layer": 0, "drain": 0.0, "resist": {}, "soul_res": 0.30, "divine_sense": 440.0, "crit_mult": 1.70, "hregen": 15.0, "healing": 1.0, "power": "16k"},
		},
		"rows": rows,
	}


## Builds the Support, Heal, Stance, Buff, Stacking & Status VFX Showcase DTO (`fight support`).
## Showcases all 4 distinct 4x4 Heal Flipbooks with real HP recovery (+450/+520/+610/+480 green popups),
## Portrait-Frame-Native bottom-edge Stance Beds, a simultaneous 6+ state Stackable Coexistence Showcase
## on Side A (Ward + Stance + Buff 5-Sword Halo + Burn + Frost + Bind/Curse Chains), Tolling Golden
## Temple Bell ABOVE the portrait shattering chains while Buff Swords & Stance keep gleaming, plus
## Pure Curses, DoT Ticks, Qi/Soul Drains, and Reflect/Return counters.
## Both sides have 999,999,999 HP and Side B uses the Training Dummy portrait.
func _build_support_showcase_dto(gd: GameData, sess: GameSession = null) -> Dictionary:
	var s: GameSession = sess if sess != null else _session()
	var lib: Dictionary = _combat_library_arts(gd)
	var vfx: Dictionary = _vfx_recipe_arts(gd)

	var support_ids: Array[String] = [
		"apricot-second-spring",
		"bend-not-break",
		"bank-the-furnace",
		"cold-night-lamp",
		"bank-the-kiln-stance",
		"bark-closes",
		"crucible-guard",
		"bark-mantle",
		"bind-the-flame",
		"bell-of-waking",
		"call-the-grain-rain",
		"a-thousand-years",
		"cold-ledger",
		"autumn-comes",
	]
	var a_arts: Array = []
	for aid in support_ids:
		var vrec: Dictionary = vfx.get(aid, {}) if vfx.get(aid) is Dictionary else {}
		var el: String = str(vrec.get("element", "wood"))
		a_arts.append(_showcase_art_entry(aid, lib, el if el != "" else "wood"))

	var place_cid: int = _DebugConsoleOps.pick_showcase_place_cid(s)
	var has_p: bool = _DebugConsoleOps.has_player(s)
	var reg_id: String = str(GameQuery.here(s).get("region_id", "")) if has_p else ""
	var st_p: Dictionary = _DebugConsoleOps.player_status(s) if has_p else {}
	var p_name: String = str(st_p.get("name", "Thanh Huyền Kiếm Tôn")) if has_p else "Thanh Huyền Kiếm Tôn"
	var p_realm: String = (
		str(st_p.get("realm_label", ""))
		if (has_p and gd != null and str(st_p.get("realm_label", "")) != "")
		else "Hóa Thần Viên Mãn"
	)
	var p_portrait: Dictionary = Dictionary(GameQuery.player(s).get("portrait", {})) if has_p else {}
	if p_portrait.is_empty():
		p_portrait = _default_cultivator_portrait("debug_showcase_cultivator")
	var engine_rules: Dictionary = GameQuery.combat_engine_rules(gd) if gd != null else {}

	# Side A starts below max HP with ample headroom for all 4 Heal Flipbooks (+450/+520/+610/+480) + 5x +85 HoT pulses!
	var a_hp: float = _DUMMY_HP_MAX - 3200.0
	var a_qi: float = _DUMMY_QI_MAX
	var b_hp: float = _DUMMY_HP_MAX
	var b_qi: float = _DUMMY_QI_MAX

	var rows: Array = [
		_row("pulse", 0, "A", "", [a_hp, a_qi]),
		_row("pulse", 0, "B", "", [b_hp, b_qi]),
	]

	# Act 1: All 4 Distinct 4x4 Bottom-of-Portrait Heal Flipbooks with real HP recovery (+450, +520, +610, +480)
	# plus apricot-second-spring's real 2 Wood buff stacks (6 s) and 5 per-second +85 HP HoT pulses (1900..5900 ms)!
	for ev in [
		["art", 900, "apricot-second-spring", 450.0, 120.0],
		["stacks", 900, "wood", [2.0, 900.0 + 6000.0, 1.0], "A"],
		["pulse", 1900, "", 85.0, 0.0],
		["art", 2700, "bend-not-break", 520.0, 120.0],
		["pulse", 2900, "", 85.0, 0.0],
		["pulse", 3900, "", 85.0, 0.0],
		["art", 4500, "bank-the-furnace", 610.0, 120.0],
		["pulse", 4900, "", 85.0, 0.0],
		["pulse", 5900, "", 85.0, 0.0],
		["art", 6300, "cold-night-lamp", 480.0, 120.0],
	]:
		var ev_kind: String = str(ev[0])
		var ev_t: int = int(ev[1])
		if ev_kind == "art":
			var qi_cost: float = float(ev[4])
			a_qi = maxf(200.0, a_qi - qi_cost)
			a_hp = minf(_DUMMY_HP_MAX, a_hp + float(ev[3]))
			rows.append(_row("art", ev_t, "A", str(ev[2]), [qi_cost, a_hp, a_qi]))
		elif ev_kind == "stacks":
			rows.append(_row("stacks", ev_t, "A", str(ev[2]), ev[3] as Array, str(ev[4])))
		elif ev_kind == "pulse":
			a_hp = minf(_DUMMY_HP_MAX, a_hp + float(ev[3]))
			rows.append(_row("pulse", ev_t, "A", "", [a_hp, a_qi]))

	# Act 2: Portrait-Frame-Native Stances (8,200 - 12,400 ms) — Held Stance, 4 s Timed Stance, 5 s Timed Stance + real 2 Earth stacks (8 s)
	for st_spec in [
		[8200, "bank-the-kiln-stance"],
		[10300, "bark-closes"],
		[12400, "crucible-guard"],
	]:
		var st_t: int = int(st_spec[0])
		var st_id: String = str(st_spec[1])
		a_qi = maxf(200.0, a_qi - 140.0)
		rows.append(_row("art", st_t, "A", st_id, [140.0, a_hp, a_qi]))
		if st_id == "crucible-guard":
			rows.append(_row("stacks", st_t, "A", "earth", [2.0, float(st_t) + 8000.0, 1.0], "A"))

	# Act 3: Stackable Coexistence Showcase on Side A (13,800 - 18,800 ms):
	# Ward (frame) + Stance (bottom bed until 17.4s) + Buff (5 floating swords + real 3 Wood stacks for 10s) + Burn + Frost + Bind + Curse ALL active simultaneously!
	a_qi = maxf(200.0, a_qi - 120.0)
	rows.append(_row("art", 13800, "A", "bark-mantle", [120.0, a_hp, a_qi]))
	rows.append(_row("stacks", 13800, "A", "wood", [3.0, 13800.0 + 10000.0, 1.0], "A"))
	a_qi = maxf(200.0, a_qi - 120.0)
	rows.append(_row("art", 14800, "A", "bind-the-flame", [120.0, a_hp, a_qi]))
	rows.append(_row("empower", 15200, "A", "bind-the-flame", []))
	rows.append(_row("status", 15600, "B", "burn", [2.0, 24000.0], "A"))
	rows.append(_row("status", 15900, "B", "frost", [2.0, 24000.0], "A"))
	rows.append(_row("status", 16200, "B", "bound", [2.0, 24000.0], "A"))
	rows.append(_row("stacks", 16500, "B", "dark", [2.0, 24000.0, 0.0], "A"))

	# Act 4: Tolling Golden Temple Bell ABOVE Portrait (19,000 - 20,500 ms) shatters chains & strips all afflictions while Buff Swords & Stance keep gleaming!
	a_qi = maxf(200.0, a_qi - 120.0)
	rows.append(_row("art", 19000, "A", "bell-of-waking", [120.0, a_hp, a_qi]))
	rows.append(_row("cleanse", 19200, "A", "bell-of-waking", [16.0]))
	a_qi = maxf(200.0, a_qi - 120.0)
	rows.append(_row("art", 20500, "A", "call-the-grain-rain", [120.0, a_hp, a_qi]))

	# Act 5: Pure Curses & Long-Lived (7.0-9.0 s) Lingering Debuffs on Side B (22,000 - 27,200 ms)
	a_qi = maxf(200.0, a_qi - 140.0)
	rows.append(_row("art", 22000, "A", "a-thousand-years", [140.0, a_hp, a_qi]))
	rows.append(_row("stacks", 22600, "A", "dark", [3.0, 31600.0, 0.0], "B"))
	a_qi = maxf(200.0, a_qi - 120.0)
	rows.append(_row("art", 23500, "A", "cold-ledger", [120.0, a_hp, a_qi]))
	rows.append(_row("status", 24100, "A", "frost", [3.0, 32500.0], "B"))
	rows.append(_row("status", 24900, "A", "burn", [3.0, 33200.0], "B"))
	a_qi = maxf(200.0, a_qi - 140.0)
	rows.append(_row("art", 25900, "A", "autumn-comes", [140.0, a_hp, a_qi]))
	rows.append(_row("status", 26600, "A", "bound", [2.0, 34200.0], "B"))
	rows.append(_row("status", 27200, "A", "sundered", [2.0, 34200.0], "B"))

	# Act 6: DoT Ticks & Curved Soul/Qi Drain Siphons (28,500 - 30,600 ms)
	b_hp = maxf(1.0, b_hp - 320.0)
	rows.append(_row("tick", 28500, "A", "burn", [320.0, 320.0, b_hp, b_qi], "B"))
	b_qi = maxf(100.0, b_qi - 180.0)
	rows.append(_row("qi_tick", 29500, "A", "qi_drain", [180.0, b_hp, b_qi], "B"))
	b_hp = maxf(1.0, b_hp - 450.0)
	rows.append(_row("soul", 30600, "A", "soul", [450.0, b_hp, b_qi], "B"))

	# Act 7: Mirror-Prism Reflect & Return Counters (32,200 - 33,400 ms)
	b_hp = maxf(1.0, b_hp - 420.0)
	rows.append(_row("reflect", 32200, "A", "metal", [420.0, 420.0, b_hp, b_qi], "B"))
	a_hp = maxf(1.0, a_hp - 380.0)
	rows.append(_row("return", 33400, "B", "fire", [380.0, 380.0, a_hp, a_qi], "A"))

	# Clean tail buffer (~36.0 s total; lingering statuses naturally extinguish across 31.6 - 34.2 s)
	var end_t_ms: int = 36000
	rows.append(_row("pulse", end_t_ms, "A", "", [a_hp, _DUMMY_QI_MAX]))
	rows.append(_row("pulse", end_t_ms, "B", "", [b_hp, _DUMMY_QI_MAX]))

	return {
		"ok": true,
		"winner": "A",
		"ending": "practice",
		"seconds": float(end_t_ms) / 1000.0,
		"place_continent_id": place_cid,
		"region_id": reg_id,
		"is_tribulation": false,
		"engine_rules": engine_rules,
		"a": {
			"name": p_name,
			"realm": "%s · ∞ HP" % p_realm,
			"roots": "Ngũ Hành · Toàn Năng",
			"roots_grade": "Showcase",
			"portrait": p_portrait,
			"hp_max": _DUMMY_HP_MAX,
			"qi_max": _DUMMY_QI_MAX,
			"arts": a_arts,
			"diagram": _showcase_diagram("Support & Formation Array", "Hỗ Trợ Huyền Pháp Trận", support_ids, lib),
			"diagram_lines": ["Support & Formation Array · %d Arts" % support_ids.size()],
			"wards": [{"id": "golden-bell", "model": "shield", "cost": 60.0, "drain": 4.0, "cooldown": 8.0, "up": 6.0, "shield": 1500.0, "block": 0.10, "evade": 0.0}],
			"shields": [{"size": 1500.0, "body": false, "standing": 1500.0, "pieces": 1}],
			"body_shield": 0.0,
			"block": 0.10,
			"evade": 0.10,
			"crit": 0.20,
			"reserved": 0.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"sheet": {"ward_pts": 1500.0, "ward_layer": 1, "drain": 0.0, "resist": {}, "soul_res": 0.35, "divine_sense": 480.0, "crit_mult": 1.85, "hregen": 25.0, "healing": 1.0, "power": "∞"},
		},
		"b": {
			"name": "Training Dummy (Mộc Nhân Trụ)",
			"realm": "Luyện Công Mộc Nhân · ∞ HP",
			"roots": "Mộc · Bất Hoại",
			"roots_grade": "Construct",
			"portrait": {"path": "res://assets/portraits/training_dummy.webp"},
			"hp_max": _DUMMY_HP_MAX,
			"qi_max": _DUMMY_QI_MAX,
			"arts": [],
			"diagram": {},
			"diagram_lines": ["Training Dummy · Infinite Vitality"],
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"block": 0.0,
			"evade": 0.0,
			"crit": 0.0,
			"reserved": 0.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"sheet": {"ward_pts": 0.0, "ward_layer": 0, "drain": 0.0, "resist": {}, "soul_res": 0.0, "divine_sense": 100.0, "crit_mult": 1.0, "hregen": 0.0, "healing": 1.0, "power": "∞"},
		},
		"rows": rows,
	}


static func _resolve_clash_art_id(
	preferred_id: String,
	fallback_tier: int,
	lib_arts: Dictionary,
	vfx_arts: Dictionary,
	used_ids: Dictionary
) -> String:
	if lib_arts.has(preferred_id) and (vfx_arts.is_empty() or vfx_arts.has(preferred_id)):
		used_ids[preferred_id] = true
		return preferred_id
	var keys: Array[String] = []
	for k in lib_arts.keys():
		keys.append(str(k))
	keys.sort()
	# Pass 1: matching tier in both lib and vfx, not yet used
	for aid in keys:
		if used_ids.has(aid) or (not vfx_arts.is_empty() and not vfx_arts.has(aid)):
			continue
		var vr: Dictionary = vfx_arts.get(aid, {}) if vfx_arts.get(aid) is Dictionary else {}
		if int(vr.get("tier", 1)) == fallback_tier:
			used_ids[aid] = true
			return aid
	# Pass 2: any unused art in both lib and vfx
	for aid in keys:
		if used_ids.has(aid) or (not vfx_arts.is_empty() and not vfx_arts.has(aid)):
			continue
		used_ids[aid] = true
		return aid
	# Pass 3: any art in lib matching tier
	for aid in keys:
		var vr2: Dictionary = vfx_arts.get(aid, {}) if vfx_arts.get(aid) is Dictionary else {}
		if int(vr2.get("tier", 1)) == fallback_tier:
			return aid
	return keys[0] if not keys.is_empty() else preferred_id


static func _append_clash_art(
	rows: Array,
	st: Dictionary,
	t_ms: int,
	side: String,
	art_id: String,
	vfx_arts: Dictionary
) -> void:
	var vr: Dictionary = vfx_arts.get(art_id, {}) if vfx_arts.get(art_id) is Dictionary else {}
	var tier: int = int(vr.get("tier", 1))
	var idx: int = int(st.hit_idx)
	st.hit_idx = idx + 1
	var dmg: float = _dummy_hit_damage(tier, idx)
	var qi_cost: float = _dummy_art_cost(tier)
	if side == "A":
		st.a_qi = maxf(500.0, float(st.a_qi) - qi_cost)
		st.b_hp = maxf(1.0, float(st.b_hp) - dmg)
		rows.append(_row("art", t_ms, "A", art_id, [qi_cost, float(st.a_hp), float(st.a_qi)]))
		rows.append(_row("hit", t_ms, "A", art_id, [dmg, dmg, float(st.b_hp), float(st.b_qi), float(st.a_hp), float(st.a_qi)]))
	else:
		st.b_qi = maxf(500.0, float(st.b_qi) - qi_cost)
		st.a_hp = maxf(1.0, float(st.a_hp) - dmg)
		rows.append(_row("art", t_ms, "B", art_id, [qi_cost, float(st.b_hp), float(st.b_qi)]))
		rows.append(_row("hit", t_ms, "B", art_id, [dmg, dmg, float(st.a_hp), float(st.a_qi), float(st.b_hp), float(st.b_qi)]))


static func _append_clash_companion(
	rows: Array,
	st: Dictionary,
	t_ms: int,
	side: String,
	comp_id: String,
	dmg: float
) -> void:
	if side == "A":
		st.b_hp = maxf(1.0, float(st.b_hp) - dmg)
		rows.append(_row("hit", t_ms, "A", comp_id, [
			dmg, dmg, float(st.b_hp), float(st.b_qi), float(st.a_hp), float(st.a_qi)
		], "B", "companion"))
	else:
		st.a_hp = maxf(1.0, float(st.a_hp) - dmg)
		rows.append(_row("hit", t_ms, "B", comp_id, [
			dmg, dmg, float(st.a_hp), float(st.a_qi), float(st.b_hp), float(st.b_qi)
		], "A", "companion"))


static func _normalize_dummy_mode(raw: String) -> String:
	var low: String = raw.strip_edges().to_lower()
	if low == "" or low == "all":
		return "all"
	if low in ["tier1", "t1"]:
		return "tier1"
	if low in ["tier2", "t2"]:
		return "tier2"
	if low in ["tier3", "t3"]:
		return "tier3"
	if low in ["tier3_all", "t3_all", "all_tier3"]:
		return "tier3_all"
	if _DUMMY_ELEMENTS.has(low):
		return low
	return ""


static func _normalize_variety_mode(raw: String) -> String:
	var low: String = raw.strip_edges().to_lower()
	if low == "":
		return "wood"
	if _VARIETY_MODES.has(low):
		return low
	match low:
		"moc":
			return "wood"
		"hoa":
			return "fire"
		"thuy":
			return "water"
		"tho":
			return "earth"
		"kim":
			return "metal"
		"bang", "cold":
			return "ice"
		"phong":
			return "wind"
		"loi", "lightning":
			return "thunder"
		"hon_don":
			return "chaos"
		"physical":
			return "phys"
		"t2":
			return "tier2"
		"t3":
			return "tier3"
		"talisman", "phu_bao":
			return "talismans"
	return ""


static func _variety_mode_label(mode: String) -> String:
	match mode:
		"support":
			return "Support Rigs & Heals"
		"tier2":
			return "Tier-2 Signatures"
		"tier3":
			return "Tier-3 Ultimates"
		"talismans":
			return "Talismans & Phù Bảo"
		_:
			return mode.capitalize() + " Variety"


static func _select_variety_arts(lib_arts: Dictionary, vfx_arts: Dictionary, mode: String, count: int = 14) -> Array[String]:
	var pool: Array[String] = []
	for raw_k in vfx_arts.keys():
		var aid: String = str(raw_k)
		if not lib_arts.is_empty() and not lib_arts.has(aid):
			continue
		var vr: Dictionary = vfx_arts[aid] as Dictionary
		var el: String = str(vr.get("element", "")).strip_edges().to_lower()
		var tier: int = int(vr.get("tier", 0))
		var role: String = str(vr.get("cast_role", "attack")).strip_edges().to_lower()
		if mode == "support":
			if role != "attack":
				pool.append(aid)
		elif mode == "tier2":
			if tier == 2:
				pool.append(aid)
		elif mode == "tier3":
			if tier == 3:
				pool.append(aid)
		elif _DUMMY_ELEMENTS.has(mode):
			if el == mode:
				pool.append(aid)
	pool.sort()

	var picked: Array[String] = []
	var seen_id: Dictionary = {}
	var seen_path: Dictionary = {}
	var seen_prop: Dictionary = {}
	var seen_rig: Dictionary = {}
	var seen_fb: Dictionary = {}
	var seen_imp: Dictionary = {}
	var seen_role: Dictionary = {}
	var seen_el: Dictionary = {}

	while picked.size() < count and picked.size() < pool.size():
		var best_id: String = ""
		var best_score: int = -999
		for aid in pool:
			if seen_id.has(aid):
				continue
			var vr: Dictionary = vfx_arts[aid] as Dictionary
			var sig: Dictionary = vr.get("signature", {}) as Dictionary if vr.get("signature") is Dictionary else {}
			var sc: int = 0
			var ps: String = str(sig.get("path_style", ""))
			var pr: String = str(sig.get("prop_id", ""))
			var rg: String = str(sig.get("support_rig", ""))
			var fb: String = str(sig.get("impact_flipbook", ""))
			var hfb: String = str(sig.get("heal_flipbook", ""))
			var imp: String = str(sig.get("impact_style", ""))
			var rl: String = str(vr.get("cast_role", "attack"))
			var el: String = str(vr.get("element", ""))
			if ps != "" and not seen_path.has(ps):
				sc += 6
			if pr != "" and not seen_prop.has(pr):
				sc += 5
			if rg != "" and not seen_rig.has(rg):
				sc += 8
			if fb != "" and not seen_fb.has(fb):
				sc += 6
			if hfb != "" and not seen_fb.has(hfb):
				sc += 7
			if imp != "" and not seen_imp.has(imp):
				sc += 3
			if not seen_role.has(rl):
				sc += 4
			if not seen_el.has(el):
				sc += 4
			if sc > best_score:
				best_score = sc
				best_id = aid
		if best_id == "":
			break
		picked.append(best_id)
		seen_id[best_id] = true
		var bvr: Dictionary = vfx_arts[best_id] as Dictionary
		var bsig: Dictionary = bvr.get("signature", {}) as Dictionary if bvr.get("signature") is Dictionary else {}
		if str(bsig.get("path_style", "")) != "":
			seen_path[str(bsig.get("path_style", ""))] = true
		if str(bsig.get("prop_id", "")) != "":
			seen_prop[str(bsig.get("prop_id", ""))] = true
		if str(bsig.get("support_rig", "")) != "":
			seen_rig[str(bsig.get("support_rig", ""))] = true
		if str(bsig.get("impact_flipbook", "")) != "":
			seen_fb[str(bsig.get("impact_flipbook", ""))] = true
		if str(bsig.get("heal_flipbook", "")) != "":
			seen_fb[str(bsig.get("heal_flipbook", ""))] = true
		if str(bsig.get("impact_style", "")) != "":
			seen_imp[str(bsig.get("impact_style", ""))] = true
		seen_role[str(bvr.get("cast_role", "attack"))] = true
		seen_el[str(bvr.get("element", ""))] = true

	if mode in _DUMMY_ELEMENTS:
		picked.sort_custom(func(a: String, b: String) -> bool:
			var ta: int = int(Dictionary(vfx_arts.get(a, {})).get("tier", 0))
			var tb: int = int(Dictionary(vfx_arts.get(b, {})).get("tier", 0))
			return ta < tb if ta != tb else a < b
		)
	return picked


## Builds an Infinite-HP Training Dummy showcase firing up to [param max_count] distinct arts
## (default 14; up to 60 with `all`) or talismans/Phù Bảo of [param mode] back-to-back spaced
## cleanly 1,650 ms apart so every path, prop, rig, and flipbook can be audited in one pass.
func _build_variety_showcase_dto(
	gd: GameData, mode: String = "wood", s: GameSession = null, max_count: int = 14
) -> Dictionary:
	var sess: GameSession = s if s != null else _session()
	var norm_mode: String = _normalize_variety_mode(mode)
	if norm_mode == "":
		norm_mode = "wood"
	var lib: Dictionary = _combat_library_arts(gd)
	var vfx_doc: Dictionary = gd.file("vfx_recipes") if (gd != null and gd.registry != null and gd.registry.has_file("vfx_recipes")) else {}
	var vfx_arts: Dictionary = Dictionary(vfx_doc.get("arts", {}))
	var vfx_tals: Dictionary = Dictionary(vfx_doc.get("talismans", {}))

	var place_cid: int = _DebugConsoleOps.pick_showcase_place_cid(sess)
	var has_p: bool = _DebugConsoleOps.has_player(sess)
	var reg_id: String = str(GameQuery.here(sess).get("region_id", "")) if has_p else ""
	var st_p: Dictionary = _DebugConsoleOps.player_status(sess) if has_p else {}
	var p_name: String = str(st_p.get("name", "Thanh Huyền Kiếm Tôn")) if has_p else "Thanh Huyền Kiếm Tôn"
	var p_realm: String = (
		str(st_p.get("realm_label", ""))
		if (has_p and str(st_p.get("realm_label", "")) != "")
		else "Hóa Thần Viên Mãn"
	)
	var p_portrait: Dictionary = Dictionary(GameQuery.player(sess).get("portrait", {})) if has_p else {}
	if p_portrait.is_empty():
		p_portrait = _default_cultivator_portrait("debug_showcase_cultivator")
	var engine_rules: Dictionary = GameQuery.combat_engine_rules(gd) if gd != null else {}

	var a_hp: float = _DUMMY_HP_MAX
	var a_qi_max: float = _DUMMY_QI_MAX
	var a_qi: float = a_qi_max
	var dummy_hp: float = _DUMMY_HP_MAX
	var spacing_ms: int = 1650
	var cur_t_ms: int = 900

	var a_arts: Array = []
	var selected_ids: Array[String] = []
	var slotted_combat: Array = []
	var slotted_pb: Dictionary = {}
	var variety_count: int = 14

	var rows: Array = [
		_row("pulse", 0, "A", "", [a_hp, a_qi_max]),
		_row("pulse", 0, "B", "", [_DUMMY_HP_MAX, _DUMMY_QI_MAX]),
	]

	if norm_mode == "talismans":
		var sealed_art: String = "corona-lance-of-totality" if vfx_arts.has("corona-lance-of-totality") else ""
		slotted_pb = {
			"id": "pb:showcase_1",
			"name": "Phù Bảo · Corona Lance",
			"sealed_art_id": sealed_art,
			"sealed_art_name": str(Dictionary(lib.get(sealed_art, {})).get("name", "Corona Lance")),
			"element": "metal",
			"tier": 3,
			"charges": 3,
			"max_charges": 3,
		}
		for i in _VARIETY_TALISMAN_TEMPLATES.size():
			var tpl: String = _VARIETY_TALISMAN_TEMPLATES[i]
			var tal_id: String = "tal:%s:t2" % tpl
			var trec: Dictionary = Dictionary(vfx_tals.get(tpl, {}))
			var tel: String = str(trec.get("element", "fire"))
			var tname: String = str(trec.get("name_en", trec.get("name", tpl)))
			var trole: String = str(trec.get("cast_role", "attack"))
			slotted_combat.append({"id": tal_id, "template_id": tpl, "name": tname, "tier": 2, "element": tel, "qty": 3})
			a_arts.append({"id": tal_id, "name": tname, "cd": 2.0, "cost": 0.0, "pool": "qi", "element": tel, "dtype": tel})
			selected_ids.append(tal_id)
			rows.append(_row("art", cur_t_ms, "A", tal_id, [0.0, a_hp, a_qi]))
			if trole == "attack":
				var tdmg: float = 480.0 + float(i) * 45.0
				dummy_hp = maxf(1.0, dummy_hp - tdmg)
				rows.append(_row("hit", cur_t_ms, "A", tal_id, [tdmg, tdmg, dummy_hp, _DUMMY_QI_MAX, a_hp, a_qi]))
			cur_t_ms += spacing_ms

		# Ability #13: Phù Bảo channel start + interrupt recoil showcase
		rows.append(_row("pb_start", cur_t_ms, "A", "phu_bao", [180.0, 600.0]))
		rows.append(_row("pb_interrupt", cur_t_ms + 520, "A", "phu_bao", [180.0]))
		cur_t_ms += spacing_ms

		# Ability #14: Phù Bảo channel start + sealed-art Phù Bảo strike
		rows.append(_row("pb_start", cur_t_ms, "A", "phu_bao", [240.0, 550.0]))
		var pb_dmg: float = 3400.0
		dummy_hp = maxf(1.0, dummy_hp - pb_dmg)
		rows.append(_row("hit", cur_t_ms + 620, "A", "phu_bao", [pb_dmg, pb_dmg, dummy_hp, _DUMMY_QI_MAX, a_hp, a_qi], "B", "phu_bao", {
			"sealed_art_id": sealed_art,
			"element": "metal",
			"tier": 3,
		}))
		cur_t_ms += spacing_ms
		variety_count = _VARIETY_TALISMAN_TEMPLATES.size() + 2
	else:
		selected_ids = _select_variety_arts(lib, vfx_arts, norm_mode, clampi(max_count, 1, 60))
		variety_count = selected_ids.size()
		for i in selected_ids.size():
			var aid: String = selected_ids[i]
			var vrec: Dictionary = Dictionary(vfx_arts.get(aid, {}))
			var el: String = str(vrec.get("element", "phys"))
			var tier: int = int(vrec.get("tier", 1))
			var role: String = str(vrec.get("cast_role", "attack"))
			a_arts.append(_showcase_art_entry(aid, lib, el if el != "" else "phys"))
			var qi_cost: float = _dummy_art_cost(tier)
			a_qi = maxf(1000.0, a_qi - qi_cost)
			rows.append(_row("art", cur_t_ms, "A", aid, [qi_cost, a_hp, a_qi]))
			if role == "attack":
				var dmg: float = _dummy_hit_damage(tier, i)
				dummy_hp = maxf(1.0, dummy_hp - dmg)
				rows.append(_row("hit", cur_t_ms, "A", aid, [dmg, dmg, dummy_hp, _DUMMY_QI_MAX, a_hp, a_qi]))
			cur_t_ms += spacing_ms

	var end_t_ms: int = maxi(cur_t_ms + 800, 3000)
	rows.append(_row("pulse", end_t_ms, "A", "", [a_hp, a_qi_max]))
	rows.append(_row("pulse", end_t_ms, "B", "", [dummy_hp, _DUMMY_QI_MAX]))

	return {
		"ok": true,
		"winner": "A",
		"ending": "practice",
		"seconds": float(end_t_ms) / 1000.0,
		"variety_mode": norm_mode,
		"variety_count": variety_count,
		"place_continent_id": place_cid,
		"region_id": reg_id,
		"is_tribulation": false,
		"engine_rules": engine_rules,
		"a": {
			"name": p_name,
			"realm": p_realm,
			"roots": "Ngũ Hành · Toàn Năng",
			"roots_grade": "Showcase",
			"portrait": p_portrait,
			"hp_max": a_hp,
			"qi_max": a_qi_max,
			"arts": a_arts,
			"diagram": _showcase_diagram("Variety Audit Array", "Vạn Biến Diễn Võ Trận", selected_ids, lib),
			"diagram_lines": ["%s · %d Abilities" % [_variety_mode_label(norm_mode), variety_count]],
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"block": 0.10,
			"evade": 0.10,
			"crit": 0.25,
			"reserved": 0.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [],
			"slotted_combat": slotted_combat,
			"slotted_phu_bao": slotted_pb,
			"sheet": {"ward_pts": 0.0, "ward_layer": 0, "drain": 0.0, "resist": {}, "soul_res": 0.35, "divine_sense": 480.0, "crit_mult": 1.85, "hregen": 25.0, "healing": 1.0, "power": "9999"},
		},
		"b": {
			"name": "Training Dummy (Mộc Nhân Trụ)",
			"realm": "Luyện Công Mộc Nhân · ∞ HP",
			"roots": "Mộc · Bất Hoại",
			"roots_grade": "Construct",
			"portrait": {"path": "res://assets/portraits/training_dummy.webp"},
			"hp_max": _DUMMY_HP_MAX,
			"qi_max": _DUMMY_QI_MAX,
			"arts": [],
			"diagram": {},
			"diagram_lines": ["Training Dummy · Infinite Vitality"],
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"block": 0.0,
			"evade": 0.0,
			"crit": 0.0,
			"reserved": 0.0,
			"feeds": [],
			"effects": [],
			"effect_info": {},
			"items": [],
			"companions": [],
			"slotted_combat": [],
			"slotted_phu_bao": {},
			"sheet": {"ward_pts": 0.0, "ward_layer": 0, "drain": 0.0, "resist": {}, "soul_res": 0.0, "divine_sense": 100.0, "crit_mult": 1.0, "hregen": 0.0, "healing": 1.0, "power": "∞"},
		},
		"rows": rows,
	}


static func _dummy_mode_label(mode: String) -> String:
	match mode:
		"all":
			return "All Tiers"
		"tier1":
			return "Tier 1 Foundations"
		"tier2":
			return "Tier 2 Signatures"
		"tier3":
			return "Tier 3 Ultimates"
		"tier3_all":
			return "All Tier-3 Ultimates"
		_:
			return mode.capitalize() + " Element"


static func _dummy_hit_damage(tier: int, idx: int) -> float:
	match tier:
		0:
			return float(180 + (idx % 4) * 35)
		1:
			return float(320 + (idx % 5) * 65)
		2:
			return float(880 + (idx % 5) * 145)
		_:
			return float(2600 + (idx % 5) * 400)


static func _dummy_art_cost(tier: int) -> float:
	match tier:
		0:
			return 25.0
		1:
			return 45.0
		2:
			return 85.0
		_:
			return 140.0


static func _select_dummy_arts(lib_arts: Dictionary, vfx_arts: Dictionary, mode: String) -> Array[String]:
	var all_ids: Array[String] = []
	for k in lib_arts.keys():
		var ks: String = str(k)
		if vfx_arts.has(ks):
			all_ids.append(ks)
	if all_ids.is_empty():
		for k in lib_arts.keys():
			all_ids.append(str(k))
	all_ids.sort()

	if mode == "all":
		var out_all: Array[String] = []
		var seen_all: Dictionary = {}
		var seen_arch: Dictionary = {}
		var seen_el: Dictionary = {}
		for cid in _DUMMY_ALL_CURATED:
			if lib_arts.has(cid) and (vfx_arts.is_empty() or vfx_arts.has(cid)) and not seen_all.has(cid):
				out_all.append(cid)
				seen_all[cid] = true
				var vr: Dictionary = vfx_arts.get(cid, {}) if vfx_arts.get(cid) is Dictionary else {}
				seen_arch[str(vr.get("archetype", ""))] = true
				seen_el[str(vr.get("element", ""))] = true
		if out_all.size() < 20:
			var extras: Array[String] = _pick_diverse_arts(all_ids, vfx_arts, 20 - out_all.size(), seen_all, seen_arch, seen_el)
			out_all.append_array(extras)
		return out_all

	if mode == "tier3_all":
		var all_t3: Array[String] = []
		for aid in all_ids:
			var vr_t3: Dictionary = vfx_arts.get(aid, {}) if vfx_arts.get(aid) is Dictionary else {}
			if int(vr_t3.get("tier", 1)) == 3:
				all_t3.append(aid)
		return all_t3

	if mode in ["tier1", "tier2", "tier3"]:
		var target_tier: int = 1 if mode == "tier1" else (2 if mode == "tier2" else 3)
		var pool_t: Array[String] = []
		for aid in all_ids:
			var vr: Dictionary = vfx_arts.get(aid, {}) if vfx_arts.get(aid) is Dictionary else {}
			if int(vr.get("tier", 1)) == target_tier:
				pool_t.append(aid)
		return _pick_diverse_arts(pool_t, vfx_arts, 16)

	# Element filter: up to 16 arts balanced across Tiers 1 -> 2 -> 3, sorted Tier 1 -> 2 -> 3
	var by_tier: Dictionary = {0: [], 1: [], 2: [], 3: []}
	for aid in all_ids:
		var vr: Dictionary = vfx_arts.get(aid, {}) if vfx_arts.get(aid) is Dictionary else {}
		var lr: Dictionary = lib_arts.get(aid, {}) if lib_arts.get(aid) is Dictionary else {}
		var el: String = str(vr.get("element", "")).to_lower()
		if el == "":
			el = str(lr.get("element", "")).to_lower()
		if el != mode:
			continue
		var t: int = clampi(int(vr.get("tier", 1)), 0, 3)
		(by_tier[t] as Array).append(aid)

	var picked: Array[String] = []
	var seen: Dictionary = {}
	var seen_a: Dictionary = {}
	var seen_e: Dictionary = {}
	# First reserve balanced slices from Tier 3 (up to 6), Tier 2 (up to 5), Tier 1 (up to 5)
	var quotas: Array = [[3, 6], [2, 5], [1, 5]]
	for pair in quotas:
		var t_key: int = int(pair[0])
		var cap: int = int(pair[1])
		var bucket: Array[String] = []
		for x in Array(by_tier[t_key]):
			bucket.append(str(x))
		var chunk: Array[String] = _pick_diverse_arts(bucket, vfx_arts, mini(cap, 16 - picked.size()), seen, seen_a, seen_e)
		picked.append_array(chunk)
	# Backfill any remaining slots up to 16 from T1 -> T2 -> T3 -> T0
	for t_fill in [1, 2, 3, 0]:
		if picked.size() >= 16:
			break
		var bucket_f: Array[String] = []
		for x in Array(by_tier[t_fill]):
			bucket_f.append(str(x))
		var chunk_f: Array[String] = _pick_diverse_arts(bucket_f, vfx_arts, 16 - picked.size(), seen, seen_a, seen_e)
		picked.append_array(chunk_f)

	# Sort selected element arts cleanly from Tier 1 -> Tier 2 -> Tier 3
	picked.sort_custom(func(a_id: String, b_id: String) -> bool:
		var va: Dictionary = vfx_arts.get(a_id, {}) if vfx_arts.get(a_id) is Dictionary else {}
		var vb: Dictionary = vfx_arts.get(b_id, {}) if vfx_arts.get(b_id) is Dictionary else {}
		var ta: int = int(va.get("tier", 1))
		var tb: int = int(vb.get("tier", 1))
		if ta != tb:
			return ta < tb
		return a_id < b_id
	)
	return picked


static func _pick_diverse_arts(
	pool: Array[String],
	vfx_arts: Dictionary,
	limit: int,
	seen_ids: Dictionary = {},
	seen_arch: Dictionary = {},
	seen_el: Dictionary = {}
) -> Array[String]:
	var out: Array[String] = []
	if limit <= 0 or pool.is_empty():
		return out
	# Pass 1: new archetype AND new element
	for aid in pool:
		if out.size() >= limit:
			return out
		if seen_ids.has(aid):
			continue
		var vr: Dictionary = vfx_arts.get(aid, {}) if vfx_arts.get(aid) is Dictionary else {}
		var arch: String = str(vr.get("archetype", ""))
		var el: String = str(vr.get("element", ""))
		if arch != "" and el != "" and not seen_arch.has(arch) and not seen_el.has(el):
			out.append(aid)
			seen_ids[aid] = true
			seen_arch[arch] = true
			seen_el[el] = true
	# Pass 2: new archetype
	for aid in pool:
		if out.size() >= limit:
			return out
		if seen_ids.has(aid):
			continue
		var vr: Dictionary = vfx_arts.get(aid, {}) if vfx_arts.get(aid) is Dictionary else {}
		var arch: String = str(vr.get("archetype", ""))
		var el: String = str(vr.get("element", ""))
		if arch != "" and not seen_arch.has(arch):
			out.append(aid)
			seen_ids[aid] = true
			seen_arch[arch] = true
			if el != "":
				seen_el[el] = true
	# Pass 3: new element
	for aid in pool:
		if out.size() >= limit:
			return out
		if seen_ids.has(aid):
			continue
		var vr: Dictionary = vfx_arts.get(aid, {}) if vfx_arts.get(aid) is Dictionary else {}
		var el: String = str(vr.get("element", ""))
		if el != "" and not seen_el.has(el):
			out.append(aid)
			seen_ids[aid] = true
			seen_el[el] = true
	# Pass 4: fill remaining deterministically
	for aid in pool:
		if out.size() >= limit:
			return out
		if seen_ids.has(aid):
			continue
		out.append(aid)
		seen_ids[aid] = true
	return out


static func _showcase_art_entry(art_id: String, lib: Dictionary, fallback_el: String) -> Dictionary:
	var rec: Dictionary = lib.get(art_id, {}) if lib.get(art_id) is Dictionary else {}
	var el: String = str(rec.get("element", "")).strip_edges()
	if el == "":
		el = fallback_el
	var dt: String = str(rec.get("dtype", "")).strip_edges()
	if dt == "":
		dt = el
	return {
		"id": art_id,
		"name": str(rec.get("name", art_id)),
		"rule": str(rec.get("rule", "")),
		"cd": float(rec.get("cooldown", rec.get("cd", 3.0))),
		"cost": float(rec.get("cost", 40.0)),
		"element": el,
		"dtype": dt,
		"charges": 0,
		"steps": 0,
		"empower": 0,
		"heal": 0.0,
		"pool": "qi",
		"statuses": [],
	}


static func _showcase_diagram(
	name_en: String,
	name_vi: String,
	art_ids: Array[String],
	lib: Dictionary = {}
) -> Dictionary:
	var nodes: Array = []
	var count: int = art_ids.size()
	var cols: int = count if count <= 5 else (5 if count >= 17 else 4)
	for i in count:
		var aid: String = art_ids[i]
		var rec: Dictionary = lib.get(aid, {}) if lib.get(aid) is Dictionary else {}
		var aname: String = str(rec.get("name", aid))
		var pos_v: Array = [float(i), 0.0] if count <= 5 else [float(i % cols), float(i / cols)]
		nodes.append({
			"n": i + 1,
			"polarity": "+" if (i % 2 == 0) else "-",
			"words": "",
			"pos": pos_v,
			"open": true,
			"unlock": 1,
			"slot": i,
			"art": aid,
			"art_name": aname,
			"icon": "",
		})
	return {
		"name": name_en,
		"name_vi": name_vi,
		"idea": "Showcase",
		"share": 1.0,
		"laid": true,
		"nodes": nodes,
		"links": [],
		"figure": [],
	}


static func _row(
	kind: String,
	t_ms: int,
	side: String,
	art: String = "",
	values: Array = [],
	other: String = "",
	hit_kind: String = "",
	extra: Dictionary = {}
) -> Dictionary:
	var out := {
		"kind": kind,
		"t_ms": t_ms,
		"side": side,
		"other": other,
		"art": art,
		"hit_kind": hit_kind,
		"values": values,
	}
	for k in extra:
		out[k] = extra[k]
	return out


# --- Helpers ------------------------------------------------------------------


func _session() -> GameSession:
	if _session_getter.is_valid():
		var v: Variant = _session_getter.call()
		if v is GameSession:
			return v as GameSession
	return null


func _data(s: GameSession) -> GameData:
	return _DebugConsoleOps.session_data(s, _gd)


func _fight_screen() -> FightScreen:
	if _host == null or not is_instance_valid(_host):
		return null
	if _host.has_method(&"debug_fight_screen"):
		return _host.call(&"debug_fight_screen") as FightScreen
	if _host is FightScreen:
		return _host as FightScreen
	return _host.get("_fight") as FightScreen


func _audio_manager() -> AudioManager:
	if _host == null or not is_instance_valid(_host):
		return null
	if _host.has_method(&"audio_manager"):
		return _host.call(&"audio_manager") as AudioManager
	return null


func _open_fight_on_host(dto: Dictionary, situation: String) -> void:
	dto["debug_showcase"] = true
	if _host != null and _host.has_method(&"debug_open_fight"):
		_host.call(&"debug_open_fight", dto, situation)
		return
	var fs: FightScreen = _fight_screen()
	if fs != null:
		fs.open_fight(dto, situation)


func _refresh_host() -> void:
	if _host != null and is_instance_valid(_host):
		if _host.has_method(&"_refresh"):
			_host.call(&"_refresh")
		if _host.has_method(&"debug_refresh_open_screens"):
			_host.call(&"debug_refresh_open_screens")


func _refresh_status_badge() -> void:
	var s: GameSession = _session()
	var st_p: Dictionary = _DebugConsoleOps.player_status(s)
	if not bool(st_p.get("has_player", false)):
		_status_lbl.text = "NO SESSION"
		return
	var rlbl: String = str(st_p.get("realm_label", ""))
	var fs: FightScreen = _fight_screen()
	var ftag: String = " · FIGHT OPEN" if (fs != null and fs.visible) else ""
	_status_lbl.text = "%s · %s · %d LT%s" % [str(st_p.get("name", "")), rlbl, int(st_p.get("linh_thach", 0)), ftag]


func _combat_library_arts(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file("combat_library"):
		return {}
	var arts_v: Variant = gd.file("combat_library").get("arts", {})
	return arts_v as Dictionary if arts_v is Dictionary else {}


func _vfx_recipe_arts(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file("vfx_recipes"):
		return {}
	var arts_v: Variant = gd.file("vfx_recipes").get("arts", {})
	return arts_v as Dictionary if arts_v is Dictionary else {}


func _resolve_art_id(raw: String, lib_arts: Dictionary, vfx_arts: Dictionary) -> String:
	if lib_arts.has(raw) or vfx_arts.has(raw):
		return raw
	var low: String = raw.to_lower()
	for k in lib_arts.keys():
		if str(k).to_lower() == low:
			return str(k)
	for k in vfx_arts.keys():
		if str(k).to_lower() == low:
			return str(k)
	for k in lib_arts.keys():
		if str(k).to_lower().begins_with(low):
			return str(k)
	return raw


func _default_ward_id(gd: GameData, side: String) -> String:
	if gd != null and gd.registry != null and gd.registry.has_file("sfx_recipes"):
		var wards_v: Variant = gd.file("sfx_recipes").get("wards", {})
		if wards_v is Dictionary and not (wards_v as Dictionary).is_empty():
			var keys: Array = (wards_v as Dictionary).keys()
			keys.sort()
			if side == "B" and keys.size() > 1:
				return str(keys[1])
			return str(keys[0])
	return "Black Tortoise Shell (Huyền Quy Giáp)" if side == "B" else "Golden Bell (Kim Chung Tráo)"


func _parse_realm_index(gd: GameData, raw: String) -> int:
	var realms: Array = gd.realms()
	if realms.is_empty():
		return -1
	var max_idx: int = realms.size() - 1
	var s: String = raw.strip_edges().to_lower()
	if s.is_valid_int():
		var n: int = s.to_int()
		if n >= 1 and n <= 6:
			return clampi(n - 1, 0, max_idx)
		if n == 0:
			return 0
		return -1
	var by_id: int = gd.realm_index(s)
	if by_id >= 0:
		return by_id
	var by_name: int = gd.realm_index_by_name(raw)
	if by_name >= 0:
		return by_name
	const EN_ALIASES := {
		"qi": 0, "qi_refining": 0, "luyen_khi": 0,
		"foundation": 1, "truc_co": 1,
		"core": 2, "golden_core": 2, "ket_dan": 2,
		"nascent": 3, "nascent_soul": 3, "nguyen_anh": 3,
		"deity": 4, "soul_formation": 4, "hoa_than": 4,
	}
	if EN_ALIASES.has(s):
		return clampi(int(EN_ALIASES[s]), 0, max_idx)
	for i in realms.size():
		var r: Dictionary = realms[i]
		if str(r.get("id", "")).to_lower().contains(s) or str(r.get("name", "")).to_lower().contains(s):
			return i
	return -1


static func _parse_stage(raw: String) -> int:
	var s: String = raw.strip_edges().to_lower()
	if s.is_valid_int():
		var n: int = s.to_int()
		return n if (n >= 0 and n <= 3) else -1
	match s:
		"early", "so", "so_ky":
			return 0
		"mid", "middle", "trung", "trung_ky":
			return 1
		"late", "hau", "hau_ky":
			return 2
		"peak", "perfection", "great_perfection", "vien_man", "dai_vien_man":
			return 3
	return -1


static func _parse_flag_value(raw: String) -> Variant:
	var t: String = raw.strip_edges()
	var tl: String = t.to_lower()
	if tl == "true":
		return true
	if tl == "false":
		return false
	if t.is_valid_int():
		return t.to_int()
	if t.is_valid_float():
		return t.to_float()
	return t


func _item_catalog(gd: GameData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h in gd.herbs():
		if h is Dictionary:
			out.append({"kind": "herb", "id": str((h as Dictionary).get("id", "")), "name": str((h as Dictionary).get("name", ""))})
	for r in gd.recipes():
		if r is Dictionary:
			out.append({"kind": "pill", "id": str((r as Dictionary).get("id", "")), "name": str((r as Dictionary).get("name", ""))})
	for m in gd.materials():
		if m is Dictionary:
			out.append({"kind": "material", "id": str((m as Dictionary).get("id", "")), "name": str((m as Dictionary).get("name", ""))})
	if gd.registry.has_file("items_treasures"):
		for tr in Array(gd.file("items_treasures").get("treasures", [])):
			if tr is Dictionary:
				out.append({"kind": "treasure", "id": str((tr as Dictionary).get("id", "")), "name": str((tr as Dictionary).get("name", ""))})
	if gd.registry.has_file("crafting_talismans"):
		for tl in Array(gd.file("crafting_talismans").get("talismans", [])):
			if tl is Dictionary:
				out.append({"kind": "talisman", "id": str((tl as Dictionary).get("id", "")), "name": str((tl as Dictionary).get("name", ""))})
	for ni in gd.named_items():
		if ni is Dictionary:
			out.append({"kind": "artifact", "id": str((ni as Dictionary).get("id", "")), "name": str((ni as Dictionary).get("name", ""))})
	return out


# --- Autocomplete & Input Plumbing --------------------------------------------


func _arg_candidates(cmd: String, arg_index: int, tokens: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var s: GameSession = _session()
	var gd: GameData = _data(s)
	match cmd:
		"help":
			if arg_index == 1:
				return _COMMAND_ORDER.duplicate()
		"open":
			if arg_index == 1:
				out.append("list")
				out.append_array(_SCREEN_TARGETS)
				return out
		"fight":
			if arg_index == 1:
				return PackedStringArray(["tier3", "dummy", "variety", "clash", "support", "wards", "polish", "tribulation", "blind", "random"])
			if arg_index == 2 and tokens.size() > 1 and tokens[1].to_lower() == "dummy":
				return _DUMMY_MODES.duplicate()
			if arg_index == 2 and tokens.size() > 1 and tokens[1].to_lower() == "variety":
				return _VARIETY_MODES.duplicate()
			if arg_index == 2 and tokens.size() > 1 and tokens[1].to_lower() == "tribulation":
				out.append("list")
				out.append("random")
				out.append_array(_DebugConsoleOps.tribulation_boss_ids(s, gd))
				return out
			if arg_index == 3 and tokens.size() > 2 and tokens[1].to_lower() == "variety":
				return PackedStringArray(["all"])
		"ward":
			if arg_index == 1:
				return PackedStringArray(["raise", "absorb", "crack", "shatter", "clear"])
			if arg_index == 2:
				return PackedStringArray(["A", "B"])
		"flag":
			if arg_index == 1:
				return PackedStringArray(["list", "get", "set", "clear"])
		"audio":
			if arg_index == 1:
				return PackedStringArray(["status", "sfx", "ui", "skip"])
			if arg_index == 2 and gd != null and gd.registry != null and gd.registry.has_file("audio_config"):
				var sub: String = tokens[1].to_lower() if tokens.size() > 1 else ""
				var acfg: Dictionary = gd.file("audio_config")
				if sub in ["sfx", "ui"]:
					for k in Dictionary(Dictionary(acfg.get(sub, {})).get("cues", {})).keys():
						out.append(str(k))
					out.sort()
					return out
		"realm":
			if arg_index == 1 and gd != null:
				for r in gd.realms():
					out.append(str(r.get("id", "")))
				return out
			if arg_index == 2:
				return PackedStringArray(["0", "1", "2", "3", "early", "mid", "late", "peak"])
		"vfx":
			if arg_index == 1:
				out.append("list")
				out.append("tribulation")
				for k in _combat_library_arts(gd).keys():
					out.append(str(k))
				out.sort()
				return out
			if arg_index == 2:
				return PackedStringArray(["A", "B"])
		"event":
			if arg_index == 1 and gd != null and gd.registry != null:
				out.append("list")
				if gd.registry.has_file("events_stories"):
					for st in Array(gd.file("events_stories").get("stories", [])):
						if st is Dictionary:
							out.append(str((st as Dictionary).get("id", "")))
				if gd.registry.has_file("events_templates"):
					for tpl in Array(gd.file("events_templates").get("templates", [])):
						if tpl is Dictionary:
							out.append(str((tpl as Dictionary).get("id", "")))
				out.sort()
				return out
		"tp":
			if arg_index == 1 and s != null:
				out.append("list")
				for pl in GameQuery.known_places(s):
					if pl is Dictionary:
						out.append(str((pl as Dictionary).get("id", "")))
						var nm: String = str((pl as Dictionary).get("name", ""))
						if nm != "":
							out.append(nm)
				return out
		"give_item":
			if arg_index == 1 and gd != null:
				out.append("list")
				for e in _item_catalog(gd):
					out.append(str(e.id))
				out.sort()
				return out
	return out


func _apply_tab_complete() -> void:
	var res: Dictionary = autocomplete(_input_edit.text)
	var completed: String = str(res.get("completed", _input_edit.text))
	var matches: PackedStringArray = res.get("matches", PackedStringArray())
	if completed != _input_edit.text:
		_input_edit.text = completed
		_input_edit.caret_column = completed.length()
	if matches.is_empty():
		_hint_lbl.text = "No matches · Tab: autocomplete · ↑/↓: history · ` / Esc: close"
	elif matches.size() == 1:
		_reset_hint()
	else:
		var preview: PackedStringArray = matches.slice(0, mini(matches.size(), 8))
		var suffix: String = " (+%d more)" % (matches.size() - preview.size()) if matches.size() > preview.size() else ""
		_hint_lbl.text = "Matches: %s%s" % ["  ".join(preview), suffix]


func _step_history(dir: int) -> void:
	if _history.is_empty():
		return
	if _history_idx == -1:
		if dir > 0:
			return
		_history_draft = _input_edit.text
		_history_idx = _history.size() - 1
	else:
		_history_idx += dir
		if _history_idx < 0:
			_history_idx = 0
		elif _history_idx >= _history.size():
			_history_idx = -1
			_input_edit.text = _history_draft
			_input_edit.caret_column = _input_edit.text.length()
			return
	_input_edit.text = _history[_history_idx]
	_input_edit.caret_column = _input_edit.text.length()


func _push_history(line: String) -> void:
	if _history.is_empty() or _history[_history.size() - 1] != line:
		_history.append(line)
		if _history.size() > MAX_HISTORY:
			_history.pop_front()
	_history_idx = -1
	_history_draft = ""


func _on_input_submitted(text: String) -> void:
	_input_edit.clear()
	_reset_hint()
	execute(text)
	_focus_input()


func _on_input_text_changed(new_text: String) -> void:
	if new_text.contains("`"):
		var clean: String = new_text.replace("`", "")
		_input_edit.text = clean
		_input_edit.caret_column = clean.length()


func _strip_stray_backtick() -> void:
	if _input_edit.text.contains("`"):
		var clean: String = _input_edit.text.replace("`", "")
		_input_edit.text = clean
		_input_edit.caret_column = clean.length()


func _focus_input() -> void:
	if is_inside_tree():
		_input_edit.grab_focus()
		_input_edit.call_deferred(&"grab_focus")


func _reset_hint() -> void:
	_hint_lbl.text = "Tab: autocomplete · ↑/↓: history · ` / Esc: close"


func _append_bbcode(bb: String, plain: String) -> void:
	_log_plain.append(plain)
	if _log_plain.size() > 400:
		_log_plain.pop_front()
	_log.append_text(bb + "\n")


static func _escape_bbcode(s: String) -> String:
	return s.replace("[", "[lb]")


static func _raw_text_preview(v: Variant) -> String:
	if v is String:
		return v as String
	if v is Array and not (v as Array).is_empty():
		return str((v as Array)[0])
	return str(v)


static func _split_tokens(line: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var cur: String = ""
	var in_quote: String = ""
	for i in line.length():
		var ch: String = line.substr(i, 1)
		if in_quote != "":
			if ch == in_quote:
				in_quote = ""
			else:
				cur += ch
		elif ch == "\"" or ch == "'":
			in_quote = ch
		elif ch == " " or ch == "\t":
			if cur != "":
				out.append(cur)
				cur = ""
		else:
			cur += ch
	if cur != "":
		out.append(cur)
	return out


static func _prefix_matches(pool: PackedStringArray, prefix: String) -> PackedStringArray:
	var low: String = prefix.to_lower()
	var matches: PackedStringArray = PackedStringArray()
	var seen: Dictionary = {}
	for item in pool:
		var s: String = str(item)
		if s == "" or seen.has(s):
			continue
		if low == "" or s.to_lower().begins_with(low):
			seen[s] = true
			matches.append(s)
	return matches


static func _common_prefix(items: PackedStringArray) -> String:
	if items.is_empty():
		return ""
	var pref: String = items[0]
	for i in range(1, items.size()):
		var cur: String = items[i]
		var lim: int = mini(pref.length(), cur.length())
		var j: int = 0
		while j < lim and pref.substr(j, 1).to_lower() == cur.substr(j, 1).to_lower():
			j += 1
		pref = pref.substr(0, j)
		if pref == "":
			break
	return pref


static func _ok(msg: String) -> Dictionary:
	return {"ok": true, "output": msg}


static func _info(msg: String) -> Dictionary:
	return {"ok": true, "info": true, "output": msg}


static func _err(msg: String) -> Dictionary:
	return {"ok": false, "output": msg}
