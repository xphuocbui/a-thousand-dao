extends DaoTestSuite
## Integration tests for Phase 4 Emergent NPC Arc Guardrails (`AC-NA-07`, `AC-NA-08`, `AC-NA-09`, `AC-NA-16`).
## Covers:
## 1) `CastLifeEngine` (`4/2` caps) vs `forbidden_bond` bidirectional `actor_claims` lock.
## 2) `CastLifeEngine.is_player_courting` yield (attitude & romance flag) -> `FALLBACK_RESOLVED` (`"player_courting"`).
## 3) Premature actor death via `WorldTicker.npc_death()` -> `FALLBACK_RESOLVED` (`"actor_died"`),
##    zero ghost text, clean claim & `agent.arc_id` release, and `MoneyLedger |gap| < 1e-5`.
## 4) Immediate possession (`GameSession.possess_npc()`) -> `FALLBACK_RESOLVED` (`"actor_possessed"`).
## 5) God Mode `trigger_arc` (`NpcAgencyEngine.seed_arc_for`) `cause_ref` & `season_admitted`,
##    plus `GameQuery.active_arcs()` Mortal Fog-of-War (`attitude >= 30` / `Ask Rumours` `rumour_seen`) vs Observer omniscience.

const ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const CastLife := preload("res://src/gameplay/world/cast_life_engine.gd")


func after_test() -> void:
	Agency.evict_db_cache(-1)
	super.after_test()


func _make_session(seed_v: int, start_mode: String, enable_sandbox: bool = false) -> GameSession:
	var gd: GameData = TestFixtures.small_game_data(false)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	var spec := {
		"mode": "roll",
		"name": "Hộ Đạo Thử",
		"gender": "male",
		"origin": "tan_tu",
		"playthrough_mode": KarmicRules.MODE_CONTINUE,
		"playthrough_id": "pt_arc_guard_%d_%s" % [seed_v, start_mode],
	}
	var res: Dictionary = s.new_game_with_world(seed_v, spec, TestFixtures.cached_world(seed_v, gd), start_mode)
	assert_ok(res, "new_game_with_world(%s) succeeded" % start_mode)
	s.pending_event = {}
	if enable_sandbox:
		assert_ok(s.enable_sandbox_mode(), "enable_sandbox_mode() succeeded")
	return s


func _find_unclaimed_humans(s: GameSession, need: int, romance_ready: bool = false) -> Array[String]:
	var out: Array[String] = []
	var abs_s: int = s.season_index()
	var pl_id: String = s.player.id if s.player != null else ""
	var sects_tbl: Dictionary = s.db.table_view("sects")
	for raw_p in s.db.living():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == pl_id or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		if WorldTicker.is_actor_claimed(s.db, pid, abs_s):
			continue
		if romance_ready:
			if float(p.get("age", 0.0)) < InteractionRules.ROMANCE_MIN_AGE:
				continue
			var ms: String = str(p.get("marital_status", "single")).strip_edges().to_lower()
			if ms != "" and ms != "single":
				continue
			if Ties.dao_lu_of(s.db, pid) != "":
				continue
			var sid: String = str(p.get("sect_id", "")).strip_edges()
			if sid != "" and sects_tbl.has(sid):
				var pol: String = str((sects_tbl[sid] as Dictionary).get("marriage_policy", "")).strip_edges().to_lower()
				if pol == "celibate_strict" or pol == "celibate_elders":
					continue
			var compatible: bool = true
			for prev_id in out:
				if Ties.has_pin(s.db, pid, prev_id, "kin") or Ties.has_pin(s.db, pid, prev_id, "su_do"):
					compatible = false
					break
				if str(p.get("parent_id", "")) == prev_id or str(p.get("master_id", "")) == prev_id:
					compatible = false
					break
				var prev_rec: Dictionary = s.db.peek_record("people", prev_id)
				if str(prev_rec.get("parent_id", "")) == pid or str(prev_rec.get("master_id", "")) == pid:
					compatible = false
					break
			if not compatible:
				continue
		out.append(pid)
		if out.size() >= need:
			break
	return out


func _find_arc_in_active(db: WorldDB, arc_id: String) -> Dictionary:
	var arcs_rec: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	for raw_a in Array(arcs_rec.get("active", [])):
		if raw_a is Dictionary and str((raw_a as Dictionary).get("arc_id", "")) == arc_id:
			return raw_a as Dictionary
	return {}


func _find_row_in_active_arcs(view: Dictionary, arc_id: String) -> Dictionary:
	for raw_r in Array(view.get("rows", [])):
		if raw_r is Dictionary and str((raw_r as Dictionary).get("arc_id", "")) == arc_id:
			return raw_r as Dictionary
	return {}


func _make_courtship_def(cid: String, ca: String, cb: String) -> Dictionary:
	return {
		"id": cid,
		"actor_a": ca,
		"actor_b": cb,
		"stages": [
			{
				"stage": 1,
				"min_year": 1220,
				"min_seasons_since_prev": 0,
				"branches": [
					{
						"branch_id": "spark",
						"headline_en": "Spark %s" % cid,
						"text_en": "Courtship %s began." % cid,
					}
				],
			},
			{
				"stage": 2,
				"min_year": 1220,
				"min_seasons_since_prev": 8,
				"branches": [
					{
						"branch_id": "vow",
						"outcome": "parted",
						"headline_en": "End %s" % cid,
						"text_en": "Courtship %s concluded." % cid,
					}
				],
			},
		],
	}


# --- 1. CastLifeEngine (4/2 caps) vs forbidden_bond Bidirectional Lock ----------------------------


func test_cast_life_4_2_caps_vs_forbidden_bond_bidirectional_actor_claims_lock() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "72001", "start_year": 1200, "start_abs_season": 4800})
	db.put("world", {"id": "w_clock", "year": 1220, "season": 0})
	db.ensure_npc_arcs()
	db.add("places", {"id": "l_0", "continent_id": 1, "name": "Thanh Van Peak", "density": 1.5, "danger": 1})
	db.add("sects", {"id": "s_open", "name": "Thanh Van Tong", "status": "active", "marriage_policy": "open", "place_id": "l_0"})

	# Seed 7 courtship/free cast NPCs + 5 dedicated scenario cast NPCs to test 4/2 seasonal caps.
	var cast_specs := [
		["p1", "ck_a1", "male"],
		["p2", "ck_b1", "female"],
		["p3", "ck_a2", "male"],
		["p4", "ck_b2", "female"],
		["p5", "ck_a3", "male"],
		["p6", "ck_b3", "female"],
		["p7", "ck_free", "female"],
		["p8", "ck_sc_1", "male"],
		["p9", "ck_sc_2", "female"],
		["p10", "ck_sc_3", "male"],
		["p11", "ck_sc_4", "female"],
		["p12", "ck_sc_5", "male"],
	]
	var featured_roster: Array = []
	for spec in cast_specs:
		featured_roster.append(spec[1])
		db.add("people", {
			"id": spec[0],
			"cast_key": spec[1],
			"name": "Cast %s" % spec[1],
			"alive": true,
			"is_beast": false,
			"is_player": false,
			"gender": spec[2],
			"age": 28.0,
			"marital_status": "single",
			"location_id": "l_0",
			"sect_id": "s_open",
			"sect_rank": "noi_mon",
			"realm_index": 2,
			"stage": 0,
			"power": 300.0,
			"linh_thach": 200.0,
		})

	var scenarios: Array = []
	for si in range(1, 6):
		scenarios.append({
			"id": "sc_cap_%d" % si,
			"category": "expedition",
			"year_min": 1220,
			"year_max": 1350,
			"cooldown_seasons": 4,
			"max_fires": 1,
			"actors": [
				{"slot": "a", "cast_keys": ["ck_sc_%d" % si]},
			],
			"outcomes": [
				{
					"id": "ok_%d" % si,
					"weight": 100,
					"headline_en": "Scenario %d at {place}" % si,
					"text_en": "{a} completed scenario %d at {place}." % si,
				}
			],
		})

	var override_doc := {
		"max_scenarios_per_season": 4,
		"max_courtships_per_season": 2,
		"featured_cast": featured_roster,
		"timed_arrivals": [],
		"courtship_arcs": [
			_make_courtship_def("ct_01", "ck_a1", "ck_b1"),
			_make_courtship_def("ct_02", "ck_a2", "ck_b2"),
			_make_courtship_def("ct_03", "ck_a3", "ck_b3"),
		],
		"scenarios": scenarios,
	}

	var rng := RandomNumberGenerator.new()
	rng.seed = 72001
	var abs_s: int = 1220 * 4
	CastLife.tick_season(db, gd, rng, 1220, 0, [], null, null, "", override_doc)

	# Verify 4/2 seasonal caps: at most 2 courtships advanced & at most 4 scenarios fired!
	var cl_st: Dictionary = CastLife.state(db)
	var ct_map: Dictionary = cl_st.get("courtships", {}) as Dictionary
	var sc_hist: Dictionary = cl_st.get("scenario_history", {}) as Dictionary
	assert_eq(ct_map.size(), 2, "CastLifeEngine enforces max_courtships_per_season == 2")
	assert_eq(sc_hist.size(), 4, "CastLifeEngine enforces max_scenarios_per_season == 4")
	assert_eq(int(Dictionary(ct_map.get("ct_01", {})).get("stage", 0)), 1, "ct_01 advanced to stage 1")
	assert_eq(int(Dictionary(ct_map.get("ct_02", {})).get("stage", 0)), 1, "ct_02 advanced to stage 1")
	assert_false(ct_map.has("ct_03"), "ct_03 deferred by 2/season courtship cap")

	# Direction A: Active CastLifeEngine courtship claims p1 & p2 -> NpcArcEngine forbidden_bond REJECTED!
	var claims_a: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("actor_claims", {}) as Dictionary
	assert_eq(str(Dictionary(claims_a.get("p1", {})).get("owner", "")), CastLife.CLAIM_OWNER, "p1 claimed by cast_life")
	assert_eq(str(Dictionary(claims_a.get("p2", {})).get("owner", "")), CastLife.CLAIM_OWNER, "p2 claimed by cast_life")

	var ev_before_rej: int = db.count("events")
	var rej_a: Dictionary = ArcEngine.seed_arc_for(db, gd, abs_s, 72001, {
		"family": "forbidden_bond",
		"target_id": "p1",
		"secondary_id": "p7",
	})
	var rej_b: Dictionary = ArcEngine.seed_arc_for(db, gd, abs_s, 72001, {
		"family": "forbidden_bond",
		"target_id": "p7",
		"secondary_id": "p2",
	})
	assert_false(bool(rej_a.get("ok", true)), "forbidden_bond on cast_life-claimed actor_a is rejected")
	assert_eq(str(rej_a.get("reason", "")), "actor_already_claimed", "rejects with actor_already_claimed for actor_a")
	assert_false(bool(rej_b.get("ok", true)), "forbidden_bond on cast_life-claimed actor_b is rejected")
	assert_eq(str(rej_b.get("reason", "")), "actor_already_claimed", "rejects with actor_already_claimed for actor_b")
	assert_eq(db.count("events"), ev_before_rej, "rejected forbidden_bond emits ZERO chronicle events")

	# Direction B (vice-versa): Seed forbidden_bond on unclaimed (p5, p6) -> CastLifeEngine skips ct_03 cleanly!
	var fb_ok: Dictionary = ArcEngine.seed_arc_for(db, gd, abs_s, 72001, {
		"family": "forbidden_bond",
		"target_id": "p5",
		"secondary_id": "p6",
	})
	assert_ok(fb_ok, "forbidden_bond succeeds on unclaimed pair (p5, p6)")
	var fb_arc_id: String = str(fb_ok["arc_id"])
	var claims_b: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("actor_claims", {}) as Dictionary
	assert_eq(str(Dictionary(claims_b.get("p5", {})).get("owner", "")), "arc", "p5 claimed by arc")
	assert_eq(str(Dictionary(claims_b.get("p6", {})).get("owner", "")), "arc", "p6 claimed by arc")

	# Next season tick of CastLifeEngine must skip ct_03 because (p5, p6) are locked by forbidden_bond!
	CastLife.tick_season(db, gd, rng, 1220, 1, [], null, null, "", override_doc)
	var cl_st2: Dictionary = CastLife.state(db)
	assert_false((cl_st2.get("courtships", {}) as Dictionary).has("ct_03"), "CastLifeEngine skips ct_03 while (p5, p6) hold forbidden_bond lock")
	var claims_after: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("actor_claims", {}) as Dictionary
	assert_eq(str(Dictionary(claims_after.get("p5", {})).get("owner", "")), "arc", "p5 remains claimed by arc")
	assert_eq(str(Dictionary(claims_after.get("p5", {})).get("ref_id", "")), fb_arc_id, "p5 ref_id unchanged")


# --- 2. CastLifeEngine.is_player_courting Yield (AC-NA-08) ----------------------------------------


func test_player_courting_yields_forbidden_bond_to_fallback_resolved() -> void:
	var s: GameSession = _make_session(7202, "mortal", false)
	var pair: Array[String] = _find_unclaimed_humans(s, 2, true)
	assert_eq(pair.size(), 2, "found 2 romance-eligible unclaimed humans in mortal session")
	var lead_a: String = pair[0]
	var lead_b: String = pair[1]

	# Ensure both start at attitude 0 so is_player_courting == false at seed time.
	var pa: Dictionary = s.db.get_record("people", lead_a)
	var pb: Dictionary = s.db.get_record("people", lead_b)
	pa["attitude"] = 0
	pb["attitude"] = 0
	s.db.put("people", pa)
	s.db.put("people", pb)

	var abs_now: int = s.season_index()
	assert_false(CastLife.is_player_courting(s.db, s.gd, lead_a, s.player.id, [], abs_now), "precondition: player not yet courting lead_a")

	var seeded: Dictionary = ArcEngine.seed_arc_for(s.db, s.gd, abs_now, s.seed_value, {
		"family": "forbidden_bond",
		"target_id": lead_a,
		"secondary_id": lead_b,
	})
	assert_ok(seeded, "seeded forbidden_bond arc on (lead_a, lead_b)")
	var arc_id: String = str(seeded["arc_id"])
	assert_false(_find_arc_in_active(s.db, arc_id).is_empty(), "arc is active before player courtship")
	assert_eq(str(Dictionary(s.db.peek_record("people", lead_a).get("agent", {})).get("arc_id", "")), arc_id, "lead_a agent.arc_id bound")

	# Raise player courtship attitude on lead_a so CastLifeEngine.is_player_courting == true.
	var pa_court: Dictionary = s.db.get_record("people", lead_a)
	pa_court["attitude"] = CastLife.PLAYER_COURT_ATTITUDE_THRESHOLD
	s.db.put("people", pa_court)

	var next_abs: int = abs_now + 1
	assert_true(
		CastLife.is_player_courting(s.db, s.gd, lead_a, s.player.id, [], next_abs),
		"CastLifeEngine.is_player_courting returns true after raising attitude"
	)

	@warning_ignore("integer_division")
	var next_yr: int = next_abs / 4
	var next_sn: int = next_abs % 4
	var tr: Dictionary = ArcEngine.tick_season(s.db, s.gd, next_abs, s.seed_value, {
		"year": next_yr,
		"season": next_sn,
		"player_id": s.player.id,
		"ticker": s.ticker,
	})
	assert_true(int(tr["fallback"]) >= 1, "player courtship triggered FALLBACK_RESOLVED")
	assert_true(_find_arc_in_active(s.db, arc_id).is_empty(), "forbidden_bond arc removed from w_npc_arcs.active")

	var claims: Dictionary = s.db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("actor_claims", {}) as Dictionary
	assert_true(str(Dictionary(claims.get(lead_a, {})).get("ref_id", "")) != arc_id, "actor_claims released for lead_a")
	assert_true(str(Dictionary(claims.get(lead_b, {})).get("ref_id", "")) != arc_id, "actor_claims released for lead_b")
	assert_true(str(Dictionary(s.db.peek_record("people", lead_a).get("agent", {})).get("arc_id", "")) != arc_id, "lead_a agent.arc_id cleared")
	assert_true(str(Dictionary(s.db.peek_record("people", lead_b).get("agent", {})).get("arc_id", "")) != arc_id, "lead_b agent.arc_id cleared")

	var found_yield_ev: bool = false
	for raw_eid in Array(tr["event_ids"]):
		var ev: Dictionary = s.db.peek_record("events", str(raw_eid))
		var data: Dictionary = ev.get("data", {}) as Dictionary
		if str(data.get("arc_id", "")) != arc_id:
			continue
		assert_eq(str(ev.get("type", "")), "arc_fallback_resolved", "only clean fallback event emitted for yielded arc")
		assert_eq(str(data.get("fallback_reason", "")), "player_courting", "fallback_reason == 'player_courting'")
		var txt: String = str(ev.get("text", ""))
		assert_true(txt != "", "fallback chronicle has non-empty text")
		assert_false(txt.contains("{") or txt.contains("}"), "fallback chronicle contains zero unresolved placeholders")
		found_yield_ev = true
	assert_true(found_yield_ev, "logged arc_fallback_resolved event for player_courting yield")


# --- 3. Premature Actor Death -> FALLBACK_RESOLVED & MoneyLedger Conservation (AC-NA-08, AC-NA-09)


func test_premature_actor_death_triggers_clean_fallback_and_money_conservation() -> void:
	var s: GameSession = _make_session(7203, "observer", false)
	assert_true(s.db.count(WorldEconomy.TABLE) > 0, "precondition: WorldEconomy enabled for MoneyLedger conservation")

	# Clear bootstrap active arcs so our test arc is isolated and deterministic (and no ripple steals lead_a).
	var arcs_init: Dictionary = s.db.ensure_npc_arcs()
	for raw_a in Array(arcs_init.get("active", [])):
		if raw_a is Dictionary:
			var roles: Dictionary = (raw_a as Dictionary).get("roles", {}) as Dictionary
			for raw_pid in roles.values():
				s.db.set_person_agent_raw(str(raw_pid), null, false)
	arcs_init["active"] = []
	arcs_init["actor_claims"] = {}
	arcs_init["season_admitted"] = 0
	arcs_init["season_admitted_season"] = -1
	s.db.put("world", arcs_init)

	var trio: Array[String] = _find_unclaimed_humans(s, 3, false)
	assert_eq(trio.size(), 3, "found 3 living unclaimed humans (lead_a, lead_b, killer)")
	var lead_a: String = trio[0]
	var lead_b: String = trio[1]
	var killer_id: String = trio[2]
	var lead_a_name: String = str(s.db.peek_record("people", lead_a).get("name", lead_a))
	var place_id: String = str(s.db.peek_record("people", lead_b).get("location_id", ""))

	# Ensure lead_b carries spirit stones so npc_death inheritance / purse conservation is exercised.
	s.db.sync_purse(lead_b)
	var pb_prep: Dictionary = s.db.get_record("people", lead_b)
	pb_prep["linh_thach"] = 500.0
	s.db.put("people", pb_prep)

	var abs_now: int = s.season_index()
	var seeded: Dictionary = ArcEngine.seed_arc_for(s.db, s.gd, abs_now, s.seed_value, {
		"family": "blood_vendetta",
		"target_id": lead_a,
		"secondary_id": lead_b,
	})
	assert_ok(seeded, "seeded blood_vendetta arc on (lead_a, lead_b)")
	var arc_id: String = str(seeded["arc_id"])
	assert_eq(str(Dictionary(s.db.peek_record("people", lead_a).get("agent", {})).get("arc_id", "")), arc_id, "lead_a bound to arc")

	# Cap seasonal admissions for next_abs so Phase 3 cannot organically/ripple re-bind lead_a on the same tick,
	# proving clean Phase 1 release of actor_claims & agent.arc_id.
	var next_abs: int = abs_now + 1
	var arcs_cap: Dictionary = s.db.ensure_npc_arcs()
	arcs_cap["season_admitted"] = 10
	arcs_cap["season_admitted_season"] = next_abs
	s.db.put("world", arcs_cap)

	var ledger := MoneyLedger.new(s.db, null)
	ledger.open_season()

	# Kill lead_b via canonical WorldTicker.npc_death().
	var pb_live: Dictionary = s.db.get_record("people", lead_b)
	var death_eids: Array = s.ticker.npc_death(
		pb_live,
		s.year,
		s.season,
		"Tử trận",
		"duel",
		killer_id,
		"tick_duel_kill",
		{"a": killer_id, "b": lead_b, "place": place_id},
		null,
		null,
		ledger
	)
	assert_true(not death_eids.is_empty(), "WorldTicker.npc_death() logged death event")
	assert_false(bool(s.db.peek_record("people", lead_b).get("alive", true)), "lead_b is dead before arc tick")

	# Tick 1 season: Phase 1 must immediately close the arc with FALLBACK_RESOLVED ("actor_died").
	@warning_ignore("integer_division")
	var next_yr: int = next_abs / 4
	var next_sn: int = next_abs % 4
	var tr: Dictionary = ArcEngine.tick_season(s.db, s.gd, next_abs, s.seed_value, {
		"year": next_yr,
		"season": next_sn,
		"player_id": "",
		"ticker": s.ticker,
		"money": ledger,
	})
	assert_eq(int(tr["fallback"]), 1, "premature death triggered exactly 1 FALLBACK_RESOLVED")
	assert_true(_find_arc_in_active(s.db, arc_id).is_empty(), "dead-actor arc removed from w_npc_arcs.active")
	assert_false(WorldTicker.is_actor_claimed(s.db, lead_a, next_abs), "survivor lead_a claim released")
	assert_false(WorldTicker.is_actor_claimed(s.db, lead_b, next_abs), "fallen lead_b claim released")
	assert_eq(
		str(Dictionary(s.db.peek_record("people", lead_a).get("agent", {})).get("arc_id", "")),
		"",
		"survivor lead_a agent.arc_id cleared"
	)

	var found_fb: bool = false
	for raw_eid in Array(tr["event_ids"]):
		var ev: Dictionary = s.db.peek_record("events", str(raw_eid))
		var data: Dictionary = ev.get("data", {}) as Dictionary
		if str(data.get("arc_id", "")) != arc_id:
			continue
		var etype: String = str(ev.get("type", ""))
		assert_eq(etype, "arc_fallback_resolved", "ZERO stage/duel ghost events emitted for dead actor's arc")
		assert_eq(str(data.get("fallback_reason", "")), "actor_died", "fallback_reason == 'actor_died'")
		assert_eq(str(data.get("survivor", "")), lead_a, "fallback records survivor == lead_a")
		assert_eq(str(data.get("fallen", "")), lead_b, "fallback records fallen == lead_b")
		var txt: String = str(ev.get("text", ""))
		assert_true(txt.contains(lead_a_name), "emitted fallback chronicle names survivor '%s' (got '%s')" % [lead_a_name, txt])
		assert_false(txt.contains("{") or txt.contains("}"), "no unresolved placeholders in fallback chronicle")
		found_fb = true
	assert_true(found_fb, "logged actor_died fallback chronicle event")

	var gap: float = absf(float(ledger.season_check().get("gap", 999.0)))
	assert_true(gap < 1e-5, "MoneyLedger conservation |gap| < 1e-5 after npc_death + arc fallback (got %.8f)" % gap)


# --- 4. Possession (possess_npc) -> Immediate FALLBACK_RESOLVED (AC-NA-08) -------------------------


func test_possess_npc_immediately_resolves_arc_to_fallback_and_releases_claims() -> void:
	var s: GameSession = _make_session(7204, "observer", true)
	var pair: Array[String] = _find_unclaimed_humans(s, 2, false)
	assert_eq(pair.size(), 2, "found 2 unclaimed humans in observer session")
	var lead_a: String = pair[0]
	var lead_b: String = pair[1]

	var seeded: Dictionary = Agency.seed_arc_for(s.db, s.gd, s.season_index(), s.seed_value, {
		"family": "prodigy_rivalry",
		"target_id": lead_a,
		"secondary_id": lead_b,
	})
	assert_ok(seeded, "seeded prodigy_rivalry arc on (lead_a, lead_b)")
	var arc_id: String = str(seeded["arc_id"])
	assert_false(_find_arc_in_active(s.db, arc_id).is_empty(), "precondition: arc is active before possession")
	assert_true(WorldTicker.is_actor_claimed(s.db, lead_a, s.season_index()), "precondition: lead_a claimed")
	assert_true(WorldTicker.is_actor_claimed(s.db, lead_b, s.season_index()), "precondition: lead_b claimed")
	assert_eq(str(Dictionary(s.db.peek_record("people", lead_b).get("agent", {})).get("arc_id", "")), arc_id, "precondition: lead_b agent.arc_id bound")

	var ev_count_before: int = s.db.count("events")
	var pres: Dictionary = s.possess_npc(lead_a, true)
	assert_ok(pres, "possess_npc(lead_a, true) succeeded")
	assert_eq(s.session_mode(), GameSession.MODE_POSSESSED_SANDBOX, "session entered POSSESSED_SANDBOX")

	# Immediately (zero ticks!): arc leaves active, claims released, lead_b agent.arc_id cleared.
	assert_true(_find_arc_in_active(s.db, arc_id).is_empty(), "possessed actor's arc immediately left w_npc_arcs.active")
	var claims: Dictionary = s.db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("actor_claims", {}) as Dictionary
	assert_false(claims.has(lead_a), "actor_claims released for possessed lead_a")
	assert_false(claims.has(lead_b), "actor_claims released for co-lead lead_b")
	assert_eq(
		str(Dictionary(s.db.peek_record("people", lead_b).get("agent", {})).get("arc_id", "")),
		"",
		"co-lead lead_b agent.arc_id cleared immediately upon possession"
	)

	var found_poss_fb: bool = false
	for raw_ev in s.db.all("events"):
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		if str(ev.get("type", "")) != "arc_fallback_resolved":
			continue
		var data: Dictionary = ev.get("data", {}) as Dictionary
		if str(data.get("arc_id", "")) == arc_id and str(data.get("fallback_reason", "")) == "actor_possessed":
			assert_eq(str(data.get("survivor", "")), lead_b, "possession fallback survivor == lead_b")
			assert_eq(str(data.get("fallen", "")), lead_a, "possession fallback fallen == lead_a")
			found_poss_fb = true
			break
	assert_true(s.db.count("events") > ev_count_before and found_poss_fb, "logged immediate actor_possessed fallback chronicle event")


# --- 5. God Mode trigger_arc & GameQuery.active_arcs() Fog-of-War (AC-NA-16) ----------------------


func test_god_mode_trigger_arc_and_active_arcs_mortal_fog_of_war() -> void:
	# Part A: Observer/Sandbox God Mode trigger_arc -> cause_ref == intervention_id, season_admitted +1, visible in active_arcs().
	var obs: GameSession = _make_session(7205, "observer", true)
	var obs_humans: Array[String] = _find_unclaimed_humans(obs, 2, false)
	assert_true(obs_humans.size() >= 1, "found unclaimed human in observer session")
	var pid: String = obs_humans[0]

	var arcs_before: Dictionary = obs.db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	var cur_s: int = obs.season_index()
	var adm_before: int = (
		int(arcs_before.get("season_admitted", 0))
		if int(arcs_before.get("season_admitted_season", -1)) == cur_s
		else 0
	)

	var gm_res: Dictionary = obs.god_mode_op("trigger_arc", {"target_id": pid, "family": "blood_vendetta"})
	assert_ok(gm_res, "god_mode_op('trigger_arc', blood_vendetta) succeeded")
	var int_id: String = str(gm_res.get("intervention_id", ""))
	var arc_id: String = str(Dictionary(gm_res.get("result", {})).get("arc_id", ""))
	assert_true(int_id != "", "trigger_arc returned non-empty intervention_id")
	assert_true(arc_id != "", "trigger_arc returned non-empty arc_id")

	var stored_arc: Dictionary = _find_arc_in_active(obs.db, arc_id)
	assert_false(stored_arc.is_empty(), "triggered arc stored in w_npc_arcs.active")
	assert_eq(str(stored_arc.get("cause_ref", "")), int_id, "triggered arc stores intervention_id as cause_ref")

	var arcs_after: Dictionary = obs.db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	assert_eq(int(arcs_after.get("season_admitted", -1)), adm_before + 1, "trigger_arc incremented season_admitted by 1")
	assert_eq(int(arcs_after.get("season_admitted_season", -1)), cur_s, "trigger_arc stamped season_admitted_season")

	var obs_view: Dictionary = GameQuery.active_arcs(obs, {"page_size": 80})
	assert_ok(obs_view, "Observer GameQuery.active_arcs succeeded")
	assert_true(bool(obs_view.get("is_observer", false)), "Observer view reports is_observer == true")
	assert_eq(
		int(obs_view.get("total_all", -1)),
		Array(arcs_after.get("active", [])).size(),
		"Observer Mode sees ALL active arcs"
	)
	var obs_row: Dictionary = _find_row_in_active_arcs(obs_view, arc_id)
	assert_false(obs_row.is_empty(), "Observer GameQuery.active_arcs contains triggered arc")
	assert_eq(str(obs_row.get("cause_ref", "")), int_id, "active_arcs row exposes intervention_id cause_ref")
	for raw_part in Array(obs_row.get("participants", [])):
		assert_false(bool((raw_part as Dictionary).get("redacted", false)), "Observer Mode never redacts participants")

	# Part B: Mortal Play Fog-of-War (AC-NA-16): hidden -> revealed by attitude >= 30 -> hidden -> revealed by rumour_seen.
	var mortal: GameSession = _make_session(7206, "mortal", false)
	assert_false(mortal.is_observer_mode(), "precondition: mortal session is not Observer Mode")
	assert_false(mortal.is_sandbox_mode(), "precondition: mortal session is not Sandbox Mode")

	var m_pair: Array[String] = _find_unclaimed_humans(mortal, 2, false)
	assert_eq(m_pair.size(), 2, "found 2 unclaimed humans in mortal session")
	var m_a: String = m_pair[0]
	var m_b: String = m_pair[1]

	# Ensure both leads fail can_see_npc_agency initially.
	for mpid in [m_a, m_b]:
		var rec_m: Dictionary = mortal.db.get_record("people", mpid)
		rec_m["attitude"] = 0
		mortal.db.put("people", rec_m)
	mortal._bump_state_revision()

	assert_false(bool(GameQuery.can_see_npc_agency(mortal, mortal.db.peek_record("people", m_a)).get("visible", true)), "m_a starts hidden")
	assert_false(bool(GameQuery.can_see_npc_agency(mortal, mortal.db.peek_record("people", m_b)).get("visible", true)), "m_b starts hidden")

	var m_seed: Dictionary = Agency.seed_arc_for(mortal.db, mortal.gd, mortal.season_index(), mortal.seed_value, {
		"family": "blood_vendetta",
		"target_id": m_a,
		"secondary_id": m_b,
	})
	assert_ok(m_seed, "seeded mortal Fog-of-War test arc")
	var m_arc_id: String = str(m_seed["arc_id"])
	mortal._bump_state_revision()

	# 1. Hidden when neither lead satisfies can_see_npc_agency.
	var v_hidden: Dictionary = GameQuery.active_arcs(mortal, {"page_size": 80})
	assert_true(_find_row_in_active_arcs(v_hidden, m_arc_id).is_empty(), "Mortal Fog-of-War hides arc when both leads are unseen")

	# 2. Revealed once lead_a reaches attitude >= 30; unseen co-lead m_b is cleanly redacted!
	var ma_att: Dictionary = mortal.db.get_record("people", m_a)
	ma_att["attitude"] = 30
	mortal.db.put("people", ma_att)
	mortal._bump_state_revision()

	var v_att: Dictionary = GameQuery.active_arcs(mortal, {"page_size": 80})
	var row_att: Dictionary = _find_row_in_active_arcs(v_att, m_arc_id)
	assert_false(row_att.is_empty(), "Mortal Fog-of-War reveals arc once lead_a attitude >= 30")
	var saw_ma_open: bool = false
	var saw_mb_redacted: bool = false
	for raw_p in Array(row_att.get("participants", [])):
		var pd: Dictionary = raw_p as Dictionary
		if str(pd.get("id", "")) == m_a and not bool(pd.get("redacted", false)):
			saw_ma_open = true
		elif bool(pd.get("redacted", false)) and str(pd.get("id", "")) == "":
			saw_mb_redacted = true
	assert_true(saw_ma_open, "visible lead_a appears unredacted after attitude >= 30")
	assert_true(saw_mb_redacted, "unseen co-lead m_b is cleanly redacted under Mortal Fog-of-War")

	# 3. Reset lead_a attitude -> hidden again, then reveal via Ask Rumours (`rumour_seen`) on lead_b!
	var ma_reset: Dictionary = mortal.db.get_record("people", m_a)
	ma_reset["attitude"] = 0
	mortal.db.put("people", ma_reset)
	mortal._bump_state_revision()
	assert_true(_find_row_in_active_arcs(GameQuery.active_arcs(mortal, {"page_size": 80}), m_arc_id).is_empty(), "arc hides again once attitude drops below 30")

	mortal.knowledge.mark_rumour_seen(m_b, mortal.season_index())
	mortal._bump_state_revision()
	var v_rum: Dictionary = GameQuery.active_arcs(mortal, {"page_size": 80})
	var row_rum: Dictionary = _find_row_in_active_arcs(v_rum, m_arc_id)
	assert_false(row_rum.is_empty(), "Mortal Fog-of-War reveals arc after Ask Rumours marks rumour_seen on lead_b")
	var saw_mb_open: bool = false
	var saw_ma_redacted: bool = false
	for raw_p in Array(row_rum.get("participants", [])):
		var pd: Dictionary = raw_p as Dictionary
		if str(pd.get("id", "")) == m_b and not bool(pd.get("redacted", false)):
			saw_mb_open = true
		elif bool(pd.get("redacted", false)) and str(pd.get("id", "")) == "":
			saw_ma_redacted = true
	assert_true(saw_mb_open, "rumour_seen lead_b appears unredacted")
	assert_true(saw_ma_redacted, "unseen co-lead m_a is redacted when only lead_b was revealed by rumour")


# --- 6. AC-NA-08 / Gate 2: Family-Share Cap <= 0.25 & Real S4 Demographic Intake born_year -------


func test_family_share_cap_25_percent_and_real_s4_intake_stamps_born_year() -> void:
	# Part A: Verify AC-NA-08 / Gate 2 family-share ceiling strictly <= 0.25 across a multi-year window.
	var gd_full: GameData = TestFixtures.game_data()
	var llm_a := LlmService.new(gd_full)
	llm_a.enabled = false
	var s_share := GameSession.new(gd_full, llm_a, TestFixtures.tree())
	s_share.ratings_background = false
	track_session(s_share)
	assert_ok(
		s_share.new_game_with_world(7208, {}, TestFixtures.cached_world(7208, gd_full), "observer"),
		"observer session init for family-share <= 0.25 check"
	)

	const SHARE_SEASONS: int = 24
	var fam_window_totals: Dictionary = {}
	var total_arc_seasons: int = 0
	var max_active: int = 0
	for step_i in SHARE_SEASONS:
		assert_ok(s_share.observer_step("10x", {"preset": "quiet"}, {}), "family-share tick %d" % step_i)
		var active_arr: Array = Array(s_share.db.npc_arcs().get("active", []))
		max_active = maxi(max_active, active_arr.size())
		total_arc_seasons += active_arr.size()
		for raw_a in active_arr:
			if raw_a is Dictionary:
				var fid: String = str((raw_a as Dictionary).get("family", ""))
				if fid != "":
					fam_window_totals[fid] = int(fam_window_totals.get(fid, 0)) + 1

	assert_true(max_active <= 80, "active arcs stay <= 80 (got %d)" % max_active)
	var max_fam_id: String = ""
	var max_fam_share: float = 0.0
	for fid in ArcEngine.FAMILIES:
		var fc: int = int(fam_window_totals.get(fid, 0))
		assert_true(fc > 0, "all 8 families represented across window ('%s' got %d)" % [fid, fc])
		var sh: float = float(fc) / float(maxi(1, total_arc_seasons))
		if sh > max_fam_share:
			max_fam_share = sh
			max_fam_id = fid
	assert_true(
		max_fam_share <= 0.25,
		"AC-NA-08 / Gate 2: max family share must stay <= 0.25 (got %.3f for '%s')" % [max_fam_share, max_fam_id]
	)

	# Part B: Verify real S4 demographic intake stamps explicit born_year > 0 without manual injection.
	var s_s4: GameSession = _make_session(7209, "observer", false)
	const INTAKE_YEAR: int = 1366
	var spy: int = maxi(1, int(s_s4.gd.cultivation_rules().get("seasons_per_year", 4)))
	var target_abs: int = INTAKE_YEAR * spy
	s_s4.year = INTAKE_YEAR
	s_s4.season = 0
	Ties.set_now(s_s4.db, target_abs)
	var w_clk: Dictionary = s_s4.db.get_record("world", "w_clock")
	if not w_clk.is_empty():
		w_clk["year"] = INTAKE_YEAR
		w_clk["season"] = target_abs
		s_s4.db.put("world", w_clk)

	# Create a deterministic population deficit below world_cultivators_min so real S4 intake runs during tick.
	var wg_people: Dictionary = s_s4.gd.world_gen().get("people", {}) as Dictionary
	var pop_floor: int = maxi(int(wg_people.get("world_cultivators", 0)), int(wg_people.get("world_cultivators_min", 0)))
	var living_humans: Array[String] = []
	for raw_p in s_s4.db.living():
		if raw_p is Dictionary:
			var p: Dictionary = raw_p as Dictionary
			if not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)) and str(p.get("cast_key", "")) == "":
				living_humans.append(str(p.get("id", "")))
	living_humans.sort()
	var total_living_cultivators: int = 0
	for raw_p in s_s4.db.living():
		if raw_p is Dictionary and not bool((raw_p as Dictionary).get("is_beast", false)):
			total_living_cultivators += 1
	var to_remove: int = maxi(10, total_living_cultivators - pop_floor + 10)
	to_remove = mini(to_remove, living_humans.size())
	for i in to_remove:
		var dp: Dictionary = s_s4.db.get_record("people", living_humans[i])
		dp["alive"] = false
		dp["death_year"] = INTAKE_YEAR
		dp["death_cause"] = "old_age"
		s_s4.db.put("people", dp)
		s_s4.db.mark_dead(living_humans[i])

	var next_pid_before: int = s_s4.db.next_id_of("people")
	assert_ok(s_s4.observer_step("1x"), "Y1366 observer_step triggers real S4 demographic intake")
	var next_pid_after: int = s_s4.db.next_id_of("people")

	var s4_spawned: int = 0
	var people_tbl: Dictionary = s_s4.db.table_view("people")
	for pid_num in range(next_pid_before, next_pid_after):
		var rec_v: Variant = people_tbl.get("p%d" % pid_num, null)
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if bool(rec.get("is_beast", false)):
			continue
		s4_spawned += 1
		assert_true(rec.has("born_year"), "S4 intake cultivator p%d has explicit born_year key" % pid_num)
		var by: int = int(rec.get("born_year", 0))
		assert_true(by > 0, "S4 intake cultivator p%d stamped born_year > 0 (got %d)" % [pid_num, by])
		assert_eq(
			by,
			INTAKE_YEAR - 16,
			"S4 intake cultivator p%d stamped born_year == %d without manual injection (got %d)"
			% [pid_num, INTAKE_YEAR - 16, by]
		)
	assert_true(s4_spawned >= 8, "real S4 demographic intake spawned >= 8 cultivators (got %d)" % s4_spawned)
