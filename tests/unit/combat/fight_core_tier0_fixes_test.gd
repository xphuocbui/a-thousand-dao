extends DaoTestSuite
## Regression & parity tests for Sprint 1 Wave 2 (Tier 0 Combat Engine Rules 0.1–0.6):
## - 0.1: Weapon element inheritance + is_common_rolled, [bow, physical], [saber]/[sabre]<->[sword],
##        [heavy]<->[slow] (>= 5s), >= 15% Phys->Element conversion tag propagation, multi-beast DR
## - 0.2: Counter-safe rolled vanilla pokes (Dipper Handle, Counterweight Palm, Remnant Score,
##        Serve a Term, Bar the Gate / Composed, Seventh Star Momentum) & 0-c_art cloud-in-the-pool echo fallback
## - 0.3: Dual-bar min(HP%, Soul%) threshold parity (Add a Voice), self-debuff resist bypass
##        (Into the Vent + Cool Ash / self-status resist), Rest-as-Charge (Held Rest +35% DR & +30%/s charge)
## - 0.4: AI guards (coin-shot <35% qi, cheap rolled empower charge protection, deep-lake-stance &
##        marching-dirge exit thresholds, when-the-season-comes 65% guard, plant-the-stele 3-stele/35% cap)
## - 0.6: NPC Combat Pill Belt auto-preload (pill-smoke x2 pills, grade = realm+1) & adapted_copy (-10% eff)

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const SA := FightProbeAdapter.SIDE_A
const SB := FightProbeAdapter.SIDE_B


func after_test() -> void:
	FightBackend.reset_for_tests()


func _require_probe() -> bool:
	assert_bool(FightBackend.is_native_available()).is_true()
	if not FightBackend.is_native_available():
		return false
	var core: Object = FightBackend.get_core()
	var is_dbg: bool = core != null and core.has_method(&"is_debug_build") and bool(core.call(&"is_debug_build"))
	if is_dbg:
		assert_bool(FightProbeAdapter.is_available()).is_true()
	return FightProbeAdapter.is_available()


func _probe(a: Dictionary, b: Dictionary, fight_seed: int = 7) -> FightProbeAdapter:
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert(loader.errors.is_empty(), "; ".join(loader.errors))
	var p := FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED, {}, false)
	assert(p != null, "FightProbeAdapter.create returned null")
	return p


func _compile_probe(bf_a: Dictionary, bf_b: Dictionary, fight_seed: int = 7) -> FightProbeAdapter:
	var gd := game_data()
	var bfc := BuildFileCompiler.new(gd)
	var rec_a: Dictionary = bfc.compile(bf_a)
	assert(bfc.errors.is_empty(), "compile A: %s" % "; ".join(bfc.errors))
	var rec_b: Dictionary = bfc.compile(bf_b)
	assert(bfc.errors.is_empty(), "compile B: %s" % "; ".join(bfc.errors))
	return _probe(rec_a, rec_b, fight_seed)


func _stack_sum(p: FightProbeAdapter, side: int, key: String, el: String) -> float:
	var arr: Array = p.get_side_state(side).get(key, []) as Array
	var total: float = 0.0
	for b in arr:
		if b is Dictionary and str((b as Dictionary).get("el", "")) == el:
			total += float((b as Dictionary).get("n", 0.0))
	return total


func _base_build_file(arts: Array, extra: Dictionary = {}) -> Dictionary:
	var bf := {
		"name": "test_fighter",
		"realm": 1,
		"layers": [0.0, 0.0, 0.0, 0.0, 0.0],
		"n_body": 2.0,
		"n_qi": 2.0,
		"ward": {"ws_base": 0.0, "block": 0.0, "payload": 0.0},
		"arts": arts,
	}
	for k in extra:
		bf[k] = extra[k]
	return bf


# ==============================================================================
# 0.1 Weapon Element Inheritance, Tag Aliasing, Conversion Propagation, Multi-Beast DR
# ==============================================================================

func test_01_weapon_element_inheritance_and_bow_physical_matching() -> void:
	if not _require_probe():
		return
	var gd := game_data()
	var db := WorldDB.new()
	var c := Character.new()
	c.id = "npc_wep_01"
	c.name = "Kiếm Khách"
	c.realm_index = 1
	c.linh_can.elements = {"kim": 80.0}
	var wep_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Kim Phi Kiếm",
		"base": "phi_kiem",
		"tier": 1,
		"grade": 2,
		"element": "kim",
		"owner_id": c.id,
		"affixes": [],
	})
	var bow_id: String = db.add("items", {
		"kind": "artifact",
		"name": "Thiết Cung",
		"base": "cung",
		"tier": 1,
		"grade": 2,
		"element": "",
		"owner_id": c.id,
		"affixes": [],
	})
	c.equipped = [wep_id, bow_id]
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet)
	var arts: Array = bf.get("arts", [])
	var found_sword := {}
	var found_bow := {}
	for a in arts:
		if a is Dictionary:
			if str(a.get("lib", "")) == "flying-sword-strike":
				found_sword = a
			elif str(a.get("lib", "")) == "pinning-arrow":
				found_bow = a
	assert_false(found_sword.is_empty(), "phi_kiem rolled flying-sword-strike")
	assert_true(bool(found_sword.get("is_common_rolled", false)), "flying-sword-strike flagged is_common_rolled")
	assert_eq(str(found_sword.get("element", "")), "metal", "el:kim inherited as engine element metal")
	assert_true("metal" in Array(found_sword.get("tags", [])), "metal tag inherited on flying-sword-strike")
	assert_false(found_bow.is_empty(), "cung rolled pinning-arrow")
	assert_true(bool(found_bow.get("is_common_rolled", false)), "pinning-arrow flagged is_common_rolled")

	# Verify [bow, physical] scoped mod boosts pinning-arrow damage in native engine
	var dummy_def := _base_build_file([], {"n_body": 20.0})
	var bow_base := _base_build_file([{"lib": "pinning-arrow", "is_common_rolled": true}])
	var bow_mod := _base_build_file(
		[{"lib": "pinning-arrow", "is_common_rolled": true}],
		{"modifiers": [{"key": "damage_more", "value": 50.0, "scope": ["bow", "physical"]}]}
	)
	var p0 := _compile_probe(bow_base, dummy_def)
	var p1 := _compile_probe(bow_mod, dummy_def)
	p0.set_t(3000)
	p0.set_art_ready(SA, 0, 3000)
	p0.set_basic_ready(SA, 99999)
	p0.act(SA)
	p1.set_t(3000)
	p1.set_art_ready(SA, 0, 3000)
	p1.set_basic_ready(SA, 99999)
	p1.act(SA)
	var d0: float = float(p0.get_side_field(SA, "dealt"))
	var d1: float = float(p1.get_side_field(SA, "dealt"))
	assert_true(d0 > 0.0, "pinning-arrow dealt damage")
	assert_true(d1 > d0 * 1.40, "[bow, physical] scoped damage_more boosted pinning-arrow (%s vs %s)" % [d1, d0])


func test_01_tag_aliasing_saber_sword_heavy_slow_and_conversion_propagation() -> void:
	if not _require_probe():
		return
	var dummy_def := _base_build_file([], {"n_body": 20.0})

	# 1) [sabre] art (cut-the-horse, fire+sabre) matches Burning Blade [sword, hoa] scoped mod
	var saber_base := _base_build_file([{"lib": "cut-the-horse"}])
	var saber_mod := _base_build_file(
		[{"lib": "cut-the-horse"}],
		{"modifiers": [{"key": "damage_more", "value": 50.0, "scope": ["sword", "hoa"]}]}
	)
	var ps0 := _compile_probe(saber_base, dummy_def)
	var ps1 := _compile_probe(saber_mod, dummy_def)
	ps0.set_t(4000)
	ps0.set_art_ready(SA, 0, 4000)
	ps0.set_basic_ready(SA, 99999)
	ps0.act(SA)
	ps1.set_t(4000)
	ps1.set_art_ready(SA, 0, 4000)
	ps1.set_basic_ready(SA, 99999)
	ps1.act(SA)
	assert_true(
		float(ps1.get_side_field(SA, "dealt")) > float(ps0.get_side_field(SA, "dealt")) * 1.40,
		"[saber]/[sabre] <-> [sword] alias matched Burning Blade [sword, hoa] onto cut-the-horse"
	)

	# 2) [heavy] >= 5s art (thunder-quench, cd=6, thunder+heavy) matches Thunder Anvil [loi, slow]
	var heavy_base := _base_build_file([{"lib": "thunder-quench"}])
	var heavy_mod := _base_build_file(
		[{"lib": "thunder-quench"}],
		{"modifiers": [{"key": "damage_more", "value": 50.0, "scope": ["loi", "slow"]}]}
	)
	var ph0 := _compile_probe(heavy_base, dummy_def)
	var ph1 := _compile_probe(heavy_mod, dummy_def)
	ph0.set_t(6000)
	ph0.set_art_ready(SA, 0, 6000)
	ph0.set_basic_ready(SA, 99999)
	ph0.act(SA)
	ph1.set_t(6000)
	ph1.set_art_ready(SA, 0, 6000)
	ph1.set_basic_ready(SA, 99999)
	ph1.act(SA)
	assert_true(
		float(ph1.get_side_field(SA, "dealt")) > float(ph0.get_side_field(SA, "dealt")) * 1.40,
		"[heavy] >= 5s <-> [slow] alias matched [loi, slow] onto thunder-quench"
	)

	# 3) >= 15% Phys->Fire conversion propagates fire element/tag onto physical [sword] art
	var conv_art := {
		"id": "conv-blade",
		"c_art": 2.0,
		"cost_share": 0.02,
		"cooldown": 3.0,
		"element": "",
		"kind": "phys",
		"tags": ["sword"],
		"convert": {"to": "fire", "share": 0.25},
	}
	var conv_base := _base_build_file([conv_art])
	var conv_mod := _base_build_file(
		[conv_art],
		{"modifiers": [{"key": "damage_more", "value": 50.0, "scope": ["sword", "hoa"]}]}
	)
	var pc0 := _compile_probe(conv_base, dummy_def)
	var pc1 := _compile_probe(conv_mod, dummy_def)
	pc0.set_t(3000)
	pc0.set_art_ready(SA, 0, 3000)
	pc0.set_basic_ready(SA, 99999)
	pc0.act(SA)
	pc1.set_t(3000)
	pc1.set_art_ready(SA, 0, 3000)
	pc1.set_basic_ready(SA, 99999)
	pc1.act(SA)
	assert_true(
		float(pc1.get_side_field(SA, "dealt")) > float(pc0.get_side_field(SA, "dealt")) * 1.40,
		">= 15% Phys->Fire conversion propagated fire element/tag for [sword, hoa] mod"
	)


func test_01_multi_beast_power_share_diminishing_returns() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := Character.new()
	c.id = "npc_tamer_01"
	c.name = "Ngự Thú Sư"
	c.realm_index = 2
	c.stage = 0
	var b_ids: Array = []
	for i in 4:
		var bid: String = db.add("people", {
			"name": "Linh Thú %d" % i,
			"alive": true,
			"is_beast": true,
			"owner_id": c.id,
			"active_in_combat": true,
			"realm_index": 2,
			"stage": 0,
			"loyalty": 100,
			"is_natal": (i == 2),  # make #2 natal to verify Natal sorts first!
			"natal_seasons": 0,
			"injured_seasons": 0,
			"family_id": "wolf_hound",
			"tags": ["wolf"],
		})
		b_ids.append(bid)
	c.beasts = b_ids
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())
	var cc: Dictionary = FighterCompiler.compile_companions(c, gd, db, sheet)
	var comps: Array = cc.get("companions", [])
	assert_eq(comps.size(), 4, "all 4 loyal beasts compiled")
	assert_eq(str(comps[0].comp_id), "beast:" + str(b_ids[2]), "Natal beast ranked first (index 0)")
	var c0: float = float(comps[0].c)
	var c1: float = float(comps[1].c)
	var c2: float = float(comps[2].c)
	var c3: float = float(comps[3].c)
	# Natal has small natal_bond_pct >= 0; compare non-natal c1, c2, c3 ratios exactly against [0.75, 0.55, 0.45]
	assert_near(c2 / c1, 0.55 / 0.75, 1e-6, "3rd beast scaled by 0.55 vs 2nd beast 0.75")
	assert_near(c3 / c1, 0.45 / 0.75, 1e-6, "4th beast scaled by floor 0.45 vs 2nd beast 0.75")
	assert_true(c0 > c1, "1st beast (1.0x) stronger than 2nd beast (0.75x)")
	assert_true(bool(comps[0].get("share_dr_applied", false)), "share_dr_applied prevents C++ double-DR")


# ==============================================================================
# 0.2 Counter-Safe Rolled Vanilla Weapons & 0-c_art Echo Fallback
# ==============================================================================

func test_02_rolled_vanilla_pokes_do_not_wipe_canon_counters_or_patience() -> void:
	if not _require_probe():
		return
	var dummy_def := _base_build_file([], {"n_body": 20.0})

	# 1) Dipper Handle (the-handle-points-east): rolled non-metal fan-gust must NOT reset handle counter
	var dipper_bf := _base_build_file([
		{"lib": "the-handle-points-east"},
		{"lib": "fan-gust", "is_common_rolled": true},
	])
	var pd := _compile_probe(dipper_bf, dummy_def)
	pd.set_counter(SA, "handle", 4.0)
	pd.set_t(5000)
	pd.set_art_ready(SA, 0, 99999)
	pd.set_art_ready(SA, 1, 5000)
	pd.set_basic_ready(SA, 99999)
	pd.act(SA)
	assert_near(pd.get_counter(SA, "handle"), 4.0, 1e-9, "rolled fan-gust preserved Dipper Handle count")
	assert_near(pd.get_counter(SA, "handle_lost"), 0.0, 1e-9, "rolled fan-gust did not set handle_lost")

	# 2) Counterweight Palm: rolled gourd-spout must NOT clear pan counter
	var cw_bf := _base_build_file([
		{"lib": "counterweight-palm"},
		{"lib": "gourd-spout", "is_common_rolled": true},
	])
	var pcw := _compile_probe(cw_bf, dummy_def)
	pcw.set_counter(SA, "pan", 1.0)
	pcw.set_t(5000)
	pcw.set_art_ready(SA, 0, 99999)
	pcw.set_art_ready(SA, 1, 5000)
	pcw.set_basic_ready(SA, 99999)
	pcw.act(SA)
	assert_near(pcw.get_counter(SA, "pan"), 1.0, 1e-9, "rolled gourd-spout did not clear Counterweight Palm pan")

	# 3) Remnant Score (remnant-next-movement): rolled string-cut ([song]) must NOT reset remnant_movement
	var rem_bf := _base_build_file([
		{"lib": "remnant-next-movement"},
		{"lib": "string-cut", "is_common_rolled": true},
	])
	var prem := _compile_probe(rem_bf, dummy_def)
	prem.set_counter(SA, "remnant_movement", 3.0)
	prem.set_t(5000)
	prem.set_art_ready(SA, 0, 99999)
	prem.set_art_ready(SA, 1, 5000)
	prem.set_basic_ready(SA, 99999)
	prem.act(SA)
	assert_near(prem.get_counter(SA, "remnant_movement"), 3.0, 1e-9, "rolled string-cut did not reset Remnant Score movement")

	# 4) Serve a Term + Bar the Gate / Composed clock: rolled flying-sword-strike must NOT mark term_struck or reset t_act
	var term_bf := _base_build_file(
		[
			{"lib": "bar-the-gate"},
			{"lib": "flying-sword-strike", "is_common_rolled": true},
		],
		{"tree_effects": ["Serve a Term"]}
	)
	var pt := _compile_probe(term_bf, dummy_def)
	pt.set_t(5000)
	pt.set_art_ready(SA, 0, 99999)
	pt.set_art_ready(SA, 1, 5000)
	pt.set_basic_ready(SA, 99999)
	pt.act(SA)
	assert_near(pt.get_counter(SA, "term_struck"), 0.0, 1e-9, "rolled flying-sword-strike did not trigger Serve a Term mark_hit")
	assert_eq(int(pt.get_side_field(SA, "t_act")), -1, "rolled flying-sword-strike did not break Composed / since_act clock")


func test_02_cloud_in_the_pool_zero_c_art_echo_fallback() -> void:
	if not _require_probe():
		return
	var dummy_def := _base_build_file([], {"n_body": 20.0})
	var utility_art := {
		"id": "ink-ward-brush",
		"c_art": 0.0,
		"cost_share": 0.01,
		"cooldown": 2.0,
		"element": "water",
		"kind": "elem",
		"tags": ["water", "ward"],
	}
	var painter_bf := _base_build_file([
		{"lib": "cloud-in-the-pool"},
		utility_art,
	])
	var p := _compile_probe(painter_bf, dummy_def)
	# Cast cloud-in-the-pool first to raise double_up = 1, double_echo = 2
	p.set_t(2000)
	p.set_art_ready(SA, 0, 2000)
	p.set_art_ready(SA, 1, 99999)
	p.set_basic_ready(SA, 99999)
	p.act(SA)
	assert_near(p.get_counter(SA, "double_up"), 1.0, 1e-9, "cloud-in-the-pool raised double_up")
	# Now cast the 0-c_art utility art: double-copy must echo a 0.65c ink-reflection strike!
	var dealt_before: float = float(p.get_side_field(SA, "dealt"))
	p.set_t(3000)
	p.set_art_ready(SA, 0, 99999)
	p.set_art_ready(SA, 1, 3000)
	p.set_basic_ready(SA, 99999)
	p.act(SA)
	var dealt_after: float = float(p.get_side_field(SA, "dealt"))
	assert_true(dealt_after > dealt_before, "0-c_art painter build fired 0.65c ink-reflection echo strike on utility cast")


# ==============================================================================
# 0.3 Dual-Bar min(HP%, Soul%), Self-Debuff Resist Bypass & Rest-as-Charge
# ==============================================================================

func test_03_add_a_voice_dual_bar_soul_threshold_parity() -> void:
	if not _require_probe():
		return
	var chorus_bf := _base_build_file([
		{"lib": "add-a-voice"},
		{"lib": "ghosts-sing-old-poems"},
	])
	var dummy_def := _base_build_file([], {"n_body": 20.0})
	var p := _compile_probe(chorus_bf, dummy_def)
	# Fire ghosts-sing-old-poems repeatedly until foe's soul_bar_share <= 0.80, while keeping foe HP at 100%!
	var hp_max_b: float = float(p.get_side_field(SB, "hp_max"))
	for step in 12:
		var now_ms: int = 10000 + step * 5000
		p.set_t(now_ms)
		p.set_side_field(SA, "qi", float(p.get_side_field(SA, "qi_base")))
		p.set_art_ready(SA, 0, 999999)
		p.set_art_ready(SA, 1, now_ms)
		p.set_basic_ready(SA, 999999)
		p.act(SA)
		# Heal foe back to 100% HP so ONLY soul_bar_share dropped!
		p.set_side_field(SB, "hp", hp_max_b)
		if float(p.get_side_field(SB, "soul_bar_share")) <= 0.80:
			break
	assert_true(float(p.get_side_field(SB, "soul_bar_share")) <= 0.80, "foe soul_bar_share dropped <= 0.80")
	assert_near(float(p.get_side_field(SB, "hp")), hp_max_b, 1e-6, "foe HP remained at 100%")
	p.pulse(SA)
	assert_true(p.get_counter(SA, "chorus") >= 1.0, "Add a Voice triggered chorus voice from foe soul_bar_share <= 0.80")


func test_03_self_debuff_resist_bypass_into_the_vent_and_self_status() -> void:
	if not _require_probe():
		return
	var dummy_def := _base_build_file([], {"n_body": 20.0})

	# 1) Into the Vent with Cool Ash (status_resist_pct 20 scoped burn) + 100% status_resist lands all 10 self-Burn stacks
	var vent_bf := _base_build_file(
		[{"lib": "into-the-vent"}],
		{
			"modifiers": [
				{"key": "status_resist_pct", "value": 20.0, "scope": ["burn"]},
				{"key": "status_resist_pct", "value": 100.0},
			]
		}
	)
	var pv := _compile_probe(vent_bf, dummy_def)
	pv.set_t(2000)
	pv.set_art_ready(SA, 0, 2000)
	pv.set_basic_ready(SA, 99999)
	pv.act(SA)
	assert_near(_stack_sum(pv, SA, "debuffs", "fire"), 10.0, 1e-6, "Into the Vent landed all 10 self-Burn stacks despite Cool Ash")

	# 2) Self-applied status via V_STATUS (side: own) bypasses caster's own 100% status_resist & status_immune
	var self_st_a := M._dummy({
		"effects": [
			{"id": "own_res", "on": "always", "do": [{"mod": {"status_resist": 100.0, "status_immune": 1.0}}]},
			{"id": "self_bleed", "on": "fight_start", "do": [{"status": {"id": "bleed", "stacks": 2, "dur": 6, "side": "own"}}]},
		],
	})
	var foe_st_b := M._dummy({
		"effects": [
			{"id": "foe_bleed", "on": "fight_start", "do": [{"status": {"id": "bleed", "stacks": 2, "dur": 6, "side": "foe"}}]},
		],
	})
	var ps := _probe(self_st_a, foe_st_b)
	ps.set_t(1000)
	ps.fire_event(SA, "fight_start", {})
	assert_near(ps.get_status_stacks(SA, "bleed"), 2.0, 1e-6, "self-applied bleed bypassed own status_resist & status_immune")
	# Enemy applying bleed to SA (with status_immune) is still blocked
	ps.set_t(2000)
	var ps2 := _probe(
		M._dummy({"effects": [{"id": "own_res", "on": "always", "do": [{"mod": {"status_immune": 1.0}}]}]}),
		foe_st_b
	)
	ps2.set_t(1000)
	ps2.fire_event(SB, "fight_start", {})
	assert_near(ps2.get_status_stacks(SA, "bleed"), 0.0, 1e-6, "foe-applied bleed still blocked by status_immune")


func test_03_held_rest_damage_reduction_and_song_charge_burst() -> void:
	if not _require_probe():
		return
	var song_art := {
		"id": "test-song-strike",
		"c_art": 2.0,
		"cost_share": 0.01,
		"cooldown": 3.0,
		"element": "wood",
		"kind": "elem",
		"tags": ["song", "wood"],
	}
	var monk_bf := _base_build_file([{"lib": "the-held-rest"}, song_art], {"n_body": 20.0})
	var foe_bf := _base_build_file([], {"n_body": 20.0})

	# Baseline hit damage taken without held_rest & song damage dealt without held_rest_charge
	var p_base := _compile_probe(monk_bf, foe_bf)
	p_base.set_t(3000)
	var taken_base: float = p_base.hit(SB, SA, 2.0, "phys", -1, str(Fight.KIND_ART))
	p_base.set_art_ready(SA, 0, 99999)
	p_base.set_art_ready(SA, 1, 3000)
	p_base.set_basic_ready(SA, 99999)
	p_base.act(SA)
	var song_base: float = float(p_base.get_side_field(SA, "dealt"))

	# Now enter held_rest via the-held-rest (sets held_rest = 2)
	var p_rest := _compile_probe(monk_bf, foe_bf)
	p_rest.set_t(3000)
	p_rest.set_art_ready(SA, 0, 3000)
	p_rest.set_art_ready(SA, 1, 3000)
	p_rest.set_basic_ready(SA, 99999)
	p_rest.act(SA)
	assert_near(p_rest.get_counter(SA, "held_rest"), 2.0, 1e-9, "the-held-rest entered held_rest=2")
	# Song art was held during held_rest silence
	assert_near(float(p_rest.get_side_field(SA, "dealt")), 0.0, 1e-9, "song art held during voluntary held_rest")

	# Incoming hit during held_rest takes 35% reduced damage (* 0.65)
	var taken_rest: float = p_rest.hit(SB, SA, 2.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(taken_rest / taken_base, 0.65, 1e-4, "held_rest granted +35% damage reduction")

	# Rest 2 pulses -> banks +0.60 (+60% MORE) and held_rest decays 2 -> 1 -> 0
	p_rest.set_t(4000)
	p_rest.pulse(SA)
	p_rest.set_t(5000)
	p_rest.pulse(SA)
	assert_near(p_rest.get_counter(SA, "held_rest"), 0.0, 1e-9, "held_rest ended after 2 pulses")
	assert_near(float(p_rest.get_side_field(SA, "held_rest_charge")), 0.60, 1e-6, "banked +60% MORE charge over 2s rest")

	# Next [song] art fires with 1.60x damage and consumes held_rest_charge
	p_rest.set_art_ready(SA, 0, 99999)
	p_rest.set_art_ready(SA, 1, 5000)
	p_rest.set_basic_ready(SA, 99999)
	p_rest.act(SA)
	var song_charged: float = float(p_rest.get_side_field(SA, "dealt"))
	assert_near(song_charged / song_base, 1.60, 1e-4, "next [song] art dealt 1.60x damage from 2s Held Rest charge")
	assert_near(float(p_rest.get_side_field(SA, "held_rest_charge")), 0.0, 1e-9, "held_rest_charge consumed on release")


# ==============================================================================
# 0.4 AI Stance-Exit Thresholds, Empower Charge-Hold, Stele Cap & 1.0s Guards
# ==============================================================================

func test_04_coin_shot_mana_and_empower_charge_guards() -> void:
	if not _require_probe():
		return
	var dummy_def := _base_build_file([], {"n_body": 20.0})

	# 1) coin-shot held when own_qi_share < 0.35
	var cs_bf := _base_build_file([{"lib": "coin-shot", "is_common_rolled": true}])
	var pcs := _compile_probe(cs_bf, dummy_def)
	var qmax: float = float(pcs.get_side_field(SA, "qi_base"))
	pcs.set_t(2000)
	pcs.set_side_field(SA, "qi", qmax * 0.30)
	pcs.set_art_ready(SA, 0, 2000)
	pcs.set_basic_ready(SA, 99999)
	pcs.act(SA)
	assert_eq((pcs.get_side_field(SA, "fired") as PackedInt32Array)[0], 0, "coin-shot skipped below 35% qi")
	pcs.set_side_field(SA, "qi", qmax * 0.40)
	pcs.act(SA)
	assert_eq((pcs.get_side_field(SA, "fired") as PackedInt32Array)[0], 1, "coin-shot fired at >= 35% qi")

	# 2) Empower charge protection: cheap rolled coin-shot must NOT consume the-silent-place charge
	var emp_bf := _base_build_file([
		{"lib": "the-silent-place"},
		{"lib": "coin-shot", "is_common_rolled": true},
		{"lib": "hammer-price"},
	])
	var pe := _compile_probe(emp_bf, dummy_def)
	pe.set_counter(SA, "silent_place", 1.0)
	# Case A: heavy payoff is ready within 1.5s -> coin-shot defers!
	pe.set_t(5000)
	pe.set_art_ready(SA, 0, 99999)
	pe.set_art_ready(SA, 1, 5000)
	pe.set_art_ready(SA, 2, 6000)
	pe.set_basic_ready(SA, 99999)
	pe.act(SA)
	assert_eq((pe.get_side_field(SA, "fired") as PackedInt32Array)[1], 0, "coin-shot deferred while hammer-price within 1.5s")
	assert_near(pe.get_counter(SA, "silent_place"), 1.0, 1e-9, "silent_place charge preserved")
	# Case B: even if payoff is >1.5s away and coin-shot fires, coin-shot still does NOT consume silent_place!
	pe.set_art_ready(SA, 2, 15000)
	pe.act(SA)
	assert_eq((pe.get_side_field(SA, "fired") as PackedInt32Array)[1], 1, "coin-shot fired when payoff far away")
	assert_near(pe.get_counter(SA, "silent_place"), 1.0, 1e-9, "coin-shot did not consume silent_place charge")


func test_04_stance_exit_season_heal_and_stele_cap_guards() -> void:
	if not _require_probe():
		return
	var dummy_def := _base_build_file([], {"n_body": 20.0})

	# 1) marching-dirge holds exit until measure >= 4 (or >= 6s elapsed)
	var md_bf := _base_build_file([{"lib": "marching-dirge"}])
	var pmd := _compile_probe(md_bf, dummy_def)
	pmd.set_t(3000)
	pmd.set_art_ready(SA, 0, 3000)
	pmd.set_basic_ready(SA, 99999)
	pmd.act(SA)
	assert_eq(str(pmd.get_side_field(SA, "state")), "march", "entered march state")
	pmd.set_counter(SA, "measure", 3.0)
	pmd.set_t(6000)
	pmd.set_art_ready(SA, 0, 6000)
	pmd.act(SA)
	assert_eq(str(pmd.get_side_field(SA, "state")), "march", "held march at 3s / 3 measures instead of early exit")
	pmd.set_counter(SA, "measure", 4.0)
	pmd.set_t(7000)
	pmd.act(SA)
	assert_eq(str(pmd.get_side_field(SA, "state")), "", "exited march finale once measure >= 4")

	# 2) when-the-season-comes holds above 65% HP and fires at <= 65% HP
	var ws_bf := _base_build_file([{"lib": "when-the-season-comes"}])
	var pws := _compile_probe(ws_bf, dummy_def)
	var hp_max: float = float(pws.get_side_field(SA, "hp_max"))
	pws.add_stacks(SA, SA, "wood", 6.0, 10.0, true)
	pws.set_side_field(SA, "hp", hp_max * 0.90)
	pws.set_t(7000)
	pws.set_art_ready(SA, 0, 7000)
	pws.set_basic_ready(SA, 99999)
	pws.act(SA)
	assert_eq((pws.get_side_field(SA, "fired") as PackedInt32Array)[0], 0, "when-the-season-comes held at 90% HP")
	assert_near(_stack_sum(pws, SA, "buffs", "wood"), 6.0, 1e-6, "Wood buff stacks preserved at 90% HP")
	pws.set_side_field(SA, "hp", hp_max * 0.60)
	pws.act(SA)
	assert_eq((pws.get_side_field(SA, "fired") as PackedInt32Array)[0], 1, "when-the-season-comes fired at 60% HP")

	# 3) plant-the-stele caps at 3 active Steles and < 35% qi
	var st_bf := _base_build_file([{"lib": "plant-the-stele"}])
	var pst := _compile_probe(st_bf, dummy_def)
	var qm_st: float = float(pst.get_side_field(SA, "qi_base"))
	for k_i in 4:
		var t_i: int = 3000 + k_i * 1000
		pst.set_t(t_i)
		pst.set_side_field(SA, "qi", qm_st)
		pst.set_art_ready(SA, 0, t_i)
		pst.set_basic_ready(SA, 99999)
		pst.act(SA)
	assert_eq((pst.get_side_field(SA, "fired") as PackedInt32Array)[0], 3, "plant-the-stele capped at 3 active Steles")
	# Also verify < 35% qi blocks even with 0 Steles
	var pst2 := _compile_probe(st_bf, dummy_def)
	pst2.set_t(3000)
	pst2.set_side_field(SA, "qi", float(pst2.get_side_field(SA, "qi_base")) * 0.30)
	pst2.set_art_ready(SA, 0, 3000)
	pst2.set_basic_ready(SA, 99999)
	pst2.act(SA)
	assert_eq((pst2.get_side_field(SA, "fired") as PackedInt32Array)[0], 0, "plant-the-stele blocked below 35% qi")


# ==============================================================================
# 0.6 NPC Combat Pill Belt (pill-smoke) & adapted_copy Lineage Root Bypass
# ==============================================================================

func test_06_npc_combat_pill_belt_auto_preload_and_pill_smoke() -> void:
	if not _require_probe():
		return
	var gd := game_data()
	var db := WorldDB.new()
	# Find a technique with pill-smoke or attach a test technique carrying pill-smoke to an NPC
	var c := Character.new()
	c.id = "npc_alch_06"
	c.name = "Đan Sư"
	c.is_player = false
	c.realm_index = 2  # Core Formation -> expected pill grade = 3
	c.linh_can.elements = {"moc": 75.0}
	c.techniques["censer_test"] = {
		"def": {
			"tech_id": "censer_test",
			"name": "Censer Smoke Manual",
			"tier": 1,
			"tech_kind": "main",
			"names": ["moc"],
			"layers": 9,
			"bonuses": [],
			"passives": [],
			"abilities": [{"ability_id": "pill-smoke", "unlock_layer": 1}],
		},
		"layer": 5,
		"mastery": 0.0,
		"seal_seasons": 0,
	}
	c.main_tech = "censer_test"
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet)
	assert_true(bf.has("pill"), "NPC carrying pill-smoke auto-preloaded pill belt")
	var pill_d: Dictionary = bf.get("pill", {})
	assert_eq(int(pill_d.get("grade", 0)), 3, "pill grade == realm_index + 1")
	assert_eq(int(pill_d.get("count", 0)), 2, "2 realm-appropriate default combat pills loaded")

	# Verify pill-smoke burns BOTH preloaded pills across 2 casts and lays 4 * grade = 12 Wood debuff stacks each time!
	var dummy_def := _base_build_file([], {"n_body": 20.0})
	var p := _compile_probe(bf, dummy_def)
	assert_eq(int(p.get_side_field(SA, "pills_left")), 2, "runtime started with 2 pills")
	p.set_t(6000)
	p.set_art_ready(SA, 0, 6000)
	p.set_basic_ready(SA, 99999)
	p.act(SA)
	assert_eq(int(p.get_side_field(SA, "pills_left")), 1, "first pill-smoke burned 1st pill")
	assert_true(_stack_sum(p, SB, "debuffs", "wood") >= 12.0 - 1e-6, "1st pill-smoke laid 4 * grade = 12 debuff stacks")
	p.set_t(13000)
	p.set_art_ready(SA, 0, 13000)
	p.set_basic_ready(SA, 99999)
	p.act(SA)
	assert_eq(int(p.get_side_field(SA, "pills_left")), 0, "second pill-smoke burned 2nd pill")
	assert_true(bool(p.get_side_field(SA, "pill_used")), "pill_used true after both pills exhausted")


func test_06_adapted_copy_lineage_root_bypass_minus_10_pct_efficiency() -> void:
	var gd := game_data()
	var c := Character.new()
	c.id = "npc_adapted_06"
	c.name = "Thích Ứng Đệ Tử"
	c.realm_index = 1
	c.linh_can.elements = {"thuy": 80.0}  # Water root only!

	var strict_def := {
		"tech_id": "fire_lineage_strict",
		"name": "Fire Lineage Manual",
		"tier": 1,
		"tech_kind": "main",
		"names": ["hoa"],  # Requires Fire root
		"layers": 6,
		"bonuses": [{"stat": "attack_pct", "value": 20.0}],
		"passives": [],
		"abilities": [],
	}
	assert_false(CongPhap.usable(c, strict_def), "strict Fire manual blocked for Water-only root")

	var adapted_def: Dictionary = strict_def.duplicate(true)
	adapted_def["adapted_copy"] = true
	assert_true(CongPhap.usable(c, adapted_def), "adapted_copy manual bypasses strict root gate")
	assert_true(CongPhap.is_adapted_bypass(c, adapted_def), "is_adapted_bypass detects mismatched root")
	assert_near(CongPhap.efficiency_mult(c, adapted_def), 0.90, 1e-9, "adapted_copy efficiency is 0.90 (-10%)")

	# Compare bonus_lines & tech_power against an identical Water-rooted cultivator who owns Fire natively
	c.techniques["fire_lineage_strict"] = {"def": adapted_def, "layer": 4, "mastery": 0.0, "seal_seasons": 0, "adapted_copy": true}
	c.main_tech = "fire_lineage_strict"

	var c_native := Character.new()
	c_native.id = "npc_native_06"
	c_native.realm_index = 1
	c_native.linh_can.elements = {"hoa": 80.0}
	c_native.techniques["fire_lineage_strict"] = {"def": strict_def.duplicate(true), "layer": 4, "mastery": 0.0, "seal_seasons": 0}
	c_native.main_tech = "fire_lineage_strict"

	var bl_ad: Array = CongPhap.bonus_lines(c, gd, 50.0, 50.0)
	var bl_nat: Array = CongPhap.bonus_lines(c_native, gd, 50.0, 50.0)
	assert_eq(bl_ad.size(), 1)
	assert_eq(bl_nat.size(), 1)
	assert_near(float(bl_ad[0].value) / float(bl_nat[0].value), 0.90, 1e-6, "adapted_copy bonus_lines at exact -10% efficiency")

	var tp_ad: float = CongPhap.tech_power(c, gd, 50.0)
	var tp_nat: float = CongPhap.tech_power(c_native, gd, 50.0)
	assert_near(tp_ad / tp_nat, 0.90, 1e-6, "adapted_copy tech_power at exact -10% efficiency")

	# Verify BuildFileCompiler AND C++ build_compiler.hpp bypass root-gated library art at -10% m_mult
	var lib_arts: Dictionary = gd.file("combat_library").get("arts", {})
	var gated_aid := ""
	for aid in lib_arts:
		var req: Variant = (lib_arts[aid] as Dictionary).get("requires", null)
		if req is Dictionary and not Array((req as Dictionary).get("root_has", [])).is_empty():
			gated_aid = str(aid)
			break
	if gated_aid != "":
		var bf_blocked := _base_build_file([{"lib": gated_aid}], {"purity": {}})
		var bf_adapted := _base_build_file([{"lib": gated_aid, "adapted_copy": true}], {"purity": {}})
		var bfc := BuildFileCompiler.new(gd)
		var r_blk: Dictionary = bfc.compile(bf_blocked)
		var r_ad: Dictionary = bfc.compile(bf_adapted)
		assert_eq((r_blk.get("arts", []) as Array).size(), 0, "root-gated art skipped without adapted_copy")
		assert_eq((r_ad.get("arts", []) as Array).size(), 1, "root-gated art slotted with adapted_copy=true")
		assert_near(float((r_ad["arts"] as Array)[0].m_mult), 0.90, 1e-6, "adapted_copy art scaled to 0.90 m_mult")
		# Also confirm C++ FightBackend.compile_build_file succeeds cleanly on bf_adapted
		var errs_nat: Array = []
		var nat_prof: RefCounted = FightBackend.compile_build_file(gd, bf_adapted, errs_nat)
		assert_true(nat_prof != null and errs_nat.is_empty(), "C++ build_compiler accepted adapted_copy: %s" % "; ".join(errs_nat))
