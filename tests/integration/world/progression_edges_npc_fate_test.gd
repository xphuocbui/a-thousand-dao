extends DaoTestSuite
## Integration tests for Story m2-pe-005: Authored Cast `p.fates` Copy & Override (PE-B05, AC-PE-19),
## Lightweight NPC `tho_nguyen` +20% Lifespan Parity (PE-B07, AC-PE-20), Consistent `db` Passing
## across `npc_step_chance` Callers (PE-B04, AC-PE-21), and Q4 `rich_family_upbringings` / Innate-Only
## `npc_edge_score` (AC-PE-22).

const _WorldCensus = preload("res://tools/balance/world_census.gd")


func _cloned_gd(patch_fn: Callable = Callable()) -> GameData:
	var base := game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	if patch_fn.is_valid():
		patch_fn.call(files)
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func _minimal_ticker_world(gd: GameData) -> Dictionary:
	var db := WorldDB.new()
	var rid: String = db.add("regions", {"name": "Thử Vực", "places": []})
	var pid: String = db.add("places", {
		"name": "Thử Thành", "type": "thanh", "kind": "thanh", "region_id": rid,
		"density": 1.0, "danger": 1, "market": true, "bounties": false, "links": [], "sect_id": "",
	})
	db.get_record("regions", rid).places.append(pid)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var ticker := WorldTicker.new(gd, db, builds)
	return {"db": db, "place_id": pid, "region_id": rid, "builds": builds, "ticker": ticker}


static var _gd_no_intake: GameData


func _no_intake_gd(extra_patch: Callable = Callable()) -> GameData:
	if not extra_patch.is_valid() and _gd_no_intake != null:
		return _gd_no_intake
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["people"]["world_cultivators"] = 0
		wg["people"]["world_cultivators_min"] = 0
		wg["tick"]["event_chance_per_season"] = 0.0
		files["world_generation"] = wg
		var rk: Dictionary = (files["combat_rankings"] as Dictionary).duplicate(true)
		rk["enabled"] = false
		files["combat_rankings"] = rk
		if extra_patch.is_valid():
			extra_patch.call(files)
	)
	if not extra_patch.is_valid():
		_gd_no_intake = gd
	return gd


# ================================================================================================
# AC-1: Authored Cast `p.fates` Copy, Safe Parser, Worldgen Precedence, & WorldTicker Override
# ================================================================================================

func test_ac1_authored_fate_safe_parser_handles_bools_strings_dict_array_and_nulls() -> void:
	# Dictionary keyed by String
	var d_str := {"fates": {"0": true, "1": false, "2": "will", "3": "WILL"}}
	assert_eq(ProgressionEdges.authored_fate(d_str, 0), true, "bool true via string key")
	assert_eq(ProgressionEdges.authored_fate(d_str, 1), false, "bool false via string key")
	assert_eq(ProgressionEdges.authored_fate(d_str, 2), true, "'will' -> true")
	assert_eq(ProgressionEdges.authored_fate(d_str, 3), true, "'WILL' -> true")

	# CRITICAL PE-B05 guard: NEVER raw GDScript bool("won't") == true!
	assert_eq(ProgressionEdges.authored_fate({"fates": {"0": "won't"}}, 0), false, "'won't' -> false (never true)")
	assert_eq(ProgressionEdges.authored_fate({"fates": {"0": "  WON'T  "}}, 0), false, "trimmed 'WON'T' -> false")
	assert_eq(ProgressionEdges.authored_fate({"fates": {0: "wont"}}, 0), false, "int key 'wont' -> false")
	assert_eq(ProgressionEdges.authored_fate({"fates": {1: "  will\t"}}, 1), true, "int key trimmed 'will' -> true")

	# Array indexed by realm_index
	var arr_p := {"fates": ["will", "won't", true, false, "", null]}
	assert_eq(ProgressionEdges.authored_fate(arr_p, 0), true, "array[0] 'will' -> true")
	assert_eq(ProgressionEdges.authored_fate(arr_p, 1), false, "array[1] 'won't' -> false")
	assert_eq(ProgressionEdges.authored_fate(arr_p, 2), true, "array[2] true -> true")
	assert_eq(ProgressionEdges.authored_fate(arr_p, 3), false, "array[3] false -> false")
	assert_eq(ProgressionEdges.authored_fate(arr_p, 4), null, "array[4] empty string -> null")
	assert_eq(ProgressionEdges.authored_fate(arr_p, 5), null, "array[5] null -> null")
	assert_eq(ProgressionEdges.authored_fate(arr_p, -1), null, "array negative index -> null")
	assert_eq(ProgressionEdges.authored_fate(arr_p, 99), null, "array out-of-range -> null")

	# Absent, empty, unknown values -> null (clean fallthrough)
	assert_eq(ProgressionEdges.authored_fate({}, 0), null, "empty person -> null")
	assert_eq(ProgressionEdges.authored_fate({"fates": null}, 0), null, "null fates -> null")
	assert_eq(ProgressionEdges.authored_fate({"fates": {}}, 0), null, "empty fates dict -> null")
	assert_eq(ProgressionEdges.authored_fate({"fates": {"0": ""}}, 0), null, "empty string -> null")
	assert_eq(ProgressionEdges.authored_fate({"fates": {"0": "maybe"}}, 0), null, "unknown string -> null")
	assert_eq(ProgressionEdges.authored_fate({"fates": {"1": "will"}}, 0), null, "missing realm key -> null")


func test_ac1_worldgen_copies_fates_and_authored_fate_precedes_fate_start_share() -> void:
	# Verify fate_start_share[2] == 0.0 so a peak-stage Gate 2 cast with fates={"2": "will"} would be
	# falsely locked out as ok:false if fate_start_share ran before authored_fate.
	var base_gd := game_data()
	var q0: Array = ProgressionEdges.config(base_gd).npc.get("fate_start_share", [])
	assert_near(float(q0[2]), 0.0, 1e-9, "precondition: fate_start_share[2] == 0.0")

	# 1. Direct CastBuilds.make() path (peak-stage Gate 2 cast with fates = {"2": "will"})
	var tree := TestFixtures.tree()
	var items := ItemFactory.new(base_gd)
	var db_cb := WorldDB.new()
	var builds_cb := BuildGenerator.new(base_gd, tree, db_cb)
	var p_cast := {
		"key": "probe_gate2_will",
		"name": "Kết Đan Đỉnh Phong",
		"sex": "M",
		"born": 900,
		"realm": "ket_dan",
		"fates": {"2": "will"},
	}
	var b_cast := {
		"root": {"elements": {"kim": 80.0}},
		"thien_phu": {"ngo_tinh": 60, "can_cot": 60, "than_hon": 60, "khi_van": 50, "dao_tam": 60, "mi_luc": 50},
		"archetype": "kiem_tu",
		"stage": base_gd.stage_count(2) - 1,
		"main": {"tech": "dia_kim", "layer": 7},
		"aux": [],
		"gear": [],
		"tree": {"start": "kim", "targets": []},
		"skills": {},
	}
	var pid_cb: String = db_cb.add("people", {"name": p_cast.name})
	var c_cb: Character = CastBuilds.make(base_gd, tree, db_cb, items, builds_cb, p_cast, b_cast, pid_cb, "", "truong_lao", "", 1200, "101")
	var rec_cb: Dictionary = db_cb.get_record("people", pid_cb)
	assert_eq(c_cb.bt_fate, {"realm": 2, "ok": true, "authored": true}, "CastBuilds peak-stage authored 'will' overrides fate_start_share[2]==0.0")
	assert_eq(rec_cb.get("bt_fate", {}), {"realm": 2, "ok": true, "authored": true}, "DB record carries authored bt_fate")
	assert_eq(rec_cb.get("fates", {}), {"2": "will"}, "DB record carries copied fates dict")
	# Verify deep copy: mutating source p_cast.fates does not mutate rec_cb.fates
	p_cast["fates"]["2"] = "won't"
	assert_eq(rec_cb["fates"]["2"], "will", "rec.fates is a deep copy independent of source p.fates")

	# 2. BuildGenerator.create_person() peak-stage path consumes 0 RNG draws when authored fate exists
	var db_bg1 := WorldDB.new()
	var db_bg2 := WorldDB.new()
	var bg1 := BuildGenerator.new(base_gd, tree, db_bg1)
	var bg2 := BuildGenerator.new(base_gd, tree, db_bg2)
	var r_authored := rng(777)
	var r_unauthored := rng(777)
	var opts_base := {
		"realm_index": 2,
		"stage": base_gd.stage_count(2) - 1,
		"age": 200.0,
		"archetype": "kiem_tu",
		"gender": "male",
		"name": "Thử Mệnh",
		"linh_can": {"elements": {"kim": 80.0}},
		"defer_traits_and_power": true,
	}
	var opts_auth: Dictionary = opts_base.duplicate(true)
	opts_auth["fates"] = {"2": "will"}
	var pid_a: String = bg1.create_person(r_authored, opts_auth)
	var pid_u: String = bg2.create_person(r_unauthored, opts_base)
	var rec_a: Dictionary = db_bg1.get_record("people", pid_a)
	var rec_u: Dictionary = db_bg2.get_record("people", pid_u)
	assert_eq(rec_a.get("bt_fate", {}), {"realm": 2, "ok": true, "authored": true}, "BuildGenerator peak-stage authored fate overrides fate_start_share")
	assert_eq(rec_a.get("fates", {}), {"2": "will"}, "BuildGenerator copies fates onto record")
	assert_eq(rec_u.get("bt_fate", {}), {"realm": 2, "ok": false}, "unauthored peak-stage Gate 2 rolls fate_start_share[2]==0.0 -> ok:false")
	assert_true(r_authored.state != r_unauthored.state, "authored peak-stage skips the fate_start_share RNG draw")

	# 3. Full WorldBuilder._step_cast() path with injected world_history.json fates
	var target_key := ""
	var wh_orig: Dictionary = base_gd.file("world_history")
	for row in wh_orig.people:
		if bool(row.get("alive", false)) and str(row.get("realm", "")) == "ket_dan":
			target_key = str(row.key)
			break
	assert_true(target_key != "", "found a living Core Formation cast member in world_history.json")
	var gd_wb := _no_intake_gd(func(files: Dictionary) -> void:
		var wh: Dictionary = (files["world_history"] as Dictionary).duplicate(true)
		for i in wh.people.size():
			if str(wh.people[i].key) == target_key:
				wh.people[i]["fates"] = {"2": "will"}
				break
		if wh.cast_builds.has(target_key):
			wh.cast_builds[target_key]["stage"] = base_gd.stage_count(2) - 1
		files["world_history"] = wh
	)
	var builder := WorldBuilder.new(gd_wb, tree)
	var db_wb: WorldDB = builder.generate(rng(101), "101")
	assert_true(builder.errors.is_empty(), "WorldBuilder generated cleanly: %s" % str(builder.errors))
	var wb_pid: String = str(builder.person_ids.get(target_key, ""))
	assert_true(wb_pid != "", "cast member registered in WorldBuilder.person_ids")
	var wb_rec: Dictionary = db_wb.get_record("people", wb_pid)
	assert_eq(wb_rec.get("fates", {}), {"2": "will"}, "WorldBuilder._step_cast copies p.fates onto cast record")
	assert_eq(wb_rec.get("bt_fate", {}), {"realm": 2, "ok": true, "authored": true}, "WorldBuilder peak-stage cast applies authored fate before fate_start_share")


func test_ac1_world_ticker_authored_fates_zero_rng_draws_and_old_age_claims_will_npc() -> void:
	var gd := _no_intake_gd()
	var peak_qr: int = gd.stage_count(0) - 1

	# 1. Authored "won't" on e=1.0 (p_step=0.70) NPC: writes ok:false, authored:true with 0 RNG draws for fate.
	var w_wont := _minimal_ticker_world(gd)
	var w_base := _minimal_ticker_world(gd)
	var id_wont: String = w_wont.builds.create_person(rng(11), {"realm_index": 0, "stage": peak_qr, "age": 30.0, "location_id": w_wont.place_id})
	var id_base: String = w_base.builds.create_person(rng(11), {"realm_index": 0, "stage": peak_qr, "age": 30.0, "location_id": w_base.place_id})
	var rec_wont: Dictionary = w_wont.db.get_record("people", id_wont)
	var rec_base: Dictionary = w_base.db.get_record("people", id_base)
	for r_rec in [rec_wont, rec_base]:
		r_rec["linh_can"] = {"elements": {"kim": 95.0, "hoa": 95.0}, "variants": {"loi": 80.0, "phong": 80.0}, "road": {}}
		r_rec["sect_rank"] = "tong_chu"
		r_rec["background"] = "rich_family"
		r_rec["perks"] = ["dao_cot"]
	assert_near(ProgressionEdges.npc_step_chance(rec_wont, gd, w_wont.db).total, 0.70, 1e-6, "e=1.0 NPC has p_step == 0.70")
	rec_wont["bt_fate"] = {}
	rec_wont["fates"] = {0: "won't"}
	# Twin already has bt_fate.ok=false, so S2 consumes 0 RNG draws for it.
	rec_base["bt_fate"] = {"realm": 0, "ok": false}
	var rng_wont := rng(505)
	var rng_base := rng(505)
	w_wont.ticker.tick(rng_wont, 1200, 1)
	w_base.ticker.tick(rng_base, 1200, 1)
	assert_eq(rec_wont.get("bt_fate", {}), {"realm": 0, "ok": false, "authored": true}, "WorldTicker writes authored won't fate")
	assert_eq(rng_wont.state, rng_base.state, "WorldTicker consumes 0 RNG draws for authored 'won't' fate")
	for s_i in 60:
		w_wont.ticker.tick(rng_wont, 1201 + s_i / 4, s_i % 4)
	assert_eq(int(rec_wont.realm_index), 0, "authored 'won't' NPC never breaks through")

	# 2. Authored "will" on e=0.0 NPC: writes ok:true, authored:true with 0 RNG draws for fate (exact rng.state match with already-fated twin).
	var w_will := _minimal_ticker_world(gd)
	var w_twin := _minimal_ticker_world(gd)
	var id_will: String = w_will.builds.create_person(rng(12), {"realm_index": 0, "stage": peak_qr, "age": 30.0, "location_id": w_will.place_id})
	var id_twin: String = w_twin.builds.create_person(rng(12), {"realm_index": 0, "stage": peak_qr, "age": 30.0, "location_id": w_twin.place_id})
	var rec_will: Dictionary = w_will.db.get_record("people", id_will)
	var rec_twin: Dictionary = w_twin.db.get_record("people", id_twin)
	rec_will["bt_fate"] = {}
	rec_will["fates"] = {0: "will"}
	rec_twin["bt_fate"] = {"realm": 0, "ok": true}
	var rng_will := rng(606)
	var rng_twin := rng(606)
	w_will.ticker.tick(rng_will, 1200, 1)
	w_twin.ticker.tick(rng_twin, 1200, 1)
	assert_eq(rec_will.get("bt_fate", {}), {"realm": 0, "ok": true, "authored": true}, "WorldTicker writes authored will fate")
	assert_eq(rng_will.state, rng_twin.state, "WorldTicker consumes 0 RNG draws for authored 'will' fate assignment")
	for s_i in 120:
		if int(rec_will.realm_index) >= 1:
			break
		w_will.ticker.tick(rng_will, 1201 + s_i / 4, s_i % 4)
	assert_true(int(rec_will.realm_index) >= 1, "authored 'will' NPC breaks through by Formulas B timing")

	# 3. Unknown / empty / missing realm in fates falls through cleanly to npc_step_chance (1 RNG draw, no authored flag)
	var w_fall := _minimal_ticker_world(gd)
	var id_fall: String = w_fall.builds.create_person(rng(13), {"realm_index": 0, "stage": peak_qr, "age": 30.0, "location_id": w_fall.place_id})
	var rec_fall: Dictionary = w_fall.db.get_record("people", id_fall)
	rec_fall["bt_fate"] = {}
	rec_fall["fates"] = {"0": "", "1": "will"}
	var rng_fall := rng(707)
	var rng_ref := rng(707)
	w_fall.ticker.tick(rng_fall, 1200, 1)
	var w_ref := _minimal_ticker_world(gd)
	var id_ref: String = w_ref.builds.create_person(rng(13), {"realm_index": 0, "stage": peak_qr, "age": 30.0, "location_id": w_ref.place_id})
	w_ref.db.get_record("people", id_ref)["bt_fate"] = {"realm": 0, "ok": false}
	w_ref.ticker.tick(rng_ref, 1200, 1)
	assert_eq(int(rec_fall.bt_fate.get("realm", -1)), 0, "fallthrough rolled bt_fate for realm 0")
	assert_false(rec_fall.bt_fate.has("authored"), "fallthrough bt_fate has no authored flag")
	assert_true(rng_fall.state != rng_ref.state, "fallthrough consumed RNG draw for npc_step_chance")

	# 4. AC-LW-34: Aged authored "will" NPC whose lifespan expires still dies of old age.
	var w_aged := _minimal_ticker_world(gd)
	var id_aged: String = w_aged.builds.create_person(rng(14), {"realm_index": 0, "stage": peak_qr, "age": 120.0, "location_id": w_aged.place_id})
	var rec_aged: Dictionary = w_aged.db.get_record("people", id_aged)
	rec_aged["perks"] = []
	rec_aged["lifespan_bonus"] = 0.0
	rec_aged["bt_fate"] = {}
	rec_aged["fates"] = {0: "will"}
	w_aged.ticker.tick(rng(808), 1200, 1)
	assert_false(bool(rec_aged.alive), "aged authored 'will' NPC still dies of old age (AC-LW-34)")
	assert_eq(str(rec_aged.get("death_cause", "")), "Thọ nguyên cạn kiệt", "cause of death is old age")


# ================================================================================================
# AC-2: Lightweight NPC `tho_nguyen` +20% Lifespan Parity (PE-B07, AC-PE-20)
# ================================================================================================

func test_ac2_npc_perk_lifespan_pct_and_world_ticker_tho_nguyen_parity() -> void:
	var gd := _no_intake_gd()

	# Unit verification of ProgressionEdges.npc_perk_lifespan_pct (O(1) fast path + sum)
	assert_near(ProgressionEdges.npc_perk_lifespan_pct({}, gd), 0.0, 1e-9, "missing perks -> 0.0")
	assert_near(ProgressionEdges.npc_perk_lifespan_pct({"perks": []}, gd), 0.0, 1e-9, "empty perks -> 0.0")
	assert_near(ProgressionEdges.npc_perk_lifespan_pct({"perks": ["dao_cot"]}, gd), 0.0, 1e-9, "non-lifespan perk -> 0.0")
	assert_near(ProgressionEdges.npc_perk_lifespan_pct({"perks": ["tho_nguyen"]}, gd), 20.0, 1e-9, "tho_nguyen -> +20.0")
	assert_near(ProgressionEdges.npc_perk_lifespan_pct({"perks": ["unknown_perk", "tho_nguyen"]}, gd), 20.0, 1e-9, "ignores unknown perk ids")

	# WorldTicker aging parity: base_life[0] == 120.0 -> tho_nguyen lives to 144.0
	assert_near(float(gd.realm(0).lifespan), 120.0, 1e-9, "precondition: QR base_life == 120.0")
	var w := _minimal_ticker_world(gd)
	var id_plain: String = w.builds.create_person(rng(21), {"realm_index": 0, "stage": 0, "age": 120.0, "location_id": w.place_id})
	var id_tho_120: String = w.builds.create_person(rng(22), {"realm_index": 0, "stage": 0, "age": 120.0, "location_id": w.place_id})
	var id_tho_143: String = w.builds.create_person(rng(23), {"realm_index": 0, "stage": 0, "age": 143.5, "location_id": w.place_id})
	var id_tho_144: String = w.builds.create_person(rng(24), {"realm_index": 0, "stage": 0, "age": 144.0, "location_id": w.place_id})
	var r_plain: Dictionary = w.db.get_record("people", id_plain)
	var r_tho_120: Dictionary = w.db.get_record("people", id_tho_120)
	var r_tho_143: Dictionary = w.db.get_record("people", id_tho_143)
	var r_tho_144: Dictionary = w.db.get_record("people", id_tho_144)
	r_plain["perks"] = []
	r_plain["lifespan_bonus"] = 0.0
	r_tho_120["perks"] = ["tho_nguyen"]
	r_tho_120["lifespan_bonus"] = 0.0
	r_tho_143["perks"] = ["tho_nguyen"]
	r_tho_143["lifespan_bonus"] = 0.0
	r_tho_144["perks"] = ["tho_nguyen"]
	r_tho_144["lifespan_bonus"] = 0.0

	var tick_rng := rng(909)
	w.ticker.tick(tick_rng, 1200, 1)
	assert_false(bool(r_plain.alive), "plain QR NPC aged 120.0 dies in 1 season")
	assert_true(bool(r_tho_120.alive), "tho_nguyen QR NPC aged 120.0 survives (+20% -> 144.0)")
	assert_true(bool(r_tho_143.alive), "tho_nguyen QR NPC aged 143.5 survives to 143.75 < 144.0")
	assert_false(bool(r_tho_144.alive), "tho_nguyen QR NPC aged 144.0 dies in 1 season (144.25 >= 144.0)")

	# Second season brings r_tho_143 from 143.75 to 144.0 -> dies of old age
	w.ticker.tick(tick_rng, 1200, 2)
	assert_false(bool(r_tho_143.alive), "tho_nguyen QR NPC dies upon reaching age >= 144.0")

	# Edge case: hypothetical negative lifespan_pct < -100 floors multiplier at 0.0 via maxf(0.0, ...)
	var gd_neg := _no_intake_gd(func(files: Dictionary) -> void:
		var ce: Dictionary = (files["character_edges"] as Dictionary).duplicate(true)
		var perks_copy: Array = Array(ce["perks"]).duplicate(true)
		perks_copy.append({
			"id": "cursed_short_life",
			"name": "Test Curse",
			"desc": "Negative lifespan_pct edge case",
			"effects": [{"stat": "lifespan_pct", "value": -150}],
		})
		ce["perks"] = perks_copy
		files["character_edges"] = ce
	)
	assert_near(ProgressionEdges.npc_perk_lifespan_pct({"perks": ["cursed_short_life"]}, gd_neg), -150.0, 1e-9, "negative lifespan_pct summed cleanly")
	var w_neg := _minimal_ticker_world(gd_neg)
	var id_neg: String = w_neg.builds.create_person(rng(25), {"realm_index": 0, "stage": 0, "age": 20.0, "location_id": w_neg.place_id})
	var r_neg: Dictionary = w_neg.db.get_record("people", id_neg)
	r_neg["perks"] = ["cursed_short_life"]
	r_neg["lifespan_bonus"] = 0.0
	w_neg.ticker.tick(rng(910), 1200, 1)
	assert_false(bool(r_neg.alive), "lifespan_pct < -100 floors lifespan at 0.0 cleanly (dies without negative-lifespan crash)")


# ================================================================================================
# AC-3: Consistent `db` Passing (PE-B04), Cap #6/#22/#23 + meditation_chamber, & Q4 rich_family
# ================================================================================================

func test_ac3_consistent_db_passing_caps_meditation_chamber_and_callers() -> void:
	var gd := _no_intake_gd()
	var s := cached_session(4242, {"mode": "roll", "name": "Kiểm", "gender": "male", "origin": "tan_tu", "edge": false}, gd)

	# Create a sect with a Level-4 meditation_chamber (+0.02)
	var sect_id: String = s.db.add("sects", {
		"name": "Tĩnh Thất Tông", "key": "test_med_sect", "kind": "great", "status": "active",
		"hq_place_id": s.player.location_id, "region_id": "", "leader_id": "", "members": [],
		"halls": {"meditation_chamber": 4},
	})
	var sect_lv0_id: String = s.db.add("sects", {
		"name": "Vô Thất Tông", "key": "test_zero_sect", "kind": "minor", "status": "active",
		"hq_place_id": s.player.location_id, "region_id": "", "leader_id": "", "members": [],
		"halls": {"meditation_chamber": 0},
	})

	# Gate 1 (FE -> CF) plain-edge NPC in sect with L4 meditation_chamber and Caps #6 (+0.03), #22 (+0.05), #23 (+0.05)
	var npc_id: String = s.builds.create_person(rng(31), {
		"realm_index": 1, "stage": 0, "age": 50.0, "sect_id": sect_id, "sect_rank": "ngoai_mon",
		"location_id": s.player.location_id,
	})
	var rec: Dictionary = s.db.get_record("people", npc_id)
	rec["linh_can"] = {"elements": {"kim": 40.0}, "variants": {}, "road": {}}
	rec["background"] = ""
	rec["perks"] = []
	rec["sect_rank"] = "ngoai_mon"
	rec["capabilities"] = [6, 22, 23]

	# Expected: base_1 (0.078) + Cap #6 (0.03) + Cap #22 (0.05) + Cap #23 (0.05) + L4 hall (4 * 0.005 = 0.02) = 0.228
	var with_db: Breakdown = ProgressionEdges.npc_step_chance(rec, gd, s.db)
	var no_db: Breakdown = ProgressionEdges.npc_step_chance(rec, gd, null)
	assert_near(with_db.total, 0.228, 1e-9, "Gate 1: base 0.078 + caps 0.13 + L4 meditation_chamber 0.02 == 0.228")
	assert_near(no_db.total, 0.208, 1e-9, "db == null yields p_hall == 0.0 (0.208)")

	# Edge cases: loose NPC and Level-0 meditation_chamber yield p_hall == 0.0 cleanly
	var loose_rec: Dictionary = rec.duplicate(true)
	loose_rec["sect_id"] = ""
	assert_near(ProgressionEdges.npc_step_chance(loose_rec, gd, s.db).total, 0.208, 1e-9, "loose NPC yields p_hall == 0.0")
	var lv0_rec: Dictionary = rec.duplicate(true)
	lv0_rec["sect_id"] = sect_lv0_id
	assert_near(ProgressionEdges.npc_step_chance(lv0_rec, gd, s.db).total, 0.208, 1e-9, "Level-0 meditation_chamber yields p_hall == 0.0")

	# Clamping check: e >= 1.0 + caps + hall clamps strictly to Gate 1 max (0.70)
	var max_rec: Dictionary = rec.duplicate(true)
	max_rec["linh_can"] = {"elements": {"kim": 95.0}, "variants": {"loi": 80.0, "phong": 80.0}, "road": {}}
	max_rec["sect_rank"] = "tong_chu"
	max_rec["background"] = "rich_family"
	assert_near(ProgressionEdges.npc_step_chance(max_rec, gd, s.db).total, 0.70, 1e-9, "clamped strictly to Gate 1 max 0.70")

	# Caller parity 1: TerminalViews.show() passes s.db (displays 23% with Meditation chamber 4, NOT 21%)
	var show_lines: Array = TerminalViews.show(s, npc_id)
	var odds_line := ""
	for ln in show_lines:
		if str(ln).contains("breakthrough odds"):
			odds_line = str(ln)
			break
	assert_true(odds_line != "", "TerminalViews.show emits breakthrough odds line")
	assert_true(odds_line.contains("23%"), "TerminalViews.show displays 23%% (0.228 with db, not 21%%): %s" % odds_line)
	assert_true(odds_line.contains("Meditation chamber 4"), "TerminalViews.show lists Meditation chamber 4: %s" % odds_line)

	# Caller parity 2: world_census.note_fates() passes db (mark Year-0 mature cast fates in `seen` first, matching world_census)
	var seen: Dictionary = {}
	var stats: Dictionary = {"arrivals": [0.0, 0.0, 0.0, 0.0], "fated": [0.0, 0.0, 0.0, 0.0], "p": [0.0, 0.0, 0.0, 0.0]}
	_WorldCensus.note_fates(gd, s.db, seen, stats, false)
	rec["bt_fate"] = {"realm": 1, "ok": true}
	seen.erase(npc_id)
	_WorldCensus.note_fates(gd, s.db, seen, stats, true)
	assert_near(float(stats.p[1]), with_db.total, 1e-9, "world_census.note_fates matches npc_step_chance(rec, gd, db)")

	# Caller parity 3: AST/token-safe check confirming all 4 PE-B04 callers pass non-null db as 3rd argument
	for path in [
		"res://src/debug_terminal/terminal_views.gd",
		"res://tools/balance/npc_cohort.gd",
		"res://tools/balance/world_census.gd",
		"res://tests/performance/world/gate_odds_probe.gd",
	]:
		var src: String = FileAccess.get_file_as_string(path)
		var call_args_list: Array = _extract_call_args_list(src, "ProgressionEdges.npc_step_chance(")
		assert_false(call_args_list.is_empty(), "%s calls ProgressionEdges.npc_step_chance" % path)
		for args in call_args_list:
			var argv: Array = args as Array
			assert_true(argv.size() >= 3, "%s passes >=3 args (rec, gd, db): %s" % [path, str(argv)])
			if argv.size() >= 3:
				assert_true(str(argv[2]) != "null", "%s 3rd arg is a live db (not null): %s" % [path, str(argv)])

	s.shutdown()


static func _extract_call_args_list(src: String, marker: String) -> Array:
	var calls: Array = []
	var search_from: int = 0
	var n: int = src.length()
	while true:
		var idx: int = src.find(marker, search_from)
		if idx < 0:
			break
		# Skip matches inside line comments (`# ...`).
		var line_start: int = src.rfind("\n", idx)
		var prefix: String = src.substr(line_start + 1, idx - (line_start + 1))
		if prefix.contains("#"):
			search_from = idx + marker.length()
			continue
		var pos: int = idx + marker.length()
		var depth: int = 1
		var in_str: String = ""
		var escaped: bool = false
		var in_comment: bool = false
		var cur: String = ""
		var args: Array = []
		while pos < n and depth > 0:
			var ch: String = src[pos]
			if in_comment:
				if ch == "\n":
					in_comment = false
				pos += 1
				continue
			if in_str != "":
				cur += ch
				if escaped:
					escaped = false
				elif ch == "\\":
					escaped = true
				elif ch == in_str:
					in_str = ""
				pos += 1
				continue
			if ch == "#":
				in_comment = true
				pos += 1
				continue
			if ch == "\"" or ch == "'":
				in_str = ch
				cur += ch
			elif ch == "(" or ch == "[" or ch == "{":
				depth += 1
				cur += ch
			elif ch == ")" or ch == "]" or ch == "}":
				depth -= 1
				if depth == 0:
					var tail: String = cur.strip_edges()
					if tail != "":
						args.append(tail)
				else:
					cur += ch
			elif ch == "," and depth == 1:
				var arg_s: String = cur.strip_edges()
				if arg_s != "":
					args.append(arg_s)
				cur = ""
			else:
				cur += ch
			pos += 1
		calls.append(args)
		search_from = pos
	return calls


func test_ac3_continent_worldgen_93_rich_family_and_innate_only_npc_edge_score() -> void:
	var gd := _no_intake_gd()
	var tree := TestFixtures.tree()
	var builder := WorldBuilder.new(gd, tree)
	var db: WorldDB = builder.generate(rng(101), "101")
	assert_true(builder.errors.is_empty(), "continent worldgen succeeds: %s" % str(builder.errors))

	# Verify all 106 living cast with upbringing in ["clan_heir", "mortal_noble"] (93 original + 13 Phase A4 ghost-clan cast) get background == "rich_family" (+0.30)
	var rich_upbringings: Array = ["clan_heir", "mortal_noble"]
	var matched_rich: int = 0
	var non_rich_checked: int = 0
	for rec in db.living():
		if str(rec.get("created_by", "")) != "cast" or bool(rec.get("is_beast", false)):
			continue
		var up: String = str(rec.get("npc_traits", {}).get("upbringing", ""))
		if rich_upbringings.has(up):
			matched_rich += 1
			assert_eq(str(rec.get("background", "")), "rich_family", "cast %s (%s) must have background == rich_family" % [str(rec.get("cast_key", "")), up])
			var sc: Breakdown = ProgressionEdges.npc_edge_score(rec, gd)
			var has_rich_line: bool = sc.steps.any(func(st): return str(st.label) == "Rich family" and absf(float(st.value) - 0.30) < 1e-6)
			assert_true(has_rich_line, "cast %s receives +0.30 Rich family in npc_edge_score" % str(rec.get("cast_key", "")))
		elif up != "":
			non_rich_checked += 1
	assert_eq(matched_rich, 106, "all 106 living cast with clan_heir/mortal_noble upbringing receive rich_family")
	assert_true(non_rich_checked > 0, "checked non-rich cast upbringings")

	# Verify opening Đạo Đồ purity roads leaves npc_edge_score strictly unchanged (reads innate linh_can.elements only)
	var c := Character.new()
	c.realm_index = 2
	c.stage = 0
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 65.0}
	var start_nid: int = int(tree.starts.get("hoa", -1))
	assert_true(start_nid >= 0, "hoa start exists on Đạo Đồ")
	c.tree_nodes = [start_nid]
	c.tree_points = 50
	var before_score: float = ProgressionEdges.npc_edge_score(c.to_dict(), gd).total
	# Open real road nodes granting purity on the Đạo Đồ map
	var road_opened: int = 0
	for nd in tree.nodes.values():
		if str(nd.get("kind", "")) == "road" and not Dictionary(nd.get("grants", {})).is_empty():
			var path: Array = tree.path_to(c, gd, int(nd.id))
			if not path.is_empty() and path.size() <= c.tree_points:
				for nid in path:
					tree.open_node(c, int(nid), gd)
				road_opened += 1
				if not c.linh_can.road.is_empty():
					break
	assert_true(road_opened > 0 and not c.linh_can.road.is_empty(), "opened real Đạo Đồ purity road node(s)")
	# Also verify even large road purity (+40.0 on owned + unowned elements) leaves npc_edge_score invariant
	c.linh_can.road["hoa"] = float(c.linh_can.road.get("hoa", 0.0)) + 40.0
	c.linh_can.road["kim"] = 50.0
	assert_true(c.linh_can.purity("hoa") > 100.0, "effective purity reflects Đạo Đồ road")
	var after_score: float = ProgressionEdges.npc_edge_score(c.to_dict(), gd).total
	assert_near(after_score, before_score, 1e-9, "npc_edge_score is strictly invariant to Đạo Đồ road purity")

	# Verify zero-span guard (purity_to <= purity_from) in npc_edge_score
	var gd_zero_span := _cloned_gd(func(files: Dictionary) -> void:
		var ce: Dictionary = (files["character_edges"] as Dictionary).duplicate(true)
		ce["npc"]["strong_root"]["purity_from"] = 80
		ce["npc"]["strong_root"]["purity_to"] = 80
		files["character_edges"] = ce
	)
	var zero_sc: Breakdown = ProgressionEdges.npc_edge_score({"linh_can": {"elements": {"hoa": 95.0}, "variants": {}}, "sect_rank": "", "background": "", "perks": []}, gd_zero_span)
	assert_near(zero_sc.total, 0.0, 1e-9, "purity_to <= purity_from returns 0.0 without div-by-zero")
