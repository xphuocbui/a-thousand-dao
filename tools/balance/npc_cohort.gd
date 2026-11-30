extends SceneTree
## Balance probe for NPC progression: creates cohorts of NPCs at Luyện Khí tầng 1, age 16,
## runs the real world tick with the intake off until they die, and prints how many made each
## breakthrough. Targets: canh-gioi.md AC-CG-54 (all edges at e = 1 reach each gate's max).
## Observations only (always exits 0 on valid runs).
##
##   Godot_console.exe --headless --path . -s res://tools/balance/npc_cohort.gd -- \
##       [--size 300] [--seed 7] [--ratings off|on] [--max-seasons 4000] [--json | --tsv]

const DEFAULT_SIZE := 300
const DEFAULT_SEED := 7
const DEFAULT_MAX_SEASONS := 4000


func _init() -> void:
	var cfg: Dictionary = parse_args(OS.get_cmdline_user_args())
	var gd := GameData.load_from(str(cfg.data_dir))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		quit(1)
		return
	apply_overrides(gd, cfg)
	gd.setup(gd.registry)
	gd.freeze()
	var tree := DaoDoTree.load_map(gd)
	var result: Dictionary = run_cohorts(gd, tree, cfg)
	if bool(cfg.json):
		print(format_json(result))
	elif bool(cfg.tsv):
		print(format_tsv(result))
	else:
		for line in format_text_lines(result):
			print(line)
	quit(0)


## Parses CLI flags from [param args] with safe defaults and bounds.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var raw_size: String = _arg(args, "--size", str(DEFAULT_SIZE))
	var raw_seed: String = _arg(args, "--seed", str(DEFAULT_SEED))
	var raw_max_s: String = _arg(args, "--max-seasons", str(DEFAULT_MAX_SEASONS))
	var raw_ratings: String = _arg(args, "--ratings", "off").to_lower()
	return {
		"size": maxi(1, int(raw_size) if raw_size.is_valid_int() else DEFAULT_SIZE),
		"seed": int(raw_seed) if raw_seed.is_valid_int() else DEFAULT_SEED,
		"max_seasons": maxi(1, int(raw_max_s) if raw_max_s.is_valid_int() else DEFAULT_MAX_SEASONS),
		"ratings_on": raw_ratings == "on" or raw_ratings == "true",
		"json": args.has("--json"),
		"tsv": args.has("--tsv"),
		"data_dir": _arg(args, "--data-dir", GameData.DEFAULT_DIR),
	}


## Applies pre-freeze in-memory overrides to [param gd] (intake off, ratings per CLI).
static func apply_overrides(gd: GameData, cfg: Dictionary) -> void:
	gd.world_gen().people.world_cultivators = 0
	gd.world_gen().people.world_cultivators_min = 0
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = bool(cfg.get("ratings_on", false))


## Runs the "no edge" and "all edges" isolated NPC cohorts and shuts down every GameSession cleanly.
## Returns a structured observation dictionary suitable for text, JSON, or TSV formatting.
static func run_cohorts(gd: GameData, tree: DaoDoTree, cfg: Dictionary, shutdown_log: Array = []) -> Dictionary:
	var size: int = maxi(1, int(cfg.get("size", DEFAULT_SIZE)))
	var seed_v: int = int(cfg.get("seed", DEFAULT_SEED))
	var max_seasons: int = maxi(1, int(cfg.get("max_seasons", DEFAULT_MAX_SEASONS)))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var realms_count: int = gd.realms().size()
	var gates_count: int = maxi(0, realms_count - 1)
	var realm_names: Array = []
	for ri in realms_count:
		realm_names.append(str(gd.realm(ri).name))
	var llm := LlmService.new(gd)
	llm.enabled = false
	var cohorts_out: Array = []
	for cohort in ["no edge", "all edges"]:
		var s := GameSession.new(gd, llm, tree)
		s.ratings_background = false
		s.new_game(seed_v, {"mode": "roll", "name": "Probe", "origin": "tan_tu", "edge": false})
		# Only the cohort lives in this world, so the tick measures it alone.
		for p in s.db.all("people"):
			if not p.get("is_player", false):
				p["alive"] = false
		var ids: Array = []
		for i in size:
			var pid: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 0, "age": 16.0, "location_id": s.player.location_id})
			var rec: Dictionary = s.db.get_record("people", pid)
			rec["background"] = ""
			rec["perks"] = []
			rec["sect_rank"] = ""
			if cohort == "all edges":
				rec["background"] = "rich_family"
				rec["perks"] = ["dao_cot"]
				rec["sect_rank"] = "tong_chu"
			ids.append(pid)
		var year: int = s.year
		var seasons: int = 0
		while ids.any(func(id): return bool(s.db.get_record("people", id).get("alive", false))) and seasons < max_seasons:
			s.ticker.tick(s.rng, year, seasons % spy)
			seasons += 1
			if seasons % spy == 0:
				year += 1
		var reached: Array = []
		reached.resize(realms_count)
		reached.fill(0)
		reached[0] = size
		var sum_p_by_gate: Array = []
		sum_p_by_gate.resize(gates_count)
		sum_p_by_gate.fill(0.0)
		for id in ids:
			var r: Dictionary = s.db.get_record("people", id)
			for ri in range(1, realms_count):
				if int(r.get("realm_index", 0)) >= ri:
					reached[ri] = int(reached[ri]) + 1
			for g in gates_count:
				var at_gate: Dictionary = r.duplicate()
				at_gate["realm_index"] = g
				sum_p_by_gate[g] = float(sum_p_by_gate[g]) + ProgressionEdges.npc_step_chance(at_gate, gd, s.db).total
		var mean_p_by_gate: Array = []
		for g in gates_count:
			mean_p_by_gate.append(float(sum_p_by_gate[g]) / float(size))
		var gates_summary: Array = []
		for ri in range(1, realms_count):
			var prev: int = int(reached[ri - 1])
			var cur: int = int(reached[ri])
			gates_summary.append({
				"gate": ri - 1,
				"realm": realm_names[ri],
				"reached": cur,
				"from": prev,
				"rate": float(cur) / maxf(float(prev), 1.0),
				"mean_p": float(mean_p_by_gate[ri - 1]) if ri - 1 < mean_p_by_gate.size() else 0.0,
			})
		s.shutdown()
		shutdown_log.append(cohort)
		cohorts_out.append({
			"cohort": cohort,
			"size": size,
			"seasons": seasons,
			"years": seasons / spy,
			"seasons_per_year": spy,
			"reached": reached,
			"mean_p_by_gate": mean_p_by_gate,
			"gates": gates_summary,
		})
	return {
		"probe": "npc_cohort",
		"seed": seed_v,
		"size": size,
		"ratings": bool(cfg.get("ratings_on", false)),
		"seasons_per_year": spy,
		"cohorts": cohorts_out,
	}


## Formats [param result] into human-readable observation lines (per-gate mean_p + conditional conversion).
static func format_text_lines(result: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for entry in result.get("cohorts", []):
		var parts: PackedStringArray = PackedStringArray()
		var p_parts: PackedStringArray = PackedStringArray()
		for g in entry.get("gates", []):
			parts.append("%s %d/%d = %.0f%%" % [
				str(g.realm), int(g.reached), int(g.from), 100.0 * float(g.rate)
			])
			p_parts.append("%.2f" % float(g.mean_p))
		lines.append("%-10s (mean step chance %s, %d years): %s" % [
			str(entry.cohort), "/".join(p_parts), int(entry.years), " · ".join(parts)
		])
	return lines


## Formats [param result] as compact valid JSON.
static func format_json(result: Dictionary) -> String:
	return JSON.stringify(result)


## Formats [param result] as TSV (one header line + one row per cohort per gate).
static func format_tsv(result: Dictionary) -> String:
	var rows: PackedStringArray = PackedStringArray()
	rows.append("cohort\tseed\tsize\tyears\tgate\trealm\treached\tfrom\trate\tmean_p")
	var seed_v: int = int(result.get("seed", 0))
	for entry in result.get("cohorts", []):
		for g in entry.get("gates", []):
			rows.append("%s\t%d\t%d\t%d\t%d\t%s\t%d\t%d\t%.6f\t%.6f" % [
				str(entry.cohort), seed_v, int(entry.size), int(entry.years),
				int(g.gate), str(g.realm), int(g.reached), int(g.from),
				float(g.rate), float(g.mean_p)
			])
	return "\n".join(rows)


static func _arg(args: PackedStringArray, flag: String, default: String) -> String:
	var i: int = args.find(flag)
	if i != -1 and i + 1 < args.size():
		var val: String = str(args[i + 1])
		if val != "" and not val.begins_with("--"):
			return val
	return default
