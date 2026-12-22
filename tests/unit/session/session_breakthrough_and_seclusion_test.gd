extends DaoTestSuite
## Wave 2 Lane W2-A verification: GameSession + SessionMultiRunner polish & Wave 1 backend wiring.

const _TurnController := preload("res://src/ui/turn/turn_controller.gd")
const _SessionMultiRunner := preload("res://src/gameplay/session/session_multi_runner.gd")


func _make_session(seed_val: int = 2201, origin: String = "tan_tu", world_seed: int = 2201) -> GameSession:
	var s: GameSession = TestFixtures.cached_small_session(
		world_seed,
		{
			"mode": "roll",
			"name": "Lâm Phong",
			"gender": "male",
			"origin": origin,
			"playthrough_mode": "continue",
			"tribulation_enabled": false,
		}
	)
	s.seed_value = seed_val
	s.rng.seed = seed_val
	s.player.age = 24.0
	s.sync_player()
	return s


func test_breakthrough_protector_backlash_mitigation_burn_life_and_ceremony() -> void:
	var s := _make_session(2201)
	# Prepare bottleneck at Realm 0 -> Realm 1 with a breakthrough pill and co-located dao_lu protector.
	s.player.realm_index = 0
	s.player.stage = 3
	s.player.level = 10
	s.player.level_peak = 10
	s.player.tu_vi = CultivationRules.level_requirement(s.player, s.gd)
	s.player.tam_ma = 5.0
	s.player.vitality = 1.0
	var next_r: Dictionary = s.gd.realm(1)
	var pill_tag: String = str(next_r.entry_requirement.item_tag)
	var pill_rec: Dictionary = {}
	for r in s.gd.recipes():
		if r is Dictionary and str((r as Dictionary).get("tag", "")) == pill_tag:
			pill_rec = s.items.pill(str((r as Dictionary).get("id", "")), 1, 2)
			break
	if pill_rec.is_empty():
		pill_rec = s.items.pill("truc_co_dan", 1, 2)
	pill_rec["owner_id"] = s.player.id
	s.db.add("items", pill_rec)
	s.sync_player()

	var pv_before: Dictionary = s.breakthrough_preview()
	var base_chance: float = float(pv_before.chance)
	assert_false(bool(Dictionary(pv_before.get("protector", {})).get("active", true)), "no protector before bonding")

	# Add a co-located living dao_lu protector.
	var prot_id: String = s.builds.create_person(
		s.rng, {"realm_index": 2, "stage": 1, "age": 35.0, "location_id": s.player.location_id}
	)
	Ties.add_pinned(s.gd, s.db, s.player.id, prot_id, "dao_lu", Ties.now(s.db), true)
	var pv_after: Dictionary = s.breakthrough_preview()
	assert_true(bool(Dictionary(pv_after.get("protector", {})).get("active", false)), "protector active in preview")
	assert_near(float(pv_after.chance), base_chance, 1e-9, "Hộ Pháp adds exact 0.0 to breakthrough odds")

	# Force deterministic failure roll (high roll via seeded rng / bare attempt with low chance) to verify
	# backlash mitigation + atmospheric ceremony (zero raw "Roll X vs Y%." text) + structured meta.
	# Drop pill so bare attempt (~tiny odds) fails deterministically without consuming cap #23 first.
	for it in s.db.items_of(s.player.id).duplicate():
		if str(it.get("kind", "")) == "pill":
			s.db.remove("items", str(it.id))
	var bt_res: Dictionary = s.attempt_breakthrough(true, false, false)
	assert_true(bool(bt_res.ok), "attempt_breakthrough executes")
	assert_false(bool(bt_res.success), "bare attempt fails deterministically")
	assert_true(bool(bt_res.get("protector_active", false)), "protector mitigated failure backlash")
	assert_true(float(bt_res.get("protector_tu_vi_saved", 0.0)) > 0.0, "protector saved tu vi on failure")
	assert_true(float(bt_res.get("protector_tam_ma_saved", 0.0)) > 0.0, "protector saved tam ma on failure")
	for ln in Array(bt_res.get("lines", [])):
		assert_false(str(ln).begins_with("Roll "), "raw tabletop 'Roll X vs Y%%.' prose removed: %s" % str(ln))
	var vmeta: Dictionary = Dictionary(bt_res.get("verdict_meta", {}))
	assert_true(vmeta.has("breakthrough_roll"), "verdict_meta carries breakthrough_roll")
	assert_true(vmeta.has("breakthrough_chance_pct"), "verdict_meta carries breakthrough_chance_pct")
	assert_true(str(vmeta.get("text_key", "")).begins_with("ui.breakthrough."), "verdict_meta carries ui.breakthrough.* text_key")
	assert_true(vmeta.get("params", null) is Dictionary, "verdict_meta carries params dict")
	var found_bt_meta: bool = false
	for lm in Array(bt_res.get("line_meta", [])):
		if lm is Dictionary and str((lm as Dictionary).get("kind", "")) == "breakthrough":
			found_bt_meta = true
			break
	assert_true(found_bt_meta, "line_meta includes structured kind='breakthrough' entry")
	s.shutdown()


func test_cultivate_minor_stage_up_and_mission_wound_line_meta() -> void:
	var s := _make_session(2202, "tan_tu", 2202)
	# Put player 1 tu_vi shy of minor-stage advance so 1 season of cultivation crosses a stage.
	s.player.realm_index = 0
	s.player.stage = 0
	s.player.level = 3
	s.player.level_peak = 3
	var req: float = CultivationRules.level_requirement(s.player, s.gd)
	s.player.tu_vi = maxf(0.0, req - 0.5)
	s.sync_player()
	var cr: Dictionary = s.cultivate(1)
	assert_true(bool(cr.ok), "cultivate ok")
	assert_true(int(cr.get("stages_gained", 0)) >= 1, "stages_gained reported on minor stage advance")
	var has_msu_ev: bool = false
	for ev in Array(cr.get("events", [])):
		if ev is Dictionary and str((ev as Dictionary).get("kind", "")) == "minor_stage_up":
			has_msu_ev = true
			break
	assert_true(has_msu_ev, "cultivate emits minor_stage_up event")
	var has_msu_meta: bool = false
	for lm in Array(cr.get("line_meta", [])):
		if lm is Dictionary and str((lm as Dictionary).get("kind", "")) == "minor_stage_up":
			has_msu_meta = true
			break
	assert_true(has_msu_meta, "cultivate emits minor_stage_up line_meta")
	assert_false(_TurnController.is_quiet_season_result(cr, false, false), "TurnController never treats minor_stage_up as quiet")

	# Mission wound line_meta check: ensure current place allows bounties and run until a deterministic wound triggers.
	var pl: Dictionary = s.db.get_record("places", s.player.location_id)
	pl["bounties"] = true
	s.db.put("places", pl)
	var mr: Dictionary = {}
	for _try in 80:
		if s.has_pending_event():
			s.choose(0)
		if s.has_pending_mercy():
			s.choose_mercy(false)
		s.player.vitality = 1.0
		var cand_m: Dictionary = s.mission()
		if bool(cand_m.get("ok", false)) and bool(cand_m.get("wounded", false)):
			mr = cand_m
			break
	assert_false(mr.is_empty(), "mission wound triggered deterministically")
	assert_true(bool(mr.get("ok", false)), "mission ok")
	assert_true(bool(mr.get("wounded", false)), "mission flagged wounded")
	var has_wound_meta: bool = false
	for lm in Array(mr.get("line_meta", [])):
		if lm is Dictionary and str((lm as Dictionary).get("kind", "")) == "wound":
			has_wound_meta = true
			break
	assert_true(has_wound_meta, "mission emits structured kind='wound' line_meta")
	assert_false(_TurnController.is_quiet_season_result(mr, false, false), "TurnController never treats wounded mission as quiet")
	s.shutdown()


func test_atomic_dao_do_plan_apply_and_tree_allocate_rejection() -> void:
	var s := _make_session(2203)
	# 1. Verify rejected can_allocate() returns ok: false (not ok: true) with 0 mutations.
	var gated_nid: int = -1
	for id in s.tree.nodes:
		if int(s.tree.node(id).get("cap", 0)) > 0 and not bool(s.tree.node(id).gated):
			gated_nid = int(id)
			break
	assert_true(gated_nid >= 0, "found capability node")
	s.player.tree_nodes.append_array(s.tree.neighbors(gated_nid))
	s.player.tree_points = 5
	s.player.realm_index = 1
	var rev_before_fail: int = s.state_revision
	var rej: Dictionary = s.tree_allocate(gated_nid, false)
	assert_false(bool(rej.ok), "rejected tree_allocate must return ok: false")
	assert_eq(int(rej.get("failed_node_id", -1)), gated_nid, "reports failed_node_id")
	assert_eq(s.player.tree_points, 5, "zero points spent on rejection")
	assert_eq(s.state_revision, rev_before_fail, "zero state_revision bump on rejection")

	# 2. Verify atomic allocate_dao_do_plan rolls back completely if step 2 fails.
	var s2 := _make_session(2204)
	s2.player.tree_points = 5
	var start_id: int = int(s2.player.tree_nodes[0])
	var valid_nb: int = -1
	for nb in s2.tree.neighbors(start_id):
		if bool(s2.tree.can_allocate(s2.player, int(nb), s2.gd).ok):
			valid_nb = int(nb)
			break
	assert_true(valid_nb >= 0, "found valid adjacent node")
	var nodes_before: Array = s2.player.tree_nodes.duplicate()
	var rev_before_plan: int = s2.state_revision
	var bad_plan: Dictionary = s2.allocate_dao_do_plan([valid_nb, 999999], [])
	assert_false(bool(bad_plan.ok), "plan with invalid second node fails atomically")
	assert_eq(int(bad_plan.get("failed_node_id", -1)), 999999, "reports failing node id")
	assert_eq(s2.player.tree_nodes, nodes_before, "first valid node was NOT mutated on failed plan")
	assert_eq(s2.player.tree_points, 5, "points untouched on failed plan")
	assert_eq(s2.state_revision, rev_before_plan, "no _sync_and_rate on failed plan")

	# 3. Verify multi-node atomic plan commits together with ONE single _sync_and_rate() refresh.
	var second_nb: int = -1
	for nb2 in s2.tree.neighbors(valid_nb):
		var nid2: int = int(nb2)
		if nid2 != start_id and not s2.player.tree_nodes.has(nid2):
			var sim_c: Character = Character.from_dict(s2.player.to_dict())
			s2.tree.open_node(sim_c, valid_nb, s2.gd)
			if bool(s2.tree.can_allocate(sim_c, nid2, s2.gd).ok):
				second_nb = nid2
				break
	assert_true(second_nb >= 0, "found second chained node")
	var rev_before_ok: int = s2.state_revision
	var ok_plan: Dictionary = s2.allocate_dao_do_plan([valid_nb, second_nb], [])
	assert_true(bool(ok_plan.ok), "atomic 2-node plan succeeds: %s" % str(ok_plan))
	assert_true(s2.player.tree_nodes.has(valid_nb) and s2.player.tree_nodes.has(second_nb), "both nodes opened")
	assert_eq(s2.player.tree_points, 3, "exact 2 points spent")
	assert_eq(s2.state_revision, rev_before_ok + 1, "single _sync_and_rate revision bump")
	s.shutdown()
	s2.shutdown()


func test_per_diagram_placement_persistence_and_partial_fill() -> void:
	var s := _make_session(2205)
	var starter: String = str(Diagrams.cfg(s.gd).starter)
	var other_id: String = ""
	for d in Array(Diagrams.cfg(s.gd).get("diagrams", [])):
		if d is Dictionary and str((d as Dictionary).get("id", "")) != starter:
			var cand: String = str((d as Dictionary).get("id", ""))
			if bool(s.learn_diagram(cand).ok):
				var chk: Dictionary = s.diagram_check(d as Dictionary, 1, 1)
				if bool(chk.ok):
					other_id = cand
					break
	assert_true(other_id != "", "learned second diagram")
	var pool: Array = s._diagram_pool()
	assert_false(pool.is_empty(), "player has at least 1 art in diagram pool")
	var art_id: String = str((pool[0] as Dictionary).get("id", ""))
	# Put art in node 2 of starter diagram (clear node 1 by moving it to node 2).
	assert_true(bool(s.place_diagram_art(2, art_id, "foreseen").ok), "placed art in node 2 of starter")
	var saved_starter_pl: Array = Array(s.player.diagram_preset_foreseen.get("placement", [])).duplicate()
	assert_eq(str(saved_starter_pl[1]), art_id, "art sits in node 2 before swap")

	# Swap to other diagram, then Plain Row, then back to starter -> custom placement MUST persist!
	assert_true(bool(s.set_diagram_preset("foreseen", other_id, true).ok), "swapped to other diagram")
	assert_true(bool(s.set_diagram_preset("foreseen", "").ok), "swapped to Plain Row")
	var back: Dictionary = s.set_diagram_preset("foreseen", starter, true)
	assert_true(bool(back.ok), "swapped back to starter")
	assert_true(bool(back.get("restored_layout", false)), "restored_layout flag true")
	assert_eq(
		Array(s.player.diagram_preset_foreseen.get("placement", [])),
		saved_starter_pl,
		"custom art placement survived War Room diagram swap"
	)
	s.shutdown()


func test_way_focus_category_attunement_glimpse_and_reroll() -> void:
	var s := _make_session(2206)
	s.player.realm_index = maxi(s.player.realm_index, DaoWay.glimpse_realm_min(s.gd))
	s.sync_player()
	var cat_dict: Dictionary = DaoWay.catalog(s.gd)
	var cats: Array = []
	for wid in DaoWay.eligible_ways(s.player, s.gd):
		var c_str: String = str(DaoWay.way(s.gd, str(wid)).get("category", ""))
		if c_str != "" and not cats.has(c_str):
			cats.append(c_str)
	assert_true(cats.size() >= 2, "at least 2 valid Dao Way categories exist")
	var cat_a: String = str(cats[0])
	var cat_b: String = str(cats[1])
	var gr: Dictionary = s.glimpse_dao_way(cat_a)
	assert_true(bool(gr.ok), "glimpse_dao_way succeeded: %s" % str(gr))
	assert_eq(str(gr.get("focus_category", "")), cat_a, "glimpse_dao_way carries focus_category")
	assert_eq(str(s.pending_way_glimpse.get("focus_category", "")), cat_a, "pending_way_glimpse persisted focus_category")
	var rr: Dictionary = s.reroll_dao_way(cat_b)
	assert_true(bool(rr.ok), "reroll_dao_way succeeded: %s" % str(rr))
	assert_eq(int(rr.get("rerolls_used", 0)), 1, "reroll count incremented")
	assert_eq(str(rr.get("focus_category", "")), cat_b, "reroll_dao_way updated focus_category")
	assert_false(Array(rr.get("offer", [])).is_empty(), "reroll returned non-empty offer")
	var _unused = cat_dict
	s.shutdown()


func test_meditate_heart_demon_and_harvest_and_replant() -> void:
	var s := _make_session(2207)
	# 1. Meditate Heart Demon (Tĩnh Tâm Điều Tức): 1 season, 0 tu_vi, -6..-10 tam_ma.
	s.player.tam_ma = 50.0
	var tv_before: float = s.player.tu_vi
	var med: Dictionary = s.meditate_heart_demon()
	assert_true(bool(med.ok), "meditate_heart_demon ok")
	assert_near(float(med.get("tu_vi", -1.0)), 0.0, 1e-6, "meditate_heart_demon grants 0 tu_vi")
	assert_near(s.player.tu_vi, tv_before, 1e-6, "player.tu_vi unchanged")
	assert_true(float(med.get("active_reduction", 0.0)) >= 6.0 and float(med.get("active_reduction", 0.0)) <= 10.0, "active tam_ma reduction in [6..10]")
	assert_true(s.player.tam_ma < 44.5, "player.tam_ma decreased meaningfully")

	# 2. Harvest & Replant (1-click auto-replant same herb seed).
	s.player.location_id = s.player.home_id
	s.player.linh_thach = 500
	s.sync_player()
	var home_pl: Dictionary = s.db.get_record("places", s.player.home_id)
	var plantable_id: String = ""
	for h in s.field.seed_catalog(s.player.realm_index):
		if h is Dictionary and bool(HerbFit.fit(s.gd, h as Dictionary, home_pl, s.db).plantable):
			plantable_id = str((h as Dictionary).get("id", ""))
			break
	assert_true(plantable_id != "", "found plantable herb for home")
	# Ensure plot 0 is free if a starter herb occupies it, and that home supports plots.
	if s.field.planted(s.player).has(0):
		s.field.harvest(s.player, 0)
	var target_plot: int = s.field.free_plot(s.player, s.sheet())
	assert_true(target_plot >= 0, "at least one free herb plot available")
	var p_res: Dictionary = s.field.plant_seed(s.player, s.sheet(), plantable_id, target_plot)
	assert_true(bool(p_res.ok), "planted initial herb in plot %d: %s" % [target_plot, str(p_res)])
	var h_item: Dictionary = s.db.get_record("items", str(p_res.get("item_id", "")))
	h_item["age"] = 20.0
	s.db.put("items", h_item)
	var hrp: Dictionary = s.harvest_and_replant(target_plot)
	assert_true(bool(hrp.ok), "harvest_and_replant ok: %s" % str(hrp))
	assert_true(bool(hrp.get("harvested", false)), "harvested flag true")
	assert_true(bool(hrp.get("replanted", false)), "replanted flag true when market & stones available: %s" % str(hrp))
	assert_true(str(hrp.get("replanted_item_id", "")) != str(hrp.get("harvested_item_id", "")), "new herb planted in plot")
	assert_true(s.field.planted(s.player).has(target_plot), "plot occupied by fresh replanted herb")
	s.shutdown()


func test_social_ruin_beast_sovereign_shadow_and_set_rumor_actions() -> void:
	var s := _make_session(2208)
	s.player.linh_thach = 2000
	s.sync_player()

	# 1. co_reside_dao_lu
	var sp_id: String = s.builds.create_person(
		s.rng, {"realm_index": 1, "stage": 0, "age": 24.0, "location_id": s.player.location_id}
	)
	Ties.add_pinned(s.gd, s.db, s.player.id, sp_id, "dao_lu", Ties.now(s.db), true)
	var cr_res: Dictionary = s.co_reside_dao_lu(sp_id)
	assert_true(bool(cr_res.ok), "co_reside_dao_lu ok: %s" % str(cr_res))
	assert_eq(str(s.db.peek_record("people", sp_id).get("co_residing_with", "")), s.player.id, "spouse linked to player")

	# 2. dispatch_disciple_errand
	var disc_id: String = s.builds.create_person(
		s.rng, {"realm_index": 0, "stage": 1, "age": 18.0, "location_id": s.player.location_id}
	)
	Ties.add_pinned(s.gd, s.db, s.player.id, disc_id, "su_do", Ties.now(s.db), true)
	var err_res: Dictionary = s.dispatch_disciple_errand(disc_id, "forage")
	assert_true(bool(err_res.ok), "dispatch_disciple_errand ok: %s" % str(err_res))
	assert_eq(str(err_res.get("errand_kind", "")), "forage", "errand_kind preserved")
	assert_true(str(err_res.get("reward_item_id", "")) != "", "errand returned reward item")

	# 3. call_sworn_sibling_help
	var sib_id: String = s.builds.create_person(
		s.rng, {"realm_index": 1, "stage": 1, "age": 25.0, "location_id": s.player.location_id, "linh_thach": 400.0}
	)
	var sib_rec: Dictionary = s.db.get_record("people", sib_id)
	sib_rec["attitude"] = 80
	sib_rec["linh_thach"] = 400.0
	s.db.put("people", sib_rec)
	Ties.add_pinned(s.gd, s.db, s.player.id, sib_id, "ket_nghia", Ties.now(s.db), true)
	var help_res: Dictionary = s.call_sworn_sibling_help(sib_id, {"roll_override": 0.0})
	assert_true(bool(help_res.ok) and bool(help_res.get("answered", false)), "call_sworn_sibling_help answered")
	assert_true(int(help_res.get("aid_lt", 0)) > 0, "sworn sibling transferred conserved LT aid")

	# 4. scavenge_ruin
	var ruin_pl: Dictionary = s.db.get_record("places", s.player.location_id)
	ruin_pl["npc_ruin"] = true
	ruin_pl["ruin_season"] = maxi(0, s.season_index() - 20)
	ruin_pl["ruin_cache"] = {
		"scavenged": false,
		"scavenged_by": "",
		"original_owner_id": "p_dead",
		"original_owner_name": "Cổ Tu",
		"original_realm_index": 2,
		"dominant_element": "moc",
		"aged_herbs": [{"herb_id": "linh_thao", "base_age": 30.0}],
		"array_remnant": {"array_id": "tu_linh_tran", "discount_frac": 0.5},
		"relic_note": {"title": "Cổ Tu Ngọc Giản", "tu_vi_bonus": 25.0, "has_material_relic": false},
	}
	s.db.put("places", ruin_pl)
	var scav: Dictionary = s.scavenge_ruin()
	assert_true(bool(scav.ok), "scavenge_ruin ok: %s" % str(scav))
	assert_true(Array(scav.get("items_found", [])).size() >= 1, "scavenge_ruin recovered items")
	assert_false(bool(s.scavenge_ruin().ok), "second scavenge_ruin refused as already_scavenged")

	# 5. feed_beast_core
	var b_id: String = s.db.add(
		"people",
		{
			"name": "Hỏa Hồ",
			"is_beast": true,
			"alive": true,
			"owner_id": s.player.id,
			"location_id": s.player.location_id,
			"realm_index": 0,
			"loyalty": 50,
			"prepaid_feed_seasons": 0,
			"species_id": "hoa_ho",
		}
	)
	var core_tpl: String = ""
	for m in s.gd.materials():
		if m is Dictionary and str((m as Dictionary).get("resource_kind", "")) == "beast":
			core_tpl = str((m as Dictionary).get("id", ""))
			break
	if core_tpl == "":
		core_tpl = "yeu_dan_1"
	var core_id: String = s.db.add(
		"items",
		{"kind": "material", "template": core_tpl, "name": "Yêu Đan", "owner_id": s.player.id, "qty": 2, "value": 30}
	)
	var feed_res: Dictionary = s.feed_beast_core(b_id, core_id, 1)
	assert_true(bool(feed_res.ok), "feed_beast_core ok: %s" % str(feed_res))
	assert_true(int(feed_res.get("seasons_credited", 0)) >= 1, "feed_beast_core credited prepaid feed seasons")
	assert_eq(int(feed_res.get("loyalty", 0)), 55, "feed_beast_core granted +5 loyalty")

	# 6. pin_sovereign_priority + use_sovereign_treasury_copay
	var sects: Array = s.db.all("sects")
	assert_false(sects.is_empty(), "world has sects")
	var srec: Dictionary = (sects[0] as Dictionary).duplicate(true)
	srec["leader_id"] = s.player.id
	srec["status"] = "active"
	srec["treasury"] = 2000.0
	srec["treasury_baseline"] = 2000.0
	s.db.put("sects", srec)
	s.player.sect_id = str(srec.id)
	s.player.sect_rank = "tong_chu"
	s.sync_player()
	var pin_r: Dictionary = s.pin_sovereign_priority("van_tien_thap", "")
	assert_true(bool(pin_r.ok), "pin_sovereign_priority ok: %s" % str(pin_r))
	assert_eq(str(pin_r.get("pinned_wonder_id", "")), "van_tien_thap", "wonder pinned")
	var copay_dep: Dictionary = s.use_sovereign_treasury_copay("works", 200)
	assert_false(bool(copay_dep.ok), "standalone use_sovereign_treasury_copay is deprecated/refused")
	assert_eq(str(copay_dep.get("reason", "")), "deprecated_standalone_copay", "returns deprecated_standalone_copay reason")
	# Inline conserved Treasury Co-Pay on a real diplomacy action (send_pact_envoy).
	if sects.size() >= 2:
		var other_s: Dictionary = (sects[1] as Dictionary).duplicate(true)
		other_s["status"] = "active"
		s.db.put("sects", other_s)
		var mrec_s: Dictionary = s.sect_members.record(str(srec.id), s.player.id)
		mrec_s["contribution"] = 5000
		mrec_s["standing"] = 50.0
		s.db.put(SectMembers.TABLE, mrec_s)
		s.player.linh_thach = 5000
		var lt_before: int = s.player.linh_thach
		var tr_before: float = float(s.db.peek_record("sects", str(srec.id)).get("treasury", 0.0))
		var envoy_r: Dictionary = s.sect_diplomacy_action(
			{"action": SectPolitics.DIPLOMACY_ACTION_ENVOY, "target_sect_id": str(other_s.id), "use_treasury_copay": true}
		)
		assert_true(bool(envoy_r.ok), "inline send_pact_envoy with use_treasury_copay ok: %s" % str(envoy_r))
		var s_cost_e: int = int(envoy_r.get("stone_cost", 0))
		if s_cost_e > 0:
			assert_true(bool(envoy_r.get("treasury_copay_used", false)), "treasury_copay_used true on envoy")
			assert_true(int(envoy_r.get("copay_lt", 0)) > 0, "sect treasury contributed co-pay")
			assert_eq(lt_before - s.player.linh_thach, int(envoy_r.get("player_lt", 0)), "player paid exact personal share")
			assert_near(tr_before - float(s.db.peek_record("sects", str(srec.id)).get("treasury", 0.0)), float(envoy_r.get("copay_lt", 0)), 1e-4, "sect treasury paid exact co-pay share")

	# 7. track_set_rumor
	var sets_list: Array = Array(s.gd.file("items_sets").get("sets", []))
	if not sets_list.is_empty():
		var first_set: Dictionary = sets_list[0] as Dictionary
		var sid_set: String = str(first_set.get("id", ""))
		var pcs: Array = ItemSets.pieces_of(s.gd, sid_set)
		if pcs.size() >= 2:
			s.db.add(
				"items",
				{"kind": "artifact", "named_id": str(pcs[0]), "template": str(pcs[0]), "name": "Relic 1", "owner_id": s.player.id}
			)
			var sr_res: Dictionary = s.track_set_rumor(sid_set)
			assert_true(bool(sr_res.ok), "track_set_rumor ok: %s" % str(sr_res))
			assert_eq(str(sr_res.get("set_id", "")), sid_set, "tracked expected set_id")
			assert_true(str(sr_res.get("text_key", "")).begins_with("ui.discovery."), "track_set_rumor localized text_key")
	s.shutdown()


func test_origin_clan_id_arrival_companions_and_corroborate_season_cost() -> void:
	var s := _make_session(2209, "gia_toc")
	var me: Dictionary = s.db.get_record("people", s.player.id)
	var cid: String = str(me.get("clan_id", ""))
	assert_true(cid != "", "gia_toc origin mints deterministic clan_id on player")
	assert_true(s.player.parent_id != "", "gia_toc spawns parent")
	var par: Dictionary = s.db.get_record("people", s.player.parent_id)
	assert_eq(str(par.get("clan_id", "")), cid, "parent shares deterministic clan_id")
	# Ensure sync_player() preserves clan_id.
	s.sync_player()
	assert_eq(str(s.db.get_record("people", s.player.id).get("clan_id", "")), cid, "sync_player preserves clan_id")

	# Traveling companion follows on travel().
	var comp_id: String = s.builds.create_person(
		s.rng, {"realm_index": 1, "stage": 0, "age": 22.0, "location_id": s.player.location_id}
	)
	Ties.add_pinned(s.gd, s.db, s.player.id, comp_id, "companion", Ties.now(s.db), true)
	var dest_id: String = ""
	for p in s.db.all("places"):
		if p is Dictionary and str((p as Dictionary).get("id", "")) != s.player.location_id:
			var cand: String = str((p as Dictionary).get("id", ""))
			if s.knowledge != null:
				s.knowledge.places[cand] = true
			if bool(s.preview_travel(cand, "ground").get("ok", false)):
				dest_id = cand
				break
	assert_true(dest_id != "", "found reachable travel destination")
	var tr: Dictionary = s.travel(dest_id, "ground")
	assert_true(bool(tr.ok), "travel ok: %s" % str(tr))
	assert_eq(str(s.db.peek_record("people", comp_id).get("location_id", "")), dest_id, "companion followed player to destination")
	assert_true(Array(tr.get("companions_moved", [])).has(comp_id), "companions_moved reports relocated companion")
	for _ev_c in 5:
		if s.has_pending_event():
			s.choose(0)
		elif s.has_pending_mercy():
			s.choose_mercy(false)
		else:
			break
	s.pending_event = {}
	s.pending_mercy = {}

	# Corroborate clue charges 0.15 season_time_used and returns accuracy_pct + witness_count + text_key/params.
	if s.knowledge != null:
		var reg_id: String = str(s.db.peek_record("places", s.player.location_id).get("region_id", ""))
		var clue_id: String = "clue_r2_test"
		s.knowledge.clues.append({
			"id": clue_id,
			"slot": "slot_r2_test",
			"region": reg_id,
			"kind": "ruin",
			"false": false,
			"quality": 0.65,
		})
		var wit_id: String = s.builds.create_person(
			s.rng, {"realm_index": 0, "stage": 0, "age": 30.0, "location_id": s.player.location_id}
		)
		var wit_rec: Dictionary = s.db.get_record("people", wit_id)
		wit_rec["attitude"] = 45
		s.db.put("people", wit_rec)
		var used_before: float = s.season_time_used
		var cor: Dictionary = s.corroborate_clue(clue_id, wit_id)
		assert_true(bool(cor.ok), "corroborate_clue ok: %s" % str(cor))
		assert_near(s.season_time_used - used_before, 0.15, 1e-4, "corroborate_clue charged 0.15 season_time_used")
		assert_true(int(cor.get("accuracy_pct", 0)) >= 62, "accuracy_pct reported")
		assert_eq(int(cor.get("witness_count", 0)), 1, "witness_count reported")
		assert_true(str(cor.get("text_key", "")).begins_with("ui.discovery."), "localized text_key returned")
		assert_true(cor.get("params", null) is Dictionary, "params dict returned")
	s.shutdown()


func test_seclusion_multi_pause_digest_dedup_completion_summary_and_heart_demon_wake() -> void:
	var s := _make_session(2210)
	s.player.linh_thach = 5000
	s.player.tam_ma = 20.0
	s.sync_player()
	var beg: Dictionary = s.multi_begin("closed_door", {"years": 2})
	assert_true(bool(beg.ok), "multi_begin closed_door ok: %s" % str(beg))

	# Step 2 seasons so elapsed_seasons >= 2 and seed a known WorldDB news event into digest_event_ids.
	var ev1_id: String = s.db.log_event(
		s.year, s.season, "npc_breakthrough", "Trần Lão Tổ đột phá Kết Đan!", [], [s.player.location_id], [], {"news": true}
	)
	s._multi_run["digest_event_ids"].append(ev1_id)
	s._multi_run["digest_all_unique_ids"][ev1_id] = true

	var st1: Dictionary = s.multi_step()
	assert_true(bool(st1.ok), "step 1 ok")
	# Cross Heart Demon threshold (>= 40) before step 2 to trigger heart_demon pause + intrusion.
	s.player.tam_ma = 45.0
	var st2: Dictionary = s.multi_step()
	assert_true(bool(st2.ok), "step 2 ok")
	assert_true(bool(st2.get("paused", false)), "paused on heart_demon wake")
	assert_eq(str(st2.get("stop_reason", "")), "heart_demon", "stop_reason is heart_demon")
	var wd: Dictionary = Dictionary(st2.get("wake_detail", {}))
	assert_eq(str(wd.get("recommended_action", "")), "meditate_heart_demon", "wake_detail recommends meditate_heart_demon")
	assert_true(float(wd.get("tam_ma", 0.0)) >= 40.0, "wake_detail carries tam_ma")
	assert_true(bool(wd.get("intrusion_fired", false)), "heart demon intrusion fired")
	var has_hd_ev: bool = false
	for ev in Array(st2.get("events", [])):
		if ev is Dictionary and str((ev as Dictionary).get("kind", "")) == "heart_demon_intrusion":
			has_hd_ev = true
			break
	assert_true(has_hd_ev, "heart_demon_intrusion event emitted")
	var emitted_pause1: Array = Array(Dictionary(st2.get("digest", {})).get("emitted_event_ids", []))
	assert_true(emitted_pause1.has(ev1_id), "ev1_id emitted in first pause digest")

	# Resume and finish remaining seasons; add a second distinct news event ev2_id.
	var cont: Dictionary = s.multi_continue()
	assert_true(bool(cont.ok), "multi_continue ok")
	var ev2_id: String = s.db.log_event(
		s.year, s.season, "sect_war", "Thanh Vân Tông khai chiến!", [], [s.player.location_id], [], {"news": true}
	)
	s._multi_run["digest_event_ids"].append(ev2_id)
	s._multi_run["digest_all_unique_ids"][ev2_id] = true

	var all_emitted: Array = emitted_pause1.duplicate()
	var final_step: Dictionary = {}
	for _k in 20:
		if s.has_pending_event():
			s.choose(0)
		if s.has_pending_mercy():
			s.choose_mercy(false)
		var r: Dictionary = s.multi_step()
		if bool(r.get("paused", false)):
			var p_em: Array = Array(Dictionary(r.get("digest", {})).get("emitted_event_ids", []))
			for peid in p_em:
				assert_false(all_emitted.has(peid), "no chronicle event id duplicated across pauses: %s" % str(peid))
				all_emitted.append(peid)
			if s.has_pending_event():
				s.choose(0)
			if s.has_pending_mercy():
				s.choose_mercy(false)
			s.multi_continue()
			continue
		if bool(r.get("done", false)):
			final_step = r
			break
	assert_false(final_step.is_empty(), "multi_step reached done")
	var final_emitted: Array = Array(Dictionary(final_step.get("digest", {})).get("emitted_event_ids", []))
	assert_false(final_emitted.has(ev1_id), "ev1_id is NEVER duplicated in final digest after pause/resume")
	for feid in final_emitted:
		assert_false(all_emitted.has(feid), "no chronicle event id duplicated in final digest: %s" % str(feid))
		all_emitted.append(feid)
	assert_eq(all_emitted.count(ev1_id), 1, "ev1_id emitted exactly once across entire multi-pause retreat")
	assert_eq(all_emitted.count(ev2_id), 1, "ev2_id emitted exactly once across entire multi-pause retreat")
	var csum: Dictionary = Dictionary(final_step.get("completion_summary", {}))
	assert_true(csum.has("tu_vi_gained"), "completion_summary has tu_vi_gained")
	assert_true(csum.has("tu_vi_overflow"), "completion_summary has tu_vi_overflow")
	assert_true(csum.has("stages_gained"), "completion_summary has stages_gained")
	assert_true(int(csum.get("unique_world_events", 0)) >= 2, "completion_summary counts unique_world_events across pauses")
	s.shutdown()


func test_shadow_market_auction_jump_proxy_reattune_burn_life_and_open_abode_flight() -> void:
	var s := _make_session(2211)
	s.player.linh_thach = 50000
	s.sync_player()

	# 1. Shadow market fence_shadow_item & buy_shadow_lot at a Hắc Thị hub.
	var bm_hubs: Array = Array(s.gd.file(WorldEconomy.FILE).get("black_markets", {}).get("hubs", []))
	var bm_place_id: String = ""
	if not bm_hubs.is_empty():
		var hub: Dictionary = bm_hubs[0] as Dictionary
		var pl: Dictionary = s.db.get_record("places", s.player.location_id)
		pl["black_market_hub_id"] = str(hub.get("id", ""))
		pl["kind"] = "black_market"
		s.db.put("places", pl)
		bm_place_id = s.player.location_id
	if bm_place_id != "":
		var lots: Array = s.market.shadow_showcase_lots(bm_place_id, s.year, s.season, s.seed_value)
		if not lots.is_empty():
			var lot_id: String = str((lots[0] as Dictionary).get("lot_id", ""))
			var buy_r: Dictionary = s.buy_shadow_lot(lot_id, {"scandal_roll_override": 1.0})
			assert_true(bool(buy_r.ok), "buy_shadow_lot ok: %s" % str(buy_r))
			var bought_iid: String = str(buy_r.get("item_id", ""))
			assert_true(bought_iid != "", "buy_shadow_lot returned item_id")
			var fence_r: Dictionary = s.fence_shadow_item(bought_iid, {"confirm_shortfall": true, "scandal_roll_override": 1.0})
			assert_true(bool(fence_r.ok), "fence_shadow_item ok: %s" % str(fence_r))
			assert_true(int(fence_r.get("paid", 0)) > 0, "fence_shadow_item paid conserved stones")

	# 2. Auction jump bid & proxy bid wrappers exist and validate cleanly through MoneyLedger.
	var j_fail: Dictionary = s.auction_jump_bid("nonexistent_auc", 0.15)
	assert_false(bool(j_fail.ok), "auction_jump_bid rejects invalid auction cleanly")
	var p_fail: Dictionary = s.auction_proxy_bid("nonexistent_auc", 500)
	assert_false(bool(p_fail.ok), "auction_proxy_bid rejects invalid auction cleanly")

	# 3. reattune_masterwork_art wrapper validates cleanly on Grade 3+ artifact or refuses lower grade.
	var low_art: Dictionary = s.items.artifact(s.rng, 0, 1)
	low_art["owner_id"] = s.player.id
	var low_id: String = s.db.add("items", low_art)
	var re_fail: Dictionary = s.reattune_masterwork_art(low_id)
	assert_false(bool(re_fail.ok), "reattune_masterwork_art refuses sub-Grade-3 artifact cleanly")

	# 4. open_abode at truc_co selects flight mode over ground when flight is faster.
	s.player.realm_index = 1
	s.player.stage = 0
	s.player.linh_thach = 50000
	s.sync_player()
	var tg: TravelGrid = TravelGrid.of(s.gd)
	var here: Dictionary = s.db.get_record("places", s.player.location_id)
	if s.knowledge != null and here.has("tile") and tg.errors.is_empty():
		var hx: int = int(here.tile[0])
		var hy: int = int(here.tile[1])
		var target_tile := Vector2i(-1, -1)
		for dx in range(-4, 5):
			for dy in range(-4, 5):
				if abs(dx) + abs(dy) < 2:
					continue
				var cand := Vector2i(hx + dx, hy + dy)
				if not tg.passable(cand):
					continue
				if not s.db.find("places", func(p): return p.has("tile") and int(p.tile[0]) == cand.x and int(p.tile[1]) == cand.y).is_empty():
					continue
				var grid := ContinentGrid.from_continent(s.gd)
				var q0: Dictionary = grid.part_qi(cand.x, cand.y, 0)
				if q0.is_empty():
					continue
				target_tile = cand
				break
			if target_tile.x >= 0:
				break
		if target_tile.x >= 0:
			var ab_r: Dictionary = s.open_abode(target_tile.x, target_tile.y)
			assert_true(bool(ab_r.ok), "open_abode ok: %s" % str(ab_r))
			assert_eq(str(ab_r.get("travel_mode", "")), "flight", "open_abode uses unlocked flight mode at truc_co")
	s.shutdown()


func test_lane_r4_post_fix_regressions() -> void:
	var s := _make_session(2215)

	# 1. F-P1-6 / Opus N1: thien_xu_heat + thien_xu_heat_last_decay_year preserved across sync_player(),
	# and _yearly() does NOT duplicate-decay (WorldEconomy / Market.decay_thien_xu_heat_record is the single decay path).
	var p_rec: Dictionary = s.db.get_record("people", s.player.id)
	p_rec["thien_xu_heat"] = 3
	p_rec["thien_xu_heat_last_decay_year"] = s.year
	s.db.put("people", p_rec)
	s.sync_player()
	assert_eq(int(s.db.peek_record("people", s.player.id).get("thien_xu_heat", 0)), 3, "sync_player preserves thien_xu_heat")
	assert_eq(
		int(s.db.peek_record("people", s.player.id).get("thien_xu_heat_last_decay_year", 0)),
		s.year,
		"sync_player preserves thien_xu_heat_last_decay_year"
	)
	s._yearly()
	assert_eq(
		int(s.db.peek_record("people", s.player.id).get("thien_xu_heat", 0)),
		3,
		"_yearly does not duplicate-decay thien_xu_heat (single WorldEconomy decay contract)"
	)

	# 2. Swarm P1-1 + Codex NEW-P2-10: corroborate_clue & track_set_rumor enforce season cap.
	s.season_time_used = 0.95
	s.player.season_time_used = 0.95
	if s.knowledge != null:
		var reg_id: String = str(s.db.peek_record("places", s.player.location_id).get("region_id", ""))
		s.knowledge.clues.append({"id": "clue_cap_r4", "slot": "slot_cap_r4", "region": reg_id, "kind": "ruin", "false": false, "quality": 0.6})
		var wit_id: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 0, "age": 30.0, "location_id": s.player.location_id})
		var wit_r: Dictionary = s.db.get_record("people", wit_id)
		wit_r["attitude"] = 40
		s.db.put("people", wit_r)
		var cor_cap: Dictionary = s.corroborate_clue("clue_cap_r4", wit_id)
		assert_false(bool(cor_cap.ok), "corroborate_clue refuses when remaining season time is insufficient")
		assert_eq(str(cor_cap.get("reason", "")), "insufficient_season_time", "corroborate_clue returns insufficient_season_time")
		var sets_list: Array = Array(s.gd.file("items_sets").get("sets", []))
		if not sets_list.is_empty():
			var first_set: Dictionary = sets_list[0] as Dictionary
			var sid_set: String = str(first_set.get("id", ""))
			var pcs: Array = ItemSets.pieces_of(s.gd, sid_set)
			if pcs.size() >= 2:
				s.db.add("items", {"kind": "artifact", "named_id": str(pcs[0]), "template": str(pcs[0]), "name": "Relic Cap", "owner_id": s.player.id})
				var set_cap: Dictionary = s.track_set_rumor(sid_set)
				assert_false(bool(set_cap.ok), "track_set_rumor enforces season cap")
				assert_eq(str(set_cap.get("reason", "")), "insufficient_season_time", "track_set_rumor returns insufficient_season_time")
	s.season_time_used = 0.0
	s.player.season_time_used = 0.0

	# 3. Opus P3-7: DaoDoTree.can_allocate errors map to ui.dao_do.* with zero CLI prose.
	s.player.tree_points = 5
	var unconnected_nid: int = -1
	for nid_v in s.tree.nodes.keys():
		var nid_i: int = int(nid_v)
		if not s.player.tree_nodes.has(nid_i):
			var chk_u: Dictionary = s.tree.can_allocate(s.player, nid_i, s.gd)
			if not bool(chk_u.ok) and str(chk_u.get("reason", "")).contains("not connected"):
				unconnected_nid = nid_i
				break
	assert_true(unconnected_nid >= 0, "found unconnected Dao Do node")
	var plan_err: Dictionary = s.allocate_dao_do_plan([unconnected_nid], [])
	assert_false(bool(plan_err.ok), "unconnected node rejected")
	assert_eq(str(plan_err.get("text_key", "")), "ui.dao_do.err_not_connected", "mapped to ui.dao_do.err_not_connected")
	for ln_e in Array(plan_err.get("lines", [])):
		assert_false(str(ln_e).contains("tree go"), "no CLI 'tree go' text leaked into UI lines")

	# 4. Codex NEW-P3-03: rejected set_diagram_preset does not mutate saved layouts.
	var kd_before: Array = s.player.known_diagrams.duplicate(true)
	var bad_diag: Dictionary = s.set_diagram_preset("foreseen", "nonexistent_diagram_r4", true)
	assert_false(bool(bad_diag.ok), "unknown diagram rejected")
	assert_eq(s.player.known_diagrams, kd_before, "rejected set_diagram_preset leaves known_diagrams saved layouts untouched")

	# 5. Codex NEW-P2-08: prepaid beast feed seasons are subtracted from seclusion upkeep estimate.
	var b_id: String = s.db.add("people", {
		"name": "Prepaid Beast",
		"is_beast": true,
		"species_id": "hoa_ho",
		"owner_id": s.player.id,
		"alive": true,
		"realm_index": 0,
		"stage": 0,
		"location_id": s.player.location_id,
		"loyalty": 60,
		"prepaid_feed_seasons": 4,
	})
	var upk_prepaid: Dictionary = _SessionMultiRunner.estimate_next_season_upkeep(s, 2)
	assert_eq(int(Dictionary(upk_prepaid.get("streams", {})).get("beasts", -1)), 0, "prepaid beast feed yields 0 projected beast upkeep")
	s.db.remove("people", b_id)

	# 6. Swarm P1-16: meditate_heart_demon enforces safe seclusion location and uses CaveAbode.grade_of(home_rec).
	var wild_id: String = ""
	for raw_p in s.db.all("places"):
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			var pid_w: String = str(pd.get("id", ""))
			if pid_w != "" and pid_w != s.player.home_id and str(pd.get("kind", "")) in ["wild", "ruin", "secret_realm", "forest", "mountain"]:
				wild_id = pid_w
				break
	if wild_id != "":
		var orig_loc: String = s.player.location_id
		s.player.location_id = wild_id
		if not s.is_safe_seclusion_location():
			var med_fail: Dictionary = s.meditate_heart_demon()
			assert_false(bool(med_fail.ok), "meditate_heart_demon refuses unsafe wilderness location")
			assert_eq(str(med_fail.get("reason", "")), "unsafe_seclusion_location", "returns unsafe_seclusion_location")
		s.player.location_id = orig_loc

	# 7. Swarm P0-7: preview_pure_arena_odds reports pure_arena=true, exclude_consumables=true, lay=false.
	var rival_id: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 1, "age": 25.0, "location_id": s.player.location_id})
	var pa_odds: Dictionary = s.preview_pure_arena_odds(rival_id, 4)
	assert_true(bool(pa_odds.get("pure_arena", false)), "preview_pure_arena_odds marks pure_arena")
	assert_true(bool(pa_odds.get("exclude_consumables", false)), "preview_pure_arena_odds marks exclude_consumables")
	assert_false(bool(pa_odds.get("lay", true)), "preview_pure_arena_odds sets lay=false")

	s.shutdown()


func test_lane_f2_pre_commit_session_regressions() -> void:
	var s := _make_session(2220)

	# 1. F-P1-2 / Codex NEW-P1-02: tong_chu with ONLY 50% personal LT executes sect diplomacy with co-pay cleanly.
	var sects: Array = s.db.all("sects")
	if sects.size() >= 2:
		var srec: Dictionary = (sects[0] as Dictionary).duplicate(true)
		var other_s: Dictionary = (sects[1] as Dictionary).duplicate(true)
		srec["leader_id"] = s.player.id
		srec["status"] = "active"
		srec["treasury"] = 5000.0
		srec["treasury_baseline"] = 5000.0
		srec["sovereign_copay_next_season"] = -1
		srec["relation"] = {str(other_s.id): "peace"}
		srec["wars"] = []
		other_s["status"] = "active"
		other_s["wars"] = []
		s.db.put("sects", srec)
		s.db.put("sects", other_s)
		s.player.sect_id = str(srec.id)
		s.player.sect_rank = "tong_chu"
		var mrec_s: Dictionary = s.sect_members.record(str(srec.id), s.player.id)
		mrec_s["contribution"] = 5000
		mrec_s["standing"] = 50.0
		s.db.put(SectMembers.TABLE, mrec_s)
		var costs: Dictionary = SectPolitics.diplomacy_costs(s.gd, SectPolitics.DIPLOMACY_ACTION_ENVOY, s.player)
		var total_cost: int = int(costs.get("stone_cost", 0))
		if total_cost >= 2:
			var quote: Dictionary = SectPolitics.sovereign_treasury_copay_quote(s.gd, s.db, s.player, total_cost, s.season_index())
			assert_true(bool(quote.get("eligible", false)), "tong_chu eligible for treasury co-pay")
			var half_lt: int = int(quote.get("player_lt", total_cost))
			assert_true(half_lt < total_cost, "co-pay personal share is strictly less than 100% upfront cost")
			s.player.linh_thach = half_lt
			s.sync_player()
			var env_r: Dictionary = s.sect_diplomacy_action(
				{"action": SectPolitics.DIPLOMACY_ACTION_ENVOY, "target_sect_id": str(other_s.id), "use_treasury_copay": true}
			)
			assert_true(bool(env_r.ok), "tong_chu with only 50% personal LT executes envoy with co-pay: %s" % str(env_r))
			assert_true(bool(env_r.get("treasury_copay_used", false)), "treasury_copay_used true")
			assert_eq(s.player.linh_thach, 0, "exact personal share spent")

	# 2. F-P1-4 / Swarm NEW P1-1: Blood-Feud Ambush uses 'text' (not 'body'), 'than_hon' (not 'than_phap'),
	# and commits cooldown ONLY when scheduled or early-detected!
	s.pending_event = {}
	s.pending_mercy = {}
	s.player.interaction_flags.erase("feud_ambush_cooldown_until")
	s.player.thien_phu["than_hon"] = 40
	var dest_pl: Dictionary = s.db.peek_record("places", s.player.location_id)
	var feuder_id: String = s.builds.create_person(
		s.rng, {"realm_index": 0, "stage": 1, "age": 26.0, "location_id": s.player.location_id}
	)
	Ties.set_feud(s.gd, s.db, feuder_id, s.player.id, s.season_index())
	# Ensure no alarm array or active companion blocks ambush detection.
	for raw_t in s.db.ties_of(s.player.id):
		if raw_t is Dictionary and Dictionary((raw_t as Dictionary).get("pin", {})).has("companion"):
			var td: Dictionary = (raw_t as Dictionary).duplicate(true)
			(td["pin"] as Dictionary).erase("companion")
			s.db.put(Ties.TABLE, td)
	# Advance seasons until keyed RNG hits feud ambush (or check deterministically within 40 seasons).
	var scheduled_amb: Dictionary = {}
	for _step in 40:
		s.pending_event = {}
		s.player.interaction_flags.erase("feud_ambush_cooldown_until")
		var l_arr: Array = []
		var lm_arr: Array = []
		var asoc: Dictionary = s._handle_arrival_social_events(s.player.location_id, dest_pl, "", l_arr, lm_arr)
		var fa: Dictionary = Dictionary(asoc.get("feud_ambush", {}))
		if bool(fa.get("encounter_scheduled", false)):
			scheduled_amb = fa
			break
		s.season = (s.season + 1) % 4
		if s.season == 0:
			s.year += 1
	assert_false(scheduled_amb.is_empty(), "feud vendetta ambush scheduled with default starter preset")
	assert_true(s.has_pending_event(), "ambush created pending_event")
	assert_true(str(s.pending_event.get("text", "")) != "", "ambush pending_event uses 'text' (not 'body')")
	assert_false(s.pending_event.has("body"), "ambush pending_event omits legacy 'body' key")
	var chs: Array = Array(s.pending_event.get("choices", []))
	assert_eq(chs.size(), 2, "ambush event has 2 choices")
	assert_eq(str(Dictionary((chs[1] as Dictionary).get("check", {})).get("stat", "")), "than_hon", "Slip Away uses real stat 'than_hon'")
	assert_true(
		int(s.player.interaction_flags.get("feud_ambush_cooldown_until", -1)) > s.season_index(),
		"cooldown committed after ambush scheduled"
	)
	# If an event is ALREADY pending, ambush must NOT commit cooldown!
	s.player.interaction_flags.erase("feud_ambush_cooldown_until")
	var l_arr2: Array = []
	var lm_arr2: Array = []
	var blocked_asoc: Dictionary = s._handle_arrival_social_events(s.player.location_id, dest_pl, "", l_arr2, lm_arr2)
	var blocked_fa: Dictionary = Dictionary(blocked_asoc.get("feud_ambush", {}))
	if bool(blocked_fa.get("triggered", false)) and not bool(blocked_fa.get("detected_early", false)):
		assert_false(bool(blocked_fa.get("encounter_scheduled", true)), "ambush not scheduled while another event is pending")
		assert_false(s.player.interaction_flags.has("feud_ambush_cooldown_until"), "cooldown NOT committed when ambush failed to schedule")
	s.pending_event = {}

	# 3. F-P1-5 / Swarm NEW P1-3: track_set_rumor preserves {set, piece, venue, region, holder_kind} params.
	var sets_list: Array = Array(s.gd.file("items_sets").get("sets", []))
	if not sets_list.is_empty():
		var first_set: Dictionary = sets_list[0] as Dictionary
		var sid_set: String = str(first_set.get("id", ""))
		var pcs: Array = ItemSets.pieces_of(s.gd, sid_set)
		if pcs.size() >= 2:
			s.player.linh_thach = 5000
			s.db.add(
				"items",
				{"kind": "artifact", "named_id": str(pcs[0]), "template": str(pcs[0]), "name": "Relic F2", "owner_id": s.player.id}
			)
			var sr_r: Dictionary = s.track_set_rumor(sid_set)
			assert_true(bool(sr_r.ok), "track_set_rumor ok: %s" % str(sr_r))
			var sp_d: Dictionary = Dictionary(sr_r.get("params", {}))
			assert_true(sp_d.has("set") and sp_d.has("piece") and sp_d.has("venue") and sp_d.has("region"), "set rumor params preserve {set, piece, venue, region}")
			assert_false(sp_d.has("set_name"), "legacy set_name key not injected")

	# 4. Opus N6: Mastery failure returns localized ui.dao_do.err_mastery_* text_key + params.
	var m_err: Dictionary = s.allocate_dao_do_plan([], [{"cluster_id": 999999, "mastery_id": "nonexistent"}])
	assert_false(bool(m_err.ok), "invalid mastery rejected")
	assert_true(str(m_err.get("text_key", "")).begins_with("ui.dao_do.err_mastery_"), "mastery error mapped to ui.dao_do.err_mastery_*")
	assert_true(m_err.get("params", null) is Dictionary, "mastery error includes params dict")

	# 5. Swarm P3-3: scavenge_ruin crossing a minor stage emits minor_stage_up event & line_meta.
	s.player.realm_index = 0
	s.player.stage = 0
	s.player.level = 3
	s.player.level_peak = 3
	s.player.tu_vi = maxf(0.0, CultivationRules.level_requirement(s.player, s.gd) - 1.0)
	s.sync_player()
	var ruin_pl: Dictionary = s.db.get_record("places", s.player.location_id)
	ruin_pl["npc_ruin"] = true
	ruin_pl["ruin_season"] = maxi(0, s.season_index() - 10)
	ruin_pl["ruin_cache"] = {
		"scavenged": false,
		"scavenged_by": "",
		"original_owner_id": "p_dead_f2",
		"original_owner_name": "Cổ Tu F2",
		"original_realm_index": 2,
		"dominant_element": "moc",
		"aged_herbs": [],
		"array_remnant": {},
		"relic_note": {"title": "Cổ Tu Ngọc Giản", "tu_vi_bonus": 250.0, "has_material_relic": false},
	}
	s.db.put("places", ruin_pl)
	var scav_r: Dictionary = s.scavenge_ruin()
	assert_true(bool(scav_r.ok), "scavenge_ruin ok")
	assert_true(int(scav_r.get("stages_gained", 0)) >= 1, "scavenge_ruin reports stages_gained")
	var has_scav_msu: bool = false
	for ev in Array(scav_r.get("events", [])):
		if ev is Dictionary and str((ev as Dictionary).get("kind", "")) == "minor_stage_up":
			has_scav_msu = true
			break
	assert_true(has_scav_msu, "scavenge_ruin emits minor_stage_up event")

	s.shutdown()

