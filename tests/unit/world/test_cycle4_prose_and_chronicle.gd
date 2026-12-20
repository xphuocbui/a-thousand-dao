extends DaoTestSuite
## Cycle 4 Lane C4-C Verification Suite:
## 1) Dynamic Vietnamese ruin/abode/remnant place-name EN localization (zero "Phế động phủ của ..." leaks; VI untouched).
## 2) Clean punctuation (`, ` or `— `) before `{cause}` across all `*_caused` EN/VI grammars (zero run-on participial joins).
## 3) Zero double-sky / double-holy-peak collisions + bereavement coda strictly gated off tribulation survival & breakthroughs
##    with 100% EN<->VI locale-invariant index parity.
## 4) Rich varied literary EN/VI ProseComposer routing for `sect_war`, `tick_duel_kill`, and `sect_succession`
##    with 1:1 EN<->VI bank parity.
## 5) Tier-1 demotion & Top-50 continental headline exclusion of low-tier peaceful deaths and routine `tie_end`,
##    preserving decade-spread representation and >= 8 Continental Macro headlines per 50.
## 6) High-conflict `cataclysmic_chaos` corpus H_stem >= 0.86 in both EN and VI + soak EN-leak scanner whitelist accuracy.

const _Soak := preload("res://tools/qa/phase4_gate2_soak.gd")


func _loc_en() -> Loc:
	return TestFixtures.test_loc("en", game_data())


func _loc_vi() -> Loc:
	return TestFixtures.test_loc("vi", game_data())


func _contains_any_ci(text: String, needles: Array[String]) -> bool:
	var low: String = text.to_lower()
	for n in needles:
		if low.contains(n.to_lower()):
			return true
	return false


func test_dynamic_ruin_abode_place_names_localized_in_en_and_preserved_in_vi() -> void:
	var cases := [
		["Phế động phủ của Trịnh Hồng Tiên", "Ruined Abode of Trịnh Hồng Tiên"],
		["Động phủ của Lâm Thanh Hư", "Cave Abode of Lâm Thanh Hư"],
		["Động phủ ở Bắc Cương", "Cave Abode in Bắc Cương"],
		["Di tích Huyền Minh Tông", "Ruins of Huyền Minh Tông"],
		["Phế tích Thanh Vân", "Ruins of Thanh Vân"],
		["Di chỉ Lạc Hà Cựu Tông", "Ruins of Lạc Hà Cựu Tông"],
		["Cố địa Thái Hư", "Former Grounds of Thái Hư"],
		["Bí cảnh Cửu U", "Secret Realm of Cửu U"],
		["Bí cảnh ở Nam Hải", "Secret Realm in Nam Hải"],
		["Phúc địa Đông Lâm", "Blessed Land of Đông Lâm"],
		["Thanh Hà Trấn", "Thanh Hà Trấn"],
	]
	for pair in cases:
		var vi_in: String = str(pair[0])
		var en_exp: String = str(pair[1])
		assert_eq(
			ProseComposer.localize_dynamic_place_name(vi_in, true),
			en_exp,
			"EN dynamic place translation for '%s'" % vi_in
		)
		assert_eq(
			ProseComposer.localize_dynamic_place_name(vi_in, false),
			vi_in,
			"VI locale must preserve '%s' verbatim" % vi_in
		)

	# End-to-end ProseComposer, QueryChronicle, and GameQuery checks on "Phế động phủ của Trịnh Hồng Tiên".
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var slots := {
		"actor": "Mạc Vũ Hiên",
		"target": "Công Tôn Nga",
		"place": "Phế động phủ của Trịnh Hồng Tiên",
		"outcome": "victory",
	}
	var en_line: String = ProseComposer.compose_for_locale(loc_en, "coloc_duel", slots, "c4_ruin_place_1", "en")
	var vi_line: String = ProseComposer.compose_for_locale(loc_vi, "coloc_duel", slots, "c4_ruin_place_1", "vi")
	assert_true(en_line.contains("Ruined Abode of Trịnh Hồng Tiên"), "EN composed prose translates dynamic ruin abode: %s" % en_line)
	assert_false(en_line.contains("Phế động phủ"), "EN composed prose has zero 'Phế động phủ' leak: %s" % en_line)
	assert_true(vi_line.contains("Phế động phủ của Trịnh Hồng Tiên"), "VI composed prose preserves dynamic ruin abode: %s" % vi_line)

	# Inline replacement inside pre-rendered EN text and GameQuery.known_places / world_headlines.
	var inline_en: String = ProseComposer.localize_inline_vi_places_en(
		"An ancient battle shook Phế động phủ của Trịnh Hồng Tiên and Bí cảnh Cửu U."
	)
	assert_true(inline_en.contains("Ruined Abode of Trịnh Hồng Tiên"), "inline EN translates ruin abode: %s" % inline_en)
	assert_true(inline_en.contains("Secret Realm of Cửu U"), "inline EN translates secret realm: %s" % inline_en)
	assert_false(inline_en.contains("Phế động phủ") or inline_en.contains("Bí cảnh"), "inline EN has zero VI prefixes: %s" % inline_en)

	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1380
	s.season = 1
	s.db.put("places", {
		"id": "l_ruin_1",
		"name": "Phế động phủ của Trịnh Hồng Tiên",
		"tile": [4, 4],
		"region_id": "r_1",
		"qi": {"land_density": 1.4},
		"hidden": false,
	})
	s.db.put("regions", {"id": "r_1", "name": "Bắc Cương", "continent_id": 0})
	s.db.put("people", {"id": "p_a", "name": "Hàn Lập", "alive": true, "realm_index": 3, "stage": 1, "location_id": "l_ruin_1"})
	s.db.log_event(
		1378, 2, "ruin_formed", "", ["p_a"], ["l_ruin_1"], [],
		{"news": true, "prose": {"comp_id": "ruin_formed", "slots": {"kind": "mega_battle", "place_id": "l_ruin_1", "actor_id": "p_a"}}}
	)
	var hl_en: Dictionary = GameQuery.world_headlines(s, {"limit": 10, "loc": loc_en, "locale": "en"})
	var hl_vi: Dictionary = GameQuery.world_headlines(s, {"limit": 10, "loc": loc_vi, "locale": "vi"})
	var txt_en: String = str((Array(hl_en.get("items", []))[0] as Dictionary).get("text", ""))
	var txt_vi: String = str((Array(hl_vi.get("items", []))[0] as Dictionary).get("text", ""))
	assert_true(txt_en.contains("Ruined Abode of Trịnh Hồng Tiên"), "world_headlines EN localizes dynamic ruin place: %s" % txt_en)
	assert_false(txt_en.contains("Phế động phủ"), "world_headlines EN has zero raw VI ruin prefix: %s" % txt_en)
	assert_true(txt_vi.contains("Phế động phủ của Trịnh Hồng Tiên"), "world_headlines VI keeps VI ruin place: %s" % txt_vi)

	GameQuery.register_l10n_provider(loc_en)
	var kp_en: Array = GameQuery.known_places(s)
	assert_eq(str((kp_en[0] as Dictionary).get("name", "")), "Ruined Abode of Trịnh Hồng Tiên", "GameQuery.known_places localizes dynamic ruin place in EN")
	GameQuery.register_l10n_provider(loc_vi)
	var kp_vi: Array = GameQuery.known_places(s)
	assert_eq(str((kp_vi[0] as Dictionary).get("name", "")), "Phế động phủ của Trịnh Hồng Tiên", "GameQuery.known_places preserves dynamic ruin place in VI")


func test_caused_grammars_have_clean_punctuation_before_cause() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var en_grammars: Dictionary = (loc_en.load_overlay_document("prose_composer", "en")["records"] as Dictionary)["grammars"] as Dictionary
	var vi_grammars: Dictionary = (loc_vi.load_overlay_document("prose_composer", "vi")["records"] as Dictionary)["grammars"] as Dictionary

	for gk in ["base_caused", "with_place_caused", "with_sect_caused"]:
		var en_arr: Array = en_grammars[gk] as Array
		var vi_arr: Array = vi_grammars[gk] as Array
		assert_eq(en_arr.size(), vi_arr.size(), "%s EN/VI grammar count must match" % gk)
		for tpl_v in en_arr:
			var tpl: String = str(tpl_v)
			assert_true(
				tpl.contains(", {cause}") or tpl.contains("— {cause}"),
				"EN %s must punctuate before {cause}: %s" % [gk, tpl]
			)
		for tpl_vi_v in vi_arr:
			var tpl_vi: String = str(tpl_vi_v)
			assert_true(
				tpl_vi.contains(", {cause}") or tpl_vi.contains("— {cause}"),
				"VI %s must punctuate before {cause}: %s" % [gk, tpl_vi]
			)

	# Verify rendered caused duel prose around "Xu Trụ Phong" never produces run-on "...Xu Trụ Phong contesting..."
	for i in 40:
		var en_d: String = ProseComposer.compose_for_locale(
			loc_en,
			"coloc_duel",
			{
				"actor": "Lâm Thanh Hư",
				"target": "Trần Mặc Vân",
				"place": "Xu Trụ Phong",
				"outcome": "victory",
				"rival_reason": "sect_standing",
			},
			"c4_cause_punct_%d" % i,
			"en"
		)
		assert_false(
			en_d.contains("Xu Trụ Phong contesting") or en_d.contains("Xu Trụ Phong vying") or en_d.contains("Xu Trụ Phong fighting"),
			"EN caused headline must not join place + participial cause without punctuation: %s" % en_d
		)


func test_no_double_sky_overlap_no_bereavement_on_tribulation_survival_and_locale_parity() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# 1. Zero double-sky / double-holy-peak collisions across 80 holy_pilgrimage seeds + 100% EN<->VI index parity.
	for i in 80:
		var sl_hp := {
			"actor": "Tô Hàn Nguyệt",
			"place": "Thiên Xu Tông",
			"kind": "pilgrimage_holy_peak",
			"outcome": "holy_pilgrimage",
			"trait_tag": "calm",
		}
		var eid_hp: String = "c4_holy_peak_%03d" % i
		var en_m: Dictionary = ProseComposer.compose_debug_indices(loc_en, "milestone_outcome", sl_hp, eid_hp, "en")
		var vi_m: Dictionary = ProseComposer.compose_debug_indices(loc_vi, "milestone_outcome", sl_hp, eid_hp, "vi")
		var en_txt: String = str(en_m.get("text", ""))
		var vi_txt: String = str(vi_m.get("text", ""))
		assert_eq(int(en_m.get("echo_try", -1)), int(vi_m.get("echo_try", -2)), "EN/VI echo_try parity on %s" % eid_hp)
		assert_eq(bool(en_m.get("use_place_wrap", false)), bool(vi_m.get("use_place_wrap", false)), "EN/VI place_wrap parity on %s" % eid_hp)
		assert_false(en_txt.to_lower().contains("beneath the skies of"), "EN must not append 'beneath the skies of' onto holy peak: %s" % en_txt)
		assert_true(en_txt.to_lower().count("skies") <= 1, "EN must never repeat 'skies': %s" % en_txt)
		assert_true(vi_txt.to_lower().count("bầu trời") + vi_txt.to_lower().count("vòm trời") <= 1, "VI must never repeat sky phrase: %s" % vi_txt)

	# 2. Zero bereavement/mourning/grief coda on tribulation_scar, realm_breakthrough, and seclusion_insight!
	var grief_words_en: Array[String] = [
		"mourning", "unspoken grief", "solemn grief", "quiet grief", "shadow of mourning",
		"vacant seat", "tragic fate", "funerary", "bitter loss", "bitter remembrance",
	]
	var grief_words_vi: Array[String] = [
		"tang thương", "nỗi bi thương", "bóng tang", "chỗ ngồi trống vắng", "mất mát cay đắng",
		"kết cục bi thảm", "nỗi mất mát khôn nguôi",
	]
	for mk in ["tribulation_scar", "realm_breakthrough", "seclusion_insight"]:
		for i in 60:
			var sl_t := {
				"actor": "Thẩm Thanh Thu",
				"place": "Vân Tiêu Phong",
				"mem_kind": mk,
				"realm": "ket_dan",
			}
			var eid_t: String = "c4_trib_%s_%03d" % [mk, i]
			var en_m2: Dictionary = ProseComposer.compose_debug_indices(loc_en, "memory_entry", sl_t, eid_t, "en")
			var vi_m2: Dictionary = ProseComposer.compose_debug_indices(loc_vi, "memory_entry", sl_t, eid_t, "vi")
			assert_eq(int(en_m2.get("echo_try", -1)), int(vi_m2.get("echo_try", -2)), "EN/VI echo_try parity on %s" % eid_t)
			assert_eq(str(en_m2.get("mood_cat", "")), str(vi_m2.get("mood_cat", "")), "EN/VI mood_cat parity on %s" % eid_t)
			assert_false(str(en_m2.get("mood_cat", "")) == "somber", "%s must never get somber/bereavement mood" % mk)
			var en_s: String = str(en_m2.get("text", ""))
			var vi_s: String = str(vi_m2.get("text", ""))
			assert_false(_contains_any_ci(en_s, grief_words_en), "%s EN leaked bereavement coda: %s" % [mk, en_s])
			assert_false(_contains_any_ci(vi_s, grief_words_vi), "%s VI leaked bereavement coda: %s" % [mk, vi_s])

	# 3. Actual bereavement memory DOES still receive somber mood!
	var ber_m: Dictionary = ProseComposer.compose_debug_indices(
		loc_en, "memory_entry", {"actor": "Thẩm Thanh Thu", "target": "Lạc Băng Hà", "mem_kind": "bereavement"}, "c4_real_bereav", "en"
	)
	assert_eq(str(ber_m.get("mood_cat", "")), "somber", "genuine bereavement memory keeps somber mood")


func test_upgraded_sect_war_tick_duel_kill_and_sect_succession_prose() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1390
	s.season = 2
	s.db.put("places", {"id": "l_1", "name": "Thanh Hà Trấn"})
	s.db.put("sects", {"id": "s_1", "name": "Thiên Xu Tông", "kind": "great"})
	s.db.put("sects", {"id": "s_2", "name": "Lạc Hà Tông", "kind": "great"})
	s.db.put("people", {"id": "p_1", "name": "Hàn Lập", "alive": true, "realm_index": 3})
	s.db.put("people", {"id": "p_2", "name": "Lệ Phi Vũ", "alive": false, "realm_index": 2})

	# 1. Regular `sect_war` events (not just compact_enforce) produce varied rich EN & VI prose!
	var war_en_set := {}
	var war_vi_set := {}
	var goal_kinds := ["region", "vendetta", "hegemony", "relic", "compact_enforce"]
	for i in goal_kinds.size():
		var ev_w := {
			"id": "e_c4_war_%d" % i,
			"year": 1360 + i * 5,
			"season": i % 4,
			"type": "sect_war",
			"text": "Thiên Xu Tông tuyên chiến với Lạc Hà Tông.",
			"data": {
				"goal": {"kind": goal_kinds[i], "name": "Lạc Hà Tông"},
				"text_key": "history.sect_war_declared",
				"text_params": {"s1": "Thiên Xu Tông", "s2": "Lạc Hà Tông", "goal": "Lạc Hà Tông"},
			},
		}
		var en_w: String = QueryChronicle._render_event_display_text(s.db, ev_w, {"loc": loc_en, "locale": "en"}, "en", true)
		var vi_w: String = QueryChronicle._render_event_display_text(s.db, ev_w, {"loc": loc_vi, "locale": "vi"}, "vi", false)
		assert_true(en_w.contains("Thiên Xu Tông") and en_w.contains("Lạc Hà Tông"), "EN sect_war names both sects: %s" % en_w)
		assert_true(vi_w.contains("Thiên Xu Tông") and vi_w.contains("Lạc Hà Tông"), "VI sect_war names both sects: %s" % vi_w)
		assert_true(en_w.length() >= 45, "EN sect_war is upgraded literary prose, not bare stub: %s" % en_w)
		assert_true(vi_w.length() >= 45, "VI sect_war is upgraded literary prose, not bare stub: %s" % vi_w)
		war_en_set[en_w] = true
		war_vi_set[vi_w] = true
	assert_eq(war_en_set.size(), goal_kinds.size(), "all 5 sect_war goal kinds produce distinct EN prose")
	assert_eq(war_vi_set.size(), goal_kinds.size(), "all 5 sect_war goal kinds produce distinct VI prose")

	# 2. `tick_duel_kill` produces rich varied lethal duel prose instead of bare "A slew B at C."!
	var dk_en_set := {}
	var dk_vi_set := {}
	for i in 5:
		var ev_dk := {
			"id": "e_c4_dk_%d" % i,
			"year": 1370 + i,
			"season": i % 4,
			"type": "tick_duel_kill",
			"people": ["p_1", "p_2"],
			"places": ["l_1"],
			"data": {"refs": {"a": "p_1", "b": "p_2", "place": "l_1"}},
		}
		var en_dk: String = QueryChronicle._render_event_display_text(s.db, ev_dk, {"loc": loc_en, "locale": "en"}, "en", true)
		var vi_dk: String = QueryChronicle._render_event_display_text(s.db, ev_dk, {"loc": loc_vi, "locale": "vi"}, "vi", false)
		assert_true(en_dk.contains("Hàn Lập") and en_dk.contains("Lệ Phi Vũ"), "EN tick_duel_kill names both combatants: %s" % en_dk)
		assert_true(vi_dk.contains("Hàn Lập") and vi_dk.contains("Lệ Phi Vũ"), "VI tick_duel_kill names both combatants: %s" % vi_dk)
		assert_false(en_dk == "Hàn Lập slew Lệ Phi Vũ in a fierce duel at Thanh Hà Trấn.", "tick_duel_kill no longer renders bare stub")
		assert_true(en_dk.length() >= 45, "EN tick_duel_kill has elevated literary register: %s" % en_dk)
		dk_en_set[en_dk] = true
		dk_vi_set[vi_dk] = true
	assert_true(dk_en_set.size() >= 4, "5 tick_duel_kill events produce varied EN prose (got %d)" % dk_en_set.size())
	assert_true(dk_vi_set.size() >= 4, "5 tick_duel_kill events produce varied VI prose (got %d)" % dk_vi_set.size())

	# 3. `sect_succession` produces rich varied EN & VI prose across all causes with 100% locale parity!
	var su_causes := ["old_age", "duel", "coup", "succession", "sect_dissolution"]
	var su_en_set := {}
	var su_vi_set := {}
	for i in su_causes.size():
		var c_su: String = su_causes[i]
		var ev_su := {
			"id": "e_c4_su_%d" % i,
			"year": 1375 + i,
			"season": i % 4,
			"type": "sect_succession",
			"people": ["p_1"] if c_su != "sect_dissolution" else [],
			"data": {
				"sect_id": "s_1",
				"new_leader_id": "p_1" if c_su != "sect_dissolution" else "",
				"cause": c_su,
			},
		}
		var en_su: String = QueryChronicle._render_event_display_text(s.db, ev_su, {"loc": loc_en, "locale": "en"}, "en", true)
		var vi_su: String = QueryChronicle._render_event_display_text(s.db, ev_su, {"loc": loc_vi, "locale": "vi"}, "vi", false)
		assert_true(en_su.contains("Thiên Xu Tông"), "EN sect_succession names sect (%s): %s" % [c_su, en_su])
		assert_true(vi_su.contains("Thiên Xu Tông"), "VI sect_succession names sect (%s): %s" % [c_su, vi_su])
		if c_su != "sect_dissolution":
			assert_true(en_su.contains("Hàn Lập") and vi_su.contains("Hàn Lập"), "sect_succession names new head (%s)" % c_su)
		assert_true(en_su.length() >= 45, "EN sect_succession has rich literary register: %s" % en_su)
		su_en_set[en_su] = true
		su_vi_set[vi_su] = true
	assert_eq(su_en_set.size(), su_causes.size(), "all 5 sect_succession causes produce distinct EN prose")
	assert_eq(su_vi_set.size(), su_causes.size(), "all 5 sect_succession causes produce distinct VI prose")


func test_demote_low_tier_peaceful_deaths_and_routine_tie_end_from_top50_headlines() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 3

	s.db.put("sects", {"id": "s_great", "name": "Thiên Xu Tông", "kind": "great", "leader_id": "p_great_master"})
	s.db.put("sects", {"id": "s_minor", "name": "Tiểu Lâm Môn", "kind": "minor", "leader_id": "p_minor_leader"})
	s.db.put("people", {"id": "p_mundane_qi", "name": "Vương Tiểu Nhị", "alive": false, "realm_index": 0, "stage": 1, "sect_id": "s_minor"})
	s.db.put("people", {"id": "p_mundane_fe", "name": "Lý Tứ", "alive": false, "realm_index": 1, "stage": 2, "sect_id": "s_minor"})
	s.db.put("people", {"id": "p_cast_fe", "name": "Tô Tuyết", "alive": false, "realm_index": 1, "stage": 2, "cast_key": "cast_special_1"})
	s.db.put("people", {"id": "p_minor_leader", "name": "Triệu Chưởng Môn", "alive": false, "realm_index": 2, "stage": 3, "sect_id": "s_minor", "sect_rank": "leader"})
	s.db.put("people", {"id": "p_na_titan", "name": "Lâm Lão Tổ", "alive": false, "realm_index": 3, "stage": 2, "sect_id": "s_great"})
	s.db.put("people", {"id": "p_great_master", "name": "Từ Chưởng Môn", "alive": true, "realm_index": 3, "stage": 3, "sect_id": "s_great", "sect_rank": "leader"})

	# 1. Direct tier classification assertions.
	var ev_qi_death := {"id": "e_d_qi", "year": 1380, "season": 0, "type": "tick_death", "people": ["p_mundane_qi"], "data": {"a": "p_mundane_qi", "realm_index": 0, "cause": "old_age"}}
	var ev_fe_death := {"id": "e_d_fe", "year": 1381, "season": 0, "type": "tick_death", "people": ["p_mundane_fe"], "data": {"a": "p_mundane_fe", "realm_index": 1, "cause": "natural_death"}}
	var ev_cast_death := {"id": "e_d_cast", "year": 1382, "season": 0, "type": "tick_death", "people": ["p_cast_fe"], "data": {"a": "p_cast_fe", "realm_index": 1, "cause": "old_age"}}
	var ev_leader_death := {"id": "e_d_lead", "year": 1383, "season": 0, "type": "tick_death", "people": ["p_minor_leader"], "data": {"a": "p_minor_leader", "realm_index": 2, "cause": "old_age"}}
	var ev_na_death := {"id": "e_d_na", "year": 1384, "season": 0, "type": "tick_death", "people": ["p_na_titan"], "data": {"a": "p_na_titan", "realm_index": 3, "cause": "old_age"}}
	var ev_mundane_tie := {"id": "e_t_mun", "year": 1385, "season": 0, "type": "tie_end", "people": ["p_mundane_qi", "p_mundane_fe"], "data": {"reason": "partner_died"}}
	var ev_titan_tie := {"id": "e_t_tit", "year": 1386, "season": 0, "type": "tie_end", "people": ["p_great_master", "p_na_titan"], "data": {"reason": "betrayed"}}

	assert_eq(QueryChronicle.event_importance_tier(ev_qi_death, s.db), 1, "mundane Qi Refining peaceful death must be Tier 1 Routine")
	assert_eq(QueryChronicle.event_importance_tier(ev_fe_death, s.db), 1, "mundane Foundation Establishment peaceful death must be Tier 1 Routine")
	assert_eq(QueryChronicle.event_importance_tier(ev_cast_death, s.db), 2, "Special Cast death remains Tier 2")
	assert_eq(QueryChronicle.event_importance_tier(ev_leader_death, s.db), 2, "Sect Leader death remains Tier 2")
	assert_eq(QueryChronicle.event_importance_tier(ev_na_death, s.db), 3, "Nascent Soul death is Tier 3")
	assert_eq(QueryChronicle.event_importance_tier(ev_mundane_tie, s.db), 1, "routine mundane tie_end must be Tier 1 Routine")
	assert_eq(QueryChronicle.event_importance_tier(ev_titan_tie, s.db), 2, "Great Sect Master / Nascent Soul meaningful tie_end stays Tier 2")

	# 2. Populate WorldDB across Y1200..Y1400 with macro events + drama + 40 mundane deaths + 40 mundane tie_ends.
	for i in 12:
		var yr_m: int = 1210 + i * 16
		s.db.log_event(
			yr_m, i % 4, "great_power_shift", "", [], [], ["s_great"],
			{"news": true, "prose": {"comp_id": "great_power_shift", "slots": {"sect": "Thiên Xu Tông", "kind": "hegemon_change"}}}
		)
	for i in 24:
		var yr_d: int = 1205 + i * 8
		s.db.log_event(
			yr_d, i % 4, "arc_climax", "", ["p_great_master", "p_na_titan"], [], [],
			{"news": true, "prose": {"comp_id": "arc_climax", "slots": {"actor": "Từ Chưởng Môn", "target": "Lâm Lão Tổ", "family": "blood_vendetta"}}}
		)
	for i in 40:
		s.db.log_event(1350 + (i % 50), i % 4, "tick_death", "", ["p_mundane_qi"], [], [], {"a": "p_mundane_qi", "realm_index": 0, "cause": "old_age"})
		s.db.log_event(1350 + (i % 50), i % 4, "tie_end", "", ["p_mundane_qi", "p_mundane_fe"], [], [], {"reason": "partner_died"})
	s.db.log_event(1392, 1, "tick_death", "", ["p_na_titan"], [], [], {"a": "p_na_titan", "realm_index": 3, "cause": "old_age"})
	s.db.log_event(1394, 2, "tie_end", "", ["p_great_master", "p_na_titan"], [], [], {"reason": "betrayed"})

	var hl: Dictionary = GameQuery.world_headlines(s, {"limit": 50, "locale": "en", "loc": _loc_en()})
	var items: Array = Array(hl.get("items", []))
	assert_true(int(hl.get("macro_count", 0)) >= 8, "Top 50 headlines preserve >= 8 Continental Macro events (got %d)" % int(hl.get("macro_count", 0)))
	var decades := {}
	var saw_na_death: bool = false
	var saw_titan_tie: bool = false
	for raw_it in items:
		var it: Dictionary = raw_it as Dictionary
		decades[int(floor(float(int(it.get("year", 0))) / 10.0)) * 10] = true
		var et: String = str(it.get("type", ""))
		var ppl: Array = Array(it.get("people", []))
		if et == "tick_death":
			assert_false(ppl.has("p_mundane_qi") or ppl.has("p_mundane_fe"), "mundane low-tier peaceful death MUST be excluded from Top 50 headlines")
			if ppl.has("p_na_titan"):
				saw_na_death = true
		if et == "tie_end":
			assert_false(ppl.has("p_mundane_qi"), "routine mundane tie_end MUST be excluded from Top 50 headlines")
			if ppl.has("p_great_master"):
				saw_titan_tie = true
	assert_true(saw_na_death, "Nascent Soul titan death still enters Top 50 headlines")
	assert_true(saw_titan_tie, "Great Sect Master / Nascent Soul meaningful tie_end still enters Top 50 headlines")
	assert_true(decades.size() >= 10, "Top 50 headlines preserve broad decade-spread across Y1200-1400 (got %d decades)" % decades.size())


func test_cataclysmic_chaos_vi_en_stem_entropy_buffer_and_soak_en_whitelist() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# Simulate a 600-event cataclysmic_chaos war/duel/shatter/schism/ruin heavy corpus.
	var n_ev: int = 600
	var actors := ["Hàn Lập", "Mạc Vũ Hiên", "Tô Hàn Nguyệt", "Lâm Thanh Hư", "Diệp Cô Thành", "Thẩm Uyên"]
	var targets := ["Lệ Phi Vũ", "Công Tôn Nga", "Bạch Diệc Phong", "Trần Mặc Vân", "Ôn Độc Tâm", "Kỷ Vân Hạc"]
	var sects := ["Thiên Xu Tông", "Lạc Hà Tông", "Huyền Minh Tông", "Xích Diễm Môn", "Băng Tâm Cung", "Sương Tùng Các"]
	var places := ["Thanh Hà Trấn", "Cổ Chiến Trường", "Vân Tiêu Phong", "Ngọc Tuyền Cốc", "Hắc Phong Hạp", "Linh Vụ Sơn"]
	var war_kinds := ["border", "vendetta", "default", "hegemony", "relic", "compact_enforce"]
	var war_end_ocs := ["victory", "truce", "default", "exhaustion", "annihilation"]
	var shat_kinds := ["war_defeat", "internal_collapse", "default", "divine_wrath"]
	var sch_kinds := ["doctrine", "succession", "default", "elder_revolt"]

	var en_lines: Array = []
	var vi_lines: Array = []
	var en_masked: Array = []
	var vi_masked: Array = []
	for i in n_ev:
		var eid: String = "c4_chaos_%04d" % i
		var cid: String = ""
		var sl: Dictionary = {
			"actor": actors[i % actors.size()],
			"target": targets[(i + 2) % targets.size()],
			"sect": sects[i % sects.size()],
			"other_sect": sects[(i + 3) % sects.size()],
			"place": places[i % places.size()],
		}
		match i % 6:
			0:
				cid = "war_declared"
				sl["kind"] = war_kinds[i % war_kinds.size()]
			1:
				cid = "war_ended"
				sl["outcome"] = war_end_ocs[i % war_end_ocs.size()]
			2:
				cid = "coloc_duel"
				sl["outcome"] = "lethal"
				sl["lethal"] = true
			3:
				cid = "sect_shattered"
				sl["kind"] = shat_kinds[i % shat_kinds.size()]
			4:
				cid = "sect_schism"
				sl["kind"] = sch_kinds[i % sch_kinds.size()]
			5:
				cid = "sect_succession"
				sl["kind"] = ["old_age", "duel", "coup", "succession", "vacant"][i % 5]
		var en_h: String = ProseComposer.compose_for_locale(loc_en, cid, sl, eid, "en")
		var vi_h: String = ProseComposer.compose_for_locale(loc_vi, cid, sl, eid, "vi")
		en_lines.append(en_h)
		vi_lines.append(vi_h)
		en_masked.append(ProseComposer.mask_proper_names(en_h, sl, loc_en, "en"))
		vi_masked.append(ProseComposer.mask_proper_names(vi_h, sl, loc_vi, "vi"))

	var st_en: Dictionary = _Soak._measure_prose_corpus(en_lines, en_masked)
	var st_vi: Dictionary = _Soak._measure_prose_corpus(vi_lines, vi_masked)
	assert_true(float(st_en["h_stem"]) >= 0.86, "cataclysmic_chaos EN H_stem must be >= 0.86 (got %.4f)" % float(st_en["h_stem"]))
	assert_true(float(st_vi["h_stem"]) >= 0.86, "cataclysmic_chaos VI H_stem must be >= 0.86 (got %.4f)" % float(st_vi["h_stem"]))

	# Soak EN-leak scanner whitelist accuracy:
	assert_false(
		_Soak._has_vi_diacritic_leak_in_en(
			"In Year 1372, Thiên Xu Tông hosted the Great Sect Tournament (Đại Hội Tông Môn) at Xu Trụ Phong.",
			["Thiên Xu Tông", "Xu Trụ Phong"]
		),
		"deliberate bilingual 'Great Sect Tournament (Đại Hội Tông Môn)' must be whitelisted"
	)
	assert_true(
		_Soak._has_vi_diacritic_leak_in_en(
			"A battle erupted at Phế động phủ của Trịnh Hồng Tiên.",
			["Trịnh Hồng Tiên"]
		),
		"raw 'Phế động phủ của' leak MUST still be detected by soak scanner"
	)
	assert_true(
		_Soak._has_vi_diacritic_leak_in_en(
			"Hàn Lập (Hóa Thần) rose above the province.",
			["Hàn Lập"]
		),
		"raw Vietnamese realm name leak MUST still be detected by soak scanner"
	)


# ---------------------------------------------------------------------------
# Cycle 4b — Lane C4b-1 Verification Tests
# ---------------------------------------------------------------------------


func test_c4b_frame_banks_zero_habitual_whenever_zero_broken_combos_and_en_vi_parity() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var en_banks: Array = (loc_en.load_overlay_document("prose_composer", "en")["records"] as Dictionary)["frame_banks"] as Array
	var vi_banks: Array = (loc_vi.load_overlay_document("prose_composer", "vi")["records"] as Dictionary)["frame_banks"] as Array
	assert_eq(en_banks.size(), vi_banks.size(), "EN and VI frame_banks count must match 1:1")
	assert_true(en_banks.size() >= 10, "frame_banks must retain full richness")

	var forbidden_en_parts: Array[String] = [
		"whenever",
		"within",
		"beneath",
		"above",
		"stone bridges,",
		"river ferries,",
		"innkeepers",
		"chill vapor",
	]
	var forbidden_vi_parts: Array[String] = [
		"mỗi khi",
		"mỗi lúc",
		"dịch mã",
		"rặng",
		"cầu đá,",
		"luồng hàn",
		"khí lạnh",
		"hơi sương",
		"tu sĩ du lịch",
		"sử quán",
	]

	for bi in en_banks.size():
		var eb: Dictionary = en_banks[bi] as Dictionary
		var vb: Dictionary = vi_banks[bi] as Dictionary
		assert_eq(int(eb.get("weight", 0)), int(vb.get("weight", -1)), "frame_banks[%d] weight parity" % bi)
		assert_eq(
			bool(eb.get("exterior_rumor", false)),
			bool(vb.get("exterior_rumor", false)),
			"frame_banks[%d] exterior_rumor parity" % bi
		)
		var ep: Array = eb.get("parts", []) as Array
		var vp: Array = vb.get("parts", []) as Array
		assert_eq(ep.size(), vp.size(), "frame_banks[%d] part-slot count parity" % bi)
		for pi in ep.size():
			var e_arr: Array = ep[pi] as Array
			var v_arr: Array = vp[pi] as Array
			assert_eq(e_arr.size(), v_arr.size(), "frame_banks[%d].parts[%d] length parity" % [bi, pi])
			for tok_e in e_arr:
				var lo_e: String = str(tok_e).strip_edges().to_lower()
				assert_false(lo_e == "whenever" or lo_e.begins_with("whenever "), "EN frame_banks[%d] must not contain habitual 'Whenever': %s" % [bi, str(tok_e)])
				for bad_e in forbidden_en_parts:
					if bi >= 8 or bad_e in ["whenever", "innkeepers", "chill vapor"]:
						assert_false(lo_e == bad_e, "EN frame_banks[%d] must not contain broken token '%s'" % [bi, bad_e])
			for tok_v in v_arr:
				var lo_v: String = str(tok_v).strip_edges().to_lower()
				for bad_v in forbidden_vi_parts:
					assert_false(lo_v == bad_v, "VI frame_banks[%d] must not contain broken token '%s'" % [bi, bad_v])

	# Verify specific previously-broken Cartesian combos can never be generated.
	var bad_phrases: Array[String] = [
		"within lantern-lit stone bridges",
		"hàng dịch mã",
		"giữa rặng cầu đá",
		"whenever spirit qi",
		"mỗi khi linh khí",
		"mỗi lúc linh khí",
	]
	for i in 120:
		var eid := "c4b_frame_chk_%03d" % i
		var sl := {"actor": "Hàn Lập", "target": "Lệ Phi Vũ", "place": "Thanh Hà Trấn", "outcome": "victory"}
		var en_out: String = ProseComposer.compose_for_locale(loc_en, "coloc_duel", sl, eid, "en")
		var vi_out: String = ProseComposer.compose_for_locale(loc_vi, "coloc_duel", sl, eid, "vi")
		assert_false(_contains_any_ci(en_out, bad_phrases), "EN frame_banks emitted broken phrase: %s" % en_out)
		assert_false(_contains_any_ci(vi_out, bad_phrases), "VI frame_banks emitted broken phrase: %s" % vi_out)


func test_c4b_zero_tan_tu_leak_in_en_tournament_headlines_and_bios() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	assert_eq(
		EvergreenWorldCycles.localize_champion_label("Khương Trường Thanh (Tán Tu)", true),
		"Khương Trường Thanh (Rogue Cultivator)",
		"EvergreenWorldCycles localizes (Tán Tu) to (Rogue Cultivator) in EN"
	)
	assert_eq(
		EvergreenWorldCycles.localize_champion_label("Khương Trường Thanh (Tán Tu)", false),
		"Khương Trường Thanh (Tán Tu)",
		"EvergreenWorldCycles preserves (Tán Tu) in VI"
	)
	assert_eq(
		ProseComposer.localize_inline_vi_terms_en("incumbent champion Khương Trường Thanh (Tán Tu) holds the arena."),
		"incumbent champion Khương Trường Thanh (Rogue Cultivator) holds the arena.",
		"ProseComposer inline EN pass converts (Tán Tu) -> (Rogue Cultivator)"
	)
	assert_eq(
		ProseComposer.localize_inline_vi_terms_en("where rogue cultivators (tán tu) raided the convoy"),
		"where rogue cultivators (tán tu) raided the convoy",
		"authored lowercase glossary '(tán tu)' stays untouched"
	)

	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1380
	s.season = 2
	s.db.put("places", {"id": "l_hq", "name": "Thiên Xu Phong", "region_id": "r_1"})
	s.db.put("regions", {"id": "r_1", "name": "Bắc Cương", "continent_id": 0})
	s.db.put("sects", {"id": "s_tx", "name": "Thiên Xu Tông", "kind": "great", "hq_place_id": "l_hq"})
	s.db.put("people", {
		"id": "p_rogue_champ",
		"name": "Khương Trường Thanh",
		"gender": "male",
		"alive": true,
		"realm_index": 3,
		"stage": 2,
		"sect_id": "",
		"location_id": "l_hq",
	})
	s.db.log_event(
		1378, 1, "evergreen_sect_tournament",
		"Năm 1378, Thiên Xu Tông đăng đàn mở Đại Hội Tông Môn tại Thiên Xu Phong; đương kim thủ lôi Khương Trường Thanh (Nguyên Anh Trung kỳ, Tán Tu) trấn đàn.",
		["p_rogue_champ"], ["l_hq"], ["s_tx"],
		{
			"news": true,
			"text_key": "history.evergreen_sect_tournament",
			"text_params": {
				"year": 1378,
				"host_sect": "Thiên Xu Tông",
				"place": "Thiên Xu Phong",
				"winner": "Khương Trường Thanh (Tán Tu)",
			},
			"text_suffixes": [
				{"key": "history.evergreen_previous_winner", "params": {"previous_winner": "Mạc Vô Nhai (Tán Tu)"}},
			],
		}
	)

	var hl_en: Dictionary = GameQuery.world_headlines(s, {"limit": 10, "loc": loc_en, "locale": "en"})
	var hl_vi: Dictionary = GameQuery.world_headlines(s, {"limit": 10, "loc": loc_vi, "locale": "vi"})
	var txt_en: String = str((Array(hl_en.get("items", []))[0] as Dictionary).get("text", ""))
	var txt_vi: String = str((Array(hl_vi.get("items", []))[0] as Dictionary).get("text", ""))
	assert_true(txt_en.contains("Khương Trường Thanh (Rogue Cultivator)"), "EN tournament headline renders (Rogue Cultivator): %s" % txt_en)
	assert_false(txt_en.contains("(Tán Tu)"), "EN tournament headline has zero (Tán Tu) leak: %s" % txt_en)
	assert_true(txt_vi.contains("(Tán Tu)") or txt_vi.contains(", Tán Tu)"), "VI tournament headline keeps Tán Tu: %s" % txt_vi)

	var bio_en: Dictionary = QueryChronicle.biography(s, "p_rogue_champ", {"loc": loc_en, "locale": "en"})
	var bio_evs: Array = Array(bio_en.get("events", []))
	assert_true(bio_evs.size() >= 1, "biography includes tournament event")
	for raw_be in bio_evs:
		var bt: String = str((raw_be as Dictionary).get("text", ""))
		assert_false(bt.contains("(Tán Tu)"), "EN character biography has zero (Tán Tu) leak: %s" % bt)


func test_c4b_vowed_widow_blocked_from_rolling_seek_dao_bond() -> void:
	var widow_rec := {"id": "p_widow", "marital_status": "vowed_widow"}
	var vowed_rec := {"id": "p_vowed", "marital_status": "vowed"}
	var solitary_rec := {"id": "p_sol", "marital_status": "solitary"}
	var single_rec := {"id": "p_single", "marital_status": "single"}
	assert_true(NpcAgencyEngine.is_dao_bond_blocked_for_person(widow_rec), "vowed_widow blocked from SEEK_DAO_BOND")
	assert_true(NpcAgencyEngine.is_dao_bond_blocked_for_person(vowed_rec), "vowed blocked from SEEK_DAO_BOND")
	assert_true(NpcAgencyEngine.is_dao_bond_blocked_for_person(solitary_rec), "solitary blocked from SEEK_DAO_BOND")
	assert_false(NpcAgencyEngine.is_dao_bond_blocked_for_person(single_rec), "single NPC still eligible for SEEK_DAO_BOND")

	# End-to-end agency evaluation across 24 seasons with a vowed_widow whose setup maximizes seek_master_or_dao_lu pull.
	var gd: GameData = game_data()
	var db := WorldDB.new()
	db.put("regions", {"id": "r_1", "name": "Bắc Cương", "continent_id": 0})
	db.put("places", {"id": "l_hub", "name": "Thanh Hà Trấn", "region_id": "r_1", "tile": [2, 2], "qi": {"land_density": 1.0}, "hub": true, "has_market": true})
	db.put("places", {"id": "l_hub2", "name": "Linh Vụ Sơn", "region_id": "r_1", "tile": [3, 2], "qi": {"land_density": 1.2}, "hub": true})
	db.put("people", {
		"id": "p_widow_npc",
		"name": "Tô Bạch Liên",
		"gender": "female",
		"alive": true,
		"age": 65.0,
		"realm_index": 2,
		"stage": 1,
		"location_id": "l_hub",
		"sect_id": "",
		"marital_status": "vowed_widow",
		"cast_key": "cast_widow_test",
		"npc_traits": {"personality": ["devout", "generous", "calm"]},
	})
	# Pre-seed a stale seek_master_or_dao_lu ambition to confirm sanitizer clears it too.
	var base_abs: int = 1300 * 4
	var snap: Dictionary = NpcWorldPull.build_snapshot(db, gd, base_abs)
	for si in 24:
		NpcAgencyEngine.tick_season(db, gd, base_abs + si, 777, {"world_snapshot": snap})
		var rec_now: Dictionary = db.peek_record("people", "p_widow_npc")
		var ag_v: Variant = rec_now.get("agent", null)
		if ag_v is Dictionary:
			var ag_d: Dictionary = ag_v as Dictionary
			for raw_amb in Array(ag_d.get("ambitions", [])):
				if raw_amb is Dictionary:
					var gid: String = str((raw_amb as Dictionary).get("id", ""))
					assert_false(
						gid == "seek_master_or_dao_lu" or gid == "court_dao_companion",
						"vowed_widow MUST NOT hold seek_master_or_dao_lu at season offset %d (got %s)" % [si, gid]
					)
			var tr_v: Variant = ag_d.get("travel", null)
			if tr_v is Dictionary:
				var tgid: String = str((tr_v as Dictionary).get("goal_id", ""))
				assert_false(
					tgid == "seek_master_or_dao_lu" or tgid == "court_dao_companion",
					"vowed_widow MUST NOT travel for seek_master_or_dao_lu at season offset %d" % si
				)


func test_c4b_person_stub_exposes_sex_realm_role_archetype_and_portrait_metadata() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1360
	s.season = 1
	s.db.put("sects", {"id": "s_tx", "key": "thien_xu", "name": "Thiên Xu Tông", "kind": "great", "alignment": "chinh"})
	s.db.put("people", {
		"id": "p_mom",
		"name": "Lâm Tĩnh Dao",
		"gender": "female",
		"alive": false,
		"age": 180.0,
		"realm_index": 3,
		"stage": 1,
		"sect_id": "s_tx",
		"sect_rank": "truong_lao",
		"archetype": "sword_elder",
		"cast_key": "cast_lin_jingyao",
		"portrait_key": "portrait_lin_jingyao_elder",
	})
	s.db.put("people", {
		"id": "p_child",
		"name": "Lâm Thanh Phong",
		"gender": "male",
		"alive": true,
		"age": 32.0,
		"realm_index": 2,
		"stage": 0,
		"sect_id": "s_tx",
		"parent_id": "p_mom",
		"role": "inner_disciple",
	})

	var stub: Dictionary = QueryChronicle._person_stub(s.db, gd, "p_mom", true)
	assert_eq(str(stub.get("sex", "")), "f", "_person_stub populates stored sex='f'")
	assert_eq(int(stub.get("realm", -1)), 3, "_person_stub populates realm")
	assert_eq(str(stub.get("role", "")), "truong_lao", "_person_stub populates role")
	assert_eq(str(stub.get("archetype", "")), "sword_elder", "_person_stub populates archetype")
	assert_true(bool(stub.get("is_special_cast", false)), "_person_stub sets is_special_cast=true for cast_key")
	assert_false(bool(stub.get("alive", true)), "_person_stub preserves alive=false")
	assert_eq(str(stub.get("portrait_key", "")), "portrait_lin_jingyao_elder", "_person_stub preserves portrait_key")
	assert_true(stub.get("portrait_fields", null) is Dictionary, "_person_stub populates portrait_fields")
	assert_eq(str((stub["portrait_fields"] as Dictionary).get("sex", "")), "f", "portrait_fields preserves sex='f'")

	# Verify through full biography lineage DTO.
	var bio: Dictionary = QueryChronicle.biography(s, "p_child", {"loc": _loc_en(), "locale": "en"})
	var parents: Array = Array((bio.get("lineage", {}) as Dictionary).get("parents", []))
	assert_eq(parents.size(), 1, "child lineage includes parent stub")
	var par_stub: Dictionary = parents[0] as Dictionary
	assert_eq(str(par_stub.get("sex", "")), "f", "lineage parent stub exposes sex='f'")
	assert_eq(int(par_stub.get("realm", -1)), 3, "lineage parent stub exposes realm=3")
	assert_eq(str(par_stub.get("role", "")), "truong_lao", "lineage parent stub exposes role")


func test_c4b_query_grand_sim_colourblind_key_and_distinct_relic_vs_lure_colours() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1350
	s.season = 0
	s.db.put("places", {"id": "l_relic_held", "name": "Ngọc Tuyền Cốc", "tile": [1, 1], "hidden": false})
	s.db.put("places", {"id": "l_relic_lure", "name": "Cổ Chiến Trường", "tile": [2, 2], "hidden": false})
	s.db.put("people", {"id": "p_holder", "name": "Trần Hạo", "alive": true, "realm_index": 2, "location_id": "l_relic_held"})
	s.db.put("items", {"id": "it_forged", "name": "Cửu Tiêu Kiếm", "named": "Cửu Tiêu Kiếm", "rarity": 5, "owner_id": "p_holder"})
	s.db.put("items", {"id": "it_lure", "name": "Thái Cổ Đỉnh", "named": "Thái Cổ Đỉnh", "rarity": 5, "owner_id": "", "place_id": "l_relic_lure"})

	var dto_norm: Dictionary = QueryGrandSim.map_lens_data(s, "titans_relics", {"loc": _loc_en(), "locale": "en"})
	var dto_cb_us: Dictionary = QueryGrandSim.map_lens_data(s, "titans_relics", {"loc": _loc_en(), "locale": "en", "colorblind": true})
	var dto_cb_uk: Dictionary = QueryGrandSim.map_lens_data(s, "titans_relics", {"loc": _loc_en(), "locale": "en", "colourblind": true})

	# Extract legend colors by id.
	var leg_norm := {}
	for e in Array(dto_norm.get("legend", [])):
		leg_norm[str((e as Dictionary)["id"])] = (e as Dictionary)["color"] as Color
	var leg_us := {}
	for e in Array(dto_cb_us.get("legend", [])):
		leg_us[str((e as Dictionary)["id"])] = (e as Dictionary)["color"] as Color
	var leg_uk := {}
	for e in Array(dto_cb_uk.get("legend", [])):
		leg_uk[str((e as Dictionary)["id"])] = (e as Dictionary)["color"] as Color

	assert_eq(leg_us["relic"], leg_uk["relic"], "colourblind (UK) and colorblind (US) produce identical relic color")
	assert_eq(leg_us["relic_lure"], leg_uk["relic_lure"], "colourblind (UK) and colorblind (US) produce identical relic_lure color")
	assert_true(leg_norm["relic"] != leg_us["relic"], "colorblind mode changes relic swatch to Okabe-Ito palette")
	assert_true(leg_norm["relic"] != leg_norm["relic_lure"], "normal palette gives distinct colors to Relic vs Relic Lure")
	assert_true(leg_us["relic"] != leg_us["relic_lure"], "colorblind palette gives distinct colors to Relic vs Relic Lure")
	assert_true(leg_norm["ht_titan"] != leg_norm["relic"], "normal palette distinguishes HT Titan vs Forged Relic")

	# Verify map pin tints match their distinct Relic vs Relic Lure swatches too.
	var pl_norm: Dictionary = dto_norm["places"] as Dictionary
	var tint_forged: Color = (pl_norm["l_relic_held"] as Dictionary)["tint"] as Color
	var tint_lure: Color = (pl_norm["l_relic_lure"] as Dictionary)["tint"] as Color
	assert_true(tint_forged != tint_lure, "map pins tint Forged Relic and Relic Lure with clearly distinct colors")
	assert_eq(tint_forged, leg_norm["relic"], "forged relic map pin matches relic legend swatch")
	assert_eq(tint_lure, leg_norm["relic_lure"], "relic lure map pin matches relic_lure legend swatch")


# ---------------------------------------------------------------------------
# Cycle 5 — Lane C5-C Verification Tests
# ---------------------------------------------------------------------------


func test_c5c_cataclysmic_chaos_vi_h_stem_ge_087_en_ge_088_and_zero_habitual_with_parity() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	var n_ev: int = 600
	var actors := ["Hàn Lập", "Mạc Vũ Hiên", "Tô Hàn Nguyệt", "Lâm Thanh Hư", "Diệp Cô Thành", "Thẩm Uyên"]
	var targets := ["Lệ Phi Vũ", "Công Tôn Nga", "Bạch Diệc Phong", "Trần Mặc Vân", "Ôn Độc Tâm", "Kỷ Vân Hạc"]
	var sects := ["Thiên Xu Tông", "Lạc Hà Tông", "Huyền Minh Tông", "Xích Diễm Môn", "Băng Tâm Cung", "Sương Tùng Các"]
	var places := ["Thanh Hà Trấn", "Cổ Chiến Trường", "Vân Tiêu Phong", "Ngọc Tuyền Cốc", "Hắc Phong Hạp", "Linh Vụ Sơn"]
	var war_kinds := ["border", "vendetta", "default", "hegemony", "relic", "compact_enforce"]
	var war_end_ocs := ["victory", "truce", "default", "exhaustion", "annihilation"]
	var shat_kinds := ["war_defeat", "internal_collapse", "default", "divine_wrath"]
	var sch_kinds := ["doctrine", "succession", "default", "elder_revolt"]

	var en_lines: Array = []
	var vi_lines: Array = []
	var en_masked: Array = []
	var vi_masked: Array = []
	var bad_habitual: Array[String] = ["whenever", "mỗi khi", "mỗi lúc"]

	for i in n_ev:
		var eid: String = "c5c_chaos_%04d" % i
		var cid: String = ""
		var sl: Dictionary = {
			"actor": actors[i % actors.size()],
			"target": targets[(i + 2) % targets.size()],
			"sect": sects[i % sects.size()],
			"other_sect": sects[(i + 3) % sects.size()],
			"place": places[i % places.size()],
		}
		match i % 6:
			0:
				cid = "war_declared"
				sl["kind"] = war_kinds[i % war_kinds.size()]
			1:
				cid = "war_ended"
				sl["outcome"] = war_end_ocs[i % war_end_ocs.size()]
			2:
				cid = "coloc_duel"
				sl["outcome"] = "lethal"
				sl["lethal"] = true
			3:
				cid = "sect_shattered"
				sl["kind"] = shat_kinds[i % shat_kinds.size()]
			4:
				cid = "sect_schism"
				sl["kind"] = sch_kinds[i % sch_kinds.size()]
			5:
				cid = "sect_succession"
				sl["kind"] = ["old_age", "duel", "coup", "succession", "vacant"][i % 5]
		var en_m: Dictionary = ProseComposer.compose_debug_indices(loc_en, cid, sl, eid, "en")
		var vi_m: Dictionary = ProseComposer.compose_debug_indices(loc_vi, cid, sl, eid, "vi")
		assert_eq(int(en_m.get("echo_try", -1)), int(vi_m.get("echo_try", -2)), "EN/VI echo_try parity on %s" % eid)
		var en_h: String = str(en_m.get("text", ""))
		var vi_h: String = str(vi_m.get("text", ""))
		assert_false(_contains_any_ci(en_h, bad_habitual), "EN must contain zero habitual 'Whenever': %s" % en_h)
		assert_false(_contains_any_ci(vi_h, bad_habitual), "VI must contain zero habitual 'Mỗi khi'/'Mỗi lúc': %s" % vi_h)
		var vi_mask: String = ProseComposer.mask_proper_names(vi_h, sl, loc_vi, "vi")
		var first_vi_tok: String = vi_mask.strip_edges().replace(",", " ").split(" ", false)[0].to_lower()
		assert_false(_Soak._VI_FORBIDDEN_BARE_PARTICLES.has(first_vi_tok), "VI must not start with forbidden bare particle '%s': %s" % [first_vi_tok, vi_h])
		en_lines.append(en_h)
		vi_lines.append(vi_h)
		en_masked.append(ProseComposer.mask_proper_names(en_h, sl, loc_en, "en"))
		vi_masked.append(vi_mask)

	var st_en: Dictionary = _Soak._measure_prose_corpus(en_lines, en_masked)
	var st_vi: Dictionary = _Soak._measure_prose_corpus(vi_lines, vi_masked)
	print("[C5-C] 600-ev cataclysmic_chaos: VI H_stem=%.4f (uniq=%d) | EN H_stem=%.4f (uniq=%d)" % [
		float(st_vi["h_stem"]), int(st_vi["unique_stems"]), float(st_en["h_stem"]), int(st_en["unique_stems"])
	])
	assert_true(float(st_vi["h_stem"]) >= 0.870, "C5-C cataclysmic_chaos VI H_stem must be >= 0.870 (got %.4f)" % float(st_vi["h_stem"]))
	assert_true(float(st_en["h_stem"]) >= 0.880, "C5-C cataclysmic_chaos EN H_stem must be >= 0.880 (got %.4f)" % float(st_en["h_stem"]))

	# Also verify 2,500-event soak-scale mixed corpus clears VI H_stem >= 0.870 and EN H_stem >= 0.880!
	var en_2500: Array = []
	var vi_2500: Array = []
	var enm_2500: Array = []
	var vim_2500: Array = []
	var mix_cids := ["coloc_duel", "coloc_bond", "coloc_betrayal", "arc_stage", "milestone_outcome", "memory_entry", "war_declared", "war_ended", "ruin_formed", "great_power_shift", "sect_schism", "sect_shattered"]
	for j in 2500:
		var cid2: String = mix_cids[j % mix_cids.size()]
		var eid2: String = "c5c_soak2500_%04d" % j
		var sl2: Dictionary = {
			"actor": actors[j % actors.size()],
			"target": targets[(j + 1) % targets.size()],
			"sect": sects[j % sects.size()],
			"other_sect": sects[(j + 2) % sects.size()],
			"place": places[j % places.size()],
			"outcome": "victory" if (j % 2 == 0) else "lethal",
			"kind": "default",
		}
		var e2: String = ProseComposer.compose_for_locale(loc_en, cid2, sl2, eid2, "en")
		var v2: String = ProseComposer.compose_for_locale(loc_vi, cid2, sl2, eid2, "vi")
		en_2500.append(e2)
		vi_2500.append(v2)
		enm_2500.append(ProseComposer.mask_proper_names(e2, sl2, loc_en, "en"))
		vim_2500.append(ProseComposer.mask_proper_names(v2, sl2, loc_vi, "vi"))
	var st_en25: Dictionary = _Soak._measure_prose_corpus(en_2500, enm_2500)
	var st_vi25: Dictionary = _Soak._measure_prose_corpus(vi_2500, vim_2500)
	print("[C5-C] 2500-ev soak-scale mixed: VI H_stem=%.4f (uniq=%d) | EN H_stem=%.4f (uniq=%d)" % [
		float(st_vi25["h_stem"]), int(st_vi25["unique_stems"]), float(st_en25["h_stem"]), int(st_en25["unique_stems"])
	])
	assert_true(float(st_vi25["h_stem"]) >= 0.870, "C5-C 2500-ev soak-scale VI H_stem must be >= 0.870 (got %.4f)" % float(st_vi25["h_stem"]))
	assert_true(float(st_en25["h_stem"]) >= 0.880, "C5-C 2500-ev soak-scale EN H_stem must be >= 0.880 (got %.4f)" % float(st_en25["h_stem"]))


func test_c5c_frame_banks_8_9_scene_parity_zero_autumn_and_plural_storm_clouds() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var en_rec: Dictionary = loc_en.load_overlay_document("prose_composer", "en")["records"] as Dictionary
	var vi_rec: Dictionary = loc_vi.load_overlay_document("prose_composer", "vi")["records"] as Dictionary
	var en_banks: Array = en_rec["frame_banks"] as Array
	var vi_banks: Array = vi_rec["frame_banks"] as Array
	assert_eq(en_banks.size(), vi_banks.size(), "EN/VI frame_banks count must match 1:1")

	# 1. Verify frame_banks[8] and [9] pair concrete scenes 1:1 in parts[1] (no Adj/Noun swap!).
	var eb8_p1: Array = (en_banks[8] as Dictionary)["parts"][1] as Array
	var vb8_p1: Array = (vi_banks[8] as Dictionary)["parts"][1] as Array
	assert_eq(str(eb8_p1[0]), "courtyards", "bank 8 parts[1][0] EN scene noun")
	assert_eq(str(vb8_p1[0]), "đình viện", "bank 8 parts[1][0] VI scene noun")
	assert_eq(str(eb8_p1[5]), "garden halls", "bank 8 parts[1][5] EN matches VI hoa viên")
	assert_eq(str(vb8_p1[5]), "hoa viên", "bank 8 parts[1][5] VI hoa viên")
	assert_eq(str(eb8_p1[7]), "riverfront quays", "bank 8 parts[1][7] EN matches VI bến sông")
	assert_eq(str(vb8_p1[7]), "bến sông", "bank 8 parts[1][7] VI bến sông")

	var eb9_p1: Array = (en_banks[9] as Dictionary)["parts"][1] as Array
	var vb9_p1: Array = (vi_banks[9] as Dictionary)["parts"][1] as Array
	assert_eq(str(eb9_p1[0]), "mountain passes", "bank 9 parts[1][0] EN matches VI sơn đạo")
	assert_eq(str(vb9_p1[0]), "sơn đạo", "bank 9 parts[1][0] VI sơn đạo")
	assert_eq(str(eb9_p1[1]), "border roads", "bank 9 parts[1][1] EN matches VI biên lộ")
	assert_eq(str(vb9_p1[1]), "biên lộ", "bank 9 parts[1][1] VI biên lộ")

	# 2. Verify zero seasonal 'autumn mist'/'autumn fog'/'Autumnal'/'sương thu', zero singular 'storm cloud',
	#    and standardized 'Qi Condensation' (zero 'Qi Refining') across EN prose_composer.json.
	var en_raw: String = JSON.stringify(en_rec).to_lower()
	var vi_raw: String = JSON.stringify(vi_rec).to_lower()
	assert_false(en_raw.contains("autumn mist"), "EN prose_composer must not contain 'autumn mist'")
	assert_false(en_raw.contains("autumn fog"), "EN prose_composer must not contain 'autumn fog'")
	assert_false(en_raw.contains("\"autumnal\""), "EN prose_composer must not contain 'Autumnal'")
	assert_false(vi_raw.contains("sương thu"), "VI prose_composer must not contain 'sương thu'")
	assert_false(en_raw.contains("\"storm cloud\""), "EN prose_composer must not contain singular 'storm cloud'")
	assert_true(en_raw.contains("\"storm clouds\""), "EN prose_composer must contain plural 'storm clouds'")
	assert_false(en_raw.contains("qi refining"), "EN prose_composer must standardize to 'Qi Condensation' (zero 'Qi Refining')")
	assert_eq(str((en_rec["realms"] as Dictionary).get("luyen_khi", "")), "Qi Condensation", "EN luyen_khi realm label is Qi Condensation")
	assert_eq(QueryChronicle.localize_realm_string("luyen_khi", true), "Qi Condensation", "QueryChronicle standardizes luyen_khi -> Qi Condensation")
	assert_eq(QueryChronicle.localize_realm_string("Luyện Khí Hậu kỳ", true), "Qi Condensation · Late", "QueryChronicle standardizes Luyện Khí Hậu kỳ -> Qi Condensation · Late")


func test_c5c_zero_double_participle_leaving_coda_and_zero_tournament_host_self_repeat() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# 1. Verify zero double participle ("leaving ... — leaving" / "leaving ...; leaving" / "để lại ... — để lại")
	#    across 120 ruin_formed & sect_shattered seeds with 100% EN<->VI index parity.
	for i in 120:
		var cid: String = "ruin_formed" if (i % 2 == 0) else "sect_shattered"
		var sl := {
			"place": "Bạch Ngân Khoáng",
			"sect": "Bích Thủy Các",
			"actor": "Hàn Lập",
			"kind": "mega_battle" if cid == "ruin_formed" else "war_defeat",
		}
		var eid: String = "c5c_participle_%03d" % i
		var en_m: Dictionary = ProseComposer.compose_debug_indices(loc_en, cid, sl, eid, "en")
		var vi_m: Dictionary = ProseComposer.compose_debug_indices(loc_vi, cid, sl, eid, "vi")
		assert_eq(int(en_m.get("echo_try", -1)), int(vi_m.get("echo_try", -2)), "EN/VI echo_try parity on %s" % eid)
		var en_s: String = str(en_m.get("text", "")).to_lower()
		var vi_s: String = str(vi_m.get("text", "")).to_lower()
		assert_true(en_s.count("leaving ") <= 1, "EN must never emit double 'leaving' participle: %s" % str(en_m.get("text", "")))
		assert_true(vi_s.count("để lại ") <= 1, "VI must never emit double 'để lại' participle: %s" % str(vi_m.get("text", "")))

	# 2. Verify Great Sect Tournament omits redundant 'at {host_name}' / 'tại {host_name}' when place == host_sect,
	#    while keeping 'at {place}' when place != host_sect.
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1352
	s.season = 0
	s.db.put("places", {"id": "l_lh", "name": "Lạc Hà Tông"})
	s.db.put("places", {"id": "l_tx_pk", "name": "Thiên Xu Phong"})
	s.db.put("sects", {"id": "s_lh", "name": "Lạc Hà Tông", "kind": "great", "hq_place_id": "l_lh"})
	s.db.put("sects", {"id": "s_tx", "name": "Thiên Xu Tông", "kind": "great", "hq_place_id": "l_tx_pk"})
	var ev_same := {
		"id": "e_c5c_tourn_same",
		"year": 1350,
		"season": 0,
		"type": "evergreen_sect_tournament",
		"places": ["l_lh"],
		"data": {
			"text_key": "history.evergreen_sect_tournament",
			"text_params": {
				"year": 1350,
				"host_sect": "Lạc Hà Tông",
				"place": "Lạc Hà Tông",
				"winner": "Vệ Nguyệt Hoa (Tán Tu)",
			},
		},
	}
	var en_same: String = QueryChronicle._render_event_display_text(s.db, ev_same, {"loc": loc_en, "locale": "en"}, "en", true)
	var vi_same: String = QueryChronicle._render_event_display_text(s.db, ev_same, {"loc": loc_vi, "locale": "vi"}, "vi", false)
	assert_false(en_same.contains("at Lạc Hà Tông"), "EN tournament omits redundant 'at Lạc Hà Tông': %s" % en_same)
	assert_eq(en_same.count("Lạc Hà Tông"), 1, "EN tournament mentions host sect exactly once: %s" % en_same)
	assert_false(vi_same.contains("tại Lạc Hà Tông"), "VI tournament omits redundant 'tại Lạc Hà Tông': %s" % vi_same)
	assert_eq(vi_same.count("Lạc Hà Tông"), 1, "VI tournament mentions host sect exactly once: %s" % vi_same)

	var ev_diff := {
		"id": "e_c5c_tourn_diff",
		"year": 1351,
		"season": 0,
		"type": "evergreen_sect_tournament",
		"places": ["l_tx_pk"],
		"data": {
			"text_key": "history.evergreen_sect_tournament",
			"text_params": {
				"year": 1351,
				"host_sect": "Thiên Xu Tông",
				"place": "Thiên Xu Phong",
				"winner": "Khương Trường Thanh (Tán Tu)",
			},
		},
	}
	var en_diff: String = QueryChronicle._render_event_display_text(s.db, ev_diff, {"loc": loc_en, "locale": "en"}, "en", true)
	var vi_diff: String = QueryChronicle._render_event_display_text(s.db, ev_diff, {"loc": loc_vi, "locale": "vi"}, "vi", false)
	assert_true(en_diff.contains("at Thiên Xu Phong"), "EN tournament preserves distinct venue place: %s" % en_diff)
	assert_true(vi_diff.contains("tại Thiên Xu Phong"), "VI tournament preserves distinct venue place: %s" % vi_diff)


func test_c5c_tie_end_death_excluded_rogue_bio_header_nonblank_and_no_rumour_breakthrough() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 3

	s.db.put("sects", {"id": "s_great", "name": "Thiên Xu Tông", "kind": "great", "leader_id": "p_titan_a"})
	s.db.put("people", {"id": "p_titan_a", "name": "Tư Không Nam Phong", "alive": true, "realm_index": 3, "stage": 2, "sect_id": "s_great", "sect_rank": "leader"})
	s.db.put("people", {"id": "p_titan_b", "name": "Tây Môn Thạch", "alive": false, "realm_index": 3, "stage": 1, "sect_id": "s_great"})
	s.db.put("people", {"id": "p_rogue", "name": "Hạnh Liên Y", "alive": true, "realm_index": 0, "stage": 2, "sect_id": "", "sect_rank": ""})

	# 1. tie_end with reason == "death" or "partner_died" is demoted to Tier 1 and excluded from Top 50 headlines even on titans!
	var ev_te_death := {"id": "e_c5_te_d", "year": 1395, "season": 3, "type": "tie_end", "people": ["p_titan_a", "p_titan_b"], "data": {"reason": "death"}}
	var ev_te_pdied := {"id": "e_c5_te_p", "year": 1396, "season": 3, "type": "tie_end", "people": ["p_titan_a", "p_titan_b"], "data": {"reason": "partner_died"}}
	var ev_te_betray := {"id": "e_c5_te_b", "year": 1397, "season": 3, "type": "tie_end", "people": ["p_titan_a", "p_titan_b"], "data": {"reason": "betrayed"}}
	assert_eq(QueryChronicle.event_importance_tier(ev_te_death, s.db), 1, "tie_end(reason=death) must be Tier 1 even for titans")
	assert_eq(QueryChronicle.event_importance_tier(ev_te_pdied, s.db), 1, "tie_end(reason=partner_died) must be Tier 1 even for titans")
	assert_eq(QueryChronicle.event_importance_tier(ev_te_betray, s.db), 2, "tie_end(reason=betrayed) on titan stays Tier 2")

	s.db.log_event(1395, 3, "tie_end", "", ["p_titan_a", "p_titan_b"], [], [], {"reason": "death", "text_key": "history.tie_end", "text_params": {"a": "Tư Không Nam Phong", "b": "Tây Môn Thạch", "reason": "death"}})
	s.db.log_event(1396, 3, "tie_end", "", ["p_titan_a", "p_titan_b"], [], [], {"reason": "partner_died", "text_key": "history.tie_end", "text_params": {"a": "Tư Không Nam Phong", "b": "Tây Môn Thạch", "reason": "partner_died"}})
	s.db.log_event(1397, 3, "tie_end", "", ["p_titan_a", "p_titan_b"], [], [], {"reason": "betrayed", "text_key": "history.tie_end", "text_params": {"a": "Tư Không Nam Phong", "b": "Tây Môn Thạch", "reason": "betrayed"}})
	s.db.log_event(1398, 2, "tick_breakthrough", "", ["p_titan_a"], [], [], {"a": "p_titan_a", "realm_index": 3, "text_key": "history.tick_breakthrough", "text_params": {"a": "Tư Không Nam Phong", "realm": "Nguyên Anh"}})

	var hl_en: Dictionary = GameQuery.world_headlines(s, {"limit": 50, "locale": "en", "loc": loc_en})
	var hl_vi: Dictionary = GameQuery.world_headlines(s, {"limit": 50, "locale": "vi", "loc": loc_vi})
	var saw_bt_en: bool = false
	var saw_betray: bool = false
	for raw_it in Array(hl_en.get("items", [])):
		var it: Dictionary = raw_it as Dictionary
		var txt: String = str(it.get("text", ""))
		assert_false(txt.begins_with("Rumour:"), "EN breakthrough headline must not start with 'Rumour:': %s" % txt)
		assert_false(txt.contains("ended with one's passing"), "death tie_end must be excluded from Top 50 headlines: %s" % txt)
		if str(it.get("type", "")) == "tick_breakthrough":
			saw_bt_en = true
			assert_true(txt.contains("ascended to Nascent Soul"), "EN breakthrough uses elevated chronicle register: %s" % txt)
		if str(it.get("type", "")) == "tie_end":
			assert_true(txt.contains("betrayal"), "only non-death titan tie_end enters Top 50 headlines: %s" % txt)
			saw_betray = true
	assert_true(saw_bt_en, "Nascent Soul tick_breakthrough surfaced in Top 50 headlines")
	assert_true(saw_betray, "betrayal titan tie_end surfaced in Top 50 headlines")
	for raw_it_vi in Array(hl_vi.get("items", [])):
		var txt_vi: String = str((raw_it_vi as Dictionary).get("text", ""))
		assert_false(txt_vi.begins_with("Tin đồn:"), "VI breakthrough headline must not start with 'Tin đồn:': %s" % txt_vi)

	# Also verify world_generation.json EN/VI records directly have zero Rumour:/Tin đồn:.
	var wg_en: Dictionary = loc_en.load_overlay_document("world_generation", "en")["records"] as Dictionary
	var wg_vi: Dictionary = loc_vi.load_overlay_document("world_generation", "vi")["records"] as Dictionary
	for wk in ["tick_breakthrough", "history.tick_breakthrough"]:
		var wt_en: String = str((wg_en[wk] as Dictionary).get("text", ""))
		var wt_vi: String = str((wg_vi[wk] as Dictionary).get("text", ""))
		assert_false(wt_en.contains("Rumour:"), "en/world_generation.json %s must not contain 'Rumour:'" % wk)
		assert_false(wt_vi.contains("Tin đồn:"), "vi/world_generation.json %s must not contain 'Tin đồn:'" % wk)

	# 2. Non-blank Rogue Cultivator / Tán Tu biography header for sectless characters.
	var bio_en: Dictionary = QueryChronicle.biography(s, "p_rogue", {"loc": loc_en, "locale": "en"})
	var bio_vi: Dictionary = QueryChronicle.biography(s, "p_rogue", {"loc": loc_vi, "locale": "vi"})
	assert_eq(str(bio_en.get("sect_name", "")), "Rogue Cultivator", "EN biography renders 'Rogue Cultivator' for sectless NPC")
	assert_eq(str(bio_vi.get("sect_name", "")), "Tán Tu", "VI biography renders 'Tán Tu' for sectless NPC")

	# 3. Verify soak relationship integrity helper flags sworn+spouse, duplicate same-spouse marriages,
	#    and spouse-as-disciple accurately, and passes cleanly (0/0/0) when no violations exist.
	var clean_bio := {
		"events": [
			{"id": "e1", "type": "sworn_bond", "people": ["p1", "p2"], "data": {}},
			{"id": "e2", "type": "tick_npc_marriage", "people": ["p1", "p3"], "data": {}},
			{"id": "e3", "type": "disciple", "people": ["p1", "p4"], "data": {}},
		],
		"ties": [],
	}
	var res_clean: Dictionary = _Soak._audit_biography_relationship_integrity(null, clean_bio, "p1")
	assert_eq(int(res_clean["sworn_and_spouse_violations"]), 0, "clean bio has 0 sworn_and_spouse_violations")
	assert_eq(int(res_clean["duplicate_same_spouse_marriages"]), 0, "clean bio has 0 duplicate_same_spouse_marriages")
	assert_eq(int(res_clean["spouse_as_disciple_violations"]), 0, "clean bio has 0 spouse_as_disciple_violations")

	var dirty_bio := {
		"events": [
			{"id": "e1", "type": "sworn_bond", "people": ["p1", "p2"], "data": {}},
			{"id": "e2", "type": "tick_npc_marriage", "people": ["p1", "p2"], "data": {}},
			{"id": "e3", "type": "marriage", "people": ["p1", "p2"], "data": {}},
			{"id": "e4", "type": "disciple", "people": ["p1", "p2"], "data": {}},
		],
		"ties": [],
	}
	var res_dirty: Dictionary = _Soak._audit_biography_relationship_integrity(null, dirty_bio, "p1")
	assert_eq(int(res_dirty["sworn_and_spouse_violations"]), 1, "audit detects sworn_and_spouse violation")
	assert_eq(int(res_dirty["duplicate_same_spouse_marriages"]), 1, "audit detects duplicate_same_spouse_marriage")
	assert_eq(int(res_dirty["spouse_as_disciple_violations"]), 1, "audit detects spouse_as_disciple violation")
