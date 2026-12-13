extends DaoTestSuite
## Wave A Lane A5 Quest Polish verification:
## - War-quest warscore shifts on `qt_p3_war_*` completion (`Council P0-8`)
## - Patrol mission `presence: "field"` vs `"remote"` enforcement & travel skipping (`Codex GP14`, `Q5B`)
## - Travel-aware remaining season & slack estimation (`Codex GP06`)
## - `offers_per_season: 3` & regional `major` rumor leads on boards (`Council P1-9`)

const _QuestRules := preload("res://src/gameplay/quests/quest_rules.gd")
const _QuestService := preload("res://src/gameplay/quests/quest_service.gd")
const _QuestValidator := preload("res://src/gameplay/quests/quest_validator.gd")


func _make_quest_world() -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "lane_a5_q"})
	var r1: String = db.add("regions", {"name": "Trung Nguyên", "continent_id": 1})
	var p1: String = db.add("places", {"name": "Thanh Thành", "region_id": r1, "kind": "city", "density": 1.5, "links": []})
	var p2: String = db.add("places", {"name": "Biên Ải", "region_id": r1, "kind": "ruin", "density": 1.2, "links": []})
	var p3: String = db.add("places", {"name": "Cô Đảo", "region_id": r1, "kind": "island", "density": 1.0, "links": []})
	db.get_record("places", p1).links.append({"to": p2, "seasons": 1.5})
	db.get_record("places", p2).links.append({"to": p1, "seasons": 1.5})
	# p3 is intentionally disconnected (inaccessible).

	var s1: String = db.add("sects", {
		"name": "Thanh Vân Tông", "kind": "great", "status": "active",
		"hq_place_id": p1, "region_id": r1, "treasury": 5000.0, "members": [],
	})
	var s2: String = db.add("sects", {
		"name": "Hắc Sát Môn", "kind": "great", "status": "active",
		"hq_place_id": p2, "region_id": r1, "treasury": 5000.0, "members": [],
	})
	var npc1: String = db.add("people", {
		"name": "Trưởng Lão Giáp", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 2, "stage": 1, "sect_id": s1, "location_id": p1, "attitude": 20, "linh_thach": 500.0,
	})
	var npc2: String = db.add("people", {
		"name": "Địch Tướng Ất", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 1, "stage": 1, "sect_id": s2, "location_id": p2, "attitude": -40, "linh_thach": 200.0,
	})
	db.get_record("sects", s1)["leader_id"] = npc1
	db.get_record("sects", s1)["members"] = [npc1]
	db.get_record("sects", s2)["leader_id"] = npc2
	db.get_record("sects", s2)["members"] = [npc2]
	db.get_record("places", p1)["holder"] = s1

	db.put("world", {
		"id": SectPolitics.WARS,
		"wars": [{"id": 1, "a": s1, "d": s2, "ws": 0, "goal": {"threshold": 30}, "status": "active"}],
		"next": 2,
	})

	var player := Character.new()
	player.id = "c_player"
	player.name = "Lý Tầm"
	player.realm_index = 1
	player.stage = 0
	player.location_id = p1
	player.sect_id = s1
	player.alive = true
	player.linh_thach = 100
	var pdict: Dictionary = player.to_dict()
	pdict["is_player"] = true
	db.put("people", pdict)

	var svc := _QuestService.new(gd, db)
	return {
		"gd": gd, "db": db, "svc": svc, "player": player,
		"p1": p1, "p2": p2, "p3": p3, "s1": s1, "s2": s2, "npc1": npc1, "npc2": npc2,
	}


func test_war_quest_completion_shifts_w_wars_warscore_by_tier() -> void:
	var w: Dictionary = _make_quest_world()
	var svc: QuestService = w.svc
	var db: WorldDB = w.db
	var player: Character = w.player

	var cases := [
		["qt_p3_war_banner_scouting", "errand", 3],
		["qt_p3_war_vanguard_skirmish", "ordinary", 5],
		["qt_p3_war_formation_sabotage", "major", 8],
	]
	var expected_ws: int = 0
	for c in cases:
		var tid: String = str(c[0])
		var tier: String = str(c[1])
		var delta: int = int(c[2])
		var qid: String = "q_%s" % tier
		svc.put_quest({
			"id": qid,
			"template_id": tid,
			"name": "War %s" % tier,
			"tier": tier,
			"offer_kind": "sect",
			"offerer_id": w.s1,
			"offerer_root_id": w.npc1,
			"offerer_sect_id": w.s1,
			"adversary_id": w.s2,
			"place_id": w.p1,
			"state": "active",
			"stage": 1,
			"stages_done": 0,
			"seasons_spent": 0,
			"paid_total": 0,
			"paid_rewards": [],
			"skipped_stages": [],
			"defeat_holds": {},
			"defeat_opened": {},
			"player_id": player.id,
			"budget": {"B": 100, "stage_pays": [100]},
			"plan": {
				"tier": tier,
				"stages": [{"kind": "visit", "place_id": w.p1, "window": 2, "rewards": [{"type": "linh_thach", "amount": 10}]}],
				"outcomes": [],
			},
			"outcomes": [],
		})
		var res: Array = svc.on_arrive_place(player, w.p1, 1250, 0)
		assert_eq(res.size(), 1, "%s completed" % tid)
		expected_ws += delta
		var wrow: Dictionary = Array(db.get_record("world", SectPolitics.WARS).get("wars", []))[0] as Dictionary
		assert_eq(int(wrow.ws), expected_ws, "%s (%s) shifted w_wars.ws by +%d to %d" % [tid, tier, delta, expected_ws])

	# War-quest bound to a different war_id must NOT fall back to an unrelated active war
	svc.put_quest({
		"id": "q_war_mismatch",
		"template_id": "qt_p3_war_banner_scouting",
		"name": "Wrong War",
		"tier": "errand",
		"offer_kind": "sect",
		"offerer_id": w.s1,
		"offerer_root_id": w.npc1,
		"offerer_sect_id": w.s1,
		"adversary_id": w.s2,
		"place_id": w.p1,
		"source_fact": {"id": "e_old_war", "data": {"war_id": "999"}},
		"state": "active",
		"stage": 1,
		"stages_done": 0,
		"seasons_spent": 0,
		"paid_total": 0,
		"paid_rewards": [],
		"skipped_stages": [],
		"defeat_holds": {},
		"defeat_opened": {},
		"player_id": player.id,
		"budget": {"B": 100, "stage_pays": [100]},
		"plan": {
			"tier": "errand",
			"stages": [{"kind": "visit", "place_id": w.p1, "window": 2, "rewards": [{"type": "linh_thach", "amount": 10}]}],
			"outcomes": [],
		},
		"outcomes": [],
	})
	svc.on_arrive_place(player, w.p1, 1250, 1)
	var wrow_after: Dictionary = Array(db.get_record("world", SectPolitics.WARS).get("wars", []))[0] as Dictionary
	assert_eq(int(wrow_after.ws), expected_ws, "mismatched war_id never falls back to unrelated active war")


func test_patrol_presence_field_vs_remote_and_grandfathered_contracts() -> void:
	var w: Dictionary = _make_quest_world()
	var svc: QuestService = w.svc
	var player: Character = w.player
	player.location_id = w.p1

	# 1. Field mission at p2 MUST reject when player is at p1, and succeed after travelling to p2.
	svc.put_quest({
		"id": "q_field", "template_id": "qt_errand_patrol_duty", "tier": "errand",
		"offer_kind": "sect", "offerer_id": w.s1, "offerer_root_id": w.npc1, "offerer_sect_id": w.s1,
		"place_id": w.p1, "state": "active", "stage": 1, "stages_done": 0, "seasons_spent": 0,
		"paid_total": 0, "paid_rewards": [], "skipped_stages": [], "defeat_holds": {}, "defeat_opened": {},
		"player_id": player.id, "budget": {"B": 50, "stage_pays": [50]},
		"plan": {"tier": "errand", "stages": [{"kind": "mission", "seasons": 1, "window": 2, "place_id": w.p2, "presence": "field"}]},
		"outcomes": [],
	})
	var bad_loc: Dictionary = svc.run_mission_stage(player, "q_field", 1250, 0)
	assert_false(bool(bad_loc.ok), "field mission rejected at wrong place")
	assert_eq(str(bad_loc.reason), "wrong_place", "wrong_place error returned")
	assert_eq(str(bad_loc.required_place_id), w.p2, "required_place_id names target place")

	player.location_id = w.p2
	var ok_field: Dictionary = svc.run_mission_stage(player, "q_field", 1250, 1)
	assert_true(bool(ok_field.ok) and bool(ok_field.stage_completed), "field mission succeeds at required target place")

	# 2. Remote mission at p1 succeeds even while player is at p2.
	svc.put_quest({
		"id": "q_remote", "template_id": "qt_errand_archive_copy", "tier": "errand",
		"offer_kind": "sect", "offerer_id": w.s1, "offerer_root_id": w.npc1, "offerer_sect_id": w.s1,
		"place_id": w.p1, "state": "active", "stage": 1, "stages_done": 0, "seasons_spent": 0,
		"paid_total": 0, "paid_rewards": [], "skipped_stages": [], "defeat_holds": {}, "defeat_opened": {},
		"player_id": player.id, "budget": {"B": 50, "stage_pays": [50]},
		"plan": {"tier": "errand", "stages": [{"kind": "mission", "seasons": 1, "window": 2, "place_id": w.p1, "presence": "remote"}]},
		"outcomes": [],
	})
	var ok_remote: Dictionary = svc.run_mission_stage(player, "q_remote", 1250, 2)
	assert_true(bool(ok_remote.ok) and bool(ok_remote.stage_completed), "remote mission succeeds from another place")

	# 3. Legacy grandfathered contract without `presence` succeeds from anywhere.
	svc.put_quest({
		"id": "q_legacy", "template_id": "qt_legacy", "tier": "errand",
		"offer_kind": "sect", "offerer_id": w.s1, "offerer_root_id": w.npc1, "offerer_sect_id": w.s1,
		"place_id": w.p1, "state": "active", "stage": 1, "stages_done": 0, "seasons_spent": 0,
		"paid_total": 0, "paid_rewards": [], "skipped_stages": [], "defeat_holds": {}, "defeat_opened": {},
		"player_id": player.id, "budget": {"B": 50, "stage_pays": [50]},
		"plan": {"tier": "errand", "stages": [{"kind": "mission", "seasons": 1, "window": 2, "place_id": w.p1}]},
		"outcomes": [],
	})
	var ok_legacy: Dictionary = svc.run_mission_stage(player, "q_legacy", 1250, 3)
	assert_true(bool(ok_legacy.ok) and bool(ok_legacy.stage_completed), "grandfathered mission without presence stays allowed")

	# 4. All mission stages in quest_templates.json carry valid presence and validate cleanly.
	var errs: Array = _QuestValidator.validate_templates(w.gd)
	assert_eq(errs, [], "quest_templates.json passes full QuestValidator")
	var tagged_count: int = 0
	var by_tid := {}
	for raw_t in _QuestRules.templates(w.gd):
		var td: Dictionary = raw_t as Dictionary
		by_tid[str(td.get("id", ""))] = td
		for raw_s in Array(td.get("stages", [])):
			if str((raw_s as Dictionary).get("kind", "")) == "mission":
				var pr: String = str((raw_s as Dictionary).get("presence", ""))
				assert_true(pr == "field" or pr == "remote", "mission stage has explicit field/remote presence")
				tagged_count += 1
	assert_eq(tagged_count, 133, "tagged all 133 authored mission stages")
	assert_eq(str(Array((by_tid["qt_errand_steward_escort"] as Dictionary).stages)[0].presence), "field", "steward escort re-tagged to field")
	assert_eq(str(Array((by_tid["qt_a7_64"] as Dictionary).stages)[3].presence), "field", "qt_a7_64 ceremony guard re-tagged to field")
	assert_eq(str(Array((by_tid["qt_a7_118"] as Dictionary).stages)[2].presence), "field", "qt_a7_118 envoy escort re-tagged to field")
	assert_eq(str(Array((by_tid["qt_a7_126"] as Dictionary).stages)[2].presence), "field", "qt_a7_126 tomb sealing re-tagged to field")
	assert_eq(str(Array((by_tid["qt_a7_130"] as Dictionary).stages)[3].presence), "field", "qt_a7_130 vault sealing re-tagged to field")


func test_quest_travel_aware_remaining_seasons_and_inaccessible_distinction() -> void:
	var w: Dictionary = _make_quest_world()
	var player: Character = w.player
	player.location_id = w.p1

	# Quest: Stage 1 is a 3-season field mission at p2 with 1 season already done (2 left),
	# Stage 2 is a 1-season remote mission at p1 (0 travel!),
	# Stage 3 is a deliver at p1 (requires travelling back from p2 -> p1 = 1.5s + 1s stage work).
	var q := {
		"id": "q_slack",
		"place_id": w.p1,
		"stage": 1,
		"deadline_season": 20,
		"plan": {
			"stages": [
				{"kind": "mission", "seasons": 3, "seasons_done": 1, "place_id": w.p2, "presence": "field"},
				{"kind": "mission", "seasons": 1, "place_id": w.p1, "presence": "remote"},
				{"kind": "deliver", "seasons": 1, "place_id": w.p1},
			]
		},
	}
	var est: Dictionary = _QuestRules.estimate_remaining_seasons(w.db, player, q, Callable(), w.gd, {}, 10)
	assert_true(bool(est.reachable), "all stops reachable")
	assert_false(bool(est.has_inaccessible), "no inaccessible stops")
	assert_eq(int(est.stage_seasons), 4, "stage work: (3 - 1) + 1 + 1 = 4 seasons")
	assert_near(float(est.travel_seasons), 3.0, 0.001, "travel: p1->p2 (1.5) + p2->p1 (1.5) = 3.0s (remote mission skipped)")
	assert_eq(int(est.total_seasons), 7, "total = 4 work + 3 travel = 7 seasons")
	assert_eq(int(est.slack_seasons), 3, "deadline_season 20 - now 10 - total 7 = +3 slack")
	assert_true(bool(est.can_meet_deadline), "can meet deadline")

	# Same-place 0-season leg vs inaccessible stop distinction.
	var q_local := {
		"id": "q_local", "place_id": w.p1, "stage": 1, "deadline_season": 15,
		"plan": {"stages": [{"kind": "visit", "place_id": w.p1}]},
	}
	var est_local: Dictionary = _QuestRules.estimate_remaining_seasons(w.db, player, q_local, Callable(), w.gd, {}, 10)
	assert_true(bool(est_local.reachable), "same-place visit is reachable")
	assert_near(float(est_local.travel_seasons), 0.0, 0.001, "same-place leg is 0.0 travel seasons")

	var q_blocked := {
		"id": "q_blocked", "place_id": w.p1, "stage": 1, "deadline_season": 30,
		"plan": {"stages": [{"kind": "visit", "place_id": w.p3}]},
	}
	var est_blocked: Dictionary = _QuestRules.estimate_remaining_seasons(w.db, player, q_blocked, Callable(), w.gd, {}, 10)
	assert_false(bool(est_blocked.reachable), "disconnected stop p3 marked reachable=false (not 0-season leg)")
	assert_true(bool(est_blocked.has_inaccessible), "has_inaccessible true")
	assert_eq(Array(est_blocked.inaccessible_stops).size(), 1, "1 inaccessible stop reported")
	assert_false(bool(est_blocked.can_meet_deadline), "inaccessible quest cannot meet deadline")


func test_offers_per_season_raised_and_board_major_rumor_lead() -> void:
	var w: Dictionary = _make_quest_world()
	var cfg: Dictionary = _QuestRules.config(w.gd)
	assert_eq(int(cfg.get("offers_per_season", 0)), 3, "offers_per_season raised from 1 to 3")
	assert_eq(int(cfg.get("board_major_rumor_leads_max", 0)), 1, "board_major_rumor_leads_max configured to 1")

	var svc: QuestService = w.svc
	var leads: Array = svc.board_rumor_leads(w.p1, w.player, null, 777, 1, true)
	assert_eq(leads.size(), 1, "board surfaces up to 1 regional major rumor lead")
	var lead: Dictionary = leads[0] as Dictionary
	assert_eq(str(lead.get("tier", "")), "major", "rumor lead points to major tier quest")
	assert_true(str(lead.get("contact_npc_id", "")) != "", "rumor lead names a living regional contact")
	assert_true(str(lead.get("contact_place_id", "")) != "", "rumor lead names contact location")
	assert_eq(int(lead.get("expires_season", -1)), 5, "major rumor lead expires_season == posted_season + 4")
	var tname: String = str(lead.get("template_name", ""))
	assert_false(tname.contains("{") or tname.contains("}"), "major rumor lead binds all display placeholders: %s" % tname)
	# Lead persists until expires_season and rotates once expired
	var leads_s2: Array = svc.board_rumor_leads(w.p1, w.player, null, 777, 2, true)
	assert_eq(str((leads_s2[0] as Dictionary).get("id", "")), str(lead.get("id", "")), "lead persists before expires_season")
	var leads_s5: Array = svc.board_rumor_leads(w.p1, w.player, null, 777, 5, true)
	assert_eq(leads_s5.size(), 1, "expired lead replaced on refresh")
	assert_eq(int((leads_s5[0] as Dictionary).get("posted_season", -1)), 5, "replacement lead stamped with new season")
