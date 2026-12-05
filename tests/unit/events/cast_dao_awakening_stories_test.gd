extends DaoTestSuite
## Unit & runtime verification suite for all 69 Playable Cast Đạo Scripted Awakening Stories
## authored in `assets/data/events_stories.json` against `design/world/cast_dao.json`,
## `assets/data/events_budgets.json`, `EventDataValidator`, `EventEngine`, and `EventResolver`.

const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")
const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")
const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _EventEngine = preload("res://src/gameplay/events/event_engine.gd")

const CAST_DAO_PATH := "res://design/world/cast_dao.json"


func _load_cast_dao() -> Dictionary:
	var txt: String = FileAccess.get_file_as_string(CAST_DAO_PATH)
	assert_false(txt.is_empty(), "design/world/cast_dao.json must be readable")
	var parsed: Variant = JSON.parse_string(txt)
	assert_true(parsed is Dictionary, "design/world/cast_dao.json must parse as Dictionary")
	return parsed as Dictionary


func _mini_world(cast_key: String, npc_name: String, sect_key: String, scripted_dao: Dictionary, seed_v: int = 9001) -> Dictionary:
	var gd := GameData.load_from("res://assets/data")
	var db := WorldDB.new()
	var reg_id: String = db.add("regions", {"name": "Thanh Châu", "continent_id": 1, "places": []})
	var p1_id: String = db.add("places", {
		"name": "Tằng Loan Phong",
		"type": "son",
		"kind": "peak",
		"region_id": reg_id,
		"danger": 2,
		"density": 1.0,
		"links": [],
		"qi": {"density": 1.0, "shares": {}},
	})
	var s1_id: String = ""
	if sect_key != "":
		s1_id = db.add("sects", {
			"name": "Tông Môn Thử",
			"key": sect_key,
			"kind": "great",
			"status": "active",
			"alignment": "chinh",
			"hq_place_id": p1_id,
			"region_id": reg_id,
			"members": [],
			"treasury": 5000,
			"loyalty": 60.0,
			"attitude": {},
		})
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)

	var c := Character.new()
	c.id = db.add("people", {
		"name": "Lâm Phong",
		"alive": true,
		"is_player": true,
		"realm_index": 2,
		"stage": 0,
		"location_id": p1_id,
		"sect_id": s1_id,
		"sect_rank": "noi_mon" if s1_id != "" else "",
		"age": 80.0,
		"linh_thach": 500,
		"thien_phu": {"ngo_tinh": 75, "can_cot": 60, "than_hon": 65, "khi_van": 60, "dao_tam": 75, "mi_luc": 75},
	})
	c.name = "Lâm Phong"
	c.realm_index = 2
	c.stage = 0
	c.level = int(Ladder.band(gd, 2)[0])
	c.location_id = p1_id
	c.sect_id = s1_id
	c.sect_rank = "noi_mon" if s1_id != "" else ""
	c.linh_thach = 500
	c.vitality = 1.0
	c.tam_ma = 20.0
	c.thien_phu = {"ngo_tinh": 75, "can_cot": 60, "than_hon": 65, "khi_van": 60, "dao_tam": 75, "mi_luc": 75}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"moc": 60.0, "hoa": 60.0}
	db.put("people", c.to_dict())
	db.get_record("people", c.id)["is_player"] = true

	var npc_id: String = db.add("people", {
		"name": npc_name,
		"cast_key": cast_key,
		"archetype": "refiner",
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 2,
		"stage": 0,
		"location_id": p1_id,
		"sect_id": s1_id,
		"age": 120.0,
		"attitude": 10,
		"linh_thach": 1000.0,
		"ways_unlocked": [],
		"canonical_dao": "",
		"dao_facet": "",
		"scripted_dao": scripted_dao.duplicate(true),
		"npc_traits": {},
		"thien_phu": {"ngo_tinh": 60, "can_cot": 55, "than_hon": 60, "khi_van": 50, "dao_tam": 60, "mi_luc": 50},
		"linh_can": {"moc": 50.0, "hoa": 50.0},
	})

	var sheet := StatSheet.build(c, gd, db, null)
	var eng := _EventEngine.new(gd, db, builds)
	return {
		"gd": gd,
		"db": db,
		"builds": builds,
		"c": c,
		"sheet": sheet,
		"eng": eng,
		"npc_id": npc_id,
		"p1": p1_id,
		"s1": s1_id,
		"rng": rng(seed_v),
	}


# --- 1. Full Dataset Validation & Budget Compliance ----------------------------------------------

func test_validator_passes_with_zero_errors_and_zero_warnings_after_69_awakening_stories() -> void:
	var gd := game_data()
	var res: Dictionary = _EventDataValidator.validate_all(gd)
	assert_true(bool(res.ok), "EventDataValidator.validate_all must succeed: %s" % str(res.errors))
	assert_eq(res.errors, [], "EventDataValidator must report 0 errors")
	assert_eq(res.warnings, [], "EventDataValidator must report 0 warnings: %s" % str(res.warnings))

	var stories_doc: Dictionary = gd.file("events_stories")
	assert_eq(Array(stories_doc.get("stories", [])).size(), 176, "events_stories.json has 10 original + 69 awakening + 10 Dao lineage + 3 Thien Xu + 10 young seeds + 10 heroines + 12 romance sequels + 10 seed sequels + 10 ensemble sagas + 8 arrival stories + 8 world-era sagas + 16 post-dao_lu chapters = 176 stories")
	assert_eq(Array(stories_doc.get("events", [])).size(), 443, "events_stories.json has 30 original + 69 awakening + 20 Dao lineage + 9 Thien Xu + 36 young seeds + 35 heroines + 40 romance sequels + 34 seed sequels + 38 ensemble saga events + 30 arrival story events + 30 world-era saga events + 24 branching epic mid-stage events + 48 post-dao_lu chapter events = 443 events")


func test_all_69_scripted_cast_dao_stories_match_spec_and_budgets() -> void:
	var gd := game_data()
	var budgets: Dictionary = gd.budgets()
	var stories_doc: Dictionary = gd.file("events_stories")
	var history_doc: Dictionary = gd.file("world_history")
	var cast_dao: Dictionary = _load_cast_dao()
	var daos: Dictionary = Dictionary(cast_dao.get("daos", {}))

	var max_name: int = int(budgets.get("max_name_chars", 40))
	var max_title: int = int(budgets.get("max_title_chars", 80))
	var max_text: int = int(budgets.get("max_text_chars", 900))
	var min_choices: int = int(budgets.get("min_choices", 2))
	var max_choices: int = int(budgets.get("max_choices", 4))
	var max_fx: int = int(budgets.get("max_effects_per_outcome", 3))

	var story_by_id := {}
	for st in Array(stories_doc.get("stories", [])):
		if st is Dictionary:
			story_by_id[str((st as Dictionary).get("id", ""))] = st as Dictionary

	var event_by_id := {}
	for ev in Array(stories_doc.get("events", [])):
		if ev is Dictionary:
			event_by_id[str((ev as Dictionary).get("id", ""))] = ev as Dictionary

	var wh_keys := {}
	for p in Array(history_doc.get("people", [])):
		if p is Dictionary:
			wh_keys[str((p as Dictionary).get("key", ""))] = true

	var scripted_count: int = 0
	var seen_names := {}
	var seen_titles := {}
	var seen_texts := {}

	for k_v in daos.keys():
		var key: String = str(k_v)
		var info: Dictionary = Dictionary(daos[key])
		if str(info.get("start_state", "")) != "scripted":
			continue
		scripted_count += 1
		assert_true(wh_keys.has(key), "scripted key '%s' must exist in world_history.json" % key)

		var sid: String = "story_dao_awaken_" + key
		var eid: String = "st_dao_awaken_" + key
		assert_true(story_by_id.has(sid), "missing story '%s'" % sid)
		assert_true(event_by_id.has(eid), "missing event '%s'" % eid)

		var st: Dictionary = story_by_id[sid]
		var ev: Dictionary = event_by_id[eid]

		# Story flags & budgets
		assert_true(bool(st.get("once_per_world", false)), "%s: once_per_world must be true" % sid)
		assert_false(bool(st.get("priority", true)), "%s: priority must be false" % sid)
		assert_false(bool(st.get("npc_capable", true)), "%s: npc_capable must be false" % sid)
		assert_near(float(st.get("budget_mult", 0.0)), 1.5, 0.001, "%s: budget_mult must be 1.5" % sid)
		assert_eq(int(st.get("items_max", -1)), 0, "%s: items_max must be 0" % sid)
		assert_eq(int(st.get("timeout_seasons", 0)), 16, "%s: timeout_seasons must be 16" % sid)

		# Story name & uniqueness
		var sname: String = str(st.get("name", ""))
		assert_true(sname.length() > 0 and sname.length() <= max_name, "%s: name len %d > %d" % [sid, sname.length(), max_name])
		assert_false(seen_names.has(sname), "%s: duplicate story name '%s'" % [sid, sname])
		seen_names[sname] = true

		# Scopes match cast_key + sect (iff non-empty)
		var scopes: Dictionary = Dictionary(st.get("scopes", {}))
		var other_sc: Dictionary = Dictionary(scopes.get("other", {}))
		assert_eq(str(other_sc.get("mode", "")), "cast_key", "%s: scopes.other.mode" % sid)
		assert_eq(str(other_sc.get("key", "")), key, "%s: scopes.other.key" % sid)
		var sect_key: String = str(info.get("sect", "")).strip_edges()
		if sect_key != "":
			var sect_sc: Dictionary = Dictionary(scopes.get("sect", {}))
			assert_eq(str(sect_sc.get("mode", "")), "named_key", "%s: scopes.sect.mode" % sid)
			assert_eq(str(sect_sc.get("key", "")), sect_key, "%s: scopes.sect.key" % sid)
		else:
			assert_false(scopes.has("sect"), "%s: sectless cast must omit scopes.sect" % sid)

		assert_eq(Array(st.get("required_living_scopes", [])), ["other"], "%s: required_living_scopes" % sid)
		assert_true(Array(st.get("fail_flags", [])).has(sid + ".abandoned"), "%s: fail_flags" % sid)

		# Single stage referencing st_dao_awaken_<key> with end: "done"
		var stages: Array = Array(st.get("stages", []))
		assert_eq(stages.size(), 1, "%s: must have 1 stage" % sid)
		var stg0: Dictionary = Dictionary(stages[0])
		assert_eq(str(stg0.get("id", "")), "s1_awakening", "%s: stage id" % sid)
		assert_eq(str(stg0.get("event_id", "")), eid, "%s: stage event_id" % sid)
		assert_eq(str(stg0.get("end", "")), "done", "%s: stage end" % sid)
		assert_eq(str(Dictionary(stg0.get("conditions", {})).get("type", "")), "npc_has_scripted_dao", "%s: stage condition" % sid)

		# Event prose budgets & uniqueness
		var title: String = str(ev.get("title", ""))
		var body: String = str(ev.get("text", ""))
		var ev_log: String = str(ev.get("log", ""))
		assert_true(title.length() > 0 and title.length() <= max_title, "%s: title len %d > %d" % [eid, title.length(), max_title])
		assert_true(body.length() > 0 and body.length() <= max_text, "%s: text len %d > %d" % [eid, body.length(), max_text])
		assert_true(ev_log.length() > 0 and ev_log.length() <= max_text, "%s: log len %d > %d" % [eid, ev_log.length(), max_text])
		assert_false(seen_titles.has(title), "%s: duplicate event title" % eid)
		assert_false(seen_texts.has(body), "%s: duplicate event text" % eid)
		seen_titles[title] = true
		seen_texts[body] = true

		assert_false(body.contains("%s") or body.contains("%d"), "%s: printf specifier forbidden" % eid)
		for lk in ["log_done", "log_failed", "log_timeout"]:
			var ltxt: String = str(st.get(lk, ""))
			assert_false(ltxt.contains("{other}") or ltxt.contains("{place}") or ltxt.contains("%s"),
				"%s.%s: invalid placeholder or printf specifier: %s" % [sid, lk, ltxt])

		# Choices, effects, and npc_dao_awaken coverage
		var choices: Array = Array(ev.get("choices", []))
		assert_true(choices.size() >= min_choices and choices.size() <= max_choices,
			"%s: choice count %d outside %d..%d" % [eid, choices.size(), min_choices, max_choices])
		var has_awaken: bool = false
		for ci in choices.size():
			var ch: Dictionary = Dictionary(choices[ci])
			var lbl: String = str(ch.get("label", ""))
			assert_true(lbl.length() > 0 and lbl.length() <= max_title, "%s ch%d: label len %d > %d" % [eid, ci, lbl.length(), max_title])
			for bk in ["success", "failure"]:
				if not ch.has(bk):
					continue
				var out: Dictionary = Dictionary(ch[bk])
				var otxt: String = str(out.get("text", ""))
				assert_true(otxt.length() > 0 and otxt.length() <= max_text, "%s ch%d.%s: text len %d" % [eid, ci, bk, otxt.length()])
				var fxs: Array = Array(out.get("effects", []))
				assert_true(fxs.size() <= max_fx, "%s ch%d.%s: effects %d > %d" % [eid, ci, bk, fxs.size(), max_fx])
				for fx in fxs:
					if fx is Dictionary and str((fx as Dictionary).get("type", "")) == "npc_dao_awaken":
						has_awaken = true
		assert_true(has_awaken, "%s: must contain npc_dao_awaken effect" % eid)

	assert_eq(scripted_count, 69, "design/world/cast_dao.json must have exactly 69 scripted cast members")


# --- 2. End-to-End Runtime Execution: Hook -> Materialize -> EventResolver -> DaoWay -------------

func test_end_to_end_scripted_awakening_via_event_engine_and_resolver() -> void:
	var sd := {
		"way_id": "cam",
		"alpha_way_id": "thoi",
		"facet": "Vô Thanh (Silence)",
		"trigger": "on_kd_late_or_na",
		"awakened": false,
	}
	var w: Dictionary = _mini_world("nguy_tram_am", "Ngụy Trầm Âm", "minh_loan", sd, 9010)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var eng: _EventEngine = w.eng
	var npc_id: String = str(w.npc_id)

	var env_before := {"root": db.get_record("people", c.id), "other": db.get_record("people", npc_id)}
	assert_true(_EventConditions.evaluate({"type": "npc_has_scripted_dao", "scope": "other"}, env_before, gd, db),
		"precondition: npc_has_scripted_dao is true before awakening")
	assert_eq(DaoWay.npc_way_facts(db, npc_id).size(), 0, "precondition: zero npc_dao_way facts before awakening")

	# Raise on_talk hook bound to Ngụy Trầm Âm -> starts story_dao_awaken_nguy_tram_am & fires st_dao_awaken_nguy_tram_am
	var hres: Dictionary = eng.raise_hook("on_talk", c, sheet, w.rng, {
		"other_id": npc_id,
		"year": 1205,
		"season": 1,
		"chance_override": 1.0,
	})
	assert_true(bool(hres.get("ok", false)) and bool(hres.get("fired", false)), "on_talk hook fired awakening story")
	assert_eq(str(hres.get("story_started", "")), "story_dao_awaken_nguy_tram_am", "started exact cast awakening story")
	var ev: Dictionary = Dictionary(hres.get("event", {}))
	assert_eq(str(ev.get("template_id", "")), "st_dao_awaken_nguy_tram_am", "materialized st_dao_awaken_nguy_tram_am")
	assert_eq(str(ev.get("npc_id", "")), npc_id, "event.npc_id bound to Ngụy Trầm Âm")
	assert_false(str(ev.get("text", "")).contains("{") or str(ev.get("text", "")).contains("}"),
		"zero unreplaced placeholders in rendered event text")

	# Resolve Choice 0 (Aid / Guide) through EventEngine + EventResolver
	var rres: Dictionary = eng.resolve_event(c, sheet, w.rng, ev, 0, 1205, 1)
	assert_true(Array(rres.get("lines", [])).any(func(l): return str(l).contains("awakens The Way")),
		"EventResolver reported npc_dao_awaken line: %s" % str(rres.get("lines", [])))

	var npc_after: Dictionary = db.get_record("people", npc_id)
	assert_false(Array(npc_after.get("ways_unlocked", [])).is_empty(), "NPC ways_unlocked populated after awakening")
	assert_eq(str(npc_after.get("canonical_dao", "")), "cam", "canonical_dao preserved as 'cam'")
	assert_true(bool(Dictionary(npc_after.get("scripted_dao", {})).get("awakened", false)), "scripted_dao.awakened flipped to true")

	var facts: Array = DaoWay.npc_way_facts(db, npc_id)
	assert_eq(facts.size(), 1, "exactly 1 WorldDB 'npc_dao_way' fact written")

	var env_after := {"root": db.get_record("people", c.id), "other": npc_after}
	assert_false(_EventConditions.evaluate({"type": "npc_has_scripted_dao", "scope": "other"}, env_after, gd, db),
		"npc_has_scripted_dao flips to false after awakening")

	var sinst: String = str(ev.get("story_instance_id", ""))
	assert_eq(str(_EventStore.get_story(db, sinst).get("status", "")), "done", "1-stage awakening story auto-closed as 'done'")


func test_step_back_choice_abandons_story_without_forcing_awakening() -> void:
	var sd := {
		"way_id": "bo_de",
		"alpha_way_id": "moc",
		"facet": "Thiện Hạnh (Good Deeds)",
		"trigger": "on_kd_late_or_na",
		"awakened": false,
	}
	var w: Dictionary = _mini_world("dien_phong_nien", "Điền Phong Niên", "phuong_minh", sd, 9020)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var eng: _EventEngine = w.eng
	var npc_id: String = str(w.npc_id)

	var hres: Dictionary = eng.raise_hook("on_talk", c, sheet, w.rng, {
		"other_id": npc_id,
		"year": 1206,
		"season": 0,
		"chance_override": 1.0,
	})
	assert_eq(str(hres.get("story_started", "")), "story_dao_awaken_dien_phong_nien")
	var ev: Dictionary = Dictionary(hres.get("event", {}))
	var sinst: String = str(ev.get("story_instance_id", ""))

	# Resolve Choice 2 (3rd choice: Step Back / Abandon)
	eng.resolve_event(c, sheet, w.rng, ev, 2, 1206, 0)

	var npc_after: Dictionary = db.get_record("people", npc_id)
	assert_eq(Array(npc_after.get("ways_unlocked", [])), [], "step-back choice must not force awakening")
	assert_false(bool(Dictionary(npc_after.get("scripted_dao", {})).get("awakened", false)), "scripted_dao stays unawakened")
	assert_eq(DaoWay.npc_way_facts(db, npc_id).size(), 0, "no npc_dao_way fact logged when player steps back")

	var env_after := {"root": db.get_record("people", c.id), "other": npc_after}
	assert_true(_EventConditions.evaluate({"type": "npc_has_scripted_dao", "scope": "other"}, env_after, gd, db),
		"npc_has_scripted_dao remains true for WorldTicker breakthrough fallback")
	assert_true(_EventStore.has_flag(db, sinst, "story_dao_awaken_dien_phong_nien.abandoned", 1206 * 4),
		"abandoned fail flag recorded on story instance")
	assert_eq(str(_EventStore.get_story(db, sinst).get("status", "")), "failed",
		"story ended as 'failed' on step-back choice")
