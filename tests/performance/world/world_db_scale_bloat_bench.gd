extends SceneTree
## ADR-0014 / AC-WD-17 standalone WorldDB 10x scale & D=45,000 dead-record bloat benchmark.
##
## Verifies:
##   1. 10x Scale Test (Sub-check A): 500 living people / 20,000 items vs 5,000 living people / 200,000 items
##      with pinned constant per-entity fan-out k across 1x and 10x (items_of k=40, ties_of k=20,
##      children_of k=20, events_of k=20, tie_between 1 pair, has_named_item, lost_items k=50, living_raw).
##      Checks scaling ratio < 2.5x and prints median us/call + PASS/FAIL per operation.
##   2. D = 45,000 Dead-Record Bloat Test (Sub-check B): 5,000 living + 0 dead vs 5,000 living + 45,000 dead
##      (with dead GONE rating records) measuring living(), living_raw(), items_of(), ties_of(), events_of(),
##      and RatingService.refresh() median latency ratio (< 2.5x).
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --quit --path . \
##       -s res://tests/performance/world/world_db_scale_bloat_bench.gd -- \
##       [--seed 7] [--batches 9] [--samples 600] [--living-samples 60] [--refresh-samples 5] [--json]

const RATIO_LIMIT: float = 2.5
const PROVISIONAL_LOOKUP_CEILING_US: float = 50.0   # 0.05 ms provisional AC-WD-17 lookup ceiling

const SCALE_1X_PEOPLE: int = 500
const SCALE_1X_ITEMS: int = 20000
const SCALE_10X_PEOPLE: int = 5000
const SCALE_10X_ITEMS: int = 200000

const BLOAT_LIVING: int = 5000
const BLOAT_DEAD: int = 45000
const BLOAT_ITEMS: int = 50000

const TARGET_COUNT: int = 50
const PARENT_TARGET_COUNT: int = 15
const K_ITEMS: int = 40
const K_TIES: int = 20
const K_CHILDREN: int = 20
const K_EVENTS: int = 20
const K_LOST: int = 50
const K_NAMED: int = 50


func _init() -> void:
	var cfg: Dictionary = _parse_args(OS.get_cmdline_user_args())
	var seed_val: int = int(cfg.seed)
	var batches: int = int(cfg.batches)
	var samples: int = int(cfg.samples)
	var living_samples: int = int(cfg.living_samples)
	var refresh_samples: int = int(cfg.refresh_samples)

	var t_all0: int = Time.get_ticks_usec()

	# --- Sub-check A: 10x Scale Test (500/20k vs 5,000/200k) ---
	var fx_1x: Dictionary = _build_scale_fixture(SCALE_1X_PEOPLE, SCALE_1X_ITEMS, seed_val)
	var res_1x: Dictionary = _bench_scale_ops(fx_1x, batches, samples, living_samples)
	# Release 1x fixture before allocating 10x to minimize GC/RAM pressure.
	fx_1x.clear()

	var fx_10x: Dictionary = _build_scale_fixture(SCALE_10X_PEOPLE, SCALE_10X_ITEMS, seed_val)
	var res_10x: Dictionary = _bench_scale_ops(fx_10x, batches, samples, living_samples)
	fx_10x.clear()

	var scale_ops: PackedStringArray = [
		"living_raw",
		"items_of",
		"ties_of",
		"tie_between",
		"children_of",
		"events_of",
		"has_named_item",
		"lost_items",
	]
	var scale_rows: Array = []
	var scale_all_pass: bool = true
	var scale_indexed_all_pass: bool = true
	for op in scale_ops:
		var m1: float = float(res_1x[op].median_us)
		var m10: float = float(res_10x[op].median_us)
		var ratio: float = m10 / maxf(m1, 0.0001)
		var pass_ok: bool = ratio < RATIO_LIMIT
		if not pass_ok:
			scale_all_pass = false
			if op != "living_raw":
				scale_indexed_all_pass = false
		scale_rows.append({
			"op": op,
			"med_1x_us": snappedf(m1, 0.001),
			"med_10x_us": snappedf(m10, 0.001),
			"ratio": snappedf(ratio, 0.001),
			"samples_total": int(res_10x[op].samples_total),
			"pass": pass_ok,
			"within_50us": m10 <= PROVISIONAL_LOOKUP_CEILING_US,
		})

	# --- Sub-check B: D = 45,000 Dead-Record Bloat Test (5k living + 0 dead vs 5k living + 45k dead) ---
	var gd: GameData = GameData.load_from(str(cfg.data_dir))
	if not gd.registry.errors.is_empty():
		for e in gd.registry.errors:
			printerr("DATA ERROR: " + str(e))
		quit(1)
		return
	if gd.registry.has_file("combat_rankings"):
		gd.file("combat_rankings")["enabled"] = true
	gd.setup(gd.registry)
	gd.freeze()

	var fx_d0: Dictionary = _build_bloat_fixture(gd, BLOAT_LIVING, 0, BLOAT_ITEMS, seed_val)
	var res_d0: Dictionary = _bench_bloat_ops(fx_d0, batches, samples, living_samples, refresh_samples)
	fx_d0.clear()

	var fx_d45k: Dictionary = _build_bloat_fixture(gd, BLOAT_LIVING, BLOAT_DEAD, BLOAT_ITEMS, seed_val)
	var res_d45k: Dictionary = _bench_bloat_ops(fx_d45k, batches, samples, living_samples, refresh_samples)
	fx_d45k.clear()

	var bloat_ops: PackedStringArray = [
		"living",
		"living_raw",
		"items_of",
		"ties_of",
		"events_of",
		"rating_refresh",
	]
	var bloat_rows: Array = []
	var bloat_all_pass: bool = true
	for op in bloat_ops:
		var m0: float = float(res_d0[op].median_us)
		var m45: float = float(res_d45k[op].median_us)
		var ratio: float = m45 / maxf(m0, 0.0001)
		var pass_ok: bool = ratio < RATIO_LIMIT
		if not pass_ok:
			bloat_all_pass = false
		bloat_rows.append({
			"op": op,
			"med_d0_us": snappedf(m0, 0.001),
			"med_d45k_us": snappedf(m45, 0.001),
			"ratio": snappedf(ratio, 0.001),
			"samples_total": int(res_d45k[op].samples_total),
			"pass": pass_ok,
		})

	var total_s: float = float(Time.get_ticks_usec() - t_all0) / 1000000.0
	var overall_pass: bool = scale_indexed_all_pass and bloat_all_pass

	var summary := {
		"godot_version": Engine.get_version_info().get("string", ""),
		"build_kind": _build_kind(),
		"seed": seed_val,
		"batches": batches,
		"samples_per_batch": samples,
		"living_samples_per_batch": living_samples,
		"refresh_samples_per_batch": refresh_samples,
		"ratio_limit": RATIO_LIMIT,
		"elapsed_s": snappedf(total_s, 0.01),
		"scale_10x": scale_rows,
		"scale_all_pass": scale_all_pass,
		"scale_indexed_all_pass": scale_indexed_all_pass,
		"bloat_45k": bloat_rows,
		"bloat_all_pass": bloat_all_pass,
		"overall_ac_wd_17_pass": overall_pass,
	}

	if bool(cfg.json):
		print(JSON.stringify(summary))
	else:
		_print_report(summary)

	quit(0 if overall_pass else 1)


func _build_scale_fixture(n_people: int, n_items: int, seed_val: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var db := WorldDB.new()

	var pids: Array[String] = []
	pids.resize(n_people)
	for i in n_people:
		var rec := _make_person_record(i, true, rng)
		pids[i] = db.add("people", rec)

	# Pick TARGET_COUNT targets spread evenly across the people table.
	var targets: Array[String] = []
	var target_set: Dictionary = {}
	var step: int = maxi(1, n_people / TARGET_COUNT)
	for ti in TARGET_COUNT:
		var idx: int = (ti * step) % n_people
		var pid: String = pids[idx]
		while target_set.has(pid):
			idx = (idx + 1) % n_people
			pid = pids[idx]
		targets.append(pid)
		target_set[pid] = true

	var non_targets: Array[String] = []
	for pid in pids:
		if not target_set.has(pid):
			non_targets.append(pid)

	# Children: pin exactly K_CHILDREN living children per parent for PARENT_TARGET_COUNT target parents.
	var parent_targets: Array[String] = []
	var assigned_child_idx: int = 0
	for pi in PARENT_TARGET_COUNT:
		var par_id: String = targets[pi]
		parent_targets.append(par_id)
		for _c in K_CHILDREN:
			var cid: String = non_targets[assigned_child_idx]
			assigned_child_idx += 1
			var crec: Dictionary = db.get_record("people", cid)
			crec["parent_id"] = par_id
			db.put("people", crec)
	# Also assign background parent_id links proportional to n_people so _kids_ix scales 10x.
	for bi in range(assigned_child_idx, non_targets.size()):
		if bi % 2 == 0:
			var bg_par: String = non_targets[bi % maxi(1, assigned_child_idx)]
			var bg_cid: String = non_targets[bi]
			if bg_par != bg_cid:
				var bg_rec: Dictionary = db.get_record("people", bg_cid)
				bg_rec["parent_id"] = bg_par
				db.put("people", bg_rec)

	# Items: exact K_ITEMS per target owner, exact K_LOST lost items, exact K_NAMED named items, rest spread across non-targets.
	var items_added: int = 0
	for tpid in targets:
		for _k in K_ITEMS:
			db.add("items", {
				"owner_id": tpid,
				"template": "herb_common",
				"kind": "material",
				"tier": 1,
				"qty": 1,
			})
			items_added += 1

	for li in K_LOST:
		db.add("items", {
			"owner_id": "l%d" % ((li % 20) + 1),
			"template": "relic_lost",
			"kind": "artifact",
			"tier": 2,
			"lost": true,
			"lost_since": 100,
		})
		items_added += 1

	var named_present: Array[String] = []
	var named_missing: Array[String] = []
	for ni in K_NAMED:
		var nid: String = "named_bench_%03d" % ni
		named_present.append(nid)
		named_missing.append("named_absent_%03d" % ni)
		db.add("items", {
			"owner_id": non_targets[ni % non_targets.size()],
			"template": "artifact_unique",
			"kind": "artifact",
			"tier": 3,
			"named": nid,
		})
		items_added += 1

	var remaining_items: int = maxi(0, n_items - items_added)
	var nt_sz: int = non_targets.size()
	for ri in remaining_items:
		db.add("items", {
			"owner_id": non_targets[ri % nt_sz],
			"template": "pill_minor",
			"kind": "pill",
			"tier": 1,
			"qty": 1,
		})

	# Ties: pin exactly K_TIES ties per target (all with non-targets so targets never collide with each other).
	var pair_hits: Array = []
	var pair_misses: Array = []
	var seen_pairs: Dictionary = {}
	for ti in targets.size():
		var tpid: String = targets[ti]
		for ki in K_TIES:
			var partner: String = non_targets[(ti * K_TIES + ki) % nt_sz]
			var pk: String = WorldDB.tie_key(tpid, partner)
			while seen_pairs.has(pk):
				partner = non_targets[rng.randi_range(0, nt_sz - 1)]
				pk = WorldDB.tie_key(tpid, partner)
			seen_pairs[pk] = true
			var pin := {"su_do": tpid} if ki == 0 else {}
			db.add("ties", {
				"a": tpid,
				"b": partner,
				"soft": {"kind": "friend", "strength": 10.0, "last": 1},
				"pin": pin,
			})
			if ki == 0:
				pair_hits.append([tpid, partner])
		# Record a guaranteed miss pair (target to target — targets never tie to targets).
		var miss_other: String = targets[(ti + 1) % targets.size()]
		pair_misses.append([tpid, miss_other])

	# Background ties proportional to n_people (only among non-targets so target fan-out stays pinned at K_TIES).
	var bg_ties: int = n_people * 2
	for bi in bg_ties:
		var a_id: String = non_targets[bi % nt_sz]
		var b_id: String = non_targets[(bi * 7 + 13) % nt_sz]
		if a_id == b_id:
			continue
		var pk: String = WorldDB.tie_key(a_id, b_id)
		if seen_pairs.has(pk):
			continue
		seen_pairs[pk] = true
		db.add("ties", {
			"a": a_id,
			"b": b_id,
			"soft": {"kind": "rival", "strength": 5.0, "last": 1},
		})

	# Events: pin exactly K_EVENTS per target person, plus 4*n_people background events among non-targets.
	for ti in targets.size():
		var tpid: String = targets[ti]
		for ei in K_EVENTS:
			db.log_event(100 + ei, ei % 4, "tick_duel", "bench", [tpid], [], [], {})
	var bg_events: int = n_people * 4
	for bi in bg_events:
		var bpid: String = non_targets[bi % nt_sz]
		db.log_event(100 + (bi % 40), bi % 4, "tick_breakthrough", "bg", [bpid], [], [], {})

	# Warm every secondary index once before timing (AC-WD-17).
	var _w0: Array = db.living()
	var _w1: Array = db.living_raw()
	var _w2: Array = db.items_of(targets[0])
	var _w3: Array = db.ties_of(targets[0])
	var _w4: Dictionary = db.tie_between(str(pair_hits[0][0]), str(pair_hits[0][1]))
	var _w5: Array = db.children_of(parent_targets[0])
	var _w6: Array = db.events_of(targets[0])
	var _w7: bool = db.has_named_item(named_present[0])
	var _w8: Array = db.lost_items()

	# Sanity-verify pinned fan-outs so the benchmark contract is guaranteed.
	assert(db.items_of(targets[0]).size() == K_ITEMS, "Pinned K_ITEMS mismatch")
	assert(db.ties_of(targets[0]).size() == K_TIES, "Pinned K_TIES mismatch")
	assert(db.children_of(parent_targets[0]).size() == K_CHILDREN, "Pinned K_CHILDREN mismatch")
	assert(db.events_of(targets[0]).size() == K_EVENTS, "Pinned K_EVENTS mismatch")
	assert(db.lost_items().size() == K_LOST, "Pinned K_LOST mismatch")
	assert(db.has_named_item(named_present[0]) and not db.has_named_item(named_missing[0]), "Named item sanity mismatch")
	assert(not db.tie_between(str(pair_hits[0][0]), str(pair_hits[0][1])).is_empty(), "Tie hit sanity mismatch")
	assert(db.tie_between(str(pair_misses[0][0]), str(pair_misses[0][1])).is_empty(), "Tie miss sanity mismatch")

	var named_queries: Array[String] = []
	for i in K_NAMED:
		named_queries.append(named_present[i])
		named_queries.append(named_missing[i])

	var pair_queries: Array = []
	for i in pair_hits.size():
		pair_queries.append(pair_hits[i])
		pair_queries.append(pair_misses[i])

	return {
		"db": db,
		"targets": targets,
		"parent_targets": parent_targets,
		"pair_queries": pair_queries,
		"named_queries": named_queries,
	}


func _bench_scale_ops(fx: Dictionary, batches: int, samples: int, living_samples: int) -> Dictionary:
	var db: WorldDB = fx.db
	var targets: Array[String] = fx.targets
	var parent_targets: Array[String] = fx.parent_targets
	var pair_queries: Array = fx.pair_queries
	var named_queries: Array[String] = fx.named_queries
	var tn: int = targets.size()
	var pn: int = parent_targets.size()
	var qn: int = pair_queries.size()
	var nn: int = named_queries.size()

	var fn_living_raw := func(n: int) -> int:
		var acc: int = 0
		for _i in n:
			acc += db.living_raw().size()
		return acc
	var fn_items_of := func(n: int) -> int:
		var acc: int = 0
		for i in n:
			acc += db.items_of(targets[i % tn]).size()
		return acc
	var fn_ties_of := func(n: int) -> int:
		var acc: int = 0
		for i in n:
			acc += db.ties_of(targets[i % tn]).size()
		return acc
	var fn_tie_between := func(n: int) -> int:
		var acc: int = 0
		for i in n:
			var pair: Array = pair_queries[i % qn]
			if not db.tie_between(str(pair[0]), str(pair[1])).is_empty():
				acc += 1
		return acc
	var fn_children_of := func(n: int) -> int:
		var acc: int = 0
		for i in n:
			acc += db.children_of(parent_targets[i % pn]).size()
		return acc
	var fn_events_of := func(n: int) -> int:
		var acc: int = 0
		for i in n:
			acc += db.events_of(targets[i % tn]).size()
		return acc
	var fn_has_named := func(n: int) -> int:
		var acc: int = 0
		for i in n:
			if db.has_named_item(named_queries[i % nn]):
				acc += 1
		return acc
	var fn_lost_items := func(n: int) -> int:
		var acc: int = 0
		for _i in n:
			acc += db.lost_items().size()
		return acc

	return {
		"living_raw": _measure_batched(batches, living_samples, fn_living_raw),
		"items_of": _measure_batched(batches, samples, fn_items_of),
		"ties_of": _measure_batched(batches, samples, fn_ties_of),
		"tie_between": _measure_batched(batches, samples, fn_tie_between),
		"children_of": _measure_batched(batches, samples, fn_children_of),
		"events_of": _measure_batched(batches, samples, fn_events_of),
		"has_named_item": _measure_batched(batches, samples, fn_has_named),
		"lost_items": _measure_batched(batches, samples, fn_lost_items),
	}


func _build_bloat_fixture(gd: GameData, n_living: int, n_dead: int, n_items: int, seed_val: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val + 9001
	var db := WorldDB.new()

	var living_ids: Array[String] = []
	living_ids.resize(n_living)
	for i in n_living:
		living_ids[i] = db.add("people", _make_person_record(i, true, rng))

	# Targets spread evenly across living people.
	var targets: Array[String] = []
	var target_set: Dictionary = {}
	var step: int = maxi(1, n_living / TARGET_COUNT)
	for ti in TARGET_COUNT:
		var idx: int = (ti * step) % n_living
		var pid: String = living_ids[idx]
		targets.append(pid)
		target_set[pid] = true

	var non_targets: Array[String] = []
	for pid in living_ids:
		if not target_set.has(pid):
			non_targets.append(pid)
	var nt_sz: int = non_targets.size()

	# Items for living people (pinned K_ITEMS per target).
	var items_added: int = 0
	for tpid in targets:
		for _k in K_ITEMS:
			db.add("items", {"owner_id": tpid, "template": "herb_common", "kind": "material", "tier": 1, "qty": 1})
			items_added += 1
	var rem_items: int = maxi(0, n_items - items_added)
	for ri in rem_items:
		db.add("items", {"owner_id": non_targets[ri % nt_sz], "template": "pill_minor", "kind": "pill", "tier": 1, "qty": 1})

	# Ties for targets (pinned K_TIES per target) + background ties.
	var seen_pairs: Dictionary = {}
	for ti in targets.size():
		var tpid: String = targets[ti]
		for ki in K_TIES:
			var partner: String = non_targets[(ti * K_TIES + ki) % nt_sz]
			var pk: String = WorldDB.tie_key(tpid, partner)
			seen_pairs[pk] = true
			db.add("ties", {"a": tpid, "b": partner, "soft": {"kind": "friend", "strength": 10.0, "last": 1}})
	for bi in n_living:
		var a_id: String = non_targets[bi % nt_sz]
		var b_id: String = non_targets[(bi * 7 + 11) % nt_sz]
		if a_id == b_id:
			continue
		var pk: String = WorldDB.tie_key(a_id, b_id)
		if not seen_pairs.has(pk):
			seen_pairs[pk] = true
			db.add("ties", {"a": a_id, "b": b_id, "soft": {"kind": "rival", "strength": 5.0, "last": 1}})

	# Events for targets (pinned K_EVENTS per target) + background events.
	for tpid in targets:
		for ei in K_EVENTS:
			db.log_event(100 + ei, ei % 4, "tick_duel", "bench", [tpid], [], [], {})
	for bi in n_living * 2:
		db.log_event(100 + (bi % 40), bi % 4, "tick_breakthrough", "bg", [non_targets[bi % nt_sz]], [], [], {})

	# Populate D dead records (+ GONE rating records for them so RatingService.refresh faces realistic dead-table bloat).
	var data_ver: String = str(gd.file("combat_rankings").get("data_version", ""))
	for di in n_dead:
		var drec: Dictionary = {
			"name": "Dead_%d" % di,
			"alive": false,
			"realm_index": di % 4,
			"stage": di % 3,
			"level": (di % 4) * 10 + 1,
			"age": 120.0 + float(di % 200),
			"death_year": 50 + (di % 400),
			"death_cause": "old_age",
			"sect_id": "s%d" % ((di % 12) + 1),
			"location_id": "l%d" % ((di % 50) + 1),
			"linh_thach": 0.0,
		}
		var dpid: String = db.add("people", drec)
		db.put("ratings", {
			"id": dpid,
			"base": 10.0,
			"offset": 0.0,
			"n": 4,
			"state": RatingService.GONE,
			"realm": di % 4,
			"version": data_ver,
			"sig": "",
			"seeds": {"season": -1, "counts": {}},
		})

	var ratings := RatingService.new(gd, db)

	# Warm all indexes + RatingService.refresh() twice to reach steady-state warm cache.
	var _w0: Array = db.living()
	var _w1: Array = db.living_raw()
	var _w2: Array = db.items_of(targets[0])
	var _w3: Array = db.ties_of(targets[0])
	var _w4: Array = db.events_of(targets[0])
	ratings.refresh()
	ratings.refresh()

	assert(db.living().size() == n_living, "Bloat fixture living count mismatch")
	assert(db.count("people") == n_living + n_dead, "Bloat fixture total people mismatch")

	return {
		"db": db,
		"ratings": ratings,
		"targets": targets,
	}


func _bench_bloat_ops(fx: Dictionary, batches: int, samples: int, living_samples: int, refresh_samples: int) -> Dictionary:
	var db: WorldDB = fx.db
	var ratings: RatingService = fx.ratings
	var targets: Array[String] = fx.targets
	var tn: int = targets.size()

	var fn_living := func(n: int) -> int:
		var acc: int = 0
		for _i in n:
			acc += db.living().size()
		return acc
	var fn_living_raw := func(n: int) -> int:
		var acc: int = 0
		for _i in n:
			acc += db.living_raw().size()
		return acc
	var fn_items_of := func(n: int) -> int:
		var acc: int = 0
		for i in n:
			acc += db.items_of(targets[i % tn]).size()
		return acc
	var fn_ties_of := func(n: int) -> int:
		var acc: int = 0
		for i in n:
			acc += db.ties_of(targets[i % tn]).size()
		return acc
	var fn_events_of := func(n: int) -> int:
		var acc: int = 0
		for i in n:
			acc += db.events_of(targets[i % tn]).size()
		return acc
	var fn_refresh := func(n: int) -> int:
		for _i in n:
			ratings.refresh()
		return n

	return {
		"living": _measure_batched(batches, living_samples, fn_living),
		"living_raw": _measure_batched(batches, living_samples, fn_living_raw),
		"items_of": _measure_batched(batches, samples, fn_items_of),
		"ties_of": _measure_batched(batches, samples, fn_ties_of),
		"events_of": _measure_batched(batches, samples, fn_events_of),
		"rating_refresh": _measure_batched(batches, refresh_samples, fn_refresh),
	}


func _measure_batched(batches: int, per_batch: int, fn: Callable) -> Dictionary:
	var n_batches: int = maxi(3, batches)
	var n_calls: int = maxi(1, per_batch)
	# One untimed warm batch to settle caches and GDScript call paths.
	var _sink: int = int(fn.call(mini(n_calls, 10)))
	var per_call_us: Array = []
	per_call_us.resize(n_batches)
	var checksum: int = 0
	for b in n_batches:
		var t0: int = Time.get_ticks_usec()
		checksum += int(fn.call(n_calls))
		var dt_us: int = Time.get_ticks_usec() - t0
		per_call_us[b] = float(dt_us) / float(n_calls)
	per_call_us.sort()
	var med_us: float = float(per_call_us[n_batches / 2])
	var min_us: float = float(per_call_us[0])
	var max_us: float = float(per_call_us[n_batches - 1])
	return {
		"median_us": med_us,
		"min_us": min_us,
		"max_us": max_us,
		"samples_total": n_batches * n_calls,
		"checksum": checksum,
	}


func _make_person_record(idx: int, alive: bool, rng: RandomNumberGenerator) -> Dictionary:
	var realm: int = 0
	var r_roll: int = idx % 100
	if r_roll >= 99:
		realm = 3
	elif r_roll >= 94:
		realm = 2
	elif r_roll >= 76:
		realm = 1
	return {
		"name": "Cultivator_%05d" % idx,
		"alive": alive,
		"realm_index": realm,
		"stage": rng.randi_range(0, 2),
		"level": realm * 10 + rng.randi_range(1, 9),
		"age": 18.0 + float(idx % 90),
		"sect_id": "s%d" % ((idx % 12) + 1),
		"location_id": "l%d" % ((idx % 50) + 1),
		"linh_thach": float(100 + (idx % 500)),
		"thien_phu": {"ngo_tinh": 10, "can_cot": 10, "tam_tinh": 10, "khi_van": 10},
		"linh_can": {"elements": {"kim": 60}},
		"techniques": {},
		"equipped": [],
		"equip_slots": {},
		"tree_nodes": [],
		"capabilities": [],
		"perks": [],
	}


func _print_report(summary: Dictionary) -> void:
	print("=== ADR-0014 AC-WD-17 WorldDB Scale & Dead-Bloat Benchmark ===")
	print("Godot: %s (%s) | seed=%d | batches=%d | lookup_samples=%d/batch | living_samples=%d/batch | refresh_samples=%d/batch | elapsed=%.2fs" % [
		str(summary.godot_version), str(summary.build_kind), int(summary.seed), int(summary.batches),
		int(summary.samples_per_batch), int(summary.living_samples_per_batch),
		int(summary.refresh_samples_per_batch), float(summary.elapsed_s),
	])
	print("")
	print("[Sub-check A] 10x Scale Test: %d people / %d items vs %d people / %d items (gate: ratio < %.1fx)" % [
		SCALE_1X_PEOPLE, SCALE_1X_ITEMS, SCALE_10X_PEOPLE, SCALE_10X_ITEMS, RATIO_LIMIT
	])
	print("%-18s %12s %12s %10s %10s %10s" % ["Operation", "1x (us/call)", "10x (us/call)", "Ratio", "Samples", "Status"])
	print("-".repeat(78))
	for row in summary.scale_10x:
		var note: String = ""
		if str(row.op) == "living_raw" and not bool(row.pass):
			note = " (O(L) array copy)"
		print("%-18s %12.3f %12.3f %9.2fx %10d %s%s" % [
			str(row.op), float(row.med_1x_us), float(row.med_10x_us), float(row.ratio),
			int(row.samples_total), "PASS" if bool(row.pass) else "FAIL", note,
		])
	print("Sub-check A (indexed O(1)/O(k) lookups < %.1fx): %s | (all 8 incl. living_raw): %s" % [
		RATIO_LIMIT,
		"PASS" if bool(summary.scale_indexed_all_pass) else "FAIL",
		"PASS" if bool(summary.scale_all_pass) else "FAIL",
	])
	print("")
	print("[Sub-check B] Dead-Record Bloat Test: L=%d living, D=0 vs D=%d dead (+ GONE ratings) (gate: ratio < %.1fx)" % [
		BLOAT_LIVING, BLOAT_DEAD, RATIO_LIMIT
	])
	print("%-18s %12s %12s %10s %10s %10s" % ["Operation", "D=0 (us/call)", "D=45k (us/call)", "Ratio", "Samples", "Status"])
	print("-".repeat(78))
	for row in summary.bloat_45k:
		print("%-18s %12.3f %12.3f %9.2fx %10d %s" % [
			str(row.op), float(row.med_d0_us), float(row.med_d45k_us), float(row.ratio),
			int(row.samples_total), "PASS" if bool(row.pass) else "FAIL",
		])
	print("Sub-check B (dead-bloat invariance < %.1fx): %s" % [
		RATIO_LIMIT, "PASS" if bool(summary.bloat_all_pass) else "FAIL"
	])
	print("")
	print("OVERALL AC-WD-17 GATE: %s" % ("PASS" if bool(summary.overall_ac_wd_17_pass) else "FAIL"))


static func _build_kind() -> String:
	if OS.has_feature("template"):
		return "release_template" if OS.has_feature("release") else "debug_template"
	return "editor_debug"


static func _parse_args(args: PackedStringArray) -> Dictionary:
	return {
		"seed": _arg_int(args, "--seed", 7),
		"batches": maxi(3, _arg_int(args, "--batches", 9)),
		"samples": maxi(100, _arg_int(args, "--samples", 600)),
		"living_samples": maxi(10, _arg_int(args, "--living-samples", 60)),
		"refresh_samples": maxi(1, _arg_int(args, "--refresh-samples", 5)),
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
