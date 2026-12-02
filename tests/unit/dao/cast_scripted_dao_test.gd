extends DaoTestSuite
## Unit tests for Authored Cast Dao, Scripted Future Awakenings, `elements_any` requirements,
## and the `npc_has_scripted_dao` / `npc_dao_awaken` Event Engine hooks.

const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")
const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")


func after_test() -> void:
	BuildGenerator.force_gdscript_allocator = false


static func _base_cast_build() -> Dictionary:
	return {
		"root": {"elements": {"kim": 80.0, "hoa": 50.0}},
		"thien_phu": {
			"ngo_tinh": 75, "can_cot": 65, "than_hon": 70,
			"khi_van": 55, "dao_tam": 78, "mi_luc": 60,
		},
		"archetype": "kiem_tu",
		"stage": 0,
		"main": {"tech": "dia_kim", "layer": 6},
		"aux": [],
		"gear": [{"base": "phi_kiem", "grade": 2, "element": "kim"}],
		"tree": {"start": "kim", "targets": []},
		"skills": {},
	}


static func _make_cast_person(key: String, name_s: String, realm_s: String) -> Dictionary:
	return {
		"key": key,
		"name": name_s,
		"sex": "M",
		"born": 1000,
		"realm": realm_s,
	}


# --- 1. DaoWay.meets_requirement with elements_any & _is_open_way -------------------------------

func test_elements_any_requirement_and_open_way_classification() -> void:
	var gd := game_data()
	var dan_way := {
		"id": "synthetic_dan",
		"req": {"elements_any": {"moc": 30, "hoa": 30}},
	}
	assert_false(DaoWay._is_open_way(dan_way), "elements_any Way must not be classified as open")

	var wood_only := TestFixtures.character({"moc": 45.0}, 50, 2, 0)
	assert_true(DaoWay.meets_requirement(wood_only, gd, dan_way), "Wood-only >= 30 passes elements_any {moc, hoa}")

	var fire_only := TestFixtures.character({"hoa": 30.0}, 50, 2, 0)
	assert_true(DaoWay.meets_requirement(fire_only, gd, dan_way), "Fire-only == 30 passes elements_any {moc, hoa}")

	var fire_low := TestFixtures.character({"hoa": 29.0}, 50, 2, 0)
	assert_false(DaoWay.meets_requirement(fire_low, gd, dan_way), "Fire 29 < 30 fails elements_any {moc, hoa}")

	var water_only := TestFixtures.character({"thuy": 90.0}, 50, 2, 0)
	assert_false(DaoWay.meets_requirement(water_only, gd, dan_way), "Water-only fails elements_any {moc, hoa}")

	var open_way := {"id": "synthetic_open", "req": {}}
	assert_true(DaoWay._is_open_way(open_way), "empty req remains open")

	# Live catalog check: if 'dan' is shipped with elements_any, verify real catalog matches
	var live_dan: Dictionary = DaoWay.way(gd, "dan")
	if not live_dan.is_empty():
		assert_false(DaoWay._is_open_way(live_dan), "live 'dan' Way with elements_any is non-open")
		assert_true(DaoWay.meets_requirement(wood_only, gd, live_dan), "Wood-only passes live 'dan' Way")
		assert_true(DaoWay.meets_requirement(fire_only, gd, live_dan), "Fire-only passes live 'dan' Way")
		assert_false(DaoWay.meets_requirement(water_only, gd, live_dan), "Water-only fails live 'dan' Way")

	# Negative validate_catalog check: elements_any entry below dao_req_purity_min (30) is rejected
	var raw_base: Dictionary = gd.file("dao")
	var mutated_ways: Array = []
	for wv in raw_base["ways"]:
		var uw: Dictionary = DaoWay.unpack_way(wv as Dictionary).duplicate(true)
		if str(uw.get("id", "")) == "hoa":
			uw["req"] = {"elements_any": {"moc": 15, "hoa": 30}}
		mutated_ways.append(uw)
	var bad_cat := {
		"schema_version": raw_base["schema_version"],
		"baseline": raw_base["baseline"],
		"constants": (raw_base["constants"] as Dictionary).duplicate(true),
		"ways": mutated_ways,
	}
	var bad_errs: PackedStringArray = DaoWay.validate_catalog(gd, bad_cat)
	var hit_any_err: bool = false
	for e in bad_errs:
		if e.contains("req.elements_any.moc"):
			hit_any_err = true
			break
	assert_true(hit_any_err, "validate_catalog rejects req.elements_any purity < dao_req_purity_min: %s" % str(bad_errs))


# --- 2. DaoWay.resolve_live_way_id --------------------------------------------------------------

func test_resolve_live_way_id_prefers_live_canonical_and_falls_back() -> void:
	var gd := game_data()
	assert_eq(DaoWay.resolve_live_way_id(gd, "kiem", "hoa"), "kiem", "live canonical Way takes precedence over fallback")
	assert_eq(DaoWay.resolve_live_way_id(gd, "unshipped_future_way", "moc"), "moc", "falls back to live alpha_way_id when canonical is absent")
	assert_eq(DaoWay.resolve_live_way_id(gd, "unshipped_future_way", "also_missing"), "", "returns empty when neither canonical nor fallback exists")
	assert_eq(DaoWay.resolve_live_way_id(gd, "", "hoa"), "hoa", "empty way_id uses live fallback")
	assert_eq(DaoWay.resolve_live_way_id(null, "kiem", "hoa"), "", "null GameData safely returns empty")


# --- 3. Character SAVE_VERSION = 3 Additive Serialization & Validation --------------------------

func test_character_scripted_dao_roundtrip_and_empty_omission() -> void:
	# Empty fields omitted on BOTH player and NPC records for byte-identical compatibility
	var npc_empty := Character.new()
	npc_empty.id = "p_empty_npc"
	npc_empty.name = "Lâm Tán Tu"
	npc_empty.is_player = false
	var d_npc_empty: Dictionary = npc_empty.to_dict()
	assert_false(d_npc_empty.has("canonical_dao"), "empty canonical_dao omitted from NPC to_dict")
	assert_false(d_npc_empty.has("dao_facet"), "empty dao_facet omitted from NPC to_dict")
	assert_false(d_npc_empty.has("scripted_dao"), "empty scripted_dao omitted from NPC to_dict")
	assert_eq(Character.validate_dict(d_npc_empty), "", "empty NPC dict passes validate_dict")

	var player_empty := Character.new()
	player_empty.id = "p_empty_player"
	player_empty.name = "Hàn Lập"
	player_empty.is_player = true
	var d_pl_empty: Dictionary = player_empty.to_dict()
	assert_false(d_pl_empty.has("canonical_dao"), "empty canonical_dao omitted from player to_dict")
	assert_false(d_pl_empty.has("dao_facet"), "empty dao_facet omitted from player to_dict")
	assert_false(d_pl_empty.has("scripted_dao"), "empty scripted_dao omitted from player to_dict")
	assert_eq(Character.validate_dict(d_pl_empty), "", "empty player dict passes validate_dict")

	# Populated fields emit, validate, and JSON round-trip cleanly
	var npc := Character.new()
	npc.id = "p_cast_scripted"
	npc.name = "Tô Thanh Lam"
	npc.is_player = false
	npc.canonical_dao = "dan_dao"
	npc.dao_facet = "pill_fire"
	npc.scripted_dao = {
		"way_id": "dan_dao",
		"alpha_way_id": "moc",
		"facet": "pill_fire",
		"trigger": "on_kd_late_or_na",
		"awakened": false,
	}
	var raw: Dictionary = npc.to_dict()
	assert_eq(Character.validate_dict(raw), "", "populated scripted_dao dict passes validate_dict")
	assert_eq(str(raw["canonical_dao"]), "dan_dao")
	assert_eq(str(raw["dao_facet"]), "pill_fire")
	assert_true(raw["scripted_dao"] is Dictionary)

	var parsed: Dictionary = JSON.parse_string(JSON.stringify(raw, "", false, true))
	var restored := Character.from_dict(parsed)
	assert_eq(restored.canonical_dao, "dan_dao", "canonical_dao survives JSON round-trip")
	assert_eq(restored.dao_facet, "pill_fire", "dao_facet survives JSON round-trip")
	assert_eq(restored.scripted_dao, npc.scripted_dao, "scripted_dao survives JSON round-trip")

	# Negative validate_dict checks
	var bad_canon: Dictionary = raw.duplicate(true)
	bad_canon["canonical_dao"] = 123
	assert_true(Character.validate_dict(bad_canon).contains("canonical_dao"), "non-String canonical_dao rejected")

	var bad_facet: Dictionary = raw.duplicate(true)
	bad_facet["dao_facet"] = ["a"]
	assert_true(Character.validate_dict(bad_facet).contains("dao_facet"), "non-String dao_facet rejected")

	var bad_sd: Dictionary = raw.duplicate(true)
	bad_sd["scripted_dao"] = "not_a_dict"
	assert_true(Character.validate_dict(bad_sd).contains("scripted_dao"), "non-Dictionary scripted_dao rejected")


# --- 4. CastBuilds.make() Held vs Scripted Cast Members -----------------------------------------

func test_cast_builds_make_held_and_scripted_cast() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var items := ItemFactory.new(gd)

	# 4a. Held cast member whose canonical_dao IS live in dao.json auto-upgrades from alpha stand-in
	var db_held := WorldDB.new()
	var pid_held: String = db_held.add("people", {"name": "Held Elder"})
	var b_held: Dictionary = _base_cast_build()
	b_held["ways_unlocked"] = ["hoa"]
	b_held["canonical_dao"] = "kiem"
	b_held["dao_facet"] = "intent"
	var p_held: Dictionary = _make_cast_person("probe_held_live", "Kiếm Trưởng Lão", "ket_dan")
	var c_held: Character = CastBuilds.make(gd, tree, db_held, items, BuildGenerator.new(gd, tree, db_held),
		p_held, b_held, pid_held, "", "truong_lao", "", 1200, "101")
	assert_eq(c_held.ways_unlocked, ["kiem"], "live canonical_dao upgrades Held cast member's ways_unlocked")
	assert_eq(c_held.canonical_dao, "kiem")
	assert_eq(c_held.dao_facet, "intent")
	assert_eq(DaoWay.npc_way_facts(db_held, pid_held).size(), 1, "Held cast member logs 1 WorldDB npc_dao_way fact")

	# 4b. Held cast member whose canonical_dao is NOT live falls back to alpha_way_id
	var db_fb := WorldDB.new()
	var pid_fb: String = db_fb.add("people", {"name": "Alpha Fallback Elder"})
	var b_fb: Dictionary = _base_cast_build()
	b_fb["ways_unlocked"] = ["future_unshipped_dao"]
	b_fb["canonical_dao"] = "future_unshipped_dao"
	b_fb["alpha_way_id"] = "hoa"
	b_fb["dao_facet"] = "ember"
	var p_fb: Dictionary = _make_cast_person("probe_held_fallback", "Hỏa Trưởng Lão", "ket_dan")
	var c_fb: Character = CastBuilds.make(gd, tree, db_fb, items, BuildGenerator.new(gd, tree, db_fb),
		p_fb, b_fb, pid_fb, "", "truong_lao", "", 1200, "101")
	assert_eq(c_fb.ways_unlocked, ["hoa"], "unshipped Way in ways_unlocked resolves via alpha_way_id fallback")
	assert_eq(c_fb.canonical_dao, "future_unshipped_dao", "canonical_dao preserved for future upgrade")
	assert_eq(DaoWay.npc_way_facts(db_fb, pid_fb).size(), 1, "Fallback Held cast member logs 1 WorldDB npc_dao_way fact")

	# 4c. Scripted cast member starts Dao-less (ways_unlocked == [], roll_dao_way == false, scripted_dao intact)
	var db_sc := WorldDB.new()
	var pid_sc: String = db_sc.add("people", {"name": "Scripted Disciple"})
	var b_sc: Dictionary = _base_cast_build()
	b_sc["ways_unlocked"] = []
	b_sc["roll_dao_way"] = false
	b_sc["canonical_dao"] = "kiem"
	b_sc["dao_facet"] = "intent"
	b_sc["scripted_dao"] = {
		"way_id": "future_unshipped_dao",
		"alpha_way_id": "kiem",
		"facet": "intent",
		"trigger": "on_kd_late_or_na",
	}
	var p_sc: Dictionary = _make_cast_person("probe_scripted_cast", "Vân Hạc", "ket_dan")
	var c_sc: Character = CastBuilds.make(gd, tree, db_sc, items, BuildGenerator.new(gd, tree, db_sc),
		p_sc, b_sc, pid_sc, "", "noi_mon", "", 1200, "101")
	assert_true(c_sc.ways_unlocked.is_empty(), "Scripted cast member starts with empty ways_unlocked (not upgraded from canonical_dao)")
	assert_eq(str(c_sc.scripted_dao.get("trigger", "")), "on_kd_late_or_na", "scripted_dao preserved on Character")
	assert_eq(DaoWay.npc_way_facts(db_sc, pid_sc).size(), 0, "Scripted cast member writes 0 WorldDB Way facts at start")
	var rec_sc: Dictionary = db_sc.get_record("people", pid_sc)
	assert_true(rec_sc.has("scripted_dao"), "scripted_dao persisted into WorldDB record")
	assert_false(rec_sc.has("ways_unlocked") and not Array(rec_sc["ways_unlocked"]).is_empty(), "WorldDB record has no unlocked Way yet")


# --- 5. BuildGenerator.on_stage_up Scripted Awakening (Native Fast-Path & Slow-Path) ------------

func _run_stage_up_awakening_case(use_slow_path: bool, label: String) -> void:
	BuildGenerator.force_gdscript_allocator = use_slow_path
	var gd := game_data()
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var builds := BuildGenerator.new(gd, tree, db)
	var pid: String = db.add("people", {"name": "KD Scripted"})
	var b: Dictionary = _base_cast_build()
	b["stage"] = 0
	b["ways_unlocked"] = []
	b["roll_dao_way"] = false
	b["scripted_dao"] = {
		"way_id": "future_sword_dao",
		"alpha_way_id": "kiem",
		"facet": "intent",
		"trigger": "on_kd_late_or_na",
	}
	var p: Dictionary = _make_cast_person("probe_kd_stage_" + label, "Tô Kiếm", "ket_dan")
	CastBuilds.make(gd, tree, db, items, builds, p, b, pid, "", "truong_lao", "", 1200, "101")

	# Advance to KD Mid (stage 1) -> must NOT awaken
	var rec: Dictionary = db.get_record("people", pid)
	rec["stage"] = 1
	var res_mid: Dictionary = builds.on_stage_up(pid, "101", 4804, true)
	assert_true(bool(res_mid.ok), "%s: stage 1 on_stage_up succeeded" % label)
	rec = db.get_record("people", pid)
	assert_true(Array(rec.get("ways_unlocked", [])).is_empty(), "%s: KD Mid (stage 1) must NOT awaken on_kd_late_or_na" % label)
	assert_eq(DaoWay.npc_way_facts(db, pid).size(), 0, "%s: 0 npc_dao_way facts at KD Mid" % label)
	var power_mid: float = float(rec.get("power", 0.0))

	# Advance to KD Late (stage 2) -> MUST awaken kiem and write 1 npc_dao_way fact
	rec["stage"] = 2
	var res_late: Dictionary = builds.on_stage_up(pid, "101", 4808, true)
	assert_true(bool(res_late.ok), "%s: stage 2 on_stage_up succeeded" % label)
	rec = db.get_record("people", pid)
	assert_eq(Array(rec.get("ways_unlocked", [])), ["kiem"], "%s: KD Late (stage 2) awakens alpha_way_id 'kiem'" % label)
	assert_eq(str(rec.get("canonical_dao", "")), "future_sword_dao", "%s: canonical_dao populated on awakening" % label)
	assert_eq(str(rec.get("dao_facet", "")), "intent", "%s: dao_facet populated on awakening" % label)
	assert_true(bool(Dictionary(rec.get("scripted_dao", {})).get("awakened", false)), "%s: scripted_dao.awakened marked true" % label)
	assert_eq(DaoWay.npc_way_facts(db, pid).size(), 1, "%s: exactly 1 WorldDB npc_dao_way fact logged" % label)
	assert_true(float(rec.get("power", 0.0)) > power_mid, "%s: power refreshed upward after stage-up + Way awakening" % label)

	# Subsequent stage-up (stage 3) -> must NOT duplicate facts or re-awaken
	rec["stage"] = 3
	builds.on_stage_up(pid, "101", 4812, true)
	assert_eq(DaoWay.npc_way_facts(db, pid).size(), 1, "%s: stage 3 does not duplicate npc_dao_way fact" % label)


func test_on_stage_up_awakens_kd_late_fast_and_slow_paths() -> void:
	_run_stage_up_awakening_case(false, "fast")
	_run_stage_up_awakening_case(true, "slow")


# --- 6. BuildGenerator.on_breakthrough Scripted Awakening (No Random RNG Roll) ------------------

func test_on_breakthrough_awakens_na_scripted_without_random_roll() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var builds := BuildGenerator.new(gd, tree, db)
	var pid: String = db.add("people", {"name": "NA Scripted"})
	var b: Dictionary = _base_cast_build()
	b["stage"] = 3
	b["ways_unlocked"] = []
	b["roll_dao_way"] = false
	b["scripted_dao"] = {
		"way_id": "hoa",
		"alpha_way_id": "kim",
		"facet": "flame_heart",
		"trigger": "on_na_breakthrough",
	}
	var p: Dictionary = _make_cast_person("probe_na_scripted", "Lục Viêm", "truc_co")
	CastBuilds.make(gd, tree, db, items, builds, p, b, pid, "", "noi_mon", "", 1200, "42")

	# Breakthrough 1 -> 2 (Core Formation): must NOT randomly roll a Way because NPC has scripted_dao (on_na_breakthrough)
	for seed_try in ["seed_a", "seed_b", "seed_c"]:
		var rec_cf: Dictionary = db.get_record("people", pid)
		rec_cf["realm_index"] = 2
		rec_cf["stage"] = 0
		rec_cf["level"] = Ladder.stage_first_level(gd, 2, 0)
		builds.on_breakthrough(pid, seed_try, 4820, true)
		var after_cf: Dictionary = db.get_record("people", pid)
		assert_true(Array(after_cf.get("ways_unlocked", [])).is_empty(), "on_na_breakthrough NPC must NOT roll random Way at Core Formation (%s)" % seed_try)
		assert_eq(DaoWay.npc_way_facts(db, pid).size(), 0, "0 facts before Nguyên Anh breakthrough")

	# Breakthrough 2 -> 3 (Nguyên Anh): deterministically awakens canonical live Way "hoa"
	var rec_na: Dictionary = db.get_record("people", pid)
	rec_na["realm_index"] = 3
	rec_na["stage"] = 0
	rec_na["level"] = Ladder.stage_first_level(gd, 3, 0)
	builds.on_breakthrough(pid, "seed_a", 4840, true)
	var after_na: Dictionary = db.get_record("people", pid)
	assert_eq(Array(after_na.get("ways_unlocked", [])), ["hoa"], "Nguyên Anh breakthrough deterministically awakens 'hoa'")
	assert_eq(str(after_na.get("canonical_dao", "")), "hoa")
	assert_eq(str(after_na.get("dao_facet", "")), "flame_heart")
	assert_true(bool(Dictionary(after_na.get("scripted_dao", {})).get("awakened", false)))
	var facts: Array = DaoWay.npc_way_facts(db, pid)
	assert_eq(facts.size(), 1, "Nguyên Anh scripted awakening logs exactly 1 WorldDB npc_dao_way fact")
	assert_eq(str(Dictionary((facts[0] as Dictionary).get("data", {})).get("way_id", "")), "hoa")


# --- 7. Event Condition npc_has_scripted_dao, Effect npc_dao_awaken & Validator -----------------

func test_event_condition_effect_and_validator_for_scripted_dao() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var tree := TestFixtures.tree()
	var builds := BuildGenerator.new(gd, tree, db)
	var items := ItemFactory.new(gd)

	# 7a. EventDataValidator accepts valid npc_has_scripted_dao & npc_dao_awaken, rejects invalid scope
	var valid_ev := {
		"id": "ev_test_scripted_dao_ok",
		"kind": "hook",
		"hook": "on_talk",
		"weight": 5.0,
		"place_kinds": ["any"],
		"conditions": {"type": "npc_has_scripted_dao", "scope": "other"},
		"title": "Ngộ Đạo Cơ Duyên",
		"text": "{other} chợt tĩnh tọa lĩnh ngộ.",
		"log": "{other} ngộ đạo.",
		"choices": [
			{
				"label": "Hộ pháp",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "{other} thành công lĩnh ngộ.", "effects": [{"type": "npc_dao_awaken", "scope": "other"}]},
			},
			{
				"label": "Rời đi",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi lặng lẽ rời đi.", "effects": []},
			},
		],
	}
	var errs_ok: Array[String] = []
	var warns_ok: Array[String] = []
	_EventDataValidator.validate_event_record(valid_ev, "events_hooks", gd, errs_ok, warns_ok)
	assert_eq(errs_ok, [], "valid npc_has_scripted_dao + npc_dao_awaken record validates cleanly: %s" % str(errs_ok))

	var bad_scope_ev: Dictionary = valid_ev.duplicate(true)
	bad_scope_ev["id"] = "ev_test_scripted_dao_bad_scope"
	bad_scope_ev["conditions"] = {"type": "npc_has_scripted_dao", "scope": "world"}
	(bad_scope_ev["choices"][0]["success"]["effects"][0] as Dictionary)["scope"] = ""
	var errs_bad: Array[String] = []
	var warns_bad: Array[String] = []
	_EventDataValidator.validate_event_record(bad_scope_ev, "events_hooks", gd, errs_bad, warns_bad)
	assert_true(errs_bad.any(func(s): return s.contains("npc_has_scripted_dao")), "invalid condition scope rejected: %s" % str(errs_bad))
	assert_true(errs_bad.any(func(s): return s.contains("npc_dao_awaken")), "empty effect scope rejected: %s" % str(errs_bad))

	# 7b. Runtime EventConditions.evaluate + EventResolver.resolve
	var player := TestFixtures.character({"kim": 60.0}, 60, 2, 0)
	player.id = "p_player"
	player.name = "Lâm Phong"
	player.is_player = true
	db.put("people", player.to_dict())

	var npc_id: String = db.add("people", {"name": "Trần Huyên"})
	var b_npc: Dictionary = _base_cast_build()
	b_npc["ways_unlocked"] = []
	b_npc["roll_dao_way"] = false
	b_npc["scripted_dao"] = {
		"way_id": "future_alchemy_way",
		"alpha_way_id": "moc",
		"facet": "herb_spirit",
		"trigger": "event_only",
	}
	CastBuilds.make(gd, tree, db, items, builds, _make_cast_person("probe_ev_npc", "Trần Huyên", "truc_co"),
		b_npc, npc_id, "", "noi_mon", "", 1200, "101")
	var npc_rec: Dictionary = db.get_record("people", npc_id)

	var env := {
		"root": db.get_record("people", player.id),
		"other": npc_rec,
		"place": {},
		"sect": {},
		"story": {},
		"now_season": 4810,
		"year": 1202,
		"season": 2,
		"edge": false,
		"co_duyen_left": 0,
		"biome": "",
		"travel_mode": "",
		"extra": {},
	}
	assert_true(_EventConditions.evaluate({"type": "npc_has_scripted_dao"}, env, gd, db),
		"npc_has_scripted_dao is true before awakening (default scope 'other')")
	assert_false(_EventConditions.evaluate({"type": "npc_has_scripted_dao", "scope": "root"}, env, gd, db),
		"npc_has_scripted_dao is false for player root")

	var resolver := EventResolver.new(gd, db, builds, items)
	var runtime_ev := {
		"id": "ev_test_scripted_dao_ok",
		"title": "Ngộ Đạo Cơ Duyên",
		"npc_id": npc_id,
		"choices": valid_ev["choices"],
	}
	var res: Dictionary = resolver.resolve(player, StatSheet.build(player, gd, db, tree), rng(777), runtime_ev, 0, {
		"year": 1202, "season": 2, "now_season": 4810,
	})
	assert_true(bool(res.success), "event choice resolved successfully")
	var lines: Array = Array(res.lines)
	assert_true(lines.any(func(l): return str(l).contains("Trần Huyên")), "outcome line names awakened NPC: %s" % str(lines))

	var updated_npc: Dictionary = db.get_record("people", npc_id)
	assert_eq(Array(updated_npc.get("ways_unlocked", [])), ["moc"], "npc_dao_awaken forces scripted awakening via alpha_way_id 'moc'")
	assert_true(bool(Dictionary(updated_npc.get("scripted_dao", {})).get("awakened", false)), "scripted_dao.awakened set to true")
	assert_eq(DaoWay.npc_way_facts(db, npc_id).size(), 1, "npc_dao_awaken writes 1 WorldDB npc_dao_way fact")

	# Re-evaluating npc_has_scripted_dao now returns false (reads live WorldDB record)
	assert_false(_EventConditions.evaluate({"type": "npc_has_scripted_dao"}, env, gd, db),
		"npc_has_scripted_dao becomes false immediately after awakening")


# --- 8. DaoWay.meets_requirement with elements_at_least & variant (phong/bang/loi) --------------

func test_elements_at_least_requirement_and_catalog_validation() -> void:
	var gd := game_data()
	var ngu_hanh_way := {
		"id": "synthetic_ngu_hanh",
		"req": {"elements_at_least": {"count": 3, "purity": 30}},
	}
	assert_false(DaoWay._is_open_way(ngu_hanh_way), "elements_at_least Way must not be classified as open")

	var tri_exact := TestFixtures.character({"kim": 40.0, "moc": 35.0, "thuy": 30.0}, 50, 2, 0)
	assert_true(DaoWay.meets_requirement(tri_exact, gd, ngu_hanh_way),
		"3 base elements >= 30 satisfies elements_at_least {count: 3, purity: 30}")

	var five_elem := TestFixtures.character({"kim": 35.0, "moc": 35.0, "thuy": 35.0, "hoa": 35.0, "tho": 35.0}, 50, 2, 0)
	assert_true(DaoWay.meets_requirement(five_elem, gd, ngu_hanh_way),
		"5 base elements >= 30 satisfies elements_at_least {count: 3, purity: 30}")

	var two_plus_low := TestFixtures.character({"kim": 60.0, "moc": 45.0, "thuy": 29.0}, 50, 2, 0)
	assert_false(DaoWay.meets_requirement(two_plus_low, gd, ngu_hanh_way),
		"2 base elements >= 30 and 1 at 29 fails elements_at_least {count: 3, purity: 30}")

	# Variant roots must not count toward the 5 base elements
	var two_plus_variant := TestFixtures.character({"kim": 60.0, "moc": 45.0}, 50, 2, 0)
	two_plus_variant.linh_can.variants["phong"] = 80.0
	assert_false(DaoWay.meets_requirement(two_plus_variant, gd, ngu_hanh_way),
		"Variant root does not count as a 3rd base element for elements_at_least")

	# Negative validate_catalog check: elements_at_least purity < dao_req_purity_min or count out of [1, 5] rejected
	var raw_base: Dictionary = gd.file("dao")
	var mutated_ways: Array = []
	for wv in raw_base["ways"]:
		var uw: Dictionary = DaoWay.unpack_way(wv as Dictionary).duplicate(true)
		if str(uw.get("id", "")) == "hoa":
			uw["req"] = {"elements_at_least": {"count": 6, "purity": 15}}
		mutated_ways.append(uw)
	var bad_cat := {
		"schema_version": raw_base["schema_version"],
		"baseline": raw_base["baseline"],
		"constants": (raw_base["constants"] as Dictionary).duplicate(true),
		"ways": mutated_ways,
	}
	var bad_errs: PackedStringArray = DaoWay.validate_catalog(gd, bad_cat)
	var hit_cnt: bool = false
	var hit_pur: bool = false
	for e in bad_errs:
		if e.contains("req.elements_at_least.count"):
			hit_cnt = true
		if e.contains("req.elements_at_least.purity"):
			hit_pur = true
	assert_true(hit_cnt, "validate_catalog rejects req.elements_at_least.count outside [1, 5]: %s" % str(bad_errs))
	assert_true(hit_pur, "validate_catalog rejects req.elements_at_least.purity < dao_req_purity_min: %s" % str(bad_errs))


func test_variant_requirement_phong_bang_loi() -> void:
	var gd := game_data()
	var phong_singular := {"id": "synthetic_phong_s", "req": {"variant": {"phong": 30}}}
	var phong_plural := {"id": "synthetic_phong_p", "req": {"variants": {"phong": 30}}}
	var bang_way := {"id": "synthetic_bang", "req": {"variants": {"bang": 30}}}
	var loi_way := {"id": "synthetic_loi", "req": {"variants": {"loi": 30}}}

	assert_false(DaoWay._is_open_way(phong_singular), "req.variant Way is non-open")
	assert_false(DaoWay._is_open_way(phong_plural), "req.variants Way is non-open")

	var wind_ok := TestFixtures.character({"moc": 50.0, "thuy": 50.0}, 50, 2, 0)
	wind_ok.linh_can.variants["phong"] = 30.0
	assert_true(DaoWay.meets_requirement(wind_ok, gd, phong_singular), "phong == 30 passes req.variant {phong: 30}")
	assert_true(DaoWay.meets_requirement(wind_ok, gd, phong_plural), "phong == 30 passes req.variants {phong: 30}")
	assert_false(DaoWay.meets_requirement(wind_ok, gd, bang_way), "phong-only fails bang variant req")
	assert_false(DaoWay.meets_requirement(wind_ok, gd, loi_way), "phong-only fails loi variant req")

	var wind_low := TestFixtures.character({"moc": 50.0, "thuy": 50.0}, 50, 2, 0)
	wind_low.linh_can.variants["phong"] = 29.0
	assert_false(DaoWay.meets_requirement(wind_low, gd, phong_singular), "phong 29 < 30 fails req.variant {phong: 30}")

	var no_variant := TestFixtures.character({"moc": 80.0, "thuy": 80.0}, 50, 2, 0)
	assert_false(DaoWay.meets_requirement(no_variant, gd, phong_singular), "missing phong variant fails req.variant {phong: 30}")

	var ice_and_thunder := TestFixtures.character({"kim": 60.0, "thuy": 60.0}, 50, 2, 0)
	ice_and_thunder.linh_can.variants["bang"] = 45.0
	ice_and_thunder.linh_can.variants["loi"] = 50.0
	assert_true(DaoWay.meets_requirement(ice_and_thunder, gd, bang_way), "bang == 45 passes req.variants {bang: 30}")
	assert_true(DaoWay.meets_requirement(ice_and_thunder, gd, loi_way), "loi == 50 passes req.variants {loi: 30}")
	assert_false(DaoWay.meets_requirement(ice_and_thunder, gd, phong_singular), "bang+loi without phong fails phong req")


# --- 9. Packed Way Art Col 8 Decoding & DaoWay.held_arts (Cầm: Song of Heaven's Pipes) ----------

func test_cam_packed_art_column_decodes_and_held_arts_returns_song_of_heavens_pipes() -> void:
	var gd := game_data()
	var cam_nodes: Array = DaoWay.way_nodes(gd, "cam")
	assert_false(cam_nodes.is_empty(), "cam Way loads nodes")

	var art_node: Dictionary = {}
	var art_node_count: int = 0
	for nv in cam_nodes:
		var n: Dictionary = nv as Dictionary
		if n.has("art") and str(n["art"]) != "":
			art_node = n
			art_node_count += 1
	assert_eq(art_node_count, 1, "cam carries exactly 1 Way art node")
	assert_eq(str(art_node.get("art", "")), "song-of-heavens-pipes", "col 8 unpacks art == 'song-of-heavens-pipes'")
	assert_eq(str(art_node.get("kind", "")), "notable", "Song of Heaven's Pipes node is a notable")
	assert_eq(str(art_node.get("facet", "")), "cam_day", "Song of Heaven's Pipes sits in cam_day facet")
	assert_false(art_node.has("effect"), "AC-DAO-28 art notable does not also carry an Effect key")

	var lib_arts: Dictionary = gd.file("combat_library").get("arts", {})
	assert_true(lib_arts.has("song-of-heavens-pipes"), "song-of-heavens-pipes exists in combat_library.json")
	var art_rec: Dictionary = lib_arts["song-of-heavens-pipes"] as Dictionary
	assert_near(float(art_rec.get("soul_part", 0.0)), 0.30, 1e-6, "song-of-heavens-pipes soul_part == 0.30")
	assert_near(float(art_rec.get("cost_share", 0.0)), 0.08, 1e-6, "song-of-heavens-pipes cost_share == 0.08")
	assert_near(float(art_rec.get("cooldown", 0.0)), 6.0, 1e-6, "song-of-heavens-pipes cooldown == 6.0")
	var art_tags: Array = Array(art_rec.get("tags", []))
	assert_true(art_tags.has("song") and art_tags.has("force") and art_tags.has("soul"),
		"song-of-heavens-pipes carries tags [song, force, soul]: %s" % str(art_tags))

	var feint_count: int = 0
	var forbidden_count: int = 0
	for aid in lib_arts:
		var t_arr: Array = Array((lib_arts[aid] as Dictionary).get("tags", []))
		if t_arr.has("feint"):
			feint_count += 1
		if t_arr.has("forbidden"):
			forbidden_count += 1
	assert_true(feint_count >= 2, "combat_library exposes starter feint arts (got %d)" % feint_count)
	assert_true(forbidden_count >= 3, "combat_library exposes forbidden arts (got %d)" % forbidden_count)

	var c := TestFixtures.character({"kim": 60.0}, 60, 2, 0)
	c.is_player = true
	c.ways_unlocked = ["cam"]
	c.way_nodes_open = {"cam": [0]}
	assert_eq(DaoWay.held_arts(c, gd), [], "held_arts is empty before unlocking Song of Heaven's Pipes node")

	c.way_nodes_open = {"cam": [0, int(art_node["id"])]}
	assert_eq(DaoWay.held_arts(c, gd), ["song-of-heavens-pipes"],
		"DaoWay.held_arts returns ['song-of-heavens-pipes'] once Cầm's art node is unlocked")

