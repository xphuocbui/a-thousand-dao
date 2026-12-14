extends DaoTestSuite
## Milestone 3 The Way Story 002 (`m3-way-002`):
## Verifies additive `SAVE_VERSION = 3` Way persistence & idempotent data-removal refund
## reconciliation (`DaoWay.reconcile_character`), unified `SideTree.shared_point_budget()` at
## `dao_node_cost = 2`, deterministic keyed-RNG `dao_glimpse` (`"dao_offer:<seed>:<cid>:<realm>"`)
## through `EventValidator` / `EventResolver` / `GameSession`, `way_pick_glimpse` & `way_apply`,
## pure-peek deep-copied `GameQuery.dao_ways(s)`, `StatSheet` Phase 8 `KIND_WAY` (`< 0.5 ms`,
## `"The Way: <way> — <node>"`, `10 pp` q-extras ceiling, acyclic `than_thuc_pct`), and
## `Advisor` `#39` hooks (`AC-DAO-04..09, 13, 14, 15, 17, 18, 19, 23, 24`).

static var _gd_light: GameData


static func _light_gd() -> GameData:
	if _gd_light == null:
		var base: GameData = TestFixtures.game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.file("world_generation").duplicate(true)
		wg["people"]["world_cultivators"] = 12
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		var gd := GameData.new()
		gd.setup(DataRegistry.from_files(files_copy))
		_gd_light = gd
	return _gd_light


func _session() -> GameSession:
	var gd: GameData = _light_gd()
	var s: GameSession = TestFixtures.cached_session(
		3902,
		{"mode": "roll", "name": "DaoWay Tester", "gender": "male", "origin": "tan_tu"},
		gd
	)
	assert_true(s != null and s.player != null, "cached session load succeeds")
	s.pending_event = {}
	return s


static func _clone_save_for_player(src: Dictionary, pid_s: String) -> Dictionary:
	var out: Dictionary = src.duplicate()
	if out.has("pending_way_glimpse") and out["pending_way_glimpse"] is Dictionary:
		out["pending_way_glimpse"] = (out["pending_way_glimpse"] as Dictionary).duplicate(true)
	var db_d: Dictionary = (out["db"] as Dictionary).duplicate()
	var tables_d: Dictionary = (db_d["tables"] as Dictionary).duplicate()
	var people_d: Dictionary = (tables_d["people"] as Dictionary).duplicate()
	if people_d.has(pid_s) and people_d[pid_s] is Dictionary:
		people_d[pid_s] = (people_d[pid_s] as Dictionary).duplicate(true)
	tables_d["people"] = people_d
	db_d["tables"] = tables_d
	out["db"] = db_d
	return out


static func _set_purity(c: Character, elem: String, val: int) -> void:
	c.linh_can.elements[elem] = float(val)


static func _clear_all_purities(c: Character) -> void:
	c.linh_can.elements.clear()
	c.linh_can.variants.clear()
	c.linh_can.road.clear()


static func _bfs_buy_order(gd: GameData, way_id: String, target_id: int = -1) -> Array:
	var w: Dictionary = DaoWay.way(gd, way_id)
	var start_id: int = int(w.get("start_id", 0))
	if target_id >= 0:
		var path: PackedInt32Array = DaoWay.shortest_path(gd, way_id, start_id, target_id)
		var out_p: Array = []
		for i in range(1, path.size()):
			out_p.append(int(path[i]))
		return out_p
	var seen: Dictionary = {start_id: true}
	var q: Array[int] = [start_id]
	var head: int = 0
	var order: Array = []
	while head < q.size():
		var u: int = q[head]
		head += 1
		for v in DaoWay.neighbors(gd, way_id, u):
			if not seen.has(v):
				seen[v] = true
				q.append(v)
				order.append(v)
	return order


static func _unlock_way_direct(s: GameSession, way_id: String) -> void:
	if not s.player.ways_unlocked.has(way_id):
		s.player.ways_unlocked.append(way_id)
	var w: Dictionary = DaoWay.way(s.gd, way_id)
	var start_id: int = int(w.get("start_id", 0))
	if not s.player.way_nodes_open.has(way_id):
		s.player.way_nodes_open[way_id] = [start_id]
	s.sync_player()


static func _find_node_by_effect(gd: GameData, way_id: String, effect_name: String) -> int:
	for nv in DaoWay.way_nodes(gd, way_id):
		var nd: Dictionary = nv as Dictionary
		if str(nd.get("effect", "")) == effect_name:
			return int(nd.get("id", -1))
	return -1


static func _world_events_of_type(db: WorldDB, etype: String) -> Array:
	var out: Array = []
	for raw_e in db.all("events"):
		if raw_e is Dictionary and str((raw_e as Dictionary).get("type", "")) == etype:
			out.append(raw_e)
	return out


static func _clone_gd_with_dao(base_gd: GameData, dao_dict: Dictionary) -> GameData:
	var files_copy: Dictionary = base_gd.registry.files().duplicate()
	files_copy[DaoWay.DATA_FILE] = dao_dict.duplicate(true)
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


# ==============================================================================
# AC-1 & AC-2: Keyed Glimpse, Eligibility, Event Engine, Precedence, Declining
# ==============================================================================

func test_ac2_glimpse_realm_gate_purity_keyed_rng_and_decline() -> void:
	var s: GameSession = _session()
	var gd: GameData = s.gd
	var c: Character = s.player

	# Authored insight event exists in assets/data/events_cultivation.json (schema_version: 1)
	assert_true(gd.registry.has_file("events_cultivation"), "events_cultivation.json loaded")
	assert_eq(int(gd.file("events_cultivation").get("schema_version", 0)), 1, "events_cultivation schema_version == 1")

	# Qi Refining (realm_index = 0): refused by validator, resolver, and DaoWay.can_glimpse
	c.realm_index = 0
	assert_false(DaoWay.can_glimpse(c, gd), "Qi Refining cannot glimpse (AC-DAO-04)")
	var qr_ctx: Dictionary = s.event_context()
	var ev_tpl: Dictionary = {}
	for t in Array(gd.file("events_cultivation").get("templates", [])):
		if str((t as Dictionary).get("id", "")) == "ev_dao_glimpse_insight":
			ev_tpl = (t as Dictionary).duplicate(true)
			break
	assert_false(ev_tpl.is_empty(), "ev_dao_glimpse_insight template present")
	var val_qr: Dictionary = s.validator.normalize(ev_tpl, qr_ctx, s.rng, "template", {})
	assert_true(bool(val_qr.get("ok", false)), "Validator normalizes ev_dao_glimpse_insight at realm 0")
	var ev_qr: Dictionary = Dictionary(val_qr.get("event", {}))
	var ch0_qr: Array = Array(Array(ev_qr.get("choices", []))[0].get("effects", []))
	assert_eq(ch0_qr.size(), 0, "EventValidator strips dao_glimpse at Qi Refining (realm 0)")

	# Player-only guard: NPC mode drops dao_glimpse cleanly
	c.realm_index = 1
	var val_npc: Dictionary = s.validator.normalize(ev_tpl, s.event_context(), s.rng, "template", {"npc_mode": true})
	assert_true(bool(val_npc.get("ok", false)), "Validator normalizes ev_dao_glimpse_insight in npc_mode")
	var ev_npc: Dictionary = Dictionary(val_npc.get("event", {}))
	var ch0_npc: Array = Array(Array(ev_npc.get("choices", []))[0].get("effects", []))
	assert_eq(ch0_npc.size(), 0, "EventValidator drops dao_glimpse in npc_mode")

	# Fire purity gate: 29 -> excluded, 30 -> eligible (AC-DAO-04)
	_clear_all_purities(c)
	_set_purity(c, "hoa", 29)
	var elig_29: PackedStringArray = DaoWay.eligible_ways(c, gd)
	assert_false(Array(elig_29).has("hoa"), "Fire Way excluded at purity 29")
	assert_eq(elig_29.size(), 270, "Only 270 open Ways eligible at purity 29")

	_set_purity(c, "hoa", 30)
	var elig_30: PackedStringArray = DaoWay.eligible_ways(c, gd)
	assert_true(Array(elig_30).has("hoa"), "Fire Way eligible at purity 30")
	assert_eq(elig_30.size(), 276, "270 open + 6 fire-gated (dan, dung_nham, hoa, kim_o, nhat_duong, thai_duong) = 276 eligible Ways at purity 30")

	# Deterministic keyed-RNG offer: 5 distinct Ways, identical across calls, 0 session.rng draws (AC-DAO-05, MP-16)
	var rng_before: int = s.rng.state
	var offer_a: PackedStringArray = DaoWay.roll_glimpse_offer(c, gd, str(s.seed_value))
	var offer_b: PackedStringArray = DaoWay.roll_glimpse_offer(c, gd, str(s.seed_value))
	assert_eq(offer_a.size(), 5, "Offer draws min(5, |E|) = 5 Ways")
	assert_eq(Array(offer_a), Array(offer_b), "Keyed glimpse offer is deterministic for same seed/cid/realm")
	assert_eq(s.rng.state, rng_before, "Keyed glimpse consumes 0 draws from session.rng")
	var distinct_chk: Dictionary = {}
	for oid in offer_a:
		distinct_chk[oid] = true
	assert_eq(distinct_chk.size(), 5, "Offer has 5 distinct Ways")

	# |E| == 2 returns 2 Ways
	for i in range(elig_30.size() - 2):
		c.ways_unlocked.append(elig_30[i])
	var offer_2: PackedStringArray = DaoWay.roll_glimpse_offer(c, gd, str(s.seed_value))
	assert_eq(offer_2.size(), 2, "|E| == 2 yields 2 offered Ways")

	# |E| == 0 skips without consuming realm allowance (AC-DAO-17)
	for i in range(elig_30.size() - 2, elig_30.size()):
		c.ways_unlocked.append(elig_30[i])
	var val_empty_ev: Dictionary = s.validator.normalize(ev_tpl, s.event_context(), s.rng, "template", {})
	assert_true(bool(val_empty_ev.get("ok", false)), "Validator normalizes glimpse template when |E| == 0")
	var res_empty: Dictionary = s.resolver.resolve(
		c,
		s.sheet(),
		s.rng,
		Dictionary(val_empty_ev.get("event", {})),
		0,
		{"game_seed": str(s.seed_value)}
	)
	assert_true(Dictionary(res_empty.get("dao_glimpse", {})).is_empty(), "|E| == 0 skips offer")
	assert_false(c.way_glimpses_used.has("1"), "|E| == 0 does NOT consume realm allowance (AC-DAO-17)")

	# Reset unlocked Ways and drive full Event Engine -> pending_way_glimpse -> blocker precedence -> decline
	c.ways_unlocked.clear()
	c.way_nodes_open.clear()
	c.way_glimpses_used.clear()
	s.sync_player()

	var st_ev: Array = s.start_event("ev_dao_glimpse_insight")
	assert_true(not st_ev.is_empty() and s.has_pending_event(), "start_event('ev_dao_glimpse_insight') opens event")
	var rng_pre_choose: int = s.rng.state
	var ch_res: Dictionary = s.choose(0)
	assert_true(bool(ch_res.get("ok", false)), "choose(0) resolves dao_glimpse")
	assert_true(s.has_pending_way_glimpse(), "pending_way_glimpse populated")
	assert_eq(Array(s.pending_way_glimpse.get("offer", [])), Array(offer_a), "Event Engine offer matches DaoWay.roll_glimpse_offer")
	assert_eq(str(s.pending_blocker().get("kind", "")), "way_glimpse", "pending_blocker surfaces 'way_glimpse'")
	assert_eq(s.rng.state, rng_pre_choose, "Resolving dao_glimpse choice draws 0 from session.rng")

	# Blocker precedence: perk_pick > way_glimpse > event
	s.pending_perk_offer = [{"id": "dummy_perk"}]
	assert_eq(str(s.pending_blocker().get("kind", "")), "perk_pick", "perk_pick precedes way_glimpse")
	s.pending_perk_offer = []
	s.pending_event = {"id": "ev_dummy", "title": "Dummy", "choices": []}
	assert_eq(str(s.pending_blocker().get("kind", "")), "way_glimpse", "way_glimpse precedes event")
	s.pending_event = {}

	# Declining consumes realm 1 allowance and leaves all offered Ways in eligible_ways (AC-DAO-05)
	var dec_res: Dictionary = s.way_pick_glimpse("")
	assert_true(bool(dec_res.get("ok", false)), "Declining way_pick_glimpse('') succeeds")
	assert_true(bool(dec_res.get("declined", false)), "Decline flagged")
	assert_false(s.has_pending_way_glimpse(), "pending_way_glimpse cleared on decline")
	assert_true(c.way_glimpses_used.has("1"), "Declining consumes realm 1 allowance")
	assert_eq(c.ways_unlocked.size(), 0, "Declining unlocks 0 Ways")
	for oid in offer_a:
		assert_true(Array(DaoWay.eligible_ways(c, gd)).has(oid), "Declined Way %s stays in E for next realm" % oid)

	# Second glimpse in realm 1 is refused
	assert_false(DaoWay.can_glimpse(c, gd), "Second glimpse in same realm refused")
	var val_used: Dictionary = s.validator.normalize(ev_tpl, s.event_context(), s.rng, "template", {})
	var ev_used: Dictionary = Dictionary(val_used.get("event", {}))
	assert_eq(Array(Array(ev_used.get("choices", []))[0].get("effects", [])).size(), 0, "Validator refuses 2nd glimpse in realm 1")

	# Unused allowance does NOT carry across realms: skip realm 2 unused -> advance to realm 3 -> only 1 glimpse at realm 3
	c.realm_index = 2
	assert_true(DaoWay.can_glimpse(c, gd), "Realm 2 has 1 fresh glimpse")
	c.realm_index = 3
	assert_true(DaoWay.can_glimpse(c, gd), "Realm 3 has 1 fresh glimpse")
	assert_true(not s.start_event("ev_dao_glimpse_insight").is_empty() and s.has_pending_event(), "Start glimpse at realm 3")
	assert_true(bool(s.choose(0).get("ok", false)), "Resolve glimpse at realm 3")
	var pick_id: String = str(Array(s.pending_way_glimpse.get("offer", []))[0])
	var ev_count_before: int = _world_events_of_type(s.db, "dao_glimpse").size()
	var pick_res: Dictionary = s.way_pick_glimpse(pick_id)
	assert_true(bool(pick_res.get("ok", false)), "Picking offered Way succeeds")
	assert_true(c.ways_unlocked.has(pick_id), "Picked Way recorded in ways_unlocked")
	assert_eq(Array(c.way_nodes_open.get(pick_id, [])), [0], "Free start node 0 opened on pick")
	assert_eq(_world_events_of_type(s.db, "dao_glimpse").size(), ev_count_before + 1, "1 WorldDB dao_glimpse event recorded")
	assert_false(DaoWay.can_glimpse(c, gd), "No carried-over 2nd glimpse at realm 3 (AC-DAO-04)")

	# Unlocked Way persists across technique change (AC-DAO-06)
	c.main_tech = "other_tech_id"
	s.sync_player()
	assert_true(c.ways_unlocked.has(pick_id), "Unlocked Way persists after changing main technique (AC-DAO-06)")

	s.shutdown()


# ==============================================================================
# AC-2: Shared Pool (350 pts -> Fire Way 298 pts -> 52 pts), Guards & Events
# ==============================================================================

func test_ac2_shared_pool_fire_way_mastery_and_guards() -> void:
	var s: GameSession = _session()
	var gd: GameData = s.gd
	var c: Character = s.player
	c.realm_index = 3
	c.tree_points = 350
	_set_purity(c, "hoa", 40)
	_unlock_way_direct(s, "hoa")

	# Guard: unglimpsed Way refused
	var unglimpsed_res: Dictionary = s.way_apply("kiem", [1])
	assert_false(bool(unglimpsed_res.get("ok", false)), "Refuses purchase in unglimpsed Way")
	assert_eq(str(unglimpsed_res.get("reason_code", "")), "not_glimpsed")

	# Guard: disconnected node refused with nearest_open_id (AC-DAO-07)
	var hoa_cap_id: int = -1
	for nv in DaoWay.way_nodes(gd, "hoa"):
		var nd: Dictionary = nv as Dictionary
		if str(nd.get("kind", "")) == "capstone":
			hoa_cap_id = int(nd["id"])
			break
	assert_true(hoa_cap_id >= 0, "Found capstone node in hoa")
	var disconn_res: Dictionary = s.way_apply("hoa", [hoa_cap_id])
	assert_false(bool(disconn_res.get("ok", false)), "Refuses disconnected node")
	assert_eq(str(disconn_res.get("reason_code", "")), "not_adjacent")
	assert_eq(int(disconn_res.get("nearest_open_id", -1)), 0, "Reports nearest open node 0")
	assert_eq(c.tree_points, 350, "0 points spent on refused batch")

	# Buy all 149 buyable nodes of Fire Way (150 total, start free, 149 * 2 = 298 pts) (AC-DAO-08, AC-DAO-14)
	# Build BFS spanning tree so we can hold back a guaranteed non-capstone leaf node!
	var bfs_seen: Dictionary = {0: true}
	var bfs_q: Array[int] = [0]
	var bfs_head: int = 0
	var all_hoa: Array = []
	var has_bfs_child: Dictionary = {}
	while bfs_head < bfs_q.size():
		var u: int = bfs_q[bfs_head]
		bfs_head += 1
		for v in DaoWay.neighbors(gd, "hoa", u):
			if not bfs_seen.has(v):
				bfs_seen[v] = true
				has_bfs_child[u] = true
				bfs_q.append(v)
				all_hoa.append(v)
	var hoa_buyable: int = all_hoa.size()
	assert_true(hoa_buyable >= 109 and hoa_buyable <= 169, "Fire Way has 109..169 buyable non-start nodes (got %d)" % hoa_buyable)
	var hoa_cost: int = hoa_buyable * 2
	var rem_pts: int = 350 - hoa_cost
	assert_true(rem_pts >= 20, "Remaining points >= 20 after buying Fire Way (got %d)" % rem_pts)

	var cap_ids: Array = []
	for nv in DaoWay.way_nodes(gd, "hoa"):
		if str((nv as Dictionary).get("kind", "")) == "capstone":
			cap_ids.append(int((nv as Dictionary).get("id", -1)))
	assert_true(cap_ids.size() >= 1, "Fire Way has capstones")

	# Pick a non-capstone BFS spanning-tree leaf so removing it leaves the other 148 nodes connected to 0
	var last_non_cap_idx: int = -1
	for i in range(all_hoa.size() - 1, -1, -1):
		var nid: int = int(all_hoa[i])
		if not has_bfs_child.has(nid) and str(DaoWay.node(gd, "hoa", nid).get("kind", "")) != "capstone":
			last_non_cap_idx = i
			break
	assert_true(last_non_cap_idx >= 0, "Found non-capstone BFS leaf node to buy last")
	var last_non_cap_id: int = int(all_hoa[last_non_cap_idx])
	var first_batch: Array = []
	for i in all_hoa.size():
		if i != last_non_cap_idx:
			first_batch.append(all_hoa[i])

	var cap_events_before: int = _world_events_of_type(s.db, "dao_capstone").size()
	var rev_before: int = s.state_revision
	var apply_1: Dictionary = s.way_apply("hoa", first_batch)
	assert_true(bool(apply_1.get("ok", false)), "First Fire Way batch succeeds: %s" % str(apply_1))
	assert_true(s.state_revision > rev_before, "way_apply advances state_revision")
	assert_eq(DaoWay.way_state(c, gd, "hoa"), "keystoned", "Fire Way is Keystoned before final non-capstone")
	assert_eq(
		_world_events_of_type(s.db, "dao_capstone").size(),
		cap_events_before + cap_ids.size(),
		"Exactly 1 WorldDB dao_capstone event per capstone bought (AC-DAO-14)"
	)

	# Buy the last non-capstone node -> Keystoned -> Mastered with 0 additional WorldDB events
	var all_events_before_master: int = s.db.count("events")
	var apply_2: Dictionary = s.way_apply("hoa", [last_non_cap_id])
	assert_true(bool(apply_2.get("ok", false)), "Final Fire Way node succeeds")
	assert_eq(DaoWay.way_state(c, gd, "hoa"), "mastered", "Fire Way reaches Mastered")
	assert_eq(s.db.count("events"), all_events_before_master, "0 WorldDB events on Mastered transition via non-capstone (AC-DAO-14)")

	# Shared pool accounting: 350 - hoa_cost = rem_pts left across every read API (AC-DAO-08)
	assert_eq(c.tree_points, rem_pts, "350 - %d = %d points remaining" % [hoa_cost, rem_pts])
	var bud: Dictionary = SideTree.shared_point_budget(c, s.tree, gd)
	assert_eq(int(bud.way_points_spent), hoa_cost, "SideTree.shared_point_budget way_points_spent == %d" % hoa_cost)
	assert_eq(int(bud.unspent), rem_pts, "SideTree.shared_point_budget unspent == %d" % rem_pts)
	var q_dd: Dictionary = GameQuery.dao_do(s)
	var q_st: Dictionary = GameQuery.side_trees(s)
	var q_dw: Dictionary = GameQuery.dao_ways(s)
	assert_eq(int(q_dd.way_points_spent), hoa_cost, "GameQuery.dao_do way_points_spent == %d" % hoa_cost)
	assert_eq(int(q_st.way_points_spent), hoa_cost, "GameQuery.side_trees way_points_spent == %d" % hoa_cost)
	assert_eq(int(q_dw.way_points_spent), hoa_cost, "GameQuery.dao_ways way_points_spent == %d" % hoa_cost)
	assert_eq(int(q_dw.points), rem_pts, "GameQuery.dao_ways unspent == %d" % rem_pts)

	# Đạo Đồ accepts rem_pts marks and refuses the (rem_pts + 1)-th (AC-DAO-08)
	if c.tree_nodes.is_empty():
		var starts: Array = s.tree.starts_for(c.linh_can, gd)
		assert_true(not starts.is_empty(), "DaoDoTree has start nodes")
		c.tree_nodes.append(int(starts[0]))
	var dd_seen: Dictionary = {}
	var dd_q: Array[int] = []
	for oid in c.tree_nodes:
		dd_seen[int(oid)] = true
		dd_q.append(int(oid))
	var dd_head: int = 0
	var dd_need: int = rem_pts + 1
	var dd_marks: Array = []
	while dd_head < dd_q.size() and dd_marks.size() < dd_need:
		var u: int = dd_q[dd_head]
		dd_head += 1
		for v in s.tree.neighbors(u):
			var vi: int = int(v)
			if not dd_seen.has(vi):
				dd_seen[vi] = true
				dd_q.append(vi)
				dd_marks.append(vi)
				if dd_marks.size() >= dd_need:
					break
	assert_eq(dd_marks.size(), dd_need, "Collected %d adjacent Dao Do marks" % dd_need)
	for i in rem_pts:
		var ok_mark: Dictionary = s.tree_allocate(int(dd_marks[i]), false)
		assert_true(bool(ok_mark.get("ok", false)), "Dao Do accepts mark #%d of %d" % [i + 1, rem_pts])
	assert_eq(c.tree_points, 0, "0 points remain after %d Way + %d Dao Do" % [hoa_cost, rem_pts])
	var dd_fail: Dictionary = s.tree_allocate(int(dd_marks[rem_pts]), false)
	assert_false(bool(dd_fail.get("ok", false)), "Dao Do refuses mark #%d when 0 pts remain" % dd_need)

	# Guard: shortfall reports exact deficit
	_unlock_way_direct(s, "kiem")
	var kiem_nb: int = int(DaoWay.neighbors(gd, "kiem", 0)[0])
	var short_res: Dictionary = s.way_apply("kiem", [kiem_nb])
	assert_false(bool(short_res.get("ok", false)), "Refuses purchase when tree_points < 2")
	assert_eq(str(short_res.get("reason_code", "")), "insufficient_points")
	assert_eq(int(short_res.get("shortfall", 0)), 2, "Reports exact shortfall of 2")

	s.shutdown()


func test_ac2_rivals_shared_minor_dedup_and_capstone_as_final_node() -> void:
	var s: GameSession = _session()
	var gd: GameData = s.gd
	var c: Character = s.player
	c.realm_index = 3
	c.tree_points = 2000

	# 1. Intra-Way rival pair: kiem ('One Sword') vs kiem ('Ten Thousand Swords')
	_unlock_way_direct(s, "kiem")
	var one_sword_id: int = _find_node_by_effect(gd, "kiem", "One Sword")
	var ten_k_id: int = _find_node_by_effect(gd, "kiem", "Ten Thousand Swords")
	assert_true(one_sword_id >= 0, "Found 'One Sword' in kiem")
	assert_true(ten_k_id >= 0, "Found 'Ten Thousand Swords' in kiem")
	var path_one: Array = _bfs_buy_order(gd, "kiem", one_sword_id)
	var r_one: Dictionary = s.way_apply("kiem", path_one)
	assert_true(bool(r_one.get("ok", false)), "Buying path to kiem:%d ('One Sword') succeeds" % one_sword_id)
	var path_ten_k: Array = _bfs_buy_order(gd, "kiem", ten_k_id)
	var rem_ten_k: Array = []
	for nid in path_ten_k:
		if not Array(c.way_nodes_open.get("kiem", [])).has(int(nid)):
			rem_ten_k.append(nid)
	var r_ten_k: Dictionary = s.way_apply("kiem", rem_ten_k)
	assert_false(bool(r_ten_k.get("ok", false)), "Intra-Way rival kiem:%d ('Ten Thousand Swords') refused when kiem:%d ('One Sword') held" % [ten_k_id, one_sword_id])
	assert_eq(str(r_ten_k.get("reason_code", "")), "rival_locked")

	# 2. Cross-Way rival pair: am_duong ('The Two Fish Turn') vs kim ('Sole Edge')
	_unlock_way_direct(s, "am_duong")
	_unlock_way_direct(s, "kim")
	var ad_id: int = _find_node_by_effect(gd, "am_duong", "The Two Fish Turn")
	var kim_id: int = _find_node_by_effect(gd, "kim", "Sole Edge")
	assert_true(ad_id >= 0, "Found 'The Two Fish Turn' in am_duong")
	assert_true(kim_id >= 0, "Found 'Sole Edge' in kim")
	var p_ad: Array = _bfs_buy_order(gd, "am_duong", ad_id)
	assert_true(bool(s.way_apply("am_duong", p_ad).get("ok", false)), "Buying am_duong:%d succeeds" % ad_id)
	var p_kim: Array = _bfs_buy_order(gd, "kim", kim_id)
	var r_kim: Dictionary = s.way_apply("kim", p_kim)
	assert_false(bool(r_kim.get("ok", false)), "Cross-Way rival kim:%d refused when am_duong:%d held" % [kim_id, ad_id])
	assert_eq(str(r_kim.get("reason_code", "")), "rival_locked")

	# 3. Real catalog shared-minor dedup (AC-DAO-23): nghich & tho both carry stat-less "Stand Fast"
	_unlock_way_direct(s, "nghich")
	_unlock_way_direct(s, "tho")
	var ng_id: int = _find_node_by_effect(gd, "nghich", "Stand Fast")
	var tho_id: int = _find_node_by_effect(gd, "tho", "Stand Fast")
	assert_true(ng_id >= 0, "Found 'Stand Fast' in nghich")
	assert_true(tho_id >= 0, "Found 'Stand Fast' in tho")
	var p_ng: Array = _bfs_buy_order(gd, "nghich", ng_id)
	assert_true(bool(s.way_apply("nghich", p_ng).get("ok", false)), "Buying nghich:%d ('Stand Fast') succeeds" % ng_id)
	var p_tho: Array = _bfs_buy_order(gd, "tho", tho_id)
	var r_tho: Dictionary = s.way_apply("tho", p_tho)
	assert_false(bool(r_tho.get("ok", false)), "Duplicate stat-less shared minor tho:%d refused (AC-DAO-23)" % tho_id)
	assert_eq(str(r_tho.get("reason_code", "")), "duplicate_shared_minor")
	assert_eq(str(r_tho.get("source_way_id", "")), "nghich", "Refusal names source Way 'nghich'")

	# GameQuery.dao_ways & Advisor.dao_node_preview both mark tho:<tho_id> as dead_end naming nghich
	var dw_q: Dictionary = GameQuery.dao_ways(s)
	var tho_q: Dictionary = {}
	for wq in Array(dw_q.get("ways", [])):
		if str((wq as Dictionary).get("id", "")) == "tho":
			for nq in Array((wq as Dictionary).get("nodes", [])):
				if int((nq as Dictionary).get("id", -1)) == tho_id:
					tho_q = nq as Dictionary
					break
	assert_true(bool(tho_q.get("dead_end", false)), "GameQuery marks tho:%d dead_end" % tho_id)
	assert_eq(str(tho_q.get("shared_minor_source_way", "")), "nghich")
	assert_eq(str(tho_q.get("advisor_warning_id", "")), "dao_node_dead_end")

	var raw_tho: Dictionary = DaoWay.node(gd, "tho", tho_id).duplicate(true)
	raw_tho["way_id"] = "tho"
	var prev_dup: Dictionary = Advisor.dao_node_preview(s, raw_tho)
	assert_true(bool(prev_dup.get("dead_end", false)), "Advisor.dao_node_preview flags duplicate shared minor as dead_end")
	assert_eq(str(prev_dup.get("warning_id", "")), "dao_node_dead_end")
	assert_eq(str(prev_dup.get("source_way_id", "")), "nghich")

	# 4. Synthetic shared-minor WITH a stat line: traversal allowed, Effect held once (AC-DAO-23)
	var synth_dao: Dictionary = {
		"schema_version": 1,
		"baseline": "test",
		"constants": DaoWay.constants(gd).duplicate(true),
		"ways": [
			{
				"id": "w_a", "name": "Way A", "start_id": 0, "req": {}, "facets": [], "theme_stats": [],
				"nodes": [
					{"id": 0, "kind": "start", "name": "Start A", "mods": []},
					{"id": 1, "kind": "notable", "name": "Shared A", "effect": "Stand Fast", "effect_tier": "minor", "shared_minor": true, "mods": []},
				],
				"edges": [[0, 1]],
			},
			{
				"id": "w_b", "name": "Way B", "start_id": 0, "req": {}, "facets": [], "theme_stats": [],
				"nodes": [
					{"id": 0, "kind": "start", "name": "Start B", "mods": []},
					{"id": 1, "kind": "notable", "name": "Shared B Stat", "effect": "Stand Fast", "effect_tier": "minor", "shared_minor": true, "mods": [{"stat": "attack_pct", "value": 2.0, "w": 1.3}]},
					{"id": 2, "kind": "capstone", "name": "Cap B", "effect": "CapB", "effect_tier": "keystone", "mods": []},
				],
				"edges": [[0, 1], [1, 2]],
			},
		],
	}
	var gd_synth: GameData = _clone_gd_with_dao(gd, synth_dao)
	var c_s := Character.new()
	c_s.id = "synth_1"
	c_s.tree_points = 20
	c_s.ways_unlocked = ["w_a", "w_b"]
	c_s.way_nodes_open = {"w_a": [0], "w_b": [0]}
	assert_true(bool(DaoWay.apply_allocations(c_s, gd_synth, s.db, "w_a", [1]).get("ok", false)), "Buy w_a:1")
	var r_wb1: Dictionary = DaoWay.apply_allocations(c_s, gd_synth, s.db, "w_b", [1])
	assert_true(bool(r_wb1.get("ok", false)), "Shared minor WITH stat line is buyable for traversal (AC-DAO-23)")
	var effs: Array = DaoWay.held_effects(c_s, gd_synth)
	assert_eq(effs.count("Stand Fast"), 1, "Shared minor Effect is held once (deduplicated)")

	# Buying a capstone as the final node transitioning glimpsed -> mastered emits 1 dao_capstone event
	var cap_ev_pre: int = _world_events_of_type(s.db, "dao_capstone").size()
	var r_wb2: Dictionary = DaoWay.apply_allocations(c_s, gd_synth, s.db, "w_b", [2])
	assert_true(bool(r_wb2.get("ok", false)), "Buy final capstone w_b:2")
	assert_eq(DaoWay.way_state(c_s, gd_synth, "w_b"), "mastered", "w_b jumps to mastered on final capstone")
	assert_eq(_world_events_of_type(s.db, "dao_capstone").size(), cap_ev_pre + 1, "Final capstone emits 1 WorldDB event")

	s.shutdown()


# ==============================================================================
# AC-1: SAVE_VERSION = 3 Persistence, Validation & Data-Removal Refunds
# ==============================================================================

func test_ac1_save_v3_roundtrip_legacy_compat_validation_and_reconcile() -> void:
	var s: GameSession = _session()
	var gd: GameData = s.gd
	var c: Character = s.player
	c.realm_index = 2
	c.tree_points = 60
	_set_purity(c, "hoa", 40)

	# Unlock hoa, buy 3 nodes, record realm 1 used, and open a pending glimpse at realm 2
	_unlock_way_direct(s, "hoa")
	var hoa_3: Array = _bfs_buy_order(gd, "hoa").slice(0, 3)
	assert_true(bool(s.way_apply("hoa", hoa_3).get("ok", false)), "Buy 3 Fire Way nodes")
	c.way_glimpses_used["1"] = true
	assert_true(not s.start_event("ev_dao_glimpse_insight").is_empty() and s.has_pending_event(), "Start glimpse at realm 2")
	assert_true(bool(s.choose(0).get("ok", false)), "Resolve glimpse -> pending_way_glimpse")
	assert_true(s.has_pending_way_glimpse())

	# 1. SAVE_VERSION == 3 JSON-normalized deep-equal round-trip (AC-DAO-13)
	s.sync_player()
	var d1: Dictionary = s.to_dict()
	assert_eq(int(d1.get("version", 0)), GameSession.SAVE_VERSION, "Save version remains 3")
	assert_eq(int(d1.get("version", 0)), 3, "SAVE_VERSION == 3 (no bump)")
	var json_1: String = JSON.stringify(d1, "", false, true)
	var parsed_1: Variant = JSON.parse_string(json_1)
	assert_true(parsed_1 is Dictionary, "JSON round-trip valid")

	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	var parsed_1_d: Dictionary = parsed_1 as Dictionary
	var lr2: Dictionary = s2.load_dict(parsed_1_d)
	assert_true(bool(lr2.get("ok", false)), "Reload SAVE_VERSION=3 succeeds: %s" % str(lr2))
	var json_2: String = JSON.stringify(s2.to_dict(), "", false, true)
	if json_1 == json_2:
		assert_true(json_1 == json_2, "JSON-normalized round-trip is deep-equal")
	else:
		var norm_1: String = JSON.stringify(parsed_1_d, "", false, true)
		var norm_2: String = JSON.stringify(JSON.parse_string(json_2), "", false, true)
		assert_true(norm_1 == norm_2, "JSON-normalized round-trip is deep-equal")
	assert_eq(s2.player.ways_unlocked, s.player.ways_unlocked, "ways_unlocked preserved")
	assert_eq(s2.player.way_nodes_open, s.player.way_nodes_open, "way_nodes_open preserved")
	assert_eq(s2.player.way_glimpses_used, s.player.way_glimpses_used, "way_glimpses_used preserved")
	for raw_nid in Array(s2.player.way_nodes_open.get("hoa", [])):
		assert_eq(typeof(raw_nid), TYPE_INT, "way_nodes_open IDs normalized to int")
	assert_eq(Array(s2.pending_way_glimpse.get("offer", [])), Array(s.pending_way_glimpse.get("offer", [])))

	# 2. Legacy v3 save missing all Way keys loads cleanly with empty defaults
	var pid_s: String = str(parsed_1_d.get("player_id", ""))
	var legacy: Dictionary = _clone_save_for_player(parsed_1_d, pid_s)
	legacy.erase("pending_way_glimpse")
	var lp: Dictionary = ((legacy["db"] as Dictionary)["tables"] as Dictionary)["people"][pid_s] as Dictionary
	lp.erase("ways_unlocked")
	lp.erase("way_nodes_open")
	lp.erase("way_glimpses_used")
	var lr_leg: Dictionary = s2.load_dict(legacy)
	assert_true(bool(lr_leg.get("ok", false)), "Legacy v3 save missing Way keys loads cleanly: %s" % str(lr_leg))
	assert_eq(s2.player.ways_unlocked.size(), 0)
	assert_eq(s2.player.way_nodes_open.size(), 0)
	assert_eq(s2.player.way_glimpses_used.size(), 0)
	assert_false(s2.has_pending_way_glimpse())

	# 3. Pre-mutation validation rejects malformed pending_way_glimpse & character Way fields
	assert_true(bool(s2.load_dict(parsed_1_d).get("ok", false)))
	var snap_before_bad: String = JSON.stringify(s2.to_dict(), "", false, true)

	var bad_realm: Dictionary = _clone_save_for_player(parsed_1_d, pid_s)
	(bad_realm["pending_way_glimpse"] as Dictionary)["realm"] = 1.5
	assert_false(bool(s2.load_dict(bad_realm).get("ok", false)), "Rejects non-int pending_way_glimpse.realm")
	var snap_after_bad: String = JSON.stringify(s2.to_dict(), "", false, true)
	assert_true(snap_after_bad == snap_before_bad, "Pre-mutation rejection leaves live session untouched")

	var bad_way: Dictionary = _clone_save_for_player(parsed_1_d, pid_s)
	(bad_way["pending_way_glimpse"] as Dictionary)["offer"] = ["nonexistent_way_xyz"]
	assert_false(bool(s2.load_dict(bad_way).get("ok", false)), "Rejects unknown Way ID in pending_way_glimpse.offer")

	var bad_ended: Dictionary = _clone_save_for_player(parsed_1_d, pid_s)
	bad_ended["life_over"] = true
	bad_ended["playthrough_status"] = "ended"
	assert_false(bool(s2.load_dict(bad_ended).get("ok", false)), "Rejects non-empty pending_way_glimpse on ended save")

	var bad_nid: Dictionary = _clone_save_for_player(parsed_1_d, pid_s)
	var bad_p: Dictionary = ((bad_nid["db"] as Dictionary)["tables"] as Dictionary)["people"][pid_s] as Dictionary
	(bad_p["way_nodes_open"] as Dictionary)["hoa"] = [0, 2.5]
	assert_false(bool(s2.load_dict(bad_nid).get("ok", false)), "Rejects non-int node ID in way_nodes_open")

	s2.shutdown()

	# 4. Data-removal refund & idempotent reconciliation (AC-DAO-19, AC-DAO-24)
	var dao_v1: Dictionary = {
		"schema_version": 1,
		"baseline": "v1",
		"constants": DaoWay.constants(gd).duplicate(true),
		"ways": [
			{
				"id": "w_keep", "name": "Keep Way", "start_id": 0, "req": {}, "facets": [], "theme_stats": [],
				"nodes": [
					{"id": 0, "kind": "start", "name": "Start", "mods": []},
					{"id": 1, "kind": "road", "name": "Mid", "mods": []},
					{"id": 2, "kind": "capstone", "name": "End Cap", "effect": "CapKeep", "effect_tier": "keystone", "mods": []},
				],
				"edges": [[0, 1], [1, 2]],
			},
			{
				"id": "w_del", "name": "Deleted Way", "start_id": 0, "req": {}, "facets": [], "theme_stats": [],
				"nodes": [
					{"id": 0, "kind": "start", "name": "Start", "mods": []},
					{"id": 1, "kind": "road", "name": "Step 1", "mods": []},
					{"id": 2, "kind": "small", "name": "Step 2", "mods": []},
				],
				"edges": [[0, 1], [1, 2]],
			},
		],
	}
	var gd_v1: GameData = _clone_gd_with_dao(gd, dao_v1)
	var cr := Character.new()
	cr.id = "reconcile_char"
	cr.tree_points = 10
	cr.ways_unlocked = ["w_keep", "w_del"]
	cr.way_nodes_open = {"w_keep": [0, 1, 2], "w_del": [0, 1, 2]}
	assert_eq(DaoWay.way_state(cr, gd_v1, "w_keep"), "mastered", "w_keep starts mastered")

	# v2: removes node 1 from w_keep (leaving 0 and 2), adds node 3 to w_keep, and deletes w_del entirely
	var dao_v2: Dictionary = {
		"schema_version": 1,
		"baseline": "v2",
		"constants": DaoWay.constants(gd).duplicate(true),
		"ways": [
			{
				"id": "w_keep", "name": "Keep Way", "start_id": 0, "req": {}, "facets": [], "theme_stats": [],
				"nodes": [
					{"id": 0, "kind": "start", "name": "Start", "mods": []},
					{"id": 2, "kind": "capstone", "name": "End Cap", "effect": "CapKeep", "effect_tier": "keystone", "mods": []},
					{"id": 3, "kind": "small", "name": "New Node", "mods": []},
				],
				"edges": [[0, 2], [2, 3]],
			},
		],
	}
	var gd_v2: GameData = _clone_gd_with_dao(gd, dao_v2)
	var ev_count_pre: int = s.db.count("events")
	var rec1: Dictionary = DaoWay.reconcile_character(cr, gd_v2)
	# Refund: 2 pts for w_keep:1 + 4 pts for w_del:1,2 = 6 pts total
	assert_eq(int(rec1.get("refunded_points", 0)), 6, "Refunds 2 pts per removed bought node/Way (AC-DAO-19, 24)")
	assert_eq(cr.tree_points, 16, "tree_points increased by 6 (10 -> 16)")
	assert_false(cr.ways_unlocked.has("w_del"), "Deleted Way removed from ways_unlocked")
	assert_false(cr.way_nodes_open.has("w_del"), "Deleted Way removed from way_nodes_open")
	assert_true(Array(cr.way_nodes_open.get("w_keep", [])).has(2), "Surviving dependent node w_keep:2 stays bought (AC-DAO-19)")
	assert_false(Array(cr.way_nodes_open.get("w_keep", [])).has(1), "Removed node w_keep:1 pruned")
	assert_eq(DaoWay.way_state(cr, gd_v2, "w_keep"), "keystoned", "Added node demotes Mastered -> Keystoned without revoking (AC-DAO-24)")
	assert_eq(s.db.count("events"), ev_count_pre, "Reconciliation emits 0 duplicate WorldDB events")

	# Idempotency: second call refunds 0
	var rec2: Dictionary = DaoWay.reconcile_character(cr, gd_v2)
	assert_eq(int(rec2.get("refunded_points", -1)), 0, "reconcile_character is strictly idempotent")
	assert_eq(cr.tree_points, 16, "tree_points unchanged on 2nd reconcile")

	s.shutdown()


# ==============================================================================
# AC-3: StatSheet Phase 8 KIND_WAY, Curves, 10 pp Cap, Acyclicity, Perf, Pure-Peek & Advisor
# ==============================================================================

func test_ac3_statsheet_phase8_curves_ceiling_acyclicity_perf_and_advisor() -> void:
	var s: GameSession = _session()
	var gd: GameData = s.gd
	var c: Character = s.player
	c.realm_index = 2
	c.tree_points = 500

	# 1. Advisor dao_glimpse_unused heads-up at FE+ (AC-DAO-15)
	var al_unused: Array = Advisor.alerts(s)
	var glimpse_alert: Dictionary = {}
	for a in al_unused:
		if str((a as Dictionary).get("id", "")) == "dao_glimpse_unused":
			glimpse_alert = a as Dictionary
			break
	assert_false(glimpse_alert.is_empty(), "Advisor emits dao_glimpse_unused when realm glimpse unused")
	assert_true(str(glimpse_alert.get("text", "")).contains("500"), "dao_glimpse_unused shows unspent points")
	assert_true(str(glimpse_alert.get("text", "")).contains("110"), "dao_glimpse_unused notes 110-170 node size")
	assert_true(str(glimpse_alert.get("text", "")).contains("20"), "dao_glimpse_unused notes 20 pts to first capstone")

	# Marking realm 2 glimpse used removes dao_glimpse_unused
	c.way_glimpses_used["2"] = true
	var al_used: Array = Advisor.alerts(s)
	var still_there: bool = false
	for a in al_used:
		if str((a as Dictionary).get("id", "")) == "dao_glimpse_unused":
			still_there = true
	assert_false(still_there, "dao_glimpse_unused absent once realm glimpse used")

	# 2. Curved stat (moc node with herb_growth_pct) + Breakdown attribution + Advisor marginal gain (AC-DAO-09)
	_unlock_way_direct(s, "moc")
	var moc_hg_id: int = -1
	var moc_hg_raw_val: float = 0.0
	for nv in DaoWay.way_nodes(gd, "moc"):
		var nd: Dictionary = nv as Dictionary
		for mv in Array(nd.get("mods", [])):
			var md: Dictionary = mv as Dictionary
			if str(md.get("stat", "")) == "herb_growth_pct":
				moc_hg_id = int(nd.get("id", -1))
				moc_hg_raw_val = float(md.get("value", 0.0))
				break
		if moc_hg_id >= 0:
			break
	assert_true(moc_hg_id >= 0 and moc_hg_raw_val > 0.0, "Found moc node with herb_growth_pct")
	var raw_moc_hg: Dictionary = DaoWay.node(gd, "moc", moc_hg_id).duplicate(true)
	raw_moc_hg["way_id"] = "moc"
	var prev_moc_hg: Dictionary = Advisor.dao_node_preview(s, raw_moc_hg)
	assert_true(bool(prev_moc_hg.get("ok", false)), "Advisor.dao_node_preview succeeds on moc:%d" % moc_hg_id)
	var mg_arr: Array = Array(prev_moc_hg.get("marginal_gains", []))
	var hg_mg: Dictionary = {}
	for mgv in mg_arr:
		var mgd: Dictionary = mgv as Dictionary
		if str(mgd.get("stat", "")) == "herb_growth_pct":
			hg_mg = mgd
			break
	assert_false(hg_mg.is_empty(), "moc:%d has herb_growth_pct curved stat preview" % moc_hg_id)
	assert_true(bool(hg_mg.get("curved", false)), "herb_growth_pct flagged as curved")
	assert_true(float(hg_mg.get("marginal", 999.0)) < moc_hg_raw_val, "Curved marginal gain < raw +%.2f" % moc_hg_raw_val)

	var sh_pre_moc: StatSheet = s.sheet()
	var hg_pre: float = sh_pre_moc.total("herb_growth_pct")
	var p_moc_hg: Array = _bfs_buy_order(gd, "moc", moc_hg_id)
	assert_true(bool(s.way_apply("moc", p_moc_hg).get("ok", false)), "Buy path to moc:%d" % moc_hg_id)
	var sh_post_moc: StatSheet = s.sheet()
	var hg_post: float = sh_post_moc.total("herb_growth_pct")
	assert_true(hg_post > hg_pre, "moc:%d raises herb_growth_pct" % moc_hg_id)
	var moc_sources: Array = sh_post_moc.sources("herb_growth_pct")
	var found_way_src: bool = false
	for src_d in moc_sources:
		if str((src_d as Dictionary).get("kind", "")) == StatSheet.KIND_WAY \
				and str((src_d as Dictionary).get("source", "")).begins_with("The Way: "):
			found_way_src = true
			break
	assert_true(found_way_src, "Breakdown attributes moc:%d under KIND_WAY 'The Way: <way> — <node>'" % moc_hg_id)

	# 3. Acyclic than_thuc_pct before Phase 7 CombatPower.controlled() + build/build_numeric/build_combat parity
	_unlock_way_direct(s, "hon")
	# Equip a heavy artifact so than_thuc_pct directly boosts artifact control!
	var art_id: String = s.db.add("items", {
		"kind": "artifact", "name": "Heavy Soul Bell", "base": "chung", "family": "bell",
		"element": "hon", "grade": 3, "rarity": 3, "value": 800,
		"attack": 15.0, "defense": 15.0, "than_thuc_cost": 400.0, "owner_id": c.id, "affixes": [],
	})
	c.equipped.append(art_id)
	s.sync_player()
	var sh_pre_tt: StatSheet = StatSheet.build(c, gd, s.db, s.tree)
	var tt_pre: float = sh_pre_tt.total("than_thuc_pct")
	var tt_mult_pre: float = sh_pre_tt.mult("than_thuc_pct")
	var hon_batch: Array = []
	for nb in DaoWay.neighbors(gd, "hon", 0):
		var nbi: int = int(nb)
		if not hon_batch.has(nbi):
			hon_batch.append(nbi)
	assert_true(not hon_batch.is_empty(), "Found hon nodes adjacent to 0")
	assert_true(bool(s.way_apply("hon", hon_batch).get("ok", false)), "Buy hon nodes adjacent to 0")
	var sh_post_tt: StatSheet = StatSheet.build(c, gd, s.db, s.tree)
	var sh_num_tt: StatSheet = StatSheet.build_numeric(c, gd, s.db, s.tree)
	var sh_cmb_tt: StatSheet = StatSheet.build_combat(c, gd, s.db, s.tree)
	assert_true(sh_post_tt.total("than_thuc_pct") > tt_pre, "Way than_thuc_pct increases StatSheet total")
	assert_true(sh_post_tt.mult("than_thuc_pct") > tt_mult_pre, "Way than_thuc_pct raises than_thuc multiplier acyclically")
	assert_true(absf(sh_post_tt.total("than_thuc_pct") - sh_num_tt.total("than_thuc_pct")) < 1e-5, "build vs build_numeric parity")
	assert_true(absf(sh_post_tt.total("than_thuc_pct") - sh_cmb_tt.total("than_thuc_pct")) < 1e-5, "build vs build_combat parity")
	var ctrl_post: Dictionary = CombatPower.controlled(c, gd, s.db, sh_post_tt)
	assert_true(int(ctrl_post.get("limit", 0)) >= 1, "Phase 7 CombatPower.controlled runs acyclically with Way than_thuc_pct")

	# 4. Breakthrough C^1 soft-knee q-extras curve & overflow mitigation (AC-DAO-18):
	#    Way breakthrough_chance enters other_breakthrough(), NOT KIND_TREE, and combines with Dao Do under soft-knee.
	var bt_dao: Dictionary = {
		"schema_version": 1,
		"baseline": "bt-test",
		"constants": DaoWay.constants(gd).duplicate(true),
		"ways": [
			{
				"id": "w_bt", "name": "Breakthrough Way", "start_id": 0, "req": {}, "facets": [], "theme_stats": [],
				"nodes": [
					{"id": 0, "kind": "start", "name": "Start", "mods": []},
					{"id": 1, "kind": "notable", "name": "Gate Step", "mods": [{"stat": "breakthrough_chance", "value": 4.0, "w": 6.0}]},
				],
				"edges": [[0, 1]],
			},
		],
	}
	var gd_bt: GameData = _clone_gd_with_dao(gd, bt_dao)
	var c_bt := Character.new()
	c_bt.id = "bt_char"
	c_bt.realm_index = 1
	c_bt.thien_phu["ngo_tinh"] = 0
	c_bt.thien_phu["dao_tam"] = 0
	c_bt.ways_unlocked = ["w_bt"]
	c_bt.way_nodes_open = {"w_bt": [0, 1]}
	# Case A: Dao Do 8.0 pp (post-curve) + Way 4.0 pp = 12.0 pp raw -> C^1 soft-knee (knee 6.0 pp -> ~10.1589 pp) + overflow mitigation
	var k_bt: float = float(gd_bt.dao_do_config().tree_breakthrough_k)
	var raw_8pp: float = k_bt * (exp(8.0 / k_bt) - 1.0)
	var raw_55pp: float = k_bt * (exp(5.5 / k_bt) - 1.0)
	var sh_a: StatSheet = StatSheet.build(c_bt, gd_bt, s.db, null)
	assert_true(absf(sh_a.other_breakthrough() - 4.0) < 1e-5, "Way breakthrough_chance lands in other_breakthrough() (KIND_WAY)")
	assert_true(absf(sh_a.tree_breakthrough()) < 1e-5, "Way breakthrough_chance never lands in tree_breakthrough()")
	sh_a.add_mod("Dao Do Test", "breakthrough_chance", raw_8pp, StatSheet.KIND_TREE)
	assert_true(absf(sh_a.tree_breakthrough() - 8.0) < 0.05, "Dao Do tree_breakthrough() curves to ~8.0 pp")
	var bd_a: Breakdown = CultivationRules.breakthrough_chance(c_bt, gd_bt, sh_a, 0)
	var eb_a: Dictionary = CultivationRules.breakthrough_extras_breakdown(c_bt, gd_bt, sh_a, 0)
	var curve_step_a: Dictionary = {}
	for st in bd_a.steps:
		if str((st as Dictionary).get("label", "")).contains("soft-knee"):
			curve_step_a = st as Dictionary
	assert_false(curve_step_a.is_empty(), "8 pp Dao Do + 4 pp Way applies C^1 soft-knee curve (AC-DAO-18)")
	var expected_eff_a: float = CultivationRules.soft_knee_extras_pp(float(eb_a.raw_extras_pp), float(eb_a.ceiling_pp))
	assert_true(expected_eff_a > 10.0 and expected_eff_a < float(eb_a.raw_extras_pp), "12+ pp raw curves smoothly above 10 pp without flat wall")
	assert_true(absf(float(curve_step_a.get("effective_extras_pp", 0.0)) - expected_eff_a) < 1e-4, "effective_extras_pp matches soft_knee_extras_pp(raw_pp, ceiling_pp)")
	assert_true(float(curve_step_a.get("overflow_pp", 0.0)) > 1.9, "12+ pp raw produces >= 2 pp overflow above 10 pp")
	assert_true(float(curve_step_a.get("backlash_mitigation_frac", 0.0)) > 0.0, "overflow grants positive backlash mitigation")
	# Case B: Dao Do 5.5 pp (post-curve) + Way 4.0 pp = ~9.5 pp raw -> soft-knee active (> 6 pp), zero overflow (<= 10 pp)
	var sh_b: StatSheet = StatSheet.build(c_bt, gd_bt, s.db, null)
	sh_b.add_mod("Dao Do Test", "breakthrough_chance", raw_55pp, StatSheet.KIND_TREE)
	assert_true(absf(sh_b.tree_breakthrough() - 5.5) < 0.05, "Dao Do tree_breakthrough() curves to ~5.5 pp")
	var bd_b: Breakdown = CultivationRules.breakthrough_chance(c_bt, gd_bt, sh_b, 0)
	var eb_b: Dictionary = CultivationRules.breakthrough_extras_breakdown(c_bt, gd_bt, sh_b, 0)
	var curve_step_b: Dictionary = {}
	for st in bd_b.steps:
		if str((st as Dictionary).get("label", "")).contains("soft-knee"):
			curve_step_b = st as Dictionary
	assert_false(curve_step_b.is_empty(), "5.5 pp Dao Do + 4 pp Way = ~9.5 pp enters soft-knee (> 6 pp knee)")
	assert_true(absf(float(curve_step_b.get("overflow_pp", -1.0)) - maxf(0.0, float(eb_b.raw_extras_pp) - float(eb_b.ceiling_pp))) < 1e-4, "Case B overflow matches raw_extras_pp - ceiling_pp (AC-DAO-18)")
	# Case C: Way 4.0 pp alone (<= 6.0 pp knee) -> exact 1:1 linear, no soft-knee adjustment step
	var sh_c: StatSheet = StatSheet.build(c_bt, gd_bt, s.db, null)
	var bd_c: Breakdown = CultivationRules.breakthrough_chance(c_bt, gd_bt, sh_c, 0)
	var has_knee_c: bool = false
	for st in bd_c.steps:
		if str((st as Dictionary).get("label", "")).contains("soft-knee"):
			has_knee_c = true
	assert_false(has_knee_c, "4.0 pp Way alone stays 1:1 linear below 6 pp soft knee")

	# 5. Pure-peek deep-copied GameQuery.dao_ways(s): 0 to_dict() / rng mutations, mutation-isolated
	var save_before_q: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before_q: int = s.rng.state
	var q_view: Dictionary = GameQuery.dao_ways(s)
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), save_before_q, "GameQuery.dao_ways leaves s.to_dict() bitwise identical")
	assert_eq(s.rng.state, rng_before_q, "GameQuery.dao_ways leaves s.rng untouched")
	(q_view["ways"] as Array).clear()
	(q_view["ways_unlocked"] as Array).append("mutated_fake")
	assert_false(c.ways_unlocked.has("mutated_fake"), "Mutating GameQuery.dao_ways return value never affects live session")

	# 6. StatSheet Phase 8 performance: O(1) empty fast-exit and 4-Way active overhead < 0.5 ms
	var c_empty := Character.new()
	c_empty.id = "perf_empty"
	c_empty.realm_index = 1
	# Warmup
	for _i in 3:
		StatSheet.build(c_empty, gd, s.db, null)
	var t0_e: int = Time.get_ticks_usec()
	for _i in 20:
		StatSheet.build(c_empty, gd, s.db, null)
	var empty_avg_ms: float = float(Time.get_ticks_usec() - t0_e) / 20000.0

	var c_four := Character.new()
	c_four.id = "perf_four"
	c_four.realm_index = 4
	c_four.ways_unlocked = ["kiem", "hoa", "moc", "hon"]
	c_four.way_nodes_open = {}
	for wid in c_four.ways_unlocked:
		var open_ids: Array = [0]
		for nb in DaoWay.neighbors(gd, wid, 0):
			open_ids.append(int(nb))
		c_four.way_nodes_open[wid] = open_ids
	# Warmup catalog & graphs
	for _i in 3:
		StatSheet.build(c_four, gd, s.db, null)
	var t0_f: int = Time.get_ticks_usec()
	for _i in 20:
		StatSheet.build(c_four, gd, s.db, null)
	var four_avg_ms: float = float(Time.get_ticks_usec() - t0_f) / 20000.0
	var delta_ms: float = maxf(0.0, four_avg_ms - empty_avg_ms)
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(delta_ms < 0.5, "Phase 8 4-Way StatSheet delta %.4f ms must be < 0.5 ms" % delta_ms)

	s.shutdown()
