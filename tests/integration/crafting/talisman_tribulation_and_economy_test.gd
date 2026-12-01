extends DaoTestSuite
## Integration tests for M1 Talismans Story 005 (`m1-tl-005`):
## - AC-1: Heavenly Tribulation 3-wave carry-over, W1 `run_pb_charges` pre-death deduction,
##   Safety Latch carry-over (`SAFE` default vs `ARMED`), exhausted Formation node `"empty"` marking,
##   and isolated `(tribulation_id, "talisman_keep")` RNG stream & canonical draw order.
## - AC-2: Trade Goods Formula E `talisman1..4` (`min(4, tier + 1)`), `a[c,g]` / `mu_c`,
##   Formula I `crafted_origin` tie-break (as held, herb potency included), and `WorldEconomy._calibrate()`.
## - AC-3: `WorldMoney.season()` `pool:<m.sect_id>` NPC workshop ink burn, `ps_at == 0.0` floor,
##   and `AC-RE-60` Treasury Rule (`sect:<id>` untouched, Formula H `gap == 0`).
## - AC-4: Bespoke Phù Bảo 3-branch collector resale, crafted-class `Dp`, `AC-TG-26` capped-offer preview,
##   `AC-TG-33` zero-mutation isolation, `Slotted` auto-unslot into terminal `"Sold"`, and `reserved: true` refusal.


func _gd_tk_forced() -> GameData:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var tk_rules: Dictionary = base.file("tribulation_rules").duplicate(true)
	tk_rules["tribulation_enabled"] = true
	files_copy["tribulation_rules"] = tk_rules
	var cr: Dictionary = base.file("cultivation_realms").duplicate(true)
	cr["breakthrough"]["chance_min"] = 1.0
	cr["breakthrough"]["chance_max"] = 1.0
	files_copy["cultivation_realms"] = cr
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 25
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	return gd


func _make_session(gd: GameData, seed_v: int, mode: String = "continue") -> GameSession:
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(seed_v, {
		"mode": "custom",
		"name": "Phù Kiếp",
		"gender": "male",
		"origin": "tan_tu",
		"playthrough_mode": mode,
		"thien_phu": {"ngo_tinh": 95, "dao_tam": 95, "can_cot": 90, "than_hon": 90, "khi_van": 80, "mi_luc": 60},
		"purities": {"hoa": 90, "kim": 80, "thuy": 60},
		"variants": [],
		"edge": true,
	})
	s.pending_event = {}
	return s


func _prep_ns_gate(s: GameSession) -> void:
	var c: Character = s.player
	c.realm_index = 3   # Nascent Soul -> Deity Transformation (listed tribulation step)
	c.level = Ladder.band(s.gd, 3)[1]
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(s.gd, c.level)
	c.tu_vi = Ladder.bar_cost(s.gd, 3)
	c.has_insight = true
	c.tam_ma = 0.0
	c.vitality = 1.0
	c.age = 400.0
	var tag: String = str(s.gd.realm(4).entry_requirement.item_tag)
	s.alchemy.add_pills(c, tag, 3, 2)
	s.sync_player()


static func _stub_fight(winner: FightResult.Winner, hp_end: float, hp_max: float = 6400.0,
		qi_end: float = 2000.0, qi_max: float = 4000.0, pb_used: int = 0, tal_usages: Array = []) -> FightResult:
	var r := FightResult.new()
	r.winner = winner
	r.ending = FightResult.Ending.KNOCKOUT
	r.seconds = 10.0
	r.deciding_layer = 0
	r.a_end = FighterEnd.new()
	r.a_end.health = hp_end
	r.a_end.health_max = hp_max
	r.a_end.linh_luc = qi_end
	r.a_end.linh_luc_base = qi_max
	r.a_end.down = hp_end <= 0.0
	r.b_end = FighterEnd.new()
	r.b_end.health = 0.0 if winner == FightResult.Winner.A else 500.0
	r.b_end.health_max = 1000.0
	r.b_end.down = winner == FightResult.Winner.A
	if pb_used > 0:
		r.phu_bao_charges_used = {"A": pb_used, "B": 0}
	if not tal_usages.is_empty():
		r.talisman_usages = {"A": tal_usages, "B": []}
	return r


func _give(db: WorldDB, owner_id: String, item: Dictionary) -> String:
	item["owner_id"] = owner_id
	return db.add("items", item)


func _setup_tribulation_loadout(s: GameSession, pb_charges: int = 2) -> Dictionary:
	# 2 hoa_cau (tier 2) across 2 stacks (1 bound + 1 free) to also verify multi-stack pooling & deduction
	var hc_bound: Dictionary = s.items.talisman("hoa_cau", 1, 2)
	hc_bound["bound"] = true
	hc_bound["origin_market"] = "mkt_b"
	var hc_bound_id: String = _give(s.db, s.player.id, hc_bound)
	var hc_free: Dictionary = s.items.talisman("hoa_cau", 1, 2)
	hc_free["bound"] = false
	hc_free["origin_market"] = "mkt_a"
	var hc_free_id: String = _give(s.db, s.player.id, hc_free)

	# 1 Offense Prep (liet_hoa_phu, tier 2)
	var prep_off: Dictionary = s.items.talisman("liet_hoa_phu", 1, 2)
	var prep_id: String = _give(s.db, s.player.id, prep_off)

	# 1 slotted Phù Bảo with pb_charges/3
	var pb: Dictionary = s.items.phu_bao(2, "fire_sword", "hoa", 18, s.player.id, {"charges": pb_charges})
	pb["v_q0"] = 6300
	var pb_id: String = _give(s.db, s.player.id, pb)

	# Slot hoa_cau (tier 2) and Phù Bảo into Combat Pouch
	assert_true(bool(Talismans.slot_combat_talisman(s.db, s.player, s.gd, "hoa_cau", 2).ok), "slotted hoa_cau")
	assert_true(bool(Talismans.slot_phu_bao(s.db, s.player, pb_id).ok), "slotted Phù Bảo")
	s.sync_player()
	return {
		"hc_bound_id": hc_bound_id,
		"hc_free_id": hc_free_id,
		"prep_id": prep_id,
		"pb_id": pb_id,
		"art_id": "tal:hoa_cau:t2",
	}


# --- AC-1: Heavenly Tribulation Multi-Wave, W1 Pre-Death Deduction, Safe Latch, & Isolated Keep RNG ---

func test_ac1_tribulation_3wave_carryover_survival_and_safe_latch() -> void:
	var gd := _gd_tk_forced()

	# 1. Survival path with Safety Latch ARMED: Wave 1 fires 2 hoa_cau + 1 PB; Wave 2 fires 1 PB; Wave 3 has 0/0.
	var s := _make_session(gd, 8101)
	_prep_ns_gate(s)
	var ld: Dictionary = _setup_tribulation_loadout(s, 2)

	var wave_obs: Array = []
	s.tribulation_fight_fn = func(req: FightRequest, wctx: Dictionary) -> FightResult:
		var wk: int = int(wctx.wave)
		var hc_stock: int = -1
		for a in req.a.arts:
			if str(a.id) == str(ld.art_id):
				hc_stock = a.talisman_stock
		var has_prep_eff: bool = req.a.effects.any(func(e): return str(e.id) == "prep:liet_hoa_phu")
		wave_obs.append({
			"wave": wk,
			"hc_stock": hc_stock,
			"run_rem": int(wctx.run_remaining.get(str(ld.art_id), -1)),
			"run_pb": int(wctx.run_pb_charges),
			"pb_uses": int(req.a.phu_bao.get("uses_per_fight", -1)),
			"pb_armed": bool(req.a.phu_bao.get("armed", false)),
			"has_prep": has_prep_eff,
			"empty_nodes": Array(wctx.formation_empty_nodes).duplicate(),
		})
		if wk == 1:
			wctx.spent_out[str(ld.art_id)] = 2
			return _stub_fight(FightResult.Winner.A, 4800.0, 6400.0, 2500.0, 4000.0, 1)
		if wk == 2:
			return _stub_fight(FightResult.Winner.A, 3200.0, 6400.0, 2000.0, 4000.0, 1)
		return _stub_fight(FightResult.Winner.A, 1800.0, 6400.0, 1500.0, 4000.0, 0)

	s.tribulation_prep = {
		"offense_prep": {"template": "liet_hoa_phu", "tier": 2},
		"phu_bao_armed": true,
	}
	var res: Dictionary = s.breakthrough()
	assert_true(bool(res.ok), "survival tribulation executed")
	assert_true(bool(s.last_tribulation.get("survived", false)), "player survived 3 waves")
	assert_eq(wave_obs.size(), 3, "all 3 waves ran")

	# Wave 1: 2 hoa_cau stock, 2 run_pb_charges (capped to 1 use/wave), Prep active
	assert_eq(int(wave_obs[0].hc_stock), 2, "W1 hoa_cau talisman_stock == 2")
	assert_eq(int(wave_obs[0].run_pb), 2, "W1 run_pb_charges == 2")
	assert_eq(int(wave_obs[0].pb_uses), 1, "W1 Phù Bảo capped to 1 charge/wave")
	assert_true(bool(wave_obs[0].pb_armed), "W1 Safety Latch ARMED")
	assert_true(bool(wave_obs[0].has_prep), "W1 Offense Prep active")

	# Wave 2: hoa_cau exhausted (0 & marked empty), PB has 1 charge left, Prep still active
	assert_eq(int(wave_obs[1].hc_stock), 0, "W2 hoa_cau exhausted (stock == 0)")
	assert_eq(int(wave_obs[1].run_rem), 0, "W2 run_remaining == 0")
	assert_true(Array(wave_obs[1].empty_nodes).has(str(ld.art_id)), "W2 hoa_cau Formation node marked empty")
	assert_eq(int(wave_obs[1].run_pb), 1, "W2 run_pb_charges == 1")
	assert_eq(int(wave_obs[1].pb_uses), 1, "W2 Phù Bảo still has 1 use")
	assert_true(bool(wave_obs[1].has_prep), "W2 Offense Prep carries over")

	# Wave 3: hoa_cau exhausted (0) AND PB exhausted (0 & marked empty), Prep still active
	assert_eq(int(wave_obs[2].hc_stock), 0, "W3 hoa_cau still 0")
	assert_eq(int(wave_obs[2].run_pb), 0, "W3 run_pb_charges == 0")
	assert_eq(int(wave_obs[2].pb_uses), 0, "W3 Phù Bảo uses_per_fight == 0")
	assert_true(Array(wave_obs[2].empty_nodes).has(str(ld.art_id)), "W3 hoa_cau marked empty")
	assert_true(Array(wave_obs[2].empty_nodes).has("phu_bao"), "W3 exhausted Phù Bảo marked empty")
	assert_true(bool(wave_obs[2].has_prep), "W3 Offense Prep carries over")

	# Post-run deduction on Survival (talisman_keep_pct == 0)
	assert_eq(Talismans.owned_talisman_qty(s.db, s.player.id, "hoa_cau", 2), 0, "both hoa_cau deducted on survival")
	assert_eq(Talismans.owned_talisman_qty(s.db, s.player.id, "liet_hoa_phu", 2), 0, "1 Offense Prep deducted on survival")
	assert_true(s.db.get_record("items", str(ld.pb_id)).is_empty(), "Phù Bảo burned to ash at 0 charges on survival")
	assert_true(s.player.slotted_phu_bao.is_empty(), "Phù Bảo unslotted cleanly")
	assert_true(s.player.slotted_talismans.is_empty(), "exhausted hoa_cau auto-unslotted cleanly")
	s.shutdown()

	# 2. Edge case: Safety Latch SAFE (default) fires 0 Phù Bảo charges across all 3 waves and preserves 2/3 charges.
	var s_safe := _make_session(gd, 8102)
	_prep_ns_gate(s_safe)
	var ld_safe: Dictionary = _setup_tribulation_loadout(s_safe, 2)
	var safe_pb_uses: Array = []
	s_safe.tribulation_fight_fn = func(req: FightRequest, wctx: Dictionary) -> FightResult:
		safe_pb_uses.append(int(req.a.phu_bao.get("uses_per_fight", -1)))
		# Even if a faulty stub attempts pb_spent_out=1 while SAFE, runner enforces 0 charges spent.
		wctx.pb_spent_out = 1
		return _stub_fight(FightResult.Winner.A, 4000.0, 6400.0, 2000.0, 4000.0, 1)
	var res_safe: Dictionary = s_safe.breakthrough()
	assert_true(bool(res_safe.ok), "SAFE latch tribulation ok")
	assert_eq(safe_pb_uses, [0, 0, 0], "SAFE latch passes 0 Phù Bảo uses on all 3 waves")
	assert_eq(int(s_safe.last_tribulation.get("phu_bao_charges_used", -1)), 0, "0 Phù Bảo charges spent when SAFE")
	assert_eq(int(s_safe.db.get_record("items", str(ld_safe.pb_id)).get("charges", 0)), 2, "2/3 charges preserved intact")
	assert_false(s_safe.player.slotted_phu_bao.is_empty(), "Phù Bảo remains slotted when SAFE")
	s_safe.shutdown()


func test_ac1_w1_predeath_deduction_prevents_estate_inheritance_of_spent_charges() -> void:
	var gd := _gd_tk_forced()

	# Case A: Wave 3 Death in One-Life mode with living estate heir -> Phù Bảo burned to ash BEFORE items_on_death!
	var s := _make_session(gd, 8103, KarmicRules.MODE_ONE_LIFE)
	_prep_ns_gate(s)
	var ld: Dictionary = _setup_tribulation_loadout(s, 2)
	# Create a living child heir (parent_id indexes db.children_of(player.id)) so db.items_on_death transfers estate to heir_id
	var heir_id: String = s.db.add("people", {
		"name": "Phù Kế Thừa",
		"alive": true,
		"is_beast": false,
		"realm_index": 2,
		"location_id": s.player.location_id,
		"parent_id": s.player.id,
	})

	s.tribulation_fight_fn = func(_req: FightRequest, wctx: Dictionary) -> FightResult:
		var wk: int = int(wctx.wave)
		if wk == 1:
			wctx.spent_out[str(ld.art_id)] = 2
			return _stub_fight(FightResult.Winner.A, 4500.0, 6400.0, 2000.0, 4000.0, 1)
		if wk == 2:
			return _stub_fight(FightResult.Winner.A, 2200.0, 6400.0, 1500.0, 4000.0, 1)
		# Wave 3 Death
		return _stub_fight(FightResult.Winner.B, 0.0, 6400.0, 0.0, 4000.0, 0)

	s.tribulation_prep = {
		"offense_prep": {"template": "liet_hoa_phu", "tier": 2},
		"phu_bao_armed": true,
	}
	var res: Dictionary = s.breakthrough()
	assert_true(bool(res.ok), "Wave 3 death resolved cleanly")
	assert_true(s.life_over and not s.player.alive, "player died on Wave 3")
	assert_true(s.db.get_record("items", str(ld.pb_id)).is_empty(), "W1: Phù Bảo burned to ash BEFORE _end_life / items_on_death")
	var heir_pb: Array = s.db.items_of(heir_id).filter(func(it): return bool(it.get("is_phu_bao", false)))
	assert_eq(heir_pb.size(), 0, "W1: estate heir receives 0 Phù Bảo charges after 2/2 burned on death")
	assert_eq(Talismans.owned_talisman_qty(s.db, heir_id, "hoa_cau", 2), 0, "W1: heir receives 0 spent hoa_cau")
	assert_eq(Talismans.owned_talisman_qty(s.db, heir_id, "liet_hoa_phu", 2), 0, "W1: heir receives 0 spent Offense Prep")
	s.shutdown()

	# Case B: Wave 2 Death after firing only 1 of 2 Phù Bảo charges -> heir inherits charges == 1 (never 2)!
	var s2 := _make_session(gd, 8104, KarmicRules.MODE_ONE_LIFE)
	_prep_ns_gate(s2)
	var ld2: Dictionary = _setup_tribulation_loadout(s2, 2)
	var heir2_id: String = s2.db.add("people", {
		"name": "Phù Kế Thừa Nhị",
		"alive": true,
		"is_beast": false,
		"realm_index": 2,
		"location_id": s2.player.location_id,
		"parent_id": s2.player.id,
	})
	s2.tribulation_fight_fn = func(_req: FightRequest, wctx: Dictionary) -> FightResult:
		if int(wctx.wave) == 1:
			return _stub_fight(FightResult.Winner.A, 3500.0, 6400.0, 2000.0, 4000.0, 1)
		return _stub_fight(FightResult.Winner.B, 0.0, 6400.0, 0.0, 4000.0, 0)
	s2.tribulation_prep = {"phu_bao_armed": true}
	var res2: Dictionary = s2.breakthrough()
	assert_true(bool(res2.ok) and s2.life_over, "Wave 2 death resolved")
	var pb_after: Dictionary = s2.db.get_record("items", str(ld2.pb_id))
	assert_false(pb_after.is_empty(), "1/3 Phù Bảo survives into estate")
	assert_eq(int(pb_after.get("charges", -1)), 1, "W1: surviving Phù Bảo committed 2 -> 1 charge BEFORE items_on_death")
	assert_eq(str(pb_after.get("owner_id", "")), heir2_id, "estate heir received the 1-charge Phù Bảo")
	s2.shutdown()


func test_ac1_tribulation_isolated_keep_rng_canonical_order_and_stack_deduction() -> void:
	var gd := _gd_tk_forced()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var c := TestFixtures.character({"hoa": 80, "thuy": 60}, 80, 3, 0)
	c.id = "p_keep_test"
	db.put("people", c.to_dict())

	# Give Offense Prep (liet_hoa_phu t2), Defense Prep (thiet_cot_phu t2),
	# Ordinary slot hoa_cau t2 (multiple stacks: bound + mkt_a + mkt_c), Free slot kim_cuong t2
	_give(db, c.id, items.talisman("liet_hoa_phu", 2, 2))
	_give(db, c.id, items.talisman("thiet_cot_phu", 2, 2))
	var hc_b: Dictionary = items.talisman("hoa_cau", 1, 2)
	hc_b["bound"] = true
	hc_b["origin_market"] = "mkt_z"
	var hc_b_id: String = _give(db, c.id, hc_b)
	var hc_a: Dictionary = items.talisman("hoa_cau", 2, 2)
	hc_a["bound"] = false
	hc_a["origin_market"] = "mkt_a"
	var hc_a_id: String = _give(db, c.id, hc_a)
	var hc_c: Dictionary = items.talisman("hoa_cau", 2, 2)
	hc_c["bound"] = false
	hc_c["origin_market"] = "mkt_c"
	var hc_c_id: String = _give(db, c.id, hc_c)
	_give(db, c.id, items.talisman("kim_cuong", 3, 2))

	assert_true(bool(Talismans.slot_combat_talisman(db, c, gd, "hoa_cau", 2, {"free_slot": false}).ok), "slot hoa_cau ordinary")
	assert_true(bool(Talismans.slot_combat_talisman(db, c, gd, "kim_cuong", 2, {"free_slot": true}).ok), "slot kim_cuong free")

	var sh := StatSheet.new()
	sh.add_mod("test", "talisman_keep_pct", 50.0, StatSheet.KIND_ITEM)   # p_keep = 50 / 150 = 1/3

	var outer_rng := rng(991234)
	var outer_state_before: int = outer_rng.state

	var tk_result := {
		"world_seed": 202605,
		"tribulation_id": 777888,
		"phu_bao_charges_used": 0,
		"offense_prep": {"template": "liet_hoa_phu", "tier": 2},
		"defense_prep": {"template": "thiet_cot_phu", "tier": 2},
		"slotted_talisman_usages": [
			{"slot": 5, "free_slot": true, "art_id": "tal:kim_cuong:t2", "template": "kim_cuong", "tier": 2, "fired": 2},
			{"slot": 2, "free_slot": false, "art_id": "tal:hoa_cau:t2", "template": "hoa_cau", "tier": 2, "fired": 3},
		],
	}
	var settled: Dictionary = TribulationRunner.settle_talismans(db, c, gd, sh, tk_result, 202605)
	assert_eq(outer_rng.state, outer_state_before, "AC-TK-20: outer session.rng state byte-identical")

	# Verify strict canonical draw order: Offense Prep -> Defense Prep -> Ordinary slot (3 firings) -> Free slot (2 firings)
	var dorder: Array = Array(settled.draw_order)
	assert_eq(dorder.size(), 7, "1 + 1 + 3 + 2 == 7 keep rolls executed")
	assert_eq(str(dorder[0].source), "offense_prep", "draw 0 is offense_prep")
	assert_eq(str(dorder[1].source), "defense_prep", "draw 1 is defense_prep")
	assert_eq(str(dorder[2].template), "hoa_cau", "draw 2 is ordinary slot hoa_cau firing 1")
	assert_eq(int(dorder[2].index), 1, "draw 2 firing index 1")
	assert_eq(str(dorder[3].template), "hoa_cau", "draw 3 is ordinary slot hoa_cau firing 2")
	assert_eq(int(dorder[3].index), 2, "draw 3 firing index 2")
	assert_eq(str(dorder[4].template), "hoa_cau", "draw 4 is ordinary slot hoa_cau firing 3")
	assert_eq(int(dorder[4].index), 3, "draw 4 firing index 3")
	assert_eq(str(dorder[5].template), "kim_cuong", "draw 5 is free_slot kim_cuong firing 1")
	assert_eq(str(dorder[6].template), "kim_cuong", "draw 6 is free_slot kim_cuong firing 2")

	# Verify exact parity with independent local (tribulation_id, "talisman_keep") RNG
	var ref_rng: RandomNumberGenerator = TribulationRules.talisman_keep_rng(202605, 777888)
	var hc_unkept_expected: int = 0
	for i in dorder.size():
		var expected_kept: bool = Talismans.roll_keep(sh, gd, ref_rng)
		assert_eq(bool(dorder[i].kept), expected_kept, "draw %d matches isolated keyed RNG" % i)
		if str(dorder[i].template) == "hoa_cau" and not expected_kept:
			hc_unkept_expected += 1
	# Verify universal multi-stack deduction order on hoa_cau (bound first -> mkt_a -> mkt_c)
	var left_total: int = Talismans.owned_talisman_qty(db, c.id, "hoa_cau", 2)
	assert_eq(left_total, 5 - hc_unkept_expected, "exact hoa_cau units deducted")
	if hc_unkept_expected >= 1:
		assert_true(db.get_record("items", hc_b_id).is_empty(), "bound stack drained first")
	if hc_unkept_expected >= 2:
		assert_eq(int(db.get_record("items", hc_a_id).get("qty", 0)), maxi(0, 2 - (hc_unkept_expected - 1)), "mkt_a drained before mkt_c")
		assert_eq(int(db.get_record("items", hc_c_id).get("qty", 0)), 2, "mkt_c untouched while mkt_a has stock")


# --- AC-2: Trade Goods Formula E `talisman1..4`, Formula I `crafted_origin`, & `_calibrate()` ---

func test_ac2_trade_goods_formula_e_formula_i_and_calibrate() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)

	# 1. Formula E tier-based talisman class mapping (never undefined talisman5!)
	var t0_hc: Dictionary = items.talisman("hoa_cau", 1, 0)
	var t1_hc: Dictionary = items.talisman("hoa_cau", 1, 1)
	var t2_hc: Dictionary = items.talisman("hoa_cau", 1, 2)
	var t3_hc: Dictionary = items.talisman("hoa_cau", 1, 3)
	var t4_prep: Dictionary = items.talisman("liet_hoa_phu", 1, 4)
	var suc_dia: Dictionary = items.talisman("suc_dia", 1)
	var than_hanh: Dictionary = items.talisman("than_hanh", 1)
	var pha_canh: Dictionary = items.talisman("pha_canh", 1)
	var pb_t2: Dictionary = items.phu_bao(2, "fire_sword", "hoa", 18, "m1")

	assert_eq(items.value_of(t4_prep), 9600, "T4 Fight-Start Prep V_q0 == 9,600")
	assert_eq(CraftEconomy.class_of_item(gd, t0_hc, float(items.value_of(t0_hc))), "talisman1", "T0 -> talisman1")
	assert_eq(CraftEconomy.class_of_item(gd, t1_hc, float(items.value_of(t1_hc))), "talisman2", "T1 -> talisman2")
	assert_eq(CraftEconomy.class_of_item(gd, t2_hc, float(items.value_of(t2_hc))), "talisman3", "T2 -> talisman3")
	assert_eq(CraftEconomy.class_of_item(gd, t3_hc, float(items.value_of(t3_hc))), "talisman4", "T3 -> talisman4")
	assert_eq(CraftEconomy.class_of_item(gd, t4_prep, float(items.value_of(t4_prep))), "talisman4", "T4 Prep (9,600) -> talisman4 (never talisman5)")
	assert_eq(CraftEconomy.class_of_item(gd, suc_dia, float(items.value_of(suc_dia))), "talisman3", "fixed_tier 2 suc_dia -> talisman3")
	assert_eq(CraftEconomy.class_of_item(gd, than_hanh, float(items.value_of(than_hanh))), "talisman2", "fixed_tier 1 than_hanh -> talisman2")
	assert_eq(CraftEconomy.class_of_item(gd, pha_canh, float(items.value_of(pha_canh))), "talisman3", "fixed_tier 2 pha_canh -> talisman3")
	assert_eq(CraftEconomy.class_of_item(gd, pb_t2, float(items.value_of(pb_t2))), "", "bespoke Phù Bảo excluded from normal talisman classes")

	# 2. CraftEconomy.specs(gd): talisman1..4 groups non-empty, exclude linh_thach_khoang, mu_c == [2.40, 2.62, 2.80, 3.00]
	var sp: Dictionary = CraftEconomy.specs(gd)
	var expected_min_r: Array[int] = [1, 2, 3, 4]
	var expected_mu: Array[float] = [2.40, 24.0 * 6.0 / 55.0, 2.80, 3.00]
	for idx in 4:
		var cid: String = "talisman%d" % (idx + 1)
		assert_true(sp.has(cid), "%s wired in CraftEconomy.specs" % cid)
		var rr: Dictionary = sp[cid].recipes[0]
		var grp: Array = Array(rr.group)
		assert_false(grp.is_empty(), "%s group non-empty" % cid)
		assert_false(grp.has("linh_thach_khoang"), "%s excludes linh_thach_khoang" % cid)
		for mid in grp:
			var mdef: Dictionary = gd.material(str(mid))
			assert_true(int(mdef.get("rarity", 0)) >= expected_min_r[idx], "%s good %s has rarity >= %d" % [cid, mid, expected_min_r[idx]])
		assert_near(float(rr.mu), expected_mu[idx], 0.005, "%s mu_c matches %.2f" % [cid, expected_mu[idx]])
	assert_false(sp.has("talisman5"), "talisman5 never exists")

	# 3. Formula I crafted_origin verbatim tie-breaks (shared -> current_market -> lowest lex in marketless region)
	assert_eq(TradeGoods.crafted_origin([
		{"value": 50, "qty": 2, "origin_market": "mk:s2"},
		{"value": 100, "qty": 1, "origin_market": "mk:s2"},
	], "mk:s1"), "mk:s2", "shared-origin tie returns shared origin")
	assert_eq(TradeGoods.crafted_origin([
		{"value": 100, "qty": 1, "origin_market": "mkt_east"},
		{"value": 100, "qty": 1, "origin_market": "mkt_west"},
	], "mk:s1"), "mk:s1", "differing-origin tie at mk:s1 inherits mk:s1")
	assert_eq(TradeGoods.crafted_origin([
		{"value": 100, "qty": 1, "origin_market": ""},
		{"value": 100, "qty": 1, "origin_market": "mkt_east"},
	], "mk:s1"), "mk:s1", "untagged tie at mk:s1 inherits mk:s1")
	assert_eq(TradeGoods.crafted_origin([
		{"value": 100, "qty": 1, "origin_market": "mkt_west"},
		{"value": 100, "qty": 1, "origin_market": "mkt_east"},
	], ""), "mkt_east", "marketless differing-origin tie picks lexicographically smallest mkt_east")

	# Also verify herb potency inclusion through Talismans.origin_market_of_inputs
	var db_o := WorldDB.new()
	var c_o := TestFixtures.character({"hoa": 50})
	c_o.id = "p_orig"
	db_o.put("people", c_o.to_dict())
	var tal_svc := Talismans.new(gd, db_o, items)
	var h_tie: Dictionary = items.herb("hoa_linh_chi", 10.0)
	h_tie["origin_market"] = "mkt_east"
	var h_val: int = items.herb_value(h_tie)
	var h_tie_id: String = _give(db_o, c_o.id, h_tie)
	var m_unit: int = maxi(1, int(gd.material("yeu_cot").get("base_value", 10)))
	var m_qty: int = maxi(1, int(round(float(h_val) / float(m_unit))))
	var m_tie: Dictionary = items.material("yeu_cot", m_qty)
	m_tie["origin_market"] = "mkt_west"
	var m_tie_id: String = _give(db_o, c_o.id, m_tie)
	if m_qty * m_unit == h_val:
		assert_eq(tal_svc.origin_market_of_inputs(c_o, [{"id": m_tie_id, "take": m_qty}], {"id": h_tie_id, "take": 1}, "mk:s1"),
			"mk:s1", "Talismans herb-potency tie at mk:s1 -> mk:s1")
		assert_eq(tal_svc.origin_market_of_inputs(c_o, [{"id": m_tie_id, "take": m_qty}], {"id": h_tie_id, "take": 1}, ""),
			"mkt_east", "Talismans herb-potency marketless tie -> lex smallest mkt_east")
	else:
		# Dominant input wins when herb potency > material value
		var expected_dom: String = "mkt_east" if h_val > m_qty * m_unit else "mkt_west"
		assert_eq(tal_svc.origin_market_of_inputs(c_o, [{"id": m_tie_id, "take": m_qty}], {"id": h_tie_id, "take": 1}, "mk:s1"),
			expected_dom, "Talismans herb-potency dominant input origin")
		assert_eq(tal_svc.origin_market_of_inputs(c_o, [{"id": m_tie_id, "take": 1}], {"id": h_tie_id, "take": 1}, ""),
			"mkt_east", "Talismans herb-potency tie in marketless region -> mkt_east")
	assert_eq(TradeGoods.crafted_origin([
		{"val": float(h_val), "origin": "mkt_west"},
		{"val": float(h_val), "origin": "mkt_east"},
	], ""), "mkt_east", "held herb potency tie resolves identically")

	# 4. WorldEconomy._calibrate() succeeds cleanly with talisman1..4 wired
	var r := rng(7)
	var db_w: WorldDB = WorldBuilder.new(gd, TestFixtures.tree()).generate(r, "7")
	WorldEconomy._calibrate(gd, db_w)
	var mkts: Array = WorldEconomy._sorted_markets(db_w)
	assert_true(mkts.size() > 0, "continent markets calibrated")
	for m in mkts:
		for cid in ["talisman1", "talisman2", "talisman3", "talisman4"]:
			assert_true(m.crafted.has(cid), "%s has calibrated %s" % [str(m.id), cid])
			assert_near(float(m.crafted[cid].p), 1.0, 1e-6, "%s %s starts at P == 1.0" % [str(m.id), cid])


# --- AC-3: WorldMoney.season() `pool:<m.sect_id>` NPC Ink Burn & AC-RE-60 Treasury Rule ---

func _make_ink_fixture(pool_balance: float, out_t1: float = 320.0, ps_override: Variant = null) -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("sects", {
		"id": "s1",
		"name": "Phù Tông",
		"kind": "great",
		"status": "active",
		"treasury": 10000.0,
		"levels": {"holdings": 0, "trade": 0, "military": 0, "institutions": 0},
		"dials": {"tax": 2, "openness": 2},
		"cash_costs": 0.0,
		"gross_income": 0.0,
	})
	db.put("regions", {
		"id": "r1",
		"name": "Phù Châu",
		"holder": "s1",
		"places": ["pl1"],
		"production_value": {},
		"price_index": {},
	})
	db.put("places", {
		"id": "pl1",
		"name": "Phù Thành",
		"kind": "city",
		"market": true,
		"region_id": "r1",
		"holder": "s1",
	})
	var t1_rec: Dictionary = {"kind": "talisman", "tier": 1, "p": 1.0, "out": out_t1, "d": 320.0, "d_min": 20.0}
	if ps_override != null:
		t1_rec["ps_at"] = float(ps_override)
	db.put(WorldEconomy.TABLE, {
		"id": "mk:s1",
		"sect_id": "s1",
		"hub_place_id": "pl1",
		"classes": {},
		"crafted": {"talisman1": t1_rec},
		"regions": {"r1": {"d": 0.0, "acc": 1.0}},
		"fill": [1.0, 1.0, 1.0, 1.0, 1.0],
		"turnover": 0.0,
		"turnover_player": 0.0,
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:s1", "balance": pool_balance})
	var money := MoneyLedger.new(db)
	money.open_season()
	return {"gd": gd, "db": db, "money": money}


func test_ac3_world_money_npc_talisman_ink_burn_and_treasury_rule() -> void:
	# Baseline (out == 0): captures normal sect season upkeep so we prove talisman_npc_ink adds 0.0 LT debit to sect:s1
	var f0: Dictionary = _make_ink_fixture(500.0, 0.0)
	var money0: MoneyLedger = f0.money
	var res0: Dictionary = WorldMoney.season(f0.gd, f0.db, money0)
	assert_near(float(res0.get("talisman_npc_ink", 0.0)), 0.0, 1e-6, "zero output burns 0 LT")
	var base_sect_bal: float = money0.balance("sect:s1")

	# Case 1: pool:s1 = 500, out[mk:s1, talisman1] = 320, ps_at = 0.80 -> raw = 0.625 * (320 / 0.80) = 250 LT
	var f1: Dictionary = _make_ink_fixture(500.0, 320.0)
	var money1: MoneyLedger = f1.money
	var db1: WorldDB = f1.db
	var res1: Dictionary = WorldMoney.season(f1.gd, db1, money1)
	assert_near(float(res1.get("talisman_npc_ink", 0.0)), 250.0, 1e-6, "burns exact 250 LT from pool:s1")
	assert_near(money1.balance("pool:s1"), 250.0, 1e-6, "pool:s1 drops 500 -> 250")
	assert_near(money1.balance("sect:s1"), base_sect_bal, 1e-6, "AC-RE-60: sect:s1 treasury untouched by talisman ink burn")
	var books1: Dictionary = db1.get_record(MoneyLedger.TABLE, MoneyLedger.BOOKS)
	assert_near(float(books1.burned.get("burn_craft", 0.0)), 250.0, 1e-6, "booked under burn_craft")
	assert_near(money1.season_check().gap, 0.0, 1e-6, "Formula H gap == 0")

	# Case 2: pool:s1 = 200 -> clamps cleanly to 200 LT leaving pool:s1 == 0, sect:s1 == base_sect_bal, gap == 0
	var f2: Dictionary = _make_ink_fixture(200.0, 320.0)
	var money2: MoneyLedger = f2.money
	var db2: WorldDB = f2.db
	var res2: Dictionary = WorldMoney.season(f2.gd, db2, money2)
	assert_near(float(res2.get("talisman_npc_ink", 0.0)), 200.0, 1e-6, "clamps cleanly to 200 LT")
	assert_near(money2.balance("pool:s1"), 0.0, 1e-6, "pool:s1 clamped at 0.0 (never negative)")
	assert_near(money2.balance("sect:s1"), base_sect_bal, 1e-6, "AC-RE-60: sect:s1 treasury untouched under pool clamp")
	assert_near(money2.season_check().gap, 0.0, 1e-6, "Formula H gap == 0 under clamp")

	# Edge case: ps_at == 0.0 floors cleanly at max(0.05, 0.0) == 0.05 with zero div/0 (0.625 * 4 / 0.05 = 50 LT)
	var f3: Dictionary = _make_ink_fixture(500.0, 4.0, 0.0)
	var money3: MoneyLedger = f3.money
	var db3: WorldDB = f3.db
	var res3: Dictionary = WorldMoney.season(f3.gd, db3, money3)
	assert_near(float(res3.get("talisman_npc_ink", 0.0)), 50.0, 1e-6, "ps_at == 0.0 floors at 0.05 -> 50 LT, zero div/0")
	assert_near(money3.balance("pool:s1"), 450.0, 1e-6, "pool:s1 == 450")
	assert_near(money3.balance("sect:s1"), base_sect_bal, 1e-6, "sect:s1 untouched")
	assert_near(money3.season_check().gap, 0.0, 1e-6, "Formula H gap == 0 at ps_at == 0.0")

	# Verify full S7 conservation with talisman NPC ink burn on a generated continent world
	var gd := game_data()
	var r := rng(7)
	var db_w: WorldDB = WorldBuilder.new(gd, TestFixtures.tree()).generate(r, "7")
	MapProduction.season(gd, db_w, true)
	var money_w := MoneyLedger.new(db_w)
	money_w.open_season()
	WorldEconomy.season(gd, db_w, money_w)
	var wm_out: Dictionary = WorldMoney.season(gd, db_w, money_w, 1200, 0)
	assert_true(float(wm_out.get("talisman_npc_ink", 0.0)) >= 0.0, "world S7 ran talisman_npc_ink pass")
	assert_near(money_w.season_check().gap, 0.0, 0.5, "world S7 preserves Formula H conservation (gap == 0)")


# --- AC-4: Bespoke Phù Bảo 3-Branch Collector Resale, Crafted-Class Dp, & Slotted Auto-Unslot ---

func _make_collector_fixture(pool_balance: float, with_talisman4: bool = true) -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	db.put("sects", {
		"id": "s1",
		"name": "Thương Tông",
		"kind": "great",
		"status": "active",
		"treasury": 50000.0,
		"dials": {"openness": 2},
	})
	# Two places in region r1: city (w=8) + town (w=4) + town (w=4) -> wait: we want w_p / sum_w == 0.25!
	# city (w=8) + city (w=8) + town (w=4) + town (w=4) + great_seat (w=8) = 32; city share = 8 / 32 = 0.25!
	db.put("regions", {
		"id": "r1",
		"name": "Thương Châu",
		"holder": "s1",
		"places": ["pl_city", "pl_b", "pl_c", "pl_d"],
		"price_index": {"talisman4": 1.0, "talisman3": 1.0},
	})
	db.put("places", {"id": "pl_city", "name": "Chợ Chính", "kind": "city", "market": true, "region_id": "r1", "holder": "s1"})
	db.put("places", {"id": "pl_b", "name": "Thành B", "kind": "city", "market": true, "region_id": "r1", "holder": "s1"})
	db.put("places", {"id": "pl_c", "name": "Thành C", "kind": "city", "market": true, "region_id": "r1", "holder": "s1"})
	db.put("places", {"id": "pl_d", "name": "Thành D", "kind": "city", "market": true, "region_id": "r1", "holder": "s1"})
	# Also an on-continent marketless region r_wild (holder == "")
	db.put("regions", {"id": "r_wild", "name": "Hoang Địa", "holder": "", "places": ["pl_wild"]})
	db.put("places", {"id": "pl_wild", "name": "Dã Thị", "kind": "village", "market": true, "region_id": "r_wild"})

	var crafted := {}
	if with_talisman4:
		crafted["talisman4"] = {"kind": "talisman", "tier": 4, "p": 1.0, "d": 4000.0, "d_min": 200.0, "s": 4000.0}
	crafted["talisman3"] = {"kind": "talisman", "tier": 3, "p": 1.0, "d": 2000.0, "d_min": 200.0, "s": 2000.0}
	db.put(WorldEconomy.TABLE, {
		"id": "mk:s1",
		"sect_id": "s1",
		"hub_place_id": "pl_city",
		"primary_market_place_id": "pl_city",
		"season": 1,
		"classes": {},
		"crafted": crafted,
		"regions": {"r1": {"d": 0.0, "p_loc": {"talisman4": 1.0, "talisman3": 1.0}, "d_r": {}}},
		"player": {"sold_at": {"pl_city": {"talisman4": 1000.0}}},
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:s1", "balance": pool_balance})
	var c := TestFixtures.character({"hoa": 60}, 60, 2, 0)
	c.id = "p_seller"
	c.location_id = "pl_city"
	c.linh_thach = 1000
	db.put("people", c.to_dict())
	var mkt := Market.new(gd, db, items)
	var sh := StatSheet.new()
	return {"gd": gd, "db": db, "items": items, "c": c, "mkt": mkt, "sheet": sh}


func test_ac4_phu_bao_3branch_collector_crafted_dp_slotted_unslot_and_reserved_guard() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var mk_pb := func(charges: int = 2) -> Dictionary:
		var pb: Dictionary = items.phu_bao(2, "fire_sword", "hoa", 18, "maker_1", {"charges": charges})
		pb["v_q0"] = 6300
		pb["charges"] = charges
		pb["max_charges"] = 3
		pb["bound"] = false
		return pb

	assert_eq(items.value_of(mk_pb.call(2)), 4200, "2/3-charge T2 Phù Bảo value_of == 4,200")

	# Branch 1: Off-continent (WorldEconomy.TABLE empty) -> pays exact 2,520 LT
	var off_db := WorldDB.new()
	off_db.put("places", {"id": "off_p", "name": "Off Market", "market": true})
	var c_off := TestFixtures.character({"hoa": 60}, 60, 2, 0)
	c_off.id = "p_off"
	c_off.location_id = "off_p"
	c_off.linh_thach = 0
	off_db.put("people", c_off.to_dict())
	var off_mkt := Market.new(gd, off_db, items)
	var pb1_id: String = _give(off_db, c_off.id, mk_pb.call(2))
	var q1: Dictionary = off_mkt.quote_sell(c_off, StatSheet.new(), "off_p", pb1_id)
	assert_true(bool(q1.ok) and int(q1.branch) == 1 and int(q1.capped_offer) == 2520, "Branch 1 quote == 2,520")
	var r1: Dictionary = off_mkt.sell(c_off, StatSheet.new(), "off_p", pb1_id)
	assert_true(bool(r1.ok) and int(r1.paid) == 2520, "Branch 1 pays exact 2,520")
	assert_eq(c_off.linh_thach, 2520, "off-continent purse += 2,520")

	# Branch 2: On-continent marketless (sect_id == "") -> refused cleanly, 0 LT, item kept
	var f2: Dictionary = _make_collector_fixture(10000.0)
	var pb2_id: String = _give(f2.db, f2.c.id, mk_pb.call(2))
	var r2: Dictionary = f2.mkt.sell(f2.c, f2.sheet, "pl_wild", pb2_id)
	assert_false(bool(r2.ok), "Branch 2 marketless refused")
	assert_eq(int(r2.get("branch", 0)), 2, "Branch 2")
	assert_eq(int(r2.get("paid", -1)), 0, "Branch 2 pays 0 LT")
	assert_false(f2.db.get_record("items", pb2_id).is_empty(), "Branch 2 keeps item")

	# Branch 3a: Dp = 4000 * 0.25 = 1000.0, q_sold = 1000 -> slip_read_only(1000, 0, 1000) = 2^(-0.7) ~= 0.615572
	# Offer = floor(4200 * 0.60 * 2^(-0.7)) = floor(1551.24...) = 1,551 LT; zero mutation to sell_pl/S/q_sold
	var f3: Dictionary = _make_collector_fixture(10000.0, true)
	var m3: Dictionary = f3.db.get_record(WorldEconomy.TABLE, "mk:s1")
	var money3 := MoneyLedger.new(f3.db, f3.c)
	money3.open_season()
	var pb3_id: String = _give(f3.db, f3.c.id, mk_pb.call(2))
	# Slot the Phù Bảo BEFORE selling to verify clean auto-unslot into terminal "Sold"!
	assert_true(bool(Talismans.slot_phu_bao(f3.db, f3.c, pb3_id).ok), "slotted Phù Bảo before collector sale")
	assert_eq(str(f3.c.slotted_phu_bao.get("item_id", "")), pb3_id, "Phù Bảo is Slotted")

	var expected_slip: float = EconomyRules.slip_read_only(gd.file(WorldEconomy.FILE), "talisman", 1000.0, 1000.0)
	var expected_offer: int = maxi(1, int(floor(4200.0 * 0.60 * expected_slip)))
	var q3: Dictionary = f3.mkt.quote_sell(f3.c, f3.sheet, "pl_city", pb3_id)
	assert_true(bool(q3.ok), "Branch 3a quote ok")
	assert_near(float(q3.slip_eff), expected_slip, 1e-6, "Branch 3a crafted-class Dp=1000 slip_read_only exact")
	assert_eq(int(q3.offer_raw), expected_offer, "Branch 3a offer_raw matches Dp=1000 (not Dp=1)")
	assert_false(bool(q3.is_capped), "Branch 3a uncapped at pool 10,000")

	var r3: Dictionary = f3.mkt.sell(f3.c, f3.sheet, "pl_city", pb3_id)
	assert_true(bool(r3.ok), "Branch 3a sell succeeded")
	assert_eq(int(r3.paid), expected_offer, "Branch 3a paid exact offer")
	assert_true(f3.c.slotted_phu_bao.is_empty(), "Slotted Phù Bảo auto-unslotted on sale")
	var sev: Array = Array(r3.get("sync_events", []))
	assert_eq(sev.size(), 1, "1 sync event emitted for unslotted Phù Bảo")
	assert_eq(str(sev[0].terminal_state), "Sold", "terminal_state == Sold (distinct from Exhausted)")
	assert_near(float(m3.player.sold_at.pl_city.talisman4), 1000.0, 1e-6, "AC-TG-33: q_sold untouched")
	assert_eq(float(m3.player.get("sell", {}).get("talisman4", 0.0)), 0.0, "AC-TG-33: sell_pl untouched")
	assert_near(float(m3.crafted.talisman4.s), 4000.0, 1e-6, "AC-TG-33: S untouched")
	assert_near(money3.season_check().gap, 0.0, 1e-6, "Branch 3a Formula H gap == 0")

	# Branch 3b: pool = 500 -> AC-TG-26 capped-offer preview (is_capped == true, capped_offer == 500), confirmed pays 500
	var f3_cap: Dictionary = _make_collector_fixture(500.0, true)
	var pb_cap_id: String = _give(f3_cap.db, f3_cap.c.id, mk_pb.call(2))
	var q_cap: Dictionary = f3_cap.mkt.quote_sell(f3_cap.c, f3_cap.sheet, "pl_city", pb_cap_id)
	assert_true(bool(q_cap.ok) and bool(q_cap.is_capped) and int(q_cap.capped_offer) == 500, "AC-TG-26 preview capped_offer == 500")
	var r_cap_hold: Dictionary = f3_cap.mkt.sell(f3_cap.c, f3_cap.sheet, "pl_city", pb_cap_id)
	assert_false(bool(r_cap_hold.ok), "unconfirmed pool cap does not execute sale")
	assert_true(bool(r_cap_hold.get("needs_confirm", false)), "unconfirmed pool cap returns needs_confirm")
	var r_cap_ok: Dictionary = f3_cap.mkt.sell(f3_cap.c, f3_cap.sheet, "pl_city", pb_cap_id, {"confirm_shortfall": true})
	assert_true(bool(r_cap_ok.ok) and int(r_cap_ok.paid) == 500, "confirmed pool-capped sale pays 500")

	# Branch 3c: pool = 0 -> refuses cleanly, item kept
	var f3_zero: Dictionary = _make_collector_fixture(0.0, true)
	var pb_zero_id: String = _give(f3_zero.db, f3_zero.c.id, mk_pb.call(2))
	var r_zero: Dictionary = f3_zero.mkt.sell(f3_zero.c, f3_zero.sheet, "pl_city", pb_zero_id)
	assert_false(bool(r_zero.ok), "pool == 0 refuses sale")
	assert_false(f3_zero.db.get_record("items", pb_zero_id).is_empty(), "item kept when pool == 0")

	# Branch 3d: missing m.crafted["talisman4"] -> falls back to slip_eff == 1.0 (pays 2,520)
	var f3_fb: Dictionary = _make_collector_fixture(10000.0, false)
	var pb_fb_id: String = _give(f3_fb.db, f3_fb.c.id, mk_pb.call(2))
	var r_fb: Dictionary = f3_fb.mkt.sell(f3_fb.c, f3_fb.sheet, "pl_city", pb_fb_id)
	assert_true(bool(r_fb.ok) and is_equal_approx(float(r_fb.slip_eff), 1.0) and int(r_fb.paid) == 2520, "missing talisman4 fallback slip_eff == 1.0")

	# Slotted normal talisman stack: partial sale keeps Slotted; emptying stack auto-unslots into "Sold"
	var tal_stk: Dictionary = items.talisman("hoa_cau", 2, 2)
	var tal_id: String = _give(f3.db, f3.c.id, tal_stk)
	assert_true(bool(Talismans.slot_combat_talisman(f3.db, f3.c, gd, "hoa_cau", 2).ok), "slotted hoa_cau stack")
	var r_part: Dictionary = f3.mkt.sell(f3.c, f3.sheet, "pl_city", tal_id)
	assert_true(bool(r_part.ok), "partial sale of slotted talisman ok")
	assert_eq(f3.c.slotted_talismans.size(), 1, "partial sale (qty 2 -> 1) keeps stack Slotted")
	var r_last: Dictionary = f3.mkt.sell(f3.c, f3.sheet, "pl_city", tal_id)
	assert_true(bool(r_last.ok), "final unit sale ok")
	assert_eq(f3.c.slotted_talismans.size(), 0, "emptying slotted talisman via sale auto-unslots it")
	assert_eq(str(Array(r_last.get("sync_events", []))[0].terminal_state), "Sold", "normal talisman terminal_state == Sold")

	# Edge case: reserved: true sealing item (Phù Bảo and normal talisman) is refused (0 LT, item kept)
	var pb_res: Dictionary = mk_pb.call(2)
	pb_res["reserved"] = true
	var pb_res_id: String = _give(f3.db, f3.c.id, pb_res)
	var purse_before: int = f3.c.linh_thach
	var r_res_pb: Dictionary = f3.mkt.sell(f3.c, f3.sheet, "pl_city", pb_res_id)
	assert_false(bool(r_res_pb.ok), "reserved Phù Bảo refused")
	assert_eq(int(r_res_pb.get("paid", 0)), 0, "reserved Phù Bảo paid == 0")
	assert_eq(f3.c.linh_thach, purse_before, "0 LT paid for reserved Phù Bảo")
	assert_false(f3.db.get_record("items", pb_res_id).is_empty(), "reserved Phù Bảo kept")
