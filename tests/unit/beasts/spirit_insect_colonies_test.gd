extends DaoTestSuite
## Unit tests for M1 Spirit Beasts Story 005 (m1-sb-005):
## Spirit Insect Colonies, Colony Slots, `hatch_insect`, Swarm Control Budget (`B_swarm`),
## Symmetric Pack Resonance, Reverse-Priority Overload Trim, Care Modes, `prepaid_feed_lt`,
## `cull_colony` / `disband_colony`, Auto-Feed `diet_credit` + Rare/Aged-Herb Guard +
## `3.5x` `stone_substitute`, Deterministic Devouring Evolution, `evolved_this_season` skip,
## Persistent Swarm Sovereign, & F5 `payload_scale` Monotonicity.
## Spec: design/gdd/spirit-beasts.md (AC-SB-01, AC-SB-07, AC-SB-08, AC-SB-09, AC-SB-17, AC-SB-18, AC-SB-20).

const ColonyKeeper := preload("res://src/gameplay/character/insect_colony_keeper.gd")


func _make_owner(
	gd: GameData,
	db: WorldDB,
	realm_idx: int = 1,
	stage: int = 1,
	than_hon: int = 60,
	purities: Dictionary = {}
) -> Character:
	var c := TestFixtures.character(purities, 50, realm_idx, 1)
	c.name = "Hàn Trùng"
	c.birth_mode = "thien_dinh"
	c.stage = stage
	c.level = Ladder.stage_first_level(gd, realm_idx, stage)
	c.thien_phu["than_hon"] = than_hon
	c.location_id = "l_home"
	c.home_id = "l_home"
	c.id = db.add("people", c.to_dict())
	return c


func _setup_abode_pen(db: WorldDB, owner_id: String, place_id: String, pen_level: int, left: bool = false, dormant: Array = []) -> void:
	db.put("places", {
		"id": place_id,
		"name": "Linh Trùng Động",
		"qi": {
			"grade": 2,
			"abode": {
				"owner": owner_id,
				"grade": 2,
				"state": "open",
				"dormant": dormant,
			},
			"layer1": {
				owner_id: {
					"beast_pen": {"level": pen_level, "left": left},
				},
			},
		},
	})


func _setup_continent_ledger(db: WorldDB, c: Character) -> MoneyLedger:
	db.put("markets", {"id": "k1", "sect_id": "s1", "cash": 10000.0})
	db.put("sects", {"id": "s1", "name": "Vạn Trùng Cốc", "treasury": 5000.0})
	var ledger := MoneyLedger.new(db, c)
	ledger.open_season()
	return ledger


func _make_colony(
	cid: String,
	species_id: String,
	tier: int,
	count: int,
	mode: String = "breed",
	deploy_count: int = -1,
	sovereign: bool = false
) -> Dictionary:
	return {
		"id": cid,
		"species_id": species_id,
		"tier": tier,
		"count": count,
		"mode": mode,
		"deploy_count": count if deploy_count < 0 else deploy_count,
		"breed_target": 0,
		"diet_credit": 0.0,
		"stone_substitute": false,
		"sovereign": sovereign,
		"evolve_insight_pp": 0.0,
		"dormant_seasons": 0,
		"prepaid_feed_lt": 0,
		"hatched_this_season": false,
		"evolved_this_season": false,
		"heirloom_locked": false,
	}


func _add_owned_beast(db: WorldDB, c: Character, name_hv: String, realm_idx: int, family_id: String, strikes: String, loyalty: int = 90) -> String:
	var bid: String = db.add("people", {
		"name": name_hv,
		"alive": true,
		"is_beast": true,
		"owner_id": c.id,
		"location_id": c.location_id,
		"realm_index": realm_idx,
		"stage": 1,
		"loyalty": loyalty,
		"family_id": family_id,
		"tags": ["companion"],
		"combat": {"strikes": strikes, "power_share": 0.35},
		"root": {"elements": {}, "variants": {strikes: 60.0}},
		"active_in_combat": true,
	})
	c.beasts.append(bid)
	return bid


# --- AC-1: Colony Slots, hatch_insect, B_swarm Clamps & Reverse-Priority Overload Trim ------

func test_ac1_colony_slots_b_swarm_clamps_and_spirit_garden_immunity() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var colonies := ColonyKeeper.new(gd, db)
	var tree := TestFixtures.tree()

	# FE Mid (M_ts=3, stage_mult=1.37), eff(than_hon)=60 -> than_thuc=246.6; L=4, active pen, Cap #16.
	var c := _make_owner(gd, db, 1, 1, 60)
	c.skills["ngu_thu"] = {"level": 4, "xp": 0.0}
	c.grant_capability(16)
	_setup_abode_pen(db, c.id, "l_home", 2)
	var sh := StatSheet.build(c, gd, db, tree)

	assert_near(CharacterRules.than_thuc(c, gd, sh).total, 246.6, 1e-6, "FE Mid than_hon=60 -> than_thuc == 246.6")
	assert_eq(colonies.colony_slots_total(c), 4, "AC-SB-01: colony_slots_total == 4 (1 + floor(4/3) + pen + cap16)")
	assert_near(colonies.colony_slots_breakdown(c).total, 4.0, 1e-6, "colony_slots_breakdown total == 4")
	assert_eq(colonies.swarm_budget(c, sh), 547, "AC-SB-01: B_swarm == 547 on FE Mid + L4 + Cap #16")
	assert_near(colonies.swarm_budget_breakdown(c, sh).total, 547.0, 1e-6, "swarm_budget_breakdown total == 547")

	# Spirit Garden (node 6496) must NOT cap colony_slots_total (beasts only).
	c.tree_nodes.append(6496)
	assert_eq(colonies.colony_slots_total(c), 4, "Spirit Garden does NOT affect colony_slots_total")

	# Inner clamp max(0.25, ...): than_thuc=100, L=0, swarm_control_pct=-100 -> B_swarm == 25.
	var c_inner := _make_owner(gd, db, 0, 0, 100)
	var sh_inner := StatSheet.build(c_inner, gd, db, null)
	sh_inner.add_mod("Debuff", "swarm_control_pct", -100.0)
	assert_near(CharacterRules.than_thuc(c_inner, gd, sh_inner).total, 100.0, 1e-6, "QR Early than_hon=100 -> than_thuc == 100.0")
	assert_eq(colonies.swarm_budget(c_inner, sh_inner), 25, "AC-SB-01: B_swarm == 25 (inner 0.25x clamp)")

	# Outer clamp max(1, ...): than_thuc=1.0, L=0, swarm_control_pct=-100 -> B_swarm == 1.
	var c_outer := _make_owner(gd, db, 0, 0, 1)
	var sh_outer := StatSheet.build(c_outer, gd, db, null)
	sh_outer.add_mod("Debuff", "swarm_control_pct", -100.0)
	assert_near(CharacterRules.than_thuc(c_outer, gd, sh_outer).total, 1.0, 1e-6, "QR Early than_hon=1 -> than_thuc == 1.0")
	assert_eq(colonies.swarm_budget(c_outer, sh_outer), 1, "AC-SB-01: B_swarm == 1 (outer floor 1)")


func test_ac1_hatch_insect_gates_pen_drop_cap17_and_character_roundtrip() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var colonies := ColonyKeeper.new(gd, db)
	var items := ItemFactory.new(gd)
	var codex := Codex.new(gd, CodexStore.new())

	# FE owner with L=0 + active pen -> 2 colony slots.
	var c := _make_owner(gd, db, 1, 1, 60)
	_setup_abode_pen(db, c.id, "l_home", 1)
	assert_eq(colonies.colony_slots_total(c), 2, "L=0 + active pen -> 2 colony slots")

	var people_before: int = db.all("people").size()

	# T2 brood (> FE realm_index=1) refuses in 0 seasons.
	var t2_id: String = db.add("items", items.insect_brood("thiet_khai", 2, {"owner_id": c.id}))
	var ref_t2 := colonies.hatch_insect(c, t2_id, {"season_index": 1, "codex": codex, "year": 1205})
	assert_false(bool(ref_t2.ok), "T2 brood refused for FE owner")
	assert_eq(int(ref_t2.seasons_spent), 0, "0 seasons spent on realm refusal")
	assert_eq(str(ref_t2.reason), "realm_too_high", "reason == realm_too_high")
	assert_false(db.get_record("items", t2_id).is_empty(), "T2 brood preserved on refusal")

	# Valid T1 brood hatches cleanly into Character.insect_colonies (0 WorldDB people rows added).
	var t1_id: String = db.add("items", items.insect_brood("thiet_khai", 1, {"owner_id": c.id}))
	var ok_t1 := colonies.hatch_insect(c, t1_id, {"season_index": 1, "codex": codex, "year": 1205})
	assert_true(bool(ok_t1.ok), "T1 brood hatches for FE owner")
	assert_eq(int(ok_t1.seasons_spent), 1, "hatch_insect spends 1 season")
	assert_true(db.get_record("items", t1_id).is_empty(), "T1 brood consumed")
	assert_eq(db.all("people").size(), people_before, "0 WorldDB people rows added for insect colony")
	assert_eq(c.insect_colonies.size(), 1, "1 colony stored on Character.insect_colonies")
	var col1: Dictionary = c.insect_colonies[0]
	assert_eq(int(col1.tier), 1, "colony tier == 1")
	assert_eq(int(col1.count), 20, "colony count == 20")
	assert_eq(str(col1.mode), "breed", "colony starts in breed mode")
	assert_eq(int(col1.deploy_count), 20, "deploy_count == start_count without Cap #17")
	assert_true(bool(col1.hatched_this_season), "hatched_this_season == true")
	assert_near(float(c.skills["ngu_thu"].xp), 40.0, 1e-6, "xp_per_hatch_insect == 40.0 awarded")
	assert_true(codex.is_known(Codex.BOOK_BEASTS, "insect:thiet_khai"), "Codex records insect:thiet_khai")

	# Duplicate species_id refuses in 0 seasons.
	var dup_id: String = db.add("items", items.insect_brood("thiet_khai", 0, {"owner_id": c.id}))
	var ref_dup := colonies.hatch_insect(c, dup_id, {"season_index": 2})
	assert_false(bool(ref_dup.ok), "duplicate species_id refused")
	assert_eq(int(ref_dup.seasons_spent), 0, "0 seasons on duplicate species")
	assert_eq(str(ref_dup.reason), "duplicate_species", "reason == duplicate_species")
	assert_false(db.get_record("items", dup_id).is_empty(), "duplicate brood not consumed")

	# Hatch 2nd distinct species into slot 2; then drop has_active_pen to false (left=true).
	var sp2_id: String = db.add("items", items.insect_brood("bich_doc", 0, {"owner_id": c.id}))
	assert_true(bool(colonies.hatch_insect(c, sp2_id, {"season_index": 2}).ok), "2nd distinct species hatches into slot 2")
	assert_eq(c.insect_colonies.size(), 2, "2 colonies owned")

	_setup_abode_pen(db, c.id, "l_home", 1, true)
	assert_false(BeastKeeper.has_active_pen(gd, db, c), "has_active_pen drops to false when pen is left")
	assert_eq(colonies.colony_slots_total(c), 1, "colony_slots_total drops to 1 at L=0")
	assert_eq(c.insect_colonies.size(), 2, "dropping has_active_pen retains both existing colonies")

	var sp3_id: String = db.add("items", items.insect_brood("han_tam", 0, {"owner_id": c.id}))
	var ref_slot := colonies.hatch_insect(c, sp3_id, {"season_index": 3})
	assert_false(bool(ref_slot.ok), "3rd hatch refused when over slot cap")
	assert_eq(int(ref_slot.seasons_spent), 0, "0 seasons spent on slot refusal")
	assert_eq(str(ref_slot.reason), "slots_full", "reason == slots_full")

	# Cap #17 auto-bench: hatching a colony while another companion is active sets deploy_count == 0.
	var c17 := _make_owner(gd, db, 1, 0, 60)
	c17.grant_capability(17)
	_add_owned_beast(db, c17, "Thanh Hạc", 1, "crane_raptor", "phong", 90)
	var b17_id: String = db.add("items", items.insect_brood("han_tam", 0, {"owner_id": c17.id}))
	var res17 := colonies.hatch_insect(c17, b17_id, {"season_index": 1})
	assert_true(bool(res17.ok), "Cap #17 colony hatches")
	assert_true(bool(res17.auto_benched), "Cap #17 flags auto_benched")
	assert_eq(int(c17.insect_colonies[0].deploy_count), 0, "Cap #17 auto-benched colony starts at deploy_count == 0")

	# Character serialization round-trip preserves insect_colonies, known_blueprints, natal_* and handles legacy fallback.
	c.known_blueprints = ["bp_sword"]
	c.natal_item_id = "it_natal_1"
	c.natal_seasons = 12
	c.natal_paused = true
	var d: Dictionary = c.to_dict()
	assert_eq(Character.validate_dict(d), "", "Character.validate_dict passes with insect_colonies")
	var restored := Character.from_dict(d)
	assert_eq(restored.insect_colonies.size(), 2, "insect_colonies round-trips")
	assert_eq(str(restored.insect_colonies[0].species_id), "thiet_khai", "species_id preserved")
	assert_eq(int(restored.insect_colonies[0].tier), 1, "tier preserved as int")
	assert_eq(restored.known_blueprints, ["bp_sword"], "known_blueprints untouched")
	assert_eq(restored.natal_item_id, "it_natal_1", "natal_item_id untouched")
	assert_eq(restored.natal_seasons, 12, "natal_seasons untouched")
	assert_true(restored.natal_paused, "natal_paused untouched")

	var legacy: Dictionary = d.duplicate(true)
	legacy.erase("insect_colonies")
	assert_eq(Character.validate_dict(legacy), "", "legacy Character dict without insect_colonies validates")
	assert_eq(Character.from_dict(legacy).insect_colonies.size(), 0, "legacy Character dict falls back to []")


func test_ac1_overload_trim_secondary_stump_zeroing_primary_preservation_and_pack_resonance() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var colonies := ColonyKeeper.new(gd, db)

	# Verify GDD F1 example: FE Mid (B_swarm=459), 100 T2 cross-realm Sovereign beetles (load=255)
	# + 453 T1 Pack-Resonance support insects (eff_ul=0.45, load=204) -> total 459, not overloaded.
	var c := _make_owner(gd, db, 1, 1, 60)
	c.skills["ngu_thu"] = {"level": 4, "xp": 0.0}
	c.grant_capability(16)
	var sh := StatSheet.build(c, gd, db, null)
	# Wind crane (phong -> {phong, moc, kim}) at r_b=1 resonates with T1 thiet_khai (kim) & T2 thiet_khai (r_b=1 >= 2-1=1),
	# and also resonates with T1 huyet_sat (moc).
	var crane_id: String = _add_owned_beast(db, c, "Thanh Hạc", 1, "crane_raptor", "phong", 90)
	assert_true(ColonyKeeper.elements_resonate(gd, "phong", "kim"), "symmetric Pack Resonance: phong <-> kim")
	assert_true(ColonyKeeper.elements_resonate(gd, "phong", "moc"), "symmetric Pack Resonance: phong <-> moc")
	assert_false(ColonyKeeper.elements_resonate(gd, "hoa", "thuy"), "non-resonant: hoa <-> thuy")

	# Use non-resonant beast for the Sovereign T2 test (e.g., remove crane, add thuy beast for T1 han_tam).
	db.get_record("people", crane_id)["active_in_combat"] = false
	_add_owned_beast(db, c, "Hàn Ngư", 1, "seal_aquatic", "thuy", 90)

	var col_sov := _make_colony("col_sov", "thiet_khai", 2, 100, "maintain", 100, true)
	var col_sup := _make_colony("col_sup", "han_tam", 1, 453, "maintain", 453, false)
	c.insect_colonies = [col_sov, col_sup]
	assert_false(colonies.has_pack_resonance(c, col_sov), "thuy beast does not resonate with kim thiet_khai")
	assert_true(colonies.has_pack_resonance(c, col_sup), "thuy beast resonates with thuy han_tam")
	assert_eq(int(colonies.colony_load_breakdown(c, col_sov).total), 255, "100 T2 +1 Sovereign beetles load == 255")
	assert_eq(int(colonies.colony_load_breakdown(c, col_sup).total), 204, "453 T1 Pack-Resonance han_tam load == 204")
	var fit_trim := colonies.evaluate_overload_trim(c, sh)
	assert_false(bool(fit_trim.overloaded), "255 + 204 == 459 fits B_swarm without overload")
	assert_eq(int(fit_trim.total_load), 459, "total_load == 459")

	# Realm adequacy gate: QR (r_b=0) kim wolf must NOT resonate with T2 (tier=2, needs r_b >= 1) thiet_khai.
	var c_gate := _make_owner(gd, db, 1, 1, 60)
	_add_owned_beast(db, c_gate, "Ấu Lang", 0, "wolf_hound", "kim", 90)
	var col_t2_gate := _make_colony("c_t2", "thiet_khai", 2, 100, "maintain", 100, false)
	assert_false(colonies.has_pack_resonance(c_gate, col_t2_gate), "QR (r=0) beast fails realm adequacy gate for T2 colony")

	# Overload Trim: two colonies on FE owner with B_swarm=120:
	# k=0: T1 thiet_khai (unit_load=0.5), deploy_count=200 -> load=100
	# k=1: T2 bich_doc (same-realm CF owner or FE +1: use CF owner r=2 so unit_load=1.0, N_deploy_min[2]=30), deploy_count=60 -> load=60
	# Total load=160 > B_swarm=120 -> excess=40 -> k=1 target_load=20 -> new_n=20 < N_deploy_min[2]=30 -> ZEROED!
	var c_ov := _make_owner(gd, db, 2, 0, 50)
	var sh_ov := StatSheet.build(c_ov, gd, db, null)
	var col_p := _make_colony("col_p", "thiet_khai", 1, 200, "maintain", 200)
	var col_s := _make_colony("col_s", "bich_doc", 2, 60, "maintain", 60)
	c_ov.insect_colonies = [col_p, col_s]
	var ov_res := colonies.evaluate_overload_trim(c_ov, sh_ov, {"budget_override": 120})
	assert_true(bool(ov_res.overloaded), "160 > 120 triggers Overload Trim")
	assert_eq(int(ov_res.n_eff_by_id["col_p"]), 200, "primary k=0 keeps full 200")
	assert_eq(int(ov_res.n_eff_by_id["col_s"]), 0, "secondary k=1 trimmed to 20 < N_deploy_min(30) is zeroed to 0")
	assert_eq(int(ov_res.load_by_id["col_s"]), 0, "zeroed secondary has load == 0")
	assert_eq(int(col_s.deploy_count), 60, "saved deploy_count on secondary is NEVER mutated by Overload Trim")
	assert_true(bool(ov_res.trims[0].zeroed_stump), "trim record marks zeroed_stump == true")

	# Sole / primary k=0 colony trimmed below N_deploy_min[2]=30 keeps N_eff,0 > 0 (direct strikes preserved, payload_scale == 0).
	c_ov.insect_colonies = [col_s]
	var sole_res := colonies.evaluate_overload_trim(c_ov, sh_ov, {"budget_override": 15})
	assert_true(bool(sole_res.overloaded), "60 > 15 triggers Overload Trim on sole colony")
	assert_eq(int(sole_res.n_eff_by_id["col_s"]), 15, "sole/primary k=0 trimmed below N_deploy_min(30) keeps N_eff == 15 > 0")
	assert_eq(int(col_s.deploy_count), 60, "saved deploy_count on primary is NEVER mutated")
	var sole_metrics := colonies.evaluate_swarm_combat_metrics(c_ov, sh_ov, {"budget_override": 15})
	assert_near(float(sole_metrics.by_id["col_s"].payload_scale), 0.0, 1e-9, "sub-N_deploy_min primary has payload_scale == 0.0")
	assert_true(float(sole_metrics.by_id["col_s"].c_comp_base) > 0.0, "sub-N_deploy_min primary retains positive direct strike")


# --- AC-2: Care Modes, prepaid_feed_lt Wake Offset, Unpaid Shocks, Dormancy & Cull/Disband --

func test_ac2_wake_prepaid_offset_midseason_cull_and_breed_target() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var colonies := ColonyKeeper.new(gd, db)
	var c := _make_owner(gd, db, 1, 0, 50)
	c.linh_thach = 500
	var ledger := _setup_continent_ledger(db, c)
	var sh := StatSheet.build(c, gd, db, null)

	# Dormant T1 colony count=120 -> swarm_feed_season=15, maintain_feed=ceil(0.35*15)=6.
	var col := _make_colony("col_wake", "thiet_khai", 1, 120, "dormant", 120)
	c.insect_colonies = [col]
	assert_eq(colonies.swarm_feed_season(c, col), 15, "T1 count=120 swarm_feed_season == 15")
	assert_eq(colonies.maintain_feed(c, col), 6, "T1 count=120 maintain_feed == 6")

	# Waking dormant -> maintain burns 6 LT upfront via craft_fuel and locks re-hibernation.
	var w_res := colonies.set_colony_mode(c, "col_wake", "maintain")
	assert_true(bool(w_res.ok), "wake dormant -> maintain succeeds")
	assert_eq(int(w_res.wake_fee_paid), 6, "wake burns maintain_feed == 6 LT")
	assert_eq(int(col.prepaid_feed_lt), 6, "prepaid_feed_lt == 6")
	assert_eq(c.linh_thach, 494, "purse reduced by 6 LT")
	assert_near(float(ledger.season_check().gap), 0.0, 1e-6, "Formula H conservation |gap| == 0 on wake")

	var lock_res := colonies.set_colony_mode(c, "col_wake", "dormant")
	assert_false(bool(lock_res.ok), "returning to dormant blocked while prepaid_feed_lt > 0")
	assert_eq(str(lock_res.reason), "prepaid_lock", "reason == prepaid_lock")

	# Mid-season cull drops count 120 -> 20 so new maintain_feed = ceil(0.35 * ceil(15 * 20/120)) = ceil(0.35 * 3) = 2 < prepaid 6.
	var cull_res := colonies.cull_colony(c, "col_wake", 20)
	assert_true(bool(cull_res.ok), "cull 120 -> 20 succeeds")
	assert_eq(int(cull_res.refund_lt), 0, "cull refunds 0 LT")
	assert_eq(int(col.deploy_count), 20, "deploy_count clamped to 20")
	assert_eq(c.linh_thach, 494, "purse unchanged after cull (0 refund)")
	assert_eq(colonies.maintain_feed(c, col), 2, "culled maintain_feed == 2 < prepaid 6")

	# Step 13b bills max(0, 2 - 6) == 0 with 0 negative refund and clears prepaid_feed_lt.
	var tick_res := colonies.tick_colony(c, sh, col)
	assert_true(bool(tick_res.paid), "Step 13b maintain succeeds via prepaid offset")
	assert_eq(int(tick_res.stone_paid), 0, "Step 13b bills 0 LT (no double-billing)")
	assert_eq(c.linh_thach, 494, "0 negative refund on purse")
	assert_eq(int(col.prepaid_feed_lt), 0, "prepaid_feed_lt cleared after Step 13b")

	# Now returning to dormant is allowed again.
	assert_true(bool(colonies.set_colony_mode(c, "col_wake", "dormant").ok), "dormant allowed after Step 13b")

	# breed_target auto-switches mode -> "maintain" when reached.
	var col_bt := _make_colony("col_bt", "bich_doc", 0, 50, "breed", 50)
	col_bt["breed_target"] = 55
	col_bt["diet_credit"] = 20.0
	c.insect_colonies.append(col_bt)
	var bt_tick := colonies.tick_colony(c, sh, col_bt)
	assert_true(bool(bt_tick.paid), "breed tick succeeds via diet_credit")
	assert_eq(int(col_bt.count), 58, "50 -> 58 exceeds breed_target 55")
	assert_eq(str(col_bt.mode), "maintain", "breed hitting breed_target auto-switches to maintain")
	assert_true(bool(bt_tick.crossed_breed_target), "crossed_breed_target rising-edge flag true")


func test_ac2_unpaid_shocks_dormant_decay_cull_guards_and_disband() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var colonies := ColonyKeeper.new(gd, db)
	var c := _make_owner(gd, db, 1, 0, 50)
	c.linh_thach = 0
	var sh := StatSheet.build(c, gd, db, null)

	# Same-realm unpaid shock: -10%, 0 Heart Demon, forced dormant, 0 stones spent.
	var col_same := _make_colony("col_same", "thiet_khai", 1, 100, "maintain", 100)
	col_same["prepaid_feed_lt"] = 2
	c.insect_colonies = [col_same]
	var r_same := colonies.tick_colony(c, sh, col_same)
	assert_true(bool(r_same.unpaid), "same-realm maintain unpaid")
	assert_eq(str(r_same.shock), "hunger_shock", "same-realm triggers hunger_shock")
	assert_eq(int(col_same.count), 90, "same-realm unpaid culls 10% (100 -> 90)")
	assert_eq(int(col_same.deploy_count), 90, "deploy_count clamped to 90")
	assert_eq(str(col_same.mode), "dormant", "forced to dormant")
	assert_eq(int(col_same.prepaid_feed_lt), 0, "prepaid_feed_lt reset to 0")
	assert_near(c.tam_ma, 0.0, 1e-6, "0 Heart Demon on same-realm unpaid")

	# +1 realm unpaid shock: verify 2.0x stones AND 2.0x V_diet_season, -15%, exact +5 Heart Demon, forced dormant.
	var col_cross := _make_colony("col_cross", "thiet_khai", 2, 300, "breed", 300)
	col_cross["diet_credit"] = 50.0
	c.insect_colonies = [col_cross]
	assert_eq(colonies.swarm_feed_season(c, col_cross), 220, "+1 realm T2 count=300 swarm_feed_season == 2.0 * 110 == 220")
	assert_eq(colonies.v_diet_season(c, col_cross), 380, "+1 realm T2 count=300 V_diet_season == 2.0 * 190 == 380")
	var r_cross := colonies.tick_colony(c, sh, col_cross)
	assert_true(bool(r_cross.unpaid), "+1 realm unpaid")
	assert_eq(str(r_cross.shock), "swarm_backlash", "+1 realm triggers swarm_backlash")
	assert_eq(int(col_cross.count), 255, "+1 realm unpaid culls 15% (300 -> 255)")
	assert_eq(int(col_cross.deploy_count), 255, "deploy_count clamped to 255")
	assert_near(float(col_cross.diet_credit), 50.0, 1e-6, "0 diet_credit consumed on unpaid failure")
	assert_near(c.tam_ma, 5.0, 1e-6, "+1 realm unpaid adds exact +5 Heart Demon")
	assert_eq(str(col_cross.mode), "dormant", "forced to dormant")

	# Dormant decay: 0 decay during grace 1..8, -5% starting season 9 when not has_active_pen & not heirloom_locked.
	var col_d := _make_colony("col_d", "bich_doc", 0, 100, "dormant", 100)
	c.insect_colonies = [col_d]
	for s in 8:
		var dt := colonies.tick_colony(c, sh, col_d)
		assert_false(bool(dt.decayed), "no decay on dormant season %d (<= 8)" % (s + 1))
	assert_eq(int(col_d.count), 100, "count stays 100 across 8 grace seasons")
	assert_eq(int(col_d.dormant_seasons), 8, "dormant_seasons == 8")

	# Season 9 without pen -> -5% decay (100 -> 95).
	var dt9 := colonies.tick_colony(c, sh, col_d)
	assert_true(bool(dt9.decayed), "decays on dormant season 9 without pen")
	assert_eq(int(col_d.count), 95, "100 -> 95 (-5%)")
	assert_eq(int(col_d.deploy_count), 95, "deploy_count clamped to 95")

	# Active pen protects dormant colony even when away from home!
	_setup_abode_pen(db, c.id, "l_home", 1)
	c.location_id = "l_far_away"
	assert_true(BeastKeeper.has_active_pen(gd, db, c), "has_active_pen true while away from home")
	var dt10 := colonies.tick_colony(c, sh, col_d)
	assert_false(bool(dt10.decayed), "0 decay when has_active_pen == true even away from home")
	assert_eq(int(col_d.count), 95, "count stays 95 under active pen")

	# Clamp count >= 1 under decay without pen.
	_setup_abode_pen(db, c.id, "l_home", 1, true)
	col_d["count"] = 1
	col_d["deploy_count"] = 1
	colonies.tick_colony(c, sh, col_d)
	assert_eq(int(col_d.count), 1, "dormant decay clamps count >= 1")

	# heirloom_locked pauses dormant_seasons and prevents decay without pen.
	var col_hl := _make_colony("col_hl", "bich_doc", 3, 100, "dormant", 0)
	col_hl["heirloom_locked"] = true
	c.insect_colonies = [col_hl]
	for _s in 10:
		var hlt := colonies.tick_colony(c, sh, col_hl)
		assert_false(bool(hlt.decayed), "heirloom_locked never decays")
	assert_eq(int(col_hl.dormant_seasons), 0, "heirloom_locked pauses dormant_seasons at 0")
	assert_eq(int(col_hl.count), 100, "heirloom_locked count stays 100")
	assert_false(bool(colonies.set_colony_mode(c, "col_hl", "maintain").ok), "cannot wake heirloom_locked colony")

	# cull_colony / disband_colony refusals and 0 refund.
	var col_cd := _make_colony("col_cd", "bich_doc", 0, 20, "maintain", 20)
	c.insect_colonies = [col_cd]
	c.linh_thach = 100
	assert_false(bool(colonies.cull_colony(c, "col_cd", 50).ok), "cull_colony(50) on count=20 refused")
	assert_false(bool(colonies.cull_colony(c, "col_cd", 20).ok), "cull_colony(20) on count=20 refused")
	assert_false(bool(colonies.cull_colony(c, "col_cd", 0).ok), "cull_colony(0) refused")
	var ok_cull := colonies.cull_colony(c, "col_cd", 10)
	assert_true(bool(ok_cull.ok), "cull_colony(10) on count=20 succeeds")
	assert_eq(int(col_cd.count), 10, "count == 10")
	assert_eq(int(col_cd.deploy_count), 10, "deploy_count == 10")
	assert_eq(int(ok_cull.refund_lt), 0, "cull refunds 0 stones")
	assert_eq(c.linh_thach, 100, "purse unchanged after cull")

	var ok_dis := colonies.disband_colony(c, "col_cd")
	assert_true(bool(ok_dis.ok), "disband_colony succeeds")
	assert_eq(int(ok_dis.refund_lt), 0, "disband refunds 0 stones")
	assert_eq(c.insect_colonies.size(), 0, "colony removed")
	assert_eq(c.linh_thach, 100, "purse unchanged after disband")


# --- AC-3: Auto-Feed diet_credit, Rare/Aged-Herb Guard, Herb Credit & 3.5x Substitute -------

func test_ac3_pinned_bich_doc_autofeed_season1_season2_substitute_and_aged_herb_guard() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var colonies := ColonyKeeper.new(gd, db)
	var items := ItemFactory.new(gd)

	# Pinned T0 bich_doc fixture: L=0, Moc=0, pen=0, craft:beasts=false, companion_health_pct=0 -> feed_cut=0.
	var c := _make_owner(gd, db, 0, 0, 50, {})
	c.linh_thach = 200
	var ledger := _setup_continent_ledger(db, c)
	var sh := StatSheet.build(c, gd, db, null)
	var col := _make_colony("col_bd", "bich_doc", 0, 50, "breed", 50)
	c.insect_colonies = [col]

	assert_eq(colonies.swarm_feed_season(c, col), 3, "Season 1 swarm_feed_season == 3")
	assert_eq(colonies.v_diet_season(c, col), 12, "Season 1 V_diet_season == 12")

	# Populate all 5 protected/oversized items + 1 ordinary 50-LT linh_moc_tam.
	var h_planted: Dictionary = items.herb("ngung_khi_thao", 5.0)
	h_planted["owner_id"] = c.id
	h_planted["plot"] = 0
	var id_planted: String = db.add("items", h_planted)

	var m_bound: Dictionary = items.material("linh_moc_tam", 1)
	m_bound["owner_id"] = c.id
	m_bound["bound"] = true
	var id_bound: String = db.add("items", m_bound)

	var h_bt: Dictionary = items.herb("hoang_tinh_sam", 10.0)
	h_bt["owner_id"] = c.id
	var id_bt: String = db.add("items", h_bt)

	var h_rare: Dictionary = items.herb("van_nien_moc_linh", 100.0)
	h_rare["owner_id"] = c.id
	var id_rare: String = db.add("items", h_rare)
	assert_eq(items.value_of(h_rare), 400, "100-yr van_nien_moc_linh held_value == 400")

	var h_aged100: Dictionary = items.herb("xich_huyet_dang", 100.0)
	h_aged100["owner_id"] = c.id
	var id_aged100: String = db.add("items", h_aged100)
	assert_eq(items.value_of(h_aged100), 864, "100-yr xich_huyet_dang held_value == 864")

	var m_ok: Dictionary = items.material("linh_moc_tam", 1)
	m_ok["owner_id"] = c.id
	var id_ok: String = db.add("items", m_ok)

	# Season 1: skips all 5 protected items, consumes linh_moc_tam (50), caps diet_credit == 24, bills 3 LT, grows 50 -> 58.
	var s1 := colonies.tick_colony(c, sh, col)
	assert_true(bool(s1.paid), "Season 1 breed succeeds")
	assert_true(db.get_record("items", id_ok).is_empty(), "ordinary linh_moc_tam consumed")
	assert_false(db.get_record("items", id_planted).is_empty(), "planted herb skipped")
	assert_false(db.get_record("items", id_bound).is_empty(), "bound material skipped")
	assert_false(db.get_record("items", id_bt).is_empty(), "breakthrough herb skipped")
	assert_false(db.get_record("items", id_rare).is_empty(), "400-LT van_nien_moc_linh skipped")
	assert_false(db.get_record("items", id_aged100).is_empty(), "100-yr xich_huyet_dang skipped")
	assert_near(float(col.diet_credit), 24.0, 1e-6, "diet_credit capped at 2 * 12 == 24")
	assert_eq(int(s1.stone_paid), 3, "Season 1 bills 3 LT")
	assert_eq(c.linh_thach, 197, "purse 200 -> 197")
	assert_eq(int(col.count), 58, "Season 1 grows 50 -> 58")
	assert_near(float(ledger.season_check().gap), 0.0, 1e-6, "Formula H conservation |gap| == 0")

	# Season 2 (empty eligible inventory): V_diet=14, swarm_feed=4, diet_credit: 24 -> 10, bills 4 LT, grows 58 -> 67.
	var s2 := colonies.tick_colony(c, sh, col)
	assert_true(bool(s2.paid), "Season 2 breed succeeds via diet_credit")
	assert_eq(int(s2.v_diet_season), 14, "Season 2 V_diet_season == 14")
	assert_eq(int(s2.stone_paid), 4, "Season 2 bills 4 LT base stones (0 diet stones)")
	assert_near(float(col.diet_credit), 10.0, 1e-6, "Season 2 diet_credit: 24 -> 10")
	assert_eq(int(col.count), 67, "Season 2 grows 58 -> 67")
	assert_eq(c.linh_thach, 193, "purse 197 -> 193")

	# Fresh count=50 bich_doc with empty inventory & stone_substitute=true bills 3 + ceil(3.5 * 12) = 45 LT atomically.
	var c_sub := _make_owner(gd, db, 0, 0, 50, {})
	c_sub.linh_thach = 100
	var sh_sub := StatSheet.build(c_sub, gd, db, null)
	var col_sub := _make_colony("col_sub", "bich_doc", 0, 50, "breed", 50)
	col_sub["stone_substitute"] = true
	c_sub.insect_colonies = [col_sub]
	var r_sub := colonies.tick_colony(c_sub, sh_sub, col_sub)
	assert_true(bool(r_sub.paid), "stone_substitute succeeds with 100 LT")
	assert_eq(int(r_sub.stone_paid), 45, "AC-SB-17: stone_due == 3 + 42 == 45 LT")
	assert_eq(c_sub.linh_thach, 55, "purse 100 -> 55")

	# 60-yr xich_huyet_dang -> held_value=54 (eligible), credits strictly 45 (not 54): diet_credit = min(24, 45-12) = 24.
	var c_h60 := _make_owner(gd, db, 0, 0, 50, {})
	c_h60.linh_thach = 50
	var sh_h60 := StatSheet.build(c_h60, gd, db, null)
	var col_h60 := _make_colony("col_h60", "bich_doc", 0, 50, "breed", 50)
	c_h60.insect_colonies = [col_h60]
	var h60: Dictionary = items.herb("xich_huyet_dang", 60.0)
	h60["owner_id"] = c_h60.id
	var id_h60: String = db.add("items", h60)
	assert_eq(items.value_of(h60), 54, "60-yr xich_huyet_dang held_value == 54")
	assert_eq(BeastKeeper.herb_credit(gd, h60), 45, "60-yr xich_huyet_dang herb_credit == 45")
	var plan60 := colonies.plan_auto_feed(c_h60, col_h60)
	assert_near(float(plan60.matched_value), 45.0, 1e-6, "60-yr xich_huyet_dang credits strictly 45")
	var r_h60 := colonies.tick_colony(c_h60, sh_h60, col_h60)
	assert_true(bool(r_h60.paid), "60-yr xich_huyet_dang feeds colony")
	assert_true(db.get_record("items", id_h60).is_empty(), "60-yr herb consumed")

	# 10-yr xich_huyet_dang -> held_value=23 (eligible), credits strictly 22 (not 45): diet_credit = 22 - 12 = 10.
	var c_h10 := _make_owner(gd, db, 0, 0, 50, {})
	c_h10.linh_thach = 50
	var sh_h10 := StatSheet.build(c_h10, gd, db, null)
	var col_h10 := _make_colony("col_h10", "bich_doc", 0, 50, "breed", 50)
	c_h10.insect_colonies = [col_h10]
	var h10: Dictionary = items.herb("xich_huyet_dang", 10.0)
	h10["owner_id"] = c_h10.id
	var id_h10: String = db.add("items", h10)
	assert_eq(items.value_of(h10), 23, "10-yr xich_huyet_dang held_value == 23")
	assert_eq(BeastKeeper.herb_credit(gd, h10), 22, "10-yr xich_huyet_dang herb_credit == 22")
	var r_h10 := colonies.tick_colony(c_h10, sh_h10, col_h10)
	assert_true(bool(r_h10.paid), "10-yr xich_huyet_dang feeds colony")
	assert_true(db.get_record("items", id_h10).is_empty(), "10-yr herb consumed")
	assert_near(float(col_h10.diet_credit), 10.0, 1e-6, "diet_credit == 22 - 12 == 10 (proving 22 credit, not 45)")

	# T2 bich_doc (count=600, V_diet=380, 3*V_diet=1140 > 864) STILL skips 100-yr xich_huyet_dang via herb-ratio guard (864 > 2*45=90).
	var c_t2 := _make_owner(gd, db, 2, 0, 50, {})
	c_t2.linh_thach = 1000
	var col_t2 := _make_colony("col_t2", "bich_doc", 2, 600, "breed", 600)
	c_t2.insect_colonies = [col_t2]
	var h100_t2: Dictionary = items.herb("xich_huyet_dang", 100.0)
	h100_t2["owner_id"] = c_t2.id
	var id_h100_t2: String = db.add("items", h100_t2)
	assert_eq(colonies.v_diet_season(c_t2, col_t2), 380, "T2 count=600 V_diet_season == 380")
	var plan_t2 := colonies.plan_auto_feed(c_t2, col_t2)
	assert_true(Array(plan_t2.skipped_rare_aged).has(id_h100_t2), "T2 herb-ratio guard skips 100-yr xich_huyet_dang")
	assert_false(bool(plan_t2.can_pay), "cannot pay without other diet items")

	# Edge case: failed atomic check with stone_substitute == false consumes 0 items, 0 stones, 0 diet_credit.
	var c_fail := _make_owner(gd, db, 0, 0, 50, {})
	c_fail.linh_thach = 50
	var sh_fail := StatSheet.build(c_fail, gd, db, null)
	var col_fail := _make_colony("col_fail", "bich_doc", 0, 50, "breed", 50)
	col_fail["diet_credit"] = 5.0 # need = 7; provide only 2-LT ngung_khi_thao -> shortfall = 5!
	c_fail.insect_colonies = [col_fail]
	var h_small: Dictionary = items.herb("ngung_khi_thao", 1.0)
	h_small["owner_id"] = c_fail.id
	var id_small: String = db.add("items", h_small)
	var r_fail := colonies.tick_colony(c_fail, sh_fail, col_fail)
	assert_true(bool(r_fail.unpaid), "shortfall with stone_substitute == false fails atomically")
	assert_false(db.get_record("items", id_small).is_empty(), "0 items consumed on atomic failure")
	assert_near(float(col_fail.diet_credit), 5.0, 1e-6, "0 diet_credit consumed on atomic failure")
	assert_eq(c_fail.linh_thach, 50, "0 stones deducted on atomic failure")


# --- AC-4: Deterministic Devouring Evolution, evolved_this_season Skip & Swarm Sovereign ----

func test_ac4_devouring_evolution_sovereign_persistence_pity_and_payload_monotonicity() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var colonies := ColonyKeeper.new(gd, db)
	var items := ItemFactory.new(gd)

	# Awake T1 bich_doc (count=250, deploy_count=250, owner.realm_index=2, khi_van=50).
	var c := _make_owner(gd, db, 2, 0, 60, {"tho": 50.0})
	c.thien_phu["khi_van"] = 50
	c.linh_thach = 50000
	var ledger := _setup_continent_ledger(db, c)
	var sh := StatSheet.build(c, gd, db, null)

	var col := _make_colony("col_evo", "bich_doc", 1, 250, "breed", 250, false)
	c.insect_colonies = [col]

	# Pre-evolution payload_scale at T1 N=250 on r_owner=2: 0.5148 ± 1e-4.
	var pay_before: float = ColonyKeeper.single_colony_payload_scale(gd, 1, 250, 2, false, false)
	assert_near(pay_before, 0.5148, 1e-4, "AC-SB-08: pre-evolution T1 N=250 payload_scale == 0.5148")

	# Prepare valid T2 evolution materials: V_evolve[2]=320, min_rarity[2]=3.
	# huyen_hoang_thach (base_value=60, rarity=3 -> ItemRarity.of=4 >= 3) x 6 = 360 >= 320.
	var m_evo := items.material("huyen_hoang_thach", 6)
	m_evo["owner_id"] = c.id
	var id_m_evo: String = db.add("items", m_evo)
	assert_true(ItemRarity.of(gd, m_evo) >= 3, "huyen_hoang_thach has ItemRarity >= 3")

	# Test refusals in 0 seasons (dormant, forbidden material, bound, reserved, planted, breakthrough, wrong kind).
	col["mode"] = "dormant"
	var ref_dorm := colonies.evolve_swarm(c, sh, "col_evo", [{"id": id_m_evo, "qty": 6}], {"game_seed": 42, "season_index": 5, "roll_override": 0.0})
	assert_false(bool(ref_dorm.ok), "dormant colony refused")
	assert_eq(int(ref_dorm.seasons_spent), 0, "0 seasons on dormant refusal")
	assert_eq(str(ref_dorm.reason), "colony_dormant", "reason == colony_dormant")
	col["mode"] = "breed"

	var m_forb := items.material("linh_thach_khoang", 10)
	m_forb["owner_id"] = c.id
	var id_forb: String = db.add("items", m_forb)
	assert_eq(str(colonies.evolve_swarm(c, sh, "col_evo", [{"id": id_forb, "qty": 10}]).reason), "forbidden_material", "linh_thach_khoang refused")

	var m_bnd := items.material("huyen_hoang_thach", 4)
	m_bnd["owner_id"] = c.id
	m_bnd["bound"] = true
	var id_bnd: String = db.add("items", m_bnd)
	assert_eq(str(colonies.evolve_swarm(c, sh, "col_evo", [{"id": id_bnd, "qty": 4}]).reason), "bound_item", "bound item refused")

	var m_res := items.material("huyen_hoang_thach", 4)
	m_res["owner_id"] = c.id
	m_res["reserved"] = true
	var id_res: String = db.add("items", m_res)
	assert_eq(str(colonies.evolve_swarm(c, sh, "col_evo", [{"id": id_res, "qty": 4}]).reason), "reserved_item", "reserved item refused")

	var h_pl := items.herb("van_nien_moc_linh", 100.0)
	h_pl["owner_id"] = c.id
	h_pl["plot"] = 0
	var id_pl: String = db.add("items", h_pl)
	assert_eq(str(colonies.evolve_swarm(c, sh, "col_evo", [id_pl]).reason), "planted_herb", "planted herb refused")

	var h_bt := items.herb("kim_tuy_qua", 50.0)
	h_bt["owner_id"] = c.id
	var id_bt: String = db.add("items", h_bt)
	assert_eq(str(colonies.evolve_swarm(c, sh, "col_evo", [id_bt]).reason), "breakthrough_herb", "breakthrough main herb refused")

	var p_bad := items.pill("tu_khi_dan", 2, 10)
	p_bad["owner_id"] = c.id
	var id_pill: String = db.add("items", p_bad)
	assert_eq(str(colonies.evolve_swarm(c, sh, "col_evo", [{"id": id_pill, "qty": 10}]).reason), "invalid_kind", "non-material/herb refused")

	# Immature herb credit verification in validate_evolve_materials: 10-yr xich_huyet_dang (rarity=3) credits 22 (not 45).
	var h_imm := items.herb("xich_huyet_dang", 10.0)
	h_imm["owner_id"] = c.id
	var id_imm: String = db.add("items", h_imm)
	var v_imm := colonies.validate_evolve_materials(c, col, 2, [id_imm])
	assert_false(bool(v_imm.ok), "single 10-yr xich_huyet_dang insufficient for 320")
	assert_eq(int(v_imm.v_total), 22, "immature 10-yr herb credits strictly 22 in evolve_swarm")

	# Success + Sovereign awakening (u=0.0, v=0.0): tier=2, count=50, deploy_count=50, sovereign=true, evolved_this_season=true.
	var evo_ok := colonies.evolve_swarm(c, sh, "col_evo", [{"id": id_m_evo, "qty": 6}], {
		"game_seed": 42,
		"season_index": 5,
		"roll_override": 0.0,
		"sovereign_roll_override": 0.0,
	})
	assert_true(bool(evo_ok.ok) and bool(evo_ok.success), "T1 -> T2 evolution succeeds")
	assert_eq(int(evo_ok.seasons_spent), 1, "spends 1 season")
	assert_eq(str(evo_ok.stream_key), "42:swarm_evolve:5:col_evo:2", "exact evolve keyed stream")
	assert_eq(str(evo_ok.sovereign_stream_key), "42:swarm_sovereign:5:col_evo:2", "exact sovereign keyed stream")
	assert_true(bool(evo_ok.sovereign_rolled) and bool(evo_ok.sovereign_awakened), "sovereign rolled & awakened")
	assert_eq(int(col.tier), 2, "tier == 2")
	assert_eq(int(col.count), 50, "80% cull: 250 -> 50")
	assert_eq(int(col.deploy_count), 50, "deploy_count clamped to 50")
	assert_true(bool(col.sovereign), "sovereign == true")
	assert_true(bool(col.evolved_this_season), "evolved_this_season == true")
	assert_near(float(col.evolve_insight_pp), 0.0, 1e-6, "insight cleared to 0")
	assert_near(float(ledger.season_check().gap), 0.0, 1e-6, "Formula H conservation |gap| == 0")

	# Post-cull upgrade check: 0.5148 -> 0.5341 (pre-sovereign) / 0.6143 (with sovereign).
	var pay_pre_sov: float = ColonyKeeper.single_colony_payload_scale(gd, 2, 50, 2, false, false)
	var pay_with_sov: float = ColonyKeeper.single_colony_payload_scale(gd, 2, 50, 2, true, false)
	assert_near(pay_pre_sov, 0.5341, 1e-4, "AC-SB-08: post-cull pre-sovereign payload_scale == 0.5341")
	assert_near(pay_with_sov, 0.6143, 1e-4, "AC-SB-08: post-cull with sovereign payload_scale == 0.6143")
	var live_m := colonies.evaluate_swarm_combat_metrics(c, sh)
	assert_near(float(live_m.by_id["col_evo"].payload_scale), 0.6143, 1e-4, "live metrics match 0.6143")

	# Same-turn Step 13b skips upkeep billing even with 0 stones & empty diet inventory, clearing evolved_this_season.
	var saved_lt: int = c.linh_thach
	c.linh_thach = 0
	var skip_tick := colonies.tick_colony(c, sh, col)
	assert_true(bool(skip_tick.skipped), "evolved_this_season skips same-turn Step 13b")
	assert_eq(str(skip_tick.skip_reason), "evolved_this_season", "skip_reason == evolved_this_season")
	assert_false(bool(col.evolved_this_season), "evolved_this_season cleared after Step 13b")
	assert_eq(int(col.count), 50, "count untouched by skipped Step 13b")
	c.linh_thach = saved_lt

	# Subsequent T2 -> T3 (+1 realm above CF r=2) preserves sovereign == true WITHOUT re-rolling!
	col["count"] = 600
	col["deploy_count"] = 600
	# V_evolve[3]=1100, min_rarity[3]=4 -> hau_tho_tinh (rarity=4, base_value=180) x 7 = 1260 >= 1100.
	var m_t3 := items.material("hau_tho_tinh", 7)
	m_t3["owner_id"] = c.id
	var id_m_t3: String = db.add("items", m_t3)
	var evo_t3 := colonies.evolve_swarm(c, sh, "col_evo", [{"id": id_m_t3, "qty": 7}], {
		"game_seed": 42,
		"season_index": 10,
		"roll_override": 0.0,
		"sovereign_roll_override": 0.999,
	})
	assert_true(bool(evo_t3.ok) and bool(evo_t3.success), "T2 -> T3 (+1 realm) evolution succeeds")
	assert_eq(int(col.tier), 3, "tier == 3")
	assert_eq(int(col.count), 120, "80% cull: 600 -> 120")
	assert_true(bool(col.sovereign), "sovereign permanently preserved across T2 -> T3")
	assert_false(bool(evo_t3.sovereign_rolled), "sovereign NOT re-rolled when already sovereign")
	assert_eq(int(evo_t3.draws), 1, "only 1 roll (no sovereign re-roll)")

	# Failure path (u=0.999): 40% cull (250 -> 150), deploy_count=150, evolved_this_season=true, insight 10 -> 20 -> 30 -> 30.
	var col_f := _make_colony("col_fail", "thiet_khai", 1, 250, "breed", 250, false)
	c.insect_colonies.append(col_f)
	var expected_ins := [10.0, 20.0, 30.0, 30.0]
	for i in 4:
		col_f["count"] = 250
		col_f["deploy_count"] = 250
		col_f["evolved_this_season"] = false
		var mf := items.material("tu_kim_sa", 2)
		mf["owner_id"] = c.id
		var id_mf: String = db.add("items", mf)
		var fr := colonies.evolve_swarm(c, sh, "col_fail", [{"id": id_mf, "qty": 2}], {
			"game_seed": 99,
			"season_index": 20 + i,
			"roll_override": 0.999,
		})
		assert_true(bool(fr.ok) and not bool(fr.success), "failure run %d returns ok=true, success=false" % i)
		assert_eq(int(col_f.tier), 1, "tier unchanged on failure")
		assert_eq(int(col_f.count), 150, "40% cull: 250 -> 150")
		assert_eq(int(col_f.deploy_count), 150, "deploy_count clamped to 150")
		assert_true(bool(col_f.evolved_this_season), "evolved_this_season == true on failure")
		assert_near(float(col_f.evolve_insight_pp), expected_ins[i], 1e-6, "pity insight == %.0f pp" % expected_ins[i])

	# p_sovereign bounds at khi_van = -500 and +1000.
	assert_near(ColonyKeeper.sovereign_chance_from_values(gd, 2, -500.0), 0.05, 1e-6, "p_sovereign clamps to floor 0.05")
	assert_near(ColonyKeeper.sovereign_chance_from_values(gd, 2, 1000.0), 0.50, 1e-6, "p_sovereign clamps to ceil 0.50")
	assert_near(ColonyKeeper.sovereign_chance_from_values(gd, 2, 50.0), 0.25, 1e-6, "p_sovereign at target_t=2, khi_van=50 == 0.25")

	# AC-SB-20: T4 full-budget (B_swarm=15,000, N_eff=3,750) payload_scale == 1.2929 ± 1e-3 exceeds T0 (N_eff=60,000):
	# (a) Pre-A4 reference U table ([6.31, 15.85, 39.81, 100.0, 251.19]): 1.2929 vs 0.3004 -> exact 4.30x.
	var u_ref := [6.31, 15.85, 39.81, 100.0, 251.19]
	var p_t4_ref: float = ColonyKeeper.single_colony_payload_scale(gd, 4, 3750, 4, false, false, u_ref)
	var p_t0_ref: float = ColonyKeeper.single_colony_payload_scale(gd, 0, 60000, 4, false, false, u_ref)
	assert_near(p_t4_ref, 1.2929, 1e-3, "AC-SB-20: T4 full-budget payload_scale == 1.2929")
	assert_near(p_t0_ref, 0.3004, 1e-3, "AC-SB-20 (pre-A4 U[4]=251.19): T0 full-budget payload_scale == 0.3004")
	assert_near(p_t4_ref / p_t0_ref, 4.30, 0.02, "AC-SB-20: T4 exceeds T0 by 4.30x")

	# (b) Live combat_engine.json U table (Locked Ruling A4 Option B U[4]=1758.33): T4 == 1.2929 vs T0 == 0.0429 (> 30x > 4.30x).
	var p_t4_live: float = ColonyKeeper.single_colony_payload_scale(gd, 4, 3750, 4, false, false)
	var p_t0_live: float = ColonyKeeper.single_colony_payload_scale(gd, 0, 60000, 4, false, false)
	assert_near(p_t4_live, 1.2929, 1e-3, "AC-SB-20 (live U): T4 full-budget payload_scale == 1.2929")
	assert_true(p_t4_live / p_t0_live > 4.30, "AC-SB-20 (live U): T4 strictly exceeds T0 by > 4.30x")


func test_ac1_to_ac4_hatched_skip_autofeed_sort_tier_cap_and_keyed_rng_determinism() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var colonies := ColonyKeeper.new(gd, db)
	var items := ItemFactory.new(gd)

	# 1. hatched_this_season skips hatch-turn Step 13b billing even with 0 stones & empty inventory, then clears flag.
	var c := _make_owner(gd, db, 1, 0, 50, {"tho": 40.0})
	c.linh_thach = 0
	var sh := StatSheet.build(c, gd, db, null)
	var brood_id: String = db.add("items", items.insect_brood("bich_doc", 0, {"owner_id": c.id}))
	var hr := colonies.hatch_insect(c, brood_id, {"season_index": 3})
	assert_true(bool(hr.ok), "brood hatches")
	var col: Dictionary = c.insect_colonies[0]
	assert_true(bool(col.hatched_this_season), "hatched_this_season == true")
	var skip_h := colonies.tick_colony(c, sh, col)
	assert_true(bool(skip_h.skipped), "hatched_this_season skips Step 13b")
	assert_eq(str(skip_h.skip_reason), "hatched_this_season", "skip_reason == hatched_this_season")
	assert_false(bool(col.hatched_this_season), "hatched_this_season cleared")
	assert_eq(int(col.count), 20, "count intact at 20 (no Hunger Shock)")

	# 2. Deterministic auto-feed sort: (held_value asc, age asc, item_id asc).
	col["count"] = 50
	var h_older: Dictionary = items.herb("ngung_khi_thao", 1.5) # held_value = round(2*1.05)=2
	h_older["owner_id"] = c.id
	var id_older: String = db.add("items", h_older)
	var h_younger: Dictionary = items.herb("ngung_khi_thao", 1.0) # held_value = 2, age = 1.0 < 1.5
	h_younger["owner_id"] = c.id
	var id_younger: String = db.add("items", h_younger)
	var m_expensive: Dictionary = items.material("linh_moc_tam", 1) # held_value = 50
	m_expensive["owner_id"] = c.id
	var id_exp: String = db.add("items", m_expensive)
	var plan := colonies.plan_auto_feed(c, col)
	assert_eq(Array(plan.picks).size(), 3, "picks 3 items to cover 12 diet value (2 + 2 + 50)")
	assert_eq(str(plan.picks[0].id), id_younger, "sort pick #1: lowest held_value, youngest age")
	assert_eq(str(plan.picks[1].id), id_older, "sort pick #2: same held_value, older age")
	assert_eq(str(plan.picks[2].id), id_exp, "sort pick #3: higher held_value")

	# 3. evolve_swarm refusals on count_too_low and tier_cap (tier >= min(4, owner.realm_index + 1)).
	c.linh_thach = 50000
	var ref_low := colonies.evolve_swarm(c, sh, str(col.id), [id_exp])
	assert_false(bool(ref_low.ok), "count=50 < evolve_min_count[0]=100 refused")
	assert_eq(str(ref_low.reason), "count_too_low", "reason == count_too_low")
	assert_eq(int(ref_low.seasons_spent), 0, "0 seasons on count_too_low")

	col["tier"] = 2 # owner.realm_index=1 -> max allowed tier is 2 -> cannot evolve to T3.
	col["count"] = 700
	var ref_cap := colonies.evolve_swarm(c, sh, str(col.id), [id_exp])
	assert_false(bool(ref_cap.ok), "T2 -> T3 refused for FE owner (tier_cap)")
	assert_eq(str(ref_cap.reason), "tier_cap", "reason == tier_cap")
	assert_eq(int(ref_cap.seasons_spent), 0, "0 seasons on tier_cap")

	# 4. Keyed RNG determinism without roll_override: identical inputs produce identical roll.
	var c_a := _make_owner(gd, db, 1, 0, 50, {"tho": 50.0})
	var c_b := _make_owner(gd, db, 1, 0, 50, {"tho": 50.0})
	c_a.linh_thach = 5000
	c_b.linh_thach = 5000
	var sh_a := StatSheet.build(c_a, gd, db, null)
	var sh_b := StatSheet.build(c_b, gd, db, null)
	c_a.insect_colonies = [_make_colony("col_det", "bich_doc", 0, 100, "breed", 100)]
	c_b.insect_colonies = [_make_colony("col_det", "bich_doc", 0, 100, "breed", 100)]
	var ma := items.material("linh_moc_tam", 2)
	ma["owner_id"] = c_a.id
	var id_ma: String = db.add("items", ma)
	var mb := items.material("linh_moc_tam", 2)
	mb["owner_id"] = c_b.id
	var id_mb: String = db.add("items", mb)
	var ra := colonies.evolve_swarm(c_a, sh_a, "col_det", [{"id": id_ma, "qty": 2}], {"game_seed": 20261130, "season_index": 7})
	var rb := colonies.evolve_swarm(c_b, sh_b, "col_det", [{"id": id_mb, "qty": 2}], {"game_seed": 20261130, "season_index": 7})
	assert_true(bool(ra.ok) and bool(rb.ok), "both keyed runs execute")
	assert_near(float(ra.roll), float(rb.roll), 1e-12, "keyed swarm_evolve roll is bit-identical across runs")
	assert_eq(bool(ra.success), bool(rb.success), "keyed outcome identical")
	assert_near(float(ra.get("sovereign_roll", -1.0)), float(rb.get("sovereign_roll", -1.0)), 1e-12, "keyed swarm_sovereign roll identical")

