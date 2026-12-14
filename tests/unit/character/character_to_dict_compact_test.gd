extends DaoTestSuite
## Unit tests for compact non-player Character.to_dict() serialization:
## - Player records (`is_player == true`) emit all canonical schema keys unchanged.
## - Non-player records (`not is_player`) omit verified-safe empty/zero/false defaults
##   while preserving exact field-by-field round-trip equality through JSON + Character.from_dict().
## - Edge cases: `diagram` vs `diagram_preset_*` migration guard, `ever_joined_sect` vs `sect_id`,
##   `tree_baseline`, Natal bond canonical 5-key group, beast fields, and measurable 5k byte reduction.


static func _assert_characters_equal(suite: DaoTestSuite, actual: Character, expected: Character, ctx: String) -> void:
	suite.assert_eq(actual.id, expected.id, "%s: id" % ctx)
	suite.assert_eq(actual.name, expected.name, "%s: name" % ctx)
	suite.assert_eq(actual.gender, expected.gender, "%s: gender" % ctx)
	suite.assert_near(actual.age, expected.age, 1e-9, "%s: age" % ctx)
	suite.assert_eq(actual.alive, expected.alive, "%s: alive" % ctx)
	suite.assert_eq(actual.death_cause, expected.death_cause, "%s: death_cause" % ctx)
	suite.assert_eq(actual.is_player, expected.is_player, "%s: is_player" % ctx)
	suite.assert_eq(actual.birth_mode, expected.birth_mode, "%s: birth_mode" % ctx)
	suite.assert_eq(actual.origin, expected.origin, "%s: origin" % ctx)
	suite.assert_eq(actual.archetype, expected.archetype, "%s: archetype" % ctx)
	suite.assert_eq(actual.traits, expected.traits, "%s: traits" % ctx)
	suite.assert_eq(actual.npc_traits, expected.npc_traits, "%s: npc_traits" % ctx)
	suite.assert_eq(actual.tie_rows, expected.tie_rows, "%s: tie_rows" % ctx)
	suite.assert_eq(actual.met_list, expected.met_list, "%s: met_list" % ctx)
	suite.assert_eq(actual.diagram, expected.diagram, "%s: diagram" % ctx)
	suite.assert_eq(actual.diagram_preset_foreseen, expected.diagram_preset_foreseen, "%s: diagram_preset_foreseen" % ctx)
	suite.assert_eq(actual.diagram_preset_ambush, expected.diagram_preset_ambush, "%s: diagram_preset_ambush" % ctx)
	suite.assert_eq(actual.known_diagrams, expected.known_diagrams, "%s: known_diagrams" % ctx)
	suite.assert_eq(actual.known_blueprints, expected.known_blueprints, "%s: known_blueprints" % ctx)
	suite.assert_eq(Array(actual.known_talisman_patterns), Array(expected.known_talisman_patterns), "%s: known_talisman_patterns" % ctx)
	suite.assert_eq(actual.sealing_job, expected.sealing_job, "%s: sealing_job" % ctx)
	suite.assert_eq(actual.sealing_exhaustion_seasons, expected.sealing_exhaustion_seasons, "%s: sealing_exhaustion_seasons" % ctx)
	suite.assert_eq(actual.is_beast, expected.is_beast, "%s: is_beast" % ctx)
	suite.assert_eq(actual.thien_phu, expected.thien_phu, "%s: thien_phu" % ctx)
	suite.assert_eq(actual.linh_can.to_dict(), expected.linh_can.to_dict(), "%s: linh_can" % ctx)
	suite.assert_eq(actual.realm_index, expected.realm_index, "%s: realm_index" % ctx)
	suite.assert_eq(actual.stage, expected.stage, "%s: stage" % ctx)
	suite.assert_eq(actual.level, expected.level, "%s: level" % ctx)
	suite.assert_eq(actual.level_peak, expected.level_peak, "%s: level_peak" % ctx)
	suite.assert_near(actual.tu_vi, expected.tu_vi, 1e-9, "%s: tu_vi" % ctx)
	suite.assert_eq(actual.bare_attempts, expected.bare_attempts, "%s: bare_attempts" % ctx)
	suite.assert_eq(actual.failed_pills, expected.failed_pills, "%s: failed_pills" % ctx)
	suite.assert_eq(actual.talisman_used, expected.talisman_used, "%s: talisman_used" % ctx)
	suite.assert_eq(actual.attempt_log, expected.attempt_log, "%s: attempt_log" % ctx)
	suite.assert_eq(actual.has_insight, expected.has_insight, "%s: has_insight" % ctx)
	suite.assert_eq(actual.cap_used, expected.cap_used, "%s: cap_used" % ctx)
	suite.assert_eq(actual.fight_meters, expected.fight_meters, "%s: fight_meters" % ctx)
	suite.assert_near(actual.lifespan_bonus, expected.lifespan_bonus, 1e-9, "%s: lifespan_bonus" % ctx)
	suite.assert_near(actual.vitality, expected.vitality, 1e-9, "%s: vitality" % ctx)
	suite.assert_near(actual.dan_doc, expected.dan_doc, 1e-9, "%s: dan_doc" % ctx)
	suite.assert_near(actual.tam_ma, expected.tam_ma, 1e-9, "%s: tam_ma" % ctx)
	suite.assert_eq(actual.linh_thach, expected.linh_thach, "%s: linh_thach" % ctx)
	suite.assert_eq(actual.techniques, expected.techniques, "%s: techniques" % ctx)
	suite.assert_eq(actual.main_tech, expected.main_tech, "%s: main_tech" % ctx)
	suite.assert_eq(actual.aux_tech, expected.aux_tech, "%s: aux_tech" % ctx)
	suite.assert_eq(actual.second_tech, expected.second_tech, "%s: second_tech" % ctx)
	suite.assert_eq(actual.equipped, expected.equipped, "%s: equipped" % ctx)
	suite.assert_eq(actual.equip_slots, expected.equip_slots, "%s: equip_slots" % ctx)
	suite.assert_eq(actual.tree_nodes, expected.tree_nodes, "%s: tree_nodes" % ctx)
	suite.assert_eq(actual.tree_points, expected.tree_points, "%s: tree_points" % ctx)
	suite.assert_eq(actual.tree_baseline, expected.tree_baseline, "%s: tree_baseline" % ctx)
	suite.assert_eq(actual.side_tree_ranks, expected.side_tree_ranks, "%s: side_tree_ranks" % ctx)
	suite.assert_eq(actual.capabilities, expected.capabilities, "%s: capabilities" % ctx)
	suite.assert_eq(actual.natal_item_id, expected.natal_item_id, "%s: natal_item_id" % ctx)
	suite.assert_eq(actual.natal_seasons, expected.natal_seasons, "%s: natal_seasons" % ctx)
	suite.assert_eq(actual.natal_paused, expected.natal_paused, "%s: natal_paused" % ctx)
	suite.assert_eq(actual.natal_base_seasons, expected.natal_base_seasons, "%s: natal_base_seasons" % ctx)
	suite.assert_eq(actual.natal_anchor_season, expected.natal_anchor_season, "%s: natal_anchor_season" % ctx)
	suite.assert_eq(actual.visited, expected.visited, "%s: visited" % ctx)
	suite.assert_eq(actual.blink_year, expected.blink_year, "%s: blink_year" % ctx)
	suite.assert_eq(actual.skills, expected.skills, "%s: skills" % ctx)
	suite.assert_eq(actual.pill_uses, expected.pill_uses, "%s: pill_uses" % ctx)
	suite.assert_eq(actual.formations, expected.formations, "%s: formations" % ctx)
	suite.assert_eq(actual.beasts, expected.beasts, "%s: beasts" % ctx)
	suite.assert_eq(actual.insect_colonies, expected.insect_colonies, "%s: insect_colonies" % ctx)
	suite.assert_eq(actual.owner_id, expected.owner_id, "%s: owner_id" % ctx)
	suite.assert_eq(actual.loyalty, expected.loyalty, "%s: loyalty" % ctx)
	suite.assert_eq(actual.perks, expected.perks, "%s: perks" % ctx)
	suite.assert_eq(actual.has_edge, expected.has_edge, "%s: has_edge" % ctx)
	suite.assert_eq(actual.background, expected.background, "%s: background" % ctx)
	suite.assert_eq(actual.bt_fate, expected.bt_fate, "%s: bt_fate" % ctx)
	suite.assert_eq(actual.sect_id, expected.sect_id, "%s: sect_id" % ctx)
	suite.assert_eq(actual.sect_rank, expected.sect_rank, "%s: sect_rank" % ctx)
	suite.assert_eq(actual.location_id, expected.location_id, "%s: location_id" % ctx)
	suite.assert_eq(actual.home_id, expected.home_id, "%s: home_id" % ctx)
	suite.assert_eq(actual.master_id, expected.master_id, "%s: master_id" % ctx)
	suite.assert_eq(actual.parent_id, expected.parent_id, "%s: parent_id" % ctx)
	suite.assert_eq(actual.attitude, expected.attitude, "%s: attitude" % ctx)
	suite.assert_eq(actual.last_talk_season, expected.last_talk_season, "%s: last_talk_season" % ctx)
	suite.assert_near(actual.season_time_used, expected.season_time_used, 1e-9, "%s: season_time_used" % ctx)
	suite.assert_eq(actual.interaction_buffs, expected.interaction_buffs, "%s: interaction_buffs" % ctx)
	suite.assert_near(actual.heart_demon_used, expected.heart_demon_used, 1e-9, "%s: heart_demon_used" % ctx)
	suite.assert_eq(actual.active_visits, expected.active_visits, "%s: active_visits" % ctx)
	suite.assert_eq(actual.interaction_flags, expected.interaction_flags, "%s: interaction_flags" % ctx)
	suite.assert_eq(actual.tribulation_buffs, expected.tribulation_buffs, "%s: tribulation_buffs" % ctx)
	suite.assert_eq(actual.quest_boons, expected.quest_boons, "%s: quest_boons" % ctx)
	suite.assert_near(actual.quest_gain_total_w, expected.quest_gain_total_w, 1e-9, "%s: quest_gain_total_w" % ctx)
	suite.assert_eq(actual.quest_tree_points_used, expected.quest_tree_points_used, "%s: quest_tree_points_used" % ctx)
	suite.assert_eq(actual.slotted_talismans, expected.slotted_talismans, "%s: slotted_talismans" % ctx)
	suite.assert_eq(actual.slotted_phu_bao, expected.slotted_phu_bao, "%s: slotted_phu_bao" % ctx)
	suite.assert_eq(actual.talisman_pouch, expected.talisman_pouch, "%s: talisman_pouch" % ctx)
	suite.assert_eq(actual.breakthrough_ages, expected.breakthrough_ages, "%s: breakthrough_ages" % ctx)
	suite.assert_eq(actual.hoa_than_root_tier, expected.hoa_than_root_tier, "%s: hoa_than_root_tier" % ctx)
	suite.assert_eq(actual.ever_joined_sect, expected.ever_joined_sect, "%s: ever_joined_sect" % ctx)
	suite.assert_eq(actual.player_milestones, expected.player_milestones, "%s: player_milestones" % ctx)
	suite.assert_eq(actual.sun_dao_tam_realm_gained, expected.sun_dao_tam_realm_gained, "%s: sun_dao_tam_realm_gained" % ctx)


static func _json_roundtrip_char(c: Character) -> Character:
	var raw: Dictionary = c.to_dict()
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(raw, "", false, true))
	return Character.from_dict(parsed)


func _make_typical_npc(idx: int = 1) -> Character:
	var c := Character.new()
	c.id = "p%d" % idx
	c.name = "Lâm Tán Tu %d" % idx
	c.gender = "male" if idx % 2 == 0 else "female"
	c.age = 24.5 + float(idx % 60)
	c.alive = true
	c.is_player = false
	c.archetype = "kiem_tu"
	c.npc_traits = {"personality": ["calm", "cautious"], "calling": "luyen_khi", "fate": [], "gained": []}
	c.thien_phu = {"ngo_tinh": 58, "can_cot": 61, "than_hon": 54, "co_duyen": 49, "khi_van": 52, "dao_tam": 55}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"kim": 62.5, "thuy": 48.0}
	c.realm_index = 1
	c.stage = 1
	c.level = 14
	c.level_peak = 14
	c.linh_thach = 180
	c.techniques = {"t_main": {"def": {"name": "Thanh Phong Quyết", "tier": 1, "layers": 6}, "layer": 2, "mastery": 0.0, "seal_seasons": 0}}
	c.main_tech = "t_main"
	c.aux_tech = ["", ""]
	c.equipped = ["i_sw_%d" % idx]
	c.equip_slots = {"i_sw_%d" % idx: "weapon"}
	c.tree_nodes = [1, 2, 3, 4]
	c.tree_points = 0
	c.skills = {"luyen_khi": {"level": 3, "xp": 0.0}}
	c.sect_id = "s1" if idx % 3 != 0 else ""
	c.sect_rank = "ngoai_mon" if c.sect_id != "" else ""
	c.location_id = "pl1"
	c.home_id = "pl1"
	return c


func test_player_to_dict_emits_all_fields_unchanged() -> void:
	var p := _make_typical_npc(10)
	p.is_player = true
	var d: Dictionary = p.to_dict()
	assert_eq(Character.validate_dict(d), "", "player to_dict passes validate_dict")
	for k in [
		"death_cause", "birth_mode", "origin", "traits", "tie_rows", "met_list",
		"diagram", "diagram_preset_foreseen", "diagram_preset_ambush", "known_diagrams",
		"known_blueprints", "known_talisman_patterns", "sealing_job", "sealing_exhaustion_seasons",
		"tu_vi", "bare_attempts", "failed_pills", "talisman_used", "attempt_log", "has_insight",
		"cap_used", "fight_meters", "lifespan_bonus", "dan_doc", "tam_ma", "second_tech",
		"side_tree_ranks", "natal_item_id", "natal_seasons", "natal_paused",
		"natal_base_seasons", "natal_anchor_season", "visited", "blink_year", "pill_uses",
		"formations", "beasts", "insect_colonies", "owner_id", "loyalty", "perks", "has_edge",
		"background", "last_talk_season", "season_time_used", "interaction_buffs",
		"heart_demon_used", "active_visits", "interaction_flags", "tribulation_buffs",
		"quest_boons", "quest_gain_total_w", "quest_tree_points_used", "slotted_talismans",
		"slotted_phu_bao", "talisman_pouch", "breakthrough_ages", "hoa_than_root_tier",
		"ever_joined_sect", "player_milestones", "sun_dao_tam_realm_gained",
	]:
		assert_true(d.has(k), "player to_dict always emits '%s'" % k)

	var restored := _json_roundtrip_char(p)
	_assert_characters_equal(self, restored, p, "player default roundtrip")


func test_npc_default_to_dict_omits_safe_defaults_and_roundtrips_identically() -> void:
	# 1. Rogue NPC (sect_id == "", ever_joined_sect == false)
	var rogue := _make_typical_npc(3)
	assert_eq(rogue.sect_id, "", "precondition: rogue has empty sect_id")
	var d_rogue: Dictionary = rogue.to_dict()
	assert_eq(Character.validate_dict(d_rogue), "", "compact rogue passes validate_dict")

	for omitted_k in [
		"death_cause", "birth_mode", "origin", "traits", "tie_rows", "met_list",
		"diagram_preset_foreseen", "diagram_preset_ambush", "known_diagrams",
		"known_blueprints", "known_talisman_patterns", "sealing_job", "sealing_exhaustion_seasons",
		"tu_vi", "bare_attempts", "failed_pills", "talisman_used", "attempt_log", "has_insight",
		"cap_used", "fight_meters", "lifespan_bonus", "dan_doc", "tam_ma",
		"side_tree_ranks", "natal_seasons",
		"visited", "blink_year", "pill_uses",
		"formations", "beasts", "insect_colonies", "owner_id", "loyalty", "perks", "has_edge",
		"background", "last_talk_season", "season_time_used", "interaction_buffs",
		"heart_demon_used", "active_visits", "interaction_flags", "tribulation_buffs",
		"quest_boons", "quest_gain_total_w", "quest_tree_points_used", "slotted_talismans",
		"slotted_phu_bao", "breakthrough_ages", "hoa_than_root_tier",
		"ever_joined_sect", "player_milestones", "sun_dao_tam_realm_gained",
	]:
		assert_false(d_rogue.has(omitted_k), "default NPC omits '%s'" % omitted_k)

	# Core fast-path, _write_build_fields parity, and identity keys stay present
	for kept_k in [
		"id", "name", "gender", "age", "alive", "is_player", "archetype", "npc_traits",
		"diagram", "is_beast", "thien_phu", "linh_can", "realm_index", "stage", "level",
		"level_peak", "vitality", "linh_thach", "techniques", "main_tech", "aux_tech",
		"second_tech", "equipped", "equip_slots", "tree_nodes", "tree_points",
		"tree_baseline", "capabilities", "natal_item_id", "natal_paused",
		"natal_base_seasons", "natal_anchor_season", "skills", "bt_fate", "sect_id",
		"sect_rank", "location_id", "home_id", "master_id", "parent_id", "attitude",
		"talisman_pouch",
	]:
		assert_true(d_rogue.has(kept_k), "default NPC retains core key '%s'" % kept_k)

	_assert_characters_equal(self, _json_roundtrip_char(rogue), rogue, "rogue default roundtrip")

	# 2. Sect NPC with ever_joined_sect == false must NOT flip to true on from_dict()!
	var sect_false := _make_typical_npc(1)
	assert_eq(sect_false.sect_id, "s1", "precondition: sect_false belongs to sect")
	sect_false.ever_joined_sect = false
	assert_true(sect_false.to_dict().has("ever_joined_sect"), "sect NPC with ever_joined_sect=false emits key to preserve exact value")
	_assert_characters_equal(self, _json_roundtrip_char(sect_false), sect_false, "sect NPC ever_joined_sect=false roundtrip")

	# 3. Sect NPC with ever_joined_sect == true omits ever_joined_sect and roundtrips true.
	var sect_true := _make_typical_npc(2)
	sect_true.ever_joined_sect = true
	assert_false(sect_true.to_dict().has("ever_joined_sect"), "sect NPC with ever_joined_sect=true omits default-derived key")
	_assert_characters_equal(self, _json_roundtrip_char(sect_true), sect_true, "sect NPC ever_joined_sect=true roundtrip")

	# 4. NPC with non-empty diagram and empty presets must NOT trigger legacy preset seeding on from_dict()!
	var diag_npc := _make_typical_npc(4)
	diag_npc.diagram = {"id": "luong_nghi", "level": 2, "placement": ["a1", "a2"], "lay": true}
	var d_diag: Dictionary = diag_npc.to_dict()
	assert_true(d_diag.has("diagram") and d_diag.has("diagram_preset_foreseen") and d_diag.has("diagram_preset_ambush"),
		"NPC with active diagram preserves empty presets explicitly against legacy fallback")
	_assert_characters_equal(self, _json_roundtrip_char(diag_npc), diag_npc, "NPC active diagram with empty presets roundtrip")

	# 5. NPC with Natal item emits all 5 canonical Natal keys (even when natal_paused == false).
	var natal_npc := _make_typical_npc(5)
	natal_npc.natal_item_id = "i_sw_5"
	natal_npc.natal_seasons = 0
	natal_npc.natal_paused = false
	natal_npc.natal_base_seasons = 240
	natal_npc.natal_anchor_season = 4800
	var d_natal: Dictionary = natal_npc.to_dict()
	for nk in ["natal_item_id", "natal_seasons", "natal_paused", "natal_base_seasons", "natal_anchor_season"]:
		assert_true(d_natal.has(nk), "NPC with Natal item emits canonical key '%s'" % nk)
	_assert_characters_equal(self, _json_roundtrip_char(natal_npc), natal_npc, "NPC Natal bond roundtrip")

	# 6. Beast NPC preserves tu_vi, owner_id, loyalty keys.
	var beast := Character.new()
	beast.id = "p_beast"
	beast.name = "Thanh Hạc"
	beast.is_beast = true
	var d_beast: Dictionary = beast.to_dict()
	assert_true(d_beast.has("tu_vi") and d_beast.has("owner_id") and d_beast.has("loyalty"),
		"beast record retains tu_vi, owner_id, loyalty")
	_assert_characters_equal(self, _json_roundtrip_char(beast), beast, "beast default roundtrip")


func test_npc_populated_to_dict_preserves_every_non_default_field_roundtrip() -> void:
	var c := _make_typical_npc(99)
	c.alive = false
	c.death_cause = "Tử chiến"
	c.birth_mode = "tu_dinh"
	c.origin = "tong_mon"
	c.traits = ["kien_dinh", "cuong_truc"]
	c.tie_rows = [{"stat": "attack_pct", "value": 3.0, "source": "tie", "with": "p2"}]
	c.met_list = ["p1", "p2"]
	c.diagram = {"id": "tam_tai", "level": 3, "placement": ["art1", "art2", "art3"], "lay": true}
	c.diagram_preset_foreseen = {"id": "tam_tai", "level": 3, "placement": ["art1", "art2", "art3"], "lay": true}
	c.diagram_preset_ambush = {"id": "luong_nghi", "level": 2, "placement": ["art1", "art2"], "lay": false}
	c.known_diagrams = [{"id": "tam_tai", "level": 3}, {"id": "luong_nghi", "level": 2}]
	c.known_blueprints = ["bp_thanh_lien_kiem"]
	c.known_talisman_patterns = ["phu_bao_t2", "suc_dia"]
	c.sealing_job = {
		"tier": 2,
		"sealed_art_id": "fire_sword_direct",
		"sealed_element": "hoa",
		"pattern_id": "phu_bao_t2",
		"seasons_remaining": 1,
		"reserved_ink": 500,
		"reserved_items": ["i_mat_1"],
		"pending_resolution": true,
	}
	c.sealing_exhaustion_seasons = 3
	c.tu_vi = 123.5
	c.bare_attempts = 2
	c.failed_pills = 1
	c.talisman_used = true
	c.attempt_log = [0.45, 0.72]
	c.has_insight = true
	c.cap_used = {"cap_12": true}
	c.fight_meters = {"playing_past_the_break": 0.65}
	c.lifespan_bonus = 40.0
	c.vitality = 0.75
	c.dan_doc = 18.5
	c.tam_ma = 22.0
	c.second_tech = "t_sec"
	c.side_tree_ranks = {"tech:t_main": {"st_n1": 2, "st_n2": 1}}
	c.capabilities = [3, 17]
	c.natal_item_id = "i_sw_99"
	c.natal_seasons = 44
	c.natal_paused = true
	c.natal_base_seasons = 320
	c.natal_anchor_season = 4812
	c.visited = ["pl1", "pl2"]
	c.blink_year = 1205
	c.pill_uses = {"truc_co_dan": 1}
	c.formations = {"ho_son": 2}
	c.beasts = ["p_b1"]
	c.insect_colonies = [{
		"id": "col_1",
		"species_id": "thiet_khai",
		"tier": 2,
		"count": 150,
		"mode": "breed",
		"deploy_count": 90,
		"breed_target": 200,
		"diet_credit": 12.5,
		"stone_substitute": true,
		"sovereign": true,
		"evolve_insight_pp": 8.0,
		"dormant_seasons": 1,
		"prepaid_feed_lt": 5,
		"hatched_this_season": true,
		"evolved_this_season": false,
		"heirloom_locked": true,
	}]
	c.owner_id = "p_owner"
	c.loyalty = 88
	c.perks = ["dao_cot", "tho_nguyen"]
	c.has_edge = true
	c.background = "rich_family"
	c.bt_fate = {"realm": 1, "ok": true}
	c.master_id = "p_master"
	c.parent_id = "p_parent"
	c.attitude = 45
	c.last_talk_season = 4820
	c.season_time_used = 0.5
	c.interaction_buffs = [{"source": "Luận đạo", "stat": "ngo_tinh", "value": 4.0, "expires_season": 4824}]
	c.heart_demon_used = 7.5
	c.active_visits = [{"quest_id": "q1", "npc_id": "p5", "completed": false}]
	c.interaction_flags = {"owed_favor": true}
	c.tribulation_buffs = [{"step_id": "dt_1", "source": "Thiên Kiếp", "label": "Độ Kiếp", "mods": [{"stat": "dao_tam", "value": 5.0}]}]
	c.quest_boons = [{"quest_id": "q_major", "title": "Cơ Duyên", "mods": [{"stat": "than_hon", "value": 3.0}]}]
	c.quest_gain_total_w = 18.0
	c.quest_tree_points_used = 2
	c.slotted_talismans = [{"template": "hoa_cau_phu", "tier": 1, "guard_spec": [{"kind": "hp_below", "value": 0.5}], "free_slot": false}]
	c.slotted_phu_bao = {"item_id": "i_pb_1", "guard_spec": [], "blind_auto_arm": true, "free_slot": false}
	c.talisman_pouch = ["i_tal_1", "i_tal_2"]
	c.breakthrough_ages = {1: 31.25, 2: 88.5}
	c.hoa_than_root_tier = 2
	c.ever_joined_sect = true
	c.player_milestones = {"first_duel": true}
	c.sun_dao_tam_realm_gained = 4

	var d: Dictionary = c.to_dict()
	assert_eq(Character.validate_dict(d), "", "populated NPC passes validate_dict")
	var restored := _json_roundtrip_char(c)
	_assert_characters_equal(self, restored, c, "populated NPC full roundtrip")


func test_npc_compact_json_byte_reduction_and_5k_timing() -> void:
	var as_player := _make_typical_npc(1)
	as_player.is_player = true
	var as_npc := _make_typical_npc(1)
	as_npc.is_player = false

	var player_bytes: int = JSON.stringify(as_player.to_dict(), "", false, true).to_utf8_buffer().size()
	var npc_bytes: int = JSON.stringify(as_npc.to_dict(), "", false, true).to_utf8_buffer().size()
	var saved_per_npc: int = player_bytes - npc_bytes

	# Build 5,000-NPC tables (full 95-key schema vs compact non-player schema) and time stringify + parse_string
	var people_full: Dictionary = {}
	var people_compact: Dictionary = {}
	for i in 5000:
		var npc := _make_typical_npc(i)
		people_compact[npc.id] = npc.to_dict()
		npc.is_player = true
		people_full[npc.id] = npc.to_dict()

	var t_fstr_0: int = Time.get_ticks_usec()
	var full_payload: String = JSON.stringify(people_full, "", false, true)
	var full_stringify_ms: float = float(Time.get_ticks_usec() - t_fstr_0) / 1000.0

	var t_fparse_0: int = Time.get_ticks_usec()
	var full_parsed: Variant = JSON.parse_string(full_payload)
	var full_parse_ms: float = float(Time.get_ticks_usec() - t_fparse_0) / 1000.0

	var t_cstr_0: int = Time.get_ticks_usec()
	var compact_payload: String = JSON.stringify(people_compact, "", false, true)
	var compact_stringify_ms: float = float(Time.get_ticks_usec() - t_cstr_0) / 1000.0

	var t_cparse_0: int = Time.get_ticks_usec()
	var compact_parsed: Variant = JSON.parse_string(compact_payload)
	var compact_parse_ms: float = float(Time.get_ticks_usec() - t_cparse_0) / 1000.0

	assert_true(full_parsed is Dictionary and (full_parsed as Dictionary).size() == 5000, "5k full people table round-tripped")
	assert_true(compact_parsed is Dictionary and (compact_parsed as Dictionary).size() == 5000, "5k compact people table round-tripped")
	var full_mib: float = float(full_payload.to_utf8_buffer().size()) / (1024.0 * 1024.0)
	var compact_mib: float = float(compact_payload.to_utf8_buffer().size()) / (1024.0 * 1024.0)
	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("[COMPACT 5K BENCH] per_npc=%dB->%dB (-%dB) | 5k_people=%.2f->%.2f MiB (-%.2f MiB) | stringify=%.1f->%.1fms | parse=%.1f->%.1fms" % [
			player_bytes, npc_bytes, saved_per_npc, full_mib, compact_mib, full_mib - compact_mib,
			full_stringify_ms, compact_stringify_ms, full_parse_ms, compact_parse_ms,
		])
	assert_true(saved_per_npc >= 1000, "compact non-player to_dict saves >= 1000 bytes/NPC (saved %dB: %dB -> %dB)" % [
		saved_per_npc, player_bytes, npc_bytes,
	])
	assert_true(compact_mib < full_mib - 4.5, "5k people JSON saves > 4.5 MiB (%.2f -> %.2f MiB)" % [full_mib, compact_mib])
