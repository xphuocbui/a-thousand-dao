class_name TerminalJson
extends RefCounted
## Structured NDJSON protocol helpers and read-only state snapshots for [TerminalApp].
## All snapshot builders are strictly read-only and never mutate [WorldDB] or [member GameSession.rng].

const PROTOCOL_VERSION: int = 1

const ERROR_LINE_PREFIXES: Array[String] = [
	"Usage:",
	"Unknown ",
	"No save ",
	"Nothing to ",
	"Cancelled.",
	"No record ",
	"No menu entry ",
	"No life in progress",
	"No market at ",
	"No such ",
	"No place ",
	"No region ",
	"No target ",
	"No mercy ",
	"No Destiny Perk ",
	"No Way Glimpse ",
	"No tribulation ",
	"No succession ",
	"Save failed",
	"Load failed",
	"Retreat preview blocked",
	"Invalid ",
]

## Per-command protocol tracking for --json output.
var last_cmd_ok: bool = true
var last_cmd_error: String = ""
var last_resolved_cmd: String = ""
var last_resolved_args: Array = []
var last_diff: Array = []
var _has_custom_data: bool = false
var _custom_data: Variant = null


## Resets per-command tracking before running a single command in JSON mode.
func reset() -> void:
	last_cmd_ok = true
	last_cmd_error = ""
	last_resolved_cmd = ""
	last_resolved_args = []
	last_diff = []
	_has_custom_data = false
	_custom_data = null


## Sets an explicit structured [code]data[/code] payload for the active command (used by [code]snapshot[/code] and [code]query[/code]).
func set_data(val: Variant) -> void:
	_has_custom_data = true
	_custom_data = val


## Records the parsed command verb and arguments for the active command.
func record_dispatch(cmd: String, args: Array) -> void:
	last_resolved_cmd = cmd
	last_resolved_args = args


## Marks the active command as failed and records the first ANSI-stripped error line.
func mark_error(msg: String) -> void:
	last_cmd_ok = false
	if last_cmd_error == "":
		last_cmd_error = TerminalIO.strip_ansi(msg).strip_edges()


## Inspects a [GameSession] result dictionary and marks an error when [code]ok[/code] is false.
func record_result_error(result: Dictionary) -> void:
	if result.has("ok") and not bool(result.get("ok", true)):
		var err_txt: String = str(result.get("error", result.get("reason", ""))).strip_edges()
		if err_txt == "":
			var r_lines: Array = Array(result.get("lines", []))
			if not r_lines.is_empty():
				err_txt = str(r_lines[0]).strip_edges()
		mark_error(err_txt if err_txt != "" else "Action failed")


## Runs the NDJSON protocol loop until EOF or [param is_quit] returns true.
func run_json_loop(io: TerminalIO, ready: Dictionary, exec_line: Callable, is_quit: Callable) -> void:
	io.json_mode = true
	io.protocol_mode = true
	io.color = false
	io.echo = false
	io.emit_json(ready)
	while not bool(is_quit.call()):
		var line: Variant = io.read_line("")
		if line == null:
			break
		exec_line.call(str(line))
	io.emit_json({"type": "bye"})


## Runs the delimited plain-text persistent loop ([code]--stay-open[/code]) until EOF or quit.
func run_stay_open_loop(io: TerminalIO, exec_cmd: Callable, is_quit: Callable) -> void:
	io.protocol_mode = true
	io.out("---READY---")
	while not bool(is_quit.call()):
		var line_s: Variant = io.read_line("")
		if line_s == null:
			break
		var parsed: Dictionary = parse_protocol_line(str(line_s))
		var kind: String = str(parsed.get("kind", "skip"))
		if kind == "skip":
			continue
		if kind == "error":
			io.out(str(parsed.get("error", "Invalid command")))
		else:
			exec_cmd.call(str(parsed.get("cmd", "")))
		io.out("---END---")
	io.out("---BYE---")


## Parses one raw stdin/script line for protocol mode: skips blanks/# comments and unwraps JSON requests
## like [code]{"id": 1, "cmd": "status"}[/code] or plain-text commands.
static func parse_protocol_line(raw_line: String) -> Dictionary:
	var trimmed: String = raw_line.strip_edges()
	if trimmed == "" or trimmed.begins_with("#"):
		return {"kind": "skip", "cmd": "", "has_id": false, "id": null, "error": ""}
	if trimmed.begins_with("{"):
		var jp := JSON.new()
		if jp.parse(trimmed) != OK or not (jp.data is Dictionary):
			return {
				"kind": "error",
				"cmd": trimmed,
				"has_id": false,
				"id": null,
				"error": 'Invalid JSON command line: expected {"cmd": "..."}'
			}
		var obj: Dictionary = jp.data as Dictionary
		var has_id: bool = obj.has("id")
		var req_id: Variant = obj.get("id", null)
		if typeof(req_id) == TYPE_FLOAT and is_finite(float(req_id)) and float(req_id) == floor(float(req_id)):
			req_id = int(req_id)
		var cmd_text: String = str(obj.get("cmd", obj.get("command", ""))).strip_edges()
		if cmd_text == "":
			return {
				"kind": "error",
				"cmd": "",
				"has_id": has_id,
				"id": req_id,
				"error": "Missing 'cmd' field in JSON command"
			}
		return {"kind": "cmd", "cmd": cmd_text, "has_id": has_id, "id": req_id, "error": ""}
	return {"kind": "cmd", "cmd": trimmed, "has_id": false, "id": null, "error": ""}


## Parses and executes one line in JSON protocol mode, emitting a single NDJSON [code]result[/code] line.
func execute_protocol_line(io: TerminalIO, raw_line: String, exec_json: Callable) -> void:
	var parsed: Dictionary = parse_protocol_line(raw_line)
	var kind: String = str(parsed.get("kind", "skip"))
	if kind == "skip":
		return
	var has_id: bool = bool(parsed.get("has_id", false))
	var req_id: Variant = parsed.get("id", null)
	if kind == "error":
		var err_resp: Dictionary = {
			"type": "result",
			"command": str(parsed.get("cmd", "")),
			"ok": false,
			"output": "",
			"data": null,
			"error": str(parsed.get("error", "Invalid command")),
		}
		if has_id:
			err_resp["id"] = req_id
		io.emit_json(err_resp)
		return
	var resp: Dictionary = exec_json.call(str(parsed.get("cmd", "")), has_id, req_id)
	io.emit_json(resp)


## Finalizes a captured command run into a structured NDJSON [code]result[/code] dictionary.
func build_response(
	line: String,
	raw_lines: PackedStringArray,
	session: GameSession,
	gd: GameData,
	llm: LlmService,
	store: SaveStore,
	help_table: Array,
	has_id: bool = false,
	req_id: Variant = null,
	io: TerminalIO = null
) -> Dictionary:
	var cleaned: PackedStringArray = PackedStringArray()
	for rl in raw_lines:
		cleaned.append(TerminalIO.strip_ansi(rl))
	while not cleaned.is_empty() and cleaned[0].strip_edges() == "":
		cleaned.remove_at(0)
	while not cleaned.is_empty() and cleaned[cleaned.size() - 1].strip_edges() == "":
		cleaned.remove_at(cleaned.size() - 1)
	var output_text: String = "\n".join(cleaned)
	var first_line: String = cleaned[0].strip_edges() if not cleaned.is_empty() else ""

	var interactive_blocked: bool = io != null and io.interactive_read_blocked
	var data: Variant = null
	if interactive_blocked:
		var prompt_txt: String = io.interactive_prompt.strip_edges()
		last_cmd_ok = false
		last_cmd_error = (
			"interactive_input_required: "
			+ (prompt_txt if prompt_txt != "" else "command requires interactive stdin")
		)
		var captured_options: Array[String] = []
		for cl in cleaned:
			var t: String = cl.strip_edges()
			if t != "" and t != "Cancelled.":
				captured_options.append(t)
		data = {
			"interactive_prompt": prompt_txt,
			"options": captured_options,
		}
	else:
		if last_cmd_ok and last_resolved_cmd not in ["help", "?"]:
			for cl in cleaned:
				var trimmed_l: String = cl.strip_edges()
				if trimmed_l == "":
					continue
				var matched_err: bool = false
				for pfx in ERROR_LINE_PREFIXES:
					if trimmed_l.begins_with(pfx):
						last_cmd_ok = false
						last_cmd_error = trimmed_l
						matched_err = true
						break
				if matched_err:
					break
		if not last_cmd_ok and last_cmd_error == "":
			last_cmd_error = first_line if first_line != "" else "Command failed"

		if last_cmd_ok and _has_custom_data:
			data = _custom_data
		else:
			data = _build_command_data(
				last_resolved_cmd, last_resolved_args, session, gd, llm, store, help_table
			)
		if not last_diff.is_empty():
			if data == null and session != null and session.player != null:
				data = {
					"year": session.year,
					"season": session.season,
					"clock": session.clock_label(),
					"changes": last_diff,
					"pending": pending_flags(session),
				}
			elif data is Dictionary and not (data as Dictionary).has("changes"):
				(data as Dictionary)["changes"] = last_diff

	var resp: Dictionary = {
		"type": "result",
		"command": line.strip_edges(),
		"ok": last_cmd_ok,
		"output": output_text,
		"data": data,
		"error": last_cmd_error if not last_cmd_ok else "",
	}
	if has_id:
		resp["id"] = req_id
	return resp


## Builds the startup NDJSON [code]ready[/code] handshake payload.
static func ready_payload(
	session: GameSession,
	next_seed: int,
	stay_open: bool,
	scripted_only: bool,
	cli_overrides: Array[String]
) -> Dictionary:
	var has_sess: bool = session != null and session.player != null
	return {
		"type": "ready",
		"protocol_version": PROTOCOL_VERSION,
		"seed": session.seed_value if has_sess else next_seed,
		"year": session.year if has_sess else 0,
		"season": session.season if has_sess else 0,
		"clock": session.clock_label() if has_sess else "",
		"mode": _run_mode_name(stay_open, scripted_only),
		"has_session": has_sess,
		"overrides": cli_overrides,
	}


## Builds a startup NDJSON [code]error[/code] frame emitted on stdout when CLI/data init fails under [code]--json[/code].
static func startup_error_payload(msg: String) -> Dictionary:
	return {
		"type": "error",
		"protocol_version": PROTOCOL_VERSION,
		"ok": false,
		"error": TerminalIO.strip_ansi(msg).strip_edges(),
	}


## Returns pending modal flags for [param session] without mutating state.
static func pending_flags(session: GameSession) -> Dictionary:
	if session == null or session.player == null:
		return {}
	return {
		"event": session.has_pending_event(),
		"mercy": session.has_pending_mercy(),
		"perk": not session.pending_perk_offer.is_empty(),
		"way_glimpse": session.has_pending_way_glimpse(),
		"tribulation_reward": not session.pending_tribulation_reward.is_empty(),
	}


# --- Structured JSON protocol snapshots (read-only; never mutate WorldDB or session.rng) ---------

static func _run_mode_name(stay_open: bool, scripted_only: bool) -> String:
	if stay_open:
		return "stay_open"
	if scripted_only:
		return "batch"
	return "interactive"


func _build_command_data(
	cmd: String,
	args: Array,
	session: GameSession,
	gd: GameData,
	llm: LlmService,
	store: SaveStore,
	help_table: Array
) -> Variant:
	if not last_cmd_ok:
		return null
	match cmd:
		"help", "?":
			return _snapshot_help(args, help_table)
		"saves":
			return {"slots": store.list_slots(), "root": ProjectSettings.globalize_path(store.root)}
		"llm":
			return {
				"enabled": llm.enabled,
				"base_url": llm.client.base_url,
				"model": llm.client.model,
				"language": llm.language,
				"status": llm.status_line(),
			}
		"new", "load":
			if session != null and session.player != null:
				return _snapshot_status(session, gd)
			return null
	if session == null or session.player == null:
		return null
	match cmd:
		"status", "st", "hud":
			return _snapshot_status(session, gd)
		"sheet", "char", "c":
			return _snapshot_sheet(session, gd)
		"look", "here", "l":
			return _snapshot_here(session)
		"map", "places":
			return _snapshot_map(session)
		"sect", "tongmon":
			return _snapshot_sect(session)
		"inv", "inventory", "i":
			return _snapshot_inventory(session)
		"field":
			return _snapshot_field(session, gd)
		"recipes":
			return _snapshot_recipes(session, gd)
		"goals", "todo":
			return {"goals": Advisor.goals(session)}
		"event":
			return _snapshot_event(session)
		"tree":
			return _snapshot_tree(session, gd, args)
		"db":
			return _snapshot_db(session, args)
	return null


static func _snapshot_status(s: GameSession, gd: GameData) -> Dictionary:
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var prog: Dictionary = Advisor.progress(s)
	var life: float = CultivationRules.lifespan(c, gd, sh).total
	var pwr: Dictionary = s.player_power()
	return {
		"seed": s.seed_value,
		"year": s.year,
		"season": s.season,
		"clock": s.clock_label(),
		"life_over": _is_life_over(s),
		"playthrough_mode": s.playthrough_mode,
		"playthrough_status": s.playthrough_status,
		"player": {
			"id": c.id,
			"name": c.name,
			"alive": c.alive,
			"age": c.age,
			"lifespan": life,
			"realm_index": c.realm_index,
			"realm": gd.realm_label(c.realm_index, c.stage),
			"stage": c.stage,
			"tu_vi": c.tu_vi,
			"tu_vi_requirement": float(prog.get("requirement", 0.0)),
			"bottleneck": bool(prog.get("bottleneck", false)),
			"rate_per_season": float(prog.get("rate", 0.0)),
			"vitality": c.vitality,
			"linh_thach": c.linh_thach,
			"dan_doc": c.dan_doc,
			"tam_ma": c.tam_ma,
			"tree_points": c.tree_points,
			"location_id": c.location_id,
			"location_name": str(place.get("name", "")),
			"sect_id": c.sect_id,
			"sect_rank": c.sect_rank,
			"power": pwr,
		},
		"pending": pending_flags(s),
		"goals": Advisor.goals(s),
	}


static func _snapshot_sheet(s: GameSession, gd: GameData) -> Dictionary:
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var place: Dictionary = s.db.get_record("places", c.location_id)
	var life: float = CultivationRules.lifespan(c, gd, sh).total
	var kh_max: float = CharacterRules.khi_huyet_max(c, gd, sh).total
	var rate: float = (
		CultivationRules
		. rate_per_season(
			c,
			gd,
			s.db,
			sh,
			LandQi.effective_base_density(place),
			false,
			place.get("qi", {}),
			c.location_id,
			LandQi.divine_mult(place)
		)
		. total
	)
	var purities: Dictionary = {}
	for e in gd.element_cycle():
		purities[str(e)] = c.linh_can.purity(str(e))
	var talents: Dictionary = {}
	for def in gd.thien_phu_defs():
		var tid: String = str(def.id)
		talents[tid] = {"base": c.base_stat(tid), "effective": sh.effective(tid, c)}
	var pwr: Dictionary = CombatPower.compute(c, gd, s.db, sh)
	var skills_map: Dictionary = {}
	for k in c.skills.keys():
		skills_map[str(k)] = int(c.skills[k].level)
	return {
		"id": c.id,
		"name": c.name,
		"alive": c.alive,
		"age": c.age,
		"lifespan": life,
		"origin": c.origin,
		"birth_mode": c.birth_mode,
		"realm_index": c.realm_index,
		"realm": gd.realm_label(c.realm_index, c.stage),
		"stage": c.stage,
		"sect_id": c.sect_id,
		"sect_rank": c.sect_rank,
		"linh_can": {
			"tier": c.linh_can.tier_name(gd),
			"n_eff": c.linh_can.n_eff(gd),
			"purities": purities,
			"variants": c.linh_can.variants.duplicate(true),
		},
		"thien_phu": talents,
		"derived": {
			"linh_luc": CharacterRules.linh_luc(c, gd, sh).total,
			"than_thuc": CharacterRules.than_thuc(c, gd, sh).total,
			"khi_huyet": kh_max * c.vitality,
			"khi_huyet_max": kh_max,
			"cultivation_rate": rate,
			"backlash_chance": CultivationRules.backlash_chance(c, gd, sh).total,
		},
		"combat_power": {
			"total": float(pwr.get("total", 0.0)),
			"offense": float(pwr.get("offense", 0.0)),
			"defense": float(pwr.get("defense", 0.0)),
			"extra_used": int(pwr.get("extra_used", 0)),
			"extra_limit": int(pwr.get("extra_limit", 0)),
		},
		"linh_thach": c.linh_thach,
		"dan_doc": c.dan_doc,
		"tam_ma": c.tam_ma,
		"tree_nodes_count": c.tree_nodes.size(),
		"tree_points": c.tree_points,
		"perks": c.perks.duplicate(),
		"skills": skills_map,
	}


static func _snapshot_here(s: GameSession) -> Dictionary:
	var place: Dictionary = s.db.get_record("places", s.player.location_id)
	var region: Dictionary = s.db.get_record("regions", str(place.get("region_id", "")))
	var people_here: Array = []
	for p in s.db.find(
		"people",
		func(x):
			return (
				bool(x.get("alive", false))
				and not bool(x.get("is_player", false))
				and str(x.get("location_id", "")) == str(place.get("id", ""))
			)
	):
		people_here.append(
			{
				"id": str(p.get("id", "")),
				"name": str(p.get("name", "")),
				"realm_index": int(p.get("realm_index", 0)),
				"stage": int(p.get("stage", 0)),
				"sect_id": str(p.get("sect_id", "")),
			}
		)
	var links_out: Array = []
	for l in Array(place.get("links", [])):
		var to: Dictionary = s.db.get_record("places", str(l.get("to", "")))
		links_out.append(
			{
				"to": str(l.get("to", "")),
				"name": str(to.get("name", "")),
				"seasons": float(l.get("seasons", 0.0)),
				"kind": str(l.get("kind", "")),
			}
		)
	return {
		"id": str(place.get("id", "")),
		"name": str(place.get("name", "")),
		"type": str(place.get("type", "")),
		"region_id": str(place.get("region_id", "")),
		"region_name": str(region.get("name", "")),
		"qi_density": LandQi.effective_base_density(place),
		"danger": int(place.get("danger", 0)),
		"market": bool(place.get("market", false)),
		"bounties": bool(place.get("bounties", false)),
		"sect_id": str(place.get("sect_id", "")),
		"is_home": s.player.home_id == str(place.get("id", "")),
		"people": people_here,
		"links": links_out,
	}


static func _snapshot_map(s: GameSession) -> Dictionary:
	var places_out: Array = []
	for p in s.db.all("places"):
		places_out.append(
			{
				"id": str(p.get("id", "")),
				"name": str(p.get("name", "")),
				"type": str(p.get("type", "")),
				"region_id": str(p.get("region_id", "")),
				"market": bool(p.get("market", false)),
				"sect_id": str(p.get("sect_id", "")),
				"danger": int(p.get("danger", 0)),
			}
		)
	return {"player_location_id": s.player.location_id, "places": places_out}


static func _snapshot_sect(s: GameSession) -> Dictionary:
	var c: Character = s.player
	var cur_place: Dictionary = s.db.get_record("places", c.location_id)
	var seat_sect_id: String = str(cur_place.get("sect_id", ""))
	var seat_sect: Dictionary = s.db.get_record("sects", seat_sect_id) if seat_sect_id != "" else {}
	var out: Dictionary = {
		"sect_id": c.sect_id,
		"sect_name": "",
		"rank": c.sect_rank,
		"rank_name": s.sect_members.rank_name(c.sect_rank) if c.sect_rank != "" else "",
		"standing": 0.0,
		"contribution": 0,
		"seat_sect_id": seat_sect_id,
		"seat_sect_name": str(seat_sect.get("name", "")),
	}
	if c.sect_id != "":
		var sect_rec: Dictionary = s.db.get_record("sects", c.sect_id)
		out["sect_name"] = str(sect_rec.get("name", c.sect_id))
		out["standing"] = s.sect_members.standing(c.sect_id, c.id)
		out["contribution"] = s.sect_members.contribution(c.sect_id, c.id)
	return out


static func _snapshot_inventory(s: GameSession) -> Dictionary:
	var c: Character = s.player
	var items_out: Array = []
	for it in s.db.items_of(c.id):
		items_out.append(
			{
				"id": str(it.get("id", "")),
				"kind": str(it.get("kind", "")),
				"name": str(it.get("name", "")),
				"description": s.items.describe(it),
				"equipped": c.equipped.has(it.id),
				"plot": int(it.get("plot", -1)),
			}
		)
	return {"linh_thach": c.linh_thach, "items": items_out}


static func _snapshot_field(s: GameSession, gd: GameData) -> Dictionary:
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var planted: Dictionary = s.field.planted(c)
	var n: int = s.field.plot_count(c, sh)
	var plots_out: Array = []
	for i in n:
		if not planted.has(i):
			plots_out.append({"plot": i, "empty": true})
		else:
			var h: Dictionary = planted[i]
			plots_out.append(
				{
					"plot": i,
					"empty": false,
					"item_id": str(h.get("id", "")),
					"template": str(h.get("template", "")),
					"age": float(h.get("age", 0.0)),
					"description": s.items.describe(h),
				}
			)
	return {
		"home_id": c.home_id,
		"plot_count": n,
		"growth_rate": CharacterRules.herb_growth(c, gd, sh).total,
		"plots": plots_out,
	}


static func _snapshot_recipes(s: GameSession, gd: GameData) -> Dictionary:
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var list_out: Array = []
	for r in gd.recipes():
		var plan: Dictionary = s.alchemy.find_ingredients(c, r)
		list_out.append(
			{
				"id": str(r.id),
				"name": str(r.name),
				"min_level": int(r.min_level),
				"success_chance": s.alchemy.success_chance(c, sh, r).total,
				"ready": bool(plan.ok),
				"missing": Array(plan.get("missing", [])),
			}
		)
	return {"alchemy_level": c.skill_level(Alchemy.SKILL), "recipes": list_out}


static func _snapshot_event(s: GameSession) -> Dictionary:
	if not s.has_pending_event():
		return {"pending": false}
	var ev: Dictionary = s.pending_event
	var choices_out: Array = []
	for i in Array(ev.get("choices", [])).size():
		var ch: Dictionary = Dictionary(ev.choices[i])
		choices_out.append({"index": i + 1, "label": str(ch.get("label", ""))})
	return {
		"pending": true,
		"title": str(ev.get("title", "")),
		"text": str(ev.get("text", "")),
		"source": str(ev.get("source", "")),
		"choices": choices_out,
	}


static func _snapshot_tree(s: GameSession, gd: GameData, args: Array) -> Dictionary:
	var c: Character = s.player
	var sub: String = _arg(args, 0, "").to_lower()
	var out: Dictionary = {
		"points": c.tree_points,
		"allocated_count": c.tree_nodes.size(),
		"frontier": s.tree.frontier(c, gd),
	}
	if sub == "node" and args.size() >= 2 and _is_int_arg(str(args[1])):
		var nid: int = int(str(args[1]).strip_edges())
		out["node"] = s.tree.node(nid)
	return out


static func _snapshot_db(s: GameSession, args: Array) -> Variant:
	var sub: String = _arg(args, 0, "stats")
	var filter: String = " ".join(args.slice(1))
	match sub:
		"stats":
			var counts: Dictionary = {}
			for t in WorldDB.TABLES.keys():
				counts[str(t)] = s.db.count(str(t))
			var alive: int = s.db.find("people", func(p): return p.alive).size()
			counts["living_people"] = alive
			counts["dead_people"] = s.db.count("people") - alive
			return counts
		"sects":
			var sects_out: Array = []
			for x in s.db.all("sects"):
				sects_out.append(
					{
						"id": str(x.get("id", "")),
						"name": str(x.get("name", "")),
						"alignment": str(x.get("alignment_name", "")),
						"status": str(x.get("status", "")),
						"member_count": Array(x.get("members", [])).size(),
					}
				)
			return {"sects": sects_out}
		"people":
			var rows: Array = (
				s.db.all("people") if filter == "" else s.db.find("people", func(p): return _match(p, filter))
			)
			var ppl_out: Array = []
			for p in rows.slice(0, 60):
				ppl_out.append(
					{
						"id": str(p.get("id", "")),
						"name": str(p.get("name", "")),
						"alive": bool(p.get("alive", false)),
						"realm_index": int(p.get("realm_index", 0)),
						"stage": int(p.get("stage", 0)),
						"location_id": str(p.get("location_id", "")),
						"sect_id": str(p.get("sect_id", "")),
					}
				)
			return {"total": rows.size(), "shown": ppl_out.size(), "people": ppl_out}
		"show":
			var rid: String = _arg(args, 1, "")
			if rid == "w_meta":
				var meta: Dictionary = s.db.get_record("world", "w_meta")
				return {
					"id": "w_meta",
					"builder": meta.get("builder", "?"),
					"data_version": meta.get("data_version", "?"),
					"map_version": meta.get("map_version", "?"),
					"seed": meta.get("seed", "?"),
					"ledger_count": Dictionary(meta.get("ledger", {})).size(),
				}
			var rec: Dictionary = s.db.lookup(rid)
			if rec.is_empty():
				return null
			return {"table": s.db.table_of(rid), "record": rec.duplicate(true)}
	return null


static func _snapshot_help(args: Array, help_table: Array) -> Dictionary:
	var want: String = _arg(args, 0, "").strip_edges().to_lower()
	var groups_out: Array = []
	for group in help_table:
		var rows: Array = group[1].filter(func(r): return want == "" or str(r[0]).to_lower().contains(want))
		if rows.is_empty():
			continue
		var cmds_out: Array = []
		for r in rows:
			cmds_out.append({"usage": str(r[0]), "desc": str(r[1])})
		groups_out.append({"group": str(group[0]), "commands": cmds_out})
	return {"groups": groups_out}


static func _is_life_over(s: GameSession) -> bool:
	if s == null or s.player == null:
		return false
	return (
		s.life_over
		or s.playthrough_status == KarmicRules.STATUS_SUCCESSION
		or s.playthrough_status == KarmicRules.STATUS_ENDED
		or not s.player.alive
	)


static func _arg(args: Array, i: int, default: String) -> String:
	return str(args[i]) if args.size() > i else default


static func _is_int_arg(raw: String) -> bool:
	return raw.strip_edges().is_valid_int()


static func _match(rec: Dictionary, filter: String) -> bool:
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
