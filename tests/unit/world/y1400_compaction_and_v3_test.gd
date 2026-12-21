extends DaoTestSuite
## Phase 0 Lane P0-C (S0.2) unit tests:
## 1. Legacy SAVE_VERSION = 3 round-trip compatibility, zero new WorldDB tables (22),
##    default-empty key compaction, lossless `_tech_defs` deduplication, and dead-stub
##    load-time migration bypass.
## 2. Pure-GC estate sink (`WorldDB.items_on_death` & `gc_mundane_dead_and_unowned_items`)
##    stripping dead mundane stranger items with zero cash minted/burned while strictly
##    preserving all exempted categories.
## 3. S11 dead-stranger stubbing (removing `ever_joined_sect` & `breakthrough_ages` from
##    `_has_durable_milestones` while retaining them in `_STUB_KEEP_KEYS` and stripping
##    dead-stranger `memories`), dead cast/legend slimming (preserving identity/lineage/
##    portrait/death and up to 16 memories), and expired non-news event pruning.

const _Pruning := preload("res://src/gameplay/world/world_ticker_pruning.gd")
const _SessionPersistence := preload("res://src/gameplay/session/session_persistence.gd")
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")


func after_test() -> void:
	BuildGenerator.force_gdscript_allocator = false
	_WorldSimBackend.force_gdscript = false
	super()


static func _dead_npc(pid: String, death_year: int, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "Cultivator " + pid,
		"alive": false,
		"gender": "male",
		"is_beast": false,
		"is_player": false,
		"realm_index": 1,
		"stage": 2,
		"age": 72.0,
		"born_year": death_year - 72,
		"death_year": death_year,
		"death_season": 1,
		"death_cause": "old_age",
		"sect_id": "s1",
		"sect_rank": "noi_mon",
		"parent_id": "p_parent",
		"co_parent_id": "p_coparent",
		"master_id": "p_master",
		"dao_lineage_id": "lin_1",
		"portrait": "port_legend_01",
		"linh_can": {"elements": {"hoa": 60.0}, "variants": {}, "rolled": true},
		"thien_phu": {"ngo_tinh": 55, "khi_van": 50},
		"tree_nodes": [1, 2, 3, 4],
		"tree_points": 0,
		"tree_baseline": "v5",
		"techniques": {
			"t1": {
				"def": {"tech_id": "shared-canon", "name": "Shared Canon", "tier": 1, "layers": 9},
				"layer": 3,
				"mastery": 0.5,
			}
		},
		"diagram": {"rows": [[1, 2]]},
		"npc_traits": {"personality": ["calm"], "gained": []},
		"agent": {"state": "IDLE", "tier": 2},
		"skills": {"luyen_khi": {"level": 2, "xp": 0.0}},
		"equipped": ["i_eq"],
		"equip_slots": {"i_eq": "weapon"},
		"memories": [
			{"yr": death_year - 10, "s": 0, "kind": "duel_win", "ref_id": "e10"},
			{"yr": death_year - 5, "s": 2, "kind": "relic_claim", "ref_id": "e11"},
		],
	}
	for k in extra:
		rec[k] = extra[k]
	return rec


func test_legacy_v3_save_roundtrip_dedup_and_22_table_invariant() -> void:
	assert_eq(WorldDB.TABLES.size(), 22, "WorldDB.TABLES must remain strictly 22 tables")

	var gd: GameData = TestFixtures.small_game_data(false, 20, 10, 20)
	var pre_db: WorldDB = TestFixtures.cached_world(73, gd)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	assert_ok(s.new_game_with_world(73, {}, pre_db, "observer"), "observer session initialized")

	# Inject two non-player people with identical shared tech_id def, one with customized same tech_id,
	# and one already-compacted dead stub lacking level/techniques/tree_baseline.
	var shared_def := {
		"tech_id": "test-shared-canon",
		"name": "Test Shared Canon",
		"tier": 2,
		"tech_kind": "main",
		"names": ["kim"],
		"layers": 12,
		"bonuses": [{"stat": "linh_luc_pct", "value": 10.0}],
		"passives": [],
		"abilities": [],
	}
	var custom_def: Dictionary = shared_def.duplicate(true)
	custom_def["layers"] = 15
	s.db.put("people", {
		"id": "p_dedup_1",
		"name": "Dedup One",
		"alive": true,
		"is_player": false,
		"realm_index": 1,
		"stage": 0,
		"level": 11,
		"tree_baseline": "v5",
		"techniques": {"test-shared-canon": {"def": shared_def.duplicate(true), "layer": 4}},
		"ever_joined_sect": false,
		"is_beast": false,
		"met_list": [],
		"memories": [],
	})
	s.db.put("people", {
		"id": "p_dedup_2",
		"name": "Dedup Two",
		"alive": true,
		"is_player": false,
		"realm_index": 1,
		"stage": 0,
		"level": 11,
		"tree_baseline": "v5",
		"techniques": {"test-shared-canon": {"def": shared_def.duplicate(true), "layer": 6}},
	})
	s.db.put("people", {
		"id": "p_dedup_custom",
		"name": "Dedup Custom",
		"alive": true,
		"is_player": false,
		"realm_index": 2,
		"stage": 0,
		"level": 21,
		"tree_baseline": "v5",
		"techniques": {"test-shared-canon": {"def": custom_def, "layer": 9}},
	})
	s.db.put("people", {
		"id": "p_dead_stub_rt",
		"name": "Ancient Stub",
		"alive": false,
		"compacted": true,
		"realm_index": 1,
		"stage": 2,
		"born_year": 1100,
		"death_year": 1160,
		"ever_joined_sect": true,
		"breakthrough_ages": {"1": 40},
	})

	s.db.put("items", {
		"id": "i_dedup_manual",
		"kind": "cong_phap",
		"owner_id": "p_dedup_1",
		"tech_id": "test-shared-canon",
		"name": "Test Shared Canon",
		"tier": 2,
		"tier_name": "Địa giai",
		"tech_kind": "main",
		"names": ["kim"],
		"layers": 12,
		"bonuses": [{"stat": "linh_luc_pct", "value": 10.0}],
		"passives": [],
		"abilities": [],
		"seal_clusters": [],
	})
	var ev_dup_id: String = s.db.log_event(
		1200,
		0,
		"tick_breakthrough",
		"Sample breakthrough",
		["p_dedup_1"],
		[],
		[],
		{"text_key": "history.bt", "text_params": {"a": "Dedup One"}}
	)
	var ev_dup_rec: Dictionary = s.db.get_record("events", ev_dup_id)
	ev_dup_rec["text_key"] = "history.bt"
	ev_dup_rec["text_params"] = {"a": "Dedup One"}

	# 1. Verify compacted SAVE_VERSION = 3 payload deduplicates identical tech defs and strips empty defaults
	#    while keeping live DB records untouched.
	var v3_doc: Dictionary = _SessionPersistence.to_dict(s, false)
	assert_eq(int(v3_doc.get("version", -1)), _SessionPersistence.SAVE_VERSION, "save is SAVE_VERSION = 3")
	var db_dict: Dictionary = v3_doc["db"] as Dictionary
	assert_eq((db_dict["tables"] as Dictionary).size(), 22, "serialized db still has strictly 22 tables")
	assert_true(db_dict.has("_tech_defs"), "shared tech defs hoisted into _tech_defs")
	var tech_defs: Dictionary = db_dict["_tech_defs"] as Dictionary
	assert_true(tech_defs.has("test-shared-canon"), "test-shared-canon deduplicated into _tech_defs")

	var ser_p1: Dictionary = (db_dict["tables"]["people"] as Dictionary)["p_dedup_1"] as Dictionary
	var ser_p2: Dictionary = (db_dict["tables"]["people"] as Dictionary)["p_dedup_2"] as Dictionary
	var ser_pc: Dictionary = (db_dict["tables"]["people"] as Dictionary)["p_dedup_custom"] as Dictionary
	assert_eq(str(((ser_p1["techniques"] as Dictionary)["test-shared-canon"] as Dictionary).get("def_ref", "")), "test-shared-canon", "p_dedup_1 uses def_ref")
	assert_false(((ser_p1["techniques"] as Dictionary)["test-shared-canon"] as Dictionary).has("def"), "p_dedup_1 omits duplicate inline def")
	assert_eq(str(((ser_p2["techniques"] as Dictionary)["test-shared-canon"] as Dictionary).get("def_ref", "")), "test-shared-canon", "p_dedup_2 uses def_ref")
	assert_true(((ser_pc["techniques"] as Dictionary)["test-shared-canon"] as Dictionary).has("def"), "customized tech def with colliding tech_id stays inline")
	assert_false(ser_p1.has("ever_joined_sect"), "default false ever_joined_sect stripped on serialize")
	assert_false(ser_p1.has("met_list"), "default empty met_list stripped on serialize")
	assert_false(ser_p1.has("memories"), "default empty memories stripped on serialize")
	# Live DB record was NOT mutated by zero-copy to_dict(false).
	assert_true(((s.db.peek_record("people", "p_dedup_1")["techniques"] as Dictionary)["test-shared-canon"] as Dictionary).has("def"), "live DB record still has inline def")
	# Cross-table cong_phap item dedup (_tref) and event duplicate text_key/text_params (_dt).
	var ser_item: Dictionary = (db_dict["tables"]["items"] as Dictionary)["i_dedup_manual"] as Dictionary
	assert_eq(str(ser_item.get("_tref", "")), "test-shared-canon", "cong_phap item shares _tech_defs via _tref")
	assert_false(ser_item.has("bonuses"), "cong_phap item strips shared bonuses field")
	assert_eq(str(ser_item.get("tier_name", "")), "Địa giai", "cong_phap item retains non-def tier_name inline")
	var ser_ev: Dictionary = (db_dict["tables"]["events"] as Dictionary)[ev_dup_id] as Dictionary
	assert_eq(int(ser_ev.get("_dt", 0)), 3, "event deduplicates identical top-level text_key + text_params")
	assert_false(ser_ev.has("text_params"), "duplicate top-level event text_params stripped on serialize")

	# 2. Full JSON wire round-trip via SessionPersistence.load_dict().
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(v3_doc, "", false, true)) as Dictionary
	var llm_r := LlmService.new(gd)
	llm_r.enabled = false
	var s_rel := GameSession.new(gd, llm_r, TestFixtures.tree())
	s_rel.ratings_background = false
	track_session(s_rel)
	var lr: Dictionary = _SessionPersistence.load_dict(s_rel, parsed, true)
	assert_ok(lr, "compacted SAVE_VERSION = 3 save loads cleanly")
	assert_true(Array(lr.get("warnings", [])).is_empty(), "compacted v3 load produces zero warnings")

	var rel_p1: Dictionary = s_rel.db.peek_record("people", "p_dedup_1")
	var rel_p2: Dictionary = s_rel.db.peek_record("people", "p_dedup_2")
	var rel_pc: Dictionary = s_rel.db.peek_record("people", "p_dedup_custom")
	assert_eq(int(((rel_p1["techniques"] as Dictionary)["test-shared-canon"] as Dictionary)["def"]["layers"]), 12, "p_dedup_1 inline def restored losslessly")
	assert_eq(int(((rel_p2["techniques"] as Dictionary)["test-shared-canon"] as Dictionary)["def"]["layers"]), 12, "p_dedup_2 inline def restored losslessly")
	assert_eq(int(((rel_pc["techniques"] as Dictionary)["test-shared-canon"] as Dictionary)["def"]["layers"]), 15, "p_dedup_custom divergent def preserved losslessly")
	var rel_item: Dictionary = s_rel.db.peek_record("items", "i_dedup_manual")
	assert_false(rel_item.has("_tref"), "reloaded cong_phap item clears _tref")
	assert_eq(str(rel_item.get("name", "")), "Test Shared Canon", "reloaded cong_phap item restores name")
	assert_eq(int(rel_item.get("layers", 0)), 12, "reloaded cong_phap item restores layers")
	assert_eq(Array(rel_item.get("bonuses", [])).size(), 1, "reloaded cong_phap item restores bonuses")
	assert_eq(str(rel_item.get("tier_name", "")), "Địa giai", "reloaded cong_phap item preserves tier_name")
	var rel_ev: Dictionary = s_rel.db.peek_record("events", ev_dup_id)
	assert_false(rel_ev.has("_dt"), "reloaded event clears _dt")
	assert_eq(str(rel_ev.get("text_key", "")), "history.bt", "reloaded event restores top-level text_key")
	assert_eq(str((rel_ev.get("text_params", {}) as Dictionary).get("a", "")), "Dedup One", "reloaded event restores top-level text_params")
	# Dead stub stayed compacted (no skill-tree reallocation bloat on load!).
	var rel_stub: Dictionary = s_rel.db.peek_record("people", "p_dead_stub_rt")
	assert_true(bool(rel_stub.get("compacted", false)), "dead stub remains compacted after load")
	assert_false(rel_stub.has("tree_nodes"), "dead stub did NOT trigger tree reallocation on load")
	assert_eq(int(rel_stub.get("born_year", -1)), 1100, "dead stub born_year preserved")
	assert_true(bool(rel_stub.get("ever_joined_sect", false)), "dead stub ever_joined_sect preserved")
	assert_eq(int((rel_stub.get("breakthrough_ages", {}) as Dictionary).get("1", -1)), 40, "dead stub breakthrough_ages preserved")

	# Re-serializing reloaded session strips hydrated dead-stub placeholders back off.
	var resaved: Dictionary = _SessionPersistence.to_dict(s_rel, false)
	var re_stub: Dictionary = (resaved["db"]["tables"]["people"] as Dictionary)["p_dead_stub_rt"] as Dictionary
	assert_false(re_stub.has("techniques"), "resaved dead stub omits empty techniques placeholder")
	assert_false(re_stub.has("tree_baseline"), "resaved dead stub omits tree_baseline placeholder")
	assert_false(re_stub.has("level"), "resaved dead stub omits level placeholder")

	# 3. Legacy SAVE_VERSION = 3 payload (no _tech_defs/_cp_defs/_art_defs/_td_shared/_ev_tk/_r_ver,
	#    explicit empty arrays/booleans, absent v2 keys) loads cleanly.
	var legacy: Dictionary = JSON.parse_string(JSON.stringify(v3_doc, "", false, true)) as Dictionary
	var leg_db: Dictionary = legacy["db"] as Dictionary
	var hydrated_leg: WorldDB = WorldDB.from_dict(leg_db, true, true)
	var leg_tables: Dictionary = {}
	for t_name in WorldDB.TABLES.keys():
		leg_tables[t_name] = hydrated_leg.table_view(t_name).duplicate(true)
	(leg_tables["world"] as Dictionary).erase("w_storyteller_rules")
	var leg_evs: Dictionary = leg_tables["events"] as Dictionary
	for ek in leg_evs:
		if leg_evs[ek] is Dictionary:
			(leg_evs[ek] as Dictionary)["items"] = []
			(leg_evs[ek] as Dictionary)["places"] = []
	legacy["db"] = {"tables": leg_tables, "next_id": (leg_db["next_id"] as Dictionary).duplicate(true)}
	var llm_leg := LlmService.new(gd)
	llm_leg.enabled = false
	var s_leg := GameSession.new(gd, llm_leg, TestFixtures.tree())
	s_leg.ratings_background = false
	track_session(s_leg)
	var lr_leg: Dictionary = _SessionPersistence.load_dict(s_leg, legacy, true)
	assert_ok(lr_leg, "legacy uncompacted SAVE_VERSION = 3 save loads cleanly")
	assert_eq(int(((s_leg.db.peek_record("people", "p_dedup_1")["techniques"] as Dictionary)["test-shared-canon"] as Dictionary)["def"]["layers"]), 12, "legacy inline tech def intact")


func test_estate_sink_gcs_mundane_dead_stranger_items_and_strictly_preserves_exemptions() -> void:
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Test Hub"})
	db.put("people", {"id": "p_player", "name": "Hero", "alive": true, "is_player": true, "linh_thach": 500.0})
	db.put("people", {"id": "p_heir", "name": "NPC Heir", "alive": true, "is_player": false, "linh_thach": 200.0})
	db.put("people", {"id": "p_killer", "name": "NPC Killer", "alive": true, "is_player": false, "linh_thach": 100.0})
	db.put("people", {"id": "p_dead_stranger", "name": "Dead Stranger", "alive": false, "is_player": false, "linh_thach": 0.0})
	db.put("people", {"id": "p_dead_watched", "name": "Dead Watched", "alive": false, "observer_watched": true})
	db.put("people", {"id": "p_dead_cast", "name": "Dead Cast", "alive": false, "cast_key": "ck_star"})
	db.put("people", {"id": "p_dead_arc", "name": "Dead Arc Lead", "alive": false})
	db.put("people", {"id": "p_dead_player", "name": "Dead Player", "alive": false, "is_player": true})
	db.put("world", {
		"id": "w_npc_arcs",
		"active": [{"arc_id": "arc_1", "roles": {"lead_a": "p_dead_arc", "lead_b": "p_heir"}, "relic_id": "i_arc_item"}],
		"actor_claims": {"p_dead_arc": {"owner": "arc", "ref_id": "arc_1", "until_season": 5000}},
	})
	db.put("world", {
		"id": "w_world_ledgers",
		"artifacts": {"i_ledger_prov": {"id": "i_ledger_prov", "events": [{"kind": "forged"}]}},
	})

	# Seed MoneyLedger balance so we verify strictly zero cash minted/burned by estate sink.
	var money := MoneyLedger.new(db, null)
	money.open_season()

	# 1. Dead ordinary stranger: Rule 14 — when a LIVING heir or killer exists, mundane unbound items
	#    transfer intact (NEVER destroyed!), while `bound` items become Lost at `l1`.
	db.put("people", {"id": "p_dead_with_heir", "name": "Dead With Heir", "alive": false, "is_player": false})
	db.put("people", {"id": "p_dead_with_killer", "name": "Dead With Killer", "alive": false, "is_player": false})
	db.put("items", {"id": "i_heir_m0", "kind": "cong_phap", "tier": 0, "owner_id": "p_dead_with_heir"})
	db.put("items", {"id": "i_heir_bound", "kind": "artifact", "grade": 0, "bound": true, "owner_id": "p_dead_with_heir"})
	db.put("items", {"id": "i_killer_m0", "kind": "artifact", "grade": 0, "owner_id": "p_dead_with_killer"})

	var moved_heir: Array = db.items_on_death("p_dead_with_heir", "l1", "", "p_heir")
	assert_true(db.has_record("items", "i_heir_m0"), "living heir preserves dead stranger's mundane unbound item")
	assert_eq(str(db.peek_record("items", "i_heir_m0").get("owner_id", "")), "p_heir", "living heir receives mundane item")
	assert_true(moved_heir.has("i_heir_m0"), "mundane item inherited by living heir is in moved list")
	assert_true(db.has_record("items", "i_heir_bound"), "bound item never destroyed on death")
	assert_eq(str(db.peek_record("items", "i_heir_bound").get("owner_id", "")), "l1", "bound item becomes Lost at place")
	assert_true(bool(db.peek_record("items", "i_heir_bound").get("lost", false)), "bound item flagged Lost")

	var moved_killer: Array = db.items_on_death("p_dead_with_killer", "l1", "p_killer", "")
	assert_true(db.has_record("items", "i_killer_m0"), "living killer preserves dead stranger's mundane unbound item")
	assert_eq(str(db.peek_record("items", "i_killer_m0").get("owner_id", "")), "p_killer", "living killer receives mundane item")
	assert_true(moved_killer.has("i_killer_m0"), "mundane item looted by living killer is in moved list")

	# 2. Heirless dead ordinary stranger owns both mundane items (MUST be sunk) and every exempted category
	#    (MUST survive and become Lost at `l1`, including `bound`, player-origin, prior-player-origin, open-quest).
	db.put("people", {"id": "p_prior_pl", "name": "Prior Hero", "alive": false, "prior_player": true})
	db.put("quests", {
		"id": "q_open_1",
		"status": "active",
		"steps": [{"item_id": "i_quest_step_m"}],
	})
	db.put("items", {"id": "i_mundane_cp0", "kind": "cong_phap", "tier": 0, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_mundane_cp1", "kind": "cong_phap", "tier": 1, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_mundane_art0", "kind": "artifact", "grade": 0, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_mundane_art1", "kind": "artifact", "grade": 1, "owner_id": "p_dead_stranger"})

	db.put("items", {"id": "i_bound_m", "kind": "artifact", "grade": 0, "bound": true, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_player_made", "kind": "artifact", "grade": 0, "maker_id": "p_player", "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_prior_made", "kind": "artifact", "grade": 0, "maker_id": "p_prior_pl", "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_quest_tag", "kind": "artifact", "grade": 0, "quest_id": "q_open_1", "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_quest_step_m", "kind": "artifact", "grade": 0, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_consigned", "kind": "artifact", "grade": 0, "consigned": true, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_talisman", "kind": "talisman", "tier": 0, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_pill", "kind": "pill", "tier": 0, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_tier2_cp", "kind": "cong_phap", "tier": 2, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_grade2_art", "kind": "artifact", "grade": 2, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_unique", "kind": "artifact", "grade": 0, "unique": true, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_legendary", "kind": "artifact", "grade": 1, "legendary": true, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_named", "kind": "artifact", "grade": 0, "named": "blade_of_dawn", "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_prov_field", "kind": "artifact", "grade": 1, "provenance": [{"kind": "forged"}], "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_ledger_prov", "kind": "artifact", "grade": 1, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_arc_item", "kind": "artifact", "grade": 0, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_reserved", "kind": "artifact", "grade": 0, "reserved": true, "owner_id": "p_dead_stranger"})
	db.put("items", {"id": "i_shelf_prot", "kind": "cong_phap", "tier": 0, "shelf_protected": true, "owner_id": "p_dead_stranger"})

	var moved: Array = db.items_on_death("p_dead_stranger", "l1", "", "")
	# Heirless dead stranger mundane items GC'd cleanly.
	for gone_id in ["i_mundane_cp0", "i_mundane_cp1", "i_mundane_art0", "i_mundane_art1"]:
		assert_false(db.has_record("items", gone_id), "heirless dead stranger mundane item '%s' removed by estate sink" % gone_id)
		assert_false(moved.has(gone_id), "sunk item '%s' not returned in moved list" % gone_id)
	# Every exempted item strictly preserved and becomes Lost at l1.
	var exempt_stranger_ids: Array[String] = [
		"i_bound_m", "i_player_made", "i_prior_made", "i_quest_tag", "i_quest_step_m",
		"i_consigned", "i_talisman", "i_pill", "i_tier2_cp", "i_grade2_art",
		"i_unique", "i_legendary", "i_named", "i_prov_field", "i_ledger_prov",
		"i_arc_item", "i_reserved", "i_shelf_prot",
	]
	for keep_id in exempt_stranger_ids:
		assert_true(db.has_record("items", keep_id), "exempt item '%s' strictly preserved" % keep_id)
		assert_eq(str(db.peek_record("items", keep_id).get("owner_id", "")), "l1", "heirless exempt item '%s' becomes Lost at l1" % keep_id)
		assert_true(bool(db.peek_record("items", keep_id).get("lost", false)), "heirless exempt item '%s' flagged Lost" % keep_id)

	# 3. Mundane items owned by cast / active-arc / player — OR looted by player — are strictly preserved.
	#    Note: `observer_watched` is NEVER exempt (P1-2: zero watchlist perturbation).
	db.put("items", {"id": "i_watched_heirless_m", "kind": "artifact", "grade": 0, "owner_id": "p_dead_watched"})
	db.put("items", {"id": "i_cast_m", "kind": "cong_phap", "tier": 0, "owner_id": "p_dead_cast"})
	db.put("items", {"id": "i_arc_lead_m", "kind": "artifact", "grade": 1, "owner_id": "p_dead_arc"})
	db.put("items", {"id": "i_dead_pl_m", "kind": "artifact", "grade": 0, "owner_id": "p_dead_player"})
	db.put("items", {"id": "i_pl_loot_m", "kind": "artifact", "grade": 0, "owner_id": "p_dead_stranger"})

	db.items_on_death("p_dead_watched", "l1", "", "")
	db.items_on_death("p_dead_cast", "l1", "", "")
	db.items_on_death("p_dead_arc", "l1", "", "")
	db.items_on_death("p_dead_player", "l1", "", "")
	db.items_on_death("p_dead_stranger", "l1", "p_player", "")

	assert_false(db.has_record("items", "i_watched_heirless_m"), "observer_watched does NOT exempt heirless mundane item (zero watchlist perturbation)")
	for keep_owner_id in ["i_cast_m", "i_arc_lead_m", "i_dead_pl_m"]:
		assert_true(db.has_record("items", keep_owner_id), "exempt-owner item '%s' preserved" % keep_owner_id)
	assert_true(db.has_record("items", "i_pl_loot_m"), "player killer still loots mundane item")
	assert_eq(str(db.peek_record("items", "i_pl_loot_m").get("owner_id", "")), "p_player", "player owns looted item")

	# 4. S11 GC sweep removes unowned / dead-stranger mundane items, honors `lost_decay_years` (30y)
	#    for bare-place Lost items (logging `tick_item_decay` when expired), and preserves claim:/vault:/living/tier>=2/bound.
	db.put("items", {"id": "i_unowned_m", "kind": "cong_phap", "tier": 0, "owner_id": ""})
	db.put("items", {"id": "i_lost_fresh", "kind": "artifact", "grade": 1, "owner_id": "l1", "lost": true, "lost_since": 1200})
	db.put("items", {"id": "i_lost_29y", "kind": "artifact", "grade": 1, "owner_id": "l1", "lost": true, "lost_since": 1171})
	db.put("items", {"id": "i_lost_30y", "kind": "artifact", "grade": 1, "name": "Old Blade", "owner_id": "l1", "lost": true, "lost_since": 1170})
	db.put("items", {"id": "i_lost_bound_100y", "kind": "artifact", "grade": 0, "bound": true, "owner_id": "l1", "lost": true, "lost_since": 1100})
	db.put("items", {"id": "i_claim_m", "kind": "artifact", "grade": 0, "owner_id": "claim:l1:p_player", "lost": true})
	db.put("items", {"id": "i_vault_m", "kind": "cong_phap", "tier": 0, "owner_id": "vault:s1"})
	db.put("items", {"id": "i_living_m", "kind": "artifact", "grade": 0, "owner_id": "p_heir"})
	db.put("items", {"id": "i_lost_tier2", "kind": "artifact", "grade": 2, "owner_id": "l1", "lost": true, "lost_since": 1100})

	var pre_events: int = db.count("events")
	var gc_n: int = db.gc_mundane_dead_and_unowned_items(1200, 30)
	assert_eq(gc_n, 2, "GC sweeps exactly unowned + >=30y expired Lost mundane items")
	assert_false(db.has_record("items", "i_unowned_m"), "unowned mundane item GC'd")
	assert_true(db.has_record("items", "i_lost_fresh"), "fresh Lost mundane item preserved before lost_decay_years")
	assert_true(db.has_record("items", "i_lost_29y"), "29y Lost mundane item preserved (Rule 14 / AC-ID-92)")
	assert_false(db.has_record("items", "i_lost_30y"), "30y Lost mundane item decayed at lost_decay_years")
	assert_true(db.has_record("items", "i_lost_bound_100y"), "100y Lost bound item strictly preserved")
	assert_true(db.has_record("items", "i_claim_m"), "claim:* item strictly preserved")
	assert_true(db.has_record("items", "i_vault_m"), "vault:* item strictly preserved")
	assert_true(db.has_record("items", "i_living_m"), "living NPC item strictly preserved")
	assert_true(db.has_record("items", "i_lost_tier2"), "Lost tier >= 2 item strictly preserved")
	assert_eq(db.count("events"), pre_events + 1, "expired Lost item emitted standard tick_item_decay event")
	var found_decay_ev: bool = false
	for ev in db.all("events"):
		if str(ev.get("type", "")) == "tick_item_decay" and str((ev.get("data", {}) as Dictionary).get("item_id", "")) == "i_lost_30y":
			found_decay_ev = true
			break
	assert_true(found_decay_ev, "tick_item_decay event logged for expired Lost item")

	# Strictly zero cash minted/burned by estate sink & GC.
	var chk: Dictionary = money.season_check()
	assert_near(absf(float(chk.get("gap", 0.0))), 0.0, 1e-9, "estate sink mints/burns zero cash (|gap| == 0)")


func test_s11_dead_stranger_stub_cast_slimming_and_event_pruning() -> void:
	var db := WorldDB.new()
	db.put("people", {"id": "p_player", "name": "Player", "alive": true, "is_player": true})
	db.put("people", {"id": "p_prior", "name": "Prior Life", "alive": false, "prior_player": true, "death_year": 1100, "techniques": {"t": {}}, "tree_nodes": [1]})

	# Dead ordinary stranger with ever_joined_sect + breakthrough_ages + memories: MUST compact to stub
	# while keeping _STUB_KEEP_KEYS (born_year, ever_joined_sect, breakthrough_ages, co_parent_id, dao_lineage_id)
	# and stripping heavy blobs + memories.
	db.put("people", _dead_npc("p_stranger_sect_bt", 1180, {
		"ever_joined_sect": true,
		"breakthrough_ages": {"1": 34},
	}))
	db.put("ratings", {"id": "p_stranger_sect_bt", "base": 950.0, "offset": 0.0, "n": 3})

	# Dead cast legend past 20y retention with 20 memories: MUST be cast-slimmed (NOT compacted=true),
	# preserving identity/portrait/lineage/realm/death and latest 8 memories, stripping heavy combat/build/agent blobs.
	var many_mems: Array = []
	for i in range(20):
		many_mems.append({"yr": 1100 + i, "s": 0, "kind": "duel_win", "ref_id": "em%d" % i})
	db.put("people", _dead_npc("p_cast_old", 1160, {
		"cast_key": "hero_legend",
		"fixed": true,
		"created_by": "cast",
		"memories": many_mems,
	}))
	db.put("ratings", {"id": "p_cast_old", "base": 1500.0, "offset": 0.0, "n": 10})

	# Dead cast at exact 20y boundary (Cycle 10 _DEAD_CAST_RETAIN_YEARS = 20): MUST NOT be slimmed yet.
	db.put("people", _dead_npc("p_cast_30y", 1180, {
		"cast_key": "hero_recent",
		"fixed": true,
	}))

	# Dead NPC with durable player_milestones or hoa_than_root_tier still exempt from stranger stubbing.
	db.put("people", _dead_npc("p_ms_ht", 1185, {"hoa_than_root_tier": 3}))

	# Events: expired >50y tie_end(betrayal), expired >50y non-news tick_duel_kill on cast,
	# vs protected dynamic_era_shift / great_power_shift / ruin_formed / cast_life / chronicle.
	var ev_tie_old: String = db.log_event(1130, 0, "tie_end", "", ["p_cast_old", "p_stranger_sect_bt"], [], [], {"news": "betrayal", "reason": "betrayed"})
	var ev_kill_old: String = db.log_event(1130, 0, "tick_duel_kill", "Old duel kill", ["p_cast_old", "p_stranger_sect_bt"], [], [], {"news": false})
	var ev_era: String = db.log_event(1130, 0, "dynamic_era_shift", "Age of Warring Sects", [], [], [], {})
	var ev_gp: String = db.log_event(1130, 0, "great_power_shift", "New Great Power", ["p_cast_old"], [], [], {})
	var ev_ruin: String = db.log_event(1130, 0, "ruin_formed", "Fallen Citadel", [], ["l1"], [], {})
	var ev_cl: String = db.log_event(1130, 0, "cast_life", "Cast milestone", ["p_cast_old"], [], [], {"cast_life": true})

	var compacted: int = _Pruning.compact_dead_strangers(db, 1200, "p_player", 10, {}, [], {})
	assert_eq(compacted, 1, "dead stranger with ever_joined_sect + breakthrough_ages compacts to stub")

	var stub: Dictionary = db.get_record("people", "p_stranger_sect_bt")
	assert_true(bool(stub.get("compacted", false)), "dead stranger marked compacted=true")
	assert_eq(int(stub.get("born_year", -1)), 1108, "stub keeps born_year")
	assert_true(bool(stub.get("ever_joined_sect", false)), "stub keeps ever_joined_sect")
	assert_eq(int((stub.get("breakthrough_ages", {}) as Dictionary).get("1", -1)), 34, "stub keeps breakthrough_ages")
	assert_eq(str(stub.get("co_parent_id", "")), "p_coparent", "stub keeps co_parent_id")
	assert_eq(str(stub.get("dao_lineage_id", "")), "lin_1", "stub keeps dao_lineage_id")
	assert_false(stub.has("memories"), "dead ordinary stranger memories stripped")
	for stripped_k in ["techniques", "tree_nodes", "linh_can", "thien_phu", "diagram", "agent", "npc_traits", "skills", "equipped"]:
		assert_false(stub.has(stripped_k), "dead stranger stripped '%s'" % stripped_k)
	assert_false(db.has_record("ratings", "p_stranger_sect_bt"), "dead stranger rating removed")

	# Verify dead cast > 20y slimmed cleanly.
	var cast_rec: Dictionary = db.get_record("people", "p_cast_old")
	assert_false(bool(cast_rec.get("compacted", false)), "dead cast NOT marked stranger compacted")
	assert_true(bool(cast_rec.get("cast_compacted", false)), "dead cast marked cast_compacted=true")
	assert_eq(str(cast_rec.get("cast_key", "")), "hero_legend", "dead cast keeps cast_key")
	assert_eq(str(cast_rec.get("portrait", "")), "port_legend_01", "dead cast keeps portrait")
	assert_eq(str(cast_rec.get("parent_id", "")), "p_parent", "dead cast keeps lineage parent_id")
	assert_eq(int(cast_rec.get("death_year", -1)), 1160, "dead cast keeps death_year")
	assert_true(cast_rec.get("memories", null) is Array, "dead cast keeps memories array")
	var kept_mems: Array = cast_rec["memories"] as Array
	assert_eq(kept_mems.size(), 8, "dead cast memories capped at 8 latest entries")
	assert_eq(int((kept_mems[0] as Dictionary)["yr"]), 1112, "oldest retained cast memory is index 12 (latest 8)")
	for cast_stripped_k in ["techniques", "tree_nodes", "linh_can", "thien_phu", "diagram", "agent", "npc_traits", "skills", "equipped", "equip_slots"]:
		assert_false(cast_rec.has(cast_stripped_k), "dead cast stripped heavy blob '%s'" % cast_stripped_k)
	assert_false(db.has_record("ratings", "p_cast_old"), "dead cast >20y rating removed")

	# Boundary 20y dead cast, prior player, and hoa_than milestone untouched.
	assert_false(bool(db.get_record("people", "p_cast_30y").get("cast_compacted", false)), "20y boundary dead cast not slimmed yet")
	assert_true(db.get_record("people", "p_cast_30y").has("tree_nodes"), "20y boundary dead cast retains tree_nodes")
	assert_true(db.get_record("people", "p_prior").has("tree_nodes"), "prior player never slimmed")
	assert_false(bool(db.get_record("people", "p_ms_ht").get("compacted", false)), "hoa_than_root_tier > 0 not stranger-stubbed")

	# Event pruning: expired tie_end & non-news tick_duel_kill pruned; chronicles preserved.
	var pruned_ev: int = _Pruning.prune_old_events(db, 1200, "p_player", 50, {}, [], {}, {}, 10)
	assert_eq(pruned_ev, 2, "expired >50y tie_end and non-news tick_duel_kill pruned")
	assert_false(db.has_record("events", ev_tie_old), "expired >50y tie_end pruned")
	assert_false(db.has_record("events", ev_kill_old), "expired >50y non-news tick_duel_kill pruned")
	assert_true(db.has_record("events", ev_era), "dynamic_era_shift preserved")
	assert_true(db.has_record("events", ev_gp), "great_power_shift preserved")
	assert_true(db.has_record("events", ev_ruin), "ruin_formed preserved")
	assert_true(db.has_record("events", ev_cl), "cast_life preserved")


func test_p1_2_twin_world_watched_vs_unwatched_death_tier0_hash_identical() -> void:
	# P1-2: Twin-world test verifying watching/memorializing an NPC NEVER perturbs item inheritance,
	# estate sink, S11 GC, or WorldTicker.sim_projection_hash(db).
	var hashes := {}
	var item_sets := {}
	for watched in [false, true]:
		var db := WorldDB.new()
		db.put("world", {"id": "w_clock", "season": 1220 * 4})
		db.put("places", {"id": "l1", "name": "Azure Town"})
		db.put("people", {"id": "p_heir", "name": "Living Heir", "alive": true, "is_player": false, "realm_index": 0, "stage": 0, "age": 30.0})
		db.put("people", {
			"id": "p_stranger_a",
			"name": "Heirless Stranger",
			"alive": false,
			"is_player": false,
			"realm_index": 0,
			"stage": 0,
			"age": 80.0,
			"death_year": 1219,
			"equipped": ["i_a_t0"],
			"equip_slots": {"i_a_t0": "weapon"},
		})
		db.put("people", {
			"id": "p_stranger_b",
			"name": "Heired Stranger",
			"alive": false,
			"is_player": false,
			"realm_index": 0,
			"stage": 0,
			"age": 82.0,
			"death_year": 1219,
			"equipped": ["i_b_t0"],
			"equip_slots": {"i_b_t0": "weapon"},
		})
		db.put("items", {"id": "i_a_t0", "kind": "artifact", "grade": 0, "owner_id": "p_stranger_a"})
		db.put("items", {"id": "i_a_cp0", "kind": "cong_phap", "tier": 0, "owner_id": "p_stranger_a"})
		db.put("items", {"id": "i_a_bound", "kind": "artifact", "grade": 0, "bound": true, "owner_id": "p_stranger_a"})
		db.put("items", {"id": "i_b_t0", "kind": "artifact", "grade": 0, "owner_id": "p_stranger_b"})
		db.put("items", {"id": "i_unowned_t0", "kind": "cong_phap", "tier": 0, "owner_id": ""})
		if watched:
			db.set_person_flag_raw("p_stranger_a", "observer_watched", true)
			db.set_person_flag_raw("p_stranger_b", "observer_watched", true)
			db.put("world", {
				"id": "w_observer_state",
				"watchlist_npcs": ["p_stranger_a"],
				"memorials": [{"pid": "p_stranger_b"}],
			})
		db.items_on_death("p_stranger_a", "l1", "", "")
		db.items_on_death("p_stranger_b", "l1", "", "p_heir")
		_Pruning.compact_dead_strangers(db, 1220, "", 10, {}, [], {}, {}, 30)
		var keys: Array = db.table_view("items").keys()
		keys.sort()
		item_sets[watched] = keys
		hashes[watched] = WorldTicker.sim_projection_hash(db)

	assert_eq(item_sets[true], item_sets[false], "watched vs unwatched surviving item ids identical")
	assert_eq(hashes[true], hashes[false], "watched vs unwatched sim_projection_hash bit-identical")


func test_p1_3_cast_slimming_allowlist_rule19_exemptions_and_no_early_return_skip() -> void:
	# P1-3:
	# 1. `compact_dead_cast_records` enforces explicit cast/fixed/history allow-list AND Rule 19 exemptions
	#    (divine_touched, met-by-player, tied-to-living, active-arc, player/prior-player).
	# 2. Runs deterministically even when dead-stranger candidates are empty (no early-return skip).
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Hub"})
	db.put("people", {"id": "p_player", "name": "Hero", "alive": true, "is_player": true, "met_list": ["p_cast_met_list"]})
	db.put("people", {"id": "p_living_pal", "name": "Living Pal", "alive": true, "is_player": false})
	db.put("people", _dead_npc("p_dead_player", 1150, {"is_player": true, "cast_key": "ck_pl"}))
	db.put("people", _dead_npc("p_prior_pl", 1150, {"prior_player": true, "cast_key": "ck_prior"}))

	# Non-cast / non-fixed / non-history dead record (e.g., milestone-protected non-stranger): MUST NOT be cast-slimmed!
	db.put("people", _dead_npc("p_non_cast_ms", 1150, {"hoa_than_root_tier": 3}))
	# Cast record with divine_touched: MUST NOT be cast-slimmed!
	db.put("people", _dead_npc("p_cast_divine", 1150, {"cast_key": "ck_div", "divine_touched": true}))
	# Cast record met by player (flag, attitude, met_list, and tick_met_set): MUST NOT be cast-slimmed!
	db.put("people", _dead_npc("p_cast_met_flag", 1150, {"cast_key": "ck_mf", "met_player": true}))
	db.put("people", _dead_npc("p_cast_att", 1150, {"cast_key": "ck_att", "attitude": 25}))
	db.put("people", _dead_npc("p_cast_met_list", 1150, {"cast_key": "ck_ml"}))
	db.put("people", _dead_npc("p_cast_tick_met", 1150, {"cast_key": "ck_tm"}))
	# Cast record tied to a living NPC: MUST NOT be cast-slimmed!
	db.put("people", _dead_npc("p_cast_tied_living", 1150, {"cast_key": "ck_tl"}))
	db.put("ties", {"id": "t_live", "a": "p_cast_tied_living", "b": "p_living_pal", "kind": "friend"})
	# Cast record in an active NPC arc: MUST NOT be cast-slimmed!
	db.put("people", _dead_npc("p_cast_active_arc", 1150, {"cast_key": "ck_arc"}))
	db.put("world", {
		"id": "w_npc_arcs",
		"active": [{"arc_id": "arc_live", "roles": {"lead_a": "p_cast_active_arc", "lead_b": "p_living_pal"}}],
		"actor_claims": {},
	})
	# Eligible dead cast & history records (no Rule 19 exemption, dead > 30y): MUST be cast-slimmed
	# even though there are ZERO dead-stranger candidates!
	db.put("people", _dead_npc("p_cast_eligible", 1150, {"cast_key": "ck_ok"}))
	db.put("people", _dead_npc("p_hist_eligible", 1150, {"history": true}))
	# Orphan mundane item MUST also be GC'd even when dead-stranger candidates are empty!
	db.put("items", {"id": "i_orphan_gc", "kind": "artifact", "grade": 0, "owner_id": ""})

	var compacted_strangers: int = _Pruning.compact_dead_strangers(
		db, 1200, "p_player", 10, {"p_cast_tick_met": true}, [], {}, {}, 30
	)
	assert_eq(compacted_strangers, 0, "zero dead-stranger candidates present")
	assert_false(db.has_record("items", "i_orphan_gc"), "mundane GC still ran despite empty dead-stranger candidates")

	for ok_id in ["p_cast_eligible", "p_hist_eligible"]:
		var rec: Dictionary = db.peek_record("people", ok_id)
		assert_true(bool(rec.get("cast_compacted", false)), "eligible cast/history '%s' slimmed despite empty stranger candidates" % ok_id)
		assert_false(rec.has("tree_nodes"), "eligible cast/history '%s' stripped heavy tree_nodes" % ok_id)

	for exempt_id in [
		"p_dead_player", "p_prior_pl", "p_non_cast_ms", "p_cast_divine",
		"p_cast_met_flag", "p_cast_att", "p_cast_met_list", "p_cast_tick_met",
		"p_cast_tied_living", "p_cast_active_arc",
	]:
		var rec: Dictionary = db.peek_record("people", exempt_id)
		assert_false(bool(rec.get("cast_compacted", false)), "exempt '%s' MUST NOT be cast-slimmed" % exempt_id)
		assert_true(rec.has("tree_nodes"), "exempt '%s' retains full tree_nodes" % exempt_id)


func test_p1_4_cast_compacted_dead_index_continuous_vs_reload_determinism_past_30y() -> void:
	# P1-4: Verify `cast_compacted` is handled identically at all 3 `_dead_uncompacted` index sites
	# (`_note_person`, `mark_dead`, `ensure_dead_index`) so continuous vs save+reload runs past year 30
	# have identical `_dead_uncompacted` sets and bit-identical `sim_projection_hash`.
	var make_db := func() -> WorldDB:
		var d := WorldDB.new()
		d.put("world", {"id": "w_clock", "season": 1220 * 4})
		d.put("places", {"id": "l1", "name": "Hub"})
		d.put("people", {"id": "p_live", "name": "Living", "alive": true, "is_player": false, "realm_index": 0, "stage": 0, "age": 20.0})
		d.put("people", _dead_npc("p_cast_1", 1185, {"cast_key": "ck_1", "fixed": true}))
		d.put("people", _dead_npc("p_cast_2", 1205, {"cast_key": "ck_2", "fixed": true}))
		d.put("people", _dead_npc("p_stranger_1", 1205, {}))
		return d

	# Continuous run: Y1220 (35y after p_cast_1 death -> cast_compacted) -> Y1240 (35y after p_cast_2 death).
	var db_cont: WorldDB = make_db.call()
	_Pruning.compact_dead_strangers(db_cont, 1220, "", 10, {}, [], {}, {}, 30)
	assert_true(bool(db_cont.peek_record("people", "p_cast_1").get("cast_compacted", false)), "cont: p_cast_1 slimmed at Y1220")
	assert_false(db_cont.dead_uncompacted_view().has("p_cast_1"), "cont: p_cast_1 removed from _dead_uncompacted")

	# Reloaded run: save at Y1220 right after p_cast_1 is cast_compacted, reload via JSON, then continue to Y1240.
	var snap_json: String = JSON.stringify(db_cont.to_dict(false), "", false, true)
	var db_rel: WorldDB = WorldDB.from_dict(JSON.parse_string(snap_json) as Dictionary, true, true)
	db_rel.ensure_dead_index()
	assert_false(db_rel.dead_uncompacted_view().has("p_cast_1"), "reload ensure_dead_index excludes cast_compacted p_cast_1")
	# Also verify `_note_person` (`put`) and `mark_dead` exclude `cast_compacted`.
	var rec_c1: Dictionary = db_rel.get_record("people", "p_cast_1")
	db_rel.put("people", rec_c1)
	assert_false(db_rel.dead_uncompacted_view().has("p_cast_1"), "_note_person excludes cast_compacted")
	db_rel.mark_dead("p_cast_1")
	assert_false(db_rel.dead_uncompacted_view().has("p_cast_1"), "mark_dead excludes cast_compacted")

	# Advance both to Y1240 and assert identical _dead_uncompacted keys and bit-identical sim_projection_hash
	# (with symmetric JSON load normalization, matching observer_speed_invariance_test._loaded_state_hash).
	for d_cur in [db_cont, db_rel]:
		d_cur.put("world", {"id": "w_clock", "season": 1240 * 4})
		_Pruning.compact_dead_strangers(d_cur, 1240, "", 10, {}, [], {}, {}, 30)
	var cont_dead_keys: Array = db_cont.dead_uncompacted_view().keys()
	var rel_dead_keys: Array = db_rel.dead_uncompacted_view().keys()
	cont_dead_keys.sort()
	rel_dead_keys.sort()
	assert_eq(rel_dead_keys, cont_dead_keys, "continuous vs reload _dead_uncompacted identical past Y30")
	var norm_cont: WorldDB = WorldDB.from_dict(
		JSON.parse_string(JSON.stringify(db_cont.to_dict(false), "", false, true)) as Dictionary, true, true
	)
	var norm_rel: WorldDB = WorldDB.from_dict(
		JSON.parse_string(JSON.stringify(db_rel.to_dict(false), "", false, true)) as Dictionary, true, true
	)
	assert_eq(
		WorldTicker.sim_projection_hash(norm_rel),
		WorldTicker.sim_projection_hash(norm_cont),
		"continuous vs reload sim_projection_hash bit-identical past Y30"
	)


func test_p2_tref_exact_field_guard_never_synthesizes_missing_fields() -> void:
	# P2: When `_tech_defs[tid]` has fields (e.g., `origin`) that a `cong_phap` item does NOT have,
	# or values that differ, `to_dict()` MUST NOT emit `_tref`, so `from_dict()` never synthesizes
	# missing fields onto the item.
	var db := WorldDB.new()
	var full_def := {
		"tech_id": "t_guard_test",
		"name": "Guard Canon",
		"tier": 2,
		"tech_kind": "main",
		"names": ["kim"],
		"layers": 12,
		"bonuses": [{"stat": "linh_luc_pct", "value": 8.0}],
		"passives": [],
		"abilities": [],
		"origin": "ancient_sect_alpha",
	}
	db.put("people", {
		"id": "p_g1",
		"name": "G1",
		"alive": true,
		"techniques": {"t_guard_test": {"def": full_def.duplicate(true), "layer": 3}},
	})
	db.put("people", {
		"id": "p_g2",
		"name": "G2",
		"alive": true,
		"techniques": {"t_guard_test": {"def": full_def.duplicate(true), "layer": 4}},
	})
	# Item missing `origin` (present in cdef): MUST NOT use `_tref` and MUST NOT gain `origin` on load!
	db.put("items", {
		"id": "i_missing_origin",
		"kind": "cong_phap",
		"owner_id": "p_g1",
		"tech_id": "t_guard_test",
		"name": "Guard Canon",
		"tier": 2,
		"tech_kind": "main",
		"names": ["kim"],
		"layers": 12,
		"bonuses": [{"stat": "linh_luc_pct", "value": 8.0}],
		"passives": [],
		"abilities": [],
		"seal_clusters": [],
	})
	# Item with EVERY cdef field matching identically: MAY use `_tref` and round-trips identically!
	db.put("items", {
		"id": "i_exact_match",
		"kind": "cong_phap",
		"owner_id": "p_g2",
		"tech_id": "t_guard_test",
		"name": "Guard Canon",
		"tier": 2,
		"tech_kind": "main",
		"names": ["kim"],
		"layers": 12,
		"bonuses": [{"stat": "linh_luc_pct", "value": 8.0}],
		"passives": [],
		"abilities": [],
		"seal_clusters": [],
		"origin": "ancient_sect_alpha",
	})

	var ser: Dictionary = db.to_dict(true)
	var ser_items: Dictionary = (ser["tables"] as Dictionary)["items"] as Dictionary
	assert_false((ser_items["i_missing_origin"] as Dictionary).has("_tref"), "item missing cdef field 'origin' does NOT emit _tref")
	assert_eq(str((ser_items["i_exact_match"] as Dictionary).get("_tref", "")), "t_guard_test", "exact-match item emits _tref")

	var rel: WorldDB = WorldDB.from_dict(JSON.parse_string(JSON.stringify(ser, "", false, true)) as Dictionary, true, true)
	var rel_miss: Dictionary = rel.peek_record("items", "i_missing_origin")
	var rel_exact: Dictionary = rel.peek_record("items", "i_exact_match")
	assert_false(rel_miss.has("origin"), "from_dict() NEVER synthesizes missing 'origin' onto item")
	assert_eq(str(rel_exact.get("origin", "")), "ancient_sect_alpha", "exact-match item restores 'origin' losslessly")


func test_p2_build_generator_create_person_and_on_stage_up_native_vs_gdscript_parity() -> void:
	# P2: Verifies BuildGenerator.create_person() and on_stage_up() (including masteries & diagram
	# eligibility fast-paths) produce bit-identical records between Native and forced GDScript.
	var gd: GameData = game_data()
	var tree: DaoDoTree = TestFixtures.tree()
	var snapshots := {}
	var rng_states := {}
	for force_gd in [false, true]:
		BuildGenerator.force_gdscript_allocator = force_gd
		_WorldSimBackend.force_gdscript = force_gd
		var db := WorldDB.new()
		db.put("places", {"id": "l1", "name": "Test Peak", "type": "thanh", "density": 1.2})
		var bg := BuildGenerator.new(gd, tree, db)
		var r := rng(20261216)
		var pids: Array[String] = []
		for realm_i in [0, 1, 2, 3]:
			for k in 2:
				var pid: String = bg.create_person(r, {
					"realm_index": realm_i,
					"stage": 0,
					"location_id": "l1",
					"game_seed": "20261216",
				})
				pids.append(pid)
		# Advance every created NPC across multiple stages & a realm breakthrough via on_stage_up().
		var now_s: int = 1200 * 4
		for pid in pids:
			var rec: Dictionary = db.get_record("people", pid)
			var cur_r: int = int(rec.get("realm_index", 0))
			var max_st: int = gd.stage_count(cur_r) - 1
			for st in range(1, max_st + 1):
				now_s += 1
				rec["stage"] = st
				bg.on_stage_up(pid, "20261216", now_s)
			if cur_r + 1 < gd.realms().size():
				now_s += 1
				rec["realm_index"] = cur_r + 1
				rec["stage"] = 0
				bg.on_stage_up(pid, "20261216", now_s)
		var out_recs := {}
		for pid in pids:
			out_recs[pid] = db.peek_record("people", pid)
		snapshots[force_gd] = JSON.stringify(out_recs, "", true, true)
		rng_states[force_gd] = r.state

	assert_eq(rng_states[false], rng_states[true], "create_person + on_stage_up RNG state Native == GDScript")
	assert_eq(snapshots[false], snapshots[true], "create_person + on_stage_up records bit-identical Native == GDScript")
