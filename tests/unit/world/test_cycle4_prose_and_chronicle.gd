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
			if tpl.contains("{cause}"):
				assert_true(
					tpl.contains(", {cause}") or tpl.contains("— {cause}"),
					"EN %s must punctuate before {cause}: %s" % [gk, tpl]
				)
		for tpl_vi_v in vi_arr:
			var tpl_vi: String = str(tpl_vi_v)
			if tpl_vi.contains("{cause}"):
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
	s.db.put("people", {"id": "p_cast_kd", "name": "Tô Hàn", "alive": false, "realm_index": 2, "stage": 1, "cast_key": "cast_special_2"})
	s.db.put("people", {"id": "p_minor_leader", "name": "Triệu Chưởng Môn", "alive": false, "realm_index": 2, "stage": 3, "sect_id": "s_minor", "sect_rank": "leader"})
	s.db.put("people", {"id": "p_na_titan", "name": "Lâm Lão Tổ", "alive": false, "realm_index": 3, "stage": 2, "sect_id": "s_great"})
	s.db.put("people", {"id": "p_great_master", "name": "Từ Chưởng Môn", "alive": true, "realm_index": 3, "stage": 3, "sect_id": "s_great", "sect_rank": "leader"})

	# 1. Direct tier classification assertions.
	var ev_qi_death := {"id": "e_d_qi", "year": 1380, "season": 0, "type": "tick_death", "people": ["p_mundane_qi"], "data": {"a": "p_mundane_qi", "realm_index": 0, "cause": "old_age"}}
	var ev_fe_death := {"id": "e_d_fe", "year": 1381, "season": 0, "type": "tick_death", "people": ["p_mundane_fe"], "data": {"a": "p_mundane_fe", "realm_index": 1, "cause": "natural_death"}}
	var ev_cast_death := {"id": "e_d_cast", "year": 1382, "season": 0, "type": "tick_death", "people": ["p_cast_fe"], "data": {"a": "p_cast_fe", "realm_index": 1, "cause": "old_age"}}
	var ev_cast_kd_death := {"id": "e_d_cast_kd", "year": 1382, "season": 1, "type": "tick_death", "people": ["p_cast_kd"], "data": {"a": "p_cast_kd", "realm_index": 2, "cause": "old_age"}}
	var ev_leader_death := {"id": "e_d_lead", "year": 1383, "season": 0, "type": "tick_death", "people": ["p_minor_leader"], "data": {"a": "p_minor_leader", "realm_index": 2, "cause": "old_age"}}
	var ev_na_death := {"id": "e_d_na", "year": 1384, "season": 0, "type": "tick_death", "people": ["p_na_titan"], "data": {"a": "p_na_titan", "realm_index": 3, "cause": "old_age"}}
	var ev_mundane_tie := {"id": "e_t_mun", "year": 1385, "season": 0, "type": "tie_end", "people": ["p_mundane_qi", "p_mundane_fe"], "data": {"reason": "partner_died"}}
	var ev_titan_tie := {"id": "e_t_tit", "year": 1386, "season": 0, "type": "tie_end", "people": ["p_great_master", "p_na_titan"], "data": {"reason": "betrayed"}}

	assert_eq(QueryChronicle.event_importance_tier(ev_qi_death, s.db), 1, "mundane Qi Refining peaceful death must be Tier 1 Routine")
	assert_eq(QueryChronicle.event_importance_tier(ev_fe_death, s.db), 1, "mundane Foundation Establishment peaceful death must be Tier 1 Routine")
	assert_eq(QueryChronicle.event_importance_tier(ev_cast_death, s.db), 1, "sub-Core-Formation peaceful cast death demoted to Tier 1 (C6-C)")
	assert_eq(QueryChronicle.event_importance_tier(ev_cast_kd_death, s.db), 2, "Core Formation Special Cast death remains Tier 2")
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
	#    and canonical 'Qi Refining' (zero 'Qi Condensation', Cycle 7 C7-C) across EN prose_composer.json.
	var en_raw: String = JSON.stringify(en_rec).to_lower()
	var vi_raw: String = JSON.stringify(vi_rec).to_lower()
	assert_false(en_raw.contains("autumn mist"), "EN prose_composer must not contain 'autumn mist'")
	assert_false(en_raw.contains("autumn fog"), "EN prose_composer must not contain 'autumn fog'")
	assert_false(en_raw.contains("\"autumnal\""), "EN prose_composer must not contain 'Autumnal'")
	assert_false(vi_raw.contains("sương thu"), "VI prose_composer must not contain 'sương thu'")
	assert_false(en_raw.contains("\"storm cloud\""), "EN prose_composer must not contain singular 'storm cloud'")
	assert_true(en_raw.contains("\"storm clouds\""), "EN prose_composer must contain plural 'storm clouds'")
	assert_false(en_raw.contains("qi condensation"), "EN prose_composer must unify Realm 0 to canonical 'Qi Refining' (zero 'Qi Condensation')")
	assert_eq(str((en_rec["realms"] as Dictionary).get("luyen_khi", "")), "Qi Refining", "EN luyen_khi realm label is canonical Qi Refining")
	assert_eq(QueryChronicle.localize_realm_string("luyen_khi", true), "Qi Refining", "QueryChronicle unifies luyen_khi -> Qi Refining")
	assert_eq(QueryChronicle.localize_realm_string("Luyện Khí Hậu kỳ", true), "Qi Refining · Late", "QueryChronicle unifies Luyện Khí Hậu kỳ -> Qi Refining · Late")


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
			assert_true(txt.contains("Nascent Soul"), "EN breakthrough uses elevated realm-tiered register: %s" % txt)
		if str(it.get("type", "")) == "tie_end":
			assert_false(txt.begins_with("The bond (") or txt.begins_with("All ties between "), "titan betrayal tie_end renders literary prose, not raw system string: %s" % txt)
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


# ---------------------------------------------------------------------------
# Cycle 6 — Lane C6-C Verification Tests
# ---------------------------------------------------------------------------


func test_c6c_dedicated_cultivation_coda_bank_and_role_accurate_betrayal_causes() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var en_rec: Dictionary = loc_en.load_overlay_document("prose_composer", "en")["records"] as Dictionary
	var vi_rec: Dictionary = loc_vi.load_overlay_document("prose_composer", "vi")["records"] as Dictionary

	# 1. Verify expanded pool counts & strict 1:1 EN<->VI parity.
	var en_codas: Dictionary = en_rec["codas"] as Dictionary
	var vi_codas: Dictionary = vi_rec["codas"] as Dictionary
	assert_true((en_codas["general"] as Array).size() >= 32, "codas.general >= 32")
	assert_true((en_codas["martial"] as Array).size() >= 28, "codas.martial >= 28")
	assert_true((en_codas["social"] as Array).size() >= 24, "codas.social >= 24")
	assert_true((en_codas["bond"] as Array).size() >= 24, "codas.bond >= 24")
	assert_true((en_codas["craft"] as Array).size() >= 24, "codas.craft >= 24")
	assert_true((en_codas["cultivation"] as Array).size() >= 24, "codas.cultivation >= 24")
	for ck in en_codas:
		assert_eq((en_codas[ck] as Array).size(), (vi_codas[ck] as Array).size(), "codas.%s EN/VI parity" % str(ck))

	var en_su: Dictionary = en_rec["cores_sect_succession"] as Dictionary
	var vi_su: Dictionary = vi_rec["cores_sect_succession"] as Dictionary
	for sk in ["natural", "violent", "coup", "vacant", "default"]:
		assert_true((en_su[sk] as Array).size() >= 20, "cores_sect_succession.%s >= 20" % sk)
		assert_eq((en_su[sk] as Array).size(), (vi_su[sk] as Array).size(), "cores_sect_succession.%s EN/VI parity" % sk)

	# 2. Pilgrimages, seclusions, enlightenment, ruin delves, and realm breakthroughs MUST route to
	#    "cultivation" and emit ZERO artisan/maker/workshop/furnace/cauldron wording!
	var artisan_words_en: Array[String] = ["artisan", "maker", "workshop", "furnace", "crucible", "cauldron", "refiner", "smith"]
	var artisan_words_vi: Array[String] = ["thợ rèn", "nghệ nhân", "lò luyện", "đan đỉnh", "phòng luyện", "chế tác"]
	var cult_cases := [
		["milestone_outcome", {"actor": "Tô Hàn Nguyệt", "place": "Thiên Xu Phong", "kind": "seclusion_trial", "outcome": "seclusion_insight"}],
		["milestone_outcome", {"actor": "Tô Hàn Nguyệt", "place": "Thiên Xu Phong", "kind": "seclusion_trial", "outcome": "enlightened"}],
		["milestone_outcome", {"actor": "Tô Hàn Nguyệt", "place": "Thiên Xu Phong", "kind": "pilgrimage_holy_peak", "outcome": "holy_pilgrimage"}],
		["milestone_outcome", {"actor": "Tô Hàn Nguyệt", "place": "Cổ Chiến Trường", "kind": "ruin_pilgrimage", "outcome": "ruin_pilgrimage"}],
		["memory_entry", {"actor": "Tô Hàn Nguyệt", "place": "Vân Tiêu Phong", "mem_kind": "realm_breakthrough", "realm": "ket_dan"}],
	]
	for ci in cult_cases.size():
		var cid_c: String = str(cult_cases[ci][0])
		var sl_c: Dictionary = cult_cases[ci][1] as Dictionary
		for seed_i in 40:
			var eid_c: String = "c6_cult_%d_%02d" % [ci, seed_i]
			var en_m: Dictionary = ProseComposer.compose_debug_indices(loc_en, cid_c, sl_c, eid_c, "en")
			var vi_m: Dictionary = ProseComposer.compose_debug_indices(loc_vi, cid_c, sl_c, eid_c, "vi")
			assert_eq(str(en_m.get("coda_cat", "")), "cultivation", "case %d routes to cultivation coda bank" % ci)
			assert_eq(int(en_m.get("echo_try", -1)), int(vi_m.get("echo_try", -2)), "EN/VI echo_try parity on %s" % eid_c)
			var en_s: String = str(en_m.get("text", ""))
			var vi_s: String = str(vi_m.get("text", ""))
			assert_false(_contains_any_ci(en_s, artisan_words_en), "cultivation EN must have zero artisan/workshop words: %s" % en_s)
			assert_false(_contains_any_ci(vi_s, artisan_words_vi), "cultivation VI must have zero artisan/workshop words: %s" % vi_s)

	# 3. Actual forging/alchemy still routes to "craft".
	var craft_m: Dictionary = ProseComposer.compose_debug_indices(
		loc_en, "milestone_outcome", {"actor": "Hàn Lập", "kind": "forge_signature_art_or_relic", "outcome": "forged_relic"}, "c6_craft_chk", "en"
	)
	assert_eq(str(craft_m.get("coda_cat", "")), "craft", "forged_relic stays in craft coda bank")

	# 4. Betrayer causes NEVER emit victim's "demanding a life-for-life reckoning"!
	var bet_cases := [
		["coloc_betrayal", {"actor": "Lâm Mặc", "target": "Tô Thanh", "outcome": "betrayal"}],
		["arc_climax", {"actor": "Lâm Mặc", "target": "Tô Thanh", "family": "mentor_betrayal", "beat": 4}],
		["coloc_betrayal", {"actor": "Lâm Mặc", "target": "Tô Thanh", "outcome": "betrayed_by_ally", "cause_kind": "blood_feud"}],
	]
	for bi in bet_cases.size():
		for seed_b in 40:
			var eid_b: String = "c6_bet_%d_%02d" % [bi, seed_b]
			var en_b: String = ProseComposer.compose_for_locale(loc_en, str(bet_cases[bi][0]), bet_cases[bi][1] as Dictionary, eid_b, "en")
			var vi_b: String = ProseComposer.compose_for_locale(loc_vi, str(bet_cases[bi][0]), bet_cases[bi][1] as Dictionary, eid_b, "vi")
			assert_false(en_b.to_lower().contains("life-for-life reckoning"), "betrayal EN must never use victim blood_feud motive: %s" % en_b)
			assert_false(vi_b.to_lower().contains("máu trả bằng máu"), "betrayal VI must never use victim blood_feud motive: %s" % vi_b)


func test_c6c_zero_summer_frost_zero_stacked_conjunctions_and_zero_ridge_echo() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var en_banks: Array = (loc_en.load_overlay_document("prose_composer", "en")["records"] as Dictionary)["frame_banks"] as Array
	var vi_banks: Array = (loc_vi.load_overlay_document("prose_composer", "vi")["records"] as Dictionary)["frame_banks"] as Array

	assert_eq(str((en_banks[2] as Dictionary)["parts"][1][8]), "valley mist", "EN frame_banks[2].parts[1][8] replaced frost-rime")
	assert_eq(str((vi_banks[2] as Dictionary)["parts"][1][8]), "làn sương núi", "VI frame_banks[2].parts[1][8] replaced băng vụ")
	assert_eq(str((en_banks[6] as Dictionary)["parts"][1][10]), "highland clouds", "EN frame_banks[6].parts[1][10] replaced frost-rime")
	assert_eq(str((vi_banks[6] as Dictionary)["parts"][1][10]), "mây núi cao", "VI frame_banks[6].parts[1][10] replaced lớp băng giá")
	assert_false(JSON.stringify(en_banks).to_lower().contains("frost-rime"), "zero frost-rime anywhere in EN frame_banks")
	assert_false(JSON.stringify(vi_banks).to_lower().contains("băng giá"), "zero băng giá anywhere in VI frame_banks")

	# Direct grammar guard unit assertions
	assert_true(ProseComposer._has_frame_word_echo("As ridge mist shifted along the ridge,"), "catches ridge mist ... along the ridge echo")
	assert_true(ProseComposer._has_frame_word_echo("As pine fragrance curled through the pines,"), "catches pine ... pines echo")
	assert_true(
		ProseComposer._has_stacked_conjunction_or_dangling_opener(
			"Pale mountain haze lingered overhead while vowing to uphold the fallen master's legacy, Hàn Lập assumed the throne.",
			"Pale mountain haze lingered overhead while ",
			"vowing to uphold the fallen master's legacy, {actor} assumed the throne",
			"{frame}{core}."
		),
		"blocks dangling 'while vowing ...' opener"
	)
	assert_true(
		ProseComposer._has_stacked_conjunction_or_dangling_opener(
			"As Spirit Qi stirred across the hills, conquering banners marched as the ancient sect perished.",
			"As Spirit Qi stirred across the hills, ",
			"conquering banners marched as the ancient sect perished",
			"{frame}{core}."
		),
		"blocks stacked 'as ... as ...' clause opener"
	)

	# Sweep 200 seeds across succession, war, schism, and ruin to confirm 0 frost, 0 dangling while-vowing, 0 double while, 100% EN/VI parity!
	var cids := ["sect_succession", "war_declared", "sect_schism", "sect_shattered", "coloc_duel"]
	for i in 200:
		var cid: String = cids[i % cids.size()]
		var sl := {
			"actor": "Hàn Lập",
			"target": "Lệ Phi Vũ",
			"sect": "Thiên Xu Tông",
			"other_sect": "Lạc Hà Tông",
			"place": "Thanh Hà Trấn",
			"kind": ["violent", "relic", "doctrine", "war_defeat", "default"][i % 5],
			"outcome": "lethal" if cid == "coloc_duel" else "",
		}
		var eid: String = "c6_gram_%03d" % i
		var en_m: Dictionary = ProseComposer.compose_debug_indices(loc_en, cid, sl, eid, "en")
		var vi_m: Dictionary = ProseComposer.compose_debug_indices(loc_vi, cid, sl, eid, "vi")
		assert_eq(int(en_m.get("echo_try", -1)), int(vi_m.get("echo_try", -2)), "EN/VI echo_try parity on %s" % eid)
		var en_s: String = str(en_m.get("text", "")).to_lower()
		assert_false(en_s.contains("frost-rime"), "zero frost-rime in composed prose: %s" % en_s)
		assert_false(en_s.contains("while vowing") or en_s.contains("as vowing") or en_s.contains("while refusing"), "zero dangling conjunction+participle: %s" % en_s)
		assert_false(en_s.contains("ridge mist shifted along the ridge"), "zero ridge echo: %s" % en_s)
		assert_true(en_s.count(" while ") + (1 if en_s.begins_with("while ") else 0) <= 1, "zero stacked while...while: %s" % en_s)


func test_c6c_mortal_hook_en_l10n_and_pruned_gia_toc_fallback() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1390
	s.season = 1
	s.db.put("places", {"id": "l_1", "name": "Thanh Hà Trấn"})
	s.db.put("people", {
		"id": "p_muc",
		"name": "Mục Thanh Vân",
		"alive": true,
		"realm_index": 2,
		"stage": 1,
		"life_ledger": [
			{"y": 1365, "sn": 1, "kind": "lineage_founded", "detail": "blood:Gia Tộc Mục", "place_id": "l_1"},
			{"y": 1370, "sn": 2, "kind": "lineage_founded", "detail": "Gia Tộc Mục", "place_id": "l_1"},
		],
	})
	s.db.put("people", {"id": "p_b", "name": "Lâm Tĩnh", "alive": true, "realm_index": 1, "stage": 0})

	# 1a. Mortal hook event WITH l10n_domain/l10n_id metadata (`ev_ov_r09`).
	var ev_hook_meta := {
		"id": "e53244",
		"year": 1382,
		"season": 0,
		"type": "story",
		"text": "Mục Thanh Vân chăm sóc Lâm Tĩnh vượt qua cơn phản phệ tại Thanh Hà Trấn.",
		"people": ["p_muc", "p_b"],
		"places": ["l_1"],
		"data": {
			"template_id": "ev_ov_r09",
			"l10n_domain": "events_hooks",
			"l10n_id": "ev_ov_r09",
			"l10n_field": "log",
			"l10n_subs": {"root": "Mục Thanh Vân", "other": "Lâm Tĩnh", "place": "Thanh Hà Trấn"},
		},
	}
	var hook_en: String = QueryChronicle._render_event_display_text(s.db, ev_hook_meta, {"loc": loc_en, "locale": "en"}, "en", true)
	var hook_vi: String = QueryChronicle._render_event_display_text(s.db, ev_hook_meta, {"loc": loc_vi, "locale": "vi"}, "vi", false)
	assert_true(hook_en.contains("tended") and hook_en.contains("backlash"), "EN hook log resolves from en/events_hooks.json: %s" % hook_en)
	assert_false(_Soak._has_vi_diacritic_leak_in_en(hook_en, ["Mục Thanh Vân", "Lâm Tĩnh", "Thanh Hà Trấn"]), "EN hook log has 0 vi_in_en leaks: %s" % hook_en)
	assert_true(hook_vi.contains("chăm sóc") and hook_vi.contains("phản phệ"), "VI hook log stays Vietnamese: %s" % hook_vi)

	# 1b. Legacy/pruned raw Vietnamese hook event WITHOUT l10n_domain metadata.
	var ev_hook_raw := {
		"id": "e53244_raw",
		"year": 1383,
		"season": 0,
		"type": "story",
		"text": "Mục Thanh Vân chăm sóc Lâm Tĩnh vượt qua cơn phản phệ tại Thanh Hà Trấn.",
		"people": ["p_muc", "p_b"],
		"places": ["l_1"],
		"data": {},
	}
	var hook_raw_en: String = QueryChronicle._render_event_display_text(s.db, ev_hook_raw, {"loc": loc_en, "locale": "en"}, "en", true)
	assert_true(hook_raw_en.contains("tended to Lâm Tĩnh through a cultivation backlash at Thanh Hà Trấn"), "raw EN fallback translates phan phe hook cleanly: %s" % hook_raw_en)
	assert_false(_Soak._has_vi_diacritic_leak_in_en(hook_raw_en, ["Mục Thanh Vân", "Lâm Tĩnh", "Thanh Hà Trấn"]), "raw fallback has 0 vi_in_en leaks")

	# 2. Pruned life_ledger `blood:Gia Tộc Mục` and `Gia Tộc Mục` render as English House/Clan (ZERO "Gia Tộc" in EN!).
	var bio_en: Dictionary = QueryChronicle.biography(s, "p_muc", {"loc": loc_en, "locale": "en", "page_size": 50})
	var evs_en: Array = Array(bio_en.get("events", []))
	assert_eq(evs_en.size(), 2, "both pruned lineage_founded entries surfaced in biography")
	for raw_e in evs_en:
		var txt: String = str((raw_e as Dictionary).get("text", ""))
		assert_false(txt.to_lower().contains("gia tộc"), "EN biography must have ZERO 'Gia Tộc' leak: %s" % txt)
		assert_true(txt.contains("Mục"), "EN biography retains clan surname Mục: %s" % txt)
		assert_true(txt.contains("House of") or txt.contains("Clan"), "EN biography renders House/Clan format: %s" % txt)
		assert_false(_Soak._has_vi_diacritic_leak_in_en(txt, ["Mục Thanh Vân", "Mục", "Thanh Hà Trấn"]), "EN pruned lineage entry passes soak leak scan: %s" % txt)

	# 3. Verify soak scanner catches raw "Gia Tộc" leak if it ever appeared in EN!
	assert_true(_Soak._has_vi_diacritic_leak_in_en("Mục Thanh Vân founded Gia Tộc Mục.", ["Mục Thanh Vân", "Mục"]), "soak scanner flags 'Gia Tộc' in EN")


func test_c6c_realm_tiered_breakthroughs_batch_dedupe_and_soak_audit_gates() -> void:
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
	s.db.put("places", {"id": "l_1", "name": "Vân Tiêu Phong"})
	s.db.put("sects", {"id": "s_1", "name": "Thiên Xu Tông", "kind": "great", "leader_id": "p_lead"})
	s.db.put("people", {"id": "p_lead", "name": "Hàn Lập", "alive": true, "realm_index": 3, "stage": 2, "sect_id": "s_1", "sect_rank": "leader"})
	s.db.put("people", {"id": "p_low_cast", "name": "Tô Tuyết", "alive": false, "realm_index": 1, "stage": 2, "cast_key": "cast_low_1"})

	# 1. Realm-tiered breakthroughs: realm_index < 3 NEVER emit "sending tremors" / "chấn động",
	#    and 12 breakthroughs in the same tier produce high variety (not 1 repeated line!).
	for r_i in 5:
		var seen_en := {}
		var seen_vi := {}
		var tremor_cnt_en: int = 0
		var tremor_cnt_vi: int = 0
		for k in 24:
			var ev_bt := {
				"id": "e_c6_bt_%d_%02d" % [r_i, k],
				"year": 1350 + k,
				"season": k % 4,
				"type": "tick_breakthrough",
				"people": ["p_lead"],
				"data": {"a": "p_lead", "realm_index": r_i, "text_key": "history.tick_breakthrough"},
			}
			var en_t: String = QueryChronicle._render_event_display_text(s.db, ev_bt, {"loc": loc_en, "locale": "en"}, "en", true)
			var vi_t: String = QueryChronicle._render_event_display_text(s.db, ev_bt, {"loc": loc_vi, "locale": "vi"}, "vi", false)
			seen_en[en_t] = true
			seen_vi[vi_t] = true
			if en_t.to_lower().contains("sending tremors"):
				tremor_cnt_en += 1
			if vi_t.to_lower().contains("chấn động"):
				tremor_cnt_vi += 1
		assert_true(seen_en.size() >= 8, "tier %d EN breakthroughs are varied (got %d)" % [r_i, seen_en.size()])
		assert_true(seen_vi.size() >= 8, "tier %d VI breakthroughs are varied (got %d)" % [r_i, seen_vi.size()])
		if r_i < 3:
			assert_eq(tremor_cnt_en, 0, "tier %d EN breakthrough must NEVER say 'sending tremors'" % r_i)
			assert_eq(tremor_cnt_vi, 0, "tier %d VI breakthrough must NEVER say 'chấn động'" % r_i)
		else:
			assert_true(tremor_cnt_en <= 6, "tier %d EN breakthrough dilutes 'sending tremors' across 12 templates (got %d/24)" % [r_i, tremor_cnt_en])

	# 2. Zero [MISSING:history.tick_death] when rendering tick_death via QueryChronicle + Loc!
	var ev_td := {
		"id": "e_c6_td_1",
		"year": 1388,
		"season": 2,
		"type": "tick_death",
		"people": ["p_low_cast"],
		"data": {"a": "p_low_cast", "realm_index": 1, "cause": "old_age", "text_key": "history.tick_death", "text_params": {"a": "Tô Tuyết", "realm": "Trúc Cơ"}},
	}
	var td_en: String = QueryChronicle._render_event_display_text(s.db, ev_td, {"loc": loc_en, "locale": "en"}, "en", true)
	assert_false(td_en.contains("[MISSING:"), "tick_death EN must not contain [MISSING:]: %s" % td_en)
	assert_true(td_en.contains("Tô Tuyết") and td_en.contains("Foundation Establishment"), "tick_death EN resolves cleanly: %s" % td_en)

	# 3. Biography-level coda deduplication (`max_repeat_in_bio == 1`) with 100% EN<->VI parity!
	for bi in 14:
		s.db.log_event(
			1355 + bi * 2, bi % 4, "milestone_outcome", "", ["p_lead"], ["l_1"], [],
			{
				"prose": {
					"comp_id": "milestone_outcome",
					"slots": {"actor_id": "p_lead", "place_id": "l_1", "kind": "seclusion_trial", "outcome": "seclusion_insight"},
				}
			}
		)
	var bio_dedupe_en: Dictionary = QueryChronicle.biography(s, "p_lead", {"loc": loc_en, "locale": "en", "page_size": 50})
	var bio_dedupe_vi: Dictionary = QueryChronicle.biography(s, "p_lead", {"loc": loc_vi, "locale": "vi", "page_size": 50})
	var bio_en_texts: Array = []
	for re in Array(bio_dedupe_en.get("events", [])):
		bio_en_texts.append(str((re as Dictionary).get("text", "")))
	assert_eq(bio_en_texts.size(), Array(bio_dedupe_vi.get("events", [])).size(), "EN/VI biography event count parity")
	var bio_cl: Dictionary = _Soak._audit_clause_repetition(bio_en_texts)
	assert_true(int(bio_cl["max_coda_repeat"]) <= 1, "single biography must have max_coda_repeat <= 1 (got %d: %s)" % [int(bio_cl["max_coda_repeat"]), str(bio_cl["top_repeated_clause"])])

	# 4. Top-50 exclusion of low-realm cast peaceful death + raw system strings + batch coda dedupe <= 2!
	s.db.log_event(1385, 1, "tick_death", "", ["p_low_cast"], [], [], {"a": "p_low_cast", "realm_index": 1, "cause": "old_age"})
	s.db.log_event(1392, 0, "story", "Unformatted Title — Choice: thành công", ["p_lead"], [], [], {})
	s.db.log_event(1393, 0, "history", "Bare Title", ["p_lead"], [], [], {})
	var hl_c6: Dictionary = GameQuery.world_headlines(s, {"limit": 50, "locale": "en", "loc": loc_en})
	var hl_texts: Array = []
	for raw_h in Array(hl_c6.get("items", [])):
		var hd: Dictionary = raw_h as Dictionary
		var ht: String = str(hd.get("text", ""))
		hl_texts.append(ht)
		assert_false(str(hd.get("type", "")) == "tick_death" and Array(hd.get("people", [])).has("p_low_cast"), "sub-KD peaceful cast death excluded from Top 50")
		assert_false(str(hd.get("type", "")) == "story", "player story choice stub excluded from Top 50")
		assert_false(ht == "Bare Title", "bare unformatted title excluded from Top 50")
	var hl_cl: Dictionary = _Soak._audit_clause_repetition(hl_texts)
	assert_true(int(hl_cl["max_coda_repeat"]) <= 2, "Top 50 headlines must have max_coda_repeat <= 2 (got %d)" % int(hl_cl["max_coda_repeat"]))

	# 5. Soak upgraded relationship integrity gates: sworn_and_disciple, overlapping_marriage, unexplained_remarriage!
	var db_rel := WorldDB.new()
	db_rel.put("people", {"id": "p_main", "name": "Chủ Nhân", "alive": true})
	db_rel.put("people", {"id": "p_sp1", "name": "Phu Nhân Một", "alive": true})
	db_rel.put("people", {"id": "p_sp2", "name": "Phu Nhân Hai", "alive": true})
	db_rel.put("people", {"id": "p_swd", "name": "Nghĩa Đệ", "alive": true})
	var bad_rel_bio := {
		"events": [
			{"id": "e1", "year": 1220, "season": 0, "type": "sworn_bond", "people": ["p_main", "p_swd"], "data": {}},
			{"id": "e2", "year": 1222, "season": 0, "type": "disciple", "people": ["p_main", "p_swd"], "data": {}},
			{"id": "e3", "year": 1230, "season": 0, "type": "tick_npc_marriage", "people": ["p_main", "p_sp1"], "data": {}},
			{"id": "e4", "year": 1245, "season": 0, "type": "tick_npc_marriage", "people": ["p_main", "p_sp2"], "data": {}},
		],
		"ties": [],
	}
	var bad_rel_res: Dictionary = _Soak._audit_biography_relationship_integrity(db_rel, bad_rel_bio, "p_main")
	assert_eq(int(bad_rel_res["sworn_and_disciple_violations"]), 1, "detects sworn_and_disciple_violations")
	assert_eq(int(bad_rel_res["overlapping_marriage_violations"]), 1, "detects overlapping_marriage_violations")
	assert_eq(int(bad_rel_res["unexplained_remarriage_violations"]), 1, "detects unexplained_remarriage_violations")

	# Valid widowed remarriage passes with 0 overlapping & 0 unexplained remarriages!
	db_rel.put("people", {"id": "p_sp1_dead", "name": "Cố Phu Nhân", "alive": false, "death_year": 1240})
	var good_remar_bio := {
		"events": [
			{"id": "e10", "year": 1220, "season": 0, "type": "tick_npc_marriage", "people": ["p_main", "p_sp1_dead"], "data": {}},
			{"id": "e11", "year": 1240, "season": 2, "type": "bereavement", "people": ["p_main", "p_sp1_dead"], "data": {"mem_kind": "bereavement"}},
			{"id": "e12", "year": 1250, "season": 1, "type": "tick_npc_marriage", "people": ["p_main", "p_sp2"], "data": {}},
		],
		"ties": [],
	}
	var good_rel_res: Dictionary = _Soak._audit_biography_relationship_integrity(db_rel, good_remar_bio, "p_main")
	assert_eq(int(good_rel_res["overlapping_marriage_violations"]), 0, "widowed remarriage has 0 overlapping_marriage_violations")
	assert_eq(int(good_rel_res["unexplained_remarriage_violations"]), 0, "widowed remarriage has 0 unexplained_remarriage_violations")


func test_c6c_h_stem_ge_089_en_and_vi_after_coda_and_succession_expansion() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var actors := ["Hàn Lập", "Mạc Vũ Hiên", "Tô Hàn Nguyệt", "Lâm Thanh Hư", "Diệp Cô Thành", "Thẩm Uyên"]
	var targets := ["Lệ Phi Vũ", "Công Tôn Nga", "Bạch Diệc Phong", "Trần Mặc Vân", "Ôn Độc Tâm", "Kỷ Vân Hạc"]
	var sects := ["Thiên Xu Tông", "Lạc Hà Tông", "Huyền Minh Tông", "Xích Diễm Môn", "Băng Tâm Cung", "Sương Tùng Các"]
	var places := ["Thanh Hà Trấn", "Cổ Chiến Trường", "Vân Tiêu Phong", "Ngọc Tuyền Cốc", "Hắc Phong Hạp", "Linh Vụ Sơn"]
	var mix_cids := ["coloc_duel", "coloc_bond", "coloc_betrayal", "arc_stage", "milestone_outcome", "memory_entry", "war_declared", "war_ended", "ruin_formed", "great_power_shift", "sect_schism", "sect_succession"]

	var en_lines: Array = []
	var vi_lines: Array = []
	var en_masked: Array = []
	var vi_masked: Array = []
	for j in 600:
		var cid2: String = mix_cids[j % mix_cids.size()]
		var eid2: String = "c6c_hstem_%04d" % j
		var sl2: Dictionary = {
			"actor": actors[j % actors.size()],
			"target": targets[(j + 1) % targets.size()],
			"sect": sects[j % sects.size()],
			"other_sect": sects[(j + 2) % sects.size()],
			"place": places[j % places.size()],
			"outcome": "seclusion_insight" if cid2 == "milestone_outcome" else ("victory" if (j % 2 == 0) else "lethal"),
			"kind": "default",
		}
		var e2: String = ProseComposer.compose_for_locale(loc_en, cid2, sl2, eid2, "en")
		var v2: String = ProseComposer.compose_for_locale(loc_vi, cid2, sl2, eid2, "vi")
		en_lines.append(e2)
		vi_lines.append(v2)
		en_masked.append(ProseComposer.mask_proper_names(e2, sl2, loc_en, "en"))
		vi_masked.append(ProseComposer.mask_proper_names(v2, sl2, loc_vi, "vi"))
	var st_en: Dictionary = _Soak._measure_prose_corpus(en_lines, en_masked)
	var st_vi: Dictionary = _Soak._measure_prose_corpus(vi_lines, vi_masked)
	print("[C6-C] 600-ev mixed corpus: EN H_stem=%.4f (uniq=%d) | VI H_stem=%.4f (uniq=%d)" % [
		float(st_en["h_stem"]), int(st_en["unique_stems"]), float(st_vi["h_stem"]), int(st_vi["unique_stems"])
	])
	assert_true(float(st_en["h_stem"]) >= 0.890, "C6-C EN H_stem must be >= 0.890 (got %.4f)" % float(st_en["h_stem"]))
	assert_true(float(st_vi["h_stem"]) >= 0.890, "C6-C VI H_stem must be >= 0.890 (got %.4f)" % float(st_vi["h_stem"]))


func test_c6c_widowed_mourning_bank_and_sect_id_marriage_guard() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# 1. Dedicated 12-entry `cores_memory_entry.widowed` bank (1:1 EN<->VI parity, zero generic fallback).
	var en_doc: Dictionary = loc_en.load_overlay_document("prose_composer")
	var vi_doc: Dictionary = loc_vi.load_overlay_document("prose_composer")
	var en_w: Array = Array(Dictionary(Dictionary(en_doc.get("records", {})).get("cores_memory_entry", {})).get("widowed", []))
	var vi_w: Array = Array(Dictionary(Dictionary(vi_doc.get("records", {})).get("cores_memory_entry", {})).get("widowed", []))
	assert_eq(en_w.size(), 12, "EN cores_memory_entry.widowed must have 12 templates")
	assert_eq(vi_w.size(), 12, "VI cores_memory_entry.widowed must have 12 templates")

	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Thanh Hà Trấn"})
	db.put("sects", {"id": "s3", "name": "Phất Y Cốc"})
	db.put("sects", {"id": "s9", "name": "Lạc Hà Tông"})
	db.put("people", {"id": "p1116", "name": "Tang Kế Ti", "alive": true, "realm_index": 3, "cast_key": "ck_tkt", "location_id": "l1", "sect_id": "s3"})
	db.put("people", {"id": "p38", "name": "Liễu Thanh Yên", "alive": false, "death_year": 1379, "realm_index": 2, "location_id": "l1", "sect_id": "s9"})

	for mk_w in ["widowed", "spouse_died"]:
		for k in 6:
			var eid_w: String = "widow_c6c_%s_%d" % [mk_w, k]
			var en_line: String = QueryChronicle.compose_life_ledger_entry(
				db, db.peek_record("people", "p1116"), "p1116",
				{"y": 1379, "sn": 0, "kind": mk_w, "other_id": "p38", "other_name": "Liễu Thanh Yên", "place_id": "l1", "ev_id": eid_w},
				{"loc": loc_en, "locale": "en"}, "en"
			)
			var vi_line: String = QueryChronicle.compose_life_ledger_entry(
				db, db.peek_record("people", "p1116"), "p1116",
				{"y": 1379, "sn": 0, "kind": mk_w, "other_id": "p38", "other_name": "Liễu Thanh Yên", "place_id": "l1", "ev_id": eid_w},
				{"loc": loc_vi, "locale": "vi"}, "vi"
			)
			assert_true(en_line.contains("Tang Kế Ti") and en_line.contains("Liễu Thanh Yên"), "EN widowed prose names both spouses: %s" % en_line)
			assert_true(vi_line.contains("Tang Kế Ti") and vi_line.contains("Liễu Thanh Yên"), "VI widowed prose names both spouses: %s" % vi_line)
			assert_false(en_line.contains("kept a sharp personal memory") or en_line.contains("formative turning point"), "EN widowed never falls back to default memory prose: %s" % en_line)
			assert_false(vi_line.contains("lưu giữ một ký ức") or vi_line.contains("dấu mốc quan trọng"), "VI widowed never falls back to default memory prose: %s" % vi_line)

	# 2. Sect IDs (`s3`, `s9`) MUST NEVER be recorded as `dao_lu_bond` / `marriage` spouses or trigger false overlaps.
	assert_false(
		NpcMemories.record_memory(db, "p1116", "dao_lu_bond", "ev_bad_sect", "mem.dao_lu_bond", {"other_id": "s3", "target": "Phất Y Cốc"}, 1350, 0),
		"NpcMemories.record_memory rejects sect ID as dao_lu_bond partner"
	)
	assert_false(
		NpcMemories.append_life_ledger(db, "p1116", {"y": 1350, "sn": 0, "kind": "marriage", "other_id": "s9", "other_name": "Lạc Hà Tông", "ev_id": "ev_bad_ll"}),
		"NpcMemories.append_life_ledger rejects sect ID as marriage partner"
	)
	var court_bio := {
		"events": [
			{"id": "e_crt_1", "year": 1226, "season": 0, "type": "dao_lu", "people": ["p1116", "p38", "s3", "s9"], "data": {"outcome": "dao_lu"}},
		],
		"ties": [],
	}
	var rel_crt: Dictionary = _Soak._audit_biography_relationship_integrity(db, court_bio, "p1116")
	assert_eq(int(rel_crt["overlapping_marriage_violations"]), 0, "mixed people+sect courtship event produces 0 overlapping_marriage_violations")
	assert_eq(int(rel_crt["unexplained_remarriage_violations"]), 0, "mixed people+sect courtship event produces 0 unexplained_remarriage_violations")


# ---------------------------------------------------------------------------
# Cycle 7 — Lane C7-C Verification Tests (All 8 Required Fixes)
# ---------------------------------------------------------------------------


func test_c7c_zero_en_semicolon_participle_across_600_composed_events() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var semi_ing_re := RegEx.new()
	semi_ing_re.compile(";\\s+(?:[a-z]+ly\\s+)?[a-z]+ing\\b")

	var actors := ["Hàn Lập", "Mạc Vũ Hiên", "Tô Hàn Nguyệt", "Lâm Thanh Hư", "Tang Kế Ti", "Hạ Hầu Minh"]
	var targets := ["Lệ Phi Vũ", "Công Tôn Nga", "Bạch Diệc Phong", "Trần Mặc Vân", "Liễu Thanh Yên", "Kỷ Vân Hạc"]
	var sects := ["Thiên Xu Tông", "Lạc Hà Tông", "Huyền Minh Tông", "Xích Diễm Môn", "Băng Tâm Cung", "Sương Tùng Các"]
	var places := ["Thanh Hà Trấn", "Cổ Chiến Trường", "Vân Tiêu Phong", "Ngọc Tuyền Cốc", "Hắc Phong Hạp", "Linh Vụ Sơn"]
	var cids := [
		"coloc_duel", "coloc_bond", "coloc_betrayal", "arc_stage", "arc_climax",
		"milestone_outcome", "memory_entry", "war_declared", "war_ended",
		"ruin_formed", "great_power_shift", "sect_schism", "sect_shattered",
		"sect_succession", "lineage_founded", "artifact_chronicle",
	]

	var semi_ing_hits: int = 0
	var oxymoron_hits: int = 0
	var vi_slang_hits: int = 0
	for i in 600:
		var cid: String = cids[i % cids.size()]
		var eid: String = "c7c_600_%04d" % i
		var sl := {
			"actor": actors[i % actors.size()],
			"target": targets[(i + 1) % targets.size()],
			"sect": sects[i % sects.size()],
			"other_sect": sects[(i + 2) % sects.size()],
			"place": places[i % places.size()],
			"item": "Cửu Tiêu Kiếm",
			"realm_index": i % 5,
			"outcome": "upset" if (cid == "coloc_duel" and i % 3 == 0) else ("looted" if cid == "artifact_chronicle" else ("victory" if i % 2 == 0 else "lethal")),
			"kind": "sect_shattered" if cid == "great_power_shift" else ("border" if cid == "war_declared" else "default"),
		}
		var en_m: Dictionary = ProseComposer.compose_debug_indices(loc_en, cid, sl, eid, "en")
		var vi_m: Dictionary = ProseComposer.compose_debug_indices(loc_vi, cid, sl, eid, "vi")
		assert_eq(int(en_m.get("echo_try", -1)), int(vi_m.get("echo_try", -2)), "C7-C EN/VI echo_try parity on %s" % eid)
		var en_s: String = str(en_m.get("text", ""))
		var vi_s: String = str(vi_m.get("text", ""))
		if semi_ing_re.search(en_s.to_lower()) != null or _Soak._has_en_semicolon_participle(en_s):
			semi_ing_hits += 1
		if en_s.to_lower().contains("steady gallery lamps flickered"):
			oxymoron_hits += 1
		if _Soak._has_vi_slang_leak(vi_s):
			vi_slang_hits += 1

	assert_eq(semi_ing_hits, 0, "C7-C MUST produce 0 '; ...ing' grammar errors across 600 composed EN events (got %d)" % semi_ing_hits)
	assert_eq(oxymoron_hits, 0, "C7-C MUST produce 0 'Steady gallery lamps flickered' oxymorons")
	assert_eq(vi_slang_hits, 0, "C7-C MUST produce 0 VI slang ('lật kèo'/'khai hỏa') hits across 600 VI events")

	# Direct check on raw VI JSON bank for zero slang & zero oxymoron in EN JSON.
	var en_raw: String = JSON.stringify(loc_en.load_overlay_document("prose_composer", "en")["records"]).to_lower()
	var vi_raw: String = JSON.stringify(loc_vi.load_overlay_document("prose_composer", "vi")["records"]).to_lower()
	assert_false(vi_raw.contains("lật kèo"), "vi/prose_composer.json has zero 'lật kèo'")
	assert_false(vi_raw.contains("khai hỏa"), "vi/prose_composer.json has zero 'khai hỏa'")
	assert_false(en_raw.contains("broken shields and cold silence"), "en/prose_composer.json rewrote passive 'broken shields' lethal duel")


func test_c7c_zero_nhat_mach_leaks_and_house_of_surname_unification() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# 1. Inline EN localization converts Nhất Mạch, Huyết Mạch, Sư Môn cleanly.
	assert_eq(
		ProseComposer.localize_inline_vi_terms_en("Tang Kế Ti founded Tang Kế Ti Nhất Mạch at Thanh Hà Trấn."),
		"Tang Kế Ti founded Tang Kế Ti Inheritance at Thanh Hà Trấn.",
		"localize_inline_vi_terms_en converts 'Nhất Mạch' -> 'Inheritance'"
	)
	assert_eq(
		ProseComposer.localize_inline_vi_terms_en("Hạ Hầu Minh established Hạ Hầu Huyết Mạch and Lâm Sư Môn."),
		"Hạ Hầu Minh established Hạ Hầu Bloodline and Lâm Inheritance.",
		"localize_inline_vi_terms_en converts 'Huyết Mạch' -> 'Bloodline' and 'Sư Môn' -> 'Inheritance'"
	)

	# 2. `lineage_blood_formats` uses {surname} (including compound surnames like Hạ Hầu!).
	var bl_tang := {"actor": "Tang Kế Ti", "kind": "blood", "lineage_parts": {"founder": "Tang Kế Ti", "kind": "blood", "style": 0}}
	var bl_hahau := {"actor": "Hạ Hầu Minh", "kind": "blood", "lineage_parts": {"founder": "Hạ Hầu Minh", "kind": "blood", "style": 0}}
	var en_tang: String = ProseComposer.compose_for_locale(loc_en, "lineage_founded", bl_tang, "c7_bl_tang", "en")
	var vi_tang: String = ProseComposer.compose_for_locale(loc_vi, "lineage_founded", bl_tang, "c7_bl_tang", "vi")
	var en_hh: String = ProseComposer.compose_for_locale(loc_en, "lineage_founded", bl_hahau, "c7_bl_hh", "en")
	var vi_hh: String = ProseComposer.compose_for_locale(loc_vi, "lineage_founded", bl_hahau, "c7_bl_hh", "vi")
	assert_true(en_tang.contains("House of Tang"), "EN blood house uses surname 'House of Tang': %s" % en_tang)
	assert_false(en_tang.contains("House of Tang Kế Ti"), "EN blood house must not use full personal name: %s" % en_tang)
	assert_true(vi_tang.contains("Gia Tộc Tang"), "VI blood house uses surname 'Gia Tộc Tang': %s" % vi_tang)
	assert_true(en_hh.contains("House of Hạ Hầu"), "EN blood house preserves compound surname 'House of Hạ Hầu': %s" % en_hh)
	assert_true(vi_hh.contains("Gia Tộc Hạ Hầu"), "VI blood house preserves compound surname 'Gia Tộc Hạ Hầu': %s" % vi_hh)

	# 3. Pruned `life_ledger` `su_mon:` and `blood:` entries NEVER leak 'Nhất Mạch' / 'Huyết Mạch' in EN!
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1390
	s.season = 1
	s.db.put("places", {"id": "l_1", "name": "Thanh Hà Trấn"})
	s.db.put("people", {
		"id": "p_tang",
		"name": "Tang Kế Ti",
		"alive": true,
		"realm_index": 3,
		"stage": 1,
		"life_ledger": [
			{"y": 1350, "sn": 0, "kind": "lineage_founded", "detail": "su_mon:Tang Kế Ti Nhất Mạch", "place_id": "l_1"},
			{"y": 1358, "sn": 2, "kind": "lineage_founded", "detail": "blood:Tang Kế Ti Huyết Mạch", "place_id": "l_1"},
			{"y": 1364, "sn": 1, "kind": "lineage_founded", "detail": "Tang Kế Ti Sư Môn", "place_id": "l_1"},
		],
	})
	var bio_en: Dictionary = QueryChronicle.biography(s, "p_tang", {"loc": loc_en, "locale": "en", "page_size": 50})
	assert_eq(Array(bio_en.get("events", [])).size(), 3, "all 3 pruned lineage entries surfaced")
	for raw_e in Array(bio_en.get("events", [])):
		var txt: String = str((raw_e as Dictionary).get("text", ""))
		assert_false(txt.to_lower().contains("nhất mạch"), "EN pruned ledger has zero 'Nhất Mạch': %s" % txt)
		assert_false(txt.to_lower().contains("huyết mạch"), "EN pruned ledger has zero 'Huyết Mạch': %s" % txt)
		assert_false(txt.to_lower().contains("sư môn"), "EN pruned ledger has zero 'Sư Môn': %s" % txt)
		assert_false(_Soak._has_vi_diacritic_leak_in_en(txt, ["Tang Kế Ti", "Tang", "Thanh Hà Trấn"]), "EN pruned lineage passes strict soak leak scan: %s" % txt)

	# 4. Soak scanner catches raw Nhất Mạch / Huyết Mạch / Sư Môn leaks in EN!
	assert_true(_Soak._has_vi_diacritic_leak_in_en("Tang Kế Ti founded Tang Kế Ti Nhất Mạch.", ["Tang Kế Ti"]), "soak scanner flags 'Nhất Mạch'")
	assert_true(_Soak._has_vi_diacritic_leak_in_en("Hạ Hầu Minh founded Hạ Hầu Huyết Mạch.", ["Hạ Hầu Minh"]), "soak scanner flags 'Huyết Mạch'")
	assert_true(_Soak._has_vi_diacritic_leak_in_en("Lâm Thanh Hư founded Lâm Sư Môn.", ["Lâm Thanh Hư"]), "soak scanner flags 'Sư Môn'")


func test_c7c_event_fitted_codas_openers_inflections_and_widened_echo_guard() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# 1. Shattered-sect `great_power_shift(kind="sect_shattered")` MUST route to somber mood (never "within the sect" politics!).
	for i in 40:
		var m_sh: Dictionary = ProseComposer.compose_debug_indices(
			loc_en, "great_power_shift", {"sect": "Huyền Minh Tông", "kind": "sect_shattered"}, "c7_shat_%02d" % i, "en"
		)
		var m_sh_vi: Dictionary = ProseComposer.compose_debug_indices(
			loc_vi, "great_power_shift", {"sect": "Huyền Minh Tông", "kind": "sect_shattered"}, "c7_shat_%02d" % i, "vi"
		)
		assert_eq(str(m_sh.get("mood_cat", "")), "somber", "great_power_shift(sect_shattered) gets somber mood")
		assert_eq(int(m_sh.get("echo_try", -1)), int(m_sh_vi.get("echo_try", -2)), "shattered-sect EN/VI echo_try parity")
		assert_false(str(m_sh.get("text", "")).to_lower().contains("within the sect"), "shattered sect never gets 'within the sect' political coda: %s" % str(m_sh.get("text", "")))

	# 2. Seclusion codas NEVER pull general social-encounter codas ("brief encounter").
	for i in 60:
		var en_sec: String = ProseComposer.compose_for_locale(
			loc_en, "milestone_outcome",
			{"actor": "Tô Hàn Nguyệt", "kind": "seclusion_trial", "outcome": "seclusion_insight"},
			"c7_secl_%02d" % i, "en"
		)
		assert_false(en_sec.to_lower().contains("brief encounter"), "seclusion never gets 'brief encounter' coda: %s" % en_sec)

	# 3. Violent clashes NEVER get "During a brief lull" calm openers.
	for i in 60:
		var en_war: String = ProseComposer.compose_for_locale(
			loc_en, "war_declared", {"sect": "Thiên Xu Tông", "other_sect": "Lạc Hà Tông", "kind": "border"}, "c7_v_war_%02d" % i, "en"
		)
		assert_false(en_war.to_lower().contains("brief lull"), "war_declared never gets 'brief lull' opener: %s" % en_war)

	# 4. Alchemy concoctions NEVER get talisman-ink openers.
	for i in 60:
		var en_alc: String = ProseComposer.compose_for_locale(
			loc_en, "milestone_outcome",
			{"actor": "Hàn Lập", "kind": "alchemy_grand_concoction", "outcome": "grand_concoction"},
			"c7_alc_%02d" % i, "en"
		)
		assert_false(en_alc.to_lower().contains("talisman paper"), "alchemy never gets talisman-ink opener: %s" % en_alc)

	# 5. Mourning (`widowed`), wedding (`dao_lu`), and natural handover (`sect_succession`) suppress
	#    realm-pressure, cold martial ("without wasting a single motion"), and wrong-subject "leaving behind kin".
	for i in 40:
		var en_wid: String = ProseComposer.compose_for_locale(
			loc_en, "memory_entry",
			{"actor": "Tang Kế Ti", "target": "Liễu Thanh Yên", "mem_kind": "widowed", "realm_index": 2},
			"c7_wid_%02d" % i, "en"
		)
		assert_false(en_wid.to_lower().contains("radiating the condensed pressure"), "widowed never gets realm-pressure inflection: %s" % en_wid)
		assert_false(en_wid.to_lower().contains("without wasting a single motion"), "widowed never gets cold martial inflection: %s" % en_wid)
		assert_false(en_wid.to_lower().contains("leaving behind kin"), "widowed never gets wrong-subject 'leaving behind kin': %s" % en_wid)

		var en_wed: String = ProseComposer.compose_for_locale(
			loc_en, "coloc_bond",
			{"actor": "Hàn Lập", "target": "Nam Cung Uyển", "outcome": "dao_lu", "tie_kind": "dao_lu", "realm_index": 2},
			"c7_wed_%02d" % i, "en"
		)
		assert_false(en_wed.to_lower().contains("radiating the condensed pressure"), "wedding never gets realm-pressure inflection: %s" % en_wed)
		assert_false(en_wed.to_lower().contains("without wasting a single motion"), "wedding never gets cold martial inflection: %s" % en_wed)

		var en_hand: String = ProseComposer.compose_for_locale(
			loc_en, "sect_succession",
			{"actor": "Hàn Lập", "sect": "Thiên Xu Tông", "kind": "natural", "realm_index": 2},
			"c7_hand_%02d" % i, "en"
		)
		assert_false(en_hand.to_lower().contains("without wasting a single motion"), "sect handover never gets 'without wasting a single motion': %s" % en_hand)

	# 6. Betrayer paths NEVER render "vowing to repay the injury".
	for i in 40:
		var en_gr: String = ProseComposer.compose_for_locale(
			loc_en, "coloc_betrayal", {"actor": "Lâm Mặc", "target": "Tô Thanh", "outcome": "grudge"}, "c7_gr_%02d" % i, "en"
		)
		assert_false(en_gr.to_lower().contains("vowing to repay the injury"), "betrayal grudge never renders 'vowing to repay the injury': %s" % en_gr)

	# 7. Widened `has_word_echo` catches `crags ... crags` at distance 4 and 6, plus explicit stem collision pairs!
	assert_true(ProseComposer.has_word_echo("Over crane-perched crags shadowed by tall crags."), "catches crags...crags at distance 4")
	assert_true(ProseComposer.has_word_echo("Ancient crags rose quietly above the northern crags."), "catches crags...crags at distance 6")
	assert_true(ProseComposer.has_word_echo("A solitary cultivator sought deep solitude."), "catches solitary/solitude stem collision")
	assert_true(ProseComposer.has_word_echo("Silent halls sank into cold silence."), "catches silent/silence stem collision")
	assert_true(ProseComposer.has_word_echo("Quiet footsteps moved quietly past."), "catches quiet/quietly stem collision")
	assert_true(ProseComposer.has_word_echo("Mist gathered over misty valleys."), "catches mist/misty stem collision")
	assert_true(ProseComposer.has_word_echo("The ridge stretched along ridged peaks."), "catches ridge/ridged stem collision")


func test_c7c_canonical_qi_refining_upgraded_duel_artifact_and_pre_y1200_spouse_anchor() -> void:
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
	s.db.put("people", {"id": "p_a", "name": "Hàn Lập", "alive": true, "realm_index": 0, "stage": 1, "location_id": "l_1"})
	s.db.put("people", {"id": "p_b", "name": "Lệ Phi Vũ", "alive": true, "realm_index": 2, "stage": 0, "location_id": "l_1"})
	s.db.put("people", {
		"id": "p_widower",
		"name": "Tang Kế Ti",
		"alive": true,
		"realm_index": 3,
		"stage": 1,
		"initial_spouse_id": "p_late_sp",
		"life_ledger": [
			{"y": 1248, "sn": 2, "kind": "widowed", "other_id": "p_late_sp", "other_name": "Liễu Thanh Yên", "place_id": "l_1"},
		],
	})
	s.db.put("people", {"id": "p_late_sp", "name": "Liễu Thanh Yên", "alive": false, "death_year": 1248, "realm_index": 2})

	# 1. Canonical EN Realm-0 is "Qi Refining" everywhere in QueryChronicle & ProseComposer.
	assert_eq(QueryChronicle.format_realm_label(gd, 0, 1, true), "Qi Refining · Mid", "format_realm_label uses canonical Qi Refining")
	var ev_bt0 := {"id": "e_c7_bt0", "year": 1350, "season": 0, "type": "tick_breakthrough", "people": ["p_a"], "data": {"a": "p_a", "realm_index": 0}}
	var bt0_en: String = QueryChronicle._render_event_display_text(s.db, ev_bt0, {"loc": loc_en, "locale": "en"}, "en", true)
	assert_true(bt0_en.contains("Qi Refining") and not bt0_en.contains("Qi Condensation"), "Realm-0 breakthrough uses Qi Refining: %s" % bt0_en)

	# 2. Upgraded `tick_duel` and `artifact_looted` produce varied literary chronicle prose (no bare stubs!).
	var td_seen := {}
	var al_seen := {}
	for i in 5:
		var ev_td := {
			"id": "e_c7_duel_%d" % i,
			"year": 1360 + i,
			"season": i % 4,
			"type": "tick_duel",
			"people": ["p_a", "p_b"],
			"places": ["l_1"],
			"data": {"refs": {"a": "p_a", "b": "p_b", "winner": "p_a", "place": "l_1"}},
		}
		var td_en: String = QueryChronicle._render_event_display_text(s.db, ev_td, {"loc": loc_en, "locale": "en"}, "en", true)
		assert_false(td_en.contains("clashed in a duel"), "tick_duel upgraded past bare stub: %s" % td_en)
		assert_true(td_en.contains("Hàn Lập") and td_en.contains("Lệ Phi Vũ"), "tick_duel names both combatants: %s" % td_en)
		td_seen[td_en] = true

		var ev_al := {
			"id": "e_c7_art_%d" % i,
			"year": 1370 + i,
			"season": i % 4,
			"type": "artifact_looted",
			"people": ["p_a", "p_b"],
			"places": ["l_1"],
			"data": {"text_params": {"actor": "Hàn Lập", "from": "Lệ Phi Vũ", "item": "Cửu Tiêu Kiếm"}},
		}
		var al_en: String = QueryChronicle._render_event_display_text(s.db, ev_al, {"loc": loc_en, "locale": "en"}, "en", true)
		var al_vi: String = QueryChronicle._render_event_display_text(s.db, ev_al, {"loc": loc_vi, "locale": "vi"}, "vi", false)
		assert_false(al_en.contains("seized the legendary artifact"), "artifact_looted upgraded past bare stub: %s" % al_en)
		assert_true(al_en.contains("Hàn Lập") and al_en.contains("Lệ Phi Vũ"), "artifact_looted EN names both actors: %s" % al_en)
		assert_true(al_vi.contains("Hàn Lập") and al_vi.contains("Lệ Phi Vũ"), "artifact_looted VI names both actors: %s" % al_vi)
		al_seen[al_en] = true
	assert_true(td_seen.size() >= 4, "5 tick_duel events produce varied literary EN prose (got %d)" % td_seen.size())
	assert_true(al_seen.size() >= 4, "5 artifact_looted events produce varied literary EN prose (got %d)" % al_seen.size())

	# 3. Pre-Y1200 Spouse Bio Anchor Fallback: widowed without prior marriage prepends opening anchor!
	var bio_wid_en: Dictionary = QueryChronicle.biography(s, "p_widower", {"loc": loc_en, "locale": "en", "page_size": 20})
	var bio_wid_vi: Dictionary = QueryChronicle.biography(s, "p_widower", {"loc": loc_vi, "locale": "vi", "page_size": 20})
	var evs_w_en: Array = Array(bio_wid_en.get("events", []))
	var evs_w_vi: Array = Array(bio_wid_vi.get("events", []))
	assert_eq(evs_w_en.size(), 2, "pre-Y1200 spouse anchor prepended before widowed entry")
	assert_eq(str((evs_w_en[0] as Dictionary).get("text", "")), "Tang Kế Ti began the chronicle wed to Dao companion Liễu Thanh Yên.", "EN pre-Y1200 spouse anchor text")
	assert_eq(str((evs_w_vi[0] as Dictionary).get("text", "")), "Tang Kế Ti mở đầu truyện ký khi đã kết đạo lữ cùng Liễu Thanh Yên.", "VI pre-Y1200 spouse anchor text")
	assert_eq(str((evs_w_en[1] as Dictionary).get("type", "")), "widowed", "widowed entry follows the pre-Y1200 spouse anchor")
	var rel_wid: Dictionary = _Soak._audit_biography_relationship_integrity(s.db, bio_wid_en, "p_widower")
	assert_eq(int(rel_wid["overlapping_marriage_violations"]), 0, "anchored widowed bio has 0 overlapping_marriage_violations")
	assert_eq(int(rel_wid["duplicate_same_spouse_marriages"]), 0, "anchored widowed bio has 0 duplicate_same_spouse_marriages")

	# 4. Read-time polish for `scenario.cl_war_03.deep_rescue` replaces unfulfilled-oath wording & aligns VI!
	var ev_dr := {
		"id": "e_c7_dr",
		"year": 1380,
		"season": 1,
		"type": "cast_life",
		"text": "Lệ Phi Vũ bị vòng vây địch cắt đứt đường lui gần Thanh Hà Trấn. Không đợi lệnh rút, Hàn Lập một mình xuyên phá ba lớp tuần tiễu đưa Lệ Phi Vũ trở về đại doanh bình an, tạo nên món nợ sinh tử xứng đáng kết nghĩa.",
		"data": {
			"text_en": "Cut off behind enemy lines near Thanh Hà Trấn, Lệ Phi Vũ faced capture until Hàn Lập carved through three patrol rings alone to bring Lệ Phi Vũ back alive, forging a life-debt ripe for a sworn oath.",
		},
	}
	var dr_en: String = QueryChronicle._render_event_display_text(s.db, ev_dr, {"loc": loc_en, "locale": "en"}, "en", true)
	var dr_vi: String = QueryChronicle._render_event_display_text(s.db, ev_dr, {"loc": loc_vi, "locale": "vi"}, "vi", false)
	assert_true(dr_en.contains("sealing a life-debt neither cultivator would forget"), "EN deep_rescue replaces ripe-for-oath wording: %s" % dr_en)
	assert_false(dr_vi.contains("Không đợi lệnh rút"), "VI deep_rescue aligns single-sentence parity with EN: %s" % dr_vi)

	# 5. Soak strict lint helpers catch '; ...ing' and VI slang accurately!
	assert_true(_Soak._has_en_semicolon_participle("Hàn Lập prevailed; drawing measured appraisals."), "soak lint detects '; drawing'")
	assert_false(_Soak._has_en_semicolon_participle("Hàn Lập prevailed, drawing measured appraisals."), "soak lint passes ', drawing'")
	assert_true(_Soak._has_vi_slang_leak("Màn lật kèo ngoạn mục."), "soak lint detects VI slang 'lật kèo'")
	assert_true(_Soak._has_vi_slang_leak("Hai tông khai hỏa chiến sự."), "soak lint detects VI slang 'khai hỏa'")
	assert_false(_Soak._has_vi_slang_leak("Đại Luyện Đan Lô khai hỏa thành công."), "soak lint exempts classical alchemy furnace 'khai hỏa'")
	assert_false(_Soak._has_vi_slang_leak("Hai tông khơi màn giao tranh."), "soak lint passes authentic Hán-Việt phrasing")

	# 6. Cycle 7c: Remarriage widowed row after an earlier marriage MUST NOT stamp a synthetic Y1200 anchor!
	s.db.put("people", {"id": "p_sp1", "name": "Cố Thê Nhất", "alive": false, "death_year": 1287, "realm_index": 2})
	s.db.put("people", {"id": "p_sp2", "name": "Kỷ Tùng Lâm", "alive": false, "death_year": 1392, "realm_index": 3})
	s.db.put("people", {
		"id": "p_remar", "name": "Nghê Khô Tuyền", "alive": true, "realm_index": 4, "stage": 0,
		"sect_id": "s1", "location_id": "l1", "born_year": 1190,
		"life_ledger": [
			{"y": 1246, "sn": 0, "kind": "marriage", "other_id": "p_sp1", "other_name": "Cố Thê Nhất", "place_id": "l1", "sect_id": "s1", "item_name": "", "detail": "", "ev_id": "e_rm1"},
			{"y": 1287, "sn": 1, "kind": "widowed", "other_id": "p_sp1", "other_name": "Cố Thê Nhất", "place_id": "l1", "sect_id": "s1", "item_name": "", "detail": "", "ev_id": "widowed:p_sp1:1287:1"},
			{"y": 1315, "sn": 2, "kind": "sworn_bond", "other_id": "p_sp2", "other_name": "Kỷ Tùng Lâm", "place_id": "l1", "sect_id": "s1", "item_name": "", "detail": "", "ev_id": "e164038"},
			{"y": 1392, "sn": 2, "kind": "widowed", "other_id": "p_sp2", "other_name": "Kỷ Tùng Lâm", "place_id": "l1", "sect_id": "s1", "item_name": "", "detail": "", "ev_id": "widowed:p_sp2:1392:2"},
		],
	})
	var bio_rm_en: Dictionary = QueryChronicle.biography(s, "p_remar", {"loc": loc_en, "locale": "en", "page_size": 20})
	var evs_rm: Array = Array(bio_rm_en.get("events", []))
	for rev in evs_rm:
		assert_false(str((rev as Dictionary).get("id", "")).begins_with("anchor:spouse:"), "remarriage widowed MUST NOT prepend Y1200 anchor: %s" % str(rev))
		if str((rev as Dictionary).get("type", "")) == "sworn_bond":
			assert_false(str((rev as Dictionary).get("text", "")).contains("Deity Transformation"), "Y1315 sworn_bond MUST NOT leak current Y1400 Deity Transformation realm: %s" % str((rev as Dictionary).get("text", "")))
	var rel_rm: Dictionary = _Soak._audit_biography_relationship_integrity(s.db, bio_rm_en, "p_remar")
	assert_eq(int(rel_rm["overlapping_marriage_violations"]), 0, "remarriage bio has 0 overlapping_marriage_violations")
	assert_eq(int(rel_rm["unexplained_remarriage_violations"]), 0, "remarriage bio has 0 unexplained_remarriage_violations")


# ---------------------------------------------------------------------------
# Cycle 8 — @helium-prose Verification Suite (All 7 Audit Fixes)
# ---------------------------------------------------------------------------


func test_c8_biography_v2_memories_zero_realm_leak_deduped_and_zero_repeats() -> void:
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
	s.db.put("places", {"id": "l_1", "name": "Thanh Hà Trấn"})
	s.db.put("people", {"id": "p_tgt_1", "name": "Lệ Phi Vũ", "alive": true, "realm_index": 1})
	s.db.put("people", {"id": "p_tgt_2", "name": "Trần Mặc Vân", "alive": true, "realm_index": 1})
	# Character is currently Core Formation (realm_index = 2), but holds 6 old duel_win memories
	# WITHOUT explicit realm_index on them — must NOT leak "Core Formation" or repeat "buoyed by confidence"!
	var mems: Array = []
	for i in 6:
		mems.append({
			"yr": 1240 + i * 5,
			"s": i % 4,
			"kind": "duel_win",
			"ref_id": "p_tgt_1" if (i % 2 == 0) else "p_tgt_2",
			"params": {},
		})
	# Add one memory WITH explicit realm_index = 1 (Foundation Establishment) to confirm explicit realms work.
	mems.append({
		"yr": 1293,
		"s": 1,
		"kind": "realm_breakthrough",
		"ref_id": "l_1",
		"realm_index": 1,
		"params": {},
	})
	# Duplicate identical memory entry (same kind + target) to confirm dedupe skips duplicates cleanly.
	mems.append({"yr": 1240, "s": 0, "kind": "duel_win", "ref_id": "p_tgt_1", "params": {}})
	s.db.put("people", {
		"id": "p_hero_c8",
		"name": "Hàn Lập",
		"alive": true,
		"realm_index": 2,
		"stage": 1,
		"location_id": "l_1",
		"memories": mems,
	})

	var bio_en: Dictionary = QueryGrandSim.character_biography_v2(s, "p_hero_c8", {"loc": loc_en, "locale": "en"})
	var bio_vi: Dictionary = QueryGrandSim.character_biography_v2(s, "p_hero_c8", {"loc": loc_vi, "locale": "vi"})
	var en_mems: Array = Array(bio_en.get("memories", []))
	var vi_mems: Array = Array(bio_vi.get("memories", []))
	assert_true(en_mems.size() >= 6, "retained distinct memories in Biography v2 EN (got %d)" % en_mems.size())
	assert_eq(en_mems.size(), vi_mems.size(), "EN/VI Biography v2 memory count parity")

	var seen_en_txt := {}
	var buoyed_hits: int = 0
	var core_form_leaks: int = 0
	var seen_vi_txt := {}
	var chang_quen_hits: int = 0
	for m_e in en_mems:
		var t_e: String = str((m_e as Dictionary).get("text", ""))
		var low_e: String = t_e.to_lower()
		assert_false(seen_en_txt.has(low_e), "no duplicate memory text in Biography v2 EN: %s" % t_e)
		seen_en_txt[low_e] = true
		if low_e.contains("buoyed by confidence"):
			buoyed_hits += 1
		if low_e.contains("core formation"):
			core_form_leaks += 1
	for m_v in vi_mems:
		var t_v: String = str((m_v as Dictionary).get("text", ""))
		var low_v: String = t_v.to_lower()
		assert_false(seen_vi_txt.has(low_v), "no duplicate memory text in Biography v2 VI: %s" % t_v)
		seen_vi_txt[low_v] = true
		if low_v.contains("chẳng quên ánh nhìn"):
			chang_quen_hits += 1
	assert_eq(core_form_leaks, 0, "old memories MUST NOT leak current Core Formation realm")
	assert_true(buoyed_hits <= 1, "'buoyed by confidence' must appear <= 1 time (got %d)" % buoyed_hits)
	assert_true(chang_quen_hits <= 1, "'chẳng quên ánh nhìn' must appear <= 1 time (got %d)" % chang_quen_hits)


func test_c8_zero_cac_nguoi_zero_double_through_zero_double_locative_zero_chained_dash_ing() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var en_rec: Dictionary = loc_en.load_overlay_document("prose_composer", "en")["records"] as Dictionary
	var vi_rec: Dictionary = loc_vi.load_overlay_document("prose_composer", "vi")["records"] as Dictionary

	# 1. JSON bank direct checks.
	var en_raw: String = JSON.stringify(en_rec).to_lower()
	var vi_raw: String = JSON.stringify(vi_rec).to_lower()
	assert_false(vi_raw.contains("các người"), "vi/prose_composer.json has ZERO 'Các người'")
	assert_false(vi_raw.contains("quanh vùng nơi"), "vi/prose_composer.json has ZERO 'quanh vùng nơi'")
	assert_false(en_raw.contains("through the valley,"), "en frame_banks[5].parts[2] replaced 'through the valley,'")
	assert_false(en_raw.contains("punching above modest qi refining standing"), "missing article 'a' restored")
	assert_eq(en_rec["lineage_blood_formats"], ["House of {surname}", "House of {surname}", "House of {surname}", "House of {surname}"], "EN blood lineage format unified to 'House of {surname}'")
	assert_eq((en_rec["frame_banks"][0]["parts"][0] as Array).size(), (vi_rec["frame_banks"][0]["parts"][0] as Array).size(), "frame_banks[0].parts[0] EN/VI parity")
	assert_false((vi_rec["frame_banks"][0]["parts"][0] as Array).has("Các"), "zero bare 'Các' in VI witness frame bank")
	assert_false((vi_rec["frame_banks"][0]["parts"][1] as Array).has("người canh gác"), "VI witness noun replaced 'người canh gác' with 'tuần thủ'")
	assert_eq((en_rec["art_prefixes"] as Array).size(), 24, "art_prefixes expanded to 24")
	assert_eq((en_rec["relic_cores"] as Array).size(), 24, "relic_cores expanded to 24")
	assert_eq((en_rec["art_prefixes"] as Array).size(), (vi_rec["art_prefixes"] as Array).size(), "art_prefixes EN/VI parity")
	assert_eq((en_rec["relic_cores"] as Array).size(), (vi_rec["relic_cores"] as Array).size(), "relic_cores EN/VI parity")

	# 2. Grammar & context gating sweep across 400 composed events with 100% EN<->VI index parity!
	var actors := ["Hàn Lập", "Mạc Vũ Hiên", "Tô Hàn Nguyệt", "Dương Tuân", "Sử Hoành Dực", "Vũ Văn Nhã"]
	var targets := ["Lệ Phi Vũ", "Tuyên Tố Hàn", "Kim Ngọc Khê", "Dụ Tĩnh Lưu"]
	var sects := ["Thiên Xu Tông", "Lạc Hà Tông", "Huyền Minh Tông"]
	var places := ["Thanh Hà Trấn", "Tuyến Thiên Hạp", "Nam Phố Đường", "Cổ Chiến Trường"]
	var cids := ["coloc_duel", "artifact_chronicle", "war_declared", "war_ended", "milestone_outcome", "memory_entry", "ruin_formed", "sect_shattered", "arc_climax", "lineage_founded"]
	for i in 400:
		var cid: String = cids[i % cids.size()]
		var sl := {
			"actor": actors[i % actors.size()],
			"target": targets[i % targets.size()],
			"sect": sects[i % sects.size()],
			"other_sect": sects[(i + 1) % sects.size()],
			"place": places[i % places.size()],
			"item": "Tĩnh Thủy Đạo Y",
			"realm_index": i % 5,
			"kind": "ruin_pilgrimage" if cid == "milestone_outcome" else ("blood" if cid == "lineage_founded" else "default"),
			"outcome": "ruin_pilgrimage" if cid == "milestone_outcome" else ("looted" if cid == "artifact_chronicle" else ("upset" if (cid == "coloc_duel" and i % 3 == 0) else ("lethal" if cid == "coloc_duel" else "truce"))),
			"mem_kind": "widowed" if cid == "memory_entry" else "",
			"lineage_parts": {"founder": actors[i % actors.size()], "kind": "blood", "style": i % 4},
		}
		var eid: String = "c8_sweep_%04d" % i
		var en_m: Dictionary = ProseComposer.compose_debug_indices(loc_en, cid, sl, eid, "en")
		var vi_m: Dictionary = ProseComposer.compose_debug_indices(loc_vi, cid, sl, eid, "vi")
		assert_eq(int(en_m.get("echo_try", -1)), int(vi_m.get("echo_try", -2)), "C8 EN/VI echo_try parity on %s" % eid)
		var en_s: String = str(en_m.get("text", ""))
		var vi_s: String = str(vi_m.get("text", ""))
		var en_l: String = en_s.to_lower()
		var vi_l: String = vi_s.to_lower()
		assert_false(_Soak._has_en_double_through(en_s), "zero double 'through ... through': %s" % en_s)
		assert_false(_Soak._has_en_chained_dash_participles(en_s), "zero chained '— -ing, -ing': %s" % en_s)
		assert_false(_Soak._has_vi_cac_nguoi(vi_s), "zero rude VI 'Các người': %s" % vi_s)
		assert_false(_Soak._has_vi_double_locative(vi_s), "zero VI double locative 'quanh vùng nơi': %s" % vi_s)
		if cid == "artifact_chronicle":
			assert_false(en_l.contains("healing pills"), "looted item never triggers healing-pill prices: %s" % en_s)
			assert_false(en_l.contains("scorched earth"), "looted item never triggers scorched earth: %s" % en_s)
		if cid == "war_ended" or (cid == "coloc_duel" and sl["outcome"] == "upset"):
			assert_false(en_l.contains("scorched earth"), "non-war concession/upset never triggers scorched earth: %s" % en_s)
		if cid == "war_declared":
			assert_false(en_l.contains("cautious counsel of seniors"), "macro war never triggers cautious counsel of seniors: %s" % en_s)
		if cid == "milestone_outcome" and sl["kind"] == "ruin_pilgrimage":
			assert_false(en_l.contains("among the elders of"), "ruin delve never triggers 'among the elders of': %s" % en_s)
		if cid == "memory_entry" and sl["mem_kind"] == "widowed":
			assert_false(en_l.contains("etching a grave warning"), "widowed never gets 'etching a grave warning': %s" % en_s)

	# 3. Widened echo stem detector catches 'unforgiving...unforgiving' and 'scars...scarred' > 6 words apart.
	assert_true(ProseComposer.has_word_echo("An unforgiving duel shattered pride across the stone arena, leaving an unforgiving chill."), "catches unforgiving echo across sentence")
	assert_true(ProseComposer.has_word_echo("Old scars lingered along the valley floor where lightning scarred the stone wall."), "catches scars/scarred echo across sentence")

	# 4. Soak lint helpers unit assertions.
	assert_true(_Soak._has_en_double_through("Near dawn through the valley, smoke rolled through broken gates."), "soak lint detects double through")
	assert_false(_Soak._has_en_double_through("Near dawn across the valley, smoke rolled through broken gates."), "soak lint passes single through")
	assert_true(_Soak._has_en_chained_dash_participles("He claimed the robe — balancing ambition with care, raising the price of pills."), "soak lint detects chained dash -ing, -ing")
	assert_false(_Soak._has_en_chained_dash_participles("Balancing ambition with care, he claimed the robe — raising the price of pills."), "soak lint passes non-chained dash participle")
	assert_true(_Soak._has_vi_cac_nguoi("Các người canh gác ghi nhận việc đó."), "soak lint detects VI 'Các người'")
	assert_true(_Soak._has_vi_double_locative("Đoạt bảo vật quanh vùng nơi Tuyến Thiên Hạp."), "soak lint detects VI 'quanh vùng nơi'")


func test_c8_paired_macro_headline_merging_and_h_stem_ge_090() -> void:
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
	s.db.put("places", {"id": "l_1", "name": "Thanh Hà Trấn"})
	s.db.put("sects", {"id": "s_tv", "name": "Thúy Vi Tông", "kind": "great"})
	s.db.put("sects", {"id": "s_dn", "name": "Đông Nguyệt Sơn Trang", "kind": "great"})
	s.db.put("people", {"id": "p_vv", "name": "Vũ Văn Nhã", "alive": true, "realm_index": 3, "sect_id": "s_tv"})

	# Emit all 4 paired duplicate event patterns in the exact same year/season:
	# Pair 1: sect_shattered + ruin_formed (Thúy Vi Tông, Y1388 Autumn)
	s.db.log_event(1388, 2, "great_power_shift", "", [], ["l_1"], ["s_tv"], {"news": true, "kind": "sect_shattered", "sect_id": "s_tv", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "sect_shattered", "sect_id": "s_tv"}}})
	s.db.log_event(1388, 2, "ruin_formed", "", [], ["l_1"], ["s_tv"], {"news": true, "sect_id": "s_tv", "place_id": "l_1", "prose": {"comp_id": "ruin_formed", "slots": {"kind": "fallen_great_sect", "sect_id": "s_tv", "place_id": "l_1"}}})
	# Pair 2: top6_enter + sect_promoted (Đông Nguyệt Sơn Trang, Y1353 Spring)
	s.db.log_event(1353, 0, "great_power_shift", "", [], [], ["s_dn"], {"news": true, "kind": "top6_enter", "sect_id": "s_dn", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "top6_enter", "sect_id": "s_dn"}}})
	s.db.log_event(1353, 0, "great_power_shift", "", [], [], ["s_dn"], {"news": true, "kind": "sect_promoted", "sect_id": "s_dn", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "sect_promoted", "sect_id": "s_dn"}}})
	# Pair 3: lineage_founded + milestone_outcome(founded_clan) (Vũ Văn Nhã, Y1400 Spring)
	s.db.log_event(1400, 0, "lineage_founded", "", ["p_vv"], ["l_1"], ["s_tv"], {"news": true, "prose": {"comp_id": "lineage_founded", "slots": {"actor_id": "p_vv", "kind": "blood", "lineage_parts": {"founder": "Vũ Văn Nhã", "kind": "blood", "style": 1}}}})
	s.db.log_event(1400, 0, "milestone_outcome", "", ["p_vv"], ["l_1"], ["s_tv"], {"news": true, "outcome": "founded_clan", "prose": {"comp_id": "milestone_outcome", "slots": {"actor_id": "p_vv", "outcome": "founded_clan", "kind": "found_branch_clan", "lineage_parts": {"founder": "Vũ Văn Nhã", "kind": "blood", "style": 1}}}})

	var hl_en: Dictionary = QueryChronicle.world_headlines(s, {"limit": 50, "year_min": 1350, "year_max": 1400, "loc": loc_en, "locale": "en"})
	var items_en: Array = Array(hl_en.get("items", []))
	assert_eq(items_en.size(), 3, "3 paired macro occurrences MUST merge down to 3 unique headlines (got %d)" % items_en.size())
	var dup_chk: Dictionary = _Soak._audit_duplicate_paired_top50(items_en)
	assert_eq(int(dup_chk["count"]), 0, "soak duplicate_paired checker reports 0 duplicates")

	# Verify H_stem >= 0.90 in BOTH EN and VI on 600-event mixed corpus!
	var actors := ["Hàn Lập", "Mạc Vũ Hiên", "Tô Hàn Nguyệt", "Lâm Thanh Hư", "Diệp Cô Thành", "Thẩm Uyên"]
	var targets := ["Lệ Phi Vũ", "Công Tôn Nga", "Bạch Diệc Phong", "Trần Mặc Vân", "Ôn Độc Tâm", "Kỷ Vân Hạc"]
	var sects := ["Thiên Xu Tông", "Lạc Hà Tông", "Huyền Minh Tông", "Xích Diễm Môn", "Băng Tâm Cung", "Sương Tùng Các"]
	var places := ["Thanh Hà Trấn", "Cổ Chiến Trường", "Vân Tiêu Phong", "Ngọc Tuyền Cốc", "Hắc Phong Hạp", "Linh Vụ Sơn"]
	var mix_cids := ["coloc_duel", "coloc_bond", "coloc_betrayal", "arc_stage", "milestone_outcome", "memory_entry", "war_declared", "war_ended", "ruin_formed", "great_power_shift", "sect_schism", "sect_succession"]
	var en_lines: Array = []
	var vi_lines: Array = []
	var en_masked: Array = []
	var vi_masked: Array = []
	for j in 600:
		var cid2: String = mix_cids[j % mix_cids.size()]
		var eid2: String = "c8_hstem_%04d" % j
		var sl2 := {
			"actor": actors[j % actors.size()],
			"target": targets[(j + 1) % targets.size()],
			"sect": sects[j % sects.size()],
			"other_sect": sects[(j + 2) % sects.size()],
			"place": places[j % places.size()],
			"outcome": "seclusion_insight" if cid2 == "milestone_outcome" else ("victory" if (j % 2 == 0) else "lethal"),
			"kind": "default",
		}
		var e2: String = ProseComposer.compose_for_locale(loc_en, cid2, sl2, eid2, "en")
		var v2: String = ProseComposer.compose_for_locale(loc_vi, cid2, sl2, eid2, "vi")
		en_lines.append(e2)
		vi_lines.append(v2)
		en_masked.append(ProseComposer.mask_proper_names(e2, sl2, loc_en, "en"))
		vi_masked.append(ProseComposer.mask_proper_names(v2, sl2, loc_vi, "vi"))
	var st_en: Dictionary = _Soak._measure_prose_corpus(en_lines, en_masked)
	var st_vi: Dictionary = _Soak._measure_prose_corpus(vi_lines, vi_masked)
	print("[C8] 600-ev mixed corpus: EN H_stem=%.4f (uniq=%d) | VI H_stem=%.4f (uniq=%d)" % [
		float(st_en["h_stem"]), int(st_en["unique_stems"]), float(st_vi["h_stem"]), int(st_vi["unique_stems"])
	])
	assert_true(float(st_en["h_stem"]) >= 0.900, "C8 EN H_stem must be >= 0.900 (got %.4f)" % float(st_en["h_stem"]))
	assert_true(float(st_vi["h_stem"]) >= 0.900, "C8 VI H_stem must be >= 0.900 (got %.4f)" % float(st_vi["h_stem"]))


func test_c9_parity_direction_gates_tie_end_recency_and_macro_ranking() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# 1. ItemFactory EN Sino-Vietnamese prefix localization (VI untouched).
	assert_eq(
		ItemFactory.localize_item_name("Lam Ngọc Jade Chip (Lam Ngọc Bội)", loc_en, "en", "ml-lam-ngoc-chip"),
		"Azure Jade Pendant (Lam Ngọc Bội)",
		"EN localizes untranslated Lam Ngọc prefix cleanly"
	)
	assert_eq(
		ItemFactory.localize_item_name("Lam Ngọc Jade Chip (Lam Ngọc Bội)", loc_vi, "vi", "ml-lam-ngoc-chip"),
		"Lam Ngọc Bội",
		"VI keeps pure Vietnamese item name intact"
	)

	# 2. True 1:1 EN<->VI template_ids parity on artifact_chronicle (#38 e245907) & loc_rel (#45 beyond vs nơi).
	var ac_slots := {"actor": "Phí Ngọc Thanh", "target": "Dương Hoài", "item": "Lam Ngọc Jade Chip (Lam Ngọc Bội)", "named_key": "ml-lam-ngoc-chip", "place": "Thúy Vi Tông", "outcome": "looted"}
	for i in 20:
		var eid_ac: String = "e24590%d" % i
		var en_m: Dictionary = ProseComposer.compose_debug_indices(loc_en, "artifact_chronicle", ac_slots, eid_ac, "en")
		var vi_m: Dictionary = ProseComposer.compose_debug_indices(loc_vi, "artifact_chronicle", ac_slots, eid_ac, "vi")
		assert_eq(en_m.get("template_ids", {}), vi_m.get("template_ids", {}), "1:1 EN/VI template_ids parity on artifact_chronicle %s" % eid_ac)
		assert_false(str(en_m.get("text", "")).contains("for their own"), "EN avoids 'for their own': %s" % str(en_m.get("text", "")))
		assert_false(str(en_m.get("text", "")).contains("Lam Ngọc Jade Chip"), "EN avoids untranslated Lam Ngọc Jade Chip")

	var en_locs: Array = (loc_en.load_overlay_document("prose_composer", "en")["records"] as Dictionary)["loc_phrases"]["inline"] as Array
	var vi_locs: Array = (loc_vi.load_overlay_document("prose_composer", "vi")["records"] as Dictionary)["loc_phrases"]["inline"] as Array
	assert_eq(str(en_locs[5]), "in {place}", "EN loc_phrases.inline[5] aligns semantically with VI 'nơi {place}'")
	assert_eq(str(vi_locs[5]), "nơi {place}", "VI loc_phrases.inline[5] preserved")

	# 3. Direction-gated codas: top6_exit / sect_demoted NEVER receive positive codas (#12 e248386).
	for k_dec in ["top6_exit", "sect_demoted"]:
		for i in 40:
			var dm: Dictionary = ProseComposer.compose_debug_indices(loc_en, "great_power_shift", {"sect": "Chân Hạc Cốc", "kind": k_dec}, "c9_dec_%s_%d" % [k_dec, i], "en")
			var txt_d: String = str(dm.get("text", ""))
			assert_false(str(dm.get("coda_direction", "")) == "positive", "%s must never get positive coda: %s" % [k_dec, txt_d])
			assert_false(txt_d.to_lower().contains("reputation already on the rise"), "%s leaked positive rising coda: %s" % [k_dec, txt_d])

	# 4. Personal-mortality / pill codas gated strictly off ruin_formed (#11 e249862) + no "of Ruined Abode" without "the".
	for i in 40:
		var rm: Dictionary = ProseComposer.compose_debug_indices(loc_en, "ruin_formed", {"place": "Phế động phủ của Doãn Bình", "kind": "mega_battle"}, "c9_ruin_%d" % i, "en")
		var rtxt: String = str(rm.get("text", ""))
		assert_false(rtxt.to_lower().contains("no spirit pill could ever undo"), "ruin_formed leaked personal pill coda: %s" % rtxt)
		assert_false(rtxt.contains("of Ruined Abode"), "ruin_formed missing 'the' before Ruined Abode: %s" % rtxt)
		assert_false(rtxt.to_lower().contains("ruin of ruined"), "ruin_formed doubled Ruined prefix: %s" % rtxt)

	# 5. Scene-gated water/wharf openers off mountain gate + zero VI guillemets + paraphrased npc_event.
	var raw_vi_json: String = FileAccess.get_file_as_string("res://assets/data/l10n/vi/prose_composer.json")
	assert_false(raw_vi_json.contains("«") or raw_vi_json.contains("»"), "VI prose_composer.json uses “ ” with zero « »")
	var np_en: String = ProseComposer.compose_for_locale(loc_en, "npc_event", {"actor": "Ung Thính Thiền", "title": "quietly pursuing a cherished wish", "outcome": "default"}, "c9_npc_ev_1", "en")
	var np_vi: String = ProseComposer.compose_for_locale(loc_vi, "npc_event", {"actor": "Ung Thính Thiền", "title": "âm thầm mưu tính tâm nguyện", "outcome": "default"}, "c9_npc_ev_1", "vi")
	assert_false(np_en.contains("'quietly pursuing"), "EN npc_event paraphrases without raw quotes: %s" % np_en)
	assert_false(np_vi.contains("«") or np_vi.contains("»"), "VI npc_event has zero guillemets: %s" % np_vi)

	# 6. Differentiated tie_end bereavement & divorced bank + technique vs relic safeguard (L252).
	var te_dl: String = ProseComposer.compose_for_locale(loc_en, "tie_end", {"actor": "Hùng Đà Linh", "target": "Phùng Cổ Âm", "tie_kind": "dao_lu"}, "c9_te_dl", "en")
	var te_kn: String = ProseComposer.compose_for_locale(loc_en, "tie_end", {"actor": "Hùng Đà Linh", "target": "Lôi Long", "tie_kind": "ket_nghia"}, "c9_te_kn", "en")
	var te_dv: String = ProseComposer.compose_for_locale(loc_en, "tie_end", {"actor": "Hùng Đà Linh", "target": "Phùng Cổ Âm", "tie_kind": "dao_lu", "reason": "divorced"}, "c9_te_dv", "en")
	assert_true(te_dl != te_kn and te_dl != te_dv, "tie_end differentiates dao_lu, ket_nghia, and divorced")
	assert_false(te_dv.to_lower().contains("death") or te_dv.to_lower().contains("passing"), "divorced tie_end must not imply death: %s" % te_dv)
	var tech_en: String = ProseComposer.compose_for_locale(loc_en, "milestone_outcome", {"actor": "Giáp Tân Mai", "outcome": "forged_relic", "item": "Giáp Radiant Lotus Sabre Form"}, "c9_tech_1", "en")
	assert_false(tech_en.to_lower().contains("crucible") or tech_en.to_lower().contains("raw ore") or tech_en.to_lower().contains("forged"), "technique must not use forged/crucible wording: %s" % tech_en)

	# 7. Corpus recency memory avoids opener/coda reuse & punchy 1-/2-clause grammars exist.
	var ctx := ProseComposer.new_dedupe_ctx("chronicle")
	var seen_openers := {}
	var punchy_count: int = 0
	for i in 30:
		var m_r: Dictionary = ProseComposer.compose_debug_indices(
			loc_en, "coloc_duel", {"actor": "Lâm", "target": "Trần", "outcome": "victory"}, "c9_rec_%d" % i, "en", ctx
		)
		var tids_r: Dictionary = m_r.get("template_ids", {}) as Dictionary
		var op_i: int = int(tids_r.get("opener_idx", -1))
		if op_i >= 0:
			assert_false(seen_openers.has(op_i), "chronicle corpus recency avoids opener reuse (%d)" % op_i)
			seen_openers[op_i] = true
		var txt_r: String = str(m_r.get("text", ""))
		if not txt_r.contains(" — ") and txt_r.count(",") <= 1:
			punchy_count += 1
	assert_true(punchy_count >= 5, "punchy 1-/2-clause annal rhythm present (%d/30)" % punchy_count)

	# 8. Same-season macro pair merging (#12/#13 top6_exit+sect_shattered, #4/#5 schism+splinter top6_enter) & EN Era no Hanzi!
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 3
	s.db.put("sects", {"id": "s_ch", "name": "Chân Hạc Cốc", "kind": "great"})
	s.db.put("sects", {"id": "s_td", "name": "Tùng Đào Cung", "kind": "great"})
	s.db.put("sects", {"id": "s_nt", "name": "Nam Tiêu Tông", "kind": "great"})
	s.db.log_event(1378, 0, "great_power_shift", "", [], [], ["s_ch"], {"news": true, "kind": "top6_exit", "sect_id": "s_ch", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "top6_exit", "sect_id": "s_ch"}}})
	s.db.log_event(1378, 0, "great_power_shift", "", [], [], ["s_ch"], {"news": true, "kind": "sect_shattered", "sect_id": "s_ch", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "sect_shattered", "sect_id": "s_ch"}}})
	s.db.log_event(1390, 0, "great_power_shift", "", [], [], ["s_nt"], {"news": true, "kind": "top6_enter", "sect_id": "s_nt", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "top6_enter", "sect_id": "s_nt"}}})
	s.db.log_event(1390, 0, "great_power_shift", "", [], [], ["s_td", "s_nt"], {"news": true, "kind": "sect_schism", "sect_id": "s_td", "splinter_sect_id": "s_nt", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "sect_schism", "sect_id": "s_td", "other_sect_id": "s_nt"}}})
	var hl_en_c9: Dictionary = QueryChronicle.world_headlines(s, {"limit": 50, "year_min": 1350, "year_max": 1400, "loc": loc_en, "locale": "en"})
	var hl_vi_c9: Dictionary = QueryChronicle.world_headlines(s, {"limit": 50, "year_min": 1350, "year_max": 1400, "loc": loc_vi, "locale": "vi"})
	var items_en_c9: Array = Array(hl_en_c9.get("items", []))
	var items_vi_c9: Array = Array(hl_vi_c9.get("items", []))
	assert_eq(items_en_c9.size(), 2, "#12/#13 and #4/#5 same-season macro pairs merge down to 2 headlines (got %d)" % items_en_c9.size())
	assert_eq(items_en_c9.size(), items_vi_c9.size(), "EN/VI headline counts match")
	for hi in items_en_c9.size():
		assert_eq((items_en_c9[hi] as Dictionary).get("template_ids", {}), (items_vi_c9[hi] as Dictionary).get("template_ids", {}), "world_headlines 1:1 EN/VI template_ids parity on item %d" % hi)
	var empty_ledger_en: Dictionary = QueryGrandSim._empty_ledger_tab()
	assert_eq(str((empty_ledger_en["active_era"] as Dictionary).get("name_han", "")), "", "EN World Ledger Era fallback omits Hanzi suffix")


func test_c10_zero_semicolons_coda_gating_war_outcomes_and_semantic_bio_fixes() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# 1. Zero semicolon-fragment templates in EN/VI grammars & max 2 trailing clauses.
	for loc_code in ["en", "vi"]:
		var doc: Dictionary = ProseComposer._load_bank_doc(loc_en if loc_code == "en" else loc_vi, loc_code)
		var recs: Dictionary = doc.get("records", {}) as Dictionary
		var grams: Dictionary = recs.get("grammars", {}) as Dictionary
		for gk in grams:
			for tpl_v in Array(grams[gk]):
				var tpl_s: String = str(tpl_v)
				assert_false(tpl_s.contains(";"), "%s grammars.%s must contain zero semicolons: %s" % [loc_code, gk, tpl_s])

	# 2. Compound Sino-Vietnamese suffix "Địa Linh Phúc Địa" never produces dangling "Blessed Land of strewn".
	var fixed_bl: String = ProseComposer.localize_inline_vi_places_en("the clash left Địa Linh Phúc Địa strewn with broken artifacts.")
	assert_false(fixed_bl.contains("Blessed Land of strewn"), "compound suffix omits dangling 'of': %s" % fixed_bl)
	assert_true(fixed_bl.contains("Địa Linh Blessed Land strewn"), "compound suffix translated cleanly: %s" % fixed_bl)

	# 3. Non-fatal betrayal memories & events NEVER receive mortality/spirit-pill somber codas.
	for i in 40:
		var m_en: Dictionary = ProseComposer.compose_debug_indices(
			loc_en, "memory_entry", {"actor": "Hàn Lập", "target": "Lệ Phi Vũ", "mem_kind": "betrayal", "lethal": false}, "c10_bet_%d" % i, "en"
		)
		var m_vi: Dictionary = ProseComposer.compose_debug_indices(
			loc_vi, "memory_entry", {"actor": "Hàn Lập", "target": "Lệ Phi Vũ", "mem_kind": "betrayal", "lethal": false}, "c10_bet_%d" % i, "vi"
		)
		var te: String = str(m_en.get("text", ""))
		var tv: String = str(m_vi.get("text", ""))
		assert_false(te.to_lower().contains("no spirit pill"), "non-fatal betrayal EN excludes spirit pill coda: %s" % te)
		assert_false(tv.to_lower().contains("chẳng viên linh đan"), "non-fatal betrayal VI excludes spirit pill coda: %s" % tv)
		assert_false(te.contains("; "), "memory_entry EN has zero semicolon joins: %s" % te)
		assert_false(tv.contains("; "), "memory_entry VI has zero semicolon joins: %s" % tv)

	# 4. Personal duels & bonds never use "across the domains/grounds of".
	for i in 30:
		var d_en: String = ProseComposer.compose_for_locale(
			loc_en, "coloc_duel", {"actor": "Hàn Lập", "target": "Lệ Phi Vũ", "sect": "Thiên Xu Tông", "place": "Thanh Hà Trấn", "outcome": "victory"}, "c10_duel_%d" % i, "en"
		)
		assert_false(d_en.to_lower().contains("across the domains of"), "duel EN excludes 'across the domains of': %s" % d_en)
		assert_false(d_en.to_lower().contains("across the grounds of"), "duel EN excludes 'across the grounds of': %s" % d_en)
		assert_false(d_en.to_lower().contains("on the grounds of"), "duel EN excludes 'on the grounds of': %s" % d_en)

	# 5. Renewed bond wording for known partners (never "new friendship" / "struck up").
	for i in 12:
		var rb_en: String = ProseComposer.compose_for_locale(
			loc_en, "coloc_bond", {"actor": "Hàn Lập", "target": "Lệ Phi Vũ", "outcome": "friend", "renewed_bond": true}, "c10_rb_%d" % i, "en"
		)
		assert_false(rb_en.to_lower().contains("new friendship"), "renewed_bond excludes 'new friendship': %s" % rb_en)
		assert_false(rb_en.to_lower().contains("struck up"), "renewed_bond excludes 'struck up': %s" % rb_en)

	# 6. No "under open skies", "dưới trời rộng", "scorched scorings", or "Tinh ý đan sư".
	var en_raw: String = FileAccess.get_file_as_string("res://assets/data/l10n/en/prose_composer.json")
	var vi_raw: String = FileAccess.get_file_as_string("res://assets/data/l10n/vi/prose_composer.json")
	assert_false(en_raw.contains("under open skies"), "en/prose_composer.json removed 'under open skies'")
	assert_false(vi_raw.contains("dưới trời rộng"), "vi/prose_composer.json removed 'dưới trời rộng'")
	assert_false(en_raw.contains("scorched scorings"), "en/prose_composer.json fixed 'scorched scorings'")
	assert_false(vi_raw.contains('"Tinh ý"'), "vi/prose_composer.json removed 'Tinh ý' frame calque")

	# 7. `sect_war_ended` at Tier 4 outranks repeated `sect_war` declarations + caps per-pair declarations per 50y window.
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 3
	s.db.put("sects", {"id": "s_a", "name": "Tùng Đào Cung", "kind": "great"})
	s.db.put("sects", {"id": "s_b", "name": "Đông Nguyệt Sơn Trang", "kind": "great"})
	s.db.put("places", {"id": "l_gp", "name": "Đào Sa Thị"})
	s.db.put("people", {"id": "p_lead", "name": "Thang Vô Tạ", "alive": true, "sect_id": "s_a", "realm_index": 3})
	s.db.put("people", {"id": "p_old", "name": "Quan Minh Tuyền", "alive": false, "realm_index": 2})
	s.db.put("people", {"id": "p_known", "name": "Lâm Tố Tâm", "alive": true, "realm_index": 2})
	s.db.log_event(1353, 0, "sect_war", "", ["s_a", "s_b"], [], [], {"sects": ["s_a", "s_b"], "text_params": {"s1": "Tùng Đào Cung", "s2": "Đông Nguyệt Sơn Trang"}})
	s.db.log_event(1365, 1, "sect_war", "", ["s_a", "s_b"], [], [], {"sects": ["s_a", "s_b"], "text_params": {"s1": "Tùng Đào Cung", "s2": "Đông Nguyệt Sơn Trang"}})
	s.db.log_event(1378, 2, "sect_war", "", ["s_a", "s_b"], [], [], {"sects": ["s_a", "s_b"], "text_params": {"s1": "Tùng Đào Cung", "s2": "Đông Nguyệt Sơn Trang"}})
	var ev_we_id: String = s.db.log_event(1380, 0, "sect_war_ended", "", ["s_a", "s_b"], [], [], {"sects": ["s_a", "s_b"], "outcome": "truce"})
	var ev_we: Dictionary = s.db.peek_record("events", ev_we_id)
	assert_eq(QueryChronicle.event_importance_tier(ev_we, s.db), 4, "sect_war_ended is Tier 4")
	var hl: Dictionary = QueryChronicle.world_headlines(s, {"limit": 50, "year_min": 1350, "year_max": 1400, "loc": loc_en, "locale": "en"})
	var w_decls: int = 0
	var w_ends: int = 0
	for it_v in Array(hl.get("items", [])):
		var et_i: String = str((it_v as Dictionary).get("type", ""))
		if et_i == "sect_war":
			w_decls += 1
		elif et_i == "sect_war_ended":
			w_ends += 1
	assert_eq(w_decls, 1, "repeated sect_war declarations for same pair capped to 1 per 50y window")
	assert_eq(w_ends, 1, "sect_war_ended surfaces cleanly in Top-50 headlines")

	# 8. Literary `great_project_completed`, EN `npc_dao_way`, EN `tick_npc_marriage` without `(đạo lữ)`.
	var gp_ev := {"id": "e_c10_gp", "year": 1375, "season": 1, "type": "great_project_completed", "data": {"text_key": "history.great_project_completed", "text_params": {"project_name": "Kim Sa Quán", "place_name": "Đào Sa Thị", "stage": 4, "max_stages": 4}}}
	var gp_en: String = QueryChronicle._render_event_display_text(s.db, gp_ev, {"loc": loc_en, "locale": "en"}, "en", true)
	var gp_vi: String = QueryChronicle._render_event_display_text(s.db, gp_ev, {"loc": loc_vi, "locale": "vi"}, "vi", false)
	assert_false(gp_en.contains("Stage 4/4") or gp_en.contains("Signature Landmark Perk"), "great_project_completed EN omits UI jargon: %s" % gp_en)
	assert_false(gp_vi.contains("Giai đoạn 4/4") or gp_vi.contains("Đặc Hiệu Địa Tiêu"), "great_project_completed VI omits UI jargon: %s" % gp_vi)

	var dw_ev := {"id": "e_c10_dw", "year": 1376, "season": 0, "type": "npc_dao_way", "people": ["p_lead"], "data": {"text_key": "history.npc_dao_way", "text_params": {"actor": "p_lead", "way_name": "Hiệp Đạo"}}}
	var dw_en: String = QueryChronicle._render_event_display_text(s.db, dw_ev, {"loc": loc_en, "locale": "en"}, "en", true)
	assert_true(dw_en.contains("the Way of Chivalry") and not dw_en.contains("Hiệp Đạo"), "EN npc_dao_way localizes Hiệp Đạo: %s" % dw_en)

	var tm_ev := {"id": "e_c10_tm", "year": 1377, "season": 0, "type": "tick_npc_marriage", "people": ["p_lead", "p_known"], "places": ["l_gp"], "data": {"text_key": "history.tick_npc_marriage", "text_params": {"a": "p_lead", "b": "p_known", "place": "l_gp"}}}
	var tm_en: String = QueryChronicle._render_event_display_text(s.db, tm_ev, {"loc": loc_en, "locale": "en"}, "en", true)
	assert_false(tm_en.to_lower().contains("đạo lữ"), "EN tick_npc_marriage drops '(đạo lữ)': %s" % tm_en)

	# 9. Bio semantic ledger: excludes multi-sect pact without actor, omits orphan tie_end, retains sect_join/sect_defect/demoted.
	s.db.log_event(1300, 1, "scripted_world_event", "Hạ 1300 ước định.", ["p_lead"], [], [], {"sects": ["s_a", "s_b"], "text_en": "In summer 1300, Tùng Đào Cung and Đông Nguyệt Sơn Trang signed a trade pact."})
	s.db.log_event(1302, 0, "tie_end", "", ["p_lead", "p_old"], [], [], {"reason": "partner_died", "tie_kind": "friend"})
	var pl_rec: Dictionary = s.db.peek_record("people", "p_lead")
	pl_rec["life_ledger"] = [
		{"y": 1305, "sn": 0, "kind": "sect_join", "sect_id": "s_a"},
		{"y": 1310, "sn": 0, "kind": "demoted", "sect_id": "s_a"},
		{"y": 1315, "sn": 0, "kind": "sect_defect", "sect_id": "s_a"},
	]
	pl_rec["memories"] = [
		{"yr": 1320, "s": 1, "kind": "betrayal", "ref_id": "p_known", "params": {"lethal": false}},
	]
	s.db.put("people", pl_rec)
	var bio_c10: Dictionary = QueryChronicle.biography(s, "p_lead", {"loc": loc_en, "locale": "en", "page_size": 50})
	var seen_types: Dictionary = {}
	for row_v in Array(bio_c10.get("events", [])):
		var r: Dictionary = row_v as Dictionary
		seen_types[str(r.get("type", ""))] = true
		assert_false(str(r.get("text", "")).contains("trade pact"), "multi-sect pact without actor excluded from bio")
		assert_false(str(r.get("type", "")) == "tie_end", "orphan tie_end without prior entry omitted from bio")
	assert_true(seen_types.has("sect_join") and seen_types.has("demoted") and seen_types.has("sect_defect"), "sect_join, demoted, and sect_defect retained in bio")
	var bio_v2: Dictionary = QueryGrandSim.character_biography_v2(s, "p_lead", {"loc": loc_vi, "locale": "vi", "omniscient": true})
	var mems_v2: Array = Array(bio_v2.get("memories", []))
	assert_true(not mems_v2.is_empty(), "character_biography_v2 returns betrayal memory")
	assert_true((mems_v2[0] as Dictionary).has("coda_direction"), "character_biography_v2 exposes coda_direction")
	assert_false(str((mems_v2[0] as Dictionary).get("text", "")).to_lower().contains("chẳng viên linh đan"), "VI biography v2 betrayal memory has no death-coded pill coda")

