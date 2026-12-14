extends DaoTestSuite
## Phase C1 verification:
## 1. EvergreenWorldCycles (4 live-state-parameterized cycles past Year 1350, save/load idempotency, zero RNG drift).
## 2. Procedural marriage continuity (Families.at_start zero-spawn pairing, mid-life NPC pairing with protections,
##    two-parent seasonal births, widow transitions on spouse death).
## 3. Emergent minor-sect collapses (with quest/player/Formula-H safety) and vassal splinters past Year 1250,
##    while keeping Great Sects protected.

const _EventStore := preload("res://src/gameplay/events/event_store.gd")
const _Demographics := preload("res://src/gameplay/world/world_ticker_demographics.gd")
const _EvergreenWorldCycles := preload("res://src/gameplay/world/evergreen_world_cycles.gd")
const _QuestBoard := preload("res://src/gameplay/quests/quest_board.gd")
const _QuestService := preload("res://src/gameplay/quests/quest_service.gd")


func _make_minimal_evergreen_world(seed_str: String) -> WorldDB:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": seed_str})
	db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})

	var r1: String = db.add("regions", {"name": "Bắc Lãnh", "continent_id": 1, "holder": ""})
	var r2: String = db.add("regions", {"name": "Nam Viêm", "continent_id": 2, "holder": ""})

	var p_hq1: String = db.add("places", {"name": "Thiên Xu Phong", "region_id": r1, "kind": "sect", "density": 2.4, "hidden": false})
	var p_hq2: String = db.add("places", {"name": "Thính Vũ Lâu", "region_id": r2, "kind": "sect", "density": 2.2, "hidden": false})
	var p_sr1: String = db.add("places", {"name": "Thiết Mã Cảnh", "region_id": r1, "kind": "secret_realm", "famous": true, "density": 2.0, "hidden": false})
	var p_sr2: String = db.add("places", {"name": "Phù Tang Cảnh", "region_id": r2, "kind": "secret_realm", "famous": true, "density": 2.1, "hidden": false})
	var p_ruin: String = db.add("places", {"name": "Không Sơn Cổ Chỉ", "region_id": r1, "kind": "ruin", "density": 1.6, "hidden": false})
	var p_mk1: String = db.add("places", {"name": "Lam Yên Thị", "region_id": r1, "kind": "market", "density": 1.5, "hidden": false})
	var p_mk2: String = db.add("places", {"name": "Tùng Hạ Thị", "region_id": r2, "kind": "market", "density": 1.5, "hidden": false})

	var s1: String = db.add("sects", {
		"name": "Thiên Xu Tông", "key": "thien_xu", "kind": "great", "status": "active",
		"alignment": "trung", "hq_place_id": p_hq1, "region_id": r1, "wars": [], "relation": {}, "attitude": {},
	})
	var s2: String = db.add("sects", {
		"name": "Thính Vũ Lâu", "key": "thinh_vu", "kind": "great", "status": "active",
		"alignment": "ma", "hq_place_id": p_hq2, "region_id": r2, "wars": [], "relation": {}, "attitude": {},
	})
	db.add("sects", {
		"name": "Không Sơn Viện", "key": "khong_son", "kind": "minor", "status": "fallen",
		"hq_place_id": p_ruin, "region_id": r1, "fell_year": 980,
	})
	# Restless vassal in r2 to drive frontier tension for Beast Tide / Demonic Incursion.
	db.add("sects", {
		"name": "Lạc Diệp Cốc", "key": "lac_diep", "kind": "minor", "status": "active",
		"alignment": "ma", "lord_id": s2, "loyalty": 20.0, "loyalty_state": "defiant",
		"hq_place_id": p_mk2, "region_id": r2, "wars": [], "relation": {}, "attitude": {},
	})
	# Active signature auction house so Grand Auctions validate a live co-host.
	db.add("sects", {
		"name": "Thiên Bảo Trai", "key": "thien_bao", "kind": "minor", "status": "active",
		"alignment": "trung", "lord_id": s1, "loyalty": 80.0, "loyalty_state": "loyal",
		"hq_place_id": p_mk1, "region_id": r1, "wars": [], "relation": {}, "attitude": {},
	})

	db.get_record("regions", r1)["holder"] = s1
	db.get_record("regions", r2)["holder"] = s2
	db.get_record("places", p_sr1)["territory"] = s1
	db.get_record("places", p_sr2)["territory"] = s2
	db.get_record("places", p_mk1)["territory"] = s1
	db.get_record("places", p_mk2)["territory"] = s2

	# Lost legendary relics in r1 & r2.
	var it1_id: String = db.add("items", {
		"name": "Phá Quân Thương", "named_id": "pha_quan_thuong", "legendary": true,
		"owner_id": p_sr1, "lost": true, "tier": 4,
	})
	db.mark_lost(db.get_record("items", it1_id), true)
	var it2_id: String = db.add("items", {
		"name": "Phù Tang Chi", "named_id": "phu_tang_chi", "legendary": true,
		"owner_id": p_sr2, "lost": true, "tier": 4,
	})
	db.mark_lost(db.get_record("items", it2_id), true)

	# Player + rising contenders + young prodigies.
	db.add("people", {
		"name": "Người Chơi", "alive": true, "is_player": true, "is_beast": false,
		"age": 22.0, "realm_index": 0, "stage": 1, "sect_id": s1, "location_id": p_hq1,
		"power": 500.0, "thien_phu": {"khi_van": 95, "can_cot": 95},
	})
	for i in 6:
		var sid_p: String = s1 if (i % 2) == 0 else s2
		var loc_p: String = p_hq1 if (i % 2) == 0 else p_hq2
		db.add("people", {
			"name": "Thiên Tài %d" % i, "alive": true, "is_player": false, "is_beast": false,
			"age": 20.0 + float(i) * 2.0, "realm_index": i % 3, "stage": 1,
			"sect_id": sid_p, "location_id": loc_p, "power": 1200.0 + float(i) * 350.0,
			"thien_phu": {"khi_van": 65 + i * 4, "can_cot": 60 + i * 3},
		})
	return db


func test_evergreen_cycles_schedule_bounds_fire_past_1350_and_save_load_idempotency() -> void:
	var gd := game_data()
	var seed_s := "evergreen_c1_seed_77"

	# 1. Verify exact cadence bounds for all 4 cycles.
	var expected_bounds := {
		_EvergreenWorldCycles.CYCLE_SECRET_REALM: [60, 100],
		_EvergreenWorldCycles.CYCLE_BEAST_TIDE: [40, 60],
		_EvergreenWorldCycles.CYCLE_GRAND_GATHERING: [25, 40],
		_EvergreenWorldCycles.CYCLE_PRODIGY_WAVE: [15, 25],
	}
	for cid in expected_bounds:
		var lo: int = int(expected_bounds[cid][0])
		var hi: int = int(expected_bounds[cid][1])
		var y0: int = _EvergreenWorldCycles.next_cycle_year(seed_s, cid, 1249)
		assert_true(y0 >= 1250, "%s first year >= 1250 (got %d)" % [cid, y0])
		if cid == _EvergreenWorldCycles.CYCLE_PRODIGY_WAVE:
			assert_true(y0 > 1295, "prodigy_wave starts after 1295 (got %d)" % y0)
		var prev_y: int = y0
		for k in range(1, 6):
			var ny: int = _EvergreenWorldCycles.next_cycle_year(seed_s, cid, prev_y)
			var gap: int = ny - prev_y
			assert_true(gap >= lo and gap <= hi, "%s cycle %d gap %d in [%d..%d]" % [cid, k, gap, lo, hi])
			assert_eq(_EvergreenWorldCycles.cycle_index_for_year(seed_s, cid, ny), k, "cycle index matches year %d" % ny)
			prev_y = ny

	# 2. Fire all 4 cycles across Years 1350..1530, checking live-state parameterization and memory.
	var db: WorldDB = _make_minimal_evergreen_world(seed_s)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)

	var seen_types := {}
	var secret_realm_texts: Array = []
	var secret_realm_events: Array = []
	var all_news: Array = []

	for yr in range(1350, 1531):
		for s_i in range(4):
			var logged: Array = _EvergreenWorldCycles.tick_season(db, gd, yr, s_i, seed_s, all_news, builds)
			for eid in logged:
				var ev: Dictionary = db.get_record("events", str(eid))
				var etype: String = str(ev.get("type", ""))
				seen_types[etype] = int(seen_types.get(etype, 0)) + 1
				if etype == "evergreen_secret_realm":
					secret_realm_texts.append(str(ev.get("text", "")))
					secret_realm_events.append(ev)

	assert_true(int(seen_types.get("evergreen_secret_realm", 0)) >= 2, "at least 2 Secret Realm openings in 1350..1530")
	assert_true(int(seen_types.get("evergreen_beast_tide", 0)) >= 2, "at least 2 Beast Tides in 1350..1530")
	assert_true(int(seen_types.get("evergreen_grand_auction", 0)) >= 2, "at least 2 Grand Auctions in 1350..1530")
	assert_true(int(seen_types.get("evergreen_sect_tournament", 0)) >= 2, "at least 2 Great Sect Tournaments in 1350..1530")
	assert_true(int(seen_types.get("evergreen_prodigy_wave", 0)) >= 3, "at least 3 Prodigy Waves in 1350..1530")

	# Live-state parameterization & chronicle memory on Secret Realms:
	assert_true(secret_realm_texts[0] != secret_realm_texts[1], "consecutive Secret Realm openings never repeat static text")
	var ev1: Dictionary = secret_realm_events[1] as Dictionary
	var ev1_data: Dictionary = Dictionary(ev1.get("data", {}))
	assert_false(ev1.has("text_key"), "Opus P3-10: no redundant top-level text_key copy outside data")
	var second_tp: Dictionary = Dictionary(ev1_data.get("text_params", {}))
	assert_true(str(second_tp.get("previous_winner", "")) != "", "second Secret Realm opening remembers previous_winner")
	assert_true(str(second_tp.get("ruling_sect", "")) != "", "Secret Realm parameterized by live ruling_sect")
	assert_true(str(second_tp.get("relic", "")) != "", "Secret Realm parameterized by unclaimed lost legendary relic")

	# Beast Tide regional pressure & world flag:
	var has_crisis_pressure: bool = false
	for r in db.all("regions"):
		if r.has("crisis_pressure"):
			has_crisis_pressure = true
			break
	assert_true(has_crisis_pressure, "Beast Tide stamps temporary crisis_pressure on targeted frontier region")

	# Prodigy Wave promoted non-player young cultivators and NEVER promoted the player:
	var player_rec: Dictionary = db.get_record("people", db.player_id())
	assert_false(bool(player_rec.get("evergreen_prodigy", false)), "player is never auto-promoted by NPC prodigy wave")
	var promoted: Array = db.find("people", func(p): return bool(p.get("evergreen_prodigy", false)))
	assert_true(promoted.size() >= 2, "Prodigy Wave promoted young living cultivators")

	# 3. Save/load round-trip, idempotency, AND real WorldTicker S8 RNG invariance across reload through next due year:
	var saved_json: String = JSON.stringify(db.to_dict())
	var reloaded: WorldDB = WorldDB.from_dict(JSON.parse_string(saved_json))
	var st_before: Dictionary = _EvergreenWorldCycles.state(db)
	var st_after: Dictionary = _EvergreenWorldCycles.state(reloaded)
	assert_eq(st_after, st_before, "evergreen cycle state survives JSON save/load intact")

	var dup_total: int = 0
	for yr in range(1350, 1531):
		for s_i in range(4):
			dup_total += _EvergreenWorldCycles.tick_season(reloaded, gd, yr, s_i, seed_s).size()
	assert_eq(dup_total, 0, "re-ticking fired years after save/load produces zero duplicates")

	# Real WorldTicker S8 RNG check: continuous vs JSON-reloaded run through next future due year.
	var sgd := TestFixtures.small_game_data(false)
	var base_w_json: String = JSON.stringify(TestFixtures.cached_small_world(4242).to_dict())
	var db_cont: WorldDB = WorldDB.from_dict(JSON.parse_string(base_w_json))
	var db_ctrl: WorldDB = WorldDB.from_dict(JSON.parse_string(base_w_json))
	var w_seed: String = str(db_cont.get_record("world", "w_meta").get("seed", ""))
	var due_y: int = 9999
	for cid in _EvergreenWorldCycles.CYCLE_ORDER:
		due_y = mini(due_y, _EvergreenWorldCycles.next_cycle_year(w_seed, cid, 1350))
	var next_due_y: int = 9999
	for cid in _EvergreenWorldCycles.CYCLE_ORDER:
		next_due_y = mini(next_due_y, _EvergreenWorldCycles.next_cycle_year(w_seed, cid, due_y))
	assert_true(due_y > 1350 and next_due_y > due_y, "found distinct due_y (%d) and next_due_y (%d)" % [due_y, next_due_y])

	# Pre-mark due_y as already fired on db_ctrl so S8 skips evergreen firing on db_ctrl while firing on db_cont.
	var ctrl_st: Dictionary = _EvergreenWorldCycles.state(db_ctrl)
	var ctrl_cycles: Dictionary = Dictionary(ctrl_st.get("cycles", {}))
	for cid in _EvergreenWorldCycles.CYCLE_ORDER:
		if _EvergreenWorldCycles.cycle_index_for_year(w_seed, cid, due_y) >= 0:
			var cs: Dictionary = Dictionary(ctrl_cycles.get(cid, {"fired": {}, "count": 0, "last_year": 0, "last_idx": -1}))
			var cf: Dictionary = Dictionary(cs.get("fired", {}))
			cf[str(due_y)] = "e_prefired"
			cs["fired"] = cf
			ctrl_cycles[cid] = cs
	ctrl_st["cycles"] = ctrl_cycles
	db_ctrl.put("world", ctrl_st)

	var t_cont := WorldTicker.new(sgd, db_cont, BuildGenerator.new(sgd, TestFixtures.tree(), db_cont))
	var t_ctrl := WorldTicker.new(sgd, db_ctrl, BuildGenerator.new(sgd, TestFixtures.tree(), db_ctrl))
	var rng_cont := RandomNumberGenerator.new()
	rng_cont.seed = 98765
	var rng_ctrl := RandomNumberGenerator.new()
	rng_ctrl.seed = 98765

	t_cont.tick(rng_cont, due_y, 0)
	t_ctrl.tick(rng_ctrl, due_y, 0)
	assert_eq(
		rng_cont.state,
		rng_ctrl.state,
		"firing EvergreenWorldCycles inside WorldTicker S8 draws zero values from ticker RNG"
	)

	# Snapshot after due_y, reload, and compare continuous vs reloaded runs through next_due_y:
	var rng_state_mid: int = rng_cont.state
	var mid_json: String = JSON.stringify(db_cont.to_dict())
	var db_rel: WorldDB = WorldDB.from_dict(JSON.parse_string(mid_json))
	var t_rel := WorldTicker.new(sgd, db_rel, BuildGenerator.new(sgd, TestFixtures.tree(), db_rel))
	var rng_rel := RandomNumberGenerator.new()
	rng_rel.seed = 98765
	rng_rel.state = rng_state_mid

	t_cont.tick(rng_cont, next_due_y, 0)
	t_rel.tick(rng_rel, next_due_y, 0)
	assert_eq(rng_rel.state, rng_cont.state, "reloaded ticker RNG matches continuous run through next_due_y")
	assert_eq(
		_EvergreenWorldCycles.state(db_rel),
		_EvergreenWorldCycles.state(db_cont),
		"reloaded evergreen state matches continuous run through next_due_y"
	)


func test_families_at_start_pairs_realistic_share_of_worldgen_adults_with_zero_extra_npcs() -> void:
	var gd := game_data()
	var db: WorldDB = TestFixtures.cached_world(4242)
	var sect_policy := {}
	for s in db.all("sects"):
		sect_policy[str(s.id)] = str(s.get("marriage_policy", "open")).strip_edges().to_lower()

	var eligible: Array = []
	var married_eligible: Array = []
	for p in db.living():
		if (
			str(p.get("created_by", "")) != "worldgen"
			or bool(p.get("is_beast", false))
			or bool(p.get("is_player", false))
			or str(p.get("cast_key", "")) != ""
			or float(p.get("age", 0.0)) < Families.WORLDGEN_MARRIAGE_MIN_AGE
		):
			continue
		var sid: String = str(p.get("sect_id", ""))
		if sid != "" and str(sect_policy.get(sid, "open")) == "celibate_strict":
			assert_eq(Ties.dao_lu_of(db, str(p.id)), "", "celibate_strict worldgen adult %s stays unmarried" % p.id)
			continue
		eligible.append(p)
		var sp_id: String = Ties.dao_lu_of(db, str(p.id))
		if sp_id != "":
			married_eligible.append(p)
			assert_eq(str(p.get("marital_status", "")), "married", "paired adult has marital_status=married")
			var sp: Dictionary = db.get_record("people", sp_id)
			assert_true(str(p.get("gender", "")) != str(sp.get("gender", "")), "worldgen couple is opposite sex")
			assert_eq(str(p.get("sect_id", "")), str(sp.get("sect_id", "")), "worldgen couple shares sect")
			assert_eq(str(p.get("location_id", "")), str(sp.get("location_id", "")), "worldgen couple shares place")
			assert_false(InteractionRules.shares_kin_relation(db, str(p.id), p, sp_id, sp), "worldgen couple is non-kin")
			assert_false(InteractionRules.shares_su_do_relation(db, str(p.id), p, sp_id, sp), "worldgen couple is non-su_do")
			assert_false(Families.shares_surname(gd, p, sp), "worldgen couple obeys đồng tính bất hôn (different surnames)")

	assert_true(eligible.size() >= 20, "sufficient eligible worldgen adults exist (%d)" % eligible.size())
	var share: float = float(married_eligible.size()) / maxf(float(eligible.size()), 1.0)
	assert_true(share >= 0.22 and share <= 0.38, "worldgen adult married share in ~25-35%% band (got %.3f of %d)" % [share, eligible.size()])


func test_procedural_marriages_two_parent_births_and_widow_transitions() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "marriage_c1_test"})
	var r1: String = db.add("regions", {"name": "Trung Châu", "continent_id": 1})
	var pl_open: String = db.add("places", {"name": "Thanh Bình Trấn", "region_id": r1, "kind": "town", "density": 1.4, "hidden": false})
	var pl_cel: String = db.add("places", {"name": "Lê Hoa Am", "region_id": r1, "kind": "sect", "density": 1.6, "hidden": false})
	var s_open: String = db.add("sects", {
		"name": "Thanh Vân Môn", "kind": "minor", "status": "active", "marriage_policy": "open",
		"hq_place_id": pl_open, "region_id": r1, "members": [],
	})
	var s_cel: String = db.add("sects", {
		"name": "Lê Hoa Am", "kind": "minor", "status": "active", "marriage_policy": "celibate_strict",
		"hq_place_id": pl_cel, "region_id": r1, "members": [],
	})

	# Eligible pair in open sect (husband 36, wife 33 initially to test co-parent parent_age_gap):
	var m_ok: String = db.add("people", {
		"name": "Trần Hạo", "alive": true, "gender": "male", "age": 36.0, "realm_index": 1, "stage": 1,
		"sect_id": s_open, "location_id": pl_open, "marital_status": "single", "visual_age_band": "prime",
		"npc_traits": {}, "thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"kim": 60}, "variants": {}},
	})
	var f_ok: String = db.add("people", {
		"name": "Lâm Uyển", "alive": true, "gender": "female", "age": 33.0, "realm_index": 1, "stage": 0,
		"sect_id": s_open, "location_id": pl_open, "marital_status": "single", "visual_age_band": "prime",
		"npc_traits": {}, "thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"thuy": 60}, "variants": {}},
	})
	# Protected NPCs that MUST NEVER be paired:
	var f_story_dl: String = db.add("people", {
		"name": "Bạch Ngưng Lộ", "cast_key": "bach_ngung_lo", "alive": true, "gender": "female", "age": 26.0,
		"realm_index": 1, "sect_id": s_open, "location_id": pl_open, "marital_status": "single", "visual_age_band": "youth",
	})
	var f_elderly: String = db.add("people", {
		"name": "Lão Bà", "alive": true, "gender": "female", "age": 115.0, "realm_index": 0,
		"sect_id": s_open, "location_id": pl_open, "marital_status": "single", "visual_age_band": "elderly", "aged_old": true,
	})
	var m_extra: String = db.add("people", {
		"name": "Chu Thanh", "alive": true, "gender": "male", "age": 36.0, "realm_index": 1,
		"sect_id": s_open, "location_id": pl_open, "marital_status": "single", "visual_age_band": "prime",
	})
	var m_cel: String = db.add("people", {
		"name": "Đạo Sĩ Giáp", "alive": true, "gender": "male", "age": 34.0, "realm_index": 1,
		"sect_id": s_cel, "location_id": pl_cel, "marital_status": "single", "visual_age_band": "prime",
	})
	var f_cel: String = db.add("people", {
		"name": "Ni Cô Ất", "alive": true, "gender": "female", "age": 31.0, "realm_index": 1,
		"sect_id": s_cel, "location_id": pl_cel, "marital_status": "single", "visual_age_band": "prime",
	})

	Ties.set_now(db, MapChange.abs_season(1355, 0, gd))
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var demo := _Demographics.new(gd, db, builds)
	var news: Array = []
	var count_before: int = db.count("people")
	var evs: Array = demo.tick_procedural_marriages(1355, 0, "marriage_c1_test", news, 5)

	assert_eq(db.count("people"), count_before, "procedural marriage spawns 0 extra NPCs")
	assert_eq(evs.size(), 1, "exactly 1 eligible couple paired")
	assert_eq(Ties.dao_lu_of(db, f_ok), m_ok if Ties.has_pin(db, m_ok, f_ok, "dao_lu") else m_extra, "eligible female paired with eligible male")
	var husband_id: String = Ties.dao_lu_of(db, f_ok)
	assert_true(husband_id == m_ok or husband_id == m_extra, "paired with an eligible male in same place/sect")
	assert_eq(str(db.get_record("people", f_ok).get("marital_status", "")), "married")
	assert_eq(str(db.get_record("people", husband_id).get("marital_status", "")), "married")
	assert_eq(Ties.dao_lu_of(db, f_story_dl), "", "story_dl_ cast member is protected from procedural marriage")
	assert_eq(Ties.dao_lu_of(db, f_elderly), "", "elderly visage NPC is excluded from procedural marriage")
	assert_eq(Ties.dao_lu_of(db, m_cel), "", "celibate_strict sect member is excluded")
	assert_eq(Ties.dao_lu_of(db, f_cel), "", "celibate_strict sect member is excluded")
	var m_ev: Dictionary = db.get_record("events", str(evs[0]))
	assert_eq(str(m_ev.get("type", "")), "tick_npc_marriage", "1-line marriage chronicle logged")
	assert_true(news.is_empty(), "non-newsworthy procedural marriage does NOT displace news array")

	# 2. Co-parent age rule (Codex P2-4): spouse age 33 (< 16 + 18 = 34) -> clean single-parent; age 34 -> two-parent.
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 42
	var parent_rec: Dictionary = db.get_record("people", husband_id)
	db.get_record("people", f_ok)["age"] = 33.0
	var child_underage_sp: Dictionary = demo._birth_to_parent(rng_b, parent_rec, {})
	var cid_u: String = str(child_underage_sp.id)
	assert_eq(str(child_underage_sp.get("parent_id", "")), husband_id, "primary parent_id set on single-parent birth")
	assert_eq(str(child_underage_sp.get("co_parent_id", "")), "", "underage spouse (33 < 34) rejected as co-parent")
	assert_true(Ties.has_pin(db, husband_id, cid_u, "kin"), "kin tie with primary parent")
	assert_false(Ties.has_pin(db, f_ok, cid_u, "kin"), "no kin tie with underage co-parent (33 < 34)")

	db.get_record("people", f_ok)["age"] = 34.0
	var child_rec: Dictionary = demo._birth_to_parent(rng_b, parent_rec, {})
	var cid: String = str(child_rec.id)
	assert_eq(str(child_rec.get("parent_id", "")), husband_id, "primary parent_id set")
	assert_eq(str(child_rec.get("co_parent_id", "")), f_ok, "co_parent_id set when spouse age == 34 (>= 16 + 18)")
	assert_true(Ties.has_pin(db, husband_id, cid, "kin"), "kin tie with primary parent")
	assert_true(Ties.has_pin(db, f_ok, cid, "kin"), "kin tie with eligible second married parent (age 34)")

	# 3. Widow transitions on spouse death:
	# (a) Young/prime surviving spouse -> widowed_open + late_spouse set.
	demo.old_age_death(db.get_record("people", husband_id), 1356, 0)
	var widow_young: Dictionary = db.get_record("people", f_ok)
	assert_eq(str(widow_young.get("marital_status", "")), "widowed_open", "young/prime surviving spouse becomes widowed_open")
	assert_eq(str(widow_young.get("late_spouse", "")), str(parent_rec.get("name", "")), "late_spouse records deceased spouse name")

	# 3b. Half-sibling co-parent reload check (Codex P2-5): A+B had `cid` (parent=A, co_parent=B);
	#     now B remarries C, save/reload WorldDB, then B+C has children (both B-primary and C-primary).
	var other_h_id: String = m_extra if husband_id == m_ok else m_ok
	var c_rec: Dictionary = db.get_record("people", other_h_id)
	c_rec["age"] = 36.0
	db.get_record("people", f_ok)["age"] = 36.0
	Ties.add_pinned(gd, db, f_ok, other_h_id, "dao_lu", Ties.now(db), true)
	db.get_record("people", f_ok)["marital_status"] = "married"
	c_rec["marital_status"] = "married"

	var db_sib_rel: WorldDB = WorldDB.from_dict(JSON.parse_string(JSON.stringify(db.to_dict())))
	var demo_rel := _Demographics.new(gd, db_sib_rel, BuildGenerator.new(gd, TestFixtures.tree(), db_sib_rel))
	var idx_rel: Dictionary = Families.index_star(gd, db_sib_rel, 16.0)
	# Child 2 with B as primary parent, C as co-parent:
	var child2_rec: Dictionary = demo_rel._birth_to_parent(rng_b, db_sib_rel.get_record("people", f_ok), idx_rel)
	var cid2: String = str(child2_rec.id)
	assert_eq(str(child2_rec.get("parent_id", "")), f_ok, "child2 primary parent is B")
	assert_eq(str(child2_rec.get("co_parent_id", "")), other_h_id, "child2 co-parent is C")
	assert_true(Ties.has_pin(db_sib_rel, cid, cid2, "kin"), "A+B child and B+C child pinned as half-siblings across reload")
	# Child 3 with C as primary parent, B as co-parent:
	var child3_rec: Dictionary = demo_rel._birth_to_parent(rng_b, db_sib_rel.get_record("people", other_h_id), idx_rel)
	var cid3: String = str(child3_rec.id)
	assert_eq(str(child3_rec.get("parent_id", "")), other_h_id, "child3 primary parent is C")
	assert_eq(str(child3_rec.get("co_parent_id", "")), f_ok, "child3 co-parent is B")
	assert_true(Ties.has_pin(db_sib_rel, cid, cid3, "kin"), "A+B child and C+B child pinned as half-siblings across reload")
	assert_true(Ties.has_pin(db_sib_rel, cid2, cid3, "kin"), "B+C child and C+B child pinned as siblings")

	# 3c. Procedural marriage age-gap guard (Opus P3-7) & stale married recovery (Opus P2-3):
	var db_gap := WorldDB.new()
	db_gap.put("world", {"id": "w_meta", "seed": "gap_guard_c1"})
	var rg: String = db_gap.add("regions", {"name": "Trung Châu", "continent_id": 1})
	var plg: String = db_gap.add("places", {"name": "Bình An Trấn", "region_id": rg, "kind": "town", "density": 1.4, "hidden": false})
	var young_m: String = db_gap.add("people", {
		"name": "Lý Minh", "alive": true, "gender": "male", "age": 24.0, "realm_index": 2,
		"sect_id": "", "location_id": plg, "marital_status": "single", "visual_age_band": "youth",
	})
	var old_same_realm_f: String = db_gap.add("people", {
		"name": "Trần Lam", "alive": true, "gender": "female", "age": 110.0, "realm_index": 2,
		"sect_id": "", "location_id": plg, "marital_status": "married", "visual_age_band": "prime",
	})
	Ties.set_now(db_gap, MapChange.abs_season(1355, 0, gd))
	var demo_gap := _Demographics.new(gd, db_gap, BuildGenerator.new(gd, TestFixtures.tree(), db_gap))
	var gap_evs: Array = demo_gap.tick_procedural_marriages(1355, 0, "gap_guard_c1", null, 5)
	assert_eq(gap_evs.size(), 0, "24y and 110y in same realm blocked by procedural marriage age-gap guard")
	assert_eq(Ties.dao_lu_of(db_gap, young_m), "", "young male stays unmarried when only 86y-older partner present")
	assert_eq(
		str(db_gap.get_record("people", old_same_realm_f).get("marital_status", "")),
		"widowed_open",
		"stale marital_status=married with no living dao_lu recovers cleanly to widowed_open"
	)

	# (b) Elderly/aged surviving spouse -> vowed_widow + late_spouse set.
	var old_m: String = db.add("people", {
		"name": "Lão Ông", "alive": true, "gender": "male", "age": 118.0, "realm_index": 0,
		"location_id": pl_open, "marital_status": "married", "visual_age_band": "elderly", "aged_old": true,
	})
	var old_f: String = db.add("people", {
		"name": "Lão Thái Bà", "alive": true, "gender": "female", "age": 116.0, "realm_index": 0,
		"location_id": pl_open, "marital_status": "married", "visual_age_band": "elderly", "aged_old": true,
	})
	Ties.add_pinned(gd, db, old_m, old_f, "dao_lu", Ties.now(db), true)
	demo.old_age_death(db.get_record("people", old_m), 1356, 1)
	var widow_old: Dictionary = db.get_record("people", old_f)
	assert_eq(str(widow_old.get("marital_status", "")), "vowed_widow", "elderly surviving spouse becomes vowed_widow")
	assert_eq(str(widow_old.get("late_spouse", "")), "Lão Ông", "elderly widow late_spouse set")


func test_emergent_minor_sect_collapse_and_splinter_protect_great_sects_and_quests() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "emergent_sect_c1"})
	db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})

	var r1: String = db.add("regions", {"name": "Đông Hải", "continent_id": 1, "holder": ""})
	var r2: String = db.add("regions", {"name": "Tây Mạc", "continent_id": 2, "holder": ""})
	var pl_g1: String = db.add("places", {"name": "Đông Hải Thành", "region_id": r1, "kind": "city", "type": "thanh", "bounties": true, "density": 1.4, "links": []})
	var pl_g2: String = db.add("places", {"name": "Tây Mạc Thành", "region_id": r2, "kind": "city", "type": "thanh", "bounties": true, "density": 1.3, "links": []})
	var pl_m_dead: String = db.add("places", {"name": "Tàn Cốc", "region_id": r1, "kind": "town", "type": "tran", "bounties": true, "density": 1.2, "links": []})
	var pl_m_outlying: String = db.add("places", {"name": "Tàn Cốc Ngoại Trấn", "region_id": r1, "kind": "town", "type": "tran", "bounties": true, "density": 1.1, "links": []})
	var pl_m_weak: String = db.add("places", {"name": "Suy Am", "region_id": r1, "kind": "sect", "density": 1.1, "links": []})
	var pl_m_rebel: String = db.add("places", {"name": "Phản Phong", "region_id": r1, "kind": "sect", "density": 1.1, "links": []})
	db.get_record("places", pl_m_dead)["links"] = [{"to": pl_m_outlying, "seasons": 1.0}, {"to": pl_g1, "seasons": 1.0}]
	db.get_record("places", pl_m_outlying)["links"] = [{"to": pl_m_dead, "seasons": 1.0}]
	db.get_record("places", pl_g1)["links"] = [{"to": pl_m_dead, "seasons": 1.0}]

	var g1: String = db.add("sects", {
		"name": "Thiên Xu Tông", "key": "g1", "kind": "great", "status": "active", "alignment": "chinh",
		"hq_place_id": pl_g1, "region_id": r1, "treasury": 50000.0, "state": "collapsing", "leader_id": "", "members": [],
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"levels": {"military": 6}, "attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	var g2: String = db.add("sects", {
		"name": "Thính Vũ Lâu", "key": "g2", "kind": "great", "status": "active", "alignment": "ma",
		"hq_place_id": pl_g2, "region_id": r2, "treasury": 50000.0, "state": "steady", "leader_id": "", "members": [],
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"levels": {"military": 6}, "attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	var g1_head_c := TestFixtures.character({"hoa": 60.0}, 50, 2, 0)
	g1_head_c.name = "Thiên Xu Tông Chủ"
	g1_head_c.location_id = pl_g1
	g1_head_c.sect_id = g1
	g1_head_c.sect_rank = "tong_chu"
	g1_head_c.linh_thach = 5000
	var g1_head: String = db.add("people", g1_head_c.to_dict())
	db.get_record("sects", g1)["leader_id"] = g1_head
	db.get_record("sects", g1)["members"] = [g1_head]

	db.get_record("regions", r1)["holder"] = g1
	db.get_record("regions", r2)["holder"] = g2
	db.get_record("places", pl_g2)["holder"] = g2
	db.put("markets", {"id": "mk_g1", "sect_id": g1, "pool": 10000.0})
	db.put("markets", {"id": "mk_g2", "sect_id": g2, "pool": 10000.0})

	# Minor 1: will become 0 living members + non-zero treasury + outlying holding + REAL offered & active quests!
	var m_dead: String = db.add("sects", {
		"name": "Tàn Kiếm Phái", "key": "m_dead", "kind": "minor", "status": "active", "alignment": "chinh",
		"lord_id": g1, "loyalty": 60.0, "loyalty_state": "loyal", "leader_id": "", "members": [],
		"hq_place_id": pl_m_dead, "region_id": r1, "treasury": 1200.0, "state": "steady",
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"levels": {"military": 1}, "attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	db.get_record("places", pl_m_dead)["sect_id"] = m_dead
	db.get_record("places", pl_m_dead)["holder"] = m_dead
	db.get_record("places", pl_m_dead)["territory"] = m_dead
	db.get_record("places", pl_m_outlying)["holder"] = m_dead
	db.get_record("places", pl_m_outlying)["territory"] = m_dead

	# Minor 2: 0 Trúc Cơ+ elders, collapsing treasury, player is a member (must be freed safely!).
	var m_weak: String = db.add("sects", {
		"name": "Suy Vi Các", "key": "m_weak", "kind": "minor", "status": "active", "alignment": "trung",
		"lord_id": g1, "loyalty": 60.0, "loyalty_state": "loyal", "members": [],
		"hq_place_id": pl_m_weak, "region_id": r1, "treasury": 0.0, "state": "collapsing",
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"levels": {"military": 1}, "attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	db.add("people", {
		"name": "Đệ Tử Luyện Khí", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 0, "sect_id": m_weak, "location_id": pl_m_weak,
	})
	var pl_char := TestFixtures.character({"hoa": 60.0}, 50, 1, 0)
	pl_char.name = "Chủ Nhân Công"
	pl_char.is_player = true
	pl_char.sect_id = m_weak
	pl_char.sect_rank = "noi_mon"
	pl_char.location_id = pl_m_dead
	pl_char.linh_thach = 500
	var pl_id: String = db.add("people", pl_char.to_dict())
	pl_char.id = pl_id

	# Generate REAL offered & accepted (state == "active") quests from m_dead via QuestService / QuestGenerator:
	var md_spk_c := TestFixtures.character({"moc": 55.0}, 50, 1, 0)
	md_spk_c.name = "Tàn Kiếm Chấp Sự"
	md_spk_c.location_id = pl_m_dead
	md_spk_c.sect_id = m_dead
	md_spk_c.sect_rank = "tong_chu"
	md_spk_c.linh_thach = 2500
	var md_spk_id: String = db.add("people", md_spk_c.to_dict())
	db.get_record("sects", m_dead)["leader_id"] = md_spk_id
	db.get_record("sects", m_dead)["members"] = [md_spk_id]
	var adv_c := TestFixtures.character({"thuy": 55.0}, 50, 1, 0)
	adv_c.name = "Tán Tu Địch Thủ"
	adv_c.location_id = pl_m_outlying
	adv_c.linh_thach = 1500
	var adv_id: String = db.add("people", adv_c.to_dict())
	var peer_c := TestFixtures.character({"kim": 55.0}, 50, 0, 0)
	peer_c.name = "Thiên Xu Sứ Giả"
	peer_c.location_id = pl_m_dead
	peer_c.sect_id = g1
	peer_c.sect_rank = "noi_mon"
	peer_c.linh_thach = 1000
	var peer_id: String = db.add("people", peer_c.to_dict())
	(db.get_record("sects", g1)["members"] as Array).append(peer_id)
	db.log_event(1254, 0, "grudge", "Tán Tu Địch Thủ gây thù với Tàn Kiếm Chấp Sự.", [md_spk_id, adv_id], [pl_m_dead, pl_m_outlying], [], {"adversary_id": adv_id})
	db.log_event(1254, 1, "shortage", "Tàn Kiếm Phái thiếu linh dược tại Tàn Cốc.", [md_spk_id, m_dead], [pl_m_dead, pl_m_outlying], [], {})
	var sheet_q := StatSheet.build(pl_char, gd, db, TestFixtures.tree())
	var qsvc := _QuestService.new(gd, db, null, ItemFactory.new(gd), null, _QuestBoard.new(gd, db, null))
	var s_idx_q: int = MapChange.abs_season(1254, 3, gd)
	var off_a: Dictionary = qsvc.offer_from_sect(pl_char, sheet_q, m_dead, pl_m_dead, 4242, s_idx_q, {"ignore_season_offer_limit": true})
	assert_true(bool(off_a.get("ok", false)), "real offered sect quest generated for m_dead (%s)" % str(off_a.get("reason", "")))
	var q_offered_id: String = str((off_a.quest as Dictionary).id)
	var off_b: Dictionary = qsvc.offer_from_sect(pl_char, sheet_q, m_dead, pl_m_dead, 4243, s_idx_q, {"ignore_season_offer_limit": true})
	assert_true(bool(off_b.get("ok", false)), "second real sect quest generated for m_dead (%s)" % str(off_b.get("reason", "")))
	var q_active_id: String = str((off_b.quest as Dictionary).id)
	var acc_b: Dictionary = qsvc.accept(pl_char, q_active_id, s_idx_q)
	assert_true(bool(acc_b.get("ok", false)), "second real sect quest accepted into state=active")
	assert_eq(str(db.get_record("quests", q_offered_id).get("state", "")), "offered")
	assert_eq(str(db.get_record("quests", q_active_id).get("state", "")), "active")
	# Now extinguish m_dead's sole NPC member so m_dead has 0 living members and collapses in 1255!
	db.get_record("people", md_spk_id)["alive"] = false
	db.mark_dead(md_spk_id)

	# Minor 3: Low loyalty (<= 15) vassal during suzerain war -> switches to rival Great Sect g2.
	var m_rebel: String = db.add("sects", {
		"name": "Phản Phong Đường", "key": "m_rebel", "kind": "minor", "status": "active", "alignment": "trung",
		"lord_id": g1, "loyalty": 10.0, "loyalty_state": "defiant",
		"hq_place_id": pl_m_rebel, "region_id": r1, "treasury": 2000.0, "state": "steady",
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"levels": {"military": 2}, "attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	db.add("people", {
		"name": "Phản Phong Tông Chủ", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 2, "sect_id": m_rebel, "location_id": pl_m_rebel,
	})
	# Put g1 and g2 at war so g2 welcomes m_rebel!
	SectPolitics.open_scripted_war(db, g2, g1, {"kind": "border_clash", "name": "Biên Cương", "threshold": 30}, 1255, 0)
	db.get_record("sects", g2).attitude[m_rebel] = 20.0

	var money := MoneyLedger.new(db)
	money.open_season()
	var m_before: float = money.money_in_world()

	# 1. Before Year 1250: emergent minor politics must NOT fire.
	var pre_news: Array = SectPolitics._emergent_minor_politics(gd, db, money, 1249, 3)
	assert_true(pre_news.is_empty(), "emergent minor politics stays gated before Year 1250")
	assert_eq(str(db.get_record("sects", m_dead).status), "active", "m_dead untouched before 1250")
	assert_eq(str(db.get_record("sects", m_rebel).lord_id), g1, "m_rebel untouched before 1250")

	# 2. At Year 1255: m_dead collapses immediately (0 living members), m_rebel switches to g2,
	#    and Great Sect g1 (despite 0 members & collapsing state!) stays strictly active!
	var news_1: Array = SectPolitics._emergent_minor_politics(gd, db, money, 1255, 0)
	assert_false(news_1.is_empty(), "emergent minor politics logs collapse and splinter chronicles")
	assert_eq(str(db.get_record("sects", m_dead).status), "fallen", "empty minor sect collapses to fallen")
	assert_eq(str(db.get_record("sects", m_dead).get("hq_place_id", "")), pl_m_dead, "fallen sect preserves historical hq_place_id")
	assert_eq(str(db.get_record("places", pl_m_dead).get("sect_id", "")), "", "collapsed HQ sect_id cleared")
	assert_eq(str(db.get_record("places", pl_m_dead).get("holder", "")), g1, "collapsed HQ holder transferred to suzerain")
	assert_eq(str(db.get_record("places", pl_m_outlying).get("holder", "")), g1, "outlying holding transferred to suzerain (Codex P1-3)")
	assert_eq(str(db.get_record("places", pl_g2).get("holder", "")), g2, "unrelated place holder untouched")
	var fallen_holders: int = 0
	for pl_check in db.all("places"):
		if str(pl_check.get("holder", "")) == m_dead or str(pl_check.get("territory", "")) == m_dead:
			fallen_holders += 1
	assert_eq(fallen_holders, 0, "0 places retain fallen sect as holder or territory")

	var q_off_after: Dictionary = db.get_record("quests", q_offered_id)
	var q_act_after: Dictionary = db.get_record("quests", q_active_id)
	assert_eq(str(q_off_after.get("offerer_sect_id", "")), g1, "real offered quest rehomed to suzerain lord")
	assert_eq(str(q_off_after.get("offerer_root_id", "")), g1_head, "real offered quest speaker rebound to living suzerain rep")
	assert_eq(str(q_off_after.get("rehomed_from_sect", "")), m_dead, "offered quest rehomed_from_sect tracked")
	assert_eq(str(q_act_after.get("offerer_sect_id", "")), g1, "real active quest rehomed to suzerain lord")
	assert_eq(str(q_act_after.get("offerer_root_id", "")), g1_head, "real active quest speaker rebound to living suzerain rep")
	assert_eq(str(q_act_after.get("rehomed_from_sect", "")), m_dead, "active quest rehomed_from_sect tracked")
	qsvc.on_season_end(pl_char, sheet_q, 1255, 0, {"season_idx": s_idx_q + 1, "seed": 4242, "refresh_board": false})
	assert_eq(
		str(db.get_record("quests", q_active_id).get("state", "")),
		"active",
		"rehomed real active quest survives QuestService.on_season_end without orphaning/dropping"
	)

	assert_near(money.money_in_world(), m_before, 1e-6, "Formula H money conservation holds on collapse")
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "Formula H ledger gap == 0")

	assert_eq(str(db.get_record("sects", m_rebel).lord_id), g2, "critical-loyalty vassal switches to rival Great Sect during war")
	assert_eq(str(db.get_record("sects", g1).status), "active", "Great Sect g1 is NEVER collapsed by emergent minor-sect rule")

	# 3. Sustained vitality collapse (no living Trúc Cơ+ elders for EMERGENT_COLLAPSE_SEASONS):
	for step_i in range(1, SectPolitics.EMERGENT_COLLAPSE_SEASONS):
		SectPolitics._emergent_minor_politics(gd, db, money, 1255 + step_i / 4, step_i % 4)
	assert_eq(str(db.get_record("sects", m_weak).status), "fallen", "sustained collapsing minor sect with 0 Trúc Cơ+ elders falls")
	var pl_after: Dictionary = db.get_record("people", pl_id)
	assert_eq(str(pl_after.get("sect_id", "")), "", "player safely released from collapsed minor sect")
	assert_eq(str(pl_after.get("former_sect_id", "")), m_weak, "player records former_sect_id cleanly")
	assert_eq(SectPolitics.last_released_player_sect_id, m_weak, "SectPolitics tracks last_released_player_sect_id")

	# 4. Break away to independence when no rival Great Sect is willing:
	var m_ind: String = db.add("sects", {
		"name": "Cô Lập Môn", "key": "m_ind", "kind": "minor", "status": "active", "alignment": "trung",
		"lord_id": g1, "loyalty": 8.0, "loyalty_state": "defiant",
		"hq_place_id": pl_g1, "region_id": r1, "treasury": 1000.0, "state": "steady",
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"levels": {"military": 2}, "attitude": {}, "grudge": {}, "relation": {g2: "feud"}, "truce": {}, "wars": [],
	})
	db.get_record("sects", g2).relation[m_ind] = "feud"
	db.add("people", {
		"name": "Cô Lập Trưởng Lão", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 2, "sect_id": m_ind, "location_id": pl_g1,
	})
	var ind_news: Array = SectPolitics._emergent_minor_politics(gd, db, money, 1260, 0)
	assert_false(ind_news.is_empty(), "independent breakaway logs chronicle")
	assert_eq(str(db.get_record("sects", m_ind).get("lord_id", "")), "", "vassal breaks away to independent when no rival accepts")
	assert_eq(str(db.get_record("sects", m_ind).get("loyalty_state", "")), "independent", "loyalty_state set to independent")

	# 5. Regional crisis_pressure expiry boundary (Codex P3-2): active at +7, expired at +8.
	var db_cp := WorldDB.new()
	db_cp.put("world", {"id": "w_meta", "seed": "cp_boundary_c1"})
	db_cp.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})
	var r_cp: String = db_cp.add("regions", {"name": "Bắc Cương", "continent_id": 1, "holder": ""})
	var pl_cp: String = db_cp.add("places", {"name": "Bắc Thành", "region_id": r_cp, "kind": "sect"})
	var g_cp: String = db_cp.add("sects", {
		"name": "Bắc Tông", "key": "g_cp", "kind": "great", "status": "active", "alignment": "trung",
		"hq_place_id": pl_cp, "region_id": r_cp, "treasury": 50000.0, "state": "steady",
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	db_cp.get_record("regions", r_cp)["holder"] = g_cp
	var v_cp: String = db_cp.add("sects", {
		"name": "Bắc Phụ Tông", "key": "v_cp", "kind": "minor", "status": "active", "alignment": "trung",
		"lord_id": g_cp, "loyalty": 10.0, "loyalty_state": "defiant", "critical_loyalty_seasons": 0,
		"hq_place_id": pl_cp, "region_id": r_cp, "treasury": 2000.0, "state": "steady",
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	db_cp.add("people", {"name": "Bắc Trưởng Lão", "alive": true, "is_player": false, "is_beast": false, "realm_index": 2, "sect_id": v_cp, "location_id": pl_cp})
	var base_abs: int = MapChange.abs_season(1262, 0, gd)
	db_cp.get_record("regions", r_cp)["crisis_pressure"] = {"expires_season": base_abs + 8}
	# At +8 (1264 season 0): expired -> peaceful steady lord -> must NOT splinter on crit_s == 1 (< prolonged 6).
	SectPolitics._emergent_minor_politics(gd, db_cp, null, 1264, 0)
	assert_eq(str(db_cp.get_record("sects", v_cp).get("lord_id", "")), g_cp, "crisis_pressure at +8 is expired (no splinter)")
	# Reset streak and test at +7 (1263 season 3): active -> MUST splinter on crit_s == 1.
	db_cp.get_record("sects", v_cp)["critical_loyalty_seasons"] = 0
	SectPolitics._emergent_minor_politics(gd, db_cp, null, 1263, 3)
	assert_eq(str(db_cp.get_record("sects", v_cp).get("lord_id", "")), "", "crisis_pressure at +7 is active (triggers splinter)")

	# 6. Independent minor sect collapse (lord_id == "") must NOT blank offerer_sect_id on active quests:
	var m_ind_dead: String = db.add("sects", {
		"name": "Độc Lập Phái", "key": "m_ind_dead", "kind": "minor", "status": "active", "alignment": "trung",
		"lord_id": "", "loyalty": 50.0, "loyalty_state": "independent", "leader_id": "", "members": [],
		"hq_place_id": pl_m_outlying, "region_id": r1, "treasury": 500.0, "state": "steady",
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"levels": {"military": 1}, "attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	var q_ind_id: String = db.add("quests", {
		"state": "active", "offer_kind": "sect", "offerer_id": m_ind_dead, "offerer_sect_id": m_ind_dead,
		"offerer_root_id": "", "place_id": pl_m_outlying,
	})
	SectPolitics._emergent_minor_politics(gd, db, money, 1261, 0)
	assert_eq(str(db.get_record("sects", m_ind_dead).get("status", "")), "fallen", "empty independent minor sect collapses")
	assert_eq(
		str(db.get_record("quests", q_ind_id).get("offerer_sect_id", "")),
		m_ind_dead,
		"independent collapse preserves offerer_sect_id for QuestService normal orphan path"
	)


func test_game_session_collapse_player_release_and_widow_fields_survive_sync_and_reload() -> void:
	var s := track_session(TestFixtures.cached_small_session(4242, {"mode": "roll", "gender": "male", "origin": "tan_tu"}))
	var gd := s.gd

	s.pending_event = {}
	s.year = 1255
	s.season = 0
	s.player.age = 24.0
	s.player.lifespan_bonus = 500.0
	var loc_id: String = s.player.location_id
	var loc_rec: Dictionary = s.db.get_record("places", loc_id)
	var reg_id: String = str(loc_rec.get("region_id", ""))
	var great_lord_id: String = ""
	for raw_s in s.db.all("sects"):
		if raw_s is Dictionary and str((raw_s as Dictionary).get("kind", "")) == "great" and str((raw_s as Dictionary).get("status", "active")) == "active":
			great_lord_id = str((raw_s as Dictionary).id)
			break

	# Create a minor sect on the brink of sustained vitality collapse (7/8 seasons) with player as a member.
	var m_sid: String = s.db.add("sects", {
		"name": "Tàn Hoa Môn", "key": "tan_hoa_test", "kind": "minor", "status": "active", "alignment": "trung",
		"lord_id": great_lord_id, "loyalty": 60.0, "loyalty_state": "loyal",
		"hq_place_id": loc_id, "region_id": reg_id, "treasury": 0.0, "state": "collapsing",
		"collapse_vitality_seasons": 7, "critical_loyalty_seasons": 0, "unpaid_seasons": 0, "strained_seasons": 0,
		"s0": 100.0, "leader_id": "", "members": [s.player.id],
		"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"levels": {"holdings": 1, "institutions": 1, "military": 1, "trade": 1},
		"invested": {"holdings": 1000.0, "institutions": 1000.0, "military": 1000.0, "trade": 1000.0},
		"attitude": {}, "grudge": {}, "relation": {}, "truce": {}, "wars": [],
	})
	s.player.sect_id = m_sid
	s.player.sect_rank = "noi_mon"
	s.player.former_sect_id = ""

	# Also bind an elderly dao_lu spouse who will die of old age during the exact same season tick!
	var sp_c := TestFixtures.character({"thuy": 50.0}, 50, 0, 0)
	sp_c.name = "Tô Vãn Tình"
	sp_c.gender = "female"
	sp_c.age = 119.95
	sp_c.location_id = loc_id
	sp_c.lifespan_bonus = 0.0
	sp_c.perks = []
	var sp_d: Dictionary = sp_c.to_dict()
	sp_d["marital_status"] = "married"
	var sp_id: String = s.db.add("people", sp_d)
	# Sync live adult player.age (24.0) & sect fields to WorldDB before Ties.add_pinned enforces the 18+ invariant.
	s.sync_player()
	Ties.set_now(s.db, s.season_index())
	var pin_res: Dictionary = Ties.add_pinned(gd, s.db, s.player.id, sp_id, "dao_lu", s.season_index(), true)
	assert_true(bool(pin_res.ok), "authored dao_lu pin succeeded for adult player: %s" % str(pin_res))
	s.player.marital_status = "married"
	s.sync_player()

	# Advance 1 season through live GameSession._pass_season (via cultivate):
	s.cultivate(1)

	assert_eq(str(s.db.get_record("sects", m_sid).get("status", "")), "fallen", "player minor sect collapsed during season")
	assert_eq(s.player.sect_id, "", "live Character.sect_id cleared on collapse (not reversed by sync_player)")
	assert_eq(s.player.sect_rank, "", "live Character.sect_rank cleared on collapse")
	assert_eq(s.player.former_sect_id, m_sid, "live Character.former_sect_id recorded")
	assert_eq(s.player.marital_status, "widowed_open", "live Character.marital_status synced to widowed_open")
	assert_eq(s.player.late_spouse, "Tô Vãn Tình", "live Character.late_spouse synced")
	assert_eq(s.player.late_dao_lu, sp_id, "live Character.late_dao_lu synced")
	assert_true(s.sect_members.standing(m_sid, s.player.id) >= 0.0, "collapse release incurs zero desertion standing penalty")

	# Explicit sync_player() must NEVER erase former_sect_id or widow fields:
	s.sync_player()
	var p_db: Dictionary = s.db.get_record("people", s.player.id)
	assert_eq(str(p_db.get("sect_id", "")), "", "DB sect_id remains cleared after sync_player")
	assert_eq(str(p_db.get("former_sect_id", "")), m_sid, "DB former_sect_id survives sync_player")
	assert_eq(str(p_db.get("marital_status", "")), "widowed_open", "DB marital_status survives sync_player")
	assert_eq(str(p_db.get("late_spouse", "")), "Tô Vãn Tình", "DB late_spouse survives sync_player")
	assert_eq(str(p_db.get("late_dao_lu", "")), sp_id, "DB late_dao_lu survives sync_player")

	# Save/reload round-trip through JSON into a fresh GameSession:
	var saved_s_json: String = JSON.stringify(s.to_dict())
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s_rel := track_session(GameSession.new(gd, llm2, TestFixtures.tree()))
	s_rel.ratings_background = false
	var lr1: Dictionary = s_rel.load_dict(JSON.parse_string(saved_s_json))
	assert_true(bool(lr1.ok), "session reloaded cleanly after collapse & widow transition")
	assert_eq(s_rel.player.sect_id, "", "reloaded player.sect_id stays empty")
	assert_eq(s_rel.player.former_sect_id, m_sid, "reloaded player.former_sect_id preserved")
	assert_eq(s_rel.player.marital_status, "widowed_open", "reloaded player.marital_status preserved")
	assert_eq(s_rel.player.late_spouse, "Tô Vãn Tình", "reloaded player.late_spouse preserved")
	assert_eq(s_rel.player.late_dao_lu, sp_id, "reloaded player.late_dao_lu preserved")
	var p_db_rel: Dictionary = s_rel.db.get_record("people", s_rel.player.id)
	assert_eq(str(p_db_rel.get("former_sect_id", "")), m_sid, "reloaded DB former_sect_id preserved")
	assert_eq(str(p_db_rel.get("marital_status", "")), "widowed_open", "reloaded DB marital_status preserved")
	assert_eq(str(p_db_rel.get("late_spouse", "")), "Tô Vãn Tình", "reloaded DB late_spouse preserved")
	assert_eq(str(p_db_rel.get("late_dao_lu", "")), sp_id, "reloaded DB late_dao_lu preserved")


func test_all_ten_c1_chronicle_keys_render_clean_en_and_vi_without_raw_vi_fallback() -> void:
	var gd := game_data()
	var loc_en := TestFixtures.shared_loc("en")
	var loc_vi := TestFixtures.shared_loc("vi")

	# 1. Verify live-emitted EvergreenWorldCycles events render cleanly in EN & VI (and carry grand_auctions venue metadata).
	var db: WorldDB = _make_minimal_evergreen_world("l10n_c1_seed_99")
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var emitted_by_key := {}
	for yr in range(1350, 1520):
		for s_i in range(4):
			for eid in _EvergreenWorldCycles.tick_season(db, gd, yr, s_i, "l10n_c1_seed_99", null, builds):
				var ev: Dictionary = db.get_record("events", str(eid))
				var ev_d: Dictionary = Dictionary(ev.get("data", {}))
				assert_false(ev.has("text_key"), "Opus P3-10: no redundant top-level text_key on %s" % str(eid))
				var tk: String = str(ev_d.get("text_key", ""))
				if tk != "" and not emitted_by_key.has(tk):
					emitted_by_key[tk] = ev

	var auction_ev: Dictionary = emitted_by_key.get("history.evergreen_grand_auction", {})
	assert_false(auction_ev.is_empty(), "live evergreen_grand_auction event emitted")
	var auc_d: Dictionary = Dictionary(auction_ev.get("data", {}))
	var auc_tp: Dictionary = Dictionary(auc_d.get("text_params", {}))
	assert_true(
		str(auc_tp.get("auction_venue", "")) in ["Lam Yên Linh Dược Đấu Giá Hội", "Tùng Đào Trân Mộc Đấu Giá Hội"],
		"grand auction pulls venue name from economy.json grand_auctions (got '%s')" % str(auc_tp.get("auction_venue", ""))
	)
	assert_true(str(auc_tp.get("co_host_sect", "")) != "", "grand auction populates co_host_sect")
	assert_true(str(auc_tp.get("theme_en", "")) != "", "grand auction populates venue theme_en from economy.json")

	# 2. Verify ALL 10 C1 history.* keys render clean EN (zero raw VI fallback, zero unresolved tokens) AND clean VI
	#    from the single-source-of-truth .po catalogs (Opus P3-11).
	var samples := {
		"history.evergreen_secret_realm": emitted_by_key.get("history.evergreen_secret_realm", {}),
		"history.evergreen_beast_tide": emitted_by_key.get("history.evergreen_beast_tide", {}),
		"history.evergreen_grand_auction": auction_ev,
		"history.evergreen_sect_tournament": emitted_by_key.get("history.evergreen_sect_tournament", {}),
		"history.evergreen_prodigy_wave": emitted_by_key.get("history.evergreen_prodigy_wave", {}),
		"history.tick_npc_marriage": {
			"text": "Trần Hạo và Lâm Uyển kết thành đạo lữ tại Thanh Bình Trấn.",
			"data": {
				"text_key": "history.tick_npc_marriage",
				"text_params": {"year": 1355, "season": 0, "a": "Trần Hạo", "b": "Lâm Uyển", "place": "Thanh Bình Trấn"},
			},
		},
		"history.sect_fallen": {
			"text": "Tàn Kiếm Phái diệt vong.",
			"data": {
				"text_key": "history.sect_fallen",
				"text_params": {"s1": "Tàn Kiếm Phái"},
			},
		},
		"history.sect_minor_collapsed": {
			"text": "Năm 1255, Suy Vi Các suy kiệt khí số, chính thức diệt vong để lại di chỉ hoang phế.",
			"data": {
				"text_key": "history.sect_minor_collapsed",
				"text_params": {"year": 1255, "season": 0, "s1": "Suy Vi Các", "cause": "suy kiệt khí số"},
			},
		},
		"history.vassal_splinter_switch": {
			"text": "Năm 1255, Phản Phong Đường bất mãn ách thống trị của Thiên Xu Tông, nhân biến loạn tách ra quy phục Thính Vũ Lâu.",
			"data": {
				"text_key": "history.vassal_splinter_switch",
				"text_params": {"year": 1255, "season": 0, "s1": "Phản Phong Đường", "s2": "Thiên Xu Tông", "s3": "Thính Vũ Lâu"},
			},
		},
		"history.vassal_splinter_independent": {
			"text": "Năm 1260, Cô Lập Môn nhân thời biến cố thoát ly khỏi Thiên Xu Tông, tuyên bố tự lập môn hộ.",
			"data": {
				"text_key": "history.vassal_splinter_independent",
				"text_params": {"year": 1260, "season": 0, "s1": "Cô Lập Môn", "s2": "Thiên Xu Tông"},
			},
		},
	}

	assert_eq(samples.size(), 10, "all 10 C1 chronicle keys tested")
	for key in samples.keys():
		var ev_rec: Dictionary = samples[key] as Dictionary
		assert_false(ev_rec.is_empty(), "%s sample event exists" % key)
		var raw_vi: String = str(ev_rec.get("text", ""))
		var en_out: String = loc_en.render_chronicle(ev_rec)
		var vi_out: String = loc_vi.render_chronicle(ev_rec)
		assert_true(en_out != "", "%s renders non-empty EN from .po" % key)
		assert_true(vi_out != "", "%s renders non-empty VI from .po" % key)
		assert_false(en_out.contains("{"), "%s EN has zero unresolved placeholders: %s" % [key, en_out])
		assert_false(vi_out.contains("{"), "%s VI has zero unresolved placeholders: %s" % [key, vi_out])
		assert_true(en_out != raw_vi, "%s EN does not fall back to raw Vietnamese text: %s" % [key, en_out])
		assert_false(en_out.begins_with("Năm "), "%s EN does not start with raw Vietnamese 'Năm ': %s" % [key, en_out])
		assert_false(en_out.contains("kết thành đạo lữ"), "%s EN has no raw Vietnamese marriage prose" % key)
		assert_false(en_out.contains("diệt vong"), "%s EN has no raw Vietnamese collapse prose" % key)
		assert_false(en_out.contains("thoát ly khỏi"), "%s EN has no raw Vietnamese splinter prose" % key)


func test_courtship_arc_24_actors_protected_and_same_surname_guard_blocks_matching_surnames() -> void:
	var gd := game_data()
	var cle: Dictionary = gd.file("cast_life_events")
	var arc_actors := {}
	for raw_arc in Array(cle.get("courtship_arcs", [])):
		if raw_arc is Dictionary:
			var a_k: String = str((raw_arc as Dictionary).get("actor_a", "")).strip_edges()
			var b_k: String = str((raw_arc as Dictionary).get("actor_b", "")).strip_edges()
			if a_k != "":
				arc_actors[a_k] = true
			if b_k != "":
				arc_actors[b_k] = true
	assert_eq(arc_actors.size(), 24, "cast_life_events.json has 24 courtship_arcs actors")
	var prot_map: Dictionary = _Demographics._collect_courtship_arc_keys(gd)
	for ck in arc_actors.keys():
		assert_true(
			_Demographics._is_story_dl_protected({"cast_key": ck}, prot_map),
			"courtship_arcs actor '%s' is protected from procedural marriage" % ck
		)

	# Compound & single-word Hán-Việt surname helper verification.
	assert_eq(Families.surname_of(gd, "Tư Không Minh"), "Tư Không", "compound surname Tư Không parsed whole")
	assert_eq(Families.surname_of(gd, "Âu Dương Lan"), "Âu Dương", "compound surname Âu Dương parsed whole")
	assert_eq(Families.surname_of(gd, "Hoàng Phủ Kiếm"), "Hoàng Phủ", "compound surname Hoàng Phủ parsed whole")
	assert_true(Families.shares_surname(gd, {"name": "Lý Thanh"}, {"name": "Lý Tuyết"}), "same single surname blocked")
	assert_true(Families.shares_surname(gd, {"name": "Tư Không Minh"}, {"name": "Tư Không Nguyệt"}), "same compound surname blocked")
	assert_false(Families.shares_surname(gd, {"name": "Tư Không Minh"}, {"name": "Tư Mã Nguyệt"}), "distinct compound surnames allowed")

	# Live procedural marriage pass: 20 previously-unprotected courtship actors + same-surname pairs must NOT marry,
	# while distinct compound-surname pair (Tư Không vs Tư Mã) CAN marry!
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "guard_c1_test"})
	var r1: String = db.add("regions", {"name": "Trung Châu", "continent_id": 1})
	var pl: String = db.add("places", {"name": "Thanh Bình Trấn", "region_id": r1, "kind": "town", "density": 1.5, "hidden": false})
	var s_open: String = db.add("sects", {"name": "Thanh Vân Môn", "kind": "minor", "status": "active", "marriage_policy": "open", "hq_place_id": pl, "region_id": r1, "members": []})
	var ca_m: String = db.add("people", {
		"name": "Đinh Phá Sơn", "cast_key": "dinh_pha_son", "alive": true, "gender": "male", "age": 30.0,
		"realm_index": 1, "sect_id": s_open, "location_id": pl, "marital_status": "single", "visual_age_band": "prime",
	})
	var ca_f: String = db.add("people", {
		"name": "Đỗ Tiểu Liên", "cast_key": "do_tieu_lien", "alive": true, "gender": "female", "age": 28.0,
		"realm_index": 1, "sect_id": s_open, "location_id": pl, "marital_status": "single", "visual_age_band": "prime",
	})
	var same_m: String = db.add("people", {
		"name": "Âu Dương Hạo", "alive": true, "gender": "male", "age": 32.0,
		"realm_index": 1, "sect_id": s_open, "location_id": pl, "marital_status": "single", "visual_age_band": "prime",
	})
	var same_f: String = db.add("people", {
		"name": "Âu Dương Lan", "alive": true, "gender": "female", "age": 29.0,
		"realm_index": 1, "sect_id": s_open, "location_id": pl, "marital_status": "single", "visual_age_band": "prime",
	})
	var ok_m: String = db.add("people", {
		"name": "Tư Không Minh", "alive": true, "gender": "male", "age": 33.0,
		"realm_index": 1, "sect_id": s_open, "location_id": pl, "marital_status": "single", "visual_age_band": "prime",
	})
	var ok_f: String = db.add("people", {
		"name": "Tư Mã Nguyệt", "alive": true, "gender": "female", "age": 30.0,
		"realm_index": 1, "sect_id": s_open, "location_id": pl, "marital_status": "single", "visual_age_band": "prime",
	})

	Ties.set_now(db, MapChange.abs_season(1201, 0, gd))
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var demo := _Demographics.new(gd, db, builds)
	var evs: Array = demo.tick_procedural_marriages(1201, 0, "guard_c1_test", null, 5)
	assert_eq(Ties.dao_lu_of(db, ca_m), "", "courtship_arcs male dinh_pha_son never hijacked by procedural marriage")
	assert_eq(Ties.dao_lu_of(db, ca_f), "", "courtship_arcs female do_tieu_lien never hijacked by procedural marriage")
	assert_false(Ties.has_pin(db, same_m, same_f, "dao_lu"), "same compound surname Âu Dương pair blocked")
	assert_true(evs.size() >= 1, "valid distinct-surname couple paired")
	assert_false(
		Families.shares_surname(gd, db.get_record("people", ok_m), db.get_record("people", Ties.dao_lu_of(db, ok_m)))
		if Ties.dao_lu_of(db, ok_m) != ""
		else false,
		"any paired spouse has a different surname"
	)

	# Verify pair_worldgen_marriages also blocks same-surname worldgen NPCs.
	var db2 := WorldDB.new()
	var pl2: String = db2.add("places", {"name": "Trấn A", "kind": "town", "hidden": false})
	var wm1: String = db2.add("people", {"name": "Hoàng Phủ Kiếm", "alive": true, "created_by": "worldgen", "gender": "male", "age": 36.0, "realm_index": 1, "sect_id": "", "location_id": pl2})
	var wf1: String = db2.add("people", {"name": "Hoàng Phủ Nhu", "alive": true, "created_by": "worldgen", "gender": "female", "age": 34.0, "realm_index": 1, "sect_id": "", "location_id": pl2})
	Ties.set_now(db2, 4800)
	var n_wg: int = Families.pair_worldgen_marriages(gd, db2, "wg_same_sn", 4800, 0.90)
	assert_eq(n_wg, 0, "pair_worldgen_marriages blocks same compound surname Hoàng Phủ pair")
	assert_eq(Ties.dao_lu_of(db2, wm1), "")
	assert_eq(Ties.dao_lu_of(db2, wf1), "")


func test_clan_id_passthrough_ripple_black_markets_and_continent_features_wired() -> void:
	var s := track_session(TestFixtures.cached_session(4242, {"mode": "roll", "gender": "male", "origin": "tan_tu"}))
	s.pending_event = {}

	# 1. WorldBuilder copies clan_id onto cast people (85 authored clan members).
	var with_clan: Array = s.db.all("people").filter(func(p): return str(p.get("clan_id", "")) != "")
	assert_true(with_clan.size() >= 80, "WorldBuilder propagated clan_id onto cast people (%d)" % with_clan.size())

	# 2. InteractionService._ripple_clan_attitude includes living same-clan_id members even without a kin pin.
	var c_target_id: String = s.db.add("people", {"name": "Tiêu Giáp", "alive": true, "is_beast": false, "is_player": false, "attitude": 10, "clan_id": "test_clan_x"})
	var c_peer_id: String = s.db.add("people", {"name": "Tiêu Ất", "alive": true, "is_beast": false, "is_player": false, "attitude": 5, "clan_id": "test_clan_x"})
	var c_other_id: String = s.db.add("people", {"name": "Trần Bính", "alive": true, "is_beast": false, "is_player": false, "attitude": 5, "clan_id": "test_clan_y"})
	var fx_lines: Array = []
	s.interactions._apply_attitude(s.db.get_record("people", c_target_id), 12, fx_lines, true)
	assert_true(int(s.db.get_record("people", c_peer_id).get("attitude", 0)) > 5, "same-clan_id member receives attitude ripple without direct kin tie")
	assert_eq(int(s.db.get_record("people", c_other_id).get("attitude", 0)), 5, "different clan_id member is unaffected")

	# 3. Black Markets (#42 Thu Trì Thành, #35 Trường Vân Thành, #1064 Phù Kiều Trấn) exposed in place & market queries.
	var bm_cids := [42, 35, 1064]
	var found_bm: int = 0
	for p in s.db.all("places"):
		var cid: int = int(p.get("continent_id", -1))
		if cid in bm_cids:
			found_bm += 1
			var pid: String = str(p.id)
			var bm_q: Dictionary = GameQuery.black_market_for_place(s, pid)
			assert_false(bm_q.is_empty(), "black_market_for_place resolves hub #%d" % cid)
			var mv: Dictionary = GameQuery.market_view(s, pid)
			assert_true(str(mv.get("black_market_name", "")) != "", "market_view exposes black_market_name for hub #%d" % cid)
			assert_true(str(mv.get("black_market_lore", "")) != "", "market_view exposes black_market_lore for hub #%d" % cid)
			var pl_lore: Dictionary = GameQuery.place_lore(s, pid)
			assert_true(str(pl_lore.get("black_market_name", "")) != "", "place_lore exposes black_market_name for hub #%d" % cid)
	assert_eq(found_bm, 3, "all 3 canonical Black Market hubs (#42, #35, #1064) found and wired")

	# 4. world_continent.json features (19 total) exposed in GameQuery.continent_features & place queries.
	var all_feats: Array = GameQuery.continent_features(s)
	assert_eq(all_feats.size(), 19, "GameQuery.continent_features exposes all 19 world_continent.json features")
	var found_vein_1: bool = false
	for p in s.db.all("places"):
		if int(p.get("continent_id", -1)) == 1:
			var pl_lore1: Dictionary = GameQuery.place_lore(s, str(p.id))
			var p_feats: Array = Array(pl_lore1.get("features", []))
			assert_false(p_feats.is_empty(), "place #1 exposes its world_continent feature lore")
			assert_eq(str((p_feats[0] as Dictionary).get("id", "")), "thanh_lam_mach")
			found_vein_1 = true
			break
	assert_true(found_vein_1, "direct place-matched feature #1 Thanh Lam Mạch verified")


# --- Evergreen live wiring, false-rumour discovery, market profiles & tuning knobs ---------------


func _make_a5_evergreen_world(seed_str: String) -> WorldDB:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": seed_str})
	db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})

	var r1: String = db.add("regions", {"name": "Bắc Lãnh", "continent_id": 1, "holder": ""})
	var r2: String = db.add("regions", {"name": "Nam Viêm", "continent_id": 2, "holder": ""})

	var p_hq1: String = db.add("places", {"name": "Thiên Xu Phong", "region_id": r1, "kind": "great_seat", "density": 2.4, "hidden": false})
	var p_hq2: String = db.add("places", {"name": "Thính Vũ Lâu", "region_id": r2, "kind": "great_seat", "density": 2.2, "hidden": false})
	var p_sr_open: String = db.add("places", {"name": "Thiết Mã Cảnh", "region_id": r1, "kind": "secret_realm", "famous": true, "density": 2.0, "hidden": false})
	var p_sr_other: String = db.add("places", {"name": "Phù Tang Cảnh", "region_id": r1, "kind": "secret_realm", "famous": true, "density": 2.1, "hidden": false})
	var p_mk1: String = db.add("places", {"name": "Lam Yên Thị", "region_id": r1, "kind": "market", "density": 1.5, "hidden": false})

	var s1: String = db.add("sects", {
		"name": "Thiên Xu Tông", "key": "thien_xu", "kind": "great", "status": "active",
		"alignment": "trung", "hq_place_id": p_hq1, "region_id": r1, "wars": [], "relation": {}, "attitude": {},
	})
	var s2: String = db.add("sects", {
		"name": "Thính Vũ Lâu", "key": "thinh_vu", "kind": "great", "status": "active",
		"alignment": "ma", "hq_place_id": p_hq2, "region_id": r2, "wars": [], "relation": {}, "attitude": {},
	})
	db.get_record("regions", r1)["holder"] = s1
	db.get_record("regions", r2)["holder"] = s2
	db.get_record("places", p_sr_open)["territory"] = s1
	db.get_record("places", p_sr_other)["territory"] = s1
	db.get_record("places", p_mk1)["territory"] = s1
	db.get_record("places", p_mk1)["holder"] = s1

	db.add("people", {
		"name": "Người Chơi", "alive": true, "is_player": true, "is_beast": false,
		"age": 22.0, "realm_index": 2, "stage": 1, "sect_id": s1, "location_id": p_hq1,
		"power": 3000.0, "linh_thach": 500, "thien_phu": {"khi_van": 80, "can_cot": 80},
	})
	for i in 3:
		db.add("people", {
			"name": "Thủ Lôi %d" % i, "alive": true, "is_player": false, "is_beast": false,
			"age": 26.0 + float(i), "realm_index": 2, "stage": 1,
			"sect_id": s1 if (i % 2) == 0 else s2,
			"location_id": p_hq1 if (i % 2) == 0 else p_hq2,
			"power": 1800.0 + float(i) * 200.0,
			"thien_phu": {"khi_van": 70, "can_cot": 70},
		})
	return db


func test_false_rumour_auto_debunks_and_corroborate_and_discard() -> void:
	var s := track_session(TestFixtures.cached_small_session(4242, {"mode": "roll", "name": "Thám", "gender": "male", "origin": "tan_tu"}))
	s.pending_event = {}
	var led: Dictionary = Discovery.ledger(s.db)
	var region_id: String = ""
	var true_slot: String = ""
	var false_slot: String = ""
	for k in led:
		var roll: Dictionary = led[k] as Dictionary
		if str(roll.get("family", "")) != "slot" or not roll.has("place_id"):
			continue
		var pl_reg: String = str(s.db.get_record("places", str(roll.get("place_id", ""))).get("region_id", ""))
		if pl_reg == "":
			continue
		if region_id == "":
			region_id = pl_reg
			true_slot = str(k)
		elif pl_reg != region_id and false_slot == "":
			false_slot = str(k)
			break
	assert_true(false_slot != "" and true_slot != "", "found both a true and false slot for region")

	# 1. False clue auto-debunks within 4 failed seasons (cumulative_coverage >= 0.85).
	s.knowledge.clues = [{
		"id": "clue_false_1", "slot": false_slot, "kind": "rumour",
		"region": region_id, "quality": 0.75, "false": true,
	}]
	var r_search := rng(999)
	var debunked_at: int = -1
	for step in range(1, 6):
		var res: Dictionary = Discovery.search(s.gd, s.db, s.knowledge, r_search, s.player, 50.0, 1.0, region_id, s.year, s.season)
		assert_true(bool(res.get("shown_conditional", false)), "search result marks shown_conditional")
		if not Array(res.get("debunked", [])).is_empty():
			debunked_at = step
			break
	assert_true(debunked_at >= 3 and debunked_at <= 4, "false clue auto-debunks in 3-4 seasons (got %d)" % debunked_at)
	assert_true(bool(s.knowledge.clues[0].get("debunked", false)), "clue record marked debunked")
	assert_true(float(s.knowledge.clues[0].get("cumulative_coverage", 0.0)) >= 0.85, "cumulative coverage reached >= 0.85")
	assert_eq(int(s.knowledge.clues[0].get("searches_done", 0)), debunked_at, "searches_done persisted accurately")
	assert_false(Discovery.has_searchable_clues_in_region(s.db, s.knowledge, region_id), "has_searchable_clues_in_region skips debunked clues")

	# 2. True clue never falsely auto-debunks even after 4 failed seasons.
	s.knowledge.clues = [{
		"id": "clue_true_1", "slot": true_slot, "kind": "rumour",
		"region": region_id, "quality": 0.5, "false": false,
	}]
	for _step in 4:
		var r_fail := rng(99)
		Discovery.search(s.gd, s.db, s.knowledge, r_fail, s.player, 5.0, 1.0, region_id, s.year, s.season)
	assert_false(bool(s.knowledge.clues[0].get("debunked", false)), "true clue is never falsely debunked")

	# 3. Corroborate false clue via neutral local contacts (conserved MoneyLedger transfer; 2nd witness reaches certainty)
	#    & true clue via friendly contact.
	var contact_id: String = ""
	var contact_id_2: String = ""
	for raw_p in s.db.living():
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			var pl_reg: String = str(s.db.peek_record("places", str(p.get("location_id", ""))).get("region_id", ""))
			if pl_reg == region_id:
				if contact_id == "":
					contact_id = str(p.id)
				elif str(p.id) != contact_id:
					contact_id_2 = str(p.id)
					break
	assert_true(contact_id != "", "found local regional contact")
	var npc_rec: Dictionary = s.db.get_record("people", contact_id)
	npc_rec["attitude"] = 5
	s.db.put("people", npc_rec)
	if contact_id_2 == "":
		contact_id_2 = s.db.add(
			"people",
			{
				"name": "Local Witness Two",
				"alive": true,
				"is_player": false,
				"is_beast": false,
				"attitude": 40,
				"realm_index": 0,
				"linh_thach": 0.0,
				"location_id": str(npc_rec.get("location_id", "")),
			}
		)
	else:
		var npc_rec_2: Dictionary = s.db.get_record("people", contact_id_2)
		npc_rec_2["attitude"] = 40
		s.db.put("people", npc_rec_2)
	s.player.linh_thach = 50
	s.sync_player()
	var ledger := MoneyLedger.new(s.db, s.player)
	ledger.open_season()

	s.knowledge.clues = [
		{"id": "c_f", "slot": false_slot, "kind": "rumour", "region": region_id, "quality": 0.7, "false": true},
		{"id": "c_t", "slot": true_slot, "kind": "rumour", "region": region_id, "quality": 0.7, "false": false},
	]
	var cor_f: Dictionary = Discovery.corroborate_clue(s.db, s, "c_f", contact_id, null, {"roll_override": 0.0})
	assert_true(bool(cor_f.ok), "corroborate false clue ok: %s" % str(cor_f))
	assert_eq(str(cor_f.verdict), "contradicted", "false clue contradicted by first witness")
	assert_false(bool(cor_f.certain), "single unpinned witness is tentative, not certain")
	assert_false(bool(cor_f.debunked), "single unpinned witness does not hard-debunk")
	assert_eq(int(cor_f.lt_spent), Discovery.CORROBORATE_LT_COST, "neutral contact charges small LT fee")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.01, "MoneyLedger conserved on corroboration")

	var cor_f2: Dictionary = Discovery.corroborate_clue(s.db, s, "c_f", contact_id_2)
	assert_true(bool(cor_f2.ok), "second local witness corroborate ok: %s" % str(cor_f2))
	assert_true(bool(cor_f2.certain), "second distinct local witness reaches 100% certainty")
	assert_eq(str(cor_f2.verdict), "contradicted", "false clue confirmed contradicted")
	assert_true(bool(cor_f2.debunked), "false clue marked debunked once certain")

	# Friendly contact corroborates true clue as a favor (0 LT), boosts quality clamped to <= 1.0, and rejects repeat/verified.
	npc_rec["attitude"] = 45
	s.db.put("people", npc_rec)
	assert_true(Discovery.has_searchable_clues_in_region(s.db, s.knowledge, region_id), "active unfound clue is searchable")
	var cor_t: Dictionary = Discovery.corroborate_clue(s.db, s, "c_t", contact_id, null, {"roll_override": 0.0})
	assert_true(bool(cor_t.ok), "corroborate true clue ok")
	assert_eq(str(cor_t.verdict), "verified", "true clue verified")
	assert_true(bool(cor_t.favor_used), "friendly contact uses favor")
	assert_eq(int(cor_t.lt_spent), 0, "friendly contact costs 0 LT")
	assert_true(float(s.knowledge.clues[1].quality) > 0.7 and float(s.knowledge.clues[1].quality) <= 1.0, "verified clue gains quality bonus clamped to 1.0")
	assert_true(Array(s.knowledge.clues[1].get("corroborated_by_ids", [])).has(contact_id), "corroborated_by_ids records witness")
	var cor_dup: Dictionary = Discovery.corroborate_clue(s.db, s, "c_t", contact_id)
	assert_false(bool(cor_dup.ok), "already-verified clue rejects repeat corroboration")
	assert_eq(str(cor_dup.reason), "already_verified")

	# 4. Discard removes clue cleanly.
	var disc: Dictionary = Discovery.discard_clue(s, "c_f")
	assert_true(bool(disc.ok) and bool(disc.removed), "discard removes clue")
	assert_eq(s.knowledge.clues.size(), 1, "one clue remains after discard")


func test_evergreen_secret_realm_relic_site_validation_and_live_cycles() -> void:
	var gd := game_data()
	var seed_s := "lane_a5_sr_test"
	var db: WorldDB = _make_a5_evergreen_world(seed_s)

	# Place the ONLY lost relic at p_sr_other (NOT at p_sr_open), and make p_sr_other hidden!
	var p_sr_open: Dictionary = db.find("places", func(p): return str(p.name) == "Thiết Mã Cảnh")[0]
	var p_sr_other: Dictionary = db.find("places", func(p): return str(p.name) == "Phù Tang Cảnh")[0]
	p_sr_other["hidden"] = true
	db.put("places", p_sr_other)
	var it_id: String = db.add("items", {
		"name": "Phù Tang Chi", "named_id": "phu_tang_chi", "legendary": true,
		"owner_id": str(p_sr_other.id), "lost": true, "tier": 4,
	})
	db.mark_lost(db.get_record("items", it_id), true)

	var sr_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_SECRET_REALM, 1250)
	var logged: Array = _EvergreenWorldCycles.tick_season(db, gd, sr_year, 0, seed_s)
	assert_false(logged.is_empty(), "secret realm cycle fired")
	var sr_ev: Dictionary = {}
	for eid in logged:
		var ev: Dictionary = db.get_record("events", str(eid))
		if str(ev.get("type", "")) == "evergreen_secret_realm":
			sr_ev = ev
			break
	assert_false(sr_ev.is_empty(), "evergreen_secret_realm event logged")
	var tp: Dictionary = Dictionary(Dictionary(sr_ev.get("data", {})).get("text_params", {}))
	assert_eq(str(tp.get("site_id", "")), str(p_sr_open.id), "selected accessible open site (skipped hidden p_sr_other)")
	assert_false(bool(tp.get("relic_local", true)), "did NOT falsely claim another site's relic is local")
	assert_eq(str(tp.get("relic", "")), "", "local relic field empty when owner_id != site_id")
	assert_eq(str(tp.get("relic_scope", "")), "regional_rumor", "framed as traceable regional_rumor")
	assert_eq(str(tp.get("relic_rumor", "")), "Phù Tang Chi", "named regional rumor relic")

	var abs_s: int = MapChange.abs_season(sr_year, 0, gd)
	var active: Array = _EvergreenWorldCycles.get_active_cycles(db, abs_s, _EvergreenWorldCycles.CYCLE_SECRET_REALM)
	assert_eq(active.size(), 1, "get_active_cycles exposes live secret realm entry")
	assert_true(_EvergreenWorldCycles.get_active_cycles(db, abs_s + 20, _EvergreenWorldCycles.CYCLE_SECRET_REALM).is_empty(), "expired cycles filtered out")


func test_evergreen_grand_auction_beast_tide_and_tournament_challenge() -> void:
	var gd := game_data()
	var seed_s := "lane_a5_live_wiring_42"
	var db: WorldDB = _make_a5_evergreen_world(seed_s)
	var player_rec: Dictionary = db.get_record("people", db.player_id())
	var player := Character.from_dict(player_rec)
	var ledger := MoneyLedger.new(db, player)
	ledger.open_season()

	# 1. Grand Auction injects a real announced auction & lots into MarketAuctions with 0 MoneyLedger leak.
	var ga_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, 1250)
	var ga_logged: Array = []
	for s_i in 4:
		ga_logged.append_array(_EvergreenWorldCycles.tick_season(db, gd, ga_year, s_i, seed_s))
	assert_true(db.all(MarketAuctions.TABLE).size() >= 1, "Grand Auction created real announced MarketAuctions record")
	var auc: Dictionary = db.all(MarketAuctions.TABLE)[0] as Dictionary
	assert_true(bool(auc.get("evergreen_grand_auction", false)), "auction tagged evergreen_grand_auction")
	assert_true(Array(auc.get("lots", [])).size() >= 1, "announced auction contains real lots")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.001, "Grand Auction injection leaks zero MoneyLedger")

	# 2. Beast Tide applies timed hazard & defense-quest tag to region.
	var bt_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_BEAST_TIDE, 1250)
	_EvergreenWorldCycles.tick_season(db, gd, bt_year, 0, seed_s)
	var bt_abs: int = MapChange.abs_season(bt_year, 0, gd)
	var bt_cycles: Array = _EvergreenWorldCycles.get_active_cycles(db, bt_abs, _EvergreenWorldCycles.CYCLE_BEAST_TIDE)
	assert_eq(bt_cycles.size(), 1, "Beast Tide registered in active_cycles")
	var bt_reg: String = str((bt_cycles[0] as Dictionary).get("region_id", ""))
	var bt_mod: Dictionary = _EvergreenWorldCycles.beast_tide_modifiers_for_region(db, bt_reg, bt_abs)
	assert_true(bool(bt_mod.active), "Beast Tide modifier active for targeted region")
	assert_true(float(bt_mod.hazard_mult) > 1.0, "Beast Tide increases regional hazard_mult")
	assert_true(str(bt_mod.defense_quest_tag) != "", "Beast Tide stamps defense_quest_tag")
	assert_false(bool(_EvergreenWorldCycles.beast_tide_modifiers_for_region(db, bt_reg, -1).active), "current_abs_season < 0 never treats timed tide as permanent")
	assert_false(bool(_EvergreenWorldCycles.beast_tide_modifiers_for_region(db, bt_reg, int(bt_mod.expires_season)).active), "expired Beast Tide is strictly inactive")

	# 3. Second Grand Gathering is a Sect Tournament with open challenge window -> player opts in & wins nonlethally!
	var trn_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, ga_year)
	_EvergreenWorldCycles.tick_season(db, gd, trn_year, 0, seed_s)
	var trn_abs: int = MapChange.abs_season(trn_year, 0, gd)
	var check_far: Dictionary = _EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs)
	assert_true(str(check_far.incumbent_id) != "", "tournament announces incumbent champion")
	player.location_id = str(check_far.place_id)
	# Hostile standing in "standing" table blocks tournament entry
	var host_sid: String = str(check_far.host_sect_id)
	db.put(SectMembers.TABLE, {"id": "%s:%s" % [host_sid, player.id], "sect": host_sid, "person": player.id, "standing": -40.0, "contribution": 0})
	var check_hostile: Dictionary = _EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs)
	assert_false(bool(check_hostile.ok), "hostile standing in standing table blocks tournament entry")
	assert_eq(str(check_hostile.reason), "hostile_to_host_sect")
	db.put(SectMembers.TABLE, {"id": "%s:%s" % [host_sid, player.id], "sect": host_sid, "person": player.id, "standing": 10.0, "contribution": 0})

	var check_here: Dictionary = _EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs)
	assert_true(bool(check_here.ok), "eligible player at host venue can enter tournament: %s" % str(check_here))
	# Missing/invalid fight_result is rejected WITHOUT closing the tournament window
	var bad_res: Dictionary = _EvergreenWorldCycles.resolve_player_tournament_challenge(db, gd, player, trn_year, 1, null)
	assert_false(bool(bad_res.ok), "null fight_result rejected (no power lottery fallback)")
	assert_true(bool(_EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs).ok), "window remains open after invalid input")
	# Native FightCore result dict ({win: true}) settles cleanly and awards durable renown + host standing
	var res_win: Dictionary = _EvergreenWorldCycles.resolve_player_tournament_challenge(
		db, gd, player, trn_year, 1, {"win": true}
	)
	assert_true(bool(res_win.ok) and bool(res_win.player_won), "player wins optional tournament challenge via {win: true}")
	assert_true(bool(res_win.nonlethal), "tournament challenge is strictly nonlethal")
	assert_true(int(player.interaction_flags.get("tournament_renown", 0)) >= 35, "durable tournament renown recorded on player")
	assert_true(bool(player.player_milestones.get("evergreen_tournament_champion", false)), "champion milestone recorded on player")
	assert_true(bool(db.get_record("people", str(check_here.incumbent_id)).get("alive", false)), "incumbent survives nonlethal challenge")
	assert_false(bool(_EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs + 1).ok), "settled tournament cannot be re-entered")

	# 4. Autonomous fallback settlement when player does NOT intervene.
	var ga2_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, trn_year)
	for s_i in 4:
		_EvergreenWorldCycles.tick_season(db, gd, ga2_year, s_i, seed_s)
	var trn2_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, ga2_year)
	_EvergreenWorldCycles.tick_season(db, gd, trn2_year, 0, seed_s)
	assert_true(str(_EvergreenWorldCycles.can_enter_tournament(db, player, MapChange.abs_season(trn2_year, 0, gd)).incumbent_id) != "", "second tournament opens challenge window")
	var settled_ids: Array = _EvergreenWorldCycles.tick_season(db, gd, trn2_year + 1, 0, seed_s)
	assert_true(settled_ids.any(func(eid): return str(db.get_record("events", str(eid)).get("type", "")) == "evergreen_sect_tournament_settled"), "autonomous settlement fires cleanly when window expires")


func test_distinct_market_place_profiles_and_rank_scaled_stipend_config() -> void:
	var gd := game_data()
	var sess: Dictionary = gd.session()
	var by_kind: Dictionary = Dictionary(Dictionary(sess.get("market", {})).get("by_place_kind", {}))
	var kinds := ["village", "town", "sect_hall", "minor_seat", "market", "city", "great_seat"]
	var serialized := {}
	for k in kinds:
		assert_true(by_kind.has(k), "market profile exists for %s" % k)
		var sig: String = JSON.stringify(by_kind[k], "", true, true)
		assert_false(serialized.has(sig), "place_kind '%s' has a distinct profile (duplicates '%s')" % [k, str(serialized.get(sig, ""))])
		serialized[sig] = k
	assert_true(float(by_kind["sect_hall"].diagram_manual_chance) > float(by_kind["town"].diagram_manual_chance), "sect_hall leans diagrams")
	assert_true(int(by_kind["sect_hall"].talismans) > int(by_kind["town"].talismans) and int(by_kind["sect_hall"].cong_phap) > int(by_kind["town"].cong_phap), "sect_hall leans talismans & manuals")
	assert_true(float(by_kind["minor_seat"].storage_chance) > float(by_kind["sect_hall"].storage_chance), "minor_seat leans storage")
	assert_true(int(by_kind["minor_seat"].pills) > int(by_kind["sect_hall"].pills), "minor_seat leans pills")
	assert_true(float(by_kind["city"].artifact_blueprint_chance) > float(by_kind["market"].artifact_blueprint_chance), "city leans blueprints")
	assert_true(float(by_kind["city"].beast_egg_chance) > float(by_kind["market"].beast_egg_chance), "city leans beast eggs")
	assert_true(int(by_kind["market"].pills) > int(by_kind["city"].pills), "market leans consumables")

	var sect_cfg: Dictionary = Dictionary(sess.get("sect", {}))
	var rank_mult: Dictionary = Dictionary(sect_cfg.get("stipend_rank_mult", {}))
	var rank_contrib: Dictionary = Dictionary(sect_cfg.get("stipend_contribution_per_year_by_rank", {}))
	assert_near(float(rank_mult.get("ngoai_mon", 0.0)), 1.0, 0.001, "ngoai_mon rank_mult preserves backwards-compatible 1.0x default")
	assert_true(float(rank_mult.get("truong_lao", 0.0)) > float(rank_mult.get("noi_mon", 0.0)), "higher sect ranks scale stipend")
	assert_true(int(rank_contrib.get("truong_lao", 0)) > int(rank_contrib.get("ngoai_mon", 0)), "rank-scaled annual contribution configured")


func test_r2_data_driven_tuning_knobs_and_sects_treasury_sync() -> void:
	var gd := game_data()
	# 1. sects_members.json treasury_catalog matches sect_economy.gd (0.85 / 0.95)
	var sm_cfg: Dictionary = gd.file("sects_members")
	var tcat: Dictionary = Dictionary(Dictionary(sm_cfg.get("economy", {})).get("treasury_catalog", {}))
	assert_near(float(tcat.get("stone_share", 0.0)), 0.85, 1e-6, "sects_members.json stone_share synced to 0.85")
	assert_near(float(tcat.get("raw_stone_share", 0.0)), 0.95, 1e-6, "sects_members.json raw_stone_share synced to 0.95")

	# 2. session_actions.json discovery, families, and events tuning knobs
	var sess: Dictionary = gd.session()
	var dcfg: Dictionary = Dictionary(sess.get("discovery", {}))
	assert_eq(int(dcfg.get("corroborate_lt_cost", -1)), 5, "discovery.corroborate_lt_cost == 5")
	assert_eq(int(dcfg.get("corroborate_friendly_threshold", -1)), 30, "discovery.corroborate_friendly_threshold == 30")
	assert_eq(int(dcfg.get("corroborate_hostile_threshold", 0)), -30, "discovery.corroborate_hostile_threshold == -30")
	assert_near(float(dcfg.get("debunk_coverage_threshold", 0.0)), 0.85, 1e-6, "discovery.debunk_coverage_threshold == 0.85")
	assert_near(float(dcfg.get("min_coverage_per_search", 0.0)), 0.40, 1e-6, "discovery.min_coverage_per_search == 0.40")
	assert_near(float(dcfg.get("max_coverage_per_search", 0.0)), 0.54, 1e-6, "discovery.max_coverage_per_search == 0.54")
	var fcfg: Dictionary = Dictionary(sess.get("families", {}))
	assert_near(float(fcfg.get("player_child_min_age_gap", 0.0)), 12.0, 1e-6, "families.player_child_min_age_gap == 12.0")
	assert_near(Families.player_child_min_age_gap(gd), 12.0, 1e-6, "Families.player_child_min_age_gap reads 12.0")
	var ecfg: Dictionary = Dictionary(sess.get("events", {}))
	assert_near(float(ecfg.get("realm_matched_pulse_weight_mult", 0.0)), 3.0, 1e-6, "events.realm_matched_pulse_weight_mult == 3.0")

	# 3. dao_do_side_trees.json subtree respec concave curve coefficients match DaoDoTree defaults
	var st_cfg: Dictionary = gd.file(SideTree.DATA_FILE)
	assert_near(float(st_cfg.get("respec_subtree_log_scale", 0.0)), 3.6, 1e-6, "respec_subtree_log_scale == 3.6")
	assert_near(float(st_cfg.get("respec_subtree_log_div", 0.0)), 4.0, 1e-6, "respec_subtree_log_div == 4.0")
	assert_near(float(st_cfg.get("respec_subtree_linear_tail", 0.0)), 0.05, 1e-6, "respec_subtree_linear_tail == 0.05")
	assert_eq(int(st_cfg.get("respec_subtree_pill_knee", 0)), 12, "respec_subtree_pill_knee == 12")
	assert_near(float(st_cfg.get("respec_subtree_pill_log_div", 0.0)), 6.0, 1e-6, "respec_subtree_pill_log_div == 6.0")
	var dummy_c := Character.new()
	dummy_c.realm_index = 1
	assert_eq(
		DaoDoTree.subtree_respec_cost_lt(dummy_c, 25, gd),
		DaoDoTree.subtree_respec_cost_lt(dummy_c, 25, null),
		"subtree_respec_cost_lt with gd matches default formula identically"
	)
	assert_eq(
		DaoDoTree.subtree_respec_pill_cost(25, gd),
		DaoDoTree.subtree_respec_pill_cost(25, null),
		"subtree_respec_pill_cost with gd matches default formula identically"
	)
