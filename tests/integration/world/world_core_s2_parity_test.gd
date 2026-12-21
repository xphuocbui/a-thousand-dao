extends DaoTestSuite
## Tier 2C Wave 2 / Wiring Lane A: End-to-end parity tests for Kernel 5 (WorldTicker S2_people)
## and Kernel 6 (TalentPlace.recompute) comparing `WorldSimBackend.force_gdscript = true` vs `false`.
##
## Coverage:
##   1. 24-season full 5,000-cultivator (`seed=101`, `ratings=on`) bit-identical parity:
##      rng.state every season, _world_digest(), w_talent (<=1e-12), event/death/stage/bt counts,
##      and full WorldDB.to_dict() save snapshot (verifying flush_all_ages/purses/econ).
##   2. 12-season 500-NPC (`ratings=off`) bit-identical parity.
##   3. Edge case (a): Beast owner dies earlier (i < j) and later (i > j) in living_list.
##   4. Edge case (b): Sect leader dies mid-S2 and successor rolls fresh bt_fate later (resume_idx).
##   5. Edge case (c): Authored p.fates ("will", "won't", bool, Array & Dictionary forms) with 0 RNG draws.
##   6. Edge case (d): Direct in-place mutation via db.get_record("people", pid)["age"] = 999.0 without db.put().
##   7. Edge case (e): Gained trait expiry, unhardened vs hardened coping expiry, waning_years add/remove + Natal pause sync.

const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _Profiler := preload("res://tools/perf/world_ticker_profiler.gd")


func before_test() -> void:
	super()
	_WorldSimBackend.force_gdscript = false


func after_test() -> void:
	_WorldSimBackend.force_gdscript = false
	super()


func _make_gd(world_cultivators: int, ratings_on: bool, event_chance: float = -1.0, base_gd: GameData = null) -> GameData:
	var gd: GameData = TestFixtures.clone_game_data(["world_generation", "combat_rankings"], base_gd)
	var wg: Dictionary = gd.file("world_generation")
	wg["people"]["world_cultivators"] = world_cultivators
	wg["people"]["world_cultivators_min"] = world_cultivators
	if event_chance >= 0.0:
		wg["tick"]["event_chance_per_season"] = event_chance
	var rk: Dictionary = gd.file("combat_rankings")
	rk["enabled"] = ratings_on
	gd.setup(gd.registry)
	gd.freeze()
	return gd


func _no_intake_gd(ratings_on: bool = false) -> GameData:
	return _make_gd(0, ratings_on, 0.0)


func _minimal_world(gd: GameData) -> Dictionary:
	var db := WorldDB.new()
	var rid: String = db.add("regions", {"name": "Thử Vực", "places": []})
	var pid: String = db.add("places", {
		"name": "Thử Thành",
		"type": "thanh",
		"kind": "thanh",
		"region_id": rid,
		"density": 1.2,
		"danger": 1,
		"market": true,
		"bounties": false,
		"links": [],
		"sect_id": "",
	})
	db.get_record("regions", rid).places.append(pid)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var ticker := WorldTicker.new(gd, db, builds)
	return {"db": db, "place_id": pid, "region_id": rid, "builds": builds, "ticker": ticker}


func _clone_ticker_world(gd: GameData, src_db: WorldDB, ratings_on: bool = false) -> Dictionary:
	var db: WorldDB = WorldDB.from_dict(src_db.to_dict(false), true, true)
	var tree := TestFixtures.tree()
	var builds := BuildGenerator.new(gd, tree, db)
	var ticker := WorldTicker.new(gd, db, builds)
	if ratings_on:
		var ratings := RatingService.new(gd, db)
		ratings.sheet_fn = builds.sheet_of
		ticker.ratings = ratings
	return {"db": db, "builds": builds, "ticker": ticker}


func _is_map_prod_cache_key(path: String, ks: String) -> bool:
	# Tier 2A MapProduction native lazy_pv path intentionally omits cosmetic
	# `local.last_herbs` / `herb_site.by_good` dict writes (map_production.gd:681-724)
	# and keeps `settle_w` inside NativeWorldGeo rather than mutating place dicts (1132, 1216).
	if ks == "last_herbs" and path.ends_with(".local"):
		return true
	if ks == "by_good" and path.ends_with(".herb_site"):
		return true
	if ks == "settle_w" and (path.ends_with(".site") or path.ends_with(".herb_site")):
		return true
	return false


func _find_first_diff(a: Variant, b: Variant, path: String, float_tol: float) -> String:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a as Dictionary
		var db_d: Dictionary = b as Dictionary
		for k in da:
			var ks: String = str(k)
			if _is_map_prod_cache_key(path, ks):
				continue
			if not db_d.has(k):
				return "%s: missing key '%s' in native (gd_sz=%d nat_sz=%d)" % [path, ks, da.size(), db_d.size()]
			var sub: String = _find_first_diff(da[k], db_d[k], "%s.%s" % [path, ks], float_tol)
			if sub != "":
				return sub
		for k in db_d:
			var ks: String = str(k)
			if _is_map_prod_cache_key(path, ks):
				continue
			if not da.has(k):
				return "%s: extra key '%s' in native (gd_sz=%d nat_sz=%d)" % [path, ks, da.size(), db_d.size()]
		return ""
	if a is Array and b is Array:
		var aa: Array = a as Array
		var ab: Array = b as Array
		if aa.size() != ab.size():
			return "%s: array size %d vs %d" % [path, aa.size(), ab.size()]
		for i in aa.size():
			var sub: String = _find_first_diff(aa[i], ab[i], "%s[%d]" % [path, i], float_tol)
			if sub != "":
				return sub
		return ""
	if (a is int or a is float) and (b is int or b is float):
		var fa: float = float(a)
		var fb: float = float(b)
		if absf(fa - fb) > float_tol:
			return "%s: numeric diff %.12f vs %.12f (delta=%s)" % [path, fa, fb, str(absf(fa - fb))]
		return ""
	if a != b:
		return "%s: value diff <%s> vs <%s>" % [path, str(a), str(b)]
	return ""


func _assert_snapshots_equal(snap_gd: Dictionary, snap_nat: Dictionary, label: String, float_tol: float = 1e-9) -> void:
	var diff: String = _find_first_diff(snap_gd, snap_nat, label, float_tol)
	assert_eq(diff, "", "%s: full WorldDB.to_dict() parity" % label)


func _build_base_sim(gd: GameData, tree: DaoDoTree, seed_v: int) -> Dictionary:
	_WorldSimBackend.force_gdscript = false
	_WorldSimBackend.clear_caches()
	var r := rng(seed_v)
	var builder := WorldBuilder.new(gd, tree)
	var base_db: WorldDB = builder.generate(r, str(seed_v))
	return {
		"snap": base_db.to_dict(false),
		"year": builder.current_year,
		"rng_state": r.state,
	}


func _run_sim_from_base(gd: GameData, tree: DaoDoTree, base: Dictionary, seed_v: int, seasons: int, ratings_on: bool, force_gd: bool) -> Dictionary:
	_WorldSimBackend.force_gdscript = force_gd
	_WorldSimBackend.clear_caches()
	var db: WorldDB = WorldDB.from_dict(base.snap as Dictionary, true, true)
	var r := rng(seed_v)
	r.state = int(base.rng_state)
	var ticker: WorldTicker = _Profiler._wire_ticker(gd, db, tree, ratings_on)
	var y: int = int(base.year)
	var s: int = 0
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))

	var rng_states: Array = []
	var w_talents: Array = []
	var news_counts: Array = []
	var news_total: int = 0
	var death_events: int = 0
	var bt_events: int = 0

	for _i in seasons:
		var evs: Array = ticker.tick(r, y, s)
		news_total += evs.size()
		rng_states.append(r.state)
		news_counts.append(evs.size())
		w_talents.append(db.get_record("world", TalentPlace.RECORD).duplicate(true))
		for raw_eid in evs:
			var ev: Dictionary = db.get_record("events", str(raw_eid))
			var et: String = str(ev.get("type", ""))
			if et == "tick_death" or et == "tick_duel_kill":
				death_events += 1
			elif et == "tick_breakthrough":
				bt_events += 1
		s += 1
		if s >= spy:
			s = 0
			y += 1

	var digest: String = _Profiler._world_digest(db, news_total)
	var living: Array = db.living()
	var sum_stage: int = 0
	var sum_realm: int = 0
	for p in living:
		sum_stage += int(p.get("stage", 0))
		sum_realm += int(p.get("realm_index", 0))

	var snap: Dictionary = db.to_dict(true)
	var dirty_after_dump := {
		"age": db._any_age_dirty,
		"purse": db._any_purse_dirty,
		"econ": db._econ_dirty,
	}
	return {
		"rng_states": rng_states,
		"w_talents": w_talents,
		"news_counts": news_counts,
		"news_total": news_total,
		"death_events": death_events,
		"bt_events": bt_events,
		"sum_stage": sum_stage,
		"sum_realm": sum_realm,
		"living_count": living.size(),
		"digest": digest,
		"snap": snap,
		"dirty_after_dump": dirty_after_dump,
		"full_builds": db._s2_full_builds,
	}


# =================================================================================================
# Test 1: 24-season full 5,000-cultivator (seed=101, ratings=on) bit-identical parity
# =================================================================================================

func test_1_24_seasons_5000_cultivators_ratings_on_bit_identical_parity() -> void:
	assert_true(_WorldSimBackend.is_native_available(), "native world_core extension must be available")
	var gd: GameData = _make_gd(5000, true)
	var tree := TestFixtures.tree()
	var base: Dictionary = _build_base_sim(gd, tree, 101)

	var res_gd: Dictionary = _run_sim_from_base(gd, tree, base, 101, 24, true, true)
	var res_nat: Dictionary = _run_sim_from_base(gd, tree, base, 101, 24, true, false)

	assert_true(int(res_nat.full_builds) >= 1, "native path populated WorldDB People SoA")
	assert_eq(res_nat.digest, res_gd.digest, "24-season 5000-NPC ratings=on _world_digest() matches identically")
	assert_eq(res_nat.news_total, res_gd.news_total, "total news event count matches")
	assert_eq(res_nat.death_events, res_gd.death_events, "death event count matches")
	assert_eq(res_nat.bt_events, res_gd.bt_events, "breakthrough event count matches")
	assert_eq(res_nat.sum_stage, res_gd.sum_stage, "living sum(stage) matches")
	assert_eq(res_nat.sum_realm, res_gd.sum_realm, "living sum(realm_index) matches")
	assert_eq(res_nat.living_count, res_gd.living_count, "living count matches")

	for i in 24:
		assert_eq(res_nat.rng_states[i], res_gd.rng_states[i], "season %d: bit-identical rng.state" % i)
		assert_eq(res_nat.news_counts[i], res_gd.news_counts[i], "season %d: identical news count" % i)
		var wt_g: Dictionary = res_gd.w_talents[i]
		var wt_n: Dictionary = res_nat.w_talents[i]
		assert_eq(int(wt_n.get("n", -1)), int(wt_g.get("n", -2)), "season %d: w_talent.n exact" % i)
		assert_near(float(wt_n.get("mean_raw", 0.0)), float(wt_g.get("mean_raw", 0.0)), 1e-12, "season %d: w_talent.mean_raw <= 1e-12" % i)
		assert_near(float(wt_n.get("mean_s", 0.0)), float(wt_g.get("mean_s", 0.0)), 1e-12, "season %d: w_talent.mean_s <= 1e-12" % i)

	assert_false(bool(res_nat.dirty_after_dump.age), "to_dict() flushed all deferred ages")
	assert_false(bool(res_nat.dirty_after_dump.purse), "to_dict() flushed all deferred purses")
	assert_false(bool(res_nat.dirty_after_dump.econ), "to_dict() flushed all deferred econ fields")
	_assert_snapshots_equal(res_gd.snap, res_nat.snap, "5000_ratings_on_24s", 1e-9)


# =================================================================================================
# Test 2: 12-season 500-NPC (ratings=off) bit-identical parity
# =================================================================================================

func test_2_12_seasons_500_npcs_ratings_off_parity() -> void:
	assert_true(_WorldSimBackend.is_native_available(), "native world_core extension must be available")
	var gd: GameData = _make_gd(500, false, -1.0, TestFixtures.small_game_data())
	var tree := TestFixtures.tree()
	var base: Dictionary = _build_base_sim(gd, tree, 202)

	var res_gd: Dictionary = _run_sim_from_base(gd, tree, base, 202, 12, false, true)
	var res_nat: Dictionary = _run_sim_from_base(gd, tree, base, 202, 12, false, false)

	assert_eq(res_nat.digest, res_gd.digest, "12-season 500-NPC ratings=off _world_digest() matches identically")
	assert_eq(res_nat.news_total, res_gd.news_total, "ratings=off news count matches")
	assert_eq(res_nat.death_events, res_gd.death_events, "ratings=off death count matches")
	assert_eq(res_nat.bt_events, res_gd.bt_events, "ratings=off breakthrough count matches")
	assert_eq(res_nat.sum_stage, res_gd.sum_stage, "ratings=off sum(stage) matches")
	assert_eq(res_nat.sum_realm, res_gd.sum_realm, "ratings=off sum(realm_index) matches")
	for i in 12:
		assert_eq(res_nat.rng_states[i], res_gd.rng_states[i], "ratings=off season %d: bit-identical rng.state" % i)
		var wt_g: Dictionary = res_gd.w_talents[i]
		var wt_n: Dictionary = res_nat.w_talents[i]
		assert_eq(int(wt_n.get("n", -1)), int(wt_g.get("n", -2)), "ratings=off season %d: w_talent.n exact" % i)
		assert_near(float(wt_n.get("mean_raw", 0.0)), float(wt_g.get("mean_raw", 0.0)), 1e-12, "ratings=off season %d: w_talent.mean_raw <= 1e-12" % i)
		assert_near(float(wt_n.get("mean_s", 0.0)), float(wt_g.get("mean_s", 0.0)), 1e-12, "ratings=off season %d: w_talent.mean_s <= 1e-12" % i)
	_assert_snapshots_equal(res_gd.snap, res_nat.snap, "500_ratings_off_12s", 1e-9)


# =================================================================================================
# Test 3 (Edge Case a): Beast owner dies earlier (i < j) AND later (i > j) in living_list
# =================================================================================================

func test_3_edge_a_beast_owner_dies_earlier_and_later_parity() -> void:
	var gd: GameData = _no_intake_gd(false)
	var qr_life: float = float(gd.realm(0).lifespan)

	# Case 1 (i < j): Owner appears BEFORE owned beasts (both listed in owner.beasts and unlisted orphan).
	var w_a := _minimal_world(gd)
	var db_a: WorldDB = w_a.db
	var pl_a: String = str(w_a.place_id)
	var owner_a: String = w_a.builds.create_person(rng(301), {"realm_index": 0, "stage": 0, "age": qr_life - 0.1, "location_id": pl_a})
	var beast_listed: String = db_a.add("people", {
		"name": "Liệt Hạc", "alive": true, "is_beast": true, "owner_id": owner_a, "is_natal": true,
		"bond_years": 5.0, "age": 10.0, "realm_index": 0, "stage": 0, "location_id": pl_a, "loyalty": 80,
	})
	var beast_unlisted: String = db_a.add("people", {
		"name": "Cô Hạc", "alive": true, "is_beast": true, "owner_id": owner_a, "is_natal": false,
		"bond_years": 2.0, "age": 12.0, "realm_index": 0, "stage": 0, "location_id": pl_a, "loyalty": 70,
	})
	var o_rec_a: Dictionary = db_a.get_record("people", owner_a)
	o_rec_a["perks"] = []
	o_rec_a["lifespan_bonus"] = 0.0
	o_rec_a["beasts"] = [beast_listed]

	var gd_a := _clone_ticker_world(gd, db_a, false)
	var nat_a := _clone_ticker_world(gd, db_a, false)
	var rg_a := rng(9101)
	var rn_a := rng(9101)
	_WorldSimBackend.force_gdscript = true
	var ev_ga: Array = gd_a.ticker.tick(rg_a, 1200, 0)
	_WorldSimBackend.force_gdscript = false
	var ev_na: Array = nat_a.ticker.tick(rn_a, 1200, 0)

	assert_eq(rn_a.state, rg_a.state, "i < j: bit-identical rng.state")
	assert_eq(ev_na.size(), ev_ga.size(), "i < j: event count matches")
	assert_false(bool(nat_a.db.get_record("people", owner_a).alive), "i < j: owner died of old age")
	assert_eq(str(nat_a.db.get_record("people", beast_listed).get("owner_id", "")), "", "i < j: listed beast released")
	assert_eq(str(nat_a.db.get_record("people", beast_unlisted).get("owner_id", "")), "", "i < j: unlisted beast orphaned cleanly")
	assert_near(float(nat_a.db.get_record("people", beast_unlisted).age), 12.25, 1e-9, "i < j: unlisted beast still aged +0.25 before orphan continue")
	_assert_snapshots_equal(gd_a.db.to_dict(true), nat_a.db.to_dict(true), "edge_a_i_lt_j", 1e-12)

	# Case 2 (i > j): Owned beast appears BEFORE owner in living_list (beast grows in S2 before owner dies later in S2).
	var w_b := _minimal_world(gd)
	var db_b: WorldDB = w_b.db
	var pl_b: String = str(w_b.place_id)
	var beast_early: String = db_b.add("people", {
		"name": "Tiền Hạc", "alive": true, "is_beast": true, "owner_id": "", "is_natal": true,
		"bond_years": 4.0, "age": 15.0, "realm_index": 0, "stage": 0, "location_id": pl_b, "loyalty": 80,
	})
	var owner_late: String = w_b.builds.create_person(rng(302), {"realm_index": 0, "stage": 0, "age": qr_life - 0.1, "location_id": pl_b})
	db_b.get_record("people", beast_early)["owner_id"] = owner_late
	var o_rec_b: Dictionary = db_b.get_record("people", owner_late)
	o_rec_b["perks"] = []
	o_rec_b["lifespan_bonus"] = 0.0
	o_rec_b["beasts"] = [beast_early]

	var gd_b := _clone_ticker_world(gd, db_b, false)
	var nat_b := _clone_ticker_world(gd, db_b, false)
	var rg_b := rng(9102)
	var rn_b := rng(9102)
	_WorldSimBackend.force_gdscript = true
	gd_b.ticker.tick(rg_b, 1200, 0)
	_WorldSimBackend.force_gdscript = false
	nat_b.ticker.tick(rn_b, 1200, 0)

	assert_eq(rn_b.state, rg_b.state, "i > j: bit-identical rng.state (beast rolled before owner died)")
	assert_false(bool(nat_b.db.get_record("people", owner_late).alive), "i > j: owner died later in same S2")
	assert_eq(str(nat_b.db.get_record("people", beast_early).get("owner_id", "")), "", "i > j: beast released when owner died")
	assert_eq(int(nat_b.db.get_record("people", beast_early).stage), int(gd_b.db.get_record("people", beast_early).stage), "i > j: beast stage matches")
	_assert_snapshots_equal(gd_b.db.to_dict(true), nat_b.db.to_dict(true), "edge_a_i_gt_j", 1e-12)


# =================================================================================================
# Test 4 (Edge Case b): Sect leader dies mid-S2 & successor rolls fresh bt_fate later (resume_idx)
# =================================================================================================

func test_4_edge_b_sect_leader_death_resume_idx_checkpoint_parity() -> void:
	var gd: GameData = _no_intake_gd(false)
	var w := _minimal_world(gd)
	var db: WorldDB = w.db
	var pl_id: String = str(w.place_id)
	var peak_fe: int = gd.stage_count(1) - 1
	var cf_life: float = float(gd.realm(2).lifespan)

	var sid: String = db.add("sects", {
		"name": "Thanh Phong Tông", "key": "test_cp_sect", "kind": "great", "status": "active",
		"hq_place_id": pl_id, "region_id": str(w.region_id), "leader_id": "", "members": [],
	})
	# Order in living_list: p_early -> p_leader (dies!) -> p_heir (rolls fresh bt_fate!) -> p_tail.
	var p_early: String = w.builds.create_person(rng(401), {"realm_index": 0, "stage": 0, "age": 25.0, "sect_id": sid, "sect_rank": "ngoai_mon", "location_id": pl_id})
	var p_leader: String = w.builds.create_person(rng(402), {"realm_index": 2, "stage": 0, "age": cf_life - 0.1, "sect_id": sid, "sect_rank": "tong_chu", "location_id": pl_id})
	var p_heir: String = w.builds.create_person(rng(403), {"realm_index": 1, "stage": peak_fe, "age": 60.0, "sect_id": sid, "sect_rank": "ngoai_mon", "location_id": pl_id})
	var p_tail: String = w.builds.create_person(rng(404), {"realm_index": 0, "stage": 0, "age": 30.0, "sect_id": sid, "sect_rank": "ngoai_mon", "location_id": pl_id})

	db.get_record("sects", sid)["leader_id"] = p_leader
	db.get_record("sects", sid)["members"] = [p_early, p_leader, p_heir, p_tail]
	var r_lead: Dictionary = db.get_record("people", p_leader)
	r_lead["perks"] = []
	r_lead["lifespan_bonus"] = 0.0
	var r_heir: Dictionary = db.get_record("people", p_heir)
	r_heir["linh_can"] = {"elements": {"kim": 85.0}, "variants": {}, "road": {}}
	r_heir["background"] = "rich_family"
	r_heir["perks"] = []
	r_heir["capabilities"] = []
	r_heir["bt_fate"] = {}

	# Find a deterministic seed where the draw for p_heir falls strictly between ngoai_mon and tong_chu odds
	# so a broken resume_idx checkpoint (stale edge_score_base) would flip p_heir's bt_fate.ok!
	var p_old: float = ProgressionEdges.npc_step_chance(r_heir, gd, db).total
	var heir_copy: Dictionary = r_heir.duplicate(true)
	heir_copy["sect_rank"] = "tong_chu"
	var p_new: float = ProgressionEdges.npc_step_chance(heir_copy, gd, db).total
	assert_true(p_new > p_old + 0.02, "tong_chu promotion materially raises Gate 1 odds (%.4f -> %.4f)" % [p_old, p_new])

	var chosen_seed: int = -1
	for cand in range(1, 500):
		var rt := rng(cand)
		rt.randf() # p_early stage draw
		var u_heir: float = rt.randf()
		if u_heir > p_old and u_heir < p_new:
			chosen_seed = cand
			break
	assert_true(chosen_seed > 0, "found deterministic seed in (p_old, p_new) window")

	var gd_w := _clone_ticker_world(gd, db, false)
	var nat_w := _clone_ticker_world(gd, db, false)
	var rg := rng(chosen_seed)
	var rn := rng(chosen_seed)
	_WorldSimBackend.force_gdscript = true
	var ev_g: Array = gd_w.ticker.tick(rg, 1200, 0)
	_WorldSimBackend.force_gdscript = false
	var ev_n: Array = nat_w.ticker.tick(rn, 1200, 0)

	assert_eq(rn.state, rg.state, "resume_idx checkpoint: bit-identical rng.state")
	assert_eq(ev_n.size(), ev_g.size(), "resume_idx checkpoint: identical event count")
	assert_eq(str(nat_w.db.get_record("sects", sid).leader_id), p_heir, "p_heir promoted to sect leader mid-S2")
	assert_eq(str(nat_w.db.get_record("people", p_heir).sect_rank), "tong_chu", "p_heir sect_rank updated to tong_chu")
	assert_true(bool(nat_w.db.get_record("people", p_heir).bt_fate.get("ok", false)), "p_heir rolled bt_fate=true using POST-promotion tong_chu odds")
	assert_near(float(nat_w.db.get_record("people", p_tail).age), 30.25, 1e-9, "p_tail aged strictly once after resume_idx")
	_assert_snapshots_equal(gd_w.db.to_dict(true), nat_w.db.to_dict(true), "edge_b_resume_idx", 1e-12)


# =================================================================================================
# Test 5 (Edge Case c): Authored p.fates ("will", "won't", bool, Array & Dict) with 0 RNG draws
# =================================================================================================

func test_5_edge_c_authored_fates_all_forms_and_zero_rng_draws() -> void:
	var gd: GameData = _no_intake_gd(false)
	var w := _minimal_world(gd)
	var db: WorldDB = w.db
	var pl_id: String = str(w.place_id)
	var peak0: int = gd.stage_count(0) - 1
	var peak1: int = gd.stage_count(1) - 1

	var p_dict_will: String = w.builds.create_person(rng(501), {"realm_index": 0, "stage": peak0, "age": 30.0, "location_id": pl_id})
	var p_dict_wont: String = w.builds.create_person(rng(502), {"realm_index": 0, "stage": peak0, "age": 30.0, "location_id": pl_id})
	var p_dict_bool: String = w.builds.create_person(rng(503), {"realm_index": 0, "stage": peak0, "age": 30.0, "location_id": pl_id})
	var p_arr_will: String = w.builds.create_person(rng(504), {"realm_index": 1, "stage": peak1, "age": 60.0, "location_id": pl_id})
	var p_arr_wont: String = w.builds.create_person(rng(505), {"realm_index": 1, "stage": peak1, "age": 60.0, "location_id": pl_id})

	db.get_record("people", p_dict_will)["bt_fate"] = {}
	db.get_record("people", p_dict_will)["fates"] = {"0": "will"}
	db.get_record("people", p_dict_wont)["bt_fate"] = {}
	db.get_record("people", p_dict_wont)["fates"] = {"0": "won't"}
	db.get_record("people", p_dict_bool)["bt_fate"] = {}
	db.get_record("people", p_dict_bool)["fates"] = {0: false}
	db.get_record("people", p_arr_will)["bt_fate"] = {}
	db.get_record("people", p_arr_will)["fates"] = ["won't", "will"]
	db.get_record("people", p_arr_wont)["bt_fate"] = {}
	db.get_record("people", p_arr_wont)["fates"] = [true, false]

	# Also build a pre-fated twin world to verify 0 RNG draws are consumed for authored bt_fate assignment.
	var twin_db: WorldDB = WorldDB.from_dict(db.to_dict(false), true, true)
	twin_db.get_record("people", p_dict_will)["bt_fate"] = {"realm": 0, "ok": true, "authored": true}
	twin_db.get_record("people", p_dict_wont)["bt_fate"] = {"realm": 0, "ok": false, "authored": true}
	twin_db.get_record("people", p_dict_bool)["bt_fate"] = {"realm": 0, "ok": false, "authored": true}
	twin_db.get_record("people", p_arr_will)["bt_fate"] = {"realm": 1, "ok": true, "authored": true}
	twin_db.get_record("people", p_arr_wont)["bt_fate"] = {"realm": 1, "ok": false, "authored": true}

	var gd_w := _clone_ticker_world(gd, db, false)
	var nat_w := _clone_ticker_world(gd, db, false)
	var twin_w := _clone_ticker_world(gd, twin_db, false)
	var rg := rng(5555)
	var rn := rng(5555)
	var rt := rng(5555)

	for s_i in 4:
		_WorldSimBackend.force_gdscript = true
		gd_w.ticker.tick(rg, 1200, s_i)
		_WorldSimBackend.force_gdscript = false
		nat_w.ticker.tick(rn, 1200, s_i)
		twin_w.ticker.tick(rt, 1200, s_i)
		assert_eq(rn.state, rg.state, "authored fates season %d: bit-identical rng.state vs GDScript" % s_i)
		if s_i == 0:
			assert_eq(rn.state, rt.state, "authored fates season 0: 0 RNG draws consumed for authored bt_fate")

	assert_eq(nat_w.db.get_record("people", p_dict_wont).get("bt_fate", {}), {"realm": 0, "ok": false, "authored": true}, "Dict 'won't' -> ok=false, authored=true")
	assert_eq(nat_w.db.get_record("people", p_dict_bool).get("bt_fate", {}), {"realm": 0, "ok": false, "authored": true}, "Dict bool false -> ok=false, authored=true")
	assert_eq(nat_w.db.get_record("people", p_arr_wont).get("bt_fate", {}), {"realm": 1, "ok": false, "authored": true}, "Array bool false -> ok=false, authored=true")
	_assert_snapshots_equal(gd_w.db.to_dict(true), nat_w.db.to_dict(true), "edge_c_authored_fates", 1e-12)


# =================================================================================================
# Test 6 (Edge Case d): Direct in-place test mutation via get_record("people", pid)["age"] = 999.0
# =================================================================================================

func test_6_edge_d_inplace_get_record_age_mutation_without_put() -> void:
	var gd: GameData = _no_intake_gd(false)
	var w := _minimal_world(gd)
	var db: WorldDB = w.db
	var pl_id: String = str(w.place_id)
	var pid_mut: String = w.builds.create_person(rng(601), {"realm_index": 0, "stage": 0, "age": 25.0, "location_id": pl_id})
	var pid_ok: String = w.builds.create_person(rng(602), {"realm_index": 0, "stage": 0, "age": 25.0, "location_id": pl_id})

	var gd_w := _clone_ticker_world(gd, db, false)
	var nat_w := _clone_ticker_world(gd, db, false)
	var rg := rng(6666)
	var rn := rng(6666)

	# Tick 0 warms People SoA and flushes S2 ages before S3/S8.3 for reload determinism (Wave 9C).
	_WorldSimBackend.force_gdscript = true
	gd_w.ticker.tick(rg, 1200, 0)
	_WorldSimBackend.force_gdscript = false
	nat_w.ticker.tick(rn, 1200, 0)
	assert_true(nat_w.db._s2_soa_ready, "People SoA warmed on Tick 0")
	assert_false(nat_w.db._any_age_dirty, "S2 ages flushed after Tick 0 for save/reload determinism")
	assert_near(float(nat_w.db.peek_record("people", pid_ok).age), 25.25, 1e-9, "Tick 0 age flushed onto dict")
	assert_eq(rn.state, rg.state, "Tick 0 bit-identical rng.state")

	# Direct in-place mutation WITHOUT db.put()!
	gd_w.db.get_record("people", pid_mut)["age"] = 999.0
	nat_w.db.get_record("people", pid_mut)["age"] = 999.0

	_WorldSimBackend.force_gdscript = true
	gd_w.ticker.tick(rg, 1200, 1)
	_WorldSimBackend.force_gdscript = false
	nat_w.ticker.tick(rn, 1200, 1)

	assert_eq(rn.state, rg.state, "Tick 1 after in-place age=999.0: bit-identical rng.state")
	assert_false(bool(nat_w.db.get_record("people", pid_mut).alive), "dirty-slot resync caught in-place age=999.0 -> died of old age")
	assert_near(float(nat_w.db.get_record("people", pid_mut).age), 999.25, 1e-9, "dying age synced accurately")
	assert_true(bool(nat_w.db.get_record("people", pid_ok).alive), "untouched NPC survived")
	assert_near(float(nat_w.db.get_record("people", pid_ok).age), 25.5, 1e-9, "untouched NPC aged +0.5 across 2 ticks")
	_assert_snapshots_equal(gd_w.db.to_dict(true), nat_w.db.to_dict(true), "edge_d_inplace_age", 1e-12)


# =================================================================================================
# Test 7 (Edge Case e): Gained expiry, unhardened vs hardened coping, waning_years + Natal pause sync
# =================================================================================================

func test_7_edge_e_trait_fades_coping_waning_and_natal_pause_parity() -> void:
	var gd: GameData = _no_intake_gd(false)
	var w := _minimal_world(gd)
	var db: WorldDB = w.db
	var pl_id: String = str(w.place_id)
	var year: int = 1200
	var season: int = 0
	var abs_s: int = MapChange.abs_season(year, season)
	var cf_life: float = float(gd.realm(2).lifespan)
	var w_share: float = float(NpcTraits.catalogue(gd).file.get("roll_v2", {}).get("waning_share", 0.10))

	# 1. Gained trait expiry (one expires now, one later)
	var p_gain: String = w.builds.create_person(rng(701), {"realm_index": 0, "stage": 0, "age": 30.0, "location_id": pl_id})
	db.get_record("people", p_gain)["npc_traits"]["gained"] = [
		{"id": "humbled", "expires": abs_s, "target": ""},
		{"id": "grieving", "expires": abs_s + 5, "target": ""},
	]
	# 2. Unhardened coping expiry (fades now)
	var p_cop_u: String = w.builds.create_person(rng(702), {"realm_index": 0, "stage": 0, "age": 30.0, "location_id": pl_id})
	db.get_record("people", p_cop_u)["npc_traits"]["coping"] = {"id": "guarded", "hardened": false, "expires": abs_s, "refreshes": 0}
	# 3. Hardened coping (expires <= abs_s MUST NOT fade)
	var p_cop_h: String = w.builds.create_person(rng(703), {"realm_index": 0, "stage": 0, "age": 30.0, "location_id": pl_id})
	db.get_record("people", p_cop_h)["npc_traits"]["coping"] = {"id": "guarded", "hardened": true, "expires": abs_s - 2, "refreshes": 2}
	# 4. CF NPC with Natal artifact crossing into waning_years (add waning + sync_natal_pause)
	var p_wane_add: String = w.builds.create_person(rng(704), {"realm_index": 2, "stage": 0, "age": cf_life * (1.0 - w_share) - 0.1, "location_id": pl_id})
	var r_wa: Dictionary = db.get_record("people", p_wane_add)
	r_wa["perks"] = []
	r_wa["lifespan_bonus"] = 0.0
	r_wa["npc_traits"]["health"] = []
	var nat_item_id: String = db.add("items", {
		"name": "Bản Mệnh Kiếm", "kind": "artifact", "category": "weapon", "grade": 3,
		"owner_id": p_wane_add, "bound": true, "natal": true,
	})
	r_wa["natal_item_id"] = nat_item_id
	r_wa["natal_paused"] = false
	r_wa["natal_anchor_season"] = abs_s - 4
	r_wa["natal_base_seasons"] = 10
	var eq_wa: Array = Array(r_wa.get("equipped", []))
	if not eq_wa.has(nat_item_id):
		eq_wa.append(nat_item_id)
	r_wa["equipped"] = eq_wa
	# 5. Young NPC holding stale waning_years -> must be removed
	var p_wane_rem: String = w.builds.create_person(rng(705), {"realm_index": 0, "stage": 0, "age": 25.0, "location_id": pl_id})
	db.get_record("people", p_wane_rem)["npc_traits"]["health"] = ["waning_years"]

	var gd_w := _clone_ticker_world(gd, db, false)
	var nat_w := _clone_ticker_world(gd, db, false)
	var rg := rng(7777)
	var rn := rng(7777)

	for step in 2:
		_WorldSimBackend.force_gdscript = true
		gd_w.ticker.tick(rg, year, season + step)
		_WorldSimBackend.force_gdscript = false
		nat_w.ticker.tick(rn, year, season + step)
		assert_eq(rn.state, rg.state, "edge_e step %d: bit-identical rng.state" % step)

	var nt_gain: Array = Array(nat_w.db.get_record("people", p_gain).npc_traits.get("gained", []))
	assert_eq(nt_gain.size(), 1, "expired gained trait removed, future gained trait kept")
	assert_eq(str((nt_gain[0] as Dictionary).get("id", "")), "grieving", "kept gained trait is grieving")
	assert_true(Dictionary(nat_w.db.get_record("people", p_cop_u).npc_traits.get("coping", {})).is_empty(), "unhardened coping expired")
	assert_eq(str(Dictionary(nat_w.db.get_record("people", p_cop_h).npc_traits.get("coping", {})).get("id", "")), "guarded", "hardened coping preserved")
	assert_true(Array(nat_w.db.get_record("people", p_wane_add).npc_traits.get("health", [])).has("waning_years"), "waning_years granted on threshold cross")
	assert_false(Array(nat_w.db.get_record("people", p_wane_rem).npc_traits.get("health", [])).has("waning_years"), "waning_years removed when outside threshold")
	_assert_snapshots_equal(gd_w.db.to_dict(true), nat_w.db.to_dict(true), "edge_e_traits_waning_natal", 1e-12)


# =================================================================================================
# Test 8 (Balance Tuning P1-2): Per-realm stage_chance_by_realm [18, 28, 60, 120, 220] & scalar compat
# =================================================================================================

func test_8_per_realm_stage_chance_array_and_scalar_compat_parity() -> void:
	var gd_base: GameData = _no_intake_gd(false)
	var ns_cfg: Variant = gd_base.world_gen().tick.get("npc_cultivation_seasons_per_stage")
	assert_true(ns_cfg is Array, "shipped npc_cultivation_seasons_per_stage must be a per-realm Array")
	assert_eq(ns_cfg, [18, 28, 60, 120, 220], "shipped per-realm seasons per stage matches P1-2 [18, 28, 60, 120, 220]")

	# Clone GameData with talent_gamma = 0.0 so tp_mult == 1.0 cleanly isolates per-realm stage rates.
	var gd_arr: GameData = TestFixtures.clone_game_data(["world_generation"], gd_base)
	gd_arr.file("world_generation")["tick"]["talent_gamma"] = 0.0
	gd_arr.setup(gd_arr.registry)
	gd_arr.freeze()

	var w := _minimal_world(gd_arr)
	var db: WorldDB = w.db
	var pl_id: String = str(w.place_id)
	var r0_ids: Array = []
	var r3_ids: Array = []
	for i in 200:
		var p0: String = w.builds.create_person(rng(8000 + i), {"realm_index": 0, "stage": 0, "age": 20.0, "location_id": pl_id})
		var rec0: Dictionary = db.get_record("people", p0)
		rec0["prov"] = 0.0
		rec0["stone_boost"] = 0.0
		rec0.erase("tie_rows")
		r0_ids.append(p0)
		var p3: String = w.builds.create_person(rng(8500 + i), {"realm_index": 3, "stage": 0, "age": 220.0, "location_id": pl_id})
		var rec3: Dictionary = db.get_record("people", p3)
		rec3["prov"] = 0.0
		rec3["stone_boost"] = 0.0
		rec3.erase("tie_rows")
		r3_ids.append(p3)

	var gd_w := _clone_ticker_world(gd_arr, db, false)
	var nat_w := _clone_ticker_world(gd_arr, db, false)
	var rg := rng(8888)
	var rn := rng(8888)
	for step in 12:
		_WorldSimBackend.force_gdscript = true
		gd_w.ticker.tick(rg, 1200 + step / 4, step % 4)
		_WorldSimBackend.force_gdscript = false
		nat_w.ticker.tick(rn, 1200 + step / 4, step % 4)
		assert_eq(rn.state, rg.state, "per-realm stage_chance season %d: bit-identical rng.state" % step)

	var r0_gd: int = 0
	var r0_nat: int = 0
	var r3_gd: int = 0
	var r3_nat: int = 0
	for pid in r0_ids:
		r0_gd += int(gd_w.db.get_record("people", str(pid)).get("stage", 0))
		r0_nat += int(nat_w.db.get_record("people", str(pid)).get("stage", 0))
	for pid in r3_ids:
		r3_gd += int(gd_w.db.get_record("people", str(pid)).get("stage", 0))
		r3_nat += int(nat_w.db.get_record("people", str(pid)).get("stage", 0))

	assert_eq(r0_nat, r0_gd, "R0 total stage gains match between native and GDScript")
	assert_eq(r3_nat, r3_gd, "R3 total stage gains match between native and GDScript")
	assert_true(r0_nat > 0, "R0 NPCs progressed at least one stage (%d)" % r0_nat)
	assert_true(r0_nat > 2 * r3_nat, "R0 (N=18) stage progression (%d) must strictly exceed 2x R3 (N=120) (%d)" % [r0_nat, r3_nat])
	_assert_snapshots_equal(gd_w.db.to_dict(true), nat_w.db.to_dict(true), "p1_2_per_realm_stage_chance", 1e-12)

	# Backward-compatibility check: scalar override (= 1) applies uniformly across all realms.
	var gd_scl: GameData = TestFixtures.clone_game_data(["world_generation"], gd_arr)
	gd_scl.file("world_generation")["tick"]["npc_cultivation_seasons_per_stage"] = 1
	gd_scl.setup(gd_scl.registry)
	gd_scl.freeze()

	var ws := _minimal_world(gd_scl)
	var dbs: WorldDB = ws.db
	var pls: String = str(ws.place_id)
	var s_r0: String = ws.builds.create_person(rng(8901), {"realm_index": 0, "stage": 0, "age": 20.0, "location_id": pls})
	var s_r3: String = ws.builds.create_person(rng(8902), {"realm_index": 3, "stage": 0, "age": 220.0, "location_id": pls})
	dbs.get_record("people", s_r0)["prov"] = 0.0
	dbs.get_record("people", s_r0)["stone_boost"] = 0.0
	dbs.get_record("people", s_r3)["prov"] = 0.0
	dbs.get_record("people", s_r3)["stone_boost"] = 0.0

	var gd_s := _clone_ticker_world(gd_scl, dbs, false)
	var nat_s := _clone_ticker_world(gd_scl, dbs, false)
	var rgs := rng(8999)
	var rns := rng(8999)
	_WorldSimBackend.force_gdscript = true
	gd_s.ticker.tick(rgs, 1200, 0)
	_WorldSimBackend.force_gdscript = false
	nat_s.ticker.tick(rns, 1200, 0)

	assert_eq(rns.state, rgs.state, "scalar override: bit-identical rng.state")
	assert_eq(int(nat_s.db.get_record("people", s_r0).get("stage", 0)), 1, "scalar=1 advances R0 stage 0 -> 1")
	assert_eq(int(nat_s.db.get_record("people", s_r3).get("stage", 0)), 1, "scalar=1 advances R3 stage 0 -> 1")
	_assert_snapshots_equal(gd_s.db.to_dict(true), nat_s.db.to_dict(true), "p1_2_scalar_compat", 1e-12)


# =================================================================================================
# Test 9 (Cycle 3 Wave 3C): Native S2 mort_mult & bt_mult parity + zero PeopleSoA invalidation
# =================================================================================================

func test_9_storyteller_mort_mult_and_bt_mult_native_parity() -> void:
	assert_true(_WorldSimBackend.is_native_available(), "native world_core extension must be available")
	var gd: GameData = _make_gd(500, false, -1.0, TestFixtures.small_game_data())
	var tree := TestFixtures.tree()
	var base: Dictionary = _build_base_sim(gd, tree, 909)

	# Case A: mort_mult = 1.3 (triggers shortened lifespan + organic mortality hazard), bt_mult = 1.2
	# (matches immortal_ascendance + elevated mortality). Verify 100% Native <-> Forced-GDScript parity
	# AND verify PeopleSoA is built once and NEVER invalidated across all 12 seasons!
	var snap_a: Dictionary = (base.snap as Dictionary).duplicate(true)
	var db_seed_a: WorldDB = WorldDB.from_dict(snap_a, true, true)
	StorytellerRules.apply_rules(db_seed_a, {
		"preset": "custom",
		"mortality_mult": 1.3,
		"breakthrough_mult": 1.2,
	}, gd)
	var base_a := {
		"snap": db_seed_a.to_dict(false),
		"year": base.year,
		"rng_state": base.rng_state,
	}

	var res_gd_a: Dictionary = _run_sim_from_base(gd, tree, base_a, 909, 12, false, true)
	var res_nat_a: Dictionary = _run_sim_from_base(gd, tree, base_a, 909, 12, false, false)

	assert_eq(int(res_nat_a.full_builds), 1, "mort=1.3/bt=1.2: PeopleSoA built once and NEVER invalidated across 12 seasons")
	assert_eq(res_nat_a.digest, res_gd_a.digest, "mort=1.3/bt=1.2: _world_digest() bit-identical")
	assert_eq(res_nat_a.news_total, res_gd_a.news_total, "mort=1.3/bt=1.2: news_total identical")
	assert_eq(res_nat_a.death_events, res_gd_a.death_events, "mort=1.3/bt=1.2: death_events identical")
	assert_true(int(res_nat_a.death_events) > 0, "mort=1.3/bt=1.2: organic mortality produced deaths (%d)" % int(res_nat_a.death_events))
	assert_eq(res_nat_a.bt_events, res_gd_a.bt_events, "mort=1.3/bt=1.2: bt_events identical")
	assert_eq(res_nat_a.sum_stage, res_gd_a.sum_stage, "mort=1.3/bt=1.2: sum_stage identical")
	assert_eq(res_nat_a.sum_realm, res_gd_a.sum_realm, "mort=1.3/bt=1.2: sum_realm identical")
	assert_eq(res_nat_a.living_count, res_gd_a.living_count, "mort=1.3/bt=1.2: living_count identical")
	for i in 12:
		assert_eq(res_nat_a.rng_states[i], res_gd_a.rng_states[i], "mort=1.3/bt=1.2 season %d: bit-identical rng.state" % i)
	_assert_snapshots_equal(res_gd_a.snap, res_nat_a.snap, "mort_1_3_bt_1_2_12s", 1e-9)

	# Case B: mort_mult = 0.7 (extended lifespan, no extra hazard), bt_mult = 1.5 (high breakthrough boost).
	var snap_b: Dictionary = (base.snap as Dictionary).duplicate(true)
	var db_seed_b: WorldDB = WorldDB.from_dict(snap_b, true, true)
	StorytellerRules.apply_rules(db_seed_b, {
		"preset": "custom",
		"mortality_mult": 0.7,
		"breakthrough_mult": 1.5,
	}, gd)
	var base_b := {
		"snap": db_seed_b.to_dict(false),
		"year": base.year,
		"rng_state": base.rng_state,
	}

	var res_gd_b: Dictionary = _run_sim_from_base(gd, tree, base_b, 909, 12, false, true)
	var res_nat_b: Dictionary = _run_sim_from_base(gd, tree, base_b, 909, 12, false, false)

	assert_eq(int(res_nat_b.full_builds), 1, "mort=0.7/bt=1.5: PeopleSoA built once and NEVER invalidated across 12 seasons")
	assert_eq(res_nat_b.digest, res_gd_b.digest, "mort=0.7/bt=1.5: _world_digest() bit-identical")
	assert_eq(res_nat_b.death_events, res_gd_b.death_events, "mort=0.7/bt=1.5: death_events identical")
	assert_eq(res_nat_b.bt_events, res_gd_b.bt_events, "mort=0.7/bt=1.5: bt_events identical")
	for i in 12:
		assert_eq(res_nat_b.rng_states[i], res_gd_b.rng_states[i], "mort=0.7/bt=1.5 season %d: bit-identical rng.state" % i)
	_assert_snapshots_equal(res_gd_b.snap, res_nat_b.snap, "mort_0_7_bt_1_5_12s", 1e-9)


# =================================================================================================
# Test 10 (Cycle 9 #7a & #10): TC/KD thermostats, count_s2_living_realms, and scan_rating_refresh_fast
# =================================================================================================

func test_10_cycle9_thermostats_and_rating_refresh_fast_parity() -> void:
	assert_true(_WorldSimBackend.is_native_available(), "native world_core extension must be available")
	var s2_script := preload("res://src/gameplay/world/world_ticker_s2.gd")
	assert_near(s2_script.tc_thermostat_mult(860), 1.0, 1e-6, "tc_thermostat_mult == 1.0 at target 860")
	assert_true(s2_script.tc_thermostat_mult(700) > 1.4, "tc_thermostat_mult boosts LK->TC when TC dips to 700")
	assert_near(s2_script.kd_thermostat_mult(225), 1.0, 1e-6, "kd_thermostat_mult == 1.0 at target 225")
	assert_true(s2_script.kd_thermostat_mult(180) > 2.0, "kd_thermostat_mult widened upper clamp recovers KD dips")
	assert_near(s2_script.kd_thermostat_mult(100), 2.40, 1e-6, "kd_thermostat_mult upper clamp == 2.40")

	# Verify scan_rating_refresh_fast matches pure GDScript RatingService.refresh() bit-for-bit across
	# initial cold scan, steady-state warm skip, and in-place mutation invalidation (stage/equip/tech).
	var gd: GameData = _make_gd(200, true, 0.0, TestFixtures.small_game_data())
	var tree := TestFixtures.tree()
	var base: Dictionary = _build_base_sim(gd, tree, 910)

	var db_gd: WorldDB = WorldDB.from_dict(base.snap as Dictionary, true, true)
	var db_nat: WorldDB = WorldDB.from_dict(base.snap as Dictionary, true, true)
	var rs_gd := RatingService.new(gd, db_gd)
	var rs_nat := RatingService.new(gd, db_nat)

	_WorldSimBackend.force_gdscript = true
	rs_gd.refresh(1)
	_WorldSimBackend.force_gdscript = false
	rs_nat.refresh(1)

	# Mark every living NPC RATED with its current sig so scan_rating_refresh_fast exercises the RATED fast path.
	for db_pair in [[db_gd, rs_gd], [db_nat, rs_nat]]:
		var dbi: WorldDB = db_pair[0] as WorldDB
		var rsi: RatingService = db_pair[1] as RatingService
		for raw_p in dbi.living_raw():
			var pd: Dictionary = raw_p as Dictionary
			var pid: String = str(pd.get("id", ""))
			var rec: Dictionary = dbi.get_record(RatingService.TABLE, pid)
			if not rec.is_empty():
				rec["state"] = RatingService.RATED
				rec["sig"] = rsi.build_sig(pd)
				rec["version"] = str(rsi.knob("data_version"))

	# Warm refresh 1 (populates _native_sig_fp) and warm refresh 2 (hits C++ skip path).
	_WorldSimBackend.force_gdscript = true
	rs_gd.refresh(2)
	rs_gd.refresh(3)
	_WorldSimBackend.force_gdscript = false
	rs_nat.refresh(2)
	var pre_hits: int = rs_nat.sig_cache_hits
	rs_nat.refresh(3)
	assert_true(rs_nat.sig_cache_hits > pre_hits, "native scan_rating_refresh_fast skipped unchanged RATED NPCs")

	# Mutate one NPC's stage and verify BOTH native & GDScript mark it STALE identically.
	var mut_pid: String = ""
	for raw_p in db_nat.living_raw():
		var pd: Dictionary = raw_p as Dictionary
		if not bool(pd.get("is_player", false)):
			mut_pid = str(pd.get("id", ""))
			break
	assert_true(mut_pid != "", "found non-player living NPC to mutate")
	for dbi in [db_gd, db_nat]:
		var mp: Dictionary = (dbi as WorldDB).get_record("people", mut_pid)
		mp["stage"] = int(mp.get("stage", 0)) + 1

	_WorldSimBackend.force_gdscript = true
	rs_gd.refresh(4)
	_WorldSimBackend.force_gdscript = false
	rs_nat.refresh(4)
	assert_eq(
		str(db_nat.get_record(RatingService.TABLE, mut_pid).get("state", "")),
		RatingService.STALE,
		"mutated NPC marked STALE by native refresh"
	)
	_assert_snapshots_equal(db_gd.to_dict(true), db_nat.to_dict(true), "rating_refresh_fast_parity", 1e-12)


func test_cycle10_save_pruning_and_cast_sect_ledger() -> void:
	const _Pruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")
	# 1. Cross-sect transfer logs sect_defect (old) + sect_join (new), and demotion logs sect_defect (demoted:...).
	var db := WorldDB.new()
	db.set_sim_clock(1250, 1)
	var rec := {
		"id": "p_cast_1",
		"name": "Elder Test",
		"alive": true,
		"is_special_cast": true,
		"cast_key": "elder_test",
		"sect_id": "s1",
		"sect_rank": "tong_chu",
		"location_id": "l1",
		"life_ledger": [],
	}
	db.put("people", rec)
	rec["sect_id"] = "s2"
	rec["sect_rank"] = "truong_lao"
	db.put("people", rec)
	var ll1: Array = db.peek_record("people", "p_cast_1").get("life_ledger", []) as Array
	var saw_defect_s1 := false
	var saw_join_s2 := false
	for e in ll1:
		if e is Dictionary:
			if str(e.get("kind", "")) == "sect_defect" and str(e.get("sect_id", "")) == "s1":
				saw_defect_s1 = true
			if str(e.get("kind", "")) == "sect_join" and str(e.get("sect_id", "")) == "s2":
				saw_join_s2 = true
	assert_true(saw_defect_s1, "cross-sect transfer records sect_defect on prev_sid")
	assert_true(saw_join_s2, "cross-sect transfer records sect_join on cur_sid")
	db.set_sim_clock(1251, 2)
	rec["sect_rank"] = "noi_mon"
	db.put("people", rec)
	var ll2: Array = db.peek_record("people", "p_cast_1").get("life_ledger", []) as Array
	var saw_demoted := false
	for e in ll2:
		if e is Dictionary and str(e.get("kind", "")) == "sect_defect" and str(e.get("detail", "")).begins_with("demoted:"):
			saw_demoted = true
	assert_true(saw_demoted, "rank demotion records sect_defect with demoted: detail")

	# 2. Dead cast referenced in w_world_ledgers still gets slimmed (keeping life_ledger & header, capping memories at 8).
	var db_gd := WorldDB.new()
	var db_nat := WorldDB.new()
	for dbi in [db_gd, db_nat]:
		var dead_mems: Array = []
		for mi in 14:
			dead_mems.append({"yr": 1200 + mi, "s": 0, "kind": "duel_win"})
		dbi.put("people", {
			"id": "p10",
			"name": "Ancient Elder",
			"alive": false,
			"death_year": 1220,
			"cast_key": "ancient_elder",
			"dao_lineage_id": "lin_1",
			"signature_forged_item_name": "Sunblade",
			"secret": "hidden_a",
			"secrets": "hidden_a",
			"wants": {"goal": "power"},
			"tree_nodes": [1, 2, 3, 4, 5],
			"techniques": {"t1": {"layer": 3}},
			"life_ledger": [{"y": 1210, "sn": 0, "kind": "breakthrough", "detail": "kd"}],
			"memories": dead_mems,
		})
		dbi.put("people", {"id": "p_pl", "name": "Player", "alive": true, "is_player": true})
		dbi.put("world", {"id": "w_world_ledgers", "dynasties": {"s1": [{"leader_id": "p10"}]}})
		dbi.put("event_followups", {"id": "u1", "root_id": "p10", "due_season": 4804})
		dbi.put("event_followups", {"id": "u2", "root_id": "p_pl", "due_season": 4804})
		dbi.put("event_followups", {"id": "u3", "root_id": "p_live", "due_season": 4804})
		dbi.put("people", {"id": "p_live", "name": "Live NPC", "alive": true})
		dbi.put("event_meta", {
			"id": "pacing",
			"last_fired": {"p10|ev": 5200, "p_live|ev": 5190, "p_live|old": 4800, "p_pl|ev": 4800},
			"fired_life": {"p10|ev": true, "p_live|ev": true},
			"season_counts": {"5190": 1, "5200": 2},
		})
		dbi.put("event_flags", {"id": "flag:p10|x", "kind": "flag", "scope_id": "p10", "expires_season": -1})
		dbi.put("event_flags", {"id": "flag:world|exp", "kind": "flag", "scope_id": "world", "expires_season": 5000})
		dbi.put("event_flags", {"id": "flag:p_live|ok", "kind": "flag", "scope_id": "p_live", "expires_season": 6000})
		dbi.put("standing", {"id": "s1:p10", "sect": "s1", "person": "p10", "standing": 5.0})
		dbi.put("standing", {"id": "s1:p_live", "sect": "s1", "person": "p_live", "standing": 5.0})
		# Old routine rel_lull cast_life (must prune) vs authored annal cast_life (must keep).
		dbi.put("events", {
			"id": "e_lull_old",
			"year": 1220,
			"season": 0,
			"type": "cast_life",
			"people": ["p10"],
			"data": {"person_id": "p10", "rel_lull_kind": "rival_clash"},
		})
		dbi.put("events", {
			"id": "e_annal_old",
			"year": 1220,
			"season": 0,
			"type": "cast_life",
			"people": ["p10"],
			"data": {"id": "CL-1", "tier": "annal", "authored": true, "rel_lull_kind": "rival_clash"},
		})
		dbi.put("events", {
			"id": "e_lull_recent",
			"year": 1270,
			"season": 0,
			"type": "cast_life",
			"people": ["p10"],
			"data": {"person_id": "p10", "rel_lull_kind": "rival_clash"},
		})
	_WorldSimBackend.force_gdscript = true
	var p_gd: int = _Pruning.prune_old_events(db_gd, 1300, "p_pl", 50, {}, [], {}, {}, 10)
	_Pruning.prune_expired_event_state(db_gd, 5200, "p_pl")
	_Pruning.compact_dead_cast_records(db_gd, 1300, _Pruning._DEAD_CAST_RETAIN_YEARS, {})
	_WorldSimBackend.force_gdscript = false
	var p_nat: int = _Pruning.prune_old_events(db_nat, 1300, "p_pl", 50, {}, [], {}, {}, 10)
	_Pruning.prune_expired_event_state(db_nat, 5200, "p_pl")
	_Pruning.compact_dead_cast_records(db_nat, 1300, _Pruning._DEAD_CAST_RETAIN_YEARS, {})
	assert_eq(p_nat, p_gd, "native & GD prune_old_events match on rel_lull cast_life")
	assert_eq(p_nat, 1, "only expired non-authored rel_lull cast_life pruned")
	assert_false(db_nat.has_record("events", "e_lull_old"), "expired rel_lull pruned")
	assert_true(db_nat.has_record("events", "e_annal_old"), "authored annal preserved")
	assert_true(db_nat.has_record("events", "e_lull_recent"), "recent rel_lull preserved")
	var dc: Dictionary = db_nat.peek_record("people", "p10")
	assert_true(bool(dc.get("cast_compacted", false)), "world_ledger-referenced dead elder still slimmed")
	assert_false(dc.has("tree_nodes"), "tree_nodes stripped")
	assert_false(dc.has("secret") or dc.has("secrets") or dc.has("wants"), "secret/secrets/wants stripped")
	assert_eq((dc.get("memories", []) as Array).size(), 8, "dead cast memories capped at 8")
	assert_eq((dc.get("life_ledger", []) as Array).size(), 1, "life_ledger preserved")
	assert_eq(str(dc.get("signature_forged_item_name", "")), "Sunblade", "signature relic preserved")
	assert_false(db_nat.has_record("event_followups", "u1"), "dead-root followup pruned")
	assert_true(db_nat.has_record("event_followups", "u2"), "player followup preserved")
	assert_false(db_nat.has_record("event_followups", "u3"), "overdue NPC followup pruned")
	var pc: Dictionary = db_nat.peek_record("event_meta", "pacing")
	assert_false((pc.get("last_fired", {}) as Dictionary).has("p10|ev"), "dead last_fired pruned")
	assert_false((pc.get("last_fired", {}) as Dictionary).has("p_live|old"), "stale last_fired pruned")
	assert_true((pc.get("last_fired", {}) as Dictionary).has("p_live|ev"), "fresh live last_fired kept")
	assert_true((pc.get("last_fired", {}) as Dictionary).has("p_pl|ev"), "player last_fired kept")
	assert_false((pc.get("season_counts", {}) as Dictionary).has("5190"), "old season_counts pruned")
	assert_true((pc.get("season_counts", {}) as Dictionary).has("5200"), "recent season_counts kept")
	assert_false(db_nat.has_record("event_flags", "flag:p10|x"), "dead-NPC flag pruned")
	assert_false(db_nat.has_record("event_flags", "flag:world|exp"), "expired flag pruned")
	assert_true(db_nat.has_record("event_flags", "flag:p_live|ok"), "active live flag kept")
	assert_false(db_nat.has_record("standing", "s1:p10"), "dead standing pruned")
	assert_true(db_nat.has_record("standing", "s1:p_live"), "live standing kept")
	_assert_snapshots_equal(db_gd.to_dict(true), db_nat.to_dict(true), "cycle10_pruning_parity", 1e-12)
