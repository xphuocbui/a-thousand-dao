extends DaoTestSuite
## Tier 2C Wave 1: WorldDB persistent, lazily-synced People Sim SoA verification.
## Covers full-build parity vs raw Dictionaries, incremental dirty-slot resync after
## add/put/mark_dead/remove/note_inh_sect/sect-leader swap, in-place mutation catch via
## get_record("people", pid), deferred _s2_age writeback + sync_age + flush_all_ages
## (keeping living_raw() zero-flush), and _living_slots exact insertion-order parity.

static var _cached_gd: GameData


static func _gd() -> GameData:
	if _cached_gd == null:
		_cached_gd = GameData.load_from("res://assets/data")
		_cached_gd.freeze()
	return _cached_gd


func _make_fixture_db() -> WorldDB:
	var db := WorldDB.new()
	db.put("regions", {"id": "r1", "name": "East"})
	db.put("regions", {"id": "r2", "name": "West"})
	db.put("places", {"id": "l1", "name": "Peak One", "region_id": "r1", "density": 1.4})
	db.put("places", {"id": "l2", "name": "Valley Two", "region_id": "r2", "density": 0.9})
	db.put("sects", {"id": "s1", "name": "Azure Sect", "hq_place_id": "l1", "leader_id": "p_leader"})
	db.put("sects", {"id": "s2", "name": "Iron Sect", "hq_place_id": "l2", "leader_id": ""})

	# Slot 0: living player (Core Formation + natal item).
	db.put("people", {
		"id": "p_hero",
		"name": "Player",
		"alive": true,
		"is_player": true,
		"age": 24.5,
		"realm_index": 2,
		"stage": 1,
		"location_id": "l1",
		"sect_id": "s1",
		"sect_rank": "noi_mon",
		"natal_item_id": "i_nat_hero",
		"linh_can": {"elements": {"kim": 70.0, "thuy": 50.0}, "variants": {}},
	})
	# Slot 1: sect leader, cast, rich family, perks (tho_nguyen + dao_cot), caps (6 + 22),
	# innate + non-innate variants, waning_years (Array form), gained + unhardened coping expiry,
	# tie_rows, prov/stone_boost, lifespan_bonus, bt_fate, authored fates (Dict form).
	db.put("people", {
		"id": "p_leader",
		"name": "Sect Leader",
		"alive": true,
		"age": 185.25,
		"realm_index": 3,
		"stage": 3,
		"location_id": "l1",
		"sect_id": "s1",
		"sect_rank": "tong_chu",
		"background": "rich_family",
		"cast_key": "hero_leader",
		"natal_item_id": "i_nat_leader",
		"lifespan_bonus": 35.0,
		"perks": ["tho_nguyen", "dao_cot", "unknown_perk"],
		"capabilities": [6, 22, 999],
		"linh_can": {"elements": {"kim": 80.0, "moc": 90.0}, "variants": {"phong": 60.0, "loi": 55.0}},
		"tie_rows": [
			{"stat": "cultivation_speed_pct", "value": 12.5},
			{"stat": "attack", "value": 99.0},
			{"stat": "cultivation_speed_pct", "value": -2.5},
		],
		"prov": 0.15,
		"stone_boost": 0.25,
		"bt_fate": {"realm": 3, "ok": true},
		"fates": {"0": "will", "1": "won't", "2": true, "3": false},
		"npc_traits": {
			"health": ["waning_years"],
			"gained": [{"id": "g1", "expires": 420}, {"id": "g2", "expires": 395}],
			"coping": {"id": "c1", "hardened": false, "expires": 388},
		},
	})
	# Slot 2: child of p_leader, hardened coping (expires must be ignored), waning String form,
	# attitude != 0, Array-form authored fates, realm < 2 with natal_item_id (not CF -> b7 = 0).
	db.put("people", {
		"id": "p_child",
		"name": "Young Disciple",
		"alive": true,
		"age": 31.0,
		"realm_index": 1,
		"stage": 2,
		"location_id": "l2",
		"sect_id": "",
		"parent_id": "p_leader",
		"attitude": -15,
		"natal_item_id": "i_not_cf",
		"linh_can": {"elements": {"hoa": 60.0, "tho": 60.0, "kim": 60.0, "moc": 60.0}, "variants": {"phong": 50.0, "huyet": 50.0}},
		"fates": ["wont", "will"],
		"npc_traits": {
			"health": "waning_years",
			"gained": [],
			"coping": {"id": "c2", "hardened": true, "expires": 100},
		},
	})
	# Slot 3: dead NPC with met_player = true.
	db.put("people", {
		"id": "p_dead",
		"name": "Fallen",
		"alive": false,
		"age": 99.0,
		"realm_index": 1,
		"stage": 0,
		"location_id": "l2",
		"sect_id": "s2",
		"met_player": true,
	})
	# Slot 4: player-owned Spirit Beast -> owner_slot == S2_OWNER_PLAYER (-2).
	db.put("people", {
		"id": "p_beast_pl",
		"name": "Player Fox",
		"alive": true,
		"is_beast": true,
		"owner_id": "p_hero",
		"age": 12.0,
		"realm_index": 1,
		"stage": 1,
		"location_id": "l1",
		"perks": ["tho_nguyen"],
		"fates": {"1": "will"},
	})
	# Slot 5: NPC-owned Spirit Beast -> owner_slot == p_leader slot (1).
	db.put("people", {
		"id": "p_beast_npc",
		"name": "Leader Crane",
		"alive": true,
		"is_beast": true,
		"owner_id": "p_leader",
		"age": 40.0,
		"realm_index": 2,
		"stage": 0,
		"location_id": "l1",
	})
	# Slot 6: wild Spirit Beast -> owner_slot == -1.
	db.put("people", {
		"id": "p_beast_wild",
		"name": "Wild Wolf",
		"alive": true,
		"is_beast": true,
		"owner_id": "",
		"age": 8.0,
		"realm_index": 0,
		"stage": 2,
		"location_id": "l2",
	})
	# Slot 7: beast with dangling nonexistent owner_id -> owner_slot == S2_OWNER_MISSING (-3).
	db.put("people", {
		"id": "p_beast_dangling",
		"name": "Lost Hound",
		"alive": true,
		"is_beast": true,
		"owner_id": "p_ghost_999",
		"age": 15.0,
		"realm_index": 0,
		"stage": 0,
		"location_id": "l2",
	})
	return db


func test_initial_build_parity_against_raw_dicts() -> void:
	var gd: GameData = _gd()
	var db: WorldDB = _make_fixture_db()
	var ctx := {"gd": gd, "geo_sig": "fixture_v1"}
	db.ensure_people_soa(ctx)

	assert_true(db._s2_soa_ready, "SoA marked ready after initial build")
	assert_eq(db._s2_geo_sig, "fixture_v1", "geo_sig stored")
	assert_eq(db._s2_full_builds, 1, "exactly 1 full build")
	assert_eq(db._s2_dirty_queue.size(), 0, "dirty queue drained")
	assert_eq(db._slot_recs.size(), 8, "all 8 people have slots")

	# Verify exact slot-by-slot parity across all 21 columns.
	var sl_hero: int = int(db._person_slot["p_hero"])
	var sl_lead: int = int(db._person_slot["p_leader"])
	var sl_child: int = int(db._person_slot["p_child"])
	var sl_dead: int = int(db._person_slot["p_dead"])
	var sl_bpl: int = int(db._person_slot["p_beast_pl"])
	var sl_bnpc: int = int(db._person_slot["p_beast_npc"])
	var sl_bwild: int = int(db._person_slot["p_beast_wild"])
	var sl_bdang: int = int(db._person_slot["p_beast_dangling"])

	# Flags bitmask checks (all 8 bits).
	assert_eq(
		int(db._s2_flags[sl_hero]),
		WorldDB.S2_FLAG_ALIVE | WorldDB.S2_FLAG_IS_PLAYER | WorldDB.S2_FLAG_HAS_NATAL_CF,
		"player flags: alive + is_player + has_natal_cf"
	)
	assert_eq(
		int(db._s2_flags[sl_lead]),
		WorldDB.S2_FLAG_ALIVE | WorldDB.S2_FLAG_HAS_WANING | WorldDB.S2_FLAG_IS_CAST | WorldDB.S2_FLAG_IS_SECT_LEADER | WorldDB.S2_FLAG_HAS_NATAL_CF,
		"leader flags: alive + waning + cast + sect_leader + natal_cf"
	)
	assert_eq(
		int(db._s2_flags[sl_child]),
		WorldDB.S2_FLAG_ALIVE | WorldDB.S2_FLAG_HAS_WANING | WorldDB.S2_FLAG_HAS_ATT_OR_MET,
		"child flags: alive + waning(String) + attitude (realm<2 so no natal_cf)"
	)
	assert_eq(
		int(db._s2_flags[sl_dead]),
		WorldDB.S2_FLAG_HAS_ATT_OR_MET,
		"dead NPC flags: alive=0, met_player=1"
	)
	assert_eq(
		int(db._s2_flags[sl_bpl]),
		WorldDB.S2_FLAG_ALIVE | WorldDB.S2_FLAG_IS_BEAST,
		"beast flags: alive + is_beast"
	)

	# Age, realm, stage, n_eff.
	assert_eq(db._s2_age[sl_lead], 185.25, "leader age exact")
	assert_eq(db._s2_realm[sl_lead], 3, "leader realm exact")
	assert_eq(db._s2_stage[sl_lead], 3, "leader stage exact")
	# Leader has 2 elements + 1 innate variant (phong) + 1 non-innate (loi) => n_eff = 3.
	assert_eq(db._s2_n_eff[sl_lead], 3, "n_eff counts base elements + innate variants only")
	# Child has 4 elements + 2 innate variants (phong, huyet) => clamped to n_cap (5).
	assert_eq(db._s2_n_eff[sl_child], int(gd.attributes().linh_can.n_cap), "n_eff clamped to n_cap")

	# Dense geo indices.
	assert_eq(db._s2_sect_idx[sl_lead], 0, "s1 -> sect_idx 0")
	assert_eq(db._s2_sect_idx[sl_child], -1, "loose -> sect_idx -1")
	assert_eq(db._s2_sect_idx[sl_dead], 1, "s2 -> sect_idx 1")
	assert_eq(db._s2_place_idx[sl_lead], 0, "l1 -> place_idx 0")
	assert_eq(db._s2_place_idx[sl_child], 1, "l2 -> place_idx 1")
	assert_eq(db._s2_reg_idx[sl_lead], 0, "l1 -> reg_idx 0 (r1)")
	assert_eq(db._s2_reg_idx[sl_child], 1, "l2 -> reg_idx 1 (r2)")

	# Owner & parent slots.
	assert_eq(db._s2_owner_slot[sl_lead], -1, "non-beast owner_slot is -1")
	assert_eq(db._s2_owner_slot[sl_bpl], WorldDB.S2_OWNER_PLAYER, "player-owned beast uses -2 sentinel")
	assert_eq(db._s2_owner_slot[sl_bnpc], sl_lead, "NPC-owned beast points to owner slot")
	assert_eq(db._s2_owner_slot[sl_bwild], -1, "wild beast owner_slot is -1")
	assert_eq(db._s2_owner_slot[sl_bdang], WorldDB.S2_OWNER_MISSING, "dangling owner beast uses -3 sentinel")
	assert_eq(db._s2_parent_slot[sl_child], sl_lead, "child parent_slot points to leader slot")
	assert_eq(db._s2_parent_slot[sl_lead], -1, "no parent -> -1")

	# Lifespan bonus & perk_life_mult parity against ProgressionEdges.npc_perk_lifespan_pct.
	var lead_rec: Dictionary = db._tables.people["p_leader"]
	var expected_lpct: float = ProgressionEdges.npc_perk_lifespan_pct(lead_rec, gd)
	assert_eq(db._s2_lifespan_bonus[sl_lead], 35.0, "lifespan_bonus exact")
	assert_true(absf(db._s2_perk_life_mult[sl_lead] - maxf(0.0, 1.0 + expected_lpct / 100.0)) < 1e-12, "perk_life_mult matches ProgressionEdges")
	assert_eq(db._s2_perk_life_mult[sl_bpl], 1.0, "beasts ignore perk_life_mult -> 1.0")

	# min_trait_expire: leader has min(420, 395, 388) = 388; child has hardened coping -> S2_NO_EXPIRE.
	assert_eq(db._s2_min_trait_expire[sl_lead], 388, "min_trait_expire takes min over gained and unhardened coping")
	assert_eq(db._s2_min_trait_expire[sl_child], WorldDB.S2_NO_EXPIRE, "hardened coping ignored -> S2_NO_EXPIRE")
	assert_eq(db._s2_min_trait_expire[sl_hero], WorldDB.S2_NO_EXPIRE, "no traits -> S2_NO_EXPIRE")

	# tie_cult_pct & prov_sb_mult.
	assert_true(absf(db._s2_tie_cult_pct[sl_lead] - 10.0) < 1e-12, "tie_cult_pct sums cultivation_speed_pct rows")
	assert_true(absf(db._s2_prov_sb_mult[sl_lead] - (1.15 * 1.25)) < 1e-12, "prov_sb_mult matches (1+prov)*(1+stone_boost)")
	assert_eq(db._s2_prov_sb_mult[sl_child], 1.0, "default prov_sb_mult is 1.0")

	# bt_fate & 2-bit-per-realm authored_fate mask.
	assert_eq(db._s2_bt_fate_realm[sl_lead], 3, "bt_fate_realm exact")
	assert_eq(int(db._s2_bt_fate_ok[sl_lead]), 1, "bt_fate_ok exact")
	assert_eq(db._s2_bt_fate_realm[sl_child], -1, "absent bt_fate -> -1")
	assert_eq(int(db._s2_bt_fate_ok[sl_child]), 0, "absent bt_fate_ok -> 0")
	# Leader fates: r0=true(2), r1=false(1), r2=true(2), r3=false(1), r4=none(0).
	var want_lead_af: int = (2 << 0) | (1 << 2) | (2 << 4) | (1 << 6)
	assert_eq(db._s2_authored_fate[sl_lead], want_lead_af, "Dict-form authored fates 2-bit mask exact")
	# Child fates: r0=false(1), r1=true(2).
	var want_child_af: int = (1 << 0) | (2 << 2)
	assert_eq(db._s2_authored_fate[sl_child], want_child_af, "Array-form authored fates 2-bit mask exact")
	assert_eq(db._s2_authored_fate[sl_bpl], 0, "beasts never get authored_fate mask")

	# edge_score_base & cap_p_step_add parity against ProgressionEdges.npc_edge_score.
	var expected_edge: float = ProgressionEdges.npc_edge_score(lead_rec, gd).total
	assert_true(absf(db._s2_edge_score_base[sl_lead] - expected_edge) < 1e-12, "edge_score_base matches ProgressionEdges.npc_edge_score")
	assert_true(absf(db._s2_cap_p_step_add[sl_lead] - 0.08) < 1e-12, "cap_p_step_add sums caps 6 (0.03) + 22 (0.05)")
	assert_eq(db._s2_cap_p_step_add[sl_child], 0.0, "no caps -> 0.0")

	# _living_slots exact order parity.
	var liv_ids_soa: Array = []
	for sl in db._living_slots:
		liv_ids_soa.append(str((db._slot_recs[sl] as Dictionary).id))
	var liv_ids_ref: Array = db.living().map(func(p): return str(p.id))
	assert_eq(liv_ids_soa, liv_ids_ref, "_living_slots matches db.living() order identically")


func test_incremental_dirty_slot_resync_after_add_put_mark_dead_remove_and_note_inh_sect() -> void:
	var gd: GameData = _gd()
	var db: WorldDB = _make_fixture_db()
	var ctx := {"gd": gd, "geo_sig": "inc_v1"}
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_full_builds, 1, "initial build count is 1")
	assert_eq(db._s2_dirty_syncs, 0, "zero incremental syncs yet")

	# 1. add("people") appends new slot and syncs ONLY the new slot.
	var new_id: String = db.add("people", {
		"name": "Newcomer",
		"alive": true,
		"age": 16.0,
		"realm_index": 0,
		"stage": 0,
		"location_id": "l2",
		"sect_id": "s2",
		"parent_id": "p_child",
		"linh_can": {"elements": {"kim": 55.0}, "variants": {}},
	})
	var sl_new: int = int(db._person_slot[new_id])
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_full_builds, 1, "add does not trigger full rebuild")
	assert_eq(db._s2_dirty_syncs, 1, "only the 1 newly added slot synced")
	assert_eq(db._s2_age[sl_new], 16.0, "new slot age synced")
	assert_eq(db._s2_sect_idx[sl_new], 1, "new slot sect_idx synced")
	assert_eq(db._s2_parent_slot[sl_new], int(db._person_slot["p_child"]), "new slot parent_slot synced")
	assert_eq(db._s2_n_eff[sl_new], 1, "new slot n_eff synced")

	# 2. put("people") updates existing slot incrementally.
	var sl_child: int = int(db._person_slot["p_child"])
	var edited_child: Dictionary = (db._tables.people["p_child"] as Dictionary).duplicate(true)
	edited_child["realm_index"] = 2
	edited_child["stage"] = 0
	edited_child["sect_id"] = "s1"
	edited_child["tie_rows"] = [{"stat": "cultivation_speed_pct", "value": 25.0}]
	db.put("people", edited_child)
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_full_builds, 1, "put does not trigger full rebuild")
	assert_eq(db._s2_dirty_syncs, 2, "only edited slot synced")
	assert_eq(db._s2_realm[sl_child], 2, "put updated realm")
	assert_eq(db._s2_sect_idx[sl_child], 0, "put updated sect_idx")
	assert_eq(db._s2_tie_cult_pct[sl_child], 25.0, "put updated tie_cult_pct")
	assert_true((int(db._s2_flags[sl_child]) & WorldDB.S2_FLAG_HAS_NATAL_CF) != 0, "realm>=2 with natal_item_id sets has_natal_cf")

	# 3. note_inh_sect() marks dirty even when _inh_on == false and preserves deferred _s2_age.
	assert_false(db._inh_on, "_inh_on still cold")
	db._s2_age[sl_new] = 16.25
	db._s2_age_dirty[sl_new] = 1
	db._any_age_dirty = true
	var raw_new: Dictionary = db._tables.people[new_id]
	raw_new["sect_id"] = "s1"
	db.note_inh_sect(raw_new)
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_full_builds, 1, "note_inh_sect does not trigger full rebuild")
	assert_eq(db._s2_sect_idx[sl_new], 0, "note_inh_sect updated sect_idx to s1")
	assert_eq(db._s2_age[sl_new], 16.25, "note_inh_sect preserved deferred _s2_age instead of clobbering with stale dict age")
	assert_eq(int(db._s2_age_dirty[sl_new]), 1, "deferred age_dirty bit preserved across note_inh_sect resync")

	# 4. put("sects") swapping leader_id flips S2_FLAG_IS_SECT_LEADER off old leader and onto new leader.
	var sl_lead: int = int(db._person_slot["p_leader"])
	var s1_copy: Dictionary = (db._tables.sects["s1"] as Dictionary).duplicate(true)
	s1_copy["leader_id"] = "p_child"
	db.put("sects", s1_copy)
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_full_builds, 1, "sect leader swap does not trigger full rebuild")
	assert_eq(int(db._s2_flags[sl_lead]) & WorldDB.S2_FLAG_IS_SECT_LEADER, 0, "old leader flag cleared")
	assert_true((int(db._s2_flags[sl_child]) & WorldDB.S2_FLAG_IS_SECT_LEADER) != 0, "new leader flag set")

	# 5. mark_dead() clears alive bit immediately and removes from _living_slots on resync.
	(db._tables.people["p_leader"] as Dictionary)["alive"] = false
	db.mark_dead("p_leader")
	assert_eq(int(db._s2_flags[sl_lead]) & WorldDB.S2_FLAG_ALIVE, 0, "mark_dead clears S2_FLAG_ALIVE immediately")
	assert_false(db._living_slots_ok, "mark_dead invalidates _living_slots_ok")
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_full_builds, 1, "mark_dead does not trigger full rebuild")
	assert_false(db._living_slots.has(sl_lead), "dead leader removed from _living_slots")

	# 6. remove("people") clears slot & evicts from _living_slots; re-adding reuses slot cleanly.
	var sl_wild: int = int(db._person_slot["p_beast_wild"])
	db.remove("people", "p_beast_wild")
	assert_eq(int(db._s2_flags[sl_wild]), 0, "remove clears slot flags immediately")
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_full_builds, 1, "remove does not trigger full rebuild")
	assert_false(db._living_slots.has(sl_wild), "removed record evicted from _living_slots")
	db.put("people", {"id": "p_beast_wild", "alive": true, "is_beast": true, "age": 5.0, "location_id": "l1"})
	db.ensure_people_soa(ctx)
	assert_eq(int(db._person_slot["p_beast_wild"]), sl_wild, "re-added id reuses append-only slot")
	assert_eq(db._s2_age[sl_wild], 5.0, "re-added record resynced cleanly")
	assert_true(db._living_slots.has(sl_wild), "re-added living record restored in _living_slots")

	# 7. Changing geo_sig triggers full rebuild (while preserving deferred ages!).
	db.ensure_people_soa({"gd": gd, "geo_sig": "inc_v2"})
	assert_eq(db._s2_full_builds, 2, "geo_sig change triggers full rebuild")
	assert_eq(db._s2_age[sl_new], 16.25, "deferred age survived geo_sig full rebuild")
	assert_eq(float((db._tables.people[new_id] as Dictionary)["age"]), 16.25, "deferred age flushed before full rebuild")
	assert_false(db._any_age_dirty, "_any_age_dirty cleared after full rebuild flush")


func test_inplace_mutation_catch_via_get_record() -> void:
	var gd: GameData = _gd()
	var db: WorldDB = _make_fixture_db()
	var ctx := {"gd": gd, "geo_sig": "inplace_v1"}
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_full_builds, 1, "initial build")

	# Direct in-place mutation without put() or mark_dead() — classic test pattern.
	var sl_child: int = int(db._person_slot["p_child"])
	var sl_wild: int = int(db._person_slot["p_beast_wild"])
	db.get_record("people", "p_child")["age"] = 999.0
	db.get_record("people", "p_child")["stage"] = 3
	db.get_record("people", "p_child")["met_player"] = true
	db.get_record("people", "p_beast_wild")["alive"] = false

	# Repeated get_record calls on p_child must deduplicate in _s2_dirty_queue.
	assert_eq(db._s2_dirty_queue.size(), 2, "dirty queue deduplicated to exactly 2 slots")

	db.ensure_people_soa(ctx)
	assert_eq(db._s2_full_builds, 1, "in-place resync did not trigger full rebuild")
	assert_eq(db._s2_dirty_syncs, 2, "exact 2 dirty slots resynced")
	assert_eq(db._s2_age[sl_child], 999.0, "in-place age=999.0 caught in SoA")
	assert_eq(db._s2_stage[sl_child], 3, "in-place stage=3 caught in SoA")
	assert_eq(int(db._s2_flags[sl_wild]) & WorldDB.S2_FLAG_ALIVE, 0, "in-place alive=false caught in SoA")
	assert_false(db._living_slots.has(sl_wild), "in-place death evicted from _living_slots")

	# Empty-ctx call (e.g. EventEngine S8) also catches dirty slots without rebuilding or clobbering geo_sig.
	db.get_record("people", "p_child")["age"] = 777.5
	db.ensure_people_soa()
	assert_eq(db._s2_full_builds, 1, "empty-ctx resync keeps SoA warm without full rebuild")
	assert_eq(db._s2_geo_sig, "inplace_v1", "empty-ctx resync preserves geo_sig")
	assert_eq(db._s2_age[sl_child], 777.5, "empty-ctx resync caught in-place mutation")


func test_deferred_age_writeback_sync_age_flush_and_living_raw_zero_flush() -> void:
	var gd: GameData = _gd()
	var db: WorldDB = _make_fixture_db()
	var ctx := {"gd": gd, "geo_sig": "age_v1"}
	db.ensure_people_soa(ctx)

	var sl_lead: int = int(db._person_slot["p_leader"])
	var sl_child: int = int(db._person_slot["p_child"])
	var sl_bnpc: int = int(db._person_slot["p_beast_npc"])
	var sl_wild: int = int(db._person_slot["p_beast_wild"])

	# Simulate Kernel 5 incrementing ages in _s2_age without touching Dictionaries.
	for sl in db._living_slots:
		db._s2_age[sl] += 0.25
		db._s2_age_dirty[sl] = 1
	db._any_age_dirty = true

	# 1. living_raw() MUST NOT flush ages (zero-flush hot path).
	var raw_liv: Array = db.living_raw()
	assert_eq(raw_liv.size(), 7, "living_raw returns all 7 living records")
	assert_true(db._any_age_dirty, "living_raw keeps _any_age_dirty true")
	assert_eq(float((db._tables.people["p_leader"] as Dictionary)["age"]), 185.25, "living_raw did not write back dict age")

	# 2. sync_age(pid) flushes ONLY that one person.
	db.sync_age("p_leader")
	assert_eq(float((db._tables.people["p_leader"] as Dictionary)["age"]), 185.5, "sync_age flushed p_leader")
	assert_eq(int(db._s2_age_dirty[sl_lead]), 0, "p_leader age_dirty cleared")
	assert_eq(int(db._s2_age_dirty[sl_child]), 1, "other slots remain dirty")

	# 3. get_record("people", pid) flushes deferred age before returning, and catches subsequent edit.
	var child_rec: Dictionary = db.get_record("people", "p_child")
	assert_eq(float(child_rec["age"]), 31.25, "get_record synced deferred age before returning")
	assert_eq(int(db._s2_age_dirty[sl_child]), 0, "get_record cleared slot age_dirty")
	child_rec["age"] = 888.0
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_age[sl_child], 888.0, "post-get_record edit overwrote SoA cleanly")

	# 4. mark_dead(pid) flushes deferred age onto dying record.
	(db._tables.people["p_beast_npc"] as Dictionary)["alive"] = false
	db.mark_dead("p_beast_npc")
	assert_eq(float((db._tables.people["p_beast_npc"] as Dictionary)["age"]), 40.25, "mark_dead flushed deferred age")
	assert_eq(int(db._s2_age_dirty[sl_bnpc]), 0, "mark_dead cleared slot age_dirty")

	# 5. to_dict() calls flush_all_ages(), and from_dict() restores exact ages with clean SoA flags.
	var dump: Dictionary = db.to_dict()
	assert_false(db._any_age_dirty, "to_dict cleared _any_age_dirty")
	assert_eq(float(dump["tables"]["people"]["p_beast_wild"]["age"]), 8.25, "to_dict snapshot has flushed age")
	var reloaded: WorldDB = WorldDB.from_dict(dump, true)
	assert_false(reloaded._s2_soa_ready, "from_dict resets _s2_soa_ready")
	assert_false(reloaded._living_slots_ok, "from_dict resets _living_slots_ok")
	assert_false(reloaded._any_age_dirty, "from_dict starts with _any_age_dirty == false")
	assert_eq(float(reloaded.get_record("people", "p_beast_wild")["age"]), 8.25, "from_dict preserved flushed age")

	# 6. living() and all("people") flush deferred ages.
	db._s2_age[sl_wild] = 9.5
	db._s2_age_dirty[sl_wild] = 1
	db._any_age_dirty = true
	var liv: Array = db.living()
	assert_false(db._any_age_dirty, "living() flushed all ages")
	assert_eq(float((db._tables.people["p_beast_wild"] as Dictionary)["age"]), 9.5, "living() wrote back deferred age")
	assert_eq(liv.size(), 6, "living() returns 6 living records after beast death")

	db._s2_age[sl_wild] = 10.75
	db._s2_age_dirty[sl_wild] = 1
	db._any_age_dirty = true
	var all_p: Array = db.all("people")
	assert_false(db._any_age_dirty, "all('people') flushed all ages")
	assert_eq(float((db._tables.people["p_beast_wild"] as Dictionary)["age"]), 10.75, "all('people') wrote back deferred age")
	assert_eq(all_p.size(), 8, "all('people') returns all 8 records")


func test_living_slots_exact_insertion_order_parity_under_random_edits() -> void:
	var gd: GameData = _gd()
	var db := WorldDB.new()
	db.put("regions", {"id": "r1", "name": "R1"})
	db.put("places", {"id": "l1", "name": "L1", "region_id": "r1"})
	db.put("sects", {"id": "s1", "name": "S1", "hq_place_id": "l1", "leader_id": ""})
	var r: RandomNumberGenerator = rng(9001)
	for i in 25:
		db.add("people", {"alive": true, "age": 20.0 + float(i), "location_id": "l1", "sect_id": "s1" if i % 2 == 0 else ""})
	var ctx := {"gd": gd, "geo_sig": "rand_v1"}
	db.ensure_people_soa(ctx)

	for step in 200:
		var all_recs: Array = db._tables.people.values()
		if all_recs.is_empty():
			db.add("people", {"alive": true, "age": 18.0, "location_id": "l1"})
			all_recs = db._tables.people.values()
		var target: Dictionary = all_recs[r.randi() % all_recs.size()]
		var tid: String = str(target.id)
		match r.randi() % 7:
			0:
				db.add("people", {"alive": r.randf() < 0.85, "age": 16.0, "location_id": "l1"})
			1:
				# In-place death via get_record without mark_dead.
				db.get_record("people", tid)["alive"] = false
			2:
				# mark_dead path.
				var rec_md: Dictionary = db.get_record("people", tid)
				rec_md["alive"] = false
				db.mark_dead(tid)
			3:
				# put() that may flip alive (including revival!).
				var copy: Dictionary = target.duplicate(true)
				copy["alive"] = r.randf() < 0.7
				copy["age"] = float(copy.get("age", 20.0)) + 1.0
				db.put("people", copy)
			4:
				if all_recs.size() > 5:
					db.remove("people", tid)
			5:
				# Deferred age bump + note_inh_sect.
				if db._s2_soa_ready and db._person_slot.has(tid):
					var sl_t: int = int(db._person_slot[tid])
					db._s2_age[sl_t] += 0.25
					db._s2_age_dirty[sl_t] = 1
					db._any_age_dirty = true
					target["sect_id"] = "s1" if str(target.get("sect_id", "")) == "" else ""
					db.note_inh_sect(target)
			6:
				if r.randf() < 0.08:
					db = WorldDB.from_dict(db.to_dict(), true)

		db.ensure_people_soa(ctx)
		var got_ids: Array = []
		for sl in db._living_slots:
			assert_true((int(db._s2_flags[sl]) & WorldDB.S2_FLAG_ALIVE) != 0, "step %d living slot %d must have ALIVE bit" % [step, sl])
			got_ids.append(str((db._slot_recs[sl] as Dictionary).id))
		var want_ids: Array = []
		for k in db._tables.people:
			var pr: Dictionary = db._tables.people[k]
			if bool(pr.get("alive", true)):
				want_ids.append(str(pr.id))
		if got_ids != want_ids:
			assert_eq(got_ids, want_ids, "step %d _living_slots exact insertion order mismatch" % step)
			return


func test_player_death_updates_beast_owner_slot_sentinel() -> void:
	var gd: GameData = _gd()
	var db: WorldDB = _make_fixture_db()
	var ctx := {"gd": gd, "geo_sig": "pl_v1"}
	db.ensure_people_soa(ctx)

	var sl_hero: int = int(db._person_slot["p_hero"])
	var sl_bpl: int = int(db._person_slot["p_beast_pl"])
	assert_eq(db._s2_owner_slot[sl_bpl], WorldDB.S2_OWNER_PLAYER, "alive player beast uses -2 sentinel")

	# Player dies -> next ensure_people_soa detects player_id change and updates beast owner_slot to dead player slot.
	db.get_record("people", "p_hero")["alive"] = false
	db.mark_dead("p_hero")
	db.ensure_people_soa(ctx)
	assert_eq(db.player_id(), "", "player_id cleared after death")
	assert_eq(db._s2_owner_slot[sl_bpl], sl_hero, "beast owner_slot switches from -2 to dead player slot")
	assert_eq(int(db._s2_flags[sl_hero]) & WorldDB.S2_FLAG_ALIVE, 0, "dead player slot has ALIVE=0")


func test_peek_record_syncs_deferred_age_without_marking_dirty() -> void:
	var gd: GameData = _gd()
	var db: WorldDB = _make_fixture_db()
	var ctx := {"gd": gd, "geo_sig": "peek_v1"}
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_dirty_syncs, 0, "initial dirty sync count is 0")

	var sl_lead: int = int(db._person_slot["p_leader"])
	var sl_child: int = int(db._person_slot["p_child"])
	db._s2_age[sl_lead] = 190.5
	db._s2_age_dirty[sl_lead] = 1
	db._s2_age[sl_child] = 33.75
	db._s2_age_dirty[sl_child] = 1
	db._any_age_dirty = true

	# peek_record flushes deferred age on p_leader without marking SoA slot dirty.
	var peeked: Dictionary = db.peek_record("people", "p_leader")
	assert_eq(float(peeked["age"]), 190.5, "peek_record flushed deferred age onto returned dict")
	assert_eq(int(db._s2_age_dirty[sl_lead]), 0, "peek_record cleared slot age_dirty")
	assert_eq(int(db._s2_dirty[sl_lead]), 0, "peek_record did NOT mark SoA slot dirty")
	assert_eq(db._s2_dirty_queue.size(), 0, "peek_record left dirty queue empty")
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_dirty_syncs, 0, "ensure_people_soa performed 0 resyncs after peek_record")
	assert_eq(db._s2_age[sl_lead], 190.5, "SoA age preserved after peek_record")

	# get_record still flushes deferred age AND marks SoA slot dirty for in-place mutations.
	var fetched: Dictionary = db.get_record("people", "p_child")
	assert_eq(float(fetched["age"]), 33.75, "get_record flushed deferred age onto returned dict")
	assert_eq(int(db._s2_age_dirty[sl_child]), 0, "get_record cleared slot age_dirty")
	assert_eq(int(db._s2_dirty[sl_child]), 1, "get_record marked SoA slot dirty")
	assert_eq(db._s2_dirty_queue.size(), 1, "get_record enqueued 1 dirty slot")
	fetched["age"] = 777.0
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_dirty_syncs, 1, "ensure_people_soa resynced the 1 get_record dirty slot")
	assert_eq(db._s2_age[sl_child], 777.0, "in-place edit after get_record caught in SoA")

	# set_s2_tie_cult_pct updates _s2_tie_cult_pct in place without enqueueing a dirty resync.
	db.set_s2_tie_cult_pct("p_leader", 17.5)
	assert_eq(db._s2_tie_cult_pct[sl_lead], 17.5, "set_s2_tie_cult_pct updated column in place")
	assert_eq(db._s2_dirty_queue.size(), 0, "set_s2_tie_cult_pct did not enqueue a dirty slot")
	db.ensure_people_soa(ctx)
	assert_eq(db._s2_dirty_syncs, 1, "set_s2_tie_cult_pct caused 0 extra dirty resyncs")


func test_living_colony_holders_index_and_inplace_mutations() -> void:
	var db: WorldDB = _make_fixture_db()
	assert_false(db._colony_ix_on, "colony index starts lazy/cold")
	assert_eq(db.living_colony_holders().size(), 0, "no initial colony holders")
	assert_true(db._colony_ix_on, "colony index warmed on first query")

	# 1. add("people") with non-empty insect_colonies inserts immediately.
	var added_id: String = db.add("people", {
		"name": "Bug Tamer",
		"alive": true,
		"age": 42.0,
		"location_id": "l1",
		"insect_colonies": [{"id": "col_a", "species_id": "kim_giap", "tier": 0, "count": 20, "mode": "maintain"}],
	})
	var ids1: Array = db.living_colony_holders().map(func(p): return str(p.id))
	assert_eq(ids1, [added_id], "add('people') with colonies immediately indexed")

	# 2. put("people") adding colonies updates index immediately.
	var lead_copy: Dictionary = (db._tables.people["p_leader"] as Dictionary).duplicate(true)
	lead_copy["insect_colonies"] = [{"id": "col_l", "species_id": "kim_giap", "tier": 1, "count": 40, "mode": "maintain"}]
	db.put("people", lead_copy)
	var ids2: Array = db.living_colony_holders().map(func(p): return str(p.id))
	ids2.sort()
	var want2: Array = [added_id, "p_leader"]
	want2.sort()
	assert_eq(ids2, want2, "put('people') adding colonies immediately indexed")

	# 3. In-place mutation via get_record("people", pid) is caught via _colony_dirty_ids.
	db.get_record("people", "p_child")["insect_colonies"] = [{"id": "col_c", "species_id": "kim_giap", "tier": 0, "count": 15, "mode": "maintain"}]
	assert_true(db._colony_dirty_ids.has("p_child"), "get_record queued p_child in _colony_dirty_ids")
	var _peek_hero: Dictionary = db.peek_record("people", "p_hero")
	assert_false(db._colony_dirty_ids.has("p_hero"), "peek_record did NOT queue p_hero in _colony_dirty_ids")
	var ids3: Array = db.living_colony_holders().map(func(p): return str(p.id))
	assert_true(ids3.has("p_child"), "in-place colonies mutation via get_record caught by living_colony_holders")
	assert_true(db._colony_dirty_ids.is_empty(), "_colony_dirty_ids drained after living_colony_holders")

	# 4. In-place clearing of colonies via get_record evicts cleanly.
	db.get_record("people", "p_child")["insect_colonies"] = []
	var ids4: Array = db.living_colony_holders().map(func(p): return str(p.id))
	assert_false(ids4.has("p_child"), "clearing insect_colonies in place evicted p_child")

	# 5. note_colony_holder helper updates index directly.
	(db._tables.people["p_child"] as Dictionary)["insect_colonies"] = [{"id": "col_c2", "tier": 0, "count": 10}]
	db.note_colony_holder("p_child", true)
	assert_true(db.living_colony_holders().map(func(p): return str(p.id)).has("p_child"), "note_colony_holder(true) added p_child")
	(db._tables.people["p_child"] as Dictionary)["insect_colonies"] = []
	db.note_colony_holder("p_child", false)
	assert_false(db.living_colony_holders().map(func(p): return str(p.id)).has("p_child"), "note_colony_holder(false) removed p_child")

	# 6. mark_dead evicts dead holder immediately.
	(db._tables.people["p_leader"] as Dictionary)["alive"] = false
	db.mark_dead("p_leader")
	var ids6: Array = db.living_colony_holders().map(func(p): return str(p.id))
	assert_eq(ids6, [added_id], "mark_dead immediately evicted dead colony holder")

	# 7. from_dict resets colony index and rebuilds lazily with exact surviving holders.
	var reloaded: WorldDB = WorldDB.from_dict(db.to_dict(), true)
	assert_false(reloaded._colony_ix_on, "from_dict resets _colony_ix_on")
	var ids7: Array = reloaded.living_colony_holders().map(func(p): return str(p.id))
	assert_eq(ids7, [added_id], "from_dict lazy rebuild finds exact living colony holders")

	# 8. remove("people") evicts removed holder immediately.
	db.remove("people", added_id)
	assert_eq(db.living_colony_holders().size(), 0, "remove('people') immediately evicted colony holder")
