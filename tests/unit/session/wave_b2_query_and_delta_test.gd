extends DaoTestSuite
## Wave B — Lane B2 unit tests:
## 1) serialize_fight_view() complete autopsy DTO + HIT autopsy fields + autopsy_summary
## 2) fight_prep_context() Foreseen War Room DTO (enemy_intel w/ secrecy, companions, formation_presets)
## 3) diagram_view() real formation_power_pct + node_warnings; SideTree built-sheet parity
## 4) combat_sustain_telemetry(), build_delta() (Dao Do plan & equip swap), ItemCard._build_compare(),
##    and 24-fight benchmark_vs_reference() caching & determinism
## 5) continental_auctions_view(), net_arbitrage_view() (realized net vs fake gross), travel-aware
##    quest slack, debunked-clue fix, ascension_preview() w/ live Sanctuary, tribulation_loadout_warnings(),
##    sect_pavilion_and_treasury(), sect_politics_detail(), active_evergreen_cycles(), great_wonders_ledger()
## Plus strict ADR-0006 zero-mutation assertions (to_dict() & rng.state bit-identical).

const _QueryMarket := preload("res://src/gameplay/session/query_market.gd")
const _QueryGreatProjects := preload("res://src/gameplay/session/query_great_projects.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")


func _make_session() -> Dictionary:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.year = 1260
	s.season = 1
	s.db = WorldDB.new()
	var reg_a: String = s.db.add("regions", {"name": "Thanh Châu", "continent_id": 1, "places": []})
	var reg_b: String = s.db.add("regions", {"name": "Huyền Châu", "continent_id": 2, "places": []})
	var reg_c: String = s.db.add("regions", {"name": "Xích Châu", "continent_id": 3, "places": []})

	var pl_a: String = s.db.add(
		"places",
		{
			"name": "Thanh Vân Thành",
			"kind": "city",
			"type": "city",
			"market": true,
			"region_id": reg_a,
			"continent_id": 10,
			"density": 1.4,
			"danger": 1,
			"links": [],
		}
	)
	var pl_b: String = s.db.add(
		"places",
		{
			"name": "Huyền Ngọc Thành",
			"kind": "city",
			"type": "city",
			"market": true,
			"region_id": reg_b,
			"continent_id": 20,
			"density": 1.3,
			"danger": 1,
			"links": [],
		}
	)
	var pl_c: String = s.db.add(
		"places",
		{
			"name": "Xích Diễm Thành",
			"kind": "city",
			"type": "city",
			"market": true,
			"region_id": reg_c,
			"continent_id": 30,
			"density": 1.5,
			"danger": 2,
			"links": [],
		}
	)
	var pl_closed: String = s.db.add(
		"places",
		{
			"name": "Phong Bế Bí Cảnh",
			"kind": "secret_realm",
			"open": false,
			"region_id": reg_c,
			"links": [],
		}
	)
	# Wire bidirectional travel links
	var pa_rec: Dictionary = s.db.get_record("places", pl_a)
	pa_rec["links"] = [{"to": pl_b, "seasons": 1.0, "mode": "road"}, {"to": pl_c, "seasons": 2.0, "mode": "road"}]
	s.db.put("places", pa_rec)
	var pb_rec: Dictionary = s.db.get_record("places", pl_b)
	pb_rec["links"] = [{"to": pl_a, "seasons": 1.0, "mode": "road"}, {"to": pl_c, "seasons": 1.0, "mode": "road"}]
	s.db.put("places", pb_rec)
	var pc_rec: Dictionary = s.db.get_record("places", pl_c)
	pc_rec["links"] = [{"to": pl_a, "seasons": 2.0, "mode": "road"}, {"to": pl_b, "seasons": 1.0, "mode": "road"}]
	s.db.put("places", pc_rec)

	var ra_rec: Dictionary = s.db.get_record("regions", reg_a)
	ra_rec["places"] = [pl_a]
	s.db.put("regions", ra_rec)
	var rb_rec: Dictionary = s.db.get_record("regions", reg_b)
	rb_rec["places"] = [pl_b]
	s.db.put("regions", rb_rec)
	var rc_rec: Dictionary = s.db.get_record("regions", reg_c)
	rc_rec["places"] = [pl_c, pl_closed]
	s.db.put("regions", rc_rec)

	var p := TestFixtures.character({"hoa": 75.0, "kim": 70.0}, 65)
	p.id = "p_b2_hero"
	p.name = "Lâm Thanh"
	p.is_player = true
	p.location_id = pl_a
	p.home_id = pl_a
	p.realm_index = 2
	p.stage = 1
	p.level = 30
	p.level_peak = 30
	p.linh_thach = 50000
	var start_id: int = s.tree.start_of_character(p)
	if start_id >= 0:
		p.tree_nodes = [start_id]
	p.tree_points = 5
	# Give the player a real technique with combat arts
	var tech_ids: Array = gd.file("cultivation_techniques").get("templates", []).map(func(t): return str(t.id))
	if not tech_ids.is_empty():
		var tid: String = str(tech_ids[0])
		var tdef: Dictionary = gd.tech_template(tid)
		p.techniques[tid] = {"def": tdef, "layer": 4, "mastery": 100.0}
		p.main_tech = tid
	s.player = p
	s.db.put("people", p.to_dict())

	var foe := TestFixtures.character({"thuy": 70.0, "moc": 55.0}, 60)
	foe.id = "p_b2_foe"
	foe.name = "Hắc Y Khách"
	foe.is_player = false
	foe.location_id = pl_a
	foe.home_id = pl_a
	foe.realm_index = 2
	foe.stage = 0
	foe.level = 25
	if not tech_ids.is_empty():
		var tid2: String = str(tech_ids[mini(1, tech_ids.size() - 1)])
		foe.techniques[tid2] = {"def": gd.tech_template(tid2), "layer": 3, "mastery": 80.0}
		foe.main_tech = tid2
	var foe_d: Dictionary = foe.to_dict()
	foe_d["is_player"] = false
	s.db.put("people", foe_d)

	s.knowledge = MapKnowledge.new()
	s.knowledge.places[pl_a] = true
	s.knowledge.places[pl_b] = true
	s.knowledge.places[pl_c] = true
	s._wire()
	return {
		"session": s,
		"reg_a": reg_a,
		"reg_b": reg_b,
		"reg_c": reg_c,
		"pl_a": pl_a,
		"pl_b": pl_b,
		"pl_c": pl_c,
		"pl_closed": pl_closed,
		"foe_id": foe.id,
	}


func _snapshot_state(s: GameSession) -> Array:
	return [JSON.stringify(s.to_dict(), "", false, true), s.rng.state]


func _assert_unmutated(s: GameSession, snap: Array, label: String) -> void:
	var after_dict: String = JSON.stringify(s.to_dict(), "", false, true)
	assert_eq(after_dict, str(snap[0]), "%s must leave session.to_dict() bit-identical" % label)
	assert_eq(s.rng.state, int(snap[1]), "%s must leave session.rng.state bit-identical" % label)


# =============================================================================
# 1. serialize_fight_view() Complete Autopsy DTO
# =============================================================================
func test_serialize_fight_view_complete_autopsy_and_hit_fields() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var foe_c: Character = Character.from_dict(s.db.peek_record("people", str(ctx.foe_id)))
	var sh_a: StatSheet = s.sheet()
	var sh_b: StatSheet = StatSheet.build(foe_c, s.gd, s.db, s.tree)
	var prof_a: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, sh_a)
	var prof_b: FighterProfile = FighterCompiler.compile(foe_c, s.gd, s.db, sh_b)

	var r := FightResult.new()
	r.winner = FightResult.Winner.B
	r.ending = FightResult.Ending.KNOCKOUT
	r.t_ms = 24500
	r.seconds = 24.5
	r.deciding_layer = 2
	r.talisman_usages = {"A": {"fire_tal": 2}, "B": {}}
	r.talisman_non_fire_reasons = {"A": {"guard_tal": "guard_false"}, "B": {}}
	r.phu_bao_charges_used = {"A": 1, "B": 0}
	r.blood_essence_hp_paid = {"A": 120.0, "B": 0.0}
	r.life_costs = {"A": 3.5, "B": 0.0}
	r.art_miss_summary = {
		"A": {
			"iron-spark": {"first_t_ms": 6000, "first_reason": "insufficient_qi", "by_reason": {"insufficient_qi": 3}}
		},
		"B": {},
	}
	r.a_end = FighterEnd.new()
	r.a_end.health = 0.0
	r.a_end.health_max = 1000.0
	r.a_end.linh_luc = 12.0
	r.a_end.linh_luc_base = 800.0
	r.a_end.down = true
	r.a_end.dry_at_ms = 14200
	r.a_end.fatigue = 85.0
	r.a_end.ward_paid = 210.0
	r.b_end = FighterEnd.new()
	r.b_end.health = 450.0
	r.b_end.health_max = 1000.0
	r.b_end.linh_luc = 300.0
	r.b_end.linh_luc_base = 800.0
	r.b_end.down = false
	r.b_end.dry_at_ms = -1

	var hit_row := FightLogRow.new()
	hit_row.kind = FightLogRow.Kind.HIT
	hit_row.t_ms = 4000
	hit_row.side = "B"
	hit_row.art_id = &"iron-spark"
	hit_row.hit_kind = &"art"
	hit_row.values = PackedFloat64Array([150.0, 90.0, 910.0, 750.0, 1000.0, 760.0, 1.0, 40.0, 20.0, 15.0])
	hit_row.is_crit = true
	hit_row.ward_sh = 40.0
	hit_row.body_sh = 20.0
	hit_row.ward_drain = 15.0

	var evade_row := FightLogRow.new()
	evade_row.kind = FightLogRow.Kind.EVADE
	evade_row.t_ms = 5000
	evade_row.side = "B"
	evade_row.other = "A"
	evade_row.art_id = &"basic"
	evade_row.hit_kind = &"basic"

	r.log_rows = [hit_row, evade_row]

	var snap := _snapshot_state(s)
	var dto: Dictionary = GameQuery.serialize_fight_view(s, s.player, foe_c, prof_a, prof_b, sh_a, sh_b, r)
	_assert_unmutated(s, snap, "serialize_fight_view")

	assert_true(bool(dto.ok))
	assert_eq(int(dto.deciding_layer), 2)
	assert_eq(int(Dictionary(dto.talisman_usages.A).get("fire_tal", 0)), 2)
	assert_eq(str(Dictionary(dto.talisman_non_fire_reasons.A).get("guard_tal", "")), "guard_false")
	assert_eq(int(dto.phu_bao_charges_used.A), 1)
	assert_near(float(dto.blood_essence_hp_paid.A), 120.0, 1e-6)
	assert_near(float(dto.life_costs.A), 3.5, 1e-6)
	assert_true(Dictionary(dto.art_miss_summary.A).has("iron-spark"))

	assert_eq(int(dto.a_end.dry_at_ms), 14200)
	assert_eq(str(dto.a_end.end_cause), "knockout_down")
	assert_eq(str(dto.b_end.end_cause), "knockout_win")
	assert_near(float(dto.b_end.health), 450.0, 1e-6)

	var row0: Dictionary = dto.rows[0]
	assert_eq(Array(row0.values).size(), 10, "existing values array preserved untouched")
	assert_true(bool(row0.is_crit), "HIT row carries is_crit")
	assert_near(float(row0.ward_sh), 40.0, 1e-6, "HIT row carries ward_sh")
	assert_near(float(row0.body_sh), 20.0, 1e-6, "HIT row carries body_sh")
	assert_near(float(row0.ward_drain), 15.0, 1e-6, "HIT row carries ward_drain")

	var aut: Dictionary = dto.autopsy_summary
	assert_eq(int(aut.dry_at_ms), 14200)
	assert_near(float(aut.total_fatigue_damage), 85.0, 1e-6)
	assert_eq(int(aut.evade_count), 1)
	assert_near(float(aut.ward_qi_absorbed), 40.0, 1e-6)
	assert_eq(str(aut.first_missed_art.art_id), "iron-spark")
	assert_eq(str(aut.first_missed_art.reason), "insufficient_qi")
	s.shutdown()


# =============================================================================
# 2. fight_prep_context() Foreseen War Room DTO + Boss Secrecy
# =============================================================================
func test_fight_prep_context_enemy_intel_companions_presets_and_boss_secrecy() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var gd: GameData = s.gd

	# Add a loyal Spirit Beast and a non-dormant Insect Colony
	var beast_id: String = s.db.add(
		"people",
		{
			"name": "Hỏa Vũ Hạc",
			"nickname": "Tiểu Hạc",
			"alive": true,
			"is_beast": true,
			"owner_id": s.player.id,
			"realm_index": 2,
			"stage": 0,
			"loyalty": 80,
			"is_natal": true,
			"active_in_combat": true,
			"species": "crane",
			"element": "hoa",
			"location_id": s.player.location_id,
		}
	)
	s.player.beasts.append(beast_id)
	var sp_ids: Array = Dictionary(gd.file("creatures_linh_trung").get("species", {})).keys()
	if not sp_ids.is_empty():
		s.player.insect_colonies.append(
			{
				"id": "col_1",
				"species_id": str(sp_ids[0]),
				"tier": 1,
				"count": 40,
				"mode": "maintain",
				"deploy_count": 20,
			}
		)
	# Give the player a known formation diagram
	var diags: Array = Array(Diagrams.cfg(gd).get("diagrams", []))
	if not diags.is_empty():
		var did: String = str(diags[0].id)
		s.player.known_diagrams.append({"id": did, "level": 2})
		s.player.diagram_preset_foreseen = {"id": did, "level": 2, "placement": [], "lay": true}

	s.pending_event = {
		"id": "ev_prep_test",
		"title": "Đấu pháp",
		"npc_id": str(ctx.foe_id),
		"choices": [
			{
				"label": "Giao chiến",
				"check": {"type": "combat", "enemy": str(ctx.foe_id), "situation": "foreseen"},
			}
		],
	}
	var snap := _snapshot_state(s)
	var fp: Dictionary = GameQuery.fight_prep_context(s, 0)
	_assert_unmutated(s, snap, "fight_prep_context visible enemy")

	var intel: Dictionary = fp.enemy_intel
	assert_true(bool(intel.available), "visible NPC enemy intel available")
	assert_false(bool(intel.boss_secrecy_preserved), "visible NPC is not secret")
	assert_eq(int(intel.realm_index), 2)
	var layers: Dictionary = intel.offense_layers
	assert_near(float(layers.body_pct) + float(layers.qi_pct) + float(layers.soul_pct), 100.0, 0.2)
	assert_false(Array(intel.dominant_elements).is_empty(), "dominant elements populated")

	var comps: Dictionary = fp.companions
	assert_eq(Array(comps.beasts).size(), 1, "active beast exposed in fight_prep_context")
	assert_true(bool(comps.beasts[0].active))
	assert_eq(int(comps.beasts[0].loyalty), 80)
	assert_true(float(comps.beasts[0].f6_loss_risk_pct) > 0.0, "F6 beast loss risk % computed")
	if not sp_ids.is_empty():
		assert_eq(Array(comps.swarms).size(), 1, "insect colony exposed in fight_prep_context")
		assert_true(float(comps.swarms[0].attrition_risk_pct) > 0.0, "F6 swarm attrition risk % computed")

	var presets: Array = Array(fp.formation_presets)
	assert_true(presets.size() >= 2, "formation_presets includes Plain Row + known diagram")
	assert_eq(str(presets[0].id), "", "Plain Row preset first")

	# Now verify strict boss secrecy on hidden / tribulation enemy!
	var secret_id: String = s.db.add(
		"people",
		{
			"name": "Cửu Thiên Lôi Kiếp Sứ",
			"alive": true,
			"hidden_boss": true,
			"realm_index": 4,
			"stage": 3,
		}
	)
	s.pending_event = {
		"id": "ev_secret_boss",
		"title": "Thiên Kiếp",
		"is_tribulation": true,
		"choices": [
			{"label": "Độ kiếp", "check": {"type": "combat", "enemy": secret_id, "situation": "foreseen"}}
		],
	}
	var snap_sec := _snapshot_state(s)
	var fp_sec: Dictionary = GameQuery.fight_prep_context(s, 0)
	_assert_unmutated(s, snap_sec, "fight_prep_context secret boss")
	assert_true(bool(fp_sec.enemy_intel.boss_secrecy_preserved), "hidden/tribulation enemy preserves boss secrecy")
	assert_false(bool(fp_sec.enemy_intel.available))
	assert_false(JSON.stringify(fp_sec.enemy_intel).contains("Cửu Thiên Lôi Kiếp Sứ"), "secret boss name never leaks")
	s.shutdown()


# =============================================================================
# 3. diagram_view() Real Strength + Warnings & SideTree Built-Sheet Parity
# =============================================================================
func test_diagram_view_real_strength_node_warnings_and_side_tree_built_sheet_parity() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var gd: GameData = s.gd

	# Build a custom diagram record with a scoped mod node, an adj_mod node, and a feed link
	var diag_rec := {
		"id": "test_diag_b2",
		"name": "Test Array",
		"grade": 2,
		"max_level": 5,
		"reserve_share": 0.1,
		"nodes": [
			{"polarity": "+", "unlock": 1, "rule": {"type": "mod", "key": "damage_pct", "value": 20.0, "scope": ["sword"]}},
			{"polarity": "+", "unlock": 1, "rule": {"type": "adj_mod", "key": "art_speed_pct", "value": 15.0, "tag": "fire"}},
		],
		"links": [
			{"kind": "adj", "a": 1, "b": 2, "unlock": 1},
			{"kind": "feed", "from": 1, "to": 2, "seconds": 1.0, "unlock": 1},
		],
	}
	var sh_base: StatSheet = s.sheet()
	var sh_boosted: StatSheet = s.sheet()
	sh_boosted.add_mod("Formation Mastery", "formation_power_pct", 50.0, StatSheet.KIND_TREE)

	var names := {
		"palm_art": {"name": "Iron Palm", "icon": "", "tags": ["palm", "phys"]},
	}
	var dv_base: Dictionary = GameQuery.diagram_view(gd, s.player, diag_rec, 3, ["palm_art", "phu_bao"], names, 0, sh_base)
	var dv_boost: Dictionary = GameQuery.diagram_view(gd, s.player, diag_rec, 3, ["palm_art", "phu_bao"], names, 0, sh_boosted)
	assert_true(float(dv_boost.strength) > float(dv_base.strength), "diagram_view uses real formation_power_pct from StatSheet")
	assert_near(float(dv_boost.formation_power_pct), 50.0, 1e-6)
	var warn_codes := {}
	for w in Array(dv_boost.node_warnings):
		warn_codes[str(w.code)] = true
	assert_true(warn_codes.has("scope_mismatch"), "detects art tag mismatch on scoped node")
	assert_true(warn_codes.has("phu_bao_ignores_mod"), "warns that Phu Bao ignores positive adj_mod")
	assert_true(warn_codes.has("phu_bao_feed_ignored"), "warns that feed links do not trigger on Phu Bao")

	# SideTree Built-Sheet Parity: grant extra slot via Dao Do node or Capability #2 so extra-slot treasure is controlled!
	var items_fac := ItemFactory.new(gd)
	var trng := RandomNumberGenerator.new()
	trng.seed = 77
	var w1: Dictionary = items_fac.artifact(trng, 2, 2, "hoa", "phi_kiem")
	w1["owner_id"] = s.player.id
	var w1_id: String = s.db.add("items", w1)
	var w2: Dictionary = items_fac.artifact(trng, 2, 2, "kim", "phi_kiem")
	w2["owner_id"] = s.player.id
	var w2_id: String = s.db.add("items", w2)
	s.player.equipped = [w1_id, w2_id]
	# Ensure extra_limit >= 1 (Realm 2 has base extra slots + thần thức; grant cap #2 to be sure)
	s.player.grant_capability(2)

	var snap := _snapshot_state(s)
	var st_view: Dictionary = GameQuery.side_trees(s)
	var st_one: Dictionary = GameQuery.side_tree(s, SideTree.TREE_PREFIX_ITEM + w2_id)
	_assert_unmutated(s, snap, "side_trees & side_tree")
	assert_false(st_one.is_empty(), "side_tree resolves extra-slot item tree")
	assert_true(bool(st_one.get("active", false)), "extra-slot controlled treasure Side-Tree is active, not falsely dormant")
	var found_w2: bool = false
	for td in Array(st_view.get("trees", [])):
		if str(td.get("tree_id", "")) == SideTree.TREE_PREFIX_ITEM + w2_id:
			found_w2 = true
			assert_true(bool(td.get("active", false)), "side_trees() matches built-sheet active state for extra-slot item")
	assert_true(found_w2, "w2 found in side_trees()")
	s.shutdown()


# =============================================================================
# 4. build_delta(), ItemCard._build_compare(), sustain telemetry & 24-fight benchmark
# =============================================================================
func test_build_delta_item_card_compare_sustain_and_24_fight_benchmark() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var gd: GameData = s.gd
	var items_fac := ItemFactory.new(gd)
	var trng := RandomNumberGenerator.new()
	trng.seed = 99

	var weak_w: Dictionary = items_fac.artifact(trng, 0, 0, "hoa", "phi_kiem")
	weak_w["owner_id"] = s.player.id
	var weak_id: String = s.db.add("items", weak_w)
	var strong_w: Dictionary = items_fac.artifact(trng, 2, 3, "hoa", "phi_kiem")
	strong_w["owner_id"] = s.player.id
	var strong_id: String = s.db.add("items", strong_w)
	s.player.equipped = [weak_id]

	# 4a. Combat sustain telemetry
	var snap0 := _snapshot_state(s)
	var sus: Dictionary = GameQuery.combat_sustain_telemetry(s)
	_assert_unmutated(s, snap0, "combat_sustain_telemetry")
	assert_true(bool(sus.ok))
	assert_true(float(sus.hp_max) > 0.0 and float(sus.qi_usable) > 0.0)
	assert_eq(Array(sus.layers).size(), 5, "reports L1..L5 layer cap progress")
	assert_true(Dictionary(sus.caps).has("evade") and Dictionary(sus.caps).has("pierce"))

	# 4b. Pre-commit build_delta for equip swap
	var snap1 := _snapshot_state(s)
	var eq_delta: Dictionary = GameQuery.build_delta(s, {"equip": strong_id, "slot": "weapon"})
	_assert_unmutated(s, snap1, "build_delta equip swap")
	assert_true(bool(eq_delta.ok))
	assert_eq(str(eq_delta.change_kind), "equip_swap")
	assert_eq(str(eq_delta.displaced_item_id), weak_id)
	assert_true(float(eq_delta.delta_power) > 0.0, "stronger weapon yields positive delta_power: %f" % float(eq_delta.delta_power))
	assert_true(s.player.equipped.has(weak_id) and not s.player.equipped.has(strong_id), "player.equipped unchanged")

	# 4c. Pre-commit build_delta for Dao Do pending_nodes
	var frontier: Array = s.tree.frontier(s.player, gd)
	if not frontier.is_empty():
		var pick_nodes: Array = [int(frontier[0])]
		var snap2 := _snapshot_state(s)
		var nd_delta: Dictionary = GameQuery.build_delta(s, {"pending_nodes": pick_nodes})
		_assert_unmutated(s, snap2, "build_delta dao_do plan")
		assert_true(bool(nd_delta.ok))
		assert_eq(str(nd_delta.change_kind), "dao_do_plan")
		assert_false(s.player.tree_nodes.has(int(frontier[0])), "player.tree_nodes unchanged")

	# 4d. ItemCard._build_compare backwards compat & build-aware upgrade
	var weak_rec: Dictionary = s.db.peek_record("items", weak_id)
	var strong_rec: Dictionary = s.db.peek_record("items", strong_id)
	var legacy_card: Dictionary = ItemCard.build(gd, strong_rec, {"compare_against": weak_rec, "compare_slot": "weapon"})
	var legacy_labels: Array = Array(legacy_card.compare.rows).map(func(r): return str(r.label))
	assert_true(legacy_labels.has("Modifiers"), "legacy _build_compare preserves Modifiers row without build context")

	var snap3 := _snapshot_state(s)
	var smart_card: Dictionary = ItemCard.build(
		gd,
		strong_rec,
		{
			"compare_against": weak_rec,
			"compare_slot": "weapon",
			"player": s.player,
			"db": s.db,
			"tree": s.tree,
			"sheet": s.sheet(),
		}
	)
	_assert_unmutated(s, snap3, "ItemCard.build with player context")
	var smart_labels: Array = Array(smart_card.compare.rows).map(func(r): return str(r.label))
	assert_true(smart_labels.has("Matching mods"), "build-aware compare shows Matching mods")
	assert_true(smart_labels.has("Δ Power"), "build-aware compare shows Δ Power")
	assert_true(float(smart_card.compare.delta_power) > 0.0, "build-aware compare delta_power > 0")

	# 4e. 24-fight reference benchmark (uncached -> cached, zero session/RNG mutation)
	var snap4 := _snapshot_state(s)
	var b1: Dictionary = GameQuery.benchmark_vs_reference(s)
	_assert_unmutated(s, snap4, "benchmark_vs_reference first run")
	assert_true(bool(b1.ok), "benchmark succeeds")
	assert_false(bool(b1.cached), "first benchmark run is uncached")
	assert_eq(int(b1.typical.samples), 24, "24 fights vs typical")
	assert_eq(int(b1.top_end.samples), 24, "24 fights vs top_end")
	assert_true(float(b1.typical.win_pct) >= 0.0 and float(b1.typical.win_pct) <= 100.0)
	assert_true(float(b1.typical.ci_half) > 0.0, "Wilson CI half-width positive")
	assert_true(float(b1.typical.median_s) > 0.0, "median fight time positive")

	var snap5 := _snapshot_state(s)
	var b2: Dictionary = GameQuery.benchmark_vs_reference(s)
	_assert_unmutated(s, snap5, "benchmark_vs_reference cached run")
	assert_true(bool(b2.cached), "second identical benchmark call hits cache")
	assert_near(float(b2.typical.win_pct), float(b1.typical.win_pct), 1e-6)
	assert_near(float(b2.top_end.win_pct), float(b1.top_end.win_pct), 1e-6)
	s.shutdown()


# =============================================================================
# 5. Continental Auctions, Net Arbitrage, Quest Slack, Clues, Ascension, Sect, Evergreen, Wonders
# =============================================================================
func test_continental_auctions_net_arbitrage_quest_slack_clues_and_world_queries() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var gd: GameData = s.gd
	var now_s: int = s.season_index()

	# 5a. Continental Auctions Calendar
	var lot_item_id: String = s.db.add("items", {"name": "Thái Ất Huyền Kiếm", "kind": "artifact", "grade": 3, "tier": 2, "value": 8000})
	var auc1: String = s.db.add(
		_MarketAuctions.TABLE,
		{
			"place_id": str(ctx.pl_b),
			"place_name": "Huyền Ngọc Thành",
			"place_kind": "city",
			"is_great_seat": true,
			"status": "announced",
			"announce_season": now_s - 1,
			"fire_season": now_s + 3,
			"watched": true,
			"lots": [{"lot_id": "L1", "item_id": lot_item_id, "v_appraised": 8000, "reserve": 7200}],
		}
	)
	var auc2: String = s.db.add(
		_MarketAuctions.TABLE,
		{
			"place_id": str(ctx.pl_c),
			"place_name": "Xích Diễm Thành",
			"place_kind": "city",
			"is_great_seat": false,
			"status": "open",
			"announce_season": now_s - 4,
			"fire_season": now_s,
			"lots": [{"lot_id": "L2", "item_id": lot_item_id, "v_appraised": 6000, "reserve": 5400}],
		}
	)
	var snap_a := _snapshot_state(s)
	var cal: Dictionary = _QueryMarket.continental_auctions_view(s)
	_assert_unmutated(s, snap_a, "continental_auctions_view")
	assert_true(bool(cal.ok))
	assert_eq(int(cal.total), 2, "lists auctions across all regions continent-wide")
	assert_eq(int(cal.open_count), 1)
	assert_eq(int(cal.announced_count), 1)
	assert_eq(str(cal.auctions[0].id), auc2, "open auction sorted first")
	assert_eq(str(cal.auctions[1].id), auc1)
	assert_true(bool(cal.auctions[1].watched), "watched flag preserved")
	assert_true(Array(cal.auctions[1].featured_lot_names).has("Thái Ất Huyền Kiếm"))
	assert_true(float(cal.auctions[1].travel_seasons) >= 0.0, "travel ETA computed")

	# 5b. Realized Net Arbitrage (rejects fake 15% gross spread; keeps genuine large spread!)
	var herb_id: String = "bach_kim_hoa"
	var cls_k: String = WorldEconomy.class_of(gd, herb_id)
	var uval: float = TradeGoods.unit_value(gd, herb_id)
	var sect_a: String = s.db.add("sects", {"name": "Thanh Vân Tông", "key": "thanh_van", "kind": "great", "status": "active", "hq_place_id": str(ctx.pl_a), "region_id": str(ctx.reg_a), "dials": {"openness": 2, "tax": 2, "expansion": 2, "war_readiness": 2, "recruitment": 2}, "treasury": 20000, "members": [s.player.id]})
	var sect_b: String = s.db.add("sects", {"name": "Huyền Ngọc Môn", "key": "huyen_ngoc", "kind": "great", "status": "active", "hq_place_id": str(ctx.pl_b), "region_id": str(ctx.reg_b), "dials": {"openness": 2, "tax": 2, "expansion": 2, "war_readiness": 2, "recruitment": 2}, "treasury": 20000, "compact_breach": 1.8})
	var sect_c: String = s.db.add("sects", {"name": "Xích Diễm Tông", "key": "xich_diem", "kind": "great", "status": "active", "hq_place_id": str(ctx.pl_c), "region_id": str(ctx.reg_c), "dials": {"openness": 3, "tax": 2, "expansion": 2, "war_readiness": 2, "recruitment": 2}, "treasury": 20000})
	var mk_a: String = s.db.add(WorldEconomy.TABLE, {"sect_id": sect_a, "pool": 50000.0, "regions": {str(ctx.reg_a): {"d_r": {cls_k: 5000.0}}}, "classes": {cls_k: {"p": 1.0, "d_tot": 5000.0, "pool": {herb_id: uval * 30.0}}}})
	var mk_b: String = s.db.add(WorldEconomy.TABLE, {"sect_id": sect_b, "pool": 50000.0, "regions": {str(ctx.reg_b): {"d_r": {cls_k: 5000.0}}}, "classes": {cls_k: {"p": 1.15, "d_tot": 5000.0, "pool": {herb_id: uval * 10.0}}}})
	var mk_c: String = s.db.add(WorldEconomy.TABLE, {"sect_id": sect_c, "pool": 50000.0, "regions": {str(ctx.reg_c): {"d_r": {cls_k: 5000.0}}}, "classes": {cls_k: {"p": 2.4, "d_tot": 5000.0, "pool": {herb_id: 0.0}}}})
	s.db.put(MoneyLedger.TABLE, {"id": "pool:%s" % sect_c, "balance": 50000.0})
	var snap_arb := _snapshot_state(s)
	var arb: Dictionary = _QueryMarket.net_arbitrage_view(s)
	_assert_unmutated(s, snap_arb, "net_arbitrage_view")
	assert_true(bool(arb.ok))
	var found_ac: bool = false
	var found_fake_ab: bool = false
	for rt in Array(arb.routes):
		if str(rt.good_id) == herb_id and str(rt.origin_market_id) == mk_a and str(rt.dest_market_id) == mk_b:
			found_fake_ab = true
		if str(rt.good_id) == herb_id and str(rt.origin_market_id) == mk_a and str(rt.dest_market_id) == mk_c:
			found_ac = true
			assert_true(int(rt.realized_net_profit) > 0, "genuine A->C route has positive net profit")
			assert_true(float(rt.tariff_pct) > 0.0, "cross-market tariff factored in")
			assert_true(float(rt.travel_seasons) > 0.0, "travel ETA factored in")
	assert_false(found_fake_ab, "fake 15% gross spread A->B must NEVER be advertised as profitable")
	assert_true(found_ac, "genuine high-spread A->C route is surfaced")

	# 5c. Travel-Aware Quest Slack
	var q_ok: String = s.db.add(
		"quests",
		{
			"name": "Send Missive",
			"tier": "ordinary",
			"state": "active",
			"player_id": s.player.id,
			"taker_id": s.player.id,
			"stage": 1,
			"deadline_season": now_s + 2,
			"place_id": str(ctx.pl_a),
			"plan": {
				"stages": [
					{"kind": "visit", "place_id": str(ctx.pl_c)},
					{"kind": "mission", "presence": "field", "place_id": str(ctx.pl_c), "seasons": 2},
				]
			},
		}
	)
	var q_closed: String = s.db.add(
		"quests",
		{
			"name": "Sealed Gate",
			"tier": "major",
			"state": "active",
			"player_id": s.player.id,
			"taker_id": s.player.id,
			"stage": 1,
			"deadline_season": now_s + 10,
			"place_id": str(ctx.pl_a),
			"plan": {"stages": [{"kind": "visit", "place_id": str(ctx.pl_closed)}]},
		}
	)
	var snap_q := _snapshot_state(s)
	var qj: Dictionary = GameQuery.quests_journal(s)
	_assert_unmutated(s, snap_q, "quests_journal travel slack")
	var by_qid := {}
	for qv in Array(qj.get("active", [])):
		by_qid[str(qv.id)] = qv
	assert_true(by_qid.has(q_ok) and by_qid.has(q_closed))
	assert_true(float(by_qid[q_ok].travel_seasons) > 0.0, "quest view includes travel_seasons")
	assert_false(bool(by_qid[q_ok].can_meet_deadline), "2 travel + 2 work > 2 seasons left -> cannot meet deadline")
	assert_true(int(by_qid[q_ok].slack_seasons) < 0, "negative slack_seasons computed")
	assert_true(bool(by_qid[q_closed].has_inaccessible), "closed stop sets has_inaccessible=true")

	# 5d. has_clues_in_current_region skips debunked clues
	s.knowledge.clues = [
		{"id": "c_debunk", "slot": "slot_x", "region": str(ctx.reg_a), "debunked": true},
	]
	assert_false(GameQuery.has_clues_in_current_region(s), "debunked clue must NOT trigger has_clues_in_current_region")
	s.knowledge.clues.append({"id": "c_live", "slot": "slot_y", "region": str(ctx.reg_a), "debunked": false})
	assert_true(GameQuery.has_clues_in_current_region(s), "active unfound clue returns true")

	# 5e. Ascension Preview w/ live Great Project Sanctuary & Tribulation Loadout Warnings
	var gp_rec: Dictionary = GreatProjects.make_record(str(ctx.pl_a), 10, "", "tinh_that", 2)
	gp_rec["standing_state"] = GreatProjects.STANDING_INTACT
	gp_rec["refinement"] = 1
	s.db.put(GreatProjects.TABLE, gp_rec)
	s.player.realm_index = 4
	s.player.level = 110
	s.player.level_peak = 110
	s.player.stage = 3
	var snap_asc := _snapshot_state(s)
	var asc: Dictionary = GameQuery.ascension_preview(s)
	var tlw: Dictionary = GameQuery.tribulation_loadout_warnings(s, TribulationRules.ASCENSION_STEP_ID)
	_assert_unmutated(s, snap_asc, "ascension_preview & tribulation_loadout_warnings")
	assert_true(bool(asc.eligible))
	assert_true(bool(asc.boss_secrecy_preserved), "ascension_preview preserves boss secrecy")
	assert_true(float(asc.sanctuary_prep_mult) > 1.0, "live Sanctuary boosts sanctuary_prep_mult: %f" % float(asc.sanctuary_prep_mult))
	assert_true(int(asc.bonus_rest_pulses) > 0, "live Sanctuary adds bonus rest pulses")
	assert_true(bool(tlw.boss_secrecy_preserved))

	# 5f. Sect Pavilion & Treasury + Sect Politics Detail (3 levers, dials, vassals, works, succession)
	s.player.sect_id = sect_a
	s.player.sect_rank = "truong_lao"
	s.db.put(SectMembers.TABLE, {"id": "%s:%s" % [sect_a, s.player.id], "sect": sect_a, "person": s.player.id, "standing": 60.0, "contribution": 5000})
	s.db.add("sects", {"name": "Tiểu Phụ Tông", "key": "tieu_phu", "kind": "minor", "status": "active", "lord_id": sect_a, "loyalty": 45.0, "region_id": str(ctx.reg_a), "treasury": 500, "members": []})
	s.db.add("sects", {"name": "Thiên Xu Tông", "key": "thien_xu", "kind": "great", "status": "active", "compact_keeper": true, "region_id": str(ctx.reg_b), "treasury": 50000})
	var sa_mut: Dictionary = s.db.get_record("sects", sect_a)
	sa_mut["weariness"] = 18.5
	sa_mut["compact_breach"] = 0.4
	sa_mut["pending_head_succession"] = {"candidate_id": s.player.id, "due_season": now_s + 2}
	s.db.put("sects", sa_mut)
	var snap_sect := _snapshot_state(s)
	var pav: Dictionary = GameQuery.sect_pavilion_and_treasury(s, sect_a)
	var pol: Dictionary = GameQuery.sect_politics_detail(s, sect_a)
	_assert_unmutated(s, snap_sect, "sect_pavilion_and_treasury & sect_politics_detail")
	assert_true(bool(pav.ok))
	assert_true(Array(pav.treasury_stock).size() >= 3, "seasonal treasury stock populated")
	assert_true(bool(pol.ok))
	assert_true(bool(pol.is_elder_or_head))
	assert_eq(Array(pol.vassals).size(), 1)
	assert_eq(str(pol.vassals[0].loyalty_state), "restless")
	assert_near(float(pol.weariness), 18.5, 1e-6)
	assert_near(float(pol.compact_breach), 0.4, 1e-6)
	assert_true(bool(pol.has_pending_head_succession))
	assert_true(Dictionary(pol.levers).has(SectPolitics.LEVER_VASSAL_DECREE))
	assert_true(Dictionary(pol.levers).has(SectPolitics.LEVER_NUDGE_DIAL))
	assert_true(Dictionary(pol.levers).has(SectPolitics.LEVER_PETITION_THIEN_XU))
	assert_true(bool(pol.levers[SectPolitics.LEVER_PETITION_THIEN_XU].available), "petition lever sees breaching sect_b")

	# 5g. Active Evergreen Cycles & Great Wonders Ledger
	s.db.put(
		"world",
		{
			"id": EvergreenWorldCycles.WORLD_STATE_ID,
			"active_cycles": [
				{
					"cycle_id": EvergreenWorldCycles.CYCLE_BEAST_TIDE,
					"kind": "beast_tide",
					"region_id": str(ctx.reg_b),
					"place_id": str(ctx.pl_b),
					"expires_season": now_s + 4,
					"status": "active",
				}
			],
		}
	)
	var snap_w := _snapshot_state(s)
	var eg: Array = GameQuery.active_evergreen_cycles(s)
	var wl: Dictionary = GameQuery.great_wonders_ledger(s)
	var wl_direct: Dictionary = _QueryGreatProjects.great_wonders_ledger(s)
	_assert_unmutated(s, snap_w, "active_evergreen_cycles & great_wonders_ledger")
	assert_eq(eg.size(), 1)
	assert_eq(int(eg[0].seasons_left), 4)
	assert_eq(str(eg[0].region_name), "Huyền Châu")
	assert_true(bool(wl.ok) and int(wl.total) >= 1)
	assert_eq(int(wl.total), int(wl_direct.total))
	assert_eq(str(wl.wonders[0].place_id), str(ctx.pl_a))
	assert_true(bool(wl.wonders[0].perk_active))
	s.shutdown()


# =============================================================================
# 6. Wave B.5 Regressions: Native Evade Orientation, Snapshot Non-Double-Apply,
#    Always-Mod Sustain Telemetry, Ambush/Blind + Hidden Boss Redaction
# =============================================================================
func test_wave_b5_native_evade_orientation_snapshot_no_double_apply_and_sustain_always_mods() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var gd: GameData = s.gd
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var foe_c: Character = Character.from_dict(s.db.peek_record("people", str(ctx.foe_id)))
	var sh_a: StatSheet = s.sheet()
	var sh_b: StatSheet = StatSheet.build(foe_c, gd, s.db, s.tree)

	# 6a. Real FightBackend.run() native evade orientation (LK_EVADE emits side=defender, other="").
	var prof_ev_a: FighterProfile = FighterCompiler.compile(s.player, gd, s.db, sh_a)
	var prof_ev_b: FighterProfile = FighterCompiler.compile(foe_c, gd, s.db, sh_b)
	prof_ev_a.n_body = 6.0
	prof_ev_b.n_body = 6.0
	prof_ev_a.evade = 0.65
	prof_ev_a.acc = 0.0
	prof_ev_b.evade = 0.0
	prof_ev_b.acc = 0.0
	var r_a_ev: FightResult = FightBackend.run(prof_ev_a, prof_ev_b, k, 424242, Fight.Order.FIXED, {}, true)
	assert_true(r_a_ev != null, "native FightBackend.run succeeds")
	var raw_a_evades: int = 0
	for row in r_a_ev.log_rows:
		if row.kind == FightLogRow.Kind.EVADE:
			assert_eq(str(row.other), "", "native FightCore LK_EVADE emits empty other")
			assert_eq(str(row.side), "A", "native FightCore LK_EVADE sets side to evading defender A")
			raw_a_evades += 1
	assert_true(raw_a_evades > 0, "native fight generated evade rows for side A")
	var dto_ev_a: Dictionary = GameQuery.serialize_fight_view(s, s.player, foe_c, prof_ev_a, prof_ev_b, sh_a, sh_b, r_a_ev)
	assert_eq(int(dto_ev_a.autopsy_summary.evade_count), raw_a_evades, "player A evades credited to evade_count")
	assert_eq(int(dto_ev_a.autopsy_summary.evade_rolled_count), raw_a_evades, "rolled evades tracked cleanly")
	assert_eq(int(dto_ev_a.autopsy_summary.foe_evade_count), 0, "non-evading foe B gets 0 foe_evade_count")

	# Mirror: side B evades, side A has 0 evade.
	var prof_m_a: FighterProfile = FighterCompiler.compile(s.player, gd, s.db, sh_a)
	var prof_m_b: FighterProfile = FighterCompiler.compile(foe_c, gd, s.db, sh_b)
	prof_m_a.n_body = 6.0
	prof_m_b.n_body = 6.0
	prof_m_a.evade = 0.0
	prof_m_a.acc = 0.0
	prof_m_b.evade = 0.65
	prof_m_b.acc = 0.0
	var r_b_ev: FightResult = FightBackend.run(prof_m_a, prof_m_b, k, 424243, Fight.Order.FIXED, {}, true)
	var dto_ev_b: Dictionary = GameQuery.serialize_fight_view(s, s.player, foe_c, prof_m_a, prof_m_b, sh_a, sh_b, r_b_ev)
	assert_eq(int(dto_ev_b.autopsy_summary.evade_count), 0, "side A has 0 evades")
	assert_true(int(dto_ev_b.autopsy_summary.foe_evade_count) > 0, "foe B evades credited to foe_evade_count")

	# Decoy / untargetable breakdown with native other == "".
	var dec_row := FightLogRow.new()
	dec_row.kind = FightLogRow.Kind.EVADE
	dec_row.t_ms = 1000
	dec_row.side = "A"
	dec_row.other = ""
	dec_row.hit_kind = &"decoy"
	var unt_row := FightLogRow.new()
	unt_row.kind = FightLogRow.Kind.EVADE
	unt_row.t_ms = 1500
	unt_row.side = "A"
	unt_row.other = ""
	unt_row.hit_kind = &"untargetable"
	var r_syn := FightResult.new()
	r_syn.log_rows = [dec_row, unt_row]
	var dto_dec: Dictionary = GameQuery.serialize_fight_view(s, s.player, foe_c, prof_m_a, prof_m_b, sh_a, sh_b, r_syn)
	assert_eq(int(dto_dec.autopsy_summary.evade_count), 2)
	assert_eq(int(dto_dec.autopsy_summary.evade_decoy_count), 1)
	assert_eq(int(dto_dec.autopsy_summary.evade_untargetable_count), 1)
	assert_eq(int(dto_dec.autopsy_summary.evade_rolled_count), 0)

	# 6b. serialize_fight_view / fight_view_from_snapshot honors situation & NEVER double-applies diagram.
	var diags: Array = Array(Diagrams.cfg(gd).get("diagrams", []))
	assert_true(diags.size() >= 2, "at least 2 diagrams in catalogue")
	var d0_id: String = str(diags[0].id)
	var d1_id: String = str(diags[1].id)
	s.player.known_diagrams = [{"id": d0_id, "level": 2}, {"id": d1_id, "level": 2}]
	s.player.diagram_preset_foreseen = {"id": d0_id, "level": 2, "placement": [], "lay": true}
	s.player.diagram_preset_ambush = {"id": d1_id, "level": 2, "placement": [], "lay": false}
	var snap_prof_a: FighterProfile = FighterCompiler.compile(s.player, gd, s.db, sh_a)
	var snap_prof_b: FighterProfile = FighterCompiler.compile(foe_c, gd, s.db, sh_b)
	var applied_amb: Dictionary = Diagrams.compile_for_info(
		gd, s.db, s.player, snap_prof_a, sh_a, FightRequest.Situation.AMBUSH, -1, []
	)
	var res_before: float = snap_prof_a.reserved
	var snap_amb := {
		"result": r_a_ev,
		"a_char": s.player,
		"b_char": foe_c,
		"a_profile": snap_prof_a,
		"b_profile": snap_prof_b,
		"a_sheet": sh_a,
		"b_sheet": sh_b,
		"situation": "ambush",
		"fight_prep_a": {"situation": "ambush"},
		"diagram_a": applied_amb,
	}
	var fv1: Dictionary = GameQuery.fight_view_from_snapshot(s, snap_amb)
	var fv2: Dictionary = GameQuery.fight_view_from_snapshot(s, snap_amb)
	assert_near(snap_prof_a.reserved, res_before, 1e-9, "fight_view_from_snapshot NEVER mutates/double-applies diagram")
	assert_near(float(fv1.a.reserved), float(fv2.a.reserved), 1e-9, "repeated snapshot serialization identical")
	if bool(applied_amb.get("applied", false)):
		assert_eq(str(fv1.a.diagram.get("id", "")), d1_id, "ambush fight_view shows ambush preset, not foreseen")
		assert_false(bool(fv1.a.diagram.get("laid", true)), "ambush preset is carried (not laid)")
	# Also verify without pre-supplied diagram_a in snap: still honors ambush & never mutates snap_prof_a!
	var snap_no_da := snap_amb.duplicate(false)
	snap_no_da.erase("diagram_a")
	var fv3: Dictionary = GameQuery.fight_view_from_snapshot(s, snap_no_da)
	assert_near(snap_prof_a.reserved, res_before, 1e-9, "fallback non-mutating diagram read leaves snapshot profile intact")
	if bool(applied_amb.get("applied", false)):
		assert_eq(str(fv3.a.diagram.get("id", "")), d1_id, "fallback snapshot read honors situation=ambush")

	# 6c. combat_sustain_telemetry: Array always_mods + negative cost_red + art_speed/evade/crit/L1..L5 vs FightCore.
	var bf_base: Dictionary = FighterCompiler.character_build_file(s.player, gd, s.db, sh_a, [], {"exclude_consumables": true})
	var prof_base: FighterProfile = FighterCompiler.from_build_file(bf_base, gd)
	var bf_sustain: Dictionary = bf_base.duplicate(true)
	var effs_sus: Array = Array(bf_sustain.get("effects", [])).duplicate(true)
	effs_sus.append(
		{
			"id": "test_always_sustain",
			"on": "always",
			"do": [
				{
					"mod": {
						"regen": 0.04,
						"cost_red": 0.12,
						"art_speed": 20.0,
						"evade": 12.0,
						"crit": 8.0,
						"L2": -10.0,
						"L4": 15.0,
					}
				}
			],
		}
	)
	bf_sustain["effects"] = effs_sus
	var prof_sus: FighterProfile = FighterCompiler.from_build_file(bf_sustain, gd)
	assert_true(prof_sus != null, "sustain FighterProfile compiled cleanly")

	var bf_neg: Dictionary = bf_base.duplicate(true)
	var effs_neg: Array = Array(bf_neg.get("effects", [])).duplicate(true)
	effs_neg.append(
		{
			"id": "test_always_neg_cost_red",
			"on": "always",
			"do": [{"mod": {"cost_red": -0.20}}],
		}
	)
	bf_neg["effects"] = effs_neg
	var prof_neg: FighterProfile = FighterCompiler.from_build_file(bf_neg, gd)
	assert_true(prof_neg != null, "negative cost_red FighterProfile compiled cleanly")

	var tel_base: Dictionary = GameQuery.combat_sustain_telemetry(s, s.player, sh_a, prof_base)
	var tel_sus: Dictionary = GameQuery.combat_sustain_telemetry(s, s.player, sh_a, prof_sus)
	var tel_neg: Dictionary = GameQuery.combat_sustain_telemetry(s, s.player, sh_a, prof_neg)

	assert_true(float(tel_sus.passive_qi_regen_per_s) > float(tel_base.passive_qi_regen_per_s), "Array always_mods regen applied")
	assert_near(float(tel_sus.caps.cost_red.value) - float(tel_base.caps.cost_red.value), 0.12, 0.001, "always_mods cost_red applied")
	assert_near(float(tel_sus.art_speed_eff_pct) - float(tel_base.art_speed_eff_pct), 20.0, 0.1, "always_mods art_speed applied")
	assert_near(float(tel_sus.caps.evade.value) - float(tel_base.caps.evade.value), 0.12, 0.001, "always_mods evade applied")
	assert_near(float(tel_sus.caps.crit.value) - float(tel_base.caps.crit.value), 0.08, 0.001, "always_mods crit applied")
	assert_near(float(tel_sus.layers[1].value) - float(tel_base.layers[1].value), -10.0, 0.1, "always_mods L2 applied")
	assert_near(float(tel_sus.layers[3].value) - float(tel_base.layers[3].value), 15.0, 0.1, "always_mods L4 applied")

	assert_near(float(tel_neg.caps.cost_red.value), float(tel_base.caps.cost_red.value) - 0.20, 0.001, "negative cost_red preserved (not clamped to 0)")
	assert_true(float(tel_neg.art_qi_burn_per_s) > float(tel_base.art_qi_burn_per_s), "negative cost_red increases projected Qi burn/s")

	# Verify FightCore deterministic Qi telemetry matches negative-cost_red > baseline > sustain burn ordering!
	var dummy_foe: FighterProfile = FighterCompiler.compile(foe_c, gd, s.db, sh_b)
	dummy_foe.n_body = 25.0
	dummy_foe.m = 0.05
	prof_base.n_body = 25.0
	prof_sus.n_body = 25.0
	prof_neg.n_body = 25.0
	var r_fc_base: FightResult = FightBackend.run(prof_base, dummy_foe, k, 77701, Fight.Order.FIXED, {}, false)
	var r_fc_neg: FightResult = FightBackend.run(prof_neg, dummy_foe, k, 77701, Fight.Order.FIXED, {}, false)
	assert_true(r_fc_base != null and r_fc_neg != null)
	# Negative cost_red burns more Qi -> either goes dry earlier or finishes with <= remaining linh_luc.
	var neg_worse_qi: bool = (
		(r_fc_neg.a_end.dry_at_ms >= 0 and (r_fc_base.a_end.dry_at_ms < 0 or r_fc_neg.a_end.dry_at_ms <= r_fc_base.a_end.dry_at_ms))
		or r_fc_neg.a_end.linh_luc <= r_fc_base.a_end.linh_luc + 1e-6
	)
	assert_true(neg_worse_qi, "FightCore confirms negative cost_red drains more Qi than baseline")
	s.shutdown()


# =============================================================================
# 7. Wave B.5 Regressions: Ambush/Blind Gating, Secret Boss Enclosing Redaction,
#    Arbitrage Great Seat/Shelf Caps/Zero Wallet/Cargo, Sect Parity, ItemCard,
#    Benchmark, Sanctuary Quote & Wave C UI Seams
# =============================================================================
func test_wave_b5_prep_gating_arbitrage_sect_benchmark_itemcard_and_wave_c_seams() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var gd: GameData = s.gd
	var now_s: int = s.season_index()

	# 7a. Ambush / Blind enemy_intel gating + formation_presets + hidden boss enclosing redaction & odds whitelist.
	var diags: Array = Array(Diagrams.cfg(gd).get("diagrams", []))
	var d0_id: String = str(diags[0].id)
	var d1_id: String = str(diags[1].id)
	s.player.known_diagrams = [{"id": d0_id, "level": 2}, {"id": d1_id, "level": 2}]
	s.player.diagram_preset_foreseen = {"id": d0_id, "level": 2, "placement": [], "lay": true}
	s.player.diagram_preset_ambush = {"id": d1_id, "level": 2, "placement": [], "lay": false}

	s.pending_event = {
		"id": "ev_ambush_test",
		"npc_id": str(ctx.foe_id),
		"choices": [{"label": "Ứng chiến", "check": {"type": "combat", "enemy": str(ctx.foe_id), "situation": "ambush"}}],
	}
	var fp_amb: Dictionary = GameQuery.fight_prep_context(s, 0)
	assert_false(bool(fp_amb.enemy_intel.available), "ambush veils full combat dossier")
	assert_true(bool(fp_amb.enemy_intel.veiled), "ambush enemy_intel marked veiled")
	assert_eq(str(fp_amb.enemy_intel.name), "Hắc Y Khách", "ambush keeps enemy name")
	assert_eq(int(fp_amb.enemy_intel.realm_index), 2, "ambush keeps enemy realm")
	assert_true(Array(fp_amb.enemy_intel.dominant_elements).is_empty(), "ambush hides dominant elements")
	assert_eq(str(fp_amb.enemy_intel.ward_intent), "veiled", "ambush veils ward intent")
	var amb_active_id: String = ""
	for pr in Array(fp_amb.formation_presets):
		assert_false(bool(pr.can_switch), "ambush locks formation switching")
		assert_false(bool(pr.can_select), "ambush locks preset selection")
		if bool(pr.is_active):
			amb_active_id = str(pr.id)
	assert_eq(amb_active_id, d1_id, "ambush marks diagram_preset_ambush as active")

	var fp_blind: Dictionary = GameQuery.fight_prep_context(s, 0, "blind")
	assert_eq(str(fp_blind.enemy_id), "", "blind redacts enclosing enemy_id")
	assert_true(bool(fp_blind.enemy_intel.hidden), "blind sets enemy_intel.hidden=true")
	assert_eq(str(fp_blind.enemy_intel.name), "", "blind hides enemy name")

	var secret_id: String = "tk_secret_sentinel_99"
	s.db.put(
		"people",
		{
			"id": secret_id,
			"name": "Cửu Thiên Lôi Kiếp Sứ",
			"alive": true,
			"hidden_boss": true,
			"realm_index": 4,
			"stage": 3,
		}
	)
	s.pending_event = {
		"id": "ev_secret_redaction",
		"choices": [{"label": "Độ kiếp", "check": {"type": "combat", "enemy": secret_id, "situation": "foreseen"}}],
	}
	var dirty_odds := {
		"win_chance": 0.42,
		"band": "risky",
		"enemy_id": secret_id,
		"enemy_name": "Cửu Thiên Lôi Kiếp Sứ",
		"secret_note": "LEAK_ME",
	}
	var fp_sec: Dictionary = GameQuery.fight_prep_context(s, 0, "", dirty_odds)
	var fp_sec_json: String = JSON.stringify(fp_sec)
	assert_eq(str(fp_sec.enemy_id), "", "hidden boss redacts enclosing enemy_id")
	assert_true(bool(fp_sec.boss_secrecy_preserved), "top-level boss_secrecy_preserved=true")
	assert_false(fp_sec_json.contains(secret_id), "sentinel boss ID appears NOWHERE in serialized fight_prep_context")
	assert_false(fp_sec_json.contains("Cửu Thiên Lôi Kiếp Sứ"), "hidden boss name appears NOWHERE in serialized fight_prep_context")
	assert_false(fp_sec_json.contains("LEAK_ME"), "arbitrary unwhitelisted odds fields stripped")
	assert_near(float(fp_sec.odds_preview.win_chance), 0.42, 1e-6, "safe numeric odds preserved")
	assert_eq(str(fp_sec.odds_preview.band), "risky", "safe band enum preserved")
	s.pending_event = {}

	# 7b. net_arbitrage_view: great_seat beats town, shelf caps (herb_max=6), zero-wallet/zero-cargo, auction ETA.
	var pl_town: String = s.db.add(
		"places",
		{
			"name": "Thanh Trấn",
			"kind": "town",
			"type": "town",
			"market": true,
			"region_id": str(ctx.reg_a),
			"links": [{"to": str(ctx.pl_c), "seasons": 2.0, "mode": "road"}],
		}
	)
	var pl_gs: String = s.db.add(
		"places",
		{
			"name": "Thái Thanh Sơn Môn",
			"kind": "great_seat",
			"type": "great_seat",
			"market": true,
			"region_id": str(ctx.reg_a),
			"links": [{"to": str(ctx.pl_c), "seasons": 2.0, "mode": "road"}],
		}
	)
	# Replace reg_a places with [town, great_seat] (no city) to verify great_seat beats town!
	var ra_rec: Dictionary = s.db.get_record("regions", str(ctx.reg_a))
	ra_rec["places"] = [pl_town, pl_gs]
	s.db.put("regions", ra_rec)
	var pc_rec: Dictionary = s.db.get_record("places", str(ctx.pl_c))
	pc_rec["links"] = [{"to": pl_gs, "seasons": 2.0, "mode": "road"}, {"to": pl_town, "seasons": 2.0, "mode": "road"}]
	s.db.put("places", pc_rec)
	s.player.location_id = pl_gs
	s.knowledge.places[pl_gs] = true
	s.knowledge.places[pl_town] = true

	var herb_id: String = "bach_kim_hoa"
	var cls_k: String = WorldEconomy.class_of(gd, herb_id)
	var uval: float = TradeGoods.unit_value(gd, herb_id)
	var sect_a: String = s.db.add("sects", {"name": "Thanh Vân Tông", "key": "thanh_van", "kind": "great", "status": "active", "hq_place_id": pl_gs, "region_id": str(ctx.reg_a), "dials": {"openness": 2}, "treasury": 20000, "members": [s.player.id]})
	var gs_mut: Dictionary = s.db.get_record("places", pl_gs)
	gs_mut["sect_id"] = sect_a
	gs_mut["holder"] = sect_a
	s.db.put("places", gs_mut)
	var sect_c: String = s.db.add("sects", {"name": "Xích Diễm Tông", "key": "xich_diem", "kind": "great", "status": "active", "hq_place_id": str(ctx.pl_c), "region_id": str(ctx.reg_c), "dials": {"openness": 3}, "treasury": 20000})
	s.db.add(WorldEconomy.TABLE, {"sect_id": sect_a, "pool": 50000.0, "regions": {str(ctx.reg_a): {"d_r": {cls_k: 5000.0}}}, "classes": {cls_k: {"p": 1.0, "d_tot": 5000.0, "pool": {herb_id: uval * 100.0}}}})
	s.db.add(WorldEconomy.TABLE, {"sect_id": sect_c, "pool": 50000.0, "regions": {str(ctx.reg_c): {"d_r": {cls_k: 5000.0}}}, "classes": {cls_k: {"p": 2.6, "d_tot": 5000.0, "pool": {herb_id: 0.0}}}})
	MoneyLedger.new(s.db)
	s.db.put(MoneyLedger.TABLE, {"id": "pool:%s" % sect_c, "balance": 50000.0})

	var snap_arb := _snapshot_state(s)
	var arb_ok: Dictionary = _QueryMarket.net_arbitrage_view(s)
	_assert_unmutated(s, snap_arb, "net_arbitrage_view great_seat")
	assert_true(int(arb_ok.profitable_count) >= 1)
	var r0: Dictionary = arb_ok.routes[0]
	assert_eq(str(r0.origin_place_id), pl_gs, "great_seat outranks town as market hub")
	assert_eq(str(r0.origin_place_kind), "great_seat")
	assert_true(int(r0.shelf_avail_units) <= 6, "herb shelf cap <= 6 (herb_max) enforced despite 100-unit pool")
	assert_true(int(r0.executable_units) <= 6 and int(r0.executable_units) > 0)

	# Zero wallet -> 0 executable routes, surfaced in hypothetical_routes with wallet_blocked=true!
	var saved_lt: int = s.player.linh_thach
	s.player.linh_thach = 0
	var arb_zero_w: Dictionary = _QueryMarket.net_arbitrage_view(s)
	assert_eq(int(arb_zero_w.profitable_count), 0, "0 LT excludes unaffordable routes from profitable_count")
	assert_true(Array(arb_zero_w.routes).is_empty(), "0 LT returns no executable routes")
	assert_true(int(arb_zero_w.hypothetical_count) >= 1, "hypothetical routes surfaced separately")
	var hr0: Dictionary = arb_zero_w.hypothetical_routes[0]
	assert_eq(int(hr0.executable_units), 0)
	assert_eq(int(hr0.realized_net_profit), 0)
	assert_true(bool(hr0.wallet_blocked))
	assert_true(int(hr0.hypothetical_net_profit) > 0)
	s.player.linh_thach = saved_lt

	# Zero free cargo -> 0 executable routes, cargo_blocked=true!
	var cap_c: int = Market.cargo_capacity(gd, s.db, s.player.id)
	var heavy_mat_id: String = s.db.add("items", {"kind": "material", "template": "thiet_khoang", "owner_id": s.player.id, "qty": cap_c + 100})
	var arb_zero_c: Dictionary = _QueryMarket.net_arbitrage_view(s)
	assert_eq(int(arb_zero_c.profitable_count), 0, "0 free cargo excludes routes from profitable_count")
	assert_true(int(arb_zero_c.hypothetical_count) >= 1)
	assert_true(bool(arb_zero_c.hypothetical_routes[0].cargo_blocked))
	assert_eq(int(arb_zero_c.hypothetical_routes[0].executable_units), 0)
	s.db.remove("items", heavy_mat_id)

	# Auction ETA accounts for ceil(season_time_used + travel_s)!
	s.season_time_used = 0.5
	s.db.add(
		_MarketAuctions.TABLE,
		{
			"place_id": str(ctx.pl_c),
			"place_name": "Xích Diễm Thành",
			"place_kind": "city",
			"status": "announced",
			"announce_season": now_s - 1,
			"fire_season": now_s + 2,
			"watched": true,
			"lots": [],
		}
	)
	var cal_t: Dictionary = _QueryMarket.continental_auctions_view(s)
	assert_eq(int(cal_t.auctions[0].arrival_seasons), 3, "ceil(0.5 used + 2.0 travel) = 3 arrival seasons")
	assert_false(bool(cal_t.auctions[0].can_arrive_in_time), "3 arrival seasons > 2 until_open -> cannot arrive in time")
	s.season_time_used = 0.0

	# 7c. Sect Query Eligibility Parity (Treasury + Penniless Elder Press vs Soothe + Thiên Xu war/truce filter + stipend).
	s.player.sect_id = sect_a
	s.player.sect_rank = "truong_lao"
	s.player.linh_thach = 0
	s.db.put(
		SectMembers.TABLE,
		{
			"id": "%s:%s" % [sect_a, s.player.id],
			"sect": sect_a,
			"person": s.player.id,
			"standing": 50.0,
			"contribution": 0,
			"treasury_bought_season": now_s,
			"treasury_bought_slots": ["%s:%d:0" % [sect_a, now_s]],
		}
	)
	s.db.add("sects", {"name": "Tiểu Phụ Tông", "key": "tieu_phu", "kind": "minor", "status": "active", "lord_id": sect_a, "loyalty": 50.0, "region_id": str(ctx.reg_a), "treasury": 1000, "members": []})
	var war_sect: String = s.db.add("sects", {"name": "Chiến Tông", "key": "chien_tong", "kind": "great", "status": "active", "region_id": str(ctx.reg_b), "compact_breach": 2.5})
	var truce_sect: String = s.db.add("sects", {"name": "Hòa Ước Tông", "key": "hoa_uoc", "kind": "great", "status": "active", "region_id": str(ctx.reg_b), "compact_breach": 2.5})
	var ok_sect: String = s.db.add("sects", {"name": "Bá Đạo Tông", "key": "ba_dao", "kind": "great", "status": "active", "region_id": str(ctx.reg_c), "compact_breach": 2.2})
	s.db.add(
		"sects",
		{
			"name": "Thiên Xu Tông",
			"key": "thien_xu",
			"kind": "great",
			"status": "active",
			"compact_keeper": true,
			"region_id": str(ctx.reg_b),
			"relation": {war_sect: "war", truce_sect: "truce"},
			"wars": [war_sect],
			"truce": {truce_sect: 4},
		}
	)

	var pav_chk: Dictionary = GameQuery.sect_pavilion_and_treasury(s, sect_a)
	var sect_hall: Dictionary = GameQuery.sect(s, sect_a)
	assert_true(int(pav_chk.yearly_stipend_lt) > 0, "sect_pavilion_and_treasury exposes yearly_stipend_lt")
	assert_eq(int(sect_hall.yearly_stipend_lt), int(pav_chk.yearly_stipend_lt), "main sect DTO exposes matching yearly_stipend_lt")
	assert_eq(int(sect_hall.yearly_stipend_cp), int(pav_chk.yearly_stipend_cp), "main sect DTO exposes matching yearly_stipend_cp")
	assert_true(bool(pav_chk.at_sect_location))
	var t0: Dictionary = pav_chk.treasury_stock[0]
	assert_true(bool(t0.already_purchased), "slot 0 flagged already_purchased")
	assert_false(bool(t0.can_purchase), "already purchased slot cannot purchase")
	assert_eq(str(t0.reason), "already_purchased")

	var pol_chk: Dictionary = GameQuery.sect_politics_detail(s, sect_a)
	var vd: Dictionary = pol_chk.levers[SectPolitics.LEVER_VASSAL_DECREE]
	assert_true(bool(vd.available), "penniless elder can still press vassal")
	assert_true(bool(vd.mode_details.press.available), "press mode available at 0 LT / 0 CP")
	assert_eq(int(vd.mode_details.press.stone_cost), 0)
	assert_eq(int(vd.mode_details.press.contrib_cost), 0)
	assert_false(bool(vd.mode_details.soothe.available), "soothe mode unavailable at 0 LT / 0 CP")
	var pet_ids: Array = Array(pol_chk.levers[SectPolitics.LEVER_PETITION_THIEN_XU].eligible_targets).map(func(x): return str(x.id))
	assert_false(pet_ids.has(war_sect), "sect already at war with Thiên Xu filtered out")
	assert_false(pet_ids.has(truce_sect), "sect under truce with Thiên Xu filtered out")
	assert_true(pet_ids.has(ok_sect), "eligible breaching sect remains")

	# 7d. ItemCard distinct matched_art_count + build_delta parity + pending_masteries + replace_item_id + benchmark.
	var syn_art := {
		"kind": "artifact",
		"name": "Tam Trọng Hỏa Kiếm",
		"modifiers": [
			{"key": "damage_pct", "value": 10.0, "scope": ["fire"]},
			{"key": "crit_pct", "value": 5.0, "scope": ["fire"]},
			{"key": "art_speed_pct", "value": 8.0, "scope": ["fire"]},
		],
	}
	var card_1art: Dictionary = ItemCard.build(
		gd,
		syn_art,
		{
			"compare_against": {"kind": "artifact", "name": "Old"},
			"compare_slot": "weapon",
			"active_art_tags": [["fire", "sword"]],
			"delta_power": 10.0,
		}
	)
	assert_eq(int(card_1art.compare.matching_mods_mine), 3, "3 mods matched")
	assert_eq(int(card_1art.compare.matched_art_count), 1, "3 mods on 1 art reports matched_art_count=1 (not 3)")
	var card_0arts: Dictionary = ItemCard.build(
		gd,
		{"kind": "artifact", "name": "Unscoped", "modifiers": [{"key": "damage_pct", "value": 10.0}]},
		{
			"compare_against": {"kind": "artifact", "name": "Old"},
			"compare_slot": "weapon",
			"active_art_tags": [],
			"delta_power": 5.0,
		}
	)
	assert_eq(int(card_0arts.compare.matching_mods_mine), 1)
	assert_eq(int(card_0arts.compare.matched_art_count), 0, "0 active arts reports matched_art_count=0")

	var items_fac := ItemFactory.new(gd)
	var trng := RandomNumberGenerator.new()
	trng.seed = 31337
	var it_a: Dictionary = items_fac.artifact(trng, 1, 1, "hoa", "phi_kiem")
	it_a["owner_id"] = s.player.id
	var it_a_id: String = s.db.add("items", it_a)
	var it_b: Dictionary = items_fac.artifact(trng, 2, 3, "hoa", "phi_kiem")
	it_b["owner_id"] = s.player.id
	var it_b_id: String = s.db.add("items", it_b)
	s.player.equipped = [it_a_id]
	var bd_rep: Dictionary = GameQuery.build_delta(s, {"equip": it_b_id, "slot": "weapon", "replace_item_id": it_a_id})
	var card_sess: Dictionary = ItemCard.build(
		gd,
		s.db.peek_record("items", it_b_id),
		{"compare_against": s.db.peek_record("items", it_a_id), "compare_slot": "weapon", "session": s}
	)
	assert_eq(str(bd_rep.displaced_item_id), it_a_id)
	assert_near(float(card_sess.compare.delta_power), float(bd_rep.delta_power), 1e-6, "ItemCard and build_delta agree exactly")

	# pending_masteries mods included in build_delta
	var fire_opts: Array = DaoDoMastery.group_options(gd, "fire_offense")
	if not fire_opts.is_empty():
		var m_id: String = str((fire_opts[0] as Dictionary).get("id", ""))
		var bd_m: Dictionary = GameQuery.build_delta(s, {"pending_masteries": {"c_test": m_id}})
		assert_true(
			Array(bd_m.matched_mods).any(func(mm): return str(mm.get("source_kind", "")) == "mastery"),
			"build_delta includes pending_masteries mods"
		)

	# Benchmark exclude_consumables, tran_phap cache key, and win_pct / draw_pct / score_pct split.
	var bm1: Dictionary = GameQuery.benchmark_vs_reference(s, 4)
	assert_true(bool(bm1.exclude_consumables), "benchmark excludes consumables")
	assert_true(Dictionary(bm1.typical).has("win_pct") and Dictionary(bm1.typical).has("draw_pct") and Dictionary(bm1.typical).has("score_pct"))
	var exp_win_pct: float = snappedf(float(int(bm1.typical.wins)) / float(int(bm1.typical.samples)) * 100.0, 0.1)
	var exp_score_pct: float = snappedf((float(int(bm1.typical.wins)) + 0.5 * float(int(bm1.typical.draws))) / float(int(bm1.typical.samples)) * 100.0, 0.1)
	assert_near(float(bm1.typical.win_pct), exp_win_pct, 1e-5, "win_pct is wins only")
	assert_near(float(bm1.typical.score_pct), exp_score_pct, 1e-5, "score_pct is (wins + 0.5*draws)/n")
	s.player.skills["tran_phap"] = {"level": 4, "xp": 0.0}
	var bm2: Dictionary = GameQuery.benchmark_vs_reference(s, 4)
	assert_false(bool(bm2.cached), "changing tran_phap invalidates benchmark cache")
	assert_true(str(bm2.build_hash) != str(bm1.build_hash), "tran_phap change updates build_hash")

	# 7e. Sanctuary preview formula (1.0 + reduction, affordability) & Wave C UI seams.
	var gp_sanc: Dictionary = GreatProjects.make_record(pl_gs, 10, "", "tinh_that", 2)
	gp_sanc["standing_state"] = GreatProjects.STANDING_INTACT
	gp_sanc["refinement"] = 1
	s.db.put(GreatProjects.TABLE, gp_sanc)
	s.player.realm_index = 4
	s.player.level = 110
	s.player.level_peak = 110
	s.player.stage = 3
	s.player.linh_thach = 50000
	var bt_raw: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, s.db, s.player, pl_gs)
	var expected_sanc_mult: float = clampf(1.0 + (1.0 - clampf(float(bt_raw.get("backlash_mult", 1.0)), 0.5, 1.0)), 1.0, 1.5)
	var asc_aff: Dictionary = GameQuery.ascension_preview(s)
	assert_near(float(asc_aff.sanctuary_prep_mult), expected_sanc_mult, 1e-5, "ascension_preview uses 1.0 + reduction (not 1/backlash)")
	# Unentitled tribulation_prep override away from sanctuary is ignored.
	s.player.location_id = str(ctx.pl_b)
	s.tribulation_prep = {"sanctuary_prep_mult": 1.5}
	var asc_no_gp: Dictionary = GameQuery.ascension_preview(s)
	assert_near(float(asc_no_gp.sanctuary_prep_mult), 1.0, 1e-5, "unentitled sanctuary_prep_mult override ignored")
	s.tribulation_prep = {}
	s.player.location_id = pl_gs

	# Wave C UI Seams: preview_heir_estate, board_rumor_leads, modal_action_preflight (strict ADR-0006 pure-peek).
	s._last_death_disciples = [str(ctx.foe_id)]
	var snap_wc := _snapshot_state(s)
	var est_prev: Dictionary = GameQuery.preview_heir_estate(s, str(ctx.foe_id), [it_b_id], {"inherit_abode_escrow": true})
	assert_true(bool(est_prev.ok), "GameQuery.preview_heir_estate succeeds for eligible heir candidate")
	var leads: Array = GameQuery.board_rumor_leads(s)
	assert_true(leads is Array, "GameQuery.board_rumor_leads returns Array")
	s.player.linh_thach = 5
	var pre_cd: Dictionary = GameQuery.modal_action_preflight(s, "closed_door", {"years": 2})
	assert_true(bool(pre_cd.ok))
	assert_eq(int(pre_cd.seasons), 8, "2-year closed_door modal badge = 8 seasons")
	assert_true(Array(pre_cd.watched_auctions).size() >= 1, "watched auction conflict flagged in modal_action_preflight")
	var pre_del: Dictionary = GameQuery.modal_action_preflight(s, "quest_deliver")
	assert_eq(int(pre_del.seasons), 0, "quest_deliver modal badge = 0 seasons")
	s.player.linh_thach = 50000
	_assert_unmutated(s, snap_wc, "Wave C UI seams (preview_heir_estate, board_rumor_leads, modal_action_preflight)")
	s.shutdown()


# =============================================================================
# 8. Wave C.5 — Pure-Peek Facade Helpers (Lenses, Clues, Travel, Way, Respec, Ascension)
# =============================================================================
func test_wave_c5_pure_peek_facade_lenses_clues_travel_way_respec_and_ascension() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var gd: GameData = s.gd
	var now_s: int = s.season_index()

	# Setup two great sects with one active war (ws=28) and two ended/non-active wars that must be skipped!
	var sect_a: String = s.db.add(
		"sects",
		{
			"name": "Thanh Vân Tông",
			"key": "thanh_van",
			"kind": "great",
			"status": "active",
			"hq_place_id": str(ctx.pl_a),
			"region_id": str(ctx.reg_a),
		}
	)
	var sect_b: String = s.db.add(
		"sects",
		{
			"name": "Huyền Ngọc Tông",
			"key": "huyen_ngoc",
			"kind": "great",
			"status": "active",
			"hq_place_id": str(ctx.pl_b),
			"region_id": str(ctx.reg_b),
		}
	)
	var pa_rec: Dictionary = s.db.get_record("places", str(ctx.pl_a))
	pa_rec["tile"] = [10, 12]
	pa_rec["sect_id"] = sect_a
	s.db.put("places", pa_rec)
	var pb_rec: Dictionary = s.db.get_record("places", str(ctx.pl_b))
	pb_rec["tile"] = [18, 22]
	pb_rec["sect_id"] = sect_b
	s.db.put("places", pb_rec)
	var ra_rec: Dictionary = s.db.get_record("regions", str(ctx.reg_a))
	ra_rec["holder"] = sect_a
	ra_rec["centre"] = [10, 12]
	s.db.put("regions", ra_rec)
	var rb_rec: Dictionary = s.db.get_record("regions", str(ctx.reg_b))
	rb_rec["holder"] = sect_b
	rb_rec["centre"] = [18, 22]
	s.db.put("regions", rb_rec)

	s.db.put(
		"world",
		{
			"id": SectPolitics.WARS,
			"next": 4,
			"wars": [
				{"id": "war1", "a": sect_a, "d": sect_b, "ws": 28, "score": 999, "seasons": 3, "status": "active", "ended": false},
				{"id": "war2", "a": sect_b, "d": sect_a, "ws": 50, "ended": true, "status": "active"},
				{"id": "war3", "a": sect_a, "d": sect_b, "ws": 40, "ended": false, "status": "ended"},
			],
		}
	)

	# Activate a Beast Tide in reg_b for qi_danger_lens!
	s.db.put(
		"world",
		{
			"id": EvergreenWorldCycles.WORLD_STATE_ID,
			"active_cycles": [
				{
					"id": "bt_reg_b",
					"cycle_id": EvergreenWorldCycles.CYCLE_BEAST_TIDE,
					"kind": EvergreenWorldCycles.CYCLE_BEAST_TIDE,
					"region_id": str(ctx.reg_b),
					"start_season": now_s - 1,
					"expires_season": now_s + 4,
					"danger_bonus": 2,
					"hazard_mult": 1.75,
				}
			],
		}
	)

	# Seed active + debunked discovery clues in MapKnowledge
	s.db.put("world", {"id": "w_meta", "ledger": {"slot_1": {"kind": "blessed_land", "family": "slot"}}})
	s.knowledge.clues = [
		{
			"id": "clue_active_1",
			"slot": "slot_1",
			"region": str(ctx.reg_a),
			"kind": "rumour",
			"quality": 0.5,
			"searches_done": 1,
			"cumulative_coverage": 0.35,
			"debunked": false,
		},
		{
			"id": "clue_debunked_1",
			"slot": "slot_2",
			"region": str(ctx.reg_b),
			"kind": "rumour",
			"quality": 0.2,
			"searches_done": 3,
			"cumulative_coverage": 0.95,
			"debunked": true,
		},
	]

	# Give the player a utility travel talisman (`suc_dia` + `an_than`) and toggle them ON for travel comparison
	s.db.add(
		"items",
		{
			"kind": "talisman",
			"template": "suc_dia",
			"name": "Súc Địa Phù",
			"owner_id": s.player.id,
			"qty": 2,
			"tier": 1,
		}
	)
	s.db.add(
		"items",
		{
			"kind": "talisman",
			"template": "an_than",
			"name": "Ẩn Thân Phù",
			"owner_id": s.player.id,
			"qty": 2,
			"tier": 1,
		}
	)
	s._travel_talisman_toggles = {"use_suc_dia": true, "use_an_than": true}

	# Configure sect enforcement warning then expulsion states
	s.player.sect_id = sect_a
	s.db.put(
		SectMembers.TABLE,
		{
			"id": "%s:%s" % [sect_a, s.player.id],
			"sect": sect_a,
			"person": s.player.id,
			"standing": -10.0,
			"enforcement_warning": true,
			"expelled_from_sect": false,
		}
	)

	var snap := _snapshot_state(s)

	# 1) diplo_war_lens
	var dw: Dictionary = GameQuery.diplo_war_lens(s)
	assert_eq(Array(dw.active_wars).size(), 1, "skips ended and non-active wars")
	assert_eq(int(dw.active_wars[0].ws), 28, "reads live ws (NOT score=999)")
	assert_eq(int(dw.active_wars[0].attacker_score), 28, "attacker gets +ws")
	assert_eq(int(dw.active_wars[0].defender_score), -28, "defender gets -ws")
	assert_eq(int(dw.war_sects[sect_a][0].score), 28, "attacker war_sects signed +ws")
	assert_eq(int(dw.war_sects[sect_b][0].score), -28, "defender war_sects signed -ws")
	assert_true(Dictionary(dw.place_ownership).has(str(ctx.pl_a)), "known place ownership projected")
	assert_false(Dictionary(dw.place_ownership).has(str(ctx.pl_closed)), "unknown hidden place filtered out")
	assert_eq(str(dw.place_ownership[str(ctx.pl_a)].sect_id), sect_a)
	assert_true(bool(dw.place_ownership[str(ctx.pl_a)].at_war))
	assert_eq(Array(dw.belligerent_hqs).size(), 2, "belligerent HQ markers projected")

	# 2) qi_danger_lens
	var qdl: Dictionary = GameQuery.qi_danger_lens(s)
	assert_eq(int(qdl.season), now_s)
	assert_true(Dictionary(qdl.beast_tides_by_region).has(str(ctx.reg_b)), "active Beast Tide exposed per region")
	var found_pl_b_bt: bool = false
	for raw_pl in Array(qdl.places):
		var pld: Dictionary = raw_pl as Dictionary
		if str(pld.get("id", "")) == str(ctx.pl_b):
			found_pl_b_bt = bool(pld.get("beast_tide_active", false)) and int(pld.get("effective_danger", 0)) > int(pld.get("danger", 0))
	assert_true(found_pl_b_bt, "qi_danger_lens reflects Beast Tide danger bonus on visible place")

	# 3) discovery_clues_view
	var dcv: Dictionary = GameQuery.discovery_clues_view(s)
	assert_eq(Array(dcv.clues).size(), 2, "returns both active and debunked clues")
	assert_eq(Array(dcv.active_clues).size(), 1, "active_clues filters non-debunked")
	assert_eq(Array(dcv.debunked_clues).size(), 1, "debunked_clues filters debunked")
	assert_true(bool(dcv.has_searchable_clues_in_region), "has_searchable_clues_in_region true in reg_a")
	assert_true(bool(dcv.active_clues[0].can_corroborate), "active clue with local non-hostile contact is corroboratable")
	assert_true(bool(dcv.active_clues[0].can_discard), "active clue is discardable")
	assert_false(bool(dcv.debunked_clues[0].can_corroborate), "debunked clue cannot be corroborated")
	assert_true(bool(dcv.debunked_clues[0].can_discard), "debunked clue can be discarded")

	# 4) places_travel_comparison
	var ptc: Dictionary = GameQuery.places_travel_comparison(s, str(ctx.pl_c))
	assert_true(bool(ptc.ok), "travel comparison succeeds for reachable destination")
	assert_true(bool(ptc.active_talismans.use_suc_dia) and bool(ptc.active_talismans.use_an_than), "active utility talismans forwarded")
	assert_true(bool(ptc.fastest.use_suc_dia) and bool(ptc.safest.use_suc_dia), "suc_dia applied to fastest and safest routes")
	assert_true(float(ptc.talisman_effects.fastest_seasons_saved) > 0.0, "suc_dia seasons_saved projected")
	assert_true(float(ptc.talisman_effects.fastest_risk_reduction) > 0.0, "an_than risk reduction projected")

	# 5) retreat_wake_prefs
	var rwp: Dictionary = GameQuery.retreat_wake_prefs(s)
	assert_false(rwp.is_empty(), "retreat_wake_prefs returns effective defaults")
	rwp["__mutated_probe"] = true
	assert_false(s.retreat_wake_prefs.has("__mutated_probe"), "retreat_wake_prefs returns a detached copy")

	# 6) sect_enforcement_view
	var enf_w: Dictionary = GameQuery.sect_enforcement_view(s, sect_a)
	assert_eq(str(enf_w.get("status", "")), "warning")
	assert_true(bool(enf_w.get("warning", false)))
	assert_false(bool(enf_w.get("expelled", false)))
	assert_true(GameQuery.sect_enforcement_view(s, sect_b).is_empty(), "clean sect returns {}")

	# 7) way_effect_not_run_map
	var wmap: Dictionary = GameQuery.way_effect_not_run_map(s)
	assert_true(wmap.has("Innate Understanding"), "Innate Understanding present in way_effect_not_run_map")
	assert_false(bool(wmap["Innate Understanding"].not_run), "Innate Understanding never flagged not_run")
	assert_true(bool(wmap["Innate Understanding"].out_of_fight_live), "Innate Understanding marked out_of_fight_live=true")
	assert_true(wmap.has("The Avatar Walks"), "The Avatar Walks present in way_effect_not_run_map")
	assert_false(bool(wmap["The Avatar Walks"].not_run), "The Avatar Walks never flagged not_run")
	assert_true(bool(wmap["The Avatar Walks"].out_of_fight_live), "The Avatar Walks marked out_of_fight_live=true")
	assert_true(wmap.has("Memory of Lives"), "unimplemented out-of-fight Way effect present")
	assert_true(bool(wmap["Memory of Lives"].not_run), "unimplemented Way effect remains not_run=true")
	assert_false(bool(wmap["Memory of Lives"].out_of_fight_live), "unimplemented Way effect out_of_fight_live=false")

	# 8) preview_respec_subtree
	var start_nid: int = int(s.player.tree_nodes[0]) if not s.player.tree_nodes.is_empty() else -1
	var rsub: Dictionary = GameQuery.preview_respec_subtree(s, start_nid)
	assert_false(bool(rsub.get("ok", true)), "cannot respec starting Dao Source root")
	assert_eq(str(rsub.get("reason_code", "")), "root_node")

	# 9) is_pinnacle_ascension_ready
	var req_lvl_data: int = int(TribulationRules.ascension_step(gd).get("required_level", gd.ladder().level_cap))
	var asc_low: Dictionary = GameQuery.is_pinnacle_ascension_ready(s)
	assert_false(bool(asc_low.ready), "Lv 30 is not pinnacle ascension ready")
	assert_false(bool(asc_low.can_open))
	assert_eq(int(asc_low.required_level), req_lvl_data, "required_level derived from TribulationRules.ascension_step")
	assert_eq(int(asc_low.level), 30)

	_assert_unmutated(s, snap, "Wave C.5 pure-peek facade queries (all 9 helpers)")

	# Verify pinnacle readiness at data-driven cap and blocked by pending event
	s.player.realm_index = gd.realms().size() - 1
	s.player.level = req_lvl_data
	s.player.level_peak = req_lvl_data
	s.player.stage = 3
	var asc_hi: Dictionary = GameQuery.is_pinnacle_ascension_ready(s)
	assert_true(bool(asc_hi.ready), "ready at data-driven required_level")
	assert_true(bool(asc_hi.can_open), "can_open true when no blocker active")
	s.pending_event = {"id": "ev_block", "choices": []}
	var asc_blk: Dictionary = GameQuery.is_pinnacle_ascension_ready(s)
	assert_true(bool(asc_blk.ready), "still ready when event pending")
	assert_false(bool(asc_blk.can_open), "can_open false while pending event active")
	s.pending_event = {}
	s.shutdown()


# =============================================================================
# 9. Wave C.5 — Odds Sanitization, Fight Prep Overrides/Colony, Build-Aware ItemCards,
#    Auction Watched, Preflight Upgrade, Benchmark Cache & Diagram Warnings
# =============================================================================
func test_wave_c5_odds_sanitization_prep_overrides_itemcard_auction_preflight_and_benchmark() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var gd: GameData = s.gd
	var now_s: int = s.season_index()

	# 1) _sanitize_odds_preview preserves real Foreseen trial fields while stripping dirty keys
	var raw_trial_odds := {
		"fight_odds": {
			"ok": true,
			"mode": "trial_fights",
			"situation": "foreseen",
			"chance": 0.75,
			"p_hat": 0.75,
			"wins": 18,
			"draws": 2,
			"losses": 4,
			"samples": 24,
			"ci_lo": 0.57,
			"ci_hi": 0.93,
			"ci_half": 0.173,
			"ci_half_width": 0.173,
			"ci_pct": 17,
			"median_s": 14.5,
			"display_pct": "75%",
			"enemy_id": str(ctx.foe_id),
			"enemy_name": "Hắc Y Khách",
			"secret_note": "DO_NOT_LEAK",
		}
	}
	var fp_ov: Dictionary = GameQuery.fight_prep_context(s, -1, "foreseen", raw_trial_odds, str(ctx.foe_id))
	assert_eq(str(fp_ov.enemy_id), str(ctx.foe_id), "enemy_id_override populates non-event enemy_id")
	assert_true(bool(fp_ov.enemy_intel.available), "enemy_id_override unlocks full Foreseen enemy_intel for non-event fight")
	assert_eq(str(fp_ov.enemy_intel.name), "Hắc Y Khách")
	var op: Dictionary = Dictionary(fp_ov.get("odds_preview", {}))
	assert_eq(str(op.get("mode", "")), "trial_fights", "mode preserved in sanitized Foreseen odds")
	assert_near(float(op.get("chance", -1.0)), 0.75, 1e-6, "chance preserved")
	assert_near(float(op.get("p_hat", -1.0)), 0.75, 1e-6, "p_hat preserved")
	assert_eq(int(op.get("wins", -1)), 18, "wins preserved")
	assert_eq(int(op.get("draws", -1)), 2, "draws preserved")
	assert_eq(int(op.get("losses", -1)), 4, "losses preserved")
	assert_eq(int(op.get("samples", -1)), 24, "samples preserved")
	assert_near(float(op.get("ci_lo", -1.0)), 0.57, 1e-6, "ci_lo preserved")
	assert_near(float(op.get("ci_hi", -1.0)), 0.93, 1e-6, "ci_hi preserved")
	assert_near(float(op.get("ci_half", -1.0)), 0.173, 1e-6, "ci_half preserved")
	assert_near(float(op.get("median_s", -1.0)), 14.5, 1e-6, "median_s preserved")
	assert_false(JSON.stringify(op).contains("DO_NOT_LEAK"), "unwhitelisted dirty strings stripped")
	assert_false(op.has("enemy_name"), "enemy_name stripped from odds_preview")

	# Secret boss via enemy_id_override stays 100% redacted!
	var secret_id: String = "tk_c5_override_secret"
	s.db.put("people", {"id": secret_id, "name": "Ẩn Thế Thiên Ma", "alive": true, "hidden_boss": true, "realm_index": 4, "stage": 3})
	var fp_sec_ov: Dictionary = GameQuery.fight_prep_context(s, -1, "foreseen", raw_trial_odds, secret_id)
	assert_true(bool(fp_sec_ov.boss_secrecy_preserved), "secret boss via enemy_id_override preserves secrecy")
	assert_eq(str(fp_sec_ov.enemy_id), "", "secret boss enemy_id redacted")
	assert_false(bool(fp_sec_ov.enemy_intel.available))
	assert_false(JSON.stringify(fp_sec_ov).contains("Ẩn Thế Thiên Ma"), "secret boss name never leaks via enemy_id_override")

	# 2) Alarm-upgraded effective situation on event choices (Codex #10)
	s.player.formations["canh_gioi_tran"] = 1
	s.player.location_id = s.player.home_id
	s.pending_event = {
		"id": "ev_c5_alarm",
		"place_id": s.player.home_id,
		"choices": [
			{"label": "Đấu pháp", "check": {"type": "combat", "enemy": str(ctx.foe_id), "situation": "ambush"}}
		],
	}
	var fp_alarm: Dictionary = GameQuery.fight_prep_context(s, 0, "ambush")
	assert_true(bool(fp_alarm.alarm_stepped), "Alarm Array steps ambush at home")
	assert_eq(str(fp_alarm.situation), "foreseen", "fight_prep_context respects alarm-upgraded foreseen situation even if raw ambush passed")
	s.pending_event = {}
	s.player.formations.erase("canh_gioi_tran")

	# 3) Colony deployment eligibility parity with GameSession.set_fight_prep_colony_deploy (Codex #20)
	var sp_ids: Array = Dictionary(gd.file("creatures_linh_trung").get("species", {})).keys()
	if not sp_ids.is_empty():
		s.player.insect_colonies = [
			{"id": "col_ok", "species_id": str(sp_ids[0]), "tier": 2, "count": 25, "mode": "maintain", "deploy_count": 10},
			{"id": "col_heirloom", "species_id": str(sp_ids[0]), "tier": 2, "count": 20, "mode": "maintain", "deploy_count": 10, "heirloom_locked": true},
			{"id": "col_high_tier", "species_id": str(sp_ids[0]), "tier": s.player.realm_index + 2, "count": 20, "mode": "maintain", "deploy_count": 10},
			{"id": "col_dormant", "species_id": str(sp_ids[0]), "tier": 1, "count": 20, "mode": "dormant", "deploy_count": 0},
		]
		var fp_col_f: Dictionary = GameQuery.fight_prep_context(s, -1, "foreseen")
		var by_cid: Dictionary = {}
		for sw in Array(fp_col_f.companions.swarms):
			by_cid[str(sw.id)] = sw
		assert_true(bool(by_cid["col_ok"].can_deploy), "normal active colony can deploy in foreseen")
		assert_eq(str(by_cid["col_ok"].deploy_locked_reason_key), "")
		assert_false(bool(by_cid["col_heirloom"].can_deploy), "heirloom_locked colony cannot deploy")
		assert_eq(str(by_cid["col_heirloom"].deploy_locked_reason_key), "ui.fight.prep.colony_locked_heirloom")
		assert_false(bool(by_cid["col_high_tier"].can_deploy), "tier > realm_index + 1 colony cannot deploy")
		assert_eq(str(by_cid["col_high_tier"].deploy_locked_reason_key), "ui.fight.prep.colony_locked_heirloom")
		assert_false(bool(by_cid["col_dormant"].can_deploy), "dormant colony cannot deploy")
		assert_eq(str(by_cid["col_dormant"].deploy_locked_reason_key), "ui.fight.prep.colony_locked_dormant")

		var fp_col_amb: Dictionary = GameQuery.fight_prep_context(s, -1, "ambush")
		for sw_a in Array(fp_col_amb.companions.swarms):
			assert_false(bool(sw_a.can_deploy), "ambush locks colony deploy overrides")
			assert_eq(str(sw_a.deploy_locked_reason_key), "ui.fight.prep.colony_locked_not_foreseen")

	# 4) Build-aware ItemCard in GameQuery.inventory() & QueryMarket (market_view, auction_view, barter_view)
	var items_fac := ItemFactory.new(gd)
	var trng := RandomNumberGenerator.new()
	trng.seed = 4242
	var eq_w: Dictionary = items_fac.artifact(trng, 1, 1, "hoa", "phi_kiem")
	eq_w["owner_id"] = s.player.id
	var eq_w_id: String = s.db.add("items", eq_w)
	var bag_w: Dictionary = items_fac.artifact(trng, 2, 3, "hoa", "phi_kiem")
	bag_w["owner_id"] = s.player.id
	var bag_w_id: String = s.db.add("items", bag_w)
	s.player.equipped = [eq_w_id]
	s.player.equip_slots = {eq_w_id: "weapon"}

	var inv_v: Dictionary = GameQuery.inventory(s)
	var bag_card: Dictionary = {}
	for row_i in Array(inv_v.get("items", [])):
		if str((row_i as Dictionary).get("id", "")) == bag_w_id:
			bag_card = Dictionary((row_i as Dictionary).get("card", {}))
			break
	assert_false(bag_card.is_empty(), "inventory row carries ItemCard")
	assert_true(Dictionary(bag_card.get("compare", {})).has("delta_power"), "inventory comparison card computes live delta_power")
	assert_true(Dictionary(bag_card.get("compare", {})).has("matched_art_count"), "inventory comparison card computes matched_art_count")

	# Auction view watched flag + build-aware lot card
	var auc_item: Dictionary = items_fac.artifact(trng, 2, 3, "hoa", "phi_kiem")
	auc_item["owner_id"] = "auction_house"
	var auc_item_id: String = s.db.add("items", auc_item)
	var auc_id: String = s.db.add(
		_MarketAuctions.TABLE,
		{
			"place_id": str(ctx.pl_a),
			"place_name": "Thanh Vân Thành",
			"place_kind": "city",
			"status": "announced",
			"announce_season": now_s - 1,
			"fire_season": now_s + 2,
			"watched": true,
			"lots": [{"lot_id": "lot_1", "item_id": auc_item_id, "status": "pending", "reserve": 100}],
		}
	)
	var av: Dictionary = _QueryMarket.auction_view(s, auc_id)
	assert_true(bool(av.get("watched", false)), "QueryMarket.auction_view exposes watched=true matching continental_auctions_view")
	assert_true(
		Dictionary(Dictionary(av.lots[0].get("card", {})).get("compare", {})).has("delta_power"),
		"auction lot ItemCard carries build-aware delta_power"
	)

	# Barter view build-aware NPC item card
	var foe_w: Dictionary = items_fac.artifact(trng, 2, 3, "hoa", "phi_kiem")
	foe_w["owner_id"] = str(ctx.foe_id)
	var foe_w_id: String = s.db.add("items", foe_w)
	var foe_rec: Dictionary = s.db.get_record("people", str(ctx.foe_id))
	foe_rec["attitude"] = 50
	s.db.put("people", foe_rec)
	var btv: Dictionary = GameQuery.barter_view(s, str(ctx.foe_id))
	var found_barter_cmp: bool = false
	for nrow in Array(btv.get("npc_items", [])):
		if str((nrow as Dictionary).get("id", "")) == foe_w_id:
			var nc: Dictionary = Dictionary((nrow as Dictionary).get("card", {}))
			found_barter_cmp = Dictionary(nc.get("compare", {})).has("delta_power")
	assert_true(found_barter_cmp, "barter_view NPC item carries build-aware ItemCard with delta_power")

	# 5) modal_action_preflight upgrades: safe_roads + talismans, retreat_until_ripe horizon,
	#    partial_season_lost warning, structured severity ("error"|"warning"), text_key, params, dedup
	s.season_time_used = 0.5
	var pf_craft: Dictionary = GameQuery.modal_action_preflight(s, "craft")
	var has_partial_warn: bool = false
	var seen_codes: Dictionary = {}
	for w in Array(pf_craft.get("warnings", [])):
		var wd: Dictionary = w as Dictionary
		var wcode: String = str(wd.get("code", ""))
		assert_false(seen_codes.has(wcode), "preflight warnings deduplicated by code")
		seen_codes[wcode] = true
		assert_true(str(wd.get("severity", "")) in ["error", "warning"], "severity strictly 'error' or 'warning'")
		assert_false(str(wd.get("text_key", "")).is_empty(), "every warning emits structured text_key")
		assert_true(wd.get("params", null) is Dictionary, "every warning emits structured params dict")
		if wcode == "partial_season_lost":
			has_partial_warn = true
			assert_eq(str(wd.get("severity", "")), "warning")
			assert_eq(int(wd.get("time_used_pct", 0)), 50)
	assert_true(has_partial_warn, "partial_season_lost emitted when season_time_used > 0 on full-season action")

	s.season_time_used = 0.0
	var pf_ripe_err: Dictionary = GameQuery.modal_action_preflight(s, "retreat_until_ripe", {"recipe_id": "nonexistent_recipe_xyz"})
	assert_eq(int(pf_ripe_err.seasons), 0, "invalid retreat_until_ripe reports 0 seasons instead of hardcoded 1 year")
	assert_true(bool(pf_ripe_err.get("has_errors", false)), "invalid retreat_until_ripe sets has_errors=true")
	assert_eq(str(pf_ripe_err.warnings[0].severity), "error")

	# Travel preflight forwards safe_roads and utility talismans
	s.db.add("items", {"kind": "talisman", "template": "suc_dia", "name": "Súc Địa Phù", "owner_id": s.player.id, "qty": 2, "tier": 1})
	var pf_tr_plain: Dictionary = GameQuery.modal_action_preflight(s, "travel", {"dest_id": str(ctx.pl_c), "safe_roads": false})
	var pf_tr_sd: Dictionary = GameQuery.modal_action_preflight(s, "travel", {"dest_id": str(ctx.pl_c), "safe_roads": false, "use_suc_dia": true})
	assert_true(int(pf_tr_sd.seasons) <= int(pf_tr_plain.seasons), "travel preflight forwards use_suc_dia")

	# 6) benchmark_vs_reference cache key includes art_guards and plain_order (Opus P1-1)
	var snap_bm := _snapshot_state(s)
	var bm_a: Dictionary = GameQuery.benchmark_vs_reference(s, 4)
	_assert_unmutated(s, snap_bm, "benchmark_vs_reference pure-peek")
	s.player.interaction_flags["art_guards"] = {"iron-spark": {"kind": "hp_below", "value": 50}}
	var bm_b: Dictionary = GameQuery.benchmark_vs_reference(s, 4)
	assert_false(bool(bm_b.cached), "changing art_guards invalidates benchmark cache")
	assert_true(str(bm_b.build_hash) != str(bm_a.build_hash), "art_guards change updates build_hash")
	s.player.interaction_flags["plain_order"] = ["iron-spark"]
	var bm_c: Dictionary = GameQuery.benchmark_vs_reference(s, 4)
	assert_false(bool(bm_c.cached), "changing plain_order invalidates benchmark cache")
	assert_true(str(bm_c.build_hash) != str(bm_b.build_hash), "plain_order change updates build_hash")

	# 7) diagram_view structured warnings carry node_idx, art_id, missing_tags, required_tag (Opus P2-3)
	var diag_w := {
		"id": "diag_c5_warn",
		"name": "Warn Array",
		"grade": 2,
		"max_level": 5,
		"reserve_share": 0.1,
		"nodes": [
			{"polarity": "+", "unlock": 1, "rule": {"type": "mod", "key": "damage_pct", "value": 20.0, "scope": ["sword"]}},
			{"polarity": "+", "unlock": 1, "rule": {"type": "adj_mod", "key": "art_speed_pct", "value": 15.0, "tag": "fire"}},
		],
		"links": [{"kind": "adj", "a": 1, "b": 2, "unlock": 1}],
	}
	var dv_w: Dictionary = GameQuery.diagram_view(
		gd, s.player, diag_w, 3, ["palm_art", "water_art"],
		{"palm_art": {"name": "Iron Palm", "icon": "", "tags": ["palm"]}, "water_art": {"name": "Mist Wave", "icon": "", "tags": ["cold"]}},
		0, s.sheet()
	)
	var w_by_code: Dictionary = {}
	for nw in Array(dv_w.node_warnings):
		w_by_code[str(nw.code)] = nw
	assert_true(w_by_code.has("scope_mismatch"))
	assert_eq(int(w_by_code["scope_mismatch"].node_idx), 0)
	assert_eq(str(w_by_code["scope_mismatch"].art_id), "palm_art")
	assert_true(Array(w_by_code["scope_mismatch"].missing_tags).has("sword"))
	assert_true(w_by_code.has("adj_tag_unmet"))
	assert_eq(int(w_by_code["adj_tag_unmet"].node_idx), 1)
	assert_eq(str(w_by_code["adj_tag_unmet"].art_id), "water_art")
	assert_eq(str(w_by_code["adj_tag_unmet"].required_tag), "fire")
	s.shutdown()


# =============================================================================
# 10. Round 2 Final Fixes — Council FR2-P1-01, FR2-P1-03, FR2-P1-04 & Codex R02/R13/R16
# =============================================================================
func test_round2_preflight_partial_aware_and_quests_journal_offsite_guard() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var pl_a: String = str(ctx.pl_a)
	var pl_b: String = str(ctx.pl_b)

	# FR2-P1-01: Cultivate / Explore / Mission are partial-aware (no false partial_season_lost popup),
	# whereas full-season non-scaling actions like Craft still warn when season_time_used > 0.
	s.season_time_used = 0.5
	var snap_pf := _snapshot_state(s)
	for partial_aid in ["cultivate", "explore", "mission", "Cultivate", "Explore", "Mission"]:
		var pf: Dictionary = GameQuery.modal_action_preflight(s, partial_aid)
		var codes: Array = Array(pf.get("warnings", [])).map(func(w): return str((w as Dictionary).get("code", "")))
		assert_false(
			codes.has("partial_season_lost"),
			"FR2-P1-01: '%s' must NOT emit false partial_season_lost warning" % partial_aid
		)
	var pf_craft: Dictionary = GameQuery.modal_action_preflight(s, "craft")
	var craft_codes: Array = Array(pf_craft.get("warnings", [])).map(func(w): return str((w as Dictionary).get("code", "")))
	assert_true(craft_codes.has("partial_season_lost"), "full-season 'craft' still emits partial_season_lost")
	_assert_unmutated(s, snap_pf, "modal_action_preflight FR2-P1-01")

	# FR2-P1-03: quests_journal() emits player_place_id and cur_stage emits at_stage_place accurately.
	var now_s: int = s.season_index()
	s.quests.put_quest(
		{
			"id": "q_r2_offsite",
			"player_id": s.player.id,
			"name": "Off-site Field Mission",
			"state": "active",
			"stage": 1,
			"deadline_season": now_s + 8,
			"plan": {"stages": [{"kind": "mission", "presence": "field", "place_id": pl_b, "description": "Patrol B"}]},
		}
	)
	s.quests.put_quest(
		{
			"id": "q_r2_onsite",
			"player_id": s.player.id,
			"name": "On-site Field Mission",
			"state": "active",
			"stage": 1,
			"deadline_season": now_s + 8,
			"plan": {"stages": [{"kind": "mission", "presence": "field", "place_id": pl_a, "description": "Patrol A"}]},
		}
	)
	s.quests.put_quest(
		{
			"id": "q_r2_anyplace",
			"player_id": s.player.id,
			"name": "Any-place Stage",
			"state": "active",
			"stage": 1,
			"deadline_season": now_s + 8,
			"plan": {"stages": [{"kind": "mission", "presence": "remote", "place_id": "", "description": "Anywhere"}]},
		}
	)
	var snap_q := _snapshot_state(s)
	var qj: Dictionary = GameQuery.quests_journal(s)
	_assert_unmutated(s, snap_q, "quests_journal FR2-P1-03")
	assert_eq(str(qj.get("player_place_id", "")), pl_a, "FR2-P1-03: quests_journal emits player_place_id")
	var by_id: Dictionary = {}
	for qv in Array(qj.get("active", [])):
		by_id[str((qv as Dictionary).get("id", ""))] = qv
	assert_true(by_id.has("q_r2_offsite") and by_id.has("q_r2_onsite") and by_id.has("q_r2_anyplace"))
	assert_false(
		bool(Dictionary(by_id["q_r2_offsite"].get("current_stage", {})).get("at_stage_place", true)),
		"FR2-P1-03: off-site field stage emits at_stage_place == false"
	)
	assert_true(
		bool(Dictionary(by_id["q_r2_onsite"].get("current_stage", {})).get("at_stage_place", false)),
		"FR2-P1-03: on-site field stage emits at_stage_place == true"
	)
	assert_true(
		bool(Dictionary(by_id["q_r2_anyplace"].get("current_stage", {})).get("at_stage_place", false)),
		"FR2-P1-03: stage with empty place_id emits at_stage_place == true"
	)
	s.shutdown()


func test_round2_sect_politics_rule28_claim_and_challenge_eligibility() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var now_s: int = s.season_index()

	var rival_id: String = s.db.add(
		"people",
		{
			"name": "Lâm Trưởng Lão",
			"alive": true,
			"is_player": false,
			"sect_id": "sect_r2_rule28",
			"sect_rank": "truong_lao",
			"realm_index": 3,
			"stage": 1,
			"location_id": str(ctx.pl_a),
		}
	)
	s.db.put(
		"sects",
		{
			"id": "sect_r2_rule28",
			"key": "r2_test_sect",
			"name": "Thanh Vân Tông",
			"kind": "minor",
			"status": "active",
			"leader_id": rival_id,
			"members": [s.player.id, rival_id],
			"pending_head_succession": {
				"status": "open",
				"player_id": s.player.id,
				"contender_id": rival_id,
				"contender_name": "Lâm Trưởng Lão",
				"expires_season": now_s + 4,
			},
		}
	)
	s.player.sect_id = "sect_r2_rule28"
	s.player.sect_rank = "noi_mon"
	s.player.realm_index = 1
	s.db.put(
		SectMembers.TABLE,
		{
			"id": "sect_r2_rule28:%s" % s.player.id,
			"sect": "sect_r2_rule28",
			"person": s.player.id,
			"standing": 10.0,
			"contribution": 100,
		}
	)

	# Case A: Ineligible rank / realm / standing / contribution -> both claim & challenge false with reasons.
	var snap_a := _snapshot_state(s)
	var pol_a: Dictionary = GameQuery.sect_politics_detail(s, "sect_r2_rule28")
	_assert_unmutated(s, snap_a, "sect_politics_detail FR2-P1-04 ineligible")
	assert_false(bool(pol_a.get("can_claim_head", true)), "ineligible member cannot claim head")
	assert_false(bool(pol_a.get("can_challenge_head", true)), "ineligible member cannot challenge head")
	assert_false(Array(pol_a.get("head_claim_reasons", [])).is_empty(), "head_claim_reasons populated")
	assert_false(Array(pol_a.get("head_challenge_reasons", [])).is_empty(), "head_challenge_reasons populated")
	var ps_a: Dictionary = Dictionary(pol_a.get("pending_head_succession", {}))
	assert_false(bool(ps_a.get("can_claim", true)), "pending_head_succession mirrors can_claim")
	assert_false(bool(ps_a.get("can_challenge", true)), "pending_head_succession mirrors can_challenge")
	assert_false(Array(ps_a.get("reasons", [])).is_empty(), "pending_head_succession mirrors reasons")

	# Case B: Eligible Elder, contested seat (living rival leader & contender) -> challenge true, claim false.
	s.player.sect_rank = "truong_lao"
	s.player.realm_index = 3
	s.db.put(
		SectMembers.TABLE,
		{
			"id": "sect_r2_rule28:%s" % s.player.id,
			"sect": "sect_r2_rule28",
			"person": s.player.id,
			"standing": 85.0,
			"contribution": 5000,
		}
	)
	var snap_b := _snapshot_state(s)
	var pol_b: Dictionary = GameQuery.sect_politics_detail(s, "sect_r2_rule28")
	_assert_unmutated(s, snap_b, "sect_politics_detail FR2-P1-04 contested")
	assert_true(bool(pol_b.get("can_challenge_head", false)), "eligible Elder can challenge contested head")
	assert_true(Array(pol_b.get("head_challenge_reasons", [])).is_empty(), "no challenge block reasons when eligible")
	assert_false(bool(pol_b.get("can_claim_head", true)), "cannot uncontested-claim while living contender holds seat")
	assert_false(Array(pol_b.get("head_claim_reasons", [])).is_empty(), "claim reason explains contested seat")
	var ps_b: Dictionary = Dictionary(pol_b.get("pending_head_succession", {}))
	assert_false(bool(ps_b.get("can_claim", true)), "pending_head_succession mirrors can_claim=false")
	assert_true(bool(ps_b.get("can_challenge", false)), "pending_head_succession mirrors can_challenge=true")

	# Case C: Vacant seat (no living leader, no living contender) -> eligible Elder can claim uncontested!
	var srec_c: Dictionary = s.db.get_record("sects", "sect_r2_rule28")
	srec_c["leader_id"] = ""
	srec_c["pending_head_succession"] = {
		"status": "open",
		"player_id": s.player.id,
		"contender_id": "",
		"expires_season": now_s + 4,
	}
	s.db.put("sects", srec_c)
	var snap_c := _snapshot_state(s)
	var pol_c: Dictionary = GameQuery.sect_politics_detail(s, "sect_r2_rule28")
	_assert_unmutated(s, snap_c, "sect_politics_detail FR2-P1-04 vacant")
	assert_true(bool(pol_c.get("can_claim_head", false)), "eligible Elder can claim vacant uncontested seat")
	assert_true(Array(pol_c.get("head_claim_reasons", [])).is_empty(), "vacant claim has zero block reasons")
	var ps_c: Dictionary = Dictionary(pol_c.get("pending_head_succession", {}))
	assert_true(bool(ps_c.get("can_claim", false)), "pending_head_succession mirrors can_claim=true on vacant seat")
	assert_true(Array(ps_c.get("reasons", [])).is_empty(), "pending_head_succession mirrors empty reasons when eligible")
	s.shutdown()


func test_round2_spar_attrition_exemption_talisman_pool_flags_and_stable_ids() -> void:
	var ctx: Dictionary = _make_session()
	var s: GameSession = ctx.session
	var gd: GameData = s.gd

	# Add a loyal beast, an active insect colony, a known diagram, and a slotted combat talisman.
	var beast_id: String = s.db.add(
		"people",
		{
			"name": "Hỏa Vũ Hạc",
			"alive": true,
			"is_beast": true,
			"owner_id": s.player.id,
			"realm_index": 2,
			"stage": 0,
			"loyalty": 85,
			"active_in_combat": true,
			"species": "crane",
			"element": "hoa",
			"location_id": s.player.location_id,
		}
	)
	s.player.beasts.append(beast_id)
	var sp_map: Dictionary = Dictionary(gd.file("creatures_linh_trung").get("species", {}))
	var sp_ids: Array = sp_map.keys()
	assert_false(sp_ids.is_empty(), "insect species catalog loaded")
	var first_sp_id: String = str(sp_ids[0])
	s.player.insect_colonies.append(
		{
			"id": "col_r2_1",
			"species_id": first_sp_id,
			"tier": 1,
			"count": 40,
			"mode": "maintain",
			"deploy_count": 20,
		}
	)
	var diags: Array = Array(Diagrams.cfg(gd).get("diagrams", []))
	assert_false(diags.is_empty(), "diagrams catalog loaded")
	var diag_id: String = str((diags[0] as Dictionary).get("id", ""))
	s.player.known_diagrams.append({"id": diag_id, "level": 2})
	s.player.diagram_preset_foreseen = {"id": diag_id, "level": 2, "placement": [], "lay": true}

	# Codex R02: combat vs friendly nonlethal spar attrition exemption
	var snap_fp := _snapshot_state(s)
	var fp_combat: Dictionary = GameQuery.fight_prep_context(s, -1, "foreseen", {}, str(ctx.foe_id), "combat")
	var fp_spar: Dictionary = GameQuery.fight_prep_context(s, -1, "foreseen", {}, str(ctx.foe_id), "spar")
	_assert_unmutated(s, snap_fp, "fight_prep_context Codex R02/R16")

	assert_false(bool(fp_combat.get("exempt_from_attrition", true)), "combat is not attrition-exempt")
	var cb0: Dictionary = fp_combat.companions.beasts[0]
	var cs0: Dictionary = fp_combat.companions.swarms[0]
	assert_false(bool(cb0.get("exempt_from_attrition", true)))
	assert_true(float(cb0.get("f6_loss_risk_pct", 0.0)) > 0.0, "combat beast shows nonzero F6 loss risk")
	assert_false(bool(cs0.get("exempt_from_attrition", true)))
	assert_true(float(cs0.get("f6_loss_risk_pct", 0.0)) > 0.0, "combat swarm shows nonzero F6 loss risk")
	assert_true(int(cs0.get("expected_lost", 0)) > 0, "combat swarm shows nonzero expected_lost")

	assert_eq(str(fp_spar.get("encounter_kind", "")), "spar")
	assert_true(bool(fp_spar.get("exempt_from_attrition", false)), "Codex R02: spar sets exempt_from_attrition=true")
	var sb0: Dictionary = fp_spar.companions.beasts[0]
	var ss0: Dictionary = fp_spar.companions.swarms[0]
	assert_true(bool(sb0.get("exempt_from_attrition", false)), "spar beast row exempt_from_attrition=true")
	assert_near(float(sb0.get("f6_loss_risk_pct", -1.0)), 0.0, 1e-6, "spar beast f6_loss_risk_pct == 0.0")
	assert_near(float(sb0.get("f6_narrow_win_risk_pct", -1.0)), 0.0, 1e-6, "spar beast narrow-win risk == 0.0")
	assert_eq(int(sb0.get("expected_lost", -1)), 0, "spar beast expected_lost == 0")
	assert_true(bool(ss0.get("exempt_from_attrition", false)), "spar swarm row exempt_from_attrition=true")
	assert_near(float(ss0.get("f6_loss_risk_pct", -1.0)), 0.0, 1e-6, "spar swarm f6_loss_risk_pct == 0.0")
	assert_near(float(ss0.get("attrition_risk_pct", -1.0)), 0.0, 1e-6, "spar swarm attrition_risk_pct == 0.0")
	assert_eq(int(ss0.get("expected_lost", -1)), 0, "spar swarm expected_lost == 0")
	assert_eq(int(ss0.get("est_loss_on_defeat", -1)), 0, "spar swarm est_loss_on_defeat == 0")
	assert_eq(int(ss0.get("est_loss_on_narrow_win", -1)), 0, "spar swarm est_loss_on_narrow_win == 0")

	# Codex R16: stable diagram_id/preset_id on named formation presets & species_id on swarms
	var presets: Array = Array(fp_combat.get("formation_presets", []))
	assert_true(presets.size() >= 2)
	var named_p: Dictionary = presets[1] as Dictionary
	assert_eq(str(named_p.get("diagram_id", "")), diag_id, "Codex R16: named preset carries stable diagram_id")
	assert_eq(str(named_p.get("preset_id", "")), diag_id, "Codex R16: named preset carries stable preset_id")
	assert_eq(str(cs0.get("species_id", "")), first_sp_id, "Codex R16: swarm carries stable species_id")
	assert_eq(
		str(cs0.get("name", "")),
		str(Dictionary(sp_map.get(first_sp_id, {})).get("name", first_sp_id)),
		"Codex R16: swarm name uses canonical English key with name_vi alongside"
	)

	# Codex R13: GameQuery.formations() pool preserves is_talisman & is_free_slot on every art
	s.db.add(
		"items",
		{
			"kind": "talisman",
			"template": "hoa_cau",
			"name": "Hỏa Cầu Phù",
			"owner_id": s.player.id,
			"qty": 3,
			"tier": 1,
		}
	)
	s.player.slotted_talismans = [{"template": "hoa_cau", "tier": 1, "guard": []}]
	var snap_f := _snapshot_state(s)
	var fm: Dictionary = GameQuery.formations(s)
	_assert_unmutated(s, snap_f, "formations Codex R13")
	var pool: Array = Array(fm.get("pool", []))
	assert_false(pool.is_empty(), "formation pool populated")
	var saw_talisman: bool = false
	var saw_regular: bool = false
	for raw_p in pool:
		var pd: Dictionary = raw_p as Dictionary
		assert_true(pd.has("is_talisman"), "Codex R13: pool art carries is_talisman")
		assert_true(pd.has("is_free_slot"), "Codex R13: pool art carries is_free_slot")
		if str(pd.get("id", "")).begins_with("tal:"):
			saw_talisman = true
			assert_true(bool(pd.get("is_talisman", false)), "slotted talisman art has is_talisman == true")
		else:
			saw_regular = true
			assert_false(bool(pd.get("is_talisman", true)), "ordinary art has is_talisman == false")
	assert_true(saw_talisman, "slotted combat talisman present in pool with is_talisman=true")
	assert_true(saw_regular, "ordinary art present in pool with is_talisman=false")
	s.shutdown()
