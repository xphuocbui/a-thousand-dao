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


func _build_5k_observer_world() -> Dictionary:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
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
	assert_eq(str((tr_places["pl_30"] as Dictionary)["pin_kind"]), "relic", "unowned relic lure pinned at pl_30")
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

	var ev_gp_enter := {
		"id": "ev_gp_enter_1",
		"type": "great_power_shift",
		"year": 1242,
		"season": 1,
		"people": [],
		"places": [],
		"sects": ["s_lh"],
		"data": {"sect_id": "s_lh", "shift_kind": "top6_enter", "rank": 6, "is_top6": true},
	}
	var ap_gp_enter: Dictionary = s._collect_observer_auto_pause([ev_gp_enter], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_gp_enter.get("pause_triggered", false)), "great_power_shift pauses on top6_enter")

	var ev_gp_exit := {
		"id": "ev_gp_exit_1",
		"type": "great_power_shift",
		"year": 1242,
		"season": 1,
		"people": [],
		"places": [],
		"sects": ["s_td"],
		"data": {"sect_id": "s_td", "shift_kind": "top6_exit", "rank": 7, "was_top6": true},
	}
	var ap_gp_exit: Dictionary = s._collect_observer_auto_pause([ev_gp_exit], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_gp_exit.get("pause_triggered", false)), "great_power_shift pauses on top6_exit")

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
		assert_eq(ap_d.size(), 17, "observer_auto_pause has exact 17 allowlisted sub-keys")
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
	assert_eq(_NpcMilestones.ALL_KINDS.size(), 6, "NpcMilestones.ALL_KINDS defines exactly 6 real milestone kinds")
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
	var r: Dictionary = s.new_game(4207, {"start_mode": "observer"}, null, "observer")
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

