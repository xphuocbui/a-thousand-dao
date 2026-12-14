extends DaoTestSuite
## Fast unit suite (<0.2s) for BuildPreflightAnalyzer:
## 1. Table-driven coverage of all 9 `_detect_clock_conflicts` rules, `stance_cap` (>2 coexisting stances),
##    and scoped `art_speed_pct` modifying `eff_cd`.
## 2. Live `Character` extraction covering equipped named + rolled items, Way arts, `DaoDoMastery`,
##    and `StatSheet` pre-override/dead-healing readouts with zero side effects.
## 3. Direct compiler parity verifying `BuildPreflightAnalyzer.analyze(c, gd, db, sh)` active/stripped/locked
##    art IDs match `FighterCompiler.compile(c, gd, db, sh)` on `only_tag + art_tag_grant`,
##    `root_has`, `root_lacks`, and `adapted_copy`.

const _Analyzer = preload("res://src/gameplay/combat/fight/build_preflight_analyzer.gd")


static func _sorted_ids(ids: Variant) -> PackedStringArray:
	var arr: Array[String] = []
	for raw in ids:
		arr.append(str(raw))
	arr.sort()
	return PackedStringArray(arr)


static func _compiled_art_ids(profile: FighterProfile) -> PackedStringArray:
	var arr: Array[String] = []
	if profile != null:
		for a in profile.arts:
			arr.append(str(a.id))
	arr.sort()
	return PackedStringArray(arr)


static func _conflict_codes(res: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for raw_c in Array(res.get("clock_conflicts", [])):
		if raw_c is Dictionary:
			out.append(str((raw_c as Dictionary).get("detail_code", "")))
	return out


static func _make_live_character(
	cid: String,
	elements: Dictionary,
	variants: Dictionary = {},
	realm_idx: int = 2
) -> Character:
	var c := Character.new()
	c.id = cid
	c.name = "Preflight Test Cultivator"
	c.is_player = true
	c.realm_index = realm_idx
	c.stage = 0
	c.level = Ladder.stage_first_level(TestFixtures.game_data(), realm_idx, 0)
	c.level_peak = c.level
	for def in TestFixtures.game_data().thien_phu_defs():
		c.thien_phu[def.id] = 60
	c.linh_can = LinhCan.new()
	for ek in elements:
		c.linh_can.elements[str(ek)] = float(elements[ek])
	for vk in variants:
		c.linh_can.variants[str(vk)] = float(variants[vk])
	return c


# =============================================================================
# 1. Table-Driven Clock Conflicts (All 9 Rules), Stance Cap, & Scoped Speed
# =============================================================================
func test_clock_conflicts_all_nine_rules_table_driven() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cases: Array = [
		# Rule 1: rooted-form + thorn-rain -> stance_suppression
		{
			"name": "rule1_rooted_suppresses_thorn_rain_triggers",
			"fixture": {
				"arts": [
					{"id": "rooted-form", "name": "Rooted Form", "element": "wood", "tags": ["wood", "stance"], "c_art": 0.0, "cooldown": 6.0},
					{"id": "thorn-rain", "name": "Thorn Rain", "element": "wood", "tags": ["wood", "hit"], "c_art": 1.2, "cooldown": 3.0},
				],
			},
			"want_code": "rooted_thorn_rain",
			"want_kind": "stance_suppression",
			"expect_present": true,
		},
		{
			"name": "rule1_rooted_alone_clean",
			"fixture": {
				"arts": [
					{"id": "rooted-form", "name": "Rooted Form", "element": "wood", "tags": ["wood", "stance"], "c_art": 0.0, "cooldown": 6.0},
					{"id": "wood-slash", "name": "Wood Slash", "element": "wood", "tags": ["wood", "hit"], "c_art": 1.2, "cooldown": 3.0},
				],
			},
			"want_code": "rooted_thorn_rain",
			"expect_present": false,
		},
		# Rule 2: the-handle-points-east + non-metal non-rolled art
		{
			"name": "rule2_handle_points_east_non_metal_triggers",
			"fixture": {
				"arts": [
					{"id": "the-handle-points-east", "name": "Handle Points East", "element": "metal", "tags": ["metal", "sword"], "c_art": 1.5, "cooldown": 4.0},
					{"id": "fire-palm", "name": "Fire Palm", "element": "fire", "tags": ["fire", "palm"], "c_art": 1.2, "cooldown": 3.0},
				],
			},
			"want_code": "handle_points_east_non_metal",
			"want_kind": "sequence_breaker",
			"expect_present": true,
		},
		{
			"name": "rule2_handle_points_east_metal_and_rolled_clean",
			"fixture": {
				"arts": [
					{"id": "the-handle-points-east", "name": "Handle Points East", "element": "metal", "tags": ["metal", "sword"], "c_art": 1.5, "cooldown": 4.0},
					{"id": "quick-draw-cut", "name": "Quick Draw Cut", "element": "metal", "tags": ["metal", "sword"], "c_art": 1.6, "cooldown": 1.5},
					{"id": "seal-slam", "name": "Seal Slam", "element": "", "tags": ["seal"], "c_art": 3.0, "cooldown": 5.0, "is_common_rolled": true},
				],
			},
			"want_code": "handle_points_east_non_metal",
			"expect_present": false,
		},
		# Rule 3: remnant-next-movement + other song art (suppressed by protect_counter effect "Unbroken Measure")
		{
			"name": "rule3_remnant_song_reset_triggers",
			"fixture": {
				"arts": [
					{"id": "remnant-next-movement", "name": "Remnant Next Movement", "tags": ["song", "hit"], "c_art": 1.4, "cooldown": 3.5},
					{"id": "jade-flute-note", "name": "Jade Flute Note", "tags": ["song", "hit"], "c_art": 1.1, "cooldown": 3.0},
				],
			},
			"want_code": "remnant_song_reset",
			"want_kind": "sequence_breaker",
			"expect_present": true,
		},
		{
			"name": "rule3_remnant_song_protected_by_unbroken_measure",
			"fixture": {
				"held_effects": ["Unbroken Measure"],
				"arts": [
					{"id": "remnant-next-movement", "name": "Remnant Next Movement", "tags": ["song", "hit"], "c_art": 1.4, "cooldown": 3.5},
					{"id": "jade-flute-note", "name": "Jade Flute Note", "tags": ["song", "hit"], "c_art": 1.1, "cooldown": 3.0},
				],
			},
			"want_code": "remnant_song_reset",
			"expect_present": false,
		},
		# Rule 4: counterweight-palm + fast (<= 2.5s) damaging non-earth/non-metal art
		{
			"name": "rule4_counterweight_fast_non_earth_metal_triggers",
			"fixture": {
				"arts": [
					{"id": "counterweight-palm", "name": "Counterweight Palm", "element": "earth", "tags": ["earth", "palm"], "c_art": 1.6, "cooldown": 4.0},
					{"id": "ember-jab", "name": "Ember Jab", "element": "fire", "tags": ["fire", "quick"], "c_art": 0.9, "cooldown": 2.0},
				],
			},
			"want_code": "counterweight_fast_break",
			"want_kind": "sequence_breaker",
			"expect_present": true,
		},
		{
			"name": "rule4_counterweight_fast_metal_and_slow_fire_clean",
			"fixture": {
				"arts": [
					{"id": "counterweight-palm", "name": "Counterweight Palm", "element": "earth", "tags": ["earth", "palm"], "c_art": 1.6, "cooldown": 4.0},
					{"id": "quick-draw-cut", "name": "Quick Draw Cut", "element": "metal", "tags": ["metal", "sword"], "c_art": 1.6, "cooldown": 1.5},
					{"id": "slow-blaze", "name": "Slow Blaze", "element": "fire", "tags": ["fire"], "c_art": 2.0, "cooldown": 3.5},
				],
			},
			"want_code": "counterweight_fast_break",
			"expect_present": false,
		},
		# Rule 5: non-rolled coin-shot poaching empower charges without coin tag
		{
			"name": "rule5_coin_shot_charge_poacher_triggers",
			"fixture": {
				"arts": [
					{"id": "coin-shot", "name": "Coin Shot", "tags": ["metal", "quick"], "c_art": 0.8, "cooldown": 1.0},
					{"id": "assay-the-ore", "name": "Assay the Ore", "tags": ["metal"], "c_art": 1.5, "cooldown": 4.0},
				],
			},
			"want_code": "coin_shot_poacher",
			"want_kind": "charge_poacher",
			"expect_present": true,
		},
		{
			"name": "rule5_coin_shot_with_coin_tag_or_rolled_clean",
			"fixture": {
				"arts": [
					{"id": "coin-shot", "name": "Coin Shot", "tags": ["metal", "quick"], "c_art": 0.8, "cooldown": 1.0, "is_common_rolled": true},
					{"id": "assay-the-ore", "name": "Assay the Ore", "tags": ["metal"], "c_art": 1.5, "cooldown": 4.0},
				],
			},
			"want_code": "coin_shot_poacher",
			"expect_present": false,
		},
		# Rule 6: Read Aloud 3-cast 6.0s window
		{
			"name": "rule6_read_aloud_window_triggers_when_min_3_casts_exceeds_6s",
			"fixture": {
				"held_effects": ["Read Aloud"],
				"arts": [
					{"id": "soul-chime", "name": "Soul Chime", "tags": ["soul"], "soul_pct": 0.12, "cooldown": 3.5},
				],
			},
			"want_code": "read_aloud_window",
			"want_kind": "clock_window",
			"expect_present": true,
		},
		{
			"name": "rule6_read_aloud_window_cleared_by_fast_soul_arts",
			"fixture": {
				"held_effects": ["Read Aloud"],
				"arts": [
					{"id": "soul-chime", "name": "Soul Chime", "tags": ["soul"], "soul_pct": 0.12, "cooldown": 2.8},
				],
			},
			"want_code": "read_aloud_window",
			"expect_present": false,
		},
		# Rule 7: a-branch-in-spring solo decay window (> 5.5s)
		{
			"name": "rule7_branch_in_spring_solo_cd_triggers",
			"fixture": {
				"arts": [
					{"id": "a-branch-in-spring", "name": "A Branch in Spring", "element": "wood", "tags": ["wood"], "c_art": 1.2, "cooldown": 6.5},
				],
			},
			"want_code": "branch_in_spring_decay",
			"want_kind": "clock_window",
			"expect_present": true,
		},
		{
			"name": "rule7_branch_in_spring_cleared_by_poison_partner",
			"fixture": {
				"arts": [
					{"id": "a-branch-in-spring", "name": "A Branch in Spring", "element": "wood", "tags": ["wood"], "c_art": 1.2, "cooldown": 6.5},
					{"id": "venom-needle", "name": "Venom Needle", "element": "wood", "tags": ["wood", "poison"], "c_art": 1.0, "cooldown": 3.0},
				],
			},
			"want_code": "branch_in_spring_decay",
			"expect_present": false,
		},
		# Rule 8: the-pot-is-finished requires both fire and water partner arts
		{
			"name": "rule8_pot_finished_missing_water_triggers",
			"fixture": {
				"arts": [
					{"id": "the-pot-is-finished", "name": "The Pot Is Finished", "tags": ["stance"], "c_art": 0.0, "cooldown": 6.0},
					{"id": "flame-slash", "name": "Flame Slash", "element": "fire", "tags": ["fire"], "c_art": 1.3, "cooldown": 3.0},
				],
			},
			"want_code": "pot_finished_window",
			"want_kind": "clock_window",
			"expect_present": true,
		},
		{
			"name": "rule8_pot_finished_with_fire_and_water_clean",
			"fixture": {
				"arts": [
					{"id": "the-pot-is-finished", "name": "The Pot Is Finished", "tags": ["stance"], "c_art": 0.0, "cooldown": 6.0},
					{"id": "flame-slash", "name": "Flame Slash", "element": "fire", "tags": ["fire"], "c_art": 1.3, "cooldown": 3.0},
					{"id": "tide-slash", "name": "Tide Slash", "element": "water", "tags": ["water"], "c_art": 1.2, "cooldown": 3.0},
				],
			},
			"want_code": "pot_finished_window",
			"expect_present": false,
		},
		# Rule 9: sole-art status decay (eff_cd > status dur + 0.5)
		{
			"name": "rule9_sole_art_cd_exceeds_decay_triggers",
			"fixture": {
				"arts": [
					{
						"id": "slow-bleed-cut",
						"name": "Slow Bleed Cut",
						"element": "metal",
						"tags": ["metal", "sword"],
						"c_art": 1.5,
						"cooldown": 5.0,
						"statuses": [{"id": "bleed", "dur": 4.0}],
					},
				],
			},
			"want_code": "sole_art_cd_exceeds_decay",
			"want_kind": "cd_exceeds_decay",
			"expect_present": true,
		},
		{
			"name": "rule9_sole_art_cleared_by_second_art",
			"fixture": {
				"arts": [
					{
						"id": "slow-bleed-cut",
						"name": "Slow Bleed Cut",
						"element": "metal",
						"tags": ["metal", "sword"],
						"c_art": 1.5,
						"cooldown": 5.0,
						"statuses": [{"id": "bleed", "dur": 4.0}],
					},
					{"id": "quick-draw-cut", "name": "Quick Draw Cut", "element": "metal", "tags": ["metal", "sword"], "c_art": 1.6, "cooldown": 1.5},
				],
			},
			"want_code": "sole_art_cd_exceeds_decay",
			"expect_present": false,
		},
	]

	for raw_case in cases:
		var tc: Dictionary = raw_case as Dictionary
		var cname: String = str(tc.name)
		var res: Dictionary = _Analyzer.analyze(tc.fixture, gd)
		var codes: PackedStringArray = _conflict_codes(res)
		var want_code: String = str(tc.want_code)
		if bool(tc.expect_present):
			assert_true(codes.has(want_code), "%s: expected detail_code '%s', got %s" % [cname, want_code, str(codes)])
			if tc.has("want_kind"):
				var found_kind: String = ""
				for raw_c in Array(res.get("clock_conflicts", [])):
					var cd: Dictionary = raw_c as Dictionary
					if str(cd.get("detail_code", "")) == want_code:
						found_kind = str(cd.get("kind", ""))
						break
				assert_eq(found_kind, str(tc.want_kind), "%s: conflict kind matches" % cname)
		else:
			assert_false(codes.has(want_code), "%s: expected '%s' NOT to fire, got %s" % [cname, want_code, str(codes)])


func test_stance_cap_and_scoped_art_speed_modifying_eff_cd() -> void:
	var gd: GameData = TestFixtures.game_data()

	# 1. stance_cap: 3 mutually coexisting stances exceed the 2-stance cap without pairwise clashes
	var cap_fixture := {
		"arts": [
			{
				"id": "stance-breath-a",
				"name": "Breath Stance",
				"tags": ["stance", "water"],
				"c_art": 0.0,
				"cooldown": 6.0,
				"states": [{"id": "st_breath", "stance_group": "breath", "coexists_with": "*"}],
			},
			{
				"id": "stance-guard-b",
				"name": "Guard Stance",
				"tags": ["stance", "earth"],
				"c_art": 0.0,
				"cooldown": 6.0,
				"states": [{"id": "st_guard", "stance_group": "guard", "coexists_with": "*"}],
			},
			{
				"id": "stance-foot-c",
				"name": "Footwork Stance",
				"tags": ["stance", "wind"],
				"c_art": 0.0,
				"cooldown": 6.0,
				"states": [{"id": "st_foot", "stance_group": "footwork", "coexists_with": "*"}],
			},
			{"id": "finisher-hit", "name": "Finisher", "tags": ["sword"], "c_art": 1.2, "cooldown": 3.0},
		],
	}
	var res_cap: Dictionary = _Analyzer.analyze(cap_fixture, gd)
	assert_eq(Array(res_cap.coexisting_stance_pairs).size(), 3, "3 mutually coexisting stances form 3 coexisting pairs")
	assert_eq(Array(res_cap.stance_clashes).size(), 1, "3 coexisting stances emit 1 stance_cap clash")
	assert_eq(str((res_cap.stance_clashes[0] as Dictionary).get("reason", "")), "stance_cap", "stance clash reason == stance_cap")

	# 2. Scoped art_speed_pct modifies eff_cd: non-matching scope keeps conflict; matching scope clears it
	var read_aloud_base := {
		"held_effects": ["Read Aloud"],
		"arts": [
			{"id": "soul-chime", "name": "Soul Chime", "tags": ["soul"], "soul_pct": 0.12, "cooldown": 3.5},
		],
		"scoped_mods": [
			{"source_kind": "notable", "source_id": "n_wrong", "source_name": "Wrong Scope", "stat": "art_speed_pct", "value": 50.0, "scope": ["fire"]},
		],
	}
	var r_wrong_scope: Dictionary = _Analyzer.analyze(read_aloud_base, gd)
	assert_true(_conflict_codes(r_wrong_scope).has("read_aloud_window"), "non-matching art_speed_pct scope leaves Read Aloud conflict active")

	var read_aloud_fast: Dictionary = read_aloud_base.duplicate(true)
	read_aloud_fast["scoped_mods"] = [
		{"source_kind": "notable", "source_id": "n_soul_spd", "source_name": "Swift Chant", "stat": "art_speed_pct", "value": 25.0, "scope": ["soul"]},
	]
	var r_soul_fast: Dictionary = _Analyzer.analyze(read_aloud_fast, gd)
	assert_false(_conflict_codes(r_soul_fast).has("read_aloud_window"), "scoped +25% soul art_speed_pct cuts 3.5s -> 2.8s (3-cast 5.6s <= 6.0s)")

	# Also verify scoped art_speed_pct clears sole_art_cd_exceeds_decay (5.0s / 1.25 = 4.0s <= 4.0 + 0.5)
	var sole_fast := {
		"arts": [
			{
				"id": "slow-bleed-cut",
				"name": "Slow Bleed Cut",
				"element": "metal",
				"tags": ["metal", "sword"],
				"c_art": 1.5,
				"cooldown": 5.0,
				"statuses": [{"id": "bleed", "dur": 4.0}],
			},
		],
		"scoped_mods": [
			{"source_kind": "item", "source_id": "it_spd", "source_name": "Swift Edge", "stat": "art_speed_pct", "value": 25.0, "scope": ["sword"]},
		],
	}
	var r_sole_fast: Dictionary = _Analyzer.analyze(sole_fast, gd)
	assert_false(_conflict_codes(r_sole_fast).has("sole_art_cd_exceeds_decay"), "scoped +25% sword art_speed_pct clears sole_art_cd_exceeds_decay")


# =============================================================================
# 2. Live Character Extraction: Named + Rolled Items, Way Arts, DaoDoMastery, StatSheet
# =============================================================================
func test_live_character_extraction_items_way_arts_mastery_and_stat_sheet() -> void:
	var base_gd: GameData = TestFixtures.game_data()

	# Patch a cloned GameData with:
	# - a Way art ("quick-draw-cut") on unlocked node 1 of Way "kiem"
	# - a DaoDoMastery effect ("Iron Covenant") on fire_offense -> fire_cluster_amp
	var dao_copy: Dictionary = base_gd.file("dao").duplicate(false)
	var ways_copy: Array = Array(dao_copy.get("ways", [])).duplicate(false)
	var patched_way: bool = false
	for i in ways_copy.size():
		var wd: Dictionary = ways_copy[i] as Dictionary
		if str(wd.get("id", "")) == "kiem":
			var uw: Dictionary = DaoWay.unpack_way(wd)
			(uw["nodes"][1] as Dictionary)["art"] = "quick-draw-cut"
			ways_copy[i] = uw
			patched_way = true
			break
	assert_true(patched_way, "located Way 'kiem' to attach Way art fixture")
	dao_copy["ways"] = ways_copy

	var mast_copy: Dictionary = base_gd.file(DaoDoMastery.DATA_FILE).duplicate(true)
	var fire_opts: Array = Array(Dictionary(Dictionary(mast_copy.get("groups", {})).get("fire_offense", {})).get("options", []))
	assert_true(fire_opts.size() >= 1, "fire_offense mastery group has options")
	var mast_opt_id: String = str((fire_opts[0] as Dictionary).get("id", ""))
	(fire_opts[0] as Dictionary)["effect"] = "Iron Covenant"

	var files_copy: Dictionary = base_gd.registry.files().duplicate(false)
	files_copy["dao"] = dao_copy
	files_copy[DaoDoMastery.DATA_FILE] = mast_copy
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))

	var db := WorldDB.new()
	var c: Character = _make_live_character("p_live_extract", {"kim": 65.0, "hoa": 50.0}, {}, 2)
	# Tree node 9000 = Keen Edge (zeroes block_rating)
	c.tree_nodes = [9000]
	c.ways_unlocked = ["kiem"]
	c.way_nodes_open = {"kiem": [0, 1]}
	c.dao_do_masteries = {"fire_offense": mast_opt_id}
	# Boon populates StatSheet block_rating & unscoped healing_pct (>= 10% with 0 heal arts -> dead_healing)
	c.quest_boons = [{
		"quest_id": "test_sheet_boon",
		"title": "StatSheet Preflight Test Boon",
		"mods": [
			{"stat": "block_rating", "value": 42.0},
			{"stat": "healing_pct", "value": 16.0},
		],
	}]

	# Equip 1 named item ("blade-horn-string-bow" -> art "pinning-arrow" + bow/physical scoped mods)
	# and 1 rolled weapon (base "an" -> common_art "seal-slam" + active "seal" & inactive "fan" affixes).
	var named_id: String = "it_named_bow"
	db.put("items", {
		"id": named_id,
		"owner_id": c.id,
		"kind": "weapon",
		"slot": "weapon",
		"name": "Horn-String Watch Bow",
		"named": "blade-horn-string-bow",
	})
	var rolled_id: String = "it_rolled_seal"
	db.put("items", {
		"id": rolled_id,
		"owner_id": c.id,
		"kind": "weapon",
		"slot": "extra",
		"name": "Carved Jade Seal",
		"base": "an",
		"affixes": [
			{"stat": "attack_pct", "value": 12.0, "scope": ["seal"]},
			{"stat": "attack_pct", "value": 9.0, "scope": ["fan"]},
		],
	})
	c.equipped = [named_id, rolled_id]
	db.put("people", c.to_dict())

	var sh: StatSheet = StatSheet.build(c, gd, db, TestFixtures.tree())
	var res: Dictionary = _Analyzer.analyze(c, gd, db, sh)

	var active: PackedStringArray = res.active_art_ids
	assert_true(active.has("pinning-arrow"), "named item art 'pinning-arrow' extracted")
	assert_true(active.has("seal-slam"), "rolled weapon common_art 'seal-slam' extracted")
	assert_true(active.has("quick-draw-cut"), "Way art 'quick-draw-cut' extracted")

	var ovs: Dictionary = res.stat_overrides
	assert_true(ovs.has("block_rating"), "tree node Keen Edge override extracted")
	assert_true(float(ovs.block_rating.before) >= 42.0, "StatSheet pre-override block_rating surfaced (>= 42)")
	assert_true(ovs.has("crit_chance"), "DaoDoMastery Iron Covenant effect extracted into stat_overrides")
	assert_eq(str(ovs.crit_chance.source_name), "Iron Covenant", "DaoDoMastery override source_name == Iron Covenant")

	var im: Dictionary = res.item_matches
	assert_dict_has(im, named_id, "named item tracked in item_matches")
	assert_false(bool((im[named_id] as Dictionary).inactive), "named bow scoped mods match pinning-arrow")
	assert_dict_has(im, rolled_id, "rolled item tracked in item_matches")
	assert_true(int((im[rolled_id] as Dictionary).matched_art_count) >= 1, "rolled seal affix matches seal-slam")

	var saw_inactive_fan: bool = false
	for raw_sm in Array(res.scoped_matches):
		var sm: Dictionary = raw_sm as Dictionary
		if str(sm.get("source_id", "")) == rolled_id and Array(sm.get("scope", [])).has("fan"):
			saw_inactive_fan = bool(sm.get("inactive", false))
	assert_true(saw_inactive_fan, "unmatched 'fan' affix on rolled item flagged inactive in scoped_matches")

	assert_true(bool(res.dead_healing.detected), "StatSheet healing_pct >= 10% with 0 heal arts flags dead_healing")
	assert_eq(c.equipped.size(), 2, "analyzer never mutates c.equipped")
	assert_eq(c.dao_do_masteries.get("fire_offense", ""), mast_opt_id, "analyzer never mutates c.dao_do_masteries")


# =============================================================================
# 3. Direct FighterCompiler Parity: art_tag_grant + only_tag, root_has, root_lacks, adapted_copy
# =============================================================================
func test_compiler_parity_art_tag_grant_before_only_tag() -> void:
	var gd: GameData = TestFixtures.mutable_game_data({
		"combat_effects": {
			"effects": {
				"Test Wind Only": {"only_tag": "wind"},
			},
		},
	})
	var db := WorldDB.new()
	var c: Character = _make_live_character("p_parity_atg", {"kim": 65.0}, {}, 2)
	c.techniques["t_wind_blade"] = {
		"layer": 3,
		"mastery": 0.0,
		"def": {
			"tech_id": "t_wind_blade",
			"name": "Gale-Edge Sword Canon",
			"tier": 1,
			"tech_kind": "main",
			"names": ["kim"],
			"layers": 9,
			"bonuses": [],
			"abilities": [
				{"ability_id": "quick-draw-cut", "unlock_layer": 1},
				{"ability_id": "through-the-mountain", "unlock_layer": 1},
				{"ability_id": "ask", "unlock_layer": 1},
			],
			"effects": [
				{"name": "Gale-Edge Sword Heart", "unlock_layer": 1},
				{"name": "Test Wind Only", "unlock_layer": 1},
			],
			"passives": [
				{"key": "attack_pct", "value": 15.0, "scope": ["phong"]},
			],
		},
	}
	c.main_tech = "t_wind_blade"
	db.put("people", c.to_dict())

	var sh: StatSheet = StatSheet.build(c, gd, db, TestFixtures.tree())
	var errs: Array = []
	var profile: FighterProfile = FighterCompiler.compile(c, gd, db, sh, [], errs)
	assert_true(profile != null and errs.is_empty(), "FighterCompiler.compile ok: %s" % "; ".join(errs))

	var pf: Dictionary = _Analyzer.analyze(c, gd, db, sh)
	var want_active := PackedStringArray(["quick-draw-cut", "through-the-mountain"])
	assert_eq(_compiled_art_ids(profile), want_active, "FighterCompiler keeps 2 Metal arts granted 'wind'")
	assert_eq(_sorted_ids(pf.active_art_ids), _compiled_art_ids(profile), "BuildPreflightAnalyzer active_art_ids matches FighterCompiler")
	assert_eq(_sorted_ids(pf.stripped_art_ids), PackedStringArray(["ask"]), "only non-Metal 'ask' is stripped")

	# Scoped Wind ("phong") passive matches the 2 Metal arts granted Wind by art_tag_grant!
	var wind_matched: int = -1
	for raw_sm in Array(pf.scoped_matches):
		var sm: Dictionary = raw_sm as Dictionary
		if str(sm.get("source_id", "")) == "t_wind_blade" and Array(sm.get("scope", [])).has("phong"):
			wind_matched = int(sm.get("matched_art_count", -1))
	assert_eq(wind_matched, 2, "phong-scoped passive matches both Metal arts after art_tag_grant")

	# Removing Gale-Edge Sword Heart strips all 3 arts in BOTH FighterCompiler and BuildPreflightAnalyzer!
	(c.techniques["t_wind_blade"]["def"] as Dictionary)["effects"] = [{"name": "Test Wind Only", "unlock_layer": 1}]
	var errs_off: Array = []
	var profile_off: FighterProfile = FighterCompiler.compile(c, gd, db, sh, [], errs_off)
	assert_true(profile_off != null and errs_off.is_empty(), "FighterCompiler.compile (no grant) ok")
	var pf_off: Dictionary = _Analyzer.analyze(c, gd, db, sh)
	assert_eq(_compiled_art_ids(profile_off), PackedStringArray([]), "FighterCompiler strips all 3 arts without art_tag_grant")
	assert_eq(_sorted_ids(pf_off.active_art_ids), _compiled_art_ids(profile_off), "BuildPreflightAnalyzer matches FighterCompiler without grant")
	assert_eq(pf_off.stripped_art_ids.size(), 3, "all 3 arts reported stripped without grant")


func test_compiler_parity_root_has_root_lacks_and_adapted_copy() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()

	# (a) kim=65, loi=0 -> root_has(thunder) locks the-chain-carries-it-down; root_lacks(thunder) allows bronze-answers
	var c_no_th: Character = _make_live_character("p_parity_no_th", {"kim": 65.0}, {"loi": 0.0}, 2)
	c_no_th.techniques["t_metal_mix"] = {
		"layer": 3,
		"mastery": 0.0,
		"def": {
			"tech_id": "t_metal_mix",
			"name": "Bronze & Chain Scripture",
			"tier": 1,
			"tech_kind": "main",
			"names": ["kim"],
			"layers": 9,
			"bonuses": [],
			"abilities": [
				{"ability_id": "the-chain-carries-it-down", "unlock_layer": 1},
				{"ability_id": "bronze-answers", "unlock_layer": 1},
				{"ability_id": "quick-draw-cut", "unlock_layer": 1},
			],
		},
	}
	c_no_th.main_tech = "t_metal_mix"
	db.put("people", c_no_th.to_dict())

	var sh_no_th: StatSheet = StatSheet.build(c_no_th, gd, db, TestFixtures.tree())
	var errs_a: Array = []
	var prof_a: FighterProfile = FighterCompiler.compile(c_no_th, gd, db, sh_no_th, [], errs_a)
	assert_true(prof_a != null and errs_a.is_empty(), "(a) FighterCompiler.compile ok")
	var pf_a: Dictionary = _Analyzer.analyze(c_no_th, gd, db, sh_no_th)
	assert_eq(
		_sorted_ids(pf_a.active_art_ids),
		_compiled_art_ids(prof_a),
		"(a) active_art_ids matches FighterCompiler when loi=0"
	)
	assert_eq(_compiled_art_ids(prof_a), PackedStringArray(["bronze-answers", "quick-draw-cut"]), "(a) keeps bronze-answers + quick-draw-cut")
	assert_eq(Array(pf_a.root_locked_arts).size(), 1, "(a) exact 1 root_locked art")
	assert_eq(str((pf_a.root_locked_arts[0] as Dictionary).art_id), "the-chain-carries-it-down", "(a) root_has locks thunder art")
	assert_eq(str((pf_a.root_locked_arts[0] as Dictionary).get("gate", "")), "root_has", "(a) gate == root_has")

	# (b) kim=65, loi=25 -> root_has(thunder) unlocks the-chain-carries-it-down; root_lacks(thunder) locks bronze-answers!
	var c_has_th: Character = _make_live_character("p_parity_has_th", {"kim": 65.0}, {"loi": 25.0}, 2)
	c_has_th.techniques["t_metal_mix"] = (c_no_th.techniques["t_metal_mix"] as Dictionary).duplicate(true)
	c_has_th.main_tech = "t_metal_mix"
	db.put("people", c_has_th.to_dict())

	var sh_has_th: StatSheet = StatSheet.build(c_has_th, gd, db, TestFixtures.tree())
	var errs_b: Array = []
	var prof_b: FighterProfile = FighterCompiler.compile(c_has_th, gd, db, sh_has_th, [], errs_b)
	assert_true(prof_b != null and errs_b.is_empty(), "(b) FighterCompiler.compile ok")
	var pf_b: Dictionary = _Analyzer.analyze(c_has_th, gd, db, sh_has_th)
	assert_eq(
		_sorted_ids(pf_b.active_art_ids),
		_compiled_art_ids(prof_b),
		"(b) active_art_ids matches FighterCompiler when loi=25"
	)
	assert_eq(_compiled_art_ids(prof_b), PackedStringArray(["quick-draw-cut", "the-chain-carries-it-down"]), "(b) drops bronze-answers on root_lacks")
	assert_eq(Array(pf_b.root_locked_arts).size(), 1, "(b) exact 1 root_locked art for root_lacks")
	var lock_b: Dictionary = pf_b.root_locked_arts[0] as Dictionary
	assert_eq(str(lock_b.art_id), "bronze-answers", "(b) root_lacks locks bronze-answers")
	assert_eq(str(lock_b.get("gate", "")), "root_lacks", "(b) gate == root_lacks")
	assert_eq(str(lock_b.elem_key), "loi", "(b) elem_key == loi")
	assert_eq(int(lock_b.required), 0, "(b) root_lacks required == 0")
	assert_near(float(lock_b.current), 25.0, 1e-4, "(b) root_lacks current == 25.0")

	# (c) adapted_copy bypasses BOTH root_has (no loi) and root_lacks (loi=25) in BOTH FighterCompiler and Analyzer
	var c_adapt_has: Character = _make_live_character("p_parity_adapt_has", {"kim": 65.0}, {}, 2)
	c_adapt_has.techniques["t_adapt_has"] = {
		"layer": 3,
		"mastery": 0.0,
		"adapted_copy": true,
		"def": {
			"tech_id": "t_adapt_has",
			"name": "Adapted Thunder Scripture",
			"tier": 1,
			"tech_kind": "main",
			"names": ["loi"],
			"layers": 9,
			"bonuses": [],
			"adapted_copy": true,
			"abilities": [
				{"ability_id": "the-chain-carries-it-down", "unlock_layer": 1},
			],
		},
	}
	c_adapt_has.main_tech = "t_adapt_has"
	db.put("people", c_adapt_has.to_dict())
	var sh_ah: StatSheet = StatSheet.build(c_adapt_has, gd, db, TestFixtures.tree())
	var prof_ah: FighterProfile = FighterCompiler.compile(c_adapt_has, gd, db, sh_ah)
	var pf_ah: Dictionary = _Analyzer.analyze(c_adapt_has, gd, db, sh_ah)
	assert_eq(_sorted_ids(pf_ah.active_art_ids), _compiled_art_ids(prof_ah), "(c1) adapted_copy root_has parity")
	assert_true(pf_ah.active_art_ids.has("the-chain-carries-it-down"), "(c1) adapted thunder art active")
	assert_true(pf_ah.adapted_art_ids.has("the-chain-carries-it-down"), "(c1) recorded in adapted_art_ids")
	assert_eq(Array(pf_ah.root_locked_arts).size(), 0, "(c1) zero root_locked_arts")

	var c_adapt_lacks: Character = _make_live_character("p_parity_adapt_lacks", {"kim": 65.0}, {"loi": 25.0}, 2)
	c_adapt_lacks.techniques["t_adapt_lacks"] = {
		"layer": 3,
		"mastery": 0.0,
		"adapted_copy": true,
		"def": {
			"tech_id": "t_adapt_lacks",
			"name": "Adapted Bronze Scripture",
			"tier": 1,
			"tech_kind": "main",
			"names": ["tho"],
			"layers": 9,
			"bonuses": [],
			"adapted_copy": true,
			"abilities": [
				{"ability_id": "bronze-answers", "unlock_layer": 1},
			],
		},
	}
	c_adapt_lacks.main_tech = "t_adapt_lacks"
	db.put("people", c_adapt_lacks.to_dict())
	var sh_al: StatSheet = StatSheet.build(c_adapt_lacks, gd, db, TestFixtures.tree())
	var prof_al: FighterProfile = FighterCompiler.compile(c_adapt_lacks, gd, db, sh_al)
	var pf_al: Dictionary = _Analyzer.analyze(c_adapt_lacks, gd, db, sh_al)
	assert_eq(_sorted_ids(pf_al.active_art_ids), _compiled_art_ids(prof_al), "(c2) adapted_copy root_lacks parity")
	assert_true(pf_al.active_art_ids.has("bronze-answers"), "(c2) adapted bronze-answers active despite loi=25")
	assert_true(pf_al.adapted_art_ids.has("bronze-answers"), "(c2) recorded in adapted_art_ids")
	assert_eq(Array(pf_al.root_locked_arts).size(), 0, "(c2) zero root_locked_arts")

	# (d) String-form requires.root_lacks & five-element Vietnamese root key resolution
	var str_lack_fixture := {
		"roots": {"hoa": 40.0, "kim": 50.0},
		"arts": [
			{"id": "frost-oath", "name": "Frost Oath", "tags": ["water"], "c_art": 1.2, "cooldown": 3.0, "requires": {"root_lacks": "fire"}},
			{"id": "metal-cut", "name": "Metal Cut", "tags": ["metal"], "c_art": 1.0, "cooldown": 2.5, "requires": {"root_has": "metal"}},
		],
	}
	var pf_d: Dictionary = _Analyzer.analyze(str_lack_fixture, gd)
	assert_eq(_sorted_ids(pf_d.active_art_ids), PackedStringArray(["metal-cut"]), "(d) string root_has/root_lacks resolved against hoa/kim")
	assert_eq(Array(pf_d.root_locked_arts).size(), 1, "(d) frost-oath locked by string root_lacks:'fire'")
	assert_eq(str((pf_d.root_locked_arts[0] as Dictionary).elem_key), "hoa", "(d) fire resolves to Vietnamese key 'hoa'")
