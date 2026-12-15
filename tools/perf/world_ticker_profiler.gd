extends RefCounted
## Pure RefCounted helper for the repeatable 5,000+ cultivator seasonal WorldTicker profiler
## (ADR-0014 Milestone 0 Track 2 & release-export verification).
##
## Shared identically between:
##   1. Editor/debug CLI (`tools/perf/world_ticker_profile.gd` via `-s`)
##   2. Exported release template (`AppBootstrap` via `-- --world-ticker-profile`)
##
## Usage (release export):
##   TenThousandDaos.console.exe --headless -- --world-ticker-profile \
##       --seed 101 --seasons 24 --world 5000 [--ratings off|on] [--warmup 0] [--determinism] [--json]

const STEP_KEYS: PackedStringArray = [
	"S1",
	"S2_spring",
	"S2_people",
	"S3_sects",
	"S4_admission",
	"S4b_beasts",
	"S5_duels",
	"S6_map_prod",
	"S6_provinces",
	"S6_abode",
	"S6_beasts",
	"S6_map_change",
	"S7_economy",
	"S7_money",
	"S8_interact_events",
	"S8.3_agency",
	"S8_natal_sync",
	"S8b_ties",
	"S9_traits",
	"S10_news",
	"S11_prune",
	"TOTAL",
]

const S8_3_BREAKDOWN_KEYS: PackedStringArray = [
	"eval_ms",
	"travel_ms",
	"coloc_ms",
	"arcs_ms",
	"total_s8_3_ms",
]

const GROUP_KEYS: Dictionary = {
	"S6_TOTAL": ["S6_map_prod", "S6_provinces", "S6_abode", "S6_beasts", "S6_map_change"],
	"S7_TOTAL": ["S7_economy", "S7_money"],
}


## Executes the full WorldTicker profiling CLI from [param args] (typically [method OS.get_cmdline_user_args]).
## Prints either JSON (`--json`) or a human-readable ADR-0014 report and returns a process exit code (`0` = OK, `1` = data error).
static func run_from_args(args: PackedStringArray) -> int:
	var cfg: Dictionary = parse_args(args)
	var gd: GameData = GameData.load_from(str(cfg.data_dir))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		return 1
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = bool(cfg.ratings_on)
	var world_size: int = maxi(1, int(cfg.world))
	gd.world_gen().people.world_cultivators = world_size
	gd.world_gen().people.world_cultivators_min = world_size
	gd.setup(gd.registry)
	gd.freeze()

	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var res: Dictionary = run_profile(gd, tree, cfg)

	if bool(cfg.check_determinism):
		var det_cfg: Dictionary = cfg.duplicate()
		det_cfg["seasons"] = mini(int(cfg.seasons), 8)
		det_cfg["warmup"] = 0
		var r1: Dictionary = run_profile(gd, tree, det_cfg)
		var r2: Dictionary = run_profile(gd, tree, det_cfg)
		res["determinism"] = {
			"seasons": int(det_cfg.seasons),
			"hash_run1": str(r1.state_hash),
			"hash_run2": str(r2.state_hash),
			"match": str(r1.state_hash) == str(r2.state_hash) and r1.scale_end == r2.scale_end,
		}

	if bool(cfg.json):
		print(JSON.stringify(res))
	else:
		print_report(res)
	return 0


## Parses profiler user arguments (`--seed`, `--seasons`, `--world`, `--warmup`, `--ratings`, `--determinism`, `--json`, `--data-dir`).
static func parse_args(args: PackedStringArray) -> Dictionary:
	var raw_seed: String = _arg(args, "--seed", "101")
	var raw_seasons: String = _arg(args, "--seasons", "24")
	var raw_world: String = _arg(args, "--world", "5000")
	var raw_warmup: String = _arg(args, "--warmup", "0")
	var raw_ratings: String = _arg(args, "--ratings", "off").to_lower()
	return {
		"seed": int(raw_seed) if raw_seed.is_valid_int() else 101,
		"seasons": maxi(1, int(raw_seasons) if raw_seasons.is_valid_int() else 24),
		"world": maxi(1, int(raw_world) if raw_world.is_valid_int() else 5000),
		"warmup": maxi(0, int(raw_warmup) if raw_warmup.is_valid_int() else 0),
		"ratings_on": raw_ratings == "on" or raw_ratings == "true",
		"check_determinism": args.has("--determinism"),
		"json": args.has("--json"),
		"data_dir": _arg(args, "--data-dir", GameData.DEFAULT_DIR),
	}


## Runs a single seeded WorldBuilder + WorldTicker profiling pass and returns structured timing, scale, digest, and ADR-0014 budget results.
static func run_profile(gd: GameData, tree: DaoDoTree, cfg: Dictionary) -> Dictionary:
	var seed_v: int = int(cfg.seed)
	var seasons: int = int(cfg.seasons)
	var warmup: int = int(cfg.warmup)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var t_gen0: int = Time.get_ticks_usec()
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, str(seed_v))
	var gen_ms: float = float(Time.get_ticks_usec() - t_gen0) / 1000.0
	var year: int = builder.current_year
	var season: int = 0
	var ticker: WorldTicker = _wire_ticker(gd, db, tree, bool(cfg.ratings_on))

	var scale_start: Dictionary = _scale_snapshot(db)

	for _w in warmup:
		ticker.tick(rng, year, season)
		season += 1
		if season >= spy:
			season = 0
			year += 1

	var samples: Dictionary = {}
	for k in STEP_KEYS:
		samples[k] = []
	for gk in GROUP_KEYS:
		samples[gk] = []
	var s8_3_samples: Dictionary = {}
	for bk in S8_3_BREAKDOWN_KEYS:
		s8_3_samples[bk] = []

	var news_total: int = 0
	for _i in seasons:
		var prof: Dictionary = {}
		ticker.profile_us = prof
		var t0: int = Time.get_ticks_usec()
		var news: Array = ticker.tick(rng, year, season)
		var wall_us: int = Time.get_ticks_usec() - t0
		ticker.profile_us = null
		news_total += news.size()
		if not prof.has("TOTAL"):
			prof["TOTAL"] = wall_us
		var s8_3_t: Dictionary = _extract_s8_3_timing_ms(ticker, prof)
		for bk in S8_3_BREAKDOWN_KEYS:
			(s8_3_samples[bk] as Array).append(float(s8_3_t.get(bk, 0.0)))
		for k in STEP_KEYS:
			if k == "S8.3_agency":
				(samples[k] as Array).append(float(s8_3_t.get("total_s8_3_ms", 0.0)))
			else:
				(samples[k] as Array).append(float(int(prof.get(k, 0))) / 1000.0)
		for gk in GROUP_KEYS:
			var gsum: int = 0
			for sub_k in GROUP_KEYS[gk]:
				gsum += int(prof.get(sub_k, 0))
			(samples[gk] as Array).append(float(gsum) / 1000.0)
		season += 1
		if season >= spy:
			season = 0
			year += 1

	var scale_end: Dictionary = _scale_snapshot(db)
	var stats: Dictionary = {}
	for k in samples:
		stats[k] = _compute_stats(samples[k])
	var s8_3_stats: Dictionary = {}
	for bk in S8_3_BREAKDOWN_KEYS:
		s8_3_stats[bk] = _compute_stats(s8_3_samples[bk])
	var s8_3_breakdown: Dictionary = {
		"eval_ms": float(s8_3_stats["eval_ms"].get("mean", 0.0)),
		"travel_ms": float(s8_3_stats["travel_ms"].get("mean", 0.0)),
		"coloc_ms": float(s8_3_stats["coloc_ms"].get("mean", 0.0)),
		"arcs_ms": float(s8_3_stats["arcs_ms"].get("mean", 0.0)),
		"total_s8_3_ms": float(s8_3_stats["total_s8_3_ms"].get("mean", 0.0)),
		"stats": s8_3_stats,
	}

	var state_hash: String = _world_digest(db, news_total)
	var budgets: Dictionary = _eval_budgets(stats)
	return {
		"godot_version": Engine.get_version_info().get("string", ""),
		"build_kind": _build_kind(),
		"backend": _backend_kind(),
		"seed": seed_v,
		"world_target": int(cfg.world),
		"seasons": seasons,
		"warmup": warmup,
		"ratings_on": bool(cfg.ratings_on),
		"event_engine_wired": ticker.event_engine != null,
		"worldgen_ms": snappedf(gen_ms, 0.01),
		"scale_start": scale_start,
		"scale_end": scale_end,
		"news_total": news_total,
		"state_hash": state_hash,
		"stats": stats,
		"s8_3_agency": s8_3_breakdown,
		"budgets": budgets,
	}


## Prints a human-readable ADR-0014 seasonal timing table and budget check summary to stdout.
static func print_report(res: Dictionary) -> void:
	print("=== WorldTicker Seasonal Profile (ADR-0014) ===")
	print("Godot: %s (%s) | backend=%s | seed=%d | seasons=%d (warmup=%d) | world=%d | ratings=%s | event_engine=%s" % [
		str(res.godot_version), str(res.get("build_kind", "unknown")), str(res.get("backend", "unknown")),
		int(res.seed), int(res.seasons), int(res.warmup), int(res.world_target),
		str(res.ratings_on), str(res.event_engine_wired)
	])
	print("Worldgen: %.1f ms | State hash: %s | News logged: %d" % [
		float(res.worldgen_ms), str(res.state_hash), int(res.news_total)
	])
	var se: Dictionary = res.scale_end
	print("World Scale (end): living=%d (cultivators=%d, beasts=%d) | people_total=%d | items=%d | provinces=%d | places=%d | sects=%d | ties=%d | events=%d" % [
		int(se.living), int(se.living_cultivators), int(se.living_beasts), int(se.people_total),
		int(se.items), int(se.provinces), int(se.places), int(se.sects), int(se.ties), int(se.events)
	])
	print("")
	print("%-20s %9s %9s %9s %9s %9s %9s" % ["Step", "Mean(ms)", "p50(ms)", "p95(ms)", "p99(ms)", "Min(ms)", "Max(ms)"])
	print("-".repeat(80))
	var order: Array = []
	for k in STEP_KEYS:
		order.append(k)
	order.insert(order.find("S6_map_change") + 1, "S6_TOTAL")
	order.insert(order.find("S7_money") + 1, "S7_TOTAL")
	for k in order:
		var st: Dictionary = res.stats.get(k, {})
		print("%-20s %9.3f %9.3f %9.3f %9.3f %9.3f %9.3f" % [
			str(k),
			float(st.get("mean", 0.0)),
			float(st.get("p50", 0.0)),
			float(st.get("p95", 0.0)),
			float(st.get("p99", 0.0)),
			float(st.get("min", 0.0)),
			float(st.get("max", 0.0)),
		])
	var s8_3: Dictionary = res.get("s8_3_agency", {})
	var s8_3_st: Dictionary = s8_3.get("stats", {})
	var natal_st: Dictionary = res.stats.get("S8_natal_sync", {})
	print("")
	print("S8.3 Agency Breakdown (backend=%s | build=%s | ratings=%s | S8_natal_sync mean=%.3f ms):" % [
		str(res.get("backend", "unknown")), str(res.get("build_kind", "unknown")),
		str(res.ratings_on), float(natal_st.get("mean", 0.0)),
	])
	print("%-20s %9s %9s %9s %9s %9s %9s" % ["Sub-Step", "Mean(ms)", "p50(ms)", "p95(ms)", "p99(ms)", "Min(ms)", "Max(ms)"])
	print("-".repeat(80))
	for bk in S8_3_BREAKDOWN_KEYS:
		var bst: Dictionary = s8_3_st.get(bk, {})
		print("%-20s %9.3f %9.3f %9.3f %9.3f %9.3f %9.3f" % [
			str(bk),
			float(bst.get("mean", 0.0)),
			float(bst.get("p50", 0.0)),
			float(bst.get("p95", 0.0)),
			float(bst.get("p99", 0.0)),
			float(bst.get("min", 0.0)),
			float(bst.get("max", 0.0)),
		])
	print("")
	print("ADR-0014 Budget Checks:")
	var all_pass: bool = true
	for bk in res.budgets:
		var ok: bool = bool(res.budgets[bk])
		if not ok:
			all_pass = false
		print("  %-26s : %s" % [str(bk), "PASS" if ok else "FAIL"])
	print("OVERALL ADR-0014 GATE: %s" % ("PASS" if all_pass else "FAIL"))
	if res.has("determinism"):
		var det: Dictionary = res.determinism
		print("Determinism (%d seasons): %s (run1=%s, run2=%s)" % [
			int(det.seasons), "PASS" if bool(det.match) else "FAIL", str(det.hash_run1), str(det.hash_run2)
		])


static func _build_kind() -> String:
	if OS.has_feature("template"):
		return "release_template" if OS.has_feature("release") else "debug_template"
	return "editor_debug"


static func _backend_kind() -> String:
	return "native" if WorldSimBackend.is_native_available() else "gdscript_oracle"


static func _extract_s8_3_timing_ms(ticker: WorldTicker, prof: Dictionary) -> Dictionary:
	var raw_v: Variant = ticker.get("last_s8_3_timing") if ticker != null else null
	var td: Dictionary = raw_v as Dictionary if raw_v is Dictionary else {}
	var eval_ms: float = _read_ms_field(td, prof, "eval_ms", "eval_us", "S8.3_eval")
	var travel_ms: float = _read_ms_field(td, prof, "travel_ms", "travel_us", "S8.3_travel")
	var coloc_ms: float = _read_ms_field(td, prof, "coloc_ms", "coloc_us", "S8.3_coloc")
	var arcs_ms: float = _read_ms_field(td, prof, "arcs_ms", "arcs_us", "S8.3_arcs")
	var total_ms: float = _read_ms_field(td, prof, "total_s8_3_ms", "total_s8_3_us", "S8.3_agency")
	if total_ms <= 0.0 and (eval_ms > 0.0 or travel_ms > 0.0 or coloc_ms > 0.0 or arcs_ms > 0.0):
		total_ms = eval_ms + travel_ms + coloc_ms + arcs_ms
	return {
		"eval_ms": eval_ms,
		"travel_ms": travel_ms,
		"coloc_ms": coloc_ms,
		"arcs_ms": arcs_ms,
		"total_s8_3_ms": total_ms,
	}


static func _read_ms_field(td: Dictionary, prof: Dictionary, ms_key: String, us_key: String, prof_key: String) -> float:
	if td.has(ms_key):
		return maxf(0.0, float(td.get(ms_key, 0.0)))
	if td.has(us_key):
		return maxf(0.0, float(td.get(us_key, 0.0)) / 1000.0)
	if prof.has(prof_key):
		return maxf(0.0, float(int(prof.get(prof_key, 0))) / 1000.0)
	return 0.0


static func _wire_ticker(gd: GameData, db: WorldDB, tree: DaoDoTree, ratings_on: bool) -> WorldTicker:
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


static func _scale_snapshot(db: WorldDB) -> Dictionary:
	var living_all: Array = db.living()
	var living_cult: int = 0
	var living_beasts: int = 0
	for p in living_all:
		if bool(p.get("is_beast", false)):
			living_beasts += 1
		else:
			living_cult += 1
	return {
		"living": living_all.size(),
		"living_cultivators": living_cult,
		"living_beasts": living_beasts,
		"people_total": db.count("people"),
		"items": db.count("items"),
		"provinces": db.count("provinces"),
		"places": db.count("places"),
		"sects": db.count("sects"),
		"ties": db.count("ties"),
		"events": db.count("events"),
	}


static func _world_digest(db: WorldDB, news_total: int) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append("news=%d" % news_total)
	parts.append("people=%d" % db.count("people"))
	parts.append("items=%d" % db.count("items"))
	parts.append("ties=%d" % db.count("ties"))
	parts.append("events=%d" % db.count("events"))
	var living: Array = db.living()
	parts.append("living=%d" % living.size())
	var sum_age: float = 0.0
	var sum_stage: int = 0
	var sum_realm: int = 0
	var sum_lt: float = 0.0
	for p in living:
		sum_age += float(p.get("age", 0.0))
		sum_stage += int(p.get("stage", 0))
		sum_realm += int(p.get("realm_index", 0))
		sum_lt += float(p.get("linh_thach", 0.0))
	parts.append("age=%.2f" % sum_age)
	parts.append("stage=%d" % sum_stage)
	parts.append("realm=%d" % sum_realm)
	parts.append("lt=%.2f" % sum_lt)
	var events: Array = db.all("events")
	var last_ev: String = str(events[-1].get("id", "")) if not events.is_empty() else ""
	parts.append("last_ev=%s" % last_ev)
	return str(RngUtils.stable_hash("|".join(parts)))


static func _compute_stats(vals: Array) -> Dictionary:
	if vals.is_empty():
		return {"mean": 0.0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "min": 0.0, "max": 0.0}
	var sorted: Array = vals.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var sum: float = 0.0
	for v in sorted:
		sum += float(v)
	return {
		"mean": snappedf(sum / float(n), 0.001),
		"p50": snappedf(_percentile(sorted, 0.50), 0.001),
		"p95": snappedf(_percentile(sorted, 0.95), 0.001),
		"p99": snappedf(_percentile(sorted, 0.99), 0.001),
		"min": snappedf(float(sorted[0]), 0.001),
		"max": snappedf(float(sorted[n - 1]), 0.001),
	}


static func _percentile(sorted: Array, q: float) -> float:
	var n: int = sorted.size()
	if n == 0:
		return 0.0
	if n == 1:
		return float(sorted[0])
	var pos: float = clampf(q, 0.0, 1.0) * float(n - 1)
	var lo: int = int(floor(pos))
	var hi: int = mini(lo + 1, n - 1)
	var frac: float = pos - float(lo)
	return lerpf(float(sorted[lo]), float(sorted[hi]), frac)


static func _eval_budgets(stats: Dictionary) -> Dictionary:
	var tot: Dictionary = stats.get("TOTAL", {})
	var s3: Dictionary = stats.get("S3_sects", {})
	var s6: Dictionary = stats.get("S6_TOTAL", {})
	var s6p: Dictionary = stats.get("S6_provinces", {})
	var s7: Dictionary = stats.get("S7_TOTAL", {})
	var s8_3: Dictionary = stats.get("S8.3_agency", {})
	var s8b: Dictionary = stats.get("S8b_ties", {})
	var s9: Dictionary = stats.get("S9_traits", {})
	return {
		"TOTAL_mean_le_150": float(tot.get("mean", 9999.0)) <= 150.0,
		"TOTAL_p99_le_250": float(tot.get("p99", 9999.0)) <= 250.0,
		"S3_mean_le_8": float(s3.get("mean", 9999.0)) <= 8.0,
		"S3_p99_le_15": float(s3.get("p99", 9999.0)) <= 15.0,
		"S6_mean_le_20": float(s6.get("mean", 9999.0)) <= 20.0,
		"S6_p95_le_50": float(s6.get("p95", 9999.0)) <= 50.0,
		"S6_provinces_mean_le_5": float(s6p.get("mean", 9999.0)) <= 5.0,
		# Reconciled post-M2/M3/Great-Projects/Compact-Dues S7 sub-budget (ADR-0014 2026-12-04 Addendum):
		# S7_economy (~5.0-6.2 ms) + WorldMoney (~8.8-10.0 ms) + MarketAuctions (~11.4 ms) = ~25.4-27.7 ms mean.
		"S7_mean_le_32": float(s7.get("mean", 9999.0)) <= 32.0,
		"S8_3_agency_mean_le_15": float(s8_3.get("mean", 0.0)) <= 15.0,
		"S8b_p95_le_7": float(s8b.get("p95", 9999.0)) <= 7.0,
		"S9_p50_le_2": float(s9.get("p50", 9999.0)) <= 2.0,
		"S9_p99_le_5": float(s9.get("p99", 9999.0)) <= 5.0,
	}


static func _arg(args: PackedStringArray, flag: String, default: String) -> String:
	var prefix: String = flag + "="
	for raw in args:
		var s: String = str(raw)
		if s.begins_with(prefix):
			var eq_v: String = s.trim_prefix(prefix)
			if eq_v != "":
				return eq_v
	var i: int = args.find(flag)
	if i >= 0 and i + 1 < args.size():
		var v: String = str(args[i + 1])
		if v != "" and not v.begins_with("--"):
			return v
	return default
