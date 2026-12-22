extends DaoTestSuite
## RatingService (ADR-0003 step 3; Power Rankings rules 2, 4, 5, 6, 13, 15, Formulas B, G) on the measured ladder in
## assets/data/combat_rankings.json.


static var _shipped: GameData = null


static func _shipped_gd() -> GameData:
	if _shipped == null:
		_shipped = GameData.load_from("res://assets/data")
	return _shipped


func _service(gd: GameData) -> RatingService:
	return RatingService.new(gd, WorldDB.new())


func test_the_flag_is_on_in_the_shipped_data_and_off_in_the_shared_test_fixture() -> void:
	# Turned on 2026-11-15 (user decision); the shared fixture turns it off for the other suites (test_fixtures.gd)
	var shipped := _shipped_gd()
	assert_true(RatingService.new(shipped, WorldDB.new()).enabled(), "combat_rankings.json enabled is true")
	assert_true(bool(shipped.combat().fight_engine.enabled), "combat_rules.json fight_engine.enabled is true (2026-11-15)")
	assert_false(_service(game_data()).enabled(), "the shared fixture keeps ratings off")


func test_a_new_fighter_is_provisional_at_its_stage_strength() -> void:
	# Rule 15, Formulas G
	var gd := game_data()
	var rs := _service(gd)
	var c := TestFixtures.character({"hoa": 50}, 50, 1, 2)
	c.id = "p1"
	var rec: Dictionary = rs.ensure(c)
	assert_eq(str(rec.state), RatingService.PROVISIONAL, "provisional")
	assert_near(float(rec.base), rs.ladder.provisional(1, 2, gd), 0.05, "Formulas G, stored to 0.1")
	assert_true(float(rec.base) > rs.ladder.anchors[1], "stage 2 above the realm's typical")
	assert_eq(rs.power_number(c), rs.ladder.power_number(float(rec.base)), "Formulas E on it")


func test_the_realms_typical_fighter_rates_near_its_anchor() -> void:
	# Formulas A, B: the typical fighter's own rating is A_r; its panel against its own ladder lands near it
	var gd := game_data()
	var rs := _service(gd)
	for r in [0, 2]:
		var rec := {"id": "t%d" % r, "base": 0.0, "offset": 0.0, "n": 0, "state": RatingService.PROVISIONAL, "realm": r,
			"seeds": {"season": -1, "counts": {}}}
		var res: Dictionary = rs.panel(rs.ladder.rung_profile(r, 0), r, rec, 7, 1, false)
		var rung: float = rs.ladder.rung_rating(r, 1) - rs.ladder.rung_rating(r, 0)
		assert_true(absf(float(res.base) - rs.ladder.anchors[r]) <= 3.0 * rung,
			"realm %d: base %.0f within 3 rungs of A_r %.0f" % [r, float(res.base), rs.ladder.anchors[r]])


func test_panel_seeds_are_keyed_and_deterministic() -> void:
	# Rule 13, ADR-0003 decision 4
	var gd := game_data()
	var rs := _service(gd)
	var p: FighterProfile = rs.ladder.rung_profile(1, 20)
	var mk := func() -> Dictionary: return {"id": "x", "base": 0.0, "offset": 0.0, "n": 0, "state": RatingService.PROVISIONAL, "realm": 1, "seeds": {"season": -1, "counts": {}}}
	var a: Dictionary = rs.panel(p, 1, mk.call(), 42, 3, false)
	var b: Dictionary = rs.panel(p, 1, mk.call(), 42, 3, false)
	assert_eq(a.probes, b.probes, "same seed, season and fighter: the same probes and scores")
	assert_eq(a.base, b.base, "and the same base")
	var rec: Dictionary = mk.call()
	rs.panel(p, 1, rec, 42, 3, false)
	var first: Dictionary = (rec.seeds.counts as Dictionary).duplicate()
	var second: Dictionary = rs.panel(p, 1, rec, 42, 3, false)
	var added := {}
	for pr in second.probes:
		added[str(pr[0])] = int(added.get(str(pr[0]), 0)) + int(pr[1])
	for k in rec.seeds.counts:
		assert_eq(int(rec.seeds.counts[k]), int(first.get(k, 0)) + int(added.get(k, 0)),
			"rung %s: the second panel's fights continue the first's index (distinct seeds)" % k)
	rs.panel(p, 1, rec, 42, 4, false)
	assert_true(int(rec.seeds.season) == 4, "a new season starts its counts afresh")


func test_a_real_character_is_rated_and_a_new_panel_keeps_half_its_offset() -> void:
	# Rules 4, 6; AC-PR-10
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	var c := TestFixtures.character({"hoa": 50}, 50, 1, 0)
	c.id = "p7"
	var sheet := StatSheet.build(c, gd, db, null)
	var done: Dictionary = rs.run_panel(c, sheet, 5, 1)
	assert_true(bool(done.ok), "panel ran: %s" % str(done.get("errors", "")))
	var rec: Dictionary = db.get_record(RatingService.TABLE, "p7")
	assert_eq(str(rec.state), RatingService.RATED, "rated")
	assert_eq(float(rec.base), float(done.base), "base stored")
	rec["offset"] = 40.0
	rec["n"] = 15
	rs.mark_stale(c)
	assert_eq(str(rec.state), RatingService.STALE, "a build change makes it Stale")
	rs.run_panel(c, sheet, 5, 2)
	assert_near(float(rec.offset), 20.0, 1e-9, "offset_keep 0.5")
	assert_eq(int(rec.n), 7, "n kept at floor(15 x 0.5)")
	assert_eq(str(rec.state), RatingService.RATED, "rated again")


func test_an_injury_mastery_or_khi_van_is_not_a_build_change_but_a_stage_is_ac_pr_07_08() -> void:
	# Regression (2026-11-14 play session): the build signature read chiến lực, which an injury lowers, so every
	# injury and every season of recovery made the fighter Stale and re-ran its panel.
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var c := TestFixtures.character({"hoa": 50}, 50, 1, 0)
	c.id = "p7"
	var rec: Dictionary = c.to_dict()
	rec["power"] = builds.power_of(c)
	db.put("people", rec)
	var r: Dictionary = rs.refresh_person(rec)
	r["state"] = RatingService.RATED
	r["sig"] = rs.build_sig(rec)
	r["version"] = str(rs.knob("data_version"))
	rec["vitality"] = 0.5
	builds.refresh_power("p7")
	rs.refresh_person(rec)
	assert_eq(str(r.state), RatingService.RATED, "an injury is not a build change")
	for k in rec.get("techniques", {}):
		rec.techniques[k]["mastery"] = float(rec.techniques[k].get("mastery", 0.0)) + 10.0
	rs.refresh_person(rec)
	assert_eq(str(r.state), RatingService.RATED, "a season's mastery is not a build change")
	rec.thien_phu["khi_van"] = int(rec.thien_phu.get("khi_van", 50)) + 10
	rs.refresh_person(rec)
	assert_eq(str(r.state), RatingService.RATED, "gaining khí vận is not (AC-PR-08)")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(rec))
	assert_eq(rs.build_sig(saved), rs.build_sig(rec), "a save and load leaves the signature unchanged")
	rec["stage"] = 1
	rs.refresh_person(rec)
	assert_eq(str(r.state), RatingService.STALE, "a stage change is (AC-PR-07)")


func test_avatar_way_id_invalidates_build_sig_and_empty_matches_omitted() -> void:
	# R15b The Avatar Walks (5th Dao slot): non-empty avatar_way_id changes build_sig,
	# while empty avatar_way_id stays bit-identical to an omitted key.
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	var c := TestFixtures.character({"hoa": 50}, 50, 4, 0)
	c.id = "p_avatar_sig"
	var rec_omitted: Dictionary = c.to_dict()
	rec_omitted.erase("avatar_way_id")
	var rec_empty: Dictionary = rec_omitted.duplicate(true)
	rec_empty["avatar_way_id"] = ""
	var sig_omitted: String = rs.build_sig(rec_omitted)
	var sig_empty: String = rs.build_sig(rec_empty)
	assert_eq(sig_empty, sig_omitted, "empty avatar_way_id produces bit-identical build_sig to omitted key")

	var rec_kiem: Dictionary = rec_empty.duplicate(true)
	rec_kiem["avatar_way_id"] = "kiem"
	var sig_kiem: String = rs.build_sig(rec_kiem)
	assert_true(sig_kiem != sig_omitted, "setting avatar_way_id changes build_sig")

	var rec_hoa: Dictionary = rec_empty.duplicate(true)
	rec_hoa["avatar_way_id"] = "hoa"
	var sig_hoa: String = rs.build_sig(rec_hoa)
	assert_true(sig_hoa != sig_kiem, "changing avatar_way_id changes build_sig")

	# Verify refresh_person marks a Rated fighter Stale when avatar_way_id is set
	db.put("people", rec_empty)
	var rr: Dictionary = rs.refresh_person(rec_empty)
	rr["state"] = RatingService.RATED
	rr["sig"] = sig_empty
	rr["version"] = str(rs.knob("data_version"))
	rec_empty["avatar_way_id"] = "kiem"
	rs.refresh_person(rec_empty)
	assert_eq(str(rr.state), RatingService.STALE, "setting avatar_way_id marks Rated fighter Stale")


func _gd_with_cast_ratings(patch_cast: Variant) -> GameData:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	if patch_cast == null:
		files_copy.erase(RatingService.CAST_RATINGS_FILE)
	else:
		files_copy[RatingService.CAST_RATINGS_FILE] = patch_cast
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


func _make_cast_person(id: String, cast_key: String, realm: int, alive: bool = true) -> Dictionary:
	var c := TestFixtures.character({"hoa": 60}, 55, realm, 0)
	c.id = id
	c.alive = alive
	var rec: Dictionary = c.to_dict()
	rec["cast_key"] = cast_key
	return rec


func test_shipped_cast_ratings_file_matches_headers_and_counts_ac_pr_58() -> void:
	var shipped := _shipped_gd()
	assert_true(shipped.registry.has_file(RatingService.CAST_RATINGS_FILE), "cast_ratings.json is loaded by DataRegistry")
	var pre: Dictionary = shipped.file(RatingService.CAST_RATINGS_FILE)
	var hist: Dictionary = shipped.file(WorldBuilder.HISTORY_FILE)
	assert_eq(int(pre.get("schema_version", 0)), 1, "schema_version is 1")
	assert_eq(str(pre.get("data_version", "")), str(shipped.file(RatingLadder.DATA_FILE).get("data_version", "")), "data_version matches combat_rankings.json")
	assert_eq(int(pre.get("world_data_version", -1)), int(hist.get("world_data_version", 0)), "world_data_version matches world_history.json")
	assert_eq(str(pre.get("world_history_version", "")), str(hist.get("data_version", "")), "world_history_version matches world_history.json")
	assert_eq(str(pre.get("asset_digest", "")), RatingService.cast_asset_digest(shipped), "asset_digest matches shipped combat/build data")
	assert_eq(int(pre.get("cast_count", 0)), 1851, "1,851 living authored cast")
	assert_eq(int(pre.get("beast_count", 0)), 44, "44 living authored beasts (36 bonded + 8 wild)")
	assert_eq(int(pre.get("count", 0)), 1895, "1,895 total precomputed entries")
	var entries: Dictionary = pre.get("entries", {})
	assert_eq(entries.size(), 1895, "entries dictionary has 1,895 keys")
	assert_true(float(entries["mac_quy_khu"].base) > float(entries["thoi_khinh_hong"].base), "mac_quy_khu > thoi_khinh_hong on base rating")


func test_precomputed_cast_loads_matching_entries_and_reacts_to_build_changes_ac_pr_58() -> void:
	var base_gd := game_data()
	var db := WorldDB.new()
	var living_p: Dictionary = _make_cast_person("p1", "cast_live", 2, true)
	var dead_p: Dictionary = _make_cast_person("p2", "cast_dead", 2, false)
	db.put("people", living_p)
	db.put("people", dead_p)
	var tmp_rs := RatingService.new(base_gd, db)
	var sig_live: String = tmp_rs.build_sig(living_p)
	var sig_dead: String = tmp_rs.build_sig(dead_p)
	var hist: Dictionary = base_gd.file(WorldBuilder.HISTORY_FILE)
	var payload := {
		"schema_version": 1,
		"data_version": str(tmp_rs.knob("data_version")),
		"world_data_version": int(hist.get("world_data_version", 0)),
		"world_history_version": str(hist.get("data_version", "")),
		"asset_digest": RatingService.cast_asset_digest(base_gd),
		"entries": {
			"cast_live": {"base": 44123.44, "realm": 2, "sig": sig_live, "fights": 36},
			"cast_dead": {"base": 44000.0, "realm": 2, "sig": sig_dead, "fights": 36},
		},
	}
	var gd := _gd_with_cast_ratings(payload)
	var rs := RatingService.new(gd, db)
	var out: Dictionary = rs.worldgen(99, null, null, "")
	assert_eq(int(out.precomputed_cast), 1, "only living cast applied")
	assert_eq(int(out.coarse_panels), 0, "0 coarse panels spent on precomputed cast")
	assert_eq(int(out.fights), 0, "0 worldgen fights spent on precomputed cast")
	var rec: Dictionary = db.get_record(RatingService.TABLE, "p1")
	assert_eq(str(rec.state), RatingService.RATED, "matching cast starts Rated")
	assert_near(float(rec.base), 44123.4, 1e-9, "base snapped to 0.1")
	assert_near(float(rec.offset), 0.0, 1e-9, "offset starts at 0.0")
	assert_eq(int(rec.n), 0, "n starts at 0 (panel fights do not count)")
	assert_eq(str(rec.sig), sig_live, "sig recorded")
	assert_true(db.get_record(RatingService.TABLE, "p2").is_empty(), "dead cast never rated")
	# Post-load build change marks Rated -> Stale; realm breakthrough marks -> Provisional.
	living_p["stage"] = 1
	rs.refresh_person(living_p)
	assert_eq(str(rec.state), RatingService.STALE, "stage change after load marks cast Stale")
	living_p["realm_index"] = 3
	rs.refresh_person(living_p)
	assert_eq(str(rec.state), RatingService.PROVISIONAL, "realm breakthrough marks cast Provisional")


func test_precomputed_cast_falls_back_on_header_digest_realm_or_sig_mismatch_ac_pr_58() -> void:
	var base_gd := game_data()
	var hist: Dictionary = base_gd.file(WorldBuilder.HISTORY_FILE)
	var data_ver: String = str(base_gd.file(RatingLadder.DATA_FILE).get("data_version", ""))
	var wdv: int = int(hist.get("world_data_version", 0))
	var whv: String = str(hist.get("data_version", ""))
	var digest: String = RatingService.cast_asset_digest(base_gd)

	var make_valid := func(sig_a: String, sig_b: String) -> Dictionary:
		return {
			"schema_version": 1,
			"data_version": data_ver,
			"world_data_version": wdv,
			"world_history_version": whv,
			"asset_digest": digest,
			"entries": {
				"cast_a": {"base": 45000.0, "realm": 2, "sig": sig_a, "fights": 36},
				"cast_b": {"base": 46000.0, "realm": 2, "sig": sig_b, "fights": 36},
			},
		}

	# Header / missing file mismatches abort precompute completely and fall back to Rule 16 (coarse panel -> STALE).
	var bad_cases: Array = [
		["missing file", null],
		["schema_version", func(d: Dictionary): d["schema_version"] = 2],
		["data_version", func(d: Dictionary): d["data_version"] = "stale_ver"],
		["world_data_version", func(d: Dictionary): d["world_data_version"] = wdv + 99],
		["world_history_version", func(d: Dictionary): d["world_history_version"] = "old_hist"],
		["asset_digest", func(d: Dictionary): d["asset_digest"] = "0000000000000000"],
	]
	for bc in bad_cases:
		var db := WorldDB.new()
		var pa: Dictionary = _make_cast_person("p1", "cast_a", 2, true)
		db.put("people", pa)
		var sig_a: String = RatingService.new(base_gd, db).build_sig(pa)
		var payload: Variant = null
		if bc[1] != null:
			payload = make_valid.call(sig_a, sig_a)
			(bc[1] as Callable).call(payload)
		var gd := _gd_with_cast_ratings(payload)
		var rs := RatingService.new(gd, db)
		var out: Dictionary = rs.worldgen(77, null, null, "")
		assert_eq(int(out.precomputed_cast), 0, "%s mismatch applies 0 precomputed cast" % str(bc[0]))
		assert_eq(str(db.get_record(RatingService.TABLE, "p1").state), RatingService.STALE, "%s falls back to Rule 16 coarse panel" % str(bc[0]))

	# Per-person sig or realm mismatch skips only the mismatched person; valid cast_b still loads as RATED.
	var db2 := WorldDB.new()
	var pa2: Dictionary = _make_cast_person("p1", "cast_a", 2, true)
	var pb2: Dictionary = _make_cast_person("p2", "cast_b", 2, true)
	db2.put("people", pa2)
	db2.put("people", pb2)
	var tmp2 := RatingService.new(base_gd, db2)
	var partial: Dictionary = make_valid.call("wrong_sig", tmp2.build_sig(pb2))
	var gd2 := _gd_with_cast_ratings(partial)
	var rs2 := RatingService.new(gd2, db2)
	var out2: Dictionary = rs2.worldgen(78, null, null, "")
	assert_eq(int(out2.precomputed_cast), 1, "only matching cast_b loaded")
	assert_eq(str(db2.get_record(RatingService.TABLE, "p1").state), RatingService.STALE, "sig-mismatched cast_a fell back to Rule 16")
	assert_eq(str(db2.get_record(RatingService.TABLE, "p2").state), RatingService.RATED, "matching cast_b started Rated")

	var db3 := WorldDB.new()
	var pa3: Dictionary = _make_cast_person("p1", "cast_a", 2, true)
	db3.put("people", pa3)
	var bad_realm: Dictionary = make_valid.call(RatingService.new(base_gd, db3).build_sig(pa3), "unused")
	bad_realm.entries["cast_a"]["realm"] = 3
	var rs3 := RatingService.new(_gd_with_cast_ratings(bad_realm), db3)
	var out3: Dictionary = rs3.worldgen(79, null, null, "")
	assert_eq(int(out3.precomputed_cast), 0, "realm-mismatched entry skipped")
	assert_eq(str(db3.get_record(RatingService.TABLE, "p1").state), RatingService.STALE, "realm-mismatched entry fell back to Rule 16")


func test_cached_build_sig_matches_uncached_across_all_build_mutations() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	var c := TestFixtures.character({"hoa": 60, "kim": 40}, 55, 1, 0)
	c.id = "p_sig_cache"
	var it1_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Hỏa Kiếm",
		"base": "phi_kiem",
		"tier": 1,
		"grade": 2,
		"element": "hoa",
		"attack": 42.0,
		"defense": 10.0,
		"affixes": [{"stat": "artifact_attack_pct", "value": 8.0}],
		"owner_id": c.id,
	})
	var it2_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Huyền Giáp",
		"base": "dao_bao",
		"tier": 1,
		"grade": 2,
		"element": "tho",
		"attack": 0.0,
		"defense": 35.0,
		"affixes": [],
		"owner_id": c.id,
	})
	var rec: Dictionary = c.to_dict()
	rec["equipped"] = [it1_id]
	rec["equip_slots"] = {"weapon": it1_id}
	rec["techniques"] = {"t_fire": {"layer": 2, "mastery": 10.0}}
	rec["main_tech"] = "t_fire"
	rec["aux_tech"] = []
	rec["tree_nodes"] = [1, 2]
	rec["perks"] = ["p_a"]
	rec["capabilities"] = [1]
	db.put("people", rec)

	var sig0: String = rs.build_sig(rec)
	assert_eq(sig0, rs.build_sig_uncached(rec), "initial cached build_sig matches uncached")
	assert_eq(rs.build_sig(rec), sig0, "repeat call hits cache and matches")

	# Non-build mutations must keep sig identical and match uncached
	rec["techniques"]["t_fire"]["mastery"] = 95.0
	rec["thien_phu"]["khi_van"] = int(rec["thien_phu"].get("khi_van", 50)) + 25
	rec["vitality"] = 0.35
	assert_eq(rs.build_sig(rec), sig0, "mastery/khi_van/vitality leave cached build_sig unchanged")
	assert_eq(rs.build_sig(rec), rs.build_sig_uncached(rec), "non-build mutations match uncached")

	# Stage-up & realm breakthrough
	rec["stage"] = 2
	var sig_stage: String = rs.build_sig(rec)
	assert_true(sig_stage != sig0, "stage-up invalidates cached build_sig")
	assert_eq(sig_stage, rs.build_sig_uncached(rec), "stage-up matches uncached")

	rec["realm_index"] = 2
	var sig_realm: String = rs.build_sig(rec)
	assert_true(sig_realm != sig_stage, "realm change invalidates cached build_sig")
	assert_eq(sig_realm, rs.build_sig_uncached(rec), "realm change matches uncached")

	# Technique layer up (in-place nested dict edit)
	rec["techniques"]["t_fire"]["layer"] = 3
	var sig_layer: String = rs.build_sig(rec)
	assert_true(sig_layer != sig_realm, "tech layer-up invalidates cached build_sig")
	assert_eq(sig_layer, rs.build_sig_uncached(rec), "tech layer-up matches uncached")

	# Equip second item (in-place array append)
	(rec["equipped"] as Array).append(it2_id)
	(rec["equip_slots"] as Dictionary)["armor"] = it2_id
	var sig_eq: String = rs.build_sig(rec)
	assert_true(sig_eq != sig_layer, "equipping item invalidates cached build_sig")
	assert_eq(sig_eq, rs.build_sig_uncached(rec), "equipping item matches uncached")

	# In-place mutation of an equipped item record in WorldDB (equipped array itself unchanged!)
	var it1_rec: Dictionary = db.get_record("items", it1_id)
	it1_rec["attack"] = 128.0
	var sig_item_mut: String = rs.build_sig(rec)
	assert_true(sig_item_mut != sig_eq, "in-place item mutation invalidates cached build_sig")
	assert_eq(sig_item_mut, rs.build_sig_uncached(rec), "in-place item mutation matches uncached")

	# In-place tree_nodes, perks, ways, avatar_way, diagram, and companion mutations
	(rec["tree_nodes"] as Array).append(7)
	assert_eq(rs.build_sig(rec), rs.build_sig_uncached(rec), "in-place tree_nodes append matches uncached")
	(rec["perks"] as Array).append("p_b")
	assert_eq(rs.build_sig(rec), rs.build_sig_uncached(rec), "in-place perks append matches uncached")
	rec["avatar_way_id"] = "hoa"
	assert_eq(rs.build_sig(rec), rs.build_sig_uncached(rec), "avatar_way_id matches uncached")
	rec["diagram"] = {"id": "d_test", "level": 2, "placement": [1, 2], "lay": true}
	assert_eq(rs.build_sig(rec), rs.build_sig_uncached(rec), "diagram mutation matches uncached")
	rec["interaction_flags"] = {"art_guards": {"a1": ["hp_lt_50"]}, "plain_order": ["a1"]}
	assert_eq(rs.build_sig(rec), rs.build_sig_uncached(rec), "interaction_flags matches uncached")

	# Companion beast in-place mutation in people table
	db.put("people", {"id": "b_sig_1", "alive": true, "is_beast": true, "realm_index": 1, "stage": 0, "loyalty": 80})
	rec["beasts"] = ["b_sig_1"]
	var sig_b1: String = rs.build_sig(rec)
	assert_eq(sig_b1, rs.build_sig_uncached(rec), "beast add matches uncached")
	db.get_record("people", "b_sig_1")["stage"] = 2
	var sig_b2: String = rs.build_sig(rec)
	assert_true(sig_b2 != sig_b1, "beast stage mutation invalidates cached build_sig")
	assert_eq(sig_b2, rs.build_sig_uncached(rec), "beast stage mutation matches uncached")

	# JSON save/load float-normalized roundtrip + normalise_loaded() cache clear
	var saved_rec: Dictionary = JSON.parse_string(JSON.stringify(rec))
	assert_eq(rs.build_sig(saved_rec), rs.build_sig_uncached(saved_rec), "JSON roundtrip matches uncached")
	rs.normalise_loaded()
	assert_eq(rs.build_sig(rec), rs.build_sig_uncached(rec), "post-normalise_loaded matches uncached")


func test_touch_only_snapshot_prev_matches_full_snapshot_across_batches() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	for i in range(1, 21):
		var pid := "p%d" % i
		var p := {"id": pid, "alive": true, "realm_index": 1, "stage": 0, "level": 11, "power": 1.0}
		db.put("people", p)
		var rec: Dictionary = rs.refresh_person(p)
		rec["state"] = RatingService.RATED
		rec["base"] = 5000.0 + float(i) * 10.0
		rec["offset"] = 0.0
		rec["sig"] = rs.build_sig(p)
		rec["version"] = str(rs.knob("data_version"))
	# Initial full snapshot sync
	rs.snapshot_prev()
	assert_true(rs._prev_synced, "initial snapshot_prev marks prev synced")

	# Capture expected pre-batch-1 ratings for all records
	var pre_b1 := {}
	for r in db.all(RatingService.TABLE):
		pre_b1[str(r.id)] = [snappedf(float(r.base) + float(r.offset), 0.1), int(r.realm)]

	# Batch 1: panel on p1, pair fight p2 vs p3, breakthrough on p4 via refresh_person
	var p4: Dictionary = db.get_record("people", "p4")
	p4["realm_index"] = 2
	p4["stage"] = 0
	rs.refresh_person(p4)
	pre_b1["p4"] = [snappedf(float(db.get_record(RatingService.TABLE, "p4").base), 0.1), 2]

	var b1 := SeasonBatch.new(rs)
	var pj1 := SeasonBatch.PanelJob.new()
	pj1.id = "p1"
	pj1.realm = 1
	pj1.result = {"base": 5300.0, "probes": [[0, 4, 2.0]], "fights": 4}
	pj1.sig = rs.build_sig(db.peek_record("people", "p1"))
	b1.panels.append(pj1)
	rs._add_pair(b1, "p2", "p3", "match", {})
	b1.pairs[0].score = 1.0
	rs.apply_batch(b1)

	for pid in pre_b1:
		var r1: Dictionary = db.get_record(RatingService.TABLE, str(pid))
		assert_near(float(r1.get("prev", -1.0)), float(pre_b1[pid][0]), 1e-6, "batch 1 prev exact for %s" % pid)
		assert_eq(int(r1.get("prev_realm", -1)), int(pre_b1[pid][1]), "batch 1 prev_realm exact for %s" % pid)

	# Capture expected pre-batch-2 ratings (including Batch 1's mutations on p1/p2/p3!)
	var pre_b2 := {}
	for r in db.all(RatingService.TABLE):
		pre_b2[str(r.id)] = [snappedf(float(r.base) + float(r.offset), 0.1), int(r.realm)]

	# Add a brand-new NPC between Batch 1 and Batch 2
	var p_new := {"id": "p_new", "alive": true, "realm_index": 0, "stage": 1, "level": 3, "power": 1.0}
	db.put("people", p_new)
	var r_new: Dictionary = rs.refresh_person(p_new)
	pre_b2["p_new"] = [snappedf(float(r_new.base) + float(r_new.offset), 0.1), int(r_new.realm)]

	# Batch 2: only touches p6 and p7 (NOT p1/p2/p3/p4!) — p1/p2/p3's Batch 1 deltas MUST clear cleanly!
	var b2 := SeasonBatch.new(rs)
	rs._add_pair(b2, "p6", "p7", "match", {})
	b2.pairs[0].score = 0.0
	rs.apply_batch(b2)

	for pid in pre_b2:
		var r2: Dictionary = db.get_record(RatingService.TABLE, str(pid))
		assert_near(float(r2.get("prev", -1.0)), float(pre_b2[pid][0]), 1e-6, "batch 2 touch-only prev exact for %s" % pid)
		assert_eq(int(r2.get("prev_realm", -1)), int(pre_b2[pid][1]), "batch 2 touch-only prev_realm exact for %s" % pid)


func test_binary_search_nearest_rung_matches_linear_scan_including_ties_and_edges() -> void:
	var gd := game_data()
	var rs := RatingService.new(gd, WorldDB.new())
	for r in rs.ladder.realm_count():
		var lad: PackedFloat64Array = rs.ladder.ladder(r)
		var probes: Array[float] = [lad[0] - 500.0, lad[0], lad[lad.size() - 1], lad[lad.size() - 1] + 500.0]
		for i in range(0, lad.size() - 1, maxi(1, lad.size() / 12)):
			probes.append(lad[i])
			probes.append((lad[i] + lad[i + 1]) * 0.5)  # exact midpoint tie
			probes.append(lad[i] + (lad[i + 1] - lad[i]) * 0.25)
			probes.append(lad[i] + (lad[i + 1] - lad[i]) * 0.75)
		for rv in probes:
			assert_eq(
				rs.nearest_rung(r, rv),
				rs.ladder.nearest_rung(r, rv),
				"realm %d rating %.3f binary search matches linear scan" % [r, rv]
			)
	# Non-monotonic synthetic ladder falls back cleanly to linear scan
	var non_mono := RatingLadder.from_dict(
		{"k_min": -2, "k_max": 2, "rung_div": 4, "anchors": [1000.0], "ladders": [[900.0, 1100.0, 1000.0, 1200.0, 1300.0]]},
		[],
		[100.0]
	)
	rs.ladder = non_mono
	rs._ladder_strict_mono.clear()
	assert_eq(rs.nearest_rung(0, 1000.0), non_mono.nearest_rung(0, 1000.0), "non-monotonic fallback exact")


func test_natal_exact_ephemeral_key_parity_and_non_overwriting_diag() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 400)
	var rs := RatingService.new(gd, db)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	rs.sheet_fn = builds.sheet_of

	var c := TestFixtures.character({"hoa": 70}, 60, 2, 1)
	c.id = "p_natal_cache"
	var sword_id: String = db.add("items", {
		"kind": "artifact", "name": "Bản Mệnh Kiếm", "base": "phi_kiem",
		"tier": 2, "grade": 3, "element": "hoa", "attack": 90.0, "defense": 20.0,
		"affixes": [], "owner_id": c.id,
	})
	var rec: Dictionary = c.to_dict()
	rec["equipped"] = [sword_id]
	rec["equip_slots"] = {"weapon": sword_id}
	rec["natal_item_id"] = sword_id
	rec["natal_paused"] = false
	rec["natal_base_seasons"] = 16  # eff=16 at season 400 (bucket=4)
	rec["natal_anchor_season"] = 400
	db.put("people", rec)

	# Season 400 (eff=16): first plan compiles once; repeat plan on same season hits _compiled!
	var b1: SeasonBatch = rs.plan_season(17, 400, 100, 0, null, null, 200, true)
	var d1: Dictionary = rs.last_batch_diag()
	assert_eq(int(d1["profiles_compiled"]), 1, "first plan compiles natal NPC once")
	assert_eq(int(d1["profiles_cache_hit"]), 0, "first plan has 0 cache hits")
	assert_eq(int(d1["planned_season"]), 400, "planned_season recorded")
	assert_eq(int(d1["completed_season"]), -1, "completed_season is -1 before any apply")
	assert_true(int(d1["fights_worst_case"]) > 0, "fights_worst_case recorded")
	assert_true(float(d1["plan_ms"]) >= 0.0 and float(d1["compile_ms"]) >= 0.0, "plan/compile ms non-negative")

	var build_s400: Dictionary = (rs._compiled["p_natal_cache"] as Dictionary)["build"].duplicate(true)
	var _b1_repeat: SeasonBatch = rs.plan_season(17, 400, 100, 0, null, null, 200, true)
	var d1_rep: Dictionary = rs.last_batch_diag()
	assert_eq(int(d1_rep["profiles_compiled"]), 0, "same natal season does not recompile")
	assert_eq(int(d1_rep["profiles_cache_hit"]), 1, "same natal season hits _compiled cache")

	# Season 402 (eff=18, STILL inside natal_sig_bucket=4): MUST recompile with exact natal_seasons_eff=18!
	Ties.set_now(db, 402)
	var b2: SeasonBatch = rs.plan_season(17, 402, 100, 2, null, null, 200, true)
	var d2: Dictionary = rs.last_batch_diag()
	assert_eq(int(d2["profiles_compiled"]), 1, "changed natal season recompiles for exact stats")
	assert_eq(int(d2["profiles_cache_hit"]), 0, "changed natal season misses _compiled cache")
	var build_s402: Dictionary = (rs._compiled["p_natal_cache"] as Dictionary)["build"].duplicate(true)

	# Verify exact parity against direct FighterCompiler compile (no bucket-floor stat drift!) and fresh RatingService
	var c_exact := Character.from_dict(rec)
	var sh_exact := StatSheet.build_combat(c_exact, gd, db, TestFixtures.tree())
	var bf_exact: Dictionary = FighterCompiler.character_build_file(c_exact, gd, db, sh_exact, [], {"for_ranking": true})
	var pay_exact: Dictionary = Diagrams.panel_payload(gd, c_exact, sh_exact)
	if not pay_exact.is_empty():
		bf_exact["diagram"] = pay_exact
	assert_eq(
		JSON.stringify(build_s402, "", true),
		JSON.stringify(bf_exact, "", true),
		"compiled build matches direct FighterCompiler with exact natal_seasons_eff=18"
	)
	assert_true(
		JSON.stringify(build_s402, "", true) != JSON.stringify(build_s400, "", true),
		"exact natal scaling at eff=18 differs from eff=16 (not quantized to bucket floor)"
	)
	var rs_fresh := RatingService.new(gd, db)
	rs_fresh.sheet_fn = builds.sheet_of
	var _bfresh: SeasonBatch = rs_fresh.plan_season(17, 402, 100, 2, null, null, 200, true)
	assert_eq(
		JSON.stringify((rs_fresh._compiled["p_natal_cache"] as Dictionary)["build"], "", true),
		JSON.stringify(build_s402, "", true),
		"reloaded RatingService at season 402 compiles bit-identical exact build"
	)

	# Run + apply b2 (season 402), then plan b3 (season 406) WITHOUT running/applying b3:
	# starting b3 must NEVER overwrite b2's completed exec_ms, apply_ms, fights_executed, threads_used!
	b2.run(true)
	rs.apply_batch(b2)
	var d_b2_done: Dictionary = b2.last_batch_diag()
	assert_eq(rs.last_completed_batch_diag(), d_b2_done, "last_completed_batch_diag matches applied b2")
	assert_true(int(d_b2_done["fights_executed"]) > 0 and int(d_b2_done["fights_executed"]) <= int(d_b2_done["fights_worst_case"]), "0 < fights_executed <= fights_worst_case")
	assert_true(int(d_b2_done["threads_used"]) >= 1, "threads_used >= 1")
	assert_true(float(d_b2_done["exec_ms"]) >= 0.0 and float(d_b2_done["apply_ms"]) >= 0.0, "exec_ms & apply_ms non-negative")

	Ties.set_now(db, 406)
	var b3: SeasonBatch = rs.plan_season(17, 406, 101, 2, null, null, 200, true)
	var d_b3_plan: Dictionary = b3.last_batch_diag()
	assert_eq(rs.last_planned_batch_diag(), d_b3_plan, "last_planned_batch_diag matches newly planned b3")
	assert_eq(rs.last_completed_batch_diag(), d_b2_done, "planning b3 does not overwrite last_completed_batch_diag")

	var d_merged: Dictionary = rs.last_batch_diag()
	for k in [
		"planned_season", "completed_season", "fights_worst_case", "fights_planned",
		"fights_executed", "profiles_compiled", "profiles_cache_hit",
		"plan_ms", "compile_ms", "exec_ms", "apply_ms", "threads_used"
	]:
		assert_true(d_merged.has(k), "merged last_batch_diag contains key '%s'" % k)
	assert_eq(int(d_merged["planned_season"]), 406, "merged diag reports latest planned_season")
	assert_eq(int(d_merged["completed_season"]), 402, "merged diag preserves completed_season")
	assert_eq(int(d_merged["fights_executed"]), int(d_b2_done["fights_executed"]), "planning b3 does not zero fights_executed")
	assert_eq(float(d_merged["exec_ms"]), float(d_b2_done["exec_ms"]), "planning b3 does not zero exec_ms")
	assert_eq(float(d_merged["apply_ms"]), float(d_b2_done["apply_ms"]), "planning b3 does not zero apply_ms")
	assert_eq(int(d_merged["threads_used"]), int(d_b2_done["threads_used"]), "planning b3 does not zero threads_used")
	assert_eq(int(d_merged["fights_worst_case"]), int(d_b3_plan["fights_worst_case"]), "merged diag reports latest fights_worst_case")
	assert_eq(float(d_merged["plan_ms"]), float(d_b3_plan["plan_ms"]), "merged diag reports latest plan_ms")
	assert_true(b1 != null)


func test_character_build_file_tree_override_matches_default_load_map() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var tree: DaoDoTree = TestFixtures.tree()
	var c := TestFixtures.character({"hoa": 65}, 55, 1, 1)
	c.id = "p_tree_ov"
	var sh := StatSheet.build_combat(c, gd, db, tree)
	var bf_def: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh, [], {"for_ranking": true})
	var bf_ov: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh, [], {"for_ranking": true}, tree)
	assert_eq(JSON.stringify(bf_ov, "", true), JSON.stringify(bf_def, "", true), "tree_override build file bit-identical to default")


func test_natal_fast_patch_end_to_end_body_gear_cap3_and_sealing_exhaustion_inert() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 400)
	var rs := RatingService.new(gd, db)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	rs.sheet_fn = builds.sheet_of
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, rs._k)
	var nlib: RefCounted = NativeFightPack.pack_library_cached(core, nk, gd)

	# 1) Weapon natal + Cap #3 (2x nourishment delta) + second non-natal equipped item
	var c_wep := TestFixtures.character({"hoa": 75}, 65, 2, 1)
	c_wep.id = "p_nat_cap3"
	var sword_id: String = db.add("items", {
		"kind": "artifact", "name": "Bản Mệnh Hỏa Kiếm", "base": "phi_kiem",
		"tier": 2, "grade": 4, "element": "hoa", "attack": 95.0, "defense": 28.0,
		"affixes": [{"stat": "artifact_attack_pct", "value": 12.0}], "owner_id": c_wep.id,
	})
	var bell_id: String = db.add("items", {
		"kind": "artifact", "name": "Hộ Thân Chung", "base": "linh_chung",
		"tier": 2, "grade": 2, "element": "tho", "attack": 15.0, "defense": 40.0,
		"affixes": [], "owner_id": c_wep.id,
	})
	var rec_wep: Dictionary = c_wep.to_dict()
	rec_wep["equipped"] = [sword_id, bell_id]
	rec_wep["equip_slots"] = {"weapon": sword_id, "ward_gear": bell_id}
	rec_wep["natal_item_id"] = sword_id
	rec_wep["natal_paused"] = false
	rec_wep["natal_base_seasons"] = 16
	rec_wep["natal_anchor_season"] = 400
	rec_wep["capabilities"] = [3]  # Cap #3: 2x natal delta!
	rec_wep["sealing_exhaustion_seasons"] = 0
	db.put("people", rec_wep)

	# 2) body_gear natal NPC
	var c_body := TestFixtures.character({"tho": 75}, 65, 2, 1)
	c_body.id = "p_nat_body"
	var armor_id: String = db.add("items", {
		"kind": "artifact", "name": "Bản Mệnh Huyền Giáp", "base": "huyen_giap",
		"tier": 2, "grade": 4, "element": "tho", "attack": 12.0, "defense": 110.0,
		"affixes": [{"stat": "artifact_defense_pct", "value": 10.0}], "owner_id": c_body.id,
	})
	var rec_body: Dictionary = c_body.to_dict()
	rec_body["equipped"] = [armor_id]
	rec_body["equip_slots"] = {"body_gear": armor_id}
	rec_body["natal_item_id"] = armor_id
	rec_body["natal_paused"] = false
	rec_body["natal_base_seasons"] = 20
	rec_body["natal_anchor_season"] = 400
	db.put("people", rec_body)

	# Season 400: initial full compile for both NPCs
	var _b0: SeasonBatch = rs.plan_season(19, 400, 100, 0, null, null, 400, true)
	var d0: Dictionary = rs.last_batch_diag()
	assert_eq(int(d0["profiles_compiled"]), 2, "season 400 compiles both natal NPCs")
	assert_eq(int(d0["profiles_natal_patched"]), 0, "season 400 has 0 fast patches")

	# Sealing exhaustion change ALONE (0 -> 5) at same season 400 must hit cache with 0 recompiles!
	rec_wep["sealing_exhaustion_seasons"] = 5
	db.put("people", rec_wep)
	var _b_ex: SeasonBatch = rs.plan_season(19, 400, 100, 0, null, null, 400, true)
	var d_ex: Dictionary = rs.last_batch_diag()
	assert_eq(int(d_ex["profiles_compiled"]), 0, "sealing_exhaustion_seasons change does not recompile")
	assert_eq(int(d_ex["profiles_cache_hit"]), 2, "sealing_exhaustion_seasons change hits cache")

	# Season 404: Cap #3 NPC advances eff 16 -> 24 (+8), body_gear NPC advances eff 20 -> 24 (+4); BOTH fast-patch!
	Ties.set_now(db, 404)
	var _b1: SeasonBatch = rs.plan_season(19, 404, 101, 0, null, null, 400, true)
	var d1: Dictionary = rs.last_batch_diag()
	assert_eq(int(d1["profiles_compiled"]), 2, "season 404 updates both natal NPCs")
	assert_eq(int(d1["profiles_natal_patched"]), 2, "season 404 takes fast-patch for BOTH weapon+Cap3 and body_gear NPCs")

	# Verify exact build JSON, every NativeProfile field (<= 1e-12), and fight outcome vs fresh full compile!
	var rs_fresh := RatingService.new(gd, db)
	rs_fresh.sheet_fn = builds.sheet_of
	var _bfresh: SeasonBatch = rs_fresh.plan_season(19, 404, 101, 0, null, null, 400, true)
	var foe_np: RefCounted = NativeFightPack.pack_profile_cached(core, nk, rs._k, rs.ladder.rung_profile(2, 0))["handle"]
	for pid in ["p_nat_cap3", "p_nat_body"]:
		var pat_entry: Dictionary = rs._compiled[pid] as Dictionary
		var ful_entry: Dictionary = rs_fresh._compiled[pid] as Dictionary
		assert_eq(
			JSON.stringify(pat_entry["build"], "", true),
			JSON.stringify(ful_entry["build"], "", true),
			"%s fast-patched build dict bit-identical to full compile" % pid
		)
		var fp_pat: Dictionary = core.call(&"inspect_profile_natal_fields", pat_entry["profile"])
		var fp_ful: Dictionary = core.call(&"inspect_profile_natal_fields", ful_entry["profile"])
		for k_f in ["m", "ward_pts", "drain", "block", "bs_mult", "body_block", "reserved"]:
			assert_near(float(fp_pat[k_f]), float(fp_ful[k_f]), 1e-12, "%s %s exact parity" % [pid, k_f])
		var raw_p: Dictionary = core.call(&"run", pat_entry["profile"], foe_np, nk, 9101, false, {}, false)
		var raw_f: Dictionary = core.call(&"run", ful_entry["profile"], foe_np, nk, 9101, false, {}, false)
		assert_eq(int(raw_p["winner"]), int(raw_f["winner"]), "%s fight winner identical" % pid)
		assert_eq(int(raw_p["t_ms"]), int(raw_f["t_ms"]), "%s fight t_ms identical" % pid)
		assert_eq(float(raw_p["a_end"]["hp"]), float(raw_f["a_end"]["hp"]), "%s fight a_hp identical" % pid)

	# Pausing natal treasure transparently invalidates build_sig and falls back to full compile with n_mult = 1.0
	rec_wep["natal_paused"] = true
	db.put("people", rec_wep)
	var _b_pause: SeasonBatch = rs.plan_season(19, 404, 101, 0, null, null, 400, true)
	var d_pause: Dictionary = rs.last_batch_diag()
	assert_eq(int(d_pause["profiles_compiled"]), 1, "paused natal NPC recompiles")
	assert_eq(int(d_pause["profiles_natal_patched"]), 0, "paused natal NPC falls back to full compile")
	var rs_pause_ref := RatingService.new(gd, db)
	rs_pause_ref.sheet_fn = builds.sheet_of
	var _bp_ref: SeasonBatch = rs_pause_ref.plan_season(19, 404, 101, 0, null, null, 400, true)
	assert_eq(
		JSON.stringify((rs._compiled["p_nat_cap3"] as Dictionary)["build"], "", true),
		JSON.stringify((rs_pause_ref._compiled["p_nat_cap3"] as Dictionary)["build"], "", true),
		"paused natal NPC build matches fresh compile"
	)
	assert_true(nlib != null)


func test_stride_completed_diag_preserved_across_mirror_only_batch() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	rs.sheet_fn = builds.sheet_of

	for i in 2:
		var c := TestFixtures.character({"hoa": 60 + i * 5}, 55, 1, 1)
		c.id = "p_diag_%d" % i
		db.put("people", c.to_dict())

	# 1. Run & apply a stride batch (season 400)
	var b_stride: SeasonBatch = rs.plan_season(23, 400, 100, 0, null, null, 200, true)
	b_stride.run(true)
	rs.apply_batch(b_stride)
	var d_stride: Dictionary = b_stride.last_batch_diag()
	assert_eq(rs.last_stride_completed_diag(), d_stride, "last_stride_completed_diag records stride batch")
	assert_true(int(d_stride["fights_executed"]) > 0, "stride batch executed fights")

	# 2. Run & apply a synthetic mirror-only batch (season 402, empty panels & pairs, 2 mirrors)
	var b_mir := SeasonBatch.new(rs)
	b_mir.game_seed = 23
	b_mir.season = 402
	b_mir.budget = 0
	b_mir.panel_budget = 0
	var prof_a: FighterProfile = rs.ladder.rung_profile(1, 0)
	var prof_b: FighterProfile = rs.ladder.rung_profile(1, 2)
	b_mir.profiles["p_diag_0"] = prof_a
	b_mir.profiles["p_diag_0|m|it_1"] = prof_b
	b_mir.add_mirror("auc_1", "p_diag_0", "it_1", 0, 1001, false)
	b_mir.add_mirror("auc_1", "p_diag_0", "it_1", 1, 1002, true)
	b_mir.run(true)
	rs.apply_batch(b_mir)
	var d_mir: Dictionary = b_mir.last_batch_diag()

	# Mirror batch updates last_completed_batch_diag & last_mirror_completed_diag, NEVER clobbering stride telemetry!
	assert_eq(rs.last_completed_batch_diag(), d_mir, "last_completed_batch_diag tracks latest batch (mirror)")
	assert_eq(rs.last_mirror_completed_diag(), d_mir, "last_mirror_completed_diag records mirror batch")
	assert_eq(rs.last_stride_completed_diag(), d_stride, "last_stride_completed_diag NOT clobbered by mirror-only batch")

	var merged: Dictionary = rs.last_batch_diag()
	assert_eq(int(merged["completed_season"]), 402, "merged completed_season is mirror 402")
	assert_eq(int(merged["stride_completed_season"]), 400, "merged stride_completed_season stays 400")
	assert_eq(int(merged["stride_fights_executed"]), int(d_stride["fights_executed"]), "merged stride_fights_executed stays stride count")
	assert_eq(float(merged["stride_exec_ms"]), float(d_stride["exec_ms"]), "merged stride_exec_ms stays stride exec_ms")
	assert_true(merged.has("mirror_plan_ms"), "diag exposes mirror_plan_ms")
	assert_true(merged.has("eph_ms"), "diag exposes eph_ms")
	assert_true(merged.has("sig_ms"), "diag exposes sig_ms")


func test_ephemeral_fast_path_and_province_halls_stability_invalidate_precisely() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	rs.sheet_fn = builds.sheet_of

	# Two active sects with distinct HQ provinces so we can verify per-sect hall stability.
	db.put("regions", {"id": "reg_a", "name": "Reg A", "halls": {}})
	db.put("places", {"id": "hq_a", "region_id": "reg_a", "qi": {}})
	db.put("places", {"id": "hq_b", "region_id": "reg_a", "qi": {}})
	db.put("sects", {"id": "sect_a", "status": "active", "hq_place_id": "hq_a", "halls": {}})
	db.put("sects", {"id": "sect_b", "status": "active", "hq_place_id": "hq_b", "halls": {}})
	db.put(Provinces.TABLE, {
		"id": "prov_a", "region_id": "reg_a", "places": ["hq_a"], "kind": "settlement",
		"buildings": [
			{"kind": "alchemy_hall", "level": 1, "state": "active"},
			{"kind": "formation_hall", "level": 1, "state": "active"},
		],
	})
	db.put(Provinces.TABLE, {
		"id": "prov_b", "region_id": "reg_a", "places": ["hq_b"], "kind": "settlement",
		"buildings": [{"kind": "artifact_forge", "level": 1, "state": "active"}],
	})
	ProvinceBuildings.tally_halls(gd, db, false)
	var sect_a_rec: Dictionary = db.get_record("sects", "sect_a")
	var sect_b_rec: Dictionary = db.get_record("sects", "sect_b")
	assert_eq(int(sect_a_rec["halls"].get("alchemy_hall", 0)), 1, "sect_a alchemy_hall tallied")
	assert_eq(int(sect_a_rec["halls"].get("formation_hall", 0)), 1, "sect_a formation_hall tallied")
	assert_eq(int(sect_b_rec["halls"].get("artifact_forge", 0)), 1, "sect_b artifact_forge tallied")
	var halls_ref_b_before: Dictionary = sect_b_rec["halls"] as Dictionary

	var c_a := TestFixtures.character({"hoa": 65, "tho": 55}, 60, 2, 1)
	c_a.id = "p_eph_a"
	c_a.sect_id = "sect_a"
	c_a.formations = {"ho_son_tran": 1}
	var c_b := TestFixtures.character({"thuy": 65, "kim": 55}, 60, 2, 1)
	c_b.id = "p_eph_b"
	c_b.sect_id = "sect_b"
	var rec_a: Dictionary = c_a.to_dict()
	var rec_b: Dictionary = c_b.to_dict()
	db.put("people", rec_a)
	db.put("people", rec_b)

	# Initial compile populates cache and verifies zero-deep-copy compile view parity with Character.from_dict.
	var _b0: SeasonBatch = rs.plan_season(31, 400, 100, 0, null, null, 400, true)
	var d0: Dictionary = rs.last_batch_diag()
	assert_eq(int(d0["profiles_compiled"]), 2, "initial plan compiles both NPCs")
	var c_full := Character.from_dict(rec_a)
	var c_shal := RatingNatalPatch.shallow_character_for_compile(rec_a)
	var sh_full: StatSheet = builds.sheet_of(c_full)
	var sh_shal: StatSheet = builds.sheet_of(c_shal)
	var bf_full: Dictionary = FighterCompiler.character_build_file(c_full, gd, db, sh_full, [], {"for_ranking": true}, TestFixtures.tree())
	var bf_shal: Dictionary = FighterCompiler.character_build_file(c_shal, gd, db, sh_shal, [], {"for_ranking": true, "sheet_held_ready": true}, TestFixtures.tree())
	assert_eq(JSON.stringify(bf_shal, "", true), JSON.stringify(bf_full, "", true), "shallow compile view produces bit-exact build_file")

	# Read-only mirror helpers return valid cached entry & native handles when available.
	var peek_a: Dictionary = rs.peek_compiled_for_mirror("p_eph_a")
	assert_false(peek_a.is_empty(), "peek_compiled_for_mirror returns cached entry for valid NPC")
	assert_true(peek_a.get("profile", null) != null and peek_a.get("build", null) is Dictionary, "peek includes profile and build")
	if FightBackend.is_native_available():
		var nh: Dictionary = rs.plan_native_handles()
		assert_true(nh.has("core") and nh.has("nk") and nh.has("nlib"), "plan_native_handles returns native handles")

	# Non-combat alchemy_hall upgrade stays a warm cache hit for both members.
	var prov_a: Dictionary = db.get_record(Provinces.TABLE, "prov_a")
	prov_a["buildings"][0]["level"] = 2
	ProvinceBuildings.on_province_buildings_changed(gd, db, prov_a, true)
	ProvinceBuildings.tally_halls(gd, db, true)
	assert_eq(int(sect_a_rec["halls"].get("alchemy_hall", 0)), 2, "sect_a alchemy_hall upgraded to level 2")
	assert_false(rs.peek_compiled_for_mirror("p_eph_a").is_empty(), "non-combat alchemy_hall keeps p_eph_a cache valid")
	var _b_alch: SeasonBatch = rs.plan_season(31, 400, 100, 0, null, null, 400, true)
	var d_alch: Dictionary = rs.last_batch_diag()
	assert_eq(int(d_alch["profiles_compiled"]), 0, "alchemy_hall upgrade triggers 0 recompiles")
	assert_eq(int(d_alch["profiles_cache_hit"]), 2, "both NPCs stay warm cache hits after alchemy_hall upgrade")

	# Upgrading combat hall (formation_hall, which affects p_eph_a's active formations) preserves sect_b's
	# exact halls dict identity and triggers recompile ONLY for sect_a's member!
	prov_a["buildings"][1]["level"] = 2
	ProvinceBuildings.on_province_buildings_changed(gd, db, prov_a, true)
	ProvinceBuildings.tally_halls(gd, db, true)
	assert_eq(int(sect_a_rec["halls"].get("formation_hall", 0)), 2, "sect_a formation_hall upgraded to level 2")
	assert_true(is_same(sect_b_rec["halls"], halls_ref_b_before), "unchanged sect_b preserves exact halls dict instance")
	assert_true(rs.peek_compiled_for_mirror("p_eph_a").is_empty(), "peek invalidates when sect_a combat hall changed")
	assert_false(rs.peek_compiled_for_mirror("p_eph_b").is_empty(), "peek stays valid for unchanged sect_b member")
	var _b1: SeasonBatch = rs.plan_season(31, 400, 100, 0, null, null, 400, true)
	var d1: Dictionary = rs.last_batch_diag()
	assert_eq(int(d1["profiles_compiled"]), 1, "combat hall change recompiles ONLY affected sect_a member")
	assert_eq(int(d1["profiles_cache_hit"]), 1, "unaffected sect_b member hits compile cache")

	# Changing interaction_buffs on p_eph_a invalidates ONLY p_eph_a.
	rec_a["interaction_buffs"] = [{"source": "test", "stat": "attack_pct", "value": 8.0, "expires_season": 410}]
	db.put("people", rec_a)
	var _b2: SeasonBatch = rs.plan_season(31, 400, 100, 0, null, null, 400, true)
	var d2: Dictionary = rs.last_batch_diag()
	assert_eq(int(d2["profiles_compiled"]), 1, "interaction_buffs change recompiles ONLY p_eph_a")
	assert_eq(int(d2["profiles_cache_hit"]), 1, "p_eph_b hits compile cache")

	# Changing tie_rows on p_eph_b invalidates ONLY p_eph_b.
	rec_b["tie_rows"] = [{"source": "tie:test", "stat": "defense_pct", "value": 5.0}]
	db.put("people", rec_b)
	var _b3: SeasonBatch = rs.plan_season(31, 400, 100, 0, null, null, 400, true)
	var d3: Dictionary = rs.last_batch_diag()
	assert_eq(int(d3["profiles_compiled"]), 1, "tie_rows change recompiles ONLY p_eph_b")
	assert_eq(int(d3["profiles_cache_hit"]), 1, "p_eph_a hits compile cache")

	# Unchanged repeat plan hits cache for both with 0 recompiles.
	var _b4: SeasonBatch = rs.plan_season(31, 400, 100, 0, null, null, 400, true)
	var d4: Dictionary = rs.last_batch_diag()
	assert_eq(int(d4["profiles_compiled"]), 0, "steady plan has 0 recompiles")
	assert_eq(int(d4["profiles_cache_hit"]), 2, "steady plan hits cache for both NPCs")
