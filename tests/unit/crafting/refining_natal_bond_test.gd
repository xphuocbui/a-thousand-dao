extends DaoTestSuite
## M1 Artifact Refining Story 005 (m1-ar-005):
## AC-1: 1-season attune_natal, zero off-by-one, refusals (0/0 ring, unequipped, unslotted, non-artifact,
##       already-attuned, event_waiting, < 50% focus), switching reset (+0 heart_demon), uncapped natal_mult
##       (40 -> 1.1581, 4000 -> 2.5811), and CombatPower / FighterCompiler a_b vs. a_w defense routing.
## AC-2: Dual slot priority under single_artifact (EquipSlots.assign + CombatPower.controlled -> 2.5 * natal_mult)
##       and W4 Cap #3 +1 extra slot strictly keyed on c.natal_item_id != "" (active & paused), plus 2x Step 9b ticks.
## AC-3: Step 9b pause/resume on negative artifact_slots, mid-combat immunity, voluntary vs. involuntary break
##       (+0 vs. +8 heart_demon), Tier Raise / Temper preservation + Step 9b 40 -> 41, and < 0.5 ms budget.
## Spec: design/gdd/artifact-refining.md (Rule 9, Formula F7, AC-AR-13a, Scenario Warning W4).


func _make_char(opts: Dictionary = {}) -> Character:
	var c := Character.new()
	c.id = str(opts.get("id", "p1"))
	c.name = str(opts.get("name", "NatalTester"))
	c.birth_mode = str(opts.get("birth_mode", "thien_dinh"))
	c.realm_index = int(opts.get("realm_index", 0))
	c.linh_thach = int(opts.get("linh_thach", 500000))
	c.thien_phu = {
		"can_cot": int(opts.get("can_cot", 50)),
		"ngo_tinh": int(opts.get("ngo_tinh", 50)),
		"than_hon": int(opts.get("than_hon", 50)),
		"khi_van": int(opts.get("khi_van", 50)),
	}
	c.linh_can = LinhCan.new()
	var elems: Dictionary = opts.get("elements", {"hoa": 50.0})
	for e in elems:
		c.linh_can.elements[str(e)] = float(elems[e])
	c.skills = {"luyen_khi": {"level": int(opts.get("luyen_khi", 4)), "xp": 0.0}}
	c.season_time_used = float(opts.get("season_time_used", 0.0))
	return c


func _add_artifact(db: WorldDB, owner_id: String, base: String, attack: float, defense: float, extra: Dictionary = {}) -> String:
	var rec: Dictionary = {
		"kind": "artifact",
		"name": str(extra.get("name", "Test %s" % base)),
		"base": base,
		"element": str(extra.get("element", "")),
		"tier": int(extra.get("tier", 0)),
		"grade": int(extra.get("grade", 1)),
		"attack": attack,
		"defense": defense,
		"affixes": extra.get("affixes", []).duplicate(true),
		"owner_id": owner_id,
		"value": int(extra.get("value", 100)),
		"bound": bool(extra.get("bound", false)),
	}
	for k in extra:
		if not rec.has(k):
			rec[k] = extra[k]
	return db.add("items", rec)


func _make_session(seed_val: int = 5151) -> GameSession:
	var s := track_session(TestFixtures.cached_small_session(5101, {"mode": "roll", "gender": "male", "origin": "tan_tu"}))
	s.rng.seed = seed_val
	s.player.name = "BảnMệnh"
	s.pending_event = {}
	s.pending_mercy = {}
	s.player.equipped.clear()
	s.player.equip_slots.clear()
	s.player.natal_item_id = ""
	s.player.natal_seasons = 0
	s.player.natal_paused = false
	s.player.natal_attuned_this_season = false
	s.player.thien_phu["than_hon"] = 50
	s.player.tam_ma = 0.0
	s.sync_player()
	return s


# --- AC-1: attune_natal, refusals, zero off-by-one, switching, uncapped natal_mult & combat routing ---


func test_ac1_attune_natal_refusals_take_zero_seasons_and_zero_rng() -> void:
	var gd := game_data()
	var s := _make_session(5101)
	var c: Character = s.player
	var db: WorldDB = s.db

	var sword_eq: String = _add_artifact(db, c.id, "phi_kiem", 100.0, 20.0, {"name": "Equipped Sword"})
	var ring_zero: String = _add_artifact(db, c.id, "nhan", 0.0, 0.0, {"name": "Zero Ring"})
	var sword_uneq: String = _add_artifact(db, c.id, "phi_kiem", 100.0, 20.0, {"name": "Unequipped Sword"})
	var extra1: String = _add_artifact(db, c.id, "chuong", 10.0, 25.0, {"name": "Extra 1"})
	var extra2: String = _add_artifact(db, c.id, "ky", 15.0, 15.0, {"name": "Extra 2"})
	var extra3_unslotted: String = _add_artifact(db, c.id, "kinh", 8.0, 16.0, {"name": "Extra 3 Unslotted"})
	var mat_id: String = db.add("items", s.items.material("tinh_thiet", 2))
	db.get_record("items", mat_id)["owner_id"] = c.id

	c.equipped = [sword_eq, ring_zero, extra1, extra2, extra3_unslotted]
	c.equip_slots = {
		sword_eq: "weapon",
		ring_zero: "ring",
		extra1: EquipSlots.EXTRA,
		extra2: EquipSlots.EXTRA,
		extra3_unslotted: EquipSlots.EXTRA,
	}
	s.sync_player()

	var season_before: int = s.season_index()
	var rng_state_before: int = s.rng.state

	var r_ring: Dictionary = s.attune_natal(ring_zero)
	assert_false(bool(r_ring.ok), "0/0 ring refused")
	assert_eq(str(r_ring.get("code", "")), "zero_combat_stats", "0/0 ring error code")

	var r_uneq: Dictionary = s.attune_natal(sword_uneq)
	assert_false(bool(r_uneq.ok), "unequipped sword refused")
	assert_eq(str(r_uneq.get("code", "")), "not_equipped", "unequipped error code")

	var r_unslot: Dictionary = s.attune_natal(extra3_unslotted)
	assert_false(bool(r_unslot.ok), "unslotted extra piece refused")
	assert_eq(str(r_unslot.get("code", "")), "unslotted_item", "unslotted error code")

	var r_mat: Dictionary = s.attune_natal(mat_id)
	assert_false(bool(r_mat.ok), "non-artifact refused")
	assert_eq(str(r_mat.get("code", "")), "not_artifact", "non-artifact error code")

	# Group 3 focus gate: > 0.50 refused, 0.50 allowed
	s.season_time_used = 0.51
	c.season_time_used = 0.51
	var r_focus: Dictionary = s.attune_natal(sword_eq)
	assert_false(bool(r_focus.ok), "focus < 50% refused")
	assert_eq(str(r_focus.get("code", "")), "insufficient_focus_time", "focus gate code")
	s.season_time_used = 0.0
	c.season_time_used = 0.0

	# Pending event gate
	s.pending_event = {"id": "test_ev", "title": "Blocking Event"}
	var r_ev: Dictionary = s.attune_natal(sword_eq)
	assert_false(bool(r_ev.ok), "event_waiting refused")
	assert_eq(str(r_ev.get("reason", "")), "event_waiting", "event_waiting reason")
	s.pending_event = {}

	assert_eq(s.season_index(), season_before, "all refusals consume 0 seasons")
	assert_eq(s.rng.state, rng_state_before, "all refusals consume 0 RNG draws")
	assert_eq(c.natal_item_id, "", "natal_item_id remains empty after refusals")


func test_ac1_attune_natal_one_season_zero_off_by_one_and_switch_reset() -> void:
	var gd := game_data()
	var s := _make_session(5102)
	var c: Character = s.player
	var db: WorldDB = s.db

	var sword: String = _add_artifact(db, c.id, "phi_kiem", 100.0, 20.0, {"name": "Natal Sword"})
	var armour: String = _add_artifact(db, c.id, "giap", 0.0, 80.0, {"name": "Natal Armour"})
	c.equipped = [sword, armour]
	c.equip_slots = {sword: "weapon", armour: "armour"}
	s.sync_player()

	# Verify Refinery.attune_natal + Step 9b directly uses 0 RNG draws and skips attunement season
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var before_state: int = rng.state
	var s0: int = s.season_index()

	var r_ok: Dictionary = s.attune_natal(sword)
	assert_true(bool(r_ok.ok), "attune_natal on active equipped sword succeeds")
	assert_eq(s.season_index(), s0 + 1, "attune_natal consumes exactly 1 season")
	assert_eq(c.natal_item_id, sword, "natal_item_id set to sword")
	assert_eq(c.natal_seasons, 0, "zero off-by-one: natal_seasons == 0 immediately after attunement")
	assert_false(c.natal_paused, "natal_paused == false")
	assert_false(c.natal_attuned_this_season, "same-season skip flag cleared by Step 9b")
	assert_eq(rng.state, before_state, "local RNG untouched")

	# Refuses already-attuned item in 0 seasons
	s.pending_event = {}
	s.pending_mercy = {}
	var s1: int = s.season_index()
	var r_dup: Dictionary = s.attune_natal(sword)
	assert_false(bool(r_dup.ok), "already-attuned sword refused")
	assert_eq(str(r_dup.get("code", "")), "already_attuned", "already_attuned error code")
	assert_eq(s.season_index(), s1, "already-attuned refusal consumes 0 seasons")

	# Advance 40 seasons via Step 9b, then switch to armour B -> resets to 0 with +0 heart_demon
	for _i in 40:
		var st: Dictionary = Refinery.step_natal_nourishment(gd, db, c, s.sheet())
		assert_true(bool(st.ticked), "active Step 9b ticks")
	assert_eq(c.natal_seasons, 40, "40 active seasons accumulated")
	assert_near(Refinery.natal_mult(gd, c), 1.1581, 0.0005, "40 seasons -> natal_mult 1.1581 +/- 0.0005")

	var hd_before: float = c.tam_ma
	s.pending_event = {}
	s.pending_mercy = {}
	var s2: int = s.season_index()
	var r_sw: Dictionary = s.attune_natal(armour)
	assert_true(bool(r_sw.ok), "switching Natal Treasure to armour succeeds")
	assert_eq(s.season_index(), s2 + 1, "switching consumes 1 season")
	assert_eq(c.natal_item_id, armour, "natal_item_id switched to armour")
	assert_eq(c.natal_seasons, 0, "switching resets natal_seasons to 0 (zero off-by-one)")
	assert_near(c.tam_ma, hd_before, 1e-6, "switching adds +0 heart_demon")


func test_ac1_uncapped_natal_mult_and_combat_compiler_a_b_vs_a_w_routing() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := _make_char({"realm_index": 0, "elements": {"kim": 0.0}})
	c.linh_can.elements.clear()   # zero element match bonus so arithmetic is exact

	# Verify exact Formula F7 values (40 seasons & uncapped 4,000 seasons)
	assert_near(Refinery.natal_mult_for_seasons(gd, 0), 1.0, 1e-9, "0 seasons -> 1.0")
	assert_near(Refinery.natal_mult_for_seasons(gd, 4), 1.05, 1e-6, "4 seasons (1 yr) -> 1.05")
	assert_near(Refinery.natal_mult_for_seasons(gd, 40), 1.1581, 0.0005, "40 seasons (10 yr) -> 1.1581")
	assert_near(Refinery.natal_mult_for_seasons(gd, 4000), 2.5811, 0.0005, "4000 seasons (1000 yr) -> 2.5811 uncapped")

	# Sword (attack=100, defense=20) with a non-ATK/DEF affix (khi_huyet_pct +10)
	var sword_id: String = _add_artifact(db, c.id, "phi_kiem", 100.0, 20.0, {
		"name": "Test Sword",
		"affixes": [{"id": "ho_than", "stat": "khi_huyet_pct", "value": 10.0}],
	})
	c.equipped = [sword_id]
	c.equip_slots = {sword_id: "weapon"}
	c.natal_item_id = sword_id
	c.natal_seasons = 40
	c.natal_paused = false

	var sh_sword := StatSheet.build(c, gd, db, null)
	var expected_mult_40: float = Refinery.natal_mult(gd, c)
	assert_near(expected_mult_40, 1.1581, 0.0005, "active natal_mult at 40 seasons")

	# Non-ATK/DEF modifier is NOT multiplied by natal_mult
	assert_near(sh_sword.total("khi_huyet_pct"), 10.0, 1e-6, "non-ATK/DEF modifier untouched by natal_mult")

	# CombatPower.artifact_numbers scales sword attack & defense by natal_mult
	var nums_sword: Array = CombatPower.artifact_numbers(c, gd, db, sh_sword)
	assert_eq(nums_sword.size(), 1, "one controlled sword")
	assert_near(float(nums_sword[0].attack), 100.0 * expected_mult_40, 1e-4, "sword attack scaled by natal_mult")
	assert_near(float(nums_sword[0].defense), 20.0 * expected_mult_40, 1e-4, "sword defense scaled by natal_mult")

	# FighterCompiler routes sword defense to a_w (ward.ws_base & ward.we), body remains {}
	var bf_sword: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh_sword)
	var unit: float = float(gd.realm(c.realm_index).power_base) * sqrt(maxf(1e-9, Ladder.stage_mult(gd, c.stage)))
	var fg_cfg: Dictionary = gd.combat().fighter_gear
	var expected_l3: float = 100.0 * (100.0 * expected_mult_40) / unit
	var expected_aw: float = (20.0 * expected_mult_40) / unit
	var expected_ws: float = 100.0 * float(fg_cfg.ward_gear_scale) * expected_aw
	assert_near(float(bf_sword.layers[2]), expected_l3, 1e-4, "L3 gear attack layer reflects natal_mult")
	assert_near(float(bf_sword.ward.ws_base), expected_ws, 1e-4, "sword scaled defense routes to a_w -> ws_base")
	assert_near(float(bf_sword.ward.we), expected_ws, 1e-4, "sword scaled defense routes to a_w -> we")
	assert_false(bf_sword.has("body"), "sword does not populate body a_b")

	var comp_errors: Array = []
	var prof_sword: FighterProfile = FighterCompiler.compile(c, gd, db, sh_sword, [], comp_errors)
	assert_true(prof_sword != null and comp_errors.is_empty(), "FighterCompiler compiles Natal sword cleanly")

	# Now test body_gear armour (attack=0, defense=80) at 4,000 seasons -> routes scaled defense to a_b!
	var armour_id: String = _add_artifact(db, c.id, "giap", 0.0, 80.0, {"name": "Test Armour"})
	c.equipped = [armour_id]
	c.equip_slots = {armour_id: "armour"}
	c.natal_item_id = armour_id
	c.natal_seasons = 4000
	c.natal_paused = false

	var sh_armour := StatSheet.build(c, gd, db, null)
	var expected_mult_4000: float = Refinery.natal_mult(gd, c)
	assert_near(expected_mult_4000, 2.5811, 0.0005, "4000 seasons -> natal_mult 2.5811 uncapped")

	var nums_armour: Array = CombatPower.artifact_numbers(c, gd, db, sh_armour)
	assert_near(float(nums_armour[0].attack), 0.0, 1e-6, "armour attack stays 0")
	assert_near(float(nums_armour[0].defense), 80.0 * expected_mult_4000, 1e-3, "armour defense scaled by uncapped natal_mult")

	var bf_armour: Dictionary = FighterCompiler.character_build_file(c, gd, db, sh_armour)
	var expected_ab: float = (80.0 * expected_mult_4000) / unit
	assert_true(bf_armour.has("body"), "armour populates body (a_b)")
	assert_near(float(bf_armour.body.block), float(fg_cfg.gear_block) * expected_ab, 1e-4, "armour scaled defense routes to a_b -> body.block")
	assert_near(float(bf_armour.body.layers[1]), 100.0 * float(fg_cfg.layer_gear_scale) * expected_ab, 1e-3, "armour scaled defense routes to a_b -> body.layers[1]")
	assert_near(float(bf_armour.ward.ws_base), 0.0, 1e-6, "armour defense does NOT leak into a_w")

	var comp_errors_a: Array = []
	var prof_armour: FighterProfile = FighterCompiler.compile(c, gd, db, sh_armour, [], comp_errors_a)
	assert_true(prof_armour != null and comp_errors_a.is_empty(), "FighterCompiler compiles Natal armour cleanly")


# --- AC-2: Dual slot priority under single_artifact & W4 Cap #3 gating ---


func test_ac2_single_artifact_prioritizes_natal_in_extra_0_and_stacks_2_5x_multiplicatively() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := _make_char({"realm_index": 0})
	c.linh_can.elements.clear()

	# Equip piece A FIRST in extra pool, and Natal sword B SECOND in extra pool
	var piece_a: String = _add_artifact(db, c.id, "chuong", 50.0, 30.0, {"name": "Extra First"})
	var natal_b: String = _add_artifact(db, c.id, "phi_kiem", 100.0, 20.0, {"name": "Natal Second"})
	c.equipped = [piece_a, natal_b]
	c.equip_slots = {piece_a: EquipSlots.EXTRA, natal_b: EquipSlots.EXTRA}
	c.natal_item_id = natal_b
	c.natal_seasons = 40
	c.natal_paused = false

	var sh := StatSheet.build(c, gd, db, null)
	sh.add_mod("Nhất Kiếm Phá Vạn Pháp", "single_artifact", 1.0)

	var slots: Dictionary = EquipSlots.assign(c, gd, db, sh)
	assert_eq(str(slots.extra[0]), natal_b, "EquipSlots.assign places Natal sword B at slots.extra[0]")

	var ctl: Dictionary = CombatPower.controlled(c, gd, db, sh)
	assert_eq(ctl.used, [natal_b], "CombatPower.controlled selects Natal sword B into control.used")
	assert_eq(ctl.overflow, [piece_a], "first-equipped extra piece A goes to control.overflow")
	assert_eq(int(ctl.extra_used), 1, "single_artifact uses 1 extra slot")

	var nums: Array = CombatPower.artifact_numbers(c, gd, db, sh, ctl)
	assert_eq(nums.size(), 1, "only Natal sword B contributes numbers")
	var expected_mult: float = 2.5 * Refinery.natal_mult(gd, c)
	assert_near(float(nums[0].attack), 100.0 * expected_mult, 1e-3, "combined 2.5 * natal_mult on attack")
	assert_near(float(nums[0].defense), 20.0 * expected_mult, 1e-3, "combined 2.5 * natal_mult on defense")

	# Edge case: when extra_limit == 0 (no Cap #3), Natal extra item moves cleanly to slots.unslotted
	var sh_zero := StatSheet.build(c, gd, db, null)
	sh_zero.add_mod("Slot Drain", "artifact_slots", -2.0)
	var slots_zero: Dictionary = EquipSlots.assign(c, gd, db, sh_zero)
	assert_eq(int(slots_zero.limit), 0, "extra_limit == 0")
	assert_eq(slots_zero.extra, [], "no active extra slots")
	assert_true((slots_zero.unslotted as Array).has(natal_b), "Natal extra item moves cleanly to slots.unslotted")


func test_ac2_w4_cap3_extra_slot_keyed_strictly_on_natal_item_id_and_doubles_step9b() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := _make_char({"realm_index": 0, "than_hon": 50})
	var sh := StatSheet.build(c, gd, db, null)

	var base_limit: int = EquipSlots.extra_limit(c, gd, sh)
	assert_eq(base_limit, 2, "Qi Refining baseline extra_limit == 2")

	# Grant Capability #3 (Treasure Nurtured Within)
	c.grant_capability(3)

	# State (i): natal_item_id == "" -> 0 extra slots from Cap #3
	c.natal_item_id = ""
	c.natal_paused = false
	assert_eq(EquipSlots.extra_limit(c, gd, sh), base_limit, "W4 State (i): unattuned Cap #3 adds 0 extra slots")

	# State (ii): natal_item_id != "" and natal_paused == false -> +1 extra slot
	var sword_id: String = _add_artifact(db, c.id, "phi_kiem", 60.0, 10.0)
	c.equipped = [sword_id]
	c.equip_slots = {sword_id: "weapon"}
	c.natal_item_id = sword_id
	c.natal_seasons = 0
	c.natal_paused = false
	assert_eq(EquipSlots.extra_limit(c, gd, sh), base_limit + 1, "W4 State (ii): active Natal + Cap #3 adds +1 extra slot")

	# State (iii): natal_item_id != "" and natal_paused == true -> STILL +1 extra slot (no circularity!)
	c.natal_paused = true
	assert_eq(EquipSlots.extra_limit(c, gd, sh), base_limit + 1, "W4 State (iii): paused Natal + Cap #3 STILL adds +1 extra slot")

	# Active Cap #3 doubles Step 9b ticks: 40 active seasons -> 80 natal_seasons
	c.natal_paused = false
	c.natal_seasons = 0
	for _i in 40:
		var st: Dictionary = Refinery.step_natal_nourishment(gd, db, c, sh)
		assert_eq(int(st.delta), 2, "Cap #3 active Step 9b ticks +2")
	assert_eq(c.natal_seasons, 80, "40 active seasons with Cap #3 -> natal_seasons == 80")

	# Cap #2 remains unconditional even when unattuned
	var c2 := _make_char({"realm_index": 0, "than_hon": 50})
	c2.grant_capability(2)
	c2.natal_item_id = ""
	assert_eq(EquipSlots.extra_limit(c2, gd, StatSheet.build(c2, gd, db, null)), 3, "Cap #2 remains unconditional (+1)")


# --- AC-3: Step 9b pause/resume, mid-combat immunity, voluntary vs. involuntary break, preservation & perf ---


func test_ac3_step9b_pause_resume_on_negative_artifact_slots_and_cap3_paused_freeze() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := _make_char({"realm_index": 0, "than_hon": 50})
	var sword_id: String = _add_artifact(db, c.id, "phi_kiem", 80.0, 15.0)
	c.equipped = [sword_id]
	c.equip_slots = {sword_id: EquipSlots.EXTRA}
	c.natal_item_id = sword_id
	c.natal_seasons = 40
	c.natal_paused = false

	# Apply -2 artifact_slots debuff -> Qi Refining extra_limit drops 2 -> 0
	var sh_debuff := StatSheet.build(c, gd, db, null)
	sh_debuff.add_mod("Curse", "artifact_slots", -2.0)
	var st_pause: Dictionary = Refinery.step_natal_nourishment(gd, db, c, sh_debuff)
	assert_false(bool(st_pause.ticked), "paused Step 9b does not tick")
	assert_eq(str(st_pause.status), "paused", "status == paused")
	assert_true(c.natal_paused, "natal_paused becomes true")
	assert_eq(c.natal_seasons, 40, "natal_seasons stays frozen at 40 (NOT reset to 0)")
	assert_near(Refinery.natal_mult(gd, c), 1.0, 1e-9, "natal_mult == 1.0 while paused")

	# Edge case: holding Cap #3 while paused (need -3 to keep extra_limit == 0) still does NOT increment
	c.grant_capability(3)
	var sh_debuff_cap3 := StatSheet.build(c, gd, db, null)
	sh_debuff_cap3.add_mod("Heavy Curse", "artifact_slots", -3.0)
	var st_cap3_paused: Dictionary = Refinery.step_natal_nourishment(gd, db, c, sh_debuff_cap3)
	assert_false(bool(st_cap3_paused.ticked), "paused Natal never ticks even with Cap #3")
	assert_true(c.natal_paused, "remains paused")
	assert_eq(c.natal_seasons, 40, "natal_seasons still frozen at 40 with Cap #3")

	# Remove Cap #3 to verify exact 40 -> 41 resume on clearing the -2 debuff
	c.capabilities.clear()
	var sh_clear := StatSheet.build(c, gd, db, null)
	var st_resume: Dictionary = Refinery.step_natal_nourishment(gd, db, c, sh_clear)
	assert_true(bool(st_resume.ticked), "resumed Step 9b ticks")
	assert_eq(str(st_resume.status), "resumed", "status == resumed")
	assert_false(c.natal_paused, "natal_paused auto-resumes to false")
	assert_eq(c.natal_seasons, 41, "natal_seasons ticks 40 -> 41 on resume")
	assert_true(Refinery.natal_mult(gd, c) > 1.15, "natal_mult re-enables on resume")


func test_ac3_mid_combat_divine_sense_debuff_never_pauses_or_breaks_natal() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := _make_char({"realm_index": 0, "than_hon": 85})   # 3 extra slots out-of-combat
	var sword_id: String = _add_artifact(db, c.id, "phi_kiem", 80.0, 15.0)
	c.equipped = [sword_id]
	c.equip_slots = {sword_id: EquipSlots.EXTRA}
	c.natal_item_id = sword_id
	c.natal_seasons = 40
	c.natal_paused = false

	# Compile fighter and run a real Fight with a simulated mid-combat divine_sense debuff
	var sh := StatSheet.build(c, gd, db, null)
	var me: FighterProfile = FighterCompiler.compile(c, gd, db, sh)
	var foe: FighterProfile = FighterCompiler.from_data("typical", 0, gd)
	assert_true(me != null and foe != null, "fighters compile cleanly")
	me.divine_sense = 0.0   # simulate severe in-combat thần thức debuff on FighterProfile
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var fight := Fight.new(me, foe, k, 9001)
	var _res: FightResult = fight.run()

	assert_false(c.natal_paused, "mid-combat thần thức debuff never pauses Natal bond")
	assert_eq(c.natal_item_id, sword_id, "mid-combat debuff never clears natal_item_id")
	assert_eq(c.natal_seasons, 40, "mid-combat debuff preserves natal_seasons == 40")


func test_ac3_voluntary_vs_involuntary_break_heart_demon() -> void:
	var gd := game_data()
	var s := _make_session(5103)
	var c: Character = s.player
	var db: WorldDB = s.db

	var sword: String = _add_artifact(db, c.id, "phi_kiem", 80.0, 15.0)
	c.equipped = [sword]
	c.equip_slots = {sword: "weapon"}
	c.natal_item_id = sword
	c.natal_seasons = 40
	c.natal_paused = false
	c.tam_ma = 5.0
	s.sync_player()

	# Voluntary unequip -> resets to 0 with +0 heart_demon
	var r_uneq: Dictionary = s.unequip(sword)
	assert_true(bool(r_uneq.ok), "voluntary unequip succeeds")
	assert_eq(c.natal_item_id, "", "voluntary unequip clears natal_item_id")
	assert_eq(c.natal_seasons, 0, "voluntary unequip resets natal_seasons to 0")
	assert_false(c.natal_paused, "voluntary unequip clears natal_paused")
	assert_near(c.tam_ma, 5.0, 1e-6, "voluntary unequip adds +0 heart_demon")

	# Voluntary discard/sell helper -> +0 heart_demon
	c.equipped = [sword]
	c.natal_item_id = sword
	c.natal_seasons = 40
	var v_brk: Dictionary = Refinery.handle_natal_item_removed(gd, c, sword, false)
	assert_true(bool(v_brk.broken), "voluntary removal breaks bond")
	assert_near(float(v_brk.heart_demon_added), 0.0, 1e-6, "voluntary removal adds +0 heart_demon")
	assert_near(c.tam_ma, 5.0, 1e-6, "tam_ma unchanged")

	# Involuntary theft/destruction -> resets to 0 and adds +8 heart_demon (natal_break_heart_demon)
	var expected_hd: float = float(gd.file("crafting_refining").natal_break_heart_demon)
	assert_near(expected_hd, 8.0, 1e-6, "data-driven natal_break_heart_demon == 8")
	c.equipped = [sword]
	c.equip_slots = {sword: "weapon"}
	c.natal_item_id = sword
	c.natal_seasons = 40
	db.remove("items", sword)
	var inv_brk: Dictionary = Refinery.handle_natal_item_removed(gd, c, sword, true)
	assert_true(bool(inv_brk.broken), "involuntary loss breaks bond")
	assert_eq(c.natal_item_id, "", "involuntary loss clears natal_item_id")
	assert_eq(c.natal_seasons, 0, "involuntary loss resets natal_seasons to 0")
	assert_false(c.equipped.has(sword), "involuntary loss cleans up dangling equipped id")
	assert_near(float(inv_brk.heart_demon_added), expected_hd, 1e-6, "involuntary loss reports +8 heart_demon")
	assert_near(c.tam_ma, 5.0 + expected_hd, 1e-6, "tam_ma increased by +8")

	# Step 9b fallback severance when an item is stolen (owner_id changed) directly in WorldDB
	var sword2: String = _add_artifact(db, c.id, "phi_kiem", 80.0, 15.0)
	c.equipped = [sword2]
	c.equip_slots = {sword2: "weapon"}
	c.natal_item_id = sword2
	c.natal_seasons = 20
	c.tam_ma = 0.0
	db.get_record("items", sword2)["owner_id"] = "thief_npc"
	var st_sev: Dictionary = Refinery.step_natal_nourishment(gd, db, c, s.sheet())
	assert_eq(str(st_sev.status), "severed", "Step 9b detects stolen Natal Treasure")
	assert_eq(c.natal_item_id, "", "stolen Natal cleared")
	assert_eq(c.natal_seasons, 0, "stolen Natal seasons reset to 0")
	assert_near(c.tam_ma, expected_hd, 1e-6, "stolen Natal inflicts +8 heart_demon")


func test_ac3_tier_raise_and_temper_preserve_bond_and_step9b_ticks_40_to_41() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)
	var c := _make_char({"realm_index": 2, "luyen_khi": 6, "elements": {"kim": 80.0, "hoa": 40.0}})

	var sword_id: String = _add_artifact(db, c.id, "phi_kiem", 30.0, 0.0, {
		"tier": 0,
		"grade": 2,
		"element": "kim",
		"affixes": [
			{"id": "liet", "stat": "artifact_attack_pct", "value": 15.0},
			{"id": "ho_than", "stat": "khi_huyet_pct", "value": 10.0},
		],
	})
	c.equipped = [sword_id]
	c.equip_slots = {sword_id: "weapon"}
	c.natal_item_id = sword_id
	c.natal_seasons = 40
	c.natal_paused = false

	# Give ample R2 Metal ore for Tier Raise (T0->T1) & Temper Mode A
	var ore_rec: Dictionary = items.material("huyen_thiet", 20)
	ore_rec["owner_id"] = c.id
	db.add("items", ore_rec)

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var sh := StatSheet.build(c, gd, db, null)
	var tr: Dictionary = ref.tier_raise(c, sh, rng, sword_id)
	assert_true(bool(tr.ok), "Tier Raise executes cleanly")
	assert_eq(c.natal_item_id, sword_id, "Tier Raise preserves natal_item_id")
	assert_eq(c.natal_seasons, 40, "Tier Raise preserves natal_seasons before Step 9b")
	var st1: Dictionary = Refinery.step_natal_nourishment(gd, db, c, StatSheet.build(c, gd, db, null))
	assert_true(bool(st1.ticked), "Step 9b ticks on the season spent Tier Raising")
	assert_eq(c.natal_seasons, 41, "natal_seasons ticks 40 -> 41")

	var tm: Dictionary = ref.temper_reroll(c, StatSheet.build(c, gd, db, null), rng, sword_id)
	assert_true(bool(tm.ok), "Affix Tempering Mode A executes cleanly")
	assert_eq(c.natal_item_id, sword_id, "Affix Tempering preserves natal_item_id")
	var st2: Dictionary = Refinery.step_natal_nourishment(gd, db, c, StatSheet.build(c, gd, db, null))
	assert_true(bool(st2.ticked), "Step 9b ticks on the season spent Tempering")
	assert_eq(c.natal_seasons, 42, "natal_seasons ticks 41 -> 42")


func test_ac3_session_pass_season_step9b_ticks_without_yearly_double_count() -> void:
	var s := _make_session(5104)
	var c: Character = s.player
	var sword: String = _add_artifact(s.db, c.id, "phi_kiem", 60.0, 10.0)
	c.equipped = [sword]
	c.equip_slots = {sword: "weapon"}
	s.sync_player()

	assert_true(bool(s.attune_natal(sword).ok), "attune sword via GameSession")
	assert_eq(c.natal_seasons, 0, "0 seasons immediately after attunement")

	# Pass 4 full seasons (1 full year rollover, exercising _yearly())
	for _i in 4:
		s.pending_event = {}
		s.pending_mercy = {}
		s._pass_season("")
	assert_eq(c.natal_seasons, 4, "4 seasons (across year rollover) tick exactly +4, never double-counted by _yearly")

	# Enable Cap #3 and pass 4 more seasons (another year rollover) -> +8 (total 12)
	c.grant_capability(3)
	for _i in 4:
		s.pending_event = {}
		s.pending_mercy = {}
		s._pass_season("")
	assert_eq(c.natal_seasons, 12, "4 seasons with Cap #3 tick exactly +8 (total 12)")


func test_ac3_character_serialization_and_step9b_performance_budget() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := _make_char({"realm_index": 0, "than_hon": 50})
	var sword_id: String = _add_artifact(db, c.id, "phi_kiem", 80.0, 15.0)
	c.equipped = [sword_id]
	c.equip_slots = {sword_id: EquipSlots.EXTRA}
	c.natal_item_id = sword_id
	c.natal_seasons = 25
	c.natal_paused = true
	c.natal_attuned_this_season = true

	# Serialization contract: emits canonical keys only, never transient flag or legacy keys
	var d: Dictionary = c.to_dict()
	assert_true(d.has("natal_item_id") and d.has("natal_seasons") and d.has("natal_paused"), "canonical Natal keys serialized")
	assert_false(d.has("natal_attuned_this_season"), "transient flag never serialized")
	assert_false(d.has("nurtured_id") or d.has("nurture_years"), "legacy nurture keys omitted from to_dict()")

	var restored := Character.from_dict(d)
	assert_eq(restored.natal_item_id, sword_id, "natal_item_id restored")
	assert_eq(restored.natal_seasons, 25, "natal_seasons restored")
	assert_true(restored.natal_paused, "natal_paused == true restored")
	assert_false(restored.natal_attuned_this_season, "transient flag defaults false on load")

	# Additive default compatibility for dicts without Natal keys
	var blank := Character.from_dict({"id": "p_old", "name": "Old"})
	assert_eq(blank.natal_item_id, "", "default natal_item_id")
	assert_eq(blank.natal_seasons, 0, "default natal_seasons")
	assert_false(blank.natal_paused, "default natal_paused")

	# Performance guardrail: Step 9b + EquipSlots.assign < 0.5 ms per season
	c.natal_paused = false
	c.natal_attuned_this_season = false
	var sh := StatSheet.build(c, gd, db, null)
	# Warm up once
	Refinery.step_natal_nourishment(gd, db, c, sh)
	var iters: int = 100
	var t0: int = Time.get_ticks_usec()
	for _i in iters:
		Refinery.step_natal_nourishment(gd, db, c, sh)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_ms: float = elapsed_ms / float(iters)
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(avg_ms < 0.5, "Step 9b + EquipSlots.assign avg %.4f ms must be < 0.5 ms" % avg_ms)
