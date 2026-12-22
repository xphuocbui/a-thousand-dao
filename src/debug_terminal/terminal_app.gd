class_name TerminalApp
extends RefCounted
## The debug terminal: parses commands, calls [GameSession] and prints [TerminalViews].

const _TerminalJson := preload("res://src/debug_terminal/terminal_json.gd")
const _Snapshots := preload("res://src/debug_terminal/terminal_snapshots.gd")

const HELP := [
	[
		"General",
		[
			["help [command]", "this list"],
			["quit", "leave"],
			["status", "the HUD (bars, goals)"],
			["<number> / Enter", "run a menu entry / show the menu again"],
			["menu on|off", "show the numbered menu after each turn"],
			["goals", "everything worth doing now, most urgent first"],
			["save [slot] / load [slot] / saves", "save files in user://saves"],
			["color on|off", "ANSI colours (on by default in a console)"],
		]
	],
	[
		"New life",
		[
			["new", "character creation (One Life / Continue, Thiên Định or Tự Định), then world generation"],
			["new quick [name] [seed] [one_life|continue]", "roll and accept immediately (scripts)"],
		]
	],
	[
		"Character",
		[
			["sheet", "full character sheet"],
			["explain <what>", "breakdown of any number: rate power life ngo_tinh attack_pct ..."],
			["inv", "inventory"],
			["field", "linh điền (herb plots, ripeness)"],
			["recipes", "đan phương with odds"],
			["chronicle", "your life story so far"],
			[
				"rankings [realm|top]",
				"Power Rankings: a realm's ranking by rating, or the Vấn Đỉnh Bảng (when ratings are on)"
			],
			["sect", "your sect, rank, standing and contribution; or the sect whose seat is here"],
			[
				"continent [region id | place <id>]",
				"the authored continent (read only: regions, sects, places, routes and trip times)"
			],
			[
				"join [sect id] | promote | leave [desert]",
				"join a sect at its seat; rise a rank (realm, contribution, standing); leave, or desert"
			],
			["achievements", "thành tựu across lives (Thiên Định lives only; debug commands disqualify a life)"],
			["codex [book]", "Thiên Thư: 10-book profile knowledge (seen/known) and past lives chronicle"],
			[
				"tribulation [preview|result|reward <n>]",
				"Heavenly Tribulation preview, last wave summary, or claim survival reward"
			],
			[
				"succession | heir <id> [extra] | rebirth [opts] | end_playthrough",
				"Continue-mode succession after death"
			],
		]
	],
	[
		"Actions (cost time)",
		[
			["cul [seasons]", "tu luyện (default 1 season)"],
			["bequan <years>", "closed-door cultivation, no events"],
			[
				"retreat [recipe id | preview [recipe id]]",
				"closed-door retreat until target recipe herbs ripen (no auto-harvest)"
			],
			["mission", "sect mission at your sect HQ, or bounty in a town"],
			["explore", "search this place (events, lost treasures)"],
			["go [place id]", "travel along a road (no id: pick from a list)"],
			["craft [recipe id]", "luyện đan, one season (no id: pick)"],
			["breakthrough [notalisman] [burn] [confirm]", "attempt the great breakthrough into the next realm"],
			["work build <id> [element]", "build a work on the land here (costs time; bare 'work'/'works' inspects)"],
		]
	],
	[
		"Actions (free)",
		[
			["tech", "known techniques, layers, slots"],
			["slot main|aux1|aux2|second <row> | slot clear <slot>", "change technique slots"],
			["plant [herb id|item id]", "buy a seed / transplant a herb (at home)"],
			["harvest [plot|all]", "harvest herbs"],
			["plant_plan [recipe id] | apply_plan [recipe id]", "inspect or atomically apply the Realms Plant Plan"],
			["use [item id]", "eat a pill"],
			["equip|unequip [item id] [slot]", "pháp bảo; slot: weapon armour ring necklace extra"],
			["nurture <item id>", "capability #3: the treasure nurtured within"],
			["learn [item id]", "switch công pháp"],
			["market / buy [id] / sell [id]", "trade at a market (market & buy picker are read-only)"],
			["talk [person id] [what you say]", "conversation (LLM or template)"],
			["event / choose <n>", "read / answer the pending event"],
			["mercy [spare|kill]", "resolve a pending post-duel Mercy decision (spare or kill)"],
		]
	],
	[
		"Crafts",
		[
			["refine [design] [tier]", "luyện khí: refine a pháp bảo, one season (no design: pick); 'explain refine'"],
			["formation", "trận pháp at your động phủ: levels, next cost, upkeep"],
			["formation build [id]", "raise a formation one level, one season (no id: pick); 'explain upkeep'"],
			["talisman [id]", "phù lục: draw a batch, one season (no id: pick); used automatically in fights/escapes"],
			["beasts / release <id>", "linh thú: your beasts (tame them by beating them in events), feeding, loyalty"],
		]
	],
	[
		"World",
		[
			["look", "this place, people, roads"],
			["map", "all regions and roads"],
			["travel <place> [fly]", "go anywhere you know of by the quickest way; 'fly' from Trúc Cơ"],
			["search", "a season searching this region with your clues"],
			["teleport [city] / array [city]", "jump between teleport-array cities for a fee (no arg lists arrays)"],
			[
				"work / works [build <id> [element]]",
				"inspect or build works on the land here (layer 2 where you hold it, layer 1 at home)"
			],
			["abode [<x> <y> [part]|raise|claim|sleep]", "inspect, open, raise, claim, or sleep a cave abode"],
			[
				"residence rent|buy <grade>",
				"a home in a settlement or sect ground (grades by place, rent by Formula M)"
			],
			["clues", "rumours, jade slips and maps you hold"],
			["news [n]", "recent world events"],
			["legends [n]", "history of the world"],
			[
				"db stats|people|sects|places|items|events [filter]",
				"dev/QA inspection oracle: unredacted database queries (does not set cheated)"
			],
			["db show <id>", "dev/QA inspection oracle: any record with its history (redacts w_meta ledger)"],
		]
	],
	[
		"Đạo Đồ",
		[
			["tree", "points and openable đạo văn"],
			["tree map [all]", "ASCII map (around your start, or all)"],
			["tree targets", "notables/keystones by cost"],
			["tree start <element>", "move your start before opening a Dao mark"],
			["tree node <id>", "details"],
			["tree alloc [id]", "open one adjacent đạo văn (no id: pick)"],
			["tree go <id>", "open the whole path"],
		]
	],
	[
		"LLM",
		[
			["llm", "status"],
			["llm on|off", "toggle for this run"],
			["llm key <key>", "store an API key (user://, not the repo)"],
			["llm url <base_url> [model]", "endpoint, e.g. https://api.deepseek.com deepseek-chat"],
			["llm lang vi|en", "story language"],
			["llm test", "one round trip"],
			["llm last", "last request and response"],
		]
	],
	[
		"Debug",
		[
			["debug event [template id]", "force an event"],
			["debug tuvi <n>", "add tu vi"],
			["debug lt <n>", "add linh thạch"],
			["debug herb <herb id> <age>", "give a herb"],
			["debug tp <n>", "add Đạo Đồ points"],
			["debug heal", "full khí huyết, clear đan độc/tâm ma"],
			["debug item artifact|cong_phap [grade] [base] | named <id>", "generate an item"],
			["buildgen <archetype> [realm 0-4]", "generate and show an NPC build"],
			["debug templates", "list event templates"],
			["snapshot save|load|list|drop|clear [name]", "in-memory world checkpointing (fast rewind without disk I/O)"],
			["query list | query <GameQuery.method> [args...]", "read-only GameQuery inspection returning structured JSON data"],
			["fightlog [n]", "last event fight timeline (with combat_rules.json fight_engine on): last n rows, default 40"],
		]
	],
]

var gd: GameData
var llm: LlmService
var io: TerminalIO
var session: GameSession
var store: SaveStore = SaveStore.new("user://saves")
## Thành tựu across lives; terminal_main swaps in a file-backed store for real play.
var achievements: Achievements
## Thiên Thư profile store across lives; terminal_main swaps in a file-backed store for real play.
var codex_store: CodexStore
var quit_requested: bool = false
## Seed for the next 'new' (from --seed); 0 = random.
var next_seed: int = 0
## Show the numbered menu after each turn ('menu on|off').
var show_menu: bool = true
## Set by terminal_main when CLI --set overrides were applied (achievements.md Rule 2 / Q2c).
var force_cheated: bool = false
## Structured NDJSON output mode (--json): emits one JSON object per event/command response.
var json_mode: bool = false
## Persistent stdin server-pipe mode (--stay-open / --repl / --batch-stdin).
var stay_open: bool = false
## Data override descriptions applied at startup via CLI --set (surfaced in JSON ready payload).
var cli_overrides: Array[String] = []

## Commands behind the numbers of the last menu shown.
var _menu_commands: Array = []
## Set when the last command started an event; the card is shown after the HUD.
var _event_started: bool = false
## Per-command protocol state & NDJSON snapshot helper.
var _proto := _TerminalJson.new()
## In-memory checkpointing and read-only GameQuery inspection helper.
var _snapshots := _Snapshots.new()


func _init(game_data: GameData, llm_service: LlmService, terminal_io: TerminalIO) -> void:
	gd = game_data
	llm = llm_service
	io = terminal_io
	achievements = Achievements.new(gd, AchievementStore.new())
	codex_store = CodexStore.new("")


## Read-eval-print loop. Always shuts down any active session before returning.
func run() -> void:
	if json_mode:
		var ready: Dictionary = _TerminalJson.ready_payload(
			session, next_seed, stay_open, io.scripted_only, cli_overrides
		)
		_proto.run_json_loop(io, ready, execute_protocol_line, func() -> bool: return quit_requested)
	elif stay_open:
		_proto.run_stay_open_loop(io, execute, func() -> bool: return quit_requested)
	else:
		_welcome()
		while not quit_requested:
			var line: Variant = io.read_line(io.paint("> ", "1"))
			if line == null:
				io.out("(end of input)")
				break
			execute(str(line))
	if session != null:
		session.shutdown()


## Parses one raw stdin/script line for protocol mode: skips blanks/# comments and unwraps JSON requests
## like [code]{"id": 1, "cmd": "status"}[/code] or plain-text commands.
static func parse_protocol_line(raw_line: String) -> Dictionary:
	return _TerminalJson.parse_protocol_line(raw_line)


## Parses and executes one line in [member json_mode], emitting a single NDJSON [code]result[/code] line.
func execute_protocol_line(raw_line: String) -> void:
	_proto.execute_protocol_line(io, raw_line, execute_json)


## Executes one command in structured JSON mode and returns the NDJSON response dictionary without printing it.
func execute_json(line: String, has_id: bool = false, req_id: Variant = null) -> Dictionary:
	var prev_json: bool = json_mode
	var prev_io_json: bool = io.json_mode
	var prev_color: bool = io.color
	json_mode = true
	io.json_mode = true
	io.color = false
	_proto.reset()
	io.begin_command_capture()
	execute(line)
	var raw_lines: PackedStringArray = io.end_command_capture()
	json_mode = prev_json
	io.json_mode = prev_io_json
	io.color = prev_color
	return _proto.build_response(line, raw_lines, session, gd, llm, store, HELP, has_id, req_id, io)


func _fail(msg: String, ansi: String = "") -> void:
	_proto.mark_error(msg)
	io.out(io.paint(msg, ansi) if ansi != "" else msg)


## Executes one command line.
func execute(line: String) -> void:
	var text: String = line.strip_edges()
	if text.begins_with("#"):
		return
	if text == "":
		if json_mode:
			return
		if session != null and session.player != null:
			_show_turn(true)
		else:
			_welcome()
		return
	if text.is_valid_int():
		var picked: String = ""
		if session == null or session.player == null:
			picked = _menu_command(int(text))
		elif _is_life_over(session):
			_menu_commands = _turn_actions(session).map(func(a): return str(a.command))
			picked = _menu_command(int(text))
		elif not session.pending_perk_offer.is_empty():
			_menu_commands = _turn_actions(session).map(func(a): return str(a.command))
			picked = _menu_command(int(text))
		elif session.has_pending_way_glimpse():
			_menu_commands = _turn_actions(session).map(func(a): return str(a.command))
			picked = _menu_command(int(text))
		elif session.has_pending_event():
			picked = "choose " + text
		elif session.has_pending_mercy():
			_menu_commands = _turn_actions(session).map(func(a): return str(a.command))
			picked = _menu_command(int(text))
		else:
			if _menu_commands.is_empty():
				_menu_commands = _turn_actions(session).map(func(a): return str(a.command))
			picked = _menu_command(int(text))
		if picked == "":
			_fail("No menu entry %s. Enter shows the menu." % text)
			return
		if not json_mode:
			io.out(io.paint("» " + picked, "2"))
		text = picked
	var before_session: GameSession = session
	var before: Dictionary = StateSnapshot.take(session)
	_event_started = false
	_dispatch(text)
	_after(before_session, before)


func _dispatch(text: String) -> void:
	var parts: PackedStringArray = text.split(" ", false)
	var cmd: String = parts[0].to_lower()
	var args: Array = Array(parts.slice(1))
	_proto.record_dispatch(cmd, args)
	match cmd:
		"help", "?":
			_help(args)
		"quit", "exit", "q":
			quit_requested = true
			if session != null:
				session.shutdown()
		"color":
			if args.is_empty():
				io.out("Colour %s." % ("on" if io.color else "off"))
			elif str(args[0]).to_lower() in ["on", "off"]:
				io.color = (str(args[0]).to_lower() == "on") and not json_mode
				io.out("Colour %s." % ("on" if io.color else "off"))
			else:
				_fail("Usage: color [on|off]")
		"menu":
			if args.is_empty():
				if session != null and session.player != null:
					_show_turn(true)
				else:
					_welcome()
			elif str(args[0]).to_lower() in ["on", "off"]:
				show_menu = str(args[0]).to_lower() == "on"
				io.out("Menu after each turn: %s." % ("on" if show_menu else "off"))
			else:
				_fail("Usage: menu [on|off]")
		"new":
			_new(args)
		"save":
			_save(args)
		"load":
			_load(args)
		"saves":
			io.out("Saves: %s (in %s)" % [", ".join(store.list_slots()), ProjectSettings.globalize_path(store.root)])
		"snapshot", "snap":
			_snapshots.handle_snapshot(args, session, gd, force_cheated, io, _proto, _fail)
		"query":
			_snapshots.handle_query(args, text, session, io, _proto, _fail)
		"llm":
			_llm(args)
		"codex", "thienthu":
			_codex_command(args)
		"achievements", "thanhtuu":
			io.out_lines(TerminalViews.achievements(session, achievements, io))
		_:
			if session == null or session.player == null:
				_fail("No life in progress. 'new' to begin, 'load' to continue, 'help' for commands.")
				return
			_game_command(cmd, args, text)


## Commands that always pass time: blocked while a pending event or mercy decision waits, before pickers open.
const TIME_COMMANDS := [
	"go",
	"travel",
	"search",
	"craft",
	"refine",
	"luyenkhi",
	"talisman",
	"phu",
	"phuluc",
	"cul",
	"cultivate",
	"bequan",
	"closed",
	"retreat",
	"retreat_ripe",
	"bequan_ripe",
	"mission",
	"explore",
	"breakthrough",
	"bt"
]

## Free gameplay commands that mutate live character/world state (blocked when life_over).
const LIVE_FREE_COMMANDS := [
	"join",
	"promote",
	"leave",
	"residence",
	"plant",
	"apply_plan",
	"harvest",
	"use",
	"eat",
	"equip",
	"nurture",
	"unequip",
	"learn",
	"blink",
	"slot",
	"release",
	"buy",
	"sell",
	"talk",
	"choose",
	"ch",
	"mercy",
	"choose_mercy",
	"commit_perk",
	"perk",
	"way_pick",
	"way_glimpse"
]


static func _is_life_over(s: GameSession) -> bool:
	if s == null or s.player == null:
		return false
	return (
		s.life_over
		or s.playthrough_status == KarmicRules.STATUS_SUCCESSION
		or s.playthrough_status == KarmicRules.STATUS_ENDED
		or not s.player.alive
	)


static func _is_time_command(cmd: String, args: Array) -> bool:
	if cmd in TIME_COMMANDS:
		return true
	var sub: String = str(args[0]).to_lower() if args.size() > 0 else ""
	if cmd in ["teleport", "array"] and not args.is_empty():
		return true
	if cmd in ["work", "works"] and sub == "build":
		return true
	if cmd == "abode" and not args.is_empty() and sub != "sleep":
		return true
	if cmd in ["formation", "formations", "tran"] and sub == "build":
		return true
	return false


static func _is_live_gameplay_action(cmd: String, args: Array) -> bool:
	if _is_time_command(cmd, args):
		return true
	if cmd in LIVE_FREE_COMMANDS:
		return true
	var sub: String = str(args[0]).to_lower() if args.size() > 0 else ""
	if cmd == "abode" and sub == "sleep":
		return true
	if cmd == "tree" and sub in ["start", "alloc", "open", "go", "path"]:
		return true
	if cmd in ["tribulation", "tk", "thienkiep"] and sub in ["reward", "claim"]:
		return true
	return false


static func _is_int_arg(raw: String) -> bool:
	return raw.strip_edges().is_valid_int()


static func _is_float_arg(raw: String) -> bool:
	var t: String = raw.strip_edges()
	return (t.is_valid_int() or t.is_valid_float()) and is_finite(float(t))


func _parse_int_arg(args: Array, idx: int, default_v: int, min_v: int, usage: String) -> int:
	if args.size() <= idx:
		return default_v
	var raw_s: String = str(args[idx]).strip_edges()
	if not _is_int_arg(raw_s) or int(raw_s) < min_v:
		io.out(usage)
		return -999999999
	return int(raw_s)


func _game_command(cmd: String, args: Array, raw: String) -> void:
	var s: GameSession = session
	# Modal-state precedence (debug-terminal.md Rule 5 / AC-DBG-T01):
	# 1. life_over / STATUS_SUCCESSION (blocks all live gameplay actions; succession & read-only stay active)
	if _is_life_over(s):
		var is_succ_mutator: bool = cmd in ["heir", "rebirth", "end_playthrough"]
		if (
			_is_live_gameplay_action(cmd, args)
			or (is_succ_mutator and s.playthrough_status != KarmicRules.STATUS_SUCCESSION)
		):
			if s.playthrough_status == KarmicRules.STATUS_SUCCESSION:
				_fail("This life has ended; succession awaits ('succession', 'heir <id>', 'rebirth', or 'end_playthrough').", "1;33")
			else:
				_fail("This life has ended. Use 'new' to begin another.", "1;33")
			return
	# 2. pending_perk_offer (blocks time-passing & competing modal commands)
	elif not s.pending_perk_offer.is_empty():
		if _is_time_command(cmd, args) or cmd in ["choose", "ch", "mercy", "choose_mercy", "way_pick", "way_glimpse"]:
			_fail("A Destiny Perk offer is waiting: choose one first ('commit_perk <id>' or pick a number).", "33")
			return
	# 3. pending_way_glimpse (blocks time-passing & lower-priority modal commands)
	elif s.has_pending_way_glimpse():
		if _is_time_command(cmd, args) or cmd in ["choose", "ch", "mercy", "choose_mercy"]:
			_fail("A Way Glimpse (Ngộ Đạo) offer is waiting: choose or decline first ('way_pick <id|decline>' or pick a number).", "33")
			return
	# 4. pending_event (blocks time-passing commands & mercy unless interaction:mercy_choice)
	elif s.has_pending_event():
		var is_mercy_cmd: bool = (
			cmd in ["mercy", "choose_mercy"] and str(s.pending_event.get("source", "")) != "interaction:mercy_choice"
		)
		if _is_time_command(cmd, args) or is_mercy_cmd:
			_fail("An event is waiting: answer it first (type 1-%d, or event to read it)." % s.pending_event.choices.size(), "33")
			return
	# 5. pending_mercy (blocks time-passing commands before pickers open)
	elif s.has_pending_mercy() and _is_time_command(cmd, args):
		_fail("A mercy decision is waiting: resolve it first (type 'mercy', 'mercy spare', or 'mercy kill').", "33")
		return
	match cmd:
		"status", "st", "hud":
			io.out_lines(TerminalViews.hud(s, io))
		"goals", "todo":
			io.out_lines(TerminalViews.goals(s, io))
		"sheet", "char", "c":
			io.out_lines(TerminalViews.sheet(s, io))
		"explain", "why":
			io.out_lines(TerminalViews.explain(s, _arg(args, 0, "rate"), io))
		"inv", "inventory", "i":
			io.out_lines(TerminalViews.inventory(s))
		"field":
			io.out_lines(TerminalViews.field(s))
		"recipes":
			io.out_lines(TerminalViews.recipes(s))
		"continent", "map11":
			io.out_lines(TerminalViews.continent(s, args))
		"sect", "tongmon":
			_r(s.sect_status())
		"join":
			_r(s.join_sect(_arg(args, 0, "")))
		"promote":
			_r(s.promote())
		"leave":
			_r(s.leave_sect(_arg(args, 0, "") == "desert"))
		"rankings", "rank", "bang":
			io.out_lines(TerminalViews.rankings(s, _arg(args, 0, "")))
		"chronicle", "story":
			for e in s.db.events_of(s.player.id):
				io.out("năm %d: %s" % [int(e.year), e.text])
				if e.data.has("narration"):
					io.out("    " + str(e.data.narration))
		"cul", "cultivate":
			var seasons_n: int = _parse_int_arg(
				args, 0, 1, 1, "Usage: cul [seasons] (seasons must be a positive integer)."
			)
			if seasons_n != -999999999:
				_r(s.cultivate(seasons_n))
		"bequan", "closed":
			var years_n: int = _parse_int_arg(
				args, 0, 1, 1, "Usage: bequan [years] (years must be a positive integer)."
			)
			if years_n != -999999999:
				_r(s.closed_door(years_n))
		"retreat", "retreat_ripe", "bequan_ripe":
			if args.size() > 0 and str(args[0]).strip_edges().to_lower() == "preview":
				var prid: String = _arg(args, 1, "")
				var pv: Dictionary = GameQuery.retreat_until_ripe_preview(s, prid)
				if not bool(pv.get("ok", false)):
					io.out(
						(
							"Retreat preview blocked (%s): %s"
							% [str(pv.get("reason", "")), "; ".join(PackedStringArray(Array(pv.get("lines", []))))]
						)
					)
				else:
					(
						io
						. out(
							(
								"Retreat preview [%s] (%s): %d season(s) total (invocation %d), %.2f lifespan y, risk=%s."
								% [
									str(pv.get("recipe_name", prid)),
									str(pv.get("target_mode", "recipe_ripe")),
									int(pv.get("projected_seasons_total", 0)),
									int(pv.get("invocation_seasons", 0)),
									float(pv.get("lifespan_years", 0.0)),
									str(pv.get("risk_band", "none")),
								]
							)
						)
					)
					if str(pv.get("batch_note", "")) != "":
						io.out("  " + str(pv.batch_note))
					if str(pv.get("chunk_note", "")) != "":
						io.out("  " + str(pv.chunk_note))
			else:
				var rrid: String = _arg(args, 0, "")
				_r(s.retreat_until_ripe(rrid))
		"plant_plan":
			var pp: Dictionary = GameQuery.plant_plan(s, _arg(args, 0, ""))
			if str(pp.get("recipe_id", "")) == "":
				io.out("No target recipe for plant plan.")
			else:
				var step_txt: String = str(pp.get("next_growth_step_text", ""))
				(
					io
					. out(
						(
							"Plant Plan [%s]: B_remaining=%d (held=%d), P_none=%.1f%%, +1 plot -> %d, seed_cost=%d LT, can_apply=%s."
							% [
								str(pp.get("recipe_name", pp.recipe_id)),
								int(pp.get("b_remaining", 0)),
								int(pp.get("b_held", 0)),
								float(pp.get("p_none", 1.0)) * 100.0,
								int(pp.get("plus_one_plot_b", 0)),
								int(pp.get("seed_cost_lt", 0)),
								str(bool(pp.get("can_apply_now", false))),
							]
						)
					)
				)
				if step_txt != "":
					io.out("  " + step_txt)
				for w in Array(pp.get("warnings", [])):
					io.out("  ! " + str(w))
		"apply_plan":
			_r(s.apply_plant_plan(_arg(args, 0, "")))
		"mission":
			_r(s.mission())
		"explore":
			_r(s.explore())
		"search":
			_r(s.search())
		"teleport", "array":
			if args.is_empty():
				io.out("\n".join(PackedStringArray(s.array_lines())))
			else:
				_r(s.teleport(" ".join(PackedStringArray(args))))
		"arrays":
			io.out("\n".join(PackedStringArray(s.array_lines())))
		"work", "works":
			if args.size() >= 1 and str(args[0]).to_lower() == "build":
				if args.size() < 2:
					io.out("Usage: work build <id> [element]")
				else:
					_r(s.build_work(str(args[1]), str(args[2]) if args.size() > 2 else ""))
			else:
				io.out("\n".join(PackedStringArray(s.work_lines())))
		"abode":
			if args.is_empty():
				io.out("\n".join(PackedStringArray(s.abode_lines())))
				(
					io
					. out(
						"abode <x> <y> [part]: open a cave abode on a wilderness tile (it becomes your home); abode raise: raise its grade; abode claim: claim a left or ruined abode here; abode sleep <work> [<dormant work>]: choose which work sleeps."
					)
				)
			elif str(args[0]).to_lower() == "raise":
				_r(s.raise_abode())
			elif str(args[0]).to_lower() == "claim":
				_r(s.claim_abode())
			elif str(args[0]).to_lower() == "sleep":
				if args.size() < 2:
					io.out("Usage: abode sleep <work> [<dormant work>]")
				else:
					_r(s.abode_sleep(str(args[1]), str(args[2]) if args.size() > 2 else ""))
			elif args.size() >= 2:
				if (
					not _is_int_arg(str(args[0]))
					or not _is_int_arg(str(args[1]))
					or (args.size() > 2 and not _is_int_arg(str(args[2])))
				):
					io.out(
						"Usage: abode <x> <y> [part] | abode raise | abode claim | abode sleep <work> [<dormant work>]"
					)
					return
				_r(
					s.open_abode(
						int(str(args[0]).strip_edges()),
						int(str(args[1]).strip_edges()),
						int(str(args[2]).strip_edges()) if args.size() > 2 else -1
					)
				)
			else:
				io.out("Usage: abode <x> <y> [part] | abode raise | abode claim | abode sleep <work> [<dormant work>]")
		"residence":
			var r_mode: String = str(args[0]).to_lower() if args.size() >= 1 else ""
			if (
				args.size() >= 2
				and r_mode in ["rent", "buy"]
				and _is_int_arg(str(args[1]))
				and int(str(args[1]).strip_edges()) >= 1
			):
				_r(s.take_residence(int(str(args[1]).strip_edges()), r_mode == "buy"))
			else:
				io.out("Usage: residence rent|buy <grade> (grade must be a positive integer).")
		"clues":
			io.out("\n".join(PackedStringArray(s.clue_lines())))
		"go", "travel":
			var how: String = "ground"
			var words: Array = args.duplicate()
			if not words.is_empty() and str(words[-1]) in ["fly", "flight", "bay"]:
				how = "flight"
				words.pop_back()
			var dest: String = " ".join(PackedStringArray(words)) if words.size() > 0 else _pick_road()
			if dest != "":
				_r(s.travel(dest, how))
		"craft":
			var rid: String = _arg(args, 0, "") if args.size() > 0 else _pick_recipe()
			if rid != "":
				_r(s.craft(rid))
		"breakthrough", "bt":
			var no_talisman: bool = args.has("notalisman")
			var burn: bool = args.has("burn")
			var skip_tk_prompt: bool = args.has("confirm")
			var tk_prev: Dictionary = GameQuery.tribulation_preview(s)
			var tk_active: bool = bool(tk_prev.get("active", false))
			if tk_active and not skip_tk_prompt:
				io.out_lines(TerminalViews.tribulation_preview_for(s, io))
				var tk_yes: Variant = io.read_line("  Confirm Heavenly Tribulation attempt? (yes/no): ")
				if tk_yes == null or str(tk_yes).strip_edges().to_lower() != "yes":
					io.out("Cancelled.")
					return
			var bt: Dictionary = s.breakthrough(false, not no_talisman, burn)
			if bool(bt.get("needs_confirm", false)):
				io.out_lines(bt.lines)
				var yes: Variant = io.read_line("  Attempt anyway? (yes/no): ")
				if yes != null and str(yes).strip_edges().to_lower() == "yes":
					bt = s.breakthrough(true, not no_talisman, burn)
				else:
					io.out("Cancelled.")
					return
			_r(bt)
			if tk_active and not s.last_tribulation.is_empty():
				io.out_lines(TerminalViews.tribulation_result_for(s, io))
		"tribulation", "tk", "thienkiep":
			_tribulation_command(args)
		"succession", "succeed":
			_succession_command()
		"heir":
			_heir_command(args)
		"rebirth":
			_rebirth_command(args)
		"end_playthrough":
			_r(s.end_playthrough())
		"plant":
			var what: String = " ".join(args) if args.size() > 0 else _pick_seed()
			if what != "":
				_r(s.plant(what))
		"harvest":
			var a: String = _arg(args, 0, "all").strip_edges().to_lower()
			if a == "all":
				_r(s.harvest(-1))
			elif _is_int_arg(a) and int(a) >= 0:
				_r(s.harvest(int(a)))
			else:
				io.out("Usage: harvest [plot|all] (plot must be a non-negative integer).")
		"use", "eat":
			var u: String = (
				_arg(args, 0, "")
				if args.size() > 0
				else _pick_item("Use which pill or treasure?", func(it): return it.kind in ["pill", "treasure"])
			)
			if u != "":
				_r(s.use_item(u, _arg(args, 1, "")))
		"equip":
			var e: String = (
				_arg(args, 0, "")
				if args.size() > 0
				else _pick_item(
					"Equip which pháp bảo?", func(it): return it.kind == "artifact" and not s.player.equipped.has(it.id)
				)
			)
			if e != "":
				_r(s.equip(e, _arg(args, 1, "")))
		"nurture":
			_r(s.nurture(_arg(args, 0, "")))
		"unequip":
			var ue: String = (
				_arg(args, 0, "")
				if args.size() > 0
				else _pick_item("Unequip which pháp bảo?", func(it): return s.player.equipped.has(it.id))
			)
			if ue != "":
				_r(s.unequip(ue))
		"learn":
			var lc: String = (
				_arg(args, 0, "")
				if args.size() > 0
				else _pick_item(
					"Read which manual?",
					func(it): return it.kind == "cong_phap" and not s.player.techniques.has(str(it.get("tech_id", "")))
				)
			)
			if lc != "":
				_r(s.learn(lc))
		"blink":
			_r(s.blink(_arg(args, 0, "")))
		"tech", "techniques":
			io.out_lines(TerminalViews.techniques(s, io))
		"slot":
			_slot_command(s, args)
		"refine", "luyenkhi":
			var tier_v: int = -1
			if args.size() > 1:
				if not _is_int_arg(str(args[1])):
					io.out("Usage: refine [design] [tier] (tier must be an integer).")
					return
				tier_v = int(str(args[1]).strip_edges())
			var design: String = _arg(args, 0, "") if args.size() > 0 else _pick_design()
			if design != "":
				_r(s.refine(design, tier_v))
		"beasts", "linhthu", "pets":
			io.out_lines(TerminalViews.beasts(s, io))
		"fightlog":
			var fl_n: int = _parse_int_arg(args, 0, 40, 1, "Usage: fightlog [n] (n must be a positive integer).")
			if fl_n != -999999999:
				io.out_lines(TerminalViews.fight_log(s, io, fl_n))
		"release":
			_r(s.release_beast(_arg(args, 0, "")))
		"talisman", "phu", "phuluc":
			var tid: String = _arg(args, 0, "") if args.size() > 0 else _pick_talisman()
			if tid != "":
				_r(s.draw_talisman(tid))
		"formation", "formations", "tran":
			if _arg(args, 0, "").to_lower() == "build":
				var fid: String = _arg(args, 1, "") if args.size() > 1 else _pick_formation()
				if fid != "":
					_r(s.formation_build(fid))
			else:
				io.out_lines(TerminalViews.formations(s, io))
		"market":
			_market()
		"buy":
			var b: String = _arg(args, 0, "") if args.size() > 0 else _pick_market()
			if b != "":
				_r(s.buy(b))
		"sell":
			var sl: String = (
				_arg(args, 0, "")
				if args.size() > 0
				else _pick_item(
					"Sell what?",
					func(it):
						return (
							not s.player.equipped.has(it.id)
							and not (it.kind == "herb" and int(it.get("plot", -1)) >= 0)
						))
			)
			if sl != "":
				_r(s.sell(sl))
		"talk":
			var who: String = _arg(args, 0, "") if args.size() > 0 else _pick_person()
			if who == "":
				return
			var said: String = " ".join(args.slice(1)) if args.size() > 1 else ""
			if args.size() == 0:
				var said_in: Variant = io.read_line("What do you say? (Enter = a polite greeting): ")
				said = str(said_in).strip_edges() if said_in != null else ""
			if llm.use("talk") and not json_mode:
				io.out(io.paint("(thinking...)", "2"))
			_r(s.talk(who, said))
		"event":
			io.out_lines(TerminalViews.event(s, io))
		"choose", "ch":
			if args.is_empty() or not _is_int_arg(str(args[0])) or int(str(args[0]).strip_edges()) < 1:
				io.out("Usage: choose <1-N> (choice must be a positive integer).")
				return
			if llm.use("narration") and not json_mode:
				io.out("(the story unfolds...)")
			_r(s.choose(int(str(args[0]).strip_edges()) - 1))
		"mercy", "choose_mercy":
			_mercy_command(args)
		"commit_perk", "perk":
			_commit_perk_command(args)
		"way_pick", "way_glimpse":
			_way_pick_command(args)
		"look", "here", "l":
			io.out_lines(TerminalViews.here(s))
		"map", "places":
			io.out_lines(TerminalViews.map(s))
		"news":
			var n: int = _parse_int_arg(args, 0, 10, 0, "Usage: news [n] (n must be a non-negative integer).")
			if n <= 0:
				return
			for e in s.db.all("events").filter(func(x): return x.data.get("news", false)).slice(-n):
				io.out("năm %d: %s" % [int(e.year), e.text])
		"legends", "history":
			var n2: int = _parse_int_arg(args, 0, 25, 0, "Usage: legends [n] (n must be a non-negative integer).")
			if n2 <= 0:
				return
			for e in (
				s
				. db
				. all("events")
				. filter(
					func(x):
						return (
							int(x.year) < s.year - 0
							and not x.data.get("news", false)
							and not bool(x.data.get("secret", false))
						))
				. slice(-n2)
			):
				io.out("năm %d: %s" % [int(e.year), e.text])
		"db":
			_db(args)
		"person", "show":
			io.out_lines(TerminalViews.show(s, _arg(args, 0, "")))
		"tree":
			_tree(args)
		"buildgen":
			_buildgen(args)
		"debug":
			_debug(args)
		_:
			_fail("Unknown command '%s'. 'help' lists commands." % cmd)


## Structured line kind/tag -> ANSI colour code map (localization.md Rule 9 / L10N-B10).
const LINE_KIND_ANSI := {
	"rumor": "2",
	"news": "2",
	"success": "1;32",
	"breakthrough_success": "1;32",
	"discovery": "1;32",
	"failure": "31",
	"breakthrough_fail": "31",
	"qi_deviation": "31",
	"backlash": "31",
	"wounded": "31",
	"error": "31",
	"bottleneck": "1;33",
	"warning": "1;33",
}


func _r(result: Dictionary) -> void:
	_proto.record_result_error(result)
	var line_meta: Array = Array(result.get("line_meta", []))
	var lines: Array = Array(result.get("lines", []))
	var line_kinds: Array = Array(result.get("line_kinds", []))
	var entries: Array = line_meta if not line_meta.is_empty() else lines
	# The event card (shown after the HUD) replaces the session's one-line event notice.
	var triggered: bool = entries.any(
		func(entry):
			var txt: String = str((entry as Dictionary).get("text", "")) if entry is Dictionary else str(entry)
			var kind: String = (
				str((entry as Dictionary).get("kind", (entry as Dictionary).get("tag", "")))
				if entry is Dictionary
				else ""
			)
			return kind == "event_banner" or txt.begins_with("*** EVENT")
	)
	for i in entries.size():
		var entry: Variant = entries[i]
		var txt: String = str((entry as Dictionary).get("text", "")) if entry is Dictionary else str(entry)
		var kind: String = ""
		if entry is Dictionary:
			kind = str((entry as Dictionary).get("kind", (entry as Dictionary).get("tag", "")))
		elif i < line_kinds.size():
			kind = str(line_kinds[i])
		if triggered and (kind == "event_banner" or txt.begins_with("*** EVENT") or txt == ""):
			continue
		io.out(_style(entry, kind))
	_show_new_achievements(Array(result.get("newly_earned_achievements", [])))
	if session != null and session.has_pending_event() and triggered:
		_event_started = true


func _show_new_achievements(earned: Array) -> void:
	for raw_a in earned:
		if raw_a is Dictionary:
			var a: Dictionary = raw_a as Dictionary
			io.out(io.paint("  ★ Thành tựu: %s — %s" % [str(a.get("name", "")), str(a.get("desc", ""))], "1;35"))


## Colours a session result line strictly from structured line kind/tag metadata ([code]{kind, text}[/code] or [code]{tag, text}[/code], or explicit [param kind_override])
func _style(entry: Variant, kind_override: String = "") -> String:
	var text: String = ""
	var kind: String = kind_override
	if entry is Dictionary:
		var d: Dictionary = entry as Dictionary
		text = str(d.get("text", ""))
		if kind == "":
			kind = str(d.get("kind", d.get("tag", "")))
	else:
		text = str(entry)
	var ansi: String = str(LINE_KIND_ANSI.get(kind.strip_edges().to_lower(), ""))
	if ansi != "":
		return io.paint(text, ansi)
	return text


## After a command: what changed, then the HUD and the menu when anything changed.
func _after(before_session: GameSession, before: Dictionary) -> void:
	if session == null or session.player == null or quit_requested:
		return
	if json_mode:
		if session != before_session:
			_proto.last_diff = []
			return
		_show_new_achievements(session.check_achievements())
		_proto.last_diff = StateSnapshot.diff(before, StateSnapshot.take(session), gd)
		return
	if session != before_session:
		_show_turn(session.has_pending_event())
		return
	_show_new_achievements(session.check_achievements())
	var diff: Array = StateSnapshot.diff(before, StateSnapshot.take(session), gd)
	if diff.is_empty():
		if _event_started:
			io.out_lines(TerminalViews.event(session, io))
		return
	io.out_lines(TerminalViews.changes(io, diff))
	_show_turn(false)


## Builds the numbered menu entries in strict modal-state precedence: 1) life_over / STATUS_SUCCESSION -> 2) pending_event -> 3) pending_mercy -> 4) normal (+ pending_tribulation_reward).
func _turn_actions(s: GameSession) -> Array:
	if s == null or s.player == null:
		return []
	if _is_life_over(s):
		if s.playthrough_status == KarmicRules.STATUS_SUCCESSION:
			var out: Array = [
				{"label": "Inspect succession (heirs & rebirth)", "command": "succession", "group": "goal"}
			]
			var sv: Dictionary = GameQuery.succession_view(s)
			var shown_heirs: int = 0
			for raw_h in Array(sv.get("heirs", [])):
				if shown_heirs >= 3:
					break
				if not (raw_h is Dictionary):
					continue
				var hd: Dictionary = raw_h as Dictionary
				if bool(hd.get("affordable", false)):
					(
						out
						. append(
							{
								"label":
								(
									"Heir: %s (%s, %d karma)"
									% [
										str(hd.get("name", hd.get("id", "?"))),
										str(hd.get("relation", "heir")),
										int(hd.get("cost", 0))
									]
								),
								"command": "heir %s" % str(hd.get("id", "")),
								"group": "life",
							}
						)
					)
					shown_heirs += 1
			out.append(
				{
					"label": "Rebirth (+%d years)" % int(sv.get("rebirth_years", 16)),
					"command": "rebirth",
					"group": "life"
				}
			)
			out.append({"label": "End playthrough", "command": "end_playthrough", "group": "life"})
			out.append({"label": "Begin a new life", "command": "new", "group": "life"})
			return out
		return Advisor.actions(s)
	if not s.pending_perk_offer.is_empty():
		return Advisor.actions(s)
	if s.has_pending_way_glimpse():
		var w_actions: Array = []
		for raw_wid in Array(s.pending_way_glimpse.get("offer", [])):
			var wid: String = str(raw_wid)
			var wdef: Dictionary = DaoWay.way(s.gd, wid)
			w_actions.append(
				{
					"label": "Glimpse Way: %s" % str(wdef.get("name", wid)),
					"command": "way_pick %s" % wid,
					"group": "way"
				}
			)
		w_actions.append({"label": "Decline Way Glimpse (pass)", "command": "way_pick decline", "group": "way"})
		return w_actions
	if s.has_pending_event():
		return Advisor.actions(s)
	var actions: Array = Advisor.actions(s)
	if s.has_pending_mercy():
		var has_mercy: bool = not actions.is_empty() and str(actions[0].get("command", "")) == "mercy"
		if not has_mercy:
			var m_tid: String = str(s.pending_mercy.get("target_id", ""))
			var m_name: String = (
				str(s.db.get_record("people", m_tid).get("name", m_tid)) if s.db != null and m_tid != "" else "your foe"
			)
			actions.push_front(
				{"label": "Decide fate of %s (spare or kill)" % m_name, "command": "mercy", "group": "goal"}
			)
		return actions
	if not s.pending_tribulation_reward.is_empty():
		var has_rew: bool = actions.any(func(a): return str(a.get("command", "")).begins_with("tribulation reward"))
		if not has_rew:
			actions.push_front(
				{"label": "Claim Heavenly Tribulation reward", "command": "tribulation reward", "group": "goal"}
			)
	return actions


## HUD, then modal prompt or numbered menu in exact precedence: life_over / STATUS_SUCCESSION -> pending_event -> pending_mercy -> normal (with pending_tribulation_reward guidance).
func _show_turn(full: bool) -> void:
	io.out("")
	io.out_lines(TerminalViews.hud(session, io))
	var actions: Array = _turn_actions(session)
	_menu_commands = actions.map(func(a): return str(a.command))
	if _is_life_over(session):
		if session.playthrough_status == KarmicRules.STATUS_SUCCESSION:
			(
				io
				. out(
					(
						io
						. paint(
							"Succession awaits: type 'succession' to inspect heirs/rebirth, 'heir <id>', 'rebirth', or 'end_playthrough'.",
							"1;33"
						)
					)
				)
			)
		io.out_lines(TerminalViews.menu(io, actions))
		return
	if not session.pending_perk_offer.is_empty():
		io.out(io.paint(" A Destiny Perk offer waits: pick a number or type 'commit_perk <id>'.", "33"))
		io.out_lines(TerminalViews.menu(io, actions))
		return
	if session.has_pending_way_glimpse():
		io.out(io.paint(" A Way Glimpse (Ngộ Đạo) offer waits: pick a number or type 'way_pick <id|decline>'.", "33"))
		io.out_lines(TerminalViews.menu(io, actions))
		return
	if session.has_pending_event():
		if full or _event_started:
			io.out_lines(TerminalViews.event(session, io))
		else:
			io.out(
				io.paint(
					(
						" An event waits: type 1-%d to choose ('event' shows it again)."
						% session.pending_event.choices.size()
					),
					"33"
				)
			)
		if not session.pending_tribulation_reward.is_empty():
			io.out(
				io.paint(
					" Tribulation reward also waits: type 'tribulation reward' (or 'tribulation claim <n>').", "36"
				)
			)
		return
	if session.has_pending_mercy():
		var m_tid: String = str(session.pending_mercy.get("target_id", ""))
		var m_name: String = (
			str(session.db.get_record("people", m_tid).get("name", m_tid))
			if session.db != null and m_tid != ""
			else "your foe"
		)
		io.out(
			io.paint(
				" A mercy decision waits for %s: type 'mercy' (or '1'), 'mercy spare', or 'mercy kill'." % m_name, "33"
			)
		)
		if not session.pending_tribulation_reward.is_empty():
			io.out(
				io.paint(
					" Tribulation reward also waits: type 'tribulation reward' (or 'tribulation claim <n>').", "36"
				)
			)
		if show_menu or full:
			io.out_lines(TerminalViews.menu(io, actions))
		return
	if not session.pending_tribulation_reward.is_empty():
		io.out(io.paint(" Tribulation reward awaits: type 'tribulation reward' (or 'tribulation claim <n>').", "36"))
	if show_menu or full:
		io.out_lines(TerminalViews.menu(io, actions))


func _menu_command(n: int) -> String:
	if n < 1 or n > _menu_commands.size():
		return ""
	return str(_menu_commands[n - 1])


func _welcome() -> void:
	io.out("")
	io.out(io.paint("  ☯  TEN THOUSAND DAOS  — debug terminal", "1;36"))
	io.out(io.paint("  " + llm.status_line(), "2"))
	io.out("")
	var entries: Array = [
		{
			"label": "New life (choose origin, roll or set your thiên phú and linh căn)",
			"command": "new",
			"group": "goal"
		},
		{"label": "Quick start (random tán tu)", "command": "new quick", "group": "goal"},
	]
	if store.list_slots().has("autosave"):
		entries.append({"label": "Continue (load autosave)", "command": "load", "group": "goal"})
	entries.append({"label": "Help: every command", "command": "help", "group": "goal"})
	_menu_commands = entries.map(func(a): return str(a.command))
	io.out_lines(TerminalViews.menu(io, entries))


## Shows numbered rows ({label, value}) and returns the chosen value, or "" when cancelled.
func _pick(title: String, rows: Array) -> String:
	if rows.is_empty():
		io.out("Nothing to choose from: %s" % title)
		return ""
	io.out(io.paint(title, "1"))
	for i in rows.size():
		io.out("  %s %s" % [io.paint("%2d" % (i + 1), "1"), rows[i].label])
	var a: Variant = io.read_line("Pick 1-%d (Enter = cancel): " % rows.size())
	var t: String = str(a).strip_edges() if a != null else ""
	if not t.is_valid_int() or int(t) < 1 or int(t) > rows.size():
		io.out("Cancelled.")
		return ""
	return str(rows[int(t) - 1].value)


func _pick_road() -> String:
	var s: GameSession = session
	var here: Dictionary = s.db.get_record("places", s.player.location_id)
	var travel_speed: float = Travel.speed_factor(s.gd, s.sheet().total("travel_speed_pct"))
	var rows: Array = []
	for l in here.links:
		var to: Dictionary = s.db.get_record("places", l.to)
		var marks: PackedStringArray = []
		if to.market:
			marks.append("market")
		if to.sect_id != "":
			marks.append(s.db.get_record("sects", to.sect_id).name)
		if to.id == s.player.home_id:
			marks.append("home")
		var t: float = float(l.seasons) / travel_speed
		rows.append(
			{
				"label":
				(
					"%-24s %.2f season(s) · linh khí %.2f · danger %d%s"
					% [
						to.name,
						t,
						LandQi.effective_base_density(to),
						int(to.danger),
						(" · " + ", ".join(marks)) if not marks.is_empty() else ""
					]
				),
				"value": l.to
			}
		)
	return _pick("Travel from %s to (or 'travel <place id or name>' to go anywhere reachable):" % here.name, rows)


func _pick_recipe() -> String:
	var s: GameSession = session
	var sh: StatSheet = s.sheet()
	var rows: Array = []
	for r in gd.recipes():
		var plan: Dictionary = s.alchemy.find_ingredients(s.player, r)
		var state: String = io.paint("ready", "32") if plan.ok else io.paint("missing " + ", ".join(plan.missing), "2")
		rows.append(
			{
				"label": "%-18s %3.0f%%  %s" % [r.name, s.alchemy.success_chance(s.player, sh, r).total, state],
				"value": r.id
			}
		)
	return _pick("Luyện đan (one season):", rows)


func _pick_seed() -> String:
	var s: GameSession = session
	var rows: Array = []
	for h in s.field.seed_catalog(s.player.realm_index):
		rows.append(
			{
				"label":
				(
					"%-18s seed %3d LT · matures in %.0f y · %s"
					% [h.name, int(h.seed_price), float(h.mature_years), h.desc]
				),
				"value": h.id
			}
		)
	for it in s.db.items_of(s.player.id):
		if it.kind == "herb" and int(it.get("plot", -1)) < 0:
			rows.append({"label": "transplant %s" % s.items.describe(it), "value": it.id})
	return _pick("Plant what? (you have %d linh thạch)" % s.player.linh_thach, rows)


func _pick_item(title: String, filter: Callable) -> String:
	var s: GameSession = session
	var rows: Array = []
	for it in s.db.items_of(s.player.id):
		if filter.call(it):
			rows.append({"label": s.items.describe(it), "value": it.id})
	return _pick(title, rows)


func _pick_person() -> String:
	var s: GameSession = session
	var rows: Array = []
	for p in s.db.find(
		"people",
		func(x):
			return (
				x.alive
				and not x.get("is_player", false)
				and not x.get("is_beast", false)
				and str(x.location_id) == s.player.location_id
			)
	):
		rows.append({"label": TerminalViews.person_line(s, p).trim_prefix(str(p.id)).strip_edges(), "value": p.id})
	return _pick("Talk to whom?", rows)


## Read-only market picker: inspects existing shelf stock without mutating WorldDB or session.rng (ADR-0002 / ADR-0006).
func _pick_market() -> String:
	var s: GameSession = session
	var place: Dictionary = s.db.get_record("places", s.player.location_id)
	if not bool(place.get("market", false)):
		io.out("No market at %s." % place.name)
		return ""
	var sh: StatSheet = s.sheet()
	var rows: Array = []
	for it in s.market.stock(place.id):
		rows.append(
			{"label": "%5d LT  %s" % [s.market.buy_price(s.player, sh, it), s.items.describe(it)], "value": it.id}
		)
	return _pick("Buy what? (you have %d linh thạch)" % s.player.linh_thach, rows)


func _arg(args: Array, i: int, default: String) -> String:
	return str(args[i]) if args.size() > i else default


func _help(args: Array) -> void:
	var want: String = _arg(args, 0, "").strip_edges().to_lower()
	for group in HELP:
		var rows: Array = group[1].filter(func(r): return want == "" or str(r[0]).to_lower().contains(want))
		if rows.is_empty():
			continue
		io.out(io.paint(group[0], "1"))
		for r in rows:
			io.out("  %-38s %s" % [r[0], r[1]])


func _new(args: Array) -> void:
	var seed_v: int = next_seed if next_seed != 0 else int(Time.get_unix_time_from_system()) % 1000000007
	next_seed = 0
	if args.size() > 0 and args[0] == "quick":
		var nm: String = _arg(args, 1, "Vô Danh")
		var pt_mode: String = KarmicRules.MODE_ONE_LIFE
		var tk_on: bool = TribulationRules.is_enabled(gd)
		for ai in range(2, args.size()):
			var tok: String = str(args[ai]).to_lower()
			if tok == KarmicRules.MODE_ONE_LIFE or tok == KarmicRules.MODE_CONTINUE:
				pt_mode = tok
			elif tok == "no_tribulation" or tok == "no-tribulation" or tok == "tribulation=off":
				tk_on = false
			elif tok == "tribulation" or tok == "tribulation=on":
				tk_on = true
			elif tok.is_valid_int():
				seed_v = int(tok)
		_start(
			seed_v,
			{
				"mode": "roll",
				"name": nm,
				"gender": "male",
				"origin": "tan_tu",
				"playthrough_mode": pt_mode,
				"tribulation_enabled": tk_on
			}
		)
		return
	var nm2: Variant = io.read_line("Tên (name) [Vô Danh]: ")
	if nm2 == null:
		io.out("Cancelled.")
		return
	var gender_in: Variant = io.read_line("Giới tính m/f [m]: ")
	if gender_in == null:
		io.out("Cancelled.")
		return
	var gender: String = "female" if str(gender_in).strip_edges().to_lower().begins_with("f") else "male"
	io.out("Xuất thân (origin):")
	var origins: Array = gd.origins()
	for i in origins.size():
		io.out("  %d) %s — %s" % [i + 1, origins[i].name, origins[i].desc])
	var o_in: Variant = io.read_line("Choose 1-%d [1]: " % origins.size())
	if o_in == null:
		io.out("Cancelled.")
		return
	var o_str: String = str(o_in).strip_edges()
	var oi: int = clampi(int(o_str) - 1, 0, origins.size() - 1) if o_str.is_valid_int() else 0
	var seed_in: Variant = io.read_line("World seed [%d]: " % seed_v)
	if seed_in == null:
		io.out("Cancelled.")
		return
	var seed_str: String = str(seed_in).strip_edges()
	if seed_str.is_valid_int():
		seed_v = int(seed_str)
	var pt_in: Variant = io.read_line(
		"Playthrough mode: 1) One Life (Nhất Sinh)   2) Continue (Luân Hồi Kế Thừa)  [1]: "
	)
	if pt_in == null:
		io.out("Cancelled.")
		return
	var pt_mode2: String = KarmicRules.MODE_CONTINUE if str(pt_in).strip_edges() == "2" else KarmicRules.MODE_ONE_LIFE
	var tk_def: bool = TribulationRules.is_enabled(gd)
	var tk_def_n: int = 1 if tk_def else 2
	var tk_in: Variant = io.read_line("Heavenly Tribulation (Thiên Kiếp): 1) On   2) Off  [%d]: " % tk_def_n)
	if tk_in == null:
		io.out("Cancelled.")
		return
	var tk_s: String = str(tk_in).strip_edges()
	var tk_on2: bool = tk_def if tk_s == "" else (tk_s != "2")
	var mode_in: Variant = io.read_line(
		"Birth mode: 1) Thiên Định — roll, achievements on   2) Tự Định — choose, casual  [1]: "
	)
	if mode_in == null:
		io.out("Cancelled.")
		return
	var spec := {
		"name": str(nm2).strip_edges() if str(nm2).strip_edges() != "" else "Vô Danh",
		"gender": gender,
		"origin": origins[oi].id,
		"playthrough_mode": pt_mode2,
		"tribulation_enabled": tk_on2
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var c: Character
	if str(mode_in).strip_edges() == "2":
		c = _custom_character(spec, rng)
		if c == null:
			return
	else:
		while true:
			c = CharacterFactory.roll_player(gd, rng, spec.name, spec.gender, spec.origin)
			io.out_lines(_preview(c))
			var a: Variant = io.read_line("Accept? y = accept, r = reroll, q = cancel [y]: ")
			if a == null or str(a).strip_edges().to_lower() == "q":
				io.out("Cancelled.")
				return
			if str(a).strip_edges().to_lower() != "r":
				break
	spec["character"] = c.to_dict()
	var perk: String = _pick_perk(rng, c.birth_mode == "thien_dinh")
	if perk == "":
		return
	spec["perk"] = perk
	_start(seed_v, spec)


## Thiên mệnh: Thiên Định picks one of the rolled offer, Tự Định any perk.
func _pick_perk(rng: RandomNumberGenerator, rolled: bool) -> String:
	var ids: Array = (
		ProgressionEdges.roll_perk_choices(gd, rng)
		if rolled
		else ProgressionEdges.perks(gd).map(func(p): return str(p.id))
	)
	var rows: Array = []
	for id in ids:
		var p: Dictionary = ProgressionEdges.perk(gd, id)
		var fx: PackedStringArray = []
		for e in p.get("effects", []):
			fx.append(gd.format_mod(str(e.stat), float(e.value)))
		if p.has("birth"):
			fx.append("+%d purity on every root at birth" % int(p.birth.get("purity_all", 0)))
		rows.append({"label": "%-20s %s  [%s]" % [p.name, p.desc, ", ".join(fx)], "value": id})
	var title: String = "Thiên mệnh — heaven offers three; choose one:" if rolled else "Thiên mệnh — choose one:"
	return _pick(title, rows)


## slot main <n> | slot aux1 <n> | slot aux2 <n> | slot second <n> | slot clear <slot>, where n
func _slot_command(s: GameSession, args: Array) -> void:
	var name: String = _arg(args, 0, "").strip_edges().to_lower()
	var clear: bool = name == "clear"
	if clear:
		name = _arg(args, 1, "").strip_edges().to_lower()
	if name == "":
		io.out("Usage: slot main|aux1|aux2|second <row from 'tech'>, or slot clear <slot>.")
		return
	var slot: String = "aux" if name.begins_with("aux") else name
	var index: int = 0
	if slot == "aux":
		var idx_s: String = name.substr(3)
		if not _is_int_arg(idx_s) or int(idx_s) < 1:
			io.out("Usage: slot main|aux1|aux2|second <row from 'tech'>, or slot clear <slot>.")
			return
		index = int(idx_s) - 1
	var key: String = ""
	if not clear:
		var keys: Array = s.player.techniques.keys()
		var row_s: String = _arg(args, 1, "")
		if not _is_int_arg(row_s):
			io.out("Usage: slot main|aux1|aux2|second <row from 'tech'>, or slot clear <slot>.")
			return
		var row: int = int(row_s.strip_edges()) - 1
		if row < 0 or row >= keys.size():
			io.out("Usage: slot main|aux1|aux2|second <row from 'tech'>, or slot clear <slot>.")
			return
		key = str(keys[row])
	var r: Dictionary = s.set_slot(slot, index, key)
	if bool(r.get("needs_confirm", false)):
		io.out_lines(r.lines)
		var yes: Variant = io.read_line("  Confirm? (yes/no): ")
		if yes != null and str(yes).strip_edges().to_lower() == "yes":
			r = s.set_slot(slot, index, key, true)
		else:
			io.out("Cancelled.")
			return
	_r(r)


func _custom_character(spec: Dictionary, rng: RandomNumberGenerator) -> Character:
	io.out("Tự Định: set each thiên phú 1-100 (enter = 50).")
	var tp: Dictionary = {}
	for def in gd.thien_phu_defs():
		var v: Variant = io.read_line("  %s (%s): " % [def.name, def.desc])
		if v == null:
			return null
		var vs: String = str(v).strip_edges()
		tp[def.id] = int(vs) if vs.is_valid_int() else 50
	var purities: Dictionary = {}
	var picks: Array = []
	while true:
		io.out("Root purities 10-100, e.g. 'hoa=80 moc=60 tho=40' (elements: kim moc thuy hoa tho).")
		var p_in: Variant = io.read_line("  purities: ")
		if p_in == null:
			return null
		purities = {}
		var bad_purity: bool = false
		for pair in str(p_in).split(" ", false):
			var kv: PackedStringArray = pair.split("=")
			if kv.size() != 2 or not _is_float_arg(kv[1]):
				io.out("Invalid purity '%s': expected element=number (e.g. 'hoa=80')." % pair)
				bad_purity = true
				break
			purities[kv[0].strip_edges()] = float(kv[1].strip_edges())
		if bad_purity:
			continue
		(
			io
			. out(
				"Variants you qualify for: phong huyet hu_khong (one or two elements), loi (hoa+kim), am (tho+thuy), hon_don (all five), quang (hoa), bang (thuy). Any you leave out never forms."
			)
		)
		var b_in: Variant = io.read_line("  variant ids (blank = none): ")
		if b_in == null:
			return null
		picks = Array(str(b_in).split(" ", false))
		var err: String = LinhCan.self_made_error(gd, purities, picks)
		if err == "":
			break
		io.out(err)
	var c := CharacterFactory.custom_player(gd, rng, spec.name, spec.gender, spec.origin, tp, purities, picks)
	io.out_lines(_preview(c))
	return c


func _preview(c: Character) -> Array:
	return TerminalViews.birth_card(gd, c, io)


func _start(seed_v: int, spec: Dictionary) -> void:
	io.out("Generating the world (seed %d)..." % seed_v)
	var old: GameSession = session
	if old != null:
		old.shutdown()
	session = GameSession.new(gd, llm, null, codex_store, achievements)
	session.force_cheated = force_cheated
	var r: Dictionary = session.new_game(seed_v, spec)
	if force_cheated:
		session.cheated = true
	io.out_lines(r.lines)
	_show_new_achievements(Array(r.get("newly_earned_achievements", [])))
	if not json_mode:
		io.out("")
		io.out_lines(TerminalViews.sheet(session, io))
		io.out("")
		io.out_lines(TerminalViews.here(session))


func _save(args: Array) -> void:
	if session == null or session.player == null:
		_fail("Nothing to save.")
		return
	var slot: String = _arg(args, 0, "autosave")
	var err: int = store.write(slot, session.to_dict(false))
	if err == OK:
		# ADR-0011 §6.3 / AC-SL-17: invalidate any pre-existing UI sidecar so Terminal overwrites
		# never leave stale UI metadata behind for GameMenu.
		var meta_store := SaveStore.new(store.root.path_join("meta"))
		meta_store.delete(SaveStore.normalize_slot(slot))
		io.out("Saved to %s" % store.describe_path(slot))
	else:
		_fail("Save failed (error %d)." % err)


func _load(args: Array) -> void:
	var slot: String = _arg(args, 0, "autosave")
	var d: Variant = store.read(slot)
	if typeof(d) != TYPE_DICTIONARY:
		_fail("No save '%s'." % slot)
		return
	var s := GameSession.new(gd, llm, null, codex_store, achievements)
	s.force_cheated = force_cheated
	var r: Dictionary = s.load_dict(d, true)
	io.out_lines(r.lines)
	if r.ok:
		if force_cheated:
			s.cheated = true
		var old: GameSession = session
		session = s
		if old != null:
			old.shutdown()
		_show_new_achievements(Array(r.get("newly_earned_achievements", [])))
	else:
		_proto.mark_error(str(r.lines[0]) if not Array(r.get("lines", [])).is_empty() else "Load failed.")
		s.shutdown()


## Read-only market listing: reads current shelf stock without mutating WorldDB or session.rng (ADR-0002 / ADR-0006).
func _market() -> void:
	var s: GameSession = session
	var place: Dictionary = s.db.get_record("places", s.player.location_id)
	if not bool(place.get("market", false)):
		io.out("No market at %s. 'map' marks markets with M." % place.name)
		return
	var sh: StatSheet = s.sheet()
	var shelf: Array = s.market.stock(place.id)
	io.out("Market of %s (Mị lực adjusts prices). buy <id>, sell <id>:" % place.name)
	if shelf.is_empty():
		io.out("  (no goods on the shelves right now)")
	for it in shelf:
		io.out("  %-6s %5d LT  %s" % [it.id, s.market.buy_price(s.player, sh, it), s.items.describe(it)])
	io.out("Seeds are bought with 'plant <herb id>' at home. You have %d linh thạch." % s.player.linh_thach)


func _db(args: Array) -> void:
	var s: GameSession = session
	var sub: String = _arg(args, 0, "stats")
	var filter: String = " ".join(args.slice(1))
	match sub:
		"stats":
			for t in WorldDB.TABLES.keys():
				io.out("  %-8s %d" % [t, s.db.count(t)])
			var alive: int = s.db.find("people", func(p): return p.alive).size()
			io.out("  living people %d, dead %d" % [alive, s.db.count("people") - alive])
		"people":
			var rows: Array = (
				s.db.all("people") if filter == "" else s.db.find("people", func(p): return _match(p, filter))
			)
			for p in rows.slice(0, 60):
				io.out(TerminalViews.person_line(s, p))
			io.out(
				(
					"(%d shown of %d; filter by name, id, place id, sect id, or 'alive'/'dead')"
					% [mini(rows.size(), 60), rows.size()]
				)
			)
		"sects":
			for x in s.db.all("sects"):
				io.out(
					"  %-5s %-22s %-10s %-9s members %d" % [x.id, x.name, x.alignment_name, x.status, x.members.size()]
				)
		"places":
			io.out_lines(TerminalViews.map(s))
		"items":
			var rows2: Array = (
				s.db.all("items") if filter == "" else s.db.find("items", func(i): return _match(i, filter))
			)
			for it in rows2.slice(0, 60):
				io.out("  %-6s %-12s %s" % [it.id, it.get("owner_id", ""), s.items.describe(it)])
			io.out(
				(
					"(%d shown of %d; filter by name, kind, owner id, 'lost', 'legendary')"
					% [mini(rows2.size(), 60), rows2.size()]
				)
			)
		"events":
			var rows3: Array = (
				s.db.all("events")
				if filter == ""
				else s.db.find(
					"events",
					func(e):
						var etype: String = str(e.get("type", e.get("kind", "")))
						var etext: String = str(e.get("text", ""))
						var refs: Array = (
							Array(e.get("people", [])) + Array(e.get("places", [])) + Array(e.get("items", []))
						)
						return WorldDB.fold(etext).contains(WorldDB.fold(filter)) or etype == filter or refs.has(filter))
			)
			for e in rows3.slice(-60):
				var etype: String = str(e.get("type", e.get("kind", "")))
				io.out(
					(
						"  %-6s năm %3d %-18s %s"
						% [str(e.get("id", "")), int(e.get("year", 0)), etype, str(e.get("text", ""))]
					)
				)
			io.out("(%d matching)" % rows3.size())
		"show":
			io.out_lines(TerminalViews.show(s, _arg(args, 1, "")))
		_:
			io.out("db stats|people|sects|places|items|events [filter] | db show <id>")


func _match(rec: Dictionary, filter: String) -> bool:
	var f: String = WorldDB.fold(filter)
	if f == "alive":
		return bool(rec.get("alive", false))
	if f == "dead":
		return not bool(rec.get("alive", true))
	if f == "lost":
		return bool(rec.get("lost", false))
	if f == "legendary":
		return bool(rec.get("legendary", false))
	for k in ["id", "name", "location_id", "sect_id", "owner_id", "kind", "archetype"]:
		if WorldDB.fold(str(rec.get(k, ""))).contains(f):
			return true
	return false


func _tree(args: Array) -> void:
	var s: GameSession = session
	match _arg(args, 0, "").to_lower():
		"start":
			_r(s.tree_choose_start(_arg(args, 1, "")))
		"":
			io.out_lines(TerminalViews.tree_summary(s, io))
		"map":
			io.out_lines(TerminalViews.tree_map(s, io, _arg(args, 1, "") == "all"))
		"targets":
			io.out_lines(TerminalViews.tree_targets(s))
		"node":
			if args.size() < 2 or not _is_int_arg(str(args[1])):
				io.out("Usage: tree node <id> (id must be an integer).")
				return
			io.out_lines(TerminalViews.tree_node(s, int(str(args[1]).strip_edges())))
		"alloc", "open":
			var nid: String = ""
			if args.size() > 1:
				if not _is_int_arg(str(args[1])):
					io.out("Usage: tree alloc [id] (id must be an integer).")
					return
				nid = str(args[1]).strip_edges()
			else:
				nid = _pick_huyet()
			if nid != "":
				_r(s.tree_allocate(int(nid), false))
		"go", "path":
			if args.size() < 2 or not _is_int_arg(str(args[1])):
				io.out("Usage: tree go <id> (id must be an integer).")
				return
			_r(s.tree_allocate(int(str(args[1]).strip_edges()), true))
		_:
			(
				io
				. out(
					"tree | tree map [all] | tree targets | tree node <id> | tree alloc <id> | tree go <id> | tree start <element>"
				)
			)


func _pick_design() -> String:
	var s: GameSession = session
	var tier: int = s.player.realm_index
	var rows: Array = []
	var chance: float = s.refinery.success_chance(s.player, s.sheet(), tier).total
	for b in gd.artifacts_file().bases:
		var ck: Dictionary = s.refinery.check(s.player, b.id, tier)
		var state: String = io.paint("ready", "32") if ck.ok else io.paint(str(ck.reason), "2")
		rows.append(
			{
				"label":
				(
					"%-10s ATK %3d DEF %3d · fuel %5d LT · %s"
					% [b.name, int(b.attack), int(b.defense), s.refinery.fuel_cost(b.id, tier), state]
				),
				"value": b.id
			}
		)
	return _pick("Refine which %s? (%.0f%% success, 'explain refine')" % [gd.artifact_tier(tier).name, chance], rows)


func _pick_talisman() -> String:
	var s: GameSession = session
	var sh: StatSheet = s.sheet()
	var rows: Array = []
	for t in s.talismans.config().talismans:
		var tid: String = str(t.get("id", ""))
		var ck: Dictionary = s.talismans.check(s.player, tid)
		var state: String = io.paint("ready", "32") if ck.ok else io.paint(str(ck.reason), "2")
		rows.append(
			{
				"label":
				(
					"%-14s %3.0f%% · ink %d LT · %d per batch · %s · %s"
					% [
						str(t.get("name", tid)),
						s.talismans.success_chance(s.player, sh, tid).total,
						s.talismans.ink(tid),
						int(t.get("yield_base", t.get("yield", 1))),
						str(t.get("desc", "")),
						state
					]
				),
				"value": tid
			}
		)
	return _pick("Draw which talisman? (one season)", rows)


func _pick_formation() -> String:
	var s: GameSession = session
	var rows: Array = []
	for f in s.formations.config().formations:
		var lv: int = s.formations.level(s.player, f.id)
		var ck: Dictionary = s.formations.can_build(s.player, f.id)
		var cost: Dictionary = s.formations.build_cost(f.id, lv + 1)
		var state: String = io.paint("ready", "32") if ck.ok else io.paint(str(ck.reason), "2")
		rows.append(
			{
				"label":
				(
					"%-15s level %d → %d · %d LT + %d material(s) · %s"
					% [f.name, lv, lv + 1, int(cost.lt), int(cost.materials), state]
				),
				"value": f.id
			}
		)
	return _pick("Raise which formation?", rows)


func _pick_huyet() -> String:
	var s: GameSession = session
	var rows: Array = []
	for nid in s.tree.frontier(s.player, gd):
		var nd: Dictionary = s.tree.node(nid)
		var ok: Dictionary = s.tree.can_allocate(s.player, nid, gd)
		var why: String = "" if ok.ok or s.player.tree_points <= 0 else io.paint("  (" + str(ok.reason) + ")", "2")
		rows.append(
			{
				"label":
				(
					"#%-4d %-24s %-14s %s%s"
					% [nid, nd.name, nd.kind, s.tree.describe_mods(nid, s.player.linh_can, gd), why]
				),
				"value": str(nid)
			}
		)
	return _pick("Open which đạo văn? (%d point(s))" % s.player.tree_points, rows)


func _llm(args: Array) -> void:
	match _arg(args, 0, ""):
		"":
			io.out(llm.status_line())
		"on", "off":
			llm.enabled = args[0] == "on"
			io.out(llm.status_line() + "  (this run only)")
		"key":
			llm.set_key(_arg(args, 1, ""))
			io.out(
				"Key stored in %s. %s" % [ProjectSettings.globalize_path("user://llm_config.json"), llm.status_line()]
			)
		"url":
			llm.set_endpoint(_arg(args, 1, llm.client.base_url), _arg(args, 2, ""))
			io.out(llm.status_line())
		"lang":
			llm.language = _arg(args, 1, "vi")
			io.out(llm.status_line() + '  (this run only; set "language" in services_llm.json to change the default)')
		"test":
			io.out("Calling %s ..." % llm.client.base_url)
			var r: Dictionary = llm.json_call(
				'Reply with a json object {"ok": true, "greeting": string} greeting a cultivator in %s.' % llm.language,
				{"ping": 1}
			)
			io.out("ok=%s in %d ms: %s %s" % [str(r.ok), int(r.ms), JSON.stringify(r.data) if r.ok else "", r.error])
		"last":
			io.out(
				(
					"--- request ---\n%s\n--- response ---\n%s\n--- error ---\n%s"
					% [llm.last_request.substr(0, 4000), llm.last_response.substr(0, 4000), llm.last_error]
				)
			)
		_:
			io.out("llm | llm on|off | llm key <key> | llm url <base> [model] | llm lang vi|en | llm test | llm last")


func _debug(args: Array) -> void:
	var s: GameSession = session
	var c: Character = s.player
	var sub: String = _arg(args, 0, "").to_lower()
	match sub:
		"event":
			s.cheated = true
			_r({"lines": s.start_event(_arg(args, 1, ""))})
		"templates":
			for t in gd.event_templates().templates:
				io.out("  %-22s %s (places: %s)" % [t.id, t.title, ", ".join(t.get("place_types", []))])
			return
		"tuvi":
			var amt_tv: float = 100.0
			if args.size() > 1:
				if not _is_float_arg(str(args[1])):
					io.out("Usage: debug tuvi [n] (n must be a number).")
					return
				amt_tv = float(str(args[1]).strip_edges())
			s.cheated = true
			var res: Dictionary = CultivationRules.add_tu_vi(c, gd, amt_tv)
			io.out(
				"tu vi added; +%d stages; now %s %.0f" % [res.stages, gd.realm_label(c.realm_index, c.stage), c.tu_vi]
			)
		"lt":
			var amt_lt: int = 100
			if args.size() > 1:
				if not _is_int_arg(str(args[1])):
					io.out("Usage: debug lt [n] (n must be an integer).")
					return
				amt_lt = int(str(args[1]).strip_edges())
			s.cheated = true
			c.linh_thach += amt_lt
			io.out("Linh thạch %d." % c.linh_thach)
		"herb":
			var age_h: float = 1.0
			if args.size() > 2:
				if not _is_float_arg(str(args[2])):
					io.out("Usage: debug herb <id> [age] (age must be a number).")
					return
				age_h = float(str(args[2]).strip_edges())
			s.cheated = true
			var h: Dictionary = s.items.herb(_arg(args, 1, "ngung_khi_thao"), age_h)
			h["owner_id"] = c.id
			io.out("Gave %s [%s]." % [s.items.describe(h), s.db.add("items", h)])
		"material":
			var qty_m: int = 1
			if args.size() > 2:
				if not _is_int_arg(str(args[2])) or int(str(args[2]).strip_edges()) < 1:
					io.out("Usage: debug material <id> [n] (n must be a positive integer).")
					return
				qty_m = int(str(args[2]).strip_edges())
			s.cheated = true
			var m: Dictionary = s.items.material(_arg(args, 1, "huyen_hoang_thach"), qty_m)
			m["owner_id"] = c.id
			io.out("Gave %s [%s]." % [s.items.describe(m), s.db.add("items", m)])
		"tp":
			var amt_tp: int = 5
			if args.size() > 1:
				if not _is_int_arg(str(args[1])):
					io.out("Usage: debug tp [n] (n must be an integer).")
					return
				amt_tp = int(str(args[1]).strip_edges())
			s.cheated = true
			c.tree_points += amt_tp
			io.out("Đạo Đồ points: %d." % c.tree_points)
		"heal":
			s.cheated = true
			c.vitality = 1.0
			c.dan_doc = 0.0
			c.tam_ma = 0.0
			io.out("Healed.")
		"item":
			var kind: String = _arg(args, 1, "artifact").to_lower()
			var it: Dictionary = {}
			if kind == "named":
				it = s.items.named_artifact(_arg(args, 2, ""), c.realm_index, s.db, s.year)
				if it.is_empty():
					io.out("No such named item, or a unique one already exists.")
					return
				s.cheated = true
			elif kind in ["artifact", "cong_phap"]:
				var grade: int = 2
				if args.size() > 2:
					if not _is_int_arg(str(args[2])):
						io.out("Usage: debug item artifact|cong_phap [grade] [base] (grade must be an integer).")
						return
					grade = int(str(args[2]).strip_edges())
				s.cheated = true
				it = (
					s.items.cong_phap(s.rng, grade)
					if kind == "cong_phap"
					else s.items.artifact(s.rng, c.realm_index, grade, "", _arg(args, 3, ""))
				)
			else:
				io.out("Usage: debug item artifact|cong_phap [grade] [base] | named <id>")
				return
			it["owner_id"] = c.id
			io.out("Gave %s [%s]." % [s.items.describe(it), s.db.add("items", it)])
		_:
			(
				io
				. out(
					"debug event [id] | templates | tuvi <n> | lt <n> | herb <id> <age> | material <id> [n] | tp <n> | heal | item artifact|cong_phap [grade] [base] | named <id>"
				)
			)
			return
	s.sync_player()


func _buildgen(args: Array) -> void:
	var s: GameSession = session
	var arch: String = _arg(args, 0, "kiem_tu")
	if gd.archetype(arch).is_empty():
		io.out("Archetypes: %s" % ", ".join(gd.world_gen().archetypes.map(func(a): return a.id)))
		return
	var max_realm: int = maxi(0, gd.realms().size() - 1)
	var realm: int = 1
	if args.size() > 1:
		if not _is_int_arg(str(args[1])):
			io.out("Usage: buildgen <archetype> [realm 0-%d] (realm must be an integer)." % max_realm)
			return
		var parsed_r: int = int(str(args[1]).strip_edges())
		if parsed_r < 0 or parsed_r > max_realm:
			io.out("Usage: buildgen <archetype> [realm 0-%d] (realm out of range)." % max_realm)
			return
		realm = parsed_r
	s.cheated = true
	var pid: String = s.builds.create_person(
		s.rng, {"realm_index": realm, "archetype": arch, "location_id": s.player.location_id, "created_by": "debug"}
	)
	var c := Character.from_dict(s.db.get_record("people", pid))
	io.out_lines(TerminalViews.show(s, pid))
	var sh := StatSheet.build(c, gd, s.db, s.tree)
	io.out(
		(
			"Đạo Đồ (%d đạo văn): %s"
			% [
				c.tree_nodes.size(),
				", ".join(
					(
						c
						. tree_nodes
						. filter(func(n): return s.tree.node(n).kind in ["notable", "keystone"])
						. map(func(n): return s.tree.node(n).name)
					)
				)
			]
		)
	)
	io.out_lines(CombatPower.compute(c, gd, s.db, sh).lines)
	io.out("(registered as %s at your location; 'talk %s' works)" % [pid, pid])


func _mercy_command(args: Array) -> void:
	var s: GameSession = session
	var is_interaction_mercy: bool = (
		s.has_pending_event() and str(s.pending_event.get("source", "")) == "interaction:mercy_choice"
	)
	if not s.has_pending_mercy() and not is_interaction_mercy:
		io.out("No mercy decision is waiting.")
		return
	var m_tid: String = str(s.pending_mercy.get("target_id", s.pending_event.get("npc_id", "")))
	var m_name: String = (
		str(s.db.get_record("people", m_tid).get("name", m_tid)) if s.db != null and m_tid != "" else "your foe"
	)
	var m_title: String = str(s.pending_mercy.get("title", s.pending_event.get("title", "Mercy decision")))
	var choice: String = _arg(args, 0, "").strip_edges().to_lower()
	if choice == "":
		choice = _pick(
			"Mercy decision — %s (%s):" % [m_name, m_title],
			[
				{"label": "Spare %s (show mercy)" % m_name, "value": "spare"},
				{"label": "Kill %s (end their life)" % m_name, "value": "kill"},
			]
		)
		if choice == "":
			return
	var kill: bool = false
	if choice in ["spare", "mercy", "1", "false"]:
		kill = false
	elif choice in ["kill", "execute", "2", "true"]:
		kill = true
	else:
		io.out("Usage: mercy [spare|kill]")
		return
	_r(s.choose_mercy(kill))


func _commit_perk_command(args: Array) -> void:
	var s: GameSession = session
	if s.pending_perk_offer.is_empty():
		io.out("No Destiny Perk offer is waiting.")
		return
	var pid: String = _arg(args, 0, "").strip_edges()
	if pid == "":
		var rows: Array = []
		for raw_pid in s.pending_perk_offer:
			var id_s: String = str(raw_pid)
			var pdef: Dictionary = ProgressionEdges.perk(gd, id_s)
			rows.append({"label": "%s (%s)" % [str(pdef.get("name", id_s)), id_s], "value": id_s})
		pid = _pick("Choose Destiny Perk (Thiên mệnh):", rows)
		if pid == "":
			return
	_r(s.commit_perk(pid))


func _way_pick_command(args: Array) -> void:
	var s: GameSession = session
	if not s.has_pending_way_glimpse():
		io.out("No Way Glimpse offer is waiting.")
		return
	var wid: String = _arg(args, 0, "").strip_edges()
	if wid == "":
		var rows: Array = []
		for raw_wid in Array(s.pending_way_glimpse.get("offer", [])):
			var id_s: String = str(raw_wid)
			var wdef: Dictionary = DaoWay.way(gd, id_s)
			rows.append({"label": "%s (%s)" % [str(wdef.get("name", id_s)), id_s], "value": id_s})
		rows.append({"label": "Decline Way Glimpse (pass)", "value": "__decline__"})
		wid = _pick("Choose Way Glimpse (Ngộ Đạo):", rows)
		if wid == "":
			return
	if wid == "__decline__" or wid.to_lower() in ["decline", "skip", "pass", "none"]:
		wid = ""
	_r(s.way_pick_glimpse(wid))


func _tribulation_command(args: Array) -> void:
	var s: GameSession = session
	var sub: String = _arg(args, 0, "").to_lower()
	match sub:
		"preview":
			io.out_lines(TerminalViews.tribulation_preview_for(s, io))
		"result":
			io.out_lines(TerminalViews.tribulation_result_for(s, io))
		"reward", "claim":
			var pend: Dictionary = s.pending_tribulation_reward
			if pend.is_empty():
				io.out("No tribulation reward is waiting.")
				return
			var choices: Array = Array(pend.get("choices", []))
			var pick_str: String = _arg(args, 1, "")
			if pick_str == "":
				var rows: Array = []
				for i in choices.size():
					var ch: Dictionary = Dictionary(choices[i])
					rows.append(
						{
							"label":
							(
								"%s [%s · qty %d · rarity %d]"
								% [
									str(ch.get("label", ch.get("template", "?"))),
									str(ch.get("kind", "item")),
									int(ch.get("qty", 1)),
									int(ch.get("rarity", 1))
								]
							),
							"value": str(i + 1)
						}
					)
				pick_str = _pick("Choose one tribulation reward:", rows)
				if pick_str == "":
					return
			if (
				not _is_int_arg(pick_str)
				or int(pick_str.strip_edges()) < 1
				or int(pick_str.strip_edges()) > choices.size()
			):
				io.out("Usage: tribulation reward <1-%d>" % choices.size())
				return
			_r(s.choose_tribulation_reward(int(pick_str.strip_edges()) - 1))
		"":
			if (
				not s.pending_tribulation_reward.is_empty()
				or (
					not s.last_tribulation.is_empty()
					and not bool(GameQuery.tribulation_preview(s).get("active", false))
				)
			):
				io.out_lines(TerminalViews.tribulation_result_for(s, io))
			else:
				io.out_lines(TerminalViews.tribulation_preview_for(s, io))
		_:
			io.out("Usage: tribulation [preview|result|reward <n>]")


func _codex_command(args: Array) -> void:
	var view: Dictionary
	if session != null:
		view = GameQuery.codex_view(session)
	else:
		var tmp := Codex.new(gd, codex_store)
		var books_out: Array = []
		var by_book: Dictionary = {}
		for bm in tmp.books_meta():
			var bid: String = str(bm.get("id", ""))
			var counts: Dictionary = codex_store.count_book(bid)
			var bdict := {
				"id": bid,
				"name": str(bm.get("name", bid)),
				"effect": str(bm.get("effect", "")),
				"seen": int(counts.get("seen", 0)),
				"known": int(counts.get("known", 0)),
				"total": int(counts.get("total", 0)),
				"entries": tmp.visible_entries(bid),
			}
			books_out.append(bdict)
			by_book[bid] = bdict
		view = {
			"books": books_out,
			"by_book": by_book,
			"total_entries": codex_store.total_entries(),
			"lives_count": codex_store.lives.size(),
			"notice": codex_store.load_notice
		}
	var notice: String = str(view.get("notice", "")).strip_edges()
	if notice != "":
		io.out(io.paint("Notice: " + notice, "33"))
	var book_arg: String = _arg(args, 0, "").to_lower()
	if book_arg == "":
		io.out(
			TerminalViews.rule(
				io,
				(
					"CODEX (THIÊN THƯ) · %d entries · %d lives"
					% [int(view.get("total_entries", 0)), int(view.get("lives_count", 0))]
				),
				"━"
			)
		)
		for b in Array(view.get("books", [])):
			if not (b is Dictionary):
				continue
			var bid: String = str(b.get("id", ""))
			var counts_txt: String = (
				("%d lives" % int(b.get("total", 0)))
				if bid == "lives"
				else (
					"known %d / seen %d / total %d"
					% [int(b.get("known", 0)), int(b.get("seen", 0)), int(b.get("total", 0))]
				)
			)
			io.out("  %-12s %-34s %s" % [bid, str(b.get("name", bid)), counts_txt])
			if str(b.get("effect", "")) != "":
				io.out(io.paint("               " + str(b.get("effect", "")), "2"))
		io.out(io.paint("Type 'codex <book>' to inspect a book.", "2"))
		return
	var by_b: Dictionary = Dictionary(view.get("by_book", {}))
	if not by_b.has(book_arg):
		io.out("Unknown Codex book '%s'. Try: %s" % [book_arg, ", ".join(by_b.keys())])
		return
	var bd: Dictionary = Dictionary(by_b[book_arg])
	io.out(TerminalViews.rule(io, "%s (%s)" % [str(bd.get("name", book_arg)), book_arg], "━"))
	if str(bd.get("effect", "")) != "":
		io.out("  Effect: %s" % str(bd.get("effect", "")))
	var entries: Array = Array(bd.get("entries", []))
	if entries.is_empty():
		io.out(io.paint("  (no entries recorded yet)", "2"))
		return
	if book_arg == "lives":
		for i in entries.size():
			var l: Dictionary = Dictionary(entries[i])
			io.out(
				(
					"  #%d %s [%s] · %s · age %d · year %d · cause: %s"
					% [
						i + 1,
						str(l.get("name", "?")),
						str(l.get("mode", "one_life")),
						str(l.get("realm_label", "")),
						int(roundf(float(l.get("age", 0.0)))),
						int(l.get("year", 0)),
						str(l.get("cause", ""))
					]
				)
			)
			if str(l.get("epitaph", "")) != "":
				io.out('      "%s"' % str(l.get("epitaph", "")))
		return
	for raw in entries:
		var e: Dictionary = Dictionary(raw)
		var lv: String = str(e.get("level", CodexStore.LEVEL_SEEN))
		var tag: String = io.paint("[KNOWN]", "1;32") if lv == CodexStore.LEVEL_KNOWN else io.paint("[SEEN] ", "2")
		io.out("  %s %s — %s" % [tag, str(e.get("title", e.get("id", "?"))), str(e.get("desc", ""))])
		if book_arg == Codex.BOOK_SECRETS and lv == CodexStore.LEVEL_KNOWN:
			var regs: PackedStringArray = []
			for r in Array(e.get("candidate_regions", [])):
				if r is Dictionary:
					regs.append(str(r.get("region_name", "Region %d" % int(r.get("region_id", 0)))))
			if not regs.is_empty():
				io.out("          Candidate regions (rumours): %s" % ", ".join(regs))


func _succession_command() -> void:
	var sv: Dictionary = GameQuery.succession_view(session)
	if sv.is_empty():
		io.out("No succession data available.")
		return
	var st: String = str(sv.get("status", ""))
	var k_tot: int = int(sv.get("karma", 0))
	var k_earn: int = int(sv.get("karma_earned", 0))
	var k_carry: int = maxi(0, k_tot - k_earn)
	io.out(TerminalViews.rule(io, "SUCCESSION (LUÂN HỒI KẾ THỪA) · status: %s" % st, "━"))
	if str(sv.get("epitaph", "")) != "":
		io.out("  Epitaph: %s" % str(sv.get("epitaph", "")))
	io.out(
		(
			"  Karma: %d (earned %d + carried %d) · birth mode: %s"
			% [k_tot, k_earn, k_carry, str(sv.get("birth_mode", "thien_dinh"))]
		)
	)
	var heirs: Array = Array(sv.get("heirs", []))
	io.out(io.paint("  HEIRS (%d):" % heirs.size(), "1"))
	if heirs.is_empty():
		io.out("    (none eligible)")
	for h in heirs:
		var hd: Dictionary = Dictionary(h)
		var aff: String = (
			io.paint("OK", "32")
			if bool(hd.get("affordable", false))
			else io.paint("NEED %d KARMA" % int(hd.get("cost", 0)), "31")
		)
		io.out(
			(
				"    %-6s %-18s (%s) · %s · age %d · cost %d [%s]"
				% [
					str(hd.get("id", "")),
					str(hd.get("name", "")),
					str(hd.get("relation", "heir")),
					str(hd.get("realm_label", "")),
					int(roundf(float(hd.get("age", 16.0)))),
					int(hd.get("cost", 0)),
					aff
				]
			)
		)
	var lin: Dictionary = Dictionary(sv.get("lineage", {}))
	var rb_hdr: String = "  REBIRTH (+%d years / %d seasons):" % [
		int(sv.get("rebirth_years", 16)), int(sv.get("rebirth_seasons", 64))
	]
	io.out(io.paint(rb_hdr, "1"))
	io.out("    Free origins: tan_tu, tong_mon, gia_toc (0 karma)")
	var lin_msg: String = "    Lineage (%d karma): sect=%s (%s) · clan=%s" % [
		int(lin.get("cost", 3)),
		str(lin.get("sect_name", "none")),
		"active" if bool(lin.get("sect_alive", false)) else "fallen/none",
		"available" if bool(lin.get("clan_available", false)) else "unavailable",
	]
	io.out(lin_msg)
	io.out(io.paint("  Commands: heir <id> [perk_extra] | rebirth [origin] [sect|clan] [perk_extra] | end_playthrough", "2"))


func _heir_command(args: Array) -> void:
	var hid: String = _arg(args, 0, "")
	if hid == "":
		io.out("Usage: heir <heir_id> [perk_extra] [perk_id]")
		return
	var opts: Dictionary = {}
	if args.size() > 1:
		if not _is_int_arg(str(args[1])):
			io.out("Usage: heir <heir_id> [perk_extra] [perk_id] (perk_extra must be an integer).")
			return
		opts["perk_extra"] = int(str(args[1]).strip_edges())
	if args.size() > 2:
		opts["perk"] = str(args[2])
	_r(session.succeed_heir(hid, opts))


func _rebirth_command(args: Array) -> void:
	var opts: Dictionary = {
		"origin": "tan_tu", "birth_mode": "thien_dinh", "mode": "roll", "lineage_kind": "", "perk_extra": 0
	}
	for a in args:
		var tok: String = str(a)
		var low: String = tok.to_lower()
		if low in ["tan_tu", "tong_mon", "gia_toc"]:
			opts["origin"] = low
		elif low in ["sect", "clan"]:
			opts["lineage_kind"] = low
		elif low == "tu_dinh" or low == "custom":
			opts["birth_mode"] = "tu_dinh"
			opts["mode"] = "custom"
		elif low == "thien_dinh" or low == "roll":
			opts["birth_mode"] = "thien_dinh"
			opts["mode"] = "roll"
		elif low.begins_with("name="):
			opts["name"] = tok.substr(5)
		elif low.begins_with("gender="):
			opts["gender"] = low.substr(7)
		elif _is_int_arg(low):
			opts["perk_extra"] = int(low.strip_edges())
		else:
			io.out("Unknown rebirth option '%s'. Usage: rebirth [origin] [sect|clan] [thien_dinh|tu_dinh] [name=...] [gender=...] [perk_extra]" % tok)
			return
	_r(session.succeed_rebirth(opts))
