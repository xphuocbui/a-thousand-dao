extends DaoTestSuite
## Story 001 (d1-great-projects): Great Projects schema, static-geography eligibility,
## WorldDB 22nd table, additive SAVE_VERSION = 3 persistence, and Year-0 landmarks.
## Covers AC-GP-01, AC-GP-02, AC-GP-03, AC-GP-20 and R2 implementation notes #1-#2.

const _TMP_ROOT := "user://tmp_d1_gp_001_test"

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var p: String = ProjectSettings.globalize_path("%s_%d_%d_%d_%s" % [
		_TMP_ROOT, OS.get_process_id(), get_instance_id(), _seq, tag
	])
	DirAccess.make_dir_recursive_absolute(p)
	_tmp_dirs.append(p)
	return p


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for name in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(name))
	DirAccess.remove_absolute(dir_path)


static func _json_norm_eq(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a as Dictionary
		var db_d: Dictionary = b as Dictionary
		if da.size() != db_d.size():
			return false
		for k in da:
			if not db_d.has(k) or not _json_norm_eq(da[k], db_d[k]):
				return false
		return true
	if a is Array and b is Array:
		var aa: Array = a as Array
		var ab: Array = b as Array
		if aa.size() != ab.size():
			return false
		for i in aa.size():
			if not _json_norm_eq(aa[i], ab[i]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		var fa: float = float(a)
		var fb: float = float(b)
		if is_nan(fa) or is_nan(fb):
			return false
		return absf(fa - fb) <= 1e-12 * maxf(1.0, absf(fa))
	return a == b


func _make_small_gd(override_gp: Dictionary = {}) -> GameData:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	if not override_gp.is_empty():
		files_copy[GreatProjects.DATA_FILE] = override_gp
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


static func _sum_linh_thach_mine_output(db: WorldDB) -> float:
	var total: float = 0.0
	for p_v in db.all("places"):
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		var site_v: Variant = p.get("site", null)
		if site_v is Dictionary:
			var site: Dictionary = site_v as Dictionary
			if str(site.get("good", "")) == "linh_thach":
				total += float(site.get("out", 0.0)) + float(site.get("reserve", 0.0))
	for v_v in db.all(Provinces.TABLE):
		if not (v_v is Dictionary):
			continue
		var v: Dictionary = v_v as Dictionary
		var pv: Variant = v.get("production_value", null)
		if pv is Dictionary:
			total += float((pv as Dictionary).get("linh_thach", 0.0))
	return total


# --- AC-GP-01: Schema, 10 kinds, freeze, data.bin round-trip, & arbitrary stage list ------

func test_ac_gp_01_schema_ten_kinds_freeze_data_bin_and_dynamic_stage() -> void:
	# 1) Fresh DataRegistry boot from res://assets/data (never mutating shared TestFixtures)
	var reg := DataRegistry.new()
	assert_true(reg.load_dir("res://assets/data"), "DataRegistry loads res://assets/data cleanly: %s" % str(reg.errors))
	assert_true(reg.errors.is_empty(), "zero registry load errors")
	assert_true(reg.has_file(GreatProjects.DATA_FILE), "great_projects.json auto-loaded")

	var gd := GameData.new()
	gd.setup(reg)
	var doc: Dictionary = GreatProjects.cfg(gd)
	assert_eq(int(doc.get("schema_version", 0)), 1, "schema_version == 1")
	assert_eq(DataRegistry.validate_json_value(doc, "great_projects"), "", "pure JSON primitives only")
	var val_errs: PackedStringArray = GreatProjects.validate_config(gd)
	assert_true(val_errs.is_empty(), "validate_config passes with 0 errors: %s" % str(val_errs))

	# 2) Exact 10 canonical kinds, stage counts [5,3,3,4,4,4,4,3,3,2], 4 Upkept / 6 Permanent
	var expected_stages := {
		"tu_linh_dai_tran": [5, true],
		"linh_mach_cu": [3, false],
		"linh_dien": [3, false],
		"thien_the": [4, false],
		"thuong_hoi_quan": [4, true],
		"hai_de": [4, false],
		"ho_thanh_dai_tran": [4, true],
		"tang_kinh_cac": [3, false],
		"dan_lo": [3, true],
		"tinh_that": [2, false],
	}
	assert_eq(GreatProjects.kinds(gd).size(), 10, "exact 10 project kinds")
	assert_eq(GreatProjects.kind_order(gd).size(), 10, "exact 10 ordered kinds")
	var upkept_n: int = 0
	var perm_n: int = 0
	for k in expected_stages.keys():
		var spec: Array = expected_stages[k]
		assert_eq(GreatProjects.stage_count(gd, k), int(spec[0]), "%s stage_count == %d" % [k, int(spec[0])])
		assert_eq(GreatProjects.max_stages(gd, k), int(spec[0]), "%s max_stages == %d" % [k, int(spec[0])])
		assert_eq(GreatProjects.is_upkept(gd, k), bool(spec[1]), "%s upkept flag" % k)
		assert_eq(GreatProjects.is_permanent(gd, k), not bool(spec[1]), "%s permanent flag" % k)
		if bool(spec[1]):
			upkept_n += 1
		else:
			perm_n += 1
	assert_eq(upkept_n, 4, "exact 4 Upkept kinds")
	assert_eq(perm_n, 6, "exact 6 Permanent kinds")

	# 3) Shared F1-F6 numeric constants and R2 Note #2 (zero miasma_* token)
	var c: Dictionary = GreatProjects.constants(gd)
	assert_float(float(c["g_stage"])).is_equal_approx(2.2, 1e-9)
	assert_float(float(c["g_refine"])).is_equal_approx(2.5, 1e-9)
	assert_float(float(c["track_surcharge"])).is_equal_approx(2.0, 1e-9)
	assert_eq(int(c["cost_int_guard"]), 1000000000000000, "cost_int_guard == 10^15")
	assert_float(float(c["u_gp"])).is_equal_approx(0.005, 1e-9)
	assert_eq(int(c["ruin_seasons"]), 4, "ruin_seasons == 4")
	assert_float(float(c["gp_invest_share"])).is_equal_approx(0.25, 1e-9)
	assert_eq(int(c["min_pledge"]), 100, "min_pledge == 100")
	assert_float(float(c["gp_cp_per_lt"])).is_equal_approx(0.5, 1e-9)
	assert_eq(int(c["gp_st_lt_unit"]), 1000, "gp_st_lt_unit == 1000")
	assert_eq(int(c["gp_st_cap_season"]), 10, "gp_st_cap_season == 10")
	assert_float(float(c["patron_threshold_frac"])).is_equal_approx(0.25, 1e-9)
	assert_eq(int(c["patron_lt_abs"]), 10000, "patron_lt_abs == 10000")
	assert_float(float(c["bm_floor"])).is_equal_approx(1.30, 1e-9)
	assert_eq(int(c["friendly_standing"]), 40)
	assert_eq(int(c["honored_standing"]), 75)
	assert_eq(int(c["hostile_threshold"]), -30)
	assert_float(float(c["repair_frac"])).is_equal_approx(0.5, 1e-9)
	assert_float(float(c["gp_start_treasury_mult"])).is_equal_approx(1.25, 1e-9)
	assert_eq(int(c["gp_npc_refine_max_seasons"]), 40)
	var rfs: Array = c["realm_fee_scale"]
	assert_eq(rfs.size(), 5)
	assert_eq([int(rfs[0]), int(rfs[1]), int(rfs[2]), int(rfs[3]), int(rfs[4])], [1, 5, 30, 150, 750])
	var pb: Dictionary = c["p_base"]
	assert_float(float(pb["beast_tide"])).is_equal_approx(0.25, 1e-9)
	assert_float(float(pb["conquest"])).is_equal_approx(0.40, 1e-9)
	assert_float(float(pb["war_raid"])).is_equal_approx(0.08, 1e-9)
	assert_false(JSON.stringify(doc).to_lower().contains("miasma"), "R2 note #2: zero miasma_* token anywhere")

	# 4) Recursive post-order freeze & data.bin Variant round-trip (ADR-0012)
	gd.freeze()
	assert_true(gd.is_frozen(), "GameData frozen")
	assert_true(doc.is_read_only(), "great_projects root dict frozen")
	assert_true(GreatProjects.constants(gd).is_read_only(), "constants dict frozen")
	assert_true(GreatProjects.kinds(gd).is_read_only(), "kinds dict frozen")
	var tl_stages: Array = GreatProjects.kind_def(gd, "tu_linh_dai_tran")["stages"]
	assert_true(tl_stages.is_read_only(), "stages array frozen")
	assert_true((tl_stages[0] as Dictionary).is_read_only(), "stage entry dict frozen")

	var tmp_dir: String = _make_tmp_dir("databin")
	var bin_path: String = tmp_dir.path_join("data.bin")
	var wf := FileAccess.open(bin_path, FileAccess.WRITE)
	assert_true(wf != null, "open temp data.bin for write")
	assert_true(wf.store_var(reg.files(), false), "store_var succeeds")
	wf.flush()
	assert_eq(wf.get_error(), OK, "store_var error == OK")
	wf.close()

	var rf := FileAccess.open(bin_path, FileAccess.READ)
	assert_true(rf != null, "open temp data.bin for read")
	var loaded_files: Variant = rf.get_var(false)
	rf.close()
	assert_eq(DataRegistry.validate_json_value(loaded_files, "data.bin"), "", "data.bin round-trip stays pure JSON")
	var reg2 := DataRegistry.from_files(loaded_files as Dictionary)
	var gd2 := GameData.new()
	gd2.setup(reg2)
	gd2.freeze()
	assert_true(_json_norm_eq(GreatProjects.cfg(gd), GreatProjects.cfg(gd2)), "data.bin round-trip preserves great_projects")

	# 5) Arbitrary stage-list extensibility: appending a 6th stage dynamically yields N_k == 6
	var ext_doc: Dictionary = doc.duplicate(true)
	(ext_doc["kinds"]["tu_linh_dai_tran"]["stages"] as Array).append({
		"stage": 6, "key": "stage_6", "what": "synthetic celestial spire stage 6"
	})
	var ext_reg := DataRegistry.new()
	ext_reg.set_file(GreatProjects.DATA_FILE, ext_doc)
	var ext_gd := GameData.new()
	ext_gd.setup(ext_reg)
	ext_gd.freeze()
	assert_eq(GreatProjects.stage_count(ext_gd, "tu_linh_dai_tran"), 6, "appending 6th stage dynamically extends stage_count to 6")
	assert_eq(GreatProjects.max_stages(ext_gd, "tu_linh_dai_tran"), 6, "appending 6th stage dynamically extends max_stages to 6")
	assert_true(GreatProjects.validate_config(ext_gd).is_empty(), "6-stage fixture validates cleanly")


# --- AC-GP-02: Quantified eligibility, R2 notes #1-#2, place_overrides, & slot isolation --

func test_ac_gp_02_eligibility_r2_notes_manifest_examples_and_dedicated_slots() -> void:
	var gd := _make_small_gd()
	gd.freeze()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var wb := WorldBuilder.new(gd, TestFixtures.tree())
	var db: WorldDB = wb.generate(rng, "7")
	assert_true(wb.errors.is_empty(), "seed-7 world builds cleanly: %s" % str(wb.errors))

	# 1) All 10 manifest.json example places pass their quantified Rule 3 predicate (without design/)
	var example_expect := {
		5: "ho_thanh_dai_tran",
		39: "tu_linh_dai_tran",
		21: "tang_kinh_cac",
		12: "dan_lo",
		34: "hai_de",
		33: "thien_the",
		47: "thuong_hoi_quan",
		181: "tinh_that",
		145: "linh_mach_cu",
		4: "linh_dien",
	}
	for cid in example_expect.keys():
		var want: String = str(example_expect[cid])
		var pid: String = str(wb.place_ids.get(int(cid), ""))
		assert_true(pid != "", "place_id exists for continent_id %d" % int(cid))
		var place: Dictionary = db.get_record("places", pid)
		var prov: Dictionary = db.get_record("provinces", str(place.get("province_id", "")))
		# Verify R2 note #1: static geography lookup provides biome/elevation_km/land/elev_max even when absent on WorldDB record
		var pgeo: Dictionary = GreatProjects.place_static_geo(gd, place)
		var vgeo: Dictionary = GreatProjects.province_static_geo(gd, prov)
		assert_true(str(pgeo.get("biome", "")) != "", "static geo resolves biome for cid=%d" % int(cid))
		assert_false(Dictionary(vgeo.get("land", {})).is_empty(), "static geo resolves land shares for cid=%d" % int(cid))
		assert_true(GreatProjects.is_kind_eligible_by_predicate(gd, db, place, want), "cid=%d passes quantified predicate for %s" % [int(cid), want])
		var elig_by_rec: Array[String] = GreatProjects.eligible_kinds(gd, db, place)
		var elig_by_id: Array[String] = GreatProjects.eligible_kinds(gd, db, pid, str(place.get("province_id", "")))
		assert_true(elig_by_rec.has(want), "eligible_kinds(place) includes %s for cid=%d (got %s)" % [want, int(cid), str(elig_by_rec)])
		assert_eq(elig_by_rec, elig_by_id, "eligible_kinds accepts both place Dictionary and place_id String")

	# 2) place_overrides grants eligibility on an otherwise ineligible place
	var ov_doc: Dictionary = game_data().file(GreatProjects.DATA_FILE).duplicate(true)
	ov_doc["place_overrides"] = {"999999": ["dan_lo"]}
	var ov_gd := _make_small_gd(ov_doc)
	ov_gd.freeze()
	var synth_db := WorldDB.new()
	var s_prov_id: String = synth_db.add("provinces", {
		"id": "v999", "kind": "settlement", "slots": 6, "river_tiles": 0, "coast": false,
		"land": {"desert": 1.0}, "elev_max": 50.0, "places": ["l_ov"], "neighbours": [], "buildings": [],
	})
	synth_db.put("places", {
		"id": "l_ov", "continent_id": 999999, "province_id": s_prov_id, "kind": "village",
		"biome": "desert", "elevation_km": 0.05, "density": 0.4, "market": false,
		"port": false, "coast": false, "river": false, "tile": [10, 10],
	})
	assert_false(GreatProjects.is_kind_eligible_by_predicate(ov_gd, synth_db, "l_ov", "dan_lo"), "synthetic desert village fails dan_lo predicate")
	assert_true(GreatProjects.eligible_kinds(ov_gd, synth_db, "l_ov").has("dan_lo"), "place_overrides grants dan_lo eligibility")

	# 3) Dedicated monument slot isolation (AC-GP-02): 6/6 full settlement & 1/1 wilderness outpost
	var slot_db := WorldDB.new()
	var full_buildings: Array = []
	for bi in range(6):
		full_buildings.append({"id": "v1_b%d" % (bi + 1), "kind": "road", "level": 1, "state": "active"})
	slot_db.put("provinces", {
		"id": "v1", "kind": "settlement", "slots": 6, "river_tiles": 10, "coast": true,
		"land": {"grassland": 1.0}, "elev_max": 100.0, "places": ["l1", "l2"], "neighbours": [],
		"buildings": full_buildings,
	})
	slot_db.put("places", {
		"id": "l1", "continent_id": 9001, "province_id": "v1", "kind": "city", "market": true,
		"biome": "grassland", "elevation_km": 0.05, "density": 1.0, "port": true, "coast": true, "river": true, "tile": [20, 20],
	})
	slot_db.put("places", {
		"id": "l2", "continent_id": 9002, "province_id": "v1", "kind": "village", "market": false,
		"biome": "grassland", "elevation_km": 0.05, "density": 0.8, "port": false, "coast": false, "river": true, "tile": [21, 20],
	})
	# Settlement at 6/6 full ordinary building slots can STILL host a Great Project
	var check_settle: Dictionary = GreatProjects.can_host_project(gd, slot_db, "l1", "thuong_hoi_quan")
	assert_true(bool(check_settle.get("ok", false)), "6/6 full settlement slots do not block dedicated monument slot: %s" % str(check_settle))

	# Wilderness at 1/1 full outpost (wild_slots = 1) can STILL host a Sanctuary (tinh_that)
	slot_db.put("provinces", {
		"id": "v2", "kind": "wilderness", "slots": 1, "river_tiles": 0, "coast": false,
		"land": {"high_mountain": 1.0}, "elev_max": 3200.0, "places": ["l3"], "neighbours": [],
		"buildings": [{"id": "v2_b1", "kind": "mine_works", "level": 1, "state": "active"}],
	})
	slot_db.put("places", {
		"id": "l3", "continent_id": 9003, "province_id": "v2", "kind": "peak", "market": false,
		"biome": "high mountain", "elevation_km": 3.2, "density": 0.9, "port": false, "coast": false, "river": false, "tile": [50, 50],
	})
	var check_wild: Dictionary = GreatProjects.can_host_project(gd, slot_db, "l3", "tinh_that")
	assert_true(bool(check_wild.get("ok", false)), "1/1 full wilderness outpost does not block dedicated monument slot: %s" % str(check_wild))

	# Occupy l1 with an active funding work order -> 2nd project at l1 rejected AND 2nd concurrent work in v1 rejected!
	slot_db.put(GreatProjects.TABLE, GreatProjects.make_record("l1", 9001, "v1", "thuong_hoi_quan", 0, {
		"standing_state": GreatProjects.STANDING_UNBUILT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"target_cost": 15000,
		"pool_lt": 500,
	}))
	var second_same_place: Dictionary = GreatProjects.can_host_project(gd, slot_db, "l1", "hai_de")
	assert_false(bool(second_same_place.get("ok", true)), "2nd project at same place rejected")
	assert_eq(str(second_same_place.get("reason", "")), "place_has_project", "refusal reason place_has_project")

	assert_true(GreatProjects.has_active_work_in_province(slot_db, "v1"), "province v1 reports active work")
	var second_in_prov: Dictionary = GreatProjects.can_host_project(gd, slot_db, "l2", "linh_dien")
	assert_false(bool(second_in_prov.get("ok", true)), "2nd concurrent active work in same province rejected")
	assert_eq(str(second_in_prov.get("reason", "")), "province_project_busy", "refusal reason province_project_busy")

	# Once l1 completes to idle, l2 in the same multi-place province may host its own project!
	var rec_l1: Dictionary = GreatProjects.place_record(slot_db, "l1")
	rec_l1["stage"] = 1
	rec_l1["standing_state"] = GreatProjects.STANDING_INTACT
	rec_l1["work_phase"] = GreatProjects.PHASE_IDLE
	rec_l1["work_mode"] = GreatProjects.MODE_NONE
	rec_l1["pool_lt"] = 0
	rec_l1["target_cost"] = 0
	assert_false(GreatProjects.has_active_work_in_province(slot_db, "v1"), "idle monument frees province active-work slot")
	var l2_now_ok: Dictionary = GreatProjects.can_host_project(gd, slot_db, "l2", "linh_dien")
	assert_true(bool(l2_now_ok.get("ok", false)), "2nd place in multi-place province allowed once 1st is idle")


# --- AC-GP-03: Year-0 curated landmarks, manifest.json parity, & zero mine output delta ---

func test_ac_gp_03_year0_landmarks_manifest_parity_and_zero_mine_change() -> void:
	var gd_on := _make_small_gd()
	gd_on.freeze()
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 7
	var wb_a := WorldBuilder.new(gd_on, TestFixtures.tree())
	var db_a: WorldDB = wb_a.generate(rng_a, "7")
	assert_true(wb_a.errors.is_empty(), "seed-7 world builds cleanly")

	# Load assets/map/places/stages/manifest.json (test-only verification of 8/8 sprite parity)
	var mf := FileAccess.open("res://assets/map/places/stages/manifest.json", FileAccess.READ)
	assert_true(mf != null, "manifest.json exists")
	var mjson := JSON.new()
	assert_eq(mjson.parse(mf.get_as_text()), OK, "manifest.json parses")
	mf.close()
	var manifest_keys: Dictionary = {}
	for entry in Array((mjson.data as Dictionary).get("stages", [])):
		if entry is Dictionary:
			var ed: Dictionary = entry as Dictionary
			manifest_keys["%d:%s:%d" % [int(ed.get("place", -1)), str(ed.get("kind", "")), int(ed.get("stage", 0))]] = str(ed.get("file", ""))

	# Verify exact 12 curated Year-0 landmarks (8 with custom painted stage sprites + 4 Great Sect named Wonders) in sorted order
	var expected_y0: Array = [
		[5, "ho_thanh_dai_tran", 4, 4, "thien_xu", true],
		[12, "dan_lo", 1, 3, "thai_chi", true],
		[21, "tang_kinh_cac", 3, 3, "nam_pho", true],
		[33, "thien_the", 3, 4, "tung_dao", true],
		[34, "hai_de", 3, 4, "thien_xu", true],
		[39, "tu_linh_dai_tran", 4, 5, "lac_ha", true],
		[47, "thuong_hoi_quan", 2, 4, "tung_dao", true],
		[181, "tinh_that", 2, 2, "", true],
		[214, "tu_linh_dai_tran", 4, 5, "bang_tam", false],
		[449, "tinh_that", 2, 2, "phuong_minh", false],
		[874, "ho_thanh_dai_tran", 3, 4, "thinh_vu", false],
		[1110, "linh_dien", 3, 3, "thuy_vi", false],
	]
	var recs: Array = GreatProjects.sorted_records(db_a)
	assert_eq(recs.size(), 12, "exact 12 Year-0 starting_projects initialized")
	for i in expected_y0.size():
		var spec: Array = expected_y0[i]
		var cid: int = int(spec[0])
		var kind: String = str(spec[1])
		var stage: int = int(spec[2])
		var max_stg: int = int(spec[3])
		var fkey: String = str(spec[4])
		var expect_stage_art: bool = bool(spec[5])
		var rec: Dictionary = recs[i]
		assert_eq(int(rec["continent_id"]), cid, "sorted index %d continent_id == %d" % [i, cid])
		assert_eq(str(rec["kind"]), kind, "cid=%d kind == %s" % [cid, kind])
		assert_eq(int(rec["stage"]), stage, "cid=%d stage == %d" % [cid, stage])
		assert_eq(GreatProjects.stage_count(gd_on, kind), max_stg, "cid=%d max_stages == %d" % [cid, max_stg])
		assert_eq(int(rec["refinement"]), 0, "cid=%d refinement == 0" % cid)
		assert_eq(str(rec["standing_state"]), GreatProjects.STANDING_INTACT, "cid=%d standing_state intact" % cid)
		assert_eq(str(rec["work_phase"]), GreatProjects.PHASE_IDLE, "cid=%d work_phase idle" % cid)
		assert_eq(str(rec["work_mode"]), GreatProjects.MODE_NONE, "cid=%d work_mode empty" % cid)
		var expected_pid: String = str(wb_a.place_ids.get(cid, ""))
		assert_eq(str(rec["place_id"]), expected_pid, "cid=%d exact place_id mapping" % cid)
		assert_eq(str(rec["id"]), expected_pid, "cid=%d table key == place_id" % cid)
		var place: Dictionary = db_a.get_record("places", expected_pid)
		assert_eq(str(rec["province_id"]), str(place.get("province_id", "")), "cid=%d exact province_id mapping" % cid)
		var expected_sid: String = str(wb_a.sect_ids.get(fkey, "")) if fkey != "" else ""
		assert_eq(str(rec["founder_sect_id"]), expected_sid, "cid=%d founder_sect_id matches '%s'" % [cid, fkey])
		if stage >= max_stg:
			assert_eq(int(rec["completed_year"]), wb_a.current_year, "cid=%d completed landmark has completed_year == start_year" % cid)
		else:
			assert_eq(int(rec["completed_year"]), 0, "cid=%d incomplete landmark has completed_year == 0" % cid)
		var mkey: String = "%d:%s:%d" % [cid, kind, stage]
		var sp_info: Dictionary = GreatProjects.stage_sprite_info(rec, place)
		if expect_stage_art:
			assert_true(manifest_keys.has(mkey), "manifest.json has painted sprite for Year-0 landmark %s" % mkey)
			assert_true(bool(sp_info.get("has_custom_stage_art", false)), "stage_sprite_info resolves custom art for %s" % mkey)
		else:
			assert_false(bool(sp_info.get("has_custom_stage_art", false)), "cid=%d uses base place sprite cleanly without fake manifest placeholder" % cid)
			assert_false(str(rec.get("custom_name_en", "")).strip_edges().is_empty(), "cid=%d carries custom_name_en" % cid)
			assert_false(str(rec.get("custom_name_vi", "")).strip_edges().is_empty(), "cid=%d carries custom_name_vi" % cid)

	# All other eligible places (e.g., 2, 145, 4) start unbuilt (no record in great_projects)
	for unbuilt_cid in [2, 145, 4]:
		var upid: String = str(wb_a.place_ids.get(int(unbuilt_cid), ""))
		assert_true(GreatProjects.place_record(db_a, upid).is_empty(), "cid=%d starts unbuilt (Stage 0)" % int(unbuilt_cid))

	# Zero Season-0 spirit-stone mine output change vs empty starting_projects baseline
	var gp_empty: Dictionary = game_data().file(GreatProjects.DATA_FILE).duplicate(true)
	gp_empty["starting_projects"] = []
	var gd_off := _make_small_gd(gp_empty)
	gd_off.freeze()
	var rng_off := RandomNumberGenerator.new()
	rng_off.seed = 7
	var wb_off := WorldBuilder.new(gd_off, TestFixtures.tree())
	var db_off: WorldDB = wb_off.generate(rng_off, "7")
	assert_eq(db_off.count(GreatProjects.TABLE), 0, "baseline with empty starting_projects has 0 landmarks")
	assert_float(_sum_linh_thach_mine_output(db_a)).is_equal_approx(_sum_linh_thach_mine_output(db_off), 0.0)


# --- AC-GP-20: 22nd table, SAVE_VERSION = 3 round-trip, legacy load, & determinism --------

func test_ac_gp_20_worlddb_22nd_table_save_v3_roundtrip_legacy_and_determinism() -> void:
	# 1) WorldDB 22nd table registration & SAVE_VERSION = 3 check
	assert_eq(WorldDB.TABLES.size(), 22, "WorldDB has 22 tables including great_projects")
	assert_eq(str(WorldDB.TABLES.get(GreatProjects.TABLE, "")), "x", "great_projects uses prefix 'x'")
	assert_eq(GameSession.SAVE_VERSION, 3, "SAVE_VERSION remains 3 (additive migration)")
	var seen_prefixes: Dictionary = {}
	for t in WorldDB.TABLES:
		var pref: String = str(WorldDB.TABLES[t])
		assert_false(seen_prefixes.has(pref), "unique prefix '%s' for '%s'" % [pref, t])
		seen_prefixes[pref] = t

	# 2) Bit-identical determinism across 2 independent fresh seed-7 builds
	var gd := _make_small_gd()
	gd.freeze()
	var r1 := RandomNumberGenerator.new()
	r1.seed = 7
	var db1: WorldDB = WorldBuilder.new(gd, TestFixtures.tree()).generate(r1, "7")
	var r2 := RandomNumberGenerator.new()
	r2.seed = 7
	var db2: WorldDB = WorldBuilder.new(gd, TestFixtures.tree()).generate(r2, "7")
	assert_eq(
		JSON.stringify(db1.to_dict()["tables"][GreatProjects.TABLE], "", true, true),
		JSON.stringify(db2.to_dict()["tables"][GreatProjects.TABLE], "", true, true),
		"two fresh seed-7 builds produce bit-identical great_projects tables"
	)

	# 3) Full GameSession + SaveStore round-trip with mutated great_projects record & player gp_st_* fields
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, TestFixtures.tree())
	sess.ratings_background = false
	sess.new_game(7, {"mode": "roll", "name": "Hàn Thử", "gender": "male", "origin": "tan_tu"})
	sess.pending_event = {}

	var y0_recs: Array = GreatProjects.sorted_records(sess.db)
	assert_eq(y0_recs.size(), 12, "new_game session carries 12 Year-0 landmarks")
	var target_rec: Dictionary = y0_recs[5]   # cid 39 tu_linh_dai_tran 4/5
	var target_pid: String = str(target_rec["place_id"])
	target_rec["work_phase"] = GreatProjects.PHASE_FUNDING
	target_rec["work_mode"] = GreatProjects.MODE_STAGE
	target_rec["target_cost"] = 702768
	target_rec["pool_lt"] = 25000
	target_rec["player_pledged_stage"] = 10000
	target_rec["patron_ids"][sess.player.id] = true
	target_rec["pledges_total"][sess.player.id] = 10000
	sess.db.put(GreatProjects.TABLE, target_rec)

	sess.player.gp_st_season = 4801
	sess.player.gp_st_raw_used = {"s1": 7, "s2": 3}
	sess.sync_player()

	var pre_gp_table: Dictionary = sess.db.to_dict()["tables"][GreatProjects.TABLE]
	var save_dir: String = _make_tmp_dir("saves")
	var store := SaveStore.new(save_dir)
	var snap: Dictionary = sess.to_dict()
	assert_eq(int(snap["version"]), 3, "serialized save stays at SAVE_VERSION = 3")
	assert_eq(store.write("gp_slot", snap), OK, "SaveStore.write succeeds")
	var raw_loaded: Variant = store.read("gp_slot")
	assert_true(raw_loaded is Dictionary, "SaveStore.read returns Dictionary")

	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var sess2 := GameSession.new(gd, llm2, TestFixtures.tree())
	sess2.ratings_background = false
	var load_res: Dictionary = sess2.load_dict(raw_loaded)
	assert_true(bool(load_res.get("ok", false)), "GameSession.load_dict succeeds: %s" % str(load_res))

	var post_gp_table: Dictionary = sess2.db.to_dict()["tables"][GreatProjects.TABLE]
	assert_true(_json_norm_eq(pre_gp_table, post_gp_table), "great_projects table survives SaveStore round-trip deep-equal")

	# Explicitly verify integer fields cast back to exact TYPE_INT after JSON float parsing (ADR-0011)
	var loaded_rec: Dictionary = GreatProjects.place_record(sess2.db, target_pid)
	assert_eq(typeof(loaded_rec["continent_id"]), TYPE_INT, "continent_id cast back to int")
	assert_eq(typeof(loaded_rec["stage"]), TYPE_INT, "stage cast back to int")
	assert_eq(typeof(loaded_rec["refinement"]), TYPE_INT, "refinement cast back to int")
	assert_eq(typeof(loaded_rec["target_cost"]), TYPE_INT, "target_cost cast back to int")
	assert_eq(typeof(loaded_rec["pool_lt"]), TYPE_INT, "pool_lt cast back to int")
	assert_eq(typeof(loaded_rec["player_pledged_stage"]), TYPE_INT, "player_pledged_stage cast back to int")
	assert_eq(int(loaded_rec["pool_lt"]), 25000, "pool_lt value preserved")
	assert_true(bool(Dictionary(loaded_rec["patron_ids"]).get(sess2.player.id, false)), "latched patron_ids preserved")
	assert_eq(typeof(Dictionary(loaded_rec["pledges_total"])[sess2.player.id]), TYPE_INT, "pledges_total value cast back to int")
	assert_eq(int(Dictionary(loaded_rec["pledges_total"])[sess2.player.id]), 10000, "pledges_total value preserved")

	# Verify player gp_st_season & gp_st_raw_used preserved as exact ints on Character & WorldDB people
	assert_eq(sess2.player.gp_st_season, 4801, "player.gp_st_season preserved")
	assert_eq(typeof(sess2.player.gp_st_raw_used["s1"]), TYPE_INT, "player.gp_st_raw_used['s1'] cast back to int")
	assert_eq(int(sess2.player.gp_st_raw_used["s1"]), 7, "player.gp_st_raw_used['s1'] == 7")
	assert_eq(int(sess2.player.gp_st_raw_used["s2"]), 3, "player.gp_st_raw_used['s2'] == 3")
	var p_rec2: Dictionary = sess2.db.get_record("people", sess2.player.id)
	assert_eq(typeof(p_rec2["gp_st_season"]), TYPE_INT, "WorldDB people gp_st_season is int")
	assert_eq(int(p_rec2["gp_st_season"]), 4801)

	# 4) Legacy pre-D1 21-table SAVE_VERSION = 3 save (lacking "great_projects" and player gp_st_* fields)
	var legacy_doc: Dictionary = (raw_loaded as Dictionary).duplicate(true)
	(legacy_doc["db"]["tables"] as Dictionary).erase(GreatProjects.TABLE)
	(legacy_doc["db"]["next_id"] as Dictionary).erase(GreatProjects.TABLE)
	var legacy_pid: String = str(legacy_doc["player_id"])
	var legacy_prec: Dictionary = legacy_doc["db"]["tables"]["people"][legacy_pid]
	legacy_prec.erase("gp_st_season")
	legacy_prec.erase("gp_st_raw_used")

	# Direct WorldDB.from_dict() handles missing 22nd table & missing player gp_st_* additively
	var legacy_db := WorldDB.from_dict(legacy_doc["db"] as Dictionary)
	assert_eq(legacy_db.count(GreatProjects.TABLE), 0, "legacy WorldDB loads with empty great_projects table")
	var leg_p_in_db: Dictionary = legacy_db.get_record("people", legacy_pid)
	assert_eq(int(leg_p_in_db.get("gp_st_season", -99)), -1, "legacy WorldDB living player defaults gp_st_season = -1")
	assert_eq(Dictionary(leg_p_in_db.get("gp_st_raw_used", {"x": 1})), {}, "legacy WorldDB living player defaults gp_st_raw_used = {}")

	# Full GameSession.load_dict() handles legacy 21-table save cleanly with zero errors
	var llm3 := LlmService.new(gd)
	llm3.enabled = false
	var sess3 := GameSession.new(gd, llm3, TestFixtures.tree())
	sess3.ratings_background = false
	var leg_res: Dictionary = sess3.load_dict(legacy_doc)
	assert_true(bool(leg_res.get("ok", false)), "legacy 21-table SAVE_VERSION = 3 loads cleanly: %s" % str(leg_res))
	assert_eq(sess3.db.count(GreatProjects.TABLE), 0, "legacy session great_projects starts empty")
	assert_eq(sess3.player.gp_st_season, -1, "legacy player gp_st_season defaults to -1")
	assert_eq(sess3.player.gp_st_raw_used, {}, "legacy player gp_st_raw_used defaults to {}")
