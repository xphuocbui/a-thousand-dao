extends RefCounted
## In-memory session checkpointing ([code]snapshot[/code]) and allowlisted read-only
## [GameQuery] inspection ([code]query[/code]) helpers for [TerminalApp].
##
## Intentionally omits [code]class_name[/code] so it can be preloaded without regenerating
## Godot's global script class cache.

## Allowlisted read-only GameQuery methods exposed to the `query` command.
## Each entry maps method name -> {"args": String, "desc": String}.
const QUERY_CATALOG: Dictionary = {
	# --- Core / Player & Character ---
	"clock": {"args": "", "desc": "World clock (year, season, abs_season, label)"},
	"player": {"args": "", "desc": "Player essentials (id, name, location, home, realm)"},
	"character": {"args": "[person_id]", "desc": "Full character sheet (defaults to player)"},
	"resources": {"args": "", "desc": "Player resources, cultivation progress, and vitality"},
	"inventory": {"args": "", "desc": "Player inventory items and available item verbs"},
	"relationships": {"args": "", "desc": "Player ties and social relationships"},
	"breakdown": {"args": "[what=rate]", "desc": "Numeric stat breakdown (rate, power, life, ngo_tinh, ...)"},
	"pending_event": {"args": "", "desc": "Pending event details, choices, and odds"},
	"playthrough_meta": {"args": "", "desc": "Playthrough mode, lifecycle status, karma, and generation"},
	# --- World, Places & People ---
	"here": {"args": "", "desc": "Current place details"},
	"place": {"args": "[place_id]", "desc": "Place details (defaults to current location)"},
	"place_land_details": {"args": "[place_id]", "desc": "Place qi, works, site data, and great project"},
	"place_lore": {"args": "[place_id]", "desc": "Place lore entry (defaults to current location)"},
	"known_places": {"args": "", "desc": "All places known to the player"},
	"regions": {"args": "", "desc": "World regions list"},
	"provinces": {"args": "", "desc": "World provinces list"},
	"province": {"args": "<province_id:int>", "desc": "Single province detail by integer id"},
	"people_at": {"args": "[place_id]", "desc": "People at a place (defaults to current location)"},
	"known_people": {"args": "", "desc": "All NPCs known to the player"},
	"person": {"args": "[person_id]", "desc": "Person summary and recent history (defaults to player)"},
	"biography": {"args": "[person_id] [opts_json]", "desc": "Full paginated character biography"},
	"discovery_clues_view": {"args": "", "desc": "Held clues and searchable discoveries"},
	# --- Sects, Politics, Rankings & World Lenses ---
	"sect": {"args": "[sect_id] [notables_limit=4]", "desc": "Sect overview (defaults to player's sect)"},
	"sect_politics_detail": {"args": "[sect_id]", "desc": "Sect internal politics, diplomacy, and decrees"},
	"sect_pavilion_and_treasury": {"args": "[sect_id]", "desc": "Sect pavilion, treasury, and stipends"},
	"sect_hegemony_rankings": {"args": "", "desc": "Continent sect hegemony standings"},
	"rankings": {"args": "[top|realm_int]", "desc": "Power Rankings (defaults to 'top')"},
	"world_ledgers": {"args": "[tab=eras] [opts_json]", "desc": "World history ledgers (eras|wars|dynasties|artifacts)"},
	"world_happenings_lens": {"args": "[lookback_seasons=4]", "desc": "Recent world happenings map lens"},
	"diplo_war_lens": {"args": "", "desc": "Diplomacy and active wars map lens"},
	"sect_influence_lens": {"args": "", "desc": "Sect influence and diplomatic links map lens"},
	"realm_power_lens": {"args": "", "desc": "Realm power distribution map lens"},
	"qi_danger_lens": {"args": "", "desc": "Qi density and danger map lens"},
	"observer_world_pulse": {"args": "", "desc": "Continent world pulse overview"},
	"ones_to_watch": {"args": "[limit=24]", "desc": "Notable cultivators to watch"},
	"active_arcs": {"args": "[opts_json]", "desc": "Active world story arcs"},
	"active_travelers": {"args": "[filter=watched]", "desc": "Active NPC travelers (watched|all|...)"},
	"great_wonders_ledger": {"args": "", "desc": "Continent Great Wonders ledger"},
	# --- Economy, Crafting, Cultivation & Progression ---
	"economy_view": {"args": "", "desc": "Macro economy overview"},
	"economy_trade_lens": {"args": "", "desc": "Trade flows and market price lens"},
	"market_view": {"args": "[place_id]", "desc": "Market stock and prices (defaults to current location)"},
	"continental_auctions_view": {"args": "", "desc": "Continental auctions calendar"},
	"net_arbitrage_view": {"args": "[max_routes=25]", "desc": "Top realized net arbitrage trade routes"},
	"field_plots": {"args": "", "desc": "Herb field plots and unplanted herbs"},
	"alchemy_view": {"args": "", "desc": "Alchemy recipes, ingredients, and odds"},
	"recipes_view": {"args": "", "desc": "Visible recipes array"},
	"plant_plan": {"args": "[recipe_id]", "desc": "Herb planting plan for target recipe"},
	"abode": {"args": "", "desc": "Cave abode and land works"},
	"formations": {"args": "", "desc": "Formations status and upkeep"},
	"beasts": {"args": "[subject_id]", "desc": "Spirit beasts and companion state"},
	"talismans": {"args": "", "desc": "Talismans pouch and recipes"},
	"dao_do": {"args": "", "desc": "Passive tree (Đạo Đồ) state and frontier"},
	"dao_do_node": {"args": "<node_id:int> [pending_json]", "desc": "Single passive tree node details"},
	"dao_ways": {"args": "", "desc": "Dao Ways progression state"},
	"side_trees": {"args": "", "desc": "Item/companion side trees"},
	"quests_journal": {"args": "", "desc": "Active and completed quests journal"},
	"event_stories": {"args": "", "desc": "Active multi-stage story threads"},
	"tribulation_preview": {"args": "", "desc": "Heavenly Tribulation survival preview"},
	"breakthrough_attempt_quote": {"args": "[opts_json]", "desc": "Breakthrough odds and cost quote"},
	"preview_duel_odds": {"args": "<target_id> | <a_id> <b_id>", "desc": "Duel win-rate preview between two people"},
	"codex_overview": {"args": "", "desc": "Codex (Thiên Thư) 10-book overview"},
	"achievements_view": {"args": "", "desc": "Achievements status snapshot"},
	"succession_view": {"args": "", "desc": "Continue-mode succession heirs and rebirth options"},
	"giang_ho_social_view": {"args": "[npc_id]", "desc": "Jianghu social ties, vendettas, and companions"},
}

const _MAX_JSON_DEPTH: int = 24

## Named in-memory world checkpoints: name -> {"dict": Dictionary, "meta": Dictionary}.
var _snapshots: Dictionary = {}


## Returns the number of currently stored in-memory snapshots.
func count() -> int:
	return _snapshots.size()


## Returns sorted names of all stored in-memory snapshots.
func names() -> Array[String]:
	var out: Array[String] = []
	for k in _snapshots.keys():
		out.append(str(k))
	out.sort()
	return out


## Handles [code]snapshot save|load|list|drop|clear[/code] in both plain text and JSON modes.
func handle_snapshot(
	args: Array,
	session: GameSession,
	gd: GameData,
	force_cheated: bool,
	io: TerminalIO,
	proto: TerminalJson,
	fail_fn: Callable
) -> void:
	var sub: String = str(args[0]).strip_edges().to_lower() if args.size() > 0 else ""
	match sub:
		"save":
			_snapshot_save(args, session, gd, io, proto, fail_fn)
		"load":
			_snapshot_load(args, session, gd, force_cheated, io, proto, fail_fn)
		"list", "ls":
			_snapshot_list(io, proto)
		"drop", "delete", "rm":
			_snapshot_drop(args, io, proto, fail_fn)
		"clear":
			_snapshot_clear(io, proto)
		_:
			fail_fn.call("Usage: snapshot save <name> | load <name> | list | drop <name> | clear")


## Handles [code]query list[/code] and [code]query <method> [args...][/code] strictly read-only.
func handle_query(
	args: Array,
	raw_text: String,
	session: GameSession,
	io: TerminalIO,
	proto: TerminalJson,
	fail_fn: Callable
) -> void:
	if args.is_empty():
		_query_list(io, proto)
		return
	var raw_method: String = str(args[0]).strip_edges()
	var lower_first: String = raw_method.to_lower()
	if lower_first == "list" or lower_first == "ls":
		_query_list(io, proto)
		return
	var method: String = raw_method
	if method.begins_with("GameQuery."):
		method = method.substr("GameQuery.".length())
	elif method.to_lower().begins_with("gamequery."):
		method = method.substr("gamequery.".length())
	if not QUERY_CATALOG.has(method):
		fail_fn.call(
			"Unknown query '%s'. Run 'query list' to see supported read-only GameQuery methods." % raw_method
		)
		return
	if session == null or session.player == null:
		fail_fn.call("No active session. Run 'new' or 'load' before calling 'query %s'." % method)
		return
	var tail: String = _extract_query_tail(raw_text, raw_method)
	var parsed: Dictionary = _parse_query_args(tail)
	if not bool(parsed.get("ok", false)):
		fail_fn.call("Invalid query arguments: %s" % str(parsed.get("error", "parse error")))
		return
	var qargs: Array = Array(parsed.get("args", []))
	var invoked: Dictionary = _invoke_query(session, method, qargs)
	if not bool(invoked.get("ok", false)):
		fail_fn.call(str(invoked.get("error", "Query failed.")))
		return
	var clean_data: Variant = sanitize_json(invoked.get("result", null))
	proto.set_data(clean_data)
	io.out(_summarize_query_result(method, clean_data))


func _snapshot_save(
	args: Array,
	session: GameSession,
	gd: GameData,
	io: TerminalIO,
	proto: TerminalJson,
	fail_fn: Callable
) -> void:
	if args.size() < 2 or str(args[1]).strip_edges() == "":
		fail_fn.call("Usage: snapshot save <name>")
		return
	var snap_name: String = str(args[1]).strip_edges()
	if session == null or session.player == null:
		fail_fn.call("No active session to snapshot.")
		return
	# Deep-copy tables (`copy_tables = true`) so subsequent gameplay never aliases the checkpoint.
	var snap_dict: Dictionary = session.to_dict(true)
	var realm_lbl: String = gd.realm_label(session.player.realm_index, session.player.stage)
	var meta: Dictionary = {
		"name": snap_name,
		"year": session.year,
		"season": session.season,
		"abs_season": session.season_index(),
		"clock": session.clock_label(),
		"player_name": session.player.name,
		"realm_index": session.player.realm_index,
		"realm": realm_lbl,
		"stage": session.player.stage,
		"seed": session.seed_value,
	}
	_snapshots[snap_name] = {"dict": snap_dict, "meta": meta}
	var payload: Dictionary = meta.duplicate(true)
	payload["action"] = "save"
	payload["count"] = _snapshots.size()
	proto.set_data(payload)
	io.out(
		"Snapshot '%s' saved (%s, %s · %d total)."
		% [snap_name, session.clock_label(), realm_lbl, _snapshots.size()]
	)


func _snapshot_load(
	args: Array,
	session: GameSession,
	gd: GameData,
	force_cheated: bool,
	io: TerminalIO,
	proto: TerminalJson,
	fail_fn: Callable
) -> void:
	if args.size() < 2 or str(args[1]).strip_edges() == "":
		fail_fn.call("Usage: snapshot load <name>")
		return
	var snap_name: String = str(args[1]).strip_edges()
	if not _snapshots.has(snap_name):
		fail_fn.call("No snapshot '%s'." % snap_name)
		return
	if session == null:
		fail_fn.call("No active session to restore snapshot '%s' into." % snap_name)
		return
	var t0: int = Time.get_ticks_usec()
	var entry: Dictionary = _snapshots[snap_name] as Dictionary
	var snap_dict: Dictionary = entry["dict"] as Dictionary
	# owns_dict=false keeps _snapshots[snap_name] immutable for repeated rewinds;
	# skip_validation=true skips redundant disk-save table checks for fast in-process restore.
	var res: Dictionary = session.load_dict(snap_dict, false, true)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if not bool(res.get("ok", false)):
		var rlines: Array = Array(res.get("lines", []))
		fail_fn.call(str(rlines[0]) if not rlines.is_empty() else "Load failed for snapshot '%s'." % snap_name)
		return
	if force_cheated:
		session.cheated = true
	var realm_lbl: String = (
		gd.realm_label(session.player.realm_index, session.player.stage) if session.player != null else ""
	)
	var payload: Dictionary = {
		"action": "load",
		"name": snap_name,
		"year": session.year,
		"season": session.season,
		"abs_season": session.season_index(),
		"clock": session.clock_label(),
		"player_name": session.player.name if session.player != null else "",
		"realm_index": session.player.realm_index if session.player != null else -1,
		"realm": realm_lbl,
		"stage": session.player.stage if session.player != null else 0,
		"seed": session.seed_value,
		"count": _snapshots.size(),
		"elapsed_ms": snappedf(elapsed_ms, 0.01),
	}
	proto.set_data(payload)
	io.out(
		"Snapshot '%s' restored (%s, %s · %.2f ms)."
		% [snap_name, session.clock_label(), realm_lbl, elapsed_ms]
	)


func _snapshot_list(io: TerminalIO, proto: TerminalJson) -> void:
	var list_out: Array = []
	for snap_name in names():
		var entry: Dictionary = _snapshots[snap_name] as Dictionary
		list_out.append((entry["meta"] as Dictionary).duplicate(true))
	proto.set_data({"action": "list", "count": list_out.size(), "snapshots": list_out})
	if list_out.is_empty():
		io.out("No snapshots saved.")
		return
	io.out("Snapshots (%d):" % list_out.size())
	for item in list_out:
		var m: Dictionary = item as Dictionary
		io.out(
			"  %-16s %s · %s (%s)"
			% [str(m.get("name", "")), str(m.get("clock", "")), str(m.get("player_name", "")), str(m.get("realm", ""))]
		)


func _snapshot_drop(args: Array, io: TerminalIO, proto: TerminalJson, fail_fn: Callable) -> void:
	if args.size() < 2 or str(args[1]).strip_edges() == "":
		fail_fn.call("Usage: snapshot drop <name>")
		return
	var snap_name: String = str(args[1]).strip_edges()
	if not _snapshots.has(snap_name):
		fail_fn.call("No snapshot '%s'." % snap_name)
		return
	_snapshots.erase(snap_name)
	proto.set_data({"action": "drop", "name": snap_name, "count": _snapshots.size()})
	io.out("Snapshot '%s' dropped (%d remaining)." % [snap_name, _snapshots.size()])


func _snapshot_clear(io: TerminalIO, proto: TerminalJson) -> void:
	var dropped: int = _snapshots.size()
	_snapshots.clear()
	proto.set_data({"action": "clear", "dropped": dropped, "count": 0})
	io.out("Cleared %d snapshot(s)." % dropped)


func _query_list(io: TerminalIO, proto: TerminalJson) -> void:
	var keys: Array[String] = []
	for k in QUERY_CATALOG.keys():
		keys.append(str(k))
	keys.sort()
	var methods_out: Array = []
	for k in keys:
		var info: Dictionary = QUERY_CATALOG[k] as Dictionary
		methods_out.append(
			{
				"name": k,
				"args": str(info.get("args", "")),
				"description": str(info.get("desc", "")),
			}
		)
	proto.set_data({"count": methods_out.size(), "methods": methods_out})
	io.out("Supported read-only GameQuery methods (%d):" % methods_out.size())
	for m in methods_out:
		var md: Dictionary = m as Dictionary
		var sig: String = str(md.get("name", ""))
		var a_str: String = str(md.get("args", ""))
		if a_str != "":
			sig += " " + a_str
		io.out("  %-42s %s" % [sig, str(md.get("description", ""))])


static func _extract_query_tail(raw_text: String, raw_method: String) -> String:
	var s: String = raw_text.strip_edges()
	var sp: int = s.find(" ")
	if sp < 0:
		return ""
	var after_cmd: String = s.substr(sp + 1).strip_edges()
	var m_pos: int = after_cmd.find(raw_method)
	if m_pos < 0:
		return ""
	return after_cmd.substr(m_pos + raw_method.length()).strip_edges()


static func _parse_query_args(tail: String) -> Dictionary:
	var s: String = tail.strip_edges()
	if s == "":
		return {"ok": true, "args": [], "error": ""}
	if s.begins_with("["):
		var jp := JSON.new()
		if jp.parse(s) != OK or not (jp.data is Array):
			return {"ok": false, "args": [], "error": "expected valid JSON array"}
		return {"ok": true, "args": jp.data as Array, "error": ""}
	if s.begins_with("{"):
		var jp_d := JSON.new()
		if jp_d.parse(s) != OK or not (jp_d.data is Dictionary):
			return {"ok": false, "args": [], "error": "expected valid JSON object"}
		return {"ok": true, "args": [jp_d.data as Dictionary], "error": ""}
	var out: Array = []
	var i: int = 0
	var n: int = s.length()
	while i < n:
		while i < n and (s[i] == " " or s[i] == "\t"):
			i += 1
		if i >= n:
			break
		if s[i] == "{" or s[i] == "[":
			var rest: String = s.substr(i).strip_edges()
			var jp_rest := JSON.new()
			if jp_rest.parse(rest) != OK:
				return {"ok": false, "args": [], "error": "invalid trailing JSON argument: %s" % rest}
			out.append(jp_rest.data)
			break
		if s[i] == '"' or s[i] == "'":
			var quote: String = s[i]
			i += 1
			var buf: String = ""
			var closed: bool = false
			while i < n:
				if s[i] == "\\" and i + 1 < n:
					buf += s[i + 1]
					i += 2
				elif s[i] == quote:
					closed = true
					i += 1
					break
				else:
					buf += s[i]
					i += 1
			if not closed:
				return {"ok": false, "args": [], "error": "unterminated quoted string"}
			out.append(buf)
			continue
		var start: int = i
		while i < n and s[i] != " " and s[i] != "\t":
			i += 1
		out.append(_parse_scalar_token(s.substr(start, i - start)))
	return {"ok": true, "args": out, "error": ""}


static func _parse_scalar_token(tok: String) -> Variant:
	var low: String = tok.to_lower()
	if low == "true":
		return true
	if low == "false":
		return false
	if low == "null":
		return null
	if tok.is_valid_int():
		return int(tok)
	if tok.is_valid_float():
		var fv: float = float(tok)
		if is_finite(fv):
			return fv
	return tok


static func _as_int(v: Variant, fallback: int, ok_box: Array) -> int:
	if typeof(v) == TYPE_INT:
		return int(v)
	if typeof(v) == TYPE_FLOAT and is_finite(float(v)) and float(v) == floor(float(v)):
		return int(v)
	if typeof(v) == TYPE_STRING and str(v).strip_edges().is_valid_int():
		return int(str(v).strip_edges())
	ok_box[0] = false
	return fallback


static func _as_dict(v: Variant, ok_box: Array) -> Dictionary:
	if v is Dictionary:
		return v as Dictionary
	ok_box[0] = false
	return {}


static func _invoke_query(s: GameSession, method: String, qargs: Array) -> Dictionary:
	var ok_box: Array = [true]
	match method:
		# --- 0-arg methods ---
		"clock":
			return {"ok": true, "result": GameQuery.clock(s)}
		"player":
			return {"ok": true, "result": GameQuery.player(s)}
		"resources":
			return {"ok": true, "result": GameQuery.resources(s)}
		"inventory":
			return {"ok": true, "result": GameQuery.inventory(s)}
		"relationships":
			return {"ok": true, "result": GameQuery.relationships(s)}
		"pending_event":
			return {"ok": true, "result": GameQuery.pending_event(s)}
		"playthrough_meta":
			return {"ok": true, "result": GameQuery.playthrough_meta(s)}
		"here":
			return {"ok": true, "result": GameQuery.here(s)}
		"known_places":
			return {"ok": true, "result": GameQuery.known_places(s)}
		"regions":
			return {"ok": true, "result": GameQuery.regions(s)}
		"provinces":
			return {"ok": true, "result": GameQuery.provinces(s)}
		"known_people":
			return {"ok": true, "result": GameQuery.known_people(s)}
		"discovery_clues_view":
			return {"ok": true, "result": GameQuery.discovery_clues_view(s)}
		"sect_hegemony_rankings":
			return {"ok": true, "result": GameQuery.sect_hegemony_rankings(s)}
		"diplo_war_lens":
			return {"ok": true, "result": GameQuery.diplo_war_lens(s)}
		"sect_influence_lens":
			return {"ok": true, "result": GameQuery.sect_influence_lens(s)}
		"realm_power_lens":
			return {"ok": true, "result": GameQuery.realm_power_lens(s)}
		"qi_danger_lens":
			return {"ok": true, "result": GameQuery.qi_danger_lens(s)}
		"observer_world_pulse":
			return {"ok": true, "result": GameQuery.observer_world_pulse(s)}
		"great_wonders_ledger":
			return {"ok": true, "result": GameQuery.great_wonders_ledger(s)}
		"economy_view":
			return {"ok": true, "result": GameQuery.economy_view(s)}
		"economy_trade_lens":
			return {"ok": true, "result": GameQuery.economy_trade_lens(s)}
		"continental_auctions_view":
			return {"ok": true, "result": GameQuery.continental_auctions_view(s)}
		"field_plots":
			return {"ok": true, "result": GameQuery.field_plots(s)}
		"alchemy_view":
			return {"ok": true, "result": GameQuery.alchemy_view(s)}
		"recipes_view":
			return {"ok": true, "result": GameQuery.recipes_view(s)}
		"abode":
			return {"ok": true, "result": GameQuery.abode(s)}
		"formations":
			return {"ok": true, "result": GameQuery.formations(s)}
		"talismans":
			return {"ok": true, "result": GameQuery.talismans(s)}
		"dao_do":
			return {"ok": true, "result": GameQuery.dao_do(s)}
		"dao_ways":
			return {"ok": true, "result": GameQuery.dao_ways(s)}
		"side_trees":
			return {"ok": true, "result": GameQuery.side_trees(s)}
		"quests_journal":
			return {"ok": true, "result": GameQuery.quests_journal(s)}
		"event_stories":
			return {"ok": true, "result": GameQuery.event_stories(s)}
		"tribulation_preview":
			return {"ok": true, "result": GameQuery.tribulation_preview(s)}
		"codex_overview":
			return {"ok": true, "result": GameQuery.codex_overview(s)}
		"achievements_view":
			return {"ok": true, "result": GameQuery.achievements_view(s)}
		"succession_view":
			return {"ok": true, "result": GameQuery.succession_view(s)}
		# --- Optional String / default-to-player-or-here methods ---
		"character":
			var pid_c: String = str(qargs[0]) if qargs.size() > 0 else ""
			return {"ok": true, "result": GameQuery.character(s, pid_c)}
		"breakdown":
			var what: String = str(qargs[0]) if qargs.size() > 0 else "rate"
			return {"ok": true, "result": GameQuery.breakdown(s, what)}
		"place":
			var pl_id: String = str(qargs[0]) if qargs.size() > 0 else s.player.location_id
			return {"ok": true, "result": GameQuery.place(s, pl_id)}
		"place_land_details":
			var pld_id: String = str(qargs[0]) if qargs.size() > 0 else s.player.location_id
			return {"ok": true, "result": GameQuery.place_land_details(s, pld_id)}
		"place_lore":
			var plore_id: String = str(qargs[0]) if qargs.size() > 0 else s.player.location_id
			return {"ok": true, "result": GameQuery.place_lore(s, plore_id)}
		"people_at":
			var pat_id: String = str(qargs[0]) if qargs.size() > 0 else s.player.location_id
			return {"ok": true, "result": GameQuery.people_at(s, pat_id)}
		"person":
			var per_id: String = str(qargs[0]) if qargs.size() > 0 else s.player.id
			return {"ok": true, "result": GameQuery.person(s, per_id)}
		"sect":
			var sid: String = str(qargs[0]) if qargs.size() > 0 else ""
			var nlim: int = _as_int(qargs[1], 4, ok_box) if qargs.size() > 1 else 4
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query sect [sect_id] [notables_limit:int]"}
			return {"ok": true, "result": GameQuery.sect(s, sid, nlim)}
		"sect_politics_detail":
			return {"ok": true, "result": GameQuery.sect_politics_detail(s, str(qargs[0]) if qargs.size() > 0 else "")}
		"sect_pavilion_and_treasury":
			return {"ok": true, "result": GameQuery.sect_pavilion_and_treasury(s, str(qargs[0]) if qargs.size() > 0 else "")}
		"market_view":
			return {"ok": true, "result": GameQuery.market_view(s, str(qargs[0]) if qargs.size() > 0 else "")}
		"plant_plan":
			return {"ok": true, "result": GameQuery.plant_plan(s, str(qargs[0]) if qargs.size() > 0 else "")}
		"beasts":
			return {"ok": true, "result": GameQuery.beasts(s, str(qargs[0]) if qargs.size() > 0 else "")}
		"giang_ho_social_view":
			return {"ok": true, "result": GameQuery.giang_ho_social_view(s, str(qargs[0]) if qargs.size() > 0 else "")}
		# --- Integer / Variant / Dict arg methods ---
		"province":
			if qargs.is_empty():
				return {"ok": false, "error": "Usage: query province <province_id:int>"}
			var prov_id: int = _as_int(qargs[0], -1, ok_box)
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query province <province_id:int>"}
			return {"ok": true, "result": GameQuery.province(s, prov_id)}
		"rankings":
			var which: Variant = qargs[0] if qargs.size() > 0 else "top"
			return {"ok": true, "result": GameQuery.rankings(s, which)}
		"world_ledgers":
			var tab: String = str(qargs[0]) if qargs.size() > 0 else "eras"
			var wl_opts: Dictionary = _as_dict(qargs[1], ok_box) if qargs.size() > 1 else {}
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query world_ledgers [tab] [opts_json]"}
			return {"ok": true, "result": GameQuery.world_ledgers(s, tab, wl_opts)}
		"biography":
			var bio_pid: String = str(qargs[0]) if qargs.size() > 0 else s.player.id
			var bio_opts: Dictionary = _as_dict(qargs[1], ok_box) if qargs.size() > 1 else {}
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query biography [person_id] [opts_json]"}
			return {"ok": true, "result": GameQuery.biography(s, bio_pid, bio_opts)}
		"world_happenings_lens":
			var lookback: int = _as_int(qargs[0], 4, ok_box) if qargs.size() > 0 else 4
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query world_happenings_lens [lookback_seasons:int]"}
			return {"ok": true, "result": GameQuery.world_happenings_lens(s, lookback)}
		"ones_to_watch":
			var lim: int = _as_int(qargs[0], 24, ok_box) if qargs.size() > 0 else 24
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query ones_to_watch [limit:int]"}
			return {"ok": true, "result": GameQuery.ones_to_watch(s, lim)}
		"net_arbitrage_view":
			var max_r: int = _as_int(qargs[0], 25, ok_box) if qargs.size() > 0 else 25
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query net_arbitrage_view [max_routes:int]"}
			return {"ok": true, "result": GameQuery.net_arbitrage_view(s, max_r)}
		"active_arcs":
			var arc_opts: Dictionary = _as_dict(qargs[0], ok_box) if qargs.size() > 0 else {}
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query active_arcs [opts_json]"}
			return {"ok": true, "result": GameQuery.active_arcs(s, arc_opts)}
		"active_travelers":
			var filt: String = str(qargs[0]) if qargs.size() > 0 else "watched"
			return {"ok": true, "result": GameQuery.active_travelers(s, filt)}
		"dao_do_node":
			if qargs.is_empty():
				return {"ok": false, "error": "Usage: query dao_do_node <node_id:int> [pending_json]"}
			var nid: int = _as_int(qargs[0], -1, ok_box)
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query dao_do_node <node_id:int> [pending_json]"}
			var pend: Array = []
			if qargs.size() > 1:
				if not (qargs[1] is Array):
					return {"ok": false, "error": "Usage: query dao_do_node <node_id:int> [pending_json_array]"}
				pend = qargs[1] as Array
			return {"ok": true, "result": GameQuery.dao_do_node(s, nid, pend)}
		"breakthrough_attempt_quote":
			var bt_opts: Dictionary = _as_dict(qargs[0], ok_box) if qargs.size() > 0 else {}
			if not bool(ok_box[0]):
				return {"ok": false, "error": "Usage: query breakthrough_attempt_quote [opts_json]"}
			return {"ok": true, "result": GameQuery.breakthrough_attempt_quote(s, bt_opts)}
		"preview_duel_odds":
			if qargs.is_empty():
				return {"ok": false, "error": "Usage: query preview_duel_odds <target_id> | <a_id> <b_id>"}
			var a_id: String = s.player.id if qargs.size() == 1 else str(qargs[0])
			var b_id: String = str(qargs[0]) if qargs.size() == 1 else str(qargs[1])
			return {"ok": true, "result": GameQuery.preview_duel_odds(s, a_id, b_id)}
		_:
			return {"ok": false, "error": "Unknown query '%s'." % method}


## Recursively converts [param val] into strictly JSON-serializable primitives, arrays, and dictionaries.
static func sanitize_json(val: Variant, depth: int = 0) -> Variant:
	if depth > _MAX_JSON_DEPTH:
		return str(val)
	match typeof(val):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return val
		TYPE_FLOAT:
			var f: float = float(val)
			return f if is_finite(f) else null
		TYPE_STRING_NAME:
			return str(val)
		TYPE_VECTOR2:
			var v2: Vector2 = val as Vector2
			return {"x": v2.x, "y": v2.y}
		TYPE_VECTOR2I:
			var v2i: Vector2i = val as Vector2i
			return {"x": v2i.x, "y": v2i.y}
		TYPE_COLOR:
			return (val as Color).to_html(true)
		TYPE_DICTIONARY:
			var d_in: Dictionary = val as Dictionary
			var d_out: Dictionary = {}
			for k in d_in.keys():
				d_out[str(k)] = sanitize_json(d_in[k], depth + 1)
			return d_out
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			var a_out: Array = []
			for elem in val:
				a_out.append(sanitize_json(elem, depth + 1))
			return a_out
		TYPE_OBJECT:
			if val == null:
				return null
			var obj: Object = val as Object
			if obj.has_method("to_dict"):
				return sanitize_json(obj.call("to_dict"), depth + 1)
			return str(obj)
		_:
			return str(val)


static func _summarize_query_result(method: String, data: Variant) -> String:
	if data is Dictionary:
		var d: Dictionary = data as Dictionary
		var keys: Array = d.keys()
		var preview_keys: PackedStringArray = PackedStringArray()
		for k in keys.slice(0, 8):
			var v: Variant = d[k]
			if v is Dictionary:
				preview_keys.append("%s={%d}" % [str(k), (v as Dictionary).size()])
			elif v is Array:
				preview_keys.append("%s=[%d]" % [str(k), (v as Array).size()])
			else:
				preview_keys.append("%s=%s" % [str(k), str(v)])
		var suffix: String = " ..." if keys.size() > 8 else ""
		return "GameQuery.%s (%d keys): %s%s" % [method, keys.size(), ", ".join(preview_keys), suffix]
	if data is Array:
		return "GameQuery.%s (%d items)" % [method, (data as Array).size()]
	return "GameQuery.%s = %s" % [method, str(data)]
