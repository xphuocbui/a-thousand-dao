extends DaoTestSuite
## Breakthrough q_extras C^1 soft-knee log diminishing curve + smooth uncapped overflow backlash mitigation.


func _gate(realm_idx: int, purities: Dictionary = {"hoa": 50}, stat_value: int = 50) -> Character:
	var gd := game_data()
	var c := TestFixtures.character(purities, stat_value)
	c.realm_index = realm_idx
	c.level = Ladder.band(gd, realm_idx)[1]
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(gd, c.level)
	c.tu_vi = Ladder.bar_cost(gd, realm_idx)
	return c


func test_soft_knee_c1_continuity_monotonicity_and_anchor_points() -> void:
	# Exact 1:1 below and at knee = 0.6 * 10 = 6.0 pp.
	assert_near(CultivationRules.soft_knee_extras_pp(0.0, 10.0), 0.0, 1e-9, "raw 0 -> 0.0pp")
	assert_near(CultivationRules.soft_knee_extras_pp(3.5, 10.0), 3.5, 1e-9, "raw 3.5 -> 3.5pp (1:1)")
	assert_near(CultivationRules.soft_knee_extras_pp(6.0, 10.0), 6.0, 1e-9, "raw 6.0 -> 6.0pp (knee)")

	# C^1 continuity at knee = 6.0: value continuity + left/right slope both == 1.0.
	var h: float = 1e-5
	var f_left: float = CultivationRules.soft_knee_extras_pp(6.0 - h, 10.0)
	var f_mid: float = CultivationRules.soft_knee_extras_pp(6.0, 10.0)
	var f_right: float = CultivationRules.soft_knee_extras_pp(6.0 + h, 10.0)
	assert_near(f_mid - f_left, h, 1e-9, "C^0 continuity from left at knee")
	assert_near((f_mid - f_left) / h, 1.0, 1e-6, "left derivative == 1.0 at knee")
	assert_near((f_right - f_mid) / h, 1.0, 1e-4, "right derivative == 1.0 at knee (C^1 smooth)")

	# Reference anchor points (ceiling_pp = 10.0, knee = 6.0).
	assert_near(CultivationRules.soft_knee_extras_pp(8.0, 10.0), 7.726092, 1e-4, "raw 8 -> ~7.73pp")
	assert_near(CultivationRules.soft_knee_extras_pp(10.0, 10.0), 9.064954, 1e-4, "raw 10 -> ~9.06pp")
	assert_near(CultivationRules.soft_knee_extras_pp(14.0, 10.0), 11.083787, 1e-4, "raw 14 -> ~11.08pp")
	assert_near(CultivationRules.soft_knee_extras_pp(20.0, 10.0), 13.223837, 1e-4, "raw 20 -> ~13.22pp")
	assert_near(CultivationRules.soft_knee_extras_pp(30.0, 10.0), 15.656627, 1e-4, "raw 30 -> ~15.66pp")

	# Strict monotonicity above ceiling_pp = 10 (no flat 0 wall!).
	var prev: float = CultivationRules.soft_knee_extras_pp(10.0, 10.0)
	for raw in [12.0, 14.0, 20.0, 30.0, 50.0, 100.0]:
		var cur: float = CultivationRules.soft_knee_extras_pp(raw, 10.0)
		assert_true(cur > prev, "strictly increasing at raw=%.1f (%.4f > %.4f)" % [raw, cur, prev])
		prev = cur

	# NaN and non-positive ceiling guards (Opus P2-16).
	assert_near(CultivationRules.soft_knee_extras_pp(NAN, 10.0), 0.0, 1e-9, "NaN raw_pp -> 0.0")
	assert_near(CultivationRules.soft_knee_extras_pp(10.0, NAN), 0.0, 1e-9, "NaN ceiling_pp -> 0.0")
	assert_near(CultivationRules.soft_knee_extras_pp(10.0, 0.0), 0.0, 1e-9, "zero ceiling_pp -> 0.0")
	assert_near(CultivationRules.soft_knee_extras_pp(10.0, -5.0), 0.0, 1e-9, "negative ceiling_pp -> 0.0")
	assert_near(CultivationRules.soft_knee_extras_pp(10.0, 10.0, NAN), 0.0, 1e-9, "NaN knee_frac -> 0.0")
	assert_near(CultivationRules.overflow_backlash_mitigation(NAN), 0.0, 1e-9, "NaN overflow_pp -> 0.0")

	# Data-driven constants loaded from assets/data/cultivation_realms.json (Opus P3-11).
	var bt_rules: Dictionary = game_data().breakthrough_rules()
	assert_near(float(bt_rules.get("q_extras_soft_knee_frac", -1.0)), 0.6, 1e-9, "cultivation_realms.json defines q_extras_soft_knee_frac=0.6")
	assert_near(float(bt_rules.get("overflow_mitigation_k", -1.0)), 10.0, 1e-9, "cultivation_realms.json defines overflow_mitigation_k=10.0")
	assert_near(CultivationRules.soft_knee_extras_pp(10.0, 10.0, 0.5), 8.465736, 1e-4, "custom knee_frac=0.5 takes effect")
	assert_near(CultivationRules.overflow_backlash_mitigation(10.0, 20.0), 0.333333, 1e-5, "custom mitigation k=20.0 takes effect")


func test_overflow_mitigation_smooth_uncapped_curve() -> void:
	assert_near(CultivationRules.overflow_backlash_mitigation(0.0), 0.0, 1e-9, "0 overflow -> 0%")
	assert_near(CultivationRules.overflow_backlash_mitigation(-3.0), 0.0, 1e-9, "negative overflow clamped to 0%")
	assert_near(CultivationRules.overflow_backlash_mitigation(5.0), 5.0 / 15.0, 1e-9, "+5pp -> 33.33%")
	assert_near(CultivationRules.overflow_backlash_mitigation(10.0), 0.5, 1e-9, "+10pp -> 50.0%")
	assert_near(CultivationRules.overflow_backlash_mitigation(20.0), 20.0 / 30.0, 1e-9, "+20pp -> 66.67% (no hard 50% cap)")
	assert_near(CultivationRules.overflow_backlash_mitigation(40.0), 0.8, 1e-9, "+40pp -> 80.0%")
	assert_true(CultivationRules.overflow_backlash_mitigation(100.0) < 1.0, "asymptotic below 100%")


func test_preview_and_extras_breakdown_expose_soft_knee_components_and_chance_max_safety() -> void:
	var gd := game_data()
	var c := _gate(1, {"hoa": 50}, 100)
	var sheet := StatSheet.build(c, gd, null, null)
	sheet.add_mod("Đạo văn", "breakthrough_chance", 8.0, StatSheet.KIND_TREE)
	sheet.add_mod("Event aura", "breakthrough_chance", 4.0)
	sheet.add_mod("Thiên mệnh: X", "breakthrough_chance", 12.0, StatSheet.KIND_PERK)
	c.failed_pills = 1

	var preview: Dictionary = CultivationRules.breakthrough_preview(c, gd, sheet, 5, true)

	# Literal pinned numeric assertions (no self-referential formulas; Opus P3-12):
	# tree_pp = 8 * ln(2) = 5.545177; raw = 7.5 + 5.0 + 2.5 + 5.545177 + 4.0 = 24.545177
	# eff = 6 + 6 * ln(1 + 18.545177 / 6) = 14.452536; ov = 14.545177; mit = 14.545177 / 24.545177 = 0.592588
	# chance = 0.045 + 0.144525 + 0.12 + 0.02 + 0.05 = 0.379525
	assert_near(float(preview.chance), 0.379525, 1e-5, "chance matches literal C^1 soft-knee value 0.379525")
	assert_near(float(preview.ceiling_pp), 10.0, 1e-9, "ceiling_pp == 10")
	assert_near(float(preview.soft_knee_pp), 6.0, 1e-9, "soft_knee_pp == 6.0")
	assert_near(float(preview.pill_pp), 7.5, 1e-6, "pill_pp == 7.5")
	assert_near(float(preview.ngo_tinh_pp), 5.0, 1e-6, "ngo_tinh_pp == 5.0")
	assert_near(float(preview.dao_tam_pp), 2.5, 1e-6, "dao_tam_pp == 2.5")
	assert_near(float(preview.tree_pp), 5.545177, 1e-5, "tree_pp == 5.545177")
	assert_near(float(preview.other_pp), 4.0, 1e-6, "other_pp == 4.0")
	assert_near(float(preview.tinh_that_pp), 0.0, 1e-9, "tinh_that_pp == 0 without WorldDB")
	assert_near(float(preview.raw_extras_pp), 24.545177, 1e-5, "raw_extras_pp == 24.545177")
	assert_near(float(preview.effective_extras_pp), 14.452536, 1e-5, "effective_extras_pp == 14.452536")
	assert_near(float(preview.capped_extras_pp), 14.452536, 1e-5, "capped_extras_pp aliased to 14.452536")
	assert_true(float(preview.effective_extras_pp) > 10.0, "dedicated build smoothly exceeds 10pp")
	assert_near(float(preview.overflow_pp), 14.545177, 1e-5, "overflow_pp == 14.545177")
	assert_near(float(preview.backlash_mitigation_frac), 0.592588, 1e-5, "backlash_mitigation_frac == 0.592588")
	assert_near(float(preview.effective_failure_tu_vi_loss_pct), 0.122224, 1e-5, "effective tu_vi loss == 0.122224")
	assert_near(float(preview.effective_failure_tam_ma_gain), 6.111180, 1e-4, "effective tam_ma gain == 6.111180")
	assert_true(str(preview.summary_line).contains("soft knee"), "summary_line reports soft knee")
	assert_true(str(preview.summary_line).contains("overflow"), "summary_line reports overflow mitigation")

	# Strict monotonicity of live breakthrough_chance above 10pp (adding more extras keeps lifting odds).
	var sh_more := StatSheet.build(c, gd, null, null)
	sh_more.add_mod("Đạo văn", "breakthrough_chance", 8.0, StatSheet.KIND_TREE)
	sh_more.add_mod("Event aura", "breakthrough_chance", 14.0)
	sh_more.add_mod("Thiên mệnh: X", "breakthrough_chance", 12.0, StatSheet.KIND_PERK)
	var chance_more: float = CultivationRules.breakthrough_chance(c, gd, sh_more, 5, true).total
	assert_true(chance_more > float(preview.chance), "more extras above 10pp strictly raises breakthrough_chance")

	# chance_max safety: astronomical extras still clamp cleanly to chance_max (0.95).
	var sh_extreme := StatSheet.build(c, gd, null, null)
	sh_extreme.add_mod("Extreme event", "breakthrough_chance", 1.0e9)
	assert_near(CultivationRules.breakthrough_chance(c, gd, sh_extreme, 5, true).total, 0.95, 1e-9, "clamped safely at chance_max 0.95")

	# Bare attempt exposes zero extras and zero mitigation.
	var bare_prev: Dictionary = CultivationRules.breakthrough_preview(c, gd, sheet, -1, false)
	assert_false(bool(bare_prev.is_pill), "bare preview is_pill == false")
	assert_near(float(bare_prev.raw_extras_pp), 0.0, 1e-9, "bare raw_extras_pp == 0")
	assert_near(float(bare_prev.effective_extras_pp), 0.0, 1e-9, "bare effective_extras_pp == 0")
	assert_near(float(bare_prev.overflow_pp), 0.0, 1e-9, "bare overflow_pp == 0")
	assert_near(float(bare_prev.backlash_mitigation_frac), 0.0, 1e-9, "bare backlash_mitigation_frac == 0")


func test_resolve_attempt_mitigates_failure_penalties_for_player_and_npc_on_pill_attempts() -> void:
	var gd := game_data()
	# Exact +10pp overflow setup: ngo_tinh=100 (5pp) + dao_tam=100 (2.5pp) + pill_rank=5 (7.5pp) + other=5pp => 20pp raw => +10pp overflow => 50% mitigation.
	for is_player_flag in [true, false]:
		var c := _gate(1, {"hoa": 50}, 100)
		c.is_player = is_player_flag
		var bar_before: float = c.tu_vi
		var sheet := StatSheet.build(c, gd, null, null)
		sheet.add_mod("Event aura", "breakthrough_chance", 5.0)
		var res: Dictionary = CultivationRules.resolve_attempt(
			c, gd, sheet, ScriptedRng.new(["U", 0.99, "U", 0.99]), 0.1, true, false, null, "", 5
		)
		assert_false(bool(res.success), "forced failure (is_player=%s)" % str(is_player_flag))
		assert_near(float(res.overflow_pp), 10.0, 1e-5, "exact +10pp overflow recorded")
		assert_near(float(res.backlash_mitigation_frac), 0.5, 1e-6, "50% mitigation at +10pp overflow")
		assert_near(float(res.tu_vi_lost), bar_before * 0.3 * 0.5, 0.05, "tu_vi loss halved by overflow mitigation")
		assert_near(float(res.tam_ma_gained), 15.0 * 0.5, 1e-5, "tam_ma gain halved by overflow mitigation")

	# Bare attempt with the exact same stats/sheet gets ZERO overflow mitigation.
	var c_bare := _gate(1, {"hoa": 50}, 100)
	var bar_bare: float = c_bare.tu_vi
	var sh_bare := StatSheet.build(c_bare, gd, null, null)
	sh_bare.add_mod("Event aura", "breakthrough_chance", 15.0)
	var res_bare: Dictionary = CultivationRules.resolve_attempt(
		c_bare, gd, sh_bare, ScriptedRng.new(["U", 0.99, "U", 0.99]), 0.0037, false
	)
	assert_near(float(res_bare.overflow_pp), 0.0, 1e-9, "bare attempt has 0 overflow mitigation")
	assert_near(float(res_bare.tu_vi_lost), bar_bare * 0.3, 0.05, "bare attempt takes full 30% tu_vi loss")
	assert_near(float(res_bare.tam_ma_gained), 15.0, 1e-5, "bare attempt takes full +15 tam_ma")

	# Default-arg resolve_attempt check (omitting optional pill_rank / overflow_pp defaults cleanly; Opus P3-12):
	# ngo_tinh=100 (5pp) + dao_tam=100 (2.5pp) + pill_rank=0 (0pp) + other=5pp => 12.5pp raw => +2.5pp overflow => 20% mitigation.
	var c_def := _gate(1, {"hoa": 50}, 100)
	var bar_def: float = c_def.tu_vi
	var sh_def := StatSheet.build(c_def, gd, null, null)
	sh_def.add_mod("Event aura", "breakthrough_chance", 5.0)
	var res_def: Dictionary = CultivationRules.resolve_attempt(
		c_def, gd, sh_def, ScriptedRng.new(["U", 0.99, "U", 0.99]), 0.1, true
	)
	assert_near(float(res_def.overflow_pp), 2.5, 1e-5, "default-arg resolve_attempt computes +2.5pp overflow")
	assert_near(float(res_def.backlash_mitigation_frac), 0.2, 1e-6, "default-arg mitigation == 0.20")
	assert_near(float(res_def.tu_vi_lost), bar_def * 0.24, 0.05, "default-arg tu_vi loss == 24%")
	assert_near(float(res_def.tam_ma_gained), 12.0, 1e-5, "default-arg tam_ma gain == 12.0")
