extends DaoTestSuite
## Cycle 12 — 92%+ Certification Gate Regression Test Suite.
## Deterministic unit tests covering all 6 Cycle 12 certification contracts plus QA harness guards:
##   (a) God Mode 128-lineage cap eviction (`bless_bloodline` & `rise_of_new_dynasty` succeed when
##       128 lineages exist with extinct ones).
##   (b) Full 304-Dao EN lookup (`can_bang` -> "Dao of Balance", `quy_an` -> EN, zero VI diacritic leaks).
##   (c) Shattered sect never emits `top6_exit` (engine + QA headline semantic audit guard).
##   (d) Sworn-sibling lethal duel blocked without falling-out (colocation outcome + QA 7th rel check).
##   (e) Already-ruined place uses deepening wording (zero "Ruined ... monument of ruin" double ruin).
##   (f) `AC-NA-19` unseen-kind priority (plus documented `AC-OG-30` `0`-watched band helper & VI Dao regex).

const _Soak := preload("res://tools/qa/phase4_gate2_soak.gd")
const _Prose := preload("res://src/gameplay/world/prose_composer.gd")
const _QueryChronicle := preload("res://src/gameplay/session/query_chronicle.gd")
const _DynamicAges := preload("res://src/gameplay/world/dynamic_ages_engine.gd")
const _NpcColoc := preload("res://src/gameplay/world/npc_colocation_resolver.gd")
const _NpcMilestones := preload("res://src/gameplay/world/npc_milestones.gd")


func _loc_en() -> Loc:
	return TestFixtures.test_loc("en", game_data())


func _loc_vi() -> Loc:
	return TestFixtures.test_loc("vi", game_data())


func _seed_128_lineages_with_extinct(s: GameSession, extinct_count: int = 8) -> Array[String]:
	var db: WorldDB = s.db
	var rec: Dictionary = WorldLedgers.ensure(db)
	var lins: Dictionary = (rec["dao_lineages"] as Dictionary).duplicate(true) if rec.get("dao_lineages") is Dictionary else {}
	var extinct_ids: Array[String] = []
	var idx: int = 0
	while lins.size() < DaoLineages.MAX_LINEAGES:
		idx += 1
		var is_extinct: bool = extinct_ids.size() < extinct_count
		var fid: String = "p_c12_lin_%03d" % idx
		var lid: String = "lin_blood_%s" % fid
		if lins.has(lid):
			continue
		db.put("people", {
			"id": fid,
			"name": "Tổ Sư %d" % idx,
			"alive": not is_extinct,
			"is_beast": false,
			"is_player": false,
			"realm_index": 2 if is_extinct else 3,
			"age": 120.0,
			"location_id": "l1",
			"sect_id": "",
			"dao_lineage_id": lid,
		})
		lins[lid] = {
			"id": lid,
			"name": "Huyết Mạch Tổ %d" % idx,
			"kind": DaoLineages.KIND_BLOOD,
			"founder_id": fid,
			"founded_year": 1200 + (idx % 20),
			"sect_id": "",
			"renown": 0 if is_extinct else 1,
			"renown_points": 5.0 if is_extinct else 40.0,
			"cult_bonus": 0.01 if is_extinct else 0.02,
			"bt_bonus": 0.0,
			"blessed": false,
			"member_ids": [fid],
			"heir_id": "",
		}
		if is_extinct:
			extinct_ids.append(lid)
	rec["dao_lineages"] = lins
	db.put("world", rec)
	return extinct_ids


# ---------------------------------------------------------------------------
# (a) God Mode 128-Lineage Cap Eviction (`bless_bloodline` & `rise_of_new_dynasty`)
# ---------------------------------------------------------------------------


func test_c12_a_god_mode_128_lineage_cap_evicts_extinct() -> void:
	var s: GameSession = track_session(TestFixtures.cached_small_session(11, {"start_mode": "observer"}))
	assert_true(s.db != null, "observer boot ok")
	s.enable_sandbox_mode()

	var extinct_ids: Array[String] = _seed_128_lineages_with_extinct(s, 8)
	var pre_lins: Dictionary = WorldLedgers.ensure(s.db)["dao_lineages"] as Dictionary
	assert_eq(pre_lins.size(), DaoLineages.MAX_LINEAGES, "seeded exactly 128 lineages")

	# Pick a living non-lineage cultivator for `bless_bloodline`.
	var target_pid: String = "p_c12_new_founder"
	var places: Array = GameQuery.known_places(s)
	var pl_id: String = str((places[0] as Dictionary).get("id", "l1")) if not places.is_empty() else "l1"
	s.db.put("people", {
		"id": target_pid,
		"name": "Lâm Thiên Vũ",
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"realm_index": 3,
		"stage": 1,
		"age": 48.0,
		"sect_id": "",
		"sect_rank": "",
		"location_id": pl_id,
		"linh_thach": 5000.0,
		"power": 1500.0,
	})

	# 1. `bless_bloodline` must succeed via extinct-lineage eviction instead of `dao_lineage_cap_exceeded`.
	var bb_pv: Dictionary = GodModeOps.preview(s, "bless_bloodline", {"person_id": target_pid, "kind": "blood"})
	assert_true(bool(bb_pv.get("ok", false)), "bless_bloodline preview ok at 128 cap with extinct lineages: %s" % str(bb_pv))
	var bb_r: Dictionary = s.god_mode_op("bless_bloodline", {"person_id": target_pid, "kind": "blood"})
	assert_true(bool(bb_r.get("ok", false)), "bless_bloodline apply ok at 128 cap: %s" % str(bb_r))
	var after_bb_lins: Dictionary = WorldLedgers.ensure(s.db)["dao_lineages"] as Dictionary
	assert_true(after_bb_lins.size() <= DaoLineages.MAX_LINEAGES, "lineages remain <= 128 after bless_bloodline (got %d)" % after_bb_lins.size())
	var evicted_after_bb: int = 0
	for ex_id in extinct_ids:
		if not after_bb_lins.has(ex_id):
			evicted_after_bb += 1
	assert_true(evicted_after_bb >= 1, "at least one extinct lineage was evicted by bless_bloodline (evicted=%d)" % evicted_after_bb)

	# 2. `rise_of_new_dynasty` must also succeed at 128 cap when extinct lineages remain.
	var rnd_pv: Dictionary = s.story_seed_preview("rise_of_new_dynasty", {})
	assert_true(bool(rnd_pv.get("ok", false)), "rise_of_new_dynasty preview ok at 128 cap: %s" % str(rnd_pv))
	var rnd_r: Dictionary = s.run_story_seed("rise_of_new_dynasty", {})
	assert_true(bool(rnd_r.get("ok", false)), "rise_of_new_dynasty apply ok at 128 cap: %s" % str(rnd_r))
	var after_rnd_lins: Dictionary = WorldLedgers.ensure(s.db)["dao_lineages"] as Dictionary
	assert_true(after_rnd_lins.size() <= DaoLineages.MAX_LINEAGES, "lineages remain <= 128 after rise_of_new_dynasty (got %d)" % after_rnd_lins.size())


# ---------------------------------------------------------------------------
# (b) Full 304-Dao EN Lookup (`can_bang` -> "Dao of Balance", `quy_an` -> EN)
# ---------------------------------------------------------------------------


func test_c12_b_full_dao_en_lookup_and_vi_dao_regex() -> void:
	var raw_txt: String = FileAccess.get_file_as_string("res://assets/data/dao.json")
	assert_false(raw_txt.is_empty(), "dao.json loads cleanly")
	var parsed: Variant = JSON.parse_string(raw_txt)
	assert_true(parsed is Dictionary, "dao.json parses as Dictionary")
	var ways: Array = Array((parsed as Dictionary).get("ways", []))
	assert_true(ways.size() >= 301, "dao.json contains full Dao catalogue (got %d)" % ways.size())

	var can_bang_name: String = ""
	var quy_an_name: String = ""
	var leaks: Array[String] = []
	for raw_w in ways:
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var wid: String = str(wd.get("id", ""))
		var wname: String = str(wd.get("name", ""))
		var en_s: String = _QueryChronicle._localize_dao_way_name_en(wname)
		if wid == "can_bang":
			can_bang_name = en_s
		elif wid == "quy_an":
			quy_an_name = en_s
		if _Soak._has_vi_diacritic_leak_in_en("He comprehended %s." % en_s, []):
			leaks.append("%s: '%s' -> '%s'" % [wid, wname, en_s])

	assert_true(
		can_bang_name == "Dao of Balance" or can_bang_name.to_lower().contains("balance"),
		"can_bang must localize to 'Dao of Balance' / English Balance (got '%s')" % can_bang_name
	)
	assert_false(quy_an_name.is_empty(), "quy_an EN lookup must be non-empty")
	assert_false(
		_Soak._has_vi_diacritic_leak_in_en("He comprehended %s." % quy_an_name, []),
		"quy_an must localize cleanly to EN without VI diacritics (got '%s')" % quy_an_name
	)
	assert_eq(leaks.size(), 0, "All Dao names must localize to EN without VI leaks (leaks=%d sample=%s)" % [leaks.size(), str(leaks.slice(0, 8))])

	# QA harness VI-Dao-in-EN regex: exclude personal given names ending in Dao/Đạo, catch actual VI Dao leaks!
	assert_false(
		_Soak._has_vi_diacritic_leak_in_en("When storm clouds drifted, Trình Họa outmatched Kỷ Dao's stolen forms.", ["Trình Họa"]),
		"personal given name 'Kỷ Dao' must NOT trigger VI-Dao-in-EN leak"
	)
	assert_false(
		_Soak._has_vi_diacritic_leak_in_en("The Elder Kỷ Dao returned to the peak.", []),
		"titled personal name 'the Elder Kỷ Dao' must NOT trigger VI-Dao-in-EN leak"
	)
	assert_true(
		_Soak._has_vi_diacritic_leak_in_en("Doãn Thường Hi comprehended the Cân Bằng Dao.", ["Doãn Thường Hi"]),
		"catches 'the Cân Bằng Dao'"
	)
	assert_true(
		_Soak._has_vi_diacritic_leak_in_en("Doãn Thường Hi comprehended Cân Bằng Dao.", ["Doãn Thường Hi"]),
		"catches bare 'Cân Bằng Dao'"
	)
	assert_true(
		_Soak._has_vi_diacritic_leak_in_en("Doãn Thường Hi comprehended Quy Ẩn Dao.", ["Doãn Thường Hi"]),
		"catches bare 'Quy Ẩn Dao'"
	)
	assert_true(
		_Soak._has_vi_diacritic_leak_in_en("Doãn Thường Hi comprehended the Quy Ẩn Dao.", ["Doãn Thường Hi"]),
		"catches 'the Quy Ẩn Dao'"
	)


# ---------------------------------------------------------------------------
# (c) Shattered Sect Never Emits `top6_exit`
# ---------------------------------------------------------------------------


func test_c12_c_shattered_sect_never_emits_top6_exit() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	db._sim_abs_season = 1280 * 4
	var prev_ranked: Array = []
	for i in range(1, 8):
		var sid: String = "s%d" % i
		var status: String = "fallen" if i == 2 else "active"
		db.put("sects", {
			"id": sid,
			"name": "Tông %d" % i,
			"kind": "great",
			"status": status,
			"state": status,
			"treasury": 50000.0,
			"fell_year": 1280 if i == 2 else -1,
			"fell_abs_season": 1280 * 4 if i == 2 else -1,
			"members": [],
			"hq_place_id": "l%d" % i,
		})
		db.put("places", {"id": "l%d" % i, "name": "Peak %d" % i, "sect_id": sid if status == "active" else ""})
		db.put("regions", {"id": "r%d" % i, "holder": sid if status == "active" else ""})
		if i <= 6:
			prev_ranked.append({"sect_id": sid, "rank": i, "power_score": 2000.0 - float(i) * 50.0})

	var rec: Dictionary = WorldLedgers.ensure(db)
	var gp: Dictionary = rec.get("great_powers", {}) as Dictionary if rec.get("great_powers") is Dictionary else {}
	gp["ranked"] = prev_ranked
	gp["hegemon_id"] = ""
	gp["rank1_id"] = "s1"
	gp["streaks"] = {}
	gp["history"] = []
	rec["great_powers"] = gp
	db.put("world", rec)

	var cfg: Dictionary = _DynamicAges.config(gd)
	var snap: Dictionary = _DynamicAges._collect_world_snapshot(db, 1280, null, gd)
	var step_res: Dictionary = _DynamicAges._step_great_powers(db, WorldLedgers.ensure(db), snap, 1280, null, cfg, gd)
	var ev_ids: Array = Array(step_res.get("events", []))
	var bad_top6_exits: Array[String] = []
	for raw_eid in ev_ids:
		var ev: Dictionary = db.peek_record("events", str(raw_eid))
		var d: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		var sl: Dictionary = (d.get("prose", {}) as Dictionary).get("slots", {}) as Dictionary if d.get("prose") is Dictionary else {}
		var sk: String = str(sl.get("kind", d.get("shift_kind", d.get("kind", "")))).strip_edges().to_lower()
		var esid: String = str(sl.get("sect_id", d.get("sect_id", ""))).strip_edges()
		if esid == "s2" and sk in ["top6_exit", "exited_top6"]:
			bad_top6_exits.append(str(raw_eid))
	assert_eq(bad_top6_exits.size(), 0, "shattered/fallen sect s2 must never emit top6_exit (got %s)" % str(bad_top6_exits))

	# Verify QA Top-50 semantic audit catches a synthetic `top6_exit` for shattered sect s2.
	var top50_chk: Dictionary = _Soak._audit_top50_semantic_issues(db, [
		{"eid": "e_bad", "year": 1281, "season": 0, "type": "great_power_shift", "comp_id": "great_power_shift", "shift_kind": "top6_exit", "sect_id": "s2", "en": "Tông 2 slipped from the top six.", "vi": "Tông 2 rời top 6."},
	])
	assert_eq(int(top50_chk.get("top6_exit_on_shattered_sect", 0)), 1, "QA semantic audit catches top6_exit on shattered sect")


# ---------------------------------------------------------------------------
# (d) Sworn-Sibling Lethal Duel Blocked Without Falling-Out
# ---------------------------------------------------------------------------


func test_c12_d_sworn_sibling_lethal_duel_blocked_without_fallout() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	db.put("people", {"id": "p_a", "name": "Hàn Lập", "alive": true, "realm_index": 2, "age": 30.0, "power": 500.0})
	db.put("people", {"id": "p_b", "name": "Lệ Phi Vũ", "alive": true, "realm_index": 2, "age": 30.0, "power": 500.0})
	var pin_r: Dictionary = Ties.add_pinned(gd, db, "p_a", "p_b", "ket_nghia", 4800, true)
	assert_true(bool(pin_r.get("ok", false)), "sworn sibling tie formed cleanly")

	var pa: Dictionary = db.peek_record("people", "p_a")
	var pb: Dictionary = db.peek_record("people", "p_b")
	var lethal_weights := {"blood_feud": {"lethal": 1.0, "spar": 0.0, "bond": 0.0, "trade": 0.0}}
	var def_weights := {"lethal": 1.0, "spar": 0.0, "bond": 0.0, "trade": 0.0}
	var lethal_hits: int = 0
	for i in 20:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + i
		var oc: String = _NpcColoc._roll_outcome(db, pa, pb, "blood_feud", lethal_weights, def_weights, rng, true)
		if oc == "lethal":
			lethal_hits += 1
	assert_eq(lethal_hits, 0, "sworn siblings without falling-out must never roll a lethal duel outcome")

	# Verify QA 7th relationship check (`sworn_sibling_kill_without_fallout`).
	var bio_no_fallout := {
		"events": [
			{"id": "e1", "year": 1210, "season": 0, "type": "sworn_bond", "people": ["p_a", "p_b"], "data": {"tie_kind": "ket_nghia"}},
			{"id": "e2", "year": 1220, "season": 1, "type": "tick_duel_kill", "people": ["p_a", "p_b"], "data": {"lethal": true}},
		],
		"ties": [],
	}
	var res_bad: Dictionary = _Soak._audit_biography_relationship_integrity(db, bio_no_fallout, "p_a")
	assert_eq(int(res_bad.get("sworn_sibling_kill_without_fallout", 0)), 1, "QA 7th rel check flags sworn-sibling kill without fallout")

	var bio_with_fallout := {
		"events": [
			{"id": "e1", "year": 1210, "season": 0, "type": "sworn_bond", "people": ["p_a", "p_b"], "data": {"tie_kind": "ket_nghia"}},
			{"id": "e2", "year": 1215, "season": 2, "type": "coloc_betrayal", "people": ["p_a", "p_b"], "data": {}},
			{"id": "e3", "year": 1220, "season": 1, "type": "tick_duel_kill", "people": ["p_a", "p_b"], "data": {"lethal": true}},
		],
		"ties": [],
	}
	var res_ok: Dictionary = _Soak._audit_biography_relationship_integrity(db, bio_with_fallout, "p_a")
	assert_eq(int(res_ok.get("sworn_sibling_kill_without_fallout", 0)), 0, "QA 7th rel check allows sworn-sibling kill after logged fallout/betrayal")


# ---------------------------------------------------------------------------
# (e) Already-Ruined Place Uses Deepening Wording
# ---------------------------------------------------------------------------


func test_c12_e_already_ruined_place_uses_deepening_wording() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var double_ruin_hits: Array[String] = []
	var re_dbl := RegEx.new()
	re_dbl.compile("(?i)\\bruined\\b[^.;!?]*\\bmonument of ruin\\b|\\bruined\\s+ruined\\b|\\bruin(?:s|ed)?\\s+(?:of|at)\\s+ruined\\b")

	for i in 30:
		var slots := {
			"place": "Ruined Abode of Trịnh Tiểu Độ",
			"kind": "sect_fall",
		}
		var eid: String = "c12_ruin_%02d" % i
		var en_s: String = _Prose.compose_for_locale(loc_en, "ruin_formed", slots, eid, "en")
		if re_dbl.search(en_s) != null:
			double_ruin_hits.append("%s: %s" % [eid, en_s])
		var vi_slots := {"place": "Phế Động Phủ Trịnh Tiểu Độ", "kind": "sect_fall"}
		var vi_s: String = _Prose.compose_for_locale(loc_vi, "ruin_formed", vi_slots, eid, "vi")
		if vi_s.to_lower().count("phế tích") >= 2:
			double_ruin_hits.append("VI %s: %s" % [eid, vi_s])

	assert_eq(double_ruin_hits.size(), 0, "already-ruined place must use deepening wording without double-ruin: %s" % str(double_ruin_hits.slice(0, 6)))

	# Verify QA Top-50 semantic audit catches the exact Cycle 11 double-ruin headline.
	var chk: Dictionary = _Soak._audit_top50_semantic_issues(null, [
		{
			"eid": "e_c11_ruin",
			"year": 1390,
			"season": 1,
			"type": "ruin_formed",
			"en": "Amid cracked arches leaning over silent wells, the fury of a continental clash turned Ruined Abode of Trịnh Tiểu Độ into an enduring monument of ruin, leaving only cold wind and unanswered grievances in its wake.",
			"vi": "",
		}
	])
	assert_eq(int(chk.get("double_ruin_wording", 0)), 1, "QA semantic audit catches 'Ruined ... monument of ruin' double-ruin wording")


# ---------------------------------------------------------------------------
# (f) `AC-NA-19` Unseen-Kind Priority & Documented `AC-OG-30` `0`-Watched Band
# ---------------------------------------------------------------------------


func test_c12_f_ac_na_19_unseen_kind_priority_and_ac_og_30_bands() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var pid: String = "p_c12_cast"
	var person := {
		"id": pid,
		"name": "Ứng Kỳ Sơn",
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"cast_key": "c12_featured_ung",
		"realm_index": 3,
		"stage": 1,
		"age": 85.0,
		"sect_id": "s1",
		"sect_rank": "noi_mon",
		"location_id": "l1",
		"memories": [
			{"kind": "seclusion_insight", "year": 1210},
			{"kind": "alchemy_mastery", "year": 1220},
			{"kind": "holy_pilgrimage", "year": 1230},
			{"kind": "forged_art", "year": 1240},
			{"kind": "took_protege", "year": 1250},
		],
		"agent": {
			"milestone_counts": {
				_NpcMilestones.KIND_SECLUSION_TRIAL: 1,
				_NpcMilestones.KIND_ALCHEMY_GRAND_CONCOCTION: 1,
				_NpcMilestones.KIND_PILGRIMAGE_HOLY_PEAK: 1,
				_NpcMilestones.KIND_FORGE_ART_OR_RELIC: 1,
				_NpcMilestones.KIND_TAKE_PROTEGE: 1,
			},
		},
	}
	db.put("people", person)
	db.put("places", {"id": "l1", "name": "Peak One", "has_ruin": true, "ruin_status": "ruined"})

	var unseen_picks: int = 0
	var seen_set := {
		_NpcMilestones.KIND_SECLUSION_TRIAL: true,
		_NpcMilestones.KIND_ALCHEMY_GRAND_CONCOCTION: true,
		_NpcMilestones.KIND_PILGRIMAGE_HOLY_PEAK: true,
		_NpcMilestones.KIND_FORGE_ART_OR_RELIC: true,
		_NpcMilestones.KIND_TAKE_PROTEGE: true,
	}
	var total_valid: int = 0
	for i in 40:
		var k: String = _NpcMilestones._pick_milestone_kind(db, person, pid, 4800 + i * 4, _NpcMilestones.MAX_FORGED_PER_NPC, gd, 1.0)
		if k == "":
			continue
		total_valid += 1
		if not seen_set.has(k):
			unseen_picks += 1
	assert_true(total_valid >= 20, "milestone picker returned valid kinds for eligible Special Cast NPC (got %d)" % total_valid)
	assert_true(
		float(unseen_picks) / float(maxi(1, total_valid)) >= 0.80,
		"AC-NA-19 unseen milestone kinds must strongly dominate already-seen kinds (%d/%d)" % [unseen_picks, total_valid]
	)

	# Verify documented `AC-OG-30` `0`-watched target bands (`design/gdd/observer-god-mode.md`).
	var band_2_8: Array[int] = [2, 8]
	var band_2_10: Array[int] = [2, 10]
	var band_7_14: Array[int] = [7, 14]
	var band_12_28: Array[int] = [12, 28]
	assert_eq(_Soak._ac_og_30_target_band(0, "standard"), band_2_8, "0-watched standard band is [2, 8]")
	assert_eq(_Soak._ac_og_30_target_band(0, "peaceful_dao"), band_2_8, "0-watched peaceful_dao band is [2, 8]")
	assert_eq(_Soak._ac_og_30_target_band(0, "turbulent_jianghu"), band_2_10, "0-watched turbulent_jianghu band is [2, 10]")
	assert_eq(_Soak._ac_og_30_target_band(0, "cataclysmic_chaos"), band_2_10, "0-watched cataclysmic_chaos band is [2, 10]")
	assert_eq(_Soak._ac_og_30_target_band(4, "standard"), band_7_14, "4-watched band is [7, 14]")
	assert_eq(_Soak._ac_og_30_target_band(16, "standard"), band_12_28, "16-watched band is [12, 28]")
