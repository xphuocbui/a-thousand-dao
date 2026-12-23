extends DaoTestSuite
## Cycle 15 Lane C15-1 unit tests covering:
## - P1-5 lossless save compaction round-trip (native & GDScript fallback) + copy_tables=false non-mutation
## - P1-5 cache eviction safety across WorldSimCore / S8FastCache / RatingService / NpcColocationResolver
## - P1-4a RatingService top50_living_pids shrink safety & native collect_war_enemies_by_sect parity
## - P1-4b MarketAuctionsBidding empty art_aff fast-exit
## - P2-1 take_protege fallout/history/feud blocking (GDScript & native parity)

const _AgencyGuards := preload("res://src/gameplay/world/npc_agency_guards.gd")
const _NpcMilestones := preload("res://src/gameplay/world/npc_milestones.gd")
const _MarketAuctionsBidding := preload("res://src/gameplay/economy/market_auctions_bidding.gd")
const _ColocResolver := preload("res://src/gameplay/world/npc_colocation_resolver.gd")
const _S8FastCache := preload("res://src/gameplay/world/s8_fast_cache.gd")


func _make_rich_db() -> WorldDB:
	var db := WorldDB.new()
	var shared_ab := [{"ability_id": "a_slash", "unlock_layer": 1}, {"ability_id": "a_guard", "unlock_layer": 3}]
	var shared_bn := [{"stat": "attack_pct", "value": 10.0}]
	var shared_nm := ["kim", "hoa"]
	db.put("people", {
		"id": "p1",
		"name": "Hero One",
		"alive": true,
		"gender": "male",
		"created_by": "worldgen",
		"sect_rank": "noi_mon",
		"home_id": "",
		"realm_index": 2,
		"stage": 1,
		"tree_nodes": [1, 2, 1025, 9031],
		"techniques": {
			"proc_t1": {
				"def": {
					"tech_id": "proc_t1",
					"name": "Crimson Art",
					"abilities": shared_ab.duplicate(true),
					"bonuses": shared_bn.duplicate(true),
					"names": shared_nm.duplicate(true),
					"seal_clusters": [],
				},
				"layer": 3,
				"mastery": 0.0,
				"seal_seasons": 0,
			},
			"shared_t": {
				"def": {
					"tech_id": "shared_t",
					"name": "Shared Canon",
					"abilities": shared_ab.duplicate(true),
					"bonuses": shared_bn.duplicate(true),
					"names": shared_nm.duplicate(true),
					"seal_clusters": [],
				},
				"layer": 5,
				"mastery": 0.0,
				"seal_seasons": 0,
			},
		},
		"life_ledger": [
			{"y": 1205, "sn": 1, "kind": "breakthrough", "ev_id": "e1", "place_id": "l_grand_hall", "sect_id": "s_azure_peak", "detail": "core_stage", "other_id": "", "other_name": "", "item_name": ""},
			{"y": 1208, "sn": 2, "kind": "duel_win", "ev_id": "e2", "place_id": "l_grand_hall", "sect_id": "s_azure_peak", "detail": "core_stage", "other_id": "p2", "other_name": "Rival Two", "item_name": ""},
		],
	})
	db.put("people", {
		"id": "p2",
		"name": "Rival Two",
		"alive": false,
		"gender": "female",
		"created_by": "worldgen",
		"death_cause": "Thọ nguyên cạn kiệt",
		"sect_rank": "ngoai_mon",
		"home_id": "",
		"compacted": true,
		"has_ledger_or_biography_milestone": true,
		"realm_index": 1,
		"life_ledger": [
			{"y": 1205, "sn": 1, "kind": "breakthrough", "ev_id": "e1", "place_id": "l_grand_hall", "sect_id": "s_azure_peak", "detail": "core_stage", "other_id": "", "other_name": "", "item_name": ""},
		],
	})
	db.put("people", {
		"id": "p3",
		"name": "Peer Three",
		"alive": true,
		"gender": "male",
		"realm_index": 2,
		"techniques": {
			"proc_t2": {
				"def": {
					"tech_id": "proc_t2",
					"name": "Azure Art",
					"abilities": shared_ab.duplicate(true),
					"bonuses": shared_bn.duplicate(true),
					"names": shared_nm.duplicate(true),
					"seal_clusters": [],
				},
				"layer": 2,
				"mastery": 0.0,
				"seal_seasons": 0,
			},
			"shared_t": {
				"def": {
					"tech_id": "shared_t",
					"name": "Shared Canon",
					"abilities": shared_ab.duplicate(true),
					"bonuses": shared_bn.duplicate(true),
					"names": shared_nm.duplicate(true),
					"seal_clusters": [],
				},
				"layer": 4,
				"mastery": 0.0,
				"seal_seasons": 0,
			},
		},
	})
	db.put("events", {
		"id": "e1",
		"type": "breakthrough",
		"year": 1205,
		"season": 1,
		"people": ["p1"],
		"places": ["l_grand_hall"],
		"items": [],
		"text": "",
		"data": {
			"a": "p1",
			"place": "l_grand_hall",
			"text_key": "history.breakthrough",
			"text_params": {"year": 1205, "season": 1, "actor": "Hero One", "actor_name": "Hero One"},
			"refs": {"actor": "Hero One"},
		},
	})
	db.put("events", {
		"id": "e2",
		"type": "breakthrough",
		"year": 1208,
		"season": 2,
		"people": ["p1", "p2"],
		"places": ["l_grand_hall"],
		"items": [],
		"text": "",
		"data": {
			"a": "p1",
			"b": "p2",
			"place": "l_grand_hall",
			"text_key": "history.breakthrough",
			"text_params": {"year": 1208, "season": 2, "actor": "Hero One", "actor_name": "Hero One"},
			"refs": {"actor": "Hero One"},
		},
	})
	return db


func test_lossless_save_compaction_roundtrip_and_non_mutation() -> void:
	var db := _make_rich_db()
	var snap_p1_before: String = JSON.stringify(db.peek_record("people", "p1"))
	var snap_e1_before: String = JSON.stringify(db.peek_record("events", "e1"))
	var d_raw: Dictionary = db.to_dict(false)

	# Confirm compact encodings actually engaged.
	var p1_c: Dictionary = (d_raw["tables"]["people"] as Dictionary)["p1"] as Dictionary
	var p2_c: Dictionary = (d_raw["tables"]["people"] as Dictionary)["p2"] as Dictionary
	assert_true(p1_c.has("_sm"), "p1 uses _sm bitmask")
	assert_true(p2_c.has("_sm"), "p2 uses _sm bitmask")
	assert_true(p1_c["tree_nodes"] is String, "tree_nodes packed as base64 uint16 LE string")
	assert_true((p1_c["techniques"] as Dictionary)["shared_t"] is int, "default def_ref technique collapsed to bare int")
	assert_true(d_raw.has("_td_sub"), "shared technique sub-fields pooled in _td_sub")
	assert_true(d_raw.has("_ll_tk"), "shared life_ledger strings pooled in _ll_tk")
	assert_true(d_raw.has("_ev_tk"), "event tokens pooled in _ev_tk")
	# Confirm copy_tables=false did NOT mutate live records.
	assert_eq(JSON.stringify(db.peek_record("people", "p1")), snap_p1_before, "live p1 not mutated by to_dict(false)")
	assert_eq(JSON.stringify(db.peek_record("events", "e1")), snap_e1_before, "live e1 not mutated by to_dict(false)")

	# Round-trip with native hydration AND forced-GDScript fallback.
	var prev_force: bool = WorldSimBackend.force_gdscript
	for mode_gd in [false, true]:
		WorldSimBackend.force_gdscript = mode_gd
		var copy_dict: Dictionary = bytes_to_var(var_to_bytes(d_raw)) as Dictionary
		var db_rt := WorldDB.from_dict(copy_dict, false, true)
		var lbl := "gd_fallback" if mode_gd else "native"
		var p1_rt: Dictionary = db_rt.peek_record("people", "p1")
		var p2_rt: Dictionary = db_rt.peek_record("people", "p2")
		assert_eq(p1_rt.get("gender"), "male", "%s p1 gender restored" % lbl)
		assert_eq(p1_rt.get("created_by"), "worldgen", "%s p1 created_by restored" % lbl)
		assert_eq(p1_rt.get("sect_rank"), "noi_mon", "%s p1 sect_rank restored" % lbl)
		assert_eq(p1_rt.get("home_id"), "", "%s p1 home_id restored" % lbl)
		assert_eq(p1_rt.get("tree_nodes"), [1, 2, 1025, 9031], "%s p1 tree_nodes uint16 LE restored" % lbl)
		assert_eq(p2_rt.get("gender"), "female", "%s p2 gender restored" % lbl)
		assert_eq(p2_rt.get("death_cause"), "Thọ nguyên cạn kiệt", "%s p2 death_cause restored" % lbl)
		assert_eq(bool(p2_rt.get("compacted", false)), true, "%s p2 compacted restored" % lbl)
		assert_eq(bool(p2_rt.get("has_ledger_or_biography_milestone", false)), true, "%s p2 milestone flag restored" % lbl)
		var proc_d: Dictionary = ((p1_rt["techniques"] as Dictionary)["proc_t1"] as Dictionary)["def"] as Dictionary
		assert_eq(proc_d.get("tech_id"), "proc_t1", "%s inline tech_id restored" % lbl)
		assert_eq((proc_d.get("abilities") as Array).size(), 2, "%s _td_sub abilities restored" % lbl)
		assert_eq((proc_d.get("bonuses") as Array).size(), 1, "%s _td_sub bonuses restored" % lbl)
		assert_eq(proc_d.get("names"), ["kim", "hoa"], "%s _td_sub names restored" % lbl)
		assert_eq(((p1_rt["techniques"] as Dictionary)["shared_t"] as Dictionary).get("layer"), 5, "%s bare-int technique layer restored" % lbl)
		assert_eq((((p1_rt["life_ledger"] as Array)[0]) as Dictionary).get("place_id"), "l_grand_hall", "%s _ll_tk place_id restored" % lbl)
		assert_eq((((p1_rt["life_ledger"] as Array)[0]) as Dictionary).get("sect_id"), "s_azure_peak", "%s _ll_tk sect_id restored" % lbl)
		var e1_rt: Dictionary = db_rt.peek_record("events", "e1")
		assert_eq((e1_rt["data"] as Dictionary).get("text_params"), {"year": 1205, "season": 1, "actor": "Hero One", "actor_name": "Hero One"}, "%s _tp_i restored" % lbl)
		assert_eq((e1_rt["data"] as Dictionary).get("refs"), {"actor": "Hero One"}, "%s _rf_i restored" % lbl)
		var d_re: Dictionary = db_rt.to_dict(false)
		assert_eq(JSON.stringify(d_re), JSON.stringify(d_raw), "%s full re-serialization matches identically" % lbl)

		# Also round-trip through JSON.parse_string(JSON.stringify(...)) so JSON integers decoded as
		# TYPE_FLOAT / Variant::FLOAT (e.g., _ll_tk indices, collapsed bare-int technique layers, _sm,
		# _tf, _td_sub, _tp_i, _rf_i) hydrate identically on both native and GDScript paths.
		var json_raw: String = JSON.stringify(d_raw)
		var parsed_v: Variant = JSON.parse_string(json_raw)
		assert_true(parsed_v is Dictionary, "%s JSON.parse_string returned Dictionary" % lbl)
		var db_jr := WorldDB.from_dict(parsed_v as Dictionary, false, true)
		var p1_jr: Dictionary = db_jr.peek_record("people", "p1")
		var p2_jr: Dictionary = db_jr.peek_record("people", "p2")
		assert_eq(p1_jr.get("gender"), "male", "%s JSON p1 gender restored" % lbl)
		assert_eq(p1_jr.get("created_by"), "worldgen", "%s JSON p1 created_by restored" % lbl)
		assert_eq(p1_jr.get("sect_rank"), "noi_mon", "%s JSON p1 sect_rank restored" % lbl)
		assert_eq(p1_jr.get("home_id"), "", "%s JSON p1 home_id restored" % lbl)
		assert_eq(p1_jr.get("tree_nodes"), [1, 2, 1025, 9031], "%s JSON p1 tree_nodes restored" % lbl)
		assert_eq(p2_jr.get("gender"), "female", "%s JSON p2 gender restored" % lbl)
		assert_eq(p2_jr.get("death_cause"), "Thọ nguyên cạn kiệt", "%s JSON p2 death_cause restored" % lbl)
		assert_eq(bool(p2_jr.get("compacted", false)), true, "%s JSON p2 compacted restored" % lbl)
		assert_eq(bool(p2_jr.get("has_ledger_or_biography_milestone", false)), true, "%s JSON p2 milestone flag restored" % lbl)
		var shared_jr_v: Variant = (p1_jr["techniques"] as Dictionary)["shared_t"]
		assert_true(shared_jr_v is Dictionary, "%s JSON bare-float technique hydrated to Dictionary" % lbl)
		var shared_jr: Dictionary = shared_jr_v as Dictionary
		assert_eq(typeof(shared_jr.get("layer")), TYPE_INT, "%s JSON bare-float technique layer coerced to int" % lbl)
		assert_eq(int(shared_jr.get("layer", -1)), 5, "%s JSON bare-float technique layer == 5" % lbl)
		var proc_jr: Dictionary = ((p1_jr["techniques"] as Dictionary)["proc_t1"] as Dictionary)["def"] as Dictionary
		assert_eq(proc_jr.get("tech_id"), "proc_t1", "%s JSON inline tech_id restored" % lbl)
		assert_eq((proc_jr.get("abilities") as Array).size(), 2, "%s JSON _td_sub abilities restored" % lbl)
		assert_eq((proc_jr.get("bonuses") as Array).size(), 1, "%s JSON _td_sub bonuses restored" % lbl)
		assert_eq(proc_jr.get("names"), ["kim", "hoa"], "%s JSON _td_sub names restored" % lbl)
		assert_eq((((p1_jr["life_ledger"] as Array)[0]) as Dictionary).get("place_id"), "l_grand_hall", "%s JSON _ll_tk place_id restored" % lbl)
		assert_eq((((p1_jr["life_ledger"] as Array)[0]) as Dictionary).get("sect_id"), "s_azure_peak", "%s JSON _ll_tk sect_id restored" % lbl)
		assert_eq((((p2_jr["life_ledger"] as Array)[0]) as Dictionary).get("place_id"), "l_grand_hall", "%s JSON dead-stub _ll_tk place_id restored" % lbl)
		var e1_jr: Dictionary = db_jr.peek_record("events", "e1")
		var e1_tp: Dictionary = (e1_jr["data"] as Dictionary).get("text_params", {}) as Dictionary
		assert_eq(int(e1_tp.get("year", -1)), 1205, "%s JSON _tp_i year restored" % lbl)
		assert_eq(int(e1_tp.get("season", -1)), 1, "%s JSON _tp_i season restored" % lbl)
		assert_eq(e1_tp.get("actor"), "Hero One", "%s JSON _tp_i actor restored" % lbl)
		assert_eq(e1_tp.get("actor_name"), "Hero One", "%s JSON _tp_i actor_name restored" % lbl)
		assert_eq((e1_jr["data"] as Dictionary).get("refs"), {"actor": "Hero One"}, "%s JSON _rf_i restored" % lbl)
		var d_jr_re: Dictionary = db_jr.to_dict(false)
		assert_eq(JSON.stringify(JSON.parse_string(JSON.stringify(d_jr_re))), JSON.stringify(JSON.parse_string(JSON.stringify(d_raw))), "%s JSON round-trip re-serialization matches" % lbl)
		var p1_jr_re: Dictionary = (d_jr_re["tables"]["people"] as Dictionary)["p1"] as Dictionary
		assert_true((p1_jr_re["techniques"] as Dictionary)["shared_t"] is int, "%s JSON re-serialized bare-int technique stayed compact int" % lbl)
		assert_true(p1_jr_re["_sm"] is int, "%s JSON re-serialized _sm stayed compact int" % lbl)
		assert_true(((p1_jr_re["life_ledger"] as Array)[0] as Array)[4] is int, "%s JSON re-serialized _ll_tk index stayed compact int" % lbl)
	WorldSimBackend.force_gdscript = prev_force


func test_take_protege_blocks_past_sudo_fallout_and_feud() -> void:
	var db := WorldDB.new()
	db.put("people", {
		"id": "m1", "name": "Master", "alive": true, "realm_index": 3, "sect_id": "s1",
		"past_su_do": ["c_past"],
		"memories": [{"kind": "betrayal", "yr": 1210, "s": 0, "params": {"other_id": "c_mem"}}],
		"life_ledger": [{"y": 1211, "sn": 1, "kind": "took_protege", "other_id": "c_led"}],
	})
	db.put("people", {"id": "c_past", "name": "PastDisc", "alive": true, "realm_index": 1, "sect_id": "s1"})
	db.put("people", {"id": "c_mem", "name": "MemDisc", "alive": true, "realm_index": 1, "sect_id": "s1"})
	db.put("people", {"id": "c_led", "name": "LedDisc", "alive": true, "realm_index": 1, "sect_id": "s1"})
	db.put("people", {"id": "c_feud", "name": "FeudDisc", "alive": true, "realm_index": 1, "sect_id": "s1"})
	db.put("people", {"id": "c_self", "name": "SelfPast", "alive": true, "realm_index": 1, "sect_id": "s1", "past_su_do": ["m1"]})
	db.put("people", {"id": "c_ok", "name": "CleanDisc", "alive": true, "realm_index": 1, "sect_id": "s1"})
	db.put("ties", {"id": "t_feud", "a": "m1", "b": "c_feud", "pin": {}, "soft": {}, "feud": {"m1": {"set": 4840}}})

	var m1: Dictionary = db.peek_record("people", "m1")
	var blocked: Dictionary = _NpcMilestones._blocked_protege_set(db, "m1", m1)
	assert_true(blocked.has("c_past"), "past_su_do blocks re-taking")
	assert_true(blocked.has("c_mem"), "betrayal memory blocks re-taking")
	assert_true(blocked.has("c_led"), "took_protege life_ledger blocks re-taking")
	assert_true(blocked.has("c_feud"), "active feud blocks taking protege")
	assert_false(blocked.has("c_ok"), "clean candidate not blocked")
	assert_true(_AgencyGuards.is_protege_candidate_blocked_by_self(db.peek_record("people", "c_self"), "m1"), "candidate past_su_do self-block")
	assert_false(_AgencyGuards.is_protege_candidate_blocked_by_self(db.peek_record("people", "c_ok"), "m1"), "clean candidate not self-blocked")
	assert_true(_NpcMilestones._is_spouse_or_sworn_pair(db, "m1", m1, "c_feud", db.peek_record("people", "c_feud")), "feud blocked by pair guard")
	assert_true(_NpcMilestones._is_spouse_or_sworn_pair(db, "m1", m1, "c_past", db.peek_record("people", "c_past")), "past_su_do blocked by pair guard")


func test_war_enemies_native_gdscript_parity() -> void:
	var db := WorldDB.new()
	db.put("world", {"id": SectPolitics.WARS, "wars": [{"a": "s1", "d": "s2"}]})
	db.put("sects", {"id": "s1", "status": "active", "wars": ["s3"], "relation": {"s4": "war", "s5": "ally"}})
	db.put("sects", {"id": "s2", "status": "active", "wars": [], "relation": {}})
	db.put("sects", {"id": "s3", "status": "active", "wars": [], "relation": {}})
	db.put("sects", {"id": "s4", "status": "active", "wars": [], "relation": {}})
	db.put("sects", {"id": "s6", "status": "disbanded", "wars": ["s1"], "relation": {"s2": "war"}})

	var prev_force: bool = WorldSimBackend.force_gdscript
	WorldSimBackend.force_gdscript = false
	var nat: Dictionary = _ColocResolver._collect_war_enemies_by_sect(db)
	WorldSimBackend.force_gdscript = true
	var gds: Dictionary = _ColocResolver._collect_war_enemies_by_sect(db)
	WorldSimBackend.force_gdscript = prev_force
	assert_eq(JSON.stringify(nat), JSON.stringify(gds), "native collect_war_enemies_by_sect matches GDScript")
	assert_true((nat["s1"] as Dictionary).has("s2") and (nat["s1"] as Dictionary).has("s3") and (nat["s1"] as Dictionary).has("s4"), "s1 wars complete")
	assert_false((nat["s1"] as Dictionary).has("s5"), "ally excluded")
	assert_false((nat["s1"] as Dictionary).has("s6"), "disbanded sect excluded")


func test_auction_empty_art_aff_and_cache_eviction_safety() -> void:
	var gd: GameData = GameData.load_from(GameData.DEFAULT_DIR)
	gd.setup(gd.registry)
	gd.freeze()
	var db := WorldDB.new()
	db.put("people", {"id": "p1", "name": "A", "alive": true, "realm_index": 0, "stage": 0})
	db.put("ratings", {"id": "p1", "base": 1500.0, "offset": 0.0, "realm": 0, "state": "rated"})
	var finalists: Array = _MarketAuctionsBidding.select_stage2a_finalists(
		gd, db, {"id": "a1", "holder_sect_id": "s1"}, {"id": "lot1", "reserve": 999999999, "kind": "artifact"},
		{"id": "i1", "kind": "artifact", "tier": 3, "slot": "weapon"}, null, null, []
	)
	assert_eq(finalists.size(), 0, "empty art_aff returns [] cleanly without native cold scan")

	_S8FastCache.evict_db_cache(-1)
	if WorldSimBackend.is_native_available():
		var core: RefCounted = WorldSimBackend.get_core()
		if core != null:
			core.call(&"evict_agency_cache", -1)
			core.call(&"evict_money_cache", -1)
			core.call(&"evict_s2_cache", -1)
	var rsvc := RatingService.new(gd, db)
	rsvc.clear_caches()
	assert_eq((rsvc.get("_top_buf_pids") as Array).size(), 0, "RatingService clear_caches clears _top_buf_pids")
	for i in range(2, 261):
		var rid := "p%d" % i
		db.put("people", {"id": rid, "name": rid, "alive": true, "realm_index": 0, "stage": 0})
		db.put("ratings", {"id": rid, "base": 1500.0 + float(i), "offset": 0.0, "realm": 0, "state": "stale" if i == 260 else "rated"})
	db.put("people", {"id": "p_dead", "name": "Dead", "alive": false, "realm_index": 0, "stage": 0})
	db.put("ratings", {"id": "p_dead", "base": 9999.0, "offset": 0.0, "realm": 0, "state": "rated"})
	var top1: Dictionary = rsvc.top50_living_pids(50)
	assert_true(top1.has("p260") and not top1.has("p_dead"), "top50_living_pids includes stale p260 and excludes dead")
	assert_eq(int(rsvc.get("_top_buf_table_count")), 261, "top buffer count recorded for cached table")
	# Simulate S11 pruning dead rating row: table shrinks 261 -> 260 without full rebuild
	db.remove("ratings", "p_dead")
	var top2: Dictionary = rsvc.top50_living_pids(50)
	assert_true(top2.has("p260") and not top2.has("p_dead"), "top50_living_pids stays valid after table shrink")
	assert_eq(int(rsvc.get("_top_buf_table_count")), 260, "top buffer count tracks shrunk table")
	assert_true(bool(rsvc.get("_top_buf_ready")) and not bool(rsvc.get("_top_buf_full_rebuild")), "no spurious full rebuild on table shrink")
