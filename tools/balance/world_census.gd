extends SceneTree
## Generates a world and ticks it forward, printing the headcount by realm, the time taken and,
## at the end, each gate's arrivals after the burn-in years. Measures the world targets in
## canh-gioi.md (Formulas C2, AC-CG-69).
##
##   Godot_console.exe --headless --path . -s res://tools/balance/world_census.gd -- \
##       [--seed 101] [--size 5000] [--years 2000] [--every 500] [--burn 500]
##       [--world continent|random] [--edges 0] [--ratings off|on] [--out path] [--json | --tsv]
## The world is the authored continent (WorldBuilder) unless --world random asks for the old generator.


func _init() -> void:
	var cfg: Dictionary = parse_args(OS.get_cmdline_user_args())
	var gd: GameData = GameData.load_from(str(cfg.data_dir))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		quit(1)
		return
	if int(cfg.size) <= 0:
		cfg["size"] = maxi(1, int(gd.world_gen().people.world_cultivators))
	apply_overrides(gd, cfg)
	gd.setup(gd.registry)
	gd.freeze()
	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var quiet_prose: bool = bool(cfg.json) or bool(cfg.tsv)
	var result: Dictionary = run_probe(gd, tree, cfg, not quiet_prose)
	var text_out: String = ""
	if bool(cfg.json):
		text_out = format_json(result)
		print(text_out)
	elif bool(cfg.tsv):
		text_out = format_tsv(result)
		print(text_out)
	var out_path: String = str(cfg.out_path)
	if out_path != "":
		var payload: String = text_out if text_out != "" else "\n".join(format_text_lines(result)) + "\n"
		var wr: Dictionary = write_output(out_path, payload)
		if not bool(wr.ok):
			printerr("ERROR: failed to write --out '%s': %s" % [out_path, str(wr.error)])
	quit(0)


## Parses CLI arguments safely with standardized defaults and zero-division guards.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var raw_seed: String = _arg(args, "--seed", "101")
	var raw_years: String = _arg(args, "--years", "200")
	var raw_every: String = _arg(args, "--every", "50")
	var raw_burn: String = _arg(args, "--burn", "500")
	var raw_size: String = _arg(args, "--size", "0")
	var raw_edges: String = _arg(args, "--edges", "0")
	var raw_ratings: String = _arg(args, "--ratings", "off").to_lower()
	return {
		"seed": int(raw_seed) if raw_seed.is_valid_int() else 101,
		"years": maxi(0, int(raw_years) if raw_years.is_valid_int() else 200),
		"every": maxi(1, int(raw_every) if raw_every.is_valid_int() else 50),
		"burn": maxi(0, int(raw_burn) if raw_burn.is_valid_int() else 500),
		"size": maxi(0, int(raw_size) if raw_size.is_valid_int() else 0),
		"world": _arg(args, "--world", "continent"),
		"edges": maxi(0, int(raw_edges) if raw_edges.is_valid_int() else 0),
		"ratings_on": raw_ratings == "on" or raw_ratings == "true",
		"out_path": _arg(args, "--out", ""),
		"json": args.has("--json"),
		"tsv": args.has("--tsv"),
		"data_dir": _arg(args, "--data-dir", GameData.DEFAULT_DIR),
	}


## Applies pre-freeze in-memory overrides to [param gd].
static func apply_overrides(gd: GameData, cfg: Dictionary) -> void:
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = bool(cfg.get("ratings_on", false))
	var size: int = int(cfg.get("size", 0))
	if size <= 0:
		size = maxi(1, int(gd.world_gen().people.world_cultivators))
	gd.world_gen().people.world_cultivators = size
	gd.world_gen().people.world_cultivators_min = mini(int(gd.world_gen().people.world_cultivators_min), size)


## Wires [WorldTicker] with [EventEngine] (and optional [RatingService]) matching GameSession._wire() (AC-BH-24).
static func wire_ticker(gd: GameData, db: WorldDB, tree: DaoDoTree, ratings_on: bool = false) -> WorldTicker:
	var items := ItemFactory.new(gd)
	var builds := BuildGenerator.new(gd, tree, db)
	var ticker := WorldTicker.new(gd, db, builds)
	var ratings: RatingService = null
	if ratings_on:
		ratings = RatingService.new(gd, db)
		ratings.sheet_fn = builds.sheet_of
		ticker.ratings = ratings
	var templates := EventTemplateSource.new(gd, db, builds)
	var validator := EventValidator.new(gd, db, builds)
	var resolver := EventResolver.new(gd, db, builds, items)
	resolver.ratings = ratings
	var engine := EventEngine.new(gd, db, builds, templates, validator, resolver)
	engine.ratings = ratings
	ticker.event_engine = engine
	return ticker


## Creates missing parent directories for [param out_path] (supports res://, user://, and OS paths).
static func ensure_parent_dir(out_path: String) -> int:
	var dir_path: String = out_path.get_base_dir()
	if dir_path == "" or dir_path == "." or dir_path == "res://" or dir_path == "user://":
		return OK
	return DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))


## Writes [param content] to [param out_path] after ensuring parent directories exist.
static func write_output(out_path: String, content: String) -> Dictionary:
	var dir_err: int = ensure_parent_dir(out_path)
	if dir_err != OK:
		return {"ok": false, "error": "make_dir_recursive_absolute returned %d" % dir_err}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "FileAccess.open returned %d" % FileAccess.get_open_error()}
	f.store_string(content)
	f.close()
	return {"ok": true, "error": ""}


## Runs either edge-histogram mode (--edges > 0) or the full census loop.
static func run_probe(gd: GameData, tree: DaoDoTree, cfg: Dictionary, emit_prose: bool = true) -> Dictionary:
	var seed_v: int = int(cfg.get("seed", 101))
	var years: int = maxi(0, int(cfg.get("years", 200)))
	var every: int = maxi(1, int(cfg.get("every", 50)))
	var burn: int = maxi(0, int(cfg.get("burn", 500)))
	var world_mode: String = str(cfg.get("world", "continent"))
	var edges: int = maxi(0, int(cfg.get("edges", 0)))
	var ratings_on: bool = bool(cfg.get("ratings_on", false))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var t0: int = Time.get_ticks_msec()
	var db: WorldDB
	var build_errors: Array = []
	if world_mode == "random":
		db = WorldGenerator.new(gd, tree).generate(rng)
	else:
		var b := WorldBuilder.new(gd, tree)
		db = b.generate(rng, str(seed_v))
		if not b.errors.is_empty():
			build_errors = b.errors.duplicate()
			if emit_prose:
				print("build errors: ", b.errors)
	var gen_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
	if emit_prose:
		print("generated in %.1f s" % gen_s)
	var c0: Dictionary = census_counts(gd, db, 0)
	if emit_prose:
		print("year 0: %d cultivators, by realm %s" % [int(c0.total), str(c0.counts)])
	var ticker: WorldTicker = wire_ticker(gd, db, tree, ratings_on)

	if edges > 0:
		var bins: Array = edge_histogram(gd, ticker, db, rng, edges)
		if emit_prose:
			for entry in bins:
				print("EDGE %d %d" % [int(entry.bin), int(entry.count)])
		return {
			"probe": "world_census_edges",
			"seed": seed_v,
			"world": world_mode,
			"edges": edges,
			"generated_s": gen_s,
			"event_engine_wired": ticker.event_engine != null,
			"bins": bins,
		}

	var gates: int = maxi(0, gd.realms().size() - 1)
	var seen: Dictionary = {}
	var stats: Dictionary = {"arrivals": _zeros(gates), "fated": _zeros(gates), "p": _zeros(gates)}
	var snapshots: Array = [c0]
	var tick_ms: float = 0.0
	var ticked_seasons: int = 0
	for y in range(1, years + 1):
		for s in spy:
			# Time ONLY ticker.tick(); exclude note_fates() overhead from ms_per_season (AC-BH-23).
			var t_tick: int = Time.get_ticks_msec()
			ticker.tick(rng, y, s)
			tick_ms += float(Time.get_ticks_msec() - t_tick)
			ticked_seasons += 1
			note_fates(gd, db, seen, stats, y > burn)
		if y % every == 0:
			var ms: float = tick_ms / float(maxi(ticked_seasons, 1))
			var cy: Dictionary = census_counts(gd, db, y)
			cy["ms_per_season"] = ms
			snapshots.append(cy)
			if emit_prose:
				print("%.1f ms per season" % ms)
				print("year %d: %d cultivators, by realm %s" % [y, int(cy.total), str(cy.counts)])
	var arrivals_out: Array = []
	for g in gates:
		var arr_n: int = int(stats.arrivals[g])
		var n: float = maxf(float(arr_n), 1.0)
		var f_share: float = float(stats.fated[g]) / n
		var mean_p: float = float(stats.p[g]) / n
		arrivals_out.append({
			"gate": g,
			"arrivals": arr_n,
			"fated": int(stats.fated[g]),
			"fated_share": f_share,
			"mean_p_step": mean_p,
		})
		if emit_prose:
			print("ARRIVAL gate %d: %d arrivals, fated share %.4f, mean p_step %.4f" % [g, arr_n, f_share, mean_p])
	return {
		"probe": "world_census",
		"seed": seed_v,
		"world": world_mode,
		"size": int(gd.world_gen().people.world_cultivators),
		"years": years,
		"every": every,
		"burn": burn,
		"seasons_per_year": spy,
		"ratings": ratings_on,
		"event_engine_wired": ticker.event_engine != null,
		"build_errors": build_errors,
		"generated_s": gen_s,
		"ms_per_season": tick_ms / float(maxi(ticked_seasons, 1)),
		"snapshots": snapshots,
		"arrivals": arrivals_out,
	}


## Counts this tick's fate rolls across living NPCs, passing [param db] to npc_step_chance (PE-B04 / AC-BH-23).
static func note_fates(gd: GameData, db: WorldDB, seen: Dictionary, stats: Dictionary, counting: bool) -> void:
	for p in db.living():
		if not bool(p.get("alive", false)):
			continue
		var realm: int = int(p.get("bt_fate", {}).get("realm", -1))
		if realm < 0 or int(seen.get(p.id, -1)) == realm:
			continue
		seen[p.id] = realm
		if counting and realm < stats.arrivals.size():
			var at_gate: Dictionary = p.duplicate()
			at_gate["realm_index"] = realm
			stats.arrivals[realm] += 1.0
			stats.fated[realm] += 1.0 if bool(p.bt_fate.ok) else 0.0
			stats.p[realm] += ProgressionEdges.npc_step_chance(at_gate, gd, db).total


## Spawns [param n] new cultivators and returns sorted [{bin, count}] edge-score histogram entries.
static func edge_histogram(gd: GameData, ticker: WorldTicker, db: WorldDB, rng: RandomNumberGenerator, n: int) -> Array:
	var known: Dictionary = {}
	for p in db.all("people"):
		known[p.id] = true
	for i in n:
		ticker.new_cultivator(rng)
	var hist: Dictionary = {}
	for p in db.all("people"):
		if not known.has(p.id):
			var k: int = roundi(ProgressionEdges.npc_edge_score(p, gd).total * 100.0)
			hist[k] = int(hist.get(k, 0)) + 1
	var keys: Array = hist.keys()
	keys.sort()
	var out: Array = []
	for k in keys:
		out.append({"bin": int(k), "count": int(hist[k])})
	return out


## Returns living non-beast realm counts at [param year].
static func census_counts(gd: GameData, db: WorldDB, year: int) -> Dictionary:
	var counts: Array = []
	counts.resize(gd.realms().size())
	counts.fill(0)
	var total: int = 0
	for p in db.living():
		if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)):
			counts[clampi(int(p.get("realm_index", 0)), 0, counts.size() - 1)] += 1
			total += 1
	return {"year": year, "total": total, "counts": counts}


static func format_text_lines(result: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	if str(result.get("probe", "")) == "world_census_edges":
		for entry in result.get("bins", []):
			lines.append("EDGE %d %d" % [int(entry.bin), int(entry.count)])
		return lines
	lines.append("generated in %.1f s" % float(result.get("generated_s", 0.0)))
	for snap in result.get("snapshots", []):
		if int(snap.year) > 0:
			lines.append("%.1f ms per season" % float(snap.get("ms_per_season", 0.0)))
		lines.append("year %d: %d cultivators, by realm %s" % [int(snap.year), int(snap.total), str(snap.counts)])
	for a in result.get("arrivals", []):
		lines.append("ARRIVAL gate %d: %d arrivals, fated share %.4f, mean p_step %.4f" % [
			int(a.gate), int(a.arrivals), float(a.fated_share), float(a.mean_p_step)
		])
	return lines


## Formats [param result] as compact valid JSON.
static func format_json(result: Dictionary) -> String:
	return JSON.stringify(result)


## Formats [param result] as TSV (edge bins in --edges mode, arrival table in census mode).
static func format_tsv(result: Dictionary) -> String:
	var rows: PackedStringArray = PackedStringArray()
	if str(result.get("probe", "")) == "world_census_edges":
		rows.append("bin\tcount")
		for entry in result.get("bins", []):
			rows.append("%d\t%d" % [int(entry.bin), int(entry.count)])
		return "\n".join(rows)
	rows.append("seed\tgate\tarrivals\tfated\tfated_share\tmean_p_step")
	var seed_v: int = int(result.get("seed", 0))
	for a in result.get("arrivals", []):
		rows.append("%d\t%d\t%d\t%d\t%.6f\t%.6f" % [
			seed_v, int(a.gate), int(a.arrivals), int(a.fated), float(a.fated_share), float(a.mean_p_step)
		])
	return "\n".join(rows)


static func _zeros(n: int) -> Array:
	var out: Array = []
	out.resize(n)
	out.fill(0.0)
	return out


static func _arg(args: PackedStringArray, flag: String, default: String) -> String:
	var i: int = args.find(flag)
	if i >= 0 and i + 1 < args.size():
		var v: String = str(args[i + 1])
		if v != "" and not v.begins_with("--"):
			return v
	return default
