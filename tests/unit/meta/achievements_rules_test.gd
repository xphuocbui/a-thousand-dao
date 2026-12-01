extends DaoTestSuite
## M2 Achievements Story 002 (`m2-ach-002`):
## - AC-1: Formula F1 eligibility — empty `playthrough_id` denial, `tribulation_enabled` gate,
##   Self-made/cheated disqualification, `check(null)`, `categories()`, and zero RNG draws (`ADR-0002`).
## - AC-2: Formula F2 exact `breakthrough_ages[r]` boundary, legacy season-aware fallback with
##   future-event rejection & `seasons_per_year == 0` guard, and flat Continue-heir anti-exploit gates.
## - AC-3: All 13 pure condition evaluators, `realm_index == -1` fail-closed guard, `tan_tu_ket_dan`
##   `sectless_life`, `tran_dao` unified formation/diagram check, `abode_grade` via `CaveAbode`,
##   `ranking` via unified Rule 9 Vấn Đỉnh Bảng (`RATED` gate), `continue_generation` (`fated_continue_generation`),
##   6 staged contract badges (`AC-AC-17b`), and strict `met()` zero-mutation purity.
## - AC-4: Cross-life `ngu_can_hoa_than` single-tier-per-life lock, disk persistence on `fresh == []`,
##   `tu_dinh`/`cheated` exclusion, empty `cond.tiers` guard, and `song_di_can` / `di_linh_can`.

var _tmp_dir: String = ""
var _seq: int = 0
var _rated_gd: GameData = null


func before_test() -> void:
	_seq += 1
	_tmp_dir = "user://m2_ach002_tmp_%d_%d" % [OS.get_process_id(), _seq]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_tmp_dir))


func after_test() -> void:
	if _tmp_dir != "":
		_remove_tree(ProjectSettings.globalize_path(_tmp_dir))
	_tmp_dir = ""


static func _remove_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	for sub in DirAccess.get_directories_at(abs_dir):
		_remove_tree(abs_dir.path_join(sub))
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	DirAccess.remove_absolute(abs_dir)


func _tmp_file(name: String) -> String:
	return _tmp_dir.path_join(name)


func _rated_game_data() -> GameData:
	if _rated_gd == null:
		_rated_gd = GameData.load_from("res://assets/data")
		_rated_gd.file("combat_rankings")["enabled"] = true
		_rated_gd.freeze()
	return _rated_gd


## Sets an upcoming Story 003 field on [param obj] via real property when present, else metadata,
## so tests pass seamlessly both before and after Story 003 adds persisted properties.
static func _set_field(obj: Object, key: String, val: Variant) -> void:
	if key in obj:
		obj.set(key, val)
	else:
		obj.set_meta(key, val)


static func _get_field(obj: Object, key: String, fallback: Variant) -> Variant:
	if key in obj:
		var v: Variant = obj.get(key)
		return v if v != null else fallback
	if obj.has_meta(key):
		return obj.get_meta(key)
	return fallback


static func _ids(list: Array) -> Array:
	return list.map(func(a): return str(a.id))


## Fast deterministic lightweight session (avoids worldgen while exercising real GameSession,
## WorldDB, Character, DaoDoTree, CaveAbode, and RatingService).
func _mock_session(opts: Dictionary = {}) -> GameSession:
	var gd: GameData = opts.get("gd", game_data())
	var llm := LlmService.new(gd)
	llm.enabled = false
	var tree_inst: DaoDoTree = opts.get("tree", TestFixtures.tree())
	var s := GameSession.new(gd, llm, tree_inst)
	s.db = WorldDB.new()
	s.ratings = RatingService.new(gd, s.db)
	s.rng.seed = int(opts.get("seed", 4242))
	s.year = int(opts.get("year", 1000))
	s.season = int(opts.get("season", 0))
	s.cheated = bool(opts.get("cheated", false))
	s.playthrough_mode = str(opts.get("playthrough_mode", "one_life"))
	s.playthrough_id = str(opts.get("playthrough_id", "pt_test_001"))
	s.death_reloaded = bool(opts.get("death_reloaded", false))
	s.tribulation_enabled = bool(opts.get("tribulation_enabled", true))
	s.is_heir_life = bool(opts.get("is_heir_life", false))
	s.start_realm_this_life = int(opts.get("start_realm_this_life", 0))
	var purities: Dictionary = opts.get("purities", {"hoa": 60.0})
	var c: Character = TestFixtures.character(purities, 50, int(opts.get("realm_index", 0)), int(opts.get("stage", 0)))
	c.id = str(opts.get("player_id", "p_player"))
	c.name = str(opts.get("name", "Lâm Đạo"))
	c.is_player = true
	c.birth_mode = str(opts.get("birth_mode", "thien_dinh"))
	c.origin = str(opts.get("origin", "tan_tu"))
	c.age = float(opts.get("age", 20.0))
	c.sect_id = str(opts.get("sect_id", ""))
	c.home_id = str(opts.get("home_id", "pl_home"))
	s.player = c
	s.db.put("people", c.to_dict())
	s.db.put("places", {"id": c.home_id, "name": "Động Phủ", "qi": {}})
	return s


func _by_id(book: Achievements) -> Dictionary:
	var out: Dictionary = {}
	for a in book.all():
		out[str(a.id)] = a
	return out


func _set_rated_record(s: GameSession, person_dict: Dictionary, base_rating: float, state: String = RatingService.RATED, n_fights: int = 10) -> void:
	var pid: String = str(person_dict.get("id", ""))
	s.db.put(RatingService.TABLE, {
		"id": pid,
		"base": base_rating,
		"offset": 0.0,
		"n": n_fights,
		"state": state,
		"realm": int(person_dict.get("realm_index", 0)),
		"version": str(s.ratings.knob("data_version")),
		"sig": s.ratings.build_sig(person_dict),
		"seeds": {"season": -1, "counts": {}},
	})


func _first_keystone_id(tree: DaoDoTree) -> int:
	var keys: Array = tree.nodes.keys()
	keys.sort()
	for k in keys:
		var nd: Dictionary = tree.node(int(k))
		if str(nd.get("kind", "")) == "keystone":
			return int(k)
	return -1


# ------------------------------------------------------------------------------
# AC-1: Formula F1 eligibility — empty playthrough_id denial, tribulation gate,
#       Self-made / cheated disqualification, check(null), categories(), 0 RNG draws
# ------------------------------------------------------------------------------

func test_ac1_formula_f1_eligibility_gates_and_zero_rng_draws() -> void:
	# Edge case: check(null) and static gates on null
	var null_book := Achievements.new(game_data(), AchievementStore.new(""))
	assert_eq(null_book.check(null), [], "check(null) returns [] safely")
	assert_false(Achievements.one_life_eligible(null), "one_life_eligible(null) == false")
	assert_false(Achievements.tribulation_eligible(null, {"requires_tribulation": true}), "tribulation_eligible(null, req=true) == false")
	assert_true(Achievements.tribulation_eligible(null, {}), "tribulation_eligible(null, req=false) == true")

	# categories() returns 6 canonical categories from GameData AND deterministic fallback when absent
	assert_eq(null_book.categories().size(), 6, "categories() reads 6 categories from meta_achievements.json")
	var min_reg := DataRegistry.new()
	min_reg.set_file("meta_achievements", {"schema_version": 1, "achievements": []})
	var min_gd := GameData.new()
	min_gd.setup(min_reg)
	var min_book := Achievements.new(min_gd, AchievementStore.new(""))
	assert_eq(min_book.categories().size(), 6, "categories() falls back to 6 canonical categories")

	# (a) Unbroken One Life Fated session with playthrough_id == "" -> normal badges earned, 0 one_life badges
	var sa := _mock_session({"playthrough_mode": "one_life", "playthrough_id": "", "death_reloaded": false, "tribulation_enabled": true, "realm_index": 4, "age": 120.0})
	_set_field(sa.player, "player_milestones", {"player_tribulation_survived": true})
	var rng_before_a: int = sa.rng.state
	assert_false(Achievements.one_life_eligible(sa), "empty playthrough_id denies one_life_eligible even when death_reloaded == false")
	var book_a := Achievements.new(sa.gd, AchievementStore.new(""))
	var earned_a: Array = _ids(book_a.check(sa))
	assert_eq(sa.rng.state, rng_before_a, "check(sa) consumes 0 RNG draws")
	for nid in ["truc_co", "ket_dan", "nguyen_anh", "hoa_than", "do_kiep_thanh_cong"]:
		assert_true(earned_a.has(nid), "(a) empty playthrough_id still earns normal badge %s" % nid)
	for olid in ["one_life_truc_co", "one_life_ket_dan", "one_life_nguyen_anh", "one_life_hoa_than"]:
		assert_false(earned_a.has(olid), "(a) empty playthrough_id blocks one_life badge %s" % olid)

	# (b) Unbroken One Life Fated session with tribulation_enabled == false
	var sb := _mock_session({"playthrough_mode": "one_life", "playthrough_id": "pt_trib_off", "death_reloaded": false, "tribulation_enabled": false, "realm_index": 4, "age": 120.0})
	_set_field(sb.player, "player_milestones", {"player_tribulation_survived": true})
	var rng_before_b: int = sb.rng.state
	var book_b := Achievements.new(sb.gd, AchievementStore.new(""))
	var by_id_b: Dictionary = _by_id(book_b)
	assert_false(Achievements.tribulation_eligible(sb, by_id_b["one_life_hoa_than"]), "(b) tribulation_eligible blocks one_life_hoa_than")
	assert_false(Achievements.tribulation_eligible(sb, by_id_b["do_kiep_thanh_cong"]), "(b) tribulation_eligible blocks do_kiep_thanh_cong")
	assert_true(Achievements.tribulation_eligible(sb, by_id_b["hoa_than"]), "(b) tribulation_eligible allows normal hoa_than")
	assert_true(Achievements.tribulation_eligible(sb, by_id_b["one_life_nguyen_anh"]), "(b) tribulation_eligible allows one_life_nguyen_anh")
	var earned_b: Array = _ids(book_b.check(sb))
	assert_eq(sb.rng.state, rng_before_b, "check(sb) consumes 0 RNG draws")
	for ok_id in ["truc_co", "ket_dan", "nguyen_anh", "hoa_than", "one_life_truc_co", "one_life_ket_dan", "one_life_nguyen_anh"]:
		assert_true(earned_b.has(ok_id), "(b) tribulation OFF earns %s" % ok_id)
	assert_false(earned_b.has("one_life_hoa_than"), "(b) tribulation OFF blocks one_life_hoa_than")
	assert_false(earned_b.has("do_kiep_thanh_cong"), "(b) tribulation OFF blocks do_kiep_thanh_cong")

	# (c) Unbroken One Life Fated session with tribulation_enabled == true
	var sc := _mock_session({"playthrough_mode": "one_life", "playthrough_id": "pt_trib_on", "death_reloaded": false, "tribulation_enabled": true, "realm_index": 4, "age": 120.0})
	_set_field(sc.player, "player_milestones", {"player_tribulation_survived": true})
	var rng_before_c: int = sc.rng.state
	var book_c := Achievements.new(sc.gd, AchievementStore.new(""))
	var earned_c: Array = _ids(book_c.check(sc))
	assert_eq(sc.rng.state, rng_before_c, "check(sc) consumes 0 RNG draws")
	assert_true(earned_c.has("one_life_hoa_than"), "(c) tribulation ON unlocks one_life_hoa_than")
	assert_true(earned_c.has("do_kiep_thanh_cong"), "(c) tribulation ON unlocks do_kiep_thanh_cong")

	# (d) Self-made (tu_dinh) session -> 0 badges
	var sd := _mock_session({"birth_mode": "tu_dinh", "playthrough_mode": "one_life", "playthrough_id": "pt_custom", "tribulation_enabled": true, "realm_index": 4})
	_set_field(sd.player, "player_milestones", {"player_tribulation_survived": true})
	var rng_before_d: int = sd.rng.state
	var book_d := Achievements.new(sd.gd, AchievementStore.new(""))
	assert_eq(book_d.check(sd), [], "(d) tu_dinh earns 0 badges")
	assert_eq(sd.rng.state, rng_before_d, "check(sd) consumes 0 RNG draws")

	# (e) Cheated session -> 0 badges
	var se := _mock_session({"cheated": true, "playthrough_mode": "one_life", "playthrough_id": "pt_cheated", "tribulation_enabled": true, "realm_index": 4})
	_set_field(se.player, "player_milestones", {"player_tribulation_survived": true})
	var rng_before_e: int = se.rng.state
	var book_e := Achievements.new(se.gd, AchievementStore.new(""))
	assert_eq(book_e.check(se), [], "(e) cheated earns 0 badges")
	assert_eq(se.rng.state, rng_before_e, "check(se) consumes 0 RNG draws")


# ------------------------------------------------------------------------------
# AC-2: Formula F2 exact breakthrough_ages[r] boundary, legacy fallback,
#       seasons_per_year == 0 guard, and flat Continue-heir anti-exploit gates
# ------------------------------------------------------------------------------

func test_ac2_formula_f2_breakthrough_ages_and_legacy_fallback() -> void:
	var book := Achievements.new(game_data(), AchievementStore.new(""))
	var cond_young: Dictionary = _by_id(book)["thieu_nien_truc_co"]["condition"]

	# Edge case: age_bt(s, c, 0) == 0.0
	var s0 := _mock_session({"realm_index": 1, "age": 40.0})
	assert_eq(book.age_bt(s0, s0.player, 0), 0.0, "age_bt(s, c, 0) returns 0.0")
	assert_eq(book.age_bt(s0, s0.player, -1), 0.0, "age_bt(s, c, -1) returns 0.0")

	# Life A: breakthrough_ages[1] == 45.0, current age == 65.25 (post-tick + Cap #23 burn), events pruned -> unlocks
	var sa := _mock_session({"realm_index": 1, "age": 65.25})
	_set_field(sa.player, "breakthrough_ages", {1: 45.0})
	assert_near(book.age_bt(sa, sa.player, 1), 45.0, 1e-6, "Life A reads exact breakthrough_ages[1] == 45.0")
	assert_true(book.met(sa, cond_young), "Life A (45.0 <= 45.0) unlocks thieu_nien_truc_co despite age 65.25 and pruned events")

	# Life B: breakthrough_ages[1] == 45.25 -> does NOT unlock
	var sb := _mock_session({"realm_index": 1, "age": 45.25})
	_set_field(sb.player, "breakthrough_ages", {1: 45.25})
	assert_near(book.age_bt(sb, sb.player, 1), 45.25, 1e-6, "Life B reads exact breakthrough_ages[1] == 45.25")
	assert_false(book.met(sb, cond_young), "Life B (45.25 > 45.0) does NOT unlock thieu_nien_truc_co")

	# Life C: legacy save with corrupted future event (e.year > s.year, AND same-year e.season > s.season) -> +INF
	var sc := _mock_session({"realm_index": 1, "year": 1050, "season": 1, "age": 40.0})
	sc.db.log_event(1055, 0, "player_breakthrough", "Future breakthrough", [sc.player.id], [], [], {"refs": {"a": sc.player.id, "realm": "Trúc Cơ"}})
	assert_true(is_inf(book.age_bt(sc, sc.player, 1)), "Life C future year event returns +INF")
	assert_false(book.met(sc, cond_young), "Life C corrupted future year event does NOT unlock thieu_nien_truc_co")

	var sc2 := _mock_session({"realm_index": 1, "year": 1050, "season": 1, "age": 40.0})
	sc2.db.log_event(1050, 3, "player_breakthrough", "Future season breakthrough", [sc2.player.id], [], [], {"refs": {"a": sc2.player.id, "realm": "Trúc Cơ"}})
	assert_true(is_inf(book.age_bt(sc2, sc2.player, 1)), "Life C same-year future season event returns +INF")
	assert_false(book.met(sc2, cond_young), "Life C corrupted future season event does NOT unlock thieu_nien_truc_co")

	# Valid legacy season-aware fallback: year 1050 s1, event year 1045 s0, age 50.0 -> elapsed 5.25 -> 44.75 <= 45.0
	var s_leg := _mock_session({"realm_index": 1, "year": 1050, "season": 1, "age": 50.0})
	s_leg.db.log_event(1045, 0, "player_breakthrough", "Legacy breakthrough", [s_leg.player.id], [], [], {"refs": {"a": s_leg.player.id, "realm": "Trúc Cơ"}})
	assert_near(book.age_bt(s_leg, s_leg.player, 1), 44.75, 1e-6, "legacy fallback computes season-aware age")
	assert_true(book.met(s_leg, cond_young), "legacy fallback 44.75 <= 45.0 unlocks thieu_nien_truc_co")

	# Edge case: seasons_per_year == 0 guard avoids division by zero
	var spy_reg := DataRegistry.new()
	spy_reg.set_file("cultivation_realms", {
		"schema_version": 2,
		"realms": [
			{"id": "luyen_khi", "name": "Luyện Khí"},
			{"id": "truc_co", "name": "Trúc Cơ"},
		],
		"cultivation": {"seasons_per_year": 0},
	})
	var spy_gd := GameData.new()
	spy_gd.setup(spy_reg)
	spy_gd.freeze()
	var spy_book := Achievements.new(spy_gd, AchievementStore.new(""))
	var s_spy := _mock_session({"realm_index": 1, "year": 1050, "season": 2, "age": 50.0})
	s_spy.db.log_event(1048, 0, "player_breakthrough", "Zero spy test", [s_spy.player.id], [], [], {"refs": {"a": s_spy.player.id, "realm": "Trúc Cơ"}})
	var bt_spy: float = spy_book.age_bt(s_spy, s_spy.player, 1)
	assert_true(is_finite(bt_spy), "seasons_per_year == 0 guard produces finite age (no div-by-zero)")
	assert_near(bt_spy, 46.0, 1e-6, "seasons_per_year clamped to 1: 50.0 - ((1050-1048) + (2-0)/1) == 46.0")


func test_ac2_continue_heir_anti_exploit_turn_zero_and_player_earned_progress() -> void:
	var gd_rated: GameData = _rated_game_data()
	var s := _mock_session({
		"gd": gd_rated,
		"playthrough_mode": "continue",
		"is_heir_life": true,
		"start_realm_this_life": 2,
		"realm_index": 2,
		"age": 310.0,
		"sect_id": "sect_existing",
	})
	var c: Character = s.player
	# Pre-existing NPC heir state already meeting multiple badge thresholds
	c.skills["dan_dao"] = {"level": 6, "xp": 0.0}
	c.skills["luyen_khi"] = {"level": 3, "xp": 0.0}
	c.formations["tu_linh"] = 5
	c.beasts = ["b_inherited_1"]
	c.insect_colonies = [{"id": "col_inherited_1", "species_id": "kim_giap"}]
	c.linh_can.variants = {"bang": 60.0, "loi": 60.0}
	var ks_id: int = _first_keystone_id(s.tree)
	assert_true(ks_id >= 0, "real DaoDoTree has at least one keystone")
	c.tree_nodes = [ks_id]
	var home: Dictionary = s.db.get_record("places", c.home_id)
	home["qi"] = {"abode": {"owner": c.id, "grade": 5, "state": "claimed"}}
	s.db.put("places", home)
	# Legacy event on NPC must NOT unlock milestone badges on an heir
	s.db.log_event(995, 0, "player_linh_can_changed", "Old NPC event", [c.id], [], [], {})

	_set_field(s, "heir_baselines", {
		"skill:dan_dao": 6,
		"skill:luyen_khi": 3,
		"max_formation_level": 5,
		"beasts": 1,
		"insect_colonies": 1,
		"variants": 2,
		"age": 310.0,
		"dao_do_nodes": 1,
		"dao_do_keystones": 1,
		"abode_grade": 5,
		"van_dinh_rank": 1,
	})
	_set_field(c, "ever_joined_sect", true)

	var book := Achievements.new(gd_rated, AchievementStore.new(""))
	# Turn 0: 0 badges unlock despite meeting raw thresholds
	var turn0: Array = _ids(book.check(s))
	assert_eq(turn0, [], "Turn-0 Continue heir earns 0 badges from pre-existing NPC thresholds")

	# Player-earned progress 1: raise luyen_khi from baseline 3 -> 5 -> unlocks luyen_khi_su only
	c.skills["luyen_khi"] = {"level": 5, "xp": 0.0}
	var after_craft: Array = _ids(book.check(s))
	assert_eq(after_craft, ["luyen_khi_su"], "raising skill past heir baseline unlocks luyen_khi_su")

	# Player-earned progress 2: tame a new beast setting player_milestones["beasts"] = true -> unlocks ngu_thu
	var miles: Dictionary = {"beasts": true}
	_set_field(c, "player_milestones", miles)
	var after_beast: Array = _ids(book.check(s))
	assert_eq(after_beast, ["ngu_thu"], "player_milestones['beasts'] unlocks ngu_thu for heir")

	# Player-earned progress 3: break through to realm 3 (Nguyên Anh > start_realm_this_life == 2)
	c.realm_index = 3
	_set_field(c, "breakthrough_ages", {3: 311.0})
	s.db.put("people", c.to_dict())
	_set_rated_record(s, c.to_dict(), 5000.0, RatingService.RATED, 20)
	var after_bt: Array = _ids(book.check(s))
	assert_true(after_bt.has("nguyen_anh"), "breaking through past start_realm_this_life unlocks nguyen_anh")
	assert_false(after_bt.has("van_dinh_de_nhat"), "heir_baselines van_dinh_rank == 1 still gates van_dinh_de_nhat until player-rated batch")
	assert_false(after_bt.has("van_dinh_thap_cuong"), "heir_baselines van_dinh_rank == 1 still gates van_dinh_thap_cuong until player-rated batch")

	# Player-earned progress 4: seasonal rating batch sets player_milestones["van_dinh_rank"] = true -> unlocks both ranking badges
	miles["van_dinh_rank"] = true
	_set_field(c, "player_milestones", miles)
	var after_rank: Array = _ids(book.check(s))
	assert_true(after_rank.has("van_dinh_de_nhat"), "player_milestones['van_dinh_rank'] unlocks van_dinh_de_nhat")
	assert_true(after_rank.has("van_dinh_thap_cuong"), "player_milestones['van_dinh_rank'] unlocks van_dinh_thap_cuong")


# ------------------------------------------------------------------------------
# AC-3: All 13 pure condition evaluators, unknown-realm guard, tan_tu_ket_dan,
#       tran_dao, abode_grade, ranking, continue_generation, 6 contract badges,
#       and strict met() purity
# ------------------------------------------------------------------------------

func test_ac3_all_13_evaluators_semantics_contract_badges_and_purity() -> void:
	var gd_rated: GameData = _rated_game_data()
	var book := Achievements.new(gd_rated, AchievementStore.new(""))
	var by_id: Dictionary = _by_id(book)

	# (a) Unknown realm fail-closed guard (AC-B07) & unknown cond.type
	var s_unk := _mock_session({"gd": gd_rated, "realm_index": 0})
	assert_false(book.met(s_unk, {"type": "realm", "realm": "nonexistent_realm"}), "unknown realm fails closed at realm 0")
	s_unk.player.realm_index = 4
	assert_false(book.met(s_unk, {"type": "realm", "realm": "nonexistent_realm"}), "unknown realm fails closed at realm 4")
	assert_false(book.met(s_unk, {"type": "does_not_exist"}), "unknown cond.type returns false")

	# (b) tan_tu_ket_dan: deserting tan_tu fails; sectless Continue heir passes
	var s_desert := _mock_session({"gd": gd_rated, "origin": "tan_tu", "realm_index": 2, "sect_id": ""})
	_set_field(s_desert.player, "ever_joined_sect", true)
	assert_false(book.met(s_desert, by_id["tan_tu_ket_dan"]["condition"]), "deserting tan_tu (ever_joined_sect == true) fails tan_tu_ket_dan")

	var s_heir_sectless := _mock_session({
		"gd": gd_rated,
		"playthrough_mode": "continue",
		"is_heir_life": true,
		"start_realm_this_life": 1,
		"realm_index": 2,
		"origin": "",
		"sect_id": "",
	})
	_set_field(s_heir_sectless.player, "ever_joined_sect", false)
	assert_true(book.met(s_heir_sectless, by_id["tan_tu_ket_dan"]["condition"]), "sectless Continue heir advancing to Kết Đan passes tan_tu_ket_dan")

	# (c) tran_dao: known_diagrams lv 5 alone OR c.formations lv 5 alone both pass
	var s_diag := _mock_session({"gd": gd_rated})
	s_diag.player.formations = {}
	s_diag.player.known_diagrams = [{"id": "bat_quai_tran", "level": 5}]
	assert_true(book.met(s_diag, by_id["tran_dao"]["condition"]), "known_diagrams level 5 earns tran_dao")

	var s_arr := _mock_session({"gd": gd_rated})
	s_arr.player.formations = {"tu_linh": 5}
	s_arr.player.known_diagrams = []
	assert_true(book.met(s_arr, by_id["tran_dao"]["condition"]), "standing c.formations level 5 earns tran_dao")

	var s_low_f := _mock_session({"gd": gd_rated})
	s_low_f.player.formations = {"tu_linh": 4}
	s_low_f.player.known_diagrams = [{"id": "bat_quai_tran", "level": 4}]
	assert_false(book.met(s_low_f, by_id["tran_dao"]["condition"]), "level 4 arrays and diagrams do not earn tran_dao")

	# (d) abode_grade via CaveAbode: open & claimed pass; ruin & qi.residences fail
	var s_ab := _mock_session({"gd": gd_rated})
	var home_rec: Dictionary = s_ab.db.get_record("places", s_ab.player.home_id)
	home_rec["qi"] = {"abode": {"owner": s_ab.player.id, "grade": 5, "state": "open"}}
	s_ab.db.put("places", home_rec)
	assert_true(book.met(s_ab, by_id["thien_phu_ngu_giai"]["condition"]), "Grade-5 open Cave Abode passes")

	home_rec["qi"] = {"abode": {"owner": s_ab.player.id, "grade": 5, "state": "claimed"}}
	s_ab.db.put("places", home_rec)
	assert_true(book.met(s_ab, by_id["thien_phu_ngu_giai"]["condition"]), "Grade-5 claimed Cave Abode passes")

	home_rec["qi"] = {"abode": {"owner": s_ab.player.id, "grade": 5, "state": "ruin"}}
	s_ab.db.put("places", home_rec)
	assert_false(book.met(s_ab, by_id["thien_phu_ngu_giai"]["condition"]), "Grade-5 ruin abode fails")

	home_rec["qi"] = {"residences": {s_ab.player.id: {"grade": 5}}}
	s_ab.db.put("places", home_rec)
	assert_false(book.met(s_ab, by_id["thien_phu_ngu_giai"]["condition"]), "Grade-5 rented/sect residence in qi.residences fails")

	# (e) ranking: ratings_on() == false, PROVISIONAL, behind higher-rated STALE NPC (#2), and RATED #1
	var s_rank_off := _mock_session({"gd": game_data(), "realm_index": 3})
	var book_off := Achievements.new(game_data(), AchievementStore.new(""))
	assert_false(s_rank_off.ratings_on(), "shared TestFixtures game_data has ratings OFF")
	assert_false(book_off.met(s_rank_off, by_id["van_dinh_de_nhat"]["condition"]), "ratings_on() == false returns false")

	var s_rk := _mock_session({"gd": gd_rated, "realm_index": 3, "age": 200.0})
	assert_true(s_rk.ratings_on(), "rated session has ratings ON")
	_set_rated_record(s_rk, s_rk.player.to_dict(), 4000.0, RatingService.PROVISIONAL, 0)
	assert_false(book.met(s_rk, by_id["van_dinh_de_nhat"]["condition"]), "PROVISIONAL player at #1 fails van_dinh_de_nhat")
	assert_false(book.met(s_rk, by_id["van_dinh_thap_cuong"]["condition"]), "PROVISIONAL player at #1 fails van_dinh_thap_cuong")

	# Player RATED at 3000.0 behind a higher-rated STALE NPC at 3500.0 -> rank #2
	_set_rated_record(s_rk, s_rk.player.to_dict(), 3000.0, RatingService.RATED, 12)
	var stale_npc := TestFixtures.character({"kim": 80.0}, 50, 4, 0)
	stale_npc.id = "npc_stale_top"
	stale_npc.age = 400.0
	var npc_dict: Dictionary = stale_npc.to_dict()
	s_rk.db.put("people", npc_dict)
	_set_rated_record(s_rk, npc_dict, 3500.0, RatingService.STALE, 15)
	assert_false(book.met(s_rk, by_id["van_dinh_de_nhat"]["condition"]), "RATED player behind higher-rated STALE NPC (#2) fails van_dinh_de_nhat")
	assert_true(book.met(s_rk, by_id["van_dinh_thap_cuong"]["condition"]), "RATED player at #2 earns van_dinh_thap_cuong")

	# Player RATED at 4000.0 -> rank #1
	_set_rated_record(s_rk, s_rk.player.to_dict(), 4000.0, RatingService.RATED, 12)
	assert_true(book.met(s_rk, by_id["van_dinh_de_nhat"]["condition"]), "RATED player at #1 earns van_dinh_de_nhat")

	# (f) continue_generation: fated_continue_generation == 1 (continue_generation == 3) vs fated == 3
	var s_gen := _mock_session({"gd": gd_rated, "playthrough_mode": "continue"})
	_set_field(s_gen, "continue_generation", 3)
	_set_field(s_gen, "fated_continue_generation", 1)
	assert_false(book.met(s_gen, by_id["ke_thua_tam_dai"]["condition"]), "continue_generation == 3 with fated == 1 fails ke_thua_tam_dai")
	_set_field(s_gen, "fated_continue_generation", 3)
	assert_true(book.met(s_gen, by_id["ke_thua_tam_dai"]["condition"]), "fated_continue_generation == 3 passes ke_thua_tam_dai")
	s_gen.playthrough_mode = "one_life"
	assert_false(book.met(s_gen, by_id["ke_thua_tam_dai"]["condition"]), "one_life mode fails continue_generation even if fated_gen >= 3")

	# (g) dao_do (keystones, nodes, and s.tree == null guard) + legacy "event" alias + remaining evaluators
	var s_dao := _mock_session({"gd": gd_rated, "tree": null})
	assert_false(book.met(s_dao, by_id["khai_mo_dao_an"]["condition"]), "dao_do returns false when s.tree == null")
	s_dao.tree = TestFixtures.tree()
	assert_false(book.met(s_dao, by_id["khai_mo_dao_an"]["condition"]), "no keystone open -> false")
	var ks_id: int = _first_keystone_id(s_dao.tree)
	s_dao.player.tree_nodes = [ks_id]
	assert_true(book.met(s_dao, by_id["khai_mo_dao_an"]["condition"]), "open keystone passes khai_mo_dao_an")
	assert_false(book.met(s_dao, by_id["bach_van_dao_do"]["condition"]), "1 node fails bach_van_dao_do")
	var many_nodes: Array = []
	for k in s_dao.tree.nodes.keys():
		many_nodes.append(int(k))
		if many_nodes.size() >= 100:
			break
	s_dao.player.tree_nodes = many_nodes
	assert_true(book.met(s_dao, by_id["bach_van_dao_do"]["condition"]), "100 nodes passes bach_van_dao_do")

	# Legacy "event" alias works on both player_milestones and non-heir WorldDB events_of
	var s_ev := _mock_session({"gd": gd_rated})
	var ev_alias: Dictionary = {"type": "event", "event": "player_linh_can_changed"}
	assert_false(book.met(s_ev, ev_alias), "legacy event alias false before event")
	s_ev.db.log_event(1001, 0, "player_linh_can_changed", "Root changed", [s_ev.player.id], [], [], {})
	assert_true(book.met(s_ev, ev_alias), "legacy event alias reads events_of for non-heir save")
	assert_true(book.met(s_ev, by_id["thay_can"]["condition"]), "milestone condition falls back to events_of for non-heir save")

	# (h) All 6 staged contract badges (AC-AC-17b): default false, injected state unlocks cleanly
	var s_staged := _mock_session({"gd": gd_rated})
	var staged_book := Achievements.new(gd_rated, AchievementStore.new(""))
	var staged_ids: PackedStringArray = [
		"ban_menh_phap_bao",
		"than_bao_xuat_lo",
		"phu_bao_phong_an",
		"linh_trung_dan",
		"huyet_khe_ban_menh",
		"dau_gia_doat_bao",
	]
	for sid in staged_ids:
		assert_false(staged_book.met(s_staged, by_id[sid]["condition"]), "staged badge %s defaults to false" % sid)
	_set_field(s_staged.player, "player_milestones", {
		"natal_attuned": true,
		"refined_t4_artifact": true,
		"phu_bao_sealed": true,
		"natal_beast_bound": true,
		"auction_lot_won": true,
	})
	s_staged.player.insect_colonies = [{"id": "col_1", "species_id": "kim_giap", "tier": 1}]
	var earned_staged: Array = _ids(staged_book.check(s_staged))
	for sid in staged_ids:
		assert_true(earned_staged.has(sid), "staged badge %s unlocks with canonical state" % sid)

	# Edge case: strict met() purity — 0 mutations across WorldDB, Character, AchievementStore, and RNG
	var db_before: Dictionary = s_rk.db.to_dict()
	var char_before: Dictionary = s_rk.player.to_dict()
	var earned_before: Dictionary = book.store.earned.duplicate(true)
	var meta_before: Dictionary = book.store.meta.duplicate(true)
	var rng_before: int = s_rk.rng.state
	for a in book.all():
		book.met(s_rk, a["condition"])
	assert_eq(s_rk.db.to_dict(), db_before, "met() across all 40 badges mutates 0 WorldDB fields")
	assert_eq(s_rk.player.to_dict(), char_before, "met() across all 40 badges mutates 0 Character fields")
	assert_eq(book.store.earned, earned_before, "met() mutates 0 AchievementStore.earned entries")
	assert_eq(book.store.meta, meta_before, "met() mutates 0 AchievementStore.meta entries")
	assert_eq(s_rk.rng.state, rng_before, "met() consumes 0 RNG draws")


# ------------------------------------------------------------------------------
# AC-4: Cross-life ngu_can_hoa_than single-tier-per-life lock, disk persistence
#       on fresh == [], empty cond.tiers guard, and song_di_can / di_linh_can
# ------------------------------------------------------------------------------

func test_ac4_cross_life_ngu_can_hoa_than_persistence_and_variant_milestones() -> void:
	var store_path: String = _tmp_file("ngu_can_ach.json")
	var store := AchievementStore.new(store_path)
	var book := Achievements.new(game_data(), store)

	# Helper purities by base_count 1..5
	var tier_purities: Dictionary = {
		1: {"hoa": 80.0},
		2: {"hoa": 60.0, "moc": 60.0},
		3: {"hoa": 50.0, "moc": 50.0, "tho": 50.0},
		4: {"hoa": 40.0, "moc": 40.0, "tho": 40.0, "kim": 40.0},
		5: {"hoa": 30.0, "moc": 30.0, "tho": 30.0, "kim": 30.0, "thuy": 30.0},
	}

	# Self-made (tu_dinh) tier-5 Hóa Thần life records NOTHING
	var s_custom := _mock_session({"birth_mode": "tu_dinh", "realm_index": 4, "purities": tier_purities[5]})
	assert_eq(book.check(s_custom), [], "tu_dinh life earns 0 badges")
	assert_eq(store.meta.get("hoa_than_root_tiers", []), [], "tu_dinh life never writes hoa_than_root_tiers")

	# Cheated Fated tier-5 Hóa Thần life records NOTHING
	var s_cheated := _mock_session({"cheated": true, "realm_index": 4, "purities": tier_purities[5]})
	assert_eq(book.check(s_cheated), [], "cheated life earns 0 badges")
	assert_eq(store.meta.get("hoa_than_root_tiers", []), [], "cheated life never writes hoa_than_root_tiers")

	# Life 1 (Fated, Continue, 1-element root) reaches hoa_than -> locks hoa_than_root_tier = 1, stores [1]
	var s1 := _mock_session({"playthrough_mode": "continue", "realm_index": 4, "age": 200.0, "purities": tier_purities[1], "sect_id": "s1"})
	var fresh1: Array = _ids(book.check(s1))
	assert_true(fresh1.has("hoa_than"), "Life 1 unlocks hoa_than")
	assert_false(fresh1.has("ngu_can_hoa_than"), "Life 1 does not unlock ngu_can_hoa_than")
	assert_eq(int(_get_field(s1.player, "hoa_than_root_tier", 0)), 1, "Life 1 latches hoa_than_root_tier == 1")
	assert_eq(store.meta.get("hoa_than_root_tiers", []), [1], "Life 1 records tier [1]")

	# Eating Linh Căn Quả post-hoa_than in Life 1 to raise base_count 1 -> 5 NEVER adds extra tiers
	for el in ["moc", "tho", "kim", "thuy"]:
		s1.player.linh_can.elements[el] = 40.0
		book.check(s1)
	assert_eq(s1.player.linh_can.base_count(), 5, "Life 1 now has 5 elements post-hoa_than")
	assert_eq(store.meta.get("hoa_than_root_tiers", []), [1], "post-hoa_than root changes never grant extra tiers in same life")
	assert_false(store.has("ngu_can_hoa_than"), "ngu_can_hoa_than cannot be farmed in 1 life")

	# Lives 2, 3, 4 (Fated, Continue, tiers 2, 3, 4): fresh == [] yet meta_changed persists to disk!
	var expected_progress: Array = [[1, 2], [1, 2, 3], [1, 2, 3, 4]]
	for idx in 3:
		var tier: int = idx + 2
		var si := _mock_session({"playthrough_mode": "continue", "realm_index": 4, "age": 200.0, "purities": tier_purities[tier], "sect_id": "s1"})
		var fresh_i: Array = book.check(si)
		assert_eq(fresh_i, [], "Life %d earns fresh == [] (hoa_than already earned)" % tier)
		var reloaded := AchievementStore.new(store_path)
		assert_eq(reloaded.meta.get("hoa_than_root_tiers", []), expected_progress[idx],
			"Life %d persists meta.hoa_than_root_tiers to disk despite fresh == []" % tier)
		assert_false(reloaded.has("ngu_can_hoa_than"), "ngu_can_hoa_than still locked after %d tiers" % tier)

	# Life 5 (Fated, Continue, tier 5): records [1, 2, 3, 4, 5] and unlocks ngu_can_hoa_than!
	var s5 := _mock_session({"playthrough_mode": "continue", "realm_index": 4, "age": 200.0, "purities": tier_purities[5], "sect_id": "s1"})
	var fresh5: Array = _ids(book.check(s5))
	assert_true(fresh5.has("ngu_can_hoa_than"), "Life 5 unlocks ngu_can_hoa_than once all 5 tiers recorded")
	var final_reload := AchievementStore.new(store_path)
	assert_eq(final_reload.meta.get("hoa_than_root_tiers", []), [1, 2, 3, 4, 5], "all 5 tiers persisted on disk")
	assert_true(final_reload.has("ngu_can_hoa_than"), "ngu_can_hoa_than persisted on disk")

	# Edge case: empty cond.tiers == [] evaluates false even when all 5 tiers are recorded
	assert_false(book.met(s5, {"type": "root_tier_mastery", "realm": "hoa_than", "tiers": []}), "empty cond.tiers evaluates false")

	# Variant roots: 2 variants -> song_di_can only; 3 variants -> di_linh_can independently
	var sv := _mock_session({"playthrough_mode": "continue", "realm_index": 0})
	var vbook := Achievements.new(game_data(), AchievementStore.new(""))
	sv.player.linh_can.variants = {"bang": 60.0}
	assert_eq(_ids(vbook.check(sv)), [], "1 variant unlocks neither")
	sv.player.linh_can.variants = {"bang": 60.0, "loi": 60.0}
	var v2: Array = _ids(vbook.check(sv))
	assert_true(v2.has("song_di_can"), "2 variants unlocks song_di_can")
	assert_false(v2.has("di_linh_can"), "2 variants does not unlock di_linh_can")
	sv.player.linh_can.variants = {"bang": 60.0, "loi": 60.0, "phong": 60.0}
	var v3: Array = _ids(vbook.check(sv))
	assert_true(v3.has("di_linh_can"), "3 variants unlocks di_linh_can")
	assert_false(v3.has("song_di_can"), "song_di_can is not re-awarded")
