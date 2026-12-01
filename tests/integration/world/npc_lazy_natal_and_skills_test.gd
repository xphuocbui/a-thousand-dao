extends DaoTestSuite
## Integration tests for Story m2-nb-003 (AC-1 / AC-NB-15, AC-2 / AC-NB-16, AC-4 / AC-NB-18):
## - AC-1: Zero-write two-field lazy Natal attunement, sync_natal_pause (S8/S8b/S9), Cap #3 non-retroactive
##         mid-life banking, GameSession.succeed_heir() materialization, FighterCompiler main-thread pre-bake
##         for RatingWorker (empty WorldDB), RatingService build_sig bucket quantization, SAVE_VERSION=3 round-trip.
## - AC-2: All 6 craft skills in _train_skills() (synergy + distinct), full-continent cast craft calling backfill,
##         and 16/16 authored living beast owners ngu_thu backfill + post-beast refresh_power().
## - AC-4: Qi Refining (r = 0) 2-piece set 1-worn / 2nd-held enforcement (via gear length 2 and explicit held_gear)
##         vs Foundation Establishment (r = 1) equipping both.


func _cloned_gd(patch_fn: Callable = Callable()) -> GameData:
	var base := game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	if patch_fn.is_valid():
		patch_fn.call(files)
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	gd.freeze()
	return gd


func _make_cf_npc(db: WorldDB, gd: GameData, pid_hint: String, age: float, with_cap3: bool = false) -> Character:
	var c := TestFixtures.character({"kim": 75.0}, 60, 2, 0)
	c.is_player = false
	c.is_beast = false
	c.alive = true
	c.name = "Thử Kết Đan %s" % pid_hint
	c.age = age
	c.linh_thach = 123.75
	if with_cap3:
		c.capabilities = [3]
	var stub := {"id": "", "alive": true, "is_beast": false, "is_player": false}
	c.id = db.add("people", stub)
	# Give a valid main technique so FighterCompiler compiles cleanly
	var items := ItemFactory.new(gd)
	var tpl: Dictionary = {}
	for t in gd.cong_phap_file().get("templates", []):
		if str(t.get("id", "")) == "dia_kim":
			tpl = t
			break
	if not tpl.is_empty():
		var cp: Dictionary = items.manual_from_template(tpl)
		cp["owner_id"] = c.id
		db.add("items", cp)
		CongPhap.learn(c, cp)
		c.main_tech = str(cp.tech_id)
		c.techniques[c.main_tech]["layer"] = 9
	return c


func _add_artifact(db: WorldDB, gd: GameData, owner_id: String, base_id: String, grade: int, tier: int, is_unique: bool = false, named_id: String = "") -> String:
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("natal_art:%s:%s:%d:%d:%s" % [owner_id, base_id, grade, tier, named_id])
	var art: Dictionary = items.artifact(rng, tier, grade, "kim", base_id)
	art["owner_id"] = owner_id
	if is_unique:
		art["unique"] = true
	if named_id != "":
		art["named"] = named_id
	return db.add("items", art)


# ================================================================================================
# AC-1: Zero-Write Lazy Natal Attunement, sync_natal_pause, Cap #3 Banking, Worker Pre-Bake, RatingSig
# ================================================================================================

func test_ac1_lazy_natal_attunement_zero_writes_pause_resume_cap3_and_worker_parity() -> void:
	# Isolate artifact slots so we can deterministically control extra_limit == 0 for pause/resume.
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["people"]["world_cultivators"] = 0
		wg["people"]["world_cultivators_min"] = 0
		wg["tick"]["event_chance_per_season"] = 0.0
		wg["tick"]["npc_cultivation_seasons_per_stage"] = 1000000
		files["world_generation"] = wg
		var rk: Dictionary = (files["combat_rankings"] as Dictionary).duplicate(true)
		rk["enabled"] = false
		files["combat_rankings"] = rk
	)
	var db := WorldDB.new()
	var rid: String = db.add("regions", {"name": "Thử Vực", "places": []})
	var pl_id: String = db.add("places", {
		"name": "Thử Thành", "type": "thanh", "kind": "thanh", "region_id": rid,
		"density": 1.0, "danger": 1, "market": true, "bounties": false, "links": [], "sect_id": "",
	})
	db.get_record("regions", rid).places.append(pl_id)
	Ties.set_now(db, 4800)

	# Mini tree with Cap #3 on node 2 so on_stage_up can unlock Cap #3 mid-life cleanly.
	var mini_tree := DaoDoTree.new()
	mini_tree._read({
		"baseline": "v5",
		"starts": {"kim": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Kim Start", "area": "exact"},
			{"id": 2, "x": 1.0, "y": 0.0, "kind": "notable", "name": "Natal Cap 3", "area": "el:kim", "cap": 3},
		],
		"edges": [[1, 2]],
	})
	var builds := BuildGenerator.new(gd, mini_tree, db)

	# Verify externalized config knobs in world_generation.json:npc_builds
	var nb_cfg: Dictionary = gd.world_gen().npc_builds
	assert_near(float(nb_cfg.get("natal_tenure_frac", -1.0)), 0.50, 1e-6, "natal_tenure_frac externalized to 0.50")
	assert_near(float(nb_cfg.get("natal_sig_step", -1.0)), 0.50, 1e-6, "natal_sig_step externalized to 0.50")

	# 280yo CF NPC at now_season = 4800 wearing: 0/0 ring, rolled phi_kiem (weapon base), unique sword (extra slot)
	var c := _make_cf_npc(db, gd, "main", 280.0, false)
	c.location_id = pl_id
	c.tree_nodes = [1]
	c.tree_points = 0
	var ring_id: String = _add_artifact(db, gd, c.id, "nhan", 2, 2, false)
	var rolled_id: String = _add_artifact(db, gd, c.id, "phi_kiem", 2, 2, false)
	var unique_id: String = _add_artifact(db, gd, c.id, "phi_kiem", 2, 2, true, "test-unique-sword")
	c.equipped = [ring_id, rolled_id, unique_id]
	c.equip_slots = {ring_id: "ring", rolled_id: "weapon", unique_id: EquipSlots.EXTRA}
	db.put("people", c.to_dict())

	# Attune at now_season = 4800 (worldgen age_min_by_realm[2] == 80 -> (280 - 80) * 0.50 * 4 = 400 seasons)
	BuildGenerator.attune_npc_natal(c, gd, db, mini_tree, 4800, false)
	assert_eq(c.natal_item_id, unique_id, "unique sword prioritized over rolled phi_kiem and 0/0 ring")
	assert_eq(c.natal_base_seasons, 400, "natal_base_seasons == floor(0.50 * (280 - 80) * 4) == 400")
	assert_eq(c.natal_anchor_season, 4800, "natal_anchor_season == 4800")
	assert_false(c.natal_paused, "natal_paused == false")
	assert_near(BuildGenerator.natal_mult(gd, c, 4800), 1.500, 1e-4, "natal_mult == 1.500 at 400 seasons")
	assert_eq(BuildGenerator.natal_sig_bucket(gd, c, 4800), 20, "natal_sig_bucket == floor(sqrt(400/4)/0.5) == 20")

	# Persist to DB
	var rec: Dictionary = c.to_dict()
	rec["power"] = builds.power_of(c)
	db.put("people", rec)

	# Worldgen-Cap-#3 peer at age 280 starts at 800 seasons (natal_mult == 1.7071 +/- 1e-4)
	var peer := _make_cf_npc(db, gd, "cap3_peer", 280.0, true)
	peer.location_id = pl_id
	var peer_sword: String = _add_artifact(db, gd, peer.id, "phi_kiem", 2, 2, false)
	peer.equipped = [peer_sword]
	peer.equip_slots = {peer_sword: "weapon"}
	BuildGenerator.attune_npc_natal(peer, gd, db, mini_tree, 4800, false)
	db.put("people", peer.to_dict())
	assert_eq(peer.natal_base_seasons, 800, "worldgen Cap #3 peer starts at 2x tenure == 800 seasons")
	assert_near(BuildGenerator.natal_mult(gd, peer, 4800), 1.7071, 1e-4, "worldgen Cap #3 peer natal_mult == 1.7071")

	# Advance 40 seasons to 4840 via WorldTicker.tick() -> 0 writes to Natal fields!
	var ticker := WorldTicker.new(gd, db, builds)
	var tick_rng := RandomNumberGenerator.new()
	tick_rng.seed = 7777
	for step in range(1, 41):
		var abs_s: int = 4800 + step
		ticker.tick(tick_rng, abs_s / 4, abs_s % 4)
	Ties.set_now(db, 4840)
	var rec_4840: Dictionary = db.get_record("people", c.id)
	assert_eq(int(rec_4840.get("natal_base_seasons", -1)), 400, "0 per-season writes: natal_base_seasons stays 400")
	assert_eq(int(rec_4840.get("natal_anchor_season", -1)), 4800, "0 per-season writes: natal_anchor_season stays 4800")
	assert_eq(int(rec_4840.get("natal_seasons", -1)), 0, "0 per-season writes: ticked natal_seasons stays 0")
	assert_false(bool(rec_4840.get("natal_paused", true)), "natal_paused remains false")
	assert_eq(BuildGenerator.natal_seasons_eff(rec_4840, 4840), 440, "natal_seasons_eff == 440 at 4840")
	assert_eq(BuildGenerator.natal_sig_bucket(gd, rec_4840, 4840), 20, "natal_sig_bucket remains 20 at 440 seasons (floor(sqrt(110)/0.5)==20)")

	# Pause via sync_natal_pause(db, gd, mini_tree, pid, 4840) when extra_limit == 0 and Natal is in extra slot.
	# Create a modified gd where extra_slots_by_realm[2] == 0 and sense_step == 999 so extra_limit == 0.
	var gd_no_extra := _cloned_gd(func(files: Dictionary) -> void:
		var art_f: Dictionary = (files["items_artifacts"] as Dictionary).duplicate(true)
		art_f["equip"]["extra_slots_by_realm"] = [0, 0, 0, 0, 0]
		art_f["equip"]["artifact_slot_sense_step"] = 999.0
		files["items_artifacts"] = art_f
	)
	rec_4840["linh_thach"] = 123.75
	db.put("people", rec_4840)
	var paused_changed: bool = BuildGenerator.sync_natal_pause(db, gd_no_extra, mini_tree, c.id, 4840)
	assert_true(paused_changed, "sync_natal_pause flips active -> paused when Natal becomes unslotted")
	var rec_paused: Dictionary = db.get_record("people", c.id)
	assert_true(bool(rec_paused.get("natal_paused", false)), "natal_paused == true after overflow")
	assert_eq(int(rec_paused.get("natal_base_seasons", -1)), 440, "banked natal_base_seasons == 440 on pause")
	assert_eq(int(rec_paused.get("natal_anchor_season", 0)), -1, "natal_anchor_season == -1 while paused")
	assert_near(float(rec_paused.get("linh_thach", 0.0)), 123.75, 1e-6, "sync_natal_pause preserves float linh_thach via sync_purse")
	assert_eq(BuildGenerator.natal_seasons_eff(rec_paused, 4850), 0, "paused Natal evaluates to 0 effective seasons")
	assert_near(BuildGenerator.natal_mult(gd, Character.from_dict(rec_paused), 4850), 1.0, 1e-6, "paused Natal mult == 1.0")
	# Idempotent no-write check
	assert_false(BuildGenerator.sync_natal_pause(db, gd_no_extra, mini_tree, c.id, 4850), "unchanged paused state returns false (0 writes)")

	# Resume at 4860 (normal extra slots restored) -> 0 paused seasons credited!
	Ties.set_now(db, 4860)
	var resumed_changed: bool = BuildGenerator.sync_natal_pause(db, gd, mini_tree, c.id, 4860)
	assert_true(resumed_changed, "sync_natal_pause resumes paused -> active when slot restored")
	var rec_resumed: Dictionary = db.get_record("people", c.id)
	assert_false(bool(rec_resumed.get("natal_paused", true)), "natal_paused == false on resume")
	assert_eq(int(rec_resumed.get("natal_base_seasons", -1)), 440, "natal_base_seasons stays 440 (0 paused seasons credited)")
	assert_eq(int(rec_resumed.get("natal_anchor_season", -1)), 4860, "natal_anchor_season reset to 4860")
	assert_eq(BuildGenerator.natal_seasons_eff(rec_resumed, 4860), 440, "natal_seasons_eff == 440 at 4860")

	# Mid-life Cap #3 unlock at 4860 via builds.on_stage_up() -> non-retroactive banking!
	rec_resumed["stage"] = 1
	rec_resumed["level"] = Ladder.stage_first_level(gd, 2, 1)
	db.put("people", rec_resumed)
	builds.on_stage_up(c.id, "4242", 4860)
	var rec_cap3: Dictionary = db.get_record("people", c.id)
	assert_true(Array(rec_cap3.get("capabilities", [])).has(3), "on_stage_up opened Cap #3 on mini_tree")
	assert_eq(int(rec_cap3.get("natal_base_seasons", -1)), 440, "mid-life Cap #3 banks 440 (NOT 880!)")
	assert_eq(int(rec_cap3.get("natal_anchor_season", -1)), 4860, "mid-life Cap #3 resets anchor to 4860")
	# At 4880 (20 seasons later at 2x speed) -> 440 + 20 * 2 = 480 seasons, natal_mult == 1.5477 +/- 1e-4
	Ties.set_now(db, 4880)
	assert_eq(BuildGenerator.natal_seasons_eff(rec_cap3, 4880), 480, "at 4880 with Cap #3: 440 + 20*2 == 480")
	var c_4880 := Character.from_dict(rec_cap3)
	assert_near(BuildGenerator.natal_mult(gd, c_4880, 4880), 1.5477, 1e-4, "natal_mult == 1.5477 at 480 seasons")

	# FighterCompiler main-thread pre-bake parity vs empty WorldDB.new() worker (ADR-0003)
	var sheet_4880 := StatSheet.build(c_4880, gd, db, mini_tree)
	var bf: Dictionary = FighterCompiler.character_build_file(c_4880, gd, db, sheet_4880)
	var fp_main: FighterProfile = FighterCompiler.compile(c_4880, gd, db, sheet_4880)
	var fp_worker: FighterProfile = FighterCompiler.from_build_file(bf, gd)
	assert_true(fp_main != null, "main-thread FighterProfile compiled")
	assert_true(fp_worker != null, "worker-style from_build_file compiled without WorldDB")
	assert_near(float(bf.layers[2]), float(FighterCompiler.gear_layer(c_4880, gd, db, sheet_4880)), 1e-6, "build_file layers[2] pre-bakes natal_mult")
	assert_near(fp_worker.layers[2], fp_main.layers[2], 1e-6, "worker compiled gear layer matches main thread identically")
	assert_near(fp_worker.n_body, fp_main.n_body, 1e-6, "worker compiled body matches main thread identically")
	assert_near(fp_worker.n_qi, fp_main.n_qi, 1e-6, "worker compiled qi matches main thread identically")
	# Compare against non-Natal clone to prove Natal actually lifted compiled gear layer
	var c_plain := Character.from_dict(rec_cap3.duplicate(true))
	c_plain.natal_item_id = ""
	var bf_plain: Dictionary = FighterCompiler.character_build_file(c_plain, gd, db, StatSheet.build(c_plain, gd, db, mini_tree))
	assert_true(float(bf.layers[2]) > float(bf_plain.layers[2]) + 1e-3, "Natal mult strictly increases pre-baked combat gear layer")

	# RatingService.build_sig hashes natal_item_id, natal_paused, natal_sig_bucket (and ignores legacy nurtured_id)
	var rs := RatingService.new(gd, db)
	var sig_4880: String = rs.build_sig(rec_cap3)
	# Bucket at 480 seasons: floor(sqrt(120) / 0.5) = 21 != 20 at 440 seasons
	assert_eq(BuildGenerator.natal_sig_bucket(gd, rec_cap3, 4880), 21, "bucket transitions 20 -> 21 at 480 seasons")
	Ties.set_now(db, 4860)
	var sig_4860: String = rs.build_sig(rec_cap3)
	assert_true(sig_4880 != sig_4860, "build_sig changes when natal_sig_bucket crosses 20 -> 21")
	Ties.set_now(db, 4880)
	var rec_pause_copy: Dictionary = rec_cap3.duplicate(true)
	rec_pause_copy["natal_paused"] = true
	assert_true(sig_4880 != rs.build_sig(rec_pause_copy), "build_sig changes when natal_paused flips")
	var rec_legacy_only: Dictionary = rec_cap3.duplicate(true)
	rec_legacy_only["natal_item_id"] = ""
	var sig_unbound: String = rs.build_sig(rec_legacy_only)
	rec_legacy_only["nurtured_id"] = unique_id
	assert_eq(rs.build_sig(rec_legacy_only), sig_unbound, "build_sig uses natal_item_id (replaces legacy nurtured_id)")


func test_ac1_lazy_natal_edge_cases_prodigy_breakthrough_zero_jewellery_clamp_bond_break_and_hooks() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var tree := TestFixtures.tree()
	var builds := BuildGenerator.new(gd, tree, db)
	Ties.set_now(db, 5000)

	# 1. CF prodigy age = 75 < age_min_by_realm[2] (80) -> starts at 0 seasons, natal_mult == 1.000
	var prodigy := _make_cf_npc(db, gd, "prodigy", 75.0, false)
	var sw_p: String = _add_artifact(db, gd, prodigy.id, "phi_kiem", 2, 2, false)
	prodigy.equipped = [sw_p]
	prodigy.equip_slots = {sw_p: "weapon"}
	BuildGenerator.attune_npc_natal(prodigy, gd, db, tree, 5000, false)
	assert_eq(prodigy.natal_item_id, sw_p, "CF prodigy still attunes weapon")
	assert_eq(prodigy.natal_base_seasons, 0, "CF prodigy age 75 < 80 starts at 0 base seasons")
	assert_eq(prodigy.natal_anchor_season, 5000, "CF prodigy anchor == 5000")
	assert_near(BuildGenerator.natal_mult(gd, prodigy, 5000), 1.000, 1e-6, "CF prodigy natal_mult == 1.000")

	# 2. 0/0-only CF NPC (ring only) -> natal_item_id == ""
	var ring_only := _make_cf_npc(db, gd, "ring_only", 250.0, false)
	var r_id: String = _add_artifact(db, gd, ring_only.id, "nhan", 2, 2, false)
	ring_only.equipped = [r_id]
	ring_only.equip_slots = {r_id: "ring"}
	BuildGenerator.attune_npc_natal(ring_only, gd, db, tree, 5000, false)
	assert_eq(ring_only.natal_item_id, "", "0/0-only CF NPC does not attune jewellery")

	# 3. FE (r = 1) NPC -> natal_item_id == "", then live 1 -> 2 breakthrough starts at 0 seasons
	var fe_rng := RandomNumberGenerator.new()
	fe_rng.seed = 9001
	var fe_id: String = builds.create_person(fe_rng, {"realm_index": 1, "stage": 3, "age": 120.0, "archetype": "kiem_tu"})
	var fe_rec: Dictionary = db.get_record("people", fe_id)
	assert_eq(str(fe_rec.get("natal_item_id", "")), "", "FE (r = 1) NPC has no Natal item")
	fe_rec["realm_index"] = 2
	fe_rec["stage"] = 0
	fe_rec["level"] = Ladder.stage_first_level(gd, 2, 0)
	db.put("people", fe_rec)
	builds.on_breakthrough(fe_id, "9001", 5000)
	var fe_after: Dictionary = db.get_record("people", fe_id)
	assert_true(str(fe_after.get("natal_item_id", "")) != "", "live 1 -> 2 breakthrough attunes CF Natal weapon")
	assert_eq(int(fe_after.get("natal_base_seasons", -1)), 0, "live 1 -> 2 breakthrough starts at natal_base_seasons == 0")
	assert_eq(int(fe_after.get("natal_anchor_season", -1)), 5000, "live 1 -> 2 breakthrough sets natal_anchor_season == now_season")
	assert_near(BuildGenerator.natal_mult(gd, Character.from_dict(fe_after), 5000), 1.000, 1e-6, "live 1 -> 2 breakthrough natal_mult == 1.000")

	# 4. Corrupted now_season < natal_anchor_season clamps delta safely to 0
	var rec_clamp := {"is_player": false, "natal_item_id": sw_p, "natal_paused": false, "natal_base_seasons": 120, "natal_anchor_season": 5000, "capabilities": []}
	assert_eq(BuildGenerator.natal_seasons_eff(rec_clamp, 4900), 120, "now_season < natal_anchor_season clamps delta to 0")

	# 5. Bond break resets all four fields cleanly (and npc_death calls clear_natal_bond)
	BuildGenerator.clear_natal_bond(fe_after)
	assert_eq(str(fe_after.get("natal_item_id", "")), "", "bond break clears natal_item_id")
	assert_eq(int(fe_after.get("natal_seasons", -1)), 0, "bond break clears natal_seasons")
	assert_eq(int(fe_after.get("natal_base_seasons", -1)), 0, "bond break clears natal_base_seasons")
	assert_eq(int(fe_after.get("natal_anchor_season", 0)), -1, "bond break resets natal_anchor_season to -1")
	assert_false(bool(fe_after.get("natal_paused", true)), "bond break clears natal_paused")

	# 6. S9 NpcTraits hook triggers targeted sync_natal_pause when a trait touching artifact_slots changes
	var gd_trait_slot := _cloned_gd(func(files: Dictionary) -> void:
		var art_f: Dictionary = (files["items_artifacts"] as Dictionary).duplicate(true)
		art_f["equip"]["extra_slots_by_realm"] = [0, 0, 1, 1, 1]
		art_f["equip"]["artifact_slot_sense_step"] = 999.0
		files["items_artifacts"] = art_f
		var tf: Dictionary = (files["traits"] as Dictionary).duplicate(true)
		var health_arr: Array = Array(tf.get("health", [])).duplicate(true)
		health_arr.append({"id": "test_slot_curse", "name": "Test Slot Curse", "rows": [{"stat": "artifact_slots", "value": -1}]})
		tf["health"] = health_arr
		files["traits"] = tf
	)
	assert_true(NpcTraits.trait_touches_artifact_slots(gd_trait_slot, "test_slot_curse"), "trait_touches_artifact_slots detects artifact_slots")
	var hook_c := _make_cf_npc(db, gd_trait_slot, "hook_npc", 200.0, false)
	var w1: String = _add_artifact(db, gd_trait_slot, hook_c.id, "phi_kiem", 2, 2, false)
	var w2: String = _add_artifact(db, gd_trait_slot, hook_c.id, "phi_kiem", 2, 2, true, "hook-unique-blade")
	hook_c.equipped = [w1, w2]
	hook_c.equip_slots = {w1: "weapon", w2: EquipSlots.EXTRA}
	BuildGenerator.attune_npc_natal(hook_c, gd_trait_slot, db, null, 5000, false)
	var hrec: Dictionary = hook_c.to_dict()
	db.put("people", hrec)
	assert_false(bool(db.get_record("people", hook_c.id).get("natal_paused", true)), "initially unpaused before S9 trait")
	NpcTraits.grant_v2(gd_trait_slot, db.get_record("people", hook_c.id), "test_slot_curse", 5020, db)
	var hrec_paused: Dictionary = db.get_record("people", hook_c.id)
	assert_true(bool(hrec_paused.get("natal_paused", false)), "S9 grant_v2 touching artifact_slots pauses Natal")
	assert_eq(int(hrec_paused.get("natal_base_seasons", -1)), hook_c.natal_base_seasons + 20, "S9 pause banks +20 elapsed seasons")
	NpcTraits.remove_v2(gd_trait_slot, hrec_paused, "test_slot_curse", 5040, db)
	var hrec_resumed: Dictionary = db.get_record("people", hook_c.id)
	assert_false(bool(hrec_resumed.get("natal_paused", true)), "S9 remove_v2 resumes Natal")
	assert_eq(int(hrec_resumed.get("natal_anchor_season", -1)), 5040, "S9 resume resets anchor to 5040")


func test_ac1_succeed_heir_materialization_and_save_v3_roundtrip() -> void:
	# Active heir at season 4880 (base=440, anchor=4860, Cap #3 -> 480) + Paused heir at season 4850 (base=440)
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var rk: Dictionary = (files["combat_rankings"] as Dictionary).duplicate(true)
		rk["enabled"] = false
		files["combat_rankings"] = rk
	)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(101, {"mode": "roll", "name": "Tiên Tổ", "gender": "male", "origin": "tan_tu"})
	# Set session clock to season_index == 4880 (year 1220, season 0)
	s.year = 1220
	s.season = 0
	Ties.set_now(s.db, 4880)

	# 1. Create active Cap-#3 CF heir NPC
	var active_heir := _make_cf_npc(s.db, gd, "active_heir", 280.0, true)
	active_heir.parent_id = s.player.id
	active_heir.location_id = s.player.location_id
	var sw_a: String = _add_artifact(s.db, gd, active_heir.id, "phi_kiem", 2, 2, true, "heir-active-sword")
	active_heir.equipped = [sw_a]
	active_heir.equip_slots = {sw_a: "weapon"}
	active_heir.natal_item_id = sw_a
	active_heir.natal_seasons = 0
	active_heir.natal_base_seasons = 440
	active_heir.natal_anchor_season = 4860
	active_heir.natal_paused = false
	var arec: Dictionary = active_heir.to_dict()
	arec["power"] = s.builds.power_of(active_heir)
	s.db.put("people", arec)

	# Also create a second CF NPC to test SAVE_VERSION = 3 JSON save/load round-trip verbatim
	var npc_save := _make_cf_npc(s.db, gd, "save_npc", 280.0, false)
	npc_save.location_id = s.player.location_id
	var sw_s: String = _add_artifact(s.db, gd, npc_save.id, "phi_kiem", 2, 2, false)
	npc_save.equipped = [sw_s]
	npc_save.equip_slots = {sw_s: "weapon"}
	npc_save.natal_item_id = sw_s
	npc_save.natal_base_seasons = 400
	npc_save.natal_anchor_season = 4800
	npc_save.natal_paused = false
	var srec: Dictionary = npc_save.to_dict()
	srec["power"] = s.builds.power_of(npc_save)
	s.db.put("people", srec)

	# Verify SAVE_VERSION = 3 round-trip through JSON serialization
	var saved: Dictionary = s.to_dict()
	assert_eq(int(saved.get("version", -1)), GameSession.SAVE_VERSION, "SAVE_VERSION remains 3 (additive fields only)")
	var json_round: Dictionary = JSON.parse_string(JSON.stringify(saved))
	var llm_l := LlmService.new(gd)
	llm_l.enabled = false
	var s_loaded := GameSession.new(gd, llm_l, TestFixtures.tree())
	s_loaded.ratings_background = false
	var lres: Dictionary = s_loaded.load_dict(json_round)
	assert_true(bool(lres.get("ok", false)), "SAVE_VERSION=3 load_dict succeeds")
	var reloaded_npc: Dictionary = s_loaded.db.get_record("people", npc_save.id)
	assert_eq(str(reloaded_npc.get("natal_item_id", "")), sw_s, "save/load preserves natal_item_id")
	assert_eq(int(reloaded_npc.get("natal_base_seasons", -1)), 400, "save/load preserves natal_base_seasons")
	assert_eq(int(reloaded_npc.get("natal_anchor_season", -1)), 4800, "save/load preserves natal_anchor_season")
	assert_false(bool(reloaded_npc.get("natal_paused", true)), "save/load preserves natal_paused")
	s_loaded.shutdown()

	# Transition to Continue-mode succession and succeed active heir at 4880 -> materializes 480 and clears base=0, anchor=-1
	s.playthrough_mode = KarmicRules.MODE_CONTINUE
	s.karma = 10000
	s.player.alive = false
	s.life_over = true
	s.playthrough_status = KarmicRules.STATUS_SUCCESSION
	s._last_death_player_id = s.player.id
	s.sync_player()
	var suc_a: Dictionary = s.succeed_heir(active_heir.id, {"defer_perk_pick": true})
	assert_true(bool(suc_a.get("ok", false)), "succeed_heir succeeds for active heir: %s" % str(suc_a))
	assert_eq(s.player.natal_item_id, sw_a, "heir retains natal_item_id")
	assert_eq(s.player.natal_seasons, 480, "active Cap #3 heir materializes natal_seasons == 480 at 4880")
	assert_eq(s.player.natal_base_seasons, 0, "succeed_heir clears player.natal_base_seasons == 0")
	assert_eq(s.player.natal_anchor_season, -1, "succeed_heir clears player.natal_anchor_season == -1")
	var db_a: Dictionary = s.db.get_record("people", active_heir.id)
	assert_eq(int(db_a.get("natal_base_seasons", -1)), 0, "DB record natal_base_seasons cleared to 0")
	assert_eq(int(db_a.get("natal_anchor_season", 0)), -1, "DB record natal_anchor_season cleared to -1")
	s.shutdown()

	# 2. Paused heir at season 4850 (base=440, paused=true, anchor=-1) -> materializes 440
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	s2.load_dict(json_round)
	s2.year = 1212
	s2.season = 2   # 1212 * 4 + 2 == 4850
	Ties.set_now(s2.db, 4850)
	var paused_heir := _make_cf_npc(s2.db, gd, "paused_heir", 280.0, false)
	paused_heir.parent_id = s2.player.id
	paused_heir.location_id = s2.player.location_id
	var sw_b: String = _add_artifact(s2.db, gd, paused_heir.id, "phi_kiem", 2, 2, false)
	paused_heir.equipped = [sw_b]
	paused_heir.equip_slots = {sw_b: "weapon"}
	paused_heir.natal_item_id = sw_b
	paused_heir.natal_seasons = 0
	paused_heir.natal_base_seasons = 440
	paused_heir.natal_anchor_season = -1
	paused_heir.natal_paused = true
	var brec: Dictionary = paused_heir.to_dict()
	brec["power"] = s2.builds.power_of(paused_heir)
	s2.db.put("people", brec)
	s2.playthrough_mode = KarmicRules.MODE_CONTINUE
	s2.karma = 10000
	s2.player.alive = false
	s2.life_over = true
	s2.playthrough_status = KarmicRules.STATUS_SUCCESSION
	s2._last_death_player_id = s2.player.id
	s2.sync_player()
	var suc_b: Dictionary = s2.succeed_heir(paused_heir.id, {"defer_perk_pick": true})
	assert_true(bool(suc_b.get("ok", false)), "succeed_heir succeeds for paused heir: %s" % str(suc_b))
	assert_eq(s2.player.natal_seasons, 440, "paused heir materializes natal_seasons == 440")
	assert_true(s2.player.natal_paused, "paused heir preserves natal_paused == true")
	assert_eq(s2.player.natal_base_seasons, 0, "paused heir clears natal_base_seasons == 0")
	assert_eq(s2.player.natal_anchor_season, -1, "paused heir clears natal_anchor_season == -1")
	s2.shutdown()


# ================================================================================================
# AC-2: All 6 Craft Skills in _train_skills(), Cast Calling Backfill & 16/16 Beast Owners ngu_thu
# ================================================================================================

func test_ac2_all_six_craft_skills_procedural_synergy_and_distinct_training() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var tree := TestFixtures.tree()
	var builds := BuildGenerator.new(gd, tree, db)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261201

	# Verify calling_skills mapping exists in world_generation.json:npc_builds
	var cs_cfg: Dictionary = gd.world_gen().npc_builds.get("calling_skills", {})
	var expected_map := {
		"alchemist": "dan_dao",
		"herbalist": "linh_thuc",
		"formation_master": "tran_phap",
		"refiner": "luyen_khi",
		"talisman_maker": "phu_luc",
		"beast_tamer": "ngu_thu",
	}
	for k in expected_map:
		assert_eq(str(cs_cfg.get(k, "")), str(expected_map[k]), "calling_skills maps %s -> %s" % [k, expected_map[k]])

	# Generate 280 procedural NPCs spanning all 7 archetypes & rolled traits -> verify all 6 craft skills appear in [1, 9]
	var archetypes: Array = []
	for a in gd.world_gen().archetypes:
		archetypes.append(str(a.id))
	var seen_skills := {}
	for i in 280:
		var arch: String = str(archetypes[i % archetypes.size()])
		var r: int = i % 5
		var pid: String = builds.create_person(rng, {"realm_index": r, "stage": 0, "archetype": arch})
		var rec: Dictionary = db.get_record("people", pid)
		var sks: Dictionary = rec.get("skills", {})
		for sk in sks:
			var lv: int = int((sks[sk] as Dictionary).get("level", 0))
			assert_true(lv >= 1 and lv <= 9, "skill %s level %d in [1, 9]" % [sk, lv])
			seen_skills[str(sk)] = true
		var calling_id: String = str(rec.get("npc_traits", {}).get("calling", ""))
		if expected_map.has(calling_id):
			var req_sk: String = str(expected_map[calling_id])
			assert_true(sks.has(req_sk), "procedural NPC with calling %s trained %s" % [calling_id, req_sk])
	for sk in ["dan_dao", "linh_thuc", "tran_phap", "luyen_khi", "phu_luc", "ngu_thu"]:
		assert_true(seen_skills.has(sk), "all 6 craft skills appear across procedural cohort (missing %s)" % sk)

	# Direct deterministic test of +1 synergy (matching) and dual-skill training (distinct)
	var gd_zero_jitter := _cloned_gd(func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["npc_builds"]["skill_level_jitter_max"] = 0
		files["world_generation"] = wg
	)
	var builds_zj := BuildGenerator.new(gd_zero_jitter, tree, db)
	var nb_zj: Dictionary = gd_zero_jitter.world_gen().npc_builds
	var exp_base: int = clampi(int(nb_zj.skill_level_base) + 2 * int(nb_zj.skill_level_per_realm), int(nb_zj.get("skill_level_min", 1)), int(nb_zj.get("skill_level_max", 9)))
	var exp_syn: int = clampi(exp_base + 1, int(nb_zj.get("skill_level_min", 1)), int(nb_zj.get("skill_level_max", 9)))
	var c_match := TestFixtures.character({"hoa": 60}, 50, 2, 0)
	c_match.npc_traits = {"calling": "alchemist"}
	builds_zj._train_skills(c_match, rng, "dan_su")
	assert_eq(c_match.skill_level("dan_dao"), exp_syn, "matching dan_su + alchemist grants +1 synergy (%d)" % exp_syn)

	var c_distinct := TestFixtures.character({"hoa": 60}, 50, 2, 0)
	c_distinct.npc_traits = {"calling": "refiner"}
	builds_zj._train_skills(c_distinct, rng, "dan_su")
	assert_eq(c_distinct.skill_level("dan_dao"), exp_base, "distinct dan_su + refiner trains archetype skill dan_dao == %d" % exp_base)
	assert_eq(c_distinct.skill_level("luyen_khi"), exp_base, "distinct dan_su + refiner trains calling skill luyen_khi == %d" % exp_base)


func test_ac2_full_continent_authored_cast_craft_backfill_and_16_beast_owners() -> void:
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var rk: Dictionary = (files["combat_rankings"] as Dictionary).duplicate(true)
		rk["enabled"] = false
		files["combat_rankings"] = rk
	)
	var tree := TestFixtures.tree()
	var rng_w := RandomNumberGenerator.new()
	rng_w.seed = 2026
	var db: WorldDB = WorldBuilder.new(gd, tree).generate(rng_w, "2026")
	var builds := BuildGenerator.new(gd, tree, db)

	# 1. All living authored beast owners (16/16) hold ngu_thu >= clamp(1 + r, 1, 9) and refreshed owner["power"]
	var beast_owners := {}
	for rec in db.all("people"):
		if bool(rec.get("is_beast", false)) and bool(rec.get("alive", false)):
			var oid: String = str(rec.get("owner_id", ""))
			if oid != "":
				var orec: Dictionary = db.get_record("people", oid)
				if not orec.is_empty() and bool(orec.get("alive", false)) and orec.has("cast_key"):
					beast_owners[oid] = orec
	assert_eq(beast_owners.size(), 16, "exactly 16 living authored beast owners present in world_history.json")
	for oid in beast_owners:
		var orec: Dictionary = beast_owners[oid] as Dictionary
		var r: int = int(orec.get("realm_index", 0))
		var floor_lv: int = clampi(1 + r, 1, 9)
		var ngu_lv: int = int(orec.get("skills", {}).get("ngu_thu", {}).get("level", 0))
		assert_true(ngu_lv >= floor_lv, "beast owner %s (r=%d) has ngu_thu=%d >= %d" % [str(orec.get("cast_key", oid)), r, ngu_lv, floor_lv])
		var live_pw: float = builds.power_of(Character.from_dict(orec))
		assert_near(float(orec.get("power", 0.0)), live_pw, 1e-2, "beast owner %s cached power refreshed post-_step_beasts" % str(orec.get("cast_key", oid)))

	# 2. Every living authored cast member with any of the 6 craft callings holds >= clamp(1 + r, 1, 9)
	var calling_skills: Dictionary = gd.world_gen().npc_builds.get("calling_skills", {})
	var checked_callings: int = 0
	for rec in db.all("people"):
		if not bool(rec.get("alive", false)) or bool(rec.get("is_beast", false)) or not rec.has("cast_key"):
			continue
		var calling_id: String = str(rec.get("npc_traits", {}).get("calling", ""))
		if calling_skills.has(calling_id):
			var sk: String = str(calling_skills[calling_id])
			var r: int = int(rec.get("realm_index", 0))
			var floor_lv: int = clampi(1 + r, 1, 9)
			var lv: int = int(rec.get("skills", {}).get(sk, {}).get("level", 0))
			assert_true(lv >= floor_lv, "cast %s calling=%s (r=%d) has %s=%d >= %d" % [str(rec.get("cast_key", "")), calling_id, r, sk, lv, floor_lv])
			checked_callings += 1
	assert_true(checked_callings > 0, "checked living authored cast with craft callings")

	# 3. Edge case: higher authored b.skills["ngu_thu"] is never lowered by CastBuilds backfill
	var db_edge := WorldDB.new()
	var pid_e: String = db_edge.add("people", {"name": "placeholder"})
	var p_e := {"key": "probe_tamer", "name": "Ngự Thú Cao Nhân", "sex": "M", "born": 1150, "realm": "truc_co", "traits": {"calling": "beast_tamer"}}
	var b_e := {
		"root": {"elements": {"moc": 70.0}},
		"thien_phu": {"ngo_tinh": 60, "can_cot": 60, "than_hon": 60, "khi_van": 50, "dao_tam": 60, "mi_luc": 50},
		"archetype": "kiem_tu", "stage": 0, "main": {"tech": "dia_moc", "layer": 4}, "aux": [], "gear": [],
		"tree": {"start": "moc", "targets": []}, "skills": {"ngu_thu": 7},
	}
	var c_e: Character = CastBuilds.make(gd, tree, db_edge, ItemFactory.new(gd), BuildGenerator.new(gd, tree, db_edge), p_e, b_e, pid_e, "", "", "", 1200)
	assert_eq(c_e.skill_level("ngu_thu"), 7, "higher authored ngu_thu=7 preserved (never lowered to 1+1=2)")


# ================================================================================================
# AC-4: Qi Refining (r = 0) 2-Piece Set 1-Worn / 2nd-Held Enforcement
# ================================================================================================

func test_ac4_qi_refining_two_piece_set_one_worn_second_held_and_fe_equips_both() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var items := ItemFactory.new(gd)

	var _count_set_sources := func(sh: StatSheet) -> int:
		var cnt: int = 0
		for m in sh.sources("status_duration_pct"):
			if str(m.get("source", "")).begins_with("Bộ:"):
				cnt += 1
		for m in sh.scoped_lines():
			if str(m.get("source", "")).begins_with("Bộ:"):
				cnt += 1
		return cnt

	var _count_compiled_set_effects := func(c: Character, db_c: WorldDB, sh: StatSheet) -> int:
		var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db_c, sh)
		var bfc := BuildFileCompiler.new(gd)
		var rec_c: Dictionary = bfc.compile(bf)
		var cnt: int = 0
		for e in Array(rec_c.get("effects", [])):
			var eid: String = str((e as Dictionary).get("id", "")) if e is Dictionary else str(e)
			if eid.begins_with("set:"):
				cnt += 1
		return cnt

	# 1. QR (r = 0) cast carrying 2 pieces of 2-piece set "lh-prize-and-brush" via `gear` length 2
	var db1 := WorldDB.new()
	var pid1: String = db1.add("people", {"name": "placeholder"})
	var p1 := {"key": "probe_qr_gear2", "name": "Tô Thử Một", "sex": "F", "born": 1184, "realm": "luyen_khi"}
	var b1 := {
		"root": {"elements": {"hoa": 65.0}},
		"thien_phu": {"ngo_tinh": 65, "can_cot": 55, "than_hon": 60, "khi_van": 50, "dao_tam": 60, "mi_luc": 55},
		"archetype": "phu_su", "stage": 1, "main": {"tech": "hunters-reach-canon", "layer": 3}, "aux": [],
		"gear": [{"named": "lh-crane-shoal-seal"}, {"named": "lh-evening-glow-brush"}],
		"tree": {"start": "hoa", "targets": []}, "skills": {},
	}
	var c1: Character = CastBuilds.make(gd, tree, db1, items, BuildGenerator.new(gd, tree, db1), p1, b1, pid1, "", "", "", 1200)
	assert_eq(c1.equipped.size(), 1, "QR (r=0) wears strictly 1 piece (n_start(0) == 1)")
	var owned1: Array = db1.all("items").filter(func(it): return str(it.get("owner_id", "")) == c1.id and str(it.get("kind", "")) == "artifact")
	assert_eq(owned1.size(), 2, "both set pieces instantiated in WorldDB with owner_id == c.id")
	var held1: Array = owned1.filter(func(it): return not c1.equipped.has(str(it.id)))
	assert_eq(held1.size(), 1, "2nd piece sits unequipped (Held) in WorldDB inventory")
	var sh1 := StatSheet.build(c1, gd, db1, tree)
	assert_eq(int(_count_set_sources.call(sh1)), 0, "0 set:* bonuses active on StatSheet for QR 1-worn/2nd-held")
	assert_eq(int(_count_compiled_set_effects.call(c1, db1, sh1)), 0, "0 set:* effects active in compiled build for QR 1-worn/2nd-held")

	# 2. QR (r = 0) cast carrying 1 piece in `gear` + 1 piece in explicit `held_gear`
	var db2 := WorldDB.new()
	var pid2: String = db2.add("people", {"name": "placeholder"})
	var p2 := {"key": "probe_qr_held", "name": "Tô Thử Hai", "sex": "F", "born": 1184, "realm": "luyen_khi"}
	var b2 := {
		"root": {"elements": {"hoa": 65.0}},
		"thien_phu": {"ngo_tinh": 65, "can_cot": 55, "than_hon": 60, "khi_van": 50, "dao_tam": 60, "mi_luc": 55},
		"archetype": "phu_su", "stage": 1, "main": {"tech": "hunters-reach-canon", "layer": 3}, "aux": [],
		"gear": [{"named": "lh-crane-shoal-seal"}],
		"held_gear": [{"named": "lh-evening-glow-brush"}],
		"tree": {"start": "hoa", "targets": []}, "skills": {},
	}
	var c2: Character = CastBuilds.make(gd, tree, db2, items, BuildGenerator.new(gd, tree, db2), p2, b2, pid2, "", "", "", 1200)
	assert_eq(c2.equipped.size(), 1, "QR with explicit held_gear wears strictly 1 piece")
	var owned2: Array = db2.all("items").filter(func(it): return str(it.get("owner_id", "")) == c2.id and str(it.get("kind", "")) == "artifact")
	assert_eq(owned2.size(), 2, "explicit held_gear instantiated in WorldDB with owner_id == c.id")
	var sh2 := StatSheet.build(c2, gd, db2, tree)
	assert_eq(int(_count_set_sources.call(sh2)), 0, "0 set:* bonuses active with explicit held_gear")
	assert_eq(int(_count_compiled_set_effects.call(c2, db2, sh2)), 0, "0 set:* effects active with explicit held_gear")

	# 3. Edge case: Foundation Establishment (r = 1) cast with 2 pieces equips both and activates set bonus
	var db3 := WorldDB.new()
	var pid3: String = db3.add("people", {"name": "placeholder"})
	var p3 := {"key": "probe_fe_gear2", "name": "Tô Trúc Cơ", "sex": "F", "born": 1160, "realm": "truc_co"}
	var b3 := b1.duplicate(true)
	var c3: Character = CastBuilds.make(gd, tree, db3, items, BuildGenerator.new(gd, tree, db3), p3, b3, pid3, "", "", "", 1200)
	assert_eq(c3.equipped.size(), 2, "FE (r=1) equips both pieces within n_start(1) == 2")
	var sh3 := StatSheet.build(c3, gd, db3, tree)
	assert_true(int(_count_set_sources.call(sh3)) > 0, "FE (r=1) activates 2-piece set bonus on StatSheet")
