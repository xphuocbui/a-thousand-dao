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
	var seed_s: String = _arg(args, "--seed", "11")
	var default_out: String = "res://production/qa/evidence/world-economy/sim-%s.md" % seed_s
	var out_path: String = _arg(args, "--out", default_out)
	var raw_ratings: String = _arg(args, "--ratings", "off").to_lower()
	return {
		"years": years,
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
	var seed_s: String = str(cfg.get("seed_s", "11"))
	var seed_int: int = int(cfg.get("seed_int", int(seed_s) if seed_s.is_valid_int() else int(RngUtils.stable_hash(seed_s))))
	var ratings_on: bool = bool(cfg.get("ratings_on", false))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var p_max_map: Dictionary = Dictionary(gd.file(WorldEconomy.FILE).get("classes", {}).get("p_max", {})) if gd.registry.has_file(WorldEconomy.FILE) else {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_int
	var t0: int = Time.get_ticks_msec()
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, seed_s)
	var start_year: int = builder.current_year
	var year: int = start_year
	var ticker: WorldTicker = wire_ticker(gd, db, tree, ratings_on)
	var build_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
	var lines: Array = [
		"# World simulation, seed %s, %d years from year %d" % [seed_s, years, year],
		"",
		"Observation, not a verdict (tools/balance/world_sim.gd). World built in %.1f s." % build_s,
		"",
	]
	var money := MoneyLedger.new(db)
	var m_prev: float = money.money_in_world()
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

	var win: Dictionary = _empty_window_metrics()
	var cur_ceiling_streaks: Dictionary = {}   # "mk:id|cid" -> consecutive seasons with p >= p_max
	var max_ceiling_streak_all: int = 0
	var tick_ms: float = 0.0
	var total_seasons: int = 0
	var window_start_y: int = 0
	var m_year_start: float = m_prev
	for y in years:
		m_year_start = money.money_in_world()
		for s in spy:
			var t1: int = Time.get_ticks_msec()
			ticker.tick(rng, year, s)
			tick_ms += float(Time.get_ticks_msec() - t1)
			total_seasons += 1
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
			var season_max_streak: int = _update_ceiling_streaks(db, p_max_map, cur_ceiling_streaks)
			win.ceiling_streak_max = maxi(int(win.ceiling_streak_max), season_max_streak)
			max_ceiling_streak_all = maxi(max_ceiling_streak_all, season_max_streak)
		year += 1
		var m_year_end: float = money.money_in_world()
		if m_year_start > 0.0:
			var yr_dm: float = (m_year_end - m_year_start) / m_year_start
			win.yr_dm_min = minf(float(win.yr_dm_min), yr_dm)
			win.yr_dm_max = maxf(float(win.yr_dm_max), yr_dm)
			win.yr_dm_seen = true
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
	lines.append("")
	lines.append("World tick: %.0f ms a season on average." % avg_ms)
	return {
		"probe": "world_sim",
		"seed": seed_s,
		"years": years,
		"start_year": start_year,
		"end_year": year,
		"seasons_per_year": spy,
		"ratings": ratings_on,
		"event_engine_wired": ticker.event_engine != null,
		"build_s": build_s,
		"ms_per_season": avg_ms,
		"ceiling_streak_max": max_ceiling_streak_all,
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
	}


static func _update_ceiling_streaks(db: WorldDB, p_max_map: Dictionary, streaks: Dictionary) -> int:
	var best: int = 0
	var active_keys: Dictionary = {}
	for m in db.find(WorldEconomy.TABLE, func(x): return str(x.id).begins_with("mk:")):
		var mid: String = str(m.id)
		for bucket in [m.get("classes", {}), m.get("crafted", {})]:
			if not (bucket is Dictionary):
				continue
			for cid in bucket:
				var entry: Dictionary = bucket[cid]
				var kind: String = str(entry.get("kind", ""))
				var pmax: float = float(p_max_map.get(kind, 2.0))
				var key: String = "%s|%s" % [mid, str(cid)]
				active_keys[key] = true
				if float(entry.get("p", 1.0)) >= pmax - 1e-6:
					var nxt: int = int(streaks.get(key, 0)) + 1
					streaks[key] = nxt
					best = maxi(best, nxt)
				else:
					streaks[key] = 0
	for k in streaks.keys():
		if not active_keys.has(k):
			streaks.erase(k)
	return best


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
	lines.append("- **World mean price** (demand-weighted; band 0.9-1.15; market range %.2f..%.2f; max P>=P_max ceiling streak %d seasons): %s" % [
		float(snap.market_p_min), float(snap.market_p_max), int(snap.ceiling_streak_max), ", ".join(pl)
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
	lines.append("- **Census** (Luyện Khí / Trúc Cơ / Kết Đan / Nguyên Anh / Hóa Thần; targets about 3,936 / 844 / 191 / 27 / 3): %s" % " / ".join(PackedStringArray(Array(snap.census).map(func(x): return str(x)))))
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
