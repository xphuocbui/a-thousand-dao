extends DaoTestSuite
## Wave 2 Lane W2-B verification: `GameQuery`, `Advisor`, and `AdvisorFocus` polish campaign
## (`T1-01`, `T1-06`, `T1-07`, `T1-08`, `T2-02`, `T2-05`, `T2-06`, `T2-07`, `P1-01..06`, `P2-07`, `P3-01..02`).
## Strictly verifies ADR-0006 read-only purity (0 WorldDB mutations, 0 session.rng draws, deep-copy isolation).

const _WikiData := preload("res://src/ui/windows/wiki_data.gd")
const _EvergreenWorldCycles := preload("res://src/gameplay/world/evergreen_world_cycles.gd")


static func _light_gd() -> GameData:
	return TestFixtures.small_game_data(false)


func _session(seed_v: int = 6201, origin: String = "tan_tu") -> GameSession:
	var s := TestFixtures.cached_small_session(6201, {"mode": "roll", "name": "Truy Vấn B2", "gender": "male", "origin": origin})
	s.seed_value = seed_v
	s.rng.seed = seed_v
	s.pending_event = {}
	return s


func test_clock_elapsed_seasons_and_playthrough_meta_lives_completed() -> void:
	var s := _session(6201)
	var spy: int = maxi(1, int(s.gd.cultivation_rules().get("seasons_per_year", 4)))
	var c0: Dictionary = GameQuery.clock(s)
	assert_eq(int(c0.abs_season), s.season_index(), "clock emits abs_season matching season_index()")
	assert_eq(int(c0.start_abs_season), int(s.gd.file(WorldBuilder.HISTORY_FILE).get("start_year", 1200)) * spy, "start_abs_season matches world_history start_year * spy")
	assert_eq(int(c0.elapsed_seasons), 0, "authored campaign start has elapsed_seasons == 0 (Codex P1-01)")

	s.season = 1
	assert_eq(int(GameQuery.clock(s).elapsed_seasons), 1, "elapsed_seasons == 1 after 1 season")
	s.year += 2
	s.season = 3
	assert_eq(int(GameQuery.clock(s).elapsed_seasons), 11, "elapsed_seasons == 11 at season 11")
	s.year += 1
	s.season = 0
	assert_eq(int(GameQuery.clock(s).elapsed_seasons), 12, "elapsed_seasons == 12 at season 12")

	var pm0: Dictionary = GameQuery.playthrough_meta(s)
	assert_eq(int(pm0.lives_completed), 0, "Life 1 reports lives_completed == 0 (Codex P3-01)")
	s.continue_generation = 2
	assert_eq(int(GameQuery.playthrough_meta(s).lives_completed), 1, "Generation 2 reports lives_completed == 1")
	s.continue_generation = 1
	s.is_heir_life = true
	assert_eq(int(GameQuery.playthrough_meta(s).lives_completed), 1, "Heir life reports lives_completed >= 1")
	s.shutdown()


func test_breakthrough_attempt_quote_unified_talisman_pavilion_protector_lethality_and_burn_life() -> void:
	var s := _session(6202)
	var c: Character = s.player
	var gd: GameData = s.gd
	c.realm_index = 0
	c.level = int(Ladder.band(gd, 0)[1])
	c.stage = Ladder.stage_of_level(gd, c.level)
	c.tu_vi = CultivationRules.level_requirement(c, gd)
	c.linh_thach = 5000
	c.thien_phu["dao_tam"] = 60
	c.tam_ma = 45.0
	c.grant_capability(23)

	var tag: String = str(gd.realm(1).entry_requirement.item_tag)
	var bt_rec: Dictionary = Advisor.recipe_for_tag(gd, tag)
	var pill_id: String = s.alchemy.add_pills(c, str(bt_rec.id), 2, 2)
	var tal_pc: Dictionary = s.items.talisman("pha_canh", 1)
	tal_pc["owner_id"] = c.id
	s.db.add("items", tal_pc)
	s.sync_player()

	# 1. Talisman toggle & explicit pill_id strictly honored (Codex P1-04).
	var q_tal_on: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"pill_id": pill_id, "use_talisman": true})
	var q_tal_off: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"pill_id": pill_id, "use_talisman": false})
	assert_true(bool(q_tal_on.ok) and bool(q_tal_on.talisman_applied), "use_talisman=true applies Phá Cảnh Phù")
	assert_false(bool(q_tal_off.talisman_applied), "use_talisman=false strictly omits Phá Cảnh Phù")
	assert_true(float(q_tal_on.chance) > float(q_tal_off.chance), "talisman raises quoted breakthrough chance")
	assert_eq(str(q_tal_on.pill_id), pill_id, "explicit pill_id echoed in quote")

	# 2. Affordable Tĩnh Thất Great Project bonus & fee vs unaffordable fallback.
	var pl_rec: Dictionary = s.db.peek_record("places", c.location_id)
	var prov_id: int = int(pl_rec.get("province_id", 1))
	var old_gp: Dictionary = s.db.peek_record(GreatProjects.TABLE, c.location_id).duplicate(true)
	s.db.put(
		GreatProjects.TABLE,
		{
			"id": c.location_id,
			"kind": "tinh_that",
			"name": "Thái Thanh Tĩnh Thất",
			"place_id": c.location_id,
			"province_id": prov_id,
			"stage": 4,
			"refinement": 1,
			"standing_state": GreatProjects.STANDING_INTACT,
			"owner_type": "player",
			"owner_id": c.id,
			"holder_id": c.id,
		}
	)
	var q_gp_ok: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"use_talisman": false})
	assert_true(bool(q_gp_ok.gp_pavilion_active), "affordable Tĩnh Thất activates in quote")
	assert_true(float(q_gp_ok.chance) > float(q_tal_off.chance), "Tĩnh Thất bonus raises chance via read-only s.db")
	# Test unaffordable paid Tĩnh Thất when player has 0 LT at a sect-owned pavilion.
	var pl_holder: String = str(pl_rec.get("holder", ""))
	if pl_holder != "":
		var gp_mod: Dictionary = s.db.get_record(GreatProjects.TABLE, c.location_id)
		gp_mod["owner_type"] = "sect"
		gp_mod["owner_id"] = pl_holder
		gp_mod["holder_id"] = pl_holder
		s.db.put(GreatProjects.TABLE, gp_mod)
		c.linh_thach = 0
		var q_gp_poor: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"use_talisman": false})
		if int(q_gp_poor.gp_fee) > 0:
			assert_false(bool(q_gp_poor.gp_pavilion_active), "unaffordable Tĩnh Thất is not applied")
		c.linh_thach = 5000
	if old_gp.is_empty():
		s.db.remove(GreatProjects.TABLE, c.location_id)
	else:
		s.db.put(GreatProjects.TABLE, old_gp)

	# 3. Co-located su_do Hộ Pháp protector mitigates backlash ONLY (0% odds drift!).
	var q_no_prot: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"use_talisman": false})
	var disc_id: String = s.db.add(
		"people",
		{
			"name": "Hộ Pháp Đệ Tử",
			"alive": true,
			"is_beast": false,
			"is_player": false,
			"realm_index": 1,
			"location_id": c.location_id,
			"attitude": 80,
		}
	)
	Ties.set_master(gd, s.db, disc_id, c.id, s.season_index())
	var q_prot: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"use_talisman": false})
	assert_true(bool(q_prot.protector.active), "co-located su_do activates Hộ Pháp protector")
	assert_near(float(q_prot.protector.breakthrough_chance_delta), 0.0, 1e-9, "0% breakthrough odds drift")
	assert_near(float(q_prot.chance), float(q_no_prot.chance), 1e-9, "Hộ Pháp does not alter breakthrough probability")
	assert_true(float(q_prot.projected_fail_tu_vi_loss) < float(q_no_prot.projected_fail_tu_vi_loss), "Hộ Pháp reduces projected tu_vi loss")
	assert_true(float(q_prot.projected_fail_tam_ma_gain) < float(q_no_prot.projected_fail_tam_ma_gain), "Hộ Pháp reduces projected tam_ma gain")

	# 4. Post-failure conditional Qi deviation & failure_is_lethal flag.
	c.tam_ma = 95.0
	var q_lethal: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"use_talisman": false})
	assert_true(bool(q_lethal.failure_is_lethal), "projected post-failure tam_ma >= 90 flags failure_is_lethal")
	assert_true(float(q_lethal.backlash_after_fail) >= float(q_lethal.backlash_pre_fail), "conditional backlash computed AFTER failure")
	assert_true(float(q_lethal.projected_fail_vitality) < c.vitality, "projected post-failure vitality drops")

	# 5. Cap #23 Thiêu Thọ Phá Cảnh preview available even before ticking burn_life (Codex P1-06).
	var q_cap23_off: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"use_talisman": false, "burn_life": false})
	var q_cap23_on: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"use_talisman": false, "burn_life": true})
	assert_true(bool(q_cap23_off.burn_life_available), "Cap #23 burn_life_available true before checkbox tick")
	assert_true(float(q_cap23_off.burn_life_age_cost) > 0.0, "Cap #23 reports exact burn_life_age_cost")
	assert_true(float(q_cap23_off.lifespan_remaining_after) < float(q_cap23_off.lifespan_remaining_before), "lifespan_remaining_after reflects burn cost")
	assert_true(float(q_cap23_off.retry_chance) > 0.0, "retry_chance populated")
	assert_near(float(q_cap23_off.combined_chance), float(q_cap23_off.chance), 1e-9, "combined_chance equals single roll while burn_life=false")
	assert_true(float(q_cap23_on.combined_chance) > float(q_cap23_on.chance), "combined_chance rises when burn_life=true")

	# 6. GameQuery.character(s).cultivation.bottleneck matches unified quote.
	var ch_view: Dictionary = GameQuery.character(s)
	var bn: Dictionary = Dictionary(ch_view.cultivation.bottleneck)
	assert_true(bool(bn.failure_is_lethal), "character bottleneck reflects failure_is_lethal")
	assert_true(bool(bn.burn_life_available), "character bottleneck reflects burn_life_available")
	s.shutdown()


func test_people_at_attitude_and_discovery_corroborate_eligibility_dto() -> void:
	var s := _session(6203)
	var c: Character = s.player
	c.linh_thach = 100
	var here_id: String = c.location_id
	var here_reg: String = str(s.db.peek_record("places", here_id).get("region_id", ""))
	var other_reg: String = ""
	for raw_r in s.db.all("regions"):
		if raw_r is Dictionary and str((raw_r as Dictionary).get("id", "")) != here_reg:
			other_reg = str((raw_r as Dictionary).get("id", ""))
			break

	var friend_id: String = s.db.add(
		"people",
		{"name": "Tri Kỷ", "alive": true, "is_beast": false, "is_player": false, "realm_index": 1, "location_id": here_id, "attitude": 55}
	)
	var neutral_id: String = s.db.add(
		"people",
		{"name": "Khách Lạ", "alive": true, "is_beast": false, "is_player": false, "realm_index": 1, "location_id": here_id, "attitude": 5}
	)
	var hostile_id: String = s.db.add(
		"people",
		{"name": "Cừu Gia", "alive": true, "is_beast": false, "is_player": false, "realm_index": 1, "location_id": here_id, "attitude": -60}
	)
	Ties.add_pinned(s.gd, s.db, c.id, friend_id, "ket_nghia", s.season_index())

	# 1. people_at exposes real attitude (Codex P1-03).
	var at_here: Array = GameQuery.people_at(s, here_id)
	var by_id := {}
	for row in at_here:
		by_id[str((row as Dictionary).id)] = row
	assert_eq(int(by_id[friend_id].attitude), 55, "people_at returns real friendly attitude")
	assert_eq(int(by_id[hostile_id].attitude), -60, "people_at returns real hostile attitude")

	# 2. discovery_clues_view populates eligibility, cost, season_cost, accuracy_pct, certainty_reason & unavailable_reason.
	s.knowledge.clues = [
		{"id": "cl_local", "slot": "slot_local", "kind": "rumour", "region": here_reg, "quality": 0.6},
		{"id": "cl_second", "slot": "slot_second", "kind": "rumour", "region": here_reg, "quality": 0.6, "corroborated_by_ids": [friend_id]},
		{"id": "cl_far", "slot": "slot_far", "kind": "rumour", "region": other_reg, "quality": 0.6},
	]
	var dv: Dictionary = GameQuery.discovery_clues_view(s)
	var clue_by_id := {}
	for cl in Array(dv.clues):
		clue_by_id[str((cl as Dictionary).id)] = cl

	var cl_local: Dictionary = clue_by_id["cl_local"]
	assert_true(Array(cl_local.eligible_contact_ids).has(friend_id), "friendly ket_nghia is eligible")
	assert_true(Array(cl_local.eligible_contact_ids).has(neutral_id), "neutral contact is eligible")
	assert_false(Array(cl_local.eligible_contact_ids).has(hostile_id), "hostile contact excluded")
	assert_eq(str(cl_local.best_contact_id), friend_id, "best_contact_id prefers certain-tie friendly witness")
	assert_eq(int(cl_local.quoted_cost_lt), 0, "friendly witness quoted at 0 LT")
	assert_near(float(cl_local.season_cost), 0.15, 1e-6, "season_cost == 0.15")
	assert_true(str(cl_local.certainty_reason).begins_with("trusted_tie:"), "trusted ket_nghia reports trusted_tie certainty_reason")
	assert_near(float(cl_local.accuracy_pct), 100.0, 1e-6, "trusted tie reaches 100% certainty")

	# Inspect per-contact quotes on cl_second (friend is repeat_witness, neutral is second_local_witness, hostile is contact_hostile).
	var q_by_ct := {}
	for cq in Array(clue_by_id["cl_second"].contact_quotes):
		q_by_ct[str((cq as Dictionary).id)] = cq
	assert_eq(str(q_by_ct[friend_id].unavailable_reason), "repeat_witness", "already-asked contact flagged repeat_witness")
	assert_eq(str(q_by_ct[hostile_id].unavailable_reason), "contact_hostile", "hostile contact flagged contact_hostile")
	assert_eq(str(q_by_ct[neutral_id].certainty_reason), "second_local_witness", "2nd local witness flagged second_local_witness")
	assert_eq(int(q_by_ct[neutral_id].quoted_cost_lt), Discovery.CORROBORATE_LT_COST, "neutral witness quotes 5 LT")
	assert_true(float(q_by_ct[neutral_id].single_witness_accuracy_pct) >= 62.0 and float(q_by_ct[neutral_id].single_witness_accuracy_pct) <= 85.0, "single-witness accuracy in [62, 85]%")

	# Cross-region clue is blocked with not_in_clue_region.
	var cl_far: Dictionary = clue_by_id["cl_far"]
	assert_false(bool(cl_far.can_corroborate), "remote-region clue cannot be corroborated here")
	assert_eq(str(cl_far.unavailable_reason), "not_in_clue_region", "remote clue reports not_in_clue_region")
	s.shutdown()


func test_character_dan_doc_toxicity_immunity_display() -> void:
	var s := _session(6204)
	var c: Character = s.player
	c.dan_doc = 35.0
	var ch_norm: Dictionary = GameQuery.character(s)
	var dd_norm: Dictionary = Array(ch_norm.vitals).filter(func(v): return str(v.key) == "dan_doc")[0]
	assert_false(bool(dd_norm.dan_doc_immune), "normal build is not toxicity-immune")
	assert_eq(int(dd_norm.pill_penalty_pct), 35, "normal build shows 35% penalty")
	assert_eq(str(dd_norm.note), "pills −35 %")

	# Grant dan_doc_no_penalty flag via equipped artifact.
	var art: Dictionary = s.items.artifact(s.rng, 0, 1)
	art["owner_id"] = c.id
	art["affixes"] = [{"stat": "dan_doc_no_penalty", "value": 1.0}]
	var aid: String = s.db.add("items", art)
	c.equipped.append(aid)
	s.sync_player()
	var ch_imm: Dictionary = GameQuery.character(s)
	var dd_imm: Dictionary = Array(ch_imm.vitals).filter(func(v): return str(v.key) == "dan_doc")[0]
	assert_true(bool(dd_imm.dan_doc_immune), "dan_doc_no_penalty build shows dan_doc_immune=true (Codex P3-02)")
	assert_eq(int(dd_imm.pill_penalty_pct), 0, "immune build shows 0% pill penalty")
	assert_near(float(dd_imm.pill_potency_mult), 1.0, 1e-6, "immune build retains 1.0 potency multiplier")
	assert_true(str(dd_imm.note).to_lower().contains("immune"), "note states immunity clearly")
	s.shutdown()


func test_combat_sustain_telemetry_partial_fill_diagrams_and_watch_sample_spar() -> void:
	var s := _session(6205)
	var c: Character = s.player
	var gd: GameData = s.gd
	var sh: StatSheet = s.sheet()

	# 1. combat_sustain_telemetry: drain ward, prof.feeds haste, and guarded art burn reduction.
	var base_prof := FighterCompiler.compile(c, gd, s.db, sh)
	assert_true(base_prof != null and base_prof.arts.size() >= 1, "compiled base profile")
	# Ensure at least 2 arts with nonzero Qi cost for feed + guard checks.
	var a0 := ArtDef.new()
	a0.id = &"test_art_0"
	a0.cost = 0.08
	a0.cd = 3.0
	a0.pool = &"qi"
	var a1 := ArtDef.new()
	a1.id = &"test_art_1"
	a1.cost = 0.12
	a1.cd = 4.0
	a1.pool = &"qi"
	base_prof.arts = [a0, a1]
	base_prof.feeds = []
	base_prof.wards = []
	var sus_base: Dictionary = GameQuery.combat_sustain_telemetry(s, c, sh, base_prof)

	# Add DRAIN extra ward -> ward_qi_burn_per_s and drain_ward_qi_burn_per_s rise.
	var dw := ExtraWardDef.new()
	dw.id = "test_drain_ward"
	dw.model = ExtraWardDef.Model.DRAIN
	dw.payload = {&"all": 30.0}
	dw.drain = 0.5
	base_prof.wards = [dw]
	var sus_drain: Dictionary = GameQuery.combat_sustain_telemetry(s, c, sh, base_prof)
	assert_true(float(sus_drain.drain_ward_qi_burn_per_s) > 0.0, "DRAIN ward produces positive drain_ward_qi_burn_per_s")
	assert_true(float(sus_drain.ward_qi_burn_per_s) > float(sus_base.ward_qi_burn_per_s), "DRAIN ward added to ward_qi_burn_per_s")

	# Add prof.feeds -> art_qi_burn_per_s rises because slot 1 cycles faster.
	base_prof.wards = []
	base_prof.feeds = [[0, 1, 1000]]
	var sus_feed: Dictionary = GameQuery.combat_sustain_telemetry(s, c, sh, base_prof)
	assert_true(bool(sus_feed.feed_haste_applied), "prof.feeds haste flagged")
	assert_true(float(sus_feed.feed_cd_saved_pct) > 0.0, "feed_cd_saved_pct > 0")
	assert_true(float(sus_feed.art_qi_burn_per_s) > float(sus_base.art_qi_burn_per_s), "feeds haste increases effective art burn/s")

	# Guarded emergency/finisher art -> reduced effective art_qi_burn_per_s.
	base_prof.feeds = []
	a1.has_user_guard = true
	a1.heal = 0.5
	var sus_guard: Dictionary = GameQuery.combat_sustain_telemetry(s, c, sh, base_prof)
	assert_eq(int(sus_guard.guarded_art_count), 1, "guarded art counted")
	assert_true(float(sus_guard.guarded_burn_saved_per_s) > 0.0, "guarded art saves projected burn/s")
	assert_true(float(sus_guard.art_qi_burn_per_s) < float(sus_base.art_qi_burn_per_s), "guarded emergency art has lower effective burn/s")

	# 2. Partial-fill diagrams unblocked when open_nodes > slots and saved placements exposed.
	var big_diag_id: String = ""
	for raw_d in Array(gd.file("crafting_diagrams").get("diagrams", [])):
		if raw_d is Dictionary:
			var d_rec: Dictionary = raw_d as Dictionary
			if Diagrams.open_count(d_rec, int(d_rec.get("max_level", 5))) > 3:
				big_diag_id = str(d_rec.get("id", ""))
				break
	assert_true(big_diag_id != "", "catalogue has a >3-node diagram")
	var big_rec: Dictionary = Diagrams.record_of(gd, big_diag_id)
	var max_lv: int = int(big_rec.get("max_level", 5))
	c.known_diagrams.append({"id": big_diag_id, "level": max_lv})
	c.interaction_flags["diagram_layouts"] = {big_diag_id: [str(base_prof.arts[0].id)]}
	var fm: Dictionary = GameQuery.formations(s)
	var big_row: Dictionary = Array(fm.known).filter(func(x): return str(x.id) == big_diag_id)[0]
	assert_true(bool(big_row.can), "partial-fill diagram with open_nodes > slots is selectable (T2-02)")
	assert_true(Dictionary(fm.saved_layouts).has(big_diag_id), "formations exposes saved_layouts")
	var fp: Dictionary = GameQuery.fight_prep_context(s)
	var big_pre: Dictionary = Array(fp.formation_presets).filter(func(x): return str(x.id) == big_diag_id)[0]
	assert_true(bool(big_pre.can_select), "fight_prep_context unblocks partial-fill diagram")

	# 3. watch_sample_spar: Pure-Arena default vs zero-consume Prep sandbox + projected LT burn.
	var before_d: String = TestFixtures.state_digest(s)
	var before_rng: int = s.rng.state
	var spar_arena: Dictionary = GameQuery.watch_sample_spar(s, "typical")
	assert_true(bool(spar_arena.ok), "watch_sample_spar(typical) runs cleanly")
	assert_true(bool(spar_arena.sample_spar) and bool(spar_arena.exclude_consumables), "defaults to Pure-Arena exclude_consumables=true")
	assert_eq(int(spar_arena.projected_consumable_lt_burn), 0, "Pure-Arena spar reports 0 projected consumable burn")
	assert_true(Array(spar_arena.rows).size() > 0, "returns full serialize_fight_view log rows")
	assert_true(spar_arena.has("autopsy_summary") and spar_arena.has("a") and spar_arena.has("b"), "full serialize_fight_view DTO")

	var spar_prep: Dictionary = GameQuery.watch_sample_spar(s, "top_end", {"include_consumables": true})
	assert_true(bool(spar_prep.ok) and bool(spar_prep.include_consumables), "Prep sandbox spar runs against top_end dummy")
	assert_true(bool(spar_prep.zero_consume_sandbox), "Prep sandbox marked zero-consume")
	assert_eq(TestFixtures.state_digest(s), before_d, "watch_sample_spar leaves WorldDB bitwise identical")
	assert_eq(s.rng.state, before_rng, "watch_sample_spar draws 0 session RNG")
	s.shutdown()


func test_build_delta_ways_side_trees_item_not_run_badges_and_dual_furnace_quote() -> void:
	var s := _session(6206)
	var c: Character = s.player
	var gd: GameData = s.gd
	c.realm_index = 2
	c.linh_thach = 5000
	c.skills[Alchemy.SKILL] = {"level": 4, "xp": 0.0}
	c.grant_capability(10)

	# 1. build_delta with pending_way_nodes & pending_side_ranks (zero mutation on player).
	var wids: PackedStringArray = DaoWay.way_ids(gd)
	var wid: String = str(wids[0])
	var wnbs: Array = DaoWay.neighbors(gd, wid, 0)
	var wnid: int = int(wnbs[0])
	var ways_before: Dictionary = c.way_nodes_open.duplicate(true)
	var side_before: Dictionary = c.side_tree_ranks.duplicate(true)
	var bd_way: Dictionary = GameQuery.build_delta(s, {"pending_way_nodes": {wid: [0, wnid]}})
	assert_true(bool(bd_way.ok), "build_delta succeeds for pending_way_nodes")
	assert_eq(str(bd_way.change_kind), "way_plan")
	assert_eq(c.way_nodes_open, ways_before, "build_delta never mutates player.way_nodes_open")

	var main_tk: String = c.main_tech
	if main_tk != "":
		var st_id: String = SideTree.TREE_PREFIX_TECH + main_tk
		var tdef: Dictionary = Dictionary(Dictionary(c.techniques.get(main_tk, {})).get("def", {}))
		var tmpl_id: String = SideTree.resolve_tech_template_id(gd, main_tk, tdef)
		var tmpl: Dictionary = SideTree.template(gd, tmpl_id)
		var nodes_arr: Array = Array(tmpl.get("nodes", []))
		if not nodes_arr.is_empty():
			var snid: String = str((nodes_arr[0] as Dictionary).get("id", ""))
			var bd_side: Dictionary = GameQuery.build_delta(s, {"pending_side_ranks": {st_id: {snid: 1}}})
			assert_true(bool(bd_side.ok), "build_delta succeeds for pending_side_ranks")
			assert_eq(str(bd_side.change_kind), "side_tree_plan")
			assert_eq(c.side_tree_ranks, side_before, "build_delta never mutates player.side_tree_ranks")

	# 2. Named item not_run badges surfaced inside GameQuery item card DTOs.
	var nr_named: Array = ItemFactory.audit_all_named_not_run(gd)
	var fake_nr_effect: String = ""
	for ek in Dictionary(gd.file("combat_effects").get("effects", {})):
		var ev: Variant = Dictionary(gd.file("combat_effects").get("effects", {}))[ek]
		if ev is Dictionary and bool((ev as Dictionary).get("not_run", false)):
			fake_nr_effect = str(ek)
			break
	if fake_nr_effect != "":
		var it_nr: Dictionary = s.items.artifact(s.rng, 1, 2)
		it_nr["owner_id"] = c.id
		it_nr["effects"] = [fake_nr_effect]
		var nr_id: String = s.db.add("items", it_nr)
		var inv: Dictionary = GameQuery.inventory(s)
		var row_nr: Dictionary = Array(inv.items).filter(func(r): return str(r.id) == nr_id)[0]
		assert_true(bool(row_nr.card.has_not_run_effects), "item card flags has_not_run_effects=true")
		assert_true(Array(row_nr.card.not_run_effects).has(fake_nr_effect), "item card surfaces not_run_effects list")
	assert_true(nr_named is Array)

	# 3. quote_dual_furnace_alchemy: joint herb competition, combined fuel + GP kiln fee, max_joint_batches (Codex P2-07).
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))
	# Pick tu_khi_dan (needs 1x hoang_tinh_sam + 1x hoa_linh_chi or similar) — inspect its ingredients dynamically.
	var rec1_id: String = "tu_khi_dan"
	var rec1: Dictionary = gd.recipe(rec1_id)
	assert_false(rec1.is_empty(), "tu_khi_dan recipe exists")
	# Give player exact ingredients for 1 solo brew (so 2 simultaneous furnaces compete!).
	for raw_ing in Array(rec1.get("ingredients", [])):
		if raw_ing is Dictionary:
			var ing: Dictionary = raw_ing as Dictionary
			var herbs_cand: Array = Alchemy.entry_herbs(gd, ing)
			if not herbs_cand.is_empty():
				var h_it: Dictionary = s.items.herb(str(herbs_cand[0]), 60.0)
				h_it["owner_id"] = c.id
				h_it["plot"] = -1
				s.db.add("items", h_it)
	var q_comp: Dictionary = GameQuery.quote_dual_furnace_alchemy(s, rec1_id, rec1_id, 1)
	assert_true(bool(q_comp.is_dual), "dual furnace flag set")
	assert_eq(int(q_comp.max_solo_1), 1, "solo furnace 1 can brew 1")
	assert_eq(int(q_comp.max_solo_2), 1, "solo furnace 2 can brew 1")
	assert_eq(int(q_comp.max_joint_batches), 0, "joint dual brew blocked by shared herb competition")
	assert_true(bool(q_comp.ingredient_competition), "ingredient_competition detected cleanly")
	assert_false(bool(q_comp.ok), "joint batch 1 cannot run when shared herbs are exhausted")

	# Add a second set of ingredients -> now 1 joint batch succeeds!
	for raw_ing in Array(rec1.get("ingredients", [])):
		if raw_ing is Dictionary:
			var ing: Dictionary = raw_ing as Dictionary
			var herbs_cand: Array = Alchemy.entry_herbs(gd, ing)
			if not herbs_cand.is_empty():
				var h_it2: Dictionary = s.items.herb(str(herbs_cand[0]), 60.0)
				h_it2["owner_id"] = c.id
				h_it2["plot"] = -1
				s.db.add("items", h_it2)
	var q_ok: Dictionary = GameQuery.quote_dual_furnace_alchemy(s, rec1_id, rec1_id, 1)
	assert_true(bool(q_ok.ok), "dual furnace quote succeeds when both furnaces' herbs are present")
	assert_eq(int(q_ok.max_joint_batches), 1, "max_joint_batches == 1")
	assert_eq(int(q_ok.total_fuel_lt), int(q_ok.per_batch_fuel_lt), "combined fuel matches per-batch fuel for 1 batch")
	assert_true(float(q_ok.furnace_1.chance_pct) > 0.0 and float(q_ok.furnace_2.chance_pct) > 0.0, "individual odds exposed")
	s.shutdown()


func test_living_world_social_companion_abode_queries_and_wave_ac_onboarding_hints() -> void:
	var s := _session(6207)
	var c: Character = s.player
	var gd: GameData = s.gd
	c.realm_index = 2
	c.linh_thach = 5000
	c.tam_ma = 32.0

	# Pick a real active great sect & make player tong_chu.
	var great_sects: Array = []
	for raw_sec in s.db.all("sects"):
		if raw_sec is Dictionary and str((raw_sec as Dictionary).get("kind", "")) == "great" and str((raw_sec as Dictionary).get("status", "active")) == "active":
			great_sects.append(raw_sec as Dictionary)
	assert_true(great_sects.size() >= 2, "world has >= 2 active great sects")
	var my_sid: String = str(great_sects[0].id)
	var rival_sid: String = str(great_sects[1].id)
	c.sect_id = my_sid
	c.sect_rank = "tong_chu"
	var my_srec: Dictionary = s.db.get_record("sects", my_sid)
	my_srec["leader_id"] = c.id
	my_srec["treasury"] = 8000.0
	my_srec["prev_hegemony_rank"] = 5
	s.db.put("sects", my_srec)
	SectPolitics.pin_sovereign_priority(gd, s.db, c, "work", "military", s.year, s.season)
	# Mark player as Tournament Champion to verify badge propagation.
	var prec: Dictionary = s.db.get_record("people", c.id)
	prec["tournament_champion"] = true
	prec["tournament_wins"] = 2
	prec["tournament_renown"] = 70
	s.db.put("people", prec)

	# 1. sect_hegemony_rankings
	var heg: Dictionary = GameQuery.sect_hegemony_rankings(s)
	assert_true(bool(heg.ok) and Array(heg.rows).size() >= 2, "sect_hegemony_rankings returns ranked sects")
	assert_true(int(heg.player_sect_rank) >= 1, "player_sect_rank resolved")
	assert_true(Array(heg.champions).any(func(x): return str(x.id) == c.id and int(x.wins) == 2), "Tournament Champion surfaced")

	# 2. tong_chu_steering_view
	var steer: Dictionary = GameQuery.tong_chu_steering_view(s, 400, rival_sid)
	assert_true(bool(steer.ok) and bool(steer.is_tong_chu), "tong_chu detected")
	assert_eq(str(steer.sovereign_priority.pinned_work_key), "military", "pinned SectWorks focus exposed")
	assert_near(float(steer.rank_stone_mult), 1.0, 1e-6, "tong_chu rank_stone_mult == 1.0")
	assert_true(bool(steer.treasury_copay.eligible) and int(steer.treasury_copay.copay_lt) > 0, "treasury co-pay quote populated")
	assert_true(Dictionary(steer.thien_xu_readiness).has("outmatched"), "Thiên Xu outmatched readiness exposed")

	# 3. giang_ho_social_view (dao_lu, su_do, companion, ket_nghia, feud)
	c.age = maxf(c.age, 26.0)
	s.sync_player()
	var sp_id: String = s.db.add("people", {"name": "Đạo Lữ", "alive": true, "is_beast": false, "is_player": false, "age": 25.0, "realm_index": 2, "location_id": c.home_id, "home_id": c.home_id, "attitude": 85})
	var disc_id: String = s.db.add("people", {"name": "Đồ Đệ", "alive": true, "is_beast": false, "is_player": false, "realm_index": 1, "location_id": c.location_id, "attitude": 75})
	var comp_id: String = s.db.add("people", {"name": "Đồng Hành", "alive": true, "is_beast": false, "is_player": false, "realm_index": 2, "location_id": c.location_id, "attitude": 70})
	var foe_id: String = s.db.add("people", {"name": "Huyết Cừu", "alive": true, "is_beast": false, "is_player": false, "realm_index": 2, "location_id": c.location_id, "attitude": -90})
	Ties.pin_dao_lu(gd, s.db, c.id, sp_id, s.season_index(), true)
	Ties.set_master(gd, s.db, disc_id, c.id, s.season_index())
	Ties.add_pinned(gd, s.db, c.id, comp_id, "companion", s.season_index())
	Ties.add_pinned(gd, s.db, c.id, comp_id, "ket_nghia", s.season_index())
	Ties.set_feud(gd, s.db, foe_id, c.id, s.season_index(), {"cause": {"kind": "test"}})
	var gh: Dictionary = GameQuery.giang_ho_social_view(s, disc_id)
	assert_true(bool(gh.ok), "giang_ho_social_view succeeds")
	assert_true(bool(gh.dao_lu.any_co_residing), "dao_lu co-residing detected")
	assert_true(bool(gh.su_do.protector.active), "su_do Hộ Pháp protector detected")
	assert_eq(int(gh.su_do.eligible_errand_count), 1, "disciple errand eligibility reported")
	assert_true(bool(gh.companions.guard.active), "traveling companion guard active")
	assert_eq(int(gh.feuds.local_feud_count), 1, "local feud vendetta counted")
	assert_true(float(gh.feuds.estimated_ambush_chance) > 0.0, "vendetta heat computed")
	assert_eq(str(gh.focused_npc.id), disc_id, "focused_npc populated for requested npc_id")

	# 4. player_held_sets_for_rumor
	var sets_arr: Array = Array(gd.file("items_sets").get("sets", []))
	var sample_set: Dictionary = sets_arr[0] as Dictionary
	var pieces: Array = Array(sample_set.pieces)
	s.db.add("items", {"kind": "artifact", "name": str(pieces[0]), "named_id": str(pieces[0]), "owner_id": c.id})
	var held_sets: Array = GameQuery.player_held_sets_for_rumor(s)
	assert_eq(held_sets.size(), 1, "player_held_sets_for_rumor detects incomplete set")
	assert_true(bool(held_sets[0].affordable), "set rumor inquiry affordability computed")

	# 5. beast_synergy_and_feed_view
	for i in 3:
		var bid: String = s.db.add(
			"people",
			{
				"name": "Linh Thú %d" % i,
				"is_beast": true,
				"alive": true,
				"owner_id": c.id,
				"realm_index": 1,
				"stage": 0,
				"age": 10.0,
				"loyalty": 65,
				"is_natal": i == 0,
				"linh_can": {"elements": {"hoa": 80}},
				"beast_family": "fox",
			}
		)
		c.beasts.append(bid)
	s.db.add("items", {"kind": "material", "template": "yeu_dan_hoa", "name": "Yêu Đan", "qty": 2, "value": 40, "owner_id": c.id})
	var bsv: Dictionary = GameQuery.beast_synergy_and_feed_view(s)
	assert_true(bool(bsv.ok) and bool(bsv.multi_beast_penalty_active), "multi-beast penalty active for 3 beasts")
	assert_near(float(bsv.beasts[0].share_mult), 1.0, 1e-6, "1st beast share_mult == 1.0")
	assert_near(float(bsv.beasts[1].share_mult), 0.75, 1e-6, "2nd beast share_mult == 0.75")
	assert_near(float(bsv.beasts[2].share_mult), 0.55, 1e-6, "3rd beast share_mult == 0.55")
	assert_true(Array(bsv.feedable_items).size() >= 1 and bool(bsv.feedable_items[0].is_monster_core), "feedable monster core detected")

	# 6. cave_abode_extras_view
	var here_reg: String = str(s.db.peek_record("places", c.location_id).get("region_id", ""))
	var ruin_id: String = s.db.add(
		"places",
		{
			"name": "Phế động phủ cổ xưa",
			"type": "dong_phu",
			"kind": "abode",
			"region_id": here_reg,
			"npc_ruin": true,
			"ruin_season": 0,
			"ruin_cache": CaveAbode._build_npc_ruin_cache(gd, {"id": "p_old", "name": "Cổ Tu", "realm_index": 2}, 2, {"shares": {"moc": 0.8}}, 0),
		}
	)
	var cae: Dictionary = GameQuery.cave_abode_extras_view(s)
	assert_true(bool(cae.ok), "cave_abode_extras_view succeeds")
	assert_true(Array(cae.array_scopes).any(func(a): return str(a.scope_tag) == "Global"), "Global array scope tag present (Thanh Mộc Trận)")
	assert_true(Array(cae.array_scopes).any(func(a): return str(a.scope_tag) == "Home"), "Home array scope tag present")
	assert_true(bool(cae.tinh_tam_meditation.can_meditate) and float(cae.tinh_tam_meditation.tam_ma_reduction_min) >= 6.0, "solo Tĩnh Tâm quote populated")
	assert_true(Array(cae.scavengeable_ruins).any(func(r): return str(r.id) == ruin_id), "nearby scavengeable _npc_ruin surfaced")

	# 7. Wave A-C 6 onboarding hints (plus backward-compatible 8 canonical Q3b count)
	assert_eq(Advisor.onboarding_hint_defs().size(), 8, "default onboarding_hint_defs preserves 8 canonical Q3b hints")
	var all_h: Array = Advisor.all_onboarding_hint_defs()
	assert_eq(all_h.size(), 14, "all_onboarding_hint_defs exposes 8 canonical + 6 Wave A-C hints")
	var wave_ac_ids := [
		"hint_war_room_scouting_guards",
		"hint_post_fight_autopsy",
		"hint_strategic_map_lenses",
		"hint_seclusion_wake_toggles",
		"hint_partial_season_time",
		"hint_abode_herb_fit",
	]
	for hid in wave_ac_ids:
		var match_arr: Array = all_h.filter(func(h): return str(h.id) == hid)
		assert_eq(match_arr.size(), 1, "Wave A-C hint registered: %s" % hid)
		var wv: Dictionary = _WikiData.view(gd, str(match_arr[0].wiki_target))
		assert_false(bool(wv.get("unknown", false)), "Wave A-C hint wiki target resolves cleanly: %s" % str(match_arr[0].wiki_target))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_war_room_scouting_guards", {"war_room_open": true}))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_post_fight_autopsy", {"post_fight_open": true}))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_strategic_map_lenses", {"map_lens_bar_visible": true}))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_seclusion_wake_toggles", {"seclusion_setup_open": true}))
	s.season_time_used = 0.25
	assert_true(Advisor.onboarding_trigger_active(s, "hint_partial_season_time", {}))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_abode_herb_fit", {"herb_fit_visible": true}))
	s.shutdown()


func test_adr0006_purity_and_deep_copy_isolation_for_all_new_queries() -> void:
	var s := _session(6208)
	var before: String = TestFixtures.state_digest(s)
	var rng_before: int = s.rng.state

	var q1: Dictionary = GameQuery.breakthrough_attempt_quote(s, {"use_talisman": false, "burn_life": true})
	var q2: Dictionary = GameQuery.watch_sample_spar(s, "typical")
	var q3: Dictionary = GameQuery.quote_dual_furnace_alchemy(s, "tu_khi_dan", "tu_khi_dan", 2)
	var q4: Dictionary = GameQuery.sect_hegemony_rankings(s)
	var q5: Dictionary = GameQuery.tong_chu_steering_view(s)
	var q6: Dictionary = GameQuery.giang_ho_social_view(s)
	var q7: Array = GameQuery.player_held_sets_for_rumor(s)
	var q8: Dictionary = GameQuery.beast_synergy_and_feed_view(s)
	var q9: Dictionary = GameQuery.cave_abode_extras_view(s)
	var _m1: Dictionary = GameQuery.clock(s)
	var _m2: Array = GameQuery.people_at(s, s.player.location_id)
	var _m3: Dictionary = GameQuery.character(s)
	var _m4: Dictionary = GameQuery.inventory(s)
	var _m5: Dictionary = GameQuery.rankings(s, s.player.realm_index)
	var _m6: Dictionary = GameQuery.formations(s)
	var _m7: Dictionary = GameQuery.fight_prep_context(s)
	var _m8: Dictionary = GameQuery.playthrough_meta(s)
	var _m9: Dictionary = GameQuery.combat_sustain_telemetry(s)
	var _m10: Dictionary = GameQuery.build_delta(s, {})
	var _m11: Dictionary = GameQuery.discovery_clues_view(s)
	var _a1: Dictionary = Advisor.breakthrough_odds(s, {"use_talisman": false, "burn_life": true})
	var _a2: Dictionary = Advisor.focus_preview(s, "Breakthrough")
	var _h: Array = Advisor.active_onboarding_hints(s, {"war_room_open": true, "post_fight_open": true})

	# Mutate every returned object to confirm deep-copy isolation.
	q1["chance"] = -999.0
	q2["winner"] = "CORRUPT"
	q3["total_lt"] = -999
	Array(q4.get("rows", [])).clear()
	q5["is_tong_chu"] = true
	q6["ok"] = false
	q7.append({"set_id": "corrupt"})
	Array(q8.get("beasts", [])).clear()
	Array(q9.get("array_scopes", [])).clear()

	assert_eq(TestFixtures.state_digest(s), before, "all 9 new GameQuery methods + Advisor hints leave WorldDB bitwise identical (ADR-0006)")
	assert_eq(s.rng.state, rng_before, "all 9 new GameQuery methods + Advisor hints draw 0 session.rng")
	s.shutdown()


func test_lane_r2_ties_abode_refining_breakthrough_beasts_and_item_card_fixes() -> void:
	var s := _session(6299)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var now_s: int = s.season_index()
	var items := ItemFactory.new(gd)

	# 1. Ties.call_sworn_sibling_help favour direction (player.id owes favour!), cooldown, and social_panel parity.
	var sib_id: String = s.builds.create_person(s.rng, {"realm_index": 1, "stage": 1, "age": 24.0, "location_id": c.location_id, "linh_thach": 400.0})
	var sib_rec: Dictionary = db.get_record("people", sib_id)
	sib_rec["attitude"] = 85
	db.put("people", sib_rec)
	Ties.add_pinned(gd, db, c.id, sib_id, "ket_nghia", now_s, true)
	var h1: Dictionary = Ties.call_sworn_sibling_help(gd, db, c, sib_id, s.rng, now_s, {"roll_override": 0.01})
	assert_true(bool(h1.ok) and bool(h1.answered), "sworn sibling answers help call")
	var tie_r: Dictionary = db.tie_between(c.id, sib_id)
	assert_eq(str(tie_r.get("favour", "")), c.id, "favour is stored as caller (player.id), not sibling_id")
	var soc: Dictionary = GameQuery.giang_ho_social_view(s)
	var sib_row: Dictionary = {}
	for raw_sr in Array(soc.get("sworn_siblings", [])):
		if str((raw_sr as Dictionary).get("id", "")) == sib_id:
			sib_row = raw_sr as Dictionary
	assert_true(bool(sib_row.get("favour_owed", false)), "social view reports favour_owed == true for player.id direction")
	assert_false(bool(sib_row.get("can_call_help", true)), "social view blocks repeat help call while favour owed / on cooldown")
	# Clearing favour still enforces 4-season cooldown.
	tie_r["favour"] = ""
	db.put(Ties.TABLE, tie_r)
	var h_cd: Dictionary = Ties.call_sworn_sibling_help(gd, db, c, sib_id, s.rng, now_s + 1, {"roll_override": 0.01})
	assert_false(bool(h_cd.ok), "sworn sibling enforces 4-season cooldown even after favour cleared")
	assert_eq(str(h_cd.get("reason", "")), "help_cooldown", "cooldown reason is help_cooldown")

	# 2. Ties.dispatch_disciple_errand caps herb value_of(item) <= budget across seeds.
	var disc_id: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 1, "age": 18.0, "location_id": c.location_id})
	Ties.add_pinned(gd, db, c.id, disc_id, "su_do", now_s, true)
	c.realm_index = 0
	c.linh_thach = 50000
	var err_cfg: Dictionary = Ties.errand(gd, c.realm_index, 0)
	var err_budget: int = int(err_cfg.budget)
	for seed_i in 10:
		var t_d: Dictionary = db.tie_between(c.id, disc_id)
		t_d["last_errand_season"] = -100
		db.put(Ties.TABLE, t_d)
		var r_err := RandomNumberGenerator.new()
		r_err.seed = 9000 + seed_i
		var er: Dictionary = Ties.dispatch_disciple_errand(gd, db, c, disc_id, r_err, now_s + seed_i * 4)
		assert_true(bool(er.ok), "disciple errand succeeds on seed %d" % seed_i)
		var rw_it: Dictionary = db.peek_record("items", str(er.get("reward_item_id", "")))
		assert_true(items.value_of(rw_it) <= err_budget, "errand reward value_of (%d) <= budget (%d)" % [items.value_of(rw_it), err_budget])

	# 3. Ties.evaluate_gratitude_aid works with canonical Ties.write_debt schema (`debtor`).
	var ally_id: String = s.builds.create_person(s.rng, {"realm_index": 1, "stage": 1, "age": 22.0, "location_id": c.location_id})
	Ties.write_debt(gd, db, ally_id, c.id, 30, now_s)
	c.interaction_flags.erase("gratitude_aid_cooldown_until")
	var grat: Dictionary = Ties.evaluate_gratitude_aid(gd, db, c, c.location_id, now_s)
	assert_true(bool(grat.get("triggered", false)), "evaluate_gratitude_aid triggers on canonical write_debt debtor")
	assert_eq(str(grat.get("helper_id", "")), ally_id, "helper_id matches indebted ally")

	# 4. CaveAbode.has_alarm_array inspects player.formations and nested qi.layer1[pid], ignoring dormant.
	var pl_id: String = c.location_id
	c.home_id = pl_id
	c.formations["canh_gioi_tran"] = 1
	assert_true(CaveAbode.has_alarm_array(db, pl_id, c), "has_alarm_array detects player.formations canh_gioi_tran")
	c.formations.erase("canh_gioi_tran")
	var pl_r: Dictionary = db.get_record("places", pl_id)
	var qi_d: Dictionary = Dictionary(pl_r.get("qi", {})).duplicate(true)
	qi_d["layer1"] = {c.id: {"canh_gioi_tran": {"level": 1, "active": true}}}
	pl_r["qi"] = qi_d
	db.put("places", pl_r)
	assert_true(CaveAbode.has_alarm_array(db, pl_id, c), "has_alarm_array detects nested qi.layer1[pid]")

	# 5. CaveAbode.scavenge_ruin uses CultivationRules.add_tu_vi and cave_abode_extras_view aligns ruin_cache keys.
	var ruin_pl: Dictionary = db.get_record("places", pl_id)
	ruin_pl["npc_ruin"] = true
	ruin_pl["ruin_season"] = maxi(0, now_s - 20)
	ruin_pl["ruin_cache"] = {
		"scavenged": false,
		"original_owner_name": "Cổ Kiếm Tôn",
		"original_realm_index": 2,
		"aged_herbs": [{"herb_id": "linh_thao", "base_age": 30.0}],
		"relic_note": {"title": "Cổ Ngọc Giản", "tu_vi_bonus": 120.0, "has_material_relic": false},
	}
	db.put("places", ruin_pl)
	var ab_ext: Dictionary = GameQuery.cave_abode_extras_view(s)
	var ruins_a: Array = Array(ab_ext.get("scavengeable_ruins", []))
	assert_true(ruins_a.size() >= 1, "cave_abode_extras_view returns populated ruin")
	assert_eq(str((ruins_a[0] as Dictionary).get("owner_name", "")), "Cổ Kiếm Tôn", "aligns original_owner_name")
	assert_eq(int((ruins_a[0] as Dictionary).get("realm_index", -1)), 2, "aligns original_realm_index")
	assert_eq(int((ruins_a[0] as Dictionary).get("herb_count", 0)), 1, "aligns aged_herbs count")
	assert_true(bool((ruins_a[0] as Dictionary).get("has_jade_slip", false)), "aligns relic_note -> has_jade_slip")
	var lv_before: int = c.level
	var scav: Dictionary = CaveAbode.scavenge_ruin(gd, db, c, pl_id, now_s, s.rng)
	assert_true(bool(scav.ok), "scavenge_ruin succeeds")
	assert_true(c.level >= lv_before and not Dictionary(scav.get("tu_vi_result", {})).is_empty(), "scavenge_ruin routes tu_vi through CultivationRules.add_tu_vi")

	# 6. Dual-Furnace chance_pct is percentage points (0..100, NOT 100x inflated).
	var q_df: Dictionary = GameQuery.quote_dual_furnace_alchemy(s, "tu_khi_dan", "tu_khi_dan", 1)
	assert_true(float(q_df.furnace_1.chance_pct) <= 100.0, "dual-furnace furnace_1 chance_pct <= 100 (got %.1f)" % float(q_df.furnace_1.chance_pct))
	assert_true(float(q_df.furnace_2.chance_pct) <= 100.0, "dual-furnace furnace_2 chance_pct <= 100 (got %.1f)" % float(q_df.furnace_2.chance_pct))

	# 7. Refining live DTO exposes arts/masterwork_art/can_reattune_art; reattune_art chance <= 100; build_delta Tab 2/3 non-zero!
	c.realm_index = 2
	c.skills["luyen_khi"] = {"level": 5, "xp": 0.0}
	var sw: Dictionary = items.artifact(s.rng, 1, 3, "hoa", "phi_kiem")
	sw["owner_id"] = c.id
	sw["bound"] = true
	var sw_pool: Array = items.masterwork_art_pool("phi_kiem", "hoa", 3)
	sw["arts"] = [str(sw_pool[0])]
	var sw_id: String = db.add("items", sw)
	c.equipped.append(sw_id)
	var ref_v: Dictionary = GameQuery.refining_view(s)
	var sw_row: Dictionary = {}
	for raw_ar in Array(ref_v.get("artifacts", [])):
		if str((raw_ar as Dictionary).get("item_id", "")) == sw_id:
			sw_row = raw_ar as Dictionary
	assert_true(bool(sw_row.get("has_masterwork_art", false)), "live refining artifact exposes has_masterwork_art")
	assert_true(bool(sw_row.get("can_reattune_art", false)), "live refining artifact exposes can_reattune_art")
	assert_eq(str(sw_row.get("masterwork_art", "")), str(sw_pool[0]), "live refining artifact exposes masterwork_art")
	var mat_rec: Dictionary = items.material("han_thiet", 200)
	mat_rec["owner_id"] = c.id
	db.add("items", mat_rec)
	var re_prev: Dictionary = GameQuery.refining_preview(s, {"op": "reattune_art", "item_id": sw_id})
	assert_true(float(re_prev.get("chance", 0.0)) > 0.0 and float(re_prev.get("chance", 0.0)) <= 100.0, "reattune_art chance in 0..100 (got %.1f)" % float(re_prev.get("chance", 0.0)))
	var d_before_bd: String = TestFixtures.state_digest(s)
	var bd_tr: Dictionary = GameQuery.build_delta(s, {"item_id": sw_id, "sub_mode": "tier_raise"})
	assert_true(bool(bd_tr.ok) and float(bd_tr.get("delta_power", 0.0)) > 0.0, "build_delta tier_raise shows positive Δ Power: %s" % str(bd_tr.get("delta_power", 0.0)))
	assert_eq(TestFixtures.state_digest(s), d_before_bd, "build_delta tier_raise leaves WorldDB bitwise identical")

	# 8. Advisor.project_breakthrough_failure_state + burn_life never credits lethal failure with retry.
	c.realm_index = 1
	c.level = int(Ladder.band(gd, 1)[1])
	c.tu_vi = Ladder.bar_cost(gd, 1)
	c.tam_ma = 95.0
	c.grant_capability(23)
	var pill_bt: Dictionary = items.pill("truc_co_dan", 2, 1)
	pill_bt["owner_id"] = c.id
	db.add("items", pill_bt)
	var bt_q: Dictionary = Advisor.breakthrough_attempt_quote(s, {"burn_life": true, "use_talisman": false})
	var proj_f: Dictionary = Advisor.project_breakthrough_failure_state(c, gd, db, {"sheet": s.sheet(), "is_pill": true, "pill_rank": 2})
	assert_true(bool(proj_f.get("failure_is_lethal", false)), "high tam_ma failure projected as lethal")
	var exp_comb: float = clampf(
		float(bt_q.chance) + maxf(0.0, (1.0 - float(bt_q.chance)) * (1.0 - float(proj_f.lethal_chance_given_fail))) * float(bt_q.retry_chance),
		0.0,
		1.0
	)
	assert_true(absf(float(bt_q.burn_life_combined_chance) - exp_comb) <= 1e-5, "burn_life combined_chance discounts lethal failure")

	# 9. Discovery clues view enforces remaining season time budget.
	s.knowledge.clues.append({"id": "cl_time", "slot": "sl_time", "kind": "rumour", "region": str(db.peek_record("places", c.location_id).get("region_id", "")), "quality": 0.6})
	s.season_time_used = 0.95
	var cl_v: Dictionary = GameQuery.discovery_clues_view(s)
	var cl_row: Dictionary = {}
	for rc in Array(cl_v.get("clues", [])):
		if str((rc as Dictionary).get("id", "")) == "cl_time":
			cl_row = rc as Dictionary
	assert_false(cl_row.is_empty(), "discovery_clues_view includes cl_time")
	assert_false(bool(cl_row.get("can_corroborate", true)), "discovery_clues_view blocks corroborate when season_time_used leaves insufficient time")
	assert_eq(str(cl_row.get("unavailable_reason", "")), "insufficient_season_time", "unavailable_reason is insufficient_season_time")

	# 10. ItemCard.build directly attaches not_run_effects / has_not_run_effects for Market/Auction/Barter cards.
	var dipper_it: Dictionary = items.named_artifact("star_compass_dipper", 1, null, s.year)
	if dipper_it.is_empty():
		dipper_it = {"kind": "artifact", "name": "Test Dipper", "base": "la_ban", "tier": 1, "grade": 2, "effects": ["The Dipper Guides"]}
	var card_nr: Dictionary = ItemCard.build(gd, dipper_it)
	assert_true(bool(card_nr.get("has_not_run_effects", false)), "ItemCard.build attaches has_not_run_effects directly")
	assert_true(Array(card_nr.get("not_run_effects", [])).has("The Dipper Guides"), "ItemCard.build lists The Dipper Guides in not_run_effects")

	# 11. Beast synergy view excludes benched & low-loyalty beasts before assigning 100%/75%/55% share slots.
	var b_ok: Dictionary = {"id": "b_elig_1", "name": "Hỏa Lang", "is_beast": true, "alive": true, "owner_id": c.id, "realm_index": 1, "stage": 1, "loyalty": 80, "active_in_combat": true, "element": "hoa"}
	var b_bench: Dictionary = {"id": "b_bench_1", "name": "Ngủ Hổ", "is_beast": true, "alive": true, "owner_id": c.id, "realm_index": 1, "stage": 1, "loyalty": 80, "active_in_combat": false, "element": "kim"}
	var b_lowl: Dictionary = {"id": "b_lowl_1", "name": "Phản Ưng", "is_beast": true, "alive": true, "owner_id": c.id, "realm_index": 1, "stage": 1, "loyalty": 5, "active_in_combat": true, "element": "phong"}
	db.put("people", b_ok)
	db.put("people", b_bench)
	db.put("people", b_lowl)
	c.beasts = ["b_elig_1", "b_bench_1", "b_lowl_1"]
	var bsv: Dictionary = GameQuery.beast_synergy_and_feed_view(s)
	assert_eq(Array(bsv.get("beasts", [])).size(), 1, "only eligible active loyal beast occupies combat share slot")
	assert_eq(str((Array(bsv.beasts)[0] as Dictionary).id), "b_elig_1", "eligible beast gets slot #1 (100%)")
	assert_eq(Array(bsv.get("excluded_beasts", [])).size(), 2, "benched and low-loyalty beasts returned in excluded_beasts")
	s.shutdown()


class _FixedRollRng extends RefCounted:
	var _rolls: Array[float] = []
	var _idx: int = 0

	func _init(seq: Array[float]) -> void:
		_rolls = seq

	func randf() -> float:
		var v: float = _rolls[_idx] if _idx < _rolls.size() else 0.99
		_idx += 1
		return v


func test_f_p1_3_breakthrough_backlash_roll_order_and_retry_attempt_log_parity() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var s: GameSession = TestFixtures.minimal_session(8309, db, gd)
	var c: Character = s.player
	c.realm_index = 1
	c.level = int(Ladder.band(gd, 1)[1])
	c.tu_vi = Ladder.bar_cost(gd, 1)
	c.vitality = 1.0
	c.tam_ma = 55.0
	var sh: StatSheet = s.sheet()

	# 1. Controlled intermediate-probability backlash test:
	# Protector mitigates tam_ma gain BEFORE backlash_chance() is evaluated and rolled.
	var c_unmit: Character = Character.from_dict(c.to_dict())
	var c_mit: Character = Character.from_dict(c.to_dict())
	# Probe exact unmitigated vs mitigated backlash probabilities first (fail roll 0.99, safe backlash roll 0.99)
	var probe_unmit: Dictionary = CultivationRules.resolve_attempt(
		Character.from_dict(c.to_dict()), gd, sh, _FixedRollRng.new([0.99, 0.99]), 0.10, true, false, null, "", 2
	)
	var prot_cfg := {"active": true, "tu_vi_loss_reduction": 0.30, "tam_ma_gain_reduction": 0.30}
	var probe_mit: Dictionary = CultivationRules.resolve_attempt(
		Character.from_dict(c.to_dict()), gd, sh, _FixedRollRng.new([0.99, 0.99]), 0.10, true, false, null, "", 2, -1.0, prot_cfg
	)
	var p_unmit: float = float(probe_unmit.get("backlash_chance", 0.0))
	var p_mit: float = float(probe_mit.get("backlash_chance", 0.0))
	assert_true(p_mit < p_unmit, "Protector mitigation lowers backlash_chance before roll (%.4f < %.4f)" % [p_mit, p_unmit])
	# Pick a roll strictly between p_mit and p_unmit: unmitigated suffers backlash, mitigated escapes it!
	var mid_roll: float = (p_mit + p_unmit) * 0.5
	var res_unmit: Dictionary = CultivationRules.resolve_attempt(
		c_unmit, gd, sh, _FixedRollRng.new([0.99, mid_roll]), 0.10, true, false, null, "", 2
	)
	var res_mit: Dictionary = CultivationRules.resolve_attempt(
		c_mit, gd, sh, _FixedRollRng.new([0.99, mid_roll]), 0.10, true, false, null, "", 2, -1.0, prot_cfg
	)
	assert_true(bool(res_unmit.backlash), "Unmitigated failure hits backlash at intermediate roll %.4f" % mid_roll)
	assert_false(bool(res_mit.backlash), "Protector-mitigated failure escapes backlash at intermediate roll %.4f" % mid_roll)
	assert_true(float(res_mit.get("protector_tu_vi_saved", 0.0)) > 0.0, "resolve_attempt records protector_tu_vi_saved")
	assert_true(float(res_mit.get("protector_tam_ma_saved", 0.0)) > 0.0, "resolve_attempt records protector_tam_ma_saved")

	# 2. Retry parity test with existing attempt_log history:
	# Advisor.project_breakthrough_failure_state appends first_chance to cloned attempt_log so guard_success
	# matches live execution after attempt 1 fails.
	c.realm_index = 0
	c.level = int(Ladder.band(gd, 0)[1])
	c.stage = 3
	c.tu_vi = Ladder.bar_cost(gd, 0)
	c.age = 20.0
	c.tam_ma = 10.0
	c.attempt_log = [0.22, 0.25]
	c.failed_pills = 2
	c.cap_used.clear()
	c.grant_capability(23)
	var items_f := ItemFactory.new(gd)
	var pill_bt: Dictionary = items_f.pill("truc_co_dan", 2, 2)
	pill_bt["owner_id"] = c.id
	db.add("items", pill_bt)
	var quote: Dictionary = Advisor.breakthrough_attempt_quote(s, {"burn_life": true, "use_talisman": false})
	assert_true(bool(quote.is_pill), "pill attempt active in retry parity test")
	assert_true(bool(quote.burn_life_available), "Cap #23 burn_life available in retry parity test")
	var live_c: Character = Character.from_dict(c.to_dict())
	live_c.is_player = true
	var sh_live0: StatSheet = StatSheet.build(live_c, gd, db, s.tree)
	CultivationRules.resolve_attempt(live_c, gd, sh_live0, _FixedRollRng.new([0.99, 0.99]), float(quote.chance), true, false, null, "", 2)
	live_c.age += CultivationRules.burn_cost(live_c, gd)
	var live_sh: StatSheet = StatSheet.build(live_c, gd, db, s.tree)
	var q_live: float = CultivationRules.breakthrough_chance(live_c, gd, live_sh, 2, false, null, c.location_id).total
	var expected_retry: float = CultivationRules.q_retry(
		gd,
		q_live,
		CultivationRules.failure_insight(gd, live_c.failed_pills),
		CultivationRules.guard_success(live_c, gd, 1, q_live),
		CultivationRules.gate_factor(live_c, gd)
	)
	assert_near(float(quote.retry_chance), expected_retry, 1e-6, "Advisor retry_chance matches live post-failure guard_success with prior attempt_log")
	s.shutdown()
