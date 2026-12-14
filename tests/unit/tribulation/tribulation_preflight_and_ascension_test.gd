extends DaoTestSuite
## Tribulation no_heal pre-flight loadout inspector, omen checklist, and 4-wave Lv 110 Ascension
## (Cửu Thiên Phi Thăng Kiếp — hoa_than_to_ascension).


func _ascension_char(dao_tam_val: int = 90, tam_ma_val: float = 5.0) -> Character:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 80, "kim": 75}, 80)
	c.realm_index = 4
	c.level = 110
	c.level_peak = 110
	c.stage = 3
	c.tu_vi = 0.0
	c.thien_phu["dao_tam"] = dao_tam_val
	c.tam_ma = tam_ma_val
	return c


static func _stub_win_result(hp_end: float = 400000.0, hp_max: float = 500000.0, qi_end: float = 20000.0, qi_max: float = 50000.0) -> FightResult:
	var r := FightResult.new()
	r.winner = FightResult.Winner.A
	r.ending = FightResult.Ending.KNOCKOUT
	r.seconds = 18.0
	r.deciding_layer = 0
	r.a_end = FighterEnd.new()
	r.a_end.health = hp_end
	r.a_end.health_max = hp_max
	r.a_end.linh_luc = qi_end
	r.a_end.linh_luc_base = qi_max
	r.b_end = FighterEnd.new()
	return r


func test_preflight_inspector_flags_healer_build_and_clears_ward_build() -> void:
	var gd := game_data()
	var c := _ascension_char(92, 6.0)

	# 1. Healer / regen / leech / heal-pill build -> every suppressed source flagged.
	var heal_sheet := StatSheet.build(c, gd, null, null)
	heal_sheet.add_mod("Wood Marrow Passive", "health_regen_pct", 2.0, StatSheet.KIND_TREE)
	heal_sheet.add_mod("Blood Fang Passive", "leech_health_pct", 8.0)
	heal_sheet.add_mod("Spring Dew Mastery", "healing_pct", 25.0, StatSheet.KIND_TREE)

	var heal_prof := FighterProfile.new()
	heal_prof.id = "healer_build"
	heal_prof.realm = 4
	heal_prof.hregen = 0.02
	heal_prof.leech_hp = 0.08
	heal_prof.healing = 0.25
	var heal_art := ArtDef.new()
	heal_art.id = &"apricot-second-spring"
	heal_art.heal = 2.0
	var esc_art := ArtDef.new()
	esc_art.id = &"wind-escape"
	esc_art.escape = 0.5
	heal_prof.arts = [heal_art, esc_art]

	var heal_prep := {"combat_belt_pill": {"recipe_id": "hoi_xuan_dan", "quality": 2}}
	var warn_heal: Dictionary = TribulationRules.inspect_loadout_warnings(
		c, null, gd, TribulationRules.ASCENSION_STEP_ID, heal_sheet, heal_prep, heal_prof
	)
	assert_true(bool(warn_heal.no_heal_active), "no_heal remains active")
	assert_true(bool(warn_heal.has_suppressed_heals), "healer build triggers suppressed heal warnings")
	assert_true(bool(warn_heal.has_escape_art), "escape art warning parity preserved")
	assert_true(bool(warn_heal.boss_secrecy_preserved), "boss secrecy flag true")

	var cats := {}
	var kinds := {}
	for src in Array(warn_heal.suppressed_heal_sources):
		cats[str(src.category)] = true
		kinds[str(src.kind)] = true
	assert_true(cats.has("art_heal"), "detects equipped heal art")
	assert_true(cats.has("health_regen"), "detects health regen passive")
	assert_true(cats.has("life_leech"), "detects life leech passive")
	assert_true(cats.has("healing_bonus"), "detects healing bonus passive")
	assert_true(cats.has("pill_heal"), "detects armed heal_hp_pct Combat Belt pill")
	assert_true(kinds.has("art") and kinds.has("passive") and kinds.has("pill"), "reports art, passive, and pill kinds")

	# Distinguish in-wave heal suppression from between-wave HP carry and working Qi recovery.
	var hp_note: Dictionary = warn_heal.hp_carry_note
	var qi_note: Dictionary = warn_heal.qi_recovery_note
	assert_true(bool(hp_note.in_wave_heal_suppressed), "in-wave heal suppressed flag")
	assert_true(bool(hp_note.between_wave_hp_carries), "between-wave HP carry flag")
	assert_false(bool(hp_note.between_wave_hp_restored), "between-wave HP not restored flag")
	assert_true(bool(qi_note.in_wave_qi_recovery_works), "in-wave Qi recovery works flag")
	assert_true(bool(qi_note.between_wave_qi_restores), "between-wave Qi rest pulses flag")
	assert_eq(int(qi_note.rest_pulses), 8, "rest_pulses reported accurately")

	# Boss secrecy check: ZERO boss IDs or names appear anywhere in the inspector payload.
	var serialized: String = JSON.stringify(warn_heal)
	for b in TribulationRules.bosses_for_step(gd, TribulationRules.ASCENSION_STEP_ID):
		assert_false(serialized.contains(str(b.id)), "boss id %s must not leak into pre-flight warnings" % str(b.id))
		assert_false(serialized.contains(str(b.name)), "boss name %s must not leak into pre-flight warnings" % str(b.name))

	# 2. Clean ward / Qi-recovery build -> ZERO suppressed heal sources!
	var ward_sheet := StatSheet.build(c, gd, null, null)
	ward_sheet.add_mod("Qi Circulation", "linh_luc_regen_pct", 10.0, StatSheet.KIND_TREE)
	var ward_prof := FighterProfile.new()
	ward_prof.id = "ward_build"
	ward_prof.realm = 4
	ward_prof.ward_pts = 1500.0
	ward_prof.regen_bonus = 0.08
	var atk_art := ArtDef.new()
	atk_art.id = &"iron-spark"
	atk_art.c = 2.35
	ward_prof.arts = [atk_art]
	var qi_prep := {"combat_belt_pill": {"recipe_id": "tu_khi_dan", "quality": 2}}
	var warn_ward: Dictionary = TribulationRules.inspect_loadout_warnings(
		c, null, gd, TribulationRules.ASCENSION_STEP_ID, ward_sheet, qi_prep, ward_prof
	)
	assert_false(bool(warn_ward.has_suppressed_heals), "ward/Qi build has zero suppressed heal sources")
	assert_eq(Array(warn_ward.suppressed_heal_sources).size(), 0, "suppressed_heal_sources empty for ward/Qi build")
	assert_false(bool(warn_ward.has_escape_art), "no escape art on ward build")
	assert_eq(str(warn_ward.omen_checklist.dao_tam_readiness.band), "steady", "dao_tam 92 / tam_ma 6 -> steady band")


func test_omen_checklist_dao_tam_readiness_bands() -> void:
	var gd := game_data()
	var c_steady := _ascension_char(90, 5.0)
	var w_steady: Dictionary = TribulationRules.inspect_loadout_warnings(
		c_steady, null, gd, TribulationRules.ASCENSION_STEP_ID, null, {}, FighterProfile.new()
	)
	assert_eq(str(w_steady.omen_checklist.dao_tam_readiness.band), "steady", "90 dao_tam / 5 tam_ma -> steady")

	var c_caution := _ascension_char(70, 10.0)
	var w_caution: Dictionary = TribulationRules.inspect_loadout_warnings(
		c_caution, null, gd, TribulationRules.ASCENSION_STEP_ID, null, {}, FighterProfile.new()
	)
	assert_eq(str(w_caution.omen_checklist.dao_tam_readiness.band), "caution", "70 dao_tam -> caution")

	var c_fragile := _ascension_char(40, 35.0)
	var w_fragile: Dictionary = TribulationRules.inspect_loadout_warnings(
		c_fragile, null, gd, TribulationRules.ASCENSION_STEP_ID, null, {}, FighterProfile.new()
	)
	assert_eq(str(w_fragile.omen_checklist.dao_tam_readiness.band), "fragile", "40 dao_tam / 35 tam_ma -> fragile")
	assert_true(bool(w_fragile.omen_checklist.dao_tam_readiness.heart_demon_risk), "tam_ma 35 flags heart_demon_risk")

	# Codex #28: fragile-heart warning prints ONLY the condition(s) that actually fired!
	var c_low_dt_only := _ascension_char(40, 0.0)
	var w_low_dt: Dictionary = TribulationRules.inspect_loadout_warnings(
		c_low_dt_only, null, gd, TribulationRules.ASCENSION_STEP_ID, null, {}, FighterProfile.new()
	)
	var dt_only_summary: String = str(w_low_dt.omen_checklist.dao_tam_readiness.summary)
	assert_eq(str(w_low_dt.omen_checklist.dao_tam_readiness.band), "fragile", "40 dao_tam / 0 tam_ma -> fragile")
	assert_false(bool(w_low_dt.omen_checklist.dao_tam_readiness.heart_demon_risk), "tam_ma 0 does not flag heart_demon_risk")
	assert_true(dt_only_summary.contains("Fragile Dao Heart"), "low dao_tam only prints Fragile Dao Heart")
	assert_false(dt_only_summary.contains("Heart Demon 0"), "never prints bogus 'Heart Demon 0 >= 20' when tam_ma == 0")

	var c_high_tm_only := _ascension_char(95, 35.0)
	var w_high_tm: Dictionary = TribulationRules.inspect_loadout_warnings(
		c_high_tm_only, null, gd, TribulationRules.ASCENSION_STEP_ID, null, {}, FighterProfile.new()
	)
	var tm_only_summary: String = str(w_high_tm.omen_checklist.dao_tam_readiness.summary)
	assert_eq(str(w_high_tm.omen_checklist.dao_tam_readiness.band), "fragile", "95 dao_tam / 35 tam_ma -> fragile")
	assert_true(tm_only_summary.contains("Heart Demon 35"), "high tam_ma only prints Heart Demon condition")
	assert_false(tm_only_summary.contains("Fragile Dao Heart"), "never prints Fragile Dao Heart when dao_tam is steady")


func test_ascension_step_data_lint_and_preview_contract() -> void:
	var gd := game_data()
	var errs: PackedStringArray = TribulationRules.validate(gd)
	assert_true(errs.is_empty(), "shipped 3-step tribulation data passes lint cleanly: %s" % "; ".join(errs))

	var asc_bosses: Array = TribulationRules.bosses_for_step(gd, TribulationRules.ASCENSION_STEP_ID)
	assert_eq(asc_bosses.size(), 8, "hoa_than_to_ascension ships 8 hand-crafted bosses (2 per wave domain)")

	# Normal breakthrough should_trigger(gd, 4) stays false (AC-TK-06 compatibility).
	assert_false(TribulationRules.should_trigger(gd, 4), "DT normal breakthrough trigger stays false")

	var c_109 := _ascension_char()
	c_109.level = 109
	assert_false(TribulationRules.can_attempt_ascension(c_109, gd), "Lv 109 cannot attempt Ascension")
	assert_false(TribulationRules.should_trigger_ascension(gd, c_109), "Lv 109 does not trigger Ascension")

	var c_110 := _ascension_char()
	assert_true(TribulationRules.can_attempt_ascension(c_110, gd), "Lv 110 Hóa Thần can attempt Ascension")
	assert_true(TribulationRules.should_trigger_ascension(gd, c_110, true), "triggers when enabled")
	assert_false(TribulationRules.should_trigger_ascension(gd, c_110, false), "does not trigger combat when disabled")

	var prev: Dictionary = TribulationRules.ascension_preview(c_110, null, gd, true, null, {}, 1.2, FighterProfile.new())
	assert_true(bool(prev.eligible), "preview eligible at Lv 110")
	assert_eq(str(prev.step_id), TribulationRules.ASCENSION_STEP_ID, "step_id matches")
	assert_eq(int(prev.wave_count), 4, "4 waves")
	assert_eq(int(prev.rest_pulses), 10, "1.2x Sanctuary prep yields float-safe 8 + 2 = 10 rest pulses (Opus P2-14)")
	assert_eq(int(prev.bonus_rest_pulses), 2, "1.2x Sanctuary prep yields +2 bonus rest pulses (not 1!)")
	assert_eq(int(prev.loadout_warnings.qi_recovery_note.rest_pulses), 10, "loadout_warnings shares 10 rest pulses with runner")
	assert_eq(Array(prev.wave_domains).size(), 4, "4 wave domains exposed")
	assert_eq(str(Array(prev.wave_domains)[3].domain), "realm_barrier", "Wave 4 domain is realm_barrier (WA-P1-15)")
	assert_near(float(prev.sanctuary_prep_mult), 1.2, 1e-6, "sanctuary_prep_mult preserved")
	assert_true(bool(prev.boss_secrecy_preserved), "boss secrecy preserved")
	var prev_json: String = JSON.stringify(prev)
	for b in asc_bosses:
		assert_false(prev_json.contains(str(b.id)), "preview hides boss id %s" % str(b.id))

	# Opus P2-14: verify 1.4x Sanctuary prep also avoids float truncation (8 + 4 = 12) & data-driven constants exist.
	var cfg: Dictionary = TribulationRules.config(gd)
	assert_near(float(cfg.get("sanctuary_rest_pulse_scale", -1.0)), 10.0, 1e-9, "sanctuary_rest_pulse_scale in tribulation_rules.json")
	assert_near(float(cfg.get("sanctuary_m_eff_floor", -1.0)), 0.5, 1e-9, "sanctuary_m_eff_floor in tribulation_rules.json")
	var prev_14: Dictionary = TribulationRules.ascension_preview(c_110, null, gd, true, null, {}, 1.4, FighterProfile.new())
	assert_eq(int(prev_14.bonus_rest_pulses), 4, "1.4x Sanctuary prep yields +4 bonus rest pulses (not 3!)")
	assert_eq(int(prev_14.rest_pulses), 12, "1.4x Sanctuary prep yields 8 + 4 = 12 rest pulses")

	# Codex #16 & Opus P2-15: disabled-mode preview matches disabled runner (0 waves, 0 rest pulses, {} tempered_buff).
	var prev_off: Dictionary = TribulationRules.ascension_preview(c_110, null, gd, false, null, {}, 1.2, FighterProfile.new())
	assert_false(bool(prev_off.requires_combat), "disabled preview does not require combat")
	assert_eq(int(prev_off.wave_count), 0, "disabled preview reports 0 waves")
	assert_eq(int(prev_off.rest_pulses), 0, "disabled preview reports 0 rest pulses")
	assert_true((prev_off.tempered_buff as Dictionary).is_empty(), "disabled preview grants empty tempered_buff")
	assert_true(str(prev_off.disabled_note).contains("0 waves"), "disabled preview carries shared zero-wave text")
	assert_eq(int(prev_off.omen_checklist.wave_count), 0, "disabled omen_checklist reports 0 waves")

	# Opus P2-12 & WA-P1-15: Wave 4 verdict boss uses <= 0.30 HP share and non-spatial/non-weather terminology.
	var rules_text: String = JSON.stringify(cfg)
	var bosses_text: String = JSON.stringify(gd.file("tribulation_bosses"))
	assert_false(rules_text.contains("spatial_rift") or rules_text.contains("Spatial-Rift"), "tribulation_rules.json has zero spatial_rift terms")
	assert_false(bosses_text.contains("spatial_rift") or bosses_text.contains("Spatial-Rift"), "tribulation_bosses.json has zero spatial_rift terms")
	assert_false(bosses_text.contains("step through the rift") or bosses_text.contains("Không Gian Liệt Kiếp") or bosses_text.contains("silver wind"), "terminology hygiene clean in tribulation_bosses.json")
	for b in asc_bosses:
		if str(b.id) == "tk_asc_cuu_thien_pha_gioi":
			assert_true(str(b.tactical_note).contains("HP share"), "tk_asc_cuu_thien_pha_gioi tactical_note references HP share")
			assert_false(str(b.tactical_note).contains("Vitality"), "tk_asc_cuu_thien_pha_gioi tactical_note avoids overworld Vitality confusion")
			for eff in Array(b.build.effects):
				if str(eff.id) == "tk:asc_pha_gioi_verdict":
					assert_near(float(Array(eff.get("if", []))[0].value), 0.3, 1e-6, "tk:asc_pha_gioi_verdict triggers at hp_share <= 0.30")


func test_ascension_four_wave_dry_run_sanctuary_bonus_and_disabled_toggle() -> void:
	var gd := game_data()
	var prof := FighterCompiler.from_data("top_end", 4, gd)
	prof.stage_mult = Ladder.stage_mult(gd, 3)

	# 1. Dry-run 4 waves with stub fight_fn: verify exact domain order, no_heal=true on all 4 waves, and Sanctuary attenuation.
	var seen_base: Array = []
	var stub_base := func(req: FightRequest, ctx: Dictionary) -> FightResult:
		seen_base.append({
			"wave": int(ctx.wave),
			"no_heal": req.no_heal,
			"m_eff": float(ctx.m_eff),
			"domain": str(ctx.boss.get("wave_domain", "")),
			"boss_id": str(ctx.boss.get("id", "")),
			"start_q": req.start_qi_share,
		})
		return _stub_win_result(400000.0, 500000.0, 10000.0, 50000.0)

	var res_base: Dictionary = TribulationRunner.run_ascension({
		"world_seed": 2026,
		"char_id": "asc_hero",
		"player_profile": prof,
		"abs_season": 120,
		"tribulation_enabled": true,
	}, gd, stub_base)
	assert_true(bool(res_base.ok) and bool(res_base.ascended) and bool(res_base.survived), "4-wave dry-run survived")
	assert_eq(int(res_base.waves_cleared), 4, "all 4 waves cleared")
	assert_eq(seen_base.size(), 4, "4 fights dispatched")
	assert_eq(str(seen_base[0].domain), "body", "Wave 1 is Body / Physical Crucible")
	assert_eq(str(seen_base[1].domain), "qi", "Wave 2 is Qi / Elemental Tempest")
	assert_eq(str(seen_base[2].domain), "soul", "Wave 3 is Soul / Heart-Demon Trial")
	assert_eq(str(seen_base[3].domain), "realm_barrier", "Wave 4 is Realm-Seam Apex Crucible")
	for row in seen_base:
		assert_true(bool(row.no_heal), "no_heal stays true on wave %d" % int(row.wave))

	# 2. With Great Project Sanctuary / Array prep bonus multiplier (1.2x): float-safe +2 rest pulses, attenuates m_eff,
	#    and does NOT mutate prep before setup_hash() so boss draw stays invariant (WA-P2-03).
	var seen_sanc: Array = []
	var stub_sanc := func(req: FightRequest, ctx: Dictionary) -> FightResult:
		seen_sanc.append({"m_eff": float(ctx.m_eff), "start_q": req.start_qi_share, "boss_id": str(ctx.boss.get("id", ""))})
		return _stub_win_result(400000.0, 500000.0, 10000.0, 50000.0)

	var res_sanc: Dictionary = TribulationRunner.run_ascension({
		"world_seed": 2026,
		"char_id": "asc_hero",
		"player_profile": prof,
		"abs_season": 120,
		"tribulation_enabled": true,
		"sanctuary_prep_mult": 1.2,
	}, gd, stub_sanc)
	assert_true(bool(res_sanc.ok) and bool(res_sanc.ascended), "Sanctuary-assisted run succeeded")
	assert_near(float(res_sanc.sanctuary_prep_mult), 1.2, 1e-6, "result records sanctuary_prep_mult")
	assert_eq(int(res_sanc.bonus_rest_pulses), 2, "1.2x Sanctuary prep grants float-safe +2 bonus rest pulses")
	assert_eq(int(res_sanc.rest_pulses), 10, "1.2x Sanctuary prep grants 10 total rest pulses")
	assert_eq(int(res_sanc.setup_hash), int(res_base.setup_hash), "sanctuary_prep_mult does not mutate prep before setup_hash (WA-P2-03)")
	assert_eq(int(res_sanc.tribulation_id), int(res_base.tribulation_id), "tribulation_id invariant under sanctuary_prep_mult")
	assert_eq(str(seen_sanc[3].boss_id), str(seen_base[3].boss_id), "same Wave 4 boss drawn under sanctuary_prep_mult")
	assert_true(float(seen_sanc[3].m_eff) < float(seen_base[3].m_eff), "Sanctuary prep attenuates Wave 4 boss m_eff")
	assert_true(float(seen_sanc[1].start_q) > float(seen_base[1].start_q), "Sanctuary prep boosts between-wave Qi recovery")

	# 3. With tribulation_enabled == false: Ascension Ritual completes cleanly without a single fight and grants {} tempered_buff (Opus P2-15)!
	var fight_called := [0]
	var fail_if_called := func(_req: FightRequest, _ctx: Dictionary) -> FightResult:
		fight_called[0] += 1
		return _stub_win_result()
	var res_off: Dictionary = TribulationRunner.run_ascension({
		"world_seed": 2026,
		"char_id": "asc_hero",
		"player_profile": prof,
		"tribulation_enabled": false,
	}, gd, fail_if_called)
	assert_true(bool(res_off.ok) and bool(res_off.ascended) and bool(res_off.ritual_bypassed), "disabled toggle bypasses combat")
	assert_eq(str(res_off.final_ending), "ascended_ritual", "final_ending == ascended_ritual")
	assert_eq(int(fight_called[0]), 0, "zero fights run when tribulation_enabled == false")
	assert_eq(int(res_off.wave_count), 0, "disabled runner reports 0 waves")
	assert_eq(int(res_off.rest_pulses), 0, "disabled runner reports 0 rest pulses")
	assert_true((res_off.tempered_buff as Dictionary).is_empty(), "disabled run_ascension returns empty tempered_buff matching Steps 1-2 (Opus P2-15)")
	assert_true(PackedStringArray(res_off.notes)[0].contains("0 waves"), "disabled runner uses shared zero-wave note")


func test_ascension_real_combat_deterministic_four_wave_run() -> void:
	var gd := game_data()
	var prof := FighterCompiler.from_data("top_end", 4, gd)
	prof.stage_mult = Ladder.stage_mult(gd, 3)
	prof.life["dao_tam"] = 95.0
	prof.tam_ma = 0.0
	var params := {
		"world_seed": 9901,
		"char_id": "apex_dt_110",
		"player_profile": prof,
		"place_tags": [&"vein"],
		"abs_season": 200,
		"tribulation_enabled": true,
		"log_enabled": false,
	}
	var r1: Dictionary = TribulationRunner.run_ascension(params, gd)
	var r2: Dictionary = TribulationRunner.run_ascension(params, gd)
	assert_true(bool(r1.ok) and bool(r2.ok), "real Combat 4-wave Ascension runs cleanly")
	assert_eq(int(r1.tribulation_id), int(r2.tribulation_id), "deterministic tribulation_id")
	assert_eq(bool(r1.ascended), bool(r2.ascended), "deterministic Ascension outcome")
	assert_eq(int(r1.waves_cleared), int(r2.waves_cleared), "deterministic waves_cleared")
	assert_true(bool(r1.ascended), "apex Lv 110 top_end build clears 4-wave Cửu Thiên Phi Thăng Kiếp (cleared %d/4, fail=%s)" % [int(r1.waves_cleared), str(r1.fail_reason)])


func test_step_rules_overrides_wave_domains_deterministic_draw_and_out_of_range_guards() -> void:
	var gd := game_data()

	# 1. step_dao_tam_thresholds: defaults on empty step vs explicit per-step overrides.
	var dt_def: Dictionary = TribulationRules.step_dao_tam_thresholds({})
	assert_near(float(dt_def.safe), 70.0, 1e-9, "default safe threshold == 70")
	assert_near(float(dt_def.danger), 45.0, 1e-9, "default danger threshold == 45")
	assert_near(float(dt_def.tam_ma_warn), 25.0, 1e-9, "default tam_ma_warn == 25")
	var dt_custom: Dictionary = TribulationRules.step_dao_tam_thresholds({
		"dao_tam_thresholds": {"safe": 85.0, "danger": 55.0, "tam_ma_warn": 18.0}
	})
	assert_near(float(dt_custom.safe), 85.0, 1e-9, "custom safe override honored")
	assert_near(float(dt_custom.danger), 55.0, 1e-9, "custom danger override honored")
	assert_near(float(dt_custom.tam_ma_warn), 18.0, 1e-9, "custom tam_ma_warn override honored")

	# 2. step_wave_domains: empty/unknown step -> []; explicit Ascension domains; derived domains bounded to Threat kinds.
	assert_eq(TribulationRules.step_wave_domains(gd, {}), [], "empty step returns empty wave_domains")
	assert_eq(TribulationRules.step_wave_domains(gd, {"id": "nonexistent_step"}), [], "unknown step returns empty wave_domains")
	var asc_step: Dictionary = TribulationRules.ascension_step(gd)
	var asc_domains: Array = TribulationRules.step_wave_domains(gd, asc_step)
	assert_eq(asc_domains.size(), 4, "Ascension step exposes 4 wave domains")
	var kd_step: Dictionary = TribulationRules.step_for(gd, 2)
	var kd_derived_step: Dictionary = kd_step.duplicate(true)
	kd_derived_step.erase("wave_domains")
	var derived_domains: Array = TribulationRules.step_wave_domains(gd, kd_derived_step)
	assert_true(derived_domains.size() >= 1 and derived_domains.size() <= 3, "derived domain pool bounded to 1..3 threat kinds")
	for row in derived_domains:
		assert_true(TribulationRules.THREAT_KINDS.has(str((row as Dictionary).get("domain", ""))), "derived domain in THREAT_KINDS")

	# 3. effective_step_rules override precedence (params > rules_override > step > rules) & disabled zeroing.
	var eff_override: Dictionary = TribulationRules.effective_step_rules(
		gd,
		asc_step,
		true,
		1.25,
		{"wave_count": 5, "rest_pulses": 11, "sanctuary_rest_pulse_scale": 8.0, "sanctuary_m_eff_floor": 0.6},
		{"wave_count": 6, "rest_pulses": 14}
	)
	assert_eq(int(eff_override.wave_count), 6, "params.wave_count beats rules_override and step")
	assert_eq(int(eff_override.base_rest_pulses), 14, "params.rest_pulses beats rules_override and step")
	assert_eq(int(eff_override.bonus_rest_pulses), 2, "floor((1.25 - 1.0) * 8.0) == 2 bonus pulses")
	assert_eq(int(eff_override.rest_pulses), 16, "total rest_pulses sums base + bonus")
	assert_near(float(eff_override.sanctuary_m_eff_floor), 0.6, 1e-9, "rules_override sanctuary_m_eff_floor honored")
	var eff_off: Dictionary = TribulationRules.effective_step_rules(gd, asc_step, false, 1.5, {"wave_count": 5})
	assert_false(bool(eff_off.requires_combat), "disabled effective_step_rules clears requires_combat")
	assert_eq(int(eff_off.wave_count), 0, "disabled effective_step_rules zeroes wave_count")
	assert_eq(int(eff_off.rest_pulses), 0, "disabled effective_step_rules zeroes rest_pulses")
	assert_eq(Array(eff_off.wave_domains), [], "disabled effective_step_rules clears wave_domains")

	# 4. draw_waves_for_step: deterministic, distinct bosses across waves, slotted order, and out-of-range guards.
	var asc_pool: Array = TribulationRules.bosses_for_step(gd, TribulationRules.ASCENSION_STEP_ID)
	var draw_a: Array = TribulationRules.draw_waves_for_step(asc_step, asc_pool, 4, 77777)
	var draw_b: Array = TribulationRules.draw_waves_for_step(asc_step, asc_pool, 4, 77777)
	assert_eq(draw_a.size(), 4, "slotted Ascension draw returns 4 bosses")
	var seen_ids := {}
	for i in draw_a.size():
		var ba: Dictionary = draw_a[i] as Dictionary
		var bb: Dictionary = draw_b[i] as Dictionary
		assert_eq(str(ba.id), str(bb.id), "wave %d draw deterministic across identical tk_id" % (i + 1))
		assert_eq(int(ba.get("wave_slot", 0)), i + 1, "wave %d matches wave_slot %d" % [i + 1, i + 1])
		assert_false(seen_ids.has(str(ba.id)), "boss %s drawn without duplicate" % str(ba.id))
		seen_ids[str(ba.id)] = true

	var kd_pool: Array = TribulationRules.bosses_for_step(gd, str(kd_step.id))
	var unslotted_a: Array = TribulationRules.draw_waves_for_step(kd_step, kd_pool, 3, 88888)
	var unslotted_b: Array = TribulationRules.draw_waves_for_step(kd_step, kd_pool, 3, 88888)
	assert_eq(unslotted_a.size(), 3, "unslotted step draws 3 bosses")
	var seen_unslotted := {}
	for i in unslotted_a.size():
		var bid: String = str((unslotted_a[i] as Dictionary).id)
		assert_eq(bid, str((unslotted_b[i] as Dictionary).id), "unslotted wave %d deterministic" % (i + 1))
		assert_false(seen_unslotted.has(bid), "unslotted draw has no duplicates")
		seen_unslotted[bid] = true

	# Out-of-range step & draw bounds guards.
	assert_eq(TribulationRules.draw_waves_for_step(asc_step, asc_pool, 0, 123), [], "wave_count == 0 returns []")
	assert_eq(TribulationRules.draw_waves_for_step(asc_step, asc_pool, -2, 123), [], "negative wave_count returns []")
	assert_eq(TribulationRules.draw_waves_for_step(asc_step, [], 4, 123), [], "empty pool returns []")
	var over_draw: Array = TribulationRules.draw_waves_for_step(asc_step, asc_pool, 99, 123)
	assert_eq(over_draw.size(), asc_pool.size(), "wave_count > pool.size() caps cleanly at pool size")
	assert_true(TribulationRules.step_for(gd, -1).is_empty(), "step_for(-1) returns {}")
	assert_true(TribulationRules.step_for(gd, 99).is_empty(), "step_for(99) returns {}")
	assert_true(TribulationRules.step_by_id(gd, "invalid_step_id").is_empty(), "step_by_id(unknown) returns {}")
