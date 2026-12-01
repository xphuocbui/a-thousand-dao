extends DaoTestSuite
## M2 Guidance Layer Phase B1 (story-001 / m2-gd-001):
## Baseline fixes (GL-B01..GL-B09a), ADR-0006 purity, CombatPower.duel retirement,
## knowledge-filtered TravelGrid navigation, unified lifespan thresholds, unrated power guard,
## and bounded ephemeral GameSession._read_cache (AC-GL-03..AC-GL-11, AC-GL-30).

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")

static var _gd_light: GameData
static var _base_saves: Dictionary = {}


static func _light_gd() -> GameData:
	if _gd_light == null:
		_gd_light = GameData.load_from("res://assets/data")
		_gd_light.world_gen().people.world_cultivators = 80
		_gd_light.world_gen().people.world_cultivators_min = 0
		var rk: Dictionary = _gd_light.file("combat_rankings")
		rk["enabled"] = false
	return _gd_light


func _session(seed_v: int = 4242, origin: String = "gia_toc") -> GameSession:
	var gd := _light_gd()
	var key: String = "%d:%s" % [seed_v, origin]
	if not _base_saves.has(key):
		var llm0 := LlmService.new(gd)
		llm0.enabled = false
		var s0 := GameSession.new(gd, llm0, TestFixtures.tree())
		s0.ratings_background = false
		s0.new_game(seed_v, {"mode": "roll", "name": "Cố Vấn B1", "gender": "male", "origin": origin})
		s0.pending_event = {}
		_base_saves[key] = JSON.stringify(s0.to_dict(), "", false, true)
		s0.shutdown()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var lr: Dictionary = s.load_dict(JSON.parse_string(str(_base_saves[key])))
	assert_true(bool(lr.ok), "cached fixture load succeeds")
	s.pending_event = {}
	return s


func _clear_herbs(s: GameSession) -> void:
	for it in s.db.items_of(s.player.id):
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))


# --- AC-1: Unified event_choice_preview, CombatPower.duel retirement, modal precedence, pure DaoDoTree ---

func test_ac1_event_choice_preview_stat_evade_and_combat_parity() -> void:
	var s := _session(4242, "tan_tu")
	s.player.linh_can.variants["am"] = 60.0
	var an_than: Dictionary = s.items.talisman("an_than", 1)
	an_than["owner_id"] = s.player.id
	s.db.add("items", an_than)
	s._event_talisman_toggles = {"an_than": true}
	var live_enemy_id: String = s.builds.create_person(s.rng, {
		"realm_index": 0,
		"archetype": "kiem_tu",
		"location_id": s.player.location_id,
	})
	var dead_enemy_id: String = s.builds.create_person(s.rng, {
		"realm_index": 0,
		"archetype": "kiem_tu",
		"location_id": s.player.location_id,
	})
	var dead_rec: Dictionary = s.db.get_record("people", dead_enemy_id)
	dead_rec["alive"] = false
	s.db.put("people", dead_rec)

	s.pending_event = {
		"id": "ev_b1_parity",
		"title": "Thử nghiệm B1",
		"text": "Gặp đối thủ.",
		"place_id": s.player.location_id,
		"npc_id": live_enemy_id,
		"choices": [
			{
				"label": "Ẩn mình lẩn tránh",
				"check": {"type": "stat", "stat": "than_hon", "difficulty": 50.0, "evade": true},
				"always": [],
				"success": {"text": "Thoát.", "effects": []},
				"failure": {"text": "Lộ.", "effects": []},
			},
			{
				"label": "Giao chiến",
				"check": {"type": "combat", "enemy": live_enemy_id, "situation": "foreseen"},
				"always": [],
				"success": {"text": "Thắng.", "effects": []},
				"failure": {"text": "Thua.", "effects": []},
			},
			{
				"label": "Đấu kẻ mất tích",
				"check": {"type": "combat", "enemy": "p_missing_xyz"},
				"always": [],
				"success": {"text": "", "effects": []},
				"failure": {"text": "", "effects": []},
			},
			{
				"label": "Đấu kẻ đã chết",
				"check": {"type": "combat", "enemy": dead_enemy_id},
				"always": [],
				"success": {"text": "", "effects": []},
				"failure": {"text": "", "effects": []},
			},
		],
	}

	var before_dict: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng: int = s.rng.state
	var pev: Dictionary = GameQuery.pending_event(s)
	var choices: Array = Array(pev.get("choices", []))
	assert_eq(choices.size(), 4, "all 4 choices enriched")

	# Choice 0: stat evade + non-consuming hide talisman parity
	var c0_adv: Dictionary = Advisor.choice_odds(s, 0)
	var c0_gq: Dictionary = choices[0]
	assert_eq(str(c0_adv.mode), "stat")
	assert_near(float(c0_adv.chance), float(c0_gq.check_breakdown.chance), 1e-6, "stat check chance parity")
	assert_eq(Array(c0_adv.talismans), Array(c0_gq.check_breakdown.talismans), "talisman preview parity")
	assert_true(Array(c0_adv.talismans).has("Ẩn Thân Phù"), "opted-in hide talisman included in preview")
	assert_true(str(c0_adv.text).contains("stealth"), "stealth bonus named in odds text")

	# Choice 1: live combat parity
	var c1_adv: Dictionary = Advisor.choice_odds(s, 1)
	var c1_gq: Dictionary = choices[1]
	assert_true(bool(c1_adv.ok), "live combat choice is ok")
	assert_eq(str(c1_adv.mode), str(c1_gq.fight_odds.mode), "combat mode parity")
	assert_near(float(c1_adv.chance), float(c1_gq.fight_odds.chance), 1e-6, "combat chance parity")

	# Choices 2 & 3: missing and dead enemy guard
	for idx in [2, 3]:
		var adv_bad: Dictionary = Advisor.choice_odds(s, idx)
		var gq_bad: Dictionary = choices[idx]
		assert_false(bool(adv_bad.ok), "choice %d unavailable -> ok == false" % idx)
		assert_eq(str(adv_bad.mode), "unavailable", "choice %d mode == unavailable" % idx)
		assert_near(float(adv_bad.chance), -1.0, 1e-6, "choice %d chance == -1.0" % idx)
		assert_false(bool(gq_bad.fight_odds.ok), "GameQuery choice %d unavailable" % idx)
		assert_eq(str(gq_bad.fight_odds.mode), "unavailable", "GameQuery choice %d mode == unavailable" % idx)
		assert_near(float(gq_bad.fight_odds.chance), -1.0, 1e-6, "GameQuery choice %d chance == -1.0" % idx)

	# Verify bitwise-identical state and RNG
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before_dict, "preview leaves to_dict() bitwise identical")
	assert_eq(s.rng.state, before_rng, "preview leaves rng.state bitwise identical")

	# Verify fight_engine.enabled = false degrades cleanly to qualitative_band (zero CombatPower.duel)
	var files_copy: Dictionary = s.gd.registry.files().duplicate()
	var cr_copy: Dictionary = s.gd.combat().duplicate(true)
	cr_copy["fight_engine"]["enabled"] = false
	files_copy["combat_rules"] = cr_copy
	var gd_off := GameData.new()
	gd_off.setup(DataRegistry.from_files(files_copy))
	var old_gd: GameData = s.gd
	s.gd = gd_off
	s._wire()
	var qual_prev: Dictionary = Advisor.event_choice_preview(s, s.pending_event, 1)
	s.gd = old_gd
	s._wire()
	assert_eq(str(qual_prev.mode), "qualitative_band", "fight_engine off falls back to qualitative_band")
	assert_true(float(qual_prev.chance) > 0.0 and float(qual_prev.chance) < 1.0, "qualitative Elo chance in (0, 1)")
	assert_true(["overwhelming", "favored", "even", "risky", "deadly"].has(str(qual_prev.get("band_key", ""))),
		"valid qualitative band key: %s" % str(qual_prev.get("band_key", "")))
	s.shutdown()


func test_ac1_zero_combat_power_duel_or_ratio_exponent_in_guidance() -> void:
	for path in ["res://src/gameplay/session/advisor.gd", "res://src/gameplay/session/game_query.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		assert_true(text.length() > 100, "loaded %s" % path)
		for line in text.split("\n"):
			var code: String = line.split("#")[0]
			assert_false(code.contains("CombatPower.duel"), "%s must never call CombatPower.duel" % path)
			assert_false(code.contains("ratio_exponent"), "%s must never reference ratio_exponent" % path)


func test_ac1_modal_precedence_and_null_session_guards() -> void:
	# Null session safety
	assert_eq(Advisor.alerts(null), [], "null session returns empty alerts")
	assert_eq(StateSnapshot.take(null), {}, "null session returns empty snapshot")
	assert_eq(str(Advisor.actions(null)[0].command), "new", "null session suggests new")

	var s := _session(4242, "tan_tu")
	var foe_id: String = s.builds.create_person(s.rng, {"realm_index": 0, "archetype": "kiem_tu", "location_id": s.player.location_id})

	# Non-blocking pending_tribulation_reward emits opportunity/goal without suppressing normal actions
	s.pending_tribulation_reward = {"step_id": "truc_co", "choices": [{"id": "a"}], "buff": {}}
	var tk_alerts: Array = Advisor.alerts(s)
	var tk_hits: Array = tk_alerts.filter(func(a): return str(a.id) == "tribulation_reward")
	assert_eq(tk_hits.size(), 1, "pending_tribulation_reward emits alert")
	assert_eq(str(tk_hits[0].group), "opportunity", "tribulation reward is opportunity")
	assert_eq(str(tk_hits[0].severity), "goal", "tribulation reward severity is goal")
	assert_true(bool(tk_hits[0].snoozable), "tribulation reward is non-blocking / snoozable")
	var tk_cmds: Array = Advisor.actions(s).map(func(a): return str(a.command))
	assert_true(tk_cmds.any(func(cmd): return cmd.begins_with("cul ")), "tribulation reward does not block normal actions")
	s.pending_tribulation_reward = {}

	# Blocking pending_mercy emits blocking mercy alert + mercy spare / mercy kill actions
	s.pending_mercy = {"target_id": foe_id, "title": "Quyết đấu"}
	var m_alerts: Array = Advisor.alerts(s)
	assert_eq(str(m_alerts[0].id), "mercy", "mercy alert sorts first")
	assert_eq(str(m_alerts[0].group), "blocking", "mercy alert is blocking")
	assert_false(bool(m_alerts[0].snoozable), "mercy alert is not snoozable")
	var m_cmds: Array = Advisor.actions(s).map(func(a): return str(a.command))
	assert_eq(m_cmds, ["mercy spare", "mercy kill"], "mercy actions are explicit spare/kill")

	# Blocking pending_event outranks pending_mercy
	s.pending_event = {
		"title": "Sự kiện",
		"text": "",
		"choices": [
			{"label": "A", "check": {"type": "none"}, "always": [], "success": {"text": "", "effects": []}, "failure": {"text": "", "effects": []}},
		],
	}
	var ev_alerts: Array = Advisor.alerts(s)
	assert_eq(str(ev_alerts[0].id), "event", "event sorts ahead of mercy")
	assert_eq(Advisor.actions(s).map(func(a): return str(a.command)), ["choose 1"], "event blocks mercy actions")

	# Blocking pending_perk_offer outranks event and mercy
	var perk_ids: Array = ProgressionEdges.roll_perk_choices(s.gd, s.rng, "thien_dinh")
	assert_true(perk_ids.size() >= 1, "perk choices available")
	s.pending_perk_offer = perk_ids.duplicate()
	var pk_alerts: Array = Advisor.alerts(s)
	assert_eq(str(pk_alerts[0].id), "perk_pick", "perk_pick sorts ahead of event and mercy")
	assert_eq(str(pk_alerts[0].group), "blocking", "perk_pick is blocking")
	assert_false(bool(pk_alerts[0].snoozable), "perk_pick is not snoozable")
	var pk_cmds: Array = Advisor.actions(s).map(func(a): return str(a.command))
	assert_eq(pk_cmds.size(), perk_ids.size(), "one commit_perk action per offered perk")
	assert_eq(pk_cmds[0], "commit_perk %s" % str(perk_ids[0]), "commit_perk command emitted")

	# Continue-mode STATUS_SUCCESSION outranks everything and NEVER emits bare "new"
	s.life_over = true
	s.playthrough_status = KarmicRules.STATUS_SUCCESSION
	var succ_alerts: Array = Advisor.alerts(s)
	assert_eq(succ_alerts.size(), 1, "only blocking succession alert when dead in succession")
	assert_eq(str(succ_alerts[0].id), "succession")
	assert_eq(str(succ_alerts[0].group), "blocking")
	assert_false(bool(succ_alerts[0].snoozable))
	var succ_cmds: Array = Advisor.actions(s).map(func(a): return str(a.command))
	assert_false(succ_cmds.has("new"), "STATUS_SUCCESSION must never emit bare 'new'")
	assert_true(succ_cmds.has("succession"), "emits succession")
	assert_true(succ_cmds.any(func(cmd): return cmd == "heir" or cmd.begins_with("heir ")), "emits heir")
	assert_true(succ_cmds.has("rebirth"), "emits rebirth")
	assert_true(succ_cmds.has("end_playthrough"), "emits end_playthrough")

	# One-Life death emits empty alerts and bare "new"
	s.playthrough_status = KarmicRules.STATUS_ENDED
	assert_eq(Advisor.alerts(s), [], "One-Life death emits no alerts")
	assert_eq(Advisor.actions(s).map(func(a): return str(a.command)), ["new"], "One-Life death emits bare 'new'")
	s.shutdown()


func test_ac1_dao_do_next_points_uses_pure_gameplay_helper() -> void:
	var s := _session()
	var dd: Dictionary = GameQuery.dao_do(s)
	var direct: String = DaoDoTree.next_points_line(s.gd, s.player)
	assert_true(direct.begins_with("Next: level "), "pure DaoDoTree.next_points_line formats next sources: %s" % direct)
	assert_eq(str(dd.get("next_points", "")), direct, "GameQuery.dao_do.next_points matches DaoDoTree.next_points_line")
	assert_eq(GameQuery.next_points_line(s.gd, s.player), direct, "compat wrapper matches DaoDoTree.next_points_line")
	s.shutdown()


# --- AC-2: Herb accounting, away-from-home symmetry, fuel guard, knowledge-filtered TravelGrid ---

func test_ac2_held_ripe_main_herb_count_preserved() -> void:
	var s := _session()
	_clear_herbs(s)
	var c: Character = s.player
	var ing := {"herb": "hoang_tinh_sam", "min_age": 40.0, "qty": 2}
	# 1 ripe held (unplanted) + 1 growing planted (20y)
	var ripe: Dictionary = s.items.herb("hoang_tinh_sam", 42.0)
	ripe["owner_id"] = c.id
	s.db.add("items", ripe)
	var growing: Dictionary = s.items.herb("hoang_tinh_sam", 20.0)
	growing["owner_id"] = c.id
	growing["plot"] = 0
	s.db.add("items", growing)

	var st: Dictionary = Advisor.ingredient_status(s, c, s.sheet(), ing)
	assert_eq(int(st.get("have", -1)), 1, "have preserves int(have_e) == 1 (GL-B02)")
	assert_eq(str(st.get("command", "")), "", "1 ripe + 1 growing >= qty 2 -> do not plant a 3rd seed")
	assert_false(bool(st.get("ready", true)), "still waiting on growing herb")
	assert_true(str(st.get("text", "")).contains("growing"), "reports growing ETA: %s" % str(st.text))
	s.shutdown()


func test_ac2_away_from_home_symmetry_and_cap14_remote_commands() -> void:
	var s := _session()
	_clear_herbs(s)
	var c: Character = s.player
	# Pick another place away from home
	var away_id: String = ""
	for p in s.db.all("places"):
		if str(p.id) != c.home_id:
			away_id = str(p.id)
			break
	assert_true(away_id != "", "world has another place")
	c.location_id = away_id

	# Case A: ripe planted main herb away from home
	var ing := {"herb": "hoang_tinh_sam", "min_age": 40.0, "qty": 1}
	var planted_ripe: Dictionary = s.items.herb("hoang_tinh_sam", 45.0)
	planted_ripe["owner_id"] = c.id
	planted_ripe["plot"] = 0
	var planted_id: String = s.db.add("items", planted_ripe)

	var st_ripe_away: Dictionary = Advisor.ingredient_status(s, c, s.sheet(), ing)
	assert_true(bool(st_ripe_away.ready), "ripe herb is ready")
	assert_eq(str(st_ripe_away.command), "", "away without Cap #14 emits empty command (never invalid harvest 0)")
	assert_true(bool(st_ripe_away.get("at_home_required", false)), "flags at_home_required == true")

	# With Cap #14, remote harvest is enabled
	c.grant_capability(14)
	var st_ripe_cap14: Dictionary = Advisor.ingredient_status(s, c, s.sheet(), ing)
	assert_eq(str(st_ripe_cap14.command), "harvest 0", "Cap #14 enables remote harvest")
	assert_false(bool(st_ripe_cap14.get("at_home_required", true)), "Cap #14 clears at_home_required")

	# Case B: missing plantable seed away from home (verify seed_price & herb preserved for #33 Formula 3)
	s.db.remove("items", planted_id)
	c.capabilities.erase(14)
	var expected_price: int = int(s.gd.herb("hoang_tinh_sam").get("seed_price", 0))
	assert_true(expected_price > 0, "hoang_tinh_sam has seed_price")
	var st_seed_away: Dictionary = Advisor.ingredient_status(s, c, s.sheet(), ing)
	assert_eq(str(st_seed_away.command), "", "away without Cap #14 emits empty plant command")
	assert_true(bool(st_seed_away.get("at_home_required", false)), "away missing seed sets at_home_required == true")
	assert_eq(int(st_seed_away.get("seed_price", 0)), expected_price, "preserves seed_price for Formula 3 reserve")
	assert_eq(str(st_seed_away.get("herb", "")), "hoang_tinh_sam", "preserves herb id")

	# With Cap #14, remote plant is enabled
	c.grant_capability(14)
	var st_seed_cap14: Dictionary = Advisor.ingredient_status(s, c, s.sheet(), ing)
	assert_eq(str(st_seed_cap14.command), "plant hoang_tinh_sam", "Cap #14 enables remote plant")
	assert_false(bool(st_seed_cap14.get("at_home_required", true)), "Cap #14 clears at_home_required on plant")
	s.shutdown()


func test_ac2_multi_element_greedy_reservation_main_herb_exclusion_and_fuel_guard() -> void:
	var s := _session()
	_clear_herbs(s)
	var c: Character = s.player
	var sh: StatSheet = s.sheet()

	# Find a real dual-element herb from GameData (or a herb with >= 2 elements)
	var dual_id: String = ""
	var dual_els: Array = []
	for hdef in s.gd.herbs():
		var els: Array = ItemFactory.herb_elements(hdef)
		if els.size() >= 2:
			dual_id = str(hdef.id)
			dual_els = els
			break
	assert_true(dual_id != "", "catalogue has a multi-element herb")
	var el_a: String = str(dual_els[0])
	var el_b: String = str(dual_els[1])
	var dual_h: Dictionary = s.items.herb(dual_id, float(s.gd.herb(dual_id).get("mature_years", 10.0)) * 4.0)
	dual_h["owner_id"] = c.id
	s.db.add("items", dual_h)
	var dual_val: float = Alchemy.value_at(s.gd, dual_id, float(dual_h.age))
	var need_each: float = maxf(1.0, minf(10.0, dual_val * 0.6))

	# (a) Recipe needing el_a + el_b with only 1 dual-element herb -> used once, el_b still short!
	var syn_recipe := {
		"id": "syn_dual_test",
		"name": "Song Hệ Đan",
		"min_level": 0,
		"ingredients": [
			{"element": el_a, "value": need_each},
			{"element": el_b, "value": need_each},
		],
	}
	var np: String = Advisor.next_plant(s, syn_recipe, 1)
	assert_eq(np, Alchemy.basic_herb(s.gd, el_b), "dual-element herb reserved once; next_plant asks for second element's basic herb")

	var shared_res: Dictionary = {}
	var st_a: Dictionary = Advisor.ingredient_status(s, c, sh, syn_recipe.ingredients[0], syn_recipe, shared_res)
	var st_b: Dictionary = Advisor.ingredient_status(s, c, sh, syn_recipe.ingredients[1], syn_recipe, shared_res)
	assert_true(bool(st_a.ready), "first element covered by dual herb")
	assert_false(bool(st_b.ready), "second element cannot reuse already-reserved dual herb")

	# (b) Holding ONLY the recipe's own main herb -> excluded from companion element totals
	_clear_herbs(s)
	var main_id: String = "hoang_tinh_sam"
	var main_els: Array = ItemFactory.herb_elements(s.gd.herb(main_id))
	assert_false(main_els.is_empty(), "main herb has at least one element")
	var main_el: String = str(main_els[0])
	var held_main: Dictionary = s.items.herb(main_id, 50.0)
	held_main["owner_id"] = c.id
	s.db.add("items", held_main)
	var main_recipe := {
		"id": "syn_main_excl",
		"name": "Chủ Dược Đan",
		"min_level": 0,
		"ingredients": [
			{"herb": main_id, "min_age": 40.0, "qty": 1},
			{"element": main_el, "value": 1.0},
		],
	}
	var comp_st: Dictionary = Advisor.ingredient_status(s, c, sh, main_recipe.ingredients[1], main_recipe, {})
	assert_false(bool(comp_st.ready), "recipe's own main herb excluded from companion element pool")

	# (c) _craft_goals() checks c.linh_thach >= s.alchemy.fuel(r) (GL-B04b)
	_clear_herbs(s)
	var target_r: Dictionary = {}
	for r in s.gd.recipes():
		if str(r.effect.type) != "breakthrough" and s.alchemy.fuel(r) > 0:
			target_r = r
			break
	assert_false(target_r.is_empty(), "found non-breakthrough recipe with positive fuel")
	c.skills[Alchemy.SKILL] = {"level": maxi(c.skill_level(Alchemy.SKILL), int(target_r.min_level)), "xp": 0.0}
	for ing in target_r.ingredients:
		if Alchemy.is_herb_entry(ing):
			for _q in int(ing.qty):
				var mh: Dictionary = s.items.herb(str(ing.herb), float(ing.min_age) + 2.0)
				mh["owner_id"] = c.id
				s.db.add("items", mh)
		else:
			var bh_id: String = Alchemy.basic_herb(s.gd, str(ing.element))
			var bdef: Dictionary = s.gd.herb(bh_id)
			var cnt: int = int(ceil(float(ing.value) / maxf(float(bdef.get("base_value", 1.0)), 1.0))) + 1
			for _q in cnt:
				var ch_h: Dictionary = s.items.herb(bh_id, float(bdef.get("mature_years", 10.0)) + 2.0)
				ch_h["owner_id"] = c.id
				s.db.add("items", ch_h)
	assert_true(bool(s.alchemy.find_ingredients(c, target_r).ok), "precondition: ingredients satisfied")
	var fuel_need: int = s.alchemy.fuel(target_r)
	var goal_id: String = "craft_" + str(target_r.id)
	c.linh_thach = maxi(0, fuel_need - 1)
	var goals_low: Array = Advisor._craft_goals(s, c, s.gd, s.sheet())
	assert_false(goals_low.any(func(g): return str(g.id) == goal_id), "omits recipe when linh_thach < fuel")
	c.linh_thach = fuel_need
	var goals_ok: Array = Advisor._craft_goals(s, c, s.gd, s.sheet())
	assert_true(goals_ok.any(func(g): return str(g.id) == goal_id), "includes recipe once linh_thach >= fuel")
	s.shutdown()


func test_ac2_knowledge_filtered_travel_grid_navigation_and_herb_ground_deep_copy() -> void:
	var s := _session(4242, "tan_tu")
	assert_true(s.knowledge != null, "continent session has MapKnowledge")
	var tg: TravelGrid = TravelGrid.of(s.gd)
	assert_true(tg.errors.is_empty(), "continent session has TravelGrid")
	var here: Dictionary = s.db.get_record("places", s.player.location_id)
	var here_tile := Vector2i(int(here.tile[0]), int(here.tile[1]))
	var f: float = Travel.speed_factor(s.gd, s.sheet().total("travel_speed_pct"))

	# Gather reachable other places on the continent
	var reachable: Array = []
	for p in s.db.all("places"):
		if str(p.id) == s.player.location_id or not p.has("tile"):
			continue
		var bt := Vector2i(int(p.tile[0]), int(p.tile[1]))
		if bt == here_tile:
			continue
		var tr: Dictionary = tg.trip(here_tile, bt, "ground", f)
		if not tr.is_empty():
			reachable.append({"id": str(p.id), "seasons": float(tr.seasons)})
		if reachable.size() >= 12:
			break
	assert_true(reachable.size() >= 4, "enough reachable continent places")
	reachable.sort_custom(func(a, b): return float(a.seasons) < float(b.seasons))

	var closest_id: String = str(reachable[0].id)
	var second_id: String = str(reachable[1].id)
	var third_id: String = str(reachable[2].id)
	var fourth_id: String = str(reachable[3].id)

	# Hide closest_id from knowledge, make it a bounty city AND herb ground
	s.knowledge.places.erase(closest_id)
	var p_hidden: Dictionary = s.db.get_record("places", closest_id)
	p_hidden["bounties"] = true
	p_hidden["herb_grounds"] = [{"herb": "test_rare_herb_b1", "weight": 1}]
	s.db.put("places", p_hidden)

	# Known sealed secret realm at second_id
	s.knowledge.places[second_id] = true
	var p_sealed: Dictionary = s.db.get_record("places", second_id)
	p_sealed["bounties"] = true
	p_sealed["herb_grounds"] = [{"herb": "test_rare_herb_b1", "weight": 1}]
	# Force closed cycle (open_seasons = 0 -> never open)
	p_sealed["cycle"] = {"period_seasons": 40, "open_seasons": 0, "phase": 0}
	s.db.put("places", p_sealed)

	# Known open herb ground & bounty city at third_id and fourth_id
	s.knowledge.places[third_id] = true
	var p_known: Dictionary = s.db.get_record("places", third_id)
	p_known["bounties"] = true
	p_known["herb_grounds"] = [{"herb": "test_rare_herb_b1", "weight": 1}]
	s.db.put("places", p_known)

	s.knowledge.places[fourth_id] = true
	var p_far: Dictionary = s.db.get_record("places", fourth_id)
	p_far["herb_grounds"] = [{"herb": "test_rare_herb_b1", "weight": 1}]
	s.db.put("places", p_far)

	# Verify hidden/sealed never returned by nearest_work_place, next_hop, or herb_ground_for
	var work_id: String = Advisor.nearest_work_place(s)
	assert_true(work_id != closest_id, "nearest_work_place never returns hidden place")
	assert_true(work_id != second_id, "nearest_work_place never returns sealed secret realm")
	assert_eq(Advisor.next_hop(s, s.player.location_id, closest_id), "", "next_hop refuses hidden destination")
	assert_eq(Advisor.next_hop(s, s.player.location_id, second_id), "", "next_hop refuses sealed destination")
	assert_eq(Advisor.next_hop(s, s.player.location_id, third_id), third_id, "next_hop routes directly on TravelGrid to known open destination")

	var orig_name: String = str(s.db.get_record("places", third_id).get("name", ""))
	var ground: Dictionary = Advisor.herb_ground_for(s, "test_rare_herb_b1")
	assert_eq(str(ground.get("id", "")), third_id, "herb_ground_for skips hidden/sealed and picks shortest TravelGrid ground")
	# Mutate returned Dictionary and verify WorldDB is untouched (GL-B05)
	ground["name"] = "MUTATED_BY_CALLER"
	(ground["herb_grounds"] as Array).clear()
	var live_rec: Dictionary = s.db.get_record("places", third_id)
	assert_eq(str(live_rec.get("name", "")), orig_name, "mutating herb_ground_for copy leaves WorldDB name untouched")
	assert_eq(Array(live_rec.get("herb_grounds", [])).size(), 1, "mutating herb_ground_for nested array leaves WorldDB untouched")
	s.shutdown()


func test_ac2_off_continent_road_bfs_fallback_filters_hidden_places() -> void:
	var s := _session(4242, "tan_tu")
	# Build synthetic off-continent places (no "tile" key -> falls back to knowledge-filtered road BFS)
	s.db.put("places", {"id": "bfs_start", "name": "Start", "bounties": false, "links": [{"to": "bfs_hidden"}, {"to": "bfs_known"}]})
	s.db.put("places", {"id": "bfs_hidden", "name": "Hidden", "bounties": false, "links": [{"to": "bfs_behind_hidden"}]})
	s.db.put("places", {"id": "bfs_behind_hidden", "name": "Behind", "bounties": true, "links": []})
	s.db.put("places", {"id": "bfs_known", "name": "Known", "bounties": false, "links": [{"to": "bfs_work"}]})
	s.db.put("places", {"id": "bfs_work", "name": "Work", "bounties": true, "links": []})
	s.player.location_id = "bfs_start"
	s.player.sect_id = ""
	s.knowledge.places = {"bfs_start": true, "bfs_known": true, "bfs_work": true, "bfs_behind_hidden": true}

	assert_eq(Advisor.nearest_work_place(s), "bfs_work", "off-continent BFS skips hidden bridge and reaches known bounty town")
	assert_eq(Advisor.next_hop(s, "bfs_start", "bfs_hidden"), "", "off-continent next_hop refuses hidden target")
	assert_eq(Advisor.next_hop(s, "bfs_start", "bfs_behind_hidden"), "", "off-continent next_hop does not traverse hidden bridge")
	assert_eq(Advisor.next_hop(s, "bfs_start", "bfs_work"), "bfs_known", "off-continent next_hop returns first known hop")
	s.shutdown()


# --- AC-3: Unified lifespan thresholds, unrated power guard, bounded ephemeral _read_cache ---

func test_ac3_unified_lifespan_thresholds_advisor_and_hud_parity() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.file("session_advisor")
	assert_false(cfg.has("lifespan_warning_years"), "legacy fixed lifespan_warning_years retired")
	assert_near(float(cfg.get("lifespan_warn_share", -1.0)), 0.10, 1e-6)
	assert_near(float(cfg.get("lifespan_urgent_share", -1.0)), 0.03, 1e-6)
	assert_near(float(cfg.get("lifespan_urgent_years", -1.0)), 5.0, 1e-6)

	var cases: Array = [
		# Qi Refining L_cap = 120
		[120.0 - 12.1, 120.0, "none"],
		[120.0 - 12.0, 120.0, "warn"],
		[120.0 - 5.0, 120.0, "urgent"],
		# Nascent Soul L_cap = 1000
		[1000.0 - 101.0, 1000.0, "none"],
		[1000.0 - 99.0, 1000.0, "warn"],
		[1000.0 - 30.0, 1000.0, "urgent"],
		# Degenerate L_cap = 0.0 -> urgent without divide-by-zero
		[20.0, 0.0, "urgent"],
	]
	for row in cases:
		var age_v: float = float(row[0])
		var cap_v: float = float(row[1])
		var want: String = str(row[2])
		var adv_s: String = Advisor.lifespan_severity(age_v, cap_v, cfg)
		var hud_s: String = _MapScreen.lifespan_severity_for(age_v, cap_v, cfg)
		assert_eq(adv_s, want, "Advisor lifespan_severity(age=%.1f, cap=%.1f)" % [age_v, cap_v])
		assert_eq(hud_s, want, "HUD lifespan_severity_for(age=%.1f, cap=%.1f)" % [age_v, cap_v])

	# Verify live Advisor.alerts(s) obeys unified thresholds at Qi Refining
	var s := _session()
	var cap: float = CultivationRules.lifespan(s.player, s.gd, s.sheet()).total
	s.player.age = cap - (cap * 0.10 + 1.0)
	assert_false(Advisor.alerts(s).any(func(a): return str(a.id) == "lifespan"), "above 10% left -> no alert")
	s.player.age = cap - (cap * 0.10)
	var warn_hits: Array = Advisor.alerts(s).filter(func(a): return str(a.id) == "lifespan")
	assert_eq(warn_hits.size(), 1, "at 10% left -> warn alert")
	assert_eq(str(warn_hits[0].severity), "warn")
	assert_true(bool(warn_hits[0].snoozable), "warn lifespan is snoozable")
	s.player.age = cap - 5.0
	var urg_hits: Array = Advisor.alerts(s).filter(func(a): return str(a.id) == "lifespan")
	assert_eq(urg_hits.size(), 1, "at 5y left -> urgent alert")
	assert_eq(str(urg_hits[0].severity), "urgent")
	assert_false(bool(urg_hits[0].snoozable), "urgent lifespan is not snoozable")
	s.shutdown()


func test_ac3_snapshot_name_and_unrated_power_guard() -> void:
	var s := _session()
	var snap: Dictionary = StateSnapshot.take(s)
	assert_eq(str(snap.get("name", "")), s.player.name, "StateSnapshot carries name")
	assert_eq(str(snap.get("player_name", "")), s.player.name, "StateSnapshot carries player_name")

	var before: Dictionary = snap.duplicate(true)
	before["power"] = -1.0
	var after: Dictionary = snap.duplicate(true)
	after["power"] = 1250.0
	var diff1: Array = StateSnapshot.diff(before, after, s.gd)
	var pr_hits: Array = diff1.filter(func(d): return str(d.key) == "power_rated")
	assert_eq(pr_hits.size(), 1, "unrated -1 -> 1250 emits power_rated")
	assert_eq(int(pr_hits[0].delta), 0, "power_rated delta == 0 (never +1251)")
	assert_eq(str(pr_hits[0].tone), "neutral", "power_rated tone is neutral")
	assert_false(diff1.any(func(d): return str(d.key) == "power"), "no bogus numeric power delta on first rating")
	assert_near(_MapScreen.box_delta_for("power", -1.0, 1250.0), 0.0, 1e-9, "HUD box delta is 0.0 on unrated -> rated")
	assert_eq(HudReadouts.change_text(_MapScreen.box_delta_for("power", -1.0, 1250.0)), "", "HUD box delta text is empty")

	# Second transition: rated 1250 -> 1300 emits normal numeric +50 delta
	var after2: Dictionary = snap.duplicate(true)
	after2["power"] = 1300.0
	var diff2: Array = StateSnapshot.diff(after, after2, s.gd)
	var p_hits: Array = diff2.filter(func(d): return str(d.key) == "power")
	assert_eq(p_hits.size(), 1, "rated 1250 -> 1300 emits normal power delta")
	assert_eq(int(p_hits[0].delta), 50, "rated delta == +50")
	assert_near(_MapScreen.box_delta_for("power", 1250.0, 1300.0), 50.0, 1e-9, "HUD box delta == +50")
	s.shutdown()


func test_ac3_bounded_ephemeral_read_cache_and_zero_static_var_caches() -> void:
	assert_eq(GameSession.READ_CACHE_MAX_ENTRIES, 128, "READ_CACHE_MAX_ENTRIES == 128")
	var s := _session()

	# Overflow cap check (> 128 keys)
	for i in 200:
		s.cache_put("probe_key_%d" % i, {"v": i})
	assert_true(s._read_cache.size() <= 128, "cache stays bounded <= 128 (%d)" % s._read_cache.size())
	assert_eq(s._read_cache.size(), 128, "cache holds up to 128 entries")
	assert_true(s._read_cache.has("probe_key_199"), "newest key retained")
	assert_false(s._read_cache.has("probe_key_0"), "oldest key evicted")

	# Excluded from to_dict()
	var saved: Dictionary = s.to_dict()
	assert_false(saved.has("_read_cache"), "_read_cache excluded from to_dict()")
	assert_false(saved.has("state_revision"), "state_revision excluded from to_dict()")

	# Cleared + state_revision bumped on mutating action
	var rev0: int = s.state_revision
	s.cultivate(1)
	assert_true(s.state_revision > rev0, "mutating action increments state_revision")
	assert_true(s._read_cache.is_empty(), "mutating action clears _read_cache")

	# Cleared + state_revision bumped on load_dict()
	s.cache_put("before_load", 1)
	var rev1: int = s.state_revision
	var lr: Dictionary = s.load_dict(saved)
	assert_true(bool(lr.ok), "load_dict succeeds")
	assert_true(s.state_revision > rev1, "load_dict increments state_revision")
	assert_true(s._read_cache.is_empty(), "load_dict clears _read_cache")

	# Cleared + state_revision bumped on new_game()
	s.cache_put("before_new", 1)
	var rev2: int = s.state_revision
	s.new_game(4243, {"mode": "roll", "name": "Mới", "gender": "male", "origin": "tan_tu"})
	assert_true(s.state_revision > rev2, "new_game increments state_revision")
	assert_true(s._read_cache.is_empty(), "new_game clears _read_cache")

	# Static scan: zero `static var` mutable caches on Advisor or GameQuery
	for path in ["res://src/gameplay/session/advisor.gd", "res://src/gameplay/session/game_query.gd"]:
		var text: String = FileAccess.get_file_as_string(path)
		for line in text.split("\n"):
			var code: String = line.split("#")[0].strip_edges()
			assert_false(code.begins_with("static var ") or code.contains(" static var "),
				"%s must not declare static var mutable caches: %s" % [path, code])
	s.shutdown()
