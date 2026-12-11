extends DaoTestSuite
## Unit tests for Pillar 1 (Multi-Stage Life-Phase Portraits) and Pillar 2
## (Scripted Living-World Events Engine — ScriptedWorldEvents), including
## EventConditions world-flag interop, save/load persistence, and native-vs-GDScript parity.

const _WorldSimBackend = preload("res://src/gameplay/world/world_sim_backend.gd")
const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const ScriptedWorldEvents = preload("res://src/gameplay/world/scripted_world_events.gd")


func after_test() -> void:
	PortraitPicker.reset()
	_WorldSimBackend.force_gdscript = false
	_WorldSimBackend.clear_caches()


# --- Pillar 1: Multi-Stage Life-Phase Portraits ---------------------------------------------------

func test_portrait_fields_include_realm_and_age_backward_compatibly() -> void:
	var gd: GameData = game_data()
	var sect: Dictionary = {"key": "bang_tam", "kind": "great", "alignment": "chinh"}
	var person: Dictionary = {
		"id": "p_bnl",
		"cast_key": "bach_ngung_lo",
		"gender": "female",
		"realm_index": 2,
		"age": 38.4,
		"alive": true,
	}
	var f: Dictionary = GameQuery.portrait_fields(gd, person, sect)
	assert_eq(str(f.id), "p_bnl")
	assert_eq(str(f.cast), "bach_ngung_lo")
	assert_eq(str(f.sex), "f")
	assert_eq(str(f.dress), "bang_tam")
	assert_eq(str(f.tier), "high")
	assert_true(bool(f.alive))
	assert_eq(int(f.realm), 2, "portrait_fields must expose realm index")
	assert_eq(int(f.age), 38, "portrait_fields must expose integer age")


func test_portrait_picker_phase_for_thresholds_and_legacy_fallback() -> void:
	# Stage 0: Young (age < 24, not old) or legacy dict without age/look/aged_old
	assert_eq(PortraitPicker.phase_for({"cast": "bnl"}), 0, "legacy dict without age/look/aged_old defaults to stage 0")
	assert_eq(PortraitPicker.phase_for({"realm": 0, "age": 16, "look": "youth"}), 0)
	assert_eq(PortraitPicker.phase_for({"realm": 1, "age": 23, "look": "youth"}), 0)

	# Stage 1: Prime (age >= 24 and < 92% of lifespan, not old)
	assert_eq(PortraitPicker.phase_for({"realm": 0, "age": 24, "lifespan_frac": 0.20, "look": "prime"}), 1)
	assert_eq(PortraitPicker.phase_for({"realm": 2, "age": 85, "lifespan_frac": 0.17, "look": "prime"}), 1, "age 85 at Kết Đan (17% lifespan) stays Prime, NOT Old")
	assert_eq(PortraitPicker.phase_for({"realm": 2, "age": 450, "lifespan_frac": 0.90, "look": "prime"}), 1, "90% lifespan stays Prime")
	assert_eq(PortraitPicker.phase_for({"look": "prime"}), 1, "look='prime' without age maps to stage 1")

	# Stage 2: Old (>= 92% lifespan, aged_old == true, or look == 'elder')
	assert_eq(PortraitPicker.phase_for({"realm": 0, "age": 111, "lifespan_frac": 0.925, "look": "elder"}), 2)
	assert_eq(PortraitPicker.phase_for({"realm": 1, "age": 112, "lifespan_frac": 0.56, "aged_old": true}), 2, "sticky aged_old=true keeps stage 2 even after breakthrough")
	assert_eq(PortraitPicker.phase_for({"realm": 2, "age": 60, "look": "elder"}), 2, "look='elder' maps to stage 2")
	assert_eq(PortraitPicker.phase_for({"realm": 0, "age": 20, "aged_old": null}), 0, "null aged_old is handled safely without error")


func test_portrait_picker_key_for_life_phases_fallbacks_and_non_cast() -> void:
	PortraitPicker.reset()
	PortraitPicker._index = {
		"cast": [
			"hero_full", "hero_full__p1", "hero_full__p2",
			"hero_two", "hero_two__p1",
			"hero_base_only",
			"trieu_xich_ha", "trieu_xich_ha__p1", "trieu_xich_ha__p2",
			"han_tu_nguu", "han_tu_nguu__p2",
			"mac_quy_khu",
		],
		"type": ["f_youth_loose_low_0", "m_prime_loose_low_0"],
	}

	# Full 3-phase Young-starting cast character (base_stage = 0)
	assert_eq(PortraitPicker.key_for({"cast": "hero_full", "realm": 0, "age": 16, "look": "youth", "base_stage": 0}), "cast/hero_full")
	assert_eq(PortraitPicker.key_for({"cast": "hero_full", "realm": 2, "age": 38, "lifespan_frac": 0.076, "look": "prime", "base_stage": 0}), "cast/hero_full__p1")
	assert_eq(PortraitPicker.key_for({"cast": "hero_full", "realm": 0, "age": 112, "lifespan_frac": 0.933, "look": "elder", "aged_old": true, "base_stage": 0}), "cast/hero_full__p2")

	# Missing __p2 falls back to __p1 for Young-starting cast (base_stage == 0) when stage == 2
	assert_eq(PortraitPicker.key_for({"cast": "hero_two", "realm": 2, "age": 465, "lifespan_frac": 0.93, "look": "elder", "base_stage": 0}), "cast/hero_two__p1")

	# Missing both __p1 and __p2 falls back to base cast key
	assert_eq(PortraitPicker.key_for({"cast": "hero_base_only", "realm": 2, "age": 465, "lifespan_frac": 0.93, "look": "elder", "base_stage": 0}), "cast/hero_base_only")
	assert_eq(PortraitPicker.key_for({"cast": "hero_base_only", "realm": 2, "age": 40, "lifespan_frac": 0.08, "look": "prime", "base_stage": 0}), "cast/hero_base_only")

	# Named character without any painting still returns "" (PlaceholderArt rule)
	assert_eq(PortraitPicker.key_for({"cast": "missing_named", "realm": 3, "age": 950, "lifespan_frac": 0.95, "look": "elder"}), "")

	# Non-cast NPCs remain strictly on type set
	assert_eq(PortraitPicker.key_for({"id": "p_npc", "cast": "", "sex": "f", "look": "youth", "dress": "loose", "tier": "low", "realm": 0, "age": 18}), "type/f_youth_loose_low_0")


func test_three_stage_cast_aging_and_sticky_old_breakthrough_rules() -> void:
	var gd: GameData = game_data()
	PortraitPicker.reset()
	PortraitPicker._index = {
		"cast": [
			"trieu_xich_ha", "trieu_xich_ha__p1", "trieu_xich_ha__p2",
			"han_tu_nguu", "han_tu_nguu__p1", "han_tu_nguu__p2",
			"mac_quy_khu", "mac_quy_khu__p1", "mac_quy_khu__p2",
		],
		"type": ["m_youth_loose_low_0", "m_prime_loose_low_0", "m_elder_loose_low_0"],
	}

	# 1. Young-starting cast (trieu_xich_ha, born_year=1183 -> base_stage=0): <24 base, 24..91% __p1, >=92% __p2
	var txh_young: Dictionary = GameQuery.portrait_fields(gd, {
		"id": "p_txh", "cast_key": "trieu_xich_ha", "born_year": 1183, "gender": "female", "realm_index": 0, "age": 23.5,
	}, {})
	assert_eq(int(txh_young.base_stage), 0)
	assert_eq(str(txh_young.look), "youth")
	assert_eq(PortraitPicker.phase_for(txh_young), 0)
	assert_eq(PortraitPicker.key_for(txh_young), "cast/trieu_xich_ha")

	var txh_prime: Dictionary = GameQuery.portrait_fields(gd, {
		"id": "p_txh", "cast_key": "trieu_xich_ha", "born_year": 1183, "gender": "female", "realm_index": 0, "age": 24.0,
	}, {})
	assert_eq(str(txh_prime.look), "prime")
	assert_eq(PortraitPicker.phase_for(txh_prime), 1)
	assert_eq(PortraitPicker.key_for(txh_prime), "cast/trieu_xich_ha__p1")

	var txh_prime_hi: Dictionary = GameQuery.portrait_fields(gd, {
		"id": "p_txh", "cast_key": "trieu_xich_ha", "born_year": 1183, "gender": "female", "realm_index": 0, "age": 109.2,
	}, {})
	assert_eq(str(txh_prime_hi.look), "prime", "91% of Luyện Khí lifespan (109.2/120) stays Prime")
	assert_eq(PortraitPicker.key_for(txh_prime_hi), "cast/trieu_xich_ha__p1")

	var txh_old: Dictionary = GameQuery.portrait_fields(gd, {
		"id": "p_txh", "cast_key": "trieu_xich_ha", "born_year": 1183, "gender": "female", "realm_index": 0, "age": 110.4,
	}, {})
	assert_true(bool(txh_old.aged_old))
	assert_eq(str(txh_old.look), "elder")
	assert_eq(PortraitPicker.phase_for(txh_old), 2)
	assert_eq(PortraitPicker.key_for(txh_old), "cast/trieu_xich_ha__p2")

	# 2. Prime-starting cast (han_tu_nguu, born_year=380 -> base_stage=1, Hóa Thần lifespan=2000):
	#    shows base cast/han_tu_nguu during Prime (even though __p1 is in index!), switches to __p2 at >=92% (1840).
	var htn_prime: Dictionary = GameQuery.portrait_fields(gd, {
		"id": "p_htn", "cast_key": "han_tu_nguu", "born_year": 380, "gender": "male", "realm_index": 4, "age": 820.0,
	}, {})
	assert_eq(int(htn_prime.base_stage), 1)
	assert_eq(str(htn_prime.look), "prime")
	assert_false(bool(htn_prime.aged_old))
	assert_eq(PortraitPicker.phase_for(htn_prime), 1)
	assert_eq(PortraitPicker.key_for(htn_prime), "cast/han_tu_nguu", "Prime-starting cast stays on canon base portrait during Prime")

	var htn_still_prime: Dictionary = GameQuery.portrait_fields(gd, {
		"id": "p_htn", "cast_key": "han_tu_nguu", "born_year": 380, "gender": "male", "realm_index": 4, "age": 1839.0,
	}, {})
	assert_eq(PortraitPicker.key_for(htn_still_prime), "cast/han_tu_nguu", "just under 92% of 2000 stays on base portrait")

	var htn_old: Dictionary = GameQuery.portrait_fields(gd, {
		"id": "p_htn", "cast_key": "han_tu_nguu", "born_year": 380, "gender": "male", "realm_index": 4, "age": 1840.0,
	}, {})
	assert_true(bool(htn_old.aged_old))
	assert_eq(str(htn_old.look), "elder")
	assert_eq(PortraitPicker.phase_for(htn_old), 2)
	assert_eq(PortraitPicker.key_for(htn_old), "cast/han_tu_nguu__p2", "at 92% (1840/2000) switches to __p2")

	# 3. Old-starting cast (mac_quy_khu, born_year=-240 -> base_stage=2): stays on canon base cast/mac_quy_khu
	var mqk: Dictionary = GameQuery.portrait_fields(gd, {
		"id": "p_mqk", "cast_key": "mac_quy_khu", "born_year": -240, "gender": "male", "realm_index": 4, "age": 1440.0,
	}, {})
	assert_eq(int(mqk.base_stage), 2)
	assert_true(bool(mqk.aged_old))
	assert_eq(str(mqk.look), "elder")
	assert_eq(PortraitPicker.phase_for(mqk), 2)
	assert_eq(PortraitPicker.key_for(mqk), "cast/mac_quy_khu")

	# 4. Sticky 'turned old before breakthrough': Luyện Khí crosses 92% (age=112), latches aged_old=true,
	#    then breaks through to Trúc Cơ (lifespan=200, frac=56%) -> STAYS stage 2 (Old)!
	var c_sticky := Character.new()
	c_sticky.is_player = true
	c_sticky.realm_index = 0
	c_sticky.age = 112.0
	var pre_bt: Dictionary = GameQuery.portrait_fields(gd, c_sticky.to_dict(), {})
	assert_true(bool(pre_bt.aged_old))
	assert_eq(PortraitPicker.phase_for(pre_bt), 2)
	c_sticky.aged_old = true
	c_sticky.realm_index = 1  # Trúc Cơ (lifespan=200, frac=56%)
	var roundtrip: Character = Character.from_dict(c_sticky.to_dict())
	assert_true(roundtrip.aged_old, "Character.to_dict/from_dict preserves aged_old")
	var post_bt: Dictionary = GameQuery.portrait_fields(gd, roundtrip.to_dict(), {})
	assert_true(bool(post_bt.aged_old))
	assert_float(float(post_bt.lifespan_frac)).is_less(0.92)
	assert_eq(str(post_bt.look), "elder")
	assert_eq(PortraitPicker.phase_for(post_bt), 2, "turned old before breakthrough stays stage 2 (Old)")

	# 5. Early breakthrough before turning old: Trúc Cơ (200) at age 35 (17.5%) breaks through to Kết Đan (500)
	#    -> stays Prime (stage 1) at age 85 and up to 459, switches to Old (stage 2) at 460 (92%).
	var c_early := Character.new()
	c_early.is_player = true
	c_early.realm_index = 1
	c_early.age = 35.0
	c_early.aged_old = false
	c_early.realm_index = 2  # Kết Đan (lifespan=500)
	c_early.age = 85.0
	var early_85: Dictionary = GameQuery.portrait_fields(gd, c_early.to_dict(), {})
	assert_false(bool(early_85.aged_old))
	assert_eq(str(early_85.look), "prime")
	assert_eq(PortraitPicker.phase_for(early_85), 1, "early breakthrough character stays Prime at age 85")
	c_early.age = 459.0
	var early_459: Dictionary = GameQuery.portrait_fields(gd, c_early.to_dict(), {})
	assert_false(bool(early_459.aged_old))
	assert_eq(PortraitPicker.phase_for(early_459), 1, "stays Prime at 459/500 (91.8%)")
	c_early.age = 460.0
	var early_460: Dictionary = GameQuery.portrait_fields(gd, c_early.to_dict(), {})
	assert_true(bool(early_460.aged_old))
	assert_eq(str(early_460.look), "elder")
	assert_eq(PortraitPicker.phase_for(early_460), 2, "turns Old at 460/500 (92%)")


# --- Pillar 2: Scripted Living-World Events Engine ------------------------------------------------

func _make_fixture_db() -> Dictionary:
	var db := WorldDB.new()
	var pl_start: String = db.add("places", {"name": "Hàn Giao Chử", "continent_id": 239, "density": 1.2})
	var pl_seat: String = db.add("places", {"name": "Băng Tâm Các", "continent_id": 214, "density": 2.0})
	var pl_vent: String = db.add("places", {"name": "Hàn Diễm Khẩu", "continent_id": 252, "density": 1.8})
	var s_bt: String = db.add("sects", {"name": "Băng Tâm Các", "key": "bang_tam", "kind": "great", "status": "active", "hq_place_id": pl_seat, "members": []})

	var p_bnl: String = db.add("people", {
		"name": "Bạch Ngưng Lộ",
		"cast_key": "bach_ngung_lo",
		"alive": true,
		"gender": "female",
		"age": 22.0,
		"realm_index": 0,
		"stage": 2,
		"level": 5,
		"level_peak": 5,
		"sect_id": s_bt,
		"sect_rank": "ngoai_mon",
		"location_id": pl_start,
		"home_id": pl_start,
		"lifespan": 120.0,
		"max_tu_vi": 230.0,
		"techniques": {},
		"ways_unlocked": [],
		"scripted_dao": {"way_id": "suong", "awakened": false},
		"npc_traits": {"personality": ["diligent"], "gained": [], "path": [], "health": [], "coping": {}},
	})
	var p_elder: String = db.add("people", {
		"name": "Tiết Hàn Mai",
		"cast_key": "tiet_han_mai",
		"alive": true,
		"gender": "female",
		"age": 180.0,
		"realm_index": 2,
		"stage": 3,
		"sect_id": s_bt,
		"sect_rank": "truong_lao",
		"location_id": pl_seat,
		"home_id": pl_seat,
	})
	var p_player: String = db.add("people", {
		"name": "Player",
		"alive": true,
		"is_player": true,
		"location_id": pl_start,
		"age": 20.0,
		"realm_index": 0,
		"stage": 0,
		"met_list": [],
	})
	return {
		"db": db,
		"pl_start": pl_start,
		"pl_seat": pl_seat,
		"pl_vent": pl_vent,
		"s_bt": s_bt,
		"p_bnl": p_bnl,
		"p_elder": p_elder,
		"p_player": p_player,
	}


func _sample_truc_co_event(gd: GameData) -> Dictionary:
	# Pick a real technique id and real gained trait id from live GameData so fixture stays data-driven.
	var tech_id: String = ""
	for t in gd.cong_phap_file().get("templates", []):
		if t is Dictionary and str((t as Dictionary).get("id", "")) != "":
			tech_id = str((t as Dictionary)["id"])
			break
	var gained_id: String = ""
	for tr in gd.file(NpcTraits.FILE).get("gained", []):
		if tr is Dictionary and str((tr as Dictionary).get("id", "")) != "":
			gained_id = str((tr as Dictionary)["id"])
			break
	var coping_id: String = ""
	for cp in gd.file(NpcTraits.FILE).get("coping", []):
		if cp is Dictionary and str((cp as Dictionary).get("id", "")) != "":
			coping_id = str((cp as Dictionary)["id"])
			break
	var way_ids: PackedStringArray = DaoWay.way_ids(gd)
	var way_id: String = "suong" if way_ids.has("suong") else (way_ids[0] if not way_ids.is_empty() else "")
	var base_id: String = "cham" if not gd.artifact_base("cham").is_empty() else str(gd.artifacts_file().get("bases", [{}])[0].get("id", ""))

	return {
		"id": "swe_bnl_1206_truc_co",
		"year": 1206,
		"season": 3,
		"cast_key": "bach_ngung_lo",
		"sect": "bang_tam",
		"requires_alive": ["bach_ngung_lo"],
		"branches": [
			{
				"branch_id": "living_rime",
				"requires_flags": ["bnl_path_living_rime"],
				"forbidden_flags": [],
				"mutations": {
					"realm": "truc_co",
					"stage": 0,
					"rank": "noi_mon",
					"home": 214,
					"add_tech": {"tech": tech_id, "layer": 2},
					"grant_traits": [gained_id],
					"set_coping": coping_id,
					"grant_gear": {
						"base": base_id,
						"grade": 2,
						"element": "bang",
						"name_vi": "Ngưng Sương Trận Châm",
						"name_en": "Condensed-Rime Array Needle",
					},
					"awaken_dao": {"way_id": way_id, "facet": "Ngưng Sương (Condensed Rime)"},
					"ties_add": [{"a": "bach_ngung_lo", "b": "tiet_han_mai", "kind": "friend", "delta": 25}],
					"set_world_flags": ["bnl_truc_co_living_rime"],
				},
				"chronicle": {
					"id": "SWE-bang_tam-1206-a",
					"tier": "annal",
					"kind": "breakthrough",
					"people": ["bach_ngung_lo", "tiet_han_mai"],
					"sects": ["bang_tam"],
					"place": 214,
					"text_vi": "Đông năm 1206, Bạch Ngưng Lộ tiến vào Trúc Cơ tại Băng Tâm Các. Nàng được cất nhắc vào nội môn.",
					"text_en": "In winter 1206, Bạch Ngưng Lộ reaches Foundation Establishment at Băng Tâm Các. She enters the Inner Gate.",
				},
			},
			{
				"branch_id": "default_solo",
				"requires_flags": [],
				"forbidden_flags": ["bnl_path_living_rime"],
				"mutations": {
					"realm": "truc_co",
					"stage": 0,
					"rank": "noi_mon",
					"home": 214,
					"set_world_flags": ["bnl_truc_co_solo"],
				},
				"chronicle": {
					"id": "SWE-bang_tam-1206-c",
					"tier": "annal",
					"kind": "breakthrough",
					"people": ["bach_ngung_lo"],
					"sects": ["bang_tam"],
					"place": 214,
					"text_vi": "Đông năm 1206, Bạch Ngưng Lộ âm thầm tiến vào Trúc Cơ.",
					"text_en": "In winter 1206, Bạch Ngưng Lộ quietly attains Foundation Establishment.",
				},
			},
		],
		"_meta_ids": {"tech": tech_id, "trait": gained_id, "coping": coping_id, "way": way_id},
	}


func test_world_scripted_events_file_loads_and_freezes_in_game_data() -> void:
	var gd := GameData.load_from("res://assets/data")
	assert_true(gd.registry.errors.is_empty(), "assets/data loads cleanly with world_scripted_events.json")
	assert_true(gd.registry.has_file("world_scripted_events"), "world_scripted_events registered in DataRegistry")
	var doc: Dictionary = gd.world_scripted_events()
	assert_eq(int(doc.get("schema_version", 0)), 1)
	assert_true(doc.get("events", null) is Array)
	gd.freeze()
	assert_true(gd.world_scripted_events().is_read_only(), "world_scripted_events is frozen read-only after GameData.freeze()")


func test_scripted_event_timing_branching_mutations_news_and_event_conditions_interop() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_fixture_db()
	var db: WorldDB = fx.db as WorldDB
	var ev_def: Dictionary = _sample_truc_co_event(gd)
	var meta: Dictionary = ev_def._meta_ids as Dictionary
	var events: Array = [ev_def]
	var news: Array = []

	# 1. Before trigger season (1206, season 2) -> does NOT fire
	var early: Array = ScriptedWorldEvents.tick_season(db, gd, rng(10), 1206, 2, news, null, events)
	assert_true(early.is_empty(), "event must not fire before target (year, season)")
	assert_false(ScriptedWorldEvents.is_event_fired(db, "swe_bnl_1206_truc_co"))

	# 2. Set world flag via EventStore (exact path EventResolver uses) and verify EventConditions reads it
	_EventStore.set_flag(db, "world", "bnl_path_living_rime", -1, true)
	assert_true(EventConditions.evaluate({"type": "has_flag", "scope": "world", "flag": "bnl_path_living_rime"}, {"now_season": 1206 * 4 + 3}, gd, db),
		"EventConditions has_flag(scope='world') reads EventStore world flag")

	# 3. Exact trigger season (1206, season 3) -> fires living_rime branch
	var fired: Array = ScriptedWorldEvents.tick_season(db, gd, rng(10), 1206, 3, news, null, events)
	assert_eq(fired.size(), 1, "exactly 1 chronicle/news event logged")
	assert_eq(news.size(), 1, "news array receives logged event id")
	assert_eq(str(ScriptedWorldEvents.fired_events(db).get("swe_bnl_1206_truc_co", "")), "living_rime")

	# 4. Verify every mutation on live person record
	var bnl: Dictionary = db.get_record("people", str(fx.p_bnl))
	assert_eq(int(bnl.realm_index), 1, "realm promoted from luyen_khi(0) to truc_co(1)")
	assert_eq(int(bnl.stage), 0)
	assert_eq(float(bnl.lifespan), float(gd.realm(1).lifespan), "lifespan updated from gd.realm(1)")
	assert_eq(str(bnl.sect_rank), "noi_mon", "sect rank promoted")
	assert_eq(str(bnl.location_id), str(fx.pl_seat), "location_id relocated via continent_id 214")
	assert_eq(str(bnl.home_id), str(fx.pl_seat), "home_id relocated via continent_id 214")

	if str(meta.tech) != "":
		var techs: Dictionary = Dictionary(bnl.get("techniques", {}))
		assert_true(techs.has(str(meta.tech)), "add_tech registered technique on person")
		assert_eq(int(Dictionary(techs[str(meta.tech)]).get("layer", 0)), 2)

	if str(meta.trait) != "":
		var held_traits: Array = NpcTraits.held(bnl)
		assert_true(held_traits.has(str(meta.trait)), "grant_traits granted gained trait")

	if str(meta.coping) != "":
		var cop_d: Dictionary = Dictionary(Dictionary(bnl.get("npc_traits", {})).get("coping", {}))
		assert_eq(str(cop_d.get("id", "")), str(meta.coping), "set_coping applied coping trait")

	var owned_items: Array = db.items_of(str(fx.p_bnl))
	var found_gear: bool = false
	for it in owned_items:
		if str((it as Dictionary).get("name_vi", "")) == "Ngưng Sương Trận Châm":
			found_gear = true
			assert_eq(str((it as Dictionary).get("name_en", "")), "Condensed-Rime Array Needle")
	assert_true(found_gear, "grant_gear created flavored artifact owned by cast member")

	if str(meta.way) != "":
		assert_true(Array(bnl.get("ways_unlocked", [])).has(str(meta.way)), "awaken_dao unlocked way_id")
		assert_eq(str(bnl.get("dao_facet", "")), "Ngưng Sương (Condensed Rime)")
		assert_true(bool(Dictionary(bnl.get("scripted_dao", {})).get("awakened", false)))

	if Ties.enabled(gd):
		var tie_rec: Dictionary = db.tie_between(str(fx.p_bnl), str(fx.p_elder))
		assert_false(tie_rec.is_empty(), "ties_add created tie between two living cast members")
		assert_eq(str(Dictionary(tie_rec.get("soft", {})).get("kind", "")), "friend")

	# 5. Bidirectional EventConditions interop: world flag set by ScriptedWorldEvents is readable by EventConditions
	assert_true(ScriptedWorldEvents.has_world_flag(db, "bnl_truc_co_living_rime", 1206 * 4 + 3))
	assert_true(EventConditions.evaluate({"type": "has_flag", "scope": "world", "flag": "bnl_truc_co_living_rime"}, {"now_season": 1206 * 4 + 3}, gd, db),
		"EventConditions sees world flag set by ScriptedWorldEvents with zero glue mismatch")

	# 6. Verify Chronicle & News event record shape + EventEngine.is_news_for_player visibility
	var ev_rec: Dictionary = db.get_record("events", str(fired[0]))
	assert_eq(str(ev_rec.type), "breakthrough")
	var edata: Dictionary = Dictionary(ev_rec.get("data", {}))
	assert_eq(str(edata.get("id", "")), "SWE-bang_tam-1206-a")
	assert_eq(str(edata.get("tier", "")), "annal")
	assert_true(bool(edata.get("newsworthy", false)))
	assert_true(bool(edata.get("chronicle", false)))
	assert_eq(str(edata.get("headline_en", "")), "In winter 1206, Bạch Ngưng Lộ reaches Foundation Establishment at Băng Tâm Các.")
	assert_true(EventEngine.is_news_for_player(db, ev_rec, str(fx.p_player)), "scripted event reaches player news")

	# 7. Idempotency: re-running same or later season never fires twice
	var again: Array = ScriptedWorldEvents.tick_season(db, gd, rng(11), 1206, 3, news, null, events)
	assert_true(again.is_empty(), "idempotent: same season does not refire")
	var later: Array = ScriptedWorldEvents.tick_season(db, gd, rng(12), 1210, 0, news, null, events)
	assert_true(later.is_empty(), "idempotent: later season does not refire")

	# 8. Save/load roundtrip preserves fired ledger and world flags
	var reloaded: WorldDB = WorldDB.from_dict(db.to_dict())
	assert_true(ScriptedWorldEvents.is_event_fired(reloaded, "swe_bnl_1206_truc_co"), "fired ledger survives save/load")
	assert_true(ScriptedWorldEvents.has_world_flag(reloaded, "bnl_truc_co_living_rime", 1210 * 4), "world flags survive save/load")
	var after_load: Array = ScriptedWorldEvents.tick_season(reloaded, gd, rng(13), 1210, 1, news, null, events)
	assert_true(after_load.is_empty(), "reloaded save never refires already-fired event")


func test_dead_cast_skips_cleanly_and_upgrade_only_realm_never_regresses() -> void:
	var gd: GameData = game_data()

	# Case A: Dead cast member in requires_alive -> marked skipped_dead, zero mutations, zero news
	var fx_dead: Dictionary = _make_fixture_db()
	var db_dead: WorldDB = fx_dead.db as WorldDB
	var bnl_dead: Dictionary = db_dead.get_record("people", str(fx_dead.p_bnl))
	bnl_dead["alive"] = false
	db_dead.put("people", bnl_dead)
	var news_dead: Array = []
	var evs: Array = [_sample_truc_co_event(gd)]
	var fired_dead: Array = ScriptedWorldEvents.tick_season(db_dead, gd, rng(20), 1206, 3, news_dead, null, evs)
	assert_true(fired_dead.is_empty(), "dead required cast member prevents event from firing")
	assert_true(news_dead.is_empty())
	assert_eq(str(ScriptedWorldEvents.fired_events(db_dead).get("swe_bnl_1206_truc_co", "")), ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD)
	assert_false(ScriptedWorldEvents.has_world_flag(db_dead, "bnl_truc_co_solo", 1206 * 4 + 3))

	# Case B: Upgrade-only realm guard -> NPC already at ket_dan (2), stage 1 is NOT regressed to truc_co (1), stage 0
	var fx_hi: Dictionary = _make_fixture_db()
	var db_hi: WorldDB = fx_hi.db as WorldDB
	var bnl_hi: Dictionary = db_hi.get_record("people", str(fx_hi.p_bnl))
	bnl_hi["realm_index"] = 2
	bnl_hi["stage"] = 1
	bnl_hi["level"] = Ladder.stage_first_level(gd, 2, 1)
	db_hi.put("people", bnl_hi)
	var news_hi: Array = []
	var fired_hi: Array = ScriptedWorldEvents.tick_season(db_hi, gd, rng(21), 1206, 3, news_hi, null, evs)
	assert_eq(fired_hi.size(), 1, "event still fires default_solo branch for high-realm living cast")
	assert_eq(str(ScriptedWorldEvents.fired_events(db_hi).get("swe_bnl_1206_truc_co", "")), "default_solo")
	var bnl_after: Dictionary = db_hi.get_record("people", str(fx_hi.p_bnl))
	assert_eq(int(bnl_after.realm_index), 2, "upgrade-only guard must never regress realm_index")
	assert_eq(int(bnl_after.stage), 1, "upgrade-only guard must never regress stage")
	assert_true(ScriptedWorldEvents.has_world_flag(db_hi, "bnl_truc_co_solo", 1206 * 4 + 3))


func test_world_ticker_scripted_event_native_vs_gdscript_parity() -> void:
	var base_gd: GameData = game_data()
	var files_copy: Dictionary = base_gd.registry.files().duplicate()
	var wg: Dictionary = base_gd.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 12
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg

	# Build a small live world first, then pick an existing living cast member and attach a scripted event for them.
	var gd_build := GameData.new()
	gd_build.setup(DataRegistry.from_files(files_copy))
	var builder := WorldBuilder.new(gd_build, TestFixtures.tree())
	var r0 := rng(303)
	var db_base: WorldDB = builder.generate(r0, "303")
	var start_year: int = builder.current_year

	var target_ck: String = ""
	var target_pid: String = ""
	var target_dest_cid: int = -1
	for p in db_base.living_raw():
		var pd: Dictionary = p as Dictionary
		if str(pd.get("cast_key", "")) != "" and not bool(pd.get("is_player", false)) and int(pd.get("realm_index", 0)) <= 1:
			target_ck = str(pd.cast_key)
			target_pid = str(pd.id)
			break
	for pl in db_base.all("places"):
		var pld: Dictionary = pl as Dictionary
		if pld.has("continent_id") and str(pld.get("id", "")) != str(db_base.get_record("people", target_pid).get("location_id", "")):
			target_dest_cid = int(pld.continent_id)
			break
	assert_true(target_ck != "" and target_dest_cid >= 0, "found living low-realm cast member and destination place")

	var trig_year: int = start_year + 1
	var trig_season: int = 1
	files_copy["world_scripted_events"] = {
		"schema_version": 1,
		"events": [{
			"id": "swe_parity_test_01",
			"year": trig_year,
			"season": trig_season,
			"cast_key": target_ck,
			"requires_alive": [target_ck],
			"branches": [{
				"branch_id": "ascend",
				"requires_flags": [],
				"forbidden_flags": [],
				"mutations": {
					"realm": "ket_dan",
					"stage": 0,
					"home": target_dest_cid,
					"set_world_flags": ["swe_parity_fired"],
				},
				"chronicle": {
					"id": "SWE-parity-01",
					"tier": "annal",
					"kind": "breakthrough",
					"people": [target_ck],
					"sects": [],
					"place": target_dest_cid,
					"text_vi": "Sự kiện kịch bản kiểm thử đồng bộ.",
					"text_en": "Scripted parity test milestone.",
				},
			}],
		}],
	}
	var gd_run := GameData.new()
	gd_run.setup(DataRegistry.from_files(files_copy))
	gd_run.freeze()

	var snap: Dictionary = db_base.to_dict()
	var spy: int = maxi(1, int(gd_run.cultivation_rules().get("seasons_per_year", 4)))
	var n_seasons: int = 8

	# Native run
	_WorldSimBackend.force_gdscript = false
	_WorldSimBackend.clear_caches()
	var db_nat: WorldDB = WorldDB.from_dict(snap, true)
	var tick_nat := WorldTicker.new(gd_run, db_nat, BuildGenerator.new(gd_run, TestFixtures.tree(), db_nat))
	var r_nat := rng(707)
	var res_nat: Dictionary = tick_nat.advance_seasons(r_nat, start_year, 0, n_seasons)

	# GDScript run
	_WorldSimBackend.force_gdscript = true
	_WorldSimBackend.clear_caches()
	var db_gd: WorldDB = WorldDB.from_dict(snap, true)
	var tick_gd := WorldTicker.new(gd_run, db_gd, BuildGenerator.new(gd_run, TestFixtures.tree(), db_gd))
	var r_gd := rng(707)
	var res_gd: Dictionary = tick_gd.advance_seasons(r_gd, start_year, 0, n_seasons)

	_WorldSimBackend.force_gdscript = false

	assert_eq(ScriptedWorldEvents.fired_events(db_nat), ScriptedWorldEvents.fired_events(db_gd), "fired ledger bit-identical between native and GDScript")
	assert_eq(str(ScriptedWorldEvents.fired_events(db_nat).get("swe_parity_test_01", "")), "ascend")
	assert_true(ScriptedWorldEvents.has_world_flag(db_nat, "swe_parity_fired", (start_year + 3) * spy))
	assert_true(ScriptedWorldEvents.has_world_flag(db_gd, "swe_parity_fired", (start_year + 3) * spy))

	db_nat.flush_all_ages()
	db_gd.flush_all_ages()
	var p_nat: Dictionary = db_nat.get_record("people", target_pid)
	var p_gd: Dictionary = db_gd.get_record("people", target_pid)
	assert_eq(int(p_nat.realm_index), int(p_gd.realm_index), "mutated cast realm_index matches native vs GDScript")
	assert_true(int(p_nat.realm_index) >= 2, "mutated cast reached at least ket_dan")
	assert_eq(int(p_nat.stage), int(p_gd.stage), "mutated cast stage matches native vs GDScript")
	assert_eq(str(p_nat.location_id), str(p_gd.location_id), "mutated cast location_id matches native vs GDScript")
	assert_eq(str(p_nat.home_id), str(p_gd.home_id), "mutated cast home_id matches native vs GDScript")
	assert_float(float(p_nat.age)).is_equal_approx(float(p_gd.age), 1e-9)
	assert_eq(Array(res_nat.news).size(), Array(res_gd.news).size(), "news count matches native vs GDScript")
