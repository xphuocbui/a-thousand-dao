extends SceneTree
## Pre-Phase-3 `S8.3` Microbenchmark Gate (`EPIC-NA-01` Story 3.0; `ADR-0017` Decision 5.4).
##
## Measures GDScript seasonal cost on a full 5,000-cultivator world before Story 3.1 lands:
##   1. `NpcWorldPull.build_snapshot(db, gd, abs_season)` across 10 seasons (`world_pull_ms`)
##   2. `1,287` full SoA agent evaluations (Formula A `RngUtils.stable_hash` phase, Formula B
##      9 ambitions + trait bias + live `Ties` pressure + `NpcWorldPull.score_pull` + weighted
##      roulette + `NpcWorldPull.pick_destination`, plus `200` travel-step countdowns) across 10
##      seasons (`eval_ms`, p95 `eval_ms`, `total_projected_ms`)
##   3. Optional dynamic `NpcTravelCostMatrix.get_or_build(gd, db)` benchmark (`matrix_cold_ms`,
##      `matrix_cached_ms`, `total_bytes`, and 1,000 O(1) `cost_seasons()` queries) when present.
##
## Usage:
##   C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --path . -s res://tools/perf/s8_3_microbenchmark.gd

const _NpcWorldPull := preload("res://src/gameplay/world/npc_world_pull.gd")
const _MATRIX_PATH := "res://src/gameplay/world/npc_travel_cost_matrix.gd"

const DEFAULT_SEED: int = 101
const DEFAULT_WORLD_SIZE: int = 5000
const DEFAULT_SEASONS: int = 10
const DEFAULT_WARMUP_TICKS: int = 2
const TARGET_EVAL_BATCH: int = 1287
const TRAVEL_STEP_BATCH: int = 200
const BUDGET_MS: float = 15.0

const AMBITIONS: Array[String] = [
	_NpcWorldPull.GOAL_SEEK_BREAKTHROUGH,
	_NpcWorldPull.GOAL_HUNT_RIVAL,
	_NpcWorldPull.GOAL_EXPLORE_SECRET_REALM,
	_NpcWorldPull.GOAL_SEEK_TREASURE,
	_NpcWorldPull.GOAL_SERVE_SECT,
	_NpcWorldPull.GOAL_TRADE_OR_AUCTION,
	_NpcWorldPull.GOAL_SEEK_MASTER_OR_DAO_LU,
	_NpcWorldPull.GOAL_FLEE_DANGER,
	_NpcWorldPull.GOAL_WANDER_FOR_FATE,
]

const BASE_WEIGHTS: PackedFloat64Array = [
	2.0, # seek_breakthrough
	1.2, # hunt_rival
	1.6, # explore_secret_realm
	1.4, # seek_treasure
	1.8, # serve_sect
	1.5, # trade_or_auction
	1.3, # seek_master_or_dao_lu
	1.1, # flee_danger
	1.0, # wander_for_fate
]

## Realistic trait -> ambition modifier lookup table (mirroring Story 3.1 `npc_agency.json`).
const TRAIT_BIAS_MAP := {
	"ambitious": [0.5, 0.2, 0.4, 0.3, 0.3, 0.2, 0.1, -0.2, 0.2],
	"cautious": [0.2, -0.4, -0.3, -0.2, 0.1, 0.2, 0.1, 0.7, -0.3],
	"reckless": [0.1, 0.5, 0.5, 0.4, 0.2, 0.0, 0.0, -0.6, 0.3],
	"greedy": [0.1, 0.1, 0.3, 0.7, -0.1, 0.6, -0.1, 0.0, 0.1],
	"loyal": [0.0, 0.2, 0.0, 0.0, 0.8, 0.0, 0.3, -0.2, -0.2],
	"wanderer": [0.1, 0.0, 0.5, 0.3, -0.3, 0.2, 0.1, 0.1, 0.8],
	"reclusive": [0.4, -0.5, -0.3, -0.2, -0.3, -0.3, -0.4, 0.3, -0.5],
	"vengeful": [0.0, 0.9, 0.1, 0.1, 0.1, -0.1, -0.2, -0.3, 0.0],
	"merchant": [0.0, -0.2, 0.1, 0.3, 0.0, 0.9, 0.1, 0.2, 0.2],
	"battle_hardened": [0.2, 0.4, 0.3, 0.2, 0.4, 0.0, 0.0, -0.4, 0.1],
	"scholarly": [0.5, -0.3, 0.2, 0.2, 0.1, 0.2, 0.3, 0.1, 0.2],
	"proud": [0.3, 0.4, 0.2, 0.2, 0.2, 0.0, -0.2, -0.5, 0.1],
}


func _init() -> void:
	var exit_code: int = _run()
	quit(exit_code)


func _run() -> int:
	var seed_v: int = DEFAULT_SEED
	var world_size: int = DEFAULT_WORLD_SIZE
	var seasons: int = DEFAULT_SEASONS

	print("=== S8.3 Microbenchmark Gate (Pre-Phase-3, Story 3.0) ===")
	print("Loading GameData and generating %d-cultivator world (seed=%d)..." % [world_size, seed_v])

	var t_load0: int = Time.get_ticks_usec()
	var gd: GameData = GameData.load_from(GameData.DEFAULT_DIR)
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		return 1
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = false
	gd.world_gen().people.world_cultivators = world_size
	gd.world_gen().people.world_cultivators_min = world_size
	gd.setup(gd.registry)
	gd.freeze()

	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng, str(seed_v))
	var year: int = builder.current_year
	var season: int = 0
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))

	# Run 2 lightweight warmup seasons so MarketAuctions / SectPolitics live tables are active at Y1200.
	var items := ItemFactory.new(gd)
	var builds := BuildGenerator.new(gd, tree, db)
	var ticker := WorldTicker.new(gd, db, builds)
	var templates := EventTemplateSource.new(gd, db, builds)
	var validator := EventValidator.new(gd, db, builds)
	var resolver := EventResolver.new(gd, db, builds, items)
	ticker.event_engine = EventEngine.new(gd, db, builds, templates, validator, resolver)
	for _w in DEFAULT_WARMUP_TICKS:
		ticker.tick(rng, year, season)
		season += 1
		if season >= spy:
			season = 0
			year += 1

	var setup_ms: float = float(Time.get_ticks_usec() - t_load0) / 1000.0
	var abs_season_start: int = year * spy + season

	# Build flat SoA view of living non-beast, non-player cultivators (same layout as Story 3.1).
	var living_ids: Array[String] = []
	var living_recs: Array = []
	var living_tiers := PackedInt32Array()
	var living_cadences := PackedInt32Array()
	var people_tbl: Dictionary = db.table_view("people")
	var sorted_pids: Array = people_tbl.keys()
	sorted_pids.sort()
	for raw_pid in sorted_pids:
		var rec_v: Variant = people_tbl[raw_pid]
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if not bool(rec.get("alive", true)) or bool(rec.get("is_beast", false)) or bool(rec.get("is_player", false)):
			continue
		living_ids.append(str(rec.get("id", raw_pid)))
		living_recs.append(rec)

	var living_n: int = living_ids.size()
	living_tiers.resize(living_n)
	living_cadences.resize(living_n)
	for i in living_n:
		var rec: Dictionary = living_recs[i] as Dictionary
		var r_idx: int = int(rec.get("realm_index", 0))
		var tier: int = 2
		if r_idx >= 3 or str(rec.get("sect_rank", "")) == "tong_chu":
			tier = 0
		elif r_idx >= 2 or str(rec.get("cast_key", "")) != "":
			tier = 1
		living_tiers[i] = tier
		living_cadences[i] = 1 if tier == 0 else (3 if tier == 1 else 10)

	print("World ready in %.1f ms | living_cultivators=%d | places=%d | start=Y%d S%d (abs=%d)" % [
		setup_ms, living_n, db.count("places"), year, season, abs_season_start
	])

	# Prepare 200 synthetic in-transit travel records for travel-step countdown benchmarking.
	var all_places: Array = db.table_view("places").keys()
	all_places.sort()
	var place_n: int = all_places.size()
	var travel_pool: Array = []
	var travel_count: int = mini(TRAVEL_STEP_BATCH, living_n)
	for ti in travel_count:
		var o_p: String = str(all_places[ti % place_n])
		var d_p: String = str(all_places[(ti * 17 + 5) % place_n])
		var mid1: String = str(all_places[(ti * 7 + 1) % place_n])
		var mid2: String = str(all_places[(ti * 11 + 3) % place_n])
		travel_pool.append({
			"pid": living_ids[ti],
			"origin_id": o_p,
			"dest_id": d_p,
			"route_step_id": o_p,
			"eta_seasons": 4 + (ti % 5),
			"total_seasons": 8,
			"waypoints": PackedStringArray([o_p, mid1, mid2, d_p]),
		})

	# Benchmark 1 & 2: 10 seasons of NpcWorldPull.build_snapshot + 1,287 full SoA agent evals + 200 travel steps.
	var pull_samples: Array[float] = []
	var eval_samples: Array[float] = []
	var last_snap: Dictionary = {}
	var total_destinations_picked: int = 0
	var total_evals_executed: int = 0
	var arng := RandomNumberGenerator.new()
	var score_weights: Array = []
	score_weights.resize(AMBITIONS.size())

	for s_off in seasons:
		var cur_abs: int = abs_season_start + s_off

		# (A) World-pull snapshot build (ONCE per season).
		var t_wp0: int = Time.get_ticks_usec()
		var snap: Dictionary = _NpcWorldPull.build_snapshot(db, gd, cur_abs)
		var wp_ms: float = float(Time.get_ticks_usec() - t_wp0) / 1000.0
		pull_samples.append(wp_ms)
		last_snap = snap

		# (B) Formula A hash phase over all living cultivators + 1,287 Formula B agent evaluations + 200 travel steps.
		var t_ev0: int = Time.get_ticks_usec()

		var due_indices := PackedInt32Array()
		for i in living_n:
			var phase_id: int = RngUtils.stable_hash("agency_phase:" + living_ids[i]) & 0x7fffffff
			if (cur_abs + phase_id) % living_cadences[i] == 0:
				due_indices.append(i)

		# Normalize batch size to exact 1,287 evaluations (matching #51 Formula A nominal batch).
		var batch_indices := PackedInt32Array()
		var batch_target: int = mini(TARGET_EVAL_BATCH, living_n)
		batch_indices.resize(batch_target)
		var due_n: int = due_indices.size()
		var copy_n: int = mini(due_n, batch_target)
		for k in copy_n:
			batch_indices[k] = due_indices[k]
		if copy_n < batch_target:
			var fill_cursor: int = (s_off * 131) % living_n
			var filled: int = copy_n
			while filled < batch_target:
				batch_indices[filled] = fill_cursor
				fill_cursor = (fill_cursor + 1) % living_n
				filled += 1

		var goal_count: int = AMBITIONS.size()
		for bi in batch_target:
			var idx: int = batch_indices[bi]
			var pid: String = living_ids[idx]
			var p: Dictionary = living_recs[idx] as Dictionary
			var tier: int = living_tiers[idx]

			# Pre-collect live tie flags once per evaluated agent (realistic S8.3 Formula B work).
			var has_feud: bool = false
			var has_rival: bool = false
			var has_bond: bool = false
			for raw_t in db.ties_of_any(pid):
				if not (raw_t is Dictionary):
					continue
				var td: Dictionary = raw_t as Dictionary
				var fv: Variant = td.get("feud", null)
				if (fv is Dictionary and not (fv as Dictionary).is_empty()) or (fv is bool and bool(fv)):
					has_feud = true
				var pv: Variant = td.get("pin", null)
				if pv is Dictionary:
					var pd: Dictionary = pv as Dictionary
					if bool(pd.get("dao_lu", false)) or bool(pd.get("ket_nghia", false)) or str(pd.get("su_do", "")) != "":
						has_bond = true
				var sv: Variant = td.get("soft", null)
				if sv is Dictionary:
					var sk: String = str((sv as Dictionary).get("kind", ""))
					if sk == "rival" or sk == "enmity":
						has_rival = true

			# Collect agent trait list once per evaluated agent.
			var nt_v: Variant = p.get("npc_traits", null)
			var p_traits: Array = []
			if nt_v is Dictionary:
				var ntd: Dictionary = nt_v as Dictionary
				var pers_v: Variant = ntd.get("personality", null)
				if pers_v is Array:
					p_traits.append_array(pers_v as Array)
				var call_s: String = str(ntd.get("calling", ""))
				if call_s != "":
					p_traits.append(call_s)
				var gain_v: Variant = ntd.get("gained", null)
				if gain_v is Array:
					p_traits.append_array(gain_v as Array)

			# Formula B across all 9 ambitions.
			var sum_w: float = 0.0
			for g_i in goal_count:
				var gid: String = AMBITIONS[g_i]
				var tb: float = 0.0
				for raw_tr in p_traits:
					var tr_vec_v: Variant = TRAIT_BIAS_MAP.get(str(raw_tr), null)
					if tr_vec_v is Array:
						tb += float((tr_vec_v as Array)[g_i])
				var tp: float = 0.0
				if g_i == 1: # hunt_rival
					if has_feud:
						tp += 2.0
					elif has_rival:
						tp += 1.0
				elif g_i == 6: # seek_master_or_dao_lu
					if not has_bond:
						tp += 0.6
				var wp: float = _NpcWorldPull.score_pull(p, gid, snap)
				var tier_gate: float = 1.0 if (tier <= 1 or g_i != 1 or has_feud) else 0.5
				var score: float = (
					BASE_WEIGHTS[g_i]
					* maxf(0.0, 1.0 + clampf(tb, -0.8, 2.0) + clampf(tp, 0.0, 3.0) + clampf(wp, 0.0, 2.5))
					* tier_gate
				)
				score_weights[g_i] = score
				sum_w += score

			arng.seed = RngUtils.stable_hash("agency:%d:%d:%s:goal:0" % [seed_v, cur_abs, pid])
			var chosen_goal: String = _NpcWorldPull.GOAL_CULTIVATE_DILIGENTLY
			if sum_w > 0.0:
				var pick_i: int = RngUtils.weighted_index(arng, score_weights)
				if pick_i >= 0:
					chosen_goal = AMBITIONS[pick_i]

			if chosen_goal != _NpcWorldPull.GOAL_CULTIVATE_DILIGENTLY:
				var dest: String = _NpcWorldPull.pick_destination(p, chosen_goal, snap, arng, db)
				if dest != "":
					total_destinations_picked += 1
			total_evals_executed += 1

		# (C) 200 travel-step countdowns per season.
		for ti in travel_pool.size():
			var tr: Dictionary = travel_pool[ti] as Dictionary
			var eta: int = int(tr["eta_seasons"]) - 1
			var tot: int = maxi(1, int(tr["total_seasons"]))
			var wps: PackedStringArray = tr["waypoints"] as PackedStringArray
			if eta <= 0:
				tr["route_step_id"] = str(tr["dest_id"])
				# Reset for next benchmark season so all 10 seasons exercise stepping uniformly.
				tr["eta_seasons"] = tot
			else:
				tr["eta_seasons"] = eta
				var wp_idx: int = mini(wps.size() - 1, int(floorf(float(wps.size()) * float(tot - eta) / float(tot))))
				tr["route_step_id"] = wps[wp_idx]

		var ev_ms: float = float(Time.get_ticks_usec() - t_ev0) / 1000.0
		eval_samples.append(ev_ms)

	var wp_mean: float = _mean(pull_samples)
	var wp_p95: float = _percentile(pull_samples, 0.95)
	var ev_mean: float = _mean(eval_samples)
	var ev_p95: float = _percentile(eval_samples, 0.95)
	var total_projected_ms: float = wp_mean + ev_mean
	var verdict: String = "GDSCRIPT_WITHIN_BUDGET" if total_projected_ms <= BUDGET_MS else "NATIVE_OFFLOAD_RECOMMENDED"

	print("")
	print("--- World-Pull Snapshot Summary (Y%d S%d, abs=%d) ---" % [year, season, abs_season_start + seasons - 1])
	print("  auction_venues=%d | war_fronts_sects=%d | all_war_places=%d | unclaimed_relics=%d" % [
		(last_snap.get("auction_venues", []) as Array).size(),
		(last_snap.get("war_fronts", {}) as Dictionary).size(),
		(last_snap.get("all_war_places", []) as Array).size(),
		(last_snap.get("unclaimed_relics", []) as Array).size(),
	])
	print("  secret_realms=%d | tournaments=%d | crises=%d | scripted_hubs=%d | high_qi=%d | markets=%d" % [
		(last_snap.get("secret_realms", []) as Array).size(),
		(last_snap.get("tournaments", []) as Array).size(),
		(last_snap.get("crises", []) as Array).size(),
		(last_snap.get("scripted_hubs", []) as Array).size(),
		(last_snap.get("high_qi_places", []) as Array).size(),
		(last_snap.get("market_places", []) as Array).size(),
	])

	print("")
	print("--- S8.3 Timing Breakdown (%d seasons, eval_batch=%d, travel_steps=%d) ---" % [
		seasons, TARGET_EVAL_BATCH, travel_pool.size()
	])
	print("  world_pull_ms : mean=%.3f ms | p95=%.3f ms | min=%.3f ms | max=%.3f ms" % [
		wp_mean, wp_p95, _min_v(pull_samples), _max_v(pull_samples)
	])
	print("  eval_ms       : mean=%.3f ms | p95=%.3f ms | min=%.3f ms | max=%.3f ms" % [
		ev_mean, ev_p95, _min_v(eval_samples), _max_v(eval_samples)
	])
	print("  projected_s8_3: mean=%.3f ms | budget=%.1f ms | destinations_picked=%d/%d" % [
		total_projected_ms, BUDGET_MS, total_destinations_picked, total_evals_executed
	])

	# Benchmark 4: Optional dynamic NpcTravelCostMatrix benchmark if present on disk.
	_bench_travel_matrix_if_present(gd, db, all_places)

	print("")
	print(
		"S8_3_MICROBENCHMARK living=%d eval_batch=%d world_pull_ms=%.3f eval_ms=%.3f total_projected_ms=%.3f budget_ms=%.1f verdict=%s"
		% [living_n, TARGET_EVAL_BATCH, wp_mean, ev_mean, total_projected_ms, BUDGET_MS, verdict]
	)

	WorldDB.evict_all_caches(db.get_instance_id())
	return 0


func _bench_travel_matrix_if_present(gd: GameData, db: WorldDB, all_places: Array) -> void:
	print("")
	if not ResourceLoader.exists(_MATRIX_PATH):
		print("--- NpcTravelCostMatrix: not present at %s (skipped) ---" % _MATRIX_PATH)
		return
	var mat_script: Variant = load(_MATRIX_PATH)
	if mat_script == null:
		print("--- NpcTravelCostMatrix: failed to load %s (skipped) ---" % _MATRIX_PATH)
		return

	if mat_script.has_method("clear_cache"):
		mat_script.call("clear_cache")

	var t_cold0: int = Time.get_ticks_usec()
	var mat: Variant = mat_script.call("get_or_build", gd, db)
	var matrix_cold_ms: float = float(Time.get_ticks_usec() - t_cold0) / 1000.0

	var t_cached0: int = Time.get_ticks_usec()
	var mat2: Variant = mat_script.call("get_or_build", gd, db)
	var matrix_cached_ms: float = float(Time.get_ticks_usec() - t_cached0) / 1000.0

	var total_bytes: int = 0
	if mat != null and mat.has_method("stats"):
		var st: Dictionary = mat.call("stats") as Dictionary
		total_bytes = int(st.get("total_bytes", 0))
	elif mat != null and mat.has_method("memory_bytes"):
		total_bytes = int(mat.call("memory_bytes"))

	var q_count: int = 1000
	var q_ms: float = 0.0
	var reachable_hits: int = 0
	var pn: int = all_places.size()
	if mat != null and mat.has_method("cost_seasons") and pn > 1:
		var t_q0: int = Time.get_ticks_usec()
		for qi in q_count:
			var o_id: String = str(all_places[(qi * 37) % pn])
			var d_id: String = str(all_places[(qi * 97 + 13) % pn])
			var r_band: int = qi % 5
			var c: float = float(mat.call("cost_seasons", o_id, d_id, r_band))
			if c >= 0.0:
				reachable_hits += 1
		q_ms = float(Time.get_ticks_usec() - t_q0) / 1000.0

	print("--- NpcTravelCostMatrix Benchmark ---")
	print(
		"  matrix_cold_ms=%.3f ms | matrix_cached_ms=%.3f ms | total_bytes=%d (%.2f MiB) | queries_1000=%.3f ms (%.3f us/query, reachable=%d/%d) | cache_hit=%s"
		% [
			matrix_cold_ms,
			matrix_cached_ms,
			total_bytes,
			float(total_bytes) / (1024.0 * 1024.0),
			q_ms,
			(q_ms * 1000.0) / float(q_count),
			reachable_hits,
			q_count,
			str(mat == mat2),
		]
	)
	if mat_script.has_method("clear_cache"):
		mat_script.call("clear_cache")


static func _mean(vals: Array[float]) -> float:
	if vals.is_empty():
		return 0.0
	var s: float = 0.0
	for v in vals:
		s += v
	return s / float(vals.size())


static func _min_v(vals: Array[float]) -> float:
	if vals.is_empty():
		return 0.0
	var m: float = vals[0]
	for v in vals:
		if v < m:
			m = v
	return m


static func _max_v(vals: Array[float]) -> float:
	if vals.is_empty():
		return 0.0
	var m: float = vals[0]
	for v in vals:
		if v > m:
			m = v
	return m


static func _percentile(vals: Array[float], q: float) -> float:
	if vals.is_empty():
		return 0.0
	var sorted: Array[float] = vals.duplicate()
	sorted.sort()
	var idx: int = clampi(int(ceil(q * float(sorted.size()))) - 1, 0, sorted.size() - 1)
	return sorted[idx]
