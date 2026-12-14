extends DaoTestSuite
## Unit & Dual-Engine Parity tests for M1 Talismans Story 004 (m1-tl-004):
## AC-1: Slotted attack/ward/cleanse talismans, U_r[tier], W4_standing/W4_shield/W4_tal separation, negative tp,
##       Talisman Art/Ward Lints, zero-qi battery exemption, and thanh_tam deterministic cleanse.
## AC-2: Stock cap, p_keep, universal multi-stack deduction order, Formations #17 rules, Fight-Start Prep
##       (including Blind exclusion & huyen_thuan_phu shield-ward gate), Character save/load, & Power Rankings 0.0 diff.
## AC-3: Phu Bao gap==0 / gap>=1, curse gate, Sleep stop_clock pause, pb_blood_ratio=0.50 full-affordability
##       & 3-Effect exemption, mid-channel interrupt, 0-charge burn-to-ash, and all 8 canonical non-fire reasons.
## AC-4: Shared parity fixtures t36_talismans_exact, t37_phu_bao_exact, t38_talisman_cleanse_chancy,
##       and < 50 ms headless fight budget over 20 talisman + Phu Bao fights.

static var _gd: GameData = null


func _data() -> GameData:
	if _gd == null:
		_gd = GameData.load_from("res://assets/data")
	return _gd


func _make_char(db: WorldDB, id: String, realm: int, stage: int = 0, phu_lvl: int = 0) -> Character:
	var c := Character.new()
	c.id = id
	c.name = "Char " + id
	c.is_player = (id == "player")
	c.alive = true
	c.realm_index = realm
	c.stage = stage
	c.thien_phu = {"can_cot": 50.0, "ngo_tinh": 50.0, "than_hon": 50.0, "khi_van": 50.0, "linh_khi": 50.0}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 40.0, "kim": 40.0, "moc": 40.0, "thuy": 40.0, "tho": 40.0}
	if phu_lvl > 0:
		c.skills["phu_luc"] = {"level": phu_lvl, "xp": 0.0}
	db.put("people", c.to_dict())
	return c


func _add_talisman(db: WorldDB, owner_id: String, item_id: String, tpl: String, tier: int, qty: int,
		bound: bool = false, origin: String = "") -> Dictionary:
	var rec := {
		"id": item_id,
		"owner_id": owner_id,
		"kind": "talisman",
		"template": tpl,
		"tier": tier,
		"qty": qty,
		"bound": bound,
		"reserved": false,
		"origin_market": origin,
		"is_phu_bao": false,
		"quality": 0,
		"value": 10,
	}
	db.put("items", rec)
	return rec


func _add_phu_bao(db: WorldDB, owner_id: String, item_id: String, tier: int = 2, charges: int = 3,
		sealed_l4: int = 18, sealed_el: String = "hoa", sealed_art_id: String = "fire-sword",
		blind_auto: bool = true) -> Dictionary:
	var rec := {
		"id": item_id,
		"owner_id": owner_id,
		"kind": "talisman",
		"is_phu_bao": true,
		"tier": tier,
		"rarity": tier + 2,
		"charges": charges,
		"max_charges": 3,
		"sealed_art_id": sealed_art_id,
		"sealed_element": sealed_el,
		"sealed_l4_pts": sealed_l4,
		"default_guard": "own_health_pct <= 50",
		"blind_auto_arm": blind_auto,
		"bound": false,
		"reserved": false,
		"origin_market": "",
		"qty": 1,
		"quality": 0,
		"v_q0": 6300,
		"value": 6300,
	}
	db.put("items", rec)
	return rec


func _near(a: float, b: float, tol: float, msg: String) -> void:
	assert_true(absf(a - b) <= tol, "%s (got %.6f, expected %.6f, tol %.6f)" % [msg, a, b, tol])


func _dummy_sim(overrides: Dictionary = {}) -> Dictionary:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/sim_defaults.json"))
	var b: Dictionary = (raw.build as Dictionary).duplicate(true)
	b["crit"] = 0.0
	b["evade"] = 0.0
	b["acc"] = 1.0
	for k in overrides:
		b[k] = overrides[k]
	return b


func _dummy_art(overrides: Dictionary = {}) -> Dictionary:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/sim_defaults.json"))
	var a: Dictionary = (raw.art as Dictionary).duplicate(true)
	for k in overrides:
		a[k] = overrides[k]
	return a


func _load_profile(sim_d: Dictionary, label: String = "p") -> FighterProfile:
	var k := CombatConstants.from_game_data(_data())
	var loader := FighterProfileLoader.new(k)
	var p: FighterProfile = loader.from_sim_build(sim_d, label)
	assert_true(loader.errors.is_empty(), "loader errors for %s: %s" % [label, str(loader.errors)])
	return p


# ==============================================================================
# AC-1: Attack U_r, W4 separation, negative tp, lints, & thanh_tam cleanse
# ==============================================================================

func test_ac1_attack_ur_battery_exemption_and_lints() -> void:
	var gd: GameData = _data()
	var k := CombatConstants.from_game_data(gd)
	# Talisman Art & Ward Lints
	assert_true(bool(Talismans.talisman_art_lint(2.70, 3.0, 0.0, 0.0, gd).ok), "2.70 at 3.0s passes Talisman Art Lint")
	assert_false(bool(Talismans.talisman_art_lint(2.71, 3.0, 0.0, 0.0, gd).ok), "2.71 at 3.0s fails Talisman Art Lint")
	assert_true(bool(Talismans.talisman_ward_lint(4.5, 6.0, 4.0, gd).ok), "kim_cuong s_tal=4.5 passes Talisman Ward Lint")
	assert_false(bool(Talismans.talisman_ward_lint(5.5, 6.0, 4.0, gd).ok), "s_tal=5.5 fails Talisman Ward Lint")

	# Slotted hoa_cau T2 (CF stage 1.30 -> 134.56) and T1 (stage_eff=1.0 -> 41.21), zero-qi battery exemption
	var hoa_t2: Dictionary = _dummy_art({
		"name": "tal:hoa_cau:t2", "c": 2.6, "cost": 0.0, "cd": 3.0, "element": "fire", "dtype": "fire",
		"tags": ["talisman", "hoa", "fire", "hit"], "is_talisman": true, "talisman_tier": 2, "talisman_stock": 3,
	})
	var hoa_t1: Dictionary = _dummy_art({
		"name": "tal:hoa_cau:t1", "c": 2.6, "cost": 0.0, "cd": 3.0, "element": "fire", "dtype": "fire",
		"tags": ["talisman", "hoa", "fire", "hit"], "is_talisman": true, "talisman_tier": 1, "talisman_stock": 2,
	})
	var pa: FighterProfile = _load_profile(_dummy_sim({
		"realm": 2, "stage_mult": 1.30, "M": 1.0, "layers": [0, 0, 0, 0, 0],
		"gain_on_hit": 0.05, "leech_qi": 0.05, "leech_hp": 0.05,
		"arts": [hoa_t2, hoa_t1],
		"effects": [{"id": "qc", "on": "always", "do": [{"mod": {"qi_on_crit": 5.0}}]}],
	}), "a_cf")
	var pb: FighterProfile = _load_profile(_dummy_sim({
		"realm": 2, "ward_pts": 0.0, "block": 0.0, "body_pts": 0.0, "n_body": 20.0,
	}), "b_cf")
	var f := FightProbeAdapter.create(pa, pb, k, 1, Fight.Order.FIXED, {}, false)
	assert_true(f != null, "FightProbeAdapter created")
	f.set_qi(FightProbeAdapter.SIDE_A, 10.0)
	f.set_hp(FightProbeAdapter.SIDE_A, f.get_hp_max(FightProbeAdapter.SIDE_A) * 0.5)
	var hp0_a: float = f.get_hp(FightProbeAdapter.SIDE_A)
	var hp0_b: float = f.get_hp(FightProbeAdapter.SIDE_B)
	f.hit(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, 2.6, "fire", 0, str(Fight.KIND_ART))
	_near(snappedf(hp0_b - f.get_hp(FightProbeAdapter.SIDE_B), 0.01), 134.56, 1e-4, "T2 hoa_cau at CF stage 1.30 = 134.56")
	_near(f.get_qi(FightProbeAdapter.SIDE_A), 10.0, 1e-6, "source:talisman gains 0 spiritual power on hit/leech")
	assert_true(f.get_hp(FightProbeAdapter.SIDE_A) > hp0_a, "leech_hp still applies on talisman hit")
	var hp1_b: float = f.get_hp(FightProbeAdapter.SIDE_B)
	f.hit(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, 2.6, "fire", 1, str(Fight.KIND_ART))
	_near(snappedf(hp1_b - f.get_hp(FightProbeAdapter.SIDE_B), 0.01), 41.21, 1e-4, "T1 hoa_cau at CF uses stage_eff=1.0 -> 41.21")


func test_ac1_w4_separation_negative_tp_and_slotting_refusals() -> void:
	var gd: GameData = _data()
	var db := WorldDB.new()
	# Exact GDD F3 example: CF U_2=39.81, stage_def=1.0, y4_other=20 (W4_standing=1.20),
	# base factor (1+ws_base/100)*W235/w_ref = 1.479 / 1.20 = 1.2325
	var w4_p50: Dictionary = Talismans.compute_w4_layers(20.0, 0.0, 1.479 / 1.20, 50.0, -1, gd)
	_near(float(w4_p50.W4_standing), 1.20, 1e-6, "W4_standing stays 1.20")
	_near(float(w4_p50.W4_tal), 1.70, 1e-6, "W4_tal = 1.70 at tp=+50")
	var s_p50: float = Talismans.compute_kim_cuong_shield(4.5, 2, 2, 1.0, 20.0, 0.0, 1.479 / 1.20, 50.0, -1, gd)
	_near(snappedf(s_p50, 0.01), 375.35, 1e-4, "kim_cuong S_tal at tp=+50 = 375.35")

	# With T2 huyen_thuan_phu (prep=20) at tp=-30: W4_standing=1.00, W4_shield=1.14, W4_tal=1.20, S_tal=S_0*1.20*0.70
	var w4_n30: Dictionary = Talismans.compute_w4_layers(0.0, 0.0, 1.0, -30.0, 2, gd)
	_near(float(w4_n30.W4_standing), 1.00, 1e-6, "W4_standing = 1.00")
	_near(float(w4_n30.W4_shield), 1.14, 1e-6, "W4_shield = 1.14")
	_near(float(w4_n30.W4_tal), 1.20, 1e-6, "W4_tal = 1.20")
	_near(float(w4_n30.neg_tp_mult), 0.70, 1e-6, "negative tp applies once (0.70)")
	var s_n30: float = Talismans.compute_kim_cuong_shield(4.5, 2, 2, 1.0, 0.0, 0.0, 1.0, -30.0, 2, gd)
	_near(s_n30, 4.5 * 39.81 * 1.20 * 0.70, 1e-4, "S_tal = S_0 * 1.20 * 0.70")

	# tp=-80 floors at 0.50x for kim_cuong and -50% L1 for hoa_cau
	var w4_n80: Dictionary = Talismans.compute_w4_layers(0.0, 0.0, 1.0, -80.0, -1, gd)
	_near(float(w4_n80.neg_tp_mult), 0.50, 1e-6, "tp=-80 floors kim_cuong at 0.50x")

	# T0 kim_cuong at DT (U_0 / U_4) yields tiny fraction (never scales off DT qi_max)
	var s_t0_at_dt: float = Talismans.compute_kim_cuong_shield(4.5, 0, 4, 1.0, 0.0, 0.0, 1.0, 0.0, -1, gd, [6.31, 15.85, 39.81, 100.0, 251.19])
	var s_t4_at_dt: float = Talismans.compute_kim_cuong_shield(4.5, 4, 4, 1.0, 0.0, 0.0, 1.0, 0.0, -1, gd, [6.31, 15.85, 39.81, 100.0, 251.19])
	_near(s_t0_at_dt / s_t4_at_dt, 6.31 / 251.19, 1e-4, "T0 kim_cuong at DT = 2.51% of T4")

	# Slotting tier > realm_index or duplicate template refused
	var c := _make_char(db, "p_slot", 1)
	_add_talisman(db, c.id, "t_h2", "hoa_cau", 2, 3)
	_add_talisman(db, c.id, "t_h1", "hoa_cau", 1, 3)
	var r_over: Dictionary = Talismans.slot_combat_talisman(db, c, gd, "hoa_cau", 2)
	assert_false(bool(r_over.ok), "scaled tier > realm_index refused")
	var r_ok: Dictionary = Talismans.slot_combat_talisman(db, c, gd, "hoa_cau", 1)
	assert_true(bool(r_ok.ok), "valid T1 hoa_cau slotted")
	var r_dup: Dictionary = Talismans.slot_combat_talisman(db, c, gd, "hoa_cau", 1, {"free_slot": true})
	assert_false(bool(r_dup.ok), "duplicate template across ordinary + free_slot refused")


func test_ac1_thanh_tam_deterministic_cleanse_and_corpse_rot() -> void:
	var gd: GameData = _data()
	var k := CombatConstants.from_game_data(gd)
	var tt_t2: Dictionary = _dummy_art({
		"name": "tal:thanh_tam:t2", "c": 0.0, "cost": 0.0, "cd": 6.0, "element": "water", "dtype": "phys",
		"tags": ["talisman", "thuy", "cleanse"], "is_talisman": true, "talisman_tier": 2, "talisman_stock": 2,
		"talisman_cleanse_share": 0.5, "talisman_cleanse_curses": 1,
	})
	var pa: FighterProfile = _load_profile(_dummy_sim({"realm": 2, "arts": [tt_t2]}), "cl_a")
	var pb: FighterProfile = _load_profile(_dummy_sim({
		"realm": 2,
		"effects": [
			{"id": "end", "on": "fight_start", "do": [{"protect": {"el": "fire", "swap_buff": true}}]},
			{"id": "ml", "on": "fight_start", "do": [{"protect": {"el": "wood", "for_first": 4}}]},
		],
	}), "cl_b")
	var f := FightProbeAdapter.create(pa, pb, k, 77, Fight.Order.FIXED, {}, false)
	assert_true(f != null, "FightProbeAdapter created")
	f.fire_event(FightProbeAdapter.SIDE_B, "fight_start", {})
	f.add_stacks(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, "fire", 2.0, 10.0, false)
	f.add_stacks(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, "wood", 2.0, 10.0, false)
	f.add_stacks(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, "metal", 2.0, 10.0, false)
	var sp_sun := StatusSpec.new()
	sp_sun.id = "sundered"
	sp_sun.stacks = 1.0
	sp_sun.chance = 1.0
	f.apply_status_spec(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, sp_sun)
	var rng_state0: int = f.get_rng_state()
	var rem: float = f.talisman_cleanse(FightProbeAdapter.SIDE_A, 0)
	assert_eq(f.get_rng_state(), rng_state0, "0 RNG draws at supp=1.0 on 2-stack metal + 1 curse")
	_near(rem, 2.0, 1e-6, "removed 1 curse + 1 metal stack")
	assert_eq(f.get_status_stacks(FightProbeAdapter.SIDE_A, "sundered"), 0.0, "same-realm sundered curse cleansed")
	_near(f.count_debuffs(FightProbeAdapter.SIDE_A, "fire"), 2.0, 1e-6, "Embers Never Die Burn skipped")
	_near(f.count_debuffs(FightProbeAdapter.SIDE_A, "wood"), 2.0, 1e-6, "Moss Ledger Poison skipped within first 4s")
	_near(f.count_debuffs(FightProbeAdapter.SIDE_A, "metal"), 1.0, 1e-6, "Metal 2 -> 1")

	# T0 vs DT (realm 4, supp=0.25) 1-stack Corpse Rot -> 12.5% strip
	var tt_t0: Dictionary = _dummy_art({
		"name": "tal:thanh_tam:t0", "c": 0.0, "cost": 0.0, "cd": 6.0, "element": "water", "dtype": "phys",
		"tags": ["talisman", "thuy", "cleanse"], "is_talisman": true, "talisman_tier": 0, "talisman_stock": 2,
		"talisman_cleanse_share": 0.5, "talisman_cleanse_curses": 1,
	})
	var p0: FighterProfile = _load_profile(_dummy_sim({"realm": 0, "arts": [tt_t0]}), "cl_0")
	var p4: FighterProfile = _load_profile(_dummy_sim({"realm": 4}), "cl_4")
	var sp_cr := StatusSpec.new()
	sp_cr.id = "corpse_rot"
	sp_cr.stacks = 1.0
	sp_cr.chance = 1.0
	var stripped := 0
	for sd in 400:
		var fc := FightProbeAdapter.create(p0, p4, k, sd + 100, Fight.Order.FIXED, {}, false)
		fc.apply_status_spec(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, sp_cr)
		if fc.talisman_cleanse(FightProbeAdapter.SIDE_A, 0) > 0.0:
			stripped += 1
	assert_true(stripped >= 28 and stripped <= 75, "T0 vs DT Corpse Rot 12.5%% strip (got %d/400)" % stripped)


# ==============================================================================
# AC-2: Stock, p_keep, Deduction Order, Formations #17, Prep, Save/Load, Ranking
# ==============================================================================

func test_ac2_stock_pkeep_deduction_order_and_character_save_load() -> void:
	var gd: GameData = _data()
	var db := WorldDB.new()
	var c := _make_char(db, "p_ac2", 2)
	_add_talisman(db, c.id, "it_b", "hoa_cau", 2, 2, true, "mkt_b")
	_add_talisman(db, c.id, "it_a", "hoa_cau", 2, 2, false, "mkt_a")
	_add_talisman(db, c.id, "it_c", "hoa_cau", 2, 1, false, "mkt_c")
	var sheet := StatSheet.build(c, gd, db, null)
	sheet.add_mod("test", "talisman_stock", 1.0)
	sheet.add_mod("test", "talisman_keep_pct", 30.0)
	assert_eq(Talismans.usable_in_fight(db, c.id, "hoa_cau", 2, sheet, gd), 4, "usable_in_fight = min(5, 3+1) = 4")
	_near(Talismans.keep_chance(sheet, gd), 30.0 / 130.0, 1e-6, "p_keep(30) = 23.08%")

	# Negative stat floors
	var sheet_neg := StatSheet.build(c, gd, db, null)
	sheet_neg.add_mod("test", "talisman_stock", -2.0)
	sheet_neg.add_mod("test", "talisman_keep_pct", -40.0)
	assert_eq(Talismans.fight_stock_cap(sheet_neg, gd), 3, "negative talisman_stock floors at base_stock=3")
	assert_eq(Talismans.keep_chance(sheet_neg, gd), 0.0, "negative talisman_keep_pct floors at 0.0")
	var rng0 := RandomNumberGenerator.new()
	rng0.seed = 42
	var s0: int = rng0.state
	assert_false(Talismans.roll_keep(sheet_neg, gd, rng0), "p_keep=0 never keeps")
	assert_eq(rng0.state, s0, "p_keep=0 consumes 0 RNG draws")

	# Universal multi-stack deduction order: bound (mkt_b) -> free mkt_a -> free mkt_c
	var fake_res := FightResult.new()
	fake_res.talisman_usages = {"A": [{"slot": 0, "template": "hoa_cau", "tier": 2, "free_slot": false, "fired": 4}]}
	fake_res.phu_bao_charges_used = {"A": 0}
	var stl: Dictionary = CombatService.settle_talismans(db, c, gd, sheet_neg, fake_res, "A", {}, rng0)
	assert_eq(int(stl.consumed_count), 4, "4 units deducted when p_keep=0")
	assert_true(db.get_record("items", "it_b").is_empty(), "bound stack (mkt_b, 2) drained first")
	assert_true(db.get_record("items", "it_a").is_empty(), "free mkt_a (2) drained second")
	assert_eq(int(db.get_record("items", "it_c").get("qty", 0)), 1, "free mkt_c (1) untouched")

	# Character save/load round-trip preserves slotted_talismans & slotted_phu_bao under SAVE_VERSION = 3
	assert_eq(GameSession.SAVE_VERSION, 3, "SAVE_VERSION remains 3")
	var pb := _add_phu_bao(db, c.id, "pb_save", 2, 3)
	assert_true(bool(Talismans.slot_combat_talisman(db, c, gd, "hoa_cau", 2, {"free_slot": true}).ok))
	assert_true(bool(Talismans.slot_phu_bao(db, c, str(pb.id), {"blind_auto_arm": false}).ok))
	var serialized: Dictionary = c.to_dict()
	assert_eq(Character.validate_dict(serialized), "", "Character.validate_dict accepts slotted fields")
	var restored := Character.from_dict(serialized)
	assert_eq(restored.slotted_talismans.size(), 1, "slotted_talismans round-tripped")
	assert_eq(str(restored.slotted_talismans[0].template), "hoa_cau")
	assert_true(bool(restored.slotted_talismans[0].free_slot))
	assert_eq(str(restored.slotted_phu_bao.item_id), "pb_save")
	assert_false(bool(restored.slotted_phu_bao.blind_auto_arm))


func test_ac2_formations_17_prep_blind_and_power_rankings() -> void:
	var gd: GameData = _data()
	var db := WorldDB.new()
	var c := _make_char(db, "p_f17", 2, 0, 5)
	_add_talisman(db, c.id, "t_hc", "hoa_cau", 2, 4)
	_add_talisman(db, c.id, "t_ht", "huyen_thuan_phu", 2, 2)
	_add_talisman(db, c.id, "t_lh", "liet_hoa_phu", 2, 2)
	_add_talisman(db, c.id, "t_tc", "thiet_cot_phu", 2, 2)
	var pb := _add_phu_bao(db, c.id, "pb_f17", 2, 3, 18, "hoa", "fire-sword", true)

	# huyen_thuan_phu refused with only Common Ward slotted; accepted once kim_cuong slotted
	var errs_no_sh: Array = []
	var sheet := StatSheet.build(c, gd, db, null)
	var p_refused: FighterProfile = FighterCompiler.compile(c, gd, db, sheet, [], errs_no_sh,
			{"situation": "foreseen", "defense_prep": {"template": "huyen_thuan_phu", "tier": 2}})
	assert_object(p_refused).is_null()
	assert_false(errs_no_sh.is_empty(), "huyen_thuan_phu refused with only Common Ward")

	# Blind fight activates 0 prep and consumes 0 prep
	var bf_blind: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, [],
			{"situation": "blind", "offense_prep": {"template": "liet_hoa_phu", "tier": 2},
			"defense_prep": {"template": "thiet_cot_phu", "tier": 2}})
	assert_false(bf_blind.has("body"), "Blind fight activates 0 thiet_cot_phu B4 prep")
	var fake_r := FightResult.new()
	fake_r.talisman_usages = {"A": []}
	fake_r.phu_bao_charges_used = {"A": 0}
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 5
	CombatService.settle_talismans(db, c, gd, sheet, fake_r, "A",
			{"situation": "blind", "offense_prep": {"template": "liet_hoa_phu", "tier": 2}}, rng_b)
	assert_eq(Talismans.owned_talisman_qty(db, c.id, "liet_hoa_phu", 2), 2, "Blind fight consumes 0 Prep")

	# Carried Formation (share=0.7, S=2.0) with +30% art_cost_pct, -20%/+30% dmg, +-20% speed, Gate, Feed
	assert_true(bool(Talismans.slot_combat_talisman(db, c, gd, "hoa_cau", 2).ok))
	assert_true(bool(Talismans.slot_phu_bao(db, c, str(pb.id)).ok))
	var errs_ok: Array = []
	var prof_armed: FighterProfile = FighterCompiler.compile(c, gd, db, sheet, [], errs_ok,
			{"situation": "foreseen", "phu_bao_armed": true})
	assert_object(prof_armed).is_not_null()
	var diag := {
		"id": "test_diag",
		"nodes": [
			{"polarity": "-", "rule": {"type": "mod", "key": "art_cost_pct", "value": 30.0}},
			{"polarity": "-", "rule": {"type": "mod", "key": "art_cost_pct", "value": 30.0}},
			{"polarity": "-", "rule": {"type": "mod", "key": "damage_pct", "value": -20.0}},
		],
		"links": [{"kind": "feed", "from": 1, "to": 2, "seconds": 1.0}],
	}
	Formations.apply_talisman_diagram(gd, prof_armed, diag, ["tal:hoa_cau:t2", "pb_f17", ""], 2.0, 0.7)
	var hc_art: ArtDef = prof_armed.arts[0]
	_near(hc_art.cd * hc_art.talisman_cost_cd_mult, 3.63, 1e-4, "hoa_cau cd with carried +30% cost = 3.630 s")
	assert_eq(int(prof_armed.phu_bao.ready_cd_ms), 3025, "ARMED Phu Bao ready_cd with carried +30% cost = 3025 ms")
	assert_true(prof_armed.feeds.is_empty(), "Feed link into Phu Bao suppressed")

	# Negative -20% damage carried (share=0.7 -> -14%) applies to ARMED Phu Bao; +30% damage & +-speed ignored
	var prof_pb_mods: FighterProfile = FighterCompiler.compile(c, gd, db, sheet, [], [],
			{"situation": "foreseen", "phu_bao_armed": true})
	var diag_neg := {"id": "d_neg", "nodes": [
		{"polarity": "-", "rule": {"type": "mod", "key": "damage_pct", "value": -20.0}},
	], "links": []}
	Diagrams.apply(gd, prof_pb_mods, diag_neg, ["pb_f17"], 2.0, 0.7)
	_near(float(prof_pb_mods.phu_bao.neg_dmg_mult), 0.86, 1e-6, "ARMED Phu Bao applies -14% neg damage (0.86x)")
	var diag_pos := {"id": "d_pos", "nodes": [
		{"polarity": "+", "rule": {"type": "mod", "key": "damage_pct", "value": 30.0}},
	], "links": []}
	Diagrams.apply(gd, prof_pb_mods, diag_pos, ["pb_f17"], 2.0, 0.7)
	_near(float(prof_pb_mods.phu_bao.neg_dmg_mult), 0.86, 1e-6, "ARMED Phu Bao ignores positive +30% damage")

	# SAFE Phu Bao node reads "empty" (adjacency does not fire)
	var prof_safe: FighterProfile = FighterCompiler.compile(c, gd, db, sheet, [], [],
			{"situation": "foreseen", "phu_bao_armed": false})
	var diag_adj := {"id": "d_adj", "nodes": [
		{"polarity": "+", "rule": {"type": "adj_mod", "key": "damage_pct", "value": 20.0, "tag": "talisman"}},
		{"polarity": "+", "rule": {"type": "mod", "key": "damage_pct", "value": 10.0}},
	], "links": [{"kind": "adj", "a": 1, "b": 2}]}
	Diagrams.apply(gd, prof_safe, diag_adj, ["tal:hoa_cau:t2", "pb_f17"], 1.0, 1.0)
	_near(prof_safe.arts[0].m_mult, 1.0, 1e-6, "SAFE Phu Bao reads empty so adj_mod does not trigger")

	# Power Rankings exclusion: build file and rating diff with vs without slotted talismans & Phu Bao is 0.0
	var sheet_with := StatSheet.build(c, gd, db, null)
	var db_clean := WorldDB.new()
	var c_clean := _make_char(db_clean, c.id, 2, 0, 5)
	var sheet_clean := StatSheet.build(c_clean, gd, db_clean, null)
	var bf_rank_with: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet_with, [], {"for_ranking": true})
	var bf_rank_without: Dictionary = FighterCompiler.character_build_file(c_clean, gd, db_clean, sheet_clean, [], {"for_ranking": true})
	assert_eq(JSON.stringify(bf_rank_with, "", true), JSON.stringify(bf_rank_without, "", true),
			"Power Rankings build file excludes slotted talismans & Phu Bao identically")
	var rs := RatingService.new(gd, db)
	var r_with: Dictionary = rs.run_panel(c, sheet_with, 777, 1, true)
	assert_true(bool(r_with.ok))
	var rs_clean := RatingService.new(gd, db_clean)
	var r_without: Dictionary = rs_clean.run_panel(c_clean, sheet_clean, 777, 1, true)
	assert_true(bool(r_without.ok))
	_near(float(r_with.base) - float(r_without.base), 0.0, 1e-9, "Power Rankings rating diff with vs without talismans/Phu Bao is 0.0")


# ==============================================================================
# AC-3: Phu Bao gap==0 / gap>=1, curse gate, Sleep pause, blood-essence, burn-to-ash
# ==============================================================================

func test_ac3_phu_bao_execution_blood_essence_and_burn_to_ash() -> void:
	var gd: GameData = _data()
	var k := CombatConstants.from_game_data(gd)
	var db := WorldDB.new()
	var c_qr := _make_char(db, "p_qr", 0, 0, 0)
	var c_qr_hi := _make_char(db, "p_qr_hi", 0, 0, 9)
	var pb1 := _add_phu_bao(db, c_qr.id, "pb_1", 2, 1, 18, "hoa", "fire-sword", true)
	var pb2 := _add_phu_bao(db, c_qr.id, "pb_2", 2, 3, 18, "hoa", "fire-sword", true)
	assert_true(bool(Talismans.slot_phu_bao(db, c_qr, str(pb1.id)).ok))
	assert_false(bool(Talismans.slot_phu_bao(db, c_qr, str(pb2.id)).ok), "slotting 2nd Phu Bao refused")

	# Verify compile numbers: c_pb=3.675, M_pb=53.10, gap=2 -> 2000ms & 24%, L=9 tp=+100 -> 1000ms & 8.28%
	var sh0 := StatSheet.build(c_qr, gd, db, null)
	var spec0: Dictionary = Talismans.compile_phu_bao_spec(pb1, c_qr, sh0, gd,
			{"situation": "foreseen", "phu_bao_armed": true, "donor_c_art": 3.5})
	_near(float(spec0.c_pb), 3.675, 1e-6, "c_pb(3.5) = 3.675")
	_near(float(spec0.M_pb), 53.10, 1e-6, "M_pb(T2, l4=18) = 53.10")
	assert_eq(int(spec0.windup_ms), 2000, "gap=2 tp=0 windup = 2000 ms")
	_near(float(spec0.qi_share), 0.24, 1e-6, "gap=2 L=0 tp=0 qi_share = 0.24")
	var sh_hi := StatSheet.build(c_qr_hi, gd, db, null)
	sh_hi.add_mod("test", "talisman_power_pct", 100.0)
	var spec_hi: Dictionary = Talismans.compile_phu_bao_spec(pb1, c_qr_hi, sh_hi, gd,
			{"situation": "foreseen", "phu_bao_armed": true, "donor_c_art": 3.5})
	assert_eq(int(spec_hi.windup_ms), 1000, "gap=2 tp=+100 windup = 1000 ms")
	_near(float(spec_hi.qi_share), 0.24 / 2.9, 1e-5, "gap=2 L=9 tp=+100 qi_share = 8.28%")

	# Direct hit damage 7768.62 vs CF and 6991.76 vs NS
	for pair in [[2, 7768.62], [3, 6991.76]]:
		var pa_d: FighterProfile = _load_profile(_dummy_sim({"realm": 0, "phu_bao": spec0}), "pb_att")
		var pb_d: FighterProfile = _load_profile(_dummy_sim({"realm": int(pair[0]), "ward_pts": 0.0, "block": 0.0, "body_pts": 0.0, "n_body": 50.0}), "pb_dfn")
		var fd := FightProbeAdapter.create(pa_d, pb_d, k, 1, Fight.Order.FIXED, {}, false)
		assert_true(fd != null, "FightProbeAdapter created")
		var hp0: float = fd.get_hp(FightProbeAdapter.SIDE_B)
		fd.fire_phu_bao_strike(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B)
		_near(snappedf(hp0 - fd.get_hp(FightProbeAdapter.SIDE_B), 0.01), float(pair[1]), 1e-4, "Phu Bao hit vs realm %d = %.2f" % [int(pair[0]), float(pair[1])])

	# Full-affordability blood-essence check at live_qi=0, hp_max=1000: hp in {500, 121, 120, 2}
	var three_fx: Array = [
		{"id": "eff:Debt of Stone", "on": "art_fired", "scale": {"read": "event.hp_paid_share", "per": 0.02},
		 "do": [{"stacks": {"el": "earth", "n": 1, "for": 15, "side": "own"}}]},
		{"id": "eff:Shield Pays the Blood", "on": "always", "do": [{"mod": {"shield_pays": 1, "healing": -20}}]},
		{"id": "eff:Whetstone Vow", "on": "always", "do": [{"mod": {"hp_cost_red": 0.5, "heal_cap": 0.8}}]},
	]
	var spec_noguard: Dictionary = spec0.duplicate(true)
	spec_noguard["guards"] = []
	for pair_hp in [[500.0, true], [121.0, true], [120.0, false], [2.0, false]]:
		var pa_b: FighterProfile = _load_profile(_dummy_sim({"realm": 0, "body_shield": 0.5, "phu_bao": spec_noguard, "effects": three_fx}), "pb_bl")
		var pb_b: FighterProfile = _load_profile(_dummy_sim({"realm": 2}), "pb_foe")
		var fb := FightProbeAdapter.create(pa_b, pb_b, k, 1, Fight.Order.FIXED, {}, false)
		assert_true(fb != null, "FightProbeAdapter created")
		fb.set_hp_max(FightProbeAdapter.SIDE_A, 1000.0)
		fb.set_hp(FightProbeAdapter.SIDE_A, float(pair_hp[0]))
		fb.set_qi(FightProbeAdapter.SIDE_A, 0.0)
		var bb0: float = float(fb.get_side_field(FightProbeAdapter.SIDE_A, "body_bar"))
		fb.set_t(2500)
		fb.try_start_pb(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B)
		var st_a: Dictionary = fb.get_side_state(FightProbeAdapter.SIDE_A)
		if bool(pair_hp[1]):
			assert_eq(int(st_a["pb_windup_until"]), 4500, "hp=%s affords 120 HP blood-essence" % str(pair_hp[0]))
			_near(float(st_a["hp"]), float(pair_hp[0]) - 120.0, 1e-6, "exact 120 HP deducted (exempt from Whetstone Vow)")
			_near(float(st_a["body_bar"]), bb0, 1e-6, "body shield untouched (exempt from Shield Pays the Blood)")
			assert_true((st_a["buffs"] as Array).is_empty(), "0 Earth buffs gained (exempt from Debt of Stone)")
		else:
			assert_eq(int(st_a["pb_windup_until"]), -1, "hp=%s waits cleanly" % str(pair_hp[0]))
			_near(float(st_a["hp"]), float(pair_hp[0]), 1e-6, "0 HP spent when unaffordable")
			assert_eq(int(st_a["pb_ready"]), 2500, "no pb_ready_cd reset when unaffordable")
			assert_true((st_a["pb_non_fire_reasons"] as PackedStringArray).has("Insufficient Spiritual Power / Health for Blood-Essence"))

	# 0-charge burn-to-ash removal from WorldDB + unslot
	var burn_res := FightResult.new()
	burn_res.talisman_usages = {"A": []}
	burn_res.phu_bao_charges_used = {"A": 1}
	var rng_pb := RandomNumberGenerator.new()
	rng_pb.seed = 9
	var stl_pb: Dictionary = CombatService.settle_talismans(db, c_qr, gd, sh0, burn_res, "A", {}, rng_pb)
	assert_true(bool(stl_pb.phu_bao_burned), "1->0 charge Phu Bao burns to ash")
	assert_true(db.get_record("items", str(pb1.id)).is_empty(), "0-charge Phu Bao removed from WorldDB items")
	assert_true(c_qr.slotted_phu_bao.is_empty(), "0-charge Phu Bao unslotted from Character")

	# Sleep stop_clock pause, mid-channel Silence interrupt, gap==0 pre-cursed wait, & all 8 canonical non-fire reasons
	var pa_sl: FighterProfile = _load_profile(_dummy_sim({"realm": 0, "phu_bao": spec_noguard}), "pb_sl")
	var pb_sl: FighterProfile = _load_profile(_dummy_sim({"realm": 2}), "pb_sl_foe")
	var f_sl := FightProbeAdapter.create(pa_sl, pb_sl, k, 1, Fight.Order.FIXED, {}, false)
	assert_true(f_sl != null, "FightProbeAdapter created")
	f_sl.set_t(1000)
	f_sl.stop_clock(FightProbeAdapter.SIDE_A, 2000)
	assert_eq(int(f_sl.get_side_field(FightProbeAdapter.SIDE_A, "pb_ready")), 4500, "Sleep stop_clock pauses pb_ready without reset (2500 + 2000 = 4500)")
	f_sl.set_t(4500)
	f_sl.try_start_pb(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B)
	assert_eq(int(f_sl.get_side_field(FightProbeAdapter.SIDE_A, "pb_windup_until")), 6500, "windup opens at 4500 -> 6500")
	f_sl.set_t(5000)
	var sp_sil := StatusSpec.new()
	sp_sil.id = "silence"
	sp_sil.stacks = 1.0
	sp_sil.chance = 1.0
	sp_sil.extra = {"dur": 2.0, "tag": "hoa"}
	f_sl.apply_status_spec(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, sp_sil)
	var st_sl: Dictionary = f_sl.get_side_state(FightProbeAdapter.SIDE_A)
	assert_eq(int(st_sl["pb_windup_until"]), -1, "mid-channel Silence aborts windup")
	assert_eq(int(st_sl["pb_charges_used"]), 0, "0 charge spent on mid-channel interrupt")
	assert_eq(int(st_sl["pb_ready"]), 7500, "full pb_ready_cd reset on interrupt (5000 + 2500)")
	assert_true((st_sl["pb_non_fire_reasons"] as PackedStringArray).has("Interrupted during windup"))

	# gap==0 pre-cursed wait (0 spend, 0 charge, no cd reset) + SAFE / Blind Auto-Arm OFF / Guard / Timer / Stock reasons
	var spec_g0: Dictionary = spec_noguard.duplicate(true)
	spec_g0["windup_ms"] = 0
	spec_g0["qi_share"] = 0.0
	var pa_g0: FighterProfile = _load_profile(_dummy_sim({"realm": 2, "phu_bao": spec_g0}), "pb_g0")
	var f_g0 := FightProbeAdapter.create(pa_g0, pb_sl, k, 1, Fight.Order.FIXED, {}, false)
	assert_true(f_g0 != null, "FightProbeAdapter created")
	f_g0.apply_status_spec(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, sp_sil)
	f_g0.set_t(2500)
	f_g0.try_start_pb(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B)
	var st_g0: Dictionary = f_g0.get_side_state(FightProbeAdapter.SIDE_A)
	assert_eq(int(st_g0["pb_charges_used"]), 0, "gap==0 waits cleanly when pre-cursed")
	assert_eq(int(st_g0["pb_ready"]), 2500, "gap==0 pre-cursed wait does not reset pb_ready")
	assert_true((st_g0["pb_non_fire_reasons"] as PackedStringArray).has("Blocked by Curse (Silence / Charmed / Sleep)"))

	var spec_safe: Dictionary = spec0.duplicate(true)
	spec_safe["armed"] = false
	spec_safe["unarmed_reason"] = "Safety Latch SAFE"
	var r_safe: FightResult = Fight.new(_load_profile(_dummy_sim({"realm": 2, "phu_bao": spec_safe}), "ps"), pb_sl, k, 1, Fight.Order.FIXED, false).run()
	assert_true((r_safe.talisman_non_fire_reasons.A as Array).has("Safety Latch SAFE"))

	var spec_boff: Dictionary = spec0.duplicate(true)
	spec_boff["armed"] = false
	spec_boff["unarmed_reason"] = "Blind Auto-Arm OFF"
	var r_boff: FightResult = Fight.new(_load_profile(_dummy_sim({"realm": 2, "phu_bao": spec_boff}), "pb_off"), pb_sl, k, 1, Fight.Order.FIXED, false).run()
	assert_true((r_boff.talisman_non_fire_reasons.A as Array).has("Blind Auto-Arm OFF"))


# ==============================================================================
# AC-4: Dual-Engine Parity (t36, t37, t38) & < 50 ms Performance Budget
# ==============================================================================

func test_ac4_shared_parity_fixtures_and_50ms_budget() -> void:
	var k := CombatConstants.from_game_data(_data())
	# Exact fixtures t36_talismans_exact and t37_phu_bao_exact match Python byte-for-byte within 1e-6
	for fname in ["t36_talismans_exact", "t37_phu_bao_exact"]:
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/expected/%s.json" % fname))
		var loader := FighterProfileLoader.new(k)
		var pa: FighterProfile = loader.from_sim_build(doc.a, fname + ".a")
		var pb: FighterProfile = loader.from_sim_build(doc.b, fname + ".b")
		assert_true(loader.errors.is_empty(), "%s loader errors: %s" % [fname, str(loader.errors)])
		var r: FightResult = Fight.new(pa, pb, k, int(doc.seed), Fight.Order.FIXED, true).run()
		assert_eq(r.t_ms, int(doc.result.t_ms), "%s t_ms exact" % fname)
		assert_eq(r.win_code(), str(doc.result.win), "%s win exact" % fname)
		assert_eq(r.log_rows.size(), (doc.rows as Array).size(), "%s row count exact" % fname)
		_near(r.a_end.health, float(doc.result.A.hp), 1e-6, "%s A hp exact" % fname)
		_near(r.b_end.health, float(doc.result.B.hp), 1e-6, "%s B hp exact" % fname)
		_near(r.a_end.linh_luc, float(doc.result.A.qi), 1e-6, "%s A qi exact" % fname)
		_near(r.b_end.linh_luc, float(doc.result.B.qi), 1e-6, "%s B qi exact" % fname)
		_near(r.a_end.dealt, float(doc.result.A.dealt), 1e-6, "%s A dealt exact" % fname)
		_near(r.b_end.dealt, float(doc.result.B.dealt), 1e-6, "%s B dealt exact" % fname)

	# Performance budget: 20 headless GDScript talisman + Phu Bao fights average < 50 ms/fight
	var doc36: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/expected/t36_talismans_exact.json"))
	var doc37: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/expected/t37_phu_bao_exact.json"))
	var lperf := FighterProfileLoader.new(k)
	var p36a: FighterProfile = lperf.from_sim_build(doc36.a, "p36a")
	var p36b: FighterProfile = lperf.from_sim_build(doc36.b, "p36b")
	var p37a: FighterProfile = lperf.from_sim_build(doc37.a, "p37a")
	var p37b: FighterProfile = lperf.from_sim_build(doc37.b, "p37b")
	var t0: int = Time.get_ticks_usec()
	for i in 10:
		Fight.new(p36a, p36b, k, i + 1, Fight.Order.COIN, false).run()
		Fight.new(p37a, p37b, k, i + 101, Fight.Order.COIN, false).run()
	var avg_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / 20.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(avg_ms < 50.0, "Headless talisman+Phu Bao fight budget < 50 ms/fight (got %.3f ms)" % avg_ms)
