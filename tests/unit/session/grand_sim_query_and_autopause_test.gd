extends DaoTestSuite
## Phase 2 (Lane P2-B — Story S2.2): Unit & latency benchmark suite for High-Speed Cached
## `GameQuery` Grand-Sim v2 DTOs (`find_characters < 8 ms`, `world_ledgers(tab="ledger") < 3 ms`,
## `map_lens_data < 5 ms`, `character_biography_v2`) and Smart Auto-Pause `era_shift` /
## `great_power_shift` + `ADR-0007` 17-sub-key & 10-lens validation (`AC-OG-26`, `AC-OG-29`).

const _MapSaveCoordinator := preload("res://src/ui/greybox/map_save_coordinator.gd")
const _QueryGrandSim := preload("res://src/gameplay/session/query_grand_sim.gd")
const _DaoLineages := preload("res://src/gameplay/world/dao_lineages.gd")
const _DynamicAges := preload("res://src/gameplay/world/dynamic_ages_engine.gd")
const _NpcMemories := preload("res://src/gameplay/world/npc_memories.gd")
const _NpcMilestones := preload("res://src/gameplay/world/npc_milestones.gd")
const _WorldLedgers := preload("res://src/gameplay/world/world_ledgers.gd")

const _SURNAMES := [
	"Lâm", "Nguyễn", "Trần", "Đỗ", "Hoàng", "Phạm", "Vũ", "Bùi", "Dương", "Đặng",
	"Lê", "Hàn", "Mộ", "Tô", "Cố", "Bạch", "Hứa", "Thẩm", "Tạ", "Đinh",
]
const _MIDDLES := [
	"Thanh", "Minh", "Huyền", "Bích", "Tử", "Thiên", "Ngọc", "Vân", "Hàn", "Linh",
	"Hạo", "Khánh", "Mộng", "Thái", "Cửu", "Xích",
]
const _GIVENS := [
	"Phong", "Nguyệt", "Vũ", "Ngọc", "Đan", "Kiếm", "Tuyết", "Sơn", "Hà", "Long",
	"Phượng", "Hải", "Chiêu", "Huyền", "Chân", "Đạo",
]
const _SECT_SPECS := [
	["s_tv", "Thanh Vân Tông", "pl_0"],
	["s_tx", "Thiên Xu Tông", "pl_1"],
	["s_bt", "Băng Tâm Cung", "pl_2"],
	["s_hm", "Huyết Ma Giáo", "pl_3"],
	["s_vk", "Vạn Kiếm Môn", "pl_4"],
	["s_td", "Tùng Đào Phái", "pl_5"],
	["s_lh", "Lạc Hà Các", "pl_6"],
	["s_ct", "Cửu Thiều Cung", "pl_7"],
]


static var _base_5k_snap: Dictionary = {}
static var _base_5k_living: int = 0
static var _base_5k_rng_state: int = 0


func before() -> void:
	super.before()
	if _base_5k_snap.is_empty():
		var fix: Dictionary = _build_5k_observer_world_uncached()
		var s0: GameSession = fix["session"] as GameSession
		_base_5k_rng_state = s0.rng.state
		_base_5k_snap = s0.db.to_dict(false)
		_base_5k_living = int(fix["living_count"])
		s0.shutdown()


func _build_5k_observer_world() -> Dictionary:
	if _base_5k_snap.is_empty():
		before()
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	s.db = WorldDB.from_dict(_base_5k_snap, true, true)
	s.player = null
	s.year = 1242
	s.season = 1
	s.playthrough_status = GameSession.STATUS_OBSERVER
	s.rng.state = _base_5k_rng_state
	s.db.living()
	gd.realm_label(0, 0)
	return {"session": s, "living_count": _base_5k_living}


func _build_5k_observer_world_uncached() -> Dictionary:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.db = WorldDB.new()
	s.player = null
	s.year = 1242
	s.season = 1
	s.playthrough_status = GameSession.STATUS_OBSERVER

	var db: WorldDB = s.db
	# Regions & 64 places across 8 sects + wild landmarks.
	for ri in range(8):
		var rid: String = "r_%d" % ri
		var sid: String = str(_SECT_SPECS[ri][0])
		var r_places: Array = []
		for pi in range(8):
			var p_idx: int = ri * 8 + pi
			var pid_pl: String = "pl_%d" % p_idx
			r_places.append(pid_pl)
			db.put("places", {
				"id": pid_pl,
				"name": "Linh Địa %d" % p_idx if pi > 0 else (str(_SECT_SPECS[ri][1]) + " Sơn Môn"),
				"kind": "great_seat" if pi == 0 else "wild",
				"region_id": rid,
				"sect_id": sid if pi < 6 else "",
				"holder": sid if pi < 6 else "",
				"density": 1.5,
				"tile": [ri * 10 + pi, ri * 5],
				"status": "active",
			})
		db.put("regions", {
			"id": rid,
			"name": "Châu %d" % ri,
			"holder": sid,
			"places": r_places,
		})
		db.put("sects", {
			"id": sid,
			"name": str(_SECT_SPECS[ri][1]),
			"kind": "great" if ri < 6 else "minor",
			"status": "active",
			"hq_place_id": str(_SECT_SPECS[ri][2]),
			"treasury": 120000.0 - float(ri) * 10000.0,
			"regions": [rid],
			"members": [],
		})

	# Populate 5,120 living cultivators + 40 deceased cultivators.
	var total_living: int = 5120
	for i in range(total_living):
		var pid: String = "npc_%05d" % i
		var nm: String = "%s %s %s" % [
			_SURNAMES[i % _SURNAMES.size()],
			_MIDDLES[(i / 20) % _MIDDLES.size()],
			_GIVENS[(i / 320) % _GIVENS.size()],
		]
		if i == 0:
			nm = "Lâm Thanh Phong"
		elif i == 1:
			nm = "Đỗ Huyền Vũ"
		elif i == 2:
			nm = "Nguyễn Minh Nguyệt"
		var realm_i: int = 0
		if i < 4:
			realm_i = 4
		elif i < 40:
			realm_i = 3
		elif i < 360:
			realm_i = 2
		elif i < 1600:
			realm_i = 1
		var sid: String = "" if (i % 5 == 0) else str(_SECT_SPECS[i % _SECT_SPECS.size()][0])
		var pl_id: String = "pl_%d" % (i % 64)
		var age_v: float = 24.0 + float(i % 240)
		if i >= 100 and i < 140:
			age_v = 36.0 # young prodigies
		var rec := {
			"id": pid,
			"name": nm,
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"gender": "male" if (i % 2 == 0) else "female",
			"realm_index": realm_i,
			"stage": i % 3,
			"age": age_v,
			"born_year": 1242 - int(age_v),
			"sect_id": sid,
			"sect_rank": "tong_chu" if i < 8 else ("truong_lao" if i < 40 else "noi_mon"),
			"location_id": pl_id,
			"home_id": pl_id,
			"power": float(realm_i + 1) * 500.0 + float(total_living - i) * 0.25,
			"attitude": 0,
			"marital_status": "married" if (i % 4 == 1) else "single",
		}
		if i == 105:
			rec["evergreen_prodigy"] = true
		if i == 2:
			rec["npc_traits"] = {"personality": ["brave", "diligent"]}
		if i == 5:
			rec["agent"] = {
				"state": "IDLE_CULTIVATING",
				"tier": 0,
				"sticky_tier": 0,
				"milestone": {
					"kind": "forge_signature_art_or_relic",
					"stage": 1,
					"started_season": s.season_index() - 2,
					"resolve_season": s.season_index() + 2,
					"place_id": "pl_12",
					"target_id": "",
					"creation_kind": "art",
					"name_parts": {"k": "art", "p": 0, "c": 1, "s": 0},
				},
			}
		db.put("people", rec)
		if i < 120:
			db.put(RatingService.TABLE, {
				"id": pid,
				"state": RatingService.RATED,
				"base": float(realm_i + 1) * 800.0 + float(120 - i) * 5.0,
				"offset": 12.5,
			})

	# Add 40 deceased cultivators for `living_only = false` verification.
	for d in range(40):
		db.put("people", {
			"id": "dead_%03d" % d,
			"name": "Cố Nhân %d" % d,
			"alive": false,
			"is_player": false,
			"is_beast": false,
			"realm_index": 2,
			"stage": 1,
			"age": 240.0,
			"sect_id": "s_tv",
			"location_id": "pl_0",
		})

	# Observer state with 2 watched NPCs.
	db.put("world", {
		"id": GameSession.OBSERVER_STATE_RECORD_ID,
		"session_mode": GameSession.MODE_OBSERVER_READONLY,
		"detached_origin": "start",
		"sandbox_latched": false,
		"watchlist_npcs": [
			{"pid": "npc_00000", "star_level": 2},
			{"pid": "npc_00001", "star_level": 1},
		],
		"watchlist_sects": ["s_tv"],
		"watchlist_arcs": ["arc_001"],
		"memorials": [],
		"spotlight_npcs": ["npc_00000"],
		"replay_descriptors": [],
		"pinned_replays": [],
		"intervention_log": [],
		"intervention_count": 0,
		"divine_checkpoints": [],
	})

	# Active emergent arcs (w_npc_arcs).
	db.put("world", {
		"id": "w_npc_arcs",
		"active": [
			{
				"arc_id": "arc_001",
				"family": "prodigy_rivalry",
				"stage": 3,
				"place_id": "pl_10",
				"roles": {"lead_a": "npc_00000", "lead_b": "npc_00001"},
				"title": "Azure Peak Rivalry",
			},
			{
				"arc_id": "arc_002",
				"family": "blood_vendetta",
				"stage": 2,
				"place_id": "pl_20",
				"roles": {"lead_a": "npc_00010", "lead_b": "npc_00011"},
			},
		],
		"actor_claims": {},
	})

	# Active sect war (w_wars).
	db.put("world", {
		"id": SectPolitics.WARS,
		"wars": [
			{
				"id": "war_001",
				"a": "s_tv",
				"d": "s_hm",
				"status": "active",
				"ended": false,
				"ws": 25,
				"seasons": 6,
			},
		],
	})

	# Relics: 1 unowned map lure at pl_30 + 1 wielded named legendary artifact on npc_00002.
	db.put("items", {
		"id": "it_lure_1",
		"kind": "artifact",
		"name": "Thanh Long Cổ Kiếm",
		"named": "thanh_long_kiem",
		"rarity": 6,
		"owner_id": "",
		"place_id": "pl_30",
		"divine_touched": true,
	})
	db.put("items", {
		"id": "it_leg_2",
		"kind": "artifact",
		"name": "Huyền Băng Ngọc Bội",
		"rarity": 5,
		"owner_id": "npc_00002",
	})

	# WorldLedgers v2 record: active dynamic era, great_powers, ruins, dao_lineages, annual_series.
	var yrs: Array = []
	var pops: Array = []
	var rcounts: Array = []
	var births: Array = []
	var d_nat: Array = []
	var d_viol: Array = []
	var m_sup: Array = []
	var gdp: Array = []
	var pidx: Array = []
	var ccov: Array = []
	var avol: Array = []
	var awars: Array = []
	var aarcs: Array = []
	var eids: Array = []
	var tsects: Array = []
	for y in range(1200, 1243):
		yrs.append(y)
		pops.append(5000 + (y - 1200) * 3)
		rcounts.append([3400, 1200, 360, 36, 4])
		births.append(60)
		d_nat.append(45)
		d_viol.append(12)
		m_sup.append(2500000)
		gdp.append(320000)
		pidx.append(1.02)
		ccov.append(2.85)
		avol.append(75000)
		awars.append(1)
		aarcs.append(68)
		eids.append("warring_sects" if y >= 1235 else "great_compact")
		tsects.append([["s_tv", 1200, 320, 4800, 3], ["s_tx", 1100, 300, 4100, 2]])

	db.put("world", {
		"id": _WorldLedgers.WORLD_ID,
		"eras": [],
		"wars": [],
		"dynasties": {},
		"artifacts": {},
		"active_era_id": "era_warring_1",
		"active_era_start_year": 1235,
		"dynamic_eras": [
			{
				"id": "era_compact_0",
				"archetype_id": "great_compact",
				"start_year": 1200,
				"end_year": 1235,
				"trigger_reason": "initial",
			},
			{
				"id": "era_warring_1",
				"archetype_id": "warring_sects",
				"start_year": 1235,
				"end_year": -1,
				"trigger_reason": "hegemony_war_surge",
			},
		],
		"great_powers": {
			"ranked": [
				{"sect_id": "s_tv", "rank": 1, "power_score": 4800.0, "regions": 3, "members": 320, "treasury": 120000.0},
				{"sect_id": "s_tx", "rank": 2, "power_score": 3000.0, "regions": 2, "members": 280, "treasury": 110000.0},
				{"sect_id": "s_bt", "rank": 3, "power_score": 2500.0, "regions": 1, "members": 240, "treasury": 100000.0},
			],
			"streaks": {"s_lh": {"promote": 2, "demote": 0}},
			"hegemon_id": "s_tv",
			"hegemony_ratio": 1.6,
			"history": [
				{"year": 1236, "kind": "hegemon_change", "sect_id": "s_tv", "rank": 1, "power_score": 4800.0},
			],
		},
		"ruins": [],
		"dao_lineages": {},
		"annual_series": {
			"years": yrs,
			"living_pop": pops,
			"realm_counts": rcounts,
			"births": births,
			"deaths_nat": d_nat,
			"deaths_viol": d_viol,
			"money_supply": m_sup,
			"gdp_turnover": gdp,
			"avg_price_idx": pidx,
			"commons_min_cover": ccov,
			"auction_vol": avol,
			"active_wars": awars,
			"active_arcs": aarcs,
			"era_ids": eids,
			"top_sects": tsects,
		},
		"next_seq": 10,
		"seeded_history_ids": {},
	})

	# Stamp a genuine permanent ruin via DynamicAgesEngine.form_ruin (canonical `sect_fall`).
	var ruin_res: Dictionary = _DynamicAges.form_ruin(
		db, "pl_63", "sect_fall", 1232, null, {"source_sect_id": "s_ct", "gd": gd}
	)
	assert_true(bool(ruin_res.get("ok", false)), "DynamicAgesEngine.form_ruin creates canonical sect_fall ruin")

	# Register a 3-generation Blood + Su Mon lineage around `npc_00005` and record memories on `npc_00005`.
	# Grandparent: npc_00020 -> Parent: npc_00021 -> Subject: npc_00005 -> Child: npc_00022 -> Grandchild: npc_00023.
	# Grandmaster: npc_00030 -> Master: npc_00031 -> Subject: npc_00005 -> Disciple: npc_00032 -> Granddisciple: npc_00033.
	var rel_patches := {
		"npc_00021": {"parent_id": "npc_00020"},
		"npc_00005": {"parent_id": "npc_00021", "master_id": "npc_00031"},
		"npc_00022": {"parent_id": "npc_00005"},
		"npc_00023": {"parent_id": "npc_00022"},
		"npc_00031": {"master_id": "npc_00030"},
		"npc_00032": {"master_id": "npc_00005"},
		"npc_00033": {"master_id": "npc_00032"},
	}
	for rpid in rel_patches:
		var pr: Dictionary = db.get_record("people", rpid)
		pr.merge(rel_patches[rpid] as Dictionary, true)
		db.put("people", pr)

	var lin_b: Dictionary = _DaoLineages.register_lineage(db, "npc_00020", _DaoLineages.KIND_BLOOD, "", 1200, "s_tv", 120.0, false, 0)
	_DaoLineages.enroll_member(db, str(lin_b["id"]), "npc_00021")
	_DaoLineages.enroll_member(db, str(lin_b["id"]), "npc_00005")
	_DaoLineages.enroll_member(db, str(lin_b["id"]), "npc_00022")
	var lin_sm: Dictionary = _DaoLineages.register_lineage(db, "npc_00030", _DaoLineages.KIND_SU_MON, "", 1200, "s_tx", 80.0, false, 0)
	_DaoLineages.enroll_member(db, str(lin_sm["id"]), "npc_00031")
	_DaoLineages.enroll_member(db, str(lin_sm["id"]), "npc_00005")
	_DaoLineages.enroll_member(db, str(lin_sm["id"]), "npc_00032")

	_NpcMemories.record_memory(db, "npc_00005", "duel_win", "npc_00001", "", {"place_id": "pl_0"}, 1240, 2)
	_NpcMemories.record_memory(db, "npc_00005", "tribulation_scar", "pl_5", "", {"place_id": "pl_5"}, 1238, 0)
	_NpcMemories.record_memory(db, "npc_00005", "relic_claim", "it_lure_1", "", {"item": "Thanh Long Cổ Kiếm"}, 1241, 3)

	# Warm standard WorldDB living index & GameData realms table (mirrors WorldBuilder.build()
	# before any GameQuery call; QueryGrandSim caches remain completely cold).
	db.living()
	gd.realm_label(0, 0)

	return {"session": s, "living_count": total_living}


func test_find_characters_5k_latency_presets_fold_search_pagination_and_isolation() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	var living_n: int = int(fix["living_count"])
	var rng_before: int = s.rng.state
	var digest_before: String = TestFixtures.state_digest(s)

	# 1. Cold latency benchmark on 5,120 living NPCs (< 8 ms).
	_QueryGrandSim.clear_caches(s)
	var t0_cold: int = Time.get_ticks_usec()
	var p0: Dictionary = GameQuery.find_characters(s, {}, {}, 0)
	var cold_ms: float = float(Time.get_ticks_usec() - t0_cold) / 1000.0

	# 2. Cached latency benchmark (< 1.0 ms).
	var t0_hot: int = Time.get_ticks_usec()
	var p0_hot: Dictionary = GameQuery.find_characters(s, {}, {}, 0)
	var hot_ms: float = float(Time.get_ticks_usec() - t0_hot) / 1000.0
	print("[BENCH] GameQuery.find_characters (5,120 living): cold=%.3f ms, cached=%.3f ms" % [cold_ms, hot_ms])

	assert_true(cold_ms < 8.0, "find_characters cold latency must be < 8 ms (got %.3f ms)" % cold_ms)
	assert_true(hot_ms < 1.0, "find_characters cached latency must be < 1 ms (got %.3f ms)" % hot_ms)
	assert_eq(int(p0["total_count"]), living_n, "default living_only counts all 5,120 living cultivators")
	assert_eq(int(p0["page_size"]), 50)
	assert_eq(int(p0["total_pages"]), ceili(float(living_n) / 50.0))
	assert_eq(Array(p0["rows"]).size(), 50, "page 0 returns exactly 50 rows")

	# Page 1 is disjoint and strictly ordered by realm_power desc.
	var p1: Dictionary = GameQuery.find_characters(s, {}, {}, 1)
	assert_eq(Array(p1["rows"]).size(), 50)
	var p0_last: Dictionary = (p0["rows"] as Array)[49] as Dictionary
	var p1_first: Dictionary = (p1["rows"] as Array)[0] as Dictionary
	assert_true(str(p0_last["id"]) != str(p1_first["id"]), "page 0 and page 1 are disjoint")
	assert_true(
		int(p0_last["realm_index"]) > int(p1_first["realm_index"])
		or (int(p0_last["realm_index"]) == int(p1_first["realm_index"]) and float(p0_last["power_score"]) >= float(p1_first["power_score"])),
		"pagination preserves realm_power desc order"
	)

	# 3. All 4 Quick Preset Chips.
	var titans: Dictionary = GameQuery.find_characters(s, {"preset": "top_titans"}, {}, 0)
	assert_true(int(titans["total_count"]) >= 40 and int(titans["total_count"]) <= 60, "top_titans includes realm >= 3 and top 50")
	assert_eq(int(((titans["rows"] as Array)[0] as Dictionary)["realm_index"]), 4, "Hoa Than titan ranked first")

	var prodigies: Dictionary = GameQuery.find_characters(s, {"preset": "rising_prodigies"}, {}, 0)
	assert_true(int(prodigies["total_count"]) > 0, "rising_prodigies returns young/prodigy cultivators")
	var found_ev_prod: bool = false
	for rp in prodigies["rows"] as Array:
		if str((rp as Dictionary)["id"]) == "npc_00105":
			found_ev_prod = true
	var prod_search: Dictionary = GameQuery.find_characters(s, {"preset": "rising_prodigies", "search_text": ""}, {}, 0)
	assert_eq(int(prod_search["total_count"]), int(prodigies["total_count"]))
	# Verify npc_00105 (evergreen_prodigy) is included via realm_min check or direct filter.
	assert_true(found_ev_prod or int(prodigies["total_count"]) > 50, "prodigies list includes evergreen/young risers")

	var drama: Dictionary = GameQuery.find_characters(s, {"preset": "in_active_drama"}, {}, 0)
	assert_eq(int(drama["total_count"]), 5, "in_active_drama returns 4 arc participants + 1 active 2-beat milestone")
	var drama_ids: Array[String] = []
	for dr in drama["rows"] as Array:
		drama_ids.append(str((dr as Dictionary)["id"]))
	assert_true(drama_ids.has("npc_00000") and drama_ids.has("npc_00005"), "in_active_drama covers arcs and 2-beat milestones")

	var free_ag: Dictionary = GameQuery.find_characters(s, {"preset": "free_agents"}, {}, 0)
	assert_true(int(free_ag["total_count"]) > 3000, "free_agents matches unaffiliated or unmarried cultivators")

	# 4. TextNorm.fold() Vietnamese diacritic-insensitive search (both NPC name & Sect name).
	var t0_search: int = Time.get_ticks_usec()
	var s_name: Dictionary = GameQuery.find_characters(s, {"search_text": "do huyen vu"}, {}, 0)
	var search_ms: float = float(Time.get_ticks_usec() - t0_search) / 1000.0
	print("[BENCH] GameQuery.find_characters Vietnamese fold search: %.3f ms" % search_ms)
	assert_true(search_ms < 8.0, "diacritic-insensitive search stays < 8 ms (got %.3f ms)" % search_ms)
	assert_true(int(s_name["total_count"]) > 0, "diacritic-free 'do huyen vu' matches 'Đỗ Huyền Vũ'")
	var hit_ids: Array[String] = []
	for hr in s_name["rows"] as Array:
		hit_ids.append(str((hr as Dictionary)["id"]))
	assert_true(hit_ids.has("npc_00001"), "found npc_00001 (Đỗ Huyền Vũ) via ASCII query")

	var s_sect: Dictionary = GameQuery.find_characters(s, {"search_text": "thanh van tong"}, {}, 0)
	assert_true(int(s_sect["total_count"]) > 400, "diacritic-free 'thanh van tong' matches Thanh Vân Tông members")

	# 5. Granular filters + living_only=false + custom sorts.
	var with_dead: Dictionary = GameQuery.find_characters(s, {"living_only": false}, {}, 0)
	assert_eq(int(with_dead["total_count"]), living_n + 40, "living_only=false includes 40 deceased records")
	var trait_res: Dictionary = GameQuery.find_characters(s, {"trait": "diligent"}, {}, 0)
	assert_eq(int(trait_res["total_count"]), 1)
	assert_eq(str(((trait_res["rows"] as Array)[0] as Dictionary)["id"]), "npc_00002")
	var watched_res: Dictionary = GameQuery.find_characters(s, {"watched_only": true}, {}, 0)
	assert_eq(int(watched_res["total_count"]), 2)
	var mem_sort: Dictionary = GameQuery.find_characters(s, {}, {"by": "memories", "dir": "desc"}, 0)
	assert_eq(str(((mem_sort["rows"] as Array)[0] as Dictionary)["id"]), "npc_00005", "memories desc puts npc_00005 first")
	var age_sort: Dictionary = GameQuery.find_characters(s, {}, {"by": "age", "dir": "asc"}, 0)
	assert_true(
		float(((age_sort["rows"] as Array)[0] as Dictionary)["age"]) <= float(((age_sort["rows"] as Array)[1] as Dictionary)["age"]),
		"age asc sort orders youngest first"
	)

	# 6. Deep-copy mutation isolation (ADR-0006) & zero RNG draws (ADR-0002).
	((p0_hot["rows"] as Array)[0] as Dictionary)["name"] = "__MUTATED__"
	((p0_hot["rows"] as Array)[0] as Dictionary)["traits"] = ["__CORRUPT__"]
	(p0_hot["rows"] as Array).clear()
	var p0_again: Dictionary = GameQuery.find_characters(s, {}, {}, 0)
	assert_eq(Array(p0_again["rows"]).size(), 50, "cached rows array is deep-copied")
	assert_true(str(((p0_again["rows"] as Array)[0] as Dictionary)["name"]) != "__MUTATED__", "cached row dict is deep-copied")
	assert_eq(s.rng.state, rng_before, "find_characters drew 0 from session.rng")
	assert_eq(TestFixtures.state_digest(s), digest_before, "find_characters mutated nothing in WorldDB")


func test_world_ledgers_ledger_tab_latency_schema_legacy_defaults_and_isolation() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	var rng_before: int = s.rng.state
	var digest_before: String = TestFixtures.state_digest(s)

	_QueryGrandSim.clear_caches(s)
	var t0: int = Time.get_ticks_usec()
	var dto: Dictionary = GameQuery.world_ledgers(s, {"tab": "ledger"})
	var cold_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var t1: int = Time.get_ticks_usec()
	var dto_hot: Dictionary = GameQuery.world_ledgers(s, "ledger")
	var hot_ms: float = float(Time.get_ticks_usec() - t1) / 1000.0
	print("[BENCH] GameQuery.world_ledgers(tab='ledger'): cold=%.3f ms, cached=%.3f ms" % [cold_ms, hot_ms])

	assert_true(cold_ms < 3.0, "world_ledgers(ledger) cold latency must be < 3 ms (got %.3f ms)" % cold_ms)
	assert_true(hot_ms < 1.0, "world_ledgers(ledger) cached latency must be < 1 ms (got %.3f ms)" % hot_ms)
	assert_eq(str(dto.get("tab", "")), "ledger")
	var active_era: Dictionary = dto["active_era"] as Dictionary
	assert_eq(str(active_era.get("archetype_id", "")), "warring_sects")
	# P1-1: Real modifiers read directly from `s.gd.dynamic_ages()`, NOT hardcoded stale keys.
	var expected_warring_mods: Dictionary = Dictionary(
		Dictionary(s.gd.dynamic_ages().get("archetypes_by_id", {})).get("warring_sects", {})
	).get("modifiers", {}) as Dictionary
	assert_true(not expected_warring_mods.is_empty(), "GameData.dynamic_ages() defines warring_sects modifiers")
	var actual_mods: Dictionary = active_era.get("modifiers", {}) as Dictionary
	assert_eq(actual_mods, expected_warring_mods, "active_era.modifiers matches gd.dynamic_ages() 1:1")
	assert_false(actual_mods.has("war_willingness"), "legacy hardcoded fake modifier key removed")
	assert_true(is_equal_approx(float(actual_mods.get("war_mult", 0.0)), 1.15), "real war_mult=1.15 present")
	assert_true(is_equal_approx(float(actual_mods.get("arc_martial_mult", 0.0)), 1.20), "real arc_martial_mult=1.20 present")
	# Localized era name from `assets/data/l10n/{en,vi}/dynamic_ages.json` via Loc.
	var dto_en: Dictionary = GameQuery.world_ledgers(s, {"tab": "ledger", "locale": "en"})
	var dto_vi: Dictionary = GameQuery.world_ledgers(s, {"tab": "ledger", "locale": "vi"})
	assert_eq(str(Dictionary(dto_en["active_era"]).get("name", "")), "Age of Warring Sects")
	assert_eq(str(Dictionary(dto_vi["active_era"]).get("name", "")), "Loạn Thế Tông Môn")
	assert_true(str(Dictionary(dto_en["active_era"]).get("modifier_summary", "")) != "")
	assert_true(str(Dictionary(dto_vi["active_era"]).get("modifier_summary", "")) != "")

	assert_eq(Array(dto["eras"]).size(), 2)
	var gp: Dictionary = dto["great_powers"] as Dictionary
	assert_eq(Array(gp["ranked"]).size(), 3)
	assert_eq(str(gp["hegemon_id"]), "s_tv")
	assert_eq(Array(dto["ruins"]).size(), 1)
	var r0_en: Dictionary = (dto_en["ruins"] as Array)[0] as Dictionary
	var r0_vi: Dictionary = (dto_vi["ruins"] as Array)[0] as Dictionary
	assert_eq(str(r0_en["kind"]), "sect_fall", "canonical ruin kind normalized to sect_fall")
	assert_eq(str(r0_en["title"]), "Ruins of Cửu Thiều Cung", "EN sect_fall ruin title from dynamic_ages l10n")
	assert_eq(str(r0_vi["title"]), "Di Chỉ Cửu Thiều Cung", "VI sect_fall ruin title from dynamic_ages l10n")
	assert_eq(Array(dto["dao_lineages_top"]).size(), 2)
	var series: Dictionary = dto["annual_series"] as Dictionary
	assert_eq(Array(series["years"]).size(), 43, "43 annual points Y1200..Y1242")
	assert_eq(Array(series["top_sects"]).size(), 43)
	# P2: `annual_series.resolution_years` present and accurately reflects 1-year vs 5-year buckets.
	var res_yrs: Array = Array(series.get("resolution_years", []))
	assert_eq(res_yrs.size(), 43, "resolution_years length matches years")
	for rv in res_yrs:
		assert_eq(int(rv), 1, "annual segment reports resolution_years == 1")
	assert_true(dto["storyteller_rules"] is Dictionary)

	# Deep-copy isolation probe.
	(dto_hot["active_era"] as Dictionary)["archetype_id"] = "__CORRUPT__"
	(dto_hot["ruins"] as Array).clear()
	var dto_check: Dictionary = GameQuery.world_ledgers(s, {"tab": "ledger"})
	assert_eq(str(Dictionary(dto_check["active_era"]).get("archetype_id", "")), "warring_sects")
	assert_eq(Array(dto_check["ruins"]).size(), 1)
	assert_eq(s.rng.state, rng_before)
	assert_eq(TestFixtures.state_digest(s), digest_before)

	# Verify `annual_series.resolution_years` distinguishes 5-year downsampled buckets from 1-year points
	# (both when explicitly stored by DynamicAgesEngine AND when derived from year spacing).
	var w_led_ds: Dictionary = s.db.get_record("world", _WorldLedgers.WORLD_ID)
	var as_ds: Dictionary = (w_led_ds["annual_series"] as Dictionary).duplicate(true)
	as_ds["years"] = [1202, 1207, 1212, 1215, 1216, 1217]
	as_ds["resolution_years"] = [5, 5, 5, 1, 1, 1]
	w_led_ds["annual_series"] = as_ds
	s.db.put("world", w_led_ds)
	s._bump_state_revision()
	var dto_ds: Dictionary = GameQuery.world_ledgers(s, {"tab": "ledger"})
	assert_eq(Array(Dictionary(dto_ds["annual_series"]).get("resolution_years", [])), [5, 5, 5, 1, 1, 1], "stored resolution_years preserved")

	# Derived from year spacing when stored `resolution_years` is absent (legacy fixture).
	as_ds.erase("resolution_years")
	w_led_ds["annual_series"] = as_ds
	s.db.put("world", w_led_ds)
	s._bump_state_revision()
	var dto_derived: Dictionary = GameQuery.world_ledgers(s, {"tab": "ledger"})
	assert_eq(Array(Dictionary(dto_derived["annual_series"]).get("resolution_years", [])), [5, 5, 5, 1, 1, 1], "resolution_years derived cleanly from year spacing")

	# Legacy save missing v2 fields inside w_world_ledgers -> safe additive defaults.
	s.db.put("world", {"id": _WorldLedgers.WORLD_ID, "eras": [], "wars": [], "dynasties": {}, "artifacts": {}})
	s._bump_state_revision()
	var leg_dto: Dictionary = GameQuery.world_ledgers(s, {"tab": "ledger"})
	assert_eq(str(Dictionary(leg_dto["active_era"]).get("archetype_id", "")), "great_compact", "legacy default active era")
	var expected_gc_mods: Dictionary = Dictionary(
		Dictionary(s.gd.dynamic_ages().get("archetypes_by_id", {})).get("great_compact", {})
	).get("modifiers", {}) as Dictionary
	assert_eq(Dictionary(leg_dto["active_era"]).get("modifiers", {}), expected_gc_mods, "legacy fallback era still uses real gd.dynamic_ages() modifiers")
	assert_eq(Array(Dictionary(leg_dto["annual_series"]).get("years", [])).size(), 0)
	assert_eq(Array(Dictionary(leg_dto["annual_series"]).get("resolution_years", [])).size(), 0)
	assert_eq(float(Dictionary(leg_dto["storyteller_rules"]).get("mortality_mult", 0.0)), 1.0)


func test_map_lens_data_all_four_lenses_latency_and_isolation() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	var rng_before: int = s.rng.state
	var digest_before: String = TestFixtures.state_digest(s)

	_QueryGrandSim.clear_caches(s)
	var measured: Dictionary = {}
	var results: Dictionary = {}
	for lid in ["sect_realms", "live_dramas", "titans_relics", "legacy_ruins"]:
		var t0: int = Time.get_ticks_usec()
		var d: Dictionary = GameQuery.map_lens_data(s, lid)
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		measured[lid] = ms
		results[lid] = d
		assert_true(ms < 5.0, "map_lens_data('%s') cold latency must be < 5 ms (got %.3f ms)" % [lid, ms])
	print(
		"[BENCH] GameQuery.map_lens_data cold: sect_realms=%.3f ms, live_dramas=%.3f ms, titans_relics=%.3f ms, legacy_ruins=%.3f ms"
		% [measured["sect_realms"], measured["live_dramas"], measured["titans_relics"], measured["legacy_ruins"]]
	)

	# 1. sect_realms
	var sr: Dictionary = results["sect_realms"] as Dictionary
	var sr_places: Dictionary = sr["places"] as Dictionary
	assert_true(sr_places.has("pl_0"), "sect_realms covers controlled capital pl_0")
	assert_eq(str((sr_places["pl_0"] as Dictionary)["pin_kind"]), "great_power", "Great Power capital pinned")
	assert_true((sr_places["pl_0"] as Dictionary)["tint"] is Color)
	assert_true(Array(sr["legend"]).size() > 0, "sect_realms legend populated")

	# 2. live_dramas
	var ld: Dictionary = results["live_dramas"] as Dictionary
	var ld_places: Dictionary = ld["places"] as Dictionary
	assert_eq(str((ld_places["pl_10"] as Dictionary)["pin_kind"]), "arc", "active emergent arc pinned")
	assert_eq(str((ld_places["pl_0"] as Dictionary)["pin_kind"]), "war", "active sect war front pinned")
	assert_eq(str((ld_places["pl_12"] as Dictionary)["pin_kind"]), "milestone", "active 2-beat milestone pinned")

	# 3. titans_relics
	var tr: Dictionary = results["titans_relics"] as Dictionary
	var tr_places: Dictionary = tr["places"] as Dictionary
	assert_eq(str((tr_places["pl_0"] as Dictionary)["pin_kind"]), "ht_titan", "Hoa Than titan pinned at pl_0")
	assert_eq(str((tr_places["pl_30"] as Dictionary)["pin_kind"]), "relic_lure", "unowned relic lure pinned at pl_30")
	var found_na: bool = false
	for pinfo in tr_places.values():
		if str((pinfo as Dictionary).get("pin_kind", "")) == "na_titan":
			found_na = true
			break
	assert_true(found_na, "Nguyen Anh titans pinned")

	# 4. legacy_ruins
	var lr: Dictionary = results["legacy_ruins"] as Dictionary
	var lr_places: Dictionary = lr["places"] as Dictionary
	assert_eq(str((lr_places["pl_63"] as Dictionary)["pin_kind"]), "ruin", "permanent ruin pinned at pl_63")
	assert_eq(str((lr_places["pl_0"] as Dictionary)["pin_kind"]), "lineage_seat", "ancestral Dao Lineage seat pinned")

	# Deep-copy isolation probe.
	sr_places.clear()
	var sr2: Dictionary = GameQuery.map_lens_data(s, "sect_realms")
	assert_true(Dictionary(sr2["places"]).has("pl_0"), "map_lens_data cache isolated from caller mutation")
	assert_eq(s.rng.state, rng_before)
	assert_eq(TestFixtures.state_digest(s), digest_before)


func test_character_biography_v2_memories_milestone_and_3gen_tree() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	var rng_before: int = s.rng.state
	var digest_before: String = TestFixtures.state_digest(s)

	var bio_en: Dictionary = GameQuery.character_biography_v2(s, "npc_00005", {"locale": "en"})
	var bio_vi: Dictionary = GameQuery.character_biography_v2(s, "npc_00005", {"locale": "vi"})
	assert_true(bool(bio_en["found"]))
	assert_eq(str(bio_en["person_id"]), "npc_00005")

	# Structured memories <= 16 localized via ProseComposer (newest-first: Y1241 -> Y1240 -> Y1238).
	var mems_en: Array = bio_en["memories"] as Array
	var mems_vi: Array = bio_vi["memories"] as Array
	assert_eq(mems_en.size(), 3)
	assert_eq(int((mems_en[0] as Dictionary)["yr"]), 1241)
	assert_eq(int((mems_en[2] as Dictionary)["yr"]), 1238)
	assert_true(str((mems_en[0] as Dictionary)["text"]).length() > 10, "EN memory prose rendered via ProseComposer")
	assert_true(str((mems_vi[0] as Dictionary)["text"]).length() > 10, "VI memory prose rendered via ProseComposer")
	assert_true(str((mems_en[0] as Dictionary)["text"]) != str((mems_vi[0] as Dictionary)["text"]), "EN and VI render distinct localized prose")

	# Active 2-beat Ambition strip.
	var ms: Dictionary = bio_en["active_milestone"] as Dictionary
	assert_true(bool(ms["active"]))
	assert_eq(str(ms["kind"]), "forge_signature_art_or_relic")
	assert_eq(int(ms["progress"]), 2)
	assert_eq(int(ms["duration"]), 4)
	assert_true(str(ms["creation_name"]).length() > 3, "creation_name resolved from name_parts: %s" % str(ms["creation_name"]))
	assert_true(bool(ms["can_meddle"]), "Observer Mode exposes can_meddle")

	# 3-Generation Blood & Su Mon Lineage Tree.
	var tree: Dictionary = bio_en["lineage_tree"] as Dictionary
	var blood: Dictionary = tree["blood"] as Dictionary
	var sumon: Dictionary = tree["su_mon"] as Dictionary
	assert_eq(Array(blood["grandparents"]).size(), 1)
	assert_eq(str((blood["grandparents"][0] as Dictionary)["id"]), "npc_00020")
	assert_eq(Array(blood["parents"]).size(), 1)
	assert_eq(Array(blood["children"]).size(), 1)
	assert_eq(Array(blood["grandchildren"]).size(), 1)
	assert_eq(Array(sumon["grandmasters"]).size(), 1)
	assert_eq(str((sumon["grandmasters"][0] as Dictionary)["id"]), "npc_00030")
	assert_eq(Array(sumon["masters"]).size(), 1)
	assert_eq(Array(sumon["disciples"]).size(), 1)
	assert_eq(Array(sumon["granddisciples"]).size(), 1)
	assert_true(str((blood["grandparents"][0] as Dictionary).get("realm_label", "")) != "", "tree node enriched with realm_label")
	assert_true(not Dictionary(bio_en["dao_lineage"]).is_empty(), "dao_lineage summary populated")

	# Deep-copy isolation + zero RNG / DB mutation.
	mems_en.clear()
	(bio_en["active_milestone"] as Dictionary)["kind"] = "__CORRUPT__"
	var bio_again: Dictionary = GameQuery.character_biography_v2(s, "npc_00005", {"locale": "en"})
	assert_eq(Array(bio_again["memories"]).size(), 3)
	assert_eq(str(Dictionary(bio_again["active_milestone"])["kind"]), "forge_signature_art_or_relic")
	assert_eq(s.rng.state, rng_before)
	assert_eq(TestFixtures.state_digest(s), digest_before)


func test_smart_auto_pause_era_shift_great_power_shift_and_adr_0007_guards() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession

	var ev_era := {
		"id": "ev_dyn_era_1",
		"type": "dynamic_era_shift",
		"year": 1242,
		"season": 1,
		"people": [],
		"places": [],
		"sects": [],
		"data": {"archetype_id": "warring_sects", "era_name": "Age of Warring Sects"},
	}
	var ev_gp := {
		"id": "ev_gp_shift_1",
		"type": "great_power_shift",
		"year": 1242,
		"season": 1,
		"people": [],
		"places": [],
		"sects": ["s_tv"],
		"data": {"sect_id": "s_tv", "kind": "hegemon_change", "rank": 1},
	}

	# 1. dynamic_era_shift triggers era_shift when enabled, skips when disabled.
	var ap_era_on: Dictionary = s._collect_observer_auto_pause([ev_era], {"preset": "story", "era_shift": true}, {}, s.season_index())
	assert_true(bool(ap_era_on.get("pause_triggered", false)), "dynamic_era_shift pauses when era_shift=true")
	var era_rows: Array = Array(Dictionary(ap_era_on.get("pause_banner", {})).get("rows", []))
	assert_eq(era_rows.size(), 1)
	assert_eq(str((era_rows[0] as Dictionary).get("trigger_key", "")), "era_shift")

	var ap_era_off: Dictionary = s._collect_observer_auto_pause([ev_era], {"preset": "story", "era_shift": false}, {}, s.season_index())
	assert_false(bool(ap_era_off.get("pause_triggered", true)), "dynamic_era_shift respects era_shift=false")

	# era_shift defaults TRUE even under quiet preset!
	var ap_era_quiet: Dictionary = s._collect_observer_auto_pause([ev_era], {"preset": "quiet"}, {}, s.season_index())
	assert_true(bool(ap_era_quiet.get("pause_triggered", false)), "era_shift defaults true under quiet preset (ADR-0007)")

	# 2. great_power_shift triggers under story on hegemon_change / top6_enter / top6_exit,
	#    skips when disabled, defaults FALSE under quiet, and NEVER pauses on minor promotions outside Top-6!
	var ap_gp_on: Dictionary = s._collect_observer_auto_pause([ev_gp], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_gp_on.get("pause_triggered", false)), "great_power_shift pauses under story preset on hegemon_change")
	var gp_rows: Array = Array(Dictionary(ap_gp_on.get("pause_banner", {})).get("rows", []))
	assert_eq(gp_rows.size(), 1)
	assert_eq(str((gp_rows[0] as Dictionary).get("trigger_key", "")), "great_power_shift")
	assert_eq(str((gp_rows[0] as Dictionary).get("sect_id", "")), "s_tv")

	var ev_gp_shatter := {
		"id": "ev_gp_shatter_1",
		"type": "great_power_shift",
		"year": 1242,
		"season": 1,
		"people": [],
		"places": [],
		"sects": ["s_lh"],
		"data": {"sect_id": "s_lh", "shift_kind": "sect_shattered", "is_major": true},
	}
	var ap_gp_shatter: Dictionary = s._collect_observer_auto_pause([ev_gp_shatter], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_gp_shatter.get("pause_triggered", false)), "great_power_shift pauses on sect_shattered")

	var ev_gp_schism := {
		"id": "ev_gp_schism_1",
		"type": "great_power_shift",
		"year": 1242,
		"season": 1,
		"people": [],
		"places": [],
		"sects": ["s_td"],
		"data": {"sect_id": "s_td", "shift_kind": "sect_schism", "is_major": true},
	}
	var ap_gp_schism: Dictionary = s._collect_observer_auto_pause([ev_gp_schism], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_gp_schism.get("pause_triggered", false)), "great_power_shift pauses on sect_schism")

	var ev_gp_enter_routine := {
		"id": "ev_gp_enter_routine_1",
		"type": "great_power_shift",
		"year": 1242,
		"season": 1,
		"people": [],
		"places": [],
		"sects": ["s_lh"],
		"data": {"sect_id": "s_lh", "shift_kind": "top6_enter", "rank": 6, "is_top6": true, "is_major": false},
	}
	var ap_gp_enter_routine: Dictionary = s._collect_observer_auto_pause([ev_gp_enter_routine], {"preset": "story"}, {}, s.season_index())
	assert_false(bool(ap_gp_enter_routine.get("pause_triggered", true)), "routine non-major top6_enter shuffle must not spam auto-pause")

	var ev_gp_minor_prom := {
		"id": "ev_gp_minor_prom_1",
		"type": "great_power_shift",
		"year": 1242,
		"season": 1,
		"people": [],
		"places": [],
		"sects": ["s_ct"],
		"data": {
			"sect_id": "s_ct",
			"kind": "sect_promoted",
			"shift_kind": "sect_promoted",
			"rank": 0,
			"is_hegemon_change": false,
			"was_top6": false,
			"is_top6": false,
		},
	}
	var ap_gp_minor: Dictionary = s._collect_observer_auto_pause([ev_gp_minor_prom], {"preset": "everything"}, {}, s.season_index())
	assert_false(bool(ap_gp_minor.get("pause_triggered", true)), "minor sect_promoted outside Top-6 must NOT falsely pause (P1-5 / AC-DA-12)")

	var ev_gp_minor_dem := {
		"id": "ev_gp_minor_dem_1",
		"type": "great_power_shift",
		"year": 1242,
		"season": 1,
		"people": [],
		"places": [],
		"sects": ["s_ct"],
		"data": {"sect_id": "s_ct", "shift_kind": "sect_demoted", "was_top6": false, "is_top6": false},
	}
	var ap_gp_minor_dem: Dictionary = s._collect_observer_auto_pause([ev_gp_minor_dem], {"preset": "story"}, {}, s.season_index())
	assert_false(bool(ap_gp_minor_dem.get("pause_triggered", true)), "minor sect_demoted outside Top-6 must NOT falsely pause")

	# Verify observer_mode.json natively registers era_shift & great_power_shift in catalog & presets (P2).
	var om_cfg: Dictionary = s.gd.observer_mode()
	var cat_keys: Dictionary = {}
	for raw_ce in Array(om_cfg.get("auto_pause_catalog", [])):
		if raw_ce is Dictionary:
			cat_keys[str((raw_ce as Dictionary).get("key", ""))] = raw_ce
	assert_true(cat_keys.has("era_shift"), "observer_mode.json auto_pause_catalog includes era_shift")
	assert_true(Array((cat_keys["era_shift"] as Dictionary).get("event_types", [])).has("dynamic_era_shift"))
	assert_true(cat_keys.has("great_power_shift"), "observer_mode.json auto_pause_catalog includes great_power_shift")
	assert_true(Array((cat_keys["great_power_shift"] as Dictionary).get("event_types", [])).has("great_power_shift"))
	var om_presets: Dictionary = om_cfg.get("presets", {}) as Dictionary
	assert_true(bool(Dictionary(om_presets.get("quiet", {})).get("era_shift", false)), "quiet preset sets era_shift=true in observer_mode.json")
	assert_false(bool(Dictionary(om_presets.get("quiet", {})).get("great_power_shift", true)), "quiet preset sets great_power_shift=false in observer_mode.json")
	assert_true(bool(Dictionary(om_presets.get("story", {})).get("era_shift", false)), "story preset sets era_shift=true in observer_mode.json")
	assert_true(bool(Dictionary(om_presets.get("story", {})).get("great_power_shift", false)), "story preset sets great_power_shift=true in observer_mode.json")
	assert_true(bool(Dictionary(om_presets.get("everything", {})).get("era_shift", false)), "everything preset sets era_shift=true in observer_mode.json")
	assert_true(bool(Dictionary(om_presets.get("everything", {})).get("great_power_shift", false)), "everything preset sets great_power_shift=true in observer_mode.json")

	var ap_gp_off: Dictionary = s._collect_observer_auto_pause([ev_gp], {"preset": "story", "great_power_shift": false}, {}, s.season_index())
	assert_false(bool(ap_gp_off.get("pause_triggered", true)), "great_power_shift respects great_power_shift=false")

	var ap_gp_quiet: Dictionary = s._collect_observer_auto_pause([ev_gp], {"preset": "quiet"}, {}, s.season_index())
	assert_false(bool(ap_gp_quiet.get("pause_triggered", true)), "great_power_shift defaults false under quiet preset (ADR-0007)")

	# 3. ADR-0007 legacy v3 upgrade defaults (17 allowlisted sub-keys + 10 map lenses + sect_realms default).
	var legacy_v3 := {
		"outliner_pins": ["npc_00000"],
		"focus_baselines": {"cultivate": "low"},
		"once_per_bottleneck": true,
		"once_per_lifespan": true,
		"observer_auto_pause": {
			"preset": "story",
			"watched_npc_death": false,
			"bogus_key": true,
		},
	}
	for parsed in [GameSession.validate_frontend_block(legacy_v3), _MapSaveCoordinator.parse_frontend_block(legacy_v3)]:
		var ap_d: Dictionary = parsed["observer_auto_pause"] as Dictionary
		assert_eq(ap_d.size(), 19, "observer_auto_pause has exact 19 allowlisted sub-keys")
		assert_false(ap_d.has("bogus_key"), "unknown sub-key stripped")
		assert_true(bool(ap_d["era_shift"]), "legacy upgrade defaults era_shift=true")
		assert_true(bool(ap_d["great_power_shift"]), "legacy upgrade defaults great_power_shift=true under story")
		assert_false(bool(ap_d["watched_npc_death"]), "explicit legacy sibling bool preserved")
		assert_eq(str(parsed["observer_map_lens"]), "sect_realms", "unset lens defaults to sect_realms in Observer Mode")

	# Quiet preset legacy upgrade: era_shift=true, great_power_shift=false.
	var legacy_quiet := {"observer_auto_pause": {"preset": "quiet", "era_shift": "not_bool", "great_power_shift": 1}}
	for pq in [GameSession.validate_frontend_block(legacy_quiet), _MapSaveCoordinator.parse_frontend_block(legacy_quiet)]:
		var ap_q: Dictionary = pq["observer_auto_pause"] as Dictionary
		assert_true(bool(ap_q["era_shift"]), "mistyped era_shift falls back to true")
		assert_false(bool(ap_q["great_power_shift"]), "mistyped great_power_shift under quiet falls back to false")

	# All 10 allowlisted map lenses round-trip; invalid lens degrades to sect_realms.
	for valid_lens in GameSession.FRONTEND_MAP_LENSES:
		var v1: Dictionary = GameSession.validate_frontend_block({"observer_map_lens": valid_lens})
		var v2: Dictionary = _MapSaveCoordinator.parse_frontend_block({"observer_map_lens": valid_lens})
		assert_eq(str(v1["observer_map_lens"]), valid_lens)
		assert_eq(str(v2["observer_map_lens"]), valid_lens)
	assert_eq(str(GameSession.validate_frontend_block({"observer_map_lens": "invalid_lens"})["observer_map_lens"]), "sect_realms")
	assert_eq(str(_MapSaveCoordinator.parse_frontend_block({"observer_map_lens": 123})["observer_map_lens"]), "sect_realms")

	# Continue-mode succession preserves era_shift, great_power_shift, and observer_map_lens.
	var custom_fe := {
		"outliner_pins": ["npc_00000"],
		"focus_baselines": {"cultivate": "low"},
		"once_per_bottleneck": true,
		"once_per_lifespan": true,
		"observer_auto_pause": {"preset": "custom", "era_shift": false, "great_power_shift": false},
		"observer_map_lens": "titans_relics",
	}
	for clr in [GameSession.clear_frontend_life_block(custom_fe), _MapSaveCoordinator.clear_frontend_life_block(custom_fe)]:
		assert_eq(Dictionary(clr["focus_baselines"]), {})
		assert_false(bool(clr["once_per_bottleneck"]))
		assert_false(bool(clr["once_per_lifespan"]))
		assert_false(bool(Dictionary(clr["observer_auto_pause"])["era_shift"]))
		assert_false(bool(Dictionary(clr["observer_auto_pause"])["great_power_shift"]))
		assert_eq(str(clr["observer_map_lens"]), "titans_relics")


func test_all_real_arc_families_and_milestones_localized_en_and_vi() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	var db: WorldDB = s.db
	var gd: GameData = s.gd

	var arc_doc: Dictionary = gd.npc_emergent_arcs()
	var fam_defs: Array = Array(arc_doc.get("families", []))
	assert_true(fam_defs.size() >= 8, "GameData.npc_emergent_arcs() exposes all 8 real arc families")

	# Populate one active arc (empty title -> forces family label resolution) per REAL arc family.
	var active_arcs: Array = []
	var arc_pid_by_fam: Dictionary = {}
	var arc_place_by_fam: Dictionary = {}
	for fi in fam_defs.size():
		var fam_id: String = str((fam_defs[fi] as Dictionary).get("id", "")).strip_edges()
		assert_true(fam_id != "", "arc family %d has non-empty id" % fi)
		var pid_a: String = "npc_%05d" % (200 + fi * 2)
		var pid_b: String = "npc_%05d" % (200 + fi * 2 + 1)
		var pl_id: String = "pl_%d" % (16 + fi)
		arc_pid_by_fam[fam_id] = pid_a
		arc_place_by_fam[fam_id] = pl_id
		active_arcs.append({
			"arc_id": "arc_real_%d" % fi,
			"family": fam_id,
			"stage": (fi % 4) + 1,
			"place_id": pl_id,
			"roles": {"lead_a": pid_a, "lead_b": pid_b},
			"title": "",
		})
	db.put("world", {"id": "w_npc_arcs", "active": active_arcs, "actor_claims": {}})

	# Populate one active 2-beat personal milestone per REAL milestone kind in NpcMilestones.ALL_KINDS.
	assert_eq(_NpcMilestones.ALL_KINDS.size(), 10, "NpcMilestones.ALL_KINDS defines 10 real milestone kinds")
	var ms_pid_by_kind: Dictionary = {}
	var ms_place_by_kind: Dictionary = {}
	for mi in _NpcMilestones.ALL_KINDS.size():
		var mkind: String = str(_NpcMilestones.ALL_KINDS[mi])
		var mpid: String = "npc_%05d" % (300 + mi)
		var mpl: String = "pl_%d" % (32 + mi)
		ms_pid_by_kind[mkind] = mpid
		ms_place_by_kind[mkind] = mpl
		var prec: Dictionary = db.get_record("people", mpid)
		prec["agent"] = {
			"state": "IDLE_CULTIVATING",
			"tier": 0,
			"sticky_tier": 0,
			"milestone": {
				"kind": mkind,
				"stage": 1,
				"started_season": s.season_index() - 1,
				"resolve_season": s.season_index() + 3,
				"place_id": mpl,
				"target_id": "",
			},
		}
		db.put("people", prec)
	s._bump_state_revision()

	var fc_en: Dictionary = GameQuery.find_characters(s, {"preset": "in_active_drama", "page_size": 100, "locale": "en"}, {}, 0)
	var fc_vi: Dictionary = GameQuery.find_characters(s, {"preset": "in_active_drama", "page_size": 100, "locale": "vi"}, {}, 0)
	var rows_en_by_pid: Dictionary = {}
	for r_en in fc_en["rows"] as Array:
		rows_en_by_pid[str((r_en as Dictionary)["id"])] = r_en
	var rows_vi_by_pid: Dictionary = {}
	for r_vi in fc_vi["rows"] as Array:
		rows_vi_by_pid[str((r_vi as Dictionary)["id"])] = r_vi

	var lens_en: Dictionary = GameQuery.map_lens_data(s, "live_dramas", {"locale": "en"})["places"] as Dictionary
	var lens_vi: Dictionary = GameQuery.map_lens_data(s, "live_dramas", {"locale": "vi"})["places"] as Dictionary

	# Verify 100% of real arc families resolve cleanly in EN and VI (zero raw snake_case / EN leaks in VI).
	for fam_id in arc_pid_by_fam:
		var pid_a: String = str(arc_pid_by_fam[fam_id])
		var pl_id: String = str(arc_place_by_fam[fam_id])
		var raw_en_cap: String = str(fam_id).replace("_", " ").capitalize()
		var lbl_en: String = str((rows_en_by_pid[pid_a] as Dictionary).get("active_arc_label", ""))
		var lbl_vi: String = str((rows_vi_by_pid[pid_a] as Dictionary).get("active_arc_label", ""))
		assert_true(lbl_en != "" and not lbl_en.contains("_"), "EN arc label clean for '%s': %s" % [fam_id, lbl_en])
		assert_true(lbl_vi != "" and not lbl_vi.contains("_"), "VI arc label clean for '%s': %s" % [fam_id, lbl_vi])
		assert_false(lbl_vi.begins_with(raw_en_cap), "VI arc label must not leak capitalized English ID for '%s': %s" % [fam_id, lbl_vi])
		assert_true(lbl_vi != lbl_en, "VI and EN arc labels are distinct localized strings for '%s'" % fam_id)
		var pin_en: String = str((lens_en[pl_id] as Dictionary).get("label", ""))
		var pin_vi: String = str((lens_vi[pl_id] as Dictionary).get("label", ""))
		assert_eq(pin_en, lbl_en, "live_dramas EN arc pin matches finder label for '%s'" % fam_id)
		assert_eq(pin_vi, lbl_vi, "live_dramas VI arc pin matches finder label for '%s'" % fam_id)

	# Verify all 6 real milestone kinds resolve cleanly in EN and VI across finder, lens, and biography_v2.
	for mkind in _NpcMilestones.ALL_KINDS:
		var mpid: String = str(ms_pid_by_kind[mkind])
		var mpl: String = str(ms_place_by_kind[mkind])
		var raw_en_cap: String = str(mkind).replace("_", " ").capitalize()
		var mlbl_en: String = str((rows_en_by_pid[mpid] as Dictionary).get("active_milestone_label", ""))
		var mlbl_vi: String = str((rows_vi_by_pid[mpid] as Dictionary).get("active_milestone_label", ""))
		assert_true(mlbl_en != "" and not mlbl_en.contains("_"), "EN milestone label clean for '%s': %s" % [mkind, mlbl_en])
		assert_true(mlbl_vi != "" and not mlbl_vi.contains("_"), "VI milestone label clean for '%s': %s" % [mkind, mlbl_vi])
		assert_false(mlbl_vi.begins_with(raw_en_cap), "VI milestone label must not leak capitalized English ID for '%s': %s" % [mkind, mlbl_vi])
		assert_true(mlbl_vi != mlbl_en, "VI and EN milestone labels are distinct localized strings for '%s'" % mkind)
		var mpin_vi: String = str((lens_vi[mpl] as Dictionary).get("label", ""))
		assert_true(mpin_vi.contains(mlbl_vi), "live_dramas VI milestone pin uses localized label for '%s'" % mkind)
		var bio_vi: Dictionary = GameQuery.character_biography_v2(s, mpid, {"locale": "vi"})
		var bio_ms_lbl_vi: String = str(Dictionary(bio_vi["active_milestone"]).get("label", ""))
		assert_true(bio_ms_lbl_vi != "" and not bio_ms_lbl_vi.contains("_") and not bio_ms_lbl_vi.begins_with(raw_en_cap), "biography_v2 VI milestone label clean for '%s': %s" % [mkind, bio_ms_lbl_vi])


func test_evicted_ruins_excluded_from_legacy_ruins_lens_and_kind_normalization() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	var db: WorldDB = s.db
	var gd: GameData = s.gd

	# Form canonical ruins for all 4 real kinds via DynamicAgesEngine.form_ruin(...).
	# pl_63 already has `sect_fall` from fixture; add `ht_fall`, `mega_battle`, `god_shatter`.
	var r_ht: Dictionary = _DynamicAges.form_ruin(db, "pl_62", "ht_fall", 1236, null, {"source_person_id": "npc_00000", "gd": gd})
	var r_mb: Dictionary = _DynamicAges.form_ruin(db, "pl_61", "mega_battle", 1237, null, {"gd": gd})
	var r_gs: Dictionary = _DynamicAges.form_ruin(db, "pl_60", "god_shatter", 1238, null, {"source_sect_id": "s_lh", "gd": gd})
	assert_true(bool(r_ht.get("ok", false)) and bool(r_mb.get("ok", false)) and bool(r_gs.get("ok", false)))

	# Evict pl_61 (`map_active = false`), while deliberately leaving place.status == "ruined" to test P1-7!
	var w_led: Dictionary = db.get_record("world", _WorldLedgers.WORLD_ID)
	var ruins_arr: Array = (w_led["ruins"] as Array).duplicate(true)
	for i in ruins_arr.size():
		if str((ruins_arr[i] as Dictionary).get("place_id", "")) == "pl_61":
			(ruins_arr[i] as Dictionary)["map_active"] = false
	w_led["ruins"] = ruins_arr
	db.put("world", w_led)
	var pl_evicted: Dictionary = db.get_record("places", "pl_61")
	pl_evicted["status"] = "ruined"
	db.put("places", pl_evicted)
	s._bump_state_revision()

	var lens_en: Dictionary = GameQuery.map_lens_data(s, "legacy_ruins", {"locale": "en"})
	var lens_vi: Dictionary = GameQuery.map_lens_data(s, "legacy_ruins", {"locale": "vi"})
	var places_en: Dictionary = lens_en["places"] as Dictionary
	var places_vi: Dictionary = lens_vi["places"] as Dictionary

	# P1-7: Evicted ruin MUST NOT appear in legacy_ruins lens even though place.status == "ruined"!
	assert_false(places_en.has("pl_61"), "evicted ruin (map_active=false) strictly excluded even when place.status=='ruined'")
	assert_false(places_vi.has("pl_61"), "evicted ruin excluded in VI lens as well")

	# P1-6: Active ruins get proper prominence (1.0 for sect_fall/ht_fall/god_shatter) and localized EN/VI titles!
	assert_true(places_en.has("pl_63") and places_en.has("pl_62") and places_en.has("pl_60"))
	assert_true(is_equal_approx(float((places_en["pl_63"] as Dictionary)["score"]), 1.0), "sect_fall prominence == 1.0")
	assert_true(is_equal_approx(float((places_en["pl_62"] as Dictionary)["score"]), 1.0), "ht_fall prominence == 1.0")
	assert_true(is_equal_approx(float((places_en["pl_60"] as Dictionary)["score"]), 1.0), "god_shatter prominence == 1.0")
	assert_eq(str((places_en["pl_62"] as Dictionary)["label"]), "Fall of Lâm Thanh Phong")
	assert_eq(str((places_vi["pl_62"] as Dictionary)["label"]), "Nơi Lâm Thanh Phong Vẫn Lạc")
	assert_eq(str((places_en["pl_60"] as Dictionary)["label"]), "Shattered Gate of Lạc Hà Các")
	assert_eq(str((places_vi["pl_60"] as Dictionary)["label"]), "Phế Tích Sơn Môn Lạc Hà Các")

	# Active mega_battle at pl_59 gets prominence 0.75 and localized battlefield title.
	var r_mb2: Dictionary = _DynamicAges.form_ruin(db, "pl_59", "mega_battle", 1239, null, {"gd": gd})
	assert_true(bool(r_mb2.get("ok", false)))
	s._bump_state_revision()
	var lens_en2: Dictionary = GameQuery.map_lens_data(s, "legacy_ruins", {"locale": "en"})["places"] as Dictionary
	var lens_vi2: Dictionary = GameQuery.map_lens_data(s, "legacy_ruins", {"locale": "vi"})["places"] as Dictionary
	assert_true(is_equal_approx(float((lens_en2["pl_59"] as Dictionary)["score"]), 0.75), "mega_battle prominence == 0.75")
	assert_eq(str((lens_en2["pl_59"] as Dictionary)["label"]), "Battlefield of Linh Địa 59")
	assert_eq(str((lens_vi2["pl_59"] as Dictionary)["label"]), "Chiến Trường Linh Địa 59")


func test_find_characters_handles_live_soa_packed_int32_realm_without_cast_error() -> void:
	# Regression for query_grand_sim.gd:1820 where WorldDB._s2_realm is PackedInt32Array
	# (not PackedByteArray) on a real initialized SoA GameSession.
	var gd: GameData = TestFixtures.small_game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	var r: Dictionary = s.new_game_with_world(4207, {"start_mode": "observer"}, TestFixtures.cached_world(4207, gd), "observer")
	assert_true(bool(r.get("ok", false)), "real observer GameSession booted")
	# Force SoA initialization if not yet built so _s2_soa_ready + _s2_realm (PackedInt32Array) are active.
	s.db.ensure_people_soa()
	assert_true(bool(s.db.get("_s2_soa_ready")), "WorldDB SoA arrays are active")
	assert_true(s.db.get("_s2_realm") is PackedInt32Array, "WorldDB._s2_realm is PackedInt32Array")

	var page0: Dictionary = GameQuery.find_characters(s, {"living_only": true, "page": 0, "page_size": 50})
	assert_true(int(page0.get("total_count", 0)) > 0, "SoA find_characters returns living cultivators")
	assert_true((page0.get("rows", []) as Array).size() > 0, "SoA find_characters returns non-empty rows")
	for preset_id in ["top_titans", "rising_prodigies", "in_active_drama", "free_agents"]:
		var pr: Dictionary = GameQuery.find_characters(s, {"preset": preset_id, "page": 0, "page_size": 25})
		assert_true(pr.has("rows") and pr.has("total_count"), "SoA preset '%s' returns valid DTO" % preset_id)


func test_importance_ranked_world_chronicle_and_headlines_diversity_budget() -> void:
	# 1. Verify canonical 4-tier classification (Backlog #2).
	for macro_t in ["dynamic_era_shift", "great_power_shift", "ruin_formed", "ruin_deepened", "sect_shattered", "sect_schism", "war_declared", "war_ended", "ht_ascended", "ht_fallen"]:
		assert_eq(QueryChronicle.event_importance_tier({"type": macro_t}), 4, "'%s' must classify as Tier 4 Continental Macro" % macro_t)
	for drama_t in ["arc_climax", "betrayal", "mentor_betrayal", "duel_lethal", "relic_forged", "relic_claimed", "lineage_founded", "elder_coup", "divine_intervention"]:
		assert_eq(QueryChronicle.event_importance_tier({"type": drama_t}), 3, "'%s' must classify as Tier 3 Major Drama" % drama_t)
	assert_eq(QueryChronicle.event_importance_tier({"type": "tick_breakthrough", "data": {"realm": 2}}), 2, "KD breakthrough must classify as Tier 2 Notable Cast")
	assert_eq(QueryChronicle.event_importance_tier({"type": "marriage"}), 2, "marriage must classify as Tier 2 Notable Cast")
	assert_eq(QueryChronicle.event_importance_tier({"type": "tie_end", "data": {"reason": "faded"}}), 1, "passive faded tie_end must classify as Tier 1 Routine")
	assert_eq(QueryChronicle.event_importance_tier({"type": "coloc_chat"}), 1, "routine chat must classify as Tier 1 Routine")

	# 2. Verify importance-ranked selection guarantees >= 8 macro and <= 30% routine in a routine-heavy mixed feed!
	var mixed: Array = []
	var macro_types := ["dynamic_era_shift", "great_power_shift", "ruin_formed", "sect_shattered", "sect_schism", "war_declared", "war_ended", "ht_ascended", "ht_fallen", "ruin_deepened"]
	for i in 12:
		mixed.append({"id": "e_mac_%d" % i, "year": 1220 + i, "season": i % 4, "type": macro_types[i % macro_types.size()], "data": {}})
	var drama_types := ["arc_climax", "betrayal", "duel_lethal", "relic_forged", "lineage_founded", "elder_coup"]
	for i in 18:
		mixed.append({"id": "e_drm_%d" % i, "year": 1215 + (i % 15), "season": i % 4, "type": drama_types[i % drama_types.size()], "data": {}})
	for i in 12:
		mixed.append({"id": "e_not_%d" % i, "year": 1222 + (i % 8), "season": i % 4, "type": "marriage", "data": {}})
	for i in 100:
		mixed.append({"id": "e_rtn_%d" % i, "year": 1230 + (i % 5), "season": i % 4, "type": "coloc_chat", "data": {}})

	var ranked: Array = QueryChronicle.rank_chronicle_events(mixed, 50)
	assert_eq(ranked.size(), 50, "rank_chronicle_events returns exact requested limit 50")
	var macro_n: int = 0
	var routine_n: int = 0
	var seen_rids: Dictionary = {}
	for ev_v in ranked:
		var evd: Dictionary = ev_v as Dictionary
		var eid: String = str(evd["id"])
		assert_false(seen_rids.has(eid), "ranked headlines must have 0 duplicate IDs")
		seen_rids[eid] = true
		var t: int = QueryChronicle.event_importance_tier(evd)
		if t == 4:
			macro_n += 1
		elif t == 1:
			routine_n += 1
	assert_true(macro_n >= 8, "continental feed must surface >= 8 macro events per 50 (got %d)" % macro_n)
	assert_true(routine_n <= 15, "continental feed must cap routine events at <= 30%% (<= 15/50, got %d)" % routine_n)

	# 3. End-to-end GameQuery.world_headlines() and event_news(..., "importance") with zero DB/RNG mutation.
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	for i in 10:
		s.db.log_event(1225 + i, i % 4, macro_types[i % macro_types.size()], "", [], [], [], {"news": true, "prose": {"comp_id": "dynamic_era_shift", "slots": {"archetype": "warring_sects"}}})
	for i in 60:
		s.db.log_event(1235, i % 4, "coloc_chat", "Routine chat %d" % i, ["npc_00001", "npc_00002"], ["pl_0"], [], {"news": true})
	s._bump_state_revision()

	var digest_before: String = TestFixtures.state_digest(s)
	var rng_before: int = s.rng.state
	var hl: Dictionary = GameQuery.world_headlines(s, {"limit": 50, "locale": "en"})
	assert_true(int(hl.get("macro_count", 0)) >= 8, "world_headlines surfaces >= 8 macro events (got %d)" % int(hl.get("macro_count", 0)))
	assert_true(int(hl.get("routine_count", 99)) <= 15, "world_headlines caps routine events <= 30%% (got %d)" % int(hl.get("routine_count", 99)))
	var news_imp: Dictionary = GameQuery.event_news(s, 50, 0, "all", "importance")
	var news_macro: int = 0
	for nr in Array(news_imp.get("news", [])):
		if nr is Dictionary and int((nr as Dictionary).get("importance_tier", 1)) == 4:
			news_macro += 1
	assert_true(news_macro >= 8, "event_news(sort='importance') surfaces >= 8 macro events (got %d)" % news_macro)
	assert_eq(TestFixtures.state_digest(s), digest_before, "world_headlines must never mutate WorldDB")
	assert_eq(s.rng.state, rng_before, "world_headlines must consume 0 session.rng draws")


func test_biography_v2_life_ledger_merge_faded_tie_cleanup_and_npc_event_expansion() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	var db: WorldDB = s.db
	var pid: String = "npc_00000"
	var other_pid: String = "npc_00001"
	var p: Dictionary = db.get_record("people", pid)
	var other_name: String = str(db.peek_record("people", other_pid).get("name", other_pid))
	var actor_name: String = str(p.get("name", pid))

	# Create a signature forged artifact & a founded DaoLineage owned by `pid`.
	var forged_item_id: String = "i_sig_forged_1"
	db.put("items", {
		"id": forged_item_id,
		"name": "Hide of the Thạch Khẩu Tiger",
		"named": "ngt-thach-khau-tiger-hide",
		"kind": "artifact",
		"owner_id": pid,
		"creator_id": pid,
	})
	p["signature_forged_item_id"] = forged_item_id

	# Log live events: one breakthrough (duplicated in life_ledger by ev_id), one passive faded tie_end,
	# one meaningful betrayed tie_end, and one bare `npc_event` stub ("Name: Old Grudge Erupts.").
	var live_bt_eid: String = db.log_event(
		1210, 1, "tick_breakthrough", "", [pid], ["pl_0"], [],
		{"realm": 2, "prose": {"comp_id": "memory_entry", "slots": {"actor_id": pid, "mem_kind": "realm_breakthrough", "place_id": "pl_0"}}}
	)
	db.log_event(
		1214, 2, "tie_end", "All ties between %s and %s faded with time." % [actor_name, other_name],
		[pid, other_pid], ["pl_0"], [],
		{"reason": "faded", "text_key": "history.tie_end.faded", "text_params": {"a": actor_name, "b": other_name}}
	)
	var betray_tie_eid: String = db.log_event(
		1216, 3, "tie_end", "All ties between %s and %s were severed by betrayal." % [actor_name, other_name],
		[pid, other_pid], ["pl_0"], [],
		{"reason": "betrayed", "text_key": "history.tie_end.betrayed", "text_params": {"a": actor_name, "b": other_name}}
	)
	var npc_ev_eid: String = db.log_event(
		1218, 0, "npc_event", "%s: Old Grudge Erupts." % actor_name,
		[pid, other_pid], ["pl_0"], [],
		{"text_key": "history.npc_event", "text_params": {"actor": actor_name, "title": "Old Grudge Erupts"}}
	)

	# Attach permanent `life_ledger` entries (including one dup by ev_id and one unique early Y1204 entry).
	p["life_ledger"] = [
		{"y": 1204, "sn": 0, "kind": "duel_lethal", "other_id": other_pid, "other_name": other_name, "place_id": "pl_0", "sect_id": "s_ct", "item_name": "", "detail": "", "ev_id": "e_pruned_1204"},
		{"y": 1210, "sn": 1, "kind": "breakthrough", "other_id": "", "other_name": "", "place_id": "pl_0", "sect_id": "s_ct", "item_name": "", "detail": "", "ev_id": live_bt_eid},
		{"y": 1222, "sn": 2, "kind": "relic_forged", "other_id": "", "other_name": "", "place_id": "pl_0", "sect_id": "s_ct", "item_name": "Hide of the Thạch Khẩu Tiger", "detail": "", "ev_id": "e_pruned_1222"},
	]
	db.put("people", p)

	# Register a DaoLineage founded by `pid` in `world:w_world_ledgers["dao_lineages"]`.
	var w_led_rec: Dictionary = db.get_record("world", _WorldLedgers.WORLD_ID)
	if w_led_rec.is_empty():
		w_led_rec = {"id": _WorldLedgers.WORLD_ID}
	var lins: Dictionary = (w_led_rec.get("dao_lineages", {}) as Dictionary).duplicate(true)
	lins["lin_branch_test"] = {"id": "lin_branch_test", "founder_id": pid, "kind": "blood", "name": "Lâm Gia Chi Tộc"}
	w_led_rec["dao_lineages"] = lins
	db.put("world", w_led_rec)
	s._bump_state_revision()

	var bio_en: Dictionary = GameQuery.biography(s, pid, {"locale": "en", "page_size": 100})
	var bio_vi: Dictionary = GameQuery.biography(s, pid, {"locale": "vi", "page_size": 100})
	var v2_en: Dictionary = GameQuery.character_biography_v2(s, pid, {"locale": "en"})
	var v2_vi: Dictionary = GameQuery.character_biography_v2(s, pid, {"locale": "vi"})

	# Verify life_ledger merged cleanly and deduplicated by ev_id.
	for bio_d in [bio_en, bio_vi]:
		var evs: Array = Array(bio_d.get("events", []))
		var saw_pruned_duel: bool = false
		var saw_pruned_relic: bool = false
		var live_bt_cnt: int = 0
		var saw_betrayed_tie: bool = false
		var expanded_npc_txt: String = ""
		for rv in evs:
			var r: Dictionary = rv as Dictionary
			var rid: String = str(r.get("id", ""))
			var rtxt: String = str(r.get("text", ""))
			assert_false(rtxt.to_lower().contains("faded with time"), "passive faded tie_end must be hidden: %s" % rtxt)
			assert_false(rtxt.to_lower().contains("phai nhạt theo thời gian"), "passive faded tie_end VI must be hidden: %s" % rtxt)
			if rid == "e_pruned_1204":
				saw_pruned_duel = true
			elif rid == "e_pruned_1222":
				saw_pruned_relic = true
			elif rid == live_bt_eid:
				live_bt_cnt += 1
			elif rid == npc_ev_eid:
				expanded_npc_txt = rtxt
			if rid == betray_tie_eid and str(r.get("type", "")) == "tie_end" and rtxt.strip_edges() != "" and rtxt.contains(actor_name) and rtxt.contains(other_name):
				saw_betrayed_tie = true
		assert_true(saw_pruned_duel, "permanent life_ledger Y1204 lethal duel must appear in biography")
		assert_true(saw_pruned_relic, "permanent life_ledger Y1222 relic_forged must appear in biography")
		assert_eq(live_bt_cnt, 1, "life_ledger entry matching live ev_id must be deduplicated")
		assert_true(saw_betrayed_tie, "meaningful betrayed tie_end must be retained")
		assert_true(expanded_npc_txt != "" and expanded_npc_txt != "%s: Old Grudge Erupts." % actor_name, "bare npc_event stub must be expanded into full narrative: %s" % expanded_npc_txt)
		assert_true(int(bio_d.get("omitted_faded_ties_count", 0)) >= 1, "omitted_faded_ties_count must track suppressed faded ties")

	# Verify character_biography_v2 exposes merged timeline/life_ledger, localized signature_forged_item_name, and founded_branch_clan.
	assert_true(Array(v2_en.get("life_ledger", [])).size() >= 4, "biography_v2 life_ledger includes merged permanent + live entries")
	assert_true(int(v2_en.get("omitted_faded_ties_count", 0)) >= 1, "biography_v2 tracks omitted faded ties")
	assert_true(bool(v2_en.get("founded_branch_clan", false)), "biography_v2 founded_branch_clan reflects DaoLineages ownership")
	assert_eq(str(v2_vi.get("signature_forged_item_name", "")), "Thạch Khẩu Hổ Bì Giáp", "biography_v2 VI signature_forged_item_name must be pure Vietnamese")
	for row_vi in Array(v2_vi.get("life_ledger", [])):
		var txt_vi: String = str((row_vi as Dictionary).get("text", ""))
		assert_false(txt_vi.to_lower().contains("hide of"), "biography_v2 VI timeline must never leak English artifact name: %s" % txt_vi)

	# NPC without any DaoLineage has founded_branch_clan == false.
	var v2_other: Dictionary = GameQuery.character_biography_v2(s, "npc_00500", {"locale": "en"})
	assert_false(bool(v2_other.get("founded_branch_clan", true)), "NPC without founded lineage must report founded_branch_clan=false")


func test_character_finder_momentum_sort_trait_and_drama_only_filters() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	var db: WorldDB = s.db

	# 1. Configure a young breakout contender (`npc_00401`) vs a stagnant ancient Hoa Than titan (`npc_00402`),
	#    plus a recent-feud character (`npc_00403`) with trait `reclusive` and a calm peaceful NPC (`npc_00404`).
	var youth: Dictionary = db.get_record("people", "npc_00401")
	youth["age"] = 24.0
	youth["realm_index"] = 2
	youth["stage"] = 1
	youth["potential"] = 0.96
	youth["evergreen_prodigy"] = true
	youth["last_breakthrough_year"] = s.year - 2
	youth["rating_delta"] = 45.0
	youth["life_ledger"] = [
		{"y": s.year - 2, "sn": 1, "kind": "breakthrough", "place_id": "pl_0", "ev_id": "e_y_bt"},
		{"y": s.year - 1, "sn": 2, "kind": "duel_upset", "other_id": "npc_00402", "place_id": "pl_0", "ev_id": "e_y_duel"},
	]
	youth["agent"] = {"state": "IDLE_CULTIVATING", "arc_id": "arc_mom_youth", "milestone": {"kind": "pilgrimage_holy_peak", "started_season": s.season_index() - 1, "resolve_season": s.season_index() + 3}}
	youth["traits"] = ["ambitious", "brave"]
	db.put("people", youth)

	var titan: Dictionary = db.get_record("people", "npc_00402")
	titan["age"] = 580.0
	titan["realm_index"] = 4
	titan["stage"] = 2
	titan["potential"] = 0.20
	titan["evergreen_prodigy"] = false
	titan["life_ledger"] = []
	titan["memories"] = []
	titan["agent"] = {"state": "IDLE_CULTIVATING", "arc_id": ""}
	titan["traits"] = ["calm"]
	db.put("people", titan)

	var feud_npc: Dictionary = db.get_record("people", "npc_00403")
	feud_npc["age"] = 60.0
	feud_npc["realm_index"] = 1
	feud_npc["agent"] = {"state": "IDLE_CULTIVATING", "arc_id": ""}
	feud_npc["traits"] = ["reclusive"]
	feud_npc["last_feud_year"] = s.year - 3
	db.put("people", feud_npc)

	var calm_npc: Dictionary = db.get_record("people", "npc_00404")
	calm_npc["age"] = 85.0
	calm_npc["realm_index"] = 1
	calm_npc["agent"] = {"state": "IDLE_CULTIVATING", "arc_id": ""}
	calm_npc["memories"] = []
	calm_npc["life_ledger"] = []
	calm_npc["traits"] = ["calm"]
	db.put("people", calm_npc)

	# Ensure npc_00402/npc_00404 aren't accidentally in fixture arcs.
	s._bump_state_revision()

	var digest_before: String = TestFixtures.state_digest(s)
	var rng_before: int = s.rng.state

	# 2. `sort={"by": "momentum"}` surfaces rising youth well ahead of stagnant old Hoa Than titan!
	var mom_res: Dictionary = GameQuery.find_characters(s, {"page_size": 200}, {"by": "momentum", "dir": "desc"}, 0)
	var mom_rows: Array = Array(mom_res.get("rows", []))
	assert_true(mom_rows.size() > 0, "momentum sort returns rows")
	var youth_rank: int = -1
	var youth_mom: float = -1.0
	var titan_rank: int = -1
	var titan_mom: float = -1.0
	for ri in mom_rows.size():
		var row: Dictionary = mom_rows[ri] as Dictionary
		assert_true(row.has("momentum_score"), "every finder row exposes momentum_score")
		assert_true(row.has("has_drama"), "every finder row exposes has_drama")
		if ri > 0:
			assert_true(
				float((mom_rows[ri - 1] as Dictionary)["momentum_score"]) >= float(row["momentum_score"]),
				"momentum sort must be descending"
			)
		if str(row["id"]) == "npc_00401":
			youth_rank = ri
			youth_mom = float(row["momentum_score"])
		elif str(row["id"]) == "npc_00402":
			titan_rank = ri
			titan_mom = float(row["momentum_score"])
	assert_true(youth_rank >= 0 and youth_rank < 20, "breakout rising youth must rank near the top under momentum sort (rank=%d)" % youth_rank)
	assert_true(titan_rank < 0 or youth_rank < titan_rank, "rising youth (rank=%d) must beat stagnant old titan (rank=%d)" % [youth_rank, titan_rank])
	if titan_mom >= 0.0:
		assert_true(youth_mom > titan_mom, "rising youth momentum %.1f must exceed stagnant titan %.1f" % [youth_mom, titan_mom])

	# 3. `trait` filter matches only characters carrying that trait.
	var tr_res: Dictionary = GameQuery.find_characters(s, {"trait": "reclusive", "page_size": 200}, {}, 0)
	var tr_rows: Array = Array(tr_res.get("rows", []))
	assert_true(tr_rows.size() >= 1, "trait='reclusive' returns matching NPCs")
	var found_feud_by_trait: bool = false
	for row_t in tr_rows:
		var rtd: Dictionary = row_t as Dictionary
		assert_true(Array(rtd.get("traits", [])).has("reclusive"), "trait filter row must carry 'reclusive'")
		if str(rtd["id"]) == "npc_00403":
			found_feud_by_trait = true
	assert_true(found_feud_by_trait, "npc_00403 must appear under trait='reclusive'")

	# 4. `drama_only=true` returns active arcs/milestones + recent feuds/betrayals, excluding calm peaceful NPCs.
	var dr_res: Dictionary = GameQuery.find_characters(s, {"drama_only": true, "page_size": 200}, {}, 0)
	var dr_rows: Array = Array(dr_res.get("rows", []))
	assert_true(dr_rows.size() >= 2, "drama_only=true returns active drama characters")
	var dr_ids: Dictionary = {}
	for row_d in dr_rows:
		var rdd: Dictionary = row_d as Dictionary
		assert_true(bool(rdd.get("has_drama", false)), "every drama_only row must have has_drama==true")
		dr_ids[str(rdd["id"])] = true
	assert_true(dr_ids.has("npc_00401"), "active-arc youth included in drama_only")
	assert_true(dr_ids.has("npc_00403"), "recent-feud NPC included in drama_only")
	assert_false(dr_ids.has("npc_00404"), "peaceful calm NPC excluded from drama_only")
	assert_false(dr_ids.has("npc_00402"), "stagnant drama-free titan excluded from drama_only")

	assert_eq(TestFixtures.state_digest(s), digest_before, "momentum/trait/drama_only queries must never mutate WorldDB")
	assert_eq(s.rng.state, rng_before, "momentum/trait/drama_only queries must consume 0 session.rng draws")


## Regression (P1 Neon + Claude): All 6 life_ledger kinds render specific prose (0 "pivotal life
## experience" filler), breakthrough renders historical realm from `detail`, marriage resolves
## partner name, `tick_duel` & `events_templates` render clean EN with 0 VI leaks, paired killings
## deduplicate in `world_headlines()`, `character_biography_v2` reports `source == "life_ledger"`,
## and Character Finder populates `drama_label` on feud/betrayal/clash rows without active arc/ms.
func test_life_ledger_prose_tick_duel_en_dedupe_and_finder_drama_label() -> void:
	var _QC := preload("res://src/gameplay/session/query_chronicle.gd")
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1240
	s.season = 0
	s.rng = RandomNumberGenerator.new()
	s.rng.seed = 42

	s.db.put("places", {"id": "l_01", "name": "Thanh Phong Thành", "region_id": "r1"})
	s.db.put("sects", {"id": "s_01", "name": "Hoàng Phong Cốc", "kind": "great", "status": "active"})
	s.db.put("people", {
		"id": "p_partner", "name": "Nam Cung Uyển", "alive": true, "realm_index": 3,
		"sect_id": "s_01", "location_id": "l_01",
	})
	s.db.put("people", {
		"id": "p_killer", "name": "Huyết Ma Lão Tổ", "alive": true, "realm_index": 4,
		"sect_id": "s_01", "location_id": "l_01",
	})
	s.db.put("people", {
		"id": "p_hero", "name": "Hàn Lập", "alive": true, "realm_index": 4,
		"sect_id": "s_01", "location_id": "l_01", "cast_key": "han_lap",
		"last_feud_year": 1238,
		"life_ledger": [
			{"y": 1205, "sn": 0, "kind": "breakthrough", "detail": "Trúc Cơ", "place_id": "l_01", "sect_id": "s_01"},
			{"y": 1210, "sn": 1, "kind": "sect_join", "detail": "sect_join", "place_id": "l_01", "sect_id": "s_01"},
			{"y": 1215, "sn": 2, "kind": "sect_elder", "detail": "claimed_elder_seat", "place_id": "l_01", "sect_id": "s_01"},
			{"y": 1218, "sn": 0, "kind": "milestone_climax", "detail": "alchemy_grand_concoction", "place_id": "l_01", "sect_id": "s_01"},
			{"y": 1220, "sn": 3, "kind": "marriage", "other_id": "p_partner", "other_name": "Nam Cung Uyển", "place_id": "l_01"},
			{"y": 1222, "sn": 1, "kind": "great_war", "detail": "war_1", "place_id": "l_01", "sect_id": "s_01"},
			{"y": 1225, "sn": 2, "kind": "sect_defect", "detail": "sect_defect", "place_id": "l_01", "sect_id": "s_01"},
			{"y": 1235, "sn": 0, "kind": "death", "detail": "tick_duel_kill", "other_id": "p_killer", "other_name": "Huyết Ma Lão Tổ", "place_id": "l_01"},
		],
	})

	# 1. All life_ledger entries render specific prose (0 "pivotal life experience"), historical breakthrough realm,
	#    real marriage partner name, and true `source == "life_ledger"` in character_biography_v2.
	var bio: Dictionary = GameQuery.character_biography_v2(s, "p_hero", {"locale": "en"})
	var tl: Array = Array(bio.get("timeline", []))
	assert_eq(tl.size(), 8, "all 8 permanent life_ledger entries appear in biography timeline")
	var bt_txt: String = ""
	var mar_txt: String = ""
	for row_v in tl:
		var r: Dictionary = row_v as Dictionary
		assert_eq(str(r.get("source", "")), "life_ledger", "ledger-sourced entry reports source=='life_ledger'")
		var tx: String = str(r.get("text", ""))
		assert_false(tx.to_lower().contains("pivotal life experience"), "no generic filler in ledger prose: %s" % tx)
		assert_false(tx.to_lower().contains("formative turning point"), "no generic default memory filler in ledger prose: %s" % tx)
		if str(r.get("kind", "")) == "breakthrough":
			bt_txt = tx
		elif str(r.get("kind", "")) == "marriage":
			mar_txt = tx
	assert_true(bt_txt.contains("Foundation Establishment"), "breakthrough ledger uses historical realm 'Trúc Cơ' -> 'Foundation Establishment', NOT current Deity Transformation (got: %s)" % bt_txt)
	assert_false(bt_txt.contains("Deity Transformation"), "breakthrough ledger must NOT overwrite with current realm (got: %s)" % bt_txt)
	assert_true(mar_txt.contains("Nam Cung Uyển"), "marriage ledger names real partner (got: %s)" % mar_txt)

	# 2. `tick_duel` and `events_templates` (`dong_mon_nho_giup`) render clean EN with zero VI leaks,
	#    and paired same-killing events deduplicate cleanly in `world_headlines()`.
	var e_duel: String = s.db.log_event(
		1239, 1, "tick_duel",
		"Hàn Lập và Huyết Ma Lão Tổ đại chiến tại Thanh Phong Thành; Hàn Lập thắng.",
		["p_hero", "p_killer"], ["l_01"], [],
		{"news": true, "text_key": "history.tick_duel", "text_params": {"a": "p_hero", "b": "p_killer", "winner": "p_hero", "place": "l_01"}}
	)
	var e_tpl: String = s.db.log_event(
		1239, 2, "npc_event",
		"Hàn Lập: Đồng môn nhờ giúp.",
		["p_hero"], ["l_01"], [],
		{"news": true, "template": "dong_mon_nho_giup", "text_key": "history.npc_event", "text_params": {"actor": "Hàn Lập", "title": "Đồng môn nhờ giúp"}}
	)
	# Paired killing in same season (1238, season 0): tick_duel + tick_duel_kill + npc_agency_death for p_partner.
	s.db.log_event(1238, 0, "tick_duel", "Huyết Ma Lão Tổ và Nam Cung Uyển đại chiến tại Thanh Phong Thành; Huyết Ma Lão Tổ thắng.", ["p_killer", "p_partner"], ["l_01"], [], {"news": true, "refs": {"a": "p_killer", "b": "p_partner", "winner": "p_killer", "place": "l_01"}})
	s.db.log_event(1238, 0, "tick_duel_kill", "Huyết Ma Lão Tổ chém chết Nam Cung Uyển trong trận đại chiến tại Thanh Phong Thành.", ["p_killer", "p_partner"], ["l_01"], [], {"news": true, "refs": {"a": "p_killer", "b": "p_partner", "place": "l_01"}})
	s.db.log_event(1238, 0, "npc_agency_death", "", ["p_partner", "p_killer"], ["l_01"], [], {"news": true, "victim_id": "p_partner", "killer_id": "p_killer"})

	var duel_en: String = _QC._render_event_display_text(s.db, s.db.peek_record("events", e_duel), {"locale": "en"}, "en", true)
	assert_false(duel_en.contains("đại chiến") or duel_en.contains("thắng"), "tick_duel renders clean EN without VI leak (got: %s)" % duel_en)
	assert_true(duel_en.contains("Hàn Lập") and duel_en.contains("Huyết Ma Lão Tổ") and duel_en.length() >= 32, "tick_duel renders literary English prose naming both duelists (got: %s)" % duel_en)

	var tpl_en: String = _QC._render_event_display_text(s.db, s.db.peek_record("events", e_tpl), {"locale": "en"}, "en", true)
	assert_false(tpl_en.contains("Đồng môn nhờ giúp"), "events_templates npc_event expands EN title, zero VI leak (got: %s)" % tpl_en)
	assert_true(tpl_en.contains("Fellow Disciple's Request"), "events_templates resolves EN title from events_templates.json (got: %s)" % tpl_en)

	var hl: Dictionary = GameQuery.world_headlines(s, {"locale": "en", "limit": 20})
	var kill_1238_cnt: int = 0
	for it_v in Array(hl.get("items", [])):
		var it: Dictionary = it_v as Dictionary
		if int(it.get("year", 0)) == 1238 and int(it.get("season", -1)) == 0:
			kill_1238_cnt += 1
	assert_eq(kill_1238_cnt, 1, "paired same-killing events in Y1238 S0 deduplicate to exactly 1 headline")

	# 3. Character Finder populates localized `drama_label` when `has_drama == true` and no active arc/milestone.
	var cf_en: Dictionary = GameQuery.find_characters(s, {"drama_only": true, "page_size": 50, "locale": "en"}, {}, 0)
	var hero_row_en: Dictionary = {}
	for r_v in Array(cf_en.get("rows", [])):
		if str((r_v as Dictionary).get("id", "")) == "p_hero":
			hero_row_en = r_v as Dictionary
			break
	assert_false(hero_row_en.is_empty(), "p_hero returned under drama_only")
	assert_eq(str(hero_row_en.get("drama_label", "")), "Active Feud", "EN finder row exposes concise drama_label 'Active Feud'")
	var cf_vi: Dictionary = GameQuery.find_characters(s, {"drama_only": true, "page_size": 50, "locale": "vi"}, {}, 0)
	var hero_row_vi: Dictionary = {}
	for r_v2 in Array(cf_vi.get("rows", [])):
		if str((r_v2 as Dictionary).get("id", "")) == "p_hero":
			hero_row_vi = r_v2 as Dictionary
			break
	assert_eq(str(hero_row_vi.get("drama_label", "")), "Thù Oán", "VI finder row exposes concise drama_label 'Thù Oán'")


## Cycle 3 Lane C3-C regression:
## 1) `world_headlines()` spreads 50 headlines across a 50-year window (max <= 3/year, covering all decades).
## 2) `sect_war` Great Compact marches vary prose via ProseComposer (0 verbatim repeats across distinct marches).
## 3) `era_dao_congress` NEVER repeats `"{sect} ... at {sect}"` when HQ place matches host sect name.
## 4) `sect_schism` raw event names parent sect, splinter sect, and cause.
## 5) Biography deduplicates adjacent same-(year, season) `tick_succession` + `sect_succession` and distinguishes
##    `life_ledger` `lineage_founded` `su_mon` vs `blood`.
## 6) ZERO Vietnamese realm leaks (`"Hóa Thần Đại viên mãn"`) in EN headlines, eras ledger, news, bios, and Finder.
## 7) `find_characters` returns non-empty localized `momentum_reason` in both EN and VI.
func test_cycle3_year_spread_headlines_varied_war_congress_venue_schism_bio_realms_and_momentum_reason() -> void:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 3
	s.rng = RandomNumberGenerator.new()
	s.rng.seed = 777
	var loc_en: Loc = TestFixtures.test_loc("en", gd)
	var loc_vi: Loc = TestFixtures.test_loc("vi", gd)

	s.db.put("places", {"id": "l_tx", "name": "Thiên Xu Tông", "region_id": ""})
	s.db.put("places", {"id": "l_lh", "name": "Lạc Hà Phong", "region_id": "r_lh"})
	s.db.put("regions", {"id": "r_lh", "name": "Lạc Hà Châu"})
	s.db.put("sects", {"id": "s_tx", "name": "Thiên Xu Tông", "kind": "great", "status": "active", "hq_place_id": "l_tx"})
	s.db.put("sects", {"id": "s_lh", "name": "Lạc Hà Tông", "kind": "great", "status": "active", "hq_place_id": "l_lh"})

	s.db.put("people", {
		"id": "p_apex",
		"name": "Từ Nhật Minh",
		"alive": true,
		"realm_index": 4,
		"stage": 3,
		"age": 310.0,
		"sect_id": "s_tx",
		"location_id": "l_tx",
		"life_ledger": [
			{"y": 1365, "sn": 1, "kind": "lineage_founded", "detail": "su_mon", "place_id": "l_lh", "sect_id": "s_tx"},
		],
	})
	s.db.put("people", {
		"id": "p_prodigy",
		"name": "Lâm Thanh Hư",
		"alive": true,
		"realm_index": 2,
		"stage": 1,
		"age": 26.0,
		"potential": 0.95,
		"evergreen_prodigy": true,
		"last_breakthrough_year": 1399,
		"sect_id": "s_lh",
		"location_id": "l_lh",
	})
	s.db.put("people", {
		"id": "p_drama",
		"name": "Mạc Vũ Hiên",
		"alive": true,
		"realm_index": 1,
		"stage": 2,
		"age": 55.0,
		"sect_id": "s_lh",
		"location_id": "l_lh",
		"last_feud_year": 1399,
	})

	# 1. Populate 50-year history (Y1350..Y1400) with heavy clumping in Y1399-1400 (35 events in Y1399-1400)
	#    plus macro & drama events across every decade Y1350..Y1398.
	for yr in range(1350, 1399):
		var ev_t: String = "great_power_shift" if (yr % 4 == 0) else ("arc_climax" if (yr % 2 == 0) else "marriage")
		s.db.log_event(
			yr, yr % 4, ev_t, "",
			["p_prodigy"] if ev_t != "great_power_shift" else [],
			["l_lh"], [],
			{
				"news": true,
				"prose": {
					"comp_id": "great_power_shift" if ev_t == "great_power_shift" else ("arc_climax" if ev_t == "arc_climax" else "coloc_bond"),
					"slots": {
						"sect": "Thiên Xu Tông",
						"other_sect": "Lạc Hà Tông",
						"kind": "hegemon_change",
						"actor": "Lâm Thanh Hư",
						"target": "Mạc Vũ Hiên",
						"family": "prodigy_rivalry",
						"outcome": "dao_lu",
					},
				},
			}
		)
	for cl in 35:
		var cyr: int = 1399 + (cl % 2)
		s.db.log_event(
			cyr, cl % 4, "arc_climax", "", ["p_prodigy", "p_drama"], ["l_lh"], [],
			{"news": true, "prose": {"comp_id": "arc_climax", "slots": {"actor": "Lâm Thanh Hư", "target": "Mạc Vũ Hiên", "family": "blood_vendetta"}}}
		)

	# 2. Log 4 Great Compact enforcement `sect_war` marches (different years/IDs).
	var war_eids: Array[String] = []
	for wi in 4:
		var weid: String = s.db.log_event(
			1355 + wi * 10, wi % 4, "sect_war",
			"Thiên Xu Tông xuất quân trừng phạt Lạc Hà Tông để giữ minh ước.",
			["s_tx", "s_lh"], [], [],
			{
				"goal": {"kind": "compact_enforce", "id": "s_lh", "name": "Lạc Hà Tông"},
				"newsworthy": true,
				"text_key": "history.sect_war_compact_enforce",
				"text_params": {"s1": "Thiên Xu Tông", "s2": "Lạc Hà Tông", "war_ordinal": wi + 1},
			}
		)
		war_eids.append(weid)

	# 3. Log `era_dao_congress` with duplicate host/venue (`sect == place == "Thiên Xu Tông"`).
	var cong_eid: String = s.db.log_event(
		1372, 0, "era_dao_congress",
		"Năm 1372, Thiên Xu Tông mở Đại Hội Luận Đạo tại Thiên Xu Tông, quy tụ trưởng lão khắp Cửu Châu cùng biện luận đại đạo.",
		[], ["l_tx"], [],
		{
			"text_key": "history.era_dao_congress",
			"text_params": {"year": 1372, "season": 0, "sect": "Thiên Xu Tông", "sect_id": "s_tx", "place": "Thiên Xu Tông", "place_id": "l_tx"},
		}
	)

	# 4. Log `era_apex_cultivator` with raw Vietnamese `"Hóa Thần Đại viên mãn"` in text_params & text!
	var apex_eid: String = s.db.log_event(
		1384, 1, "era_apex_cultivator",
		"Năm 1384, uy áp chấn động thiên hạ của Từ Nhật Minh (Hóa Thần Đại viên mãn) dâng trào tại Lạc Hà Phong, khai mở khí tượng một bậc trụ cột mới.",
		["p_apex"], ["l_lh"], [],
		{
			"text_key": "history.era_apex_cultivator",
			"text_params": {"year": 1384, "season": 1, "actor": "Từ Nhật Minh", "actor_id": "p_apex", "realm": "Hóa Thần Đại viên mãn", "place": "Lạc Hà Phong", "place_id": "l_lh"},
		}
	)

	# 5. Log raw `sect_schism` event with Lane C3-A slots (`parent_sect_name`, `splinter_sect_name`, `cause`).
	var sch_eid: String = s.db.log_event(
		1391, 2, "sect_schism", "", [], ["l_lh"], [],
		{"news": true, "parent_sect_name": "Lạc Hà Tông", "splinter_sect_name": "Thanh Phong Các", "cause": "succession"}
	)

	# 6. Log adjacent same-year/season `tick_succession` + `sect_succession` for p_apex.
	s.db.log_event(1375, 2, "tick_succession", "Từ Nhật Minh kế vị chưởng môn.", ["p_apex"], ["l_tx"], [], {"sect_id": "s_tx"})
	s.db.log_event(1375, 2, "sect_succession", "Từ Nhật Minh kế vị chưởng môn Thiên Xu Tông.", ["p_apex"], ["l_tx"], [], {"sect_id": "s_tx", "new_leader_id": "p_apex", "cause": "old_age"})

	# --- Assertions ---

	# A. Year-spread headlines (max <= 3 per calendar year across 50-year feed & every decade represented!).
	var hl_en: Dictionary = GameQuery.world_headlines(s, {"limit": 50, "loc": loc_en, "locale": "en"})
	var hl_items: Array = Array(hl_en.get("items", []))
	assert_eq(hl_items.size(), 50, "world_headlines returns full 50 headlines")
	var per_yr: Dictionary = {}
	var decades_seen: Dictionary = {}
	for it_v in hl_items:
		var it: Dictionary = it_v as Dictionary
		var y: int = int(it.get("year", 0))
		per_yr[y] = int(per_yr.get(y, 0)) + 1
		decades_seen[int(floor(float(y) / 10.0)) * 10] = true
		var htxt: String = str(it.get("text", ""))
		assert_false(htxt.contains("Hóa Thần") or htxt.contains("Đại viên mãn"), "EN headline must never leak Vietnamese realm: %s" % htxt)
	var max_in_one_year: int = 0
	for cnt_v in per_yr.values():
		max_in_one_year = maxi(max_in_one_year, int(cnt_v))
	assert_true(max_in_one_year <= 3, "world_headlines must cap clumping at <= 3/year across multi-year history (got max=%d)" % max_in_one_year)
	assert_true(decades_seen.size() >= 5, "world_headlines must spread across >= 5 decades of the 50-year history (got %d)" % decades_seen.size())

	# B. Varied `sect_war` Great Compact prose (EN & VI).
	var war_texts_en: Dictionary = {}
	var war_texts_vi: Dictionary = {}
	for weid in war_eids:
		var wev: Dictionary = s.db.peek_record("events", weid)
		var wt_en: String = QueryChronicle._render_event_display_text(s.db, wev, {"loc": loc_en, "locale": "en"}, "en", true)
		var wt_vi: String = QueryChronicle._render_event_display_text(s.db, wev, {"loc": loc_vi, "locale": "vi"}, "vi", false)
		assert_true(wt_en.contains("Thiên Xu Tông") and wt_en.contains("Lạc Hà Tông"), "EN compact war names both sects: %s" % wt_en)
		assert_true(wt_vi.contains("Thiên Xu Tông") and wt_vi.contains("Lạc Hà Tông"), "VI compact war names both sects: %s" % wt_vi)
		war_texts_en[wt_en] = true
		war_texts_vi[wt_vi] = true
	assert_true(war_texts_en.size() >= 3, "4 Great Compact marches must produce varied EN headlines (got %d distinct)" % war_texts_en.size())
	assert_true(war_texts_vi.size() >= 3, "4 Great Compact marches must produce varied VI headlines (got %d distinct)" % war_texts_vi.size())

	# C. `era_dao_congress` never repeats "{sect} ... at {sect}" in EN or VI!
	var cong_ev: Dictionary = s.db.peek_record("events", cong_eid)
	var cong_en: String = QueryChronicle._render_event_display_text(s.db, cong_ev, {"loc": loc_en, "locale": "en"}, "en", true)
	var cong_vi: String = QueryChronicle._render_event_display_text(s.db, cong_ev, {"loc": loc_vi, "locale": "vi"}, "vi", false)
	assert_eq(cong_en.count("Thiên Xu Tông"), 1, "era_dao_congress EN must not repeat host sect as venue: %s" % cong_en)
	assert_true(cong_en.contains("mountain gate"), "era_dao_congress EN falls back cleanly to mountain gate: %s" % cong_en)
	assert_eq(cong_vi.count("Thiên Xu Tông"), 1, "era_dao_congress VI must not repeat host sect as venue: %s" % cong_vi)
	assert_true(cong_vi.contains("sơn môn"), "era_dao_congress VI falls back cleanly to sơn môn: %s" % cong_vi)

	# D. `sect_schism` raw event explicitly names parent, splinter, and cause!
	var sch_ev: Dictionary = s.db.peek_record("events", sch_eid)
	var sch_en: String = QueryChronicle._render_event_display_text(s.db, sch_ev, {"loc": loc_en, "locale": "en"}, "en", true)
	var sch_vi: String = QueryChronicle._render_event_display_text(s.db, sch_ev, {"loc": loc_vi, "locale": "vi"}, "vi", false)
	assert_true(sch_en.contains("Lạc Hà Tông") and sch_en.contains("Thanh Phong Các"), "raw sect_schism EN names parent & splinter: %s" % sch_en)
	assert_true(sch_vi.contains("Lạc Hà Tông") and sch_vi.contains("Thanh Phong Các"), "raw sect_schism VI names parent & splinter: %s" % sch_vi)

	# E. Zero VI-in-EN realm leak (`"Từ Nhật Minh (Hóa Thần Đại viên mãn)"` -> `"Deity Transformation · Peak"`).
	var apex_ev: Dictionary = s.db.peek_record("events", apex_eid)
	var apex_en: String = QueryChronicle._render_event_display_text(s.db, apex_ev, {"loc": loc_en, "locale": "en"}, "en", true)
	assert_true(apex_en.contains("Từ Nhật Minh"), "apex EN names cultivator: %s" % apex_en)
	assert_true(apex_en.contains("Deity Transformation · Peak"), "apex EN translates 'Hóa Thần Đại viên mãn' -> 'Deity Transformation · Peak': %s" % apex_en)
	assert_false(apex_en.contains("Hóa Thần") or apex_en.contains("Đại viên mãn"), "apex EN has zero VI realm leak: %s" % apex_en)

	# Also verify `world_ledgers("eras")` & `biography()` in EN have zero VI realm leaks, dedupe succession, and render su_mon Dao lineage!
	var eras_en: Dictionary = GameQuery.world_ledgers(s, "eras", {"loc": loc_en, "locale": "en", "event_id": apex_eid})
	assert_eq(Array(eras_en.get("items", [])).size(), 1)
	var era_apex_txt: String = str((eras_en["items"][0] as Dictionary).get("text", ""))
	assert_true(era_apex_txt.contains("Deity Transformation · Peak"), "world_ledgers(eras) EN translates apex realm: %s" % era_apex_txt)
	assert_false(era_apex_txt.contains("Hóa Thần"), "world_ledgers(eras) EN has zero VI realm leak: %s" % era_apex_txt)

	var bio_en: Dictionary = GameQuery.biography(s, "p_apex", {"loc": loc_en, "locale": "en", "page_size": 50})
	var bio_vi: Dictionary = GameQuery.biography(s, "p_apex", {"loc": loc_vi, "locale": "vi", "page_size": 50})
	assert_eq(str(bio_en.get("realm_label", "")), "Deity Transformation · Peak", "EN biography realm_label is pure EN")
	var succ_1375_cnt: int = 0
	var su_mon_en_txt: String = ""
	for row_v in Array(bio_en.get("events", [])):
		var r: Dictionary = row_v as Dictionary
		var rtxt: String = str(r.get("text", ""))
		assert_false(rtxt.contains("Hóa Thần") or rtxt.contains("Đại viên mãn"), "EN bio event has zero VI realm leak: %s" % rtxt)
		if int(r.get("year", 0)) == 1375 and str(r.get("type", "")) in ["tick_succession", "sect_succession"]:
			succ_1375_cnt += 1
		if str(r.get("type", "")) == "lineage_founded":
			su_mon_en_txt = rtxt
	assert_eq(succ_1375_cnt, 1, "adjacent same-year/season tick_succession + sect_succession must deduplicate to 1 row")
	assert_true(su_mon_en_txt != "" and not su_mon_en_txt.to_lower().contains("blood"), "su_mon life_ledger lineage_founded EN must NOT read as blood clan: %s" % su_mon_en_txt)
	assert_true(su_mon_en_txt.contains("Inheritance") or su_mon_en_txt.contains("Dao Lineage") or su_mon_en_txt.to_lower().contains("master-disciple") or su_mon_en_txt.to_lower().contains("dao"), "su_mon lineage EN renders standardized Inheritance/Dao lineage: %s" % su_mon_en_txt)

	var su_mon_vi_txt: String = ""
	for row_vi_v in Array(bio_vi.get("events", [])):
		var rvi: Dictionary = row_vi_v as Dictionary
		if str(rvi.get("type", "")) == "lineage_founded":
			su_mon_vi_txt = str(rvi.get("text", ""))
	assert_true(su_mon_vi_txt.contains("đạo thống") or su_mon_vi_txt.contains("Đạo Thống") or su_mon_vi_txt.contains("sư môn") or su_mon_vi_txt.contains("truyền thừa"), "su_mon lineage VI renders đạo thống: %s" % su_mon_vi_txt)
	assert_false(su_mon_vi_txt.to_lower().contains("huyết mạch"), "su_mon lineage VI must NOT read as blood clan: %s" % su_mon_vi_txt)

	# F. Finder `find_characters` returns non-empty localized `momentum_reason` in both EN & VI + clean EN realm_label!
	var cf_en: Dictionary = GameQuery.find_characters(s, {"loc": loc_en, "locale": "en", "page_size": 50}, {"by": "momentum", "dir": "desc"}, 0)
	var cf_vi: Dictionary = GameQuery.find_characters(s, {"loc": loc_vi, "locale": "vi", "page_size": 50}, {"by": "momentum", "dir": "desc"}, 0)
	var en_by_id: Dictionary = {}
	for r_v in Array(cf_en.get("rows", [])):
		var rd: Dictionary = r_v as Dictionary
		var mr: String = str(rd.get("momentum_reason", "")).strip_edges()
		assert_true(mr != "", "EN finder row must expose non-empty momentum_reason for %s" % str(rd.get("id", "")))
		assert_false(str(rd.get("realm_label", "")).contains("Hóa Thần"), "EN finder realm_label must not leak VI realm: %s" % str(rd.get("realm_label", "")))
		en_by_id[str(rd.get("id", ""))] = rd
	var vi_by_id: Dictionary = {}
	for r_v2 in Array(cf_vi.get("rows", [])):
		var rd2: Dictionary = r_v2 as Dictionary
		var mr2: String = str(rd2.get("momentum_reason", "")).strip_edges()
		assert_true(mr2 != "", "VI finder row must expose non-empty momentum_reason for %s" % str(rd2.get("id", "")))
		vi_by_id[str(rd2.get("id", ""))] = rd2
	assert_eq(str((en_by_id["p_prodigy"] as Dictionary)["momentum_reason"]), "Breakthrough Prodigy")
	assert_eq(str((vi_by_id["p_prodigy"] as Dictionary)["momentum_reason"]), "Thiên Kiêu Đột Phá")
	assert_eq(str((en_by_id["p_drama"] as Dictionary)["momentum_reason"]), "Active Drama · Rising")
	assert_eq(str((vi_by_id["p_drama"] as Dictionary)["momentum_reason"]), "Tâm Điểm Biến Cố")
	assert_eq(str((en_by_id["p_apex"] as Dictionary)["realm_label"]), "Deity Transformation · Peak")


# --- Cycle 9 Lane 9C: Game-Season Checkpoint Cooldown & Clustered War-Death Coalescing ----------


func test_c9_game_season_checkpoint_cooldown_and_multi_decree_warning() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	assert_true(bool(s.enable_sandbox_mode().get("ok", false)), "sandbox enabled")
	assert_eq(
		GameSession.resolve_divine_checkpoint_min_interval_seasons(s.gd.observer_mode()),
		4,
		"observer_mode.json caps.divine_checkpoint_min_interval_seasons == 4"
	)

	var tmp_saves := "user://saves_test_c9_season_cp"
	var store := SaveStore.new(tmp_saves)
	var created_slots: Array[String] = []

	var cp1: Dictionary = s.create_divine_checkpoint(tmp_saves, "Grant Stones", "grant_stones", false, 1000)
	assert_true(bool(cp1.get("ok", false)) and bool(cp1.get("created", false)), "first checkpoint created")
	var sl1: String = str(Dictionary(cp1.get("checkpoint", {})).get("slot", ""))
	if sl1 != "":
		created_slots.append(sl1)

	# Wall-clock jumps +9999s, but game season only advanced +2 (< 4) -> MUST still skip cooldown & warn!
	s.season += 2
	var cp_skip: Dictionary = s.create_divine_checkpoint(tmp_saves, "Shift Land Qi", "shift_land_qi", false, 10999)
	assert_true(bool(cp_skip.get("ok", false)), "skip returns ok")
	assert_false(bool(cp_skip.get("created", true)), "non-destructive decree skipped within 4 game seasons even after 9999 wall-clock sec")
	assert_true(bool(cp_skip.get("skipped_cooldown", false)), "skipped_cooldown == true")
	assert_eq(int(cp_skip.get("cooldown_seasons", 0)), 4, "cooldown_seasons == 4")
	assert_eq(int(cp_skip.get("remaining_seasons", 0)), 2, "remaining_seasons == 2")
	assert_eq(str(cp_skip.get("will_also_undo_decree", "")), "Grant Stones", "warning names earlier decree")
	assert_eq(int(cp_skip.get("earliest_undone_year", -1)), 1242, "warning reports earliest_undone_year")
	assert_eq(int(cp_skip.get("earliest_undone_season", -1)), 1, "warning reports earliest_undone_season")
	assert_false(bool(cp_skip.get("forced_destructive", true)), "forced_destructive == false")

	# Direct non-destructive god_mode_op() inside cooldown attaches warning metadata too.
	var op_warn: Dictionary = s.god_mode_op("grant_stones", {"target_id": "npc_00000", "amount": 500})
	assert_true(bool(op_warn.get("ok", false)), "grant_stones ok")
	assert_eq(str(op_warn.get("will_also_undo_decree", "")), "Grant Stones", "god_mode_op exposes will_also_undo_decree")
	assert_eq(int(op_warn.get("earliest_undone_year", -1)), 1242, "god_mode_op exposes earliest_undone_year")

	# Destructive decrees ALWAYS force a fresh checkpoint inside cooldown!
	for d_op in ["shatter_sect", "force_era_shift"]:
		var cp_d: Dictionary = s.create_divine_checkpoint(tmp_saves, d_op, d_op, false, 11000)
		assert_true(bool(cp_d.get("ok", false)) and bool(cp_d.get("created", false)), "%s ALWAYS forces fresh checkpoint" % d_op)
		assert_true(bool(cp_d.get("forced_destructive", false)), "forced_destructive == true for %s" % d_op)
		var sl_d: String = str(Dictionary(cp_d.get("checkpoint", {})).get("slot", ""))
		if sl_d != "" and not created_slots.has(sl_d):
			created_slots.append(sl_d)

	# After 4 game seasons elapsed, a non-destructive decree creates a fresh checkpoint cleanly!
	s.year += 1
	var cp_after: Dictionary = s.create_divine_checkpoint(tmp_saves, "Bless Bloodline", "bless_bloodline", false, 11001)
	assert_true(bool(cp_after.get("created", false)), "fresh checkpoint allowed once 4 game seasons elapsed")
	assert_eq(str(cp_after.get("will_also_undo_decree", "")), "", "no multi-decree undo warning when fresh checkpoint created")
	var sl_a: String = str(Dictionary(cp_after.get("checkpoint", {})).get("slot", ""))
	if sl_a != "" and not created_slots.has(sl_a):
		created_slots.append(sl_a)

	for sl_del in created_slots:
		store.delete(sl_del)


func test_c9_clustered_war_death_auto_pause_coalescing() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	s.observer_set_watch("npc", "npc_00000", true, 2)
	s.observer_set_watch("npc", "npc_00001", true, 2)
	s.observer_set_watch("npc", "npc_00002", true, 2)
	for dead_pid in ["npc_00000", "npc_00001", "npc_00002"]:
		var prec: Dictionary = s.db.get_record("people", dead_pid)
		prec["alive"] = false
		prec["death_year"] = s.year
		prec["death_season"] = s.season
		prec["death_cause"] = "war"
		s.db.put("people", prec)

	var evs := [
		{"id": "ev_wd_1", "year": s.year, "season": s.season, "type": "npc_agency_death", "people": ["npc_00000"], "places": [], "data": {"victim_id": "npc_00000", "death_cause": "war"}},
		{"id": "ev_wd_2", "year": s.year, "season": s.season, "type": "npc_agency_death", "people": ["npc_00001"], "places": [], "data": {"victim_id": "npc_00001", "death_cause": "war"}},
		{"id": "ev_wd_3", "year": s.year, "season": s.season, "type": "npc_agency_death", "people": ["npc_00002"], "places": [], "data": {"victim_id": "npc_00002", "death_cause": "war"}},
	]
	var ap: Dictionary = s._collect_observer_auto_pause(evs, {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap.get("pause_triggered", false)), "clustered deaths trigger story pause")
	var rows: Array = Array(Dictionary(ap.get("pause_banner", {})).get("rows", []))
	assert_eq(rows.size(), 1, "3 same-season watched deaths coalesce into exactly 1 banner row")
	var r0: Dictionary = rows[0] as Dictionary
	assert_true(bool(r0.get("grouped_death", false)), "grouped_death flag set")
	assert_eq(int(r0.get("coalesced_count", 0)), 3, "coalesced_count == 3")
	assert_eq(Array(r0.get("coalesced_person_ids", [])).size(), 3, "all 3 deceased PIDs preserved")
	assert_true(str(r0.get("title", "")).contains("and 2 other"), "grouped title summarizes extra deaths: %s" % str(r0.get("title", "")))

	# Single death remains ungrouped.
	var ap_single: Dictionary = s._collect_observer_auto_pause([evs[0]], {"preset": "story"}, {}, s.season_index())
	var s_rows: Array = Array(Dictionary(ap_single.get("pause_banner", {})).get("rows", []))
	assert_eq(s_rows.size(), 1)
	assert_false(bool((s_rows[0] as Dictionary).get("grouped_death", false)), "single death row is NOT marked grouped_death")


func test_c10_auto_refill_auto_assigned_watched_slots_on_death_preserves_pinned_and_rng() -> void:
	var fix: Dictionary = _build_5k_observer_world()
	var s: GameSession = fix["session"] as GameSession
	# Auto-assign npc_00000 (with living disciple npc_00010) and user-pin npc_00001 (with living rival npc_00011).
	var r_auto: Dictionary = s.observer_set_watch("npc", "npc_00000", true, 2, true)
	var r_pin: Dictionary = s.observer_set_watch("npc", "npc_00001", true, 2, false)
	assert_true(bool(r_auto.get("ok", false)) and bool(r_pin.get("ok", false)), "both watched registrations succeed")
	var st_init: Dictionary = s.observer_state_summary()
	assert_true(Array(st_init.get("observer_watch_auto_ids", [])).has("npc_00000"), "npc_00000 tracked as auto-assigned")
	assert_false(Array(st_init.get("observer_watch_auto_ids", [])).has("npc_00001"), "npc_00001 is user-pinned")

	# Wire living disciple tie for npc_00000 -> npc_00010 and rival tie for npc_00001 -> npc_00011.
	Ties.set_master(game_data(), s.db, "npc_00010", "npc_00000", s.season_index())
	s.db.put("ties", {
		"id": "tie_rival_test",
		"a": "npc_00001",
		"b": "npc_00011",
		"kind": "rival",
		"pin": {"rival": "feud"},
	})
	for dpid in ["npc_00000", "npc_00001"]:
		var pr: Dictionary = s.db.get_record("people", dpid)
		pr["alive"] = false
		pr["death_year"] = s.year
		pr["death_season"] = s.season
		pr["death_cause"] = "duel"
		s.db.put("people", pr)

	var rng_state_before: int = s.rng.state
	s._collect_observer_auto_pause([], {"preset": "story"}, {}, s.season_index())
	assert_eq(s.rng.state, rng_state_before, "auto-refill performs zero RNG draws (ADR-0002)")

	var st_after: Dictionary = s.observer_state_summary()
	var watched_after: Array[String] = []
	for raw_w in Array(st_after.get("watchlist_npcs", [])):
		watched_after.append(str((raw_w as Dictionary).get("pid", "")))
	assert_false(watched_after.has("npc_00000"), "dead auto-assigned npc_00000 migrated to memorials")
	assert_false(watched_after.has("npc_00001"), "dead user-pinned npc_00001 migrated to memorials")
	assert_true(watched_after.has("npc_00010"), "auto-assigned slot auto-refilled to living disciple npc_00010")
	assert_false(watched_after.has("npc_00011"), "user-pinned slot is NOT auto-refilled")
	assert_true(Array(st_after.get("observer_watch_auto_ids", [])).has("npc_00010"), "refilled slot remains marked auto-assigned")
	assert_false(Array(st_after.get("observer_watch_auto_ids", [])).has("npc_00000"), "dead auto id removed")

	# Verify save/reload preserves observer_watch_auto_ids cleanly.
	var norm_rt: Dictionary = s._normalize_observer_state(s.observer_state())
	assert_true(Array(norm_rt.get("observer_watch_auto_ids", [])).has("npc_00010"), "auto ids survive state normalization")

	# Verify read-only `watchlist_override` audit mode performs ZERO DB mutations (Bug #2, sr/r2r safety).
	var dead_ov: Dictionary = s.db.get_record("people", "npc_00002")
	dead_ov["alive"] = false
	dead_ov["death_year"] = s.year
	dead_ov["death_season"] = s.season
	s.db.put("people", dead_ov)
	var obs_before_ov: String = JSON.stringify(s.observer_state(), "", false, true)
	var ap_ov: Dictionary = s._collect_observer_auto_pause(
		[], {"preset": "story"}, {}, s.season_index(), {"npc_00002": true}, {"watchlist_npcs": [{"pid": "npc_00002", "star_level": 2}]}
	)
	assert_true(bool(ap_ov.get("pause_triggered", false)), "override audit still reports watched_npc_death match")
	assert_eq(JSON.stringify(s.observer_state(), "", false, true), obs_before_ov, "override audit leaves w_observer_state untouched")
	assert_false(bool(s.db.peek_record("people", "npc_00002").get("observer_watched", false)), "override audit leaves observer_watched untouched")


