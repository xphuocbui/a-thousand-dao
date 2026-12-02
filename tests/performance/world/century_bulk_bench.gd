extends SceneTree
## ADR-0014 century bulk benchmark verifying AC-LW-40, AC-LW-26, AC-LW-16, AC-LW-27, and AC-LW-37..39.
##
## Builds a 5,000-cultivator world, runs N seasons of WorldTicker.tick() (default 400 seasons = 1 century),
## prints a compact progress line every simulated year, and checks:
##   - Total bulk wall time <= 60 s (AC-LW-40)
##   - WorldTicker.tick() mean <= 150 ms and p99 <= 250 ms (AC-LW-26)
##   - Living cultivator floor >= world target every season (AC-LW-27)
##   - Per-season MoneyLedger.season_check().gap max |gap| < 1e-5 (AC-LW-16)
##   - S11 compaction & pruning health: dead stubs vs full dead records, zero broken stubs / stripped payloads,
##     event count growth & zero dangling _event_index refs (AC-LW-37..39)
##   - Optional --replay flag: 20-season twin-seed run asserting bit-identical full WorldDB SHA-256 state hash.
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --quit --path . \
##       -s res://tests/performance/world/century_bulk_bench.gd -- \
##       --seed 101 --seasons 400 --world 5000 --ratings on [--replay] [--json]

const BUDGET_BULK_400_S: float = 60.0
const BUDGET_MEAN_MS: float = 150.0
const BUDGET_P99_MS: float = 250.0
const BUDGET_MONEY_GAP: float = 1e-5

const _STUB_STRIPPED_KEYS: PackedStringArray = [
	"tree_nodes", "techniques", "skills", "diagram", "equipped",
	"equip_slots", "aux_tech", "npc_traits", "linh_can",
]


func _init() -> void:
	var cfg: Dictionary = _parse_args(OS.get_cmdline_user_args())
	var gd: GameData = GameData.load_from(str(cfg.data_dir))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		quit(1)
		return
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = bool(cfg.ratings_on)
	var world_size: int = maxi(1, int(cfg.world))
	gd.world_gen().people.world_cultivators = world_size
	gd.world_gen().people.world_cultivators_min = world_size
	gd.setup(gd.registry)
	gd.freeze()

	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var res: Dictionary = _run_century(gd, tree, cfg)

	if bool(cfg.replay):
		var replay_seasons: int = maxi(1, int(cfg.replay_seasons))
		var r1: Dictionary = _run_replay_pass(gd, tree, int(cfg.seed), replay_seasons, bool(cfg.ratings_on))
		var r2: Dictionary = _run_replay_pass(gd, tree, int(cfg.seed), replay_seasons, bool(cfg.ratings_on))
		var match_ok: bool = str(r1.sha256) == str(r2.sha256) and int(r1.news_total) == int(r2.news_total)
		res["replay"] = {
			"seasons": replay_seasons,
			"sha256_run1": str(r1.sha256),
			"sha256_run2": str(r2.sha256),
			"news_run1": int(r1.news_total),
			"news_run2": int(r2.news_total),
			"match": match_ok,
		}
		res.gates["replay_bit_identical"] = match_ok
		if not match_ok:
			res["overall_pass"] = false

	if bool(cfg.json):
		print(JSON.stringify(res))
	else:
		_print_summary(res)

	quit(0 if bool(res.overall_pass) else 1)


func _run_century(gd: GameData, tree: DaoDoTree, cfg: Dictionary) -> Dictionary:
	var seed_v: int = int(cfg.seed)
	var seasons: int = int(cfg.seasons)
	var world_size: int = int(cfg.world)
	var ratings_on: bool = bool(cfg.ratings_on)
	var quiet_progress: bool = bool(cfg.json)
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var tick_cfg: Dictionary = gd.world_gen().tick
	var retain_full_years: int = int(tick_cfg.get("retain_full_years", 10))
	var news_keep_years: int = int(tick_cfg.get("news_keep_years", 50))

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var t_gen0: int = Time.get_ticks_usec()
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, str(seed_v))
	var worldgen_ms: float = float(Time.get_ticks_usec() - t_gen0) / 1000.0

	var start_year: int = builder.current_year
	var year: int = start_year
	var season: int = 0
	var ticker: WorldTicker = _wire_ticker(gd, db, tree, ratings_on)

	var events_start: int = db.count("events")
	var events_max: int = events_start
	var people_start: int = db.count("people")
	var items_start: int = db.count("items")

	if not quiet_progress:
		print("=== ADR-0014 Century Bulk Benchmark ===")
		print("Godot: %s (%s) | seed=%d | seasons=%d (%.1f yrs) | world=%d | ratings=%s | worldgen=%.1f ms" % [
			str(Engine.get_version_info().get("string", "")), _build_kind(), seed_v, seasons,
			float(seasons) / float(spy), world_size, "on" if ratings_on else "off", worldgen_ms,
		])
		print("Start: people=%d items=%d events=%d | S11 config: retain_full_years=%d news_keep_years=%d" % [
			people_start, items_start, events_start, retain_full_years, news_keep_years,
		])
		print("")

	var tick_ms: Array = []
	tick_ms.resize(seasons)
	var yr_ms: Array = []
	var bulk_tick_us: int = 0
	var min_living_cult: int = 1 << 30
	var min_living_season: int = -1
	var below_floor_seasons: int = 0
	var max_living_cult: int = 0
	var min_living_all: int = 1 << 30
	var max_abs_gap: float = 0.0
	var worst_gap_season: int = -1
	var total_compacted: int = 0
	var total_pruned: int = 0
	var news_total: int = 0
	var last_spring_year: int = -1

	var t_bulk_wall0: int = Time.get_ticks_usec()
	for i in seasons:
		if season == 0:
			last_spring_year = year
		var t0: int = Time.get_ticks_usec()
		var news: Array = ticker.tick(rng, year, season)
		var dt_us: int = Time.get_ticks_usec() - t0
		bulk_tick_us += dt_us
		var dt_ms: float = float(dt_us) / 1000.0
		tick_ms[i] = dt_ms
		yr_ms.append(dt_ms)
		news_total += news.size()
		total_compacted += ticker.last_compacted_people
		total_pruned += ticker.last_pruned_events

		# AC-LW-27: check living cultivator floor every season.
		var living_raw: Array = db.living_raw()
		var lc: int = 0
		var lb: int = 0
		for raw_p in living_raw:
			if raw_p is Dictionary and bool((raw_p as Dictionary).get("alive", true)):
				if bool((raw_p as Dictionary).get("is_beast", false)):
					lb += 1
				else:
					lc += 1
		if lc < min_living_cult:
			min_living_cult = lc
			min_living_season = i + 1
		if lc < world_size:
			below_floor_seasons += 1
		if lc > max_living_cult:
			max_living_cult = lc
		if lc + lb < min_living_all:
			min_living_all = lc + lb

		# AC-LW-16: per-season MoneyLedger.season_check().gap conservation.
		var gap_abs: float = 0.0
		if db.count(WorldEconomy.TABLE) > 0:
			var chk: Dictionary = MoneyLedger.new(db).season_check()
			gap_abs = absf(float(chk.get("gap", 0.0)))
			if gap_abs > max_abs_gap:
				max_abs_gap = gap_abs
				worst_gap_season = i + 1

		var ev_now: int = db.count("events")
		if ev_now > events_max:
			events_max = ev_now

		var is_year_end: bool = ((i + 1) % spy == 0) or (i + 1 == seasons)
		if is_year_end and not quiet_progress:
			var yr_sum: float = 0.0
			for v in yr_ms:
				yr_sum += float(v)
			var yr_avg: float = yr_sum / float(maxi(1, yr_ms.size()))
			var yr_max: float = 0.0
			for v in yr_ms:
				if float(v) > yr_max:
					yr_max = float(v)
			var dead_counts: Dictionary = _count_dead_quick(db)
			var sim_yr: int = (i / spy) + 1
			print("Year %3d (S%03d/%03d) | avg=%6.1fms max=%6.1fms | living=%d (beasts=%d) | dead=%d (stubs=%d full=%d) | ev=%d (pruned=%d) | max_gap=%s" % [
				sim_yr, i + 1, seasons, yr_avg, yr_max, lc, lb,
				int(dead_counts.dead_total), int(dead_counts.dead_stubs), int(dead_counts.dead_full),
				ev_now, total_pruned, _fmt_sci(max_abs_gap),
			])
			yr_ms.clear()

		season += 1
		if season >= spy:
			season = 0
			year += 1

	var bulk_wall_s: float = float(Time.get_ticks_usec() - t_bulk_wall0) / 1000000.0
	var bulk_tick_s: float = float(bulk_tick_us) / 1000000.0

	var stats: Dictionary = _compute_stats(tick_ms)
	var projected_400_s: float = float(stats.mean) * 400.0 / 1000.0
	var sim_years: float = float(seasons) / float(spy)
	var s11_audit: Dictionary = _audit_s11_health(db, last_spring_year, retain_full_years)
	var realm_dist: Dictionary = _realm_distribution(db)

	var bulk_time_pass: bool = (bulk_tick_s <= BUDGET_BULK_400_S) if seasons >= 400 else (projected_400_s <= BUDGET_BULK_400_S and bulk_tick_s <= BUDGET_BULK_400_S)
	var mean_pass: bool = float(stats.mean) <= BUDGET_MEAN_MS
	var p99_pass: bool = float(stats.p99) <= BUDGET_P99_MS
	var floor_pass: bool = min_living_cult >= world_size
	var gap_pass: bool = max_abs_gap < BUDGET_MONEY_GAP

	var compaction_expected: bool = sim_years > float(retain_full_years + 1)
	var s11_compaction_pass: bool = int(s11_audit.broken_stubs) == 0 and int(s11_audit.heavy_stub_leaks) == 0
	if compaction_expected:
		s11_compaction_pass = s11_compaction_pass and int(s11_audit.dead_stubs) > 0 and total_compacted > 0

	var pruning_expected: bool = sim_years > float(news_keep_years + 1)
	var s11_pruning_pass: bool = int(s11_audit.dangling_event_refs) == 0
	if pruning_expected:
		s11_pruning_pass = s11_pruning_pass and total_pruned > 0

	var gates := {
		"AC-LW-40_bulk_le_60s": bulk_time_pass,
		"AC-LW-26_mean_le_150ms": mean_pass,
		"AC-LW-26_p99_le_250ms": p99_pass,
		"AC-LW-27_living_floor": floor_pass,
		"AC-LW-16_money_gap_lt_1e-5": gap_pass,
		"AC-LW-37_s11_compaction": s11_compaction_pass,
		"AC-LW-38_39_event_health": s11_pruning_pass,
	}
	var overall_pass: bool = true
	for k in gates:
		if not bool(gates[k]):
			overall_pass = false

	return {
		"godot_version": Engine.get_version_info().get("string", ""),
		"build_kind": _build_kind(),
		"seed": seed_v,
		"seasons": seasons,
		"sim_years": snappedf(sim_years, 0.01),
		"world_target": world_size,
		"ratings_on": ratings_on,
		"worldgen_ms": snappedf(worldgen_ms, 0.01),
		"bulk_tick_s": snappedf(bulk_tick_s, 0.001),
		"bulk_wall_s": snappedf(bulk_wall_s, 0.001),
		"projected_400_s": snappedf(projected_400_s, 0.001),
		"tick_stats_ms": stats,
		"living": {
			"min_cultivators": min_living_cult,
			"min_season": min_living_season,
			"below_floor_seasons": below_floor_seasons,
			"max_cultivators": max_living_cult,
			"min_all": min_living_all,
			"end_cultivators": int(realm_dist.living_cultivators),
			"end_beasts": int(realm_dist.living_beasts),
			"end_realms": realm_dist.realms,
		},
		"economy": {
			"max_abs_gap": max_abs_gap,
			"worst_gap_season": worst_gap_season,
		},
		"s11": {
			"retain_full_years": retain_full_years,
			"news_keep_years": news_keep_years,
			"compaction_expected": compaction_expected,
			"pruning_expected": pruning_expected,
			"total_compacted": total_compacted,
			"total_pruned_events": total_pruned,
			"news_total": news_total,
			"events_start": events_start,
			"events_max": events_max,
			"events_end": db.count("events"),
			"people_end": db.count("people"),
			"items_end": db.count("items"),
			"ties_end": db.count("ties"),
			"audit": s11_audit,
		},
		"gates": gates,
		"overall_pass": overall_pass,
	}


func _run_replay_pass(gd: GameData, tree: DaoDoTree, seed_v: int, seasons: int, ratings_on: bool) -> Dictionary:
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, str(seed_v))
	var year: int = builder.current_year
	var season: int = 0
	var ticker: WorldTicker = _wire_ticker(gd, db, tree, ratings_on)
	var news_total: int = 0
	for _i in seasons:
		var news: Array = ticker.tick(rng, year, season)
		news_total += news.size()
		season += 1
		if season >= spy:
			season = 0
			year += 1
	var dump_str: String = JSON.stringify(db.to_dict(false), "", true)
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(dump_str.to_utf8_buffer())
	var digest: String = hc.finish().hex_encode()
	return {"sha256": digest, "news_total": news_total}


func _count_dead_quick(db: WorldDB) -> Dictionary:
	var dead_total: int = 0
	var dead_stubs: int = 0
	var dead_full: int = 0
	for raw_p in db.all("people"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)):
			dead_total += 1
			if bool(p.get("compacted", false)):
				dead_stubs += 1
			else:
				dead_full += 1
	return {"dead_total": dead_total, "dead_stubs": dead_stubs, "dead_full": dead_full}


func _audit_s11_health(db: WorldDB, last_spring_year: int, retain_full_years: int) -> Dictionary:
	var dead_total: int = 0
	var dead_stubs: int = 0
	var dead_full: int = 0
	var dead_full_recent: int = 0
	var dead_full_exempt_or_tied: int = 0
	var broken_stubs: int = 0
	var heavy_stub_leaks: int = 0
	var stub_ids: Array[String] = []

	for raw_p in db.all("people"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("alive", true)):
			continue
		dead_total += 1
		var pid: String = str(p.get("id", ""))
		if bool(p.get("compacted", false)):
			dead_stubs += 1
			stub_ids.append(pid)
			if pid == "" or str(p.get("name", "")) == "":
				broken_stubs += 1
			for hk in _STUB_STRIPPED_KEYS:
				if p.has(hk):
					heavy_stub_leaks += 1
					break
		else:
			dead_full += 1
			var dy_v: Variant = p.get("death_year", p.get("died_year", null))
			if dy_v == null or (last_spring_year >= 0 and last_spring_year - int(dy_v) <= retain_full_years):
				dead_full_recent += 1
			else:
				dead_full_exempt_or_tied += 1

	# Verify every stub id resolves cleanly via db.get_record("people", sid) to a non-empty name (AC-LW-39).
	for sid in stub_ids:
		var rec: Dictionary = db.get_record("people", sid)
		if rec.is_empty() or str(rec.get("name", "")) == "":
			broken_stubs += 1

	# Verify _event_index has zero dangling references to pruned/missing events (AC-WD-16b / AC-LW-38).
	var dangling_event_refs: int = 0
	var events_tbl: Dictionary = db._tables.events
	for ent_id in db._event_index:
		var bucket: Variant = db._event_index[ent_id]
		if bucket is Array:
			for raw_eid in bucket as Array:
				if not events_tbl.has(str(raw_eid)):
					dangling_event_refs += 1

	return {
		"dead_total": dead_total,
		"dead_stubs": dead_stubs,
		"dead_full": dead_full,
		"dead_full_recent": dead_full_recent,
		"dead_full_exempt_or_tied": dead_full_exempt_or_tied,
		"broken_stubs": broken_stubs,
		"heavy_stub_leaks": heavy_stub_leaks,
		"dangling_event_refs": dangling_event_refs,
	}


func _realm_distribution(db: WorldDB) -> Dictionary:
	var counts: Dictionary = {0: 0, 1: 0, 2: 0, 3: 0, 4: 0}
	var cult: int = 0
	var beasts: int = 0
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", true)):
			continue
		if bool(p.get("is_beast", false)):
			beasts += 1
		else:
			cult += 1
			var ri: int = clampi(int(p.get("realm_index", 0)), 0, 4)
			counts[ri] = int(counts.get(ri, 0)) + 1
	return {"living_cultivators": cult, "living_beasts": beasts, "realms": counts}


func _wire_ticker(gd: GameData, db: WorldDB, tree: DaoDoTree, ratings_on: bool) -> WorldTicker:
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


func _print_summary(res: Dictionary) -> void:
	var st: Dictionary = res.tick_stats_ms
	var liv: Dictionary = res.living
	var eco: Dictionary = res.economy
	var s11: Dictionary = res.s11
	var aud: Dictionary = s11.audit
	var r: Dictionary = liv.end_realms

	print("")
	print("=== Century Bulk Summary (%d seasons / %.1f yrs) ===" % [int(res.seasons), float(res.sim_years)])
	print("Timing: bulk_tick=%.3fs (bulk_wall=%.3fs) | projected_400s=%.3fs (gate <= %.1fs)" % [
		float(res.bulk_tick_s), float(res.bulk_wall_s), float(res.projected_400_s), BUDGET_BULK_400_S,
	])
	print("WorldTicker.tick(): mean=%.3fms | p50=%.3fms | p95=%.3fms | p99=%.3fms | min=%.3fms | max=%.3fms" % [
		float(st.mean), float(st.p50), float(st.p95), float(st.p99), float(st.min), float(st.max),
	])
	print("Living cultivators (AC-LW-27): min=%d (at S%d, below_floor=%d/%d) | max=%d | end=%d (beasts=%d) | realms=[R0:%d R1:%d R2:%d R3:%d R4:%d]" % [
		int(liv.min_cultivators), int(liv.min_season), int(liv.below_floor_seasons), int(res.seasons),
		int(liv.max_cultivators), int(liv.end_cultivators), int(liv.end_beasts),
		int(r.get(0, 0)), int(r.get(1, 0)), int(r.get(2, 0)), int(r.get(3, 0)), int(r.get(4, 0)),
	])
	print("Money conservation (AC-LW-16): max |gap|=%s (worst season=%d, gate < %s)" % [
		_fmt_sci(float(eco.max_abs_gap)), int(eco.worst_gap_season), _fmt_sci(BUDGET_MONEY_GAP),
	])
	print("S11 Health (AC-LW-37..39): dead_total=%d | stubs=%d | full_dead=%d (recent=%d exempt_or_tied=%d) | compacted=%d | broken_stubs=%d | heavy_leaks=%d" % [
		int(aud.dead_total), int(aud.dead_stubs), int(aud.dead_full),
		int(aud.dead_full_recent), int(aud.dead_full_exempt_or_tied),
		int(s11.total_compacted), int(aud.broken_stubs), int(aud.heavy_stub_leaks),
	])
	print("Events & Tables: events=%d (start=%d max=%d pruned=%d news=%d dangling_refs=%d) | people=%d items=%d ties=%d" % [
		int(s11.events_end), int(s11.events_start), int(s11.events_max),
		int(s11.total_pruned_events), int(s11.news_total), int(aud.dangling_event_refs),
		int(s11.people_end), int(s11.items_end), int(s11.ties_end),
	])
	if not bool(s11.pruning_expected):
		print("  (Note: simulated %.1f yrs <= news_keep_years=%d, so S11 event age-pruning threshold not yet reached)" % [
			float(res.sim_years), int(s11.news_keep_years),
		])
	if res.has("replay"):
		var rp: Dictionary = res.replay
		print("Replay Determinism (%d seasons): %s (run1=%s, run2=%s)" % [
			int(rp.seasons), "PASS" if bool(rp.match) else "FAIL",
			str(rp.sha256_run1).substr(0, 16), str(rp.sha256_run2).substr(0, 16),
		])
	print("")
	print("ADR-0014 Verification Gates:")
	for gk in res.gates:
		print("  %-30s : %s" % [str(gk), "PASS" if bool(res.gates[gk]) else "FAIL"])
	print("OVERALL CENTURY BULK GATE: %s" % ("PASS" if bool(res.overall_pass) else "FAIL"))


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


static func _fmt_sci(v: float) -> String:
	var av: float = absf(v)
	if av == 0.0:
		return "0.00e+00"
	var exp10: int = int(floor(log(av) / log(10.0)))
	var mant: float = v / pow(10.0, float(exp10))
	var sign_e: String = "+" if exp10 >= 0 else "-"
	return "%.2fe%s%02d" % [mant, sign_e, absi(exp10)]


static func _build_kind() -> String:
	if OS.has_feature("template"):
		return "release_template" if OS.has_feature("release") else "debug_template"
	return "editor_debug"


static func _parse_args(args: PackedStringArray) -> Dictionary:
	var raw_ratings: String = _arg(args, "--ratings", "on").to_lower()
	return {
		"seed": _arg_int(args, "--seed", 101),
		"seasons": maxi(1, _arg_int(args, "--seasons", 400)),
		"world": maxi(1, _arg_int(args, "--world", 5000)),
		"ratings_on": raw_ratings == "on" or raw_ratings == "true",
		"replay": args.has("--replay"),
		"replay_seasons": maxi(1, _arg_int(args, "--replay-seasons", 20)),
		"json": args.has("--json"),
		"data_dir": _arg(args, "--data-dir", GameData.DEFAULT_DIR),
	}


static func _arg_int(args: PackedStringArray, flag: String, default: int) -> int:
	var raw: String = _arg(args, flag, str(default))
	return int(raw) if raw.is_valid_int() else default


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
