extends DaoTestSuite
## Wave A Lane A4 (Codex GP18, Q3):
## 1. Cumulative season patronage standing: 2x500 LT == 1x1000 LT (including across SaveStore reload),
##    and multi-pledge batches match single-pledge totals up to the seasonal cap.
## 2. Dead Rule 29 "founded minor sect seat" copy stripped from GreatProjectsSim.commission_own_ground.

const _TMP_ROOT := "user://tmp_gp_patron_cum_test"

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var p: String = ProjectSettings.globalize_path(
		"%s_%d_%d_%d_%s" % [_TMP_ROOT, OS.get_process_id(), get_instance_id(), _seq, tag]
	)
	DirAccess.make_dir_recursive_absolute(p)
	_tmp_dirs.append(p)
	return p


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for fname in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(fname))
	DirAccess.remove_absolute(dir_path)


func _setup_funding_session(seed_val: int) -> Dictionary:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, TestFixtures.tree())
	sess.ratings_background = false
	sess.new_game(seed_val, {"name": "Mạnh Thường", "origin": "tan_tu", "mode": "roll"})
	var recs: Array = GreatProjects.sorted_records(sess.db)
	var rec: Dictionary = {}
	var holder: String = ""
	var pid: String = ""
	for raw_r in recs:
		var r: Dictionary = raw_r as Dictionary
		var pl: Dictionary = sess.db.get_record("places", str(r.get("place_id", "")))
		var prov: Dictionary = sess.db.get_record("provinces", str(pl.get("province_id", "")))
		var h: String = GreatProjects.gp_holder(sess.db, pl, prov, r)
		if GreatProjects.holder_kind(h) == "sect":
			rec = r
			holder = h
			pid = str(r["place_id"])
			break
	assert_true(holder != "", "found sect-held Great Project")
	rec["work_phase"] = GreatProjects.PHASE_FUNDING
	rec["work_mode"] = GreatProjects.MODE_STAGE
	rec["target_cost"] = 50000
	rec["pool_lt"] = 0
	rec["player_pledged_stage"] = 0
	sess.db.put(GreatProjects.TABLE, rec)
	sess.player.sect_id = ""
	sess.player.linh_thach = 50000
	var sm := SectMembers.new(gd, sess.db)
	sm.record(holder, sess.player.id)["standing"] = 20.0
	sess.sync_player()
	return {"gd": gd, "sess": sess, "pid": pid, "holder": holder}


func test_cumulative_patronage_two_500_equals_one_1000_across_save_reload() -> void:
	# Session A: 1 x 1000 LT
	var a: Dictionary = _setup_funding_session(8811)
	var sess_a: GameSession = a.sess
	var r_one: Dictionary = sess_a.pledge_great_project(str(a.pid), 1000)
	assert_true(bool(r_one.ok), "1x1000 pledge succeeds: %s" % str(r_one))
	var st_one: float = SectMembers.new(a.gd, sess_a.db).standing(str(a.holder), sess_a.player.id)
	assert_near(st_one, 20.8, 1e-6, "1x1000 at St=20 awards +0.8 standing")
	sess_a.shutdown()

	# Session B: 500 LT -> save/reload -> 500 LT in the same season
	var b: Dictionary = _setup_funding_session(8811)
	var sess_b: GameSession = b.sess
	var r_half1: Dictionary = sess_b.pledge_great_project(str(b.pid), 500)
	assert_true(bool(r_half1.ok), "first 500 LT pledge succeeds")
	assert_near(float(r_half1.st_gain), 0.0, 1e-6, "500 LT alone is below first 1000 LT threshold")

	var tmp_dir: String = _make_tmp_dir("cum_500")
	var store := SaveStore.new(tmp_dir)
	assert_eq(store.write("slot_cum", sess_b.to_dict()), OK, "save succeeded")
	sess_b.shutdown()

	var llm2 := LlmService.new(b.gd)
	llm2.enabled = false
	var sess_b2 := GameSession.new(b.gd, llm2, TestFixtures.tree())
	sess_b2.ratings_background = false
	assert_true(bool(sess_b2.load_dict(store.read("slot_cum")).ok), "reload succeeded")

	var r_half2: Dictionary = sess_b2.pledge_great_project(str(b.pid), 500)
	assert_true(bool(r_half2.ok), "second 500 LT pledge after reload succeeds")
	var st_two: float = SectMembers.new(b.gd, sess_b2.db).standing(str(b.holder), sess_b2.player.id)
	assert_near(st_two, st_one, 1e-6, "2x500 LT across save/reload equals 1x1000 LT exactly (%.6f vs %.6f)" % [st_two, st_one])
	assert_eq(int(sess_b2.player.gp_st_raw_used.get(str(b.holder), 0)), 1, "gp_st_raw_used == 1")

	# Additional pledges accumulate to the 10-point seasonal cap identically to a single 10,000 LT pledge
	for _i in 9:
		var r_more: Dictionary = sess_b2.pledge_great_project(str(b.pid), 1000)
		assert_true(bool(r_more.ok))
	var st_cap: float = SectMembers.new(b.gd, sess_b2.db).standing(str(b.holder), sess_b2.player.id)
	assert_near(st_cap, 28.0, 1e-6, "cumulative 10,000 LT in chunks yields exact same 28.0 standing as 1x10,000 LT")
	assert_eq(int(sess_b2.player.gp_st_raw_used.get(str(b.holder), 0)), 10)
	# Next pledge in same season awards 0 standing (capped)
	var r_over: Dictionary = sess_b2.pledge_great_project(str(b.pid), 2000)
	assert_true(bool(r_over.ok))
	assert_near(float(r_over.st_gain), 0.0, 1e-6, "capped at 10 raw pts per season")

	# Next season resets the cumulative patronage counter cleanly
	var next_s: int = sess_b2.season_index() + 1
	var r_next_s: Dictionary = GreatProjects.pledge_player(b.gd, sess_b2.db, sess_b2.player, str(b.pid), 500, next_s)
	assert_true(bool(r_next_s.ok))
	assert_near(float(r_next_s.st_gain), 0.0, 1e-6)
	var r_next_s2: Dictionary = GreatProjects.pledge_player(b.gd, sess_b2.db, sess_b2.player, str(b.pid), 500, next_s)
	assert_true(bool(r_next_s2.ok))
	assert_true(float(r_next_s2.st_gain) > 0.0, "new season awards standing after 500+500 LT")
	sess_b2.shutdown()


func test_commission_own_ground_strips_dead_founded_minor_sect_seat_copy() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "p_home", "name": "Động Phủ", "region_id": "r1", "density": 1.0, "qi": {}})
	var c: Character = TestFixtures.character({"moc": 50}, 50, 1, 0)
	c.id = "p1"
	c.home_id = ""
	c.location_id = "p_home"
	var r_no_home: Dictionary = GreatProjects.commission_own_ground(gd, db, c, "tinh_that")
	assert_false(bool(r_no_home.ok))
	assert_false(str(r_no_home.lines).to_lower().contains("founded"), "no dead founded sect seat copy: %s" % str(r_no_home.lines))

	c.home_id = "p_home"
	var r_low: Dictionary = GreatProjects.commission_own_ground(gd, db, c, "tinh_that")
	assert_false(bool(r_low.ok))
	assert_eq(str(r_low.reason), "abode_requirements_not_met")
	assert_false(str(r_low.lines).to_lower().contains("founded minor sect seat"), "dead founded minor sect seat copy stripped: %s" % str(r_low.lines))
