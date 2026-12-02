extends DaoTestSuite
## Parity tests verifying StatSheet.build_numeric() + CombatPower.compute_total() / compute_total_with_profile(),
## NpcTraits.add_mods_numeric(), EquipSlots.assign_numeric(), and CongPhap.add_bonus_mods_numeric()
## match the full StatSheet.build() + CombatPower.compute() / EquipSlots.assign() paths to <= 1e-9
## across 250+ real world NPCs and all M1/M2 edge cases.

const PARITY_EPS := 1e-9
const CHECKED_STATS := [
	"attack_pct", "defense_pct", "khi_huyet_pct", "linh_luc_pct", "than_thuc_pct",
	"artifact_power_pct", "artifact_slots", "single_artifact", "companion_power_pct",
	"cultivation_speed_pct", "can_cot", "ngo_tinh", "than_hon", "khi_van", "mi_luc",
	"travel_speed_pct", "bonus_slots",
]


func _assert_full_parity(c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree, label: String) -> void:
	var sh_full: StatSheet = StatSheet.build(c, gd, db, tree)
	var sh_num: StatSheet = StatSheet.build_numeric(c, gd, db, tree)

	for st in CHECKED_STATS:
		assert_near(sh_num.total(st), sh_full.total(st), PARITY_EPS, "%s stat %s" % [label, st])
	assert_near(
		sh_num.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM),
		sh_full.total_except_kind("than_thuc_pct", StatSheet.KIND_ITEM),
		PARITY_EPS,
		"%s total_except_kind(than_thuc_pct, KIND_ITEM)" % label
	)

	var a_full: Dictionary = EquipSlots.assign(c, gd, db, sh_full)
	var a_num: Dictionary = EquipSlots.assign_numeric(c, gd, db, sh_num)
	assert_eq(a_num.slot_of, a_full.slot_of, "%s equip slot_of" % label)
	assert_eq(a_num.base, a_full.base, "%s equip base" % label)
	assert_eq(a_num.extra, a_full.extra, "%s equip extra" % label)
	assert_eq(a_num.unslotted, a_full.unslotted, "%s equip unslotted" % label)
	assert_eq(int(a_num.limit), int(a_full.limit), "%s equip limit" % label)

	var full_p: Dictionary = CombatPower.compute(c, gd, db, sh_full)
	var expected: float = float(full_p.total)
	var num_total: float = CombatPower.compute_total(c, gd, db, sh_num)
	assert_near(num_total, expected, PARITY_EPS, "%s compute_total" % label)

	var prof_res: Dictionary = CombatPower.compute_total_with_profile(c, gd, db, sh_num)
	assert_near(float(prof_res.total), expected, PARITY_EPS, "%s compute_total_with_profile" % label)
	var prof: Dictionary = prof_res.profile
	if not prof.is_empty():
		var eval_v: float = CombatPower.eval_profile(prof, c.realm_index, c.stage, c.vitality, c.is_beast, gd)
		assert_near(eval_v, expected, PARITY_EPS, "%s eval_profile" % label)


func test_world_seed7_250_plus_real_npcs_numeric_parity() -> void:
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var db: WorldDB = TestFixtures.cached_world(7, gd)
	var people: Array = db.all("people")
	var checked: int = 0
	var max_diff: float = 0.0
	for p in people:
		if not bool(p.get("alive", true)) or bool(p.get("is_player", false)):
			continue
		var c: Character = Character.from_dict(p)
		var sh_full: StatSheet = StatSheet.build(c, gd, db, tree)
		var sh_num: StatSheet = StatSheet.build_numeric(c, gd, db, tree)
		var full_p: float = float(CombatPower.compute(c, gd, db, sh_full).total)
		var num_p: float = CombatPower.compute_total(c, gd, db, sh_num)
		var prof_res: Dictionary = CombatPower.compute_total_with_profile(c, gd, db, sh_num)
		var diff: float = absf(num_p - full_p)
		var diff_prof: float = absf(float(prof_res.total) - full_p)
		if diff > max_diff:
			max_diff = diff
		if diff_prof > max_diff:
			max_diff = diff_prof
		assert_near(num_p, full_p, PARITY_EPS, "NPC %s compute_total parity" % c.id)
		assert_near(float(prof_res.total), full_p, PARITY_EPS, "NPC %s compute_total_with_profile parity" % c.id)
		if checked < 60:
			_assert_full_parity(c, gd, db, tree, "NPC %s" % c.id)
		checked += 1
		if checked >= 300:
			break
	assert_true(checked >= 250, "verified at least 250 real world NPCs (got %d)" % checked)
	assert_true(max_diff <= PARITY_EPS, "max power diff <= 1e-9 (got %s)" % str(max_diff))


func test_edge_waning_traits_and_own_top_element_parity() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var tree: DaoDoTree = TestFixtures.tree()

	# Character with all 10 trait kinds including waning_years + pure_root_devotee (own_top_element) + talent tiers.
	var c := TestFixtures.character({"hoa": 82.0, "kim": 65.0, "moc": 70.0}, 55, 2, 2)
	c.npc_traits = {
		"personality": ["brave", "greedy", "content"],
		"calling": "strategist",
		"fate": [],
		"gained": [],
		"upbringing": "sect_orphan",
		"talent": [{"id": "quick_minded", "tier": 3}, {"id": "sturdy_frame", "tier": 2}],
		"path": ["pure_root_devotee", "sword_heart"],
		"lifestyle": "hunter",
		"health": ["waning_years"],
		"coping": {},
	}
	_assert_full_parity(c, gd, db, tree, "waning+own_top_element")

	# Verify build_combat resolves own_top_element ("hoa") identically to StatSheet.build().
	var sh_full := StatSheet.build(c, gd, db, tree)
	var sh_cbt := StatSheet.build_combat(c, gd, db, tree)
	var full_hoa: float = 0.0
	for ln in sh_full.scoped_lines():
		if str(ln.stat) == "attack_pct" and Array(ln.scope) == ["hoa"]:
			full_hoa += float(ln.value)
	var cbt_hoa: float = 0.0
	for ln in sh_cbt.scoped_lines():
		if str(ln.stat) == "attack_pct" and Array(ln.scope) == ["hoa"]:
			cbt_hoa += float(ln.value)
	assert_near(cbt_hoa, full_hoa, PARITY_EPS, "own_top_element resolves to hoa in build_combat")
	assert_true(cbt_hoa > 0.0, "pure_root_devotee contributes positive scoped attack_pct [hoa]")

	# Pure innate Wind root (no base elements): own_top_element row omitted in both build() and build_combat().
	var c_wind := TestFixtures.character({}, 50, 1, 0)
	c_wind.linh_can.variants["phong"] = 80.0
	c_wind.npc_traits = {"path": ["pure_root_devotee"]}
	var sh_wf := StatSheet.build(c_wind, gd, db, null)
	var sh_wc := StatSheet.build_combat(c_wind, gd, db, null)
	assert_eq(sh_wc.scoped_lines(), [], "pure Wind omits own_top_element scoped row in build_combat")
	assert_eq(sh_wf.scoped_lines(), [], "pure Wind omits own_top_element scoped row in build")
	_assert_full_parity(c_wind, gd, db, null, "pure_wind_own_top_element")


func test_edge_natal_single_artifact_sets_and_equip_slots_all_realms() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var tree: DaoDoTree = TestFixtures.tree()

	# Realm & stage sweep for EquipSlots.assign_numeric vs assign + than_thuc parity.
	for r_idx in range(5):
		for stg in range(4):
			var c_rs := TestFixtures.character({"hoa": 60.0}, 79, r_idx, stg)
			c_rs.capabilities = [2]
			var ring_id: String = db.add("items", {
				"kind": "artifact", "name": "Ring %d_%d" % [r_idx, stg], "base": "nhan",
				"element": "hoa", "attack": 5.0, "defense": 10.0,
				"affixes": [{"stat": "than_thuc_pct", "value": 120.0}], "owner_id": c_rs.id, "value": 10,
			})
			var bell_id: String = db.add("items", {
				"kind": "artifact", "name": "Bell %d_%d" % [r_idx, stg], "base": "chuong",
				"element": "hoa", "attack": 15.0, "defense": 25.0,
				"affixes": [{"stat": "than_thuc_pct", "value": 500.0}], "owner_id": c_rs.id, "value": 10,
			})
			c_rs.equipped = [ring_id, bell_id]
			_assert_full_parity(c_rs, gd, db, null, "realm_%d_stage_%d" % [r_idx, stg])

	# Natal active + paused + single_artifact + Capability #1/#2/#3/#4/#17/#25 + pinned slots + custom roles + named set.
	var c := TestFixtures.character({"hoa": 75.0, "kim": 60.0}, 65, 2, 2)
	c.id = "npc_edge_natal"
	c.vitality = 0.25
	c.tam_ma = 70.0
	c.capabilities = [1, 2, 3, 4, 17, 25]

	var sw1: String = db.add("items", {
		"kind": "artifact", "name": "Sword A", "base": "phi_kiem", "element": "hoa",
		"attack": 80.0, "defense": 10.0,
		"affixes": [
			{"stat": "artifact_attack_pct", "value": 20.0},
			{"stat": "element_affinity_pct", "value": 15.0},
			{"stat": "than_thuc_pct", "value": 40.0},
		],
		"owner_id": c.id, "value": 500,
	})
	var sw2: String = db.add("items", {
		"kind": "artifact", "name": "Sword B", "base": "phi_kiem", "element": "kim",
		"attack": 70.0, "defense": 15.0,
		"affixes": [{"stat": "artifact_defense_pct", "value": 18.0}],
		"owner_id": c.id, "value": 500,
	})
	var natal_bell: String = db.add("items", {
		"kind": "artifact", "name": "Natal Bell", "base": "chuong", "element": "hoa",
		"attack": 60.0, "defense": 90.0,
		"affixes": [{"stat": "artifact_attack_pct", "value": 25.0}],
		"owner_id": c.id, "value": 900,
	})
	var set_p1: String = db.add("items", {
		"kind": "artifact", "named": "bt-ice-knot-needle", "name": "Ice-Knot Needle",
		"base": "cham", "element": "", "attack": 50.0, "defense": 5.0,
		"affixes": [], "modifiers": [{"key": "attack_pct", "value": 6.0, "scope": []}],
		"owner_id": c.id, "value": 1000,
	})
	var set_p2: String = db.add("items", {
		"kind": "artifact", "named": "bt-black-backed-mirror", "name": "Black-Backed Mirror",
		"base": "kinh", "element": "", "attack": 20.0, "defense": 45.0,
		"roles": ["necklace"],
		"affixes": [], "modifiers": [{"key": "defense_pct", "value": 8.0, "scope": []}],
		"owner_id": c.id, "value": 1000,
	})
	c.equipped = [sw1, sw2, set_p1, set_p2, natal_bell]
	c.equip_slots = {sw2: "weapon", set_p2: "necklace"}
	c.natal_item_id = natal_bell
	c.natal_paused = false
	c.natal_seasons = 40
	c.natal_base_seasons = 20
	c.natal_anchor_season = 0

	_assert_full_parity(c, gd, db, tree, "natal_active_sets_caps_pins")

	# Paused natal artifact.
	c.natal_paused = true
	_assert_full_parity(c, gd, db, tree, "natal_paused")

	# Active natal with single_artifact flag on sheet.
	c.natal_paused = false
	var sh_f_s := StatSheet.build(c, gd, db, tree)
	var sh_n_s := StatSheet.build_numeric(c, gd, db, tree)
	sh_f_s.add_mod("Test Keystone", "single_artifact", 1.0)
	sh_n_s.add_mod_num("single_artifact", 1.0)
	assert_eq(EquipSlots.assign_numeric(c, gd, db, sh_n_s), EquipSlots.assign(c, gd, db, sh_f_s), "single_artifact assign parity")
	assert_near(
		CombatPower.compute_total(c, gd, db, sh_n_s),
		float(CombatPower.compute(c, gd, db, sh_f_s).total),
		PARITY_EPS,
		"single_artifact + natal compute_total parity"
	)

	# Edge case: than_thuc_pct <= -100% (on_sheet <= 0.0 -> slot_than_thuc == 0.0).
	var sh_f_neg := StatSheet.build(c, gd, db, null)
	var sh_n_neg := StatSheet.build_numeric(c, gd, db, null)
	sh_f_neg.add_mod("Curse", "than_thuc_pct", -250.0)
	sh_n_neg.add_mod_num("than_thuc_pct", -250.0)
	assert_eq(
		EquipSlots.assign_numeric(c, gd, db, sh_n_neg),
		EquipSlots.assign(c, gd, db, sh_f_neg),
		"negative than_thuc_pct (on_sheet <= 0) parity"
	)


func test_edge_beasts_insect_colonies_cong_phap_and_side_trees_parity() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var tree: DaoDoTree = TestFixtures.tree()

	var c := TestFixtures.character({"kim": 78.0, "thuy": 64.0, "hoa": 52.0}, 58, 2, 1)
	c.id = "npc_edge_comp_st"
	c.location_id = "pl_test"
	c.tree_points = 12

	# Main + second main + secret (harmony) + body techniques.
	c.capabilities = [int(gd.cong_phap_file().second_main_capability)]
	c.techniques["main_kim"] = {
		"def": {
			"tech_id": "main_kim", "name": "Canh Kim Chủ Quyết", "tier": 2, "tech_kind": "main",
			"names": ["kim"], "layers": 12,
			"bonuses": [{"stat": "attack_pct", "value": 8.0}, {"stat": "than_thuc_pct", "value": 5.0}],
			"abilities": [], "origin": "authored",
		},
		"layer": 7, "mastery": 0.0, "seal_seasons": 0,
	}
	c.techniques["sec_thuy"] = {
		"def": {
			"tech_id": "sec_thuy", "name": "Thủy Sinh Pháp", "tier": 1, "tech_kind": "main",
			"names": ["thuy"], "layers": 9,
			"bonuses": [{"stat": "linh_luc_pct", "value": 6.0}],
			"abilities": [], "origin": "authored",
		},
		"layer": 5, "mastery": 0.0, "seal_seasons": 0,
	}
	c.techniques["aux_secret_gen"] = {
		"def": {
			"tech_id": "aux_secret_gen", "name": "Bí Pháp Thủy", "tier": 1, "tech_kind": "secret",
			"names": ["thuy"], "layers": 9,
			"bonuses": [{"stat": "defense_pct", "value": 7.5}],
			"abilities": [], "origin": "authored",
		},
		"layer": 6, "mastery": 0.0, "seal_seasons": 0,
	}
	c.techniques["aux_secret_over"] = {
		"def": {
			"tech_id": "aux_secret_over", "name": "Bí Pháp Hỏa", "tier": 1, "tech_kind": "secret",
			"names": ["hoa"], "layers": 9,
			"bonuses": [{"stat": "attack_pct", "value": 5.0}],
			"abilities": [], "origin": "authored",
		},
		"layer": 4, "mastery": 0.0, "seal_seasons": 0,
	}
	c.techniques["aux_body"] = {
		"def": {
			"tech_id": "aux_body", "name": "Kim Cương Thể", "tier": 2, "tech_kind": "body",
			"names": [], "layers": 12,
			"bonuses": [{"stat": "khi_huyet_pct", "value": 12.0}],
			"abilities": [], "origin": "authored",
		},
		"layer": 8, "mastery": 0.0, "seal_seasons": 0,
	}
	c.main_tech = "main_kim"
	c.second_tech = "sec_thuy"
	c.aux_tech = ["aux_secret_gen", "aux_secret_over", "aux_body"]

	# Tree-bearing named sword + Side-Tree allocations on both tech and item side-trees.
	var item_id: String = db.add("items", {
		"kind": "artifact", "named": "blade-rain-calling-sword", "name": "Rain-Calling Flying Sword",
		"base": "phi_kiem", "family": "blade", "element": "kim", "grade": 3, "rarity": 4,
		"value": 1200, "attack": 44.0, "defense": 8.0, "owner_id": c.id, "affixes": [],
	})
	c.equipped.append(item_id)
	var st_list: Array = SideTree.trees_for(c, gd, db)
	for td in st_list:
		var t_id: String = str((td as Dictionary).tree_id)
		var nodes: Array = Array((td as Dictionary).nodes)
		if not nodes.is_empty():
			var root_nid: String = str((nodes[0] as Dictionary).id)
			SideTree.apply_allocations(c, gd, db, t_id, [root_nid])

	# Active combat spirit beast + mount + insect colony.
	var bid: String = db.add("people", {
		"name": "Lôi Ưng", "alive": true, "is_beast": true, "owner_id": c.id,
		"location_id": c.location_id, "realm_index": 2, "stage": 1, "loyalty": 90,
		"family_id": "wind_roc", "tags": ["companion", "mount"],
		"combat": {"strikes": "kim", "power_share": 0.35},
		"root": {"elements": {"kim": 65.0}, "variants": {}},
		"active_in_combat": true,
	})
	c.beasts.append(bid)
	c.insect_colonies.append({
		"id": "col_parity_1", "species_id": "bich_doc", "tier": 1, "count": 40,
		"mode": "maintain", "deploy_count": 40, "breed_target": 0, "diet_credit": 0.0,
		"stone_substitute": false, "sovereign": false, "evolve_insight_pp": 0.0,
		"dormant_seasons": 0, "prepaid_feed_lt": 0, "hatched_this_season": false,
		"evolved_this_season": false, "heirloom_locked": false,
	})

	_assert_full_parity(c, gd, db, tree, "beasts+colonies+cong_phap+side_trees")
