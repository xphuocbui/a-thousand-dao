extends SceneTree
## World simulator: runs the living world headless for N years with no player and writes a chronicle (observation, not a
## verdict; AGENTS.md): per decade the money in the world and its yearly change, the mine output, burned sinks and
## conservation gap, the world mean price by kind and ceiling-streak duration, the realm census, gained traits, each
## great sect's levels, treasury, regions and vassals, and the politics of the decade.
##
##   Godot_console.exe --headless --path . -s res://tools/balance/world_sim.gd -- \
##       [--years 100] [--seed 11] [--ratings off|on] [--json | --tsv]
##       [--out res://production/qa/evidence/world-economy/sim-<seed>.md]

const KINDS := ["herb", "ore", "beast", "special", "pill", "talisman", "artifact"]
const EVENT_KINDS := [
	"sect_war", "sect_war_won", "sect_war_failed", "sect_truce", "vassal_rebellion", "rebellion_crushed",
	"vassal_new_lord", "territory_change", "sect_fallen", "sect_founded_new", "sect_pact", "sect_feud", "sect_works",
]
const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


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
	var quiet_prose: bool = bool(cfg.json) or bool(cfg.tsv)
	var result: Dictionary = run_sim(gd, tree, cfg, not quiet_prose)
	var out_path: String = str(cfg.out_path)
	if out_path != "" and out_path.to_lower() != "none":
		var write_res: Dictionary = write_chronicle(out_path, result.markdown)
		if not bool(write_res.ok):
			printerr("ERROR: failed to write chronicle to '%s': %s" % [out_path, str(write_res.error)])
		elif not quiet_prose:
			print("chronicle written to %s" % out_path)
	if bool(cfg.json):
		print(format_json(result))
	elif bool(cfg.tsv):
		print(format_tsv(result))
	quit(0)


## Parses CLI arguments safely with standardized defaults.
static func parse_args(args: PackedStringArray) -> Dictionary:
	var raw_years: String = _arg(args, "--years", "100")
	var years: int = maxi(0, int(raw_years) if raw_years.is_valid_int() else 100)
	var raw_burnin: String = _arg(args, "--burn-in-years", "10")
	var burn_in_years: int = maxi(0, int(raw_burnin) if raw_burnin.is_valid_int() else 10)
	var raw_solv: String = _arg(args, "--solvency-years", "50")
	var solvency_years: int = maxi(1, int(raw_solv) if raw_solv.is_valid_int() else 50)
	var seed_s: String = _arg(args, "--seed", "11")
	var default_out: String = "res://production/qa/evidence/world-economy/sim-%s.md" % seed_s
	var out_path: String = _arg(args, "--out", default_out)
	var raw_ratings: String = _arg(args, "--ratings", "off").to_lower()
	return {
		"years": years,
		"burn_in_years": burn_in_years,
		"solvency_years": solvency_years,
		"seed_s": seed_s,
		"seed_int": int(seed_s) if seed_s.is_valid_int() else int(RngUtils.stable_hash(seed_s)),
		"out_path": out_path,
		"ratings_on": raw_ratings == "on" or raw_ratings == "true",
		"json": args.has("--json"),
		"tsv": args.has("--tsv"),
		"data_dir": _arg(args, "--data-dir", GameData.DEFAULT_DIR),
	}


## Applies pre-freeze in-memory overrides to [param gd].
static func apply_overrides(gd: GameData, cfg: Dictionary) -> void:
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = bool(cfg.get("ratings_on", false))


## Wires [WorldTicker] with [EventEngine] (and optional [RatingService]) matching GameSession._wire(),
## without introducing cyclic RefCounted references (AC-BH-24).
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


## Creates missing parent directories for [param out_path] (supports res://, user://, and OS paths; AC-BH-19).
static func ensure_parent_dir(out_path: String) -> int:
	var dir_path: String = out_path.get_base_dir()
	if dir_path == "" or dir_path == "." or dir_path == "res://" or dir_path == "user://":
		return OK
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	return DirAccess.make_dir_recursive_absolute(abs_dir)


## Writes [param content] to [param out_path] after ensuring parent directories exist.
static func write_chronicle(out_path: String, content: String) -> Dictionary:
	var dir_err: int = ensure_parent_dir(out_path)
	if dir_err != OK:
		return {"ok": false, "error": "make_dir_recursive_absolute returned %d" % dir_err}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "error": "FileAccess.open returned %d" % FileAccess.get_open_error()}
	f.store_string(content)
	f.close()
	return {"ok": true, "error": ""}


## Computes annualized money growth over [param window_years] safely (guarded against negative base and partial decades).
static func compute_annualized_growth(m_prev: float, m_now: float, window_years: int) -> float:
	if m_prev <= 0.0 or window_years <= 0:
		return 0.0
	var ratio: float = maxf(m_now, 0.0) / m_prev
	if ratio <= 0.0:
		return -1.0
	return pow(ratio, 1.0 / float(window_years)) - 1.0


## Returns newly logged political events (filtered to EVENT_KINDS) using stable event IDs so
## WorldDB.prune_events() compaction never misses or duplicates entries (AC-BH-24).
static func events_since(db: WorldDB, seen_ids: Dictionary) -> Dictionary:
	var out := {}
	for e in db.all("events"):
		var eid: String = str(e.get("id", ""))
		if eid == "" or seen_ids.has(eid):
			continue
		seen_ids[eid] = true
		var k: String = str(e.get("type", ""))
		if EVENT_KINDS.has(k):
			if not out.has(k):
				out[k] = []
			out[k].append(str(e.get("text", "")))
	return out


## Executes the full living-world simulation and returns structured snapshots + Markdown chronicle.
static func run_sim(gd: GameData, tree: DaoDoTree, cfg: Dictionary, emit_progress: bool = true) -> Dictionary:
	var years: int = maxi(0, int(cfg.get("years", 100)))
	var burn_in_years: int = maxi(0, int(cfg.get("burn_in_years", 10)))
	var solvency_years: int = maxi(1, int(cfg.get("solvency_years", 50)))
	var seed_s: String = str(cfg.get("seed_s", "11"))
	var seed_int: int = int(cfg.get("seed_int", int(seed_s) if seed_s.is_valid_int() else int(RngUtils.stable_hash(seed_s))))
	var ratings_on: bool = bool(cfg.get("ratings_on", false))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var burn_in_seasons: int = burn_in_years * spy
	var solvency_seasons: int = solvency_years * spy
	var p_max_map: Dictionary = Dictionary(gd.file(WorldEconomy.FILE).get("classes", {}).get("p_max", {})) if gd.registry.has_file(WorldEconomy.FILE) else {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_int
	var t0: int = Time.get_ticks_msec()
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, seed_s)
	var start_year: int = builder.current_year
	var year: int = start_year
	var ticker: WorldTicker = wire_ticker(gd, db, tree, ratings_on)
	var builds_ro := BuildGenerator.new(gd, tree, db)
	var build_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
	var lines: Array = [
		"# World simulation, seed %s, %d years from year %d" % [seed_s, years, year],
		"",
		"Observation, not a verdict (tools/balance/world_sim.gd). World built in %.1f s." % build_s,
		"",
	]
	var money := MoneyLedger.new(db)
	var m0: float = money.money_in_world()
	var m_prev: float = m0
	var seen_ids: Dictionary = {}
	for e in db.all("events"):
		var eid: String = str(e.get("id", ""))
		if eid != "":
			seen_ids[eid] = true
	var snapshots: Array = []
	var empty_window: Dictionary = _empty_window_metrics()
	var snap0: Dictionary = _collect_snapshot(gd, db, year, m_prev, m_prev, 0, spy, empty_window, {})
	snapshots.append(snap0)
	lines.append_array(_render_snapshot_markdown(snap0))

	# Calibration (AC-RE-37/51/59..61) & Solvency (AC-MK-15) & Great Projects (AC-GP-03/15/21) & S8.3 Agency accumulators (pure observation, zero DB/RNG writes).
	var cal_acc: Dictionary = _init_calibration_acc(gd, db, m0, burn_in_seasons)
	var solv_acc: Dictionary = _init_solvency_acc(gd, m0)
	var gp_acc: Dictionary = _init_gp_acc(gd, db)
	var s8_3_acc: Dictionary = _init_s8_3_acc()
	var solv_200_snap: Dictionary = {}

	var win: Dictionary = _empty_window_metrics()
	var cur_ceiling_streaks: Dictionary = {}   # "mk:id|cid" -> consecutive seasons with p >= p_max
	var max_ceiling_streak_all: int = 0
	var max_ceiling_culprit_all: String = ""
	var max_ceiling_streak_ex_pill5: int = 0
	var max_ceiling_culprit_ex_pill5: String = ""
	var tick_ms: float = 0.0
	var total_seasons: int = 0
	var window_start_y: int = 0
	var m_year_start: float = m_prev
	for y in years:
		m_year_start = money.money_in_world()
		for s in spy:
			var abs_s: int = MapChange.abs_season(year, s)
			var pre_obs: Dictionary = _pre_tick_observe(gd, db, money, abs_s, builds_ro)
			var step_prof: Dictionary = {}
			ticker.profile_us = step_prof
			var t1: int = Time.get_ticks_msec()
			ticker.tick(rng, year, s)
			tick_ms += float(Time.get_ticks_msec() - t1)
			ticker.profile_us = null
			total_seasons += 1
			_observe_s8_3_tick(ticker, step_prof, s8_3_acc)
			var sc: Dictionary = money.season_check()
			var bks: Dictionary = money.books()
			win.minted = float(win.minted) + float(sc.minted)
			win.burned = float(win.burned) + float(sc.burned)
			var g: float = float(sc.gap)
			win.gap_sum = float(win.gap_sum) + g
			win.gap_abs_sum = float(win.gap_abs_sum) + absf(g)
			win.gap_max_abs = maxf(float(win.gap_max_abs), absf(g))
			var burned_causes: Dictionary = bks.get("burned", {})
			for cause in burned_causes:
				var ck: String = str(cause)
				win.burned_by_cause[ck] = float(win.burned_by_cause.get(ck, 0.0)) + float(burned_causes[cause])
			var c_res: Dictionary = _update_ceiling_streaks(db, p_max_map, cur_ceiling_streaks)
			var season_max_streak: int = int(c_res.max_all)
			var season_ex_streak: int = int(c_res.max_ex_pill5)
			if season_max_streak > int(win.ceiling_streak_max):
				win.ceiling_streak_max = season_max_streak
				win.ceiling_culprit_all = str(c_res.culprit_all)
			if season_ex_streak > int(win.ceiling_streak_ex_pill5):
				win.ceiling_streak_ex_pill5 = season_ex_streak
				win.ceiling_culprit_ex_pill5 = str(c_res.culprit_ex_pill5)
			if season_max_streak > max_ceiling_streak_all:
				max_ceiling_streak_all = season_max_streak
				max_ceiling_culprit_all = str(c_res.culprit_all)
			if season_ex_streak > max_ceiling_streak_ex_pill5:
				max_ceiling_streak_ex_pill5 = season_ex_streak
				max_ceiling_culprit_ex_pill5 = str(c_res.culprit_ex_pill5)
			_post_tick_observe(gd, db, money, total_seasons, abs_s, sc, bks, pre_obs, cal_acc, solv_acc)
			_post_tick_observe_gp(gd, db, total_seasons, sc, gp_acc)
			if total_seasons == solvency_seasons:
				solv_200_snap = _finalize_solvency(gd, solv_acc, total_seasons)
		year += 1
		var m_year_end: float = money.money_in_world()
		if m_year_start > 0.0:
			var yr_dm: float = (m_year_end - m_year_start) / m_year_start
			win.yr_dm_min = minf(float(win.yr_dm_min), yr_dm)
			win.yr_dm_max = maxf(float(win.yr_dm_max), yr_dm)
			win.yr_dm_seen = true
			_record_annual_dm(cal_acc, year, y + 1, burn_in_years, m_year_start, m_year_end, yr_dm)
		if (y + 1) % 10 == 0 or y + 1 == years:
			var window_years: int = (y + 1) - window_start_y
			var m_now: float = m_year_end
			var ev: Dictionary = events_since(db, seen_ids)
			var snap: Dictionary = _collect_snapshot(gd, db, year, m_now, m_prev, window_years, spy, win, ev)
			snap["ms_per_season"] = tick_ms / float(maxi(total_seasons, 1))
			snapshots.append(snap)
			lines.append_array(_render_snapshot_markdown(snap))
			m_prev = m_now
			window_start_y = y + 1
			win = _empty_window_metrics()
			if emit_progress:
				print("year %d done (%.0f ms a season)" % [year, snap["ms_per_season"]])
	var avg_ms: float = tick_ms / float(maxi(total_seasons, 1))
	var cal_summary: Dictionary = _finalize_calibration(gd, db, money, cal_acc, total_seasons)
	var solv_full: Dictionary = _finalize_solvency(gd, solv_acc, total_seasons)
	var solv_primary: Dictionary = solv_200_snap if not solv_200_snap.is_empty() else solv_full
	var gp_summary: Dictionary = _finalize_gp(gd, db, gp_acc, total_seasons)
	var s8_3_summary: Dictionary = _finalize_s8_3(s8_3_acc, db)
	lines.append_array(_render_calibration_solvency_markdown(cal_summary, solv_primary))
	lines.append_array(_render_gp_markdown(gp_summary))
	lines.append_array(_render_s8_3_markdown(s8_3_summary, ratings_on))
	lines.append("")
	lines.append("World tick: %.0f ms a season on average (backend=%s | build=%s | ratings=%s)." % [
		avg_ms, str(s8_3_summary.backend), str(s8_3_summary.build_kind), str(ratings_on),
	])
	if emit_progress:
		print(
			"S8.3 agency (%s | %s | ratings=%s): mean_s8_3_ms=%.3f (eval_ms=%.3f, travel_ms=%.3f, coloc_ms=%.3f, arcs_ms=%.3f) | S8_natal_sync=%.3f ms | S8b_ties=%.3f ms | arrivals=%d | started=%d | encounters=%d | duels=%d | deaths=%d | ties=%d | events=%d | hq_member_pct=%.1f%%"
			% [
				str(s8_3_summary.backend),
				str(s8_3_summary.build_kind),
				str(ratings_on),
				float(s8_3_summary.mean_s8_3_ms),
				float(s8_3_summary.eval_ms),
				float(s8_3_summary.travel_ms),
				float(s8_3_summary.coloc_ms),
				float(s8_3_summary.arcs_ms),
				float(s8_3_summary.s8_natal_sync_ms),
				float(s8_3_summary.s8b_ties_ms),
				int(s8_3_summary.total_arrivals),
				int(s8_3_summary.total_traveled_started),
				int(s8_3_summary.total_coloc_encounters),
				int(s8_3_summary.total_duels),
				int(s8_3_summary.total_deaths),
				int(s8_3_summary.end_ties),
				int(s8_3_summary.end_events),
				float(s8_3_summary.hq_member_pct),
			]
		)
	return {
		"probe": "world_sim",
		"seed": seed_s,
		"years": years,
		"start_year": start_year,
		"end_year": year,
		"seasons_per_year": spy,
		"ratings": ratings_on,
		"backend": str(s8_3_summary.backend),
		"build_kind": str(s8_3_summary.build_kind),
		"event_engine_wired": ticker.event_engine != null,
		"build_s": build_s,
		"ms_per_season": avg_ms,
		"ceiling_streak_max": max_ceiling_streak_all,
		"ceiling_streak_culprit": {"key": max_ceiling_culprit_all, "streak": max_ceiling_streak_all},
		"ceiling_streak_ex_pill5": max_ceiling_streak_ex_pill5,
		"ceiling_streak_ex_pill5_culprit": {"key": max_ceiling_culprit_ex_pill5, "streak": max_ceiling_streak_ex_pill5},
		"calibration": cal_summary,
		"solvency": solv_primary,
		"solvency_full": solv_full,
		"great_projects": gp_summary,
		"s8_3_agency": s8_3_summary,
		"snapshots": snapshots,
		"markdown": "\n".join(PackedStringArray(lines)) + "\n",
	}


static func _empty_window_metrics() -> Dictionary:
	return {
		"minted": 0.0,
		"burned": 0.0,
		"gap_sum": 0.0,
		"gap_abs_sum": 0.0,
		"gap_max_abs": 0.0,
		"burned_by_cause": {},
		"yr_dm_min": INF,
		"yr_dm_max": -INF,
		"yr_dm_seen": false,
		"ceiling_streak_max": 0,
		"ceiling_culprit_all": "",
		"ceiling_streak_ex_pill5": 0,
		"ceiling_culprit_ex_pill5": "",
	}


static func _update_ceiling_streaks(db: WorldDB, p_max_map: Dictionary, streaks: Dictionary) -> Dictionary:
	var best_all: int = 0
	var best_all_key: String = ""
	var best_ex: int = 0
	var best_ex_key: String = ""
	var active_keys: Dictionary = {}
	for m in db.find(WorldEconomy.TABLE, func(x): return str(x.id).begins_with("mk:")):
		var mid: String = str(m.id)
		for bucket in [m.get("classes", {}), m.get("crafted", {})]:
			if not (bucket is Dictionary):
				continue
			for cid in bucket:
				var cid_s: String = str(cid)
				var entry: Dictionary = bucket[cid]
				var kind: String = str(entry.get("kind", ""))
				var pmax: float = float(p_max_map.get(kind, 2.0))
				var key: String = "%s|%s" % [mid, cid_s]
				active_keys[key] = true
				if float(entry.get("p", 1.0)) >= pmax - 1e-6:
					var nxt: int = int(streaks.get(key, 0)) + 1
					streaks[key] = nxt
					if nxt > best_all:
						best_all = nxt
						best_all_key = key
					if cid_s != "pill5" and nxt > best_ex:
						best_ex = nxt
						best_ex_key = key
				else:
					streaks[key] = 0
	for k in streaks.keys():
		if not active_keys.has(k):
			streaks.erase(k)
	return {
		"max_all": best_all,
		"culprit_all": best_all_key,
		"max_ex_pill5": best_ex,
		"culprit_ex_pill5": best_ex_key,
	}


static func _collect_snapshot(
	gd: GameData,
	db: WorldDB,
	year: int,
	m_now: float,
	m_prev: float,
	window_years: int,
	spy: int,
	win: Dictionary,
	ev: Dictionary
) -> Dictionary:
	var window_seasons: int = maxi(1, window_years * spy)
	var growth: float = compute_annualized_growth(m_prev, m_now, window_years)
	var minted_per_season: float = float(win.minted) / float(window_seasons) if window_years > 0 else 0.0
	var burned_per_season: float = float(win.burned) / float(window_seasons) if window_years > 0 else 0.0
	# World mean price by kind (weighted by demand) + per-band summary
	var pk := {}
	var pb := {}
	var min_mkt_p: float = INF
	var max_mkt_p: float = 0.0
	for m in db.find(WorldEconomy.TABLE, func(x): return str(x.id).begins_with("mk:")):
		for cid in m.get("classes", {}):
			var c: Dictionary = m.classes[cid]
			var pv: float = float(c.p)
			var dv: float = float(c.d)
			_acc(pk, str(c.kind), pv, dv)
			_acc(pb, str(cid), pv, dv)
			min_mkt_p = minf(min_mkt_p, pv)
			max_mkt_p = maxf(max_mkt_p, pv)
		for cid in m.get("crafted", {}):
			var cc: Dictionary = m.crafted[cid]
			var pv2: float = float(cc.p)
			var dv2: float = float(cc.d)
			_acc(pk, str(cc.kind), pv2, dv2)
			_acc(pb, str(cid), pv2, dv2)
			min_mkt_p = minf(min_mkt_p, pv2)
			max_mkt_p = maxf(max_mkt_p, pv2)
	var prices_by_kind := {}
	for k in KINDS:
		if pk.has(k):
			prices_by_kind[k] = float(pk[k][0]) / maxf(float(pk[k][1]), 1e-9)
	var prices_by_band := {}
	var band_keys: Array = pb.keys()
	band_keys.sort()
	for bk in band_keys:
		prices_by_band[str(bk)] = float(pb[bk][0]) / maxf(float(pb[bk][1]), 1e-9)
	# Census & gained traits (both exclude beasts and player consistently; AC-BH-24)
	var realms_n: int = gd.realms().size()
	var census: Array = []
	census.resize(realms_n)
	census.fill(0)
	var living_total: int = 0
	var gained := {}
	var holders: int = 0
	var two_plus_holders: int = 0
	for p in db.living():
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		census[clampi(int(p.get("realm_index", 0)), 0, realms_n - 1)] += 1
		living_total += 1
		var g_arr: Array = p.get("npc_traits", {}).get("gained", [])
		if not g_arr.is_empty():
			holders += 1
			if g_arr.size() >= 2:
				two_plus_holders += 1
		for e in g_arr:
			var tid: String = str(e.id)
			gained[tid] = int(gained.get(tid, 0)) + 1
	var great_sects: Array = []
	for s in db.find("sects", func(x): return str(x.get("kind", "")) == "great"):
		var regs: int = db.find("regions", func(r): return str(r.get("holder", "")) == str(s.id)).size()
		var vass: int = SectEconomy.vassals(db, s).size()
		var lv: Dictionary = s.get("levels", {})
		var war_names: Array = Array(s.get("wars", [])).map(func(x): return str(db.get_record("sects", str(x)).get("name", x)))
		great_sects.append({
			"id": str(s.id),
			"name": str(s.name),
			"status": str(s.get("status", "")),
			"holdings": int(lv.get("holdings", 0)),
			"institutions": int(lv.get("institutions", 0)),
			"military": int(lv.get("military", 0)),
			"trade": int(lv.get("trade", 0)),
			"treasury": float(s.get("treasury", 0.0)),
			"regions": regs,
			"vassals": vass,
			"state": str(s.get("state", "")),
			"wars": war_names,
		})
	var minors: Array = db.find("sects", func(x): return str(x.get("kind", "")) == "minor" and str(x.get("status", "")) == "active")
	var minor_states := {}
	for v in minors:
		var ls: String = str(v.get("loyalty_state", ""))
		minor_states[ls] = int(minor_states.get(ls, 0)) + 1
	return {
		"year": year,
		"window_years": window_years,
		"money": m_now,
		"growth_yr": growth,
		"yr_dm_min": float(win.yr_dm_min) if bool(win.yr_dm_seen) else 0.0,
		"yr_dm_max": float(win.yr_dm_max) if bool(win.yr_dm_seen) else 0.0,
		"minted_per_season": minted_per_season,
		"burned_per_season": burned_per_season,
		"gap_sum": float(win.gap_sum),
		"gap_abs_sum": float(win.gap_abs_sum),
		"gap_max_abs": float(win.gap_max_abs),
		"burned_by_cause": Dictionary(win.burned_by_cause).duplicate(),
		"prices_by_kind": prices_by_kind,
		"prices_by_band": prices_by_band,
		"market_p_min": min_mkt_p if min_mkt_p < INF else 0.0,
		"market_p_max": max_mkt_p,
		"ceiling_streak_max": int(win.ceiling_streak_max),
		"ceiling_streak_culprit": {"key": str(win.ceiling_culprit_all), "streak": int(win.ceiling_streak_max)},
		"ceiling_streak_ex_pill5": int(win.ceiling_streak_ex_pill5),
		"ceiling_streak_ex_pill5_culprit": {"key": str(win.ceiling_culprit_ex_pill5), "streak": int(win.ceiling_streak_ex_pill5)},
		"living_total": living_total,
		"census": census,
		"trait_holders": holders,
		"trait_two_plus": two_plus_holders,
		"gained_traits": gained,
		"great_sects": great_sects,
		"minor_active": minors.size(),
		"minor_loyalty": minor_states,
		"events": ev,
		"ms_per_season": 0.0,
	}


static func _render_snapshot_markdown(snap: Dictionary) -> Array:
	var lines: Array = []
	lines.append("")
	lines.append("## Year %d" % int(snap.year))
	lines.append("")
	var dm_note: String = ""
	if int(snap.window_years) > 0:
		dm_note = " | annual ΔM/M [%+.1f%%, %+.1f%%]" % [float(snap.yr_dm_min) * 100.0, float(snap.yr_dm_max) * 100.0]
	lines.append("- **Money in the world:** %.0f (%+.1f %% a year over %dy%s; the design's band is -2 %% to +5 %%). Mines minted %.0f a season; sinks burned %.0f a season; ledger gap max |Δ|=%.4f (cum |Δ|=%.4f)." % [
		float(snap.money), float(snap.growth_yr) * 100.0, int(snap.window_years), dm_note,
		float(snap.minted_per_season), float(snap.burned_per_season),
		float(snap.gap_max_abs), float(snap.gap_abs_sum),
	])
	var burned_causes: Dictionary = snap.burned_by_cause
	if not burned_causes.is_empty():
		var ckeys: Array = burned_causes.keys()
		ckeys.sort()
		var cparts: PackedStringArray = PackedStringArray()
		for ck in ckeys:
			cparts.append("%s %.0f" % [str(ck), float(burned_causes[ck])])
		lines.append("- **Sinks burned (window total; includes craft_fuel if active):** " + ", ".join(cparts))
	var pl: PackedStringArray = PackedStringArray()
	for k in KINDS:
		if snap.prices_by_kind.has(k):
			pl.append("%s %.2f" % [k, float(snap.prices_by_kind[k])])
	lines.append("- **World mean price** (demand-weighted; band 0.9-1.15; market range %.2f..%.2f; max P>=P_max ceiling streak %d seasons, ex-pill5 %d seasons): %s" % [
		float(snap.market_p_min), float(snap.market_p_max), int(snap.ceiling_streak_max), int(snap.get("ceiling_streak_ex_pill5", 0)), ", ".join(pl)
	])
	var pb: Dictionary = snap.prices_by_band
	if not pb.is_empty():
		var bkeys: Array = pb.keys()
		bkeys.sort()
		var bparts: PackedStringArray = PackedStringArray()
		for bk in bkeys:
			bparts.append("%s %.2f" % [str(bk), float(pb[bk])])
		lines.append("- **Per-band demand-weighted price:** " + ", ".join(bparts))
	lines.append("- **Gained traits:** %d people hold one or more (%d hold 2+); %s" % [
		int(snap.trait_holders), int(snap.trait_two_plus), str(snap.gained_traits)
	])
	lines.append("- **Census** (Luyện Khí / Trúc Cơ / Kết Đan / Nguyên Anh / Hóa Thần; targets 3,882 / 844 / 220 / 50 / 4): %s" % " / ".join(PackedStringArray(Array(snap.census).map(func(x): return str(x)))))
	lines.append("- **Great sects:**")
	for s in snap.great_sects:
		var war_str: String = ", at war with " + ", ".join(PackedStringArray(s.wars)) if not Array(s.wars).is_empty() else ""
		lines.append("  - %s (%s): levels H %d / I %d / M %d / T %d, treasury %.0f, %d regions, %d vassals, %s%s" % [
			str(s.name), str(s.status), int(s.holdings), int(s.institutions), int(s.military), int(s.trade),
			float(s.treasury), int(s.regions), int(s.vassals), str(s.state), war_str
		])
	lines.append("- **Minor sects:** %d active; loyalty %s" % [int(snap.minor_active), str(snap.minor_loyalty)])
	var ev: Dictionary = snap.events
	if not ev.is_empty():
		lines.append("- **The decade's politics:**")
		for k in EVENT_KINDS:
			if not ev.has(k):
				continue
			var texts: Array = ev[k]
			if k == "sect_works":
				lines.append("  - %d works built" % texts.size())
				continue
			lines.append("  - %s (%d): %s" % [k, texts.size(), "; ".join(PackedStringArray(texts.slice(0, 6)))])
	return lines


## Formats simulation result as compact valid JSON (omits raw Markdown to stay lightweight).
static func format_json(result: Dictionary) -> String:
	var out: Dictionary = result.duplicate()
	out.erase("markdown")
	return JSON.stringify(out)


## Formats simulation snapshots as TSV (one header line + one row per snapshot).
static func format_tsv(result: Dictionary) -> String:
	var rows: PackedStringArray = PackedStringArray()
	rows.append("seed\tyear\twindow_years\tmoney\tgrowth_pct\tyr_dm_min_pct\tyr_dm_max_pct\tminted_per_season\tburned_per_season\tgap_max_abs\tgap_abs_sum\tliving_total\tr0\tr1\tr2\tr3\tr4\ttrait_holders\tceiling_streak_max\tms_per_season")
	var seed_s: String = str(result.get("seed", ""))
	for snap in result.get("snapshots", []):
		var c: Array = snap.census
		rows.append("%s\t%d\t%d\t%.2f\t%.4f\t%.4f\t%.4f\t%.2f\t%.2f\t%.6f\t%.6f\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\t%.2f" % [
			seed_s, int(snap.year), int(snap.window_years), float(snap.money),
			float(snap.growth_yr) * 100.0, float(snap.yr_dm_min) * 100.0, float(snap.yr_dm_max) * 100.0,
			float(snap.minted_per_season), float(snap.burned_per_season),
			float(snap.gap_max_abs), float(snap.gap_abs_sum), int(snap.living_total),
			int(c[0]) if c.size() > 0 else 0, int(c[1]) if c.size() > 1 else 0,
			int(c[2]) if c.size() > 2 else 0, int(c[3]) if c.size() > 3 else 0,
			int(c[4]) if c.size() > 4 else 0, int(snap.trait_holders),
			int(snap.ceiling_streak_max), float(snap.ms_per_season),
		])
	return "\n".join(rows)


static func _acc(d: Dictionary, k: String, p: float, w: float) -> void:
	if not d.has(k):
		d[k] = [0.0, 0.0]
	d[k][0] += p * maxf(w, 1e-6)
	d[k][1] += maxf(w, 1e-6)


static func _arg(args: PackedStringArray, key: String, def: String) -> String:
	var i: int = args.find(key)
	if i >= 0 and i + 1 < args.size():
		var v: String = str(args[i + 1])
		if v != "" and not v.begins_with("--"):
			return v
	return def


# ==============================================================================
# Macro Sink Calibration (AC-RE-37/51/59..61) & Solvency (AC-MK-15) Observers
# ==============================================================================

static func _init_calibration_acc(gd: GameData, db: WorldDB, m0: float, burn_in_seasons: int) -> Dictionary:
	var cal_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_calibration")
	var d_scale: Dictionary = Dictionary(cal_rec.get("d_scale", {})).duplicate(true)
	var ds_min: float = INF
	var ds_max: float = -INF
	var ds_in_band: bool = not d_scale.is_empty()
	for k in d_scale:
		var v: float = float(d_scale[k])
		ds_min = minf(ds_min, v)
		ds_max = maxf(ds_max, v)
		if v < 0.5 or v > 3.0:
			ds_in_band = false
	var liv0: int = _count_living_cultivators(db)
	return {
		"m0": m0,
		"burn_in_seasons": burn_in_seasons,
		"d_scale": d_scale,
		"d_scale_min": ds_min if ds_min < INF else 0.0,
		"d_scale_max": ds_max if ds_max > -INF else 0.0,
		"d_scale_in_band": ds_in_band,
		"living_min": liv0,
		"gap_max_abs": 0.0,
		"pb_seasons": 0,
		"pb_minted": 0.0,
		"pb_burned": 0.0,
		"pb_causes": {},
		"pb_buckets": {
			"burn_works": 0.0,
			"burn_stone": 0.0,
			"burn_craft": 0.0,
			"burn_abode": 0.0,
			"burn_formation": 0.0,
			"burn_fees": 0.0,
			"burn_heirless": 0.0,
			"other": 0.0,
		},
		"annual_dm_all": [],
		"pb_dm_min": INF,
		"pb_dm_max": -INF,
		"pb_dm_seen": false,
		"ac_re_37_violations": 0,
		# AC-RE-59: treasuries share of M (seasons > burn_in)
		"tr_share_min": INF,
		"tr_share_max": -INF,
		"tr_share_sum": 0.0,
		"tr_share_n": 0,
		"tr_share_ex_stash_min": INF,
		"tr_share_ex_stash_max": -INF,
		# AC-RE-60: 20-season tumbling windows per active great sect
		"w20_len": 0,
		"w20_excess": {},   # sid -> sum of excess above R
		"w20_net": {},      # sid -> sum of net income (gross - cost)
		"w20_r": {},        # sid -> sum of R
		"w20_n": {},        # sid -> sample count
		"w20_tr_start": {}, # sid -> first treasury observed in window
		"w20_tr_end": {},   # sid -> last treasury observed in window
		"hoard_max_ratio": 0.0,
		"hoard_violations": 0,
		"hoard_windows_checked": 0,
		# AC-RE-61: burn_stone + burn_works > 0 every season
		"min_stone_plus_works": INF,
		"zero_sink_seasons": 0,
		# AC-RE-43: deterministic ledger digest
		"ledger_hash": 2166136261,
	}


static func _init_solvency_acc(gd: GameData, m0: float) -> Dictionary:
	return {
		"m0": m0,
		"m_min": m0,
		"gap_max_abs": 0.0,
		# AC-RE-39 & Pawn 25% cap
		"pool_min_bal": INF,
		"pool_min_seasons_cover": INF,
		"pool_below_2s_count": 0,
		"pool_low_samples": [],
		"pool_war_min_seasons_cover": INF,
		"pawn_cap_frac_max": 0.0,
		"pawn_paid_frac_max": 0.0,
		"pawn_cap_breaches": 0,
		# Tier-1 regional price means (pill1..5, talisman1..4)
		"pill_p_sum": {},
		"pill_p_n": {},
		"tal_p_sum": {},
		"tal_p_n": {},
		# Live settled Great-Seat & City auction counters
		"live_gs_lots": 0,
		"live_gs_sold": 0,
		"live_gs_hammer_ratio_sum": 0.0,
		"live_gs_multi_bid": 0,
		"live_city_lots": 0,
		"live_city_sold": 0,
		"live_npc_fair_lots": 0,
		"live_npc_fair_sold": 0,
		"live_npc_fair_ratio_sum": 0.0,
		# Pure read-only fair-reserve (<= 0.90 * V_appraised) Great-Seat Auction audit (AC-MK-15 #4)
		"fair_t23_lots": 0,
		"fair_t23_cleared_ge2": 0,
		"fair_t23_cleared_ge1": 0,
		"fair_t23_ratio_sum": 0.0,
		"fair_t23_art_lots": 0,
		"fair_t23_art_cleared_ge2": 0,
		"fair_t23_art_ratio_sum": 0.0,
		"fair_t4_lots": 0,
		"fair_t4_cleared_ge1": 0,
		"fair_t4_ratio_sum": 0.0,
		"fair_t4_art_lots": 0,
		"fair_t4_art_cleared_ge1": 0,
		"fair_t4_art_ratio_sum": 0.0,
		"fair_cleared_all_n": 0,
		"fair_cleared_all_ratio_sum": 0.0,
		"fair_by_kind": {},
		"fair_t4_by_kind": {},
		"gs_auctions_observed": 0,
		# Static baseline checks computed once
		"tier1_static": _compute_tier1_affordability_static(gd),
		"t4_uniques_static": _compute_t4_unique_bounds(gd),
	}


static func _pre_tick_observe(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	abs_s: int,
	builds_ro: BuildGenerator
) -> Dictionary:
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var m_cfg: Dictionary = cfg.money
	var band: Array = m_cfg.pool_band
	var mid_band: float = maxf(1.0, (float(band[0]) + float(band[1])) / 2.0)
	var m_base: float = float(m_cfg.mission_base)
	var m_scale: Array = m_cfg.mission_scale
	var m_scale_max: int = m_scale.size() - 1
	var pay_rl := PackedFloat64Array()
	pay_rl.resize(5)
	for rl in 5:
		pay_rl[rl] = m_base * float(m_scale[mini(rl, m_scale_max)])

	var markets: Array = WorldEconomy._sorted_markets(db)
	var reg_to_msid: Dictionary = {}
	var pool_pre: Dictionary = {}
	var want_by_msid: Dictionary = {}
	for m in markets:
		var msid: String = str(m.sect_id)
		pool_pre[msid] = money.balance("pool:" + msid)
		want_by_msid[msid] = 0.0
		for rid in m.regions:
			reg_to_msid[str(rid)] = msid

	var pr_map: Dictionary = WorldEconomy.place_region_map(db)
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var rid: String = str(pr_map.get(str(p.get("location_id", "")), ""))
		var msid_v: Variant = reg_to_msid.get(rid)
		if msid_v != null:
			var msid_s: String = str(msid_v)
			var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
			want_by_msid[msid_s] = float(want_by_msid[msid_s]) + pay_rl[rl]

	var mission_est: Dictionary = {}
	for msid in pool_pre:
		var budget: float = float(pool_pre[msid]) / mid_band
		mission_est[msid] = minf(budget, float(want_by_msid.get(msid, 0.0)))

	# Pure read-only pre-fire inspection of Great-Seat Auctions firing this season (items still exist in db).
	var firing_aucs: Array = []
	var fair_probes: Array = []
	if db.count(_MarketAuctions.TABLE) > 0:
		for raw_a in db.all(_MarketAuctions.TABLE):
			if not (raw_a is Dictionary):
				continue
			var auc: Dictionary = raw_a as Dictionary
			if str(auc.get("status", "")) != "announced" or int(auc.get("fire_season", -1)) != abs_s:
				continue
			var auc_id: String = str(auc.get("id", ""))
			var is_gs: bool = bool(auc.get("is_great_seat", false))
			firing_aucs.append({"id": auc_id, "is_great_seat": is_gs})
			if not is_gs:
				continue
			var sect_budgets: Dictionary = _MarketAuctions.init_sect_auction_budgets(gd, db, true)
			var auc_probe_lots: Array = []
			for raw_l in Array(auc.get("lots", [])):
				if not (raw_l is Dictionary):
					continue
				var lot: Dictionary = raw_l as Dictionary
				if str(lot.get("status", "pending")) != "pending":
					continue
				var iid: String = str(lot.get("item_id", ""))
				var it: Dictionary = db.get_record("items", iid)
				if it.is_empty():
					continue
				var v_app: int = maxi(1, int(lot.get("v_appraised", _MarketAppraisal.v_appraised(gd, it))))
				var fair_res: int = maxi(1, int(floor(0.90 * float(v_app))))
				var kind: String = str(it.get("kind", ""))
				var ltier: int = _classify_lot_tier(it, v_app)
				var probe_lot: Dictionary = lot.duplicate()
				probe_lot["reserve"] = fair_res
				var finalists: Array = _MarketAuctions.select_lot_finalists(gd, db, auc, probe_lot, abs_s, sect_budgets, builds_ro)
				var clr: Dictionary = _MarketAuctions.clear_npc_only_for_test(gd, finalists, fair_res)
				var hammer: int = int(clr.get("hammer", 0))
				var winner: Dictionary = clr.get("winner", {}) as Dictionary if clr.get("winner", null) is Dictionary else {}
				if hammer > 0 and not winner.is_empty():
					var w_sid: String = str(winner.get("sect_id", ""))
					var w_cash: int = maxi(0, int(winner.get("cash_max", 0)))
					var s_used: int = maxi(0, hammer - mini(hammer, w_cash))
					if s_used > 0 and w_sid != "" and sect_budgets.has(w_sid):
						sect_budgets[w_sid] = maxi(0, int(sect_budgets[w_sid]) - s_used)
				auc_probe_lots.append({
					"kind": kind,
					"tier": ltier,
					"v_app": v_app,
					"fair_res": fair_res,
					"bidders": finalists.size(),
					"hammer": hammer,
				})
			fair_probes.append({"auc_id": auc_id, "lots": auc_probe_lots})

	return {
		"mission_est": mission_est,
		"firing_aucs": firing_aucs,
		"fair_probes": fair_probes,
	}


static func _classify_lot_tier(item: Dictionary, v_app: int) -> int:
	var kind: String = str(item.get("kind", ""))
	if kind == "artifact" or kind == "cong_phap":
		return int(item.get("tier", 2))
	if kind == "talisman" or kind == "talisman_pattern":
		return int(item.get("tier", 2))
	if kind == "storage":
		var r: int = int(item.get("rarity", 3))
		return 4 if r >= 5 else (3 if r == 4 else 2)
	if v_app >= 40000:
		return 4
	if v_app >= 4000:
		return 3
	return 2


static func _post_tick_observe(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	season_num: int,
	abs_s: int,
	sc: Dictionary,
	bks: Dictionary,
	pre_obs: Dictionary,
	cal_acc: Dictionary,
	solv_acc: Dictionary
) -> void:
	var m_now: float = float(sc.m_now)
	var gap_abs: float = absf(float(sc.gap))
	cal_acc.gap_max_abs = maxf(float(cal_acc.gap_max_abs), gap_abs)
	solv_acc.gap_max_abs = maxf(float(solv_acc.gap_max_abs), gap_abs)
	solv_acc.m_min = minf(float(solv_acc.m_min), m_now)

	# AC-RE-43 deterministic ledger hash fold
	var h_line: String = "%d|%d|%.4f|%.4f|%.4f|%.6f" % [
		int(cal_acc.ledger_hash), season_num, m_now, float(sc.minted), float(sc.burned), float(sc.gap)
	]
	cal_acc.ledger_hash = int(RngUtils.stable_hash(h_line))

	var liv: int = _count_living_cultivators(db)
	cal_acc.living_min = mini(int(cal_acc.living_min), liv)

	# AC-RE-61: burn_stone + burn_works > 0 every season
	var bc: Dictionary = bks.get("burned", {})
	var b_stone: float = float(bc.get("stones", 0.0))
	var b_works: float = float(bc.get("works", 0.0)) + float(bc.get("upkeep", 0.0)) + float(bc.get("works_upkeep", 0.0))
	var sw: float = b_stone + b_works
	cal_acc.min_stone_plus_works = minf(float(cal_acc.min_stone_plus_works), sw)
	if sw <= 0.0:
		cal_acc.zero_sink_seasons = int(cal_acc.zero_sink_seasons) + 1

	var post_burnin: bool = season_num > int(cal_acc.burn_in_seasons)
	if post_burnin:
		cal_acc.pb_seasons = int(cal_acc.pb_seasons) + 1
		cal_acc.pb_minted = float(cal_acc.pb_minted) + float(sc.minted)
		cal_acc.pb_burned = float(cal_acc.pb_burned) + float(sc.burned)
		var pb_causes: Dictionary = cal_acc.pb_causes
		var pb_b: Dictionary = cal_acc.pb_buckets
		for ck_v in bc:
			var ck: String = str(ck_v)
			var amt: float = float(bc[ck_v])
			pb_causes[ck] = float(pb_causes.get(ck, 0.0)) + amt
			if ck == "works" or ck == "upkeep" or ck == "works_upkeep" or ck == "province_building":
				pb_b["burn_works"] = float(pb_b["burn_works"]) + amt
			elif ck == "stones":
				pb_b["burn_stone"] = float(pb_b["burn_stone"]) + amt
			elif ck == "burn_craft" or ck == "craft_fuel":
				pb_b["burn_craft"] = float(pb_b["burn_craft"]) + amt
			elif ck == "abode" or ck == "burn_abode":
				pb_b["burn_abode"] = float(pb_b["burn_abode"]) + amt
			elif ck == "formation" or ck == "burn_formation":
				pb_b["burn_formation"] = float(pb_b["burn_formation"]) + amt
			elif ck == "array_fees" or ck == "burn_fees":
				pb_b["burn_fees"] = float(pb_b["burn_fees"]) + amt
			elif ck == "heirless" or ck == "burn_heirless":
				pb_b["burn_heirless"] = float(pb_b["burn_heirless"]) + amt
			else:
				pb_b["other"] = float(pb_b["other"]) + amt

		# AC-RE-59: treasuries share of M
		var tr_tot: float = 0.0
		for srec in db.all("sects"):
			if str(srec.get("status", "")) == "active":
				tr_tot += float(srec.get("treasury", 0.0))
		var stash_tot: float = 0.0
		for mrec in db.all(MoneyLedger.TABLE):
			if str(mrec.get("id", "")).begins_with("stash:"):
				stash_tot += float(mrec.get("balance", 0.0))
		if m_now > 0.0:
			var sh: float = tr_tot / m_now
			cal_acc.tr_share_min = minf(float(cal_acc.tr_share_min), sh)
			cal_acc.tr_share_max = maxf(float(cal_acc.tr_share_max), sh)
			cal_acc.tr_share_sum = float(cal_acc.tr_share_sum) + sh
			cal_acc.tr_share_n = int(cal_acc.tr_share_n) + 1
			var m_ex: float = maxf(1.0, m_now - stash_tot)
			var sh_ex: float = tr_tot / m_ex
			cal_acc.tr_share_ex_stash_min = minf(float(cal_acc.tr_share_ex_stash_min), sh_ex)
			cal_acc.tr_share_ex_stash_max = maxf(float(cal_acc.tr_share_ex_stash_max), sh_ex)

		# AC-RE-60: 20-season window treasury hoarding check per active great sect
		var cfg: Dictionary = gd.file(WorldEconomy.FILE)
		var rm_mult: float = float(cfg.money.reserve_mult)
		var stip_by: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
		for srec in db.all("sects"):
			if str(srec.get("kind", "")) != "great" or str(srec.get("status", "")) != "active":
				continue
			var sid: String = str(srec.id)
			var cost: float = float(stip_by.get(sid, 0.0)) + float(srec.get("cash_costs", 0.0))
			var r_code: float = (1.0 + rm_mult) * cost
			var tr_v: float = float(srec.get("treasury", 0.0))
			var excess: float = maxf(0.0, tr_v - r_code)
			var net_inc: float = float(srec.get("gross_income", 0.0)) - cost
			cal_acc.w20_excess[sid] = float(cal_acc.w20_excess.get(sid, 0.0)) + excess
			cal_acc.w20_net[sid] = float(cal_acc.w20_net.get(sid, 0.0)) + net_inc
			cal_acc.w20_r[sid] = float(cal_acc.w20_r.get(sid, 0.0)) + r_code
			cal_acc.w20_n[sid] = int(cal_acc.w20_n.get(sid, 0)) + 1
			if not cal_acc.w20_tr_start.has(sid):
				cal_acc.w20_tr_start[sid] = tr_v
			cal_acc.w20_tr_end[sid] = tr_v
		cal_acc.w20_len = int(cal_acc.w20_len) + 1
		if int(cal_acc.w20_len) >= 20:
			_flush_hoard_window(gd, cal_acc)

	# AC-MK-15 #2: Commons pool >= 2 seasons mission cash & Pawn draw <= 25%
	var mission_est: Dictionary = pre_obs.get("mission_est", {})
	var markets: Array = WorldEconomy._sorted_markets(db)
	for m in markets:
		var msid: String = str(m.sect_id)
		var pool_bal: float = money.balance("pool:" + msid)
		solv_acc.pool_min_bal = minf(float(solv_acc.pool_min_bal), pool_bal)
		var m_cash: float = float(mission_est.get(msid, 0.0))
		if m_cash > 1e-6:
			var cover_s: float = pool_bal / m_cash
			solv_acc.pool_min_seasons_cover = minf(float(solv_acc.pool_min_seasons_cover), cover_s)
			if cover_s < 2.0 - 1e-6:
				solv_acc.pool_below_2s_count = int(solv_acc.pool_below_2s_count) + 1
				var low_s: Array = solv_acc.pool_low_samples
				if low_s.size() < 12:
					var s_w: Dictionary = db.get_record("sects", msid)
					low_s.append({
						"s": season_num, "msid": msid, "pool": snappedf(pool_bal, 0.1),
						"m_cash": snappedf(m_cash, 0.1), "cover": snappedf(cover_s, 0.001),
						"war": not Array(s_w.get("wars", [])).is_empty(),
						"tax": int(s_w.get("dials", {}).get("tax", 2)),
					})
			var srec: Dictionary = db.get_record("sects", msid)
			if not Array(srec.get("wars", [])).is_empty():
				solv_acc.pool_war_min_seasons_cover = minf(float(solv_acc.pool_war_min_seasons_cover), cover_s)
		var pplace: String = str(m.get("primary_market_place_id", m.get("hub_place_id", "")))
		if pplace != "":
			var pstat: Dictionary = _MarketPavilion.pawn_pool_status(gd, db, pplace)
			var ps_start: float = float(pstat.get("pool_start_of_season", 0.0))
			if ps_start >= 1.0:
				var cap_frac: float = float(int(pstat.get("pawn_season_cap", 0))) / ps_start
				var paid_frac: float = float(int(pstat.get("pawn_paid_season", 0))) / ps_start
				solv_acc.pawn_cap_frac_max = maxf(float(solv_acc.pawn_cap_frac_max), cap_frac)
				solv_acc.pawn_paid_frac_max = maxf(float(solv_acc.pawn_paid_frac_max), paid_frac)
				if cap_frac > 0.25 + 1e-6 or paid_frac > 0.25 + 1e-6:
					solv_acc.pawn_cap_breaches = int(solv_acc.pawn_cap_breaches) + 1

		# AC-MK-15 #3: live regional pill & talisman prices
		var cr: Dictionary = m.get("crafted", {})
		for cid in cr:
			var cs: String = str(cid)
			var pv: float = float((cr[cid] as Dictionary).get("p", 1.0))
			if cs.begins_with("pill"):
				solv_acc.pill_p_sum[cs] = float(solv_acc.pill_p_sum.get(cs, 0.0)) + pv
				solv_acc.pill_p_n[cs] = int(solv_acc.pill_p_n.get(cs, 0)) + 1
			elif cs.begins_with("talisman"):
				solv_acc.tal_p_sum[cs] = float(solv_acc.tal_p_sum.get(cs, 0.0)) + pv
				solv_acc.tal_p_n[cs] = int(solv_acc.tal_p_n.get(cs, 0)) + 1

	# AC-MK-15 #4: live settled auctions + pure read-only fair-reserve Great-Seat probe
	for fa in Array(pre_obs.get("firing_aucs", [])):
		var auc: Dictionary = db.get_record(_MarketAuctions.TABLE, str(fa.id))
		if auc.is_empty() or str(auc.get("status", "")) != "settled":
			continue
		var is_gs: bool = bool(fa.is_great_seat)
		for raw_l in Array(auc.get("lots", [])):
			if not (raw_l is Dictionary):
				continue
			var lot: Dictionary = raw_l as Dictionary
			var st: String = str(lot.get("status", ""))
			var v_app: float = maxf(1.0, float(lot.get("v_appraised", 1)))
			var hammer: int = int(lot.get("hammer", 0))
			var res_v: int = int(lot.get("reserve", 1))
			if is_gs:
				solv_acc.live_gs_lots = int(solv_acc.live_gs_lots) + 1
				if st == "sold" and hammer > 0:
					solv_acc.live_gs_sold = int(solv_acc.live_gs_sold) + 1
					solv_acc.live_gs_hammer_ratio_sum = float(solv_acc.live_gs_hammer_ratio_sum) + float(hammer) / v_app
					if hammer > res_v:
						solv_acc.live_gs_multi_bid = int(solv_acc.live_gs_multi_bid) + 1
				if float(res_v) <= 0.90 * v_app + 1.0:
					solv_acc.live_npc_fair_lots = int(solv_acc.live_npc_fair_lots) + 1
					if st == "sold" and hammer > 0:
						solv_acc.live_npc_fair_sold = int(solv_acc.live_npc_fair_sold) + 1
						solv_acc.live_npc_fair_ratio_sum = float(solv_acc.live_npc_fair_ratio_sum) + float(hammer) / v_app
			else:
				solv_acc.live_city_lots = int(solv_acc.live_city_lots) + 1
				if st == "sold" and hammer > 0:
					solv_acc.live_city_sold = int(solv_acc.live_city_sold) + 1

	for fp in Array(pre_obs.get("fair_probes", [])):
		solv_acc.gs_auctions_observed = int(solv_acc.gs_auctions_observed) + 1
		for pl in Array(fp.get("lots", [])):
			var ltier: int = int(pl.tier)
			var lkind: String = str(pl.kind)
			var is_art: bool = lkind == "artifact"
			var bidders: int = int(pl.bidders)
			var hammer: int = int(pl.hammer)
			var ratio: float = float(hammer) / maxf(1.0, float(pl.v_app))
			var bk_map: Dictionary = solv_acc.fair_t4_by_kind if ltier >= 4 else solv_acc.fair_by_kind
			if not bk_map.has(lkind):
				bk_map[lkind] = {"n": 0, "c1": 0, "c2": 0, "ratio_sum": 0.0}
			var bk: Dictionary = bk_map[lkind]
			bk["n"] = int(bk["n"]) + 1
			if hammer > 0 and bidders >= 1:
				bk["c1"] = int(bk["c1"]) + 1
				bk["ratio_sum"] = float(bk["ratio_sum"]) + ratio
				if bidders >= 2:
					bk["c2"] = int(bk["c2"]) + 1
			if ltier >= 4:
				solv_acc.fair_t4_lots = int(solv_acc.fair_t4_lots) + 1
				if is_art:
					solv_acc.fair_t4_art_lots = int(solv_acc.fair_t4_art_lots) + 1
				if hammer > 0 and bidders >= 1:
					solv_acc.fair_t4_cleared_ge1 = int(solv_acc.fair_t4_cleared_ge1) + 1
					solv_acc.fair_t4_ratio_sum = float(solv_acc.fair_t4_ratio_sum) + ratio
					solv_acc.fair_cleared_all_n = int(solv_acc.fair_cleared_all_n) + 1
					solv_acc.fair_cleared_all_ratio_sum = float(solv_acc.fair_cleared_all_ratio_sum) + ratio
					if is_art:
						solv_acc.fair_t4_art_cleared_ge1 = int(solv_acc.fair_t4_art_cleared_ge1) + 1
						solv_acc.fair_t4_art_ratio_sum = float(solv_acc.fair_t4_art_ratio_sum) + ratio
			else:
				solv_acc.fair_t23_lots = int(solv_acc.fair_t23_lots) + 1
				if is_art:
					solv_acc.fair_t23_art_lots = int(solv_acc.fair_t23_art_lots) + 1
				if hammer > 0 and bidders >= 1:
					solv_acc.fair_t23_cleared_ge1 = int(solv_acc.fair_t23_cleared_ge1) + 1
					solv_acc.fair_t23_ratio_sum = float(solv_acc.fair_t23_ratio_sum) + ratio
					solv_acc.fair_cleared_all_n = int(solv_acc.fair_cleared_all_n) + 1
					solv_acc.fair_cleared_all_ratio_sum = float(solv_acc.fair_cleared_all_ratio_sum) + ratio
					if bidders >= 2:
						solv_acc.fair_t23_cleared_ge2 = int(solv_acc.fair_t23_cleared_ge2) + 1
						if is_art:
							solv_acc.fair_t23_art_cleared_ge2 = int(solv_acc.fair_t23_art_cleared_ge2) + 1
							solv_acc.fair_t23_art_ratio_sum = float(solv_acc.fair_t23_art_ratio_sum) + ratio


static func _flush_hoard_window(gd: GameData, cal_acc: Dictionary) -> void:
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var inv_frac: float = float(cfg.money.inv_frac)
	var inv_miss: float = float(cfg.money.inv_miss)
	var goods_frac: float = float(cfg.demand.goods_frac)
	var c_inv: float = inv_miss + (1.0 - inv_miss) * (1.0 - goods_frac)
	var denom: float = maxf(1e-9, c_inv * inv_frac)
	var k_e: float = (1.0 - c_inv * inv_frac) / denom
	for sid in cal_acc.w20_n:
		var n: int = int(cal_acc.w20_n[sid])
		if n <= 0:
			continue
		var mean_ex: float = float(cal_acc.w20_excess.get(sid, 0.0)) / float(n)
		var mean_net: float = float(cal_acc.w20_net.get(sid, 0.0)) / float(n)
		var mean_r: float = float(cal_acc.w20_r.get(sid, 0.0)) / float(n)
		var tr_start: float = float(cal_acc.w20_tr_start.get(sid, 0.0))
		var tr_end: float = float(cal_acc.w20_tr_end.get(sid, 0.0))
		cal_acc.hoard_windows_checked = int(cal_acc.hoard_windows_checked) + 1
		# Hoarding requires accumulating surplus, never flag a draining treasury.
		if mean_net <= 0.0 or tr_end < tr_start:
			continue
		var limit: float = maxf(1.5 * mean_net * k_e, 0.05 * maxf(1.0, mean_r))
		var ratio: float = mean_ex / maxf(1.0, limit)
		cal_acc.hoard_max_ratio = maxf(float(cal_acc.hoard_max_ratio), ratio)
		if mean_ex > limit + 1e-6:
			cal_acc.hoard_violations = int(cal_acc.hoard_violations) + 1
	cal_acc.w20_len = 0
	cal_acc.w20_excess = {}
	cal_acc.w20_net = {}
	cal_acc.w20_r = {}
	cal_acc.w20_n = {}
	cal_acc.w20_tr_start = {}
	cal_acc.w20_tr_end = {}


static func _record_annual_dm(
	cal_acc: Dictionary,
	year_end: int,
	sim_year: int,
	burn_in_years: int,
	m_start: float,
	m_end: float,
	yr_dm: float
) -> void:
	var pct: float = yr_dm * 100.0
	(cal_acc.annual_dm_all as Array).append({
		"sim_year": sim_year,
		"year": year_end,
		"m_start": snappedf(m_start, 0.01),
		"m_end": snappedf(m_end, 0.01),
		"dm_pct": snappedf(pct, 0.001),
	})
	if sim_year > burn_in_years:
		cal_acc.pb_dm_min = minf(float(cal_acc.pb_dm_min), pct)
		cal_acc.pb_dm_max = maxf(float(cal_acc.pb_dm_max), pct)
		cal_acc.pb_dm_seen = true
		if pct < -2.0 or pct > 5.0:
			cal_acc.ac_re_37_violations = int(cal_acc.ac_re_37_violations) + 1


static func _finalize_calibration(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	cal_acc: Dictionary,
	total_seasons: int
) -> Dictionary:
	var pb_n: float = float(maxi(1, int(cal_acc.pb_seasons)))
	var pb_buckets_ps: Dictionary = {}
	for k in cal_acc.pb_buckets:
		pb_buckets_ps[str(k)] = snappedf(float(cal_acc.pb_buckets[k]) / pb_n, 0.1)
	var pb_causes_ps: Dictionary = {}
	for k in cal_acc.pb_causes:
		pb_causes_ps[str(k)] = snappedf(float(cal_acc.pb_causes[k]) / pb_n, 0.1)
	var holders := {"sects": 0.0, "npcs": 0.0, "pools": 0.0, "stashes": 0.0}
	for s in db.all("sects"):
		holders.sects = float(holders.sects) + float(s.get("treasury", 0.0))
	for p in db.living_raw():
		if bool(p.get("alive", true)) and not bool(p.get("is_player", false)):
			holders.npcs = float(holders.npcs) + float(p.get("linh_thach", 0.0))
	for r in db.all(MoneyLedger.TABLE):
		var rid: String = str(r.get("id", ""))
		if rid.begins_with("pool:"):
			holders.pools = float(holders.pools) + float(r.get("balance", 0.0))
		elif rid.begins_with("stash:"):
			holders.stashes = float(holders.stashes) + float(r.get("balance", 0.0))
	var m_end: float = money.money_in_world()
	var tr_n: int = maxi(1, int(cal_acc.tr_share_n))
	return {
		"total_seasons": total_seasons,
		"burn_in_seasons": int(cal_acc.burn_in_seasons),
		"post_burnin_seasons": int(cal_acc.pb_seasons),
		"m0": snappedf(float(cal_acc.m0), 0.1),
		"m_end": snappedf(m_end, 0.1),
		"holders_end": {
			"sects": snappedf(float(holders.sects), 0.1),
			"npcs": snappedf(float(holders.npcs), 0.1),
			"pools": snappedf(float(holders.pools), 0.1),
			"stashes": snappedf(float(holders.stashes), 0.1),
		},
		"d_scale": cal_acc.d_scale,
		"d_scale_min": snappedf(float(cal_acc.d_scale_min), 0.0001),
		"d_scale_max": snappedf(float(cal_acc.d_scale_max), 0.0001),
		"d_scale_in_band": bool(cal_acc.d_scale_in_band),
		"living_min": int(cal_acc.living_min),
		"living_end": _count_living_cultivators(db),
		"gap_max_abs": float(cal_acc.gap_max_abs),
		"post_burnin_dm_min_pct": snappedf(float(cal_acc.pb_dm_min), 0.001) if bool(cal_acc.pb_dm_seen) else 0.0,
		"post_burnin_dm_max_pct": snappedf(float(cal_acc.pb_dm_max), 0.001) if bool(cal_acc.pb_dm_seen) else 0.0,
		"ac_re_37_violations": int(cal_acc.ac_re_37_violations),
		"post_burnin_minted_per_season": snappedf(float(cal_acc.pb_minted) / pb_n, 0.1),
		"post_burnin_burned_per_season": snappedf(float(cal_acc.pb_burned) / pb_n, 0.1),
		"post_burnin_net_per_season": snappedf((float(cal_acc.pb_minted) - float(cal_acc.pb_burned)) / pb_n, 0.1),
		"sink_breakdown_per_season": pb_buckets_ps,
		"burned_by_cause_per_season": pb_causes_ps,
		"treasury_share_min": snappedf(float(cal_acc.tr_share_min), 0.0001) if int(cal_acc.tr_share_n) > 0 else 0.0,
		"treasury_share_max": snappedf(float(cal_acc.tr_share_max), 0.0001) if int(cal_acc.tr_share_n) > 0 else 0.0,
		"treasury_share_mean": snappedf(float(cal_acc.tr_share_sum) / float(tr_n), 0.0001) if int(cal_acc.tr_share_n) > 0 else 0.0,
		"treasury_share_ex_stash_min": snappedf(float(cal_acc.tr_share_ex_stash_min), 0.0001) if int(cal_acc.tr_share_n) > 0 else 0.0,
		"treasury_share_ex_stash_max": snappedf(float(cal_acc.tr_share_ex_stash_max), 0.0001) if int(cal_acc.tr_share_n) > 0 else 0.0,
		"hoard_max_ratio": snappedf(float(cal_acc.hoard_max_ratio), 0.001),
		"hoard_violations": int(cal_acc.hoard_violations),
		"hoard_windows_checked": int(cal_acc.hoard_windows_checked),
		"min_burn_stone_plus_works": snappedf(float(cal_acc.min_stone_plus_works), 0.1) if float(cal_acc.min_stone_plus_works) < INF else 0.0,
		"zero_sink_seasons": int(cal_acc.zero_sink_seasons),
		"ledger_digest": str(cal_acc.ledger_hash),
	}


static func _finalize_solvency(gd: GameData, solv_acc: Dictionary, seasons_count: int) -> Dictionary:
	var pill_means: Dictionary = {}
	for k in solv_acc.pill_p_sum:
		pill_means[str(k)] = float(solv_acc.pill_p_sum[k]) / float(maxi(1, int(solv_acc.pill_p_n.get(k, 1))))
	var tal_means: Dictionary = {}
	for k in solv_acc.tal_p_sum:
		tal_means[str(k)] = float(solv_acc.tal_p_sum[k]) / float(maxi(1, int(solv_acc.tal_p_n.get(k, 1))))

	var t1: Dictionary = solv_acc.tier1_static
	var pill_reg_max: float = 0.0
	for row in Array(t1.get("pills", [])):
		var cid: String = "pill%d" % (int(row.tier) + 1)
		var pm: float = float(pill_means.get(cid, 1.0))
		pill_reg_max = maxf(pill_reg_max, float(row.mult_p1) * pm)
	var tal_slip_reg_max: float = 0.0
	var tal_3slip_reg_max: float = 0.0
	for row in Array(t1.get("talismans_scaled", [])):
		var cid: String = "talisman%d" % mini(4, int(row.tier) + 1)
		var tm: float = float(tal_means.get(cid, 1.0))
		tal_slip_reg_max = maxf(tal_slip_reg_max, float(row.slip_mult_p1) * tm)
		if bool(row.is_slotted):
			tal_3slip_reg_max = maxf(tal_3slip_reg_max, float(row.loadout3_mult_p1) * tm)

	var t4s: Dictionary = solv_acc.t4_uniques_static
	var m0: float = maxf(1.0, float(solv_acc.m0))
	var m_min: float = maxf(1.0, float(solv_acc.m_min))
	var t4_max_v: float = float(t4s.get("max_t4_unique_v", 0.0))
	var t4_bv20_v: float = float(t4s.get("bv20_nonset_t4_unique_v", 0.0))

	var t23_n: int = int(solv_acc.fair_t23_lots)
	var t23_c2: int = int(solv_acc.fair_t23_cleared_ge2)
	var t23_c1: int = int(solv_acc.fair_t23_cleared_ge1)
	var t4_n: int = int(solv_acc.fair_t4_lots)
	var t4_c1: int = int(solv_acc.fair_t4_cleared_ge1)
	var clr_all_n: int = int(solv_acc.fair_cleared_all_n)
	var live_gs_n: int = int(solv_acc.live_gs_lots)
	var live_gs_s: int = int(solv_acc.live_gs_sold)
	return {
		"seasons": seasons_count,
		"gap_max_abs": float(solv_acc.gap_max_abs),
		"pool_min_bal": snappedf(float(solv_acc.pool_min_bal), 0.1) if float(solv_acc.pool_min_bal) < INF else 0.0,
		"pool_min_seasons_cover": snappedf(float(solv_acc.pool_min_seasons_cover), 0.001) if float(solv_acc.pool_min_seasons_cover) < INF else 0.0,
		"pool_war_min_seasons_cover": snappedf(float(solv_acc.pool_war_min_seasons_cover), 0.001) if float(solv_acc.pool_war_min_seasons_cover) < INF else -1.0,
		"pool_below_2s_count": int(solv_acc.pool_below_2s_count),
		"pool_low_samples": solv_acc.pool_low_samples,
		"pawn_cap_frac_max": snappedf(float(solv_acc.pawn_cap_frac_max), 0.0001),
		"pawn_paid_frac_max": snappedf(float(solv_acc.pawn_paid_frac_max), 0.0001),
		"pawn_cap_breaches": int(solv_acc.pawn_cap_breaches),
		"tier1_pills_p1_min": snappedf(float(t1.pill_min_p1), 0.001),
		"tier1_pills_p1_max": snappedf(float(t1.pill_max_p1), 0.001),
		"tier1_pills_reg_mean_max": snappedf(pill_reg_max, 0.001),
		"tier1_talisman_slip_p1_min": snappedf(float(t1.tal_slip_min_p1), 0.001),
		"tier1_talisman_slip_p1_max": snappedf(float(t1.tal_slip_max_p1), 0.001),
		"tier1_talisman_3slip_p1_min": snappedf(float(t1.tal_3slip_min_p1), 0.001),
		"tier1_talisman_3slip_p1_max": snappedf(float(t1.tal_3slip_max_p1), 0.001),
		"tier1_talisman_slip_reg_mean_max": snappedf(tal_slip_reg_max, 0.001),
		"tier1_talisman_3slip_reg_mean_max": snappedf(tal_3slip_reg_max, 0.001),
		"gs_auctions_observed": int(solv_acc.gs_auctions_observed),
		"live_gs_lots": live_gs_n,
		"live_gs_sold": live_gs_s,
		"live_gs_clear_pct": snappedf(100.0 * float(live_gs_s) / float(maxi(1, live_gs_n)), 0.1),
		"live_gs_hammer_ratio_mean": snappedf(float(solv_acc.live_gs_hammer_ratio_sum) / float(maxi(1, live_gs_s)), 0.001) if live_gs_s > 0 else 0.0,
		"live_city_lots": int(solv_acc.live_city_lots),
		"live_city_sold": int(solv_acc.live_city_sold),
		"live_npc_fair_lots": int(solv_acc.live_npc_fair_lots),
		"live_npc_fair_sold": int(solv_acc.live_npc_fair_sold),
		"fair_t23_lots": t23_n,
		"fair_t23_cleared_ge2": t23_c2,
		"fair_t23_clear_ge2_pct": snappedf(100.0 * float(t23_c2) / float(maxi(1, t23_n)), 0.1),
		"fair_t23_clear_ge1_pct": snappedf(100.0 * float(t23_c1) / float(maxi(1, t23_n)), 0.1),
		"fair_t23_hammer_ratio_mean": snappedf(float(solv_acc.fair_t23_ratio_sum) / float(maxi(1, t23_c1)), 0.001) if t23_c1 > 0 else 0.0,
		"fair_t23_art_lots": int(solv_acc.fair_t23_art_lots),
		"fair_t23_art_cleared_ge2": int(solv_acc.fair_t23_art_cleared_ge2),
		"fair_t4_lots": t4_n,
		"fair_t4_cleared_ge1": t4_c1,
		"fair_t4_clear_ge1_pct": snappedf(100.0 * float(t4_c1) / float(maxi(1, t4_n)), 0.1),
		"fair_t4_hammer_ratio_mean": snappedf(float(solv_acc.fair_t4_ratio_sum) / float(maxi(1, t4_c1)), 0.001) if t4_c1 > 0 else 0.0,
		"fair_t4_art_lots": int(solv_acc.fair_t4_art_lots),
		"fair_t4_art_cleared_ge1": int(solv_acc.fair_t4_art_cleared_ge1),
		"fair_by_kind": solv_acc.fair_by_kind,
		"fair_t4_by_kind": solv_acc.fair_t4_by_kind,
		"fair_hammer_ratio_mean_all": snappedf(float(solv_acc.fair_cleared_all_ratio_sum) / float(maxi(1, clr_all_n)), 0.001) if clr_all_n > 0 else 0.0,
		"t4_unique_max_v": t4_max_v,
		"t4_unique_max_pct_of_min_m": snappedf(100.0 * t4_max_v / m_min, 0.01),
		"t4_unique_bv20_nonset_v": t4_bv20_v,
		"t4_unique_bv20_pct_of_m0": snappedf(100.0 * t4_bv20_v / m0, 0.01),
		"t4_unique_over_45pct_count": 1 if (t4_max_v / m_min) > 0.45 else 0,
	}


static func _compute_tier1_affordability_static(gd: GameData) -> Dictionary:
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	var m_base: float = float(cfg.money.mission_base)
	var m_scale: Array = cfg.money.mission_scale
	var mp: Array = []
	for s in m_scale:
		mp.append(m_base * float(s))
	var rmap := {"luyen_khi": 0, "truc_co": 1, "ket_dan": 2, "nguyen_anh": 3, "hoa_than": 4}
	var pills: Array = []
	var pill_min: float = INF
	var pill_max: float = 0.0
	for r in gd.recipes():
		if not (r is Dictionary):
			continue
		var eff_v: Variant = r.get("effect", null)
		var eff: Dictionary = eff_v as Dictionary if eff_v is Dictionary else {}
		if str(eff.get("type", "")) == "breakthrough" or eff.has("max_uses"):
			continue
		var price: float = float(r.get("price", 1))
		var ti: int = int(rmap.get(str(eff.get("realm_scale", "")), 0 if price < 50.0 else 1))
		ti = clampi(ti, 0, mp.size() - 1)
		var buy_p: float = float(EconomyRules.buy_price(cfg, price, 1.0, false, "city"))
		var mult: float = buy_p / maxf(1.0, float(mp[ti]))
		pill_min = minf(pill_min, mult)
		pill_max = maxf(pill_max, mult)
		pills.append({"id": str(r.get("id", "")), "tier": ti, "buy_p1": buy_p, "mult_p1": mult})

	var tal_rows: Array = []
	var slip_min: float = INF
	var slip_max: float = 0.0
	var load3_min: float = INF
	var load3_max: float = 0.0
	if gd.registry != null and gd.registry.has_file("crafting_talismans"):
		var tf: Dictionary = gd.file("crafting_talismans")
		var vs: Array = Array(tf.get("talisman_value_scale", [1, 6, 35, 200, 1200]))
		for td_v in Array(tf.get("talismans", [])):
			if not (td_v is Dictionary):
				continue
			var td: Dictionary = td_v as Dictionary
			var tid: String = str(td.get("id", ""))
			if tid == "" or tid == "pha_canh" or bool(td.get("is_phu_bao", false)) or not bool(td.get("market_shelved", true)) or bool(td.get("requires_pattern", false)):
				continue
			if str(td.get("tier_mode", "scaled")) != "scaled":
				continue
			var cat: String = str(td.get("category", ""))
			var is_slotted: bool = (cat == "slotted_combat")
			var bv: float = float(td.get("base_value", td.get("value", 4)))
			for ti in mini(5, mini(vs.size(), mp.size())):
				var v_t: float = bv * float(vs[ti])
				var buy_t: float = float(EconomyRules.buy_price(cfg, v_t, 1.0, false, "city"))
				var smult: float = buy_t / maxf(1.0, float(mp[ti]))
				slip_min = minf(slip_min, smult)
				slip_max = maxf(slip_max, smult)
				if is_slotted:
					load3_min = minf(load3_min, 3.0 * smult)
					load3_max = maxf(load3_max, 3.0 * smult)
				tal_rows.append({
					"id": tid, "tier": ti, "is_slotted": is_slotted,
					"slip_mult_p1": smult, "loadout3_mult_p1": 3.0 * smult,
				})
	return {
		"pills": pills,
		"pill_min_p1": pill_min if pill_min < INF else 0.0,
		"pill_max_p1": pill_max,
		"talismans_scaled": tal_rows,
		"tal_slip_min_p1": slip_min if slip_min < INF else 0.0,
		"tal_slip_max_p1": slip_max,
		"tal_3slip_min_p1": load3_min if load3_min < INF else 0.0,
		"tal_3slip_max_p1": load3_max,
	}


static func _compute_t4_unique_bounds(gd: GameData) -> Dictionary:
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var cm: Array = Array(app_cfg.get("tier2_class_mult", [1.0, 1.2, 1.45]))
	var u_mult: float = float(cm[2]) if cm.size() > 2 else 1.45
	var set_b: float = float(app_cfg.get("set_piece_bonus", 0.15))
	var af: Dictionary = gd.artifacts_file()
	var tiers: Array = Array(af.get("tiers", []))
	var grades: Array = Array(af.get("grades", []))
	var t4_scale: float = float((tiers[4] as Dictionary).get("value_scale", 3000.0)) if tiers.size() > 4 else 3000.0
	var g4_mult: float = float((grades[4] as Dictionary).get("value_mult", 4.0)) if grades.size() > 4 else 4.0
	var max_bv: float = 20.0
	for b in Array(af.get("bases", [])):
		if b is Dictionary:
			max_bv = maxf(max_bv, float((b as Dictionary).get("base_value", 20)))
	var bv20_nonset: float = 20.0 * t4_scale * g4_mult * u_mult
	var max_set: float = max_bv * t4_scale * g4_mult * u_mult * (1.0 + set_b)
	return {
		"bv20_nonset_t4_unique_v": bv20_nonset,
		"max_t4_unique_v": max_set,
	}


static func _count_living_cultivators(db: WorldDB) -> int:
	var n: int = 0
	for p in db.living_raw():
		if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)):
			n += 1
	return n


static func _render_calibration_solvency_markdown(cal: Dictionary, solv: Dictionary) -> Array:
	var lines: Array = [
		"",
		"## Calibration & Solvency Summary (AC-RE-37/51/59..61, AC-MK-15)",
		"",
		"- **AC-RE-37 (seasons %d–%d):** annual ΔM/M [%.2f%%, %.2f%%] (violations: %d); M %.0f -> %.0f; holders %s" % [
			int(cal.burn_in_seasons) + 1, int(cal.total_seasons),
			float(cal.post_burnin_dm_min_pct), float(cal.post_burnin_dm_max_pct),
			int(cal.ac_re_37_violations), float(cal.m0), float(cal.m_end), str(cal.holders_end),
		],
		"- **AC-RE-51 (`d_scale`):** %s (range %.3f..%.3f; in [0.5, 3.0]: %s)" % [
			str(cal.d_scale), float(cal.d_scale_min), float(cal.d_scale_max), str(cal.d_scale_in_band),
		],
		"- **AC-RE-59..61 (hoarding & sinks):** treasury share [%.1f%%, %.1f%%] (ex-stash [%.1f%%, %.1f%%]); max hoard ratio %.3f (violations %d / %d windows); min(stone+works) %.1f; living min %d" % [
			float(cal.treasury_share_min) * 100.0, float(cal.treasury_share_max) * 100.0,
			float(cal.treasury_share_ex_stash_min) * 100.0, float(cal.treasury_share_ex_stash_max) * 100.0,
			float(cal.hoard_max_ratio), int(cal.hoard_violations), int(cal.hoard_windows_checked),
			float(cal.min_burn_stone_plus_works), int(cal.living_min),
		],
		"- **Post-burn-in sinks/season:** minted %.1f, burned %.1f (net %.1f) | buckets %s" % [
			float(cal.post_burnin_minted_per_season), float(cal.post_burnin_burned_per_season),
			float(cal.post_burnin_net_per_season), str(cal.sink_breakdown_per_season),
		],
		"- **AC-MK-15 (%d seasons):** |gap|_max=%s; pool min cover=%.2fs (war=%.2fs, <2s=%d); max Pawn cap=%.2f%% (breaches=%d); pills p=1 [%.2f..%.2f]x (reg max %.2f); tal slip [%.2f..%.2f]x / 3-slip [%.2f..%.2f]x (reg max %.2f/%.2f)" % [
			int(solv.seasons), String.num_scientific(float(solv.gap_max_abs)),
			float(solv.pool_min_seasons_cover), float(solv.pool_war_min_seasons_cover), int(solv.pool_below_2s_count),
			float(solv.pawn_cap_frac_max) * 100.0, int(solv.pawn_cap_breaches),
			float(solv.tier1_pills_p1_min), float(solv.tier1_pills_p1_max), float(solv.tier1_pills_reg_mean_max),
			float(solv.tier1_talisman_slip_p1_min), float(solv.tier1_talisman_slip_p1_max),
			float(solv.tier1_talisman_3slip_p1_min), float(solv.tier1_talisman_3slip_p1_max),
			float(solv.tier1_talisman_slip_reg_mean_max), float(solv.tier1_talisman_3slip_reg_mean_max),
		],
		"- **AC-MK-15 Great-Seat Auctions:** observed %d | live %d/%d sold (%.1f%%, hammer %.2fx) | fair-reserve T2-T3 %d/%d >=2 bidders (%.1f%%, hammer %.2fx) | fair-reserve T4 %d/%d >=1 bidder (%.1f%%, hammer %.2fx) | T4 unique max %.2f%% of min(M), bv20 %.2f%% of M_0" % [
			int(solv.gs_auctions_observed), int(solv.live_gs_sold), int(solv.live_gs_lots),
			float(solv.live_gs_clear_pct), float(solv.live_gs_hammer_ratio_mean),
			int(solv.fair_t23_cleared_ge2), int(solv.fair_t23_lots), float(solv.fair_t23_clear_ge2_pct), float(solv.fair_t23_hammer_ratio_mean),
			int(solv.fair_t4_cleared_ge1), int(solv.fair_t4_lots), float(solv.fair_t4_clear_ge1_pct), float(solv.fair_t4_hammer_ratio_mean),
			float(solv.t4_unique_max_pct_of_min_m), float(solv.t4_unique_bv20_pct_of_m0),
		],
		"- **Ledger digest (AC-RE-43):** `%s`" % str(cal.ledger_digest),
	]
	return lines


# ==============================================================================
# Great Projects (System #49, AC-GP-03 / AC-GP-15 / AC-GP-21) Read-Only Observer
# ==============================================================================

const _GP_YEAR0_UPKEPT_KEYS := ["thien_xu", "lac_ha", "tung_dao", "thai_chi"]


static func _init_gp_acc(gd: GameData, db: WorldDB) -> Dictionary:
	var sect_key_by_id: Dictionary = {}
	var sect_id_by_key: Dictionary = {}
	var sect_kind_by_id: Dictionary = {}
	var sect_name_by_id: Dictionary = {}
	var treasury_y0_by_id: Dictionary = {}
	for s_v in db.all("sects"):
		if not (s_v is Dictionary):
			continue
		var s: Dictionary = s_v as Dictionary
		var sid: String = str(s.get("id", ""))
		var skey: String = str(s.get("key", ""))
		sect_key_by_id[sid] = skey
		if skey != "":
			sect_id_by_key[skey] = sid
		sect_kind_by_id[sid] = str(s.get("kind", ""))
		sect_name_by_id[sid] = str(s.get("name", sid))
		treasury_y0_by_id[sid] = float(s.get("treasury", 0.0))

	var y0_place_ids: Dictionary = {}
	var y0_upkept_holders: Dictionary = {}
	for key in _GP_YEAR0_UPKEPT_KEYS:
		var sid: String = str(sect_id_by_key.get(key, ""))
		var gp_due_y0: float = GreatProjects.sect_upkeep_due(gd, db, sid) if sid != "" else 0.0
		y0_upkept_holders[key] = {
			"sect_id": sid,
			"sect_kind": str(sect_kind_by_id.get(sid, "")),
			"treasury_y0": snappedf(float(treasury_y0_by_id.get(sid, 0.0)), 0.1),
			"gp_works_due_s1": snappedf(gp_due_y0, 0.1),
			"s1_gross_income": 0.0,
			"s1_stipends": 0.0,
			"s1_cash_costs": 0.0,
			"s1_net_surplus_post": 0.0,
			"s1_net_surplus_pre_gp": 0.0,
			"s1_gp_due_pct_net_pre_gp": 0.0,
			"s1_gp_due_pct_treasury_y0": snappedf(100.0 * gp_due_y0 / maxf(1.0, float(treasury_y0_by_id.get(sid, 0.0))), 0.01),
			"s1_to_s4_max_unpaid": 0,
			"s1_to_s4_all_intact": true,
			"s1_to_s4_unpaid_samples": [],
		}
	for rec_v in db.all(GreatProjects.TABLE):
		if rec_v is Dictionary:
			y0_place_ids[str((rec_v as Dictionary).get("place_id", (rec_v as Dictionary).get("id", "")))] = true

	return {
		"sect_key_by_id": sect_key_by_id,
		"sect_id_by_key": sect_id_by_key,
		"sect_kind_by_id": sect_kind_by_id,
		"sect_name_by_id": sect_name_by_id,
		"y0_place_ids": y0_place_ids,
		"y0_upkept_holders": y0_upkept_holders,
		"gap_zero_seasons": 0,
		"gap_nonzero_seasons": 0,
		"gap_max_abs": 0.0,
		"sect_gross_sum": {},
		"sect_gross_n": {},
		"sect_peak_r": {},
		"sect_peak_r_place": {},
		"peak_r_overall": 0,
		"peak_gp_count": db.count(GreatProjects.TABLE),
	}


static func _post_tick_observe_gp(
	gd: GameData,
	db: WorldDB,
	season_num: int,
	sc: Dictionary,
	gp_acc: Dictionary
) -> void:
	var gap_abs: float = absf(float(sc.get("gap", 0.0)))
	gp_acc.gap_max_abs = maxf(float(gp_acc.gap_max_abs), gap_abs)
	if gap_abs <= 1e-6:
		gp_acc.gap_zero_seasons = int(gp_acc.gap_zero_seasons) + 1
	else:
		gp_acc.gap_nonzero_seasons = int(gp_acc.gap_nonzero_seasons) + 1

	# Track every active sect's seasonal gross income (for mean gross <= 35,000 LT/s tiering).
	var gross_sum: Dictionary = gp_acc.sect_gross_sum
	var gross_n: Dictionary = gp_acc.sect_gross_n
	for s_v in db.all("sects"):
		if not (s_v is Dictionary):
			continue
		var s: Dictionary = s_v as Dictionary
		var sid: String = str(s.get("id", ""))
		if not gp_acc.sect_name_by_id.has(sid):
			gp_acc.sect_name_by_id[sid] = str(s.get("name", sid))
			gp_acc.sect_kind_by_id[sid] = str(s.get("kind", ""))
			gp_acc.sect_key_by_id[sid] = str(s.get("key", ""))
		if str(s.get("status", "")) == "active":
			gross_sum[sid] = float(gross_sum.get(sid, 0.0)) + float(s.get("gross_income", 0.0))
			gross_n[sid] = int(gross_n.get(sid, 0)) + 1

	# Season 1..4 Year-0 Upkept holder solvency observation (AC-GP-03 / AC-GP-21).
	if season_num >= 1 and season_num <= 4:
		var stip_by: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
		var gf: float = float(gd.file(WorldEconomy.FILE).get("demand", {}).get("goods_frac", 0.5)) if gd.registry.has_file(WorldEconomy.FILE) else 0.5
		for key in _GP_YEAR0_UPKEPT_KEYS:
			var h: Dictionary = gp_acc.y0_upkept_holders[key]
			var sid: String = str(h.sect_id)
			if sid == "":
				continue
			if season_num == 1:
				var srec: Dictionary = db.peek_record("sects", sid)
				var g_inc: float = float(srec.get("gross_income", 0.0))
				var stip: float = float(stip_by.get(sid, 0.0))
				var ccost: float = float(srec.get("cash_costs", 0.0))
				var gp_due: float = float(h.gp_works_due_s1)
				var gp_cash_due: float = gp_due * maxf(1.0 - gf, 0.0)
				var net_post: float = g_inc - (stip + ccost)
				var net_pre_gp: float = net_post + gp_cash_due
				h.s1_gross_income = snappedf(g_inc, 0.1)
				h.s1_stipends = snappedf(stip, 0.1)
				h.s1_cash_costs = snappedf(ccost, 0.1)
				h.s1_net_surplus_post = snappedf(net_post, 0.1)
				h.s1_net_surplus_pre_gp = snappedf(net_pre_gp, 0.1)
				h.s1_gp_due_pct_net_pre_gp = snappedf(100.0 * gp_due / maxf(1.0, net_pre_gp), 0.01)
			for rec_v in db.all(GreatProjects.TABLE):
				if not (rec_v is Dictionary):
					continue
				var rec: Dictionary = rec_v as Dictionary
				var kind: String = str(rec.get("kind", ""))
				if not GreatProjects.is_upkept(gd, kind):
					continue
				var pid: String = str(rec.get("place_id", rec.get("id", "")))
				var place: Dictionary = db.peek_record("places", pid)
				var prov: Dictionary = db.peek_record(Provinces.TABLE, str(rec.get("province_id", place.get("province_id", ""))))
				if GreatProjects.gp_holder(db, place, prov, rec) != sid:
					continue
				var unp: int = int(rec.get("unpaid_seasons", 0))
				var st_state: String = str(rec.get("standing_state", ""))
				h.s1_to_s4_max_unpaid = maxi(int(h.s1_to_s4_max_unpaid), unp)
				if st_state != GreatProjects.STANDING_INTACT or unp > 0:
					h.s1_to_s4_all_intact = false
					(h.s1_to_s4_unpaid_samples as Array).append({"s": season_num, "place_id": pid, "unpaid": unp, "standing": st_state})

	# Track peak Refinement R per holding sect across all 400 seasons.
	var gp_cnt: int = db.count(GreatProjects.TABLE)
	gp_acc.peak_gp_count = maxi(int(gp_acc.peak_gp_count), gp_cnt)
	var peak_r: Dictionary = gp_acc.sect_peak_r
	var peak_place: Dictionary = gp_acc.sect_peak_r_place
	for rec_v in db.all(GreatProjects.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var r_val: int = int(rec.get("refinement", 0))
		if r_val > int(gp_acc.peak_r_overall):
			gp_acc.peak_r_overall = r_val
		if r_val <= 0:
			continue
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		var place: Dictionary = db.peek_record("places", pid)
		var prov: Dictionary = db.peek_record(Provinces.TABLE, str(rec.get("province_id", place.get("province_id", ""))))
		var holder: String = GreatProjects.gp_holder(db, place, prov, rec)
		if holder != "" and not holder.begins_with("player:"):
			if r_val > int(peak_r.get(holder, 0)):
				peak_r[holder] = r_val
				peak_place[holder] = "%s(%s)" % [pid, str(rec.get("kind", ""))]


static func _finalize_gp(gd: GameData, db: WorldDB, gp_acc: Dictionary, total_seasons: int) -> Dictionary:
	var y0_pids: Dictionary = gp_acc.y0_place_ids
	var total_recs: int = 0
	var founded_after_y0: int = 0
	var completed_recs: int = 0
	var refined_recs: int = 0
	var intact_recs: int = 0
	var unpaid_recs: int = 0
	var damaged_recs: int = 0
	var unbuilt_recs: int = 0
	var final_max_r: int = 0
	var top_projects: Array = []

	var gross_sum: Dictionary = gp_acc.sect_gross_sum
	var gross_n: Dictionary = gp_acc.sect_gross_n
	var mean_gross_by_sid: Dictionary = {}
	for sid in gross_n:
		var n: int = int(gross_n[sid])
		if n > 0:
			mean_gross_by_sid[sid] = float(gross_sum.get(sid, 0.0)) / float(n)

	for rec_v in GreatProjects.sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		total_recs += 1
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		var kind: String = str(rec.get("kind", ""))
		var stg: int = int(rec.get("stage", 0))
		var n_k: int = GreatProjects.stage_count(gd, kind)
		var r_val: int = int(rec.get("refinement", 0))
		var ss: String = str(rec.get("standing_state", ""))
		if not y0_pids.has(pid):
			founded_after_y0 += 1
		if stg >= n_k and n_k > 0:
			completed_recs += 1
		if r_val >= 1:
			refined_recs += 1
		if r_val > final_max_r:
			final_max_r = r_val
		if ss == GreatProjects.STANDING_INTACT:
			intact_recs += 1
		elif ss == GreatProjects.STANDING_UNPAID:
			unpaid_recs += 1
		elif ss == GreatProjects.STANDING_DAMAGED:
			damaged_recs += 1
		else:
			unbuilt_recs += 1
		var place: Dictionary = db.peek_record("places", pid)
		var prov: Dictionary = db.peek_record(Provinces.TABLE, str(rec.get("province_id", place.get("province_id", ""))))
		var holder: String = GreatProjects.gp_holder(db, place, prov, rec)
		top_projects.append({
			"place_id": pid,
			"cid": int(rec.get("continent_id", -1)),
			"kind": kind,
			"stage": stg,
			"n_k": n_k,
			"refinement": r_val,
			"standing": ss,
			"work_phase": str(rec.get("work_phase", "")),
			"holder": holder,
			"holder_name": str(gp_acc.sect_name_by_id.get(holder, holder)),
			"holder_mean_gross": snappedf(float(mean_gross_by_sid.get(holder, 0.0)), 0.1),
		})
	top_projects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.refinement) != int(b.refinement):
			return int(a.refinement) > int(b.refinement)
		if int(a.stage) != int(b.stage):
			return int(a.stage) > int(b.stage)
		return int(a.cid) < int(b.cid))

	var max_r_le_35k: int = 0
	var max_r_le_35k_holder: String = ""
	var le_35k_over_r5: Array = []
	var peak_r_by_sect: Dictionary = gp_acc.sect_peak_r
	var refined_sects_summary: Array = []
	for sid in peak_r_by_sect:
		var pr: int = int(peak_r_by_sect[sid])
		var mg: float = float(mean_gross_by_sid.get(sid, 0.0))
		refined_sects_summary.append({
			"sect_id": sid,
			"key": str(gp_acc.sect_key_by_id.get(sid, "")),
			"name": str(gp_acc.sect_name_by_id.get(sid, sid)),
			"kind": str(gp_acc.sect_kind_by_id.get(sid, "")),
			"mean_gross": snappedf(mg, 0.1),
			"peak_r": pr,
			"peak_place": str(gp_acc.sect_peak_r_place.get(sid, "")),
		})
		if mg <= 35000.0:
			if pr > max_r_le_35k:
				max_r_le_35k = pr
				max_r_le_35k_holder = "%s (%.1f LT/s)" % [str(gp_acc.sect_name_by_id.get(sid, sid)), mg]
			if pr > 5:
				le_35k_over_r5.append({"sect_id": sid, "mean_gross": snappedf(mg, 0.1), "peak_r": pr})
	refined_sects_summary.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.peak_r) != int(b.peak_r):
			return int(a.peak_r) > int(b.peak_r)
		return float(a.mean_gross) > float(b.mean_gross))

	return {
		"total_seasons": total_seasons,
		"gap_zero_seasons": int(gp_acc.gap_zero_seasons),
		"gap_nonzero_seasons": int(gp_acc.gap_nonzero_seasons),
		"gap_max_abs": float(gp_acc.gap_max_abs),
		"year0_upkept_holders": gp_acc.y0_upkept_holders,
		"total_gp_end": total_recs,
		"peak_gp_count": int(gp_acc.peak_gp_count),
		"year0_gp_count": y0_pids.size(),
		"founded_after_year0": founded_after_y0,
		"completed_end": completed_recs,
		"refined_end": refined_recs,
		"intact_end": intact_recs,
		"unpaid_end": unpaid_recs,
		"damaged_end": damaged_recs,
		"unbuilt_end": unbuilt_recs,
		"peak_r_overall": int(gp_acc.peak_r_overall),
		"final_max_r": final_max_r,
		"max_r_npc_le_35k": max_r_le_35k,
		"max_r_npc_le_35k_holder": max_r_le_35k_holder,
		"npc_le_35k_over_r5_count": le_35k_over_r5.size(),
		"npc_le_35k_over_r5": le_35k_over_r5,
		"refined_sects": refined_sects_summary.slice(0, 12),
		"top_projects": top_projects.slice(0, 12),
	}


static func _render_gp_markdown(gp: Dictionary) -> Array:
	var lines: Array = [
		"",
		"## Great Projects Summary (System #49, AC-GP-03 / AC-GP-15 / AC-GP-21)",
		"",
		"- **Formula H |gap| == 0:** %d/%d seasons (nonzero=%d, max |gap|=%s)" % [
			int(gp.gap_zero_seasons), int(gp.total_seasons), int(gp.gap_nonzero_seasons),
			String.num_scientific(float(gp.gap_max_abs)),
		],
		"- **Monuments at end:** total=%d (Year-0=%d, newly founded=%d, peak=%d) | completed=%d, refined(R>=1)=%d | standing: intact=%d, unpaid=%d, damaged=%d, unbuilt=%d" % [
			int(gp.total_gp_end), int(gp.year0_gp_count), int(gp.founded_after_year0), int(gp.peak_gp_count),
			int(gp.completed_end), int(gp.refined_end), int(gp.intact_end), int(gp.unpaid_end),
			int(gp.damaged_end), int(gp.unbuilt_end),
		],
		"- **Refinement bounds (400 seasons):** peak R overall=%d (final max R=%d) | max NPC R (mean gross <= 35,000 LT/s)=%d (%s) | >R=5 violations=%d" % [
			int(gp.peak_r_overall), int(gp.final_max_r), int(gp.max_r_npc_le_35k),
			str(gp.max_r_npc_le_35k_holder) if str(gp.max_r_npc_le_35k_holder) != "" else "none",
			int(gp.npc_le_35k_over_r5_count),
		],
		"- **Year-0 Upkept Holders (Seasons 1..4 solvency):**",
	]
	for key in _GP_YEAR0_UPKEPT_KEYS:
		var h: Dictionary = gp.year0_upkept_holders.get(key, {})
		lines.append("  - `%s` (%s): GP works_due=%.1f | S1 net_pre_gp=%.1f (%.2f%%) | treasury_y0=%.1f (%.2f%%) | S1..4 max_unpaid=%d (all_intact=%s)" % [
			key, str(h.get("sect_kind", "")), float(h.get("gp_works_due_s1", 0.0)),
			float(h.get("s1_net_surplus_pre_gp", 0.0)), float(h.get("s1_gp_due_pct_net_pre_gp", 0.0)),
			float(h.get("treasury_y0", 0.0)), float(h.get("s1_gp_due_pct_treasury_y0", 0.0)),
			int(h.get("s1_to_s4_max_unpaid", 0)), str(h.get("s1_to_s4_all_intact", false)),
		])
	return lines


# ==============================================================================
# S8.3 Agency Breakdown & Telemetry Observer (EPIC-NA-01 Story 3.3)
# ==============================================================================

static func _build_kind() -> String:
	if OS.has_feature("template"):
		return "release_template" if OS.has_feature("release") else "debug_template"
	return "editor_debug"


static func _backend_kind() -> String:
	return "native" if WorldSimBackend.is_native_available() else "gdscript_oracle"


static func _init_s8_3_acc() -> Dictionary:
	return {
		"seasons": 0,
		"eval_ms_sum": 0.0,
		"travel_ms_sum": 0.0,
		"coloc_ms_sum": 0.0,
		"arcs_ms_sum": 0.0,
		"total_s8_3_ms_sum": 0.0,
		"s8_natal_sync_ms_sum": 0.0,
		"s8b_ties_ms_sum": 0.0,
		"total_arrivals": 0,
		"total_traveled_started": 0,
		"total_coloc_encounters": 0,
		"total_duels": 0,
		"total_deaths": 0,
	}


static func _read_s8_3_ms(td: Dictionary, step_prof: Dictionary, ms_key: String, us_key: String, prof_key: String) -> float:
	if td.has(ms_key):
		return maxf(0.0, float(td.get(ms_key, 0.0)))
	if td.has(us_key):
		return maxf(0.0, float(td.get(us_key, 0.0)) / 1000.0)
	if step_prof.has(prof_key):
		return maxf(0.0, float(int(step_prof.get(prof_key, 0))) / 1000.0)
	return 0.0


static func _observe_s8_3_tick(ticker: WorldTicker, step_prof: Dictionary, acc: Dictionary) -> void:
	var raw_v: Variant = ticker.get("last_s8_3_timing") if ticker != null else null
	var td: Dictionary = raw_v as Dictionary if raw_v is Dictionary else {}
	var eval_ms: float = _read_s8_3_ms(td, step_prof, "eval_ms", "eval_us", "S8_3_eval_us")
	var travel_ms: float = _read_s8_3_ms(td, step_prof, "travel_ms", "travel_us", "S8_3_travel_us")
	var coloc_ms: float = _read_s8_3_ms(td, step_prof, "coloc_ms", "coloc_us", "S8_3_coloc_us")
	var arcs_ms: float = _read_s8_3_ms(td, step_prof, "arcs_ms", "arcs_us", "S8_3_arcs_us")
	var total_ms: float = _read_s8_3_ms(td, step_prof, "total_s8_3_ms", "total_s8_3_us", "S8_3_agency")
	if total_ms <= 0.0 and (eval_ms > 0.0 or travel_ms > 0.0 or coloc_ms > 0.0 or arcs_ms > 0.0):
		total_ms = eval_ms + travel_ms + coloc_ms + arcs_ms
	var natal_ms: float = _read_s8_3_ms(td, step_prof, "s8_natal_sync_ms", "s8_natal_sync_us", "S8_natal_sync")
	var s8b_ties_ms: float = _read_s8_3_ms(td, step_prof, "s8b_ties_ms", "s8b_ties_us", "S8b_ties")
	var arrivals: int = 0
	if td.has("arrived_count"):
		arrivals = maxi(0, int(td.get("arrived_count", 0)))
	elif td.has("arrivals"):
		var av: Variant = td.get("arrivals", 0)
		arrivals = (av as Array).size() if av is Array else maxi(0, int(av))
	elif td.has("arrived"):
		var av2: Variant = td.get("arrived", 0)
		arrivals = (av2 as Array).size() if av2 is Array else maxi(0, int(av2))
	elif td.has("total_arrivals"):
		arrivals = maxi(0, int(td.get("total_arrivals", 0)))
	var started: int = maxi(0, int(td.get("traveled_started", 0)))
	var coloc_enc: int = 0
	if td.has("coloc_encounters"):
		coloc_enc = maxi(0, int(td.get("coloc_encounters", 0)))
	elif td.has("encounters"):
		coloc_enc = maxi(0, int(td.get("encounters", 0)))
	elif td.has("total_coloc_encounters"):
		coloc_enc = maxi(0, int(td.get("total_coloc_encounters", 0)))
	var duels: int = maxi(0, int(td.get("duels", 0)))
	var deaths: int = maxi(0, int(td.get("deaths", 0)))

	acc.seasons = int(acc.seasons) + 1
	acc.eval_ms_sum = float(acc.eval_ms_sum) + eval_ms
	acc.travel_ms_sum = float(acc.travel_ms_sum) + travel_ms
	acc.coloc_ms_sum = float(acc.coloc_ms_sum) + coloc_ms
	acc.arcs_ms_sum = float(acc.arcs_ms_sum) + arcs_ms
	acc.total_s8_3_ms_sum = float(acc.total_s8_3_ms_sum) + total_ms
	acc.s8_natal_sync_ms_sum = float(acc.s8_natal_sync_ms_sum) + natal_ms
	acc.s8b_ties_ms_sum = float(acc.s8b_ties_ms_sum) + s8b_ties_ms
	acc.total_arrivals = int(acc.total_arrivals) + arrivals
	acc.total_traveled_started = int(acc.total_traveled_started) + started
	acc.total_coloc_encounters = int(acc.total_coloc_encounters) + coloc_enc
	acc.total_duels = int(acc.total_duels) + duels
	acc.total_deaths = int(acc.total_deaths) + deaths


static func _finalize_s8_3(acc: Dictionary, db: WorldDB = null) -> Dictionary:
	var n: int = int(acc.get("seasons", 0))
	var denom: float = float(maxi(1, n))
	var mean_total: float = snappedf(float(acc.get("total_s8_3_ms_sum", 0.0)) / denom, 0.001)
	var end_ties: int = 0
	var end_events: int = 0
	var sect_members_total: int = 0
	var sect_members_at_hq: int = 0
	if db != null:
		end_ties = db.count("ties")
		end_events = db.count("events")
		var sects_tbl: Dictionary = db.table_view("sects")
		var hq_by_sid: Dictionary = {}
		for raw_sid in sects_tbl:
			var sv: Variant = sects_tbl[raw_sid]
			if sv is Dictionary:
				var hq_id: String = str((sv as Dictionary).get("hq_place_id", ""))
				if hq_id != "":
					hq_by_sid[str(raw_sid)] = hq_id
		for raw_p in db.living_raw():
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
				continue
			var sid: String = str(p.get("sect_id", ""))
			if sid == "" or not hq_by_sid.has(sid):
				continue
			sect_members_total += 1
			if str(p.get("location_id", "")) == str(hq_by_sid[sid]):
				sect_members_at_hq += 1
	var hq_member_pct: float = (
		snappedf(100.0 * float(sect_members_at_hq) / float(sect_members_total), 0.1)
		if sect_members_total > 0
		else 0.0
	)
	return {
		"seasons": n,
		"backend": _backend_kind(),
		"build_kind": _build_kind(),
		"mean_s8_3_ms": mean_total,
		"total_s8_3_ms": mean_total,
		"eval_ms": snappedf(float(acc.get("eval_ms_sum", 0.0)) / denom, 0.001),
		"travel_ms": snappedf(float(acc.get("travel_ms_sum", 0.0)) / denom, 0.001),
		"coloc_ms": snappedf(float(acc.get("coloc_ms_sum", 0.0)) / denom, 0.001),
		"arcs_ms": snappedf(float(acc.get("arcs_ms_sum", 0.0)) / denom, 0.001),
		"s8_natal_sync_ms": snappedf(float(acc.get("s8_natal_sync_ms_sum", 0.0)) / denom, 0.001),
		"s8b_ties_ms": snappedf(float(acc.get("s8b_ties_ms_sum", 0.0)) / denom, 0.001),
		"total_arrivals": int(acc.get("total_arrivals", 0)),
		"total_traveled_started": int(acc.get("total_traveled_started", 0)),
		"total_coloc_encounters": int(acc.get("total_coloc_encounters", 0)),
		"total_duels": int(acc.get("total_duels", 0)),
		"total_deaths": int(acc.get("total_deaths", 0)),
		"end_ties": end_ties,
		"end_events": end_events,
		"sect_members_at_hq": sect_members_at_hq,
		"sect_members_total": sect_members_total,
		"hq_member_pct": hq_member_pct,
	}


static func _render_s8_3_markdown(s8_3: Dictionary, ratings_on: bool) -> Array:
	return [
		"",
		"## S8.3 Agency Breakdown (EPIC-NA-01 Story 3.3)",
		"",
		"- **Config:** backend=%s | build=%s | ratings=%s | seasons=%d" % [
			str(s8_3.get("backend", "unknown")),
			str(s8_3.get("build_kind", "unknown")),
			str(ratings_on),
			int(s8_3.get("seasons", 0)),
		],
		"- **Mean per season (ms):** total_s8_3_ms=%.3f (eval_ms=%.3f, travel_ms=%.3f, coloc_ms=%.3f, arcs_ms=%.3f) | S8_natal_sync=%.3f | S8b_ties=%.3f" % [
			float(s8_3.get("total_s8_3_ms", 0.0)),
			float(s8_3.get("eval_ms", 0.0)),
			float(s8_3.get("travel_ms", 0.0)),
			float(s8_3.get("coloc_ms", 0.0)),
			float(s8_3.get("arcs_ms", 0.0)),
			float(s8_3.get("s8_natal_sync_ms", 0.0)),
			float(s8_3.get("s8b_ties_ms", 0.0)),
		],
		"- **Agency telemetry (run totals):** total_arrivals=%d | total_traveled_started=%d | total_coloc_encounters=%d | total_duels=%d | total_deaths=%d" % [
			int(s8_3.get("total_arrivals", 0)),
			int(s8_3.get("total_traveled_started", 0)),
			int(s8_3.get("total_coloc_encounters", 0)),
			int(s8_3.get("total_duels", 0)),
			int(s8_3.get("total_deaths", 0)),
		],
		"- **End-of-soak hygiene:** ties=%d | events=%d | hq_member_pct=%.1f%% (%d/%d)" % [
			int(s8_3.get("end_ties", 0)),
			int(s8_3.get("end_events", 0)),
			float(s8_3.get("hq_member_pct", 0.0)),
			int(s8_3.get("sect_members_at_hq", 0)),
			int(s8_3.get("sect_members_total", 0)),
		],
	]
