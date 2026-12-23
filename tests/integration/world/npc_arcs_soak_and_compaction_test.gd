extends DaoTestSuite
## Phase 4 Wave 4A Integration Suite — Emergent Multi-Stage NPC Arcs Soak, Late-Era Post-1349
## Generational Turnover, Mid-Arc & Mid-Travel Save/Reload Bit-Identical Determinism,
## Legacy SAVE_VERSION = 3 Warm-Up Migration, and 48-Season S11 Compaction / Gzipped .sav Smoke
## (`AC-NA-07`, `AC-NA-08`, `AC-NA-12`, `AC-NA-14`, `AC-NA-17`; `ADR-0017` Decisions 5.1, 6.1, 6.3).

const _ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const _Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const _TravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const _TravelMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")
const _SessionPersistence := preload("res://src/gameplay/session/session_persistence.gd")

const _MAX_SAVE_BYTES: int = 25 * 1024 * 1024  # 25.00 MiB


func after_test() -> void:
	_Agency.evict_db_cache(-1)
	_TravelMatrix.clear_cache()
	super.after_test()


func _new_observer_session(gd: GameData, seed_v: int) -> GameSession:
	var pre_db: WorldDB = TestFixtures.cached_world(seed_v, gd)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	assert_ok(s.new_game_with_world(seed_v, {}, pre_db, "observer"), "observer session init succeeds (seed=%d)" % seed_v)
	assert_true(s.is_observer_mode(), "session in observer mode")
	assert_true(s.player == null, "observer session has player == null")
	return s


func _make_medium_world_gd(extra_cultivators: int = 320) -> GameData:
	# ~84 kept cast + extra_cultivators >= 400 living cultivators (> 240 bootstrap floor so Y1200 seeds exact 60).
	return TestFixtures.small_game_data(false, 40, 20, extra_cultivators)


static func _canonical_json(v: Variant) -> String:
	return JSON.stringify(v, "", true, true)


static func _normalize_whole_floats(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = float(v)
			if is_finite(f) and f == floorf(f) and absf(f) < 9007199254740992.0:
				return int(f)
			return f
		TYPE_ARRAY:
			var arr: Array = []
			for e in v as Array:
				arr.append(_normalize_whole_floats(e))
			return arr
		TYPE_DICTIONARY:
			var d: Dictionary = {}
			var ks: Array = (v as Dictionary).keys()
			ks.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
			for k in ks:
				d[k] = _normalize_whole_floats((v as Dictionary)[k])
			return d
		_:
			return v


static func _canonical_semantic_json(v: Variant) -> String:
	return JSON.stringify(_normalize_whole_floats(v), "", true, true)


static func _extract_agent_map_json(db: WorldDB) -> String:
	var people_tbl: Dictionary = db.table_view("people")
	var pids: Array = people_tbl.keys()
	pids.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
	var rows: Array = []
	for raw_pid in pids:
		var pv: Variant = people_tbl[raw_pid]
		if pv is Dictionary and (pv as Dictionary).has("agent"):
			rows.append([str(raw_pid), (pv as Dictionary)["agent"]])
	return _canonical_semantic_json(rows)


static func _arcs_core_fields(db: WorldDB) -> Dictionary:
	var rec: Dictionary = db.npc_arcs()
	return {
		"active": rec.get("active", []),
		"next_arc_seq": rec.get("next_arc_seq", 0),
		"season_admitted": rec.get("season_admitted", 0),
		"season_admitted_season": rec.get("season_admitted_season", -1),
		"actor_claims": rec.get("actor_claims", {}),
	}


func _load_normalized_clone_dict(gd: GameData, s: GameSession) -> GameSession:
	# Normalizes one-time load_dict() schema defaults symmetrically without IEEE-754 decimal truncation
	# (exact pattern from observer_speed_invariance_test.gd and npc_travel_and_arrival_test.gd).
	var snap: Dictionary = _SessionPersistence.to_dict(s, true)
	var llm_n := LlmService.new(gd)
	llm_n.enabled = false
	var tmp := GameSession.new(gd, llm_n, TestFixtures.tree())
	tmp.ratings_background = false
	track_session(tmp)
	assert_ok(_SessionPersistence.load_dict(tmp, snap, false), "symmetric dict load_dict normalization succeeds")
	tmp.db.to_dict(false)
	return tmp


func _assert_active_arc_invariants(db: WorldDB, context_label: String) -> Dictionary:
	var arcs_rec: Dictionary = db.npc_arcs()
	assert_false(arcs_rec.is_empty(), "%s: w_npc_arcs exists" % context_label)
	var active: Array = arcs_rec.get("active", []) as Array
	var claims: Dictionary = arcs_rec.get("actor_claims", {}) as Dictionary
	assert_true(
		active.size() <= 80,
		"%s: active.size() <= 80 (got %d)" % [context_label, active.size()]
	)

	var seen_actors: Dictionary = {}
	var fam_counts: Dictionary = {}
	for raw_arc in active:
		assert_true(raw_arc is Dictionary, "%s: active entry is Dictionary" % context_label)
		var arc: Dictionary = raw_arc as Dictionary
		var arc_id: String = str(arc.get("arc_id", ""))
		var fam: String = str(arc.get("family", ""))
		assert_true(arc_id != "", "%s: arc has non-empty arc_id" % context_label)
		assert_true(fam != "", "%s: arc %s has non-empty family" % [context_label, arc_id])
		fam_counts[fam] = int(fam_counts.get(fam, 0)) + 1

		var roles: Dictionary = arc.get("roles", {}) as Dictionary
		var lead_a: String = str(roles.get("lead_a", ""))
		var lead_b: String = str(roles.get("lead_b", ""))
		assert_true(lead_a != "" and lead_b != "" and lead_a != lead_b, "%s: arc %s has 2 distinct leads" % [context_label, arc_id])

		for lead_pid in [lead_a, lead_b]:
			assert_false(
				seen_actors.has(lead_pid),
				"%s: actor %s must not appear in two concurrent active arcs (%s vs %s)"
				% [context_label, lead_pid, str(seen_actors.get(lead_pid, "")), arc_id]
			)
			seen_actors[lead_pid] = arc_id
			assert_true(
				claims.has(lead_pid),
				"%s: active arc %s lead %s must exist in w_npc_arcs.actor_claims" % [context_label, arc_id, lead_pid]
			)
			var cl: Dictionary = claims[lead_pid] as Dictionary
			assert_eq(str(cl.get("owner", "")), "arc", "%s: claim owner for %s is 'arc'" % [context_label, lead_pid])
			assert_eq(str(cl.get("ref_id", "")), arc_id, "%s: claim ref_id for %s matches %s" % [context_label, lead_pid, arc_id])

	return {
		"active_count": active.size(),
		"fam_counts": fam_counts,
		"seen_actors": seen_actors,
	}


func _assert_money_ledger_conserved(s: GameSession, context_label: String) -> void:
	var chk: Dictionary = MoneyLedger.new(s.db, s.player).season_check()
	var gap: float = absf(float(chk.get("gap", 0.0)))
	assert_true(
		gap < 1e-5,
		"%s: MoneyLedger |gap| < 1e-5 (got %.8f)" % [context_label, gap]
	)


static func _percentile_int(vals: Array[int], pct: float) -> int:
	if vals.is_empty():
		return 0
	var sorted: Array[int] = vals.duplicate()
	sorted.sort()
	var idx: int = clampi(int(floorf(pct * float(sorted.size()))), 0, sorted.size() - 1)
	return sorted[idx]


static func _first_db_diff(db_a: WorldDB, db_b: WorldDB) -> String:
	var tables: Array = WorldDB.TABLES.keys()
	tables.sort()
	for tbl_v in tables:
		var tbl: String = str(tbl_v)
		var va: Dictionary = db_a.table_view(tbl)
		var vb: Dictionary = db_b.table_view(tbl)
		var keys_map: Dictionary = {}
		for k in va.keys():
			keys_map[str(k)] = true
		for k in vb.keys():
			keys_map[str(k)] = true
		var keys: Array = keys_map.keys()
		keys.sort()
		for rid in keys:
			if tbl == "world" and str(rid) == "w_observer_state":
				continue
			var ra: Variant = va.get(rid, null)
			var rb: Variant = vb.get(rid, null)
			if ra is Dictionary and rb is Dictionary:
				var da: Dictionary = ra as Dictionary
				var dbd: Dictionary = rb as Dictionary
				var fks_map: Dictionary = {}
				for fk in da.keys():
					fks_map[str(fk)] = true
				for fk in dbd.keys():
					fks_map[str(fk)] = true
				var fks: Array = fks_map.keys()
				fks.sort()
				for fk in fks:
					var va_f: Variant = da.get(fk, null)
					var vb_f: Variant = dbd.get(fk, null)
					var jfa: String = _canonical_semantic_json(va_f)
					var jfb: String = _canonical_semantic_json(vb_f)
					if jfa != jfb:
						if va_f is Dictionary and vb_f is Dictionary:
							var sda: Dictionary = va_f as Dictionary
							var sdb: Dictionary = vb_f as Dictionary
							var sks_map: Dictionary = {}
							for sk in sda.keys():
								sks_map[str(sk)] = true
							for sk in sdb.keys():
								sks_map[str(sk)] = true
							var sks: Array = sks_map.keys()
							sks.sort()
							for sk in sks:
								var jsfa: String = _canonical_semantic_json(sda.get(sk, null))
								var jsfb: String = _canonical_semantic_json(sdb.get(sk, null))
								if jsfa != jsfb:
									return "%s:%s.%s.%s A=%s B=%s" % [tbl, str(rid), str(fk), str(sk), jsfa.left(140), jsfb.left(140)]
						return "%s:%s.%s A=%s B=%s" % [tbl, str(rid), str(fk), jfa.left(140), jfb.left(140)]
			else:
				var ja: String = _canonical_semantic_json(ra)
				var jb: String = _canonical_semantic_json(rb)
				if ja != jb:
					return "%s:%s A=%s B=%s" % [tbl, str(rid), ja.left(140), jb.left(140)]
	return "(no semantic diff)"


# ==================================================================================================
# 1. AC-NA-07: Y1200 Pre-Tick Bootstrap, 40-Season Steady-State Concurrency & Family Variety
# ==================================================================================================
func test_y1200_bootstrap_steady_state_concurrency_and_variety() -> void:
	var t0_usec: int = Time.get_ticks_usec()
	var gd: GameData = TestFixtures.game_data()
	var s: GameSession = _new_observer_session(gd, 11)

	# Pre-tick Y1200 bootstrap assertions: exact 60 live arcs across all 8 families, season_admitted == 0.
	var boot_arcs: Dictionary = s.db.npc_arcs()
	assert_eq(int(boot_arcs.get("season_admitted", -1)), 0, "Y1200 bootstrap must NOT increment season_admitted")
	var boot_stats: Dictionary = _assert_active_arc_invariants(s.db, "Y1200_bootstrap")
	assert_eq(int(boot_stats["active_count"]), 60, "Y1200 pre-tick bootstrap produces exact 60 live arcs")
	var boot_fams: Dictionary = boot_stats["fam_counts"] as Dictionary
	for fid in _ArcEngine.FAMILIES:
		assert_true(
			int(boot_fams.get(fid, 0)) > 0,
			"Y1200 bootstrap covers family '%s' (got %d)" % [fid, int(boot_fams.get(fid, 0))]
		)

	const SEASONS: int = 40
	var active_counts: Array[int] = []
	var fam_window_totals: Dictionary = {}
	var total_arc_seasons: int = 0
	var min_active: int = 9999
	var max_active: int = 0

	for i in range(SEASONS):
		assert_ok(s.observer_step("10x", {"preset": "quiet"}, {}), "40s soak tick %d" % i)
		var st: Dictionary = _assert_active_arc_invariants(s.db, "soak_s%d" % (i + 1))
		_assert_money_ledger_conserved(s, "soak_s%d" % (i + 1))

		var cnt: int = int(st["active_count"])
		active_counts.append(cnt)
		min_active = mini(min_active, cnt)
		max_active = maxi(max_active, cnt)
		total_arc_seasons += cnt

		var fcounts: Dictionary = st["fam_counts"] as Dictionary
		for fk in fcounts:
			fam_window_totals[fk] = int(fam_window_totals.get(fk, 0)) + int(fcounts[fk])

	var p5_active: int = _percentile_int(active_counts, 0.05)
	var p50_active: int = _percentile_int(active_counts, 0.50)
	var max_fam_id: String = ""
	var max_fam_share: float = 0.0
	for fid in _ArcEngine.FAMILIES:
		var fc: int = int(fam_window_totals.get(fid, 0))
		assert_true(fc > 0, "40s soak window covers family '%s' (got %d arc-seasons)" % [fid, fc])
		var sh: float = float(fc) / float(maxi(1, total_arc_seasons))
		if sh > max_fam_share:
			max_fam_share = sh
			max_fam_id = fid

	var elapsed_sec: float = float(Time.get_ticks_usec() - t0_usec) / 1_000_000.0
	print(
		"[AC-NA-07 40s soak] min=%d p5=%d p50=%d max=%d | max_family_share=%.3f (%s) | wall=%.2fs"
		% [min_active, p5_active, p50_active, max_active, max_fam_share, max_fam_id, elapsed_sec]
	)
	assert_true(p5_active >= 60, "AC-NA-07: p5 active arcs >= 60 across 40s window (got p5=%d, min=%d)" % [p5_active, min_active])
	assert_true(max_active <= 80, "AC-NA-07: max active arcs <= 80 across 40s window (got max=%d)" % max_active)
	assert_true(
		max_fam_share <= 0.25,
		"AC-NA-07/AC-NA-08: no single family monopolizes steady-state share (max_share=%.3f for '%s' > 0.25)"
		% [max_fam_share, max_fam_id]
	)


# ==================================================================================================
# 2. AC-NA-07 & AC-NA-17: Post-1349-Born Cultivators (Real S4 Intake) Headline Late-Era Emergent Arcs
# ==================================================================================================
func test_post_1349_born_cultivators_headline_late_arcs() -> void:
	var t0_usec: int = Time.get_ticks_usec()
	var gd: GameData = _make_medium_world_gd(320)
	var s: GameSession = _new_observer_session(gd, 23)

	# Configure session at Year 1368, Season 0 so real S4 demographic intake (age 16.0)
	# stamps explicit born_year = 1368 - 16 = 1352 (>= 1350, strictly post-1349).
	const TARGET_YEAR: int = 1368
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var target_abs: int = TARGET_YEAR * spy
	s.year = TARGET_YEAR
	s.season = 0
	Ties.set_now(s.db, target_abs)
	var w_clock: Dictionary = s.db.get_record("world", "w_clock")
	if not w_clock.is_empty():
		w_clock["season"] = target_abs
		if w_clock.has("year"):
			w_clock["year"] = TARGET_YEAR
		s.db.put("world", w_clock)

	# Clear Y1200 bootstrap arcs/claims cleanly so Y1368+ arcs seed organically into the late era.
	var cleared_arcs: Dictionary = WorldDB.default_npc_arcs_record()
	s.db.put("world", cleared_arcs)

	var sect_leaders: Dictionary = {}
	for sc_v in s.db.all("sects"):
		if sc_v is Dictionary:
			var lid: String = str((sc_v as Dictionary).get("leader_id", ""))
			if lid != "":
				sect_leaders[lid] = true

	s.db.flush_all_ages()
	var initial_pids: Dictionary = {}
	var retire_candidates: Array[String] = []
	for raw_p in s.db.all("people"):
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			var pid: String = str(pd.get("id", ""))
			if pid != "":
				initial_pids[pid] = true
			var ag_v: Variant = pd.get("agent", null)
			if ag_v is Dictionary and (ag_v as Dictionary).has("arc_id"):
				var ag_copy: Dictionary = (ag_v as Dictionary).duplicate(false)
				ag_copy.erase("arc_id")
				if str(ag_copy.get("state", "")) == _Agency.STATE_IN_ARC:
					ag_copy["state"] = _Agency.STATE_IDLE
				pd["agent"] = ag_copy
				s.db.put("people", pd)
			if (
				pid != ""
				and bool(pd.get("alive", false))
				and not bool(pd.get("is_beast", false))
				and not bool(pd.get("is_player", false))
				and str(pd.get("cast_key", "")) == ""
				and not sect_leaders.has(pid)
			):
				retire_candidates.append(pid)

	# Age out 260 non-cast Y1200 cultivators past lifespan so S2 natural mortality retires them
	# with full MoneyLedger conservation and S4 demographic intake naturally spawns a fresh
	# post-1349 cohort with real S4-stamped born_year (zero manual born_year injection).
	retire_candidates.sort()
	const RETIRE_COUNT: int = 260
	var retired_n: int = mini(RETIRE_COUNT, retire_candidates.size())
	assert_true(retired_n >= 220, "enough non-cast Y1200 cultivators available to trigger S4 intake (got %d)" % retired_n)
	for i in range(retired_n):
		var rpid: String = retire_candidates[i]
		var rrec: Dictionary = s.db.get_record("people", rpid)
		rrec["age"] = 999.0
		s.db.put("people", rrec)

	# Tick 16 seasons (Y1368 -> Y1372) and verify real S4-spawned post-1349 cultivators
	# carry explicit S4-stamped born_year > 0 (>= 1350) and actively headline emergent arcs!
	var ev_next_before: int = s.db.next_id_of("events")
	const LATE_SEASONS: int = 16
	var final_active_count: int = 0
	for step_i in range(LATE_SEASONS):
		assert_ok(s.observer_step("10x", {"preset": "quiet"}, {}), "Y1368+ tick %d" % step_i)
		var st: Dictionary = _assert_active_arc_invariants(s.db, "late_era_s%d" % (step_i + 1))
		_assert_money_ledger_conserved(s, "late_era_s%d" % (step_i + 1))
		final_active_count = int(st["active_count"])

	var s4_post1349_ids: Dictionary = {}
	var s4_missing_born_year: int = 0
	var people_tbl: Dictionary = s.db.table_view("people")
	for raw_pid in people_tbl:
		var pid: String = str(raw_pid)
		if initial_pids.has(pid):
			continue
		var pv: Variant = people_tbl[raw_pid]
		if not (pv is Dictionary):
			continue
		var prec: Dictionary = pv as Dictionary
		if bool(prec.get("is_beast", false)):
			continue
		var stamped_by: int = int(prec.get("born_year", 0))
		if not prec.has("born_year") or stamped_by <= 0:
			s4_missing_born_year += 1
		else:
			assert_true(
				stamped_by >= 1350,
				"S4-spawned cultivator %s has real S4-stamped born_year >= 1350 (got %d)" % [pid, stamped_by]
			)
			s4_post1349_ids[pid] = stamped_by

	assert_eq(
		s4_missing_born_year,
		0,
		"every S4-spawned post-Y1200 cultivator must carry real S4-stamped born_year > 0 (missing=%d)" % s4_missing_born_year
	)
	assert_true(
		s4_post1349_ids.size() >= 200,
		"S4 demographic intake spawned a real post-1349 cohort (got %d)" % s4_post1349_ids.size()
	)

	var active_now: Array = s.db.npc_arcs().get("active", []) as Array
	var post1349_lead_a_active: int = 0
	var post1349_any_lead_active: int = 0
	for raw_arc in active_now:
		var arc: Dictionary = raw_arc as Dictionary
		var roles: Dictionary = arc.get("roles", {}) as Dictionary
		var la: String = str(roles.get("lead_a", ""))
		var lb: String = str(roles.get("lead_b", ""))
		var la_post: bool = s4_post1349_ids.has(la) and int((people_tbl[la] as Dictionary).get("born_year", 0)) >= 1350
		var lb_post: bool = s4_post1349_ids.has(lb) and int((people_tbl[lb] as Dictionary).get("born_year", 0)) >= 1350
		if la_post:
			post1349_lead_a_active += 1
		if la_post or lb_post:
			post1349_any_lead_active += 1

	var post1349_arc_events: int = 0
	var ev_tbl: Dictionary = s.db.table_view("events")
	var ev_next_after: int = s.db.next_id_of("events")
	for eid_n in range(ev_next_before, ev_next_after):
		var ev_v: Variant = ev_tbl.get("e%d" % eid_n, null)
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var etype: String = str(ev.get("type", ""))
		if not etype.begins_with("arc_"):
			continue
		var d: Dictionary = ev.get("data", {}) as Dictionary
		var a_id: String = str(d.get("a", ""))
		var b_id: String = str(d.get("b", ""))
		if s4_post1349_ids.has(a_id) or s4_post1349_ids.has(b_id):
			post1349_arc_events += 1

	var elapsed_sec: float = float(Time.get_ticks_usec() - t0_usec) / 1_000_000.0
	print(
		"[AC-NA-07/17 late-era Y1368+16s] active=%d | s4_spawned=%d | post1349_lead_a=%d | post1349_any_lead=%d | post1349_arc_events=%d | wall=%.2fs"
		% [final_active_count, s4_post1349_ids.size(), post1349_lead_a_active, post1349_any_lead_active, post1349_arc_events, elapsed_sec]
	)
	assert_true(
		final_active_count >= 60 and final_active_count <= 80,
		"late-era steady-state concurrency holds cleanly (60..80, got %d)" % final_active_count
	)
	assert_true(
		post1349_lead_a_active >= 10,
		"post-1349-born cultivators actively headline active arcs as lead_a (got %d)" % post1349_lead_a_active
	)
	assert_true(
		post1349_any_lead_active >= 15,
		"post-1349-born cultivators actively participate in active late-era arcs (got %d)" % post1349_any_lead_active
	)
	assert_true(
		post1349_arc_events >= 20,
		"post-1349-born cultivators headline logged late-era arc events (got %d)" % post1349_arc_events
	)


# ==================================================================================================
# 3. AC-NA-14: Mid-Arc & Mid-Travel Save/Reload Bit-Identical Determinism
# ==================================================================================================
func test_mid_arc_and_mid_travel_save_reload_bit_identical_determinism() -> void:
	var t0_usec: int = Time.get_ticks_usec()
	var gd: GameData = _make_medium_world_gd(300)
	const SEED_V: int = 77
	const TOTAL_SEASONS: int = 24
	const SPLIT_SEASON: int = 12

	var sA: GameSession = _new_observer_session(gd, SEED_V)
	var sB: GameSession = _new_observer_session(gd, SEED_V)

	# Normalize both sessions identically through load_dict once at Y1200? No — test direct continuous vs split reload!
	# Run Session A continuously for 24 seasons.
	for i in range(TOTAL_SEASONS):
		assert_ok(sA.observer_step("10x", {"preset": "quiet"}, {}), "sA tick %d" % i)

	# Run Session B for 12 seasons.
	for i in range(SPLIT_SEASON):
		assert_ok(sB.observer_step("10x", {"preset": "quiet"}, {}), "sB pre-save tick %d" % i)

	# Verify live mid-stage arcs (stage >= 2) AND active agent.travel in flight at the split point!
	var active_mid: Array = sB.db.npc_arcs().get("active", []) as Array
	var mid_stage_arcs: int = 0
	for raw_a in active_mid:
		if raw_a is Dictionary and int((raw_a as Dictionary).get("stage", 1)) >= 2:
			mid_stage_arcs += 1
	assert_true(active_mid.size() >= 60, "split point has full active emergent arcs (got %d)" % active_mid.size())
	assert_true(mid_stage_arcs > 0, "split point has live mid-stage arcs (stage >= 2, got %d)" % mid_stage_arcs)

	var in_flight_travelers: Array = _TravelResolver.active_traveler_ids(sB.db)
	assert_true(
		in_flight_travelers.size() > 0,
		"split point has live agent.travel in flight (got %d)" % in_flight_travelers.size()
	)

	# Path 1: SessionPersistence.to_dict -> SessionPersistence.load_dict (exact binary IEEE-754 precision
	# for strict SHA-256 WorldTicker.sim_projection_hash bit-identity).
	var raw_save_dict: Dictionary = _SessionPersistence.to_dict(sB, true)
	_Agency.evict_db_cache(-1)
	_TravelMatrix.clear_cache()

	var llm_d := LlmService.new(gd)
	llm_d.enabled = false
	var sB_dict := GameSession.new(gd, llm_d, TestFixtures.tree())
	sB_dict.ratings_background = false
	track_session(sB_dict)
	assert_ok(
		_SessionPersistence.load_dict(sB_dict, raw_save_dict, false),
		"SessionPersistence.load_dict (dict) mid-arc & mid-travel succeeds"
	)
	assert_eq(
		_TravelResolver.active_traveler_ids(sB_dict.db).size(),
		in_flight_travelers.size(),
		"dict-reloaded session preserves exact active traveler count in flight"
	)

	# Path 2: Full wire JSON round-trip via SessionPersistence.to_dict -> JSON.stringify (full_precision=true,
	# matching SaveStore) -> JSON.parse_string -> SessionPersistence.load_dict!
	var json_text: String = JSON.stringify(raw_save_dict, "", false, true)
	var parsed_v: Variant = JSON.parse_string(json_text)
	assert_true(parsed_v is Dictionary, "JSON.parse_string roundtrip produced Dictionary")

	_Agency.evict_db_cache(-1)
	_TravelMatrix.clear_cache()

	var llm_r := LlmService.new(gd)
	llm_r.enabled = false
	var sB_rel := GameSession.new(gd, llm_r, TestFixtures.tree())
	sB_rel.ratings_background = false
	track_session(sB_rel)
	var lr: Dictionary = _SessionPersistence.load_dict(sB_rel, parsed_v, true)
	assert_ok(lr, "SessionPersistence.load_dict (JSON) mid-arc & mid-travel succeeds")
	assert_eq(
		_TravelResolver.active_traveler_ids(sB_rel.db).size(),
		in_flight_travelers.size(),
		"JSON-reloaded session preserves exact active traveler count in flight"
	)

	# Run remaining 12 seasons on BOTH reloaded sessions.
	for i in range(SPLIT_SEASON, TOTAL_SEASONS):
		assert_ok(sB_dict.observer_step("10x", {"preset": "quiet"}, {}), "sB_dict post-load tick %d" % i)
		assert_ok(sB_rel.observer_step("10x", {"preset": "quiet"}, {}), "sB_rel post-load tick %d" % i)

	# Flush deferred SoA/caches identically before hashing & comparing.
	sA.db.to_dict(false)
	sB_dict.db.to_dict(false)
	sB_rel.db.to_dict(false)

	var tmp_a: GameSession = _load_normalized_clone_dict(gd, sA)
	var tmp_b_dict: GameSession = _load_normalized_clone_dict(gd, sB_dict)
	var hash_a: String = WorldTicker.sim_projection_hash(tmp_a.db)
	var hash_b_dict: String = WorldTicker.sim_projection_hash(tmp_b_dict.db)

	var arcs_a_json: String = _canonical_semantic_json(_arcs_core_fields(sA.db))
	var arcs_b_dict_json: String = _canonical_semantic_json(_arcs_core_fields(sB_dict.db))
	var arcs_b_json: String = _canonical_semantic_json(_arcs_core_fields(sB_rel.db))
	var ledgers_a_json: String = _canonical_semantic_json(sA.db.peek_record("world", "w_world_ledgers"))
	var ledgers_b_dict_json: String = _canonical_semantic_json(sB_dict.db.peek_record("world", "w_world_ledgers"))
	var ledgers_b_json: String = _canonical_semantic_json(sB_rel.db.peek_record("world", "w_world_ledgers"))
	var agents_a_json: String = _extract_agent_map_json(sA.db)
	var agents_b_dict_json: String = _extract_agent_map_json(sB_dict.db)
	var agents_b_json: String = _extract_agent_map_json(sB_rel.db)

	var elapsed_sec: float = float(Time.get_ticks_usec() - t0_usec) / 1_000_000.0
	print(
		"[AC-NA-14 split-reload] mid_stage_arcs=%d | in_flight_travelers=%d | dict_hash_match=%s | json_arcs_match=%s | json_ledgers_match=%s | json_agents_match=%s | wall=%.2fs"
		% [
			mid_stage_arcs,
			in_flight_travelers.size(),
			str(hash_a == hash_b_dict),
			str(arcs_a_json == arcs_b_json),
			str(ledgers_a_json == ledgers_b_json),
			str(agents_a_json == agents_b_json),
			elapsed_sec,
		]
	)

	assert_eq(
		hash_b_dict,
		hash_a,
		"AC-NA-14: WorldTicker.sim_projection_hash bit-identical across mid-arc/mid-travel reload (%s)"
		% _first_db_diff(tmp_a.db, tmp_b_dict.db)
	)
	assert_true(arcs_b_dict_json == arcs_a_json, "AC-NA-14 (dict): w_npc_arcs bit-identical")
	assert_true(ledgers_b_dict_json == ledgers_a_json, "AC-NA-14 (dict): w_world_ledgers bit-identical")
	assert_true(agents_b_dict_json == agents_a_json, "AC-NA-14 (dict): people[*].agent bit-identical")
	assert_true(arcs_b_json == arcs_a_json, "AC-NA-14 (JSON): w_npc_arcs (active, next_arc_seq, season_admitted, season_admitted_season, actor_claims) bit-identical")
	assert_true(ledgers_b_json == ledgers_a_json, "AC-NA-14 (JSON): w_world_ledgers bit-identical")
	assert_true(agents_b_json == agents_a_json, "AC-NA-14 (JSON): all people[*].agent records bit-identical")
	assert_eq(sB_rel.db.next_id_of("events"), sA.db.next_id_of("events"), "AC-NA-14 (JSON): exact same event count across full JSON wire roundtrip")


# ==================================================================================================
# 4. AC-NA-14 & AC-NA-07: Legacy SAVE_VERSION = 3 Save Without w_npc_arcs Loads & Warms Up
# ==================================================================================================
func test_legacy_v3_save_without_w_npc_arcs_loads_and_warms_up() -> void:
	var t0_usec: int = Time.get_ticks_usec()
	var gd: GameData = _make_medium_world_gd(300)
	var s_src: GameSession = _new_observer_session(gd, 41)
	assert_ok(s_src.observer_step("10x", {"preset": "quiet"}, {}), "source session ticks 1 season before legacy strip")

	# Serialize valid SAVE_VERSION = 3 save dict and strip w_npc_arcs + agent.arc_id to simulate a pre-Phase-4 v3 save.
	var save_dict: Dictionary = _SessionPersistence.to_dict(s_src, true)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(save_dict, "", false, true)) as Dictionary
	assert_eq(int(parsed.get("version", -1)), _SessionPersistence.SAVE_VERSION, "save is SAVE_VERSION = 3")

	var raw_world: Dictionary = parsed["db"]["tables"]["world"] as Dictionary
	raw_world.erase(WorldDB.NPC_ARCS_RECORD_ID)
	assert_false(raw_world.has(WorldDB.NPC_ARCS_RECORD_ID), "stripped w_npc_arcs from legacy v3 save")

	var raw_people: Dictionary = parsed["db"]["tables"]["people"] as Dictionary
	for pid_k in raw_people:
		var pv: Variant = raw_people[pid_k]
		if pv is Dictionary and (pv as Dictionary).get("agent", null) is Dictionary:
			var ag: Dictionary = (pv as Dictionary)["agent"] as Dictionary
			ag.erase("arc_id")
			if str(ag.get("state", "")) == _Agency.STATE_IN_ARC:
				ag["state"] = _Agency.STATE_IDLE

	_Agency.evict_db_cache(-1)
	_TravelMatrix.clear_cache()

	var llm_leg := LlmService.new(gd)
	llm_leg.enabled = false
	var s_leg := GameSession.new(gd, llm_leg, TestFixtures.tree())
	s_leg.ratings_background = false
	track_session(s_leg)

	var lr: Dictionary = _SessionPersistence.load_dict(s_leg, parsed, true)
	assert_ok(lr, "legacy v3 save without w_npc_arcs loads with zero errors")
	assert_true(Array(lr.get("warnings", [])).is_empty(), "legacy v3 load produces zero warnings")

	# Tick 10 seasons (warmup_seasons = 10) and verify arc_warmup_cap = 10 ramps active arcs to 60..80.
	const WARMUP_SEASONS: int = 10
	var max_admitted_in_season: int = 0
	var trajectory: Array[int] = []
	for step_i in range(WARMUP_SEASONS):
		assert_ok(s_leg.observer_step("10x", {"preset": "quiet"}, {}), "legacy warmup tick %d" % step_i)
		var st: Dictionary = _assert_active_arc_invariants(s_leg.db, "legacy_warmup_s%d" % (step_i + 1))
		_assert_money_ledger_conserved(s_leg, "legacy_warmup_s%d" % (step_i + 1))
		var arcs_now: Dictionary = s_leg.db.npc_arcs()
		var admitted_now: int = int(arcs_now.get("season_admitted", 0))
		assert_true(
			admitted_now <= 10,
			"warmup season %d season_admitted <= arc_warmup_cap (10), got %d" % [step_i + 1, admitted_now]
		)
		max_admitted_in_season = maxi(max_admitted_in_season, admitted_now)
		trajectory.append(int(st["active_count"]))

	var final_active: int = trajectory[trajectory.size() - 1]
	var elapsed_sec: float = float(Time.get_ticks_usec() - t0_usec) / 1_000_000.0
	print(
		"[AC-NA-14 legacy-v3 warmup] trajectory=%s | max_admitted_per_season=%d | wall=%.2fs"
		% [str(trajectory), max_admitted_in_season, elapsed_sec]
	)
	assert_true(
		max_admitted_in_season > 6 and max_admitted_in_season <= 10,
		"arc_warmup_cap = 10 actively accelerated ramp above max_new_arcs_per_season=6 (got peak=%d)" % max_admitted_in_season
	)
	assert_true(
		final_active >= 60 and final_active <= 80,
		"legacy v3 save warms up to 60..80 active arcs within 10 seasons (got %d; trajectory=%s)"
		% [final_active, str(trajectory)]
	)


# ==================================================================================================
# 5. AC-NA-12 (48-Season Smoke): S11 Compaction Hygiene & Gzipped .sav Budget <= 25.00 MiB
#    Scope note: checks 48-season S11 pruning and the 48-season gzipped .sav budget; full
#    800-season Y1400 save size is verified by tools/qa/phase4_gate2_soak.gd.
# ==================================================================================================
func test_s11_compaction_hygiene_and_save_size_under_25_mib() -> void:
	var t0_usec: int = Time.get_ticks_usec()
	var gd: GameData = TestFixtures.game_data()
	var s: GameSession = _new_observer_session(gd, 55)

	# Advance 48 seasons (12 years, Y1200 -> Y1212, crossing npc_agency_keep_years = 10 on Spring Y1211).
	const COMPACT_SEASONS: int = 48
	var y1200_routine_agency_eids: Array[String] = []
	var y1200_captured: bool = false
	var total_arc_events: int = 0
	var total_duel_events: int = 0
	var total_agency_events: int = 0

	for i in range(COMPACT_SEASONS):
		var ev_before: int = s.db.next_id_of("events")
		assert_ok(s.observer_step("10x", {"preset": "quiet"}, {}), "48s compaction tick %d" % i)
		_assert_money_ledger_conserved(s, "compact_s%d" % (i + 1))

		var ev_after: int = s.db.next_id_of("events")
		var ev_tbl: Dictionary = s.db.table_view("events")
		for eid_n in range(ev_before, ev_after):
			var eid: String = "e%d" % eid_n
			var ev_v: Variant = ev_tbl.get(eid, null)
			if not (ev_v is Dictionary):
				continue
			var ev: Dictionary = ev_v as Dictionary
			var etype: String = str(ev.get("type", ""))
			if etype.begins_with("arc_"):
				total_arc_events += 1
			if etype == "npc_agency":
				total_agency_events += 1
				var d: Dictionary = ev.get("data", {}) as Dictionary
				if int(ev.get("year", -1)) == 1200 and not bool(d.get("divine", false)) and str(d.get("arc_id", "")) == "":
					y1200_routine_agency_eids.append(eid)
			var data_d: Dictionary = ev.get("data", {}) as Dictionary
			if bool(data_d.get("has_duel", false)) or bool(data_d.get("duel", false)) or etype == "tick_duel":
				total_duel_events += 1

		if i == 3:
			y1200_captured = true

	assert_true(y1200_captured, "completed Year 1200 capture")
	assert_true(total_arc_events > 0, "emergent arcs emitted events across 48 seasons (got %d)" % total_arc_events)
	assert_true(total_duel_events > 0, "duels occurred across 48 seasons (got %d)" % total_duel_events)
	assert_true(total_agency_events > 0, "npc_agency events occurred across 48 seasons (got %d)" % total_agency_events)
	assert_true(
		y1200_routine_agency_eids.size() > 0,
		"Year 1200 produced routine npc_agency events before S11 pruning (got %d)" % y1200_routine_agency_eids.size()
	)

	# After 48 seasons (Spring Y1211 S11 ran with npc_agency_keep_years = 10 -> cutoff 1201):
	# Verify Year 1200 routine npc_agency events were pruned (allowing only tie-cause protected survivors, if any).
	var tie_causes: Dictionary = {}
	for raw_t in s.db.all("ties"):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		for tk in ["soft", "debt"]:
			var tv: Variant = t.get(tk, null)
			if tv is Dictionary:
				var td: Dictionary = tv as Dictionary
				var c_v: Variant = td.get("cause", null)
				if c_v is Dictionary and str((c_v as Dictionary).get("event", "")) != "":
					tie_causes[str((c_v as Dictionary)["event"])] = true
				var dir_v: Variant = td.get("dir", null)
				if dir_v is Dictionary:
					for raw_dv in (dir_v as Dictionary).values():
						if raw_dv is Dictionary:
							var dc_v: Variant = (raw_dv as Dictionary).get("cause", null)
							if dc_v is Dictionary and str((dc_v as Dictionary).get("event", "")) != "":
								tie_causes[str((dc_v as Dictionary)["event"])] = true

	var pruned_y1200_count: int = 0
	var unpruned_routine_y1200: int = 0
	for eid in y1200_routine_agency_eids:
		if not s.db.has_record("events", eid):
			pruned_y1200_count += 1
		elif not tie_causes.has(eid):
			unpruned_routine_y1200 += 1

	assert_true(pruned_y1200_count > 0, "S11 pruned old Year 1200 routine npc_agency events (pruned=%d)" % pruned_y1200_count)
	assert_eq(
		unpruned_routine_y1200,
		0,
		"zero unprotected Year 1200 routine npc_agency events remain after Y1211 Spring S11 (got %d)" % unpruned_routine_y1200
	)

	# Verify w_npc_arcs invariants & recent_closed_ids bounded <= 64.
	var arcs_rec: Dictionary = s.db.npc_arcs()
	var recent_closed: Array = arcs_rec.get("recent_closed_ids", []) as Array
	assert_true(
		recent_closed.size() <= 64,
		"w_npc_arcs.recent_closed_ids.size() <= 64 (got %d)" % recent_closed.size()
	)
	_assert_active_arc_invariants(s.db, "compact_final_s48")

	# Serialize SAVE_VERSION = 3 JSON and assert the 48-season gzipped .sav budget (matching
	# SaveStore's FileAccess.COMPRESSION_GZIP on-disk format) stays strictly <= 25.00 MiB.
	# Full 800-season Y1400 save size is verified by tools/qa/phase4_gate2_soak.gd.
	var save_dict: Dictionary = _SessionPersistence.to_dict(s, false)
	assert_eq(int(save_dict.get("version", -1)), _SessionPersistence.SAVE_VERSION, "serialized save is SAVE_VERSION = 3")
	var json_str: String = JSON.stringify(save_dict, "", false, true)
	var utf8_buf: PackedByteArray = json_str.to_utf8_buffer()
	var utf8_bytes: int = utf8_buf.size()
	var gzip_buf: PackedByteArray = utf8_buf.compress(FileAccess.COMPRESSION_GZIP)
	var gzip_bytes: int = gzip_buf.size()
	var utf8_mib: float = float(utf8_bytes) / float(1024 * 1024)
	var gzip_mib: float = float(gzip_bytes) / float(1024 * 1024)
	var elapsed_sec: float = float(Time.get_ticks_usec() - t0_usec) / 1_000_000.0
	print(
		"[AC-NA-12 48s smoke compaction] y1200_agency_pruned=%d/%d | recent_closed=%d/64 | gzip_sav=%d (%.2f MiB / 25.00 MiB) | raw_utf8=%.2f MiB | wall=%.2fs"
		% [pruned_y1200_count, y1200_routine_agency_eids.size(), recent_closed.size(), gzip_bytes, gzip_mib, utf8_mib, elapsed_sec]
	)
	assert_true(
		gzip_bytes > 0 and gzip_bytes <= _MAX_SAVE_BYTES,
		"AC-NA-12 (48-season smoke): gzipped SAVE_VERSION = 3 .sav must stay <= 25.00 MiB (got %.2f MiB / %d bytes; raw UTF-8=%.2f MiB; full 800-season Y1400 save size verified by tools/qa/phase4_gate2_soak.gd)"
		% [gzip_mib, gzip_bytes, utf8_mib]
	)
