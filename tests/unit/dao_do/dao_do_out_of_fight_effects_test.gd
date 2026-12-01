extends DaoTestSuite
## Milestone 2 Guidance & Đạo Đồ Story 006 (m2-gd-006):
## Verifies the 4 remaining out-of-fight / hybrid Đạo Đồ tree Effects (#6496 Spirit Garden,
## #8995 Sun That Never Sets, #2978 Alchemist's Heart, #3839 Earth Vein Tap) plus #2893 Burning Lifespan
## (AC-EF-39) FightResult.life_costs host hook, single C++17 combat engine behavior, JSON validation,
## and BuildGenerator.allocate() determinism & budget (<= 5 ms at 120 pts, <= 50 ms at 566 pts).

const SPIRIT_GARDEN := 6496
const SUN_NEVER_SETS := 8995
const ALCHEMISTS_HEART := 2978
const EARTH_VEIN_TAP := 3839
const BURNING_LIFESPAN := 2893

static var _gd_light: GameData
static var _base_saves: Dictionary = {}


static func _light_gd() -> GameData:
	if _gd_light == null:
		_gd_light = GameData.load_from("res://assets/data")
		_gd_light.world_gen().people.world_cultivators = 12
		_gd_light.world_gen().people.world_cultivators_min = 0
		var rk: Dictionary = _gd_light.file("combat_rankings")
		rk["enabled"] = false
	return _gd_light


func _session(seed_v: int = 6006, origin: String = "tan_tu") -> GameSession:
	var gd := _light_gd()
	var key: String = "%d:%s" % [seed_v, origin]
	if not _base_saves.has(key):
		var llm0 := LlmService.new(gd)
		llm0.enabled = false
		var s0 := GameSession.new(gd, llm0, TestFixtures.tree())
		s0.ratings_background = false
		s0.new_game(seed_v, {"mode": "roll", "name": "Đạo Đồ Test", "gender": "male", "origin": origin})
		s0.pending_event = {}
		_base_saves[key] = JSON.stringify(s0.to_dict(), "", false, true)
		s0.shutdown()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var lr: Dictionary = s.load_dict(JSON.parse_string(str(_base_saves[key])))
	assert_true(bool(lr.ok), "cached session load succeeds")
	s.pending_event = {}
	return s


func _clear_herbs(s: GameSession) -> void:
	for it in s.db.items_of(s.player.id):
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))


func _dummy_profile(realm: int = 1, m_val: float = 1.0,
		arts_list: Array = [], effs: Array = [], ctrs: Dictionary = {},
		ward_pts_v: float = 0.0, block_v: float = 0.0, states_dict: Dictionary = {},
		pill_dict: Dictionary = {}) -> FighterProfile:
	var p := FighterProfile.new()
	p.id = "dummy"
	p.realm = realm
	p.m = m_val
	p.ward_pts = ward_pts_v
	p.block = block_v
	for a in arts_list:
		p.arts.append(a)
	for e in effs:
		p.effects.append(e)
	p.counter_def = ctrs.duplicate(true)
	p.states = states_dict.duplicate(true)
	p.pill = pill_dict.duplicate(true)
	return p


func _compile_effect_records(gd: GameData, k: CombatConstants, eff_name: String) -> Dictionary:
	var lib: Dictionary = gd.file("combat_effects").effects
	var ed: Dictionary = lib[eff_name]
	var ctr_names := {}
	var cdefs := {}
	for raw_c in ed.get("counters", []):
		var cid: String = str(raw_c.get("id", ""))
		ctr_names[cid] = true
		cdefs[cid] = (raw_c as Dictionary).duplicate(true)
	var compiled: Array[EffectDef] = []
	for raw_r in ed.get("records", []):
		var rec: Dictionary = (raw_r as Dictionary).duplicate(true)
		rec.erase("fixed")
		var ec := EffectCompiler.new(k)
		var def: EffectDef = ec.compile(rec, "Đạo Đồ %s" % eff_name, ctr_names)
		assert_true(def != null and ec.errors.is_empty(), "%s compiles cleanly: %s" % [eff_name, str(ec.errors)])
		compiled.append(def)
	return {"records": compiled, "counters": cdefs}


# ==============================================================================
# AC-1: Spirit Garden (#6496) — herb ripening -1 season + Advisor/retreat + beast slot cap
# ==============================================================================

func test_ac1_spirit_garden_herb_ripening_advisor_and_no_retransplant_exploit() -> void:
	var s_sg := _session(6006, "tan_tu")
	s_sg.player.tree_nodes.append(SPIRIT_GARDEN)
	_clear_herbs(s_sg)
	s_sg.player.location_id = s_sg.player.home_id
	s_sg.player.linh_thach = 500
	var home: Dictionary = s_sg.db.get_record("places", s_sg.player.home_id)
	home["density"] = 1.0
	s_sg.sync_player()

	var sh_sg: StatSheet = s_sg.sheet()
	var spy: int = maxi(1, int(s_sg.gd.cultivation_rules().seasons_per_year))
	var herb_id: String = "hoang_tinh_sam"
	var p_sg: Dictionary = s_sg.field.plant_seed(s_sg.player, sh_sg, herb_id)
	assert_true(bool(p_sg.ok), "SG planted: %s" % str(p_sg.get("message", "")))

	var it_sg: Dictionary = s_sg.db.get_record("items", str(p_sg.item_id))
	var mult_sg: float = CharacterRules.herb_growth(s_sg.player, s_sg.gd, sh_sg).total
	var fg: float = float(HerbFit.fit(s_sg.gd, s_sg.gd.herb(herb_id), home).growth)
	var eff_sg: float = mult_sg * fg
	var one_season_sg: float = eff_sg / float(spy)
	var target_age: float = 10.0

	# years_until reflects exactly 1 season (1.0 / spy years) faster ripening before first grow
	var yu_uncredited: float = s_sg.field.years_until(s_sg.player, sh_sg, it_sg, target_age)
	assert_near(yu_uncredited, target_age / eff_sg - 1.0 / float(spy), 1e-6,
		"Spirit Garden reduces years_until by exactly 1 season (on top of node's herb_growth_pct)")

	# First grow(1): SG herb ages by 2 seasons (1 + 1 bonus) while latching spirit_garden_applied
	s_sg.field.grow(s_sg.player, sh_sg, 1)
	var age_sg_1: float = float(s_sg.db.get_record("items", str(p_sg.item_id)).age)
	assert_true(one_season_sg > 0.0, "positive growth rate")
	assert_near(age_sg_1, one_season_sg * 2.0, 1e-6, "Spirit Garden grants 1 extra season of growth once on first cycle")
	assert_true(bool(s_sg.db.get_record("items", str(p_sg.item_id)).get("spirit_garden_applied", false)), "spirit_garden_applied latched")

	# Harvest & re-transplant exploit guard: re-planting the same herb must NOT re-grant the +1 season bonus
	var hv: Dictionary = s_sg.field.harvest(s_sg.player, int(p_sg.plot))
	assert_true(bool(hv.ok), "harvest succeeds")
	var tp: Dictionary = s_sg.field.transplant(s_sg.player, sh_sg, str(p_sg.item_id))
	assert_true(bool(tp.ok), "transplant succeeds")
	s_sg.field.grow(s_sg.player, sh_sg, 1)
	var age_sg_2: float = float(s_sg.db.get_record("items", str(p_sg.item_id)).age)
	assert_near(age_sg_2 - age_sg_1, one_season_sg, 1e-6, "re-transplanting does not re-trigger Spirit Garden bonus")

	# Advisor.plant_plan() and GameSession.preview_retreat_until_ripe() reflect exact 1-season speedup
	var recipe_id: String = ""
	var chosen_herb: String = ""
	for r in s_sg.gd.recipes():
		var rid: String = str(r.get("id", ""))
		var ings: Array = Array(r.get("ingredients", []))
		if ings.size() == 1 and str(ings[0].get("kind", "herb")) == "herb":
			var hid: String = str(ings[0].get("herb", ""))
			var hdef: Dictionary = s_sg.gd.herb(hid)
			if not hdef.is_empty() and ItemFactory.is_basic_herb(hdef):
				recipe_id = rid
				chosen_herb = hid
				break
	if recipe_id != "":
		_clear_herbs(s_sg)
		if not s_sg.player.known_recipes.has(recipe_id):
			s_sg.player.known_recipes.append(recipe_id)
		s_sg.sync_player()
		var r_pl: Dictionary = s_sg.field.plant_seed(s_sg.player, s_sg.sheet(), chosen_herb)
		assert_true(bool(r_pl.ok), "planted %s for recipe %s" % [chosen_herb, recipe_id])
		var planted_it: Dictionary = s_sg.db.get_record("items", str(r_pl.item_id))
		# Uncredited (Spirit Garden 1-season credit pending)
		planted_it["spirit_garden_applied"] = false
		var plan_sg: Dictionary = Advisor.plant_plan(s_sg, recipe_id)
		var prev_sg: Dictionary = s_sg.preview_retreat_until_ripe(recipe_id)
		# Same herb, same growth rate, already credited (baseline without the -1 season credit)
		planted_it["spirit_garden_applied"] = true
		var plan_no_credit: Dictionary = Advisor.plant_plan(s_sg, recipe_id)
		var prev_no_credit: Dictionary = s_sg.preview_retreat_until_ripe(recipe_id)
		if bool(plan_no_credit.get("ok", false)) and bool(plan_sg.get("ok", false)) and int(plan_no_credit.get("seasons_needed", 0)) >= 2:
			assert_eq(int(plan_sg.get("seasons_needed", 0)), int(plan_no_credit.get("seasons_needed", 0)) - 1,
				"Advisor.plant_plan reflects exact 1-season Spirit Garden speedup")
		if bool(prev_no_credit.get("ok", false)) and bool(prev_sg.get("ok", false)) and int(prev_no_credit.get("seasons", 0)) >= 2:
			assert_eq(int(prev_sg.get("seasons", 0)), int(prev_no_credit.get("seasons", 0)) - 1,
				"preview_retreat_until_ripe reflects exact 1-season Spirit Garden speedup")
	s_sg.shutdown()


func test_ac1_spirit_garden_beast_slots_cap_preserves_existing_beasts() -> void:
	var s := _session(6006, "tan_tu")
	s.player.thien_phu["than_hon"] = 120
	if not s.player.capabilities.has(16):
		s.player.capabilities.append(16)
	s.sync_player()

	var cap_before: int = s.beasts.beast_slots_total(s.player, s.sheet(), s.tree)
	assert_true(cap_before >= 3, "baseline beast slots >= 3 with high than_hon + cap16 (got %d)" % cap_before)

	# Own 2 Spirit Beasts BEFORE opening Spirit Garden
	var b1: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 3, "is_beast": true, "location_id": s.player.location_id})
	var b2: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 3, "is_beast": true, "location_id": s.player.location_id})
	var b3: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 3, "is_beast": true, "location_id": s.player.location_id})
	assert_true(bool(s.beasts.tame(s.player, b1).ok), "tamed beast 1")
	assert_true(bool(s.beasts.tame(s.player, b2).ok), "tamed beast 2")
	assert_eq(s.beasts.owned(s.player).size(), 2, "owns 2 beasts before Spirit Garden")

	# Take Spirit Garden (#6496): cap clamps to 1, existing 2 beasts stay owned, new tame/hatch refused
	s.player.tree_nodes.append(SPIRIT_GARDEN)
	s.sync_player()
	var sh: StatSheet = s.sheet()
	assert_eq(s.beasts.beast_slots_total(s.player, sh, s.tree), 1, "Spirit Garden clamps beast_slots_total to 1")
	assert_eq(s.beasts.owned(s.player).size(), 2, "existing 2 Spirit Beasts are NOT deleted")
	assert_true(s.player.beasts.has(b1) and s.player.beasts.has(b2), "both original beasts stay on player")

	var tr: Dictionary = s.beasts.try_tame(s.player, sh, s.rng, b3, {"tree": s.tree, "roll_override": 0.0})
	assert_false(bool(tr.ok), "cannot tame 3rd beast under Spirit Garden")
	assert_eq(str(tr.reason), "slots_full", "try_tame fails with slots_full")

	var egg: Dictionary = s.items.beast_egg("linh_dieu", 1)
	egg["owner_id"] = s.player.id
	var egg_id: String = s.db.add("items", egg)
	var hr: Dictionary = s.beasts.hatch_beast(s.player, sh, egg_id, {"tree": s.tree})
	assert_false(bool(hr.ok), "cannot hatch beast egg under Spirit Garden")
	assert_eq(str(hr.reason), "slots_full", "hatch_beast fails with slots_full")
	assert_eq(s.beasts.owned(s.player).size(), 2, "owned count still 2 after refused acquisitions")
	s.shutdown()


# ==============================================================================
# AC-1: Sun That Never Sets (#8995) — dao_tam +1/cultivating season (cap +10/realm),
#       SAVE_VERSION=3 round-trip, breakthrough reset, stealth=0, Cap #20 suppressed,
#       tam_ma_resist_pct -30% once in StatSheet
# ==============================================================================

func test_ac1_sun_that_never_sets_dao_tam_cap_save_load_and_breakthrough_reset() -> void:
	var s := _session(6006, "tan_tu")
	s.player.tree_nodes.append(SUN_NEVER_SETS)
	s.player.thien_phu["dao_tam"] = 40
	s.player.sun_dao_tam_realm_gained = 0
	s.player.realm_index = 0
	s.player.stage = 0
	s.player.tu_vi = 0.0
	s.player.age = 16.0
	s.player.linh_thach = 500
	s.sync_player()

	# Non-cultivating seasons do NOT grant dao_tam
	s._pass_season("explore")
	s._pass_season("travel")
	assert_eq(int(s.player.thien_phu.get("dao_tam", 0)), 40, "non-cultivating seasons grant 0 dao_tam")
	assert_eq(s.player.sun_dao_tam_realm_gained, 0, "counter stays 0 after non-cultivating seasons")

	# 6 cultivating seasons grant +6 dao_tam
	for i in 6:
		s._pass_season("cultivate")
	assert_eq(int(s.player.thien_phu.get("dao_tam", 0)), 46, "6 cultivating seasons -> +6 dao_tam")
	assert_eq(s.player.sun_dao_tam_realm_gained, 6, "per-realm counter is 6")

	# Save / load round-trip under SAVE_VERSION = 3 preserves exact per-realm counter
	var saved: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	assert_eq(int(saved.get("version", 0)), GameSession.SAVE_VERSION, "version stays SAVE_VERSION = 3")
	assert_eq(GameSession.SAVE_VERSION, 3, "SAVE_VERSION == 3")
	var llm2 := LlmService.new(_light_gd())
	llm2.enabled = false
	var s2 := GameSession.new(_light_gd(), llm2, TestFixtures.tree())
	s2.ratings_background = false
	var lr: Dictionary = s2.load_dict(saved)
	assert_true(bool(lr.ok), "round-trip load succeeds: %s" % str(lr.get("errors", [])))
	assert_eq(s2.player.sun_dao_tam_realm_gained, 6, "sun_dao_tam_realm_gained preserved across save/load")
	assert_eq(int(s2.player.thien_phu.get("dao_tam", 0)), 46, "dao_tam preserved across save/load")

	# 6 more cultivating seasons (12 total in realm 0) cap at +10
	for i in 6:
		s2._pass_season("cultivate")
	assert_eq(int(s2.player.thien_phu.get("dao_tam", 0)), 50, "12 cultivating seasons capped at +10 dao_tam in one realm")
	assert_eq(s2.player.sun_dao_tam_realm_gained, 10, "per-realm counter capped at 10")

	# Great breakthrough resets per-realm counter to 0, enabling +10 again in the next realm
	CultivationRules.enter_next_realm(s2.player, s2.gd)
	assert_eq(s2.player.realm_index, 1, "entered realm 1")
	assert_eq(s2.player.sun_dao_tam_realm_gained, 0, "great breakthrough resets sun_dao_tam_realm_gained to 0")
	s2._pass_season("cultivate")
	assert_eq(int(s2.player.thien_phu.get("dao_tam", 0)), 51, "cultivating in new realm grants +1 dao_tam again")
	assert_eq(s2.player.sun_dao_tam_realm_gained, 1, "new realm counter increments to 1")
	s.shutdown()
	s2.shutdown()


func test_ac1_sun_that_never_sets_closings_stealth_cap20_and_tam_ma_resist() -> void:
	var s := _session(6006, "tan_tu")
	s.player.linh_can.variants["am"] = 80.0
	if not s.player.capabilities.has(DaoDoTree.CAP_CONCEALED_BREATH):
		s.player.capabilities.append(DaoDoTree.CAP_CONCEALED_BREATH)
	var an_than: Dictionary = s.items.talisman("an_than", 1)
	an_than["owner_id"] = s.player.id
	s.db.add("items", an_than)
	s.sync_player()

	# Baseline without Sun That Never Sets: Cap #20 not suppressed
	var sh_before: StatSheet = s.sheet()
	assert_false(DaoDoTree.is_capability_suppressed(s.player, s.gd, DaoDoTree.CAP_CONCEALED_BREATH, sh_before, s.tree),
		"Cap #20 not suppressed without Sun That Never Sets")
	assert_true(DaoDoTree.can_capability_act(s.player, s.gd, DaoDoTree.CAP_CONCEALED_BREATH, sh_before, s.tree),
		"Cap #20 can act without Sun That Never Sets")

	# Add Sun That Never Sets (#8995)
	s.player.tree_nodes.append(SUN_NEVER_SETS)
	s.sync_player()
	var sh: StatSheet = s.sheet()

	# Closing 1: stealth resolves to 0.0 (even with positive stealth lines injected)
	sh.add_mod("Ẩn Thân Phù", "stealth", 45.0, "talisman")
	assert_eq(sh.total("stealth"), 0.0, "stealth resolves to 0 under Sun That Never Sets")
	assert_eq(sh.explain("stealth").total, 0.0, "stealth breakdown resolves to 0")
	var chk_hide: Breakdown = s.resolver.stat_check_chance(s.player, sh, "than_hon", 50.0, true, "hide")
	assert_false(str(chk_hide.lines).contains("Stealth"), "hide check gets 0 stealth bonus under Sun That Never Sets")

	# Closing 2: Capability #20 (Concealed Breath) suppressed and cannot act
	assert_true(DaoDoTree.is_capability_suppressed(s.player, s.gd, DaoDoTree.CAP_CONCEALED_BREATH, sh, s.tree),
		"Cap #20 suppressed under Sun That Never Sets")
	assert_false(DaoDoTree.can_capability_act(s.player, s.gd, DaoDoTree.CAP_CONCEALED_BREATH, sh, s.tree),
		"Cap #20 cannot act under Sun That Never Sets")
	assert_true(DaoDoTree.suppressed_capabilities(s.player, s.gd, sh, s.tree).has(DaoDoTree.CAP_CONCEALED_BREATH),
		"Cap #20 listed in suppressed_capabilities")

	# Closing 3: tam_ma_resist_pct -30% applied strictly ONCE in StatSheet
	var src_name: String = "Đạo Đồ: %s" % str(s.tree.node(SUN_NEVER_SETS).effect)
	var tm_sources: Array = sh.sources("tam_ma_resist_pct").filter(func(m): return str(m.source) == src_name)
	assert_eq(tm_sources.size(), 1, "tam_ma_resist_pct closing applied strictly once via StatSheet")
	assert_near(float(tm_sources[0].value), -30.0, 1e-6, "tam_ma_resist_pct closing is -30%")
	s.shutdown()


# ==============================================================================
# AC-2: Alchemist's Heart (#2978) — 0.5x dan_doc decay + first combat pill doubled
# ==============================================================================

func test_ac2_alchemists_heart_dan_doc_decay_and_first_pill_doubled() -> void:
	var s_base := _session(6006, "tan_tu")
	var s_ah := _session(6006, "tan_tu")
	s_ah.player.tree_nodes.append(ALCHEMISTS_HEART)
	for s in [s_base, s_ah]:
		s.player.dan_doc = 40.0
		s.sync_player()

	var dec_base: float = CharacterRules.dan_doc_decay(s_base.player, s_base.gd, s_base.sheet()).total
	var dec_ah: float = CharacterRules.dan_doc_decay(s_ah.player, s_ah.gd, s_ah.sheet()).total
	assert_true(dec_base > 0.0, "base dan_doc decay positive")
	assert_near(dec_ah, dec_base * 0.5, 1e-6, "Alchemist's Heart halves dan_doc seasonal decay rate")

	s_base._pass_season("explore")
	s_ah._pass_season("explore")
	var lost_base: float = 40.0 - s_base.player.dan_doc
	var lost_ah: float = 40.0 - s_ah.player.dan_doc
	assert_near(lost_ah, lost_base * 0.5, 1e-4, "GameSession seasonal dan_doc decay halved with Alchemist's Heart")

	# Combat hook: first burn_pill doubled via single C++17 engine
	assert_true(FightProbeAdapter.is_available(), "FightProbeAdapter available for combat Effect verification")
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var ah: Dictionary = _compile_effect_records(gd, k, "Alchemist's Heart")
	var a_prof := _dummy_profile(1, 1.0, [], ah.records, ah.counters, 0.0, 0.0, {}, {"element": "fire", "grade": 2})
	var b_prof := _dummy_profile(1, 1.0)
	var probe := FightProbeAdapter.create(a_prof, b_prof, k, 7, Fight.Order.FIXED)
	assert_true(probe != null and probe.is_valid(), "probe created")
	probe.run_actions(FightProbeAdapter.SIDE_A, [{"burn_pill": {}}])
	assert_near(probe.count_debuffs(FightProbeAdapter.SIDE_B, "fire"), 16.0, 1e-6,
		"Alchemist's Heart doubles first grade-2 Fire pill from 8 to 16 stacks")
	assert_true(bool(probe.get_side_field(FightProbeAdapter.SIDE_A, "pill_doubled")), "pill_doubled latched once per fight")
	s_base.shutdown()
	s_ah.shutdown()


# ==============================================================================
# AC-2: Earth Vein Tap (#3839) — live standing formation (+50% regen) vs ambush (0 regen)
# ==============================================================================

func test_ac2_earth_vein_tap_standing_formation_vs_ambush_and_dynamic_break() -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var evt: Dictionary = _compile_effect_records(gd, k, "Earth Vein Tap")

	# 1) Laid combat formation (formation_standing = true) -> field_up = 1, regen = +0.0175, no_regen = 0
	var a_stand := _dummy_profile(1, 1.0, [], evt.records, evt.counters)
	a_stand.formation_standing = true
	var b_dummy := _dummy_profile(1, 1.0)
	var p_stand := FightProbeAdapter.create(a_stand, b_dummy, k, 7, Fight.Order.FIXED)
	assert_true(p_stand != null and p_stand.is_valid(), "standing probe valid")
	assert_near(p_stand.reading(FightProbeAdapter.SIDE_A, "field_up"), 1.0, 1e-6, "standing formation sets own.field_up == 1")
	assert_near(p_stand.m(FightProbeAdapter.SIDE_A, "regen"), 0.0175, 1e-6, "Earth Vein Tap grants +0.0175 (+50% regen)")
	assert_near(p_stand.m(FightProbeAdapter.SIDE_A, "no_regen"), 0.0, 1e-6, "no_regen inactive while formation stands")

	# 2) Ambush / no formation standing (formation_standing = false) -> field_up = 0, regen = 0, no_regen = 1
	var a_amb := _dummy_profile(1, 1.0, [], evt.records, evt.counters)
	a_amb.formation_standing = false
	var p_amb := FightProbeAdapter.create(a_amb, b_dummy, k, 7, Fight.Order.FIXED)
	assert_near(p_amb.reading(FightProbeAdapter.SIDE_A, "field_up"), 0.0, 1e-6, "no formation -> own.field_up == 0")
	assert_near(p_amb.m(FightProbeAdapter.SIDE_A, "regen"), 0.0, 1e-6, "regen bonus inactive without formation")
	assert_true(p_amb.m(FightProbeAdapter.SIDE_A, "no_regen") >= 1.0, "no_regen active when no formation stands")

	# 3) Dynamic field stance activation & mid-fight break immediately toggles regen <-> 0
	var states_dict := {
		"vein_field": {"tags": ["field"], "mods": {}, "dur": 3.0},
	}
	var a_dyn := _dummy_profile(1, 1.0, [], evt.records, evt.counters, 0.0, 0.0, states_dict)
	var p_dyn := FightProbeAdapter.create(a_dyn, b_dummy, k, 7, Fight.Order.FIXED)
	var qm: float = float(p_dyn.get_side_field(FightProbeAdapter.SIDE_A, "qi_max"))
	p_dyn.set_side_field(FightProbeAdapter.SIDE_A, "qi", 0.5 * qm)
	var qi0: float = float(p_dyn.get_side_field(FightProbeAdapter.SIDE_A, "qi"))
	p_dyn.pulse(FightProbeAdapter.SIDE_A)
	assert_near(float(p_dyn.get_side_field(FightProbeAdapter.SIDE_A, "qi")), qi0, 1e-6, "0 qi regen before field stands")

	p_dyn.run_actions(FightProbeAdapter.SIDE_A, [{"state": {"set": "vein_field", "dur": 3.0}}])
	var qi1: float = float(p_dyn.get_side_field(FightProbeAdapter.SIDE_A, "qi"))
	p_dyn.pulse(FightProbeAdapter.SIDE_A)
	var kk: float = k.regen_k
	var expected_gain: float = (k.regen_base + kk * log(1.0 + 0.0175 / kk)) * qm
	assert_near(float(p_dyn.get_side_field(FightProbeAdapter.SIDE_A, "qi")) - qi1, expected_gain, 1e-6,
		"standing field stance grants exact curved +0.0175 regen matching Python within 1e-6")

	p_dyn.run_actions(FightProbeAdapter.SIDE_A, [{"state": {"clear": "vein_field"}}])
	var qi2: float = float(p_dyn.get_side_field(FightProbeAdapter.SIDE_A, "qi"))
	p_dyn.pulse(FightProbeAdapter.SIDE_A)
	assert_near(float(p_dyn.get_side_field(FightProbeAdapter.SIDE_A, "qi")), qi2, 1e-6,
		"broken field immediately switches back to 0 qi regen")

	# 4) Diagrams.compile_for_info sets formation_standing = true on FORESEEN and false on AMBUSH
	var s := _session(6006, "tan_tu")
	s.player.tree_nodes.append(EARTH_VEIN_TAP)
	s.player.linh_thach = 500
	s.sync_player()
	assert_false(s.player.known_diagrams.is_empty(), "starter diagram taught on new_game")
	var errs: Array = []
	var sh: StatSheet = s.sheet()
	var prof_f: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, sh, [], errs)
	var df_info: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, prof_f, sh, FightRequest.Situation.FORESEEN, -1)
	var prof_a: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, sh, [], errs)
	var da_info: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, prof_a, sh, FightRequest.Situation.AMBUSH, -1)
	assert_true(bool(df_info.get("applied", false)), "FORESEEN applies starter combat formation")
	assert_true(bool(df_info.get("laid", false)), "FORESEEN lays combat formation")
	assert_true(prof_f.formation_standing, "FORESEEN sets formation_standing = true")
	assert_false(bool(da_info.get("laid", false)), "AMBUSH does not lay combat formation")
	assert_false(prof_a.formation_standing, "AMBUSH sets formation_standing = false")
	s.shutdown()


# ==============================================================================
# AC-3: Burning Lifespan (#2893, AC-EF-39) FightResult.life_costs on win & loss,
#       no Character.age mutation inside Fight, caller applies + StateSnapshot age_burn
# ==============================================================================

func test_ac3_burning_lifespan_life_costs_win_loss_clean_and_caller_hook() -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var bl: Dictionary = _compile_effect_records(gd, k, "Burning Lifespan")
	var l_base_r1: float = float(gd.realms()[1].lifespan)
	assert_near(l_base_r1, 200.0, 1e-6, "realm 1 (Trúc Cơ) base lifespan from cultivation_realms.json is 200")

	var finisher := ArtDef.new()
	finisher.id = &"finisher"
	finisher.c = 4.0
	finisher.cost = 0.01
	finisher.cd = 1.5
	finisher.element = &"fire"
	finisher.dtype = &"elem"

	var poke := ArtDef.new()
	poke.id = &"poke"
	poke.c = 0.3
	poke.cost = 0.01
	poke.cd = 1.0
	poke.element = &"metal"
	poke.dtype = &"phys"

	# 1) Winning fight where A drops <= 30% HP -> life_costs.A == 4.0
	var a_win := _dummy_profile(1, 1.0, [finisher], bl.records, bl.counters, 0.0, 0.0)
	var b_lose := _dummy_profile(1, 0.4, [poke], [], {}, 0.0, 0.0)
	var svc := CombatService.new(k)
	var req_win := FightRequest.new()
	req_win.a = a_win
	req_win.b = b_lose
	req_win.fight_seed = 7
	req_win.start_health_share = 0.25
	var res_win: FightResult = svc.resolve(req_win)
	assert_true(res_win != null, "win fight resolved")
	assert_eq(res_win.win_code(), "A", "Side A wins")
	assert_near(float(res_win.life_costs.get("A", 0.0)), 0.02 * l_base_r1, 1e-6, "win reports 0.02 * L_base = 4.0 years")
	assert_near(float(res_win.life_costs.get("B", 0.0)), 0.0, 1e-6, "Side B burned 0 years")

	# 2) Losing fight where A drops <= 30% HP -> life_costs.A == 4.0
	var a_lose := _dummy_profile(1, 0.2, [poke], bl.records, bl.counters, 0.0, 0.0)
	var b_win := _dummy_profile(1, 2.0, [finisher], [], {}, 0.0, 0.0)
	var req_loss := FightRequest.new()
	req_loss.a = a_lose
	req_loss.b = b_win
	req_loss.fight_seed = 7
	var res_loss: FightResult = svc.resolve(req_loss)
	assert_true(res_loss != null, "loss fight resolved")
	assert_eq(res_loss.win_code(), "B", "Side A loses")
	assert_near(float(res_loss.life_costs.get("A", 0.0)), 0.02 * l_base_r1, 1e-6, "loss also reports 0.02 * L_base = 4.0 years")

	# 3) Clean win where A never drops <= 30% HP -> life_costs.A == 0.0
	var a_clean := _dummy_profile(1, 3.0, [finisher], bl.records, bl.counters, 500.0, 50.0)
	var b_frag := _dummy_profile(1, 0.2, [poke], [], {}, 0.0, 0.0)
	var req_clean := FightRequest.new()
	req_clean.a = a_clean
	req_clean.b = b_frag
	req_clean.fight_seed = 7
	var res_clean: FightResult = svc.resolve(req_clean)
	assert_eq(res_clean.win_code(), "A", "Side A wins cleanly")
	assert_near(float(res_clean.life_costs.get("A", 0.0)), 0.0, 1e-6, "no trigger -> 0.0 years burned")

	# 4) Headless Fight does NOT mutate Character.age; CombatService.apply_life_costs + StateSnapshot emits age_burn
	var s := _session(6006, "tan_tu")
	s.player.realm_index = 1
	s.player.age = 30.0
	s.sync_player()
	var snap_before: Dictionary = StateSnapshot.take(s)
	assert_near(s.player.age, 30.0, 1e-6, "headless Fight never mutates Character.age")
	var applied: float = CombatService.apply_life_costs(s.player, res_win, "A")
	assert_near(applied, 4.0, 1e-6, "apply_life_costs returns 4.0")
	assert_near(s.player.age, 34.0, 1e-6, "caller applies 4.0 burned years to Character.age")
	s.sync_player()
	var snap_after: Dictionary = StateSnapshot.take(s)
	var diff_rows: Array = StateSnapshot.diff(snap_before, snap_after, s.gd)
	var age_burns: Array = diff_rows.filter(func(r): return str(r.get("key", "")) == "age_burn")
	assert_eq(age_burns.size(), 1, "StateSnapshot.diff surfaces age_burn")
	assert_near(float(age_burns[0].get("delta", 0.0)), 4.0, 1e-4, "age_burn delta is +4.0 years")

	# 5) End-to-end EventResolver.fight_check() applies Burning Lifespan life_costs to Character.age on loss
	var s_ev := _session(6006, "tan_tu")
	s_ev.player.realm_index = 1
	s_ev.player.stage = 0
	s_ev.player.age = 30.0
	s_ev.player.tree_nodes.append(BURNING_LIFESPAN)
	s_ev.sync_player()
	var foe_id: String = s_ev.builds.create_person(s_ev.rng, {
		"realm_index": 2,
		"stage": 6,
		"archetype": "kiem_tu",
		"location_id": s_ev.player.location_id,
	})
	var foe: Character = Character.from_dict(s_ev.db.get_record("people", foe_id))
	var age_pre: float = s_ev.player.age
	var fc: Dictionary = s_ev.resolver.fight_check(s_ev.player, s_ev.sheet(), foe, s_ev.rng, FightRequest.Situation.FORESEEN)
	assert_true(bool(fc.get("ran", false)), "EventResolver.fight_check ran")
	assert_near(float(fc.get("life_cost_a", 0.0)), 0.02 * l_base_r1, 1e-6, "fight_check reports 4.0 burned years for Burning Lifespan holder")
	assert_near(s_ev.player.age - age_pre, 0.02 * l_base_r1, 1e-6, "fight_check adds burned years to Character.age")
	assert_true(str(fc.get("line", "")).contains("4.0"), "fight_check summary mentions burned years")
	s.shutdown()
	s_ev.shutdown()


# ==============================================================================
# AC-3: DataRegistry validation & BuildGenerator.allocate() determinism + budget
# ==============================================================================

func test_ac3_allocator_determinism_and_budget() -> void:
	var gd := game_data()
	assert_true(gd.registry.errors.is_empty(), "DataRegistry loads with 0 errors: %s" % str(gd.registry.errors))
	var tree := TestFixtures.tree()
	var gen := BuildGenerator.new(gd, tree, WorldDB.new())
	var focus: Array = gd.archetype("kiem_tu").get("tree_focus", []).duplicate()

	for budget in [120, 566]:
		var max_ms: float = 5.0 if budget == 120 else 50.0
		var c1 := TestFixtures.character({"hoa": 60, "kim": 60}, 50, 4)
		c1.tree_points = budget
		var c2 := TestFixtures.character({"hoa": 60, "kim": 60}, 50, 4)
		c2.tree_points = budget
		var rng1 := RandomNumberGenerator.new()
		rng1.seed = 2026006
		var rng2 := RandomNumberGenerator.new()
		rng2.seed = 2026006

		# Warmup run to avoid one-time lazy-init skew
		var cw := TestFixtures.character({"hoa": 60, "kim": 60}, 50, 4)
		cw.tree_points = budget
		var rngw := RandomNumberGenerator.new()
		rngw.seed = 2026006
		gen.allocate(cw, rngw, focus)

		var t0: int = Time.get_ticks_usec()
		gen.allocate(c1, rng1, focus)
		var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		gen.allocate(c2, rng2, focus)

		print("ALLOCATOR_TIMING pts=%d dt_ms=%.3f nodes=%d" % [budget, dt_ms, c1.tree_nodes.size()])
		assert_eq(c1.tree_nodes, c2.tree_nodes, "BuildGenerator.allocate deterministic at %d pts" % budget)
		assert_eq(c1.tree_points, c2.tree_points, "remaining tree_points deterministic at %d pts" % budget)
		assert_eq(c1.capabilities, c2.capabilities, "capabilities deterministic at %d pts" % budget)
		assert_true(dt_ms <= max_ms, "BuildGenerator.allocate at %d pts took %.3f ms (limit %.1f ms)" % [budget, dt_ms, max_ms])
