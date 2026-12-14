extends DaoTestSuite
## Phase C Milestone 0 Slice 2C Lane 1 — #4 Time & Turn P0 hardening tests.
## Covers AC-TT-21, AC-TT-22, AC-TT-23, AC-TT-24, AC-TT-25, AC-TT-26, AC-TT-29, AC-TT-32, and ADR-0002 _gather_herbs.

const _SessionMultiRunner := preload("res://src/gameplay/session/session_multi_runner.gd")

func _session(gd_override: GameData = null) -> GameSession:
	var s := TestFixtures.cached_small_session(4404, {"mode": "roll", "name": "Thời Gian", "gender": "male", "origin": "tan_tu"})
	if gd_override != null:
		s.gd = gd_override
		s._wire()
	s.pending_event = {}
	s.pending_mercy = {}
	return s


func _add_owned_beast(s: GameSession, place_id: String) -> String:
	var bid: String = s.builds.create_person(s.rng, {
		"realm_index": 0,
		"stage": 0,
		"location_id": place_id,
		"is_beast": true,
	})
	var b: Dictionary = s.db.get_record("people", bid)
	b["owner_id"] = s.player.id
	b["loyalty"] = 80.0
	s.player.beasts.append(bid)
	s.sync_player()
	return bid


func _give_recipe_ingredients(s: GameSession, recipe_id: String, copies: int = 1) -> void:
	var rec: Dictionary = s.gd.recipe(recipe_id)
	assert_false(rec.is_empty(), "recipe '%s' exists" % recipe_id)
	for _c in copies:
		for ing in rec.get("ingredients", []):
			if Alchemy.is_herb_entry(ing):
				for _q in int(ing.qty):
					var h: Dictionary = s.items.herb(str(ing.herb), float(ing.min_age) + 1.0)
					h["owner_id"] = s.player.id
					s.db.add("items", h)
			else:
				var hid: String = Alchemy.basic_herb(s.gd, str(ing.element))
				var ages: Array = Alchemy.companion_ages(s.gd, str(ing.element), float(ing.value))
				for a in ages:
					var h2: Dictionary = s.items.herb(hid, float(a) + 1.0)
					h2["owner_id"] = s.player.id
					s.db.add("items", h2)


# --- 1. Step 17 stale StatSheet old-age death check (ADR-0013 / AC-TT-22) ---------------------------------------------

func test_step17_rebuilds_fresh_stat_sheet_before_old_age_death_ac_tt_22() -> void:
	# Case A: An interaction buff adding +5 lifespan expires at Step 9 of _pass_season.
	# Stale Step-1 StatSheet would wrongly keep the player alive; fresh Step-17 sheet triggers death.
	var s_expire := _session()
	var base_life: float = CultivationRules.lifespan(s_expire.player, s_expire.gd, s_expire.sheet()).total
	s_expire.player.interaction_buffs.append({
		"source": "Tạm duyên thọ",
		"stat": "lifespan_years",
		"value": 5.0,
		"expires_season": s_expire.season_index() + 1,
	})
	assert_true(CultivationRules.lifespan(s_expire.player, s_expire.gd, s_expire.sheet()).total > base_life, "buff raises lifespan at Step 1")
	s_expire.player.age = base_life - 0.25
	var r_exp: Dictionary = s_expire._pass_season("")
	assert_true(bool(r_exp.died), "AC-TT-22: expiring lifespan buff triggers old-age death on fresh Step-17 sheet")
	assert_true(s_expire.life_over, "life_over set on old-age death")
	s_expire.shutdown()

	# Case B: Technique layer-up during Step 1 CongPhap.season_tick grants lifespan_years before Step 17.
	# Stale Step-1 StatSheet would wrongly kill the player; fresh Step-17 sheet keeps the player alive.
	var s_survive := _session()
	var own_el: String = s_survive.player.linh_can.strongest_element()
	var tech_id: String = "test_longevity_art"
	var tech_def := {
		"tech_id": tech_id,
		"name": "Trường Thọ Tâm Pháp",
		"tier": 0,
		"tech_kind": "main",
		"names": [own_el],
		"layers": 3,
		"bonuses": [
			{"stat": "lifespan_years", "value": 20.0},
		],
		"abilities": [],
		"seal_clusters": [],
	}
	var l2_cost: float = CongPhap.layer_cost(s_survive.gd, tech_def, 2, s_survive.player.realm_index)
	s_survive.player.techniques[tech_id] = {
		"def": tech_def,
		"layer": 1,
		"mastery": l2_cost - 0.01,
		"seal_seasons": 0,
	}
	s_survive.player.main_tech = tech_id
	s_survive.player.aux_tech = []
	var life_before: float = CultivationRules.lifespan(s_survive.player, s_survive.gd, s_survive.sheet()).total
	s_survive.player.age = life_before - 0.25
	var r_surv: Dictionary = s_survive._pass_season("cultivate")
	assert_false(Array(r_surv.get("techniques", [])).is_empty(), "precondition: technique advanced a layer in Step 1")
	assert_true(CultivationRules.lifespan(s_survive.player, s_survive.gd, s_survive.sheet()).total > life_before, "layer-up increased lifespan")
	assert_false(bool(r_surv.died), "AC-TT-22: fresh Step-17 sheet sees layer-up lifespan increase and player survives")
	assert_false(s_survive.life_over, "player stays alive")
	s_survive.shutdown()


# --- 2. Cap #8 + Formula E double-cultivation exploit fix (AC-TT-23) --------------------------------------------------

func test_cap8_interval_overlap_proration_closes_double_cultivation_exploit_ac_tt_23() -> void:
	var s := _session()
	var arrays: Array = s.db.find("places", func(p): return bool(p.get("array", false)))
	assert_true(arrays.size() >= 2, "at least 2 teleport-array cities")
	var a0: Dictionary = arrays[0]
	var a1: Dictionary = arrays[1]
	# Equalize density & strip qi/residences so R_origin == R_dest cleanly.
	a0["density"] = 1.0
	a0["qi"] = {}
	a1["density"] = 1.0
	a1["qi"] = {}
	s.player.grant_capability(8)
	s.player.linh_thach = 100000
	s.player.location_id = str(a0.id)
	s.player.home_id = str(a0.id)
	s.player.tu_vi = 0.0
	s.player.realm_index = 2   # Kết Đan so single-season gains stay well below level cost (no stage-up distortion)
	s.player.level = Ladder.stage_first_level(s.gd, 2, 0)
	s.sync_player()

	var rate_r: float = CultivationRules.rate_per_season(s.player, s.gd, s.db, s.sheet(), 1.0, false, {}).total
	assert_true(rate_r > 0.0, "positive baseline rate R")
	var cap8_mult: float = clampf(float(s.gd.capability(8).params.rate_mult), 0.0, 1.0)
	var eta: float = clampf(float(s.gd.file(Travel.RULES_FILE).get("partial_season_efficiency", 1.0)), 0.0, 1.0)
	var fee_s: float = float(s.teleport_fee(str(a1.id)).seasons)   # 0.05

	# (a) Untaxed short hop: used_before = 0.0, t_base = 0.05 -> 0.5 * 0.05 * R + 0.95 * R = 0.975 * R <= 1.0 * R
	s.season_time_used = 0.0
	s.player.tu_vi = 0.0
	var r_a: Dictionary = s.teleport(str(a1.id))
	assert_true(bool(r_a.ok), "untaxed teleport ok")
	var expected_a: float = cap8_mult * fee_s * rate_r + (1.0 - fee_s) * eta * rate_r
	assert_near(s.player.tu_vi, expected_a, 0.05, "AC-TT-23(a): untaxed short hop gain %.2f == %.2f (<= R=%.2f)" % [s.player.tu_vi, expected_a, rate_r])
	assert_true(s.player.tu_vi <= rate_r + 1e-4, "AC-TT-23(a): never beats open cultivation 1.0*R")

	# (b) Taxed micro-hop: used_before = 0.50, t_base = 0.05 -> travel_share_0 = 0.05, remainder = 0.45
	s.pending_event = {}
	s.season_time_used = 0.50
	s.player.tu_vi = 0.0
	var r_b: Dictionary = s.teleport(str(a0.id))
	assert_true(bool(r_b.ok), "taxed micro-hop ok")
	var expected_b: float = cap8_mult * fee_s * rate_r + (1.0 - (0.50 + fee_s)) * eta * rate_r
	assert_near(s.player.tu_vi, expected_b, 0.05, "AC-TT-23(b): taxed micro-hop %.2f == %.2f" % [s.player.tu_vi, expected_b])
	assert_true(s.player.tu_vi <= 0.50 * rate_r + 1e-4, "AC-TT-23(b): never beats taxed open 0.50*R")

	# (c) Honest taxed half-season travel: used_before = 0.50, t_base = 0.50, t_eff = 1.00 -> share_0 = 0.50, remainder = 0.0
	# Build two linked non-tile places so travel() uses exact route.seasons = 0.50 without grid override.
	s.pending_event = {}
	var p_from_id: String = s.db.add("places", {"name": "Trạm Giáp", "type": "town", "kind": "town", "density": 1.0, "qi": {}, "links": []})
	var p_to_id: String = s.db.add("places", {"name": "Trạm Ất", "type": "town", "kind": "town", "density": 1.0, "qi": {}, "links": []})
	s.db.get_record("places", p_from_id)["links"] = [{"to": p_to_id, "seasons": 0.50}]
	s.db.get_record("places", p_to_id)["links"] = [{"to": p_from_id, "seasons": 0.50}]
	s.knowledge.places[p_from_id] = true
	s.knowledge.places[p_to_id] = true
	s.player.location_id = p_from_id
	s.season_time_used = 0.50
	s.player.tu_vi = 0.0
	var f_spd: float = Travel.speed_factor(s.gd, s.sheet().total("travel_speed_pct"))
	# Adjust link seasons so route.seasons = 0.50 after speed factor division.
	s.db.get_record("places", p_from_id)["links"] = [{"to": p_to_id, "seasons": 0.50 * f_spd}]
	var r_c: Dictionary = s.travel(p_to_id)
	assert_true(bool(r_c.ok), "honest taxed half-season travel ok")
	var expected_c: float = cap8_mult * 0.50 * rate_r
	assert_near(s.player.tu_vi, expected_c, 0.05, "AC-TT-23(c): honest taxed travel %.2f == %.2f (not double-taxed to %.2f)" % [s.player.tu_vi, expected_c, expected_c * 0.5])

	# (d) Spilled taxed teleport: used_before = 1.0, fee.seasons = 0.05 -> t_eff = 1.05 (2 seasons)
	# Season 0: travel_share_0 = 0.0 (0 gain); Season 1: travel_share_1 = 0.05 + remainder 0.95 -> 0.975*R
	s.pending_event = {}
	s.player.location_id = str(a0.id)
	s.season_time_used = 1.0
	s.player.tu_vi = 0.0
	var s0: int = s.season_index()
	var r_d: Dictionary = s.teleport(str(a1.id))
	assert_true(bool(r_d.ok), "spilled taxed teleport ok")
	assert_eq(s.season_index() - s0, 2, "AC-TT-23(d): used=1.0 + 0.05 spills into 2 seasons")
	assert_near(s.player.tu_vi, expected_a, 0.05, "AC-TT-23(d): spilled teleport awards 0 on season 0 and 0.975*R on season 1")
	s.shutdown()


# --- 3. Free max-grade residence rent-dodging fix (AC-TT-24) ----------------------------------------------------------

func test_residence_upfront_rent_double_bill_skip_and_pre_cultivation_downgrade_ac_tt_24() -> void:
	var s := _session()
	var city: Dictionary = s.db.find("places", func(p): return str(p.get("kind", "")) == "city")[0]
	s.player.location_id = str(city.id)
	s.player.realm_index = 2   # Kết Đan so grades 2 & 3 are legal
	s.player.level = Ladder.stage_first_level(s.gd, 2, 0)
	s.sync_player()

	# (a) 0 spirit stones -> refused upfront (no free max-grade season!)
	s.player.linh_thach = 0
	var r_broke: Dictionary = s.take_residence(2, false)
	assert_false(bool(r_broke.ok), "AC-TT-24: take_residence with 0 LT refused upfront")

	# Compute exact grade-2 rent and pay upfront with exact funds.
	var cfg: Dictionary = MapWorks.cfg(s.gd)
	var d_res2: float = float(LandQi.stacked_density(s.gd, s.player, city.qi, float(city.density), 0.0).total) + float(cfg.furnish_per_grade) * 2
	var rent2: int = MapWorks.rent(s.gd, s.player.realm_index, d_res2)
	assert_true(rent2 > 0, "grade 2 rent > 0")
	s.player.linh_thach = rent2
	var season_s: int = s.season_index()
	var r_ok: Dictionary = s.take_residence(2, false)
	assert_true(bool(r_ok.ok), "take_residence(2) succeeds with exact upfront rent: %s" % str(r_ok.lines))
	assert_eq(s.player.linh_thach, 0, "AC-TT-24: upfront first-season rent collected immediately")
	var res: Dictionary = city.qi.residences[s.player.id]
	assert_eq(int(res.get("rent_paid_season", -1)), season_s, "AC-TT-24: rent_paid_season stamped to current season")

	# (b) Same-season _pass_season("cultivate"): skips double-billing and cultivates at grade-2 density!
	s.player.tu_vi = 0.0
	s._pass_season("cultivate")
	var gain_grade2: float = s.player.tu_vi
	assert_eq(int(city.qi.residences[s.player.id].grade), 2, "AC-TT-24: grade 2 preserved on already-paid season S (no double-bill)")
	assert_eq(s.player.linh_thach, 0, "no extra rent taken on season S")

	# (c) Next season S+1 with 0 LT: _bill_residence runs BEFORE Step 2 cultivation, downgrading to grade 1 first!
	s.player.tu_vi = 0.0
	s.player.linh_thach = 0
	var r_s1: Dictionary = s._pass_season("cultivate")
	var gain_grade1: float = s.player.tu_vi
	assert_eq(int(city.qi.residences[s.player.id].grade), 1, "AC-TT-24: unpaid season S+1 downgraded to grade 1")
	assert_true(bool(city.qi.residences[s.player.id].get("origin", false)), "downgraded lease becomes free grade-1 room")
	assert_true(gain_grade1 < gain_grade2, "AC-TT-24: Step 2 cultivation used downgraded grade-1 density (%.2f < %.2f)" % [gain_grade1, gain_grade2])
	var lines_s1: Array = s._news_lines(r_s1.news)
	assert_true(lines_s1.any(func(l): return str(l).contains("could not pay the rent")), "downgrade notice preserved via _notices")

	# (d) Same-place same-season upgrade grade 2 -> grade 3 charges ONLY delta (rent3 - rent2).
	s.player.linh_thach = 5000
	assert_true(bool(s.take_residence(2, false).ok), "rent grade 2")
	var rent2_actual: int = int(city.qi.residences[s.player.id].rent)
	assert_eq(s.player.linh_thach, 5000 - rent2_actual, "paid rent2 upfront")
	assert_true(bool(s.take_residence(3, false).ok), "upgrade to grade 3 same place same season")
	var rent3_actual: int = int(city.qi.residences[s.player.id].rent)
	assert_true(rent3_actual > rent2_actual, "grade 3 rent > grade 2 rent")
	assert_eq(s.player.linh_thach, 5000 - rent3_actual, "AC-TT-24: same-season upgrade charged only max(0, rent3 - rent2), total = rent3")
	s.shutdown()


# --- 4. out.news overwrite fix (AC-TT-21) -----------------------------------------------------------------------------

func test_pass_season_preserves_abode_works_rent_notices_without_news_overwrite_ac_tt_21() -> void:
	var s := _session()
	var home: Dictionary = s.db.get_record("places", s.player.home_id)
	# Seed an unpaid rented residence from a prior season so _bill_residence emits a notice,
	# AND seed a pending abode grade-up on home.qi.abode (or left array fading) so CaveAbode emits a notice.
	home.qi["residences"] = {
		s.player.id: {"grade": 2, "own": false, "rent": 500, "rent_paid_season": s.season_index() - 1, "order": [], "dormant": []},
	}
	home.qi["arrays_left"] = {
		s.player.id: {"tu_linh": {"level": 1, "unpaid": int(CaveAbode.cfg(s.gd).get("array_fade_seasons", 4)) - 1}},
	}
	s.player.linh_thach = 0
	var r: Dictionary = s._pass_season("")
	# out.news must contain ONLY World DB event IDs (never raw pre-formatted notice strings).
	for eid in r.news:
		assert_false(str(eid).contains("could not pay the rent"), "out.news holds event IDs, not raw rent notice")
		assert_false(str(eid).contains("faded away"), "out.news holds event IDs, not raw fade notice")
	# _news_lines(r.news) must preserve BOTH notices via _notices!
	var formatted: Array = s._news_lines(r.news)
	assert_true(formatted.any(func(l): return str(l).contains("could not pay the rent")), "AC-TT-21: rent notice preserved in _news_lines: %s" % str(formatted))
	assert_true(formatted.any(func(l): return str(l).contains("faded away")), "AC-TT-21: abode fade_left notice preserved in _news_lines: %s" % str(formatted))
	s.shutdown()


# --- 5. Cap #10 "10_brew" rollover leak & atomic craft(r1, r2) (AC-TT-25) ---------------------------------------------

func test_cap10_atomic_craft_and_legacy_10_brew_cleanup_ac_tt_25() -> void:
	var s := _session()
	var rid: String = "tu_khi_dan"
	s.player.linh_thach = 10000
	_give_recipe_ingredients(s, rid, 4)

	# (b) Without Cap #10, craft(r1, r2) with extra_recipe_id != "" returns {ok: false} in 0 seasons.
	var s0: int = s.season_index()
	var lt0: int = s.player.linh_thach
	var r_no_cap: Dictionary = s.craft(rid, rid)
	assert_false(bool(r_no_cap.ok), "AC-TT-25(b): extra_recipe_id rejected without Cap #10")
	assert_eq(s.season_index(), s0, "0 seasons passed on rejection")
	assert_eq(s.player.linh_thach, lt0, "0 fuel spent on rejection")

	# Grant Cap #10 (*Đan Hỏa Phân Lô*).
	s.player.grant_capability(10)

	# (c) Single-recipe craft(r1) ALWAYS advances 1 season and never leaves "10_brew" pending!
	var r_single: Dictionary = s.craft(rid)
	assert_true(bool(r_single.ok), "single craft succeeds: %s" % str(r_single.lines))
	assert_eq(s.season_index(), s0 + 1, "AC-TT-25(c): single craft advances 1 season even with Cap #10")
	assert_false(s.player.cap_used.has("10_brew"), "AC-TT-25(c): no 10_brew rollover flag left behind")

	# (a) Atomic craft(r1, r2) executes BOTH brews in exactly 1 season.
	var s1: int = s.season_index()
	var herbs_before: int = s.db.items_of(s.player.id).filter(func(i): return i.kind == "herb" and int(i.get("plot", -1)) < 0).size()
	var r_dual: Dictionary = s.craft(rid, rid)
	assert_true(bool(r_dual.ok), "AC-TT-25(a): atomic dual craft succeeds: %s" % str(r_dual.lines))
	assert_eq(s.season_index(), s1 + 1, "AC-TT-25(a): atomic dual craft passes exactly 1 season")
	assert_true(Array(r_dual.lines).any(func(l): return str(l).contains("Second furnace:")), "AC-TT-25(a): second furnace executed")
	assert_false(s.player.cap_used.has("10_brew"), "no 10_brew flag set")
	var herbs_after: int = s.db.items_of(s.player.id).filter(func(i): return i.kind == "herb" and int(i.get("plot", -1)) < 0).size()
	assert_true(herbs_after < herbs_before, "herbs consumed for both brews")

	# Atomic pre-validation failure: only enough ingredients for 1 recipe (not 2) -> refuses in 0 seasons, 0 consumed!
	# Clear remaining herbs and add exactly 1 recipe's worth.
	for it in s.db.items_of(s.player.id).filter(func(i): return i.kind == "herb" and int(i.get("plot", -1)) < 0):
		s.db.remove("items", str(it.id))
	_give_recipe_ingredients(s, rid, 1)
	var herbs_one: int = s.db.items_of(s.player.id).filter(func(i): return i.kind == "herb" and int(i.get("plot", -1)) < 0).size()
	var s2: int = s.season_index()
	var lt2: int = s.player.linh_thach
	var r_short: Dictionary = s.craft(rid, rid)
	assert_false(bool(r_short.ok), "atomic dual craft refuses when combined ingredients only cover 1 brew")
	assert_eq(s.season_index(), s2, "0 seasons passed on combined-ingredient failure")
	assert_eq(s.player.linh_thach, lt2, "0 fuel consumed on combined-ingredient failure")
	assert_eq(s.db.items_of(s.player.id).filter(func(i): return i.kind == "herb" and int(i.get("plot", -1)) < 0).size(), herbs_one, "0 herbs consumed on failure")

	# (d) Legacy save carrying cap_used["10_brew"] = true has it unconditionally erased in _pass_season Step 9.
	s.player.cap_used["10_brew"] = true
	s._pass_season("")
	assert_false(s.player.cap_used.has("10_brew"), "AC-TT-25(d): legacy 10_brew key erased in _pass_season Step 9")
	s.shutdown()


# --- 6. teleport focus-tax / negative-remainder / beast-relocation fixes (AC-TT-26) -----------------------------------

func test_teleport_focus_tax_split_no_negative_remainder_and_beast_relocation_ac_tt_26() -> void:
	var s := _session()
	var arrays: Array = s.db.find("places", func(p): return bool(p.get("array", false)))
	assert_true(arrays.size() >= 2, "at least 2 array cities")
	var a0: Dictionary = arrays[0]
	var a1: Dictionary = arrays[1]
	a0["density"] = 1.0
	a0["qi"] = {}
	a1["density"] = 1.0
	a1["qi"] = {}
	s.player.linh_thach = 100000
	s.player.location_id = str(a0.id)
	s.player.home_id = str(a0.id)
	s.player.realm_index = 2
	s.player.level = Ladder.stage_first_level(s.gd, 2, 0)
	var bid: String = _add_owned_beast(s, str(a0.id))
	var rate_r: float = CultivationRules.rate_per_season(s.player, s.gd, s.db, s.sheet(), 1.0, false, {}).total
	var eta: float = clampf(float(s.gd.file(Travel.RULES_FILE).get("partial_season_efficiency", 1.0)), 0.0, 1.0)

	# (a) used_before = 0.60, fee.seasons = 0.05 -> 1 season, remainder_frac = 0.35, beast relocated
	s.season_time_used = 0.60
	s.player.tu_vi = 0.0
	var s0: int = s.season_index()
	var r_a: Dictionary = s.teleport(str(a1.id))
	assert_true(bool(r_a.ok), "AC-TT-26(a): teleport ok")
	assert_eq(s.season_index() - s0, 1, "AC-TT-26(a): 0.60 + 0.05 = 0.65 -> 1 season")
	assert_near(s.player.tu_vi, rate_r * 0.35 * eta, 0.05, "AC-TT-26(a): remainder_frac == 0.35")
	assert_eq(str(s.db.get_record("people", bid).location_id), str(a1.id), "AC-TT-26(d): owned beast relocated on teleport")

	# (b) used_before = 1.0, fee.seasons = 0.05 -> Travel.split(1.05) = 2 seasons, remainder_frac = 0.95
	s.pending_event = {}
	s.season_time_used = 1.0
	s.player.tu_vi = 0.0
	var s1: int = s.season_index()
	var r_b: Dictionary = s.teleport(str(a0.id))
	assert_true(bool(r_b.ok), "AC-TT-26(b): spilled teleport ok")
	assert_eq(s.season_index() - s1, 2, "AC-TT-26(b): used=1.0 + 0.05 spills into 2 seasons")
	assert_near(s.player.tu_vi, rate_r * 0.95 * eta, 0.05, "AC-TT-26(b): remainder_frac == 0.95")
	assert_eq(str(s.db.get_record("people", bid).location_id), str(a0.id), "AC-TT-26(d): owned beast relocated back")
	assert_eq(s._bulk_left, -1, "bulk handle closed cleanly after multi-season teleport")

	# (c) Oversized jump_seasons = 1.50, used_before = 0.0 -> Travel.split(1.50) = 2 seasons, remainder 0.50 (never negative!)
	s.pending_event = {}
	s.gd = TestFixtures.mutable_game_data(
		{Travel.RULES_FILE: {"teleport": {"jump_seasons": 1.50}}},
		TestFixtures.small_game_data(false)
	)
	s._wire()
	s.season_time_used = 0.0
	s.player.tu_vi = 0.0
	var s2: int = s.season_index()
	var r_c: Dictionary = s.teleport(str(a1.id))
	assert_true(bool(r_c.ok), "AC-TT-26(c): oversized jump_seasons teleport ok")
	assert_eq(s.season_index() - s2, 2, "AC-TT-26(c): 1.50 -> 2 seasons")
	assert_near(s.player.tu_vi, rate_r * 0.50 * eta, 0.05, "AC-TT-26(c): remainder_frac == 0.50, never negative")
	assert_false(" ".join(PackedStringArray(r_c.lines)).contains("+-"), "AC-TT-26(c): never prints negative '+-' tu vi")
	assert_eq(str(s.db.get_record("people", bid).location_id), str(a1.id), "AC-TT-26(d): owned beast relocated on 1.50 jump")
	s.shutdown()


# --- 7. 4 unguarded actions + has_pending_mercy() in InteractionService & GameSession (AC-TT-29 / AC-TT-32) ----------

func test_four_previously_unguarded_actions_and_mercy_blocks_interactions_ac_tt_29_32() -> void:
	var s := _session()
	# Spawn a living NPC at the player's location for interaction tests.
	var npc_id: String = s.builds.create_person(s.rng, {
		"realm_index": s.player.realm_index + 1,
		"stage": 0,
		"location_id": s.player.location_id,
		"is_beast": false,
	})
	var npc: Dictionary = s.db.get_record("people", npc_id)
	npc["attitude"] = 60
	npc["met_player"] = true

	# (a) Pending mercy blocks InteractionService.execute (timed & 0-time), list_verbs, GameSession.interact/greet/talk!
	s.pending_mercy = {"title": "Sinh tử chi chiến", "target_id": npc_id}
	assert_true(s.has_pending_mercy(), "precondition: pending mercy active")

	var r_exec_timed: Dictionary = s.interactions.execute(s, npc_id, "teach", {"lesson": "insight"})
	assert_false(bool(r_exec_timed.ok), "AC-TT-32: InteractionService.execute rejects timed verb while mercy waits")
	assert_eq(str(r_exec_timed.get("reason", "")), "event_waiting", "timed verb mercy refusal reason")

	var r_exec_free: Dictionary = s.interactions.execute(s, npc_id, "greet")
	assert_false(bool(r_exec_free.ok), "InteractionService.execute rejects 0-time verb while mercy waits")
	assert_eq(str(r_exec_free.get("reason", "")), "event_waiting", "0-time verb mercy refusal reason")

	var r_interact: Dictionary = s.interact(npc_id, "teach", {"lesson": "insight"})
	assert_false(bool(r_interact.ok), "GameSession.interact rejects while mercy waits")
	assert_eq(str(r_interact.get("reason", "")), "event_waiting", "interact mercy refusal reason")

	var r_greet: Dictionary = s.greet(npc_id)
	assert_false(bool(r_greet.ok), "GameSession.greet rejects while mercy waits")

	var r_talk: Dictionary = s.talk(npc_id, "Chào đạo hữu.")
	assert_false(bool(r_talk.ok), "GameSession.talk rejects while mercy waits")

	var menu: Array = s.interactions.list_verbs(s.player, s.sheet(), npc_id, s.season_index(), s.year, 0.0, false, s.knowledge, true)
	assert_false(menu.is_empty(), "list_verbs returns verbs")
	for v in menu:
		assert_true(bool(v.disabled), "list_verbs disables '%s' when mercy_waiting=true" % str(v.id))

	# Clear mercy -> uncover_history works while alive; then end life -> ALL 4 previously unguarded actions blocked!
	s.pending_mercy = {}
	assert_true(bool(s.uncover_history("hist_test_alive").ok), "uncover_history succeeds when alive")

	s._end_life("Old age test", "", "old_age")
	assert_true(s.life_over, "precondition: life_over == true")
	assert_false(bool(s.abode_sleep("w1").ok), "AC-TT-29: abode_sleep blocked when life_over")
	assert_false(bool(s.learn_diagram("line").ok), "AC-TT-29: learn_diagram blocked when life_over")
	assert_false(bool(s.tree_choose_start("hoa").ok), "AC-TT-29: tree_choose_start blocked when life_over")
	assert_false(bool(s.uncover_history("hist_test_dead").ok), "AC-TT-29: uncover_history blocked when life_over")

	# Also verify missing session (db == null / player == null) blocks all 4.
	var empty_s := GameSession.new(s.gd, s.llm, TestFixtures.tree())
	assert_false(bool(empty_s.abode_sleep("w1").ok), "abode_sleep blocked without active game")
	assert_false(bool(empty_s.learn_diagram("line").ok), "learn_diagram blocked without active game")
	assert_false(bool(empty_s.tree_choose_start("hoa").ok), "tree_choose_start blocked without active game")
	assert_false(bool(empty_s.uncover_history("hist_test_none").ok), "uncover_history blocked without active game")
	s.shutdown()


# --- 8. _gather_herbs uses RngUtils.keyed_rng & RngUtils.weighted_index (ADR-0002) ------------------------------------

func test_gather_herbs_uses_keyed_rng_and_weighted_index_deterministic_adr_0002() -> void:
	var gd_herbs: GameData = TestFixtures.mutable_game_data(
		{
			MapProduction.DATA_FILE: {
				"herb_ground": {
					"gather_chance": 1.0,
					"units_min": 3,
					"units_max": 3,
					"q_base": 0.8,
					"q_max": 0.75,
					"access_default": 0.0,
				},
			},
		},
		TestFixtures.small_game_data(false)
	)
	var s1 := _session(gd_herbs)
	var s2 := _session(gd_herbs)

	var place := {
		"id": "p_herb_probe",
		"density": 2.0,
		"region_id": str(s1.db.get_record("places", s1.player.location_id).get("region_id", "")),
		"herb_grounds": [
			{"herb": "ngung_khi_thao", "fit": 0.0},
			{"herb": "tu_duong_hoa", "fit": 2.0},
			{"herb": "linh_chi", "fit": 5.0},
		],
	}

	# Same seed + same rng state -> bit-identical gathered herbs (names & ages).
	s1.seed_value = 7777
	s2.seed_value = 7777
	s1.rng.seed = 12345
	s2.rng.seed = 12345
	var out1: Array = s1._gather_herbs(place)
	var out2: Array = s2._gather_herbs(place)
	assert_eq(out1.size(), 3, "gathered 3 units")
	assert_eq(out1, out2, "ADR-0002: identical seed & rng produces identical gathered herbs")
	# Zero-fit ground must never be picked by weighted_index.
	for line in out1:
		assert_false(str(line).contains("Ngưng Khí Thảo"), "0-fit herb ground never picked")

	# All-zero weights safely return [] without crashing.
	var zero_place := {
		"id": "p_herb_zero",
		"density": 1.0,
		"region_id": "",
		"herb_grounds": [{"herb": "ngung_khi_thao", "fit": 0.0}],
	}
	assert_eq(s1._gather_herbs(zero_place), [], "ADR-0002: all-zero fit weights return [] safely via weighted_index")

	# Different game_seed diverges on keyed herb-age rolls (proving seed_value is embedded in RngUtils.keyed_rng).
	var gd_herbs_loop: GameData = TestFixtures.mutable_game_data(
		{
			MapProduction.DATA_FILE: {
				"herb_ground": {
					"gather_chance": 1.0,
					"units_min": 4,
					"units_max": 4,
					"q_base": 0.7,
					"q_max": 0.7,
					"access_default": 0.0,
				},
			},
		},
		TestFixtures.small_game_data(false)
	)
	var ages_by_seed := {}
	for sv in [101, 202, 303, 404, 505, 606]:
		var sp := _session(gd_herbs_loop)
		sp.seed_value = sv
		sp.rng.seed = 9999   # pin session rng identically so ONLY keyed_rng(seed_value) differs!
		var lines: Array = sp._gather_herbs({"id": "p_herb_probe", "density": 2.0, "region_id": "", "herb_grounds": [{"herb": "ngung_khi_thao", "fit": 1.0}]})
		ages_by_seed[str(lines)] = true
		sp.shutdown()
	assert_true(ages_by_seed.size() >= 2, "ADR-0002: different game_seed values diverge on keyed herb-age stream")

	s1.shutdown()
	s2.shutdown()


# --- 9. SessionMultiRunner retreat entry guards, death sealing cancel & post-seclusion emergence ---

func test_retreat_entry_guards_sealing_death_cancel_and_emergence_threshold() -> void:
	var s := _session()
	var home_id: String = s.player.home_id

	# 1. Unsafe location (secret realm / wilderness) refused.
	var secret_id: String = s.db.add("places", {
		"name": "Bí Cảnh Thử", "type": "bi_canh", "kind": "secret_realm", "density": 2.0, "qi": {}, "links": []
	})
	s.player.location_id = secret_id
	s.season_time_used = 0.0
	var r_unsafe: Dictionary = _SessionMultiRunner.validate_retreat_entry(s)
	assert_false(bool(r_unsafe.get("ok", true)), "unsafe secret realm refuses retreat entry")
	assert_eq(str(r_unsafe.get("code", "")), "unsafe_location", "refusal code == unsafe_location")

	# 2. Insufficient focus time (<50% remaining yield) refused even at safe home.
	s.player.location_id = home_id
	s.season_time_used = 0.60
	var r_focus: Dictionary = _SessionMultiRunner.validate_retreat_entry(s)
	assert_false(bool(r_focus.get("ok", true)), "<50% focus share refuses retreat entry")
	assert_eq(str(r_focus.get("code", "")), "insufficient_focus_time", "refusal code == insufficient_focus_time")

	# 3. Bottleneck refused by default, allowed when allow_at_bottleneck == true.
	s.season_time_used = 0.0
	s.player.stage = s.gd.stage_count(s.player.realm_index) - 1
	s.player.level = int(Ladder.band(s.gd, s.player.realm_index)[1])
	s.player.tu_vi = Ladder.bar_cost(s.gd, s.player.realm_index)
	assert_true(CultivationRules.at_bottleneck(s.player, s.gd), "precondition: player at bottleneck")
	var r_bn: Dictionary = _SessionMultiRunner.validate_retreat_entry(s)
	assert_false(bool(r_bn.get("ok", true)), "bottleneck refuses closed-door retreat by default")
	assert_eq(str(r_bn.get("code", "")), "bottleneck", "refusal code == bottleneck")
	assert_true(bool(r_bn.get("bottleneck", false)), "bottleneck flag set on refusal")
	var r_bn_ok: Dictionary = _SessionMultiRunner.validate_retreat_entry(s, {"allow_at_bottleneck": true})
	assert_true(bool(r_bn_ok.get("ok", false)), "allow_at_bottleneck=true permits herb retreat at bottleneck")

	# 4. heart_demon_wake_threshold reads default (40.0) and data-driven override cleanly.
	assert_near(_SessionMultiRunner.heart_demon_wake_threshold(null), 40.0, 1e-6, "null gd uses 40.0 default")
	var gd_hd: GameData = TestFixtures.mutable_game_data(
		{"session_actions": {"closed_door": {"heart_demon_wake_threshold": 55.0}}},
		TestFixtures.small_game_data(false)
	)
	assert_near(_SessionMultiRunner.heart_demon_wake_threshold(gd_hd), 55.0, 1e-6, "reads configured heart_demon_wake_threshold")

	# 5. Post-seclusion emergence threshold guard (< min_seasons skips; blocked by pending_event; fires & latches >= min_seasons).
	var min_s: int = _SessionMultiRunner.post_seclusion_emergence_min_seasons(s.gd)
	var lines_short: Array = []
	var em_short: Dictionary = _SessionMultiRunner.maybe_trigger_post_seclusion_emergence(s, min_s - 1, lines_short)
	assert_true(em_short.is_empty(), "elapsed < min_seasons does not trigger emergence")
	assert_true(lines_short.is_empty(), "no lines emitted below threshold")

	s.pending_event = {"id": "ev_block", "choices": []}
	var em_blocked: Dictionary = _SessionMultiRunner.maybe_trigger_post_seclusion_emergence(s, min_s, [])
	assert_true(em_blocked.is_empty(), "pending_event blocks post-seclusion emergence")
	s.pending_event = {}

	s._multi_run = {"kind": "closed_door", "emergence_fired": false}
	var lines_ok: Array = []
	var em_ok: Dictionary = _SessionMultiRunner.maybe_trigger_post_seclusion_emergence(s, min_s, lines_ok)
	assert_false(em_ok.is_empty(), "elapsed >= min_seasons invokes post-seclusion emergence")
	if bool(em_ok.get("fired", false)) or bool(em_ok.get("queued", false)):
		assert_true(bool(s._multi_run.get("emergence_fired", false)), "emergence_fired latched after delivery")
		s.pending_event = {}
		assert_true(
			_SessionMultiRunner.maybe_trigger_post_seclusion_emergence(s, min_s, []).is_empty(),
			"latched emergence_fired prevents duplicate emergence trigger"
		)

	# 6. cancel_sealing_job_on_death restores reserved ink & reserved items, clears sealing_job and _multi_run.
	var res_item_id: String = s.db.add("items", {
		"kind": "material", "template": "kim_sa", "name": "Kim Sa", "owner_id": s.player.id,
		"qty": 1, "reserved": true,
	})
	var lt_before: int = s.player.linh_thach
	s.player.sealing_job = {
		"tier": 2,
		"sealed_art_id": "iron-spark",
		"seasons_remaining": 2,
		"reserved_ink": 250,
		"reserved_items": [res_item_id],
	}
	s._multi_run = {"kind": "seal_phu_bao", "planned_seasons": 2}
	s.sync_player()
	var p_rec: Dictionary = s.db.get_record("people", s.player.id)
	var ev_before: int = s._events.size()
	_SessionMultiRunner.cancel_sealing_job_on_death(s, p_rec)
	assert_true(s.player.sealing_job == null, "player.sealing_job cleared on death")
	assert_true(p_rec.get("sealing_job") == null, "WorldDB people record sealing_job cleared on death")
	assert_true(s._multi_run.is_empty(), "transient _multi_run cleared on death")
	assert_eq(s.player.linh_thach, lt_before + 250, "reserved ink (250 LT) restored on death")
	assert_false(bool(s.db.peek_record("items", res_item_id).get("reserved", true)), "reserved sealing material unflagged on death")
	var emitted_cancel: bool = false
	for ev in s._events.slice(ev_before):
		if (
			str(ev.get("kind", "")) == "sealing_cancelled"
			and str(ev.get("reason", "")) == "death"
			and int(ev.get("restored_ink", 0)) == 250
			and Array(ev.get("restored_items", [])).has(res_item_id)
		):
			emitted_cancel = true
	assert_true(emitted_cancel, "sealing_cancelled event emitted with reason='death', restored_ink=250, and restored_items")
	s.shutdown()
