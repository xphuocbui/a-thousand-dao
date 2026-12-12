extends DaoTestSuite
## Phase 3 FP-72 & FP-74 Verification Suite:
## - FP-72a: 8 war-front quest templates (`qt_p3_war_*`), war-only eligibility, peacetime non-interference.
## - FP-72b: Elder/Master diplomacy actions (`rally_war_banner`, `propose_truce`, `send_pact_envoy`) via
##           `SectPolitics` -> `GameSession.sect_diplomacy_action` -> `GameQuery.sect().diplomacy.actions`.
## - FP-74 + FP-73 hook wiring: 14 prelude hooks (`ev_hook_p3_prelude_*`), 24 high-realm templates
##           (`ev_p3_high_realm_*`), and `ev_hook_pinnacle_hoa_than_110` Ascension choice.

const _WAR_QUEST_IDS := [
	"qt_p3_war_vanguard_skirmish",
	"qt_p3_war_supply_interception",
	"qt_p3_war_formation_sabotage",
	"qt_p3_war_banner_scouting",
	"qt_p3_war_wounded_rescue",
	"qt_p3_war_stone_requisition",
	"qt_p3_war_champion_duel",
	"qt_p3_war_fortress_array",
]


func test_fp72_war_quests_and_elder_diplomacy_actions() -> void:
	var gd: GameData = game_data()
	var tpls: Array = Array(gd.file("quest_templates").get("templates", []))
	var by_id: Dictionary = {}
	for raw in tpls:
		if raw is Dictionary:
			by_id[str((raw as Dictionary).get("id", ""))] = raw
	for qid in _WAR_QUEST_IDS:
		assert_true(by_id.has(qid), "quest_templates.json contains %s" % qid)
		assert_true(bool(Dictionary(by_id[qid]).get("requires_sect_war", false)), "%s requires_sect_war == true" % qid)

	var llm := LlmService.new(gd, func(_k): return "", "")
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), null, Achievements.new(gd, AchievementStore.new("")))
	s.new_game(7272, {"name": "Chiến Tướng", "origin": "tan_tu", "mode": "roll"})

	var great_sects: Array = []
	for srec in s.db.all("sects"):
		if str((srec as Dictionary).get("status", "active")) == "active" and str((srec as Dictionary).get("kind", "")) == "great":
			great_sects.append(srec)
	assert_true(great_sects.size() >= 2, "at least 2 active great sects in seeded world")
	var my_sect: Dictionary = great_sects[0] as Dictionary
	var foe_sect: Dictionary = great_sects[1] as Dictionary
	var my_sid: String = str(my_sect.id)
	var foe_sid: String = str(foe_sect.id)

	s.player.sect_id = my_sid
	s.player.sect_rank = "truong_lao"
	s.player.linh_thach = 5000
	s.player.realm_index = 2
	s.sync_player()
	var sm := SectMembers.new(gd, s.db)
	var mrec: Dictionary = sm.record(my_sid, s.player.id)
	mrec["contribution"] = 2000
	s.db.put(SectMembers.TABLE, mrec)

	# Peacetime: ensure no active wars for my_sect
	s.db.put("world", {"id": SectPolitics.WARS, "wars": []})
	var rel_my: Dictionary = Dictionary(my_sect.get("relation", {})).duplicate(true)
	var rel_foe: Dictionary = Dictionary(foe_sect.get("relation", {})).duplicate(true)
	rel_my[foe_sid] = "peace"
	rel_foe[my_sid] = "peace"
	my_sect["relation"] = rel_my
	foe_sect["relation"] = rel_foe
	s.db.put("sects", my_sect)
	s.db.put("sects", foe_sect)
	assert_false(s.is_player_sect_at_war(), "peacetime: player sect is not at war")
	assert_true(s.eligible_war_quest_templates().is_empty(), "peacetime: no war-front templates eligible")

	var pact_res: Dictionary = s.sect_diplomacy_action({"action": "send_pact_envoy", "target_sect_id": foe_sid})
	assert_true(bool(pact_res.get("ok", false)), "Elder can send_pact_envoy at peace: %s" % str(pact_res))

	# Wartime: open a canonical SectPolitics war between my_sect and foe_sect
	rel_my[foe_sid] = "war"
	rel_foe[my_sid] = "war"
	my_sect["relation"] = rel_my
	foe_sect["relation"] = rel_foe
	s.db.put("sects", my_sect)
	s.db.put("sects", foe_sect)
	s.db.put("world", {
		"id": SectPolitics.WARS,
		"wars": [{
			"id": "w_fp72_test",
			"a": my_sid,
			"d": foe_sid,
			"ws": 12,
			"w_a": 10.0,
			"w_d": 35.0,
			"goal": {"kind": "border", "name": "Border Clash", "threshold": 30},
		}],
	})
	assert_true(s.is_player_sect_at_war(), "wartime: player sect is at war")
	assert_true(s.eligible_war_quest_templates().size() > 0, "wartime: war-front templates become eligible")

	var sect_view: Dictionary = GameQuery.sect(s)
	var diplo: Dictionary = Dictionary(sect_view.get("diplomacy", {}))
	assert_true(Array(diplo.get("actions", [])).size() > 0, "GameQuery.sect().diplomacy.actions populated")

	var rally_res: Dictionary = s.sect_diplomacy_action({"action": "rally_war_banner", "target_sect_id": foe_sid})
	assert_true(bool(rally_res.get("ok", false)), "Elder can rally_war_banner during war: %s" % str(rally_res))
	assert_eq(int(rally_res.get("contribution_gain", 0)), 40, "rally_war_banner awards 40 contribution (4:1 stone economy)")

	# Cooldown prevents immediate second rally in same season
	var rally_dup: Dictionary = s.sect_diplomacy_action({"action": "rally_war_banner", "target_sect_id": foe_sid})
	assert_false(bool(rally_dup.get("ok", false)), "rally_war_banner enforces seasonal cooldown")

	var truce_res: Dictionary = s.sect_diplomacy_action({"action": "propose_truce", "target_sect_id": foe_sid})
	assert_true(bool(truce_res.get("ok", false)), "Elder can propose_truce during war: %s" % str(truce_res))
	s.shutdown()


func test_fp72_peacetime_blocks_war_templates_quota_and_rally_guards() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd, func(_k): return "", "")
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), null, Achievements.new(gd, AchievementStore.new("")))
	s.new_game(7273, {"name": "Kiểm Chiến", "origin": "tan_tu", "mode": "roll"})

	var great_sects: Array = []
	for srec in s.db.all("sects"):
		if str((srec as Dictionary).get("status", "active")) == "active" and str((srec as Dictionary).get("kind", "")) == "great":
			great_sects.append(srec)
	assert_true(great_sects.size() >= 2, "at least 2 active great sects")
	var my_sect: Dictionary = great_sects[0] as Dictionary
	var foe_sect: Dictionary = great_sects[1] as Dictionary
	var my_sid: String = str(my_sect.id)
	var foe_sid: String = str(foe_sect.id)
	var hq_place_id: String = str(my_sect.get("hq_place_id", ""))
	assert_true(hq_place_id != "" and s.db.has_record("places", hq_place_id), "my_sect has valid hq_place_id")

	s.player.sect_id = my_sid
	s.player.sect_rank = "truong_lao"
	s.player.linh_thach = 5000
	s.player.realm_index = 2
	# Move player away from HQ to verify offer_sect_war_quest defaults to HQ place
	for pl in s.db.all("places"):
		var pid: String = str((pl as Dictionary).get("id", ""))
		if pid != "" and pid != hq_place_id:
			s.player.location_id = pid
			break
	s.sync_player()

	# 1. Peacetime truce/pact fact (classified as fact_kind == "war") must NEVER match requires_sect_war templates
	s.db.put("world", {"id": SectPolitics.WARS, "wars": []})
	var rel_my: Dictionary = Dictionary(my_sect.get("relation", {})).duplicate(true)
	var rel_foe: Dictionary = Dictionary(foe_sect.get("relation", {})).duplicate(true)
	rel_my[foe_sid] = "peace"
	rel_foe[my_sid] = "peace"
	my_sect["relation"] = rel_my
	foe_sect["relation"] = rel_foe
	s.db.put("sects", my_sect)
	s.db.put("sects", foe_sect)

	var war_only_tpls: Array = []
	for raw_t in Array(gd.file("quest_templates").get("templates", [])):
		if raw_t is Dictionary and bool((raw_t as Dictionary).get("requires_sect_war", false)):
			war_only_tpls.append(raw_t)
	assert_eq(war_only_tpls.size(), 8, "8 war-front templates loaded")
	var truce_fact := {
		"id": "ev_peacetime_truce_fact",
		"type": "truce",
		"year": s.year,
		"season": s.season,
		"people": [],
		"sects": [my_sid, foe_sid],
		"places": [hq_place_id],
		"data": {"sect_id": my_sid, "adversary_id": foe_sid},
	}
	var peace_offer: Dictionary = s.quests.offer_from_sect(
		s.player, s.sheet(), my_sid, hq_place_id, s.seed_value, s.season_index(),
		{"templates": war_only_tpls, "source_fact": truce_fact}
	)
	assert_false(bool(peace_offer.get("ok", false)), "peacetime truce/pact fact must never generate qt_p3_war_*")
	assert_eq(str(peace_offer.get("reason", "")), "no_matching_template", "war templates skipped in peacetime")

	# 2. Wartime auto-offer: does NOT consume offers_per_season quota, uses HQ place & stable per-war fact_id
	rel_my[foe_sid] = "war"
	rel_foe[my_sid] = "war"
	my_sect["relation"] = rel_my
	foe_sect["relation"] = rel_foe
	s.db.put("sects", my_sect)
	s.db.put("sects", foe_sect)
	s.db.put("world", {
		"id": SectPolitics.WARS,
		"wars": [{
			"id": "w_fp72_quota_test",
			"a": my_sid,
			"d": foe_sid,
			"ws": 26,
			"w_a": 10.0,
			"w_d": 35.0,
			"goal": {"kind": "border", "name": "Border Clash", "threshold": 30},
		}],
	})

	var s_idx: int = s.season_index()
	var skey: String = "%s|%d" % [s.player.id, s_idx]
	var used_before: int = int(Dictionary(s.quests._meta().get("season_offers", {})).get(skey, 0))
	var war_offer: Dictionary = s.offer_sect_war_quest()
	assert_true(bool(war_offer.get("ok", false)), "wartime offer_sect_war_quest succeeds: %s" % str(war_offer))
	var q: Dictionary = Dictionary(war_offer.get("quest", {}))
	assert_eq(str(q.get("place_id", "")), hq_place_id, "war quest defaults to sect HQ place_id")
	assert_eq(
		str(q.get("source_fact_id", "")),
		"war_front_w_fp72_quota_test_s%d" % s_idx,
		"war quest uses season-suffixed per-war source_fact.id"
	)
	var used_after: int = int(Dictionary(s.quests._meta().get("season_offers", {})).get(skey, 0))
	assert_eq(used_after, used_before, "war quest auto-offer does not burn offers_per_season quota")

	# Duplicate simultaneous war-front offer for the same war is suppressed while one is offered
	var dup_active: Dictionary = s.offer_sect_war_quest()
	assert_false(bool(dup_active.get("ok", false)), "duplicate simultaneous war quest offer is blocked")
	assert_eq(str(dup_active.get("reason", "")), "war_quest_already_active", "duplicate offer reports war_quest_already_active")

	# Declining enforces the 2-season re-offer cooldown for the war key
	var dec_res: Dictionary = s.quests.decline(str(q.get("id", "")), s_idx, s.year)
	assert_true(bool(dec_res.get("ok", false)), "declining offered war quest succeeds")
	var reoffer_res: Dictionary = s.offer_sect_war_quest()
	assert_false(bool(reoffer_res.get("ok", false)), "declined war quest respects 2-season re-offer cooldown")
	assert_eq(str(reoffer_res.get("reason", "")), "war_quest_cooldown", "declined re-offer reports war_quest_cooldown")

	# After 2 seasons, a new war-front quest can be offered, completed, and another offered 2 seasons later in the same war
	s.season += 2
	if s.season >= 4:
		s.year += int(s.season / 4)
		s.season = s.season % 4
	var war_offer_2: Dictionary = s.offer_sect_war_quest()
	assert_true(bool(war_offer_2.get("ok", false)), "second war quest offered after cooldown: %s" % str(war_offer_2))
	var q2: Dictionary = Dictionary(war_offer_2.get("quest", {}))
	var end_res: Dictionary = s.quests._end_quest(s.player, q2, "completed", s.year, s.season_index(), {})
	assert_true(bool(end_res.get("ok", false)), "completing second war quest succeeds")
	var immediate_after_complete: Dictionary = s.offer_sect_war_quest()
	assert_false(bool(immediate_after_complete.get("ok", false)), "completed war quest enforces 2-season cooldown")
	s.season += 2
	if s.season >= 4:
		s.year += int(s.season / 4)
		s.season = s.season % 4
	var war_offer_3: Dictionary = s.offer_sect_war_quest()
	assert_true(
		bool(war_offer_3.get("ok", false)),
		"a subsequent war-front quest can still be offered during the same war after completing one: %s" % str(war_offer_3)
	)

	# 3. rally_war_banner clamps warscore to [-threshold, threshold] and rejects inactive opponent
	var rally_clamp: Dictionary = s.sect_diplomacy_action({"action": "rally_war_banner", "target_sect_id": foe_sid})
	assert_true(bool(rally_clamp.get("ok", false)), "rally_war_banner succeeds near threshold")
	assert_eq(int(rally_clamp.get("warscore", 0)), 30, "rally_war_banner clamps warscore at +threshold (30)")

	# Mark opponent collapsed and clear cooldown to verify inactive opponent guard
	my_sect = s.db.get_record("sects", my_sid)
	my_sect["diplo_cd"] = {}
	s.db.put("sects", my_sect)
	foe_sect = s.db.get_record("sects", foe_sid)
	foe_sect["status"] = "collapsed"
	s.db.put("sects", foe_sect)
	var rally_dead: Dictionary = s.sect_diplomacy_action({"action": "rally_war_banner", "target_sect_id": foe_sid})
	assert_false(bool(rally_dead.get("ok", false)), "rally_war_banner rejects collapsed opponent sect")
	s.shutdown()


func test_fp74_prelude_hooks_high_realm_pulses_and_pinnacle_ascension_hook() -> void:
	var gd: GameData = game_data()
	var eh_file: Dictionary = gd.file("events_hooks")
	var hooks: Array = Array(eh_file.get("templates", []))
	var prelude_n: int = 0
	var pinnacle_ev: Dictionary = {}
	for raw in hooks:
		if not (raw is Dictionary):
			continue
		var h: Dictionary = raw as Dictionary
		var hid: String = str(h.get("id", ""))
		if hid.begins_with("ev_hook_p3_prelude_"):
			prelude_n += 1
		if hid == "ev_hook_pinnacle_hoa_than_110":
			pinnacle_ev = h
	assert_eq(prelude_n, 14, "14 FP-74a world-flag prelude hooks authored")
	assert_false(pinnacle_ev.is_empty(), "ev_hook_pinnacle_hoa_than_110 exists")
	var p_choices: Array = Array(pinnacle_ev.get("choices", []))
	var asc_idx: int = -1
	for ci in p_choices.size():
		for fx in Array(Dictionary((p_choices[ci] as Dictionary).get("success", {})).get("effects", [])):
			if str((fx as Dictionary).get("type", "")) == "ascend_upper_realm":
				asc_idx = ci
	assert_eq(asc_idx, p_choices.size() - 1, "ev_hook_pinnacle_hoa_than_110 places ascend_upper_realm at the last choice index")

	var tpls: Array = Array(gd.file("events_templates").get("templates", []))
	var hr_counts := {2: 0, 3: 0, 4: 0}
	for raw_t in tpls:
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		if str(td.get("id", "")).begins_with("ev_p3_high_realm_"):
			var rmin: int = int(td.get("requires_realm_min", -1))
			if hr_counts.has(rmin):
				hr_counts[rmin] = int(hr_counts[rmin]) + 1
	assert_eq(int(hr_counts[2]), 8, "8 Kết Đan high-realm pulse events")
	assert_eq(int(hr_counts[3]), 8, "8 Nguyên Anh high-realm pulse events")
	assert_eq(int(hr_counts[4]), 8, "8 Hóa Thần high-realm pulse events")
