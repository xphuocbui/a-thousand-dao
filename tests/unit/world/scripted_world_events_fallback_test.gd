extends DaoTestSuite
## Unit tests for ScriptedWorldEvents `fallback_actor` / `Di Nguyện` legacy branch
## (Phase A, Lane A5) and the 10 wired lifespan-broken Year 1300-1343 milestones.

const ScriptedWorldEvents = preload("res://src/gameplay/world/scripted_world_events.gd")

const TARGET_TEN_IDS: PackedStringArray = [
	"swe_a7_06",
	"swe_a7_07",
	"swe_a7_16",
	"swe_a7_18",
	"swe_a7_19",
	"swe_a7_37",
	"swe_a7_38",
	"swe_a7_40",
	"swe_a7_41",
	"swe_a7_42",
]


func _load_json_dict(res_path: String) -> Dictionary:
	var txt: String = FileAccess.get_file_as_string(res_path)
	if txt == "":
		return {}
	var parsed: Variant = JSON.parse_string(txt)
	return parsed as Dictionary if parsed is Dictionary else {}


func _make_fallback_fixture() -> Dictionary:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "fallback_seed_2026"})

	var pl_hq: String = db.add("places", {"name": "Hồng Đậu Trang", "continent_id": 263, "density": 1.4})
	var pl_other: String = db.add("places", {"name": "Thính Vũ Lâu", "continent_id": 874, "density": 1.6})

	var s_hd: String = db.add("sects", {
		"name": "Hồng Đậu Trang",
		"key": "hong_dau",
		"kind": "minor",
		"status": "active",
		"hq_place_id": pl_hq,
		"loyalty": 60.0,
		"attitude": {},
		"members": [],
	})
	var s_tv: String = db.add("sects", {
		"name": "Thính Vũ Lâu",
		"key": "thinh_vu",
		"kind": "great",
		"status": "active",
		"hq_place_id": pl_other,
		"loyalty": 80.0,
		"attitude": {},
		"members": [],
	})
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id(s_hd),
		"sect_id": s_hd,
		"regions": [],
		"classes": {"special": {"kind": "special", "p": 1.0}},
		"crafted": {},
		"event_shocks": [],
	})
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id(s_tv),
		"sect_id": s_tv,
		"regions": [],
		"classes": {"special": {"kind": "special", "p": 1.0}},
		"crafted": {},
		"event_shocks": [],
	})

	var p_master: String = db.add("people", {
		"name": "Nghê Hồng Đậu",
		"cast_key": "nghe_hong_dau",
		"alive": true,
		"gender": "female",
		"age": 400.0,
		"realm_index": 2,
		"stage": 3,
		"sect_id": s_hd,
		"sect_rank": "tong_chu",
		"location_id": pl_hq,
		"home_id": pl_hq,
		"techniques": {},
	})
	var p_disc_lo: String = db.add("people", {
		"name": "Liễu Đa Thải",
		"cast_key": "lieu_da_thai",
		"alive": true,
		"gender": "female",
		"age": 60.0,
		"realm_index": 1,
		"stage": 0,
		"sect_id": s_hd,
		"sect_rank": "chap_su",
		"master_id": p_master,
		"location_id": pl_hq,
		"home_id": pl_hq,
		"techniques": {},
	})
	var p_disc_hi: String = db.add("people", {
		"name": "Tô Bôi Ngâm",
		"cast_key": "to_boi_ngam",
		"alive": true,
		"gender": "female",
		"age": 85.0,
		"realm_index": 2,
		"stage": 1,
		"sect_id": s_hd,
		"sect_rank": "chap_su",
		"master_id": p_master,
		"location_id": pl_hq,
		"home_id": pl_hq,
		"techniques": {},
	})
	var p_widow: String = db.add("people", {
		"name": "Ô Thiềm Tử",
		"cast_key": "o_thiem_tu",
		"alive": true,
		"gender": "male",
		"age": 220.0,
		"realm_index": 2,
		"stage": 2,
		"sect_id": s_hd,
		"sect_rank": "truong_lao",
		"location_id": pl_hq,
		"home_id": pl_hq,
		"techniques": {},
	})
	var p_succ: String = db.add("people", {
		"name": "Nghê Xuân Chi",
		"cast_key": "nghe_xuan_chi",
		"alive": true,
		"gender": "female",
		"age": 120.0,
		"realm_index": 2,
		"stage": 0,
		"sect_id": s_hd,
		"sect_rank": "tong_chu",
		"location_id": pl_hq,
		"home_id": pl_hq,
		"techniques": {},
	})
	var p_elder: String = db.add("people", {
		"name": "Thẩm Sương",
		"alive": true,
		"gender": "female",
		"age": 180.0,
		"realm_index": 2,
		"stage": 2,
		"sect_id": s_hd,
		"sect_rank": "truong_lao",
		"location_id": pl_hq,
		"home_id": pl_hq,
		"techniques": {},
	})
	var p_other: String = db.add("people", {
		"name": "Mạnh Dạ Vũ",
		"cast_key": "manh_da_vu",
		"alive": true,
		"gender": "female",
		"age": 310.0,
		"realm_index": 3,
		"stage": 0,
		"sect_id": s_tv,
		"sect_rank": "tong_chu",
		"location_id": pl_other,
		"home_id": pl_other,
		"techniques": {},
	})
	var p_player: String = db.add("people", {
		"name": "Lâm Uyên",
		"alive": true,
		"is_player": true,
		"realm_index": 4,
		"sect_id": s_hd,
		"sect_rank": "truong_lao",
		"location_id": pl_hq,
	})
	var p_beast: String = db.add("people", {
		"name": "Xích Linh Hạc",
		"alive": true,
		"is_beast": true,
		"realm_index": 4,
		"sect_id": s_hd,
		"sect_rank": "truong_lao",
		"location_id": pl_hq,
	})

	return {
		"db": db,
		"s_hd": s_hd,
		"s_tv": s_tv,
		"pl_hq": pl_hq,
		"p_master": p_master,
		"p_disc_lo": p_disc_lo,
		"p_disc_hi": p_disc_hi,
		"p_widow": p_widow,
		"p_succ": p_succ,
		"p_elder": p_elder,
		"p_other": p_other,
		"p_player": p_player,
		"p_beast": p_beast,
	}


func _sample_legacy_event(fallback_actor: Variant, include_legacy_text: bool = true) -> Dictionary:
	var ev := {
		"id": "swe_test_di_nguyen",
		"year": 1333,
		"season": 2,
		"cast_key": "nghe_hong_dau",
		"sect": "hong_dau",
		"requires_alive": ["nghe_hong_dau"],
		"branches": [{
			"branch_id": "default",
			"requires_flags": [],
			"forbidden_flags": [],
			"headline_vi": "Trang Chủ Hồng Đậu Khai Phiên Quỷ Thị",
			"headline_en": "Red-Bean Manor Opens the Autumn Ghost Market",
			"mutations": {
				"set_world_flags": ["wf_di_nguyen_fired"],
				"vassal_loyalty": [{"vassal": "hong_dau", "delta": 6}],
				"sect_relations": [{"a": "hong_dau", "b": "thinh_vu", "delta": 10.0}],
				"ties_add": [{"a": "nghe_hong_dau", "b": "manh_da_vu", "kind": "friend", "delta": 20}],
			},
			"chronicle": {
				"id": "SWE-test-dn-a",
				"tier": "era",
				"kind": "omen",
				"people": ["nghe_hong_dau", "manh_da_vu"],
				"sects": ["hong_dau", "thinh_vu"],
				"place": 263,
				"text_vi": "Nghê Hồng Đậu tự tay mở phiên quỷ thị mùa thu tại Hồng Đậu Trang.",
				"text_en": "Nghê Hồng Đậu personally opened the autumn shadow market at Red-Bean Manor.",
			},
		}],
	}
	if fallback_actor != null:
		ev["fallback_actor"] = fallback_actor
	if include_legacy_text:
		ev["legacy_title_vi"] = "Di Nguyện Hồng Đậu: {fallback_actor} Khai Phiên Quỷ Thị"
		ev["legacy_title_en"] = "Red-Bean Legacy: {fallback_actor} Opens the Ghost Market"
		ev["legacy_summary_vi"] = "Theo di nguyện cố trang chủ, {fallback_actor} thay mặt Hồng Đậu Trang thắp đèn khai phiên quỷ thị."
		ev["legacy_summary_en"] = "Honoring the late mistress's wish, {fallback_actor} lit the lanterns to open Red-Bean Manor's ghost market."
	return ev


func _set_alive(db: WorldDB, pid: String, alive: bool) -> void:
	var rec: Dictionary = db.get_record("people", pid)
	rec["alive"] = alive
	db.put("people", rec)


func test_primary_actor_alive_fires_normal_branch_as_before() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_fallback_fixture()
	var db: WorldDB = fx.db as WorldDB
	var evs: Array = [_sample_legacy_event(["disciple", "sect_successor", "elder"])]
	var news: Array = []

	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(1), 1333, 2, news, null, evs)
	assert_eq(logged.size(), 1, "living primary actor fires normal event")
	assert_eq(str(ScriptedWorldEvents.fired_events(db).get("swe_test_di_nguyen", "")), "default")
	assert_true(ScriptedWorldEvents.has_world_flag(db, "wf_di_nguyen_fired", 1333 * 4 + 2))

	var ev_rec: Dictionary = db.get_record("events", str(logged[0]))
	var edata: Dictionary = Dictionary(ev_rec.get("data", {}))
	assert_false(bool(edata.get("legacy", false)), "living primary actor must NOT trigger legacy flag")
	assert_eq(str(edata.get("id", "")), "SWE-test-dn-a")
	assert_eq(str(edata.get("headline_en", "")), "Red-Bean Manor Opens the Autumn Ghost Market")
	assert_true(str(edata.get("text_vi", "")).contains("Nghê Hồng Đậu tự tay mở"))


func test_primary_actor_dead_with_fallback_resolves_disciple_and_applies_effects() -> void:
	var gd: GameData = game_data()
	var fx: Dictionary = _make_fallback_fixture()
	var db: WorldDB = fx.db as WorldDB
	_set_alive(db, str(fx.p_master), false)

	var test_rng := rng(2)
	var rng_before: int = test_rng.state
	var news: Array = []
	var evs: Array = [_sample_legacy_event(["disciple", "sect_successor", "elder"])]

	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, test_rng, 1333, 2, news, null, evs)
	assert_eq(logged.size(), 1, "dead primary with living disciple fires legacy event")
	assert_eq(news.size(), 1)
	assert_eq(test_rng.state, rng_before, "fallback resolution consumes 0 RNG draws")

	var outcome: String = str(ScriptedWorldEvents.fired_events(db).get("swe_test_di_nguyen", ""))
	assert_true(outcome != ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD, "must NOT return OUTCOME_SKIPPED_DEAD")
	assert_eq(outcome, "default:legacy")

	# World flags, sect effects, and remapped ties all execute cleanly
	assert_true(ScriptedWorldEvents.has_world_flag(db, "wf_di_nguyen_fired", 1333 * 4 + 2))
	assert_near(float(db.get_record("sects", str(fx.s_hd)).get("loyalty", 0.0)), 66.0, 1e-5)
	var att_hd: Dictionary = Dictionary(db.get_record("sects", str(fx.s_hd)).get("attitude", {}))
	assert_near(float(att_hd.get(str(fx.s_tv), 0.0)), 10.0, 1e-5)
	if Ties.enabled(gd):
		var remapped_tie: Dictionary = db.tie_between(str(fx.p_disc_hi), str(fx.p_other))
		assert_false(remapped_tie.is_empty(), "ties_add remaps dead primary actor safely to living disciple")

	# Legacy text binds {fallback_actor} cleanly to highest-realm living disciple (Tô Bôi Ngâm)
	var ev_rec: Dictionary = db.get_record("events", str(logged[0]))
	var edata: Dictionary = Dictionary(ev_rec.get("data", {}))
	assert_true(bool(edata.get("legacy", false)))
	assert_eq(str(edata.get("id", "")), "SWE-test-dn-a-legacy")
	assert_eq(str(edata.get("fallback_actor_id", "")), str(fx.p_disc_hi))
	assert_eq(str(edata.get("fallback_actor_name", "")), "Tô Bôi Ngâm")
	assert_eq(str(edata.get("fallback_role", "")), "disciple")
	assert_eq(str(edata.get("original_actor_key", "")), "nghe_hong_dau")
	assert_true(str(edata.get("headline_vi", "")).contains("Tô Bôi Ngâm"))
	assert_true(str(edata.get("headline_en", "")).contains("Tô Bôi Ngâm"))
	assert_true(str(edata.get("text_vi", "")).contains("Tô Bôi Ngâm"))
	assert_true(str(edata.get("text_en", "")).contains("Tô Bôi Ngâm"))
	assert_false(str(edata.get("text_vi", "")).contains("{fallback_actor}"), "no unresolved token in VI text")
	assert_false(str(edata.get("text_en", "")).contains("{fallback_actor}"), "no unresolved token in EN text")

	# Idempotency across save/load roundtrip
	var reloaded: WorldDB = WorldDB.from_dict(db.to_dict())
	var re_logged: Array = ScriptedWorldEvents.tick_season(reloaded, gd, rng(3), 1334, 0, [], null, evs)
	assert_true(re_logged.is_empty(), "legacy event does not refire after save/load")


func test_fallback_priority_widow_sect_successor_and_elder_cascade() -> void:
	var gd: GameData = game_data()

	# Case A: No living disciples -> resolves living dao_lu spouse (`widow`)
	var fx_w: Dictionary = _make_fallback_fixture()
	var db_w: WorldDB = fx_w.db as WorldDB
	_set_alive(db_w, str(fx_w.p_master), false)
	_set_alive(db_w, str(fx_w.p_disc_hi), false)
	_set_alive(db_w, str(fx_w.p_disc_lo), false)
	if Ties.enabled(gd):
		Ties.add_pinned(gd, db_w, str(fx_w.p_master), str(fx_w.p_widow), "dao_lu", 1200 * 4, true)
		var logged_w: Array = ScriptedWorldEvents.tick_season(
			db_w, gd, rng(4), 1333, 2, [], null, [_sample_legacy_event(["disciple", "widow", "sect_successor", "elder"])]
		)
		assert_eq(logged_w.size(), 1)
		var d_w: Dictionary = Dictionary(db_w.get_record("events", str(logged_w[0])).get("data", {}))
		assert_eq(str(d_w.get("fallback_role", "")), "widow")
		assert_eq(str(d_w.get("fallback_actor_id", "")), str(fx_w.p_widow))
		assert_true(str(d_w.get("text_en", "")).contains("Ô Thiềm Tử"))

	# Case B: No disciples, no widow -> resolves `sect_successor` (current living tong_chu)
	var fx_s: Dictionary = _make_fallback_fixture()
	var db_s: WorldDB = fx_s.db as WorldDB
	_set_alive(db_s, str(fx_s.p_master), false)
	_set_alive(db_s, str(fx_s.p_disc_hi), false)
	_set_alive(db_s, str(fx_s.p_disc_lo), false)
	var logged_s: Array = ScriptedWorldEvents.tick_season(
		db_s, gd, rng(5), 1333, 2, [], null, [_sample_legacy_event("sect_successor", false)]
	)
	assert_eq(logged_s.size(), 1, "single-string fallback_actor='sect_successor' works even without legacy text")
	var d_s: Dictionary = Dictionary(db_s.get_record("events", str(logged_s[0])).get("data", {}))
	assert_eq(str(d_s.get("fallback_role", "")), "sect_successor")
	assert_eq(str(d_s.get("fallback_actor_id", "")), str(fx_s.p_succ))
	assert_eq(str(d_s.get("headline_en", "")), "Red-Bean Manor Opens the Autumn Ghost Market")

	# Case C: No disciples, no widow, no tong_chu -> resolves highest-realm living elder (ignores player & beast!)
	var fx_e: Dictionary = _make_fallback_fixture()
	var db_e: WorldDB = fx_e.db as WorldDB
	_set_alive(db_e, str(fx_e.p_master), false)
	_set_alive(db_e, str(fx_e.p_disc_hi), false)
	_set_alive(db_e, str(fx_e.p_disc_lo), false)
	_set_alive(db_e, str(fx_e.p_succ), false)
	_set_alive(db_e, str(fx_e.p_widow), false)
	var logged_e: Array = ScriptedWorldEvents.tick_season(
		db_e, gd, rng(6), 1333, 2, [], null, [_sample_legacy_event(["disciple", "sect_successor", "elder"])]
	)
	assert_eq(logged_e.size(), 1)
	var d_e: Dictionary = Dictionary(db_e.get_record("events", str(logged_e[0])).get("data", {}))
	assert_eq(str(d_e.get("fallback_role", "")), "elder")
	assert_eq(str(d_e.get("fallback_actor_id", "")), str(fx_e.p_elder), "must select living NPC elder, not player or beast")
	assert_true(str(d_e.get("text_vi", "")).contains("Thẩm Sương"))


func test_primary_dead_without_fallback_or_empty_sect_returns_skipped_dead() -> void:
	var gd: GameData = game_data()

	# Case A: Dead primary actor + NO fallback_actor -> backward-compatible OUTCOME_SKIPPED_DEAD
	var fx_no_fb: Dictionary = _make_fallback_fixture()
	var db_no_fb: WorldDB = fx_no_fb.db as WorldDB
	_set_alive(db_no_fb, str(fx_no_fb.p_master), false)
	var news_a: Array = []
	var logged_a: Array = ScriptedWorldEvents.tick_season(
		db_no_fb, gd, rng(7), 1333, 2, news_a, null, [_sample_legacy_event(null)]
	)
	assert_true(logged_a.is_empty(), "dead actor without fallback_actor must not fire")
	assert_true(news_a.is_empty())
	assert_eq(
		str(ScriptedWorldEvents.fired_events(db_no_fb).get("swe_test_di_nguyen", "")),
		ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD
	)
	assert_false(ScriptedWorldEvents.has_world_flag(db_no_fb, "wf_di_nguyen_fired", 1333 * 4 + 2))

	# Case B: Dead primary actor + fallback_actor defined, but ALL NPC members of that sect are dead
	# (only player & beast remain in sect, plus living members of another sect -> must still skip!)
	var fx_empty: Dictionary = _make_fallback_fixture()
	var db_empty: WorldDB = fx_empty.db as WorldDB
	for k in ["p_master", "p_disc_lo", "p_disc_hi", "p_widow", "p_succ", "p_elder"]:
		_set_alive(db_empty, str(fx_empty[k]), false)
	var news_b: Array = []
	var logged_b: Array = ScriptedWorldEvents.tick_season(
		db_empty, gd, rng(8), 1333, 2, news_b, null, [_sample_legacy_event(["disciple", "widow", "sect_successor", "elder"])]
	)
	assert_true(logged_b.is_empty(), "empty sect with no living non-player/non-beast NPC gracefully skips")
	assert_eq(
		str(ScriptedWorldEvents.fired_events(db_empty).get("swe_test_di_nguyen", "")),
		ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD
	)
	assert_false(ScriptedWorldEvents.has_world_flag(db_empty, "wf_di_nguyen_fired", 1333 * 4 + 2))


func test_ten_lifespan_broken_events_wired_with_overlays_and_live_legacy_firing() -> void:
	var gd: GameData = game_data()
	var events: Array = Array(gd.world_scripted_events().get("events", []))
	var by_id := {}
	for ev_v in events:
		if ev_v is Dictionary:
			by_id[str((ev_v as Dictionary).get("id", ""))] = ev_v

	var vi_recs: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/vi/world_scripted_events.json").get("records", {}))
	var en_recs: Dictionary = Dictionary(_load_json_dict("res://assets/data/l10n/en/world_scripted_events.json").get("records", {}))

	for eid in TARGET_TEN_IDS:
		assert_true(by_id.has(eid), "world_scripted_events.json contains %s" % eid)
		var ev: Dictionary = by_id[eid] as Dictionary
		var req_alive: Array = Array(ev.get("requires_alive", []))
		assert_false(req_alive.is_empty(), "%s declares requires_alive" % eid)
		var fb: Variant = ev.get("fallback_actor", null)
		assert_true(fb is Array and not (fb as Array).is_empty(), "%s declares non-empty fallback_actor priority array" % eid)
		for fkey in ["legacy_title_vi", "legacy_title_en", "legacy_summary_vi", "legacy_summary_en"]:
			var val: String = str(ev.get(fkey, "")).strip_edges()
			assert_true(val != "", "%s defines %s" % [eid, fkey])
			assert_true(val.contains("{fallback_actor}"), "%s.%s binds {fallback_actor}" % [eid, fkey])
		var ov_id: String = "SWE-%s-legacy" % eid.trim_prefix("swe_").replace("_", "-")
		assert_false(vi_recs.has(ov_id), "l10n/vi/world_scripted_events.json omits dead overlay %s" % ov_id)
		assert_false(en_recs.has(ov_id), "l10n/en/world_scripted_events.json omits dead overlay %s" % ov_id)

	# Verify swe_a7_45 is also wired with requires_alive: ["la_trung_tin"] + fallback_actor
	assert_true(by_id.has("swe_a7_45"), "world_scripted_events.json contains swe_a7_45")
	var ev45: Dictionary = by_id["swe_a7_45"] as Dictionary
	assert_eq(Array(ev45.get("requires_alive", [])), ["la_trung_tin"], "swe_a7_45 requires_alive == ['la_trung_tin']")
	var fb45: Variant = ev45.get("fallback_actor", null)
	assert_true(fb45 is Array and not (fb45 as Array).is_empty(), "swe_a7_45 declares non-empty fallback_actor priority array")
	for fkey45 in ["legacy_title_vi", "legacy_title_en", "legacy_summary_vi", "legacy_summary_en"]:
		var val45: String = str(ev45.get(fkey45, "")).strip_edges()
		assert_true(val45 != "", "swe_a7_45 defines %s" % fkey45)
		assert_true(val45.contains("{fallback_actor}"), "swe_a7_45.%s binds {fallback_actor}" % fkey45)
	assert_false(vi_recs.has("SWE-a7-45-legacy"), "l10n/vi/world_scripted_events.json omits dead overlay SWE-a7-45-legacy")
	assert_false(en_recs.has("SWE-a7-45-legacy"), "l10n/en/world_scripted_events.json omits dead overlay SWE-a7-45-legacy")

	# Fire real live swe_a7_06 when nghe_hong_dau is dead -> resolves Tô Bôi Ngâm and sets live world flag
	var fx: Dictionary = _make_fallback_fixture()
	var db: WorldDB = fx.db as WorldDB
	_set_alive(db, str(fx.p_master), false)
	var live_ev: Dictionary = (by_id["swe_a7_06"] as Dictionary).duplicate(true)
	var logged: Array = ScriptedWorldEvents.tick_season(db, gd, rng(9), 1333, 2, [], null, [live_ev])
	assert_eq(logged.size(), 1, "live swe_a7_06 fires legacy branch when nghe_hong_dau is dead")
	assert_true(
		str(ScriptedWorldEvents.fired_events(db).get("swe_a7_06", "")) != ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD,
		"live swe_a7_06 must NOT return OUTCOME_SKIPPED_DEAD"
	)
	assert_true(ScriptedWorldEvents.has_world_flag(db, "ov_act7_era_1333_ghost_market_bloom", 1333 * 4 + 2))
	var ev_rec: Dictionary = db.get_record("events", str(logged[0]))
	var edata: Dictionary = Dictionary(ev_rec.get("data", {}))
	assert_true(bool(edata.get("legacy", false)))
	assert_true(str(edata.get("text_vi", "")).contains("Tô Bôi Ngâm"))
	assert_true(str(edata.get("text_en", "")).contains("Tô Bôi Ngâm"))
	assert_false(str(edata.get("text_vi", "")).contains("{fallback_actor}"))
	assert_false(str(edata.get("text_en", "")).contains("{fallback_actor}"))

	# Verify Loc.render_chronicle renders the interpolated legacy text (not normal overlay or raw token)
	var loc := Loc.new()
	loc.set_locale("en")
	var rendered_en: String = loc.render_chronicle(ev_rec)
	assert_true(rendered_en.contains("Tô Bôi Ngâm"), "Loc EN chronicle renders bound fallback_actor name")
	assert_false(rendered_en.contains("{fallback_actor}"), "Loc EN chronicle never leaks raw placeholder")
	loc.set_locale("vi")
	var rendered_vi: String = loc.render_chronicle(ev_rec)
	assert_true(rendered_vi.contains("Tô Bôi Ngâm"), "Loc VI chronicle renders bound fallback_actor name")
	assert_false(rendered_vi.contains("{fallback_actor}"), "Loc VI chronicle never leaks raw placeholder")
