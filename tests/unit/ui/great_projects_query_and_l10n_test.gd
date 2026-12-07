extends DaoTestSuite
## Story 004 (d1-great-projects): Great Projects pure-peek GameQuery DTO projections,
## canonical en.po / vi.po Loc catalogs (AC-GP-25), Chronicle hot-switch, and audio_config.json cues.
## Covers TR-session-001, TR-l10n-001, TR-ui-001, TR-modifiers-001, TR-config-001, UX B3/R3/R6/A3.

static var _cached_gd: GameData = null


static func _small_gd() -> GameData:
	if _cached_gd != null:
		return _cached_gd
	var base: GameData = GameData.load_from("res://assets/data")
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
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_cached_gd = gd
	return _cached_gd


func _session(seed_val: int = 4904) -> GameSession:
	return TestFixtures.cached_session(
		seed_val,
		{"mode": "roll", "name": "Hàn Lập Thử", "gender": "male", "origin": "tan_tu"},
		_small_gd()
	)


static func _state_json(s: GameSession) -> String:
	return JSON.stringify(s.to_dict(), "", false, true)


static func _place_by_cid(db: WorldDB, cid: int) -> Dictionary:
	for p_v in db.all("places"):
		if p_v is Dictionary and int((p_v as Dictionary).get("continent_id", -1)) == cid:
			return p_v as Dictionary
	return {}


static func _setup_abode_home(s: GameSession, place: Dictionary, grade: int, density: float, is_abode: bool = true) -> void:
	var pid: String = str(place.get("id", ""))
	place["density"] = density
	var qi: Dictionary = Dictionary(place.get("qi", {})).duplicate(true)
	if not qi.has("shares"):
		qi["shares"] = {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0}
	qi["land_density"] = density
	if is_abode:
		qi["abode"] = {
			"owner": s.player.id,
			"grade": grade,
			"state": "open",
			"order": [],
			"dormant": [],
			"unpaid": 0,
			"pending": 0,
		}
		qi.erase("residences")
	else:
		qi.erase("abode")
		qi["residences"] = {
			s.player.id: {
				"grade": grade,
				"own": false,
				"origin": false,
				"rent": 10,
				"order": [],
				"dormant": [],
			}
		}
	place["qi"] = qi
	s.db.put("places", place)
	s.player.home_id = pid
	s.player.location_id = pid
	s.sync_player()


func test_pure_peek_invariance_deep_copy_and_33_key_dto_parity() -> void:
	var s := _session(4904)
	# Ensure Place 39 (Tu Dien Thanh, Year-0 tu_linh_dai_tran Stage 4/5) is funding Stage 5.
	var p39: Dictionary = _place_by_cid(s.db, 39)
	assert_false(p39.is_empty(), "Year-0 continent_id 39 place exists")
	var pid39: String = str(p39["id"])
	var vid39: String = str(p39.get("province_id", ""))
	var rec39: Dictionary = GreatProjects.place_record(s.db, pid39)
	assert_false(rec39.is_empty(), "Year-0 landmark record at Place 39 exists")
	rec39["work_phase"] = GreatProjects.PHASE_FUNDING
	rec39["work_mode"] = GreatProjects.MODE_STAGE
	rec39["target_cost"] = 702768
	rec39["pool_lt"] = 120000
	s.db.put(GreatProjects.TABLE, rec39)

	# Also create a Phase-2 player own-ground monument at a peak place (continent_id 181 or synthetic peak).
	var p_home: Dictionary = _place_by_cid(s.db, 181)
	assert_false(p_home.is_empty(), "Place 181 exists")
	var home_pid: String = str(p_home["id"])
	var home_vid: String = str(p_home.get("province_id", ""))
	_setup_abode_home(s, p_home, 4, 1.80, true)
	var own_rec: Dictionary = GreatProjects.place_record(s.db, home_pid)
	own_rec["owner_player_id"] = s.player.id
	own_rec["founder_sect_id"] = ""
	own_rec["stage"] = 1
	own_rec["standing_state"] = GreatProjects.STANDING_INTACT
	own_rec["work_phase"] = GreatProjects.PHASE_FUNDING
	own_rec["work_mode"] = GreatProjects.MODE_STAGE
	own_rec["target_cost"] = 22000
	own_rec["pool_lt"] = 5000
	s.db.put(GreatProjects.TABLE, own_rec)
	s.player.linh_thach = 50000
	s.sync_player()

	var before_state: String = _state_json(s)
	var before_rng: int = s.rng.state

	var prov_list: Array[Dictionary] = GameQuery.province_great_projects(s, vid39)
	var home_prov_list: Array[Dictionary] = GameQuery.province_great_projects(s, home_vid)
	var acc_39: Dictionary = GameQuery.great_project_access(s, pid39)
	var ab_gp: Dictionary = GameQuery.abode_great_project(s)
	var map_list: Array[Dictionary] = GameQuery.map_great_projects(s)
	var ab_view: Dictionary = GameQuery.abode(s)

	assert_eq(_state_json(s), before_state, "All 4 GameQuery GP methods + abode() leave session.to_dict() byte-identical")
	assert_eq(s.rng.state, before_rng, "All 4 GameQuery GP methods leave session.rng.state unchanged")
	assert_true(ab_view.has("has_home"), "GameQuery.abode() returned valid dictionary")

	# Verify Place 39 DTO content & custom stage art from manifest.json
	var dto39: Dictionary = {}
	for row in prov_list:
		if str(row.get("place_id", "")) == pid39:
			dto39 = row
			break
	assert_false(dto39.is_empty(), "Place 39 returned in province_great_projects(vid39)")
	assert_eq(str(dto39["kind"]), "tu_linh_dai_tran")
	assert_eq(int(dto39["stage"]), 4)
	assert_eq(int(dto39["max_stages"]), 5)
	assert_eq(str(dto39["standing_state"]), "intact")
	assert_eq(str(dto39["work_phase"]), "funding")
	assert_eq(str(dto39["stage_sprite_key"]), "tu_linh_dai_tran_39_4.png", "Manifest resolves exact Year-0 stage 4 sprite")
	assert_true(bool(dto39["has_custom_stage_art"]), "Year-0 landmark has custom stage art")
	assert_false(bool(dto39["far_map_emblem_active"]), "Stage 4/5 has far_map_emblem_active == false")
	assert_true(Dictionary(dto39["upkeep_breakdown"]).has("steps"), "upkeep_breakdown uses structured Breakdown.to_dict().steps")
	assert_true(Dictionary(dto39["perk_breakdown"]).has("steps"), "perk_breakdown uses structured Breakdown.to_dict().steps")
	assert_true(Array(dto39["lever_breakdowns"]).size() >= 1, "lever_breakdowns populated")

	# Verify exact shared DTO key parity between province_great_projects and abode_great_project.record (UX R6)
	var home_prov_dto: Dictionary = {}
	for row in home_prov_list:
		if str(row.get("place_id", "")) == home_pid:
			home_prov_dto = row
			break
	assert_false(home_prov_dto.is_empty(), "Own-ground monument appears in province_great_projects")
	var ab_rec_dto: Dictionary = ab_gp.get("record", {}) as Dictionary
	assert_false(ab_rec_dto.is_empty(), "abode_great_project.record populated")

	var prov_keys: Array = home_prov_dto.keys()
	var ab_keys: Array = ab_rec_dto.keys()
	prov_keys.sort()
	ab_keys.sort()
	assert_eq(prov_keys, ab_keys, "province_great_projects entry and abode_great_project.record share 100% identical unified DTO keys")
	assert_true(prov_keys.size() >= 33, "Unified DTO carries >= 33 canonical keys (got %d)" % prov_keys.size())

	# UX B2 Option A read-only parity: holder_kind == "player" sets can_pledge = false / can_start_work = false in ProvinceWindow
	assert_eq(str(home_prov_dto["holder_kind"]), "player")
	assert_false(bool(home_prov_dto["can_pledge"]), "ProvinceWindow disables can_pledge for holder_kind == player (UX B2 Option A)")
	assert_false(bool(home_prov_dto["can_start_work"]), "ProvinceWindow disables can_start_work for holder_kind == player (UX B2 Option A)")
	assert_true(bool(ab_rec_dto["can_pledge"]), "AbodeScreen enables can_pledge when player is at home with stones")

	# Deep-copy mutation safety: mutate returned DTOs in place and assert WorldDB is untouched
	dto39["pool_lt"] = 9999999
	(dto39["upkeep_breakdown"] as Dictionary)["steps"] = []
	ab_rec_dto["stage"] = 99
	acc_39["access_fee"] = 88888
	if not map_list.is_empty():
		map_list[0]["stage"] = 77
	assert_eq(int(GreatProjects.place_record(s.db, pid39)["pool_lt"]), 120000, "Mutating province_great_projects DTO never touches WorldDB")
	assert_eq(int(GreatProjects.place_record(s.db, home_pid)["stage"]), 1, "Mutating abode_great_project.record never touches WorldDB")
	assert_eq(_state_json(s), before_state, "Session state remains byte-identical after mutating all returned DTOs")
	s.shutdown()


func test_map_great_projects_sparse_and_map_knowledge_filter() -> void:
	var s := _session(4905)
	var all_known: Array[Dictionary] = GameQuery.map_great_projects(s)
	assert_true(all_known.size() >= 1, "Year-0 known landmarks returned by map_great_projects")

	# Verify completed intact Year-0 landmarks (continent_id 5, 21, 181) set far_map_emblem_active == true,
	# while incomplete Stage 4/5 (continent_id 39) sets far_map_emblem_active == false.
	var by_cid: Dictionary = {}
	for row in all_known:
		by_cid[int(row["continent_id"])] = row
	if by_cid.has(5):
		assert_true(bool(by_cid[5]["far_map_emblem_active"]), "Completed intact cid 5 shows far-map emblem")
		assert_eq(str(by_cid[5]["stage_sprite_key"]), "ho_thanh_dai_tran_5_4.png")
		assert_true(bool(by_cid[5]["has_custom_stage_art"]))
	if by_cid.has(39):
		assert_false(bool(by_cid[39]["far_map_emblem_active"]), "Stage 4/5 cid 39 hides far-map emblem")

	# Remove cid 5 from MapKnowledge.places -> must be excluded immediately!
	var p5: Dictionary = _place_by_cid(s.db, 5)
	var pid5: String = str(p5["id"])
	s.knowledge.places.erase(pid5)
	var filtered: Array[Dictionary] = GameQuery.map_great_projects(s)
	for row in filtered:
		assert_true(str(row["place_id"]) != pid5, "Unknown place (knows_place == false) excluded from map_great_projects")
	s.shutdown()


func test_great_project_access_all_7_f5_statuses_and_auto_pause() -> void:
	var s := _session(4906)
	# Use Place 39 (sect-held tu_linh_dai_tran) bumped to Stage 5/5 Intact, and Place 181 (unheld tinh_that Stage 2/2).
	var p39: Dictionary = _place_by_cid(s.db, 39)
	var pid39: String = str(p39["id"])
	var rec39: Dictionary = GreatProjects.place_record(s.db, pid39)
	rec39["stage"] = 5
	rec39["refinement"] = 1
	rec39["standing_state"] = GreatProjects.STANDING_INTACT
	rec39["patron_ids"] = {}
	s.db.put(GreatProjects.TABLE, rec39)

	var prov39: Dictionary = s.db.peek_record(Provinces.TABLE, str(p39.get("province_id", "")))
	var holder_sect_id: String = GreatProjects.gp_holder(s.db, p39, prov39, rec39)
	assert_eq(GreatProjects.holder_kind(holder_sect_id), "sect")
	var sect: Dictionary = s.db.get_record("sects", holder_sect_id)
	s.player.realm_index = 2  # Core Formation -> realm_fee_scale = 30
	s.player.linh_thach = 5000
	s.player.home_id = pid39
	s.player.location_id = pid39

	# 1. Free — Unheld (Place 181)
	var p181: Dictionary = _place_by_cid(s.db, 181)
	var acc_unheld: Dictionary = GameQuery.great_project_access(s, str(p181["id"]))
	assert_eq(str(acc_unheld["access_status"]), "free_unheld", "Unheld completed Sanctuary is free_unheld")
	assert_eq(int(acc_unheld["access_fee"]), 0)

	# 2. Free — Member
	s.player.sect_id = holder_sect_id
	s.sect_members.record(holder_sect_id, s.player.id)["standing"] = 0.0
	var acc_member: Dictionary = GameQuery.great_project_access(s, pid39)
	assert_eq(str(acc_member["access_status"]), "free_member", "Holder sect member gets free_member")
	assert_eq(int(acc_member["access_fee"]), 0)

	# Non-member outsider setup
	s.player.sect_id = ""
	# 3. Outsider Fee (O = 2, St = 0 -> 15 * 30 * 1.5 * 1.0 = 675 LT)
	var dials: Dictionary = Dictionary(sect.get("dials", {})).duplicate(true)
	dials["openness"] = 2
	sect["dials"] = dials
	s.db.put("sects", sect)
	s.sect_members.record(holder_sect_id, s.player.id)["standing"] = 0.0
	var acc_out: Dictionary = GameQuery.great_project_access(s, pid39)
	assert_eq(str(acc_out["access_status"]), "outsider_fee", "O=2 St=0 non-member gets outsider_fee")
	assert_eq(int(acc_out["access_fee"]), 675, "Exact F5 fee = 15 * 30 * 1.5 = 675 LT")
	assert_true(Array(Dictionary(acc_out["fee_breakdown"]).get("steps", [])).size() >= 3, "fee_breakdown has structured steps")
	assert_true(bool(acc_out["can_toggle"]), "Continuous yearly_array pass is toggleable when present & solvent")

	# 4. Free — Honored (O = 2, St = 75)
	s.sect_members.record(holder_sect_id, s.player.id)["standing"] = 75.0
	var acc_hon: Dictionary = GameQuery.great_project_access(s, pid39)
	assert_eq(str(acc_hon["access_status"]), "free_honored", "St >= 75 at O >= 1 gets free_honored")
	assert_eq(int(acc_hon["access_fee"]), 0)

	# 5. Refused — Closed (O = 0, non-Patron)
	dials["openness"] = 0
	sect["dials"] = dials
	s.db.put("sects", sect)
	s.sect_members.record(holder_sect_id, s.player.id)["standing"] = 10.0
	var acc_closed: Dictionary = GameQuery.great_project_access(s, pid39)
	assert_eq(str(acc_closed["access_status"]), "refused_closed", "O = 0 non-Patron gets refused_closed")
	assert_false(bool(acc_closed["can_toggle"]))
	assert_eq(str(acc_closed["toggle_refusal_reason"]), "gp.refusal.sect_closed")

	# 6. Free — Patron (bypasses O == 0 Closed!)
	rec39["patron_ids"][s.player.id] = true
	s.db.put(GreatProjects.TABLE, rec39)
	var acc_pat: Dictionary = GameQuery.great_project_access(s, pid39)
	assert_eq(str(acc_pat["access_status"]), "free_patron", "Latched Patron bypasses Closed Openness (O = 0)")
	assert_eq(int(acc_pat["access_fee"]), 0)

	# 7. Refused — Hostile / War (St <= -30 overrides latched Patron!)
	s.sect_members.record(holder_sect_id, s.player.id)["standing"] = -30.0
	var acc_hos: Dictionary = GameQuery.great_project_access(s, pid39)
	assert_eq(str(acc_hos["access_status"]), "refused_hostile", "Hostile St <= -30 overrides Patron")
	assert_eq(str(acc_hos["toggle_refusal_reason"]), "gp.refusal.hostile_or_war")

	# Auto-pause state detection when pass toggle is set while hostile
	s.player.gp_access_toggles[pid39] = s.season_index()
	var acc_paused: Dictionary = GameQuery.great_project_access(s, pid39)
	assert_true(bool(acc_paused["pass_enabled"]))
	assert_true(bool(acc_paused["auto_paused"]), "auto_paused flags active pass blocked by hostility")
	assert_eq(str(acc_paused["auto_pause_reason"]), "gp.refusal.hostile_or_war")
	s.shutdown()


func test_abode_great_project_states_grade_drop_away_and_tu_linh_cut() -> void:
	var s := _session(4907)
	var p181: Dictionary = _place_by_cid(s.db, 181)
	var pid181: String = str(p181["id"])
	# Remove starting record at 181 temporarily so we test Locked -> Unlocked -> Active lifecycle cleanly.
	s.db.remove(GreatProjects.TABLE, pid181)
	s.player.linh_can.elements["tho"] = 75.0  # tho_cut = 75 * 0.004 = 0.30

	# State 1A: Residence -> locked_residence
	_setup_abode_home(s, p181, 3, 1.20, false)
	var v_res: Dictionary = GameQuery.abode_great_project(s)
	assert_true(bool(v_res["ok"]))
	assert_eq(str(v_res["home_kind"]), "residence")
	assert_false(bool(v_res["unlocked"]))
	assert_eq(str(v_res["lock_reason_key"]), "ui.abode.monument.locked_residence")

	# State 1B: Grade-3 Abode with low density -> grade_or_density_low (UX A3)
	_setup_abode_home(s, p181, 3, 1.10, true)
	var v_g3: Dictionary = GameQuery.abode_great_project(s)
	assert_eq(str(v_g3["home_kind"]), "abode")
	assert_false(bool(v_g3["unlocked"]))
	assert_eq(str(v_g3["lock_reason_key"]), "gp.refusal.grade_or_density_low")
	assert_false(bool((v_g3["req"] as Dictionary)["grade_ok"]))

	# State 2: Grade-4 Abode with density >= 1.5 -> unlocked, free_lvl = 6, Earth tho_cut = 0.30
	_setup_abode_home(s, p181, 4, 1.75, true)
	var v_g4: Dictionary = GameQuery.abode_great_project(s)
	assert_true(bool(v_g4["unlocked"]), "Grade 4 + density >= 1.5 unlocks Phase-2 own-ground slot")
	assert_eq(int(v_g4["free_lvl"]), 6, "free_lvl = g + 2 = 6")
	assert_eq(str(v_g4["free_lvl_source"]), "abode_grade")
	assert_near(float(v_g4["tho_cut"]), 0.30, 1e-6, "Earth purity 75 gives 30% upkeep cut")
	assert_true(Array(v_g4["candidate_kinds"]).size() >= 1, "Peak place has eligible candidate kinds (tinh_that)")
	assert_true(v_g4["record"] == null, "Unbuilt own-ground monument has record == null")

	# State 3 + Grade-Drop Parity + Away lock
	var own_r: Dictionary = GreatProjects.make_record(pid181, 181, str(p181.get("province_id", "")), "tinh_that", 1, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"target_cost": 22000,
		"pool_lt": 2000,
		"owner_player_id": s.player.id,
	})
	s.db.put(GreatProjects.TABLE, own_r)
	# Drop grade from 4 -> 3 while Stage 1 stands!
	_setup_abode_home(s, p181, 3, 1.75, true)
	var v_drop: Dictionary = GameQuery.abode_great_project(s)
	assert_true(bool(v_drop["grade_drop_parity_active"]), "Grade-drop parity active when standing monument exists below Grade 4")
	assert_eq(int(v_drop["free_lvl"]), 5, "Future stages price at current free_lvl = g + 2 = 5")

	# Move player Away from home
	var p39: Dictionary = _place_by_cid(s.db, 39)
	s.player.location_id = str(p39["id"])
	var v_away: Dictionary = GameQuery.abode_great_project(s)
	assert_true(bool(v_away["away_locked"]))
	assert_false(bool(v_away["here"]))
	var rec_away: Dictionary = v_away["record"] as Dictionary
	assert_false(bool(rec_away["can_pledge"]), "Away lock disables own-ground pledging")
	assert_eq(str(rec_away["pledge_refusal_reason"]), "gp.refusal.away")

	# Tụ Linh Trận Layer-1 yearly upkeep cut inside GameQuery.abode(s) at completed tu_linh_dai_tran (R = 1 -> x 1/1.4)
	var pid39: String = str(p39["id"])
	var rec39: Dictionary = GreatProjects.place_record(s.db, pid39)
	rec39["stage"] = 5
	rec39["refinement"] = 1
	rec39["standing_state"] = GreatProjects.STANDING_INTACT
	rec39["patron_ids"][s.player.id] = true
	s.db.put(GreatProjects.TABLE, rec39)
	_setup_abode_home(s, p39, 4, 1.80, true)
	var qi39: Dictionary = Dictionary(p39["qi"]).duplicate(true)
	(qi39["abode"] as Dictionary)["order"] = ["f:tu_linh"]
	p39["qi"] = qi39
	s.db.put("places", p39)
	s.player.formations["tu_linh"] = 3
	s.sync_player()

	var abode_v: Dictionary = GameQuery.abode(s)
	var tl_row: Dictionary = {}
	for w in Array(abode_v.get("works", [])):
		if w is Dictionary and str((w as Dictionary).get("id", "")) == "tu_linh":
			tl_row = w as Dictionary
			break
	assert_false(tl_row.is_empty(), "Tụ Linh Trận row present in GameQuery.abode(s).works")
	var cut: Dictionary = tl_row.get("gp_upkeep_cut", {}) as Dictionary
	assert_false(cut.is_empty(), "gp_upkeep_cut populated on Tụ Linh Trận at completed Tụ Linh Đại Trận")
	assert_true(bool(cut["active"]), "Patron has active Tụ Linh Trận upkeep cut")
	assert_near(float(cut["multiplier"]), 1.0 / 1.4, 1e-6, "R=1 multiplier == 1/(1 + 0.20*2) = 0.7143")
	assert_true(Array(cut.get("breakdown_steps", [])).size() >= 2, "gp_upkeep_cut carries structured Breakdown.to_dict().steps")
	s.shutdown()


func test_refusal_loc_key_mapping_and_full_en_vi_loc_hotswitch_ac_gp_25() -> void:
	# Explicit UX A3 mapping check
	assert_eq(GreatProjects.refusal_loc_key("abode_requirements_not_met"), "gp.refusal.grade_or_density_low")
	assert_eq(GreatProjects.refusal_loc_key("below_min_pledge"), "gp.refusal.below_min_pledge")
	assert_eq(GreatProjects.refusal_loc_key("exceeds_remaining"), "gp.refusal.exceeds_remaining")
	assert_eq(GreatProjects.refusal_loc_key("insufficient_stones"), "gp.refusal.insufficient_stones")
	assert_eq(GreatProjects.refusal_loc_key("hostile_or_war"), "gp.refusal.hostile_or_war")
	assert_eq(GreatProjects.refusal_loc_key("sect_closed"), "gp.refusal.sect_closed")
	assert_eq(GreatProjects.refusal_loc_key("province_project_busy"), "gp.refusal.province_project_busy")
	assert_eq(GreatProjects.refusal_loc_key("look_only_lock"), "gp.refusal.look_only_lock")
	assert_eq(GreatProjects.refusal_loc_key("away"), "gp.refusal.away")
	assert_eq(GreatProjects.refusal_loc_key("ineligible_terrain"), "gp.refusal.ineligible_terrain")

	var gd: GameData = _small_gd()
	var loc := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)

	# Build the full canonical key list (all 10 kinds, 35 stages, states, work, maintenance, access, refusals, levers, history, screen chrome)
	var keys: Array[String] = []
	for k in GreatProjects.CANONICAL_KINDS:
		keys.append("gp.kind.%s.name" % k)
		keys.append("gp.kind.%s.name_han" % k)
		keys.append("gp.kind.%s.perk_name" % k)
		keys.append("gp.kind.%s.perk_desc" % k)
		keys.append("gp.kind.%s.lever_summary" % k)
		var n_k: int = GreatProjects.stage_count(gd, k)
		for stg in range(1, n_k + 1):
			keys.append("gp.kind.%s.stage.%d" % [k, stg])

	for st in ["unbuilt", "intact", "unpaid", "damaged"]:
		keys.append("gp.state." + st)
	for wk in ["idle", "funding", "building", "stage", "refinement", "repair"]:
		keys.append("gp.work." + wk)
	for mt in ["permanent", "upkept"]:
		keys.append("gp.maintenance." + mt)
	for ac in ["free_member", "free_patron", "free_unheld", "free_honored", "outsider_fee", "refused_closed", "refused_hostile"]:
		keys.append("gp.access." + ac)
	for rf in ["below_min_pledge", "exceeds_remaining", "insufficient_stones", "hostile_or_war", "sect_closed", "province_project_busy", "look_only_lock", "away", "ineligible_terrain", "grade_or_density_low"]:
		keys.append("gp.refusal." + rf)
	for ev in ["founded", "stage", "completed", "refined", "setback", "repaired", "decayed"]:
		keys.append("history.great_project_" + ev)
	for uk in [
		"ui.province.gp.section_title", "ui.province.gp.slot_note", "ui.province.gp.open_abode_monument",
		"ui.province.gp.patron.badge", "ui.province.gp.pledge.btn", "ui.province.gp.work_start.commission",
		"ui.province.gp.access.auto_pause_note", "ui.province.gp.lag_note", "ui.province.gp.upkeep_priority_note",
		"ui.hud.gp.stage_pill", "ui.hud.gp.stage_refined", "ui.hud.gp.alert_completed", "ui.hud.gp.jump_works", "ui.hud.gp.jump_abode",
		"ui.abode.monument.section_title", "ui.abode.monument.slot_note", "ui.abode.monument.locked_residence",
		"ui.abode.monument.req_grade", "ui.abode.monument.req_density", "ui.abode.monument.req_sect",
		"ui.abode.monument.raise_grade_jump", "ui.abode.monument.empty_terrain", "ui.abode.monument.grade_drop_banner",
		"ui.abode.monument.unpaid_banner", "ui.abode.monument.move_warning", "ui.abode.monument.pool_label",
		"ui.abode.monument.pledge_burn_note", "ui.abode.monument.btn_commission", "ui.abode.monument.btn_pledge",
		"ui.abode.monument.btn_next_stage", "ui.abode.monument.btn_refine", "ui.abode.monument.btn_repair",
		"ui.abode.monument.array_cut_note", "ui.abode.monument.auto_pause_note",
	]:
		keys.append(uk)

	for locale_code in ["en", "vi"]:
		loc.set_locale(locale_code)
		for key in keys:
			var val: String = loc.t(key)
			assert_false(val.begins_with("[MISSING:"), "Key '%s' must resolve cleanly in locale '%s' (got '%s')" % [key, locale_code, val])
			assert_false(val.is_empty(), "Key '%s' must be non-empty in locale '%s'" % [key, locale_code])

	# Verify mid-save Chronicle hot-switch en <-> vi for all 7 history.great_project_* events
	for ev_suffix in ["founded", "stage", "completed", "refined", "setback", "repaired", "decayed"]:
		var ev_rec := {
			"text_key": "history.great_project_" + ev_suffix,
			"text_params": {
				"kind": "tu_linh_dai_tran",
				"project_name": "Great Gathering Array",
				"place_name": "Tử Điện Thành",
				"stage": 5,
				"max_stages": 5,
				"refinement": 2,
			},
		}
		loc.set_locale("en")
		var en_line: String = loc.render_chronicle(ev_rec)
		assert_false(en_line.contains("{"), "EN chronicle '%s' substituted all tokens: %s" % [ev_suffix, en_line])
		assert_true(en_line.contains("Great Gathering Array"), "EN chronicle uses English project name: %s" % en_line)

		loc.set_locale("vi")
		var vi_line: String = loc.render_chronicle(ev_rec)
		assert_false(vi_line.contains("{"), "VI chronicle '%s' substituted all tokens: %s" % [ev_suffix, vi_line])
		assert_true(vi_line.contains("Tụ Linh Đại Trận"), "VI chronicle translates project_name mid-save: %s" % vi_line)
		assert_true(en_line != vi_line, "Chronicle '%s' differs cleanly between en and vi" % ev_suffix)

	# Verify zero legacy ui.gp.* keys exist in en.po / vi.po
	var en_raw: String = FileAccess.get_file_as_string("res://assets/l10n/ui/en.po")
	var vi_raw: String = FileAccess.get_file_as_string("res://assets/l10n/ui/vi.po")
	assert_false(en_raw.contains('msgid "ui.gp.'), "Zero ui.gp.* keys in en.po (UX B3)")
	assert_false(vi_raw.contains('msgid "ui.gp.'), "Zero ui.gp.* keys in vi.po (UX B3)")


func test_audio_config_registers_three_great_project_sfx_cues() -> void:
	var gd: GameData = _small_gd()
	assert_true(gd.registry.has_file("audio_config"), "DataRegistry loads audio_config.json")
	var cfg: Dictionary = gd.file("audio_config")
	assert_eq(DataRegistry.validate_json_value(cfg, "audio_config"), "", "audio_config passes DataRegistry JSON validation")
	var sfx: Dictionary = Dictionary(cfg.get("sfx", {}))
	var cues: Dictionary = Dictionary(sfx.get("cues", {}))
	for cue_id in ["sfx_gp_pledge", "sfx_gp_stage_complete", "sfx_gp_setback"]:
		assert_true(cues.has(cue_id), "audio_config.sfx.cues registers '%s'" % cue_id)
		var cue: Dictionary = Dictionary(cues[cue_id])
		assert_true(cue.has("volume_db") and typeof(cue["volume_db"]) in [TYPE_INT, TYPE_FLOAT], "%s has numeric volume_db" % cue_id)
		assert_true(cue.has("pitch_jitter") and typeof(cue["pitch_jitter"]) in [TYPE_INT, TYPE_FLOAT], "%s has numeric pitch_jitter" % cue_id)
	# Verify AudioCatalog resolves installed drop-in waveforms and stays silent for missing cue IDs
	var cat := AudioCatalog.new(cfg)
	assert_true(cat.sfx_cue_files("sfx_gp_pledge").size() >= 1, "Installed sfx_gp_pledge drop-in waveform resolves cleanly")
	assert_eq(cat.sfx_cue_files("__missing_gp_cue__").size(), 0, "Missing drop-in waveform cue returns empty silently")
