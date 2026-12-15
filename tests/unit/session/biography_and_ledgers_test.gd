extends DaoTestSuite
## Unit suite for Story 1.2 — WorldLedgers & QueryChronicle (ADR-0017 Decision 6, ADR-0006):
## 1) 18-event / 9-tie unrestricted paginated `_QueryChronicle.biography()` with chapters,
##    2-generation blood & master-disciple lineage, dead-legend epitaph, `cause_ref` breadcrumbs,
##    diacritic-folded search, deep-copy isolation, and detached `player == null` safety.
## 2) 40-transfer `_WorldLedgers.record_artifact_event()` capped at 32 retaining `[origin] + transfers 10..40`,
##    plus `0/1/32/33` and no-origin edge cases and milestone flags.
## 3) `_WorldLedgers.ensure()` legacy `w_wars` import, `record_war()`, `record_succession()`
##    (same-year successions & fallen sects), `referenced_person_ids()`, and `_QueryChronicle.world_ledgers()`
##    across all 4 tabs (`eras`, `wars`, `dynasties`, `artifacts`) with live era merge & `TextNorm.fold()` search.
## 4) Honest Y1200 `_WorldLedgers.seed_from_history()` idempotency (calling twice yields zero duplicates).


const _WorldLedgers := preload("res://src/gameplay/world/world_ledgers.gd")
const _QueryChronicle := preload("res://src/gameplay/session/query_chronicle.gd")


func _make_detached_session() -> GameSession:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.db = WorldDB.new()
	s.player = null
	s.year = 1220
	s.season = 0
	return s


static func _put_person(db: WorldDB, pid: String, pname: String, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": pname,
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 2,
		"stage": 1,
		"age": 120.0,
		"born_year": 1100,
		"sect_id": "",
		"sect_rank": "",
		"location_id": "l_hub",
		"home_id": "l_hub",
		"attitude": 0,
	}
	rec.merge(extra, true)
	db.put("people", rec)
	return rec


func test_biography_unrestricted_18_events_9_ties_lineage_epitaph_and_null_player() -> void:
	var s: GameSession = _make_detached_session()
	var db: WorldDB = s.db
	Ties.set_now(db, 1220 * 4)

	db.put("places", {"id": "l_hub", "name": "Thanh Vân Sơn", "kind": "mountain", "region_id": "r1"})
	db.put("sects", {"id": "s_sect", "name": "Huyết Ma Tông", "kind": "great", "status": "active"})

	# 2-generation blood lineage: p_gp -> p_par -> p_legend -> p_child -> p_gchild
	_put_person(db, "p_gp", "Lâm Tổ", {"alive": false, "realm_index": 3})
	_put_person(db, "p_par", "Lâm Phụ", {"parent_id": "p_gp", "alive": false, "realm_index": 2})
	_put_person(db, "p_copar", "Tô Mẫu", {"alive": true, "realm_index": 2})
	# 2-generation master/disciple lineage: p_gmaster -> p_master -> p_legend -> p_disc -> p_gdisc
	_put_person(db, "p_gmaster", "Thái Sư Tổ", {"alive": false, "realm_index": 4})
	_put_person(db, "p_master", "Sư Phụ Mạc", {"master_id": "p_gmaster", "alive": true, "realm_index": 3})

	_put_person(db, "p_legend", "Lâm Trường Sinh", {
		"alive": false,
		"death_year": 1219,
		"death_cause": "Slain under Lôi Kiếp",
		"killer_id": "p_rival",
		"realm_index": 3,
		"stage": 2,
		"age": 119.0,
		"born_year": 1100,
		"sect_id": "s_sect",
		"sect_rank": "truong_lao",
		"parent_id": "p_par",
		"co_parent_id": "p_copar",
		"master_id": "p_master",
	})
	_put_person(db, "p_child", "Lâm Tử", {"parent_id": "p_legend", "realm_index": 1})
	_put_person(db, "p_gchild", "Lâm Tôn", {"parent_id": "p_child", "realm_index": 0})
	_put_person(db, "p_disc", "Đệ Tử Nhất", {"master_id": "p_legend", "realm_index": 2})
	_put_person(db, "p_gdisc", "Đồ Tôn Nhị", {"master_id": "p_disc", "realm_index": 1})

	# 9 distinct tie partners (lifts legacy 3-tie cap).
	_put_person(db, "p_spouse", "Bạch Tuyết", {"realm_index": 3})
	_put_person(db, "p_sworn", "Trần Nghĩa", {"realm_index": 2})
	_put_person(db, "p_rival", "Hắc Sát", {"realm_index": 3})
	_put_person(db, "p_friend", "Vân Hữu", {"realm_index": 2})
	_put_person(db, "p_enemy", "Độc Cô Hận", {"realm_index": 2})
	_put_person(db, "p_debt", "Kim Thương", {"realm_index": 1})
	_put_person(db, "p_feud", "Huyết Cừu", {"realm_index": 3})

	db.add("ties", {"a": "p_legend", "b": "p_spouse", "pin": {"dao_lu": true}})
	db.add("ties", {"a": "p_legend", "b": "p_sworn", "pin": {"ket_nghia": true}})
	db.add("ties", {"a": "p_legend", "b": "p_master", "pin": {"su_do": "p_master"}})
	db.add("ties", {"a": "p_legend", "b": "p_disc", "pin": {"su_do": "p_legend"}})
	db.add("ties", {"a": "p_disc", "b": "p_gdisc", "pin": {"su_do": "p_disc"}})
	db.add("ties", {"a": "p_legend", "b": "p_feud", "feud": {"reason": "blood", "by": "p_feud"}})
	db.add("ties", {"a": "p_legend", "b": "p_rival", "soft": {"kind": "rival", "s": 70.0}})
	db.add("ties", {"a": "p_legend", "b": "p_friend", "soft": {"kind": "friend", "s": 55.0}})
	db.add("ties", {"a": "p_legend", "b": "p_enemy", "soft": {"kind": "enmity", "s": 40.0}})
	db.add("ties", {"a": "p_legend", "b": "p_debt", "debt": {"by": "p_debt", "amount": 500}})

	# Record a legendary artifact held by p_legend so epitaph lists relics_held.
	_WorldLedgers.record_artifact_event(db, "i_sword", {
		"kind": "claimed",
		"year": 1205,
		"item_name": "Thái Hư Kiếm",
		"named_key": "thai_hu_kiem",
		"person_id": "p_legend",
	})

	# Log 18 chronological events across Youth, Sect, Rise, Bonds, and Fall (lifts legacy 5-event cap).
	var e1: String = db.log_event(1116, 0, "youth_trial", "Lâm Trường Sinh rời làng nhập đạo.", ["p_legend"], ["l_hub"], [])
	db.log_event(1118, 1, "youth_omen", "Dị tượng xuất hiện tại Thanh Vân Sơn.", ["p_legend"], ["l_hub"], [])
	db.log_event(1122, 0, "sect_founded", "Gia nhập Huyết Ma Tông làm đệ tử nội môn.", ["p_legend"], ["l_hub"], [])
	db.log_event(1126, 2, "appointment", "Nhận chức chấp sự Huyết Ma Tông.", ["p_legend"], ["l_hub"], [])
	db.log_event(1130, 0, "tick_breakthrough", "Đột phá Trúc Cơ cảnh.", ["p_legend"], ["l_hub"], [], {"realm_index": 1})
	db.log_event(1135, 1, "tie_formed", "Kết duyên đạo lữ cùng Bạch Tuyết.", ["p_legend", "p_spouse"], ["l_hub"], [])
	db.log_event(1140, 2, "birth", "Sinh hạ Lâm Tử.", ["p_legend", "p_child"], ["l_hub"], [])
	db.log_event(1152, 0, "tick_breakthrough", "Ngưng tụ Kết Đan tại Thanh Vân Sơn.", ["p_legend"], ["l_hub"], [], {"realm_index": 2})
	db.log_event(1160, 3, "tick_duel", "Tỷ thí thắng Hắc Sát.", ["p_legend", "p_rival"], ["l_hub"], [], {"cause_ref": e1})
	db.log_event(1168, 1, "sect_war", "Thống lĩnh đệ tử Huyết Ma Tông xuất chinh.", ["p_legend"], ["l_hub"], [])
	db.log_event(1174, 0, "artifact_claimed", "Thu phục Thái Hư Kiếm.", ["p_legend"], ["l_hub"], ["i_sword"])
	db.log_event(1180, 2, "tie_formed", "Thu nhận Đệ Tử Nhất.", ["p_legend", "p_disc"], ["l_hub"], [])
	db.log_event(1190, 0, "tick_breakthrough", "Đột phá Nguyên Anh đại thành.", ["p_legend"], ["l_hub"], [], {"realm_index": 3})
	db.log_event(1196, 1, "arc_climax", "Phá giải huyết thù cổ xưa.", ["p_legend", "p_feud"], ["l_hub"], [])
	db.log_event(1204, 2, "evergreen_sect_tournament", "Đoạt khôi nguyên đại hội tông môn.", ["p_legend"], ["l_hub"], [])
	db.log_event(1210, 0, "sect_succession", "Trở thành trưởng lão chấp pháp Huyết Ma Tông.", ["p_legend"], ["l_hub"], [])
	db.log_event(1215, 3, "coloc_duel", "Ác chiến với Hắc Sát ngoài biên ải.", ["p_legend", "p_rival"], ["l_hub"], [], {"cause_ref": e1})
	db.log_event(1219, 1, "tick_duel_kill", "Ngã xuống dưới Lôi Kiếp trước Hắc Sát.", ["p_legend", "p_rival"], ["l_hub"], [], {
		"refs": {"a": "p_rival", "b": "p_legend"},
		"cause_ref": e1,
	})

	assert_true(s.player == null, "session is detached observer (player == null)")
	var rng_before: int = s.rng.state

	# Page 1 of 5 events.
	var p1: Dictionary = _QueryChronicle.biography(s, "p_legend", {"page": 1, "page_size": 5})
	assert_true(bool(p1.get("found", false)), "biography found with player == null")
	assert_eq(int(p1.get("total_events", 0)), 18, "all 18 events counted (no 5-event cap)")
	assert_eq(Array(p1.get("events", [])).size(), 5, "page 1 returns 5 events")
	assert_eq(int(p1.get("page", 0)), 1)
	assert_eq(int(p1.get("page_size", 0)), 5)
	assert_eq(int(p1.get("total_pages", 0)), 4)
	assert_true(bool(p1.get("has_more", false)), "page 1 has_more == true")

	# Page 4 returns remaining 3 events and has_more == false.
	var p4: Dictionary = _QueryChronicle.biography(s, "p_legend", {"page": 4, "page_size": 5})
	assert_eq(Array(p4.get("events", [])).size(), 3, "page 4 returns final 3 events")
	assert_false(bool(p4.get("has_more", true)), "page 4 has_more == false")

	# Verify causal cause_ref breadcrumb resolved on final duel event.
	var last_ev: Dictionary = Array(p4.get("events", []))[2] as Dictionary
	assert_eq(str(last_ev.get("cause_ref", "")), e1, "cause_ref preserved")
	var bc: Dictionary = last_ev.get("cause_breadcrumb", {}) as Dictionary
	assert_eq(str(bc.get("kind", "")), "event")
	assert_eq(str(bc.get("ref_id", "")), e1)

	# Verify ALL 9 ties returned (no 3-tie cap).
	assert_eq(int(p1.get("total_ties", 0)), 9, "all 9 ties returned (no 3-tie cap)")
	assert_eq(Array(p1.get("ties", [])).size(), 9)

	# Verify Realm / Life Chapters.
	var chapters: Array = Array(p1.get("realm_chapters", []))
	var ch_ids: Array = []
	for ch_v in chapters:
		ch_ids.append(str((ch_v as Dictionary).get("chapter_id", "")))
	assert_true(ch_ids.has("youth"), "chapters include youth")
	assert_true(ch_ids.has("sect"), "chapters include sect")
	assert_true(ch_ids.has("rise"), "chapters include rise")
	assert_true(ch_ids.has("bonds"), "chapters include bonds")
	assert_true(ch_ids.has("fall"), "chapters include fall")

	# Verify dead-legend epitaph.
	var ep: Dictionary = p1.get("epitaph", {}) as Dictionary
	assert_false(bool(ep.get("alive", true)), "epitaph alive == false")
	assert_eq(int(ep.get("death_year", 0)), 1219)
	assert_eq(str(ep.get("death_cause", "")), "Slain under Lôi Kiếp")
	assert_eq(str(ep.get("killer_id", "")), "p_rival")
	assert_eq(Array(ep.get("relics_held", [])).size(), 1, "epitaph lists held legendary relic")

	# Verify 2-generation blood & master-disciple lineage.
	var lin: Dictionary = p1.get("lineage", {}) as Dictionary
	assert_eq(Array(lin.get("parents", [])).size(), 2)
	assert_eq(Array(lin.get("grandparents", [])).size(), 1)
	assert_eq(str((Array(lin.get("grandparents", []))[0] as Dictionary).get("id", "")), "p_gp")
	assert_eq(Array(lin.get("children", [])).size(), 1)
	assert_eq(Array(lin.get("grandchildren", [])).size(), 1)
	assert_eq(str((Array(lin.get("grandchildren", []))[0] as Dictionary).get("id", "")), "p_gchild")
	assert_eq(str((lin.get("master", {}) as Dictionary).get("id", "")), "p_master")
	assert_eq(str((lin.get("grandmaster", {}) as Dictionary).get("id", "")), "p_gmaster")
	assert_eq(Array(lin.get("disciples", [])).size(), 1)
	assert_eq(Array(lin.get("granddisciples", [])).size(), 1)
	assert_eq(str((Array(lin.get("granddisciples", []))[0] as Dictionary).get("id", "")), "p_gdisc")

	# Verify diacritic-insensitive search via TextNorm.fold().
	var q_res: Dictionary = _QueryChronicle.biography(s, "p_legend", {"query": "huyet ma tong", "page_size": 20})
	assert_eq(int(q_res.get("total_events", 0)), 4, "diacritic-folded search finds all 4 Huyết Ma Tông events")

	# Verify deep-copy isolation (mutating returned DTO never poisons cache or WorldDB).
	p1["name"] = "MUTATED"
	(p1["ties"] as Array).clear()
	var p1_again: Dictionary = _QueryChronicle.biography(s, "p_legend", {"page": 1, "page_size": 5})
	assert_eq(str(p1_again.get("name", "")), "Lâm Trường Sinh", "cached copy unaffected by caller mutation")
	assert_eq(Array(p1_again.get("ties", [])).size(), 9, "cached ties unaffected by caller mutation")
	assert_eq(s.rng.state, rng_before, "_QueryChronicle.biography consumes zero session RNG draws")
	s.shutdown()


func test_artifact_provenance_cap_32_and_edge_cases() -> void:
	# 1. Pure retain_provenance edge cases: 0, 1, 32, 33 (with origin), 33 (no origin).
	assert_eq(_WorldLedgers.retain_provenance([], 32).size(), 0, "0 events -> 0")
	assert_eq(_WorldLedgers.retain_provenance([{"seq": 1, "kind": "forged"}], 32).size(), 1, "1 event -> 1")

	var exact32: Array = [{"seq": 1, "kind": "forged", "tag": "origin"}]
	for i in range(2, 33):
		exact32.append({"seq": i, "kind": "transferred", "tag": "t%d" % (i - 1)})
	var r32: Array = _WorldLedgers.retain_provenance(exact32, 32)
	assert_eq(r32.size(), 32, "32 events unchanged")
	assert_eq(str((r32[0] as Dictionary).get("tag", "")), "origin")
	assert_eq(str((r32[31] as Dictionary).get("tag", "")), "t31")

	var over33: Array = exact32.duplicate(true)
	over33.append({"seq": 33, "kind": "transferred", "tag": "t32"})
	var r33: Array = _WorldLedgers.retain_provenance(over33, 32)
	assert_eq(r33.size(), 32, "33 events capped to 32")
	assert_eq(str((r33[0] as Dictionary).get("tag", "")), "origin", "origin kept at index 0")
	assert_eq(str((r33[1] as Dictionary).get("tag", "")), "t2", "oldest non-origin t1 evicted")
	assert_eq(str((r33[31] as Dictionary).get("tag", "")), "t32", "newest t32 retained")

	var no_origin_33: Array = []
	for i in range(1, 34):
		no_origin_33.append({"seq": i, "kind": "claimed", "tag": "c%d" % i})
	var r33_no: Array = _WorldLedgers.retain_provenance(no_origin_33, 32)
	assert_eq(r33_no.size(), 32, "33 no-origin events capped to 32")
	assert_eq(str((r33_no[0] as Dictionary).get("tag", "")), "c2", "no-origin drops c1 and keeps c2..c33")
	assert_eq(str((r33_no[31] as Dictionary).get("tag", "")), "c33")

	# 2. 40-transfer live _WorldLedgers.record_artifact_event() -> [origin] + transfers 10..40.
	var db := WorldDB.new()
	_put_person(db, "p_smith", "Thợ Rèn Cổ")
	_put_person(db, "p_last", "Hậu Nhân Tối Hậu")
	_WorldLedgers.record_artifact_event(db, "i_relic_40", {
		"kind": "forged",
		"year": 500,
		"item_name": "Cửu Thiên Đỉnh",
		"person_id": "p_smith",
		"note": "origin_forged",
	})
	for tr in range(1, 41):
		var holder: String = "p_last" if tr == 40 else ("p_h_%d" % tr)
		_WorldLedgers.record_artifact_event(db, "i_relic_40", {
			"kind": "transferred",
			"year": 1200 + tr,
			"person_id": holder,
			"note": "transfer_%d" % tr,
		})

	var led: Dictionary = _WorldLedgers.ensure(db)
	var art: Dictionary = (led["artifacts"] as Dictionary)["i_relic_40"] as Dictionary
	var evs: Array = art["events"] as Array
	assert_eq(evs.size(), 32, "40 transfers + 1 origin capped strictly at 32")
	assert_eq(str((evs[0] as Dictionary).get("kind", "")), "forged", "index 0 is origin forged")
	assert_eq(str((evs[0] as Dictionary).get("note", "")), "origin_forged")
	assert_eq(str((evs[1] as Dictionary).get("note", "")), "transfer_10", "index 1 is transfer 10")
	assert_eq(str((evs[31] as Dictionary).get("note", "")), "transfer_40", "index 31 is transfer 40")

	# Verify strictly ascending immutable seq.
	for i in range(1, evs.size()):
		assert_true(
			int((evs[i - 1] as Dictionary).get("seq", 0)) < int((evs[i] as Dictionary).get("seq", 0)),
			"provenance ordered strictly by immutable seq"
		)

	# Verify milestone flag set on referenced holders present in WorldDB.
	assert_true(bool(db.peek_record("people", "p_smith").get("has_ledger_or_biography_milestone", false)))
	assert_true(bool(db.peek_record("people", "p_last").get("has_ledger_or_biography_milestone", false)))


func test_wars_successions_and_world_ledgers_all_four_tabs_with_diacritic_search() -> void:
	var s: GameSession = _make_detached_session()
	var db: WorldDB = s.db

	db.put("sects", {"id": "s_tx", "name": "Thiên Xu Tông", "status": "active", "founded_year": 120})
	db.put("sects", {"id": "s_tv", "name": "Thính Vũ Lâu", "status": "active", "founded_year": 380})
	db.put("sects", {"id": "s_fall", "name": "Hàn Giang Môn", "status": "fallen", "founded_year": 250, "fell_year": 1215})
	_put_person(db, "p_cmd", "Quý Trường Kích")
	_put_person(db, "p_l1", "Doãn Tông Chủ")
	_put_person(db, "p_l2", "Trần Kế Vị")
	_put_person(db, "p_l3", "Lý Tam Nhiệm")
	_put_person(db, "p_flast", "Hàn Mạt Chủ", {"alive": false})

	# Legacy v3 active war inside operational w_wars gets seeded by ensure().
	db.put("world", {
		"id": "w_wars",
		"wars": [{"id": "war_legacy_1", "a": "s_tx", "d": "s_tv", "began": [1202, 1], "war_ordinal": 1}],
		"next": 2,
	})
	var led: Dictionary = _WorldLedgers.ensure(db)
	assert_eq(Array(led.get("wars", [])).size(), 1, "ensure() seeds active wars from legacy w_wars")

	# Record & update a new war by war_id (treaty, end_year, territory transfer, commander).
	_WorldLedgers.record_war(db, {
		"war_id": "war_blood",
		"ordinal_name": "Huyết Chiến Bắc Cương",
		"attacker_id": "s_tx",
		"defender_id": "s_tv",
		"start_year": 1208,
		"start_season": 0,
		"commanders": ["p_cmd"],
	})
	_WorldLedgers.record_war(db, {
		"war_id": "war_blood",
		"end_year": 1212,
		"end_season": 2,
		"outcome": "Thiên Xu đại thắng",
		"treaty_kind": "truce",
		"casualties": 340,
		"transferred_places": [{"place_id": "l_border", "from_sect": "s_tv", "to_sect": "s_tx", "year": 1212}],
	})
	assert_eq(Array(_WorldLedgers.ensure(db).get("wars", [])).size(), 2, "updating existing war_id does not duplicate")
	assert_true(bool(db.peek_record("people", "p_cmd").get("has_ledger_or_biography_milestone", false)))

	# Same-year successions (3 leaders in Y1210) + fallen sect closure.
	_WorldLedgers.record_succession(db, "s_tx", {"leader_id": "p_l1", "start_year": 1210, "start_season": 0})
	_WorldLedgers.record_succession(db, "s_tx", {"leader_id": "p_l2", "start_year": 1210, "start_season": 1, "prev_end_reason": "duel_death"})
	_WorldLedgers.record_succession(db, "s_tx", {"leader_id": "p_l3", "start_year": 1210, "start_season": 3, "prev_end_reason": "abdicated"})
	_WorldLedgers.record_succession(db, "s_fall", {"leader_id": "p_flast", "start_year": 1200, "end_year": 1215, "end_reason": "sect_fallen"})

	assert_true(bool(db.peek_record("people", "p_l1").get("has_ledger_or_biography_milestone", false)))
	assert_true(bool(db.peek_record("people", "p_l2").get("has_ledger_or_biography_milestone", false)))
	assert_true(bool(db.peek_record("people", "p_l3").get("has_ledger_or_biography_milestone", false)))

	# Eras: ledger era + live WorldTicker living era + ScriptedWorldEvents (data.world_eras).
	_WorldLedgers.record_era(db, {
		"source_id": "era_boundary:vein_wars",
		"kind": "boundary",
		"start_year": 806,
		"end_year": 1200,
		"name": "The Age of Vein Wars",
		"name_hv": "Tranh Mạch Kỷ",
		"text_vi": "Thời kỳ tranh đoạt linh mạch.",
	})
	db.log_event(1225, 0, "era_dao_congress", "Năm 1225, Thiên Xu Tông mở Đại Hội Luận Đạo.", [], [], [], {"era_index": 0})
	db.put("world", {"id": "w_living_eras", "fired": {"1225": "era_dao_congress", "1250": "era_frontier_omen"}})
	db.log_event(1230, 1, "scripted_shift", "Linh triều đại biến toàn châu.", [], [], [], {"world_eras": {"qi_shifted_places": 4}})

	# Artifact provenance for artifacts tab.
	_WorldLedgers.record_artifact_event(db, "i_seal", {
		"kind": "forged",
		"year": 510,
		"item_name": "Bắc Thần Ấn",
		"named_key": "bac_than_an",
		"person_id": "p_l1",
	})

	# referenced_person_ids covers commanders, leaders, and artifact holders.
	var refs: Dictionary = _WorldLedgers.referenced_person_ids(db)
	assert_true(refs.has("p_cmd") and refs.has("p_l1") and refs.has("p_l2") and refs.has("p_l3") and refs.has("p_flast"))

	# Query all 4 tabs with player == null and diacritic-folded search.
	var eras_all: Dictionary = _QueryChronicle.world_ledgers(s, "eras", {"page_size": 50})
	assert_true(bool(eras_all.get("ok", false)))
	assert_eq(int(eras_all.get("total", 0)), 4, "eras merges boundary + living_era event + w_living_eras fallback + scripted world_eras")
	var eras_search: Dictionary = _QueryChronicle.world_ledgers(s, "eras", {"query": "luan dao"})
	assert_eq(int(eras_search.get("total", 0)), 1, "diacritic-folded search matches Luận Đạo")

	var wars_search: Dictionary = _QueryChronicle.world_ledgers(s, "wars", {"query": "huyet chien bac cuong"})
	assert_eq(int(wars_search.get("total", 0)), 1, "diacritic-folded search matches Huyết Chiến Bắc Cương")
	var w0: Dictionary = Array(wars_search.get("items", []))[0] as Dictionary
	assert_eq(str(w0.get("treaty_kind", "")), "truce")
	assert_eq(int(w0.get("casualties", 0)), 340)
	assert_eq(Array(w0.get("transferred_places", [])).size(), 1)

	var dyn_tx: Dictionary = _QueryChronicle.world_ledgers(s, "dynasties", {"query": "thien xu tong"})
	assert_eq(int(dyn_tx.get("total", 0)), 1)
	var tx_tenures: Array = Array((Array(dyn_tx.get("items", []))[0] as Dictionary).get("tenures", []))
	assert_eq(tx_tenures.size(), 3, "all 3 same-year successions preserved in order")
	assert_eq(str((tx_tenures[0] as Dictionary).get("leader_id", "")), "p_l1")
	assert_eq(int((tx_tenures[0] as Dictionary).get("end_year", -1)), 1210, "previous reign closed cleanly")
	assert_eq(str((tx_tenures[1] as Dictionary).get("leader_id", "")), "p_l2")
	assert_eq(str((tx_tenures[2] as Dictionary).get("leader_id", "")), "p_l3")

	var dyn_fallen: Dictionary = _QueryChronicle.world_ledgers(s, "dynasties", {"filter": "fallen"})
	assert_eq(int(dyn_fallen.get("total", 0)), 1, "fallen sect dynasty filter works")

	var art_search: Dictionary = _QueryChronicle.world_ledgers(s, "artifacts", {"query": "bac than an"})
	assert_eq(int(art_search.get("total", 0)), 1, "diacritic-folded search matches Bắc Thần Ấn")

	# Verify bounded cache enforces MAX_CACHE_ENTRIES = 64.
	for i in range(70):
		_QueryChronicle.world_ledgers(s, "eras", {"query": "probe_%d" % i})
	var cstore: Dictionary = s.cache_get("_chronicle_cache", {}) as Dictionary
	assert_true(cstore.size() <= _QueryChronicle.MAX_CACHE_ENTRIES, "chronicle cache stays bounded <= 64")
	s.shutdown()


func test_seed_from_history_honest_y1200_and_idempotent() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()

	# Populate representative runtime entities so crosswalk is exercised.
	db.put("sects", {"id": "s_tx", "key": "thien_xu", "name": "Thiên Xu Tông", "status": "active", "founded_year": 120, "leader_id": "p_doan"})
	db.put("sects", {"id": "s_ks", "key": "khong_son", "name": "Không Sơn Viện", "status": "fallen", "founded_year": 180, "fell_year": 500})
	_put_person(db, "p_doan", "Doãn Ngọc Hành", {"cast_key": "doan_ngoc_hanh", "sect_id": "s_tx"})
	_put_person(db, "p_chung", "Chung Hoài Cực", {"cast_key": "chung_hoai_cuc", "alive": false, "sect_id": "s_tx"})
	db.put("items", {"id": "i_bta", "named": "bac_than_an", "name": "Bắc Thần Ấn", "kind": "artifact", "owner_id": "p_doan"})
	# Pre-log the authored Y1200 event as WorldBuilder._step_history() does.
	db.log_event(1200, 0, "doctrine", "Trúc Thực Viên ghi dòng truyền thừa của mình là Mộc và Thủy.", [], [], [], {
		"id": "N-truc_thuc-05",
		"tier": "annal",
		"authored": true,
	})

	var first: Dictionary = _WorldLedgers.seed_from_history(db, gd)
	assert_true(int(first.get("eras_added", 0)) >= 1017, "6 era boundaries + 1011 history events seeded")
	assert_eq(int(first.get("total_wars", 0)), 16, "all 16 historical wars seeded")
	assert_eq(int(first.get("total_dynasties", 0)), 61, "50 active + 11 fallen sect dynasties seeded")
	assert_eq(int(first.get("total_artifacts", 0)), 34, "all 34 legendary artifact provenance chains seeded")

	# Verify crosswalked Thiên Xu dynasty has founder -> explicit earlier_lineage_lost -> current leader.
	var led: Dictionary = _WorldLedgers.ensure(db)
	var tx_dyn: Array = Array((led["dynasties"] as Dictionary).get("s_tx", []))
	assert_true(tx_dyn.size() >= 3, "Thiên Xu dynasty has founder, lost-lineage marker, and current leader")
	var has_lost_marker: bool = false
	var has_doan: bool = false
	for row_v in tx_dyn:
		var row: Dictionary = row_v as Dictionary
		if bool(row.get("earlier_lineage_lost", false)):
			has_lost_marker = true
		if str(row.get("leader_id", "")) == "p_doan":
			has_doan = true
	assert_true(has_lost_marker, "honest earlier_lineage_lost marker present where history omits intermediate heads")
	assert_true(has_doan, "current leader crosswalked to runtime person id p_doan")

	# Verify crosswalked Bắc Thần Ấn artifact has forged -> Y1200 holder p_doan.
	var bta: Dictionary = (led["artifacts"] as Dictionary).get("i_bta", {}) as Dictionary
	var bta_evs: Array = Array(bta.get("events", []))
	assert_true(bta_evs.size() >= 2, "Bắc Thần Ấn has forged -> holder chain")
	assert_eq(str((bta_evs[0] as Dictionary).get("kind", "")), "forged")
	assert_eq(str((bta_evs[bta_evs.size() - 1] as Dictionary).get("person_id", "")), "p_doan")

	# Verify Y1200 event appears exactly once.
	var y1200_count_1: int = 0
	for ev_v in Array(led.get("eras", [])):
		if ev_v is Dictionary and str((ev_v as Dictionary).get("source_id", "")) == "hist_event:N-truc_thuc-05":
			y1200_count_1 += 1
	assert_eq(y1200_count_1, 1, "Y1200 event seeded exactly once")

	# Calling seed_from_history() a second time must be 100% idempotent (zero duplicates).
	var second: Dictionary = _WorldLedgers.seed_from_history(db, gd)
	assert_eq(int(second.get("eras_added", -1)), 0, "second seed adds 0 eras")
	assert_eq(int(second.get("wars_added", -1)), 0, "second seed adds 0 wars")
	assert_eq(int(second.get("dynasties_added", -1)), 0, "second seed adds 0 dynasties")
	assert_eq(int(second.get("artifact_events_added", -1)), 0, "second seed adds 0 artifact events")
	assert_eq(int(second.get("total_eras", 0)), int(first.get("total_eras", 0)))
	assert_eq(int(second.get("total_wars", 0)), int(first.get("total_wars", 0)))
	assert_eq(int(second.get("total_dynasties", 0)), int(first.get("total_dynasties", 0)))
	assert_eq(int(second.get("total_artifacts", 0)), int(first.get("total_artifacts", 0)))

	var y1200_count_2: int = 0
	for ev_v in Array(_WorldLedgers.ensure(db).get("eras", [])):
		if ev_v is Dictionary and str((ev_v as Dictionary).get("source_id", "")) == "hist_event:N-truc_thuc-05":
			y1200_count_2 += 1
	assert_eq(y1200_count_2, 1, "Y1200 event still appears exactly once after second seed")
